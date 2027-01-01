local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function click(control)
    assert(control:IsVisible() and control:IsEnabled())
    assert(control:GetScript("OnClick"))(control, "LeftButton")
end
local function start(forever, gearOnly)
    local state = { combat = false, form = 1, dodge = 0 }
    local function stat(_, id) return 50, 50 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        getDodgeChance = function() return state.dodge end,
        unitClassToken = "DRUID", classID = 11, specIndex = 3,
        getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        getInventoryItemDurability = function(slot)
            if slot == 1 then
                state.reads = (state.reads or 0) + 1
                if state.missingWear then return nil, nil end
                if state.restrictedWear then return state, 100 end
                return state.wear or 75, 100
            end
        end,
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
    if gearOnly then
        state.wear = 100
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe())
        db.showDurability, db.showRepairCost, db.contextRest = false, false, "gear"
        local layout = addon.hudLayout.Default()
        layout.rules = { showDurability = "damaged", showRepairCost = "damaged" }
        db.hudLayout = addon.hudLayout.Encode(layout)
        test.cacheSettings()
    end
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
    local hidden, dodge = env.StatsProStatsOnlyHidden,
        forever and env.StatsProForeverDodge or env.StatsProDodgeCheck
    hidden:SetChecked(true)
    click(hidden)
    assert(dodge:IsVisible() and missing:IsVisible() and hidden:GetChecked())
    state.dodge = nil
    assert(addon:RunUpdateStatsSafe())
    assert(missing:IsVisible() and not missing.target and missing.reason == "No reading")
    state.dodge = 5
    assert(addon:RunUpdateStatsSafe())
    assert(not missing:IsVisible() and not dodge:IsVisible() and env.StatsProStatsShowAll:IsVisible(),
        "a positive value leaves the hidden results without a new search")
    state.dodge = 0
    assert(addon:RunUpdateStatsSafe())
    if forever then
        assert(not dodge:IsVisible(), "an unconfirmed zero cannot move a row in or out of results")
        for _, frame in ipairs(env.__frames) do
            if frame.scripts and frame.scripts.OnUpdate then
                frame.scripts.OnUpdate(frame, 2)
                assert(not dodge:IsVisible(), "the first tick is still tentative")
                frame.scripts.OnUpdate(frame, 2)
                break
            end
        end
    end
    assert(dodge:IsVisible() and missing:IsVisible() and missing.target == "zero",
        "a hidden reading re-enters an empty filter")
    state.dodge = 5
    assert(addon:RunUpdateStatsSafe())
    click(env.StatsProStatsShowAll)
    assert(not hidden:GetChecked() and dodge:IsVisible() and env.StatsProStatsSearch:GetText() == "Dodge")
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

-- Only a situational preset requests gear. Inspecting its rule still needs
-- fresh wear, without enabling either normal HUD row or reading repair costs.
for _, forever in ipairs({ false, true }) do
    local state, env, addon, test, route, db = start(forever, true)
    for i, wear in ipairs({ 38, 100, 75 }) do
        state.wear = wear
        local before = state.reads
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe())
        if i == 1 then
            assert(state.reads == before, "no durability query for the world preview")
            click(env.StatsProSituationcontextRest)
        end
        assert(state.reads == before + 1 and test.durabilityState().durabilityLastCompleteWorst == wear,
            "refresh the selected area once for wear " .. wear)
        local result = list(addon, route, "contextRest", false)
        assert((result.showDurability == true) == (wear < 100))
        assert((result.showRepairCost == true) == (wear < 100))
        assert(addon:RunUpdateStatsSafe() and state.reads == before + 1)
        assert(not db.showDurability and not db.showRepairCost and not route:IsDirty())
    end
    state.missingWear = true
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().durabilityRetryScheduled)
    state.combat = nil
    local pending = state.reads
    env.__flushTimers(30)
    assert(addon:RunUpdateStatsSafe() and state.reads == pending)
    state.missingWear, state.combat, state.wear = false, false, 100
    assert(addon:RunUpdateStatsSafe() and state.reads == pending + 1 and test.durabilityState().durabilityComplete,
        "the gear-only preview resumes when combat state becomes readable")
    local rows = list(addon, route, "contextRest", false)
    assert(rows.showDurability:find("Gear damaged") and rows.showRepairCost:find("Gear damaged"))
    assert(addon:RunUpdateStatsSafe() and state.reads == pending + 1)
    click(env.StatsProAutoRows)
    local before = state.reads
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe() and state.reads == before)
end

-- A hidden preview can miss the timer for an incomplete scan. Returning
-- must pick up the now readable gear without an extra inventory event.
for _, forever in ipairs({ false, true }) do
    for _, exit in ipairs({ "collapse", "area", "tab", "exhausted", "reopen" }) do
        local state, env, addon, test, route, db = start(forever, true)
        local function selectRest(show)
            if exit == "collapse" then
                click(env.StatsProAutoRows)
            elseif exit == "tab" then
                addon.settingsUI.context.switchToTab(show and 2 or 1)
            elseif exit == "reopen" then
                if show then
                    addon:OpenConfigMenu()
                    addon.settingsUI.context.switchToTab(2)
                    if not env.StatsProSituation:IsVisible() then click(env.StatsProAutoRows) end
                    click(env.StatsProSituationcontextRest)
                else
                    env.StatsProConfigFrame:Hide()
                end
            else
                click(show and env.StatsProSituationcontextRest or env.StatsProSituationcontextWorld)
            end
        end
        state.missingWear, state.restrictedWear = exit ~= "exhausted", exit == "exhausted"
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        click(env.StatsProSituationcontextRest)
        assert(addon:RunUpdateStatsSafe() and test.durabilityState().durabilityRetryScheduled)
        if exit == "exhausted" then
            -- Unlike an empty inventory, a restricted slot is still unknown after four retries.
            local first = state.reads
            for _ = 1, 4 do
                assert(env.__flushTimers() > 0 and addon:RunUpdateStatsSafe())
            end
            local gear = test.durabilityState()
            assert(not gear.durabilityComplete and not gear.durabilityRetryScheduled)
            assert(addon:RunUpdateStatsSafe() and state.reads == first + 4, "no polling after the retry budget")
        end
        local before = state.reads
        local preview = env.StatsProSituation
        assert(preview:IsVisible())
        selectRest(false)
        if exit == "reopen" then
            assert(not preview:IsVisible(), "closing must also invalidate the draft's pending scan")
        elseif exit == "collapse" or exit == "tab" then
            -- The fixture hides the parent without dispatching child OnHide.
            assert(preview:IsShown() and not preview:IsVisible() and not preview:GetParent():IsVisible())
            local onHide = preview:GetScript("OnHide")
            if onHide then onHide(preview) end
        else
            assert(preview:IsVisible())
        end
        state.missingWear, state.restrictedWear, state.wear = false, false, 100
        env.__flushTimers()
        assert(addon:RunUpdateStatsSafe() and state.reads == before, "hidden preview must not scan")
        selectRest(true)
        assert(preview:IsVisible() and addon:RunUpdateStatsSafe())
        local result = list(addon, route, "contextRest", false)
        assert(test.durabilityState().durabilityComplete and state.reads == before + 1,
            "resume the interrupted gear preview after " .. exit)
        assert(result.showDurability:find("Gear damaged") and result.showRepairCost:find("Gear damaged"))
        assert(addon:RunUpdateStatsSafe() and state.reads == before + 1)
        assert(not db.showDurability and not db.showRepairCost and not route:IsDirty())
    end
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
