local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")

local function fire(control, event, ...)
    if control.scripts[event] then control.scripts[event](control, ...) end
    for _, hook in ipairs(control.hooks[event] or {}) do hook(control, ...) end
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
    assert(frame.activeTabIndex == 1 and env.StatsProStatsSearch:IsVisible(), "Stats exposes search")
    return addon.settingsUI.context.layoutDraft
end

local function point(frame)
    local _, relative, anchor, x, y = frame:GetPoint()
    if type(relative) == "number" then return relative, anchor end
    return x, y
end

-- A custom stat can have a different script from the Settings language.
-- Reuse each EditBox without rewriting its value, just like live typing.
for _, forever in ipairs({ false, true }) do
    local game, product, api = fixtures.loadStatsPro("enUS", { forever = forever, sharedBaseline = false })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    local layout = product.hudLayout.Default()
    local alias = "Снаряжение"
    layout.names = { showItemLevel = alias }
    api.profileState().settings.hudLayout = product.hudLayout.Encode(layout)
    api.cacheSettings()
    product:OpenConfigMenu()
    local function typeName(box, name, glyphs)
        box:SetText(name)
        local set = box.SetText
        box.SetText = function() error("a font change must not rewrite typed text") end
        fire(box, "OnTextChanged")
        box.SetText = set
        assert(api.fontSupports(box:GetFont(), glyphs), "search must display " .. name)
    end
    fire(game.StatsProFindSettings, "OnClick")
    local first = game.StatsProFindResult1
    local normal = first.statsProText:GetFont()
    typeName(game.StatsProSettingsQuery, alias, "Cyrillic")
    assert(first:IsVisible() and first:GetText():find(alias, 1, true)
        and api.fontSupports(first.statsProText:GetFont(), "Cyrillic"), "result shows the alias")
    typeName(game.StatsProSettingsQuery, "font", "Latin")
    assert(first:IsVisible() and first.statsProText:GetFont() == normal, "another result restores its font")
    fire(game.StatsProSettingsQuery, "OnEscapePressed")
    game.StatsProConfigFrame.SwitchToTab(1)
    typeName(game.StatsProStatsSearch, "力量", "Hans")
    typeName(game.StatsProStatsSearch, "속도", "Hangul")
    game.StatsProConfigFrame.SwitchToTab(2)
    fire(game.StatsProLayoutAdd, "OnClick")
    typeName(game.StatsProLayoutFilter, alias, "Cyrillic")
end

-- A delayed font can settle after a player has started typing. Replaying a
-- SetText in that transaction can move the caret or fire another search.
for _, forever in ipairs({ false, true }) do
    local ready = false
    local game, product = fixtures.loadStatsPro("enUS", {
        forever = forever, sharedBaseline = true,
        setFontResult = function(_, font)
            return ready or not font:lower():find("antraktuisans", 1, true)
        end,
    })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    product:OpenConfigMenu()
    fire(game.StatsProFindSettings, "OnClick")
    local box = game.StatsProSettingsQuery
    query(box, "Сила")
    local before, writes = box:GetFont(), 0
    for _, frame in ipairs(game.__frames) do
        if frame.frameType == "EditBox" then
            local set = frame.SetText
            frame.SetText = function(self, ...)
                writes = writes + 1
                return set(self, ...)
            end
        end
    end
    ready = true
    assert(product:RunUpdateStatsSafe() and box:GetFont() ~= before)
    assert(writes == 0 and box:GetText() == "Сила" and box:HasFocus(), "font recovery preserves live inputs")
end

-- A provider that is loaded after Settings also replaces the old fallback.
for _, forever in ipairs({ false, true }) do
    local game, product, api = fixtures.loadStatsPro("enUS", { forever = forever, sharedBaseline = false })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    product:OpenConfigMenu()
    fire(game.StatsProFindSettings, "OnClick")
    local box = game.StatsProSettingsQuery
    local typed = "Сила 한글 中文"
    query(box, typed)
    local previous, writes = box.SetText, 0
    box.SetText = function(self, ...)
        writes = writes + 1
        return previous(self, ...)
    end
    local provider = assert(loadfile("AntraktFontCatalog.lua"))()
    provider.baseline.path = "Interface\\AddOns\\AntraktFonts\\fonts\\" .. provider.baseline.file
    provider.baseline.kana = true
    game.AntraktFonts = { GetCatalog = function() return provider end }
    game.__fireEvent("ADDON_LOADED", "AntraktFonts")
    assert(product:RunUpdateStatsSafe())
    local face = box:GetFont()
    assert(api.fontSupports(face, "Hans") and api.fontSupports(face, "Hangul")
        and api.fontSupports(face, "Cyrillic"), "late provider must cover all entered scripts")
    assert(writes == 0 and box:GetText() == typed and box:HasFocus(), "provider arrival preserves the query")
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
        local frame = env.StatsProConfigFrame
        for _, pasted in ipairs({ "critical strike", "critical\194\160strike", "critical\226\128\175strike",
            "\239\187\191crit", "crit\226\128\139", "critical\227\128\128strike",
            "critical\194\133strike", "critical\226\128\168strike", "critical\226\128\169strike" }) do
            query(input, pasted)
            assert(crit:IsVisible(), "Stats finds pasted " .. pasted)
            fire(env.StatsProFindSettings, "OnClick")
            query(env.StatsProSettingsQuery, pasted)
            assert(env.StatsProFindResult1:IsVisible(), "Finder finds pasted " .. pasted)
            fire(env.StatsProFinderClose, "OnClick")
            frame.SwitchToTab(2)
            fire(env.StatsProLayoutAdd, "OnClick")
            query(env.StatsProLayoutFilter, pasted)
            assert(env.StatsProLayoutStat1:IsVisible(), "Add stats finds pasted " .. pasted)
            fire(env.StatsProLayoutFilter, "OnEscapePressed")
            frame.SwitchToTab(1)
        end
        query(input, "\194\160\226\128\175")
        assert(stamina:IsVisible() and not empty:IsVisible(), "blank paste clears the filter")
        assert(searchKey("A\226\128\141B") == "a\226\128\141b", "preserve joined text")
        query(input, "")
        fire(env.StatsProFindSettings, "OnClick")
        for _, tag in ipairs({ "%s", "%d", "\194" }) do
            query(env.StatsProSettingsQuery, tag)
            assert(not env.StatsProFindResult1:IsVisible(), "Finder excludes placeholders and partial glyphs")
        end
        fire(env.StatsProFinderClose, "OnClick")
    end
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

