-- TTD Natural System
-- Author: WDmods (Ivan Weder)

TTD_NaturalSystem = { MODULE_NAME = "TTD_NaturalSystem", VERSION = "1.3" }

if not g_TTD_Shared then
    print("[TTD NS] ERROR: TTD_Shared not found")
    return
end

local Shared = g_TTD_Shared
local VEHICLE_NATURAL = setmetatable({}, {__mode = "k"})

local MATERIAL_NAMES = {
    [1] = "DIRT",
    [2] = "GRASS",
    [3] = "SAND",
    [6] = "GRAVEL",
    [7] = "ASPHALT",
}

local function getDominantMaterial(vehicle)
    local spec = vehicle and vehicle.spec_tractorTerrainDynamics
    local surfaces = spec and spec.lastWheelStates and spec.lastWheelStates.surfaces
    if not surfaces then return nil end

    local counts, best, bestN = {}, nil, 0
    for _, s in pairs(surfaces) do
        if s and s.isNatural and s.materialId and s.materialId > 0 then
            counts[s.materialId] = (counts[s.materialId] or 0) + 1
            if counts[s.materialId] > bestN then
                bestN = counts[s.materialId]
                best  = s.materialId
            end
        end
    end
    return best
end

local function computeParams(materialId, moisture, vehicle)
    local NATURAL = Shared.NATURAL_FRICTION
    local fd = NATURAL[materialId] or NATURAL[1]
    local m  = moisture or 0.2
    local t  = (m <= 0.3) and 0 or (m >= 0.6) and 1 or (m - 0.3) / 0.3

    local dryR = fd.dryResistance or 0.15
    local wetR = fd.wetResistance or dryR

    local friction   = fd.dry + (fd.wet - fd.dry) * t
    local resistance = dryR + (wetR - dryR) * t
    local rolling    = resistance * (1.0 + m * 0.3)

    if vehicle then
        local matName = MATERIAL_NAMES[materialId]
        if matName then
            local dryMul = Shared.getVehicleConfig(vehicle, "NATURAL_" .. matName .. "_DRY") or 1.0
            local wetMul = Shared.getVehicleConfig(vehicle, "NATURAL_" .. matName .. "_WET") or 1.0
            local mul = dryMul + (wetMul - dryMul) * t
            friction   = friction   * mul
            resistance = resistance * mul
            rolling    = rolling    * mul
        end
    end

    return friction, resistance, rolling
end

function TTD_NaturalSystem.updateState(vehicle, spec)
    if not spec then return end
    local state = "road"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(vehicle, spec) or "road"
    else
        state = spec.currentTTDState or "road"
    end
    if state ~= "natural" then
        VEHICLE_NATURAL[vehicle] = nil
        return
    end
    if Shared.CONFIG.SURFACE_MODE == "field_only" then
        if state == "natural" then
            g_TTD_StateManager._setState(vehicle, "road")
            spec.currentTTDState = "road"
        end
        return
    end
    if state == "field" then
        return
    end
    local ws = spec.lastWheelStates
    if not ws or ws.totalWheels == 0 then
        return
    end
    if ws.naturalRatio and ws.naturalRatio >= 0.5 then
        g_TTD_StateManager._setState(vehicle, "natural")
        spec.currentTTDState = "natural"
    end
end

function TTD_NaturalSystem.fillGroundData(vehicle, spec)
    local state = "road"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(vehicle, spec) or "road"
    else
        state = spec.currentTTDState or "road"
    end
    if state ~= "natural" then return end

    local gd = spec.groundData
    if not gd then return end

    local materialId = getDominantMaterial(vehicle) or 1
    local moisture = 0.2
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        moisture = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or 0.2
    end

    local friction, resistance, rolling = computeParams(materialId, moisture, vehicle)

    gd.materialId               = materialId
    gd.naturalFriction          = friction
    gd.naturalResistance        = resistance
    gd.naturalRollingResistance = rolling
    gd.onField                  = false

    VEHICLE_NATURAL[vehicle] = {
        friction   = friction,
        resistance = resistance,
        rolling    = rolling,
        materialId = materialId,
    }
