import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Read-only battery charge from a Fronius inverter, via the Solar API v1
// (GET only; nothing here can change inverter settings).
//
// Configure the inverter address inline in shell.json:
//   { "id": "rxvt.fronius", "host": "192.168.4.102" }
//
// Middle click refreshes immediately.
BarWidget {
  id: root
  moduleName: "rxvt.fronius"

  readonly property string host: setting("host", "")
  readonly property int pollSeconds: setting("pollSeconds", 30)

  property var state: null
  property string error: host === "" ? "set \"host\" in shell.json" : ""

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

  onHostChanged: refresh()
  Component.onCompleted: refresh()

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Timer {
    interval: Math.max(5, root.pollSeconds) * 1000
    repeat: true
    running: root.host !== ""
    onTriggered: root.refresh()
  }

  IpcHandler {
    target: "rxvt.fronius"

    function refresh(): void { root.broadcast("refresh") }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: Model.label(root.error === "" ? root.state : null)
    dimmed: root.error !== ""
    tooltipText: Model.tooltip(root.state, root.error)

    onPressed: function(b) {
      if (b === Qt.MiddleButton) root.refresh()
    }
  }
}
