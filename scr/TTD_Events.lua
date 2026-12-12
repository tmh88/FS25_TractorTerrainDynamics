-- TTD Network Events v3.8
-- Author: WDmods (Ivan Weder)

TTDGlobalMoistureEvent = {}
TTDGlobalMoistureEvent_mt = Class(TTDGlobalMoistureEvent, Event)

function TTDGlobalMoistureEvent.emptyNew()
    return Event.new(TTDGlobalMoistureEvent_mt)
end

function TTDGlobalMoistureEvent.new(moisture)
    local self = TTDGlobalMoistureEvent.emptyNew()
    self.moisture = moisture
    return self
end

function TTDGlobalMoistureEvent:readStream(streamId, connection)
    self.moisture = streamReadFloat32(streamId)
    self:run(connection)
end

function TTDGlobalMoistureEvent:writeStream(streamId, connection)
    streamWriteFloat32(streamId, self.moisture)
end

function TTDGlobalMoistureEvent:run(connection)
    local Shared = g_TTD_Shared
    local Internal = Shared and Shared.Modules and Shared.Modules.MoistureInternal
    if Internal then
        Internal.setGlobalMoisture(self.moisture)
    end
end

InitEventClass(TTDGlobalMoistureEvent, "TTDGlobalMoistureEvent")

TTDSurfaceReportEvent = {}
TTDSurfaceReportEvent_mt = Class(TTDSurfaceReportEvent, Event)

function TTDSurfaceReportEvent.emptyNew()
    return Event.new(TTDSurfaceReportEvent_mt)
end

function TTDSurfaceReportEvent.new(vehicle, state, groundTypeValue, materialId, onField,
    moisture, slipIntensity, naturalFriction, naturalResistance, naturalRollingResistance)
    local self = TTDSurfaceReportEvent.emptyNew()
    self.vehicle                  = vehicle
    self.state                    = tostring(state or "object")
    self.groundTypeValue          = groundTypeValue or 1
    self.materialId               = materialId
    self.onField                  = onField or false
    self.moisture                 = moisture or 0.2
    self.slipIntensity            = slipIntensity or 0
    self.naturalFriction          = naturalFriction
    self.naturalResistance        = naturalResistance
    self.naturalRollingResistance = naturalRollingResistance
    return self
end

local function writeOptUInt8(streamId, v)
    if v ~= nil then
        streamWriteBool(streamId, true)
        streamWriteUInt8(streamId, v)
    else
        streamWriteBool(streamId, false)
    end
end

local function readOptUInt8(streamId)
    if streamReadBool(streamId) then
        return streamReadUInt8(streamId)
    end
    return nil
end

local function writeOptFloat32(streamId, v)
    if v ~= nil then
        streamWriteBool(streamId, true)
        streamWriteFloat32(streamId, v)
    else
        streamWriteBool(streamId, false)
    end
end

local function readOptFloat32(streamId)
    if streamReadBool(streamId) then
        return streamReadFloat32(streamId)
    end
    return nil
end

function TTDSurfaceReportEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteString(streamId, self.state or "object")
    streamWriteUInt8(streamId, self.groundTypeValue or 1)
    writeOptUInt8(streamId, self.materialId)
    streamWriteBool(streamId, self.onField or false)
    streamWriteFloat32(streamId, self.moisture or 0.2)
    streamWriteFloat32(streamId, self.slipIntensity or 0)
    writeOptFloat32(streamId, self.naturalFriction)
    writeOptFloat32(streamId, self.naturalResistance)
    writeOptFloat32(streamId, self.naturalRollingResistance)
end

function TTDSurfaceReportEvent:readStream(streamId, connection)
    self.vehicle                  = NetworkUtil.readNodeObject(streamId)
    self.state                    = streamReadString(streamId)
    self.groundTypeValue          = streamReadUInt8(streamId)
    self.materialId               = readOptUInt8(streamId)
    self.onField                  = streamReadBool(streamId)
    self.moisture                 = streamReadFloat32(streamId)
    self.slipIntensity            = streamReadFloat32(streamId)
    self.naturalFriction          = readOptFloat32(streamId)
    self.naturalResistance        = readOptFloat32(streamId)
    self.naturalRollingResistance = readOptFloat32(streamId)
    self:run(connection)
end

