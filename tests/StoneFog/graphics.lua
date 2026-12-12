-- lua tests/StoneFog/graphics.lua addons/StoneFog
local path = (arg[1] or "addons/StoneFog") .. "/"
local S = { db = { choices = {}, custom = { volumeFogLevel = 1 }, nightMode = {} } }
local hour, errors, pending, writes, muted = 12, 0, {}, {}, {}
S.Refresh = function() end
S.Print = function() errors = errors + 1 end
assert(loadfile(path .. "Settings.lua"))("StoneFog", S)
local values = { volumeFogLevel = "2", Brightness = "52", Contrast = "45", shadowMode = "2",
    spellClutter = "4", spellVisualDensityFilterSetting = "3", Sound_EnableAmbience = "0" }
local count = 0
for _, section in ipairs(S.settings) do
    for _, row in ipairs(section) do
        count = count + 1
        values[row[1]] = tostring(row[2])
    end
end
assert(count == 33)
values.graphicsViewDistance, values.graphicsShadowQuality = "4", "2"
values.graphicsSpellDensity, values.graphicsLiquidDetail = "2", "2"
values.graphicsPBRLiquidDetail, values.sunShafts = "2", "1"
values.weatherDensity, values.RAIDweatherDensity = "2", "3"
GetGameTime = function() return hour, 0 end
local function timer(delay, callback, repeatable)
    local t = { delay = delay, callback = callback, repeatable = repeatable }
    function t:Cancel() pending[self] = nil end
    pending[t] = true
    return t
end
C_Timer = { NewTimer = timer, NewTicker = function(d, f) return timer(d, f, true) end }
local function fire(delay)
    for t in pairs(pending) do
        if t.delay == delay then
            if not t.repeatable then t:Cancel() end
            t.callback()
            return
        end
    end
    error("No timer for " .. delay)
end
local function set(name, value)
    values[name] = tostring(value)
    S.GraphicsCVar(name:upper())
