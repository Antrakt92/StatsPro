-- Exercise the real shared HUD using the existing mocked WoW client.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local count = 0
local function check(ok, name)
    count = count + 1
    assert(ok, name)
end
local function tickHUD(env, elapsed)
    for _, frame in ipairs(env.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then
            frame.scripts.OnUpdate(frame, elapsed)
            return
        end
    end
    error("Forever HUD ticker not found")
end
local combat = false
local value = 0
local restricted = false
local attackPower, hitBonus = 10, 3
local hitModifier = 1
local secret = -123456
local restrictedRegen, nextRestrictedRegen = {}, {}
local manaRegen, castingRegen = 6, 1
local rejectMP5 = false
local env, addon, test = fixtures.loadStatsPro("enUS", {
    forever = true,
    unitGUID = function() return "Player-ForeverFixture" end,
    inCombatLockdown = function() return combat end,
    issecretvalue = function(number)
        return number == -123456 or number == -123457
            or number == restrictedRegen or number == nextRestrictedRegen
    end,
    abbreviateNumbers = function(number, options)
        local breakpoint = options.breakpointData[1]
        if number == restrictedRegen or number == nextRestrictedRegen then
            assert(not rejectMP5, "native MP5 formatting rejected")
            assert(breakpoint.abbreviation == "" and breakpoint.fractionDivisor == 100)
            assert(math.abs(breakpoint.significandDivisor - 0.002) < 1e-9)
            return number == restrictedRegen and "30.25" or "38.75"
        end
        return tostring(math.floor(number / breakpoint.significandDivisor)
            / breakpoint.fractionDivisor) .. breakpoint.abbreviation
    end,
    roundToNearestString = function(number)
        if number == -123456 then return "75" end
        if number == -123457 then return "90" end
        if number == restrictedRegen then return "6" end
        if number == nextRestrictedRegen then return "8" end
        return tostring(number)
    end,
    foreverAPIs = {
        UnitStat = function(_, index) return index, 20 + index, 0, 0 end,
        GetCritChance = function() return restricted and secret or value end,
        UnitAttackPower = function() return attackPower, restricted and secret or 2, -1 end,
        CR_HIT_MELEE = 6,
        GetCombatRatingBonus = function() return hitBonus end,
        GetHitModifier = function() return hitModifier end,
        GetMeleeHaste = function() return 2 end,
        GetSpellCritChance = function() return 5 end,
        GetSpellBonusHealing = function() return 15 end,
        UnitSpellHaste = function() return 0 end,
        GetManaRegen = function() return manaRegen, castingRegen end,
        GetExpertise = function() return 0, 0, 0 end,
        GetRangedHaste = function() return 4, restricted and secret or 10 end,
        UnitDefenseSkill = function() return 5, restricted and secret or 0 end,
    },
})
env.__fireEvent("PLAYER_ENTERING_WORLD")
check(addon.forever.enabled, "verified beta adapter enabled")
check(env.StatsProFrame:IsShown(), "level-one HUD visible without Retail specialization")
local initialSettings = test.profileState().settings
for _, name in ipairs({ "Strength", "Agility", "Stamina", "Intellect", "Spirit" }) do
    initialSettings["show" .. name] = true
end
test.cacheSettings()
local blocks = test.buildRenderBlocks()
check(#blocks[1].labels == 5, "all five attributes shown")
check(string.find(table.concat(blocks[1].labels, "\n"), "Spirit", 1, true), "Spirit in shared HUD")
check(test.transferPrefix() == "SPF1:", "Forever transfer envelope")
check(#addon.archonTargets.GetAvailableSnapshotOptions() == 0, "no Archon snapshot selector")
check(addon.archonTargets.GetSnapshot("MAGE", "frost") == nil, "no Archon lookup")
do
    local available = true
    local speedAvailable, inCombat = true, false
    local runSpeed = 7
    local crit, strength = 5, 48
    local secretCrit, nextSecretCrit = {}, {}
    local critFormatterAvailable = false
    local swimming, falling = false, false
    local movementReads = 0
    local moveEnv, moveAddon, moveTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-Forever-UnknownUnits" end,
        inCombatLockdown = function() return inCombat end,
        issecretvalue = function(value) return value == secretCrit or value == nextSecretCrit end,
        setFormattedText = function() error("native number formatter unavailable") end,
        roundToNearestString = function(value)
            if not critFormatterAvailable then error("rounding formatter unavailable") end
            return value == secretCrit and "7" or "8"
        end,
        foreverAPIs = {
            GetUnitSpeed = function()
                movementReads = movementReads + 1
                if speedAvailable then return 7, runSpeed, 14, 4.9 end
            end,
            IsSwimming = function() return swimming end,
            IsFalling = function() return falling end,
            UnitOnTaxi = function() if available then return false end end,
            GetCritChance = function() if available then return crit end end,
            UnitStat = function() if available then return strength, strength end end,
            GetManaRegen = function() if available then return 6, 1 end end,
        },
    })
    moveEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local moveSettings = moveTest.profileState().settings
    moveSettings.showStrength, moveSettings.showMeleeCrit = true, true
    moveSettings.showManaRegenMP5, moveSettings.showCastingManaRegenMP5 = true, false
    moveTest.cacheSettings()
    local function valueFor(group, label, showUnknown)
        local labels, ratings, values = {}, {}, {}
        moveAddon.forever.BuildLines(group, labels, ratings, values, not showUnknown)
        for index, text in ipairs(labels) do
            if text:find(label, 1, true) then return ratings[index] .. values[index] end
        end
        return ""
    end
    check(valueFor("utility", "Movement Speed"):find("100%", 1, true), "movement starts at a clean percentage")
    check(valueFor("offensive", "Melee Crit"):find("5.00%", 1, true), "crit starts at a clean percentage")
    check(valueFor("character", "Strength"):find("48", 1, true), "strength starts at a clean value")
    check(valueFor("utility", "Mana Regen / 5 sec"):find("30.00", 1, true), "MP5 starts at a clean rate")
    crit = secretCrit
    check(valueFor("offensive", "Melee Crit"):find("5.00%", 1, true), "an unrenderable protected crit keeps the prior value")
    critFormatterAvailable = true
    check(valueFor("offensive", "Melee Crit"):find("7%", 1, true), "renderable protected crit takes priority")
    crit = nextSecretCrit
    check(valueFor("offensive", "Melee Crit"):find("8%", 1, true), "a second protected crit still updates immediately")
    runSpeed = -1
    check(valueFor("utility", "Movement Speed"):find("100%", 1, true),
        "a negative raw speed cannot overwrite a usable speed percentage")
    runSpeed = 1e308
    check(valueFor("utility", "Movement Speed"):find("100%", 1, true),
        "a speed percentage that overflows cannot overwrite the last usable value")
    runSpeed = 7
    speedAvailable = false
    check(valueFor("utility", "Movement Speed"):find("100%", 1, true), "an unreadable speed keeps the confirmed ground rate")
    swimming = true
    check(valueFor("utility", "Movement Speed", true):find("?%", 1, true), "an unreadable swim rate cannot reuse ground speed")
    swimming = false
    check(valueFor("utility", "Movement Speed", true):find("?%", 1, true), "returning to ground cannot revive its old snapshot")
    speedAvailable = true
    check(valueFor("utility", "Movement Speed"):find("100%", 1, true), "movement recovers a clean speed")
    available = false
    check(valueFor("utility", "Movement Speed", true):find("?%", 1, true), "unknown movement mode cannot keep a ground rate")
    check(valueFor("offensive", "Melee Crit"):find("5.00%", 1, true), "unreadable crit keeps the previous number")
    check(valueFor("character", "Strength"):find("48", 1, true), "unreadable strength keeps the previous number")
    check(valueFor("utility", "Mana Regen / 5 sec"):find("30.00", 1, true), "unreadable MP5 keeps the previous resting rate")
    available, speedAvailable = true, false
    check(valueFor("utility", "Movement Speed", true):find("?%", 1, true),
        "returning from an unknown mode does not revive its previous ground speed")
    available, speedAvailable = false, true

    inCombat = true
    moveEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    local unknownMP5 = valueFor("utility", "Mana Regen / 5 sec", true)
    check(unknownMP5:find("?", 1, true) and not unknownMP5:find("%", 1, true),
        "unreadable casting MP5 does not reuse resting MP5")
    available, crit, strength = true, 0, 50
    check(valueFor("utility", "Mana Regen / 5 sec"):find("5.00", 1, true), "clean casting MP5 takes priority")
    check(valueFor("offensive", "Melee Crit"):find("5.00%", 1, true), "first zero preserves crit")
    tickHUD(moveEnv, 5)
    check(valueFor("offensive", "Melee Crit"):find("5.00%", 1, true), "manual render cannot establish the first zero")
    tickHUD(moveEnv, 5)
    check(valueFor("offensive", "Melee Crit") == "", "confirmed clean zero follows Hide Zero")
    crit = secretCrit
    check(valueFor("offensive", "Melee Crit") == "", "protected crit preserves the last clean zero for Hide Zero")
    check(valueFor("offensive", "Melee Crit", true):find("7%", 1, true), "disabling Hide Zero exposes the protected live crit")
    critFormatterAvailable = false
    check(valueFor("offensive", "Melee Crit", true):find("0.00%", 1, true),
        "unrenderable protected crit still reuses a confirmed zero")
    check(valueFor("character", "Strength"):find("50", 1, true), "new strength replaces its prior sample")
    available = false
    check(valueFor("utility", "Mana Regen / 5 sec"):find("5.00", 1, true), "unreadable casting MP5 reuses the casting sample")
    check(valueFor("offensive", "Melee Crit") == "", "unreadable crit preserves a confirmed zero")
    inCombat = false
    moveEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    check(valueFor("utility", "Mana Regen / 5 sec"):find("30.00", 1, true), "leaving combat returns to the resting sample")
    moveEnv.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1)
    check(valueFor("character", "Strength", true):find("50", 1, true), "a gear change keeps the last readable stat")

    available = true
    for _, visibilityKey in ipairs({ "showMovementSpeed", "showTertiary", "isVisible" }) do
        swimming, falling = true, false
        check(valueFor("utility", "Movement Speed"):find("70%", 1, true), "swim speed before hiding " .. visibilityKey)
        swimming, falling = false, true
        check(valueFor("utility", "Movement Speed"):find("70%", 1, true), "visible jump keeps swim speed")
        moveSettings[visibilityKey] = false
        moveTest.cacheSettings()
        local before = movementReads
        swimming, falling = false, false
        check(moveAddon:RunUpdateStatsSafe() and movementReads == before, "hidden movement is not sampled: " .. visibilityKey)
        if visibilityKey == "isVisible" then
            swimming = true
            local status, speed = moveAddon.selfTest.ProbeRow("MovementSpeed")
            check(status == 0 and speed == 4.9, "the diagnostic can still sample movement while the HUD is hidden")
        end
        swimming, falling = false, true
        moveSettings[visibilityKey] = true
        moveTest.cacheSettings()
        check(valueFor("utility", "Movement Speed"):find("100%", 1, true), "a dry jump after hiding uses run speed: " .. visibilityKey)
    end
end
local settings = test.profileState().settings
local export = test.profileTransfer.serialize("Forever", settings, { stats = true, layout = true, appearance = true })
check(type(export) == "string" and export:sub(1, 5) == "SPF1:", "profile export includes flavor")
local parsedExport = test.profileTransfer.parse(export)
check(parsedExport ~= nil, "own flavor profile roundtrip")
for key, color in pairs(addon.forever.colorDefaults or {}) do
    check(settings.colors[key] ~= nil, "Forever color seeded " .. key)
    check(parsedExport.values["colors." .. key .. ".r"] == settings.colors[key].r,
        "Forever color included in appearance transfer " .. key)
end
check(test.profileTransfer.parse(export:gsub("^SPF1:", "SPP1:")) == nil, "Retail profile rejected")
local retailEnv, retailAddon, retailTest = fixtures.loadStatsPro("enUS")
check(retailTest.profileTransfer.parse(export) == nil, "Forever profile rejected by Retail")
check(retailEnv ~= nil, "Retail remains loadable")
do
    -- Produced by the original Forever 1.18.6 exporter, before Offhand Hit.
    local file = assert(io.open("scripts/fixtures/profile-transfer-forever-v1-stats.spf", "rb"))
    local legacyText = file:read("*a")
    file:close()
    local transfer = addon.profileTransfer
    local legacy = transfer.Parse(legacyText)
    check(legacy ~= nil, "published legacy Forever stats export parses")
    check(legacy.values.showMeleeHit == true and legacy.values.showSpellCrit == false,
        "legacy transfer retains explicit stat choices")
    check(legacy.values.showOffhandHit == nil, "legacy transfer has no Offhand Hit choice")
    local destination = { showOffhandHit = true, showMeleeHit = false, showSpellCrit = true,
        showHealthRegen = true, showHealthRegenHP5 = true }
    local imported = transfer.BuildImportedSettings(destination, legacy, { stats = true })
    check(imported and imported.showOffhandHit == true and imported.showMeleeHit == true
        and imported.showSpellCrit == false and imported.showHealthRegen == true and imported.showHealthRegenHP5 == true,
        "legacy import preserves the destination's later stat choices")
    check(destination.showMeleeHit == false, "legacy import builds detached settings")
    destination.showOffhandHit = nil
    imported = transfer.BuildImportedSettings(destination, legacy, { stats = true })
    check(imported and imported.showOffhandHit == nil, "legacy import preserves absent Offhand Hit")

    local current = transfer.Parse(export)
    destination.showOffhandHit = not current.values.showOffhandHit
    imported = transfer.BuildImportedSettings(destination, current, { stats = true })
    check(imported and imported.showOffhandHit == current.values.showOffhandHit,
        "current import still applies its explicit Offhand Hit choice")
    check(imported.showHealthRegen == false, "current import applies its explicit disabled HP regeneration")
    check(imported.showHealthRegenHP5 == false, "current import applies its explicit disabled HP5")
    local previousPayload = assert(transfer.Base64Decode(export:match("^SPF1:%x+:([A-Za-z0-9+/=]+)")))
    previousPayload = previousPayload:gsub("\nshowHealthRegenHP5=[^\n]+", "", 1)
    local beforeHP5 = assert(transfer.Parse(test.profileTransfer.encodePayload(previousPayload)))
    imported = transfer.BuildImportedSettings(destination, beforeHP5, { stats = true })
    check(imported.showHealthRegen == false and imported.showHealthRegenHP5 == true,
        "previous export applies HP/s and preserves the destination's HP5")
    previousPayload = previousPayload:gsub("\nshowHealthRegen=[^\n]+", "", 1)
    local previous = transfer.Parse(test.profileTransfer.encodePayload(previousPayload))
    check(previous and previous.values.showOffhandHit ~= nil and previous.values.showHealthRegen == nil,
        "Forever profiles from immediately before HP regeneration parse")
    imported = transfer.BuildImportedSettings(destination, previous, { stats = true })
    check(imported.showHealthRegen == true, "previous export preserves the destination's HP regeneration")
    local missingOffhand = previousPayload:gsub("\nshowOffhandHit=[^\n]+", "", 1)
    check(transfer.Parse(test.profileTransfer.encodePayload(missingOffhand .. "\nshowHealthRegen=1")) == nil,
        "new HP regeneration cannot replace missing Offhand Hit")
    local payload = assert(transfer.Base64Decode(legacyText:match("^SPF1:%x+:([A-Za-z0-9+/=]+)")))
    local malformed, removed = payload:gsub("\nshowMeleeHit=[^\n]+", "", 1)
    check(removed == 1, "legacy fixture includes Melee Hit")
    check(transfer.Parse(test.profileTransfer.encodePayload(malformed)) == nil,
        "legacy stats with another missing field are rejected")
    check(transfer.Parse(test.profileTransfer.encodePayload(malformed .. "\nshowOffhandHit=1")) == nil,
        "current field count cannot disguise a missing required stat")
end
do
    local firstEnv, firstAddon, firstTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-Forever-Audit-One" end,
        unitFullName = function() return "One", "Realm" end,
        classID = 1,
        getServerTime = function() return 100 end,
    })
    firstEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local first = firstTest.profileState()
    local one = first.characters["Player-Forever-Audit-One"]
    check(one and one.displayName == "One-Realm" and one.classID == 1 and one.lastSeen == 100,
        "Forever stores clean character metadata on first login")
    check(first.profiles[first.profileID].name:match("^One%-Realm"),
        "new Forever profiles include the player name")
    check(firstAddon.profileRuntime.activeSpecID == 1 and firstAddon.profileRuntime.activeRole == nil,
        "Forever keeps a character-only profile context")

    local playerName
    local secondEnv, secondAddon, secondTest = fixtures.loadStatsPro("enUS", {
        forever = true, statsProDB = first.root,
        unitGUID = function() return "Player-Forever-Audit-Two" end,
        unitFullName = function() return playerName end,
        unitClassToken = "MAGE", classID = 8,
        getServerTime = function() return 200 end,
    })
    secondEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local second = secondTest.profileState()
    local two = second.characters["Player-Forever-Audit-Two"]
    check(two and two.displayName == nil and two.classID == 8 and two.lastSeen == 200,
        "missing Forever player name leaves the other metadata available")
    playerName = "Two"
    secondEnv.__fireEvent("UNIT_NAME_UPDATE", "player")
    secondAddon.profileRuntime.ResolvePending()
    local updated = secondTest.profileState()
    check(updated.profileID == second.profileID and updated.settings == second.settings,
        "late Forever metadata preserves the assigned profile and settings")
    check(updated.characters["Player-Forever-Audit-Two"].displayName == "Two"
        and updated.characters["Player-Forever-Audit-One"].displayName == "One-Realm",
        "Forever profiles distinguish characters after the name event")
end
do
    local classReady = false
    local coldEnv, coldAddon, coldTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-Cold-Class" end,
        foreverAPIs = {
            UnitClass = function()
                if classReady then return "Mage", "MAGE", 8 end
            end,
        },
    })
    check(not coldAddon.hudPresets.definitions.compact.values.showSpellCrit, "cold fixture starts without class data")
    classReady = true
    coldEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = coldTest.profileState().settings
    check(settings.showIntellect == true and settings.showSpellCrit == true
        and settings.showManaRegenMP5 == true, "class data available at login determines first settings")
    check(coldAddon.hudPresets.definitions.compact.values.showSpellCrit == true,
        "class data available at login also refreshes Quick Setup")
end

do
    local function loginLateClass(options)
        local classReady = false
        local inCombat = false
        local guid = options.guidReady and "Player-Forever-LateClass" or nil
        local lateEnv, lateAddon, lateTest = fixtures.loadStatsPro("enUS", {
            forever = true,
            statsProDB = options.root,
            unitGUID = function() return guid end,
            inCombatLockdown = function() return inCombat end,
            foreverAPIs = { UnitClass = function()
                if classReady then return "Mage", "MAGE", 8 end
            end },
        })
        lateEnv.__fireEvent("PLAYER_ENTERING_WORLD")
        local before = lateTest.profileState()
        if options.keepUnknown then return before.root end
        if options.edit then before.settings.showSpellCrit = false end
        if options.roundTrip then
            check(lateAddon.profileOps.Assign(guid, 1, "p1"), "select a different existing profile before class resolution")
            check(lateAddon.profileOps.Assign(guid, 1, "p2"), "explicitly select the generic starter again")
        end
        if options.openSettings then lateAddon:OpenConfigMenu() end
        if options.openDialog then
            lateAddon:OpenConfigMenu()
            lateEnv.StatsProConfigFrame:Hide()
            check(lateAddon.profileUI.ShowSelfTestExport("SPS1:1\nrelease=fixture\n", "fixture report"),
                "standalone copy dialog opens before late class resolution")
        end
        if options.failApply then
            local apply = lateAddon.profileRuntime.applyActiveSettings
            rawset(lateAddon.profileRuntime, "applyActiveSettings", function()
                rawset(lateAddon.profileRuntime, "applyActiveSettings", apply)
                error("injected late class apply failure")
            end)
        end
        classReady, guid = true, "Player-Forever-LateClass"
        if options.openDialog then
            -- Evaluate the resolver with an open copy dialog independently of
            -- the shared pending-context UI refresh used by the name event.
            lateAddon.profileRuntime.ResolveCurrent(false)
        else
            lateEnv.__fireEvent("UNIT_NAME_UPDATE", "player")
            lateAddon.profileRuntime.ResolvePending()
        end
        if options.openSettings then
            check(lateEnv.StatsProConfigFrame:IsShown() and lateTest.profileState().settings == before.settings,
                "late class leaves open Settings and the starter untouched until Settings closes")
            if options.combatClose then
                inCombat = true
                lateEnv.__fireEvent("PLAYER_REGEN_DISABLED")
            end
            lateEnv.StatsProConfigFrame:Hide()
            if options.reopen then lateAddon:OpenConfigMenu() end
            lateEnv.__flushTimers(0)
            if options.reopen then
                check(lateEnv.StatsProConfigFrame:IsShown() and lateTest.profileState().settings == before.settings,
                    "queued late repair does not close Settings reopened in the meantime")
                lateEnv.StatsProConfigFrame:Hide()
                lateEnv.__flushTimers(0)
            end
            if options.combatClose then
                check(lateTest.profileState().settings == before.settings,
                    "closing Settings during combat does not apply the starter early")
                inCombat = false
                lateEnv.__fireEvent("PLAYER_REGEN_ENABLED")
            end
        end
        if options.openDialog then
            check(lateAddon.profileUI.operationDialog:IsShown() and lateTest.profileState().settings == before.settings,
                "late class leaves a standalone copy dialog untouched")
            lateAddon.profileUI.CloseOperationDialog()
            lateEnv.__flushTimers(0)
        end
        if options.failApply then
            local failed = lateTest.profileState()
            check(failed.settings == before.settings and failed.profileID == before.profileID,
                "failed late class apply restores the exact previous profile")
            lateEnv.__flushTimers(1)
        end
        local after = lateTest.profileState()
        check(after.characters[guid].classID == 8, "late class also refreshes metadata")
        check(lateAddon.hudPresets.definitions.compact.values.showSpellCrit == true,
            "Quick Setup learns class after first entering world")
        check(after.profileID == "p2" and after.root.account.nextProfileID == 3,
            "late class keeps one character profile allocation")
        if options.edit or options.root or options.roundTrip then
            check(after.settings == before.settings and after.settings.showSpellCrit ~= true,
                "late class preserves an edited or established profile")
        else
            check(after.settings.showIntellect == true and after.settings.showSpellCrit == true
                and after.settings.showManaRegenMP5 == true,
                "late class repairs a verified unmodified fresh starter")
        end
        local reset = assert(lateAddon.profileOps.BuildDefaultSettings())
        check(reset.showIntellect == true and reset.showSpellCrit == true and reset.showManaRegenMP5 == true,
            "explicit reset uses the now-known class even when an existing profile remains unchanged")
        return after.root
    end
    loginLateClass({ guidReady = false })
    loginLateClass({ guidReady = true })
    loginLateClass({ guidReady = true, failApply = true })
    loginLateClass({ guidReady = true, edit = true })
    loginLateClass({ guidReady = true, openSettings = true })
    loginLateClass({ guidReady = true, openSettings = true, edit = true })
    loginLateClass({ guidReady = true, openSettings = true, reopen = true })
    loginLateClass({ guidReady = true, openSettings = true, combatClose = true })
    loginLateClass({ guidReady = true, openDialog = true })
    loginLateClass({ guidReady = true, roundTrip = true })
    local genericRoot = loginLateClass({ guidReady = true, keepUnknown = true })
    loginLateClass({ guidReady = true, root = genericRoot })
