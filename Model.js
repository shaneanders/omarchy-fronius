// Pure helpers, kept free of QML so they can be tested under Node.

var ICON_BATTERY = "󱤁"     // md-home_battery: not the laptop battery glyph
var ICON_SOLAR = "󰖨"     // md-white_balance_sunny
var ICON_HOME = "󱤃"
var ICON_GRID_IMPORT = "󱤭"
var ICON_GRID_EXPORT = "󱤬"
var ICON_UNKNOWN = "󱤂"     // md-home_battery_outline
var ICON_ENERGY = "󱐋"      // md-lightning_bolt
var ICON_TEMPERATURE = "󰔏"
var ICON_INFO = "󰋽"

// Below this a reading is noise, not a flow worth naming.
var IDLE_WATTS = 50

function num(value) {
  return typeof value === "number" && isFinite(value) ? value : 0
}

// Solar API v1 GetPowerFlowRealtimeData -> state, or null.
// Signs as Fronius reports them: P_Akku and P_Grid positive = into the house
// (discharging / importing); P_Load negative = consumption. Normalized here so
// the rest of the widget reads naturally.
function parsePowerFlow(raw) {
  var json
  try { json = JSON.parse(raw) } catch (e) { return null }
  var data = json && json.Body && json.Body.Data
  if (!data) return null

  var inverters = data.Inverters || {}
  var soc = null
  for (var key in inverters) {
    if (typeof inverters[key].SOC === "number") { soc = inverters[key].SOC; break }
  }
  if (soc === null) return null

  var site = data.Site || {}
  return {
    soc: soc,
    batteryPower: num(site.P_Akku),   // + discharging, - charging
    solarPower: Math.max(0, num(site.P_PV)),
    homePower: Math.abs(num(site.P_Load)),
    gridPower: num(site.P_Grid),      // + importing, - exporting
    backupMode: site.BackupMode === true,
    standby: site.BatteryStandby === true
  }
}

// Solar API v1 GetStorageRealtimeData (Scope=System) -> battery details, or null.
function parseStorage(raw) {
  var json
  try { json = JSON.parse(raw) } catch (e) { return null }
  var data = json && json.Body && json.Body.Data
  if (!data) return null
  for (var key in data) {
    var c = data[key] && data[key].Controller
    if (!c) continue
    var details = c.Details || {}
    return {
      capacityWh: num(c.Capacity_Maximum) || num(c.DesignedCapacity),
      temperature: typeof c.Temperature_Cell === "number" ? c.Temperature_Cell : null,
      voltage: typeof c.Voltage_DC === "number" ? c.Voltage_DC : null,
      model: batteryModel(details.Manufacturer, details.Model)
    }
  }
  return null
}

// BYD reports Model "BYD Battery-Box ...", so don't prefix the maker twice.
function batteryModel(manufacturer, model) {
  var maker = String(manufacturer || "").trim()
  var name = String(model || "").trim()
  if (maker === "" || name.indexOf(maker) === 0) return name
  return (maker + " " + name).trim()
}

// Keeps samples ({ t: ms, watts }) from the last windowMs, oldest first.
function pushSample(samples, t, watts, windowMs) {
  var kept = (samples || []).filter(function(s) { return t - s.t <= windowMs })
  kept.push({ t: t, watts: watts })
  return kept
}

function averageWatts(samples) {
  if (!samples || samples.length === 0) return 0
  var sum = 0
  for (var i = 0; i < samples.length; i++) sum += samples[i].watts
  return sum / samples.length
}

// Linear estimate from the averaged battery power. Charging slows near full,
// so the last few percent take longer than this says.
// -> { kind: "full" | "reserve", minutes } or null when idle or unknown.
function estimate(soc, capacityWh, avgWatts, reservePercent) {
  if (!capacityWh || Math.abs(avgWatts) < IDLE_WATTS) return null
  if (avgWatts < 0) {
    if (soc >= 99.5) return null
    return { kind: "full", minutes: (100 - soc) / 100 * capacityWh / -avgWatts * 60 }
  }
  var reserve = Math.max(0, reservePercent || 0)
  if (soc <= reserve) return null
  return { kind: "reserve", minutes: (soc - reserve) / 100 * capacityWh / avgWatts * 60 }
}

function formatDuration(minutes) {
  var m = Math.round(minutes)
  if (m < 1) return "under a minute"
  if (m < 60) return m + "m"
  if (m >= 48 * 60) return Math.round(m / 1440) + " days"
  var h = Math.floor(m / 60)
  var rest = m % 60
  return rest === 0 ? h + "h" : h + "h " + rest + "m"
}

function formatPower(watts) {
  var w = Math.abs(watts)
  if (w < 1000) return Math.round(w) + " W"
  return (w / 1000).toFixed(w < 10000 ? 2 : 1) + " kW"
}

function formatEnergy(wh) {
  return (wh / 1000).toFixed(1) + " kWh"
}

function batteryFlow(state) {
  if (state.batteryPower <= -IDLE_WATTS) return "Charging " + formatPower(state.batteryPower)
  if (state.batteryPower >= IDLE_WATTS) return "Discharging " + formatPower(state.batteryPower)
  return state.standby ? "Standby" : "Idle"
}

function gridFlow(state) {
  if (state.gridPower >= IDLE_WATTS) return "Importing " + formatPower(state.gridPower)
  if (state.gridPower <= -IDLE_WATTS) return "Exporting " + formatPower(state.gridPower)
  return "Idle"
}

function gridIcon(state) {
  return state && state.gridPower <= -IDLE_WATTS ? ICON_GRID_EXPORT : ICON_GRID_IMPORT
}

function estimateText(est, reservePercent) {
  if (!est) return ""
  if (est.kind === "full") return "Full in " + formatDuration(est.minutes)
  var target = reservePercent > 0 ? reservePercent + "%" : "empty"
  return (reservePercent > 0 ? "At " + target + " in " : "Empty in ") + formatDuration(est.minutes)
}

function barIcon(state) {
  return state ? ICON_BATTERY : ICON_UNKNOWN
}

function label(state) {
  if (!state) return ICON_UNKNOWN + " --"
  return ICON_BATTERY + " " + Math.round(state.soc) + "%"
}

function lowerFirst(text) {
  return text.charAt(0).toLowerCase() + text.slice(1)
}

function tooltip(state, error, est, reservePercent) {
  if (error) return "Fronius: " + error
  if (!state) return "Fronius: waiting for data"
  var parts = ["Battery " + state.soc.toFixed(1) + "%", lowerFirst(batteryFlow(state))]
  var eta = estimateText(est, reservePercent)
  if (eta) parts.push(lowerFirst(eta))
  if (state.backupMode) parts.push("on backup power")
  return parts.join(", ")
}

// Accepts what a person is likely to paste ("192.168.4.102",
// "http://inverter.lan/", "10.0.0.5:8080") and returns the bare host[:port],
// or "" when it doesn't look like an address.
function normalizeHost(text) {
  var host = String(text || "").trim().replace(/^https?:\/\//i, "").replace(/\/+$/, "")
  return /^[A-Za-z0-9.-]+(:\d{1,5})?$/.test(host) ? host : ""
}

// "5", "5%", " 12.5 " -> 5, 5, 12.5. Returns -1 unless 0 <= value < 100.
function normalizeReserve(text) {
  var trimmed = String(text === undefined || text === null ? "" : text).trim().replace(/%$/, "").trim()
  if (trimmed === "") return 0
  if (!/^\d+(\.\d+)?$/.test(trimmed)) return -1
  var value = parseFloat(trimmed)
  return value < 100 ? value : -1
}
