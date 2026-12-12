-- TTD Multiplayer Support v3.8
-- Author: WDmods (Ivan Weder)

TractorTerrainDynamicsMP = {}
TractorTerrainDynamicsMP.MOD_NAME = "TractorTerrainDynamicsMP"

local Shared = g_TTD_Shared

local function serverHasClients()
    if g_server == nil then return false end
    if g_server.clients == nil then return true end
    return next(g_server.clients) ~= nil
end

function TractorTerrainDynamicsMP.prerequisitesPresent(specializations)
    return true
end

function TractorTerrainDynamicsMP.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", TractorTerrainDynamicsMP)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdate", TractorTerrainDynamicsMP)
    SpecializationUtil.registerEventListener(vehicleType, "onDelete", TractorTerrainDynamicsMP)
    SpecializationUtil.registerEventListener(vehicleType, "onEnterVehicle", TractorTerrainDynamicsMP)
    SpecializationUtil.registerEventListener(vehicleType, "onLeaveVehicle", TractorTerrainDynamicsMP)
end

function TractorTerrainDynamicsMP.registerFunctions(vehicleType)
    SpecializationUtil.registerFunction(vehicleType, "syncTTDDataToClients", TractorTerrainDynamicsMP.syncTTDDataToClients)
    SpecializationUtil.registerFunction(vehicleType, "syncInitialTTDStateToClients", TractorTerrainDynamicsMP.syncInitialTTDStateToClients)
    SpecializationUtil.registerFunction(vehicleType, "broadcastGlobalMoisture", TractorTerrainDynamicsMP.broadcastGlobalMoisture)
end

function TractorTerrainDynamicsMP:onLoad(savegame)
    self.spec_tractorTerrainDynamicsMP = {
        lastSyncTime = 0,
        syncInterval = 500,
        lastMoisture = nil,
        lastSlipIntensity = nil,
        lastGroundTypeValue = nil,
        lastMaterialId = nil,
        lastState = nil,
        lastOnField = nil,
        lastNaturalFriction = nil,
        lastNaturalResistance = nil,
        lastNaturalRollingResistance = nil,
        lastTireWear = nil,
        lastClientReport = 0,
        reportInterval = 200,
        reportState = nil,
        reportMaterialId = nil,
        reportGroundTypeValue = nil,
        reportOnField = nil,
        reportMoisture = nil,
        reportSlip = nil,
        reportNaturalFriction = nil,
        reportNaturalResistance = nil,
        reportNaturalRollingResistance = nil,
        wasControlled = nil,
        profileRequested = false,
        isInitialized = true
    }
end

function TractorTerrainDynamicsMP:saveToXMLFile(xmlFile, key)
    if not self.spec_tractorTerrainDynamics then return end
    local spec = self.spec_tractorTerrainDynamics

    local moisture = nil
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        moisture = g_TTD_MoistureSystem.getStoredMoisture(self)
    end
    if not moisture and spec.groundData then
        moisture = spec.groundData.moisture
    end
    xmlFile:setFloat(key .. "#moisture", Shared.clamp(moisture or Shared.CONFIG.BASE_MOISTURE, 0.1, 0.9))

    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getGlobalMoisture then
        xmlFile:setFloat(key .. "#globalMoisture", g_TTD_MoistureSystem.getGlobalMoisture())
    end

    local difficulty = g_TTD_Shared.CONFIG.DIFFICULTY or "medium"
    xmlFile:setString("vehicles#difficulty", difficulty)
    local surfaceMode = g_TTD_Shared.CONFIG.SURFACE_MODE or "full"
    xmlFile:setString("vehicles#surfaceMode", surfaceMode)
    local deformMode = g_TTD_Shared.CONFIG.DEFORMATION_MODE or "on"
    xmlFile:setString("vehicles#deformationMode", deformMode)
    if TTD_Profile and TTD_Profile.saveVehicleProfile then
        TTD_Profile.saveVehicleProfile(self, xmlFile, key)
    end
