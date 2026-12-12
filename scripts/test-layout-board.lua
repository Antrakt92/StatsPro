local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
for _, forever in ipairs({ false, true }) do
    local x, y, combat, ctrl, shift = 0, 0, false, false, false
    local function stat(_, id) return 20, 20 + id end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        specIndex = 3, getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        getCursorPosition = function() return x, y end,
        inCombatLockdown = function() return combat end,
        getAverageItemLevel = function() return 30, 28 end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
    })
    env.IsControlKeyDown = function() return ctrl end
    env.IsShiftKeyDown = function() return shift end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    local primary = forever and "showStrength" or "showMainStat"
    db.displayMode, db.labelStyle, db.showStamina, db.showItemLevel = "flat", "full", true, true
    db.showOffensive, db.showDefensive, db.showTertiary = false, false, false
    db.showRepairCost, db.showDurability, db[primary] = false, true, true
    db.showAgility, db.showIntellect, db.showSpirit = false, false, false
    db.splitCharacter, db.splitItemLevel, db.splitDurability = false, true, true
    db.scale = 1
    test.cacheSettings()
    addon.itemLevelRuntime.MarkDirty()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local context = addon.settingsUI.context
    context.switchToTab(2)
    local route, board = context.layoutDraft, env.StatsProSplitBoard
    local main, side = env.StatsProSplitBoardMain, env.StatsProSplitBoardSide
    local scrollTest = false
    board.GetTop = function() return 400 + (scrollTest and context.scrollFrame:GetVerticalScroll() or 0) end
    board.GetLeft, board.GetEffectiveScale = function() return 0 end, function() return 1 end
    context.scrollFrame.GetTop = function() return 400 end
    context.scrollFrame.GetHeight = function() return scrollTest and 250 or 400 end
    local function fire(frame, script, ...)
        return assert(frame:GetScript(script))(frame, ...)
    end
    local function button(key)
        fire(env["StatsProLayoutEditor" .. key], "OnClick")
    end
    local function click(frame)
        fire(frame, "OnMouseDown", "LeftButton")
        fire(frame, "OnMouseUp", "LeftButton")
    end
    local function start(frame, px, py)
        x, y = px, 400 - py
        fire(frame, "OnMouseDown", "LeftButton")
        fire(frame, "OnDragStart")
    end
    local function move(px, py)
        x, y = px, 400 - py
        fire(board, "OnUpdate", 0.016)
    end
    local function order(panel, ...)
        local expected = { ... }
        assert(#expected == #panel.rows, "wrong panel size: " .. #panel.rows .. ", expected " .. #expected)
        for i, id in ipairs(expected) do
            assert(panel.rows[i].id == id, "wrong row " .. i .. ": " .. panel.rows[i].id .. ", expected " .. id)
        end
    end
    local stamina, level, gear = "showStamina", "showItemLevel", "showDurability"
    order(main, primary, stamina, level, gear)
    -- Saved setups use the profile transfer codec. Main-only row metadata
    -- must not create an independent side layout when a setup is applied.
    local model = addon.hudLayout
    for _, text in ipairs({
        "R:0:6:!showStamina.combat",
        "R:2:6:^showStamina.Healthy",
        "C:2:8:showStamina@CR|showStamina.l.4.0g!showStamina.combat^showStamina.HP!",
        "R:2:6:!showStamina.combat;R:2:6:",
        "R:0:6:^showStamina.HP;",
        "R:0:6:~showStamina;",
    }) do
        local code = assert(addon.profileTransfer.Serialize("Setup", { hudLayout = text }, { layout = true }))
        local parsed = assert(addon.profileTransfer.Parse(code))
        assert(parsed.values.hudLayout == text, "setup changed panel inheritance: " .. parsed.values.hudLayout)
    end
    local shared, different = model.DecodePanels("R:0:6:!showStamina.combat")
    different.order = { stamina }
    assert(model.EncodePanels(shared, different, false) == "R:0:6:!showStamina.combat;R:0:6:showStamina")
    assert(route:SetRule(stamina, "combat"))
    assert(route:Set("displayMode", "split"))
    assert(route:Set("displayMode", "flat"))
    env.StatsProLayoutEditorrowGap:SetValue(8)
    assert(route:Set("displayMode", "split"))
    assert(main.pitch == side.pitch, "returning to Split reuses the changed main spacing when only rules differed")
    button("cancel")
    local first, second, third = main.pool[1], main.pool[2], main.pool[3]
    local sparse = test.buildRenderBlocks()
    local character = sparse[1]
    for _, column in ipairs({ "layoutIDs", "labels", "ratings", "values" }) do character[column][2] = nil end
    addon.hudLayout.RefreshPreview(sparse)
    order(main, primary, level, gear)
    assert(not route:IncludeHidden() and route:SetIncludeHidden(true))
    order(main, primary, stamina, level, gear)
    assert(main.rows[2].block.placeholder and second.value:GetText():find("—", 1, true))
    assert(not route:IsDirty() and not character.layoutIDs[2], "placeholders are editor-only")
    start(second, 5, 28)
    move(5, 88)
    fire(second, "OnDragStop")
    order(main, primary, level, gear, stamina)
    assert(route:SetIncludeHidden(false))
    order(main, primary, level, gear)
    assert(addon:RunUpdateStatsSafe())
    order(main, primary, level, gear, stamina)
    assert(not main.rows[4].block.placeholder)
    button("undo")
    assert(not route:IsDirty())
    order(main, primary, stamina, level, gear)
    assert(route:Set("displayMode", "sectioned"))
    start(first, 5, 6)
    move(5, 87)
    local ghost = env.StatsProLayoutRowGhost
    assert(ghost.edge:IsShown() and first:GetAlpha() == 0 and second:GetAlpha() == 0)
    local _, _, _, _, groupTop = ghost:GetPoint()
    assert(groupTop == -third.boardTop and third.previewShift == -2 * main.pitch)
    fire(first, "OnDragStop")
    order(main, level, gear, primary, stamina)
    button("undo")
    order(main, primary, stamina, level, gear)
    button("cancel")

    local numeric = first.handles.v:IsShown() and first.handles.v or first.handles.r
    local origin = numeric.cellX
    start(numeric, origin, 5)
    move(origin - 35, 5)
    local _, _, _, snap, dy = numeric.text:GetPoint()
    assert(snap < 0 and snap > -35 and dy == 0, "preview clamps against the adjacent stat name")
    fire(numeric, "OnDragStop")
    assert(math.abs(origin + snap - numeric.cellX) < 0.01, "numeric preview matches the final cell")
    for _, mode in ipairs({ "horizontal", "grid" }) do
        assert(route:Set("displayMode", mode))
        assert(not numeric.box.dx, "flow measurement ignores stored cell offsets")
        start(numeric, numeric.cellX + 1, 5)
        move(numeric.cellX - 10, 5)
        move(numeric.cellX - 10, 85)
        fire(numeric, "OnDragStop")
        order(main, stamina, level, gear, primary)
        button("undo")
        order(main, primary, stamina, level, gear)
        button("undo")
        assert(numeric.box.dx, "leaving flow restores the saved offset")
    end
    button("undo")

    assert(route:Set("labelStyle", "hidden"))
    start(first.handles.l, 8, 8)
    move(9, 86)
    fire(first.handles.l, "OnDragStop")
    order(main, stamina, level, gear, primary)
    button("cancel")
    order(main, primary, stamina, level, gear)

    if not forever then
        assert(route:SetMany({ showRating = true, showPercentage = false }))
        button("alignValueCenter")
        assert(first.rating.justifyH == "CENTER", "numeric alignment follows the rating-only draft")
        assert(route:SetMany({ showRating = false, showPercentage = true }))
        button("alignValueRight")
        assert(first.value.justifyH == "RIGHT", "numeric alignment follows the percentage-only draft")
        button("cancel")
    end

    fire(first, "OnClick")
    ctrl = true
    click(third.handles.l)
    ctrl = false
    assert(addon:RunUpdateStatsSafe())
    assert(first.selection:IsShown() and not second.selection:IsShown() and third.selection:IsShown())
    assert(table.concat(route:SelectedIDs(), ",") == primary .. "," .. level)
    start(first, 5, 6)
    move(5, 89)
    assert(first:GetAlpha() == 0 and third:GetAlpha() == 0 and second.previewShift == -main.pitch)
    fire(first, "OnDragStop")
    order(main, stamina, gear, primary, level)
    assert(route:HideSelection())
    order(main, stamina, gear)
    assert(not route:Selected() and #route:SelectedIDs() == 0)
    button("undo")
    order(main, stamina, gear, primary, level)
    button("undo")
    order(main, primary, stamina, level, gear)
    assert(route:Set("displayMode", "split"))
    order(main, primary, stamina)
    order(side, level, gear)
    fire(first, "OnClick")
    shift = true
    assert(addon:RunUpdateStatsSafe())
    fire(second, "OnClick")
    shift = false
    start(second, 5, 53)
    move(side.x + 10, 26)
    assert(side.pool[1]:GetAlpha() == 0 and side.pool[2]:GetAlpha() == 0,
        "the overflowing drop preview does not extend into settings below")
    move(side.x + 10, 65)
    local _, _, _, _, tail = ghost:GetPoint()
    assert(tail == -side.pool[1].boardTop, "the preview keeps a bottom drop in view")
    move(side.x + 10, 26)
    fire(second, "OnDragStop")
    order(main)
    order(side, primary, stamina, level, gear)
    assert(route:CategoryState("splitCharacter") == true)
    assert(route:Set("splitCharacter", false), "clearing an assignment works even when the default is already false")
    order(main, primary, stamina)
    order(side, level, gear)
    start(first, 5, 29)
    move(side.x + 10, 26)
    fire(first, "OnDragStop")
    assert(route:CategoryState("splitCharacter") == "mixed")
    order(main, stamina)
    order(side, primary, level, gear)
    button("cancel")
    assert(not route:IsDirty() and db.displayMode == "flat")

    assert(route:SetMany({ displayMode = "split", [stamina] = false, scale = 1.7 }))
    assert(not route:SetMany({ showStamina = true, unknownSetting = 1 }))
    assert(route:Get(stamina) == false and db.showStamina and db.scale == 1)
    order(main, primary)
    x, y = side.x + 8, 400 - 44
    local panel, target, after = route:CatalogTarget(0, stamina)
    assert(panel == 2 and target == level and after == true)
    assert(route:InsertStat(stamina, { showStamina = true }, panel, target, after))
    order(side, level, stamina, gear)
    assert(route:AssignedSide(stamina) and route:Selected() == stamina)
    button("undo")
    order(side, level, gear)
    button("cancel")
    order(main, primary, stamina, level, gear)
    assert(db.scale == 1 and route:Get("scale") == 1)
    assert(not route:Set("displayMode", "unavailable") and not route:Set("labelStyle", "typo"))
    assert(not route:Set("scale", 0 / 0) and not route:IsDirty())

    local outer = context.scrollFrame
    local limit = outer.GetVerticalScrollRange
    local fields = { showOffensive = true, showDefensive = true, showTertiary = true }
    for id in pairs(addon.hudLayout.ids) do fields[id] = true end
    assert(route:SetMany(fields) and route:SetIncludeHidden(true))
    assert(#main.rows == #addon.hudLayout.catalogIDs)
    scrollTest = true
    outer.GetVerticalScrollRange = function() return math.max(0, board:GetHeight() - 250) end
    outer:SetVerticalScroll(0)
    start(first, 5, 5)
    move(5, 10)
    local _, _, _, _, home = ghost:GetPoint()
    assert(home == 0, "a drop on the original row stays snapped to that row")
    for _ = 1, 400 do move(5, 245) end
    assert(outer:GetVerticalScroll() == outer:GetVerticalScrollRange())
    fire(first, "OnDragStop")
    assert(main.rows[#main.rows].id == primary, "dragging to the edge reaches the last row")
    button("undo")
    assert(main.rows[1].id == primary)
    outer:SetVerticalScroll(0)
    scrollTest, outer.GetVerticalScrollRange = false, limit
    button("cancel")
    assert(route:SetIncludeHidden(false))
    order(main, primary, stamina, level, gear)

    local scale = env.StatsProScaleSlider
    for _, hook in ipairs(scale.hooks.OnMouseDown) do hook(scale, "LeftButton") end
    for step = 11, 16 do scale:SetValue(step / 10) end
    for _, hook in ipairs(scale.hooks.OnMouseUp) do hook(scale, "LeftButton") end
    assert(route:Get("scale") > 1.59 and db.scale == 1)
    button("undo")
    assert(route:Get("scale") == 1 and not route:IsDirty(), "one Undo reverses a whole scale gesture")

    fire(second, "OnClick")
    assert(not route:SetRule(stamina, "bogus"))
    assert(route:SetRule(stamina, "combat"))
    assert(route:Rule(stamina) == "combat" and route:Selected() == stamina)
    assert(route:Set("displayMode", "split"))
    order(main, primary, stamina)
    assert(route:SetRule(stamina, "form3"))
    assert(route:Rule(stamina) == "form3")
    button("undo")
    assert(route:Rule(stamina) == "combat")
    local savedLayout, savedMode = db.hudLayout, db.displayMode
    local refresh = addon.RunUpdateStatsSafe
    assert(route:SetMany({ scale = 1.5, showDurability = false }))
    addon.RunUpdateStatsSafe = function() error("simulated render failure") end
    button("apply")
    addon.RunUpdateStatsSafe = refresh
    assert(db.hudLayout == savedLayout and db.displayMode == savedMode and db.showDurability and db.scale == 1)
    assert(route:IsDirty() and route:Rule(stamina) == "combat" and route:Get("scale") == 1.5)
    button("cancel")
    assert(not route:IsDirty() and not route:Rule(stamina))

    start(first, 5, 6)
    move(5, 89)
    assert(board.IsDragging())
    addon.profileRuntime.activationCount = addon.profileRuntime.activationCount + 1
    assert(addon:RunUpdateStatsSafe())
    fire(first, "OnDragStop")
    assert(not board.IsDragging() and not route:IsDirty(), "a stale drag cannot alter a switched profile")
    order(main, primary, stamina, level, gear)

    assert(route:Set("scale", 1.7))
    db.showDurability = false
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    order(main, primary, stamina, level)
    assert(math.abs(route:Get("scale") - 1.7) < 0.001 and route:Get(gear) == false)
    button("undo")
    assert(route:Get(gear) == false and not route:IsDirty())
    combat = true
    assert(not route:InsertStat(gear, { showDurability = true }, 1))
    combat = false
    assert(route:SetMany({ showDurability = true, scale = 1.5 }))
    button("apply")
    assert(db.scale == 1.5 and db.showDurability and not route:IsDirty())
    assert(route:SetRule(stamina, "combat"))
    assert(route:Set("displayMode", "split"))
    button("apply")
    local applied, secondary = addon.hudLayout.DecodePanels(db.hudLayout)
    assert(applied.rules[stamina] == "combat" and not secondary.rules)
    order(main, primary, stamina)
    assert(addon:RunUpdateStatsSafe())
    order(main, primary, stamina)
end
print("Retail and Forever HUD board selection, drag preview, catalog and draft checks passed")
