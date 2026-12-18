-- Mage AoE Radar: Comprehend scrolls (moved in from the Comprehend All addon) and what they give.
--   Button + key binding: one press casts Comprehend on the next scroll in your bags (protected cast: one press each).
--   After a scroll is read: one big line at the top of the screen and in chat - what it does and whether it is good
--   (owner 01.12); optional session table and sound.
-- What a scroll turns into is random (an item, a learned spell or pet). We watch the bags and learned spells after a
-- Comprehend cast (matched by name: any rank); if the game hides the cast, a scroll leaving the bags is enough.
local _, FR = ...
if not FR.ready then return end   -- every class; the button only shows when Comprehend is known

local COMPREHEND = 1296017
-- WoW Forever's Comprehension scrolls (same list as EllesmereUIBags' quick actions)
local SCROLLS = {
  [211780] = true, [211784] = true, [211785] = true, [211786] = true, [211787] = true,
  [211853] = true, [211854] = true, [211855] = true, [213543] = true, [213544] = true,
  [213545] = true, [213546] = true, [213547] = true, [281015] = true, [281016] = true,
  [281017] = true, [281018] = true,
}
FR.SCROLLS = SCROLLS
local FIRST_BAG = Enum.BagIndex.Backpack
local LAST_BAG = Enum.BagIndex.ReagentBag or NUM_BAG_SLOTS   -- not the bank
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.TTF"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local DB = function() return FR.DB end

BINDING_HEADER_MAGEAOERADAR = "法师 AOE 雷达（MageAoERadar）"
_G["BINDING_NAME_CLICK MageAoERadarComprehendButton:LeftButton"] = "解读下一张卷轴"

local function snd(kit, id) PlaySound(SOUNDKIT and SOUNDKIT[kit] or id, "SFX") end
local function qualityColour(q)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q or 1]
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

------------------------------------------------------------------ bags
local function bagCounts()   -- itemID -> count, plus total scrolls
  local counts, scrolls, firstBag, firstSlot = {}, 0
  for bag = FIRST_BAG, LAST_BAG do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        local n = info.stackCount or 1
        counts[info.itemID] = (counts[info.itemID] or 0) + n
        if SCROLLS[info.itemID] then
          scrolls = scrolls + n
          if not firstBag then firstBag, firstSlot = bag, slot end
        end
      end
    end
  end
  return counts, scrolls, firstBag, firstSlot
end

