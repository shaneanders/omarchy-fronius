import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Popup for the Fronius widget: current readings, with the settings (inverter
// address, reserve) on a second page behind the gear. BarWidget owns the data
// and the settings; this only shows and edits them.
Panel {
  id: root
  moduleName: "io.github.shaneanders.fronius"
  manageIpc: false

  property var anchorItem: null
  // The bar identifies panels by the widget in its slot, so popout
  // coordination and Tab switching go through BarWidget, not this item.
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property string invalidText: ""
  property bool settingsOpen: false

  function resetFields() {
    hostField.text = hostWidget ? hostWidget.host : ""
    reserveField.text = hostWidget && hostWidget.reservePercent > 0 ? String(hostWidget.reservePercent) : ""
    invalidText = ""
  }

  function open() {
    resetFields()
    // An unconfigured widget has nothing else to show, so open on settings.
    settingsOpen = hostField.text === ""
    root.controller.show()
    if (settingsOpen) Qt.callLater(function() { hostField.forceActiveFocus() })
  }

  function showSettings(show) {
    resetFields()
    settingsOpen = show
    // Hidden fields keep focus otherwise, swallowing the panel's keys.
    if (show) hostField.forceActiveFocus()
    else keyCatcher.forceActiveFocus()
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
    var reserve = Model.normalizeReserve(reserveField.text)
    if (reserve < 0) {
      invalidText = "Reserve must be a percentage below 100"
      return
    }
    invalidText = ""
    hostField.text = host
    reserveField.text = reserve > 0 ? String(reserve) : ""
    if (hostWidget) hostWidget.saveSettings({ host: host, reservePercent: reserve })
    showSettings(false)
  }

  readonly property color foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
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

  // Esc undoes edits and hands keys back to the panel; Enter saves both fields.
  function fieldKey(event) {
    if (event.key === Qt.Key_Escape) {
      resetFields()
      keyCatcher.forceActiveFocus()
      event.accepted = true
    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      save()
      event.accepted = true
    }
  }

  // Fixed-width label beside an input, so the fields line up.
  component SettingRow: Item {
    property string name: ""
    default property alias field: fieldHolder.data
    width: parent ? parent.width : 0
    implicitHeight: fieldHolder.childrenRect.height

    Text {
      id: settingName
      width: Style.space(90)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: parent.name
      color: Qt.darker(root.foreground, 1.3)
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    Item {
      id: fieldHolder
      anchors.left: settingName.right
      anchors.right: parent.right
      height: childrenRect.height
    }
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
    // The bar that plugins are handed has no barSizeFor(), so KeyboardPanel
    // clears only the configured bar size. Where a notch makes the bar
    // thicker on a screen (a MacBook's 3024x1964 panel), the card then sits
    // up over the bar. The shell facade's bar state does know each screen's
    // thickness, so make up the difference from that. (Not from the bar
    // window: it spans the whole screen.) It comes to 0 wherever the panel
    // already knows the real thickness.
    // Remove once omacom/omarchy#18627 (barSizeFor on the plugin facade) ships.
    readonly property real barShortfall: {
      var shell = root.bar ? root.bar.shell : null
      var state = shell ? shell.bar : null
      if (!state || typeof state.barSizeFor !== "function" || !panel.screen) return 0
      return Math.max(0, state.barSizeFor(panel.screen.name) - panel.barThickness)
    }
    gap: Style.gapsOut + barShortfall
    contentWidth: panel.fittedContentWidth(Style.space(320))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: hostField.activeFocus || reserveField.activeFocus
      onReturnRequested: if (root.settingsOpen) hostField.forceActiveFocus()
      // Esc backs out of the settings page before it closes the panel.
      onCloseRequested: root.settingsOpen ? root.showSettings(false) : root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if ((t === "r" || t === "R") && root.hostWidget) root.hostWidget.refresh()
        else if (t === "s" || t === "S") root.showSettings(!root.settingsOpen)
      }

      Column {
        id: column
        width: parent.width
        spacing: Style.space(10)

        Item {
          width: parent.width
          implicitHeight: Math.max(heroText.implicitHeight, settingsButton.height)

          Text {
            id: heroText
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: Model.label(root.live)
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.display
          }

          PanelActionButton {
            id: settingsButton
            anchors.right: parent.right
            anchors.top: parent.top
            iconText: root.settingsOpen ? "󰅖" : "󰒓"
            tooltipText: root.settingsOpen ? "Back (Esc)" : "Settings (s)"
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.showSettings(!root.settingsOpen)
          }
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
          color: root.bar ? root.bar.urgent : Commons.Color.urgent
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }

        PanelSeparator { width: parent.width; foreground: root.foreground; visible: !root.settingsOpen && root.live !== null }

        PanelSectionHeader {
          visible: !root.settingsOpen && root.live !== null
          text: "POWER FLOW"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Column {
          width: parent.width
          spacing: Style.space(4)
          visible: !root.settingsOpen && root.live !== null

          StatRow { icon: Model.ICON_SOLAR; name: "Solar"; value: root.live ? Model.formatPower(root.live.solarPower) : "" }
          StatRow { icon: Model.ICON_BATTERY; name: "Battery"; value: root.live ? Model.batteryFlow(root.live) : "" }
          StatRow { icon: Model.ICON_HOME; name: "Home"; value: root.live ? Model.formatPower(root.live.homePower) : "" }
          StatRow { icon: Model.gridIcon(root.live); name: "Grid"; value: root.live ? Model.gridFlow(root.live) : "" }
        }

        PanelSeparator { width: parent.width; foreground: root.foreground; visible: !root.settingsOpen && root.storage !== null }

        PanelSectionHeader {
          visible: !root.settingsOpen && root.storage !== null
          text: "BATTERY"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Column {
          width: parent.width
          spacing: Style.space(4)
          visible: !root.settingsOpen && root.storage !== null

          StatRow {
            icon: Model.ICON_ENERGY
            name: "Stored"
            value: root.storage && root.live
              ? Model.formatEnergy(root.storage.capacityWh * root.live.soc / 100) + " of " + Model.formatEnergy(root.storage.capacityWh)
              : ""
          }
          StatRow {
            icon: Model.ICON_TEMPERATURE
            name: "Temperature"
            visible: !!root.storage && root.storage.temperature !== null
            value: root.storage && root.storage.temperature !== null ? root.storage.temperature.toFixed(1) + " °C" : ""
          }
          StatRow {
            icon: Model.ICON_INFO
            name: "Model"
            visible: !!root.storage && root.storage.model !== ""
            value: root.storage ? root.storage.model : ""
          }
        }

        PanelSeparator { width: parent.width; foreground: root.foreground; visible: root.settingsOpen }

        PanelSectionHeader {
          visible: root.settingsOpen
          text: "SETTINGS"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        SettingRow {
          visible: root.settingsOpen
          name: "Inverter"

          TextField {
            id: hostField
            width: parent.width
            placeholderText: "192.168.1.50"
            foreground: root.foreground
            font.family: root.fontFamily
            KeyNavigation.tab: reserveField
            Keys.onPressed: function(event) { root.fieldKey(event) }
          }
        }

        SettingRow {
          visible: root.settingsOpen
          name: "Reserve %"

          TextField {
            id: reserveField
            width: parent.width
            placeholderText: "0"
            foreground: root.foreground
            font.family: root.fontFamily
            KeyNavigation.backtab: hostField
            Keys.onPressed: function(event) { root.fieldKey(event) }
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          visible: root.settingsOpen
          text: "Minimum charge set on the inverter. The discharge estimate counts down to it."
          color: Qt.darker(root.foreground, 1.4)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }

        // Applies straight away, like the bar's right click, rather than
        // waiting for Save.
        Toggle {
          visible: root.settingsOpen
          width: parent.width
          label: "Show percentage in bar"
          checked: root.hostWidget ? root.hostWidget.showPercentage : false
          foreground: root.foreground
          fontFamily: root.fontFamily
          onClicked: if (root.hostWidget) root.hostWidget.saveSettings({ showPercentage: !root.hostWidget.showPercentage })
        }

        Item {
          visible: root.settingsOpen
          width: parent.width
          implicitHeight: saveButton.implicitHeight

          Button {
            id: saveButton
            anchors.right: parent.right
            text: "Save"
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            onClicked: root.save()
          }
        }
      }
    }
  }
}
