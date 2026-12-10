local fixtures = assert(loadfile('scripts/smoke.lua'))('fixtures')
local archon = {}
setfenv(assert(loadfile('StatsPro_ArchonTargets.lua')), archon)()
-- Menu behavior uses shipped profile metadata, but deterministic player targets:
-- a future source outage must not silently change this UI fixture's coverage.
local function menuSnapshot()
    local snapshot = { schemaVersion = 6, source = 'archon', snapshots = {} }
    local paths = {
        mythicPlusCurrent = 'mythic-plus/overview/10/all-dungeons/this-week',
        mythicPlusHighKeys = 'mythic-plus/overview/high-keys/all-dungeons/this-week',
        raidNormal = 'raid/overview/normal/all-bosses',
        raidHeroic = 'raid/overview/heroic/all-bosses',
        raidMythic = 'raid/overview/mythic/all-bosses',
    }
    for key, profile in pairs(archon.StatsProArchonTargets.snapshots) do
        local copy = {}
        for field, value in pairs(profile) do
            if field ~= 'specs' then copy[field] = value end
        end
        copy.specs = { MAGE = {}, PALADIN = {} }
        for _, player in ipairs({
            { 'MAGE', 'mage', 'frost' }, { 'PALADIN', 'paladin', 'protection' },
            { 'PALADIN', 'paladin', 'retribution' },
        }) do
            copy.specs[player[1]][player[3]] = {
                sourceUrl = 'https://www.archon.gg/wow/builds/' .. player[3] .. '/' .. player[2] .. '/' .. paths[key],
                targets = { crit = 100, haste = 200, mastery = 300, versatility = 400 },
                order = { 'crit', 'haste', 'mastery', 'versatility' },
            }
        end
        snapshot.snapshots[key] = copy
    end
    return snapshot
end
local checks = 0
local function check(ok, message)
    checks = checks + 1
    assert(ok, message)
end
local function fire(control, event)
    if control.scripts[event] then control.scripts[event](control) end
    for _, hook in ipairs(control.hooks[event] or {}) do hook(control) end
end
for _, forever in ipairs({ false, true }) do
    local env, addon = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local context = addon.settingsUI.context
    context.switchToTab(2)
    local scroll, tab = context.scrollFrame, context.layoutTab
    local editor = env.StatsProLayoutEditor
    editor:SetHeight(editor:GetHeight() + 180)
    fire(editor, "OnSizeChanged")
    local geometry = addon.settingsDesign.tokens.geometry
    local viewport = context.frame:GetHeight() - geometry.scrollTop
        - geometry.scrollBottom - geometry.layoutActionHeight
    local bottom = tab.contentHeight - viewport
    check(bottom > 0, "layout fixture has an accessible bottom")

    -- A native range notification can precede the wheel's vertical notification.
    scroll:SetVerticalScroll(bottom)
    fire(scroll, "OnScrollRangeChanged")
    fire(scroll, "OnVerticalScroll")
    check(scroll:GetVerticalScroll() == bottom, "range notification does not undo a wheel scroll")

    local nativeSetHeight = tab.SetHeight
    tab.SetHeight = function(frame, height)
        nativeSetHeight(frame, height)
        scroll:SetVerticalScroll(0)
        fire(scroll, "OnVerticalScroll")
        fire(scroll, "OnScrollRangeChanged")
    end
    editor:SetHeight(editor:GetHeight() - 24)
    fire(editor, "OnSizeChanged")
    check(scroll:GetVerticalScroll() == bottom - 24,
        "a disappearing HUD row clamps Layout to the new bottom without losing the offset")
    local nativeSetScroll = scroll.SetVerticalScroll
    scroll:SetVerticalScroll(bottom - 35)
    local clamp, writes = true, 0
    scroll.SetVerticalScroll = function(frame, offset)
        writes = writes + 1
        nativeSetScroll(frame, clamp and 0 or offset)
    end
    addon.settingsUI.RefreshActiveScroll()
    clamp = false
    scroll:SetVerticalScroll(bottom - 40)
    fire(scroll, "OnVerticalScroll")
    fire(scroll, "OnScrollRangeChanged")
    check(scroll:GetVerticalScroll() == bottom - 40 and context.scrollOffsets[2] == bottom - 40,
        "a wheel position takes precedence over an earlier native clamp")
    writes = 0
    addon.hudPresets.RefreshUI()
    addon.appearancePresets.RefreshUI()
    addon.settingsUI.RefreshActiveScroll()
    check(writes == 0 and scroll:GetVerticalScroll() == bottom - 40,
        "hidden tabs and unchanged geometry do not write the active scroll offset")

    local caption = env.StatsProDisplayModeDropdownText
    local captionPoint = caption.points[1]
    check(captionPoint and captionPoint[1] == "LEFT"
        and captionPoint[2] == env.StatsProDisplayModeDropdown.statsProTrigger
        and captionPoint[3] == "LEFT" and captionPoint[5] == 0,
        "display mode text is vertically centered on the visible field")
end
do
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = true, unitGUID = function() return 'Player-SharedSwatch' end,
        unitClassToken = 'MAGE',
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()

    local melee = env.StatsProForeverMeleeCrit.statsProSwatch
    local ranged = env.StatsProForeverRangedCrit.statsProSwatch
    local spell = env.StatsProForeverSpellCrit.statsProSwatch
    local stamina = env.StatsProForeverStamina.statsProSwatch
    local unrelated = stamina.statsProColorWell.colorTexture
    local function checkCrit(r, g, b, message)
        for _, swatch in ipairs({ melee, ranged, spell }) do
            local color = swatch.statsProColorWell.colorTexture
            check(color.r == r and color.g == g and color.b == b, message)
        end
    end

    fire(melee, 'OnClick')
    env.__setColorPickerRGB(0.2, 0.3, 0.4)
    env.ColorPickerFrame.swatchFunc()
    checkCrit(0.2, 0.3, 0.4, 'preview updates every swatch sharing the Crit color')
    check(stamina.statsProColorWell.colorTexture == unrelated, 'preview leaves unrelated colors untouched')
    env.__acceptColorPicker()
    local saved = test.profileState().settings.colors.crit
    check(saved.r == 0.2 and saved.g == 0.3 and saved.b == 0.4, 'acceptance persists the shared color')
    checkCrit(0.2, 0.3, 0.4, 'acceptance keeps every shared swatch synchronized')

    fire(spell, 'OnClick')
    env.__setColorPickerRGB(0.7, 0.8, 0.9)
    env.ColorPickerFrame.swatchFunc()
    checkCrit(0.7, 0.8, 0.9, 'selecting a sibling previews the same shared color')
    env.__cancelColorPicker()
    checkCrit(0.2, 0.3, 0.4, 'cancel restores the accepted color in every shared swatch')

    fire(ranged, 'OnClick')
    env.__setColorPickerRGB(0.4, 0.6, 0.8)
    env.ColorPickerFrame.swatchFunc()
    addon:OpenConfigMenu()
    check(not env.ColorPickerFrame:IsShown(), 'closing Settings retires the shared color preview')
    addon:OpenConfigMenu()
    checkCrit(0.2, 0.3, 0.4, 'reopening Settings keeps all siblings at the accepted color')
end
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, unitGUID = function() return 'Player-ScaleRollback' end,
        specIndex = 1, specID = 64,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local main, defensive = env.StatsProFrame, env.StatsProDefensiveFrame
    local slider = env.StatsProScaleSlider
    for _, failingPanel in ipairs({ main, defensive }) do
        local baseline = test.getDB('scale')
        local nativeScale = failingPanel.SetScale
        local reject = true
        failingPanel.SetScale = function(panel, scale)
            nativeScale(panel, scale)
            if reject then
                reject = false
                error('native scale rejected after applying')
            end
        end
        check(pcall(slider.SetValue, slider, 1.8), 'slider contains the native scale failure')
        check(test.getDB('scale') == baseline and slider:GetValue() == baseline,
            'failed scale restores the saved value and slider thumb')
        check(main:GetScale() == baseline and defensive:GetScale() == baseline,
            'failed scale restores both panels, including a partially applied change')
        check(env.StatsProScaleSliderText:GetText() == string.format('%.1f', baseline),
            'failed scale restores the slider caption')
        check(pcall(slider.SetValue, slider, 1.8) and test.getDB('scale') == 1.8
            and main:GetScale() == 1.8 and defensive:GetScale() == 1.8,
            'retry applies the requested scale after a transient native failure')
        failingPanel.SetScale = nativeScale
        slider:SetValue(baseline)
    end
end
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, unitGUID = function() return 'Player-SettingsTimer' end,
        specIndex = 1, specID = 64,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local slider, window = env.StatsProRefreshSlider, addon.settingsUI.frame
    window.SwitchToTab(2)
    check(slider:IsVisible() and not env.StatsProLayoutAdvanced,
        "Layout shows Refresh Rate immediately without an Advanced button")
    check(test.cachedUpdateInterval() == 0.5, "opening Layout keeps the default refresh interval")
    window.SwitchToTab(1)
    local after = env.C_Timer.After
    local function tick(elapsed)
        for _, frame in pairs(env.__frames) do
            if frame.scripts and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, elapsed) end
        end
    end
    local rejectedDelay = 0.05
    env.C_Timer.After = function(delay, callback)
        if rejectedDelay == 0.05 and delay == rejectedDelay then error('slider timer unavailable') end
        after(delay, callback)
        if rejectedDelay == 0 and delay == rejectedDelay then error('resize timer rejected after enqueue') end
    end
    local oldInterval = test.cachedUpdateInterval()
    check(pcall(slider.scripts.OnValueChanged, slider, 0.25), 'first slider move survives rejected scheduling')
    tick(0.03)
    check(pcall(slider.scripts.OnValueChanged, slider, 0.8), 'new slider move replaces the rejected scheduling')
    tick(0.03)
    check(test.cachedUpdateInterval() == oldInterval, 'superseded slider fallback cannot run before latest grace expires')
    tick(0.03)
    check(math.abs(test.cachedUpdateInterval() - 0.8) < 0.001, 'ticker applies the latest saved refresh interval')

    local oldHeight = window:GetHeight()
    env.UIParent:SetHeight(450)
    local readHeight = env.UIParent.GetHeight
    local reads = 0
    env.UIParent.GetHeight = function(parent)
        reads = reads + 1
        return readHeight(parent)
    end
    rejectedDelay = 0
    check(pcall(env.__fireEvent, 'DISPLAY_SIZE_CHANGED'), 'viewport resize survives rejected scheduling')
    tick(0.01)
    check(window:GetHeight() < oldHeight, 'ticker applies the latest viewport dimensions')
    rejectedDelay = nil
    local beforeLateTimer = reads
    env.__flushTimers(0)
    check(reads == beforeLateTimer, 'late native callback does not repeat the ticker resize')
    env.__flushTimers(0.1)
    check(window:GetHeight() < oldHeight, 'normal settling pass keeps the recovered viewport dimensions')
