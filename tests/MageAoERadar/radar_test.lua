-- Lua 5.1 / 5.4. Run inside MageAoERadar or supply the addon directory as the first argument.
unpack = unpack or table.unpack
local log = print
local base = (arg and arg[1]) and (arg[1] .. "/") or ""
local function noop() end

local function run(class)
  local frames, shown, chat, timers, now = {}, {}, {}, {}, 10
  local methods = {}
  local function object()
    return setmetatable({ scripts={}, events={}, attrs={} },{__index=function(_,k)
      if methods[k] then return methods[k] end
      if k:match("^[A-Z]") then return noop end
    end})
  end
  function methods:GetFrameLevel() return 1 end
  function methods:RegisterEvent(e) self.events[e]=true end
  methods.RegisterUnitEvent=methods.RegisterEvent
  function methods:SetScript(k,fn) self.scripts[k]=fn end
  function methods:GetScript(k) return self.scripts[k] end
  function methods:SetText(str) self.str=str; shown[str]=true end
  function methods:SetAttribute(k,v) self.attrs[k]=v end
  function methods:IsShown() return self.visible end
  function methods:Show() self.visible=true; if self.scripts.OnShow then self.scripts.OnShow(self) end end
  function methods:Hide() self.visible=false; if self.scripts.OnHide then self.scripts.OnHide(self) end end
  for _,k in ipairs({"CreateTexture","CreateFontString","CreateAnimationGroup","CreateAnimation"}) do methods[k]=object end
  function CreateFrame(kind,name,parent,template)
    local f=object()
    if name then _G[name]=f end
    frames[#frames+1]=f
    return f
  end
  local function emit(e,...)
    for _,f in ipairs(frames) do
      if f.events[e] and f.scripts.OnEvent then f.scripts.OnEvent(f,e,...) end
    end
  end
  UIParent=object(); SlashCmdList={}; Enum={BagIndex={Backpack=0,ReagentBag=4}}
  C_Timer={After=function(delay,fn) timers[#timers+1]=fn end}
  GetTime=function() return now end
  PlaySound=noop; GetInventoryItemID=noop
  UnitClass=function() return "职业",class end
  UnitRace=function() return "人类","Human" end
  InCombatLockdown=noop; UnitAffectingCombat=noop
  C_Spell={GetSpellInfo=noop,GetSpellName=function(id) if id==1296017 then return "理解" end end,GetSpellTexture=noop}
  C_SpellBook={IsSpellKnown=function() return class=="MAGE" end}
  C_Container={GetContainerNumSlots=function(b) return b==0 and 1 or 0 end, GetContainerItemInfo=function(b,s) return {itemID=211780,stackCount=2} end}
  C_Item={}
  print=function(s) chat[#chat+1]=s end
  strtrim=function(s) return s end
  strsplit=function(_,s) return s:match("^(%S*)%s*(.*)$") end
  format=string.format
  MageAoERadarDB={locked=true,scale=1.4,plateAnchor="below",defaultsV=3}
  local ns={}
  local loaded=0
  for line in io.lines(base.."MageAoERadar.toc") do
    local f=line:match("^([%w_]+%.lua)%s*$")
    if f then assert(loadfile(base..f))("MageAoERadar",ns); loaded=loaded+1 end
  end
  assert(loaded==5)
  emit("ADDON_LOADED","MageAoERadar")
  emit("PLAYER_LOGIN")
  assert(ns.DB==MageAoERadarDB and ns.DB.locked and ns.DB.scale==1.4 and ns.DB.plateAnchor=="below")
  assert(shown["近战标记（M）"] and shown["动态预览"] and shown["卷轴解读"])
  assert((shown["魔爆术图标"] or false)==(class=="MAGE"))
  assert(SLASH_MAGEAOERADAR1=="/radar" and SLASH_MAGEAOERADAR4=="/fr")
  local cmd=SlashCmdList.MAGEAOERADAR
  cmd(""); assert(ns.optionsWindow:IsShown() and ns.TestOn())
  for _,f in ipairs(frames) do
    if f.scripts.OnShow and f~=ns.optionsWindow then f.scripts.OnShow(f) end
  end
  cmd("config"); assert(not ns.optionsWindow:IsShown() and not ns.TestOn())
  cmd("test"); assert(ns.TestOn()); cmd("test"); assert(not ns.TestOn())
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
  print=log
  log("PASS",class,"TOC, settings, slash, distance, alerts, scrolls (32 x ID/en/zh), UTF-8, bindings, example, summary")
end
run("MAGE")
run("WARRIOR")
