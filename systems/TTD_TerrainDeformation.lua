-- TTD_TerrainDeformation.lua
-- WDmods (Ivan Weder)

TTD_TerrainDeformation = { MODULE_NAME = "TerrainDeformation", VERSION = "3.8" }

if not g_TTD_Shared then print("[TTD TD] ERROR: TTD_Shared not found"); return end
local Shared = g_TTD_Shared

local CFG = {
    DEPTH_PER_PASS        = 0.0025,
    MAX_DEPTH_PER_POINT   = 0.09,
    MIN_DEFORMATION_STEP  = 0.001,
    SEGMENT_LENGTH        = 1.0,
    DEFORMATION_SPEED     = 0.15,
    MAX_ACTIVE_POINTS     = 500,
    MOISTURE_MIN_FACTOR   = 0.2,
    MOISTURE_MAX_FACTOR   = 1.0,
    MIN_CONTACT_WIDTH     = 0.30,
    MAX_CONTACT_WIDTH     = 0.90,
    INWARD_WIDTH_RATIO    = 0.60,
    EDGE_DEPTH_RATIO      = 0.60,
    SOFT_MATERIALS = { [1]=true, [2]=true, [3]=true, [6]=true },
    MATERIAL_DEPTH_MULT = { [1]=1.30, [2]=0.90, [3]=1.40, [6]=1.10 },
}

local SEND_INTERVAL_MS = 250
local DEBUG = { ENABLED = false, LOG_POINTS = false, LOG_SEND = true, LOG_RECV = true, LOG_STATE = true, STATUS_INTERVAL_MS = 5000 }

-- weak keys: deleted/sold vehicles no longer stay referenced forever
local _lastPositions = setmetatable({}, {__mode = "k"})
local _remotePoints = {}
local _pendingPoints = {}
local _serverBroadcastPoints = {}
-- key -> buffer entry, so merging a point is O(1) instead of a linear scan
local _pendingIndex = {}
local _serverIndex = {}
local _lastSendTime, _lastServerBroadcast = 0, 0
local _cellSizeCache = nil
local _lastStatusTime = 0
local _dbg = { emitted=0, srvBcast=0, cliSend=0, recv=0 }

local function dprint(f, ...) if DEBUG.ENABLED then print("[TTD TD] "..string.format(f, ...)) end end
local function getSide()
    if g_server and g_client then return "HOST" end
    if g_server then return "DED" end
    if g_client then return "CLI" end
    return "SOLO"
end

local function clamp(v, lo, hi) v = tonumber(v) or lo; if v<lo then return lo end; if v>hi then return hi end; return v end
local function getTerrainNode() return g_currentMission and g_currentMission.terrainRootNode or g_terrainNode end

local function getCellSize()
    if _cellSizeCache then return _cellSizeCache end
    local tn = getTerrainNode()
    local u = tn and getTerrainHeightmapUnitSize and getTerrainHeightmapUnitSize(tn) or 0.5
    _cellSizeCache = math.max(0.25, tonumber(u) or 0.5)
    return _cellSizeCache
end

local function getCellCoords(x, z)
    local s = getCellSize()
    local ix = math.floor(x/s + 0.5)
    local iz = math.floor(z/s + 0.5)
    return ix*100000 + iz, ix*s, iz*s
end

local function hashNoise(x, z, seed)
    local n = math.sin(x*12.9898 + z*78.233 + (seed or 0)*37.719) * 43758.5453
    return n - math.floor(n)
end

local function wheelTouchesTerrain(w)
    if not w or not w.physics then return false end
    local p = w.physics
    if WheelContactType and WheelContactType.NONE and p.contact ~= nil then
        if WheelContactType.OBJECT and p.contact == WheelContactType.OBJECT then return false end
        return p.contact ~= WheelContactType.NONE
    end
    return p.hasGroundContact == true or p.hasSoilContact == true
end

local function contactHalfWidth(w)
    local ww = tonumber(w.width) or tonumber(w.physics and w.physics.width) or 0.5
    return math.min(CFG.MAX_CONTACT_WIDTH, math.max(CFG.MIN_CONTACT_WIDTH, ww)) * 0.5
end

local function inwardSign(veh, cx, cz, rx, rz)
    local node = veh.rootNode or (veh.components and veh.components[1] and veh.components[1].node)
    if not node or not getWorldTranslation then return 0 end
    local vx, _, vz = getWorldTranslation(node)
    if not vx then return 0 end
    local proj = (vx-cx)*rx + (vz-cz)*rz
    if math.abs(proj) < 0.05 then return 0 end
    return proj >= 0 and 1 or -1
end

local function edgeDepthFactor(n)
    n = clamp(n, 0, 1)
    local t = n*n*(3 - 2*n)
    return 1 - (1 - CFG.EDGE_DEPTH_RATIO) * t
end

