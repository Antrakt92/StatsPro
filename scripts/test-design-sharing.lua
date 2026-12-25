-- Shared designs use a separate, appearance-only protocol on Retail and Forever.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function click(control)
    assert(control:IsVisible() and control:IsEnabled(), control:GetName())
    assert(control:GetScript("OnClick"))(control, "LeftButton")
end
local function start(forever, lateClass)
    local state, secret = {}, {}
    local env, addon, api = fixtures.loadStatsPro("enUS", {
        forever = forever, unitClassToken = lateClass and "" or (forever and "HUNTER" or "MAGE"),
        issecretvalue = function(value) return rawequal(value, secret) end,
        inCombatLockdown = function() return state.combat == true end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    assert(env.StatsProConfigFrame.activeTabIndex == 2, "My HUD is the entry point")
    env.StatsProConfigFrame.SwitchToTab(3)
    click(env.StatsProAppearancePresetsDisclosure)
    local styles, transfer = addon.appearancePresets, addon.profileTransfer
    assert(not styles.ReadDesign(secret))
    local function pack(body)
        return "SPD1:" .. transfer.Adler32(body) .. ":" .. transfer.Base64Encode(body)
    end
    for _, code in ipairs({ "", "SPD1:", "SPF1:", "SPP1:", pack(""), pack("@unknown"),
        pack("@custom"), pack("font=wrong"), pack("1,,2"), string.rep("a", 8193) }) do
        assert(not styles.ReadDesign(code))
    end
    state.env, state.styles, state.api, state.addon = env, styles, api, addon
    state.transfer, state.pack = transfer, pack
    return state
end

local retail, forever = start(false), start(true)
for _, target in ipairs({ retail, forever }) do
    local source = target == retail and forever or retail
    local styles, transfer, pack = target.styles, target.transfer, target.pack
    for _, name in ipairs(source.styles.order) do
        local theme = source.styles.BuildCandidate(source.styles.definitions[name])
        theme.appearancePresetID = name
        local code = assert(source.styles.EncodeDesign(theme))
        assert(#code < 64 and not transfer.Parse(code))
        local entry = assert(styles.ReadDesign(code))
        assert(entry.id == name)
        assert(target.addon.presetRuntime.ValuesEqual(entry.payload, styles.BuildCandidate(styles.definitions[name])))
    end
    local env = source.env
    local db = source.api.profileState().settings
    db.fontSize, db.appearancePresetID = 19, "custom"
    db.colors = source.styles.BuildCandidate(source.styles.definitions.default).colors
    db.colors.crit.r = .123456789012345
    if source == forever then db.colors.foreverAgility.g = .4242 end
    click(env.StatsProShareDesign)
    local code = env.StatsProDesignCode:GetText()
    assert(code:match("^SPD1:") and #code < 8192)
    local self = assert(source.styles.ReadDesign(code))
    assert(self.id == "custom" and self.payload.fontSize == 19)
    assert(source.addon.presetRuntime.ValuesEqual(self.payload.colors, db.colors))
    assert(not transfer.Parse(code) and not source.transfer.Parse(code))
    local body = transfer.Base64Decode(code:match(":([^:]+)$"))
    assert(not body:find("font") and not body:find("Player"))
    assert(not styles.ReadDesign(code:sub(1, -3)))
    for _, bad in ipairs({ "@" .. body, body .. ",", body .. ",1", body:gsub(",[^,]+$", ""),
        body:gsub("^[^,]+", "5000"), body:gsub("^[^,]+", "nan"), body:gsub(",[^,]+$", ",-1"),
        body:gsub(",[^,]+$", ",1e500"), (body:gsub(",[^,]+$", ",2")) }) do
        assert(not styles.ReadDesign(pack(bad)), "malformed design accepted")
    end
    local settings = target.api.profileState().settings
    local layout, font, profile = settings.hudLayout, settings.font, target.api.profileState().profileID
    settings.fontSize = 14
    local size = settings.fontSize
    if target == forever then
        settings.colors = styles.BuildCandidate(styles.definitions.default).colors
        settings.colors.foreverAgility.g = .789
    end
    local input = target.env.StatsProDesignCode
    input:SetText(code)
    target.combat = true
    click(target.env.StatsProPreviewDesign)
    assert(not styles.session, "combat must block previews")
    target.combat = nil
    input:SetText(code .. "a")
    click(target.env.StatsProPreviewDesign)
    assert(not styles.session)
    input:SetText(code)
    click(target.env.StatsProPreviewDesign)
    local preview = assert(styles.session).candidate
    assert(preview.fontSize == 19 and preview.colors.crit.r == db.colors.crit.r)
    assert(not preview.font and not preview.hudLayout)
    if target == forever then assert(preview.colors.foreverAgility.g == .789)
    else assert(not preview.colors.foreverAgility) end
    assert(target.api.profileState().settings.fontSize == size)
    assert(styles.CancelPreview())
    assert(target.api.profileState().settings.fontSize == size)
    input:SetText(code)
    input:GetScript("OnEnterPressed")(input)
    assert(styles.ApplyPreview())
    local updated = target.api.profileState().settings
    assert(updated.fontSize == 19 and updated.font == font and updated.hudLayout == layout)
    assert(profile == target.api.profileState().profileID)
    assert(styles.StartPreview("tactical"))
    click(target.env.StatsProShareDesign)
    assert(source.styles.ReadDesign(input:GetText()).id == "tactical")
    assert(styles.CancelPreview())
    -- The smoke client does not propagate parent OnHide events to descendants.
    input:Hide()
    assert(input:GetText() == "")
    input:Show()
end
-- The first clean class read can happen on the import click itself.
for _, isForever in ipairs({ false, true }) do
    for _, name in ipairs({ "crest", "class" }) do
        local target = start(isForever, true)
        local env, styles = target.env, target.styles
        assert(not styles.ResolveAccent())
        local code = target.pack("@" .. name)
        env.StatsProDesignCode:SetText(code)
        env.UnitClass = function() return "Mage", "MAGE", 8 end
        click(env.StatsProPreviewDesign)
        local preview = assert(styles.session).candidate
        assert(target.addon.presetRuntime.ValuesEqual(preview, styles.BuildCandidate(styles.definitions[name])),
            (isForever and "Forever " or "Retail ") .. name .. " imported the unresolved class palette")
        assert(styles.ApplyPreview() and styles.CurrentID() == name)
        click(env.StatsProShareDesign)
        assert(env.StatsProDesignCode:GetText() == code)
    end
end
-- Imported designs and a layout change share a single draft and transaction.
-- The exported style must stay portable even when this character has pending edits.
for _, isForever in ipairs({ false, true }) do
    local target = start(isForever)
    local game, styles, api = target.env, target.styles, target.api
    local route = target.addon.settingsUI.context.layoutDraft
    local host, ui = game.StatsProConfigFrame, styles.ui
    local before = game.CopyTable(game.StatsProDB)
    local function stage()
        host.SwitchToTab(2)
        click(game.StatsProLayoutMode3)
        assert(route:Get("displayMode") == "split" and api.profileState().settings.displayMode == "flat")
        host.SwitchToTab(3)
        game.StatsProDesignCode:SetText(target.pack("@arcane"))
        click(game.StatsProPreviewDesign)
        assert(styles.session.presetID == "arcane" and route:Get("displayMode") == "split")
        click(game.StatsProShareDesign)
        assert(game.StatsProDesignCode:GetText() == target.pack("@arcane"), "share only the draft design")
        host.SwitchToTab(1)
        assert(ui.actions == game.StatsProLayoutActions and ui.apply == game.StatsProLayoutEditorapply
            and ui.cancel == game.StatsProLayoutEditorcancel, "all tabs share the same actions")
        assert(target.addon.presetRuntime.ValuesEqual(before, game.StatsProDB))
    end
    stage()
    click(game.StatsProLayoutEditorundo)
    assert(not styles.session and route:Get("displayMode") == "split", "undo style, retain layout")
    click(game.StatsProLayoutEditorundo)
    assert(not styles.session and route:Get("displayMode") == "flat" and not ui.apply:IsEnabled())
    host.SwitchToTab(3)
    click(game.StatsProLayoutEditorredo)
    assert(not styles.session and route:Get("displayMode") == "split")
    click(game.StatsProLayoutEditorredo)
    assert(styles.session.presetID == "arcane" and route:Get("displayMode") == "split")
    click(ui.cancel)
    assert(not styles.session and not route:HasActions() and route:Get("displayMode") == "flat")
    stage()
    host:Hide()
    target.addon:OpenConfigMenu()
    assert(not styles.session and not route:HasActions() and route:Get("displayMode") == "flat")
    stage()
    api.profileOps.setFailureStage("commit")
    click(ui.apply)
    api.profileOps.setFailureStage(nil)
    assert(target.addon.presetRuntime.ValuesEqual(before, game.StatsProDB), "failed commit is atomic")
    assert(styles.session.presetID == "arcane" and route:Get("displayMode") == "split", "retry the same draft")
    click(ui.apply)
    assert(not styles.session and not route:HasActions())
    assert(styles.CurrentID() == "arcane" and api.profileState().settings.displayMode == "split")
end
-- Sharing and A/B capture the same colors as Apply, including an override
-- made in All stats. Do not copy the pending panel arrangement into a style.
for _, isForever in ipairs({ false, true }) do
    local target = start(isForever)
    local game, styles = target.env, target.styles
    local host, route = game.StatsProConfigFrame, target.addon.settingsUI.context.layoutDraft
    local before = game.CopyTable(target.api.profileState().settings)
    click(styles.ui.buttons.arcane)
    host.SwitchToTab(2)
    click(game.StatsProLayoutMode3)
    host.SwitchToTab(3)
    click(styles.ui.disclosure)
    local match = not route:Get("matchValueColorToStat")
    game.StatsProMatchColorCheck:SetChecked(match)
    click(game.StatsProMatchColorCheck)
    host.SwitchToTab(1)
    local color = { r = .1234, g = .2, b = .1 }
    assert(route:SetSwatch("crit", color))
    local auto = not route:Get("useAutoColorDurability")
    game.StatsProAutoColorCheck:SetChecked(auto)
    click(game.StatsProAutoColorCheck)
    assert(route:Get("matchValueColorToStat") == match and route:Get("useAutoColorDurability") == auto)
    host.SwitchToTab(3)
    click(styles.ui.disclosure)
    click(game.StatsProShareDesign)
    local shared = assert(styles.ReadDesign(game.StatsProDesignCode:GetText()))
    assert(shared.id == "custom" and shared.payload.colors.crit.r == color.r,
        "share includes unsaved swatches")
    assert(shared.payload.matchValueColorToStat == match and shared.payload.useAutoColorDurability == auto,
        "share includes the current color options")
    assert(not shared.payload.hudLayout and not shared.payload.displayMode)
    click(game.StatsProStyleSaveA)
    assert(target.addon.presetRuntime.ValuesEqual(before, target.api.profileState().settings))
    click(styles.ui.apply)
    local applied = target.api.profileState().settings
    assert(styles.CurrentID() == "custom" and applied.colors.crit.r == color.r and applied.displayMode == "split")
    assert(applied.matchValueColorToStat == match and applied.useAutoColorDurability == auto,
        "manual color options win even if the user's choice equals the pre-theme profile")
    click(game.StatsProStyleA)
    assert(styles.session.slot == "A" and styles.session.candidate.colors.crit.r == color.r)
    assert(styles.session.candidate.matchValueColorToStat == match and styles.session.candidate.useAutoColorDurability == auto)
    assert(not styles.session.candidate.displayMode and not styles.session.candidate.hudLayout)
end
-- Export the colors the HUD actually shows, even with old numeric strings
-- or channels outside the supported range. Export must not rewrite them.
for _, isForever in ipairs({ false, true }) do
    local target = start(isForever)
    local settings, transfer = target.api.profileState().settings, target.transfer
    settings.appearancePresetID = "custom"
    settings.colors = { stamina = { r = ".11", g = "2", b = -.5 } }
    local visible = target.addon.settingsUI.context.layoutDraft:Color("stamina")
    assert(visible.r == .11 and visible.g == 1 and visible.b == 0)
    local package = assert(transfer.Parse(assert(transfer.Serialize("Legacy", settings, { appearance = true }))))
    click(target.env.StatsProShareDesign)
    local shared = assert(target.styles.ReadDesign(target.env.StatsProDesignCode:GetText()))
    for _, key in ipairs({ "r", "g", "b" }) do
        assert(package.values["colors.stamina." .. key] == visible[key], "profile exported a different color")
        assert(shared.payload.colors.stamina[key] == visible[key], "design exported a different color")
    end
    assert(settings.colors.stamina.r == ".11" and settings.colors.stamina.g == "2" and settings.colors.stamina.b == -.5)
end
print("StatsPro shared design round trips, preview and isolation passed")
