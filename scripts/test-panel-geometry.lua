local forever = arg[1] == "forever"
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local hiddenDimension, secretA, secretB = {}, {}, {}
local env, addon, test = fixtures.loadStatsPro("enUS", {
    forever = forever,
    statsProDB = { showRating = true, showPercentage = true },
    issecretvalue = function(value)
        return value == hiddenDimension or value == secretA or value == secretB
    end,
})
env.__fireEvent("PLAYER_ENTERING_WORLD")

local function setMeasure(column, width, height)
    return test.setPanelMeasurementOverride("main", column, width, height or 14)
end
local label = setMeasure("label", 32)
local rating = setMeasure("rating", 30)
local value = setMeasure("value", 35)
local coin = setMeasure("repair", 140)
local repairLabel = setMeasure("repairLabel", 48)
local frame = env.StatsProFrame
local calls, errors = {}, {}

local function watch(object, region, methods)
    for _, name in ipairs(methods) do
        local original = object[name]
        object[name] = function(self, ...)
            local key = region .. "." .. name
            calls[key] = (calls[key] or 0) + 1
            return original(self, ...)
        end
    end
end

watch(frame, "frame", { "SetWidth", "SetHeight", "Show", "Hide" })
for key, region in pairs({ label = label, rating = rating, value = value, coin = coin, repairLabel = repairLabel }) do
    watch(region, key, { "ClearAllPoints", "SetPoint", "SetWidth", "Show", "Hide", "SetText", "GetStringWidth", "GetStringHeight" })
end
watch(repairLabel, "repairLabel", { "GetUnboundedStringWidth" })