end

function TractorTerrainDynamicsMP:broadcastGlobalMoisture()
    if not self.isServer or not g_server then return end
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getGlobalMoisture then
        g_server:broadcastEvent(TTDGlobalMoistureEvent.new(g_TTD_MoistureSystem.getGlobalMoisture()))
    end
end

function TractorTerrainDynamicsMP:onEnterVehicle(isControlling)
    local spec = self.spec_tractorTerrainDynamics
    local specMP = self.spec_tractorTerrainDynamicsMP

    if specMP then
        specMP.reportState = nil
        specMP.reportMaterialId = nil
        specMP.reportGroundTypeValue = nil
        specMP.reportOnField = nil
        specMP.reportMoisture = nil
        specMP.reportSlip = nil
        specMP.reportNaturalFriction = nil
        specMP.reportNaturalResistance = nil
        specMP.reportNaturalRollingResistance = nil
        specMP.lastClientReport = 999999
    end

    if isControlling and g_client and not g_server and spec and spec.groundData then
        local connection = g_client:getServerConnection()
        if connection and TTDVehicleEnterEvent then
            local state = "object"
            if g_TTD_StateManager and g_TTD_StateManager.getState then
                state = g_TTD_StateManager.getState(self, spec) or "object"
            end
            local moisture = 0.2
            if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
                moisture = g_TTD_MoistureSystem.getStoredMoisture(self) or 0.2
            end
            local nat = g_TTD_NaturalSystem and g_TTD_NaturalSystem.getNatural(self)
            connection:sendEvent(TTDVehicleEnterEvent.new(
                self,
                state,
                g_TTD_StateManager.getGroundType(self) or spec.groundData.groundTypeValue,
                spec.groundData.materialId,
                g_TTD_StateManager.getOnField(self),
                moisture,
                spec.groundData.slipIntensity or 0,
                nat and nat.friction,
                nat and nat.resistance,
                nat and nat.rolling
            ))
        end
    end

    if self.isServer then
        self:broadcastGlobalMoisture()
        if isControlling then
            self:syncInitialTTDStateToClients()
        end
        if TTDSettingsEvent and g_server then
            g_server:broadcastEvent(TTDSettingsEvent.new(
                g_TTD_Shared.CONFIG.DIFFICULTY or "medium",
                g_TTD_Shared.CONFIG.SURFACE_MODE or "full",
                g_TTD_Shared.CONFIG.DEFORMATION_MODE or "on"
            ))
        end
    end
end

function TractorTerrainDynamicsMP:onLeaveVehicle()
    local specMP = self.spec_tractorTerrainDynamicsMP
    if specMP then
        specMP.wasControlled = nil
    end
end

