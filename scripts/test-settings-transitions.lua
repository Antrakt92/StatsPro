-- Real Settings handlers, delayed first-run tasks and either ordering of the
-- combat event and lockdown API. Exercise both clients with isolated profiles.
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function click(button) button:GetScript("OnClick")(button, "LeftButton") end

-- Loading another client in the same process must not rebind the first
-- client's handlers or leak changes to optional frame methods.
do
    local first, retail = fixtures.loadStatsPro("enUS")
    local second, classic = fixtures.loadStatsPro("ruRU", { forever = true })
    second.ColorPickerFrame.HookScript = nil
    first.__fireEvent("PLAYER_ENTERING_WORLD")
    second.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(getfenv(retail.OpenConfigMenu) == first and getfenv(classic.OpenConfigMenu) == second)
    assert(first.ColorPickerFrame.HookScript and not second.ColorPickerFrame.HookScript)
    assert(first.StatsProDB ~= second.StatsProDB and first.StatsProFrame.scripts ~= second.StatsProFrame.scripts)
    retail:OpenConfigMenu()
    assert(first.StatsProConfigFrame:IsVisible() and not second.StatsProConfigFrame)
end

for _, forever in ipairs({ false, true }) do
    local function loadStatsPro(options)
        options = options or {}
        options.forever = forever
        return fixtures.loadStatsPro("enUS", options)
    end

    -- A paused theme still belongs to the editor. Closing Settings must offer
    -- the same choice as before combat, without applying the saved preview.
    for _, discard in ipairs({ false, true }) do
        local combat = false
        local env, addon = loadStatsPro({ inCombatLockdown = function() return combat end })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        local ui = addon.settingsUI.context
        local draft, themes = ui.layoutDraft, addon.appearancePresets
        local previous = themes.CurrentID()
        ui.switchToTab(3)
        ui.setGallery(true)
        click(themes.ui.buttons.arcane)
        local count = draft:ChangeCount()
        assert(count > 0 and draft:HasPending() and not draft:IsDirty())
        combat = true
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        addon:RunUpdateStatsSafe()
        assert(not themes.session and draft.pausedStyle and draft:HasPending()
            and draft:ChangeCount() == count, "suspending the theme must preserve the draft")
        if discard then env.SlashCmdList.STATSPRO("") else env[ui.escapeGuard.target]:Hide() end
        assert(ui.frame:IsVisible() and ui.prompt:IsVisible())
        assert(not addon.settingsDesign.IsControlEnabled(env.StatsProSettingsPrimary))
        click(env.StatsProSettingsPrimary)
        assert(ui.prompt:IsVisible() and draft:HasPending(), "a blocked Apply keeps the prompt open")
        click(discard and env.StatsProSettingsSecondary or env.StatsProSettingsStay)
        assert(not ui.prompt:IsVisible())
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        if discard then
            assert(not ui.frame:IsVisible() and not draft.pausedStyle and not themes.session)
            assert(themes.CurrentID() == previous)
        else
            assert(ui.frame:IsVisible() and themes.session.presetID == "arcane" and draft:ChangeCount() == count)
            env[ui.escapeGuard.target]:Hide()
            assert(ui.prompt:IsVisible() and addon.settingsDesign.IsControlEnabled(env.StatsProSettingsPrimary))
            click(env.StatsProSettingsPrimary)
            assert(not ui.frame:IsVisible() and not draft:HasPending() and themes.CurrentID() == "arcane")
        end
    end

    do
        local env, addon = loadStatsPro()
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        local ui = addon.settingsUI.context
        ui.switchToTab(2)
        local gap = env.StatsProLayoutEditorrowGap
        gap:SetValue(8)
        click(env.StatsProLayoutEditorreset)
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        local primary, secondary = env.StatsProSettingsPrimary, env.StatsProSettingsSecondary
        assert(not primary:IsEnabled() and not secondary:IsEnabled(), "both reset choices wait for combat exit")
        click(secondary)
        assert(ui.prompt:IsVisible() and gap:GetValue() == 8)
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(primary:IsEnabled() and secondary:IsEnabled())
        click(secondary)
        assert(not ui.prompt:IsVisible() and gap:GetValue() == 0)
        gap:SetValue(6)
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        env[ui.escapeGuard.target]:Hide()
        assert(ui.prompt:IsVisible() and secondary:IsEnabled(), "reused prompt still allows Discard")
        click(secondary)
        assert(not ui.frame:IsVisible())
    end

    -- A first-run timer must yield to the task opened by the player.
    for _, command in ipairs({ "compare", "reset", "wipe", "import" }) do
        local env, addon = loadStatsPro({ testWelcomeEnabled = true,
            unitGUID = function() return "Player-Welcome" end, specIndex = 1, specID = 73 })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        if command == "import" then env.SwiftStatsDB = { fontSize = 22 } end
        env.SlashCmdList.STATSPRO(command)
        local function active()
            if command == "compare" then return addon.smartCompare.open end
            return env.__lastStaticPopup
        end
        local dialog = assert(active())
        env.__flushTimers(.6)
        local welcome = addon.hudPresets.welcome
        assert(dialog == active() and not (welcome and welcome:IsShown()), "welcome interrupts " .. command)
        assert(env.StatsProDB.account.quickSetupSeen == false)
        if command == "compare" then addon.smartCompare.Reset() else env.__cancelStaticPopup() end
        assert(addon.hudPresets.MaybeShowWelcome() and addon.hudPresets.welcome:IsShown())
    end

    -- Combat entry cancels old confirmation dialogs. Reissuing the command
    -- before the lockdown API catches up must not open another one.
    for _, damaged in ipairs({ false, true }) do
        local env, addon, test = loadStatsPro({
            statsProDB = damaged and { dbVersion = 11, account = {} } or { fontSize = 19 },
            swiftStatsDB = { fontSize = 22 },
            unitGUID = function() return "Player-Popup" end,
            specIndex = 1, specID = 73,
            inCombatLockdown = function() return false end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local root = env.StatsProDB
        assert((addon.dbRuntime.mode == "corrupt") == damaged)
        local commands = damaged and { "wipe" } or { "reset", "import", "wipe" }
        for _, command in ipairs(commands) do
            env.__fireEvent("PLAYER_REGEN_DISABLED")
            local count = env.__staticPopupShows
            env.SlashCmdList.STATSPRO(command)
            assert(env.__staticPopupShows == count and not env.__lastStaticPopup,
                command .. " must respect combat entry before the API updates")
            local pending = test.destructivePromptState()
            assert(not pending.wipePending and not pending.importPending and not pending.resetPending)
            assert(test.profileViewModel().canMutate == false)
            if not damaged then
                local allowed, reason = test.hudPresets.startPreview("tank")
                assert(not allowed and reason == "combat", "a preview must also wait for combat exit")
            end
            env.__fireEvent("PLAYER_REGEN_ENABLED")
            env.__flushTimers()
            assert(env.__staticPopupShows == count, "combat exit must not replay the command")
            env.SlashCmdList.STATSPRO(command)
            assert(env.__staticPopupShows == count + 1 and env.__lastStaticPopup,
                command .. " can be confirmed outside combat")
            env.__cancelStaticPopup()
            assert(env.StatsProDB == root)
        end
    end

    do
        local env, addon = loadStatsPro({ testWelcomeEnabled = true, unitGUID = function() return "Player-Early" end,
            specIndex = 1, specID = 73 })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        addon:OpenConfigMenu()
        env.SlashCmdList.STATSPRO("reset")
        local prompt = assert(env.__lastStaticPopup)
        env.__flushTimers(.6)
        assert(prompt == env.__lastStaticPopup and env.StatsProDB.account.quickSetupSeen,
            "opening Settings before a confirmation still counts as discovery")
        env.__cancelStaticPopup()
    end

    do
        local combat = false
        local env, addon, test = loadStatsPro({ unitGUID = function() return "Player-Lag" end,
            specIndex = 1, specID = 73, inCombatLockdown = function() return combat end })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        click(env.StatsProManageProfilesButton)
        local button = env.StatsProProfileSetupsButton
        assert(button:IsVisible() and button:IsEnabled())
        combat = true
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(addon:RunUpdateStatsSafe() and not test.profileViewModel().canMutate and not button:IsEnabled())
        combat = false
        assert(addon:RunUpdateStatsSafe() and test.profileViewModel().canMutate and button:IsEnabled(),
            "Profile actions recover when lockdown ends after the regen event")
        local count = addon.profileUI.refreshCount
        assert(addon:RunUpdateStatsSafe() and addon.profileUI.refreshCount == count, "no repeated repaint")
    end

    do
        local combat = false
        local env = loadStatsPro({ testWelcomeEnabled = true, inCombatLockdown = function() return combat end })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        env.__flushTimers(.6)
        combat = true
        env.__fireEvent("PLAYER_REGEN_DISABLED")
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        local frame = env.StatsProQuickSetupWelcome
        assert(frame:IsVisible())
        combat = true
        click(frame.statsProView.apply)
        assert(frame:IsVisible() and not env.StatsProDB.account.quickSetupSeen,
            "API-first combat entry must not commit an unchanged setup")
        combat = false
        click(frame.statsProView.apply)
        assert(not frame:IsVisible() and env.StatsProDB.account.quickSetupSeen)
    end
end
print("Settings and combat transitions passed on Retail and Forever")
