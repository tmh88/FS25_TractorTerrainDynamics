-- Wheel Sink System for TTD v3.8
-- Author: WDmods (Ivan Weder)

TTD_WheelSinkSystem = { MODULE_NAME = "WheelSinkSystem", VERSION = "3.8" }

if not g_TTD_Shared or not g_TTD_Shared.CONFIG or not g_TTD_Shared.CONFIG.WHEEL_SINKING then
    print("[TTD WSS] ERROR: TTD_Shared not found")
    return
end

local Shared = g_TTD_Shared
local sinkConfig = Shared.CONFIG.WHEEL_SINKING
local RECOVERY = Shared.WHEEL_RECOVERY

TTD_WheelSinkSystem.CONFIG = sinkConfig

local function getGroupRecoveryState(spec)
    if not spec.groupRecoveryState then
        spec.groupRecoveryState = {
            isActive = false,
            startTime = nil,
            triggerWheelCount = 0,
            recoveryTriggered = false,
            lastActivationTime = 0,
        }
    end
    return spec.groupRecoveryState
end

local function updateGroupRecovery(vehicle, spec, groupState, role)
    if not vehicle.spec_wheels then return end

    local totalWheels = #vehicle.spec_wheels.wheels
    if totalWheels == 0 then return end

    groupState.triggerWheelCount = 0
    local hardGroundCount = 0

    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if wheel and wheel.physics and wheel.ttdOriginalRadius then
            if wheel.markedForRecovery then
                groupState.triggerWheelCount = groupState.triggerWheelCount + 1
            end
            local groundType = wheel.physics.densityType or 5
            if groundType == 0 or groundType == 1 then
                hardGroundCount = hardGroundCount + 1
            end
        end
    end

    local currentTime = g_time
    local canActivateAgain = (currentTime - groupState.lastActivationTime) > (RECOVERY.ACTIVATION_COOLDOWN_MS or 5000)

    if not groupState.isActive and canActivateAgain then
        local shouldStart = false
        local majorityThreshold = math.ceil(totalWheels * (RECOVERY.MAJORITY_THRESHOLD or 0.6))
        if groupState.triggerWheelCount >= majorityThreshold then shouldStart = true end
        local hardGroundThreshold = totalWheels * (RECOVERY.HARD_GROUND_THRESHOLD or 0.8)
        if hardGroundCount >= hardGroundThreshold then shouldStart = true end

        if shouldStart then
            groupState.isActive = true
            groupState.startTime = currentTime
            groupState.recoveryTriggered = true
            groupState.lastActivationTime = currentTime
        end
    end

    if groupState.isActive then
        local fullyRecoveredCount = 0
        for i, wheel in ipairs(vehicle.spec_wheels.wheels) do
            if wheel and wheel.physics and wheel.ttdOriginalRadius then
                local wTargetSink = TTD_WheelSinkSystem.calculateWheelSink(vehicle, i, spec, role)
                local wTargetRadius = wheel.ttdOriginalRadius * wTargetSink
                local wDiff = math.abs(wTargetRadius - wheel.physics.radius)
                if wDiff <= sinkConfig.MIN_CHANGE then
                    fullyRecoveredCount = fullyRecoveredCount + 1
                end
            end
        end

        if fullyRecoveredCount >= totalWheels * (RECOVERY.FULL_RECOVERY_PERCENT or 0.9) then
            groupState.isActive = false
            groupState.startTime = nil
            groupState.triggerWheelCount = 0
            groupState.recoveryTriggered = false
            for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
                if wheel then
                    wheel.markedForRecovery = false
                    wheel.lastUytRadiusChange = nil
                end
            end
        end
    end
end

