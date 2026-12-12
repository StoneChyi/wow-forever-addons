-- Lua 5.1 / 5.4. Exercise the real UI and controllers with lightweight widget doubles.
-- lua tests/StoneFog/ui.lua addons/StoneFog
local dir = arg[1] or "addons/StoneFog"
unpack = unpack or table.unpack
tinsert = table.insert
math.atan2 = math.atan2 or function(y,x) return math.atan(y,x) end
StaticPopupDialogs, UISpecialFrames, SlashCmdList = {}, {}, {}
YES, NO = "Yes", "No"
local nodes, reads, writes, clock = {}, {}, {}, 0
local values = { volumeFogLevel="2", Brightness="50", Contrast="51", shadowMode="2" }
local Widget = {}
local function nop() end
for name in ("SetJustifyH SetJustifyV SetBackdrop SetBackdropBorderColor SetVertexColor SetTextColor " ..
        "SetFrameStrata SetClampedToScreen SetMovable EnableMouse RegisterForDrag RegisterForClicks " ..
        "SetObeyStepOnDrag SetAllPoints SetOrientation SetTexCoord SetTexture SetOwner " ..
        "SetFrameLevel StartMoving StopMovingOrSizing"):gmatch("%S+") do Widget[name] = nop end
local function call(node, key, ...)
    if node.scripts[key] then node.scripts[key](node, ...) end
