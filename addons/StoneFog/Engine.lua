-- StoneFog · 雾效接管、帧调度与场景策略。仅在实际清雾期间挂载一个 OnUpdate。
local _, S = ...
local FOG = "volumeFogLevel"
local limits = {
    { n = 4, gap = 1/30, label = "清晰" },
    { n = 6, gap = 1/24, label = "均衡" },
    { n = 8, gap = 1/18, label = "节能" },
}
local ranks = { clear = 1, balanced = 2, eco = 3 }
local steps = { high = 1, medium = 2, low = 4, steady = 3, pair = 4,
    n5 = 5, n6 = 6, n8 = 8, n9 = 9, same = 1, empty = 1 }
local guarded = { steady = true, pair = true }
local names = {
    off = "关闭", high = "高", medium = "中", low = "低", auto = "智能",
    steady = "稳景·每 3 帧", pair = "同帧实验·每 4 帧",
    static0 = "固定 0", static1 = "固定 1", empty = "空回调", same = "同值写入",
    n5 = "每 5 帧", n6 = "每 6 帧", n8 = "每 8 帧", n9 = "每 9 帧",
    clear = "清晰", balanced = "均衡", eco = "节能",
}
local frame, update
local suspended, waiting, trial, boost = true, false, nil, false
local active, status, fault, userMode = nil, "未启动", nil, nil
local saved, last, pendingRestore
local attempts, successes, failures, restores = 0, 0, 0, 0
local interval, minGap, ticks, elapsed = 1, 0, 0, 0
local rank, best, target, slow, fast, hold, limited
local seconds, samples = 0, 0
local safeAfter, wake
local jobs = {}

-- Only low-frequency, cancelable transitions use timers. A stale callback cannot restart a stopped mode.
local function cancel(key)
    local job = jobs[key]
    jobs[key] = nil
    if job and job.timer then job.timer:Cancel() end
end

local function schedule(key, delay, fn)
    cancel(key)
    local job = {}
    jobs[key] = job
    local function fire()
        if jobs[key] ~= job then return end
        jobs[key] = nil
        fn()
    end
    if C_Timer.NewTimer then job.timer = C_Timer.NewTimer(delay, fire)
    else C_Timer.After(delay, fire) end
end

local function read()
    if not C_CVar or not C_CVar.GetCVar then return end
    local ok, v = pcall(C_CVar.GetCVar, FOG)
    if ok then return tonumber(v) end
end

local function write(value)
    local ok, result = pcall(C_CVar.SetCVar, FOG, value)
    -- Some clients have no boolean return. Accept only a matching read-back in that case.
    return ok and (result == true or read() == value)
end

local function release()
    if active and frame then frame:SetScript("OnUpdate", nil) end
    active = nil
    if saved ~= nil and last ~= nil and last ~= saved then
        local current = read()
        if current == last and write(saved) then
            restores = restores + 1
        elseif not current or current == last then
            if not pendingRestore then S.Print("雾效原值暂时无法恢复，请脱战后再关闭清雾。") end
            pendingRestore = true
            return false
        end
    end
    saved, last, pendingRestore = nil, nil, nil
    return true
end

local function cancelWarmup()
    cancel("wake")
    cancel("kick")
    waiting = false
end

local function clearBoost()
    cancel("boost")
    boost = false
end

local function stopWithError(reason)
    fault = reason
    cancelWarmup()
    clearBoost()
    release()
    S.Print(reason)
    S.Refresh()
end

local function put(value, verify)
    attempts = attempts + 1
    if write(value) then
        last = value
        if not verify or read() == value then
            successes = successes + 1
            return true
        end
    end
    failures = failures + 1
    stopWithError("雾效写入或回读失败，已停止。请检查画质设置或脱战后关闭再开。")
    return false
end

local function cadence(i)
    rank, interval, minGap = i, limits[i].n, limits[i].gap
end

local function resetWindow()
    seconds, samples, slow, fast = 0, 0, 0, 0
end

