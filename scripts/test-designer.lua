local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function fire(button, event, ...)
    return assert(button:GetScript(event))(button, ...)
end
local function click(button)
    assert(button:IsVisible() and button:IsEnabled(), button:GetName())
    fire(button, "OnClick", "LeftButton")
end
local function hold(button, event, key)
    fire(button, event, key or "LeftButton")
    for _, hook in ipairs(button.hooks[event] or {}) do hook(button, key or "LeftButton") end
end
local function origin(frame, x, y)
    frame.GetLeft = function() return x end
    frame.GetTop = function() return y end
    frame.GetBottom = function() return y - frame:GetHeight() end
    frame.GetEffectiveScale = function() return 1 end
end

for _, forever in ipairs({ false, true }) do
    local combat = false
    local function stat(_, index) return 20, 20 + index end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat, GetMeleeHaste = function() return 7 end },
        specIndex = 3, getSpecializationInfo = function() return 64, "Frost", "", 0, "DAMAGER", 4 end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
        getAverageItemLevel = function() return 30, 28 end,
        inCombatLockdown = function() return combat end,
    })
    local ctrl = false
    env.IsControlKeyDown = function() return ctrl end
    origin(env.UIParent, 0, 1000)
    env.UIParent:SetSize(1620, 1000)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, model = test.profileState().settings, addon.hudLayout
    local primary = forever and "showStrength" or "showMainStat"
    local key = model.statColors[primary]
    for id in pairs(model.ids) do db[id] = false end
    db.displayMode, db.labelStyle, db.showStamina, db[primary] = "split", "full", true, true
    db.isVisible, db.isLocked, db.splitCharacter = true, false, false
    db.showDurability, db.showItemLevel, db.splitItemLevel, db.splitDurability = true, true, true, false
    db.showRating, db.showPercentage = true, true
    local function decode(extra)
        return model.DecodePanels("R:0:6:" .. extra)
    end
    for _, bad in ipairs({ "?showStamina.bad", "?showStamina.goal", "?showStamina.goal$showStamina.0",
        "?showStamina.goal$showStamina.012", "?showStamina.bar$showStamina.1234567890", "?showStamina.card$showStamina.4",
        "?showStamina.bar,showStamina.bar", "?showRepairCost.bar", "?showBroken.bar", "*showStamina.200",
        "*showStamina.112", "*showStamina.001", "*showStamina.311,", "*showStamina.xyz", ";L:0:6:?showStamina.card" }) do
        assert(not decode(bad), bad)
    end
    local main, side = assert(decode("!showStamina.rest?showStamina.goal$showStamina.1234*showStamina.351^showStamina.A?!$*"))
    assert(main.goals.showStamina == 12.34 and main.styles.showStamina.border)
    assert(main.styles.showStamina.scale == 125 and main.styles.showStamina.opacity == 100)
    assert(not side.styles and not side.goals and not side.visuals and main.names.showStamina == "A?!$*")
    local transfer = addon.profileTransfer
    local sections, info = { layout = true }, { hudLayout = model.EncodePanels(main, side) }
    assert(transfer.Parse(assert(transfer.Serialize("Design", info, sections))))
    local layout = model.Default()
    layout.cells.showStamina = { l = { x = -4, y = 0, grid = true } }
    db.hudLayout = model.Encode(layout)
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local ui = addon.settingsUI.context
    assert(ui.frame.activeTabIndex == 2, "settings open directly on the HUD editor")
    local route = ui.layoutDraft
    local function rowFor(id)
        for _, row in ipairs(env.StatsProSplitBoardMain.pool) do
            if row.rowID == id then return row end
        end
        error("Missing " .. id)
    end
    local apply, undo, redo = env.StatsProLayoutEditorapply, env.StatsProLayoutEditorundo, env.StatsProLayoutEditorredo
    click(rowFor("showStamina"))
    click(env.StatsProLayoutStyle)
    local menu, input = env.StatsProRowStyles, env.StatsProRowTarget
    assert(menu:IsVisible() and input:GetText() == "100")
    click(env.StatsProRowStyle2)
    assert(not input:IsVisible() and not menu.targetLabel:IsVisible() and not env.StatsProRowConfirm:IsVisible(),
        "a plain number never asks for a target")
    local compact = menu:GetHeight()
    click(env.StatsProRowStyle4)
    assert(input:IsVisible() and env.StatsProRowConfirm:IsVisible() and menu:GetHeight() > compact)
    input:SetFocus()
    assert(input.highlightedText == "100", "typing a new goal replaces the displayed default")
    assert(menu.targetLabel:GetText() == "Target")
    assert(not route:SetVisual("showStamina", "goal", math.huge))
    assert(not route:SetVisual("showStamina", "bar", 0/0))
    assert(not route:SetVisual("showStamina", "bar", 1.234))
    assert(not route:SetVisual("showStamina", "card", 12))
    assert(not route:SetVisual(primary, "card"))
    assert(not route:SetVisual("showStamina", "bogus"))
    input:SetText("0")
    click(env.StatsProRowStyle4)
    assert(route:Visual("showStamina") == "goal" and route:Goal("showStamina") == 100,
        "an invalid target never replaces the last valid value")
    input:SetText("78,25")
    click(env.StatsProRowStyle8)
    assert(route:Visual("showStamina") == "ring" and route:Goal("showStamina") == 78.25)
    click(env.StatsProRowBorder)
    click(env.StatsProRowSize)
    click(env.StatsProRowOpacity)
    local spec = route:Style("showStamina")
    assert(spec.border and spec.scale == 125 and spec.opacity == 0)
    click(env.StatsProRowAlign)
    assert(not menu:IsVisible())
    assert(route:SetColor("showStamina", { r = .11, g = .22, b = .33 }))
    click(env.StatsProLayoutStyle)
    click(env.StatsProRowCopy)
    click(rowFor(primary))
    assert(route:CycleLook("scale"))
    ctrl = true
    click(rowFor("showDurability"))
    ctrl = false
    assert(#route:SelectedIDs() == 2)
    click(env.StatsProLayoutStyle)
    assert(not env.StatsProRowCopy:IsEnabled())
    -- One click sets a single size even if the group starts out mixed.
    click(env.StatsProRowSize)
    assert(route:Style(primary).scale == route:Style("showDurability").scale, "mixed group must converge")
    click(undo)
    click(undo)
    click(env.StatsProLayoutStyle)
    assert(menu.targetLabel:GetText() == "Target", "mixed units must not claim a percentage for every target")
    click(env.StatsProRowPaste)
    assert(not menu:IsVisible() and route:Visual(primary) == "ring" and route:Goal("showDurability") == 78.25)
    if key then assert(route:Color(key).r == .11) end
    click(undo)
    assert(not route:Visual(primary) and not route:Style("showDurability") and not route:Goal(primary))
    click(redo)
    click(apply)
    local saved = assert(model.DecodePanels(db.hudLayout))
    assert(saved.styles[primary].scale == 125 and saved.goals.showDurability == 78.25 and not saved.cells.showStamina)
    click(rowFor("showStamina"))
    click(env.StatsProLayoutStyle)
    click(rowFor(primary))
    assert(not menu:IsVisible())
    click(env.StatsProLayoutStyle)
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not route:PasteStyle() and not route:SetVisual(primary, "icon") and not route:IsDirty())
    assert(not menu:IsVisible())
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    click(rowFor(primary))
    ctrl = true
    click(rowFor("showStamina"))
    ctrl = false
    click(env.StatsProEditHUD)
    click(env.StatsProCanvasStyle)
    click(env.StatsProRowStyle7)
    assert(addon:RunUpdateStatsSafe() and menu:IsVisible(), "refresh cannot close a multi-selection")
    assert(route:Visual(primary) == "icon" and route:Visual("showStamina") == "icon")
    click(undo)
    assert(not route:IsDirty() and not menu:IsShown())
    local mirror = env.StatsProCanvasMirror
    assert(mirror:IsVisible())
    origin(env.StatsProHUDMainDraft, 400, 700)
    origin(env.StatsProHUDSideDraft, 900, 600)
    origin(env.StatsProFrame, 400, 700)
    origin(env.StatsProDefensiveFrame, 900, 600)
    local previous, oldY, fixed = db.defensive_xOfs, db.defensive_yOfs, db.xOfs
    local function checkMirror(x, y, pending)
        local _, _, _, px, py = env.StatsProDefensiveFrame:GetPoint()
        assert(px == x and py == y and route:IsDirty() == pending, "mirror tracks the draft")
        assert(db.defensive_xOfs == previous and db.defensive_yOfs == oldY, "mirror is pending until Apply")
        assert(db.xOfs == fixed and select(4, env.StatsProFrame:GetPoint()) == fixed, "mirror leaves main in place")
    end
    -- A resize is one gesture in the shared history. It must not move either
    -- saved anchor or make an interrupted drag persist.
    do
        assert(addon:RunUpdateStatsSafe())
        local x, y = 500, 300
        env.GetCursorPosition = function() return x, y end
        local keyDown = true
        env.IsMouseButtonDown = function() return keyDown end
        local function start(grip)
            assert(grip and grip:IsVisible(), "Edit HUD exposes the edge controls")
            assert(grip:GetWidth() >= 24 and grip:GetHeight() >= 24, "the full handle area is draggable")
            fire(grip, "OnMouseDown", "LeftButton")
            assert(grip:GetScript("OnUpdate"))
        end
        local scale = route:Get("scale")
        local grip = env.StatsProHUDMainDraftResizeCorner
        local previousRoot = env.CopyTable(env.StatsProDB)
        start(grip)
        x, y = x + grip.sx * 25, y - grip.sy * 14
        fire(grip, "OnUpdate", .03)
        assert(route:Get("scale") > scale and route.sizeCaption:find("%%"))
        x, y = x + grip.sx * 2500, y - grip.sy * 2500
        fire(grip, "OnMouseUp", "LeftButton")
        assert(route:Get("scale") == 2 and not route.sizeCaption and not grip:GetScript("OnUpdate"))
        assert(addon.presetRuntime.ValuesEqual(env.StatsProDB, previousRoot))
        click(undo)
        assert(not route:IsDirty() and route:Get("scale") == scale, "one Undo for the whole drag")
        click(redo)
        assert(route:Get("scale") == 2)
        fire(grip, "OnMouseDown", "RightButton")
        assert(route:Get("scale") == 1, "right-click restores the default size")
        local edge = env.StatsProHUDSideDraftResizeWidth
        local function spacing(panel)
            return model.screenPanels[panel].previewLayout
        end
        local function dragBy(handle, dx, dy)
            start(handle)
            x, y = x + dx, y - dy
            fire(handle, "OnMouseUp", "LeftButton")
        end
        local originalGap = model.defaultColumnGap
        dragBy(edge, edge.sx * 40, 100)
        assert(route:Get("scale") == 1 and spacing(2).columnGap == model.maxColumnGap,
            "the side edge changes column spacing, not the zoom of both panels")
        assert(spacing(1).columnGap == originalGap and spacing(2).rowGap == 0)
        click(undo)
        assert(spacing(2).columnGap == originalGap and not route:IsDirty())
        click(redo)
        fire(edge, "OnMouseDown", "RightButton")
        assert(spacing(2).columnGap == originalGap and not route:IsDirty(), "reset only this panel's spacing")
        local corner = env.StatsProHUDSideDraftResizeCorner
        dragBy(corner, -corner.sx * 500, -corner.sy * 500)
        assert(route:Get("scale") == .5, "the corner on either panel scales both panels")
        click(undo)
        start(edge)
        x = x - edge.sx * 500
        fire(edge, "OnUpdate", .01)
        assert(spacing(2).columnGap == 0 and route:Get("scale") == 1)
        keyDown = false
        fire(edge, "OnUpdate", .01)
        assert(spacing(2).columnGap == originalGap and not edge:GetScript("OnUpdate") and not route:IsDirty(),
            "lost release restores the press")
        keyDown = true
        start(edge)
        x = x - 68
        fire(edge, "OnUpdate", .03)
        env.__fireEvent("UI_SCALE_CHANGED")
        assert(not edge:GetScript("OnUpdate") and route:Get("scale") == 1, "viewport change cancels a held size")
        local right, bottom = env.StatsProHUDMainDraftResizeWidth, env.StatsProHUDMainDraftResizeHeight
        local source, draft = env.StatsProFrame, env.StatsProHUDMainDraft
        local initial, relative, rp, px, py = source:GetPoint()
        assert(not env.StatsProHUDSideDraftResizeHeight:IsVisible(), "one row has no row spacing")
        assert(spacing(2).columnGap == originalGap and not route:IsDirty(), "viewport change rolls back the gap")
        source:ClearAllPoints()
        source:SetPoint("TOPRIGHT", relative, rp, px, py)
        assert(addon:RunUpdateStatsSafe() and right.sx == -1)
        local beforeWidth, beforeHeight = draft:GetWidth(), draft:GetHeight()
        start(right)
        x = x - 7
        fire(right, "OnUpdate", .03)
        assert(draft:GetPoint() == "TOPRIGHT" and right.sx == -1, "edge must stay on the free side")
        assert(spacing(1).columnGap == originalGap + 7 and spacing(2).columnGap == originalGap)
        assert(route.sizeCaption:find("Column gap") and draft:GetHeight() == beforeHeight)
        x = x - 3
        fire(right, "OnMouseUp", "LeftButton")
        assert(spacing(1).columnGap == originalGap + 10 and draft:GetWidth() > beforeWidth)
        click(undo)
        assert(not route:IsDirty() and draft:GetWidth() == beforeWidth, "one Undo for continuous spacing")
        source:ClearAllPoints()
        source:SetPoint(initial, relative, rp, px, py)
        assert(addon:RunUpdateStatsSafe())
        for _, mode in ipairs({ "split", "flat", "sectioned", "grid" }) do
            if mode ~= "split" then assert(route:Set("displayMode", mode)) end
            local w0, h0 = draft:GetWidth(), draft:GetHeight()
            dragBy(right, 0, 60)
            assert(spacing(1).columnGap == originalGap, "width ignores vertical travel")
            dragBy(right, right.sx * 36, 90)
            assert(spacing(1).columnGap > originalGap and spacing(1).columnGap <= model.maxColumnGap)
            assert(draft:GetWidth() > w0 and draft:GetHeight() == h0 and route:Get("scale") == 1, mode .. " width only")
            local widened = draft:GetWidth()
            start(bottom)
            x, y = x + 120, y - 9
            fire(bottom, "OnUpdate", .03)
            assert(route.sizeCaption:find("Row gap") and draft:GetHeight() > h0 and draft:GetWidth() == widened,
                mode .. " height only")
            y = y - 300
            fire(bottom, "OnMouseUp", "LeftButton")
            assert(spacing(1).rowGap == model.maxRowGap and not route.sizeCaption)
            fire(right, "OnMouseDown", "RightButton")
            assert(spacing(1).rowGap == model.maxRowGap and draft:GetWidth() == w0)
            fire(bottom, "OnMouseDown", "RightButton")
            assert(draft:GetHeight() == h0 and route:Get("scale") == 1)
            assert(addon.presetRuntime.ValuesEqual(env.StatsProDB, previousRoot))
        end
        assert(route:Set("displayMode", "flat") and route:Set("labelStyle", "hidden"))
        assert(not right:IsVisible() and bottom:IsVisible() and grip:IsVisible(), "no gap beside hidden labels")
        click(env.StatsProLayoutEditorcancel)
        assert(not route:IsDirty() and right:IsVisible() and bottom:IsVisible())
        assert(route:Set("displayMode", "horizontal"))
        assert(initial == "TOP" and draft:GetPoint() == initial)
        local widthGrip = env.StatsProHUDMainDraftResizeWidth
        start(widthGrip)
        x = x - 2
        fire(widthGrip, "OnUpdate", .03)
        assert(draft:GetPoint() == initial, "the first two pixels must not snap the draft to the old panel's left edge")
        fire(widthGrip, "OnMouseUp", "LeftButton")
        click(undo)
        for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT" }) do
            source:ClearAllPoints()
            source:SetPoint(corner, relative, rp, px, py)
            assert(addon:RunUpdateStatsSafe())
            local direction = corner == "TOPLEFT" and 1 or -1
            assert(draft:GetPoint() == corner and widthGrip.sx == direction, "the free edge offers the width control")
            start(widthGrip)
            x = x + 120 * direction
            fire(widthGrip, "OnMouseUp", "LeftButton")
            assert(draft:GetPoint() == corner and widthGrip.sx == direction, "resizing preserves the opposite edge")
            click(undo)
        end
        source:ClearAllPoints()
        source:SetPoint(initial, relative, rp, px, py)
        assert(addon:RunUpdateStatsSafe())
        for _, name in ipairs({ "Width", "Height" }) do
            local handle = env["StatsProHUDMainDraftResize" .. name]
            assert(handle.key == "horizontal" .. name)
            start(handle)
            x, y = x + 250, y - 100
            fire(handle, "OnUpdate", .03)
            assert(route:Get("scale") == 1 and route.sizeCaption:find("Max "))
            assert(draft:GetPoint() == initial, "a wrapped panel keeps its saved horizontal anchor")
            fire(handle, "OnMouseUp", "LeftButton")
            local limit = spacing(1)[handle.key]
            dragBy(handle, handle.sx * 2, handle.sy * 2)
            assert(spacing(1)[handle.key] == limit + (name == "Width" and 4 or 2),
                "a second drag starts at the configured limit, even when the content is smaller")
            fire(handle, "OnMouseDown", "RightButton")
            assert(spacing(1)[handle.key] == 0, "right-click restores automatic wrapping")
            click(undo)
            click(undo)
            assert(spacing(1)[handle.key] == limit)
        end
        click(env.StatsProCanvasBack)
        assert(not grip:IsVisible(), "handles only belong to the HUD editor")
        local w, h = env.StatsProLayoutEditorhorizontalWidth, env.StatsProLayoutEditorhorizontalHeight
        assert(w:GetValue() >= 250 and h:GetValue() >= 100, "sliders track changes at each edge")
        click(undo)
        assert(w:GetValue() >= 250 and h:GetValue() == model.minHorizontalHeight - 1)
        click(undo)
        assert(w:GetValue() == model.minHorizontalWidth - 1)
        click(env.StatsProLayoutEditorcancel)
        assert(not route:IsDirty() and addon.presetRuntime.ValuesEqual(env.StatsProDB, previousRoot))
        click(env.StatsProEditHUD)
        dragBy(edge, edge.sx * 12, 0)
        dragBy(bottom, 0, 12)
        local sideGap, mainGap = spacing(2).columnGap, spacing(1).rowGap
        assert(sideGap > originalGap and mainGap > 0)
        click(env.StatsProCanvasBack)
        click(apply)
        local main, side = model.DecodePanels(db.hudLayout)
        assert(main.columnGap == originalGap and main.rowGap == mainGap)
        assert(side.columnGap == sideGap and side.rowGap == 0 and db.scale == scale)
        click(env.StatsProEditHUD)
        assert(not route:IsDirty() and spacing(2).columnGap == sideGap and spacing(1).rowGap == mainGap,
            "separate spacing survives Apply and reopening the editor")
    end
    click(mirror)
    local _, _, _, movedX, movedY = env.StatsProDefensiveFrame:GetPoint()
    assert(movedX ~= previous, "mirror moves the other panel")
    checkMirror(movedX, movedY, true)
    do
        local compare = env.StatsProLayoutEditorbefore
        assert(compare and compare:IsVisible(), "Edit HUD exposes the saved view for a pending move")
        hold(compare, "OnMouseDown")
        assert(model.comparing and not env.StatsProHUDSideDraft:IsVisible(), "hold hides both draft projections")
        checkMirror(previous, oldY, true)
        assert(addon:RunUpdateStatsSafe() and not env.StatsProHUDSideDraft:IsVisible(), "the next sample still shows saved positions")
        hold(compare, "OnMouseUp")
        checkMirror(movedX, movedY, true)
        assert(not model.comparing and not compare:GetScript("OnUpdate") and env.StatsProHUDSideDraft:IsVisible())
    end
    click(undo)
    checkMirror(previous, oldY, false)
    click(redo)
    checkMirror(movedX, movedY, true)
    click(env.StatsProLayoutEditorcancel)
    checkMirror(previous, oldY, false)
    click(mirror)
    click(env.StatsProCanvasBack)
    checkMirror(movedX, movedY, true)
    click(apply)
    assert(not route:IsDirty() and db.defensive_xOfs == movedX and db.defensive_yOfs == movedY
        and db.xOfs == fixed, "Apply saves only the mirrored panel")
    -- Verify all three rendering paths: the compact layout projection, the
    -- on-screen draft and the saved HUD after applying the very same changes.
    local observed, render = {}, model.RenderFlow
    local function expectItemLevel(text, source)
        -- The progress value is equipped item level. Color codes, escaped
        -- pipes and spacing vary between the dual and compact displays.
        local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("||", "|"):gsub("%s+", "")
        assert(plain == "28/30|30", source .. " expected 28 / 30 | 30, got " .. text)
    end
    model.RenderFlow = function(panel, bucket)
        render(panel, bucket)
        observed[panel.frame:GetName()] = panel
    end
    for _, mode in ipairs({ "horizontal", "grid" }) do
        assert(route:Set("displayMode", mode))
        click(rowFor("showItemLevel"))
        assert(route:SetVisual("showItemLevel", "goal", 30))
        click(rowFor("showStamina"))
        click(env.StatsProLayoutStyle)
        input:SetText("65.25")
        click(env.StatsProRowStyle4)
        assert(route:Goal("showStamina") == 65.25)
        click(env.StatsProRowClose)
        local function checkFlow(name)
            local panel = assert(observed[name], name)
            local bucket = panel.flowBucket
            assert(bucket.prepared and bucket.maxScale == 1.25)
            local goal, inset, item
            for i, id in ipairs(bucket.layoutIDs) do
                local tile = panel.flowTiles[i]
                if id == "showStamina" then
                    local text = (tile.r and tile.r:GetText() or "") .. (tile.v and tile.v:GetText() or "")
                    assert(text:find("/ 65.25", 1, true), name .. " missing goal in " .. tostring(text))
                    goal = true
                elseif id == "showItemLevel" then
                    expectItemLevel((tile.r and tile.r:IsShown() and tile.r:GetText() or "")
                        .. (tile.v and tile.v:IsShown() and tile.v:GetText() or ""), mode .. " " .. name)
                    item = true
                elseif id == primary then
                    assert(bucket.insets[i] and bucket.inset > 0)
                    local _, _, _, x = tile.l:GetPoint()
                    assert(x >= bucket.inset)
                    inset = true
                end
            end
            assert(goal and inset and item)
        end
        checkFlow("StatsProLayoutProjection")
        checkFlow("StatsProHUDMainDraft")
        click(apply)
        checkFlow("StatsProFrame")
        assert(not route:IsDirty() and model.DecodePanels(db.hudLayout).goals.showStamina == 65.25)
        click(rowFor(primary))
        click(env.StatsProLayoutStyle)
        click(env.StatsProRowStyle7)
        local draft = observed.StatsProHUDMainDraft
        local tile = draft.flowTiles[1]
        assert(not tile.l or not tile.l:IsShown(), "icon replaces the label")
        click(env.StatsProLayoutEditorcancel)
        assert(not menu:IsShown() and route:Visual(primary) == "ring")
        checkFlow("StatsProHUDMainDraft")
    end
    model.RenderFlow = render
    local samples, draw = {}, addon.appearancePresets.RenderTiles
    addon.appearancePresets.RenderTiles = function(panel, bucket, cells)
        draw(panel, bucket, cells)
        for i, id in ipairs(bucket.layoutIDs) do
            if id == "showItemLevel" then samples[panel.frame:GetName()] = bucket.ratings[i] .. bucket.values[i] end
        end
    end
    assert(route:Set("displayMode", "flat"))
    for _, rating in ipairs(forever and { true } or { true, false }) do
        if not rating then
            samples = {}
            assert(route:Set("showRating", false))
        end
        expectItemLevel(assert(samples.StatsProHUDMainDraft), "flat draft")
        click(apply)
        expectItemLevel(assert(samples.StatsProFrame), "flat live")
    end
    addon.appearancePresets.RenderTiles = draw
    local haste = forever and "showMeleeHaste" or "showHaste"
    assert(route:SetMany({ showOffensive = true, [haste] = true }))
    assert(route:SetIncludeHidden(true))
    click(rowFor(haste))
    click(env.StatsProLayoutStyle)
    assert(menu.targetLabel:GetText() == "Target (%)")
    if not forever then
        assert(route:Set("showRating", true))
        assert(route:SetFormat(haste, "r"))
        assert(menu.targetLabel:GetText() == "Target (Rating)")
        assert(route:Set("showRating", false))
        assert(menu.targetLabel:GetText() == "Target (%)", "active single-column mode overrides a saved format")
    end
    click(env.StatsProLayoutEditorcancel)
    assert(not route:IsDirty() and not model.previewErrors and addon.selfTest.ReadErrorCount() == 0)