end
local reject
C_CVar = {
    GetCVar = function(name) return values[name] end,
    GetCVarDefault = function() return "1" end,
    SetCVar = function(name, value)
        assert(name ~= "volumeFogLevel" and name ~= "Sound_EnableAmbience")
        assert(values[name] ~= nil and tonumber(values[name]) ~= tonumber(value), name)
        if name == reject then error("protected") end
        writes[#writes + 1] = name
        set(name, value)
        if name == "graphicsSpellDensity" then
            set("spellClutter", 1)
            set("spellVisualDensityFilterSetting", 0)
        elseif name == "graphicsLiquidDetail" then
            set("graphicsPBRLiquidDetail", 0)
        elseif name == "graphicsShadowQuality" then
            set("shadowMode", tonumber(value) > 0 and 3 or 0)
        end
        return true
    end,
}
MuteSoundFile = function(id) assert(not muted[id]) muted[id] = true end
UnmuteSoundFile = function(id) assert(muted[id]) muted[id] = nil end
assert(loadfile(path .. "Graphics.lua"))("StoneFog", S)
S.GraphicsInit()
S.GraphicsApply()
assert(not S.db.custom.volumeFogLevel and not next(pending) and #writes == 0)

-- Snapshots are taken at first takeover, not on login. Relinquishing a field
-- must not undo the player's later edits, including edits with no event.
set("graphicsViewDistance", 6)
S.SetCustom("graphicsViewDistance", 8)
S.SetCustom("graphicsViewDistance", nil)
assert(values.graphicsViewDistance == "6")
S.SetChoice("view", 9)
set("graphicsViewDistance", 7)
S.GraphicsApply()
S.SetChoice("view", nil)
assert(values.graphicsViewDistance == "7")
S.SetCustom("giQuality", 2)
values.giQuality = "1"
S.SetCustom("giQuality", nil)
assert(values.giQuality == "1")

-- A preset with one custom exception never writes the preset over it.
S.SetCustom("sunShafts", 1)
writes = {}
S.SetChoice("fx", 0)
S.SetChoice("detail", 5)
S.GraphicsApply()
assert(#writes == 1 and writes[1] == "graphicsEnvironmentDetail")
S.SetCustom("sunShafts", nil)
assert(values.sunShafts == "0")
S.SetChoice("fx", nil)
assert(values.sunShafts == "1")

-- Snapshot linked settings before the client resets them. Restore children last.
S.SetChoice("spell", 0)
S.SetChoice("spell", nil)
assert(values.graphicsSpellDensity == "2" and values.spellClutter == "4")
assert(values.spellVisualDensityFilterSetting == "3")
S.SetChoice("water", 0)
S.SetCustom("graphicsPBRLiquidDetail", 1)
S.SetChoice("water", nil)
assert(values.graphicsLiquidDetail == "2" and values.graphicsPBRLiquidDetail == "1")
S.SetCustom("graphicsPBRLiquidDetail", nil)
assert(values.graphicsPBRLiquidDetail == "2")
S.SetChoice("shadow", "off")
assert(values.shadowMode == "0")
S.SetChoice("shadow", 3)
fire(0.35)
assert(not next(pending) and values.shadowMode ~= "0")
S.SetChoice("shadow", nil)
assert(values.graphicsShadowQuality == "2" and values.shadowMode == "2")

S.SetChoice("weather", 0)
S.SetCustom("RAIDweatherDensity", 1)
assert(values.weatherDensity == "0" and values.RAIDweatherDensity == "1")
set("weatherDensity", 3)
S.SetCustom("RAIDweatherDensity", nil)
assert(values.weatherDensity == "3" and values.RAIDweatherDensity == "0")
S.SetChoice("weather", nil)
assert(values.weatherDensity == "3" and values.RAIDweatherDensity == "3")

-- A preview that crosses the night boundary must retain daytime values.
S.SetNight("mode", "auto")
S.SetNight("bright", 72)
assert(values.Brightness == "72" and not S.NightActive())
hour = 20
fire(3)
assert(S.NightActive() and values.Brightness == "72")
hour = 1
fire(30)
assert(S.NightActive())
hour = 6
fire(30)
assert(not S.NightActive() and values.Brightness == "52" and values.Contrast == "45")
S.SetNight("mode", "off")
assert(not next(pending))
S.SetNight("contrast", 80)
S.SetNight("contrast", 74)
fire(3)
assert(not next(pending) and values.Contrast == "45")
S.SetNight("mode", "on")
set("Brightness", 64)
S.SetNight("mode", "off")
assert(values.Brightness == "64" and values.Contrast == "45")

S.SetSounds(true)
S.GraphicsApply()
local sounds = 0
for _ in pairs(muted) do sounds = sounds + 1 end
assert(sounds == 40 and values.Sound_EnableAmbience == "0")
S.GraphicsReset()
assert(not next(muted) and not next(pending) and not next(S.db.choices) and not next(S.db.custom))
assert(errors == 0)

-- Ensure all 33 sliders have independent access and can be restored.
for _, section in ipairs(S.settings) do
    for _, row in ipairs(section) do
        local name, before = row[1], values[row[1]]
        S.SetCustom(name, row[3])
        assert(tonumber(values[name]) == row[3], name)
        S.SetCustom(name, nil)
        assert(values[name] == before, name)
    end
end
reject = "giQuality"
S.SetCustom("giQuality", 2)
assert(errors == 1)
reject = nil
S.SetCustom("giQuality", nil)
S.SetSounds(true)
S.SetNight("mode", "auto")
S.SetNight("bright", 81)
S.SetChoice("shadow", "off")
S.GraphicsShutdown()
assert(not next(pending) and not next(muted) and values.shadowMode == "2")
assert(S.db.mute and S.db.nightMode.mode == "auto" and S.db.choices.shadow == "off")
assert(values.Brightness == "64" and values.Contrast == "45" and errors == 1)
print("StoneFog graphics OK", _VERSION)
