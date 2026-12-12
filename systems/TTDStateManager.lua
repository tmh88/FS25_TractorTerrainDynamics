-- TTD State Manager
-- Author: WDmods (Ivan Weder)

TTD_StateManager = { MODULE_NAME = "TTDStateManager", VERSION = "3.8" }

local M = TTD_StateManager
local Shared = g_TTD_Shared

local CFG = {
    FIELD_ON = 0.50,
    NATURAL_ON = 0.50,
    ROAD_ON = 0.50,
    OBJECT_ON = 0.50,
    STATE_CHANGE_DELAY_MS = 150,
    UPDATE_INTERVAL = 150,
    DEBUG_LOG_INTERVAL = 2000,
    ROAD_DEPTH_THRESHOLD = 0.8,
}

local VEHICLE_STATE       = setmetatable({}, {__mode = "k"})
local VEHICLE_GROUND_TYPE = setmetatable({}, {__mode = "k"})
local VEHICLE_ON_FIELD    = setmetatable({}, {__mode = "k"})

local function isWheelOnField(wheel)
    if wheel == nil or wheel.physics == nil then return false end
    local physics = wheel.physics
    if physics.getIsOnField ~= nil then
        local value = physics:getIsOnField()
        if value ~= nil then return value == true end
    end
    local densityType = physics.densityType
    if densityType ~= nil and FieldGroundType ~= nil then
        return densityType ~= FieldGroundType.NONE
            and densityType ~= FieldGroundType.GRASS
            and densityType ~= FieldGroundType.GRASS_CUT
    end
    return false
end

local function getWheelSurfaceData(wheel)
    local data = {
        groundDepth = 0,
        materialId = 0,
        densityType = nil,
    }
    if wheel == nil or wheel.physics == nil then return data end
    local physics = wheel.physics
    data.densityType = physics.densityType
    data.groundDepth = physics.groundDepth or 0
    data.materialId = physics.lastTerrainAttribute or 0
    return data
end

function M.analyzeWheelStates(vehicle)
    local result = {
        totalWheels = 0,
        onField = 0,
        onNatural = 0,
        onObject = 0,
        surfaces = {},
        lastUpdate = g_time,
    }
    if vehicle == nil or vehicle.spec_wheels == nil or vehicle.spec_wheels.wheels == nil then
        return result
    end
    for wheelIndex, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if wheel ~= nil and wheel.physics ~= nil then
            local p = wheel.physics
            local hasContact = p.hasGroundContact == true
                or (p.densityType ~= nil and p.densityType > 0)
                or (p.groundDepth ~= nil and p.groundDepth > 0)
            if hasContact then
                result.totalWheels = result.totalWheels + 1
                local physics = wheel.physics
                local surfaceData = getWheelSurfaceData(wheel)
                local isOnField = isWheelOnField(wheel)
                local isOnObject = physics.contact ~= nil and physics.contact ~= WheelContactType.GROUND
                if isOnObject and surfaceData.densityType and surfaceData.densityType > 1 then
                    isOnObject = false
                end
                local isNatural = not isOnField and not isOnObject
                local category = "object"

                if isOnField then
                    category = "field"
                    result.onField = result.onField + 1
                elseif isNatural then
                    category = "natural"
                    result.onNatural = result.onNatural + 1
                else
                    category = "object"
                    result.onObject = result.onObject + 1
                end

                result.surfaces[wheelIndex] = {
                    category = category,
                    groundDepth = surfaceData.groundDepth,
                    materialId = surfaceData.materialId,
                    densityType = surfaceData.densityType,
                    isField = isOnField,
                    isObject = isOnObject,
                    isNatural = isNatural,
                }
            end
        end
    end

    if result.totalWheels > 0 then
        result.fieldRatio = result.onField / result.totalWheels
        result.naturalRatio = result.onNatural / result.totalWheels
        result.objectRatio = result.onObject / result.totalWheels
    else
        result.fieldRatio = 0
        result.naturalRatio = 0
        result.objectRatio = 0
        if vehicle.getIsOnField ~= nil then
            local vehicleOnField = vehicle:getIsOnField()
            if vehicleOnField == true then
                result.fieldRatio = 1.0
            end
        end
    end

    return result
end