end
-- Forever shows whole movement percentages. Changes must follow the
-- same rounding boundary as the visible row, even across a tiny step.
do
    local speed = 7.014
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = true, getUnitSpeed = function() return 0, speed, 14, 4.9 end,
    })
    local styles, model = addon.appearancePresets, addon.hudLayout
    local observed, render = {}, styles.RenderTiles
    styles.RenderTiles = function(owner, bucket, cells)
        observed[owner.frame] = owner
        return render(owner, bucket, cells)
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    for id in pairs(model.ids) do db[id] = false end
    local layout = model.Default()
    layout.visuals = { showMovementSpeed = "delta" }
    db.hudLayout = model.Encode(layout)
    db.showTertiary, db.showMovementSpeed, db.displayMode = true, true, "flat"
    test.cacheSettings()
    local function step(run, expected)
        speed = run
        assert(addon:RunUpdateStatsSafe())
        local panel = assert(observed[env.StatsProFrame], "main HUD did not render")
        local badge = panel.flashes and panel.flashes[1]
        local delta = badge and badge:IsShown() and badge.text:GetText() or nil
        assert(delta == expected, "movement change: " .. tostring(delta))
    end
    step(7.014)
    step(7.028)
    step(7.0343)
    step(7.0357, "+1%")
    step(7.0343, "-1%")
