-- Shared Appearance services under a cold Forever client and sparse media registry.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function fire(control, event, ...)
    local callback = control:GetScript(event)
    if callback then callback(control, ...) end
    for _, hook in ipairs(control.hooks[event] or {}) do hook(control, ...) end
end
local activated = {}
local env, addon, test = fixtures.loadStatsPro("enUS", {
    forever = true,
    lsmFonts = {},
    -- A file-table miss does not prevent the attached FontObject from loading
    -- the font. Exercise activation before caching an invalid built-in path.
    isKnownFontFile = function() return false end,
    setFontResult = function(_, path) return activated[path] == true end,
    fontObjectSetFontResult = function(object, path)
        if object.name == "StatsProFontAssetActivator" then activated[path] = true end
        return true
    end,
})
env.__fireEvent("PLAYER_ENTERING_WORLD")
local fonts = addon.settingsUI.fontPicker.BuildFontsList(addon, true)
assert(#fonts >= 4, "cold built-in fonts remain available with an empty SharedMedia registry")
addon:OpenConfigMenu()
-- Native widget styling can make a FontString use a private font object.
-- Its registry entry still refers to the old semantic group. Match the observed
-- partial detachment before switching scripts; assert rollback and recovery too.
local detachedRegion = assert(test.configFontState().entries[1]).region
local oldFont, oldSize, oldFlags = detachedRegion:GetFont()
detachedRegion:SetFont(oldFont, oldSize, oldFlags)
local switched = test.applyConfigFont("Fonts\\ARKai_T.ttf", true)
assert(switched, "Settings font switch survives a detached styled region")
for _, entry in ipairs(test.configFontState().entries) do
    local expected = entry.nameText and addon.sharedFonts.baseline.path or "Fonts\\ARKai_T.ttf"
    assert(entry.actualFont == expected, "Settings regions switch to their assigned fonts")
end
for _, locale in ipairs({ "ruRU", "koKR", "zhCN", "zhTW" }) do
    local requirement = test.registrySnapshot().localeGlyphReq[locale]
    local path = test.findCompatibleFont("Fonts\\FRIZQT__.TTF", requirement)
    assert(path and test.fontSupports(path, requirement), "compatible client font for " .. locale)
    local info = {}
    addon.settingsUI.localization.MenuInfo(addon, info, locale)
    assert(info.fontObject, "language menu has its own font for " .. locale)
    assert(test.fontSupports(info.fontObject:GetFont(), requirement), "readable menu row for " .. locale)
    assert(not info.icon and not info.iconInfo and not info.tCoordLeft and not info.tCoordRight,
        "language names have no decorative image for " .. locale)
    addon.settingsUI.localization.Preview(addon, locale)
    local state = test.panelFontState()
    assert(test.fontSupports(state.mainAppliedFont, requirement), "readable HUD preview for " .. locale)
    for _, entry in ipairs(test.configFontState().entries) do
        assert(test.fontSupports(entry.actualFont, requirement), "readable Settings region for " .. locale)
    end
    addon.settingsUI.localization.CancelPreview(addon)
end
local auto = {}
addon.settingsUI.localization.MenuInfo(addon, auto, "auto")
assert(not auto.icon and not auto.tCoordLeft, "Auto uses a readable name without a country image")
for _, option in ipairs(test.registrySnapshot().languageOptions) do
    local info = {}
    addon.settingsUI.localization.MenuInfo(addon, info, option.value)
    assert(info.fontObject and not info.icon and not info.iconInfo and not info.tCoordLeft and
        not info.tCoordRight and not info.tCoordTop and not info.tCoordBottom,
        "every language row keeps its readable font without images: " .. option.value)
end
local dropdown = env.StatsProLanguageDropdown
dropdown.dropdownInit()
assert(#dropdown.dropdownEntries == #test.registrySnapshot().languageOptions,
    "every language remains selectable by name")
for _, info in ipairs(dropdown.dropdownEntries) do
    assert(type(info.text) == "string" and info.text ~= "" and not info.icon and not info.iconInfo,
        "rendered language choices contain names only")
end
local retailEnv, retailAddon, retailTest = fixtures.loadStatsPro("enUS")
retailEnv.__fireEvent("PLAYER_ENTERING_WORLD")
retailAddon:OpenConfigMenu()
local retailDropdown = retailEnv.StatsProLanguageDropdown
retailDropdown.dropdownInit()
assert(#retailDropdown.dropdownEntries == #retailTest.registrySnapshot().languageOptions,
    "Retail keeps every language choice")
for _, info in ipairs(retailDropdown.dropdownEntries) do
    assert(type(info.text) == "string" and info.text ~= "" and not info.icon and not info.iconInfo and
        not info.text:find("|T", 1, true), "Retail language choices contain names only")
end

local rollbackEnv, rollbackAddon, rollbackTest = fixtures.loadStatsPro("enUS", {
    forever = true,
    setFontResult = function(region, path)
        if region.failFontSwitch and path == "Fonts\\ARKai_T.ttf" then
            region.font, region.fontSize, region.fontFlags = nil, nil, nil
            return false
        end
        return true
    end,
})
rollbackEnv.__fireEvent("PLAYER_ENTERING_WORLD")
rollbackAddon:OpenConfigMenu()
local before = rollbackTest.configFontState()
local private = before.entries[1].region
private:SetFont(private:GetFont())
private.failFontSwitch = true
assert(not rollbackTest.applyConfigFont("Fonts\\ARKai_T.ttf", true), "failed detached font aborts switch")
for index, entry in ipairs(rollbackTest.configFontState().entries) do
    assert(entry.actualFont == before.entries[index].actualFont, "group/direct rollback restores every Settings font")
    assert(entry.actualText == before.entries[index].actualText, "rollback preserves Settings text")
end
private.failFontSwitch = false
assert(rollbackTest.applyConfigFont("Fonts\\ARKai_T.ttf", true), "font switch recovers after direct failure")
for _, entry in ipairs(rollbackTest.configFontState().entries) do
    local expected = entry.nameText and addon.sharedFonts.baseline.path or "Fonts\\ARKai_T.ttf"
    assert(entry.actualFont == expected, "recovery restores each Settings font role")
end

local warmed = {}
local crossEnv, crossAddon, crossTest = fixtures.loadStatsPro("enUS", {
    forever = true,
    statsProDB = { forceLocale = "zhCN", font = "Fonts\\ARHei.TTF",
        fontBeforeAutoSwitch = "Fonts\\FRIZQT__.TTF" },
    isKnownFontFile = function() return false end,
    setFontResult = function(_, path)
        return path == "Fonts\\ARHei.TTF" or warmed[path] == true
    end,
    fontObjectSetFontResult = function(object, path)
        if object.name == "StatsProFontAssetActivator" then warmed[path] = true end
        return true
    end,
})
crossEnv.__fireEvent("PLAYER_ENTERING_WORLD")
crossAddon:OpenConfigMenu()
local autoChinese = {}
crossAddon.settingsUI.localization.MenuInfo(crossAddon, autoChinese, "auto")
for _, option in ipairs(crossTest.registrySnapshot().languageOptions) do
    if option.value ~= "auto" then
        crossAddon.settingsUI.localization.MenuInfo(crossAddon, {}, option.value)
    end
end
assert(crossTest.fontSupports(autoChinese.fontObject:GetFont(), "Hans"), "Auto sentence uses Chinese glyphs")
crossAddon.settingsUI.localization.Preview(crossAddon, "ruRU")
assert(crossTest.panelFontState().mainAppliedFont == "Fonts\\ARIALN.TTF", "Russian HUD returns to normal Cyrillic face")
assert(crossTest.configFontState().currentFont == "Fonts\\ARIALN.TTF", "Russian Settings uses normal Cyrillic face")
crossAddon.settingsUI.localization.CancelPreview(crossAddon)
crossAddon.settingsUI.localization.Preview(crossAddon, "koKR")
assert(crossTest.fontSupports(crossTest.configFontState().currentFont, "Hangul"), "cold Korean Settings font activates")
assert(crossTest.fontSupports(crossTest.panelFontState().mainAppliedFont, "Hangul"), "cold Korean HUD font activates")
crossAddon.settingsUI.localization.CancelPreview(crossAddon)
local function selectLanguage(locale)
    local dropdown = crossEnv.StatsProLanguageDropdown
    dropdown.dropdownInit()
    for _, info in ipairs(dropdown.dropdownEntries) do
        if info.value == locale then info.func(); return end
    end
    error("language option missing: " .. locale)
end
selectLanguage("ruRU")
assert(crossTest.panelFontState().mainAppliedFont == "Fonts\\ARIALN.TTF", "committed Russian restores normal Cyrillic face")
assert(crossTest.profileState().settings.fontBeforeAutoSwitch == "Fonts\\FRIZQT__.TTF", "Russian fallback preserves original choice")
selectLanguage("enUS")
assert(crossTest.profileState().settings.font == "Fonts\\ARHei.TTF", "language switches preserve the original legacy stored bytes")
assert(crossAddon.fontRuntime.preferredPath() == "Fonts\\FRIZQT__.TTF" and crossTest.panelFontState().mainAppliedFont == "Fonts\\FRIZQT__.TTF", "English renders the original legacy intention")
assert(crossTest.profileState().settings.fontBeforeAutoSwitch == "Fonts\\FRIZQT__.TTF", "automatic language changes keep legacy intention until explicit selection")

-- Menu and committed caption use the same native names in both client flavors.
local nativeNames = {
    enUS = "English", deDE = "Deutsch", esES = "Español (España)",
    esMX = "Español (Latinoamérica)", frFR = "Français", itIT = "Italiano",
    ptBR = "Português (Brasil)", ruRU = "Русский", koKR = "한국어",
    zhCN = "简体中文", zhTW = "繁體中文",
}
for _, forever in ipairs({ false, true }) do
    local namesEnv, namesAddon = fixtures.loadStatsPro("enUS", { forever = forever })
    namesEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    namesAddon:OpenConfigMenu()
    local choices = namesEnv.StatsProLanguageDropdown
    for locale, expected in pairs(nativeNames) do
        choices.dropdownInit()
        local selected
        for _, row in ipairs(choices.dropdownEntries) do
            if row.value == locale then selected = row end
        end
        assert(selected and selected.text == expected, "native menu name: " .. locale)
        selected.func()
        assert(choices.dropdownText == expected, "complete committed caption: " .. locale)
    end
    choices.dropdownInit()
    for _, row in ipairs(choices.dropdownEntries) do
        if row.value == "auto" then row.func() end
    end
    assert(choices.dropdownText == "English", "Auto restores current client name")
end

-- A missing script font must leave readable names instead of unsupported glyphs.
for _, forever in ipairs({ false, true }) do
    local missingEnv, missingAddon, missingTest = fixtures.loadStatsPro("enUS", {
        forever = forever,
        isKnownFontFile = function() return false end,
        setFontResult = function(_, path) return path == "Fonts\\FRIZQT__.TTF" end,
        fontObjectSetFontResult = function(_, path) return path == "Fonts\\FRIZQT__.TTF" end,
    })
    missingEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    missingAddon:OpenConfigMenu()
    local choices = missingEnv.StatsProLanguageDropdown
    choices.dropdownInit()
    for _, row in ipairs(choices.dropdownEntries) do
        local expected = ({ ruRU = "Russian", koKR = "Korean",
            zhCN = "Chinese (Simplified)", zhTW = "Chinese (Traditional)" })[row.value]
        if expected then
            assert(row.text == expected, "readable fallback menu: " .. row.value)
            row.func()
            assert(choices.dropdownText == expected, "readable fallback caption: " .. row.value)
            assert(missingTest.getDB("forceLocale") == row.value,
                "fallback preserves the chosen language: " .. row.value)
        end
    end
end
-- Auto must also be readable when the client language's script font is absent.
for _, forever in ipairs({ false, true }) do
    local autoEnv, autoAddon = fixtures.loadStatsPro("zhCN", {
        forever = forever, statsProDB = { forceLocale = "enUS" },
        isKnownFontFile = function() return false end,
        setFontResult = function(_, path) return path == "Fonts\\FRIZQT__.TTF" end,
        fontObjectSetFontResult = function(_, path) return path == "Fonts\\FRIZQT__.TTF" end,
    })
    autoEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    autoAddon:OpenConfigMenu()
    autoEnv.StatsProLanguageDropdown.dropdownInit()
    local first = autoEnv.StatsProLanguageDropdown.dropdownEntries[1]
    assert(first.text == "Auto (current: Chinese (Simplified))", "Auto script fallback")
end

local function sliderMouse(slider, event)
    local handler = slider:GetScript(event)
    if handler then handler(slider, "LeftButton") end
    for _, hook in ipairs(slider.hooks[event] or {}) do hook(slider, "LeftButton") end
end

-- A physical press belongs to its original draft even if the UI is hidden,
-- rebuilt for a new profile, or briefly unavailable in combat.
for _, forever in ipairs({ false, true }) do
    local function interrupted(key, name, first, late)
        local combat = false
        local game, product, api = fixtures.loadStatsPro("enUS", {
            forever = forever, inCombatLockdown = function() return combat end,
        })
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        product:OpenConfigMenu()
        local window, slider = game.StatsProConfigFrame, game[name]
        local function open()
            window:Show()
            window.SwitchToTab(3)
            assert(slider:IsVisible())
        end
        open()
        local route, styles = product.settingsUI.context.layoutDraft, product.appearancePresets
        local saved = api.profileState().settings[key]
        local function press()
            sliderMouse(slider, "OnMouseDown")
            slider:SetValue(first)
            assert(styles.session.candidate[key] == first)
        end
        local function rejectLate(expected)
            slider:SetValue(late)
            sliderMouse(slider, "OnMouseUp")
            assert(api.profileState().settings[key] == saved, name .. " wrote through after interruption")
            assert(slider:GetValue() == expected, name .. " accepted a stale value")
        end
        press()
        window:Hide()
        rejectLate(saved)
        open()
        press()
        window.SwitchToTab(2)
        assert(game.StatsProLayoutEditorundo:IsVisible(), name .. " lost Undo after switching tabs")
        rejectLate(first)
        assert(styles.session.candidate[key] == first)
        open()
        local undo = game.StatsProLayoutEditorundo
        undo:GetScript("OnClick")(undo)
        assert(not styles.session and slider:GetValue() == saved)
        -- Hiding just the active control can also lose the mouse-up.
        -- Its last accepted value must be undoable before the next gesture.
        press()
        slider:Hide()
        slider:Show()
        assert(undo:IsVisible() and undo:IsEnabled(), name .. " lost Undo when hidden")
        rejectLate(first)
        undo:GetScript("OnClick")(undo)
        assert(not styles.session and slider:GetValue() == saved)
        press()
        game.__fireEvent("PLAYER_REGEN_DISABLED")
        game.__fireEvent("PLAYER_REGEN_ENABLED")
        rejectLate(first)
        assert(styles.session.candidate[key] == first)
        undo:GetScript("OnClick")(undo)
        assert(not styles.session and slider:GetValue() == saved)
        combat = true
        sliderMouse(slider, "OnMouseDown")
        combat = false
        rejectLate(saved)

        -- A gained activation can arrive before or after a repaint. An
        -- interrupted drag must not re-open the old preview in the new draft.
        for _, redraw in ipairs({ false, true }) do
            sliderMouse(slider, "OnMouseDown")
            product.profileRuntime.activationCount = product.profileRuntime.activationCount + 1
            if redraw then assert(product:RunUpdateStatsSafe()) end
            rejectLate(saved)
            assert(not styles.session and not route:HasActions())
        end
        press()
        window:Hide()
        open()
        slider:SetValue(late)
        assert(not styles.session and slider:GetValue() == saved)
        press() -- a new gesture recovers from a lost mouse-up
        slider:SetValue(late)
        sliderMouse(slider, "OnMouseUp")
        assert(styles.session.candidate[key] == late)
        undo:GetScript("OnClick")(undo)
        assert(not styles.session and slider:GetValue() == saved)
    end
    interrupted("fontSize", "StatsProFontSlider", 28, 31)
    interrupted("textAlpha", "StatsProTextAlphaSlider", 60, 75)
    interrupted("panelBackgroundAlpha", "StatsProPanelBackgroundSlider", 35, 50)

    local custom, styled, test = fixtures.loadStatsPro("enUS", {
        forever = forever, statsProDB = { appearancePresetID = "custom",
            fontSize = 19, textAlpha = 85, panelBackgroundAlpha = 15 },
    })
    custom.__fireEvent("PLAYER_ENTERING_WORLD")
    styled:OpenConfigMenu()
    custom.StatsProConfigFrame.SwitchToTab(3)
    local route, styles = styled.settingsUI.context.layoutDraft, styled.appearancePresets
    local function returnToStart(key, slider, first, second)
        assert(slider:IsVisible())
        local saved = test.profileState().settings[key]
        local function dragBack()
            local start = slider:GetValue()
            sliderMouse(slider, "OnMouseDown")
            slider:SetValue(second)
            assert(styles.session.candidate[key] == second)
            slider:SetValue(start)
            sliderMouse(slider, "OnMouseUp")
        end
        dragBack()
        assert(not styles.session and not route:HasActions(), key .. " should leave the custom style unchanged")
        slider:SetValue(first)
        dragBack()
        local undo = custom.StatsProLayoutEditorundo
        assert(undo:IsVisible() and styles.session.candidate[key] == first)
        undo:GetScript("OnClick")(undo)
        assert(not styles.session and slider:GetValue() == saved, key .. " created an empty Undo step")
        dragBack()
        local redo = custom.StatsProLayoutEditorredo
        assert(redo:IsVisible(), key .. " erased Redo")
        redo:GetScript("OnClick")(redo)
        assert(styles.session.candidate[key] == first and test.profileState().settings[key] == saved)
        local discard = custom.StatsProLayoutEditorcancel
        discard:GetScript("OnClick")(discard)
        assert(not route:HasActions() and not styles.session and slider:GetValue() == saved)
    end
    returnToStart("fontSize", custom.StatsProFontSlider, 26, 31)
    returnToStart("textAlpha", custom.StatsProTextAlphaSlider, 60, 75)
    returnToStart("panelBackgroundAlpha", custom.StatsProPanelBackgroundSlider, 35, 50)
end

for _, forever in ipairs({ false, true }) do
    local appearanceEnv, appearanceAddon, appearanceTest = fixtures.loadStatsPro("enUS", { forever = forever })
    appearanceEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    appearanceAddon:OpenConfigMenu()
    local owner = assert(appearanceEnv.StatsProConfigFrame)
    owner.SwitchToTab(3)
    assert(not appearanceEnv.StatsProAppearanceSample, "Appearance opens without a separate HUD sample")
    local geometry = appearanceTest.settingsDesignSnapshot().geometry
    local language = appearanceEnv.StatsProLanguageDropdown
    local galleryState = appearanceAddon.appearancePresets.ui
    local fieldTop = select(5, language:GetPoint())
    local fontY = select(5, appearanceEnv.StatsProFontDropdown:GetPoint())
    assert(appearanceEnv.StatsProFontDropdown:GetHeight() - fontY <= owner:GetHeight() - geometry.scrollTop - geometry.scrollBottom)
    assert(fieldTop < galleryState.manualY - galleryState.featured:GetHeight() and
        language:GetHeight() - fieldTop <= galleryState.ownerTab.contentHeight,
        "language stays accessible after featured cards within the regular tab scroll range")
    local chooseFont = assert(appearanceEnv.StatsProChooseCompatibleFont)
    local picker = appearanceAddon.settingsUI.fontPicker
    local function selectRow(dropdown, value)
        dropdown.dropdownInit()
        for _, row in ipairs(dropdown.dropdownEntries) do
            if row.value == value then row.func(); return end
        end
        error("missing appearance dropdown choice: " .. value)
    end
    local function setSlider(name, value)
        local slider = assert(appearanceEnv[name])
        assert(slider:IsVisible(), name .. " must exercise an actual user edit")
        slider:SetValue(value)
        slider:GetScript("OnValueChanged")(slider, value)
    end
    local function click(button)
        assert(button:IsVisible() and button:IsEnabled(), button:GetName())
        button:GetScript("OnClick")(button, "LeftButton")
    end

    assert(not chooseFont:IsShown(), "compatible English font leaves the warning action hidden")
    local defaultHeight = owner.appearanceTab.contentHeight
    local originalFont = appearanceTest.profileState().settings.font
    assert(picker.Preview(appearanceAddon, "Fonts\\ARIALN.TTF"))
    assert(appearanceTest.panelFontState().mainLabelFont == "Fonts\\ARIALN.TTF")
    picker.CancelPreview(appearanceAddon)
    assert(appearanceTest.profileState().settings.font == originalFont, "hover does not save a font")

    local original = appearanceEnv.CopyTable(appearanceEnv.StatsProDB)
    local gallery = appearanceAddon.appearancePresets.ui
    click(gallery.buttons.arcane)
    local themedSize = appearanceTest.panelFontState().mainLabelSize
    local slider = appearanceEnv.StatsProFontSlider
    sliderMouse(slider, "OnMouseDown")
    for size = themedSize + 1, 32 do setSlider("StatsProFontSlider", size) end
    sliderMouse(slider, "OnMouseUp")
    assert(appearanceTest.panelFontState().mainLabelSize == 32, "text size applies to the HUD")
    click(appearanceEnv.StatsProLayoutEditorundo)
    assert(appearanceTest.panelFontState().mainLabelSize == themedSize
        and slider:GetValue() == themedSize and gallery.buttons.arcane.statsProSelected,
        "the entire slider gesture takes one undo step")
    click(appearanceEnv.StatsProLayoutEditorredo)
    assert(appearanceEnv.StatsProFontSlider:GetValue() == 32)
    assert(appearanceEnv.StatsProTextAlphaSlider:IsVisible())
    setSlider("StatsProTextAlphaSlider", 65)
    assert(appearanceTest.panelVisualState().mainLabelAlpha == 0.65)
    setSlider("StatsProPanelBackgroundSlider", 40)
    assert(appearanceTest.panelVisualState().mainBackgroundTextureAlpha == 0.4)
    selectRow(appearanceEnv.StatsProTextOutlineDropdown, "thick")

    assert(appearanceTest.panelFontState().mainAppliedTextOutlineStyle == "thick", "outline applies to the HUD")
    assert(appearanceAddon.presetRuntime.ValuesEqual(original, appearanceEnv.StatsProDB),
        "visible typography and opacity edits stay in the shared draft")
    assert(appearanceEnv.StatsProTextAlphaSlider:IsVisible())
    owner.SwitchToTab(2)
    click(gallery.apply)
    local settings = appearanceTest.profileState().settings
    assert(settings.fontSize == 32 and settings.textAlpha == 65 and settings.panelBackgroundAlpha == 40
        and settings.textOutlineStyle == "thick" and settings.appearancePresetID == "custom")
    owner.SwitchToTab(3)

    assert(appearanceAddon.appearancePresets.StartPreview("high-contrast"))
    assert(appearanceAddon.appearancePresets.CancelPreview())
    local restored = appearanceTest.panelVisualState()
    assert(restored.mainLabelAlpha == 0.65 and restored.mainBackgroundTextureAlpha == 0.4,
        "cancelling the preset restores HUD opacity and background")

    appearanceAddon.settingsUI.localization.Preview(appearanceAddon, "ruRU")
    appearanceAddon.settingsUI.localization.CancelPreview(appearanceAddon)
    selectRow(appearanceEnv.StatsProLanguageDropdown, "ruRU")
    assert(chooseFont:IsShown(), "old preferred font requires coverage action")
    assert(owner.appearanceTab.contentHeight > defaultHeight, "warning and action fit the scroll content")
    assert(appearanceTest.profileState().settings.font == originalFont, "language fallback keeps the preference")
    local buttonBottom = 30
    chooseFont.GetBottom = function() return buttonBottom end
    chooseFont.GetTop = function() return buttonBottom + 26 end
    chooseFont.GetEffectiveScale = function() return 1 end
    appearanceEnv.UIParent.GetEffectiveScale = function() return 1 end
    picker.BuildFrame(appearanceAddon)
    picker.initialized = true
    picker.frame.GetEffectiveScale = function() return 1 end
    chooseFont:GetScript("OnClick")(chooseFont)
    assert(picker.frame:IsShown() and picker.frame.points[1][2] == chooseFont,
        "compatibility action opens the picker next to the warning")
    assert(picker.frame.points[1][1] == "BOTTOMLEFT" and picker.frame.points[1][3] == "TOPLEFT",
        "picker opens upward near the bottom of the viewport")
    picker.Hide(appearanceAddon)
    buttonBottom = 520
    chooseFont:GetScript("OnClick")(chooseFont)
    assert(picker.frame.points[1][1] == "TOPLEFT" and picker.frame.points[1][3] == "BOTTOMLEFT",
        "picker opens downward when there is room")
    assert(appearanceTest.profileState().settings.font == originalFont, "opening guide leaves preference unchanged")
    local compatible = assert(picker.BuildFontsList(appearanceAddon)[1], "the picker offers a compatible font")
    assert(picker.Pick(appearanceAddon, compatible))
    assert(not chooseFont:IsShown() and owner.appearanceTab.contentHeight == defaultHeight,
        "successful selection removes the warning and restores the compact layout")
    picker.Hide(appearanceAddon)
end
-- The name of a third-party font and a snapshot can be multilingual,
-- even when the selected HUD face is Latin-only.
for _, forever in ipairs({ false, true }) do
    local name, path = "PvP 동전", "Interface\\AddOns\\Media\\Mixed.ttf"
    local game, product, api = fixtures.loadStatsPro("enUS", {
        forever = forever, sharedBaseline = false, statsProDB = { font = path },
        unitClassToken = "WARRIOR", unitGUID = function() return "Player-1-FONT" end,
        getSpecialization = function() return 1 end, specID = 73, specName = "Protection", specRole = "TANK", primaryStat = 1,
        unitFullName = function() return "Игрок", "Realm" end,
        lsmFonts = { { name = name, path = path } },
    })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    game.SlashCmdList.STATSPRO("setup")
    assert(api.fontSupports(product.hudPresets.welcome.statsProView.identity:GetFont(), "Cyrillic"))
    product.hudPresets.welcome:Hide()
    product:OpenConfigMenu()
    game.StatsProConfigFrame.SwitchToTab(3)
    local picker, visible = product.settingsUI.fontPicker, nil
    picker.Show(product)
    for _, button in ipairs(picker.buttons) do
        if button.fontPath == path then visible = button.text end
    end
    assert(visible and api.fontSupports(visible:GetFont(), "Hangul"))
    assert(api.fontSupports(game.StatsProFontDropdownText:GetFont(), "Hangul"))
    picker.Hide(product)
    game.StatsProConfigFrame:Hide()
    product.smartCompare.Open()
    local input = game.StatsProCompareName
    input:SetText("力量")
    input:GetScript("OnTextChanged")(input)
    assert(api.fontSupports(input:GetFont(), "Hans"))
    assert(api.profileState().settings.font == path, "changing a name must preserve the HUD font")
end

for _, forever in ipairs({false, true}) do
    local game, product, api = fixtures.loadStatsPro("enUS", {
        forever=forever, unitClassToken="WARRIOR",
        unitGUID=function() return "Player-1-SETUPS" end,
        unitFullName=function() return "Игрок", "Realm" end,
        getSpecialization=function() return 1 end,
        specID=73, specName="Protection", specRole="TANK", primaryStat=1,
    })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    product:OpenConfigMenu()
    product.profileUI.OpenManager(true)
    local function click(button)
        assert(button:IsShown() and button:IsEnabled(), button:GetName() or "control is disabled")
        button:GetScript("OnClick")(button)
    end
    local function selectChoice(kind, name)
        for _, row in ipairs(product.profileUI.choiceRows) do
            local choice = row.choiceData
            if row:IsShown() and choice.kind == kind and choice.name == name then
                click(row)
                return
            end
        end
        error("choice missing: " .. kind)
    end
    local launch = game.StatsProProfileSetupsButton
    local accept = game.StatsProProfileOperationConfirmButton
    local input = game.StatsProProfileSetupName
    local name = "PvP – Арена"
    local initial = api.profileState()
    local root = initial.root
    local nextID, activeID = root.account.nextProfileID, product.dbRuntime.activeProfileID
    local originalSize = initial.settings.fontSize
    local ui = product.profileUI
    local host = game.StatsProConfigFrame
    assert(api.fontSupports(game.StatsProActiveProfileButton.statsProText:GetFont(), "Cyrillic"))
    assert(api.fontSupports(ui.managerRows[1].text:GetFont(), "Cyrillic"))
    assert(api.fontSupports(ui.managerRows[1].initial:GetFont(), "Cyrillic"))
    assert(api.fontSupports((forever and ui.detailCharacter or ui.detailContext):GetFont(), "Cyrillic"))
    local appearance = product.appearancePresets
    local classSample = appearance.ui.buttons.class.statsProPresetPreview[1]
    assert(classSample.stat:GetText() == (forever and "Agility" or "Crit"))
    assert(classSample.value.textColor.r == .92, "warrior class accent visible")
    assert(#ui.managerRows == (forever and 1 or 2), "Forever character uses one interactive row")
    click(ui.managerRows[1])
    assert(ui.selectedGUID == "Player-1-SETUPS" and ui.selectedSpecID)
    assert(ui.managerRows[forever and 1 or 2].statsProSelected,
        "only the resolved character or specialization row is selected")
    click(launch)
    selectChoice("save-setup")
    assert(input:IsShown() and input:HasFocus())
    input:SetText("|cffff0000invalid|r")
    click(accept)
    assert(input:IsShown() and root.account.namedSetups == nil, "invalid setup name leaves input open")
    input:SetText(name)
    input:GetScript("OnTextChanged")(input)
    assert(api.fontSupports(input:GetFont(), "Cyrillic"), "setup input uses the name's script")
    input:GetScript("OnEnterPressed")(input)
    assert(not input:IsShown() and not input:HasFocus())
    local code = assert(root.account.namedSetups[name])
    assert(product.profileTransfer.Parse(code).profileName == name, "setup names round-trip in UTF-8")
    click(launch)
    selectChoice("save-setup")
    input:SetText(name)
    click(accept)
    assert(input:IsShown() and root.account.namedSetups[name] == code, "save never replaces implicitly")
    input:GetScript("OnEscapePressed")(input)
    assert(not input:IsShown())
    local function prepare(kind)
        click(launch)
        selectChoice("setup", name)
        selectChoice(kind)
        assert(ui.pendingAction.kind == kind)
    end
    prepare("apply-setup")
    root.account.namedSetups[name] = code .. "BAD"
    click(accept)
    assert(ui.operationStatusReason == "stale", "a changed snapshot invalidates an open confirmation")
    prepare("apply-setup")
    click(accept)
    assert(ui.operationStatusReason == "invalid" and api.profileState().settings == initial.settings,
        "invalid transfers cannot replace a profile")
    root.account.namedSetups[name] = code
    initial.settings.fontSize = 21
    prepare("apply-setup")
    initial.settings.fontSize = 20
    click(accept)
    assert(initial.settings.fontSize == 20 and ui.operationStatusReason == "stale",
        "target profile changed after opening the setup")
    prepare("apply-setup")
    api.profileOps.setFailureStage("commit")
    click(accept)
    api.profileOps.setFailureStage(nil)
    assert(api.profileState().settings == initial.settings and initial.settings.fontSize == 20,
        "failed application restores the exact active profile")
    prepare("apply-setup")
    click(accept)
    assert(api.profileState().settings.fontSize == originalSize and root.account.namedSetups[name] == code)
    assert(root.account.nextProfileID == nextID and activeID == product.dbRuntime.activeProfileID)
    api.profileState().settings.fontSize = 19
    prepare("replace-setup")
    click(accept)
    assert(product.profileTransfer.Parse(root.account.namedSetups[name]).values.fontSize == 19)
    prepare("delete-setup")
    assert(api.fontSupports(ui.operationDialogMessage:GetFont(), "Cyrillic"), "readable setup confirmation")
    click(accept)
    assert(root.account.namedSetups == nil and api.profileState().settings.fontSize == 19)
    ui.HideManager()
    host.SwitchToTab(3)
    assert(appearance.StartPreview("compact"))
    assert(api.panelFontState().mainLabelSize == 11)
    host.SwitchToTab(2)
    assert(appearance.session and api.panelFontState().mainLabelSize == 11,
        "pinned style stays live on My HUD")
    host.SwitchToTab(1)
    assert(appearance.session and api.panelFontState().mainLabelSize == 11
        and api.profileState().settings.fontSize == 19, "All stats keeps the preview without saving")
    assert(appearance.ui.cancel:IsVisible() and appearance.ui.cancel == game.StatsProLayoutEditorcancel)
    click(appearance.ui.cancel)
    assert(not appearance.session and api.panelFontState().mainLabelSize == 19,
        "Discard restores the committed text size from All stats")
    ui.OpenManager(true)
    click(game.StatsProProfileAccountWideButton)
    click(accept)
    assert(root.account.accountWideEnabled)
    click(launch)
    selectChoice("save-setup")
    input:SetText(name)
    click(accept)
    local accountProfile = root.account.accountWideProfileID
    api.profileState().settings.fontSize = 26
    prepare("apply-setup")
    click(accept)
    assert(root.account.accountWideEnabled and root.account.accountWideProfileID == accountProfile
        and api.profileState().settings.fontSize == 19,
        "loading a setup keeps the account-wide assignment intact")
    local account = root.account
    for i = 2, product.profileOps.setupLimit do
        account.namedSetups["Slot " .. i] = code
    end
    click(launch)
    assert(not pcall(selectChoice, "save-setup"), "a full setup list prevents further saves")
    selectChoice("setup", name)
    selectChoice("delete-setup")
    click(accept)
    local _, names = product.profileOps.ReadSetups(root.account)
    assert(#names == product.profileOps.setupLimit - 1, "deleting can free a slot at capacity")
end

do
    local game, product = fixtures.loadStatsPro("enUS", { forever=true, unitClassToken="" })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    product:OpenConfigMenu()
    local appearance = product.appearancePresets
    local sample = appearance.ui.buttons.class.statsProPresetPreview[1].value
    assert(not appearance.StartPreview("class"), "do not save an unresolved placeholder palette")
    local blocked = false
    game.UnitClass = function()
        if blocked then error("temporarily blocked") end
        return "Hunter", "HUNTER", 3
    end
    assert(appearance.StartPreview("class") and sample.textColor.r == .71)
    assert(appearance.ApplyPreview())
    assert(appearance.CurrentID() == "class", "a late identity resolves before the first class preview")
    appearance.RefreshUI()
    assert(sample.textColor.r == .71, "class accent recovers when the player identity arrives late")
    blocked = true
    appearance.RefreshUI()
    assert(sample.textColor.r == .71, "a restricted read keeps the first clean class accent")
end

for _, forever in ipairs({ false, true }) do
    local game, product, api = fixtures.loadStatsPro("enUS", {
        forever=forever, unitGUID=function() return "Player-1-THEMES" end,
        getSpecialization=function() return 1 end,
        specID=73, specName="Protection", specRole="TANK", primaryStat=1,
    })
    local appearance, transfer = product.appearancePresets, product.profileTransfer
    local paint, panels = appearance.PaintBackdrop, {}
    appearance.PaintBackdrop = function(panel, ...)
        if panel.frame == game.StatsProFrame or panel.frame == game.StatsProDefensiveFrame then
            panels[panel.frame] = panel
        end
        return paint(panel, ...)
    end
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    product:OpenConfigMenu()
    game.StatsProConfigFrame.SwitchToTab(3)
    local main, side = assert(panels[game.StatsProFrame]), assert(panels[game.StatsProDefensiveFrame])
    local signature = { obsidian=true, arcane=true, ["golden-legacy"]=true, ember=true, aurora=true, sundial=true }
    local swatches = {}
    local function luminance(color, alpha)
        local function linear(channel)
            local x = channel * alpha + (1 - alpha)
            return x <= .04045 and x / 12.92 or ((x + .055) / 1.055)^2.4
        end
        return .2126 * linear(color.r) + .7152 * linear(color.g) + .0722 * linear(color.b)
    end
    for id in pairs(signature) do
        local card = assert(appearance.ui.buttons[id], "missing theme " .. id)
        -- Model the translucent panel over white, as in a bright snow field.
        local fill = card.statsProSamplePanel.backgroundTexture.colorTexture
        local background = luminance(fill, fill.a)
        local theme = appearance.definitions[id]
        assert(theme.textAlpha == 100)
        for key, color in pairs(theme.colors) do
            assert((luminance(color, 1) + .05) / (background + .05) >= 4.5,
                "low contrast on a bright backdrop: " .. id .. " " .. key)
        end
        local sample = card.statsProPresetPreview[1].value.textColor
        local rgb = string.format("%.2f/%.2f/%.2f", sample.r, sample.g, sample.b)
        assert(not swatches[rgb], "featured themes must differ in their first value on each client")
        swatches[rgb] = true
    end
    local function verifySurface(panel, id)
        local card = appearance.ui.buttons[id].statsProSamplePanel
        local color = card.backgroundTexture.colorTexture
        local actual = panel.backgroundTexture.colorTexture
        assert(color.r == actual.r and color.g == actual.g and color.b == actual.b and color.a == actual.a,
            "card and panel agree on color and opacity for " .. id)
        local strokes = card.statsProSkinLines or {}
        local visible = 0
        for i, line in ipairs(panel.statsProSkinLines or {}) do
            if line:IsShown() then
                visible = visible + 1
                local sample = strokes[i].colorTexture
                local layer, priority = line:GetDrawLayer()
                assert(line.points[1][2] == panel.backgroundTexture and layer == "BACKGROUND")
                assert(priority == i, "overlapping highlights must draw above their base strokes")
                local point, reference = line.points[1], strokes[i].points[1]
                assert(point[1] == reference[1] and point[4] == reference[4] and point[5] == reference[5],
                    "switching skins must restore the same inset and orientation as the card for " .. id)
                local c = line.colorTexture
                assert(c.r == sample.r and c.g == sample.g and c.b == sample.b and c.a == sample.a)
            end
        end
        assert(visible == #strokes and visible <= 6, "no stale accents for " .. id)
        if id == "studio" or id == "neon" or id == "glass" or id == "elegant"
            or id == "cyberpunk" or id == "blizzard" or signature[id] then assert(visible > 0) end
        if id == "default" or id == "classic" then assert(visible == 0) end
    end
    for _, id in ipairs({"aurora", "sundial"}) do
        -- A single short value can leave only four pixels of inset around it.
        local marks = appearance.ui.buttons[id].statsProSamplePanel.statsProSkinLines
        local offsets = {}
        for _, line in ipairs(marks) do
            local anchor, _, _, dx = line:GetPoint()
            if dx ~= 0 then
                local centered = anchor == "TOP" or anchor == "BOTTOM"
                local limit = centered and 4 or 8
                local extent = math.abs(dx) + line:GetWidth() * (centered and .5 or 1)
                assert(extent <= limit and line:GetHeight() <= 4, "decoration exceeds minimum inset")
                offsets[dx] = true
            end
        end
        local first = next(offsets)
        assert(first and next(offsets, first), "distinct marks cannot stack on top of each other")
        local opacity = appearance.definitions[id].panelBackgroundAlpha / 100
        paint(main, id, opacity)
        paint(main, id, 0)
        assert(main.backgroundTexture.colorTexture.a == 0)
        for _, line in ipairs(main.statsProSkinLines) do assert(not line:IsShown()) end
        paint(main, id, opacity)
        verifySurface(main, id)
        paint(main, "default", appearance.definitions.default.panelBackgroundAlpha / 100)
    end
    local sections = { stats=true, layout=true, appearance=true }
    -- Enter only after dwelling on the same visible card. The same selection
    -- must survive movement to another tile after an explicit click.
    do
        local ui = appearance.ui
        local function enter(id)
            fire(ui.buttons[id], "OnEnter")
            game.__flushTimers(.2)
        end
        local function idle()
            assert(not appearance.session and not ui.actions.pending)
            assert(ui.actions:IsShown() == (game.StatsProConfigFrame.activeTabIndex == 2),
                "without pending actions only My HUD shows the shared footer")
            assert(not ui.apply:IsEnabled() and not ui.cancel:IsEnabled())
            verifySurface(main, "default")
            verifySurface(side, "default")
        end
        fire(ui.disclosure, "OnClick")
        local original = game.CopyTable(game.StatsProDB)
        local height, top = ui.ownerTab.contentHeight, ui.bodyTop
        local arcane, ember = ui.buttons.arcane, ui.buttons.ember
        local intro = ui.hint:GetText()
        fire(arcane, "OnEnter")
        game.__flushTimers(.1)
        idle()
        fire(arcane, "OnLeave")
        game.__flushTimers(.2)
        idle()
        fire(arcane, "OnEnter")
        enter("ember")
        fire(arcane, "OnLeave")
        verifySurface(main, "ember")
        verifySurface(side, "ember")
        assert(not ui.actions:IsShown() and ui.buttons.default.statsProSelected)
        assert(not appearance.ApplyPreview(), "a hover cannot authorize a save")
        assert(ui.ownerTab.contentHeight == height and ui.bodyTop == top)
        fire(ember, "OnLeave")
        idle()
        enter("arcane")
        assert(api.cachedAppearanceState().fontSize == appearance.definitions.arcane.fontSize)
        fire(product.settingsUI.context.scrollFrame, "OnVerticalScroll", 20)
        idle()
        fire(arcane, "OnEnter")
        fire(product.settingsUI.context.scrollFrame, "OnVerticalScroll", 40)
        game.__flushTimers(.2)
        idle()
        fire(arcane, "OnEnter")
        product.profileRuntime.activationCount = product.profileRuntime.activationCount + 1
        game.__flushTimers(.2)
        idle()
        fire(arcane, "OnEnter")
        product.settingsUI.dropdownMenu.openDropdown = {}
        game.__flushTimers(.2)
        idle()
        assert(product.settingsUI.dropdownMenu.openDropdown, "hover must not close a menu")
        product.settingsUI.dropdownMenu.openDropdown = nil
        product.profileUI.OpenManager(true)
        enter("arcane")
        idle()
        product.profileUI.HideManager()
        enter("arcane")
        verifySurface(main, "arcane")
        product.profileUI.OpenManager(true)
        idle()
        product.profileUI.HideManager()
        enter("arcane")
        game.StatsProConfigFrame.SwitchToTab(2)
        idle()
        game.StatsProConfigFrame.SwitchToTab(3)
        api.appearancePresets.setRuntimeFailureCount(1)
        enter("arcane")
        idle()
        enter("arcane")
        verifySurface(main, "arcane")
        api.appearancePresets.setRuntimeFailureCount(1)
        fire(arcane, "OnLeave")
        idle()
        enter("arcane")
        fire(arcane, "OnClick")
        fire(arcane, "OnLeave")
        enter("ember")
        verifySurface(main, "arcane")
        verifySurface(side, "arcane")
        assert(ui.actions:IsShown() and ui.hint:GetText() ~= intro)
        assert(ui.buttons.arcane.statsProSelected and appearance.session.expected)
        fire(game.StatsProEditHUD, "OnClick")
        assert(appearance.session and appearance.session.expected and product.hudLayout.canvasActive,
            "a pinned style is part of the on-screen draft")
        fire(game.StatsProCanvasBack, "OnClick")
        game.StatsProConfigFrame.SwitchToTab(3)
        assert(appearance.session and appearance.session.expected and not product.hudLayout.canvasActive)
        fire(ember, "OnClick")
        fire(ember, "OnLeave")
        verifySurface(main, "ember")
        fire(ui.cancel, "OnClick")
        idle()
        assert(ui.hint:GetText() == intro)
        enter("arcane")
        game.__fireEvent("PLAYER_REGEN_DISABLED")
        assert(not game.StatsProEditHUD:IsEnabled())
        enter("ember")
        idle()
        game.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(game.StatsProEditHUD:IsEnabled())
        assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB),
            "previewing themes must not modify the profile or its settings")
    end
    for _, id in ipairs(appearance.order) do
        if appearance.CurrentID() ~= id then
            assert(appearance.StartPreview(id))
            verifySurface(main, id)
            verifySurface(side, id)
            assert(appearance.ApplyPreview())
        end
        verifySurface(main, id)
        verifySurface(side, id)
        local settings = api.profileState().settings
        local code = assert(transfer.Serialize("Theme", settings, sections))
        local package = assert(transfer.Parse(code))
        local imported = assert(transfer.BuildImportedSettings({}, package, sections,
            product.dbRuntime.NewGraphBudget()))
        assert(appearance.CurrentID(imported) == id,
            "a saved setup must preserve the appearance preset: " .. id)
        assert(imported.panelBackgroundAlpha == settings.panelBackgroundAlpha,
            "a saved setup must preserve the background opacity: " .. id)
        -- Recreate a decimal save of the complete palette, including computed
        -- colors on presets which predate these themes.
        for _, color in pairs(imported.colors) do
            for channel, component in pairs(color) do
                color[channel] = tonumber(tostring(component))
            end
        end
        assert(appearance.CurrentID(imported) == id, "theme lost after numeric save: " .. id)
        local original = settings.colors
        settings.colors = imported.colors
        assert(appearance.ApplyStyle())
        verifySurface(main, id)
        verifySurface(side, id)
        settings.colors = original
        -- A nearby value in the same printed decimal bucket is still a user edit.
        local armor = imported.colors.armor
        local red = armor.r
        armor.r = red - 1e-16
        assert(red ~= armor.r and tostring(red) == tostring(armor.r))
        assert(appearance.CurrentID(imported) == "custom", "small manual edit lost: " .. id)
    end
    local firstLine = main.statsProSkinLines[1]
    assert(appearance.StartPreview("glass") and appearance.ApplyPreview())
    assert(appearance.StartPreview("cyberpunk"))
    api.profileOps.setFailureStage("commit")
    assert(not appearance.ApplyPreview())
    api.profileOps.setFailureStage(nil)
    verifySurface(main, "cyberpunk")
    assert(appearance.CancelPreview())
    verifySurface(main, "glass")
    verifySurface(side, "glass")
    assert(main.statsProSkinLines[1] == firstLine and #main.statsProSkinLines == 6)
    local background = game.StatsProPanelBackgroundSlider
    if appearance.ui.expanded then appearance.ui.setGallery(false) end
    assert(background:IsVisible())
    background:SetValue(45)
    assert(appearance.CurrentID() == "glass" and appearance.session.presetID == "custom")
    assert(appearance.ApplyPreview() and appearance.CurrentID() == "custom")
    for _, panel in ipairs({ main, side }) do
        assert(not panel.statsProSkinID and panel.backgroundTexture.colorTexture.a == .45)
        for _, line in ipairs(panel.statsProSkinLines) do assert(not line:IsShown()) end
    end
    assert(appearance.StartPreview("elegant") and appearance.ApplyPreview())
    assert(appearance.StartPreview("blizzard"))
    game.__fireEvent("PLAYER_REGEN_DISABLED")
    verifySurface(main, "elegant")
    verifySurface(side, "elegant")
end

for _, locale in ipairs({ "enUS", "frFR", "deDE", "esES", "esMX", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
    for _, forever in ipairs({ false, true }) do
        local game, product = fixtures.loadStatsPro("enUS", {
            forever=forever, statsProDB={ forceLocale=locale }, uiParentWidth=500, uiParentHeight=260,
        })
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        product:OpenConfigMenu()
        game.StatsProConfigFrame.SwitchToTab(3)
        local function check(region)
            assert(region:GetText() ~= "" and region:GetStringWidth() <= region:GetWidth(),
                locale .. " theme text must fit: " .. region:GetText())
        end
        local gallery = product.appearancePresets.ui
        check(gallery.hint)
        local function click(button)
            assert(button:IsVisible() and button:IsEnabled(), button:GetName())
            button:GetScript("OnClick")(button, "LeftButton")
        end
        local function visibleCards()
            local count = 0
            for _, button in pairs(gallery.buttons) do
                if button:IsVisible() then count = count + 1 end
            end
            return count
        end
        local before = game.CopyTable(game.StatsProDB)
        local compact = gallery.ownerTab.contentHeight
        assert(visibleCards() == 4, "four recommended styles are directly accessible")
        assert(not game.StatsProStyleA:IsVisible() and not game.StatsProShareDesign:IsVisible())
        assert(game.StatsProFontDropdown:IsVisible() and game.StatsProLanguageDropdown:IsVisible())
        check(gallery.disclosure.statsProText)
        check(gallery.browse)
        assert(gallery.browse:GetText():find(tostring(#product.appearancePresets.order), 1, true))
        local browse = gallery.browse:GetText()
        assert(not game.StatsProAppearanceOpacity)
        assert(game.StatsProPanelBackgroundSlider:IsVisible() and game.StatsProTextAlphaSlider:IsVisible())
        assert(gallery.ownerTab.contentHeight == compact)
        local featured = gallery.buttons.arcane
        local function event(name)
            local handler = featured:GetScript(name)
            if handler then handler(featured) end
            for _, hook in ipairs(featured.hooks[name] or {}) do hook(featured) end
        end
        event("OnEnter")
        game.__flushTimers(.2)
        assert(product.appearancePresets.session.hover == featured, "featured styles support live try-on")
        event("OnLeave")
        assert(not product.appearancePresets.session)
        click(featured)
        assert(visibleCards() == 4 and gallery.actions:IsVisible(), "pinning must not expose the full gallery")
        assert(gallery.browse:IsVisible(), "keep the gallery available during a preview")
        click(gallery.disclosure)
        assert(visibleCards() == #product.appearancePresets.order and product.appearancePresets.session)
        click(gallery.disclosure)
        assert(visibleCards() == 4 and product.appearancePresets.session)
        assert(gallery.ownerTab.contentHeight == compact, "pinning must not push the font picker away")
        click(gallery.cancel)
        assert(visibleCards() == 4 and not gallery.actions:IsVisible())
        click(gallery.disclosure)
        assert(visibleCards() == #product.appearancePresets.order)
        check(gallery.browse)
        assert(not game.StatsProFontDropdown:IsVisible() and not game.StatsProLanguageDropdown:IsVisible(),
            "the gallery replaces manual fields and keeps its own return action")
        assert(game.StatsProStyleBack:IsVisible())
        assert(gallery.browse:GetText() ~= browse)
        assert(game.StatsProStyleA:IsVisible() and game.StatsProShareDesign:IsVisible())
        assert(gallery.ownerTab.contentHeight > compact)
        local lastY
        for i, id in ipairs(product.appearancePresets.order) do
            local button = gallery.buttons[id]
            local _, _, _, x, y = button:GetPoint()
            assert(x >= 12 and x + button:GetWidth() <= 438, "theme clipped at the right edge")
            assert(-y + button:GetHeight() <= gallery.choiceBody.contentHeight, "theme below scroll extent")
            if i % 2 == 1 then
                assert(not lastY or lastY - y >= button:GetHeight() + 6, "theme rows overlap")
                lastY = y
            else
                assert(y == lastY, "theme row alignment")
            end
            check(button.statsProText)
            assert(#button.statsProPresetPreview == 4)
            for _, row in ipairs(button.statsProPresetPreview) do
                check(row.stat)
                check(row.value)
                if forever then
                    assert(not row.rating)
                else
                    check(row.rating)
                    local colors = product.appearancePresets.definitions[id]
                    local color = colors.matchValueColorToStat and row.stat.textColor or colors.colors.rating
                    local shown = row.rating.textColor
                    assert(shown.r == color.r and shown.g == color.g and shown.b == color.b)
                end
            end
        end
        click(gallery.buttons.midnight)
        assert(gallery.actions:IsVisible() and visibleCards() == #product.appearancePresets.order)
        click(gallery.cancel)
        click(gallery.disclosure)
        assert(visibleCards() == 4 and gallery.ownerTab.contentHeight == compact and gallery.browse:GetText() == browse)
        assert(product.presetRuntime.ValuesEqual(before, game.StatsProDB), "browsing never saves choices")
        local setup = game.StatsProConfigFrame.tabContents[1].quickSetupView
        for _, button in pairs(setup.buttons) do
            check(button.statsProText)
            local summary = button.statsProPresetSummary
            if summary:GetStringWidth() > summary:GetWidth() then
                assert(summary.wordWrap and summary.maxLines == 2 and summary:GetHeight() >= 26,
                    locale .. " long setup description needs room for a second line")
            end
            if button.statsProBadge:GetText() ~= "" then check(button.statsProBadge) end
        end
    end
end

-- The overlays share the exact HUD read; a hidden or restricted sample breaks
-- the comparison. A second-row change also exercises sparse flash ownership.
for _, forever in ipairs({ false, true }) do
    local strength, stamina = 26, 40
    local function stat(_, index)
        local value = index == 3 and stamina or strength
        return value, value
    end
    local game, product, api = fixtures.loadStatsPro("enUS", {
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        unitClassToken = "DRUID", classID = 11, specIndex = 3,
        getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        issecretvalue = function(value) return value == 98765 or value == 98766 end,
    })
    local styles, panel = product.appearancePresets, nil
    local render = styles.RenderTiles
    styles.RenderTiles = function(owner, ...)
        if owner.frame == game.StatsProFrame then panel = owner end
        return render(owner, ...)
    end
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = api.profileState().settings
    local layout = product.hudLayout.Default()
    layout.rowGap = 16
    settings.hudLayout = product.hudLayout.Encode(layout)
    settings.displayMode = "flat"
    settings.showStrength, settings.showMainStat, settings.showStamina = true, true, true
    settings.showAgility, settings.showIntellect, settings.showSpirit = false, false, false
    settings.showOffensive, settings.showTertiary, settings.showDefensive = false, false, false
    settings.showDurability, settings.showItemLevel, settings.showRepairCost = false, false, false
    api.cacheSettings()
    assert(product:RunUpdateStatsSafe())
    assert(panel and not panel.flashes and not panel.readings)
    local f = panel.frame
    local left = 120
    function f:GetEffectiveScale() return 1 end
    function f:GetLeft() return left end
    function f:GetRight() return left + self:GetWidth() end
    function game.UIParent:GetEffectiveScale() return 1 end
    function game.UIParent:GetWidth() return 1024 end
    game.StatsProDB.account.showStatChanges = true
    api.cacheSettings()
    assert(product:RunUpdateStatsSafe())
    assert(panel.readings[2] and panel.readings[2].id == "showStamina")
    local width = panel.lastFrameWidth
    stamina = 42
    assert(product:RunUpdateStatsSafe())
    local badge = assert(panel.flashes[2])
    assert(badge:IsShown() and badge.text:GetText() == "+2" and not panel.flashes[1])
    assert(width == panel.lastFrameWidth, "badges cannot resize the HUD")
    assert(badge.points[1][1] == "TOPLEFT")
    assert(-badge.points[1][5] + badge:GetHeight() <= panel.lastFrameHeight + .1)
    badge:GetScript("OnUpdate")(badge, 2)
    assert(not badge:IsShown())
    left, stamina = 1024 - width, 39
    assert(product:RunUpdateStatsSafe())
    assert(badge.points[1][1] == "TOPRIGHT" and badge.text:GetText() == "-3")
    panel:Hide()
    assert(not badge:IsShown() and not panel.readings)
    for _, value in ipairs({ 40, 98765, 98766, 49 }) do
        stamina = value
        assert(product:RunUpdateStatsSafe())
        assert(not badge:IsShown(), "never compare against a protected sample")
    end
    assert(styles.StartPreview("tiles") and styles.ApplyPreview())
    assert(panel.statTiles[2].base:IsShown())
    local tile = panel.statTiles[2].base
    assert(tile.y + tile.h <= panel.lastFrameHeight, "final tile stays within the HUD")
    local oldY = tile.y
    assert(panel:ApplyStyle(panel.appliedFont, 22, true))
    panel:Reflow()
    assert(tile.y > oldY and tile.y + tile.h <= panel.lastFrameHeight, "font changes immediately repaint each row")
    assert(styles.StartPreview("runic"))
    assert(not tile:IsShown())
    assert(styles.CancelPreview() and tile:IsShown())
    game.StatsProDB.account.showStatChanges = false
    api.cacheSettings()
    assert(product:RunUpdateStatsSafe() and not panel.readings)
end

-- A protected percentage is still rendered by the HUD. Neither the tactical
-- meter nor the signed change may reveal it or bridge a restricted interval.
do
    local percent = 16
    local game, product, api = fixtures.loadStatsPro("enUS", {
        getHaste = function() return percent end,
        issecretvalue = function(value) return value == 31.7 or value == 65.8 end,
    })
    local styles, panel = product.appearancePresets, nil
    local render = styles.RenderTiles
    styles.RenderTiles = function(owner, ...)
        if owner.frame == game.StatsProFrame then panel = owner end
        return render(owner, ...)
    end
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = api.profileState().settings
    settings.showOffensive, settings.showHaste, settings.showPercentage = true, true, true
    settings.showCrit, settings.showMastery, settings.showVersatility = false, false, false
    settings.showMainStat, settings.showStamina = false, false
    settings.showTertiary, settings.showDefensive = false, false
    settings.showDurability, settings.showItemLevel, settings.showRepairCost = false, false, false
    settings.displayMode = "flat"
    game.StatsProDB.account.showStatChanges = true
    api.cacheSettings()
    assert(styles.StartPreview("tactical") and styles.ApplyPreview())
    assert(product:RunUpdateStatsSafe())
    assert(panel and panel.statTiles and panel.readings)
    local tile = panel.statTiles[1]
    assert(tile.percent == 16 and tile.mark:IsShown())
    assert(math.abs(tile.mark.w / tile.base.w - .16) < .001)
    for _, value in ipairs({ 31.7, 65.8 }) do
        percent = value
        assert(product:RunUpdateStatsSafe())
        assert(not tile.mark:IsShown() and not tile.percent and not panel.readings[1])
    end
    percent = 40
    assert(product:RunUpdateStatsSafe() and tile.mark:IsShown())
    assert(not panel.flashes or not panel.flashes[1] or not panel.flashes[1]:IsShown())
    settings.displayMode = "grid"
    api.cacheSettings()
    assert(product:RunUpdateStatsSafe())
    percent = 43.1
    assert(product:RunUpdateStatsSafe())
    local badge = panel.flashes[1]
    assert(badge:IsShown() and not badge.text:IsShown(), "in-grid feedback stays inside the cell")
    percent = 102
    assert(product:RunUpdateStatsSafe() and not tile.mark:IsShown(), "no misleading magnitude above 100%")
end

-- Bookmarks survive reloads but never replace the active profile on preview.
for _, forever in ipairs({ false, true }) do
    local function open(saved, class, inCombat)
        local game, product, api = fixtures.loadStatsPro("enUS", {
            forever = forever, statsProDB = saved, unitClassToken = class, inCombatLockdown = inCombat,
        })
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        product:OpenConfigMenu()
        game.StatsProConfigFrame.SwitchToTab(3)
        local header = game.StatsProAppearancePresetsDisclosure
        header:GetScript("OnClick")(header)
        return game, product, api
    end
    local function click(button)
        assert(button:IsVisible(), button:GetName())
        button:GetScript("OnClick")(button, "LeftButton")
    end
    local game, product, api = open()
    local styles = product.appearancePresets
    local settings = api.profileState().settings
    settings.fontSize, settings.appearancePresetID = 19, "custom"
    click(game.StatsProStyleSaveA)
    local first = assert(game.StatsProDB.account.savedStyleA)
    assert(styles.StartPreview("tactical"))
    click(game.StatsProStyleSaveB)
    assert(game.StatsProDB.account.savedStyleB and styles.CancelPreview())
    assert(api.profileState().settings.fontSize == 19)
    game, product, api = open(game.StatsProDB)
    styles = product.appearancePresets
    click(game.StatsProStyleB)
    assert(styles.session.slot == "B" and styles.session.presetID == "tactical")
    click(game.StatsProStyleSaveA)
    assert(game.StatsProDB.account.savedStyleA == first, "replacement requires confirmation")
    assert(styles.ApplyPreview() and styles.CurrentID() == "tactical")
    local layoutBefore = api.profileState().settings.hudLayout
    click(game.StatsProStyleA)
    assert(styles.session.slot == "A" and styles.session.candidate.fontSize == 19)
    assert(styles.ApplyPreview() and styles.CurrentID() == "custom")
    assert(api.profileState().settings.fontSize == 19 and api.profileState().settings.hudLayout == layoutBefore)
    click(game.StatsProStyleB)
    click(game.StatsProStyleSaveA)
    click(game.StatsProStyleSaveA)
    assert(game.StatsProDB.account.savedStyleA ~= first)
    assert(styles.CancelPreview())

    local combat = false
    game, product = open(nil, "DRUID", function() return combat end)
    styles = product.appearancePresets
    game.__fireEvent("PLAYER_REGEN_ENABLED")
    local account = game.StatsProDB.account
    combat = true
    click(game.StatsProStyleSaveA)
    combat = nil
    click(game.StatsProStyleB)
    assert(not account.savedStyleA and not account.savedStyleB, "late combat checks must block both writes")
    combat = false
    account.savedStyleA = {}
    assert(styles.StartPreview("crest"))
    click(game.StatsProStyleSaveA)
    assert(type(account.savedStyleA) == "table")
    click(game.StatsProStyleSaveA)
    click(game.StatsProStyleSaveB)
    assert(styles.CancelPreview())
    click(game.StatsProStyleA)
    assert(styles.session.slot == "A")
    click(game.StatsProStyleB)
    assert(styles.session.slot == "B" and styles.CancelPreview())
    game, product = open(game.StatsProDB, "")
    styles = product.appearancePresets
    game.UnitClass = function() return "Mage", "MAGE", 8 end
    styles.RefreshUI()
    click(game.StatsProStyleA)
    assert(styles.session.presetID == "crest" and styles.session.candidate.colors.rating.r == .34,
        "an account style follows even a late class read on the next character")
    assert(styles.ApplyPreview() and styles.ActiveFinish() == "crest")
end

-- Each explicit selection belongs to the same history, including a return to
-- the committed look. Undo must retrieve the previous live style exactly once.
for _, forever in ipairs({ false, true }) do
    local game, product, api = fixtures.loadStatsPro("enUS", { forever = forever })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    product:OpenConfigMenu()
    local host, styles = game.StatsProConfigFrame, product.appearancePresets
    local ui = styles.ui
    local original = game.CopyTable(game.StatsProDB)
    local function step(button, expected)
        assert(button:IsVisible() and button:IsEnabled(), button:GetName())
        button:GetScript("OnClick")(button, "LeftButton")
        local current = styles.session and styles.session.presetID or styles.CurrentID()
        assert(current == expected and ui.buttons[expected].statsProSelected,
            button:GetName() .. " expected " .. expected .. ", got " .. current)
    end
    host.SwitchToTab(3)
    step(ui.buttons.arcane, "arcane")
    step(ui.buttons.obsidian, "obsidian")
    step(ui.buttons.default, "default")
    host.SwitchToTab(2)
    step(game.StatsProLayoutEditorundo, "obsidian")
    step(game.StatsProLayoutEditorundo, "arcane")
    step(game.StatsProLayoutEditorundo, "default")
    assert(not game.StatsProLayoutEditorundo:IsVisible())
    host.SwitchToTab(1)
    step(game.StatsProLayoutEditorredo, "arcane")
    step(game.StatsProLayoutEditorredo, "obsidian")
    step(game.StatsProLayoutEditorredo, "default")
    assert(not game.StatsProLayoutEditorredo:IsVisible() and not ui.apply:IsEnabled())
    assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB), "history does not commit styles")
    -- Fail with a preview on both sides of the cursor. Rollback changes the
    -- database generation, while each snapshot must still refer to this profile.
    host.SwitchToTab(3)
    step(ui.buttons.arcane, "arcane")
    step(ui.buttons.obsidian, "obsidian")
    assert(styles.StartPreview("tactical"))
    step(game.StatsProLayoutEditorundo, "obsidian")
    api.profileOps.setFailureStage("commit")
    step(ui.apply, "obsidian")
    api.profileOps.setFailureStage(nil)
    assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB))
    step(game.StatsProLayoutEditorredo, "tactical")
    assert(product.presetRuntime.SessionIsCurrent(styles, styles.session), "redo remains valid after rollback")
    step(game.StatsProLayoutEditorundo, "obsidian")
    step(game.StatsProLayoutEditorundo, "arcane")
    step(ui.apply, "arcane")
    assert(not styles.session and styles.CurrentID() == "arcane", "apply an earlier style after rollback")
end
-- Shared drafts across combat, recovery and local appearance controls.
for _, forever in ipairs({ false, true }) do
    local function open(options)
        local game, product, api = fixtures.loadStatsPro("enUS", options or { forever = forever })
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        product:OpenConfigMenu()
        game.StatsProConfigFrame.SwitchToTab(3)
        return game, product, api, product.appearancePresets.ui
    end
    local function click(button)
        assert(button:IsVisible() and button:IsEnabled(), button:GetName())
        button:GetScript("OnClick")(button, "LeftButton")
    end
    local function openProfile()
        return open({ forever = forever, unitGUID = function() return "Player-1-Draft" end, specID = 73, specIndex = 1 })
    end
    for _, key in ipairs({ "ruRU", "koKR", "zhCN", "zhTW" }) do
        local game, product, api, ui = open()
        local ctrl = game.StatsProFontDropdownButton
        local default = api.panelFontState().mainAppliedFont
        local glyphs = api.registrySnapshot().localeGlyphReq[key]
        click(game.StatsProLanguageDropdownButton)
        for _, row in ipairs(product.settingsUI.dropdownMenu.buttons) do
            if row.info and row.info.value == key then fire(row, "OnEnter"); click(row); break end
        end
        click(ctrl)
        click(product.settingsUI.fontPicker.buttons[1])
        click(ui.apply)
        assert(api.getDB("forceLocale") == key and api.profileState().settings.font ~= default)
        fire(ctrl, "OnMouseDown", "RightButton")
        fire(ctrl, "OnMouseUp", "RightButton")
        click(ui.apply)
        game.StatsProConfigFrame:Hide()
        assert(product:RunUpdateStatsSafe())
        assert(api.profileState().settings.font == default and api.fontSupports(api.panelFontState().mainAppliedFont, glyphs, key),
            key .. " uses a readable face after resetting the saved font")
    end
    do
        -- Profiles is movable. A player can edit the underlying tab before
        -- choosing an operation in an already-open manager.
        local game, product, _, ui = openProfile()
        local original = game.CopyTable(game.StatsProDB)
        click(game.StatsProManageProfilesButton)
        assert(game.StatsProProfileManager:IsVisible() and not game.StatsProProfileOperationBlocker:IsVisible())
        click(ui.buttons.arcane)
        local pending = assert(product.appearancePresets.session)
        local account = game.StatsProProfileAccountWideButton
        if account:IsVisible() and account:IsEnabled() then click(account) end
        assert(not product.profileUI.pendingAction and not game.StatsProProfileOperationDialog:IsVisible(),
            "a manager opened before editing cannot replace a pending theme")
        assert(product.appearancePresets.session == pending and ui.apply:IsEnabled()
            and product.presetRuntime.ValuesEqual(original, game.StatsProDB), "the theme draft remains intact")
        product.profileUI.HideManager()
        click(ui.cancel)
        click(game.StatsProManageProfilesButton)
        click(account)
        assert(product.profileUI.pendingAction.kind == "enable-account-wide",
            "the same account-wide action works after Discard")
        click(game.StatsProProfileOperationCancelButton)
    end
    do
        local game, product, api, ui = openProfile()
        local draft = product.settingsUI.context.layoutDraft
        local original = game.CopyTable(game.StatsProDB)
        game.SlashCmdList.STATSPRO("reset")
        assert(product.resetRuntime.pending and game.__lastStaticPopup.key == "STATSPRO_RESET_ACTIVE_PROFILE")
        local stamina = not draft:Get("showStamina")
        assert(draft:Set("showStamina", stamina))
        game.__acceptStaticPopup()
        assert(not product.resetRuntime.pending and draft:IsDirty() and draft:Get("showStamina") == stamina
            and product.presetRuntime.ValuesEqual(original, game.StatsProDB),
            "an older reset prompt cannot replace edits made after it opened")
        click(ui.apply)
        assert(api.profileState().settings.showStamina == stamina and not draft:HasPending())
    end
    -- Replacing settings must not dismiss an unrelated, unsaved appearance.
    -- An import without a source cannot even start a confirmation dialog.
    for _, kind in ipairs({ "theme", "rows", "both" }) do
        local game, product, api, ui = openProfile()
        local draft = product.settingsUI.context.layoutDraft
        local original = game.CopyTable(game.StatsProDB)
        local theme, rows = kind ~= "rows", kind ~= "theme"
        if theme then click(ui.buttons.arcane) end
        if rows then assert(draft:Set("showStamina", not draft:Get("showStamina"))) end
        local pending = product.appearancePresets.session
        local stamina = draft:Get("showStamina")
        local function blocked(command)
            game.SlashCmdList.STATSPRO(command)
            assert(not (product.legacyImport.pending or product.resetRuntime.pending or product.wipeRuntime.pending),
                command .. " must wait for Apply or Discard when editing " .. kind)
            assert(product.appearancePresets.session == pending and draft:HasPending()
                and draft:Get("showStamina") == stamina and ui.apply:IsEnabled(),
                command .. " must preserve the complete " .. kind .. " draft")
            assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB),
                command .. " cannot write saved data over the pending draft")
        end
        blocked("import")
        game.SwiftStatsDB = { fontSize = 17 }
        blocked("import")
        blocked("reset")
        blocked("wipe")
        click(ui.apply)
        assert(not draft:HasPending() and (not rows or api.profileState().settings.showStamina == stamina)
            and (not theme or product.appearancePresets.CurrentID() == "arcane"),
            "The original draft is still applicable after a blocked command")
    end
    do
        local game, product, api, ui = open()
        local styles = product.appearancePresets
        local draft = product.settingsUI.context.layoutDraft
        local original = game.CopyTable(game.StatsProDB)
        click(ui.buttons.arcane)
        click(game.StatsProEditHUD)
        assert(product.hudLayout.canvasActive and not game.StatsProCanvasDone:IsVisible())
        assert(draft:Set("displayMode", "split"))
        game.__fireEvent("PLAYER_REGEN_DISABLED")
        game.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(styles.session and styles.session.presetID == "arcane")
        click(game.StatsProLayoutEditorundo)
        assert(styles.session and draft:Get("displayMode") ~= "split" and not game.StatsProCanvasDone:IsVisible())
        click(game.StatsProLayoutEditorredo)
        assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB))
        click(ui.apply)
        assert(styles.CurrentID() == "arcane" and api.profileState().settings.displayMode == "split")
        click(game.StatsProCanvasDone)
        assert(not product.hudLayout.canvasActive)
    end
    do
        local game, product, api, ui = open()
        local styles, host = product.appearancePresets, game.StatsProConfigFrame
        local original = game.CopyTable(game.StatsProDB)
        local baseline = api.panelFontState().mainLabelSize
        click(ui.buttons.arcane)
        host.SwitchToTab(2)
        click(game.StatsProLayoutMode3)
        game.__fireEvent("PLAYER_REGEN_DISABLED")
        assert(not styles.session and api.panelFontState().mainLabelSize == baseline,
            "combat pauses the preview and restores the committed HUD")
        game.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(styles.session and styles.session.presetID == "arcane" and ui.buttons.arcane.statsProSelected)
        assert(api.panelFontState().mainLabelSize == styles.definitions.arcane.fontSize)
        assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB), "combat cannot commit a draft")
        click(ui.apply)
        assert(not styles.session and styles.CurrentID() == "arcane" and api.profileState().settings.displayMode == "split",
            "the resumed theme and layout can be committed together")
    end
    do
        local game, product, api, ui = open()
        local styles = product.appearancePresets
        local original = game.CopyTable(game.StatsProDB)
        click(ui.buttons.arcane)
        -- Fail once after the new look has already touched the HUD. A failure
        -- on the preceding restore instead would test a different branch.
        local runtime, failed = styles.ApplyRuntime, false
        styles.ApplyRuntime = function(session)
            local ok = runtime(session)
            if not failed and session and session.presetID == "obsidian" then
                failed = true
                return false
            end
            return ok
        end
        click(ui.buttons.obsidian)
        styles.ApplyRuntime = runtime
        assert(failed and styles.session and styles.session.presetID == "arcane" and ui.buttons.arcane.statsProSelected,
            "a failed replacement keeps the prior preview")
        assert(api.panelFontState().mainLabelSize == styles.definitions.arcane.fontSize)
        assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB))
        click(ui.apply)
        assert(styles.CurrentID() == "arcane", "the prior draft remains valid for Apply")
    end
    do
        local game, product, api, ui = open()
        local host, route = game.StatsProConfigFrame, product.settingsUI.context.layoutDraft
        click(ui.disclosure)
        click(ui.buttons.monochrome)
        assert(not route:Get("matchValueColorToStat") and not route:Get("useAutoColorDurability"))
        click(ui.disclosure)
        game.StatsProMatchColorCheck:SetChecked(true)
        click(game.StatsProMatchColorCheck)
        host.SwitchToTab(1)
        game.StatsProAutoColorCheck:SetChecked(true)
        click(game.StatsProAutoColorCheck)
        host.SwitchToTab(3)
        assert(game.StatsProFontSlider:IsVisible())
        game.StatsProFontSlider:SetValue(24)
        assert(route:Get("matchValueColorToStat") and route:Get("useAutoColorDurability"),
            "editing text size keeps the color choices made after selecting a theme")
        click(ui.apply)
        local saved = api.profileState().settings
        assert(saved.fontSize == 24 and saved.matchValueColorToStat and saved.useAutoColorDurability,
            "the edited theme preserves both color choices on Apply")
    end
    do
        local game, product, api, ui = open()
        local ctx, styles = product.settingsUI.context, product.appearancePresets
        ctx.setGallery(true)
        click(ui.buttons.runic)
        click(ui.apply)
        ctx.setGallery(false)
        local check, alpha = game.StatsProMatchColorCheck, game.StatsProTextAlphaSlider
        local function setMatch(enabled)
            check:SetChecked(enabled)
            click(check)
        end
        local original = game.CopyTable(game.StatsProDB)
        setMatch(true)
        alpha:SetValue(55)
        alpha:SetValue(100)
        assert(ctx.layoutDraft:ChangeCount() == 1, "only the color choice remains")
        setMatch(false)
        assert(not ctx.layoutDraft:HasPending() and not ui.apply:IsEnabled(), "restoring values keeps the theme")
        click(game.StatsProLayoutEditorundo)
        assert(check:GetChecked() and ctx.layoutDraft:ChangeCount() == 1)
        click(game.StatsProLayoutEditorredo)
        assert(not ctx.layoutDraft:HasPending() and styles.CurrentID() == "runic")
        assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB))
        assert(api.profileState().settings.appearancePresetID == "runic")
    end
    do
        local game, product, api, ui = open()
        local ctx, styles = product.settingsUI.context, product.appearancePresets
        local draft = ctx.layoutDraft
        ctx.setGallery(true)
        click(ui.buttons.runic)
        local before = styles.session
        ctx.setGallery(false)
        local size = game.StatsProFontSlider
        fire(size, "OnMouseDown", "LeftButton")
        size:SetValue(24)
        size:SetValue(before.candidate.fontSize)
        fire(size, "OnMouseUp", "LeftButton")
        assert(styles.session.presetID == "runic", "returning the slider to its starting point keeps the selected frame")
        click(game.StatsProLayoutEditorundo)
        assert(not draft:HasPending(), "a round-trip slider drag has no Undo step")
        click(game.StatsProLayoutEditorredo)
        click(ui.apply)
        local saved = game.CopyTable(game.StatsProDB)
        local rgb = draft:Color("stamina")
        ctx.setGallery(true)
        click(ui.buttons.arcane)
        assert(draft:SetSwatch("stamina", rgb))
        click(ui.buttons.runic)
        assert(not draft:HasPending() and draft:ChangeCount() == 0 and not ui.apply:IsEnabled(),
            "a manual color that matches the restored palette cannot turn it into Custom")
        click(game.StatsProLayoutEditorundo)
        assert(styles.session.presetID == "arcane" and product.presetRuntime.ValuesEqual(draft:Color("stamina"), rgb))
        click(game.StatsProLayoutEditorredo)
        assert(not draft:HasPending() and api.profileState().settings.appearancePresetID == "runic")
        assert(product.presetRuntime.ValuesEqual(saved, game.StatsProDB))
    end
    for _, action in ipairs({ "hide", "show" }) do
        local game, product, api, ui = open()
        local route = product.settingsUI.context.layoutDraft
        click(ui.buttons.arcane)
        game.StatsProConfigFrame.SwitchToTab(2)
        click(game.StatsProLayoutMode3)
        game.__fireEvent("PLAYER_REGEN_DISABLED")
        game.SlashCmdList.STATSPRO(action)
        assert(not product.appearancePresets.session and route.pausedStyle, "visibility keeps the combat pause")
        game.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(route:Get("isVisible") == (action == "show"))
        click(ui.apply)
        local settings = api.profileState().settings
        assert(product.appearancePresets.CurrentID() == "arcane" and settings.displayMode == "split")
        assert(api.getDB("isVisible") == (action == "show"), "resuming cannot undo a visibility command")
    end
    for _, action in ipairs({ "hide", "show" }) do
        local game, product, api, ui = open()
        local route, visible = product.settingsUI.context.layoutDraft, action == "show"
        game.SlashCmdList.STATSPRO(action)
        click(ui.buttons.arcane)
        game.StatsProConfigFrame.SwitchToTab(2)
        click(game.StatsProLayoutMode3)
        local check = game.StatsProVisibleCheck
        check:SetChecked(not visible)
        click(check)
        assert(route:Get("isVisible") ~= visible)
        game.__fireEvent("PLAYER_REGEN_DISABLED")
        game.SlashCmdList.STATSPRO(action)
        game.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(route:Get("isVisible") == visible and check:GetChecked() == visible,
            "an explicit command supersedes the pending checkbox, even when the saved value is unchanged")
        click(ui.apply)
        assert(api.getDB("isVisible") == visible and product.appearancePresets.CurrentID() == "arcane")
    end
    for _, reason in ipairs({ "position", "close", "validate", "commit", "apply" }) do
        local game, product, api, ui = openProfile()
        click(ui.buttons.arcane)
        local draft = product.settingsUI.context.layoutDraft
        assert(draft:Set("matchValueColorToStat", true))
        assert(draft:EditText("forceLocale", "deDE"))
        game.StatsProConfigFrame.SwitchToTab(2)
        click(game.StatsProLayoutMode3)
        local before = game.CopyTable(game.StatsProDB)
        local frame, runtime = game.StatsProFrame, product.profileRuntime
        local getPoint, close = frame.GetPoint, runtime.CloseOwnedSettingsModals
        if reason == "position" then frame.GetPoint = function() error("unavailable") end
        elseif reason == "close" then runtime.CloseOwnedSettingsModals = function() return false end
        else api.profileOps.setFailureStage(reason) end
        click(ui.apply)
        frame.GetPoint, runtime.CloseOwnedSettingsModals = getPoint, close
        api.profileOps.setFailureStage(nil)
        assert(product.presetRuntime.ValuesEqual(before, game.StatsProDB) and product.appearancePresets.session,
            "preparation failure keeps the pinned style and layout: " .. reason)
        assert(draft:Get("matchValueColorToStat") and api.getDB("forceLocale") == "deDE",
            "restoring the font cannot lose a manual color override after " .. reason)
        click(ui.apply)
        local settings = api.profileState().settings
        assert(settings.matchValueColorToStat and settings.displayMode == "split"
            and settings.colors.crit.r == product.appearancePresets.definitions.arcane.colors.crit.r)
    end
    do
        local game, product, _, ui = open()
        local ctx, styles = product.settingsUI.context, product.appearancePresets
        ctx.setGallery(true)
        click(ui.buttons.runic)
        click(ui.apply)
        ctx.setGallery(false)
        local slider = game.StatsProFontSlider
        local original = slider:GetValue()
        slider:SetValue(24)
        click(ui.apply)
        slider:SetValue(original)
        click(ui.apply)
        assert(styles.CurrentID() == "custom")
        ctx.setGallery(true)
        click(ui.buttons.runic)
        ctx.setGallery(false)
        fire(slider, "OnMouseDown", "LeftButton")
        slider:SetValue(24)
        slider:SetValue(original)
        fire(slider, "OnMouseUp", "LeftButton")
        assert(styles.session and styles.session.presetID == "runic",
            "an explicit style choice survives a drag even if the saved values already match")
        click(ui.apply)
        assert(styles.CurrentID() == "runic")
    end
    for _, scenario in ipairs({ "resume", "combat", "abandon", "stale", "discard", "no-spec", "new-character", "no-api" }) do
        local noSpec = scenario == "no-spec" or scenario == "new-character" or scenario == "no-api"
        local guid = "Player-Draft"
        local game, product, api, ui = open({ forever = forever, unitGUID = function() return guid end,
            getSpecialization = function() if not noSpec then return 1 end end, specID = 73 })
        if noSpec then game.__flushTimers(.4) end
        local route, runtime = product.settingsUI.context.layoutDraft, product.profileRuntime
        click(ui.buttons.arcane)
        assert(product.appearancePresets.EditValue("fontSize", 24))
        if scenario == "combat" then assert(route:EditText("forceLocale", "deDE")) end
        game.StatsProConfigFrame.SwitchToTab(2)
        click(game.StatsProLayoutMode3)
        assert(route:Set("scale", 1.5))
        assert(route:SetSwatch("stamina", { r = .1234, g = .2, b = .3 }))
        local saved = game.CopyTable(game.StatsProDB)
        local apply, calls = runtime.applyActiveSettings, 0
        runtime.applyActiveSettings = function()
            calls = calls + 1
            if calls <= 2 then error("failed activation and rollback") end
            return apply()
        end
        click(ui.apply)
        assert(calls == 2 and runtime.forceReapply and product.presetRuntime.ValuesEqual(saved, game.StatsProDB))
        if scenario == "resume" then
            local undo = game.StatsProLayoutEditorundo
            assert((not undo:IsVisible() or not undo:IsEnabled()) and not ui.apply:IsEnabled(),
                "history and Apply wait for the pending rollback")
            undo:GetScript("OnClick")(undo, "LeftButton")
            assert(route:Get("displayMode") == "split", "a late Undo cannot interrupt recovery")
        end
        if scenario == "discard" then click(ui.cancel) end
        if scenario == "new-character" then guid = "Player-Other" end
        if scenario == "no-api" and not forever then game.UnitGUID = nil end
        if scenario == "abandon" then game.StatsProConfigFrame:Hide() end
        if scenario == "stale" then api.profileState().settings.textAlpha = 47 end
        if scenario == "combat" then
            game.__fireEvent("PLAYER_REGEN_DISABLED")
            game.__flushTimers(.3)
            assert(calls == 2 and not product.appearancePresets.session and api.getDB("forceLocale") == "auto",
                "recovery waits for the combat-end event even if the lockdown API lags")
            game.__fireEvent("PLAYER_REGEN_ENABLED")
        end
        game.__flushTimers(.3)
        runtime.applyActiveSettings = apply
        assert((calls == 3 or (noSpec and calls == 4)) and not runtime.forceReapply)
        if scenario == "new-character" or (scenario == "no-api" and not forever) then
            assert(product:RunUpdateStatsSafe())
            if scenario == "new-character" then assert(runtime.currentGUID == guid) end
            assert(not product.appearancePresets.session and not route:HasPending() and not ui.apply:IsEnabled(),
                "characters without a specialization cannot inherit each other's pending edits")
        elseif scenario == "abandon" or scenario == "discard" then
            assert(not product.appearancePresets.session and not route:HasPending(), "never revive a closed draft")
        elseif scenario == "stale" then
            assert(not product.appearancePresets.session and route.styleConflict)
            click(ui.apply)
            assert(api.profileState().settings.textAlpha == 47 and api.profileState().settings.displayMode ~= "split",
                "a conflicting edit cannot be partially committed")
        else
            assert(product.appearancePresets.session and not route.styleConflict, "recover the complete draft")
            click(ui.apply)
            local settings = api.profileState().settings
            if scenario == "combat" then assert(game.StatsProDB.account.forceLocale == "deDE") end
            assert(settings.fontSize == 24 and settings.displayMode == "split" and settings.scale == 1.5)
            assert(settings.colors.stamina.r == .1234 and settings.colors.crit.r ==
                product.appearancePresets.definitions.arcane.colors.crit.r, "keep palette and manual color together")
        end
    end
    do
        local game, product, api, ui = open()
        local picker = product.settingsUI.fontPicker
        local original, oldFace = game.CopyTable(game.StatsProDB), api.panelFontState().mainLabelFont
        local function pick(path)
            picker.Show(product, game.StatsProFontDropdown)
            for _, row in ipairs(picker.buttons) do
                if row:IsVisible() and row.fontPath == path then
                    click(row)
                    assert(api.panelFontState().mainLabelFont == path, "the selected face is visible before saving")
                    return
                end
            end
            error("missing font row " .. path)
        end
        local path, other = "Fonts\\ARIALN.TTF", "Fonts\\MORPHEUS.TTF"
        assert(oldFace ~= path)
        pick(path)
        assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB), "a font choice waits for Apply")
        click(ui.cancel)
        assert(api.panelFontState().mainLabelFont == oldFace and product.presetRuntime.ValuesEqual(original, game.StatsProDB),
            "Discard restores both the displayed and saved font")

        pick(path)
        local menu = game.StatsProLanguageDropdown
        menu.dropdownInit()
        for _, row in ipairs(menu.dropdownEntries) do
            if row.value == "deDE" then row.func(); break end
        end
        local function checkTransition(event, textOnly)
            local update, calls = product.RunUpdateStatsSafe, 0
            product.RunUpdateStatsSafe = function(...)
                calls = calls + 1
                return update(...)
            end
            game.__fireEvent(event)
            if textOnly then
                assert(calls == 0, "a text-only combat transition must wait for the HUD ticker")
                for _, frame in ipairs(game.__frames) do
                    if frame.scripts and frame.scripts.OnUpdate then
                        frame.scripts.OnUpdate(frame, 0)
                        break
                    end
                end
                assert(calls == 1, "the next HUD tick must refresh the translated rows")
            end
            product.RunUpdateStatsSafe = update
            assert(calls <= 1, "restoring text and theme must share one HUD update on " .. event)
        end
        local function combatCycle(textOnly)
            checkTransition("PLAYER_REGEN_DISABLED", textOnly)
            assert(product:RunUpdateStatsSafe())
            assert(api.panelFontState().mainLabelFont == oldFace and api.getDB("forceLocale") == "auto",
                "the live HUD uses the saved language and font in combat")
            assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB))
            checkTransition("PLAYER_REGEN_ENABLED", textOnly)
            assert(api.panelFontState().mainLabelFont == path and api.getDB("forceLocale") == "deDE",
                "leaving combat restores both text choices")
        end
        combatCycle(true)
        click(ui.buttons.arcane)
        combatCycle(false)
        pick(other)
        click(game.StatsProLayoutEditorundo)
        assert(api.panelFontState().mainLabelFont == path and api.getDB("forceLocale") == "deDE"
            and ui.buttons.arcane.statsProSelected, "Undo preserves the earlier font, language and theme")
        assert(product.presetRuntime.ValuesEqual(original, game.StatsProDB), "all three choices remain unsaved")
        click(ui.apply)
        assert(product.appearancePresets.CurrentID() == "arcane" and api.profileState().settings.font == path
            and game.StatsProDB.account.forceLocale == "deDE", "Apply commits the font, language and theme together")
        pick(other)
        click(game.StatsProLayoutEditorundo)
        assert(api.panelFontState().mainLabelFont == path and not ui.apply:IsEnabled(),
            "Undo after Apply returns to the newly committed font")
    end