end
for _, forever in ipairs({ false, true }) do
    local combat = false
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, bundledFonts = true, isKnownFontFile = function() return true end,
        unitClassToken = 'MAGE', specIndex = 1, specID = 64,
        statsProArchonTargets = menuSnapshot(),
        inCombatLockdown = function() return combat end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    for _, link in ipairs({
        { env.StatsProKoFiLinkButton, 'Developer page', 'https://ko-fi.com/antrakt92' },
        { env.StatsProContactLinkButton, 'Report a bug or suggest a feature',
            'https://github.com/Antrakt92/StatsPro/issues' },
    }) do
        fire(link[1], 'OnEnter')
        check(env.GameTooltip.lines[1].left == link[2], 'header tooltip explains its purpose')
        check(env.GameTooltip.lines[2].left:find(link[3], 1, true), 'header tooltip shows the exact destination')
        check(env.GameTooltip.lines[2].left:find('Click to copy the link.', 1, true), 'header tooltip explains the copy action')
        fire(link[1], 'OnLeave')
        check(not env.GameTooltip:IsShown(), 'leaving header links dismisses their tooltip')
    end
    local menu = addon.settingsUI.dropdownMenu
    check(menu ~= nil, 'Settings use addon-owned menus')
    local function clickField(dropdown)
        local trigger = dropdown.statsProTrigger
        local before = env.__nativeDropdownOpens
        fire(trigger, 'OnMouseDown')
        check(env.__nativeDropdownOpens == before, 'press never opens the inherited native list')
        fire(trigger, 'OnMouseUp')
        fire(trigger, 'OnClick')
        check(env.__nativeDropdownOpens == before, 'release opens no native list')
        check(trigger.registeredClicks and trigger.registeredClicks[1] == 'LeftButtonUp',
            'dropdown toggles once on left-button release')
    end
    local settingKeys = { StatsProDisplayModeDropdown = 'displayMode', StatsProLabelStyleDropdown = 'labelStyle',
        StatsProTextOutlineDropdown = 'textOutlineStyle', StatsProTargetSnapshotDropdown = 'targetSnapshot' }
    for _, name in ipairs({ 'StatsProDisplayModeDropdown', 'StatsProLabelStyleDropdown',
        'StatsProTextOutlineDropdown', 'StatsProLanguageDropdown', 'StatsProTargetSnapshotDropdown' }) do
        local dropdown = env[name]
        if dropdown then
            clickField(dropdown)
            check(menu.openDropdown == dropdown and menu.frame:IsShown(), name .. ' opens owned menu')
            check(menu.catcher:IsShown(), 'outside-click catcher is active')
            check(menu.frame.backdrop.edgeFile == 'Interface\\Buttons\\WHITE8X8', 'popup uses a thin matching border')
            local count, selected = 0, 0
            for _, row in ipairs(menu.buttons) do
                if row.info then
                    count = count + 1
                    check(row:GetHeight() == 24, 'options use compact 24-pixel click targets')
                    check(row.statsProMenuSurface.statsProSurfaceRole == 'viewport', 'rows use a flat popup surface')
                    if row.mark:IsShown() then selected = selected + 1 end
                end
            end
            check(count > 0 and selected == 1, 'exactly one current option is marked')
            fire(menu.catcher, 'OnMouseDown')
            check(not menu.frame:IsShown() and not menu.catcher:IsShown(), 'outside click closes only owned popup')
            check(not dropdown.statsProTrigger.statsProActive, 'closing resets trigger state')
            for _, row in ipairs(menu.buttons) do
                check(not row.statsProSelected and not row.mark:IsShown(), 'dismissed menu clears pooled selection state')
            end
            if settingKeys[name] then
                menu.Show(addon, dropdown)
                local alternative
                for _, row in ipairs(menu.buttons) do
                    if row.info and not row.info.checked then alternative = row; break end
                end
                if alternative then
                    local expected = alternative.info.value
                    if name == 'StatsProDisplayModeDropdown' then addon.settingsUI.frame.SwitchToTab(2) end
                    fire(alternative, 'OnClick')
                    if name == 'StatsProDisplayModeDropdown' then
                        check(test.getDB('displayMode') ~= expected, 'mode selection stays in the layout draft')
                        fire(env.StatsProLayoutEditorapply, 'OnClick')
                    end
                    check(test.getDB(settingKeys[name]) == expected, name .. ' commits its own option')
                    check(not menu.frame:IsShown(), 'simple selection closes popup')
                else menu.Hide(addon) end
            end
        end
    end
    clickField(env.StatsProFontDropdown)
    check(addon.settingsUI.fontPicker.frame:IsShown(), 'font field opens its picker directly')
    addon.settingsUI.fontPicker.Hide(addon)
    local language = env.StatsProLanguageDropdown
    local normalProvider = language.statsProBuildOptions
    language.statsProBuildOptions = function(add)
        for i = 1, 20 do add({ text = 'Overflow ' .. i, value = i, checked = i == 17, func = function() end }) end
    end
    menu.Show(addon, language)
    check(menu.scroll.ScrollBar:IsShown(), 'long menu exposes styled scrollbar')
    check(menu.frame:GetHeight() == 12 * 24 + 12, 'long menu keeps compact bounded height')
    check(menu.scroll:GetVerticalScroll() > 0, 'long menu scrolls current option into view')
    menu.Hide(addon)
    language.statsProBuildOptions = normalProvider
    check(menu.Show(addon, language), 'language menu opens')
    check(menu.frame:GetWidth() <= 260, 'ordinary popup avoids oversized minimum width')
    check(not menu.scroll.ScrollBar:IsShown(), 'shorter menu hides unneeded scrollbar')
    check(not menu.buttons[20]:IsShown(), 'pooled overflow rows are hidden on reuse')
    local russian, english
    local fonts = {}
    for _, row in ipairs(menu.buttons) do
        if row.info then
            fonts[row] = { object = row.text:GetFontObject(), path = row.text:GetFont() }
            if row.info.value == 'ruRU' then russian = row end
            if row.info.value == 'enUS' then english = row end
        end
    end
    local savedLocale, savedFont = test.getDB('forceLocale'), test.profileState().settings.font
    fire(assert(russian), 'OnEnter')
    check(addon.settingsUI.localization.previewLocale == 'ruRU', 'owned row previews Russian')
    check(test.getDB('forceLocale') == savedLocale, 'hover does not commit language')
    for row, font in pairs(fonts) do
        check(row.text:GetFontObject() == font.object, 'language names retain their own font object during preview')
        check(row.text:GetFont() == font.path, 'language names retain actual script coverage during preview')
    end
    menu.Hide(addon)
    check(not addon.settingsUI.localization.previewActive, 'dismissal cancels language preview')
    check(test.profileState().settings.font == savedFont, 'dismissal preserves saved HUD font')
    menu.Show(addon, language)
    fire(russian, 'OnEnter')
    fire(russian, 'OnClick')
    check(test.getDB('forceLocale') == 'ruRU', 'owned language button commits selection')
    check(not menu.frame:IsShown(), 'successful selection closes menu')
    check(not addon.settingsUI.localization.previewActive, 'commit clears preview state')
    menu.Show(addon, language)
    local staleClick = english.scripts.OnClick
    menu.Hide(addon)
    menu.Show(addon, language)
    staleClick(english)
    check(test.getDB('forceLocale') == 'ruRU', 'callback from earlier open cannot select a reused row')
    combat = true
    fire(english, 'OnClick')
    check(test.getDB('forceLocale') == 'ruRU', 'combat blocks an already open menu callback')
    menu.Hide(addon)
    check(not menu.Show(addon, language), 'combat blocks opening settings menus')
    combat = false
    menu.Show(addon, language)
    addon.settingsUI.fontPicker.Show(addon)
    check(not menu.frame:IsShown(), 'font picker replaces option menu')
    menu.Show(addon, language)
    check(not addon.settingsUI.fontPicker.frame:IsShown(), 'option menu replaces font picker')
    fire(language.statsProTrigger, 'OnHide')
    check(not menu.frame:IsShown(), 'hidden dropdown owner closes popup')
    menu.Show(addon, language)
    language.statsProTrigger:Disable()
    check(not menu.frame:IsShown() and not menu.catcher:IsShown(), 'disabled dropdown owner closes popup')
    language.statsProTrigger:Enable()
    menu.Show(addon, language)
    menu.frame:Hide()
    env.__flushTimers(0)
    check(addon.settingsUI.context.frame:IsShown(), 'Escape-style popup hide leaves Settings open')
    menu.Show(addon, language)
    local original = env.StatsProDB
    local future = { dbVersion = original.dbVersion + 1, untouched = true }
    env.StatsProDB = future
    fire(english, 'OnClick')
    check(env.StatsProDB == future and future.untouched and future.account == nil,
        'open callback cannot modify replacement or future-version data')
    menu.Hide(addon)
    env.StatsProDB = original
    check(test.getDB('forceLocale') == 'ruRU', 'original committed language survives rejected stale callback')
    local setOwnedFont = addon.fontRuntime.setOwnedFont
    addon.fontRuntime.setOwnedFont = function() return false end
    check(not menu.Show(addon, language), 'font activation failure does not open an unreadable menu')
    check(menu.openDropdown == nil and not menu.frame:IsShown() and not menu.catcher:IsShown(),
        'font activation failure leaves no active popup or click catcher')
    addon.fontRuntime.setOwnedFont = setOwnedFont
    menu.Show(addon, language)
    addon.settingsUI.context.frame:Hide()
    check(not menu.frame:IsShown() and not menu.catcher:IsShown(), 'Settings teardown leaves no orphan popup')
end
-- A selected raid difficulty can disappear for one specialization while the
-- same menu continues to offer the other difficulties and specializations.
do
    local snapshot = menuSnapshot()
    for _, key in ipairs({ 'raidNormal', 'raidHeroic' }) do
        snapshot.snapshots[key].specs.PALADIN.protection = {
            unavailable = 'archon-error-500',
            sourceUrl = 'https://www.archon.gg/wow/builds/protection/paladin/raid/overview/'
                .. (key == 'raidNormal' and 'normal' or 'heroic') .. '/all-bosses',
        }
    end
    local specID = 66
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        unitClassToken = 'PALADIN', specIndex = 1,
        getSpecializationInfo = function() return specID end,
        statsProDB = { targetSnapshot = 'raidNormal' }, statsProArchonTargets = snapshot,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local dropdown = env.StatsProTargetSnapshotDropdown
    local menu = addon.settingsUI.dropdownMenu
    check(dropdown.dropdownText == 'Raid Normal (Unavailable)', 'unavailable choice keeps its own caption')
    check(menu.Show(addon, dropdown), 'unavailable raid choice still opens the other available target options')
    check(test.cachedTargetSnapshot() == 'raidNormal', 'opening target menu does not replace the unavailable saved difficulty')
    local current
    for _, row in ipairs(menu.buttons) do
        if row.info then
            check(row.info.value ~= 'raidNormal' and row.info.value ~= 'raidHeroic',
                'unavailable Normal and Heroic choices are absent from owned menu')
            check(not row.info.checked and not row.mark:IsShown(),
                'an unavailable saved choice does not mark a different difficulty')
            if row.info.value == 'mythicPlusCurrent' then current = row end
        end
    end
    check(current ~= nil, 'available Mythic Plus target remains selectable')
    fire(current, 'OnClick')
    check(test.getDB('targetSnapshot') == 'mythicPlusCurrent', 'remaining option commits its own difficulty')
    check(not menu.frame:IsShown(), 'remaining option closes the target menu normally')
    specID = 70
    env.__fireEvent('PLAYER_SPECIALIZATION_CHANGED', 'player')
    check(menu.Show(addon, dropdown), 'target menu reopens after specialization change')
    local normal, heroic
    for _, row in ipairs(menu.buttons) do
        if row.info and row.info.value == 'raidNormal' then normal = row end
        if row.info and row.info.value == 'raidHeroic' then heroic = row end
    end
    check(normal ~= nil and heroic ~= nil, 'available raid difficulties return for another specialization')
    fire(normal, 'OnClick')
    check(test.getDB('targetSnapshot') == 'raidNormal', 'restored difficulty can be selected')
    check(dropdown.dropdownText == 'Raid Normal', 'recovered availability restores the ordinary caption')
    check(menu.Show(addon, dropdown), 'available Heroic can be opened before the next specialization change')
    for _, row in ipairs(menu.buttons) do
        if row.info and row.info.value == 'raidHeroic' then heroic = row end
    end
    specID = 66 -- API changed before the specialization event reached the popup.
    fire(heroic, 'OnClick')
    check(test.getDB('targetSnapshot') == 'raidNormal', 'stale unavailable click does not write another difficulty')
    check(dropdown.dropdownText == 'Raid Normal (Unavailable)', 'rejected stale click refreshes the saved caption')
end
-- Distinct addon windows share strata; every control in the focused family
-- must clear the other family's highest child, not just its root panel.
for _, forever in ipairs({ false, true }) do
    local restrictedStrata = {}
    local env, addon = fixtures.loadStatsPro('enUS', { forever = forever, bundledFonts = true,
        issecretvalue = function(value) return rawequal(value, restrictedStrata) end,
        isKnownFontFile = function() return true end, statsProArchonTargets = archon.StatsProArchonTargets })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local root = env.StatsProConfigFrame
    local foreign = env.CreateFrame('Frame', nil, env.UIParent)
    local foreignControl = env.CreateFrame('Button', nil, foreign)
    foreignControl:SetFrameLevel(foreign:GetFrameLevel() + 14)
    env.AntraktWindowLayers.Register(foreign)
    env.AntraktWindowLayers.Focus(foreign)
    local function bounds(frame)
        local low, high = frame:GetFrameLevel(), frame:GetFrameLevel()
        for _, child in ipairs({ frame:GetChildren() }) do
            local childLow, childHigh = bounds(child)
            low, high = math.min(low, childLow), math.max(high, childHigh)
        end
        return low, high
    end
    local function checkInFront(front, back, label)
        local low = bounds(front)
        local _, high = bounds(back)
        check(low > high, label)
    end
    checkInFront(foreign, root, 'foreign window owns a coherent band above Settings')
    fire(env.StatsProLanguageDropdown.statsProTrigger, 'OnMouseDown')
    checkInFront(root, foreign, 'clicking a Settings control raises the whole family')
    addon.settingsUI.dropdownMenu.Show(addon, env.StatsProLanguageDropdown)
    check(addon.settingsUI.dropdownMenu.frame:GetFrameLevel() > select(2, bounds(root)),
        'owned language popup remains above every Settings child')
    env.AntraktWindowLayers.Focus(foreign)
    check(not addon.settingsUI.dropdownMenu.frame:IsShown() and not addon.settingsUI.dropdownMenu.catcher:IsShown(),
        'focusing another addon dismisses popup and its screen catcher')
    root:Hide(); root:Show()
    checkInFront(root, foreign, 'reopening Settings raises the full family')
    local rootLevel = root:GetFrameLevel()
    for _ = 1, 100 do
        env.AntraktWindowLayers.Focus(foreign)
        fire(root, 'OnMouseDown')
    end
    check(root:GetFrameLevel() == rootLevel, 'repeated focus compacts levels without unbounded growth')
    addon.settingsUI.fontPicker.Show(addon)
    check(addon.settingsUI.fontPicker.frame:GetFrameStrata() == 'DIALOG', 'font popup shares the family strata')
    env.AntraktWindowLayers.Focus(foreign)
    check(not addon.settingsUI.fontPicker.frame:IsShown() and not addon.settingsUI.fontPicker.catcher:IsShown(),
        'font popup cannot remain above a different focused addon')
    fire(root, 'OnMouseDown')
    local picker = env.ColorPickerFrame
    local oldStrata, oldLevel = picker:GetFrameStrata(), picker:GetFrameLevel()
    local swatch
    for _, frame in ipairs(env.__frames) do if frame.statsProColorKey then swatch = frame; break end end
    fire(assert(swatch), 'OnClick')
    check(picker:IsShown() and picker:GetFrameLevel() > select(2, bounds(root)),
        'owned Blizzard color picker opens above the complete Settings family')
    env.AntraktWindowLayers.Focus(foreign)
    check(not picker:IsShown(), 'other addon focus closes owned color preview')
    check(picker:GetFrameStrata() == oldStrata and picker:GetFrameLevel() == oldLevel,
        'closing owned color picker restores its prior layers')
    local originalStrata = picker.GetFrameStrata
    local rejectLayerRead = false
    picker.GetFrameStrata = function()
        if rejectLayerRead then error('layer read blocked') end
        return restrictedStrata
    end
    fire(swatch, 'OnClick')
    check(picker:IsShown() and picker:GetFrameLevel() == oldLevel,
        'the picker opens on its native layer when its strata is restricted')
    env.__cancelColorPicker()
    check(not picker:IsShown() and originalStrata(picker) == oldStrata and picker:GetFrameLevel() == oldLevel,
        'cancel never writes a restricted layer back to the shared picker')
    rejectLayerRead = true
    fire(swatch, 'OnClick')
    check(picker:IsShown() and picker:GetFrameLevel() == oldLevel,
        'a rejected layer read keeps the native color picker usable')
    env.__cancelColorPicker()
    picker.GetFrameStrata = originalStrata
    fire(swatch, 'OnClick')
    local originalSetStrata = picker.SetFrameStrata
    picker.SetFrameStrata = function() error('layer restoration blocked') end
    env.__cancelColorPicker()
    picker.SetFrameStrata = originalSetStrata
    check(not picker:IsShown() and not swatch.statsProActive and picker:GetFrameLevel() == oldLevel,
        'a rejected strata restore still closes the preview and restores the frame level')
    picker:SetFrameStrata(oldStrata)
    env.ColorPickerFrame = nil
    check(pcall(fire, swatch, 'OnClick'), 'a missing Blizzard picker does not interrupt Settings')
    env.ColorPickerFrame = picker
    env.AntraktWindowLayers.Focus(foreign)
    local focusedLevel = foreign:GetFrameLevel()
    picker:SetupColorPickerAndShow({ swatchFunc = function() end, cancelFunc = function() end })
    check(foreign:GetFrameLevel() == focusedLevel and root:GetFrameLevel() < foreign:GetFrameLevel(),
        'foreign reuse of the shared picker cannot focus StatsPro')
    picker:Hide()
    check(addon.profileUI.ShowSelfTestExport('SPS1:1 layering', 'report'), 'standalone report opens')
    local dialog = addon.profileUI.operationDialog
    check(dialog:IsVisible(), 'standalone report has visible ancestry')
    check(dialog:GetFrameLevel() > env.StatsProProfileOperationBlocker:GetFrameLevel(),
        'standalone report stays above its own blocker')
    addon.profileUI.CloseOperationDialog()