end

-- Two successive restricted Haste values must continue to reach the label.
-- Only the decoration is suspended, including the first delta on recovery.
do
    local percent = 16
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        getHaste = function() return percent end,
        setFormattedText = function(_, format, value) return string.format(format, value) end,
        issecretvalue = function(value) return value == 31.7 or value == 65.8 end,
    })
    local panel, rows
    local styles, model = addon.appearancePresets, addon.hudLayout
    local render = styles.RenderTiles
    styles.RenderTiles = function(owner, bucket, cells)
        if owner.frame == env.StatsProFrame then panel, rows = owner, bucket end
        return render(owner, bucket, cells)
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    for id in pairs(model.ids) do db[id] = false end
    db.showOffensive, db.showHaste, db.showPercentage, db.showRating = true, true, true, true
    db.splitOffensive = false
    env.StatsProDB.account.showStatChanges = true
    local function verify(value, code)
        percent = value
        assert(addon:RunUpdateStatsSafe())
        local index
        for i, id in pairs(rows.layoutIDs) do if id == "showHaste" then index = i end end
        local tile = assert(panel.statTiles[assert(index)])
        assert(tile.code == code)
        assert(rows.values[index]:find(string.format("%.1f%%", value), 1, true))
        if value == 31.7 or value == 65.8 then
            assert(not tile.percent and not panel.readings[index])
            if code == "ring" then
                -- Four strokes belong to the outline, independent of the reading.
                assert(not tile.extras[5] or not tile.extras[5]:IsShown())
            elseif code == "bar" or code == "goal" then
                assert(not tile.mark or not tile.mark:IsShown())
            end
        else
            assert(tile.percent)
        end
        assert(not panel.flashes or not panel.flashes[index] or not panel.flashes[index]:IsShown())
    end
    for _, mode in ipairs({ "flat", "split", "sectioned", "horizontal", "grid" }) do
        for _, code in ipairs(model.VisualStyles) do
            for _, scale in ipairs({ 80, 100, 125 }) do
                local layout = model.Default()
                layout.visuals = { showHaste = code }
                layout.styles = { showHaste = { scale = scale, border = true, opacity = 25 } }
                if code == "ring" or code == "bar" or code == "goal" then layout.goals = { showHaste = 30 } end
                db.displayMode, db.hudLayout = mode, model.Encode(layout)
                test.cacheSettings()
                for _, value in ipairs({ 16, 31.7, 65.8, 28 }) do verify(value, code) end
            end
        end
    end
