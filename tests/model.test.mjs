import test from "node:test"
import assert from "node:assert/strict"
import { createRequire } from "node:module"

const require = createRequire(import.meta.url)
const Model = require("../Model.js")

const PKT = 300

function calendarDay(dateKey, timings, extra = {}) {
  const [year, month, day] = dateKey.split("-").map(Number)
  return {
    timings,
    date: {
      gregorian: {
        day: String(day).padStart(2, "0"),
        month: { number: String(month).padStart(2, "0") },
        year: String(year),
        weekday: { en: "Friday" }
      },
      hijri: {
        day: "16",
        month: { en: "Rajab" },
        year: "1448",
        designation: { abbreviated: "AH" }
      }
    },
    meta: {
      timezone: "Asia/Karachi",
      method: { name: "Shia Ithna-Ashari, Leva Institute, Qum" }
    },
    ...extra
  }
}

const rawalpindiTimings = {
  Fajr: "05:51",
  Sunrise: "07:10",
  Dhuhr: "12:08",
  Asr: "15:28",
  Maghrib: "17:23",
  Isha: "18:15"
}

const nextDayTimings = {
  Fajr: "05:52",
  Sunrise: "07:10",
  Dhuhr: "12:08",
  Asr: "15:28",
  Maghrib: "17:24",
  Isha: "18:16"
}

function calendarResponse(days) {
  return JSON.stringify({ code: 200, status: "OK", data: days })
}

test("normalizes settings and falls back safely", () => {
  assert.equal(Model.normalizeMethod("Karachi"), "Karachi")
  assert.equal(Model.normalizeMethod("1"), "Karachi")
  assert.equal(Model.normalizeMethod("not-a-method"), Model.DEFAULT_METHOD)
  assert.equal(Model.methodId("Karachi"), 1)
  assert.equal(Model.methodFullName("Karachi"), "University of Islamic Sciences, Karachi")
  assert.equal(Model.normalizeSchool("hanafi"), "Hanafi")
  assert.equal(Model.normalizeSchool("1"), "Hanafi")
  assert.equal(Model.normalizeSchool("standard"), "Standard")
  assert.equal(Model.schoolParam("Hanafi"), 1)
  assert.equal(Model.schoolParam("Standard"), 0)
  assert.equal(Model.normalizeTimeFormat("24h"), "24-hour")
  assert.equal(Model.normalizeTimeFormat("nonsense"), "12-hour")
  assert.equal(Model.normalizeBoolean("false", true), false)
  assert.equal(Model.normalizeBoolean(undefined, true), true)
})

test("builds only fixed HTTPS API URLs with bounded parameters", () => {
  const url = Model.calendarUrl(33.59733, 73.0479, 0, 1, "Asia/Karachi", 2026, 12)
  assert.equal(
    url,
    "https://api.aladhan.com/v1/calendar/2026/12?latitude=33.597330&longitude=73.047900&method=0&school=1&timezonestring=Asia%2FKarachi"
  )
  assert.equal(Model.calendarUrl(999, 0, 0, 1, "Asia/Karachi", 2026, 12), "")
  assert.equal(Model.calendarUrl(33, 73, 0, 1, "Asia/Karachi", 0, 12), "")
  assert.equal(Model.calendarUrl(33, 73, 0, 1, "bad timezone;rm", 2026, 12).includes("timezonestring"), false)
  assert.equal(
    Model.geocodeUrl("  Rawal pindi  "),
    "https://geocoding-api.open-meteo.com/v1/search?name=Rawal%20pindi&count=6&language=en&format=json"
  )
  assert.equal(Model.geocodeUrl("a"), "")
})

test("parses, formats and counts down clock values", () => {
  assert.equal(Model.parseTime("05:51"), 351)
  assert.equal(Model.parseTime("05:36 (PKT)"), 336)
  assert.equal(Model.parseTime("24:00"), null)
  assert.equal(Model.parseTime("<b>05:51</b>"), null)
  assert.equal(Model.formatClock(351, "12-hour"), "5:51 am")
  assert.equal(Model.formatClock(0, "12-hour"), "12:00 am")
  assert.equal(Model.formatClock(12 * 60 + 7, "12-hour"), "12:07 pm")
  assert.equal(Model.formatClock(15 * 60 + 28, "24-hour"), "15:28")
  assert.equal(Model.formatCountdown(11 * 3600 + 18 * 60 + 13), "11:18:13")
  assert.equal(Model.formatCountdown(5 * 60 + 12), "0:05:12")
  assert.equal(Model.parseIsoOffset("+0530"), 330)
  assert.equal(Model.parseIsoOffset("-0430"), -270)
  assert.equal(Model.parseIsoOffset("+05:30"), null)
  assert.equal(Model.gmtOffsetText(330), "+05:30")
  assert.equal(Model.gmtOffsetText(-270), "-04:30")
})

