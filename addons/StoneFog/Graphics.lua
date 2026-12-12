-- StoneFog. Presets and weather file IDs adapted from Fogger (c) 2026 Wern, MIT.
-- Graphics changes never start, stop or reconfigure the fog controller.
local _, S = ...
local db, ready, writing
local owned, warning = {}, {}
local nightTimer, previewTimer, shadowTimer, nightActive
local function cancel(timer)
    if timer then timer:Cancel() end
end

local function warn(what)
    if warning[what] then return end
    warning[what] = true
    S.Print("无法更改 " .. what .. "，请检查客户端设置。")
end

-- The order also determines restore order. Changing a quality control can reset
-- its dependent settings, so snapshot the whole affected set BEFORE writing.
local groups = {
    view    = { "graphicsViewDistance" },
    detail  = { "graphicsEnvironmentDetail" },
    clutter = { "graphicsGroundClutter" },
    water   = { "graphicsLiquidDetail", "graphicsPBRLiquidDetail" },
    spell   = { "graphicsSpellDensity", "spellClutter", "spellVisualDensityFilterSetting" },
    shadow  = { "graphicsShadowQuality", "shadowMode" },
    light   = { "graphicsLightMode" },
    weather = { "weatherDensity", "RAIDweatherDensity" },
    gi      = { "giQuality" },
    night   = { "Brightness", "Contrast" },
    fx      = {
        "graphicsDepthEffects", "ffxGlow", "specular", "bloomUserMult", "refraction",
        "graphicsSSAO", "particulatesEnabled", "RAIDParticulatesEnabled",
        "showfootprintparticles", "ShakeStrengthCamera", "ShakeStrengthUI", "SkyCloudLOD",
        "ffxDeath", "ffxNether", "ffxVenari", "ffxLingeringVenari", "sunShafts",
        "bloomEnable", "particleDensity", "particleMTDensity", "RAIDparticleMTDensity", "maxLightDist",
    },
}
-- Use the same limits as the advanced panel. Its 33 entries are the allowlist
-- for saved overrides, excluding internal dependencies and unrelated settings.
local limits, lookup, canonical = {}, {}, {}
for _, section in ipairs(S.settings) do
    for _, row in ipairs(section) do limits[row[1]] = row end
end
local percent = { false, 0, 100, 1 }
local hourRange = { false, 0, 23, 1 }
for key, fields in pairs(groups) do
    for _, name in ipairs(fields) do
        canonical[name:lower()] = name
        lookup[name] = key
    end
end
local function customAllowed(name)
    return lookup[name] and limits[name] ~= nil
end
local function clamp(range, value)
    local n = tonumber(value)
    if not n or n ~= n or not range then return nil end
    n = math.max(range[2], math.min(range[3], n))
    if range[4] == 0.1 then return math.floor(n * 10 + 0.5) / 10 end
    return math.floor(n / range[4] + 0.5) * range[4]
end
local function preset(key, value)
    if not groups[key] or key == "night" or key == "gi" then return nil end
    if key == "shadow" and value == "off" then return value end
    return clamp(limits[groups[key][1]], value)
end

local get = C_CVar.GetCVar
local function equal(a, b)
    return a == b or (tonumber(a) ~= nil and tonumber(a) == tonumber(b))
end
local function put(name, value)
    if value == nil then return end
    local now = get(name)
    if now == nil or equal(now, value) then return end
    writing = true
    local ok, success = pcall(C_CVar.SetCVar, name, value)
    writing = false
    if not ok or success == false then warn(name) end
end

-- FOLLOW means the client chooses the child value when changing the parent.
-- Track it for restoration without trying to override the client's choice.
local FOLLOW = {}
local pbr = { [0]=0, [2]=1, [3]=2 }
local density = { [0]=0, 10, 50, 100 }
local distance = { [0]=0, 500, 1000, 2048 }
local refraction = { [0]=0, 0, 1, 2 }
local function targets(key, fields)
    local t = {}
    if key == "night" then
        if nightActive or previewTimer then
            t.Brightness, t.Contrast = db.nightMode.bright, db.nightMode.contrast
        end
        return t
    end
    local choice = db.choices[key]
    if choice ~= nil then
        if key == "fx" then
            local on = choice > 0 and 1 or 0
            for _, name in ipairs(fields) do t[name] = on end
            t.graphicsDepthEffects, t.graphicsSSAO, t.SkyCloudLOD = choice, choice, choice
            t.sunShafts, t.refraction = math.min(choice, 2), refraction[choice]
            t.particleDensity, t.particleMTDensity, t.RAIDparticleMTDensity =
                density[choice], density[choice], density[choice]
            t.maxLightDist = distance[choice]
        elseif key == "weather" then
            t.weatherDensity, t.RAIDweatherDensity = choice, choice
        elseif key == "shadow" and choice == "off" then
            if get("shadowMode") ~= nil then t.shadowMode = 0 else t.graphicsShadowQuality = 0 end
        else
            t[fields[1]] = choice
        end
    end
    for _, name in ipairs(fields) do
        if db.custom[name] ~= nil then t[name] = db.custom[name] end
    end
    if key == "spell" and t.graphicsSpellDensity ~= nil then
        t.spellClutter, t.spellVisualDensityFilterSetting = FOLLOW, FOLLOW
    elseif key == "shadow" and t.graphicsShadowQuality ~= nil then
        t.shadowMode = FOLLOW
    elseif key == "water" and t.graphicsLiquidDetail ~= nil and t.graphicsPBRLiquidDetail == nil then
        t.graphicsPBRLiquidDetail = pbr[t.graphicsLiquidDetail] or FOLLOW
    end
    return t