end
-- Bad saved colors must not prevent a new swatch from being saved. A failed
-- projection must also roll back changes to the profile and account together.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = test.profileState().settings
    db.colors, db.showStamina = "broken", true
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    addon:OpenConfigMenu()
    local route, apply = addon.settingsUI.context.layoutDraft, env.StatsProLayoutEditorapply
    local before = env.CopyTable(env.StatsProDB)
    assert(route:Set("showStamina", false) and route:Set("reduceMotion", true))
    assert(route:SetSwatch("stamina", { r = .11, g = .22, b = .33 }))
    local project = route.ProjectColors
    route.ProjectColors = function() error("simulated projection failure") end
    click(apply)
    route.ProjectColors = project
    assert(addon.presetRuntime.ValuesEqual(env.StatsProDB, before) and route:IsDirty())
    click(apply)
    local palette = rawget(db, "colors")
    assert(not route:IsDirty() and type(palette) == "table" and palette.stamina.r == .11)
    assert(db.showStamina == false and env.StatsProDB.account.reduceMotion == true)
end
-- A failed refresh during rollback must not turn the draft into the saved
-- baseline. Exercise both a routing-only edit and a mixed layout change.
for _, forever in ipairs({ false, true }) do
    for _, geometry in ipairs({ false, true }) do
        local env, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local db = test.profileState().settings
        db.showStamina = true
        test.cacheSettings()
        assert(addon:RunUpdateStatsSafe())
        addon:OpenConfigMenu()
        local route, apply = addon.settingsUI.context.layoutDraft, env.StatsProLayoutEditorapply
        local before = env.CopyTable(env.StatsProDB)
        assert(route:Set("showStamina", false) and route:Set("reduceMotion", true))
        if geometry then
            assert(route:Set("scale", 1.3) and route:Set("displayMode", "split"))
            click(env.StatsProLayoutEditoralignCenter)
        end
        local cache, attempts = addon.contextHUD.Cache, 0
        addon.contextHUD.Cache = function()
            attempts = attempts + 1
            error("cache unavailable")
        end
        click(apply)
        addon.contextHUD.Cache = cache
        assert(attempts == 2 and addon.presetRuntime.ValuesEqual(env.StatsProDB, before))
        assert(route:IsDirty() and apply:IsEnabled(), "the failed draft must remain retryable")
        assert(route:Get("showStamina") == false and route:Get("reduceMotion") == true)
        click(apply)
        assert(not route:IsDirty() and db.showStamina == false and env.StatsProDB.account.reduceMotion == true)
        if geometry then
            assert(db.scale == 1.3 and db.displayMode == "split")
            assert(addon.hudLayout.DecodePanels(db.hudLayout).align == "CENTER")
        end
    end