end

do
    local function login(class, classID, guid, root, overrides)
        local characterEnv, characterAddon, characterTest = fixtures.loadStatsPro("enUS", {
            forever = true, statsProDB = root, foreverAPIs = overrides,
            unitClassToken = class, classID = classID,
            unitGUID = function() return guid end,
        })
        characterEnv.__fireEvent("PLAYER_ENTERING_WORLD")
        return characterTest.profileState(), characterTest, characterEnv, characterAddon
    end

    -- A new character can have a GUID before UnitClass is ready, even on an
    -- established account. Only the untouched new assignment gets starter rows.
    local function lateMage(mode)
        local seed, seedTest = login("WARRIOR", 1, "Player-Starter-Warrior")
        if mode == "reset" then
            check(seedTest.profileOps.fullWipe(), "reset the starter on an existing account")
            seed = seedTest.profileState()
        elseif mode == "account" then
            check(seedTest.profileOps.enableAccountWide(seed.profileID), "share the Warrior setup")
        elseif mode == "custom" then
            seed.root.profiles.p1.settings.showSpirit = true
        elseif mode == "cleanup" then
            -- Two unused profiles leave room for both the new profile and character.
            local sections = { stats = true, layout = true, appearance = true }
            local code = assert(seedTest.profileTransfer.serialize("Backup", seed.settings, sections))
            local backup = assert(seedTest.profileTransfer.parse(code))
            for _ = 1, 2 do
                assert(seedTest.profileOps.importTransferToContext(backup, sections, "Player-Starter-Warrior", 1))
            end
            seed = seedTest.profileState()
        end
        local root, original = seed.root, seed.settings
        local guid, ready = "Player-Late-Mage", false
        local game, product, api = fixtures.loadStatsPro("enUS", {
            forever = true, statsProDB = root, unitGUID = function() return guid end,
            foreverAPIs = { UnitClass = function()
                if ready then return "Mage", "MAGE", 8 end
            end },
        })
        if mode == "cleanup" then
            local budget = product.dbRuntime.NewGraphBudget()
            assert(product.dbRuntime.ValidateRegistry(root, budget))
            product.dbRuntime.maxGraphNodes = budget.nodes
        end
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        if mode == "cleanup" then
            check(product.profileRuntime.capacityFallback and not root.characters[guid],
                "login at capacity does not allocate the Mage until cleanup")
            check(api.profileOps.deleteUnusedProfiles() and product.profileRuntime.ResolvePending()
                and not product.profileRuntime.capacityFallback, "cleanup creates the assignment after login")
        end
        local id, nextID = root.characters[guid].specProfiles[1], root.account.nextProfileID
        local before = api.profileState().settings
        if mode == "edited" then before.showOffhandHit = true end
        ready = true
        game.__fireEvent("UNIT_NAME_UPDATE", "player")
        game.__flushTimers(0)
        check(product.hudPresets.definitions.compact.values.showSpellCrit
            and root.characters[guid].classID == 8 and root.characters[guid].specProfiles[1] == id
            and root.account.nextProfileID == nextID, "late class keeps the new assignment: " .. mode)
        if mode == "account" then
            check(api.profileState().settings == before and before.showAttackPower and not before.showSpellCrit,
                "late class leaves the active account-wide rows intact")
            check(api.profileOps.disableAccountWide(), "return to the new character's own rows")
        end
        local rows = api.profileState().settings
        if mode == "edited" or mode == "custom" then
            check(rows == before and rows.showAttackPower and not rows.showSpellCrit
                and (mode == "edited" and rows.showOffhandHit or mode == "custom" and rows.showSpirit),
                "late class preserves explicit row choices: " .. mode)
        else
            check(rows.showIntellect and rows.showSpellCrit and rows.showManaRegenMP5
                and rows.showMeleeCrit == false and rows.showAttackPower == false,
                "late class gives a new Mage their own starter rows: " .. mode)
            game.__fireEvent("PLAYER_LOGOUT")
            local reloaded = login("MAGE", 8, guid, root)
            check(reloaded.profileID == id and reloaded.settings.showSpellCrit and not reloaded.settings.showAttackPower,
                "the new Mage's starter rows survive reload: " .. mode)
        end
        check(root.profiles[root.characters["Player-Starter-Warrior"].specProfiles[1]].settings == original
            and original.showAttackPower and not original.showSpellCrit, "preserve the existing Warrior: " .. mode)
    end
    for _, mode in ipairs({ "new", "account", "reset", "custom", "edited", "cleanup" }) do lateMage(mode) end

    local warrior, warriorTest = login("WARRIOR", 1, "Player-Starter-Warrior")
    local oldSettings = warrior.settings
    local customRoot = assert(warriorTest.cloneSerializable(warrior.root))
    customRoot.profiles.p1.settings.showSpirit = true
    local mage = login("MAGE", 8, "Player-Starter-Mage", warrior.root)
    check(mage.settings.showIntellect == true and mage.settings.showSpirit == true
        and mage.settings.showSpellCrit == true and mage.settings.showSpellPowerFrost == true
        and mage.settings.showManaRegenMP5 == true,
        "new Forever character starts with their own class stats on an existing account")
    check(mage.settings.showMeleeCrit == false and mage.settings.showAttackPower == false,
        "new Forever character does not inherit the first class's rows")
    local returningWarrior = login("WARRIOR", 1, "Player-Starter-Warrior", mage.root)
    check(returningWarrior.settings == oldSettings and oldSettings.showAttackPower == true,
        "new Forever character leaves established character settings intact")
    local customMage = login("MAGE", 8, "Player-Starter-Mage", customRoot)
    check(customMage.settings.showSpirit == true and customMage.settings.showAttackPower == true
        and customMage.settings.showSpellCrit == false,
        "explicitly edited Forever defaults retain their stat selection")

    local mageStarter = login("MAGE", 8, "Player-Starter-Mage")
    mageStarter.root.profiles.p1.settings.showManaRegenMP5 = false
    local hunter = login("HUNTER", 3, "Player-Starter-Hunter", mageStarter.root)
    check(hunter.settings.showManaRegenMP5 == false and hunter.settings.showSpellCrit == true,
        "explicit MP5 opt-out does not resemble an old factory default")

    local function resetSelectedMage(linked, mismatch)
        local target, current = "Player-Reset-Mage", "Player-Reset-Warrior"
        local saved = login("MAGE", 8, target)
        local root, id = saved.root, saved.profileID
        saved.settings.fontSize = 32
        local active, api, game, product = login("WARRIOR", 1, current, root, {
            C_CreatureInfo = { GetClassInfo = function(classID)
                if classID == 8 then return { classID = mismatch and 9 or 8, classFile = "MAGE" } end
            end },
        })
        if linked then assert(api.profileOps.assign(current, 1, id)) end
        local function click(button)
            assert(button:IsVisible() and button:IsEnabled())
            button:GetScript("OnClick")(button, "LeftButton")
        end
        product:OpenConfigMenu()
        click(game.StatsProManageProfilesButton)
        for _, row in ipairs(product.profileUI.managerRows) do
            if row.profileContext and row.profileContext.guid == target then click(row) end
        end
        click(game.StatsProProfileAdvancedButton)
        click(game.StatsProProfileResetButton)
        check(product.profileUI.pendingAction.expected.guid == target, "reset names the selected offline Mage")
        if linked then
            check(product.profileUI.operationDialogMessage:GetText():find("2 characters", 1, true),
                "reset warns about the other linked character")
        end
        click(game.StatsProProfileOperationConfirmButton)
        local rows = root.profiles[id].settings
        check(root.characters[target].specProfiles[1] == id
            and root.characters[current].specProfiles[1] == (linked and id or active.profileID)
            and api.profileState().settings == (linked and rows or active.settings),
            "reset leaves character assignments intact")
        if mismatch then
            check(rows == saved.settings and rows.fontSize == 32, "mismatched class IDs cannot reset an offline character")
        else
            check(rows.fontSize ~= 32 and rows.showIntellect and rows.showSpellCrit
                and rows.showManaRegenMP5 and not rows.showAttackPower,
                "reset uses the selected Mage's starter rows, linked=" .. tostring(linked))
        end
    end
    resetSelectedMage(false)
    resetSelectedMage(true)
    resetSelectedMage(false, true)

    -- UnitClass can become readable before or after confirmation. A refused
    -- reset must never run on its own when class data arrives.
    local function resetLate(command, retry)
        local ready = false
        local game, _, api = fixtures.loadStatsPro("enUS", {
            forever = true, unitGUID = function() return "Player-Reset-Late" end,
            foreverAPIs = { UnitClass = function()
                if ready then return "Mage", "MAGE", 8 end
            end },
        })
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        local before = api.profileState().settings
        before.fontSize = 32
        game.SlashCmdList.STATSPRO(command)
        if retry then
            game.__acceptStaticPopup()
            check(api.profileState().settings == before and before.fontSize == 32
                and table.concat(game.__prints, "\n"):find("Waiting for a safe profile context.", 1, true),
                command .. " reports a pending class and preserves existing settings")
        end
        ready = true
        if retry then
            game.__fireEvent("UNIT_NAME_UPDATE", "player")
            game.__flushTimers(1)
            check(api.profileState().settings == before and before.fontSize == 32,
                command .. " requires a new confirmation after the class resolves")
            game.SlashCmdList.STATSPRO(command)
        end
        game.__acceptStaticPopup()
        local state = api.profileState()
        local rows = state.settings
        check(rows ~= before and rows.fontSize ~= 32 and rows.showIntellect and rows.showSpellCrit
            and rows.showManaRegenMP5 and state.characters["Player-Reset-Late"].classID == 8,
            command .. " uses the class available at confirmation")
        check(api.hudPresets.currentID() == "compact", command .. " updates the Compact preset too")
        if command == "wipe" then
            ready = false
            game.SlashCmdList.STATSPRO(command)
            game.__acceptStaticPopup()
            check(api.profileState().characters["Player-Reset-Late"].classID == 8,
                "wipe keeps the known class through a transient missing response")
        end
    end
    for _, command in ipairs({ "reset", "wipe" }) do
        resetLate(command, false)
        resetLate(command, true)
    end

    local originalWarrior, resetTest = login("WARRIOR", 1, "Player-Reset-Warrior")
    for _, stage in ipairs({ "validate", "commit", "apply" }) do
        resetTest.profileOps.setFailureStage(stage)
        local ok = resetTest.profileOps.fullWipe()
        local restored = resetTest.profileState()
        check(not ok and restored.root == originalWarrior.root and restored.settings == originalWarrior.settings,
            "failed Forever full wipe preserves the saved assignment at " .. stage)
    end
    resetTest.profileOps.setFailureStage(nil)
    check(resetTest.profileOps.fullWipe(), "Forever full wipe succeeds")
    local resetWarrior = resetTest.profileState()
    check(resetWarrior.profileID ~= resetWarrior.account.defaultProfileID and resetWarrior.settings.showAttackPower == true,
        "Forever full wipe gives the current character a detached class profile")
    resetWarrior.settings.showOffhandHit = true
    local resetMage = login("MAGE", 8, "Player-Reset-Mage", resetWarrior.root)
    check(resetMage.settings.showSpellCrit == true and resetMage.settings.showManaRegenMP5 == true
        and resetMage.settings.showAttackPower == false and resetMage.settings.showOffhandHit == false,
        "a new character after full wipe receives its own class setup")

    local damagedRoot = { dbVersion = originalWarrior.root.dbVersion }
    local damagedEnv, damagedAddon, damagedTest = fixtures.loadStatsPro("enUS", {
        forever = true, statsProDB = damagedRoot,
        unitGUID = function() return "Player-Recover-Warrior" end,
    })
    damagedEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    check(damagedAddon.profileOps.RecoverCorruptRoot({
        rootRef = damagedRoot, generation = damagedTest.profileState().generation,
    }), "Forever corrupt-root reset succeeds")
    check(damagedAddon.profileRuntime.ResolvePending(), "corrupt-root reset resolves the current character")
    local recoveredMage = login("MAGE", 8, "Player-Recover-Mage", damagedTest.profileState().root)
    check(recoveredMage.settings.showSpellCrit == true and recoveredMage.settings.showAttackPower == false,
        "corrupt-root recovery also leaves a class-neutral account starter")
end
for _, forever in ipairs({ false, true }) do
    local flavor = forever and "Forever" or "Retail"
    local commandEnv = fixtures.loadStatsPro("enUS", { forever = forever })
    commandEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    check(commandEnv.SLASH_STATSPRO1 == "/ss", flavor .. " registers /ss")
    check(commandEnv.SLASH_STATSPRO2 == "/statspro", flavor .. " registers /statspro")
    for _, alias in ipairs({ "/ss", "/statspro" }) do
        local handler
        for key, registeredAlias in pairs(commandEnv) do
            if registeredAlias == alias and type(key) == "string" then
                local command = key:match("^SLASH_(.-)%d+$")
                if command then handler = commandEnv.SlashCmdList[command] end
            end
        end
        check(type(handler) == "function", flavor .. " resolves " .. alias)
        handler("hide")
        check(not commandEnv.StatsProFrame:IsShown(), flavor .. " " .. alias .. " hide")
        handler("show")
        check(commandEnv.StatsProFrame:IsShown(), flavor .. " " .. alias .. " show")
        handler("toggle")
        check(not commandEnv.StatsProFrame:IsShown(), flavor .. " " .. alias .. " toggle off")
        handler("toggle")
        check(commandEnv.StatsProFrame:IsShown(), flavor .. " " .. alias .. " toggle on")
        handler("")
        check(commandEnv.StatsProConfigFrame:IsShown(), flavor .. " " .. alias .. " opens Settings")
        commandEnv.StatsProConfigFrame:Hide()
    end
end
for _, id in ipairs(test.hudPresets.order()) do
    check(test.hudPresets.startPreview(id), "preset preview " .. id)
    check(test.hudPresets.applyPreview(), "preset apply " .. id)
    check(test.hudPresets.currentID() == id, "preset current " .. id)
end
settings = test.profileState().settings
settings.showOffensive, settings.showMeleeCrit = true, true
settings.hideZeroOffensive = true
settings.showAttackPower, settings.showMeleeHit, settings.showRangedHaste = true, true, true
settings.showDefensive, settings.showDefense = true, true
test.cacheSettings()
blocks = test.buildRenderBlocks()
local function contains(block, text)
    return string.find(table.concat(block.labels, "\n"), text, 1, true) ~= nil
end
local critLabel = addon.forever.Translate("Melee Crit", "enUS") or "Melee Crit"
check(not contains(blocks[2], critLabel), "clean zero hidden")
restricted = true
blocks = test.buildRenderBlocks()
check(not contains(blocks[2], critLabel), "restricted after clean zero remains hidden")
restricted, value = false, 7
test.buildRenderBlocks()
restricted, combat = true, true
blocks = test.buildRenderBlocks()
check(contains(blocks[2], critLabel), "restricted after nonzero remains visible")
check(contains(blocks[2], "Attack Power"), "unknown composite remains visible after clean nonzero")
local function hasStat(block, label, expected)
    local function plain(text) return (text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")) end
    for index, rowLabel in ipairs(block.labels) do
        if plain(rowLabel):find(label, 1, true) == 1 then
            return plain(block.ratings[index] .. block.values[index]) == expected
        end
    end
    return false
end
do
    local restricted, protected, power = false, {}, 777
    local levelEnv, _, levelTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        statsProDB = { showOffensive = true, showAttackPower = true,
            hideZeroOffensive = true, showMeleeHaste = true },
        issecretvalue = function(n) return rawequal(n, protected) end,
        setFormattedText = function(_, format) return string.format(format, 33) end,
        foreverAPIs = {
            GetOverrideAPBySpellPower = function() return 0 end,
            UnitAttackPower = function() return restricted and protected or 100, 0, 0 end,
            PlayerEffectiveAttackPower = function() return 200, 140, 100, restricted and power or 100, 90 end,
            GetMeleeHaste = function() return restricted and protected or 0 end,
        },
    })
    levelEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local offense = levelTest.buildRenderBlocks()[2]
    check(hasStat(offense, "Attack Power", "100") and not contains(offense, "Melee Haste"), "level seed")
    restricted = true
    levelEnv.__fireEvent("PLAYER_LEVEL_CHANGED", 40, 40, false)
    offense = levelTest.buildRenderBlocks()[2]
    check(hasStat(offense, "Attack Power", "777") and not contains(offense, "Melee Haste"),
        "same-level notification retains validated attack power and zero visibility")
    power = 999
    levelEnv.__fireEvent("PLAYER_LEVEL_CHANGED", 40, 35, false)
    offense = levelTest.buildRenderBlocks()[2]
    check(hasStat(offense, "Attack Power", "777"), "a scaled level requires fresh attack power validation")
    check(hasStat(offense, "Melee Haste", "33.00%"), "old zero cannot hide a new live value after scaling")
end
do
    local inCombat, resting, fighting = false, 18.25, 2.50
    local reads = 0
    local restricted, nextRestricted = {}, {}
    local canFormatHP5 = true
    local healthEnv, healthAddon, healthTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ForeverHealthRegen" end,
        inCombatLockdown = function() return inCombat end,
        issecretvalue = function(value) return rawequal(value, restricted) or rawequal(value, nextRestricted) end,
        roundToNearestString = function(value) return value == restricted and "4.00" or "4.50" end,
        abbreviateNumbers = function(value)
            if value == 2.05 then return "10.25" end
            if canFormatHP5 then return value == restricted and "20.00" or "22.50" end
        end,
        foreverAPIs = { GetHealthRegen = function()
            reads = reads + 1
            return resting, fighting
        end },
    })
    healthEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = healthTest.profileState().settings
    check(settings.showHealthRegen == false and settings.showHealthRegenHP5 == false,
        "HP regeneration rows are opt-in")
    settings.displayMode, settings.showTertiary, settings.hideZeroTertiary = "flat", true, false
    healthTest.cacheSettings()
    healthAddon:OpenConfigMenu()
    local frame = healthEnv.StatsProConfigFrame
    check(frame.activeTabIndex == 2, "Forever opens My HUD first")
    frame.SwitchToTab(1)
    for _, control in ipairs({ healthEnv.StatsProForeverHealthRegen, healthEnv.StatsProForeverHealthRegenHP5 }) do
        check(control:IsVisible() and control:IsEnabled(), "health controls are available on All stats")
        control:SetChecked(true)
        control.scripts.OnClick(control)
    end
    local draft, apply = healthAddon.settingsUI.context.layoutDraft, healthEnv.StatsProLayoutEditorapply
    check(draft:Get("showHealthRegen") and draft:Get("showHealthRegenHP5")
        and not settings.showHealthRegen and not settings.showHealthRegenHP5,
        "both health rates preview together without writing settings")
    check(apply:IsVisible() and apply:IsEnabled(), "health rates can be applied directly from All stats")
    apply.scripts.OnClick(apply)
    check(settings.showHealthRegen and settings.showHealthRegenHP5, "the Utility checkboxes enable both rates")
    local function displays(perSecond, perFive)
        local before = reads
        for _, block in ipairs(healthTest.buildRenderBlocks()) do
            if block.splitKey == "splitTertiary" then
                check(reads == before + 1, "both health rows share one API reading per HUD pass")
                return hasStat(block, "Health Regen / sec", perSecond)
                    and hasStat(block, "Health Regen / 5 sec", perFive)
            end
        end
    end
    check(displays("18.25", "91.25"), "both HUD rows use the normal rate when out of combat")
    healthEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    check(displays("2.50", "12.50"), "combat-start event selects the combat rate before the combat API settles")
    inCombat, resting, fighting = true, 21.50, 3.25
    check(displays("3.25", "16.25"), "live combat regen changes update both rows")
    fighting = nil
    check(displays("3.25", "16.25"), "an unavailable combat rate retains only earlier combat readings")
    fighting = restricted
    check(displays("4.00", "20.00"), "protected HP5 is scaled by the native formatter")
    fighting = nextRestricted
    check(displays("4.50", "22.50"), "a second protected rate replaces the first live reading")
    canFormatHP5 = false
    check(displays("4.50", "16.25"), "when native scaling fails, HP5 keeps the last clean combat value")
    fighting = 0
    check(displays("3.25", "16.25"), "a single zero preserves the last healthy sample")
    tickHUD(healthEnv, 5)
    tickHUD(healthEnv, 5)
    check(displays("0.00", "0.00"), "a confirmed combat zero replaces both last-known rates")
    settings.hideZeroTertiary = true
    healthTest.cacheSettings()
    check(not displays("0.00", "0.00"), "Hide Zero suppresses zero HP regeneration")
    resting = 20.75
    healthEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    check(displays("20.75", "103.75"), "combat-end restores both normal rates before the combat API settles")
    local code = healthAddon.profileTransfer.Serialize("HP regen", settings, { stats = true })
    local parsed = assert(healthAddon.profileTransfer.Parse(code))
    local imported = healthAddon.profileTransfer.BuildImportedSettings({}, parsed, { stats = true })
    check(imported.showHealthRegen == true and imported.showHealthRegenHP5 == true,
        "both health regeneration choices survive stats export and import")
    check(retailEnv.StatsProForeverHealthRegen == nil and not retailAddon.profileTransfer.fieldByID.showHealthRegenHP5
        and not retailAddon.profileTransfer.fieldByID.showHealthRegen,
        "Retail has no HP regeneration setting or transfer field")
