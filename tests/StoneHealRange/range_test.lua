-- Offline tests. From the repository root: lua tests/StoneHealRange/range_test.lua
local addon = assert(loadfile((arg and arg[1] or "addons/StoneHealRange") .. "/StoneHealRange.lua"))
local log = print
local function test(class, ids)
    local frames, calls, messages = {}, 0, {}
    local handler, timer, pending
    local grouped, learned = true, true
    local hidden = {}
    function issecretvalue(x) return x == hidden end
    function wipe(t) for k in pairs(t) do t[k] = nil end end
    function print(text) messages[#messages + 1] = text end
    function UnitClass() return class, class end
    function IsInGroup() return grouped end
    function IsInRaid() return grouped end
    function IsSpellKnown(id) return learned and ids and (id == ids[1] or id == ids[2]) end
    function UnitExists(unit) return unit == "target" or frames[unit] ~= nil end
    function UnitIsUnit(unit, other) return unit == "target" and other == "raid1" or unit == "raid40" and other == "player" end
    function UnitIsConnected(u) return not frames[u].offline end
    function UnitIsDeadOrGhost(u) return frames[u].dead == true end
    function UnitPhaseReason(u) return frames[u].phase end
    function UnitCanAssist(_, u) return not frames[u].hostile end
    function UnitInRange(u) return false, frames[u].checked or false end
    function CreateFrame()
        return { RegisterEvent = function() end,
            SetScript = function(self, _, cb) handler = function(e) cb(self, e) end end }
    end
    SlashCmdList, StoneHealRangeDB = {}, nil
    C_Timer = {
        NewTicker = function(delay, cb)
            assert(not timer and delay == 0.2)
            timer = cb
            return { Cancel = function() timer = nil end }
        end,
        After = function(_, cb) assert(not pending); pending = cb end
    }
    local function tick()
        if pending then local f = pending; pending = nil; f() end
        if timer then timer() end
    end
    C_Spell = {
        GetSpellName = function(id) return "heal-" .. id end,
        IsSpellInRange = function(id, u)
            calls = calls + 1
            local b = assert(frames[u])
            if b.invalid then error("missing range API") end
            if type(id) == "string" then
                if b.idOnly then return nil end
                id = tonumber(id:match("%d+"))
            end
            return b.answers[id]
        end
    }
    local list = {}
    local rf = {
        _scaledProfile = {oorAlpha = 0.4}, _scaledPartyProxy = {oorAlpha = 0.2},
        _CollectTrackerFrames = function() return list end,
        GetFFD = function(b) return b.data end,
        RF_PtModelAlpha = function(d, v) d.model = v end,
        _UpdateButtonRange = function(u, b)
            assert(u == b.unit)
            b.alpha = b._bmSavedAlpha * (b.data._isParty and 0.2 or 0.4)
            b.data.model = b.alpha
        end
    }
    EllesmereUI = { IS_FOREVER = true, FOREVER_HEAL_SPELLS = { [class] = ids },
        _ModuleNS = {EllesmereUIRaidFrames = rf} }
    local function add(u, party)
        local b = { unit = u, _bmSavedAlpha = 0.8, data = {styled = true, _isParty = party, pt = {_3dOn = true}}, answers = {} }
        function b:GetAttribute(key) assert(key == "unit"); return self.unit end
        function b:IsVisible() return not self.hidden end
        function b:GetAlpha() return self.restricted and hidden or self.alpha end
        function b:SetAlpha(v) self.alpha = v end
        rf._UpdateButtonRange(u, b)
        list[#list+1], frames[u] = b, b
        return b
    end
    for i=1,40 do add("raid" .. i, false) end
    local b = frames.raid1
    addon("StoneHealRange", {})
    handler("PLAYER_LOGIN")
    handler("PLAYER_ENTERING_WORLD")
    if not ids then assert(not timer and calls == 0); return end
    for _, v in pairs(frames) do v.answers[ids[1]] = true end
    frames.raid2.dead, frames.raid3.offline, frames.raid4.phase = true, true, 1
    frames.raid5.hidden, frames.raid6.data._isExtra, frames.raid7.data._preview = true, true, true
    frames.raid8.hostile, frames.raid9.alpha, frames.raid10.alpha = true, 0.1, 0.8
    frames.raid11.answers[ids[1]] = hidden
    frames.raid12.answers[ids[1]] = nil
    frames.raid13.invalid, frames.raid14.idOnly = true, true
    frames.raid15.answers[ids[1]], frames.raid15.answers[ids[2]] = false, true
    frames.raid16.answers[ids[1]] = 0
    frames.raid17.phase = hidden
    frames.raid18.restricted = true
    tick()
    for i=1,40 do
        local v = frames["raid"..i]
        local bright = i == 1 or i == 10 or i == 14 or i == 15 or i >= 19 and i < 40
        local expected = bright and 0.8 or (i == 9 and 0.1 or 0.32)
        assert(math.abs(v.alpha - expected) < 0.001, class .. " member " .. i)
    end
    assert(b.data.model == 0.8)
    local cmd = SlashCmdList.STONEHEALRANGE
    cmd("check")
    assert(#messages >= 4)
    b.checked = true
    b.answers[ids[1]] = false
    tick()
    assert(b.alpha < 0.4)
    b.answers[ids[1]] = 1
    handler("UNIT_IN_RANGE_UPDATE")
    handler("UNIT_IN_RANGE_UPDATE")
    tick()
    assert(b.alpha == 0.8)
    -- The same physical frame may be reassigned before the next tick.
    b.unit = "party1"
    b.data._isParty = true
    frames.party1, frames.raid1 = b, nil
    rf._UpdateButtonRange("party1", b)
    tick()
    assert(b.alpha == 0.8)
    cmd("off")
    assert(not timer and math.abs(b.alpha - 0.16) < 0.001 and not StoneHealRangeDB.enabled)
    cmd("on"); tick()
    assert(timer and b.alpha == 0.8)
    learned = false; handler("SPELLS_CHANGED")
    assert(not timer and b.alpha < 0.2)
    learned = true; handler("SPELLS_CHANGED"); tick()
    assert(b.alpha == 0.8)
    grouped = false; handler("GROUP_ROSTER_UPDATE")
    assert(not timer and b.alpha < 0.2)
end
test("SHAMAN", {8004,331})
test("DRUID", {8936,5185})
test("PRIEST", {2061,2050})
test("PALADIN", {19750,635})
test("MAGE")
log(_VERSION .. " StoneHealRange OK: four healing classes, 40 frames, party reassignment, fallback and disabled states")