function TTDSurfaceReportEvent:run(connection)
    if not g_server then return end
    local vehicle = self.vehicle
    if vehicle == nil or vehicle.spec_tractorTerrainDynamics == nil then return end
    local spec = vehicle.spec_tractorTerrainDynamics
    spec.networkSurfaceState     = self.state
    spec.networkSurfaceTimestamp = g_time
    spec.networkSurfaceData = {
        state                    = self.state,
        groundTypeValue          = self.groundTypeValue,
        materialId               = self.materialId,
        onField                  = self.onField,
        moisture                 = self.moisture,
        slipIntensity            = self.slipIntensity,
        naturalFriction          = self.naturalFriction,
        naturalResistance        = self.naturalResistance,
        naturalRollingResistance = self.naturalRollingResistance,
    }

    if not spec.groundData then spec.groundData = {} end
    local gd = spec.groundData
    gd.serverState              = self.state
    gd.groundTypeValue          = self.groundTypeValue
    gd.materialId               = self.materialId
    gd.onField                  = self.onField
    gd.slipIntensity            = self.slipIntensity
    gd.naturalFriction          = self.naturalFriction
    gd.naturalResistance        = self.naturalResistance
    gd.naturalRollingResistance = self.naturalRollingResistance

    local NS = g_TTD_NaturalSystem
    if NS and NS._setNatural and NS._clearNatural then
        if self.naturalFriction then
            NS._setNatural(vehicle,
                self.naturalFriction,
                self.naturalResistance,
                self.naturalRollingResistance,
                self.materialId)
        else
            NS._clearNatural(vehicle)
        end
    end

    local Shared = g_TTD_Shared
    local MoistureInternal = Shared and Shared.Modules and Shared.Modules.MoistureInternal
    if MoistureInternal then
        MoistureInternal.setVehicleMoisture(vehicle, self.moisture)
    end
    local StateInternal = Shared and Shared.Modules and Shared.Modules.StateInternal
    if StateInternal then
        StateInternal.setState(vehicle, self.state)
        StateInternal.setGroundType(vehicle, self.groundTypeValue)
        StateInternal.setOnField(vehicle, self.onField)
    end
    -- Don't re-broadcast to every client on every report (up to 5x/s per driver).
    -- The server's own change-detected sync in TTD_MP picks this up within 500 ms.
    spec.ttdSyncDirty = true
end

InitEventClass(TTDSurfaceReportEvent, "TTDSurfaceReportEvent")

TTDVehicleEnterEvent = {}
TTDVehicleEnterEvent_mt = Class(TTDVehicleEnterEvent, Event)

function TTDVehicleEnterEvent.emptyNew()
    return Event.new(TTDVehicleEnterEvent_mt)
end

function TTDVehicleEnterEvent.new(vehicle, state, groundTypeValue, materialId, onField,
    moisture, slipIntensity, naturalFriction, naturalResistance, naturalRollingResistance)
    local self = TTDVehicleEnterEvent.emptyNew()
    self.vehicle                  = vehicle
    self.state                    = tostring(state or "object")
    self.groundTypeValue          = groundTypeValue or 1
    self.materialId               = materialId
    self.onField                  = onField or false
    self.moisture                 = moisture or 0.2
    self.slipIntensity            = slipIntensity or 0
    self.naturalFriction          = naturalFriction
    self.naturalResistance        = naturalResistance
    self.naturalRollingResistance = naturalRollingResistance
    return self
end

function TTDVehicleEnterEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteString(streamId, self.state or "object")
    streamWriteUInt8(streamId, self.groundTypeValue or 1)
    writeOptUInt8(streamId, self.materialId)
    streamWriteBool(streamId, self.onField or false)
    streamWriteFloat32(streamId, self.moisture or 0.2)
    streamWriteFloat32(streamId, self.slipIntensity or 0)
    writeOptFloat32(streamId, self.naturalFriction)
    writeOptFloat32(streamId, self.naturalResistance)
    writeOptFloat32(streamId, self.naturalRollingResistance)
end

function TTDVehicleEnterEvent:readStream(streamId, connection)
    self.vehicle                  = NetworkUtil.readNodeObject(streamId)
    self.state                    = streamReadString(streamId)
    self.groundTypeValue          = streamReadUInt8(streamId)
    self.materialId               = readOptUInt8(streamId)
    self.onField                  = streamReadBool(streamId)
    self.moisture                 = streamReadFloat32(streamId)
    self.slipIntensity            = streamReadFloat32(streamId)
    self.naturalFriction          = readOptFloat32(streamId)
    self.naturalResistance        = readOptFloat32(streamId)
    self.naturalRollingResistance = readOptFloat32(streamId)
    self:run(connection)
