-- lua tests/StoneMageFood/integration.lua addons/StoneMageFood ../_forever_/Interface/AddOns/RurutiaSuite
-- The installed suite supplies all catalog, filter, and action logic. No game files are written.
local patch, suite = ...
assert(patch and suite, "expected paths to StoneMageFood and RurutiaSuite")
local food, water = "stoneMageFood", "stoneMageWater"
local ids = {5349, 1113, 1114, 1487, 8075, 8076, 22895, 5350, 2288, 2136, 3772, 8077, 8078, 8079}

-- Exercise the host's real click confirmation, binding and visual refresh.
local function checkDisplay(bar, other, bags)
    local spec, events = 1, {}
    GetActiveTalentGroup = function() return spec end
    C_Item.GetItemIconByID = function(id) return 100000 + id end
    C_Item.GetItemSpell = function(id) return "test", 200000 + id end
    function bar:RegisterEvent(event, handler) events[event] = handler end
    function bar:UnregisterEvent(event) events[event] = nil end
    function bar:Schedule() end
    local function button()
        return {
            icon = {SetTexture = function(r, v) r.texture = v end},
            countText = {SetText = function(r, v) r.value = v end},
            buffText = {SetText = function(r, v) r.value = v end},
            SetAttribute = rawset, HookScript = function() end,
        }
    end
    local bread, drink = button(), button()
    bar.groupFrames.other = {buttons = {}, flyouts = {
        [food] = {toggle = bread, buttons = {}},
        [water] = {toggle = drink, buttons = {}},
    }}
    local function refresh()
        for _, menu in ipairs(bar:GetVisibleItems(other)) do
            local entry = bar.groupFrames.other.flyouts[menu.category]
            if entry then
                entry.toggle.customInfo = menu
                bar:BindRememberedCategory(entry.toggle, menu.category)
            end
        end
        bar:RefreshVisuals()
    end
    local function check(toggle, id, count)
        local icon = id and C_Item.GetItemIconByID(id) or toggle.customInfo.icon
        assert(toggle.icon.texture == icon, toggle.customInfo.category .. " main icon")
        assert(toggle.countText.value == (count and tostring(count) or ""), "wrong rank or stale count")
        assert(toggle.buffText.value == "", "unexpected aura timer")
        assert(toggle.rememberedLeft == (count and count > 0 and id or nil), "click mismatch")
    end
    local function use(key, id)
        bar:BeginCategoryUse(key, id)
        local _, spell = C_Item.GetItemSpell(id)
        events.UNIT_SPELLCAST_SENT(bar, nil, "player", nil, "cast", spell)
        events.UNIT_SPELLCAST_SUCCEEDED(bar, nil, "player", "cast", spell)
        assert(bar:GetRememberedItemID(key) ~= id, "changed before inventory confirmed use")
        bags[id] = bags[id] - 1
        bar:ConfirmCategoryUse()
        refresh()
    end
    bags[1113], bags[2288] = 18, 10
    bar.db.char.lastCategoryUse[1][food] = nil
    refresh()
    check(bread, nil)
    check(drink, 8079, bags[8079])
    use(food, 1113)
    use(water, 2288)
    check(bread, 1113, 17)
    check(drink, 2288, 9)
    bags[2288], bags[8079] = 29, 60
    refresh()
    check(drink, 2288, 29)
    bags[1113] = 0
    refresh()
    check(bread, 1113, 0) -- other food remains, no silent substitution
    check(drink, 2288, 29)
    spec = 4
    refresh()
    check(bread, nil)
    check(drink, nil)
    spec = 1
    bar.db.profile.rememberLastUse = false
    refresh()
    check(drink, nil)
    bar.db.profile.rememberLastUse = true
    bar:SetItemEnabled("stoneMageFood_2288", false)
    refresh()
    check(drink, nil)
    bar:SetItemEnabled("stoneMageFood_2288", true)
    refresh()
    check(drink, 2288, 29)
    assert(bar:GetRememberedItemID("food") == 13935)
    local regular = bar.categoryItemIDs.food[13935]
    bar.activeItemEffects = {[regular.buffID] = 60}
    bar.foodBuffExpirations[regular.buffID] = 60
    assert(bar:GetActiveCategoryItem({regular}, "food") == regular, "original buff food selector")
    GetActiveTalentGroup = nil
end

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
    function bar:RecordScan() end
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
    bags[8079] = 12
    bar.db.profile.groupOverrides = {}
    checkDisplay(bar, other, bags)
end

exercise(true)
exercise(false)
exercise(true, true)
print("StoneMageFood: active, deferred, combat, remembered icons and counts passed on " .. _VERSION)
