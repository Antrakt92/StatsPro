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
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 20, 100 end
            if slot == 3 then return 80, 100 end
        end,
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
    if forever then
        db.showHealthRegen, db.showHealthRegenHP5 = false, false
        db.showManaRegen, db.showManaRegenMP5 = false, false
        db.showCastingManaRegen, db.showCastingManaRegenMP5 = false, false
    end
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
        local control = env["StatsProLayoutEditor" .. key]
        assert(control:IsVisible(), key .. " is hidden")
        fire(control, "OnClick")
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
    do
        local first = main.pool[1]
        local tools, scroll = env.StatsProLayoutRowTools, context.scrollFrame
        local function place(value)
            scroll:SetVerticalScroll(value)
            for _, callback in ipairs(scroll.hooks.OnVerticalScroll) do callback(scroll, value) end
        end
        place(84)
        assert(tools.offset == 79 and tools:IsVisible(), "row tools follow the board when the header is above the viewport")
        place(0)
        assert(tools.offset == 48, "the toolbar returns below the modes")
        fire(first, "OnEnter")
        assert(first.remove:IsVisible())
        fire(first.remove, "OnEnter")
        click(first.remove)
        fire(first.remove, "OnClick")
        order(main, stamina, level, gear)
        button("undo")
        order(main, primary, stamina, level, gear)
        fire(first.remove, "OnClick")
        order(main, primary, stamina, level, gear)
        fire(first, "OnLeave")
    end
    do
        -- Requesting a repair quote resamples equipment under the draft.
        -- Both the live HUD and the editor must keep their own projection.
        local function live()
            return test.panelFontState().mainFontRegions[3]:GetText()
        end
        local function enable(control)
            context.switchToTab(1)
            assert(control:IsVisible() and control:IsEnabled())
            control:SetChecked(true)
            fire(control, "OnClick", "LeftButton")
            assert(addon:RunUpdateStatsSafe())
        end
        assert(live():find("50.0%", 1, true))
        enable(env.StatsProWorstDurCheck)
        context.switchToTab(2)
        assert(main.pool[4].value:GetText():find("20.0%", 1, true), "the editor previews the worst slot before Apply")
        assert(live():find("50.0%", 1, true) and not db.useWorstDurability)
        enable(env.StatsProRepairCostCheck)
        assert(route:Get("showRepairCost") and not db.showRepairCost)
        button("cancel")
        assert(addon:RunUpdateStatsSafe())
        assert(not route:IsDirty() and not db.useWorstDurability and not db.showRepairCost)
        assert(live():find("50.0%", 1, true), "discarding the repair preview must preserve average durability")
        context.switchToTab(2)
        assert(main.pool[4].value:GetText():find("50.0%", 1, true))
    end
    if forever then
        -- Enable each rate pair from scratch. A second API read in one
        -- projection would mix two different samples in adjacent rows.
        local function checkPair(api, perSecond, perFive)
            local original, reads = env[api], 0
            env[api] = function() reads = reads + 1; return reads, 0 end
            assert(route:SetMany({showTertiary = true, [perSecond] = true, [perFive] = true}))
            local shown = {}
            for index, row in ipairs(main.rows) do shown[row.id] = main.pool[index].value:GetText() end
            assert(reads == 1, api .. " must be sampled once for a draft pair")
            assert(shown[perSecond]:find("1.00", 1, true) and shown[perFive]:find("5.00", 1, true))
            assert(not db[perSecond] and not db[perFive])
            button("cancel")
            env[api] = original
        end
        checkPair("GetHealthRegen", "showHealthRegen", "showHealthRegenHP5")
        checkPair("GetManaRegen", "showManaRegen", "showManaRegenMP5")
    end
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
    do
        -- A placement edit fixes the origin of just that panel, even when
        -- the same draft also zooms both panels.
        db.displayMode = "split"
        test.cacheSettings()
        assert(addon:RunUpdateStatsSafe() and route:Set("scale", 1.6))
        local row = main.pool[1]
        local cell = row.handles.v:IsShown() and row.handles.v or row.handles.r
        start(cell, cell.cellX, row.boardTop + 5)
        move(cell.cellX - 35, row.boardTop + 5)
        fire(cell, "OnDragStop")
        assert(env.StatsProHUDMainDraft:GetPoint() == "TOPLEFT"
            and env.StatsProHUDSideDraft:GetPoint() == env.StatsProDefensiveFrame:GetPoint())
        button("cancel")
    end
    -- Both panels can look identical whether or not they share geometry.
    -- Restoring an edit with unequal gaps must preserve that distinction.
    for _, independent in ipairs({ true, false }) do
        local saved = independent and ";" or nil
        db.displayMode, db.hudLayout = "split", saved
        test.cacheSettings()
        assert(addon:RunUpdateStatsSafe())
        local gap = env.StatsProLayoutEditorrowGap
        for _, action in ipairs({ "Undo", "Redo", "Rollback" }) do
            gap:SetValue(5)
            if action == "Undo" then
                gap:SetValue(6)
                button("undo")
            elseif action == "Redo" then
                button("undo")
                button("redo")
            else
                local cap = model.maxPanelBytes
                model.maxPanelBytes = #"R:5:6:"
                assert(not route:SetRule(stamina, "combat"))
                model.maxPanelBytes = cap
            end
            assert(gap:GetValue() == 5 and not route:Rule(stamina))
            gap:SetValue(0)
            assert(not route:IsDirty(), action .. " must preserve Split inheritance")
        end
        assert(route:Set("displayMode", "flat"))
        button("apply")
        assert(db.displayMode == "flat" and db.hudLayout == saved)
    end
    local first, second, third = main.pool[1], main.pool[2], main.pool[3]
    do
        -- Put a valid draft exactly at the byte limit with a Redo pending.
        -- Rejected edits must leave both the selected row and history intact.
        assert(route:SetRule(stamina, "combat"))
        assert(route:Set("displayMode", "split"))
        button("undo")
        fire(first, "OnClick")
        assert(route:Selected() == primary and route:Get("displayMode") == "flat")
        local cap = model.maxPanelBytes
        model.maxPanelBytes = #"R:0:6:!showStamina.combat"
        assert(not route:InsertStat("showRepairCost", { showRepairCost = true }, 1, stamina, true))
        assert(not route:Get("showRepairCost") and not db.showRepairCost)
        assert(route:Selected() == primary, "a rejected drop must not steal selection")
        assert(env.StatsProLayoutEditoralignValueCenter:IsVisible())
        button("alignValueCenter")
        assert(env.StatsProLayoutEditoralignValueCenter.statsProButtonRole == "quiet",
            "a rejected alignment must not change the numeric column")
        model.maxPanelBytes = cap
        button("redo")
        assert(route:Get("displayMode") == "split" and route:Rule(stamina) == "combat")
        button("undo")
        button("undo")
        assert(not route:IsDirty() and not env.StatsProLayoutEditorundo:IsVisible())
        button("redo")
        button("cancel")
    end
    do
        local gap = env.StatsProLayoutEditorcolumnGap
        for value = 7, 31 do gap:SetValue(value) end
        for expected = 30, 7, -1 do
            button("undo")
            assert(gap:GetValue() == expected)
        end
        assert(not env.StatsProLayoutEditorundo:IsVisible(), "only the latest 24 edits are retained")
        assert(route:Set("displayMode", "flat"), "a no-op must keep Redo available")
        button("redo")
        assert(gap:GetValue() == 8)
        gap:SetValue(12)
        assert(not env.StatsProLayoutEditorredo:IsVisible(), "a fresh edit must drop the old branch")
        button("cancel")
        assert(gap:GetValue() == 6 and not route:HasActions())
    end
    local function idle()
        assert(not board.IsDragging() and not board:GetScript("OnUpdate"))
        assert(not board.snapCell:IsShown() and not board.snapGuide:IsShown() and not board.snapEdge:IsShown())
        for _, panel in ipairs({ main, side }) do
            assert(not panel.dropRail:IsShown())
            for _, row in ipairs(panel.pool) do
                assert((row.renderShift or 0) == 0 and row:GetAlpha() == 1, "idle rows are back on the grid")
            end
        end
    end
    idle()
    -- The event may arrive one frame before InCombatLockdown changes.
    start(first, 5, 6)
    move(5, 88)
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    idle()
    fire(first, "OnDragStop")
    assert(not route:IsDirty())
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    fire(first, "OnClick")
    fire(env.StatsProLayoutRename, "OnClick")
    assert(env.StatsProSplitName:IsShown())
    env.StatsProSplitName:SetText("Interrupted")
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not env.StatsProSplitName:IsShown())
    fire(env.StatsProSplitName, "OnEnterPressed")
    assert(not route:IsDirty() and not route:Set("displayMode", "split"))
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    local spacing = env.StatsProLayoutEditorrowGap:GetParent()
    local _, _, _, _, boardTop = board:GetPoint()
    local _, _, _, _, toolsTop = env.StatsProLayoutEditoralignCenter:GetPoint()
    assert(toolsTop >= boardTop + env.StatsProLayoutEditoralignCenter:GetHeight())
    local function verifySpacing()
        local _, relative, anchor, _, pad = spacing:GetPoint()
        if relative == board then
            assert(anchor == "BOTTOMLEFT" and pad < 0, "wide lists keep spacing below the grid")
            assert(env.StatsProLayoutEditor:GetHeight() >= -boardTop + board:GetHeight() - pad + spacing:GetHeight())
        else
            local editor = env.StatsProLayoutEditor
            assert(relative == editor and anchor == "TOPRIGHT" and spacing:GetWidth() + board:GetWidth() < editor:GetWidth())
            assert(editor:GetHeight() >= -pad + math.max(board:GetHeight(), spacing:GetHeight()))
            local _, _, _, _, rowY = env.StatsProLayoutEditorrowGap:GetPoint()
            local _, _, _, _, columnY = env.StatsProLayoutEditorcolumnGap:GetPoint()
            assert(columnY + env.StatsProLayoutEditorrowGap:GetHeight() < rowY)
        end
    end
    verifySpacing()
    assert(route:Set("displayMode", "split"))
    verifySpacing()
    assert(not spacing.inRail and select(2, spacing:GetPoint()) == board)
    assert(route:SetMany({splitItemLevel = false, splitDurability = false}))
    assert(side.empty:GetText() == "Drop rows here", "an empty panel explains how to fill it")
    do
        -- Start by adjusting a number. Crossing into the other panel must
        -- transfer its row, without committing the temporary cell offset.
        local function number(row)
            return row.handles.v:IsShown() and row.handles.v or row.handles.r
        end
        local value = number(first)
        local px = value.cellX + 1
        start(value, px, 30)
        move(px - 10, 30)
        assert(board.snapCell:IsShown())
        move(side.x - 3, 30)
        assert(not side.dropRail:IsShown(), "the gutter is not a transfer target for a numeric drag")
        move(side.x + 12, 30)
        assert(side.dropRail:IsVisible() and not board.snapCell:IsShown(),
            "a horizontal drag over the other panel previews the whole row")
        fire(value, "OnDragStop")
        idle()
        order(side, primary)
        order(main, stamina, level, gear)
        local back = number(side.pool[1])
        assert(not back.box.dx, "dragging across panels does not store a numeric nudge")
        -- The reverse gesture can finish between two frames.
        x, y = side.x + back.cellX + 1, 400 - 30
        fire(back, "OnMouseDown", "LeftButton")
        x = main.x + 14
        fire(back, "OnMouseUp", "LeftButton")
        idle()
        order(main, primary, stamina, level, gear)
        order(side)
        button("undo")
        order(side, primary)
        button("undo")
        order(side)
        order(main, primary, stamina, level, gear)
    end
    assert(route:Set("splitItemLevel", true))
    assert(side.empty:GetText() == "", "the prompt clears as soon as the first row arrives")
    button("cancel")
    verifySpacing()
    do
        local preview = model.NewGridMeasurement(env.StatsProLayoutEditor, "StatsProLayoutStyleFixture")
        local current = test.panelFontState()
        local source = { appliedFont = current.mainAppliedFont, appliedSize = current.mainAppliedSize,
            appliedFontFlags = current.mainAppliedFontFlags }
        model.StyleMeasurement(preview, source)
        preview.cachedLabelH, preview.cachedRepairLabelW, preview.heightDirty = 11, 42, false
        model.StyleMeasurement(preview, source)
        assert(not preview.heightDirty and preview.cachedLabelH == 11 and preview.cachedRepairLabelW == 42)
        source.appliedSize = source.appliedSize + 1
        model.StyleMeasurement(preview, source)
        assert(preview.heightDirty and not preview.cachedLabelH and not preview.cachedRepairLabelW,
            "a font change invalidates both normal and repair measurements")
    end
    fire(first.handles.l, "OnEnter")
    assert(first.cellHint:IsShown() and select(2, first.cellHint:GetPoint()) == first.handles.l)
    fire(first, "OnUpdate", 0.016)
    assert(first.hover:GetAlpha() > 0 and first.hover:GetAlpha() < 1)
    fire(first.handles.l, "OnLeave")
    assert(not first.cellHint:IsShown(), "crossing the label edge removes its underline")
    fire(first, "OnEnter")
    fire(first, "OnUpdate", 1)
    assert(first.hover:GetAlpha() == 1 and not first:GetScript("OnUpdate"))
    fire(first, "OnLeave")
    fire(first, "OnUpdate", 1)
    assert(first.hover:GetAlpha() == 0 and not first:GetScript("OnUpdate"))
    do
        fire(second, "OnClick")
        local opacity = second.selection:GetAlpha()
        assert(opacity > 0 and opacity < 1 and second.indicator:GetHeight() < main.pitch - 2,
            "selection starts immediately, then settles")
        fire(second, "OnUpdate", 0.045)
        local halfway = second.selection:GetAlpha()
        assert(halfway > opacity and halfway < 1)
        assert(addon:RunUpdateStatsSafe() and second.selection:GetAlpha() == halfway)
        fire(second, "OnUpdate", 0.06)
        assert(second.selection:GetAlpha() == 1 and not second:GetScript("OnUpdate"))
        start(first, 5, 6)
        move(5, 43)
        fire(first, "OnDragStop")
        order(main, stamina, primary, level, gear)
        idle()
        local function offset(row) return select(5, row.label:GetPoint()) end
        local dy = offset(first)
        assert(dy < 0 and dy >= -3 and offset(second) > 0, "neighbors finish easing after an early release")
        assert(select(5, first.handles.l:GetPoint()) == 0, "the landed text never pulls its hit box")
        fire(first, "OnUpdate", 0.04)
        assert(offset(first) > dy and offset(first) < 0)
        start(first, 5, 6)
        assert(offset(first) == 0 and offset(second) == 0, "a second drag starts from a clean grid")
        board.CancelDrag()
        button("undo")
        order(main, primary, stamina, level, gear)
    end
    do
        -- Crossing the edge between two adjacent rows keeps the same insertion
        -- slot. Its animation must finish even while the cursor straddles it.
        start(first, 5, 6)
        for i = 1, 6 do move(5, main.pitch * 2 + (i % 2 == 0 and 1 or -1)) end
        assert(second.renderShift == -main.pitch, "crossing the same boundary cannot restart movement")
        local card = env.StatsProLayoutRowGhost
        assert(card.lift == 0 and select(5, card.background:GetPoint()) == 0)
        board.CancelDrag()
        idle()
        start(first.handles.l, 5, 6)
        move(5, 43)
        assert((second.renderShift or 0) < 0, "grabbing text and the row move neighbors on the first frame")
        assert(select(5, card:GetPoint()) == -main.pitch and card.lift < 0 and card.lift > -main.pitch,
            "the insertion rail snaps immediately while the card catches up")
        assert(select(2, card.labels.l:GetPoint()) == card.background and select(5, card.background:GetPoint()) == -card.lift)
        move(5, 5)
        assert(card.lift > 0 and select(5, card:GetPoint()) == 0, "retarget a moving card without overshooting")
        board.CancelDrag()
        idle()

        local toggle = env.StatsProReduceMotionCheck
        assert(toggle:IsVisible() and not toggle:GetChecked())
        toggle:SetChecked(true)
        fire(toggle, "OnClick")
        assert(not test.getBoolDB("reduceMotion") and route:IsDirty() and route:Get("reduceMotion"))
        button("apply")
        assert(test.getBoolDB("reduceMotion") and env.StatsProDB.account.reduceMotion == true)
        assert(not route:IsDirty() and db.reduceMotion == nil, "reduced motion saves to the account only")
        local tabs = env.StatsProConfigFrame.tabButtons
        fire(tabs[1], "OnClick")
        assert(tabs[1].statsProSelected and not tabs[1]:GetScript("OnUpdate"))
        fire(tabs[2], "OnClick")
        assert(tabs[2].statsProSelected and not tabs[2]:GetScript("OnUpdate"))
        fire(first.handles.l, "OnEnter")
        assert(first.hover:GetAlpha() == 1 and not first:GetScript("OnUpdate"))
        fire(first.handles.l, "OnLeave")
        assert(first.hover:GetAlpha() == 0 and not first:GetScript("OnUpdate"))
        start(first, 5, 6)
        move(5, 88)
        assert(second.renderShift == -main.pitch and third.renderShift == -main.pitch)
        assert(card.edge:IsShown() and card.lift == 0, "reduced motion preserves insertion cues")
        fire(first, "OnDragStop")
        idle()
        order(main, stamina, level, gear, primary)
        assert(not main.pool[4].landed and not main.pool[4]:GetScript("OnUpdate"))
        assert(main.pool[4].selection:GetAlpha() == 1 and select(5, first.label:GetPoint()) == 0)
        button("cancel")
        assert(toggle:GetChecked() and test.getBoolDB("reduceMotion"))
        toggle:SetChecked(false)
        fire(toggle, "OnClick")
        button("apply")
        assert(not test.getBoolDB("reduceMotion"))
        fire(first.handles.l, "OnEnter")
        combat = true
        fire(first, "OnUpdate", 0.016)
        assert(not first:GetScript("OnUpdate") and first.hover:GetAlpha() == 0 and not first.cellHint:IsShown())
        combat = false
        fire(first.handles.l, "OnEnter")
        fire(first, "OnUpdate", 0.1)
        assert(not first:GetScript("OnUpdate") and first.cellHint:IsShown())
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        assert(first.hover:GetAlpha() == 0 and not first.cellHint:IsShown(), "combat clears a settled hover")
        env.__fireEvent("PLAYER_REGEN_ENABLED")
    end
    do
        local function flick(frame, sx, sy, dx, dy)
            x, y = sx, 400 - sy
            fire(frame, "OnMouseDown", "LeftButton")
            x, y = sx + dx, 400 - sy - dy
            fire(frame, "OnMouseUp", "LeftButton")
        end
        for _, frame in ipairs({ first, first.handles.l }) do
            flick(frame, 5, 6, 0, 34)
            idle()
            order(main, stamina, primary, level, gear)
            if frame == first then fire(first, "OnClick") end
            assert(route:Selected() == primary, "a late click cannot select the row that replaced the source")
            assert(second.flash:GetAlpha() == 1 and not first.landed)
            fire(second, "OnUpdate", 0.1)
            assert(second.flash:GetAlpha() > 0 and second.flash:GetAlpha() < 1)
            fire(second, "OnUpdate", 0.2)
            assert(second.flash:GetAlpha() == 0 and not second:GetScript("OnUpdate"))
            button("undo")
            order(main, primary, stamina, level, gear)
        end
        local n = first.handles.v:IsShown() and first.handles.v or first.handles.r
        flick(n, n.cellX, 5, -12, 0)
        assert(route:IsDirty() and first.flash.allPointsTarget == n)
        fire(first, "OnUpdate", 0.4)
        button("undo")
        flick(first, 5, 6, -15, 5)
        idle()
        assert(not route:IsDirty() and not first.landed, "a cancelled drag cannot signal a drop")
        for _, frame in ipairs({first, first.handles.l, n}) do
            fire(frame, "OnMouseDown", "LeftButton")
            fire(frame, "OnDoubleClick", "LeftButton")
            idle()
            local edit = env.StatsProSplitName
            assert(edit:IsVisible() and edit.highlightedText == first.editName)
            local border = edit.surface.statsProBorders[1]
            local normal = border.colorTexture
            edit:SetText("|r")
            fire(edit, "OnEnterPressed")
            assert(edit:IsVisible() and border.colorTexture.g == addon.settingsDesign.Color("danger")[2])
            edit:SetText("Test")
            fire(edit, "OnTextChanged", true)
            assert(border.colorTexture.g == normal.g)
            fire(edit, "OnEscapePressed")
            assert(not edit:IsShown() and not route:IsDirty())
        end
    end
    button("alignCenter")
    assert(env.StatsProLayoutEditoralignCenter.statsProButtonRole == "choice")
    assert(env.StatsProLayoutEditoralignLeft.statsProButtonRole == "quiet")
    button("undo")
    local sparse = test.buildRenderBlocks()
    local character = sparse[1]
    for _, column in ipairs({ "layoutIDs", "labels", "ratings", "values" }) do character[column][2] = nil end
    -- A stat above the active input may disappear between keystrokes.
    -- The same ID now lives on another pooled row, even in a single panel.
    for _, toolbar in ipairs({ false, true }) do
        if toolbar then
            fire(main.pool[3], "OnClick", "LeftButton")
            fire(env.StatsProLayoutRename, "OnClick")
        else
            fire(main.pool[3], "OnDoubleClick", "LeftButton")
        end
        local edit = env.StatsProSplitName
        assert(edit:IsVisible() and edit:HasFocus())
        edit:SetText("Still typing")
        addon.hudLayout.RefreshPreview(sparse)
        order(main, primary, level, gear)
        assert(edit:IsVisible() and edit:HasFocus() and route:Selected() == level
            and edit:GetText() == "Still typing", "a live update must not cancel an in-progress rename")
        assert(edit.allPointsTarget == (toolbar and env.StatsProLayoutRename or main.pool[2]))
        assert(addon:RunUpdateStatsSafe())
        order(main, primary, stamina, level, gear)
        assert(edit.allPointsTarget == (toolbar and env.StatsProLayoutRename or main.pool[3]))
        assert(edit:HasFocus() and edit:GetText() == "Still typing")
        if toolbar then
            fire(edit, "OnEnterPressed")
            assert(not edit:IsShown() and main.pool[3].editName == "Still typing")
            button("undo")
            assert(main.pool[3].editName ~= "Still typing")
        else
            fire(edit, "OnEscapePressed")
        end
        assert(not edit:IsShown() and not route:IsDirty())
    end
    fire(second, "OnDoubleClick", "LeftButton")
    env.StatsProSplitName:SetText("Gone")
    addon.hudLayout.RefreshPreview(sparse)
    order(main, primary, level, gear)
    assert(not env.StatsProSplitName:IsShown(), "never rename a different stat in the same slot")
    fire(env.StatsProSplitName, "OnEnterPressed")
    assert(not route:IsDirty())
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
    assert(ghost.base:IsShown() and ghost.spine:IsShown())
    assert(third.renderShift < 0 and third.renderShift > third.previewShift, "neighbors slide toward the drop")
    local function anchored(row)
        local _, _, _, _, rowY = row:GetPoint()
        local _, _, _, _, hitY = row.handles.l:GetPoint()
        assert(math.abs(rowY + row.boardTop + row.renderShift) < 0.01 and rowY == hitY,
            "a moving hit target stays on its row")
    end
    anchored(third)
    local previousShift = third.renderShift
    assert(addon:RunUpdateStatsSafe())
    anchored(third)
    move(5, 6)
    assert(third.previewShift == 0 and third.renderShift > previousShift and third.renderShift < 0,
        "a reversed drag continues from the visible position")
    move(5, 87)
    fire(board, "OnUpdate", 0.25)
    assert(third.renderShift == third.previewShift)
    anchored(third)
    fire(first, "OnDragStop")
    idle()
    order(main, level, gear, primary, stamina)
    assert(main.pool[3].landed and main.pool[4].landed, "a section drop highlights all moved rows")
    button("undo")
    assert(not main.pool[3].landed and not main.pool[4].landed, "a recycled row cannot inherit a drop flash")
    order(main, primary, stamina, level, gear)
    button("cancel")

    local numeric = first.handles.v:IsShown() and first.handles.v or first.handles.r
    local origin = numeric.cellX
    click(numeric)
    assert(first.indicator:IsShown() and first.numericFocus:IsShown())
    assert(select(2, first.numericFocus:GetPoint()) == numeric, "the selected numeric column is identifiable")
    fire(first, "OnClick")
    assert(first.indicator:IsShown() and not first.numericFocus:IsShown())
    start(numeric, origin, 5)
    move(origin - 35, 5)
    local _, _, _, snap, dy = numeric.text:GetPoint()
    assert(snap < 0 and snap > -35 and dy == 0, "preview clamps against the adjacent stat name")
    local _, _, _, guideX = board.snapCell:GetPoint()
    assert(board.snapCell:IsShown() and board.snapGuide:IsShown() and board.snapEdge:IsShown()
        and math.abs(guideX - origin - snap) < 0.01,
        "the cell outline tracks the clamped value")
    local guides = board.snapCell:GetParent()
    assert(not guides:IsMouseEnabled() and guides:GetFrameLevel() > first:GetFrameLevel()
        and guides:GetWidth() == 1, "the guide clears row backdrops without becoming a hit target")
    move(-1, 5)
    assert(not board.snapCell:IsShown() and not board.snapGuide:IsShown())
    move(origin - 35, 5)
    fire(numeric, "OnDragStop")
    idle()
    assert(math.abs(origin + snap - numeric.cellX) < 0.01, "numeric preview matches the final cell")
    start(numeric, numeric.cellX + 1, 5)
    move(numeric.cellX + 10, 5)
    assert(board.snapCell:IsShown())
    combat = true
    move(numeric.cellX + 12, 5)
    fire(numeric, "OnDragStop")
    combat = false
    idle()
    assert(math.abs(origin + snap - numeric.cellX) < 0.01, "combat cannot leave a numeric edit in the draft")
    start(first, 5, 6)
    move(5, 89)
    assert(ghost:IsShown())
    move(5, board:GetHeight() + 38)
    assert(not ghost:IsShown(), "row previews do not cover the spacing controls below the board")
    move(5, 89)
    assert(ghost:IsShown())
    fire(board, "OnHide")
    assert(not ghost:IsShown())
    idle()
    order(main, primary, stamina, level, gear)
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

    do
        -- The editor still needs the name to select a row whose HUD visual
        -- hides it. Offer alignment only where there is text to align.
        local function selectLook(panel, i, id, visual)
            fire(panel.pool[i], "OnClick")
            assert(route:SetVisual(id, visual))
        end
        local function strips(showMain, showSide)
            assert(env.StatsProLayoutEditoralignLeft:IsVisible() == showMain)
            assert(env.StatsProLayoutEditoralignValueLeft:IsVisible())
            if showSide ~= nil then
                assert(env.StatsProLayoutEditoralignSideLeft:IsVisible() == showSide)
                assert(env.StatsProLayoutEditoralignValueSideLeft:IsVisible())
            end
        end
        selectLook(main, 1, primary, "number")
        selectLook(main, 2, stamina, "number")
        strips(true)
        assert(route:Set("displayMode", "split"))
        strips(false, true)
        selectLook(side, 1, level, "icon")
        selectLook(side, 2, gear, "icon")
        strips(false, false)
        assert(route:Set("splitSectionHeaders", true))
        strips(true, true)
        assert(route:Set("labelStyle", "short"))
        strips(false, false)
        assert(route:Set("displayMode", "flat"))
        strips(false)
        selectLook(main, 1, primary, "card")
        strips(true)
        button("cancel")
    end
    do
        assert(route:Set("labelStyle", "hidden"))
        local function check(panel, suffix)
            local function control(name) return env["StatsProLayoutEditoralign" .. name] end
            assert(not control(suffix .. "Left"):IsVisible() and not control(suffix .. "Center"):IsVisible(),
                "hidden HUD labels must not offer an ineffective alignment control")
            local row = panel.pool[1]
            assert(row.handles.l:IsVisible() and not row.handles.l.box, "editor names remain available")
            assert(row.handles.l.cellX + row.handles.l:GetWidth() <= row.handles.v.cellX)
            for _, direction in ipairs({ "Left", "Center", "Right" }) do
                local b = control("Value" .. suffix .. direction)
                local x = select(4, b:GetPoint())
                assert(b:IsVisible() and x >= panel.x and x + b:GetWidth() <= panel.x + panel.width,
                    "numeric alignment should be directly available over its own panel")
            end
        end
        check(main, "")
        assert(first.editName == (forever and "Strength" or "Intellect"))
        assert(first.handles.l:GetWidth() >= first.label:GetUnboundedStringWidth())
        assert(route:Set("displayMode", "split"))
        check(main, "")
        check(side, "Side")
        button("alignValueCenter")
        button("alignValueSideRight")
        assert(first.value.justifyH == "CENTER" and side.pool[1].value.justifyH == "RIGHT")
        check(main, "")
        check(side, "Side")
        button("cancel")
    end
    assert(route:Set("labelStyle", "hidden"))
    start(first.handles.l, 8, 8)
    move(9, 86)
    fire(first.handles.l, "OnDragStop")
    order(main, stamina, level, gear, primary)
    button("cancel")
    order(main, primary, stamina, level, gear)

    if not forever then
        local quote = env.C_TooltipInfo.GetInventoryItem
        env.C_TooltipInfo.GetInventoryItem = function() return { repairCost = 1234 } end
        addon.durabilityRuntime.MarkDirty()
        assert(route:SetMany({ showRating = true, showPercentage = false, labelStyle = "hidden",
            showItemLevel = false, showDurability = false, showRepairCost = true }))
        assert(addon:RunUpdateStatsSafe())
        order(main, primary, stamina, "showRepairCost")
        local repair = main.pool[3]
        assert(repair.value:GetText():find("coin:", 1, true) and board.NumericColumn(1) == "r")
        click(repair.handles.l)
        assert(board.NumericColumn(1) == "r", "selecting Repair must not redirect alignment away from ratings")
        click(repair.handles.v)
        assert(board.NumericColumn(1) == "r", "selecting coins must not create another numeric column")
        button("alignValueCenter")
        assert(first.rating.justifyH == "CENTER" and repair.value.justifyH == "RIGHT")
        button("cancel")
        env.C_TooltipInfo.GetInventoryItem = quote
        addon.durabilityRuntime.MarkDirty()
        assert(addon:RunUpdateStatsSafe())
        click(first.handles.l)

        assert(route:SetMany({ showRating = true, showPercentage = false }))
        assert(env.StatsProLayoutEditoralignValueCenter:IsVisible())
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
    assert(env.StatsProLayoutHideStat:IsVisible() and not env.StatsProLayoutVisibility:IsVisible())
    assert(env.StatsProLayoutStyle:IsVisible() and not env.StatsProLayoutRename:IsVisible())
    assert(fire(env.StatsProLayoutHideStat, "OnClick"))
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
    assert(main.dropRail:IsVisible() and not side.dropRail:IsShown())
    move(side.x + 10, 26)
    assert(not main.dropRail:IsShown() and side.dropRail:IsVisible(), "the destination header follows a transfer")
    assert(side.pool[1]:GetAlpha() == 0 and side.pool[2]:GetAlpha() == 0,
        "the overflowing drop preview does not extend into settings below")
    move(side.x + 10, 65)
    local _, _, _, _, tail = ghost:GetPoint()
    assert(tail == -side.pool[1].boardTop, "the preview keeps a bottom drop in view")
    move(side.x + 10, 26)
    fire(second, "OnDragStop")
    idle()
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

    assert(route:SetMany({ displayMode = "split", splitSectionHeaders = true, splitItemLevel = false }))
    assert(route:InsertStat(stamina, { showStamina = true }, 2, gear, false))
    order(main, primary, level)
    order(side, stamina, gear)
    fire(first, "OnClick")
    ctrl = true
    fire(second, "OnClick")
    ctrl = false
    local hit = { id = stamina, zone = { side = 2 } }
    for _, below in ipairs({ false, true }) do
        local targetID, snapped = board.ScreenTarget(hit, below, primary, { [primary] = true, [level] = true }, 1)
        assert(targetID == stamina and snapped == below, "the grabbed row keeps its own insertion edge")
    end
    start(first, 5, 29)
    move(side.x + 10, 26)
    fire(first, "OnDragStop")
    order(main)
    order(side, primary, stamina, level, gear)
    button("cancel")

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

    -- OnValueChanged can outlive the draft that received MouseDown. A late
    -- value must not become a fresh edit or write through to saved settings.
    local function checkInterruptedSlider(knob, firstValue, lateValue, key)
        local original = knob:GetValue()
        local function mouse(event)
            if not key then return fire(knob, event, "LeftButton") end
            for _, hook in ipairs(knob.hooks[event]) do hook(knob, "LeftButton") end
        end
        local function startGesture()
            mouse("OnMouseDown")
            knob:SetValue(firstValue)
            assert(route:IsDirty())
        end
        startGesture()
        addon.profileRuntime.activationCount = addon.profileRuntime.activationCount + 1
        assert(addon:RunUpdateStatsSafe() and not route:HasActions())
        knob:SetValue(lateValue)
        mouse("OnMouseUp")
        assert(not route:HasActions() and knob:GetValue() == original, "a held slider cannot edit the next profile")

        startGesture()
        addon.profileRuntime.activationCount = addon.profileRuntime.activationCount + 1
        knob:SetValue(lateValue)
        knob:SetValue(firstValue)
        assert(not route:HasActions() and knob:GetValue() == original, "a slider can detect a stale draft mid-drag")
        -- A fresh press also recovers if the previous release was lost.
        startGesture()
        knob:SetValue(lateValue)
        mouse("OnMouseUp")
        button("undo")
        assert(not route:IsDirty() and knob:GetValue() == original)

        startGesture()
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        knob:SetValue(lateValue)
        mouse("OnMouseUp")
        assert(math.abs(knob:GetValue() - firstValue) < 1e-6, "cancel ends the gesture at the last accepted value")
        button("undo")
        combat = true
        mouse("OnMouseDown")
        combat = false
        knob:SetValue(lateValue)
        mouse("OnMouseUp")
        assert(not route:IsDirty() and knob:GetValue() == original, "a rejected press cannot resume outside combat")

        startGesture()
        context.frame:Hide()
        knob:SetValue(lateValue)
        mouse("OnMouseUp")
        if key then assert(test.getDB(key) == original, "hidden sliders must not write through to saved settings") end
        context.frame:Show()
        context.switchToTab(2)
        assert(not route:HasActions() and knob:GetValue() == original)
    end

    checkInterruptedSlider(env.StatsProLayoutEditorrowGap, 5, 6)
    checkInterruptedSlider(env.StatsProScaleSlider, 1.5, 1.7, "scale")
    checkInterruptedSlider(env.StatsProRefreshSlider, .7, .8, "updateInterval")

    local scale = env.StatsProScaleSlider
    for _, hook in ipairs(scale.hooks.OnMouseDown) do hook(scale, "LeftButton") end
    for step = 11, 16 do scale:SetValue(step / 10) end
    for _, hook in ipairs(scale.hooks.OnMouseUp) do hook(scale, "LeftButton") end
    assert(route:Get("scale") > 1.59 and db.scale == 1)
    button("undo")
    assert(route:Get("scale") == 1 and not route:IsDirty(), "one Undo reverses a whole scale gesture")

    local interval = env.StatsProRefreshSlider
    local startInterval = route:Get("updateInterval")
    local lock = route:Get("isLocked")
    assert(route:Set("isLocked", not lock))
    for _, direction in ipairs({ 1, -1 }) do
        for _, hook in ipairs(interval.hooks.OnMouseDown or {}) do hook(interval, "LeftButton") end
        for notch = 0, 18 do interval:SetValue(.1 + .05 * (direction == 1 and notch or 18 - notch)) end
        for _, hook in ipairs(interval.hooks.OnMouseUp or {}) do hook(interval, "LeftButton") end
    end
    assert(math.abs(route:Get("updateInterval") - .1) < 1e-6 and route:Get("scale") == 1)
    button("undo")
    assert(route:Get("updateInterval") == 1, "Undo reverses a refresh rate drag in one step")
    button("undo")
    assert(route:Get("updateInterval") == startInterval and route:Get("isLocked") ~= lock)
    button("undo")
    assert(not route:IsDirty(), "slider movement must not evict prior edits")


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
    assert(not second.landed, "a rejected edit cannot signal a successful Apply")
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
    idle()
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
    fire(second, "OnClick")
    assert(route:SetMany({ showDurability = true, scale = 1.5 }))
    button("apply")
    assert(db.scale == 1.5 and db.showDurability and not route:IsDirty())
    assert(second.landed and not first.landed, "Apply confirms the selected row")
    fire(second, "OnUpdate", 0.3)
    assert(not second.landed and not second:GetScript("OnUpdate"))
    assert(route:SetRule(stamina, "combat"))
    assert(route:Set("displayMode", "split"))
    button("apply")
    local applied, secondary = addon.hudLayout.DecodePanels(db.hudLayout)
    assert(applied.rules[stamina] == "combat" and not secondary.rules)
    order(main, primary, stamina)
    assert(addon:RunUpdateStatsSafe())
    order(main, primary, stamina)
    if not forever then
        assert(route:SetMany({ showRating = true, showPercentage = false }))
        button("apply")
        assert(first.handles.r:IsShown())
        click(first.handles.r)
        assert(route:Set("showPercentage", true))
        assert(first.handles.v:IsShown() and not first.handles.r:IsShown())
        button("alignValueCenter")
        assert(first.value.justifyH == "CENTER", "retired rating selection cannot override the visible draft value")
        assert(env.StatsProLayoutEditoralignValueSideCenter:IsVisible())
        button("alignValueSideCenter")
        assert(side.pool[1].value.justifyH == "CENTER", "the side toolbar follows the visible draft before Apply")
        button("apply")
        assert(first.value.justifyH == "CENTER" and side.pool[1].value.justifyH == "CENTER")
        assert(route:SetMany({ showRating = false, showPercentage = false }))
        assert(env.StatsProLayoutEditoralignValueCenter:IsVisible())
        button("alignValueRight")
        assert(first.rating.justifyH == "RIGHT", "values still align with both secondary columns disabled")
        button("cancel")
    end
    do
        local function anchorFrame(frame, left, top)
            frame.GetTop = function() return top end
            frame.GetLeft = function() return left end
            frame.GetEffectiveScale = function() return 1 end
        end
        anchorFrame(env.UIParent, 0, 1000)
        env.UIParent:SetSize(1620, 1000)
        anchorFrame(env.StatsProConfigFrame, 500, 930)
        env.StatsProConfigFrame.GetRight = function() return 1120 end
        assert(route:SetRule(stamina, nil))
        local function point(cell, fraction)
            local f = cell:GetParent()
            x = f:GetLeft() + cell.x + fraction * cell.w
            y = f:GetTop() - cell.y - fraction * cell.h
        end
        for _, mode in ipairs({ "flat", "grid" }) do
            -- Keep both columns within the dock's legibility threshold.
            assert(route:SetMany({ displayMode = mode, isVisible = true, isLocked = false,
                labelStyle = "short", showItemLevel = false }))
            anchorFrame(env.StatsProHUDMainDraft, 25, 830)
            anchorFrame(env.StatsProPreviewMain, 1140, 940)
            for _, key in ipairs({ "StatsProHUDMainDraft", "StatsProPreviewMain" }) do
                -- Sort from the editor preview. Either representation can
                -- still show where an incoming row would be inserted.
                local a, b = env.StatsProPreviewMainEditRow1, env[key .. "EditRow2"]
                local function trackToEnd()
                    assert(a:IsVisible() and b:IsVisible())
                    point(a, 0.5)
                    fire(a, "OnMouseDown", "LeftButton")
                    point(b, 0.9)
                    fire(a, "OnUpdate", 0.016)
                    for _, cue in ipairs(env.__frames) do
                        if cue.ends and cue:IsVisible() and select(2, cue:GetPoint()) == b then return cue end
                    end
                    error("missing animated insertion cue at " .. key)
                end
                local caret = trackToEnd()
                assert(not caret:IsMouseEnabled() and select(3, caret:GetPoint()) == (mode == "flat" and "BOTTOM" or "RIGHT"))
                local size = caret.ends[1]:GetWidth()
                assert(size == caret.ends[2]:GetWidth() and size > 5)
                fire(a, "OnUpdate", 0.12)
                assert(caret.ends[1]:GetWidth() == 5 and caret.ends[2]:GetWidth() == 5)
                local c = env[key .. "EditRow3"]
                assert(c:IsVisible())
                point(c, 0.1)
                fire(a, "OnUpdate", 0.016)
                assert(select(2, caret:GetPoint()) == c and caret.ends[1]:GetWidth() == 5,
                    "crossing the same insertion slot must not pulse twice")
                x, y = 1600, 20
                fire(a, "OnMouseUp", "LeftButton")
                assert(not caret:IsVisible() and not a:GetScript("OnUpdate"))
                local toggle = env.StatsProReduceMotionCheck
                toggle:SetChecked(true)
                fire(toggle, "OnClick")
                fire(env.StatsProLayoutEditorapply, "OnClick")
                assert(trackToEnd() == caret and caret.ends[1]:GetWidth() == 5, "reduced motion keeps the full static cue")
                env.__fireEvent("PLAYER_REGEN_DISABLED")
                assert(not caret:IsVisible() and not a:GetScript("OnUpdate"))
                env.__fireEvent("PLAYER_REGEN_ENABLED")
                toggle:SetChecked(false)
                fire(toggle, "OnClick")
                fire(env.StatsProLayoutEditorapply, "OnClick")
            end
        end
    end
