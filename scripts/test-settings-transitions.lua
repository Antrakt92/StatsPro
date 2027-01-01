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

    -- The draft indicator is shared by every tab, including when My HUD
    -- skips its board refresh because a profile switch cleared all edits.
    for _, tab in ipairs({ 1, 3 }) do
        local id = 1
        local env, addon, test = loadStatsPro({
            unitGUID = function() return forever and ("Player-" .. id) or "Player-1" end,
            getSpecialization = function() return id end,
            getSpecializationInfo = function(index) return 61 + index, "Mage", "", 0, "DAMAGER", 4 end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        local ui = addon.settingsUI.context
        local first, draft, apply = test.profileState().profileID, ui.layoutDraft, ui.actions.apply
        env.StatsProLayoutEditorrowGap:SetValue(8)
        ui.switchToTab(tab)
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        env.__flushTimers(.04)
        assert(test.profileState().profileID == first and draft:HasPending())
        assert(ui.frame.layoutPending:IsVisible() and apply.changes == 1 and apply:IsVisible(),
            "a world entry with the same owner keeps the pending edit available")
        id = 2
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        env.__flushTimers(.04)
        assert(test.profileState().profileID ~= first and not draft:HasPending() and draft:ChangeCount() == 0)
        assert(not ui.frame.layoutPending:IsVisible() and not ui.actions.undo:IsShown()
            and not ui.layoutActions:IsVisible(), "no previous editor status on a new profile")
        assert(apply.changes == 0 and not apply.countText:IsShown() and not addon.settingsDesign.IsControlEnabled(apply),
            "Apply no longer targets the previous draft")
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

    for _, first in ipairs({ false, true }) do
        for _, command in ipairs({ "compare", "edit", "setup", "reset", "wipe", "import" }) do
            local env, addon = loadStatsPro({ testSharedFontsNotice = true, statsProDB = { fontSize = 14 },
                swiftStatsDB = { fontSize = 22 }, unitGUID = function() return "Player-Notice" end, specIndex = 1, specID = 73 })
            env.__fireEvent("PLAYER_ENTERING_WORLD")
            if first then
                env.__flushTimers(.6)
                assert(addon.sharedFonts.notice:IsVisible())
            end
            env.SlashCmdList.STATSPRO(command)
            local surface = command == "edit" and env.StatsProCanvasBar
                or command == "setup" and env.StatsProQuickSetupWelcome or command == "compare" and env.StatsProCompare
                or env.__lastStaticPopup
            if env.__lastStaticPopup then env.StaticPopup1 = env.__lastStaticPopup end
            assert(surface and surface:IsVisible(), command)
            env.__flushTimers(.6)
            local notice = addon.sharedFonts.notice
            assert(not (notice and notice:IsVisible()), "automatic font notice interrupted " .. command)
            if command == "edit" then
                local after = env.C_Timer.After
                env.C_Timer.After = function(delay, callback)
                    if first and delay == 0 then error("timer unavailable") end
                    return after(delay, callback)
                end
                addon.hudLayout.ReturnToLayout()
                env.C_Timer.After = after
                assert(not (notice and notice:IsVisible()), "notice raced the return to Settings")
                for _, frame in ipairs(env.__frames) do
                    local update = frame:GetScript("OnUpdate")
                    if update and frame:IsVisible() then update(frame, .05) end
                end
                assert(not addon.sharedFonts.noticeTickRetry)
                assert(not (notice and notice:IsVisible()), "notice overlapped Settings on retry")
                env.__flushTimers(.1)
                assert(env.StatsProConfigFrame:IsVisible())
                env.StatsProConfigFrame:Hide()
            elseif env.__lastStaticPopup then
                env.__cancelStaticPopup()
            else
                surface:Hide()
            end
            env.__flushTimers(.1)
            assert(addon.sharedFonts.notice and addon.sharedFonts.notice:IsVisible(),
                "a deferred notice returns after closing " .. command)
        end
    end

    do
        local env, addon, test = loadStatsPro({ testSharedFontsNotice = true,
            unitGUID = function() return "Player-FontReload" end, specIndex = 1, specID = 73 })
        local enabled, saves = 0, 0
        local api = env.C_AddOns
        rawset(api, "DoesAddOnExist", function() return true end)
        rawset(api, "IsAddOnLoaded", function() return false, false end)
        rawset(api, "GetAddOnEnableState", function() return enabled end)
        rawset(api, "EnableAddOn", function() enabled = 2 end)
        rawset(api, "SaveAddOns", function() saves = saves + 1 end)
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        addon:OpenConfigMenu()
        local ui, shared = addon.settingsUI.context, addon.sharedFonts
        local previous = test.profileState().settings.showStamina
        local function changeStat()
            ui.switchToTab(1)
            local stamina = forever and env.StatsProForeverStamina or env.StatsProStaminaCheck
            stamina:SetChecked(not stamina:GetChecked())
            click(stamina)
            ui.switchToTab(3)
            assert(ui.layoutDraft:HasPending())
            click(shared.marker)
            assert(shared.notice:IsVisible())
            local button = shared.notice.copy
            assert(not button:IsEnabled() and shared.notice.body:GetText():find("Apply or discard", 1, true))
            click(button)
            assert(ui.layoutDraft:HasPending() and test.profileState().settings.showStamina == previous)
        end
        changeStat()
        assert(enabled == 0 and saves == 0 and env.__reloadUICalls == 0)
        click(ui.actions.cancel)
        assert(shared.notice.copy:IsEnabled() and not ui.layoutDraft:HasPending(),
            "Discard unlocks the button in the open notice")
        assert(ui.layoutDraft:Set("showStamina", not previous))
        assert(not shared.notice.copy:IsEnabled())
        click(ui.actions.apply)
        previous = test.profileState().settings.showStamina
        local button = shared.notice.copy
        assert(button:IsEnabled() and shared.notice.body:GetText():lower():find("reload", 1, true))
        click(button)
        assert(enabled == 2 and saves == 1 and env.__reloadUICalls == 1)
        click(shared.notice.close)
        changeStat()
        assert(saves == 1 and env.__reloadUICalls == 1, "an explicit retry also respects the pending draft")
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
