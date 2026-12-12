-- Tractor Terrain Dynamics
-- Author: WDmods (Ivan Weder)

TractorTerrainDynamics = {}
TractorTerrainDynamics.MOD_NAME = "TractorTerrainDynamics"
TractorTerrainDynamics.VERSION = "3.8"

local Shared = g_TTD_Shared or TTD_Shared
if not Shared then
    print("[TTD] TTD_Shared not loaded!")
    return
end

local CONFIG = Shared.CONFIG
local CALC_CONSTANTS = Shared.CALCULATION_CONSTANTS
local DEBUG = Shared.DEBUG
local clamp = Shared.clamp

local MoistureSystem = g_TTD_MoistureSystem or TTD_MoistureSystem
local WheelSink = g_TTD_WheelSinkSystem or TTD_WheelSinkSystem
local SlipSystem = g_TTD_SlipSystem or TTD_SlipSystem
local StateManager = g_TTD_StateManager or TTD_StateManager
local NaturalSystem = g_TTD_NaturalSystem or TTD_NaturalSystem
local TerrainDeformation = g_TTD_TerrainDeformation or TTD_TerrainDeformation
if not MoistureSystem or not WheelSink or not SlipSystem or not StateManager or not NaturalSystem then
    print("[TTD] ERROR: Failed to load core systems!")
    return
end

print(string.format("[TTD v%s] All systems loaded", TractorTerrainDynamics.VERSION))

local Internal = {}

function Internal.update(self, dt)
    local spec = self.spec_tractorTerrainDynamics
    if spec == nil then return end
    spec._radiusSettled = false
    local isControlled = self.getTTDIsControlled and self:getTTDIsControlled() or false
	if g_TTD_Shared == nil then
        print("[TTD] WARNING: g_TTD_Shared was set to nil! Restoring...")
        g_TTD_Shared = Shared
    end

    if g_server then
        if spec.networkSurfaceState
            and (g_time - (spec.networkSurfaceTimestamp or 0)) < 3000 then
            StateManager._setState(self, spec.networkSurfaceState)
            spec.currentTTDState = spec.networkSurfaceState
        else
            StateManager.updateState(self, spec, dt)
        end

        -- updateState already analysed the wheels this tick; don't do it twice.
        if not spec.lastWheelStates or spec.lastWheelStates.lastUpdate ~= g_time then
            spec.lastWheelStates = StateManager.analyzeWheelStates(self)
        end

        if spec.groundData then
            spec.groundData.serverState = spec.currentTTDState
        end
    else
        spec.lastWheelStates = StateManager.analyzeWheelStates(self)

        if isControlled then
            StateManager.updateState(self, spec, dt)
        elseif spec.groundData and spec.groundData.serverState then
            StateManager._setState(self, spec.groundData.serverState)
            spec.currentTTDState = spec.groundData.serverState
        end
    end
    if NaturalSystem then
        NaturalSystem.updateState(self, spec)
    end
    local curStateForReset = StateManager.getState(self, spec)
    if spec._ttdNeedsReset and curStateForReset ~= "natural" then
        spec._ttdNeedsReset = false
        if self.spec_wheels then
            for i, w in ipairs(self.spec_wheels.wheels) do
                if w and w.physics then
                    local wp = w.physics
                    local origPhys = spec.myOriginalPhysics and spec.myOriginalPhysics[i]
                    if origPhys then
                        wp.frictionScale = origPhys.frictionScale or 1.0
                        wp.tireGroundFrictionCoeff = origPhys.tireGroundFriction or 1.0
                        wp.rollingResistance = origPhys.rollingResistance or 0.03
                    else
                        wp.frictionScale = 1.0
                        wp.tireGroundFrictionCoeff = 1.0
                        wp.rollingResistance = 0.03
                    end
                    wp.isFrictionDirty = true
                    wp.isPositionDirty = true
                end
            end
        end
    end
    Internal.getGroundData(self)

    if g_server then
        spec.surfaceState, spec.surfaceParams = StateManager.getSurfaceParams(self, spec)
    else
        local st = StateManager.getState(self, spec)
        local params = Shared.SURFACE_STATES and Shared.SURFACE_STATES[st]
            or (Shared.SURFACE_STATES and Shared.SURFACE_STATES.road)
        spec.surfaceState = st
        spec.surfaceParams = params
    end
    local curState = StateManager.getState(self, spec)
    local surfaceParams = spec.surfaceParams or Shared.SURFACE_STATES.road
    local shouldApplyPhysics = surfaceParams.applyPhysics or false
    local physicsIntensity  = surfaceParams.intensity or 0.0
    local mode = Shared.CONFIG.SURFACE_MODE or "full"
    if mode == "roads_only" and curState == "field" then
        if self.spec_wheels then
            for i, wheel in ipairs(self.spec_wheels.wheels) do
                if wheel and wheel.physics and wheel.ttdOriginalRadius then
                    wheel.physics.radius = wheel.ttdOriginalRadius
                    wheel.physics.isPositionDirty = true
                end
            end
        end
        Internal.restoreOriginalPhysics(self)
        spec._ttdNeedsReset = false
        return
    end
    if isControlled and DEBUG.ENABLED and DEBUG.LOG_GROUND then
        if g_time - (spec.lastGroundDebug or 0) > 5000 then
            Shared.GroundCache.debug(self)
            spec.lastGroundDebug = g_time
        end
    end
    if not shouldApplyPhysics then
        if mode ~= "roads_only" and self.spec_wheels and WheelSink then
            WheelSink.updateAllWheels(self, spec, dt)
        end
        Internal.restoreOriginalPhysics(self)
        return
    end
    if self.spec_wheels and WheelSink then
        WheelSink.updateAllWheels(self, spec, dt)
    end
    if curState == "natural" and NaturalSystem then
        NaturalSystem.applyPhysics(self, spec)
    else
        Internal.updatePhysics(self, dt, physicsIntensity)
    end
    if TerrainDeformation then
        local ctx = {
            weightMod = Shared.getVehicleWeightModifier(self),
            cargoMass = Shared.getCargoMass(self) or 0,
            speed     = math.abs(self:getLastSpeed() or 0),
        }
        TerrainDeformation.updateTTDVehicle(self, spec, dt, ctx)
    end
    -- (Removed: on a dedicated server this re-broadcast the data of EVERY
    -- vehicle on the map every 2 s. TTD_MP already syncs each vehicle when its
    -- data actually changes.)