end

function TTDVehicleEnterEvent:run(connection)
    if not g_server then return end
    local vehicle = self.vehicle
    if vehicle == nil or vehicle.spec_tractorTerrainDynamics == nil then return end
    local spec = vehicle.spec_tractorTerrainDynamics
    spec.networkSurfaceState     = self.state
    spec.networkSurfaceTimestamp = g_time
    spec.networkSurfaceData = {
        state                    = self.state,
        groundTypeValue          = self.groundTypeValue,
        materialId               = self.materialId,
        onField                  = self.onField,
        moisture                 = self.moisture,
        slipIntensity            = self.slipIntensity,
        naturalFriction          = self.naturalFriction,
        naturalResistance        = self.naturalResistance,
        naturalRollingResistance = self.naturalRollingResistance,
    }

    if not spec.groundData then spec.groundData = {} end
    local gd = spec.groundData
    gd.serverState              = self.state
    gd.groundTypeValue          = self.groundTypeValue
    gd.materialId               = self.materialId
    gd.onField                  = self.onField
    gd.slipIntensity            = self.slipIntensity
    gd.naturalFriction          = self.naturalFriction
    gd.naturalResistance        = self.naturalResistance
    gd.naturalRollingResistance = self.naturalRollingResistance

    local NS = g_TTD_NaturalSystem
    if NS and NS._setNatural and NS._clearNatural then
        if self.naturalFriction then
            NS._setNatural(vehicle,
                self.naturalFriction,
                self.naturalResistance,
                self.naturalRollingResistance,
                self.materialId)
        else
            NS._clearNatural(vehicle)
        end
    end

    local Shared = g_TTD_Shared
    local MoistureInternal = Shared and Shared.Modules and Shared.Modules.MoistureInternal
    if MoistureInternal then
        MoistureInternal.setVehicleMoisture(vehicle, self.moisture)
    end
    local StateInternal = Shared and Shared.Modules and Shared.Modules.StateInternal
    if StateInternal then
        StateInternal.setState(vehicle, self.state)
        StateInternal.setGroundType(vehicle, self.groundTypeValue)
        StateInternal.setOnField(vehicle, self.onField)
    end
    if vehicle.syncTTDDataToClients then
        vehicle:syncTTDDataToClients()
    end
end

InitEventClass(TTDVehicleEnterEvent, "TTDVehicleEnterEvent")

TTDGroundDataEvent = {}
TTDGroundDataEvent_mt = Class(TTDGroundDataEvent, Event)

function TTDGroundDataEvent.emptyNew()
    return Event.new(TTDGroundDataEvent_mt)
end

function TTDGroundDataEvent.new(vehicle, moisture, groundTypeValue, slipIntensity, tireWear,
    averageTireWear, uytHasTyres, tyreWear, hitchLiftFactor, currentTTDState, materialId, onField,
    naturalFriction, naturalResistance, naturalRollingResistance)
    local self = TTDGroundDataEvent.emptyNew()
    self.vehicle                       = vehicle
    self.moisture                      = moisture or 0.20
    self.groundTypeValue               = groundTypeValue or 1
    self.slipIntensity                 = slipIntensity or 0
    self.tireWear                      = tireWear or 0
    self.averageTireWear               = averageTireWear or 0
    self.uytHasTyres                   = uytHasTyres or false
    self.tyreWear                      = tyreWear or 0
    self.hitchLiftFactor               = hitchLiftFactor or 1.0
    self.currentTTDState               = tostring(currentTTDState or "object")
    self.materialId                    = materialId
    self.onField                       = onField or false
    self.naturalFriction               = naturalFriction
    self.naturalResistance             = naturalResistance
    self.naturalRollingResistance      = naturalRollingResistance
    return self
end

function TTDGroundDataEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteFloat32(streamId, self.moisture)
    streamWriteUInt8(streamId, self.groundTypeValue)
    streamWriteFloat32(streamId, self.slipIntensity)
    streamWriteFloat32(streamId, self.tireWear)
    streamWriteFloat32(streamId, self.averageTireWear)
    streamWriteBool(streamId, self.uytHasTyres)
    streamWriteUInt8(streamId, self.tyreWear or 0)
    streamWriteFloat32(streamId, self.hitchLiftFactor or 1.0)
    streamWriteString(streamId, self.currentTTDState or "object")
    writeOptUInt8(streamId, self.materialId)
    streamWriteBool(streamId, self.onField or false)
    writeOptFloat32(streamId, self.naturalFriction)
    writeOptFloat32(streamId, self.naturalResistance)
    writeOptFloat32(streamId, self.naturalRollingResistance)
