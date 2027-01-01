local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")

local function loadStatsPro(forever, options)
    options = options or {}
    options.forever = forever
    options.unitGUID = function() return "Player-SelfTest-Regression" end
    options.getSpecialization = function() return 1 end
    options.specID = 73
    options.specRole = "TANK"
    local env, addon, test = fixtures.loadStatsPro(options.locale or "enUS", options)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    return env, addon, test
end

for _, forever in ipairs({ false, true }) do
    -- The event can lead the API both on entry and near the end of a fight.
    local env, addon = loadStatsPro(forever, { inCombatLockdown = function() return false end })
    local guided = addon.selfTest
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not guided.Start() and not guided.IsActive(), "combat event blocks the start of a diagnosis")
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(guided.Start())
    for _ = 1, guided.oocTarget do guided.OnTick() end
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    for _ = 1, guided.recoveryNeeded + 1 do guided.OnTick() end
    assert(guided.state == "combat-collect" and guided.combatCount > 0 and not env.__lastStaticPopup)
    guided.Finish("timeout")
    assert(guided.deferredWindow and not env.__lastStaticPopup, "report waits for the combat-end event")
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(not guided.deferredWindow and env.__lastStaticPopup.key == "STATSPRO_SELFTEST_COPY")
end

local function expectProbe(probe, wantedStatus, wantedValue, label)
    local status, value = probe()
    assert(status == wantedStatus and value == wantedValue, label)
end

do
    local amount = 5
    local _, addon = loadStatsPro(false, {
        getCombatRatingBonus = function() return amount end,
        getVersatilityBonus = function() return amount end,
    })
    local function versatility() return addon.selfTest.ProbeRow("versatility") end
    expectProbe(versatility, 0, 10, "finite versatility sum")
    amount = 1e308
    expectProbe(versatility, 2, nil, "overflow must not enter the comparison range")
end

for _, forever in ipairs({ false, true }) do
    local secret = {}
    local mode, wear = "normal", 70
    local combat = false
    local slot, tooltipReads = forever and 18 or 1, 0
    local env, addon, test = loadStatsPro(forever, {
        statsProDB = { showDurability = true, showRepairCost = true },
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, secret) end,
        getInventoryItemDurability = function(index)
            if index ~= slot then return nil, nil end
            if mode == "throw" then error("wear read failed") end
            if mode == "partial" then return wear end
            if mode == "restricted-wear" then return secret, 100 end
            if mode == "uncached" then return nil, nil end
            return wear, 100
        end,
        getTooltipInventoryItem = function()
            tooltipReads = tooltipReads + 1
            return { repairCost = mode == "restricted-cost" and secret or 300 }
        end,
    })
    local guided = addon.selfTest
    expectProbe(guided.ProbeDurability, 0, 70, "valid wear is clean")
    expectProbe(guided.ProbeRepair, 0, 300, "read repair is clean")
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    expectProbe(guided.ProbeRepair, 2, nil, "combat entry clears a stale price before lockdown catches up")
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    expectProbe(guided.ProbeRepair, 0, 300, "clean quote belongs to the event's combat phase")
    mode = "restricted-cost"
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    expectProbe(guided.ProbeRepair, 1, nil, "restricted quote is identified even with a late combat API")
    mode = "normal"
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    expectProbe(guided.ProbeRepair, 2, nil, "out-of-combat price is unknown in a new phase")
    env.__fireEvent("MERCHANT_SHOW")
    assert(addon:RunUpdateStatsSafe())
    expectProbe(guided.ProbeRepair, 0, 300, "fresh combat price is clean")
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    combat, mode = true, "restricted-cost"
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    expectProbe(guided.ProbeRepair, 2, nil, "price from a previous encounter is unknown")
    env.__fireEvent("MERCHANT_SHOW")
    assert(addon:RunUpdateStatsSafe())
    expectProbe(guided.ProbeRepair, 1, nil, "fresh combat tooltip cost is protected")
    combat, mode = false, "normal"
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    wear = 50
    expectProbe(guided.ProbeDurability, 0, 50, "fresh valid wear beats cached wear")
    mode = "throw"
    expectProbe(guided.ProbeDurability, 2, nil, "live wear error does not reuse cached wear")
    mode = "partial"
    expectProbe(guided.ProbeDurability, 2, nil, "half wear pair is unknown")
    mode = "restricted-wear"
    expectProbe(guided.ProbeDurability, 1, nil, "protected wear stays secret")
    mode = "uncached"
    env.GetInventoryItemID = function(_, index) if index == slot then return 42 end end
    env.C_Item = { IsItemDataCachedByID = function() return false end }
    expectProbe(guided.ProbeDurability, 2, nil, "uncached equipped wear is unknown")
    mode = "restricted-cost"
    env.__fireEvent("MERCHANT_SHOW")
    expectProbe(guided.ProbeRepair, 2, nil, "dirty repair does not reuse the cached cost")
    assert(addon:RunUpdateStatsSafe())
    expectProbe(guided.ProbeRepair, 1, nil, "protected tooltip cost stays secret with clean wear")

    guided.CaptureEnv()
    local settings = test.profileState().settings
    local before = tooltipReads
    settings.showRepairCost = false
    test.cacheSettings()
    env.__fireEvent("MERCHANT_SHOW")
    assert(addon:RunUpdateStatsSafe())
    assert(tooltipReads == before, "disabled repair performs no tooltip reads")
    expectProbe(guided.ProbeRepair, 2, nil, "unread repair cost is not a clean zero")
    assert(guided.TakeSample(false, false))
    assert(guided.samples[1].rows.repair.s == 2, "a captured repair row remains truthful after being disabled")
