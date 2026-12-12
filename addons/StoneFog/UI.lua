-- StoneFog · build just the current page, reuse its controls and sleep when hidden.
local addon, S = ...
local W,H = 530, 536
local icon = "Interface\\Icons\\Spell_Frost_FrostNova"
local white = "Interface\\Buttons\\WHITE8X8"
local bg = {bgFile=white,edgeFile=white,edgeSize=1}
local wnd, title, status, rate, db, mini, libIcon
local pages, tabs, texts = {}, {}, {}
local selected, lastTime, lastWrites, advanced = "fog", 0, 0, 1
local fontPaths = {friz="Fonts\\FRIZQT__.TTF",arial="Fonts\\ARIALN.TTF",
    express="Interface\\AddOns\\EllesmereUI\\media\\fonts\\Expressway.ttf",
    morph="Fonts\\MORPHEUS.TTF",skurri="Fonts\\SKURRI.TTF"}
local function accent()
    if db.theme=="wow" then return 1,.82,.34 end
    local e = _G.EllesmereUI
    local c = type(e)=="table" and e.ELLESMERE_GREEN
    if type(c)=="table" and tonumber(c.r) and tonumber(c.g) and tonumber(c.b) then return c.r,c.g,c.b end
    return .32,.87,.78
end
local function applyFont(v)
    local face = fontPaths[db.font]
    if not face then
        for _,path in pairs(fontPaths) do if path==db.font then face=path end end
    end
    if v.path then
        local size = math.floor(v.size*db.textScale+.5)
        if not v.obj:SetFont(face or v.path, size, v.flags) and face then
            v.obj:SetFont(v.path,size,v.flags)
        end
    end
