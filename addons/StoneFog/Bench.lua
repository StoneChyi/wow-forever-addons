-- Short-lived, in-game A/B tests. All timings below are UI frame intervals.
local _, S = ...
local quick = { "off", "high", "low", "auto", "off" }
local full = {
    "off", "empty", "static0", "static1", "same", "high", "medium", "low",
    "n5", "n6", "n8", "n9", "clear", "balanced", "eco", "auto", "off",
}
local labels = {
    off = "关", high = "高", medium = "中", low = "低", auto = "智能",
    steady = "稳景", pair = "同帧实验",
    empty = "空调度", same = "同值写", static0 = "静态0", static1 = "静态1",
    n5 = "间隔5", n6 = "间隔6", n8 = "间隔8", n9 = "间隔9",
    clear = "清晰", balanced = "均衡", eco = "节能",
}
local floor, ceil, min, fmt = math.floor, math.ceil, math.min, string.format
local frame, run

-- Do not enable profiling, collect garbage, or hook the client's CVar API.
local function number(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok and (not canaccessvalue or canaccessvalue(value))
        and (not issecretvalue or not issecretvalue(value))
        and type(value) == "number" and value >= 0 and value < math.huge then
        return value
    end
end

local function cpu(name)
    local metric = Enum and Enum.AddOnProfilerMetric
    if not metric or not metric.RecentAverageTime or not C_AddOnProfiler then return end
    if C_AddOnProfiler.IsEnabled then
        local ok, enabled = pcall(C_AddOnProfiler.IsEnabled)
        if not ok or not enabled then return end
    end
    if name ~= "StoneFog" and C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, name)
        if not ok or not loaded then return end
    end
    return number(C_AddOnProfiler.GetAddOnMetric, name, metric.RecentAverageTime)
end

-- Snapshot the whole run only. Updating add-on memory counters can stall a frame.
local function memory()
    local update = C_AddOns and C_AddOns.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
    local get = C_AddOns and C_AddOns.GetAddOnMemoryUsage or GetAddOnMemoryUsage
    if update and get and pcall(update) then return number(get, "StoneFog") end
end

-- Fixed upper bound of 5001 bins, even if the game renders thousands of frames/s.
-- 0.1 ms resolution. Values in the final bucket are displayed as >= 500 ms.
local function percentile(t, fraction)
    local left = ceil(t.frames * fraction)
    for i = 0, 5000 do
        left = left - (t.hist[i] or 0)
        if left <= 0 then return i / 10 end
    end
    return 500
end
local function ms(value)
    return value >= 500 and "≥500" or fmt("%.1f", value)
end

local function showRow(i, r, details)
    local flag = ""
    if r.paused > 0 then flag = flag .. fmt(" 暂停%.1fs", r.paused) end
    if r.failures > 0 then flag = flag .. fmt(" 失败%d", r.failures) end
    S.Print(fmt("%d %s  %.1f FPS  P95/99 %s/%s ms  慢帧%d  写%.1f次/s%s",
        i, labels[r.mode], r.fps, ms(r.p95), ms(r.p99), r.slow, r.rate, flag))
    if details then
        local text = fmt("%.2fs  尝试%d 成功%d 还原%d  慢帧%.1f次/分",
            r.seconds, r.attempts, r.writes, r.restores, r.slow * 60 / r.seconds)
        if r.cpu then text = text .. fmt("  StoneFog %.3fms", r.cpu) end
        if r.aio then text = text .. fmt("  AIO %.3fms", r.aio) end
        S.Print(text)
    end
end