end
for locale, title in pairs({
    enUS = 'Developer page', ruRU = 'Страница разработчика', deDE = 'Entwicklerseite',
    frFR = 'Page du développeur', esES = 'Página del desarrollador', esMX = 'Página del desarrollador',
    itIT = 'Pagina dello sviluppatore', ptBR = 'Página do desenvolvedor', koKR = '개발자 페이지',
    zhCN = '开发者页面', zhTW = '開發者頁面',
}) do
    local env, addon = fixtures.loadStatsPro(locale, { statsProArchonTargets = archon.StatsProArchonTargets })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    fire(env.StatsProKoFiLinkButton, 'OnEnter')
    check(env.GameTooltip.lines[1].left == title, locale .. ' uses a neutral localized destination title')
    check(env.GameTooltip.lines[2].left:find('https://ko-fi.com/antrakt92', 1, true),
        locale .. ' keeps the exact approved destination')
end
do
    local recoveryCaptions = {
        enUS = 'Recover saved settings...',
        enGB = 'Recover saved settings...',
        ruRU = 'Восстановить сохранённые настройки...',
        deDE = 'Gespeicherte Einstellungen wiederherstellen...',
        frFR = 'Récupérer des paramètres enregistrés...',
        esES = 'Recuperar ajustes guardados...',
        esMX = 'Recuperar ajustes guardados...',
        itIT = 'Recupera impostazioni salvate...',
        ptBR = 'Recuperar configurações salvas...',
        koKR = '저장된 설정 복구...',
        zhCN = '恢复已保存的设置...',
        zhTW = '還原已儲存的設定...',
    }
    for locale, expected in pairs(recoveryCaptions) do
        for _, forever in ipairs({ false, true }) do
            local env, addon = fixtures.loadStatsPro(locale, {
                forever = forever, bundledFonts = true, isKnownFontFile = function() return true end,
                unitClassToken = 'MAGE', specIndex = 1, specID = 64,
            })
            env.__fireEvent('PLAYER_ENTERING_WORLD')
            addon:OpenConfigMenu()
            addon.profileUI.OpenManager(true)
            local recovery = env.StatsProProfileRecoverButton
            check(recovery:GetText() == expected, locale .. ' translates the recovery action')
            local noSettings = recovery.statsProTooltipProvider(recovery)
            local englishCaption = locale == 'enUS' or locale == 'enGB'
            check(type(noSettings) == 'string' and (noSettings
                == 'No saved settings are available to recover.') == englishCaption,
                locale .. ' translates the disabled recovery explanation')
            local inUse = addon.profileUI.OperationErrorText('profile-in-use')
            check(type(inUse) == 'string' and (inUse
                == 'These saved settings are now in use. Choose another setup.') == englishCaption,
                locale .. ' translates the stale recovery explanation')
            addon.profileUI.manager:Hide()
            local view = env.StatsProConfigFrame.tabContents[1].quickSetupView
            view.refreshLayout(true, false)
            local blocked = view.disclosure.statsProTooltipProvider(view.disclosure)
            check(type(blocked) == 'string' and (blocked
                == 'Apply or cancel the preview first.') == englishCaption,
                locale .. ' translates the active preview explanation')
        end
    end
