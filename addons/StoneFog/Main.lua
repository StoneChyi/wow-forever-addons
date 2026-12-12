-- StoneFog · event routing and independent saved settings.
local addon, S = ...
local events = CreateFrame("Frame")
local initialized, loading, timer, generation = false, true, nil, 0
local ready, dirty = false, false
local labels = {off="关",auto="智能",low="低",medium="中",high="高",static0="固定 0",static1="固定 1",
    steady="稳景",pair="同帧实验"}
local startupNotice
S.labels = labels
BINDING_HEADER_STONEFOG = "StoneFog 清雾"
BINDING_NAME_STONEFOG_TOGGLE = "开启 / 关闭清雾"
BINDING_NAME_STONEFOG_PANEL = "显示 / 隐藏控制面板"
BINDING_NAME_STONEFOG_BOOST = "临时高清 5 秒 / 提前结束"
local function loaded(name)
    local check = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return check and check(name)
end
function S.Print(msg) print("|cff53d9c1StoneFog|r  " .. tostring(msg)) end
function S.MapID()
    if C_Map and C_Map.GetBestMapForUnit then return C_Map.GetBestMapForUnit("player") end
end
function S.Refresh()
    if ready and S.RefreshUI then S.RefreshUI() end
end

local function number(v, fallback, lo, hi)
    if type(v) ~= "number" or v ~= v then return fallback end
    return math.max(lo, math.min(hi, v))
end
local function sanitize(d)
    d = type(d) == "table" and d or {}
    -- Keep the old selection available, but do not resume a flickering mode on upgrade.
    if d.schema == 1 and (d.mode == "auto" or d.mode == "high" or d.mode == "medium" or d.mode == "low") then
        d.lastMode, d.mode = d.mode, "off"
        startupNotice = "升级后已暂停旧档，原选择已保留。/sfog steady 试用稳景，若闪烁请立即 /sfog off。"
    elseif d.mode == "pair" then
        d.lastMode, d.mode = "pair", "off"
        startupNotice = "同帧实验在重载后已关闭。"
    end
    d.schema = 2
    if not labels[d.mode] then d.mode = "off" end
    if not labels[d.lastMode] or d.lastMode == "off" then d.lastMode = "steady" end
    if d.preset ~= "clear" and d.preset ~= "eco" then d.preset = "balanced" end
    if d.combat ~= "reduce" and d.combat ~= "pause" then d.combat = "keep" end
    d.target = math.floor(number(d.target, 144, 30, 360))
    for _, key in ipairs({"choices","custom","minimap","zones","nightMode"}) do
        if type(d[key]) ~= "table" then d[key] = {} end
    end
    for _, key in ipairs({"mute","compat","party","raid","lockPanel"}) do d[key] = d[key] == true end
    d.showMinimap = d.showMinimap ~= false
    d.theme = d.theme == "wow" and "wow" or "dark"
    d.scale = number(d.scale, 1, .60, 1.50)
    d.opacity = number(d.opacity, 1, .20, 1)
    d.textScale = number(d.textScale, 1, .80, 1.30)
    d.minimapAngle = number(d.minimapAngle, 200, 0, 360)
    local n = d.nightMode
    if n.mode ~= "on" and n.mode ~= "auto" then n.mode = "off" end
    n.bright, n.contrast = number(n.bright,78,0,100), number(n.contrast,88,0,100)
    n.from, n.to = number(n.from,20,0,23), number(n.to,6,0,23)
    local bounds = {shadow=5,view=10,detail=10,clutter=10,water=3,fx=3,spell=2,light=3,weather=3}
    for k,v in pairs(d.choices) do
        if not bounds[k] then d.choices[k] = nil
        elseif not (k=="shadow" and v=="off") then
            d.choices[k] = number(v,nil,k=="view" and 1 or 0,bounds[k])
        end
    end
    local custom = {}
    for _,g in ipairs(S.settings) do
        for _,c in ipairs(g) do custom[c[1]] = number(d.custom[c[1]],nil,c[2],c[3]) end
    end
    d.custom = custom
    return d
end