local function getChangeSpeed(wheel, isSinking, needsRecovery, spec, vehicle, role)
    local groupState = spec and spec.groupRecoveryState
    role = role or Shared.getVehicleRole(vehicle)

    -- Plain locals instead of building two config tables per wheel per update.
    local changeDown, changeUp, recoveryTimeMs, groupAccel, indivSlowdown
    if role == "trailer" or role == "implement" then
        local T = sinkConfig.TRAILER
        changeDown     = Shared.getVehicleConfig(vehicle, "TRAILER_CHANGE_DOWN") or T.CHANGE_DOWN
        changeUp       = Shared.getVehicleConfig(vehicle, "TRAILER_CHANGE_UP")   or T.CHANGE_UP
        recoveryTimeMs = T.RECOVERY_TIME_MS
        groupAccel     = T.GROUP_RECOVERY_ACCELERATION
        indivSlowdown  = T.INDIVIDUAL_RECOVERY_SLOWDOWN
    else
        local P = sinkConfig.PULLER
        changeDown     = Shared.getVehicleConfig(vehicle, "PULLER_CHANGE_DOWN") or P.CHANGE_DOWN
        changeUp       = Shared.getVehicleConfig(vehicle, "PULLER_CHANGE_UP")   or P.CHANGE_UP
        recoveryTimeMs = P.RECOVERY_TIME_MS
        groupAccel     = P.GROUP_RECOVERY_ACCELERATION
        indivSlowdown  = P.INDIVIDUAL_RECOVERY_SLOWDOWN
    end
    if Shared.isTracksChassis(vehicle) then
        local trkCfg = sinkConfig.TRACKS or {}
        changeDown    = changeDown * (trkCfg.CHANGE_DOWN_MULT or 0.3)
        indivSlowdown = trkCfg.RECOVERY_SLOWDOWN or 1.0
    end

    if isSinking then
        return changeDown
    end

    if groupState and groupState.isActive and needsRecovery then
        local elapsed = g_time - groupState.startTime
        local recoveryProgress = math.min(elapsed / recoveryTimeMs, 1.0)
        local speed = changeUp

        if recoveryProgress > 0.2 and recoveryProgress < 0.8 then
            speed = speed * groupAccel
        end

        if wheel.lastUytRadiusChange and
            (g_time - wheel.lastUytRadiusChange) < sinkConfig.UYT_SLOWDOWN_TIME then
            speed = speed * sinkConfig.UYT_SLOWDOWN
        end

        return speed
    end

    if needsRecovery then
        local slowDown = indivSlowdown
        
        local chassisType = Shared.getChassisType(vehicle)
        if chassisType == "tracks_80" or chassisType == "tracks_65" or chassisType == "tracks_50" then
            slowDown = 1.0
        end
        
        return changeUp * slowDown
    end

    return nil
end

local function applyTargetRadius(wheel, targetRadius, dt, spec, vehicle, role)
    if not wheel or not wheel.physics then return end
    if not wheel.ttdOriginalRadius then
        wheel.ttdOriginalRadius = wheel.physics.radius
    end   
    if wheel._ttdDigSink and wheel._ttdDigSink > 0 then
        targetRadius = targetRadius * (1.0 - wheel._ttdDigSink)
    end
    if Shared.isTracksChassis(vehicle) then
        local trkMin = (sinkConfig.TRACKS and sinkConfig.TRACKS.MIN_RADIUS_FACTOR) or 0.90
        targetRadius = math.max(targetRadius, wheel.ttdOriginalRadius * trkMin)
    end
    local finalRadius = targetRadius
    if wheel.uytWearMultiplier then
        local uytWantedRadius = wheel.ttdOriginalRadius * wheel.uytWearMultiplier
        finalRadius = math.min(targetRadius, uytWantedRadius)
    end
    local currentRadius = wheel.physics.radius
    local radiusDiff = finalRadius - currentRadius
    if math.abs(radiusDiff) < sinkConfig.MIN_CHANGE then return end
    local isSinking = finalRadius < currentRadius
    local needsRecovery = (not isSinking) and (radiusDiff > 0.001)
    wheel.markedForRecovery = needsRecovery or false
    local changeSpeed = getChangeSpeed(wheel, isSinking, needsRecovery, spec, vehicle, role)
    if not changeSpeed then return end
    local newRadius = currentRadius + radiusDiff * changeSpeed
    if radiusDiff > 0 then
        newRadius = math.min(newRadius, finalRadius)
    else
        newRadius = math.max(newRadius, finalRadius)
    end
    if math.abs(wheel.physics.radius - newRadius) > sinkConfig.MIN_CHANGE then
        wheel.physics.radius = newRadius
        wheel.physics.isPositionDirty = true
		if spec then spec._radiusSettled = false end

        if wheel.physics.wheelShape ~= 0 and wheel.physics.wheelShapeCreated
            and wheel.physics.displacementAllowed then

            local speed = 0
            if vehicle.getLastSpeed then
                speed = math.abs(vehicle:getLastSpeed())
            end

            if speed > (sinkConfig.DISP_MIN_SPEED or 0.5) then
                setWheelShapeTerrainDisplacement(wheel.node, wheel.physics.wheelShape,
                    wheel.physics.displacementScale)
            end
        end

        if wheel.forceUpdateWheelPhysics then
            wheel:forceUpdateWheelPhysics()
        end
    end