end
do
    local combat = false
    local env, addon = fixtures.loadStatsPro('enUS', {
        forever = true, uiParentWidth = 1280, uiParentHeight = 900,
        inCombatLockdown = function() return combat end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    addon.profileUI.OpenManager(true)
    env.__flushTimers(0.1)
    local settings, manager = env.StatsProConfigFrame, addon.profileUI.manager
    local function near(actual, expected)
        return math.abs(actual - expected) < 0.001
    end
    local function setMethod(frame, method, implementation)
        frame[method] = implementation
    end
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    env.UIParent:SetSize(640, 432)
    env.__flushTimers(0.1)
    check(near(settings:GetHeight(), 388.8), 'Settings catches a late viewport height')
    check(near(manager:GetWidth(), 576) and near(manager:GetHeight(), 367.2),
        'Profile Manager catches a late viewport width and height')

    env.__fireEvent('UI_SCALE_CHANGED')
    env.__flushTimers(0)
    env.UIParent:SetSize(800, 500)
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    env.UIParent:SetSize(700, 460)
    combat = true
    env.__flushTimers(0.1)
    check(near(settings:GetHeight(), 414) and near(manager:GetHeight(), 391),
        'new resize replaces stale retry and refreshes shown Settings during combat')

    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    manager:Hide()
    settings:Hide()
    env.UIParent:SetSize(680, 420)
    env.__flushTimers(0.1)
    check(near(settings:GetHeight(), 414) and near(manager:GetHeight(), 391),
        'settled viewport retry leaves closed windows alone')
    combat = false
    addon:OpenConfigMenu()
    addon.profileUI.OpenManager(true)
    check(near(settings:GetHeight(), 378) and near(manager:GetHeight(), 357),
        'reopening uses current dimensions after a skipped closed-window retry')

    local readHeight = addon.settingsDesign.ReadUIParentHeight
    local reads = 0
    addon.settingsDesign.ReadUIParentHeight = function()
        reads = reads + 1
        if reads == 1 then return nil end
        return readHeight()
    end
    env.UIParent:SetSize(720, 480)
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    addon.settingsDesign.ReadUIParentHeight = readHeight
    check(near(settings:GetHeight(), 378) and near(manager:GetHeight(), 408),
        'an unavailable Settings sample cannot block a good manager sample')
    env.__flushTimers(0.1)
    check(near(settings:GetHeight(), 432),
        'Settings retries a missed viewport sample')

    local settingsSize = settings.SetSize
    setMethod(settings, 'SetSize', function()
        setMethod(settings, 'SetSize', settingsSize)
        error('native Settings resize failure')
    end)
    env.UIParent:SetSize(760, 490)
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    check(not addon.settingsUI.context.restoringScroll and near(manager:GetHeight(), 416.5),
        'failed Settings SetSize restores scroll guard and leaves manager responsive')
    env.__flushTimers(0.1)
    check(near(settings:GetHeight(), 441), 'Settings recovers from a one-shot native resize failure')

    local managerSize = manager.SetSize
    local managerAttempts = 0
    manager.SetSize = function()
        managerAttempts = managerAttempts + 1
        error('persistent native manager resize failure')
    end
    env.UIParent:SetSize(780, 520)
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    env.__flushTimers(1)
    env.__flushTimers(1)
    check(managerAttempts == 2 and near(settings:GetHeight(), 468),
        'manager failures are bounded and do not undo Settings sizing')
    manager.SetSize = managerSize
    env.__fireEvent('UI_SCALE_CHANGED')
    env.__flushTimers(0.1)
    check(near(manager:GetHeight(), 440), 'a new event can recover after the manager retry budget')

    local refreshScroll = addon.settingsUI.RefreshActiveScroll
    local partialRefreshes = 0
    addon.settingsUI.RefreshActiveScroll = function()
        partialRefreshes = partialRefreshes + 1
        return refreshScroll()
    end
    setMethod(settings, 'SetSize', function(self, ...)
        setMethod(settings, 'SetSize', settingsSize)
        settingsSize(self, ...)
        error('native Settings resize partially applied')
    end)
    env.UIParent:SetSize(790, 510)
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    check(near(settings:GetHeight(), 459) and not addon.settingsUI.context.restoringScroll,
        'partially applied native resize restores the original scroll guard')
    env.__flushTimers(0.1)
    check(partialRefreshes == 1, 'partially applied resize still refreshes scroll after matching dimensions')
    addon.settingsUI.RefreshActiveScroll = refreshScroll

    local scrollFrame = addon.settingsUI.context.scrollFrame
    local setScroll = scrollFrame.SetVerticalScroll
    local scrollAttempts = 0
    setMethod(scrollFrame, 'SetVerticalScroll', function(self, ...)
        scrollAttempts = scrollAttempts + 1
        if scrollAttempts == 1 then error('native scroll refresh failure') end
        return setScroll(self, ...)
    end)
    env.UIParent:SetSize(800, 475)
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    check(not addon.settingsUI.context.restoringScroll and near(settings:GetHeight(), 427.5),
        'failed scroll refresh keeps the new geometry and restores the guard')
    env.__flushTimers(0.1)
    check(scrollAttempts == 2 and not addon.settingsUI.context.restoringScroll,
        'scroll refresh retries when geometry already applied')

    local navigation = addon.settingsUI.context
    settings.SwitchToTab(1)
    setScroll(scrollFrame, 230)
    addon.settingsUI.SaveActiveScroll()
    local failFirstScroll = true
    setMethod(scrollFrame, 'SetVerticalScroll', function(self, ...)
        if failFirstScroll then
            failFirstScroll = false
            error('first native scroll refresh fails after clamp')
        end
        return setScroll(self, ...)
    end)
    setMethod(settings, 'SetSize', function(self, ...)
        setMethod(settings, 'SetSize', settingsSize)
        settingsSize(self, ...)
        setScroll(scrollFrame, 0)
    end)
    env.UIParent:SetSize(810, 485)
    env.__fireEvent('DISPLAY_SIZE_CHANGED')
    env.__flushTimers(0)
    settings.SwitchToTab(2)
    settings.SwitchToTab(1)
    env.__flushTimers(0.1)
    check(near(scrollFrame:GetVerticalScroll(), 230) and near(navigation.scrollOffsets[1], 230),
        'tab switching cannot discard the saved offset after a failed resize refresh')
end
for _, locale in ipairs({ 'enUS', 'deDE', 'ruRU' }) do
    local env, addon = fixtures.loadStatsPro(locale, {
        forever = true, uiParentWidth = 640, uiParentHeight = 432,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local control = env.StatsProForeverManaRegenMP5
    fire(control, 'OnEnter')
    local title, detail = env.GameTooltip.lines[1], env.GameTooltip.lines[2]
    local localized = addon.forever.Translate(addon.forever.manaRegenTooltip, locale)
        or addon.forever.manaRegenTooltip
    check(title.left == addon.forever.Translate('Mana Regen / 5 sec', locale),
        locale .. ' keeps the mana regeneration tooltip title')
    check(detail.left:find(localized, 1, true) == 1 and detail.wrapText == true,
        locale .. ' wraps adaptive mana regeneration help without dropping text')
    fire(control, 'OnLeave')
    check(not env.GameTooltip:IsShown(), locale .. ' dismisses the mana regeneration tooltip')
end
for _, forever in ipairs({ false, true }) do
    local playerName, realm = 'Охотник', '服务器'
    local fontName, fontPath = 'Шрифт 體', 'Interface\\AddOns\\Media\\Mixed.ttf'
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever,
        statsProDB = { font = fontPath },
        lsmFonts = { { name = fontName, path = fontPath } },
        unitGUID = function() return 'Player-1-MIXED-SCRIPT' end,
        unitFullName = function() return playerName, realm end,
        getSpecialization = function() return 1 end,
        specID = 73,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    addon.profileUI.OpenManager(true)
    local baseline = addon.sharedFonts.baseline.path
    local header = env.StatsProActiveProfileButton.statsProText
    local currentRow = addon.profileUI.managerRows[1]
    local row = currentRow.text
    local manage = env.StatsProManageProfilesButton.statsProText
    for _, region in ipairs({ header, row }) do
        check(region:GetText():find(playerName .. '-' .. realm, 1, true), 'profile text keeps mixed-script names')
        check(region:GetFont() == baseline, 'names use a bundled font in English Settings')
    end
    check(manage:GetFont() ~= baseline, 'ordinary Settings controls keep the English UI face')
    local function mismatches()
        return tonumber(addon.fontRuntime.ConfigFontDiagnostic():match('mismatched=(%d+)'))
    end
    check(mismatches() == 0, 'dedicated name fonts do not count as diagnostic mismatches')
    local base = manage:GetFont()
    local preview = 'Fonts\\ARIALN.TTF'
    check(test.applyConfigFont(base, false, preview), 'Settings font preview can apply')
    check(manage:GetFont() == preview and header:GetFont() == baseline and row:GetFont() == baseline,
        'font preview keeps mixed-script names readable')
    check(mismatches() == 0, 'diagnostics accept different effective faces during preview')
    local rowFont, rowSize, rowFlags = row:GetFont()
    row:SetFont(preview, rowSize, rowFlags)
    check(mismatches() == 1, 'diagnostics still detect a name region using the wrong font')
    row:SetFont(rowFont, rowSize, rowFlags)
    check(addon.fontRuntime.ApplyCommittedConfigFont('enUS'), 'Settings fonts can be reapplied')
    check(header:GetFont() == baseline and row:GetFont() == baseline,
        'font refresh keeps Cyrillic-capable faces for names')
    row:SetWidth(40)
    row.GetStringWidth = function() error('must not measure by changing the width') end
    local nameWidthWrites = 0
    local originalSetWidth = row.SetWidth
    row.SetWidth = function(self, width)
        nameWidthWrites = nameWidthWrites + 1
        return originalSetWidth(self, width)
    end
    fire(currentRow, 'OnEnter')
    check(env.GameTooltip:IsShown() and env.GameTooltip.lines[1].left == row:GetText(),
        'hover shows the full clipped character name')
    check(nameWidthWrites == 0, 'measuring an anchored name does not change its layout')
    fire(currentRow, 'OnLeave')
    addon.profileUI.HideManager()
    local picker = addon.settingsUI.fontPicker
    picker.Show(addon)
    local fontRow
    for _, button in ipairs(picker.buttons) do
        if button.fontName == fontName then fontRow = button; break end
    end
    check(fontRow and fontRow.text:GetText() == fontName and fontRow.text:GetFont() == baseline,
        'catalogue renders third-party names written in multiple scripts')
    local caption = env.StatsProFontDropdownText
    check(caption:GetText() == fontName and caption:GetFont() == baseline,
        'collapsed Font field renders the selected name with the same coverage')
end
local gearLabels = {
    enUS = { 'Durability', 'Repair', 'D', 'R' },
    ruRU = { 'Прочность', 'Ремонт', 'Проч.', 'Рем.' },
    deDE = { 'Haltbarkeit', 'Reparatur', 'Haltb.', 'Repar.' },
    frFR = { 'Durabilité', 'Réparation', 'Durab.', 'Rép.' },
    esES = { 'Durabilidad', 'Reparación', 'Durab.', 'Rep.' },
    esMX = { 'Durabilidad', 'Reparación', 'Durab.', 'Rep.' },
    itIT = { 'Durata', 'Riparazione', 'Dur.', 'Rip.' },
    ptBR = { 'Durabilidade', 'Reparo', 'Durab.', 'Rep.' },
    koKR = { '내구도', '수리', '내구', '수리' },
    zhCN = { '耐久', '修理', '耐久', '修理' },
    zhTW = { '耐久', '修理', '耐久', '修理' },
}
local sharedStatLabels = {}
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro('ruRU', {
        forever = forever, unitGUID = function() return 'Player-RussianGearLabels' end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    env.StatsProDB.account.forceLocale = 'enUS'
    test.cacheSettings()
    if forever then addon:OpenConfigMenu() end
    for locale, labels in pairs(gearLabels) do
        env.StatsProDB.account.forceLocale = locale
        test.cacheSettings()
        check(test.getStyledLabelText('Durability', 'full') == labels[1] .. ':'
            and test.getStyledLabelText('Repair', 'full') == labels[2] .. ':', locale .. ' full gear labels')
        check(test.getStyledLabelText('Durability', 'short') == labels[3] .. ':'
            and test.getStyledLabelText('Repair', 'short') == labels[4] .. ':', locale .. ' short gear labels')
        check(test.getStyledLabelText(addon.hudLayout.ids.showItemLevel, 'full')
            == test.getStyledLabelText('ItemLevel', 'full'), locale .. ' hidden-label grid can localize Item Level')
        for _, key in ipairs({ 'Strength', 'Agility', 'Stamina', 'Intellect', 'Armor', 'Dodge', 'Parry', 'Block', 'ItemLevel', 'Speed' }) do
            local id = locale .. ':' .. key
            local input = forever and key == 'Speed' and 'Movement Speed' or key
            local full = test.getStyledLabelText(input, 'full')
            if forever then
                local expected = key == 'Speed' and locale == 'enUS' and 'Movement Speed:' or sharedStatLabels[id]
                check(full == expected, id .. ' uses the same localized label on both clients')
            else
                sharedStatLabels[id] = full
            end
        end
        if forever then
            addon.profileRuntime.RefreshConfigControls()
            local caption = env.StatsProForeverHealthRegenText
            check(caption:GetText() == addon.forever.Translate('Health Regen / sec', locale)
                and caption:GetWidth() >= caption:GetUnboundedStringWidth(), locale .. ' HP regeneration fits in Settings')
            local hp5 = env.StatsProForeverHealthRegenHP5Text
            check(hp5:GetText() == addon.forever.Translate('Health Regen / 5 sec', locale)
                and hp5:GetWidth() >= hp5:GetUnboundedStringWidth(), locale .. ' HP5 fits in Settings')
        end
    end
    if forever then
        env.StatsProDB.account.forceLocale = 'ruRU'
        test.cacheSettings()
        local health = env.StatsProForeverHealthRegen
        check(health.points[1][3] > env.StatsProForeverMovementSpeed.points[1][3],
            'HP regeneration has its own row above movement speed')
        check(test.getStyledLabelText('Health Regen / sec', 'short') == 'Здор/с:', 'short HP regeneration stays explicit')
        check(test.getStyledLabelText('Health Regen / 5 sec', 'short') == 'Здор/5с:', 'short HP5 stays explicit')
    end
end
do
    local rating, haste, versFlat = 490, 23.5, 0.75
    local restricted = {}
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        issecretvalue = function(value) return rawequal(value, restricted) end,
        getCombatRating = function() return rating end,
        getHaste = function() return haste end,
        getCombatRatingBonus = function() return 8.25 end,
        getVersatilityBonus = function() return versFlat end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local names = {
        "MainStat", "Stamina", "Crit", "Haste", "Mastery", "Vers",
        "Leech", "Avoidance", "Speed", "Dodge", "Parry", "Block", "Armor", "Stagger",
    }
    local labelTargets = {}
    for _, frame in ipairs(env.__frames) do
        if frame.allPointsTarget and frame.hooks.OnEnter then
            labelTargets[frame.allPointsTarget] = frame
        end
    end
    local english = {}
    for _, locale in ipairs({ "enUS", "enGB", "ruRU", "deDE", "frFR", "esES",
        "esMX", "itIT", "ptBR", "koKR", "zhCN", "zhTW" }) do
        env.StatsProDB.account.forceLocale = locale
        test.cacheSettings()
        addon.profileRuntime.RefreshConfigControls()
        for _, name in ipairs(names) do
            local control = env["StatsPro" .. name .. "Check"]
            env.GameTooltip:Hide()
            for _, handler in ipairs(control.hooks.OnEnter or {}) do handler(control) end
            local detail = env.GameTooltip.lines[2]
            check(env.GameTooltip:IsShown() and detail and detail.left ~= "",
                locale .. " " .. name .. " shows a stat description on hover")
            if name ~= "MainStat" then
                local key = name == "Vers" and "showVersatility" or "show" .. name
                local stat = test.getStyledLabelText(addon.hudLayout.ids[key], "full"):sub(1, -2)
                check(control.statsProText:GetText() == stat,
                    locale .. " " .. name .. " uses the HUD name in Settings")
                if control:IsEnabled() then
                    check(env.GameTooltip.lines[1].left == stat,
                        locale .. " " .. name .. " uses the HUD name in its settings tooltip")
                end
            end
            local label = labelTargets[control.statsProText]
            check(label and label.mouseMotionEnabled and not label.mouseEnabled,
                name .. " has a hover-only target over its visible label")
            for _, handler in ipairs(control.hooks.OnLeave or {}) do handler(control) end
            for _, handler in ipairs(label.hooks.OnEnter) do handler(label) end
            check(env.GameTooltip:GetOwner() == label and env.GameTooltip.lines[2].left == detail.left,
                locale .. " " .. name .. " shows the same description over the label")
            if locale == "enUS" then
                english[name] = detail.left
            elseif locale ~= "enGB" then
                check(detail.left ~= english[name], locale .. " " .. name .. " description is localized")
            end
            for _, handler in ipairs(label.hooks.OnLeave) do handler(label) end
            check(not env.GameTooltip:IsShown(), name .. " hides its tooltip when the pointer leaves")
        end
    end
    env.StatsProDB.account.forceLocale = "enUS"
    test.cacheSettings()
    local offensive = env.StatsProOffensiveCheck
    offensive:SetChecked(false)
    offensive.scripts.OnClick(offensive)
    local title, detail = env.StatsProMasteryCheck.statsProTooltipProvider()
    check(title == "Requires Show Offensive Stats." and detail == english.Mastery,
        "a disabled Retail stat shows the reason and still explains the stat")

    for _, handler in ipairs(env.StatsProHasteCheck.hooks.OnEnter) do handler(env.StatsProHasteCheck) end
    check(env.GameTooltip.lines[3].right == "490 | 23.50%", "Retail Haste shows its current rating and percentage")
    for _, handler in ipairs(env.StatsProVersCheck.hooks.OnEnter) do handler(env.StatsProVersCheck) end
    check(env.GameTooltip.lines[3].right == "490 | 9.00%", "Retail Versatility includes both percentage components")
    versFlat = restricted
    for _, handler in ipairs(env.StatsProVersCheck.hooks.OnEnter) do handler(env.StatsProVersCheck) end
    check(env.GameTooltip.lines[3].right == "490", "a partial Versatility percentage is never shown as the total")
    rating, haste = restricted, restricted
    for _, handler in ipairs(env.StatsProHasteCheck.hooks.OnEnter) do handler(env.StatsProHasteCheck) end
    check(#env.GameTooltip.lines == 2, "restricted Retail readings leave the description available")
end

do
    local agility = 149
    local restricted = {}
    local env, addon = fixtures.loadStatsPro("enUS", {
        forever = true,
        issecretvalue = function(value) return rawequal(value, restricted) end,
        foreverAPIs = {
            UnitStat = function(_, index) return 20, index == 2 and agility or 20 end,
            GetAttackPowerForStat = function(_, value) return value end,
            GetRangedAttackPowerForStat = function(_, value) return value * 2 end,
            HasSPEffectsAttackPower = function() return false end,
            GetOverrideAPBySpellPower = function() return 0 end,
            UnitAttackPower = function() return 175, 0, 0 end,
            UnitRangedAttackPower = function() return 350, 0, 0 end,
            GetCritChanceFromStat = function() return 0.0441 end,
            GetDodgeChanceFromAttribute = function() return 0.0882 end,
            GetRangedHaste = function() return 11, 7 end,
            GetAverageItemLevel = function() return 30, 27 end,
        },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local function hover(control)
        for _, frame in ipairs(env.__frames) do
            if frame.allPointsTarget == control.statsProText and frame.hooks.OnEnter then
                for _, handler in ipairs(frame.hooks.OnEnter) do handler(frame) end
                return env.GameTooltip.lines
            end
        end
        error("No stat label hover target")
    end
    local lines = hover(env.StatsProForeverAgility)
    check(lines[3].left == "Current:" and lines[3].right == "149", "Forever reads effective Agility")
    check(lines[4].left == "Melee attack power" and lines[4].right == "149"
        and lines[5].left == "   Per point" and lines[5].right == "1"
        and lines[6].left == "Ranged attack power" and lines[6].right == "298"
        and lines[7].left == "   Per point" and lines[7].right == "2",
        "Forever Settings shows confirmed attack power and per-point contributions")
    local values = {}
    for _, line in ipairs(lines) do values[line.left] = line.right end
    check(values["Physical Crit from Agility"] == "4.41%" and values["Dodge from Agility"] == "8.82%",
        "Forever Settings shows confirmed crit and dodge contributions")
    agility = 160
    check(hover(env.StatsProForeverAgility)[3].right == "160", "reopening samples the changed stat")
    agility = restricted
    check(#hover(env.StatsProForeverAgility) == 2, "restricted Agility leaves only the explanation")

    lines = hover(env.StatsProForeverRangedHaste)
    check(lines[3].right == "18.00%" and lines[4].left == "Base Ranged Haste"
        and lines[4].right == "11.00%" and lines[5].right == "7.00%",
        "Forever uses the same ranged haste breakdown as the HUD")
    lines = hover(env.StatsProItemLevelCheck)
    check(lines[2].left == "Equipped Item Level" and lines[2].right == "27"
        and lines[3].left == "Overall Item Level" and lines[3].right == "30",
        "Forever lists equipped and overall item levels separately")
end

for _, forever in ipairs({ false, true }) do
    local x, y, combat, time = 200, 190, false, 0
    local haste, hasteRating = 0, 0
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever,
        statsProDB = { point = "TOPRIGHT", relativePoint = "TOPRIGHT", xOfs = -160, yOfs = -100 },
        inCombatLockdown = function() return combat end,
        getCursorPosition = function() return x, y end,
        getTime = function() return time end,
        getHaste = function() return haste end,
        getCombatRating = function() return hasteRating end,
        getAverageItemLevel = function() return 30, 28 end,
        foreverAPIs = { UnitStat = function(_, id) return 20, 20 + id end },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.isVisible, db.showStamina, db.showItemLevel = true, true, true
    db.showOffensive, db.showDefensive, db.showTertiary = false, false, false
    db.showMainStat, db.showRepairCost, db.showDurability = false, false, false
    db.displayMode, db.labelStyle = "flat", "full"
    if forever then
        db.showStrength, db.showAgility, db.showIntellect, db.showSpirit = false, false, false, false
    end
    test.cacheSettings()
    addon.itemLevelRuntime.MarkDirty()
    check(addon:RunUpdateStatsSafe(), "HUD snapshot is available before opening Layout")
    -- Real font strings measure the visible columns without counting color escapes.
    -- Use the same representative widths for the HUD and its editor measurement panel.
    local widths = { 100, 65, 120, 54, 100 }
    for index, key in ipairs({ "label", "rating", "value", "repairLabel", "repair" }) do
        test.setPanelMeasurementOverride("main", key, widths[index])
    end
    local function mockCellWidth(region)
        region.GetUnboundedStringWidth = function(self)
            local plain = (self:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            return #plain * 7
        end
    end
    local createFrame = env.CreateFrame
    local previewLabel, hiddenCaptionSample
    local editorCaptions = {}
    env.CreateFrame = function(frameType, name, ...)
        local frame = createFrame(frameType, name, ...)
        if name == "StatsProLayoutEditor" then
            local makeText = frame.CreateFontString
            frame.CreateFontString = function(owner, regionName, ...)
                local region = makeText(owner, regionName, ...)
                if regionName == "StatsProLayoutEditorHiddenCaptionProbe" then
                    hiddenCaptionSample = region
                    mockCellWidth(region)
                end
                return region
            end
        elseif name == "StatsProLayoutEditorGrid" then
            local makeText = frame.CreateFontString
            frame.CreateFontString = function(owner, ...)
                local region = makeText(owner, ...)
                editorCaptions[#editorCaptions + 1] = region
                return region
            end
        elseif name == "StatsProLayoutHUDPreview" then
            local measure, index = frame.CreateFontString, 0
            frame.CreateFontString = function(owner, ...)
                local region = measure(owner, ...)
                index = index + 1
                region.statsProWidthOverride = widths[index]
                if index == 1 then previewLabel = region end
                if index == 6 then mockCellWidth(region) end
                return region
            end
        end
        return frame
    end
    addon:OpenConfigMenu()
    addon.settingsUI.context.switchToTab(2)
    local grid = env.StatsProLayoutEditorGrid
    local outer = addon.settingsUI.context.scrollFrame
    local footer = env.StatsProLayoutActions
    local geometry = addon.settingsDesign.tokens.geometry
    local modeField = env.StatsProDisplayModeDropdown
    local summary = modeField.statsProModeSummary
    local alignButton, previewButton = env.StatsProLayoutEditoralignLeft, env.StatsProLayoutEditorpreview
    check(modeField.dropdownWidth == geometry.layoutModeWidth
        and env.StatsProLayoutSetup:GetHeight() == 33
        and select(2, summary:GetPoint()) == modeField.statsProTrigger
        and select(3, summary:GetPoint()) == "RIGHT", "display mode and its description share one compact row")
    check(select(3, alignButton:GetPoint()) == select(3, previewButton:GetPoint())
        and select(3, grid:GetPoint()) == -60, "alignment and preview share one row above the grid")
    local function bottomInset() return outer.points[2][3] end
    check(footer:IsVisible() and footer:GetParent() == addon.settingsUI.frame
        and env.StatsProLayoutEditorapply:GetParent() == footer
        and env.StatsProLayoutEditorcancel:GetParent() == footer
        and bottomInset() == geometry.scrollBottom + footer:GetHeight(),
        "Layout actions stay outside the scroll child and reserve their own space")
    addon.settingsUI.context.switchToTab(3)
    check(not footer:IsVisible() and bottomInset() == geometry.scrollBottom,
        "Appearance reclaims the Layout footer space")
    addon.settingsUI.context.switchToTab(2)
    check(footer:IsVisible() and bottomInset() == geometry.scrollBottom + footer:GetHeight(),
        "returning to Layout restores the fixed action bar")
    outer.GetTop = function() return 200 end
    grid.GetEffectiveScale = function() return 1 end
    grid.GetLeft = function() return 0 end
    grid.GetTop = function() return 200 end
    addon.hudLayout.RefreshPreview()
    local model = addon.hudLayout
    local untouched = assert(model.Decode(""))
    local twoRows = { { id = "showStamina" }, { id = "showItemLevel" } }
    check(not model.MoveRow(untouched, twoRows, "showStamina", "showItemLevel", false)
        and #untouched.order == 0, "dropping into the original position keeps the layout clean")
    local first, second = env.StatsProLayoutEditorRow1, env.StatsProLayoutEditorRow2
    local firstLabel = env.StatsProLayoutEditorRow1L.region
    local firstRating = env.StatsProLayoutEditorRow1R.region
    local firstValue = env.StatsProLayoutEditorRow1V.region
    check(first and second and first.rowID == "showStamina" and second.rowID == "showItemLevel",
        tostring(forever) .. ": grid order is " .. tostring(first and first.rowID) .. ", " .. tostring(second and second.rowID))
    local function mouseDown(control) control:GetScript("OnMouseDown")(control, "LeftButton") end
    local function mouseUp(control) control:GetScript("OnMouseUp")(control, "LeftButton") end
    local function beginDrag(control)
        mouseDown(control)
        fire(control, "OnDragStart")
    end
    local editor = env.StatsProLayoutEditor
    local valueHandle = env.StatsProLayoutEditorRow1V
    for _, held in ipairs({ valueHandle, first }) do
        mouseDown(held)
        db.showStamina = false
        test.cacheSettings()
        check(addon:RunUpdateStatsSafe() and held.rowID == "showItemLevel",
            "live HUD refresh reuses a held handle after its stat disappears")
        fire(held, "OnDragStart")
        check(not editor:GetScript("OnUpdate"), "a stale press cannot start a drag on the replacement stat")
        mouseUp(held)
        db.showStamina = true
        test.cacheSettings()
        check(addon:RunUpdateStatsSafe(), "restore original HUD rows")
    end
    for _, held in ipairs({ valueHandle, second }) do
        beginDrag(held)
        local update = editor:GetScript("OnUpdate")
        check(update and addon:RunUpdateStatsSafe() and editor:GetScript("OnUpdate") == update,
            "a live update with the same rows keeps the active drag")
        db.showStamina = false
        test.cacheSettings()
        check(addon:RunUpdateStatsSafe() and not editor:GetScript("OnUpdate")
            and first.rowID == "showItemLevel" and not second:IsVisible(),
            "an active drag stops when its source or drop target disappears")
        fire(held, "OnDragStop")
        mouseUp(held)
        check(not env.StatsProLayoutEditorapply:IsEnabled(),
            "releasing after a live grid change leaves the draft unchanged")
        db.showStamina = true
        test.cacheSettings()
        check(addon:RunUpdateStatsSafe(), "restore original HUD rows")
    end
    if not forever then
        local oldHaste, oldOffensive = db.showHaste, db.showOffensive
        db.showHaste, db.showOffensive = true, true
        haste, hasteRating = 12.5, 100
        test.cacheSettings()
        check(addon:RunUpdateStatsSafe(), "show a rated Haste row")
        local row, rating, percent
        for index = 1, 10 do
            local name = "StatsProLayoutEditorRow" .. index
            local candidate = env[name]
            if candidate and candidate.rowID == "showHaste" then
                row, rating, percent = candidate, env[name .. "R"], env[name .. "V"]
                break
            end
        end
        check(row and rating:IsShown() and percent:IsShown(), "Haste starts with both numeric handles")
        beginDrag(percent)
        local update = editor:GetScript("OnUpdate")
        haste = 25.5
        check(update and addon:RunUpdateStatsSafe() and editor:GetScript("OnUpdate") == update,
            "a changed Haste value with the same cells keeps the drag")
        haste = nil
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
        check(addon:RunUpdateStatsSafe() and not editor:GetScript("OnUpdate")
            and row.rowID == "showHaste" and rating:IsShown() and not percent:IsShown(),
            "losing the percentage handle cancels the drag without hiding the Haste row")
        mouseUp(percent)
        fire(percent, "OnDragStop")
        check(not env.StatsProLayoutEditorapply:IsEnabled(), "losing a percentage does not edit the draft")
        haste = 18
        check(addon:RunUpdateStatsSafe() and percent:IsShown(), "live Haste restores the percentage handle")
        db.showHaste, db.showOffensive = oldHaste, oldOffensive
        haste, hasteRating = 0, 0
        test.cacheSettings()
        check(addon:RunUpdateStatsSafe(), "restore original HUD rows")
    end
    local labelHandle = env.StatsProLayoutEditorRow1L
    mouseDown(labelHandle)
    db.labelStyle = "hidden"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe() and not labelHandle:IsVisible(), "hiding labels retires the held cell")
    fire(labelHandle, "OnDragStart")
    check(not editor:GetScript("OnUpdate"), "a hidden cell cannot start dragging")
    mouseUp(labelHandle)
    db.labelStyle = "full"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "restore full labels")
    beginDrag(labelHandle)
    check(editor:GetScript("OnUpdate"), "the label can start an active drag")
    db.labelStyle = "hidden"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe() and not editor:GetScript("OnUpdate") and not labelHandle:IsVisible(),
        "hiding labels cancels an active drag without changing the visible row order")
    mouseUp(labelHandle)
    db.labelStyle = "full"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "restore full labels after the canceled gesture")
    local function labelLeft()
        local point, parent, relativePoint, x = firstLabel:GetPoint()
        check(parent == first and relativePoint == "LEFT", "label uses the row as its position reference")
        return point == "RIGHT" and x - firstLabel:GetWidth() or x
    end
    local rightX = labelLeft()
    local alignLeft, alignRight = env.StatsProLayoutEditoralignLeft, env.StatsProLayoutEditoralignRight
    check(alignRight.statsProButtonRole == "primary", "the current label alignment is highlighted")
    for index, button in ipairs({ alignLeft, env.StatsProLayoutEditoralignCenter, alignRight }) do
        local surface, caption = button.statsProButtonSurface, button.statsProText
        local label = ({ "Left", "Center", "Right" })[index]
        local anchor, relative = caption:GetPoint()
        check(not button.fontString and anchor == "CENTER" and relative == button
            and caption:GetWidth() < button:GetWidth(), "alignment text owns a separate centered region")
        button:SetText("")
        check(caption:GetText() == label, "native button text state cannot clear the alignment caption")
        check(surface and surface.allPointsTarget == button and #surface.statsProBorders == 4,
            "alignment background and four borders span the button")
        fire(button, "OnEnter")
        check(surface.statsProColorRole == "hover", "alignment hover recolors its anchored fill")
        fire(button, "OnLeave")
        check(surface.statsProColorRole == "raised" and caption:GetText() == label,
            "leaving restores the full background and preserves the caption")
    end
    fire(env.StatsProLayoutEditoralignCenter, "OnClick")
    check(firstLabel.justifyH == "CENTER" and select(1, firstLabel:GetPoint()) == "CENTER",
        "Center places labels in the middle of their own column")
    check(env.StatsProLayoutEditorRow1L.hitLeft <= 68, "a narrow HUD starts near the editor grip")
    check(grid:GetWidth() < grid:GetParent():GetWidth() - 80 and grid:GetWidth() == first:GetWidth(),
        "the grid and its rows end near the compact HUD content")
    fire(alignLeft, "OnClick")
    check(firstLabel.justifyH == "LEFT" and alignLeft.statsProButtonRole == "primary",
        "Left aligns the labels and highlights the active button")
    fire(alignRight, "OnClick")
    check(firstLabel.justifyH == "RIGHT" and alignRight.statsProButtonRole == "primary",
        "Right restores the other alignment")
    local function clickCell(handle)
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        handle:GetScript("OnMouseUp")(handle, "LeftButton")
    end
    local center = env.StatsProLayoutEditoralignCenter
    check(not env.StatsProLayoutEditoralignColumn, "the current column caption has no separate button")
    local startWidth = grid:GetWidth()
    local firstValueCell = env.StatsProLayoutEditorRow1V
    local left = firstValueCell.hitLeft
    clickCell(firstValueCell)
    fire(center, "OnClick")
    local middle = firstValueCell.hitLeft
    check(firstValue.justifyH == "CENTER" and middle > left and firstLabel.justifyH == "RIGHT",
        "clicking a value makes Center move its text independently of captions")
    fire(alignRight, "OnClick")
    check(firstValueCell.hitLeft > middle and grid:GetWidth() == startWidth,
        "Right moves the number inside the same grid width")
    fire(alignLeft, "OnClick")
    check(firstValueCell.hitLeft == left and grid:GetWidth() == startWidth,
        "Left restores the original numeric position inside the same frame")
    if not forever then
        clickCell(env.StatsProLayoutEditorRow2R)
        fire(center, "OnClick")
        check(env.StatsProLayoutEditorRow2R.region.justifyH == "CENTER" and firstValue.justifyH == "LEFT",
            "Retail rating and percentage can use separate alignments")
    end
    clickCell(firstValueCell)
    fire(center, "OnClick")
    check((db.hudLayout or "") == "", "alignment edits stay in the draft until Apply")
    local outerWheel, forwarded = outer:GetScript("OnMouseWheel"), 0
    outer:SetScript("OnMouseWheel", function(frame, delta)
        check(frame == outer, "wheel is dispatched to the Settings scroll frame")
        forwarded = forwarded + delta
        frame:SetVerticalScroll(frame:GetVerticalScroll() - delta * 20)
    end)
    check(not env.StatsProLayoutEditorScroll and not env.StatsProLayoutEditorScrollBar,
        "the editor has no nested scroller")
    local originalScroll = outer:GetVerticalScroll()
    for _, control in ipairs({ grid, first, editor, env.StatsProLayoutEditorRow1V,
        env.StatsProLayoutEditorrowGap, env.StatsProLayoutEditorpreview, env.StatsProLayoutEditorapply }) do
        check(control.mouseWheelEnabled, "wheel is available over the grid and its controls")
        control:GetScript("OnMouseWheel")(control, -1)
    end
    check(forwarded == -7 and outer:GetVerticalScroll() == originalScroll + 140,
        "wheel always moves the whole tab")
    outer:SetScript("OnMouseWheel", nil)
    local outerRange = originalScroll + 170
    outer.GetVerticalScrollRange = function() return outerRange end
    first:GetScript("OnMouseWheel")(first, -1)
    check(outer:GetVerticalScroll() == originalScroll + 170,
        "without a template wheel handler, routing clamps to the outer scroll range")
    outer:SetVerticalScroll(originalScroll)
    outer:SetScript("OnMouseWheel", outerWheel)
    check(grid:GetHeight() == 2 * math.max(22, math.min(22, db.fontSize) + 6),
        "a short list only occupies the height of its rows")
    local function dragCell(handle, dx, dy, snappedX, snappedY)
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        fire(handle, "OnDragStart")
        local _, _, _, x0, y0 = handle.region:GetPoint()
        local width = grid:GetWidth()
        x, y = x + dx, y - dy
        editor:GetScript("OnUpdate")(editor)
        local _, _, _, x1, y1 = handle.region:GetPoint()
        check(grid:GetWidth() == width, "the grid does not resize while dragging")
        if snappedX then
            check(x1 == x0 + snappedX and y1 == y0 - snappedY, string.format("%s.%s snapped by %g,%g, expected %g,%g",
                handle.rowID, handle.key, x1 - x0, y0 - y1, snappedX, snappedY))
        end
        handle:GetScript("OnMouseUp")(handle, "LeftButton")
        fire(handle, "OnDragStop")
        check(not editor:GetScript("OnUpdate"), "both release events leave the editor ready for the next drag")
        return x1 - x0
    end
    local ratingCell = env.StatsProLayoutEditorRow2R
    local valueCell = env.StatsProLayoutEditorRow1V
    local labelCell = env.StatsProLayoutEditorRow1L
    addon.hudLayout.RefreshPreview()
    check(ratingCell:IsShown() == not forever and valueCell:IsShown() and labelCell:IsShown(),
        "only populated cells can be grabbed")
    local function xOffset(region) return select(4, region:GetPoint()) end
    clickCell(labelCell)
    fire(center, "OnClick")
    local labelBefore, ratingBefore, valueBefore = xOffset(firstLabel), xOffset(firstRating), xOffset(firstValue)
    if not forever then
        dragCell(ratingCell, -72, -6, 0, 0)
        check(xOffset(firstRating) == ratingBefore and xOffset(firstValue) == valueBefore,
            "the editor rejects a rating that would cover its HUD label")
    end
    dragCell(valueCell, 18, 6, 16, 0)
    check(xOffset(firstValue) == valueBefore + 16 and xOffset(firstLabel) == labelBefore,
        "moving a percentage or a Forever value leaves its label in place")
    -- Use the room inside the label column for a second independent move.
    dragCell(labelCell, 12, 0, 16, 0)
    check(xOffset(firstLabel) == labelBefore + 16 and xOffset(firstValue) == valueBefore + 16,
        "moving a label leaves its value at its independently saved position")
    check((db.hudLayout or "") == "", "cell movements edit a draft until Apply")
    x, y = 5, 190
    local before = test.panelVisualState()
    beginDrag(second)
    local marker = env.StatsProLayoutEditorDropMarker
    check(marker:IsShown() and marker:GetWidth() == grid:GetWidth(),
        "a valid drop shows a full-width insertion line above the row buttons")
    fire(second, "OnDragStop")
    check(not marker:IsShown(), "completing a drag clears the insertion line")
    check(first.rowID == "showItemLevel", "dragging the second row by its left grip reorders the preview")
    check(firstLabel.justifyH == "CENTER", "reordering at the left grip preserves column alignment")
    local function replaceViewportHeight(readHeight)
        local previous = outer.GetHeight
        outer.GetHeight = readHeight
        return previous
    end
    local getOuterHeight = replaceViewportHeight(function() return grid:GetHeight() end)
    x, y = grid:GetWidth() - 5, 200 - second:GetHeight() * 1.75
    beginDrag(first)
    check(marker:IsShown() and marker:GetHeight() == 2, "the right edge also shows a row insertion line")
    fire(first, "OnDragStop")
    check(first.rowID == "showStamina" and firstLabel.justifyH == "CENTER",
        "reordering at the right edge preserves column alignment")
    replaceViewportHeight(getOuterHeight)
    fire(env.StatsProLayoutEditorundo, "OnClick")
    check(first.rowID == "showItemLevel", "Undo restores the order after an edge drop")
    clickCell(env.StatsProLayoutEditorRow1L)
    fire(alignLeft, "OnClick")
    local rowGap, columnGap = env.StatsProLayoutEditorrowGap, env.StatsProLayoutEditorcolumnGap
    check(rowGap:GetValue() == 0 and columnGap:GetValue() == model.defaultColumnGap,
        "gap handles start at the stored spacing")
    check(select(1, firstLabel:GetPoint()) == "LEFT" and labelLeft() <= rightX,
        "the Left button aligns the selected label column")
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    check(env.StatsProLayoutHUDPreview:IsShown() and not first:IsShown(),
        "HUD Preview replaces grid chrome with the draft HUD")
    check((db.hudLayout or "") == "" and test.panelVisualState().mainLabelText == before.mainLabelText,
        "HUD Preview does not apply the draft")
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    check(not env.StatsProLayoutHUDPreview:IsShown() and first:IsShown(), "Edit Grid restores editing")
    local restingHeight = grid:GetHeight()
    fire(rowGap, "OnMouseDown")
    db.showRepairCost = true
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "a new row arrives while dragging a spacing handle")
    check(grid:GetHeight() == restingHeight, "the spacing handle must stay under the pointer during a live refresh")
    rowGap:SetValue(2)
    rowGap:SetValue(4)
    rowGap:SetValue(1)
    fire(rowGap, "OnMouseUp")
    check(grid:GetHeight() > restingHeight, "the grid resizes for the new row after the spacing drag")
    db.showRepairCost = false
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "the original HUD is restored after the spacing gesture")
    local undo = env.StatsProLayoutEditorundo
    fire(undo, "OnClick")
    check(rowGap:GetValue() == 0, "one Undo reverses a whole slider drag")
    rowGap:SetValue(1)
    columnGap:SetValue(7)
    combat = true
    rowGap:SetValue(4)
    check(rowGap:GetValue() == 1, "a combat interruption restores the current draft handle")
    combat = false
    local height = outer:GetHeight()
    outerRange = 500
    x, y = math.floor(grid:GetWidth() * 0.5), 200 - height + 2
    beginDrag(first)
    editor:GetScript("OnUpdate")(editor, 0.05)
    check(outer:GetVerticalScroll() == originalScroll + 10, "edge dragging scrolls the whole tab")
    combat = true
    editor:GetScript("OnUpdate")(editor, 0.05)
    check(not marker:IsShown() and editor:GetScript("OnUpdate") == nil, "combat clears the pending drag")
    combat = false
    outer:SetVerticalScroll(originalScroll)
    check((db.hudLayout or "") == "" and test.panelVisualState().mainLabelText == before.mainLabelText,
        "preview changes remain detached from the HUD")
    local movedRegions = {}
    local panel = env.StatsProFrame
    local createRegion = panel.CreateFontString
    local probeCreated = false
    panel.CreateFontString = function(frame, ...)
        local region = createRegion(frame, ...)
        if probeCreated then
            movedRegions[#movedRegions + 1] = region
        else
            mockCellWidth(region)
            probeCreated = true
        end
        return region
    end
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    local stored = assert(model.Decode(db.hudLayout))
    check(not env.StatsProLayoutHUDPreview:IsShown() and first:IsShown(),
        "Apply from the preview returns to the editable grid")
    check(not undo:IsEnabled(), "Apply starts a fresh draft history")
    local changed = test.panelVisualState()
    check(stored.order[1] == "showItemLevel" and stored.align == "LEFT"
        and stored.rowGap == 1 and stored.columnGap == 7, "Apply saves row order, alignment and gaps")
    check(stored.cells.showStamina.l.x == 16 and stored.cells.showStamina.v.x == 16
        and stored.cells.showStamina.v.y == 0 and stored.cells.showStamina.v.grid,
        "Apply persists aligned slots")
    check(model.ColumnAlignment(stored, "v") == "CENTER"
        and model.ColumnAlignment(stored, "r") == (forever and "RIGHT" or "CENTER"),
        "Apply persists the independent numeric alignments")
    check(model.Encode(assert(model.Decode("C:0:6:@CL"))) == "C:0:6:@CL"
        and not model.Decode("C:0:6:@XX"), "center alignment round-trips and rejects invalid selectors")
    check(not stored.cells.showItemLevel, "the rejected rating move is not saved")
    check(#movedRegions == 2 and movedRegions[1]:IsShown(),
        "only the moved cells are drawn in independent HUD regions")
    local _, _, _, _, labelY = movedRegions[#movedRegions - 1]:GetPoint()
    local _, _, _, _, valueY = movedRegions[#movedRegions]:GetPoint()
    check(labelY == valueY, "the real HUD lines up cells on the same row")
    local savedCell = env.StatsProLayoutEditorRow2V
    check(savedCell:IsShown() and savedCell:GetParent() == grid,
        "applied cells keep a grid-level hit target")
    dragCell(savedCell, -16, 0, -16, 0)
    fire(env.StatsProLayoutEditorapply, "OnClick")
    stored = assert(model.Decode(db.hudLayout))
    check(not stored.cells.showStamina.v, "the same cell can be moved back and saved a second time")
    local compactSpan = grid:GetWidth()
    local point, _, _, xBefore = panel:GetPoint()
    local widthBefore = panel:GetWidth()
    check(point == "TOPRIGHT", "the fixture uses a right-anchored HUD")
    local maxShift = math.floor((savedCell.contentRight - savedCell.hitLeft - savedCell.collisionWidth)
        / model.cellColumnStep) * model.cellColumnStep
    check(maxShift > 0, "the short value has space to move within its existing column")
    dragCell(savedCell, 1000, 0, maxShift, 0)
    check(grid:GetWidth() == compactSpan and first:GetWidth() == compactSpan,
        "dragging past the right edge cannot grow the grid")
    local leftShift = dragCell(savedCell, -1000, 0)
    check(grid:GetWidth() == compactSpan and savedCell.hitLeft + savedCell.offsetX >= savedCell.contentLeft,
        "dragging past the left edge cannot expand or cross the grid")
    if leftShift ~= 0 then fire(undo, "OnClick") end
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check(model.Decode(db.hudLayout).cells.showStamina.v.x == maxShift,
        "Apply persists the snapped position at the right boundary")
    check(panel:GetWidth() == widthBefore and select(4, panel:GetPoint()) == xBefore,
        "Apply preserves the HUD width and screen anchor")
    local fontRegions = test.panelFontState().mainFontRegions
    check(fontRegions[3].justifyH == "CENTER"
        and (forever or fontRegions[2].justifyH == "CENTER"), "Apply sets alignment on the live numeric regions")
    local hudLabel = fontRegions[1]
    check(hudLabel.justifyH == "LEFT" and hudLabel:GetWidth() == 100,
        "the live HUD uses the saved alignment inside a measured label column")
    check(not model.Decode("R:0:6:|showStamina.l.4.5,showStamina.l.2.3")
        and not model.Decode("R:0:6:|showStamina.v.0.161")
        and not model.Decode("R:0:6:|,showStamina.v.1.2")
        and not model.Decode("R:0:6:|showBogus.v.4.0")
        and not model.Decode("R:0:6:|showStamina.v.15.0g"), "invalid cell coordinates are rejected")
    check(changed.mainLabelText ~= before.mainLabelText and changed.mainFrameHeight > before.mainFrameHeight,
        "Apply updates the real HUD order and vertical spacing")
    local code = assert(addon.profileTransfer.Serialize("Layout", db, { layout = true }))
    local parsed = assert(addon.profileTransfer.Parse(code))
    local afterImport = assert(addon.profileTransfer.BuildImportedSettings({}, parsed, { layout = true }))
    check(afterImport.hudLayout == db.hudLayout, "custom settings survive layout transfer")
    local copied = assert(addon.profileOps.BuildCopiedSettings({ settings = db }, { settings = {} }, "layout"))
    check(copied.hudLayout == db.hudLayout, "copying only layout also copies customization")
    check(not model.Decode("L:99:2:showStamina") and not model.Decode("R:1:6:showStamina,showStamina")
        and not model.Decode("L:0:6:showBogus"), "bad or duplicate row IDs and out-of-range gaps are rejected")
    check(not model.Decode("R:0:6::0,161,0") and not model.Decode("R:0:6::1,2"),
        "invalid column positions are rejected")
    check(model.Encode(assert(model.Decode("R:0:6:showStamina"))) == "R:0:6:showStamina",
        "existing layouts preserve their old encoding")

    fire(env.StatsProLayoutEditorreset, "OnClick")
    check(rowGap:GetValue() == 0 and columnGap:GetValue() == model.defaultColumnGap,
        "reset stages default spacing in the preview")
    fire(undo, "OnClick")
    check(rowGap:GetValue() == 1 and first.rowID == "showItemLevel", "Undo reverses a staged reset")
    fire(env.StatsProLayoutEditorreset, "OnClick")
    check(rowGap:GetValue() == 0 and first.rowID == "showStamina", "Reset can be staged again after Undo")
    combat = true
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check(model.Decode(db.hudLayout).align == "LEFT", "Apply cannot write in combat")
    combat = false
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check((db.hudLayout or "") == "" and test.panelVisualState().mainLabelText == before.mainLabelText,
        "Defaults restores the original HUD after Apply")
    check(grid:GetWidth() < compactSpan + 32, "resetting the layout also compacts its grid")

    local context = addon.settingsUI.context
    context.switchToTab(1)
    check(addon.hudPresets.StartPreview(forever and "physical" or "dps") and addon.hudPresets.session,
        "Quick Setup previews a different layout")
    context.switchToTab(2)
    check(not addon.hudPresets.session and db.displayMode == "flat",
        "entering Layout ends the preset preview and restores the active layout")
    db.isVisible, db.splitItemLevel = false, true
    test.cacheSettings()
    local displayMenu = addon.settingsUI.dropdownMenu
    displayMenu.Show(addon, env.StatsProDisplayModeDropdown)
    for _, button in ipairs(displayMenu.buttons) do
        if button.info and button.info.value == "split" then
            fire(button, "OnClick")
            break
        end
    end
    check(addon:RunUpdateStatsSafe() and env.StatsProSplitBoardMain:IsVisible()
        and env.StatsProSplitBoardSide:IsVisible()
        and not test.panelVisualState().mainShown, "choosing Split previews both panels even when the real HUD is hidden")
    local mainRow, sideRow = env.StatsProSplitBoardMainRow1, env.StatsProSplitBoardSideRow1
    local previousViewportHeight = replaceViewportHeight(function() return 200 end)
    check(mainRow.rowID == "showStamina" and sideRow.rowID == "showItemLevel"
        and not env.StatsProLayoutCategories:IsVisible() and not alignLeft:IsVisible(),
        "the two-panel editor starts with both panels and a quiet toolbar")
    x, y = 30, 165
    fire(mainRow, "OnClick")
    check(alignLeft:IsVisible(), "clicking a row's label reveals alignment in the board")
    fire(alignLeft, "OnClick")
    check(mainRow.label.justifyH == "LEFT" and db.displayMode == "flat",
        "the board aligns the selected column in the draft")
    fire(env.StatsProLayoutEditorboardUndo, "OnClick")
    check(mainRow.label.justifyH == "RIGHT", "the board can undo column alignment")
    x, y = 30, 165
    beginDrag(mainRow)
    x, y = 320, 162
    fire(mainRow, "OnDragStop")
    check(not mainRow:IsShown() and sideRow.rowID == "showItemLevel"
        and env.StatsProSplitBoardSideRow2.rowID == "showStamina" and db.displayMode == "flat",
        "dragging directly across panels orders the row without applying the draft")
    fire(env.StatsProLayoutEditorboardUndo, "OnClick")
    check(mainRow:IsVisible() and mainRow.rowID == "showStamina" and not env.StatsProSplitBoardSideRow2:IsShown(),
        "Undo restores both panels after a cross-panel move")
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    check(env.StatsProLayoutEditorpanel:IsShown() and env.StatsProLayoutCategories:IsVisible(),
        "Fine positioning shows the panel selectors and category controls")
    check(first.rowID == "showStamina", "split preview starts with the main panel")
    fire(env.StatsProLayoutEditorpanel, "OnClick")
    check(first.rowID == "showItemLevel", "split preview can show the side panel")
    check(db.displayMode == "flat", "selecting Split leaves the saved HUD mode unchanged")
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    check(env.StatsProSplitBoardMain:IsVisible() and env.StatsProSplitBoardSide:IsVisible(),
        "the Split editor renders both panels together")
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    local category = env.StatsProSplitItemLevelCheck
    category:SetChecked(false)
    fire(category, "OnClick")
    check(db.splitItemLevel == true and not first:IsShown(), "category edits affect only the selected draft")
    fire(env.StatsProLayoutEditorcancel, "OnClick")
    check(db.displayMode == "flat" and db.splitItemLevel == true
        and not env.StatsProLayoutEditorpanel:IsShown()
        and not env.StatsProLayoutEditorapply:IsEnabled(), "Cancel restores mode, categories and both editor panels")
    displayMenu.Show(addon, env.StatsProDisplayModeDropdown)
    for _, button in ipairs(displayMenu.buttons) do
        if button.info and button.info.value == "split" then fire(button, "OnClick"); break end
    end
    local function applyWithRenderFailure()
        local update = addon.RunUpdateStatsSafe
        addon.RunUpdateStatsSafe = function() return false end
        fire(env.StatsProLayoutEditorapply, "OnClick")
        addon.RunUpdateStatsSafe = update
    end
    applyWithRenderFailure()
    check(db.displayMode == "flat" and env.StatsProLayoutEditorapply:IsEnabled(),
        "a failed apply restores the saved mode and retains the draft")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check(db.displayMode == "split" and not env.StatsProLayoutEditorapply:IsEnabled(),
        "Apply commits the mode and clears the draft")
    x, y = 30, 165
    fire(mainRow, "OnClick")
    time = time + 0.5
    fire(mainRow, "OnClick")
    check(not env.StatsProSplitName, "two separated clicks do not open the editor")
    time = time + 0.5
    local function renameStamina()
        fire(mainRow, "OnClick")
        fire(mainRow, "OnClick")
        return assert(env.StatsProSplitName)
    end
    local input = renameStamina()
    check(input:IsVisible() and input:HasFocus() and input:GetText() == "Stamina",
        "a double click opens the inline label editor with the previous name")
    input:SetText("|cff000000unsafe")
    fire(input, "OnEnterPressed")
    check(input:IsVisible() and not env.StatsProLayoutEditorapply:IsEnabled(),
        "markup cannot become a persisted HUD label")
    fire(input, "OnEscapePressed")
    check(not input:IsVisible(), "Escape dismisses the inline edit")
    input = renameStamina()
    local customName = "Вын, 5% ^;~"
    input:SetText(customName)
    fire(input, "OnEnterPressed")
    check(not input:IsVisible() and env.StatsProLayoutEditorapply:IsEnabled()
        and mainRow.label:GetText():find(customName, 1, true), "Enter updates the draft label on the board")
    x, y = 30, 165
    beginDrag(mainRow)
    x, y = 320, 162
    fire(mainRow, "OnDragStop")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    local savedMain, savedSide = model.DecodePanels(db.hudLayout)
    check(savedMain and savedSide.assigned.showStamina and savedSide.order[2] == "showStamina"
        and savedMain.names.showStamina == customName and env.StatsProSplitBoard:IsVisible(),
        "Apply saves the name with the cross-panel assignment and stays in the board")
    local currentBlocks = test.buildRenderBlocks()
    local routedMain, routedSide = test.routeRenderBlocks(currentBlocks, "split", db, "full", savedMain, savedSide)
    check(#routedMain.layoutIDs == 0 and routedSide.layoutIDs[1] == "showItemLevel"
        and routedSide.layoutIDs[2] == "showStamina" and routedSide.labels[2]:find(customName, 1, true),
        "the HUD uses the stored name, panel and order exactly once")
    local flatBucket = test.routeRenderBlocks(currentBlocks, "flat", db, "full", savedMain, savedSide)
    local flatRows = model.CollectRows(currentBlocks, "flat", db, false, savedMain, savedSide)
    check(#flatBucket.labels == 2 and flatRows[1].id == "showStamina" and flatRows[2].id == "showItemLevel"
        and flatBucket.labels[1]:find(customName, 1, true),
        "per-row panel assignments apply only to Split")
    check(not model.DecodePanels("R:0:6:~showStamina;R:0:6:~showStamina")
        and not model.DecodePanels(";R:0:6:~showStamina,showStamina")
        and not model.DecodePanels(";R:0:6:~showInvalid")
        and not model.DecodePanels("R:0:6:^showStamina.%7Cunsafe;")
        and not model.DecodePanels("R:0:6:^showStamina.%00;"), "invalid placements and labels fail closed")
    local transferCode = assert(addon.profileTransfer.Serialize("Split", db, { layout = true }))
    local imported = assert(addon.profileTransfer.BuildImportedSettings({},
        assert(addon.profileTransfer.Parse(transferCode)), { layout = true }))
    check(imported.hudLayout == db.hudLayout, "layout export preserves cross-panel moves")
    x, y = 320, 200 - 24 - 23 - 9
    beginDrag(env.StatsProSplitBoardSideRow2)
    x, y = 30, 165
    fire(env.StatsProSplitBoardSideRow2, "OnDragStop")
    check(mainRow:IsVisible() and mainRow.rowID == "showStamina",
        "a row can be transferred back into an empty panel")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    local _, returnedSide = model.DecodePanels(db.hudLayout)
    check(not returnedSide.assigned, "moving the row back to its category default clears the override")
    input = renameStamina()
    input:SetText("")
    fire(input, "OnEnterPressed")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    local defaultName = model.DecodePanels(db.hudLayout)
    check(not defaultName.names and mainRow.label:GetText():find("Stamina", 1, true),
        "clearing a custom name restores the original label")
    db.hudLayout = nil
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "clear the dedicated cross-panel fixture")
    replaceViewportHeight(previousViewportHeight)
    if env.StatsProSplitBoard:IsVisible() then fire(env.StatsProLayoutEditorpreview, "OnClick") end
    db.isVisible = true
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "enabling the HUD refreshes both render paths")
    local cellLayout = assert(model.Decode("R:0:6:|showItemLevel.v.16.0g"))
    local mainBucket, sideBucket = test.routeRenderBlocks(test.buildRenderBlocks(), "split", db, "full", cellLayout)
    check(not mainBucket.cellLayout and sideBucket.cellLayout, "only the panel with moved cells measures their geometry")

    rowGap:SetValue(2)
    addon.profileRuntime.activationCount = addon.profileRuntime.activationCount + 1
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check((db.hudLayout or "") == "" and not env.StatsProLayoutEditorapply:IsEnabled(),
        "a new profile context invalidates an older draft even if both share a profile")
    rowGap:SetValue(2)
    applyWithRenderFailure()
    check((db.hudLayout or "") == "" and env.StatsProLayoutEditorapply:IsEnabled(),
        "an unsuccessful render preserves the saved layout and the draft")
    fire(undo, "OnClick")

    -- In Split mode, changing one panel must leave the other panel's live
    -- geometry and saved settings alone.
    fire(alignLeft, "OnClick")
    rowGap:SetValue(1)
    fire(env.StatsProLayoutEditorapply, "OnClick")
    fire(env.StatsProLayoutEditorpanel, "OnClick")
    fire(alignRight, "OnClick")
    rowGap:SetValue(3)
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check(model.Decode(db.hudLayout:match("^[^;]*")).rowGap == 1,
        "applying the Side gap leaves the saved Main gap intact")
    local mainLayout, sideLayout = model.DecodePanels(db.hudLayout)
    check(mainLayout.align == "LEFT" and mainLayout.rowGap == 1
        and sideLayout.align == "RIGHT" and sideLayout.rowGap == 3,
        "Main and Side keep independent alignments and gaps after Apply")
    local split = test.panelVisualState()
    check(split.mainLabelAlign == "LEFT" and split.sideLabelAlign == "RIGHT",
        "both live panels render their own label alignment")
    local sections = env.StatsProSplitSectionHeadersCheck
    check(sections and sections:IsEnabled(), "Split offers category headings")
    sections:SetChecked(true)
    fire(sections, "OnClick")
    check(db.splitSectionHeaders ~= true, "section headings stay in the draft until Apply")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    local grouped = test.panelVisualState()
    check(db.splitSectionHeaders == true and grouped.mainLabelText:find("Character", 1, true)
        and grouped.sideLabelText:find("Gear", 1, true)
        and grouped.mainLabelAlign == "LEFT" and grouped.sideLabelAlign == "RIGHT",
        "category headings appear in both panels with independent alignment")
    check(first.rowID == nil and env.StatsProLayoutEditorRow2.rowID == "showItemLevel",
        "the Side editor reserves a row for its category heading")
    db.labelStyle = "short"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "refresh grouped panels with short labels")
    local short = test.panelVisualState()
    check(not short.mainLabelText:find("—", 1, true) and not short.sideLabelText:find("—", 1, true)
        and short.mainLabelAlpha > 0 and first.rowID == "showItemLevel"
        and not short.mainSectionDividers and not short.sideSectionDividers,
        "Short omits the leading header for a single category on each panel")
    local sectioned = test.routeRenderBlocks(test.buildRenderBlocks(), "sectioned", db, "short")
    check(#sectioned.labels == 2 and sectioned.sectionGaps[1] == 2,
        "Sectioned adds a gap before the second category without a full header row")
    db.splitItemLevel = false
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "render both categories on one Split panel")
    local spaced = test.panelVisualState()
    local divider = spaced.mainSectionDividers and spaced.mainSectionDividers[1]
    check(divider and divider:IsShown() and #spaced.mainSectionDividers == 1
        and divider:GetHeight() == 1, "Short draws one thin divider between two categories")
    local _, _, _, _, dividerY = divider:GetPoint()
    check(math.abs(dividerY + spaced.mainLastLineH + model.shortSectionGap / 2) < 0.01,
        "the divider is centered inside the existing gap")
    db.splitSectionHeaders = false
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "render the same short rows without grouping")
    local ungrouped = test.panelVisualState()
    check(math.abs(spaced.mainFrameHeight - ungrouped.mainFrameHeight - 5) < 0.01
        and spaced.mainLabelAlpha == 0 and ungrouped.mainLabelAlpha > 0 and not divider:IsShown(),
        "Short inserts exactly a small gap and restores regular columns when disabled")
    db.splitItemLevel, db.splitSectionHeaders = true, true
    db.labelStyle = "full"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "restore full category names")
    local stamina = { id = "showStamina", block = { sectionKey = "Character" } }
    local gear = { id = "showItemLevel", block = { sectionKey = "Gear" } }
    local agility = { id = "secondCharacterStat", block = stamina.block }
    local groupedRows = model.GroupRows({ stamina, gear, agility })
    check(groupedRows[1] == stamina and groupedRows[2] == agility and groupedRows[3] == gear,
        "interleaved custom rows form consistent groups with their own order")
    local firstStat = forever and "showAgility" or "showMainStat"
    local critical = forever and "showMeleeCrit" or "showCrit"
    local hasteStat = forever and "showMeleeHaste" or "showHaste"
    local groupLayout = model.Default()
    groupLayout.order = { firstStat, critical, "showStamina", hasteStat, "showRepairCost" }
    local groupBlocks = {
        { sectionKey = "Character", splitKey = "splitCharacter", layoutIDs = { firstStat, "showStamina" },
            labels = { "Primary", "Stamina" }, ratings = { "1", "2" }, values = { "", "" } },
        { sectionKey = "Offensive", splitKey = "splitOffensive", layoutIDs = { critical, hasteStat },
            labels = { "Critical Strike", "Haste" }, ratings = { "3", "4" }, values = { "", "" } },
    }
    local function visibleRows()
        return model.CollectRows(groupBlocks, "split", db, false, groupLayout)
    end
    local valueOnly = test.routeRenderBlocks(groupBlocks, "split", db, "hidden", groupLayout)
    check(valueOnly.layoutIDs[1] == firstStat and valueOnly.layoutIDs[2] == "showStamina"
        and valueOnly.layoutIDs[3] == critical and #valueOnly.labels == 4 and not valueOnly.sectionGaps,
        "hidden labels preserve group order while suppressing category headings and gaps")
    local savedOrder = model.Encode(groupLayout)
    local flatBucket = test.routeRenderBlocks(groupBlocks, "flat", db, "full", groupLayout)
    local plainSplit = test.routeRenderBlocks(groupBlocks, "split", {}, "full", groupLayout)
    check(flatBucket.layoutIDs[2] == critical and plainSplit.layoutIDs[2] == critical,
        "Flat and ungrouped Split keep interleaved rows")
    local fullSectioned = test.routeRenderBlocks(groupBlocks, "sectioned", db, "full", groupLayout)
    check(#fullSectioned.labels == 6 and fullSectioned.layoutIDs[3] == "showStamina"
        and fullSectioned.layoutIDs[5] == critical,
        "Sectioned displays one full heading per category, even with an interleaved saved order")
    local shortSectioned = test.routeRenderBlocks(groupBlocks, "sectioned", db, "short", groupLayout)
    check(#shortSectioned.sectionGaps == 1 and shortSectioned.sectionGaps[1] == 3,
        "Sectioned Short uses one divider between the two categories")
    local hiddenSectioned = test.routeRenderBlocks(groupBlocks, "sectioned", db, "hidden", groupLayout)
    check(hiddenSectioned.layoutIDs[2] == "showStamina" and hiddenSectioned.layoutIDs[3] == critical
        and #hiddenSectioned.labels == 4 and not hiddenSectioned.sectionGaps,
        "Sectioned retains category order without visible headings and gaps")
    check(model.Encode(groupLayout) == savedOrder, "switching display modes does not rewrite saved order")
    check(model.MoveRow(groupLayout, visibleRows(), firstStat, "showStamina", true, true),
        "grouped Split supports reordering within a category")
    local reordered = visibleRows()
    check(reordered[1].id == "showStamina" and reordered[2].id == firstStat and reordered[3].id == critical,
        "moving a row within Character does not move Offensive ahead of it")
    check(not model.MoveRow(groupLayout, reordered, critical, firstStat, false, true),
        "a category cannot be dropped between another category's rows")
    check(model.MoveRow(groupLayout, reordered, critical, "showStamina", false, true),
        "dropping before the first Character row moves the entire Offensive category")
    reordered = visibleRows()
    check(reordered[1].id == critical and reordered[2].id == hasteStat
        and reordered[3].id == "showStamina" and groupLayout.order[5] == "showRepairCost",
        "category moves preserve the order within each category and keep hidden rows")
    groupLayout.order = { firstStat, "showStamina", critical, hasteStat }
    groupBlocks[1].layoutIDs = { "showStamina" }
    check(model.MoveRow(groupLayout, visibleRows(), critical, "showStamina", false, true),
        "category order can be changed while one of its rows is hidden")
    groupBlocks[1].layoutIDs = { firstStat, "showStamina" }
    reordered = visibleRows()
    check(reordered[1].id == critical and reordered[3].id == firstStat and reordered[4].id == "showStamina",
        "re-enabling the hidden row keeps both the category position and the original order within it")
    sections:SetChecked(false)
    fire(sections, "OnClick")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check(first.rowID == "showItemLevel" and test.panelVisualState().sideLabelText == split.sideLabelText,
        "disabling category headings restores the plain list")
    db.displayMode = "flat"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe() and test.panelVisualState().mainLabelAlign == "LEFT"
        and not test.panelVisualState().sideShown, "Flat uses the Main layout")
    db.displayMode = "split"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe() and test.panelVisualState().sideLabelAlign == "RIGHT",
        "switching back to Split restores Side")
    check(env.StatsProSplitBoard:IsVisible(), "the two-panel editor is the default when entering Split")
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    check(rowGap:GetValue() == 1, "switching back restores the Main draft")
    fire(env.StatsProLayoutEditorreset, "OnClick")
    fire(undo, "OnClick")
    check(rowGap:GetValue() == 1, "Undo restores only the active panel")
    fire(env.StatsProLayoutEditorreset, "OnClick")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    mainLayout, sideLayout = model.DecodePanels(db.hudLayout)
    check(mainLayout.rowGap == 0 and sideLayout.rowGap == 3, "Reset Layout affects only the active panel")
    db.hudLayout = nil

    local oldStat = db[firstStat]
    local oldSpec = env.C_SpecializationInfo
    if not forever then
        env.C_SpecializationInfo = {
            GetSpecialization = function() return 1 end,
            GetSpecializationInfo = function() return 71, "Arms", nil, nil, "DAMAGER", 1 end,
        }
    end
    db[firstStat], db.splitItemLevel, db.splitSectionHeaders, db.labelStyle = true, false, true, "short"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "open the grouped Short drag fixture")
    local third = env.StatsProLayoutEditorRow3
    check(first.rowID == firstStat and second.rowID == "showStamina" and third.rowID == "showItemLevel",
        "the editor shows two Character rows above Gear")
    x, y = 5, 200 + select(5, second:GetPoint()) - 3
    beginDrag(third)
    check(not marker:IsShown(), "the editor does not mark a drop inside another category")
    fire(third, "OnDragStop")
    check(not env.StatsProLayoutEditorapply:IsEnabled(), "the invalid drop leaves the draft unchanged")
    x, y = 5, 197
    beginDrag(third)
    check(marker:IsShown(), "the first row is a valid boundary for a category move")
    fire(third, "OnDragStop")
    check(first.rowID == "showItemLevel" and second.rowID == firstStat and third.rowID == "showStamina",
        "the preview applies the category move in the indicated position")
    fire(undo, "OnClick")
    db.displayMode = "sectioned"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe() and first.rowID == firstStat and third.rowID == "showItemLevel",
        "switching to Sectioned preserves the unmodified category order")
    x, y = 5, 200 + select(5, second:GetPoint()) - 3
    beginDrag(third)
    check(not marker:IsShown(), "Sectioned rejects a drop inside another category")
    fire(third, "OnDragStop")
    check(not env.StatsProLayoutEditorapply:IsEnabled(), "the invalid Sectioned drop leaves the draft unchanged")
    x, y = 5, 197
    beginDrag(third)
    check(marker:IsShown(), "Sectioned marks a valid category boundary")
    fire(third, "OnDragStop")
    check(first.rowID == "showItemLevel" and second.rowID == firstStat and third.rowID == "showStamina",
        "the Sectioned editor moves the category at the indicated position")
    fire(undo, "OnClick")
    env.C_SpecializationInfo = oldSpec
    db[firstStat], db.splitItemLevel, db.splitSectionHeaders, db.labelStyle = oldStat, true, false, "full"

    db.displayMode, db.showRepairCost = "flat", true
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "repair can be displayed")
    local blocks = test.buildRenderBlocks()
    local repair = blocks[#blocks]
    check(repair.repairStr ~= "", "repair has a dedicated payload")
    local repairCoin = env.StatsProLayoutEditorRow3V
    check(repairCoin.rowID == "showRepairCost", "repair coin is the final editor value")
    clickCell(repairCoin)
    check(not alignLeft:IsEnabled() and not center:IsEnabled() and not alignRight:IsEnabled(),
        "selecting the repair coin does not align an unrelated column")
    clickCell(env.StatsProLayoutEditorRow1L)
    check(alignLeft:IsEnabled() and center:IsEnabled() and alignRight:IsEnabled(),
        "selecting a stat enables its alignment controls")
    local custom = assert(model.Decode("R:2:6:showStamina,showRepairCost,showItemLevel"))
    local bucket = test.routeRenderBlocks(blocks, "flat", {}, "full", custom)
    check(#bucket.labels == 3 and bucket.repairIndex == 2 and bucket.targetRows[2] == false,
        "inline repair occupies a reserved line with no stat tooltip")
    check(bucket.repairStr == repair.repairStr and bucket.repairLabelStr == repair.repairLabelStr,
        "moving repair preserves its separate coin and label payloads")
    db.hudLayout = model.Encode(custom)
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "custom repair layout renders through the HUD")
    local repairVisual = test.panelVisualState()
    check(repairVisual.mainRepairShown and repairVisual.mainRepairPoints[1][5] == -repairVisual.mainLastLineH,
        "repair anchors to its moved row at the selected row spacing")
    env.__prints = {}
    env.SlashCmdList.STATSPRO("debug bucket")
    check(table.concat(env.__prints, "\n"):find("bucket: main L=3 R=3 V=3 parity=true", 1, true) ~= nil,
        "the bucket diagnostic includes the inline repair row reserved by the saved HUD layout")
    local transfer = addon.profileTransfer
    local previousCode = assert(transfer.Serialize("Previous layout", {}, { layout = true }))
    local payload = assert(transfer.Base64Decode(previousCode:match("^[^:]+:[^:]+:(.+)$")))
    local legacyPayload = payload:gsub("\nhudLayout=[^\n]*", "")
    local legacyCode = transfer.prefix .. transfer.Adler32(legacyPayload) .. ":" .. transfer.Base64Encode(legacyPayload)
    local previousLayout = assert(transfer.Parse(legacyCode))
    local keptLayout = assert(transfer.BuildImportedSettings(db, previousLayout, { layout = true }))
    check(keptLayout.hudLayout == db.hudLayout, "a layout code with no custom field preserves the destination layout")

    db.hudLayout, db.labelStyle, db.showRepairCost = nil, "hidden", false
    db.showRating, db.showPercentage = false, true
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "hidden-label mode refreshes the grid")
    local ghostLabel = env.StatsProLayoutEditorRow1L.region
    local numericHandle = env.StatsProLayoutEditorRow1V
    local ghostRight = xOffset(ghostLabel) + ghostLabel:GetWidth()
    check(ghostLabel:GetText():find("Stamina", 1, true) and numericHandle:IsShown()
        and ghostRight + 2 <= numericHandle.hitLeft,
        "an editor-only hidden-label caption has space before the value")
    check(numericHandle.contentLeft > ghostRight and grid:GetWidth() <= editor:GetWidth(),
        "the ghost captions stay outside the draggable area and inside the grid")
    hiddenCaptionSample.GetUnboundedStringWidth = function() return editor:GetWidth() * 2 end
    env.StatsProDB.account.forceLocale = "deDE"
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "localized hidden-label captions refresh")
    ghostRight = xOffset(ghostLabel) + ghostLabel:GetWidth()
    check(ghostLabel:GetText():find("Ausdauer", 1, true)
        and ghostLabel:GetWidth() <= math.floor(editor:GetWidth() * 0.4)
        and ghostRight + 2 <= numericHandle.hitLeft and grid:GetWidth() <= editor:GetWidth(),
        "a long translated caption stays in its capped column and does not expand the grid")
    local compactHudWidth = test.panelVisualState().mainFrameWidth
    local ghostGridWidth = grid:GetWidth()
    fire(env.StatsProLayoutEditorpreview, "OnClick")
    check(not first:IsShown() and grid:GetWidth() < ghostGridWidth
        and not previewLabel:GetText():find("Ausdauer", 1, true)
        and test.panelVisualState().mainFrameWidth == compactHudWidth,
        "HUD Preview stays compact and does not display editor-only captions")
    env.StatsProDB.account.forceLocale = "enUS"
    db.showStamina, db.showItemLevel = false, false
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe() and not env.StatsProLayoutHUDPreview:IsShown(),
        "single-panel preview reflects a HUD with all its rows disabled")
    local foundEmptyMessage = false
    for _, caption in ipairs(editorCaptions) do
        if caption:IsShown() and caption:GetText() == "No visible stats in this panel." then
            foundEmptyMessage = caption:GetParent() == grid and select(3, caption:GetPoint()) == -16
            break
        end
    end
    check(foundEmptyMessage, "an empty single-panel preview explains why the HUD has no rows")
