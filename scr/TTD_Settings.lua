-- TTD Settings
-- Author: WDmods (Ivan Weder)

TTD_Settings = {}

TTD_Settings.difficultyTexts = {
    g_i18n:getText("ui_ttdDifficulty_easy"),
    g_i18n:getText("ui_ttdDifficulty_medium"),
    g_i18n:getText("ui_ttdDifficulty_hard"),
}
TTD_Settings.surfaceModeTexts = {
    g_i18n:getText("ui_ttdSurfaceMode_field_only"),
    g_i18n:getText("ui_ttdSurfaceMode_full"),
	g_i18n:getText("ui_ttdSurfaceMode_roads_only"),
}

function TTD_Settings:onFrameOpen()
    if TTD_Settings.difficultyOption == nil then
        TTD_Settings.cachedFrame = self

        TTD_Settings:addTitle(self)

        TTD_Settings.difficultyOption = TTD_Settings:addMultiTextOption(
            self,
            "onDifficultyChanged",
            TTD_Settings.difficultyTexts,
            g_i18n:getText("ui_ttdDifficulty_title"),
            g_i18n:getText("ui_ttdDifficulty_description")
        )
        TTD_Settings.surfaceModeOption = TTD_Settings:addMultiTextOption(
            self,
            "onSurfaceModeChanged",
            TTD_Settings.surfaceModeTexts,
            g_i18n:getText("ui_ttdSurfaceMode_title"),
            g_i18n:getText("ui_ttdSurfaceMode_description")
        )
        TTD_Settings.deformationOption = TTD_Settings:addBinaryOption(
            self,
            "onDeformationChanged",
            g_i18n:getText("ui_ttdDeformation_title"),
            g_i18n:getText("ui_ttdDeformation_description")
        )

        self.gameSettingsLayout:invalidateLayout()
        self:updateAlternatingElements(self.gameSettingsLayout)
        self:updateGeneralSettings(self.gameSettingsLayout)
    else
        TTD_Settings.cachedFrame = self
    end

    TTD_Settings:updateSettings()
end

function TTD_Settings:addTitle(inGameMenuSettingsFrame)
    local textElement = TextElement.new()
    local textElementProfile = g_gui:getProfile("fs25_settingsSectionHeader")
    textElement.name = "sectionHeader"
    textElement:loadProfile(textElementProfile, true)
    textElement:setText(g_i18n:getText("ui_ttdSettings_title"))
    inGameMenuSettingsFrame.gameSettingsLayout:addElement(textElement)
    textElement:onGuiSetupFinished()
    textElement.focusId = FocusManager:serveAutoFocusId()
end

function TTD_Settings:addMultiTextOption(inGameMenuSettingsFrame, onClickCallback, texts, title, tooltip)
    local bitMap = BitmapElement.new()
    local bitMapProfile = g_gui:getProfile("fs25_multiTextOptionContainer")
    bitMap:loadProfile(bitMapProfile, true)
    bitMap.focusId = FocusManager:serveAutoFocusId()

    local multiTextOption = MultiTextOptionElement.new()
    local multiTextOptionProfile = g_gui:getProfile("fs25_settingsMultiTextOption")
    multiTextOption:loadProfile(multiTextOptionProfile, true)
    multiTextOption.target = TTD_Settings
    multiTextOption:setCallback("onClickCallback", onClickCallback)
    multiTextOption:setTexts(texts)
    multiTextOption.focusId = FocusManager:serveAutoFocusId()

    local multiTextOptionTitle = TextElement.new()
    local multiTextOptionTitleProfile = g_gui:getProfile("fs25_settingsMultiTextOptionTitle")
    multiTextOptionTitle:loadProfile(multiTextOptionTitleProfile, true)
    multiTextOptionTitle:setText(title)
    multiTextOptionTitle.focusId = FocusManager:serveAutoFocusId()

    local multiTextOptionTooltip = TextElement.new()
    local multiTextOptionTooltipProfile = g_gui:getProfile("fs25_multiTextOptionTooltip")
    multiTextOptionTooltip.name = "ignore"
    multiTextOptionTooltip:loadProfile(multiTextOptionTooltipProfile, true)
    multiTextOptionTooltip:setText(tooltip)
    multiTextOptionTooltip.focusId = FocusManager:serveAutoFocusId()

    multiTextOption:addElement(multiTextOptionTooltip)
    bitMap:addElement(multiTextOption)
    bitMap:addElement(multiTextOptionTitle)

    FocusManager:loadElementFromCustomValues(bitMap, nil, nil, false, false)
    FocusManager:loadElementFromCustomValues(multiTextOption, nil, nil, false, false)
    FocusManager:loadElementFromCustomValues(multiTextOptionTitle, nil, nil, false, false)

    multiTextOption:onGuiSetupFinished()
    multiTextOptionTitle:onGuiSetupFinished()
    multiTextOptionTooltip:onGuiSetupFinished()

    inGameMenuSettingsFrame.gameSettingsLayout:addElement(bitMap)
    bitMap:onGuiSetupFinished()

    return multiTextOption