local function equal(message, actual, expected)
    if actual ~= expected then
        errors[#errors + 1] = message .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual)
    end
end

local function clickLayout(e, action)
    local button = e["StatsProLayoutEditor" .. action]
    assert(button:IsVisible() and button:IsEnabled(), action .. " unavailable")
    button.scripts.OnClick(button, "LeftButton")
end
-- A non-wrapping FontString can stop at the first newline in the game client.
-- Repair has its own single-line regions. The other columns must allow all rows.
do
    local preview = addon.hudLayout.NewGridMeasurement(frame, "StatsProWrapTest")
    for key, region in pairs({ labelText = label, ratingText = rating, valueText = value,
            repairText = coin, repairLabelText = repairLabel }) do
        local multiline = key ~= "repairText" and key ~= "repairLabelText"
        equal("HUD column permits its rows: " .. key, region.wordWrap, multiline)
        equal("preview column permits its rows: " .. key, preview[key].wordWrap, multiline)
    end
end
local function count(key) return calls[key] or 0 end
local function noAnchorWrites(prefix)
    for _, key in ipairs({ "rating", "value", "coin", "repairLabel" }) do
        equal(prefix .. " " .. key .. " ClearAllPoints", count(key .. ".ClearAllPoints"), 0)
        equal(prefix .. " " .. key .. " SetPoint", count(key .. ".SetPoint"), 0)
    end
end
local function stable(prefix)
    noAnchorWrites(prefix)
    for _, key in ipairs({ "frame.SetWidth", "frame.SetHeight", "frame.Show", "frame.Hide",
        "repairLabel.SetWidth", "repairLabel.Show", "repairLabel.Hide", "coin.Show", "coin.Hide" }) do
        equal(prefix .. " " .. key, count(key), 0)
    end
end
local render = test.renderMainPanelForSmoke
local function renderStats(ratingText, valueText, repairCaption)
    render("Crit:", ratingText, valueText, 1, "coin", repairCaption)
end

-- Model the client that measures only its first line in single-line mode.
-- The old setting moved Repair up beside the second stat even though GetText()
-- still returned every name. Exercise the actual height and repair anchor.
do
    local originalHeight = label.GetStringHeight
    function label:GetStringHeight()
        local _, breaks = self:GetText():gsub("\n", "")
        return self.wordWrap and 14 * (1 + breaks) or 14
    end
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        env.__fireEvent(event)
        render("Agility:\nStamina:\nRanged Crit:", "191\n274\n57", "191\n274\n15%", 3, "coin", "Repair:")
        equal(event .. " all three rows plus repair", frame:GetHeight(), 57)
        equal(event .. " repair follows every row", coin.points[1][5], -43)
    end
    label.GetStringHeight = originalHeight
end

-- A fractional glyph can round up after sizing. Even one long row must fit
-- without displacing Repair or changing the column's logical right edge.
do
    setMeasure("label", 117.25, 14)
    render("Movement Speed:", "", "100%", 1, "coin", "Repair:")
    equal("label absorbs rounding", label:GetWidth() >= 118.25, true)
    equal("right-aligned text retains the measured edge", label.points[1][4] + label:GetWidth(), 117.25)
    equal("cache remains intrinsic", test.panelVisualState().mainCachedLabelW, 117.25)
    setMeasure("label", 32)
end

-- At 125% UI scale, the final baseline can round past the measured height.
-- The text box must absorb that fraction without increasing the HUD footprint.
do
    render("Crit:\nHaste:", "15\n25", "3%\n5%", 2)
    for _, column in ipairs({ label, rating, value }) do
        equal("text stays top aligned", column.points[1][5], 0)
        equal("fractional last baseline fits", (column.points[2][5] or 0) < 0, true)
    end
end

local function labelToRatingGap()
    local state = test.panelVisualState()
    return state.mainFrameWidth + state.mainRatingPoints[1][4]
        - state.mainRenderedRatingW - state.mainRenderedLabelW
end

renderStats("700", "12%", "Repair:")
equal("wide repair row preserves label gap", labelToRatingGap(), 6)
calls = {}
renderStats("701", "13%", "Repair:")
stable("steady clean repair layout")
equal("steady clean text still reaches rating", rating:GetText(), "701")
equal("steady clean text measured", count("rating.GetStringWidth"), 1)

equal("ordinary repair frame height", frame:GetHeight(), 29)
setMeasure("repair", 140, 24)
calls = {}
renderStats("701", "13%", "Repair:")
equal("taller coin fits within clamped frame", frame:GetHeight(), 39)
equal("taller coin resizes frame once", count("frame.SetHeight"), 1)
noAnchorWrites("taller coin retains the top of its row")
calls = {}
renderStats("701", "13%", "Repair:")
stable("steady tall coin")
setMeasure("repair", 140, hiddenDimension)
calls = {}
renderStats("701", "13%", "Repair:")
equal("restricted coin measurement reuses clean height", frame:GetHeight(), 39)
stable("steady restricted tall coin")
setMeasure("repair", 140)
setMeasure("repairLabel", 48, 26)
renderStats("701", "13%", "Repair:")
equal("taller caption fits within clamped frame", frame:GetHeight(), 41)
setMeasure("repairLabel", 48)
renderStats("701", "13%", "Repair:")
equal("repair height shrinks with content", frame:GetHeight(), 29)

setMeasure("rating", hiddenDimension, hiddenDimension)
setMeasure("value", hiddenDimension, hiddenDimension)
renderStats(secretA, secretA, "Repair:")
calls = {}
renderStats(secretB, secretB, "Repair:")
stable("steady restricted repair layout")
equal("restricted geometry preserves label gap", labelToRatingGap(), 6)
equal("new restricted rating delivered live", rating:GetText(), secretB)
equal("new restricted value delivered live", value:GetText(), secretB)
equal("new restricted rating passed through setter", count("rating.SetText"), 1)
equal("new restricted rating still measured", count("rating.GetStringWidth"), 1)
equal("last clean width retained", test.panelVisualState().mainCachedRatingW, 30)
setMeasure("rating", 30)
setMeasure("value", 35)

calls = {}
renderStats("701", "13%", "")
equal("hidden repair caption width", repairLabel:GetWidth(), 0)
equal("hide caption once", count("repairLabel.Hide"), 1)
equal("resize hidden caption once", count("repairLabel.SetWidth"), 1)
equal("already shown coin not shown again", count("coin.Show"), 0)
calls = {}
renderStats("701", "13%", "")
stable("steady hidden repair caption")

calls = {}
render("Crit:", "701", "13%", 1)
equal("disabling repair hides coin once", count("coin.Hide"), 1)
equal("already hidden caption not hidden again", count("repairLabel.Hide"), 0)
equal("normal stats frame width", frame:GetWidth(), 105)
equal("normal stats keep a visible label gap", labelToRatingGap(), 6)
calls = {}
render("Crit:", "702", "14%", 1)
stable("steady without repair")

calls = {}
render("", "", "", 0, "coin", "Repair:")
equal("repair-only coin anchors at top", select(5, coin:GetPoint()), 0)
equal("repair-only caption anchors at top", select(5, repairLabel:GetPoint()), 0)
equal("repair-only preserves separate width", frame:GetWidth(), 190)
equal("repair-only shows coin", count("coin.Show"), 1)
equal("repair-only shows caption", count("repairLabel.Show"), 1)
calls = {}
render("", "", "", 0, "coin", "Repair:")
stable("steady repair-only")

calls = {}
render(nil, nil, nil, 0)
equal("hidden content frame transitions once", count("frame.Hide"), 1)
equal("hide clears repair region intent", coin:IsShown(), false)
equal("hide preserves last clean rating measurement", test.panelVisualState().mainCachedRatingW, 30)
calls = {}
render(nil, nil, nil, 0)
stable("already hidden")
calls = {}
render("", "", "", 0, "coin", "Repair:")
equal("reopening shows frame", count("frame.Show"), 1)
equal("reopening shows coin", count("coin.Show"), 1)
equal("reopening shows label", count("repairLabel.Show"), 1)
equal("reopening refreshes height", count("frame.SetHeight"), 1)
equal("reopening restores coin text", coin:GetText(), "coin")
equal("reopening restores label text", repairLabel:GetText(), "Repair:")
noAnchorWrites("same repair-only anchors after reopening")
equal("reopening keeps existing frame width", count("frame.SetWidth"), 0)

local oldRatingOffset = select(4, rating:GetPoint())
local originalSetPoint = rating.SetPoint
rating.SetPoint = function() error("fixture native anchor failure") end
setMeasure("repair", 180)
local rendered = pcall(render, "", "", "", 0, "coin", "Repair:")
rating.SetPoint = originalSetPoint
equal("changed geometry exercises native failure", rendered, false)
setMeasure("repair", 140)
render("", "", "", 0, "coin", "Repair:")
equal("partial anchor failure can recover prior geometry", select(4, rating:GetPoint()), oldRatingOffset)

do
    local targets = { false, { statKey = "crit" } }
    setMeasure("label", 75, 28)
    render("Strength:\nCrit:", "40\n10%", "", 2, nil, nil, targets)
    local overlay
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.statsProTargetMeta == targets[2] then overlay = child end
    end
    assert(overlay, "the second row must have a hover overlay")
    local previousOffset = select(5, overlay:GetPoint())
    local setHeight = overlay.SetHeight
    overlay.SetHeight = function() error("fixture native hover height failure") end
    setMeasure("label", 75, 40)
    local ok = pcall(render, "Strength:\nCrit:", "40\n10%", "", 2, nil, nil, targets)
    equal("partial row sizing failure reaches the caller", ok, false)
    overlay.SetHeight = setHeight
    setMeasure("label", 75, 28)
    render("Strength:\nCrit:", "40\n10%", "", 2, nil, nil, targets)
    equal("hover overlay returns to its previous row after failed resize", select(5, overlay:GetPoint()), previousOffset)
end

if forever then
    setMeasure("label", 174, 102)
    setMeasure("rating", 0, 102)
    setMeasure("value", 32, 102)
    setMeasure("repairLabel", 54, 17)
    setMeasure("repair", 42, 17)
    render("Intellect:", "", "129.25", 6, "coin", "Repair:")
    local clean = test.panelVisualState()
    setMeasure("rating", hiddenDimension, hiddenDimension)
    setMeasure("value", hiddenDimension, hiddenDimension)
    calls = {}
    render("Intellect:", "", secretA, 6, "coin", "Repair:")
    local restricted = test.panelVisualState()
    equal("restricted empty rating column claims no width", restricted.mainRenderedRatingW, 0)
    equal("protected value keeps its known clean width", restricted.mainRenderedValueW, 32)
    equal("protected values keep HUD width", restricted.mainFrameWidth, clean.mainFrameWidth)
    equal("protected values keep HUD height", restricted.mainFrameHeight, clean.mainFrameHeight)
    stable("clean to protected update")
    equal("protected text still reaches the live column", value:GetText(), secretA)
    setMeasure("rating", 0, 102)
    setMeasure("value", 30, 102)
    render("Intellect:", "", "71.13", 6, "coin", "Repair:")
    equal("next clean reading can resize the value column", test.panelVisualState().mainRenderedValueW, 30)

    -- The last clean measurement may be narrower than the visible combat text.
    -- Compute the gap from the actual glyph width, rather than the cached width.
    local function visibleGap(region, measuredGlyphWidth)
        local edge, _, _, offset = region:GetPoint()
        local left = edge == "TOPLEFT" and offset or frame:GetWidth() + offset - measuredGlyphWidth
        return left - test.panelVisualState().mainRenderedLabelW
    end
    local settings = test.profileState().settings
    for _, showRating in ipairs({ true, false }) do
        settings.showRating = showRating
        test.cacheSettings()
        local column = showRating and "value" or "rating"
        local region = showRating and value or rating
        local function renderHaste(text)
            render("Ranged Haste:", showRating and "" or text, showRating and text or "", 1, "coin", "Repair:")
        end
        setMeasure("label", 174)
        setMeasure(column, 44)
        renderHaste("25.00%")
        equal(column .. " clean value leaves the full label gap", visibleGap(region, 44), 6)
        local cleanWidth = frame:GetWidth()

        setMeasure(column, hiddenDimension)
        renderHaste("125.00%")
        equal(column .. " wider combat text leaves the full label gap", visibleGap(region, 58), 6)
        equal(column .. " protected measurement keeps the HUD width", frame:GetWidth(), cleanWidth)

        setMeasure(column, 0)
        renderHaste("125.00%")
        equal(column .. " zero-width combat reading preserves the HUD width", frame:GetWidth(), cleanWidth)
        equal(column .. " zero-width combat reading leaves the full label gap", visibleGap(region, 58), 6)

        setMeasure(column, 44)
        renderHaste("25.00%")
        equal(column .. " leaving combat restores the clean value", region:GetText(), "25.00%")
        equal(column .. " leaving combat leaves the full label gap", visibleGap(region, 44), 6)
    end
    settings.showRating = true
    test.cacheSettings()
end

do
    setMeasure("label", 22)
    setMeasure("rating", 22)
    setMeasure("value", 8)
    setMeasure("repairLabel", 38)
    for _, anchor in ipairs({ "TOPLEFT", "TOP", "TOPRIGHT" }) do
        frame:ClearAllPoints()
        frame:SetPoint(anchor, env.UIParent, anchor, 30, -18)
        render("Crit:", "1", "2%", 1)
        equal(anchor .. " short stats have the minimum panel width", frame:GetWidth(), 80)
        local statGap = labelToRatingGap()
        for _, case in ipairs({
            { "unavailable", "—", 30, 80 },
            { "plain", "1 Gold 23 Silver 45 Copper", 100, 140 },
            { "texture", "coin", 80, 120 },
            { "hidden", "", 0, 80 },
        }) do
            local name, repair, repairWidth, frameWidth = unpack(case)
            local label = repair ~= "" and "Repair:" or nil
            local prefix = anchor .. " " .. name
            setMeasure("repair", repairWidth)
            render("Crit:", "1", "2%", 1, repair, label)
            equal(prefix .. " keeps the stat column gap", labelToRatingGap(), statGap)
            equal(prefix .. " uses the visible repair width only", frame:GetWidth(), frameWidth)
            equal(prefix .. " keeps the configured frame anchor", frame:GetPoint(), anchor)
            equal(prefix .. " keeps the saved horizontal offset", select(4, frame:GetPoint()), 30)
            equal(prefix .. " repair region visibility follows payload", coin:IsShown(), repair ~= "")
        end
    end
end

do
    local reads, formattedAmount
    reads = 0
    local sizeEnv, sizeAddon, sizeTest = fixtures.loadStatsPro("enUS", {
        forever = forever,
        statsProDB = { showDurability = true, showRepairCost = true, fontSize = 14 },
        getInventoryItemDurability = function(slot)
            reads = reads + 1
            if slot == 1 then return 75, 100 end
        end,
        getTooltipInventoryItem = function() return { repairCost = 12345 } end,
    })
    sizeEnv.GetCoinTextureString = nil
    sizeEnv.C_CurrencyInfo = { GetCoinText = function(amount)
        formattedAmount = amount
        return "1 Gold 23 Silver 45 Copper"
    end }
    sizeEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    sizeAddon:OpenConfigMenu()
    local repair = sizeTest.panelFontState().mainFontRegions[4]
    local initialReads = reads
    for _, size in ipairs({ 32, 8 }) do
        sizeEnv.StatsProFontSlider:SetValue(size)
        equal("reflow applies actual repair font size", select(2, repair:GetFont()), size)
        equal("reflow preserves exact plain repair text", repair:GetText(), "1 Gold 23 Silver 45 Copper")
        equal("reflow reuses the confirmed amount", formattedAmount, 12345)
        equal("reflow does not rescan inventory", reads, initialReads)
    end
end

for _, mode in ipairs({ "flat", "split", "horizontal", "grid" }) do
    local available, equippedID, amount = true, 6001, 12345
    local inventoryReads, tooltipReads = 0, 0
    local refreshEnv, refreshAddon, refreshTest = fixtures.loadStatsPro("enUS", {
        forever = forever,
        statsProDB = {
            showDurability = true, showRepairCost = true, fontSize = 14,
            displayMode = mode, splitRepairCost = mode == "split",
        },
        getInventoryItemDurability = function(slot)
            inventoryReads = inventoryReads + 1
            if slot == 1 and available then return 75, 100 end
        end,
        getTooltipInventoryItem = function()
            tooltipReads = tooltipReads + 1
            if amount then return { repairCost = amount } end
        end,
    })
    refreshEnv.GetInventoryItemID = function(_, slot) return slot == 1 and equippedID or nil end
    local model = refreshAddon.hudLayout
    local live, render = {}, model.RenderFlow
    if model.IsFlow(mode) then
        model.RenderFlow = function(panel, bucket)
            if panel.frame == refreshEnv.StatsProFrame then live.panel = panel end
            return render(panel, bucket)
        end
        if mode == "grid" then
            local layout = model.Default()
            layout.order = { "showRepairCost", "showDurability" }
            refreshEnv.StatsProDB.hudLayout = model.Encode(layout)
        end
    end
    refreshEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    refreshAddon:OpenConfigMenu()
    local fonts = refreshTest.panelFontState()
    local repair = (mode == "split" and fonts.sideFontRegions or fonts.mainFontRegions)[4]
    local otherRepair = (mode == "split" and fonts.mainFontRegions or fonts.sideFontRegions)[4]
    if model.IsFlow(mode) then
        model.RenderFlow = render
        local tiles = assert(live.panel and live.panel.flowTiles, "missing live flow tiles")
        local index = mode == "grid" and 1 or #tiles
        repair = tiles[index].v
    end
    local function reflow(size, message, shown, text)
        local beforeInventory, beforeTooltip = inventoryReads, tooltipReads
        refreshEnv.StatsProFontSlider:SetValue(size)
        local prefix = mode .. " " .. message
        equal(prefix .. " repair visibility", repair:IsShown() and (not model.IsFlow(mode) or repair.statsProID == "showRepairCost"), shown)
        if text then equal(prefix .. " repair text", repair:GetText(), text) end
        equal(prefix .. " other panel has no repair", otherRepair:IsShown(), false)
        equal(prefix .. " reflow reads no inventory", inventoryReads, beforeInventory)
        equal(prefix .. " reflow reads no tooltip", tooltipReads, beforeTooltip)
    end

    equal(mode .. " initially shows the confirmed price", repair:GetText(), "coin:12345:14")
    equippedID, available = 6002, false
    refreshEnv.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
    if mode ~= "grid" then reflow(18, "dirty equipment", true, "—") end
    refreshEnv.__fireEvent("AUCTION_HOUSE_SHOW")
    reflow(21, "dirty equipment at auction", false)
    if mode == "grid" then
        equal("the next stat fills the vacated first tile", repair.statsProID, "showDurability")
    end
    available, amount = true, 23456
    refreshEnv.__fireEvent("AUCTION_HOUSE_CLOSED")
    reflow(22, "closing auction defers read and reveal", false)
    equal(mode .. " coalesced update succeeds", refreshAddon:RunUpdateStatsSafe(), true)
    equal(mode .. " coalesced update reveals repair", repair:IsShown(), true)
    equal(mode .. " coalesced update reveals current exact price", repair:GetText(), "coin:23456:22")

    amount = nil
    refreshEnv.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    reflow(24, "dirty durability", true, "—")
    amount = 34567
    equal(mode .. " later durability update succeeds", refreshAddon:RunUpdateStatsSafe(), true)
    equal(mode .. " later durability update shows current price", repair:GetText(), "coin:34567:24")
end

-- Reformatting during an auction cannot leave a placeholder, orphaned
-- category or empty side panel when the quote is no longer reliable.
for _, mode in ipairs({ "flat", "sectioned", "split", "grid", "horizontal" }) do
    for _, style in ipairs({ "full", "short" }) do
        for _, reordered in ipairs({ false, true }) do
            local e, a, t = fixtures.loadStatsPro("enUS", {
                forever = forever, statsProDB = {},
                getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
                getTooltipInventoryItem = function() return { repairCost = 12345 } end,
            })
            local itemID = 6001
            e.GetInventoryItemID = function(_, slot) if slot == 1 then return itemID end end
            e.__fireEvent("PLAYER_ENTERING_WORLD")
            local db = t.profileState().settings
            db.displayMode, db.labelStyle, db.splitSectionHeaders = mode, style, true
            db.showDurability, db.showRepairCost, db.showItemLevel = reordered, true, false
            db.splitDurability, db.splitRepairCost, db.splitDefensive = true, true, false
            if reordered then
                local layout = a.hudLayout.Default()
                layout.order = { "showRepairCost", "showDurability" }
                db.hudLayout = a.hudLayout.Encode(layout)
            end
            t.cacheSettings()
            assert(a:RunUpdateStatsSafe())
            a:OpenConfigMenu()
            local side = mode == "split"
            local function geometry()
                local state = t.panelVisualState()
                if side then return state.sideShown and state.sideFrameHeight or 0 end
                return e.StatsProFrame:IsShown() and e.StatsProFrame:GetHeight() or 0
            end
            assert(geometry() > 0)
            itemID = 6002
            e.C_TooltipInfo.GetInventoryItem = function() return {} end
            e.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
            e.__fireEvent("AUCTION_HOUSE_SHOW")
            e.StatsProFontSlider:SetValue(21)
            local immediate = geometry()
            assert(a:RunUpdateStatsSafe())
            equal("the replacement has no quote during the auction", a.durabilityRuntime.GetRepairCostText(), "")
            equal(mode .. " " .. style .. " immediate repair removal, reordered=" .. tostring(reordered),
                immediate, geometry())
        end
    end
end

do
    local available = true
    local auctionEnv, _, auctionTest = fixtures.loadStatsPro("enUS", {
        forever = forever,
        statsProDB = {
            displayMode = "sectioned", showRepairCost = true,
            showDurability = false, showItemLevel = false,
        },
        getInventoryItemDurability = function(slot)
            if slot == 1 and available then return 75, 100 end
        end,
        getTooltipInventoryItem = function() return { repairCost = 12345 } end,
    })
    auctionEnv.GetInventoryItemID = function(_, slot) return slot == 1 and 6001 or nil end
    auctionEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = auctionTest.profileState().settings
    settings.showRepairCost, settings.showDurability = true, false
    auctionTest.cacheSettings()
    local ticker
    for _, frame in ipairs(auctionEnv.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then
            ticker = frame
            break
        end
    end
    assert(ticker, "expected the HUD update ticker")
    ticker.scripts.OnUpdate(ticker, 1)
    local regions = auctionTest.panelFontState().mainFontRegions
    equal("sectioned repair starts with the Gear heading", regions[1]:GetText():find("Gear", 1, true) ~= nil, true)
    available = false
    auctionEnv.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1)
    auctionEnv.__fireEvent("AUCTION_HOUSE_SHOW")
    ticker.scripts.OnUpdate(ticker, 0.001)
    equal("the first auction frame hides pending repair", regions[4]:IsShown(), false)
    local visibleLabel = auctionEnv.StatsProFrame:IsShown() and regions[1]:GetText() or ""
    equal("the first auction frame removes the empty Gear heading", visibleLabel:find("Gear", 1, true), nil)
end

for _, mode in ipairs({ "recovered", "superseded", "exhausted" }) do
    local guid, guidReads, rejected = nil, 0, 0
    local profileEnv, _, profileTest = fixtures.loadStatsPro("enUS", {
        forever = forever,
        specIndex = 1, specID = 73, specRole = "TANK",
        unitGUID = function()
            guidReads = guidReads + 1
            return guid
        end,
    })
    local after = profileEnv.C_Timer.After
    profileEnv.C_Timer.After = function(delay, callback)
        if delay == 0.25 or delay == 0.5 or delay == 0.75 then
            rejected = rejected + 1
            -- Simulate native registration that accepts a callback before throwing.
            if mode ~= "exhausted" then after(delay, callback) end
            error("context timer is temporarily unavailable")
        end
        return after(delay, callback)
    end
    local ticker
    for _, candidate in ipairs(profileEnv.__frames) do
        if candidate.scripts and type(candidate.scripts.OnUpdate) == "function" then
            ticker = candidate
            break
        end
    end
    assert(ticker, "expected the persistent StatsPro ticker")
    local function tick(elapsed)
        ticker.scripts.OnUpdate(ticker, elapsed)
    end
    profileEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local profile = profileTest.profileRuntimeState()
    equal(mode .. " starts with a rejected native context timer", rejected, 1)
    equal(mode .. " bootstrap waits while player context is unresolved", profile.pendingResolution, true)
    equal(mode .. " the failed native callback no longer owns the retry", profile.contextRetryScheduled, false)
    equal(mode .. " bootstrap HUD remains hidden initially", profileEnv.StatsProFrame:IsShown(), false)
    local reads = guidReads
    if mode ~= "exhausted" then guid = "Player-Timer-Recovery" end
    profileEnv.__flushTimers()
    equal(mode .. " a partially registered callback cannot resolve its stale request", guidReads, reads)
    tick(0.1)
    tick(0.1)
    equal(mode .. " fallback never rereads context before its normal delay", guidReads, reads)
    if mode == "superseded" then
        profileEnv.__fireEvent("UNIT_NAME_UPDATE", "player")
        profileEnv.__flushTimers()
        equal("new native request resolves bootstrap before the stale fallback", profileEnv.StatsProFrame:IsShown(), true)
        reads = guidReads
        tick(0.1)
        equal("superseded fallback cannot reread the new context", guidReads, reads)
    elseif mode == "recovered" then
        tick(0.1)
        equal("one transient timer failure recovers without a new event", profileEnv.StatsProFrame:IsShown(), true)
        equal("fallback completes profile resolution", profileTest.profileRuntimeState().pendingResolution, false)
    else
        for _ = 1, 30 do tick(0.1) end
        equal("persistent timer failure retains the original bounded retry count", rejected, 3)
        equal("persistent failure keeps the unresolved HUD hidden", profileEnv.StatsProFrame:IsShown(), false)
        reads = guidReads
        tick(10)
        equal("exhausted fallback performs no additional reads", guidReads, reads)
    end
end

if forever then
    local protectedLevel = {}
    local readable = true
    local function readItemLevel()
        if readable then return 115, 90 end
        return 115, protectedLevel
    end
    local gearEnv, gearAddon, gearTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        foreverAPIs = { GetAverageItemLevel = readItemLevel },
        issecretvalue = function(value) return rawequal(value, protectedLevel) end,
    })
    gearEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = gearTest.profileState().settings
    for _, rows in pairs(gearAddon.forever.rows) do
        for _, row in ipairs(rows) do settings[row.showKey] = false end
    end
    settings.showOffensive, settings.showDefensive, settings.showTertiary = false, false, false
    settings.showDurability, settings.showRepairCost, settings.showItemLevel = false, false, true
    settings.labelStyle, settings.splitItemLevel, settings.showPercentage = "full", true, true
    local function plain(text)
        return (text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("||", "|"))
    end
    local function currentColumns(mode)
        local state = gearTest.panelVisualState()
        if mode == "split" then return state.sideRatingText, state.sideValueText end
        return state.mainRatingText, state.mainValueText
    end
    for _, mode in ipairs({ "flat", "sectioned", "split" }) do
        for _, showRating in ipairs({ true, false }) do
            settings.displayMode, settings.showRating = mode, showRating
            gearTest.cacheSettings()
            readable = true
            gearEnv.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
            equal(mode .. " readable item level updates", gearAddon:RunUpdateStatsSafe(), true)
            local rating, value = currentColumns(mode)
            local populated, empty = value, rating
            if not showRating then populated, empty = rating, value end
            equal(mode .. " item-level pair reaches the actual HUD", plain(populated):find("90|115", 1, true) ~= nil, true)
            equal(mode .. " equipped item-level alert stays visible", populated:find("|cffff333390|r", 1, true) ~= nil, true)
            equal(mode .. " item levels share one value column", empty, "")
            local panelName = mode == "split" and "side" or "main"
            for index, target in ipairs(gearTest.panelTooltipState(panelName).lastTargetRows) do
                if type(target) == "table" and target.key == "ItemLevel" then
                    gearTest.firePanelTooltipOverlayForSmoke(panelName, index, "OnEnter")
                    break
                end
            end
            local tooltip = gearEnv.StatsProTargetTooltip
            equal(mode .. " item-level tooltip header shows both live readings", tooltip.lines[1].right, "90 / 115")

            readable = false
            gearEnv.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
            equal(mode .. " restricted item level updates", gearAddon:RunUpdateStatsSafe(), true)
            rating, value = currentColumns(mode)
            populated = showRating and value or rating
            equal(mode .. " both stale item levels stay visible", plain(populated):match("[^\n]+$"), "90|115")
            equal(mode .. " stale item levels have no warning", populated:find("|cffff3333", 1, true), nil)
            equal(mode .. " the open tooltip header keeps both readings", tooltip.lines[1].right, "90 / 115")
            equal(mode .. " stale tooltip status remains visible", tooltip.lines[2].left, "Last reliable reading")
            equal(mode .. " stale equipped detail has no parentheses", tooltip.lines[3].right, "90")
            equal(mode .. " stale overall detail has no parentheses", tooltip.lines[4].right, "115")
        end
    end
end

