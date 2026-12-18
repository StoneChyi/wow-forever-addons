-- StoneHealRange: correct false fades without replacing EUI's range handler.
local E = EllesmereUI
if not E or not E.IS_FOREVER then return end
local _, class = UnitClass("player")
local ids = E.FOREVER_HEAL_SPELLS and E.FOREVER_HEAL_SPELLS[class]
local frame = CreateFrame("Frame")
local ns, ticker, enabled, queued
local probes, corrected = {}, {}
local interval = 0.20
local secret = issecretvalue or function() return false end

-- Do not infer "out of range" from nil, an unavailable API, or a restricted value.
local function boolean(value)
    if secret(value) then return nil end
    if value == true or value == 1 then return true end
    if value == false or value == 0 then return false end
end

local function known(id)
    local bank = Enum and Enum.SpellBookSpellBank
    if bank and C_SpellBook and C_SpellBook.IsSpellInSpellBook then
        local ok, v = pcall(C_SpellBook.IsSpellInSpellBook, id, bank.Player, true)
        if ok and boolean(v) then return true end
    end
    return (IsPlayerSpell and boolean(IsPlayerSpell(id))) or (IsSpellKnown and boolean(IsSpellKnown(id)))
end

local function loadProbes()
    wipe(probes)
    if not ids or not C_Spell or not C_Spell.IsSpellInRange then return end
    for _, id in ipairs(ids) do
        if known(id) then
            -- The localized name resolves the learned rank on Classic clients.
            local name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            if secret(name) or type(name) ~= "string" or name == "" then name = nil end
            probes[#probes + 1] = { id = id, name = name }
        end
    end
end

local function query(spell, unit)
    local ok, v = pcall(C_Spell.IsSpellInRange, spell, unit)
    if ok then return boolean(v) end
end

local function inReach(probe, unit)
    if probe.name then
        local answer = query(probe.name, unit)
        if answer ~= nil then return answer end
    end
    return query(probe.id, unit)
end

local function eligible(unit)
    if not UnitExists(unit) or boolean(UnitIsUnit(unit, "player")) ~= false then return false end
    if not boolean(UnitIsConnected(unit)) or boolean(UnitIsDeadOrGhost(unit)) ~= false then return false end
    if UnitPhaseReason then
        local reason = UnitPhaseReason(unit)
        if secret(reason) or reason then return false end
    end
    if UnitCanAssist and not boolean(UnitCanAssist("player", unit)) then return false end
    return true
end

-- Track only buttons whose original alpha we changed. On return, let EUI
-- re-evaluate the current unit, including death, phasing, and party overrides.
local function restore(button, unit)
    local previous = corrected[button]
    corrected[button] = nil
    if previous and previous == unit and button:IsVisible() and UnitExists(unit) then
        ns._UpdateButtonRange(unit, button)
    end
end

local function restoreAll()
    for button in pairs(corrected) do
        local unit = button:GetAttribute("unit")
        if secret(unit) then corrected[button] = nil else restore(button, unit) end
    end
end

local function check(button)
    if not button:IsVisible() then return end
    local unit = button:GetAttribute("unit")
    if secret(unit) or type(unit) ~= "string" then return end
    if corrected[button] ~= unit then corrected[button] = nil end
    if not (unit:match("^raid%d+$") or unit:match("^party%d+$")) then return end
    local data = ns.GetFFD(button)
    if not data or data._isExtra or data._preview or data.styled == false then return end
    local base = button._bmSavedAlpha
    if secret(base) then return end
    base = base or 1
    local current = button:GetAlpha()
    if secret(current) or type(current) ~= "number" then return end
    -- Bright, unmodified buttons need no spell queries. A corrected button
    -- still needs checking until the member leaves healing range.
    if not corrected[button] and current >= base - 0.001 then return end
    -- Only reverse EUI's range multiplier, not an unrelated fade or a hidden frame.
    -- Frame:GetAlpha() may round to an 8-bit step.
    if current < base - 0.001 then
        local profile = data._isParty and ns._scaledPartyProxy or ns._scaledProfile
        local faded = base * (profile and profile.oorAlpha or 0.4)
        if math.abs(current - faded) > 0.005 then
            corrected[button] = nil
            return
        end
    end
    if not eligible(unit) then return restore(button, unit) end
    local reachable = false
    for i = 1, #probes do
        if inReach(probes[i], unit) then reachable = true; break end
    end
    if not reachable then return restore(button, unit) end
    if math.abs(current - base) < 0.001 then return end
    -- Keep the same alpha ownership as EUI's living-unit path. No secure
    -- attributes, global range functions or click-cast bindings are changed.
    corrected[button] = unit
    button:SetAlpha(base)
    if data.pt and data.pt._3dOn and ns.RF_PtModelAlpha then
        ns.RF_PtModelAlpha(data, base)
    end
end

local function scan()
    if not ticker then return end
    local buttons = ns._CollectTrackerFrames()
    for i = 1, #buttons do check(buttons[i]) end
end

local function flush()
    queued = false
    scan()
end
local function queue()
    if ticker and not queued then
        queued = true
        C_Timer.After(0.05, flush)
    end
end

local function sync()
    local active = enabled and ns and #probes > 0 and (IsInGroup() or IsInRaid())
    if active then
        if not ticker then ticker = C_Timer.NewTicker(interval, scan) end
        queue()
    else
        if ticker then ticker:Cancel(); ticker = nil end
        restoreAll()
    end
end

local function describe(v)
    if v == true then return "是" end
    if v == false then return "否" end
    return "未知"
end
local function say(text) print("|cff64d8c9[StoneHealRange]|r " .. text) end
local function status()
    if not ns then return say("未找到兼容的 EllesmereUI 团队框架。") end
    local names = {}
    for i, p in ipairs(probes) do names[i] = p.name or tostring(p.id) end
    say((not enabled and "已关闭" or ticker and "校正中" or "待机") ..
        "  " .. (#names > 0 and table.concat(names, "、") or "当前职业没有可用的基准治疗法术"))
end
local function diagnose()
    status()
    if not UnitExists("target") then return say("请先选中一名队友。") end
    local token
    local raid = IsInRaid()
    for i = 1, (raid and 40 or 4) do
        local u = (raid and "raid" or "party") .. i
        if UnitExists(u) and boolean(UnitIsUnit("target", u)) then token = u; break end
    end
    if not token or not eligible(token) then return say("请选择同位面、在线且存活的其他队友。") end
    local ok, inside, checked = pcall(UnitInRange, token)
    if ok then
        say("通用检测完成 " .. describe(boolean(checked)) .. "，范围内 " .. describe(boolean(inside)))
    end
    for _, p in ipairs(probes) do
        say((p.name or tostring(p.id)) .. " 射程内 " .. describe(inReach(p, token)))
    end
end

SLASH_STONEHEALRANGE1 = "/stoneheal"
SlashCmdList.STONEHEALRANGE = function(text)
    local cmd = (text or ""):lower():match("^%s*(%S*)")
    if cmd == "check" then return diagnose() end
    if cmd == "on" or cmd == "off" then
        enabled = cmd == "on"
        StoneHealRangeDB.enabled = enabled
        sync()
    end
    status()
    say("/stoneheal on 开启，off 关闭，check 核对选中队友的治疗射程。")
end

frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        if type(StoneHealRangeDB) ~= "table" then StoneHealRangeDB = {} end
        enabled = StoneHealRangeDB.enabled ~= false
        local rf = E._ModuleNS and E._ModuleNS.EllesmereUIRaidFrames
        if not (rf and rf.GetFFD and rf._CollectTrackerFrames and rf._UpdateButtonRange) then return end
        ns = rf
        if not ids then return end
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("SPELLS_CHANGED")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("UNIT_IN_RANGE_UPDATE")
        self:RegisterEvent("UNIT_PHASE")
        self:RegisterEvent("UNIT_CONNECTION")
    end
    if event == "PLAYER_LOGIN" or event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        loadProbes()
        sync()
    elseif event == "GROUP_ROSTER_UPDATE" then
        sync()
    else
        queue()
    end
end)
