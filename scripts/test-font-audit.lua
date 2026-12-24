local fixtures = assert(loadfile('scripts/smoke.lua'))('fixtures')
local checks = 0
local function check(ok, message)
    checks = checks + 1
    assert(ok, message)
end
local function selectLanguage(env, locale)
    env.StatsProLanguageDropdown.dropdownInit()
    for _, entry in ipairs(env.StatsProLanguageDropdown.dropdownEntries) do
        if entry.value == locale then entry.func(); return end
    end
    error('Missing language: ' .. locale)
end
local function catalog(addon)
    local result = {}
    for _, entry in ipairs(addon.settingsUI.fontPicker.BuildFontsList(addon)) do result[entry.name] = entry end
    return result
end

local function hoverLanguage(env, addon, locale)
    local menu = addon.settingsUI.dropdownMenu
    check(menu.Show(addon, env.StatsProLanguageDropdown), 'Language menu opens for the draft')
    for _, row in ipairs(menu.buttons) do
        if row:IsVisible() and row.info and row.info.value == locale then
            row.scripts.OnEnter(row)
            return row
        end
    end
    error('Missing visible language: ' .. locale)
end

local function applyChoice(env, addon, test, locale, fontName)
    local initial = test.profileState()
    local language, font, auto = initial.root.account.forceLocale, initial.settings.font, initial.settings.fontBeforeAutoSwitch
    selectLanguage(env, locale)
    check(test.getDB('forceLocale') == locale and test.profileState().root.account.forceLocale == language,
        'Language is previewed before Apply: ' .. locale)
    local entry
    if fontName then
        entry = assert(catalog(addon)[fontName], 'Cross-client font is visible: ' .. fontName)
        check(addon.settingsUI.fontPicker.Pick(addon, entry), 'Visible font can actually be selected: ' .. fontName)
        check(test.panelFontState().mainAppliedFont == entry.path, 'Selected cross-client font reaches HUD')
    end
    local preview = test.profileState()
    check(preview.root.account.forceLocale == language and preview.settings.font == font
        and preview.settings.fontBeforeAutoSwitch == auto, 'Preview keeps the saved language and font preference intact')
    local apply = env.StatsProLayoutEditorapply
    local draft = addon.settingsUI.context.layoutDraft
    check(draft:IsDirty() and apply:IsVisible() and apply:IsEnabled(), 'Apply is available in Appearance')
    apply.scripts.OnClick(apply)
    local saved = test.profileState()
    check(not draft:IsDirty() and saved.root.account.forceLocale == locale and test.getDB('forceLocale') == locale,
        'Apply saves the selected account language: ' .. locale)
    if entry then
        check(saved.settings.font == entry.path and saved.settings.fontBeforeAutoSwitch == nil,
            'Apply saves the selected profile font and removes the old auto-switch preference')
        check(test.panelFontState().mainAppliedFont == entry.path, 'Apply keeps the selected font on the HUD')
    end
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, bundledFonts = true, isKnownFontFile = function() return true end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    addon.settingsUI.frame.SwitchToTab(3)
    local draft = addon.settingsUI.context.layoutDraft
    local old = test.profileState()
    local savedFont, savedLanguage = old.settings.font, old.root.account.forceLocale
    local originalFace = test.panelFontState().mainAppliedFont
    selectLanguage(env, 'ruRU')
    local languageFace = test.panelFontState().mainAppliedFont
    check(addon.settingsUI.fontPicker.Pick(addon, catalog(addon).Neucha), 'Can edit locale and font in one draft')
    local undo, discard = env.StatsProLayoutEditorundo, env.StatsProLayoutEditorcancel
    local before = env.StatsProLayoutEditorbefore
    local function press(event)
        before:GetScript(event)(before, 'LeftButton')
        for _, fn in ipairs(before.hooks[event] or {}) do fn(before, 'LeftButton') end
    end
    local editedFace = test.panelFontState().mainAppliedFont
    check(before and before:IsVisible() and editedFace ~= originalFace, 'A draft font can be compared')
    press('OnMouseDown')
    check(addon.hudLayout.comparing and test.panelFontState().mainAppliedFont == originalFace,
        'Holding Before restores the saved font')
    check(addon:RunUpdateStatsSafe() and test.panelFontState().mainAppliedFont == originalFace,
        'A new stat sample cannot put the draft font on the saved view')
    press('OnMouseUp')
    check(test.getDB('forceLocale') == 'ruRU' and test.panelFontState().mainAppliedFont == editedFace
        and test.profileState().root.account.forceLocale == savedLanguage and test.profileState().settings.font == savedFont,
        'Releasing Before restores the draft locale and face without saving')
    check(undo:IsEnabled() and undo:IsVisible(), 'Undo is available for the latest font choice')
    undo.scripts.OnClick(undo)
    check(test.getDB('forceLocale') == 'ruRU' and test.panelFontState().mainAppliedFont == languageFace
        and draft:IsDirty(), 'Undo reverts only the font while keeping the language preview')
    check(discard:IsEnabled() and discard:IsVisible(), 'Discard is available for the remaining language choice')
    discard.scripts.OnClick(discard)
    local restored = test.profileState()
    check(not draft:IsDirty() and test.getDB('forceLocale') == savedLanguage and restored.root.account.forceLocale == savedLanguage
        and restored.settings.font == savedFont and test.panelFontState().mainAppliedFont == originalFace,
        'Discard restores both the saved account language and the HUD font')

    for _, choice in ipairs({
        { 'ruRU', 'Neucha' }, { 'ruRU', 'Kosugi Maru' },
        { 'zhCN', 'Ma Shan Zheng' }, { 'zhCN', 'ZCOOL XiaoWei' },
        { 'koKR', 'Do Hyeon' }, { 'koKR', 'Nanum Pen Script' },
    }) do
        applyChoice(env, addon, test, choice[1], choice[2])
    end
    applyChoice(env, addon, test, 'enUS')
    local list = catalog(addon)
    check(list.Neucha ~= nil, 'Neucha is usable for English')
    check(list['Source Han Sans CN'] and not list['Source Han Sans TW'], 'Only one western Sans regional variant')
    check(list['Source Han Serif CN'] and not list['Source Han Serif TW'], 'Only one western Serif regional variant')
    check(not list['Fira Mono'] and not list['Liberation Mono'], 'Retired duplicate roles are absent')
    check(list.Hack and list['PT Mono'], 'Distinct monospaced roles remain')
    applyChoice(env, addon, test, 'enUS', 'Neucha')
    local saved = test.profileState().settings.font
    applyChoice(env, addon, test, 'frFR')
    check(catalog(addon).Neucha ~= nil and test.profileState().settings.font == saved, 'French retains compatible preference')
    applyChoice(env, addon, test, 'ptBR')
    check(not catalog(addon).Neucha and test.profileState().settings.font == saved and test.panelFontState().mainAppliedFont ~= saved, 'Portuguese renders fallback while preserving incompatible preference')
    applyChoice(env, addon, test, 'enUS')
    check(catalog(addon).Neucha ~= nil and test.profileState().settings.font == saved
        and test.panelFontState().mainAppliedFont == saved, 'English restores original preference on the HUD')
    for _, locale in ipairs({ 'zhCN', 'zhTW' }) do
        applyChoice(env, addon, test, locale)
        local choices = catalog(addon)
        local region = locale == 'zhCN' and 'CN' or 'TW'
        local other = locale == 'zhCN' and 'TW' or 'CN'
        check(choices['Source Han Sans ' .. region] and not choices['Source Han Sans ' .. other], 'Chinese Sans uses matching regional forms')
        check(choices['Source Han Serif ' .. region] and not choices['Source Han Serif ' .. other], 'Chinese Serif uses matching regional forms')
    end
    for _, oldFile in ipairs({ 'FiraMono-Regular.ttf', 'LiberationMono-Regular.ttf' }) do
        local old = 'Interface\\AddOns\\StatsPro\\fonts\\' .. oldFile
        local replacement = 'Interface\\AddOns\\AntraktFonts\\fonts\\Hack-Regular.ttf'
        local oldEnv, oldAddon, oldTest = fixtures.loadStatsPro('enUS', {
            forever = forever, bundledFonts = true, statsProDB = { font = old, fontBeforeAutoSwitch = old, forceLocale = 'ruRU' },
            isKnownFontFile = function(path) return path ~= old end,
            setFontResult = function(_, path) return path ~= old end,
            fontObjectSetFontResult = function(_, path) return path ~= old end,
        })
        oldEnv.__fireEvent('PLAYER_ENTERING_WORLD')
        check(oldAddon.fontRuntime.catalogEntry(old) == replacement, 'Retired path resolves to retained asset')
        check(oldTest.profileState().settings.font == old, 'Saved retired preference remains intact while runtime resolves Hack')
        check(oldTest.panelFontState().mainAppliedFont == replacement, 'Retired face renders with compatible replacement')
        check(not oldAddon.fontRuntime.pendingSavedFont, 'Retired path does not enter cold-asset retry loop')
        check(oldAddon.fontRuntime.usablePath(old:gsub('\\', '/'):upper()) == replacement, 'Retired aliases normalize separators and case')
        oldAddon:OpenConfigMenu()
        oldAddon.settingsUI.frame.SwitchToTab(3)
        local pending = catalog(oldAddon).Neucha
        check(oldAddon.settingsUI.fontPicker.Pick(oldAddon, pending), 'An inherited font can be overridden in a draft')
        hoverLanguage(oldEnv, oldAddon, 'frFR')
        check(oldTest.panelFontState().mainAppliedFont == pending.path,
            'Language hover prioritizes the draft over the legacy auto-switch preference')
        oldAddon.settingsUI.dropdownMenu.frame:Hide()
        oldAddon.settingsUI.frame:Hide()
        check(oldTest.profileState().settings.font == old and oldTest.panelFontState().mainAppliedFont == replacement,
            'Closing the draft restores the original legacy preference and resolved face')
    end
    for _, name in ipairs({ 'SourceHanSansCN-Regular.otf', 'SourceHanSerifTW-Regular.otf' }) do
        local external = 'Interface\\AddOns\\ExternalMedia\\' .. name
        check(not test.fontSupports(external, 'Hangul'), 'External region subset does not claim Korean')
    end
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, bundledFonts = true, isKnownFontFile = function() return true end,
        unitGUID = function() return 'Player-Draft' end, specIndex = 1, specID = 73,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local frame = addon.settingsUI.frame
    frame.SwitchToTab(3)
    local draft, picker = addon.settingsUI.context.layoutDraft, addon.settingsUI.fontPicker
    local original = env.CopyTable(env.StatsProDB)
    local neucha = catalog(addon).Neucha
    check(picker.Pick(addon, neucha), 'Select a font before testing language hover')
    selectLanguage(env, 'ptBR')
    local fallback = test.panelFontState().mainAppliedFont
    check(fallback ~= neucha.path, 'Portuguese uses a fallback while keeping the draft preference')
    hoverLanguage(env, addon, 'enUS')
    check(test.panelFontState().mainAppliedFont == neucha.path, 'English hover restores the draft face immediately')
    env.UIDROPDOWNMENU_OPEN_MENU = {}
    env.DropDownList1:Show()
    env.DropDownList1:Hide()
    env.UIDROPDOWNMENU_OPEN_MENU = nil
    check(addon.settingsUI.dropdownMenu.frame:IsVisible()
        and addon.settingsUI.localization.previewLocale == 'enUS'
        and test.panelFontState().mainAppliedFont == neucha.path,
        'Closing an unrelated Blizzard dropdown preserves the open StatsPro language preview')
    addon.settingsUI.dropdownMenu.frame:Hide()
    check(test.getDB('forceLocale') == 'ptBR' and test.panelFontState().mainAppliedFont == fallback,
        'Closing the dropdown restores the draft language and fallback')
    local english = hoverLanguage(env, addon, 'enUS')
    english.scripts.OnClick(english)
    check(test.getDB('forceLocale') == 'enUS' and test.panelFontState().mainAppliedFont == neucha.path,
        'A language selection matches the face shown on hover')
    env.StatsProLayoutEditorcancel.scripts.OnClick(env.StatsProLayoutEditorcancel)

    -- A failed transaction rolls back persisted data. Its pending preview
    -- must still use the selected face, including non-Latin glyphs.
    selectLanguage(env, 'zhCN')
    local chinese = catalog(addon)['Ma Shan Zheng']
    check(picker.Pick(addon, chinese), 'Select a Chinese font before applying a theme')
    local ui = addon.appearancePresets.ui
    ui.buttons.arcane.scripts.OnClick(ui.buttons.arcane)
    check(ui.buttons.arcane.statsProSelected and ui.apply:IsEnabled(), 'Apply can commit text and theme together')
    test.profileOps.setFailureStage('apply')
    ui.apply.scripts.OnClick(ui.apply)
    test.profileOps.setFailureStage(nil)
    env.__flushTimers(1)
    frame.SwitchToTab(2)
    frame.SwitchToTab(3)
    check(addon.presetRuntime.ValuesEqual(original, env.StatsProDB), 'Failed Apply restores the complete profile')
    check(draft:IsDirty() and ui.buttons.arcane.statsProSelected and test.getDB('forceLocale') == 'zhCN'
        and test.panelFontState().mainAppliedFont == chinese.path and test.fontSupports(chinese.path, 'Hans'),
        'Failed Apply keeps the pending theme, language and readable HUD font together')
    ui.apply.scripts.OnClick(ui.apply)
    check(not draft:IsDirty() and test.profileState().settings.font == chinese.path
        and env.StatsProDB.account.forceLocale == 'zhCN' and addon.appearancePresets.CurrentID() == 'arcane',
        'Retry commits all three choices')