end
do
    local combat = false
    local regenEnv, _, regenTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ForeverRegenTimer" end,
        inCombatLockdown = function() return combat end,
        foreverAPIs = {
            GetManaRegen = function() return 6, 1 end,
            GetHealthRegen = function() return 7, 3 end,
        },
    })
    regenEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = regenTest.profileState().settings
    settings.showTertiary = true
    settings.showHealthRegen, settings.showHealthRegenHP5 = true, true
    settings.showManaRegenMP5, settings.showCastingManaRegenMP5 = true, false
    regenTest.cacheSettings()
    local nativeAfter, rejectedCallbacks = regenEnv.C_Timer.After, {}
    regenEnv.C_Timer.After = function(delay, callback)
        if delay == 1 then
            rejectedCallbacks[#rejectedCallbacks + 1] = callback
            error("regen hint timer rejected")
        end
        nativeAfter(delay, callback)
    end
    local function expectRates(hp, hp5, mp5, phase)
        local utility = regenTest.buildRenderBlocks()[3]
        check(hasStat(utility, "Health Regen / sec", hp)
            and hasStat(utility, "Health Regen / 5 sec", hp5)
            and hasStat(utility, "Mana Regen / 5 sec", mp5),
            phase)
    end
    regenEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    expectRates("3.00", "15.00", "5.00", "a rejected timer still bridges delayed combat entry")
    tickHUD(regenEnv, 1.1)
    expectRates("7.00", "35.00", "30.00", "the ticker expires an unconfirmed combat entry")
    combat = true
    regenEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    expectRates("7.00", "35.00", "30.00", "a rejected timer still bridges delayed combat exit")
    tickHUD(regenEnv, 1.1)
    expectRates("3.00", "15.00", "5.00", "the ticker expires an unconfirmed combat exit")
    regenEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    combat = false
    regenEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    rejectedCallbacks[3]()
    expectRates("3.00", "15.00", "5.00", "an older expiry cannot clear the latest combat event")
    tickHUD(regenEnv, 1.1)
    rejectedCallbacks[4]()
    expectRates("7.00", "35.00", "30.00", "a late native callback cannot replay a ticker expiry")
end
do
    local protectedCombat, combat = {}, false
    local health, mana, crit, form = 3, 1, 5, nil
    local regenEnv, _, regenTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitClassToken = "DRUID", classID = 11,
        unitGUID = function() return "Player-ForeverRegenMode" end,
        statsProDB = { showTertiary = false },
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, protectedCombat) end,
        foreverAPIs = {
            GetManaRegen = function() return 6, mana end,
            GetHealthRegen = function() return 7, health end,
            GetCritChance = function() return crit end,
            GetShapeshiftFormID = function() return form end,
        },
    })
    regenEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = regenTest.profileState().settings
    settings.showTertiary, settings.hideZeroTertiary = true, true
    settings.showHealthRegen, settings.showHealthRegenHP5 = true, true
    settings.showManaRegenMP5, settings.showCastingManaRegenMP5 = true, false
    settings.showOffensive, settings.showMeleeCrit = true, true
    regenTest.cacheSettings()
    local function expectRates(hp, hp5, mp5, phase)
        local utility = regenTest.buildRenderBlocks()[3]
        check(hasStat(utility, "Health Regen / sec", hp)
            and hasStat(utility, "Health Regen / 5 sec", hp5)
            and hasStat(utility, "Mana Regen / 5 sec", mp5),
            phase)
    end
    local function expectHiddenRates(phase)
        local labels = regenTest.buildRenderBlocks()[3].labels
        check(not table.concat(labels):find("Regen", 1, true), phase)
    end
    combat = nil
    expectHiddenRates("a cold unreadable combat mode cannot select a regen rate")
    combat = false
    expectRates("7.00", "35.00", "30.00", "clean mode selects resting regen")
    combat, health, mana = true, nil, nil
    regenEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    expectHiddenRates("confirmed combat without a readable rate cannot borrow resting data")
    health, mana = 3, 1
    expectRates("3.00", "15.00", "5.00", "clean combat mode selects active regen")
    combat, health, mana, crit, form = protectedCombat, 4, 2, 8, 1
    regenEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectRates("4.00", "20.00", "10.00", "unreadable combat state keeps sampling the last known combat mode")
    check(hasStat(regenTest.buildRenderBlocks()[2], "Melee Crit", "8.00%"),
        "unreadable combat state does not freeze unrelated live stats")
    health, mana = 0, 0
    tickHUD(regenEnv, 0.5)
    tickHUD(regenEnv, 0.5)
    expectHiddenRates("real zero regen still hides after the normal confirmation window")
    combat = nil
    regenEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    regenEnv.__flushTimers(1)
    expectRates("7.00", "35.00", "30.00", "the exit event keeps selecting resting regen after its hint expires")
    combat, health, mana = true, 5, 3
    expectRates("5.00", "25.00", "15.00", "a fresh readable mode overrides the previous event")
end
do
    local readable, dead, inCombat, rejectHaste = false, false, false, false
    local haste, power = 25, 84
    local crit, noHit = 7, false
    local critReads = 0
    local form, protectedHaste, protectedForm = nil, {}, {}
    local function readDefense()
        if readable then return 20, 3 end
    end
    local kitEnv, kitAddon, kitTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ForeverRangedRecovery" end,
        inCombatLockdown = function() return inCombat end,
        issecretvalue = function(value)
            return rawequal(value, protectedHaste) or rawequal(value, protectedForm)
        end,
        roundToNearestString = function(value)
            assert(rawequal(value, protectedHaste) and not rejectHaste)
            return "32"
        end,
        foreverAPIs = {
            GetRangedHaste = function() if readable then return haste, 0 end end,
            GetCritChance = function()
                critReads = critReads + 1
                if readable then return crit end
            end,
            UnitRangedAttackPower = function() if readable then return power, 0, 0 end end,
            UnitAttackPower = function() if readable then return power + 1, 1, 0 end end,
            UnitDefenseSkill = readDefense,
            GetShapeshiftFormID = function() return form end,
            CR_HIT_MELEE = 6,
            CR_HIT_RANGED = 7,
            CR_HIT_SPELL = 8,
            GetCombatRatingBonus = function(rating) if readable then return noHit and 0 or rating end end,
            GetHitModifier = function() return noHit and 0 or 1 end,
            GetOffhandHitModifier = function() return 2 end,
            GetRangedHitModifier = function() return 3 end,
            GetSpellHitModifier = function() return 4 end,
            UnitIsDeadOrGhost = function() return dead end,
        },
    })
    kitEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local profile = kitTest.profileState().settings
    profile.showOffensive, profile.showRangedHaste, profile.showRangedAttackPower = true, true, true
    profile.showMeleeHit, profile.showOffhandHit, profile.showRangedHit, profile.showSpellHit = true, true, true, true
    profile.showAttackPower, profile.showDefensive, profile.showDefense = true, true, true
    profile.hideZeroOffensive = false
    profile.hideZeroDefensive = false
    kitTest.cacheSettings()
    local function expectRanged(expectedHaste, expectedPower, phase)
        local offense = kitTest.buildRenderBlocks()[2]
        check(hasStat(offense, "Ranged Haste", expectedHaste), phase .. " ranged haste")
        check(hasStat(offense, "Ranged Attack Power", expectedPower), phase .. " ranged power")
    end
    local function expectOtherCompound(phase, decorate)
        local hud = kitTest.buildRenderBlocks()
        for label, value in pairs({
            ["Melee Hit"] = "7.00%",
            ["Offhand Hit"] = "8.00%",
            ["Ranged Hit"] = "10.00%",
            ["Spell Hit"] = "12.00%",
            ["Attack Power"] = tostring(power + 2),
        }) do
            check(hasStat(hud[2], label, decorate(value)), phase .. " " .. label)
        end
        check(hasStat(hud[4], "Defense", decorate("23")), phase .. " Defense")
    end
    local function dash() return "—" end
    local function live(text) return text end
    expectRanged("—", "—", "cold unavailable")
    expectOtherCompound("cold unavailable", dash)
    readable = true
    expectRanged("25.00%", "84", "fresh stats")
    expectOtherCompound("fresh stats", live)
    readable, dead, inCombat = false, true, true
    kitEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    kitEnv.__fireEvent("PLAYER_DEAD")
    expectRanged("25.00%", "84", "dead with unavailable stats")
    expectOtherCompound("dead with unavailable stats", live)
    dead, inCombat = false, false
    kitEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    kitEnv.__fireEvent("PLAYER_ALIVE")
    expectRanged("25.00%", "84", "alive out of combat with unavailable stats")
    expectOtherCompound("alive out of combat with unavailable stats", live)
    readable, haste, power = true, 29, 101
    expectRanged("29.00%", "101", "next live values replace fallback")
    readable = false
    kitEnv.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 18)
    check(kitAddon:RunUpdateStatsSafe(), "gear change refreshes the HUD safely")
    expectRanged("29.00%", "101", "changed equipment keeps last readable display")
    expectOtherCompound("changed equipment keeps last readable display", live)
    for _, event in ipairs({ "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" }) do
        readable = true
        expectRanged("29.00%", "101", event .. " seed")
        expectOtherCompound(event .. " seed", live)
        kitEnv.__fireEvent("BAG_UPDATE_DELAYED")
        kitEnv.__fireEvent("COMBAT_RATING_UPDATE")
        readable = false
        expectRanged("29.00%", "101", "unrelated update keeps the last clean value")
        expectOtherCompound("unrelated update keeps the last clean value", live)
        kitEnv.__fireEvent(event)
        kitEnv.__fireEvent(event)
        expectRanged("29.00%", "101", event .. " keeps readable values even if emitted twice")
        expectOtherCompound(event .. " keeps readable values", live)
    end
    profile.hideZeroOffensive = true
    kitTest.cacheSettings()
    readable, haste = true, 0
    expectRanged("29.00%", "101", "first zero leaves the previous value visible")
    expectRanged("29.00%", "101", "same-refresh zero cannot confirm a genuine zero")
    tickHUD(kitEnv, 5)
    expectRanged("29.00%", "101", "first scheduled zero still retains the last value")
    tickHUD(kitEnv, 5)
    check(not contains(kitTest.buildRenderBlocks()[2], "Ranged Haste"), "confirmed clean zero is hidden")
    haste = protectedHaste
    check(not contains(kitTest.buildRenderBlocks()[2], "Ranged Haste"), "compound same-context clean zero stays hidden")
    kitEnv.__fireEvent("ACTIVE_TALENT_GROUP_CHANGED")
    check(hasStat(kitTest.buildRenderBlocks()[2], "Ranged Haste", "32%"),
        "first live protected value in the new context is not suppressed by the old zero")
    rejectHaste = true
    check(not contains(kitTest.buildRenderBlocks()[2], "Ranged Haste"),
        "new context cannot infer nonzero when the native formatter fails")
    profile.hideZeroOffensive = false
    kitTest.cacheSettings()
    check(hasStat(kitTest.buildRenderBlocks()[2], "Ranged Haste", "—"),
        "formatting failure with no last clean value produces the cold marker")

    readable, haste = true, 29
    expectRanged("29.00%", "101", "normal form seed")
    readable = false
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectRanged("29.00%", "101", "duplicate normal-form event preserves last values")
    form = 1
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectRanged("29.00%", "101", "new stance keeps old values while unreadable")
    readable, haste, power = true, 33, 105
    expectRanged("33.00%", "105", "new stance recovers")
    readable = false
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectRanged("33.00%", "105", "duplicate stance event preserves new values")
    form = protectedForm
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectRanged("33.00%", "105", "unreadable new stance keeps old values")
    readable, form = true, 1
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectRanged("33.00%", "105", "known stance can seed after unreadable identity")
    readable, form = false, nil
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectRanged("33.00%", "105", "leaving a stance keeps its values until recovery")

    profile.showMeleeCrit, profile.hideZeroOffensive = true, true
    kitTest.cacheSettings()
    local function expectCritHit(expectedCrit, expectedHit, phase)
        local offense = kitTest.buildRenderBlocks()[2]
        check(hasStat(offense, "Melee Crit", expectedCrit), phase .. " melee crit")
        check(hasStat(offense, "Melee Hit", expectedHit), phase .. " melee hit")
    end
    readable = true
    expectCritHit("7.00%", "7.00%", "before combat")
    inCombat, form, crit, noHit = true, 1, 0, true
    kitEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectCritHit("7.00%", "7.00%", "temporary zero in new form")
    readable, form = false, 5
    kitEnv.__fireEvent("UPDATE_SHAPESHIFT_FORM")
    expectCritHit("7.00%", "7.00%", "unavailable in another form")
    inCombat = false
    kitEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    local beforeRecoveryTick = critReads
    tickHUD(kitEnv, 0)
    check(critReads > beforeRecoveryTick, "combat end schedules an immediate stat refresh")
    expectCritHit("7.00%", "7.00%", "unavailable immediately after combat")
    readable, crit, noHit = true, 9, false
    expectCritHit("9.00%", "7.00%", "sources recover after combat")

    profile.showOffensive, profile.showTertiary = false, false
    profile.showDurability, profile.showRepairCost = false, false
    for _, row in ipairs(kitAddon.forever.rows.character) do profile[row.showKey] = false end
    for _, row in ipairs(kitAddon.forever.rows.defensive) do profile[row.showKey] = row.key == "Defense" end
    readable = true
    kitTest.cacheSettings()
    check(kitAddon:RunUpdateStatsSafe(), "defensive-only source session seeds Defense")
    readable = false
    local reloadEnv, reloadAddon, reloadTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        statsProDB = kitTest.profileState().root,
        unitGUID = function() return "Player-ForeverRangedRecovery" end,
        foreverAPIs = { UnitDefenseSkill = readDefense },
    })
    reloadEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    check(hasStat(reloadTest.buildRenderBlocks()[4], "Defense", "—"),
        "defensive-only reload renders a cold dash without carrying over a session cache")
    readable = true
    check(reloadAddon:RunUpdateStatsSafe(), "defensive-only reload recovers")
    local cleanPanel = reloadTest.panelVisualState()
    readable = false
    check(reloadAddon:RunUpdateStatsSafe(), "defensive-only fallback updates the HUD")
    local fallbackPanel = reloadTest.panelVisualState()
    check(hasStat(reloadTest.buildRenderBlocks()[4], "Defense", "23"),
        "defensive-only fallback keeps the same number")
    check(fallbackPanel.mainFrameHeight == cleanPanel.mainFrameHeight
        and fallbackPanel.mainFrameWidth == cleanPanel.mainFrameWidth
        and fallbackPanel.mainRenderedRatingW == 0
        and fallbackPanel.mainRenderedValueW == cleanPanel.mainRenderedValueW,
        "switching to the previous value preserves both HUD dimensions")
end
check(hasStat(blocks[2], "Attack Power", "11"), "restricted AP shows the last pre-combat value")
check(hasStat(blocks[2], "Ranged Haste", "14.00%"), "restricted ranged haste uses the current fight snapshot")
check(hasStat(blocks[4], "Defense", "5"), "restricted defense uses the current fight snapshot")
check(hasStat(blocks[2], critLabel, "75%"), "restricted crit still shows its live value")
check(hasStat(blocks[2], "Melee Hit", "4.00%"), "clean hit remains live in combat")
hitBonus, hitModifier = -123456, -123456
check(hasStat(test.buildRenderBlocks()[2], "Melee Hit", "4.00%"), "restricted hit shows the last pre-combat value")
hitModifier = 0
check(hasStat(test.buildRenderBlocks()[2], "Melee Hit", "75%"), "exact restricted hit takes priority over fallback")
local round = env.C_StringUtil.RoundToNearestString
env.C_StringUtil.RoundToNearestString = nil
check(hasStat(test.buildRenderBlocks()[2], "Melee Hit", "4.00%"), "failed secret formatting uses the current snapshot")
env.C_StringUtil.RoundToNearestString = round
hitBonus, hitModifier = 5, 2
check(hasStat(test.buildRenderBlocks()[2], "Melee Hit", "7.00%"), "clean hit changes during combat")
hitBonus, hitModifier = -123456, -123456
check(hasStat(test.buildRenderBlocks()[2], "Melee Hit", "7.00%"), "a clean combat read replaces the previous sample")
local firstRestricted = table.concat(blocks[2].values, "\n") .. table.concat(blocks[2].ratings, "\n")
check(string.find(firstRestricted, "75", 1, true), "first restricted scalar displayed live")
secret = -123457
blocks = test.buildRenderBlocks()
local secondRestricted = table.concat(blocks[2].values, "\n") .. table.concat(blocks[2].ratings, "\n")
check(string.find(secondRestricted, "90", 1, true), "second consecutive restricted scalar displayed live")
check(not string.find(secondRestricted, "75", 1, true), "previous restricted scalar not cached")
combat, restricted = false, false
attackPower, hitBonus, hitModifier = 15, 0, 0
test.buildRenderBlocks()
tickHUD(env, 5)
tickHUD(env, 5)
blocks = test.buildRenderBlocks()
check(hasStat(blocks[2], "Attack Power", "16"), "fresh AP immediately replaces fallback")
check(not contains(blocks[2], "Melee Hit"), "Hide Zero hides a confirmed zero")
combat, restricted = true, true
hitBonus, hitModifier = -123456, -123456
blocks = test.buildRenderBlocks()
check(hasStat(blocks[2], "Attack Power", "16"), "fallback refreshes before the next fight")
check(not contains(blocks[2], "Melee Hit"), "Hide Zero also hides a cached zero")
settings.hideZeroOffensive = false
test.cacheSettings()
check(hasStat(test.buildRenderBlocks()[2], "Melee Hit", "0.00%"), "cached zero is displayed when Hide Zero is off")
combat = false
check(hasStat(test.buildRenderBlocks()[2], "Attack Power", "16"), "fallback remains available outside combat")
combat = true
settings.showOffhandHit = true
test.cacheSettings()
check(hasStat(test.buildRenderBlocks()[2], "Offhand Hit", "—"), "first restricted read does not invent a fallback")
combat = false
test.buildRenderBlocks()
combat = true
check(hasStat(test.buildRenderBlocks()[2], "Attack Power", "16"), "unreadable sample leaves the last clean value intact")
combat, restricted = false, false
test.buildRenderBlocks()
combat, restricted = true, true
env.__fireEvent("PLAYER_REGEN_DISABLED")
combat = false
env.__fireEvent("PLAYER_REGEN_ENABLED")
combat = true
check(hasStat(test.buildRenderBlocks()[2], "Attack Power", "16"), "combat end keeps the last clean sample")
combat, restricted = false, false
settings.showTertiary, settings.showManaRegenMP5, settings.showCastingManaRegenMP5 = true, true, true
test.cacheSettings()
local function stripColor(text)
    return (text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function hasManaRow(label, value)
    for _, block in ipairs(test.buildRenderBlocks()) do
        for index, rowLabel in ipairs(block.labels) do
            local text = block.ratings[index] .. block.values[index]
            local expectedLabel = label == "" and "" or label .. ":"
            if stripColor(rowLabel) == expectedLabel and stripColor(text) == value then
                return true
            end
        end
    end
    return false
end
check(hasManaRow("Mana Regen / 5 sec", "30.00"), "clean MP5")
combat = true
env.__fireEvent("PLAYER_REGEN_DISABLED")
check(hasManaRow("Mana Regen / 5 sec", "30.00") and hasManaRow("Casting Mana Regen / 5 sec", "5.00"),
    "both MP5 rows preserve distinct fixed rates in combat")
local _, diagnosticMP5 = addon.selfTest.ProbeRow("ManaRegenMP5")
check(diagnosticMP5 == 30, "self-test uses the same paired rate as the HUD")
combat, manaRegen, castingRegen = true, restrictedRegen, nextRestrictedRegen
check(hasManaRow("Mana Regen / 5 sec", "30.25"), "restricted base MP5 remains distinct in combat")
check(hasManaRow("Casting Mana Regen / 5 sec", "38.75"), "restricted casting MP5")
manaRegen, castingRegen = nextRestrictedRegen, restrictedRegen
check(hasManaRow("Mana Regen / 5 sec", "38.75"), "next restricted base MP5 is displayed live")
check(hasManaRow("Casting Mana Regen / 5 sec", "30.25"), "next casting MP5 is displayed live")
settings.labelStyle = "hidden"
test.cacheSettings()
check(hasManaRow("", "38.75/5s") and hasManaRow("", "30.25/5s"),
    "hidden-label restricted MP5 identifies both values as per five seconds")
settings.labelStyle = "full"
test.cacheSettings()
rejectMP5 = true
check(hasManaRow("Mana Regen / sec", "8"), "rejected paired base MP5 uses the per-second label")
check(hasManaRow("Casting Mana Regen / sec", "6"), "rejected casting MP5 uses the per-second label")
do
    local original = settings.hudLayout
    local layout = addon.hudLayout.Default()
    for _, code in ipairs({ "number", "icon" }) do
        layout.visuals = { showManaRegenMP5 = code, showCastingManaRegenMP5 = code }
        settings.hudLayout = addon.hudLayout.Encode(layout)
        test.cacheSettings()
        check(hasManaRow("Mana Regen / sec", "8/s") and hasManaRow("Casting Mana Regen / sec", "6/s"),
            code .. " MP5 fallbacks keep the unit when the renderer removes the label")
        manaRegen, castingRegen = 6, 1
        check(hasManaRow("Mana Regen / 5 sec", "30.00/5s") and hasManaRow("Casting Mana Regen / 5 sec", "5.00/5s"),
            code .. " MP5 values keep the five-second unit")
        manaRegen, castingRegen = nextRestrictedRegen, restrictedRegen
    end
    layout.visuals = nil
    layout.names = { showManaRegenMP5 = "MP5", showCastingManaRegenMP5 = "Casting MP5" }
    settings.hudLayout = addon.hudLayout.Encode(layout)
    test.cacheSettings()
    check(addon:RunUpdateStatsSafe(), "renamed fallback rows render")
    local panel = test.panelVisualState()
    check(stripColor(panel.mainLabelText):find("Casting MP5:", 1, true)
        and stripColor(panel.mainValueText):find("8/s", 1, true)
        and stripColor(panel.mainValueText):find("6/s", 1, true),
        "renamed MP5 rows identify the fallback unit after routing")
    settings.hudLayout = original
end
settings.labelStyle = "hidden"
test.cacheSettings()
check(hasManaRow("", "8/s") and hasManaRow("", "6/s"),
    "hidden-label MP5 fallbacks identify both values as per-second")
rejectMP5 = false
check(hasManaRow("", "8/s") and hasManaRow("", "6/s"),
    "protected MP5 formatter does not retry repeatedly in the same combat")
combat, manaRegen, castingRegen = false, 6, 1
env.__fireEvent("PLAYER_REGEN_ENABLED")
settings.showManaRegen, settings.showCastingManaRegen = true, true
test.cacheSettings()
check(hasManaRow("", "30.00/5s") and hasManaRow("", "5.00/5s")
    and hasManaRow("", "6.00/s") and hasManaRow("", "1.00/s"),
    "all clean hidden-label mana rows identify their unit")
settings.showManaRegen, settings.showCastingManaRegen = false, false
settings.showCastingManaRegenMP5 = false
settings.labelStyle = "full"
test.cacheSettings()
env.__fireEvent("PLAYER_REGEN_DISABLED")
check(hasManaRow("Mana Regen / 5 sec", "5.00"), "single MP5 follows combat entry while lockdown API lags")
combat = true
check(hasManaRow("Mana Regen / 5 sec", "5.00"), "single MP5 uses casting when lockdown catches up")
castingRegen = nextRestrictedRegen
check(hasManaRow("Mana Regen / 5 sec", "38.75"), "single MP5 uses first restricted casting rate")
castingRegen = restrictedRegen
check(hasManaRow("Mana Regen / 5 sec", "30.25"), "single MP5 uses next restricted casting rate")
manaRegen, castingRegen = 6, 1
env.__fireEvent("PLAYER_REGEN_ENABLED")
check(hasManaRow("Mana Regen / 5 sec", "30.00"), "single MP5 follows combat exit while lockdown API lags")
combat = false
check(hasManaRow("Mana Regen / 5 sec", "30.00"), "MP5 restored when restrictions end")
combat = true
check(hasManaRow("Mana Regen / 5 sec", "5.00"), "a settled hint cannot mask a missed entry event")
combat = false
env.__fireEvent("PLAYER_REGEN_DISABLED")
check(hasManaRow("Mana Regen / 5 sec", "5.00"), "a new unsettled transition overrides lockdown briefly")
env.__flushTimers(1)
check(hasManaRow("Mana Regen / 5 sec", "30.00"), "an unsettled transition cannot mask the API indefinitely")
env.__fireEvent("PLAYER_REGEN_ENABLED")
settings.hideZeroTertiary = true
test.cacheSettings()
combat, castingRegen = true, 0
check(not hasManaRow("Mana Regen / 5 sec", "0.00"), "Hide Zero hides clean zero casting rate")
combat, manaRegen = false, restrictedRegen
rejectMP5 = false
check(hasManaRow("Mana Regen / 5 sec", "30.25"), "casting zero does not hide protected resting rate")
manaRegen, castingRegen = 6, 1
settings.hideZeroTertiary = false
test.cacheSettings()
do
    local calls, classifications, normal, casting = 0, 0, 6, 1
    local mode
    local sampleEnv, sampleAddon, sampleTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ManaSample" end,
        statsProDB = {
            showTertiary = true, hideZeroTertiary = false, showManaRegen = true,
            showCastingManaRegen = true, showManaRegenMP5 = true, showCastingManaRegenMP5 = true,
        },
        issecretvalue = function(value)
            if value == restrictedRegen or value == nextRestrictedRegen then
                classifications = classifications + 1
                return true
            end
            return false
        end,
        roundToNearestString = function(value)
            return value == restrictedRegen and "7" or "8"
        end,
        abbreviateNumbers = function(value)
            if value == restrictedRegen then return "35.00" end
            if value == nextRestrictedRegen then return "40.00" end
            return "10.25"
        end,
        foreverAPIs = {
            GetManaRegen = function()
                calls = calls + 1
                if mode == "mixed" then
                    return calls == 1 and restrictedRegen or nextRestrictedRegen, calls == 1 and 2 or 4
                end
                if mode == "failure" then
                    if calls == 2 then error("mana API read failed") end
                    return restrictedRegen, calls == 1 and 2 or 4
                end
                return normal, casting
            end,
        },
    })
    sampleEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local function renderMana()
        calls, classifications = 0, 0
        local result = {}
        for _, block in ipairs(sampleTest.buildRenderBlocks()) do
            for index, label in ipairs(block.labels) do
                result[stripColor(label)] = stripColor(block.ratings[index] .. block.values[index])
            end
        end
        return result
    end
    local rows = renderMana()
    check(calls == 1 and rows["Mana Regen / sec:"] == "6.00"
        and rows["Mana Regen / 5 sec:"] == "30.00"
        and rows["Casting Mana Regen / sec:"] == "1.00"
        and rows["Casting Mana Regen / 5 sec:"] == "5.00",
        "four clean mana rows share one API read")
    normal, casting = 9, 0
    rows = renderMana()
    check(calls == 1 and rows["Mana Regen / 5 sec:"] == "45.00"
        and rows["Casting Mana Regen / 5 sec:"] == "0.00",
        "next HUD pass samples changed rates and can reuse clean zero")
    mode = "mixed"
    rows = renderMana()
    check(calls == 2 and rows["Mana Regen / sec:"] == "7"
        and rows["Mana Regen / 5 sec:"] == "40.00"
        and rows["Casting Mana Regen / sec:"] == "2.00"
        and rows["Casting Mana Regen / 5 sec:"] == "10.00",
        "re-reading a restricted rate does not replace its already rendered clean sibling")
    mode = "failure"
    rows = renderMana()
    check(calls == 2 and rows["Mana Regen / 5 sec:"] == "45.00"
        and rows["Casting Mana Regen / sec:"] == "2.00"
        and rows["Casting Mana Regen / 5 sec:"] == "10.00",
        "a failed read keeps the prior MP5 and the sibling's clean value in the current pass")
    mode, normal, casting = nil, math.huge, 0
    rows = renderMana()
    check(calls == 2 and rows["Mana Regen / sec:"] == "9.00"
        and rows["Mana Regen / 5 sec:"] == "45.00" and rows["Casting Mana Regen / 5 sec:"] == "0.00",
        "nonfinite rates do not replace the stored clean samples")
    local single = sampleTest.profileState().settings
    single.showManaRegen, single.showCastingManaRegen, single.showCastingManaRegenMP5 = false, false, false
    sampleTest.cacheSettings()
    normal, casting = 6, restrictedRegen
    rows = renderMana()
    check(calls == 1 and classifications == 1 and rows["Mana Regen / 5 sec:"] == "30.00",
        "single adaptive row checks the tooltip's sibling exactly once in the same API read")
    check(sampleTest.buildRenderBlocks()[3].targetRows[1].detail == nil,
        "a protected sibling never enters the tooltip pair")
    normal = 8
    local _, diagnostic = sampleAddon.selfTest.ProbeRow("ManaRegenMP5")
    check(calls == 3 and diagnostic == 40,
        "standalone self-test reads live independently of the HUD sample")