end

for _, forever in ipairs({ false, true }) do
    local x, y = 0, 0
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever,
        getCursorPosition = function() return x, y end,
        foreverAPIs = { UnitStat = function(_, id) return 20, 20 + id end },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.displayMode, db.showRating, db.showPercentage = "split", false, true
    db.showStamina, db.showRepairCost, db.splitRepairCost = true, true, false
    db.showMainStat, db.showItemLevel, db.showDurability = false, false, false
    db.showOffensive, db.showTertiary, db.showDefensive = false, false, false
    if forever then
        db.showStrength, db.showAgility, db.showIntellect, db.showSpirit = false, false, false, false
    end
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "sample the visible Split rows")
    addon:OpenConfigMenu()
    local context = addon.settingsUI.context
    context.switchToTab(2)
    local grid = env.StatsProLayoutEditorGrid
    context.scrollFrame.GetTop = function() return 200 end
    context.scrollFrame.GetHeight = function() return 200 end
    grid.GetEffectiveScale = function() return 1 end
    grid.GetLeft = function() return 0 end
    grid.GetTop = function() return 200 end
    local stat, repair = env.StatsProSplitBoardMainRow1, env.StatsProSplitBoardMainRow2
    check(stat.rowID == "showStamina" and repair.rowID == "showRepairCost",
        "the main board has a stat and a repair row")
    check(stat.rating:GetText() == "" and stat.value:GetText() ~= "" and stat.value.justifyH == "LEFT",
        "percentage-only content uses the Values alignment in the Split board")
    check(repair.value.justifyH == "RIGHT", "the repair amount matches its fixed right-aligned HUD column")
    x, y = stat.valueStart + 2, 165
    fire(stat, "OnClick")
    fire(env.StatsProLayoutEditoralignCenter, "OnClick")
    check(stat.value.justifyH == "CENTER" and repair.value.justifyH == "RIGHT",
        "aligning a stat's numeric content leaves the repair amount in place")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    local layout = assert(addon.hudLayout.DecodePanels(db.hudLayout))
    local regions = test.panelFontState().mainFontRegions
    check(layout.valueAlign == "CENTER" and regions[2].justifyH == "CENTER" and regions[4].justifyH == "RIGHT",
        "Split applies the same numeric alignment to the live HUD")