end

function TTDGroundDataEvent:readStream(streamId, connection)
    self.vehicle                  = NetworkUtil.readNodeObject(streamId)
    self.moisture                 = streamReadFloat32(streamId)
    self.groundTypeValue          = streamReadUInt8(streamId)
    self.slipIntensity            = streamReadFloat32(streamId)
    self.tireWear                 = streamReadFloat32(streamId)
    self.averageTireWear          = streamReadFloat32(streamId)
    self.uytHasTyres              = streamReadBool(streamId)
    self.tyreWear                 = streamReadUInt8(streamId)
    self.hitchLiftFactor          = streamReadFloat32(streamId)
    self.currentTTDState          = streamReadString(streamId)
    self.materialId               = readOptUInt8(streamId)
    self.onField                  = streamReadBool(streamId)
    self.naturalFriction          = readOptFloat32(streamId)
    self.naturalResistance        = readOptFloat32(streamId)
    self.naturalRollingResistance = readOptFloat32(streamId)
    self:run(connection)
end

function TTDGroundDataEvent:run(connection)
    if not self.vehicle or not self.vehicle.spec_tractorTerrainDynamics then return end
    local spec = self.vehicle.spec_tractorTerrainDynamics
    if not spec.groundData then spec.groundData = {} end
    local gd = spec.groundData
    gd.groundTypeValue          = self.groundTypeValue
    gd.slipIntensity            = self.slipIntensity
    gd.tireWear                 = self.tireWear
    gd.averageTireWear          = self.averageTireWear
    gd.tyreWear                 = self.tyreWear
    gd.materialId               = self.materialId
    gd.onField                  = self.onField
    gd.naturalFriction          = self.naturalFriction
    gd.naturalResistance        = self.naturalResistance
    gd.naturalRollingResistance = self.naturalRollingResistance
    gd._ttdServerSyncTime       = g_time

    local NS = g_TTD_NaturalSystem
    if NS and NS._setNatural and NS._clearNatural then
        if self.naturalFriction then
            NS._setNatural(self.vehicle,
                self.naturalFriction,
                self.naturalResistance,
                self.naturalRollingResistance,
                self.materialId)
        else
            NS._clearNatural(self.vehicle)
        end
    end

    local Shared = g_TTD_Shared
    local MoistureInternal = Shared and Shared.Modules and Shared.Modules.MoistureInternal
    if MoistureInternal then
        MoistureInternal.setVehicleMoisture(self.vehicle, self.moisture)
    end
    gd.moisture = self.moisture

    if self.currentTTDState then
        gd.serverState = self.currentTTDState
        spec.networkSurfaceData = {
            state                    = self.currentTTDState,
            groundTypeValue          = self.groundTypeValue,
            materialId               = self.materialId,
            onField                  = self.onField,
            moisture                 = self.moisture,
            slipIntensity            = self.slipIntensity,
            naturalFriction          = self.naturalFriction,
            naturalResistance        = self.naturalResistance,
            naturalRollingResistance = self.naturalRollingResistance,
        }
        spec.networkSurfaceState     = self.currentTTDState
        spec.networkSurfaceTimestamp = g_time
        local isControlled = self.vehicle.getTTDIsControlled
            and self.vehicle:getTTDIsControlled()
        if not isControlled then
            local StateInternal = Shared and Shared.Modules and Shared.Modules.StateInternal
            if StateInternal then
                StateInternal.setState(self.vehicle, self.currentTTDState)
                StateInternal.setGroundType(self.vehicle, self.groundTypeValue)
                StateInternal.setOnField(self.vehicle, self.onField)
            end
        end
    end

    if self.hitchLiftFactor and self.vehicle.spec_attacherJoints then
        local imps = self.vehicle.spec_attacherJoints.attachedImplements
        if imps then
            for _, impl in ipairs(imps) do
                local obj = impl.object
                if obj and obj.spec_attachable then
                    local ijs = obj.spec_attachable.inputAttacherJoints
                    if ijs then
                        for _, ij in ipairs(ijs) do
                            if not ij.allowsLowering and ij.lowerTransLimitScale then
                                if not ij._ttdOriginalLowerTrans then
                                    ij._ttdOriginalLowerTrans = {unpack(ij.lowerTransLimitScale)}
                                end
                                ij.lowerTransLimitScale[1] = ij._ttdOriginalLowerTrans[1] * self.hitchLiftFactor
                                ij.lowerTransLimitScale[2] = ij._ttdOriginalLowerTrans[2] * self.hitchLiftFactor
                                ij.lowerTransLimitScale[3] = ij._ttdOriginalLowerTrans[3] * self.hitchLiftFactor
                            end
                        end
                    end
                end
            end
        end
    end
