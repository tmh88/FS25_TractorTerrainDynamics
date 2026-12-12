-- Author: WDmods (Ivan Weder)

TractorTerrainDynamicsHUD = {}
TractorTerrainDynamicsHUD.MOD_NAME = "TractorTerrainDynamicsHUD"

local ModDirectory = g_currentModDirectory or ""
local ttdAtlasXmlPath = ModDirectory .. "hud/TTD_icons.xml"
local ttdAtlasPrefix = "ttd"
TractorTerrainDynamicsHUD.CONFIG_FILENAME = getUserProfileAppPath() .. "modSettings/TTD_HUD_Settings.xml"
TractorTerrainDynamicsHUD.lastUIScale = nil

local PX = 1.0 / 1920
local PY = 1.0 / 1080

TractorTerrainDynamicsHUD.ANCHOR = { x = 0.415, y = 0.0 }

TractorTerrainDynamicsHUD.DEFAULT_POSITION = {x = 1585 * PX, y = 300 * PY}
TractorTerrainDynamicsHUD.DEFAULT_SIZE = {width = 327 * PX, height = 33 * PY}
TractorTerrainDynamicsHUD.ICON_SIZE = {width = 16 * PX, height = 16 * PY}
TractorTerrainDynamicsHUD.TEXT_SIZE = 10 * PY

TractorTerrainDynamicsHUD.ICON_OFFSETS = {
    moisture = {x = 5 * PX, y = (33 * PY - 16 * PY) / 2},
    sink = {x = 70 * PX, y = (33 * PY - 16 * PY) / 2},
    slip = {x = 135 * PX, y = (33 * PY - 16 * PY) / 2},
    resistance = {x = 200 * PX, y = (33 * PY - 16 * PY) / 2},
    tyreWear = {x = 260 * PX, y = (33 * PY - 16 * PY) / 2}
}

TractorTerrainDynamicsHUD.TEXT_OFFSETS = {
    moisture = {x = 25 * PX, y = (33 * PY - 10 * PY) / 2},
    sink = {x = 90 * PX, y = (33 * PY - 10 * PY) / 2},
    slip = {x = 155 * PX, y = (33 * PY - 10 * PY) / 2},
    resistance = {x = 220 * PX, y = (33 * PY - 10 * PY) / 2},
    tyreWear = {x = 280 * PX, y = (33 * PY - 10 * PY) / 2}
}

TractorTerrainDynamicsHUD.SEPARATOR_POSITIONS = {
    {x = 60 * PX, y = (33 * PY - 18 * PY) / 2},
    {x = 125 * PX, y = (33 * PY - 18 * PY) / 2},
    {x = 190 * PX, y = (33 * PY - 18 * PY) / 2},
    {x = 255 * PX, y = (33 * PY - 18 * PY) / 2}
}

TractorTerrainDynamicsHUD.IS_ENABLED = true
TractorTerrainDynamicsHUD.isPositioningMode = false
TractorTerrainDynamicsHUD.isDragging = false
TractorTerrainDynamicsHUD.isAnchored = true

local ttdIconsInitialized = false

g_ttdHUD = TractorTerrainDynamicsHUD

function TractorTerrainDynamicsHUD:getUIScale()
    local uiScale = 1.0
    if g_gameSettings ~= nil and type(g_gameSettings.uiScale) == "number" then
        uiScale = g_gameSettings.uiScale
    elseif g_currentMission ~= nil and g_currentMission.hud ~= nil
       and type(g_currentMission.hud.uiScale) == "number" then
        uiScale = g_currentMission.hud.uiScale
    end
    if uiScale < 0.5 then uiScale = 0.5 end
    if uiScale > 1.5 then uiScale = 1.5 end
    return uiScale
end

function TractorTerrainDynamicsHUD:isGameHudVisible()
    local hud = g_currentMission and g_currentMission.hud
    if not hud then return true end
    if hud.isVisible ~= nil then return hud.isVisible end
    return true
end