end
do
    local coldRegen, coldCrit = restrictedRegen, restrictedRegen
    local coldEnv, _, coldTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ColdCombat" end,
        statsProDB = {
            showTertiary = true, hideZeroTertiary = true, showManaRegenMP5 = true,
            showOffensive = true, hideZeroOffensive = true, showMeleeCrit = true, showOffhandHit = true,
        },
        issecretvalue = function(number) return rawequal(number, restrictedRegen) end,
        abbreviateNumbers = function() return nil end,
        roundToNearestString = function() return "6" end,
        foreverAPIs = {
            GetCritChance = function() return coldCrit end,
            GetManaRegen = function() return coldRegen end,
        },
    })
    coldEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local function visibleLabels()
        local labels = {}
        for _, block in ipairs(coldTest.buildRenderBlocks()) do
            for _, label in ipairs(block.labels) do
                labels[stripColor(label)] = true
            end
        end
        return labels
    end
    local visible = visibleLabels()
    check(visible["Melee Crit:"] and visible["Mana Regen / sec:"],
        "Hide Zero keeps live protected values on first restricted render")
    check(not visible["Offhand Hit:"], "Hide Zero suppresses genuinely unavailable stats")
    coldRegen, coldCrit = 0, 0
    visibleLabels()
    coldRegen, coldCrit = restrictedRegen, restrictedRegen
    visible = visibleLabels()
    check(not visible["Melee Crit:"] and not visible["Mana Regen / sec:"],
        "protected rows reuse an observed clean zero")
