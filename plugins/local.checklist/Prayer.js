.pragma library

// Prayer (salah) times computed on this machine from a latitude/longitude
// and a calculation method. No network access. The astronomy follows
// PrayTimes.org (Hamid Zarrabi-Zadeh), the formulas most adhan apps use; the
// per-method minute offsets match the adhan library. Kept free of QML so
// node can test it: node tests/prayer.test.js

var NAMES = ["fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha"]
var PRAYERS = ["fajr", "dhuhr", "asr", "maghrib", "isha"]
var ARABIC = { fajr: "الفجر", sunrise: "الشروق", dhuhr: "الظهر", asr: "العصر", maghrib: "المغرب", isha: "العشاء" }

// fajr / isha: sun depression angle in degrees. ishaMinutes: Isha a fixed
// time after Maghrib. maghrib: depression angle (Shia methods; otherwise
// Maghrib is sunset). adjust: the method's own minute offsets.
var METHODS = {
  mwl:       { fajr: 18,   isha: 17,   adjust: { dhuhr: 1 } },
  isna:      { fajr: 15,   isha: 15,   adjust: { dhuhr: 1 } },
  egypt:     { fajr: 19.5, isha: 17.5, adjust: { dhuhr: 1 } },
  makkah:    { fajr: 18.5, ishaMinutes: 90 },
  karachi:   { fajr: 18,   isha: 18,   adjust: { dhuhr: 1 } },
  dubai:     { fajr: 18.2, isha: 18.2, adjust: { sunrise: -3, dhuhr: 3, asr: 3, maghrib: 3 } },
  kuwait:    { fajr: 18,   isha: 17.5 },
  qatar:     { fajr: 18,   ishaMinutes: 90 },
  singapore: { fajr: 20,   isha: 18,   adjust: { dhuhr: 1 } },
  turkey:    { fajr: 18,   isha: 17,   adjust: { sunrise: -7, dhuhr: 5, asr: 4, maghrib: 7 } },
  tehran:    { fajr: 17.7, isha: 14,   maghrib: 4.5 },
  jafari:    { fajr: 16,   isha: 14,   maghrib: 4 }
}

// The method most people in a timezone follow, for prayerMethod "auto".
var ZONE_METHODS = {
  "Africa/Cairo": "egypt", "Asia/Riyadh": "makkah", "Asia/Aden": "makkah",
  "Asia/Dubai": "dubai", "Asia/Muscat": "dubai", "Asia/Kuwait": "kuwait",
  "Asia/Qatar": "qatar", "Asia/Bahrain": "qatar", "Asia/Karachi": "karachi",
  "Asia/Dhaka": "karachi", "Asia/Kolkata": "karachi", "Asia/Kabul": "karachi",
  "Asia/Singapore": "singapore", "Asia/Kuala_Lumpur": "singapore",
  "Asia/Jakarta": "singapore", "Asia/Brunei": "singapore",
  "Europe/Istanbul": "turkey", "Asia/Tehran": "tehran"
}

var RISE_SET_ANGLE = 0.833
var GRACE_MS = 15 * 60000   // a reminder still fires this long after its time
var MAX_FIRED = 40

function methodForZone(zone) {
  var z = typeof zone === "string" ? zone : ""
  if (ZONE_METHODS.hasOwnProperty(z)) return ZONE_METHODS[z]
  if (/^America\//.test(z)) return "isna"
  return "mwl"
}

// ---------- Degree math ----------

function rad(d) { return d * Math.PI / 180 }
function deg(r) { return r * 180 / Math.PI }
function dsin(d) { return Math.sin(rad(d)) }
function dcos(d) { return Math.cos(rad(d)) }
function dtan(d) { return Math.tan(rad(d)) }
function fix(a, b) { a = a - b * Math.floor(a / b); return a < 0 ? a + b : a }

function julian(y, m, d) {
  if (m <= 2) { y -= 1; m += 12 }
  var A = Math.floor(y / 100)
  var B = 2 - A + Math.floor(A / 4)
  return Math.floor(365.25 * (y + 4716)) + Math.floor(30.6001 * (m + 1)) + d + B - 1524.5
}

function sunPosition(jd) {
  var D = jd - 2451545.0
  var g = fix(357.529 + 0.98560028 * D, 360)
  var q = fix(280.459 + 0.98564736 * D, 360)
  var L = fix(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g), 360)
  var e = 23.439 - 0.00000036 * D
  var ra = deg(Math.atan2(dcos(e) * dsin(L), dcos(L))) / 15
  return { declination: deg(Math.asin(dsin(e) * dsin(L))), equation: q / 15 - fix(ra, 24) }
}

// ---------- Settings ----------