local function summary(data, compact)
    local rows = data.rows
    local a, b = rows[1], rows[#rows]
    if #rows > 1 and a.mode == "off" and b.mode == "off" and a.fps > 0 then
        local delta = (b.fps - a.fps) * 100 / a.fps
        S.Print(fmt("首尾关雾基线 %.1f → %.1f FPS，漂移 %+.1f%%%s", a.fps, b.fps, delta,
            math.abs(delta) > 10 and "，超过 10%，建议重测。" or "。"))
    end
    if not compact and data.before and data.after then
        S.Print(fmt("StoneFog 内存快照 %.0f → %.0f KB（含测试缓存，受垃圾回收影响）。",
            data.before, data.after))
    end
end

local function report(data, compact)
    if type(data) ~= "table" or data.version ~= 1 or type(data.rows) ~= "table"
        or #data.rows == 0 or #data.rows > #full then
        return S.Print("还没有完整的测试记录。")
    end
    local policy = labels[data.preset]
    if policy and type(data.target) == "number" then
        S.Print(fmt("上次完整测试  智能上限 %s  目标 %.0f FPS  慢帧 >33.3ms", policy, data.target))
    else
        S.Print("上次完整测试。慢帧指界面帧间隔 >33.3ms。")
    end
    if not compact then S.Print("耗时为每段结束时的近期插件均值。AIO 指 AdvancedInterfaceOptions。") end
    for i, row in ipairs(data.rows) do
        if not pcall(showRow, i, row, not compact) then return S.Print("记录不完整，请重新测试。") end
    end
    if not pcall(summary, data, compact) then S.Print("记录不完整，请重新测试。") end
end

function S.IsTesting() return run ~= nil end
function S.TestStatus()
    if not run then return "" end
    local t = run
    return fmt("%d/%d %s %s%ds", t.index, #t.plan, labels[t.mode],
        t.warming and "预热" or "采样", ceil(math.max(0, (t.warming and t.warm or t.sample) - t.time)))
end

local function engineFault()
    local fault = S.EngineFault and S.EngineFault()
    if fault then return type(fault) == "string" and fault or "清雾引擎异常" end
end

local function finish(reason)
    local t = run
    if not t then return end
    run = nil
    frame:SetScript("OnUpdate", nil)
    t.hist = nil
    local ok, restored, err = pcall(S.SetTrial, nil)
    if not ok or restored == false then
        S.Print("已停止测试，恢复原模式失败，请用 /sfog off 检查。" .. tostring(err or reason or ""))
    elseif reason then
        S.Print("已停止测试，" .. reason:gsub("。$", "") .. "。")
    else
        local result = { version = 1, rows = t.rows, before = t.before, after = memory(),
            target = t.target, preset = t.preset }
        S.db.lastTest = result
        summary(result)
        S.Print("测试结束。/sfog test short 查看简表，/sfog test report 查看详情。")
    end
    S.Refresh()
end
function S.CancelTest(reason)
    finish(reason or "已取消")
end

local function startSegment(t)
    t.index = t.index + 1
    t.mode = t.plan[t.index]
    if not t.mode then return finish() end
    t.time, t.warming = 0, true
    local ok, success, reason = pcall(S.SetTrial, t.mode)
    if not ok or not success then
        return finish(reason or ("无法切换到" .. labels[t.mode]))
    end
    S.Print(fmt("%d/%d %s，预热 %d 秒，采样 %d 秒。", t.index, #t.plan, labels[t.mode], t.warm, t.sample))
end

local function endSegment(t)
    local _, attempts, writes, failures, restores = S.EngineStats()
    local row = {
        mode = t.mode, seconds = t.time, fps = t.frames / t.time,
        p95 = percentile(t, .95), p99 = percentile(t, .99), slow = t.slow,
        attempts = attempts - t.attempts, writes = writes - t.writes,
        failures = failures - t.failures, restores = restores - t.restores, paused = t.paused,
        cpu = cpu("StoneFog"), aio = cpu("AdvancedInterfaceOptions"),
    }
    row.rate = row.writes / t.time
    t.rows[t.index] = row
    showRow(t.index, row)
    startSegment(t)
end

local function update(_, dt)
    local t = run
    if not t or dt <= 0 then return end
    local fault = engineFault()
    if fault then return finish(fault) end
    if S.blocked or not S.EngineReady() then return finish("当前场景不可测试") end
    t.time = t.time + dt
    if t.warming then
        if t.time + 1e-8 >= t.warm then
            t.warming, t.time, t.frames, t.slow, t.paused = false, 0, 0, 0, 0
            t.hist = {}
            local _, attempts, writes, failures, restores = S.EngineStats()
            t.attempts, t.writes, t.failures, t.restores = attempts, writes, failures, restores
        end
        return
    end
    local bucket = min(5000, floor(dt * 10000 + .5))
    t.hist[bucket] = (t.hist[bucket] or 0) + 1
    t.frames = t.frames + 1
    if dt > 1/30 then t.slow = t.slow + 1 end
    if t.mode == "auto" then
        local active
        if S.EngineActive then active = S.EngineActive() else active = select(6, S.EngineStats()) end
        if not active then t.paused = t.paused + dt end
    end
    if t.time + 1e-8 >= t.sample then endSegment(t) end
end

function S.Test(arg)
    local cmd = (arg or ""):lower():match("^%s*(.-)%s*$")
    if cmd == "stop" then
        if run then return S.CancelTest("手动停止") end
        return S.Print("当前没有测试在运行。")
    end
    if run then return S.Print(S.TestStatus() .. "，输入 /sfog test stop 停止。") end
    if cmd == "report" or cmd == "short" then return report(S.db.lastTest, cmd == "short") end
    local fault = engineFault()
    if fault then return S.Print("无法开始测试，" .. fault) end
    if S.blocked or not S.EngineReady() then return S.Print("请等清雾引擎就绪后再测试。") end
    if InCombatLockdown and InCombatLockdown() then return S.Print("请脱战后测试。") end
    local plan, warm, sample = nil, 5, 30
    if cmd == "" and (S.db.mode == "steady" or S.db.mode == "pair") then
        cmd = "current"
        S.Print("已选择" .. labels[S.db.mode] .. "，本次只测当前档。/sfog test quick 会切到高档，可能闪烁。")
    end
    if cmd == "" or cmd == "quick" then
        plan, warm, sample = quick, 3, 10
    elseif cmd == "full" then
        plan = full
    else
        if cmd == "current" then cmd = S.db.mode end
        if not labels[cmd] then
            return S.Print("/sfog test quick、full、current、单个档位、stop、short 或 report。")
        end
        plan = { cmd }
    end
    S.Print(fmt("预计 %d 秒。固定视角，保持前台，勿改画质。/sfog test stop 可随时停止。", #plan * (warm + sample)))
    S.Print("记录界面帧间隔和采样期间的成功写入，慢帧指 >33.3ms。临时测试不保存档位。")
    frame = frame or CreateFrame("Frame")
    run = { plan = plan, warm = warm, sample = sample, index = 0, rows = {}, before = memory(),
        target = S.db.target, preset = S.db.preset }
    frame:SetScript("OnUpdate", update)
    startSegment(run)
    S.Refresh()
end
