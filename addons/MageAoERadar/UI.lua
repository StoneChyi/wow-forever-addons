-- Mage AoE Radar UI: a yard tag (with Arcane Explosion / wand / Fireball icons) under every hostile nameplate, and a centre panel with Frost Nova / Cone of Cold
-- cooldowns, the nearest mob's distance, a 0-40 yd track with one dot per mob and an "AE HITS" counter.
local _, FR = ...
-- Every class gets the distance part (owner 24.11); the mage parts (Arcane Explosion, Fireball, Nova / Cone, radar
-- beep) show on mages only.
FR.isMage = select(2, UnitClass("player")) == "MAGE"
FR.ready = true
local isSecret = FR.isSecret
local DB
local FONT = STANDARD_TEXT_FONT or "Fonts\\ARKai_T.TTF"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TRACK_YD = 36   -- just past Fireball (35 yd), so the wand and Fireball marks fit
local POLL = 0.1
local SMOOTH = 12          -- higher = snappier glide (tags, colours)
local SMOOTH_DOT = 4       -- the AE bar slides slowly (owner 22.11)
local DOT_SPEED = 8        -- yd/s: panel dots run at about a mob's run speed instead of jumping between range steps
local tags = {}            -- plate frame -> tag (plates are recycled, so tags are too)
local active = {}          -- unit token -> tag
FR.active = active        -- read by tools/ui_test.lua
local testMobs

local function lerp(a, b, t) return a + (b - a) * t end

-- An entity (tag or dot) glides its shown yards and colour towards its target every frame.
local function newEntity(e)
  e.yd, e.shownYd = FR.FAR, FR.FAR
  e.r, e.g, e.b = unpack(FR.COLORS.far)
  e.zone = nil
  return e
end

local function pulse(region)
  local ag = region:CreateAnimationGroup()
  local up = ag:CreateAnimation("Scale")
  up:SetScaleFrom(1, 1); up:SetScaleTo(1.45, 1.45); up:SetDuration(0.1); up:SetOrder(1)
  local down = ag:CreateAnimation("Scale")
  down:SetScaleFrom(1.45, 1.45); down:SetScaleTo(1, 1); down:SetDuration(0.15); down:SetOrder(2)
  return ag
end

-- Feed a new distance; returns true when the zone changed.
local function setYards(e, yd, now)
  e.yd = yd
  local changed = FR.StepZone(e, FR.Zone(yd), now)
  if changed and e.zone == "melee" then
    e.r, e.g, e.b = unpack(FR.COLORS.melee)   -- danger shows at once, no fade
    if e.pulse and DB.animate then e.pulse:Stop(); e.pulse:Play() end   -- "Animations" setting, off by default
  end
  return changed
end

local function glide(e, k)
  e.shownYd = lerp(e.shownYd, e.yd, k)
  local c = FR.COLORS[e.zone or "far"]
  e.r, e.g, e.b = lerp(e.r, c[1], k), lerp(e.g, c[2], k), lerp(e.b, c[3], k)
end

local function yardNumber(e)   -- what the yard text shows, as a number: -1 for "45+ yd"
  if e.yd >= FR.FAR then return -1 end
  return math.floor(e.shownYd + 0.5)
end
local function colourKey(e)   -- the colour rounded to 1/64 steps: equal keys = no visible change
  return math.floor(e.r * 64) * 4225 + math.floor(e.g * 64) * 65 + math.floor(e.b * 64)
end

local function yardText(e)
  if e.yd >= FR.FAR then return "45+码" end
  return format("%d码", yardNumber(e))
end

------------------------------------------------------------------ nameplate tags
-- yards are the main thing (14 pt). ICON = icon size at 100 %. TEXT_W fits "45+ yd": fixed, so the icons don't slide.
local ICON, ICON_GAP, TEXT_W = 13, 2, 52
local function iconPx() return math.floor(ICON * (DB and DB.iconScale or 1) + 0.5) end   -- default 100%
local ICON_KEYS = { "ae", "wand", "fire" }   -- ae = Arcane Explosion (10 yd around you)

