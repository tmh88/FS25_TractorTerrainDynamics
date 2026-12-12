-- TTD Calibration HUD
-- Author: WDmods (Ivan Weder)

TTD_Calibration = { MODULE_NAME = "TTD_Calibration", VERSION = "3.8" }

local Shared = g_TTD_Shared
if not Shared then print("[TTD Cal] ERROR: TTD_Shared not loaded!"); return end

local Cal = TTD_Calibration
local ModDirectory = g_currentModDirectory or ""
local atlasPath = ModDirectory .. "hud/TTD_Calibration_Atlas.xml"
local atlasPrefix = "ttc"

local PX = 1.0 / 1920
local PY = 1.0 / 1080

Cal.visible = false
Cal.dragging = false
Cal.dragIndex = nil
Cal.instance = Cal
Cal._atlasLoaded = false
Cal._icons = {}
Cal.step = 0.01
Cal.lastUIScale = nil

Cal.ANCHOR = { x = 0.60, y = 0.15 }
Cal.DEFAULT_POSITION = { x = 0.60, y = 0.15 }
Cal.DEFAULT_SIZE = { width = 320 * PX, height = 417 * PY }
Cal.CONFIG_FILENAME = getUserProfileAppPath() .. "modSettings/TTD_Calibration_Settings.xml"

Cal.isDragging = false
Cal.isAnchored = true
Cal.isInteractive = false
Cal.currentPage = 1
Cal.resetFlashTime = 0
Cal.resetFlashActive = false

Cal.COLORS = {
    text  = {0.91, 0.94, 0.92},
    muted = {0.48, 0.54, 0.53},
    green = {0.20, 0.75, 0.34},
    green2 = {0.561, 0.745, 0.173},
    white = {0.97, 0.98, 0.97},
    dark  = {0.045, 0.055, 0.060},
    line  = {0.16, 0.19, 0.20},
    card  = {0.075, 0.088, 0.095},
}

Cal.LAYOUT = {
    W = 320,
    H = 417,

    HEADER_H = 4,
    HEADER_TEXT_Y = 18,
    HEADER_FONT_SIZE = 0.013,

    CLOSE_BTN_W = 20,
    CLOSE_BTN_H = 20,
    CLOSE_BTN_MARGIN = 10,

    ROW_H        = 65,
    ROW_GAP      = 3,
    ROW_PAD_TOP  = 6,
    ROW_STRIDE   = 68,

    ICON_X       = 10,
    ICON_Y       = 19,
    ICON_W       = 26,
    ICON_H       = 26,

    NAME_X       = 46,
    NAME_Y       = 22,

    SLIDER_X     = 46,
    SLIDER_Y     = 34,
    SLIDER_W     = 220,
    SLIDER_H     = 8,

    VALUE_X      = 304,
    VALUE_Y      = 27,

    BTN_GAP_TOP  = 6,
    BTN_H        = 32,
    BTN_PAD_X    = 10,
    BTN_GAP      = 6,
    BTN_FLASH_DURATION = 150,

    RESET_W      = 42,
    RESET_H      = 30,
    NAV_W        = 13,
    NAV_H        = 18,
    COUNTER_W    = 40,

    DUAL_H       = 83,
    DUAL_STRIDE  = 86,
	NAME_X_NO_ICON = 12,
}

Cal.PAGES = {
    {
        params = {
            { key = "RESISTANCE_MULTIPLIER", icon = "rollingResistance", name = "ttd_param_grip_soil",     min = 0.30, max = 1.50, reversed = false },
            { key = "SLIP_MULTIPLIER",       icon = "wheelSlip",         name = "ttd_param_wheel_grip",    min = 0.50, max = 1.50, reversed = false },
            { key = "FRICTION_MULTIPLIER",   icon = "frictionGrip",      name = "ttd_param_surface_grip",  min = 0.50, max = 1.60, reversed = false },
            { key = "MOISTURE_MAX",          icon = "moistureInfluence", name = "ttd_param_wet_limit",     min = 0.70, max = 1.00, reversed = false },
            { key = "MIN_RADIUS_FACTOR",     icon = "tractorSink",       name = "ttd_param_tractor_float", min = 0.50, max = 0.95, reversed = false },
        },
    },
    {
        params = {
            { key = "PULLER_CHANGE_DOWN", icon = "sinkPullerDown", name = "ttd_param_puller_change_down", min = 0.005, max = 0.100, reversed = false, step = 0.005 },
            { key = "PULLER_CHANGE_UP",   icon = "sinkPullerUp",   name = "ttd_param_puller_change_up",   min = 0.050, max = 0.500, reversed = false, step = 0.010 },
            { key = "DIG_SINK_RATE",      icon = "sinkDigRate",    name = "ttd_param_dig_sink_rate",      min = 0.001, max = 0.050, reversed = false, step = 0.001 },
            { key = "DIG_SINK_MAX",       icon = "sinkDigMax",     name = "ttd_param_dig_sink_max",       min = 0.100, max = 0.800, reversed = false, step = 0.010 },
            { key = "DIG_SPEED_DEFAULT",  icon = "sinkDigSpeed",   name = "ttd_param_dig_speed",          min = 1.000, max = 15.00, reversed = false, step = 0.500 },
        },
    },
    {
        params = {
            {
                dual = true,
                name = "ttd_natural_grass",
                top    = { key = "NATURAL_GRASS_DRY", label = "ttd_dry", min = 0.5, max = 1.5, step = 0.05 },
                bottom = { key = "NATURAL_GRASS_WET", label = "ttd_wet", min = 0.5, max = 1.5, step = 0.05 },
            },
            {
                dual = true,
                name = "ttd_natural_dirt",
                top    = { key = "NATURAL_DIRT_DRY", label = "ttd_dry", min = 0.5, max = 1.5, step = 0.05 },
                bottom = { key = "NATURAL_DIRT_WET", label = "ttd_wet", min = 0.5, max = 1.5, step = 0.05 },
            },
            {
                dual = true,
                name = "ttd_natural_sand",
                top    = { key = "NATURAL_SAND_DRY", label = "ttd_dry", min = 0.5, max = 1.5, step = 0.05 },
                bottom = { key = "NATURAL_SAND_WET", label = "ttd_wet", min = 0.5, max = 1.5, step = 0.05 },
            },
            {
                dual = true,
                name = "ttd_natural_gravel",
                top    = { key = "NATURAL_GRAVEL_DRY", label = "ttd_dry", min = 0.5, max = 1.5, step = 0.05 },
                bottom = { key = "NATURAL_GRAVEL_WET", label = "ttd_wet", min = 0.5, max = 1.5, step = 0.05 },
            },
        },
    },
    {
        params = {
            { key = "DEPTH_PER_PASS",       name = "ttd_deform_depth",      min = 0.0001, max = 0.005,  reversed = false, step = 0.0001 },
            { key = "MAX_DEPTH_PER_POINT",  name = "ttd_deform_max_depth",  min = 0.05,   max = 0.50,   reversed = false, step = 0.01 },
            { key = "DEFORMATION_SPEED",    name = "ttd_deform_speed",      min = 0.05,   max = 1.00,   reversed = false, step = 0.05 },
            { key = "MIN_CONTACT_WIDTH",    name = "ttd_deform_width_min",  min = 0.10,   max = 0.40,   reversed = false, step = 0.02 },
            { key = "MAX_CONTACT_WIDTH",    name = "ttd_deform_width_max",  min = 0.40,   max = 1.50,   reversed = false, step = 0.05 },
        },
    },
}