------------------------------------------------------------------ what a result is worth and what it does
-- Hand rating of known results (item ID -> tier, short note); filled from the Forever scroll guides.
-- Anything not listed is rated by its auction price (Auctionator's last scan).
-- Results by item ID, rated for a frost / AoE mage (Warcraft Tavern, Conquest Capped, Method, LFcarry, Wowhead
-- Forever tooltips, 23.11). "sell" notes = tradable but not for frost; bound ones say so.
FR.RESULT_TIERS = FR.RESULT_TIERS or {
  -- Comprehension 1 scrolls
  [213564] = { "top", "4 秒恢复 300 点法力，等级不限", "Minor Evocation", "次级唤醒卷轴" },             -- Minor Evocation
  [215257] = { "meh", "理解技能 +15，持续 1 小时", "Comprehension", "理解卷轴" },              -- Comprehension
  [274947] = { "meh", "法杖火焰注入，建议出售", "Imbue Lesser Flame", "次级烈焰注入卷轴" },                -- Imbue Lesser Flame
  [275067] = { "meh", "匕首近战可使敌人减速，建议出售", "Imbue Chillknife", "寒冰小刀注入卷轴" },              -- Imbue Chillknife
  [275069] = { "useful", "魔宠提供 2 点智力，持续 1 小时", "Rat Familiar", "老鼠魔宠卷轴" },                 -- Rat Familiar
  -- Comprehension 15
  [277485] = { "top", "法杖冰霜伤害 +8，持续 1 小时", "Imbue Frost", "冰霜注入卷轴" },            -- Imbue Frost
  [277486] = { "useful", "法杖施法有几率触发奥术飞弹", "Imbue Striking", "打击注入卷轴" }, -- Imbue Striking
  [277487] = { "meh", "降低目标火焰抗性，建议出售", "Imbue Baleflame", "灾厄烈焰注入卷轴" },              -- Imbue Baleflame
  [277488] = { "meh", "匕首近战可冻结敌人，建议出售", "Imbue Iceknife", "寒冰之刃注入卷轴" },             -- Imbue Iceknife
  [277489] = { "meh", "剑类近战效果，建议出售", "Imbue Spark", "火花注入卷轴" },                     -- Imbue Spark
  [277483] = { "top", "魔宠提供 6 点智力，持续 1 小时", "Frog Familiar", "青蛙魔宠卷轴" },                    -- Frog Familiar
  [217495] = { "top", "对周围敌人造成 115–129 点冰霜伤害", "Cryoblast", "霜爆术卷轴" },      -- Cryoblast
  [213550] = { "meh", "适合 PvP 的变形术，已绑定", "Polymorph: Odd Melon", "变形术卷轴：怪异甜瓜" },                       -- Polymorph: Odd Melon
  [277484] = { "meh", "用途有限，已绑定", "Confuse Beast", "困惑野兽卷轴" },                            -- Confuse Beast
  [277490] = { "jackpot", "将席瓦莱恩之刃转化为冷焰佩剑", "Scroll of the Saber", "佩剑卷轴" }, -- Scroll of the Saber
  -- Comprehension 50
  [277497] = { "meh", "法杖火焰注入，建议出售", "Imbue Flame", "烈焰注入卷轴" },                -- Imbue Flame
  [277494] = { "useful", "法杖法术命中率 +0.5%", "Imbue Accuracy", "精准注入卷轴" },              -- Imbue Accuracy
  [277496] = { "useful", "使用法杖时目标冰霜抗性 -3", "Imbue Balefrost", "灾厄冰霜注入卷轴" },       -- Imbue Balefrost
  [277495] = { "meh", "加快魔杖攻击速度，建议出售", "Imbue Quickening", "加速注入卷轴" },                     -- Imbue Quickening
  [277498] = { "meh", "匕首近战可回蓝，建议出售", "Imbue Manablade", "法力之刃注入卷轴" },               -- Imbue Manablade
  [277493] = { "top", "魔宠提供 12 点智力，持续 1 小时", "Cat Familiar", "猫魔宠卷轴" },                   -- Cat Familiar
  [277492] = { "useful", "可开启难度不超过 125 的锁", "Khadgar's Unlocking", "卡德加开锁术卷轴" },               -- Khadgar's Unlocking
  [277491] = { "meh", "用途有限，已绑定", "Rebuke Elemental", "斥责元素卷轴" },                            -- Rebuke Elemental
  [217496] = { "jackpot", "将催眠之刃转化为纳帕斯之剑", "Scroll of the Blade", "锋刃卷轴" },     -- Scroll of the Blade
  [213548] = { "meh", "传送到处于休息状态的队友身边", "Liminal Passage", "阈限通行卷轴" },     -- Liminal Passage
  -- Comprehension 175
  [277499] = { "top", "对周围敌人造成 448–568 点冰霜伤害", "Greater Cryoblast", "强效霜爆术卷轴" },      -- Greater Cryoblast
  [277501] = { "top", "法杖冰霜伤害 +20，持续 1 小时", "Imbue Greater Frost", "强效冰霜注入卷轴" },           -- Imbue Greater Frost
  [277500] = { "meh", "法杖火焰注入，建议出售", "Imbue Greater Flame", "强效烈焰注入卷轴" },                -- Imbue Greater Flame
  [277502] = { "top", "法杖暴击率 +1%，持续 1 小时", "Imbue Precision", "精确注入卷轴" },                   -- Imbue Precision
  [277503] = { "meh", "法杖注入，具体效果未知", "Imbue Spellbreak", "破法注入卷轴" },                  -- Imbue Spellbreak
  [277504] = { "jackpot", "将女巫之刃转化为智慧之刃", "Scroll of Wit", "机智卷轴" },           -- Scroll of Wit
  [1181]   = { "meh", "普通属性卷轴，建议出售", "Scroll of Spirit", "精神卷轴" },               -- Scroll of Spirit
}
-- Name index (owner 01.12: "I need rate"): an imbue put straight on the weapon or a scroll with another item ID than
-- ours is found by its name. Keys: lower case, without "Scroll of", "Imbue " and "(59 min)".
-- 简中客户端既有全角括号也有半角括号，注入效果可能附带持续时间。
local function stripTime(s)
  return (s:gsub("%s*%(.-%)%s*$", ""):gsub("%s*（.-）%s*$", ""))
end
local function nameKey(n)
  if type(n) ~= "string" then return nil end
  n = stripTime(n):lower():gsub("^scroll of ", ""):gsub("^imbue ", ""):gsub("^the ", "")
  n = n:gsub("卷轴$", ""):gsub("卷轴：", "："):gsub("注入$", ""):gsub("^注入：", ""):gsub("^注入:%s*", "")
  return n
end
FR.TIER_BY_NAME = {}
for _, t in pairs(FR.RESULT_TIERS) do
  if t[3] then FR.TIER_BY_NAME[nameKey(t[3])] = t end
  if t[4] then FR.TIER_BY_NAME[nameKey(t[4])] = t end
end
-- plain stat scrolls (looted, or a result we don't know yet): Int and Stamina help a mage, the rest is for selling
local STAT_SCROLL = { intellect = { "useful", "提高智力，持续 30 分钟" }, stamina = { "useful", "提高耐力，持续 30 分钟" },
  spirit = { "meh", "提高精神，建议出售" }, protection = { "meh", "提高护甲，建议出售" },
  agility = { "meh", "提高敏捷，建议出售" }, strength = { "meh", "提高力量，建议出售" } }
local ZH_STAT = { ["智力"] = "intellect", ["耐力"] = "stamina", ["精神"] = "spirit",
  ["保护"] = "protection", ["敏捷"] = "agility", ["力量"] = "strength" }
FR.NameKey = nameKey
local TOP_COPPER, USEFUL_COPPER = 50000, 5000   -- unlisted items: 5 g and more = top, 50 s and more = useful
local TIER_TEXT = { jackpot = "|cffe6cc80大奖|r", top = "|cffff8000极品|r", useful = "|cff1eff00实用|r", meh = "|cff9d9d9d一般|r" }

local function money(c)
  local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
  if g > 0 then return g .. "金" .. s .. "银" end
  return s .. "银"
end

local function ahPrice(itemID)
  local api = itemID and Auctionator and Auctionator.API and Auctionator.API.v1
  if not api or not api.GetAuctionPriceByItemID then return nil end
  local ok, p = pcall(api.GetAuctionPriceByItemID, "MageAoERadar", itemID)
  if ok and type(p) == "number" and p > 0 then return p end
end

-- An imbue's name on the weapon may not be exactly ours ("Frost Oil"): the longest list name inside it wins
-- ("greater frost" before "frost", "balefrost" before "frost").
local function imbueByName(key)
  local best, bestLen
  for k, t in pairs(FR.TIER_BY_NAME) do
    if #k > 3 and key:find(k, 1, true) and (not bestLen or #k > bestLen) then best, bestLen = t, #k end
  end
  return best
end

function FR.RateResult(r)
  local key = nameKey(r.name)
  -- a plain stat scroll only when the item is called "Scroll of <stat>" (a spell named "Spirit Tap" is not one)
  local stat
  if not r.spell and type(r.name) == "string" then
    local zh = r.name:match("^(.-)卷轴%s*[IVX]*$")
    stat = (zh and ZH_STAT[zh]) or r.name:lower():match("^scroll of (%a+)")
  end
  local known = (r.itemID and FR.RESULT_TIERS[r.itemID]) or (key and FR.TIER_BY_NAME[key])
    or (r.kind == "imbue" and key and imbueByName(key)) or (stat and STAT_SCROLL[stat])
  r.price = ahPrice(r.itemID)
  if known then r.tier, r.note = known[1], known[2]
  elseif r.price then r.tier = r.price >= TOP_COPPER and "top" or r.price >= USEFUL_COPPER and "useful" or "meh"
  elseif r.spell or (r.quality or 1) >= 4 then r.tier = "top" end   -- a new spell / pet or an epic: good
end

-- 中文按双倍宽度计算；按完整的 UTF-8 字符截断，以免截在汉字中间。
local function fitText(s, maxWidth)
  local width, last = 0, 0
  for pos, ch in s:gmatch("()([%z\1-\127\194-\244][\128-\191]*)") do
    width = width + (#ch == 1 and 1 or 2)
    if width <= maxWidth - 2 then last = pos + #ch - 1 end
    if width > maxWidth then return s:sub(1, last) .. "…" end
  end
  return s
end
local function cleanText(t)
  return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("：", ":"))
end
function FR.GivesText(r)
  if r.note then return r.note end
  if r.effect then
    local e = cleanText(r.effect):gsub("^Use:%s*", ""):gsub("^Equip:%s*", ""):gsub("^使用:%s*", ""):gsub("^装备:%s*", "")
    e = fitText(e, 44)
    return e
  end
  if r.price then return "拍卖行估价 " .. money(r.price) end
  return ""
end

-- The verdict (owner 01.12: "if it's something cool, it should say cool"): a word and its colour.
local VERDICT = { jackpot = { "大奖！", 1, 0.5, 0 }, top = { "极品！", 1, 0.82, 0 }, useful = { "实用", 0.25, 1, 0.35 },
  meh = { "一般", 0.62, 0.62, 0.62 } }   -- the notes already say "sell"
local NEW = { "新结果，暂无评级", 0.69, 0.72, 0.77 }   -- not in the list and no AH price: no guess
local UNSEEN = { "未检测到结果", 0.69, 0.72, 0.77 }      -- the scroll left but nothing new appeared
function FR.Verdict(r)
  if VERDICT[r.tier or ""] then return VERDICT[r.tier] end
  if not r.itemID and not r.spell and r.kind ~= "imbue" then return UNSEEN end
  return NEW
end
function FR.VerdictText(r)
  local v = FR.Verdict(r)
  return ("|cff%02x%02x%02x%s|r"):format(math.floor(v[2] * 255), math.floor(v[3] * 255), math.floor(v[4] * 255), v[1])
end
local function shortName(n) return ((n or "已解读卷轴"):gsub("^Scroll of ", "")) end

function FR.ValueText(r)
  local parts = {}
  if r.tier then parts[#parts + 1] = TIER_TEXT[r.tier] end
  if r.price then parts[#parts + 1] = "拍卖行 " .. money(r.price) end
  if r.note then parts[#parts + 1] = "|cffb0b8c4" .. r.note .. "|r" end
  if #parts == 0 and r.from and r.effect then parts[1] = "|cff9d9d9d来自 " .. r.from .. "|r" end   -- (without an effect the line above already says it)
  return table.concat(parts, "  ")
end

-- The effect, in the game's own words: an item's "Use:" / "Equip:" line, the green temporary-enchant line on the
-- weapon, or a spell's description. Trimmed to one short line.
local function short(t) return t and fitText(cleanText(t), 70) or nil end
local function tooltipLines(data) return type(data) == "table" and data.lines or {} end

function FR.ItemEffect(itemID)
  if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return end
  local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
  if not ok then return end
  for _, l in ipairs(tooltipLines(data)) do
    local t = l.leftText
    if type(t) == "string" and not FR.isSecret(t) then
      t = cleanText(t)
      if t:find("^Use:") or t:find("^Equip:") or t:find("^Chance on hit:") or t:find("^使用:") or t:find("^装备:")
        or t:find("^击中时可能:") or t:find("^击中时有几率:") then return short(t) end
    end
  end
end

function FR.ImbueEffect()   -- the temporary enchant line on the main-hand weapon, e.g. "Mana Oil (59 min)"
  if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return end
  local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", 16)
  if not ok then return end
  for _, l in ipairs(tooltipLines(data)) do
    local t = l.leftText
    if type(t) == "string" and not FR.isSecret(t) then
      t = cleanText(t):gsub("（", "("):gsub("）", ")")
      if t:find("%(%d+ min%)") or t:find("%(%d+ hour") or t:find("%(%d+ sec%)")
        or t:find("%(%s*%d+%s*分钟") or t:find("%(%s*%d+%s*小时") or t:find("%(%s*%d+%s*秒") then return short(t) end
    end
  end
end

function FR.SpellEffect(spellID)
  local d = C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID)
  if type(d) == "string" and d ~= "" then return short(d) end
end

------------------------------------------------------------------ the button (moved from Comprehend All)
local btn = CreateFrame("Button", "MageAoERadarComprehendButton", UIParent, "SecureActionButtonTemplate")
btn:SetSize(40, 40)
btn:SetFrameStrata("HIGH")
btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")   -- both halves: the secure handler acts on the one ActionButtonUseKeyDown picks
btn:SetMovable(true)
btn:SetClampedToScreen(true)
btn:RegisterForDrag("RightButton")   -- right-drag moves; a left click casts
btn:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
btn:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local p, _, rp, x, y = self:GetPoint()
  DB().comprehendPoint = { p, rp, x, y }
end)
btn:Hide()
local bIcon = btn:CreateTexture(nil, "ARTWORK")
bIcon:SetAllPoints()
bIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
local bHl = btn:CreateTexture(nil, "HIGHLIGHT")
bHl:SetAllPoints()
bHl:SetColorTexture(1, 1, 1, 0.15)
local bCount = btn:CreateFontString(nil, "OVERLAY")
bCount:SetFont(FONT, 14, "OUTLINE")
bCount:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)

local scrollsLeft, aimPending, placed = 0, false, false
btn:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine("理解")
  GameTooltip:AddLine("剩余 " .. scrollsLeft .. " 张卷轴。点击或按快捷键解读下一张。", 1, 1, 1)
  GameTooltip:AddLine("在 Esc → 选项 → 按键设置 → 插件 中绑定。按住右键拖动可移动按钮。", 0.7, 0.7, 0.7)
  GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function aim(counts, n, bag, slot)
  if counts then scrollsLeft = n end
  if InCombatLockdown() then aimPending = true; return end
  aimPending = false
  local d = DB()
  if not d then return end
  if not placed then
    local p = d.comprehendPoint or { "CENTER", "CENTER", 220, -170 }
    btn:ClearAllPoints(); btn:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    placed = true
  end
  local enabled = d.comprehend ~= false and d.scrollButton ~= false
  if enabled and not counts then
    counts, n, bag, slot = bagCounts()
    scrollsLeft = n
  end
  local known = enabled and C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(COMPREHEND)
  if not bag or not known then
    btn:SetAttribute("type", nil)   -- a key press with nothing to aim at does nothing
    btn:Hide()
    return
  end
  btn:SetAttribute("type", "spell")
  btn:SetAttribute("spell", C_Spell.GetSpellName(COMPREHEND) or COMPREHEND)
  btn:SetAttribute("target-bag", bag)
  btn:SetAttribute("target-slot", slot)
  bIcon:SetTexture(C_Spell.GetSpellTexture(COMPREHEND) or 134939)
  bCount:SetText(n)
  btn:Show()
end
FR.AimComprehend = aim

------------------------------------------------------------------ the notice: one big line at the top of the screen
-- Owner 01.12: not the scroll's name but what it does, short, and "TOP!" when it is good. A new scroll replaces it.
local NOTICE_TIME = 5
local notice = CreateFrame("Frame", "MageAoERadarComprehendNotice", UIParent)
notice:SetSize(520, 62)
notice:SetPoint("TOP", UIParent, "TOP", 0, -150)
notice:SetFrameStrata("HIGH")
notice:Hide()
local nBack = notice:CreateTexture(nil, "BACKGROUND")
nBack:SetAllPoints()
nBack:SetTexture(WHITE)
local nIcon = notice:CreateTexture(nil, "ARTWORK")
nIcon:SetSize(38, 38)
nIcon:SetPoint("LEFT", 10, 0)
nIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
local nBig = notice:CreateFontString(nil, "OVERLAY")   -- what it does, in the verdict's colour
nBig:SetFont(FONT, 20, "OUTLINE")
nBig:SetPoint("TOPLEFT", nIcon, "TOPRIGHT", 10, 1)
nBig:SetPoint("TOPRIGHT", notice, "TOPRIGHT", -10, -11)
nBig:SetJustifyH("LEFT")
nBig:SetWordWrap(false)
local nSub = notice:CreateFontString(nil, "OVERLAY")   -- verdict word + the scroll's name
nSub:SetFont(FONT, 13, "OUTLINE")
nSub:SetPoint("TOPLEFT", nBig, "BOTTOMLEFT", 0, -4)
nSub:SetPoint("TOPRIGHT", nBig, "BOTTOMRIGHT", 0, -4)
nSub:SetJustifyH("LEFT")
nSub:SetWordWrap(false)
FR.ComprehendNotice = { frame = notice, big = nBig, sub = nSub }   -- read by tools/ui_test.lua

local function wakeFader() if FR.WakeFader then FR.WakeFader() end end   -- the fade loop sleeps when idle
local function showNotice(r)
  local v, gives, name = FR.Verdict(r), FR.GivesText(r), shortName(r.name)
  nIcon:SetTexture(r.icon or 134939)
  nBig:SetText(gives ~= "" and gives or name)   -- the name only when we don't know what it does
  nBig:SetTextColor(v[2], v[3], v[4])
  nSub:SetText(FR.VerdictText(r) .. "  |cffd0d4da" .. name .. "|r")
  nBack:SetVertexColor(v[2] * 0.18, v[3] * 0.18, v[4] * 0.18, 0.88)
  notice.shownAt = GetTime()
  notice:SetAlpha(1)
  notice:Show()
end

------------------------------------------------------------------ C: session table
local tbl = CreateFrame("Frame", "MageAoERadarComprehendTable", UIParent)
tbl:SetSize(250, 40)
tbl:SetFrameStrata("MEDIUM")
tbl:SetMovable(true)
tbl:SetClampedToScreen(true)
tbl:EnableMouse(true)
tbl:RegisterForDrag("LeftButton")
tbl:SetScript("OnDragStart", tbl.StartMoving)
tbl:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local p, _, rp, x, y = self:GetPoint()
  DB().comprehendTablePoint = { p, rp, x, y }
end)
tbl:Hide()
local tBg = tbl:CreateTexture(nil, "BACKGROUND")
tBg:SetAllPoints()
tBg:SetColorTexture(0.04, 0.05, 0.07, 0.9)
local tHead = tbl:CreateFontString(nil, "OVERLAY")
tHead:SetFont(FONT, 11, "OUTLINE")
tHead:SetTextColor(1, 0.82, 0)
tHead:SetPoint("TOPLEFT", 8, -6)
local tCount = tbl:CreateFontString(nil, "OVERLAY")
tCount:SetFont(FONT, 11, "OUTLINE")
tCount:SetTextColor(1, 0.82, 0)
tCount:SetPoint("TOPRIGHT", -22, -6)
local tClose = CreateFrame("Button", nil, tbl, "UIPanelCloseButton")
tClose:SetSize(18, 18)
tClose:SetPoint("TOPRIGHT", 0, 0)
tClose:SetScript("OnClick", function()
  DB().comprehendTable = false
  tbl:Hide()
  if FR.RefreshOptions then FR.RefreshOptions() end
end)
local tRows, tFoot = {}, tbl:CreateFontString(nil, "OVERLAY")
tFoot:SetFont(FONT, 11, "OUTLINE")
tFoot:SetTextColor(0.65, 0.68, 0.74)
local session = { total = 0, byName = {}, order = {} }
FR.ComprehendSession = session   -- read by tools/ui_test.lua

local function row(i)
  local r = tRows[i]
  if r then return r end
  r = { name = tbl:CreateFontString(nil, "OVERLAY"), n = tbl:CreateFontString(nil, "OVERLAY") }
  r.name:SetFont(FONT, 11, "OUTLINE"); r.n:SetFont(FONT, 11, "OUTLINE")
  r.name:SetJustifyH("LEFT"); r.name:SetWidth(160); r.name:SetWordWrap(false)
  tRows[i] = r
  return r
end

local function refreshTable(r)
  tHead:SetText("本次卷轴解读统计")
  tCount:SetText("共 " .. session.total .. " 张")
  local y = -22
  for i, key in ipairs(session.order) do
    local e, rr = session.byName[key], row(i)
    rr.name:ClearAllPoints(); rr.name:SetPoint("TOPLEFT", 8, y)
    rr.n:ClearAllPoints(); rr.n:SetPoint("TOPRIGHT", -8, y)
    rr.name:SetText(key); rr.name:SetTextColor(qualityColour(e.quality))
    rr.n:SetText((e.tier and TIER_TEXT[e.tier] .. " " or "") .. "×" .. e.n)
    rr.name:Show(); rr.n:Show()
    y = y - 14
  end
  for i = #session.order + 1, #tRows do tRows[i].name:Hide(); tRows[i].n:Hide() end
  tFoot:ClearAllPoints(); tFoot:SetPoint("TOPLEFT", 8, y - 2)
  tFoot:SetText("背包剩余 " .. scrollsLeft .. " 张卷轴")
  tbl:SetHeight(-y + 20)
end

------------------------------------------------------------------ a scroll was read: what came out
local lastAnnounceAt = -10   -- the bag safety net stays quiet right after a notice (no double for one scroll)
local previewID = 0
local function announce(r)
  local d = DB()
  if not d or d.comprehend == false or (r.example and d.scrollNotice == false) then return end
  previewID = previewID + 1  -- a live result also supersedes a delayed preview
  if not r.example then lastAnnounceAt = GetTime() end
  FR.RateResult(r)
  if d.comprehendSound == true then   -- off by default (owner 01.12: "I don't need the sound at all")
    if r.tier == "jackpot" or r.tier == "top" or r.tier == "useful" then snd("UI_EPICLOOT_TOAST", 31578)
    elseif r.tier == "meh" then snd("IG_QUEST_FAILED", 847)
    else snd("IG_QUEST_LIST_COMPLETE", 878) end   -- not rated: a plain chime
  end
  if d.scrollNotice ~= false then
    showNotice(r)
    wakeFader()
  end
  if r.example then return end   -- the settings' example doesn't count
  if d.scrollChat ~= false then
    local gives = FR.GivesText(r)
    print(("|cff69ccf0法师雷达|r %s%s  %s"):format(shortName(r.name), gives ~= "" and ("：" .. gives) or "", FR.VerdictText(r))
      .. (not r.tier and (r.itemID or r.kind == "imbue") and (" |cff808080(" .. (r.itemID and ("物品 " .. r.itemID) or ("注入效果「" .. tostring(r.name) .. "」")) .. ")|r") or ""))
  end
  session.total = session.total + 1
  local key = r.name or "已解读卷轴"
  if not session.byName[key] then session.byName[key] = { n = 0, quality = r.quality, tier = r.tier }; table.insert(session.order, key) end
  session.byName[key].n = session.byName[key].n + 1
  if d.comprehendTable == true then refreshTable(r); tbl:Show() else tbl:Hide() end
end
FR.ComprehendAnnounce = announce   -- read by tools/ui_test.lua

-- A read scroll: what came out. watch = { before = bag counts, enchant = weapon enchant end time, deadline }.
-- The result is the first of: a learned spell (pet / spell), a gained item, a new weapon imbue; at the deadline
-- with none of them, a plain "Scroll read" notice.
local watch

local function weaponEnchant()   -- main-hand temporary enchant: expiry in ms (0 = none)
  if not GetWeaponEnchantInfo then return 0 end
  local ok, has, ms = pcall(GetWeaponEnchantInfo)
  if not ok or FR.isSecret(has) or FR.isSecret(ms) or not has then return 0 end
  return type(ms) == "number" and ms or 0
end

local function itemResult(id, from)
  local name, _, quality, _, _, _, _, _, _, icon = C_Item.GetItemInfo(id)
  if not name and C_Item.GetItemNameByID then name = C_Item.GetItemNameByID(id) end
  if not icon and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
  if not quality and C_Item.GetItemQualityByID then quality = C_Item.GetItemQualityByID(id) end
  return { name = name or ("物品 " .. id), itemID = id, icon = icon, quality = quality, from = from, kind = "new item",
    effect = FR.ItemEffect(id) }
end

local function spellResult(id, from)
  local info = C_Spell.GetSpellInfo(id)
  return { spell = true, kind = "new spell", name = type(info) == "table" and info.name or "新法术",
    icon = type(info) == "table" and info.iconID or nil, quality = 4, from = from, effect = FR.SpellEffect(id) }
end

-- Look for a result now; final = deadline reached (announce even if nothing is visible).
local function check(final)
  local w = watch
  if not w then return end
  local after = bagCounts()
  local from
  for id in pairs(SCROLLS) do   -- the scroll that was used: the one whose count went down
    if (after[id] or 0) < (w.before[id] or 0) then from = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or nil end
  end
  local result
  if w.learned then
    result = spellResult(w.learned, from)
  else
    local bestID, bestGain
    for id, n in pairs(after) do
      local gain = n - (w.before[id] or 0)
      if gain > 0 and not SCROLLS[id] and (not bestGain or gain > bestGain) then bestID, bestGain = id, gain end
    end
    if bestID then result = itemResult(bestID, from)
    elseif weaponEnchant() > w.enchant + 60000 then   -- a fresh imbue on the main-hand weapon (1 h)
      local line = FR.ImbueEffect()   -- e.g. "Mana Oil (59 min)": the enchant's own name and time
      result = { name = line and stripTime(line) or "武器注入", icon = GetInventoryItemTexture and GetInventoryItemTexture("player", 16),
        quality = 2, from = from, kind = "imbue", effect = "已注入武器，持续 1 小时" }
    elseif final then
      result = { name = "已解读卷轴", from = from }
    end
  end
  if result then watch = nil; announce(result) end
end
FR.ComprehendCheck = check   -- read by tools/ui_test.lua

------------------------------------------------------------------ events
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("SPELLS_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
pcall(ev.RegisterEvent, ev, "LEARNED_SPELL_IN_SKILL_LINE")   -- Forever (as other addons here use)
pcall(ev.RegisterEvent, ev, "LEARNED_SPELL_IN_TAB")          -- older clients
local sentBefore, sentEnchant, sentLearned
-- Comprehend by name, so any rank counts (the button casts by name); a secret spell id is not ours to read.
local function isComprehend(id)
  if id == nil or FR.isSecret(id) then return false end
  if id == COMPREHEND then return true end
  local n = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
  return n ~= nil and n == (C_Spell.GetSpellName and C_Spell.GetSpellName(COMPREHEND))
end
-- Safety net when the game hides the cast: a scroll left the bags and, within 3 s, a new item came or a spell was
-- learned = that's the result. Off while a cast is watched, right after a notice, and with the bank, trade, mail,
-- vendor or guild bank open (a scroll out and an item in there is not a scroll read).
-- shortcut: a scroll destroyed and an item looted within 3 s would still read as a result; rare, fine for a notice.
local lastBags, gone, learnedLoose
local loggedIn = false

-- Called after a visibility change. A protected button can only be changed
-- out of combat; other channels update immediately and keep their own settings.
function FR.ApplyScrollVisibility()
  local d = DB()
  if not loggedIn or not d then return end
  local enabled = d.comprehend ~= false
  if not enabled or d.scrollNotice == false then
    previewID = previewID + 1
    notice:Hide()
  end
  if not enabled then
    watch, sentBefore, sentEnchant, sentLearned = nil, nil, nil, nil
    lastBags, gone, learnedLoose, lastAnnounceAt = nil, nil, nil, -10
    aim()
  elseif not lastBags then
    -- Establish a fresh baseline: bags may have changed while the module was off.
    local counts, n, bag, slot = bagCounts()
    lastBags = counts
    aim(counts, n, bag, slot)
  else
    aim()
  end
  if enabled and d.comprehendTable == true and session.total > 0 then
    refreshTable()
    tbl:Show()
  else
    tbl:Hide()
  end
end

local busy = {}
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "TRADE_SHOW", "TRADE_CLOSED", "MAIL_SHOW", "MAIL_CLOSED",
  "MERCHANT_SHOW", "MERCHANT_CLOSED", "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
local BUSY_OPEN = { BANKFRAME_OPENED = "bank", TRADE_SHOW = "trade", MAIL_SHOW = "mail", MERCHANT_SHOW = "vendor", GUILDBANKFRAME_OPENED = "gbank" }
local BUSY_CLOSE = { BANKFRAME_CLOSED = "bank", TRADE_CLOSED = "trade", MAIL_CLOSED = "mail", MERCHANT_CLOSED = "vendor", GUILDBANKFRAME_CLOSED = "gbank" }
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if BUSY_OPEN[event] then busy[BUSY_OPEN[event]] = true
  elseif BUSY_CLOSE[event] then busy[BUSY_CLOSE[event]] = nil
  elseif event == "PLAYER_LOGIN" then
    loggedIn = true
    local q = DB().comprehendTablePoint or { "TOPRIGHT", "TOPRIGHT", -220, -200 }
    tbl:ClearAllPoints(); tbl:SetPoint(q[1], UIParent, q[2], q[3], q[4])
    FR.ApplyScrollVisibility()
  elseif event == "PLAYER_REGEN_ENABLED" then
    if aimPending then aim() end
  elseif not loggedIn or DB().comprehend == false then
    return
  elseif event == "UNIT_SPELLCAST_SENT" then
    -- (unit, target, castGUID, spellID): snapshot the bags before the scroll changes
    if isComprehend(a4) then
      if watch then check(true) end   -- a second scroll before the first one's result: close the first
      sentBefore, sentEnchant, sentLearned = bagCounts(), weaponEnchant(), nil   -- baselines before anything changes
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    -- (unit, castGUID, spellID)
    if isComprehend(a3) and sentBefore then
      watch = { before = sentBefore, enchant = sentEnchant, learned = sentLearned, deadline = GetTime() + 3 }
      wakeFader()
      sentBefore = nil
    end
  elseif event == "LEARNED_SPELL_IN_SKILL_LINE" or event == "LEARNED_SPELL_IN_TAB" then
    if not FR.isSecret(a1) then
      if watch then watch.learned = a1; check(false)
      elseif sentBefore then sentLearned = a1   -- learned before the cast's SUCCEEDED arrived
      elseif gone and GetTime() - gone.at <= 3 then announce(spellResult(a1, gone.from)); gone = nil
      else learnedLoose = { id = a1, at = GetTime() } end   -- the scroll may leave the bags a moment later
    end
  elseif event == "BAG_UPDATE_DELAYED" then
    local now, n, bag, slot = bagCounts()
    aim(now, n, bag, slot)
    if watch then check(false)   -- nothing gained yet: keep waiting until the deadline
    elseif GetTime() - lastAnnounceAt < 3 or sentBefore or next(busy) then
      gone, learnedLoose = nil, nil   -- just announced, a cast is on its way, or bank / trade / mail / vendor open
    elseif lastBags then         -- no cast seen: did a scroll turn into something?
      local t, bestID, bestGain = GetTime()
      for id, c in pairs(lastBags) do
        if SCROLLS[id] and (now[id] or 0) < c then gone = { at = t, from = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id) or nil } end
      end
      for id, c in pairs(now) do
        local g = c - (lastBags[id] or 0)
        if g > 0 and not SCROLLS[id] and (not bestGain or g > bestGain) then bestID, bestGain = id, g end
      end
      if gone and t - gone.at <= 3 then
        if learnedLoose and t - learnedLoose.at <= 3 then announce(spellResult(learnedLoose.id, gone.from)); gone, learnedLoose = nil, nil
        elseif bestID then announce(itemResult(bestID, gone.from)); gone, learnedLoose = nil, nil end
      end
    end
    lastBags = now
  elseif event == "SPELLS_CHANGED" then
    aim()
  end
end)