function TractorTerrainDynamicsHUD:getHudPosition()
    local uiScale = self:getUIScale()
    local hudW = TractorTerrainDynamicsHUD.DEFAULT_SIZE.width * uiScale
    local hudH = TractorTerrainDynamicsHUD.DEFAULT_SIZE.height * uiScale

    if TractorTerrainDynamicsHUD.isAnchored then
        return TractorTerrainDynamicsHUD.ANCHOR.x,
               TractorTerrainDynamicsHUD.ANCHOR.y,
               hudW, hudH
    else
        return TractorTerrainDynamicsHUD.DEFAULT_POSITION.x,
               TractorTerrainDynamicsHUD.DEFAULT_POSITION.y,
               hudW, hudH
    end
end

function TractorTerrainDynamicsHUD:getTyreWearColor(wearPercent)
    local wear = wearPercent / 100
    if wear < 0.3 then return {0.2, 0.8, 0.2, 1} end
    if wear < 0.6 then return {1.0, 0.8, 0.2, 1} end
    return {1.0, 0.3, 0.3, 1}
end

function TractorTerrainDynamicsHUD:getMoistureColor(moisturePercent)
    local moisture = moisturePercent / 100
    if moisture < 0.2 then
        local factor = moisture / 0.2
        return {0.5 + 0.3 * factor, 0.8 + 0.1 * factor, 1.0, 1}
    elseif moisture < 0.5 then
        local factor = (moisture - 0.2) / 0.3
        return {0.8 + 0.2 * factor, 0.9 - 0.1 * factor, 1.0 - 0.5 * factor, 1}
    elseif moisture < 0.8 then
        local factor = (moisture - 0.5) / 0.3
        return {1.0, 0.8 - 0.3 * factor, 0.5 - 0.3 * factor, 1}
    else
        local factor = math.min((moisture - 0.8) / 0.15, 1.0)
        return {1.0 - 0.2 * factor, 0.5 - 0.3 * factor, 0.2 - 0.1 * factor, 1}
    end
end

function TractorTerrainDynamicsHUD:getGripColor(gripPercent)
    if gripPercent > 70 then return {0.2, 0.8, 0.2, 1} end
    if gripPercent > 40 then return {1.0, 0.8, 0.2, 1} end
    return {1.0, 0.3, 0.3, 1}
end

function TractorTerrainDynamicsHUD:getResistanceColor(resistancePercent)
    if not resistancePercent then return {1.0, 1.0, 1.0, 1} end
    if resistancePercent < 25 then return {0.2, 0.8, 0.2, 1} end
    if resistancePercent < 50 then return {0.5, 0.8, 0.2, 1} end
    if resistancePercent < 65 then return {1.0, 0.8, 0.2, 1} end
    if resistancePercent < 80 then return {1.0, 0.5, 0.0, 1} end
    return {1.0, 0.3, 0.3, 1}
end

function TractorTerrainDynamicsHUD.savePosition()
    createFolder(getUserProfileAppPath() .. "modSettings/")
    local xmlFile = createXMLFile("TTDHUDPositionXML", TractorTerrainDynamicsHUD.CONFIG_FILENAME, "ttdHudSettings")
    if xmlFile then
        setXMLFloat(xmlFile, "ttdHudSettings.position.x", TractorTerrainDynamicsHUD.DEFAULT_POSITION.x)
        setXMLFloat(xmlFile, "ttdHudSettings.position.y", TractorTerrainDynamicsHUD.DEFAULT_POSITION.y)
        setXMLFloat(xmlFile, "ttdHudSettings.anchor.x", TractorTerrainDynamicsHUD.ANCHOR.x)
        setXMLFloat(xmlFile, "ttdHudSettings.anchor.y", TractorTerrainDynamicsHUD.ANCHOR.y)
        setXMLBool(xmlFile, "ttdHudSettings.anchored", TractorTerrainDynamicsHUD.isAnchored)
        setXMLBool(xmlFile, "ttdHudSettings.enabled", TractorTerrainDynamicsHUD.IS_ENABLED)
        saveXMLFile(xmlFile)
        delete(xmlFile)
    end
end

