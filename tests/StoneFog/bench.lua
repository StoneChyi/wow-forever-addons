-- lua tests/StoneFog/bench.lua addons/StoneFog
local root = assert(arg[1], "expected add-on directory")
local messages, frame, created, trials, restores = {}, nil, 0, {}, 0
local ready, active, combat, trial, ticks, calls, fail, engineError = true, true, false, nil, 0, 0
local S = { db = { mode = "medium", target = 144, preset = "balanced" } }
function S.Print(message) messages[#messages+1] = message end
function S.Refresh() end
function InCombatLockdown() return combat end
function S.EngineReady() return ready end
function S.EngineActive() return active end
function S.EngineFault() return engineError end
function S.EngineStats() return "mock", calls, calls, 0, restores, active end
function S.SetTrial(mode)
    if fail and mode then return false, "模拟启动失败" end
    trial, ticks = mode, 0
    if mode then trials[#trials+1] = mode else restores = restores + 1 end
    if not mode and fail == "restore" then return false, "模拟恢复失败" end
    return true
end
function CreateFrame()
    created = created + 1
    frame = {}
    function frame:SetScript(name, callback)
        assert(name == "OnUpdate")
        self.update = callback
    end
    return frame
end
local function step(dt)
    assert(frame.update)
    ticks = ticks + 1
    local n = ({ high = 1, medium = 2, low = 4, auto = 5, same = 1 })[trial]
    if n and ticks % n == 0 and active then calls = calls + 1 end
    frame.update(frame, dt)
end
local function simulate(count, fps)
    for _ = 1, count do step(1/fps) end
end
local function close(a,b) return math.abs(a-b) < 1e-6 end
local function idle()
    assert(not S.IsTesting() and S.TestStatus() == "" and trial == nil)
    assert(not frame or not frame.update)
    assert(S.db.mode == "medium")
end
assert(loadfile(root .. "/Bench.lua"))("StoneFog", S)
idle()
S.Test("report")
S.Test("invalid")
S.blocked = true
S.Test("")
S.blocked, ready = false, false
S.Test("full")
ready, combat = true, true
S.Test("low")
combat = false
assert(not frame and #trials == 0)

-- 3 s warm-up + 10 s of UI frame intervals for each of the five modes.
S.Test("")
assert(S.IsTesting() and S.TestStatus():find("1/5", 1, true))
S.Test("quick") -- must not stack a second updater
simulate(65*60, 60)
idle()
assert(created == 1 and restores == 1 and table.concat(trials, ",") == "off,high,low,auto,off")
local saved = S.db.lastTest
local rows = saved.rows
assert(#rows == 5 and close(rows[1].seconds,10) and close(rows[1].fps,60))
assert(rows[1].writes == 0 and rows[2].writes == 600 and close(rows[3].rate,15))
assert(rows[2].p95 == 16.7 and rows[2].p99 == 16.7 and rows[2].slow == 0)
S.Test("report")
assert(#trials == 5 and created == 1)
local count = #messages
S.Test("short")
assert(#messages == count+7 and messages[count+1]:find("144 FPS",1,true))
assert(saved.target == 144 and saved.preset == "balanced")

-- Cancel/fail before or during a run. Never replace the last completed result.
S.Test("current")
assert(trial == "medium")
simulate(600, 60)
S.Test("stop")
S.CancelTest("already stopped")
idle()
assert(S.db.lastTest == saved and restores == 2)
S.Test("high")
ready = false
step(1/60)
ready = true
idle()
S.Test("high")
engineError = "fault"
step(1/60)
engineError = nil
idle()
fail = true
S.Test("quick")
fail = nil
idle()
assert(S.db.lastTest == saved and restores == 5)

-- Statistics are snapshots, never a per-frame profiler. AIO can be absent.
local snapshots, profiles = 0, 0
Enum = { AddOnProfilerMetric = { RecentAverageTime = 5 } }
C_AddOnProfiler = {
    IsEnabled = function() return true end,
    GetAddOnMetric = function(name, metric)
        assert(metric == 5)
        profiles = profiles + 1
        if name == "AdvancedInterfaceOptions" then return 0.020 end
        assert(name == "StoneFog")
        return 0.012
    end,
}
C_AddOns = { IsAddOnLoaded = function() return true end }
function UpdateAddOnMemoryUsage() snapshots = snapshots+1 end
function GetAddOnMemoryUsage(name) assert(name == "StoneFog"); return 32+snapshots end
trials = {}
S.Test("FULL")
simulate(595*100, 100)
idle()
assert(#trials == 17 and #S.db.lastTest.rows == 17)
assert(snapshots == 2 and profiles == 34 and S.db.lastTest.before == 33 and S.db.lastTest.after == 34)
assert(S.db.lastTest.rows[1].cpu == 0.012 and S.db.lastTest.rows[1].aio == 0.020)
S.Test("report")
assert(profiles == 34 and snapshots == 2)

-- Automatic pause is not counted as a clean high-performance sample.
C_AddOnProfiler.GetAddOnMetric = function() error("unavailable") end
GetAddOnMemoryUsage = function() error("unavailable") end
S.Test("auto")
simulate(300,60)
active = false
simulate(60,60)
active = true
simulate(28*60,60)
step(1)
idle()
local r = S.db.lastTest.rows[1]
assert(r.slow == 1 and close(r.paused,1) and r.cpu == nil and S.db.lastTest.after == nil)
assert(close(r.fps,1741/30) and close(r.seconds,30))
S.Test("quick")
simulate(4*13*60,60)
simulate(13*30,30)
idle()
assert(S.db.lastTest.rows[5].slow == 0)
assert(table.concat(messages,"\n"):find("超过 10%%"))
S.Test("empty")
simulate(35,1)
idle()
assert(S.db.lastTest.rows[1].p99 == 500 and S.db.lastTest.rows[1].slow == 30)
assert(created == 1)

saved = S.db.lastTest
S.Test("current")
fail = "restore"
simulate(35*60,60)
fail = nil
idle()
assert(S.db.lastTest == saved and messages[#messages]:find("模拟恢复失败",1,true))

-- Use the real engine to count individual writes, including both halves of a pair.
local fog, writes, denyZero = 2, 0, false
C_CVar = {
    GetCVar = function(key) assert(key == "volumeFogLevel"); return tostring(fog) end,
    SetCVar = function(key, value)
        assert(key == "volumeFogLevel")
        if denyZero and value == 0 then return false end
        fog, writes = value, writes + 1
        return true
    end,
}
local E = { db = { mode = "off", target = 144, preset = "balanced" }, Print = S.Print, Refresh = S.Refresh }
assert(loadfile(root .. "/Engine.lua"))("StoneFog", E)
assert(loadfile(root .. "/Bench.lua"))("StoneFog", E)
E.EngineInit()
local engine = frame
E.EngineResume()
local function advance(n, fps)
    local dt = 1/(fps or 60)
    for _ = 1, n do
        engine.update(engine, dt)
        frame.update(frame, dt)
    end
end
local function current(mode, label, expected, cmd)
    E.db.mode = mode
    E.EngineUpdate()
    local first = #messages + 1
    E.Test(cmd)
    if not cmd then assert(messages[first]:find("只测当前档", 1, true)) end
    assert(E.TestStatus():find("1/1 " .. label, 1, true))
    advance(5*60)
    local before = writes
    advance(30*60)
    assert(not E.IsTesting() and not frame.update and E.db.mode == mode and E.EngineActive())
    local result = E.db.lastTest.rows
    assert(#result == 1 and result[1].mode == mode and writes - before == expected)
    local row = result[1]
    assert(row.writes == expected and row.attempts == expected and close(row.rate, expected/30))
    assert(row.restores == 0 and row.failures == 0 and close(row.seconds, 30))
    E.Test("short")
    assert(messages[#messages]:find(label, 1, true))
end
current("steady", "稳景", 600, "current")
current("pair", "同帧实验", 900, "current")
current("steady", "稳景", 600)
current("pair", "同帧实验", 900)

-- Explicit multi-mode tests still start with the original off baseline.
for cmd, size in pairs({ quick = 5, full = 17 }) do
    E.Test(cmd)
    assert(E.TestStatus():find("1/" .. size .. " 关", 1, true))
    E.Test("stop")
    assert(E.db.mode == "pair" and E.EngineActive() and not E.IsTesting())
end

-- Denying the last 1 -> 0 transition must invalidate the sample, even on its final frame.
saved = E.db.lastTest
E.Test("current")
advance(35*60-1)
local _, a, w, errors = E.EngineStats()
denyZero = true
advance(1)
local _, attempts, successes, failures = E.EngineStats()
assert(attempts == a+2 and successes == w+1 and failures == errors+1)
assert(E.EngineFault() and not E.IsTesting() and not frame.update and not engine.update)
assert(E.db.lastTest == saved and messages[#messages]:find(E.EngineFault(), 1, true))
E.Test("current")
assert(not E.IsTesting() and messages[#messages]:find(E.EngineFault(), 1, true))

-- A low-frame-rate shutdown during warm-up must not re-enable the selected mode.
denyZero = false
E.db.mode = "steady"
E.EngineUpdate()
E.Test("current")
advance(2*30, 30)
assert(not E.IsTesting() and not frame.update and not engine.update and E.db.mode == "off")
assert(E.db.lastTest == saved and messages[#messages]:find("60 FPS", 1, true))
print("StoneFog benchmark tests OK", _VERSION)