function num(v, lo, hi) {
  var n = typeof v === "number" ? v : (typeof v === "string" && v.trim() !== "" ? Number(v) : NaN)
  return isFinite(n) && n >= lo && n <= hi ? n : null
}

// Coordinates from Omarchy's weather location file (or anything shaped
// like it). Returns { name, latitude, longitude } or null.
function parseLocation(text) {
  var data
  try { data = JSON.parse(String(text || "")) } catch (e) { return null }
  if (!data || typeof data !== "object") return null
  var lat = num(data.latitude, -90, 90)
  var lng = num(data.longitude, -180, 180)
  if (lat === null || lng === null) return null
  var name = typeof data.name === "string" ? data.name.replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, 60) : ""
  return { name: name, latitude: lat, longitude: lng }
}

// Turns raw plugin settings into a safe, complete options object.
// get(name, fallback) reads one setting.
function options(get, zone) {
  var method = String(get("prayerMethod", "auto")).toLowerCase()
  if (!METHODS.hasOwnProperty(method)) method = methodForZone(zone)
  var asr = String(get("prayerAsr", "standard")).toLowerCase() === "hanafi" ? "hanafi" : "standard"
  var high = String(get("prayerHighLatitude", "angle")).toLowerCase()
  if (["angle", "middle", "seventh", "none"].indexOf(high) < 0) high = "angle"

  var adjust = {}
  var raw = get("prayerAdjust", {})
  for (var i = 0; i < NAMES.length; i++) {
    var v = raw && typeof raw === "object" ? num(raw[NAMES[i]], -60, 60) : null
    adjust[NAMES[i]] = v === null ? 0 : Math.round(v)
  }

  var listed = get("prayerReminders", PRAYERS)
  var reminders = []
  if (Array.isArray(listed))
    for (var j = 0; j < listed.length; j++)
      if (PRAYERS.indexOf(listed[j]) >= 0 && reminders.indexOf(listed[j]) < 0) reminders.push(listed[j])

  var before = num(get("prayerRemindBefore", 0), 0, 120)
  return {
    method: method, asr: asr, highLatitude: high, adjust: adjust, reminders: reminders,
    remindBefore: before === null ? 0 : Math.round(before)
  }
}

// ---------- Times ----------

// Times for the local calendar day y-m-d (m is 1-12) as epoch milliseconds,
// rounded to the nearest minute. A time that doesn't occur at that latitude
// (and isn't fixed by the high-latitude rule) is null.
function compute(y, m, d, latitude, longitude, opts) {
  var lat = num(latitude, -90, 90), lng = num(longitude, -180, 180)
  if (lat === null || lng === null) return null
  var o = opts || {}
  var method = METHODS[o.method] || METHODS.mwl
  var factor = o.asr === "hanafi" ? 2 : 1
  var jd = julian(y, m, d) - lng / (15 * 24)

  function midDay(t) { return fix(12 - sunPosition(jd + t).equation, 24) }
  function angleTime(angle, t, ccw) {
    var decl = sunPosition(jd + t).declination
    var c = (-dsin(angle) - dsin(decl) * dsin(lat)) / (dcos(decl) * dcos(lat))
    if (!(c >= -1 && c <= 1)) return NaN
    var T = deg(Math.acos(c)) / 15
    return midDay(t) + (ccw ? -T : T)
  }
  function asrTime(t) {
    var decl = sunPosition(jd + t).declination
    return angleTime(-deg(Math.atan(1 / (factor + dtan(Math.abs(lat - decl))))), t)
  }

  // Start from rough guesses and refine twice with the sun's position at
  // the previous estimate.
  var t = { fajr: 5, sunrise: 6, dhuhr: 12, asr: 13, sunset: 18, maghrib: 18, isha: 18 }
  for (var pass = 0; pass < 2; pass++) {
    var p = {}
    for (var k in t) p[k] = (isFinite(t[k]) ? t[k] : { fajr: 5, sunrise: 6, dhuhr: 12, asr: 13, sunset: 18, maghrib: 18, isha: 18 }[k]) / 24
    t = {
      fajr: angleTime(method.fajr, p.fajr, true),
      sunrise: angleTime(RISE_SET_ANGLE, p.sunrise, true),
      dhuhr: midDay(p.dhuhr),
      asr: asrTime(p.asr),
      sunset: angleTime(RISE_SET_ANGLE, p.sunset),
      maghrib: method.maghrib ? angleTime(method.maghrib, p.maghrib) : NaN,
      isha: method.ishaMinutes ? NaN : angleTime(method.isha, p.isha)
    }
  }
  if (!method.maghrib) t.maghrib = t.sunset
  if (method.ishaMinutes) t.isha = t.maghrib + method.ishaMinutes / 60

  // High latitudes: when twilight never gets deep enough (or stays too
  // long), cap Fajr/Isha to a portion of the night.
  if (o.highLatitude !== "none" && isFinite(t.sunrise) && isFinite(t.sunset)) {
    var night = fix(t.sunrise - t.sunset, 24)
    var portion = function(angle) {
      return o.highLatitude === "middle" ? night / 2 : o.highLatitude === "seventh" ? night / 7 : angle / 60 * night
    }
    var fp = portion(method.fajr)
    if (!isFinite(t.fajr) || fix(t.sunrise - t.fajr, 24) > fp) t.fajr = t.sunrise - fp
    if (!method.ishaMinutes) {
      var ip = portion(method.isha)
      if (!isFinite(t.isha) || fix(t.isha - t.sunset, 24) > ip) t.isha = t.sunset + ip
    }
    if (method.maghrib) {
      var mp = portion(method.maghrib)
      if (!isFinite(t.maghrib) || fix(t.maghrib - t.sunset, 24) > mp) t.maghrib = t.sunset + mp
    }
  }

  var base = Date.UTC(y, m - 1, d)
  var out = {}
  for (var i = 0; i < NAMES.length; i++) {
    var name = NAMES[i]
    var h = t[name]
    if (!isFinite(h)) { out[name] = null; continue }
    var minutes = ((method.adjust && method.adjust[name]) || 0) + ((o.adjust && o.adjust[name]) || 0)
    var utc = h - lng / 15 + minutes / 60
    out[name] = Math.round((base + utc * 3600000) / 60000) * 60000
  }
  return out
}