function TractorTerrainDynamicsHUD.loadSavedPosition()
    if fileExists(TractorTerrainDynamicsHUD.CONFIG_FILENAME) then
        local xmlFile = loadXMLFile("TTDHUDPositionXML", TractorTerrainDynamicsHUD.CONFIG_FILENAME)
        if xmlFile then
            TractorTerrainDynamicsHUD.DEFAULT_POSITION.x = getXMLFloat(xmlFile, "ttdHudSettings.position.x") or TractorTerrainDynamicsHUD.DEFAULT_POSITION.x
            TractorTerrainDynamicsHUD.DEFAULT_POSITION.y = getXMLFloat(xmlFile, "ttdHudSettings.position.y") or TractorTerrainDynamicsHUD.DEFAULT_POSITION.y
            TractorTerrainDynamicsHUD.ANCHOR.x = getXMLFloat(xmlFile, "ttdHudSettings.anchor.x") or TractorTerrainDynamicsHUD.ANCHOR.x
            TractorTerrainDynamicsHUD.ANCHOR.y = getXMLFloat(xmlFile, "ttdHudSettings.anchor.y") or TractorTerrainDynamicsHUD.ANCHOR.y
            TractorTerrainDynamicsHUD.isAnchored = Utils.getNoNil(getXMLBool(xmlFile, "ttdHudSettings.anchored"), true)
            TractorTerrainDynamicsHUD.IS_ENABLED = Utils.getNoNil(getXMLBool(xmlFile, "ttdHudSettings.enabled"), true)
            delete(xmlFile)
        end
    end
end

function TractorTerrainDynamicsHUD:loadHudAtlas()
    if fileExists(ttdAtlasXmlPath) then
        if g_gui and g_overlayManager then
            g_overlayManager:addTextureConfigFile(ttdAtlasXmlPath, ttdAtlasPrefix)
            return true
        end
    end
    return false
end

function TractorTerrainDynamicsHUD:initCustomIcons()
    if ttdIconsInitialized then return end
    if not self:loadHudAtlas() then return end

    self.ttdBackgroundImage = g_overlayManager:createOverlay(ttdAtlasPrefix .. ".background", 0, 0, 0, 0)

    self.ttdIcons = {
        moisture = g_overlayManager:createOverlay(ttdAtlasPrefix .. ".moisture", 0, 0, 0, 0),
        sink = g_overlayManager:createOverlay(ttdAtlasPrefix .. ".sink", 0, 0, 0, 0),
        slip = g_overlayManager:createOverlay(ttdAtlasPrefix .. ".friction", 0, 0, 0, 0),
        resistance = g_overlayManager:createOverlay(ttdAtlasPrefix .. ".efficiency", 0, 0, 0, 0),
        tyreWear = g_overlayManager:createOverlay(ttdAtlasPrefix .. ".tyrewear", 0, 0, 0, 0)
    }

    self.separatorIcons = {}
    for i = 1, 5 do
        self.separatorIcons[i] = g_overlayManager:createOverlay(ttdAtlasPrefix .. ".separator", 0, 0, 0, 0)
    end

    TractorTerrainDynamicsHUD.loadSavedPosition()
    self:updateDimensions()
    ttdIconsInitialized = true
end

function TractorTerrainDynamicsHUD:updateDimensions()
    if not self.ttdBackgroundImage then return end
    
    local uiScale = self:getUIScale()
    local hudW = TractorTerrainDynamicsHUD.DEFAULT_SIZE.width * uiScale
    local hudH = TractorTerrainDynamicsHUD.DEFAULT_SIZE.height * uiScale
    
    self.ttdBackgroundImage:setDimension(hudW, hudH)

    if self.ttdIcons then
        for _, icon in pairs(self.ttdIcons) do
            icon:setDimension(
                TractorTerrainDynamicsHUD.ICON_SIZE.width * uiScale,
                TractorTerrainDynamicsHUD.ICON_SIZE.height * uiScale)
        end
    end

    if self.separatorIcons then
        local sepW = (3 / 1920) * uiScale
        local sepH = (18 / 1080) * uiScale
        for _, separator in ipairs(self.separatorIcons) do
            separator:setDimension(sepW, sepH)
        end
    end