end
settings.hideZeroOffensive = false
settings.showRating, settings.showPercentage = false, false
test.cacheSettings()
blocks = test.buildRenderBlocks()
check(#blocks[2].ratings > 0 and table.concat(blocks[2].ratings, "") ~= "", "single values survive hidden Retail column toggles")
env.SlashCmdList.STATSPRO("")
check(env.StatsProConfigFrame:IsShown() and env.StatsProConfigFrame.activeTabIndex == 2,
    "shared Settings opens on My HUD")
env.StatsProConfigFrame.SwitchToTab(1)
check(env.StatsProForeverSpirit:IsVisible(), "All stats opens the Forever catalog")
local foundSpirit, foundArchon, foundUtility = false, false, false
for _, frame in ipairs(env.__frames) do
    if frame.name == "StatsProForeverSpirit" then foundSpirit = true end
    if frame.name == "StatsProArchonSnapshotDropdown" then foundArchon = true end
    if frame.name == "StatsProForeverutilityMaster" then foundUtility = true end
end
check(foundSpirit, "Forever Spirit checkbox exists")
check(foundUtility, "utility section controls exist")
check(not foundArchon, "Archon Settings control absent")
local _, compoundDetail = env.StatsProForeverMeleeHit.statsProTooltipProvider(env.StatsProForeverMeleeHit)
check(compoundDetail == "Reduces the chance for these attacks or spells to miss.",
    "Melee Hit in Settings explains hit chance")
for _, key in ipairs({ "Strength", "RangedCrit", "SpellPenetration" }) do
    local control = env["StatsProForever" .. key]
    local labelHover
    for _, frame in ipairs(env.__frames) do
        if frame.allPointsTarget == control.statsProText and frame.hooks.OnEnter then
            labelHover = frame
            break
        end
    end
    check(labelHover and labelHover.mouseMotionEnabled, key .. " label accepts hover")
    for _, handler in ipairs(labelHover.hooks.OnEnter) do handler(labelHover) end
    check(env.GameTooltip:GetOwner() == labelHover
        and env.GameTooltip.lines[2].left == addon.forever.settingsStatDescriptionKeys[key],
        key .. " label displays its stat description")
    for _, handler in ipairs(labelHover.hooks.OnLeave) do handler(labelHover) end
    check(not env.GameTooltip:IsShown(), key .. " tooltip closes when the pointer leaves its label")
end
for _, group in ipairs({ "offensive", "defensive", "utility" }) do
    local master = env["StatsProForever" .. group .. "Master"]
    local row = addon.forever.rows[group][1]
    local child = env["StatsProForever" .. row.key]
    local hideZero = env["StatsProForever" .. group .. "HideZero"]
    local selection = test.profileState().settings[row.showKey]
    local masterKey = ({ offensive = "showOffensive", defensive = "showDefensive", utility = "showTertiary" })[group]
    local draft, apply = addon.settingsUI.context.layoutDraft, env.StatsProLayoutEditorapply
    local function commitMaster(enabled)
        local before = test.profileState().settings[masterKey]
        master:SetChecked(enabled)
        master.scripts.OnClick(master)
        check(draft:Get(masterKey) == enabled and test.profileState().settings[masterKey] == before,
            group .. " live master toggle only updates the draft")
        check(child:IsEnabled() == enabled and hideZero:IsEnabled() == enabled,
            group .. " dependents follow the draft before Apply")
        if enabled ~= before then
            check(apply:IsVisible() and apply:IsEnabled(), group .. " master toggle can be applied")
            apply.scripts.OnClick(apply)
        end
        check(not draft:IsDirty() and test.profileState().settings[masterKey] == enabled,
            group .. " saved master matches Apply")
    end
    for _, enabled in ipairs({ false, true }) do
        commitMaster(enabled)
        check(child:IsEnabled() == enabled, group .. " child follows live master toggle")
        check(hideZero:IsEnabled() == enabled, group .. " hide zero follows live master toggle")
        check(test.profileState().settings[row.showKey] == selection,
            group .. " master toggle preserves individual row choices")
    end
    local _, detail = child.statsProTooltipProvider(child)
    check(detail == addon.forever.settingsStatDescriptionKeys[row.key],
        group .. " tooltip describes the stat")
    test.profileState().settings[masterKey] = false
    test.cacheSettings()
    addon.profileRuntime.RefreshConfigControls()
    check(not child:IsEnabled() and not hideZero:IsEnabled(), group .. " refresh restores dependency state")
    local blocked = child.statsProTooltipProvider(child)
    check(blocked:find("Requires ", 1, true), group .. " disabled row explains its master dependency")
    commitMaster(true)
end
local piercing = env.StatsProForeverSpellPenetration
local _, piercingDetail = piercing.statsProTooltipProvider(piercing)
check(piercingDetail == "Reduces the target’s effective resistance to your spells.",
    "Piercing in Settings explains spell penetration")
check(test.settingsShellState().shell.titleMetadata:GetText() == "Forever  v" .. test.addonVersion(),
    "Settings header identifies Forever and its version")
check(test.launcherTitleText():find("Forever", 1, true), "Settings launcher identifies Forever")
retailAddon:OpenConfigMenu()
check(retailTest.settingsShellState().shell.titleMetadata:GetText() == "Retail  v" .. retailTest.addonVersion(),
    "Settings header identifies Retail and its version")
check(not retailTest.launcherTitleText():find("Forever", 1, true), "Retail launcher keeps its existing identity")
check(addon.forever.capabilities.itemLevel, "observed item-level API offers optional control")
local visited = {}
local gearEnv, _, gearTest = fixtures.loadStatsPro("enUS", {
    forever = true, unitGUID = function() return "Player-GearFixture" end,
    statsProDB = { showDurability = true },
    getInventoryItemDurability = function(slot)
        visited[slot] = true
        if slot == 18 then return 10, 20 end
    end,
})
gearEnv.__fireEvent("PLAYER_ENTERING_WORLD")
check(visited[18], "Forever ranged-slot durability is inspected")
check(gearTest.durabilityState().durabilityValue == 50, "ranged-slot durability contributes to HUD")
local customColorKey = next(addon.forever.colorDefaults or {})
if customColorKey then
    settings.colors[customColorKey] = { r = 0.12, g = 0.34, b = 0.56 }
end
local root = env.StatsProDB
local reloadEnv, _, reloadTest = fixtures.loadStatsPro("enUS", {
    forever = true, statsProDB = root,
    unitGUID = function() return "Player-ForeverFixture" end,
    foreverAPIs = { UnitStat = function(_, index) return index, 20 + index, 0, 0 end },
})
reloadEnv.__fireEvent("PLAYER_ENTERING_WORLD")
check(reloadTest.profileState().settings.showSpirit == settings.showSpirit, "Forever row selections survive reload")
check(#reloadTest.buildRenderBlocks()[1].labels > 0, "HUD survives reload")
if customColorKey then
    local restored = reloadTest.profileState().settings.colors[customColorKey]
    check(restored.r == 0.12 and restored.g == 0.34 and restored.b == 0.56,
        "custom Forever stat color survives reload")
end
-- First run previews role, layout and theme together. Use the actual controls:
-- no SavedVariables writes while browsing, even on combat or a failed commit.
do
    local restrictedWidth = 222.375
    local function openWelcome(forever, locale, classToken)
        local client, subject, view = fixtures.loadStatsPro(locale or "enUS", {
            forever = forever, statsProDB = {}, testWelcomeEnabled = true, unitClassToken = classToken,
            unitGUID = function() return "Player-Welcome-Presets" end,
            issecretvalue = function(value) return rawequal(value, restrictedWidth) end,
            getSpecialization = function() return 1 end,
            specID = 73, specName = "Protection", specRole = "TANK", primaryStat = 1,
        })
        client.__fireEvent("PLAYER_ENTERING_WORLD")
        check(view.hudPresets.maybeShowWelcome(), "fresh welcome opens")
        return client, subject, view, client.StatsProQuickSetupWelcome.statsProView
    end
    local function click(button)
        check(button:IsEnabled() and button:IsVisible(), "welcome choice is interactive")
        button.scripts.OnClick(button)
    end
    local function pointer(button, event)
        local callback = button:GetScript(event)
        if callback then callback(button) end
        for _, hook in ipairs(button.hooks[event] or {}) do hook(button) end
    end
    local collections = {
        minimal = { "minimal", "flat" }, gladiator = { "neon", "split" },
        mythic = { "runic", "sectioned" }, aurora = { "aurora", "horizontal" },
        classic = { "classic", "flat" }, tactical = { "tactical", "sectioned" },
        dashboard = { "tiles", "grid" }, obsidian = { "obsidian", "split" },
    }
    local function openDetails(forever, locale, classToken)
        local player, instance, state, page = openWelcome(forever, locale, classToken)
        click(page.customize)
        check(page.details:IsVisible() and page.collections.minimal:IsVisible()
            and page.theme.default:IsVisible() and page.mode.flat:IsVisible(),
            "customization opens the collections, layout and style in the same window")
        return player, instance, state, page
    end
    for _, forever in ipairs({ false, true }) do
        do
            local player, instance, state, page = openWelcome(forever)
            local frame = player.StatsProQuickSetupWelcome
            local function open() player.SlashCmdList.STATSPRO("  CoLLections  ") end
            check(page.look:GetText():find("Collections", 1, true), "collections are discoverable from the first screen")
            check(page.note:GetText():find("Apply & edit HUD", 1, true), "first run explains how to place the HUD")
            open()
            local starter = page.collections.gladiator
            pointer(starter, "OnEnter")
            player.__flushTimers(.25)
            local first = page.note:GetText()
            local role = instance.hudPresets.definitions[instance.hudPresets.session.presetID]
            check(first:find(role.label, 1, true) and first:find("Split", 1, true)
                and first:find("Apply & edit HUD", 1, true) and not first:find("Rows +", 1, true)
                and not first:find(" > ", 1, true), "first run describes the result, not a comparison with defaults")
            click(starter)
            check(page.note:GetText() == first, "first hover and pinned result match")
            local _, detail = page.apply.statsProTooltipProvider(page.apply)
            check(detail:find("Stats enabled: %d+") and not first:find("Stats enabled", 1, true),
                "only the detailed tooltip counts switches that can include hidden stats")
            click(page.revert)
            frame:Hide()
            open()
            local card = page.collections.gladiator
            check(page.details:IsVisible() and card.statsProUse:IsVisible(), "collections command opens the gallery")
            local function counts(before, after)
                local _, changed = instance.hudPresets.PreviewImpact({ baseline = before, candidate = after })
                return changed
            end
            local one = { displayMode = "flat", showStamina = true }
            local two = { displayMode = "flat", showStamina = true, showItemLevel = true }
            check(counts(one, two) == "Rows +1", "a pure addition needs no minus zero")
            check(counts(two, one) == "Rows -1", "a pure removal needs no plus zero")
            one.showStamina = false
            one.showDurability = true
            check(counts(one, two) == "Rows +2 / -1", "a swap shows both directions")
            check(counts(two, two) == "Same rows", "a style-only change has no row count")
            local original = instance.presetRuntime.Clone(state.profileState().root)
            pointer(card, "OnEnter")
            player.__flushTimers(.25)
            local impact = page.note:GetText()
            check(impact:find("Position and scale stay", 1, true) and impact:find("Split", 1, true)
                and impact:find("Rows +", 1, true), "hover describes real changes before pinning")
            local hover = instance.hudPresets.session
            card.statsProUse.IsMouseOver = function() return true end
            pointer(card, "OnLeave")
            pointer(card.statsProUse, "OnEnter")
            player.__flushTimers(.25)
            check(instance.hudPresets.session == hover, "moving to the quick action keeps the preview steady")
            card.statsProUse.IsMouseOver = nil
            pointer(card.statsProUse, "OnLeave")
            check(not instance.hudPresets.session, "leaving the shortcut restores the saved HUD")
            instance.hudPresets.testRuntimeFailureCount = 1
            click(card.statsProUse)
            check(frame:IsShown() and not instance.hudPresets.session
                and instance.presetRuntime.ValuesEqual(state.profileState().root, original), "failed quick apply leaves a clean profile")
            instance.hudPresets.combatState = true
            click(card.statsProUse)
            check(frame:IsShown() and not instance.hudPresets.session
                and instance.presetRuntime.ValuesEqual(state.profileState().root, original), "combat blocks quick apply")
            instance.hudPresets.combatState = false
            click(card)
            check(page.note:GetText() == impact and instance.presetRuntime.ValuesEqual(state.profileState().root, original),
                "hover and pin agree and leave stored settings untouched")
            local _, changes = page.apply.statsProTooltipProvider(page.apply)
            check(changes:find("\n+ ", 1, true), "apply tooltip identifies added rows")
            click(page.keepStats)
            check(page.note:GetText():find("Same rows", 1, true), "kept stats show the real outcome")
            click(card.statsProUse)
            check(not frame:IsShown() and state.getDB("displayMode") == "split" and not state.hudPresets.state().active,
                "quick apply commits a pinned collection with Keep")
            open()
            check(page.details:IsVisible(), "direct gallery access works after closing")
            click(page.collections.dashboard.statsProUse)
            check(not frame:IsShown() and state.getDB("displayMode") == "grid",
                "one action applies an unpinned collection")
            check(state.profileOps.enableAccountWide(instance.dbRuntime.activeProfileID), "sharing starts from a valid profile")
            open()
            local root = state.profileState().root
            local shared = instance.presetRuntime.Clone(root)
            click(page.collections.mythic.statsProUse)
            check(frame:IsShown() and state.hudPresets.state().active and page.warning:IsShown()
                and instance.presetRuntime.ValuesEqual(root, shared),
                "shared profiles require confirmation even on the gallery shortcut")
            click(page.revert)
            check(state.getDB("displayMode") == "grid" and not state.hudPresets.state().active, "shared preview reverts")
            local use = page.collections.minimal.statsProUse
            click(page.customize)
            use.scripts.OnClick(use)
            check(not state.hudPresets.state().active and instance.presetRuntime.ValuesEqual(root, shared),
                "hidden shortcuts cannot change a profile")
        end
        do
            local player, instance, state, page = openWelcome(forever)
            local frame = player.StatsProQuickSetupWelcome
            local original = instance.presetRuntime.Clone(state.profileState().root)
            local compactHeight = frame:GetHeight()
            check(compactHeight == 432 and page.sample.stage:GetHeight() >= 200
                and page.sample.main.frame:IsVisible() and page.buttons.tank:IsVisible()
                and page.customize:IsVisible() and page.apply:IsVisible()
                and not page.collections.minimal:IsVisible() and not page.mode.grid:IsVisible()
                and not page.theme.aurora:IsVisible(), "first run starts with roles and the live HUD")
            check(page.buttons[forever and "compact" or "tank"].statsProSuggestion:IsVisible()
                and page.buttons.compact.statsProSelected,
                "a suggestion never replaces the initial selection")
            click(page.buttons.tank)
            check(page.revert:IsVisible() and state.hudPresets.state().active,
                "the player can undo a role choice without expanding customization")
            click(page.revert)
            check(not state.hudPresets.state().active and page.buttons.compact.statsProSelected,
                "undo role restores Compact in the small window")
            click(page.customize)
            local expandedHeight = frame:GetHeight()
            local _, _, shortTop, _, detailsTop = page.details:GetPoint()
            detailsTop = detailsTop or shortTop
            local _, _, _, _, applyTop = page.apply:GetPoint()
            check(expandedHeight > compactHeight and page.details:IsVisible()
                and detailsTop - page.details:GetHeight() >= applyTop
                and -applyTop + page.apply:GetHeight() + 16 <= expandedHeight,
                "expanded customization and actions fit without overlap")
            pointer(page.collections.gladiator, "OnEnter")
            player.__flushTimers(.2)
            check(state.getDB("displayMode") == "split", "a collection hover is active")
            click(page.customize)
            check(state.getDB("displayMode") == "flat" and not state.hudPresets.state().active
                and frame:GetHeight() == compactHeight, "collapse ends an unpinned hover")
            click(page.customize)
            click(page.keepStats)
            click(page.customize)
            click(page.customize)
            check(page.keepStats.statsProSelected, "folding preserves the player's Keep choice")
            click(page.collections.gladiator)
            click(page.customize)
            check(page.revert:IsVisible() and state.getDB("displayMode") == "split"
                and state.hudPresets.state().presetID == "custom"
                and instance.presetRuntime.ValuesEqual(original, state.profileState().root),
                "folding a pinned collection keeps the preview without saving")
            click(page.customize)
            check(page.keepStats.statsProSelected and page.collections.gladiator.statsProSelected,
                "the same pending choices are selected after reopening")
            click(page.revert)
            click(page.keepStats)
            frame:Hide()
            check(instance.hudPresets.OpenSetup() and not page.details:IsVisible()
                and frame:GetHeight() == compactHeight and not page.keepStats.statsProSelected,
                "reopening the window starts clean after a real dismissal")
            for _, button in pairs(page.buttons) do
                check(not button.statsProSuggestion:IsVisible(), "manual setup has no first-run recommendation")
            end
            click(page.apply)
            check(not frame:IsShown() and state.hudPresets.currentID() == "compact",
                "the primary action accepts the original starter in one step")
            local saved = state.profileState().settings
            saved.displayMode = "grid"
            saved.showRepairCost = not saved.showRepairCost
            local prior = instance.presetRuntime.Clone(state.profileState().root)
            check(instance.hudPresets.OpenSetup() and page.mode.grid.statsProSelected
                and not state.hudPresets.state().active, "manual setup opens on the actual custom layout")
            click(page.apply)
            check(instance.presetRuntime.ValuesEqual(prior, state.profileState().root),
                "accepting the current setup cannot replace an existing profile")
        end
        for id, recipe in pairs(collections) do
            local player, instance, state, page = openDetails(forever)
            local original = instance.presetRuntime.Clone(state.profileState().root)
            local card = page.collections[id]
            click(card)
            check(card.statsProSelected and state.getDB("displayMode") == recipe[2]
                and instance.presetRuntime.ValuesEqual(original, state.profileState().root),
                id .. " pins its layout before writing settings")
            click(page.apply)
            check(not player.StatsProQuickSetupWelcome:IsShown() and not state.hudPresets.state().active
                and state.profileState().settings.displayMode == recipe[2]
                and state.appearancePresets.currentID() == recipe[1], id .. " commits both layout and theme")
        end
        for _, roleFirst in ipairs({ true, false }) do
            local player, _, state, page = openDetails(forever)
            local role = forever and "healer" or "tank"
            click(page.keepStats)
            click(page.mode.grid)
            click(page.collections.gladiator)
            check(page.keepStats.statsProSelected and state.hudPresets.state().presetID == "custom",
                "Keep before choosing a layout stays enabled across collections")
            click(page.revert)
            check(not page.revert:IsShown() and not state.hudPresets.state().active, "inline cancel restores the HUD")
            click(page.buttons[role])
            click(page.keepStats)
            click(page.keepStats)
            check(page.buttons[role].statsProSelected, "Keep on then off restores a role before pinning a collection")
            click(page.revert)
            if roleFirst then click(page.buttons[role]) end
            click(page.mode.grid)
            if not roleFirst then click(page.buttons[role]) end
            click(page.collections.minimal)
            check(page.buttons[role].statsProSelected, "manual role survives a layout and collection change")
            click(page.keepStats)
            click(page.theme.studio)
            check(page.keepStats.statsProSelected and not page.collections.minimal.statsProSelected,
                "changing theme keeps saved stats but clears collection selection")
            click(page.collections.mythic)
            check(page.keepStats.statsProSelected and state.hudPresets.state().presetID == "custom",
                "a second collection still uses saved rows")
            click(page.keepStats)
            check(page.buttons[role].statsProSelected, "turning off Keep restores the explicit role")
            click(page.cancel)
            local quick = player.StatsProConfigFrame.tabContents[1].quickSetupView
            click(quick.apply)
            check(quick.status:GetText() == "Current setup: Mythic" and quick.collections.mythic.statsProSelected,
                "Quick Setup recognizes an applied collection without changing the saved schema")
            click(quick.disclosure)
            click(quick.keepStats)
            click(quick.collections.minimal)
            click(quick.collections.mythic)
            click(quick.collections.gladiator)
            check(quick.keepStats.statsProSelected and state.hudPresets.state().presetID == "custom",
                "returning to the saved collection while browsing does not reset Keep")
        end
        do
            local player, instance, state, page = openDetails(forever)
            local original = instance.presetRuntime.Clone(state.profileState().root)
            local function unchanged()
                return instance.presetRuntime.ValuesEqual(original, state.profileState().root)
            end
            local split, grid = page.collections.gladiator, page.collections.dashboard
            pointer(split, "OnEnter")
            player.__flushTimers(.1)
            check(not state.hudPresets.state().active, "moving across cards does not immediately replace the HUD")
            pointer(split, "OnLeave")
            player.__flushTimers(.2)
            check(not state.hudPresets.state().active, "leaving before dwell invalidates pending try-on")
            pointer(split, "OnEnter")
            player.__flushTimers(.2)
            check(state.getDB("displayMode") == "split" and unchanged(), "hover tries the whole collection")
            check(not state.hudPresets.applyPreview() and unchanged(), "hover is never a transaction")
            pointer(split, "OnLeave")
            check(state.getDB("displayMode") == "flat" and not state.hudPresets.state().active and unchanged(),
                "leaving a collection restores the original HUD")
            pointer(grid, "OnEnter")
            player.__flushTimers(.2)
            click(grid)
            pointer(grid, "OnLeave")
            pointer(split, "OnEnter")
            player.__flushTimers(.2)
            check(grid.statsProSelected and state.getDB("displayMode") == "grid" and unchanged(),
                "click pins a hovered collection against subsequent hovers")
            pointer(split, "OnLeave")
            state.profileOps.setFailureStage("apply")
            click(page.apply)
            check(grid.statsProSelected and player.StatsProQuickSetupWelcome:IsVisible() and unchanged(),
                "failed collection apply preserves the entire preview for retry")
            state.profileOps.setFailureStage(nil)
            click(page.cancel)
            local quick = player.StatsProConfigFrame.tabContents[1].quickSetupView
            check(quick.collections.dashboard.statsProSelected and quick.apply:IsVisible(),
                "opening Settings hands off the pinned collection")
            click(quick.cancel)
            check(not state.hudPresets.state().active and state.getDB("displayMode") == "flat"
                and state.appearancePresets.currentID() == "default", "Settings cancels both parts of the collection")
            click(quick.disclosure)
            local height = quick.ownerTab.contentHeight
            pointer(quick.collections.aurora, "OnEnter")
            player.__flushTimers(.2)
            check(state.getDB("displayMode") == "horizontal" and not quick.actions:IsShown()
                and quick.ownerTab.contentHeight == height, "Stats hover leaves the page geometry alone")
            pointer(instance.settingsUI.context.scrollFrame, "OnVerticalScroll")
            check(not state.hudPresets.state().active and state.getDB("displayMode") == "flat",
                "scrolling cancels collection hover")
        end
        do
            local _, _, state, page = openDetails(forever)
            local baseline = state.profileState().settings
            baseline.showItemLevel, baseline.showDurability, baseline.splitItemLevel = false, false, false
            if not page.keepStats.statsProSelected then click(page.keepStats) end
            click(page.collections.gladiator)
            check(not state.getDB("showItemLevel") and not state.getDB("showDurability"),
                "keeping rows before a Split selection never forces item level on")
            click(page.keepStats)
            check(not page.keepStats.statsProSelected and (state.getDB("showItemLevel") or state.getDB("showDurability")),
                "switching to collection rows fills the second panel")
            click(page.keepStats)
            click(page.apply)
            local saved = state.profileState().settings
            check(saved.displayMode == "split" and saved.showItemLevel == false and saved.showDurability == false
                and state.appearancePresets.currentID() == "neon", "keeping rows after pin also survives Apply")
        end
        do
            local player, _, state, page = openDetails(forever)
            pointer(page.collections.dashboard, "OnEnter")
            player.__fireEvent("PLAYER_REGEN_DISABLED")
            player.__flushTimers(.2)
            check(not state.hudPresets.state().active and state.getDB("displayMode") == "flat",
                "a queued hover cannot replace the HUD in combat")
            player.__fireEvent("PLAYER_REGEN_ENABLED")
            click(page.collections.dashboard)
            state.profileState().settings.appearancePresetID = "custom"
            click(page.apply)
            check(state.profileState().settings.appearancePresetID == "custom"
                and state.profileState().settings.displayMode == "flat", "a stale collection cannot overwrite edits")
        end
        do
            local hidden, instance, _, page = openDetails(forever)
            hidden.SlashCmdList.STATSPRO("hide")
            check(instance:RunUpdateStatsSafe() and not page.sample.main.frame:IsVisible()
                and page.sample.message:IsVisible(), "hiding the HUD removes the old welcome sample")
            check(page.sample.message:GetText():find("/ss show", 1, true)
                and not page.sample.live:IsVisible(), "hidden HUD explains how to restore it")
            check(not page.note:GetText():find("Apply & edit HUD", 1, true), "a hidden HUD does not suggest a disabled action")
            click(page.mode.split)
            click(page.theme.aurora)
            check(not page.note:GetText():find("Apply & edit HUD", 1, true), "a hidden collection skips positioning guidance")
            check(not page.edit:IsEnabled() and page.apply:IsEnabled(), "only direct editing needs a visible HUD")
            page.edit.scripts.OnClick(page.edit)
            check(hidden.StatsProQuickSetupWelcome:IsShown() and not instance.hudLayout.canvasActive,
                "a stale edit click cannot commit when the HUD is hidden")
            hidden.SlashCmdList.STATSPRO("show")
            check(page.edit:IsEnabled(), "show re-enables editing")
            check(page.mode.split.statsProSelected and page.theme.aurora.statsProSelected,
                "following the visibility hint keeps the pending layout and style")
            check(page.sample.main.frame:IsVisible() and page.sample.live:IsVisible()
                and not page.sample.message:IsVisible(), "show restores the live sample")
            hidden.StatsProQuickSetupWelcome:RefreshSample({ labels = {} }, { labels = {} })
            check(page.sample.message:IsVisible() and not page.sample.live:IsVisible()
                and page.sample.message:GetText():find(page.cancel:GetText(), 1, true)
                and not page.sample.message:GetText():find("/ss show", 1, true),
                "visible HUD with no rows points to Settings instead of Show")
        end
        do
            local player, instance, state, page = openDetails(forever)
            click(page.mode.split)
            click(page.theme.aurora)
            state.profileOps.setFailureStage("apply")
            click(page.edit)
            check(player.StatsProQuickSetupWelcome:IsShown() and state.hudPresets.state().active
                and not instance.hudLayout.canvasActive, "a failed apply stays in setup")
            state.profileOps.setFailureStage(nil)
            click(page.edit)
            check(not player.StatsProQuickSetupWelcome:IsShown() and state.hudPresets.state().welcomeSeen
                and not state.hudPresets.state().active and player.StatsProCanvasDone:IsVisible()
                and state.profileState().settings.displayMode == "split" and state.appearancePresets.currentID() == "aurora",
                "apply and edit opens the chosen HUD with a clean draft")
            click(player.StatsProCanvasDone)
            check(not instance.hudLayout.canvasActive, "done closes the editor after setup")
        end
        local client, subject, view, ui = openDetails(forever)
        local frame = client.StatsProQuickSetupWelcome
        local logo = frame.statsProLogo
        local icon = forever and "forever-logo.png" or "logo.png"
        check(logo and logo.texture == "Interface\\AddOns\\StatsPro\\textures\\" .. icon
            and logo:GetWidth() == logo:GetHeight() and logo:GetWidth() >= 24,
            "first-run header uses the packaged SP icon for this client")
        local service, style = view.hudPresets, view.appearancePresets
        local original = subject.presetRuntime.Clone(view.profileState().root)
        local function unchanged()
            return subject.presetRuntime.ValuesEqual(original, view.profileState().root)
        end
        check(ui.buttons.compact.statsProSelected and ui.mode.flat.statsProSelected
            and ui.theme.default.statsProSelected, "fresh welcome reflects all three defaults")
        local sample = ui.sample
        local first, second = sample.main.frame, sample.side.frame
        local function matchesMain()
            return first:IsVisible() and not sample.message:IsShown()
                and sample.main.labelText:GetText() == view.panelFontState().mainFontRegions[1]:GetText()
        end
        check(matchesMain() and not second:IsVisible(), "welcome opens with this character's actual HUD")
        local compact = ui.buttons.compact
        local title, summary = compact.statsProTooltipProvider(compact)
        check(title and summary == ui.note:GetText(), "role hover explains the active preset")
        local getWidth, fail = first.GetWidth, false
        first.GetWidth = function()
            if fail then error("sample unavailable") end
            return restrictedWidth
        end
        check(subject:RunUpdateStatsSafe() and sample.message:IsVisible() and not sample.live:IsVisible() and not first:IsVisible()
            and not subject.hudLayout.previewErrors and unchanged(), "restricted sample size cannot drive layout")
        fail = true
        check(subject:RunUpdateStatsSafe() and sample.message:IsVisible() and not first:IsVisible()
            and subject.hudLayout.previewErrors == 1 and unchanged(), "sample failure leaves regular HUD updates intact")
        first.GetWidth = getWidth
        check(subject:RunUpdateStatsSafe() and matchesMain() and sample.live:IsVisible(), "a clean sample restores the preview")
        click(ui.mode.split)
        check(matchesMain() and second:IsVisible(), "Split shows both panels before Apply")
        local originalLabels = sample.main.labelText:GetText()
        click(ui.theme.studio)
        check(matchesMain() and sample.main.labelText:GetText() ~= originalLabels and unchanged(),
            "theme swatch updates the actual preview colors before Apply")
        local mint = style.definitions().studio.colors.percentage
        local live = sample.live.colorTexture
        check(live.r == mint.r and live.g == mint.g and live.b == mint.b,
            "preview indicator follows the chosen palette")
        check(view.getDB("displayMode") == "split" and view.getDB("splitItemLevel")
            and (forever or view.getDB("showItemLevel")), "Split gives Compact a second panel")
        click(ui.theme.midnight)
        click(ui.buttons.tank)
        local midnight = style.definitions().midnight
        check(ui.buttons.tank.statsProGlyph[1].statsProColorRole == "accent"
            and ui.buttons.compact.statsProGlyph[1].statsProColorRole ~= "accent",
            "role highlight follows the selected role")
        check(ui.buttons.tank.statsProSelected and ui.mode.split.statsProSelected
            and ui.theme.midnight.statsProSelected, "role preserves both pending choices")
        check(view.getDB("showDefensive") and view.getDB("splitDurability")
            and view.getDB("panelBackgroundAlpha") == midnight.panelBackgroundAlpha
            and not style.state().active and unchanged(), "one preview changes HUD without saving")
        click(ui.mode.sectioned)
        check(view.getDB("displayMode") == "sectioned" and ui.theme.midnight.statsProSelected,
            "changing mode preserves role and theme")
        check(matchesMain() and not second:IsVisible(), "Sectioned combines the sample panels")
        client.__fireEvent("PLAYER_REGEN_DISABLED")
        check(not first:IsVisible() and not second:IsVisible(), "combat hides all pending sample rows")
        check(not frame:IsShown() and not service.state().active and unchanged()
            and view.getDB("displayMode") == "flat" and view.getDB("panelBackgroundAlpha") == 0,
            "combat restores committed geometry and appearance without dismissing welcome")
        client.__fireEvent("PLAYER_REGEN_ENABLED")
        check(frame:IsShown() and ui.mode.flat.statsProSelected and ui.theme.default.statsProSelected
            and matchesMain() and not second:IsVisible(),
            "combat recovery drops every pending option")
        style.setRuntimeFailureCount(1)
        local ok, reason = service.startPreview("compact", { theme = "midnight" })
        check(not ok and reason == "preview-failed" and not service.state().active and unchanged(),
            "a rejected text style leaves neither a partial preview nor saved changes")
        click(ui.theme.class)
        click(ui.theme.default)
        check(not service.state().active and unchanged(), "restoring the original theme ends preview")
        click(ui.buttons.tank)
        click(ui.theme.midnight)
        click(ui.mode.split)
        view.profileOps.setFailureStage("apply")
        ok, reason = service.applyPreview()
        check(not ok and reason == "apply-failed" and service.state().active and unchanged()
            and view.getDB("panelBackgroundAlpha") == midnight.panelBackgroundAlpha,
            "failed commit resumes all choices without a partial write")
        view.profileOps.setFailureStage(nil)
        click(ui.apply)
        local saved = view.profileState().settings
        check(not frame:IsShown() and not second:IsVisible() and not first:IsVisible()
            and service.state().welcomeSeen and saved.showDefensive
            and saved.displayMode == "split" and saved.splitDurability and style.currentID() == "midnight",
            "retry commits role, routing, palette and marker")
        check(subject.presetRuntime.ValuesEqual(original.characters, view.profileState().root.characters)
            and subject.presetRuntime.ValuesEqual(original.roleTemplates, view.profileState().root.roleTemplates),
            "first run preserves player assignments")

        client, subject, view, ui = openDetails(forever)
        click(ui.theme.midnight)
        view.profileState().settings.appearancePresetID = "custom"
        click(ui.mode.sectioned)
        check(not view.hudPresets.state().active and view.getDB("displayMode") == "flat"
            and view.profileState().settings.appearancePresetID == "custom",
            "a stale theme marker cannot be silently adopted on the next choice")
        click(ui.theme.class)
        click(ui.mode.sectioned)
        click(ui.cancel)
        local tab = client.StatsProConfigFrame.tabContents[1].quickSetupView
        check(view.hudPresets.state().active and tab.note:GetText():find("Class accent", 1, true)
            and tab.note:GetText():find("Sectioned", 1, true), "Settings shows the full pending change")
        click(tab.cancel)
        check(not view.hudPresets.state().active and view.getDB("displayMode") == "flat"
            and view.getDB("panelBackgroundAlpha") == 0, "Settings cancel restores all first-run choices")

        client, subject, view, ui = openDetails(forever)
        local late, lateSubject, lateView, lateUI = openDetails(forever, "enUS", "")
        local classReady = false
        late.UnitClass = function()
            if classReady then return "Hunter", "HUNTER", 3 end
            return nil, nil
        end
        click(lateUI.theme.class)
        check(not lateView.hudPresets.state().active, "do not preview a placeholder class")
        classReady = true
        click(lateUI.theme.class)
        click(lateUI.apply)
        check(lateSubject.appearancePresets.CurrentID() == "class"
            and lateView.profileState().settings.colors.rating.r == .71, "first-run class resolves at click")
        local flag = view.profileState().settings.showMainStat
        click(ui.theme.midnight)
        click(ui.apply)
        subject:OpenConfigMenu()
        check(view.hudPresets.currentID() == "compact" and view.profileState().settings.showMainStat == flag,
            "a theme-only welcome keeps the same role when opening Settings")

        client, subject, view, ui = openDetails(forever)
        local custom = view.profileState().settings
        custom.displayMode = "grid"
        custom.showItemLevel = nil
        local mainFlag = custom.showMainStat
        click(ui.theme.midnight)
        click(ui.apply)
        local after = view.profileState().settings
        check(after.displayMode == "grid" and after.showItemLevel == nil and after.showMainStat == mainFlag
            and view.appearancePresets.currentID() == "midnight", "theme-only setup preserves custom layout and inherited flags")

        -- Reusing the first-run window after Settings rebuilds localization
        -- must update the original controls, not just the dynamic status.
        client, subject, view, ui = openDetails(forever)
        local setup = client.StatsProQuickSetupWelcome
        local function command() client.SlashCmdList.STATSPRO("  SeTuP  ") end
        click(ui.cancel)
        local settings = client.StatsProConfigFrame
        check(settings:IsVisible() and settings.activeTabIndex == 2,
            "opening Settings from Welcome without a preview starts on My HUD")
        settings.SwitchToTab(1)
        local launcher = client.StatsProSetupLauncher
        check(not launcher:IsVisible() and client.StatsProCompareOpen:IsVisible(), "one setup entry beside compare")
        click(client.StatsProQuickSetupDisclosure)
        check(launcher:IsVisible(), "the wizard remains available inside the choices")
        local saved = subject.presetRuntime.Clone(view.profileState().root)
        click(launcher)
        check(setup:IsVisible() and not ui.details:IsVisible() and not settings:IsVisible()
            and not subject.hudPresets.session and subject.presetRuntime.ValuesEqual(saved, view.profileState().root),
            "Quick Setup opens from All stats without replacing the existing profile or pinning a suggestion")
        click(ui.cancel)
        settings.SwitchToTab(2)
        local draft = subject.settingsUI.context.layoutDraft
        draft:Set("labelStyle", "short")
        command()
        check(draft:IsDirty() and settings:IsVisible() and not setup:IsShown(),
            "reopening setup does not discard an active layout draft")
        settings.SwitchToTab(1)
        launcher.scripts.OnClick(launcher)
        check(draft:IsDirty() and draft:Get("labelStyle") == "short" and settings:IsVisible()
            and not setup:IsShown(), "a stale launcher click cannot discard an active layout draft")
        settings:Hide()
        subject:OpenConfigMenu()
        settings.SwitchToTab(3)
        local language = client.StatsProLanguageDropdown
        language.dropdownInit()
        for _, entry in ipairs(language.dropdownEntries) do
            if entry.value == "ruRU" then entry.func() end
        end
        client.StatsProLayoutEditorapply:GetScript("OnClick")(client.StatsProLayoutEditorapply)
        client.SlashCmdList.STATSPRO("help")
        check(table.concat(client.__prints, "\n"):find("/ss setup", 1, true), "help lists Quick Setup")
        settings:Hide()
        local baseline = subject.presetRuntime.Clone(view.profileState().root)
        view.setSettingsContextBlockedForSmoke(true)
        command()
        check(not setup:IsShown(), "setup waits for a stable profile")
        view.setSettingsContextBlockedForSmoke(false)
        client.__fireEvent("PLAYER_REGEN_DISABLED")
        command()
        check(not setup:IsShown(), "manual setup is unavailable in combat")
        client.__fireEvent("PLAYER_REGEN_ENABLED")
        check(not setup:IsShown(), "blocked setup does not open itself after combat")
        command()
        check(setup:IsVisible() and ui.buttons.compact.statsProText:GetText() == "Компактный"
            and ui.apply:GetText() == "Использовать",
            "manual setup restores role and action translations after a language change")
        local entries = view.configFontState().entries
        local countLabel = 0
        for _, entry in ipairs(entries) do
            if entry.region == ui.buttons.compact.statsProText then countLabel = countLabel + 1 end
        end
        check(countLabel == 1, "manual setup restores the localized font binding once")
        check(not ui.details:IsVisible() and ui.customize.statsProText:GetText() == "Оформление и раскладка",
            "reopening restores the localized collapsed choice")
        click(ui.customize)
        click(ui.theme.studio)
        local pending = subject.hudPresets.session
        command()
        check(pending and pending == subject.hudPresets.session and setup:IsVisible()
            and subject.presetRuntime.ValuesEqual(baseline, view.profileState().root),
            "repeating setup preserves the pending preview without saving")
        click(ui.cancel)
        local quick = settings.tabContents[1].quickSetupView
        check(settings:IsVisible() and settings.activeTabIndex == 1 and quick.apply:IsVisible(),
            "handoff shows the active preset actions even when Settings last used Appearance")
        check(not launcher:IsEnabled(), "the launcher cannot replace a pending first-run preview")
        command()
        check(subject.hudPresets.session == pending and not setup:IsShown(),
            "setup never discards a pending Settings preview")
        click(quick.cancel)
        check(launcher:IsEnabled(), "cancelling the handoff enables Quick Setup again")
        settings:Hide()
        command()
        check(#view.configFontState().entries == #entries and not subject.hudPresets.session
            and subject.presetRuntime.ValuesEqual(baseline, view.profileState().root),
            "repeated setup keeps font bindings and committed settings stable")
    end

    for _, locale in ipairs({ "enUS", "ruRU", "deDE", "frFR", "itIT", "ptBR", "esES", "esMX",
        "zhCN", "zhTW", "koKR" }) do
        for _, forever in ipairs({ false, true }) do
            local _, _, _, ui = openDetails(forever, locale)
            for _, row in ipairs({ ui.mode, ui.theme, ui.buttons, ui.collections }) do
                for _, button in pairs(row) do
                    local text = button.statsProText
                    check(text:GetText() ~= "" and text:GetStringWidth() <= text:GetWidth(),
                        locale .. " first-run choice fits: " .. text:GetText())
                    check(button:GetHeight() >= 24 and button:GetWidth() >= 24, "welcome hit target")
                end
            end
            local suggested = 0
            for _, button in pairs(ui.buttons) do
                local hint = button.statsProSuggestion
                if hint:IsVisible() then
                    check(hint:GetStringWidth() <= hint:GetWidth(), locale .. " suggestion fits")
                    suggested = suggested + 1
                end
            end
            local title = ui.customize.statsProText
            check(suggested == 1 and title:GetStringWidth() <= title:GetWidth() - 6,
                locale .. " one suggestion and a legible expansion control")
            check(ui.collections.aurora.statsProText:GetText() ~= ui.theme.aurora.statsProText:GetText(),
                locale .. " a collection name is distinct from the matching theme")
            check(ui.theme.aurora and ui.theme.class and ui.theme.studio, "welcome offers contrasting style samples")
            local step = ui.edit:GetText()
            check(step and step ~= "" and ui.note:GetText():find(step, 1, true),
                locale .. " first-run guidance points to the exact localized action")
            for _, card in pairs(ui.theme) do
                local rows = card.statsProPresetPreview
                check(rows and #rows == 3 and rows[1].value:GetText() ~= "", locale .. " visible style miniatures")
                local seen = {}
                for _, row in ipairs(rows) do
                    local label = row.stat:GetText()
                    check(label ~= "" and not seen[label], locale .. " sample labels are distinct")
                    seen[label] = true
                    -- Keep space for wide glyphs and outlines beyond the nominal font metrics.
                    check(row.stat:GetStringWidth() <= row.stat:GetWidth() - 6, locale .. " miniature fits " .. label)
                    -- The mock uses half-em digits. At small UI scales two wide
                    -- digits and an outlined percent sign need up to three em.
                    local _, size = row.value:GetFont()
                    check(row.value:GetWidth() >= math.max(row.value:GetStringWidth() + 6, 3 * size),
                        locale .. " miniature fits the value " .. row.value:GetText())
                end
                check(card:GetWidth() > 100 and card:GetHeight() >= 70, locale .. " room for theme name and rows")
            end
            for _, mode in ipairs({ "split", "sectioned", "flat", "horizontal", "grid" }) do
                click(ui.mode[mode])
                local sample = ui.sample
                check(ui.look:GetStringWidth() + title:GetWidth() + 44 <= ui.customize:GetWidth(),
                    locale .. " current setup fits beside Cancel preview in " .. mode)
                check(not sample.message:IsShown(), locale .. " first-run sample visible in " .. mode)
                for _, panel in ipairs({ sample.main.frame, sample.side.frame }) do
                    if panel:IsVisible() then
                        local _, _, _, dx, dy = panel:GetPoint()
                        check((panel:GetWidth() + 2 * math.abs(dx)) * panel:GetScale() <= sample.stage:GetWidth()
                            and (panel:GetHeight() + 2 * math.abs(dy)) * panel:GetScale() <= sample.stage:GetHeight(),
                            locale .. " first-run panel stays in preview bounds in " .. mode)
                    end
                end
            end
        end
    end
end

-- Five cards must fit the standalone welcome and the expanded Settings body.
local welcome = addon.hudPresets.BuildWelcome()
local welcomeUI = welcome.statsProView
check(welcomeUI ~= nil, "welcome has testable layout")
for _, warning in ipairs({ false, true }) do
    welcomeUI.refreshLayout(true, warning)
    check(welcome:GetWidth() == 644 and welcome:GetHeight() == 432 and welcomeUI.note:IsShown() ~= warning,
        "warning replaces the summary without shifting the controls")
    for _, button in ipairs({ welcomeUI.cancel, welcomeUI.edit, welcomeUI.apply }) do
        local _, _, _, _, top = button:GetPoint()
        check(-top + button:GetHeight() + 16 <= welcome:GetHeight(),
            "five-card welcome footer fits including warning " .. tostring(warning))
    end
end
local lastCard = welcomeUI.buttons[test.hudPresets.order()[5]]
local _, _, lastShortTop, _, lastTop = lastCard:GetPoint()
lastTop = lastTop or lastShortTop
check(-lastTop + lastCard:GetHeight() < -welcomeUI.warningY,
    "fifth welcome card above note and footer")
local statsTab
for _, candidate in ipairs(env.__frames) do
    if candidate.quickSetupView then statsTab = candidate; break end
end
check(statsTab ~= nil, "Settings quick setup available")
local settingsUI = statsTab.quickSetupView
settingsUI.expanded = true
settingsUI.refreshLayout(false, false)
local fifthSettingsCard = settingsUI.buttons[test.hudPresets.order()[5]]
local _, _, fifthShortTop, _, fifthTop = fifthSettingsCard:GetPoint()
fifthTop = fifthTop or fifthShortTop
check(-fifthTop + fifthSettingsCard:GetHeight() < settingsUI.choiceBody:GetHeight(),
    "fifth Settings card fits expanded choice body")
local _, _, _, _, lowerTop = statsTab.statsBody:GetPoint()
check(-lowerTop + statsTab.statsBody:GetHeight() <= statsTab:GetHeight(),
    "expanded Settings content height includes all five cards and stat controls")
check(retailTest.hudPresets.order()[4] == nil, "Retail keeps three cards")
local retailWelcome = retailAddon.hudPresets.BuildWelcome()
retailWelcome.statsProView.refreshLayout(true, true)
check(retailWelcome:GetHeight() == welcome:GetHeight(), "both clients share the same first-run geometry")
local smallEnv, smallAddon = fixtures.loadStatsPro("enUS", {
    forever = true, uiParentWidth = 440, uiParentHeight = 400,
})
local smallWelcome = smallAddon.hudPresets.BuildWelcome()
smallWelcome.statsProView.refreshLayout(true, true)
check(smallWelcome:GetHeight() * smallWelcome:GetScale() <= smallEnv.UIParent:GetHeight() - 32,
    "five-card welcome fits a short viewport without clipping")
check(smallWelcome:GetWidth() * smallWelcome:GetScale() <= smallEnv.UIParent:GetWidth() - 32,
    "five-card welcome fits a narrow viewport without clipping")
-- Forever diagnostics must inspect its actual catalog, never Retail Mastery.
local spellState, spellValue = addon.selfTest.ProbeRow("SpellCrit")
check(spellState == 0 and spellValue == 5, "selftest probes Forever spell crit")
settings.showSpellCrit, settings.showOffensive, settings.showSpirit = true, true, false
test.cacheSettings()
addon.selfTest.CaptureEnv()
check(addon.selfTest.env.release == test.addonVersion(),
    "Forever selftest identifies its own build rather than the Retail release")
local observedKeys = {}
for _, key in ipairs(addon.selfTest.rowKeys) do observedKeys[key] = true end
check(observedKeys.SpellCrit and not observedKeys.Spirit and not observedKeys.mastery,
    "selftest catalogs only selected Forever rows")
addon.selfTest.TakeSample(false, false)
addon.selfTest.BuildReport()
local diagnostic = addon.selfTest.BuildPayload()
check(diagnostic:find("\nrelease=" .. test.addonVersion() .. "\n", 1, true),
    "copied Forever diagnostic retains the flavor build version")
check(diagnostic:find("flavor=forever", 1, true) and not diagnostic:find("archon=", 1, true),
    "copied diagnostic includes flavor and excludes Archon")
restricted = true
local directState, directValue = addon.selfTest.ProbeRow("MeleeCrit")
check(directState == 1 and directValue == nil, "selftest excludes restricted scalar numbers")
local compositeState, compositeValue = addon.selfTest.ProbeRow("AttackPower")
check(compositeState == 2 and compositeValue == nil, "selftest excludes restricted composite numbers")
env.__prints = {}
addon:PrintDebugLiveStats()
local debugOutput = table.concat(env.__prints, "\n")
check(debugOutput:find("SpellCrit=5.00", 1, true) and debugOutput:find("MeleeCrit=secret", 1, true),
    "debug live samples Forever rows safely")
check(not debugOutput:find("-123457", 1, true) and not debugOutput:find("mastery", 1, true),
    "debug live excludes raw restricted numbers and Retail-only rows")
restricted = false
check(addon.selfTest.env.archon == nil, "Forever selftest excludes Archon context")
check(addon.selfTest.env.flavor == "forever", "Forever selftest identifies client flavor")
check(env.StatsProSplitTertiaryCheckText:GetText() == "Utility", "split routing names Forever utility")
check(env.StatsProForeverStrengthText:GetWidth() == env.StatsProForeverStaminaText:GetWidth(),
    "Forever character color swatches align in their column")
addon.profileUI.advancedShown = true
addon.profileUI.LayoutActionButtons(addon.profileUI.currentModel)
check(not addon.profileUI.actionButtons.roleTemplate:IsShown(), "unsupported role templates absent in Forever")
check(test.buildRenderBlocks()[3].sectionKey == "Utility", "Forever sectioned HUD names utility correctly")
local longControl = env.StatsProForeverCastingManaRegenMP5
check(type(longControl.statsProTooltipProvider) == "function", "long stat controls expose full labels on hover")
check(longControl.statsProTooltipProvider() == "Casting Mana Regen / 5 sec",
    "long stat tooltip exposes complete untruncated name")
local mp5Control = env.StatsProForeverManaRegenMP5
local _, mp5Help = mp5Control.statsProTooltipProvider()
local _, castingHelp = longControl.statsProTooltipProvider()
check(mp5Help:find("out of combat and the casting rate in combat", 1, true)
    and mp5Help:find("both 5-second rows", 1, true)
    and not castingHelp:find("both 5-second rows", 1, true),
    "only the adaptive row explains its mode switch and how to show both rates")
env.__prints = {}
env.SlashCmdList.STATSPRO("debug")
local defaultDebug = table.concat(env.__prints, "\n")
check(defaultDebug:find("debug forever SpellCrit=5.00", 1, true)
    and not defaultDebug:find("mythicPlusCurrent", 1, true)
    and not defaultDebug:find("showMastery", 1, true),
    "default Forever debug uses the actual client catalog")
env.__prints = {}
check(addon.selfTest.Start(), "Forever diagnostic starts")
local startText = table.concat(env.__prints, "\n")
check(startText:find("fight a creature", 1, true) and not startText:find("training dummy", 1, true),
    "Forever diagnostic instructions match the beta client")
addon.selfTest.Stop("cancelled")
env.__prints = {}
env.SlashCmdList.STATSPRO("help")
check(table.concat(env.__prints, "\n"):find("/statspro import (SwiftStats)", 1, true),
    "Forever help distinguishes legacy SwiftStats import from profile strings")
retailEnv.__prints = {}
retailEnv.SlashCmdList.STATSPRO("help")
check(not table.concat(retailEnv.__prints, "\n"):find("import (SwiftStats)", 1, true),
    "Retail command help remains unchanged")
-- Exercise actual confirmation creation; do not accept destructive actions.
local beforeWipeRoot = env.StatsProDB
check(addon.wipeRuntime.Request(), "Forever wipe confirmation opens")
local wipePopup = env.__lastStaticPopup
check(wipePopup.renderedText:find("character assignment", 1, true)
    and not wipePopup.renderedText:find("specialization", 1, true),
    "Forever wipe confirmation uses character assignments")
env.__cancelStaticPopup()
check(env.StatsProDB == beforeWipeRoot and addon.wipeRuntime.pending == nil,
    "cancelled Forever confirmation preserves profiles")
local ruEnv, ruAddon = fixtures.loadStatsPro("ruRU", {
    forever = true, unitGUID = function() return "Player-RussianPopupFixture" end,
})
ruEnv.__fireEvent("PLAYER_ENTERING_WORLD")
check(ruAddon.wipeRuntime.Request(), "localized Forever wipe confirmation opens")
local ruWipe = ruEnv.__lastStaticPopup
check(ruWipe.renderedText:find("персонаж", 1, true)
    and not ruWipe.renderedText:find("специализа", 1, true),
    "Russian Forever confirmation names characters correctly")
ruEnv.__cancelStaticPopup()
check(ruAddon.wipeRuntime.pending == nil and not ruEnv.__lastStaticPopup,
    "cancelling the localized confirmation releases its pending request")
-- Some beta clients expose item level; both capability states must fit Gear.
local function controlPosition(control)
    local _, shortX, shortY, x, y = control:GetPoint()
    return x or shortX, y or shortY
end
for _, available in ipairs({ false, true }) do
    local gearEnv, gearAddon = fixtures.loadStatsPro("enUS", {
        forever = true,
        foreverAPIs = { GetAverageItemLevel = available and function() return 5, 4 end or false },
    })
    gearEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    gearAddon:OpenConfigMenu()
    gearEnv.StatsProConfigFrame.SwitchToTab(1)
    local dur = gearEnv.StatsProDurabilityCheck
    local durX, durY = controlPosition(dur)
    local repairX, repairY = controlPosition(gearEnv.StatsProRepairCostCheck)
    local item = gearEnv.StatsProItemLevelCheck
    if available then
        check(item ~= nil, "supported item level control exists")
        local itemX, itemY = controlPosition(item)
        check(durY == itemY and durX >= itemX + item:GetWidth(),
            "item level and durability occupy separate Gear columns")
    else
        check(item == nil, "unsupported item level control absent")
        check(durX == repairX, "durability occupies left column without item level")
    end
    check(repairY < durY, "repair checkbox follows complete Gear row")
end
do
    local phase, visited = "pending", {}
    local repairEnv, repairAddon, repairTest = fixtures.loadStatsPro("enUS", {
        forever = true, unitGUID = function() return "Player-RepairForever" end,
        statsProDB = { showRepairCost = true, showDurability = true },
        getInventoryItemDurability = function(slot)
            if slot == 1 or slot == 18 then return phase == "repaired" and 100 or 50, 100 end
        end,
        getTooltipInventoryItem = function(unit, slot)
            assert(unit == "player")
            visited[slot] = true
            if slot == 1 then return { repairCost = 123, sellPrice = 90000 } end
            if slot == 18 then
                if phase == "pending" then return { sellPrice = 80000 } end
                return { repairCost = 456, sellPrice = 80000 }
            end
        end,
    })
    repairEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    repairTest.cacheSettings()
    check(repairAddon:RunUpdateStatsSafe(), "Forever repair initial update")
    check(visited[1] and visited[18], "repair inspects damaged ranged slot")
    check(repairTest.durabilityState().repairCost == nil and not repairTest.durabilityState().repairCostComplete,
        "partial repair cost stays unknown")
    check(repairTest.durabilityState().repairRetryAttempt == 1, "missing repair cost gets bounded retry")
    check(repairTest.buildRenderBlocks()[7].repairStr == "—", "incomplete repair row shows a dash instead of partial sum")
    phase = "ready"
    check(repairEnv.__flushNextTimer(1), "repair retry timer runs")
    check(repairAddon:RunUpdateStatsSafe(), "repair retry update")
    check(repairTest.durabilityState().repairCostComplete and repairTest.durabilityState().repairCost == 579,
        "repair sums repairCost, not sellPrice")
    check(repairTest.buildRenderBlocks()[7].repairStr ~= "" and repairTest.buildRenderBlocks()[7].repairStr ~= "—",
        "known nonzero repair row renders money")
    phase, visited = "repaired", {}
    repairEnv.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    check(repairTest.durabilityState().dirty, "repair event invalidates equipped cost")
    check(repairAddon:RunUpdateStatsSafe(), "post-repair update")
    check(repairTest.durabilityState().repairCostComplete and repairTest.durabilityState().repairCost == 0,
        "fully repaired cost is zero")
    check(repairTest.durabilityState().durabilityValue == 100, "repair restores durability")
    check(repairTest.buildRenderBlocks()[7].repairStr == "", "fully repaired gear hides the zero-cost row")
    check(not next(visited), "fully repaired gear needs no repair tooltips")
end
do
    local rangedReady = false
    local gearEnv, gearAddon, gearTest = fixtures.loadStatsPro("enUS", {
        forever = true, unitGUID = function() return "Player-RangedHydrationForever" end,
        statsProDB = { showRepairCost = true, showDurability = true },
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 80, 100 end
            if slot == 18 and rangedReady then return 20, 100 end
        end,
        getTooltipInventoryItem = function(_, slot)
            return { repairCost = slot == 18 and 200 or 100 }
        end,
    })
    -- Jewelry's cached nil/nil durability is complete; the same shape for an
    -- uncached ranged weapon must keep the aggregate unknown until hydration.
    gearEnv.GetInventoryItemID = function(_, slot)
        if slot == 2 then return 1002 end
        if slot == 18 then return 1018 end
    end
    gearEnv.C_Item = gearEnv.C_Item or {}
    gearEnv.C_Item.IsItemDataCachedByID = function(itemID)
        return itemID ~= 1018 or rangedReady
    end
    local money = gearEnv.GetCoinTextureString
    gearEnv.GetCoinTextureString = nil
    gearEnv.C_CurrencyInfo = { GetCoinTextureString = money }
    gearEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    check(gearAddon:RunUpdateStatsSafe(), "Forever ranged hydration initial update")
    local pending = gearTest.durabilityState()
    check(not pending.durabilityComplete and not pending.repairCostComplete,
        "uncached ranged weapon prevents partial durability and repair totals")
    check(gearTest.buildRenderBlocks()[7].repairStr == "—", "uncached ranged repair is unknown")
    check(not pending.dirty, "initial hydration scan coalesces work")
    gearEnv.__fireEvent("ITEM_DATA_LOAD_RESULT", 1002, true)
    check(not gearTest.durabilityState().dirty, "cached jewelry callback does not invalidate ranged hydration")
    rangedReady = true
    gearEnv.__fireEvent("ITEM_DATA_LOAD_RESULT", 1018, true)
    check(gearTest.durabilityState().dirty, "matching ranged item load invalidates cached aggregate")
    check(gearAddon:RunUpdateStatsSafe(), "Forever ranged hydration recovery update")
    local ready = gearTest.durabilityState()
    check(ready.durabilityComplete and ready.durabilityValue == 50,
        "hydrated ranged weapon contributes while cached nil jewelry remains complete")
    check(ready.repairCostComplete and ready.repairCost == 300,
        "hydrated ranged repair totals include both damaged durable slots")
    check(gearTest.buildRenderBlocks()[7].repairStr == "coin:300:14",
        "Forever ranged gear renders through namespaced money API without legacy global")
    check(gearEnv.StatsProFrame:IsShown(), "Forever HUD remains shown after hydration and money formatting")
end

do
    local paletteEnv, paletteAddon, paletteTest = fixtures.loadStatsPro("enUS", {
        forever = true, unitGUID = function() return "Player-ForeverPalette" end,
    })
    paletteEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local function CustomPalette()
        local active = paletteTest.profileState().settings
        active.labelStyle = "full"
        active.showOffensive, active.showDefensive, active.showTertiary = true, true, true
        active.hideZeroOffensive, active.hideZeroDefensive, active.hideZeroTertiary = false, false, false
        for _, rows in pairs(paletteAddon.forever.rows) do
            for _, row in ipairs(rows) do active[row.showKey] = true end
        end
        for key in pairs(paletteAddon.forever.colorDefaults) do
            active.colors[key] = { r = .13, g = .27, b = .41 }
        end
        paletteTest.cacheSettings()
        return active, active.colors
    end
    local active, customColors = CustomPalette()
    local originalRoot = paletteEnv.StatsProDB
    check(paletteTest.appearancePresets.startPreview("monochrome"), "Forever monochrome preview starts")
    for _, block in ipairs(paletteTest.buildRenderBlocks()) do
        for _, label in ipairs(block.labels) do
            local red, green, blue = label:match("^|cff(%x%x)(%x%x)(%x%x)")
            check(red and red == green and red == blue, "actual Forever monochrome HUD labels are grayscale")
        end
    end
    check(paletteTest.appearancePresets.cancelPreview(), "Forever monochrome preview cancels")
    check(paletteEnv.StatsProDB == originalRoot and paletteTest.profileState().settings == active
        and active.colors == customColors, "cancel preserves exact custom profile palette identities")
    for key in pairs(paletteAddon.forever.colorDefaults) do
        local color = active.colors[key]
        check(color.r == .13 and color.g == .27 and color.b == .41,
            "cancel restores custom Forever color " .. key)
    end
    local groupOrder = { "character", "offensive", "utility", "defensive" }
    for _, id in ipairs(paletteTest.appearancePresets.order()) do
        CustomPalette()
        check(paletteTest.appearancePresets.startPreview(id), "Forever palette previews " .. id)
        check(paletteTest.appearancePresets.applyPreview(), "Forever palette applies " .. id)
        local applied = paletteTest.profileState().settings
        check(paletteTest.appearancePresets.currentID() == id, "Forever palette is recognized " .. id)
        if id == "default" then
            local expected = {
                foreverStrength = "ff625c", foreverAgility = "65ff6a", stamina = "ffe05a",
                foreverIntellect = "53c5ff", foreverSpirit = "d095ff", crit = "ff4d94",
                foreverAttackPower = "ff973f", foreverHealing = "42f5b3", foreverRegen = "729bff",
            }
            for key, hex in pairs(expected) do
                local c = applied.colors[key]
                check(string.format("%02x%02x%02x", math.floor(c.r * 255 + .5),
                    math.floor(c.g * 255 + .5), math.floor(c.b * 255 + .5)) == hex,
                    "bright Default swatch matches " .. key)
            end
            check(applied.matchValueColorToStat and applied.textOutlineStyle == "outline",
                "Default uses matching bright numbers and an outline")
        end
        local stamina, agility = applied.colors.stamina, applied.colors.foreverAgility
        if id ~= "monochrome" then
            check(stamina.r > stamina.g and stamina.g > stamina.b and agility.g > agility.r,
                id .. " distinguishes amber Stamina from green Agility")
            local colors = applied.colors
            check(colors.foreverRegen.b > colors.foreverRegen.g and colors.foreverHealing.g > colors.foreverHealing.b,
                id .. " distinguishes blue mana and green health")
            for _, pair in ipairs({ { "foreverAttackPower", "speed" }, { "foreverFire", "crit" },
                    { "foreverDefense", "dodge" }, { "foreverResistanceFire", "parry" },
                    { "foreverStrength", "stamina" }, { "foreverStrength", "foreverIntellect" } }) do
                local first, second = colors[pair[1]], colors[pair[2]]
                check(math.max(math.abs(first.r - second.r), math.abs(first.g - second.g),
                    math.abs(first.b - second.b)) >= .15, id .. " separates " .. pair[1] .. " and " .. pair[2])
            end
        end
        local blocks = paletteTest.buildRenderBlocks()
        for key in pairs(paletteAddon.forever.colorDefaults) do
            local color = applied.colors[key]
            check(color ~= nil, id .. " has explicit Forever color " .. key)
            if id == "monochrome" then
                check(color.r == color.g and color.g == color.b, "monochrome palette stays gray " .. key)
            elseif id == "high-contrast" then
                check(math.max(color.r, color.g, color.b) == 1, "high-contrast palette stays bright " .. key)
            end
        end
        for index, group in ipairs(groupOrder) do
            for rowIndex, row in ipairs(paletteAddon.forever.rows[group]) do
                local color = applied.colors[row.colorKey]
                local expected = string.format("|cff%02x%02x%02x", math.floor(color.r * 255 + .5),
                    math.floor(color.g * 255 + .5), math.floor(color.b * 255 + .5))
                check(blocks[index].labels[rowIndex]:sub(1, 10) == expected,
                    id .. " actual HUD renders palette for " .. row.key)
            end
        end
    end
    for _, definition in pairs(retailTest.appearancePresets.definitions()) do
        for key in pairs(paletteAddon.forever.colorDefaults) do
            check(definition.colors[key] == nil, "Retail palette excludes Forever color " .. key)
        end
    end
    check(paletteAddon:RunUpdateStatsSafe(), "Forever renders its full stat catalog")
    local tooltipState = paletteTest.mainPanelTooltipState()
    check(tooltipState.overlayCount > 0 and tooltipState.lastTargetRows[1].key == "Strength"
        and tooltipState.lastTargetRows[1].target == nil,
        "Forever renders row tooltips independently of Archon comparison data")
    paletteTest.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    local tooltip = paletteEnv.StatsProTargetTooltip
    check(not tooltip:IsShown(), "a Forever row without confirmed details has no tooltip")
    paletteTest.fireMainPanelTooltipOverlayForSmoke(1, "OnLeave")
    check(not tooltip:IsShown(), "Forever hover closes when the pointer leaves")
end
for _, shape in ipairs({ "old default", "previous default", "custom", "manually changed" }) do
    local function load(saved)
        return fixtures.loadStatsPro("enUS", {
            forever = true, statsProDB = saved, unitGUID = function() return "Player-ForeverStaminaColor" end,
        })
    end
    local currentEnv, _, current = load()
    currentEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local original = current.profileState().settings
    original.appearancePresetID = shape == "custom" and "custom" or "default"
    local red = shape == "manually changed" and .15 or .5
    original.colors.stamina = { r = red, g = 1, b = .5 }
    local regenRed = shape == "manually changed" and .25 or .35
    original.colors.foreverRegen = { r = regenRed, g = .9, b = .85 }
    if shape == "previous default" then
        original.colors.stamina = { r = 1, g = .74, b = .36 }
        original.colors.foreverRegen = { r = .40, g = .64, b = 1 }
    end
    local reloadEnv, _, reloaded = load(currentEnv.StatsProDB)
    reloadEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local upgraded = reloaded.profileState().settings.colors.stamina
    local useBright = shape == "old default" or shape == "previous default"
    check(upgraded.r == (useBright and 1 or red), "reload respects the " .. shape .. " Stamina swatch")
    local regen = reloaded.profileState().settings.colors.foreverRegen
    check(regen.r == (useBright and 114/255 or regenRed), "reload respects the " .. shape .. " mana swatch")
    if useBright then
        check(upgraded.g == 224/255 and upgraded.b == 90/255 and reloaded.appearancePresets.currentID() == "default",
            "the upgraded swatch still matches the Default preset")
    end
end
do
    local oldDefaultSwatches = {
        crit = { r = 1, g = 0, b = 0 },
        stamina = { r = .5, g = 1, b = .5 },
        foreverStrength = { r = 1, g = .35, b = .3 },
        foreverAgility = { r = .35, g = 1, b = .45 },
        foreverIntellect = { r = .35, g = .7, b = 1 },
        foreverSpirit = { r = .8, g = .55, b = 1 },
        foreverDefense = { r = .65, g = .8, b = 1 },
        foreverAttackPower = { r = 1, g = .55, b = .2 },
        foreverRegen = { r = .35, g = .9, b = .85 },
        foreverHealing = { r = .35, g = 1, b = .6 },
        foreverFire = { r = 1, g = .4, b = .2 },
        foreverResistanceFire = { r = 1, g = .4, b = .2 },
    }
    local function load(saved)
        local env, _, test = fixtures.loadStatsPro("enUS", {
            forever = true, statsProDB = saved,
            unitGUID = function() return "Player-ForeverCustomPalette" end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        return env, test
    end
    for _, manualColor in ipairs({ false, true }) do
        local saved, test = load()
        local settings = test.profileState().settings
        for key, color in pairs(oldDefaultSwatches) do settings.colors[key] = color end
        settings.fontSize = 17
        test.appearancePresets.markCustom(settings)
        if manualColor then settings.colors.foreverAgility = { r = .29, g = .76, b = .5 } end
        local _, reloaded = load(saved.StatsProDB)
        local result = reloaded.profileState().settings
        check(result.fontSize == 17 and result.appearancePresetID == "custom",
            "a color refresh keeps the custom appearance and font size")
        check(result.colors.stamina.g == (manualColor and 1 or 224/255)
            and result.colors.foreverAgility.r == (manualColor and .29 or 101/255),
            "only an exact legacy palette can be upgraded for a custom appearance")
    end
end
do
    local combatNow = false
    local firstAP, secondAP, protectedMultiplier = {}, {}, {}
    local currentAP = firstAP
    local conversionActive = false
    local apEnv, apAddon, apTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ForeverProtectedAP" end,
        inCombatLockdown = function() return combatNow end,
        issecretvalue = function(value)
            return rawequal(value, firstAP) or rawequal(value, secondAP)
                or rawequal(value, protectedMultiplier)
        end,
        roundToNearestString = function(value)
            if rawequal(value, firstAP) then return "79" end
            if rawequal(value, secondAP) then return "95" end
            error("unexpected AP passed to native formatter")
        end,
        foreverAPIs = {
            UnitAttackPower = function()
                if combatNow then return currentAP, currentAP, currentAP end
                return 27, 52, 0
            end,
            GetOverrideAPBySpellPower = function() return combatNow and protectedMultiplier or 0 end,
            HasSPEffectsAttackPower = function() return conversionActive end,
            PlayerEffectiveAttackPower = function()
                return 207, 43, 128, combatNow and currentAP or 79, 0
            end,
        },
    })
    apEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local apSettings = apTest.profileState().settings
    apSettings.showOffensive, apSettings.showAttackPower = true, true
    apSettings.hideZeroOffensive, apSettings.splitOffensive = true, true
    apTest.cacheSettings()
    check(hasStat(apTest.buildRenderBlocks()[2], "Attack Power", "79"),
        "clean AP establishes the character-sheet comparison")
    combatNow = true
    apEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    check(hasStat(apTest.buildRenderBlocks()[2], "Attack Power", "79"),
        "first protected AP is rendered without an approximation marker")
    currentAP = secondAP
    for _, locale in ipairs({ "enUS", "enGB", "deDE", "esES", "esMX", "frFR",
        "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }) do
        apEnv.StatsProDB.account.forceLocale = locale
        for _, style in ipairs({ "full", "short", "hidden" }) do
            apSettings.labelStyle = style
            apTest.cacheSettings()
            local function verifyAP(expected)
                local rendered = apTest.buildRenderBlocks()
                for _, mode in ipairs({ "flat", "sectioned", "split" }) do
                    local main, side = apTest.routeRenderBlocks(rendered, mode, { splitOffensive = true }, style)
                    local bucket = mode == "split" and side or main
                    local found = false
                    for index, value in ipairs(bucket.values) do
                        if stripColor(bucket.ratings[index] .. value) == expected then found = true end
                    end
                    check(found, locale .. " " .. style .. " " .. mode .. " renders AP " .. expected)
                end
            end
            combatNow = false
            verifyAP("79")
            combatNow = true
            verifyAP("95")
            conversionActive = true
            verifyAP("79")
            conversionActive = false
            verifyAP("79")
        end
    end
    check(apAddon:RunUpdateStatsSafe(), "native AP display values flow through the real HUD update")

    apEnv.StatsProDB.account.forceLocale = "enUS"
    apSettings.labelStyle = "full"
    apSettings.hideZeroOffensive = false
    apTest.cacheSettings()
    conversionActive = true
    check(hasStat(apTest.buildRenderBlocks()[2], "Attack Power", "79"),
        "active conversion uses the last validated pre-combat total")
    conversionActive = false
    apEnv.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    check(hasStat(apTest.buildRenderBlocks()[2], "Attack Power", "79"),
        "combat equipment change discards AP parity but keeps the last clean number")
    combatNow = false
    apEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    check(hasStat(apTest.buildRenderBlocks()[2], "Attack Power", "79"),
        "the next clean equipment sample recovers AP")
end
do
    local stat = 130
    local secretStat = {}
    local hoverEnv, hoverAddon, hoverTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ForeverTooltip" end,
        issecretvalue = function(value) return value == secretStat end,
        roundToNearestString = function(value) return value == secretStat and "131" or tostring(value) end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 90, 100 end end,
        getTooltipInventoryItem = function() return { repairCost = 12345 } end,
        foreverAPIs = {
            UnitStat = function() return 0, stat, 0, 0 end,
        },
    })
    hoverEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = hoverTest.profileState().settings
    for _, group in pairs(hoverAddon.forever.rows) do
        for _, row in ipairs(group) do settings[row.showKey] = false end
    end
    settings.showStrength, settings.showDurability, settings.showRepairCost = true, false, true
    settings.isLocked, settings.showItemLevel = false, false
    settings.fontSize = 24
    settings.displayMode = "sectioned"
    hoverTest.cacheSettings()
    check(hoverAddon:RunUpdateStatsSafe(), "Forever sectional hover updates")
    local info = hoverTest.mainPanelTooltipState()
    check(not info.firstShown and info.secondShown and info.lastTargetRows[1] == false,
        "section header has no overlay and stat keeps its visual index")
    local frame = hoverEnv.StatsProFrame
    frame.GetRight = function() return 990 end
    frame.GetEffectiveScale = function() return 1 end
    hoverEnv.UIParent.GetEffectiveScale = function() return 1 end
    hoverEnv.UIParent:SetWidth(1000)
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnEnter")
    local tooltip = hoverEnv.StatsProTargetTooltip
    check(tooltip and not tooltip:IsShown(), "the header alone does not open a tooltip")
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnLeave")
    local reads, expanded = 0, false
    hoverAddon.forever.BuildAttackPowerTooltip = function(meta, add)
        if meta.key ~= "Strength" then return end
        add("Attack Power", tostring(meta.value * 2))
        if expanded then
            reads = reads + 1
            add("Per point", "2", "rate")
            add(string.rep("Long translated label ", 10), "260")
        end
    end
    check(hoverAddon:RunUpdateStatsSafe() and not tooltip:IsShown(),
        "new details do not reopen a tooltip after the pointer leaves")
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnEnter")
    check(tooltip and tooltip:IsShown() and tooltip.lines[1].left == "Strength",
        "actual row opens its own tooltip")
    local point, relativeTo, relativePoint = tooltip:GetPoint()
    check(point == "TOPRIGHT" and relativeTo == tooltip:GetOwner() and relativePoint == "TOPLEFT",
        "tooltip opens inward beside the hovered row near the right edge")
    check(#tooltip.lines == 2 and tooltip.lines[1].right:find("130", 1, true)
        and tooltip.backdropColor.a == 1 and tooltip.statDivider:IsShown()
        and tooltip.regions[1].leftText.justifyH == "LEFT"
        and tooltip.regions[1].rightText.justifyH == "RIGHT",
        "confirmed details preserve the card layout")
    local layouts = 0
    local oldLayout = tooltip.Layout
    tooltip.Layout = function(self)
        layouts = layouts + 1
        return oldLayout(self)
    end
    tooltip.layoutReusable = true
    check(hoverAddon:RunUpdateStatsSafe() and layouts == 0, "identical clean hover reuses its layout")
    hoverEnv.__fireEvent("UI_SCALE_CHANGED")
    check(hoverAddon:RunUpdateStatsSafe() and layouts == 1, "scale event invalidates the same hover layout")
    expanded = true
    check(hoverAddon:RunUpdateStatsSafe() and reads == 1, "only the hovered row calculates details")
    local totalLabel, rateLabel, nextLabel = tooltip.regions[2].leftText,
        tooltip.regions[3].leftText, tooltip.regions[4].leftText
    local _, _, _, totalX, totalY = totalLabel:GetPoint()
    local _, _, _, rateX, rateY = rateLabel:GetPoint()
    local _, _, _, _, nextY = nextLabel:GetPoint()
    check(#tooltip.lines == 4 and tooltip.statDivider:IsShown()
        and tooltip.lines[2].left == "Attack Power" and tooltip.lines[2].right == "260"
        and tooltip.lines[3].left == "Per point" and tooltip.lines[3].right == "2",
        "the confirmed contribution follows the header immediately with its per-point rate")
    check(rateX > totalX and totalY - rateY - totalLabel:GetHeight() < rateY - nextY - rateLabel:GetHeight(),
        "the indented rate is grouped more tightly with its contribution than with the next row")
    local last = tooltip.regions[#tooltip.lines]
    check(last.leftText.wordWrap and last.leftText:GetWidth() <= 224
        and last.leftText:GetHeight() > totalLabel:GetHeight(),
        "long detail captions wrap inside a bounded column")
    stat = secretStat
    check(hoverAddon:RunUpdateStatsSafe() and reads == 1 and not tooltip:IsShown(),
        "losing the only confirmed detail hides the tooltip")
    info = hoverTest.mainPanelTooltipState()
    check(info.lastTargetRows[2].state == "secret" and info.lastTargetRows[2].value == nil,
        "protected raw input never enters tooltip metadata")
    stat = 130
    check(hoverAddon:RunUpdateStatsSafe() and reads == 2 and tooltip:IsShown(),
        "the same hover recovers when the contribution becomes available again")
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnDragStart")
    check(not tooltip:IsShown() and hoverTest.panelTooltipState("main").wasDragging,
        "starting a drag closes the tooltip")
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnDragStop")
    hoverEnv.__flushTimers()
    check(hoverAddon:RunUpdateStatsSafe() and reads == 2 and not tooltip:IsShown(),
        "ending a drag does not reopen a retired hover")
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnEnter")
    hoverAddon.statTooltips.ShowDetails(tooltip:GetOwner(),
        { key = "Strength", label = "Strength", state = "stale", display = "130" })
    check(#tooltip.lines == 2 and tooltip.lines[2].left == "Last reliable reading",
        "stale totals retain their status note")

    settings.showStrength, settings.showAgility = false, true
    settings.displayMode, settings.splitRepairCost = "split", true
    hoverTest.cacheSettings()
    check(hoverAddon:RunUpdateStatsSafe() and not tooltip:IsShown(),
        "layout and semantic row changes retire an open tooltip")
    check(hoverEnv.StatsProDefensiveFrame:IsShown() and not hoverTest.panelTooltipState("side").shown[1],
        "a repair-only panel keeps its price without a separate hover overlay")
end
do
    local inCombat = false
    local rateEnv, rateAddon, rateTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ForeverMP5Tooltip" end,
        inCombatLockdown = function() return inCombat end,
        foreverAPIs = { GetManaRegen = function() return 7, 1 end },
    })
    rateEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local rateSettings = rateTest.profileState().settings
    for _, group in pairs(rateAddon.forever.rows) do
        for _, row in ipairs(group) do rateSettings[row.showKey] = false end
    end
    rateSettings.showTertiary, rateSettings.showManaRegenMP5 = true, true
    rateSettings.showItemLevel, rateSettings.showDurability, rateSettings.showRepairCost = false, false, false
    rateSettings.displayMode = "flat"
    rateTest.cacheSettings()
    check(rateAddon:RunUpdateStatsSafe(), "single adaptive MP5 draws before combat")
    rateTest.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    local tooltip = rateEnv.StatsProTargetTooltip
    local owner = tooltip and tooltip:GetOwner()
    check(tooltip:IsShown() and tooltip.lines[1].right:find("35.00", 1, true),
        "hovering the adaptive MP5 starts with the resting rate")
    check(#tooltip.lines == 3 and tooltip.lines[2].left == "Normal"
        and tooltip.lines[2].right == "35.00" and tooltip.lines[2].style == "active"
        and tooltip.lines[3].left == "While casting" and tooltip.lines[3].right == "5.00"
        and not tooltip.lines[3].style, "adaptive MP5 compares a single clean pair")
    inCombat = true
    rateEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    check(rateAddon:RunUpdateStatsSafe() and tooltip:IsShown() and tooltip:GetOwner() == owner
        and tooltip.lines[1].right:find("5.00", 1, true) and not tooltip.lines[1].right:find("35.00", 1, true),
        "the same hover stays open and updates to the casting rate")
    check(tooltip.lines[3].style == "active" and not tooltip.lines[2].style,
        "the highlighted rate tracks combat")
    inCombat = false
    rateEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    check(rateAddon:RunUpdateStatsSafe() and tooltip:IsShown() and tooltip:GetOwner() == owner
        and tooltip.lines[1].right:find("35.00", 1, true),
        "the same hover restores the resting rate after combat")
    local reads = 0
    rateEnv.GetHealthRegen = function() reads = reads + 1 return 8, 3 end
    rateSettings.showManaRegenMP5, rateSettings.showHealthRegenHP5 = false, true
    rateTest.cacheSettings()
    check(rateAddon:RunUpdateStatsSafe(), "HP5 draws before combat")
    rateTest.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    check(reads == 1 and tooltip.lines[2].style == "active" and tooltip.lines[2].right == "40.00"
        and tooltip.lines[3].right == "15.00" and tooltip.lines[3].left == "In combat",
        "HP5 hover uses the same pair without a second API call")
    inCombat = true
    rateEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    check(rateAddon:RunUpdateStatsSafe() and tooltip.lines[3].style == "active"
        and tooltip.lines[1].right:find("15.00", 1, true), "HP5 highlights the current combat rate")
end
do
    local inCombat, restrictedResting = false, false
    local protectedCasting, protectedResting = {}, {}
    local rateEnv, rateAddon, rateTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        unitGUID = function() return "Player-ForeverMP5FallbackLabel" end,
        inCombatLockdown = function() return inCombat end,
        issecretvalue = function(value) return rawequal(value, protectedCasting)
            or rawequal(value, protectedResting) end,
        setFormattedText = function(_, _, value) return value == protectedCasting and "2.00" or "5.00" end,
        foreverAPIs = {
            GetManaRegen = function() return restrictedResting and protectedResting or 5, protectedCasting end,
            AbbreviateNumbers = function() return "2.05" end,
        },
    })
    rateEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local rateSettings = rateTest.profileState().settings
    for _, group in pairs(rateAddon.forever.rows) do
        for _, row in ipairs(group) do rateSettings[row.showKey] = false end
    end
    rateSettings.showTertiary, rateSettings.showManaRegen, rateSettings.showManaRegenMP5 = true, true, true
    rateSettings.showItemLevel, rateSettings.showDurability, rateSettings.showRepairCost = false, false, false
    rateSettings.displayMode, rateSettings.labelStyle = "flat", "full"

    for _, locale in ipairs({ "enUS", "ruRU" }) do
        rateEnv.StatsProDB.account.forceLocale = locale
        rateTest.cacheSettings()
        local function checkRows(label, value)
            local block = rateTest.buildRenderBlocks()[3]
            check(#block.labels == 2 and hasStat(block, rateAddon.forever.Translate("Mana Regen / sec", locale), "5.00"),
                locale .. " resting per-second rate remains enabled")
            check(block.targetRows[2].key == "ManaRegenMP5" and block.targetRows[2].label == label
                and stripColor(block.labels[2]) == rateAddon.forever.Translate(label, locale) .. ":"
                and stripColor(block.ratings[2] .. block.values[2]) == value,
                locale .. " adaptive mana row uses its actual rate and unit")
        end

        check(rateAddon:RunUpdateStatsSafe(), "the adaptive mana row renders before combat")
        checkRows("Mana Regen / 5 sec", "25.00")
        rateTest.fireMainPanelTooltipOverlayForSmoke(2, "OnEnter")
        local tooltip = rateEnv.StatsProTargetTooltip
        inCombat = true
        rateEnv.__fireEvent("PLAYER_REGEN_DISABLED")
        check(rateAddon:RunUpdateStatsSafe(), "the adaptive row keeps a live value when MP5 scaling is unavailable")
        checkRows("Casting Mana Regen / sec", "2.00")
        check(not tooltip:IsShown(), locale .. " the casting rate already appears in the HUD")

        inCombat = false
        rateEnv.__fireEvent("PLAYER_REGEN_ENABLED")
        check(rateAddon:RunUpdateStatsSafe(), "the adaptive mana row renders after combat")
        checkRows("Mana Regen / 5 sec", "25.00")
        check(not tooltip:IsShown(), locale .. " the resting rate already appears in the HUD")
        restrictedResting = true
        check(rateAddon:RunUpdateStatsSafe(), "the resting fallback accepts its live per-second value")
        checkRows("Mana Regen / sec", "5.00")
        check(not tooltip:IsShown(), locale .. " the fallback rate also has no breakdown")
        restrictedResting = false
    end
