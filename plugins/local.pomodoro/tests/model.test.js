// Run: node tests/model.test.js Model.js
const fs = require("fs")
const src = fs.readFileSync(process.argv[2] || __dirname + "/../Model.js", "utf8").replace(".pragma library", "")
const M = {}
new Function("exports", src + "\nObject.assign(exports,{clampMinutes,clampCount,phaseDurationMs,nextPhase,formatRemaining,progress})")(M)
const s = { focusMinutes: 25, shortBreakMinutes: 5, longBreakMinutes: 15 }
const cases = [
  ["focus 25m", M.phaseDurationMs("focus", s) === 1500000],
  ["short 5m", M.phaseDurationMs("short", s) === 300000],
  ["focus->short", M.nextPhase("focus", 1, 4) === "short"],
  ["4th focus->long", M.nextPhase("focus", 4, 4) === "long"],
  ["break->focus", M.nextPhase("long", 4, 4) === "focus"],
  ["format 25:00", M.formatRemaining(1500000) === "25:00"],
  ["format rounds up", M.formatRemaining(59001) === "01:00"],
  ["format negative", M.formatRemaining(-5) === "00:00"],
  ["clamp bad", M.clampMinutes("<b>x</b>", 25) === 25],
  ["clamp huge", M.clampMinutes(99999, 25) === 240],
  ["clamp count", M.clampCount(0, 4) === 4],
  ["progress half", M.progress(750, 1500) === 0.5],
]
let ok = true
for (const [n, p] of cases) { ok &= p; console.log(p ? "PASS" : "FAIL", n) }
process.exit(ok ? 0 : 1)