end

function TTD_Settings:addBinaryOption(inGameMenuSettingsFrame, onClickCallback, title, tooltip)
    local bitMap = BitmapElement.new()
    local bitMapProfile = g_gui:getProfile("fs25_multiTextOptionContainer")
    bitMap:loadProfile(bitMapProfile, true)
    bitMap.focusId = FocusManager:serveAutoFocusId()

    local binaryOption = BinaryOptionElement.new()
    local binaryProfile = g_gui:getProfile("fs25_settingsBinaryOption")
    binaryOption:loadProfile(binaryProfile, true)
    binaryOption.target = TTD_Settings
    binaryOption:setCallback("onClickCallback", onClickCallback)
    binaryOption.focusId = FocusManager:serveAutoFocusId()

    local binaryTitle = TextElement.new()
    local binaryTitleProfile = g_gui:getProfile("fs25_settingsMultiTextOptionTitle")
    binaryTitle:loadProfile(binaryTitleProfile, true)
    binaryTitle:setText(title)
    binaryTitle.focusId = FocusManager:serveAutoFocusId()

    local binaryTooltip = TextElement.new()
    local binaryTooltipProfile = g_gui:getProfile("fs25_multiTextOptionTooltip")
    binaryTooltip.name = "ignore"
    binaryTooltip:loadProfile(binaryTooltipProfile, true)
    binaryTooltip:setText(tooltip)
    binaryTooltip.focusId = FocusManager:serveAutoFocusId()

    local lockOverlay = ButtonElement.new()
    local lockProfile = g_gui:getProfile("fs25_settingsMultiTextOptionLocked")
    lockOverlay:loadProfile(lockProfile, true)
    lockOverlay.name = "iconDisabled"
    lockOverlay.target = TTD_Settings
    lockOverlay:setCallback("onClickCallback", "onClickLockedIcon")
    lockOverlay:setCallback("onFocusCallback", "onFocusLockedIcon")
    lockOverlay.focusId = FocusManager:serveAutoFocusId()

    local lockTooltip = TextElement.new()
    local lockTooltipProfile = g_gui:getProfile("fs25_multiTextOptionTooltip")
    lockTooltip.name = "ignore"
    lockTooltip:loadProfile(lockTooltipProfile, true)
    lockTooltip:setText(g_i18n:getText("ui_ttdDeformation_locked"))
    lockTooltip:setPosition(940 / 1920, 0)
    lockTooltip.focusId = FocusManager:serveAutoFocusId()

    lockOverlay:addElement(lockTooltip)

    binaryOption:addElement(binaryTooltip)
    bitMap:addElement(binaryOption)
    bitMap:addElement(lockOverlay)
    bitMap:addElement(binaryTitle)

    FocusManager:loadElementFromCustomValues(bitMap, nil, nil, false, false)
    FocusManager:loadElementFromCustomValues(binaryOption, nil, nil, false, false)
    FocusManager:loadElementFromCustomValues(binaryTitle, nil, nil, false, false)
    FocusManager:loadElementFromCustomValues(lockOverlay, nil, nil, false, false)

    binaryOption:onGuiSetupFinished()
    binaryTitle:onGuiSetupFinished()
    binaryTooltip:onGuiSetupFinished()
    lockOverlay:onGuiSetupFinished()
    lockTooltip:onGuiSetupFinished()

    inGameMenuSettingsFrame.gameSettingsLayout:addElement(bitMap)
    bitMap:onGuiSetupFinished()

    TTD_Settings.deformationLock = lockOverlay

    return binaryOption
end

