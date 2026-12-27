-- Run with Lua 5.1 from the repo root against the assembled Forever module.
local source = arg[1] or "StatsPro_Forever.lua"
local secret = setmetatable({}, {
    __add = function() error("secret arithmetic") end,
    __mul = function() error("secret arithmetic") end,
    __lt = function() error("secret comparison") end,
    __tostring = function() error("secret formatting") end,
})
local ratingReads, offhandReads, hasteReads = 0, 0, 0
local modifiers = { melee = 3, offhand = 4, ranged = -1, spell = 2 }
local class = "MAGE"
local agilityCritReads = 0
local agilityCrit = 0.0125
local rangedCrit = 5.45
local hasShield = true
local onAgilityCrit
local combat = false
local castingMana = 2
local primary = { 79, 25, 35, 25, 40 }
local env = setmetatable({
    GetBuildInfo = function() return "1.60.1", "71037", "Nov 20 2026", 16001 end,
    WOW_PROJECT_ID = 18,
    issecretvalue = function(value) return rawequal(value, secret) end,
    UnitClass = function() return "Mage", class end,
    UnitStat = function(_, index) return 15, primary[index] end,
    UnitHPPerStamina = function() return 10 end,
    GetSpellCritChanceFromStat = function(index, intellect)
        assert(index == 4 and intellect == 25)
        return 0.0325
    end,
    GetDodgeChanceFromAttribute = function() return 0.0425 end,
    GetDodgeChance = function() return 7.2 end,
    GetCritChance = function() return 4.97 end,
    GetRangedCritChance = function() return rangedCrit end,
    GetSpellCritChance = function() return 5.89 end,
    GetCritChanceFromStat = function(index, agility)
        assert(index == 2 and agility == primary[2])
        agilityCritReads = agilityCritReads + 1
        if onAgilityCrit then onAgilityCrit() end
        return agilityCrit
    end,
    GetHealthRegenFromSpirit = function() return 8 end,
    GetHealthRegen = function() return 14, 4 end,
    GetManaRegenFromSpirit = function() return 3 end,
    GetManaRegen = function() return 6, castingMana end,
    GetBlockChance = function() return 6.5 end,
    GetShieldBlock = function() return 27 end,
    UnitLevel = function() return 60 end,
    UnitEffectiveLevel = function() return 60 end,
    UnitDefenseSkill = function() return 300, 7 end,
    UnitArmor = function() return 1300, 1305 end,
    Enum = { Damageclass = { Frost = 5 } },
    UnitResistance = function(_, school)
        assert(school == 5)
        return 59, 1, 60
    end,
    C_PaperDollInfo = {
        GetArmorEffectiveness = function(armor, level)
            assert(armor == 1305 and level == 60)
            return 0.1
        end,
        GetArmorEffectivenessAgainstTarget = function(armor)
            assert(armor == 1305)
            return secret
        end,
        OffhandHasShield = function() return hasShield end,
    },
    CR_HIT_MELEE = 6, CR_HIT_RANGED = 7, CR_HIT_SPELL = 8,
    GetCombatRatingBonus = function(rating)
        ratingReads = ratingReads + 1
        return rating - 4
    end,
    GetHitModifier = function() return modifiers.melee end,
    GetOffhandHitModifier = function()
        offhandReads = offhandReads + 1
        return modifiers.offhand
    end,
    GetRangedHitModifier = function() return modifiers.ranged end,
    GetSpellHitModifier = function() return modifiers.spell end,
    GetRangedHaste = function()
        hasteReads = hasteReads + 1
        return 11, 7
    end,
}, { __index = _G })
env._G = env
local addon = { profileRuntime = { ReadCombatState = function() return combat end } }
setfenv(assert(loadfile(source)), env)("StatsPro", addon)
local F = addon.forever
assert(F.enabled)

local rows = {}
for _, group in pairs(F.rows) do
    for _, row in ipairs(group) do rows[row.key] = row end