end

local function dominantDensityType(self)
    if not self.spec_wheels then return 1 end
    local counts, best, bestN = {}, 1, 0
    for _, w in ipairs(self.spec_wheels.wheels) do
        local dt = w.physics and w.physics.densityType
        if dt then
            counts[dt] = (counts[dt] or 0) + 1
            if counts[dt] > bestN then bestN = counts[dt]; best = dt end
        end
    end
    return best
end

local function applyMoisture(self, spec)
    local gd  = spec.groundData
    local env = g_currentMission and g_currentMission.environment
    if env and MoistureSystem and MoistureSystem.getVehicleMoisture then
        local val = MoistureSystem.getVehicleMoisture(self, env, g_time)
        if val then gd.moisture = val end
    end
    gd.moisture = gd.moisture or CONFIG.BASE_MOISTURE

    if Shared.HeightCache.initialized and self.spec_wheels then
        spec.wheelMoisture = spec.wheelMoisture or {}
        local base = gd.moisture
        local depCount, hillCount = 0, 0
        for i = 1, #self.spec_wheels.wheels do
            local feature, mod = Shared.HeightCache.getTerrainFeature(self, i)
            if feature == "depression" then
                spec.wheelMoisture[i] = base * mod
                depCount = depCount + 1
            elseif feature == "hill" then
                spec.wheelMoisture[i] = base * 0.9
                hillCount = hillCount + 1
            else
                spec.wheelMoisture[i] = base
            end
        end
        local total = #self.spec_wheels.wheels
        gd.terrainFeature = "flat"
        gd.terrainMod = 1.0
        if depCount > 0 and depCount >= hillCount then
            gd.terrainFeature = "depression"
            gd.terrainMod = 1.0 + depCount / total * 0.5
        elseif hillCount > 0 then
            gd.terrainFeature = "hill"
            gd.terrainMod = 1.0 - hillCount / total * 0.3
        end
    else
        gd.terrainFeature = nil
        gd.terrainMod = nil
    end
end