-- A direct addition is a single undoable choice even when a whole section
-- has saved checkmarks behind its disabled switch.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("ruRU", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.showDefensive, db.showDodge, db.showParry, db.showArmor = false, true, true, true
    local speed = forever and "showMovementSpeed" or "showSpeed"
    local sibling = forever and "showManaRegen" or "showLeech"
    db.showTertiary, db[speed], db[sibling] = false, true, true
    test.cacheSettings()
    local route = openStats(addon, env)
    local f = env.StatsProConfigFrame
    local function add(word, expected)
        f.SwitchToTab(2)
        if not env.StatsProLayoutCatalog:IsVisible() then fire(env.StatsProLayoutAdd, "OnClick") end
        query(env.StatsProLayoutFilter, word)
        local tile = env.StatsProLayoutStat1
        assert(tile:IsVisible() and tile.id == expected, "catalogue finds " .. word)
        fire(tile, "OnClick")
    end
    add("dodge", "showDodge")
    assert(route:Get("showDefensive") and route:Get("showDodge") and not route:Get("showArmor")
        and not route:Get("showParry"), "adding Dodge alone must not enable Armor or Parry")
    assert(db.showArmor and db.showParry and not db.showDefensive)
    fire(env.StatsProLayoutEditorundo, "OnClick")
    assert(route:Get("showArmor") and route:Get("showParry") and not route:Get("showDefensive"))
    fire(env.StatsProLayoutEditorredo, "OnClick")
    add("скорость передвижения", speed)
    assert(route:Get(speed) and not route:Get(sibling) and route:Get("showDodge"))
    fire(env.StatsProLayoutEditorapply, "OnClick")
    assert(db.showDefensive and db.showDodge and not db.showParry and not db.showArmor
        and db.showTertiary and db[speed] and not db[sibling])
    f.SwitchToTab(1)
    query(env.StatsProStatsSearch, "СКОРОСТЬ передвижения")
    assert((forever and env.StatsProForeverMovementSpeed or env.StatsProSpeedCheck):IsShown())
    if forever then
        query(env.StatsProStatsSearch, "мп5")
        assert(env.StatsProForeverManaRegenMP5:IsShown() and env.StatsProForeverCastingManaRegenMP5:IsShown())
        query(env.StatsProStatsSearch, "хп5")
        assert(env.StatsProForeverHealthRegenHP5:IsShown())
        query(env.StatsProStatsSearch, "")
        local x1, y1 = point(env.StatsProForeverCastingManaRegen)
        local x2, y2 = point(env.StatsProForeverCastingManaRegenMP5)
        assert(x1 == x2 and x1 == select(1, point(env.StatsProForeverHealthRegen)) and y1 ~= y2,
            "both casting rates have their own full row")
    end
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever, unitClassToken = "HUNTER", classID = 3 })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.showDefensive, db.displayMode = false, "flat"
    test.cacheSettings()
    local route = openStats(addon, env)
    local f, hud = env.StatsProConfigFrame, addon.hudPresets
    local baseline = env.CopyTable(env.StatsProDB)
    for _, theme in ipairs({ false, "obsidian" }) do
        assert(hud.StartPreview("tank", theme and { role = "tank", theme = theme, mode = "split" } or nil))
        local expected = hud.session.candidate
        f.SwitchToTab(2)
        assert(not hud.session and route:HasPending() and route:Get("showDefensive"),
            "inspecting My HUD keeps the role in the shared draft")
        assert(route:Get("displayMode") == expected.displayMode)
        assert(not theme or addon.appearancePresets.session.presetID == theme)
        f.SwitchToTab(3)
        f.SwitchToTab(1)
        assert(route:Get("showDefensive") and addon.presetRuntime.ValuesEqual(baseline, env.StatsProDB),
            "viewing all three tabs never saves the role")
        fire(env.StatsProLayoutEditorundo, "OnClick")
        assert(not route:HasPending() and not route:Get("showDefensive"), "one undo restores the entire previous setup")
        fire(env.StatsProLayoutEditorredo, "OnClick")
        assert(route:Get("showDefensive") and route:Get("displayMode") == expected.displayMode)
        if not theme then
            fire(env.StatsProLayoutEditorcancel, "OnClick")
            assert(not route:HasPending() and addon.presetRuntime.ValuesEqual(baseline, env.StatsProDB))
        else
            assert(route:Set("showStamina", true))
            fire(env.StatsProLayoutEditorapply, "OnClick")
            local updated = test.profileState().settings
            assert(not route:HasPending() and updated.showDefensive and updated.showStamina
                and updated.displayMode == "split" and updated.appearancePresetID == theme,
                "theme, role and final row edit commit together")
        end
    end
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local route = openStats(addon, env)
    local f = env.StatsProConfigFrame
    local original = route:Get("showStamina")
    local function escaped()
        for _, name in ipairs(env.UISpecialFrames) do
            if name == "StatsProSettingsEscape" or name == "StatsProConfigFrame" then
                env[name]:Hide()
                return name
            end
        end
        error("Settings lost its Escape handler")
    end
    assert(escaped() == "StatsProConfigFrame" and not f:IsVisible() and not env.StatsProSettingsPrompt)
    addon:OpenConfigMenu()
    f.SwitchToTab(2)
    assert(route:Set("showStamina", not original) and route:ChangeCount() == 1)
    local apply = env.StatsProLayoutEditorapply
    assert(apply.countText:GetText() == "1" and apply.countText:IsShown() and apply:GetText() == "Apply")
    fire(env.StatsProSettingsClose, "OnClick")
    assert(env.StatsProSettingsPrompt:IsVisible() and f:IsVisible() and route:HasPending())
    assert(escaped() == "StatsProSettingsEscape" and not env.StatsProSettingsPrompt:IsShown())
    assert(escaped() == "StatsProSettingsEscape" and env.StatsProSettingsPrompt:IsVisible())
    fire(env.StatsProSettingsStay, "OnClick")
    assert(f:IsVisible() and route:HasPending())
    addon:OpenConfigMenu()
    assert(env.StatsProSettingsPrompt:IsVisible(), "slash uses the same close guard")
    fire(env.StatsProSettingsSecondary, "OnClick")
    assert(not f:IsVisible() and not env.StatsProSettingsPrompt:IsShown())
    addon:OpenConfigMenu()
    assert(route:Get("showStamina") == original and route:ChangeCount() == 0)
    assert(route:Set("showStamina", not original))
    escaped()
    fire(env.StatsProSettingsPrimary, "OnClick")
    assert(not f:IsVisible() and test.profileState().settings.showStamina ~= original)
    addon:OpenConfigMenu()
    assert(route:Get("showStamina") ~= original)
    f.SwitchToTab(1)
    assert(addon.hudPresets.StartPreview("tank"))
    escaped()
    assert(env.StatsProSettingsPrompt:IsVisible() and addon.hudPresets.session)
    fire(env.StatsProSettingsPrimary, "OnClick")
    assert(not f:IsVisible() and not addon.hudPresets.session and addon.hudPresets.CurrentID() == "tank")
    addon:OpenConfigMenu()
    assert(escaped() == "StatsProConfigFrame" and not f:IsVisible())
