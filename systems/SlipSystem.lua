-- Slip System for TTD v3.8
-- Author: WDmods (Ivan Weder)

TTD_SlipSystem = { MODULE_NAME = "SlipSystem", VERSION = "3.8" }

local Shared = g_TTD_Shared
local SLIP = Shared.CALCULATION_CONSTANTS.SLIP
local PA = Shared.CONFIG.FRICTION_PHYSICS.PHYSICS_APPLICATION

local function hasMR(vehicle)
    return vehicle.spec_wheels and vehicle.spec_wheels.mrAvgDrivenWheelsSlip ~= nil
end

local function getPowerModifier(vehicle)
    local power = Shared.getVehiclePower(vehicle) or 150
    local mass = vehicle:getTotalMass() or 10
    local pw = power / math.max(mass, 1)
    local r = Shared.POWER_WEIGHT.POWER_TO_WEIGHT_RATIOS
    local m = Shared.POWER_WEIGHT.POWER_MULTIPLIERS
    if pw > r.VERY_POWERFUL then return m.VERY_POWERFUL end
    if pw > r.POWERFUL then return m.POWERFUL end
    if pw < r.WEAK then return m.VERY_WEAK end
    if pw < r.MEDIUM then return m.WEAK end
    return m.MEDIUM
end

local function getCurrentSlipMR(vehicle, groundData)
    local slip = vehicle.spec_wheels.mrAvgDrivenWheelsSlip * getPowerModifier(vehicle)
    local moist = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or 0.2

    if moist < SLIP.MR_MOISTURE_THRESHOLD then
        slip = slip * (SLIP.MR_CORRECTION_DRY + moist * SLIP.MR_CORRECTION_WET)
    end

    local sink = g_TTD_WheelSinkSystem and g_TTD_WheelSinkSystem.getAverageSink(vehicle) or 0
    local chassis = Shared.getWheelSlipModifier(vehicle)
    local wear = Shared.getWearModifier(vehicle)

    return Shared.clamp(slip * (1.0 + sink / 100 * chassis * wear), 0.03, 0.5)
end

local function getCurrentSlipStandalone(vehicle, groundData)
    if not groundData then return 0.05 end

    local moist = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or 0.2
    local gType = groundData.groundTypeValue or 5
    local spec = vehicle.spec_tractorTerrainDynamics
    if not spec then return 0.05 end

    if not spec.wheelSlip then spec.wheelSlip = {} end

    local total, count, maxS, minS = 0, 0, 0, 1
    local load = TTD_SlipSystem.getLoadModifier(vehicle)
    local chassis = Shared.getWheelSlipModifier(vehicle)
    local wear = Shared.getWearModifier(vehicle)

    if vehicle.spec_wheels then
        for i = 1, #vehicle.spec_wheels.wheels do
            local w = vehicle.spec_wheels.wheels[i]
            if w and w.physics then
                local wm = (spec.wheelMoisture and spec.wheelMoisture[i]) or moist
                local wg = w.physics.densityType or gType
                local ws = TTD_SlipSystem.calculateBaseSlip(wm, wg, vehicle) * load * chassis * wear
                spec.wheelSlip[i] = ws
                total, count = total + ws, count + 1
                if ws > maxS then maxS = ws end
                if ws < minS then minS = ws end
            end
        end
    end

    local avg = count > 0 and (total / count) or 0.05
    local slip = (maxS - minS > 0.15) and (maxS * 0.7 + avg * 0.3) or avg

    local power = Shared.getVehiclePower(vehicle) or 150
    local mass = vehicle:getTotalMass() or 10
    local pw = power / math.max(mass, 1)
    local add = Shared.POWER_WEIGHT.ADDITIONAL_SLIP
    if pw < 3 then slip = slip + add.CANNOT_MOVE
    elseif pw < 4 then slip = slip + add.VERY_WEAK
    elseif pw < 6 then slip = slip + add.WEAK end

    local minSlip = SLIP.BASE_SLIP_MIN
    if moist > 0.8 and Shared.groundHasCategory(gType, "loose") then
        minSlip = SLIP.MIN_SLIP_BY_MOISTURE[0.8] or 0.15
    elseif moist > 0.7 and Shared.groundHasCategory(gType, "loose") then
        minSlip = SLIP.MIN_SLIP_BY_MOISTURE[0.7] or 0.10
    end

    local sp = g_TTD_WheelSinkSystem and g_TTD_WheelSinkSystem.getAverageSink(vehicle) or 0
    slip = slip * (1.0 + sp / 100 * chassis * wear)

    return Shared.clamp(slip, minSlip, SLIP.BASE_SLIP_MAX)