-- Icon size (the "Icon size" setting): frame width, icon squares; the next layout re-anchors them.
local function sizeTag(t)
  local px = iconPx()
  t.px, t.layout = px, nil
  t.frame:SetSize(3 + 4 + TEXT_W + #ICON_KEYS * (px + ICON_GAP), math.max(18, px + 4))
  for _, ic in pairs(t.icons) do ic.edge:SetSize(px + 2, px + 2); ic.tex:SetSize(px, px) end
  if t.mark then
    t.mark.bg:SetSize(px + 1, px + 1)
    t.mark.txt:SetFont(FONT, math.max(8, math.floor(px * 0.7 + 0.5)), "")
  end
end

local function getTag(plate, strata)
  local t = tags[plate]
  if t then return t end
  t = newEntity({})
  local f = CreateFrame("Frame", nil, plate)
  -- on top of every nameplate (owner 24.11: other plates' names and bars covered it): its own higher layer, kept
  -- even when a nameplate addon changes the plate's layer. The settings preview passes the window's layer.
  f:SetFrameStrata(strata or "HIGH")
  if f.SetFixedFrameStrata then f:SetFixedFrameStrata(true) end
  f:SetFrameLevel(plate:GetFrameLevel() + 5)  -- EllesmereUI draws its plate at +1
  f:Hide()                                     -- the first poll shows it, only on hostile mobs
  t.frame = f
  t.bar = f:CreateTexture(nil, "OVERLAY")
  t.bar:SetTexture(WHITE)
  t.bar:SetSize(3, 14)
  t.bar:SetPoint("LEFT", f, "LEFT", 0, 0)
  t.text = f:CreateFontString(nil, "OVERLAY")
  t.text:SetFont(FONT, 14, "OUTLINE")
  t.text:SetJustifyH("LEFT")
  t.text:SetJustifyV("MIDDLE")
  t.text:SetWordWrap(false)   -- "23 yd" always on one line: a wrapped "yd" dropped under the number (owner 22.11)
  t.text:SetWidth(TEXT_W)
  t.text:SetPoint("LEFT", t.bar, "RIGHT", 4, 0)
  -- Arcane Explosion / wand / Fireball: the icon, tinted green / red by reach; hidden while unknown
  t.icons = {}
  for _, key in ipairs(ICON_KEYS) do
    local edge = f:CreateTexture(nil, "ARTWORK")
    edge:SetTexture(WHITE)
    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:SetPoint("CENTER", edge, "CENTER")
    edge:Hide(); tex:Hide()
    t.icons[key] = { edge = edge, tex = tex }
  end
  t.back = f:CreateTexture(nil, "BACKGROUND")   -- black box behind text and icons, so they read on any ground
  t.back:SetTexture(WHITE)
  t.back:SetVertexColor(0, 0, 0, 0.7)
  t.back:SetPoint("TOPLEFT", t.bar, "TOPLEFT", -2, 3)
  -- body-pull ring: a red frame around the black box (owner 22.11: "цвета вокруг рамок красные")
  -- four thin strips just outside the box, so only the edge is red (a filled texture would tint the whole box)
  t.ring = {}
  for i = 1, 4 do
    local e = f:CreateTexture(nil, "BACKGROUND")
    e:SetTexture(WHITE)
    e:SetVertexColor(1, 0.15, 0.12)
    e:Hide()
    t.ring[i] = e
  end
  t.pulse = pulse(f)
  tags[plate] = t
  sizeTag(t)
  return t
end

-- Shown icons sit packed after the text; re-anchored only when the set of shown icons changes.
local function layoutIcons(t)
  local yards = DB.plateDistance ~= false
  local key = yards and "yd" or ""
  for _, k in ipairs(ICON_KEYS) do if t.icons[k].zone then key = key .. k end end
  if t.markKey then key = key .. "|" .. t.markKey end
  if key == t.layout then return end
  t.layout = key
  t.bar:SetShown(yards)
  t.text:SetShown(yards)
  local markWidth = t.markKey and (t.px + 4) or 0
  local x = markWidth + (yards and 7 + TEXT_W or 0)
  t.bar:ClearAllPoints()
  t.bar:SetPoint("LEFT", t.frame, "LEFT", markWidth, 0)
  for _, k in ipairs(ICON_KEYS) do
    local ic = t.icons[k]
    if ic.zone then
      ic.edge:ClearAllPoints()
      ic.edge:SetPoint("LEFT", t.frame, "LEFT", x, 0)
      x = x + t.px + ICON_GAP
    end
  end
  -- With only a warning border enabled, reserve a transparent anchor for it.
  -- No empty black box when a particular enemy has no visible mark or icon.
  t.frame:SetWidth(x > 0 and x or TEXT_W)
  t.back:ClearAllPoints()
  t.back:SetPoint("TOPLEFT", t.frame, "TOPLEFT", -2, 0)
  t.back:SetPoint("BOTTOMRIGHT", t.frame, "BOTTOMRIGHT", 1, 0)
  t.back:SetAlpha(x > 0 and 1 or 0)
end

local function showTag(t, visible)
  visible = visible and true or false
  if t.fShown == visible then return end
  t.fShown = visible
  if visible then t.frame:Show() else t.frame:Hide() end
end

-- zone "green" / "red" (reach), or nil = hide. Same hold as the yard colour, so a rung edge doesn't flicker.
-- Body-pull ring: nil / "safe" = none, "maybe" = thin dim frame, "pull" = thick frame (pulses in the driver when Animations is on).
-- How bright the body-pull frame is, from the level difference (owner 22.11): grey-ish low mobs dim, your level
-- medium, higher mobs brighter and thicker. Skull mobs count as +10.
function FR.RingStrength(diff)
  return math.max(0.3, math.min(1, 0.65 + 0.07 * (diff or 0)))
end
-- The four strips around the box. Anchors, colour, alpha and visibility are set only when they change.
local function drawRing(t, show, w, a, cr, cg, cb)
  if show and t.ringW ~= w then   -- re-anchor only when the width changes; corners follow the box by themselves
    t.ringW = w
    local top, bottom, left, right = t.ring[1], t.ring[2], t.ring[3], t.ring[4]
    for _, e in ipairs(t.ring) do e:ClearAllPoints() end
    top:SetPoint("BOTTOMLEFT", t.back, "TOPLEFT", -w, 0);        top:SetPoint("TOPRIGHT", t.back, "TOPRIGHT", w, w)
    bottom:SetPoint("TOPLEFT", t.back, "BOTTOMLEFT", -w, 0);     bottom:SetPoint("BOTTOMRIGHT", t.back, "BOTTOMRIGHT", w, -w)
    left:SetPoint("TOPRIGHT", t.back, "TOPLEFT", 0, 0);          left:SetPoint("BOTTOMLEFT", t.back, "BOTTOMLEFT", -w, 0)
    right:SetPoint("TOPLEFT", t.back, "TOPRIGHT", 0, 0);         right:SetPoint("BOTTOMRIGHT", t.back, "BOTTOMRIGHT", w, 0)
  end
  if show and (t.ringR ~= cr or t.ringG ~= cg or t.ringB ~= cb) then
    t.ringR, t.ringG, t.ringB = cr, cg, cb
    for _, e in ipairs(t.ring) do e:SetVertexColor(cr, cg, cb) end
  end
  if show ~= t.ringShown then t.ringShown = show; for _, e in ipairs(t.ring) do e:SetShown(show) end end
  if show and a ~= t.ringA then t.ringA = a; for _, e in ipairs(t.ring) do e:SetAlpha(a) end end
end
local function ringAlpha(t, a) t.ringA = nil; for _, e in ipairs(t.ring) do e:SetAlpha(a) end end   -- the pulse

local function setRing(t, zone, now, diff)
  local r = t.ringState or {}
  t.ringStrength = FR.RingStrength(diff)
  t.ringState = r
  if zone ~= "maybe" and zone ~= "pull" then zone = "safe" end
  FR.StepZone(r, zone == "pull" and "red" or zone, now)   -- same hold as the colours: pull is instant, leaving waits
  local show = r.zone == "maybe" or r.zone == "red"
  local w = (r.zone == "red" and 2 or 1) + ((diff or 0) >= 3 and 1 or 0)   -- 3+ levels above you: one px thicker
  drawRing(t, show, w, (r.zone == "maybe" and 0.6 or 1) * t.ringStrength, 1, 0.15, 0.12)
  t.ringPulse = r.zone == "red"
end

-- In combat (owner 23.11) the Arcane Explosion icon becomes the frame: green = inside AE, yellow = in its last
-- AE_EDGE yards (about to leave), no frame = outside.
FR.AE_EDGE = 2
function FR.AeFrameZone(yd)
  if yd <= FR.AE - FR.AE_EDGE then return "green" elseif yd <= FR.AE then return "yellow" end
end
local function setAeRing(t, zone, now)
  local r = t.ringState or {}
  t.ringState = r
  FR.StepZone(r, zone or "safe", now)
  t.ringPulse = false
  if r.zone == "green" then drawRing(t, true, 2, 1, 0.25, 1, 0.35)
  elseif r.zone == "yellow" then drawRing(t, true, 2, 1, 1, 0.85, 0.1)
  else drawRing(t, false) end
end

-- Ring only for mobs nobody has pulled yet that attack on sight; any secret or unknown value hides it.
local function pullZone(unit, yd, low, myLevel)
  if DB.showPull == false or not myLevel then return nil end
  local ok, c = pcall(UnitAffectingCombat, unit)
  if not ok or isSecret(c) or c ~= false then return nil end   -- already pulled (or unknown): no frame
  local ok2, pl = pcall(UnitIsPlayer, unit)
  if not ok2 or isSecret(pl) or pl then return nil end         -- mobs only
  local ok3, r = pcall(UnitReaction, unit, "player")
  local ok4, lvl = pcall(UnitLevel, unit)
  if not ok3 or not ok4 or isSecret(r) or isSecret(lvl) then return nil end
  if type(r) ~= "number" or r > 3 or type(lvl) ~= "number" then return nil end   -- 4 = neutral: never body-pulls
  return FR.AggroZone(FR.AggroRadius(lvl, myLevel), yd, low), lvl < 0 and 10 or lvl - myLevel
end

local ICON_TINT = { green = { 0.3, 1, 0.35 }, red = { 1, 0.25, 0.2 }, yellow = { 1, 0.85, 0.2 } }

local function setIcon(t, key, zone, now)
  local ic = t.icons[key]
  if not zone then
    ic.zone, ic.pending = nil, nil
    if ic.drawn ~= false then ic.drawn = false; ic.edge:Hide(); ic.tex:Hide() end
    return
  end
  FR.StepZone(ic, zone, now)
  if ic.drawn == ic.zone then return end   -- already drawn like this: no UI calls
  ic.drawn = ic.zone
  -- the icon itself turns green / red (owner 22.11); the edge texture stays hidden and only anchors the layout
  local c = ICON_TINT[ic.zone] or ICON_TINT.green
  ic.tex:SetDesaturated(true)
  ic.tex:SetVertexColor(c[1], c[2], c[3])
  ic.edge:Hide(); ic.tex:Show()
end

-- Mob type mark (owner 24.11, variant B): C = caster - it won't run into your Arcane Explosion, pull it round a
-- corner; M = melee (off by default: archers count as warriors in the game, so they get M too). Mobs only come as
-- warrior, paladin, rogue or mage; the other caster classes are for enemy players. Paladins fight in melee and do
-- run into your AE, and a healer paladin can't be told apart, so paladins are M.
-- The class the game gives the mob first, then its power: mana = caster, rage / energy = melee. Secret or unknown: none.
local CASTER_CLASS = { MAGE = true, PRIEST = true, WARLOCK = true, SHAMAN = true, DRUID = true }
local MELEE_CLASS = { WARRIOR = true, ROGUE = true, PALADIN = true }
function FR.MobKind(unit)
  local ok, _, cls = pcall(UnitClass, unit)
  if ok and type(cls) == "string" and not isSecret(cls) then
    if CASTER_CLASS[cls] then return "caster" end
    if MELEE_CLASS[cls] then return "melee" end
  end
  if not UnitPowerType then return false end
  local okP, p = pcall(UnitPowerType, unit)
  if okP and type(p) == "number" and not isSecret(p) then
    if p == 0 and UnitPowerMax then
      local okM, m = pcall(UnitPowerMax, unit, 0)
      if okM and type(m) == "number" and not isSecret(m) and m > 0 then return "caster" end
    elseif p == 1 or p == 3 then return "melee" end
  end
  return false
end
local MARK = { caster = { "C", 0.29, 0.64, 1 }, melee = { "M", 1, 0.6, 0.18 } }
local function setMark(t, kind)
  local key = (kind == "caster" and DB.markCaster ~= false or kind == "melee" and DB.markMelee ~= false) and kind or false
  if key == t.markKey then return end   -- drawn only when it changes
  t.markKey, t.layout = key, nil        -- the box re-hugs its contents on the next layout
  if not key then
    if t.mark then t.mark.bg:Hide(); t.mark.txt:Hide() end
    return
  end
  local m = t.mark
  if not m then   -- a round badge just left of the black box, outside the frames
    m = { bg = t.frame:CreateTexture(nil, "OVERLAY"), txt = t.frame:CreateFontString(nil, "OVERLAY") }
    m.bg:SetTexture(CIRCLE)   -- round, like the panel's dots
    m.bg:SetPoint("RIGHT", t.bar, "LEFT", -3, 0)
    m.txt:SetPoint("CENTER", m.bg, "CENTER", 0, 0)
    m.txt:SetTextColor(0.05, 0.06, 0.09)
    t.mark = m
    sizeTag(t)
  end
  local c = MARK[key]
  m.bg:SetVertexColor(c[2], c[3], c[4])
  m.txt:SetText(c[1])
  m.bg:Show(); m.txt:Show()
end

local function placeTag(t, plate)
  t.frame:ClearAllPoints()
  -- owner 24.11: above or below the nameplate (the slider moves it from that edge), or centred as before
  local a = DB.plateAnchor or "above"
  if a == "above" then t.frame:SetPoint("BOTTOM", plate, "TOP", DB.plateX, DB.plateEdgeY or 0)
  elseif a == "below" then t.frame:SetPoint("TOP", plate, "BOTTOM", DB.plateX, DB.plateEdgeY or 0)
  else t.frame:SetPoint("CENTER", plate, "CENTER", DB.plateX, DB.plateY) end
end

local function hostile(unit)
  local ok, e = pcall(UnitExists, unit)
  if not ok or isSecret(e) or not e then return false end
  local ok2, a = pcall(UnitCanAttack, "player", unit)
  if not ok2 or isSecret(a) or not a then return false end
  local ok3, d = pcall(UnitIsDead, unit)
  return ok3 and not isSecret(d) and not d
end

-- In combat with me: on the threat table or targeting me. Secret answers count as yes (better a dot too many).
local function fightingMe(unit)
  local ok, c = pcall(UnitAffectingCombat, unit)
  if not ok or isSecret(c) then return true end
  if not c then return false end
  local ok2, threat = pcall(UnitThreatSituation, "player", unit)
  if not ok2 or isSecret(threat) or threat ~= nil then return true end
  local ok3, me = pcall(UnitIsUnit, unit .. "target", "player")
  return not ok3 or isSecret(me) or me == true
end

------------------------------------------------------------------ centre panel
local panel = CreateFrame("Frame", "MageAoERadarPanel", UIParent)
panel:Hide()   -- saved visibility is applied on ADDON_LOADED
local LEFT = FR.isMage and 62 or 8   -- the Nova / Cone icons take the left 62 px (mages only)
panel:SetSize(LEFT + 178, 46)   -- track long enough to show movement, room for the numbers under it (owner 22.11)
panel:SetFrameStrata("HIGH")   -- above EllesmereUI's action bars
panel:SetMovable(true)
panel:SetClampedToScreen(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", panel.StartMoving)
panel:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local p, _, rp, x, y = self:GetPoint()
  DB.point = { p, rp, x, y }
end)

-- Resize keeping the panel's centre where it is (offsets are in the frame's own scale).
local function setScale(s)
  s = math.max(0.6, math.min(3, s))
  local s0, cx, cy = panel:GetScale(), panel:GetCenter()
  panel:SetScale(s)
  DB.scale = s
  if cx then
    panel:ClearAllPoints()
    panel:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * s0 / s, cy * s0 / s)
    local p, _, rp, x, y = panel:GetPoint()
    DB.point = { p, rp, x, y }
  end