end
function CreateFrame(kind, name, parent, template)
    local w = setmetatable({kind=kind, parent=parent, template=template, events={}, scripts={},
                            shown=true, enabled=true, children={}}, {__index=Widget})
    nodes[#nodes+1] = w
    if parent then table.insert(parent.children,w) end
    if name then assert(not _G[name],name);_G[name]=w end
    return w
end
function Widget:SetScript(k, f) self.scripts[k] = f end
function Widget:HookScript(k, f)
    local old=self.scripts[k]
    self.scripts[k]=function(...) if old then old(...) end; f(...) end
end
function Widget:RegisterEvent(k) self.events[k]=true end
function Widget:UnregisterAllEvents() self.events={} end
function Widget:CreateTexture() return CreateFrame("Texture",nil,self) end
function Widget:CreateFontString() return CreateFrame("FontString",nil,self) end
function Widget:SetHighlightTexture() self.hl=self:CreateTexture() end
function Widget:GetHighlightTexture() return self.hl end
function Widget:SetThumbTexture() self.thumb=self:CreateTexture() end
function Widget:GetThumbTexture() return self.thumb end
function Widget:SetSize(w,h) assert(w>0 and h>0);self.w,self.h=w,h end
function Widget:GetWidth() return self.w end
function Widget:GetHeight() return self.h end
function Widget:GetFrameLevel() return 1 end
function Widget:GetCenter() return 100,100 end
function Widget:GetEffectiveScale() return 1 end
function Widget:SetScale(v) self.scale=v end
function Widget:SetBackdropColor(r,g,b,a) self.alpha=a end
function Widget:SetPoint(...) self.point={...} end
function Widget:ClearAllPoints() self.point=nil end
function Widget:GetFont() return self.font or "default",self.fontSize or 12,"" end
function Widget:SetFont(face,size) self.font,self.fontSize=face,size; return true end
function Widget:SetText(t) self.text=t end
function Widget:AddLine(t) self.lastLine=t end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
    return self.shown and (not self.parent or self.parent:IsVisible())
end
local function propagate(w, event)
    call(w,event)
    for _,c in ipairs(w.children) do if c.shown then propagate(c,event) end end
end
function Widget:SetShown(b)
    local was=self:IsVisible()
    self.shown=b
    local now=self:IsVisible()
    if now~=was then propagate(self, now and "OnShow" or "OnHide") end
end
function Widget:Show() self:SetShown(true) end
function Widget:Hide() self:SetShown(false) end
function Widget:SetMinMaxValues(lo,hi) self.lo,self.hi=lo,hi end
function Widget:SetValueStep(v) self.step=v end
function Widget:SetValue(v)
    assert(v>=self.lo and v<=self.hi,"slider out of range")
    self.value=v
    call(self,"OnValueChanged",v)
end
function Widget:Enable() self.enabled=true end
function Widget:Disable() self.enabled=false end
local function event(k,...)
    for _,w in ipairs(nodes) do if w.events[k] then call(w,"OnEvent",k,...) end end
end
local function ticks(n)
    for _=1,n do
        clock=clock+.01
        for _,w in ipairs(nodes) do
            if w.scripts.OnUpdate and w:IsVisible() then call(w,"OnUpdate",.01) end
        end
    end
end
local function sliders(visible)
    local list={}
    for _,w in ipairs(nodes) do
        if w.kind=="Slider" and (not visible or w:IsVisible()) then list[#list+1]=w end
    end
    return list
end
local function button(label, y)
    for _,b in ipairs(nodes) do
        if b.kind=="Button" and b:IsVisible() and (b.text==label or (b.label and b.label.text==label))
            and (not y or b.point[3]==-y) then
            return b
        end
    end
    error("button not found: "..label)
end
local function click(label, y) call(button(label,y),"OnClick","LeftButton") end
local function tooltip(label)
    local b=button(label)
    GameTooltip.lastLine=nil
    call(b,"OnEnter")
    assert(GameTooltip:IsShown() and GameTooltip.lastLine,label)
    call(b,"OnLeave")
    return GameTooltip.lastLine
end
-- Check direct children and allow one em per character for Chinese labels.
-- The widget doubles cannot measure actual glyphs in the game font.
local function checkFogLayout(page)
    local stop, guard
    for i,w in ipairs(page.children) do
        local x,y=w.point[2],-w.point[3]
        assert(x>=0 and y>=0 and x+w.w<=page.w and y+w.h<=page.h,"fog control outside page")
        for j=1,i-1 do
            local prev=page.children[j]
            local left,top=prev.point[2],-prev.point[3]
            assert(x+w.w<=left or left+prev.w<=x or y+w.h<=top or top+prev.h<=y,"fog controls overlap")
        end
        local f=w.label or w
        if f.text and f.text:find("[\128-\255]") then
            local _,chars=f.text:gsub("[^\128-\191]","")
            assert(chars*f.fontSize<=f.w and f.fontSize<=f.h,f.text)
            stop=stop or f.text:find("/sfog off",1,true)
            guard=guard or f.text:find("60 FPS",1,true)
        end
    end
    assert(stop and guard,"missing stop command or low-FPS warning")
end
local popup, settingsPanel
function StaticPopup_Show(k) popup=assert(StaticPopupDialogs[k]) end
UIParent=CreateFrame("Frame");UIParent:SetSize(1440,900)
Minimap=CreateFrame("Frame");Minimap:SetSize(160,160)
GameTooltip=CreateFrame("GameTooltip")
Settings={
    RegisterCanvasLayoutCategory=function(p) return p end,
    RegisterAddOnCategory=function(p) settingsPanel=p end,
}
C_Timer={NewTimer=function() return {Cancel=nop} end}
C_AddOns={IsAddOnLoaded=function() return false end}
C_Map={GetBestMapForUnit=function() return 12 end}
C_CVar={
    GetCVar=function(k) reads[k]=(reads[k] or 0)+1;return values[k] end,
    SetCVar=function(k,v) writes[k]=(writes[k] or 0)+1;values[k]=tostring(v);event("CVAR_UPDATE",k);return true end,
}
function GetTime() return clock end
function GetFramerate() return 100 end
function GetCursorPosition() return 100,200 end
function InCombatLockdown() return false end
local S, messages={},{}
for _,file in ipairs({"Settings","Engine","Graphics","Bench","UI","Main"}) do
    assert(loadfile(dir.."/"..file..".lua"))("StoneFog",S)
end
function S.Print(t) messages[#messages+1]=t end
for _,g in ipairs(S.settings) do for _,c in ipairs(g) do values[c[1]]=tostring(c[2]) end end
event("ADDON_LOADED","StoneFog")
event("PLAYER_LOGIN")
event("PLAYER_ENTERING_WORLD")
event("LOADING_SCREEN_DISABLED")
local mini=assert(StoneFogMinimapButton)
assert(settingsPanel and settingsPanel.name=="StoneFog" and not StoneFogWindow and #sliders()==0)
call(mini,"OnEnter");assert(GameTooltip:IsShown())
assert(GameTooltip.lastLine:find("/sfog off",1,true))
call(mini,"OnLeave");assert(not GameTooltip:IsShown())
call(mini,"OnDragStart");ticks(1);call(mini,"OnDragStop")
assert(S.db.minimapAngle==90 and not mini.scripts.OnUpdate)
ticks(500) -- let the scene settle before opting in
assert(S.db.mode=="off" and not writes.volumeFogLevel)
call(mini,"OnClick","RightButton")
assert(S.db.mode=="steady" and not StoneFogWindow)
call(mini,"OnClick","LeftButton")
local main=assert(StoneFogWindow)
assert(main:IsShown() and main.scripts.OnUpdate and #sliders()==1)
assert(main.w==530 and main.h==536)
checkFogLayout(button("稳景").parent)
assert(tooltip("固定 0"):find("不保证清雾",1,true))
assert(tooltip("稳景"):find("仍可能闪烁",1,true))
assert(tooltip("同帧实验"):find("可能无法清雾",1,true))
click("低")
ticks(55)
assert(S.db.mode=="low" and writes.volumeFogLevel>0)
click("仅停止清雾")
assert(S.db.mode=="off" and values.volumeFogLevel=="2")
click("稳景")
local start=writes.volumeFogLevel
ticks(3)
assert(S.db.mode=="steady" and writes.volumeFogLevel==start+1)
click("同帧实验")
start=writes.volumeFogLevel
ticks(4)
assert(S.db.mode=="pair" and writes.volumeFogLevel==start+2 and values.volumeFogLevel=="0")
click("测试");click("当前档 35 秒")
assert(S.IsTesting() and S.TestStatus():find("同帧实验",1,true))
S.ToggleUI();click("仅停止清雾")
assert(not S.IsTesting() and S.db.mode=="off" and values.volumeFogLevel=="2")
click("画面");click("高",65)
assert(S.db.choices.view==9 and values.graphicsViewDistance=="9")
click("继承",65)
assert(not S.db.choices.view and values.graphicsViewDistance=="1")
click("夜间");click("开",29)
assert(S.NightActive() and values.Brightness=="78" and #sliders(true)==4)
click("关",29)
assert(not S.NightActive() and values.Brightness=="50")

-- Each advanced subgroup builds once. Only its visible sliders should read CVars.
click("高级")
local total=0
for _,g in ipairs(S.settings) do
    reads={}
    click(g.title)
    assert(#sliders(true)==#g)
    total=total+#g
    assert(#sliders()==total+5)
    for _,c in ipairs(g) do assert(reads[c[1]]==1,c[1]); reads[c[1]]=nil end
    assert(not next(reads),"unexpected CVar reads outside selected group")
end
assert(total==33)
local target = sliders(true)[1]
local before=writes.graphicsViewDistance or 0
for v=2,8 do target:SetValue(v) end
S.Refresh()
assert(target.value==8 and writes.graphicsViewDistance==before)
call(target,"OnMouseUp","LeftButton")
assert(writes.graphicsViewDistance==before+1 and S.db.custom.graphicsViewDistance==8)
call(target,"OnMouseUp","RightButton")
assert(writes.graphicsViewDistance==before+2 and not S.db.custom.graphicsViewDistance)
target:SetValue(7)
click("清雾")
reads={}
S.Refresh()
assert(not next(reads),"hidden advanced controls refreshed")
click("高级")
assert(target.value==1 and writes.graphicsViewDistance==before+2)
values.RAIDweatherDensity=nil
S.Refresh()
assert(not sliders(true)[9].enabled)
click("外观")
click("经典金色");click("Arial")
assert(S.db.theme=="wow" and S.db.font=="arial")
local opts=sliders(true)
opts[1]:SetValue(130);call(opts[1],"OnMouseUp","LeftButton")
opts[2]:SetValue(70);call(opts[2],"OnMouseUp","LeftButton")
assert(main.scale==1.3 and main.alpha==.7)
opts[3]:SetValue(130);call(opts[3],"OnMouseUp","LeftButton")
click("清雾")
assert(button("稳景").label.fontSize==16)
checkFogLayout(button("稳景").parent)
click("外观")
click("关",251)
assert(not mini:IsShown() and S.db.minimap.hide)
click("恢复外观")
assert(mini:IsShown() and S.db.theme=="dark" and main.scale==1 and main.alpha==1)
assert(main.point[1]=="CENTER" and S.db.font=="game")

-- Real diagnostic run should hide the window, detach its status updater and restore the prior mode.
click("测试");click("快测 65 秒")
assert(S.IsTesting() and not main:IsShown() and not main.scripts.OnUpdate)
ticks(6502)
assert(not S.IsTesting() and S.db.mode=="off" and #S.db.lastTest.rows==5)
S.ToggleUI()
local prev=#messages
click("聊天简表");assert(#messages>prev)
click("当前档 35 秒");assert(S.IsTesting())
S.ToggleUI();click("停止测试")
assert(not S.IsTesting() and #S.db.lastTest.rows==5)
click("清雾");click("智能");click("全部还原")
assert(popup and S.db.mode=="auto")
popup.OnAccept()
assert(S.db.mode=="off")
S.ToggleUI()
assert(not main:IsShown() and not main.scripts.OnUpdate)
click("打开独立面板  /sfog")
assert(main:IsShown() and #sliders(true)==1)
local baseline=#nodes
for _=1,20 do
    for _,tab in ipairs({"清雾","画面","夜间","高级","测试","外观"}) do click(tab) end
    S.ToggleUI();assert(not main:IsShown() and not main.scripts.OnUpdate)
    S.ToggleUI()
end
assert(#nodes==baseline and #UISpecialFrames==1,"UI objects accumulated")
main:Hide()
reads={}
S.Refresh();ticks(200)
assert(not next(reads))
for _,n in ipairs(nodes) do assert(not n.scripts.OnUpdate,"stale update handler") end
-- With LibDataBroker + LibDBIcon provided, the alternative launcher must bind the
-- same handlers without creating another native minimap button.
local launcher, shown
local libs={
    ["LibDataBroker-1.1"]={NewDataObject=function(_,name,data)
        assert(name=="StoneFog" and data.type=="launcher")
        return data
    end},
    ["LibDBIcon-1.0"]={
        Register=function(_,name,data,settings)
            assert(name=="StoneFog" and settings==S.db.minimap)
            launcher,shown=data,not settings.hide
        end,
        Show=function(_,name) assert(name=="StoneFog");shown=true end,
        Hide=function(_,name) assert(name=="StoneFog");shown=false end,
    },
}
function LibStub(name) return libs[name] end
S.db.showMinimap=false
S.InitUI()
assert(launcher and not shown and S.db.minimap.hide)
S.ResetStyle()
assert(shown and not S.db.minimap.hide)
launcher.OnTooltipShow(GameTooltip)
launcher.OnClick(nil,"RightButton")
assert(S.db.mode=="steady")
launcher.OnClick(nil,"RightButton")
assert(S.db.mode=="off")
launcher.OnClick(nil,"LeftButton")
assert(main:IsShown())
main:Hide()
assert(not main.scripts.OnUpdate)
print("StoneFog UI OK",_VERSION)
