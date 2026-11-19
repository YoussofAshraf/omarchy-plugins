.pragma library

// Pure logic for the checklist: parsing due times, validating stored tasks,
// and deciding which reminders are due. Kept free of QML so node can test it.

var MAX_TASKS = 500
var MAX_TITLE = 300
var MAX_NAME = 60
var STATUSES = ["open", "done", "delegated"]

function pad(n) { return (n < 10 ? "0" : "") + n }

function atTime(base, h, m) {
  var d = new Date(base.getFullYear(), base.getMonth(), base.getDate(), h, m, 0, 0)
  return d
}

function validHM(h, m) { return h >= 0 && h <= 23 && m >= 0 && m <= 59 }

// Turns what the user typed into an epoch-ms due time.
//   ""                  -> 0 (no due time)
//   "+30m" "+2h" "+1d"  -> relative to now ("+45" means minutes)
//   "15:30"             -> today, or tomorrow if that has passed
//   "tomorrow" / "tomorrow 9:15"
//   "2026-11-20" / "2026-11-20 14:00" (also with "T")
// Returns null when the input can't be understood.
function parseDue(input, now) {
  var s = String(input === undefined || input === null ? "" : input).trim().toLowerCase()
  now = now || new Date()
  if (s === "") return 0
  if (s.length > 40) return null

  var m = s.match(/^\+\s*(\d{1,4})\s*([mhd]?)$/)
  if (m) {
    var n = Number(m[1])
    var unit = m[2] === "h" ? 3600000 : m[2] === "d" ? 86400000 : 60000
    if (n <= 0) return null
    return now.getTime() + n * unit
  }

  m = s.match(/^(\d{1,2}):(\d{2})$/)
  if (m) {
    var h = Number(m[1]), mi = Number(m[2])
    if (!validHM(h, mi)) return null
    var d = atTime(now, h, mi)
    if (d.getTime() <= now.getTime()) d = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1, h, mi)
    return d.getTime()
  }

  m = s.match(/^tomorrow(?:\s+(\d{1,2}):(\d{2}))?$/)
  if (m) {
    var th = m[1] !== undefined ? Number(m[1]) : 9
    var tm = m[2] !== undefined ? Number(m[2]) : 0
    if (!validHM(th, tm)) return null
    return new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, th, tm).getTime()
  }

  m = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})(?:[ t]+(\d{1,2}):(\d{2}))?$/)
  if (m) {
    var y = Number(m[1]), mo = Number(m[2]) - 1, da = Number(m[3])
    var dh = m[4] !== undefined ? Number(m[4]) : 9
    var dm = m[5] !== undefined ? Number(m[5]) : 0
    if (!validHM(dh, dm)) return null
    var date = new Date(y, mo, da, dh, dm)
    // Reject rollovers such as 2026-02-31.
    if (date.getFullYear() !== y || date.getMonth() !== mo || date.getDate() !== da) return null
    return date.getTime()
  }

  return null
}

// "Today 15:30", "Tomorrow 09:00", "Thu 20 Nov 14:00" style label pieces.
// Returns { day: "today"|"tomorrow"|"yesterday"|"", date: Date } so the QML
// side can translate the day word and format with the active locale.
function describeDue(due, now) {
  now = now || new Date()
  var d = new Date(due)
  var startToday = atTime(now, 0, 0).getTime()
  var startDue = atTime(d, 0, 0).getTime()
  var diffDays = Math.round((startDue - startToday) / 86400000)
  var day = diffDays === 0 ? "today" : diffDays === 1 ? "tomorrow" : diffDays === -1 ? "yesterday" : ""
  return { day: day, date: d, time: pad(d.getHours()) + ":" + pad(d.getMinutes()) }
}

function cleanText(value, max) {
  // Strip control characters (newlines included) and bound the length.
  return String(value === undefined || value === null ? "" : value)
    .replace(/[\u0000-\u001f\u007f]/g, " ").trim().slice(0, max)
}

function newId(now) {
  return (now || Date.now()).toString(36) + Math.floor(Math.random() * 1296).toString(36)
}

// Validates whatever was read from disk into a clean task list.
function sanitizeTasks(raw) {
  if (!Array.isArray(raw)) return []
  var out = []
  var seen = {}
  for (var i = 0; i < raw.length && out.length < MAX_TASKS; i++) {
    var t = raw[i]
    if (!t || typeof t !== "object") continue
    var id = String(t.id || "")
    if (!/^[0-9a-z]{1,24}$/.test(id) || seen[id]) continue
    var title = cleanText(t.title, MAX_TITLE)
    if (title === "") continue
    var due = Number(t.due)
    if (!isFinite(due) || due < 0) due = 0
    var status = STATUSES.indexOf(t.status) >= 0 ? t.status : "open"
    var assignee = status === "delegated" ? cleanText(t.assignee, MAX_NAME) : ""
    if (status === "delegated" && assignee === "") status = "open"
    seen[id] = true
    out.push({
      id: id,
      title: title,
      due: due,
      status: status,
      assignee: assignee,
      reminded: t.reminded === true,
      created: isFinite(Number(t.created)) ? Number(t.created) : 0
    })
  }
  return out
}

// Open tasks whose due time has arrived and that haven't been reminded yet.
function dueForReminder(tasks, nowMs) {
  return tasks.filter(function(t) {
    return t.status === "open" && t.due > 0 && !t.reminded && t.due <= nowMs
  })
}

function isOverdue(t, nowMs) {
  return t.status === "open" && t.due > 0 && t.due <= nowMs
}

// Open and delegated first (soonest due first, undated last), then done.
function sorted(tasks) {
  var rank = { open: 0, delegated: 1, done: 2 }
  return tasks.slice().sort(function(a, b) {
    if (rank[a.status] !== rank[b.status]) return rank[a.status] - rank[b.status]
    var ad = a.due > 0 ? a.due : Infinity, bd = b.due > 0 ? b.due : Infinity
    if (ad !== bd) return ad < bd ? -1 : 1
    return a.created - b.created
  })
}