end
panel:SetScript("OnMouseWheel", function(_, delta) setScale(DB.scale + delta * 0.1) end)

local function setLocked(locked)
  DB.locked = locked
  panel:EnableMouse(not locked)
  panel:EnableMouseWheel(not locked)
end
local bg = panel:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetTexture(WHITE)
bg:SetVertexColor(0.05, 0.06, 0.09, 0.82)

local icons = {}
local function makeIcon(spellId, x)
  local f = CreateFrame("Frame", nil, panel)
  f:SetSize(26, 26)
  f:SetPoint("LEFT", panel, "LEFT", x, 0)
  local tex = f:CreateTexture(nil, "ARTWORK")
  tex:SetAllPoints()
  tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  tex:SetTexture(C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellId) or 134400)
  local cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
  cd:SetAllPoints()
  cd:SetDrawEdge(false)
  cd:SetHideCountdownNumbers(false)
  icons[#icons + 1] = { id = spellId, cd = cd, tex = tex, frame = f }
end
if FR.isMage then
  makeIcon(122, 3)    -- Frost Nova
  makeIcon(120, 31)   -- Cone of Cold
end
FR.cdIcons = icons   -- read by tools/ui_test.lua

local dist = panel:CreateFontString(nil, "OVERLAY")
dist:SetFont(FONT, 15, "OUTLINE")
dist:SetPoint("TOPLEFT", panel, "TOPLEFT", LEFT, -3)
local distPulse = pulse(dist)

local aeLabel = panel:CreateFontString(nil, "OVERLAY")
aeLabel:SetFont(FONT, 11, "OUTLINE")
aeLabel:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -4, -5)
aeLabel:SetText("魔爆可命中")
local aeCount = panel:CreateFontString(nil, "OVERLAY")
aeCount:SetFont(FONT, 13, "OUTLINE")
aeCount:SetPoint("RIGHT", aeLabel, "LEFT", -3, 0)
local aeFlash = aeCount:CreateAnimationGroup()
do
  local a = aeFlash:CreateAnimation("Alpha")
  a:SetFromAlpha(0.2); a:SetToAlpha(1); a:SetDuration(0.25)
end