local function fillFieldData(self, spec)
    local gd = spec.groundData
    applyMoisture(self, spec)
    gd.groundTypeValue = dominantDensityType(self)
    StateManager._setGroundType(self, gd.groundTypeValue)
    gd.materialId      = nil
    gd.naturalFriction          = nil
    gd.naturalResistance        = nil
    gd.naturalRollingResistance = nil
    gd.onField       = true
    StateManager._setOnField(self, true)
    gd.slipIntensity = Internal.getCurrentSlip(self)
end

local function fillRoadData(self, spec)
    local gd = spec.groundData
    applyMoisture(self, spec)
    gd.groundTypeValue = dominantDensityType(self)
    StateManager._setGroundType(self, gd.groundTypeValue)
    gd.materialId      = nil
    gd.naturalFriction          = nil
    gd.naturalResistance        = nil
    gd.naturalRollingResistance = nil
    gd.onField       = false
    StateManager._setOnField(self, false)
    gd.slipIntensity = 0.05
end

function Internal.getGroundData(self)
    local spec = self.spec_tractorTerrainDynamics
    if not spec then return end
    spec.groundData = spec.groundData or {}
    local gd = spec.groundData
    local isControlled = self.getTTDIsControlled and self:getTTDIsControlled()
    local nd = (not isControlled) and spec.networkSurfaceData or nil
    if nd and (g_time - (spec.networkSurfaceTimestamp or 0)) < 2000 then
        gd.materialId               = nd.materialId
        gd.groundTypeValue          = nd.groundTypeValue
        StateManager._setGroundType(self, nd.groundTypeValue)
        gd.onField                  = nd.onField
        StateManager._setOnField(self, nd.onField)
        gd.moisture                 = nd.moisture or gd.moisture
        gd.naturalFriction          = nd.naturalFriction
        gd.naturalResistance        = nd.naturalResistance
        gd.naturalRollingResistance = nd.naturalRollingResistance
    else
        local state = StateManager.getState(self, spec) or "road"
        if state == "field" then
            fillFieldData(self, spec)
        elseif state == "natural" and NaturalSystem then
            applyMoisture(self, spec)
            gd.groundTypeValue = dominantDensityType(self)
            StateManager._setGroundType(self, gd.groundTypeValue)
            gd.onField         = false
            StateManager._setOnField(self, false)
            gd.slipIntensity   = 0.05
            NaturalSystem.fillGroundData(self, spec)
        else
            fillRoadData(self, spec)
        end
    end

    local total, count = 0, 0
    if self.spec_wheels then
        for _, w in ipairs(self.spec_wheels.wheels) do
            if w.physics and w.physics.densityType then
                total = total + (Shared.getGroundConfig(w.physics.densityType).grip or 0.5)
                count = count + 1
            end
        end
    end
    gd.avgGrip = count > 0 and (total / count) or 0.5
end

function Internal.updatePhysics(self, dt, physicsIntensity)
    local spec = self.spec_tractorTerrainDynamics
    if not spec or not self.spec_wheels then return end
    local vehicleRole = Shared.getVehicleRole(self)
    if StateManager.getOnField(self) then
        local slipIntensity = Internal.getCurrentSlip(self)
        spec.groundData.slipIntensity = slipIntensity

        if vehicleRole == "puller" and self.getAttachedImplements then
            local implements = self:getAttachedImplements()
            if implements then
                for _, impl in ipairs(implements) do
                    if impl.object and impl.object.spec_wheels then
                        local role = Shared.getVehicleRole(impl.object)
                        if role == "trailer" or role == "implement" then
                            local TrailerResistance = g_TTD_TrailerResistance or TTD_TrailerResistance
                            if TrailerResistance then
                                TrailerResistance.apply(impl.object, slipIntensity)
                            end
                        end
                    end
                end
            end
        end
    end

    if vehicleRole == "puller" then
        local slipIntensity = spec.groundData.slipIntensity or 0.05
        local baseResistance = Internal.getTractorBaseResistance(self)
        Internal.applySlip(self, slipIntensity, physicsIntensity, baseResistance)
    end
end