end

-- A newer external value supersedes our snapshot. Leave that field alone until
-- the user explicitly reselects it. This also covers clients missing CVAR_UPDATE.
local function observe(entry, current)
    if current ~= nil and not equal(current, entry.last) then
        entry.before, entry.last, entry.external = current, current, true
    end
end

local function ensureShadow(entry, mode)
    if mode == FOLLOW and tonumber(get("shadowMode")) == 0 then
        local fallback = tonumber(entry.before)
        if not fallback or fallback <= 0 then
            fallback = C_CVar.GetCVarDefault and tonumber(C_CVar.GetCVarDefault("shadowMode")) or 1
        end
        put("shadowMode", math.max(1, fallback or 1))
    elseif mode == 0 then
        put("shadowMode", 0)
    end
end

local function commit(key, explicit, release)
    local fields = groups[key]
    local t = release and {} or targets(key, fields)
    for _, name in ipairs(fields) do
        local entry = owned[name]
        if entry or t[name] ~= nil then
            local current = get(name)
            if entry then
                observe(entry, current)
                if explicit == true or explicit == name then entry.external = nil end
            elseif current ~= nil then
                owned[name] = { before = current, last = current }
            end
        end
    end
    for _, name in ipairs(fields) do
        local entry = owned[name]
        if entry then
            local goal = t[name]
            if goal == nil or entry.external then
                -- A parent write above might have reset a manually adjusted child.
                put(name, entry.before)
            elseif name == "shadowMode" then
                ensureShadow(entry, goal)
            elseif goal ~= FOLLOW then
                put(name, goal)
            end
            if goal == nil then
                owned[name] = nil
            else
                entry.last = get(name)
            end
        end
    end
    if key == "shadow" then
        cancel(shadowTimer)
        shadowTimer = nil
        local entry = owned.shadowMode
        if entry and not entry.external then
            -- One delayed check after changing quality, never a permanent poll.
            shadowTimer = C_Timer.NewTimer(0.35, function()
                shadowTimer = nil
                if ready and not S.blocked and not entry.external and owned.shadowMode == entry then
                    ensureShadow(entry, t.shadowMode)
                    entry.last = get("shadowMode")
                end
            end)
        end
    end
end

local sounds = {
    538981, 538982, 538983, 538984, 538985, 538989, 538986, 538987, 538988,
    2057626, 2057628, 2057629, 2057630, 2057631, 2057632, 2067984,
    2182419, 2182420, 2182422, 2182423, 2182424, 2182425,
    565712, 565974, 566202, 566471, 566511, 656081, 656083, 656085, 656087, 656089,
    539026, 539064, 539075, 539116, 539068, 539107, 596024, 1402221,
}
local muted = {}
local function applySounds(on)
    if not on and not next(muted) then return end
    if not MuteSoundFile or not UnmuteSoundFile then warn("天气静音") return end
    -- Do not restart global ambience. Existing loops can finish naturally.
    for _, id in ipairs(sounds) do
        if on and not muted[id] then
            local ok, result = pcall(MuteSoundFile, id)
            if ok and result ~= false then muted[id] = true else warn("天气静音") end
        elseif not on and muted[id] then
            local ok, result = pcall(UnmuteSoundFile, id)
            if ok and result ~= false then muted[id] = nil else warn("天气静音") end
        end
    end
end

local function nightWanted()
    local n = db.nightMode
    if n.mode ~= "auto" then return n.mode == "on" end
    local hour = GetGameTime and GetGameTime()
    if not hour then return false end
    if n.from == n.to then return true end
    if n.from < n.to then return hour >= n.from and hour < n.to end
    return hour >= n.from or hour < n.to
