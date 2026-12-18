-- Mage AoE Radar: distance to a unit, its colour zone and spell reach (no frames here).
local _, FR = ...

FR.MELEE, FR.AE = 5, 10   -- yards: red at or under MELEE (mob can hit), yellow at or under AE (Nova/Cone/AE hits)
-- zones: melee = red (can hit you), ae = green (Nova / Cone / Arcane Explosion hit it), far = slate (owner 22.11)
FR.COLORS = { melee = { 1, 0.22, 0.18 }, ae = { 0.25, 1, 0.35 }, far = { 0.62, 0.72, 0.88 } }

function FR.isSecret(v)
  if not issecretvalue then return false end
  local ok, s = pcall(issecretvalue, v)
  return not ok or s
end
local isSecret = FR.isSecret

local IsItemInRange = C_Item and C_Item.IsItemInRange or IsItemInRange
local IsSpellInRange = C_Spell and C_Spell.IsSpellInRange or IsSpellInRange

local names = {}   -- spell id -> name; GetSpellInfo builds a new table on every call (garbage every poll)
local function spellName(id)
  local n = names[id]
  if n then return n end
  local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
  if type(info) == "table" then n = info.name else n = GetSpellInfo and GetSpellInfo(id) end
  if type(n) == "string" and not isSecret(n) then names[id] = n end   -- nil not remembered: data may load later
  return n
end
FR.spellName = spellName

-- No Fire Blast / Frostbolt rungs: range talents make them answer yes farther out and the yards would read short.
-- Nearest first; the first rung that answers true gives the distance. Yards are tooltip yards (edge to edge),
-- the same convention as spell radii. Items are DBM's hostile-calibrated set for Forever.
-- shortcut: yard steps, not exact; retune rungs from the FrostRangeProbe log once the owner has run it.
local LADDER = {
  -- 2-4 yd items from LibRangeCheck's retail list (owner 22.11: "хотелось бы 1-3"). Not confirmed on Forever: an item the
  -- client doesn't know answers nil and its step is simply skipped, so these can only add steps, never break the ladder.
  { yd = 2,  item = 168948 },
  { yd = 2,  item = 194718 },
  { yd = 3,  item = 42732 },
  { yd = 3,  item = 200469 },
  { yd = 4,  item = 129055 },
  { yd = 5,  spell = 6603 },   -- auto attack: in melee (probe 20.11: always nil on Forever, kept in case it starts answering)
  { yd = 5,  item = 8149 },    -- Voodoo Charm
  { yd = 8,  interact = 3 },   -- Duel distance; yards set per race in FR.Preload (probe 20.11: works on hostiles in combat)
  { yd = 9,  interact = 2 },   -- Trade distance
  { yd = 10, item = 17626 },   -- Frostwolf Muzzle: Frost Nova / Cone of Cold / Arcane Explosion radius
  { yd = 20, item = 17757 },   -- Amulet of Spirits
  { yd = 25, item = 13289 },   -- Egan's Blaster
  { yd = 28, interact = 4 },   -- Follow distance (probe 20-21.11: answers on hostiles, true up to the 25-yd item and beyond)
  { yd = 30, item = 17202 },   -- Snowball
  { yd = 35, item = 18904 },   -- Zorbin's Ultra-Shrinker
  { yd = 45, item = 221316 },  -- Premo's Poise-Demanding Uniform
}
FR.FAR = 50