end

-- If both immediate login attempts fail, the saved size still belongs to
-- the active profile. Recovery must not depend on opening Settings.
for _, forever in ipairs({ false, true }) do
    local options = { forever = forever, unitGUID = function() return 'Player-1-Retry' end, specIndex = 1, specID = 73 }
    local first, _, initial = fixtures.loadStatsPro('enUS', options)
    first.__fireEvent('PLAYER_ENTERING_WORLD')
    initial.profileState().settings.fontSize = 19
    for _, permanent in ipairs({ false, true }) do
        options.statsProDB = first.CopyTable(first.StatsProDB)
        local owner, rejected = nil, 0
        options.fontObjectSetFontResult = function(frame, _, size)
            if frame == owner and size == 19 and (permanent or rejected < 2) then
                rejected = rejected + 1
                return false
            end
            return true
        end
        local env, addon, test = fixtures.loadStatsPro('enUS', options)
        owner = assert(test.panelFontState().mainOwnedFontObject)
        env.__fireEvent('PLAYER_ENTERING_WORLD')
        local saved = env.CopyTable(env.StatsProDB)
        local settings = test.profileState().settings
        check(rejected >= 2 and settings.fontSize == 19, 'Both login attempts fail without replacing the saved size')
        local function advance()
            -- Drain one callback per tick so an endless retry fails instead of hanging the test.
            for _ = 1, 20 do
                env.__flushNextTimer(5)
                for _, frame in pairs(env.__frames) do
                    if frame.scripts and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, 1) end
                end
            end
        end
        advance()
        if permanent then
            local attempts = rejected
            advance()
            check(attempts > 2 and attempts == rejected, 'A permanent font failure exhausts the login retry budget')
        else
            local state = test.panelFontState()
            check(state.mainAppliedSize == 19 and state.sideAppliedSize == 19,
                'Both panels recover the requested size after two failed login attempts')
        end
        check(settings == test.profileState().settings and addon.presetRuntime.ValuesEqual(env.StatsProDB, saved),
            'Login font recovery preserves the active profile and all saved data')
    end
