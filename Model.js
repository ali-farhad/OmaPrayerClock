// Pure data, validation and time math for OmaPrayerClock. Kept free of QML
// imports so the same code can be exercised under Node (see tests/model.test.mjs).

var PRAYER_ORDER = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]

var PRAYERS = [
  { key: "Fajr", prayer: true },
  { key: "Sunrise", prayer: false },
  { key: "Dhuhr", prayer: true },
  { key: "Asr", prayer: true },
  { key: "Maghrib", prayer: true },
  { key: "Isha", prayer: true }
]

// AlAdhan calculation method ids. `label` is what OmaPrayerClock stores in
// shell.json; `name` is the fuller name shown under the tiles.
var METHODS = [
  { label: "Shia Ithna-Ashari (Leva)", id: 0, name: "Shia Ithna-Ashari, Leva Institute, Qum" },
  { label: "Karachi", id: 1, name: "University of Islamic Sciences, Karachi" },
  { label: "ISNA", id: 2, name: "Islamic Society of North America" },
  { label: "Muslim World League", id: 3, name: "Muslim World League" },
  { label: "Umm Al-Qura", id: 4, name: "Umm Al-Qura University, Makkah" },
  { label: "Egyptian", id: 5, name: "Egyptian General Authority of Survey" },
  { label: "Tehran", id: 7, name: "Institute of Geophysics, University of Tehran" },
  { label: "Gulf", id: 8, name: "Gulf Region" },
  { label: "Kuwait", id: 9, name: "Kuwait" },
  { label: "Qatar", id: 10, name: "Qatar" },
  { label: "Singapore", id: 11, name: "Majlis Ugama Islam Singapura, Singapore" },
  { label: "UOIF (France)", id: 12, name: "Union des Organisations Islamiques de France" },
  { label: "Turkey (Diyanet)", id: 13, name: "Diyanet İşleri Başkanlığı, Turkey" },
  { label: "Moonsighting Committee", id: 14, name: "Moonsighting Committee Worldwide" },
  { label: "Dubai", id: 16, name: "Dubai" },
  { label: "JAKIM (Malaysia)", id: 17, name: "Jabatan Kemajuan Islam Malaysia (JAKIM)" },
  { label: "Tunisia", id: 18, name: "Tunisia" },
  { label: "Algeria", id: 19, name: "Algeria" },
  { label: "KEMENAG (Indonesia)", id: 20, name: "Kementerian Agama Republik Indonesia" },
  { label: "Morocco", id: 21, name: "Morocco" },
  { label: "Lisbon", id: 22, name: "Comunidade Islamica de Lisboa" },
  { label: "Jordan", id: 23, name: "Jordan" }
]

var DEFAULT_METHOD = "Shia Ithna-Ashari (Leva)"
var DEFAULT_SCHOOL = "Hanafi"
var DEFAULT_TIME_FORMAT = "12-hour"
var MAX_RESPONSE_BYTES = 262144

function cleanText(value, max) {
  if (value === null || value === undefined) return ""
  var s = String(value)
    .replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
  var limit = Math.max(0, Number(max) || 80)
  return s.slice(0, limit)
}