end

-- HP/s and HP5 follow the same combat decision as adaptive MP5 in a single
-- HUD pass. The next pass must see a new decision, in either reading order.
do
    local original = addon.profileRuntime.ReadCombatState
    local reads = 0
    addon.profileRuntime.ReadCombatState = function() reads = reads + 1; return combat end
    local cold = {}
    combat = nil
    local _, unknown = rows.ManaRegenMP5.Read(false, cold)
    combat = true
    assert(unknown == "unknown" and rows.HealthRegenHP5.Read(cold) == 20,
        "an unavailable combat decision cannot suppress the first confirmed mode")
    for _, key in ipairs({ "HealthRegen", "HealthRegenHP5" }) do
        local shared = {}
        combat, reads = false, 0
        local mana, _, manaMode = rows.ManaRegenMP5.Read(false, shared)
        combat = true
        local hp, _, hpMode = rows[key].Read(shared)
        assert(reads == 1 and mana == 30 and manaMode == ":resting"
            and hp == 14 * rows[key].rateSeconds and hpMode == ":resting", "MP5 first, combat starts")
        shared = {}
        hp, _, hpMode = rows[key].Read(shared)
        combat = false
        mana, _, manaMode = rows.ManaRegenMP5.Read(false, shared)
        assert(reads == 2 and hp == 4 * rows[key].rateSeconds and hpMode == ":combat"
            and mana == 10 and manaMode == ":casting", "health first, combat ends")
        shared = {}
        mana, _, manaMode = rows.ManaRegenMP5.Read(false, shared)
        assert(reads == 3 and mana == 30 and manaMode == ":resting", "new pass returns to resting rates")
        combat, shared = true, {}
        mana, _, manaMode = rows.ManaRegenMP5.Read(true, shared)
        hp, _, hpMode = rows[key].Read(shared)
        assert(reads == 4 and mana == 30 and manaMode == ":resting"
            and hp == 4 * rows[key].rateSeconds and hpMode == ":combat", "fixed MP5 must not force resting health")
    end
    local originalMana = env.GetManaRegen
    for _, unavailable in ipairs({
        function() return 6, secret end,
        function() return 6, nil end,
        function() error("mana unavailable") end,
    }) do
        local shared = {}
        env.GetManaRegen = unavailable
        local _, state = rows.ManaRegenMP5.Read(false, shared)
        env.GetManaRegen = originalMana
        assert(state ~= "clean" and rows.HealthRegenHP5.Read(shared) == 20
            and rows.ManaRegenMP5.Read(false, shared) == 10, "failed mana readings never replace a clean sample")
    end
    combat = false
    addon.profileRuntime.ReadCombatState = original
end

local function build(key, state, value, detail)
    local entries = {}
    F.BuildStatTooltip({ key = key, state = state, value = value, detail = detail }, function(label, text)
        assert(not entries[label], "duplicate detail: " .. label)
        assert(type(text) == "string" and not env.issecretvalue(text))
        entries[label] = text
    end)
    return entries
end

for _, key in ipairs({ "ManaRegen", "CastingManaRegen", "HealthRegen" }) do
    local health = key == "HealthRegen"
    local perFive = key .. (health and "HP5" or "MP5")
    local selected = key == "CastingManaRegen" and 2 or 1
    local pair = { 1.23011, 1.23012 }
    assert(next(build(perFive, "clean", pair[selected] * 5, pair)) == nil,
        perFive .. " omits rates that both display as 6.15")
    pair = { 1.232, 1.23 }
    assert(next(build(key, "clean", pair[selected], pair)) == nil,
        key .. " omits rates that both display as 1.23")
    local details = build(perFive, "clean", pair[selected] * 5, pair)
    assert(details[health and "Out of combat" or "Normal"] == "6.16"
        and details[health and "In combat" or "While casting"] == "6.15",
        perFive .. " retains rates that differ at five-second precision")