end
-- Control text uses a different font from the in-game HUD. Give the
-- board realistic ink widths (the fixture normally counts color escapes).
do
    local game, product = fixtures.loadStatsPro("enUS", {
        unitGUID = function() return "Player-1" end, specIndex = 3, specID = 64,
    })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    product:OpenConfigMenu()
    local route = product.settingsUI.context.layoutDraft
    local panel = game.StatsProSplitBoardMain
    local labels = { showCrit = 29, showHaste = 44, showMastery = 54, showVersatility = 33 }
    for _, row in ipairs(panel.pool) do
        row.label.statsProWidthOverride = assert(labels[row.rowID])
        row.rating.statsProWidthOverride = 36
        row.value.statsProWidthOverride = 40
    end
    for _, mode in ipairs({ "sectioned", "flat", "horizontal", "grid" }) do
        assert(route:Set("displayMode", mode))
        assert(product:RunUpdateStatsSafe())
        for _, row in ipairs(panel.pool) do
            for key, cell in pairs(row.handles) do
                assert(cell:IsVisible() and cell:GetWidth() >= cell.text:GetUnboundedStringWidth(),
                    mode .. " clips the " .. key .. " cell of " .. row.rowID .. " despite available room")
            end
        end
    end
end
print("Retail and Forever HUD board selection, drag preview, catalog and draft checks passed")
