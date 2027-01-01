-- StatsPro's Forever stat sources. Composite values require clean inputs.
local _, addon = ...
local F = { rows = { character = {}, offensive = {}, defensive = {}, utility = {} } }
addon.forever = F
local buildOK, _, _, _, interface = pcall(GetBuildInfo)
F.enabled = buildOK and interface == 16001 and WOW_PROJECT_ID == 18
F.capabilities = { itemLevel = type(GetAverageItemLevel) == "function" }

local function Classify(value)
    if type(issecretvalue) ~= "function" then return nil, "unknown" end
    local ok, secret = pcall(issecretvalue, value)
    if not ok or type(secret) ~= "boolean" then return nil, "unknown" end
    if secret then return value, "secret" end
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
        return nil, "unknown"
    end
    return value, "clean"
end

local function Read(name, index, ...)
    local fn = _G[name]
    if type(fn) ~= "function" then return nil, "unknown" end
    local values = { pcall(fn, ...) }
    if not values[1] then return nil, "unknown" end
    return Classify(values[index + 1])
end

local function Scalar(name, index, ...)
    local args = { ... }
    return function() return Read(name, index, unpack(args)) end
end

local transportModes = {
    { flag = "UnitInVehicle", unit = "vehicle", index = 1 },
    { flag = "UnitOnTaxi", unit = "player", index = 1 },
}
local wasSwimming = false

function F.ResetMovementMode()
    wasSwimming = false
    F.lastMovementMode = nil
    if F.lastCleanValues then F.lastCleanValues["forever:MovementSpeed"] = nil end
end

local function ReadMovementFlag(name)
    local fn = _G[name]
    if type(fn) ~= "function" then return nil end
    local ok, enabled = pcall(function()
        local value = fn("player")
        if issecretvalue(value) ~= false or type(value) ~= "boolean" then return nil end
        return value == true
    end)
    if ok then return enabled end
end

local function ReadMovementSpeed(unit, index, mode)
    local value, state = Read("GetUnitSpeed", index, unit)
    return value, state, mode
end

local function MovementSpeed()
    for _, mode in ipairs(transportModes) do
        local enabled = ReadMovementFlag(mode.flag)
        if enabled ~= false then
            wasSwimming = false
            if enabled then return ReadMovementSpeed(mode.unit, mode.index, mode.flag) end
            return nil, "unknown"
        end
    end
    local swimming = ReadMovementFlag("IsSwimming")
    -- Match the character sheet during a jump out of water. Keep only a clean
    -- mode flag and continue to read the current swim rate on each update.
    wasSwimming = swimming == true or (swimming == false and wasSwimming
        and ReadMovementFlag("IsFalling") == true)
    if swimming == nil then return nil, "unknown" end
    if wasSwimming then return ReadMovementSpeed("player", 4, "swimming") end
    local flying = ReadMovementFlag("IsFlying")
    if flying == nil then return nil, "unknown" end
    if flying then return ReadMovementSpeed("player", 3, "flying") end
    -- Ground speed is the run rate even when the character is standing still.
    return ReadMovementSpeed("player", 2, "ground")
end

local function Sum(name, count, ...)
    local args = { ... }
    return function()
        local fn = _G[name]
        if type(fn) ~= "function" then return nil, "unknown" end
        local values = { pcall(fn, unpack(args)) }
        if not values[1] then return nil, "unknown" end
        local total = 0
        for index = 1, count do
            local value, state = Classify(values[index + 1])
            if state ~= "clean" then return nil, "unknown" end
            total = total + value
        end
        return Classify(total)
    end
end

local function AddPair(first, firstState, second, secondState)
    if firstState == "clean" and secondState == "clean" then
        return Classify(first + second)
    end
    -- A confirmed zero leaves the other operand unchanged and safe to display.
    if firstState == "secret" and secondState == "clean" and second == 0 then
        return first, "secret"
    end
    if secondState == "secret" and firstState == "clean" and first == 0 then
        return second, "secret"
    end
    return nil, "unknown"
end

local function Hit(constant, modifier)
    return function(sample)
        local rating, ratingState = Classify(_G[constant])
        if ratingState ~= "clean" then return nil, "unknown" end
        local bonus, bonusState
        local remembered = sample and sample[constant]
        if remembered ~= nil then
            bonus, bonusState = remembered, "clean"
        else
            bonus, bonusState = Read("GetCombatRatingBonus", 1, rating)
            if sample and bonusState == "clean" then
                sample[constant] = bonus
            end
        end
        local extra, extraState = Read(modifier, 1)
        local value, state = AddPair(bonus, bonusState, extra, extraState)
        if state ~= "clean" then return value, state end
        return value, state, nil, { rating = bonus, modifier = extra }
    end
end

local function RangedHaste()
    local fn = _G.GetRangedHaste
    if type(fn) ~= "function" then return nil, "unknown" end
    local ok, base, ammo = pcall(fn)
    if not ok then return nil, "unknown" end
    local baseValue, baseState = Classify(base)
    local ammoValue, ammoState = Classify(ammo)
    local value, state = AddPair(baseValue, baseState, ammoValue, ammoState)
    if state ~= "clean" then return value, state end
    return value, state, nil, { base = baseValue, ammo = ammoValue }
end

local function Nonnegative(reader)
    return function(...)
        local value, state = reader(...)
        if state ~= "clean" then return nil, "unknown" end
        -- Match the client's effective AP and defense display after debuffs.
        return math.max(0, value), "clean"
    end
end

local nativeAttackPowerMatches = {}

local attackPowerSources = {
    { key = "AttackPower", nativeIndex = 4, label = "Melee attack power",
        read = Nonnegative(Sum("UnitAttackPower", 3, "player")), statAPI = "GetAttackPowerForStat" },
    { key = "RangedAttackPower", nativeIndex = 5, label = "Ranged attack power",
        read = Nonnegative(Sum("UnitRangedAttackPower", 3, "player")), statAPI = "GetRangedAttackPowerForStat" },
}
local attackPowerAttributes = {
    { key = "Strength", index = 1, label = "Attack power from Strength" },
    { key = "Agility", index = 2, label = "Attack power from Agility" },
}

function F.ResetAttackPowerParity()
    nativeAttackPowerMatches[4], nativeAttackPowerMatches[5] = nil, nil
end

local function ReadAttackPowerMode()
    if _G.GetOverrideAPBySpellPower == nil then return "legacy" end
    local multiplier, state = Read("GetOverrideAPBySpellPower", 1)
    if state == "clean" then
        if multiplier > 0 then return "conversion", multiplier end
        return "weapon"
    end
    -- A clean boolean can identify the active route if the multiplier is protected.
    local conversion = addon.profileRuntime.ReadBooleanDecision(_G.HasSPEffectsAttackPower)
    if conversion == false then return "weapon" end
    if conversion == true then return "conversion" end
end

local function ReadConvertedAttackPower(multiplier)
    -- Match the character sheet's spell-power override for both AP sources.
    local minimum, healingState = Read("GetSpellBonusHealing", 1)
    if healingState ~= "clean" then return nil, "unknown" end
    for school = 2, 7 do
        local power, powerState = Read("GetSpellBonusDamage", 1, school)
        if powerState ~= "clean" then return nil, "unknown" end
        minimum = math.min(minimum, power)
    end
    local total, state = Classify(minimum * multiplier)
    if state ~= "clean" then return nil, "unknown" end
    return math.max(0, total), "clean", minimum
end

local function ReadWeaponAttackPower(base, nativeIndex)
    local total, totalState = base()
    if totalState == "clean" then
        -- The base melee/ranged returns exclude weapon-only attack power.
        local native, nativeState = Read("PlayerEffectiveAttackPower", nativeIndex)
        -- An unreadable sample provides no new comparison. Keep the last
        -- confirmed match until a clean mismatch or a stat-context change.
        if nativeState == "clean" then
            if native ~= total then
                nativeAttackPowerMatches[nativeIndex] = nil
            elseif total > 0 then
                -- A shared zero can occur before either source has real player data.
                nativeAttackPowerMatches[nativeIndex] = true
            end
        end
        return total, "clean", nil, { mode = "weapon" }
    end
    if not nativeAttackPowerMatches[nativeIndex] then return nil, "unknown" end
    return Read("PlayerEffectiveAttackPower", nativeIndex)
end

local function AttackPower(source)
    return function()
        local mode, multiplier = ReadAttackPowerMode()
        if mode == "legacy" then
            local value, state = source.read()
            if state == "clean" then return value, state, nil, { mode = mode } end
            return value, state
        end
        if mode == "weapon" then return ReadWeaponAttackPower(source.read, source.nativeIndex) end
        if mode == "conversion" then
            -- The override applies to both melee and ranged attack power.
            F.ResetAttackPowerParity()
            if multiplier then
                local value, state, basis = ReadConvertedAttackPower(multiplier)
                if state == "clean" then
                    return value, state, nil, { mode = mode, multiplier = multiplier, basis = basis }
                end
                return value, state
            end
        end
        return nil, "unknown"
    end
end

local function ReadTooltipAttribute(attribute)
    local value, state = Read("UnitStat", 2, "player", attribute.index)
    if state == "clean" and value >= 0 then return value end
end

local function FormatTooltipNumber(value)
    if value == math.floor(value) then return string.format("%.0f", value) end
    return string.format("%.6g", value)
end

local function NearlyEqualAttackPower(first, second)
    return math.abs(first - second) <= math.max(math.abs(first), math.abs(second)) * 1e-9
end

local function ReadTooltipAttackPowerRate(source, attribute, effective, contribution)
    if effective < 1 or effective + 1 == effective or contribution <= 0 then return nil end
    local lower, lowerState = Read(source.statAPI, 1, attribute.index, effective - 1)
    local higher, higherState = Read(source.statAPI, 1, attribute.index, effective + 1)
    local current, currentState = Read(source.statAPI, 1, attribute.index, effective)
    if currentState ~= "clean" or not NearlyEqualAttackPower(current, contribution) then
        return nil, false
    end
    if lowerState ~= "clean" or higherState ~= "clean" or lower < 0 then
        return nil
    end
    local lowerSlope = contribution - lower
    local higherSlope = higher - contribution
    local rate = contribution / effective
    -- A matching local slope and proportional value rule out capped, stepped,
    -- and offset results without assuming a fixed class coefficient.
    if rate > 0 and lowerSlope > 0 and higherSlope > 0
        and NearlyEqualAttackPower(lowerSlope, rate) and NearlyEqualAttackPower(higherSlope, rate) then
        return rate
    end
end

local function BuildAttributeAttackPowerTooltip(key, expected, mode, add)
    local attributes, totals, lines = {}, {}, {}
    for _, attribute in ipairs(attackPowerAttributes) do
        if key == attribute.key or key == "AttackPower" or key == "RangedAttackPower" then
            local value = ReadTooltipAttribute(attribute)
            -- The hovered attribute must still match the rendered HUD value.
            if key == attribute.key and value ~= expected then return end
            attributes[attribute] = value
        end
    end

    -- Read the relevant exact character-sheet totals before and after querying
    -- contributions. A protected/live-only total is not a breakdown source.
    for _, source in ipairs(attackPowerSources) do
        if key == source.key or key == "Strength" or key == "Agility" then
            local total, state = source.read()
            if state == "clean" and (key ~= source.key or total == expected) then
                totals[source] = total
            end
        end
    end
    for _, source in ipairs(attackPowerSources) do
        if totals[source] ~= nil then
            for _, attribute in ipairs(attackPowerAttributes) do
                local value = attributes[attribute]
                if value ~= nil then
                    local contribution, state = Read(source.statAPI, 1, attribute.index, value)
                    if state == "clean" and contribution >= 0 then
                        local rate, stable
                        if key == attribute.key then
                            rate, stable = ReadTooltipAttackPowerRate(source, attribute, value, contribution)
                        end
                        if stable ~= false then
                            lines[#lines + 1] = {
                                source = source, attribute = attribute, value = contribution, rate = rate,
                            }
                        end
                    end
                end
            end
        end
    end

    for _, attribute in ipairs(attackPowerAttributes) do
        if attributes[attribute] ~= nil and ReadTooltipAttribute(attribute) ~= attributes[attribute] then
            attributes[attribute] = nil
        end
    end
    for _, source in ipairs(attackPowerSources) do
        if totals[source] ~= nil then
            local total, state = source.read()
            if state ~= "clean" or total ~= totals[source] then totals[source] = nil end
        end
    end
    if ReadAttackPowerMode() ~= mode then return end
    for _, line in ipairs(lines) do
        if totals[line.source] ~= nil and attributes[line.attribute] ~= nil then
            local label = key == line.attribute.key and line.source.label or line.attribute.label
            add(label, FormatTooltipNumber(line.value))
            if line.rate ~= nil then add("Per point", FormatTooltipNumber(line.rate), "rate") end
        end
    end
end

function F.BuildAttackPowerTooltip(meta, add)
    if meta.state ~= "clean" then return end
    local expected, state = Classify(meta.value)
    if state ~= "clean" then return end
    local key = meta.key
    if key ~= "Strength" and key ~= "Agility" and key ~= "AttackPower" and key ~= "RangedAttackPower" then return end
    local isAttribute = key == "Strength" or key == "Agility"
    local mode, multiplier = ReadAttackPowerMode()
    if not isAttribute and (not meta.detail or meta.detail.mode ~= mode) then return end
    if mode == "weapon" or mode == "legacy" then
        BuildAttributeAttackPowerTooltip(key, expected, mode, add)
    elseif mode == "conversion" then
        if isAttribute then
            if ReadAttackPowerMode() == mode then add("Attack power is based on spell power", nil) end
        elseif multiplier and meta.detail.multiplier == multiplier then
            local total, totalState, basis = ReadConvertedAttackPower(multiplier)
            if totalState ~= "clean" or total ~= expected or basis ~= meta.detail.basis then return end
            local verifiedTotal, verifiedState, verifiedBasis = ReadConvertedAttackPower(multiplier)
            local verifiedMode, verifiedMultiplier = ReadAttackPowerMode()
            if verifiedMode == mode and verifiedMultiplier == multiplier and verifiedState == "clean"
                and verifiedTotal == total and verifiedBasis == basis then
                add("Spell power used for conversion", FormatTooltipNumber(basis))
                add("Conversion multiplier", FormatTooltipNumber(multiplier))
            end
        end
    end
end

local function ReadRegenPair(fn, index, sample)
    if sample and sample[index] ~= nil then return sample[index], "clean", nil, sample.pair end
    local ok, normal, casting
    if type(fn) == "function" then ok, normal, casting = pcall(fn) end
    if not ok then return nil, "unknown" end
    local normalValue, normalState = Classify(normal)
    local castingValue, castingState = Classify(casting)
    -- Only expose a pair read together. A retried sibling can recover its HUD
    -- value without silently replacing the other rate from an earlier read.
    local pair
    if normalState == "clean" and castingState == "clean"
        and (not sample or (sample[1] == nil and sample[2] == nil)) then
        pair = { normalValue, castingValue }
        if sample then sample.pair = pair end
    end
    if sample then
        if sample[1] == nil and normalState == "clean" then sample[1] = normalValue end
        if sample[2] == nil and castingState == "clean" then sample[2] = castingValue end
    end
    if index == 1 then return normalValue, normalState, nil, pair end
    return castingValue, castingState, nil, pair
end

local function ReadManaRegen(index, sample)
    return ReadRegenPair(_G.GetManaRegen, index, F.searchMana or sample)
end

local function ReadManaRegenMP5(index, sample)
    local value, state, _, pair = ReadManaRegen(index, sample)
    -- The HUD can format this per-second value through Blizzard's API.
    if state == "secret" then return value, state end
    if state ~= "clean" then return nil, "unknown" end
    value, state = Classify(value * 5)
    return value, state, nil, pair
end

local regenCombatHint
local lastRegenCombatState

function F.NoteRegenCombatTransition(inCombat)
    -- Bridge event/API ordering briefly, even if the native expiry timer is rejected.
    local hint = { inCombat = inCombat }
    regenCombatHint = hint
    lastRegenCombatState = inCombat
    F.regenCombatTickRetry = addon.ArmTickerFallback(1, function()
        if regenCombatHint == hint then regenCombatHint = nil end
    end)
end

local function ReadRegenCombatState(sample)
    sample = F.searchMana or sample
    -- One decision per render pass, including the clean out-of-combat false.
    -- A fixed mana row never chooses the mode of an adaptive health row.
    if sample and sample.regenCombat ~= nil then return sample.regenCombat end
    local inCombat = addon.profileRuntime.ReadCombatState()
    if regenCombatHint then
        if regenCombatHint.inCombat == inCombat then
            regenCombatHint = nil
        else
            inCombat = regenCombatHint.inCombat
        end
    end
    -- Keep selecting the last known rate while the combat API is unreadable.
    -- A new event or a clean API sample supersedes that selection.
    if inCombat == nil then inCombat = lastRegenCombatState end
    if inCombat ~= nil then
        lastRegenCombatState = inCombat
        if sample then sample.regenCombat = inCombat end
    end
    return inCombat
end