end

function TTD_SlipSystem.calculateBaseSlip(moisture, groundType, vehicle)
    local cfg = Shared.getGroundConfig(groundType)
    local mod = cfg.slipMultiplier or 1.0
    if moisture > (cfg.moistureThreshold or 0.5) then
        mod = mod * (cfg.wetMultiplier or 1.0)
    end
    local slipMult = Shared.getVehicleConfig(vehicle, "SLIP_MULTIPLIER") or 1.0
    return (SLIP.BASE_SLIP_MIN + moisture * SLIP.MOISTURE_FACTOR) * mod * slipMult
end

function TTD_SlipSystem.getLoadModifier(vehicle)
    local mass = Shared.getCargoMass(vehicle)
    if mass > 15000 then return 2.2 end
    if mass > 5000 then return 1.7 end
    if vehicle.getAttachedImplements then
        local impls = vehicle:getAttachedImplements()
        if impls and #impls > 0 then
            return 1.3
        end
    end
    return 1.0
end

function TTD_SlipSystem.getCurrentSlip(vehicle, groundData)
    local role = Shared.getVehicleRole(vehicle)
    if role ~= "puller" then return 0.05 end
    if hasMR(vehicle) then return getCurrentSlipMR(vehicle, groundData) end
    return getCurrentSlipStandalone(vehicle, groundData)
end

function TTD_SlipSystem.getPhysicsMultipliers(slip, moist, gType, hasImpl, trailerCount, baseResist, vehicle)
    local cfg = Shared.getGroundConfig(gType)
    local base = baseResist or cfg.resistanceMultiplier or 1.0
    local se = Shared.clamp(slip, 0.05, 0.70)
    local resistMult = Shared.getVehicleConfig(vehicle, "RESISTANCE_MULTIPLIER") or 1.0
    local fricMult   = Shared.getVehicleConfig(vehicle, "FRICTION_MULTIPLIER")   or 1.0

    local m = {
        rolling    = (base + se * PA.ROLLING_SLIP_FACTOR) * resistMult,
        friction   = (1.0 - se * PA.FRICTION_SLIP_FACTOR) * fricMult,
        stiffness  = 1.0 - se * PA.STIFFNESS_SLIP_FACTOR,
        damping    = 1.0 + se * PA.DAMPING_SLIP_FACTOR,
    }

    if moist > 0.7 then m.friction = m.friction * PA.WET_FRICTION_REDUCTION end
    m.friction = Shared.clamp(m.friction, PA.MIN_FRICTION, PA.MAX_FRICTION)
    if Shared.groundHasCategory(gType, "loose") then
        m.damping = m.damping * PA.PLOWED_DAMPING_MULTIPLIER
    end
    if hasImpl then
        m.rolling = m.rolling * (1.0 + trailerCount * PA.IMPLEMENT_ROLLING_PER_TRAILER)
        m.friction = m.friction * PA.IMPLEMENT_FRICTION_FACTOR
    end

    return m
end

