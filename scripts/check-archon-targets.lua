local args = { ... }

local DEFAULT_PATH = "StatsPro_ArchonTargets.lua"
local DEFAULT_STATSPRO_LUA_PATH = "StatsPro.lua"
local REQUIRED_STATS = { "crit", "haste", "mastery", "versatility" }
local MAX_TARGET_VALUE = 100000

local SPECS = {
    { specID = 250, classToken = "DEATHKNIGHT", classSlug = "death-knight", specKey = "blood", specSlug = "blood" },
    { specID = 251, classToken = "DEATHKNIGHT", classSlug = "death-knight", specKey = "frost", specSlug = "frost" },
    { specID = 252, classToken = "DEATHKNIGHT", classSlug = "death-knight", specKey = "unholy", specSlug = "unholy" },
    { specID = 577, classToken = "DEMONHUNTER", classSlug = "demon-hunter", specKey = "havoc", specSlug = "havoc" },
    { specID = 1480, classToken = "DEMONHUNTER", classSlug = "demon-hunter", specKey = "devourer", specSlug = "devourer" },
    { specID = 581, classToken = "DEMONHUNTER", classSlug = "demon-hunter", specKey = "vengeance", specSlug = "vengeance" },
    { specID = 102, classToken = "DRUID", classSlug = "druid", specKey = "balance", specSlug = "balance" },
    { specID = 103, classToken = "DRUID", classSlug = "druid", specKey = "feral", specSlug = "feral" },
    { specID = 104, classToken = "DRUID", classSlug = "druid", specKey = "guardian", specSlug = "guardian" },
    { specID = 105, classToken = "DRUID", classSlug = "druid", specKey = "restoration", specSlug = "restoration" },
    { specID = 1473, classToken = "EVOKER", classSlug = "evoker", specKey = "augmentation", specSlug = "augmentation" },
    { specID = 1467, classToken = "EVOKER", classSlug = "evoker", specKey = "devastation", specSlug = "devastation" },
    { specID = 1468, classToken = "EVOKER", classSlug = "evoker", specKey = "preservation", specSlug = "preservation" },
    { specID = 253, classToken = "HUNTER", classSlug = "hunter", specKey = "beast-mastery", specSlug = "beast-mastery" },
    { specID = 254, classToken = "HUNTER", classSlug = "hunter", specKey = "marksmanship", specSlug = "marksmanship" },
    { specID = 255, classToken = "HUNTER", classSlug = "hunter", specKey = "survival", specSlug = "survival" },
    { specID = 62, classToken = "MAGE", classSlug = "mage", specKey = "arcane", specSlug = "arcane" },
    { specID = 63, classToken = "MAGE", classSlug = "mage", specKey = "fire", specSlug = "fire" },
    { specID = 64, classToken = "MAGE", classSlug = "mage", specKey = "frost", specSlug = "frost" },
    { specID = 268, classToken = "MONK", classSlug = "monk", specKey = "brewmaster", specSlug = "brewmaster" },
    { specID = 270, classToken = "MONK", classSlug = "monk", specKey = "mistweaver", specSlug = "mistweaver" },
    { specID = 269, classToken = "MONK", classSlug = "monk", specKey = "windwalker", specSlug = "windwalker" },
    { specID = 65, classToken = "PALADIN", classSlug = "paladin", specKey = "holy", specSlug = "holy" },
    { specID = 66, classToken = "PALADIN", classSlug = "paladin", specKey = "protection", specSlug = "protection" },
    { specID = 70, classToken = "PALADIN", classSlug = "paladin", specKey = "retribution", specSlug = "retribution" },
    { specID = 256, classToken = "PRIEST", classSlug = "priest", specKey = "discipline", specSlug = "discipline" },
    { specID = 257, classToken = "PRIEST", classSlug = "priest", specKey = "holy", specSlug = "holy" },
    { specID = 258, classToken = "PRIEST", classSlug = "priest", specKey = "shadow", specSlug = "shadow" },
    { specID = 259, classToken = "ROGUE", classSlug = "rogue", specKey = "assassination", specSlug = "assassination" },
    { specID = 260, classToken = "ROGUE", classSlug = "rogue", specKey = "outlaw", specSlug = "outlaw" },
    { specID = 261, classToken = "ROGUE", classSlug = "rogue", specKey = "subtlety", specSlug = "subtlety" },
    { specID = 262, classToken = "SHAMAN", classSlug = "shaman", specKey = "elemental", specSlug = "elemental" },
    { specID = 263, classToken = "SHAMAN", classSlug = "shaman", specKey = "enhancement", specSlug = "enhancement" },
    { specID = 264, classToken = "SHAMAN", classSlug = "shaman", specKey = "restoration", specSlug = "restoration" },
    { specID = 265, classToken = "WARLOCK", classSlug = "warlock", specKey = "affliction", specSlug = "affliction" },
    { specID = 266, classToken = "WARLOCK", classSlug = "warlock", specKey = "demonology", specSlug = "demonology" },
    { specID = 267, classToken = "WARLOCK", classSlug = "warlock", specKey = "destruction", specSlug = "destruction" },
    { specID = 71, classToken = "WARRIOR", classSlug = "warrior", specKey = "arms", specSlug = "arms" },
    { specID = 72, classToken = "WARRIOR", classSlug = "warrior", specKey = "fury", specSlug = "fury" },
    { specID = 73, classToken = "WARRIOR", classSlug = "warrior", specKey = "protection", specSlug = "protection" },
}

local PROFILES = {
    mythicPlusCurrent = {
        label = "M+ Current",
        title = "M+ Target",
        activity = "mythic-plus",
        bracket = "10",
        dungeon = "all-dungeons",
        window = "this-week",
        sampleWindow = "last-14-days",
        difficultyLabel = "+7 to +20",
    },
    mythicPlusHighKeys = {
        label = "M+ High Keys",
        title = "M+ Target",
        activity = "mythic-plus",
        bracket = "high-keys",
        dungeon = "all-dungeons",
        window = "this-week",
        sampleWindow = "last-14-days",
        difficultyLabel = "High Keys",
    },
    raidNormal = {
        label = "Raid Normal All Bosses",
        title = "Raid Target",
        activity = "raid",
        difficulty = "normal",
        boss = "all-bosses",
        window = "last-14-days",
        sampleWindow = "last-14-days",
        difficultyLabel = "Normal",
    },
    raidHeroic = {
        label = "Raid Heroic All Bosses",
        title = "Raid Target",
        activity = "raid",
        difficulty = "heroic",
        boss = "all-bosses",
        window = "last-14-days",
        sampleWindow = "last-14-days",
        difficultyLabel = "Heroic",
    },
    raidMythic = {
        label = "Raid Mythic All Bosses",
        title = "Raid Target",
        activity = "raid",
        difficulty = "mythic",
        boss = "all-bosses",
        window = "last-14-days",
        sampleWindow = "last-14-days",
        difficultyLabel = "Mythic",
    },
}

local PROFILE_ORDER = {
    "mythicPlusCurrent",
    "mythicPlusHighKeys",
    "raidNormal",
    "raidHeroic",
    "raidMythic",
}

local LEGACY_V2_PROFILES = {
    mythicPlus = {
        label = "M+ High Keys",
        title = "M+ Target",
        activity = "mythic-plus",
        bracket = "high-keys",
        dungeon = "all-dungeons",
        window = "this-week",
    },
    raid = {
        label = "Raid Mythic All Bosses",
        title = "Raid Target",
        activity = "raid",
        difficulty = "mythic",
        boss = "all-bosses",
        window = "last-14-days",
    },
}