local function ReadHealthRegen(seconds, sample)
    local rate = sample and sample.healthRegen
    if not rate then
        local inCombat = ReadRegenCombatState(sample)
        local value, state, suffix, pair
        if inCombat == nil then
            state = "unknown"
        else
            local _
            value, state, _, pair = ReadRegenPair(_G.GetHealthRegen, inCombat and 2 or 1)
            suffix = inCombat and ":combat" or ":resting"
        end
        rate = { value = value, state = state, suffix = suffix, pair = pair }
        if sample then sample.healthRegen = rate end
    end
    local value, state = rate.value, rate.state
    if state == "clean" and seconds == 5 then value, state = Classify(value * 5) end
    return value, state, rate.suffix, rate.pair
end

local function ReadAdaptiveManaRegenMP5(showBaseAlongsideCasting, sample)
    -- Profiles that select both rows keep distinct fixed rates.
    local inCombat = false
    if not showBaseAlongsideCasting then inCombat = ReadRegenCombatState(sample) end
    if inCombat == nil then return nil, "unknown" end
    local value, state, _, pair = ReadManaRegenMP5(inCombat and 2 or 1, sample)
    -- Hide Zero must remember a separate clean result for each rate.
    return value, state, inCombat and ":casting" or ":resting", pair
end

-- The C formatter scales by 5 while keeping the result display-only.
-- A slightly smaller divisor avoids truncating an exact hundredth due to roundoff.
local mp5Options = { breakpointData = { {
    breakpoint = 0, abbreviation = "", abbreviationIsGlobal = false,
    significandDivisor = 0.0019999999999999996, fractionDivisor = 100,
} } }
local mp5Formatter, mp5FormatterAvailable, mp5FormatterRetryBlocked

function F.ReopenMP5FormatterRetry()
    mp5FormatterRetryBlocked = nil
end

function F.FormatRestrictedMP5(value)
    local formatter = _G.AbbreviateNumbers
    if mp5Formatter ~= formatter then
        mp5Formatter = formatter
        mp5FormatterAvailable = nil
        F.ReopenMP5FormatterRetry()
    end
    if mp5FormatterRetryBlocked or type(formatter) ~= "function" then return nil end
    if mp5FormatterAvailable == nil then
        local ok, sample = pcall(formatter, 2.05, mp5Options)
        local classified, secret = pcall(issecretvalue, sample)
        if not ok or not classified or secret ~= false or type(sample) ~= "string" or sample == "" then
            mp5FormatterRetryBlocked = true
            return nil
        end
        mp5FormatterAvailable = sample == "10.25" or sample == "10,25"
    end
    if not mp5FormatterAvailable then return nil end
    local ok, text = pcall(formatter, value, mp5Options)
    if ok and type(text) == "string" then
        local classified, secret = pcall(issecretvalue, text)
        if classified and (secret == true or (secret == false and text ~= "")) then return text end
    end
    mp5FormatterRetryBlocked = true
end

local function ReadResistance(school)
    local enum = _G.Enum
    local index = enum and enum.Damageclass and enum.Damageclass[school]
    if type(index) ~= "number" then return nil, "unknown" end
    return Read("UnitResistance", 3, "player", index)
end

