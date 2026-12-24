-- Consumer-owned UI and persistence; the shared coordinator never writes this DB.
local _, addon = ...
local shared = addon.sharedFonts
local function locale()
    local account = addon.dbRuntime.GetAccount()
    local chosen = addon.fontRuntime.DraftText("forceLocale") or (account and account.forceLocale)
    return shared.snapshot.messages[chosen] and chosen or GetLocale()
end
local function message(key, value) return shared.Message(locale(), key, value) end
local function packageKey(body)
    if shared.status == 'available' then return 'ready' end
    if shared.status == 'provider-disabled' then return shared.actionResult == 'failed' and 'enableFailed' or 'disabled' end
    if shared.status == 'provider-not-loaded' then return shared.actionResult == 'reload-required' and 'reloadRequired' or 'notLoaded' end
    if shared.status == 'provider-incompatible' then return 'incompatible' end
    return body and 'missing' or 'settingsMissing'
end
local function visible(frame)
    if not frame then return false end
    local method = frame.IsVisible or frame.IsShown
    local ok, shown = pcall(method, frame)
    return ok and shown == true
end
function shared.Guidance()
    local guidance = shared.status ~= 'available' and message(packageKey()) or nil
    local preferred = addon.fontRuntime.preferredPath()
    local record = shared.Lookup(preferred)
    if record and record ~= shared.baseline then
        local usable = addon.fontRuntime.usablePath(preferred)
        if not usable then
            if shared.status == 'available' then return message('assetUnavailable') .. ' ' .. record.name, true end
            return guidance .. '\n' .. message('selectedMissing', record.name), true
        end
    end
    if guidance then return guidance, shared.status == 'provider-incompatible' end
    return nil, false
end
function shared.UpdateGuidance()
    if visible(shared.notice) then shared.UpdateNoticeAction() end
    local marker = shared.marker
    if not marker then return end
    local text, warning = shared.Guidance()
    marker.statsProSharedFontText = text
    if text then
        marker:SetText(warning and '!' or 'i')
        marker:Show()
    else marker:Hide() end
end
function shared.CopyLink(confirm)
    if shared.status == 'available' or shared.status == 'provider-disabled' or shared.status == 'provider-not-loaded' then return false end
    local links = shared.snapshot.links
    local url = links.curseforge or links.wago or links.github
    if type(url) ~= 'string' or addon.profileRuntime.ReadCombatState() ~= false then return false end
    addon.developerLinks.sharedFonts = { label = message('copyTitle'), url = url, key = 'sharedFonts' }
    local shown, dialog = addon.developerLinks.Show('sharedFonts')
    local function failedCopy()
        pcall(_G.StaticPopup_Hide, addon.developerLinks.popupKey)
        return false
    end
    if not shown or not visible(dialog) then return failedCopy() end
    local ok, editBox = pcall(dialog.GetEditBox, dialog)
    if not ok or not editBox or not visible(editBox) then return failedCopy() end
    if confirm then confirm() end
    shared.HideNotice()
    return true
end
function shared.HideNotice()
    if shared.notice then shared.notice:Hide() end
end
function shared.UpdateNoticeAction()
    local frame = shared.notice
    if not frame or not frame.sharedFontsReady then return end
    frame.title:SetText(message('title'))
    frame.close:SetText(message('gotIt'))
    local body = message(packageKey(true))
    if shared.status == 'available' then
        local guidance, warning = shared.Guidance()
        if warning then body = guidance end
    end
    frame.body:SetText(body)
    local links = shared.snapshot.links
    local hasLink = links.curseforge or links.wago or links.github
    frame.action = nil
    if shared.status == 'provider-disabled' then
        frame.action = 'enable'
    elseif shared.status == 'provider-not-loaded'
        and (shared.actionResult == 'reload-required' or shared.actionResult == 'save-required') then
        frame.action = 'reload'
    end
    if frame.action then
        frame.copy:SetText(message(frame.action))
        frame.copy:Show()
        frame.copy:Enable()
    elseif shared.status == 'provider-not-loaded' or shared.status == 'available' then
        frame.copy:Hide()
        frame.copy:Disable()
    else
        frame.action = 'copy'
        frame.copy:SetText(message(hasLink and 'copyLink' or 'linkUnavailable'))
        frame.copy:Show()
        if hasLink then frame.copy:Enable() else frame.copy:Disable() end
    end
