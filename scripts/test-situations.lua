local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function click(control)
    assert(control:IsVisible() and control:IsEnabled())
    assert(control:GetScript("OnClick"))(control, "LeftButton")
end
local function start(forever)
    local state = { combat = false, form = 1, dodge = 0 }
    local function stat(_, id) return 50, 50 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        getDodgeChance = function() return state.dodge end,
        unitClassToken = "DRUID", classID = 11, specIndex = 3,
        getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
        inCombatLockdown = function() return state.combat end,
        issecretvalue = function(value) return rawequal(value, state) end,
    })
    env.IsInInstance = function() return true, "raid" end
    env.GetShapeshiftFormID = function() return state.form end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.displayMode, db.splitDurability = "split", true
    db.showStamina, db.showDurability, db.showItemLevel = true, true, true
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    ui.switchToTab(2)
    click(env.StatsProAutoRows)
    return state, env, addon, test, ui.layoutDraft, db
end

local function search(addon, env, word, id)
    local ui = addon.settingsUI.context
    ui.switchToTab(1)
    local field = env.StatsProStatsSearch
    field:SetText(word)
    field:GetScript("OnTextChanged")(field)
    assert(addon:RunUpdateStatsSafe())
    for _, control in ipairs(env.__frames) do
        if control.statsProDBKey == (id or "showStamina") and control.statsProReason and control.statsProReason:IsVisible() then
            return control.statsProReason
        end
    end
end
for _, forever in ipairs({ false, true }) do
    local state, env, addon, test, route, db = start(forever)
    local ui = addon.settingsUI.context
    assert(route:SetMany({showDefensive = true, showDodge = true, hideZeroDefensive = true}))
    local missing = assert(search(addon, env, "Dodge", "showDodge"))
    assert(missing.target == "zero" and missing.reason:find("Hidden zero"))
    state.dodge = nil
    assert(addon:RunUpdateStatsSafe())
    assert(missing:IsVisible() and not missing.target and missing.reason == "No reading")
    state.dodge = 5
    assert(addon:RunUpdateStatsSafe())
    assert(not missing:IsVisible())
    ui.switchToTab(2)
    assert(route:Set("showDefensive", false))
    assert(search(addon, env, "Dodge", "showDodge") == missing and missing.target == "group")
    assert(missing.text:GetText() == "Group off  >" and missing.reason:find("Defensive"),
        "the compact link keeps the name of the exact category in its tooltip")
    click(missing)
    assert(ui.frame.activeTabIndex == 1 and not route:Get("showDefensive"), "a reason never checks a box")
    local cue = assert(ui.revealCue, "the jump identifies the switch on the destination page")
    assert(cue:IsVisible() and not cue:IsMouseEnabled() and cue:GetParent() == missing.group.master)
    local advance = assert(cue:GetScript("OnUpdate"))
    advance(cue, 1)
    assert(cue:IsVisible(), "the destination stays legible without flashing")
    advance(cue, 3)
    assert(not cue:IsShown() and not cue:GetScript("OnUpdate"), "nothing keeps ticking after the cue")
    ui.switchToTab(2)
    assert(route:SetRule("showStamina", "combat"))
    local badge = assert(search(addon, env, "Stamina"))
    assert(badge.target == "rule" and badge.reason:find("In combat"))
    click(badge)
    assert(ui.frame.activeTabIndex == 2 and route:Selected() == "showStamina")
    assert(route.ruleControl:IsVisible() and route:Rule("showStamina") == "combat")
    assert(ui.revealCue == cue and cue:IsVisible() and cue:GetParent() == route.ruleControl.statsProTrigger,
        "reuse the cue on the visible rule button")
    assert(route:SetRule("showStamina", nil))
    assert(not search(addon, env, "Stamina"))
    assert(not cue:IsVisible() and not cue:GetScript("OnUpdate"), "changing tabs cancels the destination cue")
    ui.switchToTab(2)
    click(env.StatsProAutoRows)
    assert(route:Set("contextRaid", "gear"))
    assert(search(addon, env, "Stamina") == badge and badge.target == "contextRaid")
    click(badge)
    assert(ui.frame.activeTabIndex == 2 and env.StatsProcontextRaid:IsVisible())
    assert(cue:IsVisible() and cue:GetParent() == env.StatsProcontextRaid.statsProTrigger)
    assert(route:Set("isVisible", false))
    assert(search(addon, env, "Stamina") == badge and badge.target == "isVisible")
    click(badge)
    assert(cue:IsVisible() and cue:GetParent() == env.StatsProVisibleCheck)
    assert(not cue:IsMouseEnabled() and route:Get("isVisible") == false)
    state.combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not cue:IsShown() and not cue:GetScript("OnUpdate"), "combat clears the navigation cue")
    state.combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(not search(addon, env, ""))
    assert(db.isVisible ~= false and not db.contextRaid and db.showStamina)
end