end
-- Compare a saved style and an unsaved layout together. A held press is
-- read-only, including interruption by combat, a hidden tab or a failed paint.
for _, forever in ipairs({ false, true }) do
    local game, addon, test = fixtures.loadStatsPro("enUS", { forever = forever })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local model, route = addon.hudLayout, addon.settingsUI.context.layoutDraft
    local button = game.StatsProLayoutEditorbefore
    assert(button and not button:IsShown())
    local original = game.CopyTable(game.StatsProDB)
    local saved = test.cachedAppearanceState()
    assert(route:Set("scale", 1.3))
    assert(addon.appearancePresets.StartPreview("runic"))
    local draft, session = test.cachedAppearanceState(), addon.appearancePresets.session
    local equal = addon.presetRuntime.ValuesEqual
    assert(not equal(draft, saved) and button:IsVisible())
    local function verify()
        assert(not model.comparing and not model.readingSaved and not button:GetScript("OnUpdate"))
        assert(route:Get("scale") == 1.3 and route:HasPending())
        assert(equal(test.cachedAppearanceState(), draft), "a comparison restores all theme values")
        assert(equal(game.StatsProDB, original) and addon.appearancePresets.session == session)
    end
    local function press()
        hold(button, "OnMouseDown")
        assert(model.comparing and not model.readingSaved and equal(test.cachedAppearanceState(), saved))
        assert(not route:Set("scale", 1.8), "the saved view is read-only")
        assert(equal(game.StatsProDB, original))
    end
    hold(button, "OnMouseDown", "RightButton")
    verify()
    press()
    hold(button, "OnMouseUp")
    verify()
    press()
    game.IsMouseButtonDown = function() return false end
    fire(button, "OnUpdate", .03)
    verify()
    addon.appearancePresets.testRuntimeFailureCount = 1
    hold(button, "OnMouseDown")
    verify()
    press()
    addon.settingsUI.context.switchToTab(3)
    verify()
    press()
    game.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(not model.comparing and not button:GetScript("OnUpdate"))
    game.__fireEvent("PLAYER_REGEN_ENABLED")
    verify()
    click(game.StatsProLayoutEditorcancel)
    assert(not button:IsShown() and not route:HasPending() and equal(game.StatsProDB, original))
