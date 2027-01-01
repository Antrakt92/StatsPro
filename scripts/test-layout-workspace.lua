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
    do
        local legacy = "L:4:12:showStamina+96,0,128|showStamina.v.4.0g"
        local old = assert(model.Decode(legacy))
        assert(old.horizontalWidth == 0 and old.horizontalHeight == 0 and model.Encode(old) == legacy,
            "legacy layouts use automatic strip sizing without rewriting unrelated settings")
        for _, pair in ipairs({ {120, 0}, {0, 20}, {1920, 600} }) do
            local strip = model.Default()
            strip.horizontalWidth, strip.horizontalHeight = pair[1], pair[2]
            local text = model.Encode(strip)
            local main, side, split = model.DecodePanels(text)
            assert(main.horizontalWidth == pair[1] and main.horizontalHeight == pair[2])
            assert(not split and not model.PanelsDiffer(main, side) and model.Encode(side) == "",
                "Horizontal dimensions must not create independent Split layouts")
            assert(not model.DecodePanels(";" .. text), "a side panel cannot own the strip size")
        end
        old.horizontalWidth, old.horizontalHeight = 480, 68
        old.names, old.rules = { showStamina = "Vita &480,68" }, { showStamina = "combat" }
        local text = model.EncodePanels(old, model.Default(), true)
        local transfer, sections = addon.profileTransfer, { layout = true }
        local data = { hudLayout = text, displayMode = "horizontal" }
        local package = assert(transfer.Parse(assert(transfer.Serialize("Strip", data, sections))))
        local imported = assert(transfer.BuildImportedSettings({}, package, sections, addon.dbRuntime.NewGraphBudget()))
        local main, side, split = model.DecodePanels(imported.hudLayout)
        assert(split and model.Encode(side) == "" and main.horizontalWidth == 480 and main.horizontalHeight == 68)
        assert(main.names.showStamina == "Vita &480,68" and main.rules.showStamina == "combat")
        for _, scope in ipairs({ "layout", "stats", "appearance" }) do
            local copy = assert(addon.profileOps.BuildCopiedSettings({ settings = data }, { settings = { hudLayout = legacy } },
                scope, addon.dbRuntime.NewGraphBudget()))
            assert(copy.hudLayout == (scope == "layout" and text or legacy))
        end
        for _, suffix in ipairs({ "&0,0", "&119,0", "&1921,0", "&0,19", "&0,601", "&120", "&120,",
                "&0120,20", "&120,020", "&-120,20", "&120,20.5", "&120,20&120,20", "&120,20," }) do
            assert(not model.Decode(legacy .. suffix), "invalid Horizontal dimensions " .. suffix)
        end
    end
    do
        assert(model.Encode(custom) == "" and model.Decode("R:0:6:").widths == nil)
        -- Migrated profiles can route percentage-only text through the
        -- rating region. The hidden column must not swallow a requested width.
        local oldRating, oldPercentage = db.showRating, db.showPercentage
        db.showRating, db.showPercentage = false, true
        local single = model.Default()
        single.widths = { r = 300, v = 420 }
        for _, align in ipairs({ "RIGHT", "CENTER", "LEFT" }) do
            single.valueAlign = align
            db.hudLayout = model.Encode(single)
            test.cacheSettings()
            assert(addon:RunUpdateStatsSafe())
            local state, text = test.panelVisualState(), test.panelFontState().mainFontRegions[2]
            assert(state.mainRenderedRatingW == 420 and state.mainRenderedValueW == 0)
            assert(text.justifyH == align and (text:GetWidth() == 420
                or (align == "RIGHT" and text:GetPoint() == "TOPRIGHT")))
        end
        db.showRating, db.showPercentage = oldRating, oldPercentage
        local sized = model.Default()
        sized.widths = { l = 96, v = 128 }
        sized.names = { showStamina = "+12" }
        sized.ratingAlign = "CENTER"
        local encoded = model.Encode(sized)
        local normal, copy = model.DecodePanels(encoded)
        assert(model.Encode(normal) == encoded and normal.names.showStamina == "+12")
        assert(normal.widths ~= copy.widths and normal.widths.v == 128 and copy.widths.l == 96)
        assert(model.ColumnWidth(copy, "v", 0) == 0 and model.ColumnWidth(copy, "v", 220) == 220)
        assert(model.ColumnWidth(copy, "l", 30) == 96)
        copy.widths.l = 172
        local main, side = model.DecodePanels(model.EncodePanels(normal, copy, true))
        assert(main.widths.l == 96 and side.widths.l == 172)
        for _, suffix in ipairs({ "+1", "+0,1", "+-1,0,1", "+0,2.1,3", "+0,0,0", "+0,0,513",
                "+2,3,004", "+2,3,4,", "+1,2,3+1,2,3" }) do
            assert(not model.Decode("R:0:6:" .. suffix), "invalid width " .. suffix)
        end
    end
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
    local filter, clear = env.StatsProLayoutFilter, env.StatsProLayoutFilterClear
    assert(filter:HasFocus() and not clear:IsVisible(), "opening the catalogue should be ready for typing")
    local nextPage = env.StatsProLayoutNext
    assert(nextPage:IsVisible())
    click(nextPage)
    assert(env.StatsProLayoutPrevious:IsEnabled() and not filter:HasFocus())
    query(env.StatsProLayoutFilter, "vita!")
    local tile = env.StatsProLayoutStat1
    assert(tile.id == "showStamina" and not env.StatsProLayoutStat2:IsShown())
    assert(clear:IsVisible() and not nextPage:IsVisible())
    click(clear)
    assert(filter:GetText() == "" and filter:HasFocus() and nextPage:IsVisible())
    assert(not env.StatsProLayoutPrevious:IsEnabled() and not clear:IsVisible())
    query(filter, "vita!")
    click(tile)
    assert(not route:Get("showStamina") and db.showStamina and not filter:HasFocus())
    click(tile)
    assert(route:Get("showStamina") and not route:IsDirty())
    click(env.StatsProLayoutIncludeHidden)
    assert(route:IncludeHidden() and not route:IsDirty())
    click(env.StatsProLayoutIncludeHidden)
    click(env.StatsProLayoutAdd)
    assert(not filter:HasFocus() and not env.StatsProLayoutCatalog:IsVisible())
    click(env.StatsProLayoutAdd)
    assert(filter:HasFocus() and filter:GetText() == "")
    fire(filter, "OnEscapePressed")
    assert(not filter:HasFocus() and not env.StatsProLayoutCatalog:IsVisible())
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
    do
        local maxWidth = env.StatsProLayoutEditorhorizontalWidth
        local maxHeight = env.StatsProLayoutEditorhorizontalHeight
        local limit = 635 -- Both clients are sensitive to pixel rounding at this wrap boundary.
        local automatic, savedScale = db.hudLayout, db.scale
        assert(maxWidth:IsVisible() and maxHeight:IsVisible())
        assert(maxWidth:GetValue() == 119 and maxHeight:GetValue() == 19)
        fire(maxWidth, "OnMouseDown")
        maxWidth:SetValue(820)
        maxWidth:SetValue(limit)
        fire(maxWidth, "OnMouseUp")
        click(env.StatsProLayoutEditorundo)
        assert(maxWidth:GetValue() == 119 and not route:IsDirty(), "one undo restores the entire width gesture")
        click(env.StatsProLayoutEditorredo)
        maxHeight:SetValue(24)
        click(env.StatsProLayoutEditorundo)
        assert(maxWidth:GetValue() == limit and maxHeight:GetValue() == 19 and route:IsDirty()
            and db.hudLayout == automatic, "the preview must not save either limit")

        local observed, render = {}, model.RenderFlow
        model.RenderFlow = function(panel, bucket)
            observed[panel.frame] = panel
            return render(panel, bucket)
        end
        click(apply)
        model.RenderFlow = render
        local main = assert(observed[env.StatsProFrame], "Apply must render the live strip")
        local f = main.frame
        assert(f:GetWidth() > 540 and f:GetWidth() <= limit, "the wider strip fits another stat on its first line")

        -- Pixel rounding at the fitted scale can change the next measurement
        -- and make an unchanged strip alternate between two arrangements.
        local original = {}
        f:SetScale(1)
        for i, metrics in ipairs({ { l = 147, v = 136 }, { l = 88, v = 191 } }) do
            for _, key in ipairs({ "l", "v" }) do
                local fs, w = main.flowTiles[i][key], metrics[key]
                original[fs] = fs.GetUnboundedStringWidth
                fs.GetUnboundedStringWidth = function()
                    local scale = f:GetScale()
                    return math.floor(w * scale + 0.5) / scale
                end
            end
        end
        maxHeight:SetValue(24)
        click(apply)
        local applied = db.hudLayout
        local strip = model.DecodePanels(applied)
        assert(strip.horizontalWidth == limit and strip.horizontalHeight == 24 and not route:IsDirty())
        maxWidth:SetValue(120)
        maxHeight:SetValue(100)
        click(env.StatsProLayoutEditorcancel)
        assert(maxWidth:GetValue() == limit and maxHeight:GetValue() == 24 and db.hudLayout == applied)
        local cap = model.maxPanelBytes
        model.maxPanelBytes = #model.Encode(strip)
        maxWidth:SetValue(1920)
        maxHeight:SetValue(600)
        model.maxPanelBytes = cap
        assert(maxWidth:GetValue() == limit and maxHeight:GetValue() == 24 and not route:IsDirty(),
            "an oversized layout must leave both slider values and the draft intact")
        local w, h, scale = f:GetWidth(), f:GetHeight(), f:GetScale()
        assert(h > 24 and math.abs(h * scale - 24) < 0.02 and w * scale <= limit + 0.001,
            "fit all wrapped lines into both limits by scaling the panel")
        for _ = 1, 6 do
            assert(addon:RunUpdateStatsSafe())
            assert(f:GetWidth() == w and f:GetHeight() == h and f:GetScale() == scale and db.scale == savedScale,
                "pixel rounding must not feed the fitted scale back into the line breaks")
        end
        for fs, measure in pairs(original) do fs.GetUnboundedStringWidth = measure end
        for i = 1, 4 do
            for _, key in ipairs({ "l", "v" }) do
                local fs = main.flowTiles[i][key]
                local _, _, _, x, y = fs:GetPoint()
                assert(fs:IsShown() and x >= 0 and x + fs:GetUnboundedStringWidth() <= w + 0.001
                    and y <= 0 and fs:GetStringHeight() - y <= h + 0.001, "a wrapped stat was clipped")
            end
        end
        maxWidth:SetValue(119)
        maxHeight:SetValue(19)
        click(apply)
        assert(db.hudLayout == automatic and db.scale == savedScale and f:GetScale() == savedScale)
        assert(f:GetWidth() <= 540 and f:GetHeight() > 24, "Auto wraps the strip and removes the height cap")
        -- Use a single line again for the narrow viewport and Flat comparison below.
        maxWidth:SetValue(1920)
        click(apply)
        assert(f:GetWidth() > limit and f:GetHeight() <= 24)
    end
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
    assert(addon.appearancePresets.StartPreview("compact"))
    assert(ui.frame.activeTabIndex == 3 and route:IsDirty() and not route:Get("showStamina"))
    click(env.StatsProLayoutEditorundo)
    assert(not addon.appearancePresets.session and route:IsDirty(), "undo theme without resetting the rows")
    click(apply)
    ui.switchToTab(1)
    assert(not db.showStamina and not stamina:GetChecked(), "Stats follows Apply from Layout")
    assert(addon.hudPresets.StartPreview("tank"))
    do
        local setup, original = addon.hudPresets.session, env.CopyTable(env.StatsProDB)
        assert(setup and not setup.hover and ui.statsTab.statsProPresetActions:IsVisible())
        local function blocked(command)
            env.SlashCmdList.STATSPRO(command)
            assert(not (addon.legacyImport.pending or addon.resetRuntime.pending or addon.wipeRuntime.pending),
                command .. " must wait for Quick Setup to finish")
            assert(addon.hudPresets.session == setup and ui.statsTab.statsProPresetActions:IsVisible(),
                command .. " must preserve the selected Quick Setup")
            assert(addon.presetRuntime.ValuesEqual(env.StatsProDB, original))
        end
        blocked("import") -- No SwiftStats settings to import.
        env.SwiftStatsDB = { fontSize = 17 }
        blocked("import")
        env.SwiftStatsDB = nil
        blocked("reset")
        blocked("wipe")
        local profiles, discard = env.StatsProManageProfilesButton, ui.statsTab.quickSetupView.cancel
        assert(profiles:IsVisible() and profiles:IsEnabled())
        click(profiles)
        assert(not (env.StatsProProfileManager and env.StatsProProfileManager:IsVisible())
            and addon.hudPresets.session == setup and discard:IsVisible(),
            "opening Profiles must not discard the selected Quick Setup")
        click(discard)
        assert(not addon.hudPresets.session and addon.presetRuntime.ValuesEqual(env.StatsProDB, original))
        click(profiles)
        assert(env.StatsProProfileManager:IsVisible(), "Profiles opens after cancelling Quick Setup")
        addon.profileUI.HideManager()
        assert(addon.hudPresets.StartPreview("tank"))
    end
    ui.switchToTab(3)
    assert(not addon.hudPresets.session and route:HasPending() and route:Get("showDefensive"),
        "a hidden setup becomes one reversible change on the next tab")
    click(env.StatsProLayoutEditorundo)
    assert(not route:HasPending() and not route:Get("showDefensive") and not db.showDefensive)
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
-- Give the shell a real position. A missing GetLeft/GetRight deliberately exercises
-- only the inline fallback in the ordinary fixture above.
for _, forever in ipairs({ false, true }) do
    local combat, stamina = false, 123
    local function stat(_, id) return 20, id == 3 and stamina or 20 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = "DRUID", classID = 11, unitStat = stat, foreverAPIs = { UnitStat = stat },
        specIndex = 3, getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        inCombatLockdown = function() return combat end,
    })
    env.UIParent:SetSize(1600, 980)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local model, db = addon.hudLayout, test.profileState().settings
    for key in pairs(model.ids) do db[key] = false end
    local primary = forever and "showStrength" or "showMainStat"
    db.showStamina, db[primary] = true, true
    db.isVisible, db.displayMode, db.labelStyle, db.splitCharacter = true, "flat", "full", false
    db.showOffensive, db.showTertiary, db.showDefensive = false, false, false
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())

    -- Retain the actual preview regions rather than deriving expected content from the draft.
    local measured, create = {}, model.NewGridMeasurement
    model.NewGridMeasurement = function(parent, name)
        local panel = create(parent, name)
        measured[panel.frame] = panel
        return panel
    end
    addon:OpenConfigMenu()
    local host, left = env.StatsProConfigFrame, 52
    function host:GetLeft() return left end
    function host:GetRight() return left + self:GetWidth() end
    assert(addon:RunUpdateStatsSafe())
    local dock = assert(env.StatsProHUDPreview)
    local main, side = assert(measured[env.StatsProPreviewMain]), assert(measured[env.StatsProPreviewSide])
    model.NewGridMeasurement = create
    assert(not dock:IsMouseEnabled() and not main.frame:IsMouseEnabled() and not side.frame:IsMouseEnabled())
    local function attached(right)
        local point, parent, edge, dx = dock:GetPoint()
        assert(dock:IsVisible() and main.frame:IsVisible() and parent == host)
        assert(point == (right and "LEFT" or "RIGHT") and edge == (right and "RIGHT" or "LEFT"),
            "preview faces the settings edge with room to spare")
        local space = right and env.UIParent:GetWidth() / host:GetScale() - host:GetRight() or left
        assert((right and dx > 0 or not right and dx < 0) and dock:GetWidth() + math.abs(dx) <= space,
            "preview clears the window without leaving the screen")
    end
    attached(true)
    local ui = addon.settingsUI.context
    ui.switchToTab(2)
    local route, cancel, apply = ui.layoutDraft, env.StatsProLayoutEditorcancel, env.StatsProLayoutEditorapply
    local live = test.panelFontState()
    local initialLabel = live.mainFontRegions[1]:GetText()
    assert(initialLabel:find("Stamina") and main.labelText:GetText() == initialLabel and not side.frame:IsVisible())
    stamina = 1000
    assert(addon:RunUpdateStatsSafe())
    local dockWidth = main.frame:GetWidth()
    stamina = 999
    assert(addon:RunUpdateStatsSafe())
    assert(main.frame:GetWidth() == dockWidth, "one digit must not recenter the settings preview")
    stamina = 123
    assert(route:Set("showStamina", false))
    assert(not main.labelText:GetText():find("Stamina") and db.showStamina
        and live.mainFontRegions[1]:GetText() == initialLabel, "editing only changes the preview")
    ui.switchToTab(3)
    assert(dock:IsVisible() and not main.labelText:GetText():find("Stamina") and db.showStamina,
        "Appearance previews the same pending rows without changing the saved HUD")
    ui.switchToTab(2)
    assert(not main.labelText:GetText():find("Stamina"), "Layout restores its unapplied rows")
    click(cancel)
    assert(main.labelText:GetText() == initialLabel and not route:IsDirty())

    -- Unapplied gear rows must recover with the real dock open, even when
    -- their live HUD checkboxes are off.
    do
        local wear, quote, reads, item = 75, 120, 0, 101
        local oldID, oldWear, oldTooltip = env.GetInventoryItemID, env.GetInventoryItemDurability,
            env.C_TooltipInfo.GetInventoryItem
        env.GetInventoryItemID = function(_, slot) if slot == 1 then return item end end
        env.GetInventoryItemDurability = function(slot)
            if slot == 1 then
                reads = reads + 1
                if wear then return wear, 100 end
            end
        end
        env.C_TooltipInfo.GetInventoryItem = function() return { repairCost = quote } end
        local function tick()
            env.__flushTimers(60)
            assert(addon:RunUpdateStatsSafe() and dock:IsVisible())
        end
        local function refreshGear()
            env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
            assert(addon:RunUpdateStatsSafe())
        end
        assert(route:Set("showDurability", true) and route:Set("showRepairCost", true))
        refreshGear()
        assert(main.valueText:GetText():find("75.0%", 1, true) and main.repairText:IsShown())
        wear = nil
        refreshGear()
        wear, quote = 60, 350
        tick()
        assert(main.valueText:GetText():find("60.0%", 1, true)
            and main.repairText:GetText():find("coin:350:", 1, true),
            "draft-only durability must recover without another equipment event")
        wear = nil
        refreshGear()
        click(cancel)
        local discarded = reads
        tick()
        assert(reads == discarded and main.labelText:GetText() == initialLabel and not main.repairText:IsShown()
            and not db.showDurability and not db.showRepairCost and not route:IsDirty(),
            "Discard hides both draft rows and stops pending gear reads")

        -- Only the draft shows the quote. Both views share the same equipment.
        wear = 60
        assert(route:Set("showDurability", true))
        click(apply)
        assert(db.showDurability and route:Set("showRepairCost", true))
        quote = nil
        refreshGear()
        quote = 420
        tick()
        assert(main.repairText:GetText():find("coin:420:", 1, true),
            "draft-only repair must recover when the tooltip becomes readable")
        local previousReads = reads
        item, wear = 102, 30
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
        assert(addon:RunUpdateStatsSafe())
        assert(not main.repairText:GetText():find("coin:420:", 1, true),
            "a stale quote from the previous item cannot populate the draft")
        assert(reads == previousReads + 1, "the current HUD and preview share one wear scan")
        quote = 680
        tick()
        assert(main.repairText:GetText():find("coin:680:", 1, true) and not db.showRepairCost,
            "a draft quote follows the equipped item without applying the layout")
        quote = nil
        refreshGear()
        for _ = 1, test.durabilityState().retryLimit + 1 do tick() end
        local stopped = reads
        assert(test.durabilityState().repairRetryAttempt == test.durabilityState().retryLimit)
        tick()
        assert(reads == stopped and not test.durabilityState().repairRetryScheduled,
            "a missing draft price must not poll indefinitely")
        click(cancel)
        assert(not main.repairText:IsShown() and db.showDurability and not db.showRepairCost)
        assert(route:Set("showDurability", false))
        click(apply)
        env.GetInventoryItemID, env.GetInventoryItemDurability, env.C_TooltipInfo.GetInventoryItem = oldID, oldWear, oldTooltip

        local oldLevel = env.GetAverageItemLevel
        local level
        env.GetAverageItemLevel = function() return level, level end
        assert(route:Set("showItemLevel", true))
        env.__fireEvent("PLAYER_AVG_ITEM_LEVEL_UPDATE")
        for _ = 1, addon.itemLevelRuntime.maxAttempts do assert(addon:RunUpdateStatsSafe()) end
        assert(not test.itemLevelState().complete and not test.itemLevelState().dirty)
        level = 461
        tick()
        assert(test.itemLevelState().equipped == level and (main.ratingText:GetText() .. main.valueText:GetText()):find("461"),
            "draft-only item level must retry after the first attempts")
        click(cancel)
        assert(not db.showItemLevel and not route:IsDirty())
        env.GetAverageItemLevel = oldLevel
    end

    -- Hovering a font changes the visible draft and the dock on this tick,
    -- without waiting for the next stat sample or changing the profile.
    click(env.StatsProLayoutMode4)
    ui.switchToTab(3)
    assert(addon:RunUpdateStatsSafe() and dock:IsVisible())
    local fontPicker = addon.settingsUI.fontPicker
    local glyph = main.flowTiles[1].l
    local savedFont = glyph:GetFont()
    local hoverFont = "Fonts\\ARIALN.TTF"
    assert(savedFont ~= hoverFont and fontPicker.Preview(addon, hoverFont))
    assert(glyph:GetFont() == hoverFont, "the preview must immediately follow font hover")
    assert(fontPicker.CancelPreview(addon, true))
    assert(glyph:GetFont() == savedFont, "leaving a font must immediately restore the dock")
    ui.switchToTab(2)
    click(cancel)

    addon.profileUI.OpenManager(true)
    assert(addon.profileUI.manager:IsVisible() and not dock:IsVisible(),
        "the profile manager immediately takes precedence over the dock")
    assert(addon:RunUpdateStatsSafe() and not dock:IsVisible())
    addon.profileUI.manager:Hide()
    assert(addon:RunUpdateStatsSafe() and dock:IsVisible())
    fire(env.StatsProConfigTitleDrag, "OnDragStart")
    assert(not dock:IsVisible() and addon:RunUpdateStatsSafe() and not dock:IsVisible())
    left = 1600 - host:GetWidth() - 52
    fire(env.StatsProConfigTitleDrag, "OnDragStop")
    assert(addon:RunUpdateStatsSafe())
    attached(false)
    click(env.StatsProLayoutMode5)
    left = 60
    local steady = ui.layoutTab.contentHeight
    for _, action in ipairs({ "OnDragStart", "OnDragStop" }) do
        fire(env.StatsProConfigTitleDrag, action)
        assert(addon:RunUpdateStatsSafe() and ui.layoutTab.contentHeight == steady)
    end
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        env.__fireEvent(event)
        assert(addon:RunUpdateStatsSafe() and ui.layoutTab.contentHeight == steady,
            "a temporary interruption must not move Grid under the cursor")
    end
    env.UIParent:SetWidth(host:GetWidth() + 120)
    assert(addon:RunUpdateStatsSafe() and not dock:IsVisible() and env.StatsProLayoutProjection:IsVisible(),
        "a narrow window falls back to the inline grid")
    do
        -- A held comparison must also work if the live HUD is behind Settings
        -- and the only draft projection was inline.
        local oldHeight = ui.layoutTab.contentHeight
        local before = env.StatsProLayoutEditorbefore
        local function press(event)
            for _, hook in ipairs(before.hooks[event]) do hook(before, "LeftButton") end
        end
        press("OnMouseDown")
        assert(model.comparing and dock:IsVisible() and main.frame:IsVisible(),
            "a narrow window shows the saved HUD over the editing area")
        assert(dock:GetWidth() < host:GetWidth() and dock:GetHeight() < host:GetHeight() - 125)
        assert(dock:GetPoint() == "TOP" and not model.useDock)
        assert(addon:RunUpdateStatsSafe() and dock:IsVisible() and dock:GetPoint() == "TOP")
        press("OnMouseUp")
        assert(not model.comparing and not dock:IsVisible() and env.StatsProLayoutProjection:IsVisible()
            and ui.layoutTab.contentHeight == oldHeight, "return to the inline draft without moving the editor")
    end
    env.UIParent:SetWidth(1600)
    assert(addon:RunUpdateStatsSafe() and not env.StatsProLayoutProjection:IsVisible())
    attached(true)
    click(cancel)

    do
        -- Wide table columns and nudges belong to the list layouts. Switching
        -- to a wrapping HUD must keep their saved values out of the editor fit.
        for mode = 4, 5 do
            click(env["StatsProLayoutMode" .. mode])
            local _, layout = route:FlowRows()
            local handles = env.StatsProSplitBoardMainRow1.handles
            local value = handles.v:IsShown() and handles.v or handles.r
            local labelWidth, valueWidth = handles.l:GetWidth(), value:GetWidth()
            assert(labelWidth > 0 and valueWidth > 0)
            local function unchanged()
                local encoded = model.Encode(layout)
                assert(addon:RunUpdateStatsSafe())
                assert(handles.l:GetWidth() == labelWidth and value:GetWidth() == valueWidth,
                    "table column geometry must not squeeze the Horizontal or Grid editor")
                assert(model.Encode(layout) == encoded, "flow measurement must preserve the saved table geometry")
            end
            layout.widths = { l = 512, r = 512, v = 512 }
            unchanged()
            layout.widths = nil
            layout.labelOffset, layout.ratingOffset, layout.valueOffset = -160, 70, 160
            unchanged()
            click(cancel)
        end
    end

    do
        -- Between the hide and restore thresholds, changing the layout must
        -- still restore a previously readable preview at the very same size.
        local function changeMode(mode)
            click(env["StatsProLayoutMode" .. mode])
            assert(addon:RunUpdateStatsSafe())
            return main.frame:GetWidth()
        end
        stamina = 123
        local strip, grid = changeMode(4), changeMode(5)
        local narrow, wide = 4, 5
        if grid < strip then narrow, wide = 5, 4 end
        local room = math.floor((strip + grid) * 0.45 / 2 + 0.5)
        env.UIParent:SetWidth(host:GetRight() + 56 + room)
        changeMode(narrow)
        attached(true)
        changeMode(wide)
        assert(not dock:IsVisible())
        changeMode(narrow)
        assert(dock:IsVisible(), "a wider mode must not keep the previous mode hidden")
        attached(true)
        env.UIParent:SetWidth(1600)
        click(cancel)
    end

    for mode = 4, 5 do
        -- Size the available space so that adding one digit takes the dock
        -- just below its readable scale. Allow 24 units for margins and 32 for padding.
        click(env["StatsProLayoutMode" .. mode])
        local width = env.StatsProLayoutEditorhorizontalWidth
        local inline = env.StatsProLayoutProjection
        if mode == 4 then width:SetValue(700) end
        local function sample(value)
            stamina = value
            assert(addon:RunUpdateStatsSafe())
            return main.frame:GetWidth()
        end
        local short, long = sample(999), sample(1000)
        local fullScale = main.frame:GetScale()
        for _, value in ipairs({ 999, 1000, 999 }) do
            assert(sample(value) == long and main.frame:GetScale() == fullScale
                and main.flowTiles[2].v:GetText():find(tostring(value), 1, true),
                "an unwrapped preview must refresh its numbers without pulsing at a digit boundary")
        end
        assert(sample(1) < long, "a large change must release the unwrapped space")
        local room = math.floor((short + long) * 0.45 / 2 + 0.5)
        assert(room / short > 0.45 and room / long < 0.45)
        env.UIParent:SetWidth(host:GetRight() + 56 + room)
        sample(999)
        attached(true)
        sample(1000)
        assert(not dock:IsVisible() and inline:IsVisible(), "make room for the inline preview")
        local height = ui.layoutTab.contentHeight
        for _, value in ipairs({ 999, 1000, 999, 1000 }) do
            sample(value)
            assert(not dock:IsVisible() and inline:IsVisible() and ui.layoutTab.contentHeight == height,
                "a single changing digit must not bounce the preview between dock and inline")
        end
        if mode == 4 then
            fire(width, "OnMouseDown", "LeftButton")
            width:SetValue(300)
            assert(ui.layoutTab.contentHeight == height, "keep the slider still while the strip wraps")
            fire(width, "OnMouseUp", "LeftButton")
            attached(true)
            assert(not inline:IsVisible() and ui.layoutTab.contentHeight < height)
        end
        env.UIParent:SetWidth(1600)
        sample(123)
        attached(true)
        assert(not inline:IsVisible())
        click(cancel)

        -- The same digit now crosses a line break in Horizontal or the
        -- two-column threshold in Grid. Once the wider number has appeared,
        -- shrinking it must not bounce the HUD, draft or editor controls.
        local savedScale, savedLayout = db.scale, db.hudLayout
        local hud, draft = env.StatsProFrame, env.StatsProHUDMainDraft
        local function checkWrap(preview)
            sample(1000)
            local h, scale, content = hud:GetHeight(), preview:GetScale(), ui.layoutTab.contentHeight
            assert(preview:IsVisible())
            for _, value in ipairs({ 999, 1000, 999, 1000 }) do
                sample(value)
                if preview == main.frame then
                    assert(main.flowTiles[2].v:GetText():find(tostring(value), 1, true), "keep updating Stamina")
                end
                assert(hud:GetHeight() == h and draft:GetHeight() == h,
                    "the live HUD and draft must keep their line breaks when a digit comes and goes")
                assert(preview:IsVisible() and preview:GetHeight() == h and preview:GetScale() == scale
                    and ui.layoutTab.contentHeight == content, "a repeated digit boundary must not shift the preview")
            end
            sample(1)
            assert(hud:GetHeight() < h and draft:GetHeight() < h and preview:GetHeight() < h,
                "a substantially shorter number releases the reserved width")
            sample(1000)
        end
        local limit = math.floor((short + long) / 2)
        assert(short < limit and limit < long)
        click(env["StatsProLayoutMode" .. mode])
        if mode == 4 then
            width:SetValue(limit)
            sample(1000)
            sample(999)
            local wrapped = draft:GetHeight()
            click(apply)
            sample(999)
            assert(hud:GetHeight() == wrapped, "Apply must preserve the draft's wrapped rows")
            assert(route:Set("labelStyle", "short"))
            sample(999)
            assert(draft:GetHeight() < wrapped and hud:GetHeight() == wrapped,
                "short labels in the draft must not reflow the saved HUD")
            click(cancel)
            sample(999)
            assert(hud:GetHeight() == wrapped and draft:GetHeight() == wrapped,
                "discarding the shorter labels must restore the same wrapping")
            sample(1)
            host:Hide()
            sample(1000)
            sample(999)
            addon:OpenConfigMenu()
            sample(999)
            assert(hud:GetHeight() == wrapped and draft:GetHeight() == wrapped and main.frame:GetHeight() == wrapped,
                "reopening the editor must follow wrapping that changed while it was closed")
            checkWrap(main.frame)
            env.UIParent:SetWidth(host:GetWidth() + 120)
            sample(999)
            assert(inline:IsVisible() and inline:GetHeight() == wrapped, "the inline fallback must inherit the same rows")
            checkWrap(inline)
            env.UIParent:SetWidth(1600)
            width:SetValue(700)
            sample(1000)
            assert(main.frame:GetHeight() < hud:GetHeight() and draft:GetHeight() < hud:GetHeight(),
                "explicitly widening the strip still unwraps it")
            width:SetValue(119)
        else
            local function resize(w)
                env.UIParent:SetWidth(w)
                env.__fireEvent("DISPLAY_SIZE_CHANGED")
                env.__flushTimers(0)
            end
            assert(route:Set("scale", 2))
            click(apply)
            sample(1000)
            local oneRow = hud:GetHeight()
            local setSize, failed = hud.SetSize, false
            hud.SetSize = function(...)
                if not failed then failed = true; error("transient resize failure") end
                return setSize(...)
            end
            resize((limit + 24) * 2)
            env.__flushTimers(0.1)
            hud.SetSize = setSize
            assert(failed and hud:GetHeight() > oneRow and draft:GetHeight() == hud:GetHeight(),
                "settling resize retries a failed grid projection without a stat tick")
            resize(1600)
            local locked = db.isLocked
            db.isLocked = false
            test.cacheSettings()
            sample(1000)
            local scale, top, left = draft.GetEffectiveScale, draft.GetTop, draft.GetLeft
            local uiScale = env.UIParent.GetEffectiveScale
            env.UIParent.GetEffectiveScale = function() return 1 end
            draft.GetEffectiveScale = function() return draft:GetScale() end
            draft.GetTop, draft.GetLeft = function() return 750 end, function() return 120 end
            fire(draft, "OnDragStart", "LeftButton")
            assert(hud.moving)
            resize((limit + 24) * 2)
            env.__flushTimers(0.1)
            sample(1000)
            assert(hud:GetHeight() == oneRow and draft:GetHeight() == oneRow,
                "a viewport change must not move the grid beneath a drag")
            fire(draft, "OnDragStop")
            assert(hud:GetHeight() > oneRow and draft:GetHeight() == hud:GetHeight(),
                "the pending viewport applies as soon as the grid is dropped")
            resize(1600)
            fire(draft, "OnDragStart", "LeftButton")
            resize((limit + 24) * 2)
            env.__flushTimers(0.1)
            local readWidth = env.UIParent.GetWidth
            env.UIParent.GetWidth = function() error("display settling during drop") end
            fire(draft, "OnDragStop")
            env.UIParent.GetWidth = readWidth
            env.__flushTimers(0.2)
            assert(hud:GetHeight() > oneRow and draft:GetHeight() == hud:GetHeight(),
                "a failed viewport read on drop gets another chance after the resize timer expired")
            draft.GetEffectiveScale, draft.GetTop, draft.GetLeft = scale, top, left
            env.UIParent.GetEffectiveScale = uiScale
            db.isLocked = locked
            test.cacheSettings()
            resize(1600)
            resize((limit + 24) * 2)
            assert(hud:GetHeight() > oneRow and draft:GetHeight() == hud:GetHeight(),
                "grid and editor must wrap together before the next stat sample")
            checkWrap(main.frame)
            assert(hud:GetHeight() > oneRow, "a narrow viewport still wraps the grid")
            resize(1600)
            assert(hud:GetHeight() == oneRow and draft:GetHeight() == oneRow,
                "grid and editor must unwrap together when the viewport widens")
            sample(1000)
            assert(hud:GetHeight() == oneRow, "widening the viewport restores two columns")
            assert(route:Set("scale", savedScale))
        end
        click(env.StatsProLayoutMode1)
        click(apply)
        sample(123)
        assert(not route:IsDirty() and db.displayMode == "flat" and db.scale == savedScale
            and (db.hudLayout or "") == (savedLayout or ""))
    end

    -- Narrow windows replace the dock with a compact copy of the same HUD.
    -- Conditional rows and empty readings still belong on the editing board.
    for mode = 4, 5 do
        ui.switchToTab(3)
        assert(addon.appearancePresets.StartPreview("tiles"))
        ui.switchToTab(2)
        click(env["StatsProLayoutMode" .. mode])
        assert(route:SetRule("showStamina", "combat"))
        assert(route:SetMany({ showDefensive = true, showParry = true, hideZeroDefensive = true }))
        route:SetIncludeHidden(true)
        assert(addon:RunUpdateStatsSafe() and main.frame:IsVisible())
        local draft = model.screenPanels[1]
        local w, h = draft.frame:GetWidth(), draft.frame:GetHeight()
        assert(main.frame:GetWidth() == w and main.frame:GetHeight() == h)
        local function resize(wide)
            env.UIParent:SetWidth(wide)
            env.__fireEvent("DISPLAY_SIZE_CHANGED")
            env.__flushTimers(0)
            env.__flushTimers(.1)
            assert(addon:RunUpdateStatsSafe())
        end
        local render = model.RenderFlow
        local inline
        model.RenderFlow = function(panel, bucket)
            if panel.frame == env.StatsProLayoutProjection then inline = panel end
            return render(panel, bucket)
        end
        resize(650)
        model.RenderFlow = render
        assert(inline.frame:IsVisible() and not dock:IsVisible() and #route:FlowRows() == 3)
        assert(inline.frame:GetWidth() == w and inline.frame:GetHeight() == h and #inline.flowBucket.labels == 1,
            "a narrow preview must exclude combat-only rows and empty placeholders")
        assert(inline.statTiles and inline.statTiles[1].base:IsShown(), "the inline preview keeps the Tiles style")
        assert(route:SetRule(primary, "combat"))
        assert(not inline.frame:IsVisible() and not draft.frame:IsVisible() and #route:FlowRows() == 3)
        assert(route:SetRule(primary, nil) and inline.frame:IsVisible())
        assert(route:Set("isVisible", false) and not inline.frame:IsVisible() and env.StatsProSplitBoard:IsVisible())
        route:SetIncludeHidden(false)
        click(cancel)
        resize(1600)
    end

    local saved = db.hudLayout
    click(env.StatsProLayoutMode3)
    assert(route:InsertStat("showStamina", { showStamina = true }, 2))
    assert(side.frame:IsVisible() and side.labelText:GetText():find("Stamina")
        and side.valueText:GetText():find("123") and not main.labelText:GetText():find("Stamina"))
    stamina = 714
    assert(addon:RunUpdateStatsSafe() and side.valueText:GetText():find("714")
        and live.mainFontRegions[3]:GetText():find("714"), "the new sample reaches both independent renderers")
    assert(db.displayMode == "flat" and db.hudLayout == saved and not env.StatsProDefensiveFrame:IsVisible()
        and live.mainFontRegions[1]:GetText() == initialLabel, "live rows keep their saved positions until Apply")
    -- InCombatLockdown can lag behind the authoritative transition.
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not dock:IsVisible(), "combat immediately suppresses the preview")
    assert(addon:RunUpdateStatsSafe() and not dock:IsVisible(), "a late combat flag cannot reopen the dock")
    combat = true
    assert(addon:RunUpdateStatsSafe() and not dock:IsVisible())
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe() and side.frame:IsVisible() and route:IsDirty())
    click(apply)
    assert(db.displayMode == "split" and not route:IsDirty() and env.StatsProDefensiveFrame:IsVisible()
        and live.sideFontRegions[1]:GetText() == side.labelText:GetText()
        and live.mainFontRegions[1]:GetText() == main.labelText:GetText(), "Apply matches the two preview panels")
    assert(route:Set(primary, false) and not main.frame:IsVisible() and side.frame:IsVisible(),
        "the side panel can be the only populated preview")
    assert(route:Set("showStamina", false) and not dock:IsVisible(), "empty panels leave no preview shell")
    click(cancel)
    assert(main.frame:IsVisible() and side.frame:IsVisible())
    assert(route:Set("isVisible", false) and not dock:IsVisible() and env.StatsProFrame:IsVisible())
    click(apply)
    assert(addon:RunUpdateStatsSafe() and not dock:IsVisible() and not env.StatsProFrame:IsVisible()
        and env.StatsProSplitBoard:IsVisible(), "hiding the HUD leaves its editor available")
    assert(not model.previewErrors and addon.selfTest.ReadErrorCount() == 0,
        "dock lifecycle leaves no suppressed render failures")
    local originalStyle = model.StyleMeasurement
    model.StyleMeasurement = function(panel, source)
        if panel == main then error("simulated rejected preview") end
        return originalStyle(panel, source)
    end
    assert(route:Set("isVisible", true) and apply:IsEnabled() and route:IsDirty()
        and model.previewErrors == 1 and not dock:IsVisible() and not db.isVisible,
        "preview failure leaves the draft editable and the HUD unchanged")
    model.StyleMeasurement = originalStyle
    assert(addon:RunUpdateStatsSafe() and dock:IsVisible() and not env.StatsProFrame:IsShown())
    click(cancel)
