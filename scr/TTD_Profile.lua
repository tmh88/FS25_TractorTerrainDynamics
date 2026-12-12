-- TTD Profile
-- Author: WDmods (Ivan Weder)

TTD_Profile = { MODULE_NAME = "TTD_Profile", VERSION = "2.2" }

local Shared = g_TTD_Shared
if not Shared then print("[TTD Profile] ERROR: TTD_Shared not loaded!"); return end

local P = TTD_Profile

P.VEHICLE_KEYS = {
    "RESISTANCE_MULTIPLIER",
    "SLIP_MULTIPLIER",
    "FRICTION_MULTIPLIER",
    "MOISTURE_MAX",
    "MIN_RADIUS_FACTOR",
    "PULLER_CHANGE_DOWN",
    "PULLER_CHANGE_UP",
    "DIG_SINK_RATE",
    "DIG_SINK_MAX",
    "DIG_SPEED_DEFAULT",
    "NATURAL_GRASS_DRY",  "NATURAL_GRASS_WET",
    "NATURAL_DIRT_DRY",   "NATURAL_DIRT_WET",
    "NATURAL_SAND_DRY",   "NATURAL_SAND_WET",
    "NATURAL_GRAVEL_DRY", "NATURAL_GRAVEL_WET",
}

P.XML_NAMES = {
    RESISTANCE_MULTIPLIER   = "rollingResistance",
    SLIP_MULTIPLIER         = "wheelSlip",
    FRICTION_MULTIPLIER     = "surfaceGrip",
    MOISTURE_MAX            = "moistureInfluence",
    MIN_RADIUS_FACTOR       = "sinkDepth",
    PULLER_CHANGE_DOWN      = "sinkSpeedDown",
    PULLER_CHANGE_UP        = "sinkSpeedUp",
    DIG_SINK_RATE           = "digRate",
    DIG_SINK_MAX            = "digMax",
    DIG_SPEED_DEFAULT       = "digSpeed",
    NATURAL_GRASS_DRY       = "naturalGrassDry",
    NATURAL_GRASS_WET       = "naturalGrassWet",
    NATURAL_DIRT_DRY        = "naturalDirtDry",
    NATURAL_DIRT_WET        = "naturalDirtWet",
    NATURAL_SAND_DRY        = "naturalSandDry",
    NATURAL_SAND_WET        = "naturalSandWet",
    NATURAL_GRAVEL_DRY      = "naturalGravelDry",
    NATURAL_GRAVEL_WET      = "naturalGravelWet",
}

P.DEFAULTS = {
    RESISTANCE_MULTIPLIER   = 0.70,
    SLIP_MULTIPLIER         = 1.00,
    FRICTION_MULTIPLIER     = 1.20,
    MOISTURE_MAX            = 0.90,
    MIN_RADIUS_FACTOR       = 0.75,
    PULLER_CHANGE_DOWN      = 0.025,
    PULLER_CHANGE_UP        = 0.25,
    DIG_SINK_RATE           = 0.01,
    DIG_SINK_MAX            = 0.40,
    DIG_SPEED_DEFAULT       = 5.0,
    NATURAL_GRASS_DRY       = 1.0,
    NATURAL_GRASS_WET       = 1.0,
    NATURAL_DIRT_DRY        = 1.0,
    NATURAL_DIRT_WET        = 1.0,
    NATURAL_SAND_DRY        = 1.0,
    NATURAL_SAND_WET        = 1.0,
    NATURAL_GRAVEL_DRY      = 1.0,
    NATURAL_GRAVEL_WET      = 1.0,
}

function P.getVehicleProfileOrNil(vehicle)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    if not spec then return nil end
    return spec.ttdProfile
end

function P.getVehicleProfile(vehicle)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    if not spec then return nil end
    if not spec.ttdProfile then
        spec.ttdProfile = {}
        spec.ttdProfileDirty = true
    end
    return spec.ttdProfile
end

function P.setVehicleProfile(vehicle, profile)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    if not spec then return end
    spec.ttdProfile = profile
    spec.ttdProfileDirty = true
end

function P.clearVehicleProfile(vehicle)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    if not spec then return end
    spec.ttdProfile = nil
    spec.ttdProfileDirty = true
end

function P.loadVehicleProfile(vehicle, xmlFile, key)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    if not spec then return end

    local prof = {}
    local anyFound = false
    for _, k in ipairs(P.VEHICLE_KEYS) do
        local xmlName = P.XML_NAMES[k] or k
        local v = xmlFile:getFloat(key .. "." .. xmlName .. "#value")
        if v ~= nil then
            prof[k] = v
            anyFound = true
        end
    end

    if anyFound then
        spec.ttdProfile = prof
        spec.ttdProfileDirty = true
    else
        spec.ttdProfile = nil
        spec.ttdProfileDirty = false
    end
end

function P.saveVehicleProfile(vehicle, xmlFile, key)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    if not spec or not spec.ttdProfile then return end

    for _, k in ipairs(P.VEHICLE_KEYS) do
        local v = spec.ttdProfile[k]
        if v ~= nil then
            local xmlName = P.XML_NAMES[k] or k
            xmlFile:setFloat(key .. "." .. xmlName .. "#value", v)
        end
    end
end

local _version = P.VERSION
local readonly = setmetatable({}, {
    __index = P,
    __newindex = function(_, k, _)
        error("[TTD Profile] read-only: " .. tostring(k), 2)
    end,
    __metatable = "protected",
})
TTD_Profile = readonly
g_TTD_Profile = readonly
print(string.format("[TTD Profile] loaded version %s", _version))