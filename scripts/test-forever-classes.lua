-- Run the actual shared HUD/profile services for every supported Forever class.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local checks = 0
local function check(value, label)
    checks = checks + 1
    assert(value, label)
end
local function checkMovementSpeed(utility, expected, context)
    for index, label in ipairs(utility.labels) do
        if label:find("Movement Speed", 1, true) then
            local value = (utility.ratings[index] .. utility.values[index]):gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
            check(value == expected, context .. " displays " .. expected .. ", got " .. value)
            return
        end
    end
    check(false, context .. " shows Movement Speed in Utility")
end
local classes = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local restrictedSlow, restrictedBoost = {}, {}
for _, class in ipairs(classes) do
    local runSpeed = 7
    local movementMode = "ground"
    local currentSpeed = 30.38
    local inCombat = false
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = true,
        inCombatLockdown = function() return inCombat end,
        issecretvalue = function(value) return rawequal(value, restrictedSlow) or rawequal(value, restrictedBoost) end,
        abbreviateNumbers = function(value)
            if rawequal(value, restrictedSlow) then return "50%" end
            if rawequal(value, restrictedBoost) then return "150%" end
            if value == 10.5 then return "150,0%" end
            if value == 7 then return "100,0%" end
        end,
        unitGUID = function() return "Player-Matrix-" .. class end,
        unitClass = function() return class, class, 1 end,
        foreverAPIs = {
            UnitClass = function() return class, class, 1 end,
            UnitStat = function(_, index) return index, 20 + index, 0, 0 end,
            GetCritChance = function() return 5 end,
            GetRangedCritChance = function() return 5 end,
            GetSpellCritChance = function() return 5 end,
            GetCombatRatingBonus = function() return 1 end,
            GetHitModifier = function() return 0 end,
            GetOffhandHitModifier = function() return 0 end,
            GetRangedHitModifier = function() return 0 end,
            GetSpellHitModifier = function() return 0 end,
            CR_HIT_MELEE = 101, CR_HIT_RANGED = 102, CR_HIT_SPELL = 103,
            GetMeleeHaste = function() return 2 end,
            GetRangedHaste = function() return 2, 10 end,
            UnitSpellHaste = function() return 2 end,
            UnitAttackPower = function() return 20, 2, -1 end,
            UnitRangedAttackPower = function() return 20, 2, -1 end,
            GetSpellBonusDamage = function(school) return school * 10 end,
            GetSpellBonusHealing = function() return 30 end,
            GetSpellPenetration = function() return 1 end,
            GetArmorPenetration = function() return 1 end,
            GetExpertise = function() return 1, 1, 1 end,
            UnitArmor = function() return 10, 47, 47, 47 end,
            UnitDefenseSkill = function() return 5, 1 end,
            GetDodgeChance = function() return 5 end,
            GetParryChance = function() return 5 end,
            GetBlockChance = function() return 5 end,
            GetShieldBlock = function() return 10 end,
            UnitResistance = function() return 0, 10, 10, 0 end,
            Enum = { Damageclass = { Holy = 1, Fire = 2, Nature = 3, Frost = 4, Shadow = 5, Arcane = 6 } },
            GetManaRegen = function() return 6, 1 end,
            UnitInVehicle = function() return movementMode == "vehicle" end,
            IsSwimming = function() return movementMode == "swim" end,
            UnitOnTaxi = function() return movementMode == "taxi" end,
            IsFlying = function() return movementMode == "flight" or movementMode == "taxi" end,
            GetUnitSpeed = function(unit)
                if unit == "vehicle" then return 14 end
                assert(unit == "player")
                return movementMode == "ground" and 0 or currentSpeed, runSpeed, 21, 4.9
            end,
        },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    check(env.StatsProFrame:IsShown(), class .. " starts with a visible HUD")
    check(test.profileRuntimeState().activeSpecName == "Character", class .. " uses explicit character scope")
    local fresh = test.profileState().settings
    check(fresh.showDurability and fresh.showRepairCost, class .. " fresh profile enables gear rows")
    check(fresh.hideZeroOffensive and fresh.hideZeroDefensive and fresh.hideZeroTertiary,
        class .. " fresh profile hides zero stats")
    checkMovementSpeed(test.buildRenderBlocks()[3], "100%", class .. " stationary fresh profile")
    runSpeed = 10.5
    checkMovementSpeed(test.buildRenderBlocks()[3], "150%", class .. " speed boost")
    runSpeed = 3.5
    checkMovementSpeed(test.buildRenderBlocks()[3], "50%", class .. " slowed")
    runSpeed = restrictedSlow
    checkMovementSpeed(test.buildRenderBlocks()[3], "50%", class .. " restricted slow")
    runSpeed = restrictedBoost
    checkMovementSpeed(test.buildRenderBlocks()[3], "150%", class .. " restricted boost")
    runSpeed = 7
    movementMode = "taxi"
    checkMovementSpeed(test.buildRenderBlocks()[3], "434%", class .. " taxi instead of flight cap")
    currentSpeed = restrictedSlow
    checkMovementSpeed(test.buildRenderBlocks()[3], "50%", class .. " first restricted taxi reading")
    currentSpeed = restrictedBoost
    checkMovementSpeed(test.buildRenderBlocks()[3], "150%", class .. " next restricted taxi reading")
    movementMode = "flight"
    checkMovementSpeed(test.buildRenderBlocks()[3], "300%", class .. " flight speed")
    movementMode = "swim"
    checkMovementSpeed(test.buildRenderBlocks()[3], "70%", class .. " swimming speed")
    movementMode = "vehicle"
    checkMovementSpeed(test.buildRenderBlocks()[3], "200%", class .. " vehicle speed")
    movementMode = "ground"
    checkMovementSpeed(test.buildRenderBlocks()[3], "100%", class .. " back on the ground")
    local ticker
    for _, frame in ipairs(env.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then ticker = frame; break end
    end
    check(ticker ~= nil, class .. " HUD refresh ticker exists")
    inCombat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    local function checkCombatTick(speed, expected, previous)
        runSpeed = speed
        ticker.scripts.OnUpdate(ticker, 999)
        local panel = test.panelVisualState()
        local values = panel.mainRatingText .. "\n" .. panel.mainValueText
        values = "\n" .. values:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "") .. "\n"
        check(values:find("\n" .. expected .. "\n", 1, true), class .. " combat ticker displays " .. expected)
        if previous then
            check(not values:find("\n" .. previous .. "\n", 1, true), class .. " combat ticker replaces " .. previous)
        end
    end
    checkCombatTick(restrictedSlow, "50%")
    checkCombatTick(restrictedBoost, "150%", "50%")
    runSpeed, inCombat = 7, false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    -- The starter is already Compact. Check that selecting it is a no-op,
    -- then preview every role from a genuinely different state.
    check(test.hudPresets.currentID() == "compact", class .. " starts in Compact")
    local unchanged, reason = test.hudPresets.startPreview("compact")
    check(not unchanged and reason == "no-change", class .. " recognizes the starter")
    local roles = test.hudPresets.order()
    for i = 1, #roles do
        local id = roles[i % #roles + 1]
        check(test.hudPresets.startPreview(id), class .. " previews " .. id)
        check(test.hudPresets.applyPreview(), class .. " applies " .. id)
        check(test.hudPresets.currentID() == id, class .. " detects " .. id)
        local applied = test.profileState().settings
        check(applied.showDurability and applied.showRepairCost, class .. " gear rows enabled in " .. id)
        check(applied.hideZeroOffensive and applied.hideZeroDefensive and applied.hideZeroTertiary,
            class .. " hides zero stats in " .. id)
        local usesMana = class ~= "WARRIOR" and class ~= "ROGUE"
        local showRegen = usesMana and (id == "compact" or id == "caster" or id == "healer")
        check(applied.showManaRegenMP5 == showRegen and not applied.showCastingManaRegenMP5
            and not applied.showManaRegen and not applied.showCastingManaRegen,
            class .. " uses only adaptive MP5 when appropriate in " .. id)
        local blocks = test.buildRenderBlocks()
        checkMovementSpeed(blocks[3], "100%", class .. " " .. id)
        for _, block in ipairs(blocks) do
            check(#block.labels == #block.ratings and #block.labels == #block.values,
                class .. " aligned columns for " .. id)
            if block.targetRows then
                check(#block.targetRows == #block.labels, class .. " aligned tooltip rows in " .. id)
                for index, target in ipairs(block.targetRows) do
                    if block.labels[index]:find("Movement Speed", 1, true) then
                        check(target == false, class .. " movement speed has no hover overlay in " .. id)
                    else
                        check(type(target) == "table" and target.statKey:match("^forever:")
                            and type(target.key) == "string" and type(target.label) == "string" and target.category == nil,
                            class .. " uses Forever stat tooltips in " .. id)
                    end
                end
            end
        end
    end
    local settings = test.profileState().settings
    settings.showOffensive, settings.showDefensive, settings.showTertiary = true, true, true
    settings.hideZeroOffensive, settings.hideZeroDefensive, settings.hideZeroTertiary = false, false, false
    for _, rows in pairs(addon.forever.rows) do
        for _, row in ipairs(rows) do settings[row.showKey] = true end
    end
    test.cacheSettings()
    local blocks = test.buildRenderBlocks()
    local total = #blocks[1].labels + #blocks[2].labels + #blocks[3].labels + #blocks[4].labels
    check(total == 48, class .. " can select all 48 supported rows")
    for _, rows in pairs(addon.forever.rows) do
        for _, row in ipairs(rows) do
            check(settings.colors[row.colorKey] ~= nil, class .. " editable color for " .. row.key)
        end
    end
    local exported = test.profileTransfer.serialize(class .. " matrix", settings,
        { stats = true, layout = true, appearance = true })
    check(type(exported) == "string", class .. " all-row profile exports")
    check(test.profileTransfer.parse(exported) ~= nil, class .. " all-row profile roundtrips")
    addon:OpenConfigMenu()
    for _, locale in ipairs({ "enUS", "enGB", "deDE", "esES", "esMX", "frFR", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }) do
        env.StatsProDB.account.forceLocale = locale
        for _, style in ipairs({ "full", "short", "hidden" }) do
            settings.labelStyle = style
            test.cacheSettings()
            if style == "full" then addon.profileRuntime.RefreshConfigControls() end
            local translated = test.buildRenderBlocks()
            local seen, groupOrder = {}, { "character", "offensive", "utility", "defensive" }
            for index, group in ipairs(groupOrder) do
                local block = translated[index]
                check(#block.labels == #addon.forever.rows[group]
                    and #block.labels == #block.values and #block.labels == #block.ratings,
                    class .. " columns remain aligned: " .. locale .. " " .. style .. " " .. group)
                for rowIndex, row in ipairs(addon.forever.rows[group]) do
                    local label = block.labels[rowIndex]:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")
                    if style == "hidden" then
                        check(label == "", class .. " hidden label retains its value: " .. row.key)
                    else
                        check(label ~= "" and not seen[label],
                            class .. " distinguishable " .. locale .. " " .. style .. " label: " .. row.key .. " " .. label)
                        seen[label] = true
                        if style == "full" then
                            check(label == addon.forever.Translate(row.label, locale) .. ":",
                                class .. " actual HUD uses localized label: " .. locale .. " " .. row.key)
                            local control = env["StatsProForever" .. row.key]
                            local controlText = env["StatsProForever" .. row.key .. "Text"]
                            check(control and controlText and controlText:GetText() == addon.forever.Translate(row.label, locale),
                                class .. " Settings refreshes its localized label: " .. locale .. " " .. row.key)
                            local title, tooltip = control.statsProTooltipProvider()
                            check(title == controlText:GetText(),
                                class .. " tooltip follows Settings language: " .. locale .. " " .. row.key)
                            local key = addon.forever.settingsStatDescriptionKeys[row.key]
                            local description = key and addon.forever.Translate(key, locale)
                            check(description and tooltip == description
                                and (locale == "enUS" or locale == "enGB" or description ~= key),
                                class .. " localized stat description: " .. locale .. " " .. row.key)
                        end
                    end
                    check(block.ratings[rowIndex] ~= "" or block.values[rowIndex] ~= "",
                        class .. " localized row retains a value: " .. locale .. " " .. style .. " " .. row.key)
                end
            end
        end
    end
    collectgarbage("collect")
end
print("StatsPro Forever all-class integration: PASS (" .. checks .. " checks, 9 classes)")