end
-- The player can set a personal threshold even when no external comparison
-- exists for the row. Read the actual projected overlay and hover it.
for _, forever in ipairs({ false, true }) do
    local hidden = setmetatable({}, { __add = error, __lt = error, __tostring = error })
    local base, value, positive, negative = 100, 118, 20, -2
    local function stat() return base, value, positive, negative end
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        issecretvalue = function(n) return rawequal(n, hidden) end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
        getAverageItemLevel = function() return 30, 28 end,
    })
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, model = t.profileState().settings, a.hudLayout
    for id in pairs(model.ids) do db[id] = false end
    db.isVisible, db.showStamina, db.showDurability = true, true, true
    local function details()
        local result = {}
        local function add(label, text) result[label] = text end
        if forever then
            for _, row in ipairs(a.forever.rows.character) do
                if row.key == "Stamina" then a.settingsDesign.AddForeverStatDetails(row, "character", add) end
            end
        else
            a.settingsDesign.AddRetailStatDetails("showStamina", add)
        end
        return result
    end
    assert(details()["Base and modifiers"] == "100 + 20 - 2")
    positive = hidden
    assert(not details()["Base and modifiers"], "suppress a partially restricted explanation")
    positive = 21
    assert(not details()["Base and modifiers"], "do not explain mismatched totals")
    positive = 20
    local layout = model.Default()
    layout.visuals, layout.goals = { showStamina = "ring", showDurability = "goal" },
        { showStamina = 120, showDurability = 80.5 }
    db.hudLayout = model.Encode(layout)
    local function hoverGoal(index, expected)
        local panel = a.profileRuntime.positionPanels[1]
        local anchor = assert(panel.tooltipOverlays[index], "no target for goal " .. index)
        assert(anchor.statsProTargetMeta and anchor:IsVisible(), "goal lost its overlay")
        fire(anchor, "OnEnter")
        local tooltip = a.archonTargets.GetTooltip()
        assert(tooltip:IsVisible() and tooltip:GetOwner() == anchor)
        local row = tooltip.lines[#tooltip.lines]
        assert(row.left:find("Your goal", 1, true) and row.right == expected, row.left .. " -> " .. tostring(row.right))
        fire(anchor, "OnLeave")
    end
    for _, mode in ipairs({ "flat", "horizontal", "grid" }) do
        value, base, db.displayMode = 118, 100, mode
        t.cacheSettings()
        assert(a:RunUpdateStatsSafe())
        hoverGoal(1, "2 to go")
        hoverGoal(2, "5.5 pp to go")
        value, base = 125, 107
        assert(a:RunUpdateStatsSafe())
        hoverGoal(1, "Goal reached")
    end
    layout.visuals, layout.goals = nil, nil
    db.hudLayout = model.Encode(layout)
    db.displayMode = "flat"
    t.cacheSettings()
    assert(a:RunUpdateStatsSafe())
    local target = a.profileRuntime.positionPanels[1].tooltipOverlays[1]
    assert(not target or not target.statsProTargetMeta or not target.statsProTargetMeta.personalGoal)
    assert(a.selfTest.ReadErrorCount() == 0)
end

-- Personal goals use the precision shown by the HUD and its tooltip.
-- Without a target, a bar or ring still shows the raw percentage out of 100.
for _, forever in ipairs({ false, true }) do
    local id = forever and "showMeleeHaste" or "showAvoidance"
    local goal = forever and .02 or .2
    local value = 0
    local function read() return value end
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, getAvoidance = read, foreverAPIs = { GetMeleeHaste = read },
    })
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db, model = t.profileState().settings, a.hudLayout
    for other in pairs(model.ids) do db[other] = false end
    db.displayMode, db[id], db.showOffensive, db.showTertiary = "flat", true, true, true
    db.showPercentage, db.showRating = true, false
    local panel = a.profileRuntime.positionPanels[1]
    local layout = model.Default()
    for _, code in ipairs({ "bar", "ring", "goal" }) do
        layout.visuals, layout.goals = { [id] = code }, { [id] = goal }
        db.hudLayout = model.Encode(layout)
        t.cacheSettings()
        for _, reached in ipairs({ false, true }) do
            value = goal * (reached and .8 or .7)
            assert(a:RunUpdateStatsSafe())
            local shown = t.panelVisualState().mainRatingText:gsub("|cff%x%x%x%x%x%x", "")
            assert(tonumber(shown:match("^([%d%.]+)%%")) == (reached and goal or goal / 2), shown)
            local anchor = assert(panel.tooltipOverlays[1])
            fire(anchor, "OnEnter")
            local tip = a.archonTargets.GetTooltip()
            local expected = reached and "Goal reached" or (forever and "0.01 pp to go" or "0.1 pp to go")
            assert(tip:IsVisible() and tip.lines[#tip.lines].right == expected, id .. " " .. code)
            fire(anchor, "OnLeave")
            local fill = panel.statTiles[1].percent
            assert(fill == (reached and 100 or 50), id .. " " .. code .. " fill " .. tostring(fill))
        end
        value = goal * 1.3
        assert(a:RunUpdateStatsSafe())
        assert(panel.statTiles[1].percent == 100, id .. " " .. code .. " over target")
        if code ~= "goal" then
            layout.goals = nil
            db.hudLayout = model.Encode(layout)
            t.cacheSettings()
            assert(a:RunUpdateStatsSafe())
            assert(math.abs(panel.statTiles[1].percent - value) < 1e-8, id .. " implicit " .. code)
        end
    end
end

-- Haste preserves the character's current multiplier. Mastery shares a
-- single coefficient between both totals, with no guess on partial data.
do
    local hidden = setmetatable({}, { __add = error, __lt = error, __tostring = error })
    local rating, haste, factor, restricted, switch = 1000, 44, 1.5, false, false
    local e, a = fixtures.loadStatsPro("enUS", {
        getCombatRating = function() return rating end,
        getHaste = function() return haste end,
        getMasteryEffect = function() return 35, factor end,
        getCombatRatingBonus = function() return 20 end,
        getVersatilityBonus = function() return 3 end,
        getCombatRatingBonusForCombatRatingValue = function(_, n)
            assert(type(n) == "number")
            if restricted then return hidden end
            if switch then rating = 1101 end
            return n <= 1000 and n / 50 or 20 + (n - 1000) / 100
        end,
        issecretvalue = function(n) return rawequal(n, hidden) end,
    })
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local function example(key)
        local result
        a.settingsDesign.AddRetailStatDetails(key, function(label, text)
            if label == "With +100 rating" then result = text end
        end)
        return result
    end
    assert(example("showHaste") == "~45.20%")
    assert(example("showMastery") == "~36.50%")
    assert(example("showVersatility") == "~24.00%")
    assert(not example("showDodge"))
    factor = hidden
    assert(not example("showMastery"))
    haste = hidden
    assert(not example("showHaste"))
    haste, restricted = 44, true
    assert(not example("showHaste"))
    restricted, switch = false, true
    assert(not example("showHaste"), "rating changed in the middle of the sample")
    rating, switch = hidden, false
    assert(not example("showHaste"))
end
-- A resistance buff inserts five rows. A stat below them changes at the
-- same time. Match measurements by identity across both wraps and inserts.
for _, mode in ipairs({ "flat", "sectioned", "split", "grid", "horizontal" }) do
    local hidden = setmetatable({}, { __add = error, __lt = error, __tostring = error })
    local schools = { Fire = 2, Nature = 3, Frost = 4, Shadow = 5, Arcane = 6 }
    local value, armor, condition = 0, 100, 91
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = true, unitClassToken = "HUNTER",
        getInventoryItemDurability = function(slot) if slot == 1 then return condition, 100 end end,
        issecretvalue = function(n) return rawequal(n, hidden) end,
        foreverAPIs = {
            UnitArmor = function() return 20, armor end,
            Enum = { Damageclass = schools },
            UnitResistance = function() return 0, 0, value end,
        },
    })
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = t.profileState().settings
    for id in pairs(a.hudLayout.ids) do db[id] = false end
    db.showDefensive, db.hideZeroDefensive, db.showArmor = true, true, true
    for name in pairs(schools) do db["show" .. name .. "Resistance"] = true end
    db.showDurability, db.splitDefensive, db.splitDurability = true, true, true
    db.displayMode, db.isVisible = mode, true
    e.StatsProDB.account.showStatChanges = true
    t.cacheSettings()
    local panel = a.profileRuntime.positionPanels[mode == "split" and 2 or 1]
    local ticker
    for _, frame in ipairs(e.__frames) do
        if frame:GetScript("OnUpdate") then ticker = frame; break end
    end
    local function step()
        fire(ticker, "OnUpdate", 1)
        assert(a.selfTest.ReadErrorCount() == 0)
        local found = {}
        for index, badge in pairs(panel.flashes or {}) do
            if badge:IsShown() then
                local row = assert(panel.readings[index], "a badge was left on an empty row")
                found[row.id] = badge.text:GetText()
                assert(badge.edge and badge.edge:IsShown())
                assert(badge.edge:GetPoint() == (found[row.id]:sub(1,1) == "+" and "TOPLEFT" or "BOTTOMLEFT"))
            end
        end
        return found
    end
    assert(not next(step()) and not next(step()))
    for _ = 1, 2 do
        value, armor, condition = 40, armor + 5, condition - 1
        e.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        local found = step()
        for name in pairs(schools) do
            assert(found["show" .. name .. "Resistance"] == "+40", mode .. " lost the zero-to-buff transition for " .. name)
        end
        assert(found.showArmor == "+5" and found.showDurability == "-1.0%", mode .. " lost a shifted row")
        for _, badge in pairs(panel.flashes) do badge:GetScript("OnUpdate")(badge, 2) end
        value = 0
        step()
        assert(not next(step()), "a confirmed zero removes the row and its badge")
    end
    value = hidden
    assert(not next(step()) and not next(step()))
    value = 80
    assert(not next(step()), "a secret invalidates a prior clean zero")
    value = 90
    assert(step().showFireResistance == "+10", "recover on two consecutive clean samples")
    e.StatsProDB.account.showStatChanges = false
    t.cacheSettings()
    assert(not next(step()) and not panel.readings)

    -- The single-row Delta style works even with the global option off.
    local layout = a.hudLayout.Default()
    layout.visuals = { showFireResistance = "delta" }
    db.hudLayout = a.hudLayout.Encode(layout)
    t.cacheSettings()
    value = 0
    assert(not next(step()) and not next(step()))
    value = 10
    local delta = step()
    assert(delta.showFireResistance == "+10" and not delta.showArcaneResistance, mode .. " lost a row-only flash")
    value = 0
    step()
    step()
    t.cacheSettings()
    value = 30
    assert(not next(step()), "a new profile generation must never reuse a hidden reading")
end
print("Retail and Forever row styles, goals, synchronized spacing, restricted samples and brush checks passed")
