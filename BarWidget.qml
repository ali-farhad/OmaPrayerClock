import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// OmaPrayerClock bar entry point: a mosque icon that opens the prayer panel.
BarWidget {
  id: root
  moduleName: "io.github.ali-farhad.omaprayerclock"

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item
    ? panelLoader.item.popoutSwitchClosing === true : false
  readonly property bool unavailable: panelLoader.item
    ? (!panelLoader.item.fetching && panelLoader.item.report === null
      && panelLoader.item.errorKey !== "")
    : false
  readonly property string locationForTooltip: panelLoader.item
    ? Model.safeTooltip(panelLoader.item.locationLine, 80) : ""
  readonly property string barTooltip: locationForTooltip !== ""
    ? strings.t("bar.tooltip").arg(locationForTooltip)
    : strings.t("bar.tooltipEmpty")
  // BarIconButton already switches its square slot for vertical bars; follow
  // the bar's thickness there and keep the usual icon slot horizontally.
  readonly property real barSlotSize: root.vertical ? root.barSize : Style.bar.iconSlot

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  function open() {
    if (panelLoader.item && panelLoader.item.open) panelLoader.item.open()
  }

  function openSettings() {
    if (panelLoader.item && panelLoader.item.openSettingsPage)
      panelLoader.item.openSettingsPage()
  }

  function openPage(name) {
    if (panelLoader.item && panelLoader.item.openPage)
      return panelLoader.item.openPage(String(name || ""))
    return "not ready"
  }

  function showView(name) {
    if (!panelLoader.item || !panelLoader.item.open) return "not ready"
    panelLoader.item.open()
    return panelLoader.item.setView(String(name || ""))
  }

  function close() {
    if (panelLoader.item && panelLoader.item.close) panelLoader.item.close()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item && panelLoader.item.closeForPopoutSwitch)
      panelLoader.item.closeForPopoutSwitch()
  }

  function togglePanel() {
    if (root.opened) root.close()
    else root.open()
  }

  function refresh() {
    if (panelLoader.item && panelLoader.item.refresh) panelLoader.item.refresh()
  }

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()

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

  IpcHandler {
    target: root.moduleName

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function refresh(): void { root.refresh() }
    function settings(): void { root.openSettings() }
    function view(name: string): string { return root.showView(name) }
    function page(name: string): string { return root.openPage(name) }
    function status(): string { return root.opened ? "open" : "closed" }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F1827}"  // md-mosque
    slotSize: root.barSlotSize
    useActiveColor: false
    dimmed: root.unavailable
    tooltipText: root.barTooltip

    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) root.openSettings()
      else if (buttonCode === Qt.MiddleButton) root.refresh()
      else root.togglePanel()
    }
  }
}
