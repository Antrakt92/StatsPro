-- Shared Appearance services under a cold Forever client and sparse media registry.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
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

for _, forever in ipairs({ false, true }) do
    local sampleEnv, sampleAddon, sampleTest = fixtures.loadStatsPro("enUS", { forever = forever })
    sampleEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    sampleAddon:OpenConfigMenu()
    local owner = assert(sampleEnv.StatsProConfigFrame)
    owner.SwitchToTab(3)
    local sample = assert(owner.appearanceSample)
    local chooseFont = assert(sampleEnv.StatsProChooseCompatibleFont)
    local picker = sampleAddon.settingsUI.fontPicker
    local function expectSample(label)
        local expected = sampleTest.panelFontState()
        local font, size, flags = sample.text:GetFont()
        assert(font == expected.mainAppliedFont, label .. ": font follows HUD")
        assert(size == expected.mainAppliedSize, label .. ": size follows HUD")
        assert((flags or "") == (expected.mainAppliedFontFlags or ""), label .. ": outline follows HUD")
    end
    local function selectRow(dropdown, value)
        dropdown.dropdownInit()
        for _, row in ipairs(dropdown.dropdownEntries) do
            if row.value == value then row.func(); return end
        end
        error("missing appearance dropdown choice: " .. value)
    end
    local function setSlider(name, value)
        local slider = assert(sampleEnv[name])
        slider:SetValue(value)
        slider:GetScript("OnValueChanged")(slider, value)
    end

    expectSample("initial")
    assert(sample.text:GetText():find("Durability", 1, true))
    assert(not chooseFont:IsShown(), "compatible English font leaves the warning action hidden")
    local defaultHeight = owner.appearanceTab.contentHeight
    local originalFont = sampleTest.profileState().settings.font
    assert(picker.Preview(sampleAddon, "Fonts\\ARIALN.TTF"))
    expectSample("font hover")
    assert(sample.text:GetFont() == "Fonts\\ARIALN.TTF")
    picker.CancelPreview(sampleAddon)
    expectSample("font hover cancel")
    assert(sampleTest.profileState().settings.font == originalFont, "hover does not save a font")

    setSlider("StatsProFontSlider", 32)
    expectSample("text size")
    local _, size = sample.text:GetFont()
    assert(size == 32)
    setSlider("StatsProTextAlphaSlider", 65)
    assert(sample.text:GetAlpha() == 0.65)
    setSlider("StatsProPanelBackgroundSlider", 40)
    assert(sample.background.colorTexture.a == 0.4)
    selectRow(sampleEnv.StatsProTextOutlineDropdown, "thick")
    expectSample("outline")

    assert(sampleAddon.appearancePresets.StartPreview("high-contrast"))
    expectSample("theme preview")
    assert(sampleAddon.appearancePresets.CancelPreview())
    expectSample("theme preview cancelled")
    assert(sample.text:GetAlpha() == 0.65 and sample.background.colorTexture.a == 0.4)

    sampleAddon.settingsUI.localization.Preview(sampleAddon, "ruRU")
    expectSample("language hover")
    assert(sample.text:GetText():find("Прочность", 1, true))
    sampleAddon.settingsUI.localization.CancelPreview(sampleAddon)
    expectSample("language hover cancel")
    assert(sample.text:GetText():find("Durability", 1, true))
    selectRow(sampleEnv.StatsProLanguageDropdown, "ruRU")
    expectSample("committed language")
    assert(chooseFont:IsShown(), "old preferred font requires coverage action")
    assert(owner.appearanceTab.contentHeight > defaultHeight, "warning and action fit the scroll content")
    assert(sampleTest.profileState().settings.font == originalFont, "language fallback keeps the preference")
    local buttonBottom = 30
    chooseFont.GetBottom = function() return buttonBottom end
    chooseFont.GetTop = function() return buttonBottom + 26 end
    chooseFont.GetEffectiveScale = function() return 1 end
    sampleEnv.UIParent.GetEffectiveScale = function() return 1 end
    picker.BuildFrame(sampleAddon)
    picker.initialized = true
    picker.frame.GetEffectiveScale = function() return 1 end
    chooseFont:GetScript("OnClick")(chooseFont)
    assert(picker.frame:IsShown() and picker.frame.points[1][2] == chooseFont,
        "compatibility action opens the picker next to the warning")
    assert(picker.frame.points[1][1] == "BOTTOMLEFT" and picker.frame.points[1][3] == "TOPLEFT",
        "picker opens upward near the bottom of the viewport")
    picker.Hide(sampleAddon)
    buttonBottom = 520
    chooseFont:GetScript("OnClick")(chooseFont)
    assert(picker.frame.points[1][1] == "TOPLEFT" and picker.frame.points[1][3] == "BOTTOMLEFT",
        "picker opens downward when there is room")
    assert(sampleTest.profileState().settings.font == originalFont, "opening guide leaves preference unchanged")
    local compatible = assert(picker.BuildFontsList(sampleAddon)[1], "the picker offers a compatible font")
    assert(picker.Pick(sampleAddon, compatible))
    expectSample("compatible font committed")
    assert(not chooseFont:IsShown() and owner.appearanceTab.contentHeight == defaultHeight,
        "successful selection removes the warning and restores the compact layout")
    picker.Hide(sampleAddon)
end
print("Appearance cold-client and cross-language regressions passed")