function Internal.applySlip(self, slipIntensity, physicsIntensity, baseResistance)
    physicsIntensity = physicsIntensity or 1.0
    baseResistance = baseResistance or 0.40
    if not self.spec_wheels then return end

    local spec = self.spec_tractorTerrainDynamics
    if not spec or not spec.groundData then return end

    local PA = Shared.CONFIG.FRICTION_PHYSICS.PHYSICS_APPLICATION
    local hasImplement = Shared.hasAttachedImplements(self)
    local groundType = StateManager.getGroundType(self) or 5
    local moisture = MoistureSystem.getStoredMoisture(self)
    if not moisture then
        moisture = spec.groundData.moisture or 0.2
    end

    slipIntensity = slipIntensity * physicsIntensity

    if spec.trailerResistanceEffect then
        slipIntensity = slipIntensity + spec.trailerResistanceEffect
        spec.trailerResistanceEffect = spec.trailerResistanceEffect * 0.8
        if spec.trailerResistanceEffect < 0.05 then
            spec.trailerResistanceEffect = nil
        end
    end

    local trailerCount = 0
    if self.getAttachedImplements then
        local implements = self:getAttachedImplements()
        if implements then
            for _, impl in ipairs(implements) do
                if impl.object and Shared.getVehicleRole(impl.object) == "trailer" then
                    trailerCount = trailerCount + 1
                end
            end
        end
    end

    local multipliers = SlipSystem.getPhysicsMultipliers(
        slipIntensity, moisture, groundType, hasImplement, trailerCount, baseResistance, self
    )

    spec.computed = spec.computed or {}
    spec.computed.friction = multipliers.friction
    spec.computed.rolling = multipliers.rolling
    spec.computed.slip = slipIntensity
    spec.computed.baseResistance = baseResistance

    local wearMod = Shared.getWearModifier(self)
    if wearMod and wearMod ~= 1.0 then
        multipliers.friction = multipliers.friction * wearMod
        multipliers.friction = Shared.clamp(multipliers.friction, PA.MIN_FRICTION, PA.MAX_FRICTION)
    end

    local sinkPercent = WheelSink.getAverageSink(self)
    local engineEffects = SlipSystem.getEngineEffects(slipIntensity, hasImplement, sinkPercent, self)

    if not spec.cachedDrivenWheels then
        spec.cachedDrivenWheels = Shared.getDrivenWheels(self)
    end
    local drivenWheelIndices = spec.cachedDrivenSet
    if not drivenWheelIndices then
        drivenWheelIndices = {}
        for _, idx in ipairs(spec.cachedDrivenWheels) do
            drivenWheelIndices[idx] = true
        end
        spec.cachedDrivenSet = drivenWheelIndices
    end

    SlipSystem.applyMultipliersToWheels(
        self, multipliers, drivenWheelIndices, PA.ROLLING_INTERP_SPEED, PA.FRICTION_INTERP_SPEED
    )
end

function Internal.getTractorBaseResistance(self)
    local spec = self.spec_tractorTerrainDynamics
    if not spec then return 0 end
    if not StateManager.getOnField(self) then return 0 end
    local groundType = StateManager.getGroundType(self) or 5
    local config = Shared.getGroundConfig(groundType)
    local groundResistance = config.resistanceMultiplier or 0.40
    local weightModifier = Shared.getVehicleWeightModifier(self)
    local chassisModifier = Shared.getWheelResistanceModifier(self) or 1.0
    local wearModifier = Shared.getWearModifier(self) or 1.0
    local sinkPercent = WheelSink.getAverageSink(self)
    local sinkModifier = 1.0 + (sinkPercent / 100) * 1.5
    local total = groundResistance * weightModifier * chassisModifier * sinkModifier * wearModifier
    return clamp(total, 0.03, 2.0)
end

function Internal.getCurrentSlip(self)
    if not SlipSystem then return 0.05 end
    return SlipSystem.getCurrentSlip(self, self.spec_tractorTerrainDynamics.groundData)
end

function Internal.getTyreWearData(self)
    if g_client and not g_server then
        local spec = self.spec_tractorTerrainDynamics
        return spec and spec.groundData and spec.groundData.tyreWear or 0
    end
    if not self.spec_wheels or self.uytHasTyres ~= true then return 0 end
    local multiplier = self.uytMultiplier or 1.0
    local maxWear = 0
    for _, wheel in ipairs(self.spec_wheels.wheels) do
        if wheel.uytTravelledDist and wheel.uytTravelledDist > 0 and wheel.physics then
            local perimeter = 6.28 * (wheel.physics.radius or 0.8)
            local maxRevolutions = math.max(240000 * multiplier / perimeter, 1)
            local wear = clamp((wheel.uytTravelledDist / perimeter) / maxRevolutions, 0, 1)
            maxWear = math.max(maxWear, wear)
        end
    end
    return math.floor(maxWear * 100)