end

local function updateWheelPhysics(vehicle, wheelIndex, wheel, spec, dt, role)
    if not wheel or not wheel.physics then return end
    if not wheel.ttdOriginalRadius then return end
    if wheel.physics.displacementAllowed then
        local sink = 0
        if wheel.ttdOriginalRadius > 0 then
            sink = 1.0 - wheel.physics.radius / wheel.ttdOriginalRadius
        end
        local moisture = 0.2
        if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
            moisture = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or 0.2
        end
        local currentState = nil
        if g_TTD_StateManager and g_TTD_StateManager.getState then
            currentState = g_TTD_StateManager.getState(vehicle, spec)
        elseif spec then
            currentState = spec.currentTTDState
        end
        local dispScale = 2.0 + sink * 2.8 + moisture * 3.0
        if Shared.isTracksChassis(vehicle) then
            local trkCfg = sinkConfig.TRACKS or {}
            dispScale = dispScale * (trkCfg.DISP_SCALE_MULT or 0.5)
        end
        if currentState == "road" then dispScale = 0 end
        wheel.physics.displacementScale = Shared.clamp(dispScale, 0, 6.0)
    end

    if spec and spec.groundData and spec.groundData.onField then
        local speed = 0
        if vehicle.getLastSpeed then speed = math.abs(vehicle:getLastSpeed())
        elseif vehicle.lastSpeed then speed = math.abs(vehicle.lastSpeed)
        elseif vehicle.lastSpeedReal then speed = math.abs(vehicle.lastSpeedReal) * 3.6 end

        local load = (vehicle.spec_motorized and vehicle.spec_motorized.motor
            and vehicle.spec_motorized.motor.loadPercentage) or 0
        local slip = wheel.physics.slip
            or (wheel.physics.netInfo and wheel.physics.netInfo.slip)
            or (vehicle.spec_wheels and vehicle.spec_wheels.mrAvgDrivenWheelsSlip)
            or 0

        local isInGear = false
        if slip > sinkConfig.SLIP_GEAR_THRESHOLD then
            isInGear = true
        elseif vehicle.spec_motorized and vehicle.spec_motorized.motor then
            local motor = vehicle.spec_motorized.motor
            if motor.actualDirection and motor.actualDirection ~= 0 then isInGear = true end
        end
        if not isInGear and vehicle.movingDirection and math.abs(vehicle.movingDirection) > 0.01 then
            isInGear = true
        end

        role = role or Shared.getVehicleRole(vehicle)
        local digMaxSpeed = Shared.getVehicleConfig(vehicle, "DIG_SPEED_DEFAULT") or sinkConfig.DIG_SPEED_DEFAULT or 5.0
        local isStruggling = isInGear and speed < digMaxSpeed and (load > 50 or slip > 0.1)

        if isStruggling then
            local effectiveSlip = math.max(slip, load / 100)
            local sinkRate = Shared.getVehicleConfig(vehicle, "DIG_SINK_RATE") or sinkConfig.DIG_SINK_RATE or 0.01
            local sinkMax  = Shared.getVehicleConfig(vehicle, "DIG_SINK_MAX")  or sinkConfig.DIG_SINK_MAX  or 0.40
            local roleMult = (role == "trailer" or role == "implement") and 1.5 or 1.0
            local cargoMass = Shared.getCargoMass(vehicle) or 0
            local cargoRef = sinkConfig.CARGO_MASS_REF or 20000
            local cargoEffect = Shared.getVehicleConfig(vehicle, "CARGO_EFFECT")
            if cargoEffect == nil then cargoEffect = 1.0 end
            local cargoMult = 1.0 + math.min(cargoMass / cargoRef, 1.0) * cargoEffect
            local difficulty = Shared.CONFIG.DIFFICULTY or "medium"
            local diffMult = 1.0
            if difficulty == "easy" then diffMult = 0.3
            elseif difficulty == "medium" then diffMult = 0.6 end
            local digMult = 1.0
            if Shared.isTracksChassis(vehicle) then
                local trkCfg = sinkConfig.TRACKS or {}
                digMult = trkCfg.DIG_MULT or 0.3
            end
            wheel._ttdDigSink = math.min(
                (wheel._ttdDigSink or 0) + effectiveSlip * sinkRate * roleMult * cargoMult * diffMult * digMult,
                sinkMax * diffMult
            )
	        elseif speed >= (sinkConfig.DIG_SPEED_DEFAULT or 5.0) then
            wheel._ttdDigSink = 0
        elseif wheel._ttdDigSink and wheel._ttdDigSink > 0 then
            wheel._ttdDigSink = wheel._ttdDigSink * 0.9
            if wheel._ttdDigSink < 0.005 then wheel._ttdDigSink = 0 end
        end
    else
        wheel._ttdDigSink = nil
    end

    local currentState = spec and g_TTD_StateManager.getState(vehicle, spec) or nil

    if currentState == "road" or currentState == "natural" then
        local targetRadius = wheel.ttdOriginalRadius
        applyTargetRadius(wheel, targetRadius, dt, spec, vehicle, role)
    elseif currentState == "field" then
        local targetSinkMultiplier = TTD_WheelSinkSystem.calculateWheelSink(vehicle, wheelIndex, spec, role)
        local targetRadius = wheel.ttdOriginalRadius * targetSinkMultiplier
        applyTargetRadius(wheel, targetRadius, dt, spec, vehicle, role)
    end
