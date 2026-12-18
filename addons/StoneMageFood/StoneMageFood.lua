-- RurutiaSuite loads first (TOC dependency). Extend the in-memory Forever
-- catalogue once. The host owns the flyout, bag events and secure buttons.
local rs = _G.RurutiaSuite
if not (rs and rs.Build and type(rs.Build.GetID) == "function"
    and rs.Build.GetID() == "classic-infinite") then return end

local function unsupported()
    print("|cff69ccf0[StoneMageFood]|r 未找到兼容的露露工具箱消耗品其他组，法师食水补丁未启用。")
end

local runtime, registry, helpers = rs.Runtime, rs.ConsumableBarDataRegistry, rs.ConsumableBarDataHelpers
if not (runtime and type(runtime.GetModule) == "function"
    and registry and type(registry.GetByKey) == "function"
    and helpers and type(helpers.Entry) == "function") then return unsupported() end

local bar = runtime:GetModule("ConsumableBar")
if not (bar and type(bar.CATEGORIES) == "table"
    and type(bar.QueueSecureRefresh) == "function") then return unsupported() end

local category = "stoneMageFood"
for _, existing in ipairs(bar.CATEGORIES) do
    if existing.key == category then return end
end

local data = registry.GetByKey("forever")
if not (data and type(data.catalog) == "table" and type(data.groups) == "table") then
    return unsupported()
end
local other
for _, group in ipairs(data.groups) do
    if group.key == "other" and group.categoryMenus then other = group break end
end
if not other or type(other.items) ~= "table" then return unsupported() end

-- Required level for consumption, not the level at which a mage learns the spell.
-- Keep each type together, highest rank first. No well-fed buff is associated.
local items = {
    {22895, 55, "魔法肉桂面包"},
    { 8076, 45, "魔法甜面包"},
    { 8075, 35, "魔法酵母"},
    { 1487, 25, "魔法粗面包"},
    { 1114, 15, "魔法黑面包"},
    { 1113,  5, "魔法面包"},
    { 5349,  1, "魔法松饼"},
    { 8079, 55, "魔法晶水"},
    { 8078, 45, "魔法苏打水"},
    { 8077, 35, "魔法矿泉水"},
    { 3772, 25, "魔法泉水"},
    { 2136, 15, "魔法纯净水"},
    { 2288,  5, "魔法淡水"},
    { 5350,  1, "魔法水"},
}

-- Let upstream additions take precedence. Never move or reconfigure them.
local seen = {}
for _, item in ipairs(data.catalog) do
    if item.itemID then seen[item.itemID] = true end
    if item.displayItemID then seen[item.displayItemID] = true end
    if item.key then seen[item.key] = true end
end

local added = {}
for _, row in ipairs(items) do
    local id, level, name = row[1], row[2], row[3]
    local key = category .. "_" .. id
    if not seen[id] and not seen[key] then
        local item = helpers.Entry({
            key = key, category = category, kind = "food",
            itemID = id, requiredLevel = level, name = name,
        })
        added[id] = item
        data.catalog[#data.catalog + 1] = item
        other.items[#other.items + 1] = key
        if bar.catalog then bar.catalog[key] = item end
    end
end
if not next(added) then return end

-- A separate category preserves the last-used choice for regular buff food.
bar.CATEGORIES[#bar.CATEGORIES + 1] = {
    key = category, name = "法师食水", icon = "Interface\\Icons\\INV_Drink_18",
}

-- The host may have built its runtime indexes during its own ADDON_LOADED.
-- If the module is off, its next Enable builds them from the shared catalogue.
if bar.categoryItemIDs then
    bar.categoryItemIDs[category] = added
    if bar.categoryBuffIDs then bar.categoryBuffIDs[category] = {} end
    bar:QueueSecureRefresh()
end