end

-- The single format selector cannot create the legacy "no values" state.
for _, bits in ipairs({ { false, false }, { true, false }, { false, true }, { true, true } }) do
    local env, addon, test = fixtures.loadStatsPro("enUS")
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local saved = test.profileState().settings
    saved.showRating, saved.showPercentage = bits[1], bits[2]
    test.cacheSettings()
    local route = openStats(addon, env)
    local f = env.StatsProConfigFrame
    local options = { env.StatsProRatingCheck, env.StatsProPercentageCheck, env.StatsProBothCheck }
    for i, button in ipairs(options) do
        assert(button:IsVisible() and button:IsEnabled())
        fire(button, "OnClick")
        fire(button, "OnClick")
        assert(route:Get("showRating") == (i ~= 2) and route:Get("showPercentage") == (i ~= 1))
        assert(saved.showRating == bits[1] and saved.showPercentage == bits[2])
        for j, choice in ipairs(options) do
            assert((choice.statsProButtonRole == "choice") == (i == j), "only one active format")
        end
    end
    fire(env.StatsProLayoutEditorundo, "OnClick")
    assert(not route:Get("showRating") and route:Get("showPercentage"))
    f.SwitchToTab(3)
    assert(env.StatsProRatingColor:IsVisible() and env.StatsProPercentageColor:IsVisible())
    f.SwitchToTab(1)
    assert(env.StatsProPercentageCheck.statsProButtonRole == "choice")
    if route:HasPending() then fire(env.StatsProLayoutEditorapply, "OnClick") end
    saved = test.profileState().settings
    assert(not saved.showRating and saved.showPercentage)
end

for _, forever in ipairs({ false, true }) do
    for _, locale in ipairs({ "enUS", "ruRU", "deDE", "frFR", "itIT", "esES", "esMX", "ptBR", "koKR", "zhCN", "zhTW" }) do
        local env, addon, test = fixtures.loadStatsPro(locale, { forever = forever })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local route = openStats(addon, env)
        local f, context = env.StatsProConfigFrame, addon.settingsUI.context
        local opener = env.StatsProFindSettings
        local function find(text, target, area)
            fire(opener, "OnClick")
            local shade, box = env.StatsProSettingsFinder, env.StatsProSettingsQuery
            assert(shade:IsVisible() and box:IsVisible())
            query(box, text)
            for i = 1, 6 do
                local row = env["StatsProFindResult" .. i]
                if row.match and (area and row.match.area == area or target and row.match.target == target) then
                    fire(row, "OnClick")
                    local dest = target or env["StatsPro" .. area]
                    assert(not shade:IsShown() and dest:IsVisible() and context.revealCue:GetParent()
                        == (dest.statsProTrigger or dest), locale .. " reveals " .. text)
                    return
                end
            end
            error(locale .. " missing search result " .. text)
        end
        local ru = locale == "ruRU"
        local initial = test.profileState().settings.showStamina
        assert(route:Set("showStamina", not initial))
        find(ru and "прозрачность" or "opacity", nil, "contextOpacity")
        assert(f.activeTabIndex == 2)
        find(ru and "прозрачность" or "opacity", env.StatsProTextAlphaSlider)
        find(ru and "прозрачность" or "opacity", env.StatsProPanelBackgroundSlider)
        find("Language", env.StatsProLanguageDropdown)
        find("font", env.StatsProFontDropdown)
        find("rate", env.StatsProRefreshSlider)
        find("compare", env.StatsProCompareOpen)
        find("share design", env.StatsProShareDesign)
        find("save style B", env.StatsProStyleSaveB)
        find("SPD1", env.StatsProDesignCode)
        assert(addon.appearancePresets.ui.expanded)
        find("font", env.StatsProFontDropdown)
        assert(not addon.appearancePresets.ui.expanded)
        find("Side Panel", env.StatsProLayoutMode3)
        find("max height", env.StatsProLayoutMode4)
        assert(route:Get("displayMode") == "flat", "navigation does not switch layouts")
        fire(env.StatsProLayoutMode3, "OnClick")
        find("side panel defensive", env.StatsProSplitDefensiveCheck)
        find("repair", env.StatsProSplitRepairCostCheck)
        fire(env.StatsProLayoutMode4, "OnClick")
        find("Max width", env.StatsProLayoutEditorhorizontalWidth)
        find("Max height", env.StatsProLayoutEditorhorizontalHeight)
        fire(env.StatsProLayoutMode1, "OnClick")
        fire(env.StatsProLayoutAdd, "OnClick")
        for _, suffix in ipairs({ "ItemLevel", "Durability", "RepairCost" }) do
            local control = assert(env["StatsPro" .. suffix .. "Check"])
            local full = control.statsProText:GetText()
            assert(full and full ~= "")
            query(env.StatsProLayoutFilter, full)
            local tile = env.StatsProLayoutStat1
            assert(tile:IsVisible() and tile.id == "show" .. suffix, locale .. " picker finds " .. full)
        end
        fire(env.StatsProLayoutAdd, "OnClick")
        for _, name in ipairs({ "hideZeroDefensive", "hideZeroOffensive", "hideZeroTertiary" }) do
            find("hide zero", assert(route.checks[name]))
        end
        if forever then
            find(ru and "мп5" or "MP5", env.StatsProForeverManaRegenMP5)
            find(ru and "хп5" or "HP5", env.StatsProForeverHealthRegenHP5)
        else
            find("rating", env.StatsProRatingCheck)
            find("Archon", env.StatsProTargetSnapshotDropdown)
            find(ru and "скорость передвижения" or "movement", env.StatsProSpeedCheck)
        end
        assert(f.activeTabIndex == 1 and env.StatsProStatsSearch:GetText() ~= "")
        fire(opener, "OnClick")
        local box, row = env.StatsProSettingsQuery, env.StatsProFindResult1
        local first = row:GetText()
        fire(env.StatsProFindNext, "OnClick")
        assert(row:GetText() ~= first)
        fire(env.StatsProFindPrevious, "OnClick")
        assert(row:GetText() == first)
        query(box, "no results for this certainly")
        fire(box, "OnEnterPressed")
        assert(not row:IsVisible() and box:IsVisible())
        fire(box, "OnEscapePressed")
        assert(not box:IsVisible() and f:IsVisible() and route:Get("showStamina") ~= initial
            and test.profileState().settings.showStamina == initial, "search keeps pending changes isolated")
        fire(opener, "OnClick")
        addon.settingsUI.RequestClose()
        assert(not box:IsVisible() and f:IsVisible(), "Escape closes search before settings")
        assert(env.StatsProLayoutRowTools:GetFrameLevel() < env.StatsProProfileManager:GetFrameLevel(),
            "the board cannot overlap an open profile manager")
    end
