local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")

-- Account and layout edits must leave a registry that still opens on login.
-- Lower the budget to the measured size, so this covers the last available
-- slot without constructing dozens of unrelated profiles on every test run.
for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, statsProDB = { dbVersion = 9, fontSize = 20 },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local runtime, ui = addon.dbRuntime, addon.settingsUI.context
    local root, account = env.StatsProDB, env.StatsProDB.account
    local settings = test.profileState().settings
    local limit, budget = runtime.maxGraphNodes, runtime.NewGraphBudget()
    local stale = addon.profileRuntime.ShallowCopy(settings)
    assert(not runtime.StoreField(stale, "scale", 1.3) and stale.scale == settings.scale)
    settings.xOfs, settings.appearancePresetID = nil, nil
    assert(runtime.ValidateRegistry(root, budget))
    runtime.maxGraphNodes = budget.nodes
    local function click(button)
        assert(button:IsVisible() and button:IsEnabled())
        button:GetScript("OnClick")(button, "LeftButton")
    end
    ui.switchToTab(3)
    click(env.StatsProAppearancePresetsDisclosure)
    click(env.StatsProStyleSaveA)
    assert(not account.savedStyleA and runtime.ValidateRegistry(root), "style storage exceeded capacity")
    local picker = addon.settingsUI.fontPicker
    picker.Show(addon)
    click(picker.buttons[1].favorite)
    assert(not account.fontFavorites and runtime.ValidateRegistry(root), "favorite exceeded capacity")
    picker.Hide(addon)
    ui.switchToTab(2)
    assert(ui.layoutDraft:Set("focusKey", "ALT") and ui.layoutDraft:Set("contextRaid", "gear"))
    local focus, raid = account.focusKey, settings.contextRaid
    click(env.StatsProLayoutEditorapply)
    assert(ui.layoutDraft:HasPending() and account.focusKey == focus and settings.contextRaid == raid)
    assert(runtime.ValidateRegistry(root) and not addon.sharedFonts.PersistAcknowledgement())
    assert(not addon.appearancePresets.MarkCustom())
    runtime.maxGraphNodes = limit
    click(env.StatsProLayoutEditorapply)
    assert(not ui.layoutDraft:HasPending() and account.focusKey == "ALT" and settings.contextRaid == "gear")
    assert(runtime.ValidateRegistry(root))

    -- Zoom fills missing offsets after measurement. Count the color marker
    -- as part of the same edit, even though its UI is updated on success.
    settings.defensive_yOfs = nil
    budget = runtime.NewGraphBudget()
    assert(runtime.ValidateRegistry(root, budget))
    runtime.maxGraphNodes = budget.nodes + 2
    assert(ui.layoutDraft:Set("scale", 1.3) and ui.layoutDraft:Set("useAutoColorDurability", false))
    click(env.StatsProLayoutEditorapply)
    assert(ui.layoutDraft:HasPending() and settings.scale == 1 and settings.useAutoColorDurability)
    assert(settings.defensive_yOfs == nil and settings.appearancePresetID == nil)
    runtime.maxGraphNodes = budget.nodes + 4
    click(env.StatsProLayoutEditorapply)
    assert(not ui.layoutDraft:HasPending() and settings.scale == 1.3 and not settings.useAutoColorDurability)
    assert(settings.defensive_yOfs and settings.appearancePresetID == "custom" and runtime.ValidateRegistry(root))
end

do
    local extra = {}
    for i = 1, 5000 do extra[i] = i end
    local root = { dbVersion = 9, fontSize = 22, extra = extra }
    local env, addon = fixtures.loadStatsPro("enUS", { statsProDB = root })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon.dbRuntime.readOnly and env.StatsProDB == root)
    assert(root.dbVersion == 9 and root.extra == extra and not root.profiles and not root.account,
        "an oversized migration must leave the entire legacy database intact")
end

-- A restored registry can have an old numeric marker. The flat migration
-- must never rebuild it from defaults, even when only one table survived.
for _, forever in ipairs({ false, true }) do
    local function login(root)
        local env, addon = fixtures.loadStatsPro("enUS", { forever = forever, statsProDB = root })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        env.__fireEvent("PLAYER_LOGOUT")
        assert(env.StatsProDB == root)
        return addon.dbRuntime
    end
    for _, marker in ipairs({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, "9" }) do
        local root = { dbVersion = marker, fontSize = 23 }
        assert(login(root).mode == "current", "valid flat settings must migrate")
        local profiles, characters = root.profiles, root.characters
        local saved = profiles.p1.settings
        assert(saved.fontSize == 23)
        root.dbVersion = marker
        local state = login(root)
        assert(state.readOnly and state.mode == "corrupt", "old marker on existing profiles")
        assert(root.dbVersion == marker and root.profiles == profiles and root.characters == characters)
        assert(profiles.p1.settings == saved and saved.fontSize == 23)
    end
    for _, key in ipairs({ "account", "profiles", "roleTemplates", "characters" }) do
        local retained = {}
        local root = { dbVersion = 9, [key] = retained }
        assert(login(root).readOnly and root[key] == retained and root.dbVersion == 9)
    end
end

