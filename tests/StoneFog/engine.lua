-- Lua 5.1/5.4. From the repository root: lua tests/StoneFog/engine.lua addons/StoneFog
local path = arg[1] or "addons/StoneFog"
local now, list, script, modeFault = 0, {}, nil, nil
local map, combat, instance = 101, false, "none"
local fog, writes, messages = 2, 0, 0
local db = { mode = "off", combat = "keep", target = 144, preset = "clear", zones = {} }
local S = { db = db, Refresh = function() end, Print = function() messages = messages + 1 end,
    MapID = function() return map end }
function InCombatLockdown() return combat end
function IsInInstance() return instance ~= "none", instance end
function CreateFrame()
    return { SetScript = function(_, event, f) assert(event == "OnUpdate"); script = f end }
end
C_Timer = {}
function C_Timer.NewTimer(delay, fn)
    local t = { time = now + delay, fn = fn }
    function t:Cancel() self.cancelled = true end
    list[#list+1] = t
    return t
end
C_CVar = {
    GetCVar = function(k)
        assert(k == "volumeFogLevel")
        if modeFault == "missing" then return nil end
        return tostring(fog)
    end,
    SetCVar = function(k, v)
        assert(k == "volumeFogLevel")
        if modeFault == "denied" or (modeFault == "restore" and v == 2) then return false end
        if (modeFault == "deny0" and v == 0) or (modeFault == "deny1" and v == 1) then return false end
        if modeFault == "hijack" and v == 1 then fog = 3; return true end
        if modeFault == "exception" then error("locked") end
        fog, writes = v, writes + 1
        if modeFault ~= "noreturn" then return true end
    end,
}
local function countTimers()
    local n = 0
    for _, job in ipairs(list) do if not job.cancelled then n = n + 1 end end
    return n
end
local function advance(dt)
    local stop = now + dt
    while true do
        local nextJob
        for _, job in ipairs(list) do
            if not job.cancelled and job.time <= stop and (not nextJob or job.time < nextJob.time) then
                nextJob = job
            end
        end
        if not nextJob then break end
        now, nextJob.cancelled = nextJob.time, true
        nextJob.fn()
    end
    now = stop
end
local function frames(fps, n)
    local count = writes
    for i = 1, n do
        advance(1/fps)
        if script then script(nil, 1/fps) end
    end
    return writes - count
end
local function choose(mode)
    db.mode = mode
    S.EngineUpdate()
end
local function checkStatus(s)
    local value = S.EngineStats()
    assert(value:find(s, 1, true), value .. " expected " .. s)
end
local function idle(v)
    assert(not script and countTimers() == 0 and fog == v)
end
assert(loadfile(path .. "/Engine.lua"))("StoneFog", S)
S.EngineInit()
assert(not S.EngineReady())
S.EngineResume()
assert(S.EngineReady())
idle(2)
for mode, n in pairs({high=1, medium=2, low=4}) do
    choose(mode)
    assert(frames(120, 120) == 120/n)
    choose("off")
    idle(2)
end
choose("static0")
assert(S.EngineActive() and fog == 0 and not script)
S.EngineUpdate()
assert(frames(60, 100) == 0)
choose("static1")
assert(fog == 1)
choose("off")
idle(2)

-- Baselines, fixed frame intervals and dual caps. No catch-up after a hitch.
for _, mode in ipairs({"off","empty","static0","static1"}) do
    assert(S.SetTrial(mode))
    assert(S.EngineActive() and frames(180, 180) == 0)
end
for mode,n in pairs({same=1,n5=5,n6=6,n8=8,n9=9}) do
    assert(S.SetTrial(mode))
    assert(frames(180, 180) == math.floor(180/n))
end
for mode, limit in pairs({clear=30, balanced=24, eco=18}) do
    assert(S.SetTrial(mode))
    assert(frames(720, 720) == limit)
    assert(frames(60, 24) == ({clear=6, balanced=4, eco=3})[mode])
    assert(frames(1, 1) == 0)
end
assert(S.SetTrial(nil))
idle(2)
assert(not S.SetTrial("unknown"))

-- Slow frames degrade one step per two bad windows. Recovery is deliberately delayed.
choose("auto")
checkStatus("清晰")
frames(60, 250)
checkStatus("均衡")
frames(60, 250)
checkStatus("节能")
db.combat, combat = "reduce", true
S.EngineUpdate()
checkStatus("节能")
combat = false
S.EngineUpdate()
advance(2.1)
frames(60, 250)
checkStatus("均衡")
frames(240, 240*12)
checkStatus("均衡")
frames(240, 240*21)
checkStatus("清晰")

-- Priority, combat grace, boost termination, and trial isolation.
db.combat, combat = "pause", true
S.EngineUpdate()
checkStatus("战斗暂停")
idle(2)
assert(not S.Boost())
combat = false
S.EngineUpdate()
advance(1.8)
assert(not script)
advance(0.3)
assert(script)
assert(S.Boost() and frames(120, 120) == 120)
assert(S.Boost())
checkStatus("智能")
assert(S.Boost()); advance(5.1); checkStatus("智能")
db.raid, instance = true, "raid"
S.EngineUpdate()
checkStatus("团本")
idle(2)
instance, db.party = "party", true
S.EngineUpdate()
checkStatus("小队副本")
db.zones[map], instance = true, "none"
S.EngineUpdate()
checkStatus("地图")
assert(S.SetTrial("high") and frames(120, 120) == 120)
assert(S.SetTrial(nil))
idle(2)
db.zones[map] = nil
S.EngineUpdate()
assert(S.Boost() and S.SetTrial("low"))
assert(frames(120, 120) == 30)
S.SetTrial(nil)
assert(S.Boost())
choose("off")
advance(10)
idle(2)

-- Repeated loads avoid duplicate callbacks. Late compatibility jobs respect manual shutdown.
db.mode, db.compat = "low", true
S.EngineResume()
advance(.3)
S.EngineResume()
advance(.5)
assert(not S.EngineReady() and not script and not S.SetTrial("high"))
advance(.25)
assert(script and not S.EngineReady())
advance(.55)
assert(not script)
advance(15)
assert(S.EngineReady() and script and countTimers() == 0)
S.EngineResume()
advance(.8)
choose("off")
advance(20)
idle(2)
S.EngineSuspend()
assert(not S.EngineReady())
S.EngineResume()
idle(2)

-- An outside change is never overwritten, including when a trial ends or the world reloads.
choose("low")
S.SetTrial("high")
frames(60, 1)
fog = 3
frames(60, 1)
assert(S.EngineFault() and not S.EngineReady())
S.SetTrial(nil)
S.EngineSuspend()
S.EngineResume()
advance(16)
idle(3)
choose("off")
assert(S.EngineReady())
fog = 2
modeFault = "noreturn"
choose("high")
assert(frames(60, 3) == 3)
modeFault = "restore"
choose("off")
assert(not script and not S.EngineReady())
modeFault = nil
S.EngineUpdate()
idle(2)
for _, failure in ipairs({"denied", "exception", "missing"}) do
    modeFault = failure
    choose("high")
    frames(60, 3)
    assert(S.EngineFault() and not script)
    modeFault = nil
    choose("off")
    idle(2)
end
choose("auto")
S.SetTrial("high")
frames(60, 3)
S.EngineShutdown()
assert(not S.EngineReady())
idle(2)
local _, attempts, success, errors, restored = S.EngineStats()
assert(attempts == success + errors and errors == 2 and success + restored == writes)

-- Fixed cadence remains independent of the old target, combat rules and speed cap.
db.mode, db.compat, db.target, combat = "off", true, 360, true
S.EngineResume()
for _, mode in ipairs({"steady","pair"}) do
    for _, fps in ipairs({60, 72, 120, 144, 180, 250}) do
        choose(mode)
        for i = 1, 3 * fps do
            local n = frames(fps, 1)
            if mode == "pair" then
                assert(fog == 0 and n == (i % 4 == 0 and 2 or 0))
            else
                assert(n == (i % 3 == 0 and 1 or 0))
            end
        end
        choose("off")
        idle(2)
    end
    -- A single low window is tolerated. The second consecutive one latches off.
    choose(mode)
    frames(30, 30)
    frames(60, 60)
    frames(59, 59)
    assert(S.EngineActive() and not S.EngineFault())
    frames(59, 59)
    assert(S.EngineFault() and db.mode == "off")
    idle(2)
    S.EngineUpdate()
    S.EngineResume()
    advance(40)
    idle(2)
    -- No compatibility re-kicks during the new modes, and no late restart on off.
    db.mode = mode
    S.EngineResume()
    advance(4.95)
    assert(not script and fog == 2)
    advance(.1)
    assert(script and countTimers() == 0)
    choose("off")
    idle(2)
end
for _, initial in ipairs({0,1,2}) do
    fog, modeFault = initial, "noreturn"
    choose("pair")
    assert(fog == 0)
    assert(frames(120, 4) == 2 and fog == 0)
    choose("off")
    idle(initial)
end
-- Neither a failed first write nor an outside change may trigger a blind second write.
fog, modeFault = 2, nil
for _, failure in ipairs({"deny1","deny0","hijack"}) do
    choose("pair")
    modeFault = failure
    local _, a = S.EngineStats()
    frames(90, 4)
    local _, b = S.EngineStats()
    assert(S.EngineFault() and b - a == (failure == "deny0" and 2 or 1))
    modeFault = nil
    choose("off")
    idle(failure == "hijack" and 3 or 2)
end
fog, modeFault = 0, "deny0"
choose("pair")
frames(120, 4)
assert(S.EngineFault() and not S.EngineReady() and not script and fog == 1)
modeFault = nil
choose("off")
idle(0)
assert(S.EngineReady())
local _, attempted, accepted, failed, restored2 = S.EngineStats()
assert(attempted == accepted + failed and failed == errors + 4 and accepted + restored2 == writes)
success, errors, restored = accepted, failed, restored2
print("StoneFog engine OK", _VERSION, success, errors, restored)