end

local sample = {}
local melee, meleeState, meleeSuffix, meleeDetail = rows.MeleeHit.Read(sample)
local offhand, offhandState, offhandSuffix, offhandDetail = rows.OffhandHit.Read(sample)
assert(melee == 5 and meleeState == "clean" and meleeSuffix == nil)
assert(offhand == 6 and offhandState == "clean" and offhandSuffix == nil)
assert(ratingReads == 1 and offhandReads == 1, "selected melee channels share one rating read")
modifiers.offhand = 999
local hit = build("MeleeHit", "clean", melee, meleeDetail)
assert(hit["Hit from Rating"] == "2.00%" and hit["Hit Modifier"] == "3.00%")
hit = build("OffhandHit", "clean", offhand, offhandDetail)
assert(hit["Hit from Rating"] == "2.00%" and hit["Hit Modifier"] == "4.00%")
assert(ratingReads == 1 and offhandReads == 1, "hover does not resample hit")
local function checkChannel(key, expected, modifier)
    local value, state, _, detail = rows[key].Read(sample)
    assert(value == expected and state == "clean")
    local info = build(key, state, value, detail)
    assert(info["Hit Modifier"] == modifier)
end
checkChannel("RangedHit", 2, "-1.00%")
checkChannel("SpellHit", 6, "2.00%")
assert(next(build("OffhandHit", "stale", offhand, offhandDetail)) == nil)
modifiers.offhand = secret
local _, restrictedState, _, restrictedHit = rows.OffhandHit.Read({})
assert(restrictedState == "unknown" and restrictedHit == nil)
local _, _, suffix = rows.MeleeHit.Read()
assert(suffix == nil, "standalone readings do not overload the visibility key")

local haste, hasteState, hasteSuffix, hasteDetail = rows.RangedHaste.Read()
assert(haste == 18 and hasteState == "clean" and hasteSuffix == nil and hasteReads == 1)
local hasteEntries = build("RangedHaste", hasteState, haste, hasteDetail)
assert(hasteEntries["Base Ranged Haste"] == "11.00%" and hasteEntries["Ammo Haste"] == "7.00%")
local rounded = build("RangedHaste", "clean", -0.007, { base = -0.001, ammo = -0.006 })
assert(rounded["Base Ranged Haste"] == "0.00%" and rounded["Ammo Haste"] == "-0.01%")
assert(hasteReads == 1, "hover does not resample ranged haste")
env.GetRangedHaste = function() return secret, 0 end
local protected, protectedState, _, protectedDetail = rows.RangedHaste.Read()
assert(protectedState == "secret" and rawequal(protected, secret))
assert(protectedDetail == nil)

assert(build("Stamina", "clean", 35)["Health from Stamina"] == "170")
assert(next(build("Stamina", "clean", 36)) == nil)
primary[3] = 12
assert(build("Stamina", "clean", 12)["Health from Stamina"] == "12")
assert(next(build("Stamina", "secret", secret)) == nil)
local intellect = build("Intellect", "clean", 25)
assert(intellect["Mana from Intellect"] == "95" and intellect["Spell Crit from Intellect"] == "3.25%")
assert(next(build("Intellect", "clean", 26)) == nil)
class = "WARRIOR"
assert(not build("Intellect", "clean", 25)["Mana from Intellect"])
class = "MAGE"
local spirit = build("Spirit", "clean", 40)
assert(spirit["Health Regen from Spirit / 5 sec (standing)"] == "30.00" and spirit["Health Regen / 5 sec"] == "70.00")
assert(spirit["Mana Regen from Spirit / 5 sec"] == "15.00" and spirit["Mana Regen / 5 sec"] == "30.00")
assert(spirit["Casting Mana Regen / 5 sec"] == nil, "the resting rate has its own label")
combat = true
local combatSpirit = build("Spirit", "clean", 40)
assert(combatSpirit["Health Regen / 5 sec"] == "20.00" and combatSpirit["Casting Mana Regen / 5 sec"] == "10.00",
    "Spirit tooltip uses the same combat regen rates as the corresponding HUD rows")
