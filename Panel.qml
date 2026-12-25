pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Prayer times panel: the next prayer and countdown up top, a tile per prayer
// for today, and the next 30 days as a table. All data comes from the fixed
// AlAdhan and Open-Meteo HTTPS endpoints below and is validated in Model.js.
Panel {
  id: root
  moduleName: "io.github.ali-farhad.omaprayerclock"
  ipcTarget: root.moduleName
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  // ---- Runtime theme tokens ------------------------------------------------
  // Colours come from the popup surface; secondary text is translucent
  // foreground, and surfaces use BorderSurface + Style fill/border tokens.

  readonly property color foreground: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color background: Commons.Color.popups.background
  readonly property color urgent: Commons.Color.urgent
  readonly property color dim: Util.alpha(root.foreground, 0.62)
  readonly property string fontFamily: Style.font.family
  readonly property var labelLocale: Qt.locale(Commons.I18n.formatLocale)

  // Material Design glyphs used across the panel.
  readonly property string glyphMosque: "\u{F1827}"       // md-mosque
  readonly property string glyphMapMarker: "\u{F034E}"    // md-map_marker
  readonly property string glyphRefresh: "\u{F0450}"      // md-refresh
  readonly property string glyphLoading: "\u{F0772}"      // md-loading
  readonly property string glyphCog: "\u{F0493}"          // md-cog
  readonly property string glyphChevronLeft: "\u{F0141}"  // md-chevron_left
  readonly property string glyphChevronRight: "\u{F0142}" // md-chevron_right
  readonly property string glyphCheck: "\u{F012C}"        // md-check
  readonly property string glyphClose: "\u{F0156}"        // md-close
  readonly property string glyphAlert: "\u{F05D6}"        // md-alert_circle_outline
  readonly property string glyphInfo: "\u{F02FD}"         // md-information_outline
  readonly property string glyphHandsPray: "\u{F0579}"    // md-hands_pray
  readonly property string glyphStarCrescent: "\u{F0979}" // md-star_crescent
  readonly property string glyphCalendar: "\u{F00ED}"     // md-calendar

  // ---- Settings (shell.json, with first-run defaults) ---------------------

  readonly property real defaultLatitude: 33.59733
  readonly property real defaultLongitude: 73.0479
  readonly property string city: Model.cleanText(root.setting("city", "Rawalpindi"), 60) || "Rawalpindi"
  readonly property string country: Model.cleanText(root.setting("country", "Pakistan"), 60)
  readonly property string admin1: Model.cleanText(root.setting("admin1", "Punjab"), 60)
  readonly property string locationLine: {
    var parts = [root.city, root.country].filter(function(part) { return part !== "" })
    return parts.join(", ")
  }
  readonly property real latitude: Model.finiteNumber(root.setting("latitude", root.defaultLatitude), root.defaultLatitude)
  readonly property real longitude: Model.finiteNumber(root.setting("longitude", root.defaultLongitude), root.defaultLongitude)
  readonly property string configuredTimezone: Model.validTimezone(root.setting("timezone", "Asia/Karachi"))
  readonly property string methodLabel: Model.normalizeMethod(root.setting("method", Model.DEFAULT_METHOD))
  readonly property var methodInfo: Model.methodByLabel(root.methodLabel)
  readonly property int methodId: root.methodInfo.id
  readonly property string school: Model.normalizeSchool(root.setting("school", Model.DEFAULT_SCHOOL))
  readonly property int schoolParam: Model.schoolParam(root.school)
  readonly property string timeFormat: Model.normalizeTimeFormat(root.setting("timeFormat", Model.DEFAULT_TIME_FORMAT))
  readonly property bool showSunrise: Model.normalizeBoolean(root.setting("showSunrise", true), true)
  readonly property int refreshMinutes: Math.max(5, Math.min(1440, Math.round(
    Model.finiteNumber(root.setting("refreshMinutes", 30), 30))))
  readonly property int refreshIntervalMs: root.refreshMinutes * 60 * 1000
  readonly property string configKey: [
    root.latitude.toFixed(5), root.longitude.toFixed(5),
    String(root.methodId), String(root.schoolParam), root.configuredTimezone
  ].join("|")

  // ---- Data and request state ---------------------------------------------

  property var report: null
  property bool ready: false
  property bool fetching: false
  property bool fetchQueued: false
  property string activeRequestKey: ""
  property var monthReportA: null
  property var monthReportB: null
  property bool monthDoneA: true
  property bool monthDoneB: true
  property string errorKey: ""

  property var nowMs: Date.now()
  property int offsetTodayMin: -new Date().getTimezoneOffset()
  property int offsetTomorrowMin: -new Date().getTimezoneOffset()
  property string offsetTz: ""
  property string offsetRequestTz: ""
  property string tzTodayRequested: ""
  property string tzTomorrowRequested: ""
  property int offsetPending: 0
  property string lastTickKey: ""

  property string viewMode: "today"
  property string page: "main"
  property string locationReturnPage: "main"

  // Entrance progress values: 1 is settled; lower values replay a short
  // fade-and-rise when the content changes. Style.duration() makes these
  // instant when motion is reduced.
  property real pageReveal: 1
  property real viewReveal: 1
  property real nextReveal: 1

  property var searchResults: []
  property bool searching: false
  property bool searchQueued: false
  property string searchErrorKey: ""
  property string searchActiveQuery: ""
  property string searchDoneQuery: ""

  // ---- Derived view data ---------------------------------------------------

  readonly property string effectiveTimezone: {
    if (root.report && root.report.key === root.configKey) {
      const reported = Model.validTimezone(root.report.timezone)
      if (reported !== "") return reported
    }
    return root.configuredTimezone
  }
  readonly property string gmtText: Model.gmtOffsetText(root.offsetTodayMin)
  readonly property var locationNow: Model.zonedParts(root.nowMs, root.offsetTodayMin)
  readonly property string todayKey: Model.dateKeyFromParts(root.locationNow.year, root.locationNow.month, root.locationNow.day)
  readonly property var reportDays: root.report && Array.isArray(root.report.days) ? root.report.days : []
  readonly property var todayDay: Model.findDay(root.reportDays, root.todayKey)
  readonly property var nextPrayer: Model.findNextPrayer(
    root.reportDays, root.todayKey, root.offsetTodayMin, root.offsetTomorrowMin, root.nowMs)
  readonly property var prayerWindow: Model.prayerWindow(
    root.reportDays, root.todayKey, root.offsetTodayMin, root.offsetTomorrowMin, root.nowMs)
  readonly property real prayerProgress: root.prayerWindow ? root.prayerWindow.progress : 0
  readonly property string nextAtTimeText: root.nextPrayer
    ? root.displayTime(root.nextPrayer.day.timings[root.nextPrayer.key]) : ""
  readonly property string nextSignature: root.nextPrayer
    ? root.nextPrayer.dateKey + "|" + root.nextPrayer.key : ""
  readonly property string currentKey: Model.currentPrayerKey(root.todayDay, root.offsetTodayMin, root.nowMs)
  readonly property var tilesModel: root.showSunrise
    ? Model.PRAYERS : Model.PRAYERS.filter(function(entry) { return entry.prayer })
  readonly property int tileCount: root.tilesModel.length
  readonly property var upcoming: Model.upcomingDays(root.reportDays, root.todayKey, 30)
  readonly property bool hasData: root.report !== null && root.report.key === root.configKey
    && root.todayDay !== null
  readonly property bool showLoading: !root.hasData && root.errorKey === ""
  readonly property string reportMethodName: root.report && root.report.methodName
    ? root.report.methodName : ""
  readonly property string basedOnName: root.reportMethodName !== ""
    ? root.reportMethodName : root.methodInfo.name
  readonly property string schoolI18nKey: root.school === "Hanafi" ? "school.Hanafi" : "school.Standard"

  readonly property string pageTitle: root.page === "settings" ? strings.t("settings.title")
    : root.page === "method" ? strings.t("settings.methodTitle")
    : root.page === "location" ? strings.t("location.title") : ""
  readonly property string nowInLine: strings.t("header.nowIn")
    .arg(root.formatClock(root.locationNow.hour * 60 + root.locationNow.minute)).arg(root.city)
  readonly property string heroGregorianLine: {
    var dateObject = root.todayDay
      ? new Date(root.todayDay.year, root.todayDay.month - 1, root.todayDay.day, 12)
      : new Date(root.locationNow.year, root.locationNow.month - 1, root.locationNow.day, 12)
    return dateObject.toLocaleDateString(root.labelLocale, "dddd, d MMMM yyyy")
  }
  // The Hijri date is kept separate from the Gregorian caption so it can be
  // given its own accented badge: distinctive, but quieter than the countdown.
  readonly property string hijriDateText: root.todayDay && root.todayDay.hijri
    ? String(root.todayDay.hijri) : ""
  readonly property string nextLabelLine: root.nextPrayer
    ? strings.t("next.label").arg(root.prayerName(root.nextPrayer.key)) : ""
  readonly property string nextWhenText: root.nextPrayer
    ? (root.nextPrayer.isTomorrow ? strings.t("common.tomorrow") : strings.t("common.today")) : ""
  readonly property string countdownText: root.nextPrayer
    ? root.localizeDigits(Model.formatCountdown(root.nextPrayer.secondsLeft)) : ""
  readonly property string updatedLabel: {
    if (!root.report || !root.report.fetchedAt) return ""
    var date = new Date(root.report.fetchedAt)
    return root.formatClock(date.getHours() * 60 + date.getMinutes())
  }
  readonly property string statusLine: {
    if (root.fetching) return strings.t("status.updating")
    if (root.errorKey === "error.partial") return strings.t(root.errorKey)
    if (root.errorKey !== "" && root.hasData) return strings.t("error.stale")
    if (root.updatedLabel !== "") return strings.t("status.updated").arg(root.updatedLabel)
    return ""
  }
  readonly property bool statusIsError: root.errorKey !== "" && !root.fetching
  readonly property string basedOnLine: strings.t("footer.basedOn")
    .arg(root.basedOnName).arg(strings.t(root.schoolI18nKey))
  readonly property string timezoneLine: strings.t("footer.timezone")
    .arg(root.effectiveTimezone !== "" ? root.effectiveTimezone : strings.t("timezone.local"))
    .arg(root.gmtText)

  readonly property string searchQuery: Model.cleanText(citySearchField ? citySearchField.text : "", 80)
  readonly property bool searchHintVisible: root.searchQuery === ""
  readonly property bool searchNeedMoreVisible: root.searchQuery.length === 1
  readonly property bool searchNoResultsVisible: root.searchQuery.length >= 2
    && !root.searching && root.searchErrorKey === "" && root.searchResults.length === 0
    && root.searchDoneQuery === root.searchQuery

  // ---- Localization-aware display helpers ----------------------------------

  function localizeDigits(value) {
    return String(value === null || value === undefined ? "" : value)
      .replace(/[0-9]/g, function(digit) { return Commons.I18n.formatNumber(Number(digit)) })
  }

  function localizeTimeText(value) {
    return root.localizeDigits(value)
      .replace(/ am$/, " " + strings.t("time.am"))
      .replace(/ pm$/, " " + strings.t("time.pm"))
  }

  function formatClock(minutes) {
    return root.localizeTimeText(Model.formatClock(minutes, root.timeFormat))
  }

  function displayTime(raw) {
    var minutes = Model.parseTime(raw)
    return minutes === null ? "--" : root.formatClock(minutes)
  }

  function prayerName(key) {
    return strings.t("prayer." + key, String(key || ""))
  }

  function timeFor(day, key) {
    if (!day || !day.timings) return "--"
    return root.displayTime(day.timings[key])
  }

  function shortDate(day) {
    if (!day) return ""
    var dateObject = new Date(day.year, day.month - 1, day.day, 12)
    return dateObject.toLocaleDateString(root.labelLocale, "ddd d MMM")
  }

  function timeFormatI18nKey(value) {
    return Model.normalizeTimeFormat(value) === "24-hour" ? "time.format24" : "time.format12"
  }

  function curlArgs(url) {
    return [
      "curl", "-fsS", "--max-time", "12",
      "--max-filesize", String(Model.MAX_RESPONSE_BYTES),
      "-A", "OmaPrayerClock/1.0 (Omarchy prayer times plugin)",
      url
    ]
  }

  // ---- Settings persistence ------------------------------------------------

  function saveSettings(changes) {
    var entry = {}
    var current = root.settings || ({})
    for (const key in current) {
      if (key !== "id") entry[key] = current[key]
    }
    entry.id = root.moduleName || "io.github.ali-farhad.omaprayerclock"
    for (const name in changes) entry[name] = changes[name]
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  // ---- Panel and page lifecycle --------------------------------------------

  function resetScroll() {
    panelScroll.contentY = 0
  }

  function focusCurrentPage() {
    if (root.page === "location" && citySearchField) {
      citySearchField.forceActiveFocus()
    } else if (keyCatcher) {
      keyCatcher.forceActiveFocus()
    }
  }

  function revealPage() {
    root.pageReveal = 0.2
    pageRevealAnim.restart()
  }

  function revealView() {
    root.viewReveal = 0.2
    viewRevealAnim.restart()
  }

  function revealNext() {
    root.nextReveal = 0.2
    nextRevealAnim.restart()
  }

  function goToPage(next) {
    if (root.page !== next) {
      root.page = next
      root.revealPage()
    }
    root.resetScroll()
    Qt.callLater(root.focusCurrentPage)
  }

  function setView(name) {
    var wanted = String(name || "").toLowerCase()
    var next = (wanted === "month" || wanted === "30" || wanted === "30 days" || wanted === "30-days")
      ? "month" : "today"
    if (root.viewMode !== next) {
      root.viewMode = next
      root.revealView()
    }
    root.resetScroll()
    return root.viewMode
  }

  function open() {
    root.goToPage("main")
    root.controller.show()
  }

  function openSettingsPage() {
    root.goToPage("settings")
    root.controller.show()
  }

  function openPage(name) {
    var wanted = String(name || "").toLowerCase()
    if (wanted === "location") {
      root.openLocation("main")
      root.controller.show()
      return "ok"
    }
    if (wanted !== "main" && wanted !== "settings" && wanted !== "method")
      return "unknown page: " + wanted
    root.goToPage(wanted)
    root.controller.show()
    return "ok"
  }

  function close() {
    searchDebounce.stop()
    root.controller.hide()
  }

  function backFromPage() {
    if (root.page === "method") root.goToPage("settings")
    else if (root.page === "location") root.goToPage(root.locationReturnPage === "settings" ? "settings" : "main")
    else root.goToPage("main")
  }

  function openLocation(returnPage) {
    root.locationReturnPage = returnPage === "settings" ? "settings" : "main"
    root.goToPage("location")
  }

  function handleKey(text) {
    var key = String(text || "").toLowerCase()
    if (key === "r") root.refresh()
    else if (key === "t") root.setView("today")
    else if (key === "m" || key === "3") root.setView("month")
    else if (key === "/" || key === "c") root.openLocation("main")
    else if (key === "s" || key === ",") root.goToPage("settings")
  }

  function handleCloseRequest() {
    if (root.page !== "main") root.backFromPage()
    else root.close()
  }

  // ---- Calendar fetching ---------------------------------------------------

  function refreshOffsets() {
    var tz = root.effectiveTimezone
    if (tz === "" || !Model.validTimezone(tz)) {
      root.offsetRequestTz = ""
      root.offsetTz = ""
      root.tzTodayRequested = ""
      root.tzTomorrowRequested = ""
      root.offsetPending = 0
      root.offsetTodayMin = -new Date().getTimezoneOffset()
      root.offsetTomorrowMin = root.offsetTodayMin
      return
    }
    root.offsetRequestTz = tz
    root.offsetTz = tz
    root.tzTodayRequested = tz
    root.tzTomorrowRequested = tz
    root.offsetPending = 2
    tzTodayProc.command = ["env", "TZ=" + tz, "date", "+%z"]
    tzTomorrowProc.command = ["env", "TZ=" + tz, "date", "-d", "tomorrow", "+%z"]
    tzTodayProc.running = true
    tzTomorrowProc.running = true
  }

  function offsetFinished(isToday, exitCode, output) {
    var requested = isToday ? root.tzTodayRequested : root.tzTomorrowRequested
    if (requested === "" || requested !== root.offsetRequestTz) return
    var parsed = exitCode === 0 ? Model.parseIsoOffset(output) : null
    var fallback = -new Date().getTimezoneOffset()
    var value = parsed === null ? fallback : parsed
    if (isToday) root.offsetTodayMin = value
    else root.offsetTomorrowMin = value
    root.offsetPending = Math.max(0, root.offsetPending - 1)
    if (root.offsetPending === 0 && root.ready && root.report && !root.fetching
        && root.report.key === root.configKey && root.todayDay === null) {
      Qt.callLater(root.refresh)
    }
  }

  function refreshIfStale() {
    if (root.fetching) return
    if (!root.report || root.report.key !== root.configKey
        || Date.now() - root.report.fetchedAt >= root.refreshIntervalMs
        || root.todayDay === null) {
      root.refresh()
    }
  }

  function refresh() {
    if (root.fetching) {
      root.fetchQueued = true
      return
    }
    if (!Model.validCoordinates(root.latitude, root.longitude)) {
      root.report = null
      root.errorKey = "error.location"
      return
    }
    var anchor = Model.zonedParts(Date.now(), root.offsetTodayMin)
    var nextMonth = new Date(anchor.year, anchor.month, 1, 12)
    var urlA = Model.calendarUrl(root.latitude, root.longitude, root.methodId, root.school,
      root.configuredTimezone, anchor.year, anchor.month)
    var urlB = Model.calendarUrl(root.latitude, root.longitude, root.methodId, root.school,
      root.configuredTimezone, nextMonth.getFullYear(), nextMonth.getMonth() + 1)
    if (urlA === "" || urlB === "") {
      root.report = null
      root.errorKey = "error.location"
      return
    }
    root.errorKey = ""
    root.fetchQueued = false
    root.activeRequestKey = root.configKey
    root.monthReportA = null
    root.monthReportB = null
    root.monthDoneA = false
    root.monthDoneB = false
    root.fetching = true
    monthProcA.command = root.curlArgs(urlA)
    monthProcB.command = root.curlArgs(urlB)
    monthProcA.running = true
    monthProcB.running = true
  }

  function monthFinished(which, exitCode, output) {
    var parsed = exitCode === 0 ? Model.parseCalendar(output) : null
    if (which === "a") {
      if (root.monthDoneA) return
      root.monthDoneA = true
      root.monthReportA = parsed
    } else {
      if (root.monthDoneB) return
      root.monthDoneB = true
      root.monthReportB = parsed
    }
    if (root.monthDoneA && root.monthDoneB) root.finishFetch()
  }

  function finishFetch() {
    root.fetching = false
    var requestKey = root.activeRequestKey
    if (root.fetchQueued || requestKey !== root.configKey) {
      root.fetchQueued = false
      if (requestKey !== root.configKey) root.report = null
      Qt.callLater(root.refresh)
      return
    }
    var okCount = 0
    var days = []
    var apiTimezone = ""
    var apiMethod = ""
    var reports = [root.monthReportA, root.monthReportB]
    for (let i = 0; i < reports.length; i++) {
      const month = reports[i]
      if (!month || !Array.isArray(month.days) || month.days.length === 0) continue
      okCount++
      days = Model.mergeDays(days, month.days)
      if (apiTimezone === "") apiTimezone = Model.validTimezone(month.timezone)
      if (apiMethod === "" && month.methodName) apiMethod = month.methodName
    }
    var now = Date.now()
    var local = Model.zonedParts(now, root.offsetTodayMin)
    var keyNow = Model.dateKeyFromParts(local.year, local.month, local.day)
    if (okCount > 0 && Model.findDay(days, keyNow) !== null) {
      root.report = {
        key: requestKey,
        days: days,
        timezone: apiTimezone,
        methodName: apiMethod,
        fetchedAt: now
      }
      root.errorKey = okCount < 2 ? "error.partial" : ""
      root.refreshOffsets()
      return
    }
    if (!root.report || root.report.key !== requestKey) root.report = null
    root.errorKey = "error.fetch"
  }

  function tick() {
    root.nowMs = Date.now()
    var key = root.todayKey
    if (key !== root.lastTickKey) {
      root.lastTickKey = key
      root.refreshOffsets()
      if (!root.fetching && (!root.report || root.report.key !== root.configKey
          || root.todayDay === null
          || Date.now() - root.report.fetchedAt >= root.refreshIntervalMs)) root.refresh()
    }
  }

  // ---- Location search -----------------------------------------------------

  function onSearchTextChanged() {
    var query = Model.cleanText(citySearchField.text, 80)
    root.searchErrorKey = ""
    if (query !== root.searchDoneQuery) root.searchResults = []
    if (query.length < 2) {
      searchDebounce.stop()
      root.searchDoneQuery = ""
      root.searchActiveQuery = ""
      return
    }
    searchDebounce.restart()
  }

  function runSearch() {
    var query = Model.cleanText(citySearchField.text, 80)
    if (query.length < 2) return
    if (geocodeProc.running) {
      root.searchQueued = true
      return
    }
    var url = Model.geocodeUrl(query)
    if (url === "") return
    root.searchQueued = false
    root.searching = true
    root.searchErrorKey = ""
    root.searchActiveQuery = query
    geocodeProc.command = root.curlArgs(url)
    geocodeProc.running = true
  }

  function searchFinished(exitCode, output) {
    var query = Model.cleanText(citySearchField.text, 80)
    if (root.searchQueued || query !== root.searchActiveQuery) {
      root.searchQueued = false
      if (query.length >= 2) {
        Qt.callLater(root.runSearch)
      } else {
        root.searching = false
      }
      return
    }
    root.searching = false
    if (exitCode !== 0) {
      root.searchResults = []
      root.searchErrorKey = "location.searchFailed"
      root.searchDoneQuery = query
      return
    }
    root.searchResults = Model.parseGeocode(output)
    root.searchDoneQuery = query
    root.searchErrorKey = ""
  }

  function chooseFirstSearchResult() {
    if (root.searchResults.length > 0) root.chooseLocation(root.searchResults[0])
    else {
      searchDebounce.stop()
      root.runSearch()
    }
  }

  function chooseLocation(result) {
    if (!result) return
    searchDebounce.stop()
    root.searchQueued = false
    root.searchResults = []
    root.searchDoneQuery = ""
    root.searchErrorKey = ""
    root.searchActiveQuery = ""
    if (citySearchField) citySearchField.text = ""
    root.saveSettings({
      city: result.name,
      country: result.country,
      admin1: result.admin1,
      latitude: result.latitude,
      longitude: result.longitude,
      timezone: result.timezone
    })
    root.goToPage("main")
  }

  function chooseMethod(label) {
    root.saveSettings({ method: Model.normalizeMethod(label) })
    root.goToPage("settings")
  }

  // ---- Live lifecycle ------------------------------------------------------

  Component.onCompleted: {
    root.lastTickKey = root.todayKey
    root.ready = true
    root.refreshOffsets()
    root.refresh()
  }

  onConfigKeyChanged: {
    if (!root.ready) return
    if (root.report && root.report.key !== root.configKey) root.report = null
    root.errorKey = ""
    root.refreshOffsets()
    Qt.callLater(root.refresh)
  }

  onOpenedChanged: {
    if (root.opened) {
      root.nowMs = Date.now()
      root.lastTickKey = root.todayKey
      root.refreshOffsets()
      root.refreshIfStale()
      root.resetScroll()
      Qt.callLater(root.focusCurrentPage)
    } else {
      searchDebounce.stop()
    }
  }

  onHasDataChanged: {
    if (!root.hasData) return
    root.revealView()
    root.revealNext()
  }

  onNextSignatureChanged: {
    if (root.hasData && root.nextSignature !== "") root.revealNext()
  }

  // Short, quiet entrances: new content rises a few pixels and fades in.
  NumberAnimation {
    id: pageRevealAnim
    target: root
    property: "pageReveal"
    from: 0.2
    to: 1
    duration: Style.duration(190)
    easing.type: Easing.OutCubic
  }

  NumberAnimation {
    id: viewRevealAnim
    target: root
    property: "viewReveal"
    from: 0.2
    to: 1
    duration: Style.duration(240)
    easing.type: Easing.OutCubic
  }

  NumberAnimation {
    id: nextRevealAnim
    target: root
    property: "nextReveal"
    from: 0.2
    to: 1
    duration: Style.duration(300)
    easing.type: Easing.OutCubic
  }

  // A slow breath on the next-prayer dot, never a blink.
  SequentialAnimation {
    id: nextDotPulse
    running: root.opened && root.hasData && !Style.reduceMotion && Style.duration(100) > 0
    loops: Animation.Infinite
    onRunningChanged: if (!running) nextDot.opacity = 1

    NumberAnimation {
      target: nextDot
      property: "opacity"
      from: 1
      to: 0.35
      duration: Style.duration(1500)
      easing.type: Easing.InOutSine
    }

    NumberAnimation {
      target: nextDot
      property: "opacity"
      from: 0.35
      to: 1
      duration: Style.duration(1500)
      easing.type: Easing.InOutSine
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Timer {
    id: countdownTimer
    interval: 1000
    repeat: true
    running: root.opened
    onTriggered: root.tick()
  }

  Timer {
    id: searchDebounce
    interval: 350
    repeat: false
    onTriggered: root.runSearch()
  }

  Process {
    id: monthProcA
    stdout: StdioCollector {
      id: monthOutA
      waitForEnd: true
    }
    onExited: function(exitCode) { root.monthFinished("a", exitCode, monthOutA.text) }
  }

  Process {
    id: monthProcB
    stdout: StdioCollector {
      id: monthOutB
      waitForEnd: true
    }
    onExited: function(exitCode) { root.monthFinished("b", exitCode, monthOutB.text) }
  }

  Process {
    id: geocodeProc
    stdout: StdioCollector {
      id: geocodeOut
      waitForEnd: true
    }
    onExited: function(exitCode) { root.searchFinished(exitCode, geocodeOut.text) }
  }

  Process {
    id: tzTodayProc
    stdout: StdioCollector {
      id: tzTodayOut
      waitForEnd: true
    }
    onExited: function(exitCode) { root.offsetFinished(true, exitCode, tzTodayOut.text) }
  }

  Process {
    id: tzTomorrowProc
    stdout: StdioCollector {
      id: tzTomorrowOut
      waitForEnd: true
    }
    onExited: function(exitCode) { root.offsetFinished(false, exitCode, tzTomorrowOut.text) }
  }

  // ---- Panel surface -------------------------------------------------------

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(540))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight, Style.space(800))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.page === "location"
      onCloseRequested: root.handleCloseRequest()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) { root.handleKey(text) }

      Flickable {
        id: panelScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }

        Column {
          id: contentColumn
          width: panelScroll.width
          spacing: Style.space(10)

          // ---- Header: brand tile + title + icon actions -----------------------

          RowLayout {
            id: topHeader
            width: parent.width
            spacing: Style.space(6)

            Item {
              visible: root.page !== "main"
              implicitWidth: visible ? backButton.width : 0
              implicitHeight: backButton.height

              PanelActionButton {
                id: backButton
                iconText: root.glyphChevronLeft
                tooltipText: strings.t("action.back")
                size: Style.space(26)
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.body
                onClicked: root.backFromPage()
              }
            }

            Item {
              visible: root.page === "main"
              implicitWidth: visible ? brandTile.width + Style.space(8) : 0
              implicitHeight: brandTile.height

              BorderSurface {
                id: brandTile
                width: Style.space(26)
                height: Style.space(26)
                radius: Math.max(0, Style.cornerRadius - 2)
                color: Style.normalFillFor(root.foreground, root.accent, root.urgent)
                borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

                PlainText {
                  anchors.centerIn: parent
                  text: root.glyphMosque
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.subtitle
                }
              }
            }

            PlainText {
              text: root.page === "main" ? strings.t("plugin.name") : root.pageTitle
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
              Layout.alignment: Qt.AlignVCenter
            }

            Item {
              Layout.fillWidth: true
              implicitHeight: 1
            }

            PanelActionButton {
              visible: root.page === "main"
              iconText: root.fetching ? root.glyphLoading : root.glyphRefresh
              tooltipText: strings.t("action.refreshTooltip")
              size: Style.space(26)
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.body
              Layout.alignment: Qt.AlignVCenter
              onClicked: root.refresh()
            }

            PanelActionButton {
              visible: root.page === "main"
              iconText: root.glyphCog
              tooltipText: strings.t("action.settingsTooltip")
              size: Style.space(26)
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.body
              Layout.alignment: Qt.AlignVCenter
              onClicked: root.openSettingsPage()
            }

            PanelActionButton {
              visible: root.page === "settings"
              iconText: root.glyphCheck
              tooltipText: strings.t("action.done")
              size: Style.space(26)
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.body
              Layout.alignment: Qt.AlignVCenter
              onClicked: root.goToPage("main")
            }
          }

          // ---- Main card: one bordered surface ---------------------------------

          BorderSurface {
            id: mainCard
            visible: root.page === "main"
            width: parent.width
            implicitHeight: visible
              ? mainCardColumn.implicitHeight + Style.space(28) + borderTop + borderBottom : 0
            radius: Style.cornerRadius
            color: Util.alpha(root.foreground, 0.035)
            borderSpec: Border.flat(Util.alpha(root.foreground, 0.10), Math.max(1, Style.normalBorderWidth))
            opacity: root.pageReveal
            transform: Translate { y: (1 - root.pageReveal) * Style.space(5) }

            Column {
              id: mainCardColumn
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.leftMargin: Style.space(14) + parent.borderLeft
              anchors.rightMargin: Style.space(14) + parent.borderRight
              anchors.topMargin: Style.space(14) + parent.borderTop
              spacing: Style.space(12)

              // Place heading: city and date on the left, the round location
              // button on the right.
              RowLayout {
                id: placeHeader
                width: parent.width
                spacing: Style.space(10)

                Item {
                  Layout.fillWidth: true
                  Layout.alignment: Qt.AlignVCenter
                  implicitHeight: placeLabels.implicitHeight

                  Column {
                    id: placeLabels
                    width: parent.width
                    spacing: Style.space(1)

                    PlainText {
                      width: parent.width
                      text: root.locationLine
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.subtitle
                      font.bold: true
                      elide: Text.ElideRight
                    }

                    PlainText {
                      width: parent.width
                      text: root.nowInLine
                      color: Util.alpha(root.foreground, 0.62)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                    }
                  }

                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.openLocation("main")
                  }
                }

                CircleAction {
                  size: Style.space(32)
                  iconText: root.glyphMapMarker
                  tooltipText: strings.t("action.changeLocation")
                  Layout.alignment: Qt.AlignVCenter
                  onClicked: root.openLocation("main")
                }
              }

              // Countdown-first prayer hero: the remaining time is the largest
              // readout, with a circular ring showing progress through the
              // current prayer window (previous prayer -> next prayer).
              Item {
                id: nextHeroWrap
                visible: root.hasData && root.nextPrayer !== null
                width: parent.width
                height: nextHero.implicitHeight
                opacity: root.nextReveal
                transform: Translate { y: (1 - root.nextReveal) * Style.space(6) }

                RowLayout {
                  id: nextHero
                  width: parent.width
                  spacing: Style.space(14)

                Column {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  Layout.alignment: Qt.AlignVCenter
                  spacing: Style.space(4)

                  Row {
                    spacing: Style.space(6)

                    Rectangle {
                      id: nextDot
                      width: Style.space(6)
                      height: width
                      radius: width / 2
                      color: root.accent
                      anchors.verticalCenter: parent.verticalCenter
                      opacity: 1
                    }

                    PlainText {
                      anchors.verticalCenter: parent.verticalCenter
                      text: root.nextLabelLine
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                      font.letterSpacing: 0.8
                    }
                  }

                  RowLayout {
                    spacing: Style.space(8)

                    PlainText {
                      text: root.countdownText
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Math.round(Style.font.displayLarge * 2.0)
                      font.weight: Font.Light
                      Layout.alignment: Qt.AlignBottom
                    }

                    PlainText {
                      text: strings.t("next.remaining")
                      color: Util.alpha(root.foreground, 0.62)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      Layout.alignment: Qt.AlignBottom
                      Layout.bottomMargin: Style.space(10)
                    }
                  }

                  Row {
                    spacing: Style.space(5)

                    PlainText {
                      text: strings.t("next.atTime").arg(root.nextAtTimeText)
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                    }

                    PlainText {
                      text: "·"
                      color: Util.alpha(root.foreground, 0.45)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }

                    PlainText {
                      text: root.nextWhenText
                      color: Util.alpha(root.foreground, 0.62)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }

                Item {
                  id: prayerRing
                  Layout.preferredWidth: Style.space(112)
                  Layout.preferredHeight: Style.space(112)
                  Layout.alignment: Qt.AlignVCenter
                  implicitWidth: Style.space(112)
                  implicitHeight: Style.space(112)

                  property real progress: root.prayerProgress
                  Behavior on progress {
                    NumberAnimation {
                      duration: Style.duration(520)
                      easing.type: Easing.OutCubic
                    }
                  }

                  Canvas {
                    id: ringCanvas
                    anchors.fill: parent

                    property real ringProgress: prayerRing.progress
                    property color inkColor: root.foreground
                    property color accentColor: root.accent
                    onRingProgressChanged: requestPaint()
                    onInkColorChanged: requestPaint()
                    onAccentColorChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onHeightChanged: requestPaint()

                    function rgba(color, alpha) {
                      return "rgba(" + Math.round(color.r * 255) + ","
                        + Math.round(color.g * 255) + ","
                        + Math.round(color.b * 255) + ","
                        + Math.max(0, Math.min(1, alpha * color.a)).toFixed(3) + ")"
                    }

                    onPaint: {
                      var ctx = getContext("2d")
                      ctx.clearRect(0, 0, width, height)
                      var cx = width / 2
                      var cy = height / 2
                      var stroke = Math.max(2, Style.space(4))
                      var radius = Math.max(1, Math.min(cx, cy) - stroke / 2 - Style.space(4))
                      var ink = Qt.color(inkColor)
                      var accent = Qt.color(accentColor)

                      // Soft accent halo behind the ring.
                      var halo = ctx.createRadialGradient(cx, cy, radius * 0.35, cx, cy, radius * 1.28)
                      halo.addColorStop(0, rgba(accent, 0.16))
                      halo.addColorStop(0.6, rgba(accent, 0.05))
                      halo.addColorStop(1, rgba(accent, 0))
                      ctx.fillStyle = halo
                      ctx.beginPath()
                      ctx.arc(cx, cy, radius * 1.28, 0, Math.PI * 2)
                      ctx.fill()

                      // Full track.
                      ctx.lineWidth = stroke
                      ctx.lineCap = "round"
                      ctx.strokeStyle = rgba(ink, 0.12)
                      ctx.beginPath()
                      ctx.arc(cx, cy, radius, 0, Math.PI * 2)
                      ctx.stroke()

                      // Elapsed portion and its marker.
                      var amount = Math.max(0, Math.min(1, ringProgress))
                      if (amount > 0.001) {
                        let start = -Math.PI / 2
                        let end = start + Math.PI * 2 * amount
                        ctx.strokeStyle = rgba(accent, 0.95)
                        ctx.beginPath()
                        ctx.arc(cx, cy, radius, start, end, false)
                        ctx.stroke()

                        let px = cx + Math.cos(end) * radius
                        let py = cy + Math.sin(end) * radius
                        ctx.fillStyle = rgba(accent, 0.22)
                        ctx.beginPath()
                        ctx.arc(px, py, stroke * 2.2, 0, Math.PI * 2)
                        ctx.fill()
                        ctx.fillStyle = rgba(ink, 0.95)
                        ctx.beginPath()
                        ctx.arc(px, py, stroke * 0.85, 0, Math.PI * 2)
                        ctx.fill()
                      }
                    }
                  }

                  Column {
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: Style.space(1)

                    PlainText {
                      width: parent.width
                      horizontalAlignment: Text.AlignHCenter
                      text: root.prayerName(root.nextPrayer ? root.nextPrayer.key : "")
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }

                    PlainText {
                      width: parent.width
                      horizontalAlignment: Text.AlignHCenter
                      text: root.nextAtTimeText
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.title
                      font.bold: true
                    }
                  }
                }
              }
              }

              // Date strip: both calendars sit together below the countdown,
              // away from the location header. The Hijri date gets its own
              // accented plaque: distinctive without competing with the time.
              RowLayout {
                id: dateRow
                width: parent.width
                height: Style.space(26)
                spacing: Style.space(8)
                opacity: root.nextReveal

                RowLayout {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  Layout.alignment: Qt.AlignVCenter
                  spacing: Style.space(5)

                  PlainText {
                    text: root.glyphCalendar
                    color: Util.alpha(root.foreground, 0.62)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    Layout.alignment: Qt.AlignVCenter
                  }

                  PlainText {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    text: root.heroGregorianLine
                    color: Util.alpha(root.foreground, 0.62)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }
                }

                BorderSurface {
                  id: hijriBadge
                  visible: root.hijriDateText !== ""
                  Layout.alignment: Qt.AlignVCenter
                  Layout.preferredWidth: hijriBadge.implicitWidth
                  Layout.minimumWidth: hijriBadge.implicitWidth
                  implicitWidth: hijriBadgeRow.implicitWidth
                    + Style.space(12) + borderLeft + borderRight
                  implicitHeight: hijriBadgeRow.implicitHeight
                    + Style.space(4) + borderTop + borderBottom
                  radius: Style.cornerRadius
                  color: Util.alpha(root.accent, 0.10)
                  borderSpec: Border.flat(Util.alpha(root.accent, 0.38),
                    Math.max(1, Style.normalBorderWidth))

                  RowLayout {
                    id: hijriBadgeRow
                    anchors.centerIn: parent
                    spacing: Style.space(5)

                    PlainText {
                      text: root.glyphStarCrescent
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      Layout.alignment: Qt.AlignVCenter
                    }

                    PlainText {
                      text: root.hijriDateText
                      color: root.accent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      Layout.alignment: Qt.AlignVCenter
                    }
                  }
                }
              }

              Rectangle {
                visible: root.hasData
                width: parent.width
                height: Style.spacing.hairline
                color: Util.alpha(root.foreground, 0.10)
              }

              // View chips and refresh status.
              RowLayout {
                id: viewBar
                visible: root.hasData
                width: parent.width
                spacing: Style.space(8)

                Row {
                  Layout.alignment: Qt.AlignVCenter
                  spacing: Style.space(6)

                  ThemeChip {
                    label: strings.t("view.today")
                    selected: root.viewMode === "today"
                    onClicked: root.setView("today")
                  }

                  ThemeChip {
                    label: strings.t("view.month")
                    selected: root.viewMode === "month"
                    onClicked: root.setView("month")
                  }
                }

                PlainText {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  Layout.alignment: Qt.AlignVCenter
                  horizontalAlignment: Text.AlignRight
                  text: root.statusLine
                  color: root.statusIsError ? root.urgent : Util.alpha(root.foreground, 0.62)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }
              }

              // Today: one tile per prayer, with the current prayer window
              // shown as an inverted solid tile.
              Row {
                id: tilesRow
                visible: root.hasData && root.viewMode === "today"
                width: parent.width
                height: visible ? Style.space(74) : 0
                spacing: Style.space(6)
                opacity: root.viewReveal
                transform: Translate { y: (1 - root.viewReveal) * Style.space(5) }

                Repeater {
                  model: root.tilesModel

                  PrayerTile {
                    required property var modelData
                    width: Math.max(1, (tilesRow.width - tilesRow.spacing * (root.tileCount - 1)) / root.tileCount)
                    height: tilesRow.height
                    prayerKey: String(modelData.key)
                    prayerName: root.prayerName(modelData.key)
                    timeText: root.timeFor(root.todayDay, modelData.key)
                    current: modelData.prayer && root.currentKey === modelData.key
                    muted: !modelData.prayer
                  }
                }
              }

              // 30 days: compact table of the days ahead.
              Column {
                id: monthTable
                visible: root.hasData && root.viewMode === "month"
                width: parent.width
                spacing: Style.space(2)
                opacity: root.viewReveal
                transform: Translate { y: (1 - root.viewReveal) * Style.space(5) }

                readonly property real inset: 0
                readonly property real innerWidth: Math.max(1, width - inset * 2)
                readonly property real dateColWidth: Math.round(innerWidth * 0.27)
                readonly property real timeColWidth: Math.max(1,
                  (innerWidth - dateColWidth - Style.space(3) * root.tileCount) / Math.max(1, root.tileCount))

                Row {
                  x: monthTable.inset
                  width: monthTable.innerWidth
                  height: Style.space(24)
                  spacing: Style.space(3)

                  PlainText {
                    width: monthTable.dateColWidth
                    height: parent ? parent.height : 0
                    verticalAlignment: Text.AlignVCenter
                    text: strings.t("table.date")
                    color: Util.alpha(root.foreground, 0.62)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: true
                    elide: Text.ElideRight
                  }

                  Repeater {
                    model: root.tilesModel

                    PlainText {
                      required property var modelData
                      height: parent ? parent.height : 0
                      verticalAlignment: Text.AlignVCenter
                      width: monthTable.timeColWidth
                      horizontalAlignment: Text.AlignRight
                      text: root.prayerName(modelData.key)
                      color: modelData.prayer && root.currentKey === modelData.key
                        ? root.accent : Util.alpha(root.foreground, 0.62)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      font.bold: true
                      elide: Text.ElideRight
                    }
                  }
                }

                Rectangle {
                  width: parent.width
                  height: Style.spacing.hairline
                  color: Util.alpha(root.foreground, 0.10)
                }

                Repeater {
                  model: root.upcoming

                  Rectangle {
                    id: dayRow
                    required property var modelData
                    readonly property bool isToday: modelData.dateKey === root.todayKey
                    width: monthTable.width
                    height: Style.space(28)
                    radius: Style.cornerRadius
                    color: dayRow.isToday
                      ? Style.selectedFillFor(root.foreground, root.accent, root.urgent)
                      : (dayMouse.containsMouse
                        ? Style.hoverFillFor(root.foreground, root.accent, root.urgent) : "transparent")

                    Behavior on color { ColorAnimation { duration: Style.duration(100) } }

                    Row {
                      x: monthTable.inset
                      width: monthTable.innerWidth
                      height: parent.height
                      spacing: Style.space(3)

                      PlainText {
                        width: monthTable.dateColWidth
                        height: parent ? parent.height : 0
                        verticalAlignment: Text.AlignVCenter
                        text: (dayRow.isToday ? strings.t("common.today") + " · " : "") + root.shortDate(dayRow.modelData)
                        color: dayRow.isToday ? root.foreground : Util.alpha(root.foreground, 0.62)
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.bodySmall
                        font.bold: dayRow.isToday
                        elide: Text.ElideRight
                      }

                      Repeater {
                        model: root.tilesModel

                        PlainText {
                          required property var modelData
                          height: parent ? parent.height : 0
                          verticalAlignment: Text.AlignVCenter
                          width: monthTable.timeColWidth
                          horizontalAlignment: Text.AlignRight
                          text: root.timeFor(dayRow.modelData, modelData.key)
                          color: modelData.prayer && root.currentKey === modelData.key && dayRow.isToday
                            ? root.accent : root.foreground
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.bodySmall
                          font.bold: modelData.prayer && root.currentKey === modelData.key && dayRow.isToday
                          elide: Text.ElideRight
                        }
                      }
                    }

                    MouseArea {
                      id: dayMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      acceptedButtons: Qt.NoButton
                    }
                  }
                }
              }

              // Attribution and calculator details inside the card.
              Column {
                id: footerBlock
                visible: root.hasData
                width: parent.width
                spacing: Style.space(10)

                Rectangle {
                  width: parent.width
                  height: Style.spacing.hairline
                  color: Util.alpha(root.foreground, 0.10)
                }

                RowLayout {
                  width: parent.width
                  spacing: Style.space(8)

                  Column {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: Style.space(2)

                    PlainText {
                      width: parent.width
                      text: root.basedOnLine
                      color: Util.alpha(root.foreground, 0.62)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.bodySmall
                      elide: Text.ElideRight
                    }

                    PlainText {
                      width: parent.width
                      text: root.timezoneLine
                      color: Util.alpha(root.foreground, 0.58)
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                    }
                  }

                  PlainText {
                    Layout.alignment: Qt.AlignBottom
                    text: strings.t("footer.data")
                    color: Util.alpha(root.foreground, 0.45)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                }
              }

              // Loading state, before the first successful fetch.
              Column {
                id: loadingBlock
                visible: root.showLoading
                width: parent.width
                spacing: Style.space(8)
                topPadding: Style.space(18)
                bottomPadding: Style.space(18)

                PlainText {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: root.glyphLoading
                  color: Util.alpha(root.foreground, 0.62)
                  font.family: root.fontFamily
                  font.pixelSize: Style.space(30)

                  RotationAnimator on rotation {
                    running: root.fetching && !Style.reduceMotion
                    from: 0
                    to: 360
                    duration: Style.duration(900)
                    loops: Animation.Infinite
                  }
                }

                PlainText {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  wrapMode: Text.WordWrap
                  text: strings.t("loading.fetching").arg(root.city)
                  color: Util.alpha(root.foreground, 0.62)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              // Error state, when nothing has loaded for this configuration yet.
              Column {
                id: errorBlock
                visible: !root.hasData && !root.fetching && root.errorKey !== ""
                  && root.errorKey !== "error.partial"
                width: parent.width
                spacing: Style.space(10)

                BorderSurface {
                  width: parent.width
                  implicitHeight: errorRow.implicitHeight + Style.space(16) + borderTop + borderBottom
                  radius: Style.cornerRadius
                  color: Util.alpha(root.urgent, 0.10)
                  borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

                  RowLayout {
                    id: errorRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.space(10) + parent.borderLeft
                    anchors.rightMargin: Style.space(10) + parent.borderRight
                    spacing: Style.space(8)

                    PlainText {
                      text: root.glyphAlert
                      color: root.urgent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      Layout.alignment: Qt.AlignVCenter
                    }

                    Column {
                      Layout.fillWidth: true
                      Layout.alignment: Qt.AlignVCenter
                      spacing: Style.space(2)

                      PlainText {
                        width: parent.width
                        text: strings.t("error.title")
                        color: root.foreground
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.body
                        font.bold: true
                        wrapMode: Text.WordWrap
                      }

                      PlainText {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: strings.t(root.errorKey !== "" ? root.errorKey : "error.fetch")
                        color: Util.alpha(root.foreground, 0.64)
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                      }
                    }
                  }
                }

                PrimaryButton {
                  width: parent.width
                  iconText: root.glyphRefresh
                  label: strings.t("action.retry")
                  onClicked: root.refresh()
                }
              }
            }
          }

          // ---- Location search page ----------------------------------------

          Column {
            id: locationColumn
            visible: root.page === "location"
            width: parent.width
            spacing: Style.space(10)
            opacity: root.pageReveal
            transform: Translate { y: (1 - root.pageReveal) * Style.space(5) }

            RowLayout {
              width: parent.width
              spacing: Style.space(6)

              TextField {
                id: citySearchField
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                placeholderText: strings.t("location.placeholder")
                foreground: root.foreground
                accent: root.accent
                font.family: root.fontFamily
                onTextChanged: root.onSearchTextChanged()

                Keys.onPressed: function(event) {
                  if (event.key === Qt.Key_Escape) {
                    root.backFromPage()
                    event.accepted = true
                  } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    root.chooseFirstSearchResult()
                    event.accepted = true
                  }
                }
              }

              PanelActionButton {
                Layout.alignment: Qt.AlignVCenter
                size: Style.space(32)
                bordered: true
                iconText: root.glyphClose
                tooltipText: strings.t("action.cancel")
                foreground: root.foreground
                fontFamily: root.fontFamily
                fontSize: Style.font.body
                onClicked: root.backFromPage()
              }
            }

            Row {
              visible: root.searching
              spacing: Style.space(6)

              PlainText {
                anchors.verticalCenter: parent.verticalCenter
                text: root.glyphLoading
                color: Util.alpha(root.foreground, 0.62)
                font.family: root.fontFamily
                font.pixelSize: Style.font.body

                RotationAnimator on rotation {
                  running: root.searching && !Style.reduceMotion
                  from: 0
                  to: 360
                  duration: Style.duration(800)
                  loops: Animation.Infinite
                }
              }

              PlainText {
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("location.searching")
                color: Util.alpha(root.foreground, 0.62)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }

            PlainText {
              visible: root.searchHintVisible
              width: parent.width
              wrapMode: Text.WordWrap
              text: strings.t("location.hint")
              color: Util.alpha(root.foreground, 0.62)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            PlainText {
              visible: root.searchNeedMoreVisible
              width: parent.width
              wrapMode: Text.WordWrap
              text: strings.t("location.needMore")
              color: Util.alpha(root.foreground, 0.62)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            PlainText {
              visible: root.searchErrorKey !== ""
              width: parent.width
              wrapMode: Text.WordWrap
              text: strings.t(root.searchErrorKey)
              color: root.urgent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            PlainText {
              visible: root.searchNoResultsVisible
              width: parent.width
              wrapMode: Text.WordWrap
              text: strings.t("location.noResults")
              color: Util.alpha(root.foreground, 0.62)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Column {
              visible: root.searchResults.length > 0 && !root.searching
              width: parent.width
              spacing: Style.space(6)

              Repeater {
                model: root.searchResults

                SearchResultRow {
                  required property var modelData
                  width: locationColumn.width
                  result: modelData
                  onChosen: function(result) { root.chooseLocation(result) }
                }
              }
            }
          }

          // ---- Settings page, arranged in named sections --------------------

          Column {
            id: settingsColumn
            visible: root.page === "settings"
            width: parent.width
            spacing: Style.space(16)
            opacity: root.pageReveal
            transform: Translate { y: (1 - root.pageReveal) * Style.space(5) }

            Column {
              width: parent.width
              spacing: Style.space(8)

              SectionTitle { text: strings.t("settings.sectionLocation") }

              SettingRow {
                iconText: root.glyphMapMarker
                label: strings.t("settings.location")
                value: root.locationLine
                onClicked: root.openLocation("settings")
              }
            }

            Column {
              width: parent.width
              spacing: Style.space(8)

              SectionTitle { text: strings.t("settings.sectionCalculation") }

              SettingRow {
                iconText: root.glyphHandsPray
                label: strings.t("settings.method")
                value: root.methodLabel
                onClicked: root.goToPage("method")
              }

              SettingControlRow {
                label: strings.t("settings.school")
                caption: strings.t(root.school === "Hanafi" ? "school.hanafiCaption" : "school.standardCaption")

                ThemeChip {
                  label: strings.t("school.Standard")
                  selected: root.school === "Standard"
                  onClicked: if (root.school !== "Standard") root.saveSettings({ school: "Standard" })
                }

                ThemeChip {
                  label: strings.t("school.Hanafi")
                  selected: root.school === "Hanafi"
                  onClicked: if (root.school !== "Hanafi") root.saveSettings({ school: "Hanafi" })
                }
              }
            }

            Column {
              width: parent.width
              spacing: Style.space(8)

              SectionTitle { text: strings.t("settings.sectionDisplay") }

              SettingControlRow {
                label: strings.t("settings.timeFormat")
                caption: strings.t("settings.timeFormatCaption")

                ThemeChip {
                  label: root.localizeDigits(strings.t("time.format12"))
                  selected: root.timeFormat === "12-hour"
                  onClicked: if (root.timeFormat !== "12-hour") root.saveSettings({ timeFormat: "12-hour" })
                }

                ThemeChip {
                  label: root.localizeDigits(strings.t("time.format24"))
                  selected: root.timeFormat === "24-hour"
                  onClicked: if (root.timeFormat !== "24-hour") root.saveSettings({ timeFormat: "24-hour" })
                }
              }

              SettingControlRow {
                label: strings.t("settings.sunrise")
                caption: strings.t("settings.sunriseCaption")

                ToggleSwitch {
                  checked: root.showSunrise
                  foreground: root.foreground
                  accent: root.accent
                  onToggled: root.saveSettings({ showSunrise: !root.showSunrise })
                }
              }
            }

            Column {
              width: parent.width
              spacing: Style.space(8)

              SectionTitle { text: strings.t("settings.about") }

              BorderSurface {
                width: parent.width
                implicitHeight: aboutRow.implicitHeight + Style.space(20) + borderTop + borderBottom
                radius: Style.cornerRadius
                color: Style.normalFillFor(root.foreground, root.accent, root.urgent)
                borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

                RowLayout {
                  id: aboutRow
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: Style.space(10) + parent.borderLeft
                  anchors.rightMargin: Style.space(10) + parent.borderRight
                  spacing: Style.space(8)

                  PlainText {
                    text: root.glyphInfo
                    color: Util.alpha(root.foreground, 0.66)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    Layout.alignment: Qt.AlignVCenter
                  }

                  PlainText {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    wrapMode: Text.WordWrap
                    text: strings.t("settings.note")
                    color: Util.alpha(root.foreground, 0.64)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    lineHeight: 1.2
                  }
                }
              }
            }
          }

          // ---- Calculation method chooser ----------------------------------

          Column {
            id: methodColumn
            visible: root.page === "method"
            width: parent.width
            spacing: Style.space(8)
            opacity: root.pageReveal
            transform: Translate { y: (1 - root.pageReveal) * Style.space(5) }

            PlainText {
              width: parent.width
              wrapMode: Text.WordWrap
              text: strings.t("settings.methodHint")
              color: Util.alpha(root.foreground, 0.62)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Repeater {
              model: Model.METHODS

              MethodRow {
                required property var modelData
                width: methodColumn.width
                methodInfo: modelData
                selected: modelData.label === root.methodLabel
                onClicked: root.chooseMethod(modelData.label)
              }
            }
          }
        }
      }
    }
  }

  // ---- Reusable panel pieces -----------------------------------------------

  component SectionTitle: PlainText {
    color: Util.alpha(root.foreground, 0.62)
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
    font.letterSpacing: 0.8
  }

  component ThemeChip: BorderSurface {
    id: chip
    property string label: ""
    property string iconText: ""
    property bool selected: false
    property bool compact: false
    property string tooltipText: ""
    signal clicked()

    readonly property bool hot: pointer.containsMouse || pointer.pressed

    implicitWidth: chipContent.implicitWidth
      + Style.space(compact ? 9 : 11) * 2 + borderLeft + borderRight
    implicitHeight: Math.max(Style.space(compact ? 24 : 28),
      chipContent.implicitHeight + Style.space(compact ? 4 : 6) * 2 + borderTop + borderBottom)
    radius: Style.cornerRadius
    color: chip.selected
      ? Style.selectedFillFor(root.foreground, root.accent, root.urgent)
      : pointer.pressed
        ? Style.pressedFillFor(root.foreground, root.accent, root.urgent)
        : pointer.containsMouse
          ? Style.hoverFillFor(root.foreground, root.accent, root.urgent)
          : Style.normalFillFor(root.foreground, root.accent, root.urgent)
    borderSpec: chip.selected
      ? Border.controlSpec("selected", root.foreground, root.accent)
      : pointer.containsMouse
        ? Border.controlSpec("hover-cursor", root.foreground, root.accent)
        : Border.controlSpec("normal", root.foreground, root.accent)

    Behavior on color { ColorAnimation { duration: Style.duration(100) } }

    RowLayout {
      id: chipContent
      anchors.centerIn: parent
      spacing: Style.space(5)

      PlainText {
        visible: chip.iconText !== ""
        text: chip.iconText
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: chip.compact ? Style.font.bodySmall : Style.font.body
        Layout.alignment: Qt.AlignVCenter
      }

      PlainText {
        visible: chip.label !== ""
        text: chip.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: chip.compact ? Style.font.bodySmall : Style.font.body
        font.bold: chip.selected
        Layout.alignment: Qt.AlignVCenter
      }
    }

    MouseArea {
      id: pointer
      anchors.fill: parent
      enabled: chip.enabled
      hoverEnabled: true
      cursorShape: chip.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: chip.clicked()
    }

    PanelToolTip {
      visible: chip.tooltipText !== "" && pointer.containsMouse
      text: chip.tooltipText
      fontFamily: root.fontFamily
    }
  }

  // Round icon button.
  component CircleAction: BorderSurface {
    id: circle
    property string iconText: ""
    property real size: Style.space(32)
    property bool active: false
    property string tooltipText: ""
    signal clicked()

    implicitWidth: circle.size
    implicitHeight: circle.size
    radius: circle.width / 2
    color: circle.active
      ? root.foreground
      : pointer.pressed
        ? Style.pressedFillFor(root.foreground, root.accent, root.urgent)
        : pointer.containsMouse
          ? Style.hoverFillFor(root.foreground, root.accent, root.urgent)
          : Style.normalFillFor(root.foreground, root.accent, root.urgent)
    borderSpec: circle.active
      ? Border.none()
      : pointer.containsMouse
        ? Border.controlSpec("hover-cursor", root.foreground, root.accent)
        : Border.controlSpec("normal", root.foreground, root.accent)
    opacity: circle.enabled ? 1 : 0.45
    scale: pointer.pressed ? 0.94 : 1

    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
    Behavior on opacity { NumberAnimation { duration: Style.duration(140) } }
    Behavior on scale {
      NumberAnimation {
        duration: Style.duration(150)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    PlainText {
      anchors.centerIn: parent
      text: circle.iconText
      color: circle.active ? root.background : root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: pointer
      anchors.fill: parent
      enabled: circle.enabled
      hoverEnabled: true
      cursorShape: circle.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: circle.clicked()
    }

    PanelToolTip {
      visible: circle.tooltipText !== "" && pointer.containsMouse
      text: circle.tooltipText
      fontFamily: root.fontFamily
    }
  }

  component PrimaryButton: BorderSurface {
    id: primary
    property string label: ""
    property string iconText: ""
    signal clicked()

    implicitWidth: parent ? parent.width : Style.space(320)
    implicitHeight: Style.space(38)
    radius: Style.cornerRadius
    color: pointer.pressed
      ? Util.alpha(root.foreground, 0.78)
      : pointer.containsMouse ? Util.alpha(root.foreground, 0.90) : root.foreground
    borderSpec: Border.none()
    scale: pointer.pressed ? 0.985 : 1

    Behavior on color { ColorAnimation { duration: Style.duration(120) } }
    Behavior on scale {
      NumberAnimation {
        duration: Style.duration(140)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }
    }

    RowLayout {
      anchors.centerIn: parent
      spacing: Style.space(7)

      PlainText {
        visible: primary.iconText !== ""
        text: primary.iconText
        color: root.background
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        Layout.alignment: Qt.AlignVCenter
      }

      PlainText {
        text: primary.label
        color: root.background
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        font.bold: true
        Layout.alignment: Qt.AlignVCenter
      }
    }

    MouseArea {
      id: pointer
      anchors.fill: parent
      enabled: primary.enabled
      hoverEnabled: true
      cursorShape: primary.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: primary.clicked()
    }
  }

  component PrayerTile: BorderSurface {
    id: tile
    property string prayerKey: ""
    property string prayerName: ""
    property string timeText: ""
    property bool current: false
    property bool muted: false

    radius: Style.cornerRadius
    color: tile.current
      ? root.foreground
      : pointer.containsMouse
        ? Style.hoverFillFor(root.foreground, root.accent, root.urgent)
        : Style.normalFillFor(root.foreground, root.accent, root.urgent)
    borderSpec: tile.current
      ? Border.none()
      : pointer.containsMouse
        ? Border.controlSpec("hover-cursor", root.foreground, root.accent)
        : Border.controlSpec("normal", root.foreground, root.accent)

    Behavior on color { ColorAnimation { duration: Style.duration(100) } }

    Column {
      anchors.centerIn: parent
      width: parent.width - Style.space(8)
      spacing: Style.space(5)

      PlainText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: tile.prayerName
        color: tile.current
          ? root.background
          : tile.muted ? Util.alpha(root.foreground, 0.45) : Util.alpha(root.foreground, 0.62)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: tile.current
        elide: Text.ElideRight
      }

      PlainText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: tile.timeText
        color: tile.current
          ? root.background
          : tile.muted ? Util.alpha(root.foreground, 0.45) : root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.subtitle
        font.bold: true
        elide: Text.ElideRight
      }
    }

    MouseArea {
      id: pointer
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.NoButton
    }
  }

  component SettingRow: BorderSurface {
    id: settingRow
    property string iconText: ""
    property string label: ""
    property string value: ""
    signal clicked()

    implicitWidth: parent ? parent.width : Style.space(320)
    implicitHeight: rowContent.implicitHeight + Style.space(20) + borderTop + borderBottom
    radius: Style.cornerRadius
    color: rowPointer.containsMouse
      ? Style.hoverFillFor(root.foreground, root.accent, root.urgent)
      : Style.normalFillFor(root.foreground, root.accent, root.urgent)
    borderSpec: rowPointer.containsMouse
      ? Border.controlSpec("hover-cursor", root.foreground, root.accent)
      : Border.controlSpec("normal", root.foreground, root.accent)

    Behavior on color { ColorAnimation { duration: Style.duration(100) } }

    RowLayout {
      id: rowContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10) + parent.borderLeft
      anchors.rightMargin: Style.space(10) + parent.borderRight
      spacing: Style.space(8)

      PlainText {
        text: settingRow.iconText
        color: Util.alpha(root.foreground, 0.62)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: Style.space(18)
        horizontalAlignment: Text.AlignHCenter
      }

      PlainText {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        text: settingRow.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }

      PlainText {
        Layout.alignment: Qt.AlignVCenter
        text: settingRow.value
        color: Util.alpha(root.foreground, 0.62)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        elide: Text.ElideRight
      }

      PlainText {
        text: root.glyphChevronRight
        color: Util.alpha(root.foreground, 0.50)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        Layout.alignment: Qt.AlignVCenter
      }
    }

    MouseArea {
      id: rowPointer
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: settingRow.clicked()
    }
  }

  component SettingControlRow: BorderSurface {
    id: controlRow
    property string label: ""
    property string caption: ""
    default property alias content: trailingRow.data

    implicitWidth: parent ? parent.width : Style.space(320)
    implicitHeight: controlContent.implicitHeight + Style.space(20) + borderTop + borderBottom
    radius: Style.cornerRadius
    color: Style.normalFillFor(root.foreground, root.accent, root.urgent)
    borderSpec: Border.controlSpec("normal", root.foreground, root.accent)

    RowLayout {
      id: controlContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10) + parent.borderLeft
      anchors.rightMargin: Style.space(10) + parent.borderRight
      spacing: Style.space(8)

      Column {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(2)

        PlainText {
          width: parent.width
          text: controlRow.label
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          elide: Text.ElideRight
        }

        PlainText {
          width: parent.width
          visible: text !== ""
          wrapMode: Text.WordWrap
          text: controlRow.caption
          color: Util.alpha(root.foreground, 0.62)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      Row {
        id: trailingRow
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(6)
      }
    }
  }

  component SearchResultRow: BorderSurface {
    id: resultRow
    property var result: null
    signal chosen(var result)

    implicitWidth: parent ? parent.width : Style.space(320)
    implicitHeight: resultContent.implicitHeight + Style.space(18) + borderTop + borderBottom
    radius: Style.cornerRadius
    color: resultPointer.containsMouse
      ? Style.hoverFillFor(root.foreground, root.accent, root.urgent)
      : Style.normalFillFor(root.foreground, root.accent, root.urgent)
    borderSpec: resultPointer.containsMouse
      ? Border.controlSpec("hover-cursor", root.foreground, root.accent)
      : Border.controlSpec("normal", root.foreground, root.accent)

    Behavior on color { ColorAnimation { duration: Style.duration(100) } }

    RowLayout {
      id: resultContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10) + parent.borderLeft
      anchors.rightMargin: Style.space(10) + parent.borderRight
      spacing: Style.space(8)

      PlainText {
        text: root.glyphMapMarker
        color: Util.alpha(root.foreground, 0.62)
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredWidth: Style.space(18)
        horizontalAlignment: Text.AlignHCenter
      }

      Column {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(1)

        PlainText {
          width: parent.width
          text: resultRow.result ? resultRow.result.name : ""
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          elide: Text.ElideRight
        }

        PlainText {
          width: parent.width
          text: resultRow.result ? resultRow.result.subtitle : ""
          color: Util.alpha(root.foreground, 0.62)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      PlainText {
        text: root.glyphChevronRight
        color: Util.alpha(root.foreground, 0.50)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        Layout.alignment: Qt.AlignVCenter
      }
    }

    MouseArea {
      id: resultPointer
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: if (resultRow.result) resultRow.chosen(resultRow.result)
    }
  }

  component MethodRow: BorderSurface {
    id: methodRow
    property var methodInfo: null
    property bool selected: false
    signal clicked()

    readonly property bool hot: methodPointer.containsMouse || methodPointer.pressed

    implicitWidth: parent ? parent.width : Style.space(320)
    implicitHeight: methodContent.implicitHeight + Style.space(16) + borderTop + borderBottom
    radius: Style.cornerRadius
    color: methodRow.selected
      ? root.foreground
      : methodRow.hot
        ? Style.hoverFillFor(root.foreground, root.accent, root.urgent)
        : Style.normalFillFor(root.foreground, root.accent, root.urgent)
    borderSpec: methodRow.selected
      ? Border.none()
      : methodRow.hot
        ? Border.controlSpec("hover-cursor", root.foreground, root.accent)
        : Border.controlSpec("normal", root.foreground, root.accent)

    Behavior on color { ColorAnimation { duration: Style.duration(100) } }

    RowLayout {
      id: methodContent
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10) + methodRow.borderLeft
      anchors.rightMargin: Style.space(10) + methodRow.borderRight
      spacing: Style.space(8)

      Column {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(1)

        PlainText {
          width: parent.width
          text: methodRow.methodInfo ? methodRow.methodInfo.label : ""
          color: methodRow.selected ? root.background : root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          elide: Text.ElideRight
        }

        PlainText {
          width: parent.width
          text: methodRow.methodInfo ? methodRow.methodInfo.name : ""
          color: methodRow.selected
            ? Util.alpha(root.background, 0.72) : Util.alpha(root.foreground, 0.62)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      PlainText {
        text: methodRow.selected ? root.glyphCheck : ""
        color: root.background
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        Layout.alignment: Qt.AlignVCenter
      }
    }

    MouseArea {
      id: methodPointer
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: methodRow.clicked()
    }
  }
}
