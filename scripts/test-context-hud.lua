local fixtures = assert(loadfile('scripts/smoke.lua'))('fixtures')
local function fire(c, e, ...) return assert(c:GetScript(e))(c, ...) end
local function click(c) return fire(c, 'OnClick', 'LeftButton') end
local function loadClient(forever, save)
    local state = { zone = "none", resting = false, combat = false }
    local function stat(_, id) return 50, 50 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        statsProDB = save,
        issecretvalue = function(value)
            if state.restricted ~= nil and rawequal(value, state.restricted) then
                state.restricted = nil
                return true
            end
            return rawequal(value, "restrictedZone") or rawequal(value, state)
        end,
        unitClassToken = "DRUID", classID = 11, specIndex = 3,
        getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        getAverageItemLevel = function() return 30, 28 end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
        inCombatLockdown = function() return state.combat end,
    })
    env.IsInInstance = function() return state.zone ~= "none", state.zone end
    env.IsResting = function() return state.resting end
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    return state, env, addon, test, test.profileState().settings
end

local function enter(forever)
    local state, env, addon, test, db = loadClient(forever)
    db.displayMode, db.labelStyle, db.showStamina, db.showItemLevel = "split", "full", true, false
    db.showOffensive, db.showDefensive, db.showTertiary = false, false, false
    db.showRepairCost, db.showDurability = false, false
    db.showStrength, db.showAgility, db.showIntellect, db.showSpirit = false, false, false, false
    db.showMainStat, db.splitItemLevel, db.splitDurability = false, true, true
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    ui.switchToTab(2)
    return state, env, addon, test, ui, db
end

local function has(test, key)
    for _, block in ipairs(test.buildRenderBlocks()) do
        for _, name in ipairs(block.layoutIDs or {}) do
            if name == key then return true end
        end
    end
    return false
end

-- A role chosen for a zone must use the class when identity arrives after
-- login. Leaving the raid must still recover the base profile.
do
    local ready = false
    local function unitClass() if ready then return "Hunter", "HUNTER", 3 end end
    local function stat(_, id) return 50, 50 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = true, unitClassToken = "HUNTER", classID = 3,
        unitGUID = function() return "Player-1-Late" end,
        foreverAPIs = { UnitClass = unitClass, UnitStat = stat },
    })
    env.IsInInstance = function() return true, "raid" end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.contextRaid = "physical"
    db.showIntellect, db.showAgility, db.showStrength = true, false, false
    test.cacheSettings()
    assert(not addon.forever.classToken and addon:RunUpdateStatsSafe())
    ready = true
    env.__fireEvent("UNIT_NAME_UPDATE", "player")
    addon.profileRuntime.ResolvePending()
    assert(addon.forever.classToken == "HUNTER" and addon:RunUpdateStatsSafe())
    assert(has(test, "showAgility") and not has(test, "showStrength"), "Physical must use Agility when the Hunter resolves")
    env.IsInInstance = function() return false, "none" end
    assert(addon:RunUpdateStatsSafe())
    assert(has(test, "showIntellect") and not has(test, "showAgility") and not has(test, "showStrength"),
        "leaving the raid restores the character's own rows")
end