end
-- A metadata refresh while editing, even in combat, must not split one
-- accepted theme + layout into a saved layout and a discarded look.
for _, forever in ipairs({ false, true }) do
    local function restore(path, failures)
        local now = 1000
        local game, product, api = fixtures.loadStatsPro("enUS", {
            forever = forever, unitClassToken = "HUNTER", specID = 73,
            getServerTime = function() return now end, getSpecialization = function() return 1 end,
            unitGUID = function() return "Player-1-QA" end,
        })
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        product:OpenConfigMenu()
        local ctx, styles = product.settingsUI.context, product.appearancePresets
        local function press(btn) btn:GetScript("OnClick")(btn, "LeftButton") end
        local original = api.panelFontState().mainLabelSize
        local clear = path == "clear" or path == "interrupted"
        if not clear then
            ctx.switchToTab(1)
            local view = ctx.statsTab.quickSetupView
            if not view.expanded then press(view.disclosure) end
            press(view.collections.obsidian)
        end
        ctx.switchToTab(3)
        if path ~= "apply" then assert(styles.StartPreview("runic")) end
        game.SlashCmdList.STATSPRO("edit")
        if path == "redo" then press(game.StatsProLayoutEditorundo) end
        if path == "combat" then game.__fireEvent("PLAYER_REGEN_DISABLED") end
        now = 1001
        game.__fireEvent("UNIT_NAME_UPDATE", "player")
        game.__flushTimers(0)
        assert(api.profileState().characters["Player-1-QA"].lastSeen == now)
        styles.testRuntimeFailureCount = failures
        if path == "combat" then
            game.__fireEvent("PLAYER_REGEN_ENABLED")
            game.__flushTimers(0)
        elseif path == "redo" then press(game.StatsProLayoutEditorredo)
        elseif path ~= "apply" then press(game.StatsProLayoutEditorundo) end
        assert(styles.CurrentID() == "default" and api.profileState().settings.displayMode ~= "split")
        if clear then
            if path == "interrupted" then game.__fireEvent("PLAYER_REGEN_DISABLED") end
            game.__flushTimers()
            if path == "interrupted" then game.__fireEvent("PLAYER_REGEN_ENABLED") end
            assert(product:RunUpdateStatsSafe())
            assert(not styles.session and not ctx.layoutDraft:HasPending())
            assert(api.panelFontState().mainLabelSize == original, "undo to a nil theme repaints the baseline")
            return
        end
        local chosen = (path == "redo" or path == "combat") and "runic" or "obsidian"
        assert(styles.session and styles.session.presetID == chosen, path .. " preserves selected appearance")
        if failures < 2 then
            assert(api.panelFontState().mainLabelSize == styles.definitions[chosen].fontSize)
        else
            assert(#game.__prints > 0, "a persistent preview failure is reported")
        end
        press(game.StatsProLayoutEditorapply)
        assert(not styles.session and styles.CurrentID() == chosen
            and api.profileState().settings.displayMode == "split", "one Apply commits both parts after " .. path)
    end
    restore("apply", 0)
    restore("combat", 0)
    restore("combat", 1)
    restore("undo", 1)
    restore("redo", 1)
    restore("undo", 2)
    restore("clear", 1)
    restore("clear", 2)
    restore("interrupted", 2)
end
-- Exercise the shared Apply button after a combat interruption. A rejected
-- theme must never leave the remaining rows available for a partial save.
for _, forever in ipairs({ false, true }) do
    for _, conflict in ipairs({ "palette", "profile", "sharing" }) do
        local combat, now = false, 1000
        local game, product, api = fixtures.loadStatsPro("enUS", {
            forever = forever, specID = 73, getSpecialization = function() return 1 end,
            unitGUID = function() return "Player-1-Conflict" end, getServerTime = function() return now end,
            inCombatLockdown = function() return combat end,
        })
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        product:OpenConfigMenu()
        local ctx, styles = product.settingsUI.context, product.appearancePresets
        local function press(btn) btn:GetScript("OnClick")(btn, "LeftButton") end
        ctx.switchToTab(1)
        local view = ctx.statsTab.quickSetupView
        if not view.expanded then press(view.disclosure) end
        press(view.collections.obsidian)
        ctx.switchToTab(3)
        game.SlashCmdList.STATSPRO("edit")
        local apply, pinned = game.StatsProLayoutEditorapply, assert(styles.session)
        assert(apply:IsVisible() and apply:IsEnabled() and pinned.presetID == "obsidian")
        assert(ctx.layoutDraft:Get("displayMode") == "split")
        local root, id = api.profileState().root, product.dbRuntime.activeProfileID
        local settings = root.profiles[id].settings
        assert(settings.displayMode ~= "split")
        combat = true
        game.__fireEvent("PLAYER_REGEN_DISABLED")
        if conflict == "palette" then
            settings.colors.stamina.r = .321
        elseif conflict == "profile" then
            root.profiles[id] = product.profileRuntime.ShallowCopy(root.profiles[id])
        else
            root.characters["Player-2-Other"] = game.CopyTable(root.characters["Player-1-Conflict"])
        end
        local saved = game.CopyTable(root.profiles)
        if conflict ~= "palette" then
            now = now + 1
            game.__fireEvent("UNIT_NAME_UPDATE", "player")
            game.__flushTimers(0)
        end
        combat = false
        game.__fireEvent("PLAYER_REGEN_ENABLED")
        game.__flushTimers(0)
        assert(product:RunUpdateStatsSafe() and product.dbRuntime.ValidateRegistry(root))
        assert(not product.presetRuntime.SessionIsCurrent(styles, pinned))
        -- Also exercise a late click if the stale controls are already hidden.
        press(apply)
        assert(api.profileState().root == root and product.presetRuntime.ValuesEqual(saved, root.profiles),
            conflict .. " conflict must not commit the layout without the pinned style")
        assert(#game.__prints > 0, "tell the player why a draft cannot be resumed")
        press(apply)
        assert(product.presetRuntime.ValuesEqual(saved, root.profiles), "retry must not split the transaction")
        if ctx.layoutDraft:HasPending() then press(game.StatsProLayoutEditorcancel) end
        assert(not ctx.layoutDraft:HasPending() and product.presetRuntime.ValuesEqual(saved, root.profiles))
    end
end
print("Appearance, preset and named setup regressions passed")