end

function TTD_WheelSinkSystem.calculateWheelSink(vehicle, wheelIndex, spec, role)
    if not spec or not spec.groundData then return 1.0 end
    local wheel = vehicle.spec_wheels.wheels[wheelIndex]
    if not wheel or not wheel.physics then return 1.0 end
    local isTracks = Shared.isTracksChassis(vehicle)
    local trkCfg = sinkConfig.TRACKS or {}
    local groundType = wheel.physics.densityType or 5
    local moisture = g_TTD_MoistureSystem.getStoredMoisture(vehicle) or 0.2
    local moistureMax = Shared.getVehicleConfig(vehicle, "MOISTURE_MAX") or 1.0
    if moisture > moistureMax then moisture = moistureMax end
    local config = Shared.getGroundConfig(groundType)
    local zoneMultipliers = Shared.getMoistureZoneMultipliers(moisture)
    local result = config.sinkMultiplier or 1.0
    local sinkZone = zoneMultipliers.sink
    if isTracks then
        local mi = trkCfg.MOISTURE_INFLUENCE or 0.4
        sinkZone = 1.0 - (1.0 - sinkZone) * mi
    end
    result = result * sinkZone
    if Shared.HeightCache.initialized then
        local feature, mod = Shared.HeightCache.getTerrainFeature(vehicle, wheelIndex, 5)

        local terrainInfluence = 1.0
        if isTracks then
            terrainInfluence = trkCfg.TERRAIN_INFLUENCE or 0.3
        end
        local isTrailerOrPuller = (role == "trailer" or role == "puller")
        local depressionMult, hillMult
        if isTrailerOrPuller then
            depressionMult = Shared.getVehicleConfig(vehicle, "SINK_TERRAIN_DEPRESSION_MULT")
                or sinkConfig.SINK_TERRAIN_DEPRESSION_MULT or 0.70
            hillMult       = Shared.getVehicleConfig(vehicle, "SINK_TERRAIN_HILL_MULT")
                or sinkConfig.SINK_TERRAIN_HILL_MULT or 0.40
        else
            depressionMult = Shared.getVehicleConfig(vehicle, "SINK_TERRAIN_DEPRESSION_MULT_IMPLEMENT")
                or sinkConfig.SINK_TERRAIN_DEPRESSION_MULT_IMPLEMENT or 0.15
            hillMult       = Shared.getVehicleConfig(vehicle, "SINK_TERRAIN_HILL_MULT_IMPLEMENT")
                or sinkConfig.SINK_TERRAIN_HILL_MULT_IMPLEMENT or 0.20
        end
        local asymPow = sinkConfig.SINK_TERRAIN_ASYMMETRY_POW or 1.2
        if feature == "depression" then
            local depth = mod - 1.0
            local depthCurved = depth ^ asymPow
            local sinkMod = (1.0 - depthCurved * depressionMult * terrainInfluence)
            result = result * sinkMod
        elseif feature == "hill" then
            local height = 1.0 - mod
            local heightCurved = height ^ asymPow
            local hillMod = (1.0 + heightCurved * hillMult * terrainInfluence)
            result = result * hillMod
        end
    end
    if role ~= "trailer" and role ~= "implement" then
        if not Shared.isTrackLikeChassis(vehicle) then
            local totalWheels = #vehicle.spec_wheels.wheels
            local frontCount = math.min(2, totalWheels)
            if wheelIndex <= frontCount then
                local bias = sinkConfig.AXLE_BIAS or 0.10
                result = result * (1.0 + bias)
            end
        end
    end
    local minFactor = sinkConfig.MIN_RADIUS_FACTOR
    if role == "trailer" or role == "implement" then
        local trailerType = "trailer"
        if vehicle.spec_attachable and vehicle.spec_attachable.inputAttacherJoints then
            for _, ij in ipairs(vehicle.spec_attachable.inputAttacherJoints) do
                if ij.jointType == "trailerLow" then
                    trailerType = "trailerLow"
                    break
                end
            end
        end
        if trailerType == "trailerLow" then
            minFactor = Shared.getVehicleConfig(vehicle, "TRAILER_LOW_MIN_RADIUS_FACTOR")
                or sinkConfig.TRAILER_LOW_MIN_RADIUS_FACTOR or 0.65
        else
            minFactor = Shared.getVehicleConfig(vehicle, "TRAILER_MIN_RADIUS_FACTOR")
                or sinkConfig.TRAILER_MIN_RADIUS_FACTOR or 0.7
        end
    else
        minFactor = Shared.getVehicleConfig(vehicle, "MIN_RADIUS_FACTOR") or sinkConfig.MIN_RADIUS_FACTOR
    end
    if isTracks then
        minFactor = math.max(minFactor, trkCfg.MIN_RADIUS_FACTOR or 0.90)
    end
    return Shared.clamp(result, minFactor, sinkConfig.MAX_RADIUS_FACTOR)