assert(combatSpirit["Mana Regen / 5 sec"] == nil, "the casting rate cannot appear under the resting label")
assert(combatSpirit["Mana Regen from Spirit / 5 sec"] == nil, "resting Spirit mana cannot explain the casting total")
castingMana = secret
assert(build("Spirit", "clean", 40)["Casting Mana Regen / 5 sec"] == nil,
    "restricted combat MP5 stays out of tooltip arithmetic")
combat = nil
local unknownSpirit = build("Spirit", "clean", 40)
assert(unknownSpirit["Mana Regen / 5 sec"] == nil and unknownSpirit["Casting Mana Regen / 5 sec"] == nil
    and unknownSpirit["Mana Regen from Spirit / 5 sec"] == nil, "unknown combat state cannot authorize either MP5 rate")
combat, castingMana = false, 2
assert(next(build("Spirit", "clean", 39)) == nil, "different current spirit cannot supplement the last render")
assert(build("Strength", "clean", 79)["Block Value from Strength"] == "3")
assert(next(build("Strength", "clean", 78)) == nil)
hasShield = false
assert(not build("Strength", "clean", 79)["Block Value from Strength"])
local agility = build("Agility", "clean", 25)
assert(agility["Dodge from Agility"] == "4.25%")
assert(agility["Physical Crit from Agility"] == "1.25%" and agilityCritReads == 1)
local earlierAgility = build("Agility", "clean", 26)
assert(earlierAgility["Base Armor from Agility"] == "52" and not earlierAgility["Physical Crit from Agility"])
assert(agilityCritReads == 1, "a different current Agility must not be used to supplement an old reading")
for key, total in pairs({ MeleeCrit = 4.97, RangedCrit = 5.45 }) do
    local crit = build(key, "clean", total)
    assert(crit["Physical Crit from Agility"] == agility["Physical Crit from Agility"])
    assert(not crit["Melee Crit"] and not crit["Ranged Crit"] and not crit["Spell Crit"],
        "other critical chances are not sources of the hovered total")
    assert(next(build(key, "clean", total + 1)) == nil)
end
assert(build("SpellCrit", "clean", 5.89)["Spell Crit from Intellect"] == intellect["Spell Crit from Intellect"])
assert(next(build("SpellCrit", "stale", 5.89)) == nil)
onAgilityCrit = function() rangedCrit = 6.45 end
assert(next(build("RangedCrit", "clean", 5.45)) == nil, "a changed total cannot take a newer contribution")
rangedCrit = 5.45
onAgilityCrit = function() primary[2] = 26 end
assert(next(build("RangedCrit", "clean", 5.45)) == nil, "a changed attribute invalidates the contribution")
primary[2] = 25
local mixedAgility = build("Agility", "clean", 25)
assert(mixedAgility["Base Armor from Agility"] == "50" and not mixedAgility["Dodge from Agility"]
    and not mixedAgility["Physical Crit from Agility"], "do not combine old Agility with new avoidance")
onAgilityCrit = nil
primary[2] = 25
local points = 20
env.CR_CRIT_RANGED = 10
env.GetCombatRating = function() return points end
onAgilityCrit = function() points = 25 end
local mixedRating = build("RangedCrit", "clean", 5.45)
assert(mixedRating.Agility == "25" and not mixedRating["Crit from Rating"] and not mixedRating["Crit Rating"],
    "a rating change while reading Agility invalidates only the rating contribution")