end
local function syncNight(explicit)
    nightActive = nightWanted()
    if nightActive then
        -- Transfer the preview's original baseline instead of snapshotting it again.
        cancel(previewTimer)
        previewTimer = nil
    end
    commit("night", explicit)
end
local function scheduleNight()
    local auto = db.nightMode.mode == "auto" and get("Brightness") ~= nil
    if auto and not nightTimer then
        nightTimer = C_Timer.NewTicker(30, function()
            if ready and not S.blocked and nightActive ~= nightWanted() then
                syncNight()
                S.Refresh()
            end
        end)
    elseif not auto then
        cancel(nightTimer)
        nightTimer = nil
    end
end

function S.NightActive() return nightActive == true end

function S.GraphicsInit()
    if ready or S.blocked then return end
    db = S.db
    db.choices, db.custom = db.choices or {}, db.custom or {}
    for key, value in pairs(db.choices) do db.choices[key] = preset(key, value) end
    for name, value in pairs(db.custom) do
        db.custom[name] = customAllowed(name) and clamp(limits[name], value) or nil
    end
    local nm = db.nightMode or {}
    if nm.mode ~= "on" and nm.mode ~= "auto" then nm.mode = "off" end
    nm.bright, nm.contrast = clamp(percent, nm.bright) or 78, clamp(percent, nm.contrast) or 88
    nm.from, nm.to = clamp(hourRange, nm.from) or 20, clamp(hourRange, nm.to) or 6
    db.nightMode, db.mute = nm, db.mute == true
    ready = true
end

function S.GraphicsApply()
    if not ready or S.blocked then return end
    if next(db.choices) or next(db.custom) then
        for key in pairs(groups) do if key ~= "night" then commit(key) end end
    end
    syncNight()
    scheduleNight()
    applySounds(db.mute)
end

function S.GraphicsCVar(name)
    if writing or not ready or S.blocked or type(name) ~= "string" or not next(owned) then return end
    name = canonical[name:lower()]
    local entry = owned[name]
    if entry then observe(entry, get(name)) end
end

function S.GetChoice(key)
    if not groups[key] or key == "night" then return end
    if db and db.choices[key] ~= nil then return db.choices[key] end
    if key == "shadow" and tonumber(get("shadowMode")) == 0 then return "off" end
    local actual = tonumber(get(groups[key][1]))
    if key == "fx" and actual == 0 and (tonumber(get("ffxGlow")) == 1 or tonumber(get("specular")) == 1) then
        return 1
    end
    return actual
end

function S.SetChoice(key, value)
    if not ready or S.blocked or not groups[key] or key == "night" or key == "gi" then return end
    if value ~= nil and preset(key, value) == nil then return end
    db.choices[key] = preset(key, value)
    commit(key, value ~= nil)
    S.Refresh()
end

function S.SetCustom(name, value)
    if not ready or S.blocked or not customAllowed(name) then return end
    if value ~= nil and clamp(limits[name], value) == nil then return end
    db.custom[name] = clamp(limits[name], value)
    commit(lookup[name], name)
    S.Refresh()
end

function S.SetNight(key, value)
    if not ready or S.blocked then return end
    local name = key == "bright" and "Brightness" or key == "contrast" and "Contrast"
    if key == "mode" then
        if value ~= "on" and value ~= "off" and value ~= "auto" then return end
    elseif name or key == "from" or key == "to" then
        value = clamp(name and percent or hourRange, value)
        if not value then return end
    else return end
    db.nightMode[key] = value
    cancel(previewTimer)
    previewTimer = nil
    if name and not nightWanted() then
        previewTimer = C_Timer.NewTimer(3, function()
            previewTimer = nil
            if ready and not S.blocked then syncNight() S.Refresh() end
        end)
    end
    syncNight(name or true)
    scheduleNight()
    S.Refresh()
end

function S.SetSounds(on)
    if not ready or S.blocked then return end
    db.mute = on == true
    applySounds(db.mute)
    S.Refresh()
end

local function releaseAll()
    cancel(nightTimer)
    cancel(previewTimer)
    nightTimer, previewTimer, nightActive = nil, nil, false
    for key in pairs(groups) do commit(key, nil, true) end
    applySounds(false)
end

function S.GraphicsReset()
    if not ready or S.blocked then return end
    releaseAll()
    db.choices, db.custom, db.mute, db.nightMode.mode = {}, {}, false, "off"
    S.Refresh()
end

function S.GraphicsShutdown()
    if not ready then return end
    ready = false
    releaseAll()
end