local function observe(dt)
    if dt > 0.5 then resetWindow(); return end
    seconds, samples = seconds + dt, samples + 1
    if seconds < 2 then return end
    local fps = samples / seconds
    hold = math.max(0, hold - seconds)
    seconds, samples = 0, 0
    slow = fps < target and slow + 1 or 0
    fast = fps >= target * 1.15 and fast + 1 or 0
    if slow >= 2 then
        if rank < #limits then
            cadence(rank + 1)
            -- A downgrade after a failed upgrade also prevents an immediate bounce.
            hold = 30
        else
            limited = true
        end
        slow = 0
    elseif fast >= 5 and hold <= 0 and rank > best then
        cadence(rank - 1)
        fast = 0
    end
    if fps >= target then limited = false end
end

-- Avoid turning a fixed cadence into an ever slower visible pulse. Two consecutive
-- low-FPS windows stop the mode until expressly selected again.
local function tooSlow(dt)
    seconds, samples = seconds + dt, samples + 1
    if seconds + 1e-9 < 1 then return false end
    slow = samples + 1e-6 < 60 * seconds and slow + 1 or 0
    seconds, samples = 0, 0
    if slow < 2 then return false end
    if S.db.mode == active then
        S.db.mode, userMode = "off", "off"
    end
    stopWithError("连续两秒低于 60 FPS，已停止清雾。")
    return true
end

local function pulse(_, dt)
    if active == "auto" then observe(dt) end
    if guarded[active] and tooSlow(dt) then return end
    elapsed, ticks = elapsed + dt, ticks + 1
    if ticks < interval or elapsed + 1e-9 < minGap then return end
    -- No catch-up after a late frame. Only pair can do two writes per pulse.
    elapsed, ticks = 0, 0
    if active == "empty" then return end
    local current = read()
    if current ~= (last or saved) then
        stopWithError("发现外部雾效变更，已让出控制。请关闭其它去雾功能后重新开启。")
        return
    end
    if active == "pair" then
        -- Experimental: keep the frame boundary at 0. A renderer may coalesce both changes.
        if put(1, true) then put(0, true) end
    elseif active == "same" then put(current)
    else put(current == 0 and 1 or 0) end
end

local function start(mode, floorRank)
    if mode == "off" then release(); return end
    local cap = tonumber(S.db.target) or 144
    if active == mode and (mode ~= "auto" or (best == floorRank and target == cap)) then return end
    if mode == "empty" then
        if not release() then return end
    elseif saved == nil then
        saved = read()
        if not saved or not C_CVar.SetCVar then
            stopWithError("当前客户端不支持雾效等级设置。")
            return
        end
    elseif read() ~= (last or saved) then
        stopWithError("外部已更改雾效，停止接管。")
        return
    end
    -- A stricter combat cap must never increase the load of an already throttled profile.
    local nextRank = floorRank
    if active == "auto" and mode == "auto" and floorRank > best then
        nextRank = math.max(rank, floorRank)
    end
    if active then frame:SetScript("OnUpdate", nil) end
    active, ticks, elapsed = mode, 0, 0
    if mode == "static0" or mode == "static1" then
        local v = mode == "static0" and 0 or 1
        if (last or saved) ~= v then put(v) end
        return
    end
    if mode == "auto" then
        target, best, hold, limited = cap, floorRank, 0, false
        resetWindow()
        cadence(nextRank)
    elseif ranks[mode] then
        cadence(ranks[mode])
    else
        interval, minGap = steps[mode], 0
        if guarded[mode] then resetWindow() end
        if mode == "pair" and (last or saved) ~= 0 and not put(0, true) then return end
    end
    frame:SetScript("OnUpdate", pulse)
end

