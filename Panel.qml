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
  readonly property string statusText: !hostWidget ? ""
    : invalidText !== "" ? invalidText
    : Model.tooltip(hostWidget.state, hostWidget.error)

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(300))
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
          text: root.hostWidget ? Model.label(root.hostWidget.error === "" ? root.hostWidget.state : null) : ""
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.display
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: root.statusText
          color: Qt.darker(root.foreground, root.invalidText !== "" ? 1.0 : 1.3)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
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