end
function shared.ShowNotice(confirm, suspend)
    local frame = shared.notice
    if frame and not frame.sharedFontsReady then frame:Hide(); shared.notice = nil; frame = nil end
    if not frame then
        frame = CreateFrame('Frame', 'StatsProSharedFontsNotice', UIParent, 'BackdropTemplate')
        shared.notice = frame
        frame:Hide()
        frame:SetSize(480, 280)
        frame:SetPoint('CENTER')
        frame:SetFrameStrata('DIALOG')
        frame:EnableMouse(true)
        frame:SetClampedToScreen(true)
        addon.settingsDesign.ApplySurface(frame, 'window')
        local title = frame:CreateFontString(nil, 'OVERLAY')
        addon.settingsDesign.ApplyTextRole(title, 'title')
        title:SetPoint('TOPLEFT', 22, -20)
        title:SetPoint('TOPRIGHT', -22, -20)
        title:SetJustifyH('LEFT')
        frame.title = title
        local body = frame:CreateFontString(nil, 'OVERLAY')
        addon.settingsDesign.ApplyTextRole(body, 'body')
        body:SetPoint('TOPLEFT', 22, -58)
        body:SetSize(436, 150)
        body:SetJustifyH('LEFT')
        body:SetJustifyV('TOP')
        body:SetWordWrap(true)
        frame.body = body
        local close = addon.settingsDesign.CreateShellButton(frame, nil, 'primary')
        close:SetPoint('BOTTOMRIGHT', -22, 20)
        close:SetSize(120, 28)
        close:SetScript('OnClick', function()
            if frame.confirm then frame.confirm() end
            frame:Hide()
        end)
        frame.close = close
        local x = CreateFrame('Button', nil, frame, 'UIPanelCloseButton')
        x:SetPoint('TOPRIGHT', -12, -12)
        addon.settingsDesign.StyleCloseButton(x)
        x:SetScript('OnClick', function()
            if frame.confirm then frame.confirm() end
            frame:Hide()
        end)
        frame.x = x
        local copy = addon.settingsDesign.CreateShellButton(frame, nil, 'field')
        copy:SetPoint('BOTTOMLEFT', 22, 20)
        copy:SetSize(240, 28)
        copy:SetScript('OnClick', function()
            if not visible(frame) or not visible(copy) then return end
            local action = frame.action
            if action == 'enable' then
                shared.EnableProvider()
                shared.UpdateGuidance()
            elseif action == 'reload' then
                shared.ReloadProvider()
                shared.UpdateGuidance()
            elseif action == 'copy' then shared.CopyLink(frame.confirm) end
        end)
        frame.copy = copy
        frame:SetScript('OnHide', function()
            _G.AntraktWindowLayers.Unregister(frame)
            if frame.suspend then frame.suspend() end
        end)
        frame:SetScript('OnMouseDown', function() _G.AntraktWindowLayers.Focus(frame) end)
        frame:SetPropagateKeyboardInput(true)
        frame:EnableKeyboard(true)
        frame:SetScript('OnKeyDown', function(_, key)
            if key == 'ESCAPE' and addon.profileRuntime.ReadCombatState() == false then
                frame:SetPropagateKeyboardInput(false)
                if frame.confirm then frame.confirm() end
                frame:Hide()
            else frame:SetPropagateKeyboardInput(true) end
        end)
    end
    frame.sharedFontsReady = true
    frame.confirm, frame.suspend = confirm, suspend
    shared.UpdateNoticeAction()
    frame:SetPropagateKeyboardInput(true)
    addon.settingsDesign.FitRootFrame(frame)
    _G.AntraktWindowLayers.Register(frame)
    frame:Show()
    _G.AntraktWindowLayers.Focus(frame)
    return visible(frame)
end
function shared.RefreshNoticeState()
    if not shared.noticeCallbacks then return end
    local account = addon.dbRuntime.GetAccount()
    local state = account and account.sharedFontsNotice
    -- Older automatic resolution was not a user acknowledgement.
    local runtimeState = state
    if runtimeState == 'satisfied' then runtimeState = nil end
    if not shared.noticeRegistered or shared.registeredNoticeState ~= runtimeState then
        shared.noticeCallbacks.state = runtimeState
        if shared.coordinator:Register('StatsPro', shared.noticeCallbacks) then
            shared.noticeRegistered = true
            shared.registeredNoticeState = runtimeState
        end
    end
    if visible(shared.notice) then shared.UpdateNoticeAction() end
