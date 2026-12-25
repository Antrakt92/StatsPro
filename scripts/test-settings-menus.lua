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

-- A popup can move between owners. Compare the simulated tree to its
-- creation-order registry after each change, including native template parts.
do
    local env = fixtures.loadStatsPro("enUS", {})
    local function verify(frame)
        local children = { frame:GetChildren() }
        local n = 0
        for _, child in ipairs(env.__frames) do
            if child:GetParent() == frame then
                n = n + 1
                check(children[n] == child, "direct children keep their registry order")
            end
        end
        check(#children == n, "no stale, duplicate or indirect children")
    end
    local first = env.CreateFrame("Frame", nil, env.UIParent)
    local second = env.CreateFrame("Frame", nil, env.UIParent)
    verify(first)
    local popup = env.CreateFrame("Frame", nil, first)
    local dropdown = env.CreateFrame("Frame", "TestMenuDropdown", first, "UIDropDownMenuTemplate")
    local scroll = env.CreateFrame("ScrollFrame", "TestMenuScroll", second, "UIPanelScrollFrameTemplate")
    first:CreateTexture()
    verify(first)
    verify(dropdown)
    verify(second)
    verify(scroll)
    verify(scroll.ScrollBar)
    for _, owner in ipairs({ second, first, first }) do
        popup:SetParent(owner)
        verify(first)
        verify(second)
    end
    popup:SetParent(nil)
    verify(first)
    dropdown.Button:SetParent(second)
    verify(dropdown)
    verify(second)
    dropdown.Button:SetParent(dropdown)
    verify(dropdown)
    verify(second)
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever, statsProDB = { scale = {} } })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings, account = test.profileState().settings, env.StatsProDB.account
    local rawScale = settings.scale
    -- Simulate malformed account data after login, before the first draft exists.
    account.updateInterval = "bad"
    addon:OpenConfigMenu()
    addon.settingsUI.context.switchToTab(2)
    env.StatsProScaleSlider:SetValue(1.7)
    env.StatsProRefreshSlider:SetValue(0.8)
    fire(env.StatsProLayoutEditorcancel, "OnClick")
    check(env.StatsProScaleSlider:GetValue() == 1 and env.StatsProScaleSliderText:GetText() == "1.0"
        and env.StatsProRefreshSlider:GetValue() == 0.5 and env.StatsProRefreshSliderText:GetText() == "0.50",
        "Malformed settings fall back to usable scale and refresh controls after Cancel")
    check(type(rawScale) == "table" and settings.scale == rawScale and account.updateInterval == "bad",
        "Opening and cancelling the editor do not rewrite malformed saved values")
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local context = addon.settingsUI.context
    context.switchToTab(2)
    local scale = test.getDB("scale")
    env.StatsProScaleSlider:SetValue(1.7)
    env.StatsProLayoutEditorrowGap:SetValue(6)
    fire(env.StatsProLayoutEditorcancel, "OnClick")
    check(test.getDB("scale") == scale and env.StatsProScaleSlider:GetValue() == scale and
        env.StatsProLayoutEditorrowGap:GetValue() == 0, "Cancel restores scale and spacing together")