function Cal:loadAtlas()
    if self._atlasLoaded then return true end
    if not fileExists(atlasPath) then
        print("[TTD Cal] ERROR: atlas not found: " .. tostring(atlasPath))
        return false
    end
    if not (g_gui and g_overlayManager and g_overlayManager.addTextureConfigFile) then return false end
    g_overlayManager:addTextureConfigFile(atlasPath, atlasPrefix)
    self._atlasLoaded = true
    return true
end

function Cal:getIcon(name)
    if self._icons[name] then return self._icons[name] end
    if not self._atlasLoaded then return nil end
    if g_overlayManager == nil then return nil end
    local overlay = g_overlayManager:createOverlay(atlasPrefix .. "." .. name, 0, 0, 0, 0)
    if overlay == nil then
        print(string.format("[TTD Cal] ERROR: icon not found: %s.%s", atlasPrefix, name))
        return nil
    end
    self._icons[name] = overlay
    return overlay
end

function Cal:getTargetVehicle()
    local v = g_localPlayer and g_localPlayer:getCurrentVehicle()
    if not v then return nil end
    if not v.spec_tractorTerrainDynamics then return nil end
    if v.getTTDIsControlled and not v:getTTDIsControlled() then
        return nil
    end
    return v
end

function Cal:getValueByKey(key, pMin, pMax)
    local vehicle = self:getTargetVehicle()
    if vehicle then
        local prof = TTD_Profile.getVehicleProfileOrNil(vehicle)
        if prof and tonumber(prof[key]) then
            return tonumber(prof[key])
        end
        local preset = Shared.CONFIG.DIFFICULTY_PRESETS[Shared.CONFIG.DIFFICULTY]
        if preset and preset[key] then
            return tonumber(preset[key])
        end
    end
    if TTD_Profile.DEFAULTS[key] then
        return TTD_Profile.DEFAULTS[key]
    end
    return (pMin + pMax) * 0.5
end

function Cal:setValueByKey(key, v, pMin, pMax, step)
    local vehicle = self:getTargetVehicle()
    if not vehicle then return end
    local prof = TTD_Profile.getVehicleProfile(vehicle)
    if not prof then return end

    local stp = step or self.step
    v = math.max(pMin, math.min(pMax, v))
    v = math.floor(v / stp + 0.5) * stp
    v = tonumber(string.format("%.2f", v))
    prof[key] = v
    vehicle.spec_tractorTerrainDynamics.ttdProfileDirty = true

    if g_client and not g_server then
        local conn = g_client:getServerConnection()
        if conn then
            conn:sendEvent(TTDProfileChangeEvent.new(vehicle, { [key] = v }, false))
        end
    end
end

function Cal:getTerrainDeformValue(key)
    if not TTD_TerrainDeformation or not TTD_TerrainDeformation.getCFG then return 0 end
    local cfg = TTD_TerrainDeformation.getCFG()
    if not cfg then return 0 end
    return cfg[key] or 0
end

function Cal:setTerrainDeformValue(key, v)
    if not TTD_TerrainDeformation or not TTD_TerrainDeformation.getCFG then return end
    local cfg = TTD_TerrainDeformation.getCFG()
    if not cfg then return end
    cfg[key] = v
end

function Cal:getValue(p)
    if Cal.currentPage == 4 then
        return self:getTerrainDeformValue(p.key)
    end

    local vehicle = self:getTargetVehicle()
    if vehicle then
        local prof = TTD_Profile.getVehicleProfileOrNil(vehicle)
        if prof and tonumber(prof[p.key]) then
            return tonumber(prof[p.key])
        end
        local preset = Shared.CONFIG.DIFFICULTY_PRESETS[Shared.CONFIG.DIFFICULTY]
        if preset and preset[p.key] then
            return tonumber(preset[p.key])
        end
    end
    return (p.min + p.max) * 0.5
