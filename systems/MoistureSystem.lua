-- Moisture System for TTD
-- Author: WDmods (Ivan Weder)

TTD_MoistureSystem = { VERSION = "3.8", NAME = "TTD_MoistureSystem" }

if not g_TTD_Shared then print("[TTD MS] ERROR: TTD_Shared not found!"); return end

local Shared = g_TTD_Shared
local CONST = Shared.CALCULATION_CONSTANTS.MOISTURE

local M = TTD_MoistureSystem

local GLOBAL_MOISTURE = Shared.CONFIG.BASE_MOISTURE or 0.20
local VEHICLE_MOISTURE = setmetatable({}, {__mode = "k"})

local moistureCache = nil
local lastMoistureUpdate = 0
local lastWeatherState = "dry"
local globalLoaded = false

local function getGroundTypeAtVehicle(vehicle)
    if not vehicle or not vehicle.spec_wheels then return nil end
    for _, w in ipairs(vehicle.spec_wheels.wheels) do
        if w.physics and w.physics.densityType then return w.physics.densityType end
    end
    return nil
end

local function calculateGlobalMoisture(environment, currentTime)
    if not environment then return GLOBAL_MOISTURE end

    local cacheTime = Shared.CONFIG.STATE_MANAGER.MOISTURE_CACHE_TIME_MS or 5000
    if moistureCache and currentTime - moistureCache.time < cacheTime then
        return moistureCache.value
    end

    if lastMoistureUpdate == nil then
        lastMoistureUpdate = currentTime
        lastWeatherState = "dry"
    end

    local cur = GLOBAL_MOISTURE or CONST.BASE
    local rain = 0
    if environment.weather and environment.weather.getRainFallScale then
        rain = environment.weather:getRainFallScale() or 0
    end

    local isRaining = rain > (CONST.RAIN_THRESHOLD or 0.1)
    local weatherState = isRaining and "rain" or "dry"

    if weatherState ~= lastWeatherState then
        lastMoistureUpdate = currentTime
        lastWeatherState = weatherState
    end

    local minInterval = Shared.CONFIG.STATE_MANAGER.MOISTURE_MIN_UPDATE_INTERVAL_MS or 2000
    if currentTime - lastMoistureUpdate < minInterval then
        moistureCache = { value = cur, time = currentTime }
        return cur
    end

    local gameSpeed = 1
    if g_currentMission and g_currentMission.missionInfo
        and g_currentMission.missionInfo.timeScale then
        gameSpeed = g_currentMission.missionInfo.timeScale or 1
    end

    if gameSpeed <= 0 then
        moistureCache = { value = cur, time = currentTime }
        return cur
    end

    local elapsed = (currentTime - lastMoistureUpdate) / 1000
    local dryTime  = (3 * 60 * 60) / gameSpeed
    local rainTime = (1 * 60 * 60) / gameSpeed

    local season = environment.currentSeason or 1
    local dryBase = CONST.BASE or 0.20

    if season == 1 then dryBase = dryBase * 1.25
    elseif season == 2 then dryBase = dryBase * 0.75
    elseif season == 3 then dryBase = dryBase * 1.0
    elseif season == 4 then dryBase = dryBase * 1.5 end

    local hour = environment.currentHour or 12
    local timeMult = CONST.TIME_MULTIPLIERS or {}
    local timeEffect = 1.0

    if hour >= 10 and hour <= 16 then timeEffect = timeMult.DAY_PEAK or 1.3
    elseif hour >= 6 and hour <= 9 then
        timeEffect = timeMult.MORNING or 0.8
        if not isRaining then dryBase = dryBase + (CONST.MORNING_DEW_AMOUNT or 0.03) end
    elseif hour >= 17 and hour <= 20 then timeEffect = timeMult.EVENING or 1.0
    else
        timeEffect = timeMult.NIGHT or 0.7
        if not isRaining then dryBase = dryBase + (CONST.NIGHT_HUMIDITY_AMOUNT or 0.05) end
    end

    local processTime = isRaining and rainTime or dryTime
    local progress = math.min(elapsed / processTime, 1.0)
    if not isRaining then progress = progress * timeEffect end

    local target = isRaining and 1.0 or dryBase
    local new = cur + (target - cur) * progress

    local preset = Shared.CONFIG.DIFFICULTY_PRESETS[Shared.CONFIG.DIFFICULTY]
        or Shared.CONFIG.DIFFICULTY_PRESETS.medium
    local maxMoisture = preset.MOISTURE_MAX or CONST.MAX
    new = Shared.clamp(new, CONST.MIN, maxMoisture)

    lastMoistureUpdate = currentTime
    GLOBAL_MOISTURE = new
    moistureCache = { value = new, time = currentTime }

    return new