end

function TractorTerrainDynamics.prerequisitesPresent(specializations)
    return true
end

function TractorTerrainDynamics.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", TractorTerrainDynamics)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdate", TractorTerrainDynamics)
    SpecializationUtil.registerEventListener(vehicleType, "onDelete", TractorTerrainDynamics)
    SpecializationUtil.registerEventListener(vehicleType, "onPostAttachImplement", TractorTerrainDynamics)
end

function TractorTerrainDynamics.registerFunctions(vehicleType)
    local functions = {
        "getSharedData",
        "getTTDDataForHUD",
        "getTTDIsControlled",
        "getIsTTDAIActive",
        "getAverageSink",
        "getWheelSinkPercent",
        "getTyreWearData",
    }
    for _, funcName in ipairs(functions) do
        SpecializationUtil.registerFunction(vehicleType, funcName, TractorTerrainDynamics[funcName])
    end
end

function TractorTerrainDynamics:getSharedData()
    local spec = self.spec_tractorTerrainDynamics
    if not spec or not spec.groundData then return nil end
    return {
        moisture = MoistureSystem.getStoredMoisture(self) or spec.groundData.moisture or 0.2,
        onField = StateManager.getOnField(self),
        slip = spec.groundData.slipIntensity or 0,
        groundType = StateManager.getGroundType(self) or 5,
        currentState = StateManager.getState(self, spec) or "unknown",
        sink = WheelSink and WheelSink.getAverageSink(self) or 0,
    }
end

function TractorTerrainDynamics:getTTDDataForHUD()
    local spec = self.spec_tractorTerrainDynamics
    if not spec or not spec.groundData then return nil end
    local gd = spec.groundData
    local state = StateManager.getState(self, spec) or "road"
    local grip, resistance
    if state == "natural" and NaturalSystem then
        local nat = NaturalSystem and NaturalSystem.getNatural(self)
        grip = ((nat and nat.friction) or 0.85) * 100
        resistance = ((nat and nat.rolling) or (nat and nat.resistance) or 0.15) * 100
    elseif state == "road" or state == "object" or state == "transitioning" then
        local gt = StateManager.getGroundType(self) or 0
        local cfg = Shared.getGroundConfig(gt)
        local moist = MoistureSystem.getStoredMoisture(self) or gd.moisture or 0.2
        grip = (cfg.grip or 0.9) * 100
        if moist > 0.5 then
            local wetFactor = math.min((moist - 0.5) / 0.5, 1.0)
            grip = grip * (1.0 - wetFactor * 0.15)
        end
        resistance = (cfg.resistanceMultiplier or 0.05) * 100
    else
        local computed = spec.computed or {}
        grip = (computed.friction or 0.7) * 100
        resistance = (computed.rolling or 0.4) * 100
    end
    local moisture = MoistureSystem.getStoredMoisture(self) or gd.moisture or 0
    return {
        moisture   = math.floor(moisture * 100),
        groundGrip = math.floor(clamp(grip, 0, 100)),
        actualGrip = math.floor(clamp(grip, 0, 100)),
        resistance = math.floor(clamp(resistance, 0, 100)),
        sink       = math.floor(WheelSink.getAverageSink(self) or 0),
        tyreWear   = gd.tyreWear or Internal.getTyreWearData(self) or 0,
    }
end

function TractorTerrainDynamics:getTTDIsControlled()
    if not Shared.isValidTTDVehicle(self) then return false end
    if g_currentMission.controlledVehicle == self then return true end
    if self.getIsEntered and self:getIsEntered() then return true end
    if g_client and not g_server and g_localPlayer then
        if g_localPlayer:getCurrentVehicle() == self then return true end
    end
    return false
end