if forever then
    local hoverEnv, hoverAddon, hoverTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        foreverAPIs = { UnitStat = function() return 0, 130, 0, 0 end },
    })
    hoverEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = hoverTest.profileState().settings
    for _, rows in pairs(hoverAddon.forever.rows) do
        for _, row in ipairs(rows) do settings[row.showKey] = false end
    end
    settings.showStrength, settings.showAgility = true, true
    settings.showItemLevel, settings.showDurability, settings.showRepairCost = false, false, false
    settings.displayMode = "flat"
    settings.isLocked = false
    hoverTest.cacheSettings()
    hoverAddon.forever.BuildStatTooltip = function(_, add) add("Audit detail", "1") end
    equal("both edge-anchor fixture rows render", hoverAddon:RunUpdateStatsSafe(), true)
    local right = 995
    hoverEnv.StatsProFrame.GetRight = function() return right end
    hoverEnv.StatsProFrame.GetEffectiveScale = function() return 1 end
    hoverEnv.UIParent.GetEffectiveScale = function() return 1 end
    hoverEnv.UIParent:SetWidth(1000)
    hoverTest.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    local tooltip = hoverEnv.StatsProTargetTooltip
    equal("first row opens toward the viewport interior", tooltip:GetPoint(), "TOPRIGHT")
    hoverTest.fireMainPanelTooltipOverlayForSmoke(1, "OnLeave")

    right = nil
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnEnter")
    equal("unavailable geometry uses the default anchor", tooltip:GetPoint(), "TOPLEFT")
    hoverTest.fireMainPanelTooltipOverlayForSmoke(2, "OnLeave")

    right = 995
    hoverTest.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    equal("returning to the first row reapplies its inward anchor", tooltip:GetPoint(), "TOPRIGHT")

    local after = hoverEnv.C_Timer.After
    local failedRelease
    hoverEnv.C_Timer.After = function(_, callback)
        failedRelease = callback
        error("drag guard timer unavailable")
    end
    hoverTest.fireMainPanelTooltipOverlayForSmoke(1, "OnDragStart")
    equal("starting the drag guards hover", hoverTest.panelTooltipState("main").wasDragging, true)
    equal("timer rejection is contained by drag stop",
        pcall(hoverTest.fireMainPanelTooltipOverlayForSmoke, 1, "OnDragStop"), true)
    hoverEnv.C_Timer.After = after
    equal("timer rejection cannot keep hover guarded", hoverTest.panelTooltipState("main").wasDragging, false)
    hoverTest.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    equal("hover reopens after guard timer rejection", tooltip:IsShown(), true)

    hoverTest.fireMainPanelTooltipOverlayForSmoke(1, "OnDragStart")
    failedRelease()
    equal("obsolete partial timer cannot release a newer drag", hoverTest.panelTooltipState("main").wasDragging, true)
    hoverTest.fireMainPanelTooltipOverlayForSmoke(1, "OnDragStop")
    hoverEnv.__flushTimers()
    equal("normal drag stop releases the live guard", hoverTest.panelTooltipState("main").wasDragging, false)
end