function TractorTerrainDynamicsMP:onUpdate(dt)
    if not self.spec_tractorTerrainDynamics then return end
    local spec   = self.spec_tractorTerrainDynamics
    local specMP = self.spec_tractorTerrainDynamicsMP
    if not spec or not spec.groundData or not specMP then return end

    if g_client and not g_server and not specMP.profileRequested then
        specMP.profileRequested = true
        local conn = g_client:getServerConnection()
        if conn and TTDProfileRequestEvent then
            conn:sendEvent(TTDProfileRequestEvent.new(self))
        end
    end

    if g_server == nil and g_client ~= nil then
        if TTDSurfaceReportEvent == nil then return end
        local role = Shared.getVehicleRole(self)
        if role == "trailer" or role == "implement" then return end
        -- Only the client that is actually driving this vehicle reports it.
        -- Previously EVERY client reported EVERY tractor on the map, echoing the
        -- server's own data back and fighting each other over the vehicle state.
        if not (self.getTTDIsControlled and self:getTTDIsControlled()) then return end
        specMP.lastClientReport = (specMP.lastClientReport or 0) + dt
        if specMP.lastClientReport < (specMP.reportInterval or 200) then
            return
        end
        specMP.lastClientReport = 0
        specMP.reportFloatTimer = (specMP.reportFloatTimer or 0) + (specMP.reportInterval or 200)

        local state = "object"
        if g_TTD_StateManager and g_TTD_StateManager.getState then
            state = tostring(g_TTD_StateManager.getState(self, spec) or "object")
        end
        if state == "transitioning" then
            state = specMP.lastValidReportState or "object"
        else
            specMP.lastValidReportState = state
        end
        local groundTypeValue = g_TTD_StateManager.getGroundType(self) or spec.groundData.groundTypeValue or 1
        local materialId      = spec.groundData.materialId or 0
        local onField         = g_TTD_StateManager.getOnField(self)
        local moisture        = 0.2
        if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
            moisture = g_TTD_MoistureSystem.getStoredMoisture(self) or 0.2
        else
            moisture = spec.groundData.moisture or 0.2
        end
        local slip                     = spec.groundData.slipIntensity or 0
        local nat = g_TTD_NaturalSystem and g_TTD_NaturalSystem.getNatural(self)
        local naturalFriction          = nat and nat.friction
        local naturalResistance        = nat and nat.resistance
        local naturalRollingResistance = nat and nat.rolling

        local function floatChanged(a, b, eps)
            if a == nil and b == nil then return false end
            if a == nil or b == nil then return true end
            return math.abs(a - b) > (eps or 0.002)
        end
        -- Surface/state changes go out at once; pure float drift (slip, moisture,
        -- natural friction) at most once a second.
        local discreteChanged = specMP.reportState == nil
            or state ~= specMP.reportState
            or materialId ~= specMP.reportMaterialId
            or groundTypeValue ~= specMP.reportGroundTypeValue
            or onField ~= specMP.reportOnField
        local floatsChanged = floatChanged(moisture, specMP.reportMoisture, 0.01)
            or floatChanged(slip, specMP.reportSlip, 0.02)
            or floatChanged(naturalFriction, specMP.reportNaturalFriction, 0.005)
            or floatChanged(naturalResistance, specMP.reportNaturalResistance, 0.005)
            or floatChanged(naturalRollingResistance, specMP.reportNaturalRollingResistance, 0.005)
        local changed = discreteChanged
            or (floatsChanged and specMP.reportFloatTimer >= (specMP.reportFloatInterval or 1000))
        if changed then
            specMP.reportFloatTimer = 0
            specMP.reportState                    = state
            specMP.reportMaterialId               = materialId
            specMP.reportGroundTypeValue          = groundTypeValue
            specMP.reportOnField                  = onField
            specMP.reportMoisture                 = moisture
            specMP.reportSlip                     = slip
            specMP.reportNaturalFriction          = naturalFriction
            specMP.reportNaturalResistance        = naturalResistance
            specMP.reportNaturalRollingResistance = naturalRollingResistance

            local connection = g_client:getServerConnection()
            if connection then
                connection:sendEvent(TTDSurfaceReportEvent.new(
                    self, state, groundTypeValue, materialId, onField, moisture, slip,
                    naturalFriction, naturalResistance, naturalRollingResistance
                ))
            end
        end
        return
    end

    if g_server == nil then return end

    -- Global moisture is broadcast once by TTD_MPGlobal below, not by every vehicle.

    -- Empty server: nothing to sync to, skip all the comparison work.
    if not serverHasClients() then return end

    specMP.lastSyncTime = specMP.lastSyncTime + dt
    if specMP.lastSyncTime <= specMP.syncInterval then return end
    specMP.lastSyncTime = 0

    -- Nothing to send if the TTD update hasn't run since the last check
    -- (parked / idle vehicles) and no client report came in.
    if spec.lastUpdate == specMP.lastSeenUpdate and not spec.ttdSyncDirty then return end
    specMP.lastSeenUpdate = spec.lastUpdate
    specMP.floatTimer = (specMP.floatTimer or 0) + specMP.syncInterval

    local currentMoisture = 0.2
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        currentMoisture = g_TTD_MoistureSystem.getStoredMoisture(self) or 0.15
    else
        currentMoisture = spec.groundData.moisture or 0.15
    end

    local currentSlipIntensity            = spec.groundData.slipIntensity or 0
    local currentGroundTypeValue          = g_TTD_StateManager.getGroundType(self) or spec.groundData.groundTypeValue or 1
    local currentTireWear                 = spec.groundData.tireWear or 0
    local currentMaterialId               = spec.groundData.materialId or 0
    local currentOnField                  = g_TTD_StateManager.getOnField(self)
    local nat = g_TTD_NaturalSystem and g_TTD_NaturalSystem.getNatural(self)
    local currentNaturalFriction          = (nat and nat.friction) or 0
    local currentNaturalResistance        = (nat and nat.resistance) or 0
    local currentNaturalRollingResistance = (nat and nat.rolling) or 0

    local currentState = "object"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        currentState = g_TTD_StateManager.getState(self, spec) or "object"
    else
        currentState = spec.currentTTDState or "object"
    end

    local discrete = specMP.lastState == nil
        or currentState ~= specMP.lastState
        or currentGroundTypeValue ~= specMP.lastGroundTypeValue
        or currentMaterialId ~= specMP.lastMaterialId
        or currentOnField ~= specMP.lastOnField

    local function diff(a, b, eps) return b == nil or math.abs(a - b) > eps end
    local floats = diff(currentMoisture, specMP.lastMoisture, 0.01)
        or diff(currentSlipIntensity, specMP.lastSlipIntensity, 0.02)
        or diff(currentTireWear, specMP.lastTireWear, 0.01)
        or diff(currentNaturalFriction, specMP.lastNaturalFriction, 0.005)
        or diff(currentNaturalResistance, specMP.lastNaturalResistance, 0.005)
        or diff(currentNaturalRollingResistance, specMP.lastNaturalRollingResistance, 0.005)

    -- State/surface changes go out on the next 500 ms tick; float-only drift
    -- at most once a second.
    local needsSync = discrete or (floats and specMP.floatTimer >= (specMP.floatSyncInterval or 1000))
    if not needsSync then return end

    specMP.floatTimer = 0
    spec.ttdSyncDirty = false
    specMP.lastState                    = currentState
    specMP.lastGroundTypeValue          = currentGroundTypeValue
    specMP.lastMaterialId               = currentMaterialId
    specMP.lastOnField                  = currentOnField
    specMP.lastMoisture                 = currentMoisture
    specMP.lastSlipIntensity            = currentSlipIntensity
    specMP.lastTireWear                 = currentTireWear
    specMP.lastNaturalFriction          = currentNaturalFriction
    specMP.lastNaturalResistance        = currentNaturalResistance
    specMP.lastNaturalRollingResistance = currentNaturalRollingResistance

    self:syncTTDDataToClients()