function computeFor(date, latitude, longitude, opts) {
  return compute(date.getFullYear(), date.getMonth() + 1, date.getDate(), latitude, longitude, opts)
}

function dayKey(date) {
  var m = date.getMonth() + 1, d = date.getDate()
  return date.getFullYear() + "-" + (m < 10 ? "0" : "") + m + "-" + (d < 10 ? "0" : "") + d
}

// The first of the five prayers after nowMs: { name, time } or null.
function nextPrayer(nowMs, today, tomorrow) {
  var days = [today, tomorrow]
  for (var i = 0; i < days.length; i++) {
    if (!days[i]) continue
    for (var j = 0; j < PRAYERS.length; j++) {
      var at = days[i][PRAYERS[j]]
      if (at !== null && at > nowMs) return { name: PRAYERS[j], time: at }
    }
  }
  return null
}

// Reminders to fire now that haven't fired yet. Each event is
// { key, name, time, kind: "now" | "soon" }. "now" fires from the prayer
// time until GRACE_MS after it (so a late wake still catches it, but a
// missed prayer hours ago doesn't). "soon" fires remindBefore minutes ahead.
function dueEvents(nowMs, times, key, opts, fired) {
  var out = []
  if (!times || !opts) return out
  var done = Array.isArray(fired) ? fired : []
  for (var i = 0; i < opts.reminders.length; i++) {
    var name = opts.reminders[i]
    var at = times[name]
    if (at === null || at === undefined) continue
    var nowKey = key + ":" + name
    if (nowMs >= at && nowMs < at + GRACE_MS) {
      if (done.indexOf(nowKey) < 0) out.push({ key: nowKey, name: name, time: at, kind: "now" })
    } else if (opts.remindBefore > 0 && nowMs >= at - opts.remindBefore * 60000 && nowMs < at) {
      var soonKey = nowKey + ":soon"
      if (done.indexOf(soonKey) < 0) out.push({ key: soonKey, name: name, time: at, kind: "soon" })
    }
  }
  return out
}

// Validates the fired-reminder list read back from disk.
function sanitizeFired(raw) {
  var list = raw && Array.isArray(raw.fired) ? raw.fired : []
  var out = []
  for (var i = 0; i < list.length; i++)
    if (typeof list[i] === "string" && /^\d{4}-\d{2}-\d{2}:[a-z]{3,7}(:soon)?$/.test(list[i]) && out.indexOf(list[i]) < 0)
      out.push(list[i])
  return out.slice(-MAX_FIRED)
}

function addFired(list, keys) {
  return sanitizeFired({ fired: (list || []).concat(keys) })
}

// "~/x" and absolute paths only, no control characters.
function audioPath(value, home) {
  var s = typeof value === "string" ? value.trim() : ""
  if (s.indexOf("~/") === 0) s = home + s.slice(1)
  return /^\/[^\u0000-\u001f\u007f]{1,1024}$/.test(s) ? s : ""
}

// Minutes until a time, split for display: { hours, minutes }.
function countdown(fromMs, toMs) {
  var total = Math.max(0, Math.ceil((toMs - fromMs) / 60000))
  return { hours: Math.floor(total / 60), minutes: total % 60 }
}
