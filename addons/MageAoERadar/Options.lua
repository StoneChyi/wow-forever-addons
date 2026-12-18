-- Mage AoE Radar: the settings window (with a live preview), its stub in Esc > Options > AddOns, the minimap button
-- and the addon-menu entry. Same building blocks as other Forever addons on this client: BasicFrameTemplateWithInset
-- (CheapUpgrades), canvas settings category, UICheckButtonTemplate, OptionsSliderTemplate (ForeverCombatText).
local _, FR = ...
local NAME = "法师 AOE 雷达（MageAoERadar）"
local ICON = "Interface\\AddOns\\MageAoERadar\\icon"

local function open()
  if not FR.ready then return end
  if FR.optionsWindow:IsShown() then FR.optionsWindow:Hide() else FR.optionsWindow:Show(); FR.optionsWindow:Raise() end
end
FR.OpenOptions = open

local function toggleTest()
  if not FR.ready then return end
  if not FR.PanelVisible() then FR.say("中央雷达面板已关闭，请先在 /radar 中开启面板和需要的子项。"); return end
  FR.say(FR.ToggleTest() and "测试已开启，5 个模拟敌人正向你靠近。" or "测试已关闭。")
end

local function tooltip(owner)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  GameTooltip:AddLine(NAME)
  GameTooltip:AddLine("|cffffd100左键|r 打开设置", 1, 1, 1)
  GameTooltip:AddLine("|cffffd100右键|r 切换测试模式（模拟敌人）", 1, 1, 1)
  if owner.isMinimap then GameTooltip:AddLine("|cffffd100拖动|r 调整按钮位置", 1, 1, 1) end
  GameTooltip:Show()
end
local function onClick(button) if button == "RightButton" then toggleTest() else open() end end