end
local function text(parent,t,x,y,w,h,size,muted)
    local f=parent:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    f:SetPoint("TOPLEFT",x,-y);f:SetSize(w,h)
    f:SetJustifyH("LEFT");f:SetJustifyV("MIDDLE");f:SetText(t)
    if muted then f:SetTextColor(.64,.72,.78) end
    local path,_,flags=f:GetFont()
    local item={obj=f,path=path,size=size or 13,flags=flags}
    texts[#texts+1]=item
    applyFont(item)
    return f
end
local function tip(b,head,desc)
    if not desc then return end
    b:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(head,1,.84,.45)
        GameTooltip:AddLine(desc,.9,.94,1,true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave",function() GameTooltip:Hide() end)
end
local function paint(b,on)
    local r,g,a=accent()
    if on then
        b:SetBackdropColor(r*.17,g*.19,a*.2,.98)
        b:SetBackdropBorderColor(r,g,a,.85)
        b.label:SetTextColor(r,g,a)
    else
        if db.theme=="wow" then b:SetBackdropColor(.21,.117,.077,.92)
        else b:SetBackdropColor(.117,.155,.19,.98) end
        b:SetBackdropBorderColor(.39,.48,.54,.41)
        b.label:SetTextColor(.87,.91,.95)
    end
end
local function button(parent,t,x,y,w,h,fn,desc)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    b:SetPoint("TOPLEFT",x,-y);b:SetSize(w,h);b:SetBackdrop(bg)
    local l=text(b,t,2,0,w-4,h,12);l:SetJustifyH("CENTER");b.label=l
    b:SetHighlightTexture(white,"ADD");b:GetHighlightTexture():SetVertexColor(.12,.14,.15,.55)
    b:SetScript("OnClick",function() fn() end);tip(b,t,desc)
    paint(b,false)
    if parent.actions then parent.actions[#parent.actions+1]=b end
    return b
end
local function listen(p,f) p.listeners[#p.listeners+1]=f end
local function section(p,t,y)
    local f=text(p,t,20,y,W-40,23,13)
    listen(p,function() f:SetTextColor(accent()) end)
end
local function row(p,y,t,values,get,set,desc)
    local w=(W-200)/#values
    local label=text(p,t,20,y,154,28)
    local items={}
    for i,v in ipairs(values) do
        local key=v[1]
        items[i]=button(p,v[2],180+(i-1)*w,y,w-4,28,function() set(key) end,v[3] or desc)
    end
    listen(p,function()
        local cur=get()
        for i,v in ipairs(values) do paint(items[i],cur==v[1]) end
    end)
    return label
end
local function slider(p,y,t,lo,hi,step,get,set,desc,restore,suffix)
    local label=text(p,t,20,y,171,30,12)
    local sl=CreateFrame("Slider",nil,p,"BackdropTemplate")
    sl:SetPoint("TOPLEFT",194,-y-9);sl:SetSize(246,12)
    sl:SetOrientation("HORIZONTAL");sl:SetMinMaxValues(lo,hi);sl:SetValueStep(step)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    sl:SetBackdrop(bg);sl:SetBackdropColor(.05,.07,.09,1);sl:SetBackdropBorderColor(.27,.35,.41,.8)
    sl:SetThumbTexture(white);sl:GetThumbTexture():SetSize(9,19)
    local val=text(p,"",442,y,62,30,12);val:SetJustifyH("RIGHT")
    local quiet, pending, before
    local function quantize(n) return math.min(hi,math.max(lo,lo+math.floor((n-lo)/step+.5)*step)) end
    local function show(n)
        val:SetText((step<1 and ("%.1f"):format(n) or tostring(math.floor(n+.5)))..(suffix or ""))
    end
    sl:SetScript("OnValueChanged",function(_,v)
        v=quantize(v); show(v)
        if not quiet then pending=v end
    end)
    sl:SetScript("OnMouseUp",function(_,mouse)
        local v=pending;pending=nil
        if mouse=="RightButton" and restore then S.CancelForChange();restore()
        elseif mouse=="LeftButton" and v and v~=before then S.CancelForChange();set(v)
        else S.Refresh() end
    end)
    sl:SetScript("OnHide",function() pending=nil end)
    tip(sl,t,desc)
    listen(p,function()
        if pending then return end
        quiet=true
        local value,custom,available=get()
        before=quantize(value or lo)
        sl:SetValue(before);show(before);quiet=false
        sl:GetThumbTexture():SetVertexColor(accent())
        if custom then label:SetTextColor(1,.79,.32) else label:SetTextColor(.87,.91,.95) end
        if available==false then sl:Disable();val:SetText("不可用") else sl:Enable() end
    end)
end

local binary={{false,"关"},{true,"开"}}
local function policy(p,y,key,name,values,desc)
    row(p,y,name,values or binary,function() return db[key] end,function(v) S.Policy(key,v) end,desc)
end
local function fogPage(p)
    section(p,"清雾强度  ·  若闪烁，请立即输入 /sfog off",0)
    row(p,26,"运行模式",{{"off","关"},{"auto","智能"},{"low","低"},{"medium","中"},{"high","高"}},
        function() return db.mode end,S.Mode,"智能按帧率调节。原版低、中、高每 4、2、1 帧修改一次雾等级，高档可能明显掉帧。")
    row(p,58,"固定档仍可能有雾",{{"static0","固定 0"},{"static1","固定 1"}},
        function() return db.mode end,S.Mode,"只设一次，不再切换。固定 0 也不保证清雾。点击「关」恢复。")
    row(p,90,"手动试用",{
        {"steady","稳景","每 3 帧切换一次雾效等级，不自动降档。\n仍可能闪烁。过图后等待 5 秒再启动。"},
        {"pair","同帧实验","每 4 帧在同一帧内先写 1 再写 0，最终为 0。\n可能无法清雾或明显掉帧。\n过图后等待 5 秒再启动，重载界面后关闭。"},
    },function() return db.mode end,S.Mode)
    text(p,"这两档连续两秒低于 60 FPS 时停用并还原。",20,119,W-40,20,12,true)
    button(p,"临时高清 5 秒",20,141,154,28,function() S.Boost() end,"仅在清雾运行时生效，再按一次提前结束。")
    text(p,"每帧切换，可能闪烁或明显掉帧。",180,141,326,28,12,true)
    section(p,"智能档策略",173)
    policy(p,198,"preset","清晰度上限",{{"clear","清晰"},{"balanced","均衡"},{"eco","节能"}},"从左至右，写入上限分别为每秒 30、24、18 次，且最少间隔 4、6、8 帧。")
    slider(p,229,"目标帧率",30,360,1,function() return db.target end,function(v) S.Policy("target",v) end,
        "只调节清雾频率，不修改客户端限帧。",nil," fps")
    policy(p,261,"combat","战斗中",{{"keep","保持"},{"reduce","降档"},{"pause","暂停"}})
    policy(p,292,"party","小队副本暂停")
    policy(p,323,"raid","团队副本暂停")
    row(p,354,"当前地图暂停",binary,function()
        local id=S.MapID();return (id and db.zones[id]) or false end,S.Zone,"再次关闭即可移除当前地图的排除记录。仅智能模式生效。")
end
local function graphicsPage(p)
    section(p,"画质预设   ·   继承会交还预设，保留高级单项设置",0)
    local groups={
        {"shadow","阴影","off",0,3,5},{"view","视距",nil,1,5,9},{"detail","物体细节",nil,0,5,9},
        {"clutter","地面细节",nil,0,5,9},{"water","水面",nil,0,2,3},{"fx","屏幕特效",0,1,2,3},
        {"spell","法术密度",nil,0,1,2},{"light","光照",nil,0,1,2,3},{"weather","雨雪",0,1,2,3}
    }
    for i,v in ipairs(groups) do
        local k=v[1]
        local opts={{"own","继承"}}
        for j,name in ipairs({"关","低","中","高","极致"}) do
            if v[j+2]~=nil then opts[#opts+1]={v[j+2],name} end
        end
        row(p,30+35*(i-1),v[2],opts,function() return db.choices[k] or "own" end,
            function(value)
                S.CancelForChange()
                if value=="own" then S.SetChoice(k,nil) else S.SetChoice(k,value) end
            end,k=="fx" and "将一并影响泛光、烟雾、光源、镜头晃动等。请在高级页指定单项例外。" or nil)
    end
    row(p,345,"静音天气",binary,function() return db.mute end,function(v) S.CancelForChange();S.SetSounds(v) end,
        "只处理天气音效。正在播放的环境音可能要等下一轮才变化。")
end

local function nightPage(p)
    local function night(k,v) S.CancelForChange();S.SetNight(k,v) end
    section(p,"夜间亮度",0)
    row(p,29,"夜间模式",{{"off","关"},{"auto","自动"},{"on","开"}},function() return db.nightMode.mode end,
        function(v) night("mode",v) end)
    for i,item in ipairs({{"bright","亮度",100},{"contrast","对比度",100},{"from","夜间开始",23},{"to","夜间结束",23}}) do
        local k=item[1]
        slider(p,36+i*43,item[2],0,item[3],1,function() return db.nightMode[k] end,function(v) night(k,v) end,
            i<=2 and "未处于夜间模式时预览 3 秒。" or "按服务器游戏时间。起止时间相同表示全天开启。",nil,i>2 and " 时" or "")
    end
    text(p,"以游戏内时间为准。调亮度和对比度时，白天可预览 3 秒。",20,250,W-40,55,12,true)
    section(p,"过图兼容",312)
    policy(p,344,"compat","多次恢复光照",binary,"仅适用智能、低、中、高。若过图后画面持续发暗再开启。\n过图后 15 秒内会多次暂停并恢复清雾，测试前等待 20 秒。")
end

local function advancedPage(p)
    local groups={}
    local opts={}
    for index,g in ipairs(S.settings) do opts[index]={index,g.title} end
    local function choose(i)
        advanced=i
        S.Refresh()
    end
    row(p,2,"高级设置",opts,function() return advanced end,choose)
    text(p,"松开滑条后生效。金色为单独覆盖，右键滑条交还。",20,31,W-40,28,12,true)
    local function buildGroup(g)
        local child=CreateFrame("Frame",nil,p);child:SetAllPoints()
        child.listeners={}
        for i,item in ipairs(g) do
            local c,lo,hi,step,desc=unpack(item)
            slider(child,58+(i-1)*36,S.names[c] or c,lo,hi,step,function()
                local n=tonumber(C_CVar.GetCVar(c))
                return n or lo,db.custom[c]~=nil,n~=nil
            end,function(v) S.SetCustom(c,v) end,desc.."\n"..c.."  ·  右键交还",function() S.SetCustom(c,nil) end)
        end
        return child
    end
    listen(p,function()
        if not groups[advanced] then groups[advanced]=buildGroup(S.settings[advanced]) end
        for i,g in pairs(groups) do g:SetShown(i==advanced) end
        for _,f in ipairs(groups[advanced].listeners) do f() end
    end)
end

local applyLook, applyMinimap
local function optionsPage(p)
    local function pick(k,v) db[k]=v;applyLook();S.Refresh() end
    section(p,"外观",0)
    row(p,28,"配色",{{"dark","深色"},{"wow","经典金色"}},function() return db.theme end,function(v) pick("theme",v) end)
    local fonts={{"game","默认"},{"friz","Friz"},{"arial","Arial"},{"morph","书法"},{"skurri","粗体"}}
    if C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("EllesmereUI") then
        fonts[#fonts+1]={"express","EUI"}
    end
    row(p,64,"字体",fonts,function() return db.font or "game" end,function(v) pick("font",v) end,
        "部分西文字体可能没有中文字形。可用 /sfog style 还原外观。")
    for i,item in ipairs({{"scale","面板大小",60,150},{"opacity","背景不透明度",20,100},{"textScale","文字大小",80,130}}) do
        local k=item[1]
        slider(p,69+i*36,item[2],item[3],item[4],5,function() return db[k]*100 end,
            function(v) pick(k,v/100) end,nil,nil,"%")
    end
    row(p,215,"锁定位置",binary,function() return db.lockPanel end,function(v) db.lockPanel=v;S.Refresh() end)
    row(p,251,"小地图按钮",binary,function() return db.showMinimap end,function(v) db.showMinimap=v;applyMinimap();S.Refresh() end)
    button(p,"面板居中",20,301,155,29,function() wnd:ClearAllPoints();wnd:SetPoint("CENTER") end)
    button(p,"恢复外观",184,301,155,29,function() S.ResetStyle() end)
    button(p,"清空排除地图",348,301,158,29,function() S.Policy("zones",{}) end)
    text(p,"也可用 /sfog style 恢复外观和位置。",20,344,W-40,27,12,true)
end
local function testPage(p)
    section(p,"帧时间对照测试",0)
    text(p,"快测和完整测试含高档，可能闪烁或掉帧。\n若闪烁请立即输入 /sfog off，停测并关闭清雾。\n脱战后固定视角，保持游戏在前台。进战或过图会中断。",20,25,W-40,69,12)
    local function go(name)
        S.Test(name)
        if S.IsTesting() then wnd:Hide() end
    end
    button(p,"快测 65 秒",20,98,156,31,function() go("quick") end,"依次测试关、高、低、智能、关。")
    button(p,"当前档 35 秒",184,98,156,31,function() go("current") end)
    button(p,"完整 9 分 55 秒",348,98,158,31,function() go("full") end,"包含同值写入、固定雾等级和不同清雾间隔。")
    button(p,"停止测试",20,136,156,31,function() S.Test("stop") end)
    button(p,"聊天简表",184,136,156,31,function() S.Test("short") end)
    button(p,"详细结果",348,136,158,31,function() S.Test("report") end)
    section(p,"最近一次完成的测试",185)
    local summary=text(p,"",20,213,W-40,153,12)
    summary:SetJustifyV("TOP")
    local function lines(data)
        local a={"模式      FPS     P95 / P99 毫秒      慢帧      写入/秒"}
        for i,r in ipairs(data.rows) do
            if i>5 then a[#a+1]="更多记录请点「详细结果」。";break end
            a[#a+1]=("%s     %.1f      %.1f / %.1f         %d         %.1f%s"):format(
                S.labels[r.mode] or r.mode,r.fps,r.p95,r.p99,r.slow,r.rate,r.paused>0 and "  有暂停" or "")
        end
        return table.concat(a,"\n")
    end
    listen(p,function()
        local ok,str=pcall(lines,db.lastTest)
        summary:SetText(ok and str or "暂无记录。\n\n/sfog stop 停止测试，恢复原档。\n/sfog off 停止测试并关闭清雾。")
    end)
end

local specs={{"fog","清雾",fogPage},{"graphics","画面",graphicsPage},{"night","夜间",nightPage},
             {"advanced","高级",advancedPage},{"test","测试",testPage},{"options","外观",optionsPage}}
local function updateStatus()
    local state,_,writes=S.EngineStats()
    local now=GetTime()
    local freq=(now>lastTime and (writes-lastWrites)/(now-lastTime) or 0)
    lastTime,lastWrites=now,writes
    status:SetText(S.IsTesting() and S.TestStatus() or state)
    rate:SetText(("%.0f FPS   ·   %.1f 次/秒"):format(GetFramerate(),freq))
end
function S.RefreshUI()
    if not wnd or not wnd:IsShown() then return end
    for k,b in pairs(tabs) do paint(b,k==selected) end
    for k,p in pairs(pages) do p:SetShown(k==selected) end
    local page=pages[selected]
    if page then
        for _,b in ipairs(page.actions) do paint(b,false) end
        for _,fn in ipairs(page.listeners) do fn() end
    end
    for _,b in ipairs(wnd.actions) do paint(b,false) end
    local state=S.EngineStats()
    status:SetText(S.IsTesting() and S.TestStatus() or state)
end
local function selectPage(key)
    selected=key
    if not pages[key] then
        for _,spec in ipairs(specs) do
            if spec[1]==key then
                local page=CreateFrame("Frame",nil,wnd)
                page:SetPoint("TOPLEFT",0,-100);page:SetSize(W,383)
                page.listeners,page.actions={},{}
                pages[key]=page;spec[3](page)
            end
        end
    end
    S.RefreshUI()
end
applyLook=function()
    if not wnd then return end
    local scale=math.min(db.scale,UIParent:GetHeight()/(H+12),UIParent:GetWidth()/(W+12))
    wnd:SetScale(scale)
    if db.theme=="wow" then wnd:SetBackdropColor(.09,.064,.043,db.opacity)
    else wnd:SetBackdropColor(.048,.071,.095,db.opacity) end
    local r,g,b=accent()
    wnd:SetBackdropBorderColor(r,g,b,.75)
    title:SetTextColor(r,g,b);status:SetTextColor(r,g,b)
    for _,v in ipairs(texts) do applyFont(v) end
end
function S.ResetStyle()
    db.theme,db.opacity,db.font,db.scale,db.textScale="dark",1,"game",1,1
    db.lockPanel,db.showMinimap=false,true
    if wnd then wnd:ClearAllPoints();wnd:SetPoint("CENTER") end
    applyMinimap();applyLook();S.Refresh()
end

StaticPopupDialogs["STONEFOG_RESET_ALL"]={
    text="停止清雾并交还 StoneFog 管理的画质、夜间和天气设置？同时重置智能策略。",
    button1=YES,button2=NO,OnAccept=function() S.Reset() end,timeout=0,whileDead=true,hideOnEscape=true,
    preferredIndex=3,
}
function S.ConfirmReset() StaticPopup_Show("STONEFOG_RESET_ALL") end
local function build()
    wnd=CreateFrame("Frame","StoneFogWindow",UIParent,"BackdropTemplate")
    wnd:Hide();wnd:SetSize(W,H);wnd:SetPoint("CENTER");wnd:SetFrameStrata("DIALOG")
    wnd:SetBackdrop(bg);wnd:SetClampedToScreen(true);wnd:SetMovable(true);wnd:EnableMouse(true)
    wnd:RegisterForDrag("LeftButton")
    wnd:SetScript("OnDragStart",function(self) if not db.lockPanel then self:StartMoving() end end)
    wnd:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
    tinsert(UISpecialFrames,"StoneFogWindow")
    title=text(wnd,"StoneFog",20,11,126,31,19)
    status=text(wnd,"",154,8,310,38,12)
    local close=CreateFrame("Button",nil,wnd,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",-8,-9)
    close:SetScript("OnClick",function() wnd:Hide() end)
    for i,spec in ipairs(specs) do
        local key=spec[1]
        tabs[key]=button(wnd,spec[2],20+(i-1)*82,55,77,30,function() selectPage(key) end)
    end
    wnd.actions={}
    rate=text(wnd,"",20,490,230,30,12,true)
    button(wnd,"仅停止清雾",258,489,122,30,function() S.Mode("off") end,"/sfog off 停止测试和清雾，保留画质与夜间设置。")
    button(wnd,"全部还原",387,489,119,30,function() S.ConfirmReset() end)
    wnd:SetScript("OnShow",function()
        lastTime=GetTime();lastWrites=select(3,S.EngineStats())
        rate:SetText(("%.0f FPS"):format(GetFramerate()))
        S.RefreshUI()
        wnd:SetScript("OnUpdate",function()
            if GetTime()-lastTime>=.5 then updateStatus() end
        end)
    end)
    wnd:SetScript("OnHide",function() wnd:SetScript("OnUpdate",nil) end)
    applyLook()
end
function S.OpenUI(key)
    if not wnd then build() end
    selectPage(key or selected)
    wnd:Show()
end
function S.ToggleUI()
    if wnd and wnd:IsShown() then wnd:Hide() else S.OpenUI() end
end

local function miniClick(_,btn)
    if btn=="RightButton" then StoneFog_Run("toggle") else S.ToggleUI() end
end
local function miniTip(tt)
    tt:AddLine("StoneFog  ·  "..(S.EngineStats()),.36,.9,.8)
    tt:AddLine("左键打开面板，右键切换清雾。",1,1,1)
    tt:AddLine("若闪烁，请立即输入 /sfog off。",1,.84,.45)
end
applyMinimap=function()
    db.minimap.hide=not db.showMinimap
    if libIcon then
        if db.showMinimap then libIcon:Show(addon) else libIcon:Hide(addon) end
    elseif mini then mini:SetShown(db.showMinimap) end
end
local function minimap()
    local ldb=LibStub and LibStub("LibDataBroker-1.1",true)
    local lib=LibStub and LibStub("LibDBIcon-1.0",true)
    if ldb and lib then
        local launcher=ldb:NewDataObject(addon,{type="launcher",text=addon,icon=icon,OnClick=miniClick,OnTooltipShow=miniTip})
        if launcher then
            libIcon=lib;db.minimap.hide=not db.showMinimap
            lib:Register(addon,launcher,db.minimap)
            return
        end
    end
    mini=CreateFrame("Button","StoneFogMinimapButton",Minimap)
    mini:SetSize(32,32);mini:SetFrameStrata("MEDIUM");mini:SetFrameLevel(Minimap:GetFrameLevel()+8)
    mini:RegisterForClicks("AnyUp");mini:RegisterForDrag("LeftButton")
    local art=mini:CreateTexture(nil,"ARTWORK");art:SetSize(21,21);art:SetTexture(icon);art:SetPoint("CENTER")
    art:SetTexCoord(.08,.92,.08,.92)
    local ring=mini:CreateTexture(nil,"OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder");ring:SetSize(54,54);ring:SetPoint("TOPLEFT")
    local function position()
        local a,r=math.rad(db.minimapAngle),Minimap:GetWidth()/2+6
        mini:ClearAllPoints();mini:SetPoint("CENTER",Minimap,"CENTER",math.cos(a)*r,math.sin(a)*r)
    end
    mini:SetScript("OnClick",miniClick)
    mini:SetScript("OnDragStart",function(self)
        self:SetScript("OnUpdate",function()
            local x,y=GetCursorPosition()
            local cx,cy=Minimap:GetCenter()
            local sc=Minimap:GetEffectiveScale()
            db.minimapAngle=math.deg(math.atan2(y/sc-cy,x/sc-cx))%360
            position()
        end)
    end)
    local function stop(self) self:SetScript("OnUpdate",nil) end
    mini:SetScript("OnDragStop",stop);mini:SetScript("OnHide",stop)
    mini:SetScript("OnEnter",function(self) GameTooltip:SetOwner(self,"ANCHOR_LEFT");miniTip(GameTooltip);GameTooltip:Show() end)
    mini:SetScript("OnLeave",function() GameTooltip:Hide() end)
    position();applyMinimap()
end
function S.InitUI()
    db=S.db
    minimap()
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local parent=CreateFrame("Frame")
        parent.name="StoneFog"
        local t=parent:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
        t:SetPoint("TOPLEFT",18,-20);t:SetText("StoneFog  ·  清雾与画质")
        local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
        b:SetPoint("TOPLEFT",18,-67);b:SetSize(210,28);b:SetText("打开独立面板  /sfog")
        b:SetScript("OnClick",function()
            if not InCombatLockdown() and SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
            S.OpenUI("fog")
        end)
        Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(parent,parent.name))
    end
end