end
for _, forever in ipairs({ false, true }) do
    for _, mode in ipairs({ "flat", "sectioned", "split" }) do
        local env, addon = fixtures.loadStatsPro("enUS", {
            forever = forever, statsProDB = {displayMode = mode},
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        addon.settingsUI.context.switchToTab(2)
        check(env.StatsProSplitBoard:IsVisible()
            and env.StatsProSplitBoardSide:IsVisible() == (mode == "split"),
            mode .. " opens a single editor with the expected number of panels")
        check(env.StatsProLayoutEditorrowGap:IsVisible() and env.StatsProLayoutEditorcolumnGap:IsVisible()
            and not env.StatsProLayoutEditorpreview and not env.StatsProLayoutEditorpanel,
            "spacing controls stay on the board without a second editor or panel switcher")
        check(env.StatsProLayoutCategories:IsVisible() == (mode == "split"),
            "Split category options share the Layout tab")
        if mode == "split" then
            check(env.StatsProMoveCategories:IsVisible() and env.StatsProSplitSectionHeadersCheck:IsVisible()
                and not env.StatsProSplitCharacterCheck:IsVisible(), "individual category routes start folded")
            fire(env.StatsProMoveCategories, "OnClick")
            check(env.StatsProSplitCharacterCheck:IsVisible(), "mass routing remains accessible")
            fire(env.StatsProMoveCategories, "OnClick")
            check(not env.StatsProSplitCharacterCheck:IsVisible(), "folding does not change routes")
        end
    end
end
for _, forever in ipairs({ false, true }) do
    local env, addon = fixtures.loadStatsPro("enUS", { forever = forever, statsProDB = {fontSize = 24} })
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
    editor:SetHeight(editor:GetHeight() + 24)
    fire(editor, "OnSizeChanged")
    check(scroll:GetVerticalScroll() == bottom,
        "Layout stays at the bottom when a live HUD row returns")
    editor:SetHeight(editor:GetHeight() - 24)
    fire(editor, "OnSizeChanged")
    check(scroll:GetVerticalScroll() == bottom - 24,
        "Layout stays at the bottom when that HUD row disappears again")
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

    -- The template can reach a different bottom than the shell's height arithmetic.
    -- The live FrameXML slider rounds the native vertical range down.
    local nativeBottom = bottom - 24 + 9
    scroll.GetVerticalScrollRange = function() return nativeBottom + 0.75 end
    scroll:SetVerticalScroll(nativeBottom)
    fire(scroll, "OnVerticalScroll")
    addon.settingsUI.RefreshActiveScroll()
    check(scroll:GetVerticalScroll() == nativeBottom,
        "refresh preserves the native scrollbar bottom when shell geometry differs")
    tab.SetHeight = nativeSetHeight
    nativeBottom = nativeBottom + 24
    editor:SetHeight(editor:GetHeight() + 24)
    fire(editor, "OnSizeChanged")
    check(scroll:GetVerticalScroll() == nativeBottom,
        "a settled native bottom follows native range changes")

    local caption = env.StatsProLabelStyleDropdownText
    local captionPoint = caption.points[1]
    check(captionPoint and captionPoint[1] == "LEFT"
        and captionPoint[2] == env.StatsProLabelStyleDropdown.statsProTrigger
        and captionPoint[3] == "LEFT" and captionPoint[5] == 0,
        "label style text is vertically centered on the visible field")
end
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local context = addon.settingsUI.context
    context.switchToTab(2)
    local route = context.layoutDraft
    local modes = { "flat", "sectioned", "split", "horizontal", "grid" }
    local details = { "One panel", "One panel, grouped", "Two panels", "Wrap to fit", "Two columns" }
    local labels = test.registrySnapshot().labelsByLocale
    local right = 0
    for index, mode in ipairs(modes) do
        local tile = env["StatsProLayoutMode" .. index]
        local point, x, y = tile:GetPoint()
        check(tile:IsVisible() and tile:IsEnabled() and tile:GetParent() == env.StatsProLayoutSetup
            and point == "TOPLEFT" and x >= right and y == 0, mode .. " has a distinct click target")
        right = x + tile:GetWidth()
        local anchor, owner, relative, dx, dy = tile.statsProText:GetPoint()
        check(anchor == "CENTER" and owner == tile and relative == "TOP" and dx == 0
            and -dy < tile:GetHeight() and -dy > tile:GetHeight() / 2
            and tile.layoutIcon and #tile.layoutIcon > 0, mode .. " caption is centered below its diagram")
    end
    check(right <= env.StatsProLayoutSetup:GetWidth() + 0.01, "all five mode tiles fit on one row")

    -- Exercise language changes in the open window, not just translated startup labels.
    for _, locale in ipairs({ "enUS", "enGB", "ruRU", "deDE", "frFR", "esES", "esMX",
        "itIT", "ptBR", "koKR", "zhCN", "zhTW" }) do
        env.StatsProDB.account.forceLocale = locale
        test.cacheSettings()
        addon.profileRuntime.RefreshConfigControls()
        local pack = labels[locale == "enGB" and "enUS" or locale]
        local match = env.StatsProMatchColorCheckText
        check(match:GetUnboundedStringWidth() <= match:GetWidth(), locale .. " shows the full value color setting")
        for _, row in ipairs(context.layoutDropdownRows) do
            check(row.text.wordWrap == false and row.text:GetUnboundedStringWidth() <= row.text:GetWidth(),
                locale .. " keeps Layout field captions on one line")
            check(select(4, row.dropdown:GetPoint()) + row.dropdown:GetWidth() <= context.scrollChildWidth,
                locale .. " keeps the full dropdown inside the scroll child")
        end
        local captions, right = {}, 0
        for _, suffix in ipairs({ "reset", "undo", "redo", "before", "cancel", "apply" }) do
            local control = env["StatsProLayoutEditor" .. suffix]
            local caption = control.statsProText:GetText()
            local _, short, _, left = control:GetPoint()
            left = left or short
            check(left >= right, locale .. " keeps the " .. suffix .. " action clear of its neighbor")
            right = left + control:GetWidth()
            local width = control:GetWidth() - 2 * addon.settingsDesign.tokens.spacing.sm
            check(control.statsProText:GetUnboundedStringWidth() <= width,
                locale .. " leaves space for both insets on " .. suffix)
            if suffix == "undo" or suffix == "redo" then
                check(control.layoutIcon and #control.layoutIcon > 0 and caption == "",
                    locale .. " shows a history icon without overlapping text")
                caption = control.statsProTooltipProvider(control)
                check(caption == pack[suffix == "undo" and "Undo" or "Redo"],
                    locale .. " explains each history arrow")
            end
            check(caption and caption ~= "" and not captions[caption], locale .. " distinguishes " .. suffix .. " in the footer")
            captions[caption] = true
        end
        for index, mode in ipairs(modes) do
            local tile = env["StatsProLayoutMode" .. index]
            local text = tile.statsProText
            local title, detail = tile.statsProTooltipProvider(tile)
            check(title and title ~= "" and title == pack[addon.hudLayout.modeLabels[mode]]
                and text:GetText() == title and detail and detail == pack[details[index]],
                locale .. " " .. mode .. " caption and explanation use the active language")
            check(text:GetUnboundedStringWidth() <= text:GetWidth() and text:GetWidth() <= tile:GetWidth(),
                locale .. " " .. mode .. " fits within its tile")
        end
    end
    local function expectMode(mode, saved)
        check(route:Get("displayMode") == mode and test.getDB("displayMode") == saved,
            mode .. " keeps the draft separate from the applied mode")
        for index, value in ipairs(modes) do
            local tile = env["StatsProLayoutMode" .. index]
            check(tile.statsProButtonRole == (value == mode and "choice" or "quiet"),
                mode .. " selection is reflected on the " .. value .. " tile")
        end
        check(env.StatsProLayoutCategories:IsVisible() == (mode == "split"),
            mode .. " updates category controls immediately")
    end
    expectMode("flat", "flat")
    for _, index in ipairs({ 2, 3, 4, 5, 1, 3 }) do
        fire(env["StatsProLayoutMode" .. index], "OnClick")
        expectMode(modes[index], "flat")
    end
    fire(env.StatsProLayoutEditorapply, "OnClick")
    expectMode("split", "split")
    fire(env.StatsProLayoutMode4, "OnClick")
    expectMode("horizontal", "split")
    fire(env.StatsProLayoutEditorcancel, "OnClick")
    expectMode("split", "split")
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
        fire(env.StatsProLayoutEditorapply, "OnClick")
        check(test.getDB("scale") == baseline and slider:GetValue() == 1.8,
            'failed scale preserves the saved value and pending slider thumb')
        check(main:GetScale() == baseline and defensive:GetScale() == baseline,
            'failed scale restores both panels, including a partially applied change')
        check(env.StatsProScaleSliderText:GetText() == string.format('%.1f', 1.8),
            'failed scale retains the pending slider caption')
        fire(env.StatsProLayoutEditorapply, 'OnClick')
        check(test.getDB('scale') == 1.8
            and main:GetScale() == 1.8 and defensive:GetScale() == 1.8,
            'retry applies the requested scale after a transient native failure')
        failingPanel.SetScale = nativeScale
        slider:SetValue(baseline)
        fire(env.StatsProLayoutEditorapply, 'OnClick')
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
    check(test.cachedUpdateInterval() == oldInterval, "pending interval is not used by the ticker")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    check(math.abs(test.cachedUpdateInterval() - 0.8) < 0.001, 'ticker applies the latest saved refresh interval')
    window.SwitchToTab(1)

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
    local settingKeys = { StatsProLabelStyleDropdown = 'labelStyle',
        StatsProTextOutlineDropdown = 'textOutlineStyle', StatsProTargetSnapshotDropdown = 'targetSnapshot' }
    for _, name in ipairs({ 'StatsProLabelStyleDropdown', 'StatsProTargetSnapshotDropdown',
        'StatsProTextOutlineDropdown', 'StatsProLanguageDropdown' }) do
        if not forever or name ~= 'StatsProTargetSnapshotDropdown' then
            addon.settingsUI.frame.SwitchToTab(name == 'StatsProTargetSnapshotDropdown' and 2 or 3)
            local dropdown = env[name]
            check(dropdown and dropdown.statsProTrigger:IsVisible(), name .. ' is reachable from its tab')
            clickField(dropdown)
            check(menu.openDropdown == dropdown and menu.frame:IsShown(), name .. ' opens owned menu')
            local dots = dropdown.statsProTrigger.statsProMenuDots
            check(#dots == 3 and dots[1].statsProColorRole == 'accent', 'open menu highlights its indicator')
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
            check(dots[1].statsProColorRole == 'textSecondary', 'closed menu returns to its resting color')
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
                    fire(alternative, 'OnClick')
                    if name == 'StatsProLabelStyleDropdown' or name == 'StatsProTargetSnapshotDropdown' then
                        check(test.getDB(settingKeys[name]) ~= expected, name .. ' selection stays in the layout draft')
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
    check(test.getDB('forceLocale') == 'ruRU' and test.profileState().root.account.forceLocale ~= 'ruRU',
        'owned language button previews selection')
    fire(env.StatsProLayoutEditorapply, 'OnClick')
    check(test.profileState().root.account.forceLocale == 'ruRU', 'Apply commits language selection')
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
-- Combat must release the fullscreen click catcher and restore the active
-- draft, even when the pointer is still over a temporary font or language.
for _, forever in ipairs({ false, true }) do
    local combat = false
    local env, addon, test = fixtures.loadStatsPro('enUS', {
        forever = forever, inCombatLockdown = function() return combat end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    local ui = addon.settingsUI
    ui.context.frame.SwitchToTab(3)
    local draft = ui.context.layoutDraft
    local stamina = not draft:Get('showStamina')
    assert(draft:Set('showStamina', stamina))
    local function enterCombat()
        combat = true
        env.__fireEvent('PLAYER_REGEN_DISABLED')
    end
    local function leaveCombat()
        combat = false
        env.__fireEvent('PLAYER_REGEN_ENABLED')
        env.__flushTimers(0)
    end
    local initialFont = test.panelFontState().mainAppliedFont
    local original = env.CopyTable(env.StatsProDB)
    for _, picker in ipairs({ ui.dropdownMenu, ui.fontPicker }) do
        local language = picker == ui.dropdownMenu
        local trigger = (language and env.StatsProLanguageDropdown or env.StatsProFontDropdown).statsProTrigger
        fire(trigger, 'OnClick')
        check(picker.frame:IsVisible() and picker.catcher:IsVisible(), 'popup opens outside combat')
        local row
        for _, button in ipairs(picker.buttons) do
            if (language and button.info and button.info.value == 'ruRU')
                or (not language and button.fontPath == 'Fonts\\ARIALN.TTF') then row = button end
        end
        fire(assert(row), 'OnEnter')
        check(language and ui.localization.previewLocale == 'ruRU' or not language and ui.fontPicker.previewedPath,
            'hover starts a temporary text preview')
        enterCombat()
        check(not picker.frame:IsShown() and not picker.catcher:IsShown(), 'combat releases the popup and click catcher')
        check(not ui.localization.previewActive and not ui.fontPicker.previewedPath
            and test.panelFontState().mainAppliedFont == initialFont, 'combat restores the HUD text')
        if trigger:IsEnabled() then fire(trigger, 'OnClick') end
        check(not picker.frame:IsShown() and not picker.catcher:IsShown(), 'text popup cannot reopen during combat')
        leaveCombat()
        check(ui.context.frame:IsVisible() and trigger:IsEnabled() and draft:Get('showStamina') == stamina
            and draft:IsDirty() and addon.presetRuntime.ValuesEqual(original, env.StatsProDB),
            'combat keeps the draft intact without committing any settings')
        fire(trigger, 'OnClick')
        check(picker.frame:IsVisible(), 'text popup is available again after combat')
        picker.Hide(addon)
    end

    ui.context.frame.SwitchToTab(1)
    local swatch = (forever and env.StatsProForeverMeleeCrit or env.StatsProCritCheck).statsProSwatch
    local picker = env.ColorPickerFrame
    local function preview(red)
        check(swatch:IsVisible() and swatch:IsEnabled(), 'crit swatch is available')
        fire(swatch, 'OnClick')
        env.__setColorPickerRGB(red, 0.4, 0.6)
        picker.swatchFunc()
        check(picker:IsVisible() and swatch.statsProColorWell.colorTexture.r == red, 'swatch previews the pending color')
    end
    preview(0.31)
    env.__acceptColorPicker()
    preview(0.57)
    enterCombat()
    check(not picker:IsShown() and not swatch.statsProActive and swatch.statsProColorWell.colorTexture.r == 0.31,
        'combat cancels only the pending color gesture')
    if swatch:IsEnabled() then fire(swatch, 'OnClick') end
    check(not picker:IsShown(), 'the swatch cannot reopen the picker in combat')
    leaveCombat()

    -- Another addon may take over the shared Blizzard picker before combat.
    preview(0.72)
    local callbacks = 0
    local function foreign() callbacks = callbacks + 1 end
    picker:SetupColorPickerAndShow({ swatchFunc = foreign, cancelFunc = foreign })
    local before = callbacks
    enterCombat()
    leaveCombat()
    check(callbacks == before and picker:IsShown() and picker.swatchFunc == foreign and picker.cancelFunc == foreign,
        'the foreign picker remains open and untouched')
    picker:Hide()
    check(draft:Color('crit').r == 0.31 and draft:Get('showStamina') == stamina
        and addon.presetRuntime.ValuesEqual(original, env.StatsProDB), 'the accepted draft survives both transitions')
    fire(env.StatsProLayoutEditorapply, 'OnClick')
    local settings = test.profileState().settings
    check(settings.colors.crit.r == 0.31 and settings.showStamina == stamina and not draft:HasPending(),
        'Apply still saves the original draft after combat')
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
    check(test.getDB('targetSnapshot') == 'raidNormal' and dropdown.dropdownText ~= 'Raid Normal (Unavailable)',
        'a replacement is not saved until Apply')
    fire(env.StatsProLayoutEditorcancel, 'OnClick')
    check(dropdown.dropdownText == 'Raid Normal (Unavailable)', 'Discard restores unavailable caption')
    check(menu.Show(addon, dropdown), 'target menu reopens after Discard')
    fire(current, 'OnClick')
    fire(env.StatsProLayoutEditorapply, 'OnClick')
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
    fire(env.StatsProLayoutEditorapply, 'OnClick')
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
                unitGUID = function() return 'Player-1-ONE' end,
                getSpecializationInfo = function() return 64, 'Frost', '', 0, 'DAMAGER', 4 end,
            })
            env.__fireEvent('PLAYER_ENTERING_WORLD')
            addon:OpenConfigMenu()
            addon.profileUI.OpenManager(true)
            local exchange, characters = env.StatsProProfileTransferButton, env.StatsProProfileSharingButton
            local code, how = exchange.statsProTooltipProvider(exchange)
            local own, linking = characters.statsProTooltipProvider(characters)
            check(code == exchange:GetText() and own == characters:GetText() and code ~= own,
                locale .. ' separates exchange codes and assignments')
            check(type(how) == 'string' and type(linking) == 'string' and how ~= linking,
                locale .. ' explains both recipients')
            characters:GetScript('OnClick')(characters)
            local copy = env.StatsProProfileCopyFromButton
            local hint = addon.profileUI.sharingHint
            check(not copy:IsShown() and not copy:IsEnabled() and hint:IsShown()
                and hint:GetText() == linking and linking == copy.statsProTooltipProvider(copy),
                locale .. ' explains a missing second character in place of unavailable actions')
            characters:GetScript('OnClick')(characters)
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
        forever = forever, sharedBaseline = true,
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
        check(region:GetFont() == baseline, 'names use the shared baseline in English Settings')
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
    local x, y, combat = 5, 194, false
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever,
        getCursorPosition = function() return x, y end,
        inCombatLockdown = function() return combat end,
        getAverageItemLevel = function() return 30, 28 end,
        foreverAPIs = { UnitStat = function(_, id) return 20, 20 + id end },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.displayMode, db.labelStyle, db.showStamina, db.showItemLevel = "flat", "full", true, true
    db.showOffensive, db.showDefensive, db.showTertiary = false, false, false
    db.showMainStat, db.showRepairCost, db.showDurability = false, false, false
    db.showStrength, db.showAgility, db.showIntellect, db.showSpirit = false, false, false, false
    db.splitItemLevel = true
    test.cacheSettings()
    addon.itemLevelRuntime.MarkDirty()
    check(addon:RunUpdateStatsSafe(), "sample two categories for the unified editor")
    addon:OpenConfigMenu()
    local context = addon.settingsUI.context
    context.switchToTab(2)
    local model = addon.hudLayout
    local function countPreviewMeasurements()
        -- Count the board geometry passes independently from the live draft.
        local styleMeasurement = model.StyleMeasurement
        local count, projected = 0, 0
        model.StyleMeasurement = function(panel, source)
            local name = panel.frame:GetName()
            if name:match("^StatsProLayoutMeasure%d$") then count = count + 1 end
            if name:match("^StatsProHUD%a+Draft$") then projected = projected + 1 end
            return styleMeasurement(panel, source)
        end
        model.RefreshPreview()
        model.StyleMeasurement = styleMeasurement
        check(projected == count and not model.previewErrors, "one draft projection per non-empty panel")
        return count
    end
    check(countPreviewMeasurements() == 1, "Flat measures only its visible panel")
    local primary = forever and "showStrength" or "showMainStat"
    local plain = model.Default()
    local blocks = {
        { sectionKey = "Character", layoutIDs = { primary, "showStamina" } },
        { sectionKey = "Gear", layoutIDs = { "showItemLevel" } },
    }
    local rows = model.CollectRows(blocks, "sectioned", {}, false, plain)
    check(not model.MoveRow(plain, rows, primary, "showStamina", false, true)
        and #plain.order == 0, "dropping into the original position keeps the layout clean")
    check(not model.MoveRow(plain, rows, "showItemLevel", "showStamina", false, true),
        "grouped layouts reject inserting a row inside a foreign category")
    check(model.MoveRow(plain, rows, "showItemLevel", primary, false, true),
        "a boundary accepts moving a whole category")
    rows = model.CollectRows(blocks, "sectioned", {}, false, plain)
    check(rows[1].id == "showItemLevel" and rows[2].id == primary and rows[3].id == "showStamina",
        "moving a category preserves the order of its rows")
    check(not model.Decode("C:0:6:@XX") and not model.Decode("R:0:6:|showStamina.v.15.0g")
        and not model.Decode("L:0:6:showBogus"), "invalid columns, unsnapped cells and unknown rows are rejected")
    check(not model.DecodePanels("R:0:6:~showStamina;R:0:6:~showStamina")
        and not model.DecodePanels(";R:0:6:~showStamina,showStamina")
        and not model.DecodePanels("R:0:6:^showStamina.%7Cunsafe;")
        and not model.DecodePanels("R:0:6:^showStamina.%00;"), "malformed assignments and names are rejected")
    local board = env.StatsProSplitBoard
    local geometryAvailable = true
    board.GetTop = function() if geometryAvailable then return 200 end end
    board.GetLeft, board.GetEffectiveScale = function() return 0 end, function() return 1 end
    context.scrollFrame.GetTop, context.scrollFrame.GetHeight = board.GetTop, function() return 200 end
    local first, second = env.StatsProSplitBoardMainRow1, env.StatsProSplitBoardMainRow2
    local stamina = first.handles.l
    -- Some HookScript implementations enable clicks when a mouse handler is
    -- added. Treat a full-board frame with such a hook as a mouse target even
    -- if it was created with mouse input disabled.
    env.AntraktWindowLayers.Focus(context.frame)
    for _, frame in ipairs({ board:GetChildren() }) do
        local coversStamina = frame.allPointsTarget == board and frame:IsVisible()
        local receivesClicks = frame:IsMouseEnabled() or frame.hooks.OnMouseDown
        check(not coversStamina or not receivesClicks or frame:GetFrameLevel() < stamina:GetFrameLevel(),
            "a focus hook cannot put a full-board frame over the Stamina cell")
    end
    local undo, apply, cancel = env.StatsProLayoutEditorundo, env.StatsProLayoutEditorapply, env.StatsProLayoutEditorcancel
    local rowGap, columnGap = env.StatsProLayoutEditorrowGap, env.StatsProLayoutEditorcolumnGap
    local function drag(control, toX, toY)
        control:GetScript("OnMouseDown")(control, "LeftButton")
        fire(control, "OnDragStart")
        x, y = toX, toY
        fire(control, "OnDragStop")
    end
    check(first.rowID == "showStamina" and second.rowID == "showItemLevel" and second.divider:IsShown(),
        "visual category separators do not change Flat order")
    local left, center, right = env.StatsProLayoutEditoralignLeft, env.StatsProLayoutEditoralignCenter, env.StatsProLayoutEditoralignRight
    check(left:IsVisible() and left:IsEnabled() and center:IsVisible() and right:IsVisible(),
        "alignment controls are available as soon as Layout opens")
    local _, _, _, valueRight = env.StatsProLayoutEditoralignValueRight:GetPoint()
    check(valueRight + env.StatsProLayoutEditoralignValueRight:GetWidth() <= env.StatsProSplitBoardMain.width,
        "the numeric alignment controls sit over the compact board")
    fire(left, "OnClick")
    check(first.handles.l.box.spec.align == "LEFT" and (db.hudLayout or "") == "",
        "default toolbar applies left alignment to labels in the draft")
    fire(undo, "OnClick")
    local edge = first.handles.v:IsShown() and first.handles.v or first.handles.r
    local nativeX = edge.cellX
    x, y = nativeX + 1, 200 - edge.cellY - 5
    edge:GetScript("OnMouseDown")(edge, "LeftButton")
    local pressX = x
    x = pressX - 2
    board:GetScript("OnUpdate")(board, 0.016)
    check(not board.IsDragging(), "movement below the cell drag threshold keeps the press eligible for a click")
    x = pressX - 3
    board:GetScript("OnUpdate")(board, 0.016)
    check(board.IsDragging(), "the cell drag starts at the shared threshold")
    x = pressX
    x = x - 12 * env.StatsProSplitBoardMain.fit
    board:GetScript("OnUpdate")(board, 0.016)
    local _, _, _, hitX = edge:GetPoint()
    local _, _, _, textX = edge.text:GetPoint()
    check(hitX == nativeX and textX < 0, "holding a value moves its text without moving the mouse hit target")
    edge:GetScript("OnMouseUp")(edge, "LeftButton")
    check(edge.cellX < nativeX, "a value can move left with the default column gap")
    fire(undo, "OnClick")
    x, y = edge.cellX + 1, 200 - edge.cellY - 5
    drag(edge, x + 12 * env.StatsProSplitBoardMain.fit, y)
    check(edge.cellX > nativeX, "a value can move right into the workspace margin")
    fire(undo, "OnClick")
    x, y = 12, 194
    first:GetScript("OnMouseDown")(first, "LeftButton")
    y = 192
    board:GetScript("OnUpdate")(board, 0.016)
    check(not board.IsDragging(), "the row background uses the same drag threshold as a cell")
    y = 160
    board:GetScript("OnUpdate")(board, 0.016)
    local ghost = env.StatsProLayoutRowGhost
    check(ghost:IsShown() and not ghost:IsMouseEnabled() and ghost.background:GetWidth() == first:GetWidth(),
        "dragging the row background previews the full row without becoming a mouse target")
    check(ghost.labels.l:GetText() == first.label:GetText()
        and ghost.labels[edge == first.handles.v and "v" or "r"]:GetText() == edge.text:GetText(),
        "the row preview contains both the stat label and its value")
    local _, _, _, _, previewY = ghost:GetPoint()
    check(ghost.edge:IsShown() and previewY == -second.boardTop
        and second.previewShift == -env.StatsProSplitBoardMain.pitch and first:GetAlpha() == 0,
        "the dragged row docks in the final slot and the adjacent row makes space")
    x = -10
    board:GetScript("OnUpdate")(board, 0.016)
    check(not ghost.edge:IsShown() and second.previewShift == 0 and first:GetAlpha() > 0,
        "moving outside the board clears the slot preview")
    x = 12
    board:GetScript("OnUpdate")(board, 0.016)
    check(first.rowID == "showStamina", "the row remains in place until the drop")
    first:GetScript("OnMouseUp")(first, "LeftButton")
    check(not ghost:IsShown() and first:GetAlpha() == 1, "dropping clears the row preview and restores the source")
    check(first.rowID == "showItemLevel" and (db.hudLayout or "") == "", "row drag reorders the draft only")
    fire(undo, "OnClick")
    check(first.rowID == "showStamina", "Undo restores row order")
    local nameCell = first.handles.l
    x, y = nameCell.cellX + 1, 200 - nameCell.cellY - 5
    drag(nameCell, x, 160)
    check(first.rowID == "showItemLevel", "dragging the name vertically reorders its row")
    fire(undo, "OnClick")
    x, y = nameCell.cellX + 1, 200 - nameCell.cellY - 5
    -- Mouse release still renames when no board geometry is available to the drag handler.
    geometryAvailable = false
    for _ = 1, 2 do
        nameCell:GetScript("OnMouseDown")(nameCell, "LeftButton")
        nameCell:GetScript("OnMouseUp")(nameCell, "LeftButton")
    end
    geometryAvailable = true
    local input = env.StatsProSplitName
    check(input:IsShown(), "double-clicking the name edits it in the same board")
    input:SetText("|cff000000unsafe")
    fire(input, "OnEnterPressed")
    check(input:IsShown(), "markup is rejected")
    input:SetText("My Stamina")
    fire(input, "OnEnterPressed")
    check(first.label:GetText():find("My Stamina", 1, true) and (db.hudLayout or "") == "",
        "rename is visible before saving")
    rowGap:SetValue(4)
    fire(env.StatsProLayoutEditorreset, "OnClick")
    fire(env.StatsProSettingsSecondary, "OnClick")
    check(rowGap:GetValue() == 0 and first.label:GetText():find("My Stamina", 1, true),
        "spacing reset keeps custom names")
    fire(undo, "OnClick")
    check(rowGap:GetValue() == 4, "spacing reset is one reversible edit")
    fire(env.StatsProLayoutEditorreset, "OnClick")
    fire(env.StatsProSettingsPrimary, "OnClick")
    check(not first.label:GetText():find("My Stamina", 1, true), "Reset Layout restores the default name")
    columnGap:SetValue(24)
    rowGap:SetValue(3)
    check(env.StatsProSplitBoardMain.pitch == 26 and apply:IsEnabled(), "spacing is edited in place")
    local handle = first.handles.v:IsShown() and first.handles.v or first.handles.r
    local oldX = handle.cellX
    local outer = context.scrollFrame
    local originalWheel = outer:GetScript("OnMouseWheel")
    local wheelDelta
    outer:SetScript("OnMouseWheel", function(_, delta) wheelDelta = delta end)
    handle:GetScript("OnMouseWheel")(handle, -1)
    check(wheelDelta == -1, "wheel over a cell still scrolls the Layout tab")
    outer:SetScript("OnMouseWheel", originalWheel)
    x, y = handle.cellX + 1, 200 - handle.cellY - 5
    drag(handle, -10, y)
    check(handle.cellX == oldX, "dropping outside the panel keeps the original cell slot")
    x, y = handle.cellX + 1, 200 - handle.cellY - 5
    drag(handle, x - 16 * env.StatsProSplitBoardMain.fit, y)
    check(handle.cellX < oldX, "dragging an individual value snaps it into a valid open slot")
    local update = addon.RunUpdateStatsSafe
    addon.RunUpdateStatsSafe = function() return false end
    fire(apply, "OnClick")
    addon.RunUpdateStatsSafe = update
    check((db.hudLayout or "") == "" and apply:IsEnabled(), "failed Apply keeps saved settings and the draft")
    combat = true
    fire(apply, "OnClick")
    check((db.hudLayout or "") == "", "Apply cannot write in combat")
    combat = false
    fire(apply, "OnClick")
    local saved = assert(addon.hudLayout.DecodePanels(db.hudLayout))
    local slot = handle == first.handles.v and "v" or "r"
    check(saved.rowGap == 3 and saved.columnGap == 24 and saved.cells.showStamina[slot].x == -16,
        "Apply persists spacing and the snapped cell offset")
    check(board:IsVisible() and not apply:IsEnabled(), "Apply stays in the same editor")

    context.layoutDraft:Set("displayMode", "split")
    check(env.StatsProLayoutCategories:IsVisible() and env.StatsProSplitBoardSide:IsVisible(),
        "Split adds its panel and category controls in place")
    check(countPreviewMeasurements() == 2, "Split measures both visible panels")
    local right = env.StatsProSplitBoardSideRow1
    context.layoutDraft:Set("displayMode", "flat")
    check(countPreviewMeasurements() == 1 and not right:IsShown() and not right.handles.l:IsShown()
        and right.rowID == nil, "Flat clears pooled side rows without measuring them")
    check(not env.StatsProLayoutEditoralignValueSideCenter:IsVisible(), "Flat hides the side toolbar")
    context.layoutDraft:Set("displayMode", "split")
    check(right:IsVisible() and right.rowID == "showItemLevel" and countPreviewMeasurements() == 2,
        "returning to Split remeasures and restores the side rows")
    local sideCenter = env.StatsProLayoutEditoralignValueSideCenter
    check(sideCenter:IsVisible() and center:IsVisible() and env.StatsProLayoutEditoralignValueCenter:IsVisible(),
        "both Split panels expose label and value alignment at the same time")
    local _, _, _, sx = sideCenter:GetPoint()
    check(sideCenter:IsVisible() and sx >= env.StatsProSplitBoardSide.x
        and sx + sideCenter:GetWidth() <= env.StatsProSplitBoardSide.x + env.StatsProSplitBoardSide.width,
        "Split opens the alignment strip above the focused column")
    check(env.StatsProLayoutEditoralignSideCenter:IsVisible() and sideCenter:IsVisible(),
        "choosing a numeric alignment never hides label actions")
    local beforeAlign = first.label.justifyH
    fire(env.StatsProLayoutEditoralignSideCenter, "OnClick")
    check(right.label.justifyH == "CENTER" and first.label.justifyH == beforeAlign,
        "a direct side toolbar click changes only its own labels")
    fire(undo, "OnClick")
    x, y = 5, 165
    drag(first, 260, 174)
    check(right.rowID == "showStamina" and not first:IsShown(), "a row can be assigned to the side by dragging")
    fire(undo, "OnClick")
    check(first:IsShown() and right.rowID == "showItemLevel", "Undo restores both panels after moving a row")
    local splitName = first.handles.l
    x, y = splitName.cellX + 1, 200 - splitName.cellY - 5
    drag(splitName, 260, 174)
    check(right.rowID == "showStamina" and not first:IsShown(), "dragging a name across Split moves its row")
    fire(undo, "OnClick")
    local sideValue = right.handles.v:IsShown() and right.handles.v or right.handles.r
    x, y = env.StatsProSplitBoardSide.x + sideValue.cellX + 1, 200 - sideValue.cellY - 5
    sideValue:GetScript("OnMouseDown")(sideValue, "LeftButton")
    sideValue:GetScript("OnMouseUp")(sideValue, "LeftButton")
    fire(sideCenter, "OnClick")
    rowGap:SetValue(6)
    fire(apply, "OnClick")
    local mainLayout, sideLayout = addon.hudLayout.DecodePanels(db.hudLayout)
    check(db.displayMode == "split" and mainLayout.rowGap == 3 and sideLayout.rowGap == 6,
        "spacing belongs to the panel selected on the board")
    check(addon.hudLayout.ColumnAlignment(sideLayout, sideValue == right.handles.v and "v" or "r") == "CENTER",
        "alignment applies to the selected column of the selected panel")
    rowGap:SetValue(7)
    fire(cancel, "OnClick")
    check(rowGap:GetValue() == 6 and not apply:IsEnabled(), "Cancel restores the committed draft in place")
    rowGap:SetValue(8)
    addon.profileRuntime.activationCount = addon.profileRuntime.activationCount + 1
    fire(apply, "OnClick")
    check(not apply:IsEnabled() and addon.hudLayout.DecodePanels(db.hudLayout).rowGap == 3,
        "an older profile draft cannot write after context changes")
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
    context.scrollFrame.GetTop = function() return 200 end
    context.scrollFrame.GetHeight = function() return 200 end
    local rowBoard = env.StatsProSplitBoard
    rowBoard.GetTop, rowBoard.GetLeft, rowBoard.GetEffectiveScale = function() return 200 end, function() return 0 end, function() return 1 end
    local stat, repair = env.StatsProSplitBoardMainRow1, env.StatsProSplitBoardMainRow2
    check(stat.rowID == "showStamina" and repair.rowID == "showRepairCost",
        "the main board has a stat and a repair row")
    check(stat.rating:GetText() == "" and stat.value:GetText() ~= "" and stat.value.justifyH == "LEFT",
        "percentage-only content uses the Values alignment in the Split board")
    check(repair.value.justifyH == "RIGHT", "the repair amount matches its fixed right-aligned HUD column")
    local value = stat.handles.v
    x, y = value.cellX + 1, 200 - value.cellY - 5
    value:GetScript("OnMouseDown")(value, "LeftButton")
    value:GetScript("OnMouseUp")(value, "LeftButton")
    fire(env.StatsProLayoutEditoralignValueCenter, "OnClick")
    check(stat.value.justifyH == "CENTER" and stat.label.justifyH == "RIGHT" and repair.value.justifyH == "RIGHT",
        "aligning a stat's numeric content leaves labels and the repair amount in place")
    check(env.StatsProLayoutEditoralignLeft:IsVisible() and env.StatsProLayoutEditoralignValueCenter:IsVisible(),
        "each column can be aligned while a number stays selected")
    fire(env.StatsProLayoutEditoralignLeft, "OnClick")
    check(stat.label.justifyH == "LEFT" and stat.value.justifyH == "CENTER",
        "the separate label controls work while a number is selected")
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
    check(settings:GetWidth() == 500 and settings:GetHeight() == 320 and fits(settings),
        "small screens fit the Settings shell while preserving its internal dimensions")
    local function verifySharedActions(tab, ui, key)
        context.switchToTab(tab)
        fire(ui.disclosure, "OnClick")
        fire(ui.buttons[key], "OnClick")
        local points = context.scrollFrame.points
        local available = settings:GetHeight() + points[1][3] - points[2][3]
        check(ui.actions:IsVisible() and ui.warning.statsProWarningSurface:IsVisible()
            and ui.apply:IsVisible() and ui.cancel:IsVisible() and available >= ui.buttons[key]:GetHeight(),
            "a full card fits above the shared-profile actions")
        fire(ui.cancel, "OnClick")
    end
    verifySharedActions(1, context.statsTab.quickSetupView, "tank")
    verifySharedActions(3, addon.appearancePresets.ui, "midnight")
    context.switchToTab(2)
    local shellScale = settings:GetScale()
    local scroll = context.scrollFrame
    local footer = env.StatsProLayoutActions
    scroll:SetVerticalScroll(25)
    addon.settingsUI.SaveActiveScroll()
    env.UIParent:SetSize(320, 230)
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


-- Combat leaves the editor open for inspection, but its draft is paused.
for _, forever in ipairs({ false, true }) do
    local combat = false
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, inCombatLockdown = function() return combat end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local frame = addon.settingsUI.frame
    local apply, undo, discard = env.StatsProLayoutEditorapply, env.StatsProLayoutEditorundo, env.StatsProLayoutEditorcancel
    local lock = env.StatsProLockCheck
    local saved = test.profileState().settings
    local old = saved.isLocked
    lock:SetChecked(not old)
    fire(lock, "OnClick")
    local stamina = forever and env.StatsProForeverStamina or env.StatsProStaminaCheck
    local dodge = forever and env.StatsProForeverDodge or env.StatsProDodgeCheck
    local dependency = addon.settingsDesign.DisabledControlTooltip(dodge)
    check(dependency and not dodge:IsEnabled(), "the inactive defensive category starts blocked")
    local controls = {
        apply, undo, discard, lock, stamina, stamina.statsProSwatch, env.StatsProLayoutMode3,
        env.StatsProScaleSlider, env.StatsProRefreshSlider, env.StatsProLayoutEditorrowGap,
        env.StatsProFontSlider, env.StatsProLanguageDropdown.statsProTrigger,
    }
    for _, control in ipairs(controls) do check(control:IsEnabled(), "draft controls start enabled") end
    frame.SwitchToTab(1)
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    for _, control in ipairs(controls) do
        check(not control:IsEnabled() and addon.settingsDesign.DisabledControlTooltip(control)
            == "Profile changes are unavailable during combat.", "a paused control explains its combat restriction")
    end
    test.setSettingsContextBlockedForSmoke(true)
    check(addon.settingsDesign.DisabledControlTooltip(lock) == "Waiting for a safe profile context.",
        "pending profile context takes precedence over combat")
    test.setSettingsContextBlockedForSmoke(false)
    check(not lock:IsEnabled(), "resolving the profile cannot bypass combat")
    fire(apply, "OnClick")
    check(saved.isLocked == old and lock:GetChecked() ~= old, "combat cannot apply or discard a pending change")
    local search = env.StatsProStatsSearch
    search:SetText("Stamina")
    fire(search, "OnTextChanged")
    check(stamina:IsVisible() and not env.StatsProRepairCostCheck:IsVisible()
        and env.StatsProStatsOnlyEnabled:IsEnabled(), "search remains usable during combat")
    fire(env.StatsProStatsSearchClear, "OnClick")
    frame.SwitchToTab(2)
    check(lock:IsVisible() and not lock:IsEnabled(), "tab changes retain the combat gate")
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    for _, control in ipairs(controls) do check(control:IsEnabled(), "draft controls reopen after combat") end
    check(not dodge:IsEnabled() and not dodge.statsProSwatch:IsEnabled()
        and addon.settingsDesign.DisabledControlTooltip(dodge) == dependency, "combat exit preserves row dependencies")
    fire(undo, "OnClick")
    check(lock:GetChecked() == old and not apply:IsEnabled(), "Undo works and a clean draft still blocks Apply")
    fire(env.StatsProLayoutEditorredo, "OnClick")
    fire(apply, "OnClick")
    check(saved.isLocked ~= old and not apply:IsEnabled(), "the paused edit can be redone and saved")
end

print('Settings menus: ' .. checks .. ' checks passed')