-- the addon menu by the minimap (the toc's AddonCompartmentFunc lines point here); defined for every class
function MageAoERadar_OnAddonCompartmentClick(_, button) onClick(button) end
function MageAoERadar_OnAddonCompartmentEnter(_, frame) tooltip(frame) end
function MageAoERadar_OnAddonCompartmentLeave() GameTooltip:Hide() end

if not FR.ready then return end

local function region(r) if type(r) == "table" then return r end end   -- template child, if this client has it

------------------------------------------------------------------ settings window
local win = CreateFrame("Frame", "MageAoERadarOptions", UIParent, "BasicFrameTemplateWithInset")
win:SetSize(650, 780)
win:SetPoint("CENTER")
win:SetFrameStrata("DIALOG")
win:SetMovable(true)
win:SetClampedToScreen(true)
win:EnableMouse(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", win.StartMoving)
win:SetScript("OnDragStop", win.StopMovingOrSizing)
win:Hide()
if region(win.TitleText) then win.TitleText:SetText(NAME) end
if UISpecialFrames then tinsert(UISpecialFrames, "MageAoERadarOptions") end   -- Esc closes it
FR.optionsWindow = win
-- Common header over two separate pages. Only the detail page starts a
-- silent preview, and only when the player actually wants the panel.
local function makePage()
  local page = CreateFrame("Frame", nil, win)
  page:SetPoint("TOPLEFT", 4, -24)
  page:SetPoint("BOTTOMRIGHT", -4, 4)
  return page
end
local panel, switches = makePage(), makePage()
panel:Hide()
local function stopPreview()
  if win.startedTest and FR.TestOn() then FR.ToggleTest() end
  win.startedTest, FR.quietTest = nil, nil
end
local function startPreview()
  if FR.PanelVisible() and not FR.TestOn() and not InCombatLockdown() and not UnitAffectingCombat("player") then
    FR.ToggleTest(); win.startedTest = true; FR.quietTest = true
  end
end
win:SetScript("OnHide", stopPreview)
local rows = {}
local y = -16
local colX = 0   -- 0 = left column; the right column (under the preview) sets 370

local function text(template, str, x)
  local t = panel:CreateFontString(nil, "ARTWORK", template)
  t:SetPoint("TOPLEFT", colX + (x or 16), y)
  t:SetJustifyH("LEFT")
  t:SetText(str)
  return t
end

local function help(frame, title, body)
  frame:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    GameTooltip:AddLine(body, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function heading(str)
  y = y - 8
  text("GameFontNormal", str)
  y = y - 22
end

local function check(label, body, get, set, page, x, top)
  local cb = CreateFrame("CheckButton", nil, page or panel, "UICheckButtonTemplate")
  cb:SetPoint("TOPLEFT", x or colX + 20, top or y)
  local t = region(cb.Text) or region(cb.text)
  if not t then
    t = (page or panel):CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    t:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  end
  t:SetText(label)
  cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); if FR.Repoll then FR.Repoll() end end)   -- show the change now, not after the idle wait
  help(cb, label, body)
  cb.refresh = function() cb:SetChecked(get() and true or false) end
  rows[#rows + 1] = cb
  if not page then y = y - 28 end
  return cb
end

local function slider(label, body, lo, hi, step, get, set, unit)
  local lbl = text("GameFontHighlight", "", 24)
  local s = CreateFrame("Slider", nil, panel, "OptionsSliderTemplate")
  s:SetPoint("TOPLEFT", colX + 26, y - 20)
  s:SetSize(colX > 0 and 220 or 300, 16)
  s:SetMinMaxValues(lo, hi)
  s:SetValueStep(step)
  s:SetObeyStepOnDrag(true)
  if region(s.Low) then s.Low:SetText(lo) end
  if region(s.High) then s.High:SetText(hi) end
  if region(s.Text) then s.Text:SetText("") end
  local quiet = false
  local function show(v) lbl:SetText(label .. "：|cffffffff" .. v .. (unit or "") .. "|r") end
  s:SetScript("OnValueChanged", function(_, v)
    v = math.floor(v / step + 0.5) * step
    show(v)
    if not quiet then set(v) end
  end)
  help(s, label, body)
  s.refresh = function() quiet = true; s:SetValue(get()); show(get()); quiet = false end
  rows[#rows + 1] = s
  y = y - 58
end

local function button(label, x, width, onClick)
  local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  b:SetPoint("TOPLEFT", x, y)
  b:SetSize(width, 24)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local DB = function() return FR.DB end

local function headerButton(str, x)
  local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
  b:SetPoint("TOPLEFT", x, -43)
  b:SetSize(111, 27)
  b:SetText(str)
  return b
end
local switchButton, detailButton = headerButton("显示开关", 389), headerButton("详细设置", 508)
local function selectPage(details)
  if not details then stopPreview() end
  switchButton:SetEnabled(details)
  detailButton:SetEnabled(not details)
  switches:SetShown(not details)
  panel:SetShown(details)
  if details then startPreview() end
  FR.RefreshOptions()
end
switchButton:SetScript("OnClick", function() selectPage(false) end)
detailButton:SetScript("OnClick", function() selectPage(true) end)
win:SetScript("OnShow", function(self)
  local width, height = UIParent:GetWidth(), UIParent:GetHeight()
  if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
    self:SetScale(math.min(1, width / 666, height / 796))
  end
  selectPage(false)
end)

local logo = panel:CreateTexture(nil, "ARTWORK")
logo:SetTexture(ICON)
logo:SetSize(40, 40)
logo:SetPoint("TOPLEFT", 16, y)
text("GameFontNormalLarge", NAME, 64)
y = y - 22
text("GameFontHighlightSmall", "显示敌人距离和技能射程。输入 /radar 打开设置。", 64)
y = y - 30

local function mageCheck(...) if FR.isMage then check(...) end end   -- mage-only parts: no row on other classes
heading("敌方姓名板")
mageCheck("魔爆术图标", "目标在魔爆术范围内（10 码）时显示绿色，超出范围时显示红色。",
  function() return DB().showAE ~= false end, function(v) DB().showAE = v end)
check("魔杖图标", "目标在魔杖射程内（30 码）时显示绿色，超出射程时显示红色。仅在装备魔杖时显示。",
  function() return DB().showWand ~= false end, function(v) DB().showWand = v end)
mageCheck("火球术图标", "目标在火球术射程内时显示绿色，超出射程时显示红色。基础射程为 35 码，计入天赋加成。",
  function() return DB().showFire ~= false end, function(v) DB().showFire = v end)
check("引怪警示框", "未进战的敌人会显示红色距离框。细框表示再靠近可能引怪，粗框表示已进入预计警戒范围。开启动画后粗框会闪动。已进战的敌人不显示引怪警示。" .. (FR.isMage and "战斗中默认改用边框显示魔爆术范围，可在下方关闭。" or ""),
  function() return DB().showPull ~= false end, function(v) DB().showPull = v end)
mageCheck("战斗中用边框显示魔爆术范围", "战斗中用距离框代替魔爆术图标。绿框表示可以命中，黄框表示目标在范围边缘的 2 码内，无边框表示超出范围。默认开启。",
  function() return DB().aeFrame ~= false end, function(v) DB().aeFrame = v end)
check(FR.isMage and "战斗中隐藏魔杖和火球术图标" or "战斗中隐藏魔杖图标",
  (FR.isMage and "战斗中隐藏魔杖和火球术图标" or "战斗中隐藏魔杖图标") .. "，减少画面干扰和计算量，保留距离数字。默认关闭。",
  function() return DB().combatHideRanged == true end, function(v) DB().combatHideRanged = v end)
slider("同级敌人警戒半径", "同级敌人预计会在这一距离内主动攻击。敌人每高或低 1 级，半径相应增减 1 码，范围为 5 至 45 码。经典旧世测试值为 20 码，部分无限服玩家测得约 15 码。",
  5, 45, 1, function() return FR.AGGRO_BASE end, FR.SetAggroBase, " 码")
slider("图标大小", "调整距离数字旁的图标大小，默认为 100%。",
  100, 200, 10, function() return math.floor(DB().iconScale * 100 + 0.5) end, function(v) FR.SetIconScale(v / 100) end, " %")
do   -- where the tag sits: above / below the nameplate or centred (owner 24.11); the slider moves it from there
  local NAMES = { above = "上方", below = "下方", centre = "居中" }
  local b = button("", 200, 130, nil)
  b:SetHeight(20)
  local function label() b:SetText("位置：" .. NAMES[DB().plateAnchor or "above"]) end
  b:SetScript("OnClick", function()
    local cur, nextA = DB().plateAnchor or "above", "above"
    for i, a in ipairs(FR.ANCHORS) do if a == cur then nextA = FR.ANCHORS[i % #FR.ANCHORS + 1] end end
    FR.SetPlateAnchor(nextA); label()
    for _, r in ipairs(rows) do r.refresh() end   -- the height slider shows the new edge's offset
  end)
  help(b, "距离标签位置", "点击可在姓名板上方、下方和居中之间切换。选好位置后，用滑块上下微调。")
  rows[#rows + 1] = { refresh = label }
end
slider("标签高度", "以当前所选位置为基准，上下移动距离标签。",
  -60, 20, 1, FR.PlateY, FR.SetPlateY)

heading("面板与声音")
check("锁定面板", "锁定后鼠标点击可穿透面板。解锁后可用鼠标拖动面板，用滚轮缩放。",
  function() return DB().locked end, FR.SetLocked)
check("敌人进入近战范围时发出警报", "在战斗中，最近的敌人进入近战范围时播放警报音。默认关闭。",
  function() return DB().sound end, function(v) FR.SetSound(v); FR.ApplyDisplay() end)
do   -- which sound: a dropdown (as Auctionator / CheapUpgrades use on Forever); picking one plays it; > plays it again
  local ok, dd = pcall(CreateFrame, "DropdownButton", nil, panel, "WowStyle1DropdownTemplate")
  if ok and dd and dd.SetupMenu then
    dd:SetPoint("TOPLEFT", 44, y)
    dd:SetWidth(190)
    dd:SetupMenu(function(_, root)
      for i, s in ipairs(FR.SOUNDS) do
        local item = root:CreateRadio(s.name, function() return (DB().soundChoice or 1) == i end, function() FR.SetSoundChoice(i) end)
        if item and item.SetOnEnter then item:SetOnEnter(function() FR.PlaySound(i) end) end   -- hover = listen
      end
    end)
    help(dd, "近战警报音", "鼠标悬停可试听，点击选择。点右侧的 > 按钮可再次试听。")
    rows[#rows + 1] = { refresh = function() if dd.GenerateMenu then dd:GenerateMenu() end end }
  else   -- client without the dropdown: a button that steps through the list
    local b = button("", 44, 190, nil)
    local function label() b:SetText("音效：" .. FR.SOUNDS[DB().soundChoice or 1].name) end
    b:SetScript("OnClick", function() FR.NextSound(); label() end)
    help(b, "近战警报音", "点击切换到下一种音效，听到的音效即为当前选择。")
    rows[#rows + 1] = { refresh = label }
  end
  local play = button(">", 240, 30, function() FR.PlayAlert() end)
  help(play, "试听", "播放选中的近战警报音。")
  y = y - 32
end
mageCheck("雷达提示音", "帮助你站在魔爆术能打到所有敌人、敌人却打不到你的位置。密集的咔哒声表示有敌人贴身，需要后退。咔哒声由慢变快表示敌人正进入范围。听到雷达声时，所有敌人都已进入范围且无人贴身，可以施放魔爆术。仅战斗中生效，默认关闭。",
  function() return DB().radarBeep end, function(v) FR.SetRadarBeep(v); FR.ApplyDisplay() end)
check("动画效果", "敌人进入红色近战区时播放脉冲动画，让引怪警示框闪动" .. (FR.isMage and "，并让魔爆术可命中目标数闪烁" or "") .. "。默认关闭。",
  function() return DB().animate end, function(v) DB().animate = v end)
check("小地图按钮", "左键打开设置，右键切换测试模式。沿小地图边缘拖动可调整位置。",
  function() return DB().minimap ~= false end, function(v) DB().minimap = v; FR.UpdateMinimap() end)
slider("面板缩放", "调整中央雷达面板大小。", 0.6, 3, 0.1,
  function() return math.floor(DB().scale * 10 + 0.5) / 10 end, FR.SetScale)

button("重置面板", 20, 140, function() FR.ResetPanel(); panel:GetScript("OnShow")() end)
-- the gear-finder part (separate addon MageAoERadar_GearFinder): shown only when it is installed
local gearBtn = button("拍卖行装备搜索", 170, 140, function() if MageAoERadarGear_Open then MageAoERadarGear_Open() end end)

-- right column, under the preview: the centre panel's distance bar (variant B)
do
  local leftY = y
  colX, y = 370, -300
  heading("中央面板距离条")
  check("移动时细化距离估算", "游戏只提供“10 码内”“20 码外”等距离区间。移动时，雷达结合你的位置变化进一步估算距离。站立不动时，估算受区间限制。副本内无法读取玩家坐标，只显示距离区间。",
    function() return DB().precise ~= false end, function(v) DB().precise = v end)
  check("显示距离刻度", "在距离条下方标出 5、10、20、30（魔杖）、35" .. (FR.isMage and "（火球术）" or "") .. " 码。",
    function() return DB().trackNumbers ~= false end, function(v) FR.SetDisplay("trackNumbers", v) end)
  slider("大型敌人近战距离", "食人魔、野猪、元素生物等大型敌人的近战距离可能超过 5 码。距离条的橙色区段从 5 码延伸至设定值" .. (FR.isMage and "，之后的紫色区段是建议站位。" or "。"),
    6, 9, 0.5, function() return DB().bigMelee or 7 end, function(v) DB().bigMelee = v; FR.LayoutTrack() end, " 码")
  heading("敌人类型标记")
  check("施法者标记（C）", "蓝色 C 表示施法者，包括法师类敌人、敌方施法玩家和使用法力值的非近战敌人。施法者常停在远处读条，可绕到拐角后卡视野，把他们引过来。默认开启。",
    function() return DB().markCaster ~= false end, function(v) DB().markCaster = v end)
  check("近战标记（M）", "橙色 M 表示战士、潜行者、圣骑士或使用怒气、能量的敌人。会治疗的圣骑士也会近身攻击。游戏把弓箭手归为战士，因此弓箭手也会标为 M。默认开启。",
    function() return DB().markMelee ~= false end, function(v) DB().markMelee = v end)
  heading("卷轴解读")
  check("启用卷轴解读", "点击按钮或按快捷键，对背包中的下一张卷轴施放“理解”，每次解读一张。可在 Esc → 选项 → 按键设置 → 插件 中绑定按键。屏幕上方和聊天框会显示效果及冰法视角的评级。默认开启。",
    function() return DB().comprehend ~= false end, function(v) FR.SetDisplay("comprehend", v) end)
  check("卷轴提示音", "好卷轴播放史诗拾取音效，一般卷轴播放任务失败音效，结果未知时播放普通提示音。默认关闭。",
    function() return DB().comprehendSound == true end, function(v) DB().comprehendSound = v end)
  check("本次解读统计", "显示本次登录以来解读出的物品、法术及其数量，以及背包中的剩余卷轴数。默认关闭。",
    function() return DB().comprehendTable == true end, function(v) FR.SetDisplay("comprehendTable", v) end)
  local example = button("查看示例", colX + 20, 140, function() if FR.ComprehendExample then FR.ComprehendExample() end end)
  help(example, "卷轴示例", "先在显示开关页开启卷轴解读和解读结果横幅。")
  colX, y = 0, leftY
end

------------------------------------------------------------------ live preview: a fake mob walks up to you and back
local box = CreateFrame("Frame", nil, panel)
box:SetSize(230, 200)
box:SetPoint("TOPLEFT", 390, -86)
local boxBg = box:CreateTexture(nil, "BACKGROUND")
boxBg:SetAllPoints()
boxBg:SetColorTexture(0.05, 0.07, 0.11, 0.85)
local function boxText(template, str, yOff)
  local t = box:CreateFontString(nil, "ARTWORK", template)
  t:SetPoint("TOP", box, "TOP", 0, yOff)
  t:SetText(str)
  return t
end
boxText("GameFontNormal", "动态预览", -8)

local plate = CreateFrame("Frame", nil, box)   -- stands in for a nameplate: name, level, health bar
plate:SetSize(130, 10)
plate:SetPoint("TOP", box, "TOP", 0, -52)
local hp = plate:CreateTexture(nil, "ARTWORK")
hp:SetAllPoints()
hp:SetColorTexture(0.75, 0.12, 0.1, 1)
local plateName = plate:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
plateName:SetPoint("BOTTOM", plate, "TOP", 0, 3)
plateName:SetText("迪菲亚抢劫者")
local tag = FR.MakeTag(plate, "DIALOG")   -- the window's layer, not above it; placed on show (settings load later)

local walk = boxText("GameFontHighlightSmall", "", -112)
-- the legend says only what this class sees (owner 24.11: no mage parts on other classes)
boxText("GameFontDisableSmall", FR.isMage and "|cffff3a2e红|r 近战  |cff40ff59绿|r 冰环/冰锥/魔爆  |cff9eb8e0蓝|r 更远"
  or "|cffff3a2e红|r 近战  |cff40ff59绿|r 10 码内  |cff9eb8e0蓝|r 更远", -134)
boxText("GameFontDisableSmall", FR.isMage and "魔爆 10 码 · 魔杖 30 码 · 火球 35 码" or "魔杖射程 30 码", -150)
boxText("GameFontDisableSmall", "红框提示引怪风险（敌人低 5 级）", -164)
boxText("GameFontDisableSmall", FR.isMage and "战斗中绿框可魔爆，黄框在边缘" or "蓝色 C 代表施法者", -178)

local RUNGS = { 5, 8, 9, 10, 20, 25, 30, 35, 45 }   -- what the game can tell apart (see Range.lua)
local clock = 0
box:SetScript("OnUpdate", function(_, dt)
  clock = clock + dt
  local d = 24 - 21 * math.cos(clock * 0.45)        -- walks 3 -> 45 yd and back
  local yd, low = FR.FAR, 0
  for _, r in ipairs(RUNGS) do
    if d <= r then yd = r; break end
    low = r
  end
  local combat = math.floor((clock * 0.45 + math.pi) / (2 * math.pi)) % 2 == 1   -- switches when the mob is farthest
  FR.PreviewTag(tag, yd, low, clock, dt, combat)
  if DB().showPlates == false then walk:SetText("姓名板标签已关闭"); return end
  walk:SetText(format(combat and "|cffff8080战斗中|r  距离约 %d 码" or "距离约 %d 码", math.floor(d + 0.5)))
end)

-- Preferences remain editable even when a master is off. Muted rows mean
-- saved but currently inactive. No preview, sample mobs or sound on this page.
local function labelAt(font, str, x, top)
  local t = switches:CreateFontString(nil, "ARTWORK", font)
  t:SetPoint("TOPLEFT", x, top)
  t:SetJustifyH("LEFT")
  t:SetText(str)
  return t
end
labelAt("GameFontNormalLarge", "显示开关", 20, -19)
labelAt("GameFontHighlightSmall", "修改后自动保存。关闭一组会保留各子项的选择。", 20, -45)
local function rule(x, top, width, height)
  local r = switches:CreateTexture(nil, "ARTWORK")
  r:SetPoint("TOPLEFT", x, top)
  r:SetSize(width, height)
  r:SetColorTexture(0.85, 0.73, 0.46, 0.36)
end
rule(18, -70, 606, 1)
rule(319, -92, 1, 579)
local left, right = 19, 338
local masters = { showPanel = true, showPlates = true, comprehend = true }
local offByDefault = { animate = true, showPanel = true, comprehendTable = true, comprehendSound = true, sound = true, radarBeep = true }
local function on(key)
  if DB()[key] == nil then return not offByDefault[key] end
  return DB()[key] == true
end
local x, top
local function group(name, col, height)
  x, top = col, height
  labelAt("GameFontNormal", name, x + 2, top)
  top = top - 24
end
local function option(key, label, tip, parent)
  local offset = parent and 18 or 0
  local cb = check(label, tip, function() return on(key) end, function(v)
    FR.SetDisplay(key, v)
  end, switches, x + offset, top)
  local refresh = cb.refresh
  cb.refresh = function()
    refresh()
    local active = not parent or on(parent)
    if key == "trackNumbers" or key == "trackDots" then active = active and on("showTrack") end
    cb:SetAlpha(active and 1 or 0.55)
  end
  top = top - (masters[key] and 34 or 29)
end
group("中央雷达", left, -90)
option("showPanel", "显示中央雷达面板", "只控制屏幕中央的面板。姓名板、卷轴解读和两种声音提醒单独设置。")
option("showNearest", "最近敌人距离", "显示最近敌人的估算距离。", "showPanel")
option("showTrack", "距离条", "隐藏距离条时，同时隐藏其刻度、射程标记和敌人圆点。", "showPanel")
option("trackDots", "距离条上的敌人圆点", "每个圆点代表一名敌人。", "showPanel")
option("trackNumbers", "距离条刻度", "显示距离数字刻度。", "showPanel")
if FR.isMage then
  option("showCount", "魔爆术可命中数量", "显示“魔爆可命中”及目标数。", "showPanel")
  option("showMeter", "魔爆术命中比例条", "显示处于魔爆术范围内的敌人比例。", "showPanel")
  option("showNova", "冰霜新星冷却图标", "单独显示冰霜新星图标和剩余冷却时间。", "showPanel")
  option("showCone", "冰锥术冷却图标", "单独显示冰锥术图标和剩余冷却时间。", "showPanel")
end
group("姓名板", right, -90)
option("showPlates", "显示姓名板标签", "统一控制本插件加在敌方姓名板上的距离、图标、标记和边框。不会关闭游戏自带的血条。")
option("plateDistance", "距离数字和色条", "隐藏距离和色条，保留已选的图标、类型标记与警示框。", "showPlates")
option("markCaster", "施法者标记（C）", "蓝色 C 代表施法者。", "showPlates")
option("markMelee", "近战标记（M）", "橙色 M 代表近战。", "showPlates")
option("showPull", "引怪警示框", "接近尚未进入战斗的敌人时显示红框。", "showPlates")
option("showWand", "魔杖图标", "装备魔杖后显示射程提示。", "showPlates")
if FR.isMage then
  option("showFire", "火球术图标", "按实际射程显示火球术图标。", "showPlates")
  option("showAE", "魔爆术图标", "战斗中如启用魔爆术范围框，图标将被范围框替代。", "showPlates")
  option("aeFrame", "战斗中魔爆术范围框", "战斗中用边框标示魔爆术范围，与魔爆术图标分别设置。", "showPlates")
end
local second = FR.isMage and -408 or -355
rule(left, second + 14, 275, 1)
rule(right, second + 14, 275, 1)
group("卷轴解读", left, second)
option("comprehend", "启用卷轴解读", "关闭整组时停用按钮、提示、统计与提示音。受保护的按钮在脱战后更新。")
option("scrollButton", "解读按钮与快捷键", "隐藏按钮时同时停用按键，仍能识别手动解读结果。", "comprehend")
option("scrollNotice", "解读结果横幅", "在屏幕上方显示解读结果及评级。", "comprehend")
option("scrollChat", "解读结果聊天提示", "在聊天窗口打印卷轴结果。", "comprehend")
option("comprehendTable", "本次解读统计", "有解读记录时显示本次登录的统计窗口。", "comprehend")
option("comprehendSound", "卷轴提示音", "解读卷轴时播放对应提示音。", "comprehend")
group("独立提醒与入口", right, second)
option("sound", "近战警报音", "与中央雷达面板分开。敌人进入近战范围时播放声音。")
if FR.isMage then option("radarBeep", "雷达提示音", "与中央雷达面板分开。根据敌人距离播放提示音。") end
option("minimap", "小地图按钮", "隐藏后仍可输入 /radar 打开本页。")
option("animate", "脉冲动画", "控制距离、边框和命中数量的动画。")
labelAt("GameFontHighlightSmall", "灰色子项会在所属功能开启后生效。", left + 2, -685)
labelAt("GameFontHighlightSmall", "位置、缩放与预览请点右上角的“详细设置”。", left + 2, -708)
function FR.RefreshOptions()
  if not FR.DB or not win:IsShown() then return end
  for _, r in ipairs(rows) do r.refresh() end
end
panel:SetScript("OnShow", function()
  FR.RefreshOptions()
  FR.PlaceTag(tag, plate)
  gearBtn:SetShown(type(MageAoERadarGear_Open) == "function")
end)

-- Esc > Options > AddOns: a short page with a button that opens the window
local stub = CreateFrame("Frame")
stub.name = NAME
local stubTitle = stub:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
stubTitle:SetPoint("TOPLEFT", 16, -16)
stubTitle:SetText(NAME)
local stubBtn = CreateFrame("Button", nil, stub, "UIPanelButtonTemplate")
stubBtn:SetPoint("TOPLEFT", 16, -50)
stubBtn:SetSize(200, 26)
stubBtn:SetText("打开设置")
stubBtn:SetScript("OnClick", function()
  if SettingsPanel and HideUIPanel then HideUIPanel(SettingsPanel) end
  if not win:IsShown() then open() end
end)
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
  FR.category = Settings.RegisterCanvasLayoutCategory(stub, NAME)
  Settings.RegisterAddOnCategory(FR.category)
elseif InterfaceOptions_AddCategory then
  InterfaceOptions_AddCategory(stub)
end

------------------------------------------------------------------ minimap button
local mini
local function placeMini()
  local a = math.rad(DB().minimapAngle or 200)
  local r = Minimap:GetWidth() / 2 + 5
  mini:ClearAllPoints()
  mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

function FR.UpdateMinimap()
  if not Minimap then return end
  if DB().minimap == false then if mini then mini:Hide() end return end
  if not mini then
    mini = CreateFrame("Button", "MageAoERadarMinimapButton", Minimap)
    mini:SetSize(31, 31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local icon = mini:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture(ICON)
    local border = mini:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    mini.isMinimap = true
    mini:SetScript("OnClick", function(_, b) onClick(b) end)
    mini:SetScript("OnEnter", tooltip)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
    mini:SetScript("OnDragStart", function(self)
      self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local scale = Minimap:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        DB().minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
        placeMini()
      end)
    end)
    mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  end
  placeMini()
  mini:Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() FR.UpdateMinimap() end)