// Single-line, markup-free text for Omarchy-owned surfaces such as tooltips.
function safeTooltip(value, max) {
  return cleanText(value, max || 100)
    .replace(/[<>&"'`]/g, " ")
    .replace(/\s+/g, " ")
    .trim()
}

function finiteNumber(value, fallback) {
  if (value === null || value === undefined || value === "") return fallback
  var n = Number(value)
  return isFinite(n) ? n : fallback
}

function validCoordinates(latitude, longitude) {
  var lat = Number(latitude)
  var lon = Number(longitude)
  return isFinite(lat) && isFinite(lon)
    && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180
}

function validTimezone(value) {
  var tz = cleanText(value, 64)
  return /^[A-Za-z0-9_+\/-]+$/.test(tz) ? tz : ""
}

function methodByName(value) {
  var wanted = cleanText(value, 80).toLowerCase()
  for (var i = 0; i < METHODS.length; i++) {
    if (METHODS[i].label.toLowerCase() === wanted) return METHODS[i]
  }
  return null
}

function normalizeMethod(value) {
  var direct = methodByName(value)
  if (direct) return direct.label
  var asNumber = Number(value)
  if (isFinite(asNumber) && String(value).trim() !== "") {
    for (var j = 0; j < METHODS.length; j++) {
      if (METHODS[j].id === asNumber) return METHODS[j].label
    }
  }
  return DEFAULT_METHOD
}

function methodByLabel(value) {
  return methodByName(normalizeMethod(value)) || METHODS[0]
}

function methodId(value) {
  return methodByLabel(value).id
}

function methodFullName(value) {
  return methodByLabel(value).name
}

function normalizeSchool(value) {
  var v = cleanText(value, 24).toLowerCase()
  if (v === "hanafi" || v === "1") return "Hanafi"
  return "Standard"
}

function schoolParam(value) {
  return normalizeSchool(value) === "Hanafi" ? 1 : 0
}

function normalizeTimeFormat(value) {
  var v = cleanText(value, 16).toLowerCase()
  if (v === "24-hour" || v === "24h" || v === "24") return "24-hour"
  return "12-hour"
}

function normalizeBoolean(value, fallback) {
  if (value === true || value === false) return value
  var v = cleanText(value, 12).toLowerCase()
  if (v === "true" || v === "1" || v === "on" || v === "yes") return true
  if (v === "false" || v === "0" || v === "off" || v === "no") return false
  return fallback
}

// ---- URLs (fixed HTTPS origins; callers pass them to curl as one argv item)

function calendarUrl(latitude, longitude, method, school, timezone, year, month) {
  if (!validCoordinates(latitude, longitude)) return ""
  var m = Number(method)
  var y = Math.trunc(Number(year))
  var mo = Math.trunc(Number(month))
  if (!isFinite(m) || m < 0 || m > 40) return ""
  if (!isFinite(y) || y < 1900 || y > 2200 || !isFinite(mo) || mo < 1 || mo > 12) return ""
  var tz = validTimezone(timezone)
  var url = "https://api.aladhan.com/v1/calendar/" + y + "/" + mo
    + "?latitude=" + Number(latitude).toFixed(6)
    + "&longitude=" + Number(longitude).toFixed(6)
    + "&method=" + Math.trunc(m)
    + "&school=" + (schoolParam(school) === 1 ? 1 : 0)
  if (tz !== "") url += "&timezonestring=" + encodeURIComponent(tz)
  return url
}

function geocodeUrl(query) {
  var q = cleanText(query, 80)
  if (q.length < 2) return ""
  return "https://geocoding-api.open-meteo.com/v1/search?name="
    + encodeURIComponent(q) + "&count=6&language=en&format=json"
}

// ---- Time parsing and formatting

function pad2(value) {
  var n = Math.floor(Math.abs(Number(value)) || 0)
  return (n < 10 ? "0" : "") + String(n)
}

function parseTime(value) {
  var match = String(value === null || value === undefined ? "" : value).trim()
    .match(/^(\d{1,2}):(\d{2})(?:\s+\([A-Za-z0-9+\-_:]{1,24}\))?$/)
  if (!match) return null
  var hour = Number(match[1])
  var minute = Number(match[2])
  if (!isFinite(hour) || !isFinite(minute) || hour < 0 || hour > 23 || minute < 0 || minute > 59) return null
  return hour * 60 + minute
}

function formatClock(minutes, timeFormat) {
  var total = ((Math.round(Number(minutes)) % 1440) + 1440) % 1440
  var hour = Math.floor(total / 60)
  var minute = total % 60
  if (normalizeTimeFormat(timeFormat) === "24-hour") return pad2(hour) + ":" + pad2(minute)
  var suffix = hour >= 12 ? "pm" : "am"
  var hour12 = hour % 12
  if (hour12 === 0) hour12 = 12
  return String(hour12) + ":" + pad2(minute) + " " + suffix
}

function formatHHMM(minutes) {
  var total = ((Math.round(Number(minutes)) % 1440) + 1440) % 1440
  return pad2(Math.floor(total / 60)) + ":" + pad2(total % 60)
}

function formatCountdown(totalSeconds) {
  var s = Math.max(0, Math.floor(Number(totalSeconds) || 0))
  var hours = Math.floor(s / 3600)
  var minutes = Math.floor((s % 3600) / 60)
  var seconds = s % 60
  return String(hours) + ":" + pad2(minutes) + ":" + pad2(seconds)
}

function parseIsoOffset(value) {
  var match = String(value === null || value === undefined ? "" : value).trim().match(/^([+-])(\d{2})(\d{2})$/)
  if (!match) return null
  var hours = Number(match[2])
  var minutes = Number(match[3])
  if (hours > 14 || minutes > 59) return null
  var sign = match[1] === "-" ? -1 : 1
  return sign * (hours * 60 + minutes)
}

function gmtOffsetText(offsetMinutes) {
  var offset = Math.round(Number(offsetMinutes) || 0)
  var sign = offset < 0 ? "-" : "+"
  var absolute = Math.abs(offset)
  return sign + pad2(Math.floor(absolute / 60)) + ":" + pad2(absolute % 60)
}

// ---- Calendar dates in the selected city's timezone

function buildDateKey(year, month, day) {
  var y = Number(year)
  var m = Number(month)
  var d = Number(day)
  if (!isFinite(y) || !isFinite(m) || !isFinite(d)) return ""
  if (y < 1900 || y > 2200 || m < 1 || m > 12 || d < 1 || d > 31) return ""
  var check = new Date(Date.UTC(y, m - 1, d))
  if (check.getUTCFullYear() !== y || check.getUTCMonth() !== m - 1 || check.getUTCDate() !== d) return ""
  return String(y) + "-" + pad2(m) + "-" + pad2(d)
}

function dateKeyFromParts(year, month, day) {
  return buildDateKey(year, month, day)
}

function nextDateKey(dateKey) {
  var match = String(dateKey || "").match(/^(\d{4})-(\d{2})-(\d{2})$/)
  if (!match) return ""
  var date = new Date(Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]) + 1))
  return buildDateKey(date.getUTCFullYear(), date.getUTCMonth() + 1, date.getUTCDate())
}

