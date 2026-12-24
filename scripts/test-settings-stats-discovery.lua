local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")

local function fire(control, event)
    if control.scripts[event] then control.scripts[event](control) end
    for _, hook in ipairs(control.hooks[event] or {}) do hook(control) end
end

local function query(input, text)
    input:SetText(text)
    fire(input, "OnTextChanged")
end

local function toggle(control, checked)
    control:SetChecked(checked)
    fire(control, "OnClick")
end

local function openStats(addon, env)
    addon:OpenConfigMenu()
    local frame = addon.settingsUI.frame
    assert(frame:IsVisible() and frame.activeTabIndex == 2, "fresh Settings opens My HUD")
    frame.SwitchToTab(1)
    assert(frame.activeTabIndex == 1 and env.StatsProStatsSearch:IsVisible(), "All stats exposes search")
    return addon.settingsUI.context.layoutDraft
end

local function point(frame)
    local _, relative, anchor, x, y = frame:GetPoint()
    if type(relative) == "number" then return relative, anchor end
    return x, y
end

for _, forever in ipairs({ false, true }) do
    local primaryStat = 4
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever,
        unitClassToken = "MAGE",
        unitGUID = function() return "Player-StatsDiscovery" end,
        specIndex = 1, specID = 64,
        getSpecializationInfo = function() return 64, "Frost", nil, nil, "DAMAGER", primaryStat end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    local rowKey = forever and "showMeleeCrit" or "showCrit"
    db.showOffensive, db[rowKey], db.showStamina = true, true, false
    db.hideZeroOffensive = true
    db.showDurability, db.useAutoColorDurability, db.useWorstDurability = true, false, true
    test.cacheSettings()
    local draft = openStats(addon, env)
    local apply, discard = env.StatsProLayoutEditorapply, env.StatsProLayoutEditorcancel
    local searchKey = addon.settingsUI.StatsSearchKey
    assert(searchKey("HÂTE") == "hate" and searchKey("ВКЛЮЧЁННЫЙ") == "включенный"
        and searchKey("急速") == "急速", "search folds case and accents without breaking CJK text")

    local input, enabled, clear = env.StatsProStatsSearch, env.StatsProStatsOnlyEnabled, env.StatsProStatsSearchClear
    local empty = env.StatsProStatsNoMatches
    local crit = forever and env.StatsProForeverMeleeCrit or env.StatsProCritCheck
    local stamina = forever and env.StatsProForeverStamina or env.StatsProStaminaCheck
    do
        -- A search result owns one full row. An unusually long translated
        -- name may need more space than the normal two-column layout.
        local text = crit.statsProText
        local getWidth, column = text.GetStringWidth, text:GetWidth()
        local measured = 224
        text.GetStringWidth = function() return measured end
        query(input, "crit")
        assert(crit:IsShown() and text:GetWidth() >= 224, "a search result has room to read a long stat name")
        query(input, "")
        measured = 800
        query(input, "crit")
        local g = addon.settingsDesign.tokens.geometry
        local occupied = crit:GetWidth() + g.checkboxLabelGap + text:GetWidth() + 6 + g.swatchSize
        assert(occupied < addon.settingsUI.context.scrollChildWidth - 136,
            "even the longest label leaves a separate area for a reason")
        text.GetStringWidth = getWidth
        query(input, "")
        assert(text:GetWidth() == column, "clearing search restores both swatch columns")
        if forever then
            local short = env.StatsProForeverManaRegen.statsProText
            local long = env.StatsProForeverCastingManaRegenMP5.statsProText
            local oldShort, oldLong = short:GetWidth(), long:GetWidth()
            local measure = long.GetStringWidth
            long.GetStringWidth = function() return 224 end
            query(input, "mana")
            assert(short:GetWidth() == long:GetWidth() and short:GetWidth() >= 224,
                "results from both columns share the same swatch position")
            query(input, "absolutely no matches")
            long.GetStringWidth = measure
            query(input, "")
            assert(short:GetWidth() == oldShort and long:GetWidth() == oldLong,
                "a no-match search does not leave any widened labels")
        end
    end
    local master = forever and env.StatsProForeveroffensiveMaster or env.StatsProOffensiveCheck
    local hideZero = forever and env.StatsProForeveroffensiveHideZero or env.StatsProHideZeroOffCheck
    local durability, autoColor, worst = env.StatsProDurabilityCheck, env.StatsProAutoColorCheck, env.StatsProWorstDurCheck
    local quick = env.StatsProConfigFrame.tabContents[1].quickSetupView
    fire(quick.disclosure, "OnClick")
    assert(quick.buttons.compact:IsVisible() and quick.buttons.compact:IsEnabled(), "preset is available")
    fire(quick.buttons.compact, "OnClick")
    assert(quick.apply:IsVisible() and addon.hudPresets.session and stamina:IsEnabled()
        and not stamina:GetChecked(), "the Compact preview leaves Stamina available to add")
    toggle(stamina, true)
    assert(not addon.hudPresets.session and not db.showStamina and draft:Get("showStamina") and draft:IsDirty(),
        "a manual checkbox exits the role preview but still needs Apply")
    fire(discard, "OnClick")
    assert(not draft:IsDirty() and not db.showStamina and not stamina:GetChecked(),
        "Discard restores the saved stat even after a role preview")
    -- A filtered swatch edits the same draft as the row checkbox. The
    -- native picker's OK accepts one edit, not the whole profile.
    local swatch = crit.statsProSwatch
    local savedRed = draft:Color("crit").r
    local function checkSwatches(red, message)
        assert(swatch.statsProColorWell.colorTexture.r == red, message)
        if forever then
            assert(env.StatsProForeverRangedCrit.statsProSwatch.statsProColorWell.colorTexture.r == red
                and env.StatsProForeverSpellCrit.statsProSwatch.statsProColorWell.colorTexture.r == red,
                "all three Forever crit swatches must agree: " .. message)
        end
    end
    local function previewColor(red)
        assert(swatch:IsVisible() and swatch:IsEnabled())
        fire(swatch, "OnClick")
        assert(env.ColorPickerFrame:IsShown())
        env.__setColorPickerRGB(red, 0.41, 0.51)
        env.ColorPickerFrame.swatchFunc()
        checkSwatches(red, "the native picker previews its color")
    end
    local function chooseColor(red)
        previewColor(red)
        env.__acceptColorPicker()
        checkSwatches(red, "the accepted draft keeps the new color")
        assert(draft:IsDirty() and draft:Color("crit").r == red and db.colors.crit.r == savedRed,
            "accepting a swatch previews the color until Apply")
    end
    if not quick.buttons.compact:IsVisible() then fire(quick.disclosure, "OnClick") end
    fire(quick.buttons.compact, "OnClick")
    assert(addon.hudPresets.session, "Compact is pinned again")
    chooseColor(0.31)
    assert(not addon.hudPresets.session, "a manual color change leaves the role preview")
    previewColor(0.35)
    addon.profileRuntime.RefreshConfigControls()
    checkSwatches(0.35, "refresh keeps the pending color on all matching swatches")
    assert(env.ColorPickerFrame:IsShown() and draft:Color("crit").r == 0.31 and db.colors.crit.r == savedRed)
    env.__cancelColorPicker()
    checkSwatches(0.31, "picker Cancel restores the accepted draft color")
    assert(draft:Color("crit").r == 0.31 and db.colors.crit.r == savedRed)
    previewColor(0.57)
    query(input, "stamina")
    assert(not swatch:IsVisible() and not env.ColorPickerFrame:IsShown(),
        "filtering out the color owner closes its unfinished picker")
    fire(clear, "OnClick")
    checkSwatches(0.31, "filtering restores the accepted color on every matching swatch")
    assert(draft:Color("crit").r == 0.31 and db.colors.crit.r == savedRed)
    fire(discard, "OnClick")
    checkSwatches(savedRed, "Discard restores the saved color after the picker closes")
    assert(not draft:IsDirty())
    if quick.buttons.compact:IsVisible() then fire(quick.disclosure, "OnClick") end
    local originalHeight = addon.settingsUI.context.statsTab.contentHeight
    local originalX, originalY = point(stamina)
    assert(crit:IsShown() and stamina:IsShown() and master:IsShown() and not clear:IsShown() and not empty:IsShown())

    query(input, "show offensive stats")
    assert(master:IsShown() and not crit:IsShown() and not empty:IsShown(), "search finds the category control itself")
    query(input, "hide zero")
    assert(hideZero:IsShown() and master:IsShown() and not crit:IsShown() and not empty:IsShown(),
        "search finds Hide Zero controls and keeps each category control within reach")
    toggle(master, false)
    assert(master:IsShown() and hideZero:IsShown(), "search keeps the switch for an inactive category")
    toggle(master, true)
    toggle(enabled, true)
    assert(hideZero:IsShown(), "enabled-only keeps a checked control")
    toggle(hideZero, false)
    assert(not hideZero:IsShown(), "enabled-only immediately removes an unchecked group option")
    assert(db.hideZeroOffensive and not draft:Get("hideZeroOffensive") and draft:IsDirty(),
        "a filtered group option stays in the shared draft until Apply")
    local undo = env.StatsProLayoutEditorundo
    assert(undo:IsVisible() and undo:IsEnabled(), "Undo is available on All stats")
    fire(undo, "OnClick")
    assert(not draft:IsDirty() and hideZero:IsShown() and hideZero:GetChecked() and db.hideZeroOffensive,
        "Undo refreshes enabled-only immediately")
    toggle(hideZero, false)
    assert(discard:IsVisible() and discard:IsEnabled(), "Discard is available on All stats")
    fire(discard, "OnClick")
    assert(not draft:IsDirty() and hideZero:IsShown() and hideZero:GetChecked() and db.hideZeroOffensive,
        "Discard restores matching rows without clearing the filter")
    fire(clear, "OnClick")
    query(input, "iLvl")
    assert(env.StatsProItemLevelCheck:IsShown() and not crit:IsShown(), "search accepts the item-level HUD label")
    if forever then
        query(input, "HP5")
        assert(env.StatsProForeverHealthRegenHP5:IsShown() and not env.StatsProForeverHealthRegen:IsShown(),
            "HP5 matches five-second health regeneration")
        query(input, "MP5")
        assert(env.StatsProForeverManaRegenMP5:IsShown() and env.StatsProForeverCastingManaRegenMP5:IsShown()
            and not env.StatsProForeverManaRegen:IsShown(), "MP5 matches five-second mana regeneration in both modes")
        query(input, "Cri Ran")
        assert(env.StatsProForeverRangedCrit:IsShown() and not crit:IsShown(), "search accepts the short HUD label")
    else
        query(input, "show intellect")
        assert(env.StatsProMainStatCheck:IsShown() and not stamina:IsShown(), "search finds the actual current primary stat")
        primaryStat = nil
        addon.profileRuntime.RefreshConfigControls()
        assert(not env.StatsProMainStatCheck:IsShown(), "search discards a primary alias once the client cannot resolve it")
        primaryStat = 4
        addon.profileRuntime.RefreshConfigControls()
        assert(env.StatsProMainStatCheck:IsShown(), "search recovers the alias without retyping the query")
        query(input, "Agility")
        assert(not env.StatsProMainStatCheck:IsShown(), "search does not substitute a different primary stat")
    end

    query(input, forever and " STRIKE CRITICAL MELEE " or "STRIKE CRITICAL")
    assert(crit:IsShown() and crit.statsProSwatch:IsShown() and master:IsShown(), "search keeps a real stat and its category control")
    assert(not stamina:IsShown() and not stamina.statsProSwatch:IsShown(), "unmatched stat and its swatch disappear together")
    assert(addon.settingsUI.context.statsTab.contentHeight < originalHeight, "results compress the scroll child")
    assert(clear:IsShown() and not empty:IsShown())
    assert(db.showOffensive and db[rowKey] and not db.showStamina, "search does not write profile settings")

    toggle(master, false)
    assert(master:IsShown() and crit:IsShown() and not crit:IsEnabled(), "search keeps the switch to enable its inactive category")
    fire(discard, "OnClick")
    assert(master:GetChecked() and crit:IsEnabled() and crit:IsShown() and not draft:IsDirty(),
        "Discard restores filtered child dependencies together with the master")
    toggle(master, false)
    toggle(enabled, true)
    assert(not master:IsShown() and not crit:IsShown() and empty:IsShown(), "enabled-only excludes an inactive category with a saved checked stat")
    addon.settingsUI.frame:Hide()
    addon:OpenConfigMenu()
    assert(master:GetChecked() and crit:IsEnabled() and draft:Get("showOffensive")
        and crit:IsVisible() and not empty:IsShown(), "reopening refreshes the group, its children and the active filter")
    toggle(master, false)
    assert(db.showOffensive and not draft:Get("showOffensive") and db[rowKey] and draft:Get(rowKey),
        "a disabled category preserves both draft and saved row choices")
    fire(clear, "OnClick")
    assert(input:GetText() == "" and not enabled:GetChecked() and not empty:IsShown() and not clear:IsShown())
    local restoredX, restoredY = point(stamina)
    assert(restoredX == originalX and restoredY == originalY, "clear restores the saved geometry of unfiltered controls")
    assert(addon.settingsUI.context.statsTab.contentHeight == originalHeight, "clear restores the original content height")

    toggle(master, true)
    toggle(enabled, true)
    assert(crit:IsShown() and not stamina:IsShown(), "enabled-only reads settings rather than the sample HUD")
    assert(durability:IsShown() and not autoColor:IsShown() and worst:IsShown(),
        "enabled-only respects each durability option and its parent")
    chooseColor(0.32)
    toggle(durability, false)
    assert(not worst:IsShown() and db.useWorstDurability, "disabled durability preserves its saved options")
    toggle(crit, false)
    assert(not crit:IsShown() and not draft:Get(rowKey) and db[rowKey],
        "a disabled result disappears immediately from enabled-only without committing")
    assert(db.showDurability and not draft:Get("showDurability") and draft:Get("useWorstDurability"),
        "drafting durability does not overwrite its saved options")
    addon.settingsUI.frame.SwitchToTab(2)
    assert(draft:IsDirty() and not draft:Get(rowKey), "My HUD uses the All stats draft")
    addon.settingsUI.frame.SwitchToTab(1)
    assert(not crit:IsShown() and enabled:GetChecked(), "returning keeps the filter and draft")
    assert(apply:IsVisible() and apply:IsEnabled(), "Apply is available on All stats")
    fire(apply, "OnClick")
    assert(not draft:IsDirty() and not db[rowKey] and not db.showDurability and db.useWorstDurability,
        "Apply commits the rows together and keeps inactive child options")
    assert(db.colors.crit.r == 0.32 and db.colors.crit.g == 0.41 and db.colors.crit.b == 0.51,
        "Apply commits the filtered color and visibility changes together")
    checkSwatches(0.32, "Apply keeps all swatches in sync even for filtered-out rows")
    fire(clear, "OnClick")
    assert(crit:IsShown() and stamina:IsShown())
    query(input, "[]%")
    assert(empty:IsShown() and not crit:IsShown(), "queries are literal and an empty result is explained")

    addon.settingsUI.frame.SwitchToTab(3)
    local language = env.StatsProLanguageDropdown
    assert(addon.settingsUI.dropdownMenu.Show(addon, language), "language selector opens")
    local russian
    for _, button in ipairs(addon.settingsUI.dropdownMenu.buttons) do
        if button:IsShown() and button.info and button.info.value == "ruRU" then
            russian = button
            break
        end
    end
    fire(assert(russian, "Russian option exists"), "OnClick")
    assert(test.getDB("forceLocale") == "ruRU", "language actually changed")
    addon.settingsUI.frame.SwitchToTab(1)
    query(input, "ВЫНОСЛИВОСТЬ")
    assert(stamina:IsShown() and not crit:IsShown() and not empty:IsShown(), "search finds uppercase Cyrillic text")
    if not forever then
        query(input, "ИНТЕЛЛЕКТ")
        assert(env.StatsProMainStatCheck:IsShown() and not stamina:IsShown(), "the active primary stat alias is localized")
    end
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.displayMode, db.showStamina = "flat", true
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    local draft = openStats(addon, env)
    local input = env.StatsProStatsSearch
    local stamina = forever and env.StatsProForeverStamina or env.StatsProStaminaCheck
    local function rename(text)
        addon.settingsUI.frame.SwitchToTab(2)
        local row
        for _, item in ipairs(env.StatsProSplitBoardMain.pool) do
            if item.rowID == "showStamina" then row = item end
        end
        assert(row and row:IsVisible())
        row:GetScript("OnClick")(row, "LeftButton")
        fire(env.StatsProLayoutRename, "OnClick")
        local editor = env.StatsProSplitName
        assert(editor:IsVisible())
        editor:SetText(text)
        fire(editor, "OnEnterPressed")
        assert(draft:CustomName("showStamina") == text)
        addon.settingsUI.frame.SwitchToTab(1)
    end
    rename("Vigor")
    query(input, "vigor")
    assert(stamina:IsVisible(), "All stats finds a pending name from My HUD")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    assert(stamina:IsVisible(), "Apply preserves the matching name")
    rename("Vitality")
    assert(not stamina:IsVisible(), "a pending rename replaces the saved name in the current search")
    query(input, "vitality")
    assert(stamina:IsVisible(), "the replacement name is already searchable")
    fire(env.StatsProLayoutEditorundo, "OnClick")
    assert(not stamina:IsVisible(), "Undo refreshes the same query")
    fire(env.StatsProLayoutEditorredo, "OnClick")
    assert(stamina:IsVisible(), "Redo makes the pending name searchable again")
    fire(env.StatsProLayoutEditorcancel, "OnClick")
    assert(not stamina:IsVisible(), "Discard removes the pending alias from search")
    query(input, "vigor")
    assert(stamina:IsVisible(), "Discard restores the saved alias")

    -- Settings reopens on the previous tab, before My HUD builds a new draft.
    rename("OnlyUnsaved")
    query(input, "onlyunsaved")
    assert(stamina:IsVisible())
    addon.settingsUI.frame:Hide()
    addon:OpenConfigMenu()
    assert(input:IsVisible() and not draft:IsDirty())
    assert(not stamina:IsVisible(), "reopening Settings refreshes the current query after a pending rename")
    query(input, "vigor")
    assert(stamina:IsVisible(), "search on reopen uses the saved alias without visiting My HUD")
    query(input, "onlyunsaved")
    assert(not stamina:IsVisible(), "closing Settings drops the unsaved alias from search")
end

for _, forever in ipairs({ false, true }) do
    local env, addon = fixtures.loadStatsPro("frFR", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    openStats(addon, env)
    local input = env.StatsProStatsSearch
    local haste = forever and env.StatsProForeverMeleeHaste or env.StatsProHasteCheck
    query(input, "Hâte")
    assert(haste:IsShown(), "search finds the composed French stat label")
    query(input, "HA\204\130TE")
    assert(haste:IsShown(), "pasted decomposed text finds the same French stat label")

    local normalize = addon.settingsUI.StatsSearchKey
    assert(normalize("ВКЛЮЧЕ\204\136ННЫИ\204\134") == normalize("ВКЛЮЧЁННЫЙ"),
        "decomposed Cyrillic matches the same composed spelling")
    assert(normalize("急速") == "急速" and normalize("Й") ~= normalize("И")
        and normalize("B\204\131") == "b\204\131", "unmapped text remains distinct")
end

print("Stats search and enabled-only regressions passed for Retail and Forever")
