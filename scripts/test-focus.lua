local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")

for _, forever in ipairs({true, false}) do
    local state, secret = { combat = false, dodge = .07 }, {}
    local function stat(_, index)
        if not state.missing then return 20, 20 + index end
    end
    local targets = { crit = 800, haste = 1000, mastery = 1000, versatility = 700 }
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = forever and "HUNTER" or "MAGE", specIndex = 1, specID = 64,
        unitStat = stat, foreverAPIs = {
            UnitStat = stat,
            GetDodgeChance = function() if not state.missing then return 9 end end,
            GetDodgeChanceFromAttribute = function() return state.dodge end,
            GetRangedCritChance = function() return 5.3 end,
            GetCritChanceFromStat = function() return .02 end,
        },
        statsProArchonTargets = {
            schemaVersion = 6, snapshots = { mythicPlusCurrent = {
                capturedAt = "2026-11-11", specs = { MAGE = { frost = { targets = targets } } },
            } },
        },
        getCombatRating = function(cr)
            if state.restricted and cr == 4 then return secret end
            if not state.missing then return 800 + cr end
        end,
        inCombatLockdown = function() return state.combat end,
        issecretvalue = function(value) return rawequal(value, secret) end,
    })
    env.IsAltKeyDown = function() return state.ALT or false end
    env.IsControlKeyDown = function() return state.CTRL or false end
    env.IsShiftKeyDown = function() return state.SHIFT or false end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, model = test.profileState().settings, addon.hudLayout
    for id in pairs(model.ids) do db[id] = false end
    db.displayMode, db.isVisible = forever and "split" or "flat", true
    db.showOffensive, db.hideZeroOffensive = true, false
    db.showRating, db.showPercentage = true, true
    local layout = model.Default()
    if forever then
        db.showStamina, db.showAgility, db.showRangedCrit = true, true, true
        db.showDefensive, db.showDodge = true, true
        db.splitDefensive, db.splitOffensive, db.splitCharacter = true, false, false
        layout.order = {"showStamina", "showAgility", "showRangedCrit", "showDodge"}
    else
        db.showCrit, db.showHaste, db.showMastery, db.showVersatility = true, true, true, true
        layout.order = {"showCrit", "showHaste", "showMastery", "showVersatility"}
    end
    db.hudLayout = model.Encode(layout)
    local function update()
        assert(addon:RunUpdateStatsSafe())
    end
    local function choose(key)
        env.StatsProDB.account.focusKey = key
        test.cacheSettings()
        update()
    end
    local function press(key, down)
        state[key] = down
        env.__fireEvent("MODIFIER_STATE_CHANGED", "L" .. key, down and 1 or 0)
    end
    local function hover(index, entered)
        test.fireMainPanelTooltipOverlayForSmoke(index, entered and "OnEnter" or "OnLeave")
    end
    local tooltip = test.getArchonTooltip()

    local function expectMarks(...)
        local expected = {}
        for _, name in ipairs({...}) do expected[name] = true end
        for overlay in pairs(addon.focus.marks) do
            local meta = overlay.statsProTargetMeta
            local key = meta.key or meta.statKey
            assert(expected[key], "unexpected focus link " .. key)
            assert(overlay:IsShown() and overlay.linkFill:IsShown() and overlay.linkEdge:IsShown(), key)
            expected[key] = nil
        end
        assert(not next(expected), "missing focus link " .. tostring(next(expected)))
    end
    local function expectAuto()
        assert(tooltip:IsShown() and addon.focus.auto and tooltip:GetOwner() == addon.focus.auto)
        local meta = tooltip:GetOwner().statsProTargetMeta
        if forever then
            -- A clean first row without confirmable details must not block later rows.
            assert(meta.key == "Agility")
            expectMarks("Agility", "Dodge", "RangedCrit")
        else
            assert(meta.statKey == "crit")
            expectMarks("crit", "haste", "mastery", "versatility")
        end
    end
    local function expectClosed()
        assert(not tooltip:IsShown() and not addon.focus.auto)
        expectMarks()
    end
    for _, key in ipairs({"", "CTRL", "SHIFT", "ALT"}) do
        choose(key ~= "" and key or nil)
        for _, held in ipairs({"CTRL", "SHIFT", "ALT"}) do
            press(held, true)
            update()
            if held == key then expectAuto() else expectClosed() end
            press(held, false)
            expectClosed()
        end
    end

    for _, reduced in ipairs({ false, true }) do
        env.StatsProDB.account.reduceMotion = reduced
        choose("CTRL")
        press("CTRL", true)
        expectAuto()
        if not reduced then
            local tick = assert(tooltip:GetScript("OnUpdate"))
            tick(tooltip, .06)
            assert(tooltip:GetAlpha() > .6 and tooltip:GetAlpha() < 1)
            tick(tooltip, .06)
        end
        assert(tooltip:GetAlpha() == 1 and not tooltip:GetScript("OnUpdate"))
        press("CTRL", false)
        expectClosed()
    end
    env.StatsProDB.account.reduceMotion = false

    -- Hover-only mode still provides normal details. A key release may close
    -- an automatic tooltip but must never steal or dismiss a pointer-owned one.
    choose(nil)
    hover(2, true)
    assert(tooltip:IsShown() and not addon.focus.auto)
    local owner = tooltip:GetOwner()
    if forever then expectMarks("Agility", "Dodge", "RangedCrit") else expectMarks() end
    choose("CTRL")
    press("CTRL", true)
    assert(tooltip:GetOwner() == owner and not addon.focus.auto)
    if not forever then expectMarks("crit", "haste", "mastery", "versatility") end
    press("CTRL", false)
    assert(tooltip:IsShown() and tooltip:GetOwner() == owner)
    if not forever then expectMarks() end

    -- Once the primary reading goes stale, its tooltip may retain the last
    -- value but must drop contributions. Stale rows cannot acquire focus.
    state.missing = true
    update()
    local meta = test.panelTooltipState("main").lastTargetRows[2]
    assert((meta.state or meta.comparisonState) == (forever and "stale" or "lastKnown"))
    expectMarks()
    hover(2, false)
    press("CTRL", true)
    expectClosed()
    state.missing = false
    update()
    expectAuto()

    if forever then
        -- Entering Stamina (no health breakdown in this fixture) used to leave
        -- Agility stuck after key release and pointer exit.
        hover(1, true)
        expectClosed()
        update()
        expectClosed()
        press("CTRL", false)
        hover(1, false)
        expectClosed()
        state.dodge = 0
        hover(2, true)
        expectMarks("Agility", "RangedCrit")
        hover(2, false)
        state.dodge = .07
        test.firePanelTooltipOverlayForSmoke("side", 1, "OnEnter")
        expectMarks("Dodge", "Agility")
        test.firePanelTooltipOverlayForSmoke("side", 1, "OnLeave")
    else
        -- A restricted sibling cannot contribute to the Archon overview.
        press("CTRL", false)
        hover(2, true)
        state.restricted = true
        press("CTRL", true)
        assert(tooltip:IsShown() and tooltip:GetOwner() == owner)
        expectMarks()
        state.restricted = false
        press("CTRL", false)
        hover(2, false)
    end
    expectClosed()

    state.CTRL = secret
    env.__fireEvent("MODIFIER_STATE_CHANGED", "LCTRL", 1)
    expectClosed()
    press("CTRL", true)
    expectAuto()
    local prior = tooltip:GetOwner()
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    expectClosed()
    assert(not prior.linkFill:IsShown() and not prior.linkEdge:IsShown())
    update() -- The event is authoritative even before lockdown changes.
    expectClosed()
    state.combat = true
    press("CTRL", false)
    press("CTRL", true)
    update()
    expectClosed()
    state.combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    update()
    expectAuto()
    press("CTRL", false)
    expectClosed()
end

print("Focus modifier, hover ownership, links and combat checks passed on Retail and Forever")