function TTD_SlipSystem.applyMultipliersToWheels(vehicle, m, drivenIdx, rollSpd, fricSpd)
    if not vehicle or not vehicle.spec_wheels then return end

    local spec = vehicle.spec_tractorTerrainDynamics
    if not spec then return end

    if not spec._lastM then spec._lastM = {} end
    if not spec._lastG then spec._lastG = {} end
    if not spec.originalPhysics then spec.originalPhysics = {} end

    local chg = false
    for k, v in pairs(m) do
        if math.abs(v - (spec._lastM[k] or 0)) > 0.02 then chg = true; break end
    end

    if not chg then
        for i, w in ipairs(vehicle.spec_wheels.wheels) do
            if w and w.physics and (w.physics.densityType or 5) ~= (spec._lastG[i] or 0) then
                chg = true
                break
            end
        end
    end

    if not chg then return end

    for k, v in pairs(m) do spec._lastM[k] = v end
    for i, w in ipairs(vehicle.spec_wheels.wheels) do
        if w and w.physics then
            spec._lastG[i] = w.physics.densityType or 5
        end
    end

    for i, w in ipairs(vehicle.spec_wheels.wheels) do
        if w and w.physics and w.physics.radius then
            local wp = w.physics
            local driven = drivenIdx[i] or false

            if not spec.originalPhysics[w] then
                spec.originalPhysics[w] = {
                    rollingResistance = wp.rollingResistance or 0.03,
                    frictionScale = wp.frictionScale or 1.0,
                    tireGroundFriction = wp.tireGroundFrictionCoeff or 1.0,
                    maxLongStiffness = wp.maxLongStiffness or 1.0,
                    maxLatStiffness = wp.maxLatStiffness or 1.0,
                    rotationDamping = wp.rotationDamping or 0.2,
                }
            end

            local orig = spec.originalPhysics[w]
            if not orig then
                wp.isFrictionDirty, wp.isPositionDirty = true, true
            else
                local wcfg = Shared.getGroundConfig(w.physics.densityType or 5)
                local mr, mf = m.rolling or 1.0, m.friction or 1.0
                local wRoll = ((wcfg and wcfg.resistanceMultiplier) or 0.40) * (1.0 + (mr - 1.0) * 0.5)

                if orig.rollingResistance and wp.rollingResistance then
                    local t = orig.rollingResistance * wRoll
                    wp.rollingResistance = wp.rollingResistance + (t - wp.rollingResistance) * (rollSpd or 0.05)
                end
                if orig.frictionScale then
                    local t = orig.frictionScale * mf
                    wp.frictionScale = wp.frictionScale + (t - wp.frictionScale) * (fricSpd or 0.1)
                end
                if orig.tireGroundFriction then
                    local t = orig.tireGroundFriction * mf
                    wp.tireGroundFrictionCoeff = wp.tireGroundFrictionCoeff + (t - wp.tireGroundFrictionCoeff) * (fricSpd or 0.1)
                end
                if driven then
                    local ws = (spec.wheelSlip and spec.wheelSlip[i]) or 1.0
                    if orig.maxLongStiffness then wp.maxLongStiffness = orig.maxLongStiffness * (1.0 - ws * 0.3) end
                    if orig.maxLatStiffness then wp.maxLatStiffness = orig.maxLatStiffness * (1.0 - ws * 0.3) end
                    if orig.rotationDamping then wp.rotationDamping = orig.rotationDamping * (1.0 + ws * 0.5) end
                end
                wp.isFrictionDirty, wp.isPositionDirty = true, true
            end
        end
    end
end

function TTD_SlipSystem.getEngineEffects(slip, hasImpl, sink, vehicle)
    local se = Shared.clamp(slip, 0.05, 0.70)
    local eff = {
        loadIncrease = (PA.ENGINE_LOAD_BASE or 3) + se * PA.ENGINE_LOAD_SLIP_FACTOR,
        fuelMultiplier = 1.0 + se * PA.ENGINE_FUEL_SLIP_FACTOR,
    }
    if hasImpl then
        eff.loadIncrease = eff.loadIncrease * PA.ENGINE_LOAD_IMPLEMENT_FACTOR
        eff.fuelMultiplier = eff.fuelMultiplier * PA.ENGINE_FUEL_IMPLEMENT_FACTOR
    end
    eff.fuelMultiplier = math.min(eff.fuelMultiplier, PA.ENGINE_MAX_FUEL)
    local engMult = Shared.getVehicleConfig(vehicle, "ENGINE_LOAD_MULTIPLIER") or 1.0
    eff.loadIncrease = eff.loadIncrease * engMult
    eff.fuelMultiplier = 1.0 + (eff.fuelMultiplier - 1.0) * engMult
    return eff
end

function TTD_SlipSystem.applyEngineEffects(vehicle, eff)
    if not vehicle.spec_motorized or not vehicle.spec_motorized.motor then return end
    local motor = vehicle.spec_motorized.motor

    if not motor.ttdOriginalValues then
        motor.ttdOriginalValues = {
            loadPercentage = motor.loadPercentage or 20,
            consumptionMultiplier = motor.consumptionMultiplier or 1.0,
            originalLoad = motor.loadPercentage or 20,
        }
    end

    motor.loadPercentage = math.min(100, motor.ttdOriginalValues.originalLoad + eff.loadIncrease)
    motor.consumptionMultiplier = motor.ttdOriginalValues.consumptionMultiplier * eff.fuelMultiplier
end

local _version = TTD_SlipSystem.VERSION
local readonly = setmetatable({}, {
    __index = TTD_SlipSystem,
    __newindex = function(_, k, _)
        error("[TTD SS] read-only: " .. tostring(k), 2)
    end,
    __metatable = "protected",
})
TTD_SlipSystem = readonly
g_TTD_SlipSystem = readonly
print(string.format("[TTD SS] loaded version %s", _version))