end

function TractorTerrainDynamicsMP:onDelete()
    local specMP = self.spec_tractorTerrainDynamicsMP
    if specMP then
        specMP.isInitialized = false
    end
end

function TractorTerrainDynamicsMP:syncTTDDataToClients()
    if not self.isServer or not g_server then return end
    if not serverHasClients() then return end

    local spec = self.spec_tractorTerrainDynamics
    if not spec or not spec.groundData then return end

    local tyreWear = 0
    if self.getTyreWearData then
        tyreWear = self:getTyreWearData()
    end

    local materialId = spec.groundData.materialId
    if not materialId and spec.lastWheelStates and spec.lastWheelStates.surfaces then
        local counts = {}
        for _, s in pairs(spec.lastWheelStates.surfaces) do
            if s and s.isNatural and s.materialId then
                counts[s.materialId] = (counts[s.materialId] or 0) + 1
            end
        end
        local maxCount = 0
        for id, count in pairs(counts) do
            if count > maxCount then
                maxCount = count
                materialId = id
            end
        end
    end

    local moisture = spec.groundData.moisture or 0.2
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        moisture = g_TTD_MoistureSystem.getStoredMoisture(self) or moisture
    end

    local state = spec.currentTTDState or "object"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(self, spec) or state
    end

    local nat = g_TTD_NaturalSystem and g_TTD_NaturalSystem.getNatural(self)
    g_server:broadcastEvent(TTDGroundDataEvent.new(
        self,
        moisture,
        g_TTD_StateManager.getGroundType(self) or spec.groundData.groundTypeValue,
        spec.groundData.slipIntensity,
        spec.groundData.tireWear,
        spec.groundData.averageTireWear,
        self.uytHasTyres or false,
        tyreWear,
        spec.hitchLiftFactor or 1.0,
        tostring(state),
        materialId,
        g_TTD_StateManager.getOnField(self),
        nat and nat.friction,
        nat and nat.resistance,
        nat and nat.rolling
    ))