function TTD_Settings:updateSettings()
    if TTD_Settings.difficultyOption == nil then
        return
    end

    local difficulties = {"easy", "medium", "hard"}
    local currentDifficulty = g_TTD_Shared.CONFIG.DIFFICULTY or "medium"

    for index, diff in ipairs(difficulties) do
        if diff == currentDifficulty then
            TTD_Settings.difficultyOption:setState(index)
            break
        end
    end

    if TTD_Settings.surfaceModeOption ~= nil then
        local modes = {"field_only", "full", "roads_only"}
        local currentMode = g_TTD_Shared.CONFIG.SURFACE_MODE or "full"
        for index, mode in ipairs(modes) do
            if mode == currentMode then
                TTD_Settings.surfaceModeOption:setState(index)
                break
            end
        end
    end

    if TTD_Settings.deformationOption ~= nil then
        local isFieldOnly = (g_TTD_Shared.CONFIG.SURFACE_MODE == "field_only")

        if isFieldOnly then
            TTD_Settings.deformationOption:setIsChecked(false, true)
            g_TTD_Shared.CONFIG.DEFORMATION_MODE = "off"
        else
            local enabled = (g_TTD_Shared.CONFIG.DEFORMATION_MODE ~= "off")
            TTD_Settings.deformationOption:setIsChecked(enabled, true)
        end

        TTD_Settings.deformationOption:setDisabled(isFieldOnly)

        if TTD_Settings.deformationLock ~= nil then
            TTD_Settings.deformationLock:setDisabled(not isFieldOnly)
        end
    end
end

function TTD_Settings:onDifficultyChanged(state)
    local difficulties = {"easy", "medium", "hard"}
    local newDifficulty = difficulties[state]

    g_TTD_Shared.CONFIG.DIFFICULTY = newDifficulty

    local Shared = g_TTD_Shared
    if g_server ~= nil then
        g_server:broadcastEvent(TTDSettingsEvent.new(
            newDifficulty,
            Shared.CONFIG.SURFACE_MODE,
            Shared.CONFIG.DEFORMATION_MODE
        ))
    elseif g_client ~= nil then
        local conn = g_client:getServerConnection()
        if conn then
            conn:sendEvent(TTDSettingsEvent.new(
                newDifficulty,
                Shared.CONFIG.SURFACE_MODE,
                Shared.CONFIG.DEFORMATION_MODE
            ))
        end
    end

    TTD_Settings:updateSettings()
    TTD_Settings.cachedFrame:playSample(GuiSoundPlayer.SOUND_SAMPLES.CLICK)
end

function TTD_Settings:onSurfaceModeChanged(state)
    local modes = {"field_only", "full", "roads_only"}
    local newMode = modes[state]

    g_TTD_Shared.CONFIG.SURFACE_MODE = newMode

    local Shared = g_TTD_Shared
    if g_server ~= nil then
        g_server:broadcastEvent(TTDSettingsEvent.new(
            Shared.CONFIG.DIFFICULTY,
            newMode,
            Shared.CONFIG.DEFORMATION_MODE
        ))
    elseif g_client ~= nil then
        local conn = g_client:getServerConnection()
        if conn then
            conn:sendEvent(TTDSettingsEvent.new(
                Shared.CONFIG.DIFFICULTY,
                newMode,
                Shared.CONFIG.DEFORMATION_MODE
            ))
        end
    end

    TTD_Settings:updateSettings()
    TTD_Settings.cachedFrame:playSample(GuiSoundPlayer.SOUND_SAMPLES.CLICK)
end

function TTD_Settings:onDeformationChanged()
    local state = TTD_Settings.deformationOption:getState()
    local enabled = (state == BinaryOptionElement.STATE_RIGHT)
    g_TTD_Shared.CONFIG.DEFORMATION_MODE = enabled and "on" or "off"

    local Shared = g_TTD_Shared
    local defMode = enabled and "on" or "off"
    if g_server ~= nil then
        g_server:broadcastEvent(TTDSettingsEvent.new(
            Shared.CONFIG.DIFFICULTY,
            Shared.CONFIG.SURFACE_MODE,
            defMode
        ))
    elseif g_client ~= nil then
        local conn = g_client:getServerConnection()
        if conn then
            conn:sendEvent(TTDSettingsEvent.new(
                Shared.CONFIG.DIFFICULTY,
                Shared.CONFIG.SURFACE_MODE,
                defMode
            ))
        end
    end

    TTD_Settings.cachedFrame:playSample(GuiSoundPlayer.SOUND_SAMPLES.CLICK)
end

function TTD_Settings:onClickLockedIcon()
end

function TTD_Settings:onFocusLockedIcon(icon)
    if TTD_Settings.cachedFrame ~= nil and TTD_Settings.cachedFrame.gameSettingsLayout ~= nil then
        TTD_Settings.cachedFrame.gameSettingsLayout:scrollToMakeElementVisible(icon)
    end
end

InGameMenuSettingsFrame.onFrameOpen = Utils.appendedFunction(
    InGameMenuSettingsFrame.onFrameOpen,
    TTD_Settings.onFrameOpen
)