end

local _iconRetryTimer = 0

function TractorTerrainDynamicsHUD:doUpdate(dt)
    if not ttdIconsInitialized then
        -- retry every 2 s instead of hitting the disk every frame
        _iconRetryTimer = _iconRetryTimer - (dt or 0)
        if _iconRetryTimer > 0 then return end
        _iconRetryTimer = 2000
        self:initCustomIcons()
        return
    end
    if not self:isGameHudVisible() then return end
    local currentScale = self:getUIScale()
    if currentScale ~= self.lastUIScale then
        self.lastUIScale = currentScale
        self:updateDimensions()
    end
    local vehicle = g_localPlayer and g_localPlayer:getCurrentVehicle()
    local hasValidVehicle = vehicle and vehicle.spec_tractorTerrainDynamics and vehicle:getTTDIsControlled()
    if self.ttdBackgroundImage then
        self.ttdBackgroundImage:setIsVisible(hasValidVehicle and TractorTerrainDynamicsHUD.IS_ENABLED)
    end
    if TractorTerrainDynamicsHUD.isPositioningMode and not hasValidVehicle then
        TractorTerrainDynamicsHUD.isPositioningMode = false
        TractorTerrainDynamicsHUD.isDragging = false
        if g_inputBinding then
            g_inputBinding:setShowMouseCursor(false)
        end
        if g_mouseHandler then
            g_mouseHandler:setCursor(MouseCursor.NORMAL)
        end
    end
    if TractorTerrainDynamicsHUD.isPositioningMode and hasValidVehicle
       and self.ttdBackgroundImage and g_inputBinding then
        local mouseX, mouseY = g_inputBinding:getMousePosition()
        local hudX, hudY, hudW, hudH = self:getHudPosition()
        local isMouseOverHUD = mouseX >= hudX and mouseX <= hudX + hudW and mouseY >= hudY and mouseY <= hudY + hudH
        local isPressed = Input.isMouseButtonPressed(Input.MOUSE_BUTTON_LEFT)
        if isPressed then
            if isMouseOverHUD and not self.isDragging then
                self.isDragging = true
                self.dragOffsetX = mouseX - hudX
                self.dragOffsetY = mouseY - hudY
            end
            if self.isDragging then
                TractorTerrainDynamicsHUD.DEFAULT_POSITION.x = mouseX - self.dragOffsetX
                TractorTerrainDynamicsHUD.DEFAULT_POSITION.y = mouseY - self.dragOffsetY
            end
        else
            if self.isDragging then
                self.isDragging = false
                TractorTerrainDynamicsHUD.savePosition()
            end
        end
        if g_mouseHandler then
            g_mouseHandler:setCursor(isMouseOverHUD and MouseCursor.MOVE or MouseCursor.NORMAL)
        end
    end
end