end

function TractorTerrainDynamicsMP:syncInitialTTDStateToClients()
    self:syncTTDDataToClients()

    if g_server then
        local spec = self.spec_tractorTerrainDynamics
        if spec and spec.ttdProfile ~= nil then
            g_server:broadcastEvent(
                TTDProfileChangeEvent.new(self, spec.ttdProfile, false)
            )
        end
    end
end

-- One server-wide global-moisture broadcaster (replaces one per vehicle).
TTD_MPGlobal = { timer = 0, interval = 5000, last = nil }

function TTD_MPGlobal:update(dt)
    if g_server == nil then return end
    self.timer = self.timer + dt
    if self.timer < self.interval then return end
    self.timer = 0
    local MS = g_TTD_MoistureSystem
    if not MS or not MS.getGlobalMoisture then return end
    local env = g_currentMission and g_currentMission.environment
    if env and MS.calculateMoisture then
        MS.calculateMoisture(env, g_time)
    end
    local cur = MS.getGlobalMoisture() or 0.2
    if self.last == nil or math.abs(cur - self.last) > 0.005 then
        self.last = cur
        if TTDGlobalMoistureEvent and serverHasClients() then
            g_server:broadcastEvent(TTDGlobalMoistureEvent.new(cur))
        end
    end
end

function TTD_MPGlobal:deleteMap()
    self.timer = 0
    self.last = nil
end

addModEventListener(TTD_MPGlobal)

Player.writeStream = Utils.appendedFunction(Player.writeStream, function(player, streamId, connection)
    local Shared = g_TTD_Shared
    if not Shared then
        streamWriteString(streamId, "")
        streamWriteString(streamId, "")
        streamWriteString(streamId, "")
        return
    end
    streamWriteString(streamId, Shared.CONFIG.DIFFICULTY or "medium")
    streamWriteString(streamId, Shared.CONFIG.SURFACE_MODE or "full")
    streamWriteString(streamId, Shared.CONFIG.DEFORMATION_MODE or "on")
end)

Player.readStream = Utils.appendedFunction(Player.readStream, function(player, streamId, connection)
    local Shared = g_TTD_Shared
    if not Shared then return end
    local difficulty      = streamReadString(streamId)
    local surfaceMode     = streamReadString(streamId)
    local deformationMode = streamReadString(streamId)
    if difficulty and difficulty ~= "" then
        Shared.CONFIG.DIFFICULTY = difficulty
    end
    if surfaceMode and surfaceMode ~= "" then
        Shared.CONFIG.SURFACE_MODE = surfaceMode
    end
    if deformationMode and deformationMode ~= "" then
        Shared.CONFIG.DEFORMATION_MODE = deformationMode
    end
    if TTD_Settings and TTD_Settings.updateSettings then
        TTD_Settings:updateSettings()
    end
    print(string.format("[TTD MP] Settings received on connect: diff=%s surface=%s deform=%s",
        tostring(difficulty), tostring(surfaceMode), tostring(deformationMode)))
end)

print("[TTD MP] loaded v3.8")