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
    and type(bar.GetActiveCategoryItem) == "function"
    and type(bar.GetRememberedItemID) == "function"
    and type(bar.IsItemEnabled) == "function"
    and type(bar.GetFoodMinLevel) == "function"
    and type(bar.QueueSecureRefresh) == "function") then return unsupported() end

local foodKey, waterKey = "stoneMageFood", "stoneMageWater"
for _, existing in ipairs(bar.CATEGORIES) do
    if existing.key == foodKey or existing.key == waterKey then return end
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
local food = {
    {22895, 55, "魔法肉桂面包"},
    { 8076, 45, "魔法甜面包"},
    { 8075, 35, "魔法酵母"},
    { 1487, 25, "魔法粗面包"},
    { 1114, 15, "魔法黑面包"},
    { 1113,  5, "魔法面包"},
    { 5349,  1, "魔法松饼"},
}
local water = {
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

local function addMenu(category, title, icon, items)
    local added = {}
    for _, row in ipairs(items) do
        local id, level, name = row[1], row[2], row[3]
        -- Keep v1.0 filter keys for both menus, including water.
        local key = foodKey .. "_" .. id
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
    bar.CATEGORIES[#bar.CATEGORIES + 1] = {key = category, name = title, icon = icon}

    -- The suite may already have built its indexes in ADDON_LOADED.
    if bar.categoryItemIDs then
        bar.categoryItemIDs[category] = added
        if bar.categoryBuffIDs then bar.categoryBuffIDs[category] = {} end
    end
    return added
end

local foods = addMenu(foodKey, "法师食物", "Interface\\Icons\\INV_Misc_Food_73CinnamonRoll", food)
local waters = addMenu(waterKey, "法师饮水", "Interface\\Icons\\INV_Drink_18", water)
if not foods and not waters then return end

-- Keep the ninth menu beside the eighth on the stock layout. Custom
-- groupOverrides continue to take priority over this in-memory default.
if foods and waters and #bar.CATEGORIES == 9 and other.itemsPerGroup == 8 then
    other.itemsPerGroup = 9
end

-- v1.0 remembered one item per talent group. Move only known water IDs.
local char = bar.db and bar.db.char
local history = char and char.lastCategoryUse
if waters and type(history) == "table" then
    for _, saved in pairs(history) do
        if type(saved) == "table" and waters[saved[foodKey]] then
            if saved[waterKey] == nil then saved[waterKey] = saved[foodKey] end
            saved[foodKey] = nil
        end
    end
end

-- The host normally selects a main icon only for a running buff. Conjured
-- food and water have no such buff. Give its renderer the remembered item
-- so its own icon, live bag count and secure left click refer to one rank.
local originalActive = bar.GetActiveCategoryItem
function bar:GetActiveCategoryItem(choices, category, ...)
    if category ~= foodKey and category ~= waterKey then
        return originalActive(self, choices, category, ...)
    end
    local id = self:GetRememberedItemID(category)
    local items = id and self.categoryItemIDs and self.categoryItemIDs[category]
    local item = items and items[id]
    -- A depleted rank may no longer be in choices. Show its grey zero while
    -- the category is visible, without picking a different rank for the user.
    if item and self:IsItemEnabled(item.key) and item.requiredLevel >= self:GetFoodMinLevel(other) then
        return item
    end
end

if bar.categoryItemIDs then bar:QueueSecureRefresh() end
