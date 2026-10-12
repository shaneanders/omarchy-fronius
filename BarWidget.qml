import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Read-only battery charge from a Fronius inverter, via the Solar API v1
// (GET only; nothing here can change inverter settings).
//
// The inverter address is stored inline in shell.json, and can be set from
// the popup (left click):
//   { "id": "rxvt.fronius", "host": "192.168.4.102" }
//
// Middle click refreshes immediately.
BarWidget {
  id: root
  moduleName: "rxvt.fronius"

  readonly property string host: setting("host", "")
  readonly property int pollSeconds: setting("pollSeconds", 30)

  property var state: null
  property string error: host === "" ? "no inverter address set" : ""

  function refresh() {
    if (root.host === "") return
    var xhr = new XMLHttpRequest()
    xhr.onreadystatechange = function() {
      if (xhr.readyState !== XMLHttpRequest.DONE) return
      if (xhr.status !== 200) {
        root.error = xhr.status === 0 ? "unreachable" : "HTTP " + xhr.status
        return
      }
      var parsed = Model.parsePowerFlow(xhr.responseText)
      if (!parsed) {
        root.error = "no battery SOC in response"
        return
      }
      root.state = parsed
      root.error = ""
    }
    xhr.open("GET", "http://" + root.host + "/solar_api/v1/GetPowerFlowRealtimeData.fcgi")
    xhr.send()
  }

  function saveHost(value) {
    if (value === root.host) {
      refresh()
      return
    }

    var entry = { id: root.moduleName }
    for (var key in root.settings) if (key !== "id") entry[key] = root.settings[key]
    entry.host = value

    // Applied locally first so the widget switches inverters on the click
    // itself; the shell.json write comes back through the bar as the same value.
    root.state = null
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
    target: "rxvt.fronius"

    function refresh(): void { root.broadcast("refresh") }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.togglePanel() }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: Model.label(root.error === "" ? root.state : null)
    dimmed: root.error !== ""
    // Suppressed while the popup is open, since it shows the same detail.
    tooltipText: root.opened ? "" : Model.tooltip(root.state, root.error)

    onPressed: function(b) {
      if (b === Qt.MiddleButton) root.refresh()
      else root.togglePanel()
    }
  }
}