if forever then
    local fontEnv, fontAddon, fontTest = fixtures.loadStatsPro("enUS", {
        forever = true,
        statsProDB = { dbVersion = 9, forceLocale = "ruRU" },
    })
    fontEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local detailCount = 1
    fontAddon.forever.BuildStatTooltip = function(_, add)
        for index = 1, detailCount do add("Extra tooltip line " .. index) end
    end
    local tooltip = fontAddon.archonTargets.GetTooltip()
    local originalSetFont = tooltip.headerProbe.SetFont
    originalSetFont(tooltip.headerProbe, "WrongLatin.ttf", 12, "")
    local attempts = 0
    local function hover()
        for index, meta in ipairs(fontTest.mainPanelTooltipState().lastTargetRows) do
            if type(meta) == "table" then
                return fontTest.fireMainPanelTooltipOverlayForSmoke(index, "OnEnter")
            end
        end
        error("expected a visible Forever tooltip row")
    end

    local setHeaderFont = function(self, ...)
        attempts = attempts + 1
        if attempts == 1 then return false end
        return originalSetFont(self, ...)
    end
    tooltip.headerProbe.SetFont = function(self, ...) return setHeaderFont(self, ...) end
    hover()
    equal("partial tooltip font application leaves locale unconfirmed", tooltip.statLocale, nil)
    equal("the initially unavailable tooltip header font retains its previous path",
        tooltip.headerProbe:GetFont(), "WrongLatin.ttf")
    hover()
    equal("immediate hover does not repeat the failed native font call", attempts, 1)
    fontEnv.__flushTimers()
    hover()
    equal("tooltip font recovers on a later attempt", attempts, 2)
    equal("only a confirmed font settles the tooltip locale", tooltip.statLocale, "ruRU")
    equal("the recovered header uses the measured tooltip font", tooltip.headerProbe:GetFont(), tooltip.statFont)

    local originalCreate = tooltip.CreateFontString
    local nextRegion
    tooltip.CreateFontString = function(self, ...)
        local region = originalCreate(self, ...)
        if not nextRegion then
            nextRegion = region
            local setFont = region.SetFont
            setFont(region, "WrongLatin.ttf", 12, "")
            region.SetFont = function(frame, ...)
                region.SetFont = setFont
                error("late tooltip font unavailable")
            end
        end
        return region
    end
    detailCount = 12
    equal("a new tooltip FontString failure does not escape the hover handler", pcall(hover), true)
    equal("a new unconfirmed region reopens font application", tooltip.statLocale, nil)
    hover()
    equal("later layout reconciles the new region", tooltip.statLocale, "ruRU")
    equal("new tooltip region uses the confirmed font", nextRegion:GetFont(), tooltip.statFont)

    tooltip.statLocale = nil
    attempts = 0
    setHeaderFont = function()
        attempts = attempts + 1
        error("persistent tooltip header failure")
    end
    originalSetFont(tooltip.headerProbe, "WrongLatin.ttf", 12, "")
    for _ = 1, 12 do
        equal("persistent font failure never escapes hover", pcall(hover), true)
        fontEnv.__flushTimers()
    end
    equal("persistent tooltip font failures exhaust bounded attempts",
        attempts, #fontAddon.fontRuntime.pendingRetryDelays + 1)
    equal("an unresolved tooltip font does not confirm a locale", tooltip.statLocale, nil)
    setHeaderFont = originalSetFont
    hover()
    equal("ordinary hover cannot reopen exhausted font attempts", tooltip.statLocale, nil)
    fontEnv.__fireEvent("ADDON_LOADED", "AntraktFonts")
    equal("provider arrival reconciles on the regular update", fontAddon:RunUpdateStatsSafe(), true)
    hover()
    equal("catalog reconciliation reopens the same-locale font", tooltip.statLocale, "ruRU")
    equal("catalog recovery applies the expected header font", tooltip.headerProbe:GetFont(), tooltip.statFont)

    tooltip.statLocale = nil
    originalSetFont(tooltip.headerProbe, "WrongLatin.ttf", 12, "")
    setHeaderFont = function() return false end
    for _ = 1, 12 do
        hover()
        fontEnv.__flushTimers()
    end
    equal("the same locale may exhaust again under a new failure", tooltip.statLocale, nil)
    setHeaderFont = originalSetFont
    fontEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    hover()
    equal("entering world reopens a late tooltip font recovery", tooltip.statLocale, "ruRU")
    equal("world recovery applies the expected header font", tooltip.headerProbe:GetFont(), tooltip.statFont)
end

do
    local price = 12345
    local function loadSplitRepair()
        return fixtures.loadStatsPro("enUS", {
            forever = forever,
            statsProDB = {
                dbVersion = 9, displayMode = "split", showDurability = true,
                showRepairCost = true, splitRepairCost = true, fontSize = 14,
            },
            getInventoryItemDurability = function(slot)
                if slot == 1 then return 75, 100 end
            end,
            getTooltipInventoryItem = function() return { repairCost = price } end,
        })
    end

    local gearEnv, gearAddon, gearTest = loadSplitRepair()
    local mainLabel = gearTest.setPanelMeasurementOverride("main", "label", 500, 48)
    local sideRepair = gearTest.panelFontState().sideFontRegions[4]
    gearEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    equal("valid label width is cached", gearTest.panelVisualState().mainCachedLabelW, 500)
    equal("split repair starts with the original price", sideRepair:GetText(), "coin:12345:14")
    local originalWidth, originalHeight = mainLabel.GetUnboundedStringWidth, mainLabel.GetStringHeight
    for index, failure in ipairs({
        { "throwing", function() error("native measurement unavailable") end },
        { "NaN", function() return 0 / 0 end },
        { "infinite", function() return math.huge end },
        { "incorrect type", function() return "500" end },
        { "negative", function() return -1 end },
    }) do
        local name, measure = unpack(failure)
        mainLabel.GetUnboundedStringWidth, mainLabel.GetStringHeight = measure, measure
        price = 23456 + index
        gearEnv.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        equal(name .. " measurement does not abort either panel", gearAddon:RunUpdateStatsSafe(), true)
        local state = gearTest.panelVisualState()
        equal(name .. " measurement keeps the last clean width", state.mainCachedLabelW, 500)
        equal(name .. " measurement uses the last clean width", state.mainRenderedLabelW, 500)
        equal(name .. " measurement keeps the last clean height", state.mainCachedLabelH, 48)
        equal(name .. " measurement still renders current split repair", sideRepair:GetText(), "coin:" .. price .. ":14")
    end
    mainLabel.GetUnboundedStringWidth, mainLabel.GetStringHeight = originalWidth, originalHeight
    gearTest.setPanelMeasurementOverride("main", "label", 240, 31)
    equal("valid measurement still succeeds after repeated failures", gearAddon:RunUpdateStatsSafe(), true)
    equal("a later clean width replaces the previous cache", gearTest.panelVisualState().mainCachedLabelW, 240)

    local coldEnv, coldAddon, coldTest = loadSplitRepair()
    local coldLabel = coldTest.setPanelMeasurementOverride("main", "label", nil, nil)
    coldLabel.GetUnboundedStringWidth = function() error("cold native width unavailable") end
    coldLabel.GetStringHeight = function() return math.huge end
    coldEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    equal("cold measurement failure still renders", coldAddon:RunUpdateStatsSafe(), true)
    local cold = coldTest.panelVisualState()
    equal("cold unavailable width uses the conservative font-size fallback", cold.mainRenderedLabelW, 14 * 8)
    equal("cold width estimate does not masquerade as a clean cache", cold.mainCachedLabelW, nil)
    equal("cold height estimate does not masquerade as a clean cache", cold.mainCachedLabelH, nil)
    equal("cold fallback does not stop the split repair row",
        coldTest.panelFontState().sideFontRegions[4]:GetText(), "coin:" .. price .. ":14")
end

do
    local inCombat = false
    local restrictedDimension = {}
    local function loadViewport(width, height, settings)
        local testEnv, testAddon, view = fixtures.loadStatsPro("enUS", {
            forever = forever, uiParentWidth = width, uiParentHeight = height,
            inCombatLockdown = function() return inCombat end,
            issecretvalue = function(value) return value == restrictedDimension end,
            statsProDB = settings,
            unitGUID = function() return "Player-ViewportFit" end,
            specIndex = 1, specID = 64,
            getInventoryItemDurability = function(slot)
                if slot == 1 then return 60, 100 end
            end,
        })
        testEnv.__fireEvent("PLAYER_ENTERING_WORLD")
        return testEnv, testAddon, view
    end
    local viewportEnv, viewportAddon, view = loadViewport(1280, 960, {
        fontSize = 32, scale = 2, xOfs = 25, yOfs = 30,
        displayMode = "split", showDurability = true, splitDurability = true,
    })
    local main, side = viewportEnv.StatsProFrame, viewportEnv.StatsProDefensiveFrame
    local function renderDense(view, width)
        view.setPanelMeasurementOverride("main", "label", width or 200, 384)
        view.setPanelMeasurementOverride("main", "rating", 75, 384)
        view.setPanelMeasurementOverride("main", "value", 65, 384)
        view.renderMainPanelForSmoke("Stats:", "150", "10.0%", 12)
    end
    local function physicalOffset(frame)
        local _, _, _, x = frame:GetPoint()
        return x * frame:GetScale()
    end
    local function resize(width, height)
        viewportEnv.UIParent:SetSize(width, height)
        viewportEnv.__fireEvent("DISPLAY_SIZE_CHANGED")
        viewportEnv.__flushTimers(0)
    end
    local function near(actual, want)
        return math.abs(actual - want) < 0.000001
    end
    -- Entering the world can expose an empty or stale viewport with no
    -- follow-up size event. Exercise delayed bootstrap and the last retry.
    for _, ready in ipairs({ false, true }) do
        inCombat = not ready
        local game, product, profile = loadViewport(ready and 1280 or 0, ready and 960 or 0, {
            fontSize = 32, scale = 2, xOfs = 25, yOfs = 30,
        })
        if inCombat then
            inCombat = false
            game.__fireEvent("PLAYER_REGEN_ENABLED")
        end
        product:OpenConfigMenu()
        local panel, editor = game.StatsProFrame, game.StatsProConfigFrame
        local function settle()
            for _, frame in ipairs(game.__frames) do
                if frame.scripts and frame.scripts.OnUpdate then
                    frame.scripts.OnUpdate(frame, .25)
                    return
                end
            end
            error("HUD ticker not found")
        end
        renderDense(profile)
        if not ready then
            settle()
            game.__flushTimers(0)
            game.__flushNextTimer(.1)
        end
        game.UIParent:SetSize(390, 330)
        if ready then settle() end
        game.__flushTimers(.1)
        renderDense(profile)
        equal("late viewport fits HUD", panel:GetHeight() * panel:GetScale() <= 330.001
            and panel:GetWidth() * panel:GetScale() <= 390.001, true)
        equal("late viewport fits the open editor", editor:IsVisible() and editor:GetWidth() * editor:GetScale() <= 390.001
            and editor:GetHeight() * editor:GetScale() <= 330.001, true)
        equal("late viewport keeps saved size and offset", profile.getDB("scale") == 2
            and profile.getDB("xOfs") == 25 and near(physicalOffset(panel), 50), true)
        game.UIParent:SetSize(1280, 960)
        game.__fireEvent("PLAYER_ENTERING_WORLD")
        settle()
        game.__flushTimers(.1)
        renderDense(profile)
        equal("next world restores the requested scale", panel:GetScale(), 2)
    end

    view.setPanelMeasurementOverride("side", "label", 40, 32)
    view.setPanelMeasurementOverride("side", "rating", 24, 32)
    view.setPanelMeasurementOverride("side", "value", 25, 32)
    view.setPanelMeasurementOverride("side", "repair", 35, 32)
    view.setPanelMeasurementOverride("side", "repairLabel", 34, 32)
    viewportAddon:RunUpdateStatsSafe()
    renderDense(view)
    equal("wide viewport uses the saved scale", main:GetScale(), 2)
    equal("split durability starts visible at requested scale", side:IsShown() and side:GetScale(), 2)
    resize(640, 360)
    equal("dense stat rows fit the narrow viewport", near(main:GetHeight() * main:GetScale(), 360), true)
    equal("only the overflowing panel shrinks", side:GetScale(), 2)
    equal("viewport fit preserves the physical anchor", near(physicalOffset(main), 50), true)
    equal("viewport fit leaves saved zoom and position unchanged", view.getDB("scale") == 2
        and view.getDB("xOfs") == 25, true)

    local nativeWidth = viewportEnv.UIParent.GetWidth
    viewportEnv.UIParent.GetWidth = function() return restrictedDimension end
    local fittedScale = main:GetScale()
    resize(280, 330)
    equal("restricted viewport sample preserves the last clean cap", main:GetScale(), fittedScale)
    viewportEnv.UIParent.GetWidth = nativeWidth
    viewportEnv.__flushTimers(0.1)
    equal("settled viewport applies both constraints", near(main:GetWidth() * main:GetScale(), 280), true)

    local oldGetPoint = main.GetPoint
    local fittedBeforePartial = main:GetScale()
    main.GetPoint = function(frame)
        local point, ownerFrame, relativePoint = oldGetPoint(frame)
        return point, ownerFrame, relativePoint, nil, 30
    end
    resize(240, 320)
    equal("a partial anchor defers scale projection", main:GetScale(), fittedBeforePartial)
    main.GetPoint = oldGetPoint
    viewportEnv.__flushTimers(0.1)
    equal("the settled anchor applies the cap exactly once", near(main:GetWidth() * main:GetScale(), 240)
        and near(physicalOffset(main), 50), true)

    -- The viewport may settle before the panel anchor. A failure during
    -- the second pass gets one last chance, not an unbounded timer chain.
    local reads = 0
    local function delayedAnchor(panel)
        reads = reads + 1
        if reads <= 2 then return nil end
        return oldGetPoint(panel)
    end
    main.GetPoint = delayedAnchor
    resize(210, 300)
    viewportEnv.__flushTimers(.1)
    main.GetPoint = oldGetPoint
    equal("a late clean anchor fits without another display event",
        reads == 3 and near(main:GetWidth() * main:GetScale(), 210) and near(physicalOffset(main), 50), true)

    local nativeScale, failed = main.SetScale, 0
    local previous = main:GetScale()
    main.SetScale = function(frame, scale)
        nativeScale(frame, scale)
        if scale ~= previous then
            failed = failed + 1
            error("scale adjustment rejected")
        end
    end
    resize(200, 300)
    viewportEnv.__flushTimers(.1)
    main.SetScale = nativeScale
    equal("a persistent fit failure is bounded", failed, 3)
    equal("a rejected cap restores the previous size and anchor",
        main:GetScale() == previous and near(physicalOffset(main), 50), true)
    resize(280, 330)
    equal("a new display event can still fit the panel",
        near(main:GetWidth() * main:GetScale(), 280) and near(physicalOffset(main), 50), true)

    for _, mode in ipairs({ "horizontal", "grid" }) do
        local game, product = loadViewport(1280, 960, {
            fontSize = 32, scale = 2, xOfs = 25, yOfs = 30, displayMode = mode,
        })
        product:RunUpdateStatsSafe()
        local panel = game.StatsProFrame
        local get = panel.GetPoint
        panel.GetPoint = function() return nil end
        game.UIParent:SetSize(360, 280)
        game.__fireEvent("DISPLAY_SIZE_CHANGED")
        game.__flushTimers(0)
        assert(game.__flushNextTimer(.1))
        equal(mode .. " holds the previous cap without a readable anchor",
            panel:GetWidth() * panel:GetScale() > 360 or panel:GetHeight() * panel:GetScale() > 280, true)
        panel.GetPoint = get
        game.__flushTimers(.1)
        equal(mode .. " wraps and settles after a late anchor",
            panel:GetWidth() * panel:GetScale() <= 360.001 and panel:GetHeight() * panel:GetScale() <= 280.001
                and near(physicalOffset(panel), 50), true)
    end

    viewportAddon:OpenConfigMenu()
    local ui = viewportAddon.settingsUI.context
    equal("HUD editor opens first", ui.frame.activeTabIndex, 2)
    -- Check before the next stat tick. The on-screen editor must fit at the
    -- same time as the live frame, including when a previous cap is removed.
    local draft = viewportEnv.StatsProHUDMainDraft
    resize(140, 160)
    equal("draft shrinks with the viewport", near(draft:GetWidth() * draft:GetScale(), 140), true)
    viewportEnv.UIParent:SetSize(280, 330)
    viewportEnv.__fireEvent("UI_SCALE_CHANGED")
    viewportEnv.__flushTimers(0)
    equal("draft expands with the viewport", near(draft:GetWidth() * draft:GetScale(), 280), true)
    equal("viewport changes alone do not edit the profile", ui.layoutDraft:IsDirty(), false)
    -- Apply remeasures the live rows. Freeze the same row set for the
    -- before/after comparison (Forever has no synthetic rating column).
    assert(viewportAddon:RunUpdateStatsSafe())
    local slider = viewportEnv.StatsProScaleSlider
    local sideSetScale = side.SetScale
    local rejectNextScale = true
    side.SetScale = function(panel, scale)
        sideSetScale(panel, scale)
        if rejectNextScale then
            rejectNextScale = false
            error("native scale rejected after applying")
        end
    end
    local priorScale = main:GetScale()
    slider:SetValue(1.8)
    equal("zoom waits for Apply", view.getDB("scale") == 2 and rejectNextScale, true)
    clickLayout(viewportEnv, "apply")
    equal("failed zoom preserves each panel's previous effective scale",
        not rejectNextScale and main:GetScale() == priorScale and side:GetScale() == 2, true)
    equal("failed zoom preserves physical anchor, saved scale and pending edit", near(physicalOffset(main), 50)
        and view.getDB("scale") == 2 and slider:GetValue() == 1.8 and ui.layoutDraft:IsDirty(), true)
    clickLayout(viewportEnv, "apply")
    equal("retry commits requested zoom with main still capped",
        view.getDB("scale") == 1.8 and main:GetScale() == priorScale and side:GetScale() == 1.8, true)
    slider:SetValue(2)
    clickLayout(viewportEnv, "apply")

    -- Direct dragging belongs to the live panel outside the editor. Its
    -- position still joins the shared draft while Settings is open.
    ui.switchToTab(1)
    equal("All stats restores the live HUD", not viewportEnv.StatsProHUDMainDraft:IsVisible()
        and main:GetAlpha() > 0, true)
    ui.switchToTab(3)
    local priorY = view.getDB("yOfs")
    main.scripts.OnDragStart(main)
    resize(210, 220)
    equal("resizing does not interrupt the native drag", main.moving and main:GetScale() == priorScale, true)
    main:ClearAllPoints()
    main:SetPoint("CENTER", viewportEnv.UIParent, "CENTER", 90 / priorScale, 30 / priorScale)
    main.scripts.OnDragStop(main)
    equal("dropping applies the latest viewport without shifting the anchor",
        near(main:GetHeight() * main:GetScale(), 220) and near(physicalOffset(main), 90), true)
    equal("a drop in Appearance leaves the profile untouched", near(view.getDB("xOfs"), 25)
        and view.getDB("yOfs") == priorY and ui.layoutDraft:IsDirty(), true)
    clickLayout(viewportEnv, "apply")
    equal("Apply saves offsets in the requested scale's coordinates",
        near(view.getDB("xOfs"), 45) and near(view.getDB("yOfs"), 15), true)

    inCombat = true
    viewportEnv.__fireEvent("PLAYER_REGEN_DISABLED")
    renderDense(view, 460)
    equal("long combat rows stay within the observed viewport", near(main:GetWidth() * main:GetScale(), 210), true)
    equal("combat geometry leaves the saved position intact", near(view.getDB("xOfs"), 45), true)
    inCombat = false
    viewportEnv.__fireEvent("PLAYER_REGEN_ENABLED")
    viewportEnv.__fireEvent("PLAYER_LOGOUT")
    local reopenedEnv, _, reopened = loadViewport(210, 220, viewportEnv.StatsProDB)
    renderDense(reopened, 460)
    equal("reload preserves the fitted anchor and saved zoom",
        near(physicalOffset(reopenedEnv.StatsProFrame), 90) and reopened.getDB("scale") == 2, true)

    local replacement = view.copyDefaults()
    replacement.scale, replacement.fontSize, replacement.xOfs = 0.8, 32, 30
    rejectNextScale = true
    local replaced = view.profileOps.importAndAssign(replacement)
    equal("failed profile apply preserves fitted zoom and anchor", not replaced and view.getDB("scale") == 2
        and near(physicalOffset(main), 90), true)
    side.SetScale = sideSetScale
    resize(1280, 960)
    equal("widening restores requested zoom and physical anchor",
        main:GetScale() == 2 and near(physicalOffset(main), 90), true)
    equal("retry applies the incoming profile's zoom and anchor", view.profileOps.importAndAssign(replacement)
        and main:GetScale() == 0.8 and near(physicalOffset(main), 24), true)
end

if not forever then
    local edgeEnv, edgeAddon = fixtures.loadStatsPro("enUS")
    edgeEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local rootFrame, edgePanel = edgeEnv.UIParent, edgeEnv.StatsProFrame
    rootFrame:SetSize(800, 600)
    rootFrame.GetEffectiveScale = function() return 1 end
    edgePanel.GetLeft = function() return 680 end
    local rejectRightEdge = false
    edgePanel.GetRight = function()
        if rejectRightEdge then error("fixture native edge read failure") end
        return 790
    end
    edgePanel.GetEffectiveScale = function() return 1 end
    local edgeRow = edgeEnv.CreateFrame("Button", nil, edgePanel)
    local meta = { statKey = "haste", target = 3820, current = 1550, delta = -2270 }
    assert(edgeAddon.archonTargets.ShowTooltip(edgeRow, meta))
    local tooltip = edgeAddon.archonTargets.GetTooltip()
    local function checkAnchor(expectedPoint, expectedRelativePoint)
        local point, relative, relativePoint = tooltip:GetPoint()
        equal("Retail tooltip anchors on the side with room", point, expectedPoint)
        equal("Retail tooltip remains aligned with the panel", relative, edgePanel)
        equal("Retail tooltip uses the corresponding panel edge", relativePoint, expectedRelativePoint)
        equal("Retail tooltip retains its hovered row owner", tooltip:GetOwner(), edgeRow)
    end
    checkAnchor("TOPRIGHT", "TOPLEFT")
    rootFrame:SetSize(1600, 800)
    edgeEnv.__fireEvent("DISPLAY_SIZE_CHANGED")
    rejectRightEdge = true
    local readOK, shown = pcall(edgeAddon.archonTargets.ShowTooltip, edgeRow, meta)
    equal("failed geometry read leaves the tooltip visible", readOK and shown, true)
    checkAnchor("TOPRIGHT", "TOPLEFT")
    rejectRightEdge = false
    assert(edgeAddon.archonTargets.ShowTooltip(edgeRow, meta))
    checkAnchor("TOPLEFT", "TOPRIGHT")
end

do
    local moveEnv, _, moveTest = fixtures.loadStatsPro("enUS", {
        forever = forever, statsProDB = { showRating = true, showPercentage = true },
    })
    moveEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = moveTest.profileState().settings
    local labelRegion = moveTest.setPanelMeasurementOverride("main", "label", 32, 14)
    local ratingRegion = moveTest.setPanelMeasurementOverride("main", "rating", 30, 14)
    local valueRegion = moveTest.setPanelMeasurementOverride("main", "value", 35, 14)
    local function renderWithLayout(layout, ratingText, valueText)
        db.hudLayout = layout
        moveTest.cacheSettings()
        moveTest.renderMainPanelForSmoke("Haste:", ratingText, valueText, 1)
    end
    local function left(region, width)
        local anchor, _, _, offset = region:GetPoint()
        if anchor == "TOPRIGHT" then return moveEnv.StatsProFrame:GetWidth() + offset - width end
        return offset
    end
    if not forever then
        renderWithLayout("", "971", "28.3%")
        local ratingX, valueX = left(ratingRegion, 30), left(valueRegion, 35)
        renderWithLayout("R:0:6::12,-20,35", "971", "28.3%")
        equal("custom label x", left(labelRegion, 32) + labelRegion:GetWidth() - 32, 12)
        equal("custom rating x", left(ratingRegion, 30), ratingX - 20)
        equal("custom percentage x", left(valueRegion, 35), valueX + 35)
        equal("HUD bounds contain the shifted percentage", moveEnv.StatsProFrame:GetWidth(), valueX + 35 + 35)
        db.showRating = false
    end
    renderWithLayout("", forever and "" or "28.3%", forever and "28.3%" or "")
    local region, width = forever and valueRegion or ratingRegion, forever and 35 or 30
    local x = left(region, width)
    renderWithLayout("R:0:6::0,0,-18", forever and "" or "28.3%", forever and "28.3%" or "")
    equal("the visible single number follows its own column", left(region, width), x - 18)
    renderWithLayout("", forever and "" or "28.3%", forever and "28.3%" or "")
    equal("reset returns to the original number position", left(region, width), x)
end

-- Both clients must continue forwarding each new restricted value while an
-- individual stat is moved, without masking its siblings or changing its bounds.
do
    local db = test.profileState().settings
    db.showRating, db.showPercentage = true, true
    db.hudLayout = "R:0:6:|showStamina.v.16.0g"
    test.cacheSettings()
    setMeasure("label", 32, 14)
    setMeasure("rating", 30, 14)
    setMeasure("value", 35, 14)
    setMeasure("repair", 140, 14)
    local lifted
    local createRegion = frame.CreateFontString
    frame.CreateFontString = function(owner, ...)
        local region = createRegion(owner, ...)
        lifted = region
        return region
    end
    local bucket = { labels = { "Stamina:" }, ratings = { forever and "" or "30" },
        layoutIDs = { "showStamina" } }
    bucket.values = { secretA }
    bucket.repairStr, bucket.repairLabelStr = "Repair cost", "Repair:"
    render("Stamina:", bucket.ratings[1], "35", 1, bucket.repairStr, bucket.repairLabelStr)
    local height, width = frame:GetHeight(), frame:GetWidth()
    render("Stamina:", bucket.ratings[1], secretA, 1, bucket.repairStr, bucket.repairLabelStr, nil, bucket)
    equal("the first protected value reaches its moved region", lifted:GetText(), secretA)
    equal("the original position is masked", value:GetText(), "\194\160")
    local x, y = select(4, lifted:GetPoint())
    equal("the moved value stays on its row", y, 0)
    equal("the moved value does not change HUD width", frame:GetWidth(), width)
    bucket.values[1] = secretB
    render("Stamina:", bucket.ratings[1], secretB, 1, bucket.repairStr, bucket.repairLabelStr, nil, bucket)
    equal("the next protected value also reaches the moved region", lifted:GetText(), secretB)
    equal("protected refresh preserves the free position", select(4, lifted:GetPoint()), x)
    equal("protected refresh preserves the frame height", frame:GetHeight(), height)
    db.hudLayout = "R:0:6:|showStamina.v.160.0g"
    test.cacheSettings()
    render("Stamina:", bucket.ratings[1], secretB, 1, bucket.repairStr, bucket.repairLabelStr, nil, bucket)
    equal("an out-of-bounds move falls back to the original live value", value:GetText(), secretB)
    equal("the rejected move preserves width", frame:GetWidth(), width)
    db.hudLayout = nil
    test.cacheSettings()
    render("Stamina:", bucket.ratings[1], "35", 1)
    equal("reset hides the pooled moved region", lifted:IsShown(), false)
    equal("reset returns text to the normal column", value:GetText(), "35")
end

-- A leftward shift accepted by an older wide editor must not cover the
-- compact HUD label. Also reject an imported position across the value column.
if not forever then
    local db = test.profileState().settings
    db.showRating, db.showPercentage = true, true
    local bucket = { labels = { "Crit:" }, ratings = { "649 |" }, values = { "21.1%" },
        layoutIDs = { "showCrit" } }
    for _, offset in ipairs({ -48, 16 }) do
        db.hudLayout = string.format("R:0:6:|showCrit.r.%d.0g", offset)
        test.cacheSettings()
        render(bucket.labels[1], bucket.ratings[1], bucket.values[1], 1, nil, nil, nil, bucket)
        equal("unsafe saved rating remains in its normal column", rating:GetText(), "649 |")
        equal("unsafe saved rating leaves the original label intact", label:GetText(), "Crit:")
    end
end

do
    local model = addon.hudLayout
    local geometry = {
        pitch = 10, width = 100, lastRow = 3, repairRow = 3, repairY = 21,
        repairLabel = 10, repairWidth = 0,
        columns = {
            { x = 0, width = 10, align = "LEFT", lines = { "A", "B" } },
            { x = 16, width = 10, align = "LEFT" },
            { x = 32, width = 10, align = "LEFT", lines = { "", "C" } },
        },
    }
    local bucket = {
        layoutIDs = { "showStamina", "showItemLevel" },
        repairLabelStr = "Repair",
    }
    local layout = model.Default()
    layout.cells = {
        showStamina = { l = { x = 0, y = 1, grid = true } },
        showItemLevel = { l = { x = 16, y = 0, grid = true } },
        showRepairCost = { l = { x = 32, y = -2, grid = true } },
    }
    local positions = model.ResolveCells(bucket, layout, geometry)
    equal("a cell can move into a slot vacated by a later cell", positions.showStamina.l.y, 10)
    equal("the later cell keeps its edited slot", positions.showItemLevel.l.x, 16)
    equal("repair moves to the target row without its old gap", positions.showRepairCost.l.y, 0)
    equal("repair does not collide with the next row after moving", positions.showRepairCost.l.x, 32)

    layout.cells.showItemLevel.l.x = 32
    positions = model.ResolveCells(bucket, layout, geometry)
    equal("the later cell reverts when its destination is occupied", positions.showItemLevel.l.x, 0)
    equal("fallback rechecks a move into the later cell's original slot", positions.showStamina.l.y, 0)

    layout.cells = { showStamina = { l = { x = 16, y = 2, grid = true } } }
    positions = model.ResolveCells(bucket, layout, geometry)
    equal("a stat dropped beside repair uses the actual repair row position", positions.showStamina.l.y, 21)

    bucket.layoutIDs = { "showStamina", false, "showItemLevel" }
    geometry.lastRow, geometry.repairRow, geometry.repairY = 4, 4, 31
    geometry.columns[1].lines = { "A", "Heading", "B" }
    layout.cells.showStamina.l = { x = 16, y = 1, grid = true }
    positions = model.ResolveCells(bucket, layout, geometry)
    equal("a saved grid offset cannot land on a section header", positions.showStamina.l.y, 0)
    equal("a rejected header destination preserves the original tab stop", positions.showStamina.l.x, 0)

    -- Inline repair has an invisible label placeholder which spans the stat
    -- column. Its separate short caption still leaves space for another cell.
    geometry.lastRow, geometry.repairRow, geometry.repairY = 3, 2, 10
    geometry.columns[1].width = 28
    geometry.columns[1].lines = { "A", "\194\160", "B" }
    positions = model.ResolveCells(bucket, layout, geometry)
    equal("inline repair's blank line does not block a free destination", positions.showStamina.l.y, 10)
end

-- The drag handle moves the live frame. During layout editing, the visible
-- outlines follow projected panels whose sizes and scales can differ.
do
    local shift, combat = false, false
    local function stat(_, id) return 20, 20 + id end
    local e, a, t = fixtures.loadStatsPro("enUS", {
        statsProDB = { scale = 1.5, point = "TOPRIGHT", relativePoint = "TOPRIGHT",
            defensive_point = "TOPRIGHT", defensive_relativePoint = "TOPRIGHT" },
        forever = forever, unitStat = stat, foreverAPIs = { UnitStat = stat },
        issecretvalue = function(v) return v == 401.4 end,
        inCombatLockdown = function() return combat end,
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
    })
    local root, main = e.UIParent, e.StatsProFrame
    root:SetSize(1200, 800)
    root.GetEffectiveScale = function() return .75 end
    e.IsShiftKeyDown = function() return shift end
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = t.profileState().settings
    for key in pairs(a.hudLayout.ids) do db[key] = false end
    db.displayMode, db.isVisible, db.isLocked, db.scale = "split", true, false, 1.5
    db.showStamina, db.splitCharacter, db.showDurability, db.splitDurability = true, false, true, true
    t.cacheSettings()
    assert(a:RunUpdateStatsSafe())
    a:OpenConfigMenu()
    local ui = a.settingsUI.context
    ui.switchToTab(2)
    local draft, other = e.StatsProHUDMainDraft, e.StatsProHUDSideDraft
    local fire = t.firePanelEditHandleForSmoke
    local side = e.StatsProDefensiveFrame
    local function bounds(f, left, top, w, h, scale)
        f.GetLeft = function() return left / scale end
        f.GetTop = function() return top / scale end
        f.GetWidth = function() return w / scale end
        f.GetHeight = function() return h / scale end
        f.GetEffectiveScale = function() return scale * root:GetEffectiveScale() end
    end
    main.GetEffectiveScale = function(f) return f:GetScale() * root:GetEffectiveScale() end
    side.GetEffectiveScale = main.GetEffectiveScale
    local function releasePoint(f)
        f:ClearAllPoints()
        f:SetPoint("TOPRIGHT", root, "TOPRIGHT", -200, -150)
    end
    local function drag(panel, action)
        fire(panel, action, .016)
    end
    local priorX, priorY
    local function start()
        priorX, priorY = db.xOfs, db.yOfs
        drag("main", "OnDragStart")
        releasePoint(main)
        drag("main", "OnUpdate")
    end
    local function finish(reason, dx, dy)
        drag("main", "OnDragStop")
        local p, owner, rp, x, y = main:GetPoint()
        equal(reason .. " keeps native anchor", p == "TOPRIGHT" and rp == p and owner == root, true)
        equal(reason .. " waits for Apply", db.xOfs == priorX and db.yOfs == priorY, true)
        if not combat and ui.layoutDraft:IsDirty() then clickLayout(e, "apply") end
        equal(reason .. " saves X", math.abs((db.xOfs + 200) * 1.5 - (dx or 0)) < .00001, true)
        equal(reason .. " saves Y", math.abs((db.yOfs + 150) * 1.5 - (dy or 0)) < .00001, true)
        equal(reason .. " shows saved position", db.xOfs == x and db.yOfs == y, true)
    end
    local function findHandle()
        for _, f in ipairs(e.__frames) do
            if f:GetWidth() == 42 and f:GetHeight() == 12 and select(2, f:GetParent():GetPoint()) == draft then
                return f
            end
        end
        error("drag handle not found")
    end
    local handle, lines = findHandle(), {}
    local outline = handle:GetParent()
    local create = outline.CreateTexture
    outline.CreateTexture = function(...)
        local line = create(...)
        lines[#lines + 1] = line
        return line
    end
    local function visibleLines()
        local n = 0
        for _, line in ipairs(lines) do if line:IsVisible() then n = n + 1 end end
        return n
    end
    bounds(draft, 503, 435.5, 200, 80, 1.25)
    bounds(other, 800, 635, 160, 120, .8)
    start()
    equal("both screen center guides flank the text", visibleLines(), 4)
    local function segment(vertical, at, first, last)
        for _, line in ipairs(lines) do
            local _, _, _, x, y = line:GetPoint()
            if line:IsVisible() and math.abs((vertical and x or y) - (at - .5)) < .00001
                and math.abs((vertical and y or x) - first) < .00001
                and math.abs((vertical and line:GetHeight() or line:GetWidth()) - (last - first)) < .00001 then
                return true
            end
        end
        return false
    end
    equal("vertical center leaves the handle clear", segment(true, 600, 0, 343.5)
        and segment(true, 600, 447.5, 800), true)
    equal("horizontal center leaves text clear", segment(false, 400, 0, 491)
        and segment(false, 400, 715, 1200), true)
    equal("the native drag stays free until release", select(4, main:GetPoint()), -200)
    shift = true
    drag("main", "OnUpdate")
    equal("shift dismisses the guides immediately", visibleLines(), 0)
    shift = false
    drag("main", "OnUpdate")
    equal("releasing shift restores both guides", visibleLines(), 4)
    finish("screen center in scaled UI", -3, 4.5)
    equal("dropping removes guides and tick", visibleLines() == 0 and not handle:GetScript("OnUpdate"), true)

    bounds(draft, 763, 632, 200, 80, 1.25)
    start()
    equal("peer guides stop outside both mirrors", visibleLines() == 4 and segment(true, 960, 495, 503)
        and segment(true, 960, 647, 655) and segment(false, 635, 743, 751)
        and segment(false, 635, 975, 983), true)
    finish("match right and top of the other mirror", -3, 3)
    bounds(draft, 800, 598, 200, 80, 1.25)
    start()
    shift = true
    finish("shift pressed just before drop")
    shift = false
    start()
    finish("match left and bottom", 0, -3)
    bounds(draft, 777, 618, 200, 80, 1.25)
    start()
    finish("match both centers", 3, -3)
    bounds(draft, 777, 180, 200, 80, 1.25)
    start()
    equal("guide bridges separated panels without crossing either", segment(true, 880, 192, 503), true)
    finish("match center of a distant peer", 3)
    bounds(draft, 777, 618, 200, 80, 1.25)
    local oldMainX, oldMainY = db.xOfs, db.yOfs
    local oldSideX, oldSideY = db.defensive_xOfs, db.defensive_yOfs
    drag("side", "OnDragStart")
    releasePoint(side)
    drag("side", "OnDragStop")
    equal("side panel waits for Apply", db.defensive_xOfs == oldSideX and db.defensive_yOfs == oldSideY, true)
    clickLayout(e, "apply")
    equal("side panel can align against main", math.abs(db.defensive_xOfs + 202) < .00001
        and math.abs(db.defensive_yOfs + 148) < .00001, true)
    equal("side movement never moves main", oldMainX == db.xOfs and oldMainY == db.yOfs, true)
    other:Hide()
    start()
    finish("hidden target does not attract")
    other:Show()
    bounds(draft, 500, 300, 180, 90, 1.25)
    start()
    equal("distant drag hides both guides", visibleLines(), 0)
    finish("out of range")

    bounds(draft, 503, 435.5, 200, 80, 1.25)
    start()
    local setPoint, rejected = main.SetPoint, false
    main.SetPoint = function(f, ...)
        setPoint(f, ...)
        if not rejected then
            rejected = true
            error("simulated partial rejection of the new point")
        end
    end
    finish("failure restores the native point")
    main.SetPoint = setPoint
    equal("snap attempted before rollback", rejected, true)
    start()
    ui.switchToTab(3)
    equal("leaving Layout immediately removes all guides", visibleLines() == 0 and not handle:GetScript("OnUpdate"), true)
    ui.switchToTab(2)
    finish("a superseded draft ignores late stop")

    t.setPanelMeasurementOverride("main", "label", 100, 640)
    t.renderMainPanelForSmoke("Stats:", "", "30%", 1)
    local cappedScale = main:GetScale()
    equal("native panel is fitted to the viewport", cappedScale < 1.5, true)
    bounds(draft, 503, 280, 200, 80, 1.25)
    start()
    drag("main", "OnDragStop")
    equal("native scale converts the shift", math.abs((select(4, main:GetPoint()) + 200) * cappedScale + 3) < .00001, true)
    equal("capped drop is still pending", db.xOfs == priorX and db.yOfs == priorY, true)
    clickLayout(e, "apply")
    equal("saved offset uses requested scale", math.abs(db.xOfs * 1.5 + 200 * cappedScale + 3) < .00001, true)
    t.setPanelMeasurementOverride("main", "label", 100, 14)
    t.renderMainPanelForSmoke("Stats:", "", "30%", 1)
    ui.frame:Hide()
    e.SlashCmdList.STATSPRO("edit")
    assert(a.hudLayout.canvasActive and draft:IsVisible())
    bounds(draft, 503, 435.5, 200, 80, 1.25)
    start()
    equal("direct HUD editor also offers guides", visibleLines(), 4)
    bounds(draft, 670, 435.5, 200, 80, 1.25)
    finish("drop recomputes current axis only", 0, 4.5)
    bounds(draft, 503, 435.5, 200, 80, 1.25)
    local read = draft.GetLeft
    draft.GetLeft = function() return 401.4 end
    start()
    finish("restricted draft geometry")
    draft.GetLeft = read
    start()
    a.profileRuntime.pendingResolution = true
    drag("main", "OnUpdate")
    equal("pending profile resolution suspends guides", visibleLines(), 0)
    drag("main", "OnDragStop")
    equal("unresolved profile receives no release writes", db.xOfs == priorX and db.yOfs == priorY, true)
    equal("unresolved profile does not move the native anchor", select(4, main:GetPoint()), -200)
    a.profileRuntime.pendingResolution = false
    start()
    combat = true
    e.__fireEvent("PLAYER_REGEN_DISABLED")
    equal("combat interrupts guide painting", visibleLines() == 0 and not handle:GetScript("OnUpdate"), true)
    finish("interrupted gesture ignores late stop")
    combat = false
    e.__fireEvent("PLAYER_REGEN_ENABLED")
    a.hudLayout.ReturnToLayout()
    ui.frame:Hide()
    main.scripts.OnDragStart(main)
    main:ClearAllPoints()
    main:SetPoint("TOPRIGHT", root, "TOPRIGHT", -175, -125)
    main.scripts.OnDragStop(main)
    equal("direct frame dragging outside Settings saves immediately", db.xOfs == -175 and db.yOfs == -125, true)

    local function expectDrop(reason)
        local point, parent, relative, x, y = main:GetPoint()
        equal(reason .. " restores the previous physical drop", not main.moving and point == "TOPRIGHT"
            and parent == root and relative == point and x == -175 and y == -125, true)
        equal(reason .. " leaves the profile unchanged", db.point == "TOPRIGHT" and db.relativePoint == db.point
            and db.xOfs == -175 and db.yOfs == -125, true)
    end
    for _, boundary in ipairs({ "combat", "release before combat event", "lock" }) do
        main.scripts.OnDragStart(main)
        assert(main.moving)
        main:ClearAllPoints()
        main:SetPoint("CENTER", root, "CENTER", 42, -55)
        if boundary ~= "lock" then
            combat = true
            if boundary == "release before combat event" then main.scripts.OnDragStop(main) end
            e.__fireEvent("PLAYER_REGEN_DISABLED")
        else
            db.isLocked = true
            t.cacheSettings()
            a.panelEditRuntime.Refresh()
        end
        expectDrop(boundary)
        combat, db.isLocked = false, false
        if boundary ~= "lock" then e.__fireEvent("PLAYER_REGEN_ENABLED") end
        t.cacheSettings()
        a.panelEditRuntime.Refresh()
        main.scripts.OnDragStop(main)
        expectDrop(boundary .. " followed by a late release")
    end
end

-- Native dragging can switch the attachment corner mid-gesture. An empty
-- split panel uses a placeholder of a different size from its hidden owner.
do
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, unitGUID = function() return "Player-Corner" end, specIndex = 1, specID = 64,
        statsProDB = { scale = 1.5, isVisible = true, isLocked = false, displayMode = "flat",
            defensive_point = "CENTER", defensive_relativePoint = "CENTER" },
    })
    local root, side = e.UIParent, e.StatsProDefensiveFrame
    root:SetSize(1200, 800)
    root.GetEffectiveScale = function() return .75 end
    e.IsShiftKeyDown = function() return true end
    side.GetEffectiveScale = function(f) return f:GetScale() * root:GetEffectiveScale() end
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    a:OpenConfigMenu()
    local ui = a.settingsUI.context
    ui.switchToTab(2)
    assert(ui.layoutDraft:Set("displayMode", "split"))
    assert(a:RunUpdateStatsSafe())
    local other = e.StatsProHUDSideDraft
    assert(other:IsVisible() and not side:IsShown() and other:GetPoint() == "CENTER")
    local w, h = side:GetWidth() - other:GetWidth(), side:GetHeight() - other:GetHeight()
    assert(w ~= 0 and h ~= 0 and side:GetScale() == other:GetScale())
    local fire = t.firePanelEditHandleForSmoke
    fire("side", "OnDragStart")
    side:ClearAllPoints()
    side:SetPoint("TOPLEFT", root, "TOPLEFT", 200, -150)
    assert(a:RunUpdateStatsSafe())
    equal("draft keeps its grip during a native anchor change", other:GetPoint(), "CENTER")
    fire("side", "OnDragStop")
    equal("the draft uses the new corner immediately", other:GetPoint(), "TOPLEFT")
    assert(a:RunUpdateStatsSafe())
    local db = t.profileState().settings
    equal("pending corner does not replace the saved anchor", db.defensive_point, "CENTER")
    clickLayout(e, "apply")
    equal("drop converts a new corner without moving the draft", other:GetPoint() == "TOPLEFT"
        and db.defensive_point == "TOPLEFT" and db.defensive_relativePoint == "TOPLEFT"
        and math.abs(db.defensive_xOfs - 200 - w * .5) < .00001
        and math.abs(db.defensive_yOfs + 150 + h * .5) < .00001, true)