end

InitEventClass(TTDGroundDataEvent, "TTDGroundDataEvent")

TTDSettingsEvent = {}
local TTDSettingsEvent_mt = Class(TTDSettingsEvent, Event)
InitEventClass(TTDSettingsEvent, "TTDSettingsEvent")

function TTDSettingsEvent.emptyNew()
    return Event.new(TTDSettingsEvent_mt)
end

function TTDSettingsEvent.new(difficulty, surfaceMode, deformationMode)
    local self = TTDSettingsEvent.emptyNew()
    self.difficulty      = difficulty
    self.surfaceMode     = surfaceMode
    self.deformationMode = deformationMode
    return self
end

function TTDSettingsEvent:readStream(streamId, connection)
    self.difficulty      = streamReadString(streamId)
    self.surfaceMode     = streamReadString(streamId)
    self.deformationMode = streamReadString(streamId)
    self:run(connection)
end

function TTDSettingsEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.difficulty or "")
    streamWriteString(streamId, self.surfaceMode or "")
    streamWriteString(streamId, self.deformationMode or "")
end

function TTDSettingsEvent:run(connection)
    local Shared = g_TTD_Shared
    if not Shared then return end

    -- Server: only accept setting changes from an admin / the host.
    if g_server ~= nil and connection ~= nil and not connection:getIsServer() then
        if Shared.isMasterConnection and not Shared.isMasterConnection(connection) then
            print("[TTD MP] Non-admin tried to change settings, ignored.")
            return
        end
    end

    if self.difficulty and self.difficulty ~= "" then
        Shared.CONFIG.DIFFICULTY = self.difficulty
    end
    if self.surfaceMode and self.surfaceMode ~= "" then
        Shared.CONFIG.SURFACE_MODE = self.surfaceMode
    end
    if self.deformationMode and self.deformationMode ~= "" then
        Shared.CONFIG.DEFORMATION_MODE = self.deformationMode
    end

    if connection ~= nil and not connection:getIsServer() then
        if g_server then
            g_server:broadcastEvent(self)
        end
    end

    if TTD_Settings and TTD_Settings.updateSettings then
        TTD_Settings:updateSettings()
    end
end

TTDTerrainHeightEvent = {}
TTDTerrainHeightEvent_mt = Class(TTDTerrainHeightEvent, Event)

function TTDTerrainHeightEvent.emptyNew()
    return Event.new(TTDTerrainHeightEvent_mt)
end

function TTDTerrainHeightEvent.new(points)
    local self = TTDTerrainHeightEvent.emptyNew()
    self.points = points
    return self
end

function TTDTerrainHeightEvent:readStream(streamId, connection)
    local count = streamReadUInt16(streamId)
    self.points = {}
    for i = 1, count do
        self.points[i] = {
            x = streamReadFloat32(streamId),
            z = streamReadFloat32(streamId),
            depth = streamReadFloat32(streamId),
        }
    end
    self:run(connection)
end

function TTDTerrainHeightEvent:writeStream(streamId, connection)
    local count = self.points and #self.points or 0
    streamWriteUInt16(streamId, count)
    for i = 1, count do
        local p = self.points[i]
        streamWriteFloat32(streamId, p.x)
        streamWriteFloat32(streamId, p.z)
        streamWriteFloat32(streamId, p.depth)
    end
end

function TTDTerrainHeightEvent:run(connection)
    if not self.points or #self.points == 0 then return end

    if not TTD_TerrainDeformation or not TTD_TerrainDeformation.applyRemotePoint then
        return
    end

    for i = 1, #self.points do
        local p = self.points[i]
        TTD_TerrainDeformation.applyRemotePoint(p.x, p.z, p.depth)
    end
    if g_server and connection ~= nil then
        g_server:broadcastEvent(TTDTerrainHeightEvent.new(self.points))
    end
