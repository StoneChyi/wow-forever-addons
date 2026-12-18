-- lua tests/StoneMageFood/integration.lua addons/StoneMageFood ../_forever_/Interface/AddOns/RurutiaSuite
-- The installed suite supplies all catalog, filter, and action logic. No game files are written.
local patch, suite = ...
assert(patch and suite, "expected paths to StoneMageFood and RurutiaSuite")
local food, water = "stoneMageFood", "stoneMageWater"
local ids = {5349, 1113, 1114, 1487, 8075, 8076, 22895, 5350, 2288, 2136, 3772, 8077, 8078, 8079}

local function exercise(enabled, combat)
    InCombatLockdown = function() return combat end
    local bags = {[13935] = 2} -- Pre-existing attribute food.
    C_Item = {GetItemCount = function(id) return bags[id] or 0 end}
    local bar = {}
    local rs = {
        Build = {
            GetID = function() return "classic-infinite" end,
            IsFamily = function(name) return name == "classic" end,
            HasModule = function(name) return name == "ConsumableBar" end,
        },
        Runtime = {GetModule = function(_, name) if name == "ConsumableBar" then return bar end end},
        ConsumableBarAnchorResolver = {GetGroupDefaults = function() end},
        RegisterModule = function(name, def)
            assert(name == "ConsumableBar")
            setmetatable(bar, {__index = def})
            bar.db = {profile = def.defaults.profile, char = {}}
        end,
    }
    _G.RurutiaSuite = rs
    local function include(path)
        assert(loadfile(suite .. "/" .. path .. ".lua"))("RurutiaSuite", rs)
    end
    local prefix = "Modules/ConsumableBar/"
    include(prefix .. "Data/Shared")
    include(prefix .. "Data/Data_Forever")
    include(prefix .. "Data")
    include("Builds/ClassicFamily/Common/Adapters/ConsumableBar")
    include("Builds/ClassicFamily/Infinite/Adapters/ConsumableBar")
    for _, file in ipairs({"Definition", "Buttons", "Cooldown", "Buff", "Settings", "Core"}) do
        include(prefix .. file)
    end
    function bar:GetState() return enabled and "enabled" or "disabled" end
    function bar:RequestRefresh(key) return key end
    bar:Initialize()
    local saved = {
        {food = 13935, [food] = 8079},             -- water in the old combined menu
        {[food] = 1113},                          -- food stays put
        {[food] = 2288, [water] = 8078},          -- never replace a newer selection
        {food = 13935},
    }
    bar.db.char.lastCategoryUse = saved
    bar.db.profile.hiddenItems = {stoneMageFood_2288 = true}
    local original = {}
    for i, c in ipairs(bar.CATEGORIES) do original[i] = c.key end
    if enabled then assert(bar:EnsureData()) end
    local apply = assert(loadfile(patch .. "/StoneMageFood.lua"))
    apply("StoneMageFood", {})
    if combat then
        assert(bar.needsSecureRefresh and not bar.secureRefreshHandle)
        combat = false
        bar:PLAYER_REGEN_ENABLED()
    end
    if enabled then
        assert(bar.secureRefreshHandle, "existing buttons need a refresh")
    else
        assert(not bar.secureRefreshHandle, "inactive bar scheduled a refresh")
        enabled = true
        assert(bar:EnsureData())
    end
    local size = #bar.DATA.catalog
    apply("StoneMageFood", {})
    assert(#bar.DATA.catalog == size, "duplicated catalog entries")
    assert(#bar.CATEGORIES == #original + 2)
    for i, key in ipairs(original) do assert(bar.CATEGORIES[i].key == key) end
    local a, b = bar.CATEGORIES[#original + 1], bar.CATEGORIES[#original + 2]
    assert(a.key == food and a.name == "法师食物" and b.key == water and b.name == "法师饮水")
    assert(a.icon ~= b.icon)
    assert(saved[1].food == 13935 and saved[1][water] == 8079 and saved[1][food] == nil)
    assert(saved[2][food] == 1113 and saved[2][water] == nil)
    assert(saved[3][water] == 8078 and saved[3][food] == nil)
    assert(saved[4].food == 13935 and not saved[4][water])
    local other
    for _, group in ipairs(bar.DATA.groups) do
        if group.key == "other" then other = group end
    end
    local function choices(key)
        for _, menu in ipairs(bar:GetVisibleItems(other)) do
            if menu.category == key then return menu.choices end
        end
        return {}
    end
    assert(bar:GetGroupItemCount(other) == 9)
    bar.db.profile.groupOverrides = {other = {itemsPerGroup = 5}}
    assert(bar:GetGroupItemCount(other) == 5)
    assert(#choices(food) == 0 and #choices(water) == 0, "empty stock")
    bar.db.profile.ownedOnly = false
    local drink = bar.categoryItemIDs[water][2288]
    assert(not bar:IsItemEnabled(drink.key) and #choices(water) == 6, "legacy filters")
    bar:SetItemEnabled(drink.key, true)
    assert(#choices(food) == 7 and #choices(water) == 7, "all items view")
    bar.db.profile.ownedOnly = true
    assert(choices("food")[1].itemID == 13935)
    bags[2288] = 3
    assert(#choices(food) == 0 and #choices(water) == 1)
    bags[2288], bags[1113] = nil, 3
    assert(#choices(food) == 1 and #choices(water) == 0)
    for i, id in ipairs(ids) do
        bags[id] = i
        local category = i <= 7 and food or water
        local items = assert(bar.categoryItemIDs[category], "missing live category index")
        local item = assert(items[id], "missing item " .. id)
        assert(item.category == category and item.key == "stoneMageFood_" .. id)
        assert(not bar.categoryItemIDs[category == food and water or food][id])
        assert(item.kind == "food" and bar.catalog[item.key] == item)
        local rows = bar:GetItemSettingRows(item, item.key, true)
        assert(#rows == 1 and rows[1].itemID == id)
        rows[1].info, rows[1].itemKey = item, item.key
        assert(bar:GetItemSettingSearchText(rows[1]):find(item.name, 1, true))
        assert(bar.ADAPTER:GetItemCount(bar:GetDisplayItemID(item)) == i)
        local button = {SetAttribute = rawset, HookScript = function() end}
        assert(bar:BindButton(button, item, false, true))
        assert(button.type1 == "macro" and button.macrotext1 == "/use item:" .. id)
    end
    assert(#choices(food) == 7 and #choices(water) == 7 and #choices("food") == 1)
    saved[1][food] = 22895
    local main = {SetAttribute = rawset, HookScript = function() end, customInfo = {}}
    bar:BindRememberedCategory(main, water)
    assert(main.rememberedLeft == 8079 and bar:GetRememberedItemID("food") == 13935)
    local items = bar.categoryItemIDs[water]
    assert(not rs.ConsumableBarDataRegistry.GetAttributeFood(bar.DATA.catalog)[8079])
    bar:SetItemEnabled(items[8079].key, false)
    assert(#choices(water) == 6 and #choices(food) == 7 and not bar:IsItemEnabled(items[8079].key))
    bar:BindRememberedCategory(main, water)
    assert(not main.rememberedLeft)
    bar:BindRememberedCategory(main, food)
    assert(main.rememberedLeft == 22895)
    bar:SetItemEnabled(items[8079].key, true)
    bar.db.profile.groupOverrides = {other = {foodMinLevel = 55}}
    assert(#choices(food) == 1 and #choices(water) == 1, "minimum food level")
    bags[8079] = 0
    assert(#choices(water) == 0 and choices(food)[1].itemID == 22895)
end

exercise(true)
exercise(false)
exercise(true, true)
print("StoneMageFood: active, deferred and combat integration passed on " .. _VERSION)