end

for _, forever in ipairs({ false, true }) do
    local env, addon = fixtures.loadStatsPro("enUS", { forever = forever })
    env.UIParent:SetSize(420, 230)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local context, settings = addon.settingsUI.context, env.StatsProConfigFrame
    local function fits(frame)
        local scale = frame:GetScale()
        return frame:GetWidth() * scale <= env.UIParent:GetWidth()
            and frame:GetHeight() * scale <= env.UIParent:GetHeight()
    end
    check(settings:GetWidth() == 500 and settings:GetHeight() == 260 and fits(settings),
        "small screens fit the Settings shell while preserving its internal dimensions")
    context.switchToTab(2)
    local shellScale = settings:GetScale()
    local scroll = context.scrollFrame
    local footer = env.StatsProLayoutActions
    scroll:SetVerticalScroll(25)
    addon.settingsUI.SaveActiveScroll()
    env.UIParent:SetSize(360, 230)
    check(addon.settingsUI.ApplyFrameSize(addon) and fits(settings) and settings:GetScale() < shellScale
        and scroll:GetVerticalScroll() == 25 and footer:IsVisible(),
        "a width-only viewport resize preserves the Layout scroll offset and action footer")
    context.switchToTab(3)
    check(addon.settingsUI.dropdownMenu.Show(addon, env.StatsProLanguageDropdown), "open the language menu")
    local menu = env.StatsProSettingsMenu
    local _, anchor = menu:GetPoint()
    check(fits(menu) and menu:GetScale() <= settings:GetScale()
        and anchor == env.StatsProLanguageDropdown.statsProTrigger,
        "the scaled language menu remains anchored to the scaled Settings field")
    env.UIParent:SetSize(420, 200)
    check(addon.settingsUI.ApplyFrameSize(addon) and fits(settings) and fits(menu),
        "an open language menu refits when the viewport shrinks")
    env.UIParent:SetSize(1280, 720)
    check(addon.settingsUI.ApplyFrameSize(addon) and settings:GetScale() == 1 and menu:GetScale() == 1,
        "enlarging the viewport restores full-size Settings and menu")