-- Only copy explicitly chosen values. No old snapshots, character information or live pointers.
local function import()
    local old = _G.FoggerDB
    if not S.blocked or type(old)~="table" or old.schema~=3 or type(old.default)~="table" then
        S.Print("仅在同时加载原版 Fogger 3.x、StoneFog 待机时可导入。")
        return
    end
    local d = {choices={}, custom={}, nightMode={}}
    for _,k in ipairs({"theme","font","scale","opacity","textScale","minimapAngle","lockPanel","showMinimap","mute"}) do
        if type(old[k])~="table" then d[k]=old[k] end
    end
    for k,v in pairs(old.default) do d.choices[k]=v end
    if type(old.custom)=="table" then for k,v in pairs(old.custom) do d.custom[k]=v end end
    if type(old.nightMode)=="table" then
        for _,k in ipairs({"mode","from","to","bright","contrast"}) do d.nightMode[k]=old.nightMode[k] end
    end
    local modes = {[0]="off",[1]="high",[2]="medium",[4]="low"}
    d.mode = modes[old.default.fog] or "off"
    d.lastMode = d.mode~="off" and d.mode or modes[old.lastFrames]
    StoneFogDB = sanitize(d)
    S.db = StoneFogDB
    S.Print("已复制原版配置。请停用 Fogger 并重载，原版存档未改动。")
end

function S.CancelForChange()
    if S.IsTesting() then S.CancelTest("设置已改变") end
end
function S.Mode(m)
    if not ready or S.blocked or not labels[m] then return end
    S.CancelForChange()
    local db = S.db
    if m ~= "off" then db.lastMode = m
    elseif db.mode ~= "off" then db.lastMode = db.mode end
    db.mode = m
    S.EngineUpdate()
    S.Refresh()
end
function S.Policy(k,v)
    S.CancelForChange()
    S.db[k] = v
    S.EngineUpdate()
    S.Refresh()
end
function S.Zone(exclude)
    local id = S.MapID()
    if not id then S.Print("暂时无法识别当前地图。") return end
    S.CancelForChange()
    S.db.zones[id] = exclude or nil
    S.EngineUpdate()
    S.Refresh()
end
function S.Reset()
    S.Mode("off")
    local d=S.db
    d.combat,d.target,d.lastMode,d.preset="keep",144,"steady","balanced"
    d.raid,d.party,d.compat,d.zones=false,false,false,{}
    S.GraphicsReset()
    S.Refresh()
    S.Print("已关闭清雾并交还画质、天气与夜间设置。")
end
function S.Status()
    local title,a,ok,fail,r = S.EngineStats()
    S.Print(("选择 %s  |  实际 %s  |  智能目标 %d FPS  |  雾等级 %s"):format(
        labels[S.db.mode],title,S.db.target,tostring(C_CVar.GetCVar("volumeFogLevel"))))
    S.Print(("本次登录累计尝试 %d，成功 %d，失败 %d，恢复 %d。"):format(a,ok,fail,r))
end

local modes = {eco="low",fast="medium",full="high"}
local warning = "检测到原版 Fogger。新版待机中，请在插件列表取消勾选 Fogger 并重载。"
local function command(input)
    local msg=(input or ""):lower():match("^%s*(.-)%s*$")
    if msg=="import" and S.blocked then return import() end
    if S.blocked then S.Print(warning); return end
    if not ready then S.Print("请等角色加载完毕。"); return end
    local cmd,arg=msg:match("^(%S*)%s*(.*)$")
    local d=S.db
    if cmd=="" then S.ToggleUI()
    elseif cmd=="options" or cmd=="config" then S.OpenUI("options")
    elseif cmd=="test" then S.Test(arg)
    elseif cmd=="report" then S.Test("report")
    elseif cmd=="stop" then S.Test("stop")
    elseif cmd=="reset" then S.ConfirmReset()
    elseif cmd=="toggle" or cmd=="on" then
        S.Mode(cmd=="toggle" and d.mode~="off" and "off" or d.lastMode)
    elseif labels[cmd] or modes[cmd] then S.Mode(modes[cmd] or cmd)
    elseif cmd=="boost" then S.Boost()
    elseif cmd=="status" then S.Status()
    elseif cmd=="style" then S.ResetStyle()
    elseif cmd=="target" and tonumber(arg) then
        S.Policy("target", math.floor(number(tonumber(arg),144,30,360)))
    elseif cmd=="night" and (arg=="auto" or arg=="on" or arg=="off" or arg=="") then
        S.CancelForChange()
        S.SetNight("mode",arg=="" and (d.nightMode.mode=="off" and "on" or "off") or arg)
    else
        S.Print("/sfog steady 稳景  ·  pair 同帧实验（可能回雾或掉帧）  ·  闪烁请立即 /sfog off")
        S.Print("/sfog 打开面板  ·  auto / low / medium / high / static0 / static1 / off")
        S.Print("toggle 开关  ·  boost 高清 5 秒  ·  target 144  ·  status 状态  ·  reset 还原")
        S.Print("test current 当前档  ·  test quick / full 含高档，可能闪烁  ·  stop 取消  ·  report 结果")
        S.Print("night off/auto/on 夜间  ·  options 设置  ·  更多命令见插件说明。")
    end
