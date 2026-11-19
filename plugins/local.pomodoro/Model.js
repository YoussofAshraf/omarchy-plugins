.pragma library

// Pure timer logic for the Pomodoro widget, kept free of QML so it can be
// tested with node.

var PHASES = ["focus", "short", "long"]

function clampMinutes(value, fallback) {
  var n = Number(value)
  if (!isFinite(n) || n <= 0) return fallback
  return Math.min(240, Math.max(1, Math.round(n)))
}

function clampCount(value, fallback) {
  var n = Number(value)
  if (!isFinite(n) || n < 1) return fallback
  return Math.min(12, Math.round(n))
}

// settings: { focusMinutes, shortBreakMinutes, longBreakMinutes }
function phaseDurationMs(phase, s) {
  if (phase === "short") return s.shortBreakMinutes * 60000
  if (phase === "long") return s.longBreakMinutes * 60000
  return s.focusMinutes * 60000
}

// After `phase` ends, with `completed` focus sessions already finished
// (including this one if it was focus), what comes next?
function nextPhase(phase, completed, sessionsBeforeLong) {
  if (phase !== "focus") return "focus"
  return (completed > 0 && completed % sessionsBeforeLong === 0) ? "long" : "short"
}

function formatRemaining(ms) {
  var total = Math.max(0, Math.ceil(ms / 1000))
  var m = Math.floor(total / 60)
  var sec = total % 60
  return (m < 10 ? "0" : "") + m + ":" + (sec < 10 ? "0" : "") + sec
}

function progress(remainingMs, durationMs) {
  if (!(durationMs > 0)) return 0
  return Math.min(1, Math.max(0, 1 - remainingMs / durationMs))
}