function TractorTerrainDynamics:getIsTTDAIActive()
    if self.getIsAIActive then
        return self:getIsAIActive() == true
    end
    if self._ttdAITime and (g_time - self._ttdAITime) < 1000 then
        return self._ttdAIValue
    end
    local aiSystem = g_currentMission and g_currentMission.aiSystem
    if not aiSystem then
        self._ttdAIValue = false
        self._ttdAITime = g_time
        return false
    end
    local jobs = aiSystem:getActiveJobs()
    for _, job in ipairs(jobs) do
        if job.vehicleParameter and job.vehicleParameter:getVehicle() == self then
            self._ttdAIValue = true
            self._ttdAITime = g_time
            return true
        end
    end
    self._ttdAIValue = false
    self._ttdAITime = g_time
    return false
end

function TractorTerrainDynamics:getAverageSink()
    return WheelSink and WheelSink.getAverageSink(self) or 0
end

function TractorTerrainDynamics:getWheelSinkPercent(wheel)
    return WheelSink and WheelSink.getWheelSinkPercent(wheel) or 0
end

function TractorTerrainDynamics:getTyreWearData()
    return Internal.getTyreWearData(self)
end

function TractorTerrainDynamics:onLoad(savegame)
    local spec = {
        groundData = {
            moisture = CONFIG.BASE_MOISTURE,
            groundTypeValue = nil,
            slipIntensity = 0.05,
            materialId = nil,
            onField = false,
            naturalFriction = nil,
            naturalResistance = nil,
            naturalRollingResistance = nil,
			terrainFeature = "flat",
			terrainMod = 1.0,
        },
        lastUpdate = 0,
        updateInterval = 500,
        isActive = true,
        lastMultiplierCheck = 0,
        groupRecoveryState = {
            isActive = false,
            startTime = nil,
            triggerWheelCount = 0,
            recoveryTriggered = false,
            lastActivationTime = 0,
        },
        myOriginalPhysics = {},
        originalPhysics = {},
        wheelMoisture = {},
        cachedDrivenWheels = nil,
        currentTTDState = "road",
        trailerResistanceEffect = nil,
        lastGroundDebug = 0,
        ttdProfile = nil,
        ttdProfileDirty = false,
        computed = { friction = 0.7, rolling = 0.4, slip = 0.05, baseResistance = 0.4 },
        _ttdNeedsReset = false,
    }

    self.spec_tractorTerrainDynamics = spec

    if self.spec_wheels then
        for i, wheel in ipairs(self.spec_wheels.wheels) do
            if wheel and wheel.physics then
                wheel.ttdOriginalRadius = wheel.physics.radius
                local wp = wheel.physics
                spec.myOriginalPhysics[i] = {
                    rollingResistance = wp.rollingResistance or 1.0,
                    frictionScale = wp.frictionScale or 1.0,
                    tireGroundFriction = wp.tireGroundFrictionCoeff or 1.0,
                    rotationDamping = wp.rotationDamping or 0.2,
                    maxLongStiffness = wp.maxLongStiffness or 1.0,
                    maxLatStiffness = wp.maxLatStiffness or 1.0,
                    radius = wp.radius,
                }
            end
        end
    end

    if savegame then
        MoistureSystem.loadMoistureData(savegame, self,
            savegame.key .. ".tractorTerrainDynamicsMP")
        local Profile = g_TTD_Profile or TTD_Profile
        if g_server and Profile and Profile.loadVehicleProfile then
            Profile.loadVehicleProfile(self, savegame.xmlFile,
                savegame.key .. ".tractorTerrainDynamicsMP")
        end
        local wheelsKey = savegame.key .. ".wheels"
        self.uytMultiplier = savegame.xmlFile:getFloat(wheelsKey .. "#uytDistanceMultiplier") or 1.0
        if g_server then
            local diff = savegame.xmlFile:getString("vehicles#difficulty")
            if diff and diff ~= "" then
                Shared.CONFIG.DIFFICULTY = diff
            end

            local surfMode = savegame.xmlFile:getString("vehicles#surfaceMode")
            if surfMode and surfMode ~= "" then
                Shared.CONFIG.SURFACE_MODE = surfMode
            end

            local deformMode = savegame.xmlFile:getString("vehicles#deformationMode")
            if deformMode and deformMode ~= "" then
                Shared.CONFIG.DEFORMATION_MODE = deformMode
            end
        end
    else
        spec.ttdProfile = nil
        spec.ttdProfileDirty = false
    end
end

function TractorTerrainDynamics:onDelete()
    local spec = self.spec_tractorTerrainDynamics
    if spec then
        Internal.restoreOriginalPhysics(self)
        self.spec_tractorTerrainDynamics = nil
    end