end

-- Moving a short draft to the bottom must not reserve the hidden list's
-- height. Exercise both a real drop and an overshoot at a changed UI scale.
for _, overshoot in ipairs({ 0, 40 }) do
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, unitGUID = function() return "Player-Strip" end, specIndex = 1, specID = 64,
        statsProDB = { isVisible = true, isLocked = false, scale = 1.25, displayMode = "flat",
            point = "BOTTOM", relativePoint = "BOTTOM", xOfs = 0, yOfs = 60 },
    })
    local root, main = e.UIParent, e.StatsProFrame
    root:SetSize(1500, 1000)
    root.GetEffectiveScale = function() return .75 end
    main.GetEffectiveScale = function(f) return f:GetScale() * root:GetEffectiveScale() end
    e.IsShiftKeyDown = function() return true end
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = t.profileState().settings
    for key in pairs(a.hudLayout.ids) do db[key] = false end
    db.showStamina, db.showItemLevel, db.showDurability = true, true, true
    t.cacheSettings()
    assert(a:RunUpdateStatsSafe())
    a:OpenConfigMenu()
    local ui = a.settingsUI.context
    ui.switchToTab(2)
    assert(ui.layoutDraft:Set("displayMode", "horizontal"))
    assert(a:RunUpdateStatsSafe())
    local draft = e.StatsProHUDMainDraft
    e.StatsProLayoutEditorhorizontalWidth:SetValue(1100)
    local oldH, newH = main:GetHeight(), draft:GetHeight()
    assert(oldH > newH and draft:IsClampedToScreen())
    -- The shorter live list is already pinned to its original top. The saved
    -- bottom offset alone no longer describes the visible position.
    local originalPoint, _, originalRelative, originalX, originalY = main:GetPoint()
    assert(originalPoint == "TOP" and originalRelative == "BOTTOM" and originalY > 60)
    local function assertRestored()
        local point, parent, relative, x, y = main:GetPoint()
        assert(db.point == "BOTTOM" and db.yOfs == 60 and main:GetHeight() == oldH)
        assert(point == originalPoint and parent == root and relative == originalRelative
            and x == originalX and y == originalY, "the visible position must match the pre-drag position")
    end
    local row = e.StatsProHUDMainDraftEditRow1
    local function drop(interrupt)
        row.scripts.OnDragStart(row)
        assert(main.moving and not main:IsClampedToScreen())
        t.firePanelEditHandleForSmoke("main", "OnDragStop")
        assert(main.moving, "a late release from the old handle cannot finish the current row drag")
        main:ClearAllPoints()
        main:SetPoint("BOTTOM", root, "BOTTOM", 0, newH - oldH - overshoot)
        if interrupt then
            interrupt()
            assert(not main.moving, "a hidden drag target must not wait for a late mouse release")
        end
        row.scripts.OnDragStop(row)
        assert(not main.moving and db.yOfs == 60)
        if interrupt then assertRestored() end
    end
    drop(function()
        e.__fireEvent("PLAYER_REGEN_DISABLED")
        e.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(a:RunUpdateStatsSafe())
    end)
    drop(function()
        ui.switchToTab(3)
        ui.switchToTab(2)
    end)
    drop(function()
        row:Hide()
        assert(a:RunUpdateStatsSafe())
    end)
    drop()
    clickLayout(e, "undo")
    assertRestored()
    assert(ui.layoutDraft:Get("displayMode") == "horizontal")
    drop()
    clickLayout(e, "apply")
    ui.frame:Hide()
    assert(main:IsClampedToScreen() and db.displayMode == "horizontal")
    assert(math.abs(db.xOfs) < .001, "switching to a wider strip and redoing a drop keeps the horizontal center")
    assert(db.point == "TOP" and math.abs(db.yOfs - newH) < .001,
        "the saved profile itself must preserve the top without a temporary anchor")
    a.profileRuntime.restoreActivePositions()
    assert(a:RunUpdateStatsSafe())
    local anchor, _, relative, offset, y = main:GetPoint()
    assert(math.abs(offset) < .001, "the centered strip stays centered after reloading the saved position")
    local _, vertical = a.positionRuntime.AnchorFractions(anchor)
    assert(relative == "BOTTOM" and math.abs(y - (1 - vertical) * main:GetHeight()) < .001,
        "the visible bottom survives Apply and reloading the saved position")