function TractorTerrainDynamicsHUD:doDraw()
    if not ttdIconsInitialized or not TractorTerrainDynamicsHUD.IS_ENABLED then return end
    if g_currentMission == nil or g_gui.currentGui ~= nil or g_currentMission.paused then return end
    if not self:isGameHudVisible() then return end
    local vehicle = g_localPlayer and g_localPlayer:getCurrentVehicle()
    if not vehicle or not vehicle.spec_tractorTerrainDynamics then return end
    if not vehicle:getTTDIsControlled() then return end

    local ttdData = vehicle:getTTDDataForHUD()
    if not ttdData then return end

    local uiScale = self:getUIScale()
    local hudX, hudY, hudW, hudH = self:getHudPosition()

    local sink = math.min(100, math.max(0, ttdData.sink or 0))
    local moisture = math.min(100, math.max(0, ttdData.moisture or 0))
    local groundGrip = math.min(100, math.max(0, ttdData.groundGrip or 0))
    local resistance = math.min(100, math.max(0, ttdData.resistance or 0))
    local tyreWear = math.min(100, math.max(0, ttdData.tyreWear or 0))

    self.ttdBackgroundImage:setPosition(hudX, hudY)
    self.ttdBackgroundImage:setColor(1.0, 1.0, 1.0, TractorTerrainDynamicsHUD.isPositioningMode and 0.7 or 0.8)
    self.ttdBackgroundImage:render()

    if self.separatorIcons then
        for i = 1, 4 do
            local sp = TractorTerrainDynamicsHUD.SEPARATOR_POSITIONS[i]
            self.separatorIcons[i]:setPosition(
                hudX + sp.x * uiScale,
                hudY + sp.y * uiScale)
            self.separatorIcons[i]:setColor(1.0, 1.0, 1.0, 0.6)
            self.separatorIcons[i]:render()
        end
    end

    if self.ttdIcons then
        for name, icon in pairs(self.ttdIcons) do
            if name ~= "tyreWear" then
                local offset = TractorTerrainDynamicsHUD.ICON_OFFSETS[name]
                if offset then
                    icon:setPosition(
                        hudX + offset.x * uiScale,
                        hudY + offset.y * uiScale)
                    icon:setColor(1.0, 1.0, 1.0, 0.9)
                    icon:render()
                end
            end
        end
    end

    setTextBold(false)
    setTextAlignment(RenderText.ALIGN_LEFT)

    local textSize = TractorTerrainDynamicsHUD.TEXT_SIZE * uiScale

    -- Moisture
    local moistureColor = self:getMoistureColor(moisture)
    setTextColor(unpack(moistureColor))
    renderText(
        hudX + TractorTerrainDynamicsHUD.TEXT_OFFSETS.moisture.x * uiScale,
        hudY + TractorTerrainDynamicsHUD.TEXT_OFFSETS.moisture.y * uiScale,
        textSize,
        string.format("= %d%%", math.floor(moisture + 0.5)))

    -- Sink
    setTextColor(1.0, 1.0, 1.0, 0.9)
    renderText(
        hudX + TractorTerrainDynamicsHUD.TEXT_OFFSETS.sink.x * uiScale,
        hudY + TractorTerrainDynamicsHUD.TEXT_OFFSETS.sink.y * uiScale,
        textSize,
        string.format("= %d%%", math.floor(sink + 0.5)))

    -- Grip
    local gripValue = ttdData.actualGrip or ttdData.groundGrip
    local gripColor = self:getGripColor(gripValue)
    setTextColor(unpack(gripColor))
    renderText(
        hudX + TractorTerrainDynamicsHUD.TEXT_OFFSETS.slip.x * uiScale,
        hudY + TractorTerrainDynamicsHUD.TEXT_OFFSETS.slip.y * uiScale,
        textSize,
        string.format("= %d%%", math.floor(gripValue + 0.5)))

    -- Resistance
    local resistanceColor = self:getResistanceColor(resistance)
    setTextColor(unpack(resistanceColor))
    renderText(
        hudX + TractorTerrainDynamicsHUD.TEXT_OFFSETS.resistance.x * uiScale,
        hudY + TractorTerrainDynamicsHUD.TEXT_OFFSETS.resistance.y * uiScale,
        textSize,
        string.format("= %d%%", math.floor(resistance + 0.5)))

    -- Tyre wear / NA UYT
    local wearIconX = hudX + TractorTerrainDynamicsHUD.ICON_OFFSETS.tyreWear.x * uiScale
    local wearIconY = hudY + TractorTerrainDynamicsHUD.ICON_OFFSETS.tyreWear.y * uiScale
    local wearTextX = hudX + TractorTerrainDynamicsHUD.TEXT_OFFSETS.tyreWear.x * uiScale
    local wearTextY = hudY + TractorTerrainDynamicsHUD.TEXT_OFFSETS.tyreWear.y * uiScale

    if vehicle.uytHasTyres then
        local wearColor = self:getTyreWearColor(tyreWear)
        self.ttdIcons.tyreWear:setColor(unpack(wearColor))
        self.ttdIcons.tyreWear:setPosition(wearIconX, wearIconY)
        self.ttdIcons.tyreWear:render()

        setTextColor(unpack(wearColor))
        renderText(wearTextX, wearTextY, textSize,
            string.format("= %d%%", math.floor(tyreWear + 0.5)))
    else
        self.ttdIcons.tyreWear:setColor(0.5, 0.5, 0.5, 0.7)
        self.ttdIcons.tyreWear:setPosition(wearIconX, wearIconY)
        self.ttdIcons.tyreWear:render()

        setTextColor(0.5, 0.5, 0.5, 0.8)
        renderText(wearTextX, wearTextY, textSize, "NA UYT")
    end