local function Row(group, key, label, reader, kind, color)
    local row = { key = key, label = label, showKey = "show" .. key,
        kind = kind or "number", colorKey = color or "mainStat", Read = reader }
    F.rows[group][#F.rows[group] + 1] = row
    return row
end

for index, name in ipairs({ "Strength", "Agility", "Stamina", "Intellect", "Spirit" }) do
    Row("character", name, name, Scalar("UnitStat", 2, "player", index), "number", name == "Stamina" and "stamina" or "mainStat")
end
Row("offensive", "MeleeCrit", "Melee Crit", Scalar("GetCritChance", 1), "percent", "crit")
Row("offensive", "RangedCrit", "Ranged Crit", Scalar("GetRangedCritChance", 1), "percent", "crit")
Row("offensive", "SpellCrit", "Spell Crit", Scalar("GetSpellCritChance", 1), "percent", "crit")
Row("offensive", "MeleeHit", "Melee Hit", Hit("CR_HIT_MELEE", "GetHitModifier"), "percent").showDashWhenUnavailable = true
Row("offensive", "OffhandHit", "Offhand Hit", Hit("CR_HIT_MELEE", "GetOffhandHitModifier"), "percent").showDashWhenUnavailable = true
Row("offensive", "RangedHit", "Ranged Hit", Hit("CR_HIT_RANGED", "GetRangedHitModifier"), "percent").showDashWhenUnavailable = true
Row("offensive", "SpellHit", "Spell Hit", Hit("CR_HIT_SPELL", "GetSpellHitModifier"), "percent").showDashWhenUnavailable = true
Row("offensive", "MeleeHaste", "Melee Haste", Scalar("GetMeleeHaste", 1), "percent", "haste")
Row("offensive", "RangedHaste", "Ranged Haste", RangedHaste, "percent", "haste").showDashWhenUnavailable = true
Row("offensive", "SpellHaste", "Spell Haste", Scalar("UnitSpellHaste", 1, "player"), "percent", "haste")
Row("offensive", "AttackPower", "Attack Power", AttackPower(attackPowerSources[1])).showDashWhenUnavailable = true
Row("offensive", "RangedAttackPower", "Ranged Attack Power", AttackPower(attackPowerSources[2])).showDashWhenUnavailable = true
local spellSchools = { "Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane" }
for school, name in ipairs(spellSchools) do
    Row("offensive", "SpellPower" .. name, name .. " Spell Power", Scalar("GetSpellBonusDamage", 1, school + 1))
end
Row("offensive", "HealingPower", "Healing Power", Scalar("GetSpellBonusHealing", 1))
Row("offensive", "SpellPenetration", "Spell Penetration", Scalar("GetSpellPenetration", 1))
Row("offensive", "ArmorPenetration", "Armor Penetration", Scalar("GetArmorPenetration", 1))
for index, name in ipairs({ "Mainhand", "Offhand", "Ranged" }) do
    Row("offensive", name .. "Expertise", name .. " Expertise", Scalar("GetExpertise", index), "percent")
end
Row("defensive", "Armor", "Armor", Scalar("UnitArmor", 2, "player"), "number", "armor")
Row("defensive", "Defense", "Defense", Nonnegative(Sum("UnitDefenseSkill", 2, "player"))).showDashWhenUnavailable = true
Row("defensive", "Dodge", "Dodge", Scalar("GetDodgeChance", 1), "percent", "dodge")
Row("defensive", "Parry", "Parry", Scalar("GetParryChance", 1), "percent", "parry")
Row("defensive", "Block", "Block", Scalar("GetBlockChance", 1), "percent", "block")
Row("defensive", "BlockValue", "Block Value", Scalar("GetShieldBlock", 1), "number", "block")
for _, name in ipairs(spellSchools) do
    Row("defensive", name .. "Resistance", name .. " Resistance", function() return ReadResistance(name) end)
end
local function RegenRow(key, label, read, seconds, fallbackLabel)
    local row = Row("utility", key, label, read, "number", "foreverRegen")
    row.rateSeconds = seconds
    row.restrictedMP5FallbackLabel = fallbackLabel
    row.fullWidthSetting = key:match("^Casting") ~= nil
    return row
end
RegenRow("ManaRegen", "Mana Regen / sec", function(sample) return ReadManaRegen(1, sample) end, 1)
RegenRow("CastingManaRegen", "Casting Mana Regen / sec", function(sample) return ReadManaRegen(2, sample) end, 1)
RegenRow("ManaRegenMP5", "Mana Regen / 5 sec", ReadAdaptiveManaRegenMP5, 5, "Mana Regen / sec")
RegenRow("CastingManaRegenMP5", "Casting Mana Regen / 5 sec",
    function(sample) return ReadManaRegenMP5(2, sample) end, 5, "Casting Mana Regen / sec")
for _, seconds in ipairs({ 1, 5 }) do
    local hp5 = seconds == 5
    local row = RegenRow(hp5 and "HealthRegenHP5" or "HealthRegen",
        hp5 and "Health Regen / 5 sec" or "Health Regen / sec",
        function(sample) return ReadHealthRegen(seconds, sample) end, seconds)
    row.colorKey = "foreverHealing"
    row.showDashWhenUnavailable = true
    row.confirmHUDZero = true
    row.fullWidthSetting = true
end
Row("utility", "MovementSpeed", "Movement Speed", MovementSpeed, "movement", "speed")

-- These are display choices, not stat weights or inferred talent roles.
local classSchools = {
    MAGE = { "Fire", "Frost", "Arcane" }, WARLOCK = { "Fire", "Shadow" },
    PRIEST = { "Holy", "Shadow" }, DRUID = { "Nature", "Arcane" },
    SHAMAN = { "Fire", "Frost", "Nature" }, PALADIN = { "Holy" },
}
local compactSelections = {
    MAGE = { "Intellect", "Spirit", "SpellCrit" }, WARLOCK = { "Intellect", "Spirit", "SpellCrit" },
    PRIEST = { "Intellect", "Spirit", "SpellCrit" },
    WARRIOR = { "Strength", "Stamina", "AttackPower", "MeleeCrit" },
    ROGUE = { "Agility", "Stamina", "AttackPower", "MeleeCrit" },
    HUNTER = { "Agility", "Stamina", "RangedAttackPower", "RangedCrit" },
    DRUID = { "Agility", "Intellect", "Stamina" },
    SHAMAN = { "Strength", "Intellect", "Stamina" }, PALADIN = { "Strength", "Intellect", "Stamina" },
}
local summaries = {
    compact = "Class essentials; choose a role preset for a hybrid build.",
    physical = "Attack power, crit, hit and haste; ranged stats for Hunters.",
    caster = "Spell crit, hit, haste and your class's spell schools.",
    healer = "Healing power, mana regeneration, spell crit and haste.",
    tank = "Armor, defense and avoidance, plus melee hit and expertise.",
}
local function CurrentClass()
    local fn = _G.UnitClass
    if type(fn) ~= "function" then return nil end
    local ok, _, token = pcall(fn, "player")
    if not ok or type(issecretvalue) ~= "function" then return nil end
    local checked, restricted = pcall(issecretvalue, token)
    if not checked or restricted ~= false or type(token) ~= "string" then return nil end
    return token
end
function F.BuildPresets(class)
    local presets = { order = { "compact", "physical", "caster", "healer", "tank" }, definitions = {} }
    local hunter = class == "HUNTER"
    local agile = hunter or class == "ROGUE" or class == "DRUID"
    local usesMana = hunter or classSchools[class] ~= nil
    local selections = {
        compact = compactSelections[class] or { "Stamina" },
        physical = { agile and "Agility" or "Strength", "Stamina", hunter and "RangedAttackPower" or "AttackPower",
            hunter and "RangedCrit" or "MeleeCrit", hunter and "RangedHit" or "MeleeHit",
            hunter and "RangedHaste" or "MeleeHaste", hunter and "RangedExpertise" or "MainhandExpertise" },
        caster = { "Intellect", "Spirit", "SpellCrit", "SpellHit", "SpellHaste" },
        healer = { "Intellect", "Spirit", "HealingPower", "SpellCrit", "SpellHaste" },
        tank = { class == "DRUID" and "Agility" or "Strength", "Stamina", "Armor", "Defense", "Dodge", "MeleeHit", "MainhandExpertise" },
    }
    if class ~= "DRUID" then selections.tank[#selections.tank + 1] = "Parry" end
    if class == "WARRIOR" or class == "PALADIN" or class == "SHAMAN" then
        selections.tank[#selections.tank + 1] = "Block"
        selections.tank[#selections.tank + 1] = "BlockValue"
    end
    for _, id in ipairs(presets.order) do
        local values = { showOffensive = true, showDefensive = id == "tank", showTertiary = true, showMainStat = false, showItemLevel = false, showMastery = false, showVersatility = false, showStagger = false }
        for _, rows in pairs(F.rows) do
            for _, row in ipairs(rows) do values[row.showKey] = false end
        end
        values.showMovementSpeed = true
        values.hideZeroOffensive = true
        values.hideZeroDefensive = true
        values.hideZeroTertiary = true
        values.showDurability = true
        values.showRepairCost = true
        values.showManaRegenMP5 = usesMana and (id == "compact" or id == "caster" or id == "healer")
        for _, key in ipairs(selections[id]) do values["show" .. key] = true end
        if id == "caster" or (id == "compact" and (class == "MAGE" or class == "WARLOCK" or class == "PRIEST")) then
            for _, school in ipairs(classSchools[class] or {}) do values["showSpellPower" .. school] = true end
        end
        presets.definitions[id] = { label = id:sub(1, 1):upper() .. id:sub(2), summary = summaries[id], values = values }
    end
    return presets
end

local function CopyCompactDefaults(presets)
    local defaults = {}
    for key, value in pairs(presets.definitions.compact.values) do defaults[key] = value end
    return defaults
end

function F.BuildDefaults(class)
    return CopyCompactDefaults(F.BuildPresets(class))
end

-- Reset can target an offline character in the profile manager. Never
-- substitute the logged-in class if that character cannot be identified.
function F.ResetDefaults(character)
    if not character then
        -- Class data may first arrive while the confirmation is open.
        -- Resolve Compact and the actual reset from the very same values.
        F.RefreshClassDefaults(false)
        return F.classToken and F.defaults or nil
    end
    local id = character.classID
    local api = _G.C_CreatureInfo
    if not addon.dbRuntime.IsCleanType(id, "number") or not api or type(api.GetClassInfo) ~= "function" then return nil end
    local ok, info = pcall(api.GetClassInfo, id)
    if not ok or not addon.dbRuntime.IsCleanTable(info) then return nil end
    local classID, class = rawget(info, "classID"), rawget(info, "classFile")
    if addon.dbRuntime.IsCleanType(classID, "number") and classID == id
        and addon.dbRuntime.IsCleanType(class, "string") and compactSelections[class] then
        return F.BuildDefaults(class)
    end
end

local function CacheClassStarters()
    if not F.starterDefaults then
        local fallback = F.BuildDefaults()
        local defaultsByClass, classKeys = {}, {}
        for classToken in pairs(compactSelections) do
            local values = F.BuildDefaults(classToken)
            defaultsByClass[classToken] = values
            for key, value in pairs(values) do
                if value ~= fallback[key] then classKeys[key] = true end
            end
        end
        F.starterDefaults, F.starterClassKeys = defaultsByClass, classKeys
    end
end

function F.ClearStarterClassSettings(settings)
    CacheClassStarters()
    for key in pairs(F.starterClassKeys) do settings[key] = nil end
end

function F.ApplyClassStarter(settings)
    local class = F.classToken or CurrentClass()
    if not compactSelections[class] then return end
    CacheClassStarters()
    local values = F.starterDefaults[class]
    if settings.showMainStat == false then
        -- A newly reset account default leaves every class-dependent choice unset.
        for key in pairs(F.starterClassKeys) do
            if settings[key] ~= nil then return end
        end
        for key in pairs(F.starterClassKeys) do settings[key] = values[key] end
        return true
    end

    -- Pre-adaptive starters had neither the MP5 row nor these three options on.
    local beforeAdaptive = settings.showManaRegenMP5 == false and settings.hideZeroOffensive == false
        and settings.showDurability == false and settings.showRepairCost == false
    for _, candidate in pairs(F.starterDefaults) do
        local matches = true
        for key in pairs(F.starterClassKeys) do
            -- Older registries dropped these three flags during flat migration.
            local droppedPrimary = key == "showStrength" or key == "showAgility" or key == "showIntellect"
            if not droppedPrimary and settings[key] ~= candidate[key]
                and not (key == "showManaRegenMP5" and beforeAdaptive) then
                matches = false
                break
            end
        end
        if matches then
            for key in pairs(F.starterClassKeys) do settings[key] = values[key] end
            return true
        end
    end
end

local function SetClassPresets(class)
    F.presets = F.BuildPresets(class)
    F.defaults = CopyCompactDefaults(F.presets)
    F.classToken = compactSelections[class] and class or nil
end

SetClassPresets(CurrentClass())

function F.RefreshInitialClass()
    if F.classToken then return false end
    local class = CurrentClass()
    if not compactSelections[class] then return false end
    SetClassPresets(class)
    return true
end

-- An addon palette: the client source supplies no canonical school RGB table.
F.colorDefaults = {
    foreverStrength = { r = 1, g = 0.35, b = 0.3 }, foreverAgility = { r = 0.35, g = 1, b = 0.45 },
    foreverIntellect = { r = 0.35, g = 0.7, b = 1 }, foreverSpirit = { r = 0.8, g = 0.55, b = 1 },
    foreverAttackPower = { r = 1, g = 0.55, b = 0.2 }, foreverHit = { r = 1, g = 0.85, b = 0.35 },
    foreverExpertise = { r = 1, g = 0.5, b = 0.75 }, foreverRegen = { r = 0.35, g = 0.9, b = 0.85 },
    foreverHealing = { r = 0.35, g = 1, b = 0.6 }, foreverSpellPenetration = { r = 0.7, g = 0.6, b = 1 },
    foreverArmorPenetration = { r = 0.95, g = 0.7, b = 0.45 }, foreverDefense = { r = 0.65, g = 0.8, b = 1 },
    foreverHoly = { r = 1, g = 0.9, b = 0.55 }, foreverFire = { r = 1, g = 0.4, b = 0.2 },
    foreverNature = { r = 0.4, g = 0.95, b = 0.35 }, foreverFrost = { r = 0.45, g = 0.85, b = 1 },
    foreverShadow = { r = 0.75, g = 0.45, b = 0.95 }, foreverArcane = { r = 0.95, g = 0.55, b = 1 },
}
for _, school in ipairs(spellSchools) do
    local rgb = F.colorDefaults["forever" .. school]
    F.colorDefaults["foreverResistance" .. school] = { r = rgb.r, g = rgb.g, b = rgb.b }
end
for _, rows in pairs(F.rows) do
    for _, row in ipairs(rows) do
        local key = row.key
        if key == "Strength" or key == "Agility" or key == "Intellect" or key == "Spirit" then row.colorKey = "forever" .. key
        elseif key:match("Hit$") then row.colorKey = "foreverHit"
        elseif key:match("Expertise$") then row.colorKey = "foreverExpertise"
        elseif key:match("AttackPower$") then row.colorKey = "foreverAttackPower"
        elseif key == "HealingPower" then row.colorKey = "foreverHealing"
        elseif key == "Defense" or key == "ArmorPenetration" or key == "SpellPenetration" then row.colorKey = "forever" .. key
        elseif key:match("^SpellPower") then row.colorKey = "forever" .. key:sub(11)
        elseif key:match("Resistance$") then row.colorKey = "foreverResistance" .. key:gsub("Resistance$", "") end
    end
end

function F.ReadContext()
    if not F.enabled then return nil end
    local ok, guid = pcall(UnitGUID, "player")
    if not ok then return nil end
    if type(issecretvalue) ~= "function" then return nil end
    local classified, restricted = pcall(issecretvalue, guid)
    if not classified or type(restricted) ~= "boolean" or restricted then return nil end
    if type(guid) ~= "string" or guid == "" then return nil end
    return { guid = guid, specID = 1, specName = "Character" }
end

F.labels = {
    ruRU = {
        ["Strength"] = "Сила", ["Agility"] = "Ловкость", ["Stamina"] = "Выносливость",
        ["Intellect"] = "Интеллект", ["Spirit"] = "Дух", ["Melee Crit"] = "Крит ближнего боя",
        ["Ranged Crit"] = "Крит дальнего боя", ["Spell Crit"] = "Крит заклинаний",
        ["Melee Hit"] = "Меткость ближнего боя", ["Offhand Hit"] = "Меткость второй руки", ["Ranged Hit"] = "Меткость дальнего боя",
        ["Spell Hit"] = "Меткость заклинаний", ["Melee Haste"] = "Скорость ближнего боя",
        ["Ranged Haste"] = "Скорость дальнего боя", ["Spell Haste"] = "Скорость заклинаний",
        ["Attack Power"] = "Сила атаки", ["Ranged Attack Power"] = "Сила атаки дальнего боя",
        ["Holy Spell Power"] = "Сила светлой магии", ["Fire Spell Power"] = "Сила огня",
        ["Nature Spell Power"] = "Сила природы", ["Frost Spell Power"] = "Сила льда",
        ["Shadow Spell Power"] = "Сила темной магии", ["Arcane Spell Power"] = "Сила тайной магии",
        ["Healing Power"] = "Сила исцеления", ["Spell Penetration"] = "Проникновение заклинаний",
        ["Armor Penetration"] = "Пробивание брони", ["Mainhand Expertise"] = "Мастерство основной руки",
        ["Offhand Expertise"] = "Мастерство второй руки", ["Ranged Expertise"] = "Мастерство дальнего боя",
        ["Armor"] = "Броня", ["Defense"] = "Защита", ["Dodge"] = "Уклонение",
        ["Parry"] = "Парирование", ["Block"] = "Блокирование", ["Block Value"] = "Величина блока",
        ["Holy Resistance"] = "Сопротивление светлой магии", ["Fire Resistance"] = "Сопротивление огню",
        ["Nature Resistance"] = "Сопротивление силам природы", ["Frost Resistance"] = "Сопротивление льду",
        ["Shadow Resistance"] = "Сопротивление темной магии", ["Arcane Resistance"] = "Сопротивление тайной магии",
        ["Mana Regen / sec"] = "Мана в секунду", ["Casting Mana Regen / sec"] = "Мана при произнесении / сек",
        ["Mana Regen / 5 sec"] = "Мана за 5 секунд", ["Casting Mana Regen / 5 sec"] = "Мана при произнесении / 5 сек",
    },
}
local vocabularyKeys = "Strength|Agility|Stamina|Intellect|Spirit|Melee|Ranged|Spell|Crit|Hit|Haste|AttackPower|Holy|Fire|Nature|Frost|Shadow|Arcane|SpellPower|HealingPower|SpellPenetration|ArmorPenetration|Mainhand|Offhand|Expertise|Armor|Defense|Dodge|Parry|Block|BlockValue|Resistance|ManaRegen|CastingManaRegen|ManaRegenMP5|CastingManaRegenMP5|MovementSpeed|Compact|Physical|Caster|Healer|Tank|Summary|Character"
local vocabulary = {
    enUS = "Strength|Agility|Stamina|Intellect|Spirit|Melee|Ranged|Spell|Crit|Hit|Haste|Attack Power|Holy|Fire|Nature|Frost|Shadow|Arcane|Spell Power|Healing Power|Spell Penetration|Armor Penetration|Mainhand|Offhand|Expertise|Armor|Defense|Dodge|Parry|Block|Block Value|Resistance|Mana Regen / sec|Casting Mana Regen / sec|Mana Regen / 5 sec|Casting Mana Regen / 5 sec|Movement Speed|Compact|Physical|Caster|Healer|Tank|Select individual stats for your build.|Character",
    deDE = "Stärke|Beweglichkeit|Ausdauer|Intelligenz|Willenskraft|Nahkampf|Fernkampf|Zauber|Krit|Trefferchance|Tempo|Angriffskraft|Heilig|Feuer|Natur|Frost|Schatten|Arkan|Zaubermacht|Heilungskraft|Zauberdurchschlag|Rüstungsdurchschlag|Waffenhand|Schildhand|Waffenkunde|Rüstung|Verteidigung|Ausweichen|Parieren|Blocken|Blockwert|Widerstand|Mana / Sek.|Mana beim Wirken / Sek.|Mana / 5 Sek.|Mana beim Wirken / 5 Sek.|Bewegungsgeschwindigkeit|Kompakt|Physisch|Zauberwirker|Heiler|Tank|Wähle einzelne Werte für deinen Build.|Charakter",
    esES = "Fuerza|Agilidad|Aguante|Intelecto|Espíritu|Cuerpo a cuerpo|A distancia|Hechizos|Crítico|Golpe|Celeridad|Poder de ataque|Sagrado|Fuego|Naturaleza|Escarcha|Sombras|Arcano|Poder con hechizos|Poder de sanación|Penetración de hechizos|Penetración de armadura|Mano derecha|Mano izquierda|Pericia|Armadura|Defensa|Esquivar|Parar|Bloquear|Valor de bloqueo|Resistencia|Maná / s|Maná al lanzar / s|Maná / 5 s|Maná al lanzar / 5 s|Velocidad de movimiento|Compacto|Físico|Lanzador|Sanador|Tanque|Selecciona estadísticas para tu configuración.|Personaje",
    frFR = "Force|Agilité|Endurance|Intelligence|Esprit|Mêlée|À distance|Sorts|Critique|Toucher|Hâte|Puissance d’attaque|Sacré|Feu|Nature|Givre|Ombre|Arcane|Puissance des sorts|Puissance des soins|Pénétration des sorts|Pénétration d’armure|Main droite|Main gauche|Expertise|Armure|Défense|Esquive|Parade|Blocage|Valeur de blocage|Résistance|Mana / s|Mana pendant l’incantation / s|Mana / 5 s|Mana pendant l’incantation / 5 s|Vitesse de déplacement|Compact|Physique|Lanceur de sorts|Soigneur|Tank|Choisissez les caractéristiques de votre configuration.|Personnage",
    itIT = "Forza|Agilità|Tempra|Intelletto|Spirito|Mischia|A distanza|Incantesimi|Critico|Impatto|Celerità|Potenza d’attacco|Sacro|Fuoco|Natura|Gelo|Ombra|Arcano|Potenza magica|Potenza di cura|Penetrazione magica|Penetrazione dell’armatura|Mano primaria|Mano secondaria|Perizia|Armatura|Difesa|Schivata|Parata|Blocco|Valore di blocco|Resistenza|Mana / sec|Mana durante il lancio / sec|Mana / 5 sec|Mana durante il lancio / 5 sec|Velocità di movimento|Compatto|Fisico|Incantatore|Guaritore|Difensore|Seleziona le statistiche per la tua configurazione.|Personaggio",
    ptBR = "Força|Agilidade|Vigor|Intelecto|Espírito|Corpo a corpo|À distância|Feitiços|Crítico|Acerto|Aceleração|Poder de ataque|Sagrado|Fogo|Natureza|Gelo|Sombra|Arcano|Poder mágico|Poder de cura|Penetração de feitiços|Penetração de armadura|Mão principal|Mão secundária|Aptidão|Armadura|Defesa|Esquiva|Aparo|Bloqueio|Valor de bloqueio|Resistência|Mana / s|Mana ao lançar / s|Mana / 5 s|Mana ao lançar / 5 s|Velocidade de movimento|Compacto|Físico|Lançador|Curador|Tanque|Selecione os atributos para sua configuração.|Personagem",
    ruRU = "Сила|Ловкость|Выносливость|Интеллект|Дух|Ближний бой|Дальний бой|Заклинания|Крит|Меткость|Скорость|Сила атаки|Свет|Огонь|Природа|Лед|Тьма|Тайная магия|Сила заклинаний|Сила исцеления|Проникновение заклинаний|Пробивание брони|Основная рука|Вторая рука|Мастерство|Броня|Защита|Уклонение|Парирование|Блокирование|Величина блока|Сопротивление|Мана в секунду|Мана при произнесении / сек|Мана за 5 секунд|Мана при произнесении / 5 сек|Скорость передвижения|Компактный|Физический|Заклинатель|Лекарь|Танк|Выбери отдельные характеристики для своего билда.|Персонаж",
    koKR = "힘|민첩성|체력|지능|정신력|근접|원거리|주문|치명타|적중|가속|전투력|신성|화염|자연|냉기|암흑|비전|주문력|치유력|주문 관통력|방어구 관통력|주장비|보조장비|숙련|방어도|방어 숙련|회피|무기 막기|방패 막기|방패 피해 방어량|저항|마나 회복 / 초|시전 중 마나 회복 / 초|마나 회복 / 5초|시전 중 마나 회복 / 5초|이동 속도|간략|물리|주문 시전자|치유|방어|자신의 빌드에 맞는 능력치를 선택하세요.|캐릭터",
    zhCN = "力量|敏捷|耐力|智力|精神|近战|远程|法术|爆击|命中|急速|攻击强度|神圣|火焰|自然|冰霜|暗影|奥术|法术强度|治疗强度|法术穿透|护甲穿透|主手|副手|精准|护甲|防御|躲闪|招架|格挡|格挡值|抗性|法力回复 / 秒|施法时法力回复 / 秒|法力回复 / 5秒|施法时法力回复 / 5秒|移动速度|精简|物理|施法|治疗|坦克|选择适合当前天赋配置的属性。|角色",
    zhTW = "力量|敏捷|耐力|智力|精神|近戰|遠程|法術|致命一擊|命中|加速|攻擊強度|神聖|火焰|自然|冰霜|暗影|秘法|法術能量|治療能量|法術穿透|護甲穿透|主手|副手|熟練|護甲|防禦|閃躲|招架|格擋|格擋值|抗性|法力恢復 / 秒|施法時法力恢復 / 秒|法力恢復 / 5秒|施法時法力恢復 / 5秒|移動速度|精簡|物理|施法|治療|坦克|選擇適合目前天賦配置的屬性。|角色",
}
vocabulary.enGB = vocabulary.enUS
vocabulary.esMX = vocabulary.esES
local healthRegenLabels = {
    enUS = { "Health Regen / sec", "HP/s" },
    deDE = { "Lebensregeneration / Sek.", "LP/s" },
    esES = { "Regeneración de salud / s", "PS/s" },
    frFR = { "Régénération de vie / s", "PV/s" },
    itIT = { "Rigenerazione salute / sec", "Sal/s" },
    ptBR = { "Regeneração de vida / s", "Vida/s" },
    ruRU = { "Восстановление здоровья / сек", "Здор/с" },
    koKR = { "생명력 회복 / 초", "생명력/초" },
    zhCN = { "生命恢复 / 秒", "生命/秒" },
    zhTW = { "生命恢復 / 秒", "生命/秒" },
}
healthRegenLabels.enGB = healthRegenLabels.enUS
healthRegenLabels.esMX = healthRegenLabels.esES
local function Parts(text)
    local result = {}
    for part in text:gmatch("[^|]+") do result[#result + 1] = part end
    return result
end
local componentKeys = Parts(vocabularyKeys)
local localeComponents = {}
for locale, words in pairs(vocabulary) do
    local components = {}
    for index, word in ipairs(Parts(words)) do components[componentKeys[index]] = word end
    localeComponents[locale] = components
    local labels = F.labels[locale] or {}
    F.labels[locale] = labels
    for _, rows in pairs(F.rows) do
        for _, row in ipairs(rows) do
            local key = row.key
            local text = key == "HealthRegen" and healthRegenLabels[locale][1] or components[key]
            if not text then
                local mode, stat = key:match("^(Melee)(.+)$")
                if not mode then mode, stat = key:match("^(Ranged)(.+)$") end
                if not mode then mode, stat = key:match("^(Spell)(.+)$") end
                if not mode then mode, stat = key:match("^(Offhand)(.+)$") end
                if mode and components[stat] then text = components[stat] .. " (" .. components[mode] .. ")" end
                local school = key:match("^SpellPower(.+)$")
                if school and components[school] then text = components.SpellPower .. " (" .. components[school] .. ")" end
                local resistance = key:match("^(.+)Resistance$")
                if resistance and components[resistance] then text = components.Resistance .. " (" .. components[resistance] .. ")" end
                local hand = key:match("^(.+)Expertise$")
                if hand and components[hand] then text = components.Expertise .. " (" .. components[hand] .. ")" end
            end
            labels[row.label] = (locale == "enUS" or locale == "enGB") and row.label or (labels[row.label] or text)
        end
    end
    for _, key in ipairs({ "Compact", "Physical", "Caster", "Healer", "Tank", "Character" }) do labels[key] = components[key] end
    labels["Select individual stats for your build."] = components.Summary
end

local function Abbreviate(text)
    local out, count = {}, 0
    for character in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        if not character:match("%s") then
            count = count + 1
            out[count] = character
            if count == 3 then break end
        end
    end
    return table.concat(out)
end
F.shortLabels = {}
local secondUnits = {}
function F.RateSuffix(locale, seconds)
    local unit = secondUnits[locale] or "s"
    return (seconds == 5 and "/5" or "/") .. unit
end
for locale, components in pairs(localeComponents) do
    local labels, owners = {}, {}
    F.shortLabels[locale] = labels
    local seconds = locale == "ruRU" and "с" or ((locale == "zhCN" or locale == "zhTW") and "秒" or (locale == "koKR" and "초" or "s"))
    secondUnits[locale] = seconds
    for _, rows in pairs(F.rows) do
        for _, row in ipairs(rows) do
            local key = row.key
            local short = key == "HealthRegen" and healthRegenLabels[locale][2]
                or key == "HealthRegenHP5" and (healthRegenLabels[locale][2]:gsub("/", "/5"))
                or components[key] and Abbreviate(components[key])
            local mode, stat = key:match("^(Melee)(.+)$")
            if not mode then mode, stat = key:match("^(Ranged)(.+)$") end
            if not mode then mode, stat = key:match("^(Spell)(.+)$") end
            if not mode then mode, stat = key:match("^(Offhand)(.+)$") end
            if mode and components[stat] then short = Abbreviate(components[stat]) .. " " .. Abbreviate(components[mode]) end
            local school = key:match("^SpellPower(.+)$")
            if school then short = Abbreviate(components.SpellPower) .. " " .. Abbreviate(components[school]) end
            local resistance = key:match("^(.+)Resistance$")
            if resistance then short = Abbreviate(components.Resistance) .. " " .. Abbreviate(components[resistance]) end
            local hand = key:match("^(.+)Expertise$")
            if hand then short = Abbreviate(components.Expertise) .. " " .. Abbreviate(components[hand]) end
            if key:match("ManaRegen") then
                local casting = key:match("^Casting") and (Abbreviate(components.Spell) .. " ") or ""
                short = casting .. Abbreviate(components.ManaRegen) .. "/" .. (key:match("MP5$") and "5" or "") .. seconds
            end
            short = short or F.labels[locale][row.label]
            if owners[short] then
                -- Full localized labels retain meaning when abbreviations collide.
                labels[owners[short]] = F.labels[locale][owners[short]]
                labels[row.label] = F.labels[locale][row.label]
            else
                owners[short] = row.label
                labels[row.label] = short
            end
        end
    end
end
function F.ShortLabel(label, locale)
    local labels = F.shortLabels[locale]
    return labels and labels[label] or nil
end
local utilityLabels = {
    enUS = { "Utility", "Show Utility Stats", "Character stats and gear HUD for WoW Forever. Open Settings to choose a layout and visible stats." },
    deDE = { "Weitere Werte", "Weitere Werte anzeigen", "Charakterwerte und Ausrüstung für WoW Forever. Öffne die Einstellungen, um Layout und sichtbare Werte auszuwählen." },
    esES = { "Utilidad", "Mostrar utilidad", "Panel de estadísticas y equipo para WoW Forever. Abre los ajustes para elegir el diseño y las estadísticas visibles." },
    frFR = { "Utilitaires", "Afficher les utilitaires", "Affichage des caractéristiques et de l’équipement pour WoW Forever. Ouvrez les paramètres pour choisir la disposition et les caractéristiques visibles." },
    itIT = { "Utilità", "Mostra utilità", "Pannello di statistiche ed equipaggiamento per WoW Forever. Apri le impostazioni per scegliere la disposizione e le statistiche visibili." },
    ptBR = { "Utilidade", "Mostrar utilidade", "Painel de atributos e equipamentos para WoW Forever. Abra as configurações para escolher o layout e os atributos visíveis." },
    ruRU = { "Дополнительные", "Показывать дополнительные", "Характеристики персонажа и экипировка в WoW Forever. Открой настройки, чтобы выбрать расположение и видимые характеристики." },
    koKR = { "유틸리티", "유틸리티 능력치 표시", "WoW Forever의 캐릭터 능력치 및 장비 표시창입니다. 설정에서 배치와 표시할 능력치를 선택하세요." },
    zhCN = { "辅助属性", "显示辅助属性", "WoW Forever角色属性与装备面板。打开设置以选择布局和显示的属性。" },
    zhTW = { "輔助屬性", "顯示輔助屬性", "WoW Forever角色屬性與裝備面板。開啟設定以選擇版面配置和顯示的屬性。" },
}
utilityLabels.enGB = utilityLabels.enUS
utilityLabels.esMX = utilityLabels.esES
for locale, labels in pairs(utilityLabels) do
    F.labels[locale]["Utility"] = labels[1]
    F.labels[locale]["Show Utility Stats"] = labels[2]
    F.labels[locale]["Character stats and gear HUD for WoW Forever. Open Settings to choose a layout and visible stats."] = labels[3]
end
local presetSummaries = {
    enUS = { "Class essentials; choose a role preset for a hybrid build.", "Attack power, crit, hit and haste; ranged stats for Hunters.", "Spell crit, hit, haste and your class's spell schools.", "Healing power, mana regeneration, spell crit and haste.", "Armor, defense and avoidance, plus melee hit and expertise." },
    ruRU = { "Основное для класса; для гибридного билда выбери пресет роли.", "Сила атаки, крит, меткость и скорость; у охотников — дальний бой.", "Крит, меткость, скорость и школы магии твоего класса.", "Сила исцеления, восстановление маны, крит и скорость заклинаний.", "Броня, защита и уклонение от атак, а также меткость и мастерство." },
    deDE = { "Grundwerte deiner Klasse; wähle für Hybrid-Builds eine Rollenvorlage.", "Angriffskraft, Krit, Trefferchance und Tempo; Fernkampfwerte für Jäger.", "Zauberkrit, Trefferchance, Tempo und die Zauberschulen deiner Klasse.", "Heilungskraft, Manaregeneration, Zauberkrit und Tempo.", "Rüstung, Verteidigung und Vermeidung sowie Nahkampftrefferchance und Waffenkunde." },
    esES = { "Estadísticas básicas de tu clase; elige un rol para una configuración híbrida.", "Poder de ataque, crítico, golpe y celeridad; valores a distancia para cazadores.", "Crítico, golpe, celeridad y escuelas de magia de tu clase.", "Poder de sanación, regeneración de maná, crítico y celeridad de hechizos.", "Armadura, defensa y evasión, junto con golpe cuerpo a cuerpo y pericia." },
    frFR = { "L’essentiel de votre classe ; choisissez un rôle pour une configuration hybride.", "Puissance d’attaque, critique, toucher et hâte ; valeurs à distance pour les chasseurs.", "Critique, toucher, hâte des sorts et écoles de magie de votre classe.", "Puissance des soins, régénération du mana, critique et hâte des sorts.", "Armure, défense et évitement, avec toucher en mêlée et expertise." },
    itIT = { "Statistiche essenziali della classe; scegli un ruolo per una configurazione ibrida.", "Potenza d’attacco, critico, impatto e celerità; statistiche a distanza per i Cacciatori.", "Critico, impatto, celerità e scuole magiche della tua classe.", "Potenza di cura, rigenerazione del mana, critico e celerità degli incantesimi.", "Armatura, difesa ed elusione, più impatto in mischia e perizia." },
    ptBR = { "Atributos essenciais da classe; escolha um papel para uma configuração híbrida.", "Poder de ataque, crítico, acerto e aceleração; atributos à distância para Caçadores.", "Crítico, acerto, aceleração e escolas de magia da sua classe.", "Poder de cura, regeneração de mana, crítico e aceleração de feitiços.", "Armadura, defesa e evasão, além de acerto corpo a corpo e aptidão." },
    koKR = { "직업의 기본 능력치입니다. 혼합 빌드는 역할별 구성을 선택하세요.", "전투력, 치명타, 적중, 가속입니다. 사냥꾼은 원거리 능력치를 사용합니다.", "주문 치명타, 적중, 가속과 직업별 마법 계열입니다.", "치유력, 마나 회복, 주문 치명타와 가속입니다.", "방어도, 방어 숙련, 공격 회피와 근접 적중 및 숙련입니다." },
    zhCN = { "职业基础属性；混合流派请选择角色预设。", "攻击强度、爆击、命中与急速；猎人使用远程属性。", "法术爆击、命中、急速与当前职业的法术系别。", "治疗强度、法力回复、法术爆击与急速。", "护甲、防御与免伤属性，以及近战命中和精准。" },
    zhTW = { "職業基礎屬性；混合流派請選擇角色預設。", "攻擊強度、致命一擊、命中與加速；獵人使用遠程屬性。", "法術致命一擊、命中、加速與目前職業的法術系別。", "治療能量、法力恢復、法術致命一擊與加速。", "護甲、防禦與免傷屬性，以及近戰命中和熟練。" },
}
presetSummaries.enGB = presetSummaries.enUS
presetSummaries.esMX = presetSummaries.esES
for locale, translated in pairs(presetSummaries) do
    for index, id in ipairs(F.presets.order) do F.labels[locale][summaries[id]] = translated[index] end
end
local characterProfileLabels = {
    enUS = { "Return to character settings...", "Make this character independent...", "Shared with %d characters", "Every existing and future character uses these settings." },
    ruRU = { "Вернуться к настройкам персонажа...", "Сделать настройки персонажа отдельными...", "Общие для %d персонажей", "Эти настройки используются всеми нынешними и будущими персонажами." },
    deDE = { "Zu Charaktereinstellungen zurückkehren...", "Diesen Charakter unabhängig machen...", "Mit %d Charakteren geteilt", "Alle bestehenden und zukünftigen Charaktere verwenden diese Einstellungen." },
    esES = { "Volver a los ajustes del personaje...", "Usar ajustes independientes para este personaje...", "Compartido con %d personajes", "Todos los personajes actuales y futuros usan estos ajustes." },
    frFR = { "Revenir aux paramètres du personnage...", "Rendre ce personnage indépendant...", "Partagé avec %d personnages", "Tous les personnages actuels et futurs utilisent ces paramètres." },
    itIT = { "Torna alle impostazioni del personaggio...", "Rendi indipendente questo personaggio...", "Condiviso con %d personaggi", "Tutti i personaggi attuali e futuri usano queste impostazioni." },
    ptBR = { "Voltar às configurações do personagem...", "Tornar este personagem independente...", "Compartilhado com %d personagens", "Todos os personagens atuais e futuros usam estas configurações." },
    koKR = { "캐릭터 설정으로 돌아가기...", "이 캐릭터의 설정을 독립시키기...", "캐릭터 %d명과 공유", "현재와 향후 모든 캐릭터가 이 설정을 사용합니다." },
    zhCN = { "返回角色设置...", "让此角色使用独立设置...", "与%d个角色共享", "所有现有和未来的角色都使用这些设置。" },
    zhTW = { "返回角色設定...", "讓此角色使用獨立設定...", "與%d個角色共用", "所有現有和未來的角色都使用這些設定。" },
}
characterProfileLabels.enGB = characterProfileLabels.enUS
characterProfileLabels.esMX = characterProfileLabels.esES
for locale, labels in pairs(characterProfileLabels) do
    for index, key in ipairs(characterProfileLabels.enUS) do F.labels[locale][key] = labels[index] end
end
F.textOverrides = {
    ["Changes affect every character and specialization."] = "Changes affect every character.",
    ["Changes affect %d specializations."] = "Changes affect %d characters.",
    ["Return to specialization settings before changing assignments."] = "Return to character settings before changing assignments.",
    ["All known specializations already use these settings."] = "All known characters already use these settings.",
    ["Visit another specialization or character before copying or sharing settings."] = "Visit another character before copying or sharing settings.",
    ["Return to specialization settings..."] = "Return to character settings...",
    ["Make this specialization independent..."] = "Make this character independent...",
    ["Give \"%s\" its own copy of these settings? Future changes will no longer affect the other specializations."] = "Give \"%s\" its own copy of these settings? Future changes will no longer affect the other characters.",
    ["Return to specialization settings? Previous assignments will become active again. Account-wide settings will be kept."] = "Return to character settings? Previous assignments will become active again. Account-wide settings will be kept.",
    ["Shared with %d specializations"] = "Shared with %d characters",
    ["Use the shared settings from \"%s\" for \"%s\"? They are already shared by %d specializations; future changes will affect all %d."] = "Use the shared settings from \"%s\" for \"%s\"? They are already shared by %d characters; future changes will affect all %d.",
    ["Every existing and future specialization uses these settings."] = "Every existing and future character uses these settings.",
    ["Import selected sections as new account-wide settings? Existing specialization assignments and unselected settings will stay unchanged."] = "Import selected sections as new account-wide settings? Existing character assignments and unselected settings will stay unchanged.",
    ["Recover \"%s\" as new account-wide settings? The saved source, current setup and specialization assignments will be kept."] = "Recover \"%s\" as new account-wide settings? The saved source, current setup and character assignments will be kept.",
    ["Recover \"%s\" as a separate copy for \"%s\"? The saved source, current setup and other specializations will be kept."] = "Recover \"%s\" as a separate copy for \"%s\"? The saved source, current setup and other characters will be kept.",
    ["Use the saved account-wide settings everywhere? Existing specialization assignments will be kept."] = "Use the saved account-wide settings everywhere? Existing character assignments will be kept.",
    ["Create account-wide settings from \"%s\"? Every existing and future character and specialization will use them. Existing specialization assignments will be kept."] = "Create account-wide settings from \"%s\"? Every existing and future character will use them. Existing character assignments will be kept.",
    ["Reset account-wide settings to defaults? This affects every existing and future character and specialization."] = "Reset account-wide settings to defaults? This affects every existing and future character.",
    ["Delete the saved account-wide settings? Specialization assignments will stay unchanged."] = "Delete the saved account-wide settings? Character assignments will stay unchanged.",
    ["Delete %d unused settings records? Settings used by a specialization, saved account-wide settings, starting settings, or fallback settings will be kept."] = "Delete %d unused settings records? Settings used by a character, saved account-wide settings, starting settings, or fallback settings will be kept.",
    ["Import compatible SwiftStats settings as new account-wide settings? Existing specialization assignments, other profiles, account settings, and SwiftStats data will stay unchanged."] = "Import compatible SwiftStats settings as new account-wide settings? Existing character assignments, other profiles, account settings, and SwiftStats data will stay unchanged.",
    ["Import compatible SwiftStats settings into a new profile for the current character and specialization? Existing profiles, other assignments, account settings, and SwiftStats data will stay unchanged."] = "Import compatible SwiftStats settings into a new profile for the current character? Existing profiles, other assignments, account settings, and SwiftStats data will stay unchanged.",
    ["Reset corrupted StatsPro data? This permanently removes every profile, character and specialization assignment, role template, account setting, and saved position."] = "Reset corrupted StatsPro data? This permanently removes every profile, character assignment, role template, account setting, and saved position.",
    ["Reset all StatsPro data? This permanently removes every profile, character and specialization assignment, role template, account setting, and saved position. SwiftStats data will stay unchanged."] = "Reset all StatsPro data? This permanently removes every profile, character assignment, role template, account setting, and saved position. SwiftStats data will stay unchanged.",
}
local profilePromptKeys = {
    "Changes affect every character.",
    "Changes affect %d characters.",
    "Return to character settings before changing assignments.",
    "All known characters already use these settings.",
    "Visit another character before copying or sharing settings.",
    "Return to character settings...",
    "Make this character independent...",
    "Give \"%s\" its own copy of these settings? Future changes will no longer affect the other characters.",
    "Return to character settings? Previous assignments will become active again. Account-wide settings will be kept.",
    "Shared with %d characters",
    "Use the shared settings from \"%s\" for \"%s\"? They are already shared by %d characters; future changes will affect all %d.",
    "Every existing and future character uses these settings.",
    "Import selected sections as new account-wide settings? Existing character assignments and unselected settings will stay unchanged.",
    "Recover \"%s\" as new account-wide settings? The saved source, current setup and character assignments will be kept.",
    "Recover \"%s\" as a separate copy for \"%s\"? The saved source, current setup and other characters will be kept.",
    "Use the saved account-wide settings everywhere? Existing character assignments will be kept.",
    "Create account-wide settings from \"%s\"? Every existing and future character will use them. Existing character assignments will be kept.",
    "Reset account-wide settings to defaults? This affects every existing and future character.",
    "Delete the saved account-wide settings? Character assignments will stay unchanged.",
    "Delete %d unused settings records? Settings used by a character, saved account-wide settings, starting settings, or fallback settings will be kept.",
    "Import compatible SwiftStats settings as new account-wide settings? Existing character assignments, other profiles, account settings, and SwiftStats data will stay unchanged.",
    "Import compatible SwiftStats settings into a new profile for the current character? Existing profiles, other assignments, account settings, and SwiftStats data will stay unchanged.",
    "Reset corrupted StatsPro data? This permanently removes every profile, character assignment, role template, account setting, and saved position.",
    "Reset all StatsPro data? This permanently removes every profile, character assignment, role template, account setting, and saved position. SwiftStats data will stay unchanged.",
    "Collecting 10 out-of-combat samples, then fight a creature to test combat.",
}
local translatedProfilePrompts = {
    enUS = profilePromptKeys,
    ruRU = {
        "Изменения затронут всех персонажей.",
        "Изменения затронут %d персонажей.",
        "Вернись к настройкам персонажа перед изменением назначений.",
        "Все известные персонажи уже используют эти настройки.",
        "Зайди на другого персонажа перед копированием или объединением настроек.",
        "Вернуться к настройкам персонажа...",
        "Сделать настройки персонажа отдельными...",
        "Создать отдельную копию настроек для \"%s\"? Будущие изменения больше не затронут других персонажей.",
        "Вернуться к настройкам персонажей? Предыдущие назначения снова станут активными. Общие настройки учетной записи сохранятся.",
        "Общие для %d персонажей",
        "Использовать настройки \"%s\" для \"%s\"? Они уже общие для %d персонажей; будущие изменения затронут всех %d.",
        "Эти настройки используются всеми нынешними и будущими персонажами.",
        "Импортировать выбранные разделы как новые общие настройки учетной записи? Назначения персонажей и невыбранные настройки останутся прежними.",
        "Восстановить \"%s\" как новые общие настройки учетной записи? Источник, текущие настройки и назначения персонажей сохранятся.",
        "Восстановить \"%s\" отдельной копией для \"%s\"? Источник, текущие настройки и другие персонажи останутся без изменений.",
        "Использовать сохраненные общие настройки везде? Назначения персонажей сохранятся.",
        "Создать общие настройки учетной записи из \"%s\"? Их будут использовать все нынешние и будущие персонажи. Прежние назначения сохранятся.",
        "Сбросить общие настройки учетной записи? Это затронет всех нынешних и будущих персонажей.",
        "Удалить сохраненные общие настройки учетной записи? Назначения персонажей останутся прежними.",
        "Удалить %d неиспользуемых записей настроек? Используемые персонажами, общие, начальные и резервные настройки сохранятся.",
        "Импортировать совместимые настройки SwiftStats как новые общие настройки учетной записи? Назначения персонажей, другие профили, настройки учетной записи и данные SwiftStats останутся прежними.",
        "Импортировать совместимые настройки SwiftStats в новый профиль текущего персонажа? Существующие профили, другие назначения, настройки учетной записи и данные SwiftStats останутся прежними.",
        "Сбросить поврежденные данные StatsPro? Это навсегда удалит все профили, назначения персонажей, шаблоны ролей, настройки учетной записи и сохраненные позиции.",
        "Сбросить все данные StatsPro? Это навсегда удалит все профили, назначения персонажей, шаблоны ролей, настройки учетной записи и сохраненные позиции. Данные SwiftStats останутся прежними.",
        "Собираем 10 замеров вне боя, затем сразись с существом для проверки в бою.",
    },
    deDE = {
        "Änderungen betreffen jeden Charakter.",
        "Änderungen betreffen %d Charaktere.",
        "Kehre vor der Änderung von Zuweisungen zu den Charaktereinstellungen zurück.",
        "Alle bekannten Charaktere verwenden diese Einstellungen bereits.",
        "Besuche vor dem Kopieren oder Teilen einen anderen Charakter.",
        "Zu Charaktereinstellungen zurückkehren...",
        "Diesen Charakter unabhängig machen...",
        "Eigene Kopie dieser Einstellungen für \"%s\" erstellen? Künftige Änderungen betreffen die anderen Charaktere nicht mehr.",
        "Zu Charaktereinstellungen zurückkehren? Frühere Zuweisungen werden wieder aktiv. Accountweite Einstellungen bleiben erhalten.",
        "Mit %d Charakteren geteilt",
        "Geteilte Einstellungen von \"%s\" für \"%s\" verwenden? Bereits %d Charaktere teilen sie; künftige Änderungen betreffen alle %d.",
        "Alle bestehenden und zukünftigen Charaktere verwenden diese Einstellungen.",
        "Ausgewählte Bereiche als neue accountweite Einstellungen importieren? Charakterzuweisungen und nicht ausgewählte Einstellungen bleiben unverändert.",
        "\"%s\" als neue accountweite Einstellungen wiederherstellen? Gespeicherte Quelle, aktuelle Einstellungen und Charakterzuweisungen bleiben erhalten.",
        "\"%s\" als separate Kopie für \"%s\" wiederherstellen? Gespeicherte Quelle, aktuelle Einstellungen und andere Charaktere bleiben erhalten.",
        "Gespeicherte accountweite Einstellungen überall verwenden? Charakterzuweisungen bleiben erhalten.",
        "Accountweite Einstellungen aus \"%s\" erstellen? Alle bestehenden und zukünftigen Charaktere verwenden sie. Bisherige Charakterzuweisungen bleiben erhalten.",
        "Accountweite Einstellungen zurücksetzen? Dies betrifft alle bestehenden und zukünftigen Charaktere.",
        "Gespeicherte accountweite Einstellungen löschen? Charakterzuweisungen bleiben unverändert.",
        "%d ungenutzte Einstellungsdatensätze löschen? Von Charakteren verwendete, accountweite, Start- und Fallback-Einstellungen bleiben erhalten.",
        "Kompatible SwiftStats-Einstellungen als neue accountweite Einstellungen importieren? Charakterzuweisungen, andere Profile, Account-Einstellungen und SwiftStats-Daten bleiben unverändert.",
        "Kompatible SwiftStats-Einstellungen in ein neues Profil für diesen Charakter importieren? Bestehende Profile, andere Zuweisungen, Account-Einstellungen und SwiftStats-Daten bleiben unverändert.",
        "Beschädigte StatsPro-Daten zurücksetzen? Dies löscht dauerhaft alle Profile, Charakterzuweisungen, Rollenvorlagen, Account-Einstellungen und gespeicherten Positionen.",
        "Alle StatsPro-Daten zurücksetzen? Dies löscht dauerhaft alle Profile, Charakterzuweisungen, Rollenvorlagen, Account-Einstellungen und gespeicherten Positionen. SwiftStats-Daten bleiben unverändert.",
        "10 Stichproben außerhalb des Kampfes werden gesammelt. Kämpfe danach gegen eine Kreatur für den Kampftest.",
    },
    esES = {
        "Los cambios afectan a todos los personajes.",
        "Los cambios afectan a %d personajes.",
        "Vuelve a los ajustes del personaje antes de cambiar asignaciones.",
        "Todos los personajes conocidos ya usan estos ajustes.",
        "Entra con otro personaje antes de copiar o compartir ajustes.",
        "Volver a los ajustes del personaje...",
        "Usar ajustes independientes para este personaje...",
        "¿Crear una copia de estos ajustes para \"%s\"? Los cambios futuros ya no afectarán a los demás personajes.",
        "¿Volver a los ajustes de personaje? Se reactivarán las asignaciones anteriores. Se conservarán los ajustes de cuenta.",
        "Compartido con %d personajes",
        "¿Usar los ajustes de \"%s\" para \"%s\"? Ya los comparten %d personajes; los cambios futuros afectarán a los %d.",
        "Todos los personajes actuales y futuros usan estos ajustes.",
        "¿Importar las secciones seleccionadas como nuevos ajustes de cuenta? Las asignaciones de personajes y los ajustes no seleccionados no cambiarán.",
        "¿Recuperar \"%s\" como nuevos ajustes de cuenta? Se conservarán la fuente, la configuración actual y las asignaciones de personajes.",
        "¿Recuperar \"%s\" como copia independiente para \"%s\"? Se conservarán la fuente, la configuración actual y los demás personajes.",
        "¿Usar los ajustes de cuenta guardados en todas partes? Se conservarán las asignaciones de personajes.",
        "¿Crear ajustes de cuenta a partir de \"%s\"? Los usarán todos los personajes actuales y futuros. Se conservarán las asignaciones anteriores.",
        "¿Restablecer los ajustes de cuenta? Esto afecta a todos los personajes actuales y futuros.",
        "¿Eliminar los ajustes de cuenta guardados? Las asignaciones de personajes no cambiarán.",
        "¿Eliminar %d registros de ajustes sin usar? Se conservarán los usados por personajes, los de cuenta, los iniciales y los de respaldo.",
        "¿Importar ajustes compatibles de SwiftStats como nuevos ajustes de cuenta? Las asignaciones de personajes, otros perfiles, los ajustes de cuenta y los datos de SwiftStats no cambiarán.",
        "¿Importar ajustes compatibles de SwiftStats en un nuevo perfil para este personaje? Los perfiles existentes, otras asignaciones, los ajustes de cuenta y los datos de SwiftStats no cambiarán.",
        "¿Restablecer los datos dañados de StatsPro? Esto elimina permanentemente todos los perfiles, asignaciones de personajes, plantillas de rol, ajustes de cuenta y posiciones guardadas.",
        "¿Restablecer todos los datos de StatsPro? Esto elimina permanentemente todos los perfiles, asignaciones de personajes, plantillas de rol, ajustes de cuenta y posiciones guardadas. Los datos de SwiftStats no cambiarán.",
        "Se recopilan 10 muestras fuera de combate. Después, lucha contra una criatura para probar el combate.",
    },
    frFR = {
        "Les modifications affectent tous les personnages.",
        "Les modifications affectent %d personnages.",
        "Revenez aux paramètres du personnage avant de modifier les affectations.",
        "Tous les personnages connus utilisent déjà ces paramètres.",
        "Connectez un autre personnage avant de copier ou partager les paramètres.",
        "Revenir aux paramètres du personnage...",
        "Rendre ce personnage indépendant...",
        "Créer une copie de ces paramètres pour \"%s\" ? Les modifications futures n’affecteront plus les autres personnages.",
        "Revenir aux paramètres des personnages ? Les affectations précédentes seront réactivées. Les paramètres du compte seront conservés.",
        "Partagé avec %d personnages",
        "Utiliser les paramètres de \"%s\" pour \"%s\" ? Ils sont déjà partagés par %d personnages ; les modifications futures affecteront les %d.",
        "Tous les personnages actuels et futurs utilisent ces paramètres.",
        "Importer les sections sélectionnées comme nouveaux paramètres du compte ? Les affectations des personnages et les paramètres non sélectionnés resteront inchangés.",
        "Récupérer \"%s\" comme nouveaux paramètres du compte ? La source, la configuration actuelle et les affectations des personnages seront conservées.",
        "Récupérer \"%s\" comme copie distincte pour \"%s\" ? La source, la configuration actuelle et les autres personnages seront conservés.",
        "Utiliser partout les paramètres du compte enregistrés ? Les affectations des personnages seront conservées.",
        "Créer des paramètres du compte à partir de \"%s\" ? Tous les personnages actuels et futurs les utiliseront. Les affectations précédentes seront conservées.",
        "Réinitialiser les paramètres du compte ? Cela affecte tous les personnages actuels et futurs.",
        "Supprimer les paramètres du compte enregistrés ? Les affectations des personnages resteront inchangées.",
        "Supprimer %d enregistrements inutilisés ? Les paramètres utilisés par les personnages, ceux du compte, les paramètres initiaux et de secours seront conservés.",
        "Importer les paramètres compatibles de SwiftStats comme nouveaux paramètres du compte ? Les affectations des personnages, autres profils, paramètres du compte et données SwiftStats resteront inchangés.",
        "Importer les paramètres compatibles de SwiftStats dans un nouveau profil pour ce personnage ? Les profils existants, autres affectations, paramètres du compte et données SwiftStats resteront inchangés.",
        "Réinitialiser les données StatsPro corrompues ? Cela supprime définitivement tous les profils, affectations des personnages, modèles de rôles, paramètres du compte et positions enregistrées.",
        "Réinitialiser toutes les données StatsPro ? Cela supprime définitivement tous les profils, affectations des personnages, modèles de rôles, paramètres du compte et positions enregistrées. Les données SwiftStats resteront inchangées.",
        "Collecte de 10 échantillons hors combat. Combattez ensuite une créature pour tester le combat.",
    },
    itIT = {
        "Le modifiche interessano tutti i personaggi.",
        "Le modifiche interessano %d personaggi.",
        "Torna alle impostazioni del personaggio prima di modificare le assegnazioni.",
        "Tutti i personaggi conosciuti usano già queste impostazioni.",
        "Accedi con un altro personaggio prima di copiare o condividere le impostazioni.",
        "Torna alle impostazioni del personaggio...",
        "Rendi indipendente questo personaggio...",
        "Creare una copia di queste impostazioni per \"%s\"? Le modifiche future non interesseranno più gli altri personaggi.",
        "Tornare alle impostazioni dei personaggi? Le assegnazioni precedenti torneranno attive. Le impostazioni dell’account saranno conservate.",
        "Condiviso con %d personaggi",
        "Usare le impostazioni di \"%s\" per \"%s\"? Sono già condivise da %d personaggi; le modifiche future interesseranno tutti e %d.",
        "Tutti i personaggi attuali e futuri usano queste impostazioni.",
        "Importare le sezioni selezionate come nuove impostazioni dell’account? Le assegnazioni dei personaggi e le impostazioni non selezionate resteranno invariate.",
        "Recuperare \"%s\" come nuove impostazioni dell’account? La fonte, la configurazione attuale e le assegnazioni dei personaggi saranno conservate.",
        "Recuperare \"%s\" come copia separata per \"%s\"? La fonte, la configurazione attuale e gli altri personaggi saranno conservati.",
        "Usare ovunque le impostazioni dell’account salvate? Le assegnazioni dei personaggi saranno conservate.",
        "Creare impostazioni dell’account da \"%s\"? Tutti i personaggi attuali e futuri le useranno. Le assegnazioni precedenti saranno conservate.",
        "Ripristinare le impostazioni dell’account? Questo interessa tutti i personaggi attuali e futuri.",
        "Eliminare le impostazioni dell’account salvate? Le assegnazioni dei personaggi resteranno invariate.",
        "Eliminare %d registrazioni inutilizzate? Le impostazioni usate dai personaggi, quelle dell’account, quelle iniziali e di riserva saranno conservate.",
        "Importare le impostazioni compatibili di SwiftStats come nuove impostazioni dell’account? Le assegnazioni dei personaggi, gli altri profili, le impostazioni dell’account e i dati di SwiftStats resteranno invariati.",
        "Importare le impostazioni compatibili di SwiftStats in un nuovo profilo per questo personaggio? I profili esistenti, le altre assegnazioni, le impostazioni dell’account e i dati di SwiftStats resteranno invariati.",
        "Ripristinare i dati danneggiati di StatsPro? Questo elimina definitivamente tutti i profili, le assegnazioni dei personaggi, i modelli di ruolo, le impostazioni dell’account e le posizioni salvate.",
        "Ripristinare tutti i dati di StatsPro? Questo elimina definitivamente tutti i profili, le assegnazioni dei personaggi, i modelli di ruolo, le impostazioni dell’account e le posizioni salvate. I dati di SwiftStats resteranno invariati.",
        "Raccolta di 10 campioni fuori combattimento. Poi combatti contro una creatura per verificare il comportamento in combattimento.",
    },
    ptBR = {
        "As alterações afetam todos os personagens.",
        "As alterações afetam %d personagens.",
        "Volte às configurações do personagem antes de alterar atribuições.",
        "Todos os personagens conhecidos já usam estas configurações.",
        "Acesse outro personagem antes de copiar ou compartilhar configurações.",
        "Voltar às configurações do personagem...",
        "Tornar este personagem independente...",
        "Criar uma cópia destas configurações para \"%s\"? Alterações futuras não afetarão mais os outros personagens.",
        "Voltar às configurações dos personagens? As atribuições anteriores voltarão a ficar ativas. As configurações da conta serão mantidas.",
        "Compartilhado com %d personagens",
        "Usar as configurações de \"%s\" para \"%s\"? Elas já são compartilhadas por %d personagens; alterações futuras afetarão todos os %d.",
        "Todos os personagens atuais e futuros usam estas configurações.",
        "Importar as seções selecionadas como novas configurações da conta? As atribuições dos personagens e as configurações não selecionadas ficarão inalteradas.",
        "Recuperar \"%s\" como novas configurações da conta? A fonte, a configuração atual e as atribuições dos personagens serão mantidas.",
        "Recuperar \"%s\" como cópia separada para \"%s\"? A fonte, a configuração atual e os outros personagens serão mantidos.",
        "Usar as configurações salvas da conta em todos os personagens? As atribuições dos personagens serão mantidas.",
        "Criar configurações da conta a partir de \"%s\"? Todos os personagens atuais e futuros as usarão. As atribuições anteriores serão mantidas.",
        "Restaurar as configurações da conta? Isso afeta todos os personagens atuais e futuros.",
        "Excluir as configurações salvas da conta? As atribuições dos personagens ficarão inalteradas.",
        "Excluir %d registros de configurações sem uso? Serão mantidas as configurações usadas por personagens, as da conta, as iniciais e as de reserva.",
        "Importar configurações compatíveis do SwiftStats como novas configurações da conta? As atribuições dos personagens, outros perfis, configurações da conta e dados do SwiftStats ficarão inalterados.",
        "Importar configurações compatíveis do SwiftStats em um novo perfil para este personagem? Os perfis existentes, outras atribuições, configurações da conta e dados do SwiftStats ficarão inalterados.",
        "Restaurar dados corrompidos do StatsPro? Isso remove permanentemente todos os perfis, atribuições de personagens, modelos de papel, configurações da conta e posições salvas.",
        "Restaurar todos os dados do StatsPro? Isso remove permanentemente todos os perfis, atribuições de personagens, modelos de papel, configurações da conta e posições salvas. Os dados do SwiftStats ficarão inalterados.",
        "Coletando 10 amostras fora de combate. Depois, lute contra uma criatura para testar o combate.",
    },
    koKR = {
        "변경 사항이 모든 캐릭터에 적용됩니다.",
        "변경 사항이 캐릭터 %d명에 적용됩니다.",
        "할당을 변경하기 전에 캐릭터 설정으로 돌아가세요.",
        "알려진 모든 캐릭터가 이미 이 설정을 사용합니다.",
        "설정을 복사하거나 공유하기 전에 다른 캐릭터로 접속하세요.",
        "캐릭터 설정으로 돌아가기...",
        "이 캐릭터의 설정을 독립시키기...",
        "\"%s\"에 이 설정의 독립된 사본을 만드시겠습니까? 이후 변경은 다른 캐릭터에 적용되지 않습니다.",
        "캐릭터 설정으로 돌아가시겠습니까? 이전 할당이 다시 활성화됩니다. 계정 전체 설정은 유지됩니다.",
        "캐릭터 %d명과 공유",
        "\"%s\"의 공유 설정을 \"%s\"에 사용하시겠습니까? 이미 캐릭터 %d명이 공유하며 이후 변경은 %d명 모두에 적용됩니다.",
        "현재와 향후 모든 캐릭터가 이 설정을 사용합니다.",
        "선택한 항목을 새 계정 전체 설정으로 가져오시겠습니까? 캐릭터 할당과 선택하지 않은 설정은 변경되지 않습니다.",
        "\"%s\"을 새 계정 전체 설정으로 복구하시겠습니까? 저장된 원본, 현재 구성과 캐릭터 할당은 유지됩니다.",
        "\"%s\"을 \"%s\"의 별도 사본으로 복구하시겠습니까? 저장된 원본, 현재 구성과 다른 캐릭터는 유지됩니다.",
        "저장된 계정 전체 설정을 모든 곳에 사용하시겠습니까? 캐릭터 할당은 유지됩니다.",
        "\"%s\"에서 계정 전체 설정을 만드시겠습니까? 현재와 향후 모든 캐릭터가 사용합니다. 기존 캐릭터 할당은 유지됩니다.",
        "계정 전체 설정을 초기화하시겠습니까? 현재와 향후 모든 캐릭터에 적용됩니다.",
        "저장된 계정 전체 설정을 삭제하시겠습니까? 캐릭터 할당은 변경되지 않습니다.",
        "사용하지 않는 설정 기록 %d개를 삭제하시겠습니까? 캐릭터가 사용하는 설정, 계정 전체 설정, 시작 설정과 대체 설정은 유지됩니다.",
        "호환되는 SwiftStats 설정을 새 계정 전체 설정으로 가져오시겠습니까? 캐릭터 할당, 다른 프로필, 계정 설정과 SwiftStats 데이터는 변경되지 않습니다.",
        "호환되는 SwiftStats 설정을 현재 캐릭터의 새 프로필로 가져오시겠습니까? 기존 프로필, 다른 할당, 계정 설정과 SwiftStats 데이터는 변경되지 않습니다.",
        "손상된 StatsPro 데이터를 초기화하시겠습니까? 모든 프로필, 캐릭터 할당, 역할 템플릿, 계정 설정과 저장된 위치가 영구 삭제됩니다.",
        "모든 StatsPro 데이터를 초기화하시겠습니까? 모든 프로필, 캐릭터 할당, 역할 템플릿, 계정 설정과 저장된 위치가 영구 삭제됩니다. SwiftStats 데이터는 변경되지 않습니다.",
        "비전투 상태에서 표본 10개를 수집합니다. 그 후 몬스터와 싸워 전투 상태를 테스트하세요.",
    },
    zhCN = {
        "更改会影响所有角色。",
        "更改会影响%d个角色。",
        "更改分配前请返回角色设置。",
        "所有已知角色都已使用这些设置。",
        "复制或共享设置前请登录另一个角色。",
        "返回角色设置...",
        "让此角色使用独立设置...",
        "为“%s”创建这些设置的独立副本？未来更改将不再影响其他角色。",
        "返回角色设置？之前的分配将重新生效。账号通用设置会保留。",
        "与%d个角色共享",
        "将“%s”的共享设置应用到“%s”？已有%d个角色共享；未来更改会影响全部%d个角色。",
        "所有现有和未来的角色都使用这些设置。",
        "将选中部分导入为新的账号通用设置？现有角色分配和未选中的设置不会改变。",
        "将“%s”恢复为新的账号通用设置？保存的来源、当前配置和角色分配会保留。",
        "将“%s”恢复为“%s”的独立副本？保存的来源、当前配置和其他角色会保留。",
        "在所有角色上使用保存的账号通用设置？角色分配会保留。",
        "从“%s”创建账号通用设置？所有现有和未来角色都会使用。现有角色分配会保留。",
        "重置账号通用设置？这会影响所有现有和未来角色。",
        "删除保存的账号通用设置？角色分配不会改变。",
        "删除%d条未使用的设置记录？角色使用的设置、账号通用设置、初始设置和备用设置会保留。",
        "将兼容的SwiftStats设置导入为新的账号通用设置？现有角色分配、其他配置、账号设置和SwiftStats数据不会改变。",
        "将兼容的SwiftStats设置导入当前角色的新配置？现有配置、其他分配、账号设置和SwiftStats数据不会改变。",
        "重置损坏的StatsPro数据？这会永久删除所有配置、角色分配、职责模板、账号设置和保存的位置。",
        "重置全部StatsPro数据？这会永久删除所有配置、角色分配、职责模板、账号设置和保存的位置。SwiftStats数据不会改变。",
        "正在收集10个非战斗样本，之后请与一个生物战斗以测试战斗状态。",
    },
    zhTW = {
        "變更會影響所有角色。",
        "變更會影響%d個角色。",
        "變更分配前請返回角色設定。",
        "所有已知角色都已使用這些設定。",
        "複製或共用設定前請登入另一個角色。",
        "返回角色設定...",
        "讓此角色使用獨立設定...",
        "為「%s」建立這些設定的獨立副本？未來變更將不再影響其他角色。",
        "返回角色設定？之前的分配將重新生效。帳號通用設定會保留。",
        "與%d個角色共用",
        "將「%s」的共用設定套用至「%s」？已有%d個角色共用；未來變更會影響全部%d個角色。",
        "所有現有和未來的角色都使用這些設定。",
        "將選取部分匯入為新的帳號通用設定？現有角色分配和未選取的設定不會變更。",
        "將「%s」恢復為新的帳號通用設定？儲存的來源、目前配置和角色分配會保留。",
        "將「%s」恢復為「%s」的獨立副本？儲存的來源、目前配置和其他角色會保留。",
        "在所有角色上使用儲存的帳號通用設定？角色分配會保留。",
        "從「%s」建立帳號通用設定？所有現有和未來角色都會使用。現有角色分配會保留。",
        "重設帳號通用設定？這會影響所有現有和未來角色。",
        "刪除儲存的帳號通用設定？角色分配不會變更。",
        "刪除%d筆未使用的設定記錄？角色使用的設定、帳號通用設定、初始設定和備用設定會保留。",
        "將相容的SwiftStats設定匯入為新的帳號通用設定？現有角色分配、其他配置、帳號設定和SwiftStats資料不會變更。",
        "將相容的SwiftStats設定匯入目前角色的新配置？現有配置、其他分配、帳號設定和SwiftStats資料不會變更。",
        "重設損壞的StatsPro資料？這會永久刪除所有配置、角色分配、職責範本、帳號設定和儲存的位置。",
        "重設全部StatsPro資料？這會永久刪除所有配置、角色分配、職責範本、帳號設定和儲存的位置。SwiftStats資料不會變更。",
        "正在收集10個非戰鬥樣本，之後請與一個生物戰鬥以測試戰鬥狀態。",
    },
}
translatedProfilePrompts.enGB = translatedProfilePrompts.enUS
translatedProfilePrompts.esMX = translatedProfilePrompts.esES
for locale, labels in pairs(translatedProfilePrompts) do
    for index, key in ipairs(profilePromptKeys) do F.labels[locale][key] = labels[index] end
end
F.manaRegenTooltip = "Shows normal mana regeneration out of combat and the casting rate in combat. Enable both 5-second rows to see both rates at once."
F.labels.enUS[F.manaRegenTooltip] = F.manaRegenTooltip
F.labels.enGB[F.manaRegenTooltip] = F.manaRegenTooltip
for locale, text in pairs({
    deDE = "Zeigt außerhalb des Kampfes die normale Manaregeneration und im Kampf die Rate beim Zaubern. Aktiviere beide 5-Sekunden-Zeilen, um beide Werte gleichzeitig zu sehen.",
    esES = "Muestra la regeneración de maná normal fuera de combate y la de lanzamiento en combate. Activa ambas filas de 5 segundos para ver los dos valores a la vez.",
    esMX = "Muestra la regeneración de maná normal fuera de combate y la de lanzamiento en combate. Activa ambas filas de 5 segundos para ver los dos valores a la vez.",
    frFR = "Affiche la régénération normale du mana hors combat et celle en cours d’incantation en combat. Activez les deux lignes sur 5 secondes pour voir les deux valeurs.",
    itIT = "Mostra la rigenerazione normale del mana fuori dal combattimento e quella durante il lancio in combattimento. Attiva entrambe le righe da 5 secondi per vedere i due valori.",
    koKR = "비전투 중에는 일반 마나 회복량을, 전투 중에는 시전 중 회복량을 표시합니다. 5초당 회복량 항목을 둘 다 켜면 두 값을 함께 볼 수 있습니다.",
    ptBR = "Mostra a regeneração normal de mana fora de combate e a taxa de conjuração em combate. Ative as duas linhas de 5 segundos para ver as duas taxas juntas.",
    ruRU = "Вне боя показывает обычное восстановление маны, а в бою — скорость восстановления при произнесении заклинаний. Включите обе строки за 5 секунд, чтобы видеть оба значения одновременно.",
    zhCN = "脱离战斗时显示普通法力回复，战斗中显示施法时的回复速度。启用两条每 5 秒回复选项即可同时查看两种数值。",
    zhTW = "脫離戰鬥時顯示一般法力恢復，戰鬥中顯示施法時的恢復速度。啟用兩條每 5 秒恢復選項即可同時查看兩種數值。",
}) do
    F.labels[locale][F.manaRegenTooltip] = text
end

local nativeLabelGlobals = {
    Strength = "SPELL_STAT1_NAME", Agility = "SPELL_STAT2_NAME", Stamina = "SPELL_STAT3_NAME",
    Intellect = "SPELL_STAT4_NAME", Spirit = "SPELL_STAT5_NAME", Armor = "ARMOR", Defense = "DEFENSE",
    Dodge = "DODGE_CHANCE", Parry = "PARRY_CHANCE", Block = "BLOCK_CHANCE",
    ["Attack Power"] = "STAT_ATTACK_POWER", ["Ranged Attack Power"] = "RANGED_ATTACK_POWER",
    ["Healing Power"] = "BONUS_HEALING", ["Spell Penetration"] = "SPELL_PENETRATION",
    ["Armor Penetration"] = "STAT_ARMOR_PENETRATION",
}
function F.Translate(label, locale)
    if F.TranslateSharedStat then
        local shared = F.TranslateSharedStat(label, locale)
        if shared then return shared end
    end
    local key = nativeLabelGlobals[label]
    local text = key and _G[key]
    if type(text) == "string" and text ~= "" and type(GetLocale) == "function" and locale == GetLocale() then
        return text
    end
    local translations = F.labels[locale]
    if translations and translations[label] then return translations[label] end
    return nil
end

do
    local locales = { "enUS", "ruRU", "deDE", "frFR", "esES", "itIT", "ptBR", "koKR", "zhCN", "zhTW" }

    local function translate(phrases)
        local key = phrases[1]
        for index, locale in ipairs(locales) do
            F.labels[locale][key] = phrases[index]
        end
        F.labels.enGB[key] = key
        F.labels.esMX[key] = F.labels.esES[key]
        return key
    end

    F.settingsStatDescriptionKeys = {}
    local function describe(rowKeys, phrases)
        local key = translate(phrases)
        for _, rowKey in ipairs(rowKeys) do
            F.settingsStatDescriptionKeys[rowKey] = key
        end
    end

    describe({ "Strength" }, {
        "Contributes to melee attack power and shield block value.",
        "Даёт силу атаки ближнего боя и величину блока щитом.",
        "Trägt zur Nahkampfangriffskraft und zum Schildblockwert bei.",
        "Contribue à la puissance d’attaque en mêlée et à la valeur de blocage du bouclier.",
        "Contribuye al poder de ataque cuerpo a cuerpo y al valor de bloqueo con escudo.",
        "Contribuisce alla potenza d’attacco in mischia e al valore di blocco con lo scudo.",
        "Contribui para o poder de ataque corpo a corpo e o valor de bloqueio com escudo.",
        "근접 전투력과 방패 피해 방어량에 영향을 줍니다.",
        "影响近战攻击强度和盾牌格挡值。",
        "影響近戰攻擊強度和盾牌格擋值。",
    })

    describe({ "Agility" }, {
        "Contributes to physical critical strike chance, dodge, and armor.",
        "Даёт шанс физического критического удара, уклонение и броню.",
        "Trägt zur physischen kritischen Trefferchance, zum Ausweichen und zur Rüstung bei.",
        "Contribue aux chances de coup critique physique et d’esquive ainsi qu’à l’armure.",
        "Contribuye a la probabilidad de crítico físico y de esquivar, y a la armadura.",
        "Contribuisce alla probabilità di critico fisico e di schivata e all’armatura.",
        "Contribui para a chance de acerto crítico físico, a esquiva e a armadura.",
        "물리 치명타 확률, 회피율, 방어도에 영향을 줍니다.",
        "影响物理爆击几率、躲闪几率和护甲。",
        "影響物理致命一擊機率、閃躲機率和護甲。",
    })

    describe({ "Intellect" }, {
        "Contributes to maximum mana and spell critical strike chance.",
        "Даёт максимальный запас маны и шанс критического эффекта заклинаний.",
        "Trägt zum maximalen Mana und zur kritischen Zaubertrefferchance bei.",
        "Contribue au maximum de mana et aux chances de coup critique des sorts.",
        "Contribuye al maná máximo y a la probabilidad de crítico con hechizos.",
        "Contribuisce al mana massimo e alla probabilità di critico degli incantesimi.",
        "Contribui para o máximo de mana e a chance de acerto crítico de feitiços.",
        "최대 마나와 주문 치명타 확률에 영향을 줍니다.",
        "影响法力值上限和法术爆击几率。",
        "影響法力值上限和法術致命一擊機率。",
    })

    describe({ "Spirit" }, {
        "Contributes to health and mana regeneration.",
        "Влияет на восстановление здоровья и маны.",
        "Trägt zur Gesundheits- und Manaregeneration bei.",
        "Contribue à la régénération des points de vie et du mana.",
        "Contribuye a la regeneración de salud y de maná.",
        "Contribuisce alla rigenerazione di salute e mana.",
        "Contribui para a regeneração de vida e mana.",
        "생명력과 마나 회복량에 영향을 줍니다.",
        "影响生命值和法力值的回复。",
        "影響生命值和法力值的恢復。",
    })

    describe({ "MeleeCrit", "RangedCrit", "SpellCrit" }, {
        "Chance for these attacks or spells to score a critical hit.",
        "Шанс критического эффекта этих атак или заклинаний.",
        "Chance auf einen kritischen Treffer mit diesen Angriffen oder Zaubern.",
        "Chances que ces attaques ou sorts infligent un coup critique.",
        "Probabilidad de que estos ataques o hechizos logren un golpe crítico.",
        "Probabilità che questi attacchi o incantesimi infliggano un colpo critico.",
        "Chance de esses ataques ou feitiços causarem um acerto crítico.",
        "해당 공격이나 주문이 치명타로 적중할 확률입니다.",
        "这类攻击或法术造成爆击的几率。",
        "這類攻擊或法術造成致命一擊的機率。",
    })

    describe({ "MeleeHit", "OffhandHit", "RangedHit", "SpellHit" }, {
        "Reduces the chance for these attacks or spells to miss.",
        "Снижает вероятность промаха этих атак или заклинаний.",
        "Verringert die Chance, mit diesen Angriffen oder Zaubern zu verfehlen.",
        "Réduit les chances que ces attaques ou sorts ratent leur cible.",
        "Reduce la probabilidad de que estos ataques o hechizos fallen.",
        "Riduce la probabilità che questi attacchi o incantesimi manchino il bersaglio.",
        "Reduz a chance de esses ataques ou feitiços errarem o alvo.",
        "해당 공격이나 주문이 빗나갈 확률이 감소합니다.",
        "降低这类攻击或法术未命中的几率。",
        "降低這類攻擊或法術未命中的機率。",
    })

    describe({ "MeleeHaste", "RangedHaste", "SpellHaste" }, {
        "Increases the speed of these attacks or casts.",
        "Увеличивает скорость этих атак или произнесения заклинаний.",
        "Erhöht das Tempo dieser Angriffe oder Zauber.",
        "Accélère ces attaques ou incantations.",
        "Aumenta la velocidad de estos ataques o lanzamientos.",
        "Aumenta la velocità di questi attacchi o lanci.",
        "Aumenta a velocidade desses ataques ou lançamentos.",
        "해당 공격이나 주문 시전이 빨라집니다.",
        "提高这类攻击或施法的速度。",
        "提高這類攻擊或施法的速度。",
    })

    describe({ "AttackPower", "RangedAttackPower" }, {
        "Increases damage dealt by these weapon attacks.",
        "Увеличивает урон этих атак оружием.",
        "Erhöht den Schaden dieser Waffenangriffe.",
        "Augmente les dégâts infligés par ces attaques avec une arme.",
        "Aumenta el daño infligido por estos ataques con arma.",
        "Aumenta i danni inflitti da questi attacchi con arma.",
        "Aumenta o dano causado por esses ataques com arma.",
        "해당 무기 공격으로 주는 피해가 증가합니다.",
        "提高这类武器攻击造成的伤害。",
        "提高這類武器攻擊造成的傷害。",
    })

    describe({ "SpellPowerHoly", "SpellPowerFire", "SpellPowerNature", "SpellPowerFrost", "SpellPowerShadow", "SpellPowerArcane" }, {
        "Increases spell damage for this school.",
        "Увеличивает урон заклинаний этой школы.",
        "Erhöht den Zauberschaden dieser Schule.",
        "Augmente les dégâts des sorts de cette école.",
        "Aumenta el daño con hechizos de esta escuela.",
        "Aumenta i danni magici di questa scuola.",
        "Aumenta o dano de feitiços desta escola.",
        "해당 계열 주문의 피해가 증가합니다.",
        "提高这一系法术造成的伤害。",
        "提高這一系法術造成的傷害。",
    })

    describe({ "HealingPower" }, {
        "Increases healing done by your spells.",
        "Увеличивает исцеление от ваших заклинаний.",
        "Erhöht die Heilung durch deine Zauber.",
        "Augmente les soins prodigués par vos sorts.",
        "Aumenta la sanación de tus hechizos.",
        "Aumenta le cure fornite dai tuoi incantesimi.",
        "Aumenta a cura realizada por seus feitiços.",
        "주문의 치유량이 증가합니다.",
        "提高法术造成的治疗量。",
        "提高法術造成的治療量。",
    })

    describe({ "SpellPenetration" }, {
        "Reduces the target’s effective resistance to your spells.",
        "Уменьшает сопротивление цели вашим заклинаниям.",
        "Verringert den effektiven Widerstand des Ziels gegen deine Zauber.",
        "Réduit la résistance effective de la cible à vos sorts.",
        "Reduce la resistencia efectiva del objetivo a tus hechizos.",
        "Riduce la resistenza effettiva del bersaglio ai tuoi incantesimi.",
        "Reduz a resistência efetiva do alvo aos seus feitiços.",
        "대상이 내 주문에 대해 적용받는 저항력이 감소합니다.",
        "降低目标对你法术的有效抗性。",
        "降低目標對你法術的有效抗性。",
    })

    describe({ "ArmorPenetration" }, {
        "Reduces the armor applied against your physical attacks.",
        "Уменьшает броню, которая защищает цель от ваших физических атак.",
        "Verringert die gegen deine physischen Angriffe wirksame Rüstung.",
        "Réduit l’armure qui protège la cible contre vos attaques physiques.",
        "Reduce la armadura aplicada contra tus ataques físicos.",
        "Riduce l’armatura applicata contro i tuoi attacchi fisici.",
        "Reduz a armadura aplicada contra seus ataques físicos.",
        "내 물리 공격에 적용되는 대상의 방어도가 감소합니다.",
        "降低目标抵挡你物理攻击时生效的护甲。",
        "降低目標抵擋你物理攻擊時生效的護甲。",
    })

    describe({ "MainhandExpertise", "OffhandExpertise", "RangedExpertise" }, {
        "Reduces the target’s chance to avoid attacks with this weapon.",
        "Снижает шанс цели избежать атак этим оружием.",
        "Verringert die Chance des Ziels, Angriffen mit dieser Waffe zu entgehen.",
        "Réduit les chances que la cible évite les attaques de cette arme.",
        "Reduce la probabilidad de que el objetivo evite ataques con esta arma.",
        "Riduce la probabilità che il bersaglio eviti gli attacchi con quest’arma.",
        "Reduz a chance de o alvo evitar ataques com esta arma.",
        "대상이 이 무기의 공격을 피할 확률이 감소합니다.",
        "降低目标避开该武器攻击的几率。",
        "降低目標避開這把武器攻擊的機率。",
    })

    describe({ "Armor" }, {
        "Reduces physical damage taken.",
        "Уменьшает получаемый физический урон.",
        "Verringert erlittenen körperlichen Schaden.",
        "Réduit les dégâts physiques subis.",
        "Reduce el daño físico recibido.",
        "Riduce i danni fisici subiti.",
        "Reduz o dano físico recebido.",
        "받는 물리 피해가 감소합니다.",
        "降低受到的物理伤害。",
        "降低受到的物理傷害。",
    })

    describe({ "Defense" }, {
        "Improves your defenses against incoming weapon attacks.",
        "Улучшает защиту от атак оружием.",
        "Verbessert deine Verteidigung gegen Waffenangriffe.",
        "Améliore votre défense contre les attaques avec une arme.",
        "Mejora tu defensa contra los ataques con arma.",
        "Migliora la tua difesa contro gli attacchi con arma.",
        "Melhora sua defesa contra ataques com arma.",
        "적의 무기 공격에 대한 방어 능력이 향상됩니다.",
        "提高对敌方武器攻击的防御能力。",
        "提高對敵方武器攻擊的防禦能力。",
    })

    describe({ "Block" }, {
        "Chance to block part of the damage from an incoming attack.",
        "Шанс заблокировать часть урона от атаки.",
        "Chance, einen Teil des Schadens eines Angriffs zu blocken.",
        "Chances de bloquer une partie des dégâts d’une attaque.",
        "Probabilidad de bloquear parte del daño de un ataque.",
        "Probabilità di bloccare parte dei danni di un attacco.",
        "Chance de bloquear parte do dano de um ataque.",
        "공격 피해의 일부를 방패로 막을 확률입니다.",
        "格挡部分来袭伤害的几率。",
        "格擋部分來襲傷害的機率。",
    })

    describe({ "BlockValue" }, {
        "Amount of damage prevented by a successful shield block.",
        "Количество урона, поглощаемого при успешном блокировании щитом.",
        "Schadensmenge, die ein erfolgreicher Schildblock verhindert.",
        "Quantité de dégâts absorbés lors d’un blocage réussi avec le bouclier.",
        "Cantidad de daño evitada al bloquear con éxito con un escudo.",
        "Quantità di danni evitati quando blocchi con successo con lo scudo.",
        "Quantidade de dano evitada ao bloquear com sucesso usando o escudo.",
        "방패로 공격을 막았을 때 줄어드는 피해량입니다.",
        "盾牌成功格挡时抵消的伤害量。",
        "盾牌成功格擋時抵銷的傷害量。",
    })

    describe({ "HolyResistance", "FireResistance", "NatureResistance", "FrostResistance", "ShadowResistance", "ArcaneResistance" }, {
        "Helps resist magic from this school.",
        "Помогает сопротивляться магии этой школы.",
        "Hilft, Magie dieser Schule zu widerstehen.",
        "Aide à résister à la magie de cette école.",
        "Ayuda a resistir la magia de esta escuela.",
        "Aiuta a resistere alla magia di questa scuola.",
        "Ajuda a resistir à magia desta escola.",
        "해당 계열의 마법에 저항하는 데 도움이 됩니다.",
        "有助于抵抗这一系的魔法。",
        "有助於抵抗這一系的魔法。",
    })

    describe({ "ManaRegen" }, {
        "Shows how quickly mana returns, using the rate selected by this row.",
        "Показывает, сколько маны восстанавливается за указанный промежуток времени.",
        "Zeigt, wie viel Mana im angegebenen Zeitraum regeneriert wird.",
        "Indique la quantité de mana régénérée pendant la durée indiquée.",
        "Muestra cuánto maná se regenera en el intervalo indicado.",
        "Mostra quanto mana si rigenera nell’intervallo indicato.",
        "Mostra quanto de mana é recuperado no intervalo indicado.",
        "표시된 시간 동안 회복되는 마나량입니다.",
        "显示在指定时长内回复的法力值。",
        "顯示在指定時長內恢復的法力值。",
    })

    describe({ "CastingManaRegen", "CastingManaRegenMP5" }, {
        "Shows how quickly mana returns while casting.",
        "Показывает скорость восстановления маны при произнесении заклинаний.",
        "Zeigt die Manaregeneration während des Zauberwirkens an.",
        "Indique la vitesse de régénération du mana pendant l’incantation.",
        "Muestra la velocidad de regeneración de maná al lanzar hechizos.",
        "Mostra la velocità di rigenerazione del mana durante il lancio di incantesimi.",
        "Mostra a velocidade de regeneração de mana durante o lançamento de feitiços.",
        "주문을 시전하는 동안의 마나 회복 속도입니다.",
        "显示施法时的法力回复速度。",
        "顯示施法時的法力恢復速度。",
    })

    describe({ "MovementSpeed" }, {
        "Current movement rate as a percentage of normal ground running speed.",
        "Текущая скорость передвижения в процентах от обычной скорости бега по земле.",
        "Aktuelles Bewegungstempo in Prozent des normalen Lauftempos am Boden.",
        "Vitesse de déplacement actuelle en pourcentage de la vitesse normale de course au sol.",
        "Velocidad de movimiento actual como porcentaje de la velocidad normal de carrera en tierra.",
        "Velocità di movimento attuale in percentuale della normale velocità di corsa a terra.",
        "Velocidade de movimento atual como porcentagem da velocidade normal de corrida em terra.",
        "일반 지상 달리기 속도를 기준으로 표시한 현재 이동 속도입니다.",
        "当前移动速度占普通地面奔跑速度的百分比。",
        "當前移動速度占普通地面奔跑速度的百分比。",
    })

    describe({ "HealthRegen" }, {
        "Health regenerated per second. Uses the current combat or out-of-combat rate.",
        "Восстановление здоровья за секунду с учётом того, идёт ли бой.",
        "Gesundheitsregeneration pro Sekunde, abhängig davon, ob du im Kampf bist.",
        "Points de vie régénérés par seconde, selon que vous êtes en combat ou hors combat.",
        "Salud regenerada por segundo, según si estás en combate o fuera de él.",
        "Salute rigenerata al secondo, in base allo stato di combattimento.",
        "Vida regenerada por segundo, conforme você esteja em combate ou fora dele.",
        "전투 상태에 따른 초당 생명력 회복량입니다.",
        "根据当前是否处于战斗中显示每秒生命回复量。",
        "依目前是否處於戰鬥中顯示每秒生命恢復量。",
    })
    describe({ "HealthRegenHP5" }, {
        "Health regenerated per 5 seconds. Uses the current combat or out-of-combat rate.",
        "Восстановление здоровья за 5 секунд с учётом того, идёт ли бой.",
        "Gesundheitsregeneration pro 5 Sekunden, abhängig davon, ob du im Kampf bist.",
        "Points de vie régénérés toutes les 5 secondes, selon que vous êtes en combat ou hors combat.",
        "Salud regenerada cada 5 segundos, según si estás en combate o fuera de él.",
        "Salute rigenerata ogni 5 secondi, in base allo stato di combattimento.",
        "Vida regenerada a cada 5 segundos, conforme você esteja em combate ou fora dele.",
        "전투 상태에 따른 5초당 생명력 회복량입니다.",
        "根据当前是否处于战斗中显示每5秒生命回复量。",
        "依目前是否處於戰鬥中顯示每5秒生命恢復量。",
    })

    F.settingsStatDescriptionKeys.ManaRegenMP5 = F.manaRegenTooltip

    translate({ "Normal", "Обычно", "Normal", "Normal", "Normal", "Normale", "Normal", "기본", "平时", "平時" })
    translate({ "While casting", "При произнесении", "Beim Wirken", "Pendant l’incantation", "Al lanzar hechizos", "Durante il lancio", "Ao lançar feitiços", "시전 중", "施法时", "施法時" })

    translate({
        "Attack power from Strength",
        "Сила атаки от силы",
        "Angriffskraft durch Stärke",
        "Puissance d’attaque conférée par la force",
        "Poder de ataque por fuerza",
        "Potenza d’attacco dalla forza",
        "Poder de ataque por força",
        "힘으로 얻는 전투력",
        "力量提供的攻击强度",
        "力量提供的攻擊強度",
    })

    translate({
        "Attack power from Agility",
        "Сила атаки от ловкости",
        "Angriffskraft durch Beweglichkeit",
        "Puissance d’attaque conférée par l’agilité",
        "Poder de ataque por agilidad",
        "Potenza d’attacco dall’agilità",
        "Poder de ataque por agilidade",
        "민첩성으로 얻는 전투력",
        "敏捷提供的攻击强度",
        "敏捷提供的攻擊強度",
    })

    translate({
        "Melee attack power",
        "Сила атаки ближнего боя",
        "Nahkampfangriffskraft",
        "Puissance d’attaque en mêlée",
        "Poder de ataque cuerpo a cuerpo",
        "Potenza d’attacco in mischia",
        "Poder de ataque corpo a corpo",
        "근접 전투력",
        "近战攻击强度",
        "近戰攻擊強度",
    })

    translate({
        "Ranged attack power",
        "Сила атаки дальнего боя",
        "Fernkampfangriffskraft",
        "Puissance d’attaque à distance",
        "Poder de ataque a distancia",
        "Potenza d’attacco a distanza",
        "Poder de ataque de longo alcance",
        "원거리 전투력",
        "远程攻击强度",
        "遠程攻擊強度",
    })

    translate({
        "Spell power used for conversion",
        "Сила заклинаний для пересчёта",
        "Zur Umrechnung genutzte Zaubermacht",
        "Puissance des sorts utilisée pour la conversion",
        "Poder con hechizos usado en la conversión",
        "Potenza magica usata per la conversione",
        "Poder mágico usado na conversão",
        "변환에 사용된 주문력",
        "用于转换的法术强度",
        "用於轉換的法術能量",
    })

    translate({
        "Conversion multiplier",
        "Множитель пересчёта",
        "Umrechnungsfaktor",
        "Coefficient de conversion",
        "Multiplicador de conversión",
        "Moltiplicatore di conversione",
        "Multiplicador de conversão",
        "변환 배율",
        "转换倍率",
        "轉換倍率",
    })

    translate({
        "Attack power is based on spell power",
        "Сила атаки рассчитывается из силы заклинаний",
        "Angriffskraft basiert auf Zaubermacht",
        "La puissance d’attaque dépend de la puissance des sorts",
        "El poder de ataque depende del poder con hechizos",
        "La potenza d’attacco si basa sulla potenza magica",
        "O poder de ataque é calculado com base no poder mágico",
        "전투력은 주문력을 기준으로 계산됩니다",
        "攻击强度根据法术强度计算",
        "攻擊強度依照法術能量計算",
    })

    translate({
        "Equipped Item Level",
        "Уровень надетых предметов",
        "Gegenstandsstufe angelegt",
        "Niveau d’objet équipé",
        "Nivel de objeto equipado",
        "Livello oggetti equipaggiati",
        "Nível dos itens equipados",
        "착용 아이템 레벨",
        "已装备物品等级",
        "已裝備物品等級",
    })

    translate({
        "Overall Item Level",
        "Общий уровень предметов",
        "Gesamtgegenstandsstufe",
        "Niveau d’objet global",
        "Nivel de objeto total",
        "Livello complessivo degli oggetti",
        "Nível geral dos itens",
        "전체 아이템 레벨",
        "总体物品等级",
        "整體物品等級",
    })

    translate({
        "Health from Stamina",
        "Здоровье от выносливости",
        "Gesundheit durch Ausdauer",
        "Points de vie conférés par l’endurance",
        "Salud por aguante",
        "Salute dalla tempra",
        "Vida por vigor",
        "체력으로 얻는 생명력",
        "耐力提供的生命值",
        "耐力提供的生命值",
    })

    translate({
        "Mana from Intellect",
        "Мана от интеллекта",
        "Mana durch Intelligenz",
        "Mana conféré par l’intelligence",
        "Maná por intelecto",
        "Mana dall’intelletto",
        "Mana por intelecto",
        "지능으로 얻는 마나",
        "智力提供的法力值",
        "智力提供的法力值",
    })

    translate({
        "Spell Crit from Intellect",
        "Крит заклинаний от интеллекта",
        "Kritische Zaubertreffer durch Intelligenz",
        "Critique des sorts conféré par l’intelligence",
        "Crítico con hechizos por intelecto",
        "Critico degli incantesimi dall’intelletto",
        "Crítico de feitiços por intelecto",
        "지능으로 얻는 주문 치명타",
        "智力提供的法术爆击",
        "智力提供的法術致命一擊",
    })

    translate({
        "Base Armor from Agility",
        "Базовая броня от ловкости",
        "Grundrüstung durch Beweglichkeit",
        "Armure de base conférée par l’agilité",
        "Armadura base por agilidad",
        "Armatura base dall’agilità",
        "Armadura base por agilidade",
        "민첩성으로 얻는 기본 방어도",
        "敏捷提供的基础护甲",
        "敏捷提供的基礎護甲",
    })

    translate({
        "Physical Crit from Agility",
        "Физический крит от ловкости",
        "Physischer Krit durch Beweglichkeit",
        "Critique physique conféré par l’agilité",
        "Crítico físico por agilidad",
        "Critico fisico dall’agilità",
        "Crítico físico por agilidade",
        "민첩성으로 얻는 물리 치명타",
        "敏捷提供的物理爆击",
        "敏捷提供的物理致命一擊",
    })

    translate({
        "Dodge from Agility",
        "Уклонение от ловкости",
        "Ausweichen durch Beweglichkeit",
        "Esquive conférée par l’agilité",
        "Esquiva por agilidad",
        "Schivata dall’agilità",
        "Esquiva por agilidade",
        "민첩성으로 얻는 회피",
        "敏捷提供的躲闪",
        "敏捷提供的閃躲",
    })

    translate({
        "Block Value from Strength",
        "Величина блока от силы",
        "Blockwert durch Stärke",
        "Valeur de blocage conférée par la force",
        "Valor de bloqueo por fuerza",
        "Valore di blocco dalla forza",
        "Valor de bloqueio por força",
        "힘으로 얻는 방패 피해 방어량",
        "力量提供的格挡值",
        "力量提供的格擋值",
    })

    translate({
        "Health Regen from Spirit / 5 sec (standing)",
        "Здоровье от духа за 5 сек. (стоя)",
        "Lebensregeneration durch Willenskraft / 5 Sek. (stehend)",
        "Régénération de vie par l’esprit / 5 s (debout)",
        "Regeneración de salud por espíritu / 5 s (de pie)",
        "Rigenerazione di salute dallo spirito / 5 sec (in piedi)",
        "Regeneração de vida por espírito / 5 s (em pé)",
        "서 있을 때 정신력으로 회복하는 생명력 / 5초",
        "站立时精神提供的生命回复 / 5秒",
        "站立時精神提供的生命恢復 / 5秒",
    })

    translate({
        "Mana Regen from Spirit / 5 sec",
        "Мана от духа за 5 сек.",
        "Manaregeneration durch Willenskraft / 5 Sek.",
        "Régénération de mana conférée par l’esprit / 5 s",
        "Regeneración de maná por espíritu / 5 s",
        "Rigenerazione di mana dallo spirito / 5 sec",
        "Regeneração de mana por espírito / 5 s",
        "정신력으로 회복하는 마나 / 5초",
        "精神提供的法力回复 / 5秒",
        "精神提供的法力恢復 / 5秒",
    })

    translate({
        "Health Regen / 5 sec",
        "Восстановление здоровья за 5 сек.",
        "Gesundheitsregeneration / 5 Sek.",
        "Régénération de vie / 5 s",
        "Regeneración de salud / 5 s",
        "Rigenerazione di salute / 5 sec",
        "Regeneração de vida / 5 s",
        "생명력 회복 / 5초",
        "生命回复 / 5秒",
        "生命恢復 / 5秒",
    })

    translate({
        "Base Ranged Haste",
        "Базовая скорость дальнего боя",
        "Grundtempo im Fernkampf",
        "Hâte à distance de base",
        "Celeridad a distancia base",
        "Celerità a distanza base",
        "Aceleração a distância base",
        "기본 원거리 가속",
        "基础远程急速",
        "基礎遠程加速",
    })

    translate({
        "Ammo Haste",
        "Скорость от боеприпасов",
        "Tempo durch Munition",
        "Hâte conférée par les munitions",
        "Celeridad por munición",
        "Celerità dalle munizioni",
        "Aceleração por munição",
        "탄약으로 얻는 가속",
        "弹药提供的急速",
        "彈藥提供的加速",
    })

    translate({
        "Hit from Rating",
        "Меткость от рейтинга",
        "Trefferchance durch Wertung",
        "Toucher conféré par le score",
        "Golpe por índice",
        "Impatto dall’indice",
        "Acerto por taxa",
        "적중도에 따른 적중 확률",
        "命中等级提供的命中",
        "命中等級提供的命中",
    })

    translate({
        "Hit Modifier",
        "Модификатор меткости",
        "Trefferchance-Modifikator",
        "Modificateur de toucher",
        "Modificador de golpe",
        "Modificatore d’impatto",
        "Modificador de acerto",
        "적중 보정치",
        "命中修正",
        "命中修正",
    })

    translate({
        "Damage Reduction at Your Level",
        "Снижение урона на вашем уровне",
        "Schadensminderung auf deiner Stufe",
        "Réduction des dégâts à votre niveau",
        "Reducción de daño a tu nivel",
        "Riduzione dei danni al tuo livello",
        "Redução de dano no seu nível",
        "자신의 레벨 기준 피해 감소",
        "对同等级敌人的伤害减免",
        "對同等級敵人的傷害減免",
    })

    translate({
        "Damage Reduction Against Target",
        "Снижение урона от выбранной цели",
        "Schadensminderung gegen das Ziel",
        "Réduction des dégâts contre la cible",
        "Reducción de daño contra el objetivo",
        "Riduzione dei danni contro il bersaglio",
        "Redução de dano contra o alvo",
        "현재 대상 기준 피해 감소",
        "对当前目标的伤害减免",
        "對當前目標的傷害減免",
    })

    translate({
        "Expected Resistance at Your Level",
        "Ожидаемое сопротивление на вашем уровне",
        "Erwarteter Widerstand auf deiner Stufe",
        "Résistance attendue à votre niveau",
        "Resistencia esperada a tu nivel",
        "Resistenza prevista al tuo livello",
        "Resistência esperada no seu nível",
        "자신의 레벨 기준 예상 저항",
        "对同等级敌人的预计抗性效果",
        "對同等級敵人的預計抗性效果",
    })

    translate({
        "Base Defense",
        "Базовая защита",
        "Grundverteidigung",
        "Défense de base",
        "Defensa base",
        "Difesa base",
        "Defesa base",
        "기본 방어 숙련",
        "基础防御",
        "基礎防禦",
    })

    translate({
        "Defense Modifier",
        "Модификатор защиты",
        "Verteidigungsmodifikator",
        "Modificateur de défense",
        "Modificador de defensa",
        "Modificatore di difesa",
        "Modificador de defesa",
        "방어 숙련 보정치",
        "防御修正",
        "防禦修正",
    })

    translate({
        "Crit Rating",
        "Рейтинг крита",
        "Kritische Trefferwertung",
        "Score de coup critique",
        "Índice de crítico",
        "Indice di critico",
        "Índice de crítico",
        "치명타 평점",
        "暴击等级",
        "致命一擊等級",
    })

    translate({
        "Crit from Rating",
        "Крит от рейтинга",
        "Kritische Trefferchance durch Wertung",
        "Critique conféré par le score",
        "Crítico por índice",
        "Critico dall’indice",
        "Crítico do índice",
        "평점으로 얻는 치명타 확률",
        "等级提供的暴击率",
        "等級提供的致命一擊機率",
    })

    translate({
        "Per point",
        "За 1 очко",
        "Pro Punkt",
        "Par point",
        "Por punto",
        "Per punto",
        "Por ponto",
        "1점당",
        "每点属性",
        "每點屬性",
    })
end

do
    local expertiseLabels = {
        { "MainhandExpertise", "Mainhand Expertise" },
        { "OffhandExpertise", "Offhand Expertise" },
        { "RangedExpertise", "Ranged Expertise" },
    }
    local critSources = {
        MeleeCrit = { total = "GetCritChance", rating = "CR_CRIT_MELEE", index = 2 },
        RangedCrit = { total = "GetRangedCritChance", rating = "CR_CRIT_RANGED", index = 2 },
        SpellCrit = { total = "GetSpellCritChance", rating = "CR_CRIT_SPELL", index = 4 },
    }
    local critAttributes = {
        [2] = { api = "GetCritChanceFromStat", label = "Physical Crit from Agility" },
        [4] = { api = "GetSpellCritChanceFromStat", label = "Spell Crit from Intellect" },
    }

    local function readClean(name, index, ...)
        local value, state = Read(name, index, ...)
        if state == "clean" then return value end
    end

    local function formatDetail(number, format)
        if not format or format == "%+.0f" then
            -- Truncate like %d without a platform-dependent integer cast.
            number = number < 0 and math.ceil(number) or math.floor(number)
        end
        local text = string.format(format or "%.0f", number == 0 and 0 or number)
        if number < 0 and text:match("^%-0[.,]00%%?$") then return text:sub(2) end
        return text
    end

    local function addNumber(add, label, value, format)
        local number, state = Classify(value)
        if state == "clean" then add(label, formatDetail(number, format)) end
    end

    local function addPercent(add, label, value)
        addNumber(add, label, value, "%.2f%%")
    end

    local function addScaled(add, label, value, scale, format)
        local number, state = Classify(value)
        if state == "clean" then addNumber(add, label, number * scale, format) end
    end

    local function addFraction(add, label, value)
        if value ~= nil then addPercent(add, label, value * 100) end
    end

    local function canUseMana()
        local class = CurrentClass()
        return class and class ~= "WARRIOR" and class ~= "ROGUE"
    end

    local function readPaperDoll(fn, ...)
        if type(fn) ~= "function" then return nil end
        local ok, value = pcall(fn, ...)
        if ok and not issecretvalue(value) then return value end
    end

    local function critFromAttribute(index, attribute)
        if attribute == nil then return end
        local contribution = readClean(critAttributes[index].api, 1, index, attribute)
        if not contribution or readClean("UnitStat", 2, "player", index) ~= attribute then return end
        local percent, state = Classify(contribution * 100)
        if state == "clean" then return formatDetail(percent, "%.2f%%") end
    end

    local function addArmorFromAgility(add, agility)
        addNumber(add, "Base Armor from Agility", agility * 2)
    end

    local function readShieldStrength()
        local paperDoll = _G.C_PaperDollInfo
        if type(paperDoll) == "table" and readPaperDoll(paperDoll.OffhandHasShield) == true then
            return readClean("UnitStat", 2, "player", 1)
        end
    end

    local function addBlockFromStrength(add, strength)
        addNumber(add, "Block Value from Strength", math.floor(strength / 20))
    end

    local function addArmor(add, armor)
        if readClean("UnitArmor", 2, "player") ~= armor then return end
        local agility = readClean("UnitStat", 2, "player", 2)
        local paperDoll = _G.C_PaperDollInfo
        local reduction, againstTarget
        if type(paperDoll) == "table" then
            local level = readClean("UnitEffectiveLevel", 1, "player")
            if level and level > 0 then
                reduction = readPaperDoll(paperDoll.GetArmorEffectiveness, armor, level)
            end
            againstTarget = readPaperDoll(paperDoll.GetArmorEffectivenessAgainstTarget, armor)
        end
        if agility and readClean("UnitStat", 2, "player", 2) ~= agility then agility = nil end
        if readClean("UnitArmor", 2, "player") ~= armor then return end
        if agility ~= nil then addArmorFromAgility(add, agility) end
        addScaled(add, "Damage Reduction at Your Level", reduction, 100, "%.2f%%")
        addScaled(add, "Damage Reduction Against Target", againstTarget, 100, "%.2f%%")
    end

    local function addSpirit(add, spirit)
        if readClean("UnitStat", 2, "player", 5) ~= spirit then return end
        local standing = readClean("GetHealthRegenFromSpirit", 1)
        local sample = {}
        local health, healthState = ReadHealthRegen(5, sample)
        local mana, manaState, rate, fromSpirit
        if canUseMana() then
            mana, manaState, rate = ReadAdaptiveManaRegenMP5(false, sample)
            if rate == ":resting" then fromSpirit = readClean("GetManaRegenFromSpirit", 1) end
        end
        if readClean("UnitStat", 2, "player", 5) ~= spirit then return end
        addScaled(add, "Health Regen from Spirit / 5 sec (standing)", standing, 3.75, "%.2f")
        if healthState == "clean" then addNumber(add, "Health Regen / 5 sec", health, "%.2f") end
        addScaled(add, "Mana Regen from Spirit / 5 sec", fromSpirit, 5, "%.2f")
        if manaState == "clean" then
            local label = rate == ":casting" and "Casting Mana Regen / 5 sec" or "Mana Regen / 5 sec"
            addNumber(add, label, mana, "%.2f")
        end
    end

    local function readExpertise(key, value, add)
        local fn = _G.GetExpertise
        if type(fn) ~= "function" then return end
        local ok, mainhand, offhand, ranged = pcall(fn)
        if not ok then return end
        local values = { mainhand, offhand, ranged }
        for index, entry in ipairs(expertiseLabels) do
            if entry[1] == key then
                local current, state = Classify(values[index])
                if state ~= "clean" or current ~= value then return end
                break
            end
        end
        for index, entry in ipairs(expertiseLabels) do
            if entry[1] ~= key then addPercent(add, entry[2], values[index]) end
        end
    end

    local function addCrit(key, value, add)
        local source = critSources[key]
        if not source or readClean(source.total, 1) ~= value then return end
        local index = source.index
        local attribute = readClean("UnitStat", 2, "player", index)
        local id, idState = Classify(_G[source.rating])
        local rating, bonus
        if idState == "clean" and id > 0 and id == math.floor(id) then
            rating = readClean("GetCombatRating", 1, id)
            bonus = readClean("GetCombatRatingBonus", 1, id)
        end
        -- The stat API returns a fraction. The rating API already returns
        -- percentage points. Neither reading explains all other modifiers.
        local text = critFromAttribute(index, attribute)
        if bonus and rating ~= readClean("GetCombatRating", 1, id) then bonus = nil end
        if readClean(source.total, 1) ~= value then return end
        if text then
            addNumber(add, index == 4 and "Intellect" or "Agility", attribute)
            add(critAttributes[index].label, text, "rate")
        end
        if bonus and bonus > 0 then
            if rating and rating > 0 then
                addNumber(add, "Crit Rating", rating)
                add("Crit from Rating", string.format("%.2f%%", bonus), "rate")
            else
                addPercent(add, "Crit from Rating", bonus)
            end
        end
    end

    local function addSpellPower(key, value, add)
        local selected
        for index, school in ipairs(spellSchools) do
            if key == "SpellPower" .. school then selected = index; break end
        end
        if not selected or readClean("GetSpellBonusDamage", 1, selected + 1) ~= value then return end
        local powers = {}
        for index = 1, #spellSchools do
            if index ~= selected then powers[index] = readClean("GetSpellBonusDamage", 1, index + 1) end
        end
        if readClean("GetSpellBonusDamage", 1, selected + 1) ~= value then return end
        for index, school in ipairs(spellSchools) do
            if powers[index] then addNumber(add, school .. " Spell Power", powers[index]) end
        end
    end

    function F.BuildStatTooltip(meta, add)
        local key, state = meta.key, meta.state
        local detail = not issecretvalue(meta.detail) and type(meta.detail) == "table" and meta.detail
        if key == "ItemLevel" then
            if not detail or (state ~= "clean" and state ~= "stale") then return end
            local equipped, equippedState = Classify(detail.equipped)
            local overall, overallState = Classify(detail.overall)
            if equippedState == "clean" then addNumber(add, "Equipped Item Level", math.floor(equipped)) end
            if overallState == "clean" then addNumber(add, "Overall Item Level", math.floor(overall)) end
            return
        end
        if state ~= "clean" then return end
        local value, valueState = Classify(meta.value)
        if valueState ~= "clean" then return end
        if key:find("Regen", 1, true) and detail then
            local normal, firstState = Classify(detail[1])
            local active, secondState = Classify(detail[2])
            if firstState ~= "clean" or secondState ~= "clean" then return end
            local health = key:match("^Health") ~= nil
            local scale = key:match("P5$") and 5 or 1
            normal, active = normal * scale, active * scale
            local useSecond = key:match("^Casting") or meta.rate == ":casting" or meta.rate == ":combat"
            if (useSecond and active or normal) ~= value or normal == active
                or math.abs(normal) == math.huge or math.abs(active) == math.huge then return end
            local normalText, activeText = formatDetail(normal, "%.2f"), formatDetail(active, "%.2f")
            if normalText == activeText then return end
            add(health and "Out of combat" or "Normal", normalText, not useSecond and "active" or nil)
            add(health and "In combat" or "While casting", activeText, useSecond and "active" or nil)
        elseif key:match("Hit$") and detail then
            addPercent(add, "Hit from Rating", detail.rating)
            addPercent(add, "Hit Modifier", detail.modifier)
        elseif key == "RangedHaste" and detail then
            addPercent(add, "Base Ranged Haste", detail.base)
            addPercent(add, "Ammo Haste", detail.ammo)
        elseif key == "Stamina" then
            if readClean("UnitStat", 2, "player", 3) ~= value then return end
            local perStamina = readClean("UnitHPPerStamina", 1, "player")
            if perStamina ~= nil and readClean("UnitStat", 2, "player", 3) == value then
                addNumber(add, "Health from Stamina", math.min(20, value) + math.max(0, value - 20) * perStamina)
            end
        elseif key == "Intellect" then
            if readClean("UnitStat", 2, "player", 4) ~= value then return end
            if canUseMana() then
                addNumber(add, "Mana from Intellect", math.min(20, value) + math.max(0, value - 20) * 15)
            end
            local text = critFromAttribute(4, value)
            if text then add(critAttributes[4].label, text) end
        elseif key == "Spirit" then
            addSpirit(add, value)
        elseif key == "Strength" then
            if readShieldStrength() == value then
                addBlockFromStrength(add, value)
            end
        elseif key == "Agility" then
            addArmorFromAgility(add, value)
            if readClean("UnitStat", 2, "player", 2) ~= value then return end
            local text = critFromAttribute(2, value)
            local dodge = readClean("GetDodgeChanceFromAttribute", 1)
            if readClean("UnitStat", 2, "player", 2) ~= value then return end
            if text then add(critAttributes[2].label, text) end
            addFraction(add, "Dodge from Agility", dodge)
        elseif key == "Dodge" then
            if readClean("GetDodgeChance", 1) ~= value then return end
            local contribution = readClean("GetDodgeChanceFromAttribute", 1)
            if readClean("GetDodgeChance", 1) == value then addFraction(add, "Dodge from Agility", contribution) end
        elseif key == "Block" then
            if readClean("GetBlockChance", 1) ~= value then return end
            local block = readClean("GetShieldBlock", 1)
            if readClean("GetBlockChance", 1) == value then addNumber(add, "Block Value", block) end
        elseif key == "BlockValue" then
            if readClean("GetShieldBlock", 1) ~= value then return end
            local strength = readShieldStrength()
            local chance = readClean("GetBlockChance", 1)
            if strength and readShieldStrength() ~= strength then strength = nil end
            if readClean("GetShieldBlock", 1) ~= value then return end
            if strength ~= nil then addBlockFromStrength(add, strength) end
            addPercent(add, "Block", chance)
        elseif key == "Armor" then
            addArmor(add, value)
        elseif key == "Defense" then
            local fn = _G.UnitDefenseSkill
            if type(fn) ~= "function" then return end
            local ok, base, modifier = pcall(fn, "player")
            local cleanBase, baseState = Classify(base)
            local cleanModifier, modifierState = Classify(modifier)
            if ok and baseState == "clean" and modifierState == "clean"
                and math.max(0, cleanBase + cleanModifier) == value then
                addNumber(add, "Base Defense", cleanBase)
                if cleanModifier ~= 0 then addNumber(add, "Defense Modifier", cleanModifier, "%+.0f") end
            end
        elseif key:match("Resistance$") then
            local school = key:match("^(.+)Resistance$")
            local resistance, resistanceState = ReadResistance(school)
            if resistanceState ~= "clean" or resistance ~= value then return end
            local level = readClean("UnitLevel", 1, "player")
            resistance, resistanceState = ReadResistance(school)
            if level and level > 0 and resistanceState == "clean" and resistance == value then
                -- Match the character sheet's operation order before flooring.
                -- Algebraic simplification shifts some results by one point.
                local expected = 0.75 * value / (level * 5)
                addNumber(add, "Expected Resistance at Your Level", math.floor(expected * 100), "%.0f%%")
            end
        elseif key:match("Expertise$") then
            readExpertise(key, value, add)
        elseif key:match("Crit$") then
            addCrit(key, value, add)
        elseif key:match("^SpellPower") then
            addSpellPower(key, value, add)
        end
    end
end
