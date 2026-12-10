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
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever,
        unitClassToken = "MAGE",
        unitGUID = function() return "Player-StatsDiscovery" end,
        specIndex = 1, specID = 64,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    local rowKey = forever and "showMeleeCrit" or "showCrit"
    db.showOffensive, db[rowKey], db.showStamina = true, true, false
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
    local durability, autoColor, worst = env.StatsProDurabilityCheck, env.StatsProAutoColorCheck, env.StatsProWorstDurCheck
    local originalHeight = addon.settingsUI.context.statsTab.contentHeight
    local originalX, originalY = point(stamina)
    assert(crit:IsShown() and stamina:IsShown() and master:IsShown() and not clear:IsShown() and not empty:IsShown())

    query(input, forever and " CRIT MELEE " or "STRIKE CRITICAL")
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
end

print("Stats search and enabled-only regressions passed for Retail and Forever")
