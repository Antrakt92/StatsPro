-- Run with Lua 5.1 from the repository root.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function click(control)
    return assert(control:GetScript("OnClick"))(control, "LeftButton")
end
local function start(forever, root, locale)
    local state = { time = 0, stamina = 50 }
    local function stat(_, id)
        if id == 3 then return state.stamina, state.stamina end
    end
    local env, addon, test = fixtures.loadStatsPro(locale or "enUS", {
        statsProDB = root or { showStamina = true, showMainStat = false, showOffensive = false,
            showTertiary = false, showDefensive = false, showItemLevel = false, showDurability = false,
            showRepairCost = false },
        unitGUID = function() return "Player-1" end, getTime = function() return state.time end,
        forever = forever, foreverAPIs = {
            UnitStat = stat,
            GetRangedCritChance = function() return state.crit end,
            GetManaRegen = function() return state.mana, 0 end,
        }, unitStat = stat, specIndex = 3,
        getDodgeChance = function() return state.dodge end,
        getParryChance = function() return state.parry end,
        getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 90, 100 end
            if slot == 2 then return 10, 100 end
        end,
        inCombatLockdown = function() return state.combat == true end,
        issecretvalue = function(value) return rawequal(value, 654321) or rawequal(value, 654322) end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function tick(time, value)
        state.time, state.stamina = time, value
        assert(addon:RunUpdateStatsSafe())
    end
    test.profileState().account.showStatChanges = true
    test.cacheSettings()
    tick(0, 50)
    return env, addon, test, tick, state
end

for _, forever in ipairs({ false, true }) do
    do
        local game, _, api = start(forever)
        local account = api.profileState().account
        for _, changes in ipairs({ true, false }) do
            account.showStatChanges = changes
            api.cacheSettings()
            if not changes then game.SlashCmdList.STATSPRO("compare") end
            game.SlashCmdList.STATSPRO("debug routing")
            assert(game.__prints[#game.__prints]:find("debug routing: PASS", 1, true))
        end
    end
    do
        local game, product, api, update = start(forever)
        local function stamina(value, expected)
            game.UnitStat = function(_, id) if id == 3 then return value, value end end
            update(.5, value)
            local text = api.panelFontState().mainFontRegions[3]:GetText()
            assert(text:find(expected .. "|r", 1, true), "unexpected Stamina " .. text)
        end
        stamina(2147483647, "2147483647")
        stamina(2147483749.5, "2147483749")
        stamina(-2147483749.5, "-2147483749")
        stamina(-2.9, "-2")
        stamina(107, "107")
        product.smartCompare.Open()
        game.UnitStat = function(_, id) if id == 3 then return 80, nil, 30, -3 end end
        update(1, 80)
        assert(api.panelFontState().mainFontRegions[3]:GetText():find("107|r", 1, true),
            "incomplete modified stat should retain its last clean display")
        game.StatsProCompareName:SetText("Incomplete")
        click(game.StatsProCompareSave)
        local refs = api.profileState().characters["Player-1"].statReferences
        local saved = refs and refs[forever and 1 or 64]
        assert(not (saved and saved[1] and saved[1].data["showStamina.number"]),
            "neither base nor stale display is a fresh snapshot")
        if not forever then
            game.UnitStat = function(_, id) if id == 3 then return 83 end end
            update(1.5, 83)
            assert(api.panelFontState().mainFontRegions[3]:GetText():find("83|r", 1, true),
                "base-only compatibility")
        end
        stamina(110, "110")
    end
    do
        local _, _, api, update, sample = start(forever)
        local settings = api.profileState().settings
        settings.showDefensive, settings.showDodge, settings.hideZeroDefensive = true, true, false
        api.cacheSettings()
        local function dodge(time, value, expected)
            sample.dodge = value
            update(time, 50)
            local fonts = api.panelFontState().mainFontRegions
            local text = fonts[2]:GetText() .. fonts[3]:GetText()
            assert(text:find(expected .. "|r", 1, true)
                and not text:find(forever and "-0.00%|r" or "-0.0%|r", 1, true), text)
        end
        dodge(1, forever and -.0049 or -.049, forever and "0.00%" or "0.0%")
        dodge(2, forever and -.0051 or -.051, forever and "-0.01%" or "-0.1%")
    end
    do
        local game, product = start(forever)
        local function owner(name)
            local found = {}
            for _, key in ipairs(game.UISpecialFrames) do
                if key:match("^StatsPro") then found[#found+1] = key end
            end
            assert(#found == 1 and found[1] == name, name .. " expected, got " .. table.concat(found, ", "))
        end
        local function escape()
            for _, key in pairs(game.UISpecialFrames) do
                local frame = game[key]
                if frame and frame:IsShown() then frame:Hide() end
            end
            game.__flushTimers(.1)
        end
        product:OpenConfigMenu()
        local host = game.StatsProConfigFrame
        host.SwitchToTab(3)
        for _, name in ipairs({ "Language", "Font" }) do
            local control = game["StatsPro" .. name .. "DropdownButton"]
            local popup = name == "Font" and "StatsProFontPicker" or "StatsProSettingsMenu"
            game.SlashCmdList.STATSPRO("compare")
            local input = game.StatsProCompareName
            input:SetText("PvP")
            input:SetFocus()
            table.insert(game.UISpecialFrames, "OtherAddon")
            click(control)
            owner(popup)
            assert(not input:HasFocus())
            escape()
            assert(host:IsVisible() and input:IsVisible() and input:GetText() == "PvP")
            owner("StatsProCompare")
            escape()
            owner("StatsProConfigFrame")
            click(control)
            game[popup]:Hide()
            game.SlashCmdList.STATSPRO("compare")
            game.__flushTimers(.1)
            owner("StatsProCompare")
            escape()
            click(control)
            game.SlashCmdList.STATSPRO("compare")
            assert(not game[popup]:IsVisible())
            game.__flushTimers(.1)
            owner("StatsProCompare")
            escape()
            owner("StatsProConfigFrame")
            game.SlashCmdList.STATSPRO("compare")
            click(control)
            game[popup]:Hide()
            host:Hide()
            game.__flushTimers(.1)
            owner("StatsProCompare")
            escape()
            product:OpenConfigMenu()
            host.SwitchToTab(3)
        end
        host:Hide()
        game.SlashCmdList.STATSPRO("compare")
        product:OpenConfigMenu()
        owner("StatsProCompare")
        escape()
        owner("StatsProConfigFrame")
    end
    local env, addon, test, tick, state = start(forever)
    local compare = addon.smartCompare
    env.SlashCmdList.STATSPRO("help")
    assert(table.concat(env.__prints, "\n"):find("/ss compare", 1, true), "comparison shortcut in help")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    tick(.3, 54)
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    tick(.7, 58)
    assert(not env.StatsProCompareToast, "coalesce equipment changes")
    tick(1, 62)
    local toast = env.StatsProCompareToast
    assert(toast:IsShown() and toast.rows[1][1]:GetText() == "Stamina")
    assert(toast.rows[1][2]:GetText() == "50" and toast.rows[1][3]:GetText() == "62")
    assert(toast.rows[1][4]:GetText() == "+12", "first and last clean sample")
    compare.Open()
    local frame = env.StatsProCompare
    assert(frame:IsShown() and not toast:IsShown() and frame.rows[1][4]:GetText() == "+12")
    local function save(name)
        env.StatsProCompareName:SetText(name)
        click(env.StatsProCompareSave)
    end
    local spec = forever and 1 or 64
    local function records()
        local refs = test.profileState().characters["Player-1"].statReferences
        return refs and refs[spec]
    end
    save("invalid|name")
    assert(not records())
    local original = test.profileState().characters
    test.profileOps.setFailureStage("commit")
    save("Rollback")
    assert(test.profileState().characters == original and not records(), "failed save preserves character identity")
    save("PvP")
    assert(records()[1].name == "PvP" and records()[1].data["showStamina.number"] == 62)
    tick(1.5, 58)
    assert(frame.rows[1][4]:GetText() == "-4", "saved reference stays pinned")
    save("PvP")
    assert(#records() == 1, "duplicate cannot overwrite")
    save("Арена")
    save("副本")
    save("전장")
    save("Overflow")
    assert(#records() == 4 and records()[2].name == "Арена")
    click(env.StatsProCompareNext)
    assert(frame.rows[1][4]:GetText() == "+8", "compare to original")
    click(env.StatsProCompareNext)
    assert(frame.rows[1][4]:GetText() == "-4")
    click(env.StatsProCompareDelete)
    assert(#records() == 4, "require confirmation")
    click(env.StatsProCompareDelete)
    assert(#records() == 3 and records()[1].name == "Арена")
    click(env.StatsProCompareClose)
    addon:OpenConfigMenu()
    addon.settingsUI.context.switchToTab(1)
    local opener = env.StatsProCompareOpen
    local function expectBlocked(key)
        local reason = opener.statsProControlBlockers and opener.statsProControlBlockers.dependency
        assert(not opener:IsEnabled() and reason and reason.key == key, "missing Compare explanation for " .. key)
        env.SlashCmdList.STATSPRO("compare")
        assert(not frame:IsShown() and env.__prints[#env.__prints]:find(key, 1, true))
    end
    assert(opener:IsVisible() and opener:IsEnabled())
    local ui = addon.settingsUI.context
    click(env.StatsProQuickSetupDisclosure)
    local collection = ui.quickSetup.collections.obsidian
    local launch = env.StatsProSetupLauncher
    assert(opener:IsEnabled() and launch:IsEnabled())
    local function hover(event)
        if collection.scripts[event] then collection.scripts[event](collection) end
        for _, hook in ipairs(collection.hooks[event] or {}) do hook(collection) end
    end
    hover("OnEnter")
    env.__flushTimers(.22)
    assert(addon:RunUpdateStatsSafe() and addon.hudPresets.session.hover == collection)
    expectBlocked("Apply or cancel the preview first.")
    assert(not launch:IsEnabled())
    hover("OnLeave")
    assert(not addon.hudPresets.session and opener:IsEnabled() and launch:IsEnabled())
    click(ui.quickSetup.buttons.tank)
    assert(addon.hudPresets.session)
    expectBlocked("Apply or cancel the preview first.")
    click(ui.quickSetup.cancel)
    assert(not addon.hudPresets.session and opener:IsEnabled())
    ui.switchToTab(3)
    assert(addon.appearancePresets.StartPreview("runic"))
    ui.switchToTab(1)
    expectBlocked("Apply or cancel the preview first.")
    click(env.StatsProLayoutEditorcancel)
    assert(opener:IsEnabled())
    env.SlashCmdList.STATSPRO("hide")
    expectBlocked("Stats panel hidden")
    env.SlashCmdList.STATSPRO("show")
    assert(opener:IsVisible() and opener:IsEnabled())
    click(opener)
    assert(frame:IsShown(), "open from Stats")
    state.combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not compare.open and not frame:IsShown() and not toast:IsShown())
    compare.Open()
    assert(not frame:IsShown())
    state.combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    tick(2.1, 30)
    assert(not toast:IsShown(), "no combat bridge")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    tick(2.4, nil)
    tick(2.9, 40)
    assert(not toast:IsShown(), "a missing live reading breaks the comparison")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    test.cacheSettings()
    tick(3.6, 70)
    assert(not toast:IsShown(), "settings change breaks the comparison")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    tick(4.3, 75)
    assert(toast:IsShown())
    toast:GetScript("OnUpdate")(toast, 6.1)
    assert(not toast:IsShown())
    local fresh, other, otherTest, update = start(forever, env.StatsProDB, "ruRU")
    otherTest.profileState().account.showStatChanges = false
    otherTest.cacheSettings()
    other.smartCompare.Open()
    click(fresh.StatsProCompareNext)
    assert(fresh.StatsProCompare.rows[1][4]:GetText() == "-8", "reload keeps named personal references")
    fresh.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    update(.7, 100)
    assert(fresh.StatsProCompare.rows[1][4]:GetText() == "+42" and not fresh.StatsProCompareToast,
        "manual comparison works without automatic toasts")
    update(1, 654321)
    assert(fresh.StatsProCompare.rows[1][4]:GetText() == "", "restricted value never compared")
    update(1.3, 654322)
    assert(fresh.StatsProCompare.rows[1][4]:GetText() == "", "second restricted value never compared")
    update(1.7, 77)
    assert(fresh.StatsProCompare.rows[1][4]:GetText() == "+19")

    -- Same equipment, two different measures. Never report a loss just
    -- because the active profile shows the worst slot instead of the mean.
    local gear, runtime, harness = start(forever)
    local settings = harness.profileState().settings
    for id in pairs(runtime.hudLayout.ids) do settings[id] = false end
    settings.showDurability = true
    local function inspect(worst)
        settings.useWorstDurability = worst
        harness.cacheSettings()
        runtime.durabilityRuntime.MarkDirty()
        assert(runtime:RunUpdateStatsSafe())
        gear.SlashCmdList.STATSPRO("compare")
        assert(gear.StatsProCompare:IsShown())
        return gear.StatsProCompare.rows[1]
    end
    assert(inspect(false)[3]:GetText() == "50.0%")
    gear.StatsProCompareName:SetText("Average")
    click(gear.StatsProCompareSave)
    click(gear.StatsProCompareClose)
    local row = inspect(true)
    assert(row[3]:GetText() == "10.0%")
    click(gear.StatsProCompareNext)
    assert(row[4]:GetText() == "", "average and worst durability cannot be compared")
    click(gear.StatsProCompareClose)
    inspect(false)
    click(gear.StatsProCompareNext)
    assert(row[2]:GetText() == "50.0%" and row[3]:GetText() == "50.0%" and row[4]:GetText() == "0.0%")
end

-- After a swap, the old durability pair and the old repair quote can
-- outlive their item independently. Only settled readings belong in a save.
for _, forever in ipairs({ false, true }) do
    for _, lag in ipairs({ "pair", "quote", "zero", "idAndQuote", "id", "undamaged" }) do
        local env, addon, test, tick = start(forever)
        local id, current, cost = 415, 25, 750
        if lag == "undamaged" then current = 100 end
        env.GetInventoryItemID = function(_, slot) if slot == 1 then return id end end
        env.GetInventoryItemDurability = function(slot) if slot == 1 then return current, 100 end end
        env.C_TooltipInfo.GetInventoryItem = function() return { repairCost = cost } end
        local settings = test.profileState().settings
        settings.showDurability, settings.showRepairCost, settings.useWorstDurability = true, true, false
        test.cacheSettings()
        addon.durabilityRuntime.MarkDirty()
        tick(0, 50)
        local function wear() return test.buildRenderBlocks()[6].targetRows[1] end
        assert(wear().value == current and wear().detail.cost == (current == 100 and 0 or 750))
        local lateID = lag == "idAndQuote" or lag == "id"
        if not lateID then id = 417 end
        if lag ~= "pair" and lag ~= "undamaged" then current = 85 end
        if lag == "zero" then cost = 0 end
        if lag == "id" or lag == "undamaged" then cost = 150 end
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
        if lateID then
            tick(.05, 50)
            assert(wear().value == 85 and wear().state == "clean")
            id = 417
            env.__fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
        end
        tick(.1, 50)
        addon.smartCompare.Open()
        env.StatsProCompareName:SetText("New helmet")
        click(env.StatsProCompareSave)
        local refs = test.profileState().characters["Player-1"].statReferences
        local saved = refs[forever and 1 or 64][1].data
        assert(saved["showStamina.number"] == 50)
        local stored = saved["showDurability.pct1.average"]
        if lag == "pair" or lag == "undamaged" then
            assert(stored == nil and wear().state == "stale", "the old helmet cannot seed a new snapshot")
        else
            assert(stored == 850 and wear().state == "clean", lag .. " cannot hide fresh durability")
        end
        local expectedQuote = lag == "id" and 150 or nil
        assert(wear().detail.cost == expectedQuote, lag .. " must only show a confirmed quote")
        local function repairText()
            for _, block in ipairs(test.buildRenderBlocks()) do
                if block.splitKey == "splitRepairCost" then return block.repairStr end
            end
        end
        assert(repairText() == (expectedQuote and test.formatRepairCost(expectedQuote, 14) or "—"),
            lag .. " must not show the old price or hide a pending repair")
        current, cost = 85, 150
        env.__flushTimers(1)
        tick(.7, 50)
        assert(wear().value == 85 and wear().state == "clean" and wear().detail.cost == 150)
        assert(repairText() == test.formatRepairCost(150, 14))
    end
end

-- A removed item can still report its old pair through the last retry.
-- The confirmed remaining gear must still be available to Save and hover.
for _, forever in ipairs({ false, true }) do
    for _, replacement in ipairs({ false, true }) do
        local env, addon, test, tick = start(forever)
        local slot, id, current = forever and 18 or 17, 317, 30
        env.Enum = { InventoryType = { IndexHoldableType = 23, IndexRelicType = 28 } }
        env.C_Item = { GetItemInventoryTypeByID = function(item)
            if item == 421 then return forever and 28 or 23 end
        end }
        env.GetInventoryItemID = function(_, index)
            if index == 1 then return 999 elseif index == slot then return id end
        end
        env.GetInventoryItemDurability = function(index)
            if index == 1 then return 80, 100 end
            if index == slot and current then return current, 100 end
        end
        env.C_TooltipInfo.GetInventoryItem = function(_, index)
            return { repairCost = index == 1 and 123 or 640 }
        end
        local settings = test.profileState().settings
        settings.showDurability, settings.showRepairCost, settings.useWorstDurability = true, true, false
        test.cacheSettings()
        addon.durabilityRuntime.MarkDirty()
        tick(0, 50)
        assert(test.durabilityState().durabilityValue == 55 and test.durabilityState().repairCost == 763)
        id = replacement and 421 or nil
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, replacement)
        tick(.1, 50)
        for i = 1, test.durabilityState().retryLimit do
            if not test.durabilityState().durabilityRetryScheduled then break end
            assert(env.__flushNextTimer())
            tick(.1 + i * .2, 50)
        end
        assert(not test.durabilityState().durabilityRetryScheduled)
        current = nil
        if replacement then env.__fireEvent("ITEM_DATA_LOAD_RESULT", id, true) end
        addon.smartCompare.Open()
        env.StatsProCompareName:SetText("Remaining gear")
        click(env.StatsProCompareSave)
        local refs = test.profileState().characters["Player-1"].statReferences
        local saved = refs[forever and 1 or 64][1].data
        local wear = test.buildRenderBlocks()[6].targetRows[1]
        assert(saved["showDurability.pct1.average"] == 800 and wear.state == "clean"
            and wear.value == 80 and wear.detail.cost == 123,
            replacement and "a non-durable replacement leaves the helmet usable" or "removing gear leaves the helmet usable")
    end
end

-- A missing stat must not reappear as a delta from the swap after it
-- recovers. The frame that closes the equipment window counts too.
for _, forever in ipairs({ false, true }) do
    local function interrupted(first, openEarly)
        local env, addon, test, tick, state = start(forever)
        local settings = test.profileState().settings
        for id in pairs(addon.hudLayout.ids) do settings[id] = false end
        settings.showStamina, settings.showDefensive = true, true
        settings.showDodge, settings.showParry, settings.hideZeroDefensive = true, true, true
        settings.displayMode = "flat"
        test.cacheSettings()
        state.dodge, state.parry = 25, 11
        tick(0, 50)
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
        if openEarly then
            tick(.2, 51)
            addon.smartCompare.Open()
        end
        state.dodge = 654321
        tick(first, 51)
        tick(.6, 51)
        local toast = env.StatsProCompareToast
        if not openEarly then assert(toast:IsShown() and toast.rows[1][4]:GetText() == "+1") end
        state.dodge = 18
        tick(.7, 51)
        if not openEarly then addon.smartCompare.Open() end
        local frame = env.StatsProCompare
        assert(frame.rows[1][4]:GetText() == "+1")
        assert(frame.rows[2][1]:GetText() == "Parry", "interrupted swap at " .. first)
        assert(not frame.start.data["showDodge." .. (forever and "pct2" or "pct1")])
    end
    for _, first in ipairs({ .54, .55, .56 }) do
        interrupted(first, true)
        interrupted(first, false)
    end
end

-- A rate and a percentage can share precision without sharing a suffix.
do
    local env, addon, test, tick, state = start(true)
    local settings = test.profileState().settings
    for id in pairs(addon.hudLayout.ids) do settings[id] = false end
    settings.showOffensive, settings.showTertiary = true, true
    settings.showRangedCrit, settings.showManaRegen, settings.showMovementSpeed = true, true, true
    test.cacheSettings()
    state.crit, state.mana = 11.124, 6.126
    tick(1, 50)
    addon.smartCompare.Open()
    env.StatsProCompareName:SetText("Precision")
    click(env.StatsProCompareSave)
    click(env.StatsProCompareClose)
    state.crit, state.mana = 11.126, 6.124
    tick(2, 50)
    addon.smartCompare.Open()
    click(env.StatsProCompareNext)
    local rows = env.StatsProCompare.rows
    local function expect(row, old, current, delta)
        assert(row[2]:GetText() == old and row[3]:GetText() == current and row[4]:GetText() == delta)
    end
    expect(rows[1], "11.12%", "11.13%", "+0.01%")
    expect(rows[2], "6.13", "6.12", "-0.01")
    assert(not rows[3] or rows[3][1]:GetText() == "", "movement speed must stay out of equipment comparisons")
end
-- Stored samples are in integer display quanta. Ignore a damaged field
-- without rewriting the snapshot or hiding another usable comparison.
for _, forever in ipairs({ false, true }) do
    local env, addon, test, tick, state = start(forever)
    local settings = test.profileState().settings
    settings.showDefensive, settings.showDodge = true, true
    state.dodge = 11
    test.cacheSettings()
    tick(0, 50)
    addon.smartCompare.Open()
    env.StatsProCompareName:SetText("Old")
    click(env.StatsProCompareSave)
    local spec = forever and 1 or 64
    local saved = test.profileState().characters["Player-1"].statReferences[spec][1].data
    saved["showStamina.number"] = 49.5
    local fresh, other, restored, update, second = start(forever, env.StatsProDB)
    second.dodge = 13
    update(1, 50)
    other.smartCompare.Open()
    click(fresh.StatsProCompareNext)
    local row = fresh.StatsProCompare.rows[1]
    assert(row[1]:GetText() == "Dodge", "bad stored units must not produce 50 vs 50 with +1")
    assert(row[4]:GetText() == (forever and "+2.00%" or "+2.0%"))
    assert(restored.profileState().characters["Player-1"].statReferences[spec][1].data["showStamina.number"] == 49.5)
end
print("StatsPro Smart Compare: PASS")