test("parses the AlAdhan calendar response and strips timezone suffixes", () => {
  const raw = calendarResponse([
    calendarDay("2026-12-25", {
      Fajr: "05:51 (PKT)",
      Sunrise: "07:10 (PKT)",
      Dhuhr: "12:08 (PKT)",
      Asr: "15:28 (PKT)",
      Maghrib: "17:23 (PKT)",
      Isha: "18:15 (PKT)"
    })
  ])
  const parsed = Model.parseCalendar(raw)
  assert.ok(parsed)
  assert.equal(parsed.days.length, 1)
  assert.equal(parsed.days[0].dateKey, "2026-12-25")
  assert.equal(parsed.days[0].timings.Fajr, "05:51")
  assert.equal(parsed.days[0].minutes.Asr, 15 * 60 + 28)
  assert.equal(parsed.days[0].hijri, "16 Rajab 1448 AH")
  assert.equal(parsed.days[0].weekday, "Friday")
  assert.equal(parsed.timezone, "Asia/Karachi")
  assert.equal(parsed.methodName, "Shia Ithna-Ashari, Leva Institute, Qum")
})

test("rejects malformed, incomplete or hostile calendar payloads", () => {
  assert.equal(Model.parseCalendar("not json"), null)
  assert.equal(Model.parseCalendar("{}"), null)
  assert.equal(Model.parseCalendar(JSON.stringify({ code: 400, data: [] })), null)
  assert.equal(Model.parseCalendar(JSON.stringify({ code: 200, data: [] })), null)
  const incomplete = calendarDay("2026-12-25", { Fajr: "05:51", Sunrise: "07:10" })
  assert.equal(Model.parseCalendar(calendarResponse([incomplete])), null)
  const badDate = calendarDay("2026-12-25", rawalpindiTimings)
  badDate.date.gregorian.day = "31"
  badDate.date.gregorian.month.number = "02"
  assert.equal(Model.parseCalendar(calendarResponse([badDate])), null)
  const badTime = calendarDay("2026-12-25", { ...rawalpindiTimings, Isha: "6:15 pm <img src=x>" })
  assert.equal(Model.parseCalendar(calendarResponse([badTime])), null)
  const longMethod = calendarDay("2026-12-25", rawalpindiTimings)
  longMethod.meta.method.name = "M".repeat(500)
  const parsed = Model.parseCalendar(calendarResponse([longMethod]))
  assert.equal(parsed.methodName.length, 160)
})

test("finds the next prayer, including tomorrow's Fajr after Isha", () => {
  const parsed = Model.parseCalendar(calendarResponse([
    calendarDay("2026-12-26", nextDayTimings),
    calendarDay("2026-12-25", rawalpindiTimings)
  ]))
  const days = parsed.days
  assert.deepEqual(days.map(day => day.dateKey), ["2026-12-25", "2026-12-26"])

  // 18:37 PKT on 25 Dec 2026: Isha has passed, so the next prayer is Fajr tomorrow.
  const evening = Date.UTC(2026, 11, 25, 13, 37, 0)
  const afterIsha = Model.findNextPrayer(days, "2026-12-25", PKT, PKT, evening)
  assert.equal(afterIsha.key, "Fajr")
  assert.equal(afterIsha.isTomorrow, true)
  assert.equal(afterIsha.dateKey, "2026-12-26")
  assert.equal(afterIsha.at, Date.UTC(2026, 11, 26, 0, 52, 0))
  assert.equal(afterIsha.secondsLeft, 11 * 3600 + 14 * 60 + 60)
  assert.equal(Model.currentPrayerKey(Model.findDay(days, "2026-12-25"), PKT, evening), "Isha")

  // 02:00 PKT on 25 Dec: Fajr today is next, and no prayer has started yet.
  const beforeFajr = Date.UTC(2026, 11, 24, 21, 0, 0)
  const todayFajr = Model.findNextPrayer(days, "2026-12-25", PKT, PKT, beforeFajr)
  assert.equal(todayFajr.key, "Fajr")
  assert.equal(todayFajr.isTomorrow, false)
  assert.equal(todayFajr.secondsLeft, 3 * 3600 + 51 * 60)
  assert.equal(Model.currentPrayerKey(Model.findDay(days, "2026-12-25"), PKT, beforeFajr), "")

  // 13:00 PKT: Dhuhr has started and Asr is next.
  const earlyAfternoon = Date.UTC(2026, 11, 25, 8, 0, 0)
  const asr = Model.findNextPrayer(days, "2026-12-25", PKT, PKT, earlyAfternoon)
  assert.equal(asr.key, "Asr")
  assert.equal(asr.isTomorrow, false)
  assert.equal(Model.currentPrayerKey(Model.findDay(days, "2026-12-25"), PKT, earlyAfternoon), "Dhuhr")
})

