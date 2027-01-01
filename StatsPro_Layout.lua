local _, addon = ...

-- The serialized model and row ordering are shared by the HUD and its editor.
function addon.InstallLayoutModel(issecretvalue)
    addon.hudLayout = {
        canvasActive = false,
        maxRows = 64,
        maxNameLength = 28,
        -- Main also carries names, goals, rules and styles for both panels.
        -- Forever has 51 rows, each with up to 28 four-byte characters.
        maxPanelBytes = addon.forever.enabled and 19000 or 9500,
        maxSideBytes = 9500,
        maxRowGap = 16,
        maxColumnGap = 32,
        maxColumnWidth = 512,
        minHorizontalWidth = 120,
        maxHorizontalWidth = 1920,
        minHorizontalHeight = 20,
        maxHorizontalHeight = 600,
        defaultColumnGap = 6,
        shortSectionGap = 5,
        maxColumnOffset = 160,
        cellColumnStep = 4,
        cellEdgeRoom = 32,
        cellKeys = { "l", "r", "v" },
        alignment = { L = "LEFT", C = "CENTER", R = "RIGHT" },
        alignmentField = { l = "align", r = "ratingAlign", v = "valueAlign" },
        defaultAlignment = { l = "RIGHT", r = "RIGHT", v = "LEFT" },
    }

    ---@class StatsProHUDLayout
    ---@field align "LEFT"|"CENTER"|"RIGHT"
    ---@field ratingAlign string?
    ---@field valueAlign string?
    ---@field rowGap number
    ---@field columnGap number
    ---@field horizontalWidth number
    ---@field horizontalHeight number
    ---@field widths table<string, number>?
    ---@field labelOffset number?
    ---@field ratingOffset number?
    ---@field valueOffset number?
    ---@field order string[]
    ---@field assigned table<string, boolean>?
    ---@field names table<string, string>?
    ---@field rules table<string, string>?
    ---@field formats table<string, string>?
    ---@field visuals table<string, string>?
    ---@field goals table<string, number>?
    ---@field styles table<string, {scale: number, opacity: number?, border: boolean?}>?
    ---@field cells table<string, table<string, { x: number, y: number, grid: boolean? }>>?

    -- A width is a minimum. A newly visible or longer value can always grow
    -- its slot, and a disabled column cannot reserve any space.
    function addon.hudLayout.ColumnWidth(layout, key, measured)
        if measured > 0 and layout and layout.widths then
            return math.max(measured, layout.widths[key] or 0)
        end
        return measured
    end

    function addon.hudLayout.ColumnAlignment(layout, key)
        local model = addon.hudLayout
        return (layout and layout[model.alignmentField[key]]) or model.defaultAlignment[key]
    end

    function addon.hudLayout.AlignOffset(align, width)
        if align == "RIGHT" then return width end
        if align == "CENTER" then return width * 0.5 end
        return 0
    end

    ---@return StatsProHUDLayout
    function addon.hudLayout.Default()
        return { align = "RIGHT", rowGap = 0, columnGap = addon.hudLayout.defaultColumnGap,
            horizontalWidth = 0, horizontalHeight = 0,
            labelOffset = 0, ratingOffset = 0, valueOffset = 0, order = {}, cells = {} }
    end

    function addon.hudLayout.EscapeName(name)
        return (name:gsub("[%%,;^~]", function(char) return string.format("%%%02X", char:byte()) end))
    end

    function addon.hudLayout.IsRated(id)
        local sections = addon.hudLayout.sectionsByID
        local group = sections and sections[id]
        return not addon.forever.enabled and (group == "Offensive" or group == "Tertiary")
    end

    function addon.hudLayout.ValidFormat(value, id)
        return (value == "r" or value == "v") and addon.hudLayout.IsRated(id)
    end

    local model = addon.hudLayout
    model.maxLayoutBytes = model.maxPanelBytes + 1 + model.maxSideBytes
    model.VisualStyles = { "number", "bar", "goal", "delta", "card", "icon", "ring" }
    function model.ValidVisual(code, id)
        if issecretvalue(id) or issecretvalue(code) or type(id) ~= "string" or not model.ids[id]
            or id == "showRepairCost" then return false end
        for _, name in ipairs(model.VisualStyles) do if name == code then return true end end
        return false
    end
    function model.ValidGoal(n, id)
        return model.ValidVisual("goal", id) and not issecretvalue(n) and type(n) == "number"
            and n > 0 and n <= 9999999.99 and math.floor(n * 100 + 0.5) / 100 == n
    end
    local scales = { 80, 100, 125 }
    local function styleCode(entry)
        if not addon.dbRuntime.IsCleanTable(entry) then return nil end
        local scale, opacity, border = rawget(entry, "scale"), rawget(entry, "opacity"), rawget(entry, "border")
        if issecretvalue(scale) or issecretvalue(opacity) or issecretvalue(border)
            or (border ~= nil and border ~= true) or (scale ~= 80 and scale ~= 100 and scale ~= 125)
            or (opacity ~= nil and (type(opacity) ~= "number" or opacity < 0 or opacity > 100 or opacity % 25 ~= 0)) then return nil end
        return (scale == 80 and "1" or scale == 100 and "2" or "3")
            .. (opacity and (opacity / 25 + 1) or 0) .. (border and "1" or "0")
    end
    local function decodeStyle(value, id)
        if value == "200" or not value:match("^[123][0-5][01]$") or not model.ValidVisual("bar", id) then return false end
        local opacity = tonumber(value:sub(2, 2))
        return true, { scale = scales[tonumber(value:sub(1, 1))], opacity = opacity > 0 and (opacity - 1) * 25 or nil,
            border = value:sub(3) == "1" or nil }
    end
    model.StyleCode = styleCode
    -- Store hundredths, keeping profile strings locale-independent.
    local function decodeGoal(value, id)
        if not value:match("^[1-9]%d*$") or #value > 9 then return false end
        local n = tonumber(value) / 100
        return model.ValidGoal(n, id), n
    end

    -- Read optional key/value sections from the end, after removing custom names.
    local function decodeOptions(value, separator, accepts)
        local start = value:find(separator, 1, true)
        if not start then return value end
        local list, options = value:sub(start + 1), {}
        local bytes, count = 0, 0
        for token in list:gmatch("[^,]+") do
            local id, option = token:match("^(show[%a][%w]*)%.([a-z0-9]+)$")
            if not id or not addon.hudLayout.ids[id] or options[id] then return nil end
            local valid, decoded = accepts(option, id)
            if not valid then return nil end
            count, bytes = count + 1, bytes + #token
            if count > addon.hudLayout.maxRows then return nil end
            options[id] = decoded or option
        end
        if count == 0 or bytes + count - 1 ~= #list then return nil end
        return value:sub(1, start - 1), options
    end

    -- Strip dimensions are unscaled UI units. Omit the automatic pair so
    -- existing layouts keep their original profile and transfer strings.
    local function dimension(value, minimum, maximum)
        if addon.IsCleanFiniteNumber(value) and value >= minimum and value <= maximum
            and value == math.floor(value) then return value end
        return 0
    end
    local function stripSize(width, height)
        width = dimension(width, model.minHorizontalWidth, model.maxHorizontalWidth)
        height = dimension(height, model.minHorizontalHeight, model.maxHorizontalHeight)
        if width == 0 and height == 0 then return "" end
        return string.format("&%d,%d", width, height)
    end

    ---@return StatsProHUDLayout?
    function addon.hudLayout.Decode(value)
        if issecretvalue(value) or type(value) ~= "string" or #value > model.maxPanelBytes then return nil end
        if value == "" then return model.Default() end
        local names
        local nameSeparator = value:find("^", 1, true)
        if nameSeparator then
            local list = value:sub(nameSeparator + 1)
            value = value:sub(1, nameSeparator - 1)
            names = {}
            local count, bytes = 0, 0
            for token in list:gmatch("[^,]+") do
                local id, encoded = token:match("^(show[%a][%w]*)%.(.+)$")
                if not id or #id > 32 or (model.ids and not model.ids[id]) or names[id] then return nil end
                local name = (encoded:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
                if not addon.profileOps.NormalizeNameShape(name, model.maxNameLength)
                    or name ~= name:match("^ *(.-) *$") or encoded ~= model.EscapeName(name) then return nil end
                count, bytes = count + 1, bytes + #token
                if count > model.maxRows then return nil end
                names[id] = name
            end
            if count == 0 or bytes + count - 1 ~= #list then return nil end
        end
        local rules, formats, visuals, goals, styles
        value, styles = decodeOptions(value, "*", decodeStyle)
        if not value then return nil end
        value, goals = decodeOptions(value, "$", decodeGoal)
        if not value then return nil end
        value, visuals = decodeOptions(value, "?", model.ValidVisual)
        if not value then return nil end
        for id, code in pairs(visuals or {}) do
            if code == "goal" and not (goals and goals[id]) then return nil end
        end
        for id in pairs(goals or {}) do
            local code = visuals and visuals[id]
            if code ~= "goal" and code ~= "ring" and code ~= "bar" then return nil end
        end
        value, rules = decodeOptions(value, "!", model.ValidRule)
        if not value then return nil end
        value, formats = decodeOptions(value, "#", model.ValidFormat)
        if not value then return nil end
        local horizontalWidth, horizontalHeight = 0, 0
        local sizeSeparator = value:find("&", 1, true)
        if sizeSeparator then
            local size = value:sub(sizeSeparator)
            local w, h = size:match("^&(%d%d?%d?%d?),(%d%d?%d?)$")
            if not w then return nil end
            horizontalWidth, horizontalHeight = tonumber(w), tonumber(h)
            if stripSize(horizontalWidth, horizontalHeight) ~= size then return nil end
            value = value:sub(1, sizeSeparator - 1)
        end
        local assigned
        local assignmentSeparator = value:find("~", 1, true)
        if assignmentSeparator then
            local list = value:sub(assignmentSeparator + 1)
            value = value:sub(1, assignmentSeparator - 1)
            assigned = {}
            local ids = {}
            for id in list:gmatch("[^,]+") do
                if #ids == model.maxRows or #id > 32 or not id:match("^show[%a][%w]*$")
                    or (model.ids and not model.ids[id]) or assigned[id] then return nil end
                ids[#ids + 1], assigned[id] = id, true
            end
            if #ids == 0 or table.concat(ids, ",") ~= list then return nil end
        end
        local suffix
        local separator = value:find("|", 1, true)
        if separator then
            suffix = value:sub(separator + 1)
            value = value:sub(1, separator - 1)
            if suffix == "" then return nil end
        end
        local widths
        if value:find("+", 1, true) then
            local base, l, r, v = value:match("^(.-)%+(%d%d?%d?),(%d%d?%d?),(%d%d?%d?)$")
            if not base then return nil end
            widths = { l = tonumber(l), r = tonumber(r), v = tonumber(v) }
            local largest = math.max(widths.l, widths.r, widths.v)
            if largest == 0 or largest > model.maxColumnWidth
                or value ~= base .. string.format("+%d,%d,%d", widths.l, widths.r, widths.v) then return nil end
            value = base
        end
        local ratingAlign, valueAlign
        if value:find("@", 1, true) then
            local base
            base, ratingAlign, valueAlign = value:match("^(.-)@([LCR])([LCR])$")
            if not base then return nil end
            value = base
        end
        local align, rowGap, columnGap, list, labelOffset, ratingOffset, valueOffset =
            value:match("^([LCR]):(%d%d?):(%d%d?):([%w,]*):(-?%d%d?%d?),(-?%d%d?%d?),(-?%d%d?%d?)$")
        if not align then align, rowGap, columnGap, list = value:match("^([LCR]):(%d%d?):(%d%d?):([%w,]*)$") end
        rowGap, columnGap = tonumber(rowGap), tonumber(columnGap)
        if not align or rowGap > addon.hudLayout.maxRowGap or columnGap > addon.hudLayout.maxColumnGap then return nil end
        labelOffset, ratingOffset, valueOffset = tonumber(labelOffset) or 0, tonumber(ratingOffset) or 0, tonumber(valueOffset) or 0
        if math.max(math.abs(labelOffset), math.abs(ratingOffset), math.abs(valueOffset)) > addon.hudLayout.maxColumnOffset then
            return nil
        end
        local order, seen = {}, {}
        for id in list:gmatch("[^,]+") do
            if #id > 32 or not id:match("^show[%a][%w]*$") or seen[id] or #order == addon.hudLayout.maxRows
                or (addon.hudLayout.ids and not addon.hudLayout.ids[id]) then
                return nil
            end
            seen[id] = true
            order[#order + 1] = id
        end
        if table.concat(order, ",") ~= list then return nil end
        local cells = {}
        if suffix then
            local count, length = 0, 0
            for token in suffix:gmatch("[^,]+") do
                local id, key, x, y, grid = token:match("^(show[%a][%w]*)%.([lrv])%.(-?%d%d?%d?)%.(-?%d%d?%d?)(g?)$")
                x, y = tonumber(x), tonumber(y)
                count = count + 1
                if not id or #id > 32 or (model.ids and not model.ids[id])
                    or math.abs(x) > model.maxColumnOffset
                    or (grid == "g" and (x % model.cellColumnStep ~= 0 or math.abs(y) > model.maxRows))
                    or (grid == "" and math.abs(y) > model.maxColumnOffset)
                    or (x == 0 and y == 0) or (id == "showRepairCost" and key == "r")
                    or (cells[id] and cells[id][key]) or count > model.maxRows * #model.cellKeys then return nil end
                cells[id] = cells[id] or {}
                cells[id][key] = { x = x, y = y, grid = grid == "g" or nil }
                length = length + #token
            end
            if length + count - 1 ~= #suffix then return nil end
        end
        return { align = model.alignment[align], ratingAlign = model.alignment[ratingAlign], widths = widths,
            valueAlign = model.alignment[valueAlign], rowGap = rowGap, columnGap = columnGap,
            horizontalWidth = horizontalWidth, horizontalHeight = horizontalHeight,
            labelOffset = labelOffset, ratingOffset = ratingOffset, valueOffset = valueOffset, order = order,
            cells = cells, assigned = assigned, names = names, rules = rules, formats = formats,
            visuals = visuals, goals = goals, styles = styles }
    end

    local function appendOptions(base, separator, options, encode)
        if not options or not next(options) then return base end
        local tokens = {}
        for id, option in pairs(options) do
            tokens[#tokens + 1] = id .. "." .. (encode and encode(option) or option)
        end
        table.sort(tokens)
        return base .. separator .. table.concat(tokens, ",")
    end

    local function encodeLayout(layout, isSide)
        local labelOffset, ratingOffset, valueOffset = layout.labelOffset or 0, layout.ratingOffset or 0, layout.valueOffset or 0
        local moved = labelOffset ~= 0 or ratingOffset ~= 0 or valueOffset ~= 0
        local ratingAlign, valueAlign = model.ColumnAlignment(layout, "r"), model.ColumnAlignment(layout, "v")
        local alignedNumbers = ratingAlign ~= "RIGHT" or valueAlign ~= "LEFT"
        local widths = layout.widths
        local sized = widths and math.max(widths.l or 0, widths.r or 0, widths.v or 0) > 0
        local defaultGeometry = not sized and layout.align == "RIGHT" and not alignedNumbers and layout.rowGap == 0
            and layout.columnGap == addon.hudLayout.defaultColumnGap and #layout.order == 0
            and not moved and not next(layout.cells or {}) and not next(layout.assigned or {})
        local size = isSide and "" or stripSize(layout.horizontalWidth, layout.horizontalHeight)
        if defaultGeometry and size == "" and not next(layout.names or {}) and not next(layout.rules or {})
            and not next(layout.formats or {}) and not next(layout.visuals or {}) and not next(layout.goals or {})
            and not next(layout.styles or {}) then return "", "" end
        local base = string.format("%s:%d:%d:%s", layout.align:sub(1, 1),
            layout.rowGap, layout.columnGap, table.concat(layout.order, ","))
        if moved then base = base .. string.format(":%d,%d,%d", labelOffset, ratingOffset, valueOffset) end
        if alignedNumbers then base = base .. "@" .. ratingAlign:sub(1, 1) .. valueAlign:sub(1, 1) end
        if sized then base = base .. string.format("+%d,%d,%d", widths.l or 0, widths.r or 0, widths.v or 0) end
        if layout.cells and next(layout.cells) then
            local tokens = {}
            for id, row in pairs(layout.cells) do
                for key, offset in pairs(row) do
                    tokens[#tokens + 1] = string.format("%s.%s.%d.%d%s", id, key, offset.x, offset.y, offset.grid and "g" or "")
                end
            end
            table.sort(tokens)
            base = base .. "|" .. table.concat(tokens, ",")
        end
        if layout.assigned and next(layout.assigned) then
            local ids = {}
            for id in pairs(layout.assigned) do ids[#ids + 1] = id end
            table.sort(ids)
            base = base .. "~" .. table.concat(ids, ",")
        end
        -- Strip size and per-stat options live on Main. Neither makes
        -- the two Split panels independent.
        local geometry = defaultGeometry and "" or base
        base = base .. size
        base = appendOptions(base, "#", layout.formats)
        base = appendOptions(base, "!", layout.rules)
        base = appendOptions(base, "?", layout.visuals)
        base = appendOptions(base, "$", layout.goals, function(n) return math.floor(n * 100 + 0.5) end)
        base = appendOptions(base, "*", layout.styles, styleCode)
        if layout.names and next(layout.names) then
            local names = {}
            for id, name in pairs(layout.names) do names[#names + 1] = id .. "." .. model.EscapeName(name) end
            table.sort(names)
            base = base .. "^" .. table.concat(names, ",")
        end
        return base, geometry
    end

    function addon.hudLayout.Encode(layout)
        return (encodeLayout(layout))
    end

    function addon.hudLayout.DecodePanels(value)
        if issecretvalue(value) or type(value) ~= "string" or #value > model.maxLayoutBytes then return nil end
        local separator = value:find(";", 1, true)
        if separator and #value - separator > model.maxSideBytes then return nil end
        local mainText = separator and value:sub(1, separator - 1) or value
        local sideText = separator and value:sub(separator + 1) or mainText
        -- Older profiles used one layout for both panels. Decode it twice so
        -- editing either panel starts from that layout with independent state.
        local main, side = model.Decode(mainText), model.Decode(sideText)
        if not main or not side then return nil end
        for id in pairs(main.assigned or {}) do
            if side.assigned and side.assigned[id] then return nil end
        end
        if separator and (side.horizontalWidth ~= 0 or side.horizontalHeight ~= 0
            or side.names or side.rules or side.formats or side.visuals or side.goals or side.styles) then return nil end
        side.horizontalWidth, side.horizontalHeight = 0, 0
        side.names, side.rules, side.formats = nil, nil, nil
        side.visuals, side.goals, side.styles = nil, nil, nil
        return main, side, separator ~= nil
    end

    function addon.hudLayout.PanelsDiffer(main, side)
        local mainText, geometry = encodeLayout(main)
        local sideText = encodeLayout(side, true)
        return geometry ~= sideText or next(main.assigned or {}) ~= nil, mainText, sideText
    end

    function addon.hudLayout.EncodePanels(main, side, independent)
        local different, mainText, sideText = addon.hudLayout.PanelsDiffer(main, side)
        if not independent and not different then return mainText end
        return mainText .. ";" .. sideText
    end

    function addon.hudLayout.HasCustomRows(layout)
        return layout and (#layout.order > 0 or next(layout.cells or {}) ~= nil or next(layout.assigned or {}) ~= nil
            or next(layout.names or {}) ~= nil or next(layout.rules or {}) ~= nil or next(layout.formats or {}) ~= nil
            or next(layout.visuals or {}) ~= nil or next(layout.styles or {}) ~= nil)
    end

    function addon.hudLayout.CommitRowOrder(layout, rows, grouped)
        local ordered, visibleIDs = {}, {}
        for _, row in ipairs(rows) do
            ordered[#ordered + 1] = row.id
            visibleIDs[row.id] = true
        end
        local function indexSections(ids)
            local sections, members = {}, {}
            for _, id in ipairs(ids) do
                local section = grouped and addon.hudLayout.sectionsByID[id] or "all"
                if not members[section] then
                    sections[#sections + 1] = section
                    members[section] = {}
                end
                local group = members[section]
                group[#group + 1] = id
            end
            return sections, members
        end
        local oldSections, oldMembers = indexSections(layout.order)
        local newSections, newMembers = indexSections(ordered)
        local sections, nextSection = {}, 1
        for _, section in ipairs(oldSections) do
            if newMembers[section] then
                sections[#sections + 1] = newSections[nextSection]
                nextSection = nextSection + 1
            else
                sections[#sections + 1] = section
            end
        end
        for index = nextSection, #newSections do sections[#sections + 1] = newSections[index] end

        -- Move hidden stats with their categories so showing them again cannot
        -- undo the visible category order. Preserve their order within each group.
        local order = {}
        for _, section in ipairs(sections) do
            local members, nextVisible = newMembers[section], 1
            for _, id in ipairs(oldMembers[section] or {}) do
                if visibleIDs[id] then
                    order[#order + 1] = members[nextVisible]
                    nextVisible = nextVisible + 1
                else
                    order[#order + 1] = id
                end
            end
            if members then
                for index = nextVisible, #members do order[#order + 1] = members[index] end
            end
        end
        layout.order = order
    end

    -- Passing no layout computes the exact same arrangement for the drag preview.
    -- Cross-panel assignments move the chosen rows. Reordering *within* a grouped
    -- panel across a category boundary carries that category as a unit.
    function addon.hudLayout.MoveRow(layout, visible, source, target, after, grouped, selected, incoming)
        if not model.ids[source] or (target and not model.ids[target]) then return false end
        local at = #visible + 1
        if target then
            for i, row in ipairs(visible) do if row.id == target then at = i; break end end
            if not visible[at] then return false end
        end
        local chosen, sections, expand = {}, {}, false
        for _, row in ipairs(incoming or visible) do
            if row.id == source or (selected and selected[row.id]) then
                chosen[row.id] = true
                if grouped and target and not incoming then
                    sections[row.block.sectionKey] = true
                    if row.block.sectionKey ~= visible[at].block.sectionKey then expand = true end
                end
            end
        end
        if not chosen[source] then return false end
        if expand then
            local neighbor = visible[at + (after and 1 or -1)]
            if neighbor and neighbor.block.sectionKey == visible[at].block.sectionKey then return false end
            for _, row in ipairs(visible) do
                if sections[row.block.sectionKey] then chosen[row.id] = true end
            end
        end
        if after and target then at = at + 1 end
        local ordered = {}
        for i = 1, #visible + 1 do
            if i == at then
                for _, row in ipairs(incoming or visible) do
                    if chosen[row.id] then ordered[#ordered + 1] = row end
                end
            end
            if visible[i] and not chosen[visible[i].id] then ordered[#ordered + 1] = visible[i] end
        end
        if grouped then ordered = model.GroupRows(ordered) end
        local slots, changed = {}, #ordered ~= #visible
        for i, row in ipairs(ordered) do
            slots[row.id] = i
            if not visible[i] or visible[i].id ~= row.id then changed = true end
        end
        if not changed then return false end
        if layout then model.CommitRowOrder(layout, ordered, grouped) end
        return { rows = ordered, slots = slots, moved = chosen }
    end

    function addon.hudLayout.GroupsRows(mode, splitSelection)
        return mode == "sectioned" or (mode == "split" and splitSelection.splitSectionHeaders == true)
    end

    function addon.hudLayout.ShowSections(mode, splitSelection, style)
        return style ~= "hidden" and addon.hudLayout.GroupsRows(mode, splitSelection)
    end

    function addon.hudLayout.GroupRows(rows)
        local groups, order = {}, {}
        for _, row in ipairs(rows) do
            local key = row.block.sectionKey
            local group = groups[key]
            if not group then
                group = {}
                groups[key] = group
                order[#order + 1] = group
            end
            group[#group + 1] = row
        end
        local grouped = {}
        for _, group in ipairs(order) do
            for _, row in ipairs(group) do grouped[#grouped + 1] = row end
        end
        return grouped
    end

    function addon.hudLayout.CollectRows(blocks, mode, splitSelection, wantSide, layout, otherLayout)
        local rows, ranks = {}, {}
        local own = mode == "split" and layout.assigned
        local other = mode == "split" and otherLayout and otherLayout.assigned
        local namingLayout = wantSide and otherLayout or layout
        local names = namingLayout.names
        for index, id in ipairs(layout.order) do ranks[id] = index end
        for _, block in ipairs(blocks) do
            local defaultHere = (mode == "split" and splitSelection[block.splitKey] == true) == wantSide
            local function add(id, index)
                if (own and own[id]) or (defaultHere and not (other and other[id])) then
                    rows[#rows + 1] = { id = id, block = block, index = index, customName = names and names[id],
                        rank = ranks[id] or (#layout.order + #rows + 1) }
                end
            end
            -- Plain render blocks can carry labels without editable IDs.
            -- Preserve their rows and tooltip slots in the grouped path.
            for index = 1, #(block.layoutIDs or block.labels or {}) do
                add(block.layoutIDs and block.layoutIDs[index] or false, index)
            end
            if block.repairStr and block.repairStr ~= "" then add("showRepairCost") end
        end
        if #layout.order > 0 then
            table.sort(rows, function(a, b) return a.rank < b.rank end)
        end
        if addon.hudLayout.GroupsRows(mode, splitSelection) then return addon.hudLayout.GroupRows(rows) end
        return rows
    end

    model.modeLabels = { flat = "Flat", sectioned = "Sectioned", split = "Split", horizontal = "Horizontal", grid = "Grid" }
    model.visibilityRules = { combat = true, rest = true, dungeon = true, raid = true,
        pvp = true }
    function model.ValidRule(rule, stat)
        if type(rule) ~= "string" or issecretvalue(rule) then return false end
        if rule == "damaged" then return stat == "showDurability" or stat == "showRepairCost" end
        if model.visibilityRules[rule] then return true end
        local id = rule:match("^form(%d+)$")
        return id and #id <= 5 and tostring(tonumber(id)) == id or false
    end

end

-- Transfer, import, profile activation and live layout use the same anchors.
-- An offset can be portable without fitting on the current screen.
local VALID_ANCHOR_POINTS = {
    CENTER = true,
    TOP = true,
    BOTTOM = true,
    LEFT = true,
    RIGHT = true,
    TOPLEFT = true,
    TOPRIGHT = true,
    BOTTOMLEFT = true,
    BOTTOMRIGHT = true,
}

local anchors = {
    legacyOffsetFloor = 3000,
    portableOffsetLimit = 100000,
}
addon.positionRuntime = anchors

function anchors.IsAnchorPoint(value)
    return addon.dbRuntime.IsCleanType(value, "string") and VALID_ANCHOR_POINTS[value] == true
end

function anchors.NormalizePoint(value, fallback)
    if anchors.IsAnchorPoint(value) then return value end
    if anchors.IsAnchorPoint(fallback) then return fallback end
    return "CENTER"
end

function anchors.GetOffsetBound(axis)
    local fallback = anchors.legacyOffsetFloor
    if not UIParent then return fallback end
    local getter = axis == "y" and UIParent.GetHeight or UIParent.GetWidth
    if type(getter) ~= "function" then return fallback end
    local readOK, extent = pcall(getter, UIParent)
    if not readOK then return fallback end
    local ok, valid = pcall(addon.IsCleanFiniteNumber, extent)
    if not ok or not valid or extent <= 0 then
        return fallback
    end
    -- WHY: mixed anchors can require a full-parent offset while remaining on-screen.
    -- Retaining the legacy floor avoids invalidating existing positions on smaller UIs.
    return math.max(fallback, extent)
end

function anchors.IsPortableOffset(value)
    local ok, valid = pcall(addon.IsCleanFiniteNumber, value)
    return ok and valid
        and math.abs(value) <= anchors.portableOffsetLimit
end

function anchors.IsValidOffset(value, axis)
    if not anchors.IsPortableOffset(value) then return false end
    local bound = anchors.GetOffsetBound(axis)
    return value >= -bound and value <= bound
end

function anchors.NormalizeOffset(value, fallback, axis)
    if anchors.IsValidOffset(value, axis) then return value end
    if anchors.IsValidOffset(fallback, axis) then return fallback end
    return 0
end

function anchors.AnchorFractions(point)
    return point:find("RIGHT", 1, true) and 1 or (point:find("LEFT", 1, true) and 0 or 0.5),
        point:find("BOTTOM", 1, true) and 1 or (point:find("TOP", 1, true) and 0 or 0.5)
end

function anchors.TopAnchor(point)
    return point:find("RIGHT", 1, true) and "TOPRIGHT" or point:find("LEFT", 1, true) and "TOPLEFT" or "TOP"
end

function anchors.MatchingTopPin(pin, point, relativePoint, yOfs)
    if pin and pin.profileID == addon.dbRuntime.activeProfileID and addon.dbRuntime.IsCleanType(point, "string")
        and addon.dbRuntime.IsCleanType(relativePoint, "string") and pin.point == point and pin.rp == relativePoint
        and math.abs(pin.y - yOfs) < .001 and anchors.IsValidOffset(pin.top, "y") then
        return pin
    end
end

-- The panel class owns its native frame. Attach the placement methods
-- before either the live HUD or its preview constructs a panel.
function addon.InstallPanelPositions(Panel, cached, defaults, issecretvalue)
    local cleanNumber = addon.IsCleanFiniteNumber

    function Panel:DBKey(suffix)
        if self.dbKeyPrefix == "" then return suffix end
        return self.dbKeyPrefix .. suffix
    end

    function Panel:FittedScale(width, height)
        local scale = self.requestedScale or 1
        local viewport = addon.panelEditRuntime
        local effective = scale * (self.flowScaleLimit or 1)
        if viewport.viewportWidth and viewport.viewportHeight and width and height and width > 0 and height > 0 then
            effective = math.min(effective, viewport.viewportWidth / width, viewport.viewportHeight / height)
        end
        return effective
    end

    -- Offsets are meaningful only in UIParent coordinates. Never transfer an
    -- incomplete, restricted or foreign anchor into a profile or projection.
    -- Let GetPoint errors propagate to the caller's transaction boundary.
    function Panel:ReadAnchor()
        local point, relative, rp, x, y = self.frame:GetPoint()
        if not anchors.IsAnchorPoint(point) or not anchors.IsAnchorPoint(rp)
            or issecretvalue(relative) or (relative ~= nil and not rawequal(relative, UIParent))
            or not cleanNumber(x) or not cleanNumber(y) then return end
        return point, relative, rp, x, y
    end

    function Panel:ApplyViewportFit()
        if self.dragActive then return true end
        local scale = self.requestedScale or 1
        local effective = self:FittedScale(self.lastFrameWidth, self.lastFrameHeight)
        local previous = self.effectiveScale or 1
        local oldFactor = self.viewportOffsetFactor or 1
        local factor = scale / effective
        if previous == effective and oldFactor == factor then return true end

        local frame = self.frame
        local point, relativeTo, relativePoint, x, y
        local reanchor = oldFactor ~= factor and self.positionLoaded
        if reanchor then
            local readOK
            readOK, point, relativeTo, relativePoint, x, y = pcall(self.ReadAnchor, self)
            if not readOK or not point then return false end
        end
        local ok = pcall(function()
            if previous ~= effective then frame:SetScale(effective) end
            -- SetPoint offsets use this frame's coordinates. Changing the effective
            -- scale alone would move its anchor even when the saved position is stable.
            if reanchor then
                frame:ClearAllPoints()
                frame:SetPoint(point, relativeTo, relativePoint, x / oldFactor * factor, y / oldFactor * factor)
                frame:SetUserPlaced(true)
            end
        end)
        if not ok then
            pcall(frame.SetScale, frame, previous)
            if reanchor then
                frame:ClearAllPoints()
                pcall(frame.SetPoint, frame, point, relativeTo, relativePoint, x, y)
            end
            error("panel scale apply failed")
        end
        self.effectiveScale = effective
        self.viewportOffsetFactor = factor
        return true
    end

    function Panel:TryFitViewport(rewrap)
        -- A missing anchor defers the fit. A rejected native write rolls back
        -- before raising. Both should use the same bounded resize retry.
        local ok, fitted = pcall(rewrap and self.Reflow or self.ApplyViewportFit, self)
        return ok and fitted ~= false
    end

    function Panel:SavePositionTo(db, fromDrag, logout)
        -- Neither a logout nor a profile transition commits a pending gesture.
        local draft = addon.hudLayout.CurrentDraft()
        if draft and draft.PendingPosition and draft:PendingPosition(self, db) then return end
        -- A viewport fallback is only for display. An explicit move replaces it.
        if not fromDrag and (self.positionRestorePending or self.positionUsesViewportFallbackX
            or self.positionUsesViewportFallbackY) then return end
        local point, _, relativePoint, xOfs, yOfs = self:ReadAnchor()
        if not point or not addon.dbRuntime.IsCleanTable(db) then return end
        local factor = self.viewportOffsetFactor or 1
        xOfs, yOfs = xOfs / factor, yOfs / factor
        -- A style/profile transaction must not copy a temporary projection into
        -- the profile. Logout can persist the visible top for the next login.
        local pin = self.topPin
        if not fromDrag and pin and (not logout or (pin.previewHeight and addon.settingsUI.HasStylePreview()))
            and point == pin.anchor and relativePoint == pin.rp
            and math.abs(yOfs - pin.top) < .001 then
            point, yOfs = pin.point, pin.y
        end
        if not anchors.IsPortableOffset(xOfs)
            or not anchors.IsPortableOffset(yOfs) then return end
        if rawequal(db, addon.dbRuntime.activeSettings) and (type(db[self:DBKey("point")]) == "nil"
            or type(db[self:DBKey("relativePoint")]) == "nil" or type(db[self:DBKey("xOfs")]) == "nil"
            or type(db[self:DBKey("yOfs")]) == "nil") then
            local candidate = addon.profileRuntime.ShallowCopy(db)
            candidate[self:DBKey("point")], candidate[self:DBKey("relativePoint")] = point, relativePoint
            candidate[self:DBKey("xOfs")], candidate[self:DBKey("yOfs")] = xOfs, yOfs
            if not addon.dbRuntime.CanStoreEdits(nil, candidate, fromDrag and not logout) then return end
        end
        db[self:DBKey("point")] = point
        db[self:DBKey("relativePoint")] = relativePoint
        db[self:DBKey("xOfs")] = xOfs
        db[self:DBKey("yOfs")] = yOfs
        self.positionRestorePending = nil
        self.positionUsesViewportFallbackX = false
        self.positionUsesViewportFallbackY = false
        return true
    end

    -- Alpha alone leaves a WoW frame interactive. Its pooled hover regions
    -- also need to release the mouse, including new ones allocated mid-edit.
    function Panel:SetDraftSuppressed(suppressed)
        self.draftSuppressed = suppressed
        self.frame:EnableMouse(not suppressed)
        -- While editing, only the visible draft should hit the screen edges.
        -- The committed panel may still be a much taller list behind a strip.
        self.frame:SetClampedToScreen(not suppressed)
        for _, overlay in pairs(self.tooltipOverlays) do overlay:EnableMouse(not suppressed) end
    end

    function Panel:StartEditDrag(surface)
        if not self.editAffordanceShown then return end
        if not addon.dbRuntime.GetWritableSettings(false) then return end
        if self:StartMouseDrag() then
            self.editDragging = true
            self.editSurface = surface
            self:StartAlignment()
        end
    end

    function Panel:AnchorEditOutline(target)
        if self.alignDrop then self:StopAlignment() end
        self.editOutline:ClearAllPoints()
        self.editOutline:SetPoint("TOPLEFT", target, "TOPLEFT", -5, 5)
        self.editOutline:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 5, -5)
    end

    function Panel:BeginDragGuard()
        self.dragGuardGeneration = (self.dragGuardGeneration or 0) + 1
        self.frame.wasDragging = true
    end

    function Panel:StartMouseDrag()
        if self.dragActive or cached.isLocked or addon.profileRuntime.CombatBlocksUI() then return false end
        local settings = addon.dbRuntime.GetWritableSettings(false)
        -- WHY: Always start from the mouse so named-frame layout state cannot create
        -- a cursor offset on the first drag of a fresh install.
        self.frame:StartMoving(true)
        self.dragSettings = settings
        local context = addon.settingsUI.context
        self.dragDraft = context and (context.frame:IsVisible() or addon.hudLayout.canvasActive) and context.layoutDraft or nil
        self.dragActive = true
        self:BeginDragGuard()
        self.dragPin = self.topPin
        self.topPin = nil
        return true
    end

    function Panel:ScheduleDragGuardRelease()
        local generation = self.dragGuardGeneration or 0
        local function release()
            if self.dragGuardGeneration == generation then
                self.frame.wasDragging = false
            end
        end
        if not pcall(C_Timer.After, 0.1, release) then release() end
    end

    function Panel:FinishMouseDrag(savePosition, releasedHandle)
        if not self.dragActive then return end
        local settings, draft = self.dragSettings, self.dragDraft
        -- Lockdown can precede PLAYER_REGEN_DISABLED by a frame. Roll
        -- back this drop just as the event would, including the live anchor.
        local interrupted = savePosition ~= false and addon.profileRuntime.CombatBlocksUI()
        if interrupted then savePosition, releasedHandle = false, false end
        -- An interrupted draft can leave its invisible source beyond the screen.
        -- Only a completed gesture can replace the last valid draft position.
        if draft and self.editDragging and self.editDragMode and (not releasedHandle or not self.alignDrop
            or self.editDragMode ~= addon.panelEditRuntime.draftMode) then savePosition = false end
        if savePosition == false or draft then self.topPin = self.dragPin end
        self.dragPin = nil
        self.editDragMode, self.editSurface = nil, nil
        self.dragDraft = nil
        local align = self.alignDrop
        if align then self:StopAlignment() end
        -- Invalidate the gesture before native callbacks; delayed stop events must not
        -- save the incoming profile's frame after a context switch or rollback.
        self.dragActive = false
        self.dragSettings = nil
        self.editDragging = false
        self.frame:StopMovingOrSizing()
        if releasedHandle and align and settings and rawequal(settings, addon.dbRuntime.GetWritableSettings(false)) then
            align()
        end
        local host = addon.settingsUI.frame
        local editorOpen = addon.hudLayout.canvasActive or (host and host:IsVisible())
        if interrupted or (draft and (savePosition == false or not editorOpen)) then
            self:RestoreEditorPosition(draft and draft:PendingPosition(self, settings))
            settings = nil
        elseif savePosition ~= false and settings then
            self:SavePosition(settings)
        end
        self:ScheduleDragGuardRelease()
        if addon.panelEditRuntime.viewportPending then
            addon.panelEditRuntime.FitViewport()
            -- The last display timer can expire during a long drag. A failed
            -- read on drop gets one bounded settle cycle, outside the timer.
            if addon.panelEditRuntime.viewportPending then
                addon.settingsDesign.RequestResponsiveFrameResize()
            end
        elseif savePosition ~= false then
            pcall(self.ApplyViewportFit, self)
        end
        return settings
    end

    function Panel:SetEditAffordanceVisible(show)
        show = show == true
        if not show and self.editDragging then self:FinishMouseDrag() end
        if self.editAffordanceShown == show then return end
        self.editAffordanceShown = show
        if show then
            self.editOutline:Show()
        else
            self.editOutline:Hide()
        end
    end

    -- A failed editor projection does not invalidate the logical move. Reuse
    -- the bounded resize retry, which reads the latest draft or active profile
    -- at delivery time. Strict profile transactions call LoadPosition directly.
    function Panel:RestoreEditorPosition(position)
        if pcall(self.LoadPosition, self, position) then return end
        self.positionRestorePending = true
        addon.settingsDesign.RequestResponsiveFrameResize()
    end

    function Panel:SaveDrop(target, previous)
        local ok, saved = pcall(self.SavePositionTo, self, target, true)
        if ok and saved then return true end
        self:RestoreEditorPosition(previous)
        return false
    end

    function Panel:SavePosition(expectedSettings)
        local db = addon.dbRuntime.GetWritableSettings(false)
        if not db or (expectedSettings and not rawequal(db, expectedSettings)) then return end
        local draft = addon.hudLayout.CurrentDraft()
        if draft and draft.MovePanel and draft:MovePanel(self, db) then return end
        if self:SaveDrop(db) then addon.profileRuntime.CancelOwnedMutationPopups() end
    end

    function Panel:LoadPosition(override)
        -- The active settings may already be a replacement/target payload. Settle the
        -- old native gesture without persisting its coordinates into that payload.
        self:FinishMouseDrag(false)
        local db = override or addon.dbRuntime.GetActiveSettings()
        local pointKey         = self:DBKey("point")
        local relativePointKey = self:DBKey("relativePoint")
        local xOfsKey          = self:DBKey("xOfs")
        local yOfsKey          = self:DBKey("yOfs")
        local point            = anchors.NormalizePoint(db[pointKey], defaults[pointKey] or "CENTER")
        local relativePoint    = anchors.NormalizePoint(db[relativePointKey], defaults[relativePointKey] or "CENTER")
        local xOfs             = anchors.NormalizeOffset(db[xOfsKey], defaults[xOfsKey] or 0, "x")
        local yOfs             = anchors.NormalizeOffset(db[yOfsKey], defaults[yOfsKey] or 0, "y")

        local fallbackX = anchors.IsPortableOffset(db[xOfsKey]) and db[xOfsKey] ~= xOfs
        local pin = anchors.MatchingTopPin(self.topPin, point, relativePoint, yOfs)
        if pin and pin.viewportOnly and not fallbackX then pin = nil end
        -- Discard may restore the old height before it unwinds a panel drop.
        -- Restore the anchor now, even if logout happens before the next tick.
        if pin and pin.previewHeight and pin.previewHeight == self.lastFrameHeight and not pin.viewportOnly then pin = nil end
        local savedY = yOfs
        if pin then
            point, yOfs = pin.anchor, pin.top
        end
        local oldPoint, oldRelativeTo, oldRelativePoint, oldX, oldY = self:ReadAnchor()
        local factor = self.viewportOffsetFactor or 1
        self.frame:ClearAllPoints()
        local positioned = pcall(
            self.frame.SetPoint, self.frame, point, UIParent, relativePoint, xOfs * factor, yOfs * factor)
        -- WHY: SetUserPlaced(true) AFTER SetPoint marks the frame as user-positioned at our
        -- chosen anchor. Required in 12.x retail for StartMoving/StopMovingOrSizing to commit
        -- the new position to the frame's internal anchor — without it, GetPoint() can return
        -- the pre-drag anchor on some setups, so SavePosition writes the OLD position back
        -- to SavedVariables and the move appears not to have saved. Order matters: SetPoint
        -- first, then SetUserPlaced — otherwise WoW's layout-cache could overwrite our anchor.
        if positioned then
            positioned = pcall(self.frame.SetUserPlaced, self.frame, true)
        end
        if not positioned then
            self.frame:ClearAllPoints()
            if oldPoint then
                pcall(self.frame.SetPoint, self.frame,
                    oldPoint, oldRelativeTo, oldRelativePoint, oldX, oldY)
            end
            error("panel position apply failed")
        end
        self.positionUsesViewportFallbackX = fallbackX
        self.positionUsesViewportFallbackY = anchors.IsPortableOffset(db[yOfsKey]) and db[yOfsKey] ~= savedY
        self.topPin, self.anchorHeight = pin, nil
        self.positionRestorePending = nil
        self.positionLoaded = true
    end

    -- Applying a layout can resize a right- or center-anchored HUD in the opposite
    -- direction from the cell being moved. Preserve the logical content origin for
    -- the explicit edit so the requested text displacement remains visible.
    function Panel:CaptureLayoutOrigin()
        if not self.positionLoaded or self.dragActive or self.positionRestorePending or not self:IsShown()
            or not cleanNumber(self.lastFrameWidth)
            or not cleanNumber(self.lastFrameHeight) then return end
        local scale = self.effectiveScale or 1
        return { width = self.lastFrameWidth * scale, height = self.lastFrameHeight * scale }
    end

    -- Native dragging can choose a center or bottom anchor. Keep the first
    -- measured layout exactly where the player put it, then grow down from its
    -- top. Resolve this before resizing so screen clamping cannot change the
    -- reference. Preview and measurement frames never load a saved position.
    function Panel:PrepareHeight(height, fittedScale)
        if not self.positionLoaded or self.positionRestorePending or (self.anchorHeight == height
            and (not fittedScale or fittedScale == (self.effectiveScale or 1))) then return end
        local old, pin = self.anchorHeight, self.topPin
        -- Discarding a drop can reload an earlier projection before the first
        -- measurement. It still belongs to the preview we are backing out of.
        local restore = pin and pin.previewHeight == height and not pin.viewportOnly
        if self.dragActive or (not old and not restore) then
            self.anchorHeight = height
            return
        end
        local frame = self.frame
        local ok, point, relative, rp, x, y = pcall(self.ReadAnchor, self)
        if not ok or not point then return end
        local factor = self.viewportOffsetFactor or 1
        local anchor, offset, projection
        local _, vertical = anchors.AnchorFractions(point)
        if old and vertical > 0 then
            anchor, offset = anchors.TopAnchor(point), y + old * vertical
            if not anchors.IsValidOffset(offset / factor, "y") then return end
            -- A temporary look can change the height of both panels. Remember
            -- the starting height so cancelling can restore their native anchors.
            projection = { profileID = addon.dbRuntime.activeProfileID, point = point, rp = rp,
                y = y / factor, anchor = anchor, top = offset / factor,
                previewHeight = addon.settingsUI.HasStylePreview() and old or nil }
        elseif restore and pin.profileID == addon.dbRuntime.activeProfileID and point == pin.anchor
            and rp == pin.rp and math.abs(y / factor - pin.top) < .001 then
            anchor, offset = pin.point, pin.y * factor
        end
        if anchor then
            frame:ClearAllPoints()
            if not pcall(frame.SetPoint, frame, anchor, relative, rp, x, offset)
                or not pcall(frame.SetUserPlaced, frame, true) then
                frame:ClearAllPoints()
                frame:SetPoint(point, relative, rp, x, y)
                return
            end
            self.topPin = projection
        end
        self.anchorHeight = height
    end

    function Panel:PreserveLayoutOrigin(before, settings, zoomRatio)
        if not self.positionLoaded or self.dragActive then return end
        local after = before and self:CaptureLayoutOrigin()
        if not after and not zoomRatio then return end
        local point, relativeTo, relativePoint, x, y = self:ReadAnchor()
        if self.positionRestorePending or not point then
            if zoomRatio then error("panel zoom anchor unavailable") end
            return
        end
        local horizontal, vertical = anchors.AnchorFractions(point)
        local scale = self.effectiveScale or 1
        local factor = self.viewportOffsetFactor or 1
        -- The draft scales about its live anchor. SetPoint offsets are themselves
        -- scaled, so convert them once on Apply, even for a temporarily hidden panel.
        -- ApplyViewportFit already handles the separate viewport cap.
        local nextX, nextY = x * (zoomRatio or 1), y * (zoomRatio or 1)
        if after then
            nextX = nextX + (after.width - before.width) * horizontal / scale
            nextY = nextY + (before.height - after.height) * vertical / scale
        end
        local changeX = not self.positionUsesViewportFallbackX and math.abs(nextX - x) > 0.01
            and anchors.IsValidOffset(nextX / factor, "x")
        local changeY = not self.positionUsesViewportFallbackY and math.abs(nextY - y) > 0.01
            and anchors.IsValidOffset(nextY / factor, "y")
        local pinned = zoomRatio and not self.positionUsesViewportFallbackY and self.topPin
        if pinned then self.topPin = self:ScaleStoredAxis("y", settings, zoomRatio, pinned) end
        if not changeX and not changeY then return end
        self.frame:ClearAllPoints()
        self.frame:SetPoint(point, relativeTo, relativePoint, changeX and nextX or x, changeY and nextY or y)
        self.frame:SetUserPlaced(true)
        if changeX then settings[self:DBKey("xOfs")] = nextX / factor end
        if changeY and not pinned then
            if self.topPin then settings[self:DBKey("point")] = point end
            settings[self:DBKey("yOfs")] = nextY / factor
        end
    end

    -- Theme activation works on a detached profile. An ordinary layout zoom
    -- already has live coordinates, except when the HUD was pinned to its top.
    -- Both paths must convert the same saved corner, even at a zero offset.
    function Panel:ScaleStoredAxis(axis, settings, ratio, visiblePin)
        local function stored(key)
            local value = settings[key]
            if addon.dbRuntime.IsCleanType(value, "nil") then return defaults[key] end
            return value
        end
        local key = self:DBKey(axis .. "Ofs")
        local value = stored(key)
        if not anchors.IsValidOffset(value, axis) then return end
        local pointKey = self:DBKey("point")
        local pin = axis == "y" and visiblePin and not self.positionUsesViewportFallbackY
            and anchors.MatchingTopPin(visiblePin, stored(pointKey),
                stored(self:DBKey("relativePoint")), value)
        if pin and not anchors.IsValidOffset(pin.top * ratio, "y") then pin = nil end
        if pin and not self.positionUsesViewportFallbackX then
            settings[pointKey], settings[key] = pin.anchor, pin.top * ratio
            return
        end
        local target = value * ratio
        if not anchors.IsValidOffset(target, axis) then return end
        if value ~= 0 then settings[key] = target end
        if pin then
            -- While X is off screen, keep the visible top in memory. A larger
            -- screen can recover the original corner and both saved offsets.
            local projected = addon.profileRuntime.ShallowCopy(pin)
            projected.y, projected.top, projected.viewportOnly = target, pin.top * ratio, true
            return projected
        end
    end

    function Panel:RefreshViewportPosition(settings, draft)
        if self.dragActive then return true end
        -- Decide and restore from the same coordinates. A pending drop may be
        -- valid on this monitor even if the saved position needs a fallback.
        local position = draft and draft:PendingPosition(self, settings) or settings
        local x = position[self:DBKey("xOfs")]
        local y = position[self:DBKey("yOfs")]
        local needsFallbackX = anchors.IsPortableOffset(x) and not anchors.IsValidOffset(x, "x")
        local needsFallbackY = anchors.IsPortableOffset(y) and not anchors.IsValidOffset(y, "y")
        if self.positionRestorePending or needsFallbackX ~= (self.positionUsesViewportFallbackX == true)
            or needsFallbackY ~= (self.positionUsesViewportFallbackY == true) then
            return pcall(self.LoadPosition, self, position)
        end
        return true
    end
end

-- Mode and alignment strips use the same selected state. Reserve the solid
-- action style for Apply.
local function markChoice(button, selected, inactive)
    local role = selected and "choice" or inactive or "quiet"
    if button.statsProButtonRole == role then return false end
    button.statsProButtonRole = role
    addon.settingsDesign.RefreshShellButton(button)
    return true
end

-- The editor shares the runtime model and renderer supplied by StatsPro.lua.
local function drawPencil(button, style)
    for i = 0, 7 do
        local dot = button:CreateTexture(nil, "ARTWORK")
        local size = i == 0 and 1 or 3
        dot:SetSize(size, size)
        dot:SetPoint("RIGHT", button, "RIGHT", -14 + i, -4 + i)
        style.SetTextureSurfaceColor(dot, "accent")
    end
    button.statsProText:ClearAllPoints()
    button.statsProText:SetPoint("LEFT", button, "LEFT", 5, 0)
    button.statsProText:SetPoint("RIGHT", button, "RIGHT", -20, 0)
    button.statsProText:SetJustifyH("LEFT")
end

-- The same compact visual controls serve the board and the floating editor.
local function styleTrigger(button, route, L)
    local style = addon.settingsDesign
    for i, x in ipairs({ 3, -3, 1 }) do
        local track = button:CreateTexture(nil, "ARTWORK")
        track:SetSize(14, 1)
        track:SetPoint("CENTER", 0, 8 - i * 4)
        style.SetTextureSurfaceColor(track, "accentMuted")
        local dot = button:CreateTexture(nil, "OVERLAY")
        dot:SetSize(3, 3)
        dot:SetPoint("CENTER", x, 8 - i * 4)
        style.SetTextureSurfaceColor(dot, "accent")
    end
    button:SetScript("OnClick", function(self)
        if self:IsVisible() and style.IsControlEnabled(self) then route:ToggleStyles(self) end
    end)
    button:HookScript("OnHide", function(self) if route.CloseStyles then route:CloseStyles(self) end end)
    style.AttachTooltip(button, function() return L("Row style"), L("Copy style") .. " / " .. L("Paste style") end)
    return button
end

function addon.InstallLayoutEditor(runtime)
    local cached, mainPanel, defensivePanel = runtime.cached, runtime.mainPanel, runtime.defensivePanel
    local L, GetDB, PrintMsg = runtime.L, runtime.GetDB, runtime.PrintMsg
    local SAFE_NUM, issecretvalue, MeasuredOrCached = runtime.SAFE_NUM, runtime.issecretvalue, runtime.MeasuredOrCached
    local RegisterConfigFont, NormalizeLabelStyle = runtime.RegisterConfigFont, runtime.NormalizeLabelStyle
    local PushLocalizedLabel, PushRefresher = runtime.PushLocalizedLabel, runtime.PushRefresher
    local BuildRenderBlocks, NewRenderBucket, RenderBucket = runtime.BuildRenderBlocks, runtime.NewRenderBucket, runtime.RenderBucket
    local ApplyDraftSettings, WithDraft = runtime.ApplyDraftSettings, runtime.WithDraft

    local function editableName(id, label)
        -- Icon and number styles reserve the HUD label's height with a non-breaking space.
        if issecretvalue(label) or not label or label == "" or label == "\194\160" then
            return addon.hudLayout.StatName(nil, id)
        end
        return (label:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub(":$", ""))
    end

    local function prepareName(input, initial, size)
        local function updateFont(self)
            local locale = addon.hudLayout.LabelLocale(self:GetText())
            local key = locale and ("alias:" .. locale .. ":statName") or "statName"
            if self.statsProAliasInput == key then return end
            self.statsProAliasInput = key
            RegisterConfigFont(self, size, nil, key, true)
        end
        if not input.statsProAliasInput then
            RegisterConfigFont(input, size, nil, "statName", true)
            input.statsProAliasInput = "statName"
            input:SetScript("OnTextChanged", function(self)
                updateFont(self)
                addon.settingsDesign.SetTextureSurfaceBorder(self.surface, "accent")
            end)
        end
        input:SetText(initial)
        updateFont(input)
        addon.settingsDesign.SetTextureSurfaceBorder(input.surface, "accent")
        input:Show()
        input:SetFocus()
        input:HighlightText()
    end

    local toolbarHeight, spacingPad = 28, 6
    -- One short, monotone ease for the board and both screen projections.
    -- A nonzero initial slope keeps a single frame of pointer travel visible.
    local function motionRemaining(elapsed)
        if cached.reduceMotion then return 0 end
        local t = math.min(1, elapsed / 0.09)
        return (1 - t)^2 * (1 + t)
    end
    -- Side-by-side controls use individual rows so long captions and their values
    -- remain aligned independently of the live HUD's multiline rendering.
    function addon.hudLayout.BuildRowBoard(editor, width, wheel, point, writable, actions)
        local model, style = addon.hudLayout, addon.settingsDesign
        local board = CreateFrame("Frame", "StatsProSplitBoard", editor)
        board.pinContentOrigin = {}
        board:SetPoint("TOPLEFT", editor, "TOPLEFT", 0, -toolbarHeight)
        wheel(board)
        local half = math.floor((width - 14) / 2)
        local rowHeight, top = 23, 24
        local panels, pressed, lastClick = {}, nil, nil
        local input, editing
        local gesture, movingCell, createGhost
        local ghosts = {}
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
        local function projection(panel, geometry)
            local reserve = 8
            local fit = math.min(panel.readableFit or 1, (panel.width - panel.left - 5 - reserve) / math.max(1, geometry and geometry.width or 0))
            return fit, panel.left + reserve - math.min(reserve, (geometry and geometry.leftPad or 0) * fit)
        end
        -- Child row backdrops paint over their parent's textures. Use a tiny
        -- non-interactive owner above the rows, never a full-board hit target.
        local guides = CreateFrame("Frame", nil, board)
        guides:SetSize(1, 1)
        guides:SetPoint("TOPLEFT", board, "TOPLEFT", -2, 0)
        guides:SetFrameLevel(board:GetFrameLevel() + 4)
        guides:EnableMouse(false)
        local marker = guides:CreateTexture(nil, "OVERLAY")
        style.SetTextureSurfaceColor(marker, "accent")
        marker:SetHeight(2)
        marker:Hide()
        local snapCell, snapGuide = guides:CreateTexture(nil, "ARTWORK"), guides:CreateTexture(nil, "OVERLAY")
        board.snapCell, board.snapGuide = snapCell, snapGuide
        style.SetTextureSurfaceColor(snapCell, "accent", 0.15)
        style.SetTextureSurfaceColor(snapGuide, "accent", 0.78)
        local snapEdge = guides:CreateTexture(nil, "OVERLAY")
        board.snapEdge = snapEdge
        snapEdge:SetPoint("BOTTOMLEFT", snapCell, "BOTTOMLEFT")
        snapEdge:SetPoint("BOTTOMRIGHT", snapCell, "BOTTOMRIGHT")
        snapEdge:SetHeight(2)
        style.SetTextureSurfaceColor(snapEdge, "accent")
        local function hideSnap()
            snapCell:Hide()
            snapGuide:Hide()
            snapEdge:Hide()
        end
        hideSnap()
        local function showSnap(panel, left, y, span, align)
            -- Follow the resolved aligned edge, even if an adjacent label
            -- stopped the value short of the cursor.
            local edge = left + model.AlignOffset(align, span)
            snapCell:ClearAllPoints()
            snapCell:SetPoint("TOPLEFT", board, "TOPLEFT", panel.x + left, -y)
            snapCell:SetSize(span, rowHeight)
            snapCell:Show()
            snapGuide:ClearAllPoints()
            snapGuide:SetPoint("TOPLEFT", board, "TOPLEFT", panel.x + edge, -top)
            snapGuide:SetSize(1, (#panel.rows - 1) * panel.pitch + rowHeight)
            snapGuide:Show()
            snapEdge:Show()
        end

        -- Hit testing and the insertion rail always use the final slot.
        local function positionRow(row, shift)
            if (row.renderShift or 0) == shift then return end
            row.renderShift = shift
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", 0, -row.boardTop - shift)
            for _, handle in pairs(row.handles) do
                if handle:IsShown() then placeCell(handle, handle.cellX, handle.cellY + shift) end
            end
        end
        local function previewRow(row, shift, alpha, motion)
            row:SetAlpha(alpha)
            row.previewShift = shift
            local current = row.renderShift or 0
            if motion and not cached.reduceMotion and alpha == 1 and current ~= shift then
                -- Adjacent halves of the same gap resolve to different targets.
                -- Retarget only a row that actually changed slots.
                if not motion[row] or motion[row].to ~= shift then
                    motion[row] = { from = current, to = shift, elapsed = 0 }
                end
            else
                if motion then motion[row] = nil end
                positionRow(row, shift)
            end
        end
        local function advanceRows(elapsed)
            local motion = gesture.motion
            if not elapsed then return end
            for row, move in pairs(motion) do
                move.elapsed = move.elapsed + elapsed
                local left = motionRemaining(move.elapsed)
                positionRow(row, move.to + (move.from - move.to) * left)
                if left == 0 then motion[row] = nil end
            end
            if gesture.lift ~= 0 then
                gesture.age = gesture.age + elapsed
                gesture.lift = gesture.from * motionRemaining(gesture.age)
            end
        end

        local function clearDrag()
            if gesture then
                for _, panel in ipairs(panels) do
                    panel.dropRail:Hide()
                    for _, row in ipairs(panel.pool) do
                        previewRow(row, 0, 1)
                    end
                end
            end
            for _, ghost in ipairs(ghosts) do ghost:Hide() end
            pressed, gesture = nil, nil
            if movingCell then placeText(movingCell.handle, 0, 0) end
            movingCell = nil
            board:SetScript("OnUpdate", nil)
            hideSnap()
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
            board.ClearFeedback()
            lastClick = nil
        end
        board:SetScript("OnHide", board.CancelDrag)
        function board.IsDragging() return gesture ~= nil or movingCell ~= nil end
        function board.NumericColumn(side) return panels[side].numericColumn end
        function board.AlignmentGeometry(side)
            local panel = panels[side]
            return panel.x, panel.width, panel.columnCenters
        end
        function board.ClearCatalogTarget() marker:Hide() end

        local function resolveSlot(side, index, after, id, selected, sourceSide)
            local rows = panels[side].rows
            if board.grouped and id then
                local section = model.sectionsByID[id]
                local targetSection = rows[index].block.sectionKey
                local foreign = section ~= targetSection
                -- Within one panel a mixed drag moves whole sections. Across
                -- panels each section merges at its own position in the target.
                if side == sourceSide then
                    for other in pairs(selected or {}) do
                        if model.sectionsByID[other] ~= targetSection then foreign = true end
                    end
                end
                if foreign then
                    -- Existing sections take precedence over a free insertion.
                    if side ~= sourceSide then
                        local first, last
                        for idx, row in ipairs(rows) do
                            if row.block.sectionKey == section then first, last = first or idx, idx end
                        end
                        if first then
                            if index < first then return side, rows[first].id, false, first - 1 end
                            return side, rows[last].id, true, last
                        end
                    end
                    local first, last = index, index
                    while rows[first - 1] and rows[first - 1].block.sectionKey == targetSection do first = first - 1 end
                    while rows[last + 1] and rows[last + 1].block.sectionKey == targetSection do last = last + 1 end
                    -- On an odd section's middle row, keep the half under the pointer.
                    if 2 * index ~= first + last then after = 2 * index > first + last end
                    index = after and last or first
                end
            end
            return side, rows[index].id, after, index - (after and 0 or 1)
        end
        local function slotAt(x, y, id, selected, sourceSide)
            if not x or x < 0 or x > board:GetWidth() or y < 0 or y > board:GetHeight() then return end
            local side = board.split and x >= half + 7 and 2 or 1
            local rows = panels[side].rows
            if #rows == 0 then return side, nil, false, 0 end
            local into = (y - top) / panels[side].pitch
            local index = math.max(1, math.min(#rows, math.floor(into) + 1))
            return resolveSlot(side, index, into >= index - 0.5, id, selected, sourceSide)
        end
        function board.ScreenTarget(hit, after, id, selected, sourceSide)
            local side = hit.zone.side
            if board.grouped and hit.id then
                -- Board rows can include hidden stats that have no HUD hit target.
                for index, row in ipairs(panels[side].rows) do
                    if row.id == hit.id then
                        local _, target, snapped = resolveSlot(side, index, after, id, selected, sourceSide)
                        return target, snapped
                    end
                end
            end
            return hit.id, after
        end
        local function showMarker(panel, y)
            marker:ClearAllPoints()
            marker:SetPoint("TOPLEFT", board, "TOPLEFT", panel.x, -y - 1)
            marker:SetWidth(panel.width)
            marker:Show()
        end
        function board.CatalogTarget(elapsed, id)
            local x, y = point(elapsed, board)
            local side, target, after, boundary = slotAt(x, y, id)
            if not side then marker:Hide(); return end
            showMarker(panels[side], top + boundary * panels[side].pitch)
            return side, target, after
        end
        local function destination(x, y)
            local source = gesture
            if not source then return end
            local side, target, after = slotAt(x, y, source.id, source.selected, source.side)
            if not side then return end
            if source.lastSide ~= side or source.target ~= target or source.after ~= after then
                source.lastSide, source.target, source.after = side, target, after
                local incoming = side ~= source.side and panels[source.side].rows or nil
                source.plan = model.MoveRow(nil, panels[side].rows, source.id, target, after,
                    board.grouped, source.selected, incoming)
                if not source.plan and not incoming then
                    -- Keep a no-op drop snapped to its original place instead
                    -- of implying a partial move between adjacent rows.
                    local slots = {}
                    for i, row in ipairs(panels[side].rows) do slots[row.id] = i end
                    source.plan = { slots = slots, moved = source.selected or { [source.id] = true } }
                end
            end
            if source.plan then return side, target, after, source.plan end
        end
        local function previewDrop(targetSide, plan)
            local source = gesture
            if source.preview == plan and source.drawn then return end
            source.preview, source.drawn = plan, true
            for _, ghost in ipairs(ghosts) do ghost:Hide() end
            source.ghostCount = 0
            marker:Hide()
            local target = targetSide and panels[targetSide]
            -- A Split transfer can lengthen the target beyond the current
            -- board. Window the preview around the landing slots without
            -- resizing the scroll child or drawing over the controls below.
            local capacity, skipTop = 0, 0
            if target then
                capacity = math.floor((board:GetHeight() - top - rowHeight) / target.pitch) + 1
                local first, last
                for id in pairs(plan.moved) do
                    local slot = plan.slots[id]
                    first, last = math.min(first or slot, slot), math.max(last or slot, slot)
                end
                skipTop = math.min(first - 1, math.max(0, last - capacity))
                if last - skipTop > capacity then showMarker(target, board:GetHeight() - 3) end
                -- Move a whole selection together. Bound the short settle by
                -- the available room so no card passes over adjacent controls.
                local slot = plan.slots[source.id] - skipTop
                if slot ~= source.slot or targetSide ~= source.slotSide then
                    local shift = 0
                    if not cached.reduceMotion and targetSide == source.slotSide and last - skipTop <= capacity then
                        local above = (first - skipTop - 1) * target.pitch
                        local below = (capacity - last + skipTop) * target.pitch
                        local distance = (source.slot - slot) * target.pitch + source.lift
                        shift = math.max(-math.min(8, above), math.min(8, below, distance))
                    end
                    source.slot, source.slotSide = slot, targetSide
                    source.from, source.lift, source.age = shift, shift, 0
                end
            else
                source.slotSide, source.lift = nil, 0
            end
            local removed = plan and plan.moved or source.selected or { [source.id] = true }
            for side, panel in ipairs(panels) do
                if board.split and side == targetSide then panel.dropRail:Show() else panel.dropRail:Hide() end
                local skip = 0
                for index, item in ipairs(panel.rows) do
                    local row = panel.pool[index]
                    if side == source.side and removed[item.id] then
                        skip = skip + 1
                        previewRow(row, 0, target and 0 or 0.32, source.motion)
                        source.ghostCount = source.ghostCount + 1
                        local ghost = createGhost(source.ghostCount, row)
                        ghost.offset = (index - source.index) * panel.pitch
                        if target then
                            ghost.slot = top + (plan.slots[item.id] - 1 - skipTop) * target.pitch
                        else
                            ghost.slot = nil
                        end
                    else
                        local shift, alpha = 0, 1
                        if target and side == source.side then shift = -skip * panel.pitch end
                        if side == targetSide then
                            local slot = plan.slots[item.id] - skipTop
                            if slot < 1 or slot > capacity then alpha = 0
                            else shift = (slot - index) * panel.pitch end
                        end
                        previewRow(row, shift, alpha, source.motion)
                    end
                end
            end
        end
        local function drawDrop(_, elapsed, x, y)
            if not writable() or not gesture or gesture.row.rowID ~= gesture.id then clearDrag(); return end
            if not x then x, y = point(elapsed, board) end
            local targetSide, _, _, plan = destination(x, y)
            previewDrop(targetSide, plan)
            advanceRows(elapsed)
            local source, slot = panels[gesture.side], panels[targetSide]
            for i = 1, gesture.ghostCount do
                local ghost = ghosts[i]
                local offset = ghost.slot or (y and (y - gesture.grabY + ghost.offset))
                if x and offset >= top and offset + rowHeight <= board:GetHeight() then
                    local left = source.x + (board.split and x - gesture.x or 0)
                    left = math.max(0, math.min(board:GetWidth() - source.width, left))
                    ghost:ClearAllPoints()
                    ghost:SetPoint("TOPLEFT", board, "TOPLEFT", slot and slot.x or left, -offset)
                    ghost.background:SetWidth(slot and slot.width or source.width)
                    if ghost.lift ~= gesture.lift then
                        ghost.lift = gesture.lift
                        ghost.background:ClearAllPoints()
                        ghost.background:SetPoint("TOPLEFT", ghost, "TOPLEFT", 0, -gesture.lift)
                    end
                    ghost:Show()
                    ghost:EnableMouse(false)
                else
                    ghost:Hide()
                end
            end
        end

        local function text(parent, justify)
            local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            label:SetMaxLines(1)
            label:SetWordWrap(false)
            label:SetJustifyH(justify)
            addon.settingsDesign.ApplyTextRole(label, "body")
            return label
        end
        createGhost = function(index, row)
            local rowGhost = ghosts[index]
            if not rowGhost then
                rowGhost = CreateFrame("Frame", index == 1 and "StatsProLayoutRowGhost" or nil, board)
                ghosts[index] = rowGhost
                -- The regions can extend outside this tiny frame without creating a row-sized hit target.
                rowGhost:SetSize(1, 1)
                rowGhost:SetFrameLevel(board:GetFrameLevel() + 5)
                rowGhost.background = rowGhost:CreateTexture(nil, "BACKGROUND")
                style.SetTextureSurfaceColor(rowGhost.background, "raised", 1)
                rowGhost.tint = rowGhost:CreateTexture(nil, "ARTWORK")
                rowGhost.tint:SetAllPoints(rowGhost.background)
                style.SetTextureSurfaceColor(rowGhost.tint, "selected")
                rowGhost.edge = rowGhost:CreateTexture(nil, "OVERLAY")
                rowGhost.edge:SetPoint("TOPLEFT")
                rowGhost.edge:SetHeight(2)
                style.SetTextureSurfaceColor(rowGhost.edge, "accent")
                rowGhost.base = rowGhost:CreateTexture(nil, "OVERLAY")
                rowGhost.base:SetPoint("BOTTOMLEFT", rowGhost.background, "BOTTOMLEFT")
                rowGhost.base:SetPoint("BOTTOMRIGHT", rowGhost.background, "BOTTOMRIGHT")
                rowGhost.base:SetHeight(1)
                style.SetTextureSurfaceColor(rowGhost.base, "accent")
                rowGhost.spine = rowGhost:CreateTexture(nil, "OVERLAY")
                rowGhost.spine:SetPoint("TOPLEFT", rowGhost.background, "TOPLEFT")
                rowGhost.spine:SetSize(3, rowHeight)
                style.SetTextureSurfaceColor(rowGhost.spine, "accent")
                local tail = rowGhost:CreateTexture(nil, "OVERLAY")
                tail:SetPoint("RIGHT", rowGhost.background, "RIGHT")
                tail:SetSize(3, rowHeight)
                style.SetTextureSurfaceColor(tail, "accent")
                rowGhost.outline = { rowGhost.edge, rowGhost.base, rowGhost.spine, tail, rowGhost.tint }
                rowGhost.labels = { l = text(rowGhost, "LEFT"), r = text(rowGhost, "LEFT"), v = text(rowGhost, "LEFT") }
            end
            rowGhost:SetAlpha(gesture.preview and 1 or 0.65)
            for _, edge in ipairs(rowGhost.outline) do
                if gesture.preview then edge:Show() else edge:Hide() end
            end
            rowGhost.background:SetSize(row:GetWidth(), rowHeight)
            rowGhost.edge:SetWidth(row:GetWidth())
            for key, label in pairs(rowGhost.labels) do
                local handle = row.handles[key]
                if handle:IsShown() then
                    label:ClearAllPoints()
                    label:SetPoint("TOPLEFT", rowGhost.background, "TOPLEFT", handle.cellX, 0)
                    label:SetSize(handle:GetWidth(), rowHeight)
                    label:SetJustifyH(handle.box and handle.box.spec.align or "LEFT")
                    if key == "l" then style.StyleAlias(label, row.alias, "body") end
                    label:SetText(handle.text:GetText())
                    label:Show()
                else
                    label:Hide()
                end
            end
            return rowGhost
        end
        local function beginRow(row, side, x, y)
            closeName()
            board.ClearFeedback()
            lastClick = nil
            local selected = panels[side].selected
            gesture = { side = side, id = row.rowID, row = row, x = x, index = row.index, motion = {},
                slotSide = side, slot = row.index, lift = 0,
                selected = selected and selected[row.rowID] and selected or nil,
                grabY = math.max(0, math.min(rowHeight, y - row.boardTop)) }
        end
        -- Once the rows are committed their buttons must be ready for the
        -- next click. Finish only the last few pixels of the text movement.
        local function settleText(row, shift)
            for _, handle in pairs(row.handles) do
                placeText(handle, 0, shift)
            end
            if shift == 0 then row.arrival = nil end
        end
        local function revealSelection(row, left)
            row.selection:SetAlpha(1 - 0.6 * left)
            row.indicator:SetHeight(rowHeight - 2 - 12 * left)
            if left == 0 then row.reveal = nil end
        end
        local function clearHover(row)
            if row.arrival then settleText(row, 0) end
            if row.reveal then revealSelection(row, 0) end
            if row.remove then row.remove:Hide() end
            row.hovered, row.hoverAlpha = false, 0
            row.hover:SetAlpha(0)
            row.cellHint:Hide()
            if row.landed then
                row.landed = nil
                row.flash:SetAlpha(0)
            end
            row:SetScript("OnUpdate", nil)
        end
        function board.ClearFeedback()
            for _, panel in ipairs(panels) do
                for _, row in ipairs(panel.pool) do clearHover(row) end
            end
        end
        -- All row feedback shares one short-lived update.
        local function fadeFeedback(row, elapsed)
            if not writable() then clearHover(row); return end
            if row.arrival then
                row.arrival.age = row.arrival.age + elapsed
                settleText(row, row.arrival.from * motionRemaining(row.arrival.age))
            end
            if row.reveal then
                row.reveal = row.reveal + elapsed
                revealSelection(row, motionRemaining(row.reveal))
            end
            local delta = cached.reduceMotion and 1 or elapsed / 0.075
            local current = row.hoverAlpha
            local alpha = row.hovered and math.min(1, current + delta) or math.max(0, current - delta)
            row.hoverAlpha = alpha
            row.hover:SetAlpha(alpha)
            if row.landed then
                row.landed = cached.reduceMotion and 0 or math.max(0, row.landed - elapsed / 0.28)
                row.flash:SetAlpha(row.landed ^ 2)
                if row.landed == 0 then row.landed = nil end
            end
            if not row.landed and not row.reveal and not row.arrival and (alpha == 1 or alpha == 0) then
                row:SetScript("OnUpdate", nil)
            end
        end
        local function selectRow(row, selected)
            if selected then
                if not row.selection:IsShown() and not cached.reduceMotion and writable() then
                    row.reveal = 0
                    revealSelection(row, 1)
                    row:SetScript("OnUpdate", fadeFeedback)
                end
                row.selection:Show()
                row.indicator:Show()
            else
                if row.reveal then revealSelection(row, 0) end
                row.selection:Hide()
                row.indicator:Hide()
            end
        end
        local function flashDrop(row, anchor)
            if cached.reduceMotion then return end
            if not row.flash then
                row.flash = row:CreateTexture(nil, "ARTWORK")
                style.SetTextureSurfaceColor(row.flash, "accent", 0.26)
            end
            row.flash:ClearAllPoints()
            row.flash:SetAllPoints(anchor or row)
            row.flash:SetAlpha(1)
            row.landed = 1
            row:SetScript("OnUpdate", fadeFeedback)
        end
        function board.ConfirmSelection()
            if cached.reduceMotion or not writable() then return end
            for _, panel in ipairs(panels) do
                if panel.selected then
                    for index, item in ipairs(panel.rows) do
                        if panel.selected[item.id] then flashDrop(panel.pool[index]) end
                    end
                end
            end
        end
        local function finishRow()
            local source = gesture
            local targetSide, target, after, plan = destination(point(nil, board))
            -- Pool indices change on drop. Match the unfinished motion by stat.
            local carry
            if plan and plan.rows and source.preview == plan and not cached.reduceMotion then
                carry = {}
                for row in pairs(source.motion) do
                    carry[row.rowID] = (row.renderShift or 0) - row.previewShift
                end
                for id in pairs(plan.moved) do carry[id] = source.lift end
            end
            clearDrag()
            if not source or not targetSide or not writable() then return end
            local moved = actions.move(source.side, targetSide, source.id, target, after, source.selected)
            if not moved or cached.reduceMotion or not plan or not plan.rows then return end
            for side, panel in ipairs(panels) do
                for index, item in ipairs(panel.rows) do
                    local row = panel.pool[index]
                    local offset = carry and carry[item.id]
                    if offset and math.abs(offset) > 0.1 then
                        local shift = math.max(-3, math.min(3, offset))
                        row.arrival = { from = shift, age = 0 }
                        settleText(row, shift)
                        row:SetScript("OnUpdate", fadeFeedback)
                    end
                    if side == targetSide and plan.moved[item.id] and plan.slots[item.id] == index then
                        flashDrop(row)
                    end
                end
            end
        end
        local function editName(row, anchor)
            if editing and editing.id == row.rowID then return end
            if not input then
                input = CreateFrame("EditBox", "StatsProSplitName", board)
                input:SetFrameLevel(board:GetFrameLevel() + 6)
                if input.SetAutoFocus then input:SetAutoFocus(false) end
                input:EnableMouse(true)
                if input.SetTextInsets then input:SetTextInsets(7, 7, 0, 0) end
                wheel(input)
                local surface = style.CreateTextureSurface(input, "raised")
                input.surface = surface
                surface:SetAllPoints(input)
                input:SetScript("OnEscapePressed", closeName)
                input:SetScript("OnEditFocusLost", closeName)
                input:SetScript("OnEnterPressed", function(self)
                    if not editing or not writable() then closeName(); return end
                    local id, raw = editing.id, self:GetText()
                    if addon.dbRuntime.IsCleanType(raw, "string") and raw == editing.initial then
                        closeName()
                    elseif actions.rename(id, raw) then
                        closeName()
                    else
                        style.SetTextureSurfaceBorder(surface, "danger")
                    end
                end)
            end
            editing = { row = row, id = row.rowID, initial = row.editName or "", anchor = anchor }
            input:ClearAllPoints()
            input:SetAllPoints(anchor or row)
            prepareName(input, editing.initial, 11)
        end
        local function rowFor(side, id)
            for _, row in ipairs(panels[side].pool) do
                if row.rowID == id and row:IsShown() then return row end
            end
        end
        function board.Rename(side, id, anchor)
            local row = rowFor(side, id)
            if row then
                board.CancelDrag()
                editName(row, anchor)
            end
        end
        local function doubleClick(row, side, button)
            if button ~= "LeftButton" or board.IsDragging() or not writable() or not row.rowID then return end
            -- A native double-click can arrive while the second press is still
            -- being tracked. Do not start a drag underneath the focused field.
            clearDrag()
            lastClick = nil
            if actions.select(side, row.rowID, "l") then editName(row) end
        end

        -- The row and its independently positioned buttons share one hover
        -- surface. Crossing a column boundary must not flash the whole row.
        local function updateHover(row)
            if cached.reduceMotion then fadeFeedback(row, 0) else row:SetScript("OnUpdate", fadeFeedback) end
        end
        local function hoverTarget(button, row)
            button:SetScript("OnEnter", function()
                if board.IsDragging() or not writable() then return end
                row.hovered = true
                if row.remove then row.remove:HoverRow() end
                if button ~= row then
                    row.cellHint:ClearAllPoints()
                    row.cellHint:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 1)
                    row.cellHint:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 1)
                    row.cellHint:Show()
                end
                updateHover(row)
            end)
            button:SetScript("OnLeave", function()
                if not row.hovered then return end
                row.hovered = false
                if row.remove then row.remove:LeaveRow() end
                row.cellHint:Hide()
                updateHover(row)
            end)
        end
        local function newCell(panel, side, row, region, key)
            local handle = CreateFrame("Button", row:GetName() .. key:upper(), panel)
            handle:SetFrameLevel(row:GetFrameLevel() + 1)
            handle:EnableMouse(true)
            handle.panel, handle.text = panel, region
            placeText(handle, 0, 0)
            handle:RegisterForDrag("LeftButton")
            wheel(handle)
            hoverTarget(handle, row)
            local function click()
                if not writable() or not row.rowID or not actions.select(side, row.rowID, key) then
                    lastClick = nil
                    return
                end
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
                doubleClick(row, side, button)
            end)
            local function begin()
                if not writable() or (not handle.box and key ~= "l") or not pressed or not pressed[3] or pressed[1] ~= handle
                    or pressed[2] ~= row.rowID then return end
                closeName()
                lastClick = nil
                movingCell = { handle = handle, id = row.rowID, x = pressed[3], y = pressed[4],
                    offset = handle.box and handle.box.dx or 0 }
                clearHover(row)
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
                        moved.reorder = board.flow or key == "l" or math.abs(vertical) > math.abs(horizontal)
                    end
                    -- Keep horizontal nudges local. Entering the other panel
                    -- with a number transfers the whole row, just like its label.
                    local other = board.split and panels[3 - side]
                    if not moved.reorder and other and x >= other.x and x <= other.x + other.width
                        and y >= 0 and y <= board:GetHeight() then
                        moved.reorder = true
                        hideSnap()
                        placeText(handle, 0, 0)
                    end
                    if moved.reorder then
                        beginRow(row, side, moved.x, moved.y)
                    end
                end
                if gesture then drawDrop(nil, elapsed, x, y); return end
                local target = x and x >= panel.x and x <= panel.x + panel.width and math.floor((y - top) / panel.pitch) + 1
                if moved.reorder == nil or not panel.rows[target] then
                    moved.target, moved.snap = nil, nil
                    hideSnap()
                    placeText(handle, 0, 0)
                    return
                end
                local step = model.cellColumnStep
                local dx = math.floor((movingCell.offset + (x - movingCell.x) / panel.fit) / step + 0.5) * step
                dx = math.max(-model.maxColumnOffset, math.min(model.maxColumnOffset, dx))
                local destinationID = panel.rows[target].id
                if moved.snap == dx and moved.destination == destinationID and moved.origin == handle.box then return end
                moved.snap, moved.destination, moved.origin = dx, destinationID, handle.box
                local applied, geometry, placed = actions.moveCell(side, moved.id, key, dx, destinationID, panel)
                moved.dx, moved.target = applied, applied and destinationID or nil
                if applied then
                    local fit, origin = projection(panel, geometry)
                    local nextX = origin + (placed.x + placed.hitOffset) * fit
                    local nextY, span = top + (target - 1) * panel.pitch, math.max(1, placed.hitWidth * fit)
                    showSnap(panel, nextX, nextY, span, placed.spec.align)
                    nextX = nextX + model.AlignOffset(placed.spec.align, span - handle:GetWidth())
                    placeText(handle, nextX - handle.cellX, nextY - handle.cellY)
                else
                    hideSnap()
                    placeText(handle, 0, 0)
                end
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
                if moved and moved.target and not moved.reorder
                    and actions.moveCell(side, moved.id, key, moved.dx, moved.target) then
                    flashDrop(row, handle)
                end
            end
            handle:SetScript("OnDragStop", finish)
            handle:SetScript("OnMouseUp", function(_, button)
                if button ~= "LeftButton" then return end
                if pressed and pressed[1] == handle then
                    local sameRow = pressed[2] == row.rowID
                    local x, y = point(nil, board, true)
                    local movedAway = pressMoved(pressed, x, y)
                    -- A quick gesture can finish before the first OnUpdate.
                    if sameRow and movedAway then
                        begin()
                        if movingCell then finish(); return end
                    end
                    clearDrag()
                    if sameRow and not movedAway then click() end
                    return
                end
                finish()
            end)
            return handle
        end

        -- Replace the grip only while hovered. Keep the same drag path on
        -- the new hit target, even when the pointer first lands on the cross.
        local function addRemove(row)
            local remove = CreateFrame("Button", row:GetName() .. "Remove", row)
            row.remove = remove
            remove:SetSize(22, rowHeight)
            remove:SetPoint("LEFT", -11, 0)
            remove:SetFrameLevel(row:GetFrameLevel() + 2)
            remove:Hide()
            wheel(remove)
            remove:RegisterForDrag("LeftButton")
            local x = remove:CreateFontString(nil, "OVERLAY")
            x.statsProFontPreviewIndependent = true
            style.ApplyTextRole(x, "title")
            x:SetPoint("CENTER", 1, 0)
            x:SetText("×")
            style.SetRegionColor(x, "textSecondary")
            local function leave(control)
                control:SetScript("OnUpdate", nil)
                if not row.hovered and not control.down then control:Hide() end
            end
            function remove:HoverRow()
                self:SetScript("OnUpdate", nil)
                for _, dot in ipairs(row.dots) do dot:Hide() end
                self:Show()
            end
            function remove:LeaveRow() self:SetScript("OnUpdate", leave) end
            remove:SetScript("OnHide", function(self)
                self:SetScript("OnUpdate", nil)
                self.down = nil
                for _, dot in ipairs(row.dots) do dot:Show() end
            end)
            remove:SetScript("OnEnter", function(control)
                row.hovered = true
                control:HoverRow()
                style.SetRegionColor(x, "danger")
                updateHover(row)
            end)
            remove:SetScript("OnLeave", function(control)
                row.hovered = false
                style.SetRegionColor(x, "textSecondary")
                control:LeaveRow()
                updateHover(row)
            end)
            remove:SetScript("OnMouseDown", function(control, key)
                if key ~= "LeftButton" then return end
                control.down = row.rowID
                row:GetScript("OnMouseDown")(row, key)
            end)
            remove:SetScript("OnDragStart", function(control)
                control.down = nil
                row:GetScript("OnDragStart")(row)
            end)
            remove:SetScript("OnDragStop", function(control)
                control.down = nil
                row:GetScript("OnDragStop")(row)
                control:LeaveRow()
            end)
            remove:SetScript("OnMouseUp", function(control, key)
                if key ~= "LeftButton" then return end
                row:GetScript("OnMouseUp")(row, key)
                if row.justDragged or not row.hovered then control.down = nil end
                control:LeaveRow()
            end)
            remove:SetScript("OnClick", function(control)
                local id = control.down
                control.down = nil
                if id and id == row.rowID and control:IsVisible() and not board.IsDragging() and writable() then
                    actions.remove(id)
                end
            end)
            style.AttachTooltip(remove, function() return L("Hide"), row.editName end)
        end
        local function newRow(panel, side, index)
            local row = CreateFrame("Button", panel:GetName() .. "Row" .. index, panel)
            row.index = index
            row:EnableMouse(true)
            row:SetSize(half, rowHeight)
            row:SetPoint("TOPLEFT", 0, -top - (index - 1) * rowHeight)
            row:RegisterForDrag("LeftButton")
            wheel(row)
            local backdrop = row:CreateTexture(nil, "BACKGROUND")
            backdrop:SetAllPoints(row)
            style.SetTextureSurfaceColor(backdrop, "raised", index % 2 == 0 and 0.68 or 0.43)
            row.hover = row:CreateTexture(nil, "ARTWORK")
            row.hover:SetAllPoints(row)
            style.SetTextureSurfaceColor(row.hover, "rowHover")
            row.cellHint = row:CreateTexture(nil, "ARTWORK")
            row.cellHint:SetHeight(1)
            style.SetTextureSurfaceColor(row.cellHint, "accent", 0.6)
            clearHover(row)
            hoverTarget(row, row)
            row:SetScript("OnHide", clearHover)
            local divider = row:CreateTexture(nil, "ARTWORK")
            divider:SetPoint("TOPLEFT")
            divider:SetPoint("TOPRIGHT")
            divider:SetHeight(1)
            style.SetTextureSurfaceColor(divider, "separator")
            row.divider = divider
            row.label, row.rating, row.value = text(row, "LEFT"), text(row, "RIGHT"), text(row, "RIGHT")
            row.handles = {
                l = newCell(panel, side, row, row.label, "l"),
                r = newCell(panel, side, row, row.rating, "r"),
                v = newCell(panel, side, row, row.value, "v"),
            }
            local selected = row:CreateTexture(nil, "ARTWORK")
            selected:SetAllPoints(row)
            style.SetTextureSurfaceColor(selected, "selected", 0.13)
            selected:Hide()
            row.selection = selected
            row.indicator = row:CreateTexture(nil, "ARTWORK")
            row.indicator:SetPoint("LEFT")
            row.indicator:SetSize(2, rowHeight - 2)
            style.SetTextureSurfaceColor(row.indicator, "accent")
            row.numericFocus = row:CreateTexture(nil, "ARTWORK")
            row.numericFocus:SetHeight(1)
            style.SetTextureSurfaceColor(row.numericFocus, "accent")
            row.dots = {}
            for dx = 4, 7, 3 do
                for dy = -4, 4, 4 do
                    local dot = row:CreateTexture(nil, "ARTWORK")
                    row.dots[#row.dots + 1] = dot
                    dot:SetPoint("LEFT", row, "LEFT", dx, dy)
                    dot:SetSize(2, 2)
                    style.SetTextureSurfaceColor(dot, "textMuted", 0.85)
                end
            end
            row:SetScript("OnClick", function(self)
                if self.justDragged then self.justDragged = nil; return end
                if writable() and self.rowID then actions.select(side, self.rowID, "l") end
            end)
            row:SetScript("OnDoubleClick", function(self, button) doubleClick(self, side, button) end)
            local function start()
                if not writable() or not pressed or not pressed[3] or pressed[1] ~= row or pressed[2] ~= row.rowID then return end
                beginRow(row, side, pressed[3], pressed[4])
                pressed = nil
                board:SetScript("OnUpdate", drawDrop)
                drawDrop()
            end
            row:SetScript("OnMouseDown", function(self, button)
                if button == "LeftButton" and writable() and self.rowID and not movingCell and not gesture then
                    self.justDragged = nil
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
                if pressed and pressed[1] == self then
                    if pressMoved(pressed, point(nil, board)) then start() end
                    if not gesture then clearDrag() end
                end
                if gesture and gesture.row == self then
                    self.justDragged = true
                    finishRow()
                end
            end)
            row:SetScript("OnDragStart", start)
            row:SetScript("OnDragStop", function(self)
                if gesture and gesture.row == self then finishRow() end
            end)
            addRemove(row)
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
            panel.titleButton:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, toolbarHeight)
            panel.titleButton:SetScript("OnClick", function() if writable() then actions.selectPanel(side) end end)
            panel.title, panel.empty = text(panel.titleButton, "LEFT"), text(panel, "LEFT")
            panel.title:SetPoint("LEFT", 3, 0)
            panel.dropRail = panel.titleButton:CreateTexture(nil, "ARTWORK")
            panel.dropRail:SetPoint("BOTTOMLEFT")
            panel.dropRail:SetPoint("BOTTOMRIGHT")
            panel.dropRail:SetHeight(2)
            style.SetTextureSurfaceColor(panel.dropRail, "accent")
            panel.dropRail:Hide()
            panel.empty:SetPoint("TOPLEFT", 5, -top - 4)
            panel.empty:SetWidth(half - 10)
            wheel(panel)
            panels[side] = panel
        end

        function board.Refresh(mainRows, sideRows, mainLayout, sideLayout, split, grouped, selectedCell, activePanel, flow)
            local layouts = { mainLayout, sideLayout }
            top = split and 24 or 0
            local changed = board.grouped ~= grouped or board.split ~= split or board.flow ~= flow
            board.grouped, board.split, board.flow = grouped, split, flow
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
                style.SetRegionColor(panel.title, side == activePanel and "accent" or "textSecondary")
                if #panel.rows ~= #rows then changed = true end
                for index, row in ipairs(rows) do
                    if not panel.rows[index] or panel.rows[index].id ~= row.id then changed = true; break end
                end
                panel.rows = rows
                panel.selected = selectedCell and selectedCell.panel == side and selectedCell.ids or nil
                local geometry, positions
                if visible then geometry, positions = actions.measure(side, rows) end
                panel.geometry, panel.positions = geometry, positions
                local targetRows = {}
                for index, item in ipairs(rows) do
                    local boxes = positions and positions[item.id]
                    local box = boxes and (boxes.l or boxes.r or boxes.v)
                    if box then targetRows[box.row] = index end
                end
                panel:SetHeight(height)
                panel.title:SetText(L(side == 1 and "Main Panel" or "Side Panel"))
                local canMove = split and #rowSets[3 - side] > 0
                panel.empty:SetText(#rows == 0 and L(canMove and "Drop rows here" or "No visible stats") or "")
                local labelWidth = 0
                local hideLabels = NormalizeLabelStyle(cached.labelStyle) == "hidden"
                panel.readableFit = 1
                for index, item in ipairs(rows) do
                    local row = panel.pool[index] or newRow(panel, side, index)
                    panel.pool[index] = row
                    if row.rowID ~= item.id then clearHover(row) end
                    row.rowID = item.id
                    local b, i = item.block, item.index
                    local rowY = top + (index - 1) * panel.pitch
                    if row.boardTop ~= rowY then
                        row:ClearAllPoints()
                        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -rowY - (row.renderShift or 0))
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
                    row.alias = item.customName
                    style.StyleAlias(row.label, row.alias, "body")
                    row.label:SetText(label)
                    -- The board uses Settings type even when the HUD uses a
                    -- narrow face. Spend spare width before eliding a cell.
                    local cells = positions and positions[item.id]
                    for key, handle in pairs(row.handles) do
                        local cell = cells and cells[key]
                        if hideLabels and key == "l" then
                            -- Editor-only names have no HUD cell to measure against.
                            labelWidth = math.max(labelWidth, MeasuredOrCached(row.label, nil, "GetUnboundedStringWidth", 0))
                        elseif cell and cell.hitWidth > 0 then
                            local natural = MeasuredOrCached(handle.text, nil, "GetUnboundedStringWidth", 0)
                            if key == "l" then labelWidth = math.max(labelWidth, natural) end
                            -- Reserve one pixel per edge for rounded glyphs and coin textures.
                            panel.readableFit = math.max(panel.readableFit, (natural + 2) / cell.hitWidth)
                        end
                    end
                    row.editName = item.customName or editableName(item.id, label)
                    selectRow(row, panel.selected and panel.selected[item.id])
                    row:Show()
                end
                -- Make room for a price, or two numeric columns and a
                -- section title. Base the width on labels, so changing a
                -- reading cannot move the spacing controls under the cursor.
                local twoColumns = not addon.forever.enabled and cached.showRating and cached.showPercentage
                local numericRoom = twoColumns and 164 or 120
                local panelWidth = split and half or math.min(width, 328, math.max(156, math.ceil(labelWidth) + numericRoom))
                panel.width = panelWidth
                if panel:GetWidth() ~= panelWidth then panel:SetWidth(panelWidth) end
                panel.empty:SetWidth(panelWidth - 10)
                local left = hideLabels and math.min(math.floor(panelWidth / 2),
                    math.max(math.floor(panelWidth * 0.37), math.ceil(labelWidth) + 12)) or 11
                panel.left = left
                local offset
                panel.fit, offset = projection(panel, geometry)
                -- Resolve against this draft while its visibility settings are in scope.
                -- Only a selected cell still present in the projection can override it.
                panel.numericColumn = (cached.showPercentage or ratingPayloadIsValue) and "v" or "r"
                panel.columnCenters = {}
                for index, spec in ipairs(geometry and geometry.columns or {}) do
                    if spec.width > 0 then
                        panel.columnCenters[spec.key or model.cellKeys[index]] = offset + (spec.x + spec.width / 2) * panel.fit
                    end
                end
                local hasRating, hasValue
                for index, row in ipairs(panel.pool) do
                    local item = rows[index]
                    local boxes = item and positions and positions[item.id]
                    local adjustable = boxes and item.id ~= "showRepairCost"
                    if adjustable and (boxes.r or boxes.v) then
                        hasRating = hasRating or boxes.r
                        hasValue = hasValue or boxes.v
                        local key = boxes.v and "v" or "r"
                        if selectedCell and selectedCell.panel == side and selectedCell.id == item.id then
                            if selectedCell.key ~= "l" and not boxes[selectedCell.key] then selectedCell.key = key end
                            panel.numericColumn = key
                        end
                    end
                    if not item then
                        row.rowID = nil
                        row:Hide()
                    elseif row:GetWidth() ~= panelWidth then
                        row:SetWidth(panelWidth)
                    end
                    row.numericFocus:Hide()
                    for key, handle in pairs(row.handles) do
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
                            placeCell(handle, x, y + (row.renderShift or 0))
                            if adjustable and key ~= "l" and selectedCell and selectedCell.panel == side
                                and selectedCell.id == item.id and selectedCell.key == key then
                                panel.numericColumn = key
                                row.numericFocus:ClearAllPoints()
                                row.numericFocus:SetPoint("BOTTOMLEFT", handle, "BOTTOMLEFT", 0, 1)
                                row.numericFocus:SetPoint("BOTTOMRIGHT", handle, "BOTTOMRIGHT", 0, 1)
                                row.numericFocus:Show()
                            end
                            handle.text:Show()
                            handle:Show()
                        end
                    end
                end
                if hasRating and not hasValue then panel.numericColumn = "r" end
                if hasValue and not hasRating then panel.numericColumn = "v" end
            end
            if changed then clearDrag() end
            if editing then
                local ids = selectedCell and selectedCell.ids
                local lostAnchor = editing.anchor and (not ids or next(ids) ~= editing.id or next(ids, editing.id))
                local row = not lostAnchor and selectedCell and selectedCell.id == editing.id
                    and rowFor(selectedCell.panel, editing.id)
                if not row then
                    closeName()
                elseif row ~= editing.row then
                    -- Live values can add or remove a row before this one.
                    -- Move the input without resetting text, focus or selection.
                    editing.row = row
                    if not editing.anchor then
                        input:ClearAllPoints()
                        input:SetAllPoints(row)
                    end
                end
            end
            boardWidth = split and width or panels[1].width
            if board:GetWidth() ~= boardWidth then board:SetWidth(boardWidth) end
            board:Show()
            return height, boardWidth
        end
        return board
    end

    -- Project the draft over the real anchors only while Layout is open. The
    -- underlying panels keep receiving committed readings, even during a drag.
    local function drawAlignment(button, direction)
        button.layoutIcon = {}
        for line, size in ipairs({ 14, 8, 12 }) do
            local bar = button:CreateTexture(nil, "OVERLAY")
            button.layoutIcon[line] = bar
            bar:SetSize(size, 1)
            local offset = direction == "LEFT" and (size - 14) / 2
                or (direction == "RIGHT" and (14 - size) / 2 or 0)
            bar:SetPoint("CENTER", button, "CENTER", offset, 6 - line * 3)
        end
        addon.settingsDesign.RefreshShellButton(button)
    end

    -- The HUD and dock expose the same cells as the list. Never inspect a
    -- rendered number to decide which column the pointer is over.
    ---@return table<string, table>|nil
    local function boxesFor(hit)
        local panel = hit.zone.panel
        return not hit.zone.flow and panel.editPositions and panel.editPositions[hit.id] or nil
    end
    local function columnAt(hit, x)
        local distance, key
        local boxes = boxesFor(hit)
        for _, k in ipairs(addon.hudLayout.cellKeys) do
            local box = boxes and boxes[k]
            if box then
                local left = box.x + box.hitOffset
                local d = math.max(0, left - x, x - left - box.hitWidth)
                if not distance or d < distance then distance, key = d, k end
            end
        end
        return key or "l"
    end

    local function leftButtonReleased()
        if type(IsMouseButtonDown) ~= "function" then return false end
        local ok, held = pcall(IsMouseButtonDown, "LeftButton")
        return not ok or not addon.dbRuntime.IsCleanType(held, "boolean") or not held
    end

    -- The resize grip lives just outside the active column, so the complete
    -- row remains available for dragging and renaming.
    local function createWidthGrip(tools, actions, current)
        local style, model = addon.settingsDesign, addon.hudLayout
        local grip = style.CreateShellButton(tools, "StatsProHUDResize", "field", "metadata")
        grip:SetSize(48, 24)
        grip:SetClampedToScreen(true)
        local guide = grip:CreateTexture(nil, "OVERLAY")
        guide:SetWidth(1)
        style.SetTextureSurfaceColor(guide, "accent", 0.6)
        for _, sign in ipairs({ -1, 1 }) do
            for i = 0, 3 do
                local line = grip:CreateTexture(nil, "ARTWORK")
                line:SetSize(1, i * 2 + 1)
                line:SetPoint("CENTER", grip, "CENTER", sign * (19 - i), 0)
                style.SetTextureSurfaceColor(line, "accent")
            end
        end
        local drag
        local function finish(hidden)
            if not drag then return end
            local close = drag.close
            drag = nil
            grip:SetScript("OnUpdate", nil)
            close(hidden)
        end
        function actions.cancelWidth()
            if not drag then return false end
            finish(true)
            return true
        end
        local function track(_, elapsed)
            if not drag then return end
            local x = GetCursorPosition()
            if not SAFE_NUM.IsCleanFiniteNumber(x) or current() ~= drag.hit or tools.key ~= drag.key
                or not actions.allowed() or (elapsed and leftButtonReleased()) then
                return model.CancelSizing(true)
            end
            local shift = math.floor((x - drag.x) / drag.scale + 0.5)
            if shift == drag.shift then return end
            drag.shift = shift
            local width = shift == 0 and drag.original or math.max(0, math.min(model.maxColumnWidth, drag.width + shift))
            if not drag.change(width) then model.CancelSizing(true) end
        end
        grip:HookScript("OnMouseDown", function(_, key)
            local hit = current()
            if not grip:IsVisible() or not hit or drag or (key ~= "LeftButton" and key ~= "RightButton") then return end
            local scale, x = hit.zone.panel.frame:GetEffectiveScale(), GetCursorPosition()
            if not SAFE_NUM.IsCleanFiniteNumber(scale) or scale <= 0 or not SAFE_NUM.IsCleanFiniteNumber(x) then return end
            local change, close, original = actions.resize(hit.zone.side, tools.key)
            if not change then return end
            style.HideControlTooltip(grip)
            if key == "RightButton" then change(0); close(); return end
            drag = { hit = hit, key = tools.key, x = x, scale = scale, width = grip.widthValue,
                original = original, shift = 0, change = change, close = close }
            grip:SetScript("OnUpdate", track)
        end)
        grip:HookScript("OnMouseUp", function(_, key)
            if key == "LeftButton" then track(); finish() end
        end)
        grip:HookScript("OnHide", function() finish(true) end)
        style.AttachTooltip(grip, function()
            if not drag then return L("Column width"), L("Drag to resize. Right-click for automatic width.") end
        end)
        function grip:Refresh(hit, box)
            local panel = hit.zone.panel
            local frame = panel.frame
            local scale, parentScale, top = tools:GetScale(), frame:GetEffectiveScale(), frame:GetTop()
            local uiScale = UIParent:GetEffectiveScale()
            if not box or hit.id == "showRepairCost" or not SAFE_NUM.IsCleanFiniteNumber(scale) or scale <= 0
                or not SAFE_NUM.IsCleanFiniteNumber(uiScale) or uiScale <= 0
                or not SAFE_NUM.IsCleanFiniteNumber(parentScale) or not SAFE_NUM.IsCleanFiniteNumber(top) then
                self:Hide()
                return
            end
            scale = scale * uiScale
            local edge = box.spec.x + box.spec.width + (panel.editGeometry.leftPad or 0)
            local offset = edge * parentScale / scale
            local above = (top - frame:GetHeight()) * parentScale / scale < 30
            self.widthValue = math.floor(box.spec.width + 0.5)
            self:SetText(tostring(self.widthValue))
            self:ClearAllPoints()
            if above then self:SetPoint("BOTTOM", frame, "TOPLEFT", offset, 14)
            else self:SetPoint("TOP", frame, "BOTTOMLEFT", offset, -3) end
            guide:ClearAllPoints()
            guide:SetPoint("TOPLEFT", frame, "TOPLEFT", offset, 0)
            guide:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", offset, 0)
            self:Show()
        end
        return grip
    end

    local function createTools(route, actions, openName, valid)
        local style, model = addon.settingsDesign, addon.hudLayout
        local tools = CreateFrame("Frame", "StatsProHUDTools", UIParent, "BackdropTemplate")
        tools:Hide()
        tools:SetFrameStrata("DIALOG")
        tools:SetSize(204, 65)
        tools:SetClampedToScreen(true)
        tools:EnableMouse(true)
        style.ApplySurface(tools, "window")
        local function ink(parent, color, alpha)
            local t = parent:CreateTexture(nil, "OVERLAY")
            style.SetTextureSurfaceColor(t, color, alpha)
            return t
        end
        local rail = ink(tools, "accent")
        rail:SetPoint("TOPLEFT", 0, 0)
        rail:SetPoint("TOPRIGHT", 0, 0)
        rail:SetHeight(2)
        local swatch = runtime.swatch(tools, nil, 6, -5, route, "StatsProHUDColor")
        route.screenSwatch = swatch
        style.AttachTooltip(swatch, function() return route:ColorTooltip(swatch.statColor) end)
        local function button(suffix, x, y, width, role)
            local b = style.CreateShellButton(tools, "StatsProHUD" .. suffix, role or "quiet", "metadata")
            b:SetPoint("TOPLEFT", x, y)
            b:SetSize(width, 25)
            return b
        end
        local edit = button("Rename", 33, -5, 164)
        drawPencil(edit, style)
        local visual = styleTrigger(button("Style", 170, -5, 27, "field"), route, L)
        local column = button("Column", 6, -34, 102, "field")
        local function current()
            local hit = tools.hit
            return hit and hit.id == tools.id and valid(hit) and route:Selected() == tools.id and hit
        end
        local resizeGrip = createWidthGrip(tools, actions, current)
        local hide = button("Hide", 6, 0, 76)
        local move = button("Move", 87, 0, 110)
        hide:SetScript("OnClick", function(self)
            if self:IsVisible() and current() then route:HideSelection() end
        end)
        move:SetScript("OnClick", function(self)
            local hit = current()
            if hit and self:IsVisible() and route:Get("displayMode") == "split" then
                actions.move(hit.zone.side, 3 - hit.zone.side, tools.id)
            end
        end)
        local function columnTitle()
            return L(tools.key == "l" and "Stats" or (tools.key == "r" and "Rating" or "Values"))
        end
        edit:SetScript("OnClick", function()
            local hit = current()
            if hit then openName(hit) end
        end)
        style.AttachTooltip(edit, function() return tools.hit and tools.hit.name, L("Rename") end)
        local format
        if not addon.forever.enabled then
            format = button("Format", 112, -5, 54, "field")
            format:SetScript("OnClick", function()
                if current() and format:IsVisible() then route:CycleFormat(tools.id) end
            end)
            style.AttachTooltip(format, function() return route:FormatTooltip(tools.id) end)
        end
        local align = {}
        for i, label in ipairs({"Left", "Center", "Right"}) do
            local direction = label:upper()
            local b = button(label, 113 + (i - 1) * 29, -34, 27)
            drawAlignment(b, direction)
            align[direction] = b
            b:SetScript("OnClick", function()
                local hit = current()
                if hit and b:IsVisible() then actions.align(hit.zone.side, tools.key, direction) end
            end)
            style.AttachTooltip(b, function()
                return string.format(L("Align: %s"), columnTitle()), L(label)
            end)
        end
        column:SetScript("OnClick", function()
            local hit = current()
            if not hit or hit.id == "showRepairCost" then return end
            local boxes = boxesFor(hit)
            if not boxes then return end
            local cycle = { l = "r", r = "v", v = "l" }
            local key = cycle[tools.key]
            while not boxes[key] and key ~= tools.key do key = cycle[key] end
            tools.key = key
            actions.select(hit.zone.side, hit.id, key)
        end)
        style.AttachTooltip(column, function() return string.format(L("Align: %s"), columnTitle()) end)

        local function clear()
            resizeGrip:Hide()
            tools.context = nil
            if tools.hit then
                tools.hit.tint:Hide()
                tools.hit = nil
            end
            if tools.guide then tools.guide:Hide() end
            if swatch.statsProActive then route:ClosePalette() end
        end
        tools:SetScript("OnHide", clear)
        function tools:Refresh(hit, key, context)
            if self.hit ~= hit or self.id ~= hit.id then clear() end
            if context then self.context = true end
            self.hit, self.id, self.key = hit, hit.id, key or self.key or "l"
            local panel = hit.zone.panel
            local anchor = panel.frame
            local boxes = boxesFor(hit)
            if boxes and hit.id == "showRepairCost" and boxes.l then
                self.key = "l"
            elseif boxes and not boxes[self.key] then
                self.key = self.key ~= "l" and (boxes.v and "v" or boxes.r and "r") or columnAt(hit, 0)
            end
            local box = boxes and boxes[self.key]
            -- Repair coins are a separate right-anchored run, not the value column.
            local canAlign = box and (hit.id ~= "showRepairCost" or self.key == "l")
            local y = canAlign and 65 or 35
            if self.context then
                local split = route:Get("displayMode") == "split"
                hide:ClearAllPoints()
                hide:SetPoint("TOPLEFT", 6, -y)
                hide:SetWidth(split and 76 or 191)
                hide:SetText(L("Hide"))
                hide:Show()
                if split then
                    move:ClearAllPoints()
                    move:SetPoint("TOPLEFT", 87, -y)
                    move:SetText(L(hit.zone.side == 1 and "Side Panel" or "Main Panel"))
                    move:Show()
                else move:Hide() end
                y = y + 30
            else
                hide:Hide()
                move:Hide()
            end
            if self:GetHeight() ~= y then self:SetHeight(y) end
            style.FitRootFrame(self)
            local room = style.ReadUIParentWidth()
            local a, b = anchor:GetEffectiveScale(), UIParent:GetEffectiveScale()
            local x = anchor:GetLeft()
            if not SAFE_NUM.IsCleanFiniteNumber(a) or not SAFE_NUM.IsCleanFiniteNumber(b) or b <= 0
                or not SAFE_NUM.IsCleanFiniteNumber(x) or not room then self:Hide(); clear(); return end
            local left, right = x * a / b, (x + hit.w) * a / b
            -- Reserve the grip's full extent. At the bottom of the screen
            -- both controls must fit above the HUD without covering each other.
            local beside = resizeGrip:GetWidth() / 2 + 4
            local above, below = resizeGrip:GetHeight() + 18, resizeGrip:GetHeight() + 7
            local needed = (self:GetWidth() + beside + 4) * self:GetScale()
            local canRight, canLeft = right + needed <= room, left >= needed
            local function avoid(other)
                if not other or not other:IsVisible() or not other.GetLeft then return end
                local start, scale = other:GetLeft(), other:GetEffectiveScale()
                if not SAFE_NUM.IsCleanFiniteNumber(start) or not SAFE_NUM.IsCleanFiniteNumber(scale) then return end
                local stop = (start + other:GetWidth()) * scale / b
                start = start * scale / b
                if start < right + needed and stop > right then canRight = false end
                if stop > left - needed and start < left then canLeft = false end
            end
            local host = addon.settingsUI.frame
            avoid(host)
            for _, other in pairs(model.screenPanels) do
                if other.frame ~= anchor then avoid(other.frame) end
            end
            local edge = not hit.zone.flow and (canRight and "RIGHT" or canLeft and "LEFT")
            if not edge then
                local top = anchor:GetTop()
                local space = SAFE_NUM.IsCleanFiniteNumber(top) and (top - anchor:GetHeight()) * a / b or 0
                edge = space >= (self:GetHeight() + below) * self:GetScale() and "BOTTOM" or "TOP"
            end
            -- Dialog-level siblings can otherwise cover controls at the clamped edge.
            local level = host:GetFrameLevel() + 5
            if self:GetFrameLevel() ~= level then self:SetFrameLevel(level) end
            local owner = (edge == "TOP" or edge == "BOTTOM") and anchor or hit
            if self.edge ~= edge or self.owner ~= owner then
                self.owner, self.edge = owner, edge
                self:ClearAllPoints()
                if edge == "BOTTOM" then self:SetPoint("TOP", anchor, "BOTTOM", 0, -below)
                elseif edge == "TOP" then self:SetPoint("BOTTOM", anchor, "TOP", 0, above)
                elseif edge == "LEFT" then self:SetPoint("RIGHT", hit, "LEFT", -beside, 0)
                else self:SetPoint("LEFT", hit, "RIGHT", beside, 0) end
            end
            hit.tint:Show()
            if self.guide then self.guide:Hide() end
            if boxes and box and canAlign then
                column:Show()
                local multiple = hit.id ~= "showRepairCost" and (boxes.l and (boxes.r or boxes.v) or boxes.r and boxes.v)
                column:SetText(columnTitle() .. (multiple and "  >" or ""))
                column:EnableMouse(multiple and true or false)
                local direction = actions.alignment(hit.zone.side, self.key)
                if not panel.columnGuide then
                    panel.columnGuide = ink(anchor, "accent", 0.38)
                    panel.columnGuide:SetWidth(1)
                end
                self.guide = panel.columnGuide
                local offset = box.x + model.AlignOffset(direction, box.spec.width)
                self.guide:ClearAllPoints()
                self.guide:SetPoint("TOPLEFT", anchor, "TOPLEFT", offset, 0)
                self.guide:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", offset, 0)
                self.guide:Show()
                for value, bttn in pairs(align) do
                    markChoice(bttn, value == direction)
                    bttn:Show()
                end
            else
                column:Hide()
                for _, bttn in pairs(align) do bttn:Hide() end
            end
            resizeGrip:Refresh(hit, box)
            swatch.statColor = model.statColors[hit.id]
            if swatch.statColor then route:RefreshSwatch(); swatch:Show() else swatch:Hide() end
            local hasFormat = format and route:CanFormat(hit.id)
            if hasFormat then
                format:SetText(route:FormatCaption(hit.id))
                format:Show()
            elseif format then format:Hide() end
            local canStyle = hit.id ~= "showRepairCost"
            if canStyle then visual:Show() else visual:Hide() end
            edit:SetWidth(hasFormat and 75 or canStyle and 133 or 164)
            style.StyleAlias(edit.statsProText, route:CustomName(hit.id), "metadata")
            edit:SetText(route:CustomName(hit.id) or hit.name)
            self:Show()
        end
        return tools
    end

    -- Size in screen pixels from a fixed press. The rendered panel can wrap,
    -- refit or change readings during a drag, so it cannot be the ruler.
    local function installSizing(route, actions, dismiss)
        local model, style = addon.hudLayout, addon.settingsDesign
        local clean = SAFE_NUM.IsCleanFiniteNumber
        local active
        local function scaleOf(frame)
            local read = frame.GetEffectiveScale or frame.GetScale
            local value = read(frame)
            if clean(value) and value > 0 then return value end
        end
        local function finish(cancel)
            if not active then return end
            local drag = active
            active = nil
            drag.grip:SetScript("OnUpdate", nil)
            route.sizeCaption = nil
            drag.close(cancel)
        end
        function model.CancelSizing(redraw)
            if active then finish(true)
            elseif not actions.cancelWidth or not actions.cancelWidth() then return end
            if redraw and actions.allowed() then model.RefreshPreview() end
        end
        local function track(_, elapsed)
            local drag = active
            if not drag then return end
            if elapsed and leftButtonReleased() then return model.CancelSizing(true) end
            local x, y = GetCursorPosition()
            if not clean(x) or not clean(y) or not actions.allowed() or not model.canvasActive
                or scaleOf(UIParent) ~= drag.root then return model.CancelSizing(true) end
            local dx, dy = (x - drag.x) * drag.sx, (drag.y - y) * drag.sy
            local value = drag.original
            if dx ~= 0 or dy ~= 0 then
                if drag.key == "scale" then
                    local delta = (dx * drag.w + dy * drag.h) / (drag.w * drag.w + drag.h * drag.h)
                    value = runtime.NormalizeNumberSetting("scale", drag.original * (1 + delta))
                elseif drag.step then
                    -- The pointer travels across all visible gaps, even though
                    -- the setting stores the size of just one of them.
                    value = math.floor(drag.original + (dx + dy) / drag.step + .5)
                else
                    local span = drag.key == "horizontalWidth" and drag.w or drag.h
                    local limit = drag.original > 0 and drag.original or span / drag.factor
                    value = math.max(1, math.floor(limit + (dx + dy) / drag.factor + .5))
                end
            end
            if drag.last == value then return end
            drag.last = value
            if not drag.change(value) then return model.CancelSizing(true) end
        end
        local function begin(grip, button)
            local panel = grip.panel
            if active or not model.canvasActive or not grip:IsVisible() or not actions.allowed()
                or not panel.anchored or panel.moveOwner.dragActive or not route:Get("isVisible")
                or route:Get("isLocked") or cached.isLocked or (button ~= "LeftButton" and button ~= "RightButton") then return end
            local x, y = GetCursorPosition()
            local frame = panel.frame
            local scale, root = scaleOf(frame), scaleOf(UIParent)
            local width, height = frame:GetWidth(), frame:GetHeight()
            if not scale or not root or not clean(x) or not clean(y) or not clean(width) or not clean(height)
                or width <= 0 or height <= 0 then return end
            local key = grip.key
            local change, close, original = actions.resize(grip.side, key)
            if not change then return end
            dismiss()
            style.HideControlTooltip(grip)
            if button == "RightButton" then
                change(key == "scale" and 1 or model.Default()[key])
                close()
                return
            end
            local fx, fy = addon.positionRuntime.AnchorFractions(panel.projectAnchor)
            local w, h = width * scale, height * scale
            local sx = grip.sx
            if grip.sy == 0 and fx == .5 then
                -- Only half the width follows the cursor on a centered panel.
                sx = sx * 2
            elseif key == "scale" then
                w, h = w * math.max(fx, 1 - fx), h * math.max(fy, 1 - fy)
            end
            active = { grip = grip, key = key, x = x, y = y, root = root, factor = root * route:Get("scale"),
                w = w, h = h, sx = sx, sy = grip.sy, step = grip.gaps and grip.gaps * scale,
                change = change, close = close, original = original, last = original }
            route.sizeCaption = actions.sizeLabel(grip.side, key)
            route:RefreshCanvasControls()
            grip:SetScript("OnUpdate", track)
        end
        local function create(panel, side, name)
            local frame = panel.frame
            local grip = CreateFrame("Button", frame:GetName() .. "Resize" .. name, frame)
            grip.panel, grip.side = panel, side
            grip:SetSize(24, 24)
            grip:SetFrameLevel(frame:GetFrameLevel() + 5)
            grip:SetClampedToScreen(true)
            local bg = grip:CreateTexture(nil, "BACKGROUND")
            bg:SetSize(18, 18)
            bg:SetPoint("CENTER")
            style.SetTextureSurfaceColor(bg, "viewport", .92)
            local h, v = grip:CreateTexture(nil, "ARTWORK"), grip:CreateTexture(nil, "ARTWORK")
            h:SetSize(12, 2)
            v:SetSize(2, 12)
            style.SetTextureSurfaceColor(h, "accent")
            style.SetTextureSurfaceColor(v, "accent")
            grip:SetScript("OnMouseDown", begin)
            grip:SetScript("OnMouseUp", function(self, button)
                if active and active.grip == self and button == "LeftButton" then track(); finish(false) end
            end)
            grip:SetScript("OnHide", function(self) if active and active.grip == self then finish(true) end end)
            grip:SetScript("OnEnter", function() style.SetTextureSurfaceColor(bg, "raised") end)
            grip:SetScript("OnLeave", function() style.SetTextureSurfaceColor(bg, "viewport", .92) end)
            style.AttachTooltip(grip, function()
                if active then return end
                local detail = "Drag to adjust the limit. Right-click for Auto."
                if grip.gaps then
                    detail = "Drag to change spacing. Right-click to reset."
                elseif grip.key == "scale" then
                    detail = route:Get("displayMode") == "split" and "Drag to scale both panels. Right-click for 100%."
                        or "Drag to scale the HUD. Right-click for 100%."
                end
                return actions.sizeLabel(side, grip.key), L(detail)
            end)
            function grip:Place(key, sx, sy, zoom, gaps)
                if gaps == 0 then self:Hide(); return end
                self.gaps = gaps
                if self:GetScale() ~= zoom then self:SetScale(zoom) end
                if not self:IsShown() then self:Show() end
                if active and active.grip == self then route.sizeCaption = actions.sizeLabel(side, key) end
                if self.sx == sx and self.sy == sy and self.key == key then return end
                self.key, self.sx, self.sy = key, sx, sy
                local point = (sy == 0 and "" or sy > 0 and "BOTTOM" or "TOP")
                    .. (sx == 0 and "" or sx > 0 and "RIGHT" or "LEFT")
                self:ClearAllPoints()
                self:SetPoint("CENTER", frame, point, sx * 12, -sy * 12)
                h:ClearAllPoints()
                v:ClearAllPoints()
                h:SetPoint("CENTER", 0, -sy * 5 * math.abs(sx))
                v:SetPoint("CENTER", sx * 5 * math.abs(sy), 0)
                if sy == 0 then h:Hide() else h:Show() end
                if sx == 0 then v:Hide() else v:Show() end
            end
            return grip
        end
        local function gapCounts(panel)
            local tiles = panel.screenTiles
            if tiles and #tiles > 0 then
                -- Grid uses the same label width in both columns. The gutter
                -- between tiles grows with the label-to-value gaps.
                local paired = tiles[2] and tiles[2].y == 0
                local columns = tiles[1].lw > 0 and (paired and 2 or 1) or 0
                return columns + (paired and 1 or 0), math.floor(tiles[#tiles].y / panel.lastLineH + .5)
            end
            local rows = panel.lastLineCount
            if panel.lastHasRepair and not panel.lastRepairIndex then rows = rows + 1 end
            local columns = panel.lastRenderedLabelW > 0
                and (panel.lastRenderedRatingW > 0 or panel.lastRenderedValueW > 0)
            return columns and 1 or 0, math.max(0, rows - 1)
        end
        return function(panel, side, routing, empty)
            local frame = panel.frame
            local grips = panel.sizeGrips
            local scale, root
            if model.canvasActive and not empty and not routing.isLocked and not cached.isLocked and not panel.moveOwner.dragActive then
                scale, root = scaleOf(frame), scaleOf(UIParent)
            end
            if not scale or not root then
                if grips then for _, grip in ipairs(grips) do grip:Hide() end end
                return
            end
            if not grips then
                grips = { create(panel, side, "Width"), create(panel, side, "Height"), create(panel, side, "Corner") }
                panel.sizeGrips = grips
            end
            local fx, fy = addon.positionRuntime.AnchorFractions(panel.projectAnchor)
            local sx, sy = fx == 1 and -1 or 1, fy == 1 and -1 or 1
            local zoom = root / scale
            if routing.displayMode == "horizontal" then
                grips[1]:Place("horizontalWidth", sx, 0, zoom)
                grips[2]:Place("horizontalHeight", 0, 1, zoom)
            else
                local columns, rows = gapCounts(panel)
                grips[1]:Place("columnGap", sx, 0, zoom, columns)
                grips[2]:Place("rowGap", 0, 1, zoom, rows)
            end
            grips[3]:Place("scale", sx, sy, zoom)
        end
    end

    local function screenEditor(board, route, actions)
        local model, style = addon.hudLayout, addon.settingsDesign
        local sources, mirrors, zones = { mainPanel, defensivePanel }, {}, {}
        local original = {}
        local drag, editing, input, caret, ghost, lastClick, tools
        local function setMode(mode)
            local state = addon.panelEditRuntime
            if state.draftMode == mode then return end
            for _, source in ipairs(sources) do
                if source.editDragging then source:FinishMouseDrag(false) end
            end
            state.draftMode = mode
            state.Refresh()
        end
        local function suppress(side)
            if original[side] then return true end
            local frame = sources[side].frame
            local alpha = frame:GetAlpha()
            if not SAFE_NUM.IsCleanFiniteNumber(alpha) then return false end
            original[side] = alpha
            sources[side]:SetDraftSuppressed(true)
            frame:SetAlpha(0)
            return true
        end
        local function closeName()
            if not editing then return end
            editing = nil
            input:ClearFocus()
            input:Hide()
            route:SetTyping(false)
        end
        local function stop()
            if drag then
                drag.hit:SetScript("OnUpdate", nil)
                drag.hit.tint:Hide()
                drag = nil
            end
            if caret then caret:Hide() end
            if ghost then ghost:Hide() end
        end
        local function cancel()
            stop()
            closeName()
            lastClick = nil
        end

        local sizeGrips = installSizing(route, actions, function()
            cancel()
            if tools then tools:Hide() end
        end)
        local function hideZone(zone)
            if not zone then return end
            if drag and drag.hit.zone == zone then stop() end
            if editing and editing.hit.zone == zone then closeName() end
            for _, hit in ipairs(zone.hits) do hit:Hide() end
            zone.count = 0
        end
        local function restore(side, suppressed)
            local panel, source = mirrors[side], sources[side]
            if original[side] and not suppressed then
                source:SetDraftSuppressed(false)
                source.frame:SetAlpha(original[side])
                original[side] = nil
            end
            if panel and panel.anchored then
                source:AnchorEditOutline(source.frame)
                panel.anchored = nil
            end
            hideZone(zones[side])
            if panel then panel.frame:Hide() end
            if suppressed then suppress(side) end
        end
        local function hide()
            if tools then tools:Hide() end
            cancel()
            for i = 1, 2 do
                restore(i)
                hideZone(zones[i + 2])
            end
            setMode(nil)
        end
        local function cursor(frame)
            local x, y = GetCursorPosition()
            local scale, left, top = frame:GetEffectiveScale(), frame:GetLeft(), frame:GetTop()
            if SAFE_NUM.IsCleanFiniteNumber(x) and SAFE_NUM.IsCleanFiniteNumber(y)
                and SAFE_NUM.IsCleanFiniteNumber(scale) and scale > 0
                and SAFE_NUM.IsCleanFiniteNumber(left) and SAFE_NUM.IsCleanFiniteNumber(top) then
                return x / scale - left, top - y / scale
            end
        end
        local function valid(hit)
            return hit.id and hit:IsVisible() and actions.allowed() and not board.IsDragging()
        end
        local function anchorName(hit)
            input:ClearAllPoints()
            input:SetPoint("LEFT", hit, "LEFT", -6, 0)
            input:SetSize(math.min(280, math.max(170, hit:GetWidth())), 26)
        end
        local function openName(hit)
            if not valid(hit) then return end
            stop()
            if tools then tools:Hide() end
            lastClick = nil
            if not input then
                input = CreateFrame("EditBox", "StatsProHUDName", UIParent)
                input:SetFrameStrata("FULLSCREEN_DIALOG")
                input:SetClampedToScreen(true)
                if input.SetAutoFocus then input:SetAutoFocus(false) end
                input:EnableMouse(true)
                if input.SetTextInsets then input:SetTextInsets(8, 8, 0, 0) end
                local surface = style.CreateTextureSurface(input, "raised")
                input.surface = surface
                surface:SetAllPoints(input)
                local line = input:CreateTexture(nil, "ARTWORK")
                line:SetPoint("BOTTOMLEFT")
                line:SetPoint("BOTTOMRIGHT")
                line:SetHeight(2)
                style.SetTextureSurfaceColor(line, "accent")
                input:SetScript("OnEscapePressed", closeName)
                input:SetScript("OnEditFocusLost", closeName)
                input:SetScript("OnEnterPressed", function()
                    local e = editing
                    if not e or e.id ~= e.hit.id or not valid(e.hit) then closeName(); return end
                    local name = input:GetText()
                    if not addon.dbRuntime.IsCleanType(name, "string") then return end
                    if name == e.initial or actions.rename(e.id, name) then closeName()
                    else style.SetTextureSurfaceBorder(surface, "danger") end
                end)
            end
            local initial = route:CustomName(hit.id) or hit.name
            editing = { hit = hit, id = hit.id, initial = initial }
            anchorName(hit)
            route:SetTyping(true)
            prepareName(input, initial, 13)
        end

        local function locate(zone)
            local frame = zone.panel.frame
            if not zone.count or zone.count == 0 or not frame:IsVisible() then return end
            local x, y = cursor(frame)
            if not x or x < -5 or x > frame:GetWidth() + 5 or y < -7 or y > frame:GetHeight() + 7 then return end
            local best, distance
            for i = 1, zone.count do
                local hit = zone.hits[i]
                local dx = math.max(0, hit.x - x, x - hit.x - hit.w)
                local dy = math.max(0, hit.y - y, y - hit.y - hit.h)
                local d = dx * dx + dy * dy
                if not distance or d < distance then best, distance = hit, d end
            end
            if not best then return end
            local after
            if zone.flow then after = x > best.x + best.w / 2
            else after = y > best.y + best.h / 2 end
            return best, after
        end
        local function target()
            for index = 4, 1, -1 do
                if zones[index] then
                    local hit, after = locate(zones[index])
                    if hit then
                        local from, to = drag.hit.zone.side, hit.zone.side
                        local id, snapped = board.ScreenTarget(hit, after, drag.id, drag.ids, from)
                        local plan = actions.plan(from, to, drag.id, id, snapped, drag.ids)
                        if plan then return hit, snapped, id, plan end
                        return
                    end
                end
            end
        end
        local function float()
            if not ghost then
                ghost = CreateFrame("Frame", nil, UIParent)
                ghost:SetFrameStrata("TOOLTIP")
                ghost:EnableMouse(false)
                ghost:SetClampedToScreen(true)
                style.CreateTextureSurface(ghost, "raised"):SetAllPoints(ghost)
                ghost.text = ghost:CreateFontString(nil, "OVERLAY")
                style.ApplyTextRole(ghost.text, "body")
                ghost.text:SetPoint("LEFT", 10, 0)
                ghost.text:SetPoint("RIGHT", -10, 0)
                ghost.text:SetWordWrap(false)
                caret = CreateFrame("Frame", nil, UIParent)
                caret:SetFrameStrata("TOOLTIP")
                caret:EnableMouse(false)
                caret.wash = caret:CreateTexture(nil, "BACKGROUND")
                style.SetTextureSurfaceColor(caret.wash, "accent", 0.1)
                local ink = caret:CreateTexture(nil, "ARTWORK")
                ink:SetAllPoints(caret)
                style.SetTextureSurfaceColor(ink, "accent")
                caret.ends = {}
                for i = 1, 2 do
                    local endcap = caret:CreateTexture(nil, "OVERLAY")
                    style.SetTextureSurfaceColor(endcap, "accent")
                    caret.ends[i] = endcap
                end
            end
            local hit = drag.hit
            ghost:SetSize(math.max(120, math.min(380, hit.w + 36)), 26)
            local count = 0
            if drag.ids then for _ in pairs(drag.ids) do count = count + 1 end end
            style.StyleAlias(ghost.text, route:CustomName(hit.id), "body")
            ghost.text:SetText(count > 1 and (count .. "  ×  " .. hit.caption) or hit.caption)
            ghost:Show()
            hit.tint:Show()
            lastClick = nil
            drag.moving = true
        end
        local function insertionEdge(hit, after, id, plan)
            if hit.id == id then return hit, after end
            -- When the actual boundary is hidden, pin the line to the
            -- nearest visible neighbor in the resulting order.
            local zone, best, nearest = hit.zone, nil, nil
            for i = 1, zone.count do
                local neighbor = zone.hits[i]
                if neighbor.id == id then return neighbor, after end
                local slot = plan.slots[neighbor.id]
                if slot and not plan.moved[neighbor.id] then
                    local distance = slot - plan.slots[drag.id]
                    if not best or math.abs(distance) < math.abs(best) then
                        best, nearest = distance, neighbor
                    end
                end
            end
            if nearest then return nearest, best < 0 end
            return hit, after
        end
        -- The full line snaps immediately to the actual edge. The two
        -- endcaps settle in place without moving text or intercepting clicks.
        local function showCaret(hit, after, slot, scale, elapsed)
            local vertical = hit.zone.flow
            local edge = after and "BOTTOM" or "TOP"
            if vertical then edge = after and "RIGHT" or "LEFT" end
            if drag.cueHit ~= hit or drag.cueEdge ~= edge then
                -- Crossing a shared edge can change hit without changing the slot.
                if not drag.cueHit or drag.cueHit.zone ~= hit.zone or drag.cueSlot ~= slot then drag.cueAge = 0 end
                drag.cueHit, drag.cueEdge, drag.cueSlot = hit, edge, slot
                caret:ClearAllPoints()
                caret:SetPoint("CENTER", hit, edge)
                caret.wash:ClearAllPoints()
                caret.wash:SetAllPoints(hit)
                for i, cap in ipairs(caret.ends) do
                    local side = i == 1 and "LEFT" or "RIGHT"
                    if vertical then side = i == 1 and "TOP" or "BOTTOM" end
                    cap:ClearAllPoints()
                    cap:SetPoint("CENTER", caret, side)
                end
            end
            if vertical then caret:SetSize(2, hit.h * scale)
            else caret:SetSize(hit.w * scale, 2) end
            if drag.cueAge then
                drag.cueAge = drag.cueAge + (elapsed or 0)
                local left = motionRemaining(drag.cueAge)
                local size = 5 + left * 3
                for _, cap in ipairs(caret.ends) do cap:SetSize(size, size) end
                caret.wash:SetAlpha(1 - 0.65 * left)
                if left == 0 then drag.cueAge = nil end
            end
            caret:Show()
        end
        local function track(_, elapsed)
            if not drag or not valid(drag.hit) or drag.id ~= drag.hit.id then stop(); return end
            local x, y = cursor(UIParent)
            if not x then stop(); return end
            if not drag.moving then
                if math.abs(x - drag.x) < 4 and math.abs(y - drag.y) < 4 then return end
                float()
            end
            ghost:ClearAllPoints()
            ghost:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x + 16, -y - 14)
            local hit, after, id, plan = target()
            if not hit or not plan then drag.cueHit = nil; caret:Hide(); return end
            hit, after = insertionEdge(hit, after, id, plan)
            local a, b = hit:GetParent():GetEffectiveScale(), UIParent:GetEffectiveScale()
            if not SAFE_NUM.IsCleanFiniteNumber(a) or not SAFE_NUM.IsCleanFiniteNumber(b) or a <= 0 or b <= 0 then stop(); return end
            showCaret(hit, after, plan.slots[drag.id], a / b, elapsed)
        end

        local function sameCell(hit, key)
            if hit.zone.panel.moveOwner then return false end
            if not lastClick or lastClick.hit ~= hit or lastClick.id ~= hit.id or lastClick.key ~= key then return false end
            local elapsed = GetTime() - lastClick.time
            return elapsed >= 0 and elapsed <= 0.35
        end
        local function press(hit, button)
            if not valid(hit) then return end
            if button == "RightButton" and not drag then
                closeName()
                lastClick = nil
                local toggle = tools and tools.context and tools.hit == hit
                if tools then tools:Hide() end
                if toggle then return end
                local id, key = hit.id, columnAt(hit, cursor(hit.zone.panel.frame) or 0)
                if actions.select(hit.zone.side, id, key) and hit.id == id and valid(hit) then
                    tools = tools or createTools(route, actions, openName, valid)
                    tools:Refresh(hit, key, true)
                end
                return
            end
            if button ~= "LeftButton" then return end
            closeName()
            if tools then tools:Hide() end
            stop()
            local x, y = cursor(UIParent)
            if not x then return end
            drag = { hit = hit, id = hit.id, x = x, y = y, ids = actions.selection(hit.id, hit.zone.side) }
            if not hit.zone.panel.moveOwner then hit:SetScript("OnUpdate", track) end
        end
        local function release(hit)
            if not drag or hit ~= drag.hit then return end
            if not hit.zone.panel.moveOwner then track() end
            local d = drag
            if not d then return end
            if d.moving then
                local dest, after, id = target()
                stop()
                if dest then actions.move(hit.zone.side, dest.zone.side, d.id, id, after, d.ids) end
            else
                stop()
                local key = columnAt(hit, cursor(hit.zone.panel.frame) or 0)
                if not actions.select(hit.zone.side, d.id, key) then lastClick = nil; return end
                if #route:SelectedIDs() ~= 1 or route:Selected() ~= d.id then lastClick = nil; return end
                if sameCell(hit, key) then openName(hit)
                elseif hit.id == d.id and valid(hit) then
                    lastClick = { hit = hit, id = d.id, key = key, time = GetTime() }
                    tools = tools or createTools(route, actions, openName, valid)
                    tools:Refresh(hit, key)
                end
            end
        end
        -- On the game screen the gesture belongs to the panel, including
        -- inter-row space, section headers and an empty Split destination.
        local function movement(surface, panel)
            local source = panel.moveOwner
            surface:EnableMouse(true)
            surface:RegisterForDrag("LeftButton")
            surface:SetScript("OnDragStart", function()
                if not panel.anchored or not actions.allowed() or board.IsDragging() then return end
                cancel()
                if tools then tools:Hide() end
                source:StartEditDrag(surface)
            end)
            surface:SetScript("OnDragStop", function()
                if source.editSurface == surface then source:FinishMouseDrag(true, true) end
            end)
            surface:HookScript("OnHide", function()
                if source.editSurface == surface then source:FinishMouseDrag(false) end
            end)
        end
        local function newHit(zone, index)
            local frame = zone.panel.frame
            local hit = CreateFrame("Button", frame:GetName() .. "EditRow" .. index, frame)
            hit.zone = zone
            if not zone.panel.moveOwner then
                hit:EnableMouse(true)
                hit:RegisterForDrag("LeftButton")
                hit:SetScript("OnDragStop", release)
            end
            hit:SetFrameLevel(frame:GetFrameLevel() + 2)
            hit.tint = hit:CreateTexture(nil, "OVERLAY")
            style.SetTextureSurfaceColor(hit.tint, "accent", 0.18)
            hit.tint:SetAllPoints(hit)
            hit.tint:Hide()
            hit:SetScript("OnEnter", function()
                if not drag then hit.tint:Show() end
            end)
            hit:SetScript("OnLeave", function()
                if (not drag or drag.hit ~= hit) and not (tools and tools.hit == hit) then hit.tint:Hide() end
            end)
            hit:SetScript("OnMouseDown", press)
            hit:SetScript("OnMouseUp", function(_, key) if key == "LeftButton" then release(hit) end end)
            hit:SetScript("OnDoubleClick", function(_, key)
                if key == "LeftButton" and valid(hit) and not (drag and drag.moving)
                    and sameCell(hit, columnAt(hit, cursor(frame) or 0)) then openName(hit) end
            end)
            hit:SetScript("OnHide", function()
                if drag and drag.hit == hit then stop() end
                if tools and tools.hit == hit then tools:Hide() end
                if editing and editing.hit == hit then closeName() end
                if lastClick and lastClick.hit == hit then lastClick = nil end
                hit.tint:Hide()
            end)
            if zone.panel.moveOwner then movement(hit, zone.panel) end
            zone.hits[index] = hit
            return hit
        end

        local function bind(index, panel, side, bucket, empty)
            local zone = zones[index]
            if not zone then
                zone = { hits = {}, panel = panel, side = side }
                zones[index] = zone
            end
            local frame, count = panel.frame, 0
            local repair = bucket.repairIndex
            local rename = editing and editing.hit.zone == zone and editing
            local tool = tools and tools.hit and tools.hit.zone == zone and tools
            local nextName, nextTool
            local multi = #route:SelectedIDs() > 1
            local total = #bucket.labels
            if not repair and bucket.repairStr ~= "" then repair, total = total + 1, total + 1 end
            zone.flow = panel.screenTiles ~= nil and not empty
            for i = 1, math.max(total, 1) do
                local id = i == repair and "showRepairCost" or bucket.layoutIDs[i]
                if id or empty then
                    count = count + 1
                    local hit = zone.hits[count] or newHit(zone, count)
                    if hit.id ~= id then
                        if lastClick and lastClick.hit == hit then lastClick = nil end
                        if drag and drag.hit == hit then stop() end
                        hit.id = id
                    end
                    if rename and id == rename.id then nextName = hit end
                    if tool and id == tool.id then nextTool = hit end
                    local cell = zone.flow and panel.screenTiles[i]
                    local x, y, w, h = 0, 0, frame:GetWidth(), frame:GetHeight()
                    if cell then
                        x, y, w, h = cell.hitX, cell.y, cell.hitWidth, cell.hitHeight
                    elseif not empty then
                        y = model.RowY(i, panel.lastLineH, bucket.sectionGaps)
                        h = math.min(h - y, panel.lastLineH)
                    end
                    if hit.x ~= x or hit.y ~= y or hit.w ~= w or hit.h ~= h then
                        hit.x, hit.y, hit.w, hit.h = x, y, w, h
                        hit:ClearAllPoints()
                        hit:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
                        hit:SetSize(math.max(1, w), math.max(1, h))
                    end
                    if id then
                        local label = i == repair and bucket.repairLabelStr or bucket.labels[i]
                        local rating = bucket.ratings[i]
                        local value = bucket.values[i]
                        if i == repair then value = bucket.repairStr end
                        hit.name = editableName(id, label)
                        hit.caption = route:CustomName(id) or hit.name
                        if not issecretvalue(rating) and rating and rating ~= "" then hit.caption = hit.caption .. "  " .. rating end
                        if not issecretvalue(value) and value and value ~= "" then hit.caption = hit.caption .. "  " .. value end
                    end
                    if multi and id and actions.selection(id, zone.side) then
                        if not hit.selection then
                            hit.selection = hit:CreateTexture(nil, "BACKGROUND")
                            style.SetTextureSurfaceColor(hit.selection, "accent", 0.26)
                            hit.selection:SetAllPoints(hit)
                        end
                        hit.selection:Show()
                    elseif hit.selection then hit.selection:Hide() end
                    hit:Show()
                end
            end
            -- Transfer the active controls before hiding surplus pooled hits.
            -- OnHide still cancels when the actual stat or its panel is gone.
            if rename and rename == editing then
                if not nextName or multi or route:Selected() ~= rename.id then
                    closeName()
                elseif nextName ~= rename.hit then
                    rename.hit = nextName
                    anchorName(nextName)
                end
            end
            if tool and tool.hit and nextTool and nextTool ~= tool.hit then
                tool.hit.tint:Hide()
                tool.hit = nextTool
            end
            for i = count + 1, #zone.hits do zone.hits[i]:Hide() end
            zone.count = count
        end

        function model.AnchorDraft(panel, source, anchor)
            if panel.projectAnchor == anchor then return end
            panel.projectAnchor = nil
            panel.frame:ClearAllPoints()
            panel.frame:SetPoint(anchor, source.frame, anchor)
            panel.projectAnchor = anchor
        end
        local function reflect(side, bucket, layout, routing)
            local source = sources[side]
            local panel = mirrors[side]
            if not panel then
                panel = model.NewGridMeasurement(UIParent, side == 1 and "StatsProHUDMainDraft" or "StatsProHUDSideDraft")
                mirrors[side] = panel
                local frame = panel.frame
                panel.moveOwner = source
                movement(frame, panel)
                frame:SetFrameStrata("HIGH")
                frame:SetClampedToScreen(true)
                panel.prompt = frame:CreateFontString(nil, "OVERLAY")
                style.ApplyTextRole(panel.prompt, "controlMetadata")
                panel.prompt:SetPoint("CENTER")
                panel.prompt:Hide()
            end
            local frame = panel.frame
            local empty = #bucket.labels == 0 and bucket.repairStr == ""
            if empty and routing.displayMode ~= "split" then return restore(side, true) end
            if empty then
                if not panel.prompt:IsShown() then
                    panel:Hide()
                    for _, region in ipairs(panel:FontRegions()) do region:Hide() end
                end
                panel.lastFrameWidth, panel.lastFrameHeight = nil, nil
                panel.requestedScale, panel.flowScaleLimit = routing.scale or 1, nil
                model.StyleMeasurement(panel, source, routing.previewCustomStyle)
                frame:SetSize(134, 24)
                panel.prompt:SetText("+  " .. L(side == 1 and "Main Panel" or "Side Panel"))
                panel.prompt:Show()
                frame:Show()
            else
                if panel.prompt:IsShown() then
                    panel.prompt:Hide()
                    panel.labelText:Show()
                    panel.ratingText:Show()
                    panel.valueText:Show()
                end
                model.DrawPreviewPanel(panel, source, bucket, layout, routing, math.huge)
            end
            local w, h = panel:PreviewSize()
            if not w or w <= 0 or h <= 0 then
                return restore(side)
            end
            local scale = panel:FittedScale(w, h)
            -- A cell edit keeps the content origin. A taller or shorter
            -- routed draft follows the same top edge as the live panel.
            local anchor = "TOPLEFT"
            panel.trackSourceAnchor = not source:IsShown() or not board.pinContentOrigin[side]
            if source.editDragging and panel.projectAnchor then
                anchor = panel.projectAnchor
            elseif panel.trackSourceAnchor then
                local point = source.frame:GetPoint()
                -- Undo restores the position before the next height tick.
                -- The last measured, still visible frame remains the reference.
                local height = source.anchorHeight or source.lastFrameHeight
                panel.pinTop = not empty and source:IsShown() and height and (height ~= h
                    or (source.requestedScale == routing.scale and (source.effectiveScale or 1) ~= scale))
                if addon.dbRuntime.IsCleanType(point, "string") then
                    anchor = panel.pinTop and addon.positionRuntime.TopAnchor(point) or point
                end
            else
                panel.pinTop = nil
            end
            model.AnchorDraft(panel, source, anchor)
            panel:SetPreviewScale(scale)
            bind(side, panel, side, bucket, empty)
            if not suppress(side) then return restore(side) end
            if not panel.anchored then
                source:AnchorEditOutline(frame)
                panel.anchored = true
            end
            sizeGrips(panel, side, routing, empty)
        end
        model.screenPanels = mirrors
        function model.BindDockRows(buckets, dockPanels, routing)
            local active = dockPanels and actions.allowed()
            for i = 1, 2 do
                local panel = active and dockPanels[i]
                if (i == 1 or routing.displayMode == "split") and panel and panel.frame:IsVisible() then
                    bind(i + 2, panel, i, buckets[i])
                else hideZone(zones[i + 2]) end
            end
        end
        function model.DrawScreenDraft(buckets, layouts, routing)
            if not actions.allowed() then hide(); return end
            if not buckets then model.BindDockRows(nil, nil, routing) end
            local unlocked = not GetDB("isLocked") and GetDB("isVisible")
            local project = (model.canvasActive and routing.isVisible) or (unlocked and not routing.isLocked)
            setMode(unlocked and (project and not routing.isLocked and routing.isVisible and routing.displayMode or "hidden") or nil)
            for i = 1, 2 do
                local wanted = i == 1 or routing.displayMode == "split"
                if wanted and project and routing.isVisible then
                    reflect(i, buckets[i], layouts[i], routing)
                else restore(i, project or not routing.isVisible) end
            end
        end
        function model.RefreshScreenTools()
            if not tools or not tools.hit then return end
            local hit = tools.hit
            local id, side, key = route:Selected()
            if not valid(hit) or hit.id ~= tools.id or id ~= tools.id or hit.zone.side ~= side or #route:SelectedIDs() ~= 1 then
                tools:Hide()
            else
                tools:Refresh(hit, key)
            end
        end
        model.HideScreenDraft = hide
    end

    -- The canvas borrows the actual footer. Both views keep the same owner,
    -- undo stack and Apply transaction, including validation and rollback.
    local function installCanvas(context, route, allowed, refresh, buttons, clearDraft)
        local model, style = addon.hudLayout, addon.settingsDesign
        local host, footer = context.frame, context.layoutActions
        local bar, paused
        local name = "StatsProCanvasBar"
        local typing = false
        local function busy()
            return typing or (route.screenSwatch and route.screenSwatch.statsProActive)
        end
        function route:RefreshCanvasControls()
            if not paused then model.RefreshCanvas(self:HasPending()) end
        end
        function route:SetTyping(value)
            typing = value
            self:RefreshCanvasControls()
        end

        local function release()
            if not model.canvasActive then return end
            model.canvasActive, paused = false, nil
            addon.profileUI.CancelSpecialFrameRestore(name)
            addon.profileUI.RemoveSpecialFrame(name)
            model.CancelEditorInput()
            model.HideCompanion()
            addon.panelEditRuntime.SetRequested(false)
            bar:Hide()
            footer:ClearAllPoints()
            buttons.apply:Show()
            buttons.cancel:Show()
            footer:SetParent(host)
            local g = style.tokens.geometry
            footer:SetPoint("BOTTOMLEFT", g.scrollLeft, g.scrollBottom)
        end
        function model.ReturnToLayout()
            if not model.canvasActive then return end
            release()
            host:Show()
            addon.settingsUI.RefreshActiveScroll()
            addon.profileUI.RefreshSafe()
            refresh()
        end
        host:HookScript("OnShow", release)

        local function build()
            bar = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
            bar:Hide()
            bar:SetFrameStrata("DIALOG")
            bar:SetSize(footer:GetWidth() + 16, 77)
            bar:SetPoint("TOP", UIParent, "TOP", 0, -48)
            bar:SetMovable(true)
            bar:SetClampedToScreen(true)
            bar:EnableMouse(true)
            bar:RegisterForDrag("LeftButton")
            bar:SetScript("OnDragStart", function()
                if allowed() then bar:StartMoving() end
            end)
            bar:SetScript("OnDragStop", function() bar:StopMovingOrSizing() end)
            style.ApplySurface(bar, "window")
            style.DrawLogo(bar, bar, "TOPLEFT", 18, -19)
            local title = bar:CreateFontString(nil, "OVERLAY")
            style.ApplyTextRole(title, "section")
            title:SetPoint("LEFT", bar, "TOPLEFT", 36, -19)
            title:SetText("StatsPro")
            local hint = bar:CreateFontString(nil, "OVERLAY")
            style.ApplyTextRole(hint, "controlMetadata")
            hint:SetPoint("LEFT", title, "RIGHT", 12, 0)
            hint:SetJustifyH("LEFT")
            hint:SetWordWrap(true)
            hint:SetMaxLines(2)
            hint:SetHeight(30)
            bar.hint = hint
            local back = style.CreateShellButton(bar, "StatsProCanvasBack", "field")
            back:SetSize(101, 25)
            back:SetPoint("TOPRIGHT", -9, -6)
            local mirror = style.CreateShellButton(bar, "StatsProCanvasMirror", "field", "metadata")
            mirror:SetSize(80, 25)
            mirror:SetPoint("RIGHT", back, "LEFT", -5, 0)
            mirror:SetScript("OnClick", function(self)
                if self:IsVisible() and allowed() and not busy() and route:Get("displayMode") == "split"
                    and not cached.isLocked and not route:Get("isLocked") then
                    local _, side = route:Selected()
                    if not model.MirrorPanels(side == 2) then PrintMsg(L("Move the selected panel away from the screen center.")) end
                    refresh()
                end
            end)
            style.AttachTooltip(mirror, function()
                local _, side = route:Selected()
                return L("Mirror"), L(side == 2 and "Main Panel" or "Side Panel") .. " · " .. L("Apply")
            end)
            bar.mirror = mirror
            bar.back = back
            bar.title = title
            -- The single-row inspector is hidden for a multi-selection.
            -- Keep batch styling reachable without returning to Settings.
            local multi = style.CreateShellButton(bar, "StatsProCanvasStyle", "field", "metadata")
            multi:SetHeight(25)
            multi:SetPoint("LEFT", title, "RIGHT", 12, 0)
            multi:SetScript("OnClick", function(self)
                if self:IsVisible() and allowed() and not busy() then route:ToggleStyles(self) end
            end)
            multi:SetScript("OnHide", function(self) route:CloseStyles(self) end)
            bar.multi = multi
            back:SetScript("OnClick", model.ReturnToLayout)
            -- With no changes left to commit, give the player a direct way
            -- back to the game. Never use Done to discard a pending edit.
            local done = style.CreateShellButton(bar, "StatsProCanvasDone", "primary")
            done:SetAllPoints(buttons.apply)
            PushLocalizedLabel(function() done:SetText(L("Done")) end)
            done:SetScript("OnClick", function()
                if not done:IsVisible() or not model.canvasActive or busy() or route:HasPending() then return end
                release()
                clearDraft()
            end)
            bar.done = done
            style.AttachTooltip(back, function() return L("Layout"), L("Edit HUD") .. "  /ss edit" end)
            PushLocalizedLabel(function() back:SetText(L("Layout")) end)
            local line = bar:CreateTexture(nil, "ARTWORK")
            line:SetPoint("TOPLEFT", 10, -37)
            line:SetPoint("TOPRIGHT", -10, -37)
            line:SetHeight(1)
            style.SetTextureSurfaceColor(line, "accentMuted")
            bar:SetScript("OnHide", function()
                bar:StopMovingOrSizing()
                if not bar:IsShown() and model.canvasActive and not paused then
                    model.ReturnToLayout()
                    -- Do not let the same Escape close the window we just restored.
                    addon.profileUI.DeferSpecialFrameRestore("StatsProConfigFrame", function()
                        return host:IsShown() and not model.canvasActive
                    end)
                end
            end)
        end
        function model.PauseCanvas()
            if not model.canvasActive then return end
            model.CancelSizing()
            paused = true
            addon.profileUI.RemoveSpecialFrame(name)
            bar:Hide()
        end
        function model.RefreshCanvas(dirty)
            -- The same history controls are used in Layout and on the canvas.
            -- A pending name or color still belongs to the selected draft row.
            local pending = busy()
            style.SetControlBlocked(buttons.reset, "editInput", pending)
            style.SetControlBlocked(buttons.undo, "editInput", pending)
            style.SetControlBlocked(buttons.redo, "editInput", pending)
            style.SetControlBlocked(buttons.before, "editInput", pending)
            if not model.canvasActive then return end
            if addon.profileRuntime.CombatBlocksUI() then
                model.PauseCanvas()
                return
            end
            if not bar:IsShown() then
                paused = false
                addon.profileUI.PushSpecialFrame(name)
                bar:Show()
            end
            if pending then
                bar.done:Hide()
                buttons.apply:Hide()
                buttons.cancel:Hide()
            elseif dirty then
                bar.done:Hide()
                buttons.apply:Show()
                buttons.cancel:Show()
            else
                buttons.apply:Hide()
                buttons.cancel:Hide()
                bar.done:Show()
            end
            style.FitRootFrame(bar)
            local split = route:Get("displayMode") == "split" and not pending and not cached.isLocked and not route:Get("isLocked")
            if split then bar.mirror:SetText(L("Mirror")); bar.mirror:Show() else bar.mirror:Hide() end
            if split ~= bar.showMirror then
                bar.showMirror = split
                bar.hint:ClearAllPoints()
                bar.hint:SetPoint("LEFT", bar.title, "RIGHT", 12, 0)
                bar.hint:SetPoint("RIGHT", split and bar.mirror or bar.back, "LEFT", -8, 0)
                bar.multi:ClearAllPoints()
                bar.multi:SetPoint("LEFT", bar.title, "RIGHT", 12, 0)
                bar.multi:SetPoint("RIGHT", split and bar.mirror or bar.back, "LEFT", -8, 0)
            end
            local count = not pending and #route:SelectedIDs() or 0
            if count > 1 and not route.sizeCaption then
                bar.hint:Hide()
                bar.multi:SetText(L("Row style") .. "  (" .. count .. ")")
                bar.multi:Show()
            else
                bar.multi:Hide()
                bar.hint:Show()
            end
            local visible = model.screenPanels[1] and model.screenPanels[1].frame:IsShown()
                or model.screenPanels[2] and model.screenPanels[2].frame:IsShown()
            bar.hint:SetText(route.sizeCaption or L(typing and "Enter to confirm. Esc to cancel." or pending and "Stat color"
                or visible and "Click a stat to edit. Drag to move the panel." or "No visible stats"))
        end
        function model.EnterCanvas()
            if model.canvasActive or not host:IsVisible()
                or (addon.profileUI.manager and addon.profileUI.manager:IsShown())
                or (addon.profileUI.operationDialog and addon.profileUI.operationDialog:IsShown())
                or addon.profileRuntime.CombatBlocksUI() then return end
            if not addon.appearancePresets.EndTryOn() or not route:AdoptSetup() then
                PrintMsg(L("Apply or cancel the preview first."))
                return
            end
            if host.activeTabIndex ~= 2 then context.switchToTab(2) else refresh() end
            if host.activeTabIndex ~= 2 or not allowed() or not addon.dbRuntime.GetWritableSettings(false, "hudLayout") then return end
            if not route:Get("isVisible") then PrintMsg(L("Show Stats Panel")); return end
            if not bar then build() end
            addon.sharedFonts.SuspendNotice()
            model.CancelEditorInput()
            model.canvasActive = true
            host:Hide()
            footer:ClearAllPoints()
            footer:SetParent(bar)
            footer:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 1)
            addon.panelEditRuntime.SetRequested(true)
            refresh()
        end
    end

    local function installStyles(route, enabled, wheel)
        local model, style = addon.hudLayout, addon.settingsDesign
        local menu
        -- Units come from row definitions and the draft, even if a reading is
        -- currently protected or unavailable. Never inspect a value string.
        local percentages = { showDurability = true }
        if addon.forever.enabled then
            for _, group in pairs(addon.forever.rows) do
                for _, row in ipairs(group) do
                    percentages[row.showKey] = row.kind == "percent" or row.kind == "movement"
                end
            end
        end
        local function unit(id)
            if model.IsRated(id) then
                if not route:Get("showPercentage") or (route:CanFormat(id) and route:Format(id) == "r") then
                    return L("Rating")
                end
                return "%"
            end
            if percentages[id] or (not addon.forever.enabled and model.sectionsByID[id] == "Defensive") then return "%" end
        end
        local function targetLabel()
            local label, suffix = L("Target"), unit(menu.id)
            if not suffix then return label end
            if menu.count > 1 then
                for _, id in ipairs(route:SelectedIDs()) do
                    if id ~= "showRepairCost" and unit(id) ~= suffix then return label end
                end
            end
            return label .. " (" .. suffix .. ")"
        end
        local function current()
            return menu and menu:IsVisible() and menu.anchor and menu.anchor:IsVisible() and menu.id == route:StyleSubject()
                and menu.count == #route:SelectedIDs() and enabled()
        end
        function route:CloseStyles(anchor)
            if menu and menu:IsShown() and (not anchor or menu.anchor == anchor) then menu:Hide() end
        end
        function route:RefreshStyles()
            if not menu or not menu:IsShown() then return end
            if not current() then menu:Hide(); return end
            local spec = route:Style(menu.id) or {}
            menu.targetLabel:SetText(targetLabel())
            local visual = route:Visual(menu.id)
            local target = visual == "goal" or visual == "bar" or visual == "ring"
            local align = not model.IsFlow(route:Get("displayMode"))
            if menu.withTarget ~= target or menu.withAlign ~= align then
                menu.withTarget, menu.withAlign = target, align
                if target then
                    menu.targetLabel:Show()
                    menu.input:Show()
                    menu.confirm:Show()
                else
                    menu.input:ClearFocus()
                    menu.input:SetText(tostring(route:Goal(menu.id) or 100))
                    menu.targetLabel:Hide()
                    menu.input:Hide()
                    menu.confirm:Hide()
                end
                for _, option in ipairs(menu.lower) do
                    option:ClearAllPoints()
                    option:SetPoint("TOPLEFT", option.left, -option.top + (target and 0 or 30))
                end
                if align then menu.align:Show() else menu.align:Hide() end
                menu:SetHeight(278 - (target and 0 or 30) - (align and 0 or 29))
            end
            for _, item in ipairs(menu.options) do
                markChoice(item, visual == item.visual, "field")
            end
            menu.size:SetText("Aa   " .. (spec.scale or 100) .. "%")
            menu.opacity:SetText(L("Fill") .. "  " .. (spec.opacity and spec.opacity .. "%" or "–"))
            markChoice(menu.border, spec.border, "field")
            style.SetControlBlocked(menu.copy, "dependency", menu.count > 1)
            style.SetControlBlocked(menu.paste, "dependency", not route:HasBrush())
            style.SetControlBlocked(menu.align, "dependency", model.IsFlow(route:Get("displayMode")))
        end
        local function choose(code)
            if not current() then return end
            local n
            if code == "bar" or code == "goal" or code == "ring" then
                local raw = menu.input:GetText()
                if not addon.dbRuntime.IsCleanType(raw, "string") then return end
                if #raw <= 10 and raw:match("^%d+[.,]?%d*$") then n = tonumber((raw:gsub(",", "."))) end
                if not model.ValidGoal(n, menu.id) then
                    style.SetTextureSurfaceBorder(menu.surface, "danger")
                    menu.input:SetFocus()
                    menu.input:HighlightText()
                    return
                end
            end
            menu.input:ClearFocus()
            route:SetVisual(menu.id, code, n)
        end
        local function build()
            menu = CreateFrame("Frame", "StatsProRowStyles", UIParent, "BackdropTemplate")
            menu:Hide()
            menu:EnableMouse(true)
            menu:SetFrameStrata("FULLSCREEN_DIALOG")
            menu:SetSize(304, 278)
            menu:SetClampedToScreen(true)
            wheel(menu)
            style.ApplySurface(menu, "window")
            local title = menu:CreateFontString(nil, "OVERLAY")
            style.ApplyTextRole(title, "section")
            title:SetPoint("TOPLEFT", 12, -9)
            title:SetWidth(244)
            title:SetWordWrap(false)
            title:SetJustifyH("LEFT")
            menu.title = title
            menu.lower = {}
            local function button(name, x, y, width, label, action)
                local b = style.CreateShellButton(menu, "StatsProRow" .. name, "field", "controlMetadata")
                b:SetPoint("TOPLEFT", x, -y)
                if y >= 182 then
                    b.left, b.top = x, y
                    menu.lower[#menu.lower + 1] = b
                end
                b:SetSize(width, 25)
                if label then PushLocalizedLabel(function() b:SetText(L(label)) end) end
                b:SetScript("OnClick", function()
                    if current() and style.IsControlEnabled(b) then action() end
                end)
                return b
            end
            local close = CreateFrame("Button", "StatsProRowClose", menu, "UIPanelCloseButton")
            close:SetPoint("TOPRIGHT", -5, -5)
            style.StyleCloseButton(close)
            close:SetScript("OnClick", function() menu:Hide() end)
            menu.options = {}
            local labels = { "Auto style", "Number only", "Bar", "Target", "Change", "Card", "Icon", "Ring" }
            for i, label in ipairs(labels) do
                local code = model.VisualStyles[i - 1]
                local b = button("Style" .. i, 10 + ((i - 1) % 2) * 144, 34 + math.floor((i - 1) / 2) * 29,
                    140, label, function() choose(code) end)
                b.visual = code
                menu.options[i] = b
            end
            local goal = menu:CreateFontString(nil, "OVERLAY")
            style.ApplyTextRole(goal, "controlMetadata")
            goal:SetPoint("LEFT", menu, "TOPLEFT", 12, -165)
            goal:SetWidth(116)
            goal:SetWordWrap(false)
            goal:SetJustifyH("LEFT")
            menu.targetLabel = goal
            local input = CreateFrame("EditBox", "StatsProRowTarget", menu)
            if input.SetAutoFocus then input:SetAutoFocus(false) end
            input:EnableMouse(true)
            input:SetSize(101, 25)
            input:SetPoint("TOPLEFT", 130, -152)
            if input.SetTextInsets then input:SetTextInsets(8, 8, 0, 0) end
            RegisterConfigFont(input, 13, nil, "rowTarget")
            input:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
            local surface = style.CreateTextureSurface(input, "raised")
            surface:SetAllPoints(input)
            menu.input, menu.surface = input, surface
            input:SetScript("OnEscapePressed", function() menu:Hide() end)
            input:SetScript("OnTextChanged", function() style.SetTextureSurfaceBorder(surface, "accent") end)
            local function submit()
                local code = route:Visual(menu.id)
                choose((code == "ring" or code == "bar") and code or "goal")
            end
            input:SetScript("OnEnterPressed", submit)
            menu.confirm = button("Confirm", 235, 152, 59, nil, submit)
            menu.confirm:SetText("OK")
            style.AttachTooltip(input, function() return targetLabel(), L("Bar") .. " / " .. L("Ring") .. " / " .. L("Target") end)
            menu.size = button("Size", 10, 182, 87, nil, function() route:CycleLook("scale") end)
            menu.opacity = button("Opacity", 101, 182, 103, nil, function() route:CycleLook("opacity") end)
            menu.border = button("Border", 208, 182, 86, "Border", function() route:CycleLook("border") end)
            menu.copy = button("Copy", 10, 215, 140, "Copy style", function()
                if route:CopyStyle() then menu:Hide() end
            end)
            menu.paste = button("Paste", 154, 215, 140, "Paste style", function()
                if route:PasteStyle() then menu:Hide() end
            end)
            menu.align = button("Align", 10, 244, 284, "Align to grid", function()
                if route:AlignRows() then menu:Hide() end
            end)
            menu:SetScript("OnHide", function()
                if menu:IsShown() then menu:Hide() end
                input:ClearFocus()
                menu.anchor, menu.id = nil, nil
            end)
        end
        function route:ToggleStyles(anchor)
            local same = menu and menu:IsShown() and menu.anchor == anchor
            route:CloseStyles()
            if same or not enabled() then return end
            local id = route:StyleSubject()
            if not id then return end
            if not menu then build() end
            route:ClosePalette()
            CloseDropDownMenus()
            menu.id, menu.anchor, menu.count = id, anchor, #route:SelectedIDs()
            local name = model.StatName(route, id)
            style.StyleAlias(menu.title, route:CustomName(id), "section")
            menu.title:SetText(name .. (menu.count > 1 and "  +" .. (menu.count - 1) or ""))
            menu.input:SetText(tostring(route:Goal(id) or 100))
            style.SetTextureSurfaceBorder(menu.surface, "accent")
            style.FitRootFrame(menu)
            menu:ClearAllPoints()
            local top = anchor.GetTop and anchor:GetTop()
            if SAFE_NUM.IsCleanFiniteNumber(top) and top < menu:GetHeight() + 40 then
                menu:SetPoint("BOTTOM", anchor, "TOP", 0, 4)
            else menu:SetPoint("TOP", anchor, "BOTTOM", 0, -4) end
            menu:Show()
            route:RefreshStyles()
        end
    end

    -- Store only completed edits. Moving between stacks captures the current
    -- draft, without treating that snapshot as a new edit that clears Redo.
    local function newDraftHistory(snapshot)
        local undo, redo = {}, {}
        local stacks = { undo, redo }
        local history = {}
        function history.Clear()
            wipe(undo)
            wipe(redo)
        end
        function history.Push(before)
            wipe(redo)
            undo[#undo + 1] = before
            if #undo > 24 then table.remove(undo, 1) end
        end
        function history.Visit(visit)
            for _, stack in ipairs(stacks) do
                for _, state in ipairs(stack) do visit(state) end
            end
        end
        local function travel(from, to)
            local state = table.remove(from)
            if state then to[#to + 1] = snapshot() end
            return state
        end
        function history.CanUndo() return #undo > 0 end
        function history.CanRedo() return #redo > 0 end
        function history.Undo() return travel(undo, redo) end
        function history.Redo() return travel(redo, undo) end
        return history
    end

    function addon.hudLayout.BuildEditor(context, cursor)
        local model, style = addon.hudLayout, addon.settingsDesign
        local editor = CreateFrame("Frame", "StatsProLayoutEditor", context.layoutEditorParent)
        local width = context.scrollChildWidth - 2 * cursor.padX
        editor:SetSize(width, 120)
        editor:SetPoint("TOPLEFT", cursor.padX, cursor.y)
        local buttons, sliders, measurements, visibleRows = {}, {}, {}, {}
        context.actions = buttons
        local routing, committed = {}, {}
        local colors, moves, textEdits = {}, {}, {}
        local pinRoleDefaults
        local themes = addon.appearancePresets
        local function currentStyle()
            return themes.session and not themes.session.hover and themes.session or nil
        end
        ---@type {visual: string?, goal: number?, color: table?, style: table?, rated: boolean, format: string?}?
        local brush
        local original = { Get = function(_, key) return committed[key] end }
        local layouts = { model.Default(), model.Default() }
        local owner, activation, baseline, keepSide
        local blocks, selectedCell, sliderGesture
        local activePanel = 1
        local route, outer = context.layoutDraft, context.scrollFrame
        local includeHidden = false
        local board, refresh
        local known = {}
        for _, key in ipairs(model.routingKeys) do known[key] = true end
        local categories = {
            showItemLevel = "splitItemLevel", showDurability = "splitDurability", showRepairCost = "splitRepairCost",
        }
        for id, section in pairs(model.sectionsByID) do
            categories[id] = categories[id] or (section == "Utility" and "splitTertiary" or "split" .. section)
        end
        local members = {}
        for _, id in ipairs(model.catalogIDs) do
            local key = categories[id]
            members[key] = members[key] or {}
            members[key][#members[key] + 1] = id
        end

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

        local function encode()
            if not keepSide and routing.displayMode ~= "split" then return model.Encode(layouts[1]) end
            return model.EncodePanels(layouts[1], layouts[2], keepSide)
        end

        -- Only direct cell and column placement needs a fixed top-left origin.
        -- Row styles and names live on Main for both panels. They must not
        -- move either anchor. Theme transactions always keep the saved anchor.
        local function pinContentOrigin(changed, side)
            if not changed or currentStyle() or routing.displayMode ~= committed.displayMode
                or model.IsFlow(routing.displayMode) or (side == 2 and routing.displayMode ~= "split") then
                return false
            end
            local layout, saved = layouts[side], side == 1 and cached.hudLayout or cached.sideHUDLayout
            return layout.labelOffset ~= saved.labelOffset or layout.ratingOffset ~= saved.ratingOffset
                or layout.valueOffset ~= saved.valueOffset
                or not addon.presetRuntime.ValuesEqual(layout.widths, saved.widths)
                or not addon.presetRuntime.ValuesEqual(layout.cells, saved.cells)
        end

        local function routingDiffers(previous)
            for _, key in ipairs(model.routingKeys) do
                if routing[key] ~= previous[key] then return true end
            end
            return false
        end

        local function routingChanged()
            return pinRoleDefaults or next(colors) ~= nil or next(moves) ~= nil or next(textEdits) ~= nil or routingDiffers(committed)
        end

        local function restoreRouting(values)
            local target = routing.targetSnapshot
            for _, key in ipairs(model.routingKeys) do routing[key] = values[key] end
            if target ~= routing.targetSnapshot and route.refreshTarget then route.refreshTarget() end
        end

        local function readLayout(value)
            local main, side, independent = model.DecodePanels(value)
            return main or model.Default(), side or model.Default(), independent == true
        end

        local function restoreLayout(state)
            -- Split snapshots also encode both panels when they differ only
            -- temporarily. Only a saved layout can infer independence from ";".
            layouts[1], layouts[2] = readLayout(state.layout)
            keepSide = state.keepSide
        end

        local function copyRouting()
            local settings = {}
            for _, key in ipairs(model.routingKeys) do settings[key] = routing[key] end
            return settings
        end
        local function snapshot()
            return { layout = encode(), keepSide = keepSide, routing = copyRouting(), pinRoleDefaults = pinRoleDefaults,
                colors = colors, moves = moves, theme = currentStyle(), textEdits = textEdits,
                styleConflict = route.styleConflict }
        end
        local history = newDraftHistory(snapshot)
        local function remember(before, encoded)
            local theme = currentStyle()
            local sameTheme = before.theme == theme or (theme and addon.presetRuntime.MatchesPreview(
                before.theme, theme.presetID, theme.slot, theme.choices, theme.candidate))
            if before.layout ~= (encoded or encode()) or before.colors ~= colors or before.moves ~= moves
                or before.pinRoleDefaults ~= pinRoleDefaults or not sameTheme
                or before.textEdits ~= textEdits or routingDiffers(before.routing) then
                history.Push(before)
            end
        end

        -- Validate exactly the candidate recorded in history. Each caller
        -- owns its rollback. Continuous gestures record only on release.
        local function acceptLayoutEdit(before)
            local encoded = encode()
            if not model.DecodePanels(encoded) then return false end
            if before then remember(before, encoded) end
            return true
        end

        local function finishSlider()
            if not sliderGesture then return end
            local gesture = sliderGesture
            sliderGesture = nil
            local prior, active = gesture.before.theme, currentStyle()
            if gesture.kind == "style" and prior and prior ~= active
                and addon.presetRuntime.ValuesEqual(prior.candidate, active and active.candidate or prior.baseline) then
                -- A drag back to the original value keeps the named skin.
                route:RestoreStyle(gesture.before)
                return
            end
            remember(gesture.before)
        end

        local function spacingGesture()
            return sliderGesture and sliderGesture.kind == "spacing" and sliderGesture or nil
        end

        local function writable(discard)
            return (not route.recovery or discard == true) and not model.comparing and (context.frame:IsVisible() or model.canvasActive)
                and not addon.hudPresets.session and not addon.profileRuntime.CombatBlocksUI()
        end

        local function syncOwner(explicitKey)
            if route.publishing or model.comparing then return false end
            local current = addon.dbRuntime.GetActiveSettings()
            local count = addon.profileRuntime.activationCount
            -- A canonical saved string is already its own fingerprint.
            -- Re-read legacy encodings, replacements and every new owner.
            local value = GetDB("hudLayout")
            local changed = not rawequal(current, owner) or count ~= activation or baseline == nil
            local main, side, independent, fingerprint
            if changed or issecretvalue(value) or value ~= baseline then
                main, side, independent = readLayout(value)
                fingerprint = independent and model.EncodePanels(main, side, true) or model.Encode(main)
                changed = changed or fingerprint ~= baseline
            end
            if not changed then
                -- Stats and Appearance can update the same profile while the
                -- editor is hidden. Rebase untouched fields in both stacks.
                for _, key in ipairs(model.routingKeys) do
                    local old = committed[key]
                    local preview = themes.session or addon.hudPresets.session
                    -- /ss show and hide override even a conflicting draft of
                    -- the same saved value, without erasing any other edits.
                    local explicit = key == explicitKey
                    if explicit or (old ~= cached[key] and not (preview and (preview.hover or addon.hudPresets.session))) then
                        committed[key] = cached[key]
                        if explicit or routing[key] == old then routing[key] = cached[key] end
                        if not themes.allowlist[key] then
                            local function rebase(entry)
                                if explicit or entry.routing[key] == old then entry.routing[key] = cached[key] end
                            end
                            history.Visit(rebase)
                            if route.pausedStyle then rebase(route.pausedStyle) end
                            if route.recovery then rebase(route.recovery) end
                            if sliderGesture then rebase(sliderGesture.before) end
                        end
                        blocks = nil
                    end
                end
                return false
            end
            owner, activation, baseline = current, count, fingerprint
            layouts[1], layouts[2], keepSide = main, side, independent
            brush, moves, route.pausedStyle, textEdits = nil, {}, nil, {}
            route.styleConflict, route.recovery = nil, nil
            if route.CloseStyles then route:CloseStyles() end
            for _, key in ipairs(model.routingKeys) do committed[key] = cached[key] end
            pinRoleDefaults = nil
            restoreRouting(committed)
            colors = {}
            activePanel, selectedCell, blocks = 1, nil, nil
            includeHidden = false
            sliderGesture = nil
            history.Clear()
            if board then board.CancelDrag() end
            if model.HideScreenDraft then model.HideScreenDraft() end
            if route.cancelCatalogDrag then route.cancelCatalogDrag() end
            return true
        end

        route.Sync = function(explicitKey)
            if owner and (context.frame:IsVisible() or model.canvasActive) then syncOwner(explicitKey) end
        end
        function route:Get(key)
            if owner then return routing[key] end
            return GetDB(key)
        end

        -- An explicit font is profile-local. Language is account-wide. Keep
        -- both out of saved data and exports while the chooser previews them.
        function route:TextValue(key)
            if addon.hudPresets.combatState == true then return end
            local profile = addon.profileRuntime
            if owner and rawequal(owner, addon.dbRuntime.activeSettings) and not self.publishing
                and activation == profile.activationCount and not profile.applyingResolvedContext then
                return textEdits[key]
            end
        end
        local function restoreText(values)
            if textEdits.font == values.font and textEdits.forceLocale == values.forceLocale then return end
            textEdits = values
            runtime.RestoreDraftText()
        end
        local function readChanges()
            if not owner then return false, false end
            local layoutChanged = encode() ~= baseline
            return layoutChanged or routingChanged(), layoutChanged
        end
        function route:IsDirty()
            return (readChanges())
        end
        -- Combat removes the live preview, but the user still owns its draft.
        local function pendingTheme()
            local suspended = route.pausedStyle or route.recovery
            return currentStyle() or (suspended and suspended.theme)
        end
        function route:HasPending(edited)
            if edited == nil then edited = self:IsDirty() end
            return edited or self.recovery ~= nil or pendingTheme() ~= nil
        end
        -- One setting per switch, color, panel position or text preference.
        -- A panel layout is one compound value, regardless of drag distance.
        function route:ChangeCount(layoutChanged)
            if not owner then return 0 end
            if layoutChanged == nil then layoutChanged = encode() ~= baseline end
            local count = layoutChanged and 1 or 0
            for _, key in ipairs(model.routingKeys) do
                if routing[key] ~= committed[key] then count = count + 1 end
            end
            for _ in pairs(colors) do count = count + 1 end
            for _ in pairs(moves) do count = count + 1 end
            for _ in pairs(textEdits) do count = count + 1 end
            local setup = addon.hudPresets.session
            local theme = setup and not setup.hover and setup or pendingTheme()
            if theme then
                local different = false
                for field, value in pairs(theme.candidate) do
                    if not addon.presetRuntime.ValuesEqual(value, theme.baseline[field]) then
                        count, different = count + 1, true
                    end
                end
                if not different then count = count + 1 end
            end
            return count == 0 and pinRoleDefaults and 1 or count
        end
        function route:SetupID()
            if not owner then return addon.hudPresets.CurrentID() end
            local projected = addon.profileRuntime.ShallowCopy(owner)
            for key in pairs(addon.hudPresets.allowlist) do
                if routing[key] ~= nil then projected[key] = routing[key] end
            end
            return addon.hudPresets.CurrentID(projected)
        end
        function route:HasActions(pending)
            if pending == nil then pending = self:HasPending() end
            return owner ~= nil and (pending or history.CanUndo() or history.CanRedo())
        end

        function route:ResumeDraft()
            local recovery = self.recovery
            self.recovery = nil
            if not rawequal(owner, addon.dbRuntime.GetActiveSettings()) then return false end
            if not addon.presetRuntime.SessionIsCurrent(themes, recovery.theme) then
                self.styleConflict = true
                refresh()
                return false
            end
            self.styleConflict = nil
            activation = addon.profileRuntime.activationCount
            history.Visit(function(state)
                local theme = state.theme
                if theme and theme.expected.generation ~= addon.dbRuntime.generation
                    and rawequal(theme.expected.settingsRef, owner) and addon.presetRuntime.SessionIsCurrent(themes, theme, true) then
                    theme.expected.generation = addon.dbRuntime.generation
                end
            end)
            -- Activation rollback repaints the saved font, which may not
            -- cover the script selected in the draft we are resuming.
            if next(textEdits) then runtime.RestoreDraftText("style") end
            for panel, fields in pairs(moves) do
                panel.topPin = recovery.visiblePins[panel]
                panel:RestoreEditorPosition(fields)
            end
            return self:RestoreStyle(recovery)
        end

        function route:PauseStyle()
            if self.pausedStyle or not (currentStyle() or next(textEdits)) then return end
            -- A failed transaction already holds the original style for recovery.
            if not self.recovery then self.pausedStyle = self:CaptureStyle() end
            if next(textEdits) then runtime.RestoreDraftText(themes.session and "style" or "tick") end
        end
        function route:ResumeStyle()
            local state = self.pausedStyle
            self.pausedStyle = nil
            if next(textEdits) then runtime.RestoreDraftText(state and state.theme and "style" or "tick") end
            if state and state.theme then self:RestoreStyle(state) end
        end
        local function restoreStyle(state)
            -- A genuine conflict (different saved colors, sharing, or
            -- profile identity) invalidates the combined edit, not just
            -- its theme. Leave the layout in the editor for review.
            if state.theme and not addon.presetRuntime.SessionIsCurrent(themes, state.theme) then
                if currentStyle() then themes.ForceCancelPreview() end
                route.styleConflict = route:IsDirty() or nil
                PrintMsg(addon.profileUI.OperationErrorText(route.styleConflict and "style-conflict" or "stale"))
                return
            end
            local restored = themes.RestoreDraftStyle(state.theme)
            if not restored then PrintMsg(L("Could not apply the HUD layout.")) end
            if syncOwner() then return end
            restoreRouting(state.routing)
            themes.RefreshUI()
            return restored
        end
        function route:RestoreStyle(state)
            if not state or not (context.frame:IsVisible() or model.canvasActive) or syncOwner() then return end
            local restored = restoreStyle(state)
            refresh()
            return restored
        end
        function route:CaptureStyle(onlyPinned)
            if onlyPinned and not currentStyle() then return end
            syncOwner()
            return snapshot()
        end
        function route:RecordStyle(before, manualEdit)
            if syncOwner() then return end
            -- Repainting a typography edit temporarily unpins the old theme.
            -- Preserve the switches the user set on top of it.
            if manualEdit then
                for _, key in ipairs(model.routingKeys) do
                    if themes.allowlist[key] then routing[key] = before.routing[key] end
                end
            end
            -- A color picked against one theme may already be supplied by
            -- the next palette. Keep Undo's snapshot immutable.
            for key, choice in pairs(colors) do
                local base = runtime.getColor(key)
                if choice.r == base.r and choice.g == base.g and choice.b == base.b then
                    if colors == before.colors then colors = addon.profileRuntime.ShallowCopy(colors) end
                    colors[key] = nil
                end
            end
            if currentStyle() then self.styleConflict = nil end
            if not sliderGesture or sliderGesture.kind ~= "style" then remember(before) end
            blocks = nil
            refresh()
        end

        function route:PendingPosition(panel, settings)
            if owner and rawequal(owner, settings) then return moves[panel] end
        end
        -- A draft drag temporarily replaces the live top anchor. Keep the
        -- original projection through repeated moves, Undo and Redo.
        local originalPins = {}
        local function beginMove(panel, previous)
            if not previous then originalPins[panel] = panel.topPin end
            panel.topPin = nil
        end
        local function restoreMoves(target)
            local previous = moves
            moves = target
            for _, panel in ipairs({ mainPanel, defensivePanel }) do
                if previous[panel] ~= target[panel] then
                    if target[panel] then beginMove(panel, previous[panel]) else panel.topPin = originalPins[panel] end
                    panel:RestoreEditorPosition(target[panel])
                end
            end
        end
        local function samePosition(fields, previous)
            for key, value in pairs(fields) do
                local expected = previous and previous[key] or GetDB(key)
                if value ~= expected then return false end
            end
            return true
        end
        function route:MovePanel(panel, settings)
            if not (model.canvasActive or context.frame:IsVisible()) then return false end
            syncOwner()
            if not rawequal(settings, owner) then panel:RestoreEditorPosition(); return true end
            local fields, previous = {}, moves[panel]
            if not panel:SaveDrop(fields, previous) then return true end
            -- Snapping back to the same anchor must not consume Undo or clear
            -- Redo. A live top pin can project different coordinates, however.
            if not panel.topPin and samePosition(fields, previous) then return true end
            local before = snapshot()
            beginMove(panel, previous)
            moves = addon.profileRuntime.ShallowCopy(moves)
            if previous and not originalPins[panel] and samePosition(fields) then
                moves[panel] = nil
            else
                moves[panel] = fields
            end
            remember(before)
            refresh()
            return true
        end

        local function accountKey(key)
            return key == "focusKey" or addon.dbRuntime.accountSettingKeys[key]
        end
        function route:ProjectColors(settings, deferMarker)
            for _, key in ipairs({ "useAutoColorDurability", "matchValueColorToStat" }) do
                if routing[key] ~= committed[key] then
                    settings[key] = routing[key]
                    if not deferMarker then settings.appearancePresetID = "custom" end
                end
            end
            if next(colors) then
                local previous = settings.colors
                settings.colors = addon.dbRuntime.IsCleanTable(previous) and addon.profileRuntime.ShallowCopy(previous) or {}
                for key, rgb in pairs(colors) do settings.colors[key] = rgb end
                if not deferMarker then settings.appearancePresetID = "custom" end
            end
        end
        local function writeSettings(settings, account, deferMarker)
            for _, key in ipairs(model.routingKeys) do
                if routing[key] ~= committed[key] or (pinRoleDefaults and addon.hudPresets.allowlist[key]) then
                    local db = accountKey(key) and account or settings
                    db[key] = routing[key]
                    if key == "focusKey" and routing[key] == "" then db[key] = nil end
                end
            end
            for _, fields in pairs(moves) do
                for field, value in pairs(fields) do settings[field] = value end
            end
            if textEdits.font then settings.font, settings.fontBeforeAutoSwitch = textEdits.font, nil end
            if textEdits.forceLocale then account.forceLocale = textEdits.forceLocale end
            route:ProjectColors(settings, deferMarker)
        end

        -- A theme uses the existing profile transaction. Contribute all edits
        -- to its detached candidate so there is only one commit or rollback.
        function route:WriteTo(transaction, settings, originalSettings, visiblePins)
            if not owner then return true end
            if self.styleConflict or not rawequal(owner, originalSettings)
                or activation ~= addon.profileRuntime.activationCount then return false end
            local encoded = encode()
            if not model.DecodePanels(encoded) then return false end
            if encoded ~= baseline then settings.hudLayout = encoded ~= "" and encoded or nil end
            transaction.account = addon.profileRuntime.ShallowCopy(transaction.account)
            writeSettings(settings, transaction.account)
            if routing.scale ~= committed.scale then
                local ratio = committed.scale / routing.scale
                -- Restoring the previous theme can create a top pin after the
                -- user dropped the HUD. Use only pins visible at Apply.
                visiblePins = visiblePins or addon.profileOps.CaptureTopPins()
                transaction.topPins = {}
                for _, panel in ipairs(addon.profileRuntime.positionPanels) do
                    panel:ScaleStoredAxis("x", settings, ratio)
                    transaction.topPins[panel] = panel:ScaleStoredAxis("y", settings, ratio, visiblePins[panel])
                end
            end
            return true
        end

        function route:IncludeHidden() return includeHidden end
        function route:SetIncludeHidden(value)
            if not addon.dbRuntime.IsCleanType(value, "boolean") or not editor:IsVisible() or board.IsDragging() then
                return false
            end
            if syncOwner() then refresh(); return false end
            includeHidden = value
            refresh()
            return true
        end
        function route:CustomName(id)
            -- Stats can reopen before My HUD has initialized a new draft.
            local layout = owner and layouts[1] or cached.hudLayout
            return layout and layout.names and layout.names[id]
        end
        function route:Color(key) return colors[key] or runtime.getColor(key) end
        function route:Format(id)
            return layouts[1].formats and layouts[1].formats[id]
        end
        function route:Visual(id)
            return layouts[1].visuals and layouts[1].visuals[id]
        end
        function route:Goal(id)
            return layouts[1].goals and layouts[1].goals[id]
        end
        function route:Style(id)
            return layouts[1].styles and layouts[1].styles[id]
        end
        function route:Rule(id)
            return layouts[1].rules and layouts[1].rules[id]
        end
        function route:Selected()
            if selectedCell then return selectedCell.id, selectedCell.panel, selectedCell.key end
        end
        function route:SelectedIDs()
            local ids = {}
            if selectedCell then
                for _, row in ipairs(visibleRows[selectedCell.panel] or {}) do
                    if selectedCell.ids[row.id] then ids[#ids + 1] = row.id end
                end
            end
            return ids
        end
        function route:StyleSubject()
            local id = self:Selected()
            if id ~= "showRepairCost" then return id end
            -- Coin strings have no numeric style. In a mixed selection the
            -- remaining rows must still work when Repair was selected last.
            for _, stat in ipairs(self:SelectedIDs()) do
                if stat ~= id then return stat end
            end
        end
        function route:HideSelection()
            local disabled = {}
            for _, id in ipairs(self:SelectedIDs()) do disabled[id] = false end
            if not next(disabled) then return false end
            return self:SetMany(disabled)
        end
        function route:FlowRows()
            return visibleRows[1] or {}, layouts[1], routing, spacingGesture()
        end
        function route:AssignedSide(id)
            for side, layout in ipairs(layouts) do
                if layout.assigned and layout.assigned[id] then return side == 2 end
            end
            return routing[categories[id]] == true
        end
        function route:CategoryState(key)
            local side
            for _, id in ipairs(members[key] or {}) do
                if self:Get(id) == true then
                    local current = self:AssignedSide(id)
                    if side ~= nil and side ~= current then return "mixed" end
                    side = current
                end
            end
            if side ~= nil then return side end
            return self:Get(key)
        end
        local function setValue(key, value)
            if key == "displayMode" and routing.displayMode == "split" then
                keepSide = keepSide or model.PanelsDiffer(layouts[1], layouts[2])
            end
            routing[key] = value
            if key == "displayMode" then
                if value == "split" and not keepSide then
                    local _, side = model.DecodePanels(model.Encode(layouts[1]))
                    layouts[2] = side
                end
            elseif key:match("^split") and key ~= "splitSectionHeaders" then
                for _, layout in ipairs(layouts) do
                    for id in pairs(layout.assigned or {}) do
                        if categories[id] == key then layout.assigned[id] = nil end
                    end
                end
            end
        end

        local function wheel(frame)
            frame:EnableMouseWheel(true)
            frame:SetScript("OnMouseWheel", function(_, delta)
                if model.canvasActive or not outer:IsVisible() then return end
                route:CloseStyles()
                local handler = outer:GetScript("OnMouseWheel")
                if handler then
                    handler(outer, delta)
                else
                    local limit = outer:GetVerticalScrollRange()
                    outer:SetVerticalScroll(math.max(0, math.min(limit, outer:GetVerticalScroll() - delta * 40)))
                end
            end)
        end

        route.AttachWheel = wheel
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

        local function measure(panel, rows, previewLayout)
            local surface = measurements[panel]
            if not surface then
                surface = model.NewGridMeasurement(editor, "StatsProLayoutMeasure" .. panel)
                measurements[panel] = surface
            end
            model.StyleMeasurement(surface, panel == 2 and defensivePanel or mainPanel)
            local layout = previewLayout or layouts[panel]
            if model.IsFlow(routing.displayMode) and (next(layout.cells) or layout.widths
                or layout.labelOffset ~= 0 or layout.ratingOffset ~= 0 or layout.valueOffset ~= 0) then
                layout = addon.profileRuntime.ShallowCopy(layout)
                layout.cells, layout.widths = {}, nil
                layout.labelOffset, layout.ratingOffset, layout.valueOffset = 0, 0, 0
            end
            surface.previewLayout = layout
            surface.editGeometry, surface.editPositions = nil, nil
            local labelStyle = NormalizeLabelStyle(cached.labelStyle)
            local sectionStyle = model.ShowSections(routing.displayMode, routing, labelStyle) and labelStyle or nil
            local bucket = NewRenderBucket()
            -- The board remains a readable list even if a HUD row only
            -- contains an icon or a number. The live preview shows its style.
            bucket.cellLayout = true
            model.BuildBucket(rows, sectionStyle, bucket)
            RenderBucket(surface, bucket)
            surface.frame:Hide()
            return surface.editGeometry, surface.editPositions or {}
        end

        local function beginEdit(discard)
            local initialized = owner ~= nil
            if syncOwner() and initialized then refresh(); return false end
            finishSlider()
            return writable(discard)
        end

        function route:EditText(key, value)
            if not addon.dbRuntime.IsCleanType(value, "string") or not beginEdit() then return false end
            local saved
            if key == "font" and addon.sharedFonts.IsReference(value) then
                saved = addon.fontRuntime.savedPreference(owner)
            elseif key == "forceLocale" and addon.NormalizeForceLocale(value) == value then
                saved = addon.NormalizeForceLocale(addon.dbRuntime.GetAccount().forceLocale)
            else
                return false
            end
            if value == (textEdits[key] or saved) then return true end
            local before = snapshot()
            textEdits = addon.profileRuntime.ShallowCopy(textEdits)
            textEdits[key] = value ~= saved and value or nil
            remember(before)
            refresh()
            return true
        end
        local function setSelection(panel, id, key, ids, anchor)
            activePanel = panel
            selectedCell = { panel = panel, id = id, key = key, ids = ids or { [id] = true }, anchor = anchor or id }
        end

        local function held(fn)
            if not fn then return false end
            local down = fn()
            return not issecretvalue(down) and down == true
        end

        local function selectCell(panel, id, key)
            if not beginEdit() then return false end
            local shift, control = held(IsShiftKeyDown), held(IsControlKeyDown)
            local previous = selectedCell and selectedCell.panel == panel and selectedCell
            if shift and previous then
                local ids, start, stop = {}, nil, nil
                for i, row in ipairs(visibleRows[panel]) do
                    if row.id == previous.anchor then start = i end
                    if row.id == id then stop = i end
                end
                if not start or not stop then return false end
                for i = math.min(start, stop), math.max(start, stop) do ids[visibleRows[panel][i].id] = true end
                setSelection(panel, id, key, ids, previous.anchor)
            elseif control and previous then
                local ids = previous.ids
                if ids[id] then
                    ids[id] = nil
                    selectedCell = nil
                    for _, row in ipairs(visibleRows[panel]) do
                        if ids[row.id] then setSelection(panel, row.id, key, ids); break end
                    end
                else
                    ids[id] = true
                    setSelection(panel, id, key, ids)
                end
            else
                setSelection(panel, id, key)
            end
            refresh()
            return not shift and not control
        end

        function route:RevealRule(id)
            if not editor:IsVisible() or not beginEdit() or not self:Rule(id) then return false end
            local panel = self:Get("displayMode") == "split" and self:AssignedSide(id) and 2 or 1
            local found = false
            for _, row in ipairs(visibleRows[panel]) do
                if row.id == id then found = true; break end
            end
            if not found then includeHidden = true end
            setSelection(panel, id, "l")
            refresh()
            return self:Selected() == id
        end

        function route:RenameSelected(anchor)
            if not selectedCell or board.IsDragging() or not beginEdit() or #self:SelectedIDs() ~= 1 then return end
            board.Rename(selectedCell.panel, selectedCell.id, anchor)
        end
        function route:CatalogTarget(elapsed, id)
            if not writable() or board.IsDragging() then
                board.ClearCatalogTarget()
                if route.cancelCatalogDrag then route.cancelCatalogDrag() end
                return
            end
            return board.CatalogTarget(elapsed, id)
        end
        function route:ClearCatalogTarget() board.ClearCatalogTarget() end

        local function paintColor(key, choice)
            local function same(c) return c.r == choice.r and c.g == choice.g and c.b == choice.b end
            if same(route:Color(key)) then return end
            colors = addon.profileRuntime.ShallowCopy(colors)
            colors[key] = not same(runtime.getColor(key)) and { r = choice.r, g = choice.g, b = choice.b } or nil
        end

        function route:SetSwatch(key, choice)
            if not addon.dbRuntime.IsCleanType(key, "string") or not cached.colorStrings[key]
                or not addon.dbRuntime.IsCleanTable(choice) or board.IsDragging() or not beginEdit()
                or not addon.dbRuntime.GetWritableSettings(false, "colors") then return false end
            for _, field in ipairs({ "r", "g", "b" }) do
                local c = rawget(choice, field)
                if not SAFE_NUM.IsCleanFiniteNumber(c) or c < 0 or c > 1 then return false end
            end
            local before = snapshot()
            paintColor(key, choice)
            remember(before)
            refresh()
            return true
        end
        function route:SetColor(id, choice)
            if not addon.dbRuntime.IsCleanType(id, "string") or id ~= self:Selected() then return false end
            return self:SetSwatch(model.statColors[id], choice)
        end

        local function setRowOption(field, id, value)
            local list = layouts[1][field] or {}
            list[id] = value
            layouts[1][field] = next(list) and list or nil
        end

        local function setOption(id, value, field, accepts)
            if not addon.dbRuntime.IsCleanType(id, "string") or not model.ids[id] or issecretvalue(value)
                or (value ~= nil and (type(value) ~= "string" or not accepts(value, id))) then return false end
            if board.IsDragging() or not beginEdit() or not addon.dbRuntime.GetWritableSettings(false, "hudLayout") then return false end
            local existing = layouts[1][field]
            if (existing and existing[id]) == value then return true end
            local before = snapshot()
            setRowOption(field, id, value)
            if not acceptLayoutEdit(before) then restoreLayout(before); return false end
            refresh()
            return true
        end

        function route:SetRule(id, value) return setOption(id, value, "rules", model.ValidRule) end
        function route:SetFormat(id, value) return setOption(id, value, "formats", model.ValidFormat) end

        function route:HasBrush() return brush ~= nil end
        function route:CopyStyle()
            if board.IsDragging() or not beginEdit() or #self:SelectedIDs() ~= 1 then return false end
            local id = self:Selected()
            if not model.ValidVisual("bar", id) then return false end
            local key = model.statColors[id]
            brush = { visual = self:Visual(id), goal = self:Goal(id), color = key and self:Color(key), style = self:Style(id),
                rated = model.IsRated(id), format = self:Format(id) }
            return true
        end

        -- One transaction for a multi-selection, including color keys shared
        -- by several related stats. Never copy labels, placement or visibility.
        local function decorate(id, action, code, target)
            if not id or board.IsDragging() or not beginEdit() or route:StyleSubject() ~= id
                or not addon.dbRuntime.GetWritableSettings(false, "hudLayout") then return false end
            local copied = action == "paste" and brush
            if action == "paste" then
                if not copied or (copied.color and not addon.dbRuntime.GetWritableSettings(false, "colors")) then return false end
                code, target = copied.visual, copied.goal
            end
            if issecretvalue(code) or issecretvalue(target) then return false end
            if action == "visual" or action == "paste" then
                if code ~= nil and not model.ValidVisual(code, id) then return false end
                if target ~= nil and (not model.ValidGoal(target, id)
                    or (code ~= "goal" and code ~= "bar" and code ~= "ring")) then return false end
                if code == "goal" and target == nil then return false end
            end
            local before = snapshot()
            -- Derive the new value once from the row represented by the menu.
            -- Cycling each row separately would keep a mixed selection out of sync.
            local look = action == "scale" or action == "border" or action == "opacity"
            local nextValue
            if look then
                local shown = route:Style(id) or { scale = 100 }
                if action == "scale" then
                    nextValue = shown.scale == 80 and 100 or shown.scale == 100 and 125 or 80
                elseif action == "border" then
                    nextValue = not shown.border or nil
                elseif not shown.opacity or shown.opacity < 100 then
                    nextValue = shown.opacity and shown.opacity + 25 or 0
                end
            end
            for _, stat in ipairs(route:SelectedIDs()) do
                if action == "align" then
                    layouts[selectedCell.panel].cells[stat] = nil
                elseif stat ~= "showRepairCost" then
                    if look then
                        local spec = addon.profileRuntime.ShallowCopy(route:Style(stat) or { scale = 100 })
                        spec[action] = nextValue
                        setRowOption("styles", stat, model.StyleCode(spec) ~= "200" and spec or nil)
                    else
                        setRowOption("visuals", stat, code)
                        setRowOption("goals", stat, target)
                    end
                    if copied then
                        setRowOption("styles", stat, copied.style)
                        if copied.rated and model.IsRated(stat) then setRowOption("formats", stat, copied.format) end
                        if copied.color and model.statColors[stat] then paintColor(model.statColors[stat], copied.color) end
                    end
                end
            end
            if not acceptLayoutEdit(before) then
                restoreLayout(before)
                colors = before.colors
                PrintMsg(L("Could not apply the HUD layout."))
                return false
            end
            refresh()
            return true
        end
        function route:PasteStyle() return decorate(self:StyleSubject(), "paste") end
        function route:AlignRows() return decorate(self:StyleSubject(), "align") end
        function route:SetVisual(id, code, target)
            if not addon.dbRuntime.IsCleanType(id, "string") then return false end
            return decorate(id, "visual", code, target)
        end
        function route:CycleLook(field)
            if not addon.dbRuntime.IsCleanType(field, "string")
                or (field ~= "opacity" and field ~= "scale" and field ~= "border") then return false end
            return decorate(self:StyleSubject(), field)
        end

        local function rename(id, raw)
            if not beginEdit() or not model.ids[id] or not addon.dbRuntime.IsCleanType(raw, "string") then return false end
            local name
            if #raw <= model.maxNameLength * 4 and raw:match("^ *$") then
                name = nil
            else
                name = #raw <= model.maxNameLength * 4 and addon.profileOps.NormalizeNewName(raw, model.maxNameLength) or nil
                if not name then PrintMsg(L("Enter a valid stat name.")); return false end
            end
            local main = layouts[1]
            local previous = main.names and main.names[id]
            if previous == name then return true end
            local before = snapshot()
            setRowOption("names", id, name)
            if not acceptLayoutEdit(before) then
                setRowOption("names", id, previous)
                PrintMsg(L("Could not apply the HUD layout."))
                return false
            end
            refresh()
            return true
        end

        local function assignSide(id, side)
            for _, layout in ipairs(layouts) do
                if layout.assigned then layout.assigned[id] = nil end
            end
            if (routing[categories[id]] == true) ~= (side == 2) then
                local target = layouts[side]
                target.assigned = target.assigned or {}
                target.assigned[id] = true
            end
        end

        local function moveRow(sourcePanel, targetPanel, id, targetID, after, selected)
            if not beginEdit() then return end
            local grouped = model.GroupsRows(routing.displayMode, routing)
            local before = snapshot()
            local incoming = sourcePanel ~= targetPanel and visibleRows[sourcePanel] or nil
            if incoming and routing.displayMode ~= "split" then return end
            local plan = model.MoveRow(layouts[targetPanel], visibleRows[targetPanel], id, targetID,
                after, grouped, selected, incoming)
            if not plan then return end
            if incoming then
                for moved in pairs(plan.moved) do assignSide(moved, targetPanel) end
            end
            if not acceptLayoutEdit(before) then restoreLayout(before); refresh(); return end
            setSelection(targetPanel, id, "l", selected)
            refresh()
            return true
        end

        local function editSettings(settings, id, panel, targetID, after)
            if not addon.dbRuntime.IsCleanTable(settings) or board.IsDragging() or not beginEdit() then return false end
            if not rawequal(addon.dbRuntime.GetWritableSettings(false, "hudLayout"), owner) then return false end
            for key, value in pairs(settings) do
                if not addon.dbRuntime.IsCleanType(key, "string") or not known[key] or issecretvalue(value)
                    or type(value) ~= type(committed[key])
                    or (key == "targetSnapshot" and not addon.archonTargets.snapshotTexts[value])
                    or (key == "displayMode" and addon.NormalizeDisplayMode(value) ~= value)
                    or (key == "labelStyle" and NormalizeLabelStyle(value) ~= value)
                    or (key == "focusKey" and value ~= "" and value ~= "ALT" and value ~= "SHIFT" and value ~= "CTRL")
                    or (type(value) == "number" and not SAFE_NUM.IsCleanFiniteNumber(value)) then return false end
            end
            if panel and (not layouts[panel] or (panel == 2 and routing.displayMode ~= "split")) then return false end
            local before = snapshot()
            for key, value in pairs(settings) do
                if key == "scale" or key == "updateInterval" then value = runtime.NormalizeNumberSetting(key, value) end
                if routing[key] ~= value or (key:match("^split") and key ~= "splitSectionHeaders") then
                    setValue(key, value)
                end
            end
            if id and panel then
                if routing.displayMode == "split" then assignSide(id, panel) end
                -- A hidden stat can be positioned without reading its value.
                local incoming = { { id = id, block = { sectionKey = model.sectionsByID[id] } } }
                model.MoveRow(layouts[panel], visibleRows[panel], id, targetID, after,
                    model.GroupsRows(routing.displayMode, routing), nil, incoming)
            end
            if not acceptLayoutEdit(before) then
                restoreLayout(before)
                restoreRouting(before.routing)
                refresh()
                return false
            end
            if routing.displayMode ~= before.routing.displayMode then activePanel, selectedCell = 1, nil end
            if id and panel then setSelection(panel, id, "l") end
            refresh()
            return true
        end

        function route:Set(key, value)
            if not addon.dbRuntime.IsCleanType(key, "string") or issecretvalue(value) or value == nil then return false end
            if sliderGesture and sliderGesture.kind == "setting" and sliderGesture.key == key then
                if not writable() or board.IsDragging() or syncOwner() or not SAFE_NUM.IsCleanFiniteNumber(value) then return false end
                routing[key] = runtime.NormalizeNumberSetting(key, value)
                refresh()
                return true
            end
            return editSettings({ [key] = value })
        end
        -- Each control tracks the physical press until release, even if a
        -- profile switch, Hide or combat has already ended its logical edit.
        -- Programmatic refreshes outside a press still use the normal path.
        function route:BindSlider(slider, key, kind)
            local pressed, secondary = false, false
            local bind = kind == "spacing" and slider.SetScript or slider.HookScript
            bind(slider, "OnMouseDown", function(_, button)
                secondary = button == "RightButton"
                if secondary then return end
                pressed = true
                if board.IsDragging() or not slider:IsVisible() or not beginEdit() then return end
                sliderGesture = { control = slider, key = key, kind = kind, before = snapshot() }
            end)
            local function stop()
                if not sliderGesture or sliderGesture.control ~= slider or syncOwner() then return false end
                finishSlider()
                return true
            end
            local function interrupt()
                -- A hidden control may never see a mouse-up. Expose Undo
                -- immediately, but still reject late values from this press.
                if stop() then refresh() end
            end
            bind(slider, "OnMouseUp", function(_, button)
                if button == "RightButton" then secondary = false; return end
                if not pressed then return end
                pressed = false
                stop()
                -- Combat can end the edit before release. Refresh the history
                -- controls even when the last value has already been accepted.
                refresh()
            end)
            slider:HookScript("OnHide", function() secondary = false; interrupt() end)
            return function()
                if secondary then return true end
                if not pressed then return false end
                if not sliderGesture or sliderGesture.control ~= slider then return true end
                if not slider:IsVisible() or not writable() or board.IsDragging()
                    or (kind ~= "style" and not self.active()) then
                    interrupt()
                    return true
                end
                return syncOwner()
            end
        end
        -- A pinned role starts in Quick Setup. When the player customizes it,
        -- hand its *exact* choices to the shared draft without writing a profile.
        function route:AdoptSetup()
            local hud, presets = addon.hudPresets, addon.presetRuntime
            if not hud.EndTryOn() then return false end
            local session = hud.session
            if not session then return true end
            if not context.frame:IsVisible() or hud.CombatIsBlocked() or self.publishing then return false end
            if not presets.SessionIsCurrent(hud, session) then
                hud.CancelPreview(true)
                PrintMsg(addon.profileUI.OperationErrorText("stale"))
                return false
            end
            local themeID = session.choices and session.choices.theme
            local theme
            if themeID then
                -- Retain the pinned palette, including the class color resolved
                -- at selection time, and narrow its transaction to style fields.
                theme = {
                    presetID = themeID, scope = { allowlist = themes.allowlist, markerKey = themes.markerKey },
                    baseline = presets.CapturePayload(themes, session.baseline),
                    candidate = presets.CapturePayload(themes, session.candidate),
                    expected = session.expected, profileID = session.profileID, baselineMarker = session.baselineMarker,
                }
                if not theme.baseline or not theme.candidate then return false end
            end
            if not hud.CancelPreview(true) then return false end
            syncOwner()
            if not rawequal(owner, session.expected.settingsRef) or not presets.SessionIsCurrent(hud, session) then
                PrintMsg(addon.profileUI.OperationErrorText("stale"))
                return false
            end
            local before = snapshot()
            if theme then
                themes.session = theme
                if not presets.ApplyRuntimeSafe(themes) then
                    themes.session = nil
                    hud.session = session
                    if not presets.ApplyRuntimeSafe(hud) then hud.ForceCancelPreview() end
                    hud.RefreshUI()
                    PrintMsg(addon.profileUI.OperationErrorText("preview-failed"))
                    return false
                end
                syncOwner()
                self.styleConflict = nil
                themes.RefreshUI()
            end
            for key in pairs(hud.allowlist) do
                if known[key] and session.candidate[key] ~= nil then
                    -- A direct role selection writes even inherited values. Otherwise
                    -- a shared legacy profile could change primary stat on another class.
                    -- Collections intentionally apply only their selected changes.
                    if not session.choices and not addon.dbRuntime.IsCleanType(owner[key], type(session.candidate[key])) then
                        pinRoleDefaults = true
                    end
                    -- A preset changes category defaults, not user exceptions.
                    if key == "displayMode" and routing[key] ~= session.candidate[key] then
                        setValue(key, session.candidate[key])
                    else
                        routing[key] = session.candidate[key]
                    end
                end
            end
            activePanel, selectedCell, blocks = 1, nil, nil
            remember(before)
            addon.profileRuntime.RefreshConfigControls()
            refresh()
            return true
        end

        function route:SetMany(settings)
            return editSettings(settings)
        end
        function route:InsertStat(id, settings, panel, targetID, after)
            self:ClearCatalogTarget()
            if not model.ids[id] then return false end
            if targetID then
                local found = false
                for _, row in ipairs(visibleRows[panel] or {}) do
                    if row.id == targetID then found = true; break end
                end
                if not found then return false end
            end
            local inserted = editSettings(settings, id, panel, targetID, after)
            if inserted and panel and not selectedCell and not includeHidden then
                -- A zero or unavailable stat may already be enabled. Reveal its
                -- drop location without changing the saved Hide Zero setting.
                includeHidden = true
                setSelection(panel, id, "l")
                refresh()
            end
            return inserted
        end

        local function moveCell(panel, id, key, dx, destination, preview)
            if not preview and not beginEdit() then return false end
            local layout = layouts[panel]
            local function measureDraft(candidate)
                return WithDraft(routing, function() return measure(panel, visibleRows[panel], candidate) end)
            end
            local geometry, positions
            if preview then geometry, positions = preview.geometry, preview.positions
            else geometry, positions = measureDraft() end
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
            local copy = addon.profileRuntime.ShallowCopy
            local candidate = copy(layout)
            candidate.cells = copy(layout.cells)
            local offsets = copy(layout.cells[id] or {})
            offsets[key] = (dx ~= 0 or dy ~= 0) and { x = dx, y = dy, grid = true } or nil
            candidate.cells[id] = next(offsets) and offsets or nil
            local nextGeometry, resolved = measureDraft(candidate)
            local placed = resolved[id] and resolved[id][key]
            if not placed or (dx ~= 0 or dy ~= 0) and (placed.dx ~= dx or placed.gridRow ~= target.row) then return false end
            if preview then return dx, nextGeometry, placed end
            local before = snapshot()
            layouts[panel] = candidate
            if not acceptLayoutEdit(before) then layouts[panel] = layout; return false end
            setSelection(panel, id, key)
            refresh()
            return true
        end

        local function action(key, label, parent, x, y, span, callback)
            local button = style.CreateShellButton(parent, "StatsProLayoutEditor" .. key,
                key == "apply" and "primary" or "field")
            button:SetSize(span, 25)
            if parent == context.layoutActions then
                button:SetPoint("BOTTOMLEFT", x, 4)
            else
                button:SetPoint("TOPLEFT", x, y)
            end
            wheel(button)
            button:SetScript("OnClick", function(control)
                if not control:IsVisible() or not style.IsControlEnabled(control)
                    or board.IsDragging() or not beginEdit(key == "cancel") then return end
                if parent == context.layoutActions and route.ClosePalette then
                    route:ClosePalette()
                    route:CloseStyles()
                end
                board.CancelDrag()
                callback()
                refresh()
                if context.refreshStats then context.refreshStats() end
            end)
            if label then PushLocalizedLabel(function() button:SetText(L(label)) end) end
            buttons[key] = button
            return button
        end

        local function setAlignment(side, key, direction)
            local before = snapshot()
            local layout, field = layouts[side], model.alignmentField[key]
            local previous = layout[field]
            layout[field] = direction
            if not acceptLayoutEdit(before) then layout[field] = previous; return end
            if activePanel ~= side then activePanel, selectedCell = side, nil end
            if selectedCell then selectedCell.key = key end
        end
        local alignmentButtons = {}
        for side, suffix in ipairs({ "", "Side" }) do
            local controls = {}
            alignmentButtons[side] = controls
            for group, prefix in ipairs({ "align", "alignValue" }) do
                for index, label in ipairs({ "Left", "Center", "Right" }) do
                    local direction = label:upper()
                    local function column() return group == 1 and "l" or board.NumericColumn(side) end
                    local button = action(prefix .. suffix .. label, nil, editor, 0, 0, 24, function()
                            setAlignment(side, column(), direction)
                        end)
                    drawAlignment(button, direction)
                    style.AttachTooltip(button, function()
                        local key = column()
                        return string.format(L("Align: %s"), L(key == "l" and "Stats" or (key == "r" and "Rating" or "Values"))), L(label)
                    end)
                    controls[#controls + 1] = { button = button, direction = direction, column = column,
                        group = group, index = index }
                end
            end
        end

        local function hasLabelColumn(rows)
            local labelStyle = NormalizeLabelStyle(routing.labelStyle)
            if labelStyle == "hidden" then return false end
            if labelStyle == "full" and model.GroupsRows(routing.displayMode, routing) then return true end
            local visuals = layouts[1].visuals
            if not visuals then return true end
            for _, row in ipairs(rows) do
                if not model.HidesRowLabel(visuals[row.id]) then return true end
            end
            return false
        end

        -- Both columns stay actionable even when a row on the opposite
        -- panel is selected. Omit a strip only if it cannot affect this HUD.
        local function updateAlignment(side, visible)
            local controls = alignmentButtons[side]
            local rows = visibleRows[side]
            local numbersOnly = not hasLabelColumn(rows)
            -- Repair coins are anchored independently of the numeric columns.
            local coinsOnly = #rows == 1 and rows[1].id == "showRepairCost"
            if not visible or #rows == 0 or (numbersOnly and coinsOnly) then
                for _, entry in ipairs(controls) do
                    if entry.button:IsShown() then entry.button:Hide() end
                end
                return
            end
            local panelX, panelWidth, centers = board.AlignmentGeometry(side)
            local labelCenter = centers.l or panelWidth * 0.30
            local valueCenter = centers[board.NumericColumn(side)] or panelWidth * 0.80
            local groupWidth = 76
            local labelX = math.max(0, math.min(panelWidth - 2 * groupWidth - 4, labelCenter - groupWidth / 2))
            local valueX = math.max(numbersOnly and 0 or labelX + groupWidth + 4,
                math.min(panelWidth - groupWidth, valueCenter - groupWidth / 2))
            local y = board.split and -24 or 0
            local function place(button, group, offset, show)
                local x = panelX + (group == 1 and labelX or valueX) + offset
                if button.alignmentX ~= x or button.alignmentY ~= y then
                    button.alignmentX, button.alignmentY = x, y
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", editor, "TOPLEFT", x, y)
                end
                if show then button:Show() else button:Hide() end
            end
            for _, entry in ipairs(controls) do
                local button = entry.button
                local available = (entry.group == 1 and not numbersOnly) or (entry.group == 2 and not coinsOnly)
                place(button, entry.group, (entry.index - 1) * 26, available)
                local alignment = model.ColumnAlignment(layouts[side], entry.column())
                local on = alignment == entry.direction
                if markChoice(button, on) then
                    for _, line in ipairs(button.layoutIcon) do line:SetHeight(on and 2 or 1) end
                end
            end
        end

        local stripLabels = {
            enUS = { "Max width: %s", "Max height: %s", "Auto",
                "Width sets where stats wrap. Tight limits shrink the text. Slide all the way left for Auto." },
            deDE = { "Max. Breite: %s", "Max. Höhe: %s", "Auto",
                "Die Breite bestimmt den Umbruch. Enge Grenzen verkleinern die Schrift. Ganz links steht der Regler auf Auto." },
            esES = { "Ancho máx.: %s", "Alto máx.: %s", "Auto",
                "El ancho determina los saltos de línea. Los límites pequeños reducen el texto. Desliza hasta la izquierda para usar Auto." },
            frFR = { "Largeur max. : %s", "Hauteur max. : %s", "Auto",
                "La largeur détermine les retours à la ligne. Des limites trop basses réduisent le texte. Glissez tout à gauche pour revenir en mode Auto." },
            itIT = { "Larghezza max: %s", "Altezza max: %s", "Auto",
                "La larghezza determina quando andare a capo. Limiti troppo bassi rimpiccioliscono il testo. Sposta tutto a sinistra per tornare su Auto." },
            ruRU = { "Макс. ширина: %s", "Макс. высота: %s", "Авто",
                "Ширина задаёт перенос строк. Если места мало, текст станет мельче. Сдвинь ползунок до упора влево, чтобы вернуть «Авто»." },
            ptBR = { "Largura máx.: %s", "Altura máx.: %s", "Auto",
                "A largura determina a quebra de linha. Limites baixos reduzem o texto. Arraste tudo para a esquerda para voltar ao modo automático." },
            koKR = { "최대 너비: %s", "최대 높이: %s", "자동",
                "너비에 따라 줄이 바뀝니다. 공간이 부족하면 글자가 작아집니다. 맨 왼쪽으로 밀면 자동으로 돌아갑니다." },
            zhCN = { "最大宽度：%s", "最大高度：%s", "自动",
                "宽度决定换行位置。空间不足时文字会缩小。拖到最左侧可恢复自动设置。" },
            zhTW = { "最大寬度：%s", "最大高度：%s", "自動",
                "寬度決定換行位置。空間不足時文字會縮小。拖到最左側可恢復自動設定。" },
        }
        stripLabels.esMX = stripLabels.esES
        context.stripLabels = stripLabels
        local function sizeLabel(side, key)
            if key == "scale" then return L("Scale:") .. " " .. math.floor(routing.scale * 100 + .5) .. "%" end
            local value = layouts[side][key]
            if key == "rowGap" or key == "columnGap" then
                return string.format(L(key == "rowGap" and "Row gap: %d" or "Column gap: %d"), value)
            end
            local text = stripLabels[cached.activeLabelsLocale] or stripLabels.enUS
            return string.format(key == "horizontalWidth" and text[1] or text[2], value == 0 and text[3] or value)
        end
        local spacingStep = 45 + spacingPad
        local spacingRanges = {}
        ---@param key "rowGap"|"columnGap"|"horizontalWidth"|"horizontalHeight"
        local function spacingControl(key, index, max, minimum)
            spacingRanges[key] = { min = minimum or 0, max = max }
            local span = math.floor((width - 20) / 2)
            local x = index % 2 * (span + 20)
            local label = caption("body", x, 0, span, spacing)
            local slider = CreateFrame("Slider", "StatsProLayoutEditor" .. key, spacing)
            slider:SetPoint("TOPLEFT", spacing, "TOPLEFT", x, -17)
            slider:SetSize(span, 24)
            wheel(slider)
            slider:SetOrientation("HORIZONTAL")
            slider:EnableMouse(true)
            -- Reserve just one stop for Auto, immediately before the smallest usable size.
            local first = minimum and minimum - 1 or 0
            slider:SetMinMaxValues(first, max)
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
            context.actions[key] = slider
            style.RegisterControl(slider, "slider")
            style.HookControl(slider)
            style.RefreshControl(slider)
            local syncing = false
            local function updateCaption()
                label:SetText(sizeLabel(activePanel, key))
            end
            PushLocalizedLabel(updateCaption)
            if minimum then
                style.AttachTooltip(slider, function()
                    local text = stripLabels[cached.activeLabelsLocale] or stripLabels.enUS
                    return label:GetText(), text[4]
                end)
                label:Hide()
                slider:Hide()
                updateCaption()
            end
            sliders[key] = function(rail, horizontal)
                if minimum then
                    if not horizontal then
                        if slider:IsShown() then slider:Hide() label:Hide() end
                        return
                    end
                    if not slider:IsShown() then slider:Show() label:Show() end
                end
                if slider.inRail ~= rail then
                    slider.inRail = rail
                    local size = rail and spacing:GetWidth() or span
                    local left, top = rail and 0 or x, -spacingStep * (rail and index or math.floor(index / 2))
                    label:ClearAllPoints()
                    label:SetPoint("TOPLEFT", left, top)
                    label:SetWidth(size)
                    slider:ClearAllPoints()
                    slider:SetPoint("TOPLEFT", spacing, "TOPLEFT", left, top - 17)
                    slider:SetWidth(size)
                end
                syncing = true
                local value = math.max(first, layouts[activePanel][key])
                if slider:GetValue() ~= value then slider:SetValue(value) end
                updateCaption()
                syncing = false
            end
            local interrupted = route:BindSlider(slider, key, "spacing")
            local function change(_, value)
                if syncing or (minimum and routing.displayMode ~= "horizontal") then return end
                if interrupted() or not writable() or board.IsDragging() or syncOwner() then
                    refresh()
                    return
                end
                if not SAFE_NUM.IsCleanFiniteNumber(value) then return end
                local before = not spacingGesture() and snapshot()
                local layout = layouts[activePanel]
                local previous = layout[key]
                local stop = math.min(max, math.floor(value + 0.5))
                layout[key] = stop <= first and 0 or stop
                if not acceptLayoutEdit(before) then layout[key] = previous end
                refresh()
            end
            slider:SetScript("OnValueChanged", change)
            local initial = model.Default()[key]
            addon.settingsUI.BindDefault(slider, function() change(slider, initial) end,
                function() return layouts[activePanel][key] ~= initial end)
        end
        spacingControl("rowGap", 0, model.maxRowGap)
        spacingControl("columnGap", 1, model.maxColumnGap)
        spacingControl("horizontalWidth", 2, model.maxHorizontalWidth, model.minHorizontalWidth)
        spacingControl("horizontalHeight", 3, model.maxHorizontalHeight, model.minHorizontalHeight)

        local function restoreSnapshot(state)
            if not state then return end
            restoreLayout(state)
            route.styleConflict = state.styleConflict
            pinRoleDefaults = state.pinRoleDefaults
            restoreRouting(state.routing)
            colors = state.colors
            restoreMoves(state.moves)
            restoreText(state.textEdits)
            if currentStyle() ~= state.theme then restoreStyle(state) end
            blocks = nil
        end
        local function travel(key, label, left, step)
            local button = action(key, nil, context.layoutActions, left, -8, 30, function() restoreSnapshot(step()) end)
            button.layoutIcon = style.DrawGlyph(button, key, button, "CENTER", -7, 6)
            style.AttachTooltip(button, function() return L(label) end)
        end
        travel("undo", "Undo", 109, history.Undo)
        travel("redo", "Redo", 144, history.Redo)
        action("reset", "Reset Layout", context.layoutActions, 0, -8, 104, function()
            local expected, generation = owner, activation
            addon.settingsUI.Confirm("What should be reset?",
                "Full layout resets spacing, order, alignment, names and row styles on both panels. Your stats and panel positions stay the same.",
                "Spacing only", "Full layout", function(full)
                    if not buttons.reset:IsVisible() or not style.IsControlEnabled(buttons.reset)
                        or not beginEdit() or not rawequal(expected, owner) or generation ~= activation then return end
                    local before = snapshot()
                    if full then
                        layouts[1], layouts[2], keepSide = model.Default(), model.Default(), false
                        selectedCell = nil
                    else
                        local defaults = model.Default()
                        local layout = layouts[activePanel]
                        layout.rowGap, layout.columnGap = defaults.rowGap, defaults.columnGap
                    end
                    remember(before)
                    refresh()
                    if context.refreshStats then context.refreshStats() end
                end, true)
        end)
        action("cancel", "Discard", context.layoutActions, 254, -8, 86, function()
            if currentStyle() and not themes.CancelPreview(true) then return end
            restoreMoves({})
            layouts[1], layouts[2], keepSide = readLayout(baseline)
            route.styleConflict, route.recovery = nil, nil
            pinRoleDefaults = nil
            restoreRouting(committed)
            restoreText({})
            colors, brush = {}, nil
            selectedCell = nil
            history.Clear()
        end)
        action("apply", "Apply", context.layoutActions, 345, -8, 105, function()
            if not addon.hudPresets.BeforeManualEdit("displayMode") or syncOwner() then return end
            if route.styleConflict then
                PrintMsg(addon.profileUI.OperationErrorText("style-conflict"))
                return
            end
            if currentStyle() then
                local ok, reason = themes.ApplyPreview()
                if not ok then PrintMsg(addon.profileUI.OperationErrorText(reason)) end
                return
            end
            local db = addon.dbRuntime.GetWritableSettings(true, "hudLayout")
            if not rawequal(db, owner) or not db then return end
            local encoded = encode()
            local validated, side, independent = model.DecodePanels(encoded)
            local geometryChanged = encoded ~= baseline
            if (not geometryChanged and not routingChanged()) or not validated then return end
            -- Check a detached copy first. A rejected edit must leave the
            -- draft open without briefly activating an oversized profile.
            local function fits(candidate)
                local transaction = { account = addon.dbRuntime.GetAccount() }
                if not route:WriteTo(transaction, candidate, db) then return false end
                return addon.dbRuntime.CanStoreEdits(transaction.account, candidate, true)
            end
            local ok, allowed = pcall(fits, addon.profileRuntime.ShallowCopy(db))
            if not ok then PrintMsg(L("Could not apply the HUD layout.")) end
            if not ok or not allowed then return end
            local previous, oldBaseline = db.hudLayout, baseline
            local previousColors, previousMarker = db.colors, db.appearancePresetID
            local oldFont, oldAuto = db.font, db.fontBeforeAutoSwitch
            local colorChanged = routing.useAutoColorDurability ~= committed.useAutoColorDurability or routing.matchValueColorToStat ~= committed.matchValueColorToStat or next(colors) ~= nil
            local previousRouting, oldCommitted = {}, committed
            local positionsBefore = addon.profileOps.CapturePositionFields(db)
            local zoomRatio = committed.scale ~= routing.scale and committed.scale / routing.scale
            local mainOrigin = pinContentOrigin(geometryChanged, 1) and mainPanel:CaptureLayoutOrigin()
            local sideOrigin = pinContentOrigin(geometryChanged, 2) and defensivePanel:CaptureLayoutOrigin()
            local account = addon.dbRuntime.GetAccount()
            local oldLanguage = account.forceLocale
            for _, key in ipairs(model.routingKeys) do
                previousRouting[key] = rawget(accountKey(key) and account or db, key)
            end
            local applied, reanchored = pcall(function()
                writeSettings(db, account, true)
                if geometryChanged then db.hudLayout = encoded ~= "" and encoded or nil end
                committed = copyRouting()
                baseline = encoded
                ApplyDraftSettings()
                if not addon:RunUpdateStatsSafe() then return false end
                mainPanel:PreserveLayoutOrigin(mainOrigin, db, zoomRatio)
                defensivePanel:PreserveLayoutOrigin(sideOrigin, db, zoomRatio)
                -- A sparse profile can acquire missing coordinates only
                -- after measuring the new panel. Include them in rollback.
                if (zoomRatio or mainOrigin or sideOrigin) then
                    for _, key in ipairs(addon.profileOps.positionKeys) do
                        if not positionsBefore[key].present and db[key] ~= nil then
                            local candidate = addon.profileRuntime.ShallowCopy(db)
                            if colorChanged then candidate.appearancePresetID = "custom" end
                            if not addon.dbRuntime.CanStoreEdits(nil, candidate, true) then return false end
                            break
                        end
                    end
                end
                addon.panelEditRuntime.Refresh()
                return true
            end)
            if not applied or not reanchored then
                db.hudLayout, baseline, db.colors = previous, oldBaseline, previousColors
                db.appearancePresetID = previousMarker
                db.font, db.fontBeforeAutoSwitch, account.forceLocale = oldFont, oldAuto, oldLanguage
                for _, key in ipairs(model.routingKeys) do
                    local store = accountKey(key) and account or db
                    store[key] = previousRouting[key]
                end
                addon.profileOps.RestorePositionFields(db, positionsBefore)
                if mainOrigin or zoomRatio then mainPanel:RestoreEditorPosition(moves[mainPanel]) end
                if sideOrigin or zoomRatio then defensivePanel:RestoreEditorPosition(moves[defensivePanel]) end
                if pcall(ApplyDraftSettings) then
                    for _, key in ipairs(model.routingKeys) do committed[key] = cached[key] end
                    pcall(addon.RunUpdateStatsSafe, addon)
                    pcall(addon.panelEditRuntime.Refresh)
                else
                    -- A partial cache refresh is not a new edit. Keep the saved
                    -- routing baseline so syncOwner cannot discard the draft.
                    committed = oldCommitted
                    for _, key in ipairs(model.routingKeys) do cached[key] = committed[key] end
                end
                PrintMsg(L("Could not apply the HUD layout."))
            else
                keepSide, pinRoleDefaults = independent, nil
                colors, moves, textEdits = {}, {}, {}
                if not keepSide then layouts[2] = side end
                board.CancelDrag()
                history.Clear()
                if colorChanged then addon.appearancePresets.MarkCustom(db) end
                addon.profileRuntime.RefreshConfigControls()
                addon.hudPresets.RefreshUI()
                board.ConfirmSelection()
            end
        end)

        local function selectPanel(panel)
            if not beginEdit() then return end
            activePanel, selectedCell = panel, nil
            refresh()
        end
        -- Add editor-only placeholders after their siblings. Never change live
        -- blocks, secret display text or last-clean hide-zero decisions.
        local function withHidden(sample)
            local extended, present = {}, {}
            local dual = addon.forever.enabled and cached.showRating and cached.showPercentage
                or routing.showRating and routing.showPercentage
            for _, block in ipairs(sample) do
                extended[#extended + 1] = block
                for _, id in ipairs(block.layoutIDs or {}) do present[id] = true end
                if model.HasCellText(block.repairStr) then present.showRepairCost = true end
                for _, id in ipairs(members[block.splitKey] or {}) do
                    if not present[id] and model.IsStatEnabled(route, id)
                        and (includeHidden or not model.IsStatEnabled(original, id) or (dual and route:Format(id))) then
                        local label = routing.labelStyle == "hidden" and "" or "|cff94a8bc" .. model.StatName(nil, id) .. ":|r"
                        local blank = "|cff94a8bc—|r"
                        local placeholder = { splitKey = block.splitKey, sectionKey = block.sectionKey, placeholder = true }
                        if id == "showRepairCost" then
                            placeholder.repairLabelStr, placeholder.repairStr = label, blank
                        else
                            placeholder.layoutIDs, placeholder.labels = { id }, { label }
                            local inValue = dual and route:Format(id) ~= "r"
                            placeholder.ratings, placeholder.values = { inValue and "" or blank }, { inValue and blank or "" }
                        end
                        extended[#extended + 1] = placeholder
                    end
                end
            end
            return extended
        end
        board = model.BuildRowBoard(editor, width, wheel, point, writable, {
            move = moveRow, moveCell = moveCell, select = selectCell, rename = rename,
            measure = measure, selectPanel = selectPanel,
            remove = function(id) route:Set(id, false) end,
        })
        local function allowed()
            return writable() and not addon.dbRuntime.readOnly
                and not addon.profileRuntime.BlocksUserWrites() and owner
                and rawequal(owner, addon.dbRuntime.GetActiveSettings()) and activation == addon.profileRuntime.activationCount
        end
        -- The footer travels with the HUD editor. Temporarily paint the saved
        -- projection without popping history or replacing the preview session.
        do
            local before = style.CreateShellButton(context.layoutActions, "StatsProLayoutEditorbefore", "field")
            before:SetSize(70, 25)
            before:SetPoint("BOTTOMLEFT", 179, 4)
            before:Hide()
            buttons.before = before
            PushLocalizedLabel(function() before:SetText(L("Before")) end)
            style.AttachTooltip(before, function()
                return L("Before"), L("Hold to see your saved HUD. Release to return to your edits.")
            end)
            local pins
            local function movePanels(saved)
                for panel, fields in pairs(moves) do
                    if saved then
                        pins[panel] = panel.topPin
                        panel.topPin = originalPins[panel]
                        panel:RestoreEditorPosition()
                    else
                        panel.topPin = pins[panel]
                        panel:RestoreEditorPosition(fields)
                    end
                end
            end
            local function paint(saved)
                -- Resolve persisted fonts, colors and labels only during this
                -- protected call. No draft text, account or profile writes.
                model.readingSaved = saved
                local ok = addon.presetRuntime.ApplyRuntimeSafe(themes, { hover = true })
                model.readingSaved = nil
                return ok
            end
            local function current()
                return rawequal(owner, addon.dbRuntime.activeSettings) and activation == addon.profileRuntime.activationCount
            end
            local function release()
                if not model.comparing then return end
                model.comparing = nil
                before:SetScript("OnUpdate", nil)
                local valid = current()
                if valid then movePanels(false) end
                pins = nil
                if valid and not paint(false) and not paint(false) then
                    addon.profileRuntime.forceReapply = true
                    addon.profileRuntime.RequestResolution(false)
                end
            end
            model.EndComparison = release
            local function watch()
                if not current() or not before:IsVisible() or addon.profileRuntime.ReadCombatState() ~= false then
                    release()
                elseif leftButtonReleased() then
                    release()
                end
            end
            before:HookScript("OnMouseDown", function(_, key)
                if key ~= "LeftButton" or not before:IsVisible() or not style.IsControlEnabled(before)
                    or not allowed() or board.IsDragging() or mainPanel.dragActive or defensivePanel.dragActive
                    or sliderGesture or not beginEdit() or not route:HasPending() then return end
                style.HideControlTooltip(before)
                model.comparing, pins = true, {}
                before:SetScript("OnUpdate", watch)
                movePanels(true)
                if not paint(true) then release() end
            end)
            before:HookScript("OnMouseUp", function(_, key) if key == "LeftButton" then release() end end)
            before:HookScript("OnHide", release)
            before:HookScript("OnDisable", release)
        end
        local function resize(side, key)
            if not allowed() or board.IsDragging() or not beginEdit() then return end
            local gesture = { kind = "spacing", before = snapshot() }
            sliderGesture = gesture
            local layout = layouts[side]
            local range, startWidths = spacingRanges[key], layout.widths
            local startValue = key == "scale" and routing.scale or range and layout[key]
                or startWidths and startWidths[key] or 0
            local function change(requested)
                if sliderGesture ~= gesture or not writable() or syncOwner()
                    or not SAFE_NUM.IsCleanFiniteNumber(requested) then return false end
                if key == "scale" then
                    local value = runtime.NormalizeNumberSetting("scale", requested)
                    if routing.scale == value then return true end
                    routing.scale = value
                elseif range then
                    local value = requested == 0 and 0 or math.max(range.min, math.min(range.max, math.floor(requested + .5)))
                    if layout[key] == value then return true end
                    local old = layout[key]
                    layout[key] = value
                    if not acceptLayoutEdit(nil) then layout[key] = old; return false end
                else
                    local previous = layout.widths
                    if (previous and previous[key] or 0) == requested then return true end
                    local widths = addon.profileRuntime.ShallowCopy(previous or {})
                    widths[key] = requested
                    layout.widths = widths
                    if not acceptLayoutEdit(nil) then layout.widths = previous; return false end
                end
                refresh()
                return true
            end
            local function close(hidden)
                if sliderGesture ~= gesture then return end
                if hidden then
                    if key == "scale" then routing.scale = startValue
                    elseif range then layout[key] = startValue
                    else layout.widths = startWidths end
                    sliderGesture = nil
                else
                    finishSlider()
                end
                if not hidden then refresh() end
            end
            return change, close, startValue
        end
        screenEditor(board, route, {
            select = selectCell, move = moveRow, rename = rename, allowed = allowed, resize = resize, sizeLabel = sizeLabel,
            alignment = function(side, key) return model.ColumnAlignment(layouts[side], key) end,
            align = function(side, key, direction)
                if allowed() and beginEdit() then
                    setAlignment(side, key, direction)
                    refresh()
                end
            end,
            selection = function(id, side)
                return selectedCell and selectedCell.panel == side and selectedCell.ids[id] and selectedCell.ids or nil
            end,
            plan = function(from, to, id, target, after, ids)
                return model.MoveRow(nil, visibleRows[to], id, target, after, model.GroupsRows(routing.displayMode, routing),
                    ids, from ~= to and visibleRows[from] or nil)
            end,
        })
        -- One-column lists leave room beside the rows. Keep the controls in
        -- reach, with the same horizontal ranges throughout a slider gesture.
        local divider = spacing:CreateTexture(nil, "ARTWORK")
        divider:SetPoint("TOPLEFT", -12, -1)
        divider:SetPoint("BOTTOMLEFT", -12, 4)
        divider:SetWidth(1)
        style.ApplySeparator(divider)
        local function arrangeSpacing(split)
            local railWidth = math.floor(width * 0.38)
            local rail = not split and #visibleRows[1] >= 3 and board:GetWidth() + railWidth + 24 <= width
            local horizontal = routing.displayMode == "horizontal"
            if spacingGesture() and spacing.inRail ~= nil then rail = spacing.inRail end
            if spacing.inRail ~= rail or spacing.horizontal ~= horizontal then
                spacing.inRail, spacing.horizontal = rail, horizontal
                spacing:ClearAllPoints()
                local rows = (rail and 2 or 1) * (horizontal and 2 or 1)
                spacing:SetSize(rail and railWidth or width, rows * spacingStep - spacingPad)
                if rail then
                    spacing:SetPoint("TOPRIGHT", editor, "TOPRIGHT", 0, -toolbarHeight)
                    divider:Show()
                else
                    spacing:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -spacingPad)
                    divider:Hide()
                end
            end
            for _, sync in pairs(sliders) do sync(rail, horizontal) end
            return rail and math.max(board:GetHeight(), spacing:GetHeight())
                or board:GetHeight() + spacingPad + spacing:GetHeight()
        end
        local function updateActions(dirty, edited, layoutChanged)
            local recovering = route.recovery ~= nil
            local canUndo, canRedo = not recovering and history.CanUndo(), not recovering and history.CanRedo()
            local dot = context.frame.layoutPending
            if edited then dot:Show() else dot:Hide() end
            if editor:IsVisible() or model.canvasActive then buttons.reset:Show() else buttons.reset:Hide() end
            style.SetControlBlocked(buttons.undo, "dependency", not canUndo)
            if canUndo then buttons.undo:Show() else buttons.undo:Hide() end
            style.SetControlBlocked(buttons.redo, "dependency", not canRedo)
            if canRedo then buttons.redo:Show() else buttons.redo:Hide() end
            style.SetControlBlocked(buttons.reset, "dependency", recovering)
            style.SetControlBlocked(buttons.apply, "dependency", not dirty or recovering, "message",
                recovering and "Could not apply the HUD layout." or "No layout changes to apply.")
            style.SetControlBlocked(buttons.cancel, "dependency", not dirty)
            if dirty then buttons.before:Show() else buttons.before:Hide() end
            style.SetChangeCount(buttons.apply, dirty and route:ChangeCount(layoutChanged) or 0)
            addon.settingsUI.UpdateFooter(dirty)
        end
        refresh = function(nextBlocks)
            if route.publishing then return end
            if not context.frame:IsVisible() and not model.canvasActive then return end
            if model.comparing then
                model.PreviewDraft(nextBlocks or BuildRenderBlocks(), cached)
                return
            end
            syncOwner()
            -- A tab can hide the entire parent before its controls receive OnHide.
            local control = sliderGesture and sliderGesture.control
            if control and not control:IsVisible() then finishSlider() end
            -- Share this reading within a single paint. Never cache it
            -- across input, profile changes or a later refresh.
            local edited, layoutChanged = readChanges()
            local dirty = route:HasPending(edited)
            updateActions(dirty, edited, layoutChanged)
            local editing = editor:IsVisible() or model.canvasActive
            if not editing and not nextBlocks and context.refreshAppearance then context.refreshAppearance() end
            if not editing and not edited then
                if nextBlocks then model.PreviewDraft(nextBlocks, cached) end
                return
            end
            if nextBlocks then blocks = nextBlocks end
            blocks = blocks or BuildRenderBlocks()
            local sample = blocks
            local savedFormats = cached.hudLayout and cached.hudLayout.formats
            local resample = next(colors) or not addon.presetRuntime.ValuesEqual(savedFormats, layouts[1].formats)
                or not addon.presetRuntime.ValuesEqual(cached.hudLayout and cached.hudLayout.visuals, layouts[1].visuals)
                or not addon.presetRuntime.ValuesEqual(cached.hudLayout and cached.hudLayout.goals, layouts[1].goals)
                or not addon.presetRuntime.ValuesEqual(cached.hudLayout and cached.hudLayout.styles, layouts[1].styles)
            if not resample then
                for _, key in ipairs(model.routingKeys) do
                    if routing[key] ~= committed[key] and (key:match("^show") or key:match("^hideZero")
                        or key == "useAutoColorDurability" or key == "useWorstDurability"
                        or key == "matchValueColorToStat" or key == "labelStyle") then
                        resample = true
                        break
                    end
                end
            end
            routing.colorStrings = nil
            if resample then
                local draft = addon.profileRuntime.ShallowCopy(routing)
                draft.hudLayout = layouts[1]
                if next(colors) then
                    draft.colorStrings = addon.profileRuntime.ShallowCopy(cached.colorStrings)
                    for key, c in pairs(colors) do draft.colorStrings[key] = runtime.colorHex(c.r, c.g, c.b) end
                    routing.colorStrings = draft.colorStrings
                end
                sample = BuildRenderBlocks(draft)
            end
            local previewSample = sample
            -- Hide Zero can suppress a row when only its rating is shown.
            -- Leave an editor target so the player can change the format back.
            if includeHidden or sample ~= blocks or layouts[1].formats then sample = withHidden(sample) end
            local mode = routing.displayMode or "flat"
            local split = mode == "split"
            if not split then activePanel = 1 end
            visibleRows[1] = model.CollectRows(sample, mode, routing, false, layouts[1], layouts[2])
            visibleRows[2] = split and model.CollectRows(sample, mode, routing, true, layouts[2], layouts[1]) or {}
            if selectedCell then
                local remaining = {}
                for _, row in ipairs(visibleRows[selectedCell.panel]) do
                    if selectedCell.ids[row.id] then remaining[row.id] = true end
                end
                selectedCell.ids = remaining
                if not remaining[selectedCell.anchor] then selectedCell.anchor = selectedCell.id end
                if not remaining[selectedCell.id] then selectedCell = nil end
            end
            for side = 1, 2 do board.pinContentOrigin[side] = pinContentOrigin(layoutChanged, side) end
            routing.previewCustomStyle = next(colors) ~= nil or routing.matchValueColorToStat ~= committed.matchValueColorToStat
            if model.PreviewDraft then model.PreviewDraft(previewSample, routing, layouts, not editing) end
            if not editing then return end
            WithDraft(routing, function()
                board.Refresh(visibleRows[1], visibleRows[2], layouts[1], layouts[2],
                    split, model.GroupsRows(mode, routing), selectedCell, activePanel, model.IsFlow(mode))
            end)
            local editorHeight = toolbarHeight + arrangeSpacing(split)
            if editor:GetHeight() ~= editorHeight then editor:SetHeight(editorHeight) end
            updateAlignment(1, true)
            updateAlignment(2, split)
            if route.refresh then route.refresh(mode) end
            model.RefreshCanvas(dirty)
            model.RefreshScreenTools()
            if route.RefreshStyles then route:RefreshStyles() end
        end

        wheel(editor)
        wheel(spacing)
        wheel(context.layoutActions)
        style.RegisterDraftControl(buttons.apply)
        editor:SetScript("OnShow", function() refresh(BuildRenderBlocks()) end)
        function model.CancelEditorInput()
            model.CancelSizing()
            model.EndComparison()
            if route.CloseStyles then route:CloseStyles() end
            board.CancelDrag()
            if route.cancelCatalogDrag then route.cancelCatalogDrag() end
            if route.ClosePalette then route:ClosePalette() end
            finishSlider()
        end
        editor:SetScript("OnHide", function()
            model.HideScreenDraft()
            model.CancelEditorInput()
            blocks = nil
        end)
        local function clearDraft()
            if model.canvasActive then return end
            context.frame.layoutPending:Hide()
            route.pausedStyle, route.recovery, route.wearPreview, sliderGesture = nil, nil, nil, nil
            if rawequal(owner, addon.dbRuntime.GetActiveSettings()) then restoreMoves({}) end
            history.Clear()
            owner, activation, baseline, selectedCell, pinRoleDefaults = nil, nil, nil, nil, nil
            restoreText({})
            colors, brush = {}, nil
            includeHidden = false
        end
        context.frame:HookScript("OnHide", clearDraft)
        installStyles(route, function() return writable() and not board.IsDragging() end, wheel)
        installCanvas(context, route, allowed, refresh, buttons, clearDraft)
        model.IsEditorVisible = function() return model.canvasActive or editor:IsVisible() end
        model.RefreshPreview = refresh
        PushRefresher(function()
            if editor:IsVisible() then refresh(BuildRenderBlocks()) end
        end)
        return editor, -cursor.y
    end
end

-- HUD presentation is independent of panel assignment and user row order.
-- Keep it in this module so both clients share the same layout contract.
function addon.InstallWorkspace(runtime)
    local model, cached = addon.hudLayout, runtime.cached
    local clean = addon.dbRuntime.IsCleanType

    -- A restricted or unavailable context must never hide an otherwise valid row.
    -- Evaluate once per refresh. The editor always keeps conditional rows editable.
    function model.VisibleRows(rows, rules, scenario)
        if not rules then return rows end
        local combat, form, zone
        if scenario then
            combat, zone = scenario.combat, scenario.zone
        else
            combat = addon.profileRuntime.ReadCombatState()
            if type(IsInInstance) == "function" then
                local ok, _, kind = pcall(IsInInstance)
                if ok and clean(kind, "string") then zone = kind end
            end
        end
        local filtered = {}
        for _, row in ipairs(rows) do
            local rule = rules[row.id]
            local keep = true
            if rule == "combat" then keep = combat ~= false
            elseif rule == "rest" then keep = combat ~= true
            elseif rule == "dungeon" then keep = not zone or zone == "party"
            elseif rule == "raid" then keep = not zone or zone == "raid"
            elseif rule == "pvp" then keep = not zone or zone == "arena" or zone == "pvp"
            elseif rule == "damaged" then
                local worst = cached.durabilityLastCompleteWorst
                keep = not cached.durabilityComplete or not clean(worst, "number") or worst < 100
            elseif rule then
                if form == nil then form = model.IsDruid() and addon.forever.ReadCompoundForm() or false end
                keep = not form or rule == "form" .. form
            end
            if keep then filtered[#filtered + 1] = row end
        end
        return filtered
    end

    function model.IsFlow(mode)
        return mode == "grid" or mode == "horizontal"
    end

    -- Never feed the dock's last fitted scale back into its line breaks.
    -- One unscaled probe gives the live panel, draft and dock the same metrics.
    local probe
    local function measureAtBaseScale(fs, content)
        if not fs.statsProPath or not clean(content, "string") then return fs end
        if not probe then
            probe = UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            probe:Hide()
            probe:SetWordWrap(false)
        end
        if probe.statsProPath ~= fs.statsProPath or probe.statsProSize ~= fs.statsProSize
            or probe.statsProFlags ~= fs.statsProFlags then
            if not addon.fontRuntime.setRegionFont(probe, fs.statsProPath, fs.statsProSize, fs.statsProFlags) then
                probe.statsProPath = nil
                return fs
            end
            probe.statsProPath, probe.statsProSize, probe.statsProFlags =
                fs.statsProPath, fs.statsProSize, fs.statsProFlags
        end
        probe:SetText(content)
        return probe
    end

    -- Three independent regions preserve live secret strings and the inline
    -- rating separator. No part of a value is ever parsed to determine length.
    local function prepare(panel, index, field, content, fallback, id, size, alias)
        local tile = panel.flowTiles[index]
        if not tile then
            tile = {}
            panel.flowTiles[index] = tile
        end
        local fs = tile[field]
        if not model.HasCellText(content) then
            if fs then fs:Hide() end
            return 0
        end
        if not fs then
            fs = panel.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            fs:SetWordWrap(false)
            fs:SetJustifyV("TOP")
            fs:SetJustifyH("LEFT")
            fs:SetTextColor(1, 1, 1, 1)
            tile[field] = fs
        end
        local face = alias and model.AliasFont(panel.appliedFont, alias) or panel.appliedFont
        if face and (fs.statsProPath ~= face or fs.statsProSize ~= size
            or fs.statsProFlags ~= panel.appliedFontFlags) then
            if addon.fontRuntime.setRegionFont(fs, face, size, panel.appliedFontFlags) then
                fs.statsProPath, fs.statsProSize, fs.statsProFlags =
                    face, size, panel.appliedFontFlags
                fs.statsProMeasure = nil
            end
        end
        fs:SetAlpha(cached.textAlpha or 1)
        fs:SetText(content)
        -- A visibility change can move a different stat into this pooled slot.
        if fs.statsProID ~= id then
            fs.statsProID, fs.statsProMeasure = id, nil
        end
        local w, saved = runtime.measure(measureAtBaseScale(fs, content), fs.statsProMeasure,
            "GetUnboundedStringWidth", fallback, true)
        fs.statsProMeasure = saved
        fs:Show()
        return math.ceil(w)
    end

    local function hideUnused(panel, last)
        for i = last + 1, #panel.flowTiles do
            for _, fs in pairs(panel.flowTiles[i]) do fs:Hide() end
        end
    end

    function model.ClearFlow(panel)
        if not panel.flowBucket then return end
        hideUnused(panel, 0)
        panel.flowBucket, panel.screenTiles = nil, nil
        panel.flowScaleLimit = nil
        panel.labelText:Show()
        panel.ratingText:Show()
        panel.valueText:Show()
        panel.lastLineCount, panel.lastHasRepair = -1, nil
        panel.lastFrameWidth, panel.lastFrameHeight, panel.lastColumnAlpha = nil, nil, nil
    end

    -- Keep every stat intact. With two tight limits, find the largest scale
    -- that fits both, repacking before shrinking so whole rows can join up.
    local function fitStrip(cells, available, layout, pitch, gutter)
        local height, gap = layout.horizontalHeight or 0, layout.rowGap
        local scale = 1
        for _, cell in ipairs(cells) do
            scale = math.min(scale, available / cell.hitWidth)
        end
        local function packedHeight(test, limit)
            local x, h = 0, pitch - gap
            for _, cell in ipairs(cells) do
                if x > 0 and (x + cell.hitWidth) * test > limit then
                    x, h = 0, h + pitch
                end
                x = x + cell.hitWidth + gutter
            end
            return h * test
        end
        if height > 0 and packedHeight(scale, available) > height then
            local lo, hi = 0, scale
            for _ = 1, 12 do
                local mid = (lo + hi) / 2
                if packedHeight(mid, available) <= height then lo = mid else hi = mid end
            end
            scale = math.max(lo, 0.0001)
        end
        -- In Auto, balance the lines without adding any. For example, four
        -- similar stats should wrap into two pairs instead of leaving one alone.
        if (layout.horizontalWidth or 0) == 0 then
            local target = packedHeight(scale, available)
            if target > (pitch - gap) * scale then
                local lo, hi = 0, available
                while hi - lo > 1 do
                    local mid = (lo + hi) / 2
                    if packedHeight(scale, mid) <= target then hi = mid else lo = mid end
                end
                available = hi
            end
        end
        return scale, available
    end

    -- A single digit can change the fitted preview scale even without
    -- a line break. Larger changes and explicit layout edits still repack.
    -- Reserve only measured space, never a copy of the displayed value.
    function model.SlotWidth(width, previous, font)
        if width > 0 and previous and previous > width and previous - width <= font then return previous end
        return width
    end

    -- Centered previews otherwise shift all rows when a single number
    -- crosses a digit boundary. Keep only the clean column measurements.
    function model.PreviewColumns(panel, rows, label, rating, value, size)
        local slots = panel.sampleWidths
        local owner = addon.profileRuntime.activationCount
        if slots.owner == owner and slots.rows == rows and slots.label == label
            and slots.face == panel.appliedFont and slots.flags == panel.appliedFontFlags
            and slots.size == size and slots.mode == cached.displayMode then
            rating = model.SlotWidth(rating, slots.r, size)
            value = model.SlotWidth(value, slots.v, size)
        else
            slots.coin = nil
        end
        slots.owner, slots.rows, slots.label = owner, rows, label
        slots.face, slots.flags = panel.appliedFont, panel.appliedFontFlags
        slots.size, slots.mode, slots.r, slots.v = size, cached.displayMode, rating, value
        return rating, value
    end

    -- Live, draft and dock draw at different times. Share the same measured
    -- widths for matching geometry, including after Apply or reopening Settings.
    -- Allow for a draft width and the starter sample alongside the live HUD.
    local history, owner = {}, nil
    local function sameRows(slots, cells)
        if #slots ~= #cells then return false end
        for i, cell in ipairs(cells) do
            local slot = slots[i]
            if slot.id ~= cell.id or slot.font ~= cell.font or slot.label ~= cell.l or slot.inset ~= cell.inset then
                return false
            end
        end
        return true
    end
    local function flowSlots(panel, layout, grid, available, pitch, cells)
        if not rawequal(owner, addon.dbRuntime.activeSettings) then
            owner, history = addon.dbRuntime.activeSettings, {}
        end
        for i, slots in ipairs(history) do
            if slots.grid == grid and slots.available == available and slots.height == layout.horizontalHeight
                and slots.gap == layout.columnGap and slots.pitch == pitch and slots.face == panel.appliedFont
                and slots.flags == panel.appliedFontFlags and sameRows(slots, cells) then
                if i > 1 then table.insert(history, 1, table.remove(history, i)) end
                return slots
            end
        end
        local slots = { grid = grid, available = available, height = layout.horizontalHeight,
            gap = layout.columnGap, pitch = pitch, face = panel.appliedFont, flags = panel.appliedFontFlags }
        for i, cell in ipairs(cells) do
            slots[i] = { id = cell.id, font = cell.font, label = cell.l, inset = cell.inset }
        end
        table.insert(history, 1, slots)
        history[4] = nil
        return slots
    end

    function model.RenderFlow(panel, bucket)
        local layout = panel.previewLayout or cached.hudLayout
        addon.appearancePresets.PrepareRows(bucket)
        local grid = cached.displayMode == "grid"
        local size = panel.appliedSize or cached.fontSize
        local pitch = math.ceil(size * (bucket.maxScale or 1) * 1.22) + layout.rowGap
        local gap = layout.columnGap
        local gutter = math.max(10, gap + 6)
        local available = math.max(1, (addon.panelEditRuntime.viewportWidth or 1100) / (panel.requestedScale or 1) - 24)
        if not grid then
            local limit = layout.horizontalWidth or 0
            available = math.min(available, limit > 0 and limit or 540)
            pitch = pitch + 2
        end
        -- A starter preview has its own viewport. Fall back to a single
        -- column there when a second one would make the sample unreadable.
        if panel.previewWidth and panel.welcomeSample then
            available = math.min(available, panel.previewWidth)
        end
        local ratingAsValue = model.RatingPayloadColumn() == "v"
        local count = #bucket.labels
        local repair = bucket.repairIndex
        if not repair and bucket.repairStr ~= "" then count, repair = count + 1, count + 1 end
        panel.flowTiles = panel.flowTiles or {}
        panel.flowBucket, panel.lastRepairBucket = bucket, nil
        panel.lastLineH = pitch
        if not panel:IsShown() then panel.frame:Show() end
        for _, fs in ipairs(panel:FontRegions()) do fs:Hide() end
        for _, fs in ipairs(panel.cellRegions or {}) do fs:Hide() end
        panel:ApplySectionDividers()
        local cells, maxLabel, maxRating, maxValue = {}, 0, 0, 0
        for i = 1, count do
            local label, rating, value = bucket.labels[i], bucket.ratings[i], bucket.values[i]
            if i == repair then
                label, rating, value = bucket.repairLabelStr, "", bucket.repairStr
            elseif ratingAsValue and not model.HasCellText(value) then
                rating, value = "", rating
            end
            local id = bucket.layoutIDs[i] or "showRepairCost"
            local visuals = bucket.rowStyle and bucket.rowStyle.visuals
            local code = visuals and visuals[id]
            if cached.labelStyle == "hidden" or code == "number" or code == "icon" then label = "" end
            local font = size * (bucket.scales and bucket.scales[i] or 1)
            local l = prepare(panel, i, "l", label, font * 12, id, font, bucket.labelLocales and bucket.labelLocales[id])
            local r = prepare(panel, i, "r", rating, font * 6, id, font)
            local v = prepare(panel, i, "v", value, font * 7, id, font)
            local inset = (grid or (bucket.insets and bucket.insets[i])) and bucket.inset or 0
            cells[i] = { id = id, inset = inset, l = l, r = r, v = v, meta = bucket.targetRows[i], font = font }
        end
        hideUnused(panel, count)
        local slots = flowSlots(panel, layout, grid, available, pitch, cells)
        for i, cell in ipairs(cells) do
            local slot = slots[i]
            local r = model.SlotWidth(cell.r, slot.r, cell.font)
            local v = model.SlotWidth(cell.v, slot.v, cell.font)
            -- A cold protected metric uses an estimate for this render only.
            -- Never promote that estimate to the shared digit reserve.
            local tile = panel.flowTiles[i]
            if cell.r == 0 or tile.r.statsProMeasure then slot.r = r end
            if cell.v == 0 or tile.v.statsProMeasure then slot.v = v end
            cell.rw, cell.vw = r, v
            maxLabel, maxRating, maxValue = math.max(maxLabel, cell.l), math.max(maxRating, r), math.max(maxValue, v)
        end
        for _, cell in ipairs(cells) do
            local lw, rw, vw = cell.l, cell.rw, cell.vw
            if grid then
                lw, rw, vw = maxLabel, maxRating, maxValue
            else
                -- Keep a little room inside each horizontal item for the
                -- alignment controls while preserving distinct value columns.
                local pad = math.ceil(cell.font / 4)
                if lw > 0 then lw = lw + pad end
                if rw > 0 then rw = rw + pad end
                if vw > 0 then vw = vw + pad end
            end
            local labelGap, separator = lw > 0 and gap or 0, rw > 0 and vw > 0 and 2 or 0
            cell.lw, cell.rw, cell.vw = lw, rw, vw
            cell.ratingX, cell.valueX = lw + labelGap, lw + labelGap + rw + separator
            cell.hitWidth = math.max(1, cell.inset + cell.valueX + vw)
        end
        panel.flowScaleLimit = nil
        if not grid then
            panel.flowScaleLimit, available = fitStrip(cells, available, layout, pitch, gutter)
        end
        local x, y, width = 0, 0, 0
        for index, cell in ipairs(cells) do
            local inset, span = cell.inset, cell.hitWidth
            local newPair = grid and (index - 1) % 2 == 0
            if x > 0 and (newPair or (x + span) * (panel.flowScaleLimit or 1) > available) then
                x, y = 0, y + pitch
            end
            local function place(key, left, space)
                if cell[key] == 0 then return end
                local fs = panel.flowTiles[index][key]
                local offset = model.AlignOffset(model.ColumnAlignment(layout, key), space - cell[key])
                fs:ClearAllPoints()
                local pad = math.floor((pitch - layout.rowGap - math.ceil(cell.font * 1.22)) / 2)
                fs:SetPoint("TOPLEFT", panel.frame, "TOPLEFT", x + inset + left + offset, -y - pad)
            end
            place("l", 0, cell.lw)
            place("r", cell.ratingX, cell.rw)
            place("v", cell.valueX, cell.vw)
            cell.hitX, cell.y = x, y
            cell.hitHeight = pitch - layout.rowGap
            width = math.max(width, x + span)
            x = x + span + gutter
        end
        local w, h = math.max(1, width), math.max(1, y + pitch - layout.rowGap)
        panel:PrepareHeight(h, panel:FittedScale(w, h))
        if panel.lastFrameWidth ~= w or panel.lastFrameHeight ~= h then
            panel.lastFrameWidth, panel.lastFrameHeight = nil, nil
            panel.frame:SetSize(w, h)
            panel.lastFrameWidth, panel.lastFrameHeight = w, h
        end
        local fitted = panel:ApplyViewportFit()
        if addon.appearancePresets.RenderTiles then addon.appearancePresets.RenderTiles(panel, bucket, cells) end
        if panel.previewLayout then panel.screenTiles = cells end
        panel:ApplyTooltipRows(nil, 0, cells)
        return fitted
    end

    -- The editing list remains in reading order. Show its projection inline
    -- for modes that wrap, using the HUD renderer and the current font.
    function model.FlowProjection(parent, route, width)
        local preview, source
        local reserved = 0
        return function(mode, top)
            local rows, layout, routing, adjusting = route:FlowRows()
            local show = model.IsFlow(mode) and not model.useDock and routing.isVisible ~= false
            if show and #rows > 0 then
                -- Keep hidden rows editable on the board, but preview only
                -- actual readings that pass the same rules as the live HUD.
                local readings = {}
                for _, row in ipairs(rows) do
                    if not row.block.placeholder then readings[#readings + 1] = row end
                end
                rows = model.VisibleRows(readings, layout.rules)
            end
            if not show or #rows == 0 then
                if preview then preview.frame:Hide() end
                if not adjusting then reserved = 0 end
                return reserved
            end
            if adjusting and reserved == 0 then return 0 end
            if not preview then
                source = runtime.panel
                preview = model.NewGridMeasurement(parent, "StatsProLayoutProjection")
            end
            local bucket = runtime.bucket()
            model.WithDraft(routing, function()
                model.BuildBucket(rows, nil, bucket)
                bucket.rowStyle = layout
                if layout.visuals or cached.tactical then
                    bucket.readings = {}
                    for _, row in ipairs(rows) do
                        local labels = row.block.labels
                        if labels and labels.readings then bucket.readings[row.id] = labels.readings[row.id] end
                    end
                end
                model.DrawPreviewPanel(preview, source, bucket, layout, routing, width)
            end)
            local w, h = preview:PreviewSize()
            if not w or w <= 0 or h <= 0 then preview.frame:Hide(); return reserved end
            if not adjusting then reserved = math.min(130, h) + 10 end
            local scale = math.min(1, (width - 16) / w, (reserved - 10) / h)
            preview:PlacePreview(scale, "TOPLEFT", parent, 6, -top)
            -- Width changes during combat must not move the controls under the cursor.
            return reserved
        end
    end
end

-- Direct controls for the same draft as the board. The catalogue is paged
-- deliberately so the mouse wheel always belongs to the outer settings tab.
function addon.InstallCatalogue(runtime)
    local model, style, ui = addon.hudLayout, addon.settingsDesign, addon.settingsUI
    local L = runtime.L
    local strings = {
        enUS = { "Horizontal", "Grid", "Add stats", "Always", "In combat", "Out of combat",
            "Dungeon", "Raid", "Arena / BG", "Gear damaged", "Current form", "Show %", "Hide",
            "Drag rows here. Drag the HUD to place it.", "Drag to move. Double-click to rename.", "Click to toggle or drag onto the panel.", "Form", "Select a stat", "Wrap to fit", "Two columns",
            "Ctrl / Shift to select multiple rows.", "Account" },
        ruRU = { "В строку", "Сетка", "Выбрать статы", "Всегда", "В бою", "Вне боя",
            "Подземелье", "Рейд", "Арена / БГ", "Есть износ", "Текущая форма", "Показать %", "Скрыть",
            "Здесь двигай строки, на экране — панель.", "Тяни строку. Двойной клик меняет название.", "Нажми для переключения или перетащи на панель.", "Форма", "Выбери стат", "С переносом", "Две колонки",
            "Ctrl / Shift для выбора нескольких строк.", "Аккаунт" },
        deDE = { "Horizontal", "Raster", "Werte wählen", "Immer", "Im Kampf", "Außer Kampf", "Dungeon", "Schlachtzug", "Arena / SF", "Verschleiß", "Aktuelle Form", "% zeigen", "Ausblenden", "Hier Zeilen sortieren. HUD direkt ziehen.", "Ziehen zum Verschieben. Doppelklick zum Umbenennen.", "Klicken oder auf ein Panel ziehen.", "Form", "Wert wählen", "Mit Umbruch", "Zwei Spalten", "Strg / Umschalt für Mehrfachauswahl.", "Account" },
        esES = { "Horizontal", "Cuadrícula", "Añadir", "Siempre", "En combate", "Fuera de combate", "Mazmorra", "Banda", "Arena / CdB", "Equipo dañado", "Forma actual", "Mostrar %", "Ocultar", "Ordena filas aquí. Mueve el HUD en pantalla.", "Arrastra para mover. Doble clic para renombrar.", "Haz clic o arrastra al panel.", "Forma", "Elige un atributo", "Con ajuste", "Dos columnas", "Ctrl / Mayús para seleccionar varias filas.", "Cuenta" },
        frFR = { "Horizontal", "Grille", "Ajouter", "Toujours", "En combat", "Hors combat", "Donjon", "Raid", "Arène / JcJ", "Équipement usé", "Forme actuelle", "Afficher %", "Masquer", "Triez les lignes ici. Déplacez le HUD à l’écran.", "Glissez pour déplacer. Double-clic pour renommer.", "Cliquez ou glissez vers le panneau.", "Forme", "Choisir une stat", "Retour à la ligne", "Deux colonnes", "Ctrl / Maj pour sélectionner plusieurs lignes.", "Compte" },
        itIT = { "Orizzontale", "Griglia", "Aggiungi", "Sempre", "In combattimento", "Fuori combattimento", "Spedizione", "Incursione", "Arena / CdB", "Equip. usurato", "Forma attuale", "Mostra %", "Nascondi", "Ordina qui le righe. Sposta l’HUD sullo schermo.", "Trascina per spostare. Doppio clic per rinominare.", "Fai clic o trascina sul pannello.", "Forma", "Scegli statistica", "A capo", "Due colonne", "Ctrl / Maiusc per la selezione multipla.", "Account" },
        ptBR = { "Horizontal", "Grade", "Adicionar", "Sempre", "Em combate", "Fora de combate", "Masmorra", "Raide", "Arena / CB", "Equip. danificado", "Forma atual", "Mostrar %", "Ocultar", "Ordene aqui. Arraste o HUD para posicionar.", "Arraste para mover. Clique duas vezes para renomear.", "Clique ou arraste até o painel.", "Forma", "Escolher atributo", "Ajustar linhas", "Duas colunas", "Ctrl / Shift para selecionar várias linhas.", "Conta" },
        koKR = { "가로", "격자", "능력치 추가", "항상", "전투 중", "비전투 중", "던전", "공격대", "투기장 / 전장", "장비 손상", "현재 변신", "% 표시", "숨기기", "여기서 행을 정렬하고 화면에서 HUD를 옮기세요.", "드래그하여 이동하고 더블 클릭하여 이름을 변경합니다.", "클릭하거나 패널로 드래그합니다.", "변신", "능력치 선택", "자동 줄 바꿈", "두 열", "Ctrl / Shift로 여러 행 선택", "계정" },
        zhCN = { "横向", "网格", "添加属性", "总是", "战斗中", "非战斗", "地下城", "团队副本", "竞技场 / 战场", "装备受损", "当前形态", "显示 %", "隐藏", "在此拖动行来排序，拖动 HUD 调整位置。", "拖动以移动，双击重命名。", "单击切换或拖到面板上。", "形态", "选择属性", "自动换行", "两列", "Ctrl / Shift 多选。", "账号" },
        zhTW = { "橫向", "格線", "新增屬性", "永遠", "戰鬥中", "非戰鬥", "地城", "團隊副本", "競技場 / 戰場", "裝備受損", "目前形態", "顯示 %", "隱藏", "在此拖曳列來排序，拖曳 HUD 調整位置。", "拖曳移動，按兩下重新命名。", "點擊切換或拖曳至面板。", "形態", "選擇屬性", "自動換行", "兩欄", "Ctrl / Shift 多選。", "帳號" },
    }
    strings.esMX = strings.esES
    for locale, entries in pairs(strings) do
        for index, key in ipairs(strings.enUS) do runtime.labels[locale][key] = entries[index] end
    end

    local sizing = {
        enUS = { "Redo", "Column width", "Drag to resize. Right-click for automatic width." },
        deDE = { "Wiederholen", "Spaltenbreite", "Zum Anpassen ziehen. Rechtsklick für automatische Breite." },
        esES = { "Rehacer", "Ancho de columna", "Arrastra para ajustar. Clic derecho para usar el ancho automático." },
        frFR = { "Rétablir", "Largeur de colonne", "Faites glisser pour ajuster. Clic droit pour la largeur automatique." },
        itIT = { "Ripeti", "Larghezza colonna", "Trascina per regolare. Clic destro per la larghezza automatica." },
        ruRU = { "Шаг вперёд", "Ширина столбца", "Тяни, чтобы изменить ширину. Правый клик вернёт автоподбор." },
        ptBR = { "Refazer", "Largura da coluna", "Arraste para ajustar. Clique direito para usar a largura automática." },
        koKR = { "다시 실행", "열 너비", "드래그하여 너비를 조정합니다. 우클릭하면 자동으로 맞춥니다." },
        zhCN = { "重做", "列宽", "拖动调整列宽。右键单击恢复自动宽度。" },
        zhTW = { "重做", "欄寬", "拖曳調整欄寬。按右鍵恢復自動寬度。" },
    }
    sizing.esMX = sizing.esES
    for locale, entries in pairs(sizing) do
        for index, key in ipairs(sizing.enUS) do runtime.labels[locale][key] = entries[index] end
    end

    local actions = {
        enUS = { "Rename", "Stat color", "Rating and percentage", "Percentage", "Discard" },
        deDE = { "Umbenennen", "Wertefarbe", "Wertung und Prozent", "Prozent", "Verwerfen" },
        esES = { "Renombrar", "Color del atributo", "Índice y porcentaje", "Porcentaje", "Descartar" },
        frFR = { "Renommer", "Couleur de la caractéristique", "Score et pourcentage", "Pourcentage", "Ignorer" },
        itIT = { "Rinomina", "Colore della statistica", "Indice e percentuale", "Percentuale", "Scarta" },
        ruRU = { "Переименовать", "Цвет характеристики", "Рейтинг и процент", "Процент", "Отмена" },
        ptBR = { "Renomear", "Cor do atributo", "Índice e porcentagem", "Porcentagem", "Descartar" },
        koKR = { "이름 변경", "능력치 색상", "평점 및 백분율", "백분율", "취소" },
        zhCN = { "重命名", "属性颜色", "等级和百分比", "百分比", "放弃" },
        zhTW = { "重新命名", "屬性顏色", "等級和百分比", "百分比", "捨棄" },
    }
    actions.esMX = actions.esES
    for locale, entries in pairs(actions) do
        for index, key in ipairs(actions.enUS) do runtime.labels[locale][key] = entries[index] end
    end

    local catalogue = {
        enUS = { "Hidden rows", "Include enabled stats with no visible reading in the editor.", "Show or hide this row.", "Drop rows here" },
        deDE = { "Verborgene", "Zeigt im Editor auch aktive Werte ohne sichtbare Anzeige.", "Diese Zeile ein- oder ausblenden.", "Zeilen hier ablegen" },
        esES = { "Filas ocultas", "Incluye en el editor atributos activos sin valor visible.", "Muestra u oculta esta fila.", "Suelta filas aquí" },
        frFR = { "Lignes cachées", "Inclut dans l’éditeur les caractéristiques activées sans valeur visible.", "Afficher ou masquer cette ligne.", "Déposez des lignes ici" },
        itIT = { "Righe nascoste", "Includi nell’editor le statistiche attive senza un valore visibile.", "Mostra o nascondi questa riga.", "Trascina qui le righe" },
        ruRU = { "Скрытые", "Показать в редакторе включённые характеристики, у которых сейчас нет видимого значения.", "Выбери, когда показывать строку, или скрой её.", "Перетащите строки сюда" },
        ptBR = { "Linhas ocultas", "Inclui no editor os atributos ativos sem valor visível.", "Mostrar ou ocultar esta linha.", "Solte as linhas aqui" },
        koKR = { "숨긴 행", "값이 표시되지 않는 활성 능력치도 편집기에 표시합니다.", "이 행을 표시하거나 숨깁니다.", "여기에 행 놓기" },
        zhCN = { "隐藏行", "在编辑器中也显示已启用但当前没有可见数值的属性。", "显示或隐藏此行。", "将行拖到这里" },
        zhTW = { "隱藏列", "在編輯器中也顯示已啟用但目前沒有可見數值的屬性。", "顯示或隱藏此列。", "將列拖到這裡" },
    }
    catalogue.esMX = catalogue.esES
    for locale, entries in pairs(catalogue) do
        for index, key in ipairs(catalogue.enUS) do runtime.labels[locale][key] = entries[index] end
    end

    local looks = {
        enUS = { "Row style", "Auto style", "Number only", "Bar", "Target", "Change", "Card", "Icon", "Ring", "Fill", "Border",
            "Copy style", "Paste style", "Align to grid", "Mirror" },
        ruRU = { "Стиль строки", "Авто", "Только число", "Полоса", "Цель", "Изменение", "Карточка", "Значок", "Кольцо", "Фон", "Рамка",
            "Копировать стиль", "Вставить стиль", "Выровнять по сетке", "Зеркало" },
        deDE = { "Zeilenstil", "Automatisch", "Nur Zahl", "Balken", "Ziel", "Änderung", "Karte", "Symbol", "Ring", "Farbe", "Rand",
            "Stil kopieren", "Stil einfügen", "Am Raster ausrichten", "Spiegeln" },
        esES = { "Estilo de fila", "Automático", "Solo número", "Barra", "Objetivo", "Cambio", "Tarjeta", "Icono", "Anillo", "Fondo", "Borde",
            "Copiar estilo", "Pegar estilo", "Alinear a la cuadrícula", "Reflejar" },
        frFR = { "Style de ligne", "Automatique", "Nombre seul", "Barre", "Objectif", "Variation", "Carte", "Icône", "Anneau", "Fond", "Bordure",
            "Copier le style", "Coller le style", "Aligner sur la grille", "Miroir" },
        itIT = { "Stile della riga", "Automatico", "Solo numero", "Barra", "Obiettivo", "Variazione", "Scheda", "Icona", "Anello", "Sfondo", "Bordo",
            "Copia stile", "Incolla stile", "Allinea alla griglia", "Specchia" },
        ptBR = { "Estilo da linha", "Automático", "Só número", "Barra", "Meta", "Mudança", "Cartão", "Ícone", "Anel", "Fundo", "Borda",
            "Copiar estilo", "Colar estilo", "Alinhar à grade", "Espelhar" },
        koKR = { "행 스타일", "자동", "숫자만", "막대", "목표", "변화", "카드", "아이콘", "원형", "배경", "테두리",
            "스타일 복사", "스타일 붙여넣기", "격자에 맞춤", "대칭" },
        zhCN = { "行样式", "自动", "仅数字", "条形", "目标", "变化", "卡片", "图标", "圆环", "背景", "边框",
            "复制样式", "粘贴样式", "对齐网格", "镜像" },
        zhTW = { "列樣式", "自動", "僅數字", "長條", "目標", "變化", "卡片", "圖示", "圓環", "背景", "邊框",
            "複製樣式", "貼上樣式", "對齊格線", "鏡像" },
    }
    looks.esMX = looks.esES
    local mirrorHint = {
        enUS = "Move the selected panel away from the screen center.",
        ruRU = "Отодвинь выбранную панель от центра экрана.",
        deDE = "Schiebe das gewählte Panel von der Bildschirmmitte weg.",
        esES = "Aleja el panel seleccionado del centro de la pantalla.",
        frFR = "Éloignez le panneau sélectionné du centre de l’écran.",
        itIT = "Allontana il pannello selezionato dal centro dello schermo.",
        ptBR = "Afaste o painel selecionado do centro da tela.",
        koKR = "선택한 패널을 화면 중앙에서 더 멀리 옮겨 주세요.",
        zhCN = "请将所选面板移离屏幕中央。",
        zhTW = "請將所選面板移離螢幕中央。",
    }
    for locale, entries in pairs(looks) do
        for index, key in ipairs(looks.enUS) do runtime.labels[locale][key] = entries[index] end
        runtime.labels[locale][mirrorHint.enUS] = mirrorHint[locale] or mirrorHint.esES
    end

    local masters = { Offensive = "showOffensive", Tertiary = "showTertiary",
        Utility = "showTertiary", Defensive = "showDefensive" }
    local rated = model.IsRated
    local function enabled(route, id)
        local master = masters[model.sectionsByID[id]]
        return route:Get(id) and (not master or route:Get(master))
            and (not rated(id) or route:Get("showRating") or route:Get("showPercentage"))
    end
    model.IsStatEnabled = enabled
    local function toggle(route, id, panel, target, after)
        if not panel and enabled(route, id) then return route:Set(id, false) end
        local changes = { [id] = true }
        local master = masters[model.sectionsByID[id]]
        if master and not route:Get(master) then
            -- A group switch restores the saved selection. Adding one row
            -- starts with only that row, in the same undo step as its drop.
            changes[master] = true
            for _, other in ipairs(model.catalogIDs) do
                if other ~= id and masters[model.sectionsByID[other]] == master then
                    changes[other] = false
                end
            end
        end
        if rated(id) and not route:Get("showRating") and not route:Get("showPercentage") then
            changes.showPercentage = true
        end
        return route:InsertStat(id, changes, panel, target, after)
    end
    local function button(parent, name, x, y, w, h, role)
        local control = style.CreateShellButton(parent, "StatsProLayout" .. name, "field", role or "controlMetadata")
        control:SetPoint("TOPLEFT", x, y)
        control:SetSize(w, h)
        return control
    end
    local function statName(route, id)
        local main = id == "showMainStat" and ui.StatSearchMain()
        return route and route:CustomName(id) or L(main and main.label or model.ids[id])
    end
    model.StatName = statName
    local modeHeight, actionHeight = 42, 25
    local actionTop = modeHeight + 6
    local listTop = actionTop + actionHeight + 8
    -- A refresh can give the same button a different result mid-press.
    -- Compare stable identities so rebuilding an unchanged match still works.
    function ui.BindResultPress(control, identity)
        local pressed
        control:HookScript("OnMouseDown", function(_, key)
            if key == "LeftButton" then pressed = identity() end
        end)
        return function(keep)
            local same = pressed == nil or pressed == identity()
            if not keep then pressed = nil end
            return same
        end
    end

    local function buildList(parent, route, width)
        local list = CreateFrame("Frame", "StatsProLayoutCatalog", parent)
        list:SetSize(width, 112)
        list:SetPoint("TOPLEFT", 0, -listTop)
        list:Hide()
        local search = CreateFrame("Frame", nil, list)
        search:SetSize(width - 280, 24)
        search:SetPoint("TOPLEFT")
        style.CreateTextureSurface(search, "raised"):SetAllPoints(search)
        local input = CreateFrame("EditBox", "StatsProLayoutFilter", search)
        input:SetPoint("TOPLEFT", 9, -1)
        input:SetPoint("BOTTOMRIGHT", -27, 1)
        input:EnableMouse(true)
        if input.SetAutoFocus then input:SetAutoFocus(false) end
        if input.SetMaxLetters then input:SetMaxLetters(80) end
        runtime.font(input, 11, nil, "statSearch", true)
        input:SetText("")
        local hint = search:CreateFontString(nil, "OVERLAY")
        style.ApplyTextRole(hint, "controlMetadata")
        hint:SetPoint("LEFT", 13, 0)
        hint:SetPoint("RIGHT", -27, 0)
        hint:SetJustifyH("LEFT")
        hint:SetWordWrap(false)
        hint:SetMaxLines(1)
        local clear = CreateFrame("Button", "StatsProLayoutFilterClear", search)
        style.StyleCloseButton(clear)
        clear:SetPoint("RIGHT", -1, 0)
        style.AttachTooltip(clear, function() return L("Clear filters") end)
        local hidden = button(list, "IncludeHidden", width - 274, 0, 105, 24)
        hidden:SetText(L("Hidden rows"))
        style.AttachTooltip(hidden, function()
            return L("Hidden rows"), L("Include enabled stats with no visible reading in the editor.")
        end)
        hidden:SetScript("OnClick", function()
            input:ClearFocus()
            route:SetIncludeHidden(not route:IncludeHidden())
        end)
        local all = button(list, "AllStats", width - 164, 0, 62, 24)
        all:SetText(L("All") .. "  >")
        all:SetScript("OnClick", function()
            local context, text = ui.context, input:GetText()
            if not context or not addon.dbRuntime.IsCleanType(text, "string") then return end
            input:ClearFocus()
            context.switchToTab(1)
            if context.frame.activeTabIndex == 1 then context.searchStats(text) end
        end)
        style.AttachTooltip(all, function() return L("Stats"), L("Show all results") end)
        local prev = button(list, "Previous", width - 96, 0, 24, 24)
        local nextPage = button(list, "Next", width - 24, 0, 24, 24)
        prev:SetText("<")
        nextPage:SetText(">")
        local pageText = list:CreateFontString(nil, "OVERLAY")
        style.ApplyTextRole(pageText, "metadata")
        pageText:SetPoint("CENTER", list, "TOPRIGHT", -48, -12)
        local empty = list:CreateFontString(nil, "OVERLAY")
        style.ApplyTextRole(empty, "metadata")
        empty:SetPoint("TOP", list, "TOP", 0, -45)
        local page, tiles, matches = 1, {}, {}
        local indexedLocale, indexedMain, terms = nil, nil, {}
        local dragging
        local function finish()
            if dragging then
                dragging:SetScript("OnUpdate", nil)
                dragging:SetAlpha(1)
                dragging = nil
                route:ClearCatalogTarget()
            end
        end
        route.cancelCatalogDrag = finish
        local function refresh()
            if not list:IsShown() or dragging then return end
            hidden:SetText(L("Hidden rows"))
            all:SetText(L("All") .. "  >")
            markChoice(hidden, route:IncludeHidden(), "field")
            local raw = input:GetText()
            if not addon.dbRuntime.IsCleanType(raw, "string") then return end
            local query = ui.StatsQuery(raw)
            hint:SetText(raw == "" and L("Search stats") or "")
            if raw == "" then clear:Hide() else clear:Show() end
            wipe(matches)
            local main, locale = ui.StatSearchMain(), runtime.locale()
            if indexedLocale ~= locale or indexedMain ~= main then
                indexedLocale, indexedMain = locale, main
                for _, id in ipairs(model.catalogIDs) do
                    terms[id] = ui.StatSearchTerms(id, model.ids[id], locale, main)
                end
            end
            local words = ui.SearchWords(query)
            for _, id in ipairs(model.catalogIDs) do
                local custom = route:CustomName(id)
                local key = custom and terms[id] .. "\0" .. ui.StatsSearchKey(custom) or terms[id]
                if ui.MatchesSearch(words, key) then matches[#matches + 1] = id end
            end
            local pages = math.max(1, math.ceil(#matches / #tiles))
            page = math.max(1, math.min(page, pages))
            empty:SetText(#matches == 0 and L("No matching stats") or "")
            pageText:SetText(pages > 1 and page .. " / " .. pages or "")
            if pages > 1 then prev:Show(); nextPage:Show() else prev:Hide(); nextPage:Hide() end
            style.SetControlBlocked(prev, "dependency", page == 1)
            style.SetControlBlocked(nextPage, "dependency", page == pages)
            for index, tile in ipairs(tiles) do
                local id = matches[(page - 1) * #tiles + index]
                tile.id = id
                if id then
                    tile:Show()
                    local on = enabled(route, id)
                    style.StyleAlias(tile.statsProText, route:CustomName(id), "controlMetadata")
                    tile:SetText((on and "–  " or "+  ") .. statName(route, id))
                    markChoice(tile, on)
                else tile:Hide() end
            end
        end
        local function stillListed(id)
            if not id or not list:IsVisible() then return false end
            if indexedMain == ui.StatSearchMain() and indexedLocale == runtime.locale() then return true end
            refresh()
            for _, match in ipairs(matches) do
                if match == id then return true end
            end
            return false
        end
        for i = 1, 6 do
            local half = math.floor((width + 6) / 2)
            local tile = button(list, "Stat" .. i, (i - 1) % 2 * half, -28 - math.floor((i - 1) / 2) * 27, half - 6, 24)
            tiles[i] = tile
            tile:SetText("+")
            style.RegisterDraftControl(tile)
            tile.statsProText:SetJustifyH("LEFT")
            tile:RegisterForDrag("LeftButton")
            local samePress = ui.BindResultPress(tile, function() return tile.id end)
            tile:SetScript("OnClick", function()
                if not samePress() or tile.dragged then return end
                input:ClearFocus()
                local id = tile.id
                if stillListed(id) and tile.id == id then toggle(route, id) end
            end)
            tile:HookScript("OnMouseDown", function() tile.dragged = nil end)
            tile:SetScript("OnDragStart", function()
                local id = tile.id
                if dragging or not samePress(true) or not stillListed(id) or tile.id ~= id then return end
                input:ClearFocus()
                tile.dragged, dragging = id, tile
                tile:SetAlpha(0.55)
                style.HideControlTooltip(tile)
                tile:SetScript("OnUpdate", function(_, elapsed) route:CatalogTarget(elapsed, tile.dragged) end)
            end)
            tile:SetScript("OnDragStop", function()
                if dragging ~= tile then return end
                local panel, target, after = route:CatalogTarget(0, tile.dragged)
                finish()
                if panel and stillListed(tile.dragged) then toggle(route, tile.dragged, panel, target, after) end
            end)
            style.AttachTooltip(tile, function()
                if tile.id then return statName(route, tile.id), L("Click to toggle or drag onto the panel.") end
            end)
        end
        local function reset()
            input:SetText("")
            page = 1
            refresh()
            input:SetFocus()
        end
        clear:SetScript("OnClick", reset)
        input:SetScript("OnTextChanged", function() page = 1; refresh() end)
        input:SetScript("OnEscapePressed", function()
            input:ClearFocus()
            list:Hide()
            route.refresh(route:Get("displayMode"))
        end)
        input:SetScript("OnEnterPressed", function()
            local id = #matches == 1 and matches[1] or nil
            if stillListed(id) and #matches == 1 then toggle(route, id) end
            input:ClearFocus()
        end)
        list:SetScript("OnHide", function() finish(); input:ClearFocus() end)
        prev:SetScript("OnClick", function() input:ClearFocus(); page = page - 1; refresh() end)
        nextPage:SetScript("OnClick", function() input:ClearFocus(); page = page + 1; refresh() end)
        return list, refresh, reset
    end

    local options = {
        { value = "always", label = "Always" }, { value = "combat", label = "In combat" },
        { value = "rest", label = "Out of combat" }, { value = "dungeon", label = "Dungeon" },
        { value = "raid", label = "Raid" }, { value = "pvp", label = "Arena / BG" },
    }
    -- One toolbar follows the editor while the top of a long board scrolls
    -- out of view. Moving this child never changes the scroll child's extent.
    local function rowTools(setup, route, width)
        local context = addon.settingsUI.context
        local scroll = context.scrollFrame
        local tools = CreateFrame("Frame", "StatsProLayoutRowTools", setup)
        tools:SetSize(width, actionHeight)
        -- Float above the scrolling rows and below the footer (+16) and Profiles (+20).
        tools:SetFrameLevel(context.frame:GetFrameLevel() + 13)
        tools:EnableMouse(true)
        route.AttachWheel(tools)
        local backdrop = tools:CreateTexture(nil, "BACKGROUND")
        style.SetTextureSurfaceColor(backdrop, "raised", 1)
        backdrop:SetPoint("TOPLEFT", -3, 3)
        backdrop:SetPoint("BOTTOMRIGHT", 3, -3)
        local function place()
            if not setup:IsVisible() then return end
            local value = scroll:GetVerticalScroll()
            if not addon.IsCleanFiniteNumber(value) then return end
            local edge = setup:GetHeight() + context.layoutEditorParent:GetHeight() - actionHeight - 23
            local offset = value > edge and actionTop or math.max(actionTop, math.floor(value) - 5)
            if tools.offset == offset then return end
            tools.offset = offset
            tools:ClearAllPoints()
            tools:SetPoint("TOPLEFT", 0, -offset)
            if offset > actionTop then backdrop:Show() else backdrop:Hide() end
        end
        tools:SetPoint("TOPLEFT", 0, -actionTop)
        backdrop:Hide()
        tools:HookScript("OnShow", place)
        scroll:HookScript("OnVerticalScroll", place)
        context.layoutEditorParent:HookScript("OnSizeChanged", place)
        setup:HookScript("OnSizeChanged", place)
        return tools
    end
    function model.BuildCatalogue(setup, route, modes, resize)
        local width, icons = setup:GetWidth(), {}
        local function modeText(mode)
            if mode == "split" then return L("Two panels") end
            if mode == "sectioned" then return L("One panel, grouped") end
            if mode == "horizontal" then return L("Wrap to fit") end
            if mode == "grid" then return L("Two columns") end
            return L("One panel")
        end
        local modePitch = (width + 4) / #modes
        for index, option in ipairs(modes) do
            local icon = button(setup, "Mode" .. index, (index - 1) * modePitch, 0, modePitch - 4, modeHeight)
            icons[option.value] = icon
            ui.dropdownMenu.ShowLayoutIcon(icon, option.value)
            icon.statsProText:ClearAllPoints()
            icon.statsProText:SetPoint("CENTER", icon, "TOP", 0, -31)
            icon.statsProText:SetWidth(modePitch - 10)
            icon:SetScript("OnClick", function() route:Set("displayMode", option.value) end)
            style.RegisterDraftControl(icon)
            style.AttachTooltip(icon, function() return style.DisabledControlTooltip(icon) or L(option.label), modeText(option.value) end)
        end
        local projection = model.FlowProjection(setup, route, width)
        local list, refreshList, startSearch = buildList(setup, route, width)
        -- Selection changes must not move Add stats or the row under the pointer.
        -- Colour and label share the left edge, optional actions pack from the right.
        local addWidth, visibilityWidth = 110, 96
        local swatchX, visibilityX = addWidth + 6, width - visibilityWidth
        local styleX, formatX = visibilityX - 31, visibilityX - 90
        local tools = rowTools(setup, route, width)
        local add = button(tools, "Add", 0, 0, addWidth, actionHeight)
        local hint = tools:CreateFontString(nil, "OVERLAY")
        style.ApplyTextRole(hint, "metadata")
        hint:SetPoint("LEFT", add, "RIGHT", 10, 0)
        hint:SetWidth(width - addWidth - 10)
        hint:SetJustifyH("LEFT")
        hint:SetMaxLines(2)
        hint:SetWordWrap(true)
        local fix = button(tools, "RestoreValues", swatchX, 0, width - swatchX, actionHeight)
        fix:SetScript("OnClick", function() route:Set("showPercentage", true) end)
        local hide = button(tools, "HideStat", visibilityX, 0, visibilityWidth, actionHeight)
        local selected, selectedID
        local visual = button(tools, "Style", styleX, 0, 27, actionHeight)
        style.RegisterDraftControl(visual)
        styleTrigger(visual, route, L)
        local swatch = runtime.swatch(tools, nil, swatchX, 0, route)
        local rename = button(tools, "Rename", swatchX, 0, styleX - swatchX, actionHeight, "button")
        rename.statsProText:SetJustifyH("LEFT")
        markChoice(rename, false)
        drawPencil(rename, style)
        rename:SetScript("OnClick", function(self) route:RenameSelected(self) end)
        style.RegisterDraftControl(rename)
        style.AttachTooltip(rename, function() return selected and statName(route, selected), L("Rename") end)
        rename:SetText(L("Rename"))
        function route:ColorTooltip(key)
            if not key then return end
            local names = {}
            for _, id in ipairs(model.catalogIDs) do
                if model.statColors[id] == key then names[#names + 1] = statName(self, id) end
            end
            return L("Stat color"), table.concat(names, "\n")
        end
        style.AttachTooltip(swatch, function() return route:ColorTooltip(swatch.statColor) end)
        function route:ClosePalette()
            if swatch.statsProActive or (self.screenSwatch and self.screenSwatch.statsProActive) then
                ui.CloseColorPicker()
            end
        end
        local function paint(chip)
            local key = chip and chip.statColor
            if key and not chip.statsProActive then
                local c = route:Color(key)
                style.SetSwatchColor(chip, c.r, c.g, c.b)
            end
        end
        function route:RefreshSwatch()
            paint(swatch)
            paint(self.screenSwatch)
        end
        function route:CanFormat(id)
            return rated(id) and self:Get("showRating") and self:Get("showPercentage")
        end
        function route:CycleFormat(id)
            if not self:CanFormat(id) or self:Selected() ~= id then return end
            local f = self:Format(id)
            self:SetFormat(id, (not f and "v") or (f == "v" and "r") or nil)
        end
        function route:FormatCaption(id)
            local f = self:Format(id)
            return f == "r" and "123" or f == "v" and "%" or "123||%"
        end
        function route:FormatTooltip(id)
            local f = id and self:Format(id)
            return L("Value Display"), L(f == "r" and "Rating" or f == "v" and "Percentage" or "Rating and percentage")
        end
        local format
        if not addon.forever.enabled then
            format = button(tools, "Format", formatX, 0, 55, actionHeight)
            style.RegisterDraftControl(format)
            format:SetText("123||%")
            format:SetScript("OnClick", function()
                if not format:IsVisible() or not selected then return end
                route:CycleFormat(selected)
            end)
            style.AttachTooltip(format, function() return route:FormatTooltip(selected) end)
        end
        hide:SetText(L("Hide"))
        fix:SetText(L("Show Percentage"))
        local function ruleOptions()
            local choices = {}
            for _, item in ipairs(options) do choices[#choices + 1] = item end
            if model.ValidRule("damaged", selected) then
                choices[#choices + 1] = { value = "damaged", label = "Gear damaged" }
            end
            local current = model.IsDruid() and addon.forever.ReadCompoundForm() or nil
            local saved = selected and route:Rule(selected)
            if current and current < 100000 then
                choices[#choices + 1] = { value = "form" .. current, label = "Current form", detail = tostring(current) }
            end
            if saved and saved:match("^form") and saved ~= "form" .. tostring(current) then
                choices[#choices + 1] = { value = saved, label = "Form", detail = saved:sub(5) }
            end
            -- Hiding disables the stat. It is an action, never a saved visibility rule.
            choices[#choices + 1] = { value = "hide", label = "Hide" }
            return choices
        end
        local function ruleKey() return (selected and route:Rule(selected)) or "always" end
        local rule, name = ui.CreateSimpleDropdownRow(tools, nil, "StatsProLayoutVisibility", "Always",
            ruleOptions, { padX = 0, y = 1 }, ruleKey,
            function(value)
                if selected and selectedID == selected and #route:SelectedIDs() == 1 then
                    if value == "hide" then
                        route:HideSelection()
                    else
                        if value == "always" then value = nil end
                        route:SetRule(selected, value)
                    end
                end
                CloseDropDownMenus()
            end, nil, visibilityWidth)
        route.ruleControl = rule
        rule:ClearAllPoints()
        -- Account for the native dropdown's 16/8 px horizontal insets.
        rule:SetWidth(visibilityWidth + 24)
        rule:SetPoint("TOPLEFT", visibilityX - 16, 2 + runtime.yOffset)
        style.AttachTooltip(rule.statsProTrigger, function(trigger)
            return style.DisabledControlTooltip(trigger) or trigger.statsProText:GetText(), L("Show or hide this row.")
        end)
        name:ClearAllPoints()
        name:SetPoint("LEFT", add, "RIGHT", 8, 0)
        name:SetWidth(styleX - addWidth - 12)
        name:SetMaxLines(1)
        name:SetWordWrap(false)
        name:SetJustifyH("LEFT")
        hide:SetScript("OnClick", function()
            if selected and hide:IsVisible() then return route:HideSelection() end
        end)
        add:SetScript("OnClick", function()
            if list:IsShown() then
                list:Hide()
            else
                route:CloseStyles()
                list:Show()
                if (tools.offset or actionTop) > actionTop then ui.ScrollToControl(ui.context, setup, 8) end
                startSearch()
            end
            route.refresh(route:Get("displayMode"))
        end)
        style.AttachTooltip(add, function() return L("Add stats"), L("Click to toggle or drag onto the panel.") .. "\n" .. L("Ctrl / Shift to select multiple rows.") end)
        style.RegisterDraftControl(hide)
        style.AttachTooltip(hide, function() return selected and statName(route, selected), L("Hide") end)
        style.RegisterDraftControl(fix)
        local modeLocale
        return function(mode)
            local locale = runtime.locale()
            for value, icon in pairs(icons) do
                if modeLocale ~= locale then icon:SetText(L(model.modeLabels[value])) end
                markChoice(icon, value == mode)
            end
            modeLocale = locale
            add:SetText((list:IsShown() and "–  " or "+  ") .. L("Add stats"))
            markChoice(add, list:IsShown(), "field")
            refreshList()
            local base = listTop + (list:IsShown() and list:GetHeight() + 4 or 0)
            local height = base + projection(mode, base)
            if setup:GetHeight() ~= height then setup:SetHeight(height); resize() end
            local missing = not addon.forever.enabled and not route:Get("showRating") and not route:Get("showPercentage")
            selected = route:Selected()
            if selected then missing = false end
            local count = selected and #route:SelectedIDs() or 0
            if selectedID ~= selected or count > 1 then
                route:ClosePalette()
                if ui.dropdownMenu.openDropdown == rule then ui.dropdownMenu.Hide(addon) end
            end
            selectedID = selected
            if missing then
                fix:SetText(L("Show Percentage"))
                fix:Show()
            else fix:Hide() end
            local single = count == 1
            local showFormat = single and format and route:CanFormat(selected)
            if showFormat then
                format:SetText(route:FormatCaption(selected))
                format:Show()
            elseif format then format:Hide() end
            swatch.statColor = single and model.statColors[selected] or nil
            if swatch.statColor then route:RefreshSwatch(); swatch:Show() else swatch:Hide() end
            local canStyle = selected and (count > 1 or selected ~= "showRepairCost")
            if canStyle then
                markChoice(visual, single and route:Visual(selected) ~= nil, "field")
                visual:Show()
            else visual:Hide() end
            if single then
                local left = swatchX + (swatch.statColor and swatch:GetWidth() + 2 or 0)
                if left ~= rename.startX then
                    rename:ClearAllPoints()
                    rename:SetPoint("TOPLEFT", left, 0)
                    rename.startX = left
                end
                local right = showFormat and formatX or canStyle and styleX or visibilityX
                rename:SetWidth(right - left - 4)
                style.StyleAlias(rename.statsProText, route:CustomName(selected), "button")
                rename:SetText(statName(route, selected))
                rename:Show()
                name:Hide()
                hide:Hide()
                local key = ruleKey()
                for _, option in ipairs(ruleOptions()) do
                    if option.value == key then
                        UIDropDownMenu_SetText(rule, ui.FormatSimpleDropdownOptionText(option))
                        break
                    end
                end
                rule:Show()
            elseif count > 1 then
                rename:Hide()
                rule:Hide()
                style.StyleAlias(name, route:CustomName(selected), "body")
                name:SetText(statName(route, selected) .. "  +" .. (count - 1))
                name:Show()
                hide:SetText(L("Hide"))
                hide:Show()
            else
                rename:Hide()
                name:Hide()
                rule:Hide()
                hide:Hide()
            end
            if not selected and not missing then
                local direct = addon.panelEditRuntime.draftMode
                hint:SetText(L(direct and direct ~= "hidden" and "Drag rows here. Drag the HUD to place it."
                    or "Drag to move. Double-click to rename."))
                hint:Show()
            else hint:Hide() end
        end
    end
end