end

function TTD_WheelSinkSystem.updateAllWheels(vehicle, spec, dt)
    if not vehicle.spec_wheels then return end
	if not spec._ttdForceSink then
        spec._ttdForceSink = true
        for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
            if wheel and wheel.physics then
                local wp = wheel.physics
                if not wp.supportsWheelSink then
                    wp.supportsWheelSink = true
                    if wp.displacementCollisionEnabled then
                        wp.collisionMask = nil
                    else
                        wp.collisionMask = bit32.band(
                            wp.configCollisionMask or WheelPhysics.COLLISION_MASK,
                            bit32.bnot(CollisionFlag.TERRAIN_DISPLACEMENT))
                    end
                    wp.isPositionDirty = true
                end
            end
        end
    end

    if vehicle.getIsAIActive and vehicle:getIsAIActive() then
        for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
            if wheel and wheel.physics then
                local wp = wheel.physics
                if wp.setDisplacementAllowed then wp:setDisplacementAllowed(true) end
                if wp.setDisplacementCollisionEnabled then wp:setDisplacementCollisionEnabled(true) end
                if wp.displacementScale and wp.displacementScale < 0.1 then wp.displacementScale = 1.0 end
            end
        end
    end

    local role = Shared.getVehicleRole(vehicle)
    local gs = getGroupRecoveryState(spec)
    updateGroupRecovery(vehicle, spec, gs, role)

    if not spec._wssFrame then spec._wssFrame = 0 end
    spec._wssFrame = spec._wssFrame + 1
    if spec._wssFrame < 3 then return end
    spec._wssFrame = 0

    for i, wheel in ipairs(vehicle.spec_wheels.wheels) do
        updateWheelPhysics(vehicle, i, wheel, spec, dt, role)
    end

    TTD_WheelSinkSystem.adjustHydraulicLimits(vehicle, spec)
    TTD_WheelSinkSystem.adjustTwoPointHitch(vehicle, spec, role)