function previousDateKey(dateKey) {
  var match = String(dateKey || "").match(/^(\d{4})-(\d{2})-(\d{2})$/)
  if (!match) return ""
  var date = new Date(Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3]) - 1))
  return buildDateKey(date.getUTCFullYear(), date.getUTCMonth() + 1, date.getUTCDate())
}

function zonedParts(epochMs, offsetMinutes) {
  var offset = Number(offsetMinutes) || 0
  var date = new Date(Number(epochMs) + offset * 60000)
  return {
    year: date.getUTCFullYear(),
    month: date.getUTCMonth() + 1,
    day: date.getUTCDate(),
    hour: date.getUTCHours(),
    minute: date.getUTCMinutes(),
    second: date.getUTCSeconds(),
    weekday: date.getUTCDay()
  }
}

function findDay(days, dateKey) {
  if (!Array.isArray(days)) return null
  for (var i = 0; i < days.length; i++) {
    if (days[i] && days[i].dateKey === dateKey) return days[i]
  }
  return null
}

// Epoch milliseconds for a wall-clock prayer time in the city's timezone.
function dayInstant(day, time, offsetMinutes) {
  if (!day) return NaN
  var minutes = parseTime(time)
  if (minutes === null) return NaN
  return Date.UTC(day.year, day.month - 1, day.day, 0, minutes) - (Number(offsetMinutes) || 0) * 60000
}

function findNextPrayer(days, todayKey, offsetTodayMinutes, offsetTomorrowMinutes, nowMs) {
  var today = findDay(days, todayKey)
  if (!today || !isFinite(Number(nowMs))) return null
  var i
  for (i = 0; i < PRAYER_ORDER.length; i++) {
    var key = PRAYER_ORDER[i]
    var at = dayInstant(today, today.timings[key], offsetTodayMinutes)
    if (isFinite(at) && at > nowMs) {
      return {
        key: key,
        at: at,
        dateKey: today.dateKey,
        day: today,
        isTomorrow: false,
        secondsLeft: Math.floor((at - nowMs) / 1000)
      }
    }
  }
  var tomorrowKey = nextDateKey(todayKey)
  var tomorrow = findDay(days, tomorrowKey)
  if (!tomorrow) return null
  var fajrAt = dayInstant(tomorrow, tomorrow.timings.Fajr, offsetTomorrowMinutes)
  if (!isFinite(fajrAt)) return null
  return {
    key: "Fajr",
    at: fajrAt,
    dateKey: tomorrow.dateKey,
    day: tomorrow,
    isTomorrow: true,
    secondsLeft: Math.max(0, Math.floor((fajrAt - nowMs) / 1000))
  }
}

// The prayer that opened the current window: the last prayer to have begun,
// or yesterday's Isha when today's Fajr has not arrived yet.
function findPreviousPrayer(days, todayKey, offsetTodayMinutes, nowMs) {
  var today = findDay(days, todayKey)
  if (!today || !isFinite(Number(nowMs))) return null
  var previous = null
  for (var i = 0; i < PRAYER_ORDER.length; i++) {
    var key = PRAYER_ORDER[i]
    var at = dayInstant(today, today.timings[key], offsetTodayMinutes)
    if (isFinite(at) && at <= nowMs) {
      previous = { key: key, at: at, dateKey: today.dateKey, day: today }
    }
  }
  if (previous) return previous
  var yesterdayKey = previousDateKey(todayKey)
  var yesterday = findDay(days, yesterdayKey)
  if (yesterday) {
    var ishaAt = dayInstant(yesterday, yesterday.timings.Isha, offsetTodayMinutes)
    if (isFinite(ishaAt)) return { key: "Isha", at: ishaAt, dateKey: yesterdayKey, day: yesterday }
  }
  // The fetched months may not include yesterday (for example 1 January
  // before Fajr). Today's Isha shifted back a day is close enough for the
  // progress ring, and the countdown itself never uses this fallback.
  var fallbackAt = dayInstant(today, today.timings.Isha, offsetTodayMinutes) - 86400000
  return { key: "Isha", at: fallbackAt, dateKey: yesterdayKey, day: today }
}