end
function shared.RequestNotice()
    if not shared.noticeInitialized or (addon.__statsproSmoke and not addon.__testSharedFontsNoticeEnabled) then return end
    shared.RefreshNoticeState()
    shared.coordinator:RequestShow()
end
function shared.PersistAcknowledgement()
    local root = addon.dbRuntime.GetWritableRoot(false)
    if not root or addon.profileRuntime.ReadCombatState() ~= false then return false end
    return addon.dbRuntime.StoreField(root.account, "sharedFontsNotice", "acknowledged")
end
local function scheduleNotice(delay)
    if not pcall(C_Timer.After, delay, shared.RequestNotice) then shared.RequestNotice() end
end
function shared.InitializeNotice()
    shared.noticeInitialized = true
    shared.coordinator = addon.AntraktFontNotice.GetCoordinator()
    shared.noticeRegistered = false
    shared.noticeCallbacks = {
        canShow = function()
            if addon.profileRuntime.ReadCombatState() ~= false then return false end
            if not shared.manualRequest and not addon.dbRuntime.GetWritableRoot(false) then return false end
            shared.noticeHooks = shared.noticeHooks or {}
            local surfaces = { welcome=addon.hudPresets.welcome,
                settings=not shared.manualRequest and addon.settingsUI.frame or nil,
                manager=addon.profileUI.manager, operation=addon.profileUI.operationDialog }
            for index = 1, 4 do surfaces['popup' .. index] = rawget(_G, 'StaticPopup' .. index) end
            for _, surface in pairs(surfaces) do
                if not shared.noticeHooks[surface] then
                    shared.noticeHooks[surface] = true
                    surface:HookScript('OnHide', function() scheduleNotice(0) end)
                end
                if visible(surface) then return false end
            end
            if addon.profileRuntime.transitioning then return false end
            return true
        end,
        show = shared.ShowNotice,
        acknowledge = shared.PersistAcknowledgement,
        dismiss = shared.HideNotice,
    }
    shared.RefreshNoticeState()
    if not addon.__statsproSmoke or addon.__testSharedFontsNoticeEnabled then
        scheduleNotice(0.6)
    end
end
function shared.AttachGuidance(dropdown)
    local marker = addon.settingsDesign.CreateShellButton(dropdown, nil, 'field')
    marker:SetPoint('LEFT', dropdown, 'RIGHT', 4, 0)
    marker:SetSize(24, 24)
    marker:SetScript('OnClick', function()
        if addon.profileRuntime.ReadCombatState() ~= false then return end
        if not shared.coordinator or type(shared.coordinator.RequestInfo) ~= 'function' then return end
        local previous = shared.manualRequest
        shared.manualRequest = true
        pcall(shared.coordinator.RequestInfo, shared.coordinator, 'StatsPro')
        shared.manualRequest = previous
    end)
    marker.statsProTooltipProvider = function(control) return control.statsProSharedFontText end
    addon.settingsDesign.AttachTooltip(marker, marker.statsProTooltipProvider)
    shared.marker = marker
    shared.UpdateGuidance()
    dropdown:HookScript('OnHide', function() shared.RequestNotice() end)
end

