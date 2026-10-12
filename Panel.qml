import QtQuick
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Popup for the Fronius widget: current reading plus the inverter address.
// BarWidget owns the data and the setting; this only shows and edits them.
Panel {
  id: root
  moduleName: "rxvt.fronius"
  manageIpc: false

  property var anchorItem: null
  // The bar identifies panels by the widget in its slot, so popout
  // coordination and Tab switching go through BarWidget, not this item.
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property string invalidText: ""

  function open() {
    hostField.text = hostWidget ? hostWidget.host : ""
    invalidText = ""
    root.controller.show()
    // An unconfigured widget has nothing else to do, so go straight to typing.
    if (hostField.text === "") Qt.callLater(function() { hostField.forceActiveFocus() })
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function save() {
    var host = Model.normalizeHost(hostField.text)
    if (host === "") {
      invalidText = "Enter an IP address or hostname"
      return
    }
    invalidText = ""
    hostField.text = host
    if (hostWidget) hostWidget.saveHost(host)
    keyCatcher.forceActiveFocus()
  }

  readonly property color foreground: root.bar ? root.bar.foreground : Color.foreground
  readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
  // Latest reading, or null when there isn't a good one to show.
  readonly property var live: hostWidget && hostWidget.error === "" ? hostWidget.state : null
  readonly property var storage: hostWidget ? hostWidget.storage : null

  // One line under the big percentage: what the battery is doing and when it
  // gets there, or why there's nothing to show.
  readonly property string headline: {
    if (invalidText !== "") return invalidText
    if (!hostWidget) return ""
    if (!live) return Model.tooltip(hostWidget.state, hostWidget.error)
    var parts = [Model.batteryFlow(live)]
    var eta = Model.estimateText(hostWidget.estimate, hostWidget.reservePercent)
    if (eta) parts.push(eta)
    return parts.join(" · ")
  }

  // Label on the left, value on the right; the icon column lines values up
  // whether or not a row has an icon.
  component StatRow: Item {
    property string icon: ""
    property string name: ""
    property string value: ""
    width: parent ? parent.width : 0
    implicitHeight: Math.max(nameText.implicitHeight, valueText.implicitHeight)

    Text {
      id: iconText
      width: Style.space(22)
      textFormat: Text.PlainText
      text: parent.icon
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      anchors.verticalCenter: parent.verticalCenter
    }

    Text {
      id: nameText
      anchors.left: iconText.right
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: parent.name
      color: Qt.darker(root.foreground, 1.3)
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    Text {
      id: valueText
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: parent.value
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(320))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: hostField.activeFocus
      onReturnRequested: hostField.forceActiveFocus()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if ((t === "r" || t === "R") && root.hostWidget) root.hostWidget.refresh()
      }

      Column {
        id: column
        width: parent.width
        spacing: Style.space(10)

        Text {
          textFormat: Text.PlainText
          text: Model.label(root.live)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.display
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          visible: text !== ""
          text: root.headline
          color: Qt.darker(root.foreground, root.invalidText !== "" ? 1.0 : 1.3)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          visible: root.live !== null && root.live.backupMode
          text: "Grid outage: running on backup power"
          color: root.bar ? root.bar.urgent : Color.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }

        PanelSeparator { width: parent.width; foreground: root.foreground; visible: root.live !== null }

        PanelSectionHeader {
          visible: root.live !== null
          text: "POWER FLOW"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Column {
          width: parent.width
          spacing: Style.space(4)
          visible: root.live !== null

          StatRow { icon: Model.ICON_SOLAR; name: "Solar"; value: root.live ? Model.formatPower(root.live.solarPower) : "" }
          StatRow { icon: Model.ICON_BATTERY; name: "Battery"; value: root.live ? Model.batteryFlow(root.live) : "" }
          StatRow { icon: Model.ICON_HOME; name: "Home"; value: root.live ? Model.formatPower(root.live.homePower) : "" }
          StatRow { icon: Model.gridIcon(root.live); name: "Grid"; value: root.live ? Model.gridFlow(root.live) : "" }
        }

        PanelSeparator { width: parent.width; foreground: root.foreground; visible: root.storage !== null }

        PanelSectionHeader {
          visible: root.storage !== null
          text: "BATTERY"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Column {
          width: parent.width
          spacing: Style.space(4)
          visible: root.storage !== null

          StatRow {
            name: "Stored"
            value: root.storage && root.live
              ? Model.formatEnergy(root.storage.capacityWh * root.live.soc / 100) + " of " + Model.formatEnergy(root.storage.capacityWh)
              : ""
          }
          StatRow {
            name: "Temperature"
            visible: !!root.storage && root.storage.temperature !== null
            value: root.storage && root.storage.temperature !== null ? root.storage.temperature.toFixed(1) + " °C" : ""
          }
          StatRow {
            name: "Model"
            visible: !!root.storage && root.storage.model !== ""
            value: root.storage ? root.storage.model : ""
          }
        }

        PanelSeparator { width: parent.width; foreground: root.foreground }

        PanelSectionHeader {
          text: "INVERTER ADDRESS"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          TextField {
            id: hostField
            width: parent.width - saveButton.width - parent.spacing
            placeholderText: "192.168.1.50"
            foreground: root.foreground
            font.family: root.fontFamily

            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Escape) {
                hostField.text = root.hostWidget ? root.hostWidget.host : ""
                root.invalidText = ""
                keyCatcher.forceActiveFocus()
                event.accepted = true
              } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.save()
                event.accepted = true
              }
            }
          }

          Button {
            id: saveButton
            text: "Save"
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            anchors.verticalCenter: hostField.verticalCenter
            onClicked: root.save()
          }
        }
      }
    }
  }
}