local function list(addon, route, area, combat)
    local result, visible = addon.contextHUD.PreviewRows(route, area, combat)
    local states = {}
    for i, row in ipairs(result) do
        assert(not states[row.id], "a row must appear once")
        assert((i <= visible) == (row.reason == nil), "show eligible rows before exclusions")
        states[row.id] = row.reason or true
    end
    return states, visible
end

for _, forever in ipairs({ false, true }) do
    local state, env, addon, test, route, db = start(forever)
    local width = env.StatsProSituation:GetWidth()
    local combat = env.StatsProSituationCombat
    local previous, forward = env.StatsProSituationPrevious, env.StatsProSituationNext
    local raid, world = env.StatsProSituationcontextRaid, env.StatsProSituationcontextWorld
    assert(not route:IsDirty() and world.statsProButtonRole == "choice")
    assert(forward:IsVisible() and not previous:IsEnabled())
    click(forward)
    click(previous)
    click(raid)
    click(combat)
    assert(raid.statsProButtonRole == "choice" and combat.statsProButtonRole == "choice")
    assert(not route:IsDirty() and test.profileState().settings == db)
    click(combat)
    click(world)

    -- The real fixture is in a raid. Try conflicting draft-only rules and areas.
    assert(route:SetRule("showStamina", "combat"))
    assert(route:SetRule("showDurability", "rest"))
    assert(route:SetRule("showItemLevel", "dungeon"))
    local rows = list(addon, route, "contextDungeon", false)
    assert(rows.showStamina:find("In combat") and rows.showDurability == true and rows.showItemLevel == true)
    rows = list(addon, route, "contextWorld", true)
    assert(rows.showStamina == true and rows.showDurability:find("Out of combat")
        and rows.showItemLevel:find("Dungeon"))
    assert(route:SetRule("showStamina", "pvp"))
    assert(route:SetRule("showItemLevel", "raid"))
    rows = list(addon, route, "contextPvP", true)
    assert(rows.showStamina == true and rows.showItemLevel:find("Raid"))
    rows = list(addon, route, "contextRaid", true)
    assert(rows.showStamina:find("Arena") and rows.showItemLevel == true)
    assert(route:Set("contextRest", "gear"))
    rows = list(addon, route, "contextRest", false)
    assert(rows.showStamina == "Off in this area" and rows.showRepairCost == true)
    assert(route:Set("contextDungeon", addon.contextHUD.Capture(route)))
    assert(route:Set("showStamina", false))
    assert(list(addon, route, "contextDungeon", false).showStamina:find("Arena"))
    assert(not list(addon, route, "contextWorld", true).showStamina)
    assert(route:Set("showStamina", true))
    assert(route:SetRule("showStamina", "form1"))
    state.form = 2
    assert(list(addon, route, "contextWorld", true).showStamina:find("Form 1"))
    state.form = state
    assert(list(addon, route, "contextWorld", true).showStamina == true, "unknown forms must not hide a row")
    state.form = 1
    if not forever then
        assert(route:SetMany({ showRating = false, showPercentage = false, showDefensive = true,
            showBlock = true, showStagger = true }))
        rows = list(addon, route, "contextWorld", false)
        assert(rows.showCrit:find("Rating") and rows.showBlock == "Unavailable" and rows.showStagger == "Unavailable")
    end
    assert(route:Set("isVisible", false))
    local hidden, count = list(addon, route, "contextWorld", true)
    assert(count == 0 and hidden.showStamina == "Panel off")
    assert(db.isVisible ~= false and not db.contextDungeon and not db.contextRest)
    click(env.StatsProLayoutEditorcancel)
    assert(not route:IsDirty() and route:Get("showStamina") and not route:Rule("showStamina"))
    state.combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(addon:RunUpdateStatsSafe() and not route:IsDirty())
    state.combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")

    local frames = #env.__frames
    for _, locale in ipairs({ "enUS", "ruRU", "deDE", "frFR", "itIT", "ptBR", "esES", "esMX",
        "koKR", "zhCN", "zhTW" }) do
        env.StatsProDB.account.forceLocale = locale
        test.cacheSettings()
        addon.profileRuntime.RefreshConfigControls()
        for _, area in ipairs(addon.contextHUD.areas) do
            local tab = env["StatsProSituation" .. area[1]]
            click(tab)
            assert(tab.statsProButtonRole == "choice" and tab.statsProText:GetUnboundedStringWidth() <= tab:GetWidth() - 16)
            local _, anchor, _, x = tab:GetPoint()
            assert((x or anchor) + tab:GetWidth() <= width)
        end
        click(combat)
        assert(combat.statsProText:GetUnboundedStringWidth() <= combat:GetWidth() - 16)
        assert(not route:IsDirty())
    end
    assert(#env.__frames == frames, "preview selections must reuse all controls")
end
print("Retail and Forever draft-only situation previews and visibility reasons passed")