// Progress through the window from the previous prayer to the next one.
// `progress` is clamped to 0..1 and drives the countdown ring.
function prayerWindow(days, todayKey, offsetTodayMinutes, offsetTomorrowMinutes, nowMs) {
  var next = findNextPrayer(days, todayKey, offsetTodayMinutes, offsetTomorrowMinutes, nowMs)
  if (!next) return null
  var previous = findPreviousPrayer(days, todayKey, offsetTodayMinutes, nowMs)
  if (!previous) return { previous: null, next: next, progress: 0 }
  var span = next.at - previous.at
  var elapsed = nowMs - previous.at
  var progress = span > 0 ? Math.max(0, Math.min(1, elapsed / span)) : 0
  return { previous: previous, next: next, progress: progress }
}

function currentPrayerKey(day, offsetMinutes, nowMs) {
  if (!day || !isFinite(Number(nowMs))) return ""
  var current = ""
  for (var i = 0; i < PRAYER_ORDER.length; i++) {
    var key = PRAYER_ORDER[i]
    var at = dayInstant(day, day.timings[key], offsetMinutes)
    if (isFinite(at) && at <= nowMs) current = key
  }
  return current
}

function mergeDays(first, second) {
  var byKey = Object.create(null)
  var lists = [first, second]
  for (var i = 0; i < lists.length; i++) {
    var list = Array.isArray(lists[i]) ? lists[i] : []
    var limit = Math.min(list.length, 70)
    for (var j = 0; j < limit; j++) {
      var day = list[j]
      if (day && typeof day.dateKey === "string" && day.dateKey !== "" && !byKey[day.dateKey]) {
        byKey[day.dateKey] = day
      }
    }
  }
  var keys = Object.keys(byKey).sort()
  var out = []
  for (var k = 0; k < keys.length; k++) out.push(byKey[keys[k]])
  return out
}

function upcomingDays(days, todayKey, limit) {
  if (!Array.isArray(days)) return []
  var out = []
  var max = Math.max(0, Number(limit) || 30)
  for (var i = 0; i < days.length && out.length < max; i++) {
    if (days[i] && days[i].dateKey >= todayKey) out.push(days[i])
  }
  return out
}

// ---- Remote response parsing and validation

function hijriText(hijri) {
  if (!hijri || typeof hijri !== "object") return ""
  var month = hijri.month && typeof hijri.month === "object" ? cleanText(hijri.month.en, 40) : ""
  var day = cleanText(hijri.day, 2)
  var year = cleanText(hijri.year, 4)
  var designation = hijri.designation && typeof hijri.designation === "object"
    ? cleanText(hijri.designation.abbreviated, 8) : ""
  if (day === "" || month === "" || year === "") return ""
  return day + " " + month + " " + year + (designation !== "" ? " " + designation : "")
}

