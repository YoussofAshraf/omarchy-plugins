// Run: node tests/prayer.test.js
// Reference times were checked against an independent NOAA/Meeus solar model
// (agreement within one minute across 7 cities x 6 dates).
const fs = require("fs")
const src = fs.readFileSync(__dirname + "/../Prayer.js", "utf8").replace(".pragma library", "")
const P = {}
new Function("exports", src + "\nObject.assign(exports,{compute,options,parseLocation,methodForZone,nextPrayer,dueEvents,sanitizeFired,addFired,audioPath,countdown,dayKey,PRAYERS})")(P)

const hm = (t, zone) => new Date(t).toLocaleTimeString("en-GB", { timeZone: zone, hour: "2-digit", minute: "2-digit" })
const opts = (o) => P.options((k, f) => (o && k in o ? o[k] : f), "Asia/Riyadh")
const mk = P.compute(2026, 11, 19, 21.4225, 39.8262, opts())
const near = (t, zone, want) => { const [h, m] = hm(t, zone).split(":").map(Number), [wh, wm] = want.split(":").map(Number); return Math.abs(h * 60 + m - (wh * 60 + wm)) <= 1 }
const london = P.compute(2026, 6, 21, 51.5074, -0.1278, { method: "mwl", highLatitude: "angle" })
const londonNone = P.compute(2026, 6, 21, 51.5074, -0.1278, { method: "mwl", highLatitude: "none" })
const fired = ["2026-11-19:asr"]
const asrAt = mk.asr

const cases = [
  ["auto method for Riyadh zone is makkah", opts().method === "makkah"],
  ["auto method for America/* is isna", P.methodForZone("America/Chicago") === "isna"],
  ["unknown zone falls back to mwl", P.methodForZone("Mars/Base") === "mwl"],
  ["explicit method wins", opts({ prayerMethod: "Makkah" }).method === "makkah"],
  ["bad method -> auto", opts({ prayerMethod: "rm -rf" }).method === "makkah"],
  ["Makkah fajr ~05:14", near(mk.fajr, "Asia/Riyadh", "05:14")],
  ["Makkah sunrise ~06:34", near(mk.sunrise, "Asia/Riyadh", "06:34")],
  ["Makkah dhuhr ~12:06", near(mk.dhuhr, "Asia/Riyadh", "12:06")],
  ["Makkah asr ~15:16", near(mk.asr, "Asia/Riyadh", "15:16")],
  ["Makkah maghrib ~17:38", near(mk.maghrib, "Asia/Riyadh", "17:38")],
  ["Makkah isha ~19:08", near(mk.isha, "Asia/Riyadh", "19:08")],
  ["order is increasing", P.PRAYERS.every((p, i, a) => i === 0 || mk[a[i - 1]] < mk[p])],
  ["hanafi asr later", P.compute(2026, 11, 19, 21.4225, 39.8262, opts({ prayerAsr: "hanafi" })).asr > mk.asr],
  ["makkah isha = maghrib + 90", (() => { const t = P.compute(2026, 11, 19, 21.4225, 39.8262, { method: "makkah" }); return t.isha - t.maghrib === 90 * 60000 })()],
  ["user adjust +2 on fajr", P.compute(2026, 11, 19, 21.4225, 39.8262, opts({ prayerAdjust: { fajr: 2 } })).fajr - mk.fajr === 120000],
  ["adjust bounded", opts({ prayerAdjust: { fajr: 999, asr: "x" } }).adjust.fajr === 0],
  ["London June: no 18deg twilight without rule", londonNone.fajr === null && londonNone.isha === null],
  ["London June: angle rule fills fajr/isha", london.fajr !== null && london.isha !== null && london.fajr < london.sunrise],
  ["bad coordinates -> null", P.compute(2026, 1, 1, 95, 0, {}) === null],
  ["parseLocation ok", P.parseLocation('{"name":"Example","latitude":21.42,"longitude":39.83}').latitude === 21.42],
  ["parseLocation rejects junk", P.parseLocation("nope") === null && P.parseLocation('{"latitude":"x","longitude":1}') === null],
  ["parseLocation strips control chars", P.parseLocation('{"name":"a\\nb","latitude":1,"longitude":2}').name === "a b"],
  ["reminders default all five", opts().reminders.length === 5],
  ["reminders filtered", opts({ prayerReminders: ["fajr", "lunch", "fajr"] }).reminders.join() === "fajr"],
  ["remindBefore bounded", opts({ prayerRemindBefore: 500 }).remindBefore === 0 && opts({ prayerRemindBefore: "10" }).remindBefore === 10],
  ["due at prayer time", P.dueEvents(asrAt + 1000, mk, "2026-11-19", opts(), []).map(e => e.key).join() === "2026-11-19:asr"],
  ["not twice", P.dueEvents(asrAt + 1000, mk, "2026-11-19", opts(), fired).length === 0],
  ["not 1h late", P.dueEvents(asrAt + 3600000, mk, "2026-11-19", opts(), []).length === 0],
  ["not before time", P.dueEvents(asrAt - 60000, mk, "2026-11-19", opts(), []).length === 0],
  ["early reminder", P.dueEvents(asrAt - 5 * 60000, mk, "2026-11-19", opts({ prayerRemindBefore: 10 }), [])[0].kind === "soon"],
  ["disabled prayer skipped", P.dueEvents(asrAt + 1000, mk, "2026-11-19", opts({ prayerReminders: ["fajr"] }), []).length === 0],
  ["next prayer after asr is maghrib", P.nextPrayer(asrAt + 1000, mk, null).name === "maghrib"],
  ["next after isha is tomorrow fajr", P.nextPrayer(mk.isha + 1, mk, { fajr: mk.fajr + 86400000, dhuhr: 0, asr: 0, maghrib: 0, isha: 0 }).name === "fajr"],
  ["fired sanitized", P.sanitizeFired({ fired: ["2026-11-19:asr", "bad", 5, "2026-11-19:asr"] }).length === 1],
  ["fired capped", P.addFired([], Array.from({ length: 60 }, (_, i) => "2026-01-" + String(i % 28 + 1).padStart(2, "0") + ":fajr")).length <= 40],
  ["audioPath expands ~", P.audioPath("~/a.mp3", "/home/user") === "/home/user/a.mp3"],
  ["audioPath rejects relative/control", P.audioPath("a.mp3", "/h") === "" && P.audioPath("/a\n.mp3", "/h") === ""],
  ["countdown", (() => { const c = P.countdown(0, 72 * 60000); return c.hours === 1 && c.minutes === 12 })()],
  ["dayKey", P.dayKey(new Date(2026, 0, 5)) === "2026-01-05"],
]
let failed = 0
for (const [name, ok] of cases) { console.log((ok ? "PASS " : "FAIL ") + name); if (!ok) failed++ }
if (failed) { console.error(failed + " failed"); process.exit(1) }