end

-- A favorite star previews the same face as its row. If a previously
-- available file stops loading, neither target may keep the previous hover.
for _, forever in ipairs({ false, true }) do
    local broken, failures
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, bundledFonts = true, isKnownFontFile = function() return true end,
        setFontResult = function(_, path, size)
            if broken and path == broken and size >= 14 then failures = failures + 1; return false end
            return true
        end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    addon.settingsUI.frame.SwitchToTab(3)
    local picker = addon.settingsUI.fontPicker
    picker.Show(addon)
    local applied, saved = test.panelFontState().mainAppliedFont, test.profileState().settings.font
    local first, second = picker.buttons[1], picker.buttons[2]
    check(first.fontPath ~= applied and first.fontPath ~= second.fontPath, 'Choose a distinct preview and a failing face')
    for _, target in ipairs({ second, second.favorite }) do
        broken, failures = nil, 0
        first:GetScript('OnEnter')(first)
        check(test.panelFontState().mainAppliedFont == first.fontPath, 'First hover reaches the HUD')
        first:GetScript('OnLeave')(first)
        broken = second.fontPath
        target:GetScript('OnEnter')(target)
        env.__flushTimers(0.25)
        local state = test.panelFontState()
        check(failures > 0 and not picker.previewedPath and state.mainAppliedFont == applied
            and state.sideAppliedFont == applied and test.profileState().settings.font == saved,
            'Rejected hover clears the outgoing face on both panels via ' .. (target == second and 'row' or 'star'))
        target:GetScript('OnLeave')(target)
        env.__flushTimers(0.25)
    end