end

for _, forever in ipairs({ false, true }) do
    local slot = forever and 18 or 17
    local equippedID, damagedWear = 1001, 40
    local restricted, protectedWear = false, {}
    local env, addon = loadStatsPro(forever, {
        statsProDB = { showDurability = true, showRepairCost = true },
        issecretvalue = function(value) return rawequal(value, protectedWear) end,
        getInventoryItemDurability = function(index)
            if index == 1 then return restricted and protectedWear or 80, 100 end
            if index == slot and damagedWear then return damagedWear, 100 end
        end,
        getTooltipInventoryItem = function(_, index) return { repairCost = index == slot and 300 or 100 } end,
    })
    env.GetInventoryItemID = function(_, index)
        if index == slot then return equippedID end
    end
    env.Enum = { InventoryType = { IndexHoldableType = 23, IndexRelicType = 28 } }
    env.C_Item = {
        IsItemDataCachedByID = function() return true end,
        GetItemInventoryTypeByID = function(id)
            if id == 1002 then return forever and 28 or 23 end
        end,
    }
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe())
    env.SlashCmdList.STATSPRO("selftest")
    local function expectGearSample(expected, message)
        assert(env.__fireTickers(1) > 0)
        local samples = addon.selfTest.samples
        local rows = assert(samples[#samples]).rows
        assert(rows.durability.s == expected and rows.repair.s == expected, message)
    end
    expectGearSample(2, "the first unchanged pair after an equip is still awaiting confirmation")
    for _ = 1, #addon.durabilityRuntime.retryDelays do
        assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe())
    end
    expectGearSample(0, "settled equipment totals are clean in the self-test")

    equippedID = 1002
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe())
    expectGearSample(2, "a contradictory equipment identity leaves both diagnostic totals unknown")

    restricted = true
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    expectGearSample(1, "a conflicting equipment identity does not mask a restricted reading")

    restricted, damagedWear = false, nil
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    expectGearSample(0, "the self-test reports clean totals after both equipment readings settle")
    env.SlashCmdList.STATSPRO("selftest")
end