if not FR.isMage then aeLabel:Hide(); aeCount:Hide() end   -- AE HITS: mages only
local display = {}
local TRACK_X, TRACK_W, TRACK_Y = LEFT, 172, 18
local track = panel:CreateTexture(nil, "ARTWORK")
track:SetTexture(WHITE)
track:SetVertexColor(0, 0, 0, 0)   -- invisible anchor: the visible bar is the pieces below
track:SetSize(TRACK_W, 3)
track:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", TRACK_X, TRACK_Y)
-- Arcane Explosion bar at the bottom: share of the fighting mobs inside 10 yd; lights up when all of them are in.
-- Its width glides in the driver, so it slides instead of jumping (owner 22.11).
local aeBack = panel:CreateTexture(nil, "ARTWORK")
aeBack:SetTexture(WHITE)
aeBack:SetVertexColor(1, 1, 1, 0.12)
aeBack:SetSize(TRACK_W, 2)
aeBack:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", TRACK_X, 3)
if not FR.isMage then aeBack:Hide() end
local aeFill = panel:CreateTexture(nil, "OVERLAY")
aeFill:SetTexture(WHITE)
aeFill:SetHeight(2)
aeFill:SetPoint("LEFT", aeBack, "LEFT", 0, 0)
aeFill:Hide()
aeFill.target, aeFill.shownW = 0, 0
local function setAEBar(inAE, total)
  aeFill.target = (total == 0 or inAE == 0) and 0 or TRACK_W * inAE / total
  local full = inAE > 0 and inAE == total
  if full ~= aeFill.full then
    aeFill.full = full
    if full then aeFill:SetVertexColor(0.85, 0.45, 1, 1)   -- everyone is in: arcane glow
    else aeFill:SetVertexColor(1, 0.82, 0.1, 0.6) end
  end
end
local function glideAEBar(k)
  if aeFill.shownW == aeFill.target then return end   -- settled: nothing to draw
  aeFill.shownW = lerp(aeFill.shownW, aeFill.target, k)
  if math.abs(aeFill.shownW - aeFill.target) < 0.05 then aeFill.shownW = aeFill.target end
  if aeFill.shownW < 0.5 then aeFill:Hide() else aeFill:SetWidth(aeFill.shownW); aeFill:Show() end
end
FR.aeFill, FR.SetAEBar, FR.GlideAEBar = aeFill, setAEBar, glideAEBar   -- read by tools/ui_test.lua

-- Track scale (variant B, owner 22.11): 0-5 yd every mob hits you (12 %), 5-BIG yd big mobs may hit (10 %), BIG-10 yd
-- the place to stand them - Arcane Explosion hits, they can't (22 %), 10-20 yd (24 %), 20-40 yd squeezed (32 %).
local SCALE   -- rebuilt by layoutTrack() from the "Big mobs hit from" setting
local function trackX(yd)
  yd = math.max(0, math.min(yd, TRACK_YD))
  for i = 2, #SCALE do
    local a, b = SCALE[i - 1], SCALE[i]
    if yd <= b[1] then return TRACK_W * (a[2] + (b[2] - a[2]) * (yd - a[1]) / (b[1] - a[1])) end
  end
  return TRACK_W
end
FR.TrackX = trackX   -- read by tools/ui_test.lua

local function newPiece(r, g, b)
  local z = panel:CreateTexture(nil, "ARTWORK")
  z:SetTexture(WHITE)
  z:SetVertexColor(r, g, b, 1)
  z:SetHeight(3)
  return z
end
local pMelee, pBig = newPiece(0.36, 0.11, 0.12), newPiece(0.42, 0.24, 0.07)
local pAE, pFar = newPiece(0.38, 0.2, 0.6), newPiece(0.17, 0.19, 0.24)
if not FR.isMage then pAE:SetVertexColor(0.17, 0.19, 0.24) end   -- the purple "stand here for Arcane Explosion" piece
local function newMark(r, g, b)
  local m = panel:CreateTexture(nil, "OVERLAY")
  m:SetTexture(WHITE)
  m:SetVertexColor(r, g, b, 0.9)
  m:SetSize(2, 9)
  return m
end
local mWand, mFire = newMark(0.8, 0.65, 0.4), newMark(1, 0.5, 0.15)
local NUMBERS = { 5, 10, 20, 30, 35 }
local labels = {}
for i, n in ipairs(NUMBERS) do
  local l = panel:CreateFontString(nil, "OVERLAY")
  l:SetFont(FONT, 7, "OUTLINE")
  l:SetTextColor(0.6, 0.64, 0.7)
  l:SetText(n)
  labels[i] = l
end

-- Places the pieces, marks and numbers (load, and when the "Big mobs hit from" / "Numbers" settings change).
function FR.LayoutTrack()
  local big = math.max(5.5, math.min(9, DB and DB.bigMelee or 7))
  SCALE = { { 0, 0 }, { TRACK_YD, 1 } }   -- one to one with the distance (owner 22.11)
  local function place(z, from, to)
    z:ClearAllPoints()
    z:SetWidth(math.max(1, trackX(to) - trackX(from) - 1))
    z:SetPoint("LEFT", track, "LEFT", trackX(from), 0)
  end
  place(pMelee, 0, FR.MELEE); place(pBig, FR.MELEE, big); place(pAE, big, FR.AE); place(pFar, FR.AE, TRACK_YD)
  mWand:ClearAllPoints(); mWand:SetPoint("CENTER", track, "LEFT", trackX(30), 0)
  mFire:ClearAllPoints(); mFire:SetPoint("CENTER", track, "LEFT", trackX(35), 0)
  local visible = display.track == true
  for _, z in ipairs({ pMelee, pBig, pAE, pFar, mWand }) do z:SetShown(visible) end
  mFire:SetShown(visible and FR.isMage)
  local show = visible and DB.trackNumbers ~= false
  for i, n in ipairs(NUMBERS) do
    labels[i]:ClearAllPoints()
    labels[i]:SetPoint("TOP", track, "BOTTOMLEFT", trackX(n), -5)   -- below the wand / Fireball marks
    labels[i]:SetShown(show)
  end
end
FR.LayoutTrack()

-- Panel dots: one per mob (owner = its nameplate tag, or a test mob), so a dot never jumps to another mob when the
-- list changes (auditor 22.11). Dots that lose their mob go back to a pool.
local liveDots, freeDots, pollId = {}, {}, 0
FR.liveDots, FR.freeDots = liveDots, freeDots   -- read by tools/ui_test.lua
-- target: where the dot runs to. Inside the game's step "beyond low, within yd": a mob that just came a step closer
-- runs on toward low (a quarter of the step in from it, not onto the edge), one that stepped away toward yd,
-- a still one sits in the middle.
local function dotTarget(d, yd, low)
  if yd >= FR.FAR then return FR.FAR end
  if low >= yd then return yd end   -- exact distance (or a test mob)
  if d.rung and yd < d.rung then d.dir = -1 elseif d.rung and yd > d.rung then d.dir = 1 end
  d.rung = yd
  if d.dir == -1 then return low + (yd - low) * 0.25 elseif d.dir == 1 then return yd - (yd - low) * 0.25 end
  return (low + yd) / 2
end
FR.DotTarget = dotTarget   -- read by tools/ui_test.lua