end

function TractorTerrainDynamicsHUD:integrateWithGame()
    if g_currentMission then
        g_currentMission.update = Utils.appendedFunction(g_currentMission.update, function(mission, dt)
            if TractorTerrainDynamicsHUD.instance then
                TractorTerrainDynamicsHUD.instance:doUpdate(dt)
            end
        end)
        g_currentMission.draw = Utils.appendedFunction(g_currentMission.draw, function(mission)
            if TractorTerrainDynamicsHUD.instance then
                TractorTerrainDynamicsHUD.instance:doDraw()
            end
        end)
    end
end

function TractorTerrainDynamicsHUD.registerGlobalActionEvents()
    if not g_inputBinding then return end

    local function reg(actionName, callback)
        local action = InputAction[actionName]
        if action == nil then return end
        g_inputBinding:registerActionEvent(
            action, TractorTerrainDynamicsHUD, callback, false, true, false, true)
    end

    reg("TTD_MOVE_HUD", function()
	    local vehicle = g_localPlayer and g_localPlayer:getCurrentVehicle()
        if not vehicle or not vehicle.spec_tractorTerrainDynamics
           or not vehicle:getTTDIsControlled() then
            return
        end
        if TractorTerrainDynamicsHUD.isPositioningMode then
            TractorTerrainDynamicsHUD.isPositioningMode = false
            TractorTerrainDynamicsHUD.ANCHOR.x = TractorTerrainDynamicsHUD.DEFAULT_POSITION.x
            TractorTerrainDynamicsHUD.ANCHOR.y = TractorTerrainDynamicsHUD.DEFAULT_POSITION.y
            TractorTerrainDynamicsHUD.isAnchored = true
            TractorTerrainDynamicsHUD.savePosition()
        else
            TractorTerrainDynamicsHUD.isPositioningMode = true
            TractorTerrainDynamicsHUD.isAnchored = false
        end
        if g_inputBinding then
            g_inputBinding:setShowMouseCursor(TractorTerrainDynamicsHUD.isPositioningMode)
        end
    end)
end

TractorTerrainDynamicsHUD.instance = TractorTerrainDynamicsHUD

-- The HUD is driven by the mission update/draw hooks above. These mod-listener
-- entry points used to run the same code a second time every frame.
function TractorTerrainDynamicsHUD:update(dt) end
function TractorTerrainDynamicsHUD:draw() end

function TractorTerrainDynamicsHUD:loadMap(name)
    -- Nothing to show or bind on a dedicated server.
    if g_TTD_Shared and g_TTD_Shared.isDedicatedServer and g_TTD_Shared.isDedicatedServer() then
        return
    end
    self:integrateWithGame()

    if PlayerInputComponent and PlayerInputComponent.registerGlobalPlayerActionEvents then
        PlayerInputComponent.registerGlobalPlayerActionEvents = Utils.appendedFunction(
            PlayerInputComponent.registerGlobalPlayerActionEvents,
            function(...)
                TractorTerrainDynamicsHUD.registerGlobalActionEvents()
            end
        )
    end

    TractorTerrainDynamicsHUD.registerGlobalActionEvents()
end

function TractorTerrainDynamicsHUD:deleteMap() end
function TractorTerrainDynamicsHUD:mouseEvent(posX, posY, isDown, isUp, button) end
function TractorTerrainDynamicsHUD:keyEvent(unicode, sym, modifier, isDown) end

addModEventListener(TractorTerrainDynamicsHUD)

print("[TTD HUD] loaded")