test("measures progress from the previous prayer to the next", () => {
  const parsed = Model.parseCalendar(calendarResponse([
    calendarDay("2026-12-25", rawalpindiTimings),
    calendarDay("2026-12-26", nextDayTimings)
  ]))
  const days = parsed.days

  // 13:00 PKT: Dhuhr (12:08) opened the window, Asr (15:28) closes it.
  const afternoon = Date.UTC(2026, 11, 25, 8, 0, 0)
  const asrWindow = Model.prayerWindow(days, "2026-12-25", PKT, PKT, afternoon)
  assert.equal(asrWindow.previous.key, "Dhuhr")
  assert.equal(asrWindow.next.key, "Asr")
  assert.ok(Math.abs(asrWindow.progress - 52 / 200) < 1e-9)

  // 18:37 PKT: Isha has started, so the ring counts toward tomorrow's Fajr.
  const evening = Date.UTC(2026, 11, 25, 13, 37, 0)
  const nightWindow = Model.prayerWindow(days, "2026-12-25", PKT, PKT, evening)
  assert.equal(nightWindow.previous.key, "Isha")
  assert.equal(nightWindow.next.key, "Fajr")
  assert.equal(nightWindow.next.isTomorrow, true)
  assert.ok(Math.abs(nightWindow.progress - 22 / 697) < 1e-9)

  // 02:00 PKT with no yesterday row: the previous Isha falls back to a day earlier.
  const beforeFajr = Date.UTC(2026, 11, 24, 21, 0, 0)
  const onlyToday = Model.parseCalendar(calendarResponse([calendarDay("2026-12-25", rawalpindiTimings)])).days
  const dawnWindow = Model.prayerWindow(onlyToday, "2026-12-25", PKT, PKT, beforeFajr)
  assert.equal(dawnWindow.previous.key, "Isha")
  assert.equal(dawnWindow.next.key, "Fajr")
  assert.equal(dawnWindow.next.isTomorrow, false)
  assert.ok(Math.abs(dawnWindow.progress - 465 / 696) < 1e-9)
  assert.equal(Model.previousDateKey("2027-01-01"), "2026-12-31")
  assert.equal(Model.previousDateKey("not-a-date"), "")
})

test("handles month rollover and merging two months", () => {
  const dec = Model.parseCalendar(calendarResponse([
    calendarDay("2026-12-31", rawalpindiTimings)
  ]))
  const jan = Model.parseCalendar(calendarResponse([
    calendarDay("2027-01-01", nextDayTimings),
    calendarDay("2027-01-02", nextDayTimings)
  ]))
  const merged = Model.mergeDays(dec.days, jan.days)
  assert.deepEqual(merged.map(day => day.dateKey), ["2026-12-31", "2027-01-01", "2027-01-02"])
  const afterIsha = Date.UTC(2026, 11, 31, 13, 30, 0) // 18:30 PKT
  const next = Model.findNextPrayer(merged, "2026-12-31", PKT, PKT, afterIsha)
  assert.equal(next.key, "Fajr")
  assert.equal(next.isTomorrow, true)
  assert.equal(next.dateKey, "2027-01-01")
  assert.equal(Model.upcomingDays(merged, "2026-12-31", 30).length, 3)
})

test("validates and sanitizes geocoding results", () => {
  const raw = JSON.stringify({
    results: [
      { name: "Rawalpindi", country: "Pakistan", admin1: "Punjab", latitude: 33.59733, longitude: 73.0479, timezone: "Asia/Karachi" },
      { name: "Bad", country: "Nowhere", latitude: 999, longitude: 0, timezone: "UTC" },
      { name: "No TZ", country: "Nowhere", latitude: 1, longitude: 1, timezone: "bad zone" },
      { name: "<img src=x onerror=alert(1)>", country: "X".repeat(200), admin1: "A\nB", latitude: 1, longitude: 2, timezone: "UTC" },
      { name: "Rawalpindi", country: "Pakistan", admin1: "Punjab", latitude: 33.59733, longitude: 73.0479, timezone: "Asia/Karachi" }
    ]
  })
  const results = Model.parseGeocode(raw)
  assert.equal(results.length, 2)
  assert.equal(results[0].name, "Rawalpindi")
  assert.equal(results[0].subtitle, "Punjab, Pakistan")
  assert.equal(results[1].name, "<img src=x onerror=alert(1)>")
  assert.equal(results[1].country.length, 60)
  assert.equal(results[1].admin1, "A B")
  assert.equal(Model.parseGeocode("nope").length, 0)
  assert.equal(Model.parseGeocode(JSON.stringify({ results: null })).length, 0)
})

test("strips markup and control characters for tooltips", () => {
  const safe = Model.safeTooltip("<img src=x onerror=alert(1)>\nRawalpindi & <b>Pakistan</b>", 60)
  assert.equal(/[<>&"'`\n]/.test(safe), false)
  assert.ok(safe.length <= 60)
  assert.equal(Model.cleanText("  a\n\tb  ", 10), "a b")
})