onAgilityCrit = nil
env.CR_CRIT_RANGED, env.GetCombatRating = nil, nil
agilityCrit = secret
assert(not build("Agility", "clean", 25)["Physical Crit from Agility"])
assert(next(build("RangedCrit", "clean", 5.45)) == nil)
primary[4] = secret
assert(next(build("SpellCrit", "clean", 5.89)) == nil)
primary[4] = 25
assert(build("Dodge", "clean", 7.2)["Dodge from Agility"] == agility["Dodge from Agility"])
assert(next(build("Dodge", "clean", 5)) == nil)
for locale, labels in pairs(F.labels) do
    local label = labels["Physical Crit from Agility"]
    assert(type(label) == "string" and label ~= "", "missing Agility crit label for " .. locale)
    assert(labels["Base Armor from Agility"], "missing base Agility armor label for " .. locale)
    assert(labels["Health Regen from Spirit / 5 sec (standing)"], "missing standing Spirit label for " .. locale)
end
assert(build("Block", "clean", 6.5)["Block Value"] == "27")
assert(next(build("Block", "clean", 7.5)) == nil)
assert(build("BlockValue", "clean", 27)["Block"] == "6.50%")
assert(not build("BlockValue", "clean", 27)["Block Value from Strength"])
hasShield = true
assert(build("BlockValue", "clean", 27)["Block Value from Strength"] == "3")
local armor = build("Armor", "clean", 1305)
assert(armor["Base Armor from Agility"] == agility["Base Armor from Agility"])
assert(armor["Damage Reduction at Your Level"] == "10.00%" and not armor["Damage Reduction Against Target"])
assert(next(build("Armor", "clean", 1705)) == nil)
local defense = build("Defense", "clean", 307)
assert(defense["Base Defense"] == "300" and defense["Defense Modifier"] == "+7")
do
    local original = env.UnitDefenseSkill
    env.UnitDefenseSkill = function() return 2147483749, 2147483749 end
    local large = build("Defense", "clean", 4294967498)
    assert(large["Base Defense"] == "2147483749" and large["Defense Modifier"] == "+2147483749")
    env.UnitDefenseSkill = original
end
assert(build("FrostResistance", "clean", 60)["Expected Resistance at Your Level"] == "15%")
assert(next(build("FrostResistance", "clean", 45)) == nil)
do
    local original = env.UnitResistance
    -- Frozen level-60 character sheet results on both sides of rounding boundaries.
    for _, sample in ipairs({ { 115, "28%" }, { 116, "28%" }, { 117, "29%" },
        { 228, "56%" }, { 232, "57%" }, { 300, "75%" }, { 500, "125%" } }) do
        env.UnitResistance = function() return 0, 0, sample[1] end
        assert(build("FrostResistance", "clean", sample[1])["Expected Resistance at Your Level"] == sample[2],
            "expected character sheet resistance for " .. sample[1])
    end
    env.UnitResistance = original
end

-- A form, equipment or buff change can make the hovered row stale part way
-- through reading its related values. No half-built breakdown should escape.
local function duringRead(key, value, source, change)
    local original = env[source]
    env[source] = function(...)
        change()
        return original(...)
    end
    local info = build(key, "clean", value)
    env[source] = original
    return info
end
agilityCrit = 0.0125
local changedAgility = duringRead("Agility", 25, "GetDodgeChanceFromAttribute", function() primary[2] = 26 end)
assert(not changedAgility["Physical Crit from Agility"] and not changedAgility["Dodge from Agility"],
    "Agility changes before both live contributions have been read")
primary[2] = 25
assert(next(duringRead("Stamina", 12, "UnitHPPerStamina", function() primary[3] = secret end)) == nil,
    "Stamina becomes protected while reading health per point")
primary[3] = 12
assert(next(duringRead("Spirit", 40, "GetManaRegen", function() primary[5] = 41 end)) == nil,
    "Spirit changes while reading its regeneration")
primary[5] = 40
local changingCombat = duringRead("Spirit", 40, "GetHealthRegen", function() combat = true end)
assert(changingCombat["Health Regen / 5 sec"] == "70.00" and changingCombat["Mana Regen / 5 sec"] == "30.00"
    and not changingCombat["Casting Mana Regen / 5 sec"], "Spirit uses one combat mode for both rates")