function parseCalendar(raw) {
  var parsed
  try {
    parsed = typeof raw === "string" ? JSON.parse(raw) : raw
  } catch (error) {
    return null
  }
  if (!parsed || typeof parsed !== "object" || Number(parsed.code) !== 200 || !Array.isArray(parsed.data)) return null
  if (parsed.data.length === 0) return null

  var days = []
  var timezone = ""
  var methodName = ""
  var limit = Math.min(parsed.data.length, 62)
  for (var i = 0; i < limit; i++) {
    var item = parsed.data[i]
    if (!item || typeof item !== "object") continue
    var date = item.date && typeof item.date === "object" ? item.date : null
    var gregorian = date && date.gregorian && typeof date.gregorian === "object" ? date.gregorian : null
    if (!gregorian) continue
    var monthValue = gregorian.month && typeof gregorian.month === "object" ? Number(gregorian.month.number) : NaN
    var year = Number(gregorian.year)
    var month = monthValue
    var dayNumber = Number(gregorian.day)
    var dateKey = buildDateKey(year, month, dayNumber)
    if (dateKey === "") continue

    var sourceTimings = item.timings && typeof item.timings === "object" ? item.timings : null
    if (!sourceTimings) continue
    var timings = {}
    var minutes = {}
    var complete = true
    for (var p = 0; p < PRAYERS.length; p++) {
      var key = PRAYERS[p].key
      var parsedMinutes = parseTime(sourceTimings[key])
      if (parsedMinutes === null) { complete = false; break }
      minutes[key] = parsedMinutes
      timings[key] = formatHHMM(parsedMinutes)
    }
    if (!complete) continue

    var meta = item.meta && typeof item.meta === "object" ? item.meta : null
    if (timezone === "" && meta) timezone = validTimezone(meta.timezone)
    if (methodName === "" && meta && meta.method && typeof meta.method === "object") {
      methodName = cleanText(meta.method.name, 160)
    }

    days.push({
      dateKey: dateKey,
      year: year,
      month: month,
      day: dayNumber,
      weekday: cleanText(gregorian.weekday && gregorian.weekday.en, 24),
      hijri: hijriText(date.hijri),
      timings: timings,
      minutes: minutes
    })
  }
  if (days.length === 0) return null
  return { days: mergeDays(days, []), timezone: timezone, methodName: methodName }
}

function parseGeocode(raw) {
  var parsed
  try {
    parsed = typeof raw === "string" ? JSON.parse(raw) : raw
  } catch (error) {
    return []
  }
  if (!parsed || typeof parsed !== "object" || !Array.isArray(parsed.results)) return []
  var out = []
  var seen = Object.create(null)
  var limit = Math.min(parsed.results.length, 20)
  for (var i = 0; i < limit && out.length < 6; i++) {
    var item = parsed.results[i]
    if (!item || typeof item !== "object") continue
    var name = cleanText(item.name, 80)
    var latitude = finiteNumber(item.latitude, NaN)
    var longitude = finiteNumber(item.longitude, NaN)
    var timezone = validTimezone(item.timezone)
    if (name === "" || !validCoordinates(latitude, longitude) || timezone === "") continue
    var key = name.toLowerCase() + "|" + latitude.toFixed(3) + "|" + longitude.toFixed(3)
    if (seen[key]) continue
    seen[key] = true
    var country = cleanText(item.country, 60)
    var admin1 = cleanText(item.admin1, 60)
    var subtitle = [admin1, country].filter(function(part) { return part !== "" }).join(", ")
    out.push({
      name: name,
      country: country,
      admin1: admin1,
      subtitle: subtitle,
      latitude: latitude,
      longitude: longitude,
      timezone: timezone
    })
  }
  return out
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    PRAYER_ORDER: PRAYER_ORDER,
    PRAYERS: PRAYERS,
    METHODS: METHODS,
    DEFAULT_METHOD: DEFAULT_METHOD,
    DEFAULT_SCHOOL: DEFAULT_SCHOOL,
    DEFAULT_TIME_FORMAT: DEFAULT_TIME_FORMAT,
    MAX_RESPONSE_BYTES: MAX_RESPONSE_BYTES,
    cleanText: cleanText,
    safeTooltip: safeTooltip,
    finiteNumber: finiteNumber,
    validCoordinates: validCoordinates,
    validTimezone: validTimezone,
    methodByName: methodByName,
    normalizeMethod: normalizeMethod,
    methodByLabel: methodByLabel,
    methodId: methodId,
    methodFullName: methodFullName,
    normalizeSchool: normalizeSchool,
    schoolParam: schoolParam,
    normalizeTimeFormat: normalizeTimeFormat,
    normalizeBoolean: normalizeBoolean,
    calendarUrl: calendarUrl,
    geocodeUrl: geocodeUrl,
    pad2: pad2,
    parseTime: parseTime,
    formatClock: formatClock,
    formatHHMM: formatHHMM,
    formatCountdown: formatCountdown,
    parseIsoOffset: parseIsoOffset,
    gmtOffsetText: gmtOffsetText,
    buildDateKey: buildDateKey,
    dateKeyFromParts: dateKeyFromParts,
    nextDateKey: nextDateKey,
    previousDateKey: previousDateKey,
    zonedParts: zonedParts,
    findDay: findDay,
    dayInstant: dayInstant,
    findNextPrayer: findNextPrayer,
    findPreviousPrayer: findPreviousPrayer,
    prayerWindow: prayerWindow,
    currentPrayerKey: currentPrayerKey,
    mergeDays: mergeDays,
    upcomingDays: upcomingDays,
    hijriText: hijriText,
    parseCalendar: parseCalendar,
    parseGeocode: parseGeocode
  }
}