function M.updateState(vehicle, spec, dt)
    if vehicle == nil or spec == nil then return end
    spec.stateTimer = (spec.stateTimer or 0) + (dt or 0)
    if spec.stateTimer < CFG.UPDATE_INTERVAL then return end
    spec.stateTimer = 0

    local ws = M.analyzeWheelStates(vehicle)
    spec.lastWheelStates = ws
    local mode = Shared.CONFIG.SURFACE_MODE or "full"
    local newState = "transitioning"

    if mode == "field_only" then
        if ws.fieldRatio >= CFG.FIELD_ON then
            newState = "field"
        else
            newState = "road"
        end
    elseif mode == "roads_only" then
        if ws.naturalRatio >= CFG.NATURAL_ON then
            newState = "natural"
        elseif ws.objectRatio >= CFG.OBJECT_ON then
            newState = "object"
        else
            newState = "road"
        end
    else
        if ws.fieldRatio >= CFG.FIELD_ON then
            newState = "field"
        elseif ws.naturalRatio >= CFG.NATURAL_ON then
            newState = "natural"
        elseif ws.objectRatio >= CFG.OBJECT_ON then
            newState = "object"
        else
            -- No surface has a majority (wheels in the air, three-way split...).
            -- The old code compared the never-set ws.roadRatio here, which threw
            -- a Lua error every 150 ms per vehicle and flooded the server log.
            -- Holding the current state matches what that error effectively did.
            newState = VEHICLE_STATE[vehicle] or spec.currentTTDState or "transitioning"
        end
    end

    local localState = VEHICLE_STATE[vehicle]
    local specState = spec.currentTTDState
    local currentState = localState or specState
    local specMismatch = localState ~= nil and specState ~= localState

    if currentState ~= newState or specMismatch then
        local canChange = (spec.lastStateChange or 0) + CFG.STATE_CHANGE_DELAY_MS <= g_time
        if canChange or specMismatch then
            VEHICLE_STATE[vehicle] = newState
            spec.currentTTDState = newState
            spec.lastStateChange = g_time
        end
    end

    local gType = 5
    if vehicle.spec_wheels then
        for _, w in ipairs(vehicle.spec_wheels.wheels) do
            if w.physics and w.physics.densityType then
                gType = w.physics.densityType
                break
            end
        end
    end
    VEHICLE_GROUND_TYPE[vehicle] = gType
    VEHICLE_ON_FIELD[vehicle] = (newState == "field")

    local finalState = VEHICLE_STATE[vehicle] or spec.currentTTDState
    local params = Shared.SURFACE_STATES[finalState] or Shared.SURFACE_STATES.transitioning
    spec.shouldApplyTTD = params.applyPhysics or false
    spec.physicsIntensity = params.intensity or 0.0
end

function M.getState(vehicle, spec)
    if vehicle and VEHICLE_STATE[vehicle] then
        return VEHICLE_STATE[vehicle]
    end
    spec = spec or (vehicle and vehicle.spec_tractorTerrainDynamics)
    return spec and spec.currentTTDState or "object"
end

function M._setState(vehicle, state)
    if vehicle and state then
        VEHICLE_STATE[vehicle] = state
    end
end

function M.getSurfaceParams(vehicle, spec)
    spec = spec or (vehicle and vehicle.spec_tractorTerrainDynamics)
    if not spec then return "object", Shared.SURFACE_STATES.object end
    local state = M.getState(vehicle, spec)
    local params = Shared.SURFACE_STATES[state] or Shared.SURFACE_STATES.object
    return state, params
end

function M.shouldApplyTTDPhysics(vehicle, spec)
    spec = spec or (vehicle and vehicle.spec_tractorTerrainDynamics)
    if not spec then return false end
    local state = M.getState(vehicle, spec)
    return state == "field" or state == "natural"
end

function M.getPhysicsIntensity(vehicle, spec)
    spec = spec or (vehicle and vehicle.spec_tractorTerrainDynamics)
    return spec and spec.physicsIntensity or 0
end

function M.isOnField(vehicle)
    if not vehicle then return false end
    local spec = vehicle.spec_tractorTerrainDynamics
    if spec and spec.lastWheelStates then
        return spec.lastWheelStates.fieldRatio >= CFG.FIELD_ON
    end
    return M.analyzeWheelStates(vehicle).fieldRatio >= CFG.FIELD_ON
end

function M.isOnNatural(vehicle)
    if not vehicle then return false end
    local spec = vehicle.spec_tractorTerrainDynamics
    if spec and spec.lastWheelStates then
        return spec.lastWheelStates.naturalRatio >= CFG.NATURAL_ON
    end
    return M.analyzeWheelStates(vehicle).naturalRatio >= CFG.NATURAL_ON
end

function M.getGroundType(vehicle)
    if vehicle then
        return VEHICLE_GROUND_TYPE[vehicle]
    end
    return nil
end

function M.getOnField(vehicle)
    if vehicle then
        return VEHICLE_ON_FIELD[vehicle] == true
    end
    return false
end

function M._setGroundType(vehicle, gType)
    if vehicle and gType then
        VEHICLE_GROUND_TYPE[vehicle] = gType
    end
end

function M._setOnField(vehicle, onField)
    if vehicle then
        VEHICLE_ON_FIELD[vehicle] = onField == true
    end
end

function M.reset()
    VEHICLE_STATE = setmetatable({}, {__mode = "k"})
end

local readonly = setmetatable({}, {
    __index = M,
    __newindex = function(_, k, _)
        error("[TTD SM] read-only: " .. tostring(k), 2)
		print("[TTD MS] BLOCKED write to " .. tostring(k) .. " from AutoSwitch or another mod")
    end,
    __metatable = "protected",
})

Shared.Modules = Shared.Modules or {}
Shared.Modules.StateInternal = {
    setState       = M._setState,
    setGroundType  = M._setGroundType,
    setOnField     = M._setOnField,
}
TTD_StateManager = readonly
g_TTD_StateManager = readonly
print(string.format("[TTD SM] loaded version %s", M.VERSION))