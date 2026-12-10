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
    addon:OpenConfigMenu()
    local searchKey = addon.settingsUI.StatsSearchKey
    assert(searchKey("HÂTE") == "hate" and searchKey("ВКЛЮЧЁННЫЙ") == "включенный"
        and searchKey("急速") == "急速", "search folds case and accents without breaking CJK text")

    local input, enabled, clear = env.StatsProStatsSearch, env.StatsProStatsOnlyEnabled, env.StatsProStatsSearchClear
    local empty = env.StatsProStatsNoMatches
    local crit = forever and env.StatsProForeverMeleeCrit or env.StatsProCritCheck
    local stamina = forever and env.StatsProForeverStamina or env.StatsProStaminaCheck
    local master = forever and env.StatsProForeveroffensiveMaster or env.StatsProOffensiveCheck
    local hideZero = forever and env.StatsProForeveroffensiveHideZero or env.StatsProHideZeroOffCheck
    local durability, autoColor, worst = env.StatsProDurabilityCheck, env.StatsProAutoColorCheck, env.StatsProWorstDurCheck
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
    toggle(enabled, true)
    assert(not master:IsShown() and not crit:IsShown() and empty:IsShown(), "enabled-only excludes an inactive category with a saved checked stat")
    assert(db[rowKey], "a disabled category preserves its saved row choices")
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
    toggle(durability, false)
    assert(not worst:IsShown() and db.useWorstDurability, "disabled durability preserves its saved options")
    toggle(crit, false)
    assert(not crit:IsShown() and not db[rowKey], "a disabled result disappears immediately from enabled-only")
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
    local env, addon = fixtures.loadStatsPro("frFR", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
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
