-- TTD Trailer Resistance v3.8
-- Author: WDmods (Ivan Weder)

TTD_TrailerResistance = { MODULE_NAME = "TTD_TrailerResistance", VERSION = "3.8" }

local Shared = g_TTD_Shared
local BAL  = Shared.CALCULATION_CONSTANTS.TRAILER_SPECIFIC.BALANCING
local SINK = Shared.CALCULATION_CONSTANTS.TRAILER_SPECIFIC.SINK_MODIFIERS
local FRIC = Shared.CALCULATION_CONSTANTS.TRAILER_SPECIFIC.FRICTION
local TRAN = Shared.CALCULATION_CONSTANTS.TRAILER_SPECIFIC.TRANSFER

local lastApplyTime = setmetatable({}, {__mode = "k"}) -- weak: no leak when vehicles are deleted

local GROUND_MULT = {
    [2]=1.5, [3]=1.8, [4]=1.7, [5]=2.0, [6]=1.3, [7]=1.6,
    [8]=1.4, [9]=1.4, [10]=1.4, [11]=1.5, [12]=1.2, [13]=1.5,
    [14]=1.5, [15]=1.3, [16]=1.2,
}

local DEEP_MUD_TYPES = { [3] = true, [5] = true }

local function getBaseResistance(gType)
    local cfg = Shared.getGroundConfig(gType)
    local base = cfg.resistanceMultiplier or 0.40
    if gType ~= 0 and gType ~= 1 then
        base = base * (GROUND_MULT[gType] or 1.4)
    end
    return base
end

local function getMoistureModifier(gType, moist)
    return Shared.getMoistureZoneMultipliers(moist).resistance
end

local function getMassModifier(cargo, gType)
    if cargo <= 0 then return 1.0 end
    local mod = math.min(1.0 + math.log(cargo / 1000 + 1) * BAL.MASS_LOG_BASE, BAL.MASS_MAX)
    if DEEP_MUD_TYPES[gType] and cargo > 10000 then mod = mod * BAL.MASS_LOOSE_BONUS end
    return mod
end