end
do
    local protectedNumber = {}
    local protectedText = "protected number text"
    local function isProtected(value)
        return rawequal(value, protectedNumber) or value == protectedText
    end
    local function renderText(blocks, key)
        for _, block in ipairs(blocks) do
            if block.splitKey == key then
                return table.concat(block.ratings) .. table.concat(block.values)
            end
        end
        error("expected to find HUD block " .. key)
    end
    for _, flavor in ipairs({ "Retail", "Forever" }) do
        local isForever = flavor == "Forever"
        for _, scenario in ipairs({
            { "empty primary", "", "13", "13%" },
            { "empty fallback", false, "", "?%" },
            { "protected primary", protectedText, "unexpected fallback", protectedText },
            { "protected fallback", false, protectedText, protectedText .. "%" },
        }) do
            local name, primary, fallback, expected = unpack(scenario)
            local fallbackCalls = 0
            local client, subject, view = fixtures.loadStatsPro("enUS", {
                forever = isForever,
                statsProDB = {
                    dbVersion = 9, showDefensive = true, showParry = true,
                    showPercentage = true, showRating = false, hideZeroDefensive = false,
                },
                issecretvalue = isProtected,
                getParryChance = function() return protectedNumber end,
                setFormattedText = function(_, _, value)
                    assert(rawequal(value, protectedNumber))
                    if primary == false then error("native formatter unavailable") end
                    return primary
                end,
                roundToNearestString = function(value)
                    assert(rawequal(value, protectedNumber))
                    fallbackCalls = fallbackCalls + 1
                    return fallback
                end,
            })
            client.__fireEvent("PLAYER_ENTERING_WORLD")
            check(subject:RunUpdateStatsSafe(), flavor .. " " .. name .. " formatting does not abort")
            local text = renderText(view.buildRenderBlocks(), "splitDefensive")
            check(text:find(expected, 1, true) ~= nil, flavor .. " " .. name .. " yields " .. expected)
            check((fallbackCalls == 0) == (name == "protected primary"),
                flavor .. " " .. name .. " observes the native fallback boundary")
        end

        local client, subject, view = fixtures.loadStatsPro("enUS", {
            forever = isForever,
            statsProDB = {
                dbVersion = 9, showTertiary = true, showSpeed = true, showMovementSpeed = true,
                showPercentage = true, showRating = false, hideZeroTertiary = false,
            },
            issecretvalue = isProtected,
            getUnitSpeed = function() return 0, protectedNumber end,
            abbreviateNumbers = function(value)
                if rawequal(value, protectedNumber) then return "" end
                return value == 7 and "100%" or "150%"
            end,
            setFormattedText = function(_, format, value)
                assert(rawequal(value, protectedNumber) and format == "%.1f yd/s")
                return "12.5 yd/s"
            end,
        })
        client.__fireEvent("PLAYER_ENTERING_WORLD")
        check(subject:RunUpdateStatsSafe(), flavor .. " empty scaled movement formatting does not abort")
        check(renderText(view.buildRenderBlocks(), "splitTertiary"):find("12.5 yd/s", 1, true) ~= nil,
            flavor .. " empty scaled movement text uses live yards per second")
    end

    local spellReads = 0
    local client, subject = fixtures.loadStatsPro("enUS", {
        getSpellCritChance = function()
            spellReads = spellReads + 1
            return 2
        end,
    })
    client.MAX_SPELL_SCHOOLS = 10000
    subject.GetBestCritChance()
    check(spellReads == 6, "an overwritten upper bound cannot expand the supported spell school scan")
    spellReads = 0
    client.MAX_SPELL_SCHOOLS = 5
    subject.GetBestCritChance()
    check(spellReads == 4, "a valid smaller school limit still controls the scan")