end

for _, forever in ipairs({ false, true }) do
    local env, addon = fixtures.loadStatsPro("ruRU", {
        forever = forever, unitGUID = function() return "Player-SlashScope" end,
        specIndex = 1, specID = 64,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    check(env.SLASH_STATSPRO1 == "/ss" and env.SLASH_STATSPRO2 == "/statspro",
        "both aliases use the StatsPro slash handler")
    local command = env.SlashCmdList.STATSPRO
    for _, input in ipairs({ "reset al", " ReSeT   All   extra ", "reset profile", "wipe now" }) do
        command(input)
        local message = env.__prints[#env.__prints]
        check(not env.__lastStaticPopup and not addon.resetRuntime.pending and not addon.wipeRuntime.pending
            and message and message:find("Команды:", 1, true) and message:find("/ss reset all", 1, true),
            "an unknown reset or wipe scope prints localized help without opening a confirmation")
    end
    for _, sample in ipairs({
        { " \tReSet  ", "STATSPRO_RESET_ACTIVE_PROFILE" },
        { " \treset \t ALL  ", "STATSPRO_WIPE_ALL_DATA" },
        { "  WiPe  ", "STATSPRO_WIPE_ALL_DATA" },
    }) do
        command(sample[1])
        check(env.__lastStaticPopup and env.__lastStaticPopup.key == sample[2],
            "supported reset commands retain their confirmation after case and whitespace normalization")
        env.__cancelStaticPopup()
    end
end

print('Settings menus: ' .. checks .. ' checks passed')