for _, forever in ipairs({ false, true }) do
    local combat = false
    local env, addon = loadStatsPro(forever, {
        locale = forever and "ruRU" or "enUS",
        inCombatLockdown = function() return combat end,
    })
    local guided = addon.selfTest
    assert(guided.Start())
    for _ = 1, guided.oocTarget do guided.OnTick() end
    local messages = table.concat(env.__prints, "\n")
    if forever then
        assert(not messages:find("Hit a training dummy", 1, true), "Forever prompt does not require a training dummy")
        assert(messages:find("существ", 1, true), "Forever prompt is localized")
    else
        assert(messages:find("Hit a training dummy", 1, true), "Retail combat prompt is retained")
    end
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    for _ = 1, guided.recoveryNeeded do guided.OnTick() end
    local totals = assert(guided.report).totals
    assert(totals.combat == 0 and totals.recovery == guided.recoveryNeeded
        and not totals.recovered, "combat without a recorded sample cannot report successful recovery")

    rawset(env.C_AddOns, "IsAddOnLoaded", function() return true, false end)
    assert(guided.ReadAddonLoaded("DoYouNeedIt") == false, "loading is not loaded")
    rawset(env.C_AddOns, "IsAddOnLoaded", function() return true, true end)
    assert(guided.ReadAddonLoaded("DoYouNeedIt") == true, "modern loaded result is used")
    env.IsAddOnLoaded = function() return true, true end
    rawset(env.C_AddOns, "IsAddOnLoaded", function() return true end)
    assert(guided.ReadAddonLoaded("DoYouNeedIt") == nil, "malformed modern result cannot fall back")
    rawset(env.C_AddOns, "IsAddOnLoaded", nil)
    assert(guided.ReadAddonLoaded("DoYouNeedIt") == true, "missing modern method uses the legacy alias")
end

for _, forever in ipairs({ false, true }) do
    local protectedString = "protected-sibling-marker"
    local env, addon = loadStatsPro(forever, {
        issecretvalue = function(value) return rawequal(value, protectedString) end,
    })
    local guided = addon.selfTest
    local function failIndex(_, key) error("unexpected diagnostic lookup: " .. key) end
    env.DoYouNeedItSelfTest = setmetatable({}, { __index = failIndex })
    env.ApplicantScoutSelfTest = { finishedAt = 1720000000 }
    env.C_AddOns = {
        GetAddOnMetadata = function(name, field)
            assert(field == "Version")
            return name == "DoYouNeedIt" and protectedString or "1.2.3"
        end,
        IsAddOnLoaded = function() return true, true end,
    }
    env.SlashCmdList.STATSPRO("selftest all")
    local messages = table.concat(env.__prints, "\n")
    assert(messages:find("DoYouNeedIt loaded ?, report (unrecognized shape)", 1, true),
        "a malformed sibling report and protected version are unrecognized")
    assert(messages:find("ApplicantScout loaded 1.2.3, report 1720000000", 1, true),
        "a malformed sibling cannot suppress the following valid sibling")
    assert(not messages:find(protectedString, 1, true), "protected metadata cannot reach diagnostic output")
    rawset(env, "DoYouNeedItSelfTest", { finishedAt = protectedString })
    assert(guided.ReadSiblingReportState("DoYouNeedItSelfTest") == "report (unrecognized shape)",
        "a protected sibling timestamp is unrecognized")
    rawset(env, "ApplicantScoutSelfTest", { finishedAt = "ready" })
    assert(guided.ReadSiblingReportState("ApplicantScoutSelfTest") == "report ready",
        "a clean sibling timestamp string is accepted")
    rawset(env, "C_AddOns", setmetatable({}, { __index = failIndex }))
    assert(guided.ReadAddonVersion("DoYouNeedIt") == nil, "a malformed metadata API is unavailable")
end