for _, forever in ipairs({ false, true }) do
    local state, env, addon, test, ui, db = enter(forever)
    local route, menu = ui.layoutDraft, addon.settingsUI.dropdownMenu
    local header = env.StatsProAutoRows
    local apply = env.StatsProLayoutEditorapply
    local function choose(key, value)
        local field = assert(env["StatsPro" .. key])
        assert(field.statsProTrigger:IsVisible())
        click(field.statsProTrigger)
        assert(menu.openDropdown == field and menu.frame:IsShown())
        for _, row in ipairs(menu.buttons) do
            if row:IsShown() and row.info.value == value then
                click(row)
                assert(not menu.frame:IsShown())
                return
            end
        end
        error(key .. " missing " .. tostring(value))
    end

    local height = ui.layoutTab.contentHeight
    click(header)
    assert(ui.layoutTab.contentHeight > height and not route:IsDirty())
    local area = env.StatsProcontextRaid
    click(header)
    assert(ui.layoutTab.contentHeight == height and not area:IsVisible())
    click(header)
    assert(area:IsVisible() and env.StatsProcontextRaid == area)
    click(area.statsProTrigger)
    assert(menu.openDropdown == area)
    state.combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not menu.frame:IsShown() and db.contextRaid == nil)
    state.combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(not route:IsDirty())
    choose("contextRaid", "gear")
    assert(route:IsDirty() and db.contextRaid == nil)
    click(env.StatsProLayoutEditorundo)
    assert(not route:IsDirty() and route:Get("contextRaid") == "profile")
    choose("contextWorld", "tank")
    choose("contextOpacity", 30)
    click(env.StatsProLayoutEditorcancel)
    assert(not route:IsDirty() and db.contextOpacity == nil and db.contextWorld == nil)

    -- Copying only category switches or Hide Zero would discard the previous
    -- zone choice. Recheck a menu opened before the last row was removed, too.
    do
        choose("contextRaid", "gear")
        click(area.statsProTrigger)
        local copy
        for _, row in ipairs(menu.buttons) do
            if row:IsShown() and row.info.value == "capture" then copy = row.info.func end
        end
        assert(copy, "an enabled row can be copied")
        addon.settingsUI.dropdownMenu.Hide(addon)
        local cleared = {}
        for id in pairs(addon.hudLayout.ids) do cleared[id] = false end
        assert(route:SetMany(cleared))
        assert(not addon.contextHUD.Capture(route), "empty row selections must not become snapshots")
        copy()
        assert(route:Get("contextRaid") == "gear", "a stale copy must preserve the zone choice")
        click(area.statsProTrigger)
        for _, row in ipairs(menu.buttons) do
            assert(not row:IsShown() or row.info.value ~= "capture", "nothing to copy")
        end
        addon.settingsUI.dropdownMenu.Hide(addon)
        click(env.StatsProLayoutEditorcancel)
        assert(not route:IsDirty() and db.contextRaid == nil)
    end

    -- Capture a draft, then edit the profile independently of the snapshot.
    assert(route:Set("showItemLevel", true))
    choose("contextDungeon", "capture")
    assert(route:Set("showItemLevel", false))
    choose("contextRaid", "gear")
    choose("contextPvP", "gear")
    choose("contextRest", "gear")
    choose("contextWorld", "compact")
    choose("contextOpacity", 50)
    assert(route:IsDirty() and not db.contextDungeon and not db.contextRest)
    click(apply)
    assert(not route:IsDirty() and db.contextDungeon:find("showItemLevel", 1, true))
    assert(db.contextRaid == "gear" and db.contextWorld == "compact" and db.contextOpacity == 50)
    assert(has(test, "showStamina") and not has(test, "showItemLevel"), "editor always has profile rows")
    state.zone = "raid"
    ui.frame:Hide()
    local function gear(active)
        assert(addon:RunUpdateStatsSafe())
        assert(has(test, "showStamina") ~= active and has(test, "showDurability") == active, state.zone)
        assert(env.StatsProFrame:IsShown() ~= active and env.StatsProDefensiveFrame:IsShown() == active)
        assert(test.profileState().settings == db and db.showStamina and not db.showDurability and not db.showItemLevel)
    end
    gear(true)
    assert(env.StatsProFrame:GetAlpha() == .5 and env.StatsProDefensiveFrame:GetAlpha() == .5)
    state.combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    gear(true)
    assert(env.StatsProFrame:GetAlpha() == 1 and env.StatsProDefensiveFrame:GetAlpha() == 1)
    state.combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    gear(true)
    assert(env.StatsProDefensiveFrame:GetAlpha() == .5)

    -- Pause a dirty canvas during a fight. The player sees their raid HUD,
    -- but the edit and its undo baseline must still belong to the profile.
    env.SlashCmdList.STATSPRO("edit")
    assert(env.StatsProCanvasBar:IsShown() and not ui.frame:IsShown())
    assert(route:SetMany({ showStamina = false, showItemLevel = true }))
    assert(route:IsDirty() and not route:Get("showStamina") and route:Get("showItemLevel"))
    state.combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not env.StatsProCanvasBar:IsShown())
    gear(true)
    assert(env.StatsProDefensiveFrame:GetAlpha() == 1, "raid HUD is visible during combat")
    state.combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe() and env.StatsProCanvasBar:IsShown())
    assert(route:IsDirty() and not route:Get("showStamina") and route:Get("showItemLevel"))
    assert(not route:Get("showDurability") and not route:Get("showRepairCost"))
    click(env.StatsProLayoutEditorundo)
    assert(not route:IsDirty() and route:Get("showStamina") and not route:Get("showItemLevel"))
    assert(not route:Get("showDurability") and not route:Get("showRepairCost"))
    click(env.StatsProCanvasDone)
    gear(true)
    assert(env.StatsProDefensiveFrame:GetAlpha() == .5)

    state.zone = "party"
    assert(addon:RunUpdateStatsSafe() and has(test, "showStamina") and has(test, "showItemLevel"))
    assert(not has(test, "showDurability") and not db.showItemLevel)
    for _, kind in ipairs({ "pvp", "arena", "raid" }) do
        state.zone = kind
        gear(true)
    end
    state.zone, state.resting = "none", true
    gear(true)
    state.resting = false
    assert(addon:RunUpdateStatsSafe())
    assert(has(test, forever and "showAgility" or "showCrit"), "class role preset in open world")

    -- A temporary restriction is never interpreted as an explicit zone.
    state.zone = "restrictedZone"
    gear(false)
    state.zone = "scenario"
    gear(false)
    state.zone = "none"
    local function unavailable(key, read)
        local original = env[key]
        env[key] = read
        gear(false)
        assert(state.restricted == nil)
        env[key] = original
    end
    unavailable("IsResting", function() state.restricted = true return true end)
    unavailable("IsResting", function() return state end)
    unavailable("IsResting", function() error("unknown rest state") end)
    unavailable("IsResting", nil)
    unavailable("IsInInstance", function() state.restricted = true return true, "arena" end)
    unavailable("IsInInstance", function() state.restricted = "raid" return true, "raid" end)
    unavailable("IsInInstance", function() return false, "arena" end)
    unavailable("IsInInstance", function() return true, "none" end)
    unavailable("IsInInstance", function() return state, "arena" end)
    unavailable("IsInInstance", function() error("unknown instance") end)
    unavailable("IsInInstance", nil)

    state.zone = "raid"
    gear(true)
    addon:OpenConfigMenu()
    ui.switchToTab(2)
    assert(addon:RunUpdateStatsSafe() and has(test, "showStamina"))
    assert(env.StatsProFrame:GetAlpha() == 0, "source hidden while draft owns rendering")
    choose("contextOpacity", 85)
    choose("contextRaid", "profile")
    local run = addon.RunUpdateStatsSafe
    addon.RunUpdateStatsSafe = function() return false end
    click(apply)
    addon.RunUpdateStatsSafe = run
    assert(route:IsDirty() and db.contextOpacity == 50 and db.contextRaid == "gear")
    click(env.StatsProLayoutEditorcancel)
    ui.frame:Hide()
    gear(true)
    assert(env.StatsProDefensiveFrame:GetAlpha() == .5, "draft restores a dimmed HUD")
    local ops, active = test.profileOps, test.profileState().profileID
    assert(ops.enableAccountWide(active))
    local shared = test.profileState().settings
    assert(shared ~= db and shared.contextRaid == "gear" and shared.showStamina and not shared.showDurability)
    addon:OpenConfigMenu()
    ui.switchToTab(2)
    choose("contextOpacity", 100)
    choose("contextRaid", "profile")
    click(apply)
    ui.frame:Hide()
    assert(addon:RunUpdateStatsSafe() and has(test, "showStamina") and not has(test, "showDurability"))
    assert(env.StatsProFrame:GetAlpha() == 1 and shared.contextOpacity == 100)
    assert(db.contextRaid == "gear" and db.contextOpacity == 50)
    assert(ops.disableAccountWide())
    gear(true)
    assert(env.StatsProDefensiveFrame:GetAlpha() == .5 and test.profileState().profileID == active)
    local nextState, nextEnv, nextAddon, nextTest, nextDB = loadClient(forever, env.StatsProDB)
    nextState.zone = "party"
    assert(nextAddon:RunUpdateStatsSafe() and has(nextTest, "showStamina") and has(nextTest, "showItemLevel"))
    assert(nextEnv.StatsProFrame:GetAlpha() == .5 and nextDB.contextDungeon == db.contextDungeon)
    for _, invalid in ipairs({ "+scale", "+showStamina,showStamina", "+showStamina,,showArmor",
        "invalid", "restrictedZone", string.rep("x", 2049), false, {} }) do
        db.contextRaid, db.contextOpacity = invalid, 0
        test.cacheSettings()
        gear(false)
        assert(env.StatsProFrame:GetAlpha() == 1)
    end