local inCombat
local function policy(mode)
    local db = S.db
    if mode ~= "auto" then cancel("combat"); inCombat = nil; return mode end
    local combat = (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player"))
    if combat then cancel("combat")
    elseif inCombat and db.combat ~= "keep" then
        schedule("combat", 2, function() update(); S.Refresh() end)
    end
    inCombat = combat
    local map = S.MapID()
    if map and db.zones and db.zones[map] then return "off", nil, "地图暂停" end
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside and db.raid and kind == "raid" then return "off", nil, "团本暂停" end
        if inside and db.party and kind == "party" then return "off", nil, "小队副本暂停" end
    end
    local floorRank = ranks[db.preset] or 2
    if combat or jobs.combat then
        if db.combat == "pause" then return "off", nil, "战斗暂停" end
        if db.combat == "reduce" then floorRank = math.min(3, floorRank + 1) end
    end
    return mode, floorRank
end

update = function()
    if suspended or not S.db or not frame then return end
    local choice = trial or S.db.mode
    if not names[choice] or S.blocked then choice = "off" end
    -- An event, another trial or loading screen must not silently clear an ownership fault.
    if userMode ~= S.db.mode or (not trial and S.db.mode == "off") then
        userMode, fault = S.db.mode, nil
        clearBoost()
    end
    if pendingRestore and not release() then return end
    if fault then return end
    local mode, floorRank, reason = policy(choice)
    if mode == "off" then
        cancelWarmup()
        clearBoost()
        status = reason or "关闭"
        release()
        return
    end
    if not S.db.compat or guarded[mode] or mode == "static0" or mode == "static1" then cancel("kick") end
    if waiting then status = "加载中"; return end
    if guarded[mode] and safeAfter and not trial then
        local remaining = safeAfter - GetTime()
        if remaining > .001 then
            if not release() then return end
            waiting, status = true, "等待场景稳定"
            schedule("wake", remaining, wake)
            return
        end
    end
    if boost then mode = "high" end
    status = boost and "临时高清" or names[mode]
    start(mode, floorRank)
end

function S.EngineInit()
    frame = frame or CreateFrame("Frame")
end

function S.EngineUpdate()
    update()
end

function S.EngineSuspend()
    suspended, trial, inCombat, status = true, nil, nil, "暂停"
    cancelWarmup()
    clearBoost()
    cancel("combat")
    release()
end

-- Match the original optional lighting workaround, without scheduling a series of idle timers.
local kicks = { 1.2, 3, 8, 15 }
wake = function()
    waiting = false
    update()
    S.Refresh()
end
local function kick(i)
    if suspended or not active or trial or not S.db.compat then return end
    if not release() then return end
    waiting, status = true, "光照恢复中"
    schedule("wake", 0.5, wake)
    if kicks[i+1] then schedule("kick", kicks[i+1] - kicks[i], function() kick(i+1) end) end
end

function S.EngineResume()
    S.EngineSuspend()
    suspended = false
    safeAfter = GetTime and GetTime() + 5 or nil
    if not S.db or not frame or S.blocked or S.db.mode == "off" or fault then
        status = "关闭"
        update()
        return
    end
    waiting, status = true, "加载中"
    schedule("wake", guarded[S.db.mode] and 5 or 0.7, wake)
    if S.db.compat and not guarded[S.db.mode] and S.db.mode ~= "static0" and S.db.mode ~= "static1" then
        schedule("kick", kicks[1], function() kick(1) end)
    end
end

function S.EngineShutdown()
    S.EngineSuspend()
end

function S.EngineReady()
    return frame ~= nil and not suspended and not waiting and not jobs.kick and not S.blocked and not pendingRestore and not fault
end

function S.EngineFault()
    return fault or (pendingRestore and "尚未还原雾效")
end

function S.EngineActive()
    return active ~= nil or (trial == "off" and not S.blocked and not suspended and not pendingRestore and not fault)
end

function S.Boost()
    if not S.EngineReady() or trial or not active or fault then
        S.Print("请在加载结束、清雾运行且未测试时使用临时高清。")
        return false
    end
    if boost then clearBoost()
    else
        boost = true
        schedule("boost", 5, function() boost = false; update(); S.Refresh() end)
    end
    update()
    S.Refresh()
    return true
end

function S.SetTrial(mode)
    if mode and not names[mode] then return false, "未知测试档位" end
    if guarded[mode] and safeAfter and safeAfter - GetTime() > .001 then
        return false, "请等待场景稳定后再测试"
    end
    if mode and not S.EngineReady() then return false, "加载或恢复尚未结束" end
    if mode and fault then return false, fault end
    clearBoost()
    trial = mode
    update()
    S.Refresh()
    if fault then return false, fault end
    if pendingRestore then return false, "尚未还原雾效" end
    return true
end

function S.EngineStats()
    local text = status
    if active == "auto" then
        text = "智能·" .. limits[rank].label .. (limited and "（低于目标）" or "")
    end
    if fault then text = fault end
    if pendingRestore then text = "原值待恢复" end
    return text, attempts, successes, failures, restores, S.EngineActive()
end
