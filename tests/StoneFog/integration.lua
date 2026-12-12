-- Integration tests for the StoneFog event loop and module boundaries.
-- lua tests/StoneFog/integration.lua addons/StoneFog
local dir = arg[1] or "addons/StoneFog"
local frames, jobs, clock, vars, changes, mapID, combat, other
local FOG = "volumeFogLevel"
local messages = {}
local function emit(event, ...)
    for _, frame in ipairs(frames) do
        if frame.events[event] then frame.OnEvent(frame, event, ...) end
    end
end
function CreateFrame(kind)
    assert(kind == "Frame")
    local f = { events = {} }
    function f:RegisterEvent(k) self.events[k] = true end
    function f:UnregisterAllEvents() self.events = {} end
    function f:SetScript(k, v) self[k] = v end
    frames[#frames + 1] = f
    return f
end

-- Canceled timers never run. Drain in creation order before each frame update.
local function schedule(s, fn, repeatable)
    local t = { due = clock + s, fn = fn, period = repeatable and s }
    function t:Cancel() self.canceled = true end
    jobs[#jobs + 1] = t
    return t
end
C_Timer = {
    NewTimer = function(s, fn) return schedule(s, fn) end,
    NewTicker = function(s, fn) return schedule(s, fn, true) end,
    After = function(s, fn) schedule(s, fn) end,
}
local function ticks(n)
    for _ = 1, n do
        clock = clock + .01
        local queue = jobs
        jobs = {}
        for _, t in ipairs(queue) do
            if not t.canceled and t.due <= clock + 1e-9 then
                if t.period then t.due = clock + t.period else t.canceled = true end
                t.fn(t)
            end
            if not t.canceled then jobs[#jobs + 1] = t end
        end
        for _, f in ipairs(frames) do if f.OnUpdate then f.OnUpdate(f, .01) end end
    end
end
local function idle()
    for _, t in ipairs(jobs) do assert(t.canceled, "timer still active") end
    for _, f in ipairs(frames) do assert(not f.OnUpdate, "frame update still active") end
    local count = #changes
    ticks(6000)
    assert(count == #changes, "unexpected writes during one minute of idle time")
end
local function writes(key)
    local n = 0
    for _, item in ipairs(changes) do if item == key then n = n + 1 end end
    return n
end

C_AddOns = { IsAddOnLoaded = function(name) return name == "Fogger" and other end }
C_Map = { GetBestMapForUnit = function() return mapID end }
C_CVar = {
    GetCVar = function(key) return vars[key] end,
    SetCVar = function(key, val)
        assert(vars[key], "unexpected setting " .. key)
        changes[#changes+1] = key
        vars[key] = tostring(val)
        emit("CVAR_UPDATE", key)
        return true
    end,
}
function GetGameTime() return 22, 30 end
function InCombatLockdown() return combat end
function IsInInstance() return false, "none" end
function GetTime() return clock end

local function boot(conflict)
    frames, jobs, clock, changes = {}, {}, 0, {}
    mapID, combat, other = 100, false, conflict
    vars = { [FOG]="2", graphicsViewDistance="4", Brightness="50", Contrast="51", giQuality="2" }
    SlashCmdList, SLASH_STONEFOG3, SLASH_STONEFOG4 = {}, nil, nil
    local s = {}
    for _, file in ipairs({"Settings","Engine","Graphics","Bench","Main"}) do
        assert(loadfile(dir .. "/" .. file .. ".lua"))("StoneFog", s)
    end
    function s.Print(msg) messages[#messages+1] = msg end
    function s.InitUI() s.initialized = true end
    function s.RefreshUI() assert(s.initialized) end
    function s.ToggleUI() s.open = not s.open end
    function s.OpenUI(page) s.page = page end
    function s.ConfirmReset() s.confirm = true end
    emit("ADDON_LOADED", "StoneFog")
    emit("PLAYER_LOGIN")
    emit("PLAYER_ENTERING_WORLD")
    emit("LOADING_SCREEN_DISABLED")
    assert(SLASH_STONEFOG1 == "/sfog" and SlashCmdList.STONEFOG == StoneFog_Run)
    return s, SlashCmdList.STONEFOG
end

-- Old add-on loaded: no writes or UI. Only an explicit import should copy settings.
FoggerDB = {
    schema=3, default={fog=4,view=8}, custom={giQuality=1,volumeFogLevel=0},
    nightMode={mode="on",bright=85,contrast=84,own={10,20}}, base={giQuality="0"}
}
local S, run = boot(true)
run("high")
run("test")
assert(S.blocked and not S.initialized and not SLASH_STONEFOG3)
assert(S.db.mode == "off" and not S.IsTesting())
run("import")
assert(S.db == StoneFogDB and S.db.mode=="low" and S.db.lastMode=="low")
assert(S.db.choices.view==8 and S.db.custom.giQuality==1 and not S.db.custom[FOG])
assert(not S.db.choices.fog and not S.db.base and not S.db.nightMode.own)
assert(FoggerDB.default.fog==4 and FoggerDB.custom[FOG]==0)
assert(#changes==0)
idle()

-- Reload with just StoneFog. Verify deferred resume and original snapshots.
FoggerDB = nil
S, run = boot(false)
assert(S.initialized and not S.blocked and SLASH_STONEFOG3 == "/fg")
assert(vars.graphicsViewDistance=="8" and vars.giQuality=="1" and vars.Brightness=="85")
ticks(65)
assert(writes(FOG)==0)
ticks(10)
assert(writes(FOG)==1)
run("")
run("options")
run("reset")
assert(S.open and S.page=="options" and S.confirm and S.db.mode=="low")
run("OFF")
run(" toggle ")
assert(S.db.mode=="low" and vars[FOG]=="2")
ticks(3)
local count = writes(FOG)
S.SetChoice("view",9)
S.SetCustom("giQuality",3)
assert(writes(FOG)==count and vars.graphicsViewDistance=="9")
ticks(1)
assert(writes(FOG)==count+1, "graphics interaction reset fog cadence")
vars.graphicsViewDistance = "6"
emit("CVAR_UPDATE", "graphicsViewDistance")
run("night auto")
emit("PLAYER_LOGOUT")
assert(vars.graphicsViewDistance=="6" and vars.giQuality=="2" and vars[FOG]=="2")
assert(vars.Brightness=="50" and vars.Contrast=="51")
idle()

-- Fresh login: zero writes until a mode is explicitly selected.
StoneFogDB = nil
S, run = boot(false)
assert(S.db.mode=="off" and S.EngineReady())
idle()
assert(#changes==0)
run("auto")
run("target 180")
assert(S.db.target==180)
S.Zone(true)
assert(not S.EngineActive())
mapID=101
emit("ZONE_CHANGED_NEW_AREA")
ticks(10)
assert(S.EngineActive() and vars[FOG]~="2")
S.Policy("combat","pause")
run("test high")
ticks(10)
assert(S.IsTesting())
combat=true
emit("PLAYER_REGEN_DISABLED")
assert(not S.IsTesting() and not S.EngineActive() and vars[FOG]=="2" and S.db.mode=="auto")
run("test")
assert(not S.IsTesting())
combat=false
emit("PLAYER_REGEN_ENABLED")
ticks(150)
assert(not S.EngineActive())
ticks(60)
assert(S.EngineActive())
run("test")
ticks(1350)
assert(S.IsTesting() and S.db.mode=="auto")
run("stop")
assert(not S.IsTesting() and not S.db.lastTest and S.EngineActive())
run("test static0")
ticks(10)
run("off")
assert(not S.IsTesting() and vars[FOG]=="2")
idle()

-- Real quick-test plan, with user mode and diagnostics restored at its end.
run("low")
run("test quick")
ticks(6502)
local rows = assert(S.db.lastTest).rows
assert(not S.IsTesting() and S.db.mode=="low" and #rows==5)
assert(rows[1].writes==0 and rows[5].writes==0 and rows[2].writes==1000)
assert(rows[3].writes==250 and rows[4].writes>0 and rows[4].writes<rows[3].writes)
run("report")
run("status")
run("test high")
ticks(20)
emit("LOADING_SCREEN_ENABLED")
assert(not S.IsTesting() and vars[FOG]=="2")
emit("PLAYER_LEAVING_WORLD")
emit("PLAYER_ENTERING_WORLD")
emit("LOADING_SCREEN_DISABLED")
ticks(100)
assert(S.EngineActive() and vars[FOG]~="2")
assert(S.db.lastTest.rows==rows)
run("boost")
emit("DISPLAY_SIZE_CHANGED")
emit("CVAR_UPDATE","renderScale")
ticks(23)
assert(vars[FOG]=="2")
run("off")
ticks(600)
assert(S.EngineReady() and vars[FOG]=="2")
idle()

-- Missed loading-complete event uses the fallback. External writes win over restore.
run("high")
emit("PLAYER_ENTERING_WORLD")
ticks(380)
assert(S.EngineActive() and vars[FOG]~="2")
vars[FOG]="3"
emit("CVAR_UPDATE", FOG)
ticks(2)
assert(not S.EngineActive() and vars[FOG]=="3")
run("off")
assert(vars[FOG]=="3")
run("night auto")
run("high")
ticks(2)
S.Reset()
assert(not S.IsTesting() and vars.Brightness=="50" and vars[FOG]=="3")
idle()
run("high")
ticks(2)
emit("ADDON_LOADED", "Fogger")
assert(S.blocked and vars[FOG]=="3")
idle()

-- Upgrade without auto-starting an old alternating mode. Preserve all other preferences.
StoneFogDB = {schema=1,mode="auto",lastMode="low",target=180,compat=true,custom={giQuality=1}}
S, run = boot(false)
assert(S.db.schema==2 and S.db.mode=="off" and S.db.lastMode=="auto")
assert(S.db.target==180 and S.db.compat and vars.giQuality=="1")
run("test pair")
assert(not S.IsTesting() and writes(FOG)==0)
run("steady")
ticks(495)
assert(writes(FOG)==0)
ticks(10)
assert(S.EngineActive() and writes(FOG)==2)
run("pair")
assert(vars[FOG]=="0")
count=writes(FOG)
ticks(400)
assert(writes(FOG)==count+200 and vars[FOG]=="0")
run("off")
assert(S.db.lastMode=="pair" and vars[FOG]=="2")
idle()
run("toggle")
assert(S.db.mode=="pair" and vars[FOG]=="0")
emit("PLAYER_LOGOUT")
assert(vars[FOG]=="2")
idle()
S, run = boot(false)
assert(S.db.mode=="off" and writes(FOG)==0)
idle()
run("steady")
emit("PLAYER_ENTERING_WORLD")
emit("LOADING_SCREEN_DISABLED")
ticks(430)
run("off")
ticks(100)
assert(not S.EngineActive() and writes(FOG)==0)
idle()
StoneFogDB = {schema=1,mode="static0"}
S, run = boot(false)
ticks(100)
assert(vars[FOG]=="0" and S.db.mode=="static0")
run("off")
idle()
print("StoneFog integration OK", _VERSION)
