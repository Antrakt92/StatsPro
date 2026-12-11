local _, addon = ...

-- The editor shares the runtime model and renderer supplied by StatsPro.lua.
function addon.InstallLayoutEditor(runtime)
    local cached, mainPanel, defensivePanel = runtime.cached, runtime.mainPanel, runtime.defensivePanel
    local L, GetDB, PrintMsg = runtime.L, runtime.GetDB, runtime.PrintMsg
    local SAFE_NUM, issecretvalue, MeasuredOrCached = runtime.SAFE_NUM, runtime.issecretvalue, runtime.MeasuredOrCached
    local RegisterConfigFont, NormalizeLabelStyle = runtime.RegisterConfigFont, runtime.NormalizeLabelStyle
    local CursorSection, PushLocalizedLabel, PushRefresher = runtime.CursorSection, runtime.PushLocalizedLabel, runtime.PushRefresher
    local BuildRenderBlocks, NewRenderBucket, RenderBucket = runtime.BuildRenderBlocks, runtime.NewRenderBucket, runtime.RenderBucket
    local CacheSettings = runtime.CacheSettings

    -- Side-by-side controls use individual rows so long captions and their values
    -- remain aligned independently of the live HUD's multiline rendering.
    function addon.hudLayout.BuildRowBoard(editor, width, wheel, point, writable, actions)
        local model = addon.hudLayout
        local board = CreateFrame("Frame", "StatsProSplitBoard", editor)
        board:SetPoint("TOPLEFT", editor, "TOPLEFT", 0, -75)
        wheel(board)
        local half = math.floor((width - 14) / 2)
        local rowHeight, top = 23, 24
        local panels, pressed, lastClick = {}, nil, nil
        local input, editing
        local gesture, movingCell, rowGhost
        local function exceedsDragThreshold(x, y)
            return math.max(math.abs(x), math.abs(y)) >= 3
        end
        local function pressMoved(press, x, y)
            if not press or not x or not y then return false end
            local startX, startY = press[3], press[4]
            return startX ~= nil and startY ~= nil and exceedsDragThreshold(x - startX, y - startY)
        end
        local function placeText(handle, dx, dy)
            handle.text:ClearAllPoints()
            handle.text:SetPoint("TOPLEFT", handle, "TOPLEFT", dx, -dy)
            handle.text:SetPoint("BOTTOMRIGHT", handle, "BOTTOMRIGHT", dx, -dy)
        end
        local function placeCell(handle, x, y)
            handle:ClearAllPoints()
            handle:SetPoint("TOPLEFT", handle.panel, "TOPLEFT", x, -y)
        end
        -- A mouse hook on a full-board frame can make the decorative layer
        -- intercept the cells. Keep the insertion line a mouse-transparent region.
        local marker = board:CreateTexture(nil, "OVERLAY")
        marker:SetColorTexture(0.61, 0.84, 1, 0.95)
        marker:SetHeight(2)
        marker:Hide()
        local function previewRow(panel, row, shift, alpha)
            row:SetAlpha(alpha)
            if (row.previewShift or 0) == shift then return end
            row.previewShift = shift
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -row.boardTop - shift)
            for _, handle in pairs(row.handles) do
                if handle:IsShown() then placeCell(handle, handle.cellX, handle.cellY + shift) end
            end
        end

        local function clearDrag()
            if gesture then
                for _, panel in ipairs(panels) do
                    for _, row in ipairs(panel.pool) do
                        previewRow(panel, row, 0, 1)
                    end
                end
            end
            if rowGhost then rowGhost:Hide() end
            pressed, gesture = nil, nil
            if movingCell then placeText(movingCell.handle, 0, 0) end
            movingCell = nil
            board:SetScript("OnUpdate", nil)
            marker:Hide()
        end
        local function closeName()
            if not editing then return end
            editing = nil
            input:ClearFocus()
            input:Hide()
        end
        function board.CancelDrag()
            clearDrag()
            closeName()
            lastClick = nil
        end
        board:SetScript("OnHide", board.CancelDrag)
        function board.IsDragging() return gesture ~= nil or movingCell ~= nil end
        function board.AlignmentGeometry(side)
            local panel = panels[side]
            return panel.x, panel.width, panel.columnCenters
        end

        local function destination(x, y)
            local source = gesture
            if not source then return end
            local boardWidth = board.split and width or panels[1].width
            if not x or x < 0 or x > boardWidth or y < 0 or y > board:GetHeight() then return end
            local targetSide = board.split and x >= half + 7 and 2 or 1
            local rows = panels[targetSide].rows
            local into = (y - top) / panels[targetSide].pitch
            local index = math.max(1, math.min(#rows, math.floor(into) + 1))
            local target = rows[index]
            local after = target ~= nil and into >= index - 0.5
            local first, last
            if source.side == targetSide then
                if not target then return end
                first, last = model.GetMoveBounds(rows, source.id, target.id, after, board.grouped)
                if not first then return end
            elseif board.grouped and target then
                local section
                for _, row in ipairs(panels[source.side].rows) do
                    if row.id == source.id then section = row.block.sectionKey; break end
                end
                if section ~= target.block.sectionKey then
                    local groupFirst, groupLast
                    for idx, row in ipairs(rows) do
                        if row.block.sectionKey == section then groupFirst, groupLast = groupFirst or idx, idx end
                    end
                    if groupFirst then
                        index, after = index < groupFirst and groupFirst or groupLast, index >= groupFirst
                    else
                        -- An incoming category may be inserted only at another category's edge.
                        local step = after and 1 or -1
                        while rows[index + step] and rows[index + step].block.sectionKey == target.block.sectionKey do
                            index = index + step
                        end
                    end
                    target = rows[index]
                end
            end
            local boundary = target and (index - (after and 0 or 1)) or 0
            return targetSide, target, after, boundary, first, last
        end
        local function previewDrop(targetSide, boundary, first, last)
            local source = gesture
            if source.targetSide == targetSide and source.boundary == boundary
                and source.first == first and source.last == last then return end
            source.targetSide, source.boundary, source.first, source.last = targetSide, boundary, first, last
            local target = targetSide and panels[targetSide]
            local gap = 0
            if target then
                gap = first and (last - first + 1) * target.pitch
                    or math.min(target.pitch, math.max(6, board:GetHeight() - top - #target.rows * target.pitch))
            end
            for side, panel in ipairs(panels) do
                for index, item in ipairs(panel.rows) do
                    local removed = side == source.side
                        and ((first and index >= first and index <= last) or item.id == source.id)
                    local shift = 0
                    if targetSide then
                        if side == source.side and first and index > last then shift = -gap end
                        if side == targetSide and index > boundary then shift = shift + gap end
                    end
                    previewRow(panel, panel.pool[index], shift, removed and (targetSide and 0 or 0.32) or 1)
                end
            end
            source.slotY = target and (top + boundary * target.pitch - (last and last <= boundary and gap or 0))
            source.slotHeight = gap
        end
        local function drawDrop(_, elapsed)
            if not writable() or not gesture or gesture.row.rowID ~= gesture.id then clearDrag(); return end
            local x, y = point(elapsed, board)
            local targetSide, _, _, boundary, first, last = destination(x, y)
            previewDrop(targetSide, boundary, first, last)
            local slot
            if targetSide then slot = panels[targetSide] end
            local fullSlot = (gesture.slotHeight or 0) >= rowHeight
            if x then
                rowGhost:ClearAllPoints()
                local source = panels[gesture.side]
                local left = source.x + (board.split and x - gesture.x or 0)
                left = math.max(0, math.min(board:GetWidth() - source.width, left))
                local ghostWidth = source.width
                if slot and fullSlot then left, ghostWidth = slot.x, slot.width end
                local yOffset = fullSlot and -gesture.slotY or gesture.grabY - y
                rowGhost:SetPoint("TOPLEFT", board, "TOPLEFT", left, yOffset)
                rowGhost.background:SetWidth(ghostWidth)
                rowGhost.background:SetColorTexture(0.13, 0.26, 0.39, fullSlot and 0.97 or 0.64)
                if not rowGhost:IsShown() then
                    rowGhost:Show()
                    rowGhost:EnableMouse(false)
                end
            else
                rowGhost:Hide()
            end
            if fullSlot then rowGhost.edge:Show() else rowGhost.edge:Hide() end
            if not slot then marker:Hide(); return end
            marker:ClearAllPoints()
            marker:SetPoint("TOPLEFT", board, "TOPLEFT", slot.x, -gesture.slotY - 1)
            marker:SetWidth(slot.width)
            if fullSlot then marker:Hide() else marker:Show() end
        end

        local function text(parent, justify)
            local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetMaxLines(1)
            label:SetWordWrap(false)
            label:SetJustifyH(justify)
            addon.settingsDesign.ApplyTextRole(label, "body")
            return label
        end
        local function beginRow(row, side, x, y)
            closeName()
            lastClick = nil
            if not rowGhost then
                rowGhost = CreateFrame("Frame", "StatsProLayoutRowGhost", board)
                -- The regions can extend outside this tiny frame without creating a row-sized hit target.
                rowGhost:SetSize(1, 1)
                rowGhost:SetFrameLevel(board:GetFrameLevel() + 5)
                rowGhost.background = rowGhost:CreateTexture(nil, "BACKGROUND")
                rowGhost.background:SetPoint("TOPLEFT")
                rowGhost.edge = rowGhost:CreateTexture(nil, "OVERLAY")
                rowGhost.edge:SetPoint("TOPLEFT", rowGhost.background, "TOPLEFT")
                rowGhost.edge:SetPoint("TOPRIGHT", rowGhost.background, "TOPRIGHT")
                rowGhost.edge:SetHeight(2)
                rowGhost.edge:SetColorTexture(0.61, 0.84, 1, 1)
                rowGhost.labels = { l = text(rowGhost, "LEFT"), r = text(rowGhost, "LEFT"), v = text(rowGhost, "LEFT") }
            end
            gesture = { side = side, id = row.rowID, row = row, x = x,
                grabY = math.max(0, math.min(rowHeight, y - row.boardTop)) }
            rowGhost.background:SetSize(row:GetWidth(), rowHeight)
            for key, label in pairs(rowGhost.labels) do
                local handle = row.handles[key]
                if handle:IsShown() then
                    label:ClearAllPoints()
                    label:SetPoint("TOPLEFT", rowGhost, "TOPLEFT", handle.cellX, 0)
                    label:SetSize(handle:GetWidth(), rowHeight)
                    label:SetJustifyH(handle.box and handle.box.spec.align or "LEFT")
                    label:SetText(handle.text:GetText())
                    label:Show()
                else
                    label:Hide()
                end
            end
            row:SetAlpha(0.32)
            rowGhost:Show()
            rowGhost:EnableMouse(false)
        end
        local function finishRow()
            local source = gesture
            local targetSide, target, after = destination(point(nil, board))
            clearDrag()
            if source and targetSide and writable() then
                actions.move(source.side, targetSide, source.id, target and target.id, after)
            end
        end
        local function editName(row)
            if editing and editing.id == row.rowID then return end
            if not input then
                input = CreateFrame("EditBox", "StatsProSplitName", board)
                input:SetFrameLevel(board:GetFrameLevel() + 6)
                if input.SetAutoFocus then input:SetAutoFocus(false) end
                input:EnableMouse(true)
                if input.SetTextInsets then input:SetTextInsets(7, 7, 0, 0) end
                RegisterConfigFont(input, 11, nil, "transferInput")
                wheel(input)
                addon.settingsDesign.CreateTextureSurface(input, "raised"):SetAllPoints(input)
                input:SetScript("OnEscapePressed", closeName)
                input:SetScript("OnEditFocusLost", closeName)
                input:SetScript("OnEnterPressed", function(self)
                    if not editing or not writable() then closeName(); return end
                    local id, raw = editing.id, self:GetText()
                    if addon.dbRuntime.IsCleanType(raw, "string") and raw == editing.initial then
                        closeName()
                    elseif actions.rename(id, raw) then
                        closeName()
                    end
                end)
            end
            editing = { row = row, id = row.rowID, initial = row.editName or "" }
            input:ClearAllPoints()
            input:SetAllPoints(row)
            input:SetText(editing.initial)
            input:Show()
            input:SetFocus()
            input:HighlightText()
        end

        local function newCell(panel, side, row, region, key)
            local handle = CreateFrame("Button", row:GetName() .. key:upper(), panel)
            handle:SetFrameLevel(row:GetFrameLevel() + 1)
            handle:EnableMouse(true)
            handle.panel, handle.text = panel, region
            placeText(handle, 0, 0)
            handle:RegisterForDrag("LeftButton")
            wheel(handle)
            handle:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
            handle:GetHighlightTexture():SetVertexColor(0.25, 0.46, 0.65, 0.24)
            local function click()
                if not writable() or not row.rowID or not actions.select(side, row.rowID, key) then return end
                if key ~= "l" then lastClick = nil; return end
                local now = GetTime()
                if lastClick and lastClick.handle == handle and lastClick.id == row.rowID
                    and now >= lastClick.time and now - lastClick.time <= 0.35 then
                    lastClick = nil
                    editName(row)
                else
                    lastClick = { handle = handle, id = row.rowID, time = now }
                end
            end
            handle:SetScript("OnDoubleClick", function(_, button)
                if button == "LeftButton" and key == "l" and not movingCell and writable() and row.rowID
                    and actions.select(side, row.rowID, key) then
                    lastClick = nil
                    editName(row)
                end
            end)
            local function begin()
                if not writable() or not handle.box or not pressed or not pressed[3] or pressed[1] ~= handle
                    or pressed[2] ~= row.rowID then return end
                closeName()
                lastClick = nil
                movingCell = { handle = handle, id = row.rowID, x = pressed[3], y = pressed[4],
                    offset = handle.box.dx or 0 }
                pressed = nil
            end
            local function update(_, elapsed)
                if not writable() or not row.rowID then clearDrag(); return end
                if gesture then drawDrop(nil, elapsed); return end
                local x, y = point(movingCell and elapsed, board)
                if not movingCell then
                    if not pressed or pressed[1] ~= handle or pressed[2] ~= row.rowID then clearDrag(); return end
                    if not pressMoved(pressed, x, y) then return end
                    begin()
                end
                local moved = movingCell
                if not moved or moved.id ~= row.rowID then clearDrag(); return end
                if x then
                    local horizontal, vertical = x - moved.x, y - moved.y
                    if moved.reorder == nil and exceedsDragThreshold(horizontal, vertical) then
                        moved.reorder = key == "l" or math.abs(vertical) > math.abs(horizontal)
                    end
                    if moved.reorder then
                        beginRow(row, side, moved.x, moved.y)
                    else
                        placeText(handle, horizontal, vertical)
                    end
                end
                if gesture then drawDrop(); return end
                moved.target = nil
                if not x or x < panel.x or x > panel.x + panel.width or y < top then return end
                local target = math.floor((y - top) / panel.pitch) + 1
                if not panel.rows[target] then return end
                local step = model.cellColumnStep
                local dx = math.floor((movingCell.offset + (x - movingCell.x) / panel.fit) / step + 0.5) * step
                if math.abs(dx) > model.maxColumnOffset then return end
                moved.dx, moved.target = dx, panel.rows[target].id
            end
            handle:SetScript("OnMouseDown", function(_, button)
                if button ~= "LeftButton" or not writable() or not row.rowID or movingCell or gesture then return end
                local x, y = point(nil, board, true)
                pressed = { handle, row.rowID, x, y }
                board:SetScript("OnUpdate", update)
            end)
            handle:SetScript("OnDragStart", begin)
            local function finish()
                if not movingCell or movingCell.handle ~= handle then return end
                update()
                local moved = movingCell
                if gesture then finishRow(); return end
                clearDrag()
                if moved and moved.target and not moved.reorder then
                    actions.moveCell(side, moved.id, key, moved.dx, moved.target)
                end
            end
            handle:SetScript("OnDragStop", finish)
            handle:SetScript("OnMouseUp", function(_, button)
                if button ~= "LeftButton" then return end
                if pressed and pressed[1] == handle then
                    local sameRow = pressed[2] == row.rowID
                    local x, y = point(nil, board, true)
                    local movedAway = pressMoved(pressed, x, y)
                    clearDrag()
                    if sameRow and not movedAway then click() end
                    return
                end
                finish()
            end)
            return handle
        end

        local function newRow(panel, side, index)
            local row = CreateFrame("Button", panel:GetName() .. "Row" .. index, panel)
            row:EnableMouse(true)
            row:SetSize(half, rowHeight)
            row:SetPoint("TOPLEFT", 0, -top - (index - 1) * rowHeight)
            row:RegisterForDrag("LeftButton")
            wheel(row)
            local backdrop = row:CreateTexture(nil, "BACKGROUND")
            backdrop:SetAllPoints(row)
            backdrop:SetColorTexture(0.12, 0.18, 0.25, index % 2 == 0 and 0.54 or 0.38)
            row:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
            local hover = row:GetHighlightTexture()
            hover:SetVertexColor(0.25, 0.46, 0.65, 0.24)
            local divider = row:CreateTexture(nil, "ARTWORK")
            divider:SetPoint("TOPLEFT")
            divider:SetPoint("TOPRIGHT")
            divider:SetHeight(1)
            divider:SetColorTexture(0.35, 0.53, 0.7, 0.8)
            row.divider = divider
            row.label, row.rating, row.value = text(row, "LEFT"), text(row, "RIGHT"), text(row, "RIGHT")
            row.handles = {
                l = newCell(panel, side, row, row.label, "l"),
                r = newCell(panel, side, row, row.rating, "r"),
                v = newCell(panel, side, row, row.value, "v"),
            }
            local selected = row:CreateTexture(nil, "ARTWORK")
            selected:SetAllPoints(row)
            selected:SetColorTexture(0.24, 0.49, 0.69, 0.28)
            selected:Hide()
            row.selection = selected
            local grip = row:CreateTexture(nil, "ARTWORK")
            grip:SetPoint("LEFT", row, "LEFT", 5, 0)
            grip:SetSize(2, 9)
            grip:SetColorTexture(0.35, 0.53, 0.7, 0.6)
            row:SetScript("OnClick", function(self)
                if writable() and self.rowID then actions.select(side, self.rowID, "l") end
            end)
            local function start()
                if not writable() or not pressed or not pressed[3] or pressed[1] ~= row or pressed[2] ~= row.rowID then return end
                beginRow(row, side, pressed[3], pressed[4])
                pressed = nil
                board:SetScript("OnUpdate", drawDrop)
                drawDrop()
            end
            row:SetScript("OnMouseDown", function(self, button)
                if button == "LeftButton" and writable() and self.rowID and not movingCell and not gesture then
                    lastClick = nil
                    local x, y = point(nil, board, true)
                    pressed = { self, self.rowID, x, y }
                    board:SetScript("OnUpdate", function()
                        if not writable() or not pressed or pressed[1] ~= row or pressed[2] ~= row.rowID then
                            clearDrag()
                            return
                        end
                        local nextX, nextY = point(nil, board)
                        if pressMoved(pressed, nextX, nextY) then start() end
                    end)
                end
            end)
            row:SetScript("OnMouseUp", function(self, button)
                if button ~= "LeftButton" then return end
                if gesture and gesture.row == self then finishRow()
                elseif pressed and pressed[1] == self then clearDrag() end
            end)
            row:SetScript("OnDragStart", start)
            row:SetScript("OnDragStop", function(self)
                if gesture and gesture.row == self then finishRow() end
            end)
            return row
        end

        for side, name in ipairs({ "Main", "Side" }) do
            local panel = CreateFrame("Frame", "StatsProSplitBoard" .. name, board)
            local x = (side - 1) * (width - half)
            panel:SetPoint("TOPLEFT", board, "TOPLEFT", x, 0)
            panel:SetWidth(half)
            panel.x, panel.rows, panel.pool = x, {}, {}
            panel.titleButton = CreateFrame("Button", nil, panel)
            panel.titleButton:SetSize(half, 23)
            panel.titleButton:SetPoint("TOPLEFT", panel, "TOPLEFT")
            panel.titleButton:SetScript("OnClick", function() if writable() then actions.selectPanel(side) end end)
            panel.title, panel.empty = text(panel.titleButton, "LEFT"), text(panel, "LEFT")
            panel.title:SetPoint("LEFT", 3, 0)
            panel.empty:SetPoint("TOPLEFT", 5, -top - 4)
            panel.empty:SetWidth(half - 10)
            wheel(panel)
            panels[side] = panel
        end

        function board.Refresh(mainRows, sideRows, mainLayout, sideLayout, split, grouped, selectedCell, activePanel)
            local layouts = { mainLayout, sideLayout }
            top = split and 24 or 0
            local changed = board.grouped ~= grouped or board.split ~= split
            board.grouped, board.split = grouped, split
            local ratingPayloadIsValue = model.RatingPayloadColumn() == "v"
            local rowSets = { mainRows, sideRows }
            local height = top + rowHeight + 3
            for side, panel in ipairs(panels) do
                local pitch = rowHeight + layouts[side].rowGap
                if panel.pitch ~= pitch then changed = true end
                panel.pitch = pitch
                height = math.max(height, top + pitch * #rowSets[side] + 3)
            end
            local boardWidth = split and width or panels[1].width or math.min(width, 156)
            if board:GetWidth() ~= boardWidth or board:GetHeight() ~= height then
                board:SetSize(boardWidth, height)
            end
            for side, rows in ipairs(rowSets) do
                local panel = panels[side]
                local visible = split or side == 1
                panel.empty:ClearAllPoints()
                panel.empty:SetPoint("TOPLEFT", 5, -top - 4)
                if visible then panel:Show() else panel:Hide() end
                if split then panel.titleButton:Show() else panel.titleButton:Hide() end
                panel.title:SetTextColor(0.55, 0.72, 0.86, 1)
                if side == activePanel then panel.title:SetTextColor(0.94, 0.97, 1, 1) end
                if #panel.rows ~= #rows then changed = true end
                for index, row in ipairs(rows) do
                    if not panel.rows[index] or panel.rows[index].id ~= row.id then changed = true; break end
                end
                panel.rows = rows
                local geometry, positions
                if visible then geometry, positions = actions.measure(side, rows) end
                local targetRows = {}
                for index, item in ipairs(rows) do
                    local boxes = positions and positions[item.id]
                    local box = boxes and (boxes.l or boxes.r or boxes.v)
                    if box then targetRows[box.row] = index end
                end
                panel:SetHeight(height)
                panel.title:SetText(L(side == 1 and "Main Panel" or "Side Panel"))
                panel.empty:SetText(#rows == 0 and L("No visible stats") or "")
                local labelWidth = 0
                for index, item in ipairs(rows) do
                    local row = panel.pool[index] or newRow(panel, side, index)
                    panel.pool[index] = row
                    row.rowID = item.id
                    local b, i = item.block, item.index
                    local rowY = top + (index - 1) * panel.pitch
                    if row.boardTop ~= rowY then
                        row:ClearAllPoints()
                        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -rowY - (row.previewShift or 0))
                        row.boardTop = rowY
                    end
                    if index > 1 and rows[index - 1].block.sectionKey ~= b.sectionKey then
                        row.divider:Show()
                    else
                        row.divider:Hide()
                    end
                    if i then
                        local rating, value = b.ratings[i], b.values[i]
                        if ratingPayloadIsValue then rating, value = "", rating end
                        row.rating:SetText(rating)
                        row.value:SetText(value)
                    else
                        row.rating:SetText("")
                        row.value:SetText(b.repairStr)
                    end
                    local label = model.RowLabel(item, true)
                    row.label:SetText(label)
                    if not split then
                        row.labelWidth = MeasuredOrCached(row.label, row.labelWidth, "GetUnboundedStringWidth", 0)
                        labelWidth = math.max(labelWidth, row.labelWidth or 0)
                    end
                    row.editName = item.customName or (not issecretvalue(label) and label
                        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub(":$", "") or L(model.ids[item.id]))
                    if selectedCell and selectedCell.id == item.id then row.selection:Show() else row.selection:Hide() end
                    row:Show()
                end
                local hideLabels = NormalizeLabelStyle(cached.labelStyle) == "hidden"
                local panelWidth = split and half or math.min(width, 328,
                    math.max(156, math.ceil(labelWidth) + (addon.forever.enabled and 78 or 110)))
                panel.width = panelWidth
                if panel:GetWidth() ~= panelWidth then panel:SetWidth(panelWidth) end
                panel.empty:SetWidth(panelWidth - 10)
                local left = hideLabels and math.floor(panelWidth * 0.37) or 11
                local naturalWidth = geometry and geometry.width or 0
                local reserve = 8
                panel.fit = math.min(1, (panelWidth - left - 5 - reserve) / math.max(1, naturalWidth))
                local offset = left + reserve - math.min(reserve, (geometry and geometry.leftPad or 0) * panel.fit)
                panel.columnCenters = {}
                for index, spec in ipairs(geometry and geometry.columns or {}) do
                    if spec.width > 0 then
                        panel.columnCenters[spec.key or model.cellKeys[index]] = offset + (spec.x + spec.width / 2) * panel.fit
                    end
                end
                for index, row in ipairs(panel.pool) do
                    local item = rows[index]
                    if not item then
                        row.rowID = nil
                        row:Hide()
                    elseif row:GetWidth() ~= panelWidth then
                        row:SetWidth(panelWidth)
                    end
                    for key, handle in pairs(row.handles) do
                        local boxes = item and positions and positions[item.id]
                        local box = boxes and boxes[key]
                        handle.box = box
                        if not box and not (item and key == "l") then
                            handle:Hide()
                            handle.text:Hide()
                        else
                            local target = box and (targetRows[box.gridRow] or index) or index
                            local x = box and offset + (box.x + box.hitOffset) * panel.fit or 11
                            local y = top + (target - 1) * panel.pitch
                            local span = box and math.max(1, box.hitWidth * panel.fit) or math.max(1, left - 12)
                            handle.cellX, handle.cellY = x, y
                            handle:SetSize(span, rowHeight)
                            handle.text:SetJustifyH(box and box.spec.align or "LEFT")
                            handle.text:SetJustifyV("MIDDLE")
                            placeCell(handle, x, y + (row.previewShift or 0))
                            handle.text:Show()
                            handle:Show()
                        end
                    end
                end
            end
            if changed then clearDrag() end
            if editing and (not editing.row:IsShown() or editing.row.rowID ~= editing.id) then closeName() end
            boardWidth = split and width or panels[1].width
            if board:GetWidth() ~= boardWidth then board:SetWidth(boardWidth) end
            board:Show()
            return height, boardWidth
        end
        return board
    end

    function addon.hudLayout.BuildEditor(context, cursor)
        local model, style = addon.hudLayout, addon.settingsDesign
        CursorSection(cursor, "HUD Layout Editor")
        cursor.y = cursor.y + 4
        local editor = CreateFrame("Frame", "StatsProLayoutEditor", context.layoutEditorParent)
        local width = context.scrollChildWidth - 2 * cursor.padX
        editor:SetSize(width, 120)
        editor:SetPoint("TOPLEFT", cursor.padX, cursor.y)
        local buttons, sliders, measurements, visibleRows = {}, {}, {}, {}
        local routing, committed, history = {}, {}, {}
        local layouts = { model.Default(), model.Default() }
        local owner, activation, baseline, keepSide
        local blocks, selectedCell, spacingGesture
        local activePanel = 1
        local route, outer = context.layoutDraft, context.scrollFrame
        local board, refresh

        local function caption(role, x, y, span, parent)
            local text = parent:CreateFontString(nil, "OVERLAY")
            style.ApplyTextRole(text, role)
            text:SetPoint("TOPLEFT", x, y)
            text:SetWidth(span)
            text:SetJustifyH("LEFT")
            return text
        end
        local spacing = CreateFrame("Frame", nil, editor)
        spacing:SetSize(width, 45)
        spacing:SetPoint("TOPLEFT", editor, "TOPLEFT")

        local function encode()
            if not keepSide and routing.displayMode ~= "split" then return model.Encode(layouts[1]) end
            return model.EncodePanels(layouts[1], layouts[2], keepSide)
        end

        local function routingChanged()
            for _, key in ipairs(model.routingKeys) do
                if routing[key] ~= committed[key] then return true end
            end
            return false
        end

        local function restoreRouting(values)
            for _, key in ipairs(model.routingKeys) do routing[key] = values[key] end
        end

        local function restoreLayout(value)
            local main, side, independent = model.DecodePanels(value)
            layouts[1], layouts[2], keepSide = main or model.Default(), side or model.Default(), independent == true
        end

        local function snapshot()
            local settings = {}
            for _, key in ipairs(model.routingKeys) do settings[key] = routing[key] end
            return { layout = encode(), routing = settings }
        end

        local function remember(before)
            local changed = before.layout ~= encode()
            if not changed then
                for _, key in ipairs(model.routingKeys) do
                    if before.routing[key] ~= routing[key] then changed = true; break end
                end
            end
            if changed then
                history[#history + 1] = before
                if #history > 24 then table.remove(history, 1) end
            end
        end

        local function finishSpacing()
            if not spacingGesture then return end
            remember(spacingGesture.before)
            spacingGesture = nil
        end

        local function writable()
            return editor:IsVisible() and not addon.hudPresets.session
                and addon.profileRuntime.ReadCombatState() == false
        end

        local function syncOwner()
            local current = addon.dbRuntime.GetActiveSettings()
            local count = addon.profileRuntime.activationCount
            local main, side, independent = model.DecodePanels(GetDB("hudLayout"))
            if not main then main, side = model.Default(), model.Default() end
            local fingerprint = independent and model.EncodePanels(main, side, true) or model.Encode(main)
            local changed = not rawequal(current, owner) or count ~= activation or fingerprint ~= baseline
            if not changed then
                for _, key in ipairs(model.routingKeys) do
                    if committed[key] ~= cached[key] then changed = true; break end
                end
            end
            if not changed then return false end
            owner, activation, baseline = current, count, fingerprint
            layouts[1], layouts[2], keepSide = main, side, independent == true
            for _, key in ipairs(model.routingKeys) do committed[key] = cached[key] end
            restoreRouting(committed)
            activePanel, selectedCell = 1, nil
            spacingGesture = nil
            wipe(history)
            if board then board.CancelDrag() end
            return true
        end

        function route:Get(key)
            if owner then return routing[key] end
            return GetDB(key)
        end

        function route:Set(key, value)
            if not writable() or board.IsDragging() then return end
            if syncOwner() then refresh(); return end
            if not addon.dbRuntime.GetWritableSettings(false, key) or routing[key] == value then return end
            finishSpacing()
            local before = snapshot()
            if key == "displayMode" and routing.displayMode == "split" then
                keepSide = keepSide or model.Encode(layouts[1]) ~= model.Encode(layouts[2])
            end
            routing[key] = value
            if key == "displayMode" then
                if value == "split" and not keepSide then layouts[2] = model.Decode(model.Encode(layouts[1])) end
                activePanel, selectedCell = 1, nil
            elseif key ~= "splitSectionHeaders" then
                local gear = { showItemLevel = "splitItemLevel", showDurability = "splitDurability",
                    showRepairCost = "splitRepairCost" }
                for _, layout in ipairs(layouts) do
                    for id in pairs(layout.assigned or {}) do
                        local section = model.sectionsByID[id]
                        local category = gear[id] or ((section == "Utility" or section == "Tertiary")
                            and "splitTertiary" or "split" .. section)
                        if category == key then layout.assigned[id] = nil end
                    end
                end
            end
            remember(before)
            refresh()
        end

        local function wheel(frame)
            frame:EnableMouseWheel(true)
            frame:SetScript("OnMouseWheel", function(_, delta)
                local handler = outer:GetScript("OnMouseWheel")
                if handler then
                    handler(outer, delta)
                else
                    local limit = outer:GetVerticalScrollRange()
                    outer:SetVerticalScroll(math.max(0, math.min(limit, outer:GetVerticalScroll() - delta * 40)))
                end
            end)
        end

        local function point(elapsed, surface, allowOutsideViewport)
            local x, y = GetCursorPosition()
            local scale, left, top = surface:GetEffectiveScale(), surface:GetLeft(), surface:GetTop()
            if not SAFE_NUM.IsCleanFiniteNumber(x) or not SAFE_NUM.IsCleanFiniteNumber(y)
                or not SAFE_NUM.IsCleanFiniteNumber(scale) or scale <= 0
                or not SAFE_NUM.IsCleanFiniteNumber(left) or not SAFE_NUM.IsCleanFiniteNumber(top) then return end
            local cursorY = y
            x, y = x / scale - left, top - y / scale
            local viewportTop, viewportHeight = outer:GetTop(), outer:GetHeight()
            if SAFE_NUM.IsCleanFiniteNumber(viewportTop) and SAFE_NUM.IsCleanFiniteNumber(viewportHeight)
                and viewportHeight > 0 then
                local viewportY = y + viewportTop - top
                if not allowOutsideViewport and (viewportY < 0 or viewportY > viewportHeight) then return end
                if elapsed then
                    local direction = viewportY < 18 and -1 or (viewportY > viewportHeight - 18 and 1 or 0)
                    if direction ~= 0 and outer.GetVerticalScrollRange then
                        local offset = outer:GetVerticalScroll()
                        local limit = outer:GetVerticalScrollRange()
                        outer:SetVerticalScroll(math.max(0, math.min(limit, offset + direction * math.min(elapsed, 0.05) * 200)))
                        local nextTop = surface:GetTop()
                        if SAFE_NUM.IsCleanFiniteNumber(nextTop) then y = nextTop - cursorY / scale end
                    end
                end
            end
            return x, y
        end

        local function styleMeasurement(preview, source)
            if source.appliedFont and (preview.appliedFont ~= source.appliedFont
                or preview.appliedSize ~= source.appliedSize or preview.appliedFontFlags ~= source.appliedFontFlags) then
                local applied = true
                for _, region in ipairs(preview:FontRegions()) do
                    if not addon.fontRuntime.setRegionFont(region, source.appliedFont,
                        source.appliedSize, source.appliedFontFlags) then applied = false end
                end
                if applied then
                    preview.appliedFont, preview.appliedSize, preview.appliedFontFlags =
                        source.appliedFont, source.appliedSize, source.appliedFontFlags
                    preview.cachedLabelW, preview.cachedRatingW, preview.cachedValueW = nil, nil, nil
                    preview.cachedLabelH, preview.cachedRatingH, preview.cachedValueH = nil, nil, nil
                end
            end
            preview:ApplyTextAlpha(cached.textAlpha or 1)
            preview.backgroundTexture:SetColorTexture(0, 0, 0, cached.panelBackgroundAlpha or 0)
        end

        local function measure(panel, rows)
            local surface = measurements[panel]
            if not surface then
                surface = model.NewGridMeasurement(editor, "StatsProLayoutMeasure" .. panel)
                measurements[panel] = surface
            end
            styleMeasurement(surface, panel == 2 and defensivePanel or mainPanel)
            surface.previewLayout = layouts[panel]
            surface.editGeometry, surface.editPositions = nil, nil
            local labelStyle = NormalizeLabelStyle(cached.labelStyle)
            local sectionStyle = model.ShowSections(routing.displayMode, routing, labelStyle) and labelStyle or nil
            local bucket = NewRenderBucket()
            bucket.cellLayout = true
            model.BuildBucket(rows, sectionStyle, bucket)
            RenderBucket(surface, bucket)
            surface.frame:Hide()
            return surface.editGeometry, surface.editPositions or {}
        end

        local function beginEdit()
            if syncOwner() then refresh(); return false end
            finishSpacing()
            return writable()
        end

        local function selectCell(panel, id, key)
            if not beginEdit() then return false end
            activePanel = panel
            selectedCell = { panel = panel, id = id, key = key }
            refresh()
            return true
        end

        local function rename(id, raw)
            if not beginEdit() or not model.ids[id] or not addon.dbRuntime.IsCleanType(raw, "string") then return false end
            local name
            if #raw <= model.maxNameLength * 4 and raw:match("^ *$") then
                name = nil
            else
                name = #raw <= model.maxNameLength * 4 and addon.profileOps.NormalizeNameShape(raw, model.maxNameLength) or nil
                if not name then PrintMsg(L("Enter a valid stat name.")); return false end
            end
            local main = layouts[1]
            local previous = main.names and main.names[id]
            if previous == name then return true end
            local before = snapshot()
            main.names = main.names or {}
            main.names[id] = name
            if not model.DecodePanels(encode()) then
                main.names[id] = previous
                PrintMsg(L("Could not apply the HUD layout."))
                return false
            end
            remember(before)
            refresh()
            return true
        end

        local function moveRow(sourcePanel, targetPanel, id, targetID, after)
            if not beginEdit() then return end
            local source, target = layouts[sourcePanel], layouts[targetPanel]
            local sourceRows, grouped = visibleRows[sourcePanel], model.GroupsRows(routing.displayMode, routing)
            local before = snapshot()
            if sourcePanel == targetPanel then
                if not targetID or not model.MoveRow(source, sourceRows, id, targetID, after, grouped) then return end
            else
                local moved
                for _, row in ipairs(sourceRows) do if row.id == id then moved = row; break end end
                if not moved or routing.displayMode ~= "split" then return end
                local targetRows = model.CollectRows(blocks, "split", routing, targetPanel == 2, target, source)
                if targetID then
                    local index = targetRows[#targetRows].id == targetID and after and 1 or #targetRows + 1
                    table.insert(targetRows, index, moved)
                    if not model.MoveRow(target, targetRows, id, targetID, after, false) then return end
                else
                    local present = false
                    for _, other in ipairs(target.order) do if other == id then present = true; break end end
                    if not present then target.order[#target.order + 1] = id end
                end
                if source.assigned then source.assigned[id] = nil end
                if (routing[moved.block.splitKey] == true) ~= (targetPanel == 2) then
                    target.assigned = target.assigned or {}
                    target.assigned[id] = true
                end
            end
            activePanel = targetPanel
            if selectedCell then selectedCell.panel = targetPanel end
            remember(before)
            refresh()
        end

        local function moveCell(panel, id, key, dx, destination)
            if not beginEdit() then return false end
            local layout = layouts[panel]
            local geometry, positions = measure(panel, visibleRows[panel])
            local origin = positions[id] and positions[id][key]
            local destinationBoxes = positions[destination]
            local target = destinationBoxes and (destinationBoxes.l or destinationBoxes.r or destinationBoxes.v)
            if not origin or not target or math.abs(dx) > model.maxColumnOffset then return false end
            local dy = target.row - origin.row
            local oldOffset = origin.dx or 0
            -- A drag into the adjacent column snaps to the last free position.
            -- Compare the measured cells, including their resolved positions, so
            -- a long localized label cannot be covered by an incoming value.
            local base = origin.x + origin.hitOffset - oldOffset
            local minimum = (geometry.leftPad or 0) - model.cellEdgeRoom
            local maximum = geometry.width - (geometry.rightPad or 0) + model.cellEdgeRoom
            local function fits(candidate)
                local left, right = base + candidate, base + candidate + origin.hitWidth
                if left < minimum or right > maximum then return false end
                for _, boxes in pairs(positions) do
                    for _, other in pairs(boxes) do
                        local otherLeft = other.x + other.hitOffset
                        if other ~= origin and (other.gridRow or other.row) == target.row
                            and left < otherLeft + other.hitWidth and otherLeft < right then return false end
                    end
                end
                return true
            end
            if dy == 0 then
                local step = model.cellColumnStep
                while not fits(dx) and math.abs(dx - oldOffset) >= step do
                    dx = dx + (dx > oldOffset and -step or step)
                end
            end
            if not fits(dx) then return false end
            local before = snapshot()
            local offsets = layout.cells[id] or {}
            local previous = offsets[key]
            offsets[key] = (dx ~= 0 or dy ~= 0) and { x = dx, y = dy, grid = true } or nil
            layout.cells[id] = next(offsets) and offsets or nil
            local _, resolved = measure(panel, visibleRows[panel])
            local placed = resolved[id] and resolved[id][key]
            if not placed or (dx ~= 0 or dy ~= 0) and (placed.dx ~= dx or placed.gridRow ~= target.row)
                or not model.DecodePanels(encode()) then
                offsets[key] = previous
                layout.cells[id] = next(offsets) and offsets or nil
                refresh()
                return false
            end
            activePanel, selectedCell = panel, { panel = panel, id = id, key = key }
            remember(before)
            refresh()
            return true
        end

        local function action(key, label, parent, x, y, span, callback)
            local button = style.CreateShellButton(parent, "StatsProLayoutEditor" .. key,
                key == "apply" and "primary" or "field")
            button:SetSize(span, 25)
            button:SetPoint("TOPLEFT", x, y)
            wheel(button)
            button:SetScript("OnClick", function(control)
                if not style.IsControlEnabled(control) or board.IsDragging() or not beginEdit() then return end
                board.CancelDrag()
                callback()
                refresh()
            end)
            if label then PushLocalizedLabel(function() button:SetText(L(label)) end) end
            buttons[key] = button
            return button
        end

        local function numericColumn()
            if selectedCell and selectedCell.key == "r" then return "r" end
            if selectedCell and selectedCell.key == "v" then return "v" end
            return cached.showPercentage and "v" or model.RatingPayloadColumn()
        end

        local alignmentButtons = {}
        for group, prefix in ipairs({ "align", "alignValue" }) do
            for index, label in ipairs({ "Left", "Center", "Right" }) do
                local direction = label:upper()
                local function column() return group == 1 and "l" or numericColumn() end
                local button = action(prefix .. label, nil, editor, 0, -48, 24, function()
                        local before = snapshot()
                        layouts[activePanel][model.alignmentField[column()]] = direction
                        remember(before)
                    end)
                for line, size in ipairs({ 14, 8, 12 }) do
                    local bar = button:CreateTexture(nil, "OVERLAY")
                    bar:SetSize(size, 1)
                    local offset = direction == "LEFT" and (size - 14) / 2
                        or (direction == "RIGHT" and (14 - size) / 2 or 0)
                    bar:SetPoint("CENTER", button, "CENTER", offset, 6 - line * 3)
                    bar:SetColorTexture(0.82, 0.9, 1, 1)
                end
                style.AttachTooltip(button, function()
                    local key = column()
                    return string.format(L("Align: %s"), L(key == "l" and "Stats" or (key == "r" and "Rating" or "Values"))), L(label)
                end)
                alignmentButtons[#alignmentButtons + 1] = { button = button, direction = direction, column = column,
                    group = group, index = index }
            end
        end

        ---@param key "rowGap"|"columnGap"
        local function spacingControl(key, title, x, max)
            local span = math.floor((width - 20) / 2)
            local label = caption("body", x, 0, span, spacing)
            local slider = CreateFrame("Slider", "StatsProLayoutEditor" .. key, spacing)
            slider:SetPoint("TOPLEFT", spacing, "TOPLEFT", x, -17)
            slider:SetSize(span, 24)
            wheel(slider)
            slider:SetOrientation("HORIZONTAL")
            slider:EnableMouse(true)
            slider:SetMinMaxValues(0, max)
            slider:SetValueStep(1)
            slider:SetObeyStepOnDrag(true)
            local track = slider:CreateTexture(nil, "BACKGROUND")
            track:SetPoint("LEFT", slider, "LEFT", 4, 0)
            track:SetPoint("RIGHT", slider, "RIGHT", -4, 0)
            track:SetHeight(3)
            local thumb = slider:CreateTexture(nil, "ARTWORK")
            thumb:SetColorTexture(1, 1, 1, 1)
            thumb:SetSize(10, 16)
            slider:SetThumbTexture(thumb)
            slider.statsProThumb, slider.statsProTrack, slider.statsProLabel = thumb, track, label
            style.RegisterControl(slider, "slider")
            style.HookControl(slider)
            style.RefreshControl(slider)
            local syncing = false
            local function updateCaption()
                label:SetText(string.format(L(title), layouts[activePanel][key]))
            end
            PushLocalizedLabel(updateCaption)
            sliders[key] = function()
                syncing = true
                local value = layouts[activePanel][key]
                if slider:GetValue() ~= value then slider:SetValue(value) end
                updateCaption()
                syncing = false
            end
            slider:SetScript("OnMouseDown", function()
                if not writable() or board.IsDragging() or not beginEdit() then return end
                spacingGesture = { key = key, before = snapshot() }
            end)
            slider:SetScript("OnMouseUp", function()
                if not spacingGesture or spacingGesture.key ~= key then return end
                if not syncOwner() then finishSpacing() end
                refresh()
            end)
            slider:SetScript("OnValueChanged", function(_, value)
                if syncing then return end
                if not writable() or board.IsDragging() or syncOwner() then
                    refresh()
                    return
                end
                if not SAFE_NUM.IsCleanFiniteNumber(value) then return end
                local before = not spacingGesture and snapshot()
                local layout = layouts[activePanel]
                layout[key] = math.max(0, math.min(max, math.floor(value + 0.5)))
                if before then remember(before) end
                refresh()
            end)
        end
        spacingControl("rowGap", "Row gap: %d", 0, model.maxRowGap)
        spacingControl("columnGap", "Column gap: %d", math.floor((width + 20) / 2), model.maxColumnGap)

        action("undo", "Undo", context.layoutActions, 0, -8, 80, function()
            local previous = table.remove(history)
            if not previous then return end
            restoreLayout(previous.layout)
            restoreRouting(previous.routing)
        end)
        action("reset", "Reset Layout", context.layoutActions, 86, -8, 114, function()
            local before = snapshot()
            layouts[1], layouts[2], keepSide = model.Default(), model.Default(), false
            selectedCell = nil
            remember(before)
        end)
        action("cancel", "Cancel", context.layoutActions, width - 206, -8, 104, function()
            restoreLayout(baseline)
            restoreRouting(committed)
            selectedCell = nil
            wipe(history)
        end)
        action("apply", "Apply", context.layoutActions, width - 92, -8, 104, function()
            if not addon.hudPresets.BeforeManualEdit("displayMode") or syncOwner() then return end
            local db = addon.dbRuntime.GetWritableSettings(true, "hudLayout")
            if not rawequal(db, owner) or not db then return end
            local encoded = encode()
            local validated, _, independent = model.DecodePanels(encoded)
            local geometryChanged = encoded ~= baseline
            if (not geometryChanged and not routingChanged()) or not validated then return end
            local previous, oldBaseline = db.hudLayout, baseline
            local previousRouting = {}
            local positionsBefore = addon.profileOps.CapturePositionFields(db)
            local mainOrigin = geometryChanged and mainPanel:CaptureLayoutOrigin()
            local sideOrigin = geometryChanged and defensivePanel:CaptureLayoutOrigin()
            if geometryChanged then db.hudLayout = encoded ~= "" and encoded or nil end
            for _, key in ipairs(model.routingKeys) do
                previousRouting[key] = rawget(db, key)
                if routing[key] ~= committed[key] then db[key] = routing[key] end
                committed[key] = routing[key]
            end
            baseline = encoded
            local applied, reanchored = pcall(function()
                CacheSettings()
                if not addon:RunUpdateStatsSafe() then return false end
                mainPanel:PreserveLayoutOrigin(mainOrigin, db)
                defensivePanel:PreserveLayoutOrigin(sideOrigin, db)
                addon.panelEditRuntime.Refresh()
                return true
            end)
            if not applied or not reanchored then
                db.hudLayout, baseline = previous, oldBaseline
                for _, key in ipairs(model.routingKeys) do db[key] = previousRouting[key] end
                addon.profileOps.RestorePositionFields(db, positionsBefore)
                if mainOrigin then pcall(mainPanel.LoadPosition, mainPanel) end
                if sideOrigin then pcall(defensivePanel.LoadPosition, defensivePanel) end
                if pcall(CacheSettings) then
                    for _, key in ipairs(model.routingKeys) do committed[key] = cached[key] end
                    addon:RunUpdateStatsSafe()
                    pcall(addon.panelEditRuntime.Refresh)
                end
                PrintMsg(L("Could not apply the HUD layout."))
            else
                keepSide = independent
                if not keepSide then layouts[2] = model.Decode(encoded) end
                board.CancelDrag()
                wipe(history)
                addon.hudPresets.RefreshUI()
            end
        end)

        local function selectPanel(panel)
            if not beginEdit() then return end
            activePanel, selectedCell = panel, nil
            refresh()
        end
        board = model.BuildRowBoard(editor, width, wheel, point, writable, {
            move = moveRow, moveCell = moveCell, select = selectCell, rename = rename,
            measure = measure, selectPanel = selectPanel,
        })
        refresh = function(nextBlocks)
            if not editor:IsVisible() then return end
            syncOwner()
            if nextBlocks then blocks = nextBlocks end
            blocks = blocks or BuildRenderBlocks()
            local mode = routing.displayMode or "flat"
            local split = mode == "split"
            if not split then activePanel = 1 end
            visibleRows[1] = model.CollectRows(blocks, mode, routing, false, layouts[1], layouts[2])
            visibleRows[2] = split and model.CollectRows(blocks, mode, routing, true, layouts[2], layouts[1]) or {}
            if selectedCell then
                local found
                for _, row in ipairs(visibleRows[selectedCell.panel]) do if row.id == selectedCell.id then found = true; break end end
                if not found then selectedCell = nil end
            end
            local height = board.Refresh(visibleRows[1], visibleRows[2], layouts[1], layouts[2],
                split, model.GroupsRows(mode, routing), selectedCell, activePanel)
            local editorHeight = 75 + height
            if editor:GetHeight() ~= editorHeight then editor:SetHeight(editorHeight) end
            local panelX, panelWidth, centers = board.AlignmentGeometry(activePanel)
            local labelCenter = centers.l or panelWidth * 0.30
            local valueCenter = centers[numericColumn()] or panelWidth * 0.80
            local groupWidth = 76
            local labelX = math.max(0, math.min(panelWidth - 2 * groupWidth - 4, labelCenter - groupWidth / 2))
            local valueX = math.max(labelX + groupWidth + 4, math.min(panelWidth - groupWidth, valueCenter - groupWidth / 2))
            for _, entry in ipairs(alignmentButtons) do
                local button = entry.button
                local alignment = model.ColumnAlignment(layouts[activePanel], entry.column())
                local x = panelX + (entry.group == 1 and labelX or valueX) + (entry.index - 1) * 26
                if button.alignmentX ~= x then
                    button.alignmentX = x
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", editor, "TOPLEFT", x, -48)
                end
                button.statsProButtonRole = alignment == entry.direction and "primary" or "field"
                style.RefreshShellButton(button)
            end
            for _, sync in pairs(sliders) do sync() end
            local canUndo = #history > 0
            local dirty = encode() ~= baseline or routingChanged()
            style.SetControlBlocked(buttons.undo, "dependency", not canUndo)
            if canUndo then buttons.undo:Show() else buttons.undo:Hide() end
            style.SetControlBlocked(buttons.apply, "dependency", not dirty, "message", "No layout changes to apply.")
            style.SetControlBlocked(buttons.cancel, "dependency", not dirty)
            if route.refresh then route.refresh(mode) end
        end

        wheel(editor)
        wheel(spacing)
        wheel(context.layoutActions)
        style.RegisterMutationControl(buttons.apply)
        editor:SetScript("OnShow", function() refresh(BuildRenderBlocks()) end)
        editor:SetScript("OnHide", function()
            board.CancelDrag()
            finishSpacing()
            blocks = nil
        end)
        context.frame:HookScript("OnHide", function()
            owner, activation, baseline, selectedCell = nil, nil, nil, nil
        end)
        model.IsEditorVisible = function() return editor:IsVisible() end
        model.RefreshPreview = refresh
        PushRefresher(function()
            if editor:IsVisible() then refresh(BuildRenderBlocks()) end
        end)
        return editor, -cursor.y
    end
end