end

function Cal:setValue(p, v)
    if Cal.currentPage == 4 then
        v = math.max(p.min, math.min(p.max, v))
        local stp = p.step or self.step
        v = math.floor(v / stp + 0.5) * stp
        if stp < 0.001 then
            v = tonumber(string.format("%.4f", v))
        else
            v = tonumber(string.format("%.2f", v))
        end
        self:setTerrainDeformValue(p.key, v)
        return
    end

    local vehicle = self:getTargetVehicle()
    if not vehicle then return end

    local prof = TTD_Profile.getVehicleProfile(vehicle)
    if not prof then return end

    v = math.max(p.min, math.min(p.max, v))
    local stp = p.step or self.step
    v = math.floor(v / stp + 0.5) * stp
    v = tonumber(string.format("%.2f", v))
    prof[p.key] = v
    vehicle.spec_tractorTerrainDynamics.ttdProfileDirty = true

    if g_client and not g_server then
        local conn = g_client:getServerConnection()
        if conn then
            conn:sendEvent(TTDProfileChangeEvent.new(vehicle, { [p.key] = v }, false))
        end
    end
end

function Cal:resetDefaults()
    if Cal.currentPage == 4 then
        local cfg = TTD_TerrainDeformation.getCFG and TTD_TerrainDeformation.getCFG()
        if cfg then
            local defaults = TTD_TerrainDeformation.getDefaults and TTD_TerrainDeformation.getDefaults()
            if defaults then
                for k, v in pairs(defaults) do
                    cfg[k] = v
                end
            end
        end
        Cal.resetFlashActive = true
        Cal.resetFlashTime = g_time
        return
    end

    local vehicle = self:getTargetVehicle()
    if not vehicle then return end
    local spec = vehicle.spec_tractorTerrainDynamics
    if not spec then return end
    spec.ttdProfile = nil
    spec.ttdProfileDirty = true

    if g_client and not g_server then
        local conn = g_client:getServerConnection()
        if conn then
            conn:sendEvent(TTDProfileChangeEvent.new(vehicle, nil, true))
        end
    end

    Cal.resetFlashActive = true
    Cal.resetFlashTime = g_time
end

Cal.INPUT_CONTEXT = "TTD_Calibration"

function Cal:canUse()
    if g_server == nil and g_client == nil then return true end
    if g_server ~= nil then return true end
    if g_client ~= nil then
        return g_currentMission ~= nil and g_currentMission.isMasterUser == true
    end
    return false
end

function Cal:forceClose()
    if not self.visible then return end

    if self.isInteractive then
        g_inputBinding:setShowMouseCursor(false)
        if Cal.mouseEventId then
            g_inputBinding:removeActionEvent(Cal.mouseEventId)
            Cal.mouseEventId = nil
        end
        g_inputBinding:revertContext()
    end

    self.visible = false
    self.isInteractive = false
    self.dragging = false
    self.dragIndex = nil
    self.dragSide = nil
    self.isDragging = false
end

