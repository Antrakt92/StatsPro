-- Exercises the projected HUD and the actual menu actions, including the
-- round-trip through the saved layout and the boundary with the live sample.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function fire(control, event, ...)
    return assert(control:GetScript(event))(control, ...)
end
local function click(control) fire(control, "OnClick", "LeftButton") end

for _, forever in ipairs({ false, true }) do
    local combat, context, form = false, "none", 1
    local function stat(_, id) return 20, 20 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = "DRUID", classID = 11, unitStat = stat, foreverAPIs = { UnitStat = stat },
        specIndex = 3, getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        unitArmor = function() return 0, 2500 end,
        paperDollFrameGetArmorReduction = function(armor) return armor / 100 end,
        getAverageItemLevel = function() return 30, 28 end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
        inCombatLockdown = function() return combat end,
    })
    env.IsInInstance = function() return context ~= "none", context end
    env.GetShapeshiftFormID = function() return form end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    local model = addon.hudLayout
    db.displayMode, db.labelStyle, db.showStamina, db.showItemLevel = "flat", "full", true, true
    db.showOffensive, db.showDefensive, db.showTertiary = false, false, false
    db.showRepairCost, db.showDurability = false, true
    db.showParry, db.hideZeroDefensive, db.splitDefensive = true, true, false
    db.showAgility, db.showIntellect, db.showSpirit = false, false, false
    db[forever and "showStrength" or "showMainStat"] = true
    local custom = model.Default()
    custom.names = { showStamina = "Vita! % ; ^" }
    db.hudLayout = model.Encode(custom)
    test.cacheSettings()
    addon.itemLevelRuntime.MarkDirty()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    local function query(input, text)
        input:SetText(text)
        fire(input, "OnTextChanged", true)
    end
    query(env.StatsProStatsSearch, "vita!")
    local stamina = forever and env.StatsProForeverStamina or env.StatsProStaminaCheck
    assert(stamina:IsShown() and not env.StatsProDurabilityCheck:IsShown(), "search saved names")
    query(env.StatsProStatsSearch, "")
    ui.switchToTab(2)
    local route = ui.layoutDraft
    click(env.StatsProLayoutAdd)
    assert(env.StatsProLayoutCatalog:IsVisible())
    query(env.StatsProLayoutFilter, "vita!")
    local tile = env.StatsProLayoutStat1
    assert(tile.id == "showStamina" and not env.StatsProLayoutStat2:IsShown())
    click(tile)
    assert(not route:Get("showStamina") and db.showStamina)
    click(tile)
    assert(route:Get("showStamina") and not route:IsDirty())
    click(env.StatsProLayoutIncludeHidden)
    assert(route:IncludeHidden() and not route:IsDirty())
    click(env.StatsProLayoutIncludeHidden)
    click(env.StatsProLayoutAdd)
    if not forever then
        assert(route:SetMany({showRating = false, showPercentage = false}))
        assert(env.StatsProLayoutRestoreValues:IsVisible())
        click(env.StatsProLayoutRestoreValues)
        assert(route:Get("showPercentage") and not env.StatsProLayoutRestoreValues:IsVisible())
        click(env.StatsProLayoutEditorcancel)
    end
    local function testVisibility(rule, expected)
        local visible = model.VisibleRows({{id="showStamina"}}, {showStamina=rule})
        assert((#visible == 1) == expected, "visibility mismatch " .. rule)
    end
    testVisibility("combat", false)
    testVisibility("rest", true)
    testVisibility("form1", true)
    testVisibility("raid", false)
    testVisibility("damaged", true)
    form, context, combat = nil, "raid", true
    testVisibility("form1", false)
    testVisibility("form0", true)
    local unitClass = env.UnitClass
    env.UnitClass = function() return "Hunter", "HUNTER", 3 end
    testVisibility("form1", true)
    env.UnitClass = unitClass
    testVisibility("combat", true)
    testVisibility("rest", false)
    testVisibility("raid", true)
    context = "arena"
    testVisibility("pvp", true)
    context = "party"
    testVisibility("dungeon", true)
    combat = false
    for _, rule in ipairs({"", "form-1", "form1.0", "form01", "form123456", "unknown", "combat,", "combat,showStamina.rest"}) do
        assert(not model.Decode("R:0:6:!showStamina." .. rule), "malformed rule " .. rule)
    end
    assert(route:SetRule("showStamina", "combat"))
    click(env.StatsProLayoutMode5)
    assert(route:Get("displayMode") == "grid" and db.displayMode == "flat")
    local projection = assert(env.StatsProLayoutProjection)
    assert(projection:IsVisible() and projection:GetWidth() > 0)
    local apply = env.StatsProLayoutEditorapply
    click(apply)
    assert(db.displayMode == "grid" and not route:IsDirty())
    local saved = assert(model.DecodePanels(db.hudLayout))
    assert(saved.names.showStamina == custom.names.showStamina and saved.rules.showStamina == "combat")
    local function count()
        local result = 0
        for _, row in ipairs(model.CollectRows(test.buildRenderBlocks(), "flat", {}, false, saved)) do
            result = result + #model.VisibleRows({row}, saved.rules)
        end
        return result
    end
    local outside = count()
    assert(outside == 3)
    combat = true
    assert(addon:RunUpdateStatsSafe() and count() == outside + 1)
    combat = false
    assert(addon:RunUpdateStatsSafe() and count() == outside)
    assert(route:SetRule("showStamina", nil))
    click(env.StatsProLayoutMode4)
    click(apply)
    assert(db.displayMode == "horizontal" and not route:IsDirty())
    local width = env.StatsProFrame:GetWidth()
    local viewport = addon.panelEditRuntime
    local oldWidth, oldHeight = viewport.viewportWidth, viewport.viewportHeight
    viewport.viewportWidth, viewport.viewportHeight = 500, 60
    assert(addon:RunUpdateStatsSafe())
    assert(env.StatsProFrame:GetHeight() * env.StatsProFrame:GetScale() <= 60.001
        and env.StatsProFrame:GetWidth() * env.StatsProFrame:GetScale() <= 500.001,
        "flow respects the actual viewport even after moving from a differently sized panel")
    local frame = env.StatsProFrame
    local expected = math.min(db.scale, 500 / frame:GetWidth(), 60 / frame:GetHeight())
    assert(math.abs(frame:GetScale() - expected) < 0.0001, "flow uses current dimensions for scaling")
    viewport.viewportWidth, viewport.viewportHeight = oldWidth, oldHeight
    assert(addon:RunUpdateStatsSafe())
    assert(width > 0 and env.StatsProFrame:GetHeight() < width)
    local regions = test.panelFontState().mainFontRegions
    assert(not regions[1]:IsShown(), "old columns cannot overlap horizontal tiles")
    click(env.StatsProLayoutMode1)
    assert(not projection:IsShown())
    click(apply)
    assert(db.displayMode == "flat" and regions[1]:IsShown())
    assert(env.StatsProFrame:GetWidth() < width and regions[1]:GetText():find("Vita!", 1, true))
    local cancel = env.StatsProLayoutEditorcancel
    assert(not route:SetRule("showStamina", "damaged"))
    assert(not model.Decode("R:0:6:!showStamina.damaged"))
    assert(route:SetRule("showDurability", "damaged"))
    click(cancel)
    assert(route:Set("showStamina", false))
    ui.switchToTab(3)
    assert(not addon.appearancePresets.StartPreview("compact"))
    assert(ui.frame.activeTabIndex == 2 and route:IsDirty() and not route:Get("showStamina"))
    click(apply)
    ui.switchToTab(1)
    assert(not db.showStamina and not stamina:GetChecked(), "Stats follows Apply from Layout")
    assert(addon.hudPresets.StartPreview("tank"))
    ui.switchToTab(3)
    assert(not addon.hudPresets.session, "a hidden setup cannot override the next tab")
    ui.switchToTab(2)
    click(env.StatsProLayoutAdd)
    query(env.StatsProLayoutFilter, "Critical Strike")
    assert(tile.id and tile.id:find("Crit"), "search alias for crit")
    query(env.StatsProLayoutFilter, forever and "HP/s" or "Intellect")
    assert(tile.id == (forever and "showHealthRegen" or "showMainStat"), "search by HUD stat")
    click(env.StatsProLayoutAdd)
    assert(route:SetMany({showDurability=false,showItemLevel=false,showRepairCost=false,showArmor=false}))
    click(apply)
    addon.itemLevelRuntime.MarkDirty()
    addon.durabilityRuntime.MarkDirty()
    assert(route:SetMany({showDurability=true,showItemLevel=true,showRepairCost=true,showDefensive=true,showArmor=true}))
    local previewRows = {}
    for _, row in ipairs(route:FlowRows()) do
        local block = row.block
        previewRows[row.id] = row.index and block.ratings[row.index] .. block.values[row.index] or block.repairStr
    end
    assert(previewRows.showItemLevel:find("28") and previewRows.showDurability:find("75"))
    if not forever then assert(previewRows.showArmor:find("25")) end
    assert(previewRows.showRepairCost)
    assert(not db.showDurability and not db.showItemLevel)
    click(cancel)
    assert(route:InsertStat("showParry", {showDefensive=true,showParry=true}))
    local shown
    for _, row in ipairs(route:FlowRows()) do if row.id == "showParry" then shown = row end end
    assert(shown and shown.block.placeholder, "adding zero Parry from an inactive category shows its position")
    click(apply)
    assert(route:Set("displayMode", "split"))
    assert(route:InsertStat("showParry", {showDefensive=true,showParry=true}, 2))
    local id, panel = route:Selected()
    assert(id == "showParry" and panel == 2, "dropping an enabled hidden stat shows its location")
    assert(addon:RunUpdateStatsSafe() and route:Selected() == id, "the preview survives a live update")
    click(cancel)
end
print("Retail and Forever catalogue, visibility, wrapped rows and grid checks passed")
