-- lua tests/StoneMageFood/integration.lua addons/StoneMageFood ../_forever_/Interface/AddOns/RurutiaSuite
-- The installed suite supplies all catalog, filter, and action logic. No game files are written.
local patch, suite = ...
assert(patch and suite, "expected paths to StoneMageFood and RurutiaSuite")
local category = "stoneMageFood"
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
    assert(#bar.CATEGORIES == #original + 1)
    for i, key in ipairs(original) do assert(bar.CATEGORIES[i].key == key) end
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
    assert(#choices(category) == 0, "empty stock")
    bar.db.profile.ownedOnly = false
    assert(#choices(category) == #ids, "all items view")
    bar.db.profile.ownedOnly = true
    assert(choices("food")[1].itemID == 13935)
    local items = assert(bar.categoryItemIDs[category], "missing live category index")
    for i, id in ipairs(ids) do
        bags[id] = i
        local item = assert(items[id], "missing item " .. id)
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
    assert(#choices(category) == #ids and #choices("food") == 1)
    bar.db.char.lastCategoryUse = {{food = 13935, [category] = 8079}}
    local main = {SetAttribute = rawset, HookScript = function() end, customInfo = {}}
    bar:BindRememberedCategory(main, category)
    assert(main.rememberedLeft == 8079 and bar:GetRememberedItemID("food") == 13935)
    assert(not rs.ConsumableBarDataRegistry.GetAttributeFood(bar.DATA.catalog)[8079])
    bar:SetItemEnabled(items[8079].key, false)
    assert(#choices(category) == #ids - 1 and not bar:IsItemEnabled(items[8079].key))
    bar:BindRememberedCategory(main, category)
    assert(not main.rememberedLeft)
    bar:SetItemEnabled(items[8079].key, true)
    bar.db.profile.groupOverrides = {other = {foodMinLevel = 55}}
    assert(#choices(category) == 2, "minimum food level")
    bags[8079] = 0
    assert(#choices(category) == 1 and choices(category)[1].itemID == 22895)
end

exercise(true)
exercise(false)
exercise(true, true)
print("StoneMageFood: active, deferred and combat integration passed on " .. _VERSION)
