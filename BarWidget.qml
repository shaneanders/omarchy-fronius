import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Read-only battery charge from a Fronius inverter, via the Solar API v1
// (GET only; nothing here can change inverter settings).
//
// Settings are stored inline in shell.json, and can be set from the popup
// (left click):
//   { "id": "io.github.shaneanders.fronius", "host": "192.168.1.50", "reservePercent": 5 }
//
// reservePercent is the battery's minimum SOC as set on the inverter, so the
// discharge estimate counts down to it rather than to 0%. showPercentage
// (off by default) puts the charge beside the bar icon. Also optional:
// "pollSeconds".
//
// Middle click refreshes immediately; right click toggles the percentage,
// as on the built-in power widget.
BarWidget {
  id: root
  moduleName: "io.github.shaneanders.fronius"

  readonly property string host: setting("host", "")
  readonly property int pollSeconds: setting("pollSeconds", 30)
  readonly property real reservePercent: setting("reservePercent", 0)
  readonly property bool showPercentage: setting("showPercentage", false) === true

  // Battery power swings with every kettle and cloud, so the time estimate
  // works from the average over this window rather than the latest reading.
  readonly property int averageWindowMs: 5 * 60 * 1000

  property var state: null
  property var storage: null
  property var powerSamples: []
  readonly property var estimate: state && storage
    ? Model.estimate(state.soc, storage.capacityWh, Model.averageWatts(powerSamples), reservePercent)
    : null
  property string error: host === "" ? "no inverter address set" : ""

  function get(path, onDone) {
    var xhr = new XMLHttpRequest()
    xhr.onreadystatechange = function() {
      if (xhr.readyState === XMLHttpRequest.DONE) onDone(xhr)
    }
    xhr.open("GET", "http://" + root.host + "/solar_api/v1/" + path)
    xhr.send()
  }

  function refresh() {
    if (root.host === "") return
    get("GetPowerFlowRealtimeData.fcgi", function(xhr) {
      if (xhr.status !== 200) {
        root.error = xhr.status === 0 ? "unreachable" : "HTTP " + xhr.status
        return
      }
      var parsed = Model.parsePowerFlow(xhr.responseText)
      if (!parsed) {
        root.error = "no battery SOC in response"
        return
      }
      root.powerSamples = Model.pushSample(root.powerSamples, Date.now(), parsed.batteryPower, root.averageWindowMs)
      root.state = parsed
      root.error = ""
    })
    // Capacity and temperature are extras: the widget still works without them.
    get("GetStorageRealtimeData.cgi?Scope=System", function(xhr) {
      if (xhr.status !== 200) return
      var parsed = Model.parseStorage(xhr.responseText)
      if (parsed) root.storage = parsed
    })
  }

  // Merges `changes` into this widget's shell.json entry. Applied locally first
  // so the widget reacts on the click itself; the shell.json write comes back
  // through the bar as the same value.
  function saveSettings(changes) {
    var entry = { id: root.moduleName }
    var changed = false
    for (var key in root.settings) if (key !== "id") entry[key] = root.settings[key]
    for (var name in changes) {
      if (entry[name] !== changes[name]) changed = true
      entry[name] = changes[name]
    }
    if (!changed) {
      refresh()
      return
    }

    // Readings from the old inverter mean nothing for a new one.
    if (changes.host !== undefined && changes.host !== root.host) {
      root.state = null
      root.storage = null
      root.powerSamples = []
    }
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  onHostChanged: {
    root.error = host === "" ? "no inverter address set" : ""
    refresh()
  }
  Component.onCompleted: refresh()

  // ---- Popup. Shape contract for shell.summon/hide/toggle routing:
  //      Bar.findPanelWidget requires open/close/opened on the bar-widget root.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function togglePanel() { if (panelLoader.item) panelLoader.item.toggle() }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    target.bar = root.bar
    target.settings = root.settings
    target.anchorItem = button
    target.hostWidget = root
  }

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  Timer {
    interval: Math.max(5, root.pollSeconds) * 1000
    repeat: true
    running: root.host !== ""
    onTriggered: root.refresh()
  }

  IpcHandler {
    target: "io.github.shaneanders.fronius"

    function refresh(): void { root.broadcast("refresh") }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function togglePercentage(): void { root.saveSettings({ showPercentage: !root.showPercentage }) }
  }

  // BarIconButton rather than a plain WidgetButton so the glyph and digits
  // render at the bar's icon size and baseline, lining up with the icons
  // around it. Same approach as the built-in power widget's percentage.
  // A vertical bar has no room for the number, so it gets the icon alone.
  BarIconButton {
    id: button
    readonly property bool withPercentage: root.showPercentage && !root.vertical
    anchors.fill: parent
    bar: root.bar
    text: withPercentage
      ? Model.label(root.error === "" ? root.state : null)
      : Model.barIcon(root.error === "" ? root.state : null)
    slotSize: Style.bar.iconSlot * (withPercentage ? 2 : 1)
    dimmed: root.error !== ""
    // No hover text: the bar's tooltip appears too high and then jumps into
    // place, and the built-in panel widgets leave it off too. The panel is the
    // detail view.
    tooltipText: ""

    onPressed: function(b) {
      if (b === Qt.MiddleButton) root.refresh()
      else if (b === Qt.RightButton) root.saveSettings({ showPercentage: !root.showPercentage })
      else root.togglePanel()
    }
  }
}