end

-- UYT distance multiplier lives in the savegame's vehicles.xml. It used to be
-- re-read from disk every 4 s by EVERY active vehicle (a full parse of what can
-- be a multi-MB file), which caused regular hitches on servers. Now it is read
-- at most once every 2 minutes for the whole mission, and only if UYT is in use.
local UYT_REFRESH_MS = 120000
local _uytCache = { value = nil, time = nil }

local function getSavegameUytMultiplier()
    local now = g_time
    if _uytCache.time ~= nil and (now - _uytCache.time) < UYT_REFRESH_MS then
        return _uytCache.value
    end
    _uytCache.time = now
    local mi = g_currentMission and g_currentMission.missionInfo
    local dir = mi and mi.savegameDirectory
    if not dir then return _uytCache.value end
    local path = dir .. "/vehicles.xml"
    if not fileExists(path) then return _uytCache.value end
    local xml = loadXMLFile("UYT", path)
    if xml and xml ~= 0 then
        local mult = getXMLFloat(xml, "vehicles#uytDistanceMultiplier")
        if mult and mult > 0 then _uytCache.value = mult end
        delete(xml)
    end
    return _uytCache.value
end

local IDLE_UPDATE_INTERVAL = 4000   -- ms, parked vehicles with nobody in them
local NETWORK_STATE_TTL    = 3000   -- ms, how long a client surface report counts

