// Pure helpers, kept free of QML so they can be tested under Node.

// Solar API v1 power-flow response -> { soc, batteryPower } or null.
// GEN24 reports SOC per inverter; Site.P_Akku is negative while charging.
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
    batteryPower: typeof site.P_Akku === "number" ? site.P_Akku : 0
  }
}

function batteryIcon(soc) {
  var icons = ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
  var index = Math.max(0, Math.min(10, Math.round(soc / 10)))
  return icons[index]
}

function label(state) {
  if (!state) return "󰂑 --"
  return batteryIcon(state.soc) + " " + Math.round(state.soc) + "%"
}

function tooltip(state, error) {
  if (error) return "Fronius: " + error
  if (!state) return "Fronius: waiting for data"
  var w = Math.round(Math.abs(state.batteryPower))
  var flow = state.batteryPower < -5 ? "charging " + w + " W"
    : state.batteryPower > 5 ? "discharging " + w + " W"
    : "idle"
  return "Battery " + state.soc.toFixed(1) + "%, " + flow
}

// Accepts what a person is likely to paste ("192.168.4.102",
// "http://inverter.lan/", "10.0.0.5:8080") and returns the bare host[:port],
// or "" when it doesn't look like an address.
function normalizeHost(text) {
  var host = String(text || "").trim().replace(/^https?:\/\//i, "").replace(/\/+$/, "")
  return /^[A-Za-z0-9.-]+(:\d{1,5})?$/.test(host) ? host : ""
}