local function feedDot(owner, yd, low, now)
  local d = owner.dot
  if not d then
    d = table.remove(freeDots) or { tex = panel:CreateTexture(nil, "OVERLAY") }
    d.tex:SetTexture(CIRCLE)
    d.tex:SetSize(6, 6)
    newEntity(d)
    d.owner, d.fresh, owner.dot = owner, true, d
    d.rung, d.dir = nil, nil
  end
  local est = dotTarget(d, yd, low)
  if d.fresh then   -- a new mob starts where it is, no slide in from the far end
    d.fresh, d.zone, d.dir = false, nil, nil
    d.yd, d.shownYd = est, est
    FR.StepZone(d, FR.Zone(est), now)
    d.r, d.g, d.b = unpack(FR.COLORS[d.zone])
  else
    setYards(d, est, now)
  end
  d.seen = pollId
  if not d.listed then d.listed = true; liveDots[#liveDots + 1] = d end   -- listed once, not once per poll
end
local function dropStaleDots()
  for i = #liveDots, 1, -1 do
    local d = liveDots[i]
    if d.seen ~= pollId then
      d.tex:Hide(); d.shown = false
      if d.owner and d.owner.dot == d then d.owner.dot = nil end
      d.owner, d.listed = nil, false
      freeDots[#freeDots + 1] = d
      table.remove(liveDots, i)
    end
  end
end

local function updateCooldowns()
  if not display.cooldowns then return end
  for _, ic in ipairs(icons) do
    if ic.visible then
      -- the highest known rank's id (lookup by name), falling back to rank 1
      local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(FR.spellName(ic.id) or ic.id)
      local id = type(info) == "table" and not isSecret(info.spellID) and info.spellID or ic.id
      if C_Spell.GetSpellCooldownDuration and ic.cd.SetCooldownFromDurationObject then
        local ok, dur = pcall(C_Spell.GetSpellCooldownDuration, id, true)   -- true = ignore the global cooldown
        if ok and dur then ic.cd:SetCooldownFromDurationObject(dur) end   -- accepts secret cooldowns
      else
        local ok, c = pcall(C_Spell.GetSpellCooldown, id)
        if ok and type(c) == "table" and not isSecret(c.startTime) and not isSecret(c.duration) and c.duration > 1.5 then
          ic.cd:SetCooldown(c.startTime, c.duration)
        end
      end
    end
  end
end

------------------------------------------------------------------ the loop
local pollLeft, lastAe, lastSound, lastBeep = 0, -1, -10, -10
local perf   -- /radar perf: { pollMs, polls, frameMs, frames, calls0, t0 } while measuring
local hasWand, knowsFireball, knowsAE = false, false, false

-- Each display has a saved master switch. Its child preferences stay intact.
-- Reflow the remaining widgets instead of leaving an invisible mouse target.
function FR.ApplyDisplay()
  if not DB then return end
  local master = DB.showPanel == true
  local mage = master and FR.isMage
  display.nearest = master and DB.showNearest ~= false
  display.track = master and DB.showTrack ~= false
  display.dots = display.track and DB.trackDots ~= false
  display.count = mage and DB.showCount ~= false
  display.meter = mage and DB.showMeter ~= false
  local x = 3
  for _, ic in ipairs(icons) do
    ic.visible = mage and DB[ic.id == 122 and "showNova" or "showCone"] ~= false
    ic.frame:SetShown(ic.visible)
    if ic.visible then
      ic.frame:ClearAllPoints()
      ic.frame:SetPoint("LEFT", panel, "LEFT", x, 0)
      x = x + 28
    end
  end
  display.cooldowns = x > 3
  local heading = display.nearest or display.count
  local column = heading or display.track or display.meter
  local enabled = display.cooldowns or column
  local left = display.cooldowns and x + 3 or 8
  local textW = (display.nearest and 60 or 0) + (display.count and 98 or 0)
  local width = column and ((display.track or display.meter) and TRACK_W or textW) or 0
  local height = (heading and 20 or 0) + (display.track and (DB.trackNumbers ~= false and 21 or 12) or 0)
    + (display.meter and 5 or 0)
  height = math.max(display.cooldowns and 32 or 14, height + 4)
  panel:SetSize(left + width + (column and 6 or 0), height)
  dist:ClearAllPoints()
  dist:SetPoint("TOPLEFT", panel, "TOPLEFT", left, -3)
  dist:SetShown(display.nearest)
  aeLabel:SetShown(display.count)
  aeCount:SetShown(display.count)
  track:ClearAllPoints()
  track:SetPoint("TOPLEFT", panel, "TOPLEFT", left, heading and -25 or -6)
  aeBack:ClearAllPoints()
  aeBack:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", left, 3)
  aeBack:SetShown(display.meter)
  if not display.meter then
    aeFill.target, aeFill.shownW = 0, 0
    aeFill:Hide()
  end
  FR.LayoutTrack()
  if not display.dots then pollId = pollId + 1; dropStaleDots() end
  display.panel = enabled
  display.plates = DB.showPlates ~= false
  display.scan = display.plates or column or DB.sound or (FR.isMage and DB.radarBeep)
  if not display.plates then
    for _, t in pairs(tags) do showTag(t, false) end
  end
  if not enabled then
    testMobs, FR.quietTest = nil, nil
    if FR.optionsWindow then FR.optionsWindow.startedTest = nil end
  end
  if enabled then panel:Show() else panel:Hide() end
  lastAe, pollLeft = -1, 0
  updateCooldowns()
end

function FR.PanelVisible() return display.panel == true end

local function known(id)
  if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
  return IsSpellKnown and IsSpellKnown(id)
end

local function refreshSpells()
  local id = GetInventoryItemID("player", INVSLOT_RANGED or 18)
  -- class 2 = weapon, subclass 19 = wand (the ranged slot also holds bows and guns)
  local classID, subID
  if id then classID, subID = select(6, C_Item.GetItemInfoInstant(id)) end
  hasWand = classID == 2 and subID == 19 and known(5019)
  -- rank 1, or the highest rank found by name (in case lower ranks drop off the spellbook)
  local info = C_Spell.GetSpellInfo(FR.spellName(133) or 133)
  local top = type(info) == "table" and not isSecret(info.spellID) and info.spellID
  knowsFireball = known(133) or (top and known(top)) or false
  local ae = C_Spell.GetSpellInfo(FR.spellName(1449) or 1449)
  local aeTop = type(ae) == "table" and not isSecret(ae.spellID) and ae.spellID
  knowsAE = known(1449) or (aeTop and known(aeTop)) or false
  for _, t in pairs(tags) do
    t.icons.wand.tex:SetTexture(C_Spell.GetSpellTexture(5019) or 135139)
    t.icons.fire.tex:SetTexture(C_Spell.GetSpellTexture(133) or 135812)
    t.icons.ae.tex:SetTexture(C_Spell.GetSpellTexture(1449) or 136116)
    for _, ic in pairs(t.icons) do ic.drawn = nil end   -- new textures: tint them again on the next poll
  end
end

local function reachZone(v) if v == nil then return nil end return v and "green" or "red" end

local mobs = {}   -- this poll's list for the panel: { yd = n }
local edgeBuf = {}   -- reused list of range answers for the position filter

local lastPx, lastPy
local function poll(now)
  wipe(mobs)
  if not display.scan then return false end
  pollId = pollId + 1
  local inCombat = InCombatLockdown() or UnitAffectingCombat("player")
  local aeFrame = inCombat and FR.isMage and DB.aeFrame ~= false   -- in combat the AE icon becomes the green / yellow frame
  local hideRanged = inCombat and DB.combatHideRanged == true  -- optional: no wand / Fireball icons in combat
  local px, py
  if DB.precise ~= false then px, py = FR.PlayerPos() end   -- nil in dungeons: plain range steps then
  -- did we move since the last poll? (standing still, the filter has nothing new to learn)
  local moved = px and (not lastPx or math.abs(px - lastPx) + math.abs(py - lastPy) > 0.05)
  lastPx, lastPy = px, py
  local changed = moved or inCombat or testMobs ~= nil
  -- out of combat and standing still: full range rescans every 2.5 s instead of 1 s (edge flips still rescan at once)
  local speed = GetUnitSpeed and GetUnitSpeed("player")
  local idle = not inCombat and not moved and type(speed) == "number" and not isSecret(speed) and speed == 0
  local myLevel = (UnitEffectiveLevel or UnitLevel)("player")
  if isSecret(myLevel) or type(myLevel) ~= "number" then myLevel = nil end
  for unit, t in pairs(active) do
    if hostile(unit) then
      -- asked once per mob; a secret / unknown answer (false) stays until the plate goes to another mob
      if display.plates then
        if t.kind == nil then t.kind = FR.MobKind(unit) end
        setMark(t, t.kind)
      end
      t.rs = t.rs or {}
      local yd, exact, low = FR.TrackRange(unit, t.rs, now, edgeBuf, idle)   -- only the two edge checks most polls
      if yd ~= t.lastYd then changed = true; t.lastYd = yd end
      -- finer distance from the range answers + our own movement (Filter.lua); the steps stay for icons / frame
      local show = yd
      if px and not exact and yd < FR.FAR then
        local stepped = t.pfYd ~= yd or t.pfLow ~= low
        -- 5 times a second at most, and only when there is something new: we moved, or the mob's step changed
        if not t.pf or ((moved or stepped) and now - (t.pfT or 0) >= 0.2) then
          t.pf = t.pf or FR.NewFilter()
          -- a mob that stepped a range step closer (a charge) restarts the guesses inside its new step, so they keep up
          if t.pfYd and yd < t.pfYd then t.pf.n = 0 end
          local dt = t.pfT and math.min(2, now - t.pfT) or POLL
          t.pfYd, t.pfLow, t.pfT = yd, low, now
          local c = FR.FilterStep(t.pf, px, py, dt, edgeBuf, low + FR.REACH, yd + FR.REACH)
          t.pfShow = math.max(low, math.min(yd, c - FR.REACH))   -- never outside what the game confirmed
        end
        show = t.pfShow and math.max(low, math.min(yd, t.pfShow)) or yd
      end
      t.estYd = show
      if display.plates then
        setYards(t, show, now)
        setIcon(t, "wand", not hideRanged and hasWand and DB.showWand ~= false and reachZone(FR.InReach(unit, 5019, 30, yd, low)) or nil, now)
        setIcon(t, "fire", not hideRanged and FR.isMage and knowsFireball and DB.showFire ~= false and reachZone(FR.InReach(unit, 133, 35, yd, low)) or nil, now)
        -- Arcane Explosion is centred on you: no range of its own to ask, so only the ladder decides (10-yd rung)
        setIcon(t, "ae", not aeFrame and FR.isMage and knowsAE and DB.showAE ~= false and reachZone(show <= FR.AE) or nil, now)   -- same rule as AE HITS
        layoutIcons(t)
        if aeFrame then
          setAeRing(t, knowsAE and FR.AeFrameZone(show) or nil, now)
        else
          local pz, diff = pullZone(unit, yd, low, myLevel)
          setRing(t, pz, now, diff)
        end
        showTag(t, t.layout ~= "" or t.ringShown)
      end
      -- in combat: mobs fighting me; out of combat: every hostile plate, to plan the pull
      if not inCombat or fightingMe(unit) then
        mobs[#mobs + 1] = show
        if display.dots and not testMobs then feedDot(t, show, show ~= yd and show or low, now) end
      end
    else
      if t.fShown ~= false then t.fShown = false; t.frame:Hide() end
    end
  end
  if testMobs and FR.quietTest and inCombat then testMobs = nil end   -- the settings window's test stops when a fight starts
  if testMobs then
    wipe(mobs)
    for _, m in ipairs(testMobs) do
      m.yd = m.yd + m.v * POLL
      if m.yd <= 2 or m.yd >= 34 then m.v = -m.v end
      mobs[#mobs + 1] = m.yd
      if display.dots then feedDot(m, m.yd, m.yd, now) end
    end
  end
  dropStaleDots()
  table.sort(mobs)
  local ae = 0
  for _, yd in ipairs(mobs) do
    if yd <= FR.AE then ae = ae + 1 end
  end
  if display.meter then setAEBar(ae, #mobs) end
  local near = panel.near or newEntity({ pulse = distPulse })
  panel.near = near
  -- the nearest mob turning red = something reached melee: one sound, at most once a second (edge strafing)
  -- in combat only (or /radar test): out of combat every hostile plate counts, critters too
  if setYards(near, mobs[1] or FR.FAR, now) and near.zone == "melee" and DB.sound and (inCombat or (testMobs and not FR.quietTest))
      and now - lastSound >= 1 then
    lastSound = now
    FR.PlayAlert()
  end
  -- Radar (owner 22.11): guides you to the spot where every mob is inside Arcane Explosion and none can hit you.
  -- In combat only (or test mode outside the settings window).
  local state, gap = FR.RadarPlan(mobs)
  if DB.radarBeep and FR.isMage and state and (inCombat or (testMobs and not FR.quietTest)) and now - lastBeep >= gap then
    lastBeep = now
    FR.PlayBeep(state)
  end
  if display.count and ae ~= lastAe then   -- AE HITS: mages only
    lastAe = ae
    aeCount:SetText(ae > 0 and ae or "")
    aeLabel:SetTextColor(ae > 0 and 1 or 0.5, ae > 0 and 0.82 or 0.5, ae > 0 and 0.1 or 0.5)
    if ae > 0 and DB.animate then aeFlash:Play() end
  end
  return changed
end

function FR.Repoll() pollLeft = 0 end   -- a setting changed: redraw on the next frame

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, dt)
  if not display.scan then return end
  local now = GetTime()
  local t0f = perf and debugprofilestop and debugprofilestop()
  pollLeft = pollLeft - dt
  if pollLeft <= 0 then
    local t0 = perf and debugprofilestop and debugprofilestop()
    -- adaptive: 10 polls a second while anything moves or you fight, 4 when everything stands still
    pollLeft = poll(now) and POLL or 0.25
    if t0 then perf.pollMs, perf.polls = perf.pollMs + debugprofilestop() - t0, perf.polls + 1 end
  end
  local k = 1 - math.exp(-dt * SMOOTH)
  local beat = 0.55 + 0.45 * math.sin(now * 6)
  -- per frame only what changed (owner 23.11, performance): text when the whole yard number changes, colours
  -- when they move by more than a 1/64 step, dots when they move half a pixel
  for _, t in pairs(active) do if t.fShown then   -- hidden tags (friendly / dead) need no drawing
    if t.ringPulse and DB.animate then ringAlpha(t, beat * (t.ringStrength or 1)) end
    glide(t, k)
    local ck = colourKey(t)
    if ck ~= t.ck then t.ck = ck; t.bar:SetVertexColor(t.r, t.g, t.b); t.text:SetTextColor(t.r, t.g, t.b) end
    local nY = yardNumber(t)
    if nY ~= t.nY then t.nY = nY; t.text:SetText(yardText(t)) end
  end end
  local kDot = 1 - math.exp(-dt * SMOOTH_DOT)
  if display.meter then glideAEBar(kDot) end
  for _, d in ipairs(liveDots) do
    local gap = d.yd - d.shownYd   -- run at a steady speed, like the mob itself; colour still fades
    local step = math.max(DOT_SPEED, math.abs(gap) * 3) * dt   -- catch up faster when far behind (charging mobs)
    d.shownYd = d.shownYd + math.max(-step, math.min(step, gap))
    local c = FR.COLORS[d.zone or "far"]
    d.r, d.g, d.b = lerp(d.r, c[1], kDot), lerp(d.g, c[2], kDot), lerp(d.b, c[3], kDot)
    local ck = colourKey(d)
    if ck ~= d.ck then d.ck = ck; d.tex:SetVertexColor(d.r, d.g, d.b) end
    local x = trackX(d.shownYd)
    if not d.x or math.abs(x - d.x) >= 0.5 then d.x = x; d.tex:SetPoint("CENTER", track, "LEFT", x, 0) end
    if not d.shown then d.shown = true; d.tex:Show() end
  end
  local n = panel.near
  if n and display.nearest then
    glide(n, k)
    local ck = colourKey(n)
    if ck ~= n.ck then n.ck = ck; dist:SetTextColor(n.r, n.g, n.b) end
    local nY = #mobs > 0 and yardNumber(n) or -2
    if nY ~= n.nY then n.nY = nY; dist:SetText(nY == -2 and "" or yardText(n)) end
  end
  if perf and t0f then perf.frameMs, perf.frames = perf.frameMs + debugprofilestop() - t0f, perf.frames + 1 end
end)

------------------------------------------------------------------ preview (settings page): the real tag on a fake plate
FR.MakeTag, FR.PlaceTag, FR.RefreshSpells = getTag, placeTag, refreshSpells
-- One frame of a fake mob at ladder distance yd (within) / low (beyond), drawn exactly like a real tag.
function FR.PreviewTag(t, yd, low, now, dt, combat)
  if not display.plates then showTag(t, false); return end
  setYards(t, yd, now)
  setMark(t, "caster")   -- the preview's Defias Pillager is a caster
  local aeFrame = combat and FR.isMage and DB.aeFrame ~= false
  local hideRanged = combat and DB.combatHideRanged == true
  setIcon(t, "wand", not hideRanged and DB.showWand ~= false and reachZone(FR.InReach("none", 5019, 30, yd, low)) or nil, now)
  setIcon(t, "fire", not hideRanged and FR.isMage and DB.showFire ~= false and reachZone(FR.InReach("none", 133, 35, yd, low)) or nil, now)
  setIcon(t, "ae", not aeFrame and FR.isMage and DB.showAE ~= false and reachZone(FR.InReach("none", nil, FR.AE, yd, low)) or nil, now)
  layoutIcons(t)
  if aeFrame then
    setAeRing(t, FR.AeFrameZone(yd), now)
  else
    -- a calm mob 5 levels below you: radius between the 10 and 20 rungs, so all three frame states show
    setRing(t, not combat and DB.showPull ~= false and FR.AggroZone(FR.AggroRadius(55, 60), yd, low) or nil, now, -5)
  end
  if t.ringPulse and DB.animate then ringAlpha(t, (0.55 + 0.45 * math.sin(now * 6)) * (t.ringStrength or 1)) end
  glide(t, 1 - math.exp(-dt * SMOOTH))
  t.bar:SetVertexColor(t.r, t.g, t.b)
  t.text:SetTextColor(t.r, t.g, t.b)
  t.text:SetText(yardText(t))
  showTag(t, t.layout ~= "" or t.ringShown)
end

------------------------------------------------------------------ actions (slash commands and the settings page)
local function say(msg) print("|cff69ccf0法师雷达|r " .. msg) end
FR.say = say
FR.SetLocked = setLocked
FR.SetScale = setScale
-- melee warning sounds to choose from (SOUNDKIT name, fallback id)
-- (standard game sounds, all used by other addons on this client)
FR.SOUNDS = {
  { name = "团队警报", kit = "RAID_WARNING", id = 8959 },
  { name = "就位确认", kit = "READY_CHECK", id = 8960 },
  { name = "首领警报", kit = "RAID_BOSS_EMOTE_WARNING", id = 12197 },
  { name = "首领密语", kit = "UI_RAID_BOSS_WHISPER_WARNING", id = 37666 },
  { name = "地图标记", kit = "MAP_PING", id = 3175 },
  { name = "密语", kit = "TELL_MESSAGE", id = 3081 },
  { name = "组队邀请", kit = "IG_PLAYER_INVITE", id = 880 },
  { name = "任务完成", kit = "IG_QUEST_LIST_COMPLETE", id = 878 },
  { name = "史诗拾取", kit = "UI_EPICLOOT_TOAST", id = 31578 },
}
function FR.PlayAlert()
  local s = FR.SOUNDS[DB.soundChoice or 1] or FR.SOUNDS[1]
  PlaySound(SOUNDKIT and SOUNDKIT[s.kit] or s.id, "Master")
end
function FR.SetSound(on) DB.sound = on; if on then FR.PlayAlert() end end
function FR.PlaySound(i)   -- preview one sound from the list
  local s = FR.SOUNDS[i]
  if s then PlaySound(SOUNDKIT and SOUNDKIT[s.kit] or s.id, "Master") end
end
function FR.SetSoundChoice(i) DB.soundChoice = i; FR.PlaySound(i) end
function FR.NextSound()
  FR.SetSoundChoice((DB.soundChoice or 1) % #FR.SOUNDS + 1)
  return FR.SOUNDS[DB.soundChoice].name
end
function FR.SetAggroBase(v) DB.aggroBase = math.max(5, math.min(45, v)); FR.AGGRO_BASE = DB.aggroBase end
-- Radar plan for the mobs' distances (sorted, nearest first): state and seconds between sounds.
--   "danger"  someone is in melee (they hit you): fast clicks, step back
--   "gather"  not everyone is inside Arcane Explosion yet: slow clicks, faster as more of them come in
--   "perfect" all inside 10 yd and none in melee: a radar ping, press Arcane Explosion
--   nil       no mobs: silent
function FR.RadarPlan(list)
  local n = #list
  if n == 0 then return nil end
  if list[1] <= FR.MELEE then return "danger", 0.15 end
  local inside = 0
  for _, yd in ipairs(list) do if yd <= FR.AE then inside = inside + 1 end end
  if inside == n then return "perfect", 0.8 end
  return "gather", 1.4 - 0.9 * inside / n
end
-- clicks = the game's checkbox sound, the "perfect" ping = map ping; effects channel: quieter than Master
function FR.PlayBeep(state)
  if state == "perfect" then PlaySound(SOUNDKIT and SOUNDKIT.MAP_PING or 3175, "SFX")
  else PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856, "SFX") end
end
function FR.SetRadarBeep(on) DB.radarBeep = on; if on then FR.PlayBeep("perfect") end end
function FR.SetIconScale(v)
  DB.iconScale = math.max(1, math.min(2, v))
  for _, t in pairs(tags) do sizeTag(t) end
end
-- the tag height slider: offset from the chosen edge (above / below) or from the plate's centre
function FR.PlateY() if (DB.plateAnchor or "above") == "centre" then return DB.plateY end return DB.plateEdgeY or 0 end
function FR.SetPlateY(y)
  if (DB.plateAnchor or "above") == "centre" then DB.plateY = y else DB.plateEdgeY = y end
  for plate, t in pairs(tags) do placeTag(t, plate) end
end
FR.ANCHORS = { "above", "below", "centre" }
function FR.SetPlateAnchor(a)
  DB.plateAnchor = a
  for plate, t in pairs(tags) do placeTag(t, plate) end
end
function FR.ToggleTest()
  if not display.panel then return false end
  if testMobs then testMobs = nil else
    testMobs = {}
    for i = 1, 5 do testMobs[i] = { yd = 12 + i * 4, v = -(3 + i) } end
  end
  return testMobs ~= nil
end
function FR.TestOn() return testMobs ~= nil end
function FR.ResetPanel()
  DB.point, DB.scale = nil, 1.5
  panel:SetScale(1.5); panel:ClearAllPoints(); panel:SetPoint("CENTER", UIParent, "CENTER", 0, -170)
end

------------------------------------------------------------------ events
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("NAME_PLATE_UNIT_ADDED")
ev:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
ev:RegisterEvent("SPELLS_CHANGED")
ev:SetScript("OnEvent", function(_, event, a1)
  if event == "ADDON_LOADED" and a1 == "MageAoERadar" then
    MageAoERadarDB = MageAoERadarDB or {}
    DB = MageAoERadarDB
    FR.DB = DB
    if DB.showPanel == nil then DB.showPanel = false end
    DB.plateX, DB.plateY = DB.plateX or 0, DB.plateY or -28
    DB.scale = DB.scale or 1.5
    if (DB.defaultsV or 0) < 2 then DB.sound = false end   -- 1.4: the sound starts off (it used to start on)
    if (DB.defaultsV or 0) < 3 then   -- 1.6: tag lower, icons back to 100 % (old defaults only; own choices stay)
      if DB.plateY == -20 then DB.plateY = -28 end
      if DB.iconScale == 1.3 then DB.iconScale = 1 end
    end
    DB.defaultsV = 3
    DB.iconScale = DB.iconScale or 1
    FR.AGGRO_BASE = DB.aggroBase or FR.AGGRO_BASE
    for _, t in pairs(tags) do sizeTag(t) end   -- the preview tag was made before the settings loaded
    panel:SetScale(DB.scale)
    setLocked(DB.locked or false)   -- unlocked by default: drag with the left button, mouse wheel resizes
    local p = DB.point or { "CENTER", "CENTER", 0, -170 }   -- under the character, like the screenshot
    panel:ClearAllPoints()
    panel:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    FR.ApplyDisplay()
  elseif event == "PLAYER_LOGIN" then
    FR.Preload()
    updateCooldowns()
    refreshSpells()
  elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "SPELLS_CHANGED" then
    refreshSpells()
  elseif event == "SPELL_UPDATE_COOLDOWN" then
    updateCooldowns()
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    local plate = C_NamePlate.GetNamePlateForUnit(a1)
    if plate then
      local fresh = not tags[plate]
      local t = getTag(plate)
      if fresh then refreshSpells() end
      newEntity(t)       -- a recycled plate starts fresh, no glide from the previous mob
      for _, k in ipairs(ICON_KEYS) do setIcon(t, k, nil) end
      if t.dot then t.dot.fresh = true end
      t.pf, t.pfYd, t.pfT, t.pfShow = nil, nil, nil, nil   -- a reused plate is a new mob: forget the old position guesses
      t.rs, t.lastYd, t.kind = nil, nil, nil   -- and the old mob's range step and type
      pollLeft = 0                -- measure the new mob now, not after the idle wait
      t.ringState, t.ringPulse = nil, false
      for _, e in ipairs(t.ring) do e:Hide() end
      t.ringShown = false
      placeTag(t, plate)
      for u, old in pairs(active) do if old == t then active[u] = nil end end
      active[a1] = t
    end
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    local t = active[a1]
    if t then t.frame:Hide(); t.fShown = false; active[a1] = nil; pollLeft = 0 end   -- drop its dot / AE count now
  end
end)

-- One path for checkboxes and explicit commands, including repeated "off".
local groups = {
  panel = { "showPanel", "中央雷达面板" }, plates = { "showPlates", "姓名板标签" },
  scroll = { "comprehend", "卷轴解读" },
}
local scrollKeys = { comprehend = true, scrollButton = true, scrollNotice = true, scrollChat = true,
  comprehendTable = true, comprehendSound = true }
function FR.SetDisplay(key, on)
  if not DB then return end
  DB[key] = on and true or false
  if scrollKeys[key] then
    if FR.ApplyScrollVisibility then FR.ApplyScrollVisibility() end
  elseif key == "minimap" then
    FR.UpdateMinimap()
  else
    FR.ApplyDisplay()
  end
  if FR.RefreshOptions then FR.RefreshOptions() end
end
local function displayCommand(group, mode)
  local spec = groups[group]
  if not spec then say("请输入 /radar panel、plates 或 scroll，后接 on 或 off。"); return end
  local key = spec[1]
  if mode == "on" or mode == "off" then FR.SetDisplay(key, mode == "on")
  elseif mode and mode ~= "" and mode ~= "status" then say("/radar " .. group .. " on | off"); return end
  local extra = group == "panel" and DB.showPanel and not display.panel and "（全部子项已关闭）" or ""
  say(spec[2] .. (DB[key] ~= false and "已开启" or "已关闭") .. extra)
end

SLASH_MAGEAOERADAR1 = "/radar"
SLASH_MAGEAOERADAR2 = "/mar"
SLASH_MAGEAOERADAR3 = "/mad"   -- the old names' commands
SLASH_MAGEAOERADAR4 = "/fr"
SlashCmdList.MAGEAOERADAR = function(msg)
  local cmd, arg = strsplit(" ", strtrim(msg or ""):lower(), 2)
  arg = arg and strtrim(arg)
  if cmd == "on" or cmd == "off" then displayCommand(arg, cmd)
  elseif groups[cmd] then displayCommand(cmd, arg)
  elseif cmd == "unlock" then setLocked(false); say("拖动面板可移动，滚轮可缩放。输入 /radar lock 锁定。")
  elseif cmd == "lock" then setLocked(true); say("面板已锁定，鼠标点击可穿透。")
  elseif cmd == "sound" then
    FR.SetSound(not DB.sound)
    FR.ApplyDisplay()
    say("近战警报音已" .. (DB.sound and "开启" or "关闭"))
  elseif cmd == "scale" and tonumber(arg) then setScale(tonumber(arg))
  elseif cmd == "test" then
    if not display.panel then say("中央雷达面板已关闭，请先在 /radar 中开启面板和需要的子项。")
    elseif FR.ToggleTest() then say("测试已开启，5 个模拟敌人正向你靠近。仅测试面板，姓名板需要真实敌人。")
    else say("测试已关闭。") end
  elseif cmd == "plate" and arg then
    if arg == "above" or arg == "below" or arg == "centre" or arg == "center" then
      FR.SetPlateAnchor(arg == "center" and "centre" or arg)
      say(DB.plateAnchor == "centre" and "距离标签已在姓名板上居中。" or (DB.plateAnchor == "above" and "距离标签已移至姓名板上方。" or "距离标签已移至姓名板下方。"))
    elseif tonumber(arg) then
      FR.SetPlateY(tonumber(arg))
      say("姓名板标签垂直偏移量为 " .. FR.PlateY())
    else say("/radar plate above | below | centre | <垂直偏移量>") end
  elseif cmd == "perf" then
    if perf then return end
    perf = { pollMs = 0, polls = 0, frameMs = 0, frames = 0, calls0 = FR.calls, t0 = GetTime() }
    say("开始统计 10 秒内的性能数据。请正常游戏，最好拉一群怪进行测试。")
    C_Timer.After(10, function()
      local p, secs = perf, GetTime() - perf.t0
      perf = nil
      local n = 0
      for _ in pairs(active) do n = n + 1 end
      say(format("每次扫描平均 %.2f 毫秒（每秒 %.1f 次），每帧平均 %.3f 毫秒，每秒测距 %d 次，姓名板 %d 个。",
        p.polls > 0 and p.pollMs / p.polls or 0, p.polls / secs, p.frames > 0 and (p.frameMs - p.pollMs) / p.frames or 0,   -- frameMs includes the polls
        math.floor((FR.calls - p.calls0) / secs), n))
      say(format("插件每秒平均耗时 %.1f 毫秒。", p.frameMs / secs))
    end)
  elseif cmd == "reset" then FR.ResetPanel()
  elseif (cmd == "" or cmd == "options" or cmd == "config") and FR.OpenOptions then FR.OpenOptions()
  else
    say("/radar 打开显示开关。用 /radar panel off 关闭中央面板，plates 控制姓名板，scroll 控制卷轴，on 可重新开启。")
    say("其他命令有 lock 锁定、unlock 解锁、sound 音效、scale <0.6-3> 缩放、test 测试、plate <above/below/centre/垂直偏移量> 标签位置、perf 性能统计、reset 重置。")
  end
end