end

-- Account-wide profiles keep the same settings table across character or
-- specialization changes. A dismissed draft must not leave the outgoing
-- locale or typeface on the HUD simply because that table is still active.
for _, forever in ipairs({ false, true }) do
    local guid, spec = 'Player-1-Draft', 73
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, bundledFonts = true, isKnownFontFile = function() return true end,
        unitGUID = function() return guid end, specIndex = 1,
        getSpecializationInfo = function()
            return spec, spec == 73 and 'Protection' or 'Fury', nil, nil, spec == 73 and 'TANK' or 'DAMAGER', 1
        end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local frame = addon.settingsUI.frame
    frame.SwitchToTab(3)
    check(addon.profileOps.EnableAccountWide(addon.profileUI.BuildViewModel(false).activeProfileID),
        'Enable account-wide settings before changing context')
    local owner = test.profileState().settings
    local initialFont, initialLocale = test.panelFontState().mainAppliedFont, test.getDB('forceLocale')
    local draft = addon.settingsUI.context.layoutDraft
    selectLanguage(env, 'zhCN')
    local chinese = catalog(addon)['Ma Shan Zheng']
    check(addon.settingsUI.fontPicker.Pick(addon, chinese) and test.panelFontState().mainAppliedFont == chinese.path,
        'A Chinese face is previewed before the context switch')
    check(draft:Set('showStamina', not draft:Get('showStamina')) and draft:IsDirty(),
        'Text and a row change are pending together')
    if forever then
        guid = 'Player-2-Draft'
        env.__fireEvent('PLAYER_ENTERING_WORLD')
    else
        spec = 72
        env.__fireEvent('PLAYER_SPECIALIZATION_CHANGED', 'player')
    end
    env.__flushTimers(1)
    check((forever and addon.profileRuntime.activeGUID == guid or not forever and addon.profileRuntime.activeSpecID == spec)
        and test.profileState().settings == owner, 'The incoming context shares the previous profile')
    frame.SwitchToTab(2)
    frame.SwitchToTab(3)
    check(not draft:IsDirty() and test.getDB('forceLocale') == initialLocale and env.StatsProDB.account.forceLocale == initialLocale,
        'Switching context releases the pending language without saving it')
    check(test.panelFontState().mainAppliedFont == initialFont,
        'The HUD must stop using the discarded font after an account-wide context switch')
    frame:Hide()
    env.__flushTimers(1)
    addon:OpenConfigMenu()
    check(test.panelFontState().mainAppliedFont == initialFont and test.getDB('forceLocale') == initialLocale,
        'Reopening Settings cannot revive a discarded font or locale')
end

for _, forever in ipairs({ false, true }) do
    local function own(path) return type(path) == 'string' and path:find('Interface\\AddOns\\AntraktFonts\\fonts\\', 1, true) == 1 end
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, bundledFonts = true, isKnownFontFile = own,
        setFontResult = function(_, path) return own(path) end,
        fontObjectSetFontResult = function(_, path) return own(path) end,
    })
    for locale, requirement in pairs({ koKR = 'Hangul', zhCN = 'Hans', zhTW = 'Hant' }) do
        local fallback = test.findCompatibleFont('Interface\\AddOns\\StatsPro\\fonts\\Hack-Regular.ttf', requirement, locale)
        check(fallback and own(fallback) and test.fontSupports(fallback, requirement), 'Provider fallback works without native ' .. locale .. ' assets')
    end
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    addon.settingsUI.frame.SwitchToTab(3)
    applyChoice(env, addon, test, 'koKR')
    check(test.fontSupports(test.panelFontState().mainAppliedFont, 'Hangul'), 'Sparse client language switch renders Korean from provider assets')
end
print('StatsPro font audit: PASS (' .. checks .. ' checks)')