end

function M.calculateMoisture(environment, currentTime)
    return calculateGlobalMoisture(environment, currentTime)
end

function M.getGlobalMoisture()
    return GLOBAL_MOISTURE
end

function M.getStoredMoisture(vehicle)
    if not vehicle then return nil end
    return VEHICLE_MOISTURE[vehicle]
end

function M.getVehicleMoisture(vehicle, environment, currentTime)
    local global = calculateGlobalMoisture(environment, currentTime)

    local groundType = getGroundTypeAtVehicle(vehicle)
    if groundType == nil then
        VEHICLE_MOISTURE[vehicle] = global
        return global
    end

    local spec = vehicle and vehicle.spec_tractorTerrainDynamics

    local state = "road"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(vehicle, spec) or "road"
    elseif spec then
        state = spec.currentTTDState or "road"
    end

    local moisture

    if state == "field" then
        local mult = Shared.DRYING_MULTIPLIER[groundType] or 1.0
        local dryBase = CONST.BASE or 0.20
        moisture = dryBase + (global - dryBase) / mult
    else
        moisture = global
    end

    if spec and state == "field" and vehicle.spec_wheels then
        local modSum, count = 0, 0
        for i = 1, #vehicle.spec_wheels.wheels do
            local feature, mod = Shared.HeightCache.getTerrainFeature(vehicle, i, 3)
            if feature == "depression" then
                local depth = math.min(mod - 1.0, 0.5)
                modSum = modSum + depth * 0.5
                count = count + 1
            elseif feature == "hill" then
                local height = math.min(1.0 - mod, 0.5)
                modSum = modSum - height * 0.35
                count = count + 1
            end
        end
        if count > 0 then
            moisture = moisture + (modSum / count)
        end
    end

    local moistureMax = Shared.getVehicleConfig(vehicle, "MOISTURE_MAX") or CONST.MAX
    local result = Shared.clamp(moisture, CONST.MIN, moistureMax)

    VEHICLE_MOISTURE[vehicle] = result

    if spec then
        spec.groundData = spec.groundData or {}
        spec.groundData.moisture = result
    end

    return result
end

function M.getMoisturePercent(value)
    return math.floor(value * 100)
end

function M.resetCache()
    moistureCache = nil
    lastMoistureUpdate = nil
    lastWeatherState = "dry"
end

function M.loadMoistureData(savegame, vehicle, key)
    if not savegame or not vehicle or not vehicle.spec_tractorTerrainDynamics then return end

    local spec = vehicle.spec_tractorTerrainDynamics
    local xmlFile = savegame.xmlFile

    if not globalLoaded then
        local global = xmlFile:getFloat(key .. "#globalMoisture")
        if global then
            GLOBAL_MOISTURE = Shared.clamp(global, CONST.MIN, CONST.MAX)
        end
        globalLoaded = true
    end

    local moisture = xmlFile:getFloat(key .. "#moisture")
    if moisture then
        VEHICLE_MOISTURE[vehicle] = Shared.clamp(moisture, CONST.MIN, CONST.MAX)
        spec.groundData = spec.groundData or {}
        spec.groundData.moisture = VEHICLE_MOISTURE[vehicle]
    end
end

function M._setGlobalMoisture(value)
    if not value then return end
    GLOBAL_MOISTURE = Shared.clamp(value, CONST.MIN, CONST.MAX)
    moistureCache = { value = GLOBAL_MOISTURE, time = g_time }
end

function M._setVehicleMoisture(vehicle, value)
    if not vehicle or not value then return end
    VEHICLE_MOISTURE[vehicle] = Shared.clamp(value, CONST.MIN, CONST.MAX)
    local spec = vehicle.spec_tractorTerrainDynamics
    if spec then
        spec.groundData = spec.groundData or {}
        spec.groundData.moisture = VEHICLE_MOISTURE[vehicle]
    end
end

local readonly = setmetatable({}, {
    __index = M,
    __newindex = function(_, k, _)
        error("[TTD MS] read-only: " .. tostring(k), 2)
    end,
    __metatable = "protected",
})

Shared.Modules = Shared.Modules or {}
Shared.Modules.MoistureInternal = {
    setGlobalMoisture  = M._setGlobalMoisture,
    setVehicleMoisture = M._setVehicleMoisture,
    getGlobalMoisture  = M.getGlobalMoisture,
}
TTD_MoistureSystem = readonly
g_TTD_MoistureSystem = readonly
print(string.format("[TTD MS] loaded version %s", M.VERSION))