end

-- Reject the first frame after the candidate profile has been activated.
local function rejectThemeRender(e, a)
    local render, rejected = a.RunUpdateStatsSafe, false
    a.RunUpdateStatsSafe = function(self, ...)
        local ok = render(self, ...)
        if a.profileRuntime.transitioning and not rejected then
            rejected = true
            return false
        end
        return ok
    end
    clickLayout(e, "apply")
    a.RunUpdateStatsSafe = render
    assert(rejected, "the candidate profile must reach the render step")
end

-- A drag can end without OnDragStop. Neither a pending position nor an
-- unfinished gesture may be committed by a close, profile save or logout.
do
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, unitGUID = function() return "Player-Drag" end, specIndex = 1, specID = 64,
        statsProDB = { isVisible = true, isLocked = false, scale = 1,
            point = "TOPLEFT", relativePoint = "TOPLEFT", xOfs = 80, yOfs = -40 },
    })
    local root, main = e.UIParent, e.StatsProFrame
    root:SetSize(1500, 1000)
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = t.profileState().settings
    a:OpenConfigMenu()
    local ui = a.settingsUI.context
    local function expect(label, x, y)
        local _, _, _, px, py = main:GetPoint()
        equal(label .. " leaves the profile untouched", db.xOfs == 80 and db.yOfs == -40, true)
        equal(label .. " keeps the expected position", px == x and py == y and not main.moving, true)
    end
    local function start(x, y)
        t.firePanelEditHandleForSmoke("main", "OnDragStart")
        assert(main.moving)
        main:ClearAllPoints()
        main:SetPoint("TOPLEFT", root, "TOPLEFT", x, y)
    end
    local function stop() t.firePanelEditHandleForSmoke("main", "OnDragStop") end
    start(114, -58)
    ui.frame:Hide()
    stop()
    expect("close during drag", 80, -40)
    a:OpenConfigMenu()
    start(115, -59)
    a.profileRuntime.saveActivePositions(db)
    stop()
    expect("profile save during drag", 80, -40)
    start(120, -60)
    stop()
    start(130, -70)
    stop()
    clickLayout(e, "undo")
    expect("undo the second move", 120, -60)
    clickLayout(e, "redo")
    expect("redo the second move", 130, -70)
    a.profileRuntime.saveActivePositions(db)
    expect("profile save after drag", 130, -70)
    ui.frame:Hide()
    expect("close after drag", 80, -40)
    a:OpenConfigMenu()

    -- Choosing an appearance uses the profile transaction rather than
    -- the ordinary layout Apply path. Both must keep the same screen point.
    start(150, -80)
    stop()
    assert(ui.layoutDraft:Set("scale", 2))
    ui.switchToTab(3)
    assert(a.appearancePresets.StartPreview("compact"))
    t.profileOps.setFailureStage("apply")
    clickLayout(e, "apply")
    t.profileOps.setFailureStage(nil)
    expect("failed theme transaction", 150, -80)

    rejectThemeRender(e, a)
    expect("failed theme render", 150, -80)
    equal("rollback keeps pending movement, zoom and history", ui.layoutDraft:IsDirty()
        and ui.layoutDraft:Get("scale") == 2 and e.StatsProLayoutEditorundo:IsVisible(), true)
    clickLayout(e, "apply")
    db = t.profileState().settings
    equal("theme transaction saves the drop and zoom together", db.scale == 2 and db.xOfs == 75
        and db.yOfs == -40 and a.appearancePresets.CurrentID() == "compact" and not ui.layoutDraft:IsDirty(), true)
    a.profileRuntime.restoreActivePositions()
    equal("theme and zoom preserve the physical drop on reload", main:GetScale() == 2
        and select(4, main:GetPoint()) == 75 and select(5, main:GetPoint()) == -40, true)
    ui.switchToTab(2)
    start(155, -80)
    e.__fireEvent("PLAYER_LOGOUT")
    equal("logout during drag retains the last applied position", db.xOfs == 75 and db.yOfs == -40
        and select(4, main:GetPoint()) == 75 and select(5, main:GetPoint()) == -40 and not main.moving, true)
end

-- Stored offsets are relative to the UI root. A temporary anchor on another
-- widget cannot be replayed as a screen position. A bad read from one panel
-- must not eat the other panel's last valid move on logout.
do
    local restricted, blockPoints = {}, false
    local game, product, api = fixtures.loadStatsPro("enUS", {
        forever = forever, unitGUID = function() return "Player-Anchor" end,
        specIndex = 1, specID = 64,
        issecretvalue = function(value)
            if blockPoints and value == "BOTTOMRIGHT" then error("restriction unavailable") end
            return rawequal(value, restricted) or (blockPoints and value == "BOTTOMLEFT")
        end,
        statsProDB = { isVisible = true, displayMode = "split", point = "TOPLEFT",
            relativePoint = "TOPLEFT", xOfs = 87, yOfs = -180,
            defensive_point = "TOPLEFT", defensive_relativePoint = "TOPLEFT",
            defensive_xOfs = 120, defensive_yOfs = -20 },
    })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    local saved = api.profileState().settings
    local main, side = game.StatsProFrame, game.StatsProDefensiveFrame
    local read = main.GetPoint
    blockPoints = true
    local panel = product.profileRuntime.positionPanels[1]
    panel:LoadPosition({ point = "BOTTOMLEFT", relativePoint = "BOTTOMRIGHT", xOfs = 12, yOfs = -17 })
    blockPoints = false
    local point, _, relativePoint, x, y = main:GetPoint()
    equal("restricted anchor names use defaults without losing clean offsets",
        point == "CENTER" and relativePoint == "CENTER" and x == 12 and y == -17, true)
    panel:LoadPosition()
    local function invalid(reason, getPoint)
        local p, rp, x, y = saved.point, saved.relativePoint, saved.xOfs, saved.yOfs
        main.GetPoint = getPoint
        local ok = pcall(game.__fireEvent, "PLAYER_LOGOUT")
        equal(reason .. " is safe during logout", ok, true)
        equal(reason .. " preserves the entire saved position",
            saved.point == p and saved.relativePoint == rp and saved.xOfs == x and saved.yOfs == y, true)
    end
    invalid("foreign anchor", function() return "LEFT", side, "RIGHT", 45, -32 end)
    invalid("restricted target", function() return "RIGHT", restricted, "LEFT", -51, 22 end)
    invalid("restricted coordinate", function() return "TOP", game.UIParent, "CENTER", 14, restricted end)
    invalid("incomplete tuple", function() return "TOP", game.UIParent, "CENTER", 14 end)
    side:ClearAllPoints()
    side:SetPoint("BOTTOM", game.UIParent, "BOTTOM", 341, 83)
    invalid("native anchor error", function() error("unavailable anchor") end)
    equal("the unaffected side is saved", saved.defensive_point == "BOTTOM"
        and saved.defensive_xOfs == 341 and saved.defensive_yOfs == 83, true)
    main.GetPoint = read
    main:ClearAllPoints()
    main:SetPoint("TOP", game.UIParent, "TOP", 18, -95)
    game.__fireEvent("PLAYER_LOGOUT")
    equal("a clean anchor can be saved after a failed read",
        saved.point == "TOP" and saved.relativePoint == "TOP" and saved.xOfs == 18 and saved.yOfs == -95, true)
end

local function loadPanelPair(x, y)
    local game, product, api = fixtures.loadStatsPro("enUS", {
        forever = forever, unitGUID = function() return "Player-Resize" end,
        specIndex = 1, specID = 64,
        statsProDB = { isVisible = true, isLocked = false, scale = 1, displayMode = "split",
            point = "TOPLEFT", relativePoint = "TOPLEFT", xOfs = x, yOfs = -40,
            defensive_point = "TOPLEFT", defensive_relativePoint = "TOPLEFT",
            defensive_xOfs = 600, defensive_yOfs = y, showDurability = true, splitDurability = true },
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
    })
    local root, main, side = game.UIParent, game.StatsProFrame, game.StatsProDefensiveFrame
    root:SetSize(1250, 960)
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    local function drop(which, panel, x, y, keepMoving)
        api.firePanelEditHandleForSmoke(which, "OnDragStart")
        assert(panel.moving)
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", root, "TOPLEFT", x, y)
        if not keepMoving then api.firePanelEditHandleForSmoke(which, "OnDragStop") end
    end
    return game, product, api, root, main, side, drop
end

local function panelAt(panel, x, y)
    local _, _, _, px, py = panel:GetPoint()
    return x == px and y == py
end

-- A direct (non-editor) drag is committed on logout even when an earlier
-- move came from a larger display. The sibling's fallback remains temporary.
do
    local game, _, api, root, main, side = loadPanelPair(4500, -3400)
    local saved = api.profileState().settings
    assert(main:IsShown() and side:IsShown())
    side.scripts.OnDragStart(side)
    assert(side.moving)
    side:ClearAllPoints()
    side:SetPoint("TOPLEFT", root, "TOPLEFT", 720, -228)
    game.__fireEvent("PLAYER_LOGOUT")
    equal("logout saves a direct side drag over a viewport fallback",
        saved.defensive_xOfs == 720 and saved.defensive_yOfs == -228, true)
    equal("logout preserves the untouched main fallback", saved.xOfs, 4500)
end