for _, scenario in ipairs({ { cycles = 1, ticks = 24 }, { cycles = 25, ticks = 1 } }) do
    local combat = false
    local env, addon, test = loadStatsPro(true, {
        inCombatLockdown = function() return combat end,
    })
    local settings = test.profileState().settings
    for _, rows in pairs(addon.forever.rows) do
        for _, definition in ipairs(rows) do settings[definition.showKey] = true end
    end
    settings.showOffensive, settings.showDefensive, settings.showTertiary = true, true, true
    settings.showDurability, settings.showRepairCost = true, true
    test.cacheSettings()

    local guided = addon.selfTest
    assert(guided.Start())
    for _ = 1, guided.oocTarget do guided.OnTick() end
    for cycle = 1, scenario.cycles do
        combat = true
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        for _ = 1, scenario.ticks do guided.OnTick() end
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        local recoveryTicks = cycle == scenario.cycles and guided.recoveryNeeded or 2
        for _ = 1, recoveryTicks do guided.OnTick() end
    end

    local report = assert(guided.report)
    local payload = assert(guided.BuildPayload())
    local shown, omitted = payload:match("\nshown=(%d+)\nomitted=(%d+)$")
    assert(tonumber(omitted) > 0, "fixture truncates a full Forever diagnostic")
    assert(tonumber(shown) + tonumber(omitted) == #report.samples, "truncation accounts for each sample")
    assert(#payload <= guided.payloadBudget, "footer fits within the copy budget")
    local lastSequence = 0
    for sequence in payload:gmatch("\ns%.(%d+) ") do
        assert(tonumber(sequence) > lastSequence, "selected lines retain chronological order")
        lastSequence = tonumber(sequence)
    end
    local firstCombat, lastCombat
    for _, sample in ipairs(report.samples) do
        if sample.combat then
            firstCombat = firstCombat or sample.seq
            lastCombat = sample.seq
        end
    end
    local function includes(sequence) return payload:find("\ns." .. sequence .. " ", 1, true) end
    assert(includes(firstCombat) and includes(lastCombat), "both combat boundaries survive truncation")
    for sequence = lastCombat + 1, #report.samples do
        assert(includes(sequence), "recovery sample survives truncation")
    end
end

for _, forever in ipairs({ false, true }) do
    local combat = false
    local env, addon = loadStatsPro(forever, { inCombatLockdown = function() return combat end })
    local guided = addon.selfTest
    assert(guided.Start())
    for _ = 1, guided.oocTarget do guided.OnTick() end
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    guided.OnTick()
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    for tick = 2, guided.combatTimeoutTicks do
        if tick % 2 == 0 then combat = nil else combat = false end
        guided.OnTick()
    end
    local report = assert(guided.report, "intermittently unreadable recovery reaches the sampling deadline")
    assert(guided.state == "done" and report.totals.timeout and not report.totals.recovered
        and guided.ticker == nil, "incomplete recovery stops sampling without claiming recovery")

    local payload = assert(guided.BuildPayload())
    assert(guided.windowRetryToken, "unreadable combat state schedules a bounded copy retry")
    env.__flushTimers(1)
    assert(guided.deferredWindow and not guided.windowRetryToken,
        "unreadable combat state cannot keep a copy retry alive indefinitely")
    combat = false
    addon:OpenConfigMenu()
    assert(not guided.deferredWindow and guided.report == report
        and guided.BuildPayload() == payload, "Settings reopens the existing report without another combat event")
    assert(guided.Start(), "a timed-out report can be followed by a fresh run")
    for _ = 1, guided.oocTarget do guided.OnTick() end
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    for _ = 1, guided.combatTimeoutTicks - guided.recoveryNeeded do guided.OnTick() end
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    for _ = 1, guided.recoveryNeeded do guided.OnTick() end
    report = assert(guided.report)
    assert(guided.state == "done" and report.totals.recovered and not report.totals.timeout,
        "complete recovery on the final tick takes precedence over timeout")
end

for _, forever in ipairs({ false, true }) do
    local combat = false
    local env, addon = loadStatsPro(forever, { inCombatLockdown = function() return combat end })
    local guided = addon.selfTest
    assert(guided.Start())
    for _ = 1, guided.oocTarget do guided.OnTick() end
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    for _ = 1, guided.combatTimeoutTicks do guided.OnTick() end
    assert(guided.state == "done" and guided.deferredWindow and env.StatsProSelfTest.report)
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(guided.deferredWindow and not env.__lastStaticPopup, "stale combat still defers the report")
    combat = false
    env.__flushTimers(1)
    assert(not guided.deferredWindow and env.__lastStaticPopup.key == "STATSPRO_SELFTEST_COPY",
        "report opens after combat state catches up without a second event")

    assert(guided.Start())
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    guided.Finish("timeout")
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    env.__flushTimers(1)
    assert(guided.deferredWindow and guided.windowRetryToken == nil, "stale combat retry is bounded")
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(not guided.deferredWindow, "later combat end can resume the deferred report")

    assert(guided.Start())
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    guided.Finish("timeout")
    local schedule = env.C_Timer.After
    local pending
    env.C_Timer.After = function(_, callback)
        pending = callback
        error("timer rejected after enqueuing")
    end
    assert(pcall(env.__fireEvent, "PLAYER_REGEN_ENABLED"),
        "a rejected deferred-report timer cannot abort combat-end handling")
    env.C_Timer.After = schedule
    local ticker
    for _, frame in ipairs(env.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then ticker = frame; break end
    end
    assert(ticker and pending and guided.deferredWindow)
    combat = false
    ticker.scripts.OnUpdate(ticker, 0.11)
    assert(not guided.deferredWindow and not guided.windowRetryToken,
        "the HUD ticker opens the deferred report after the failed timer")
    local shown = env.StaticPopup_Show
    local showCount = 0
    env.StaticPopup_Show = function(...)
        showCount = showCount + 1
        return shown(...)
    end
    pending()
    env.StaticPopup_Show = shown
    assert(showCount == 0, "the obsolete timer must not reopen the report")
end

for _, forever in ipairs({ false, true }) do
    local combat = false
    local env, addon = loadStatsPro(forever, { inCombatLockdown = function() return combat end })
    local guided = addon.selfTest
    assert(guided.Start())
    for _ = 1, guided.oocTarget do guided.OnTick() end
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    guided.OnTick()
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")

    assert(addon:OpenConfigMenu() ~= false)
    local ui = addon.profileUI
    ui.OpenManager(true)
    ui.ShowTransferImportEntry({}, {})
    local input = env.StatsProProfileTransferEditBox
    local code = assert(addon.profileTransfer.Serialize("Profile draft", { showCrit = true }, { stats = true }))
    input:SetText(code)
    assert(ui.PreviewTransferImport())
    local preview = ui.transferState
    for _ = 1, guided.recoveryNeeded do guided.OnTick() end
    assert(guided.state == "done" and env.StatsProSelfTest.report)
    assert(guided.deferredWindow and ui.transferState == preview and input:GetText() == code,
        "finished self-test must preserve the open import draft")

    ui.CloseOperationDialog()
    ui.ShowTransferImportEntry({}, {})
    input:SetText(code)
    env.__flushTimers(0)
    assert(guided.deferredWindow and ui.transferState.kind == "import-entry" and input:GetText() == code,
        "a newly opened dialog remains the owner")
    ui.CloseOperationDialog()
    env.__flushTimers(0)
    assert(not guided.deferredWindow and ui.transferState.kind == "selftest" and input:GetText():match("^SPS1:"),
        "report opens after the profile dialog closes")
end

for _, forever in ipairs({ false, true }) do
    local env, addon = loadStatsPro(forever)
    assert(addon:OpenConfigMenu() ~= false)
    local ui = addon.profileUI
    ui.OpenManager(true)
    local guided = addon.selfTest
    assert(guided.Start())
    guided.Finish("ok")
    local report = assert(ui.transferState)
    assert(report.kind == "selftest" and env.StatsProProfileOperationDialog:IsShown())
    env.__fireEvent("UNIT_NAME_UPDATE", "player")
    assert(ui.transferState == report and env.StatsProProfileOperationDialog:IsShown(),
        "pending context refresh preserves a detached report")
    assert(addon.profileRuntime.CloseOwnedSettingsModals())
    assert(ui.transferState == report and env.StatsProProfileOperationDialog:IsShown(),
        "context cleanup preserves a detached report")
    env.StatsProProfileManager:Hide()
    assert(ui.transferState == report and env.StatsProProfileOperationDialog:IsShown(),
        "profile manager closure preserves a detached report")
    ui.CloseOperationDialog()
    assert(not ui.transferState and not env.StatsProProfileOperationDialog:IsShown(),
        "the report still closes explicitly")
end

for _, scenario in ipairs({
    { forever = false }, { forever = true },
    { forever = false, unreadableAtOpen = true },
    { forever = true, unreadableAtOpen = true },
}) do
    local combat, combatReadable = false, true
    local env, addon = loadStatsPro(scenario.forever, {
        inCombatLockdown = function()
            if combatReadable then return combat end
        end,
    })
    local showPopup = env.StaticPopup_Show
    env.StaticPopup_Show = function(which, ...)
        -- Blizzard can reject a popup when no dialog slot is available.
        if which == "STATSPRO_SELFTEST_COPY" then return nil end
        return showPopup(which, ...)
    end

    env.SlashCmdList.STATSPRO("selftest")
    local guided = addon.selfTest
    env.__fireTickers(guided.oocTarget)
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__fireTickers(4)
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    env.__fireTickers(guided.recoveryNeeded)
    local report = assert(guided.report)
    local savedReport = assert(env.StatsProSelfTest.report)
    local payload = assert(guided.BuildPayload())
    assert(guided.state == "done" and not env.StatsProConfigFrame,
        "a rejected popup keeps the completed report before Settings exists")

    combatReadable = not scenario.unreadableAtOpen
    addon:OpenConfigMenu()
    local ui = addon.profileUI
    local dialog = assert(env.StatsProProfileOperationDialog)
    if scenario.unreadableAtOpen then
        assert(guided.deferredWindow and not dialog:IsShown(),
            "unreadable combat state cannot open the report immediately")
        combatReadable = true
        env.__flushTimers(1)
    end
    assert(dialog:IsShown() and ui.transferState.kind == "selftest"
        and ui.transferEditBox:GetText() == payload,
        "opening Settings presents the retained report without a new run")
    assert(rawequal(guided.report, report) and rawequal(env.StatsProSelfTest.report, savedReport),
        "copy handoff preserves the existing runtime and saved report")
    ui.CloseOperationDialog()
    addon:OpenConfigMenu()
    addon:OpenConfigMenu()
    assert(not dialog:IsShown(), "reopening Settings cannot reopen an already presented report")
end

for _, forever in ipairs({ false, true }) do
    local env, addon = loadStatsPro(forever)
    local guided = addon.selfTest
    local nativeTicker, nativeAfter = env.C_Timer.NewTicker, env.C_Timer.After
    local function reject() error("timer unavailable") end
    env.C_Timer.NewTicker, env.C_Timer.After = reject, reject
    assert(not guided.Start() and not guided.IsActive(),
        "a failed native ticker and fallback must not leave an active run")
    env.C_Timer.After = nativeAfter
    assert(guided.Start() and guided.IsActive(), "fallback can start a new run")
    env.C_Timer.After = reject
    env.__flushTimers(0.5)
    assert(not guided.IsActive(), "a failed recurring fallback must end the run")
    env.C_Timer.NewTicker, env.C_Timer.After = nativeTicker, nativeAfter
    assert(guided.Start() and guided.IsActive(), "native ticker recovers after a failed run")
    guided.Stop()
end

print("StatsPro self-test diagnostics regressions passed")