-- Interact distances differ by race (LibRangeCheck's measurements): { duel, trade }.
local INTERACT = { Tauren = { 6, 7 }, Scourge = { 7, 8 } }

function FR.Preload()
  for _, r in ipairs(LADDER) do
    if r.item and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(r.item) end
  end
  local yards = INTERACT[select(2, UnitRace("player"))] or { 8, 9 }
  for i, r in ipairs(LADDER) do
    r.order = i
    if r.interact == 3 then r.yd = yards[1] elseif r.interact == 2 then r.yd = yards[2] end
  end
  table.sort(LADDER, function(a, b) if a.yd ~= b.yd then return a.yd < b.yd end return a.order < b.order end)
end

FR.calls = 0   -- game range calls made (for /radar perf)
local function rung(r, unit)
  if r.dead then return nil end   -- an item this client doesn't know: stop asking
  FR.calls = FR.calls + 1
  local ok, v
  if r.interact then
    if not CheckInteractDistance then return nil end
    ok, v = pcall(CheckInteractDistance, unit, r.interact)
  elseif r.item then
    ok, v = pcall(IsItemInRange, r.item, unit)
  else
    local name = spellName(r.spell)
    if not name then return nil end
    ok, v = pcall(IsSpellInRange, name, unit)
  end
  if not ok or isSecret(v) or v == nil then
    -- nil = no answer, not "out of range". A rung that never answers (the 2-4 yd retail items, auto attack on
    -- Forever) is dropped after 40 nils in a row; an item's nils count only once its data is loaded or the client
    -- doesn't know it at all, so nils right after /reload never switch a real item off.
    if ok and v == nil and (r.spell or (r.item and C_Item and (
        (C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(r.item))
        or (C_Item.GetItemInfoInstant and C_Item.GetItemInfoInstant(r.item) == nil)))) then   -- unknown to this client
      r.nils = (r.nils or 0) + 1; if r.nils >= 40 then r.dead = true end
    end
    return nil
  end
  r.nils = 0
  return v == true or v == 1   -- older API returns 1/0
end

local function position(unit)
  if not UnitPosition then return end
  local ok, x, y = pcall(UnitPosition, unit)
  if ok and not isSecret(x) and not isSecret(y) and type(x) == "number" then return x, y end
end

-- Every rung's answer as a centre-to-centre edge for the position filter (Filter.lua): flat list { edge, inRange, ... }.
-- Interact checks are centre to centre (measured on Forever: duel 9.85, follow 29.9; trade unmeasured, left out);
-- item / spell checks flip FR.REACH past their nominal yards.
local INTERACT_EDGE = { [3] = 9.85, [4] = 29.9 }
local function edgeOf(r)   -- centre-to-centre yards where this check flips (nil: not measured, e.g. trade)
  if r.interact then return INTERACT_EDGE[r.interact] end
  return r.yd + (FR.REACH or 2.25)
end
local function addEdge(out, r, v)
  local e = edgeOf(r)
  if e and v ~= nil then out[#out + 1] = e; out[#out + 1] = v end
end

-- Step tracking per mob, Good Range style (owner 23.11, performance): a poll asks only the two checks at the
-- edges of the mob's current step (the one it is within, the one it is beyond). Only when one of them flips, or
-- every FULL_EVERY s, all checks are asked again. st = the mob's state table; edges = flat list for the filter
-- with the answers asked this poll. Returns yards, exact, low (like GetRange).
local FULL_EVERY = 1   -- full rescan at most once a second; an edge that flips rescans at once (charges stay instant)
local FULL_IDLE = 2.5  -- out of combat and standing still (Good Range slows its scans the same way)
function FR.TrackRange(unit, st, now, edges, idle)
  for k in pairs(edges) do edges[k] = nil end
  if not st.noPos then   -- hostile mobs never have a position in the open world: ask once per mob
    local x, y = position(unit)
    if x then
      local px, py = position("player")
      if px then local d = ((x - px) ^ 2 + (y - py) ^ 2) ^ 0.5; return d, true, d end
    else st.noPos = true end
  end
  if st.hiI or st.loI then
    if now < (st.nextFull or 0) then
      -- a step that gives no answer this time (nil / secret) counts as unchanged, as in Good Range: otherwise a
      -- flaky check would force a full scan on every poll
      local hiOk, loOk = true, true
      if st.hiI then local v = rung(LADDER[st.hiI], unit); addEdge(edges, LADDER[st.hiI], v); hiOk = v ~= false end
      if st.loI then local v = rung(LADDER[st.loI], unit); addEdge(edges, LADDER[st.loI], v); loOk = v ~= true end
      if hiOk and loOk then return st.yd, false, st.low end
      for k in pairs(edges) do edges[k] = nil end
    end
  end
  -- full scan: every check once (the same rules as GetRange), all answers go to the filter
  local beyond, yd, low, hiI, loI = -1
  for i, r in ipairs(LADDER) do
    if yd then break end   -- past the first "yes" every farther step says yes too: nothing new for the filter
    local v = rung(r, unit)
    addEdge(edges, r, v)
    if not yd and r.yd > beyond then
      if v then yd, low, hiI = r.yd, math.max(beyond, 0), i
      elseif v == false then beyond, loI = r.yd, i end
    end
  end
  if not yd then yd, low = FR.FAR, math.max(beyond, 0) end
  st.yd, st.low, st.hiI, st.loI, st.nextFull = yd, low, hiI, loI, now + (idle and FULL_IDLE or FULL_EVERY)
  return yd, false, low
end

-- All answers at once (tests, preview): kept for callers that don't track.
function FR.Edges(unit, out)
  for k in pairs(out) do out[k] = nil end
  for _, r in ipairs(LADDER) do addEdge(out, r, rung(r, unit)) end
  return out
end

-- Our own position (world yards); nil in dungeons / where the game hides it.
function FR.PlayerPos() return position("player") end

-- Returns yards (the mob is within them), whether it is exact, and low (a rung that said no: the mob is beyond it).
function FR.GetRange(unit)
  local x, y = position(unit)
  if x then
    local px, py = position("player")
    if px then local d = ((x - px) ^ 2 + (y - py) ^ 2) ^ 0.5; return d, true, d end
  end
  local beyond = -1   -- a rung that said "no" means farther than its yards: skip same-yard rungs after it
  for _, r in ipairs(LADDER) do
    if r.yd > beyond then
      local v = rung(r, unit)
      if v then return r.yd, false, math.max(beyond, 0) end
      if v == false then beyond = r.yd end
    end
  end
  return FR.FAR, false, math.max(beyond, 0)
end

-- Can this spell reach the unit? true / false, nil = unknown (the icon hides). Within the ladder's yards it reaches
-- (no game call); otherwise the spell's own answer (it knows range talents), else beyond low >= range = no.
-- spellId nil = ladder only (spells centred on you have no range to ask about).
function FR.InReach(unit, spellId, yards, yd, low)
  if yd <= yards then return true end   -- the ladder already says it reaches: no game call
  local name = spellId and spellName(spellId)
  if name then
    local ok, v = pcall(IsSpellInRange, name, unit)
    if ok and not isSecret(v) and v ~= nil then return v == true or v == 1 end
  end
  if low >= yards then return false end
  return nil
end


-- Body-pull radius of a calm mob: AGGRO_BASE yd at equal level, +-1 yd per level of difference, 5..45 yd; skull = 45.
-- No Forever measurement exists (21.11): Warcraft Wiki's Classic tests say 20, Aggro Gauge's Forever data ~15.
FR.AGGRO_BASE = 20
function FR.AggroRadius(mobLevel, playerLevel)
  if mobLevel < 0 then return 45 end
  return math.max(5, math.min(45, FR.AGGRO_BASE + mobLevel - playerLevel))
end
-- "pull" = surely inside the radius, "safe" = surely outside, "maybe" = the radius falls between two rungs,
-- nil = no rung answered "yes" and none ruled the radius out (no data).
function FR.AggroZone(radius, yd, low)
  if yd <= radius then return "pull" end
  if low >= radius then return "safe" end
  if yd >= FR.FAR then return nil end
  return "maybe"
end

function FR.Zone(yd)
  if yd <= FR.MELEE then return "melee" end
  if yd <= FR.AE then return "ae" end
  return "far"
end

-- Zone with a short hold: turning red is instant, leaving a zone waits HOLD seconds so the colour never flickers.
FR.HOLD = 0.15
function FR.StepZone(e, zone, now)
  if zone == e.zone then e.pending = nil; return false end
  if zone == "melee" or zone == "red" or not e.zone then e.zone, e.pending = zone, nil; return true end   -- danger is instant
  if e.pending ~= zone then e.pending, e.since = zone, now; return false end
  if now - e.since >= FR.HOLD then e.zone, e.pending = zone, nil; return true end
  return false
end
