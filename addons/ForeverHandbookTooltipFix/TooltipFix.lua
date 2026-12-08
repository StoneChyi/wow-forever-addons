local tooltip = GameTooltip
local after = C_Timer and C_Timer.After
local mouseFoci = GetMouseFoci
if not (tooltip and after and mouseFoci) then return end

local isSecret = issecretvalue or function() return false end
local watcher = CreateFrame("Frame")
local active
local elapsed = 0
local CHECK_INTERVAL = 0.04
local RETRY_INTERVAL = 0.08
local STABLE_INTERVAL = 0.30
local MAX_RETRIES = 2

local function ItemAt(owner)
    local ns = _G.DF_NS
    local main = _G.DungeonsForever_MainFrame
    if not (ns and main and main:IsVisible()) or isSecret(owner) or not owner then return end
    if owner:IsForbidden() or not owner:IsVisible() then return end

    local parent = owner:GetParent()
    local gear = ns.GearModule
    if gear and gear.listHost and parent and parent.tipZone == owner and parent:GetParent() == gear.listHost then
        return parent.entry and parent.entry.id
    end

    local bis = ns.BisModule
    if bis and bis.bwChild and parent == bis.bwChild then
        return owner.__row and owner.__row.item, owner.detBt
    end

    local dungeon = ns.DungeonUI
    if dungeon and dungeon.dungeonDetailChild and parent == dungeon.dungeonDetailChild then
        return owner.__it and owner.__it[1]
    end
end

local function HoveredControl(owner, detail)
    local focus = mouseFoci()[1]
    if isSecret(focus) then return end
    if focus == owner or (detail and focus == detail) then
        return focus
    end
end

local function StopWatching(hide)
    local session = active
    active = nil
    watcher:Hide()
    if hide and session and not tooltip:IsForbidden() then
        local owner = tooltip:GetOwner()
        if not isSecret(owner) and owner == session.owner then tooltip:Hide() end
    end
end

watcher:SetScript("OnUpdate", function(_, delta)
    local session = active
    elapsed = elapsed + delta
    if session and not session.hidden and elapsed < CHECK_INTERVAL then return end
    elapsed = 0

    if not session or tooltip:IsForbidden() then return StopWatching() end

    local currentOwner = tooltip:GetOwner()
    if isSecret(currentOwner) or (currentOwner and currentOwner ~= session.owner) then
        return StopWatching()
    end

    local id, detail = ItemAt(session.owner)
    local source = id == session.id and HoveredControl(session.owner, detail)
    if not source then return StopWatching(true) end
    local now = GetTime()
    if tooltip:IsShown() then
        if session.lastRetry and now - session.lastRetry >= STABLE_INTERVAL then
            session.lastRetry = nil
            session.retries = 0
        end
        return
    end
    if not session.hidden then return end

    -- A redraw can hide the native tooltip without the pointer leaving its item.
    -- Let the original hover handler rebuild it once the mouse focus settles.
    if session.lastRetry and now - session.lastRetry < RETRY_INTERVAL then return end
    if session.retries >= MAX_RETRIES then return StopWatching() end
    local enter = source:GetScript("OnEnter")
    if not enter then return StopWatching() end

    session.hidden = false
    session.lastRetry = now
    session.retries = session.retries + 1
    local ok, err = pcall(enter, source)
    if active == session and not tooltip:IsShown() then StopWatching() end
    if not ok then geterrorhandler()(err) end
end)
watcher:Hide()

tooltip:HookScript("OnShow", function(self)
    if self:IsForbidden() then return StopWatching() end

    local owner = self:GetOwner()
    local id = ItemAt(owner)
    if type(id) ~= "number" then return StopWatching() end

    if not active or active.owner ~= owner or active.id ~= id then
        active = { owner = owner, id = id, retries = 0 }
    else
        active.hidden = false
    end
    elapsed = 0
    watcher:Show()
end)

tooltip:HookScript("OnHide", function()
    if active then active.hidden = true end
end)

local function InstallGearFix()
    local ns = _G.DF_NS
    local gear = ns and ns.GearModule
    local original = gear and gear.OnItemData
    if type(original) ~= "function" then return end

    local function CanUpgrade(owner, id)
        local session = active
        if not session or session.owner ~= owner or session.id ~= id or session.upgradeAttempted then return end
        if tooltip:IsForbidden() or not tooltip:IsShown() then return end
        local currentOwner = tooltip:GetOwner()
        if isSecret(currentOwner) or currentOwner ~= owner then return end
        if ItemAt(owner) ~= id or not HoveredControl(owner) then return end
        local _, link = tooltip:GetItem()
        if isSecret(link) or (link and link ~= "") then return end

        local getItemInfo = GetItemInfo or (C_Item and C_Item.GetItemInfo)
        local name = getItemInfo and getItemInfo(id)
        if type(name) == "string" and not isSecret(name) and name ~= "" then
            session.upgradeAttempted = true
            return true
        end
    end

    local function ApplyItemData(id)
        local owner = gear.__tipOwner
        if not owner or gear.__tipId ~= id or CanUpgrade(owner, id) then
            return original(id)
        end

        -- The handbook combines refreshing the tooltip and invalidating its
        -- item cache. Keep invalidation even when the tooltip should stay put.
        gear.__tipOwner = nil
        local ok, err = pcall(original, id)
        if gear.__tipOwner == nil and gear.__tipId == id then gear.__tipOwner = owner end
        if not ok then error(err, 0) end
    end

    local pending, seen = {}, {}
    gear.OnItemData = function(id)
        if seen[id] then return end
        seen[id] = true
        local schedule = #pending == 0
        pending[#pending + 1] = id
        if schedule then
            after(0, function()
                local items = pending
                pending, seen = {}, {}
                for _, itemID in ipairs(items) do
                    local ok, err = pcall(ApplyItemData, itemID)
                    if not ok then geterrorhandler()(err) end
                end
            end)
        end
    end
    return true
end

local loader = CreateFrame("Frame")
if not InstallGearFix() then
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent", function(self, _, name)
        if name == "DungeonsForeverGear" and InstallGearFix() then
            self:UnregisterEvent("ADDON_LOADED")
        end
    end)
end