end

InitEventClass(TTDTerrainHeightEvent, "TTDTerrainHeightEvent")

TTDProfileChangeEvent = {}
TTDProfileChangeEvent_mt = Class(TTDProfileChangeEvent, Event)

function TTDProfileChangeEvent.emptyNew()
    return Event.new(TTDProfileChangeEvent_mt)
end

function TTDProfileChangeEvent.new(vehicle, profile, isReset)
    local self = TTDProfileChangeEvent.emptyNew()
    self.vehicle = vehicle
    self.profile = profile or {}
    self.isReset = isReset or false
    return self
end

function TTDProfileChangeEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteBool(streamId, self.isReset)

    local Profile = g_TTD_Profile or TTD_Profile
    for _, k in ipairs(Profile.VEHICLE_KEYS) do
        local value = self.profile[k]
        streamWriteBool(streamId, value ~= nil)
        if value ~= nil then
            streamWriteFloat32(streamId, value)
        end
    end
end

function TTDProfileChangeEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.isReset = streamReadBool(streamId)
    self.profile = {}

    local Profile = g_TTD_Profile or TTD_Profile
    for _, k in ipairs(Profile.VEHICLE_KEYS) do
        if streamReadBool(streamId) then
            self.profile[k] = streamReadFloat32(streamId)
        end
    end

    self:run(connection)
end

function TTDProfileChangeEvent:run(connection)
    if not self.vehicle or not self.vehicle.spec_tractorTerrainDynamics then
        return
    end

    local spec = self.vehicle.spec_tractorTerrainDynamics

    if g_server and connection ~= nil then
        local userManager = g_currentMission.userManager
        local user = userManager and userManager:getUserByConnection(connection)

        if user then
            local isAdmin = false

            if g_currentMission.getIsMasterUser then
                isAdmin = g_currentMission:getIsMasterUser(user)
            end
            
            if not isAdmin and g_currentMission.accessHandler
                and g_currentMission.accessHandler.getIsMasterUser then
                isAdmin = g_currentMission.accessHandler:getIsMasterUser(user)
            end

            if not isAdmin and g_TTD_Shared and g_TTD_Shared.isMasterConnection then
                isAdmin = g_TTD_Shared.isMasterConnection(connection)
            end

            if not isAdmin then
                print("[TTD MP] Non-admin tried to change profile, ignored.")
                return
            end
        end
    end

    if self.isReset then
        spec.ttdProfile = nil
    else
        spec.ttdProfile = spec.ttdProfile or {}
        for k, v in pairs(self.profile) do
            spec.ttdProfile[k] = v
        end
    end

    spec.ttdProfileDirty = true

    local NS = g_TTD_NaturalSystem
    if NS and NS.recompute then
        NS.recompute(self.vehicle)
    end

    if g_server then
        g_server:broadcastEvent(
            TTDProfileChangeEvent.new(self.vehicle, self.profile, self.isReset),
            nil,
            connection
        )
    end
end

InitEventClass(TTDProfileChangeEvent, "TTDProfileChangeEvent")

TTDProfileRequestEvent = {}
local TTDProfileRequestEvent_mt = Class(TTDProfileRequestEvent, Event)
InitEventClass(TTDProfileRequestEvent, "TTDProfileRequestEvent")

function TTDProfileRequestEvent.emptyNew()
    return Event.new(TTDProfileRequestEvent_mt)
end

function TTDProfileRequestEvent.new(vehicle)
    local self = TTDProfileRequestEvent.emptyNew()
    self.vehicle = vehicle
    return self
end

function TTDProfileRequestEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self:run(connection)
end

function TTDProfileRequestEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
end

function TTDProfileRequestEvent:run(connection)
    if not g_server or not connection then return end
    local v = self.vehicle
    if not v or not v.spec_tractorTerrainDynamics then return end
    local spec = v.spec_tractorTerrainDynamics
    local Profile = g_TTD_Profile or TTD_Profile
    if not Profile then return end
    -- Clients start with no profile, so only vehicles that actually have one
    -- need an answer, and only the client that asked needs it. Previously every
    -- joining client triggered one broadcast to ALL clients for EVERY vehicle.
    if spec.ttdProfile == nil then return end
    connection:sendEvent(TTDProfileChangeEvent.new(v, spec.ttdProfile, false))
end

print("[TTD Ev] registered v3.8")