end
for _, forever in ipairs({ false, true }) do
    local flavor = forever and "Forever" or "Retail"
    local client, _, view = fixtures.loadStatsPro("enUS", {
        forever = forever,
        statsProDB = {},
        testWelcomeEnabled = true,
        uiParentWidth = 390,
        uiParentHeight = 300,
        unitGUID = function() return "Player-Welcome-Viewport" end,
        specID = 73,
    })
    client.__fireEvent("PLAYER_ENTERING_WORLD")
    check(view.hudPresets.maybeShowWelcome(), flavor .. " first-run Quick Setup opens")
    local welcome = client.StatsProQuickSetupWelcome
    local function fits(width, height)
        local scale = welcome:GetScale()
        return welcome:GetWidth() * scale <= width and welcome:GetHeight() * scale <= height
    end
    check(fits(390, 300), flavor .. " first-run Quick Setup fits a narrow viewport")
    local customize = welcome.statsProView.customize
    customize.scripts.OnClick(customize)
    check(welcome.statsProView.details:IsVisible() and fits(390, 300),
        flavor .. " expanded Quick Setup fits a narrow viewport")

    client.UIParent:SetSize(500, 220)
    client.__fireEvent("DISPLAY_SIZE_CHANGED")
    client.__flushTimers(0)
    check(fits(500, 220), flavor .. " visible Quick Setup shrinks with the viewport")

    -- The viewport can settle after the initial display callback.
    client.UIParent:SetSize(500, 190)
    client.__flushTimers(0.1)
    check(fits(500, 190), flavor .. " visible Quick Setup retries using the settled viewport")

    client.UIParent:SetSize(1000, 800)
    client.__fireEvent("UI_SCALE_CHANGED")
    client.__flushTimers(0)
    check(welcome:GetScale() == 1, flavor .. " Quick Setup restores its normal scale")
    check(welcome:IsShown() and not view.hudPresets.state().welcomeSeen,
        flavor .. " responsive resize preserves the active first-run prompt")