local LEGACY_V2_PROFILE_ORDER = { "mythicPlus", "raid" }
local LEGACY_V2_CANONICAL_KEYS = {
    mythicPlus = "mythicPlusHighKeys",
    raid = "raidMythic",
}

local function fail(message)
    error(message, 0)
end

local function read_file(path)
    local file, err = io.open(path, "rb")
    if file then
        local text = file:read("*a")
        file:close()
        return text
    else
        fail("cannot read " .. path .. ": " .. tostring(err))
    end
end

local function count_keys(tbl)
    local count = 0
    for _ in pairs(tbl or {}) do
        count = count + 1
    end
    return count
end

local function expect_type(value, expected, context)
    if type(value) ~= expected then
        fail(context .. " must be " .. expected .. ", got " .. type(value))
    end
end

local function expect_equal(actual, expected, context)
    if actual ~= expected then
        fail(context .. " must be " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

local function make_key_set(keys)
    local set = {}
    for _, key in ipairs(keys) do
        set[key] = true
    end
    return set
end

local function validate_exact_keys(tbl, allowedKeys, context)
    expect_type(tbl, "table", context)
    for key in pairs(tbl) do
        if not allowedKeys[key] then
            fail(context .. " has unexpected key " .. tostring(key))
        end
    end
    for key in pairs(allowedKeys) do
        if tbl[key] == nil then
            fail(context .. " missing key " .. tostring(key))
        end
    end
end

local function is_finite_positive_integer(value)
    return type(value) == "number"
        and value == value
        and value > 0
        and value < math.huge
        and math.floor(value) == value
end

local function expected_url(spec, profileKey, schemaVersion)
    local profiles = schemaVersion == 2 and LEGACY_V2_PROFILES or PROFILES
    local profile = profiles[profileKey]
    if not profile then
        fail("unknown profile key " .. tostring(profileKey))
    end
    if profile.activity == "raid" then
        return "https://www.archon.gg/wow/builds/" .. spec.specSlug .. "/" .. spec.classSlug
            .. "/raid/overview/" .. profile.difficulty .. "/" .. profile.boss
    end
    return "https://www.archon.gg/wow/builds/" .. spec.specSlug .. "/" .. spec.classSlug
        .. "/mythic-plus/overview/" .. profile.bracket .. "/" .. profile.dungeon .. "/" .. profile.window
end

local function days_in_month(year, month)
    local days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    if month == 2 and ((year % 400 == 0) or (year % 4 == 0 and year % 100 ~= 0)) then
        return 29
    end
    return days[month]
end

local function parse_date(value, context)
    expect_type(value, "string", context)
    local y, m, d = value:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not y then
        fail(context .. " must use YYYY-MM-DD, got " .. value)
    end
    local year, month, day = tonumber(y), tonumber(m), tonumber(d)
    if year < 1 then
        fail(context .. " has invalid year: " .. value)
    end
    if month < 1 or month > 12 then
        fail(context .. " has invalid month: " .. value)
    end
    local maxDay = days_in_month(year, month)
    if day < 1 or day > maxDay then
        fail(context .. " has invalid day: " .. value)
    end
    return { year = year, month = month, day = day, value = value }
end

local function date_to_day(date)
    local precedingYears = date.year - 1
    local days = 365 * precedingYears + math.floor(precedingYears / 4)
        - math.floor(precedingYears / 100) + math.floor(precedingYears / 400)
    for month = 1, date.month - 1 do
        days = days + days_in_month(date.year, month)
    end
    return days + date.day
end

local function validate_date(value, context, options, today)
    local ageDays = today - date_to_day(parse_date(value, context))
    if ageDays < -1 then
        fail(context .. " is in the future: " .. value)
    end
    if options.maxAgeDays and not options.allowStale and ageDays > options.maxAgeDays then
        fail(context .. " is stale: " .. value .. " is " .. tostring(ageDays) .. " day(s) old, max " .. tostring(options.maxAgeDays))
    end
end

local function contains_exactly_required_stats(tbl, context)
    expect_type(tbl, "table", context)
    expect_equal(count_keys(tbl), #REQUIRED_STATS, context .. " key count")
    for _, key in ipairs(REQUIRED_STATS) do
        local value = tbl[key]
        local valueContext = context .. "." .. key
        if not is_finite_positive_integer(value) then
            fail(valueContext .. " must be a positive finite integer")
        end
        if value > MAX_TARGET_VALUE then
            fail(valueContext .. " value " .. tostring(value)
                .. " exceeds ceiling " .. tostring(MAX_TARGET_VALUE))
        end
    end
end

local function validate_order(order, context)
    expect_type(order, "table", context)
    expect_equal(count_keys(order), #REQUIRED_STATS, context .. " entry count")
    local seen = {}
    for _, key in ipairs(order) do
        if type(key) ~= "string" then
            fail(context .. " entries must be strings")
        end
        seen[key] = (seen[key] or 0) + 1
    end
    for _, key in ipairs(REQUIRED_STATS) do
        if seen[key] ~= 1 then
            fail(context .. " must contain " .. key .. " exactly once")
        end
    end
    expect_equal(count_keys(seen), #REQUIRED_STATS, context .. " unique key count")
end

local function count_plain_occurrences(text, needle)
    if not text or not needle or needle == "" then
        return nil
    end
    local count = 0
    local index = 1
    while true do
        local startIndex, endIndex = string.find(text, needle, index, true)
        if not startIndex then
            break
        end
        count = count + 1
        index = endIndex + 1
    end
    return count
end

local function count_pattern_occurrences(text, pattern)
    local count = 0
    for _ in string.gmatch(text or "", pattern) do
        count = count + 1
    end
    return count
end

local function count_target_lines(text)
    local count = 0
    for line in string.gmatch((text or "") .. "\n", "([^\n]*)\n") do
        local stat = string.match(line, "^%s+([%a]+)%s*=%s*%d+%s*,")
        if stat then
            local required = false
            for _, key in ipairs(REQUIRED_STATS) do
                if stat == key then
                    required = true
                    break
                end
            end
            if required then
                count = count + 1
            end
        end
    end
    return count
end

local function validate_raw_text_shape(text, profileCount, expectedSpecCount, unavailableSpecCount)
    if not text then
        return
    end
    profileCount = profileCount or #PROFILE_ORDER
    expectedSpecCount = expectedSpecCount or (#SPECS * profileCount)
    local sourceUrlCount = count_pattern_occurrences(text, 'sourceUrl%s*=%s*"https://www%.archon%.gg/wow/builds/')
    local expectedSourceCount = expectedSpecCount + (unavailableSpecCount or 0)
    if sourceUrlCount ~= expectedSourceCount then
        fail("generated file must contain exactly " .. tostring(expectedSourceCount) .. " Archon sourceUrl entries, got " .. tostring(sourceUrlCount))
    end

    local targetCount = count_target_lines(text)
    if targetCount ~= (expectedSpecCount * #REQUIRED_STATS) then
        fail("generated file must contain exactly " .. tostring(expectedSpecCount * #REQUIRED_STATS) .. " secondary-stat target entries, got " .. tostring(targetCount))
    end

    local capturedAtCount = count_pattern_occurrences(text, 'capturedAt%s*=%s*"%d%d%d%d%-%d%d%-%d%d"')
    if capturedAtCount ~= profileCount then
        fail("generated file must contain exactly " .. tostring(profileCount) .. " capturedAt entries, got " .. tostring(capturedAtCount))
    end
end

local function parse_generated_lua(text, sourceName)
    local parser = {
        text = text or "",
        sourceName = sourceName or "generated file",
        index = 1,
        length = #(text or ""),
    }

    local function at_end()
        return parser.index > parser.length
    end

    local function peek(offset)
        offset = offset or 0
        local position = parser.index + offset
        if position > parser.length then return "" end
        return string.sub(parser.text, position, position)
    end

    local function parse_fail(message)
        fail(parser.sourceName .. ": " .. message .. " near byte " .. tostring(parser.index))
    end

    local function skip_ws_and_comments()
        while not at_end() do
            local c = peek()
            if c == " " or c == "\t" or c == "\r" or c == "\n" then
                parser.index = parser.index + 1
            elseif c == "-" and peek(1) == "-" then
                if peek(2) == "[" then
                    parse_fail("long comments are not valid generated data")
                end
                parser.index = parser.index + 2
                while not at_end() and peek() ~= "\n" do
                    parser.index = parser.index + 1
                end
            else
                return
            end
        end
    end

    local function consume_literal(value)
        skip_ws_and_comments()
        if string.sub(parser.text, parser.index, parser.index + #value - 1) == value then
            parser.index = parser.index + #value
            return true
        end
        return false
    end

    local function expect_literal(value)
        if not consume_literal(value) then
            parse_fail("expected " .. value)
        end
    end

    local function parse_identifier(optional)
        skip_ws_and_comments()
        local startIndex, endIndex = string.find(parser.text, "^[_%a][_%w]*", parser.index)
        if not startIndex then
            if optional then return nil end
            parse_fail("expected identifier")
        end
        parser.index = endIndex + 1
        return string.sub(parser.text, startIndex, endIndex)
    end

    local function parse_string()
        skip_ws_and_comments()
        if peek() ~= '"' then
            parse_fail("expected string")
        end
        parser.index = parser.index + 1
        local parts = {}
        while not at_end() do
            local c = peek()
            if c == '"' then
                parser.index = parser.index + 1
                return table.concat(parts)
            end
            if c == "\n" or c == "\r" then
                parse_fail("unterminated string")
            end
            if c == "\\" then
                local escaped = peek(1)
                if escaped ~= '"' and escaped ~= "\\" then
                    parse_fail("unsupported string escape")
                end
                parts[#parts + 1] = escaped
                parser.index = parser.index + 2
            else
                parts[#parts + 1] = c
                parser.index = parser.index + 1
            end
        end
        parse_fail("unterminated string")
    end

    local function parse_integer()
        skip_ws_and_comments()
        if not string.match(peek(), "^[1-9]$") then
            parse_fail("expected positive integer")
        end
        local startIndex = parser.index
        parser.index = parser.index + 1
        while string.match(peek(), "^%d$") do
            parser.index = parser.index + 1
        end
        if string.match(peek(), "^[%w_%.%-]$") then
            parse_fail("invalid integer literal")
        end
        local value = tonumber(string.sub(parser.text, startIndex, parser.index - 1))
        if not is_finite_positive_integer(value) then
            parse_fail("expected positive finite integer")
        end
        return value
    end

    local parse_value

    local function assign_field(tbl, seenKeys, key, value)
        if seenKeys[key] then
            parse_fail("duplicate key " .. tostring(key))
        end
        seenKeys[key] = true
        tbl[key] = value
    end

    local function parse_table_value()
        expect_literal("{")
        local out = {}
        local seenKeys = {}
        local arrayIndex = 1

        skip_ws_and_comments()
        if consume_literal("}") then
            return out
        end

        while true do
            skip_ws_and_comments()
            local c = peek()
            if c == '"' then
                out[arrayIndex] = parse_string()
                arrayIndex = arrayIndex + 1
            elseif c == "[" then
                expect_literal("[")
                local key = parse_string()
                expect_literal("]")
                expect_literal("=")
                assign_field(out, seenKeys, key, parse_value())
            else
                local key = parse_identifier(false)
                expect_literal("=")
                assign_field(out, seenKeys, key, parse_value())
            end

            skip_ws_and_comments()
            if consume_literal(",") then
                skip_ws_and_comments()
                if consume_literal("}") then
                    return out
                end
            elseif consume_literal("}") then
                return out
            else
                parse_fail("expected ',' or '}'")
            end
        end
    end

    parse_value = function()
        skip_ws_and_comments()
        local c = peek()
        if c == "{" then
            return parse_table_value()
        elseif c == '"' then
            return parse_string()
        elseif string.match(c, "^%d$") then
            return parse_integer()
        end
        parse_fail("expected value")
    end

    skip_ws_and_comments()
    local rootName = parse_identifier(false)
    if rootName ~= "StatsProArchonTargets" then
        parse_fail("expected StatsProArchonTargets root assignment")
    end
    expect_literal("=")
    local root = parse_table_value()
    skip_ws_and_comments()
    if not at_end() then
        parse_fail("expected end of file")
    end
    return root
end

local function validate_spec_manifest()
    local seenSpecIDs = {}
    local seenClassSpecs = {}
    for _, spec in ipairs(SPECS) do
        if type(spec.specID) ~= "number" or spec.specID <= 0 or math.floor(spec.specID) ~= spec.specID then
            fail("SPECS entry " .. tostring(spec.classToken) .. "/" .. tostring(spec.specKey) .. " must define positive integer specID")
        end
        local specIDKey = tostring(spec.specID)
        if seenSpecIDs[specIDKey] then
            fail("SPECS duplicate specID " .. specIDKey .. " for " .. tostring(spec.classToken) .. "/" .. tostring(spec.specKey))
        end
        seenSpecIDs[specIDKey] = true

        local classSpecKey = tostring(spec.classToken) .. "/" .. tostring(spec.specKey)
        if seenClassSpecs[classSpecKey] then
            fail("SPECS duplicate class/spec " .. classSpecKey)
        end
        seenClassSpecs[classSpecKey] = true
    end
    expect_equal(#SPECS, 40, "SPECS count")
    if not seenSpecIDs["1480"] then
        fail("SPECS must include Demon Hunter Devourer specID 1480")
    end
end

local function parse_runtime_spec_map(path)
    local text = read_file(path)
    local _, blockStart = string.find(text, "addon%.archonTargets%.specKeyByID%s*=%s*{")
    if not blockStart then
        fail("cannot find addon.archonTargets.specKeyByID in " .. tostring(path))
    end
    local blockEnd = string.find(text, "\n}", blockStart + 1, true)
    if not blockEnd then
        fail("cannot find end of addon.archonTargets.specKeyByID in " .. tostring(path))
    end

    local block = string.sub(text, blockStart + 1, blockEnd - 1)
    local out = {}
    for specID, specKey in string.gmatch(block, "%[(%d+)%]%s*=%s*\"([^\"]+)\"") do
        local id = tonumber(specID)
        if id then
            if out[id] then
                fail("runtime spec map duplicate specID " .. specID)
            end
            out[id] = specKey
        else
            fail("runtime spec map invalid specID " .. specID)
        end
    end
    return out
end

local function validate_runtime_spec_parity(statsProLuaPath)
    local runtimeMap = parse_runtime_spec_map(statsProLuaPath)
    expect_equal(count_keys(runtimeMap), #SPECS, "runtime spec map count")

    local expectedIDs = {}
    for _, spec in ipairs(SPECS) do
        expectedIDs[spec.specID] = spec
        local actualSpecKey = runtimeMap[spec.specID]
        if actualSpecKey ~= spec.specKey then
            fail("runtime spec map mismatch for " .. spec.classToken .. "/" .. spec.specKey
                .. " specID " .. tostring(spec.specID) .. ": got " .. tostring(actualSpecKey))
        end
    end

    for specID, specKey in pairs(runtimeMap) do
        if not expectedIDs[specID] then
            fail("runtime spec map has unexpected specID " .. tostring(specID) .. " -> " .. tostring(specKey))
        end
    end
end

local function parse_require_profiles(value)
    expect_type(value, "string", "--require-profiles")
    local required = {}
    local seen = {}
    for entry in string.gmatch(value, "([^,]+)") do
        local key = entry:match("^%s*(.-)%s*$")
        if key == "" then
            fail("--require-profiles contains an empty profile name")
        end
        if not PROFILES[key] then
            fail("--require-profiles has unknown profile " .. tostring(key))
        end
        if seen[key] then
            fail("--require-profiles repeats profile " .. tostring(key))
        end
        seen[key] = true
        required[#required + 1] = key
    end
    if #required == 0 then
        fail("--require-profiles requires at least one profile key")
    end
    return required
end

local function validate_snapshot(root, text, options, utc_date)
    validate_spec_manifest()
    validate_runtime_spec_parity(options.statsProLua)
    validate_exact_keys(root, make_key_set({ "schemaVersion", "source", "snapshots" }), "StatsProArchonTargets")
    expect_type(root, "table", "StatsProArchonTargets")
    if root.schemaVersion ~= 2 and root.schemaVersion ~= 3 and root.schemaVersion ~= 4 and root.schemaVersion ~= 5 and root.schemaVersion ~= 6 then
        fail("schemaVersion must be 2, 3, 4, 5, or 6, got " .. tostring(root.schemaVersion))
    end
    expect_equal(root.source, "archon", "source")
    expect_type(root.snapshots, "table", "snapshots")
    -- Keep date-only freshness aligned with the release candidate's UTC calendar.
    local today = date_to_day(parse_date(options.today or (utc_date or os.date)("!%Y-%m-%d"), "today"))
    local profiles = root.schemaVersion == 2 and LEGACY_V2_PROFILES or PROFILES
    local profileOrder = root.schemaVersion == 2 and LEGACY_V2_PROFILE_ORDER or PROFILE_ORDER
    local profileCount = count_keys(root.snapshots)
    if root.schemaVersion == 2 then
        expect_equal(profileCount, #profileOrder, "snapshots profile count")
    elseif profileCount < 1 or profileCount > #profileOrder then
        fail("schema v3/v4/v5/v6 snapshots profile count must be between 1 and " .. tostring(#profileOrder)
            .. ", got " .. tostring(profileCount))
    end
    for profileKey in pairs(root.snapshots) do
        if not profiles[profileKey] then
            fail("snapshots has unexpected profile " .. tostring(profileKey))
        end
    end
    if options.minProfiles and profileCount < options.minProfiles then
        fail("snapshots profile count " .. tostring(profileCount)
            .. " is below required minimum " .. tostring(options.minProfiles))
    end
    if options.requireProfiles then
        for _, requiredKey in ipairs(options.requireProfiles) do
            if root.snapshots[requiredKey] == nil then
                fail("snapshots is missing required profile " .. tostring(requiredKey))
            end
        end
    end
    local expectedSpecs = {}
    for _, spec in ipairs(SPECS) do
        local classSpecs = expectedSpecs[spec.classToken]
        if not classSpecs then
            classSpecs = {}
            expectedSpecs[spec.classToken] = classSpecs
        end
        classSpecs[spec.specKey] = true
    end

    local emittedSpecCount, unavailableSpecCount = 0, 0
    for _, profileKey in ipairs(profileOrder) do
        local profile = root.snapshots[profileKey]
        if (root.schemaVersion == 3 or root.schemaVersion == 4 or root.schemaVersion == 5 or root.schemaVersion == 6) and profile == nil then
            -- Availability is data-driven in schema v3/v4. Missing profiles are not
            -- offered by the addon and may appear automatically in a later snapshot.
        else
        local expectedProfile = profiles[profileKey]
        local profileContext = "snapshots." .. profileKey
        expect_type(profile, "table", profileContext)
        local allowedProfileKeys = { capturedAt = true, specs = true }
        for key in pairs(expectedProfile) do
            if root.schemaVersion == 4 or root.schemaVersion == 5 or root.schemaVersion == 6
                or (key ~= "sampleWindow" and key ~= "difficultyLabel") then
                allowedProfileKeys[key] = true
            end
        end
        validate_exact_keys(profile, allowedProfileKeys, profileContext)
        for key, value in pairs(expectedProfile) do
            if root.schemaVersion == 4 or root.schemaVersion == 5 or root.schemaVersion == 6
                or (key ~= "sampleWindow" and key ~= "difficultyLabel") then
                -- The route selects all keys >=7; its displayed maximum grows
                -- with observed keys. Preserve it, including historical ranges.
                if profileKey == "mythicPlusCurrent" and key == "difficultyLabel" then
                    expect_type(profile[key], "string", profileContext .. "." .. key)
                    local upper = profile[key]:match("^%+7 to %+([1-9]%d?)$")
                    if not upper or tonumber(upper) < 7 then
                        fail(profileContext .. ".difficultyLabel must be a canonical +7 to +N range (7 <= N <= 99)")
                    end
                else
                    expect_equal(profile[key], value, profileContext .. "." .. key)
                end
            end
        end
        validate_date(profile.capturedAt, profileContext .. ".capturedAt", options, today)
        expect_type(profile.specs, "table", profileContext .. ".specs")

        local allowsHeroicFallback = (root.schemaVersion == 5 or root.schemaVersion == 6) and profileKey == "raidMythic"
        if not allowsHeroicFallback then
            expect_equal(count_keys(profile.specs), count_keys(expectedSpecs), profileContext .. ".specs class count")
        end
        for classToken in pairs(profile.specs) do
            if not expectedSpecs[classToken] then
                fail(profileContext .. ".specs has unexpected class " .. tostring(classToken))
            end
        end

        for classToken, allowedSpecs in pairs(expectedSpecs) do
            local classSpecs = profile.specs[classToken]
            local classContext = profileContext .. ".specs." .. classToken
            if not allowsHeroicFallback then
                expect_type(classSpecs, "table", classContext)
                expect_equal(count_keys(classSpecs), count_keys(allowedSpecs), classContext .. " spec count")
            elseif classSpecs ~= nil then
                expect_type(classSpecs, "table", classContext)
                for specKey in pairs(classSpecs) do
                    if not allowedSpecs[specKey] then
                        fail(classContext .. " has unexpected spec " .. tostring(specKey))
                    end
                end
            end
        end

        local availableSpecCount = 0
        for _, spec in ipairs(SPECS) do
            local specContext = profileContext .. ".specs." .. spec.classToken .. "." .. spec.specKey
            local specData = profile.specs[spec.classToken] and profile.specs[spec.classToken][spec.specKey]
            if specData == nil and allowsHeroicFallback then
                local heroic = root.snapshots.raidHeroic
                local fallback = heroic and heroic.specs and heroic.specs[spec.classToken]
                    and heroic.specs[spec.classToken][spec.specKey]
                expect_type(fallback, "table", specContext .. " Heroic fallback")
                expect_equal(fallback.unavailable, nil, specContext .. " Heroic fallback unavailable")
                availableSpecCount = availableSpecCount + 1
                contains_exactly_required_stats(fallback.targets, specContext .. " Heroic fallback.targets")
                validate_order(fallback.order, specContext .. " Heroic fallback.order")
            else
            expect_type(specData, "table", specContext)
            local url = expected_url(spec, profileKey, root.schemaVersion)
            expect_equal(specData.sourceUrl, url, specContext .. ".sourceUrl")
            local occurrenceCount = count_plain_occurrences(text, url)
            if occurrenceCount and occurrenceCount ~= 1 then
                fail(specContext .. ".sourceUrl must appear exactly once in file text, got " .. tostring(occurrenceCount))
            end
            if root.schemaVersion == 6 and specData.unavailable ~= nil then
                if profileKey ~= "raidNormal" and profileKey ~= "raidHeroic" then
                    fail(specContext .. " unavailable marker is only permitted for Raid Normal/Heroic")
                end
                validate_exact_keys(specData, make_key_set({ "sourceUrl", "unavailable" }), specContext)
                expect_equal(specData.unavailable, "archon-error-500", specContext .. ".unavailable")
                unavailableSpecCount = unavailableSpecCount + 1
            else
            validate_exact_keys(specData, make_key_set({ "sourceUrl", "targets", "order" }), specContext)
            contains_exactly_required_stats(specData.targets, specContext .. ".targets")
            validate_order(specData.order, specContext .. ".order")
            emittedSpecCount = emittedSpecCount + 1
            availableSpecCount = availableSpecCount + 1
            end
            end
        end
        if availableSpecCount == 0 then fail(profileContext .. " must contain at least one available spec") end
        end
    end
    validate_raw_text_shape(text, profileCount, emittedSpecCount, unavailableSpecCount)
end

local function join_order(order)
    local values = {}
    for index, value in ipairs(order or {}) do
        values[index] = value
    end
    return table.concat(values, ",")
end

local function build_semantic_lines(root)
    local lines = {}
    local profileOrder = root.schemaVersion == 2 and LEGACY_V2_PROFILE_ORDER or PROFILE_ORDER
    for _, sourceProfileKey in ipairs(profileOrder) do
        local profile = root.snapshots[sourceProfileKey]
        if profile then
        local profileKey = root.schemaVersion == 2
            and LEGACY_V2_CANONICAL_KEYS[sourceProfileKey] or sourceProfileKey
        local canonicalProfile = PROFILES[profileKey]
        lines[#lines + 1] = table.concat({
            "profile",
            profileKey,
            canonicalProfile.label or "",
            canonicalProfile.title or "",
            canonicalProfile.activity or "",
            canonicalProfile.bracket or "",
            canonicalProfile.dungeon or "",
            canonicalProfile.difficulty or "",
            canonicalProfile.boss or "",
            canonicalProfile.window or "",
            (root.schemaVersion == 4 or root.schemaVersion == 5 or root.schemaVersion == 6) and profile.sampleWindow or "",
            (root.schemaVersion == 4 or root.schemaVersion == 5 or root.schemaVersion == 6) and profile.difficultyLabel or "",
        }, "\t")

        for _, spec in ipairs(SPECS) do
            local classData = profile.specs[spec.classToken]
            local specData = classData and classData[spec.specKey]
            if specData and specData.unavailable ~= nil then
                lines[#lines + 1] = table.concat({
                    "unavailable", profileKey, spec.classToken, spec.specKey,
                    specData.sourceUrl, specData.unavailable,
                }, "\t")
            elseif specData then
            lines[#lines + 1] = table.concat({
                "spec",
                profileKey,
                spec.classToken,
                spec.specKey,
                specData.sourceUrl,
                tostring(specData.targets.crit),
                tostring(specData.targets.haste),
                tostring(specData.targets.mastery),
                tostring(specData.targets.versatility),
                join_order(specData.order),
            }, "\t")
            end
        end
        end
    end
    return lines
end

local function load_generated_file(path)
    local text = read_file(path)
    return parse_generated_lua(text, path), text
end

local function make_valid_fixture(capturedAt, includedProfiles)
    local specsByClass = {}
    for _, spec in ipairs(SPECS) do
        specsByClass[spec.classToken] = specsByClass[spec.classToken] or {}
        specsByClass[spec.classToken][spec.specKey] = spec
    end

    local snapshots = {}
    local include = includedProfiles or make_key_set(PROFILE_ORDER)
    for _, profileKey in ipairs(PROFILE_ORDER) do
        if include[profileKey] then
        local profile = {}
        for key, value in pairs(PROFILES[profileKey]) do
            profile[key] = value
        end
        profile.capturedAt = capturedAt or os.date("%Y-%m-%d")
        profile.specs = {}
        for classToken, classSpecs in pairs(specsByClass) do
            profile.specs[classToken] = {}
            for specKey, spec in pairs(classSpecs) do
                profile.specs[classToken][specKey] = {
                    sourceUrl = expected_url(spec, profileKey, 3),
                    targets = { crit = 100, haste = 200, mastery = 300, versatility = 400 },
                    order = { "crit", "haste", "mastery", "versatility" },
                }
            end
        end
        snapshots[profileKey] = profile
        end
    end
    return { schemaVersion = 4, source = "archon", snapshots = snapshots }
end

local function clone(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for k, v in pairs(value) do
        out[k] = clone(v)
    end
    return out
end

local function assert_throws(name, fn, pattern)
    local ok, err = pcall(fn)
    if ok then
        fail(name .. " should fail")
    end
    if pattern and not string.find(tostring(err), pattern, 1, true) then
        fail(name .. " failed with wrong error: " .. tostring(err))
    end
end

local function dump_spec_manifest()
    for _, spec in ipairs(SPECS) do
        io.write(table.concat({
            tostring(spec.specID),
            spec.classToken,
            spec.classSlug,
            spec.specKey,
            spec.specSlug,
        }, "\t") .. "\n")
    end
end

local function make_public_module()
    return {
        specs = clone(SPECS),
        profiles = clone(PROFILES),
        profileOrder = clone(PROFILE_ORDER),
        requiredStats = clone(REQUIRED_STATS),
        expectedUrl = expected_url,
        makeValidFixture = make_valid_fixture,
    }
end

local parse_args

local function run_self_test(parsedOptions)
    local options = {
        today = (parsedOptions and parsedOptions.today) or "2026-05-16",
        maxAgeDays = (parsedOptions and parsedOptions.maxAgeDays) or 14,
        statsProLua = (parsedOptions and parsedOptions.statsProLua) or DEFAULT_STATSPRO_LUA_PATH,
    }
    validate_spec_manifest()
    validate_runtime_spec_parity(options.statsProLua)
    validate_snapshot(make_valid_fixture("2026-05-16"), nil, options)
    for _, schemaVersion in ipairs({ 4, 5, 6 }) do
        local currentRange = make_valid_fixture("2026-05-16")
        currentRange.schemaVersion = schemaVersion
        currentRange.snapshots.mythicPlusCurrent.difficultyLabel = "+7 to +20"
        validate_snapshot(currentRange, nil, options)
        for _, upper in ipairs({ 7, 19, 21, 25, 99 }) do
            local observedRange = clone(currentRange)
            observedRange.snapshots.mythicPlusCurrent.difficultyLabel = "+7 to +" .. upper
            validate_snapshot(observedRange, nil, options)
        end
        local publishedRange = clone(currentRange)
        publishedRange.snapshots.mythicPlusCurrent.difficultyLabel = "+7 to +19"
        validate_snapshot(publishedRange, nil, options)
        publishedRange.snapshots.mythicPlusCurrent.sampleWindow = "last-7-days"
        assert_throws("published range keeps sample window validation " .. schemaVersion, function()
            validate_snapshot(publishedRange, nil, options)
        end, "last-14-days")
    end
    validate_snapshot(make_valid_fixture("2026-05-16", {
        mythicPlusCurrent = true,
        raidNormal = true,
        raidHeroic = true,
    }), nil, options)

    local emptyProfiles = make_valid_fixture("2026-05-16", {})
    assert_throws("schema v3 rejects no available profiles", function()
        validate_snapshot(emptyProfiles, nil, options)
    end, "profile count must be between 1")

    local unknownProfile = make_valid_fixture("2026-05-16", { mythicPlusCurrent = true })
    unknownProfile.snapshots.arena = clone(unknownProfile.snapshots.mythicPlusCurrent)
    assert_throws("schema v3 rejects unknown profile", function()
        validate_snapshot(unknownProfile, nil, options)
    end, "unexpected profile arena")

    local rawLines = {}
    for _, profileKey in ipairs(PROFILE_ORDER) do
        rawLines[#rawLines + 1] = 'capturedAt = "2026-05-16",'
        for _, spec in ipairs(SPECS) do
            rawLines[#rawLines + 1] = 'sourceUrl = "' .. expected_url(spec, profileKey, 3) .. '",'
            rawLines[#rawLines + 1] = "    crit = 100,"
            rawLines[#rawLines + 1] = "    haste = 200,"
            rawLines[#rawLines + 1] = "    mastery = 300,"
            rawLines[#rawLines + 1] = "    versatility = 400,"
        end
    end
    validate_raw_text_shape(table.concat(rawLines, "\n"))
    assert_throws("raw fragment without root assignment", function()
        parse_generated_lua(table.concat(rawLines, "\n"), "raw fragment")
    end, "StatsProArchonTargets")

    local currentGeneratedText = read_file(DEFAULT_PATH)
    local currentGeneratedRoot = parse_generated_lua(currentGeneratedText, DEFAULT_PATH)
    validate_snapshot(currentGeneratedRoot, currentGeneratedText, {
        today = "2099-01-01",
        allowStale = true,
        statsProLua = options.statsProLua,
    })

    assert_throws("generated parser rejects trailing loop", function()
        parse_generated_lua(currentGeneratedText .. "\nwhile true do end\n", "trailing loop")
    end, "end of file")

    assert_throws("generated parser rejects function call value", function()
        parse_generated_lua('StatsProArchonTargets = { source = tostring("archon") }', "function call")
    end, "expected value")

    assert_throws("generated parser rejects duplicate map key", function()
        parse_generated_lua('StatsProArchonTargets = { source = "archon", source = "archon" }', "duplicate key")
    end, "duplicate key source")

    assert_throws("generated parser rejects zero integer", function()
        parse_generated_lua("StatsProArchonTargets = { schemaVersion = 0 }", "zero integer")
    end, "positive integer")

    assert_throws("generated parser rejects float integer", function()
        parse_generated_lua("StatsProArchonTargets = { schemaVersion = 1.5 }", "float integer")
    end, "invalid integer literal")

    local missingSpec = clone(make_valid_fixture("2026-05-16"))
    missingSpec.snapshots.mythicPlusCurrent.specs.DEMONHUNTER.devourer = nil
    assert_throws("missing Devourer", function()
        validate_snapshot(missingSpec, nil, options)
    end, "DEMONHUNTER spec count")

    local partialMythic = clone(make_valid_fixture("2026-05-16"))
    partialMythic.schemaVersion = 5
    partialMythic.snapshots.raidMythic.specs.MAGE.frost = nil
    validate_snapshot(partialMythic, nil, options)

    for _, schemaVersion in ipairs({ 5, 6 }) do
        local unknownMythicSpec = clone(partialMythic)
        unknownMythicSpec.schemaVersion = schemaVersion
        unknownMythicSpec.snapshots.raidMythic.specs.MAGE.unknownSpec = {}
        assert_throws("partial Mythic rejects unknown specialization in schema " .. schemaVersion, function()
            validate_snapshot(unknownMythicSpec, nil, options)
        end, "unexpected spec unknownSpec")
    end

    local partialWithoutFallback = clone(partialMythic)
    partialWithoutFallback.snapshots.raidHeroic.specs.MAGE.frost = nil
    assert_throws("partial Mythic requires complete Heroic fallback coverage", function()
        validate_snapshot(partialWithoutFallback, nil, options)
    end, "snapshots.raidHeroic.specs.MAGE spec count")

    local unavailableRaid = clone(make_valid_fixture("2026-05-16"))
    unavailableRaid.schemaVersion = 6
    unavailableRaid.snapshots.raidNormal.specs.MAGE.frost = {
        sourceUrl = "https://www.archon.gg/wow/builds/frost/mage/raid/overview/normal/all-bosses",
        unavailable = "archon-error-500",
    }
    validate_snapshot(unavailableRaid, nil, options)
    local unavailableLine = "unavailable\traidNormal\tMAGE\tfrost\thttps://www.archon.gg/wow/builds/frost/mage/raid/overview/normal/all-bosses\tarchon-error-500"
    assert(table.concat(build_semantic_lines(unavailableRaid), "\n"):find(unavailableLine, 1, true),
        "unavailable semantic entry must preserve source and reason")
    for _, field in ipairs({ "targets", "order", "unexpected" }) do
        local mixed = clone(unavailableRaid)
        mixed.snapshots.raidNormal.specs.MAGE.frost[field] = {}
        assert_throws("unavailable forbids " .. field, function()
            validate_snapshot(mixed, nil, options)
        end, "unexpected key")
    end
    local wrongUnavailableUrl = clone(unavailableRaid)
    wrongUnavailableUrl.snapshots.raidNormal.specs.MAGE.frost.sourceUrl = "https://www.archon.gg/wow/builds/frost/mage/raid/overview/heroic/all-bosses"
    assert_throws("unavailable URL must match difficulty", function()
        validate_snapshot(wrongUnavailableUrl, nil, options)
    end, ".sourceUrl")
    local wrongUnavailableReason = clone(unavailableRaid)
    wrongUnavailableReason.snapshots.raidNormal.specs.MAGE.frost.unavailable = "timeout"
    assert_throws("unavailable requires exact reviewed source error", function()
        validate_snapshot(wrongUnavailableReason, nil, options)
    end, ".unavailable")
    local wrongUnavailableSchema = clone(unavailableRaid)
    wrongUnavailableSchema.schemaVersion = 5
    assert_throws("unavailable requires schema6", function()
        validate_snapshot(wrongUnavailableSchema, nil, options)
    end, "unexpected key")
    for _, profileKey in ipairs({ "mythicPlusCurrent", "mythicPlusHighKeys", "raidMythic" }) do
        local disallowed = clone(unavailableRaid)
        disallowed.snapshots[profileKey].specs.MAGE.frost = {
            sourceUrl = expected_url(SPECS[1], profileKey, 6), unavailable = "archon-error-500",
        }
        for _, spec in ipairs(SPECS) do
            if spec.classToken == "MAGE" and spec.specKey == "frost" then
                disallowed.snapshots[profileKey].specs.MAGE.frost.sourceUrl = expected_url(spec, profileKey, 6)
            end
        end
        assert_throws("marker scope " .. profileKey, function()
            validate_snapshot(disallowed, nil, options)
        end, "only permitted for Raid Normal/Heroic")
    end
    local noAvailableSpecs = clone(unavailableRaid)
    for _, spec in ipairs(SPECS) do
        noAvailableSpecs.snapshots.raidNormal.specs[spec.classToken][spec.specKey] = {
            sourceUrl = expected_url(spec, "raidNormal", 6), unavailable = "archon-error-500",
        }
    end
    assert_throws("all-unavailable profile rejected", function()
        validate_snapshot(noAvailableSpecs, nil, options)
    end, "at least one available spec")
    local unavailableFallback = clone(unavailableRaid)
    unavailableFallback.snapshots.raidMythic.specs.MAGE.frost = nil
    unavailableFallback.snapshots.raidHeroic.specs.MAGE.frost = {
        sourceUrl = "https://www.archon.gg/wow/builds/frost/mage/raid/overview/heroic/all-bosses",
        unavailable = "archon-error-500",
    }
    assert_throws("Mythic cannot fall back to unavailable Heroic", function()
        validate_snapshot(unavailableFallback, nil, options)
    end, "Heroic fallback unavailable")

    local badTarget = clone(make_valid_fixture("2026-05-16"))
    badTarget.snapshots.raidMythic.specs.MAGE.frost.targets.mastery = 0
    assert_throws("zero target", function()
        validate_snapshot(badTarget, nil, options)
    end, "positive finite integer")

    local fractionalTarget = clone(make_valid_fixture("2026-05-16"))
    fractionalTarget.snapshots.raidMythic.specs.MAGE.frost.targets.crit = 100.5
    assert_throws("fractional target", function()
        validate_snapshot(fractionalTarget, nil, options)
    end, "positive finite integer")

    local maximumTarget = clone(make_valid_fixture("2026-05-16"))
    maximumTarget.snapshots.raidMythic.specs.MAGE.frost.targets.mastery = MAX_TARGET_VALUE
    validate_snapshot(maximumTarget, nil, options)

    local overMaximumTarget = clone(make_valid_fixture("2026-05-16"))
    overMaximumTarget.snapshots.raidMythic.specs.MAGE.frost.targets.mastery = MAX_TARGET_VALUE + 1
    assert_throws("target above ceiling", function()
        validate_snapshot(overMaximumTarget, nil, options)
    end, "snapshots.raidMythic.specs.MAGE.frost.targets.mastery value 100001 exceeds ceiling 100000")

    local int32MaximumTarget = clone(make_valid_fixture("2026-05-16"))
    int32MaximumTarget.snapshots.raidMythic.specs.MAGE.frost.targets.mastery = 2147483647
    assert_throws("Int32 maximum target", function()
        validate_snapshot(int32MaximumTarget, nil, options)
    end, "snapshots.raidMythic.specs.MAGE.frost.targets.mastery value 2147483647 exceeds ceiling 100000")

    local badOrder = clone(make_valid_fixture("2026-05-16"))
    badOrder.snapshots.raidMythic.specs.MAGE.frost.order = { "crit", "crit", "haste", "mastery" }
    assert_throws("duplicate order key", function()
        validate_snapshot(badOrder, nil, options)
    end, "crit exactly once")

    local badDate = clone(make_valid_fixture("2026-02-29"))
    assert_throws("invalid capturedAt date", function()
        validate_snapshot(badDate, nil, options)
    end, "invalid day")

    local futureDate = clone(make_valid_fixture("2026-05-18"))
    assert_throws("future capturedAt date", function()
        validate_snapshot(futureDate, nil, options)
    end, "future")

    local staleDate = clone(make_valid_fixture("2026-04-01"))
    assert_throws("stale capturedAt date", function()
        validate_snapshot(staleDate, nil, options)
    end, "stale")

    assert_throws("year zero rejected", function()
        validate_snapshot(make_valid_fixture("0000-01-01"), nil, { today = "2026-05-16", allowStale = true, statsProLua = options.statsProLua })
    end, "invalid year")

    local leapBoundary = { today = "2024-03-03", maxAgeDays = 3, statsProLua = options.statsProLua }
    validate_snapshot(make_valid_fixture("2024-02-29"), nil, leapBoundary)
    assert_throws("four calendar days across leap day are stale", function()
        validate_snapshot(make_valid_fixture("2024-02-28"), nil, leapBoundary)
    end, "4 day")
    validate_snapshot(make_valid_fixture("2024-03-04"), nil, leapBoundary)

    local function utc_december_7(format)
        expect_equal(format, "!%Y-%m-%d", "default freshness date format")
        return "2026-12-07"
    end
    local defaultDateOptions = { maxAgeDays = 3, statsProLua = options.statsProLua }
    validate_snapshot(make_valid_fixture("2026-12-04"), nil, defaultDateOptions, utc_december_7)
    assert_throws("four calendar days are stale using the default UTC date", function()
        validate_snapshot(make_valid_fixture("2026-12-03"), nil, defaultDateOptions, utc_december_7)
    end, "4 day")

    assert_throws("negative max age rejected", function()
        parse_args({ "--max-age-days", "-1" })
    end, "non-negative integer")

    assert_throws("non-finite max age rejected", function()
        parse_args({ "--max-age-days", "1e309" })
    end, "non-negative integer")

    assert_throws("fractional max age rejected", function()
        parse_args({ "--max-age-days", "1.5" })
    end, "non-negative integer")

    assert_throws("raw duplicate sourceUrl entries", function()
        validate_raw_text_shape('sourceUrl = "https://www.archon.gg/wow/builds/a"\nsourceUrl = "https://www.archon.gg/wow/builds/b"\n')
    end, "sourceUrl entries")

    local badMetadata = clone(make_valid_fixture("2026-05-16"))
    badMetadata.snapshots.mythicPlusCurrent.window = "last-14-days"
    assert_throws("bad profile metadata", function()
        validate_snapshot(badMetadata, nil, options)
    end, "this-week")

    local badSampleWindow = clone(make_valid_fixture("2026-05-16"))
    badSampleWindow.snapshots.mythicPlusCurrent.sampleWindow = "last-7-days"
    assert_throws("bad sample window metadata", function()
        validate_snapshot(badSampleWindow, nil, options)
    end, "last-14-days")

    for _, schemaVersion in ipairs({ 4, 5, 6 }) do
        for _, label in ipairs({ "+7 to +6", "+8 to +20", "+8 to +19",
            "+7 to +100", "+7 to +021", "+7 to +20 ", "+7-20", "+7 to +21.5" }) do
            local badDifficultyLabel = clone(make_valid_fixture("2026-05-16"))
            badDifficultyLabel.schemaVersion = schemaVersion
            badDifficultyLabel.snapshots.mythicPlusCurrent.difficultyLabel = label
            assert_throws("bad difficulty label metadata " .. schemaVersion .. " " .. label, function()
                validate_snapshot(badDifficultyLabel, nil, options)
            end, "difficultyLabel")
        end
    end

    local extraRootKey = clone(make_valid_fixture("2026-05-16"))
    extraRootKey.specManifest = {}
    assert_throws("unexpected root key", function()
        validate_snapshot(extraRootKey, nil, options)
    end, "unexpected key specManifest")

    local extraSpecKey = clone(make_valid_fixture("2026-05-16"))
    extraSpecKey.snapshots.mythicPlusCurrent.specs.MAGE.frost.specID = 64
    assert_throws("unexpected spec key", function()
        validate_snapshot(extraSpecKey, nil, options)
    end, "unexpected key specID")

    local extraOrderKey = make_valid_fixture("2026-05-16")
    extraOrderKey.snapshots.mythicPlusCurrent.specs.MAGE.frost.order.annotation = "unexpected"
    assert_throws("stat order rejects named entries", function()
        validate_snapshot(extraOrderKey, nil, options)
    end, "frost.order entry count")

    local gatedProfiles = make_valid_fixture("2026-05-16", {
        mythicPlusCurrent = true,
        raidNormal = true,
        raidHeroic = true,
    })
    local gatedBase = { today = "2026-05-16", maxAgeDays = 14, statsProLua = options.statsProLua }
    local gatedMinPass = clone(gatedBase)
    gatedMinPass.minProfiles = 3
    validate_snapshot(gatedProfiles, nil, gatedMinPass)
    local gatedMinFail = clone(gatedBase)
    gatedMinFail.minProfiles = 4
    assert_throws("min-profiles rejects transitional snapshot", function()
        validate_snapshot(gatedProfiles, nil, gatedMinFail)
    end, "below required minimum 4")
    local gatedRequirePass = clone(gatedBase)
    gatedRequirePass.requireProfiles = { "mythicPlusCurrent", "raidHeroic" }
    validate_snapshot(gatedProfiles, nil, gatedRequirePass)
    local gatedRequireFail = clone(gatedBase)
    gatedRequireFail.requireProfiles = { "mythicPlusCurrent", "raidMythic" }
    assert_throws("require-profiles rejects missing profile", function()
        validate_snapshot(gatedProfiles, nil, gatedRequireFail)
    end, "missing required profile raidMythic")

    local parsedMin = parse_args({ "--min-profiles", "5" })
    expect_equal(parsedMin.minProfiles, 5, "--min-profiles value")
    local parsedRequire = parse_args({ "--require-profiles", "raidMythic, mythicPlusCurrent" })
    expect_equal(#parsedRequire.requireProfiles, 2, "--require-profiles count")
    expect_equal(parsedRequire.requireProfiles[1], "raidMythic", "--require-profiles first key")
    expect_equal(parsedRequire.requireProfiles[2], "mythicPlusCurrent", "--require-profiles second key")
    assert_throws("min-profiles zero rejected", function()
        parse_args({ "--min-profiles", "0" })
    end, "positive integer")
    assert_throws("min-profiles above profile count rejected", function()
        parse_args({ "--min-profiles", "6" })
    end, "between 1 and 5")
    assert_throws("min-profiles missing value rejected", function()
        parse_args({ "--min-profiles" })
    end, "requires a number")
    assert_throws("require-profiles unknown rejected", function()
        parse_args({ "--require-profiles", "arena" })
    end, "unknown profile arena")
    assert_throws("require-profiles duplicate rejected", function()
        parse_args({ "--require-profiles", "raidMythic,raidMythic" })
    end, "repeats profile raidMythic")
    assert_throws("require-profiles empty rejected", function()
        parse_args({ "--require-profiles", " , " })
    end, "empty profile name")
    assert_throws("require-profiles missing value rejected", function()
        parse_args({ "--require-profiles" })
    end, "comma-separated profile list")

    -- Corrupt Heroic fallback data is rejected by the Heroic profile's own
    -- atomic gate before the Mythic fallback revalidation runs; both layers
    -- must agree that no partial/corrupt fallback can pass.
    local badFallbackTargets = clone(partialMythic)
    badFallbackTargets.snapshots.raidHeroic.specs.MAGE.frost.targets.mastery = 0
    assert_throws("corrupt Heroic fallback targets rejected", function()
        validate_snapshot(badFallbackTargets, nil, options)
    end, "snapshots.raidHeroic.specs.MAGE.frost.targets.mastery must be a positive finite integer")
    local badFallbackOrder = clone(partialMythic)
    badFallbackOrder.snapshots.raidHeroic.specs.MAGE.frost.order = { "crit", "crit", "haste", "mastery" }
    assert_throws("corrupt Heroic fallback order rejected", function()
        validate_snapshot(badFallbackOrder, nil, options)
    end, "snapshots.raidHeroic.specs.MAGE.frost.order")
    local badFallbackExtra = clone(partialMythic)
    badFallbackExtra.snapshots.raidHeroic.specs.MAGE.frost.targets.leech = 100
    assert_throws("Heroic fallback with extra stat rejected", function()
        validate_snapshot(badFallbackExtra, nil, options)
    end, "key count")

    io.write("Archon target validator self-test passed.\n")
end

if _G and _G.__STATSPRO_ARCHON_TARGETS_MODULE then
    return make_public_module()
end

function parse_args(argv)
    local options = { path = DEFAULT_PATH, statsProLua = DEFAULT_STATSPRO_LUA_PATH }
    local index = 1
    while index <= #argv do
        local arg = argv[index]
        if arg == "--self-test" then
            options.selfTest = true
        elseif arg == "--dump-spec-manifest" then
            options.dumpSpecManifest = true
        elseif arg == "--semantic-lines" then
            options.semanticLines = true
        elseif arg == "--allow-stale" then
            options.allowStale = true
        elseif arg == "--require-profiles" then
            index = index + 1
            if not argv[index] then
                fail("--require-profiles requires a comma-separated profile list")
            end
            options.requireProfiles = parse_require_profiles(argv[index])
        elseif arg == "--min-profiles" then
            index = index + 1
            options.minProfiles = tonumber(argv[index])
            if not options.minProfiles then
                fail("--min-profiles requires a number")
            end
            if options.minProfiles < 1 or math.floor(options.minProfiles) ~= options.minProfiles then
                fail("--min-profiles must be a positive integer")
            end
            if options.minProfiles > #PROFILE_ORDER then
                fail("--min-profiles must be between 1 and " .. tostring(#PROFILE_ORDER))
            end
        elseif arg == "--max-age-days" then
            index = index + 1
            options.maxAgeDays = tonumber(argv[index])
            if not options.maxAgeDays then
                fail("--max-age-days requires a number")
            end
            if options.maxAgeDays ~= 0 and not is_finite_positive_integer(options.maxAgeDays) then
                fail("--max-age-days must be a non-negative integer")
            end
        elseif arg == "--today" then
            index = index + 1
            options.today = argv[index]
            if not options.today then
                fail("--today requires YYYY-MM-DD")
            end
        elseif arg == "--path" then
            index = index + 1
            options.path = argv[index]
            if not options.path then
                fail("--path requires a path")
            end
        elseif arg == "--statspro-lua" then
            index = index + 1
            options.statsProLua = argv[index]
            if not options.statsProLua then
                fail("--statspro-lua requires a path")
            end
        elseif string.sub(arg, 1, 2) == "--" then
            fail("unknown option: " .. arg)
        else
            options.path = arg
        end
        index = index + 1
    end
    return options
end

local options = parse_args(args)
if options.selfTest then
    run_self_test(options)
    return
end
if options.dumpSpecManifest then
    validate_spec_manifest()
    dump_spec_manifest()
    return
end

local root, text = load_generated_file(options.path)
validate_snapshot(root, text, options)
if options.semanticLines then
    for _, line in ipairs(build_semantic_lines(root)) do
        io.write(line .. "\n")
    end
    return
end
io.write("Archon target snapshot check passed: " .. options.path .. "\n")