function Cal:getAvailablePages()
    local surfaceMode = g_TTD_Shared and g_TTD_Shared.CONFIG.SURFACE_MODE or "full"
    local deformMode  = g_TTD_Shared and g_TTD_Shared.CONFIG.DEFORMATION_MODE or "on"
    local pages = {}
    if surfaceMode == "field_only" then
        pages = {1, 2}
    elseif surfaceMode == "roads_only" then
        pages = {3}
    else
        pages = {1, 2, 3}
    end
    if deformMode == "on" and (surfaceMode == "full" or surfaceMode == "roads_only") then
        pages[#pages + 1] = 4
    end

    return pages
end

function Cal:nextPage()
    local pages = self:getAvailablePages()
    local idx = 1
    for i, p in ipairs(pages) do
        if p == Cal.currentPage then idx = i; break end
    end
    idx = idx % #pages + 1
    Cal.currentPage = pages[idx]
end

function Cal:prevPage()
    local pages = self:getAvailablePages()
    local idx = 1
    for i, p in ipairs(pages) do
        if p == Cal.currentPage then idx = i; break end
    end
    idx = idx - 1
    if idx < 1 then idx = #pages end
    Cal.currentPage = pages[idx]
end

function Cal:toggle()
    if not self:canUse() then
        if g_currentMission and g_currentMission.hud then
            g_currentMission.hud:showBlinkingWarning(g_i18n:getText("ttd_admin_only"), 3000)
        end
        return
    end
    if not self.visible and not self:getTargetVehicle() then return end

    self.visible = not self.visible
    self.dragging = false
    self.dragIndex = nil
    self.dragSide = nil

    if self.visible then
        self:loadAtlas()
        self.isInteractive = false
    else
        if self.isInteractive then
            g_inputBinding:setShowMouseCursor(false)
            g_inputBinding:revertContext()
        end
        self.isInteractive = false
    end
end

function Cal:toggleInteractive()
    if not self.visible then return end

    self.isInteractive = not self.isInteractive

    if self.isInteractive then
        g_inputBinding:setShowMouseCursor(true)
        g_inputBinding:setContext(Cal.INPUT_CONTEXT)
        if Cal.mouseEventId then
            g_inputBinding:removeActionEvent(Cal.mouseEventId)
            Cal.mouseEventId = nil
        end
        local action = InputAction["MOUSE_ALT_COMMAND3_BUTTON"]
        if action then
            local _, id = g_inputBinding:registerActionEvent(
                action, Cal,
                function() Cal:toggleInteractive() end,
                false, true, false, true
            )
            Cal.mouseEventId = id
        end
    else
        g_inputBinding:setShowMouseCursor(false)
        if Cal.mouseEventId then
            g_inputBinding:removeActionEvent(Cal.mouseEventId)
            Cal.mouseEventId = nil
        end
        g_inputBinding:revertContext()
        self.dragging = false
        self.dragIndex = nil
        self.dragSide = nil
        self.isDragging = false
    end
end

function Cal:getUIScale()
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

function Cal:isGameHudVisible()
    local hud = g_currentMission and g_currentMission.hud
    if not hud then return true end
    if hud.isVisible ~= nil then return hud.isVisible end
    return true
end

function Cal:getCalibrationPosition()
    local uiScale = self:getUIScale()
    local w = self.DEFAULT_SIZE.width * uiScale
    local h = self.DEFAULT_SIZE.height * uiScale

    local x, y
    if self.isAnchored then
        x, y = self.ANCHOR.x, self.ANCHOR.y
    else
        x, y = self.DEFAULT_POSITION.x, self.DEFAULT_POSITION.y
    end

    x = math.max(0, math.min(1 - w, x))
    y = math.max(0, math.min(1 - h, y))

    return x, y, w, h
end

function Cal.savePosition()
    createFolder(getUserProfileAppPath() .. "modSettings/")
    local xmlFile = createXMLFile("TTDCalPosXML", Cal.CONFIG_FILENAME, "ttdCalSettings")
    if xmlFile then
        setXMLFloat(xmlFile, "ttdCalSettings.position.x", Cal.DEFAULT_POSITION.x)
        setXMLFloat(xmlFile, "ttdCalSettings.position.y", Cal.DEFAULT_POSITION.y)
        setXMLFloat(xmlFile, "ttdCalSettings.anchor.x", Cal.ANCHOR.x)
        setXMLFloat(xmlFile, "ttdCalSettings.anchor.y", Cal.ANCHOR.y)
        setXMLBool(xmlFile, "ttdCalSettings.anchored", Cal.isAnchored)
        saveXMLFile(xmlFile)
        delete(xmlFile)
    end
end

function Cal.loadSavedPosition()
    if fileExists(Cal.CONFIG_FILENAME) then
        local xmlFile = loadXMLFile("TTDCalPosXML", Cal.CONFIG_FILENAME)
        if xmlFile then
            Cal.DEFAULT_POSITION.x = getXMLFloat(xmlFile, "ttdCalSettings.position.x") or Cal.DEFAULT_POSITION.x
            Cal.DEFAULT_POSITION.y = getXMLFloat(xmlFile, "ttdCalSettings.position.y") or Cal.DEFAULT_POSITION.y
            Cal.ANCHOR.x = getXMLFloat(xmlFile, "ttdCalSettings.anchor.x") or Cal.ANCHOR.x
            Cal.ANCHOR.y = getXMLFloat(xmlFile, "ttdCalSettings.anchor.y") or Cal.ANCHOR.y
            Cal.isAnchored = Utils.getNoNil(getXMLBool(xmlFile, "ttdCalSettings.anchored"), true)
            delete(xmlFile)
        end
    end
end

function Cal:toScreen(px, py, hudX, hudY, hudH, uiScale)
    return hudX + px * PX * uiScale,
           hudY + (self.LAYOUT.H - py) * PY * uiScale
end

function Cal:sizeToScreen(px, py, uiScale)
    return px * PX * uiScale,
           py * PY * uiScale
end

function Cal:draw()
    if not self.visible then return end
    if not self._atlasLoaded and not self:loadAtlas() then return end
    if g_currentMission == nil or g_gui.currentGui ~= nil then return end
    if g_currentMission.paused == true then return end
    if not self:isGameHudVisible() then return end

    local hudX, hudY, hudW, hudH = self:getCalibrationPosition()
    local uiScale = self:getUIScale()
    local L = self.LAYOUT
    local C = self.COLORS

    local bg = self:getIcon("backgroundCal")
    if bg then
        bg:setPosition(hudX, hudY)
        bg:setDimension(hudW, hudH)
        bg:setColor(1, 1, 1, 1)
        bg:render()
    end

    local function drawOverlay(name, px, py, pw, ph, r, g, b, a)
        local ov = self:getIcon(name)
        if not ov then return end
        local sx, sy = self:toScreen(px, py, hudX, hudY, hudH, uiScale)
        local sw, sh = self:sizeToScreen(pw, ph, uiScale)
        ov:setPosition(sx, sy - sh)
        ov:setDimension(sw, sh)
        ov:setColor(r, g, b, a or 1)
        ov:render()
    end

    local function text(px, py, str, size, r, g, b, align)
        local sx, sy = self:toScreen(px, py, hudX, hudY, hudH, uiScale)
        setTextColor(r, g, b, 1)
        setTextAlignment(align or RenderText.ALIGN_LEFT)
        renderText(sx, sy - size * uiScale, size * uiScale, str)
        setTextAlignment(RenderText.ALIGN_LEFT)
    end

    drawOverlay("separatorCal", 0, L.HEADER_H, L.W, L.HEADER_H,
        C.green[1], C.green[2], C.green[3], 1)

    local tv = self:getTargetVehicle()
    if tv then
        local headerText = tv:getName() or "?"
        if tv.getFullName then
            local fullName = tv:getFullName()
            if fullName and fullName ~= "" then
                headerText = fullName
            end
        end
        text(L.W * 0.5, L.HEADER_H + 4, headerText, L.HEADER_FONT_SIZE,
            C.muted[1], C.muted[2], C.muted[3], RenderText.ALIGN_CENTER)
    end

    local closeBtnX = L.W - L.CLOSE_BTN_W - L.CLOSE_BTN_MARGIN
    local closeBtnY = L.HEADER_H + 2
    drawOverlay("exitCal", closeBtnX, closeBtnY,
        L.CLOSE_BTN_W, L.CLOSE_BTN_H, 1, 1, 1, 1)

    local rowStart = L.HEADER_H + L.HEADER_TEXT_Y + L.ROW_PAD_TOP
    local params = self.PAGES[self.currentPage].params
    local currentTop = rowStart

    for i, p in ipairs(params) do
        local rowTop = currentTop

        if p.dual then
            local cellH = L.DUAL_H

            drawOverlay("cellBackground", 4, rowTop, L.W - 8, cellH,
                C.white[1], C.white[2], C.white[3], 1)

            local nameStr = g_i18n:getText(p.name)
            text(L.W * 0.5, rowTop + 4, nameStr, 0.012,
                 C.text[1], C.text[2], C.text[3], RenderText.ALIGN_CENTER)

            local labelX  = 15
            local sliderX = 50
            local sliderW = 200
            local valueX  = 310

            local topY = rowTop + 20
            local vT = self:getValueByKey(p.top.key, p.top.min, p.top.max)
            local rT = math.max(0, math.min(1, (vT - p.top.min) / (p.top.max - p.top.min)))

            text(labelX, topY, g_i18n:getText(p.top.label), 0.010,
                 C.muted[1], C.muted[2], C.muted[3], RenderText.ALIGN_LEFT)

            drawOverlay("separatorCal", sliderX, topY + 4, sliderW, L.SLIDER_H,
                C.dark[1], C.dark[2], C.dark[3], 1)
            if rT > 0 then
                drawOverlay("separatorCal", sliderX, topY + 4, sliderW * rT, L.SLIDER_H,
                    C.green[1], C.green[2], C.green[3], 1)
            end
            local knob = self:getIcon("sliderCal")
            if knob then
                local kw, kh = self:sizeToScreen(11, 18, uiScale)
                local kx, ky = self:toScreen(sliderX + sliderW * rT - 5,
                    topY + 4 + L.SLIDER_H * 0.5, hudX, hudY, hudH, uiScale)
                knob:setPosition(kx, ky - kh * 0.5)
                knob:setDimension(kw, kh)
                knob:setColor(C.white[1], C.white[2], C.white[3], 1)
                knob:render()
            end

            text(valueX, topY, string.format("%.2f", vT), 0.012,
                 C.green2[1], C.green2[2], C.green2[3], RenderText.ALIGN_RIGHT)

            local botY = rowTop + 48
            local vB = self:getValueByKey(p.bottom.key, p.bottom.min, p.bottom.max)
            local rB = math.max(0, math.min(1, (vB - p.bottom.min) / (p.bottom.max - p.bottom.min)))

            text(labelX, botY, g_i18n:getText(p.bottom.label), 0.010,
                 C.muted[1], C.muted[2], C.muted[3], RenderText.ALIGN_LEFT)

            drawOverlay("separatorCal", sliderX, botY + 4, sliderW, L.SLIDER_H,
                C.dark[1], C.dark[2], C.dark[3], 1)
            if rB > 0 then
                drawOverlay("separatorCal", sliderX, botY + 4, sliderW * rB, L.SLIDER_H,
                    C.green[1], C.green[2], C.green[3], 1)
            end
            if knob then
                local kw, kh = self:sizeToScreen(11, 18, uiScale)
                local kx, ky = self:toScreen(sliderX + sliderW * rB - 5,
                    botY + 4 + L.SLIDER_H * 0.5, hudX, hudY, hudH, uiScale)
                knob:setPosition(kx, ky - kh * 0.5)
                knob:setDimension(kw, kh)
                knob:setColor(C.white[1], C.white[2], C.white[3], 1)
                knob:render()
            end

            text(valueX, botY, string.format("%.2f", vB), 0.012,
                 C.green2[1], C.green2[2], C.green2[3], RenderText.ALIGN_RIGHT)

            currentTop = currentTop + L.DUAL_STRIDE
        else
            local v = self:getValue(p)
            local displayRatio = math.max(0, math.min(1, (v - p.min) / (p.max - p.min)))
            if p.reversed then displayRatio = 1.0 - displayRatio end

            drawOverlay("cellBackground", 4, rowTop, L.W - 8, L.ROW_H,
                C.white[1], C.white[2], C.white[3], 1)

            local nameX = L.NAME_X
            local hasIcon = (p.icon ~= nil) and (Cal.currentPage ~= 4)

            if hasIcon then
                local icon = self:getIcon(p.icon)
                if icon then
                    local ix, iy = self:toScreen(L.ICON_X, rowTop + L.ICON_Y,
                        hudX, hudY, hudH, uiScale)
                    local iw, ih = self:sizeToScreen(L.ICON_W, L.ICON_H, uiScale)
                    icon:setPosition(ix, iy - ih)
                    icon:setDimension(iw, ih)
                    icon:setColor(1, 1, 1, 1)
                    icon:render()
                end
            else
                nameX = L.NAME_X_NO_ICON
            end

            setTextAlignment(RenderText.ALIGN_LEFT)
            setTextBold(false)
            setTextColor(C.text[1], C.text[2], C.text[3], 1)
            local nameStr = g_i18n:getText(p.name)
            local sx_name, sy_name = self:toScreen(nameX, rowTop + L.NAME_Y,
                hudX, hudY, hudH, uiScale)
            renderText(sx_name, sy_name, 0.011 * uiScale, nameStr)

            local fmt = "%.2f"
            if Cal.currentPage == 4 and (p.step or 0) < 0.001 then
                fmt = "%.4f"
            end
            text(L.VALUE_X, rowTop + L.VALUE_Y, string.format(fmt, v),
                 0.013, C.green2[1], C.green2[2], C.green2[3], RenderText.ALIGN_RIGHT)

            drawOverlay("separatorCal",
                L.SLIDER_X, rowTop + L.SLIDER_Y,
                L.SLIDER_W, L.SLIDER_H,
                C.dark[1], C.dark[2], C.dark[3], 1)
            if displayRatio > 0 then
                drawOverlay("separatorCal",
                    L.SLIDER_X, rowTop + L.SLIDER_Y,
                    L.SLIDER_W * displayRatio, L.SLIDER_H,
                    C.green[1], C.green[2], C.green[3], 1)
            end

            local knob = self:getIcon("sliderCal")
            if knob then
                local kw, kh = self:sizeToScreen(11, 18, uiScale)
                local kx, ky = self:toScreen(
                    L.SLIDER_X + L.SLIDER_W * displayRatio - 5,
                    rowTop + L.SLIDER_Y + L.SLIDER_H * 0.5,
                    hudX, hudY, hudH, uiScale)
                knob:setPosition(kx, ky - kh * 0.5)
                knob:setDimension(kw, kh)
                knob:setColor(C.white[1], C.white[2], C.white[3], 1)
                knob:render()
            end

            currentTop = currentTop + L.ROW_STRIDE
        end
    end

    local btnTop = L.H - L.RESET_H - 10

    drawOverlay("separatorCal", 0, btnTop - 3, L.W, 1,
        C.line[1], C.line[2], C.line[3], 1)

    if Cal.resetFlashActive and (g_time - Cal.resetFlashTime) > L.BTN_FLASH_DURATION then
        Cal.resetFlashActive = false
    end

    local resetBtnX = L.BTN_PAD_X
    local resetFlashR, resetFlashG, resetFlashB = 1, 1, 1
    if Cal.resetFlashActive then
        resetFlashR, resetFlashG, resetFlashB = 0.663, 0.847, 0.192
    end
    local resetBtnX = L.BTN_PAD_X
    local resetFlashR, resetFlashG, resetFlashB = 1, 1, 1
    if Cal.resetFlashActive then
        resetFlashR, resetFlashG, resetFlashB = 0.663, 0.847, 0.192
    end
    drawOverlay("buttonReset", resetBtnX, btnTop, L.RESET_W, L.RESET_H,
        resetFlashR, resetFlashG, resetFlashB, 1)
    local navY = btnTop + (L.RESET_H - L.NAV_H) * 0.7
    local navXNext = L.W - L.BTN_PAD_X - L.NAV_W
    local counterX = navXNext - L.COUNTER_W - L.BTN_GAP
    local navXBack = counterX - L.NAV_W - L.BTN_GAP

    -- Индикатор пресета — между Reset и стрелками
    local presetName = Shared.CONFIG.DIFFICULTY or "medium"
    local presetText = g_i18n:getText("ttd_preset_label") .. ": " ..
                       g_i18n:getText("ui_ttdDifficulty_" .. presetName)
    local presetX = resetBtnX + L.RESET_W + 10
    local presetW = navXBack - presetX - 10
    if presetW > 0 then
        text(presetX + presetW * 0.5, btnTop + 10, presetText, 0.016,
         C.green2[1], C.green2[2], C.green2[3], RenderText.ALIGN_CENTER)
    end

    drawOverlay("pageBack", navXBack, navY, L.NAV_W, L.NAV_H, 1, 1, 1, 1)
    local pages = self:getAvailablePages()
    local pos = 1
    for i, p in ipairs(pages) do
        if p == Cal.currentPage then pos = i; break end
    end
    local pageStr = string.format("%d/%d", pos, #pages)
    text(counterX + L.COUNTER_W * 0.5, btnTop + 8, pageStr, 0.013,
         C.green2[1], C.green2[2], C.green2[3], RenderText.ALIGN_CENTER)
    drawOverlay("pageNext", navXNext, navY, L.NAV_W, L.NAV_H, 1, 1, 1, 1)
end

function Cal:mouseEvent(posX, posY, isDown, isUp, button)
	if isDown then
        if self._mouseDownHandled then return true end
        self._mouseDownHandled = true
    elseif isUp then
        self._mouseDownHandled = false
    end
    if not self.visible then return false end
    if not self.isInteractive then return false end
    if button ~= Input.MOUSE_BUTTON_LEFT then return false end

    local hudX, hudY, hudW, hudH = self:getCalibrationPosition()
    local uiScale = self:getUIScale()
    local L = self.LAYOUT

    if isUp then
        if self.isDragging then
            self.isDragging = false
            Cal.ANCHOR.x = Cal.DEFAULT_POSITION.x
            Cal.ANCHOR.y = Cal.DEFAULT_POSITION.y
            Cal.isAnchored = true
            Cal.savePosition()
            return true
        end
        if self.dragging then
            self.dragging = false
            self.dragIndex = nil
            self.dragSide = nil
            return true
        end
        return false
    end

    if not isDown then return false end

    local closeBtnW = L.CLOSE_BTN_W or 20
    local closeBtnH = L.CLOSE_BTN_H or 20
    local closeBtnM = L.CLOSE_BTN_MARGIN or 4
    local closeBtnX = L.W - closeBtnW - closeBtnM
    local closeBtnY = L.HEADER_H + 2

    local csx, csy = self:toScreen(closeBtnX, closeBtnY + closeBtnH,
        hudX, hudY, hudH, uiScale)
    local csw, csh = self:sizeToScreen(closeBtnW, closeBtnH, uiScale)

    local hitPad = 4 * PX * uiScale
    if posX >= csx - hitPad and posX <= csx + csw + hitPad and
       posY >= csy - hitPad and posY <= csy + csh + hitPad then
        Cal:toggle()
        return true
    end

    local headerHitH = (L.HEADER_H + L.HEADER_TEXT_Y + 8) * PY * uiScale
    local headerTop = hudY + hudH
    local headerBottom = headerTop - headerHitH

    if posY >= headerBottom and posY <= headerTop
       and posX >= hudX and posX <= hudX + hudW then
        self.isDragging = true
        self.dragOffsetX = posX - hudX
        self.dragOffsetY = posY - hudY
        Cal.isAnchored = false
        return true
    end

    local btnTop = L.H - L.RESET_H - 10

    local resetSX, resetSY = self:toScreen(L.BTN_PAD_X, btnTop + L.RESET_H,
        hudX, hudY, hudH, uiScale)
    local resetSW, resetSH = self:sizeToScreen(L.RESET_W, L.RESET_H, uiScale)
    if posX >= resetSX and posX <= resetSX + resetSW and
       posY >= resetSY and posY <= resetSY + resetSH then
        self:resetDefaults()
        return true
    end

    local navY = btnTop + (L.RESET_H - L.NAV_H) * 0.7
    local navXNext = L.W - L.BTN_PAD_X - L.NAV_W
    local counterX = navXNext - L.COUNTER_W - L.BTN_GAP
    local navXBack = counterX - L.NAV_W - L.BTN_GAP

    local sxBack, syBack = self:toScreen(navXBack, navY + L.NAV_H,
        hudX, hudY, hudH, uiScale)
    local swBack, shBack = self:sizeToScreen(L.NAV_W, L.NAV_H, uiScale)
    if posX >= sxBack and posX <= sxBack + swBack and
       posY >= syBack and posY <= syBack + shBack then
        Cal:prevPage()
        return true
    end

    local sxNext, syNext = self:toScreen(navXNext, navY + L.NAV_H,
        hudX, hudY, hudH, uiScale)
    local swNext, shNext = self:sizeToScreen(L.NAV_W, L.NAV_H, uiScale)
    if posX >= sxNext and posX <= sxNext + swNext and
       posY >= syNext and posY <= syNext + shNext then
        Cal:nextPage()
        return true
    end

    local rowStart = L.HEADER_H + L.HEADER_TEXT_Y + L.ROW_PAD_TOP
    local params = self.PAGES[self.currentPage].params
    local currentTop = rowStart
    local hitPadX = 8  * PX * uiScale
    local hitPadY = 10 * PY * uiScale

    for i, p in ipairs(params) do
        local rowTop = currentTop

        if p.dual then
            local sliderX = 50
            local sliderW = 200
            local topY    = rowTop + 20
            local botY    = rowTop + 48

            local sxT, syT = self:toScreen(sliderX, topY + 4 + L.SLIDER_H,
                hudX, hudY, hudH, uiScale)
            local swT, shT = self:sizeToScreen(sliderW, L.SLIDER_H, uiScale)

            if posX >= sxT - hitPadX and posX <= sxT + swT + hitPadX and
               posY >= syT - shT - hitPadY and posY <= syT + hitPadY then
                self.dragging = true
                self.dragIndex = i
                self.dragSide = "top"
                local ratio = math.max(0, math.min(1, (posX - sxT) / swT))
                self:setValueByKey(p.top.key,
                    p.top.min + (p.top.max - p.top.min) * ratio,
                    p.top.min, p.top.max, p.top.step)
                return true
            end

            local sxB, syB = self:toScreen(sliderX, botY + 4 + L.SLIDER_H,
                hudX, hudY, hudH, uiScale)

            if posX >= sxB - hitPadX and posX <= sxB + swT + hitPadX and
               posY >= syB - shT - hitPadY and posY <= syB + hitPadY then
                self.dragging = true
                self.dragIndex = i
                self.dragSide = "bottom"
                local ratio = math.max(0, math.min(1, (posX - sxB) / swT))
                self:setValueByKey(p.bottom.key,
                    p.bottom.min + (p.bottom.max - p.bottom.min) * ratio,
                    p.bottom.min, p.bottom.max, p.bottom.step)
                return true
            end

            currentTop = currentTop + L.DUAL_STRIDE
        else
            local sx, sy = self:toScreen(L.SLIDER_X, rowTop + L.SLIDER_Y,
                hudX, hudY, hudH, uiScale)
            local sw, sh = self:sizeToScreen(L.SLIDER_W, L.SLIDER_H, uiScale)

            if posX >= sx - hitPadX and posX <= sx + sw + hitPadX and
               posY >= sy - sh - hitPadY and posY <= sy + hitPadY then
                self.dragging = true
                self.dragIndex = i
                self.dragSide = nil

                local mouseRatio = math.max(0, math.min(1, (posX - sx) / sw))
                local valueRatio = p.reversed and (1.0 - mouseRatio) or mouseRatio
                self:setValue(p, p.min + (p.max - p.min) * valueRatio)
                return true
            end

            currentTop = currentTop + L.ROW_STRIDE
        end
    end

    return false
end

function Cal:mouseMove(posX, posY)
    if not self.visible then return end

    if self.isDragging then
        Cal.DEFAULT_POSITION.x = posX - self.dragOffsetX
        Cal.DEFAULT_POSITION.y = posY - self.dragOffsetY
        return
    end

    if not self.dragging or not self.dragIndex then return end
    local params = self.PAGES[self.currentPage].params
    local p = params[self.dragIndex]
    if not p then return end

    local hudX, hudY, hudW, hudH = self:getCalibrationPosition()
    local uiScale = self:getUIScale()
    local L = self.LAYOUT

    local rowStart = L.HEADER_H + L.HEADER_TEXT_Y + L.ROW_PAD_TOP
    local rowTop = rowStart
    for idx, pp in ipairs(params) do
        if idx == self.dragIndex then break end
        if pp.dual then
            rowTop = rowTop + L.DUAL_STRIDE
        else
            rowTop = rowTop + L.ROW_STRIDE
        end
    end

    if p.dual then
        local sliderX = 50
        local sliderW = 200

        local side = self.dragSide or "top"
        local sub = (side == "top") and p.top or p.bottom
        local yOff = (side == "top") and 20 or 48

        local sx, sy = self:toScreen(sliderX, rowTop + yOff + 4 + L.SLIDER_H,
            hudX, hudY, hudH, uiScale)
        local sw, sh = self:sizeToScreen(sliderW, L.SLIDER_H, uiScale)

        local ratio = math.max(0, math.min(1, (posX - sx) / sw))
        self:setValueByKey(sub.key,
            sub.min + (sub.max - sub.min) * ratio,
            sub.min, sub.max, sub.step)
    else
        local sx, sy = self:toScreen(L.SLIDER_X, rowTop + L.SLIDER_Y,
            hudX, hudY, hudH, uiScale)
        local sw, sh = self:sizeToScreen(L.SLIDER_W, L.SLIDER_H, uiScale)

        local mouseRatio = math.max(0, math.min(1, (posX - sx) / sw))
        local valueRatio = p.reversed and (1.0 - mouseRatio) or mouseRatio
        self:setValue(p, p.min + (p.max - p.min) * valueRatio)
    end
end

function Cal:update(dt)
    if not self.visible then return end
    if not self:isGameHudVisible() then return end
    local pages = self:getAvailablePages()
    local valid = false
    for _, p in ipairs(pages) do
        if p == Cal.currentPage then valid = true; break end
    end
    if not valid then
        Cal.currentPage = pages[1]
    end

    if not self:getTargetVehicle() then
        self:forceClose()
        return
    end

    local currentScale = self:getUIScale()
    if currentScale ~= self.lastUIScale then
        self.lastUIScale = currentScale
    end

    if self.isInteractive then
        local mx, my = g_inputBinding:getMousePosition()
        if self.isDragging or self.dragging then
            self:mouseMove(mx, my)
        end

        if g_mouseHandler then
            if self.isDragging then
                g_mouseHandler:setCursor(MouseCursor.MOVE)
            elseif self.dragging then
                g_mouseHandler:setCursor(MouseCursor.HAND)
            else
                g_mouseHandler:setCursor(MouseCursor.NORMAL)
            end
        end
    end
end

function Cal:integrateWithGame()
    if g_currentMission then
        if g_currentMission.mouseEvent then
            g_currentMission.mouseEvent = Utils.appendedFunction(g_currentMission.mouseEvent,
                function(mission, posX, posY, isDown, isUp, button)
                    if TTD_Calibration.instance then
                        return TTD_Calibration.instance:mouseEvent(posX, posY, isDown, isUp, button)
                    end
                end)
        end
    end
end

function TTD_Calibration.registerGlobalActionEvents()
    if not g_inputBinding then return end

    local function reg(actionName, callback)
        local action = InputAction[actionName]
        if action == nil then
            print("[TTD Cal] InputAction not found: " .. tostring(actionName))
            return
        end
        g_inputBinding:registerActionEvent(action, TTD_Calibration, callback, false, true, false, true)
    end

    reg("TTD_CALIBRATION", function()
        TTD_Calibration:toggle()
    end)

    reg("TTD_CAL_TOGGLE_MOUSE", function()
        TTD_Calibration:toggleInteractive()
    end)
end

function Cal:loadMap(name)
    -- No UI or key bindings on a dedicated server.
    if Shared.isDedicatedServer and Shared.isDedicatedServer() then
        return
    end
    self:integrateWithGame()
    self:loadSavedPosition()

    if PlayerInputComponent and PlayerInputComponent.registerGlobalPlayerActionEvents then
        PlayerInputComponent.registerGlobalPlayerActionEvents = Utils.appendedFunction(
            PlayerInputComponent.registerGlobalPlayerActionEvents,
            function(...)
                TTD_Calibration.registerGlobalActionEvents()
            end)
    end

    TTD_Calibration.registerGlobalActionEvents()
end

function Cal:deleteMap()
    if self.visible and self.isInteractive then
        g_inputBinding:revertContext()
        g_inputBinding:setShowMouseCursor(false)
    end
    if g_inputBinding then
        g_inputBinding:removeActionEventsByTarget(Cal)
    end
    Cal.mouseEventId = nil
    self.visible = false
    self.isInteractive = false
    self._icons = {}
    self._atlasLoaded = false
end

addModEventListener(Cal)

g_TTD_Calibration = Cal
print(string.format("[TTD Cal] loaded version %s", Cal.VERSION))