end
StoneFog_Run=command
SLASH_STONEFOG1="/sfog"
SLASH_STONEFOG2="/stonefog"
SlashCmdList.STONEFOG=command
function StoneFog_OnCompartmentClick(_,button)
    command(button=="RightButton" and "toggle" or "")
end

-- Coalesce display changes and only resume in a loaded world.
local function clearDelay()
    generation=generation+1
    if timer then timer:Cancel();timer=nil end
end
local function finish()
    clearDelay()
    loading=false
    if not ready or S.blocked then return end
    if dirty then S.GraphicsApply();dirty=false end
    S.EngineResume()
    S.Refresh()
end
local function delay(seconds)
    clearDelay()
    local token=generation
    local function later()
        if token==generation then timer=nil; finish() end
    end
    if C_Timer.NewTimer then timer=C_Timer.NewTimer(seconds,later)
    else C_Timer.After(seconds,later) end
end
local function pause(reason)
    clearDelay()
    if S.IsTesting() then S.CancelTest(reason) end
    S.EngineSuspend()
    S.Refresh()
end
local displayVars={gxwindowedresolution=true,gxfullscreenresolution=true,gxresolution=true,
                   gxwindow=true,gxmaximize=true,renderscale=true,graphicsquality=true,gxapi=true}
local function onEvent(self,event,a)
    if event=="ADDON_LOADED" then
        if a==addon then
            StoneFogDB=sanitize(StoneFogDB)
            S.db=StoneFogDB
            initialized=true
        elseif a=="Fogger" and ready and not S.blocked then
            pause("原版已加载")
            S.GraphicsShutdown()
            S.blocked=true
            ready=false
            S.Print(warning)
        end
        return
    end
    if not initialized then return end
    if event=="PLAYER_LOGIN" then
        S.blocked=not not (loaded("Fogger") or _G.Fogger_ToggleFog)
        if S.blocked then S.Print(warning); self:UnregisterAllEvents();return end
        S.GraphicsInit()
        S.EngineInit()
        ready=true
        S.InitUI()
        if startupNotice then S.Print(startupNotice) end
        if not S.db.intro then
            S.db.intro=true
            S.Print("输入 /sfog 开面板。/sfog steady 试用稳景，若闪烁请立即 /sfog off。")
        end
        return
    end
    if not ready then return end
    if event=="PLAYER_LOGOUT" then
        self:UnregisterAllEvents()
        clearDelay()
        if S.IsTesting() then S.CancelTest("退出") end
        ready=false
        S.EngineShutdown()
        S.GraphicsShutdown()
    elseif event=="PLAYER_LEAVING_WORLD" or event=="LOADING_SCREEN_ENABLED" then
        loading=true
        pause("离开当前场景")
    elseif event=="PLAYER_ENTERING_WORLD" then
        loading,dirty=true,true
        pause("进入世界")
        delay(3)
    elseif event=="LOADING_SCREEN_DISABLED" then
        if loading then finish() end
    elseif event=="CVAR_UPDATE" or event=="DISPLAY_SIZE_CHANGED" then
        if event=="CVAR_UPDATE" then
            if type(a)~="string" or a=="volumeFogLevel" then return end
            if not displayVars[a:lower()] then
                if not loading then S.GraphicsCVar(a) end
                return
            end
        end
        dirty=true
        if not loading then pause("显示设置变化"); delay(.25) end
    elseif not loading then
        if S.IsTesting() and event~="PLAYER_REGEN_ENABLED" then S.CancelTest("战斗或地图变化") end
        S.EngineUpdate()
        S.Refresh()
    end
end
events:SetScript("OnEvent",onEvent)
for _,ev in ipairs({"ADDON_LOADED","PLAYER_LOGIN","PLAYER_LOGOUT","PLAYER_ENTERING_WORLD","PLAYER_LEAVING_WORLD",
    "LOADING_SCREEN_ENABLED","LOADING_SCREEN_DISABLED","DISPLAY_SIZE_CHANGED","CVAR_UPDATE","ZONE_CHANGED_NEW_AREA",
    "PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED"}) do pcall(events.RegisterEvent,events,ev) end

if not loaded("Fogger") and not _G.Fogger_ToggleFog and not _G.SLASH_FOGGER1 then
    SLASH_STONEFOG3="/fg"
    SLASH_STONEFOG4="/fogger"
end
