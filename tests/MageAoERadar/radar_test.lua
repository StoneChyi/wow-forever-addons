-- Lua 5.1 / 5.4. Run inside MageAoERadar or supply the addon directory as the first argument.
unpack = unpack or table.unpack
local log = print
local base = (arg and arg[1]) and (arg[1] .. "/") or ""
local function noop() end

local function run(class, saved, phase)
  local frames, shown, chat, timers, now = {}, {}, {}, {}, 10
  local methods = {}
  local function object(parent,kind)
    local w={scripts={}, events={}, attrs={}, children={}, visible=true, parent=parent, kind=kind}
    if parent then parent.children[#parent.children+1]=w end
    return setmetatable(w,{__index=function(_,k)
      if methods[k] then return methods[k] end
      if k:match("^[A-Z]") then return noop end
    end})
  end
  function methods:GetFrameLevel() return 1 end
  function methods:GetChecked() return self.checked end
  function methods:SetChecked(v) self.checked=v end
  function methods:SetEnabled(on) self.enabled=on end
  function methods:SetValue(value)
    if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self,value) end
  end
  function methods:SetSize(w,h) self.w,self.h=w,h end
  function methods:GetWidth() return self.w or 120 end
  function methods:GetHeight() return self.h or 120 end
  function methods:SetScale(v) self.scale=v end
  function methods:GetScale() return self.scale or 1 end
  function methods:SetAlpha(v) self.alpha=v end
  function methods:GetAlpha() return self.alpha or 1 end
  function methods:RegisterEvent(e) self.events[e]=true end
  methods.RegisterUnitEvent=methods.RegisterEvent
  function methods:SetScript(k,fn) self.scripts[k]=fn end
  function methods:GetScript(k) return self.scripts[k] end
  function methods:SetText(str) self.str=str; shown[str]=true end
  function methods:SetAttribute(k,v) self.attrs[k]=v end
  function methods:IsShown() return self.visible end
  function methods:IsVisible() return self.visible and (not self.parent or self.parent:IsVisible()) end
  local function propagate(self,ev)
    if self.scripts[ev] then self.scripts[ev](self) end
    for _,child in ipairs(self.children) do if child.visible then propagate(child,ev) end end
  end
  function methods:SetShown(b)
    local old=self:IsVisible()
    self.visible=not not b
    if old~=self:IsVisible() then propagate(self,self.visible and "OnShow" or "OnHide") end
  end
  function methods:Show() self:SetShown(true) end
  function methods:Hide() self:SetShown(false) end
  for _,k in ipairs({"CreateTexture","CreateFontString","CreateAnimationGroup","CreateAnimation"}) do
    methods[k]=function(self) return object(self,k) end
  end
  function CreateFrame(kind,name,parent,template)
    local f=object(parent,kind)
    f.template=template
    if kind=="CheckButton" then f.Text=f:CreateFontString() end
    if name then _G[name]=f end
    frames[#frames+1]=f
    return f
  end
  local function emit(e,...)
    for _,f in ipairs(frames) do
      if f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f,e,...) end
    end
  end
  local function ticks(n)
    for _=1,n or 5 do
      now=now+0.2
      for _,f in ipairs(frames) do
        if f.scripts.OnUpdate and f:IsVisible() then f.scripts.OnUpdate(f,0.2) end
      end
    end
  end
  UIParent=object(); SlashCmdList={}; Enum={BagIndex={Backpack=0,ReagentBag=4}}
  UIParent:SetSize(1280,720)
  Minimap=object(UIParent)
  C_Timer={After=function(delay,fn) timers[#timers+1]=fn end}
  GetTime=function() return now end
  local sounds,combat,distance,measurements,dead=0,false,9,0,false
  PlaySound=function() sounds=sounds+1 end
  GetInventoryItemID=noop
  wipe=function(t) for k in pairs(t) do t[k]=nil end; return t end
  local plate=object(UIParent)
  C_NamePlate={GetNamePlateForUnit=function() return plate end}
  UnitPosition=function(u)
    measurements=measurements+1
    return u=="player" and 0 or distance,0
  end
  UnitExists=function() return true end
  UnitCanAttack=UnitExists
  UnitLevel=function() return 32 end
  UnitIsPlayer=function(u) return u=="player" end
  UnitIsDead=function() return dead end
  UnitReaction=function() return 3 end
  UnitThreatSituation=function() return 1 end
  UnitClass=function() return "职业",class end
  UnitRace=function() return "人类","Human" end
  InCombatLockdown=function() return combat end
  UnitAffectingCombat=InCombatLockdown
  C_Spell={GetSpellInfo=noop,GetSpellName=function(id) if id==1296017 then return "理解" end end,GetSpellTexture=noop}
  C_SpellBook={IsSpellKnown=function() return class=="MAGE" end}
  C_Container={GetContainerNumSlots=function(b) return b==0 and 1 or 0 end, GetContainerItemInfo=function(b,s) return {itemID=211780,stackCount=2} end}
  C_Item={}
  print=function(s) chat[#chat+1]=s end
  strtrim=function(s) return s end
  strsplit=function(_,s) return s:match("^(%S*)%s*(.*)$") end
  format=string.format
  MageAoERadarDB=saved or {locked=true,scale=1.4,plateAnchor="below",defaultsV=3}
  local ns={}
  local loaded=0
  for line in io.lines(base.."MageAoERadar.toc") do
    local f=line:match("^([%w_]+%.lua)%s*$")
    if f then assert(loadfile(base..f))("MageAoERadar",ns); loaded=loaded+1 end
  end
  assert(loaded==5)
  emit("ADDON_LOADED","MageAoERadar")
  emit("PLAYER_LOGIN")
  local function panelText(label)
    for _,r in ipairs(MageAoERadarPanel.children) do
      if r.kind=="CreateFontString" and r.str==label then return r end
    end
    error("missing panel label: "..tostring(label))
  end
  local cmd=SlashCmdList.MAGEAOERADAR
  local panel=MageAoERadarPanel
  local function change(key,on)
    ns.SetDisplay(key,on)
    assert(ns.DB[key]==on,key)
  end
  assert(ns.DB==MageAoERadarDB)
  if phase then
    -- A fresh set of frames was created from the saved choices, just like /reload.
    emit("NAME_PLATE_UNIT_ADDED","nameplate1")
    emit("SPELL_UPDATE_COOLDOWN")
    emit("BAG_UPDATE_DELAYED")
    ticks()
    assert(ns.DB.trackDots==false and ns.DB.scrollChat==false)
    assert(not ns.DB.showPlates and not ns.DB.comprehend)
    assert(not MageAoERadarComprehendButton:IsShown())
    assert(not (ns.active.nameplate1 and ns.active.nameplate1.frame:IsVisible()))
    assert(panel:IsShown()==(phase=="on") and #ns.liveDots==0)
    cmd("on plates"); cmd("on scroll"); ticks()
    assert(ns.active.nameplate1.frame:IsShown() and ns.DB.scrollChat==false)
    assert(MageAoERadarComprehendButton:IsShown()==(class=="MAGE"))
    print=log
    return
  end
  assert(ns.DB.locked and ns.DB.scale==1.4 and ns.DB.plateAnchor=="below")
  assert(shown["近战标记（M）"] and shown["动态预览"] and shown["卷轴解读"])
  assert((shown["魔爆术图标"] or false)==(class=="MAGE"))
  assert(SLASH_MAGEAOERADAR1=="/radar" and SLASH_MAGEAOERADAR4=="/fr")
  assert(not panel:IsShown() and not ns.DB.showPanel)
  cmd(""); assert(ns.optionsWindow:IsShown() and not ns.TestOn())
  ticks()
  -- Click each visible checkbox on the first page both ways. Hidden duplicate
  -- controls on the details page must not be used to satisfy these checks.
  local function control(label)
    for _,f in ipairs(frames) do
      if f:IsVisible() and ((f.kind=="CheckButton" and f.Text.str==label)
         or (f.kind=="Button" and f.str==label)) then return f end
    end
    error("missing visible control: "..label)
  end
  local function click(label)
    local f=control(label)
    assert(f.enabled~=false and f.scripts.OnClick,label)
    if f.kind=="CheckButton" then f:SetChecked(not f:GetChecked()) end
    f.scripts.OnClick(f)
    ticks()
  end
  assert(ns.optionsWindow:GetScale()<=720/780)
  assert(not control("脉冲动画"):GetChecked() and not control("显示中央雷达面板"):GetChecked())
  local countSwitch=0
  for _,f in ipairs(frames) do
    if f:IsVisible() and f.kind=="CheckButton" then
      local label,original=f.Text.str,f:GetChecked()
      click(label); assert(f:GetChecked()~=original,label)
      click(label); assert(f:GetChecked()==original,label)
      countSwitch=countSwitch+1
    end
  end
  assert(countSwitch==(class=="MAGE" and 28 or 20),countSwitch)
  click("小地图按钮"); assert(not MageAoERadarMinimapButton:IsVisible())
  click("小地图按钮"); assert(MageAoERadarMinimapButton:IsVisible())
  click("详细设置"); assert(not ns.TestOn() and not panel:IsShown())
  click("显示开关"); click("距离条上的敌人圆点")
  click("显示中央雷达面板"); assert(panel:IsShown() and not ns.TestOn())
  click("详细设置"); assert(ns.TestOn() and #ns.liveDots==0)
  click("显示开关"); assert(not ns.TestOn() and panel:IsShown())
  click("距离条上的敌人圆点"); click("详细设置")
  assert(ns.TestOn() and #ns.liveDots==5)
  cmd("panel off"); ticks()
  assert(not panel:IsShown() and not ns.TestOn())
  click("显示开关"); assert(not control("显示中央雷达面板"):GetChecked())
  click("显示姓名板标签"); assert(ns.DB.showPlates==false)
  cmd("plates on"); assert(control("显示姓名板标签"):GetChecked())
  click("启用卷轴解读"); assert(not MageAoERadarComprehendButton:IsShown())
  click("启用卷轴解读"); assert(MageAoERadarComprehendButton:IsShown()==(class=="MAGE"))
  cmd("config"); assert(not ns.optionsWindow:IsShown() and not ns.TestOn())
  cmd("test"); assert(not ns.TestOn() and not panel:IsShown())
  cmd("panel on"); assert(panel:IsShown())
  cmd("test"); assert(ns.TestOn()); ticks(); assert(#ns.liveDots==5)
  cmd("off panel"); ticks()
  assert(not panel:IsShown() and not ns.TestOn() and #ns.liveDots==0)
  cmd("on panel"); cmd("test"); assert(ns.TestOn()); cmd("test"); assert(not ns.TestOn())
  cmd("plate center"); assert(ns.DB.plateAnchor=="centre" and chat[#chat]:find("居中"))
  cmd("plate below"); assert(ns.DB.plateAnchor=="below" and chat[#chat]:find("下方"))
  cmd("plate -16"); assert(ns.PlateY()==-16)
  cmd("unlock"); assert(not ns.DB.locked); cmd("lock"); assert(ns.DB.locked)
  cmd("sound"); assert(ns.DB.sound and chat[#chat]:find("开启"))
  cmd("perf"); now=now+10; timers[#timers](); assert(chat[#chat]:find("平均耗时"))
  assert(ns.RadarPlan({4,10})=="danger" and ns.RadarPlan({6,10})=="perfect" and ns.RadarPlan({6,11})=="gather")
  local t=ns.MakeTag(object())
  ns.PreviewTag(t,10,9,now,4,true)
  assert(t.text.str=="10码" and t.mark.txt.str=="C")
  ns.PreviewTag(t,50,45,now,4,false)
  assert(t.text.str=="45+码")
  -- A real poll uses a hostile plate at 9 yards. Its tag, the panel, audio and
  -- cooldowns must stay independent even through combat and nameplate recycling.
  emit("NAME_PLATE_UNIT_ADDED","nameplate1"); ticks()
  local mob=ns.active.nameplate1
  assert(mob.frame:IsVisible() and mob.text.str=="9码" and #ns.liveDots==1)
  change("plateDistance",false); ticks()
  assert(not mob.text:IsVisible() and mob.frame:IsVisible() and mob.mark.txt:IsVisible())
  -- An isolated warning border must not leave a black box when no warning applies.
  change("markCaster",false); change("markMelee",false)
  change("showAE",false); change("showFire",false); change("showWand",false)
  ticks()
  assert(mob.frame:IsVisible() and mob.back:GetAlpha()==0 and mob.ring[1]:IsVisible())
  change("showPull",false); ticks(); assert(not mob.frame:IsVisible())
  change("plateDistance",true); ticks(); assert(mob.frame:IsVisible() and mob.text:IsVisible())
  dead=true; ticks()
  assert(not mob.frame:IsVisible() and #ns.liveDots==0)
  dead=false; ticks()
  assert(mob.frame:IsVisible() and #ns.liveDots==1)
  cmd("plates off"); ticks()
  assert(not mob.frame:IsVisible() and #ns.liveDots==1 and panel:IsShown())
  emit("NAME_PLATE_UNIT_REMOVED","nameplate1"); ticks()
  assert(#ns.liveDots==0)
  emit("NAME_PLATE_UNIT_ADDED","nameplate1"); ticks()
  assert(not mob.frame:IsVisible() and #ns.liveDots==1)
  cmd("on plates"); ticks()
  assert(mob.frame:IsVisible() and not mob.mark.txt:IsVisible())
  assert(ns.DB.showPull==false and ns.DB.showWand==false)
  local nearest=panelText("9码")
  local mark=panelText(10)
  assert(nearest:IsVisible() and mark:IsVisible())
  change("showNearest",false); ticks(); assert(not nearest:IsVisible() and #ns.liveDots==1)
  change("showNearest",true); change("trackNumbers",false); ticks()
  assert(not mark:IsVisible() and nearest:IsVisible())
  change("trackNumbers",true); ticks(); assert(mark:IsVisible())
  change("trackDots",false); ticks()
  assert(#ns.liveDots==0 and mob.frame:IsVisible())
  change("trackDots",true); ticks(); assert(#ns.liveDots==1)
  change("showTrack",false); ticks()
  assert(#ns.liveDots==0 and panel:IsShown())
  change("showTrack",true); ticks(); assert(#ns.liveDots==1)
  if class=="MAGE" then
    assert(#ns.cdIcons==2 and ns.aeFill:IsVisible())
    change("showNova",false); emit("SPELL_UPDATE_COOLDOWN")
    assert(not ns.cdIcons[1].frame:IsVisible() and ns.cdIcons[2].frame:IsVisible())
    change("showCone",false)
    assert(not ns.cdIcons[2].frame:IsVisible() and panel:IsShown())
    local label=panelText("魔爆可命中")
    assert(label:IsVisible())
    change("showCount",false); ticks(); assert(not label:IsVisible() and ns.aeFill:IsVisible())
    change("showMeter",false); ticks(); assert(not ns.aeFill:IsVisible())
  else assert(#ns.cdIcons==0) end
  -- With every submodule off even the background must disappear.
  change("showTrack",false); change("showNearest",false); ticks()
  assert(not panel:IsShown() and mob.frame:IsVisible())
  change("showNearest",true); ticks(); assert(panel:IsShown())
  change("showTrack",true)
  if class=="MAGE" then
    change("showMeter",true); change("showCount",true)
    change("showCone",true); change("showNova",true); ticks()
    assert(ns.aeFill:IsVisible() and ns.cdIcons[1].frame:IsVisible())
  end
  cmd("panel off"); cmd("panel off"); ticks()
  assert(not panel:IsShown() and mob.frame:IsVisible() and #ns.liveDots==0)
  local prior=sounds
  combat=true; distance=3; ticks()
  assert(sounds>prior and not panel:IsShown() and mob.frame:IsVisible())
  combat=false; distance=9; emit("PLAYER_REGEN_ENABLED"); ticks()
  assert(not panel:IsShown() and #ns.liveDots==0)
  cmd("sound"); cmd("plates off")
  local quietAt=measurements
  ticks(); assert(measurements==quietAt and not mob.frame:IsVisible())
  cmd("plates on"); ticks(); assert(measurements>quietAt and mob.frame:IsVisible())
  emit("NAME_PLATE_UNIT_REMOVED","nameplate1"); ticks()
  assert(not mob.frame:IsVisible())
  local btn=MageAoERadarComprehendButton
  assert(_G["BINDING_NAME_CLICK MageAoERadarComprehendButton:LeftButton"]=="解读下一张卷轴")
  if class=="MAGE" then
    assert(btn.visible and btn.attrs.spell=="理解" and btn.attrs["target-bag"]==0 and btn.attrs["target-slot"]==1)
  else assert(not btn.visible) end
  local count=0
  for id,tier in pairs(ns.RESULT_TIERS) do
    count=count+1
    for _,r in ipairs({{itemID=id},{name=tier[3]},{name=tier[4]}}) do
      ns.RateResult(r)
      assert(r.tier==tier[1] and r.note==tier[2],id)
      assert(not r.note:match("^[a-zA-Z]") or r.note:find("PvP"))
    end
  end
  assert(count==32,count)
  for name,tier in pairs({["智力卷轴 III"]="useful",["耐力卷轴"]="useful",["敏捷卷轴 IV"]="meh",["力量卷轴"]="meh",["冰霜注入（59 分钟）"]="top",["灾厄冰霜注入 (58分钟)"]="useful",["Imbue Greater Frost (59 min)"]="top"}) do
    local r={name=name}; ns.RateResult(r); assert(r.tier==tier,name)
  end
  local function tip(t) return {lines={{leftText="空行"},{leftText=t}}} end
  C_TooltipInfo={GetItemByID=function() return tip("|cff00ff00使用："..("法"):rep(40).."|r") end,GetInventoryItem=function() return tip("强效冰霜注入（59 分钟）") end}
  assert(ns.GivesText({effect=ns.ItemEffect(0)})==("法"):rep(21).."…")
  assert(ns.NameKey(ns.ImbueEffect())=="强效冰霜")
  assert(ns.GivesText({effect="装备: 法伤提高"} )=="法伤提高")
  assert(ns.GivesText({effect="Use: Frost"})=="Frost")
  ns.ComprehendExample()
  assert(ns.ComprehendNotice.sub.str:find("极品") and ns.ComprehendNotice.sub.str:find("猫魔宠卷轴"))
  timers[#timers](); assert(ns.ComprehendNotice.sub.str:find("一般"))
  assert(ns.ComprehendSession.total==0)
  ns.DB.comprehendTable=true
  ns.ComprehendAnnounce({itemID=217496,name="锋刃卷轴"})
  assert(chat[#chat]:find("大奖") and chat[#chat]:find("纳帕斯之剑"))
  assert(ns.ComprehendSession.total==1 and shown["共 1 张"])
  -- Independent scroll switches. Enter with one logged result and summary shown.
  local d,notice,summary=ns.DB,ns.ComprehendNotice.frame,MageAoERadarComprehendTable
  local function read() ns.ComprehendAnnounce({itemID=217496,name="锋刃卷轴"}) end
  local nchat=#chat
  assert(notice.visible and summary.visible)
  change("scrollNotice",false)
  assert(not notice.visible and summary.visible)
  local nt=#timers
  ns.ComprehendExample(); assert(#timers==nt)
  read(); assert(#chat==nchat+1 and not notice.visible and summary.visible)
  change("scrollChat",false)
  change("scrollNotice",true)
  read(); assert(#chat==nchat+1 and notice.visible and summary.visible)
  change("comprehendTable",false)
  read(); assert(not summary.visible and notice.visible)
  change("comprehendTable",true); assert(summary.visible)
  change("scrollButton",false)
  emit("BAG_UPDATE_DELAYED"); emit("SPELLS_CHANGED")
  assert(not btn.visible and not btn.attrs.type and summary.visible)
  change("scrollButton",true)
  assert(not not btn.visible==(class=="MAGE"))
  ns.ComprehendExample()
  local later=timers[#timers]
  change("scrollNotice",false); change("scrollNotice",true)
  later(); assert(not notice.visible)
  ns.ComprehendExample(); later=timers[#timers]
  read(); later(); assert(ns.ComprehendNotice.sub.str:find("锋刃卷轴"))
  combat=true
  local oldAttr,oldHide,oldShow=btn.SetAttribute,btn.Hide,btn.Show
  local function denied() error("protected button changed in combat") end
  btn.SetAttribute,btn.Hide,btn.Show=denied,denied,denied
  local total=ns.ComprehendSession.total
  emit("UNIT_SPELLCAST_SENT","player","","guid",1296017)
  emit("UNIT_SPELLCAST_SUCCEEDED","player","guid",1296017)
  change("comprehend",false)
  assert(not summary.visible and not notice.visible)
  emit("BAG_UPDATE_DELAYED"); emit("SPELLS_CHANGED")
  ns.ComprehendCheck(true); read(); assert(ns.ComprehendSession.total==total)
  btn.SetAttribute,btn.Hide,btn.Show=oldAttr,oldHide,oldShow
  combat=false; emit("PLAYER_REGEN_ENABLED")
  assert(not btn.visible and not btn.attrs.type)
  change("comprehend",true)
  ns.ComprehendCheck(true)
  assert(summary.visible and not notice.visible and ns.ComprehendSession.total==total)
  assert(not not btn.visible==(class=="MAGE"))
  change("scrollChat",true); read(); assert(#chat==nchat+2)

  local found=false
  for _,f in ipairs(frames) do
    if f.parent==summary and f.template=="UIPanelCloseButton" then
      f.scripts.OnClick(f); found=true
    end
  end
  assert(found and d.comprehendTable==false and not summary.visible)
  read(); assert(not summary.visible)
  cmd("scroll off"); assert(not btn.visible and not notice.visible and not summary.visible)
  cmd("scroll on"); assert(btn:IsShown()==(class=="MAGE"))
  change("trackDots",false); change("scrollChat",false)
  cmd("off scroll"); cmd("off plates")
  assert(not d.showPanel and not d.showPlates and not d.comprehend)
  local disabled={}
  for k,v in pairs(d) do disabled[k]=v end
  cmd("panel on")
  assert(d.showPanel and not ns.DB.trackDots)
  print=log
  run(class,disabled,"off")
  run(class,d,"on")
  log("PASS",class,countSwitch.." switches, panel, plates, OnUpdate, reload, combat, independent scroll outputs")
  log("PASS",class,"TOC, settings, slash, distance, alerts, scrolls (32 x ID/en/zh), UTF-8, bindings, example, summary")
end
run("MAGE")
run("WARRIOR")