function TractorTerrainDynamics:onUpdate(dt, isActiveForInput, isActiveForInputIgnoreSelection, isSelected)
    local spec = self.spec_tractorTerrainDynamics
    if not spec or not spec.isActive then return end

    -- Ease wheel radius back to normal off-field. Once every wheel is back at
    -- its target this is skipped until the next TTD update moves a wheel again
    -- (it used to loop every wheel of every vehicle every frame).
    if not spec._radiusSettled then
        local curStateForUpdate = StateManager.getState(self, spec)
        if curStateForUpdate and curStateForUpdate ~= "field" and self.spec_wheels then
            local anyMoving = false
            for i, wheel in ipairs(self.spec_wheels.wheels) do
                if wheel and wheel.physics and wheel.ttdOriginalRadius and wheel.ttdOriginalRadius >= 0.35 then
                    local wp = wheel.physics
                    local targetR = wheel.ttdOriginalRadius
                    if wheel.uytWearMultiplier then
                        targetR = targetR * wheel.uytWearMultiplier
                    end
                    local curR = wp.radius
                    if math.abs(curR - targetR) > 0.0005 then
                        anyMoving = true
                        local newR = curR + (targetR - curR) * 0.1
                        if math.abs(newR - targetR) < 0.0005 then
                            newR = targetR
                        end
                        wp.radius = newR
                        wp.isPositionDirty = true
                    end
                end
            end
            if not anyMoving then
                spec._radiusSettled = true
            end
        end
    end

    local now = g_time
    if now - spec.lastUpdate < spec.updateInterval then return end

    -- Someone driving (locally, or a remote player as seen by the server) or AI.
    local hasDriver = (g_currentMission.controlledVehicle == self)
        or (self.getIsEntered and self:getIsEntered())
        or (self.getIsControlled and self:getIsControlled())
        or false
    local hasAI = false
    if not hasDriver then
        if self.getIsAIActive then
            hasAI = self:getIsAIActive() == true
        else
            if not self._ttdAITime or now - self._ttdAITime > 1000 then
                self._ttdAIValue = false
                local aiSystem = g_currentMission and g_currentMission.aiSystem
                if aiSystem then
                    local jobs = aiSystem:getActiveJobs()
                    for _, job in ipairs(jobs) do
                        if job.vehicleParameter and job.vehicleParameter:getVehicle() == self then
                            self._ttdAIValue = true
                            break
                        end
                    end
                end
                self._ttdAITime = now
            end
            hasAI = self._ttdAIValue == true
        end
    end

    -- Parked, empty vehicles (and implements standing still) tick much less often.
    local interval = spec.updateInterval
    if not hasDriver and not hasAI then
        local speed = self.getLastSpeed and math.abs(self:getLastSpeed() or 0) or 0
        if speed < 0.5 then
            interval = IDLE_UPDATE_INTERVAL
        end
    end
    if now - spec.lastUpdate < interval then return end

    local needsUpdate = hasDriver or hasAI

    if not needsUpdate and self.spec_wheels then
        for _, wheel in ipairs(self.spec_wheels.wheels) do
            if wheel and wheel.physics and wheel.physics.densityType and wheel.physics.densityType > 1 then
                needsUpdate = true
                break
            end
        end
    end

    if not needsUpdate and self.attacherVehicle and self.attacherVehicle.spec_tractorTerrainDynamics then
        local tvSpec = self.attacherVehicle.spec_tractorTerrainDynamics
        local tvState = StateManager.getState(self.attacherVehicle, tvSpec)
        if tvState == "field" then
            needsUpdate = true
        end
    end

    if not needsUpdate and self.spec_wheels then
        for _, wheel in ipairs(self.spec_wheels.wheels) do
            if wheel and wheel.physics and wheel.ttdOriginalRadius then
                if math.abs(wheel.physics.radius - wheel.ttdOriginalRadius) > 0.005 then
                    needsUpdate = true
                    break
                end
            end
        end
    end

    -- A recent surface report from the driving client. (Used to be "has ever
    -- received one", which kept every vehicle ever driven updating forever.)
    if not needsUpdate and g_server and spec.networkSurfaceState ~= nil
        and (now - (spec.networkSurfaceTimestamp or 0)) < NETWORK_STATE_TTL then
        needsUpdate = true
    end

    if not needsUpdate then return end

    spec.lastUpdate = now
    Internal.update(self, dt)

    if self.uytHasTyres and (not spec.lastMultiplierCheck or now - spec.lastMultiplierCheck > 4000) then
        spec.lastMultiplierCheck = now
        local mult = getSavegameUytMultiplier()
        if mult and mult > 0 and mult ~= self.uytMultiplier then
            self.uytMultiplier = mult
        end
    end
end

function TractorTerrainDynamics:onPostAttachImplement(object, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    if object and object.spec_attachable then
        WheelSink.adjustHydraulicLimits(object, object.spec_tractorTerrainDynamics or {})
    end
    if object and object.spec_attacherJoints then
        local role = Shared.getVehicleRole(object)
        WheelSink.adjustTwoPointHitch(self, self.spec_tractorTerrainDynamics, role)
    end
end

function Internal.restoreOriginalPhysics(self)
    local spec = self.spec_tractorTerrainDynamics
    if not spec or not spec.myOriginalPhysics or not self.spec_wheels then return end

    for i, wheel in ipairs(self.spec_wheels.wheels) do
        if wheel and wheel.physics and spec.myOriginalPhysics[i] then
            local wp = wheel.physics
            local original = spec.myOriginalPhysics[i]
            wp.rollingResistance = original.rollingResistance or 0.03
            wp.frictionScale = original.frictionScale or 1.0
            wp.tireGroundFrictionCoeff = original.tireGroundFriction or 1.0
            wp.rotationDamping = original.rotationDamping or 0.2
            wp.isFrictionDirty = true
            wp.isPositionDirty = true
        end
    end

    WheelSink.restoreHydraulicLimits(self)

    if self.spec_motorized and self.spec_motorized.motor then
        local motor = self.spec_motorized.motor
        if motor.ttdOriginalValues then
            motor.loadPercentage = motor.ttdOriginalValues.originalLoad or 20
            motor.consumptionMultiplier = motor.ttdOriginalValues.consumptionMultiplier or 1.0
        end
    end
end

function TractorTerrainDynamics:getChassisType() return Shared.getChassisType(self) end
function TractorTerrainDynamics:getDrivenWheels() return Shared.getDrivenWheels(self) end
function TractorTerrainDynamics:isWheelDriven(wheelIndex) return Shared.isWheelDriven(self, wheelIndex) end
function TractorTerrainDynamics:getVehicleRole() return Shared.getVehicleRole(self) end
function TractorTerrainDynamics:isValidTTDVehicle() return Shared.isValidTTDVehicle(self) end
function TractorTerrainDynamics:hasAttachedImplements() return Shared.hasAttachedImplements(self) end
function TractorTerrainDynamics:getCargoMass() return Shared.getCargoMass(self) end

print(string.format("[TTD v%s] Main module loaded", TractorTerrainDynamics.VERSION))