-- fades: the notice after NOTICE_TIME (5 s); a watch with no bag change finishes after its deadline
local fader = CreateFrame("Frame")
fader:SetScript("OnUpdate", function()
  local now = GetTime()
  if notice:IsShown() then
    local age = now - notice.shownAt
    if age > NOTICE_TIME then notice:Hide() elseif age > NOTICE_TIME - 0.6 then notice:SetAlpha((NOTICE_TIME - age) / 0.6) end
  end
  if watch and now > watch.deadline then check(true) end
  if not notice:IsShown() and not watch then fader:Hide() end   -- nothing to fade: sleep
end)
function FR.WakeFader() fader:Show() end

-- settings page "Show example": a good scroll, then a bad one
function FR.ComprehendExample()
  if not DB() or DB().comprehend == false or DB().scrollNotice == false then return end
  if FR.optionsWindow then FR.optionsWindow:Hide() end   -- the notice sits behind it otherwise
  -- a good scroll, then a bad one 2 s later (one notice: the second replaces the first)
  announce({ name = "猫魔宠卷轴", itemID = 277493, icon = 134939, quality = 2, example = true })
  local id = previewID
  C_Timer.After(2, function()
    if previewID == id then announce({ name = "火花注入卷轴", itemID = 277489, icon = 134939, quality = 2, example = true }) end
  end)
end
