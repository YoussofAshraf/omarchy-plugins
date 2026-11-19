// Run: node tests/model.test.js
const fs = require("fs")
const src = fs.readFileSync(__dirname + "/../Model.js", "utf8").replace(".pragma library", "")
const M = {}
new Function("exports", src + "\nObject.assign(exports,{parseDue,describeDue,sanitizeTasks,dueForReminder,isOverdue,sorted,cleanText})")(M)

const now = new Date(2026, 10, 19, 14, 0) // Thu 19 Nov 2026 14:00 local
const at = (y, mo, d, h, mi) => new Date(y, mo, d, h, mi).getTime()
const cases = [
  ["empty -> no due", M.parseDue("", now) === 0],
  ["+30m", M.parseDue("+30m", now) === now.getTime() + 1800000],
  ["+45 is minutes", M.parseDue("+45", now) === now.getTime() + 2700000],
  ["+2h", M.parseDue("+2h", now) === now.getTime() + 7200000],
  ["+0 rejected", M.parseDue("+0", now) === null],
  ["15:30 today", M.parseDue("15:30", now) === at(2026, 10, 19, 15, 30)],
  ["09:00 rolls to tomorrow", M.parseDue("9:00", now) === at(2026, 10, 20, 9, 0)],
  ["25:00 rejected", M.parseDue("25:00", now) === null],
  ["tomorrow", M.parseDue("tomorrow", now) === at(2026, 10, 20, 9, 0)],
  ["Tomorrow 18:15", M.parseDue("Tomorrow 18:15", now) === at(2026, 10, 20, 18, 15)],
  ["iso date+time", M.parseDue("2026-12-01 08:05", now) === at(2026, 11, 1, 8, 5)],
  ["iso T", M.parseDue("2026-12-01T08:05", now) === at(2026, 11, 1, 8, 5)],
  ["feb 31 rejected", M.parseDue("2026-02-31", now) === null],
  ["junk rejected", M.parseDue("next week-ish", now) === null],
  ["describe tomorrow", M.describeDue(at(2026, 10, 20, 9, 0), now).day === "tomorrow"],
  ["describe today time", M.describeDue(at(2026, 10, 19, 15, 5), now).time === "15:05"],
  ["sanitize drops bad", M.sanitizeTasks([{ id: "a", title: "" }, { id: "BAD!", title: "x" }, 5, null]).length === 0],
  ["sanitize dedupes", M.sanitizeTasks([{ id: "a", title: "x" }, { id: "a", title: "y" }]).length === 1],
  ["sanitize strips newlines", M.sanitizeTasks([{ id: "a", title: "a\nb" }])[0].title === "a b"],
  ["sanitize bounds title", M.sanitizeTasks([{ id: "a", title: "x".repeat(1000) }])[0].title.length === 300],
  ["delegated w/o name -> open", M.sanitizeTasks([{ id: "a", title: "x", status: "delegated" }])[0].status === "open"],
  ["bad status -> open", M.sanitizeTasks([{ id: "a", title: "x", status: "<b>" }])[0].status === "open"],
  ["markup title kept as text", M.sanitizeTasks([{ id: "a", title: '<img src="https://e.invalid/t">' }])[0].title === '<img src="https://e.invalid/t">'],
  ["not an array", M.sanitizeTasks({}).length === 0],
  ["due for reminder", M.dueForReminder([
      { id: "a", status: "open", due: 1, reminded: false },
      { id: "b", status: "open", due: 1, reminded: true },
      { id: "c", status: "done", due: 1, reminded: false },
      { id: "d", status: "delegated", due: 1, reminded: false },
      { id: "e", status: "open", due: 0, reminded: false },
      { id: "f", status: "open", due: 99, reminded: false }], 50).map(t => t.id).join() === "a"],
  ["sort", M.sorted([
      { id: "d", status: "done", due: 1, created: 0 },
      { id: "n", status: "open", due: 0, created: 0 },
      { id: "s", status: "open", due: 5, created: 0 },
      { id: "g", status: "delegated", due: 1, created: 0 }]).map(t => t.id).join("") === "sngd"],
]
let ok = true
for (const [n, p] of cases) { ok &= p; console.log(p ? "PASS" : "FAIL", n) }
process.exit(ok ? 0 : 1)