end
for _, forever in ipairs({ false, true }) do
    local flavor = forever and "Forever" or "Retail"
    local env, addon = fixtures.loadStatsPro("enUS", { forever = forever })
    local panel = env.CreateFrame("Frame", nil, env.UIParent)
    local anchor = env.CreateFrame("Button", nil, panel)
    local function showTooltip()
        if forever then
            return addon.statTooltips.ShowDetails(anchor,
                { key = "Strength", label = "Strength", state = "stale", display = "130" })
        end
        return addon.archonTargets.ShowTooltip(anchor,
            { statKey = "haste", target = 2000, current = 1000, delta = -1000 })
    end

    env.UIParent:SetSize(190, 100)
    check(showTooltip(), flavor .. " opens the tooltip on a narrow viewport")
    local tooltip = env.StatsProTargetTooltip
    local function fitsViewport()
        return tooltip:GetWidth() * tooltip:GetScale() <= env.UIParent:GetWidth()
            and tooltip:GetHeight() * tooltip:GetScale() <= env.UIParent:GetHeight()
    end
    check(fitsViewport() and tooltip:GetScale() < 1, flavor .. " tooltip fits the narrow viewport")
    env.UIParent:SetSize(1000, 65)
    check(showTooltip() and fitsViewport() and tooltip:GetScale() < 1,
        flavor .. " tooltip fits a short viewport without changing its content")
    env.UIParent:SetSize(1000, 800)
    check(showTooltip() and tooltip:GetScale() == 1, flavor .. " tooltip restores its normal scale")
    if forever then
        panel.GetLeft = function() return 170 end
        panel.GetRight = function() return 250 end
        panel.GetEffectiveScale = function() return 1 end
        env.UIParent.GetEffectiveScale = function() return 1 end
        env.UIParent:SetSize(400, 60)
        check(showTooltip() and tooltip:GetPoint() == "TOPLEFT",
            "Forever finds room on the right using the scaled tooltip width")
        env.UIParent:SetSize(400, 800)
        check(showTooltip() and tooltip:GetPoint() == "TOPRIGHT",
            "Forever moves the restored tooltip to the side with more room")
    end
end
do
    local hidden = {}
    local agility, total, rangedPoints, bonus = 80, 5.45, 28, 1.25
    local lastChannel, changing
    local _, adapter = fixtures.loadStatsPro("enUS", {
        forever = true,
        issecretvalue = function(value) return rawequal(value, hidden) end,
        foreverAPIs = {
            CR_CRIT_MELEE = 9, CR_CRIT_RANGED = 10, CR_CRIT_SPELL = 11,
            UnitStat = function(_, index) return 1, index == 2 and agility or 50 end,
            GetCritChance = function() return 5.4 end,
            GetRangedCritChance = function() return total end,
            GetSpellCritChance = function() return 6 end,
            GetCombatRating = function(cr) return cr == 10 and rangedPoints or 22 end,
            GetCombatRatingBonus = function(cr)
                lastChannel = cr
                if changing then changing() end
                return bonus
            end,
            GetCritChanceFromStat = function() return .02 end,
            GetSpellCritChanceFromStat = function() return .03 end,
        },
    })
    local function crit(key, chance, state)
        local entries = {}
        adapter.forever.BuildStatTooltip({
            key = key, state = state or "clean", value = chance,
        }, function(label, text) entries[label] = text end)
        return entries
    end
    for _, case in ipairs({ { "MeleeCrit", 5.4, 9 }, { "RangedCrit", 5.45, 10 }, { "SpellCrit", 6, 11 } }) do
        local info = crit(case[1], case[2])
        check(lastChannel == case[3] and info["Crit from Rating"] == "1.25%"
            and info["Crit Rating"] == (case[3] == 10 and "28" or "22"), "use the hovered attack's own crit rating")
        if case[3] == 11 then
            check(info.Intellect == "50" and info["Spell Crit from Intellect"] == "3.00%", "spell crit source")
        else
            check(info.Agility == "80" and info["Physical Crit from Agility"] == "2.00%", "physical crit source")
        end
    end
    for locale, labels in pairs(adapter.forever.labels) do
        check(labels["Crit from Rating"] and labels["Crit Rating"], locale .. " crit rating captions")
    end
    bonus = hidden
    local info = crit("RangedCrit", 5.45)
    check(not info["Crit from Rating"] and not info["Crit Rating"] and info.Agility, "isolated secret crit bonus")
    bonus, rangedPoints = 1.25, hidden
    info = crit("RangedCrit", 5.45)
    check(info["Crit from Rating"] == "1.25%" and not info["Crit Rating"], "a readable bonus can stand alone")
    rangedPoints, bonus = 0, 0
    check(not crit("RangedCrit", 5.45)["Crit from Rating"], "empty contribution omitted")
    rangedPoints, bonus = 28, 1.25
    changing = function() total = 6.45 end
    check(next(crit("RangedCrit", 5.45)) == nil, "changed total rejects the entire source breakdown")
    total = 5.45
    changing = function() rangedPoints = 29 end
    info = crit("RangedCrit", 5.45)
    check(not info["Crit Rating"] and not info["Crit from Rating"], "changed rating rejects the old contribution")
    changing, agility = nil, hidden
    info = crit("RangedCrit", 5.45)
    check(not info.Agility and not info["Physical Crit from Agility"] and info["Crit Rating"],
        "a hidden attribute cannot leak through the rating detail")
    check(next(crit("RangedCrit", 5.45, "stale")) == nil, "no live breakdown for a stale crit total")
end

do
    local hidden, held = {}, false
    local ratings = { 600, 1100, 1000, 801 }
    local client, product = fixtures.loadStatsPro("enUS", {
        unitGUID = function() return "Player-Reference" end,
        specIndex = 1, specID = 64, specName = "Frost", unitClassToken = "MAGE",
        getCombatRating = function(cr) return ratings[cr] end,
        issecretvalue = function(value) return rawequal(value, hidden) end,
    })
    client.IsShiftKeyDown = function() return held end
    client.__fireEvent("PLAYER_ENTERING_WORLD")
    local targets = product.archonTargets
    local data = { crit = 800, haste = 1000, mastery = 1000, versatility = 700 }
    local meta = targets.BuildMeta("haste", 1100, client.CR_HASTE_MELEE, 21, nil, nil, nil, nil, {
        resolved = true, snapshot = { targets = data }, snapshotRoot = { capturedAt = "2026-11-11" },
        classToken = "MAGE", specKey = "frost", snapshotKey = "mythicPlusCurrent",
    })
    local tip = targets.GetTooltip()
    local function draw()
        check(targets.ShowTooltip(client.UIParent, meta), "render Archon comparison")
    end
    local function find(label)
        for i, line in ipairs(tip.lines) do if line.left == label then return tip.regions[i] end end
    end
    local function noBars()
        for _, row in ipairs(tip.regions) do
            if (row.currentBar and row.currentBar:IsShown()) or (row.referenceBar and row.referenceBar:IsShown()) then
                return false
            end
        end
        return true
    end
    draw()
    check(tip.subject and tip.subject:GetText() == "Haste" and tip.source:GetText():find("Frost", 1, true),
        "stat and matching specialization identify the reference")
    local ref, own = find("Reference:").referenceBar, find("Current:").currentBar
    check(ref:IsShown() and own:IsShown() and math.abs(ref:GetWidth() / own:GetWidth() - 10/11) < 1e-6,
        "an above-reference rating extends past the comparison without clamping")
    local lines = tip.lines
    draw()
    check(tip.lines == lines and find("Reference:").referenceBar == ref, "same readings reuse measured rows and bars")
    held = true
    draw()
    check(find("Crit").currentBar and math.abs(find("Crit").currentBar:GetWidth() / find("Haste").referenceBar:GetWidth()
        - .6) < 1e-6, "all overview pairs share a single scale")
    local height = tip:GetHeight()
    ratings[1] = 0
    draw()
    check(not find("Crit").currentBar:IsShown() and find("Crit").referenceBar:IsShown(), "zero has no false visible bar")
    check(tip:GetHeight() == height, "a zero rating reserves its place without shifting the other three")
    for _, invalid in ipairs({ -5, math.huge, 0/0, hidden }) do
        ratings[1] = invalid
        draw()
        check(not find("Crit") and find("Current:"), "an invalid sibling cannot scale the overview")
    end
    held = false
    meta.comparisonState = "lastKnown"
    draw()
    check(noBars() and find("Current:"), "a cached comparison keeps numbers but no live graph")
    meta.comparisonState, meta.specKey = "exact", "fire"
    meta.currentPctDisplay = hidden
    draw()
    check(noBars() and not tip.source:GetText():find("Frost", 1, true), "restricted percentage and mismatched specialization")
    meta.currentPctDisplay, meta.current, meta.delta = nil, -1, -1001
    draw()
    check(noBars() and not find("Current:"), "negative current rating cannot draw a negative length")
    meta.current, meta.delta = 1100, 100
    draw()
    height = tip:GetHeight()
    meta.current, meta.delta = 0, -1000
    draw()
    check(tip:GetHeight() == height, "the current bar retains its space at zero")
    check(not own:IsShown() and ref:IsShown(), "zero is still a valid reading")
    meta.current, meta.delta, meta.target = 900, 900, 0
    draw()
    check(noBars(), "zero reference produces no ratio")
    meta.target, meta.current, meta.comparisonState = 1000, hidden, "targetOnly"
    draw()
    check(noBars(), "restricted reading clears the graph")
    local panel = client.CreateFrame("Frame", nil, client.UIParent)
    local hover = client.CreateFrame("Button", nil, panel)
    check(product.statTooltips.ShowDetails(hover, {
        key = "Durability", label = "Durability", state = "clean", display = "90%", detail = { worst = 85 },
    }) and not tip.source:IsShown() and not tip.subject:IsShown() and noBars(), "gear never inherits the Archon header")
end
-- A temporary resistance buff changes the live panel height. The mock records
-- anchors, so project the physical top from GetPoint rather than mocking GetTop.
do
    local schools = { Holy = 1, Fire = 2, Nature = 3, Frost = 4, Shadow = 5, Arcane = 6 }
    local function fraction(point)
        return point:find("TOP") and 0 or point:find("BOTTOM") and 1 or .5
    end
    for _, mode in ipairs({ "flat", "sectioned", "split", "grid", "horizontal" }) do
        for _, anchor in ipairs({ "CENTER", "BOTTOM" }) do
            local buff = 0
            local buffProfile = {
                dbVersion = 9, displayMode = mode, scale = 1.5, fontSize = 14,
                point = anchor, relativePoint = "CENTER", yOfs = -50,
                defensive_point = anchor, defensive_relativePoint = "CENTER", defensive_yOfs = -50,
                splitDefensive = true, splitCharacter = false, hideZeroDefensive = true,
            }
            for id in pairs(addon.hudLayout.ids) do buffProfile[id] = false end
            buffProfile.showAgility, buffProfile.showArmor, buffProfile.showDefensive = true, true, true
            for name in pairs(schools) do buffProfile["show" .. name .. "Resistance"] = true end
            local client, _, view = fixtures.loadStatsPro("enUS", {
                forever = true, statsProDB = buffProfile, unitClassToken = "HUNTER",
                foreverAPIs = {
                    UnitStat = function() return 20, 30 end,
                    UnitArmor = function() return 60, 100 end,
                    Enum = { Damageclass = schools },
                    UnitResistance = function(_, school) return 0, 0, school == schools.Holy and 0 or buff, 0 end,
                },
            })
            client.__fireEvent("PLAYER_ENTERING_WORLD")
            local panel = mode == "split" and client.StatsProDefensiveFrame or client.StatsProFrame
            local name = mode .. " " .. anchor .. " resistance buff"
            tickHUD(client, 1)
            local initial, height = panel:GetHeight(), client.UIParent:GetHeight()
            local expected = height / 2 + (initial * fraction(anchor) - 50) * 1.5
            local function stable(phase)
                local point, parent, relative, _, y = panel:GetPoint()
                local top = height * (1 - fraction(relative)) + (y + panel:GetHeight() * fraction(point)) * panel:GetScale()
                check(panel:IsShown() and parent == client.UIParent and math.abs(top - expected) < 1e-6,
                    name .. " " .. phase .. " expected top " .. expected .. ", got " .. top)
            end
            stable("initial")
            for cycle = 1, 2 do
                buff = 40
                tickHUD(client, 1)
                local expanded = panel:GetHeight()
                local _, rows = table.concat(view.buildRenderBlocks()[4].labels):gsub("Resistance", "")
                check(rows == 5 and expanded > initial, name .. " adds five rows")
                stable("gain " .. cycle)
                buff = 0
                tickHUD(client, 1)
                check(panel:GetHeight() == expanded, name .. " retains one unconfirmed zero")
                stable("first zero")
                tickHUD(client, 1)
                check(panel:GetHeight() == initial, name .. " shrinks after two confirmed samples")
                stable("expiry " .. cycle)
            end
        end
    end
end
print("StatsPro Forever HUD integration: PASS (" .. count .. " checks)")