-- If a native placement fails, a deferred repaint must follow the latest
-- draft (or saved position). Never write the unaccepted frame on logout.
for _, action in ipairs({ "undo", "redo", "cancel", "close", "combat", "rejectDrop", "superseded", "persistent" }) do
    local game, product, api, _, main, side, drop = loadPanelPair(83, -397)
    product:OpenConfigMenu()
    local saved = api.profileState().settings
    drop("main", main, 115, -75)
    drop("side", side, 710, -240)
    if action == "redo" then clickLayout(game, "undo") end
    if action == "combat" or action == "rejectDrop" then drop("side", side, 780, -230, true) end
    local attempts, get, set = 0, side.GetPoint, side.SetPoint
    side.SetPoint = function(f, ...)
        attempts = attempts + 1
        if attempts == 1 or action == "persistent" then error("native placement unavailable") end
        return set(f, ...)
    end
    local function run()
        if action == "close" or action == "persistent" then
            game.StatsProConfigFrame:Hide()
        elseif action == "combat" then
            game.__fireEvent("PLAYER_REGEN_DISABLED")
            game.__fireEvent("PLAYER_REGEN_ENABLED")
        elseif action == "rejectDrop" then
            side.GetPoint = function() error("anchor unavailable during drop") end
            api.firePanelEditHandleForSmoke("side", "OnDragStop")
            side.GetPoint = get
        elseif action == "superseded" then
            clickLayout(game, "undo")
            clickLayout(game, "redo")
        else
            clickLayout(game, action)
        end
    end
    local ok, err = pcall(run)
    assert(ok, action .. " stopped on a failed native placement: " .. tostring(err))
    game.__flushTimers(.1)
    local discarded = action == "close" or action == "cancel" or action == "persistent"
    if action == "persistent" then
        local count = attempts
        game.__flushTimers(.1)
        equal("position recovery stops retrying", count <= 8 and count == attempts, true)
        -- Even a valid-looking native tuple must not replace the saved
        -- anchor when the last screen restoration failed.
        side.GetPoint = function() return "TOPLEFT", game.UIParent, "TOPLEFT", 710, -240 end
        game.__fireEvent("PLAYER_LOGOUT")
        side.GetPoint = get
        side.SetPoint = set
        game.__fireEvent("DISPLAY_SIZE_CHANGED")
        game.__flushTimers(.1)
    end
    side.SetPoint = set
    equal(action .. " restores the main panel", panelAt(main, discarded and 83 or 115, discarded and -40 or -75), true)
    local reset = action == "undo" or discarded
    equal(action .. " restores the side panel", panelAt(side, reset and 600 or 710, reset and -397 or -240), true)
    equal(action .. " preserves both saved positions",
        saved.xOfs == 83 and saved.yOfs == -40 and saved.defensive_xOfs == 600 and saved.defensive_yOfs == -397, true)
    if action == "undo" then
        clickLayout(game, "redo")
        equal("Redo after recovery restores the right drop", panelAt(side, 710, -240), true)
    end
end

-- A resize must project the position currently being edited. The saved
-- layout may have come from a different monitor, with different valid axes.
do
    local game, product, api, root, main, side, drop = loadPanelPair(4500, -3400)
    product:OpenConfigMenu()
    local saved = api.profileState().settings
    local function resize(w, h, event)
        root:SetSize(w, h)
        game.__fireEvent(event or "DISPLAY_SIZE_CHANGED")
        game.__flushTimers(0)
        game.__flushTimers(.1)
        game.__flushTimers(.2)
    end
    local function draft()
        return panelAt(main, 115, -75) and panelAt(side, 710, -240)
    end
    drop("main", main, 115, -75)
    drop("side", side, 710, -240)
    assert(draft())
    resize(1400, 860)
    equal("draft positions survive a resize over two saved fallbacks", draft(), true)
    equal("resizing leaves both stored offsets alone", saved.xOfs == 4500 and saved.defensive_yOfs == -3400, true)
    clickLayout(game, "undo")
    resize(5000, 4000)
    equal("Undo restores just the saved side position on the larger screen",
        panelAt(main, 115, -75) and panelAt(side, 600, -3400), true)
    clickLayout(game, "redo")
    assert(draft())
    clickLayout(game, "apply")
    equal("Apply saves the two visible drops", saved.xOfs == 115 and saved.defensive_yOfs == -240 and draft(), true)

    local route = product.settingsUI.context.layoutDraft
    drop("main", main, 115, -75)
    drop("side", side, 710, -240)
    equal("dropping a panel in place leaves a clean editor", route:HasActions(), false)
    drop("main", main, 315, -175)
    drop("main", main, 315, -175)
    clickLayout(game, "undo")
    equal("a repeated drop takes one Undo", draft() and not route:IsDirty(), true)
    drop("main", main, 115, -75)
    clickLayout(game, "redo")
    equal("dropping in place keeps Redo available", panelAt(main, 315, -175), true)
    drop("side", side, 812, -280)
    drop("main", main, 115, -75)
    equal("returning one panel keeps the other move", panelAt(side, 812, -280) and route:IsDirty(), true)
    drop("side", side, 710, -240)
    equal("returning both panels clears pending changes", draft() and not route:IsDirty(), true)
    clickLayout(game, "undo")
    equal("Undo can restore a move after returning to the original anchor", panelAt(side, 812, -280) and route:IsDirty(), true)
    clickLayout(game, "cancel")

    drop("main", main, 4450, -180)
    drop("side", side, 600, -3500)
    resize(1250, 960)
    local _, _, _, x, y = main:GetPoint()
    local _, _, _, sx, sy = side:GetPoint()
    equal("only unavailable axes use temporary offsets", x ~= 4450 and y == -180 and sx == 600 and sy ~= -3500, true)
    resize(5000, 4000)
    equal("a larger screen restores the entire draft",
        panelAt(main, 4450, -180) and panelAt(side, 600, -3500), true)
    clickLayout(game, "cancel")
    equal("Discard restores the applied anchors after a resize", draft(), true)

    drop("main", main, 4450, -180)
    drop("side", side, 600, -3500)
    resize(1250, 960, "UI_SCALE_CHANGED")
    clickLayout(game, "apply")
    equal("Apply does not persist the smaller viewport's fallback",
        saved.xOfs == 4450 and saved.defensive_yOfs == -3500 and panelAt(main, x, y) and panelAt(side, sx, sy), true)
    resize(5000, 4000, "UI_SCALE_CHANGED")
    equal("the applied positions return when both axes fit",
        panelAt(main, 4450, -180) and panelAt(side, 600, -3500), true)
end

-- Draft zoom changes the size about the on-screen anchor. Apply must
-- convert pending drops from the old coordinates exactly once.
do
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, unitGUID = function() return "Player-Zoom" end, specIndex = 1, specID = 64,
        statsProDB = { scale = 1.5, isVisible = true, isLocked = false, displayMode = "split",
            point = "TOPLEFT", relativePoint = "TOPLEFT", xOfs = 80, yOfs = -40,
            defensive_point = "BOTTOMRIGHT", defensive_relativePoint = "BOTTOMRIGHT",
            defensive_xOfs = -160, defensive_yOfs = 50, showDurability = true, splitDurability = true },
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
    })
    local root, main, side = e.UIParent, e.StatsProFrame, e.StatsProDefensiveFrame
    root:SetSize(1500, 1000)
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = t.profileState().settings
    a:OpenConfigMenu()
    local ui = a.settingsUI.context
    ui.switchToTab(2)
    local route, button = ui.layoutDraft, e.StatsProLayoutEditorapply
    local function apply() button.scripts.OnClick(button, "LeftButton") end
    local function at(f, x, y)
        local _, _, _, px, py = f:GetPoint()
        return math.abs(px * f:GetScale() - x) < .00001 and math.abs(py * f:GetScale() - y) < .00001
    end
    assert(route:Set("scale", 1))
    equal("scale preview leaves saved positions alone", db.xOfs == 80 and db.defensive_xOfs == -160, true)
    t.firePanelEditHandleForSmoke("main", "OnDragStart")
    main:ClearAllPoints()
    main:SetPoint("TOPLEFT", root, "TOPLEFT", 100, -50)
    t.firePanelEditHandleForSmoke("main", "OnDragStop")
    equal("preview keeps the live drag coordinates until Apply", db.xOfs == 80 and db.yOfs == -40
        and at(main, 150, -75), true)
    local failed
    local function failNextPosition(frame, message)
        failed = false
        local native = frame.SetPoint
        frame.SetPoint = function(f, ...)
            frame.SetPoint = native
            failed = true
            native(f, ...)
            error(message)
        end
    end
    failNextPosition(side, "reject zoom with a pending main-panel drop")
    apply()
    equal("failed Apply keeps both the pending drop and the original profile", failed and route:IsDirty()
        and db.scale == 1.5 and db.xOfs == 80 and db.yOfs == -40 and at(main, 150, -75) and at(side, -240, 75), true)
    apply()
    equal("Apply keeps the dropped panel in place", db.scale == 1 and db.xOfs == 150
        and db.yOfs == -75 and at(main, 150, -75), true)
    equal("Apply also keeps the untouched split panel in place", at(side, -240, 75), true)
    a.profileRuntime.restoreActivePositions()
    equal("saved anchors reload at their visual positions", at(main, 150, -75) and at(side, -240, 75), true)
    assert(route:Set("scale", 2))
    failNextPosition(side, "reject second anchor after first was updated")
    apply()
    equal("failed zoom rolls back both frame positions", failed and at(main, 150, -75) and at(side, -240, 75), true)
    equal("failed zoom restores DB and keeps draft", db.scale == 1 and db.xOfs == 150
        and db.defensive_xOfs == -240 and route:IsDirty(), true)
    t.setPanelMeasurementOverride("main", "label", 1200, 40)
    apply()
    equal("retry keeps both anchors despite viewport fitting", db.scale == 2 and main:GetScale() < 2
        and at(main, 150, -75) and at(side, -240, 75), true)
    a.profileRuntime.restoreActivePositions()
    equal("reloading a fitted zoom preserves physical offsets", at(main, 150, -75) and at(side, -240, 75), true)
    t.setPanelMeasurementOverride("main", "label", nil, nil)
    assert(route:SetMany({ isVisible = false, scale = 1 }))
    apply()
    equal("hidden HUD retains both positions", not main:IsShown() and not side:IsShown()
        and db.xOfs == 150 and db.defensive_xOfs == -240, true)
    assert(route:Set("scale", .5))
    local incoming = t.copyDefaults()
    incoming.scale, incoming.xOfs, incoming.yOfs = .8, 60, -35
    assert(t.profileOps.importAndAssign(incoming))
    apply()
    equal("a stale zoom cannot move an incoming profile", t.getDB("scale") == .8 and at(main, 48, -28), true)
    equal("outgoing positions are not converted twice", db.xOfs == 150 and db.defensive_xOfs == -240, true)
    local wide = t.copyDefaults()
    wide.scale, wide.xOfs, wide.yOfs = 2, 4500, -35
    wide.defensive_xOfs, wide.defensive_yOfs = -2800, 56
    assert(t.profileOps.importAndAssign(wide))
    assert(route:Set("scale", .5))
    apply()
    equal("zoom never saves a temporary viewport fallback", t.getDB("xOfs"), 4500)
    equal("zoom never writes an out-of-range projection", t.getDB("defensive_xOfs"), -2800)
    equal("valid axes retain their physical positions", t.getDB("yOfs") == -140 and t.getDB("defensive_yOfs") == 224, true)
    -- A theme must not turn a temporary viewport fallback into a saved
    -- on-screen offset even if the scaled number is now within bounds.
    assert(route:Set("scale", 2))
    ui.switchToTab(3)
    assert(a.appearancePresets.StartPreview("compact"))
    clickLayout(e, "apply")
    equal("theme zoom preserves unavailable axes", t.getDB("xOfs"), 4500)
    equal("theme zoom rescales available axes", t.getDB("yOfs") == -35 and t.getDB("defensive_xOfs") == -700
        and t.getDB("defensive_yOfs") == 56, true)
end

local function bootZoom(settings)
    local game, product, api = fixtures.loadStatsPro("enUS", {
        forever = forever, unitGUID = function() return "Player-ModeZoom" end, specIndex = 1, specID = 64,
        statsProDB = settings,
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
    })
    game.UIParent:SetSize(1250, 960)
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(product:RunUpdateStatsSafe())
    return game, product, api
end

-- Zoom scales around each saved anchor. Other edits in the same draft
-- must not switch either mirror to the top-left corner at Apply.
for _, withTheme in ipairs({ false, true }) do
    for _, action in ipairs({ "alignLeft", "alignSideLeft" }) do
        local game, product = bootZoom({ isVisible = true, scale = 1, displayMode = "split",
            point = "CENTER", relativePoint = "CENTER", xOfs = 185, yOfs = -160,
            defensive_point = "CENTER", defensive_relativePoint = "CENTER",
            defensive_xOfs = -225, defensive_yOfs = -120, showDurability = true, splitDurability = true })
        product:OpenConfigMenu()
        local ui = product.settingsUI.context
        assert(ui.layoutDraft:Set("scale", 1.6))
        if withTheme then
            ui.switchToTab(3)
            assert(product.appearancePresets.StartPreview("compact"))
            ui.switchToTab(2)
        end
        clickLayout(game, action)
        local m, s = game.StatsProHUDMainDraft, game.StatsProHUDSideDraft
        local function centered(f)
            local p = f:GetPoint()
            return p == "CENTER" or p == "TOP"
        end
        assert(m:IsVisible() and s:IsVisible() and centered(m) and centered(s),
            action .. " keeps the draft on each panel's own anchor")
        local function left(f, center)
            return center - f:GetWidth() * f:GetScale() / 2
        end
        local first, second = left(m, 185), left(s, -225)
        clickLayout(game, "apply")
        local function matches(panel, edge)
            local x = select(4, panel:GetPoint()) * panel:GetScale()
            return centered(panel) and math.abs(left(panel, x) - edge) < .001
        end
        assert(not ui.layoutDraft:IsDirty() and matches(game.StatsProFrame, first)
            and matches(game.StatsProDefensiveFrame, second), action .. " shifted the applied Split HUD")
    end
end

-- Trying a look must not turn a center or bottom anchor into a permanent
-- top anchor, even when the player logs out with the preview still visible.
for _, action in ipairs({ "hover", "undo", "cancel", "drop", "logout", "apply", "setup" }) do
    local game, product, api = bootZoom({ isVisible = true, scale = 1, displayMode = "split",
        point = "CENTER", relativePoint = "CENTER", xOfs = 185, yOfs = -160,
        defensive_point = "BOTTOMRIGHT", defensive_relativePoint = "CENTER",
        defensive_xOfs = -225, defensive_yOfs = -120, showDurability = true, splitDurability = true })
    local main, side = game.StatsProFrame, game.StatsProDefensiveFrame
    local first, second = main:GetHeight(), side:GetHeight()
    if action == "setup" then
        game.SlashCmdList.STATSPRO("setup")
        assert(product.hudPresets.StartPreview("custom", { keepStats = true, theme = "compact" }))
        assert(product.hudPresets.ApplyPreview())
    else
        product:OpenConfigMenu()
        local ui = product.settingsUI.context
        if action == "undo" then assert(ui.layoutDraft:Set("scale", 1.6)) end
        ui.switchToTab(3)
        if action == "hover" then
            ui.setGallery(true)
            local card = game.StatsProAppearancePresetcompact
            for _, fn in ipairs(card.hooks.OnEnter) do fn(card) end
            game.__flushTimers(.25)
            assert(product.appearancePresets.session and main:GetHeight() ~= first and side:GetHeight() ~= second)
            for _, fn in ipairs(card.hooks.OnLeave) do fn(card) end
        else
            assert(product.appearancePresets.StartPreview("compact"))
            if action ~= "logout" then
                ui.switchToTab(2)
                if action == "drop" then
                    api.firePanelEditHandleForSmoke("main", "OnDragStart")
                    main:ClearAllPoints()
                    main:SetPoint("BOTTOMLEFT", game.UIParent, "CENTER", -220, -180)
                    api.firePanelEditHandleForSmoke("main", "OnDragStop")
                end
                clickLayout(game, action == "drop" and "cancel" or action)
            end
        end
    end
    local applied = action == "setup" or action == "apply"
    if applied then
        -- Applying reverts to the profile for validation. Keep the accepted top edge.
        equal(action .. " holds both top edges", main:GetPoint() == "TOP" and side:GetPoint() == "TOPRIGHT"
            and select(5, main:GetPoint()) == -160 + first / 2 and select(5, side:GetPoint()) == -120 + second, true)
    elseif action ~= "logout" then
        equal(action .. " restores the main anchor", main:GetPoint() == "CENTER"
            and select(5, main:GetPoint()) == -160 and main:GetHeight() == first, true)
        equal(action .. " restores the side anchor", side:GetPoint() == "BOTTOMRIGHT"
            and select(5, side:GetPoint()) == -120 and side:GetHeight() == second, true)
    end
    game.__fireEvent("PLAYER_LOGOUT")
    local saved = api.profileState().settings
    if not applied then
        equal(action .. " keeps both saved anchors", saved.point == "CENTER" and saved.yOfs == -160
            and saved.defensive_point == "BOTTOMRIGHT" and saved.defensive_yOfs == -120, true)
    end