end
-- Simulate native press/release ordering at non-unit scale, including releases
-- that arrive before the first animation tick. Only the draft should change.
for _, forever in ipairs({ false, true }) do
    local x, y, now, combat = 0, 0, 0, false
    local function stat(_, id) return 20, 20 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        specIndex = 3, getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        getCursorPosition = function() return x, y end,
        getTime = function() return now end, inCombatLockdown = function() return combat end,
        getAverageItemLevel = function() return 30, 28 end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 100, 100 end end,
    })
    local function origin(frame, left, top, scale)
        frame.GetTop = function() return top end
        frame.GetLeft = function() return left end
        frame.GetEffectiveScale = function() return scale end
    end
    origin(env.UIParent, 0, 1000, 1)
    env.UIParent:SetSize(1620, 1000)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, model = test.profileState().settings, addon.hudLayout
    local primary = forever and "showStrength" or "showMainStat"
    for key in pairs(model.ids) do db[key] = false end
    db.displayMode, db.labelStyle, db.showStamina, db[primary] = "flat", "full", true, true
    db.isVisible, db.isLocked, db.splitCharacter = true, false, false
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    local live = env.StatsProFrame
    live:SetAlpha(0.83)
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    origin(env.StatsProConfigFrame, 500, 930, 1)
    local hostRight = 1120
    env.StatsProConfigFrame.GetRight = function() return hostRight end
    ui.switchToTab(2)
    local route, cancel, apply = ui.layoutDraft, env.StatsProLayoutEditorcancel, env.StatsProLayoutEditorapply
    local frame = assert(env.StatsProHUDMainDraft)
    assert(frame:IsVisible() and live:GetAlpha() == 0 and not live:IsMouseEnabled() and not model.previewErrors)
    origin(frame, 1180, 670, 1)
    assert(addon:RunUpdateStatsSafe() and env.StatsProHUDPreview:GetPoint() == "RIGHT",
        "the dock moves to the other edge when it would cover a HUD drop target")
    origin(frame, 50, 900, 0.75)
    assert(addon:RunUpdateStatsSafe() and env.StatsProHUDPreview:GetPoint() == "LEFT")
    origin(env.StatsProPreviewMain, 1140, 940, 1)
    local function point(hit, fraction)
        local f = hit:GetParent()
        x = (f:GetLeft() + hit.x + hit.w / 2) * f:GetEffectiveScale()
        y = (f:GetTop() - hit.y - hit.h * (fraction or 0.5)) * f:GetEffectiveScale()
    end
    local function start(hit)
        assert(hit:IsVisible() and hit:IsMouseEnabled())
        point(hit)
        fire(hit, "OnMouseDown", "LeftButton")
    end
    local function release(hit) fire(hit, "OnMouseUp", "LeftButton") end
    local function tap(hit)
        now = now + 0.1
        start(hit)
        release(hit)
    end
    local a, b = env.StatsProHUDMainDraftEditRow1, env.StatsProHUDMainDraftEditRow2
    local dock = assert(env.StatsProPreviewMainEditRow1)
    do
        local savedX, savedY, layout = db.xOfs, db.yOfs, db.hudLayout
        local savedPoint, savedRelative = db.point, db.relativePoint
        for _, surface in ipairs({ a, frame }) do
            local anchor, parent, relative, startX, startY = live:GetPoint()
            assert(surface:IsVisible() and surface:IsMouseEnabled())
            point(a)
            if surface:GetScript("OnMouseDown") then fire(surface, "OnMouseDown", "LeftButton") end
            assert(surface:GetScript("OnDragStart"), "the HUD row and the panel background must both drag the panel")
            fire(surface, "OnDragStart", "LeftButton")
            assert(live.moving and not frame.moving, "the native drag must move the source behind its draft")
            -- The fixture models the native frame position at mouse-up.
            point(b, 0.9)
            live:ClearAllPoints()
            live:SetPoint(anchor, parent, relative, startX + 40, startY - 38)
            fire(surface, "OnDragStop")
            if surface:GetScript("OnMouseUp") then release(surface) end
            local _, _, _, px, py = live:GetPoint()
            assert(not live.moving and px == startX + 40 and py == startY - 38 and route:IsDirty(),
                "releasing over another stat keeps the panel drop as a pending edit")
            assert(a.id == primary and b.id == "showStamina" and dock.id == primary
                and db.hudLayout == layout and db.xOfs == savedX and db.yOfs == savedY,
                "moving the HUD preserves row order and saved coordinates")
            click(cancel)
            local restored, _, restoredRelative, rx, ry = live:GetPoint()
            assert(not route:IsDirty() and db.point == savedPoint and db.relativePoint == savedRelative
                and db.xOfs == savedX and db.yOfs == savedY, "Discard preserves the saved position")
            assert(restored == anchor and restoredRelative == relative and rx == startX and ry == startY,
                "Discard restores the actual pre-drag position, including a pinned top")
        end
    end
    do
        -- Repair coins are a separate right-anchored run, not a second column.
        local oldDur, oldQuote = env.GetInventoryItemDurability, env.C_TooltipInfo.GetInventoryItem
        env.GetInventoryItemDurability = function(slot) if slot == 1 then return 80, 100 end end
        env.C_TooltipInfo.GetInventoryItem = function() return { repairCost = 1234 } end
        addon.durabilityRuntime.MarkDirty()
        assert(route:Set("showRepairCost", true))
        local repair = env.StatsProHUDMainDraftEditRow3
        assert(repair and repair.id == "showRepairCost")
        tap(repair)
        local column = env.StatsProHUDColumn
        assert(column:IsVisible() and column:GetText() == "Stats" and not column:IsMouseEnabled(),
            "a repair label cannot cycle to the coins")
        assert(env.StatsProHUDLeft:IsVisible())
        click(cancel)
        assert(route:SetMany({ showRepairCost = true, displayMode = "split", splitRepairCost = true,
            labelStyle = "hidden" }))
        local function noCoinAlignment()
            for _, suffix in ipairs({ "Left", "Center", "Right" }) do
                assert(not env["StatsProLayoutEditoralignValueSide" .. suffix]:IsVisible(),
                    "the side panel needs an adjustable value before it offers " .. suffix)
            end
        end
        noCoinAlignment()
        assert(route:Set("showRepairCost", false))
        noCoinAlignment()
        click(cancel)
        env.GetInventoryItemDurability, env.C_TooltipInfo.GetInventoryItem = oldDur, oldQuote
        addon.durabilityRuntime.MarkDirty()
        assert(addon:RunUpdateStatsSafe())
        for _, style in ipairs({ "hidden", "number", "icon" }) do
            if style == "hidden" then
                assert(route:Set("labelStyle", "hidden"))
            else
                now = now + 1
                tap(a)
                assert(route:SetVisual(primary, style))
            end
            now = now + 1
            tap(dock)
            tap(dock)
            local input = env.StatsProHUDName
            assert(input:IsVisible() and input:GetText() == (forever and "Strength" or "Intellect"),
                "renaming a primary stat starts with its actual name in " .. style)
            fire(input, "OnEscapePressed")
            click(cancel)
        end
        now = now + 1
    end
    local function editDuringRefresh(row1, row2)
        assert(row1.id == primary and row2.id == "showStamina")
        point(row2)
        fire(row2, "OnMouseDown", "RightButton")
        click(env.StatsProHUDRename)
        local field = assert(env.StatsProHUDName)
        assert(field:IsVisible() and field:HasFocus())
        field:SetText("Typing")
        local sample = test.buildRenderBlocks()
        local stats = sample[1]
        assert(stats.layoutIDs[1] == primary and stats.layoutIDs[2] == "showStamina")
        for _, name in ipairs({ "layoutIDs", "labels", "ratings", "values" }) do
            stats[name][1], stats[name][2] = stats[name][2], nil
        end
        model.RefreshPreview(sample)
        assert(row1.id == "showStamina" and not row2:IsVisible())
        assert(field:IsVisible() and field:HasFocus() and field:GetText() == "Typing",
            "the HUD editor must follow the stat before its old hit area is hidden")
        assert(select(2, field:GetPoint()) == row1)
        assert(addon:RunUpdateStatsSafe())
        assert(field:HasFocus() and select(2, field:GetPoint()) == row2)
        fire(field, "OnEnterPressed")
        assert(not field:IsVisible() and route:CustomName("showStamina") == "Typing" and not route:CustomName(primary))
        click(env.StatsProLayoutEditorundo)
        assert(not route:IsDirty())
        local tools = env.StatsProHUDTools
        local function context()
            now = now + 1
            point(row2)
            if not tools:IsVisible() or not tools.context or tools.hit ~= row2 then
                fire(row2, "OnMouseDown", "RightButton")
            end
            assert(tools:IsVisible() and tools.hit == row2)
        end
        context()
        click(env.StatsProHUDColor)
        env.__setColorPickerRGB(.24, .33, .71)
        env.ColorPickerFrame.swatchFunc()
        model.RefreshPreview(sample)
        assert(tools:IsVisible() and tools.hit == row1 and env.ColorPickerFrame:IsShown())
        assert(addon:RunUpdateStatsSafe() and tools.hit == row2 and env.ColorPickerFrame:IsShown())
        env.__cancelColorPicker()
        assert(not route:IsDirty())
        context()
        click(env.StatsProHUDStyle)
        click(env.StatsProRowStyle4)
        local target = env.StatsProRowTarget
        target:SetFocus()
        target:SetText("31,25")
        model.RefreshPreview(sample)
        assert(target:IsVisible() and target:HasFocus() and target:GetText() == "31,25")
        assert(addon:RunUpdateStatsSafe() and target:HasFocus() and target:GetText() == "31,25")
        fire(target, "OnEnterPressed")
        assert(route:Goal("showStamina") == 31.25)
        click(env.StatsProRowClose)
        click(env.StatsProLayoutEditorundo)
        if route:IsDirty() then click(env.StatsProLayoutEditorundo) end
        assert(not route:IsDirty())
        now = now + 1
    end
    editDuringRefresh(dock, env.StatsProPreviewMainEditRow2)
    local previousLayout = db.hudLayout
    local enter = assert(env.StatsProEditHUD, "missing entry for direct HUD editing")
    click(enter)
    local strip = assert(env.StatsProCanvasBar)
    assert(strip:IsVisible() and model.canvasActive and not ui.frame:IsShown() and frame:IsVisible())
    assert(not env.StatsProHUDPreview:IsVisible() and not route:IsDirty())
    -- At the bottom edge the canvas bar is shorter than its reset dialog.
    -- The choice must fit on screen and absorb Escape without leaving the canvas.
    click(env.StatsProLayoutEditorreset)
    local prompt = assert(env.StatsProSettingsPrompt)
    assert(prompt:IsVisible() and prompt:GetParent() == strip and prompt.allPointsTarget == env.UIParent,
        "canvas prompt uses the whole viewport even when the bar touches the screen edge")
    assert(env.UISpecialFrames[#env.UISpecialFrames] == prompt:GetName())
    prompt:Hide()
    env.__flushTimers(.1)
    assert(strip:IsVisible() and model.canvasActive and not route:IsDirty()
        and env.UISpecialFrames[#env.UISpecialFrames] == strip:GetName())
    local done = assert(env.StatsProCanvasDone, "direct editing needs an explicit exit")
    assert(done:IsVisible() and done:IsEnabled() and not apply:IsVisible() and not cancel:IsVisible())
    click(done)
    assert(not strip:IsVisible() and not ui.frame:IsVisible() and not model.canvasActive
        and not frame:IsVisible() and live:GetAlpha() == 0.83, "Done returns directly to the live HUD")
    env.SlashCmdList.STATSPRO("edit")
    assert(done:IsVisible() and not route:IsDirty())
    editDuringRefresh(a, b)
    tap(a)
    local tools = assert(env.StatsProHUDTools)
    assert(tools:IsVisible() and not route:IsDirty() and route:Selected() == primary)
    for _, button in ipairs({ env.StatsProHUDLeft, env.StatsProHUDCenter, env.StatsProHUDRight }) do
        assert(button:IsVisible() and #button.layoutIcon == 3)
        for _, piece in ipairs(button.layoutIcon) do assert(piece.colorTexture and piece.colorTexture.a > 0) end
    end
    local wheel = ui.scrollFrame:GetScript("OnMouseWheel")
    ui.scrollFrame:SetScript("OnMouseWheel", function() error("wheel leaked to hidden Layout") end)
    fire(env.StatsProLayoutActions, "OnMouseWheel", 1)
    fire(cancel, "OnMouseWheel", -1)
    ui.scrollFrame:SetScript("OnMouseWheel", wheel)
    click(env.StatsProHUDRename)
    local directInput = assert(env.StatsProHUDName)
    assert(directInput:IsVisible())
    directInput:SetText("Power")
    assert(not done:IsVisible() and not apply:IsVisible(), "finish typing before closing the editor")
    fire(done, "OnClick")
    assert(model.canvasActive and directInput:IsVisible() and directInput:GetText() == "Power")
    fire(directInput, "OnEscapePressed")
    assert(done:IsVisible() and not route:IsDirty())
    tap(a)
    click(env.StatsProHUDColor)
    assert(env.ColorPickerFrame:IsShown() and not done:IsVisible())
    fire(done, "OnClick")
    assert(model.canvasActive)
    env.__cancelColorPicker()
    assert(done:IsVisible() and not route:IsDirty())
    click(env.StatsProHUDRename)
    directInput:SetText("Power")
    fire(directInput, "OnEnterPressed")
    assert(route:CustomName(primary) == "Power" and db.hudLayout == previousLayout)
    assert(not done:IsVisible() and cancel:IsVisible() and apply:IsVisible())
    fire(done, "OnClick")
    assert(model.canvasActive and route:IsDirty(), "a stale Done must never close an edited draft")
    click(env.StatsProLayoutEditorundo)
    assert(route:CustomName(primary) == nil and not route:IsDirty())
    local undo, redo = env.StatsProLayoutEditorundo, assert(env.StatsProLayoutEditorredo)
    assert(redo:IsVisible() and not undo:IsVisible())
    now = now + 1
    tap(a)
    click(env.StatsProHUDRename)
    directInput:SetText("ActiveText")
    click(redo)
    assert(not redo:IsEnabled() and not env.StatsProLayoutEditorreset:IsEnabled())
    assert(directInput:IsVisible() and route:CustomName(primary) == nil and not route:IsDirty())
    fire(directInput, "OnEscapePressed")
    assert(redo:IsEnabled() and env.StatsProLayoutEditorreset:IsEnabled())
    click(redo)
    assert(route:CustomName(primary) == "Power" and undo:IsVisible() and not redo:IsVisible())
    click(undo)
    do
        -- A context click must not start a drag or count as a double-click.
        point(a)
        fire(a, "OnMouseDown", "RightButton")
        fire(a, "OnMouseUp", "RightButton")
        local hide, move = assert(env.StatsProHUDHide), assert(env.StatsProHUDMove)
        assert(hide:IsVisible() and not move:IsVisible() and not a:GetScript("OnUpdate"))
        click(hide)
        assert(a.id == "showStamina" and not tools:IsVisible() and not redo:IsVisible())
        assert(not route:Get(primary) and db[primary] and undo:IsVisible())
        click(undo)
        assert(a.id == primary and not route:IsDirty())
        click(redo)
        assert(a.id == "showStamina" and not route:Get(primary) and not redo:IsVisible())
        click(cancel)
        assert(a.id == primary and not route:IsDirty() and not undo:IsVisible() and not redo:IsVisible())
    end
    local function clickCell(fraction, native)
        point(a)
        x = (frame:GetLeft() + a.w * fraction) * frame:GetEffectiveScale()
        now = now + .1
        fire(a, "OnMouseDown", "LeftButton")
        if native then fire(a, "OnDoubleClick", "LeftButton") end
        release(a)
    end
    now = now + 1
    clickCell(.01)
    assert(tools.key == "l")
    clickCell(.01, true)
    assert(tools:IsVisible() and tools.key == "l" and not directInput:IsVisible() and not route:IsDirty(),
        "a second click on the same on-screen label must not start a rename")
    do
        local grip = assert(env.StatsProHUDResize)
        assert(grip:IsVisible() and grip:GetWidth() >= 24 and grip:GetHeight() >= 24)
        local function resizeInput(event, button)
            fire(grip, event, button)
            for _, hook in ipairs(grip.hooks[event] or {}) do hook(grip, button) end
        end
        local function dragWidth(dx)
            resizeInput("OnMouseDown", "LeftButton")
            x = x + dx * frame:GetEffectiveScale() / 2
            fire(grip, "OnUpdate", 0.1)
            x = x + dx * frame:GetEffectiveScale() / 2
            resizeInput("OnMouseUp", "LeftButton")
            assert(not grip:GetScript("OnUpdate"))
        end
        local panel = model.screenPanels[1]
        local w = math.floor(panel.lastRenderedLabelW + 0.5)
        local function holdWidth(delta)
            resizeInput("OnMouseDown", "LeftButton")
            x = x + delta * frame:GetEffectiveScale()
            fire(grip, "OnUpdate", 0.1)
            assert(route:IsDirty() and panel.lastRenderedLabelW == w + delta)
        end
        local mouse, held = env.IsMouseButtonDown, true
        env.IsMouseButtonDown = function() return held end
        holdWidth(24)
        held = false
        fire(grip, "OnUpdate", 0.1)
        assert(not grip:GetScript("OnUpdate") and panel.lastRenderedLabelW == w and not route:IsDirty(),
            "a missed mouse release cancels the tentative column width")
        held = true
        holdWidth(24)
        env.__fireEvent("DISPLAY_SIZE_CHANGED")
        assert(not grip:GetScript("OnUpdate") and panel.lastRenderedLabelW == w and not undo:IsVisible(),
            "a viewport change cancels a held column width without creating an undo step")
        -- Activation can interrupt a drag before the user releases the mouse.
        -- Retire that grip immediately so it cannot change the next profile.
        holdWidth(28)
        env.IsMouseButtonDown = mouse
        addon.profileRuntime.activationCount = addon.profileRuntime.activationCount + 1
        model.RefreshPreview()
        assert(not route:IsDirty() and not redo:IsVisible() and not undo:IsVisible())
        assert(db.hudLayout == previousLayout and not grip:GetScript("OnUpdate"))
        now = now + 1
        clickCell(.01)
        dragWidth(32)
        assert(route:IsDirty() and panel.lastRenderedLabelW == w + 32 and db.hudLayout == previousLayout)
        click(undo)
        assert(not route:IsDirty(), "the entire resize is a single undo step")
        click(redo)
        assert(panel.lastRenderedLabelW == w + 32)
        resizeInput("OnMouseDown", "RightButton")
        assert(not route:IsDirty(), "right-click restores automatic width")
        now = now + 1
        clickCell(.99)
        dragWidth(900)
        assert(tools.key == "v" and panel.editPositions[primary].v.spec.width == model.maxColumnWidth)
        click(apply)
        local saved = model.Decode(db.hudLayout)
        assert(saved.widths.v == model.maxColumnWidth and saved.widths.l == 0)
        local spec = panel.editPositions[primary].v.spec
        local anchor, _, _, offset = panel.valueText:GetPoint()
        local actualLeft = anchor == "TOPLEFT" and offset
            or panel.lastFrameWidth + offset - (panel.lastValueWidth or 0)
        assert(spec.align == "LEFT" and math.abs(actualLeft - spec.x) < 0.1,
            "left-aligned text must follow the leading edge of a widened value slot")
        assert(not undo:IsVisible() and not redo:IsVisible())
        click(env.StatsProLayoutEditorreset)
        click(env.StatsProSettingsPrimary)
        click(apply)
        assert(not route:IsDirty() and (db.hudLayout or "") == (previousLayout or ""))
        previousLayout = db.hudLayout
        now = now + 1
        clickCell(.01)
    end
    clickCell(.99, true)
    assert(not directInput:IsVisible() and tools:IsVisible() and tools.key == "v")
    click(env.StatsProHUDColumn)
    assert(tools.key == "l")
    click(env.StatsProHUDColumn)
    click(env.StatsProHUDRight)
    local _, current = route:FlowRows()
    assert(current.valueAlign == "RIGHT" and route:IsDirty() and db.hudLayout == previousLayout)
    env.SlashCmdList.STATSPRO("edit ?")
    assert(model.canvasActive and route:IsDirty())
    click(env.StatsProCanvasBack)
    assert(not strip:IsVisible() and not tools:IsVisible() and ui.frame:IsShown() and route:IsDirty())
    assert(not done:IsVisible() and apply:IsVisible() and cancel:IsVisible())
    click(enter)
    click(cancel)
    assert(not route:IsDirty() and db.hudLayout == previousLayout)
    tap(a)
    click(env.StatsProHUDCenter)
    click(apply)
    assert(db.hudLayout and not route:IsDirty() and model.DecodePanels(db.hudLayout).align == "CENTER")
    tap(b)
    click(env.StatsProHUDRename)
    assert(directInput:IsVisible())
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not frame:IsVisible() and not tools:IsVisible() and not strip:IsVisible()
        and not directInput:IsVisible() and live:GetAlpha() == 0.83)
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe() and frame:IsVisible() and strip:IsVisible())
    strip:Hide()
    assert(not model.canvasActive and ui.frame:IsVisible())
    click(env.StatsProLayoutEditorreset)
    click(env.StatsProSettingsPrimary)
    click(apply)
    assert((db.hudLayout or "") == "" and not route:IsDirty())
    now = now + 1
    local function expectCaret(hit, edge)
        for _, line in ipairs(env.__frames) do
            if line:IsVisible() and line:GetFrameStrata() == "TOOLTIP" then
                local pointName, owner, anchor = line:GetPoint()
                if pointName == "CENTER" and owner == hit and anchor == edge then return end
            end
        end
        error("missing " .. edge .. " insertion line at " .. hit.id)
    end
    assert(a.id == primary and b.id == "showStamina")
    local before = db.hudLayout
    do
        assert(route:SetMany({ displayMode = "sectioned", showItemLevel = true, showDurability = true }))
        local c, d = env.StatsProHUDMainDraftEditRow3, env.StatsProHUDMainDraftEditRow4
        assert(c.id == "showItemLevel" and d.id == "showDurability")
        local dockLast = assert(env.StatsProPreviewMainEditRow4)
        start(dock)
        point(d, 0.1)
        fire(dock, "OnUpdate", 0.016)
        expectCaret(d, "BOTTOM")
        release(dock)
        assert(a.id == "showItemLevel" and b.id == "showDurability" and c.id == primary and d.id == "showStamina",
            "a drop inside the lower half of Gear moves the whole Character section to the end")
        start(dockLast)
        point(a, 0.9)
        fire(dockLast, "OnUpdate", 0.016)
        expectCaret(a, "TOP")
        release(dockLast)
        assert(a.id == primary and b.id == "showStamina" and c.id == "showItemLevel" and d.id == "showDurability",
            "a drop inside the upper half of Gear moves Character to the start")
        assert(route:Set("showRepairCost", true) and route:SetIncludeHidden(true))
        local boardRows = env.StatsProSplitBoardMain.rows
        assert(boardRows[5].id == "showRepairCost" and boardRows[5].block.placeholder)
        start(dock)
        point(dockLast, 0.9)
        fire(dock, "OnUpdate", 0.016)
        expectCaret(dockLast, "BOTTOM")
        release(dock)
        assert(a.id == "showItemLevel" and b.id == "showDurability" and c.id == primary,
            "the preview uses the last visible neighbor when a hidden row ends a section")
        assert(route:SetIncludeHidden(false))
        click(cancel)
        assert(not route:IsDirty() and db.hudLayout == before)
        assert(route:SetMany({ showItemLevel = true, showDurability = true }))
        start(dock)
        point(d, 0.1)
        fire(dock, "OnUpdate", 0.016)
        expectCaret(d, "TOP")
        release(dock)
        assert(a.id == "showStamina" and b.id == "showItemLevel" and c.id == primary and d.id == "showDurability",
            "Flat keeps individual insertion slots at the same pointer location")
        click(cancel)
    end
    start(dock)
    point(env.StatsProPreviewMainEditRow2, 0.9)
    fire(dock, "OnMouseUp", "RightButton")
    assert(not route:IsDirty() and dock:GetScript("OnUpdate"))
    release(dock)
    assert(a.id == "showStamina" and b.id == primary and route:IsDirty() and db.hudLayout == before)
    click(cancel)
    assert(a.id == primary and not route:IsDirty())
    start(dock)
    x, y = 1400, 20
    fire(dock, "OnUpdate", 0.016)
    release(dock)
    assert(not route:IsDirty() and not dock:GetScript("OnUpdate"))
    tap(dock)
    tap(dock)
    local input = assert(env.StatsProHUDName)
    assert(input:IsVisible())
    for _, specimen in ipairs({{"密", "Hans"}, {"속도", "Hangul"}, {"Мощь", "Cyrillic"}}) do
        input:SetText(specimen[1])
        fire(input, "OnTextChanged", true)
        assert(test.fontSupports(input:GetFont(), specimen[2]), "input font must cover " .. specimen[2])
        assert(input:GetText() == specimen[1] and input:IsVisible())
    end
    fire(input, "OnEnterPressed")
    assert(not input:IsVisible() and route:CustomName(primary) == "Мощь" and db.hudLayout == before)
    click(apply)
    assert(not route:IsDirty() and db.hudLayout ~= before and a.name == "Мощь")
    do
        local panel = model.screenPanels[1]
        local label = panel.cellRegions[1]
        assert(label:GetText():find("Мощь", 1, true) and test.fontSupports(label:GetFont(), "Cyrillic"))
        assert(test.fontSupports(env.StatsProSplitBoardMainRow1L.text:GetFont(), "Cyrillic"))
        assert(panel.ratingText:GetFont() == panel.appliedFont, "only the alias needs a compatible face")
    end
    local saved = db.hudLayout
    origin(ui.frame, 390, 930, 1)
    hostRight = 890
    env.UIParent:SetWidth(1280)
    origin(env.StatsProPreviewMain, 918, 940, 1)
    tap(dock)
    assert(tools:GetPoint() == "TOP" and tools:GetFrameLevel() > ui.frame:GetFrameLevel())
    do
        local lower, grip = env.StatsProPreviewMain, env.StatsProHUDResize
        origin(lower, 918, lower:GetHeight() + 10, 1)
        tools:Refresh(dock, "l")
        local toolPoint, _, _, _, toolY = tools:GetPoint()
        local gripPoint, _, _, _, gripY = grip:GetPoint()
        assert(toolPoint == "BOTTOM" and gripPoint == "BOTTOM" and toolY >= gripY + grip:GetHeight() + 2,
            "alignment buttons above a docked panel must clear the resize grip")
    end
    origin(ui.frame, 500, 930, 1)
    hostRight = 1120
    env.UIParent:SetWidth(1620)
    origin(env.StatsProPreviewMain, 1140, 940, 1)
    tap(dock)
    assert(input:IsVisible())
    fire(input, "OnEscapePressed")
    assert(not input:IsVisible() and not route:IsDirty())
    tap(dock)
    assert(route:Set(primary, false))
    fire(dock, "OnDoubleClick", "LeftButton")
    assert(a.id == "showStamina" and dock.id == a.id and not input:IsVisible(),
        "reused rows never inherit a double-click")
    click(cancel)
    click(env.StatsProLayoutMode3)
    local side = assert(env.StatsProHUDSideDraft)
    origin(side, 350, 900, 0.75)
    local target = assert(env.StatsProHUDSideDraftEditRow1)
    assert(side:IsVisible() and not target.id)
    do
        local source = env.StatsProDefensiveFrame
        local anchor, parent, relative, sx, sy = source:GetPoint()
        start(target)
        fire(target, "OnDragStart", "LeftButton")
        assert(source.moving and not live.moving, "the empty side panel has its own drag surface")
        source:ClearAllPoints()
        source:SetPoint(anchor, parent, relative, sx + 80, sy + 40)
        fire(target, "OnDragStop")
        release(target)
        assert(not source.moving and select(4, source:GetPoint()) == sx + 80 and select(5, source:GetPoint()) == sy + 40)
        click(undo)
        assert(side:IsVisible() and not target.id and route:Get("displayMode") == "split"
            and select(4, source:GetPoint()) == sx and select(5, source:GetPoint()) == sy,
            "undoing an empty panel move keeps the earlier Split edit")
    end
    do
        point(a)
        fire(a, "OnMouseDown", "RightButton")
        local move = assert(env.StatsProHUDMove)
        assert(move:IsVisible() and move:GetText() == "Side Panel")
        click(move)
        assert(target.id == primary and a.id == "showStamina")
        point(target)
        fire(target, "OnMouseDown", "RightButton")
        assert(move:IsVisible() and move:GetText() == "Main Panel")
        click(undo)
        assert(not target.id and a.id == primary)
        click(redo)
        assert(target.id == primary and a.id == "showStamina")
        click(undo)
        assert(not target.id and a.id == primary)
    end
    do
        assert(route:SetMany({ splitSectionHeaders = true, showItemLevel = true, showDurability = true,
            splitItemLevel = true, splitDurability = true }))
        local lastGear = assert(env.StatsProHUDSideDraftEditRow2)
        origin(env.StatsProPreviewSide, 1140, 800, 1)
        assert(target.id == "showItemLevel" and lastGear.id == "showDurability")
        start(dock)
        point(lastGear, 0.9)
        release(dock)
        local third = assert(env.StatsProHUDSideDraftEditRow3)
        assert(third.id == primary and a.id == "showStamina")
        start(dock)
        point(target, 0.9)
        fire(dock, "OnUpdate", 0.016)
        expectCaret(third, "TOP")
        release(dock)
        assert(target.id == "showItemLevel" and lastGear.id == "showDurability" and third.id == "showStamina"
            and env.StatsProHUDSideDraftEditRow4.id == primary,
            "a grouped transfer lands next to its existing section in the side panel")
        click(cancel)
        assert(route:SetMany({ displayMode = "split", splitSectionHeaders = true, showItemLevel = true,
            showDurability = true, splitItemLevel = false, splitDurability = true }))
        local item = assert(env.StatsProHUDMainDraftEditRow3)
        assert(item.id == "showItemLevel" and target.id == "showDurability")
        tap(a)
        env.IsControlKeyDown = function() return true end
        tap(item)
        env.IsControlKeyDown = nil
        assert(#route:SelectedIDs() == 2)
        assert(a.selection:IsShown() and item.selection:IsShown() and not tools:IsVisible())
        start(dock)
        point(target, 0.1)
        fire(dock, "OnUpdate", 0.016)
        expectCaret(target, "TOP")
        release(dock)
        assert(a.id == "showStamina" and target.id == primary and lastGear.id == "showItemLevel"
            and third.id == "showDurability", "mixed groups can move together")
        click(cancel)
        click(env.StatsProLayoutMode3)
        assert(side:IsVisible() and not target.id)
    end
    start(dock)
    point(target)
    fire(dock, "OnUpdate", 0.016)
    fire(dock, "OnDragStop")
    release(dock)
    assert(target.id == primary and a.id == "showStamina" and db.displayMode == "flat")
    click(apply)
    assert(db.displayMode == "split" and db.hudLayout ~= saved)
    do
        local sideDock = assert(env.StatsProPreviewSideEditRow1)
        assert(sideDock.id == primary and dock.id == "showStamina")
        tap(sideDock)
        start(sideDock)
        fire(sideDock, "OnDoubleClick", "LeftButton")
        release(sideDock)
        assert(input:IsVisible() and input:GetText() == "Мощь", "the side preview can rename its own row")
        fire(input, "OnEscapePressed")
        start(sideDock)
        point(dock, 0.1)
        fire(sideDock, "OnUpdate", 0.016)
        expectCaret(dock, "TOP")
        release(sideDock)
        assert(a.id == primary and b.id == "showStamina" and not target.id and route:IsDirty(),
            "dragging from the side preview can return a row to the main panel")
        click(cancel)
        assert(target.id == primary and a.id == "showStamina" and not route:IsDirty())
    end
    click(env.StatsProLayoutMode1)
    assert(not side:IsVisible() and env.StatsProDefensiveFrame:GetAlpha() == 0)
    assert(addon:RunUpdateStatsSafe() and env.StatsProDefensiveFrame:GetAlpha() == 0)
    click(cancel)
    assert(side:IsVisible() and target.id == primary)
    assert(route:Set("isVisible", false) and not frame:IsVisible() and live:GetAlpha() == 0)
    assert(route:Set("isLocked", true) and live:GetAlpha() == 0 and not live:IsMouseEnabled())
    assert(not env.StatsProDefensiveFrame:IsMouseEnabled())
    click(cancel)
    assert(route:Set("isLocked", true) and not frame:IsVisible() and live:GetAlpha() == 0.83)
    click(cancel)
    tap(dock)
    tap(dock)
    assert(input:IsVisible(), "combat must interrupt an active dock rename")
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not frame:IsVisible() and not side:IsVisible() and not input:IsVisible() and live:GetAlpha() == 0.83)
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe() and frame:IsVisible() and not model.previewErrors)
    start(dock)
    ui.switchToTab(3)
    release(dock)
    assert(not frame:IsVisible() and not dock:IsVisible() and live:GetAlpha() == 0.83 and not route:IsDirty())
    ui.switchToTab(2)
    local draw = model.DrawPreviewPanel
    model.DrawPreviewPanel = function(panel, ...)
        if panel.frame == side then error("simulated failed second projection") end
        return draw(panel, ...)
    end
    assert(addon:RunUpdateStatsSafe() and model.previewErrors == 1 and not frame:IsVisible()
        and live:GetAlpha() == 0.83 and env.StatsProDefensiveFrame:GetAlpha() == 1)
    model.DrawPreviewPanel = draw
    assert(addon:RunUpdateStatsSafe() and frame:IsVisible() and side:IsVisible())
    ui.frame:Hide()
    assert(live:GetAlpha() == 0.83 and not frame:IsVisible() and not dock:IsVisible())
    assert(live:IsMouseEnabled() and env.StatsProDefensiveFrame:IsMouseEnabled())
    env.SlashCmdList.STATSPRO("edit")
    assert(model.canvasActive and strip:IsVisible())
    env.SlashCmdList.STATSPRO("edit")
    assert(ui.frame:IsVisible() and not strip:IsVisible())
    addon.profileUI.OpenManager(true)
    addon.profileUI.HideManager()
    assert(addon.profileUI.ShowSelfTestExport("TEST", "TEST"))
    env.SlashCmdList.STATSPRO("edit")
    assert(not strip:IsVisible() and addon.profileUI.operationDialog:IsVisible())
    local function escapeReport()
        for _, name in pairs(env.UISpecialFrames) do
            local visible = env[name]
            if visible and visible:IsShown() then visible:Hide() end
        end
        env.__flushTimers(.1)
        assert(not addon.profileUI.operationDialog:IsShown(), "Escape closes only the report")
    end
    escapeReport()
    assert(ui.frame:IsVisible())
    click(enter)
    assert(route:Set("showStamina", false))
    assert(addon.profileUI.ShowSelfTestExport("TEST", "TEST"))
    env.SlashCmdList.STATSPRO("edit")
    assert(strip:IsVisible() and route:IsDirty())
    escapeReport()
    assert(strip:IsVisible() and route:IsDirty() and env.UISpecialFrames[#env.UISpecialFrames] == "StatsProCanvasBar")
    click(env.StatsProLayoutEditorreset)
    local reset = env.StatsProSettingsPrompt
    assert(reset:IsVisible() and addon.profileUI.ShowSelfTestExport("TEST", "TEST"))
    escapeReport()
    assert(reset:IsVisible() and env.UISpecialFrames[#env.UISpecialFrames] == "StatsProSettingsPrompt",
        "Escape returns to the reset prompt before the canvas")
    assert(addon.profileUI.ShowSelfTestExport("TEST", "TEST"))
    click(env.StatsProProfileOperationCancelButton)
    reset:Hide()
    click(env.StatsProCanvasBack)
    click(env.StatsProLayoutEditorreset)
    env.__flushTimers(.1)
    assert(reset:IsVisible() and reset:GetParent() == ui.frame)
    for _, name in ipairs(env.UISpecialFrames) do
        assert(name ~= "StatsProSettingsPrompt", "the canvas cannot reclaim Escape after the prompt changed owners")
    end
    reset:Hide()
    env.__flushTimers(.1)
    assert(ui.frame:IsVisible() and route:IsDirty() and env.UISpecialFrames[#env.UISpecialFrames] == "StatsProSettingsEscape")
    ui.frame:Hide()
    assert(addon.profileUI.ShowSelfTestExport("TEST", "TEST"))
    env.SlashCmdList.STATSPRO("edit")
    assert(not ui.frame:IsShown() and addon.profileUI.operationDialog:IsVisible())
    env.SlashCmdList.STATSPRO("setup")
    assert(not (env.StatsProQuickSetupWelcome and env.StatsProQuickSetupWelcome:IsShown()),
        "standalone report owns input until it closes")
end
-- A side panel can be an empty drop target for several different themes.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local model, db = addon.hudLayout, test.profileState().settings
    for id in pairs(model.ids) do db[id] = false end
    db.displayMode, db.splitCharacter, db.showStamina = "flat", false, true
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local ui, service = addon.settingsUI.context, addon.appearancePresets
    local function preview(id)
        ui.switchToTab(3)
        assert(service.StartPreview(id) and service.ApplyPreview())
        ui.switchToTab(2)
        click(env.StatsProLayoutMode3)
        local panel = model.screenPanels[2]
        assert(panel.frame:IsVisible() and panel.prompt:IsVisible() and not model.previewErrors)
        assert(panel.statsProSkinID == model.screenPanels[1].statsProSkinID,
            "empty drop target inherits the same theme as the populated panel")
        click(env.StatsProLayoutEditorcancel)
        return panel
    end
    local neon = preview("neon")
    assert(neon.statsProSkinID == "neon")
    click(env.StatsProLayoutMode3)
    click(env.StatsProSplitBoardMain.pool[1])
    assert(ui.layoutDraft:SetColor("showStamina", { r = .1, g = .12, b = .14 }))
    assert(not neon.statsProSkinID and not model.screenPanels[1].statsProSkinID)
    click(env.StatsProLayoutEditorundo)
    assert(neon.statsProSkinID == "neon" and model.screenPanels[1].statsProSkinID == "neon")
    click(env.StatsProLayoutEditorcancel)
    local classic = preview("classic")
    assert(not classic.statsProSkinID and classic.statsProSkinAlpha == 0)
    for _, stroke in ipairs(classic.statsProSkinLines) do assert(not stroke:IsShown()) end
end
-- The value colors belong to Appearance. History and reopening the window must
-- repaint the fixed wells even when All stats was never opened.
do
    local env, addon, test = fixtures.loadStatsPro("enUS")
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    ui.switchToTab(3)
    local saved = test.profileState().settings
    for _, key in ipairs({ "rating", "percentage" }) do
        local well = key == "rating" and env.StatsProRatingColor or env.StatsProPercentageColor
        assert(well:IsVisible())
        local original = saved.colors[key]
        local function expect(color)
            local actual = well.statsProColorWell.colorTexture
            assert(actual.r == color.r and actual.g == color.g and actual.b == color.b, "stale " .. key .. " well")
            assert(saved.colors[key] == original)
        end
        local chosen = { r = .26, g = .42, b = .55 }
        click(well)
        env.__setColorPickerRGB(chosen.r, chosen.g, chosen.b)
        env.ColorPickerFrame.swatchFunc()
        assert(addon:RunUpdateStatsSafe())
        expect(chosen)
        assert(env.ColorPickerFrame:IsShown() and not ui.layoutDraft:IsDirty())
        env.__acceptColorPicker()
        expect(chosen)
        click(env.StatsProLayoutEditorundo)
        expect(original)
        click(env.StatsProLayoutEditorredo)
        expect(chosen)
        click(env.StatsProLayoutEditorcancel)
        expect(original)
        ui.frame:Hide()
        addon:OpenConfigMenu()
        ui.switchToTab(3)
        expect(original)
    end
end

-- Context actions share the board's draft and must never commit a color when
-- the picker is cancelled, ownership changes, or the HUD update fails.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitStat = function() return 20, 42 end,
        foreverAPIs = { UnitStat = function() return 20, 42 end },
        getCombatRating = function() return 420 end,
        getHaste = function() return 12.5 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.displayMode, db.showStamina, db.matchValueColorToStat = "split", true, true
    db.showOffensive, db.showHaste, db.showRating, db.showPercentage = true, true, true, true
    db.hideZeroOffensive, db.splitCharacter, db.splitOffensive = false, false, false
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    ui.switchToTab(2)
    local route = ui.layoutDraft
    local function rowFor(id)
        for _, row in ipairs(env.StatsProSplitBoardMain.pool) do
            if row.rowID == id then return row end
        end
        error("Missing " .. id)
    end
    local stamina = rowFor("showStamina")
    local add = env.StatsProLayoutAdd
    local addWidth, addLabel = add:GetWidth(), add:GetText()
    click(stamina)
    assert(add:GetWidth() == addWidth and add:GetText() == addLabel and addLabel:find("Add stats", 1, true))
    local function chooseRule(value)
        local visibility = env.StatsProLayoutVisibility
        assert(visibility:IsVisible())
        click(visibility.statsProTrigger)
        local menu = addon.settingsUI.dropdownMenu
        assert(menu.openDropdown == visibility)
        for _, item in ipairs(menu.buttons) do
            if item:IsVisible() and item.info.value == value then
                click(item)
                assert(not menu.openDropdown)
                return
            end
        end
        error("Missing visibility option " .. value)
    end
    chooseRule("combat")
    assert(route:Rule("showStamina") == "combat")
    chooseRule("always")
    assert(not route:Rule("showStamina"))
    assert(not env.StatsProLayoutHideStat:IsVisible())
    chooseRule("hide")
    assert(not route:Get("showStamina") and db.showStamina)
    click(env.StatsProLayoutEditorundo)
    assert(route:Get("showStamina") and not route:IsDirty())
    click(stamina)
    assert(env.StatsProLayoutRename:GetText() == "Stamina")
    assert(env.StatsProLayoutAdd:GetWidth() == addWidth and env.StatsProLayoutAdd:GetText() == addLabel)
    local swatch = env.StatsProLayoutColor
    local undo, apply, cancel = env.StatsProLayoutEditorundo, env.StatsProLayoutEditorapply, env.StatsProLayoutEditorcancel
    assert(swatch:IsVisible() and swatch.statColor == "stamina")
    assert(not env.StatsProLayoutFormat or not env.StatsProLayoutFormat:IsVisible())
    local original = db.colors
    local function choose()
        click(swatch)
        assert(env.ColorPickerFrame:IsShown())
        env.__setColorPickerRGB(.2, .4, .6)
        env.ColorPickerFrame.swatchFunc()
    end
    choose()
    env.__cancelColorPicker()
    assert(not route:IsDirty() and original == db.colors)
    assert(swatch.statsProColorWell.colorTexture.r == route:Color("stamina").r)
    choose()
    env.ColorPickerFrame:Hide()
    assert(not route:IsDirty() and swatch.statsProColorWell.colorTexture.r == route:Color("stamina").r)
    if not forever then
        local haste = rowFor("showHaste")
        choose()
        click(haste)
        assert(not env.ColorPickerFrame:IsShown() and swatch.statColor == "haste")
        assert(swatch.statsProColorWell.colorTexture.r == route:Color("haste").r)
        click(env.StatsProLayoutRename)
        env.StatsProSplitName:SetText("Haste alias")
        click(stamina)
        assert(not env.StatsProSplitName:IsShown() and not route:CustomName("showHaste"))
    end
    choose()
    env.__acceptColorPicker()
    assert(route:IsDirty() and original == db.colors and route:Color("stamina").r == .2)
    assert(stamina.label:GetText():find("|cff336699", 1, true))
    choose()
    click(undo)
    assert(not env.ColorPickerFrame:IsShown())
    assert(not route:IsDirty() and original == db.colors)
    choose()
    env.__acceptColorPicker()
    click(cancel)
    assert(not route:IsDirty() and original == db.colors and not swatch:IsVisible())
    click(stamina)
    choose()
    env.__acceptColorPicker()
    click(env.StatsProLayoutRename)
    local edit = env.StatsProSplitName
    assert(edit:IsVisible())
    edit:SetText("Life#1")
    fire(edit, "OnEnterPressed")
    assert(route:CustomName("showStamina") == "Life#1")
    local update = addon.RunUpdateStatsSafe
    addon.RunUpdateStatsSafe = function() return false end
    click(apply)
    addon.RunUpdateStatsSafe = update
    assert(original == db.colors and route:IsDirty(), "failed Apply must restore exact colors table")
    click(apply)
    assert(db.colors.stamina.r == .2 and not route:IsDirty() and not undo:IsVisible())
    assert(addon.hudLayout.DecodePanels(db.hudLayout).names.showStamina == "Life#1")
    assert(not route:SetColor("showStamina", { r = 0/0, g = 0, b = 1 }))
    assert(not route:SetFormat("showStamina", "r"))
    if not forever then
        local haste = rowFor("showHaste")
        click(haste)
        local format = env.StatsProLayoutFormat
        assert(add:GetWidth() == addWidth and add:GetText() == addLabel)
        assert(format:IsVisible())
        click(format)
        assert(route:Format("showHaste") == "v" and haste.rating:GetText() == "" and haste.value:GetText():find("%%"))
        click(format)
        assert(route:Format("showHaste") == "r" and haste.value:GetText() == "" and not haste.rating:GetText():find("|||", 1, true))
        click(undo)
        click(apply)
        assert(addon.hudLayout.DecodePanels(db.hudLayout).formats.showHaste == "v")
        assert(route:Set("showPercentage", false))
        assert(not format:IsVisible() and haste.rating:GetText() ~= "" and haste.value:GetText() == "")
        click(cancel)
        assert(route:Format("showHaste") == "v" and haste.rating:GetText() == "")
        click(haste)
        click(format)
        click(format)
        assert(route:Format("showHaste") == nil and haste.rating:GetText():find("|||", 1, true))
        click(cancel)
    end
    click(rowFor("showStamina"))
    choose()
    addon.profileRuntime.activationCount = addon.profileRuntime.activationCount + 1
    env.__acceptColorPicker()
    assert(not route:IsDirty() and db.colors.stamina.r == .2)
end

-- Round-trip every mix of the three formats. A row override must not
-- eliminate a sibling's column or leave a trailing divider on a single value.
do
    local function percent() return 12.5 end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        getCombatRating = function() return 410 end, getHaste = percent, getCritChance = percent,
        getMasteryEffect = percent, getVersatilityBonus = percent, getLifesteal = percent,
        getAvoidance = percent, getUnitSpeed = function() return 7, 7 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local model, db = addon.hudLayout, test.profileState().settings
    local ids = { "showCrit", "showHaste", "showMastery", "showVersatility", "showLeech", "showAvoidance", "showSpeed" }
    db.showOffensive, db.showTertiary, db.showRating, db.showPercentage = true, true, true, true
    db.hideZeroTertiary, db.hideZeroOffensive = false, false
    for _, id in ipairs(ids) do db[id] = true end
    local modes = { "r", "v" } -- zero uses the global format
    for index = 0, 3 ^ #ids - 1 do
        local layout, n = model.Default(), index
        layout.formats = {}
        for _, id in ipairs(ids) do
            layout.formats[id] = modes[n % 3]
            n = math.floor(n / 3)
        end
        db.hudLayout = model.Encode(layout)
        test.cacheSettings()
        local found = 0
        for _, block in ipairs(test.buildRenderBlocks()) do
            for i, id in ipairs(block.layoutIDs or {}) do
                if model.IsRated(id) then
                    local rating, value, mode = block.ratings[i], block.values[i], layout.formats[id]
                    assert((rating == "") == (mode == "v") and (value == "") == (mode == "r"), id .. " format " .. index)
                    assert((rating:find("|||", 1, true) ~= nil) == (mode == nil))
                    found = found + 1
                end
            end
        end
        assert(found == #ids)
    end
end

-- A zero rating must not strand the format button or align an empty column.
for _, rating in ipairs({ 0, 420 }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        getCombatRating = function() return rating end, getHaste = function() return 12.5 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.displayMode, db.splitOffensive, db.hideZeroOffensive = "split", true, true
    db.splitTertiary, db.splitCharacter, db.splitDefensive = false, false, false
    db.splitItemLevel, db.splitDurability, db.splitRepairCost = false, false, false
    db.showOffensive, db.showHaste, db.showRating, db.showPercentage = true, true, true, true
    db.showCrit, db.showMastery, db.showVersatility = false, false, false
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    ui.switchToTab(2)
    local side, format = env.StatsProSplitBoardSide, env.StatsProLayoutFormat
    local row = side.pool[1]
    assert(row.rowID == "showHaste")
    click(row)
    click(format)
    click(format)
    assert(format:IsVisible() and ui.layoutDraft:Format("showHaste") == "r")
    assert(row.handles.r:IsShown() and not row.handles.v:IsShown())
    assert(env.StatsProLayoutEditoralignValueSideCenter:IsVisible() and env.StatsProLayoutEditoralignSideCenter:IsVisible())
    click(env.StatsProLayoutEditoralignValueSideCenter)
    assert(row.rating.justifyH == "CENTER")
    click(env.StatsProLayoutEditorapply)
    assert(addon:RunUpdateStatsSafe())
    assert(row.rowID == "showHaste" and row.handles.r:IsShown())
    click(row)
    click(format)
    assert(not ui.layoutDraft:Format("showHaste") and row.handles.v:IsShown())
end

-- Model per-line pixel rounding before converting measurements back to frame units.
local function roundMetrics(frame, regions, uiScale, lineHeight)
    local function rounded(units)
        local scale = uiScale * frame:GetScale()
        return math.floor(units * scale + 0.5) / scale
    end
    for _, region in ipairs(regions) do
        local width = region.GetUnboundedStringWidth
        function region:GetUnboundedStringWidth() return rounded(width(self)) end
        function region:GetStringHeight()
            local _, breaks = self:GetText():gsub("\n", "")
            return (breaks + 1) * rounded(lineHeight)
        end
    end
end

-- A protected first measurement reserves space for this render only.
for _, forever in ipairs({ false, true }) do
    local protected = {}
    local env, addon = fixtures.loadStatsPro("enUS", {
        forever = forever, issecretvalue = function(value) return value == protected end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local model = addon.hudLayout
    local panel = model.NewGridMeasurement(env.UIParent)
    panel.previewLayout, panel.appliedSize = model.Default(), 14
    local bucket = { labels = { "" }, ratings = { "" }, values = { "12" }, layoutIDs = { "showArmor" },
        repairStr = "", targetRows = {} }
    model.RenderFlow(panel, bucket)
    local value = panel.flowTiles[1].v
    local function measure(width)
        value.statsProWidthOverride = width
        model.RenderFlow(panel, bucket)
        return panel.frame:GetWidth()
    end
    local clean = measure(91)
    bucket.layoutIDs[1] = "showStamina"
    assert(measure(protected) > clean and measure(protected) > clean)
    assert(measure(91) == clean, "an estimated width must not become a measured digit reserve")
end

-- Icon spacing follows a font edit immediately, before the next character update.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitStat = function() return 20, 200 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, frame = test.profileState().settings, env.StatsProFrame
    local layout = addon.hudLayout.Default()
    layout.visuals = { showStamina = "icon" }
    db.showStamina, db.hudLayout = true, addon.hudLayout.Encode(layout)
    test.cacheSettings()
    addon:OpenConfigMenu()
    for mode = 1, 5 do
        click(env["StatsProLayoutMode" .. mode])
        if addon.settingsUI.context.layoutDraft:IsDirty() then click(env.StatsProLayoutEditorapply) end
        assert(addon:RunUpdateStatsSafe())
        for _, size in ipairs({ 32, 8, 14 }) do
            env.StatsProFontSlider:SetValue(size)
            local w, h = frame:GetWidth(), frame:GetHeight()
            assert(addon:RunUpdateStatsSafe())
            assert(frame:GetWidth() == w and frame:GetHeight() == h,
                db.displayMode .. " icon spacing must not jump after the font slider moves")
        end
    end
end

-- A dense, unchanged HUD must not oscillate between capped and requested scale.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = "HUNTER", classID = 3, specIndex = 1, specID = 253,
    })
    env.UIParent:SetSize(1074, 660)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, frame = test.profileState().settings, env.StatsProFrame
    db.scale, db.fontSize = 1.2, 14
    addon.profileRuntime.applyActiveSettings()
    local requested = frame:GetScale()
    assert(math.abs(requested - db.scale) < 0.000001)
    roundMetrics(frame, test.panelFontState().mainFontRegions, 1, 14)
    local function render(count)
        local labels = string.rep("Agility:\n", count - 1) .. "Durability:"
        local values = string.rep("190\n", count - 1) .. "86.7%"
        test.renderMainPanelForSmoke(labels, "", values, count, "23 25", "Repair:")
    end
    -- At 1.2 the rounded line is 17px. With repair, 38 rows straddle
    -- the viewport limit depending on which scale measured them.
    for _, count in ipairs({ 38, 42, 38, 12 }) do
        render(count)
        render(count)
        local w, h, scale = frame:GetWidth(), frame:GetHeight(), frame:GetScale()
        assert(h * scale <= 660.001 and db.scale == 1.2)
        if count == 42 then assert(scale < requested) end
        if count == 12 then assert(scale == requested) end
        for _ = 1, 5 do
            render(count)
            assert(frame:GetWidth() == w and frame:GetHeight() == h and frame:GetScale() == scale,
                "a fitted live HUD must not switch dimensions on every update")
        end
    end
end

-- Reproduce a full Quick Setup preview at fractional UI scale.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = "HUNTER", classID = 3, specIndex = 1, specID = 253, statsProDB = {},
        unitGUID = function() return "Player-Welcome-Presets" end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    env.SlashCmdList.STATSPRO("setup")
    local welcome = assert(env.StatsProQuickSetupWelcome)
    local sample = welcome.statsProView.sample
    local panel = sample.main
    local frame = panel.frame
    local bucket = {
        labels = { "Agility:", "Stamina:", "Ranged Crit:", "Ranged Hit:", "Ranged Haste:", "Ranged Attack Power:",
            "Mana Regen / 5 sec:", "Health Regen / 5 sec:", "Movement Speed:", "Armor:", "Dodge:", "Parry:", "iLvl:", "Durability:" },
        values = { "194", "272", "5.92%", "2.00%", "28.00%", "641", "93.51", "73.93", "100%", "2399", "6.99%", "9.00%", "54|54", "86.7%" },
        ratings = {}, layoutIDs = {}, targetRows = {}, repairLabelStr = "Repair:", repairStr = "21 91",
    }
    for i in ipairs(bucket.labels) do
        bucket.ratings[i], bucket.layoutIDs[i], bucket.targetRows[i] = "", "stat" .. i, false
    end
    roundMetrics(frame, panel:FontRegions(), 1.25, 13)
    local function refresh()
        welcome:RefreshSample(bucket, { labels = {} })
        assert(frame:IsVisible() and not sample.message:IsShown() and not addon.hudLayout.previewErrors)
    end
    local changed, setScale, clear = 0, frame.SetScale, frame.ClearAllPoints
    function frame:SetScale(value) changed = changed + 1; setScale(self, value) end
    function frame:ClearAllPoints() changed = changed + 1; clear(self) end
    local function steady()
        refresh()
        local w, h, scale = frame:GetWidth(), frame:GetHeight(), frame:GetScale()
        assert(w * scale <= sample.stage:GetWidth() and h * scale <= sample.stage:GetHeight())
        changed = 0
        for _ = 1, 7 do
            refresh()
            assert(frame:GetWidth() == w and frame:GetHeight() == h and frame:GetScale() == scale,
                "pixel rounding must not resize or rescale unchanged Quick Setup rows")
        end
        assert(changed == 0, "stable Quick Setup ticks must not reset scale or anchors")
        return w, h, scale
    end
    local width, h, scale = steady()
    local function fluctuates(column, text)
        local old = column[2]
        column[2] = "1234567890"
        refresh()
        local wide = frame:GetWidth()
        for _, value in ipairs({ "123456789", "1234567890", "123456789" }) do
            column[2] = value
            refresh()
            assert(text:GetText():find(value, 1, true) and frame:GetWidth() == wide,
                "a one-digit fluctuation must update the number without recentering Quick Setup")
        end
        column[2] = old
        refresh()
        assert(frame:GetWidth() < wide, "a large numeric change releases the reserved width")
    end
    fluctuates(bucket.values, panel.valueText)
    if not forever then fluctuates(bucket.ratings, panel.ratingText) end
    local probe = panel:ColumnProbe(panel.valueText)
    local bounded, natural = probe.GetStringWidth, probe.GetUnboundedStringWidth
    local oldValues = bucket.values
    bucket.values = {}
    for i in ipairs(bucket.labels) do bucket.values[i] = "100%" end
    refresh()
    local measuredWidth = frame:GetWidth()
    local function unavailable() error("transient measure failure") end
    probe.GetStringWidth, probe.GetUnboundedStringWidth = unavailable, unavailable
    refresh()
    probe.GetStringWidth, probe.GetUnboundedStringWidth = bounded, natural
    assert(frame:GetWidth() == measuredWidth, "one failed measurement must not resize a populated preview")
    bucket.values = oldValues
    refresh()
    local cost = bucket.repairStr
    bucket.repairStr = "1000 99 99"
    refresh()
    local repairWidth = frame:GetWidth()
    for _, price in ipairs({ "999 99 99", "1000 99 99", "999 99 99" }) do
        bucket.repairStr = price
        refresh()
        assert(panel.repairText:GetText() == price and frame:GetWidth() == repairWidth,
            "a one-digit repair price change must not shift the other rows")
    end
    bucket.repairStr = cost
    refresh()
    assert(frame:GetWidth() == width, "a much shorter repair amount releases the extra space")
    bucket.values[2], bucket.repairStr = "349", "26 95"
    refresh()
    assert(panel.valueText:GetText():find("349") and panel.repairText:GetText() == "26 95",
        "the live values and repair amount still refresh")
    test.profileState().settings.labelStyle = "hidden"
    test.cacheSettings()
    bucket.repairLabelStr = nil
    assert(steady() < width and panel.labelText:GetText() == "", "hidden labels must use the live numeric height")
    test.profileState().settings.labelStyle = "full"
    test.cacheSettings()
    bucket.repairLabelStr = "Repair:"
    for _ = 1, 5 do
        for _, column in ipairs({ bucket.labels, bucket.ratings, bucket.values, bucket.layoutIDs, bucket.targetRows }) do
            table.remove(column)
        end
    end
    refresh()
    assert(frame:GetHeight() < h and frame:GetScale() > scale and panel.labelText:GetText():find("Agility")
        and not panel.labelText:GetText():find("Durability"),
        "Quick Setup must refit when the visible rows change")
end

-- A dragged settings window can retain its old offset across a display change.
for _, forever in ipairs({ false, true }) do
    local env, addon = fixtures.loadStatsPro("enUS", { forever = forever })
    env.UIParent:SetSize(1117, 768)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local frame = env.StatsProConfigFrame
    local left, top = 239, 840
    function frame:GetLeft() return left end
    function frame:GetTop() return top end
    local function fit()
        assert(addon.settingsUI.ApplyFrameSize(addon))
        local point, parent, edge, dx, dy = frame:GetPoint()
        assert(point == "TOPLEFT" and edge == "TOPLEFT" and parent == env.UIParent)
        return dx, dy
    end
    frame.statsProMoving = true
    local original = frame:GetPoint()
    assert(addon.settingsUI.ApplyFrameSize(addon) and frame:GetPoint() == original)
    frame.statsProMoving = nil
    local x, y = fit()
    assert(x == left and y <= 0 and y > -32, "recover title without shifting the other axis")
    left, top = 912, 230
    x, y = fit()
    assert(x + frame:GetWidth() <= 1117 and frame:GetHeight() - y <= 768, "recover the window on both axes")
    left, top = 60, 700
    local lastX, lastY = fit()
    assert(lastX == x and lastY == y, "in-bounds frames keep their anchors")
end

for _, forever in ipairs({ false, true }) do
    for _, firstRun in ipairs({ false, true }) do
        local env, addon = fixtures.loadStatsPro("enUS", {
            forever = forever, statsProDB = {}, testWelcomeEnabled = firstRun, specIndex = 1, specID = 73,
            unitGUID = function() return "Player-Welcome-Presets" end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local command = env.SlashCmdList.STATSPRO
        if firstRun then env.__flushTimers(1) else command("setup") end
        local frame = assert(env.StatsProQuickSetupWelcome)
        assert(frame:IsVisible() and not addon.hudPresets.session)
        assert(not (env.StatsProConfigFrame and env.StatsProConfigFrame:IsVisible()))
        -- The welcome itself is not a draft. Recovery must remain available.
        for _, name in ipairs({ "reset", "wipe" }) do
            command(name)
            local runtime = name == "reset" and addon.resetRuntime or addon.wipeRuntime
            assert(runtime.pending and env.__lastStaticPopup.key == runtime.popupKey)
            env.__cancelStaticPopup()
            assert(not runtime.pending and frame:IsVisible())
        end
        local tank = frame.statsProView.buttons.tank
        assert(tank:IsVisible() and tank:IsEnabled())
        click(tank)
        local pending, saved = assert(addon.hudPresets.session), env.CopyTable(env.StatsProDB)
        assert(pending.presetID == "tank" and not pending.hover and not env.SwiftStatsDB)
        for _, name in ipairs({ "import", "reset", "wipe" }) do
            command(name)
            assert(frame:IsVisible() and addon.hudPresets.session == pending and not env.__lastStaticPopup,
                name .. " must preserve an explicit choice in standalone Quick Setup")
            assert(addon.presetRuntime.ValuesEqual(saved, env.StatsProDB))
        end
    end
end
-- A live refresh of a fully named layout must not serialize the same
-- snapshot separately for the dot, action bar, counter and Escape guard.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, model = test.profileState().settings, addon.hudLayout
    local layout = model.Default()
    layout.names = {}
    for i, id in ipairs(model.catalogIDs) do layout.names[id] = "Alias " .. i end
    local saved = model.Encode(layout)
    db.hudLayout = saved
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local route = addon.settingsUI.context.layoutDraft
    local encode, decode, writes, reads = model.Encode, model.DecodePanels, 0, 0
    model.Encode = function(...) writes = writes + 1; return encode(...) end
    model.DecodePanels = function(...) reads = reads + 1; return decode(...) end
    for _, pending in ipairs({ false, true }) do
        if pending then assert(route:Set("showStamina", not route:Get("showStamina"))) end
        writes, reads = 0, 0
        assert(addon:RunUpdateStatsSafe())
        assert(reads == 0 and writes <= 2, "redundant layout work on an unchanged reading")
        assert(route:HasPending() == pending and route:ChangeCount() == (pending and 1 or 0))
        assert(route:CustomName(model.catalogIDs[1]) == "Alias 1" and db.hudLayout == saved)
    end
    model.Encode, model.DecodePanels = encode, decode
    -- A genuine replacement, even on the same table, invalidates the draft.
    db.hudLayout = ""
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe() and not route:HasPending() and not route:CustomName(model.catalogIDs[1]))
    db.hudLayout = saved
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe() and route:CustomName(model.catalogIDs[1]) == "Alias 1")
end

print("Retail and Forever catalogue, visibility, wrapped rows, grid and HUD preview checks passed")