-- Settings fonts share one registry across window rebuilds. The caller owns
-- locale selection. A failed group update restores the previous attachments.
function addon.InstallConfigFonts(registry)
    local localizedConfigFonts = registry.entries
    local ApplyConfigFont

    local function ConfigFontGroupKey(roleKey, size, flags)
        local semanticRole = type(roleKey) == "string" and roleKey ~= ""
            and roleKey or "custom"
        return semanticRole .. "\031" .. size .. "\031" .. (flags or "")
    end

    local function ConfigFontGroupRegions(group)
        local regions = {}
        for _, entry in ipairs(group.entries) do tinsert(regions, entry.fs) end
        return regions
    end

    local function RemoveConfigFontEntry(group, entry)
        if not group then return end
        for index = #group.entries, 1, -1 do
            if rawequal(group.entries[index], entry) then
                tremove(group.entries, index)
                break
            end
        end
        if #group.entries == 0 then
            local groups = localizedConfigFonts.groups or {}
            local groupOrder = localizedConfigFonts.groupOrder or {}
            groups[group.key] = nil
            for index = #groupOrder, 1, -1 do
                if rawequal(groupOrder[index], group) then
                    tremove(groupOrder, index)
                    break
                end
            end
        end
    end

    local function GetConfigFontGroup(groupKey, size, flags)
        local groups = localizedConfigFonts.groups
        local groupOrder = localizedConfigFonts.groupOrder
        if not groups then
            groups = {}
            groupOrder = {}
            localizedConfigFonts.groups = groups
            localizedConfigFonts.groupOrder = groupOrder
        end
        local group = groups[groupKey]
        if group then return group end

        local fontObject = addon.fontRuntime.getOwnedFontObject("settings:" .. groupKey)
        if not fontObject then return nil end
        group = {
            key = groupKey,
            size = size,
            flags = flags,
            object = fontObject,
            entries = {},
        }
        groups[groupKey] = group
        tinsert(groupOrder, group)
        return group
    end

    -- Settings FontStrings inherit from stable addon-owned FontObjects before their
    -- first localized SetText. Direct SetFont remains only a compatibility fallback:
    -- on a cold client it can leave a newly created region without any font at all.
    ---@param nameText? boolean
    local function RegisterConfigFont(fs, size, flags, roleKey, nameText)
        local entry = localizedConfigFonts[fs]
        if not entry then
            entry = { fs = fs }
            localizedConfigFonts[fs] = entry
            tinsert(localizedConfigFonts, entry)
        end
        if entry.group then
            local ok, object = pcall(fs.GetFontObject, fs)
            if not ok or not rawequal(object, entry.group.object) then
                RemoveConfigFontEntry(entry.group, entry)
                entry.group = nil
            end
        end
        local groupKey = ConfigFontGroupKey(roleKey, size, flags)
        if nameText then groupKey = "name\031" .. groupKey end
        if entry.group and entry.group.key ~= groupKey then
            RemoveConfigFontEntry(entry.group, entry)
            entry.group = nil
        end
        entry.roleKey = roleKey
        entry.nameText = nameText == true
        if nameText then addon.fontRuntime.configHasNameRegions = true end
        entry.previewIndependent = fs.statsProFontPreviewIndependent == true
        entry.size = size
        entry.flags = flags
        -- Updating the face inside OnTextChanged must not replace the input,
        -- move its caret, or dispatch another text change.
        local previousText
        if not fs.statsProAliasInput then previousText = fs:GetText() end
        local registryRollbackFailed = false

        local function TryInherit(group, font, effectiveFlags)
            if not group or not font then return false end
            local oldFont, oldSize, oldFlags =
                group.appliedFont, group.appliedSize, group.appliedFlags
            local objectReady = addon.fontRuntime.matchesAppliedFont(
                group.object, font, size, effectiveFlags)
            if not objectReady then
                objectReady = addon.fontRuntime.setOwnedFont(
                    group.object, ConfigFontGroupRegions(group), font, size, effectiveFlags)
                if not objectReady and oldFont then
                    local restored = addon.fontRuntime.restoreOwned(
                        group.object, ConfigFontGroupRegions(group), oldFont, oldSize, oldFlags)
                    if not restored then
                        registryRollbackFailed = true
                        group.appliedFont = nil
                        group.appliedSize = nil
                        group.appliedFlags = nil
                        for _, groupEntry in ipairs(group.entries) do
                            groupEntry.appliedFont = nil
                            groupEntry.appliedSize = nil
                            groupEntry.appliedFlags = nil
                        end
                        registry.current = nil
                        addon.fontRuntime.configFontValidated = false
                    end
                end
            end
            if not objectReady then return false end
            if oldFont ~= font or oldSize ~= size or oldFlags ~= effectiveFlags then
                group.appliedFont = font
                group.appliedSize = size
                group.appliedFlags = effectiveFlags
                for _, groupEntry in ipairs(group.entries) do
                    groupEntry.appliedFont = font
                    groupEntry.appliedSize = size
                    groupEntry.appliedFlags = effectiveFlags
                end
            end
            local inherited = addon.fontRuntime.ownedRegionsMatch(
                { fs }, group.object, font, size, effectiveFlags)
                or addon.fontRuntime.attachOwnedFontObject(fs, group.object)
            return inherited and addon.fontRuntime.ownedRegionsMatch(
                { fs }, group.object, font, size, effectiveFlags)
        end

        local function CommitGroup(group, font, effectiveFlags)
            if entry.group ~= group then
                entry.group = group
                tinsert(group.entries, entry)
            end
            if previousText ~= nil then fs:SetText(previousText) end
            if not entry.nameText then
                if not entry.previewIndependent or not addon.fontRuntime.configPreviewBaseFont then registry.current = font end
                addon.fontRuntime.configFontValidated = true
            end
            entry.appliedFont = font
            entry.appliedSize = size
            entry.appliedFlags = effectiveFlags
            return true, font
        end

        local resolvedFont, effectiveFlags
        local nameFont = entry.nameText and addon.fontRuntime.ResolveConfigNameFont() or nil
        local registrationFont = addon.fontRuntime.ConfigFontForEntry(
            entry, addon.fontRuntime.configPreviewBaseFont, registry.current, nameFont)
        if addon.fontRuntime.configFontValidated then
            resolvedFont, effectiveFlags = addon.fontRuntime.resolveUsableFlags(
                registrationFont, size, flags)
        else
            resolvedFont, effectiveFlags = addon.fontRuntime.resolveFlags(
                registrationFont, size, flags)
        end
        local group = resolvedFont and GetConfigFontGroup(groupKey, size, flags) or nil
        if TryInherit(group, resolvedFont, effectiveFlags) then
            return CommitGroup(group, resolvedFont, effectiveFlags)
        end

        -- Compatibility path for clients where CreateFont/SetFontObject is unavailable.
        if entry.group then RemoveConfigFontEntry(entry.group, entry) end
        entry.group = nil
        if resolvedFont and addon.fontRuntime.setRegionFont(fs, resolvedFont, size, effectiveFlags) then
            if previousText ~= nil then fs:SetText(previousText) end
            if not entry.nameText then
                if not entry.previewIndependent or not addon.fontRuntime.configPreviewBaseFont then registry.current = resolvedFont end
                addon.fontRuntime.configFontValidated = true
            end
            entry.appliedFont = resolvedFont
            entry.appliedSize = size
            entry.appliedFlags = effectiveFlags
            if registryRollbackFailed then
                return ApplyConfigFont(entry.nameText and registry.resolve(registry.locale()) or resolvedFont, true)
            end
            return true, resolvedFont
        end

        -- A failed direct SetFont may clear the region. Attach a separate owned
        -- Blizzard fallback before any caller is allowed to set text.
        if nameFont then addon.fontRuntime.MarkConfigNameFontPending() end
        local active = registry.locale()
        local fallback = registry.fallback(active)
        local fallbackFont, fallbackFlags = addon.fontRuntime.resolveFlags(
            fallback, size, flags)
        local fallbackGroup = fallbackFont and GetConfigFontGroup(
            "fallback\031" .. groupKey, size, flags) or nil
        if TryInherit(fallbackGroup, fallbackFont, fallbackFlags) then
            local applied, effective = CommitGroup(
                fallbackGroup, fallbackFont, fallbackFlags)
            if registryRollbackFailed then
                ApplyConfigFont(entry.nameText and registry.resolve(active) or fallbackFont, true)
            end
            return applied, effective
        end
        addon.fontRuntime.RecordConfigFontFailure("register", roleKey, "font-unavailable",
            fallbackGroup and fallbackGroup.object, { entry },
            fallbackFont or resolvedFont or registry.current, size, fallbackFlags)
        return false, nil, "font-unavailable"
    end

    -- Called from MaybeAutoSwitchFont and the Settings language preview. Idempotent
    -- fast-path skips work when registry.current already matches (covers PEW + back-to-
    -- default-locale scenarios). WHY no `local`: assigns the forward-decl'd upvalue.
    ApplyConfigFont = function(font, force, previewFont)
        local runtime = addon.fontRuntime
        local nameFont, nameStatus
        if runtime.configHasNameRegions then nameFont, nameStatus = runtime.ResolveConfigNameFont() end
        local displayFont = previewFont or font
        if not force and addon.fontRuntime.configFontValidated
            and registry.samePath(displayFont, registry.current)
            and registry.samePath(font, addon.fontRuntime.configPreviewBaseFont or font) then
            local matches = true
            for _, entry in ipairs(localizedConfigFonts) do
                if not addon.fontRuntime.matchesAppliedFont(
                    entry.fs, runtime.ConfigFontForEntry(entry, font, displayFont, nameFont),
                    entry.size, entry.appliedFlags) then matches = false; break end
            end
            if matches then
                addon.fontRuntime.configPreviewBaseFont = previewFont and font or nil
                runtime.configNameFontPending = nameStatus == "pending"
                return true, registry.current
            end
        end
        local usable = addon.fontRuntime.usablePath(font)
        local previewUsable = previewFont and addon.fontRuntime.usablePath(previewFont)
        if not usable or (previewFont and not previewUsable) then return false end
        displayFont = previewUsable or usable
        if #localizedConfigFonts == 0 then
            registry.current = displayFont
            addon.fontRuntime.configPreviewBaseFont = previewUsable and usable or nil
            addon.fontRuntime.configFontValidated = true
            return true, displayFont
        end

        -- Styling a region can give it a private FontObject. Registry membership is
        -- not proof of native inheritance. Keep that region's local styling and use
        -- the direct path rather than letting one detached member abort every group.
        for _, entry in ipairs(localizedConfigFonts) do
            if entry.group then
                local ok, object = pcall(entry.fs.GetFontObject, entry.fs)
                if not ok or not rawequal(object, entry.group.object) then
                    RemoveConfigFontEntry(entry.group, entry)
                    entry.group = nil
                end
            end
        end
        local groupPlans, directPlans, previousText, previousFonts = {}, {}, {}, {}
        local groupOrder = localizedConfigFonts.groupOrder or {}
        for _, group in ipairs(groupOrder) do
            if #group.entries > 0 then
                local oldFont, oldSize, oldFlags = addon.fontRuntime.ConfigFontSnapshot(group.object)
                local resolvedFont, effectiveFlags = addon.fontRuntime.resolveUsableFlags(
                    runtime.ConfigFontForEntry(group.entries[1], usable, displayFont, nameFont),
                    group.size, group.flags)
                if not resolvedFont then return false end
                tinsert(groupPlans, {
                    group = group,
                    font = resolvedFont,
                    flags = effectiveFlags,
                    oldFont = oldFont,
                    oldSize = oldSize,
                    oldFlags = oldFlags,
                })
            end
        end
        for i, entry in ipairs(localizedConfigFonts) do
            previousText[i] = entry.fs:GetText()
            local oldFont, oldSize, oldFlags = addon.fontRuntime.ConfigFontSnapshot(entry.fs)
            previousFonts[entry] = { font = oldFont, size = oldSize, flags = oldFlags }
            if not entry.group then
                local resolvedFont, effectiveFlags = addon.fontRuntime.resolveUsableFlags(
                    runtime.ConfigFontForEntry(entry, usable, displayFont, nameFont), entry.size, entry.flags)
                if not resolvedFont then return false end
                tinsert(directPlans, {
                    entry = entry,
                    font = resolvedFont,
                    flags = effectiveFlags,
                    oldFont = oldFont,
                    oldSize = oldSize,
                    oldFlags = oldFlags,
                })
            end
        end

        local changedGroups, changedDirect = {}, {}
        local function RestoreConfigFonts()
            local restored = true
            for index = #changedDirect, 1, -1 do
                local plan = changedDirect[index]
                if not plan.oldFont or not addon.fontRuntime.restore(
                        { plan.entry.fs }, plan.oldFont, plan.oldSize, plan.oldFlags) then
                    restored = false
                else
                    plan.entry.appliedFont = plan.oldFont
                    plan.entry.appliedSize = plan.oldSize
                    plan.entry.appliedFlags = plan.oldFlags
                end
            end
            for index = #changedGroups, 1, -1 do
                local plan = changedGroups[index]
                if not plan.oldFont or not addon.fontRuntime.restoreOwned(
                        plan.group.object, ConfigFontGroupRegions(plan.group),
                        plan.oldFont, plan.oldSize, plan.oldFlags) then
                    restored = false
                else
                    plan.group.appliedFont = plan.oldFont
                    plan.group.appliedSize = plan.oldSize
                    plan.group.appliedFlags = plan.oldFlags
                    for _, entry in ipairs(plan.group.entries) do
                        entry.appliedFont = plan.oldFont
                        entry.appliedSize = plan.oldSize
                        entry.appliedFlags = plan.oldFlags
                    end
                end
            end
            -- Never restore text onto a region whose font rollback failed. Retail
            -- raises FontString:SetText(): Font not set and masks the real failure.
            for index, entry in ipairs(localizedConfigFonts) do
                if previousText[index] ~= nil then
                    local fontReady = entry.appliedFont
                        and addon.fontRuntime.matchesAppliedFont(
                            entry.fs, entry.appliedFont,
                            entry.appliedSize, entry.appliedFlags)
                    if fontReady then
                        entry.fs:SetText(previousText[index])
                    else
                        restored = false
                    end
                end
            end
            return restored
        end
        local function ClearConfigFontMetadata()
            registry.current = nil
            addon.fontRuntime.configFontValidated = false
            for _, group in ipairs(groupOrder) do
                group.appliedFont = nil
                group.appliedSize = nil
                group.appliedFlags = nil
            end
            for _, entry in ipairs(localizedConfigFonts) do
                entry.appliedFont = nil
                entry.appliedSize = nil
                entry.appliedFlags = nil
            end
        end

        for _, plan in ipairs(groupPlans) do
            tinsert(changedGroups, plan)
            local groupApplied, groupStatus = addon.fontRuntime.setOwnedFont(
                plan.group.object, ConfigFontGroupRegions(plan.group),
                plan.font, plan.group.size, plan.flags)
            if not groupApplied and addon.fontRuntime.matchesAppliedFont(
                    plan.group.object, plan.font, plan.group.size, plan.flags) then
                -- Native regions can keep local font overrides while still reporting
                -- the same parent. Only the effective child font proves inheritance.
                -- Preserve the pre-change snapshots and use the direct transaction
                -- for those regions; a failed parent mutation never enters this path.
                local overridden, canRestore = {}, true
                for _, entry in ipairs(plan.group.entries) do
                    if not addon.fontRuntime.matchesAppliedFont(
                            entry.fs, plan.font, entry.size, plan.flags) then
                        overridden[#overridden + 1] = entry
                        if not previousFonts[entry].font then canRestore = false end
                    end
                end
                if canRestore then
                    for _, entry in ipairs(overridden) do
                        local old = previousFonts[entry]
                        tinsert(directPlans, {
                            entry = entry, font = plan.font, flags = plan.flags,
                            oldFont = old.font, oldSize = old.size, oldFlags = old.flags,
                        })
                        RemoveConfigFontEntry(plan.group, entry)
                        entry.group = nil
                    end
                    groupApplied = addon.fontRuntime.ownedRegionsMatch(
                        ConfigFontGroupRegions(plan.group), plan.group.object,
                        plan.font, plan.group.size, plan.flags)
                end
            end
            if not groupApplied then
                addon.fontRuntime.RecordConfigFontFailure("group", plan.group.entries[1].roleKey,
                    groupStatus, plan.group.object, plan.group.entries, plan.font, plan.group.size, plan.flags)
                if not RestoreConfigFonts() then
                    ClearConfigFontMetadata()
                    groupStatus = "rollback-failed"
                end
                return false, groupStatus
            end
        end
        for _, plan in ipairs(directPlans) do
            tinsert(changedDirect, plan)
            local directApplied, directStatus = addon.fontRuntime.setRegionFont(
                plan.entry.fs, plan.font, plan.entry.size, plan.flags)
            if not directApplied then
                addon.fontRuntime.RecordConfigFontFailure("direct", plan.entry.roleKey,
                    directStatus, nil, { plan.entry }, plan.font, plan.entry.size, plan.flags)
                if not RestoreConfigFonts() then
                    ClearConfigFontMetadata()
                    directStatus = "rollback-failed"
                end
                return false, directStatus
            end
        end
        for index, entry in ipairs(localizedConfigFonts) do
            if previousText[index] ~= nil then entry.fs:SetText(previousText[index]) end
        end

        registry.current = displayFont
        addon.fontRuntime.configPreviewBaseFont = previewUsable and usable or nil
        addon.fontRuntime.configFontValidated = true
        runtime.configNameFontPending = nameStatus == "pending"
        for _, plan in ipairs(groupPlans) do
            local group = plan.group
            group.appliedFont = plan.font
            group.appliedSize = group.size
            group.appliedFlags = plan.flags
            for _, entry in ipairs(group.entries) do
                entry.appliedFont = plan.font
                entry.appliedSize = entry.size
                entry.appliedFlags = plan.flags
            end
        end
        for _, plan in ipairs(directPlans) do
            local entry = plan.entry
            entry.appliedFont = plan.font
            entry.appliedSize = entry.size
            entry.appliedFlags = plan.flags
        end
        return true, registry.current
    end
    return RegisterConfigFont, ApplyConfigFont
end