for _, forever in ipairs({ false, true }) do
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever,
        unitGUID = function() return "Player-1-TRANSFER-LAYOUT" end,
        getSpecialization = function() return 1 end,
        specID = 73,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local normalise = addon.profileOps.NormalizeNameShape
    local two = string.char(0xD0, 0x96)
    local three = string.char(0xE7, 0x95, 0x8C)
    local four = string.char(0xF0, 0x9F, 0x8C, 0x99)
    local name, count = normalise(two .. " " .. three .. "  " .. four, 5, true)
    assert(name == two .. " " .. three and count == 3,
        "truncated profile name reports the codepoints remaining after trimming")
    name, count = normalise(two .. three .. four, 3, false)
    assert(name == two .. three .. four and count == 3, "valid UTF-8 keeps whole characters")
    for _, bad in ipairs({
        string.char(0xC0, 0x80), string.char(0xE0, 0x9F, 0xBF),
        string.char(0xED, 0xA0, 0x80), string.char(0xF0, 0x8F, 0xBF, 0xBF),
        string.char(0xF4, 0x90, 0x80, 0x80), string.char(0xF0, 0x9F, 0x8C),
        string.char(0xE7, 0x95, 0x41), "|",
    }) do
        local invalidName, reason = normalise("Valid " .. bad, 3, true)
        assert(not invalidName and reason == "invalid-name",
            "truncation still validates all bytes of the discarded suffix")
        if bad ~= "|" then
            assert(test.getStyledLabelText(bad, "short") == bad:sub(1, 1) .. ":",
                "short labels keep the fallback for a malformed UTF-8 leading byte")
        end
    end
    for _, char in ipairs({ two, three, four }) do
        assert(test.getStyledLabelText(char .. " label", "short") == char .. ":",
            "short labels preserve the complete first UTF-8 character")
    end
    local prefix = string.rep("x", addon.profileOps.maxNameCodepoints - 8)
    local composed = addon.profileRuntime.SpecProfileName({
        displayName = "Player", specName = prefix .. "    Z", specID = 1,
    }, {})
    assert(composed == "Playe - " .. prefix, "truncated labels leave the remaining name budget available")

    local transfer = addon.profileTransfer
    local sections = { layout = true }
    local customLayout = "L:4:12:"
    local state = test.profileRuntimeState()
    local function import(settings)
        local code = assert(transfer.Serialize("Layout", settings, sections))
        local package = assert(transfer.Parse(code))
        assert(addon.profileOps.ImportTransferToContext(
            package, sections, state.activeGUID, state.activeSpecID))
        return addon.dbRuntime.GetActiveSettings()
    end
    assert(import({ hudLayout = customLayout }).hudLayout == customLayout, "custom layout is imported")
    assert(import({}).hudLayout == "", "default layout replaces the destination's custom layout")
    local model = addon.hudLayout
    local main, side = assert(model.DecodePanels(customLayout))
    assert(main ~= side and main.cells ~= side.cells and model.Encode(side) == customLayout,
        "a legacy layout starts both panels with matching, independent state")
    assert(model.DecodePanels(customLayout .. ";broken") == nil, "invalid split layout is rejected")
    local formatCode = customLayout .. "#showHaste.v!showHaste.raid^showHaste.Haste#1"
    if forever then
        assert(not model.DecodePanels(formatCode), "Forever rejects Retail rating formats")
    else
        local formatted = import({ hudLayout = formatCode })
        local first, second = assert(model.DecodePanels(formatted.hudLayout))
        assert(first.formats.showHaste == "v" and first.names.showHaste == "Haste#1" and first.rules.showHaste == "raid")
        assert(not second.formats and model.EncodePanels(first, second) == formatCode)
        assert(not model.DecodePanels(customLayout .. ";" .. customLayout .. "#showHaste.r"))
    end
    for _, bad in ipairs({ "", "showArmor.v", "showHaste.x", "showHaste.r,showHaste.v", "showHaste.r," }) do
        assert(not model.DecodePanels(customLayout .. "#" .. bad))
    end
    local splitLayout = model.EncodePanels(main, model.Default())
    local roundTrip = import({ hudLayout = splitLayout })
    local importedMain, importedSide = model.DecodePanels(roundTrip.hudLayout)
    assert(model.Encode(importedMain) == customLayout and model.Encode(importedSide) == "",
        "profile transfer preserves two layouts, including an independently reset panel")
    assert(import({ displayMode = "split", splitSectionHeaders = true }).splitSectionHeaders == true,
        "layout transfer preserves category headings")
    assert(import({ displayMode = "split" }).splitSectionHeaders == false,
        "layout codes without the heading option restore plain lists")

    do
        local source = {
            showStamina = true, scale = 1.5, appearancePresetID = "custom",
            matchValueColorToStat = true, useAutoColorDurability = false,
            colors = { crit = { r = 0.25, g = 0, b = 1 } },
            fontBeforeAutoSwitch = "Fonts\\ARIALN.TTF",
        }
        local target = {
            showStamina = false, scale = 1, appearancePresetID = "default",
            matchValueColorToStat = false, useAutoColorDurability = true,
            colors = { crit = { r = 0.75, g = 1, b = 0 } },
        }
        for _, scope in ipairs({ "stats", "layout", "appearance" }) do
            local copied = assert(addon.profileOps.BuildCopiedSettings(
                { settings = source }, { settings = target }, scope))
            local style = scope == "appearance" and source or target
            assert(copied.showStamina == (scope == "stats")
                and copied.scale == (scope == "layout" and 1.5 or 1),
                scope .. " copy only changes the selected stat or layout fields")
            assert(copied.appearancePresetID == style.appearancePresetID
                and copied.matchValueColorToStat == style.matchValueColorToStat
                and copied.useAutoColorDurability == style.useAutoColorDurability
                and copied.colors.crit.r == style.colors.crit.r
                and copied.fontBeforeAutoSwitch == style.fontBeforeAutoSwitch,
                scope .. " copy keeps the palette, preset, color flags and font restore path together")
            copied.colors.crit.r = 0
            assert(source.colors.crit.r == 0.25 and target.colors.crit.r == 0.75,
                scope .. " copy isolates nested colors from both profiles")
        end
    end

    local function displayMode(mode)
        addon.dbRuntime.GetActiveSettings().displayMode = mode
        test.cacheSettings()
        assert(addon:RunUpdateStatsSafe())
    end
    local function openLayout()
        addon:OpenConfigMenu()
        addon.settingsUI.context.switchToTab(2)
        assert(addon:RunUpdateStatsSafe())
    end
    local function changeRowGap(value)
        env.StatsProLayoutEditorrowGap:SetValue(value)
        local apply = env.StatsProLayoutEditorapply
        assert(apply:IsEnabled())
        apply.scripts.OnClick(apply)
    end
    local saved = import({ displayMode = "flat", hudLayout = customLayout })
    openLayout()
    displayMode("split")
    displayMode("flat")
    changeRowGap(6)
    local flatMain, flatSide = model.DecodePanels(saved.hudLayout)
    assert(flatMain.rowGap == 6 and flatSide.rowGap == 6,
        "viewing Split without edits does not change how a legacy layout is saved in Flat")
    displayMode("split")
    changeRowGap(8)
    local sideButton = env.StatsProSplitBoardSide.titleButton
    sideButton.scripts.OnClick(sideButton)
    changeRowGap(8)
    addon:OpenConfigMenu()
    local sameSplitLayout = saved.hudLayout
    displayMode("flat")
    openLayout()
    changeRowGap(10)
    flatMain, flatSide = model.DecodePanels(saved.hudLayout)
    assert(flatMain.rowGap == 10 and flatSide.rowGap == 8,
        "a matching but explicitly configured Side layout stays independent after reopening")
    addon:OpenConfigMenu()
    assert(import({ displayMode = "split", hudLayout = sameSplitLayout }).hudLayout == sameSplitLayout
        and sameSplitLayout:find(";", 1, true), "layout transfer preserves explicit matching panel layouts")

    local function densePanel(offset)
        local panel = model.Default()
        for id in pairs(model.ids) do
            panel.order[#panel.order + 1] = id
            panel.cells[id] = {
                l = { x = offset, y = 0, grid = true },
                v = { x = offset, y = 0, grid = true },
            }
        end
        table.sort(panel.order)
        return panel
    end
    local dense = model.EncodePanels(densePanel(-16), densePanel(16))
    local fontPath = "Interface\\AddOns\\Custom\\Fonts\\"
    local longFont = fontPath .. string.rep("x", transfer.maxFontBytes - #fontPath - 4) .. ".ttf"
    local allSections = { stats = true, layout = true, appearance = true }
    local fullCode = assert(transfer.Serialize("Dense split", {
        displayMode = "split", hudLayout = dense, font = longFont,
    }, allSections))
    local fullPackage = assert(transfer.Parse(fullCode))
    assert(fullPackage.values.hudLayout == dense and fullPackage.values.font == longFont,
        "a complete dense split profile preserves both panels and a maximum-length font")
    -- Every stat can have a translated alias, its own look and a visibility
    -- condition. A valid full layout must survive both the editor and export.
    local decorated = densePanel(-16)
    decorated.names, decorated.visuals, decorated.goals = {}, {}, {}
    decorated.rules, decorated.styles, decorated.assigned = {}, {}, {}
    for _, id in ipairs(decorated.order) do
        decorated.names[id] = string.rep(four, model.maxNameLength)
        decorated.rules[id] = "form12345"
        decorated.assigned[id] = true
        if id ~= "showRepairCost" then
            decorated.visuals[id] = "goal"
            decorated.goals[id] = 9999999.99
            decorated.styles[id] = { scale = 125, border = true, opacity = 75 }
        end
    end
    local detailed = model.EncodePanels(decorated, densePanel(16), true)
    assert(model.DecodePanels(detailed), "the editor must accept fully styled rows with long translated labels")
    local shared = assert(transfer.Serialize("Detailed split", {
        displayMode = "split", hudLayout = detailed, font = longFont,
    }, allSections))
    assert(assert(transfer.Parse(shared)).values.hudLayout == detailed,
        "full export must preserve all row names and visuals")

    local invalid, reason, detail = transfer.Parse(string.rep("x", transfer.maxEncodedBytes + 1))
    assert(not invalid and reason == "invalid" and detail == "size", "oversized input is rejected")
    local oversizedPayload = transfer.Base64Encode(string.rep("x", transfer.maxPayloadBytes + 1))
    assert(not transfer.Base64Decode(oversizedPayload), "oversized decoded payload is rejected")
end

for _, forever in ipairs({ false, true }) do
    local wideEnv, wide = fixtures.loadStatsPro("enUS", { forever = forever, uiParentWidth = 7680 })
    wideEnv.__fireEvent("PLAYER_ENTERING_WORLD")
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever, uiParentWidth = 1920,
        unitGUID = function() return "Player-1-PORTABLE" end,
        getSpecialization = function() return 1 end,
        specID = 73,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local positions = { point = "RIGHT", relativePoint = "LEFT", xOfs = 4400, yOfs = -3300 }
    local sections = { layout = true }
    local code = assert(wide.profileTransfer.Serialize("Wide layout", positions, sections))
    assert(addon.profileTransfer.Serialize("Wide layout", positions, sections) == code,
        "layout export changed with the viewport")
    local package = assert(addon.profileTransfer.Parse(code))
    assert(package.values.xOfs == 4400, "layout import lost the original offset")
    local state = test.profileRuntimeState()
    local imported = assert(addon.profileOps.ImportTransferToContext(
        package, sections, state.activeGUID, state.activeSpecID))
    local saved = addon.dbRuntime.GetActiveSettings()
    assert(imported and saved.xOfs == 4400 and saved.yOfs == -3300,
        "import transaction lost the original offsets")
    local _, _, _, visibleX = env.StatsProFrame:GetPoint()
    assert(visibleX ~= 4400, "narrow viewport used the original off-screen offset")
    env.__fireEvent("PLAYER_LOGOUT")
    assert(saved.xOfs == 4400 and saved.yOfs == -3300, "logout overwrote the original offsets")
    env.UIParent:SetWidth(7680)
    env.__fireEvent("DISPLAY_SIZE_CHANGED")
    env.__flushTimers(0)
    local _, _, _, restoredX, projectedY = env.StatsProFrame:GetPoint()
    assert(restoredX == 4400 and projectedY ~= -3300, "viewport axes did not restore independently")
    env.StatsProFrame.scripts.OnDragStart()
    env.StatsProFrame:ClearAllPoints()
    env.StatsProFrame:SetPoint("CENTER", env.UIParent, "CENTER", 32, -64)
    env.StatsProFrame.scripts.OnDragStop()
    assert(saved.xOfs == 32 and saved.yOfs == -64, "explicit drag did not replace the portable position")
    rawset(env.StatsProFrame, "GetPoint", function() return "CENTER", env.UIParent, "CENTER", 90, nil end)
    env.__fireEvent("PLAYER_LOGOUT")
    assert(saved.xOfs == 32 and saved.yOfs == -64, "incomplete frame anchor corrupted the saved position")

    local font = "Interface\\AddOns\\AntraktFonts\\fonts\\DejaVuSans.ttf"
    local oldSettings = { font = "Fonts\\ARIALN.TTF", fontBeforeAutoSwitch = font }
    local appearance = { appearance = true }
    local fontCode = assert(addon.profileTransfer.Serialize("Legacy font", oldSettings, appearance))
    local fontPackage = assert(addon.profileTransfer.Parse(fontCode))
    local transferred = assert(addon.profileTransfer.BuildImportedSettings({}, fontPackage, appearance))
    assert(transferred.font == font and transferred.fontBeforeAutoSwitch == nil,
        "appearance transfer lost the legacy preferred font")
    local transfer = addon.profileTransfer
    local _, encoded = fontCode:match(transfer.envelopePattern)
    local payload = assert(transfer.Base64Decode(encoded))
    for _, invalid in ipairs({ "Bad file.txt", "Fonts/../../Unknown.ttf", "Fonts/NotAFont.png" }) do
        local rewritten = payload:gsub("\nfont=[^\n]+", "\nfont=" .. transfer.HexEncode(invalid), 1)
        local parsed, reason, detail = transfer.Parse(test.profileTransfer.encodePayload(rewritten))
        assert(not parsed and reason == "invalid" and detail == "value:font",
            "an invalid font path must be rejected before importing the profile")
        local source = { font = invalid }
        local sanitized = assert(transfer.Serialize("Fallback", source, appearance))
        assert(assert(transfer.Parse(sanitized)).values.font == "Fonts\\FRIZQT__.TTF" and source.font == invalid,
            "export uses a valid fallback without editing the saved profile")
    end
    local unavailable = "Interface/AddOns/Uninstalled/Fonts/Custom.otf"
    local portable = assert(transfer.Serialize("Uninstalled", { font = unavailable }, appearance))
    assert(assert(transfer.Parse(portable)).values.font == unavailable,
        "uninstalled add-on fonts can still be transferred")
end

for _, forever in ipairs({ false, true }) do
    for _, failure in ipairs({ "early-event", "SetPoint", "SetUserPlaced", "persistent" }) do
        local env, addon, test = fixtures.loadStatsPro("enUS", {
            forever = forever, uiParentWidth = 1920,
            unitGUID = function() return "Player-1-VIEWPORT" end,
            getSpecialization = function() return 1 end, specID = 73,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local sections = { layout = true }
        local payload = assert(addon.profileTransfer.Serialize("Wide layout", {
            point = "RIGHT", relativePoint = "LEFT", xOfs = 4400, yOfs = 0,
        }, sections))
        local state = test.profileRuntimeState()
        assert(addon.profileOps.ImportTransferToContext(assert(addon.profileTransfer.Parse(payload)),
            sections, state.activeGUID, state.activeSpecID))
        local frame = env.StatsProFrame
        local function anchorX() return select(4, frame:GetPoint()) end
        local fallback = anchorX()
        assert(fallback ~= 4400)
        local method = failure == "persistent" and "SetUserPlaced" or failure
        local setter = frame[method]
        local failures = 0
        if failure == "early-event" then
            env.__fireEvent("DISPLAY_SIZE_CHANGED")
            env.__flushTimers(0)
            env.UIParent:SetWidth(7680)
        else
            rawset(frame, method, function(self, ...)
                if failure == "persistent" or failures == 0 then
                    failures = failures + 1
                    error("synthetic viewport positioning failure")
                end
                return setter(self, ...)
            end)
            env.UIParent:SetWidth(7680)
            env.__fireEvent("DISPLAY_SIZE_CHANGED")
            env.__flushTimers(0)
            assert(anchorX() == fallback, "failed reposition keeps the former anchor")
        end
        env.__flushTimers(1)
        if failure == "persistent" then
            assert(failures > 1 and failures <= 3 and anchorX() == fallback, "viewport retries are bounded")
            rawset(frame, method, setter)
            env.__fireEvent("UI_SCALE_CHANGED")
            env.__flushTimers(1)
        end
        assert(anchorX() == 4400, "viewport change restores the saved position after " .. failure)
        assert(addon.dbRuntime.GetActiveSettings().xOfs == 4400, "viewport does not rewrite the saved position")
    end
end

for _, forever in ipairs({ false, true }) do
    local flavor = forever and "Forever" or "Retail"
    local env, addon = fixtures.loadStatsPro("enUS", {
        forever = forever, uiParentWidth = 500, uiParentHeight = 260,
        unitGUID = function() return "Player-1-Profile-Viewport" end,
        getSpecialization = function() return 1 end, specID = 73,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local function click(name)
        local control = assert(env[name], name)
        assert(control:IsVisible() and control:IsEnabled(), name .. " is unavailable")
        control.scripts.OnClick(control, "LeftButton")
    end
    local function fits(frame, inheritedScale)
        local scale = frame:GetScale() * inheritedScale
        return frame:GetWidth() * scale <= env.UIParent:GetWidth()
            and frame:GetHeight() * scale <= env.UIParent:GetHeight()
    end
    click("StatsProManageProfilesButton")
    click("StatsProProfileAdvancedButton")
    click("StatsProProfileResetButton")
    local manager = env.StatsProProfileManager
    local dialog = env.StatsProProfileOperationDialog
    assert(dialog:IsVisible() and dialog:GetParent() == manager, "confirmation is attached to Profiles")
    assert(fits(manager, 1), flavor .. " Profiles fits the initial narrow viewport")
    assert(fits(dialog, manager:GetScale()), flavor .. " confirmation fits the initial narrow viewport")

    env.UIParent:SetSize(420, 220)
    env.__fireEvent("DISPLAY_SIZE_CHANGED")
    env.__flushTimers(0)
    assert(fits(manager, 1) and fits(dialog, manager:GetScale()), "Profiles and confirmation shrink together")
    env.UIParent:SetSize(390, 170)
    env.__flushTimers(0.1)
    assert(fits(manager, 1) and fits(dialog, manager:GetScale()), "nested confirmation fits the settled size")
    local nestedScale = dialog:GetScale() * manager:GetScale()

    click("StatsProProfileOperationCancelButton")
    env.StatsProConfigFrame:Hide()
    assert(addon.profileUI.ShowSelfTestExport("Test report", "Test summary"))
    assert(dialog:IsVisible() and dialog:GetParent() == env.UIParent, "report opens with Profiles closed")
    assert(fits(dialog, 1) and math.abs(dialog:GetScale() - nestedScale) < 1e-9,
        "standalone report discards inherited scale")
    env.UIParent:SetSize(390, 145)
    env.__fireEvent("DISPLAY_SIZE_CHANGED")
    env.__flushTimers(0)
    assert(fits(dialog, 1), "standalone report resizes with Profiles and Settings hidden")
    env.UIParent:SetSize(390, 105)
    env.__flushTimers(0.1)
    assert(fits(dialog, 1), "standalone report retries after the viewport settles")
    env.UIParent:SetSize(1000, 800)
    env.__fireEvent("UI_SCALE_CHANGED")
    env.__flushTimers(0)
    assert(manager:GetScale() == 1 and dialog:GetScale() == 1, "both windows return to normal scale")
end

local function sameTree(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not sameTree(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

for _, settings in ipairs({
    { locale = "enUS", scope = "By specialization", account = "Entire account",
        shared = "Shared with 2 specializations" },
    { locale = "ruRU", forever = true, scope = "По персонажам", account = "Весь аккаунт",
        shared = "Общие для 2 персонажей" },
    { locale = "zhCN", scope = "按专精", account = "整个账号", shared = "与 2 个专精共享" },
}) do
    local env, addon = fixtures.loadStatsPro(settings.locale, {
        forever = settings.forever, uiParentWidth = 500, uiParentHeight = 260,
        unitGUID = function() return "Player-1-Profile-Scope" end,
        unitFullName = function() return "Персонаж", "服务器" end,
        getSpecialization = function() return 1 end, specID = 73,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()

    local header = env.StatsProActiveProfileButton
    local scope = header.statsProScopeText
    assert(scope:GetText() == settings.scope, "scope is visible in the selected language")
    assert(header:GetText():find("Персонаж-服务器", 1, true), "full native names remain in the header")
    local name = header.statsProText
    assert(name.points[1][3] > 0 and scope.points[1][5] < 0, "scope and name occupy separate lines")

    local function click(frame)
        assert(frame:IsVisible() and frame:IsEnabled())
        frame.scripts.OnClick(frame, "LeftButton")
    end
    local before = addon.dbRuntime.CloneSerializable(env.StatsProDB)
    click(env.StatsProManageProfilesButton)
    local setups = env.StatsProProfileSetupsButton
    local account = env.StatsProProfileAccountWideButton
    local transfer = env.StatsProProfileTransferButton
    local sharing = env.StatsProProfileSharingButton
    local copy = env.StatsProProfileCopyFromButton
    local advanced = env.StatsProProfileAdvancedButton
    local reset = env.StatsProProfileResetButton
    local status = addon.profileUI.operationStatus
    local setupHint = status:GetText()
    local function ordered(...)
        local previous
        for _, button in ipairs({ ... }) do
            assert(button:IsVisible(), "the active profile commands are visible")
            if previous then
                assert(previous.points[1][3] - previous:GetHeight() >= button.points[1][3],
                    "profile commands appear in order without overlap")
            end
            previous = button
        end
    end
    ordered(setups, transfer, account, sharing, advanced)
    assert(not copy:IsShown() and not reset:IsShown(), "both optional groups start folded")
    assert(setupHint ~= "" and (settings.locale ~= "enUS" or setupHint:find("My setups", 1, true)),
        "Profiles initially explains saving and loading setups")

    local function checkDialog(button, kind)
        click(button)
        assert(env.StatsProProfileOperationDialog:IsVisible() and addon.profileUI.pendingAction.kind == kind,
            "the primary action opens " .. kind)
        click(env.StatsProProfileOperationCancelButton)
        assert(not env.StatsProProfileOperationDialog:IsShown(), "Cancel returns to the profile commands")
    end
    checkDialog(setups, "setups")
    checkDialog(transfer, "transfer-direction")
    click(sharing)
    ordered(setups, transfer, account, sharing, advanced)
    local hint = addon.profileUI.sharingHint
    assert(not copy:IsShown() and not env.StatsProProfileStopSharingButton:IsShown()
        and hint:IsShown() and hint:GetText() ~= "", "only one assignment explains how to unlock sharing")
    local shareHint = status:GetText()
    assert(not reset:IsShown() and shareHint ~= "" and shareHint ~= setupHint,
        "expanded sharing explains the difference between copying and sharing")
    click(advanced)
    ordered(setups, transfer, account, sharing, advanced, reset)
    assert(not hint:IsShown() and not env.StatsProProfileForgetButton:IsShown()
        and not env.StatsProProfileRecoverButton:IsShown() and not env.StatsProProfileCleanupButton:IsShown(),
        "no unavailable removal, recovery or cleanup actions for a fresh character")
    assert(not copy:IsShown() and status:GetText() == setupHint,
        "Advanced folds sharing and clears its hint")
    click(sharing)
    assert(hint:IsShown() and not reset:IsShown() and status:GetText() == shareHint,
        "opening sharing folds Advanced and restores the sharing hint")
    click(sharing)
    assert(not copy:IsShown() and not reset:IsShown() and status:GetText() == setupHint,
        "folding sharing restores the initial pane")
    click(advanced)
    addon.profileUI.HideManager()
    click(env.StatsProManageProfilesButton)
    assert(not copy:IsShown() and not reset:IsShown() and status:GetText() == setupHint,
        "reopening the manager starts both groups folded")
    click(sharing)
    addon.profileUI.HideManager()
    click(env.StatsProManageProfilesButton)
    assert(not copy:IsShown() and not reset:IsShown() and status:GetText() == setupHint,
        "reopening the manager also clears the sharing hint")
    assert(sameTree(before, env.StatsProDB), "profile navigation does not change saved settings")

    local model = addon.profileUI.BuildViewModel(false)
    assert(addon.profileOps.EnableAccountWide(model.activeProfileID))
    addon.profileUI.RefreshSafe()
    ordered(setups, transfer, account, advanced)
    assert(scope:GetText() == settings.account and not sharing:IsShown()
        and status:GetText() ~= setupHint and status:GetText() ~= shareHint,
        "account scope takes precedence and removes per-profile sharing actions")
    assert(addon.profileOps.DisableAccountWide())
    addon.profileUI.RefreshSafe()
    assert(scope:GetText() == settings.scope and sharing:IsShown(),
        "returning to individual settings restores scope and available actions")
    addon.profileUI.HideManager()
    local otherGUID = "Player-1-Shared-Scope"
    env.StatsProDB.characters[otherGUID] = {
        displayName = "Other-Realm", lastSeen = 1, defaultProfileID = model.defaultProfileID,
        specProfiles = { [model.activeSpecID] = model.defaultProfileID },
    }
    assert(addon.profileOps.Assign(otherGUID, model.activeSpecID, model.activeProfileID))
    assert(scope:GetText() == settings.shared, "sharing updates the header immediately with Profiles closed")
    assert(addon.profileOps.EnableAccountWide(model.activeProfileID))
    assert(scope:GetText() == settings.account, "account scope overrides the underlying shared assignment")
    assert(addon.profileOps.DisableAccountWide())
    assert(scope:GetText() == settings.shared, "disabling account-wide restores the shared scope")
    assert(addon.profileOps.Assign(otherGUID, model.activeSpecID, model.defaultProfileID))
    assert(scope:GetText() == settings.scope, "unlinking the last other context restores the individual scope")
    click(env.StatsProManageProfilesButton)
    click(sharing)
    ordered(setups, transfer, account, sharing, copy, env.StatsProProfileUseSameButton,
        env.StatsProProfileUseForButton, advanced)
    assert(not hint:IsShown() and not env.StatsProProfileStopSharingButton:IsShown(),
        "another unique assignment enables sharing but not unlinking")
    addon.profileUI.HideManager()
    addon.profileRuntime.pendingResolution = true
    addon.profileUI.RefreshSafe()
    assert(scope:GetText() == "" and name.points[1][3] == 0,
        "profile context warnings get the full header without a stale scope")
end

local function click(button)
    assert(button:IsVisible() and button:IsEnabled(), button:GetName())
    button:GetScript("OnClick")(button, "LeftButton")
end

-- A shaping control can be part of a name, but cannot fill a new slot by itself.
-- Existing codes must still load so their owners can use or remove the saved copy.
for _, forever in ipairs({ false, true }) do
    local guid = "Player-1-Names"
    local env, addon = fixtures.loadStatsPro("enUS", {
        forever = forever, statsProDB = { dbVersion = 9, showStamina = true },
        unitGUID = function() return guid end, getSpecialization = function() return 1 end, specID = 73,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local root, spec = env.StatsProDB, addon.profileRuntime.activeSpecID
    local transfer, ops, ui = addon.profileTransfer, addon.profileOps, addon.profileUI
    local blank = string.char(0xE1, 0xA0, 0x8E) -- Mongolian vowel separator
    local valid = "ᠮ" .. blank .. "ᠣ Cafe" .. string.char(0xCC, 0x81)
    local sections = { stats = true, layout = true, appearance = true }
    local code = assert(transfer.Serialize("Example", addon.dbRuntime.GetActiveSettings(), sections))
    local body = assert(transfer.Base64Decode(code:match(":([^:]+)$"))):gsub("^name=%x+", "name=E1A08E")
    local legacy = transfer.prefix .. transfer.Adler32(body) .. ":" .. transfer.Base64Encode(body)
    local package = assert(transfer.Parse(legacy))
    assert(package.profileName == blank, "existing setup keys must still match legacy codes")
    root.account.namedSetups = { [blank] = legacy }
    local function choose(kind, name)
        for _, row in ipairs(ui.choiceRows) do
            local item = row.choiceData
            if row:IsVisible() and item.kind == kind and item.name == name then return click(row) end
        end
        error("missing setup action " .. kind)
    end
    addon:OpenConfigMenu()
    click(env.StatsProManageProfilesButton)
    click(env.StatsProProfileSetupsButton)
    choose("setup", blank)
    choose("delete-setup")
    click(env.StatsProProfileOperationConfirmButton)
    assert(not root.account.namedSetups, "legacy entries can be removed")
    click(env.StatsProProfileSetupsButton)
    choose("save-setup")
    local input = env.StatsProProfileSetupName
    local annotation = string.char(0xEF, 0xBF, 0xB9)
    local joiner = string.char(0xF0, 0x93, 0x90, 0xB0)
    for _, name in ipairs({ blank, string.char(0xCD, 0x8F), string.char(0xEF, 0xB8, 0x8F),
        string.char(0xE3, 0x85, 0xA4), string.char(0xE2, 0xA0, 0x80),
        annotation, joiner, blank .. " " .. annotation .. joiner, string.char(0xD8, 0x80),
        string.char(0xF0, 0x91, 0x82, 0xBD), string.char(0xE2, 0x83, 0x90) }) do
        assert(ops.NormalizeNameShape(name, 40) == name, "stored keys must remain accessible")
        assert(ops.NormalizeNewName(name .. "A", 40) == name .. "A", "a visible base must be accepted")
        input:SetText(name)
        input:GetScript("OnEnterPressed")(input)
        assert(input:IsVisible() and not root.account.namedSetups, "invisible name must not occupy a setup slot")
    end
    input:SetText(valid)
    input:GetScript("OnEnterPressed")(input)
    assert(root.account.namedSetups[valid], "shaping controls and combining marks stay intact in a name")
    ui.HideManager()
    local draft = addon.settingsUI.context.layoutDraft
    for _, row in ipairs(env.StatsProSplitBoardMain.pool) do
        if row.rowID == "showStamina" then click(row) break end
    end
    local function rename(text)
        if not env.StatsProSplitName or not env.StatsProSplitName:IsShown() then click(env.StatsProLayoutRename) end
        local editor = env.StatsProSplitName
        editor:SetText(text)
        editor:GetScript("OnEnterPressed")(editor)
        return draft:CustomName("showStamina")
    end
    assert(rename(valid) == valid)
    assert(rename(blank) == valid, "an invisible alias cannot replace a visible name")
    assert(rename(annotation) == valid, "an annotation marker cannot replace a visible name")
    assert(rename("  ") == nil, "clearing an alias restores the stat label")
    env.StatsProConfigFrame:Hide()
    addon.smartCompare.Open()
    env.StatsProCompareName:SetText(blank)
    click(env.StatsProCompareSave)
    assert(not root.characters[guid].statReferences, "an invisible name must not occupy a comparison slot")
    env.StatsProCompareName:SetText(joiner)
    click(env.StatsProCompareSave)
    assert(not root.characters[guid].statReferences, "a shaping control cannot occupy a comparison slot")
    env.StatsProCompareName:SetText(valid)
    click(env.StatsProCompareSave)
    assert(root.characters[guid].statReferences[spec][1].name == valid)
    click(env.StatsProCompareClose)
    local ok, imported = ops.ImportTransferToContext(package, sections, guid, spec)
    assert(ok and imported.name ~= blank and imported.name:find("%S"), "imports receive a visible fallback")
end

-- A full registry must leave the entire choice available for a manual retry.
-- A sparse older profile grows when a style first adds its marker and colors.
for _, forever in ipairs({ false, true }) do
    for _, quick in ipairs({ false, true }) do
        local env, addon = fixtures.loadStatsPro("enUS", {
            forever = forever, unitGUID = function() return "Player-1-Retry" end,
            getSpecialization = function() return 1 end, specID = 73,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local runtime, root = addon.dbRuntime, env.StatsProDB
        local settings = runtime.GetActiveSettings()
        settings.appearancePresetID, settings.colors.crit = nil, nil
        local before, budget = runtime.CloneSerializable(root), runtime.NewGraphBudget()
        assert(runtime.ValidateRegistry(root, budget))
        local limit = runtime.maxGraphNodes
        runtime.maxGraphNodes = budget.nodes
        local service, apply
        if quick then
            assert(addon.hudPresets.OpenSetup(true))
            local page = env.StatsProQuickSetupWelcome.statsProView
            click(page.collections.gladiator)
            service, apply = addon.hudPresets, page.apply
        else
            addon:OpenConfigMenu()
            assert(addon.settingsUI.context.layoutDraft:Set("showStamina", not settings.showStamina))
            assert(addon.appearancePresets.StartPreview("runic"))
            service, apply = addon.appearancePresets, env.StatsProLayoutEditorapply
        end
        local choice = assert(service.session)
        click(apply)
        assert(runtime.GetActiveSettings() == settings and sameTree(before, root), "capacity failure is atomic")
        assert(service.session == choice and apply:IsEnabled(), "capacity failure keeps the pinned choice for retry")
        runtime.maxGraphNodes = limit
        click(apply)
        local saved = runtime.GetActiveSettings()
        assert(not service.session and saved.appearancePresetID == (quick and "neon" or "runic"))
        if quick then assert(saved.displayMode == "split")
        else assert(saved.showStamina ~= settings.showStamina, "retry saves the row and style together") end
        assert(runtime.ValidateRegistry(root))
    end
end

-- A role plus a layout replaces the stat choices. A look alone, or choosing
-- Keep my stats, must leave inherited class-dependent rows unset.
for _, choice in ipairs({ "role", "style", "keep" }) do
    local game, product = fixtures.loadStatsPro("enUS", {
        forever = true, unitClassToken = "WARRIOR", unitGUID = function() return "Player-1-Setup" end,
        statsProDB = { dbVersion = 9, showMainStat = true, showDefensive = false, showStamina = true },
    })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(product.profileOps.EnableAccountWide(product.dbRuntime.activeProfileID))
    local function attributes()
        local settings = product.dbRuntime.GetActiveSettings()
        return settings.showStrength, settings.showIntellect
    end
    local strength, intellect = attributes()
    assert(strength == nil and intellect == nil)
    game.SlashCmdList.STATSPRO("setup")
    local view = product.hudPresets.views[1]
    if choice ~= "style" then click(view.buttons.tank) end
    view.setExpanded(true)
    if choice == "keep" then click(view.keepStats) end
    click(view.mode.grid)
    click(view.apply)
    assert(product.dbRuntime.GetActiveSettings().displayMode == "grid")
    strength, intellect = attributes()
    if choice == "role" then
        assert(strength == true and intellect == false, "full setup retains the selected role across classes")
    else
        assert(strength == nil and intellect == nil, "layout only preserves inherited values")
    end
end

-- A role pinned on Stats must survive a detour through another tab. Older
-- profiles can carry both clients' flags, including rows absent from the editor.
for _, client in ipairs({ "retail", "forever", "shared" }) do
    local forever = client ~= "retail"
    for _, collection in ipairs({ false, true }) do
        local function apply(adopt)
            local env, addon, state = fixtures.loadStatsPro("enUS", {
                forever = forever, unitClassToken = "WARRIOR", unitGUID = function() return "Player-1-Adopt" end,
                getSpecialization = function() return 1 end, specID = 73,
                statsProDB = { dbVersion = 9, showCrit = false, showHaste = false, showMainStat = true,
                    showRating = false, showPercentage = false, showMastery = true, showVersatility = true,
                    showStagger = true, showSpeed = false, showLeech = false, showAvoidance = false,
                    showDefensive = false, showMeleeCrit = false, showStamina = true, scale = 1.2 },
            })
            env.__fireEvent("PLAYER_ENTERING_WORLD")
            if client == "shared" then assert(addon.profileOps.EnableAccountWide(addon.dbRuntime.activeProfileID)) end
            addon:OpenConfigMenu()
            local hud, context, runtime = addon.hudPresets, addon.settingsUI.context, addon.dbRuntime
            local before, draft = runtime.CloneSerializable(env.StatsProDB), context.layoutDraft
            local function selectSetup()
                if collection then
                    local view = context.statsTab.quickSetupView
                    if not view.collections.obsidian:IsVisible() then click(view.disclosure) end
                    click(view.collections.obsidian)
                else
                    assert(hud.StartPreview("tank"))
                end
            end
            context.switchToTab(1)
            selectSetup()
            if adopt then
                context.switchToTab(3)
                assert(not hud.session and draft:HasPending())
                click(env.StatsProLayoutEditorundo)
                assert(not draft:HasPending() and sameTree(before, env.StatsProDB))
                click(env.StatsProLayoutEditorredo)
                assert(draft:HasPending())
                click(env.StatsProLayoutEditorcancel)
                assert(not draft:HasPending() and sameTree(before, env.StatsProDB))
                context.switchToTab(1)
                selectSetup()
                context.switchToTab(3)
                click(env.StatsProLayoutEditorapply)
            else
                assert(hud.ApplyPreview())
            end
            assert(runtime.ValidateRegistry(env.StatsProDB))
            -- Flat migrations can leave class-dependent attributes unset.
            -- Compare their effective values alongside the other saved fields.
            local saved = runtime.CloneSerializable(runtime.GetActiveSettings())
            for key in pairs(hud.allowlist) do saved[key] = state.getDB(key) end
            local role = hud.CurrentID()
            if client == "shared" then
                local sharedID = runtime.activeProfileID
                env.__fireEvent("PLAYER_LOGOUT")
                local alt, instance, reader = fixtures.loadStatsPro("enUS", {
                    forever = true, unitClassToken = "MAGE", unitGUID = function() return "Player-1-Mage" end,
                    statsProDB = runtime.CloneSerializable(env.StatsProDB),
                })
                alt.__fireEvent("PLAYER_ENTERING_WORLD")
                assert(alt.StatsProDB.account.accountWideEnabled and instance.dbRuntime.activeProfileID == sharedID)
                assert(reader.getDB("showStrength") and not reader.getDB("showIntellect"),
                    "the Warrior's shared Tank setup must keep Strength when a Mage logs in")
            end
            return saved, role
        end
        local direct, directID = apply(false)
        local adopted, adoptedID = apply(true)
        assert(collection and direct.appearancePresetID == "obsidian" or not collection and directID == "tank")
        assert(adoptedID == directID, "changing tabs cannot turn a pinned role into a custom setup")
        assert(sameTree(adopted, direct), "changing tabs must preserve every saved setup and style field")
    end
end

-- Hiding a parent releases keyboard focus in the client. A paste can
-- arrive in chunks and editing a preview must preserve the same input.
for _, forever in ipairs({ false, true }) do
    local game, addon = fixtures.loadStatsPro("enUS", { forever = forever })
    game.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local manager = game.StatsProManageProfilesButton
    manager:GetScript("OnClick")(manager, "LeftButton")
    addon.profileUI.ShowTransferImportEntry({})
    local input = game.StatsProProfileTransferEditBox
    input:GetParent():HookScript("OnHide", function() input:ClearFocus() end)
    assert(input:HasFocus() and input:IsVisible())
    for _, value in ipairs({ "S", "SP", "", "SP" }) do
        input:SetText(value)
        input:GetScript("OnTextChanged")(input, true)
        assert(input:HasFocus() and input:IsVisible(), "typing dropped profile import focus")
        assert(game.StatsProProfileOperationConfirmButton:IsEnabled() == (value ~= ""))
    end
end

-- A reset on Retail should separate this spec from the templates used at first login.
do
    local function login(guid, specID, db)
        local env, addon, test = fixtures.loadStatsPro("enUS", {
            statsProDB = db, unitGUID = function() return guid end, specIndex = 1, specID = specID,
            unitFullName = function() return "UnitA", "Realm" end, unitClassToken = "WARRIOR", classID = 1,
            getSpecializationInfo = function() return specID, specID == 73 and "Protection" or "Arms", "", 0,
                specID == 73 and "TANK" or "DAMAGER", 1 end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        return env, addon, test
    end
    for _, action in ipairs({ "wipe", "reset all" }) do
        local guid = "Player-1-Protect"
        local env, addon, test = login(guid, 73)
        if action == "reset all" then assert(addon.profileOps.EnableAccountWide(addon.dbRuntime.activeProfileID)) end
        env.SlashCmdList.STATSPRO(action)
        assert(env.__lastStaticPopup)
        env.__acceptStaticPopup()
        local db = env.StatsProDB
        local id = test.profileState().profileID
        assert(id ~= db.account.defaultProfileID and addon.profileOps.CountReferences(db, id).total == 1)
        env.SlashCmdList.STATSPRO("hide")
        assert(not test.profileState().settings.isVisible)
        env.__fireEvent("PLAYER_LOGOUT")
        for _, other in ipairs({ { guid, 71 }, { "Player-1-Other", 73 } }) do
            local copy = addon.dbRuntime.CloneSerializable(db)
            local _, _, otherTest = login(other[1], other[2], copy)
            assert(otherTest.profileState().settings.isVisible, "new assignments must still show their HUD")
            assert(not copy.profiles[id].settings.isVisible, "the original profile keeps its own preference")
        end
    end
end

-- Confirmation can outlive a partially loaded name or a change of character.
for _, forever in ipairs({false,true}) do
    for _, changed in ipairs({false, true}) do
        local guid, full = "Player-1-Initial", false
        local env, addon = fixtures.loadStatsPro("enUS", {
            forever = forever, unitGUID = function() return guid end, specIndex = 1, specID = 73,
            unitFullName = function() return "Alpha", full and "Realm" or nil end,
            unitClassToken = "WARRIOR", classID = 1,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local root = env.StatsProDB
        env.SlashCmdList.STATSPRO("wipe")
        full = true
        if changed then guid = "Player-1-SomeoneElse" end
        env.__acceptStaticPopup()
        if changed then
            assert(rawequal(env.StatsProDB, root), "a different current character must invalidate confirmation")
        else
            local character = env.StatsProDB.characters[guid]
            assert(not rawequal(env.StatsProDB, root) and character.displayName == "Alpha-Realm")
            assert(addon.profileRuntime.activeDisplayName == character.displayName, "late realm reflected after commit")
            addon:OpenConfigMenu()
            assert(env.StatsProActiveProfileButton.statsProText:GetText():find("Alpha-Realm",1,true))
        end
    end
end

print("Retail and Forever profile transfer, scope, fonts and dialog sizing passed")