end

-- Primary stat names can change even when no keystroke or tab change
-- follows the specialization event. Check both indexes, including nil.
do
    local primary, spec = 4, 102
    local env, addon = fixtures.loadStatsPro("enUS", {
        unitGUID = function() return "Player-Druid" end,
        unitClassToken = "DRUID", classID = 11, specIndex = 1, specID = spec,
        getSpecializationInfo = function() return spec, "Druid", nil, nil, "DAMAGER", primary end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    openStats(addon, env)
    query(env.StatsProStatsSearch, "intellect")
    fire(env.StatsProFindSettings, "OnClick")
    query(env.StatsProSettingsQuery, "intellect")
    local row = env.StatsProFindResult1
    local function verify(expected)
        assert(row:IsVisible() == expected, "global search follows main stat changes")
        assert(env.StatsProMainStatCheck:IsVisible() == expected, "local search follows main stat changes")
        if expected then assert(row.match.target == env.StatsProMainStatCheck) end
    end
    verify(true)
    local function change(stat, id)
        primary, spec = stat, id
        env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        env.__flushTimers(1)
        assert(addon:RunUpdateStatsSafe())
        verify(stat == 4)
    end
    change(nil, 102)
    change(4, 102)
    change(2, 103)
    change(4, 102)
    fire(row, "OnClick")
    assert(env.StatsProMainStatCheck:IsVisible() and not env.StatsProStatsNoMatches:IsVisible())

    -- Refreshing an unrelated primary stat keeps the reader's page. A new
    -- query starts on page one even when it also spans multiple pages.
    fire(env.StatsProFindSettings, "OnClick")
    local box, previous = env.StatsProSettingsQuery, env.StatsProFindPrevious
    query(box, "a")
    assert(env.StatsProFindNext:IsVisible())
    fire(env.StatsProFindNext, "OnClick")
    local target = assert(row.match.target)
    assert(previous:IsVisible())
    primary = nil
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    env.__flushTimers(.04)
    assert(addon:RunUpdateStatsSafe())
    assert(previous:IsVisible() and row.match.target == target, "refresh moved an unchanged result off page two")
    query(box, "e")
    assert(not previous:IsVisible() and env.StatsProFindNext:IsVisible(), "new query did not start on page one")
end

-- A previously visible result can go stale between two HUD updates. A click
-- or Enter must not follow a missing main stat or toggle it in the draft.
for _, finder in ipairs({ true, false }) do
    for _, event in ipairs({ "OnClick", "OnEnterPressed" }) do
        local primary = 4
        local env, addon, test = fixtures.loadStatsPro("enUS", {
            unitGUID = function() return "Player-Druid" end,
            unitClassToken = "DRUID", classID = 11, specIndex = 1, specID = 102,
            getSpecializationInfo = function() return 102, "Druid", nil, nil, "DAMAGER", primary end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        local route = addon.settingsUI.context.layoutDraft
        local saved = test.profileState().settings
        local before, stamina = saved.showMainStat, saved.showStamina
        local function attempt(text, target, key)
            primary = 4
            fire(finder and env.StatsProFindSettings or env.StatsProLayoutAdd, "OnClick")
            local input = finder and env.StatsProSettingsQuery or env.StatsProLayoutFilter
            local row = finder and env.StatsProFindResult1 or env.StatsProLayoutStat1
            query(input, text)
            assert(input:HasFocus() and row:IsVisible())
            assert(finder and row.match.target == target or row.id == key)

            primary = nil
            env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
            env.__flushTimers(.04) -- Complete profile resolution without the next HUD tick.
            fire(event == "OnClick" and row or input, event)
            return input, row
        end
        local input, row = attempt("intellect", env.StatsProMainStatCheck, "showMainStat")
        assert(env.StatsProConfigFrame.activeTabIndex == 2, event .. " followed a stale search result")
        assert(not route:HasPending() and route:Get("showMainStat") == before
            and saved.showMainStat == before, event .. " toggled a stale catalogue result")
        assert(not row:IsVisible(), event .. " left an obsolete result on screen")
        if input:IsVisible() then fire(input, "OnEscapePressed") end

        -- Rebuilding the index must not consume the first press on an unchanged result.
        attempt("stamina", env.StatsProStaminaCheck, "showStamina")
        if finder then
            assert(env.StatsProStaminaCheck:IsVisible() and not route:HasPending()
                and addon.settingsUI.context.revealCue:GetParent() == env.StatsProStaminaCheck,
                event .. " did not follow a valid search result")
        else
            assert(route:HasPending() and route:Get("showStamina") ~= stamina and saved.showStamina == stamina,
                event .. " did not toggle a valid catalogue result")
        end
    end
end

-- A full HUD refresh can recycle the pressed button before release.
-- Retail changes its primary stat. In Forever the focused query changes.
for _, forever in ipairs({ false, true }) do
    for _, action in ipairs({ "finder", "toggle", "drag" }) do
        local primary = 4
        local env, addon, test = fixtures.loadStatsPro("enUS", {
            forever = forever, unitClassToken = "DRUID", classID = 11, specIndex = 1, specID = 102,
            getSpecializationInfo = function() return 102, "Druid", nil, nil, "DAMAGER", primary end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        local finder = action == "finder"
        fire(finder and env.StatsProFindSettings or env.StatsProLayoutAdd, "OnClick")
        local input = finder and env.StatsProSettingsQuery or env.StatsProLayoutFilter
        query(input, forever and "stamina" or "el")
        local first = forever and env.StatsProForeverStamina or env.StatsProMainStatCheck
        local row
        if finder then
            for i = 1, 6 do
                local result = env["StatsProFindResult" .. i]
                if result.match and result.match.target == first then row = result; break end
            end
        else
            row = env.StatsProLayoutStat1
            assert(row.id == (forever and "showStamina" or "showMainStat"))
        end
        assert(row and row:IsVisible() and input:HasFocus())
        fire(row, "OnMouseDown", "LeftButton")
        if forever then
            query(input, "ilvl")
        else
            primary = nil
            env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
            env.__flushTimers(.04)
            assert(addon:RunUpdateStatsSafe())
        end
        assert(row:IsVisible() and (finder and row.match.target == env.StatsProItemLevelCheck or row.id == "showItemLevel"))
        local route, saved = addon.settingsUI.context.layoutDraft, test.profileState().settings
        local previous = saved.showItemLevel
        local function release()
            if action == "drag" then
                -- Drop onto the main panel without relying on fixture geometry.
                route.CatalogTarget = function() return 1 end
                fire(row, "OnDragStart", "LeftButton")
                fire(row, "OnDragStop", "LeftButton")
            else
                fire(row, "OnMouseUp", "LeftButton")
                fire(row, "OnClick", "LeftButton")
            end
        end
        release()
        assert(input:IsVisible() and not route:HasPending(), action .. " followed a replacement result")
        fire(row, "OnMouseDown", "LeftButton")
        query(input, input:GetText())
        release()
        if finder then
            assert(addon.settingsUI.context.revealCue:GetParent() == env.StatsProItemLevelCheck)
        else
            assert(route:Get("showItemLevel") ~= previous and saved.showItemLevel == previous)
        end
    end
end

-- Pinned setups preview their own value format, including the reset affordance.
do
    local env, addon, test = fixtures.loadStatsPro("enUS")
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local route = openStats(addon, env)
    local rating, both = env.StatsProRatingCheck, env.StatsProBothCheck
    fire(rating, "OnClick")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    local setup = addon.settingsUI.context.quickSetup
    fire(env.StatsProQuickSetupDisclosure, "OnClick")
    fire(setup.buttons.tank, "OnClick")
    assert(addon.hudPresets.session and test.getDB("showPercentage") and test.getDB("showRating"))
    assert(both.statsProButtonRole == "choice" and rating.statsProButtonRole == "field",
        "the format selector reflects the pinned setup before Apply")
    assert(not both.statsProDefault() and not test.profileState().settings.showPercentage,
        "the default format needs no reset and remains a preview")
    fire(setup.cancel, "OnClick")
    assert(rating.statsProButtonRole == "choice" and both.statsProDefault()
        and not route:Get("showPercentage"), "cancel restores the saved format and its reset action")
end

-- A previously saved profile can still have both value columns switched off.
do
    local env, addon, test = fixtures.loadStatsPro("enUS")
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.showOffensive, db.showCrit, db.showRating, db.showPercentage = true, true, false, false
    test.cacheSettings()
    local route = openStats(addon, env)
    query(env.StatsProStatsSearch, "Crit")
    assert(addon:RunUpdateStatsSafe())
    local badge = env.StatsProCritCheck.statsProReason
    assert(badge and badge:IsVisible() and badge.target == "showPercentage")
    fire(badge, "OnClick")
    local cue = addon.settingsUI.context.revealCue
    assert(env.StatsProConfigFrame.activeTabIndex == 1 and cue and cue:IsVisible()
        and (cue:GetParent() == env.StatsProBothCheck or cue:GetParent() == env.StatsProPercentageCheck),
        "a hidden value points to the format selector on Stats")
    assert(not route:HasPending() and not db.showRating and not db.showPercentage)
end

for _, forever in ipairs({ false, true }) do
    local env, addon = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = "HUNTER", classID = 3, getDodgeChance = function() return 0 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    openStats(addon, env)
    local setup = addon.settingsUI.context.quickSetup
    fire(env.StatsProQuickSetupDisclosure, "OnClick")
    fire(setup.buttons.tank, "OnClick")
    assert(addon.hudPresets.session)
    query(env.StatsProStatsSearch, "Dodge")
    toggle(env.StatsProStatsOnlyHidden, true)
    local dodge = forever and env.StatsProForeverDodge or env.StatsProDodgeCheck
    for _, stage in ipairs({ "pinned", "applied" }) do
        if stage == "applied" then fire(setup.apply, "OnClick") end
        assert(addon:RunUpdateStatsSafe())
        local badge = dodge.statsProReason
        assert(dodge:IsVisible() and badge and badge:IsVisible() and badge.target == "zero"
            and not env.StatsProStatsNoMatches:IsVisible(), stage .. " setup explains hidden Dodge")
        fire(badge, "OnClick")
        local cue = addon.settingsUI.context.revealCue
        assert(cue and cue:IsVisible() and cue:GetParent() == badge.group.hideZero)
        assert((addon.hudPresets.session ~= nil) == (stage == "pinned"), "navigation preserves the setup")
    end
end

-- Settings keeps rendering the base profile. The search must explain the
-- active area's rows without sampling a stat twice or relying on stale readings.
for _, forever in ipairs({ false, true }) do
    for _, master in ipairs({ false, true }) do
        for _, areaHidesZero in ipairs({ false, true }) do
            for _, dodge in ipairs({ 0, 14 }) do
                local reads, value = 0, dodge
                local function current() reads = reads + 1; return value end
                local env, addon, test = fixtures.loadStatsPro("enUS", {
                    forever = forever, unitClassToken = "WARRIOR", classID = 1,
                    getDodgeChance = current, foreverAPIs = { GetDodgeChance = current },
                })
                env.IsInInstance = function() return true, "raid" end
                env.__fireEvent("PLAYER_ENTERING_WORLD")
                local db = test.profileState().settings
                db.showDodge, db.showDefensive, db.hideZeroDefensive = true, master, not areaHidesZero
                db.contextRaid = areaHidesZero and "tank" or "+showDefensive,showDodge"
                test.cacheSettings()
                assert(addon:RunUpdateStatsSafe())
                local before = reads
                assert(before > 0)
                local draft = openStats(addon, env)
                query(env.StatsProStatsSearch, "Dodge")
                toggle(env.StatsProStatsOnlyHidden, true)
                local atTick = reads
                assert(addon:RunUpdateStatsSafe())
                local row = forever and env.StatsProForeverDodge or env.StatsProDodgeCheck
                assert(row:IsVisible() == (areaHidesZero and dodge == 0), "filter should match the raid HUD")
                assert(reads - atTick == 1, "search must sample a selected row at most once")
                if not areaHidesZero then
                    if master then
                        draft:Set("showDefensive", false)
                        if not forever then draft:Set("showRating", false) end
                    end
                    for _, term in ipairs({ "Crit", "zzzzzz", "Dodge" }) do
                        query(env.StatsProStatsSearch, term)
                        assert(not row:IsVisible(), "changing query should not flash a missing reading")
                        local beforeRefresh = reads
                        assert(addon:RunUpdateStatsSafe())
                        assert(reads - beforeRefresh == ((master or term == "Dodge") and 1 or 0),
                            "unexpected reading count for " .. term)
                    end
                end
                if row:IsVisible() then
                    local badge = row.statsProReason
                    assert(badge and badge:IsVisible() and badge.target == "contextRaid")
                    if master then
                        fire(badge, "OnClick")
                        assert(env.StatsProcontextRaid:IsVisible(), "jump to the setting that controls this area")
                    else
                        value = 14
                        assert(addon:RunUpdateStatsSafe() and not row:IsVisible(), "new reading clears the badge")
                    end
                end
            end
        end
    end
end

-- Newly enabled raid rows follow the selected columns even before Apply.
for _, ratingOnly in ipairs({ true, false }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        getUnitSpeed = function() return 0, ratingOnly and 7 or 0 end,
        getCombatRating = function() return ratingOnly and 0 or 100 end,
    })
    env.IsInInstance = function() return true, "raid" end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.showTertiary, db.showSpeed, db.hideZeroTertiary = false, true, false
    db.showRating, db.showPercentage = true, true
    db.contextRaid = "+showTertiary,showSpeed,hideZeroTertiary"
    test.cacheSettings()
    local draft = openStats(addon, env)
    query(env.StatsProStatsSearch, "Movement")
    toggle(env.StatsProStatsOnlyHidden, true)
    assert(addon:RunUpdateStatsSafe() and not env.StatsProSpeedCheck:IsVisible())
    draft:Set(ratingOnly and "showPercentage" or "showRating", false)
    for step = 1, 2 do
        assert(addon:RunUpdateStatsSafe())
        local row = env.StatsProSpeedCheck
        assert(row:IsVisible() and row.statsProReason.target == "contextRaid", "preview and Apply should agree")
        if step == 1 then fire(env.StatsProLayoutEditorapply, "OnClick") end
    end
end

-- A single MP5 is adaptive in combat. With both rows, the first is fixed
-- at the resting rate. Area choices and unsaved edits may disagree on this.
for _, master in ipairs({ true, false }) do
    for _, paired in ipairs({ true, false }) do
        for _, raidPaired in ipairs({ true, false }) do
            local combat, normal, casting, reads = false, 5, 0, 0
            local env, addon, test = fixtures.loadStatsPro("enUS", {
                forever = true, unitClassToken = "DRUID", classID = 11,
                inCombatLockdown = function() return combat end,
                foreverAPIs = { GetManaRegen = function()
                    reads = reads + 1
                    return normal, casting
                end },
            })
            env.IsInInstance = function() return true, "raid" end
            env.__fireEvent("PLAYER_ENTERING_WORLD")
            local db = test.profileState().settings
            db.showTertiary, db.hideZeroTertiary = master, true
            db.showManaRegenMP5, db.showCastingManaRegenMP5 = true, paired
            db.contextRaid = "+showTertiary,hideZeroTertiary,showManaRegenMP5"
                .. (raidPaired and ",showCastingManaRegenMP5" or "")
            test.cacheSettings()
            local draft = openStats(addon, env)
            query(env.StatsProStatsSearch, "MP5")
            toggle(env.StatsProStatsOnlyHidden, true)
            local function check(hidden)
                reads = 0
                assert(addon:RunUpdateStatsSafe())
                assert(env.StatsProForeverManaRegenMP5:IsVisible() == hidden, "MP5 must match the combat HUD")
                assert(reads == 1, "share clean mana readings across the HUD, draft and search for one tick")
            end
            check(false)
            combat = true
            env.__fireEvent("PLAYER_REGEN_DISABLED")
            check(not raidPaired)
            combat = false
            env.__fireEvent("PLAYER_REGEN_ENABLED")
            draft:Set("showTertiary", not master)
            check(false)
            combat = true
            env.__fireEvent("PLAYER_REGEN_DISABLED")
            check(not raidPaired)
            normal, casting = 0, 5
            check(raidPaired)
        end
    end
end

-- An unavailable component is not a measured zero. With Hide Zero off a
-- partial row (or a Forever placeholder) can still appear in the area's HUD.
for _, forever in ipairs({ false, true }) do
    for _, hide in ipairs({ false, true }) do
        local env, addon, test = fixtures.loadStatsPro("enUS", {
            forever = forever, unitClassToken = "WARRIOR", classID = 1,
            getUnitSpeed = function() return 0, 0 end,
            getCombatRating = function() return nil end,
            foreverAPIs = { GetDodgeChance = function() return nil end },
        })
        env.IsInInstance = function() return true, "raid" end
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local db = test.profileState().settings
        if forever then
            db.showDefensive, db.showDodge, db.hideZeroDefensive = true, true, not hide
            db.contextRaid = hide and "tank" or "+showDefensive,showDodge"
        else
            db.showRating, db.showPercentage = true, true
            db.showTertiary, db.showSpeed, db.hideZeroTertiary = true, true, not hide
            db.contextRaid = "+showTertiary,showSpeed" .. (hide and ",hideZeroTertiary" or "")
        end
        test.cacheSettings()
        assert(addon:RunUpdateStatsSafe())
        openStats(addon, env)
        query(env.StatsProStatsSearch, forever and "Dodge" or "Movement")
        toggle(env.StatsProStatsOnlyHidden, true)
        assert(addon:RunUpdateStatsSafe())
        local row = forever and env.StatsProForeverDodge or env.StatsProSpeedCheck
        assert(row:IsVisible() == hide, "partial reading visibility differs from the active area")
        if hide then assert(row.statsProReason.reason == "No reading") end
    end
end

-- After Apply a selected Movement row can be legitimately filtered out.
-- A missing rating is not a measured zero. Recheck the live badge in both
-- directions without changing the saved choice or starting a draft.
do
    local speed, rating = 0, nil
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        getUnitSpeed = function() return 0, speed end,
        getCombatRating = function() return rating end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local saved = test.profileState().settings
    saved.showTertiary, saved.hideZeroTertiary = false, true
    saved.showRating, saved.showPercentage = true, true
    test.cacheSettings()
    addon:OpenConfigMenu()
    fire(env.StatsProLayoutAdd, "OnClick")
    query(env.StatsProLayoutFilter, "movement")
    assert(env.StatsProLayoutStat1.id == "showSpeed")
    fire(env.StatsProLayoutStat1, "OnClick")
    fire(env.StatsProLayoutEditorapply, "OnClick")
    env.StatsProConfigFrame:Hide()
    local draft = openStats(addon, env)
    query(env.StatsProStatsSearch, "movement")
    toggle(env.StatsProStatsOnlyHidden, true)
    local function expect(runSpeed, value, reason)
        speed, rating = runSpeed, value
        assert(addon:RunUpdateStatsSafe())
        local row = env.StatsProSpeedCheck
        assert(row:IsVisible() == (reason ~= nil) and env.StatsProStatsNoMatches:IsVisible() == (reason == nil))
        if reason then
            local badge = row.statsProReason
            assert(badge and badge:IsVisible() and badge.reason:find(reason, 1, true))
            assert((badge.target == "zero") == (reason == "Hidden zero"))
        end
        local db = test.profileState().settings
        assert(db.showTertiary and db.showSpeed and db.hideZeroTertiary and not draft:HasPending())
    end
    expect(0, nil, "No reading")
    expect(7, 0)
    expect(0, 0, "Hidden zero")
    expect(9.1, 0)
    expect(0, nil, "No reading")
    expect(7, nil)
    expect(nil, 170)
    expect(0, 0, "Hidden zero")
    expect(0, nil, "No reading")
    expect(7, 0)
end

-- A slash visibility change must not consume a pinned setup or style.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever, unitClassToken = "HUNTER", classID = 3 })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local route = openStats(addon, env)
    local f, setup = env.StatsProConfigFrame, addon.settingsUI.context.quickSetup
    local function commands(check)
        for _, command in ipairs({ "show", "hide", "toggle" }) do
            env.SlashCmdList.STATSPRO(command)
            assert(test.profileState().settings.isVisible == (command ~= "hide"))
            assert(check(), command .. " must retain the selected setup or style until Apply")
        end
    end
    fire(env.StatsProQuickSetupDisclosure, "OnClick")
    fire(setup.buttons.tank, "OnClick")
    assert(addon.hudPresets.session and not test.profileState().settings.showDefensive)
    commands(function()
        local pin = addon.hudPresets.session
        return not test.profileState().settings.showDefensive
            and ((pin and pin.presetID == "tank" and setup.apply:IsVisible())
                or (route:HasPending() and route:Get("showDefensive") and env.StatsProLayoutEditorapply:IsVisible()))
    end)
    f.SwitchToTab(2)
    assert(route:Get("showDefensive") and route:Get("isVisible"))
    fire(env.StatsProLayoutEditorapply, "OnClick")
    assert(test.profileState().settings.showDefensive and not route:HasPending())
    f.SwitchToTab(3)
    local style = addon.appearancePresets
    assert(style.StartPreview("runic"))
    commands(function()
        return style.session and style.session.presetID == "runic" and route:HasPending()
            and test.profileState().settings.appearancePresetID ~= "runic"
    end)
    fire(env.StatsProLayoutEditorapply, "OnClick")
    assert(test.profileState().settings.appearancePresetID == "runic" and not route:HasPending())
end

-- A slash command refreshes a live filter even while My HUD isn't visible.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever, unitClassToken = "HUNTER", classID = 3 })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local route = openStats(addon, env)
    query(env.StatsProStatsSearch, forever and "Agility" or "Crit")
    toggle(env.StatsProStatsOnlyHidden, true)
    local row = forever and env.StatsProForeverAgility or env.StatsProCritCheck
    for _, command in ipairs({ "hide", "show", "toggle", "toggle" }) do
        env.SlashCmdList.STATSPRO(command)
        assert(addon:RunUpdateStatsSafe())
        local visible = test.profileState().settings.isVisible
        assert(visible == route:Get("isVisible") and not route:HasPending(), command .. " syncs the saved visibility")
        assert(visible ~= row:IsVisible(), command .. " updates the hidden results on the current tab")
        if not visible then
            local badge = row.statsProReason
            assert(badge and badge:IsVisible() and badge.target == "isVisible")
        end
    end
end

-- The visible draft still has readings when the saved HUD is switched off.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = "HUNTER", classID = 3, getDodgeChance = function() return 0 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.isVisible, db.showDefensive, db.showDodge, db.hideZeroDefensive = false, true, true, true
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    local route = openStats(addon, env)
    local dodge = forever and env.StatsProForeverDodge or env.StatsProDodgeCheck
    query(env.StatsProStatsSearch, "Dodge")
    toggle(env.StatsProStatsOnlyHidden, true)
    assert(dodge:IsVisible() and dodge.statsProReason.target == "isVisible")
    env.StatsProConfigFrame.SwitchToTab(2)
    toggle(env.StatsProVisibleCheck, true)
    env.StatsProConfigFrame.SwitchToTab(1)
    assert(addon:RunUpdateStatsSafe() and route:Get("isVisible") and not db.isVisible)
    assert(dodge:IsVisible() and dodge.statsProReason.target == "zero",
        "the visible draft samples Hide Zero before Apply")
    fire(env.StatsProLayoutEditorcancel, "OnClick")
    assert(dodge:IsVisible() and dodge.statsProReason.target == "isVisible" and not db.isVisible)
end

-- A right click is an ordinary, reversible draft edit. Exercise the actual
-- mouse handlers, including stale presses and each registered stat swatch.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = "HUNTER", classID = 3,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local saved = test.profileState().settings
    local route = openStats(addon, env)
    local f, ui = env.StatsProConfigFrame, addon.settingsUI.context
    local function right(control)
        fire(control, "OnMouseDown", "RightButton")
        fire(control, "OnMouseUp", "RightButton")
    end
    local function edit(slider, new)
        fire(slider, "OnMouseDown", "LeftButton")
        slider:SetValue(new)
        fire(slider, "OnMouseUp", "LeftButton")
    end
    for _, spec in ipairs({
        { 2, "ScaleSlider", 1.3 }, { 2, "RefreshSlider", .9 },
        { 2, "LayoutEditorrowGap", 4 }, { 2, "LayoutEditorcolumnGap", 13 },
        { 3, "FontSlider", 23 }, { 3, "TextAlphaSlider", 50 }, { 3, "PanelBackgroundSlider", 75 },
    }) do
        f.SwitchToTab(spec[1])
        local c = env["StatsPro" .. spec[2]]
        local initial = c:GetValue()
        assert(c:IsVisible() and c:IsEnabled() and not c.statsProDefault())
        edit(c, spec[3])
        assert(c:GetValue() ~= initial and route:ChangeCount() == 1 and c.statsProDefault())
        c.IsMouseOver = function() return false end
        right(c)
        assert(c:GetValue() ~= initial, "releasing off the control does not reset " .. spec[2])
        c.IsMouseOver = nil
        fire(c, "OnMouseDown", "RightButton")
        c:Hide()
        c:Show()
        fire(c, "OnMouseUp", "RightButton")
        assert(c:GetValue() ~= initial, "a hidden control forgets the press")
        right(c)
        assert(c:GetValue() == initial and not route:HasPending() and route:ChangeCount() == 0, spec[2])
        fire(env.StatsProLayoutEditorundo, "OnClick")
        assert(c:GetValue() ~= initial and route:HasPending(), spec[2] .. " reset is undoable")
        fire(env.StatsProLayoutEditorcancel, "OnClick")
    end

    for _, tab in ipairs({ 1, 2, 3 }) do
        f.SwitchToTab(tab)
        local checked = 0
        for key, c in pairs(route.checks) do
            if c:IsVisible() and c:IsEnabled() and c.statsProDefault and not c.statsProDefault() then
                local initial = c:GetChecked() == true
                toggle(c, not initial)
                assert(route:Get(key) ~= initial and route:ChangeCount() == 1 and c.statsProDefault(), key)
                right(c)
                assert(route:Get(key) == initial and not route:HasPending() and not c.statsProDefault(), key)
                checked = checked + 1
            end
        end
        assert(checked > 0, "checkbox reset coverage on each tab")
    end

    f:Hide()
    saved.showOffensive, saved.showTertiary, saved.showDefensive = true, true, true
    saved.showDurability, saved.useAutoColorDurability = true, false
    test.cacheSettings()
    addon:OpenConfigMenu()
    f.SwitchToTab(1)
    local count = 0
    for id, c in pairs(route.checks) do
        local swatch = c.statsProSwatch
        if swatch and swatch:IsVisible() then
            local colorKey = assert(addon.hudLayout.statColors[id])
            local initial = route:Color(colorKey)
            assert(swatch:IsEnabled() and not swatch.statsProDefault(), id)
            assert(route:SetSwatch(colorKey, { r = .326, g = .12, b = .62 }))
            assert(swatch.statsProDefault() and route:ChangeCount() == 1, id)
            right(swatch)
            assert(addon.presetRuntime.ValuesEqual(initial, route:Color(colorKey)) and not route:HasPending(), id)
            count = count + 1
        end
    end
    assert(count >= (forever and 50 or 16))
    f.SwitchToTab(3)
    local font, label = env.StatsProFontSlider, env.StatsProLabelStyleDropdownButton
    edit(font, 24)
    assert(route:Set("labelStyle", "short"))
    assert(route:ChangeCount() == 2 and label.statsProDefault())
    right(label)
    assert(route:Get("labelStyle") == "full" and route:ChangeCount() == 1 and font:GetValue() == 24)
    assert(saved.fontSize == 14)
    fire(ui.actions.apply, "OnClick")
    assert(test.profileState().settings.fontSize == 24 and not route:HasPending())
    right(font)
    assert(font:GetValue() == 14 and route:HasPending() and test.profileState().settings.fontSize == 24)
    fire(ui.actions.cancel, "OnClick")
    assert(font:GetValue() == 24 and not route:HasPending())
end

print("Retail and Forever settings discovery, drafts and individual resets passed")