local function pushToBuffer(buf, index, x, z, depth)
    local key = getCellCoords(x, z)
    local e = index[key]
    if e then
        e.depth = math.min(e.depth + depth, CFG.MAX_DEPTH_PER_POINT)
        return
    end
    if #buf >= CFG.MAX_ACTIVE_POINTS then return end
    e = { x=x, z=z, depth=depth, key=key }
    buf[#buf+1] = e
    index[key] = e
end

function TTD_TerrainDeformation.applyRemotePoint(x, z, depth)
    local tn = getTerrainNode()
    if not tn then return end
    local _, cx, cz = getCellCoords(x, z)
    local baseH = getTerrainHeightAtWorldPos(tn, cx, 0, cz)
    if not baseH then return end
    setTerrainHeightAtWorldPos(tn, cx, 0, cz, baseH - depth)
    _dbg.recv = _dbg.recv + 1
    if DEBUG.LOG_RECV then
        dprint("recv %s x=%.2f z=%.2f d=%.5f", getSide(), cx, cz, depth)
    end
end

local function computeSegmentDepth(matId, weightMod, cargoMass, speed, moistureFactor)
    local mm = CFG.MATERIAL_DEPTH_MULT[matId] or 1.0
    local cm = 1 + math.min(cargoMass/20000, 1)
    local sm = math.max(0.5, 1 - speed/40)
    return CFG.DEPTH_PER_PASS * mm * weightMod * cm * sm * moistureFactor
end

local function emitPoint(terrainRoot, cx, cz, baseH, depth)
    _dbg.emitted = _dbg.emitted + 1
    if g_server then
        setTerrainHeightAtWorldPos(terrainRoot, cx, 0, cz, baseH - depth)
        pushToBuffer(_serverBroadcastPoints, _serverIndex, cx, cz, depth)
    else
        pushToBuffer(_pendingPoints, _pendingIndex, cx, cz, depth)
    end
    if DEBUG.LOG_POINTS then
        dprint("emit %s x=%.2f z=%.2f d=%.5f", getSide(), cx, cz, depth)
    end
end

local function stampSegment(veh, w, tn, lx, lz, cx, cz, matId, weightMod, cargoMass, speed, moistF)
    local dx, dz = cx - lx, cz - lz
    local dist = math.sqrt(dx*dx + dz*dz)
    if dist < 0.001 then return end
    local fx, fz = dx/dist, dz/dist
    local rx, rz = fz, -fx
    local hw = contactHalfWidth(w)
    local ccx, ccz = (lx+cx)*0.5, (lz+cz)*0.5
    local iSign = inwardSign(veh, ccx, ccz, rx, rz)
    local iHalf = hw * CFG.INWARD_WIDTH_RATIO

    local depthJitter = 0.7 + hashNoise(ccx, ccz, 1)*0.6
    local lateralJitter = (hashNoise(ccx, ccz, 3) - 0.5) * 0.15
    local segDepth = computeSegmentDepth(matId, weightMod, cargoMass, speed, moistF) * depthJitter

    local samplesPerSide = math.max(1, math.ceil(hw / getCellSize()))
    for i = -samplesPerSide, samplesPerSide do
        local t = i / samplesPerSide
        local off = t*hw + lateralJitter
        local sideHalf = hw
        if iSign ~= 0 and off*iSign > 0 then sideHalf = iHalf end
        local norm = math.abs(off) / math.max(0.01, sideHalf)
        local cf = edgeDepthFactor(norm)
        local sx = ccx + rx*off
        local sz = ccz + rz*off
        local _, cellX, cellZ = getCellCoords(sx, sz)
        local baseH = getTerrainHeightAtWorldPos(tn, cellX, 0, cellZ)
        if baseH then emitPoint(tn, cellX, cellZ, baseH, segDepth*cf) end
    end
end

function TTD_TerrainDeformation.updateTTDVehicle(veh, spec, dt, ctx)
    if not spec or not spec.groundData then return end
    if not veh.spec_wheels then return end

    local state = "road"
    if g_TTD_StateManager and g_TTD_StateManager.getState then
        state = g_TTD_StateManager.getState(veh, spec) or "road"
    end
    if state ~= "natural" then return end
    if Shared.CONFIG.DEFORMATION_MODE == "off" then return end
    -- Multiplayer: the server is authoritative for ruts. Previously the driving
    -- client AND the server both stamped the same wheel track, so every rut was
    -- applied twice and the client also streamed its points up to the server.
    if g_server == nil then return end

    local tn = getTerrainNode()
    if not tn then return end

    local moisture = 0.2
    if g_TTD_MoistureSystem and g_TTD_MoistureSystem.getStoredMoisture then
        moisture = g_TTD_MoistureSystem.getStoredMoisture(veh) or 0.2
    end
    local moistF = CFG.MOISTURE_MIN_FACTOR + (CFG.MOISTURE_MAX_FACTOR - CFG.MOISTURE_MIN_FACTOR) * moisture
    local weightMod = (ctx and ctx.weightMod) or 1.0
    local cargoMass = (ctx and ctx.cargoMass) or 0
    local speed     = (ctx and ctx.speed) or 0

    _lastPositions[veh] = _lastPositions[veh] or {}

    for wi, w in ipairs(veh.spec_wheels.wheels) do
        local matId = w and w.physics and w.physics.densityType
        if matId and CFG.SOFT_MATERIALS[matId] and wheelTouchesTerrain(w) then
            local x, _, z = getWorldTranslation(w.repr)
            if x then
                local lp = _lastPositions[veh][wi]
                if not lp then
                    _lastPositions[veh][wi] = { x=x, z=z, nextLen = CFG.SEGMENT_LENGTH * (0.7 + math.random()*0.8) }
                else
                    local dx, dz = x-lp.x, z-lp.z
                    local d = math.sqrt(dx*dx + dz*dz)
                    if d >= lp.nextLen then
                        stampSegment(veh, w, tn, lp.x, lp.z, x, z, matId, weightMod, cargoMass, speed, moistF)
                        lp.x, lp.z = x, z
                        lp.nextLen = CFG.SEGMENT_LENGTH * (0.7 + math.random()*0.8)
                    end
                end
            end
        else
            if _lastPositions[veh] then _lastPositions[veh][wi] = nil end
        end
    end
end

function TTD_TerrainDeformation.update(_, dt)
    local step = tonumber(dt) or 0

    if g_server and #_serverBroadcastPoints > 0 then
        _lastServerBroadcast = _lastServerBroadcast + step*1000
        if _lastServerBroadcast >= SEND_INTERVAL_MS then
            _lastServerBroadcast = 0
            local n = #_serverBroadcastPoints
            if g_server.clients == nil or next(g_server.clients) ~= nil then
                g_server:broadcastEvent(TTDTerrainHeightEvent.new(_serverBroadcastPoints))
            end
            _serverBroadcastPoints = {}
            _serverIndex = {}
            _dbg.srvBcast = _dbg.srvBcast + n
            if DEBUG.LOG_SEND then dprint("broadcast %d -> clients", n) end
        end
    end

    if g_client and not g_server and #_pendingPoints > 0 then
        _lastSendTime = _lastSendTime + step*1000
        if _lastSendTime >= SEND_INTERVAL_MS then
            _lastSendTime = 0
            local c = g_client:getServerConnection()
            if c then
                local n = #_pendingPoints
                c:sendEvent(TTDTerrainHeightEvent.new(_pendingPoints))
                _pendingPoints = {}
                _pendingIndex = {}
                _dbg.cliSend = _dbg.cliSend + n
                if DEBUG.LOG_SEND then dprint("send %d -> server", n) end
            end
        end
    end

    if DEBUG.ENABLED and DEBUG.LOG_STATE then
        _lastStatusTime = _lastStatusTime + step*1000
        if _lastStatusTime >= DEBUG.STATUS_INTERVAL_MS then
            _lastStatusTime = 0
            dprint("STATUS %s pend=%d bcast=%d | emit=%d srvB=%d cliS=%d recv=%d",
                getSide(), #_pendingPoints, #_serverBroadcastPoints,
                _dbg.emitted, _dbg.srvBcast, _dbg.cliSend, _dbg.recv)
        end
    end
end

function TTD_TerrainDeformation.deleteMap()
    _lastPositions = setmetatable({}, {__mode = "k"})
    _remotePoints = {}
    _pendingPoints = {}
    _serverBroadcastPoints = {}
    _pendingIndex = {}
    _serverIndex = {}
    _lastSendTime, _lastServerBroadcast = 0, 0
    _cellSizeCache = nil
    _lastStatusTime = 0
    _dbg = { emitted=0, srvBcast=0, cliSend=0, recv=0 }
end

function TTD_TerrainDeformation.onVehicleDeleted(veh) _lastPositions[veh] = nil end

local CFG_DEFAULTS = {
    DEPTH_PER_PASS       = CFG.DEPTH_PER_PASS,
    MAX_DEPTH_PER_POINT  = CFG.MAX_DEPTH_PER_POINT,
    SEGMENT_LENGTH       = CFG.SEGMENT_LENGTH,
    DEFORMATION_SPEED    = CFG.DEFORMATION_SPEED,
    MIN_CONTACT_WIDTH    = CFG.MIN_CONTACT_WIDTH,
    MAX_CONTACT_WIDTH    = CFG.MAX_CONTACT_WIDTH,
    MOISTURE_MIN_FACTOR  = CFG.MOISTURE_MIN_FACTOR,
    MOISTURE_MAX_FACTOR  = CFG.MOISTURE_MAX_FACTOR,
}

function TTD_TerrainDeformation.getDefaults()
    return CFG_DEFAULTS
end

function TTD_TerrainDeformation.getCFG()
    return CFG
end

addModEventListener(TTD_TerrainDeformation)
local _version = TTD_TerrainDeformation.VERSION
local readonly = setmetatable({}, {
    __index = TTD_TerrainDeformation,
    __newindex = function(_, k, _)
        error("[TTD TD] read-only: " .. tostring(k), 2)
    end,
    __metatable = "protected",
})
TTD_TerrainDeformation = readonly
g_TTD_TerrainDeformation = readonly
print(string.format("[TTD TD] loaded version %s", _version))