local function getTypeModifier(vehicle, role)
    if role == "implement" then return BAL.TYPE_MULT_IMPLEMENT
    elseif role == "trailer" then return BAL.TYPE_MULT_TRAILER end

    local isCombine = vehicle.spec_combine ~= nil
    if not isCombine then
        local name = (vehicle.getName and vehicle:getName() or ""):lower()
        isCombine = string.find(name, "combine") ~= nil
    end

    if isCombine then
        local impls = vehicle.getAttachedImplements and vehicle:getAttachedImplements()
        return (impls and #impls > 0) and BAL.TYPE_MULT_COMBINE_WITH or BAL.TYPE_MULT_COMBINE_WITHOUT
    end
    return 1.0
end

local function getSinkModifier(vehicle, gType, moist)
    if not vehicle.spec_wheels then return 1.0, 1.0, 0 end

    local total, count = 0, 0
    for i, w in ipairs(vehicle.spec_wheels.wheels) do
        if w and w.physics then
            local ws = 1.0
            if g_TTD_WheelSinkSystem then
                ws = g_TTD_WheelSinkSystem.calculateWheelSink(vehicle, i, vehicle.spec_tractorTerrainDynamics) or 1.0
            end
            total, count = total + ws, count + 1
        end
    end
    if count == 0 then return 1.0, 1.0, 0 end

    local avg = total / count
    local pen = 1.0 - avg
    local mod = 1.0

    if Shared.groundHasCategory(gType, "loose") then
        mod = 1.0 + SINK.LOOSE_BASE * pen
        if moist > SINK.MOISTURE_THRESHOLD and pen > SINK.SINK_THRESHOLD then
            mod = mod * SINK.EXTRA_MULTIPLIER
        end
    elseif Shared.groundHasCategory(gType, "stubble") or Shared.groundHasCategory(gType, "grass") then
        mod = 1.0 + SINK.STUBBLE_GRASS * pen
    else
        mod = 1.0 + SINK.OTHER * pen
    end

    return Shared.clamp(mod, SINK.MIN, SINK.MAX), avg, pen
end

local function calculateTotalResistance(p, vehicle)
    local total = Shared.clamp(
        p.base * p.moisture * p.slip * p.mass * p.type * p.sink * p.chassis,
        BAL.TOTAL_RESISTANCE_MIN, BAL.TOTAL_RESISTANCE_MAX
    )
    return total
end

local function calculateFrictionMultiplier(role, sinkMod, moist, slip, pen)
    local f = 1.0
    if role == "implement" and sinkMod > FRIC.IMPLEMENT_SINK_THRESHOLD then
        f = 1.0 + (sinkMod - FRIC.IMPLEMENT_SINK_THRESHOLD) * FRIC.IMPLEMENT_MULTIPLIER
    elseif role == "trailer" then
        local red = (moist > FRIC.TRAILER_MOISTURE_THRESHOLD)
            and ((moist - FRIC.TRAILER_MOISTURE_THRESHOLD) * FRIC.TRAILER_MOISTURE_FACTOR) or 0
        if pen > FRIC.TRAILER_SINK_THRESHOLD then
            f = 1.0 + pen * FRIC.TRAILER_SINK_FACTOR
        end
        f = f * (1.0 - red)
    elseif slip > FRIC.PULLER_SLIP_THRESHOLD then
        f = FRIC.PULLER_MIN + FRIC.PULLER_RANGE * (1.0 - Shared.clamp(slip, 0, 0.9))
    end
    return Shared.clamp(f, FRIC.MIN, FRIC.MAX)
end

local function calculateRollingMultiplier(role, total)
    if role == "implement" then return 1.0 + total * BAL.ROLLING_MULT_IMPLEMENT
    elseif role == "trailer" then return 1.0 + total * BAL.ROLLING_MULT_TRAILER end
    return 1.0 + total * BAL.ROLLING_MULT_OTHER
end

local function calculateTransferToTractor(total, cargo, gType, moist)
    local slip = total * TRAN.BASE_FACTOR
    if cargo > TRAN.MASS_THRESHOLD_1 then slip = slip * TRAN.MASS_MULTIPLIER_1 end
    if cargo > TRAN.MASS_THRESHOLD_2 then slip = slip * TRAN.MASS_MULTIPLIER_2 end
    if DEEP_MUD_TYPES[gType] and moist > 0.7 then
        slip = slip * TRAN.FIELD_PENALTY_MULTIPLIER
    end
    return math.min(slip, TRAN.MAX_ADDITIONAL_SLIP)
end

local function applyToWheels(vehicle, roll, fric, total)
    local dampingBoosted = total > 2.5
    for _, w in ipairs(vehicle.spec_wheels.wheels) do
        if w and w.physics then
            local wp = w.physics
            if not w.ttdPhysicsCache then
                w.ttdPhysicsCache = {
                    rollingResistance = wp.rollingResistance or 1.0,
                    frictionScale = wp.frictionScale or 1.0,
                    tireGroundFriction = wp.tireGroundFrictionCoeff or 1.0,
                    rotationDamping = wp.rotationDamping or 1.0,
                }
            end
            local orig = w.ttdPhysicsCache
            wp.rollingResistance = orig.rollingResistance * roll
            wp.frictionScale = orig.frictionScale * fric
            wp.tireGroundFrictionCoeff = orig.tireGroundFriction * fric
            wp.rotationDamping = dampingBoosted and (orig.rotationDamping * 1.3) or orig.rotationDamping
            wp.isFrictionDirty, wp.isPositionDirty = true, true
        end
    end
end

local function transferToTractor(vehicle, total, cargo, gType, moist)
    local tractor = vehicle.attachedTo or vehicle.attacherVehicle
    if not tractor or not tractor.spec_tractorTerrainDynamics then return end
    tractor.spec_tractorTerrainDynamics.trailerResistanceEffect =
        calculateTransferToTractor(total, cargo, gType, moist)
end

function TTD_TrailerResistance.apply(vehicle, slipIntensity)
    if not vehicle.spec_wheels or not vehicle.spec_wheels.wheels then return end
    local spec = vehicle.spec_tractorTerrainDynamics
    if not spec or not spec.groundData then return end
    local last = lastApplyTime[vehicle] or 0
    if g_time - last < 500 then return end
    lastApplyTime[vehicle] = g_time

    local relief = 1.0
    if Shared.HeightCache and Shared.HeightCache.initialized then
        local t, n = 0, 0
        for i = 1, #vehicle.spec_wheels.wheels do
            local _, mod = Shared.HeightCache.getTerrainFeature(vehicle, i, 5)
            t, n = t + mod, n + 1
        end
        if n > 0 then relief = t / n end
    end

    local gType = g_TTD_StateManager.getGroundType(vehicle) or 5
    local moist = 0.2
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        moist = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or 0.2
    else
        moist = spec.groundData.moisture or 0.2
    end
    local role   = Shared.getVehicleRole(vehicle)
    local cargo  = Shared.getCargoMass(vehicle)
    local slip   = slipIntensity or 0.05
    local reliefRes = (relief > 1.0) and relief or (relief < 1.0) and (1.0 - (1.0 - relief) * 0.5) or 1.0
    local p = {
        base     = getBaseResistance(gType),
        moisture = getMoistureModifier(gType, moist),
        slip     = (1.0 + slip * 0.8) * reliefRes,
        mass     = getMassModifier(cargo, gType),
        type     = getTypeModifier(vehicle, role),
        sink     = 1.0,
        chassis  = Shared.getWheelResistanceModifier(vehicle) or 1.0,
    }
    local avg, pen
    p.sink, avg, pen = getSinkModifier(vehicle, gType, moist)
    local total = calculateTotalResistance(p, vehicle)
    local prev = spec._ttdSmoothResistance
    if prev then total = prev + (total - prev) * 0.25 end
    spec._ttdSmoothResistance = total
    spec.currentTrailerResistance = total * 100
    local roll = calculateRollingMultiplier(role, total)
    local fric = calculateFrictionMultiplier(role, p.sink, moist, slip, pen)
    applyToWheels(vehicle, roll, fric, total)
    transferToTractor(vehicle, total, cargo, gType, moist)
end

local _version = TTD_TrailerResistance.VERSION
local readonly = setmetatable({}, {
    __index = TTD_TrailerResistance,
    __newindex = function(_, k, _)
        error("[TTD TR] read-only: " .. tostring(k), 2)
    end,
    __metatable = "protected",
})
TTD_TrailerResistance = readonly
g_TTD_TrailerResistance = readonly
print(string.format("[TTD TR] loaded version %s", _version))