end

for _, forever in ipairs({ false, true }) do
    local _, env, addon, test, ui = enter(forever)
    local header = env.StatsProAutoRows
    click(header)
    local count = #env.__frames
    local fields = { env.StatsProcontextOpacity }
    for _, area in ipairs(addon.contextHUD.areas) do fields[#fields + 1] = env["StatsPro" .. area[1]] end
    for _, locale in ipairs({ "enUS", "ruRU", "deDE", "frFR", "itIT", "ptBR", "esES", "esMX",
        "koKR", "zhCN", "zhTW" }) do
        env.StatsProDB.account.forceLocale = locale
        test.cacheSettings()
        addon.profileRuntime.RefreshConfigControls()
        local caption = header.statsProText
        assert(caption:GetUnboundedStringWidth() <= header:GetWidth(), locale .. " header width")
        assert(caption:GetText():find("0/5", 1, true))
        for _, field in ipairs(fields) do
            local label, text = field.statsProLabel, field.statsProTrigger.statsProText
            assert(label:GetUnboundedStringWidth() <= label:GetWidth(), locale .. " truncates " .. label:GetText())
            assert(text:GetUnboundedStringWidth() <= text:GetWidth(), locale .. " truncates " .. text:GetText())
            assert(select(4, field:GetPoint()) + field:GetWidth() <= ui.scrollChildWidth)
        end
        click(header)
        click(header)
    end
    assert(#env.__frames == count, "repeated expansion reuses controls")
end

print("Retail and Forever contextual rows, profile isolation, combat opacity and recovery passed")