end

function TTD_WheelSinkSystem.getWheelSinkPercent(wheel)
    if not wheel or not wheel.ttdOriginalRadius or wheel.ttdOriginalRadius <= 0 then return 0 end
    local currentRadius = (wheel.physics and wheel.physics.radius) or wheel.ttdOriginalRadius
    return Shared.clamp((1.0 - currentRadius / wheel.ttdOriginalRadius) * 100, 0, 100)
end

function TTD_WheelSinkSystem.getAverageSink(vehicle)
    if not vehicle or not vehicle.spec_wheels then return 0 end
    local totalSink = 0
    local wheelCount = 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if wheel then
            local currentRadius = (wheel.physics and wheel.physics.radius) or wheel.ttdOriginalRadius
            local sink = 0
            if currentRadius and wheel.ttdOriginalRadius and wheel.ttdOriginalRadius > 0 then
                sink = (1.0 - currentRadius / wheel.ttdOriginalRadius) * 100
            end
            totalSink = totalSink + sink
            wheelCount = wheelCount + 1
        end
    end
    return wheelCount > 0 and (totalSink / wheelCount) or 0
end

function TTD_WheelSinkSystem.adjustHydraulicLimits(vehicle, spec)
    if not vehicle.spec_attachable then return end
    local ijs = vehicle.spec_attachable.inputAttacherJoints
    if not ijs then return end
    for _, ij in ipairs(ijs) do
        if ij.lowerTransLimitScale then
            local lts = ij.lowerTransLimitScale
            if not ij._ttdOriginalLowerTrans then
                ij._ttdOriginalLowerTrans = { unpack(lts) }
            end
            if lts[2] == 0 then lts[2] = 1.0 end
        end
    end
end

function TTD_WheelSinkSystem.restoreHydraulicLimits(vehicle)
    if not vehicle.spec_attachable then return end
    local ijs = vehicle.spec_attachable.inputAttacherJoints
    if not ijs then return end
    for _, ij in ipairs(ijs) do
        if ij._ttdOriginalLowerTrans and ij.lowerTransLimitScale then
            ij.lowerTransLimitScale = { unpack(ij._ttdOriginalLowerTrans) }
            ij._ttdOriginalLowerTrans = nil
        end
    end
end

function TTD_WheelSinkSystem.adjustTwoPointHitch(vehicle, spec, role)
    if not vehicle.spec_attacherJoints then return end
    local sink = TTD_WheelSinkSystem.getAverageSink(vehicle)
    spec.hitchLiftFactor = Shared.clamp(1.0 - (sink / 100) * 0.8, 0.3, 1.0)
    local imps = vehicle.spec_attacherJoints.attachedImplements
    if not imps or #imps == 0 then return end
    for _, impl in ipairs(imps) do
        local obj = impl.object
        if obj and obj.spec_attachable then
            local ijs = obj.spec_attachable.inputAttacherJoints
            if ijs then
                for _, ij in ipairs(ijs) do
                    if not ij.allowsLowering and ij.lowerTransLimitScale then
                        local lf = spec.hitchLiftFactor
                        if not ij._ttdOriginalLowerTrans then
                            ij._ttdOriginalLowerTrans = { unpack(ij.lowerTransLimitScale) }
                        end
                        ij.lowerTransLimitScale[1] = ij._ttdOriginalLowerTrans[1] * lf
                        ij.lowerTransLimitScale[2] = ij._ttdOriginalLowerTrans[2] * lf
                        ij.lowerTransLimitScale[3] = ij._ttdOriginalLowerTrans[3] * lf
                    end
                end
            end
        end
    end
end

addModEventListener(TTD_WheelSinkSystem)
local _version = TTD_WheelSinkSystem.VERSION
local readonly = setmetatable({}, {
    __index = TTD_WheelSinkSystem,
    __newindex = function(_, k, _)
        error("[TTD WS] read-only: " .. tostring(k), 2)
		print("[TTD MS] BLOCKED write to " .. tostring(k) .. " from AutoSwitch or another mod")
    end,
    __metatable = "protected",
})
TTD_WheelSinkSystem = readonly
g_TTD_WheelSinkSystem = readonly
print(string.format("[TTD WS] loaded version %s", _version))