end

-- Compare the visible HUD at Apply with both saved positions. Changing the
-- theme before or after a drop can anchor the preview at a different edge.
for _, scenario in ipairs({ "wide", "sparse", "dropFirst", "dropLast" }) do
    local fallback = scenario == "wide" or scenario == "sparse"
    local game, product, api = bootZoom({ isVisible = true, scale = 1, displayMode = "split",
        point = "BOTTOMRIGHT", relativePoint = "CENTER", xOfs = fallback and 4500 or 185, yOfs = -160,
        defensive_point = "CENTER", defensive_relativePoint = "CENTER",
        defensive_xOfs = -4300, defensive_yOfs = -120, showDurability = true, splitDurability = true })
    local initial = api.profileState().settings
    if scenario == "sparse" then
        initial.defensive_yOfs, initial.defensive_point, initial.defensive_relativePoint = nil, nil, nil
        product.profileRuntime.restoreActivePositions()
    end
    assert(product:RunUpdateStatsSafe())
    local main, side = game.StatsProFrame, game.StatsProDefensiveFrame
    local function top(panel)
        local p, _, _, _, y = panel:GetPoint()
        local fraction = p:match("^TOP") and 0 or p:match("^BOTTOM") and 1 or .5
        return (y + fraction * panel:GetHeight()) * panel:GetScale()
    end
    local first, second = top(main), top(side)
    product:OpenConfigMenu()
    local ui = product.settingsUI.context
    local function drop()
        ui.switchToTab(2)
        api.firePanelEditHandleForSmoke("main", "OnDragStart")
        assert(main.moving)
        main:ClearAllPoints()
        main:SetPoint("BOTTOMRIGHT", game.UIParent, "CENTER", 225, -192)
        api.firePanelEditHandleForSmoke("main", "OnDragStop")
    end
    if scenario == "dropFirst" then drop(); first = top(main) end
    assert(ui.layoutDraft:Set("scale", 1.5))
    ui.switchToTab(3)
    assert(product.appearancePresets.StartPreview("compact"))
    if scenario == "dropLast" then
        drop()
        local mirror = game.StatsProHUDMainDraft
        assert(mirror:IsVisible() and mirror:GetPoint() == "BOTTOMRIGHT")
        first = select(5, main:GetPoint()) * main:GetScale() + mirror:GetHeight() * mirror:GetScale()
    end
    if scenario == "sparse" or scenario == "dropFirst" then
        rejectThemeRender(game, product)
        equal(scenario .. " failed theme keeps the original profile", api.profileState().settings == initial
            and initial.scale == 1 and ui.layoutDraft:IsDirty(), true)
        equal(scenario .. " failed theme keeps the draft top", math.abs(top(main) - first) < .001, true)
    end
    clickLayout(game, "apply")
    local saved = api.profileState().settings
    equal(scenario .. " theme zoom preserves both vertical anchors", saved.scale == 1.5
        and math.abs(first - top(main)) < .001 and math.abs(second - top(side)) < .001, true)
    equal(scenario .. " theme zoom preserves horizontal positions",
        saved.xOfs == (fallback and 4500 or 150) and saved.defensive_xOfs == -4300, true)
    product.profileRuntime.restoreActivePositions()
    equal(scenario .. " tops survive reloading positions",
        math.abs(first - top(main)) < .001 and math.abs(second - top(side)) < .001, true)
    local originalY = scenario == "sparse" and -100 or -120
    if scenario == "sparse" or scenario == "dropLast" then
        game.__fireEvent("PLAYER_LOGOUT")
        equal(scenario .. " logout keeps the original side anchor", api.getDB("defensive_point") == "CENTER"
            and saved.defensive_yOfs and math.abs(saved.defensive_yOfs * 1.5 - originalY) < .001, true)
    else
        game.UIParent:SetSize(7200, 1800)
        game.__fireEvent("DISPLAY_SIZE_CHANGED")
        game.__flushTimers(0)
        game.__flushTimers(.1)
        local function recovered(panel, point, x, y)
            local p, _, _, px, py = panel:GetPoint()
            return p == point and px == x and math.abs(py * 1.5 - y) < .001
        end
        equal(scenario .. " a larger screen recovers both axes of the side panel",
            recovered(side, "CENTER", -4300, originalY), true)
        if fallback then
            equal("a larger screen recovers both axes of the main panel",
                recovered(main, "BOTTOMRIGHT", 4500, -160), true)
        end
    end
end

-- A mode change can resize the panel during an ordinary zoom. The visible
-- top may be zero, so a positional delta alone cannot identify a new pin.
for _, fallback in ipairs({ false, true }) do
    local game, product, api = bootZoom({ isVisible = true, scale = 1, displayMode = "split",
        point = "BOTTOMRIGHT", relativePoint = "CENTER", xOfs = fallback and 4500 or 185, yOfs = -160,
        showDurability = true, splitDurability = true })
    local main, saved = game.StatsProFrame, api.profileState().settings
    if not fallback then
        saved.yOfs = -main:GetHeight()
        product.profileRuntime.restoreActivePositions()
        assert(product:RunUpdateStatsSafe())
    end
    local top = saved.yOfs + main:GetHeight()
    product:OpenConfigMenu()
    local route = product.settingsUI.context.layoutDraft
    assert(route:SetMany({ displayMode = "sectioned", scale = 1.5 }))
    clickLayout(game, "apply")
    local function atTop(f)
        local p, _, _, _, y = f:GetPoint()
        return p == "TOPRIGHT" and math.abs(y * f:GetScale() - top) < .001
    end
    equal("a mode zoom holds the top edge", atTop(main), true)
    if fallback then
        product.profileRuntime.restoreActivePositions()
        equal("a mode zoom retains the projected corner", atTop(main), true)
        assert(route:SetMany({ displayMode = "split", scale = 1.3 }))
        clickLayout(game, "apply")
        equal("returning to split holds the same corner", atTop(main), true)
        game.UIParent:SetSize(7200, 1800)
        game.__fireEvent("DISPLAY_SIZE_CHANGED")
        game.__flushTimers(0)
        game.__flushTimers(.1)
        local p, _, _, x, y = main:GetPoint()
        equal("a mode zoom preserves the corner for larger screens",
            p == "BOTTOMRIGHT" and x == 4500 and math.abs(y * 1.3 + 160) < .001, true)
    else
        assert(top == 0 and api.profileOps.importAndAssign(api.copyDefaults()))
        local reloaded = bootZoom(saved)
        equal("the outgoing profile remembers a zero top after a fresh load", atTop(reloaded.StatsProFrame), true)
    end
end

-- A native drag may leave the panel anchored at any corner or edge. Check
-- the visible top rather than the name of the implementation's anchor.
do
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, statsProDB = { scale = 1.5, isLocked = false },
        issecretvalue = function(value) return rawequal(value, hiddenDimension) end,
    })
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local hud, db = e.StatsProFrame, t.profileState().settings
    local function draw(rows)
        for _, name in ipairs({ "label", "value", "rating" }) do
            t.setPanelMeasurementOverride("main", name, 32, rows * 14)
        end
        t.renderMainPanelForSmoke("Crit:", "32", "10%", rows)
    end
    local function top()
        local p, parent, rp, x, y = hud:GetPoint()
        assert(parent == e.UIParent and rp == "CENTER" and x == 45)
        local fraction = p:match("^TOP") and 0 or p:match("^BOTTOM") and 1 or .5
        return (y + hud:GetHeight() * fraction) * hud:GetScale()
    end
    for _, point in ipairs({ "CENTER", "LEFT", "RIGHT", "BOTTOM", "BOTTOMLEFT", "BOTTOMRIGHT", "TOP" }) do
        db.point, db.relativePoint, db.xOfs, db.yOfs = point, "CENTER", 45, -90
        a.profileRuntime.restoreActivePositions()
        draw(2)
        local first, h = top(), hud:GetHeight()
        assert(hud:GetPoint() == point and select(5, hud:GetPoint()) == -90)
        draw(7)
        assert(hud:GetHeight() > h)
        equal(point .. " grows below its original top", top(), first)
        equal(point .. " keeps horizontal alignment", hud:GetPoint():match("LEFT$") or hud:GetPoint():match("RIGHT$"),
            point:match("LEFT$") or point:match("RIGHT$"))
        if point == "BOTTOM" then
            hud.scripts.OnDragStart(hud)
            assert(hud.moving)
            hud:ClearAllPoints()
            hud:SetPoint("TOPLEFT", e.UIParent, "TOPLEFT", 12, -30)
            db.isLocked = true
            t.cacheSettings()
            a.panelEditRuntime.Refresh()
            hud.scripts.OnDragStop(hud)
            equal("interrupted drag restores the projected top after a buff", top(), first)
            db.isLocked = false
            t.cacheSettings()
            a.panelEditRuntime.Refresh()
        end
        draw(2)
        equal(point .. " returns to the original top", top(), first)
        equal(point .. " passive refresh leaves settings alone", db.point == point and db.yOfs == -90, true)
    end
    hud.scripts.OnDragStart(hud)
    hud:ClearAllPoints()
    hud:SetPoint("BOTTOM", e.UIParent, "CENTER", 45, -200)
    draw(4)
    equal("height change during drag leaves the gesture alone", hud:GetPoint(), "BOTTOM")
    hud.scripts.OnDragStop(hud)
    local dropped = top()
    draw(1)
    equal("shrink follows the new drop", top(), dropped)
    a.profileRuntime.saveActivePositions(db)
    a.profileRuntime.restoreActivePositions()
    draw(6)
    equal("restoring the position while the buff changes keeps the top", top(), dropped)
end

-- Another digit can cross the width cap without changing the row count.
-- The vertical footprint still changes when the viewport fits the panel.
do
    local stamina = 999
    local function unitStat() return stamina, stamina end
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, uiParentWidth = 1024, uiParentHeight = 768,
        unitStat = unitStat, foreverAPIs = { UnitStat = unitStat },
        statsProDB = { scale = 2, fontSize = 32, isVisible = true, displayMode = "flat" },
    })
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local hud, db = e.StatsProFrame, t.profileState().settings
    for id in pairs(a.hudLayout.ids) do db[id] = false end
    local layout = a.hudLayout.Default()
    layout.widths = { l = 450 }
    db.hudLayout, db.showStamina = a.hudLayout.Encode(layout), true
    t.cacheSettings()
    local function draw(value, width)
        stamina = value
        t.setPanelMeasurementOverride("main", "value", width, 32)
        assert(a:RunUpdateStatsSafe())
        local point, _, rp, _, y = hud:GetPoint()
        assert(rp == "CENTER" and hud:GetHeight() == 32)
        local fraction = point == "TOP" and 0 or point == "BOTTOM" and 1 or .5
        return (y + hud:GetHeight() * fraction) * hud:GetScale()
    end
    for _, point in ipairs({ "CENTER", "BOTTOM", "TOP" }) do
        db.point, db.relativePoint, db.xOfs, db.yOfs = point, "CENTER", 0, -110
        a.profileRuntime.restoreActivePositions()
        local first = draw(999, 54)
        assert(hud:GetScale() == 2)
        local fitted = draw(1000, 74)
        assert(hud:GetScale() < 2)
        equal(point .. " keeps its top when a wider number reduces zoom", math.abs(fitted - first) < 1e-6, true)
        equal(point .. " keeps its top when zoom recovers", math.abs(draw(999, 54) - first) < 1e-6, true)
        equal(point .. " fitting leaves the saved position alone", db.point == point and db.yOfs == -110, true)
    end
end

-- Toggling a row in Layout must predict the same top before and after Apply.
-- Once the HUD has grown, its visible top differs from its stored center.
for _, action in ipairs({ "cancel", "undo", "interrupt", "theme", "retry" }) do
    local e, a, t = fixtures.loadStatsPro("enUS", {
        forever = forever, unitStat = function() return 20, 20 end,
        foreverAPIs = { UnitStat = function() return 20, 20 end },
        getAverageItemLevel = function() return 610, 608 end,
    })
    e.__fireEvent("PLAYER_ENTERING_WORLD")
    local db = t.profileState().settings
    for id in pairs(a.hudLayout.ids) do db[id] = false end
    db.displayMode, db.showStamina, db.isVisible, db.isLocked = "flat", true, true, false
    db.point, db.relativePoint, db.yOfs = "CENTER", "CENTER", -100
    a.profileRuntime.restoreActivePositions()
    t.cacheSettings()
    assert(a:RunUpdateStatsSafe())
    a:OpenConfigMenu()
    local ui = a.settingsUI.context
    ui.switchToTab(2)
    local source, draft = e.StatsProFrame, e.StatsProHUDMainDraft
    assert(ui.layoutDraft:Set("showItemLevel", true))
    local first = -100 + source:GetHeight() / 2
    assert(draft:GetHeight() > source:GetHeight())
    equal("draft grows from the same top as the live HUD", draft:GetPoint(), "TOP")
    local button = e.StatsProLayoutEditorapply
    button.scripts.OnClick(button, "LeftButton")
    equal("committed top matches the draft", select(5, source:GetPoint()), first)
    a.profileRuntime.saveActivePositions(db)
    equal("style transactions leave the original profile anchor untouched",
        db.point == "CENTER" and db.yOfs == -100, true)
    a.profileRuntime.restoreActivePositions()
    equal("reapplying the same profile keeps its visible top", select(5, source:GetPoint()), first)
    local function visibleTop()
        local point, _, relativePoint, _, y = source:GetPoint()
        local fraction = point:match("^TOP") and 0 or point:match("^BOTTOM") and 1 or .5
        equal(action .. " retains the original reference", relativePoint, "CENTER")
        return (y + source:GetHeight() * fraction) * source:GetScale()
    end
    if action == "theme" or action == "retry" then
        assert(ui.layoutDraft:Set("scale", 2))
        ui.switchToTab(3)
        assert(a.appearancePresets.StartPreview("compact"))
        if action == "retry" then
            rejectThemeRender(e, a)
            assert(ui.layoutDraft:IsDirty() and db.point == "CENTER" and db.yOfs == -100)
            equal("rolling back a theme restores the live top before retry", visibleTop(), first)
        end
        clickLayout(e, "apply")
        db = t.profileState().settings
        assert(db.scale == 2 and a.appearancePresets.CurrentID() == "compact")
        a.profileRuntime.restoreActivePositions()
    else
        t.firePanelEditHandleForSmoke("main", "OnDragStart")
        assert(source.moving)
        source:ClearAllPoints()
        source:SetPoint("TOPLEFT", e.UIParent, "TOPLEFT", 120, -30)
        if action == "interrupt" then
            db.isLocked = true
            t.cacheSettings()
            a.panelEditRuntime.Refresh()
        end
        t.firePanelEditHandleForSmoke("main", "OnDragStop")
        if action ~= "interrupt" then clickLayout(e, action) end
        assert(not source.moving and db.point == "CENTER" and db.yOfs == -100)
    end
    assert(a:RunUpdateStatsSafe())
    equal(action .. " retains the visible top after a row appeared", visibleTop(), first)
end

if #errors > 0 then error(table.concat(errors, "\n"), 0) end
print((forever and "Forever" or "Retail") .. " HUD clean/restricted geometry and visibility passed")
