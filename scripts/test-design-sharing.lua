-- Shared designs use a separate, appearance-only protocol on Retail and Forever.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function click(control)
    assert(control:IsVisible(), control:GetName())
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
print("StatsPro shared design round trips, preview and isolation passed")