assert(build("Spirit", "clean", 40)["Casting Mana Regen / 5 sec"] == "10.00", "the next sample sees combat")
combat = false
local chance = env.GetBlockChance
assert(next(duringRead("Block", 6.5, "GetShieldBlock", function()
    env.GetBlockChance = function() return 7 end
end)) == nil, "block chance changes while reading block value")
env.GetBlockChance = chance
local shieldBlock, strengthReads = env.GetShieldBlock, 0
assert(next(duringRead("BlockValue", 27, "UnitStat", function()
    strengthReads = strengthReads + 1
    if strengthReads == 2 then env.GetShieldBlock = function() return 0 end end
end)) == nil, "the shield changes while verifying Strength")
env.GetShieldBlock = shieldBlock
local armorSource = env.UnitArmor
assert(next(duringRead("Armor", 1305, "UnitEffectiveLevel", function()
    env.UnitArmor = function() return 1300, secret end
end)) == nil, "armor becomes protected while reading damage reduction")
env.UnitArmor = armorSource
local changedArmor = duringRead("Armor", 1305, "UnitEffectiveLevel", function() primary[2] = 26 end)
assert(not changedArmor["Base Armor from Agility"] and changedArmor["Damage Reduction at Your Level"] == "10.00%",
    "changing Agility drops its contribution without losing verified damage reduction")
primary[2] = 25
local resist = env.UnitResistance
assert(next(duringRead("FrostResistance", 60, "UnitLevel", function()
    env.UnitResistance = function() return 0, 0, 0 end
end)) == nil, "resistance buff expires while reading character level")
env.UnitResistance = resist
local fire, changeSchool = 120, false
env.GetSpellBonusDamage = function(school)
    if school == 3 then return fire end
    if changeSchool and school == 7 then fire = 150 end
    return 100
end
assert(build("SpellPowerFire", "clean", 120)["Frost Spell Power"] == "100")
changeSchool = true
assert(next(build("SpellPowerFire", "clean", 120)) == nil, "school bonus changes while reading sibling schools")

local itemLevel = build("ItemLevel", "stale", nil, { equipped = 80.8, overall = 100.1 })
assert(itemLevel["Equipped Item Level"] == "80" and itemLevel["Overall Item Level"] == "100")

-- Check the HUD's decision to create a shared sample when only one mana and
-- one health row are enabled. A standalone reader test cannot cover this.
do
    local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
    local fighting, enter = false, false
    local game, subject, test = fixtures.loadStatsPro("enUS", {
        forever = true, unitClassToken = "DRUID", classID = 11,
        unitGUID = function() return "Player-ForeverMixedRates" end,
        inCombatLockdown = function() return fighting end,
        foreverAPIs = {
            GetManaRegen = function()
                if enter then fighting = true end
                return 6, 1
            end,
            GetHealthRegen = function() return 7, 3 end,
        },
    })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    for _, row in ipairs(subject.forever.rows.utility) do settings[row.showKey] = false end
    settings.showTertiary, settings.showManaRegenMP5 = true, true
    for _, key in ipairs({ "showHealthRegen", "showHealthRegenHP5" }) do
        settings[key], fighting, enter = true, false, false
        test.cacheSettings()
        enter = true
        local resting = test.buildRenderBlocks()[3].targetRows
        assert(resting[1].value == 30 and resting[2].value == (key == "showHealthRegen" and 7 or 35),
            "MP5 and " .. key .. " must not mix combat modes in one HUD pass")
        local active = test.buildRenderBlocks()[3].targetRows
        assert(active[1].value == 5 and active[2].value == (key == "showHealthRegen" and 3 or 15),
            "MP5 and " .. key .. " both see the transition on the next HUD pass")
        settings[key] = false
    end
end
print("Forever native tooltip detail sources passed")