end

function TTD_NaturalSystem.applyPhysics(vehicle, spec)
    local state = "road"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(vehicle, spec) or "road"
    else
        state = spec.currentTTDState or "road"
    end
    if state ~= "natural" then return end
    if not vehicle.spec_wheels then return end

    local gd = spec.groundData
    if not gd then return end

    local nat = VEHICLE_NATURAL[vehicle]
    local friction = (nat and nat.friction) or 0.85
    local rolling  = (nat and nat.rolling) or (nat and nat.resistance) or 0.15

    if vehicle.uytHasTyres then
        local wear = 0
        for _, w in ipairs(vehicle.spec_wheels.wheels) do
            if w and w.uytWearMultiplier then
                wear = math.max(wear, 1.0 - w.uytWearMultiplier)
            end
        end
        if wear > 0 then
            friction = friction / math.max(1.0 - wear * 0.75, 0.25)
            friction = Shared.clamp(friction, 0.15, 1.0)
        end
    else
        friction = Shared.clamp(friction, 0.15, 0.85)
    end

    for _, w in ipairs(vehicle.spec_wheels.wheels) do
        if w and w.physics then
            local wp = w.physics
            wp.frictionScale          = friction
            wp.tireGroundFrictionCoeff = friction
            wp.rollingResistance      = rolling
            wp.isFrictionDirty        = true
            wp.isPositionDirty        = true
        end
    end
    spec._ttdNeedsReset = true
end

function TTD_NaturalSystem.getHUDData(vehicle, spec)
    local state = "road"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(vehicle, spec) or "road"
    else
        state = spec.currentTTDState or "road"
    end
    if state ~= "natural" then return nil end

    local gd = spec.groundData
    if not gd then return nil end

    local nat = VEHICLE_NATURAL[vehicle]
    local grip       = ((nat and nat.friction) or 0.85) * 100
    local resistance = ((nat and nat.rolling) or (nat and nat.resistance) or 0.15) * 100

    return { grip = grip, resistance = resistance }
end

function TTD_NaturalSystem.getNatural(vehicle)
    if vehicle then
        return VEHICLE_NATURAL[vehicle]
    end
    return nil
end

function TTD_NaturalSystem._setNatural(vehicle, friction, resistance, rolling, materialId)
    if vehicle then
        VEHICLE_NATURAL[vehicle] = {
            friction   = friction,
            resistance = resistance,
            rolling    = rolling,
            materialId = materialId,
        }
    end
end

function TTD_NaturalSystem._clearNatural(vehicle)
    if vehicle then
        VEHICLE_NATURAL[vehicle] = nil
    end
end

function TTD_NaturalSystem.recompute(vehicle)
    if not vehicle or not vehicle.spec_tractorTerrainDynamics then return end
    local spec = vehicle.spec_tractorTerrainDynamics
    if not spec.groundData then return end

    local materialId = getDominantMaterial(vehicle) or 1
    local moisture = 0.2
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        moisture = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or 0.2
    end

    local friction, resistance, rolling = computeParams(materialId, moisture, vehicle)

    VEHICLE_NATURAL[vehicle] = {
        friction   = friction,
        resistance = resistance,
        rolling    = rolling,
        materialId = materialId,
    }

    local gd = spec.groundData
    gd.materialId               = materialId
    gd.naturalFriction          = friction
    gd.naturalResistance        = resistance
    gd.naturalRollingResistance = rolling
end

local _version = TTD_NaturalSystem.VERSION
local readonly = setmetatable({}, {
    __index = TTD_NaturalSystem,
    __newindex = function(_, k, _)
        error("[TTD NS] read-only: " .. tostring(k), 2)
    end,
    __metatable = "protected",
})
TTD_NaturalSystem = readonly
g_TTD_NaturalSystem = readonly
print(string.format("[TTD NS] loaded version %s", _version))