-- Shared recovery must work independently of client language and addon flavor.
local forever = arg and arg[1] == "forever"
assert(not arg or not arg[1] or forever, "expected optional forever flavor")
local flavor = forever and "Forever" or "Retail"
local fixtures = assert(loadfile("scripts/smoke.lua"))("fixtures")
local function plain(text)
    return (text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("||", "|"))
end
local function loadStatsPro(locale, options)
    options = options or {}
    options.forever = forever
    local env, addon, test = fixtures.loadStatsPro(locale, options)
    assert((addon.forever and addon.forever.enabled == true or false) == forever,
        "recovery fixture loads the requested flavor")
    return env, addon, test
end
-- The combat event and the lockdown query need not change on the same frame.
-- Exercise the HUD background and the layer above a stat independently.
for _, overlay in ipairs({ false, true }) do
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { isLocked = false, showDurability = true, showMainStat = false, showStamina = false,
            showOffensive = false, showTertiary = false, showDefensive = false, showItemLevel = false,
            showRepairCost = false },
        getInventoryItemDurability = function(slot) if slot == 1 then return 75, 100 end end,
        inCombatLockdown = function() return false end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:RunUpdateStatsSafe())
    local frame = env.StatsProFrame
    local function fire(name, key)
        if overlay then test.firePanelTooltipOverlayForSmoke("main", 1, name, key)
        else frame.scripts[name](frame, key) end
    end
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    fire("OnMouseUp", "RightButton")
    assert(not env.StatsProConfigFrame, "combat entry must block HUD settings")
    fire("OnDragStart")
    assert(not frame.moving, "combat entry must block dragging")
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    fire("OnDragStart")
    assert(frame.moving, "dragging resumes outside combat")
    fire("OnDragStop")
    env.__flushTimers(.2)
    fire("OnMouseUp", "RightButton")
    assert(env.StatsProConfigFrame:IsShown(), "right-click resumes outside combat")
end

if not forever then
    local index, calls = 3, 0
    local env, addon = loadStatsPro("enUS", {
        getSpecialization = function() return index end,
        getSpecializationInfo = function()
            calls = calls + 1
            return 64, "Frost", "", 0, "DAMAGER", 4
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon.archonTargets.GetCurrentSpecKey())
    index, calls = math.huge, 0
    assert(not addon.archonTargets.GetCurrentSpecKey() and calls == 0, "invalid index reached specialization lookup")
end

-- Retail may report THICKOUTLINE with its implied OUTLINE bit set.
do
    local secret={}
    local _,addon=loadStatsPro('enUS',{issecretvalue=function(value) return value==secret end})
    for _,case in ipairs({
        {'THICKOUTLINE','OUTLINE, THICKOUTLINE',true},
        {'THICKOUTLINE',' THICKOUTLINE , OUTLINE ',true},
        {'OUTLINE, THICKOUTLINE','THICKOUTLINE',true},
        {'MONOCHROME,THICKOUTLINE','OUTLINE, MONOCHROME, THICKOUTLINE',true},
        {'OUTLINE',' OUTLINE ',true},
        {'','',true},
        {'THICKOUTLINE','OUTLINE',false},
        {'THICKOUTLINE','',false},
        {'OUTLINE','THICKOUTLINE',false},
        {'THICKOUTLINE','THICKOUTLINE,MONOCHROME',false},
        {'THICKOUTLINE','THICKOUTLINE,UNKNOWN',false},
        {'THICKOUTLINE','THICKOUTLINE,,OUTLINE',false},
        {'THICKOUTLINE','THICKOUTLINE,THICKOUTLINE',false},
        {'THICKOUTLINE',string.rep(' ',129)..'THICKOUTLINE',false},
        {'THICKOUTLINE',secret,false},
        {secret,'THICKOUTLINE',false},
    }) do
        local region={GetFont=function() return 'Fonts\\ARIALN.TTF',14,case[2] end}
        assert(addon.fontRuntime.matchesAppliedFont(region,'Fonts\\ARIALN.TTF',14,case[1])==case[3],
            'bounded semantic font flag comparison: '..tostring(case[1])..' / '..tostring(case[2]))
    end
end
for _,style in ipairs({'none','outline','thick'}) do
    local env,addon,test=loadStatsPro('enUS',{
        statsProDB={textOutlineStyle=style},
        setFontResult=function(region)
            if not region.normalizedFontReadback then
                region.normalizedFontReadback=true
                local original=region.GetFont
                region.GetFont=function(self)
                    local path,size,flags=original(self)
                    if flags=='THICKOUTLINE' then flags='OUTLINE, THICKOUTLINE' end
                    return path,size,flags
                end
            end
            return true
        end,
    })
    env.__fireEvent('PLAYER_ENTERING_WORLD')
    addon:OpenConfigMenu()
    assert(test.panelFontState().mainAppliedTextOutlineStyle==style,'native normalized readback preserves '..style..' HUD style')
    for _,path in ipairs({'Fonts\\ARIALN.TTF','Fonts\\FRIZQT__.TTF'}) do
        assert(addon.fontRuntime.applyCommittedTextStyle(path,14,true,true),'normalized readback permits subsequent style/font recovery')
        local state=test.panelFontState()
        assert(state.mainAppliedTextOutlineStyle==style,'recovery retains requested '..style..' style')
        for _,region in ipairs(state.mainFontRegions) do
            assert(addon.fontRuntime.matchesAppliedFont(region,state.mainAppliedFont,14,state.mainAppliedFontFlags),
                'every actual HUD region verifies normalized flags after recovery')
        end
    end
end
print(flavor .. ' normalized font flag readback regressions passed')
for _, client in ipairs({ "enUS", "ruRU" }) do
    local activated = {}
    local env, addon, test = loadStatsPro(client, {
        lsmFonts = {},
        isKnownFontFile = function() return true end,
        setFontResult = function(_, path) return activated[path] == true end,
        fontObjectSetFontResult = function(object, path)
            if object.name == "StatsProFontAssetActivator" then activated[path] = true end
            return true
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    for index, entry in ipairs(test.configFontState().entries) do
        if index > 22 then break end
        local path, size, flags = entry.region:GetFont()
        entry.region:SetFont(path, size, flags)
    end
    for _, locale in ipairs({ "ruRU", "koKR", "zhCN", "zhTW", "enUS" }) do
        addon.settingsUI.localization.Preview(addon, locale)
        local requirement = test.registrySnapshot().localeGlyphReq[locale]
        local state = test.panelFontState()
        assert(test.fontSupports(state.mainAppliedFont, requirement), client .. ": readable HUD for " .. locale)
        for _, entry in ipairs(test.configFontState().entries) do
            assert(test.fontSupports(entry.actualFont, requirement), client .. ": readable Settings for " .. locale)
        end
        addon.settingsUI.localization.CancelPreview(addon)
    end
end
print(flavor .. " cross-language cold-font regressions passed")

do
    local available, combat = false, false
    local function allowFont(_, path)
        return available or not path:find("AntraktUISans.ttf", 1, true)
    end
    local env, addon, test = loadStatsPro("enUS", {
        lsmFonts = {},
        sharedBaseline = true,
        unitGUID = function() return "Player-1-COLD-NAME" end,
        unitFullName = function() return "Охотник", "Сервер" end,
        getSpecialization = function() return 1 end,
        specID = 73,
        setFontResult = allowFont,
        fontObjectSetFontResult = allowFont,
        inCombatLockdown = function() return combat end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local header = env.StatsProActiveProfileButton.statsProText
    local baseline = addon.sharedFonts.baseline.path
    local originalUI = test.configFontState().currentFont
    local fallback = header:GetFont()
    local text = header:GetText()
    local first = env.UIParent:CreateFontString()
    assert(test.registerConfigFont(first, 12, nil, "coldNameRows", true))
    assert(fallback and fallback ~= baseline and text:find("Охотник", 1, true),
        "cold names keep a valid font and their original text")
    assert(test.fontSupports(fallback, "Cyrillic"), "the name stays readable before the provider is ready")
    addon:RunUpdateStatsSafe()
    combat, available = true, true
    env.__flushTimers(1)
    addon:RunUpdateStatsSafe()
    assert(header:GetFont() == fallback, "cold-name recovery waits for combat to end")
    combat = false
    local second = env.UIParent:CreateFontString()
    assert(test.registerConfigFont(second, 12, nil, "coldNameRows", true))
    assert(first:GetFont() == baseline and second:GetFont() == baseline,
        "registering a new row can upgrade an existing shared font group")
    assert(addon.fontRuntime.ConfigFontDiagnostic():find("mismatched=0", 1, true),
        "upgrading a shared font group updates diagnostics for its existing rows")
    addon.profileUI.OpenManager(true)
    assert(addon.profileUI.managerRows[1].text:GetFont() == baseline and header:GetFont() == fallback,
        "new regions can use the ready face before the existing regions are reconciled")
    for _ = 1, 12 do addon:RunUpdateStatsSafe(); env.__flushTimers(1) end
    assert(header:GetFont() == baseline and header:GetText() == text,
        "cold names automatically recover the bundled font and original text")
    assert(test.configFontState().currentFont == originalUI, "name recovery preserves the English UI face")
end
do
    local headerSizeReady = false
    local function allowFont(_, path, size)
        return headerSizeReady or size ~= 12 or not path:find("AntraktUISans.ttf", 1, true)
    end
    local env, addon = loadStatsPro("enUS", {
        lsmFonts = {},
        sharedBaseline = true,
        unitGUID = function() return "Player-1-COLD-NAME-SIZE" end,
        unitFullName = function() return "Охотник", "Сервер" end,
        getSpecialization = function() return 1 end,
        specID = 73,
        setFontResult = allowFont,
        fontObjectSetFontResult = allowFont,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local header = env.StatsProActiveProfileButton.statsProText
    local baseline = addon.sharedFonts.baseline.path
    assert(header:GetFont() ~= baseline, "probe readiness alone does not guarantee the requested size")
    headerSizeReady = true
    for _ = 1, 12 do addon:RunUpdateStatsSafe(); env.__flushTimers(1) end
    assert(header:GetFont() == baseline, "a failed name role recovers after its size becomes available")
end
print(flavor .. " cold name font recovery regressions passed")

-- A client exposing only the namespaced money API must still render both gear rows.
for _, mode in ipairs({ "modern", "modern-only", "legacy", "missing", "throwing",
    "nil-return", "number-return", "empty-return", "secret-return", "plain-only",
    "plain-fallback", "plain-secret", "plain-throwing", "legacy-rescue", "aliased-texture" }) do
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 70, 100 end
        end,
        getTooltipInventoryItem = function() return { repairCost = 4458354 } end,
        issecretvalue = function(value) return value == "restricted-money" end,
    })
    local legacy = env.GetCoinTextureString
    local plainCalls, legacyCalls, textureCalls = 0, 0, 0
    if mode ~= "legacy" then env.GetCoinTextureString = nil end
    if mode == "modern" or mode == "modern-only" then
        env.C_CurrencyInfo = { GetCoinTextureString = legacy }
        if mode == "modern" then env.GetCoinTextureString = function() error("modern API must take priority") end end
    elseif mode == "throwing" then
        env.C_CurrencyInfo = { GetCoinTextureString = function() error("formatter unavailable") end }
    elseif mode:find("-return", 1, true) then
        env.C_CurrencyInfo = { GetCoinTextureString = function()
            if mode == "number-return" then return 42 end
            if mode == "empty-return" then return "" end
            if mode == "secret-return" then return "restricted-money" end
        end }
    end
    if mode:find("plain-", 1, true) then
        env.C_CurrencyInfo = { GetCoinText = function(amount, separator)
            plainCalls = plainCalls + 1
            assert(amount == 4458354 and separator == " ", "native plain formatter needs the exact copper amount")
            if mode == "plain-secret" then return "restricted-money" end
            if mode == "plain-throwing" then error("plain formatter unavailable") end
            return "445 Gold 83 Silver 54 Copper"
        end }
        if mode == "plain-fallback" then
            env.C_CurrencyInfo.GetCoinTextureString = function() return "restricted-money" end
        end
    end
    if mode == "legacy-rescue" or mode == "aliased-texture" then
        local function unusableTexture()
            textureCalls = textureCalls + 1
            return nil
        end
        env.GetCoinTextureString = mode == "aliased-texture" and unusableTexture or function(...)
            legacyCalls = legacyCalls + 1
            return legacy(...)
        end
        env.C_CurrencyInfo = {
            GetCoinTextureString = unusableTexture,
            GetCoinText = function() plainCalls = plainCalls + 1 end,
        }
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:RunUpdateStatsSafe(), mode .. ": repair formatting must not abort HUD rendering")
    assert(env.StatsProFrame:IsShown(), mode .. ": HUD remains visible")
    local state = test.durabilityState()
    assert(state.durabilityValue == 70 and state.repairCost == 4458354, mode .. ": gear data remains complete")
    plainCalls, legacyCalls, textureCalls = 0, 0, 0
    local text = test.formatRepairCost(4458354, 15)
    local expected = "—"
    if mode == "modern" or mode == "modern-only" or mode == "legacy" or mode == "legacy-rescue" then
        expected = "coin:4458354:15"
    elseif mode == "plain-only" or mode == "plain-fallback" then
        expected = "445 Gold 83 Silver 54 Copper"
    end
    assert(text == expected, mode .. ": repair display")
    if mode:find("plain-", 1, true) then
        assert(plainCalls == 1, mode .. ": use the native plain formatter")
    elseif mode == "legacy-rescue" then
        assert(textureCalls == 1 and legacyCalls == 1 and plainCalls == 0,
            "a working distinct legacy texture formatter takes priority over plain text")
    elseif mode == "aliased-texture" then
        assert(textureCalls == 1 and plainCalls == 1, "a failing aliased texture formatter is called only once")
    end
    if mode == "plain-fallback" then
        env.__fireEvent("AUCTION_HOUSE_SHOW")
        assert(addon:RunUpdateStatsSafe(), "known repair data still renders during an auction")
        local repairBlock
        for _, block in ipairs(test.buildRenderBlocks()) do
            if block.splitKey == "splitRepairCost" then
                repairBlock = block
                break
            end
        end
        assert(repairBlock and repairBlock.repairStr == expected and repairBlock.repairLabelStr:find("Repair", 1, true),
            "the auction HUD uses exact plain text when texture formatting fails")
    end
end
print(flavor .. " money API and HUD recovery regressions passed")

for _, costReadyOnWake in ipairs({ true, false }) do
    local slot = forever and 18 or 1
    local equippedID, reads, cost = 1337, 0, nil
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        getInventoryItemDurability = function(index)
            if index == slot then return 80, 100 end
        end,
        getTooltipInventoryItem = function()
            reads = reads + 1
            return cost and { repairCost = cost } or nil
        end,
    })
    env.GetInventoryItemID = function(_, index) if index == slot then return equippedID end end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local limit = test.durabilityState().retryLimit
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 1337, true)
    assert(not test.durabilityState().dirty, "scheduled retry leaves late readiness available")
    for _ = 1, limit do
        assert(env.__flushNextTimer(), "pending repair schedules its bounded retries")
        assert(addon:RunUpdateStatsSafe(), "pending repair retries render safely")
    end
    local exhausted = test.durabilityState()
    assert(exhausted.durabilityValue == 80 and exhausted.repairCost == nil
        and exhausted.repairRetryAttempt == limit and not exhausted.repairRetryScheduled,
        "readable durability does not prove the repair tooltip is available")
    local before = reads
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 999, true)
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 1337, false)
    equippedID = 42
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(not test.durabilityState().dirty and reads == before,
        "foreign, failed and stale item callbacks cannot wake repair")
    equippedID = 1337
    if costReadyOnWake then cost = 300 end
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(test.durabilityState().dirty and reads == before, "repair-only item readiness coalesces a scan")
    assert(addon:RunUpdateStatsSafe() and reads == before + 1, "late repair readiness runs one scan")
    local after = test.durabilityState()
    assert(after.repairCost == cost and after.repairRetryAttempt == limit and not after.repairRetryScheduled,
        "late readiness applies the result without reopening the retry budget")
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 1337, true)
    assert(not test.durabilityState().dirty, "duplicate item readiness cannot wake a second scan")
    if not costReadyOnWake then
        cost = 0
        env.__fireEvent("MERCHANT_SHOW")
        assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairCost == 0,
            "new external generation can still recover zero repair cost")
    end
end
print(flavor .. " late repair tooltip recovery regressions passed")

-- If lockdown cannot be read at a swap or on a retry, wait for a clean
-- tick. There may be no combat or item event left to wake the old quote.
for _, mode in ipairs({ "swap", "timer", "missing", "newer" }) do
    local item, wear, cost, combat, reads = 317, 30, 640, false, 0
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        inCombatLockdown = function() return combat end,
        getInventoryItemDurability = function(slot) if slot == 16 then return wear, 100 end end,
        getTooltipInventoryItem = function()
            reads = reads + 1
            if cost then return { repairCost = cost } end
        end,
    })
    env.GetInventoryItemID = function(_, slot) if slot == 16 then return item end end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local gear = addon.durabilityRuntime
    assert(gear.ConfirmedRepairCost() == 640)
    item, wear = 320, 60
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    if mode == "swap" then combat = nil end
    if mode == "missing" then cost = nil end
    assert(addon:RunUpdateStatsSafe() and gear.ConfirmedRepairCost() == nil)
    combat = nil
    local generation, before = gear.generation, reads
    local function step()
        env.__flushTimers(30)
        assert(addon:RunUpdateStatsSafe())
    end
    for _ = 1, 8 do step() end
    assert(reads == before and not test.durabilityState().dirty, "unknown combat cannot poll the tooltip")
    combat, cost = false, 220
    if mode == "newer" then
        item, wear, cost = 321, 50, 180
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
        generation = generation + 1
    end
    step()
    assert(gear.ConfirmedRepairCost() == cost and gear.generation == generation,
        "resume the correct repair generation on the first readable tick: " .. mode)
    for _ = 1, 6 do step() end
    assert(reads == before + 1, "stable gear stops the delayed work")
end

do
    local worn, combat, reads = true, false, 0
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        inCombatLockdown = function() return combat end,
        getInventoryItemDurability = function(slot)
            if slot == 16 then
                reads = reads + 1
                if worn then return 45, 100 end
            end
        end,
        getTooltipInventoryItem = function() return { repairCost = 321 } end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    worn = false
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    local limit = test.durabilityState().retryLimit
    for _ = 1, limit do
        assert(addon:RunUpdateStatsSafe())
        if test.durabilityState().durabilityRetryAttempt < limit then env.__flushTimers(30) end
    end
    assert(test.durabilityState().durabilityScheduledAttempt == limit)
    combat = nil
    local before = reads
    env.__flushTimers(30)
    assert(addon:RunUpdateStatsSafe() and reads == before and test.durabilityState().durabilityValue == 45)
    combat = false
    assert(addon:RunUpdateStatsSafe())
    local state = test.durabilityState()
    assert(reads == before + 1 and not state.durabilityHasItems and state.repairCost == 0
        and state.durabilityRetryAttempt == limit and not state.durabilityRetryScheduled,
        "the last elapsed backoff can still confirm a genuinely empty slot")
end

for _, hideWear in ipairs({ true, false }) do
    local combat, restricted, wear, cost = false, false, 90, 300
    local secret = {}
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProDB = { showDurability = true, showRepairCost = true },
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, secret) end,
        getInventoryItemDurability = function(slot)
            if slot == 1 then return restricted and hideWear and secret or wear, 100 end
        end,
        getTooltipInventoryItem = function() return { repairCost = restricted and secret or cost } end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairCost == 300)
    combat, restricted = true, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    local before = test.durabilityState()
    assert(before.durabilityValue == 90 and before.repairCost == nil
        and not before.durabilityRetryScheduled and not before.repairRetryScheduled,
        "restricted gear does not schedule retries during ordinary combat")

    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairRetryScheduled,
        "the combat-end event opens a bounded recovery even before the APIs settle")
    local generation = addon.durabilityRuntime.generation
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon.durabilityRuntime.generation == generation,
        "duplicate combat-end events do not reset an active gear budget")
    env.__flushTimers(10)
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairRetryAttempt == 2,
        "the recovery survives a second restricted sample")

    combat, restricted, wear, cost = false, false, 80, 600
    env.__flushTimers(10)
    assert(addon:RunUpdateStatsSafe())
    local recovered = test.durabilityState()
    assert(recovered.durabilityValue == 80 and recovered.repairCost == 600
        and not recovered.durabilityRetryScheduled and not recovered.repairRetryScheduled,
        "durability and repair recover without another inventory event")

    combat, restricted = true, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairRetryScheduled)
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__flushTimers()
    assert(not test.durabilityState().dirty and not addon.durabilityRuntime.postCombatRecovery,
        "entering combat again makes the previous handoff timers inert")

    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairRetryScheduled)
    local budget = test.durabilityState().retryLimit
    for _ = 1, budget + 1 do
        env.__flushTimers()
        assert(addon:RunUpdateStatsSafe())
    end
    local exhausted = test.durabilityState()
    assert(exhausted.repairRetryAttempt == budget and not exhausted.repairRetryScheduled
        and not exhausted.durabilityRetryScheduled and not addon.durabilityRuntime.postCombatRecovery,
        "persistent restrictions exhaust the recovery budget and stop polling")
end
print(flavor .. " delayed combat-end gear recovery regressions passed")

for _, modernInteraction in ipairs({ false, true }) do
    local cost, reads = 300, 0
    local restrictedCost = {}
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        issecretvalue = function(value) return rawequal(value, restrictedCost) end,
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 80, 100 end
        end,
        getTooltipInventoryItem = function()
            reads = reads + 1
            if cost then return { repairCost = cost } end
        end,
    })
    local function repairBlock()
        for _, block in ipairs(test.buildRenderBlocks()) do
            if block.splitKey == "splitRepairCost" then return block end
        end
    end
    local auctioneer, banker = 21, 8
    env.Enum = modernInteraction and { PlayerInteractionType = { Auctioneer = auctioneer } } or nil
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    if modernInteraction then
        env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", auctioneer)
    else
        env.__fireEvent("AUCTION_HOUSE_SHOW")
    end
    assert(addon:RunUpdateStatsSafe() and repairBlock().repairStr == test.formatRepairCost(300, 14),
        "auction does not hide a readable repair cost")
    cost = nil
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe(), "unavailable auction-time repair data does not interrupt the HUD")
    env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", banker)
    assert(repairBlock().repairStr == "" and repairBlock().repairLabelStr == nil
        and test.durabilityState().durabilityValue == 80,
        "auction hides the unresolved repair row and keeps readable durability")
    cost = 450
    local before = reads
    if modernInteraction then
        env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", auctioneer)
    else
        env.__fireEvent("AUCTION_HOUSE_CLOSED")
    end
    local generation = addon.durabilityRuntime.generation
    env.__fireEvent("AUCTION_HOUSE_CLOSED")
    env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", auctioneer)
    assert(reads == before and test.durabilityState().dirty,
        "closing the auction queues a repair refresh without reading in the event handler")
    assert(addon.durabilityRuntime.generation == generation,
        "duplicate close notifications don't reopen the retry budget")
    assert(addon:RunUpdateStatsSafe() and reads == before + 1 and test.durabilityState().repairCost == 450,
        "closing the auction restores the current cost")
    before = reads
    env.__fireEvent("AUCTION_HOUSE_CLOSED")
    assert(addon:RunUpdateStatsSafe() and reads == before, "complete repair costs need no extra auction-close scan")
    cost = nil
    env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", banker)
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe() and repairBlock().repairStr == "—",
        "other NPC interactions do not suppress unresolved repair")

    if modernInteraction then
        env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", auctioneer)
    else
        env.__fireEvent("AUCTION_HOUSE_SHOW")
    end
    cost = restrictedCost
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe() and repairBlock().repairStr == "",
        "an auction also suppresses a restricted repair reading")
    if modernInteraction then
        env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", auctioneer)
    else
        env.__fireEvent("AUCTION_HOUSE_CLOSED")
    end
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairRetryScheduled,
        "closing an auction can precede the first clean repair reading")
    cost = 600
    env.__flushTimers()
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairCost == 600
        and not test.durabilityState().repairRetryScheduled,
        "a bounded repair retry recovers without another inventory event")

    cost = restrictedCost
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe() and not test.durabilityState().repairRetryScheduled,
        "ordinary restricted inventory reads still wait for a relevant event")
    if modernInteraction then
        env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", auctioneer)
        env.__fireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", auctioneer)
    else
        env.__fireEvent("AUCTION_HOUSE_SHOW")
        env.__fireEvent("AUCTION_HOUSE_CLOSED")
    end
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().repairRetryScheduled,
        "a new auction close starts one new recovery budget")
    local limit = test.durabilityState().retryLimit
    for _ = 1, limit do
        env.__flushTimers()
        assert(addon:RunUpdateStatsSafe())
    end
    local exhausted = test.durabilityState()
    assert(exhausted.repairRetryAttempt == limit and not exhausted.repairRetryScheduled,
        "a repair tooltip that remains restricted after the auction exhausts its normal budget")
end
print(flavor .. " auction repair display regressions passed")

for _, missing in ipairs({ "durability", "repair", "empty" }) do
    for _, persistent in ipairs({ false, true }) do
        local available, reads = true, 0
        local env, addon, test = loadStatsPro("enUS", {
            statsProDB = { showDurability = true, showRepairCost = true, showItemLevel = false },
            getInventoryItemDurability = function(slot)
                if slot ~= 1 then return end
                reads = reads + 1
                if missing == "repair" or available then return available and 60 or 65, 100 end
            end,
            getTooltipInventoryItem = function()
                if missing ~= "repair" or available then return { repairCost = 200 } end
            end,
        })
        if missing ~= "empty" then
            env.GetInventoryItemID = function(_, slot) if slot == 1 then return 1337 end end
            env.C_Item = { IsItemDataCachedByID = function() return true end }
        end
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        assert(test.durabilityState().durabilityValue == 60 and test.durabilityState().repairCost == 200,
            "fixture starts with complete wear and repair cost")
        local after = env.C_Timer.After
        local arms = 0
        local retryKind = missing == "repair" and "repair" or "durability"
        local attemptKey, scheduledKey = retryKind .. "RetryAttempt", retryKind .. "RetryScheduled"
        env.C_Timer.After = function(delay, callback)
            after(delay, callback)
            if delay >= 1 then
                arms = arms + 1
                if persistent or arms == 1 then error("native gear retry timer rejected") end
            end
        end
        available = false
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe(), "a rejected gear retry timer cannot abort the HUD update")
        local first = test.durabilityState()
        assert(arms == 1 and first[attemptKey] == 1 and not first[scheduledKey] and first.dirty,
            "failed arm spends one attempt and leaves a coalesced update")
        if persistent then
            for _ = 1, 2 * first.retryLimit do assert(addon:RunUpdateStatsSafe()) end
            local exhausted = test.durabilityState()
            local before = reads
            assert(arms == first.retryLimit and exhausted[attemptKey] == first.retryLimit
                and not exhausted[scheduledKey] and not exhausted.dirty,
                "persistent failure spends only the bounded retry budget")
            assert(exhausted.durabilityValue ~= nil and exhausted.repairCost == nil,
                "failed timers cannot replace last clean wear with an authoritative empty inventory")
            env.__flushTimers(15)
            assert(addon:RunUpdateStatsSafe() and reads == before,
                "partially registered timers cannot wake an exhausted generation")
            env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        end
        available = true
        assert(addon:RunUpdateStatsSafe(), "the next coalesced update succeeds")
        local recovered = test.durabilityState()
        assert(recovered.durabilityValue == 60 and recovered.repairCost == 200 and not recovered.dirty
            and not recovered[scheduledKey], "complete gear data recovers")
        if not persistent then
            local before = reads
            env.__flushTimers(1)
            assert(addon:RunUpdateStatsSafe() and reads == before,
                "a partially registered timer cannot wake already recovered gear")
        end
    end
end
print(flavor .. " durability and repair timer recovery regressions passed")

for _, persistentFailure in ipairs({ false, true }) do
    local available, reads = true, 0
    local function readAverageItemLevel()
        reads = reads + 1
        if available then return 101, 100 end
    end
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showItemLevel = true, showDurability = false, showRepairCost = false },
        getAverageItemLevel = readAverageItemLevel,
        foreverAPIs = { GetAverageItemLevel = readAverageItemLevel },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(test.itemLevelState().equipped == 100, "fixture first samples equipped item level")
    local after = env.C_Timer.After
    local arms = 0
    env.C_Timer.After = function(delay, callback)
        if delay >= 1 then
            arms = arms + 1
            if persistentFailure or arms == 1 then
                -- The native timer may register a callback before raising.
                after(delay, callback)
                error("native item-level retry timer rejected")
            end
        end
        return after(delay, callback)
    end
    available = false
    env.__fireEvent("BAG_UPDATE_DELAYED")
    local retryLimit = test.itemLevelState().retryLimit
    for _ = 1, retryLimit do
        assert(addon:RunUpdateStatsSafe(), "a rejected item-level timer cannot abort the HUD update")
    end
    assert(arms == 1 and test.itemLevelState().dirty,
        "failed timer arm leaves one bounded retry on the existing ticker")
    if persistentFailure then
        for _ = 1, 12 do assert(addon:RunUpdateStatsSafe()) end
        assert(arms == 4 and not test.itemLevelState().dirty, "persistent timer failures exhaust bounded attempts")
        local settledReads = reads
        env.__flushTimers(15)
        assert(addon:RunUpdateStatsSafe() and settledReads == reads,
            "partially registered timers cannot wake an exhausted generation")
        env.__fireEvent("BAG_UPDATE_DELAYED")
    end
    available = true
    assert(addon:RunUpdateStatsSafe() and test.itemLevelState().complete,
        "a readable item level recovers on the next eligible scan")
end

do
    local slot = forever and 18 or 17
    local equippedID, current, maximum = 1337, 40, 100
    local identityUnavailable, durabilityUnavailable, inCombat = false, false, false
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true, useWorstDurability = false },
        inCombatLockdown = function() return inCombat end,
        getInventoryItemDurability = function(index)
            if index == 1 then return 80, 100 end
            if index == slot then
                if durabilityUnavailable then error("equipped durability temporarily unavailable") end
                return current, maximum
            end
        end,
        getTooltipInventoryItem = function(_, index)
            return { repairCost = index == slot and 300 or 100 }
        end,
    })
    env.GetInventoryItemID = function(_, index)
        if index == slot then
            if identityUnavailable then error("equipped identity temporarily unavailable") end
            return equippedID
        end
    end
    local nonDurableID = 101
    local holdableType, relicType = 23, 28
    env.Enum = { InventoryType = { IndexHoldableType = holdableType, IndexRelicType = relicType } }
    env.C_Item = {
        IsItemDataCachedByID = function() return true end,
        GetItemInventoryTypeByID = function(itemID)
            if itemID == nonDurableID then return forever and relicType or holdableType end
        end,
    }
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 60 and state.repairCost == 400,
        "both durable pieces seed the complete equipped totals")
    current, maximum = nil, nil
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe(), "temporary empty durability data renders safely")
    state = test.durabilityState()
    assert(not state.durabilityComplete and state.durabilityValue == 60,
        "a cached, still-equipped durable item cannot silently disappear from the average")
    assert(not state.repairCostComplete and state.repairCost == nil and state.durabilityRetryScheduled,
        "repair must not show a partial total while the same durable item is unreadable")
    current, maximum = 10, 100
    assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe(), "durability retry reads the restored item")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 45 and state.repairCost == 400,
        "complete readings resume as soon as the existing item is readable")
    current, maximum = nil, nil
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe(), "durable item can become temporarily unreadable again")
    local limit = test.durabilityState().retryLimit
    for _ = 1, limit do
        assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe(), "drain bounded durability retries")
    end
    state = test.durabilityState()
    assert(not state.dirty and not state.durabilityRetryScheduled and state.repairCost == nil,
        "exhausted retries leave the cost unresolved")
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 99, true)
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 1337, false)
    equippedID = 99
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 1337, true)
    assert(not test.durabilityState().dirty, "foreign, failed and stale item data cannot wake durability")
    equippedID = 1337
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(), "first matching event wakes the scan")
    state = test.durabilityState()
    assert(state.durabilityRetryAttempt == limit and not state.durabilityRetryScheduled,
        "a matching event does not restart the bounded retry budget")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(not test.durabilityState().dirty, "a duplicate readiness event cannot spin another scan")
    identityUnavailable = true
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe(), "new inventory generation can collect fresh evidence")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(not test.durabilityState().dirty, "unknown current identity cannot validate item readiness")
    identityUnavailable = false
    current, maximum = 30, 100
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(), "next generation can use matching late data")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 55 and state.repairCost == 400,
        "matching readiness restarts complete durability and repair")
    durabilityUnavailable = true
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe(), "durability exceptions leave the scan incomplete")
    for _ = 1, limit do
        assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe(), "drain retries after API failure")
    end
    durabilityUnavailable = false
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(), "late data also recovers after API exceptions")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 55 and state.repairCost == 400,
        "late recovery restores complete totals after API exceptions")
    for _, partial in ipairs({ {}, { current = 110 } }) do
        current, maximum = partial.current, 100
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe(), "invalid durability pair leaves the scan incomplete")
        for _ = 1, limit * 3 do
            state = test.durabilityState()
            if not (state.durabilityRetryScheduled or state.repairRetryScheduled) then break end
            assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe(), "drain retries after invalid pair")
        end
        state = test.durabilityState()
        assert(not state.dirty and not state.durabilityRetryScheduled and not state.repairRetryScheduled
            and state.durabilityValue == 55 and state.repairCost == nil,
            "invalid durability pairs preserve the last total and suppress incomplete repair")
        current = 30
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
        assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(),
            "matching late item data wakes the scan after an invalid durability pair")
        state = test.durabilityState()
        assert(state.durabilityComplete and state.durabilityValue == 55 and state.repairCost == 400,
            "late item data recovers both totals after invalid pairs")
    end
    equippedID, durabilityUnavailable = 99, true
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe(), "replacement with unavailable durability remains incomplete")
    for _ = 1, limit + 1 do
        if not test.durabilityState().durabilityRetryScheduled then break end
        assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe(), "drain retries for replacement item")
    end
    state = test.durabilityState()
    assert(state.durabilityRetryAttempt == limit and not state.durabilityRetryScheduled,
        "replacement item retries stop at the configured limit")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1337, true)
    assert(not test.durabilityState().dirty, "old item cannot wake the replacement scan")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 99, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(), "replacement ID wakes its own scan")
    state = test.durabilityState()
    assert(state.durabilityRetryAttempt == limit and not state.durabilityRetryScheduled,
        "replacement readiness after API failure does not restart the retry budget")
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 99, true)
    assert(not test.durabilityState().dirty, "duplicates cannot wake an unavailable replacement again")
    equippedID = 100
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe(), "a new inventory generation retries the next replacement")
    durabilityUnavailable, current, maximum = false, 50, 100
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 100, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(), "late replacement data completes the scan")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 65 and state.repairCost == 400,
        "newly readable replacement contributes its own durability and repair cost")
    equippedID = nil
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, false)
    assert(addon:RunUpdateStatsSafe(), "empty current identity can precede durability updates")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 80
        and state.repairCostComplete and state.repairCost == 100,
        "removing known gear excludes its still-readable durability and repair cost")
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    state = test.durabilityState()
    assert(state.durabilityValue == 80 and state.repairCost == 100,
        "another scan cannot resurrect the unequipped item")
    equippedID = 100
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe())
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 65 and state.repairCost == 400,
        "re-equipping a confirmed durable item restores its contribution")
    equippedID = nonDurableID
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe(), "replacement identity can appear before durability updates")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 80
        and state.repairCostComplete and state.repairCost == 100,
        "confirmed non-durable gear excludes the previous item's still-readable durability and repair cost")
    current, maximum = 0, 0
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe(), "replacement slot renders safely")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 80 and state.repairCost == 100,
        "a different cached item with no durability does not inherit the old identity")
    assert(not state.durabilityRetryScheduled and addon.selfTest.ProbeDurability() == 0
        and addon.selfTest.ProbeRepair() == 0,
        "a new non-durable ID with a settled pair is immediately clean in both diagnostics")

    local function finishSwap(incomplete)
        for _ = 1, limit * 3 do
            local scan = test.durabilityState()
            if not (scan.durabilityRetryScheduled or scan.repairRetryScheduled) then break end
            assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe())
        end
        local settled = test.durabilityState()
        assert(settled.durabilityComplete == not incomplete and not settled.durabilityRetryScheduled
            and not settled.repairRetryScheduled and not settled.dirty)
        return settled
    end
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe())
    state = finishSwap()
    assert(state.durabilityRetryAttempt == limit and state.durabilityValue == 80 and state.repairCost == 100,
        "an unchanged non-durable ID after another equip stops after one retry budget")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", nonDurableID, true)
    assert(not test.durabilityState().dirty, "the old item cannot spend the late equipment wakeup")
    equippedID, current, maximum = 100, 40, 100
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 100, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(),
        "the new equipped ID can arrive after the old non-durable ID exhausted the retries")
    state = finishSwap()
    assert(state.durabilityValue == 60 and state.repairCost == 400)
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 100, true)
    assert(not test.durabilityState().dirty, "duplicate item notifications must not restart polling")

    for _, old in ipairs({ "missing", "frill" }) do
        equippedID = old == "frill" and nonDurableID or nil
        durabilityUnavailable = true
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
        assert(addon:RunUpdateStatsSafe())
        state = finishSwap(true)
        assert(state.repairCost == nil, "a failed durability read cannot produce a complete repair bill")
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", nonDurableID, true)
        assert(not test.durabilityState().dirty, "a stale ID cannot wake a failed durability read")
        equippedID, durabilityUnavailable, current = 100, false, 30
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", 100, true)
        assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe())
        state = finishSwap()
        assert(state.durabilityValue == 55 and state.repairCost == 400,
            old .. ": a delayed ID restores totals even after the durability API failed")
    end

    for _, lag in ipairs({ "pairReady", "zero", "missing", "combat" }) do
        equippedID, current, maximum = nonDurableID, 0, 0
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe() and not test.durabilityState().durabilityRetryScheduled,
            "a non-durable item alone never starts a retry")
        if lag == "pairReady" then current, maximum = 40, 100 end
        if lag == "missing" then current, maximum = nil, nil end
        inCombat = lag == "combat"
        if inCombat then env.__fireEvent("PLAYER_REGEN_DISABLED") end
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
        assert(addon:RunUpdateStatsSafe())
        state = test.durabilityState()
        assert(state.durabilityValue == 80 and state.repairCost == 100
            and state.durabilityRetryScheduled == not inCombat,
            lag .. ": an old non-durable identity must not settle an equip event or poll in combat")
        equippedID, current, maximum = 100, 40, 100
        if inCombat then
            inCombat = false
            env.__fireEvent("PLAYER_REGEN_ENABLED")
            assert(addon:RunUpdateStatsSafe())
        end
        state = finishSwap()
        assert(state.durabilityValue == 60 and state.repairCost == 400,
            lag .. ": a delayed durable item identity restores both totals without another inventory event")
    end

    equippedID, current, maximum = nonDurableID, 40, 100
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe())
    state = finishSwap()
    assert(state.durabilityRetryAttempt == limit and state.durabilityValue == 80 and state.repairCost == 100,
        "a frozen contradictory pair consumes only the normal durability budget and never enters the totals")

    inCombat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    assert(addon:RunUpdateStatsSafe() and not test.durabilityState().durabilityRetryScheduled,
        "combat does not start conflict polling")
    equippedID, inCombat = 100, false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe())
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 60 and state.repairCost == 400,
        "combat exit reopens a scan for an outstanding identity conflict")
end
print(flavor .. " equipped durability completeness regressions passed")

for _, swap in ipairs({ "normal", "combat", "delayedPair", "delayedIdentity", "delayedAfterCombat",
        "delayedCost", "missingThenStale", "same" }) do
    local latePrice = swap == "delayedCost" or swap == "missingThenStale"
    local combatSwap = swap == "combat" or swap == "delayedAfterCombat"
    local itemID, current, cost, combat = 317, 30, 640, false
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        inCombatLockdown = function() return combat end,
        getInventoryItemDurability = function(slot)
            if slot == 16 then return current, 100 end
        end,
        getTooltipInventoryItem = function() return { repairCost = cost } end,
    })
    env.GetInventoryItemID = function(_, slot) if slot == 16 then return itemID end end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().durabilityValue == 30
        and test.durabilityState().repairCost == 640)
    if combatSwap then
        combat = true
        env.__fireEvent("PLAYER_REGEN_DISABLED")
    end
    if swap ~= "delayedIdentity" then itemID = 320 end
    if latePrice then current = 10 end
    if swap == "missingThenStale" then cost = nil end
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    if not combatSwap and swap ~= "delayedIdentity" and not latePrice then
        assert(addon.selfTest.ProbeDurability() == 2, "a diagnostic cannot confirm the outgoing item's reading")
    end
    assert(addon:RunUpdateStatsSafe(), "the previous weapon's durability can outlive the equipment event")
    if swap == "combat" then current, cost = 100, 0 end
    if combatSwap then
        assert(not test.durabilityState().durabilityRetryScheduled, "weapon swaps do not poll in combat")
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
    end
    -- Neither a first retry nor the scan on leaving combat guarantees
    -- the replacement has hydrated. No additional event wakes these cases.
    if swap == "delayedPair" or swap == "delayedAfterCombat" or latePrice then
        cost = 640
        env.__flushTimers(1)
        assert(addon:RunUpdateStatsSafe())
    end
    itemID = 320
    if latePrice then cost = 700
    elseif swap ~= "same" then current, cost = 100, 0 end
    for _ = 1, test.durabilityState().retryLimit + 1 do
        env.__flushNextTimer()
        assert(addon:RunUpdateStatsSafe())
    end
    local state = test.durabilityState()
    assert(state.durabilityValue == current and state.repairCost == cost
        and not state.dirty and not state.durabilityRetryScheduled,
        swap .. ": a positive pair from the old weapon cannot freeze both gear rows until the next inventory event")
end
print(flavor .. " delayed replacement weapon durability regressions passed")

-- A swap may stay ambiguous past the last timer. Item-data notifications can
-- arrive after an unrelated inventory refresh or a retry for another slot.
for _, lag in ipairs({ "oldPair", "newID", "earlyData", "oldID", "empty", "anotherSlot", "repair", "removed", "fresh" }) do
    local itemID, current, cost, helmCost = 317, 30, 640, 123
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true, useWorstDurability = false },
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 80, 100 end
            if slot == 16 and current then return current, 100 end
        end,
        getTooltipInventoryItem = function(_, slot)
            if slot == 1 then return { repairCost = helmCost } end
            return { repairCost = cost }
        end,
    })
    env.GetInventoryItemID = function(_, slot)
        if slot == 1 then return 999 end
        if slot == 16 then return itemID end
    end
    local function scan()
        assert(addon:RunUpdateStatsSafe())
        return test.durabilityState()
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(scan().durabilityValue == 55 and test.durabilityState().repairCost == 763)
    if lag == "newID" or lag == "earlyData" then itemID = 320 end
    if lag == "oldID" then current = nil end
    if lag == "empty" or lag == "repair" or lag == "anotherSlot" then itemID, current = nil, nil end
    if lag == "fresh" then itemID, current, cost = 320, 60, 220 end
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    local state = scan()
    for _ = 1, state.retryLimit * 2 do
        if not state.durabilityRetryScheduled then break end
        assert(env.__flushNextTimer())
        state = scan()
    end
    assert(not state.durabilityRetryScheduled and not state.dirty, "an ambiguous swap must stop polling")
    if lag == "removed" then
        itemID, current = nil, nil
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
        scan()
    elseif lag == "anotherSlot" then
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
        scan()
    elseif lag == "empty" or lag == "repair" then
        if lag == "repair" then helmCost = nil end
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        scan()
        if lag == "repair" then
            helmCost = 123
            assert(env.__flushNextTimer() and scan().repairCost == 123)
        end
    end
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 317, true)
    assert(not test.durabilityState().dirty, lag .. ": old data cannot spend the one late wakeup")
    itemID = 320
    if lag ~= "earlyData" then current, cost = 60, 220 end
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", itemID, true)
    if lag == "removed" or lag == "fresh" then
        assert(not test.durabilityState().dirty, lag .. ": completed swaps must not track late data")
    else
        assert(test.durabilityState().dirty, lag .. ": a delayed equipped item must wake its slot")
        state = scan()
        if lag == "earlyData" then
            assert(state.durabilityRetryScheduled, "the fresh ID can still report the old pair after item data loads")
            current, cost = 60, 220
            assert(env.__flushNextTimer())
            state = scan()
        end
        assert(state.durabilityValue == 70 and state.repairCost == 343, lag .. ": both totals recover")
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", itemID, true)
        assert(not test.durabilityState().dirty, lag .. ": duplicate notifications cannot restart polling")
    end
end

-- The old and new copies of an item can have the same ID. A late signal
-- must also leave room for a different replacement still loading in that slot.
local function checkLateSwap(delay)
    local label = type(delay) == "table" and delay[1] or delay
    local id, current, cost = 317, 30, 640
    local unstableReads
    local combat = false
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true, useWorstDurability = false },
        inCombatLockdown = function() return combat end,
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 80, 100 end
            if slot ~= 16 then return end
            if current then return current, 100 end
            if delay == "zeros" then return 0, 0 end
            if delay == "invalid" then return 101, 100 end
            if delay == "throw" then error("slot still loading") end
        end,
        getTooltipInventoryItem = function(_, slot)
            if slot == 16 and unstableReads then
                unstableReads = unstableReads + 1
                return { repairCost = unstableReads % 2 == 1 and 640 or nil }
            end
            return { repairCost = slot == 1 and 123 or cost }
        end,
    })
    env.GetInventoryItemID = function(_, slot)
        if slot == 1 then return 999 elseif slot == 16 then return id end
    end
    env.C_Item = { IsItemDataCachedByID = function() return delay ~= "uncached" or current ~= nil end }
    local function scan()
        assert(addon:RunUpdateStatsSafe())
        return test.durabilityState()
    end
    local function settle()
        local state = scan()
        for _ = 1, state.retryLimit * 3 do
            if not (state.durabilityRetryScheduled or state.repairRetryScheduled) then return state end
            assert(not combat and env.__flushNextTimer(), label .. ": unexpected retry")
            state = scan()
        end
        error(label .. ": did not stop polling")
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(settle().durabilityValue == 55 and test.durabilityState().repairCost == 763)
    if delay == "zeroBeforeID" or delay == "zeroBeforeLateID" then
        -- A temporary zero can precede both the new ID and a stale price.
        cost = 0
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
        if delay == "zeroBeforeID" then scan() else settle() end
        id, current, cost = 320, 60, 640
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
        assert(settle().durabilityValue == 70)
        cost = 220
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
        assert(settle().repairCost == 343, delay .. ": the old price cannot block the final quote")
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
        assert(not test.durabilityState().dirty, delay .. ": ignore duplicate notifications")
        return
    end
    if type(delay) == "table" then
        local name, initial = delay[1], delay[2]
        id, current, cost = 320, initial[1], initial[2]
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
        settle()
        if delay.refresh then
            -- An unrelated scan after the last retry must keep listening for the final price.
            env.__fireEvent(delay.refresh)
            settle()
        end
        if name == "quote changed during scan" or name == "oscillating final price" then
            -- The event probe sees the final price before the full scan does.
            -- Repeated disagreements must not keep rearming the same slot.
            local wakes = 0
            for _ = 1, name == "quote changed during scan" and 1 or 20 do
                cost = 220
                env.__fireEvent("GET_ITEM_INFO_RECEIVED", 320, true)
                if test.durabilityState().dirty then wakes = wakes + 1 end
                cost = 640
                settle()
            end
            assert(wakes > 0 and wakes <= 2, "a lost final quote has one bounded retry")
            if name == "oscillating final price" then return end
        end
        if name == "unstable tooltip" then
            unstableReads = 0
            local wakes = 0
            for _ = 1, 20 do
                env.__fireEvent("GET_ITEM_INFO_RECEIVED", 320, true)
                if test.durabilityState().dirty then wakes = wakes + 1 end
                settle()
            end
            unstableReads = nil
            assert(wakes <= 2, "an oscillating tooltip cannot wake every scan")
        end
        for i = 3, #delay do
            current, cost = delay[i][1], delay[i][2]
            env.__fireEvent("GET_ITEM_INFO_RECEIVED", 320, true)
            local state = settle()
            if current and current <= 100 and cost then
                assert(state.repairCost == 123 + cost, name .. ": intermediate price must reach the HUD")
            end
            env.__fireEvent("ITEM_DATA_LOAD_RESULT", 320, true)
            assert(not test.durabilityState().dirty, name .. ": duplicate cannot restart the scan")
        end
        current, cost = 60, 220
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", 320, true)
        local state = settle()
        assert(state.durabilityComplete and state.durabilityValue == 70 and state.repairCost == 343,
            name .. ": different item must settle after a partial notification")
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", 320, true)
        assert(not test.durabilityState().dirty, name .. ": a complete sample stops listening")
        return
    end
    local first = delay == "firstPair" or delay == "firstQuote"
    local price = delay == "latePrice" or delay == "zeroPrice"
    if first or delay == "gap" then
        id, current = nil, nil
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, false)
        if first then assert(settle().durabilityValue == 80) end
    end
    if delay == "combat" then combat = true; env.__fireEvent("PLAYER_REGEN_DISABLED") end
    if delay ~= "latePair" then current = nil end
    if delay == "firstPair" then id = 320 end
    if price then id, current, cost = 320, 60, delay == "zeroPrice" and 0 or 640 end
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    if first then
        scan()
        id = 320
        if delay == "firstQuote" then current, cost = 60, 0 else current = 30 end
    else
        local state = settle()
        if not current and id then
            assert(not state.durabilityComplete and state.repairCost == nil)
            env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
            assert(not test.durabilityState().dirty, "a missing pair cannot spend the matching event")
        end
        if price then
            -- The old quote and zero may alternate before the actual price.
            cost = delay == "zeroPrice" and 640 or 0
            env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
            settle()
            env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
            assert(not test.durabilityState().dirty, "a repeated intermediate quote cannot restart a scan")
        end
        if delay == "gap" or delay == "unchanged" or delay == "secondPair" then
            id, current = 317, 30
        else
            current = 60
            if delay == "newQuote" then id = 320 end
            if delay ~= "missing" and delay ~= "delayedQuote" and delay ~= "newQuote" then cost = 220 end
        end
    end
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
    local state = scan()
    if first or delay == "missing" then
        assert(state.durabilityRetryScheduled, delay .. ": the first quote or pair may be stale")
        current, cost = 60, 220
    end
    state = settle()
    if delay == "anotherUpdate" then
        assert(state.durabilityValue == 70 and state.repairCost == 343)
        current = nil
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(not settle().durabilityComplete)
    end
    if delay == "secondPair" or delay == "anotherUpdate" or delay == "delayedQuote" or delay == "newQuote" then
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
        assert(not test.durabilityState().dirty, delay .. ": repeated stale data must not start another scan")
        current, cost = 60, 220
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
        state = settle()
    end
    local same = delay == "gap" or delay == "unchanged"
    assert(state.durabilityComplete and state.durabilityValue == (same and 55 or 70)
        and state.repairCost == (same and 763 or 343), delay .. ": late data must restore both totals")
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
    assert(not test.durabilityState().dirty, delay .. ": duplicate notifications cannot restart the scan")
    if combat then
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(settle().repairCost == 343)
    elseif delay == "gap" then
        id, current, cost = 320, 60, 220
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
        state = settle()
        assert(state.durabilityValue == 70 and state.repairCost == 343, "the real replacement still gets its own wakeup")
    end
end
for _, delay in ipairs({ "missing", "zeros", "throw", "invalid", "uncached", "unchanged", "gap", "combat",
        "latePair", "latePrice", "zeroPrice", "firstPair", "firstQuote", "secondPair", "anotherUpdate",
        "delayedQuote", "newQuote", "zeroBeforeID", "zeroBeforeLateID",
        -- Each sequence starts with the first post-swap reading, followed
        -- by any intermediate {durability, price} pairs before {60, 220}.
        { "missing price", { 60 }, { 60, 640 } },
        { "double miss", { 60 }, { 60 } },
        { "unstable tooltip", { 60 } },
        { "quote changed during scan", { 60, 640 } },
        { "oscillating final price", { 60, 640 } },
        { "old price after durability update", { 60, 640 }, refresh = "UPDATE_INVENTORY_DURABILITY" },
        { "zero price at merchant", { 60, 0 }, refresh = "MERCHANT_SHOW" },
        { "zero then old", { 60 }, { 60, 0 }, { 60, 640 } },
        { "old then zero", { 60 }, { 60, 640 }, { 60, 0 } },
        { "missing pair", {}, { 60, 640 } },
        { "free then priced", {}, { 60, 0 } },
        { "late pair", {}, { 30, 640 } },
        { "invalid pair", {}, { 101, 640 } },
        { "invalid twice", { 101, 640 }, { 101, 640 } },
        { "paired price gap", { 60 }, { 101, 640 } },
        { "pair unavailable at final price", { 60, 640 }, { nil, 220 } },
        { "price before pair", { 30, 640 }, { 30, 220 } },
    }) do
    checkLateSwap(delay)
end
print(flavor .. " equipment and late repair recovery passed")

local function emptyRepairSlot()
    local slotData = { reads = 0 }
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 100, 100 end
            if slot == 5 and slotData.secondCost then return 70, 100 end
            if slot == 16 and slotData.wear then return slotData.wear, 100 end
        end,
        getTooltipInventoryItem = function(_, slot)
            if slot == 5 then return { repairCost = slotData.secondCost } end
            slotData.reads = slotData.reads + 1
            return { repairCost = slotData.cost }
        end,
    })
    env.GetInventoryItemID = function(_, slot)
        if slot == 1 then return 123 end
        if slot == 5 and slotData.secondCost then return 231 end
        if slot == 16 then
            if slotData.unavailable then error("temporarily unavailable") end
            return slotData.itemID
        end
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:RunUpdateStatsSafe())
    return env, addon, test, slotData
end

-- A delayed durability check must not mistake the first positive quote in
-- a previously empty slot for the price of an outgoing item.
for _, delay in ipairs({ "none", "identity", "price", "unreadable", "afterTimers", "earlyZero", "lastRetry" }) do
    local env, addon, test, slotData = emptyRepairSlot()
    slotData.wear = 91
    if delay ~= "identity" then slotData.itemID = 320 end
    if delay ~= "price" and delay ~= "afterTimers" then slotData.cost = 900 end
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    assert(addon:RunUpdateStatsSafe() and addon.durabilityRuntime.ConfirmedRepairCost() == slotData.cost)
    slotData.itemID = 320
    if delay ~= "afterTimers" then slotData.cost = delay == "earlyZero" and 0 or 900 end
    local limit = test.durabilityState().retryLimit
    for tick = 1, limit * 2 + 1 do
        slotData.unavailable = delay == "unreadable" and tick == 1
        if not env.__flushNextTimer() then break end
        if delay == "lastRetry" and tick == limit then slotData.cost = 850 end
        assert(addon:RunUpdateStatsSafe())
        assert(not slotData.cost or slotData.cost == 0 or addon.durabilityRuntime.ConfirmedRepairCost() == slotData.cost,
            delay .. ": the same clean quote must stay visible through every retry")
    end
    assert(not test.durabilityState().durabilityRetryScheduled and not test.durabilityState().repairRetryScheduled)
    -- Tooltip updates may cycle through zero and the provisional price first.
    local provisional = delay == "lastRetry" and 850 or 900
    for _, quote in ipairs({ 0, provisional }) do
        slotData.cost = quote
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", slotData.itemID, true)
        assert(addon:RunUpdateStatsSafe())
    end
    assert(addon.durabilityRuntime.ConfirmedRepairCost() == provisional, delay .. ": the positive quote reappears after zero")
    slotData.cost = 750
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", slotData.itemID, true)
    assert(addon:RunUpdateStatsSafe() and addon.durabilityRuntime.ConfirmedRepairCost() == slotData.cost,
        delay .. ": a corrected price may still arrive after the last retry")
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", slotData.itemID, true)
    assert(not test.durabilityState().dirty, "a repeat of the final quote cannot reopen the scan")
end

-- A first quote seen only by the event probe must not keep the tooltip
-- active forever when the full scans consistently see zero.
for _, scenario in ipairs({ "zero", "settles", "neighbor" }) do
    local env, addon, test, slotData = emptyRepairSlot()
    slotData.itemID, slotData.wear, slotData.cost = 230, 30, 0
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, true)
    if scenario == "neighbor" then
        slotData.secondCost = 100
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 5, true)
    end
    assert(addon:RunUpdateStatsSafe())
    for _ = 1, test.durabilityState().retryLimit * 2 + 1 do
        if not env.__flushNextTimer() then break end
        assert(addon:RunUpdateStatsSafe())
    end
    slotData.reads = 0
    for i = 1, 60 do
        slotData.cost = 9900
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", slotData.itemID, true)
        if scenario ~= "settles" or i == 1 then slotData.cost = 0 end
        assert(addon:RunUpdateStatsSafe())
    end
    if scenario == "settles" then
        slotData.cost = 220
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", slotData.itemID, true)
        assert(addon:RunUpdateStatsSafe() and addon.durabilityRuntime.ConfirmedRepairCost() == slotData.cost,
            "a positive quote on the second scan must remain open to correction")
    else
        assert(slotData.reads > 0 and slotData.reads <= 5,
            "a persistent zero after two failed probes must stop reading the tooltip")
        assert(addon.durabilityRuntime.ConfirmedRepairCost() == (slotData.secondCost or 0))
    end
    if scenario == "neighbor" then
        -- Another slot can force a complete scan and confirm a first quote.
        -- The stalled slot must then accept its own final correction.
        slotData.cost, slotData.secondCost = 900, 110
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", 231, true)
        assert(addon:RunUpdateStatsSafe() and addon.durabilityRuntime.ConfirmedRepairCost() == 1010)
        slotData.cost = 750
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", slotData.itemID, true)
        assert(addon:RunUpdateStatsSafe() and addon.durabilityRuntime.ConfirmedRepairCost() == 860)
    end
    assert(not test.durabilityState().repairRetryScheduled)
end

for _, swap in ipairs({ "new", "replacement", "combat", "removed", "zeroQuote", "stalePair", "uncached",
        "firstPair", "firstPrice", "lateInfo" }) do
    local combat, cold = false, false
    local itemID, current, cost = 220, 80, 400
    local noSample = swap == "new" or swap == "firstPair" or swap == "firstPrice" or swap == "lateInfo"
    if noSample then itemID, current = nil, nil end
    if swap == "zeroQuote" then current, cost = 100, 0 end
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        inCombatLockdown = function() return combat end,
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 100, 100 end
            if slot == 16 and current then return current, 100 end
        end,
        getTooltipInventoryItem = function() return { repairCost = cost } end,
    })
    env.GetInventoryItemID = function(_, slot)
        if slot == 1 then return 123 end
        if slot == 16 then return itemID end
    end
    env.C_Item = { IsItemDataCachedByID = function(id) return id ~= 320 or not cold end }
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:RunUpdateStatsSafe() and test.durabilityState().durabilityValue == (current and (current + 100) / 2 or 100))
    combat = swap == "combat"
    if combat then env.__fireEvent("PLAYER_REGEN_DISABLED") end
    -- Identity, durability and repair quotes can each arrive on a different tick.
    itemID, current = nil, nil
    if swap == "zeroQuote" or swap == "firstPrice" then itemID, current = 320, 30 end
    if swap == "stalePair" or swap == "firstPair" then current = 80 end
    if swap == "uncached" then itemID, cold = 320, true end
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16, swap ~= "removed")
    assert(addon:RunUpdateStatsSafe())
    if swap == "stalePair" then
        assert(addon.durabilityRuntime.ConfirmedRepairCost() == nil,
            "an equipped slot whose identity is still loading cannot report free repairs")
    elseif swap == "firstPair" then
        assert(addon.durabilityRuntime.ConfirmedRepairCost() == cost,
            "a fresh pair with a known price needs no previous item identity")
    end
    if swap == "removed" then
        assert(not test.durabilityState().durabilityRetryScheduled, "a confirmed removal needs no retry")
    end
    if combat then
        assert(not test.durabilityState().durabilityRetryScheduled, "no polling in combat")
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
    end
    if swap == "stalePair" or swap == "uncached" then
        -- The new ID is ready but the old item's durability and price remain.
        itemID, current, cold = 320, 80, false
        env.__flushNextTimer()
        assert(addon:RunUpdateStatsSafe())
    end
    if swap == "lateInfo" then
        local limit = test.durabilityState().retryLimit
        for _ = 1, limit do
            assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe())
        end
        local before = test.durabilityState()
        assert(before.durabilityRetryAttempt == limit and not before.durabilityRetryScheduled
            and not before.repairRetryScheduled and #env.__timers == 0, "an empty slot must stop polling")
        itemID = 320
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", 320, false)
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", 999, true)
        assert(not test.durabilityState().dirty, "unrelated or failed notifications cannot restart the scan")
        env.__fireEvent("GET_ITEM_INFO_RECEIVED", 320, true)
        assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe()
            and test.durabilityState().durabilityRetryScheduled, "identity can arrive before durability")
        env.__fireEvent("ITEM_DATA_LOAD_RESULT", 320, true)
        assert(not test.durabilityState().dirty, "duplicate notifications cannot restart the retry budget")
    end
    local equipped = swap ~= "removed"
    if equipped then itemID, current, cost = 320, 30, 640 end
    for _ = 1, test.durabilityState().retryLimit + 1 do
        env.__flushNextTimer()
        assert(addon:RunUpdateStatsSafe())
    end
    local state = test.durabilityState()
    assert(state.durabilityValue == (equipped and 65 or 100) and state.repairCost == (equipped and 640 or 0)
        and not state.dirty and not state.durabilityRetryScheduled and not state.repairRetryScheduled,
        swap .. ": a delayed slot or repair quote must settle without another inventory event")
end

do
    local equippedID, zeroPair, cachedItem, inCombat = 103, false, true, false
    local identityUnavailable = false
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true, useWorstDurability = false },
        inCombatLockdown = function() return inCombat end,
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 100, 100 end
            if slot == 3 then
                if zeroPair then return 0, 0 end
                if equippedID == 105 then return 45, 100 end
                return 25, 100
            end
        end,
        getTooltipInventoryItem = function() return { repairCost = equippedID == 105 and 350 or 500 } end,
    })
    env.GetInventoryItemID = function(_, slot)
        if slot == 1 then return 101 end
        if slot ~= 3 then return end
        if identityUnavailable then error("equipment identity unavailable") end
        return equippedID
    end
    env.C_Item = { IsItemDataCachedByID = function() return cachedItem end }
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function expect(complete, wear, repair, retry)
        local state = test.durabilityState()
        assert(state.durabilityComplete == complete and state.durabilityValue == wear and state.repairCost == repair,
            "zero/max-zero must not replace a complete aggregate while a durable item is still equipped")
        assert(state.durabilityRetryScheduled == retry, "durability retry budget follows completeness and combat state")
    end
    expect(true, 62.5, 500, false)

    zeroPair = true
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    expect(false, 62.5, nil, true)
    zeroPair = false
    assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe())
    expect(true, 62.5, 500, false)

    zeroPair, identityUnavailable = true, true
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    expect(false, 62.5, nil, true)
    zeroPair, identityUnavailable = false, false
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 103, true)
    assert(addon:RunUpdateStatsSafe())
    expect(true, 62.5, 500, false)

    inCombat, zeroPair = true, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    expect(false, 62.5, nil, false)
    inCombat, zeroPair = false, false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe())
    expect(true, 62.5, 500, false)

    local function expectUnchangedSwap(previousTimers)
        local limit = test.durabilityState().retryLimit
        expect(true, 62.5, 500, true)
        for attempt = 1, limit do
            local state = test.durabilityState()
            assert(state.durabilityRetryAttempt == attempt and not state.repairRetryScheduled)
            -- The first tick also drains any superseded callbacks from the old scan.
            assert(env.__flushTimers() == 1 + (attempt == 1 and previousTimers or 0))
            assert(addon:RunUpdateStatsSafe())
            expect(true, 62.5, 500, attempt < limit)
        end
        local state = test.durabilityState()
        assert(not state.dirty and not state.repairRetryScheduled and #env.__timers == 0,
            "unchanged readings stop after the bounded equipment checks")
    end
    equippedID, zeroPair, cachedItem = 104, true, false
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 3, true)
    assert(addon:RunUpdateStatsSafe())
    expect(false, 62.5, nil, true)
    zeroPair, cachedItem = false, true
    local previousTimers = #env.__timers
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 104, true)
    assert(addon:RunUpdateStatsSafe())
    expectUnchangedSwap(previousTimers)

    zeroPair = true
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    local limit = test.durabilityState().retryLimit
    for _ = 1, limit * 2 do
        if not test.durabilityState().durabilityRetryScheduled then break end
        assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe())
    end
    expect(false, 62.5, nil, false)
    assert(test.durabilityState().durabilityRetryAttempt == limit, "persistent 0/0 spends only the bounded retry budget")
    equippedID = nil
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 3, false)
    assert(addon:RunUpdateStatsSafe())
    expect(true, 100, 0, false)

    equippedID, zeroPair = 104, false
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 3, true)
    assert(addon:RunUpdateStatsSafe())
    expectUnchangedSwap(0)
    equippedID, zeroPair = 105, true
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 3, true)
    assert(addon:RunUpdateStatsSafe())
    expect(false, 62.5, nil, true)
    zeroPair = false
    assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe(), "cached replacement still needs its durability data")
    expect(true, 72.5, 350, false)
end
print(flavor .. " zero durability pair retains confirmed equipment regressions passed")

do
    local weakest, pending, missingCost = forever and 18 or 16, false, false
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true, useWorstDurability = false },
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 100, 100 end
            if slot == weakest then
                if pending then return 10, 0 end
                return 50, 100
            end
        end,
        getTooltipInventoryItem = function()
            if not missingCost then return { repairCost = 120 } end
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function inspect(worst)
        test.profileState().settings.useWorstDurability = worst
        test.cacheSettings()
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe())
        local block = test.buildRenderBlocks()[6]
        local meta = block.targetRows[1]
        test.renderMainPanelForSmoke("Durability:", "", "75%", 1, "", nil, { meta })
        test.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
        local tip = test.getArchonTooltip()
        assert(tip:IsShown() and tip.lines[1].left == (worst and "Lowest Durability" or "Average Durability"))
        local rows = {}
        for i = 2, #tip.lines do rows[tip.lines[i].left] = tip.lines[i].right or true end
        if worst then
            assert(rows["Average Durability"] == "75.0%" and not rows["Lowest Durability"])
        else
            assert(not rows["Average Durability"] and rows["Lowest Durability"] == "50.0%")
        end
        assert(rows["Weakest slot"] == (forever and "Ranged" or "Main hand"))
        assert(rows["Last reliable reading"] == (pending or nil))
        if pending or missingCost then
            assert(not rows["Repair Cost"], "incomplete equipment scans never attach a new price to old durability")
        else
            assert(rows["Repair Cost"] == "coin:120:12")
        end
    end
    inspect(false)
    inspect(true)
    pending = true
    inspect(true)
    inspect(false)
    pending, missingCost = false, true
    inspect(false)
    test.profileState().settings.showRepairCost = false
    missingCost = false
    for locale, names in pairs({
        ruRU = { "Правая рука", "Дальний бой" },
        koKR = { "주 장비", "원거리 장비" },
        zhCN = { "主手", "远程" },
        zhTW = { "主手", "遠程" },
        esMX = { "Mano derecha", "A distancia" },
    }) do
        env.StatsProDB.account.forceLocale = locale
        test.cacheSettings()
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe())
        local meta = test.buildRenderBlocks()[6].targetRows[1]
        assert(meta.detail.cost == nil, "disabling repair cannot report the unscanned cost as zero")
        test.renderMainPanelForSmoke("Durability:", "", "75%", 1, "", nil, { meta })
        test.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
        local lines = test.getArchonTooltip().lines
        assert(#lines == 3 and lines[3].right == names[forever and 2 or 1],
            locale .. " identifies the lowest durability slot in the addon's chosen language")
    end
    for _, meta in ipairs({
        { state = "clean", detail = { average = 75 } },
        { state = "unknown", detail = { average = 75, worst = 50 } },
    }) do
        addon.durabilityRuntime.AddTooltipDetails(meta, function() error("unknown equipment detail") end)
    end
    print(flavor .. " shared durability hover uses one complete scan")
end

do
    local pendingSlot = forever and 18 or 16
    local available, reads = false, 0
    local identityMode, secretItem = "throws", {}
    local equipped = { [1] = 1001, [11] = 1011, [17] = 1017, [pendingSlot] = 2000 }
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true, useWorstDurability = false },
        getInventoryItemDurability = function(slot)
            if slot == 1 then return 80, 100 end
            if slot == pendingSlot then
                reads = reads + 1
                if available then return 20, 100 end
            end
        end,
        getTooltipInventoryItem = function(_, slot) return { repairCost = slot == 1 and 100 or 300 } end,
        issecretvalue = function(value) return value == secretItem end,
    })
    env.GetInventoryItemID = function(_, slot)
        if slot == pendingSlot then
            if identityMode == "throws" then error("equipped identity unavailable") end
            if identityMode == "secret" then return secretItem end
            if identityMode == "invalid" then return 0 end
        end
        return equipped[slot]
    end
    env.Enum = { InventoryType = { IndexHoldableType = 23, IndexRelicType = 28 } }
    env.C_Item = {
        IsItemDataCachedByID = function() return true end,
        GetItemInventoryTypeByID = function(itemID)
            if itemID == 1017 then return env.Enum.InventoryType.IndexHoldableType end
            if itemID == 2001 then return env.Enum.InventoryType.IndexRelicType end
        end,
    }
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    for _, mode in ipairs({ "throws", "secret", "invalid", "cached" }) do
        identityMode = mode
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe(), mode .. ": the HUD remains usable")
        local state = test.durabilityState()
        assert(not state.durabilityComplete and not state.repairCostComplete and state.repairCost == nil,
            mode .. ": an unreadable potentially durable slot must not publish partial gear totals")
    end
    local state = test.durabilityState()
    local initialReads = reads
    for _ = 1, state.retryLimit + 10 do
        if not test.durabilityState().durabilityRetryScheduled then break end
        assert(env.__flushNextTimer() and addon:RunUpdateStatsSafe(), "retry the new cached item")
    end
    state = test.durabilityState()
    assert(not state.durabilityRetryScheduled and state.durabilityRetryAttempt == state.retryLimit
        and reads == initialReads + state.retryLimit, "a newly observed cached item cannot retry without a bound")
    local exhaustedReads = reads
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 1017, true)
    assert(addon:RunUpdateStatsSafe() and exhaustedReads == reads, "a holdable item cannot wake the scan")
    available = true
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 2000, true)
    assert(addon:RunUpdateStatsSafe() and reads == exhaustedReads + 1, "the current item can wake one scan")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 50 and state.repairCost == 400,
        "the full durability and exact repair cost exclude only empty and non-durable slots")
    if forever then
        equipped[pendingSlot], available = 2001, false
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", pendingSlot, true)
        assert(addon:RunUpdateStatsSafe(), "a relic replacement renders safely")
        state = test.durabilityState()
        assert(state.durabilityComplete and state.durabilityValue == 80 and state.repairCost == 100,
            "a Forever relic is a non-durable item in the ranged slot")
    end
end
print(flavor .. " newly observed equipped item completeness regressions passed")

for _, history in ipairs({ "cold", "replacement", "repair-only" }) do
    local slot = forever and 18 or 16
    local id, identityReady, pairReady, priceReady = 1000, history ~= "cold", true, true
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true, useWorstDurability = false },
        getInventoryItemDurability = function(index)
            if index == 1 then return 80, 100 end
            if index == slot and pairReady then return 30, 100 end
        end,
        getTooltipInventoryItem = function(_, index)
            if index == 1 then return { repairCost = 100 } end
            if priceReady then return { repairCost = 300 } end
        end,
    })
    env.GetInventoryItemID = function(_, index)
        if index ~= slot then return end
        if not identityReady then error("equipment identity is unavailable") end
        return id
    end
    if history ~= "cold" then env.__fireEvent("PLAYER_ENTERING_WORLD") end
    id, identityReady, pairReady, priceReady = 2000, false, history == "repair-only", false
    if history == "cold" then
        env.__fireEvent("PLAYER_ENTERING_WORLD")
    else
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", slot, true)
    end
    local retries = test.durabilityState().retryLimit
    for _ = 1, retries * 3 do
        assert(addon:RunUpdateStatsSafe())
        local state = test.durabilityState()
        if not (state.durabilityRetryScheduled or state.repairRetryScheduled) then break end
        assert(env.__flushNextTimer())
    end
    local state = test.durabilityState()
    assert(not state.dirty and not state.repairCostComplete
        and not state.durabilityRetryScheduled and not state.repairRetryScheduled)
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
    assert(not test.durabilityState().dirty, "event must not wake gear while its identity is still hidden")
    identityReady, pairReady, priceReady = true, true, true
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", 1000, true)
    assert(not test.durabilityState().dirty, "old item identity cannot wake the newly readable slot")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", id, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(),
        history .. ": matching late identity wakes the exhausted scan")
    state = test.durabilityState()
    assert(state.durabilityComplete and state.durabilityValue == 55 and state.repairCost == 400)
    env.__fireEvent("GET_ITEM_INFO_RECEIVED", id, true)
    assert(not test.durabilityState().dirty, "duplicate item events do not reopen the settled scan")
end
print(flavor .. " late equipment identity recovery passed")

do
    local firstSlot, secondSlot = 16, forever and 18 or 17
    local durable, scans = false, 0
    local equipped = { [firstSlot] = 1001, [secondSlot] = 1002 }
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { showDurability = true, showRepairCost = true },
        getInventoryItemDurability = function(slot)
            if slot == firstSlot then scans = scans + 1 end
            if slot == 1 or (equipped[slot] and durable) then return 80, 100 end
        end,
        getTooltipInventoryItem = function() return { repairCost = 100 } end,
    })
    env.GetInventoryItemID = function(_, slot) return equipped[slot] end
    env.C_Item = { IsItemDataCachedByID = function() return false end }
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local before = scans
    for i = 1, 25 do
        local event = i % 2 == 0 and "ITEM_DATA_LOAD_RESULT" or "GET_ITEM_INFO_RECEIVED"
        env.__fireEvent(event, 1001, true)
        assert(addon:RunUpdateStatsSafe(), "duplicate cold readiness is safe")
    end
    assert(scans == before + 1, "one cold slot cannot repeatedly restart the scan while metadata stays unavailable")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1002, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(),
        "another cold equipped slot may still wake the scan")
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1001, true)
    assert(not test.durabilityState().dirty, "the other cold slot's wakeup does not reset deduplication")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", firstSlot, true)
    assert(addon:RunUpdateStatsSafe(), "a real equipment event resets cold readiness")
    durable = true
    env.__fireEvent("ITEM_DATA_LOAD_RESULT", 1001, true)
    assert(test.durabilityState().dirty and addon:RunUpdateStatsSafe(), "current gear may wake the new generation")
    local state = test.durabilityState()
    assert(state.durabilityComplete and state.repairCostComplete and state.repairCost == 300,
        "a fresh bounded scan recovers the complete equipment totals")
end
print(flavor .. " cold equipped item readiness is bounded")

do
    local env, addon, test = loadStatsPro("enUS", {
        unitGUID = function() return "Player-Capacity" end,
        getSpecialization = function() return 1 end, specID = 73, specRole = "TANK",
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(test.profileOps.enableAccountWide(test.profileState().profileID))
    local sections = { stats = true, layout = true, appearance = true }
    local payload = assert(test.profileTransfer.serialize("Capacity", test.profileState().settings, sections))
    local package = assert(test.profileTransfer.parse(payload))
    local reachedLimit = false
    for _ = 1, 150 do
        local before = test.profileState()
        local ok, reason = test.profileOps.importTransferToContext(package, sections)
        if not ok then
            assert(reason == "profile-capacity", "valid profile growth reports the registry node limit")
            local after = test.profileState()
            assert(after.profiles == before.profiles and after.settings == before.settings
                and after.profileID == before.profileID and test.validateRegistry(after.root),
                "capacity rejection preserves the active valid registry")
            local hint = addon.profileUI.OperationErrorText(reason)
            assert(hint:find("Delete unused settings", 1, true), "capacity message identifies manual cleanup")
            local altEnv, altAddon, altTest = loadStatsPro("enUS", {
                statsProDB = after.root,
                unitGUID = function() return "Player-Capacity-Alt" end,
                getSpecialization = function() return 1 end, specID = 73, specRole = "TANK",
            })
            local budget = altAddon.dbRuntime.NewGraphBudget()
            assert(altAddon.dbRuntime.ValidateRegistry(after.root, budget))
            altAddon.dbRuntime.maxGraphNodes = budget.nodes
            altEnv.__fireEvent("PLAYER_ENTERING_WORLD")
            local fallback = altTest.profileState()
            assert(not fallback.characters["Player-Capacity-Alt"] and altEnv.StatsProFrame:IsShown()
                and not altAddon.profileRuntime.pendingResolution,
                "first login at capacity can show existing settings without allocating a profile")
            local wasVisible, xOffset = fallback.settings.isVisible, fallback.settings.xOfs
            altEnv.SlashCmdList.STATSPRO("hide")
            altEnv.StatsProFrame:ClearAllPoints()
            altEnv.StatsProFrame:SetPoint("CENTER", altEnv.UIParent, "CENTER", 500, 100)
            altEnv.__fireEvent("PLAYER_LOGOUT")
            local reset, resetReason = altTest.profileOps.resetProfile(fallback.profileID)
            assert(not reset and resetReason == "profile-capacity"
                and fallback.settings.isVisible == wasVisible and fallback.settings.xOfs == xOffset,
                "capacity fallback protects saved settings from normal operations and logout")
            local function click(button)
                assert(button:IsEnabled(), "expected available profile action")
                button.scripts.OnClick(button)
            end
            altAddon:OpenConfigMenu()
            click(altEnv.StatsProManageProfilesButton)
            click(altEnv.StatsProProfileAdvancedButton)
            assert(not altEnv.StatsProProfileResetButton:IsEnabled(), "fallback disables regular profile changes")
            click(altEnv.StatsProProfileCleanupButton)
            assert(altEnv.StatsProProfileOperationDialog:IsShown(), "manual cleanup offers confirmation")
            click(altEnv.StatsProProfileOperationConfirmButton)
            assert(altAddon.profileRuntime.ResolvePending(), "cleanup retries the new character assignment")
            local recovered = altTest.profileState()
            assert(recovered.characters["Player-Capacity-Alt"] and not altAddon.profileRuntime.capacityFallback,
                "new character receives a normal assignment after cleanup")
            assert(addon.profileUI.OperationErrorText(reason) == "Profile storage is full.",
                "capacity message does not direct users to unavailable cleanup")
            assert(altTest.profileOps.importTransferToContext(assert(altTest.profileTransfer.parse(payload)), sections),
                "cleanup makes room for a retry")
            reachedLimit = true
            break
        end
    end
    assert(reachedLimit, "fixture reaches the real profile storage limit")
end
print(flavor .. " profile capacity recovery regressions passed")

do
    local guid = "Player-PartialRealm"
    local name, realm = "Дима", nil
    local secretRealm = setmetatable({}, { __concat = function() error("restricted realm cannot enter a name") end })
    local env, addon, test = loadStatsPro("enUS", {
        unitGUID = function() return guid end,
        unitFullName = function() return name, realm end,
        unitClassToken = "MAGE",
        getSpecialization = function() return 1 end,
        specID = 64,
        issecretvalue = function(value) return rawequal(value, secretRealm) end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local original = test.profileState()
    local nextProfileID = original.account.nextProfileID
    assert(original.profileID and original.characters[guid].displayName == "Дима",
        "an unqualified first reading still initializes the character")
    local function expectDisplay(expected)
        env.__fireEvent("UNIT_NAME_UPDATE", "player")
        env.__flushTimers(0)
        local current = test.profileState()
        assert(current.characters[guid].displayName == expected
            and addon.profileRuntime.activeDisplayName == expected)
        assert(current.profileID == original.profileID and current.settings == original.settings
            and current.account.nextProfileID == nextProfileID, "metadata updates retain the same profile")
    end
    realm = "Гордунни"
    expectDisplay("Дима-Гордунни")
    for _, partial in ipairs({ {}, { realm = "" }, { realm = secretRealm } }) do
        realm = partial.realm
        expectDisplay("Дима-Гордунни")
    end
    realm = "ДругойСервер"
    expectDisplay("Дима-ДругойСервер")
    name, realm = "НовоеИмя", nil
    expectDisplay("НовоеИмя")
    realm = "ДругойСервер"
    expectDisplay("НовоеИмя-ДругойСервер")
    print(flavor .. " qualified character metadata survives partial realm readings")
end

local function rejectArm(env, selectedDelay)
    local original = env.C_Timer.After
    local retired
    env.C_Timer.After = function(delay, callback)
        if delay == selectedDelay then
            if not retired then retired = callback end
            error("injected timer registration rejection")
        end
        return original(delay, callback)
    end
    return function()
        env.C_Timer.After = original
        return assert(retired, "the intended timer arm was rejected")
    end
end

local function advanceTicker(env, elapsed)
    for _, frame in ipairs(env.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then
            frame.scripts.OnUpdate(frame, elapsed)
            return
        end
    end
    error("profile recovery needs the persistent ticker")
end

if not forever then
    do
        local env, addon, test = loadStatsPro("enUS", {
            unitGUID = function() return "Player-PositionRollback" end,
            specIndex = 1, specID = 64,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local original = addon.dbRuntime.GetActiveSettings()
        original.xOfs, original.yOfs = false, nil
        test.profileOps.setFailureStage("validate")
        local currentProfileID = test.profileState().profileID
        assert(currentProfileID, "the fixture has an active profile")
        assert(not test.profileOps.resetProfile(currentProfileID), "candidate validation rejects the reset")
        assert(rawequal(original, addon.dbRuntime.GetActiveSettings())
            and rawget(original, "xOfs") == false and rawget(original, "yOfs") == nil,
            "rollback preserves explicit false independently of an absent position field")
    end

    do
        local env, _, test = loadStatsPro("enUS", {
            unitGUID = function() return "Player-BootstrapNoSpec" end,
            getSpecialization = function() return nil end,
        })
        local restoreTimer = rejectArm(env, 0.1)
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local rejectedCallback = restoreTimer()
        rejectedCallback()
        advanceTicker(env, 0.05)
        assert(not env.StatsProFrame:IsShown(), "fallback waits for the usual no-spec settlement delay")
        advanceTicker(env, 0.05)
        assert(env.StatsProFrame:IsShown() and not test.profileRuntimeState().pendingResolution,
            "cold no-spec settlement recovers from a rejected timer without an additional event")
    end

    local function profileFixture()
        local identity = { spec = 64, index = 1, combat = false }
        local env, addon, test = loadStatsPro("enUS", {
            unitClassToken = "MAGE",
            unitGUID = function() return "Player-RetryTimerArm" end,
            inCombatLockdown = function() return identity.combat end,
            getSpecialization = function() return identity.index end,
            getSpecializationInfo = function()
                return identity.spec, "Mage", nil, nil, "DAMAGER", 4
            end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        assert(test.profileRuntimeState().activeSpecID == 64)
        return identity, env, addon.profileRuntime, test
    end

    do
        local identity, env, runtime, test = profileFixture()
        local restoreTimer = rejectArm(env, 0)
        identity.spec = 63
        env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        local rejectedCallback = restoreTimer()
        assert(runtime.pendingResolution and runtime.scheduledToken == nil,
            "failed registration leaves no phantom immediate callback")
        env.__fireEvent("UNIT_NAME_UPDATE", "player")
        rejectedCallback()
        advanceTicker(env, 0)
        assert(test.profileRuntimeState().activeSpecID == 64 and runtime.scheduledToken ~= nil,
            "an abandoned callback cannot consume the fresh request")
        env.__flushTimers(0)
        assert(test.profileRuntimeState().activeSpecID == 63 and not runtime.pendingResolution,
            "the next ordinary event resolves specialization without combat or reload")
    end

    do
        local identity, env, runtime, test = profileFixture()
        local restoreTimer = rejectArm(env, 0)
        identity.spec = 63
        env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        local rejectedCallback = restoreTimer()
        rejectedCallback()
        advanceTicker(env, 0)
        local state = test.profileRuntimeState()
        assert(state.activeSpecID == 63 and not runtime.pendingResolution and runtime.contextTickRetry == nil,
            "the next regular tick resolves a warm profile after the native arm was rejected")
        advanceTicker(env, 0.5)
        assert(test.profileRuntimeState().applyCount == state.applyCount,
            "the ticker fallback only applies the new profile once")
    end

    do
        local identity, env, runtime, test = profileFixture()
        local restoreTimer = rejectArm(env, 0)
        identity.spec, identity.combat = 63, true
        env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        restoreTimer()
        advanceTicker(env, 0.5)
        advanceTicker(env, 0.5)
        assert(test.profileRuntimeState().activeSpecID == 64 and runtime.pendingResolution
            and runtime.contextTickRetry == nil,
            "a rejected warm request spends its one fallback attempt and keeps combat lockdown")
        identity.combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(test.profileRuntimeState().activeSpecID == 63 and not runtime.pendingResolution,
            "the ordinary combat-end request recovers the profile")
    end

    do
        local identity, env, runtime, test = profileFixture()
        identity.index = nil
        local restoreTimer = rejectArm(env, 0.1)
        env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        env.__flushTimers(0)
        local rejectedCallback = restoreTimer()
        rejectedCallback()
        advanceTicker(env, 0.05)
        assert(test.profileRuntimeState().activeSpecID == 64 and runtime.pendingResolution,
            "warm no-spec fallback preserves the normal settlement delay")
        advanceTicker(env, 0.05)
        assert(test.profileRuntimeState().activeSpecID == nil and not runtime.pendingResolution
            and runtime.contextTickRetry == nil,
            "warm no-spec fallback settles without an unrelated event")
    end

    do
        local identity, env, runtime, test = profileFixture()
        identity.spec = nil
        local restoreTimer = rejectArm(env, 0.25)
        assert(not runtime.ResolveCurrent(false))
        local rejectedCallback = restoreTimer()
        assert(runtime.contextRetryToken == nil and runtime.contextRetryCount == 1,
            "rejected context retry spends one attempt without blocking another")
        assert(not runtime.ResolveCurrent(false) and runtime.contextRetryToken ~= nil
            and runtime.contextRetryCount == 2)
        rejectedCallback()
        identity.spec = 63
        env.__flushTimers(0.5)
        assert(test.profileRuntimeState().activeSpecID == 63 and not runtime.pendingResolution)
    end

    do
        local identity, env, runtime, test = profileFixture()
        identity.index = nil
        local restoreTimer = rejectArm(env, 0.1)
        assert(not runtime.ResolveCurrent(false))
        local rejectedCallback = restoreTimer()
        assert(runtime.noSpecRetryToken == nil)
        assert(not runtime.ResolveCurrent(false) and runtime.noSpecRetryToken ~= nil)
        rejectedCallback()
        assert(test.profileRuntimeState().activeSpecID == 64 and runtime.noSpecRetryToken ~= nil,
            "a replacement no-spec retry owns a different token in the same request generation")
        env.__flushTimers(0.1)
        assert(test.profileRuntimeState().activeSpecID == nil and not runtime.pendingResolution,
            "the accepted timer still settles the terminal no-spec fallback")
    end

    do
        local _, env, runtime, test = profileFixture()
        local restoreTimer = rejectArm(env, 0.25)
        local apply = runtime.applyActiveSettings
        runtime.applyActiveSettings = function() error("injected runtime apply failure") end
        runtime.forceReapply = true
        assert(not runtime.ResolveCurrent(false))
        local rejectedCallback = restoreTimer()
        assert(runtime.forceReapplyRetryToken == nil and runtime.forceReapplyRetryCount == 1)
        assert(not runtime.ResolveCurrent(false) and runtime.forceReapplyRetryToken ~= nil)
        rejectedCallback()
        advanceTicker(env, 0.25)
        assert(runtime.forceReapplyRetryCount == 2 and runtime.forceReapplyRetryToken ~= nil,
            "an accepted force retry supersedes the ticker attempt")
        runtime.applyActiveSettings = apply
        env.__flushTimers(0.5)
        assert(test.profileRuntimeState().activeSpecID == 64 and not runtime.forceReapply
            and not runtime.pendingResolution, "a rejected apply retry leaves the original profile recoverable")
    end
    do
        local _, env, runtime, test = profileFixture()
        local restoreTimer = rejectArm(env, 0.25)
        local apply = runtime.applyActiveSettings
        local attempts = 0
        runtime.applyActiveSettings = function()
            attempts = attempts + 1
            error("injected runtime apply failure")
        end
        runtime.forceReapply = true
        assert(not runtime.ResolveCurrent(false))
        local rejectedCallback = restoreTimer()
        rejectedCallback()
        advanceTicker(env, 0.125)
        assert(attempts == 1)
        runtime.applyActiveSettings = apply
        advanceTicker(env, 0.125)
        assert(test.profileRuntimeState().activeSpecID == 64 and not runtime.forceReapply
            and not runtime.pendingResolution and runtime.contextTickRetry == nil,
            "a regular tick recovers a rejected force retry on its original deadline")
    end
    do
        local _, env, runtime = profileFixture()
        local timer = env.C_Timer.After
        env.C_Timer.After = function() error("persistent arm failure") end
        runtime.forceReapply = true
        local attempts = 0
        runtime.applyActiveSettings = function()
            attempts = attempts + 1
            error("persistent runtime apply failure")
        end
        assert(not runtime.ResolveCurrent(false))
        for _, delay in ipairs({ 0.25, 0.5, 0.75, 1 }) do advanceTicker(env, delay) end
        env.C_Timer.After = timer
        assert(attempts == 4 and runtime.forceReapply and runtime.contextTickRetry == nil,
            "force retry remains bounded to three retries after the initial failure")
    end
    do
        local _, env, runtime, test = profileFixture()
        local state = test.profileState()
        local nextID = state.account.defaultProfileID
        assert(state.profileID ~= nextID)
        local applyCount = test.profileRuntimeState().applyCount
        state.characters[runtime.activeGUID].specProfiles[64] = nextID
        local restoreTimer = rejectArm(env, 0)
        test.profileViewModel()
        local rejectedCallback = restoreTimer()
        assert(runtime.bindingReconciliationPending and runtime.bindingReconciliationToken == nil
            and test.profileRuntimeState().applyCount == applyCount,
            "a rejected binding reconciliation retains the old applied payload")
        rejectedCallback()
        advanceTicker(env, 0)
        assert(test.profileState().profileID == nextID and not runtime.bindingReconciliationPending
            and test.profileRuntimeState().applyCount == applyCount + 1,
            "the ticker reconciles an externally changed assignment exactly once without another model read")
    end
    do
        local env, addon = loadStatsPro("enUS", { statsProDB = { dbVersion = 11, account = {} } })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local root, runtime = env.StatsProDB, addon.profileRuntime
        assert(addon.dbRuntime.mode == "corrupt")
        runtime.forceReapply, runtime.pendingResolution = true, true
        runtime.corruptRollbackRoot = root
        local generation = runtime.requestGeneration
        local restoreTimer = rejectArm(env, 0.25)
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        local rejectedCallback = restoreTimer()
        assert(runtime.corruptRollbackRetryToken == nil and runtime.corruptRollbackRetryCount == 0
            and runtime.corruptRollbackTickRetry and runtime.requestGeneration ~= generation,
            "the corrupt retry survives the ordinary combat-end context reset")
        rejectedCallback()
        advanceTicker(env, 0.125)
        assert(runtime.forceReapply)
        advanceTicker(env, 0.125)
        assert(not runtime.forceReapply and runtime.corruptRollbackRetryToken == nil
            and addon.dbRuntime.mode == "corrupt" and env.StatsProDB == root,
            "successful reapply keeps the original corrupt SavedVariables intact and read-only")
    end
    do
        local env, addon = loadStatsPro("enUS", { statsProDB = { dbVersion = 11, account = {} } })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local root, runtime = env.StatsProDB, addon.profileRuntime
        runtime.forceReapply, runtime.pendingResolution = true, true
        local timer = env.C_Timer.After
        env.C_Timer.After = function() error("persistent arm failure") end
        local attempts = 0
        runtime.applyActiveSettings = function()
            attempts = attempts + 1
            error("persistent corrupt rollback apply failure")
        end
        assert(not runtime.ScheduleCorruptRollbackApply(root))
        for _, delay in ipairs({ 0.25, 0.5, 0.75, 1 }) do advanceTicker(env, delay) end
        env.C_Timer.After = timer
        assert(attempts == 3 and runtime.corruptRollbackRetryCount == 3
            and runtime.forceReapply and runtime.corruptRollbackTickRetry == nil and env.StatsProDB == root,
            "corrupt rollback remains bounded to the original three apply attempts")
    end
else
    local classReady, guidReady = false, true
    local env, addon, test = loadStatsPro("enUS", {
        unitGUID = function() if guidReady then return "Player-DeferredStarterArm" end end,
        foreverAPIs = { UnitClass = function()
            if classReady then return "Mage", "MAGE", 8 end
        end },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local before = test.profileState()
    local nextProfileID = before.root.account.nextProfileID
    addon:OpenConfigMenu()
    classReady = true
    env.__fireEvent("UNIT_NAME_UPDATE", "player")
    env.__flushTimers(0)
    local runtime = addon.profileRuntime
    local pending = assert(runtime.foreverPendingStarter)
    assert(pending.deferred and not before.settings.showSpellCrit)
    guidReady = false
    env.__fireEvent("UNIT_NAME_UPDATE", "player")
    env.__flushTimers(1)
    assert(runtime.pendingResolution and runtime.contextRetryCount == 3
        and not runtime.contextRetryToken and not runtime.contextTickRetry,
        "an exhausted context retains pending state without an in-flight callback")
    guidReady = true
    local restoreTimer = rejectArm(env, 0)
    env.StatsProConfigFrame:Hide()
    assert(pending.resumeScheduled and runtime.foreverStarterTickRetry)
    advanceTicker(env, 0)
    local rejectedCallback = restoreTimer()
    rejectedCallback()
    assert(not pending.resumeScheduled and not runtime.foreverStarterTickRetry
        and test.profileState().settings == before.settings,
        "the rejected close callback is inert after the single fallback dispatch")
    advanceTicker(env, 0)
    local updated = test.profileState()
    assert(updated.profileID == before.profileID and updated.settings.showSpellCrit
        and updated.root.account.nextProfileID == nextProfileID,
        "the deferred starter wakes on Settings close without allocating a duplicate profile")
end
print(flavor .. " rejected profile timer arm regressions passed")

if not forever then
    local rating, percent = 0, 5
    local function readRating() return rating end
    local function readPercent() return percent end
    local env, addon, test = loadStatsPro("enUS", {
        unitGUID = function() return "Player-HideZero" end,
        getSpecialization = function() return 1 end, specID = 64, specRole = "DAMAGER",
        unitClassToken = "MAGE",
        statsProDB = {
            showRating = true, showPercentage = false,
            showOffensive = true, hideZeroOffensive = true,
            showCrit = true, showHaste = true, showMastery = true, showVersatility = true,
            showTertiary = true, hideZeroTertiary = true, showLeech = true, showAvoidance = true, showSpeed = false,
        },
        getCombatRating = readRating,
        getCritChance = readPercent, getHaste = readPercent, getMasteryEffect = readPercent,
        getVersatilityBonus = readPercent, getLifesteal = readPercent, getAvoidance = readPercent,
        issecretvalue = function(value) return value == -1234 or value == -1235 end,
        roundToNearestString = function(value) return value == -1234 and "1234" or "1235" end,
    })
    local archon = assert(loadfile("StatsPro_ArchonTargets.lua"))
    setfenv(archon, env)
    archon()
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    local function expectRows(expectedOffensive, expectedTertiary)
        local blocks = test.buildRenderBlocks()
        assert(#blocks[2].labels == expectedOffensive and #blocks[3].labels == expectedTertiary,
            "Hide Zero follows the visible value columns")
        return blocks[2]
    end
    expectRows(0, 0)
    rating = 250
    local contextReads = 0
    local getCurrentSnapshot = addon.archonTargets.GetCurrentSnapshot
    addon.archonTargets.GetCurrentSnapshot = function()
        contextReads = contextReads + 1
        return getCurrentSnapshot()
    end
    local rated = expectRows(4, 2)
    assert(contextReads == 1, "four rated rows share one Archon context")
    assert(type(rated.targetRows[1]) == "table" and rated.targetRows[1].current == 250,
        "rating-only rows retain Archon comparison metadata")
    local snapshot = env.StatsProArchonTargets
    env.StatsProArchonTargets = nil
    contextReads = 0
    local noSnapshot = expectRows(4, 2)
    assert(contextReads == 1 and noSnapshot.targetRows[1] == false and noSnapshot.targetRows[4] == false,
        "four rated rows also share an unavailable Archon context")
    env.StatsProArchonTargets = snapshot
    rating = -1234
    expectRows(4, 2)
    rating = -1235
    expectRows(4, 2)
    rating = 0
    expectRows(0, 0)
    rating = -1234
    expectRows(0, 0)
    rating, percent = 250, 0
    settings.showRating, settings.showPercentage = false, true
    test.cacheSettings()
    expectRows(0, 0)
    settings.showRating = true
    test.cacheSettings()
    expectRows(4, 2)
    rating, percent = 0, 5
    expectRows(4, 2)

    settings.showRating, rating = false, 250
    test.cacheSettings()
    local hiddenRating = expectRows(4, 2)
    for index = 1, 3 do
        assert(hiddenRating.targetRows[index].current == 250, "Archon reads a new clean rating while it is hidden")
    end
    settings.showRating, settings.showPercentage, rating = true, false, -1234
    test.cacheSettings()
    expectRows(4, 0)

    settings.showRating, settings.showPercentage, rating = false, true, 0
    test.cacheSettings()
    expectRows(4, 2)
    settings.showRating, settings.showPercentage, rating = true, false, -1234
    test.cacheSettings()
    expectRows(0, 0)

    settings.showPercentage, settings.hideZeroOffensive, settings.hideZeroTertiary = false, false, false
    test.cacheSettings()
    expectRows(4, 2)
    print("Retail displayed-column Hide Zero regressions passed")
end

-- A styled FontString can retain its own font even while GetFontObject still
-- identifies the shared parent. Changing that parent must not strand Settings.
for _, failFirst in ipairs({ false, true }) do
    local env, addon, test = loadStatsPro("enUS")
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local before = test.configFontState()
    local fail = failFirst
    for _, entry in ipairs(before.entries) do
        local region = entry.region
        local originalGet, originalSet = region.GetFont, region.SetFont
        local font, size, flags = region:GetFont()
        local pinned = true
        region.GetFont = function(self)
            if pinned then return font, size, flags end
            return originalGet(self)
        end
        region.SetFont = function(self, path, height, style)
            if fail and path == "Fonts\\ARIALN.TTF" then return false end
            pinned = false
            return originalSet(self, path, height, style)
        end
    end
    if failFirst then
        assert(not test.applyConfigFont("Fonts\\ARIALN.TTF", true), "failed direct fallback remains atomic")
        for index, entry in ipairs(test.configFontState().entries) do
            assert(entry.actualFont == before.entries[index].actualFont, "fallback failure restores every font")
            assert(entry.actualText == before.entries[index].actualText, "fallback failure preserves every label")
        end
        fail = false
    end
    assert(test.applyConfigFont("Fonts\\ARIALN.TTF", true), "same-owner overrides recover through direct Settings update")
    for _, entry in ipairs(test.configFontState().entries) do
        local expected = entry.nameText and addon.sharedFonts.baseline.path or "Fonts\\ARIALN.TTF"
        assert(entry.actualFont == expected, "every Settings region gets its assigned font despite local override")
    end
    assert(test.applyConfigFont("Fonts\\2002.ttf", true), "subsequent Korean switch also updates direct regions")
    for _, entry in ipairs(test.configFontState().entries) do
        local expected = entry.nameText and addon.sharedFonts.baseline.path or "Fonts\\2002.ttf"
        assert(entry.actualFont == expected, "every Settings region gets its assigned font after switching to Korean")
    end
end
print(flavor .. " Settings inherited-override recovery regressions passed")

-- EditBox:SetFont requires a flags string even when FontString accepts nil.
-- The hidden profile-transfer input participates in the same Settings transaction.
do
    local env, addon, test = loadStatsPro("enUS", { lsmFonts = { { name = "Chinese", path = "Fonts\\ARHei.TTF" } } })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local input
    for _, entry in ipairs(test.configFontState().entries) do
        if entry.roleKey == "transferInput" then input = entry.region; break end
    end
    assert(input, "real profile-transfer EditBox is registered")
    local font, size, flags = input:GetFont()
    input:SetFont(font, size, flags or "")
    local originalSet = input.SetFont
    input.SetFont = function(self, path, height, style)
        assert(type(style) == "string", "EditBox flags must be a string")
        return originalSet(self, path, height, style)
    end
    for _, path in ipairs({ "Fonts\\ARHei.TTF", "Fonts\\ARIALN.TTF", "Fonts\\2002.ttf" }) do
        local applied, status = test.applyConfigFont(path, true)
        assert(applied, "hidden EditBox must not roll back Settings font switch: " .. tostring(status) .. " " .. tostring(addon.fontRuntime.configFontFailure) .. " " .. tostring(addon.fontRuntime.configFontFailureChild))
        for _, entry in ipairs(test.configFontState().entries) do
            local expected = entry.nameText and addon.sharedFonts.baseline.path or path
            assert(entry.actualFont == expected, "all Settings regions receive their assigned font")
        end
    end
end
print(flavor .. " EditBox font flags regressions passed")

-- A single unavailable Settings region must not strand committed localization.
do
    local function fixture()
        local state = { failures = 1, attempts = 0, combat = false, specID = 73 }
        local env, addon, test = loadStatsPro("enUS", {
            lsmFonts = {},
            unitGUID = function() return "Player-1-SETTINGS-RECOVERY" end,
            getSpecialization = function() return 1 end,
            getSpecializationInfo = function()
                return state.specID, state.specID == 73 and "Protection" or "Arms",
                    nil, nil, state.specID == 73 and "TANK" or "DAMAGER", 1
            end,
            inCombatLockdown = function() return state.combat end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        env.__flushTimers(0)
        addon:OpenConfigMenu()
        local input
        for _, entry in ipairs(test.configFontState().entries) do
            if entry.roleKey == "transferInput" then input = entry.region; break end
        end
        assert(input, "recovery uses the real transfer input")
        input:SetFont(input:GetFont())
        local original = input.SetFont
        input.SetFont = function(self, path, height, flags)
            if path == "Fonts\\ARIALN.TTF" then
                state.attempts = state.attempts + 1
                if state.failures > 0 then state.failures = state.failures - 1; return false end
            end
            return original(self, path, height, flags)
        end
        state.env, state.addon, state.test = env, addon, test
        state.select = function(locale)
            local dropdown = env.StatsProLanguageDropdown
            dropdown.dropdownInit()
            for _, info in ipairs(dropdown.dropdownEntries) do
                if info.value == locale then info.func(); return end
            end
            error("missing language " .. locale)
        end
        state.tick = function() addon:RunUpdateStatsSafe() end
        return state
    end

    local once = fixture()
    local before = once.test.profileState()
    local root, settings, profile = before.root, before.settings, before.root.profiles[before.profileID]
    once.select("ruRU")
    once.tick()
    assert(once.attempts == 2, "one-shot region failure retries automatically")
    assert(once.test.configFontState().currentFont == "Fonts\\ARIALN.TTF", "Settings recovers without manual apply")
    assert(once.test.profileState().root == root and once.test.profileState().settings == settings
        and root.profiles[before.profileID] == profile, "font recovery preserves profile graph identities")
    assert(root.account.forceLocale ~= "ruRU" and once.test.getDB("forceLocale") == "ruRU",
        "recovery preserves the preview without saving")
    once.env.StatsProLayoutEditorapply:GetScript("OnClick")(once.env.StatsProLayoutEditorapply)
    assert(root.account.forceLocale == "ruRU", "recovery preserves committed locale")
    assert(settings.font == "Fonts\\FRIZQT__.TTF" and settings.fontBeforeAutoSwitch == nil, "recovery preserves the preference without creating a synthetic restore field")

    local persistent = fixture()
    persistent.failures = 100
    persistent.select("ruRU")
    for _, delay in ipairs({ 0.2, 1, 3, 5 }) do
        persistent.env.__flushTimers(delay)
        persistent.tick()
    end
    local attempts = persistent.attempts
    for _ = 1, 20 do persistent.env.__flushTimers(10); persistent.tick() end
    assert(attempts == 6 and persistent.attempts == attempts, "persistent Settings failure has a fixed retry budget")

    for _, guard in ipairs({ "combat", "unknown-combat", "transition", "preview", "latest-locale" }) do
        local guarded = fixture()
        guarded.failures = 100
        guarded.select("ruRU")
        local oldAttempts = guarded.attempts
        guarded.failures = 0
        if guard == "combat" then guarded.combat = true
        elseif guard == "unknown-combat" then guarded.combat = nil
        elseif guard == "transition" then guarded.addon.profileRuntime.transitioning = true
        elseif guard == "preview" then guarded.addon.settingsUI.localization.Preview(guarded.addon, "koKR")
        else guarded.select("zhCN") end
        guarded.env.__flushTimers(0.2)
        guarded.tick()
        if guard ~= "latest-locale" then
            assert(guarded.attempts == oldAttempts, guard .. ": retry waits for safe context")
        end
        if guard == "preview" then
            assert(guarded.test.fontSupports(guarded.test.configFontState().currentFont, "Hangul"), "retry preserves hovered script")
            guarded.addon.settingsUI.localization.CancelPreview(guarded.addon)
        elseif guard == "latest-locale" then
            assert(guarded.test.fontSupports(guarded.test.configFontState().currentFont, "Hans"), "old retry cannot restore former locale")
        else
            guarded.combat = false
            guarded.addon.profileRuntime.transitioning = false
        end
        guarded.tick()
        assert(guarded.test.fontSupports(guarded.test.configFontState().currentFont,
            guard == "latest-locale" and "Hans" or "Cyrillic"), guard .. ": recovery uses latest locale")
    end

    local handoff = fixture()
    handoff.failures = 100
    handoff.select("ruRU")
    handoff.env.StatsProLayoutEditorapply:GetScript("OnClick")(handoff.env.StatsProLayoutEditorapply)
    local old = handoff.test.profileState()
    local oldSettings, oldFont, oldSaved = old.settings, old.settings.font, old.settings.fontBeforeAutoSwitch
    if forever then
        -- Forever routes character/manual profiles without Retail specialization.
        local switched, result = handoff.test.profileOps.enableAccountWide(old.profileID)
        assert(switched and result.created, "manual account-wide switch creates a separate profile")
    else
        handoff.specID = 71
        handoff.env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    end
    handoff.env.__flushTimers(0)
    local current = handoff.test.profileState()
    assert(current.profileID ~= old.profileID and current.settings ~= oldSettings,
        "real profile-context change selects new settings")
    handoff.failures = 0
    handoff.env.__flushTimers(0.2)
    handoff.tick()
    assert(handoff.test.configFontState().currentFont == "Fonts\\ARIALN.TTF", "retry recovers in latest profile")
    assert(handoff.test.profileState().settings == current.settings, "retry preserves new settings identity")
    assert(oldSettings.font == oldFont and oldSettings.fontBeforeAutoSwitch == oldSaved, "retry cannot mutate outgoing settings")
end
print(flavor .. " committed Settings recovery regressions passed")

for _, permanentFailure in ipairs({ false, true }) do
    local protectedHaste, combat, restricted, failFormat = {}, false, false, false
    local useIntegerFallback = true
    ---@type {CreateFontString: function}?
    local scratchOwner
    local function readHaste() return restricted and protectedHaste or 12.5 end
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProDB = {
            showOffensive = true, showHaste = true, showMeleeHaste = true,
            showCrit = false, showMastery = false, showVersatility = false,
            showRating = false, showPercentage = true, showTertiary = false, showDefensive = false,
        },
        inCombatLockdown = function() return combat end,
        getHaste = readHaste,
        foreverAPIs = { GetMeleeHaste = readHaste },
        issecretvalue = function(value) return rawequal(value, protectedHaste) end,
        setFormattedText = function(holder, format)
            scratchOwner = holder:GetParent()
            if failFormat then error("transient protected formatter failure") end
            return string.format(format, 24.6)
        end,
        roundToNearestString = function()
            if useIntegerFallback then return "25" end
        end,
    })
    local function displayedValue(text)
        assert(addon:RunUpdateStatsSafe())
        local hud = test.panelVisualState()
        return (hud.mainRatingText .. hud.mainValueText):find(text, 1, true) ~= nil
    end
    local function enterCombat()
        combat, restricted = true, true
        env.__fireEvent("PLAYER_REGEN_DISABLED")
    end
    local function leaveCombat()
        combat, restricted = false, false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local clean = forever and "12.50%" or "12.5%"
    local decimal = forever and "24.60%" or "24.6%"
    assert(displayedValue(clean), "a clean Haste value seeds the display fallback")
    enterCombat()
    failFormat = true
    assert(displayedValue("25%"), "a failed scratch formatter falls back to native integer text")
    useIntegerFallback = false
    assert(displayedValue(clean), "a missing native fallback preserves the last clean Haste value")
    useIntegerFallback, failFormat = true, false

    local owner = assert(scratchOwner, "the native formatter captures its scratch frame")
    local createFontString, allocations = owner.CreateFontString, 0
    owner.CreateFontString = function(...)
        allocations = allocations + 1
        if permanentFailure or allocations == 1 then error("scratch allocation unavailable") end
        return createFontString(...)
    end
    leaveCombat()
    enterCombat()
    assert(allocations == 1 and displayedValue("25%"), "one failed allocation keeps the temporary fallback")
    leaveCombat()
    enterCombat()
    assert(allocations == 2, "the next combat exit retries the failed scratch allocation once")
    assert(displayedValue(permanentFailure and "25%" or decimal), "recovery restores native decimal Haste when available")

    failFormat = true
    assert(displayedValue("25%"), "a failing replacement can also be retired")
    for _ = 1, 4 do
        leaveCombat()
        enterCombat()
        assert(displayedValue("25%") and allocations == 2,
            "combat transitions cannot allocate unbounded replacement scratch regions")
    end
end
print(flavor .. " protected decimal formatter allocation recovery passed")

-- The scaled protected-number formatters recover after combat without retrying
-- a failing native call on every HUD update.
for _, kind in ipairs(forever and { "Movement", "MP5" } or { "Movement" }) do
    local first, second = {}, {}
    local combat, phase = false, "probe-error"
    local probeCalls, restrictedCalls = 0, 0
    local opts = {
        statsProDB = {
            showOffensive = false, showTertiary = false, showDefensive = false,
            showMainStat = false, showStamina = false, showItemLevel = false,
        },
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, first) or rawequal(value, second) end,
        abbreviateNumbers = function(value)
            if type(value) == "number" then
                probeCalls = probeCalls + 1
                if phase == "probe-error" then error("transient clean probe failure") end
                if kind == "Movement" then return value == 7 and "100,0%" or "150,0%" end
                return "10,25"
            end
            restrictedCalls = restrictedCalls + 1
            if phase == "protected-error" then return nil end
            if kind == "Movement" then return rawequal(value, first) and "110,0%" or "150,0%" end
            return rawequal(value, first) and "30,25" or "38,75"
        end,
        setFormattedText = function(_, format, value)
            assert(format == "%.1f yd/s", "Movement preserves the live raw-speed format")
            return rawequal(value, first) and "7,7 yd/s" or "10,5 yd/s"
        end,
    }
    local env, addon = loadStatsPro("enUS", opts)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function cycleCombat()
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        combat = true
        env.__fireEvent("PLAYER_REGEN_DISABLED")
    end
    local function read(value)
        if kind == "MP5" then return addon.forever.FormatRestrictedMP5(value) end
        local _, text = addon.movementRuntime.ResolvePercent(value)
        return text
    end
    local fallbackFirst = kind == "Movement" and "7,7 yd/s" or nil
    local fallbackSecond = kind == "Movement" and "10,5 yd/s" or nil
    local nativeFirst = kind == "Movement" and "110,0%" or "30,25"
    local nativeSecond = kind == "Movement" and "150,0%" or "38,75"
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(read(first) == fallbackFirst, kind .. ": failed clean probe uses fallback")
    local failedProbes = probeCalls
    phase = "ready"
    assert(read(second) == fallbackSecond and probeCalls == failedProbes and restrictedCalls == 0,
        kind .. ": clean probe is not repeated in the same combat")
    cycleCombat()
    assert(read(first) == nativeFirst and probeCalls > failedProbes and restrictedCalls == 1,
        kind .. ": clean probe can recover on the next combat")

    phase = "protected-error"
    assert(read(first) == fallbackFirst and restrictedCalls == 2,
        kind .. ": malformed protected result uses the correct fallback")
    phase = "ready"
    assert(read(second) == fallbackSecond and restrictedCalls == 2,
        kind .. ": protected call is not repeated in the same combat")
    cycleCombat()
    assert(read(first) == nativeFirst and read(second) == nativeSecond and restrictedCalls == 4,
        kind .. ": resumed native path displays consecutive live values")

    local readyFormatter = env.AbbreviateNumbers
    local function replaceFormatter(formatter)
        env.AbbreviateNumbers = formatter
    end
    local blankCalibration, blankProbes = true, 0
    replaceFormatter(function(value, ...)
        if type(value) == "number" and blankCalibration then
            blankProbes = blankProbes + 1
            return ""
        end
        return readyFormatter(value, ...)
    end)
    assert(read(first) == fallbackFirst and blankProbes > 0,
        kind .. ": blank calibration safely uses the raw-unit fallback")
    local priorProbeCalls = probeCalls
    blankCalibration = false
    assert(read(second) == fallbackSecond and probeCalls == priorProbeCalls,
        kind .. ": recovered calibration waits until a normal retry event")
    cycleCombat()
    assert(read(second) == nativeSecond and probeCalls > priorProbeCalls,
        kind .. ": blank calibration does not permanently reject the same native formatter")

    local incompatibleProbes, unexpectedProtectedCalls = 0, 0
    local compatible = false
    replaceFormatter(function(value)
        if type(value) ~= "number" then
            unexpectedProtectedCalls = unexpectedProtectedCalls + 1
            return nativeFirst
        end
        incompatibleProbes = incompatibleProbes + 1
        if not compatible then return "1.0" end
        if kind == "Movement" then return value == 7 and "100%" or "150%" end
        return "10.25"
    end)
    assert(read(first) == fallbackFirst and incompatibleProbes > 0, kind .. ": clean mismatch fails closed")
    local provenMismatch = incompatibleProbes
    compatible = true
    cycleCombat()
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(read(second) == fallbackSecond and incompatibleProbes == provenMismatch and unexpectedProtectedCalls == 0,
        kind .. ": a proven mismatch remains cached across recovery events")
    print(flavor .. " " .. kind .. " protected formatter recovery regressions passed")
end

-- Native formatting failure preserves either the previous reading or the unknown-value unit.
do
    local secretSpeed, speed, combat = {}, 7, false
    local unavailable = false
    local function getUnitSpeed() return 0, speed, 0, 0 end
    local function getParryChance()
        if not unavailable then return combat and secretSpeed or 5 end
    end
    local env, _, test = loadStatsPro("enUS", {
        specIndex = 1, specID = 64,
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, secretSpeed) end,
        getUnitSpeed = getUnitSpeed,
        getParryChance = getParryChance,
        foreverAPIs = { GetUnitSpeed = getUnitSpeed, GetParryChance = getParryChance },
        abbreviateNumbers = function() error("abbreviation rejected") end,
        setFormattedText = function() error("native format rejected") end,
        roundToNearestString = function() error("native rounding rejected") end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    settings.showTertiary, settings.showPercentage, settings.showRating = true, true, false
    settings.showSpeed, settings.showMovementSpeed, settings.hideZeroTertiary = true, true, true
    settings.showDefensive, settings.showParry, settings.hideZeroDefensive = true, true, true
    test.cacheSettings()
    local function displayedStat(section, name)
        for _, block in ipairs(test.buildRenderBlocks()) do
            if block.splitKey == section then
                for index, label in ipairs(block.labels) do
                    if label:find(name, 1, true) then return block.ratings[index] .. block.values[index] end
                end
            end
        end
        return ""
    end
    assert(displayedStat("splitTertiary", "Movement"):find(forever and "100%" or "100.0%", 1, true),
        "movement has a clean percentage before combat")
    assert(displayedStat("splitDefensive", "Parry"):find(forever and "5.00%" or "5.0%", 1, true),
        "parry has a clean percentage before combat")
    speed, combat = secretSpeed, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(displayedStat("splitTertiary", "Movement"):find(forever and "100%" or "100.0%", 1, true),
        flavor .. ": protected movement formatting failure keeps the previous reading")
    assert(displayedStat("splitDefensive", "Parry"):find(forever and "5.00%" or "5.0%", 1, true),
        flavor .. ": protected parry formatting failure keeps the previous reading")
    if forever then
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
        assert(displayedStat("splitTertiary", "Movement"):find("100%", 1, true),
            "Forever equipment changes preserve readable movement for the same movement mode")
        assert(displayedStat("splitDefensive", "Parry"):find("5.00%", 1, true),
            "Forever equipment changes preserve the last readable parry")
    else
        speed, unavailable = nil, true
        assert(plain(displayedStat("splitTertiary", "Movement")) == "100.0%"
            and plain(displayedStat("splitDefensive", "Parry")) == "5.0%",
            "unavailable Retail readings also preserve Movement and Parry")
        env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16)
        assert(displayedStat("splitTertiary", "Movement") == ""
            and displayedStat("splitDefensive", "Parry") == "",
            "Retail fallback clears after an equipment change")
    end
end

if not forever then
    local secretSpeed, speed, combat = {}, 0, false
    local env, _, test = loadStatsPro("enUS", {
        specIndex = 1, specID = 64,
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, secretSpeed) end,
        getUnitSpeed = function() return 0, speed, 0, 0 end,
        abbreviateNumbers = function(value)
            if rawequal(value, secretSpeed) then return "125.0%" end
            return value == 7 and "100.0%" or "150.0%"
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    settings.showTertiary, settings.showPercentage, settings.showRating = true, true, false
    settings.showSpeed, settings.hideZeroTertiary = true, true
    test.cacheSettings()
    local function movementRow()
        for _, block in ipairs(test.buildRenderBlocks()) do
            if block.splitKey == "splitTertiary" then
                for index, label in ipairs(block.labels) do
                    if label:find("Movement", 1, true) then
                        return plain(block.ratings[index] .. block.values[index])
                    end
                end
            end
        end
    end
    assert(movementRow() == nil, "clean zero ground speed is hidden")
    speed, combat = secretSpeed, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(movementRow() == nil, "successful native formatting cannot override the last clean Hide Zero decision")
    speed, combat = 7, false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(movementRow() == "100.0%", "clean nonzero ground speed is visible")
    speed, combat = secretSpeed, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    assert(movementRow() == "125.0%", "the visible restricted row displays the live formatted ground speed")
end

-- A failed hidden FontString stays retired. The next combat gets one fresh
-- holder, and repeated native failures stay bounded for the session.
do
    local combat, reject = false, false
    local secretA, secretB = {}, {}
    local parry = 5
    local holderCalls = {}
    local function getParryChance() return parry end
    local env, addon, test = loadStatsPro("enUS", {
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, secretA) or rawequal(value, secretB) end,
        getParryChance = getParryChance,
        foreverAPIs = { GetParryChance = getParryChance },
        setFormattedText = function(holder, _, value)
            holderCalls[#holderCalls + 1] = holder
            if reject then error("native formatter rejected") end
            return rawequal(value, secretA) and "17.2%" or "23.9%"
        end,
        roundToNearestString = function(value) return rawequal(value, secretA) and "17" or "24" end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    settings.showDefensive, settings.showParry, settings.hideZeroDefensive = true, true, true
    test.cacheSettings()
    local function parryText()
        for _, block in ipairs(test.buildRenderBlocks()) do
            if block.splitKey == "splitDefensive" then
                for index, label in ipairs(block.labels) do
                    if label:find("Parry", 1, true) then return block.ratings[index] .. block.values[index] end
                end
            end
        end
        return ""
    end
    local function enter(value)
        combat, parry = true, value
        env.__fireEvent("PLAYER_REGEN_DISABLED")
    end
    local function leave()
        combat, parry = false, 5
        env.__fireEvent("PLAYER_REGEN_ENABLED")
    end
    assert(parryText():find("5.", 1, true), "clean Parry first seeds Hide Zero")
    reject = true
    enter(secretA)
    assert(parryText():find("17%", 1, true) and #holderCalls == 1, "native failure uses integer fallback")
    leave()
    reject = false
    enter(secretB)
    assert(parryText():find("23.9%", 1, true) and #holderCalls == 2 and holderCalls[1] ~= holderCalls[2],
        "next combat restores precision on a fresh native formatter")
    reject = true
    assert(parryText():find("24%", 1, true) and #holderCalls == 3, "failed replacement also falls back")
    leave()
    reject = false
    enter(secretA)
    assert(parryText():find("17%", 1, true) and #holderCalls == 3,
        "later combat cannot allocate unbounded replacement holders")
    assert(addon:RunUpdateStatsSafe(), "failed native formatters cannot abort the HUD update")
end

for _, ownedAlias in ipairs({ false, true }) do
    local snapshot = assert(loadfile("AntraktFontCatalog.lua"))()
    local face = snapshot.fonts[1]
    local path = ownedAlias and face.path or "Interface\\AddOns\\SharedMedia_MyMedia\\fonts\\LateReady.ttf"
    local savedPath = ownedAlias and face.aliases[1] or path
    local ready = false
    local function canApply(_, font) return (font ~= path and font ~= savedPath) or ready end
    local env, addon, test = fixtures.loadStatsPro("enUS", {
        forever = forever,
        statsProDB = { font = savedPath },
        bundledFonts = ownedAlias,
        lsmFonts = { { name = "Late Ready", path = path } },
        setFontResult = canApply,
        fontObjectSetFontResult = canApply,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    for _ = 1, 8 do
        if not env.__flushNextTimer(5) then break end
    end
    local attempts = test.fontRuntimeState().pendingRetryAttempt
    assert(attempts == 4 and not test.fontRuntimeState().pendingRetryScheduled
        and test.currentRuntimeFontPath() ~= path, "font starts in exhausted fallback")
    env.__registerLSMFont("Unrelated", "Interface\\AddOns\\SharedMedia_MyMedia\\fonts\\Unrelated.ttf")
    env.__flushTimers(0)
    assert(addon:RunUpdateStatsSafe())
    assert(test.fontRuntimeState().pendingRetryAttempt == attempts
        and not test.fontRuntimeState().pendingRetryScheduled, "unrelated registration cannot restart the same retry budget")

    ready = true
    if ownedAlias then env.__fireEvent("PLAYER_REGEN_DISABLED") end
    env.__registerLSMFont("Late Ready", path)
    env.__flushTimers(0)
    assert(addon:RunUpdateStatsSafe())
    if ownedAlias then
        assert(test.currentRuntimeFontPath() ~= path, "catalogue recovery waits for combat exit")
        env.__fireEvent("PLAYER_REGEN_ENABLED")
        assert(addon:RunUpdateStatsSafe())
    end
    assert(test.currentRuntimeFontPath() == path, "a ready catalogue font recovers after its initial retry window")
    assert(test.fontRuntimeState().pendingSavedFont == nil
        and test.profileState().settings.font == savedPath, "recovery preserves the saved selection and clears pending state")
end
print(flavor .. " late catalogue font recovery regressions passed")

do
    local path = "Interface\\AddOns\\SharedMedia_MyMedia\\fonts\\SavedFontTimerFixture.ttf"
    local ready = false
    local function canApply(_, font) return font ~= path or ready end
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { font = path },
        lsmFonts = { { name = "Saved font timer fixture", path = path } },
        setFontResult = canApply,
        fontObjectSetFontResult = canApply,
    })
    local restoreTimer = rejectArm(env, 0.2)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local lateCallback = restoreTimer()
    assert(addon.sharedFonts.noticeInitialized and test.fontRuntimeState().pendingRetryScheduled,
        "rejecting a saved-font timer must not abort bootstrap")
    advanceTicker(env, 0.1)
    assert(test.fontRuntimeState().pendingRetryAttempt == 1)
    advanceTicker(env, 0.1)
    assert(test.fontRuntimeState().pendingRetryAttempt == 2,
        "the ticker consumes the rejected attempt and schedules the next retry")
    ready = true
    lateCallback()
    assert(test.currentRuntimeFontPath() ~= path, "a late duplicate cannot apply the font ahead of the next timer")
    env.__flushTimers(1)
    assert(test.currentRuntimeFontPath() == path and test.profileState().settings.font == path
        and not test.fontRuntimeState().pendingRetryScheduled,
        "the pending preference recovers with no saved selection changes")
end

do
    local ready = false
    local function canApply(_, path, size)
        return ready or size ~= 12 or not path:find("AntraktUISans.ttf", 1, true)
    end
    local env, addon = loadStatsPro("enUS", {
        sharedBaseline = true,
        lsmFonts = {},
        unitGUID = function() return "Player-1-COLD-NAME-RETRY" end,
        unitFullName = function() return "Охотник", "Сервер" end,
        getSpecialization = function() return 1 end,
        specID = 73,
        setFontResult = canApply,
        fontObjectSetFontResult = canApply,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    addon:OpenConfigMenu()
    local header = env.StatsProActiveProfileButton.statsProText
    local fallback, text = header:GetFont(), header:GetText()
    local baseline = addon.sharedFonts.baseline.path
    assert(fallback ~= baseline and addon:RunUpdateStatsSafe())
    env.__flushTimers(0)
    local restoreTimer = rejectArm(env, 0.2)
    assert(addon:RunUpdateStatsSafe(), "rejecting a name-font timer must not abort the HUD")
    local lateCallback = restoreTimer()
    ready = true
    advanceTicker(env, 0.1)
    assert(header:GetFont() == fallback)
    advanceTicker(env, 0.1)
    assert(addon:RunUpdateStatsSafe() and header:GetFont() == baseline and header:GetText() == text,
        "the rejected retry restores the original name with the bundled glyphs")
    lateCallback()
    assert(not addon.fontRuntime.catalogLocaleDirty, "a late duplicate cannot reopen reconciliation")
end

do
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = {},
        testWelcomeEnabled = true,
        unitGUID = function() return "Player-1-WELCOME-RETRY" end,
        getSpecialization = function() return 1 end,
        specID = 73,
    })
    local restoreTimer = rejectArm(env, 0.5)
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local lateCallback = restoreTimer()
    assert(addon.sharedFonts.noticeInitialized and not test.hudPresets.state().welcomeShown,
        "rejecting the welcome timer must not abort the next bootstrap step")
    advanceTicker(env, 0.25)
    assert(not test.hudPresets.state().welcomeShown)
    advanceTicker(env, 0.25)
    assert(test.hudPresets.state().welcomeShown, "the welcome remains deferred until the first safe attempt")
    env.StatsProQuickSetupWelcome:Hide()
    lateCallback()
    assert(not test.hudPresets.state().welcomeShown, "the retired welcome callback is harmless")
end
print(flavor .. " rejected font and welcome timers recover through the HUD ticker")

do
    local env, addon = loadStatsPro("enUS", {})
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    env.UnitGUID = nil
    local runtime = addon.fontRuntime
    local attempts = 0
    runtime.applyCommittedTextStyle = function()
        attempts = attempts + 1
        return attempts > 1
    end
    local restoreTimer = rejectArm(env, 0.25)
    local ok, restored = pcall(runtime.RestoreCommittedPreviewFont)
    assert(ok and restored == false, "a rejected font preview restore timer cannot escape")
    local lateCallback = restoreTimer()
    advanceTicker(env, 0.2)
    assert(attempts == 1, "the preview restore respects the retry delay")
    advanceTicker(env, 0.1)
    assert(attempts == 2 and runtime.previewRestoreToken == nil, "the HUD ticker restores the committed font")
    lateCallback()
    assert(attempts == 2, "a late timer callback cannot repeat a completed restore")
end
print(flavor .. " rejected font preview restore timer recovers through the HUD ticker")

do
    local env, addon = loadStatsPro("enUS", {})
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:OpenConfigMenu() ~= false)
    local picker = addon.settingsUI.fontPicker
    picker.Show(addon)
    local function countSettingsFrames()
        local count = 0
        for _, frame in ipairs(env.UISpecialFrames) do
            if frame == "StatsProConfigFrame" then count = count + 1 end
        end
        return count
    end
    local restoreTimer = rejectArm(env, 0)
    picker.Hide(addon)
    local lateCallback = restoreTimer()
    assert(env.StatsProConfigFrame:IsShown() and countSettingsFrames() == 0,
        "closing the picker during Escape must not synchronously register its parent")
    advanceTicker(env, 0)
    assert(countSettingsFrames() == 1, "a rejected timer still allows Escape to close Settings on the next frame")
    picker.Show(addon)
    lateCallback()
    assert(picker.frame:IsShown() and countSettingsFrames() == 0,
        "the retired callback does not claim Escape from a reopened picker")
    restoreTimer = rejectArm(env, 0)
    picker.Hide(addon)
    restoreTimer()
    picker.Show(addon)
    advanceTicker(env, 0)
    assert(countSettingsFrames() == 0, "a deferred restore cannot supersede a reopened child")
end
print(flavor .. " rejected Escape handoff timer recovery passed")

for _, mode in ipairs({ "preview", "locale", "combat", "combat-event" }) do
    local path = "Interface\\AddOns\\SharedMedia_MyMedia\\fonts\\DelayedLatinFixture.ttf"
    local ready, combat = false, false
    local function canApply(_, font) return font ~= path or ready end
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = { font = path },
        lsmFonts = { { name = "Delayed Latin Fixture", path = path } },
        setFontResult = canApply,
        fontObjectSetFontResult = canApply,
        inCombatLockdown = function() return combat end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:OpenConfigMenu() ~= false)
    local function selectLocale(locale)
        local dropdown = env.StatsProLanguageDropdown
        dropdown.dropdownInit()
        for _, entry in ipairs(dropdown.dropdownEntries) do
            if entry.value == locale then
                entry.func()
                return
            end
        end
        error("language choice is missing: " .. locale)
    end
    if mode == "preview" then
        assert(test.previewFontForSmoke("Fonts\\ARIALN.TTF"))
    elseif mode == "locale" then
        selectLocale("ruRU")
        env.StatsProLayoutEditorapply:GetScript("OnClick")(env.StatsProLayoutEditorapply)
        assert(test.profileState().root.account.forceLocale == "ruRU")
    else
        combat = mode == "combat"
        env.__fireEvent("PLAYER_REGEN_DISABLED")
    end
    local before = test.panelFontState()
    ready = true
    assert(env.__flushNextTimer(0.2))
    local after = test.panelFontState()
    assert(after.mainAppliedFont == before.mainAppliedFont and after.sideAppliedFont == before.sideAppliedFont,
        "saved font timer must not override " .. mode)
    assert(test.profileState().settings.font == path, "saved preference must survive " .. mode)
    if mode == "preview" then
        addon.settingsUI.fontPicker.CancelPreview(addon)
    elseif mode == "combat" or mode == "combat-event" then
        combat = false
        env.__fireEvent("PLAYER_REGEN_ENABLED")
    end
    assert(addon:RunUpdateStatsSafe())
    env.__flushTimers(0.2)
    assert((test.currentRuntimeFontPath() == path) == (mode ~= "locale"),
        "compatible saved font must recover after " .. mode)
    if mode == "locale" then
        selectLocale("enUS")
        assert(test.currentRuntimeFontPath() == path and test.profileState().settings.font == path,
            "returning to a supported locale restores the saved face")
    end
end
print(flavor .. " pending saved font ownership regressions passed")

local function archonTargetsFixture()
    return {
        schemaVersion = 6,
        snapshots = {
            mythicPlusCurrent = {
                capturedAt = "2026-11-11",
                specs = { MAGE = { frost = { targets = { haste = 1000, mastery = 1000 } } } },
            },
        },
    }
end

if not forever then
    local fixture = archonTargetsFixture()
    local targets = fixture.snapshots.mythicPlusCurrent.specs.MAGE.frost.targets
    targets.crit, targets.versatility = 800, 700
    local melee, ranged, spell = 18, 19, 25
    local ratings, protected = { 600, 1100, 1000, 801, [10] = 750, [11] = 900 }, {}
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProArchonTargets = fixture,
        statsProDB = { showOffensive = true, showCrit = true, showHaste = true,
            showMastery = false, showVersatility = false, showRating = true, showPercentage = true },
        getCritChance = function() return melee end,
        getRangedCritChance = function() return ranged end,
        getSpellCritChance = function(school)
            if rawequal(spell, protected) then return spell end
            return school == 4 and spell or spell + 10
        end,
        getCombatRating = function(cr)
            if rawequal(cr, protected) or cr == nil then return 777 end
            return ratings[cr]
        end,
        getCombatRatingBonusForCombatRatingValue = function(cr, value)
            return value / (cr == 11 and 50 or 100)
        end,
        issecretvalue = function(value) return rawequal(value, protected) end,
        setFormattedText = function() return "32.0%" end,
    })
    env.CR_CRIT_RANGED, env.CR_CRIT_SPELL = 10, 11
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function crit()
        local block = test.buildRenderBlocks()[2]
        return block.targetRows[1], plain(block.ratings[1]), plain(block.values[1])
    end
    local function verify(index, pct)
        local meta, rating, percent = crit()
        local expected = ratings[index]
        assert(rating == expected .. " |" and percent == pct .. ".0%", "Crit must pair the winning chance with its rating")
        assert(meta.current == expected and meta.ratingCR == index and meta.delta == expected - 800,
            "Archon must compare the displayed Crit rating")
        local current
        local example
        addon.settingsDesign.AddRetailStatDetails("showCrit", function(label, value)
            if label == "Current:" then current = value end
            if label == "With +100 rating" then example = value end
        end)
        assert(example == string.format("~%.2f%%", pct + (index == 11 and 2 or 1)), "example keeps the winning rating curve")
        assert(current == expected .. " | " .. pct .. ".00%", "Settings must use the same source")
        return meta
    end
    local function tooltip(meta)
        assert(addon.archonTargets.ShowTooltip(env.UIParent, meta))
        local rows = {}
        for _, line in ipairs(test.getArchonTooltip().lines) do rows[line.left] = plain(line.right or "") end
        return rows
    end
    local meta = verify(11, 25)
    assert(tooltip(meta)["Difference:"] == "+100 (~+2.0%)", "spell rating projection uses spell conversion")
    env.IsShiftKeyDown = function() return true end
    assert(tooltip(meta).Crit == "900  /  800   (+100)")
    addon:PrintDebugLiveStats()
    addon:PrintDebugRatingConversion()
    local log = table.concat(env.__prints, "\n")
    assert(log:find("best=25.00 melee=18.00 ranged=19.00 rating=900", 1, true))
    assert(log:find("debug rating crit: rating=900", 1, true))
    spell = protected
    local proxy, rating, percent = crit()
    assert(proxy.currentPctIsProxy and rating == "900 |" and percent == "32.0%",
        "a restricted update keeps the most recent clean channel")
    spell, ranged = 15, 20
    ratings[10] = 900
    assert(not tooltip(meta).Crit, "a different winning source invalidates the expanded comparison even at equal ratings")
    ratings[10] = nil
    local missing, cell = crit()
    assert(cell == "? |" and missing.comparisonState == "targetOnly", "no stale spell rating on a ranged win")
    ratings[10] = 750
    verify(10, 20)
    melee = 20
    verify(10, 20)
    spell = 20
    verify(11, 20)
    melee = 21
    verify(env.CR_CRIT_MELEE, 21)
    local settings = test.profileState().settings
    settings.showCrit = false
    test.cacheSettings()
    ranged = 28
    assert(tooltip(test.buildRenderBlocks()[2].targetRows[1]).Crit == "750  /  800   (-50)",
        "Shift gets the current winning channel even with Crit hidden")
    settings.showCrit, settings.showRating = true, false
    test.cacheSettings()
    assert(crit().current == 750, "tooltip-only rating reads follow the same channel")
    env.CR_CRIT_RANGED = protected
    assert(crit().current == 600, "a protected index must never be passed through as a key")
    env.CR_CRIT_RANGED = nil
    assert(crit().current == 600, "clients without distinct rating indices keep the common index")
    local meleeIndex = env.CR_CRIT_MELEE
    env.CR_CRIT_MELEE = protected
    assert(crit().comparisonState == "targetOnly", "a restricted fallback index cannot drive a rating lookup")
    env.CR_CRIT_MELEE = nil
    assert(crit().comparisonState == "targetOnly", "a missing fallback index cannot reuse an old rating")
    assert(not tooltip(test.buildRenderBlocks()[2].targetRows[2]).Crit, "Shift needs a complete current rating set")
    addon:PrintDebugLiveStats()
    addon:PrintDebugRatingConversion()
    assert(not table.concat(env.__prints, "\n"):find("rating=777", 1, true), "debug must skip unavailable rating indices")
    env.CR_CRIT_MELEE, env.CR_CRIT_RANGED = meleeIndex, 10
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(addon.critRuntime.HasUnsettledSpecIdentity())
    spell = 29
    addon:PrintDebugLiveStats()
    assert(table.concat(env.__prints, "\n"):find("best=29.00 melee=21.00 ranged=28.00 rating=900", 1, true),
        "a clean interim chance and rating must agree before the specialization settles")
    assert(addon.critRuntime.selectedSource == "ranged", "the interim winner must not become the next proxy")
    print("Retail Crit rating source regressions passed")
end

if not forever then
    local fixture = archonTargetsFixture()
    fixture.snapshots.mythicPlusCurrent.specs.MAGE.frost.targets.crit = 1000
    local phase, protected = "clean", {}
    local function crit()
        if phase ~= "no-total" and phase ~= "no-data" then return 30 end
    end
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProArchonTargets = fixture,
        statsProDB = { showOffensive = true, showCrit = true, showHaste = false,
            showMastery = false, showVersatility = false, matchValueColorToStat = false },
        getCritChance = crit, getRangedCritChance = crit, getSpellCritChance = crit,
        getCombatRating = function()
            if phase ~= "no-data" then return phase == "live" and protected or 800 end
        end,
        issecretvalue = function(value) return rawequal(value, protected) end,
        setFormattedText = function() return "800" end,
        getCombatRatingBonusForCombatRatingValue = function(_, rating)
            if rating == 800 then
                if phase == "missing" then return nil end
                if phase == "restricted" then return protected end
                if phase == "failed" then error("conversion unavailable") end
            end
            return rating / 100
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    for _, mode in ipairs({ "clean", "missing", "restricted", "failed", "live", "no-total", "no-data", "clean" }) do
        phase = mode
        local block = test.buildRenderBlocks()[2]
        local meta = block.targetRows[1]
        assert(addon.archonTargets.ShowTooltip(env.UIParent, meta))
        local rows = {}
        for _, row in ipairs(test.getArchonTooltip().lines) do rows[row.left] = row.right end
        local noTotal = mode == "no-total" or mode == "no-data"
        assert(plain(block.values[1]) == "30.0%", mode .. ": retain the last total on the HUD")
        assert(rows["Current:"] == (noTotal and "800" or "800 (~30.0%)"),
            mode .. ": a rating bonus alone cannot stand in for total Crit")
        local reference = mode == "clean" and "1000 (~32.0%)" or "1000"
        assert(rows["Reference:"] == reference, mode .. ": rating alone does not give total Crit")
        local delta = mode == "clean" and "-200 (~-2.0%)" or "-200"
        if mode == "live" then delta = nil end
        assert(rows["Difference:"] == delta, mode .. ": only compare known quantities")
    end
    print("Retail Crit comparison with partial rating conversion passed")
end

if not forever then
    local phase = "clean"
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProArchonTargets = archonTargetsFixture(),
        statsProDB = {
            showOffensive = true, showCrit = false, showHaste = true,
            showMastery = false, showVersatility = false, matchValueColorToStat = false,
        },
        getCombatRating = function()
            if phase == "liveOnly" then return -21 end
            if phase ~= "targetOnly" then return 2000 end
        end,
        getHaste = function()
            if phase == "liveOnly" or phase == "secretPercent" then return -22 end
            return 56
        end,
        issecretvalue = function(value) return value == -21 or value == -22 end,
        getCombatRatingBonusForCombatRatingValue = function(_, rating)
            assert(rating >= 0, "protected rating must never reach conversion")
            return rating == 2000 and 20 or 10
        end,
        setFormattedText = function(_, _, value)
            assert(value == -21 or value == -22, "expected protected Haste value")
            return value == -21 and "2000" or "56.0%"
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function tooltipRows()
        local meta = test.buildRenderBlocks()[2].targetRows[1]
        assert(addon.archonTargets.ShowTooltip(env.UIParent, meta))
        local rows = {}
        for _, row in ipairs(test.getArchonTooltip().lines) do rows[row.left] = row.right end
        return rows, meta.target, meta.comparisonState
    end
    local rows, target = tooltipRows()
    assert(rows["Reference:"] == target .. " (~43.0%)", "Haste target retains the current 30% multiplier")
    assert(rows["Current:"] == "2000 (~56.0%)" and rows["Difference:"]:find("(~+13.0%)", 1, true),
        "Haste gap compares the two projected totals")

    phase = "liveOnly"
    local liveRows, _, liveState = tooltipRows()
    assert(liveState == "liveOnly" and liveRows["Reference:"] == tostring(target)
        and liveRows["Current:"] == "2000 (~56.0%)" and not liveRows["Difference:"],
        "a protected live total cannot be paired with a rating-only percentage")

    phase = "secretPercent"
    local secretRows = tooltipRows()
    assert(secretRows["Reference:"] == tostring(target) and secretRows["Current:"] == "2000 (~56.0%)"
        and not secretRows["Difference:"]:find("%", 1, true), "a restricted total cannot drive projected percentages")

    addon.archonTargets.InvalidateComparisonCache()
    phase = "targetOnly"
    local targetRows, _, targetState = tooltipRows()
    assert(targetState == "targetOnly" and targetRows["Reference:"] == tostring(target)
        and not targetRows["Current:"], "without a clean baseline, show the reference rating alone")
    print("Retail Archon Haste projection regressions passed")
end

-- A new character can choose their first specialization before its index is
-- available. The shared fallback stays editable only while the player has none.
local function checkFirstSpec(signal)
    local ready, failure = false, nil
    local env, addon, test = loadStatsPro("enUS", {
        unitGUID = function() return "Player-1-FIRST-SPEC" end,
        getSpecialization = function()
            if failure == "index" then error("not ready") end
            if failure == "restricted" then return -9 end
            if ready then return 2 end
        end,
        getSpecializationInfo = function()
            if failure == "missing" then return nil end
            if failure == "ID" then return -9 end
            return 63, "Fire", nil, nil, "DAMAGER", 4
        end,
        issecretvalue = function(value) return value == -9 end,
        unitClassToken = "MAGE", statsProDB = { isVisible = true, showHaste = true },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    env.__flushTimers(2)
    if signal then
        env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        env.__flushTimers(2)
    end
    local fallback = env.StatsProDB.profiles.p1.settings
    env.SlashCmdList.STATSPRO("hide")
    assert(not fallback.isVisible)
    env.SlashCmdList.STATSPRO("show")
    ready = true
    for _, problem in ipairs(signal and { "index", "restricted", "missing", "ID" } or {}) do
        failure = problem
        env.SlashCmdList.STATSPRO("hide")
        assert(env.StatsProDB.profiles.p1.settings.isVisible, "unconfirmed " .. problem .. " cannot change the fallback")
    end
    failure = nil
    for _ = 1, 4 do
        assert(addon:RunUpdateStatsSafe())
        env.__flushTimers(1)
    end
    env.SlashCmdList.STATSPRO("hide")
    assert(test.profileState().profileID ~= "p1" and addon.profileRuntime.activeSpecID == 63
        and env.StatsProDB.profiles.p1.settings.isVisible and not test.profileState().settings.isVisible,
        "the first real spec must own edits after a delayed index")
end

if not forever then
    checkFirstSpec(false)
    checkFirstSpec(true)
end

if not forever then
    -- PLAYER_SPECIALIZATION_CHANGED can arrive before both the zero-delay
    -- lookup and the first confirmation would see a different spec.
    local spec, failure, reads = 62, nil, 0
    local ratingReady = true
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE",
        unitGUID = function() if failure ~= "guid" then return "Player-1-SPEC-LAG" end end,
        inCombatLockdown = function() if failure ~= "lockdown" then return false end end,
        getSpecialization = function()
            if failure == "no-index" then return nil end
            return spec - 61
        end,
        getSpecializationInfo = function(index)
            reads = reads + 1
            if failure == "error" then error("temporarily unavailable") end
            if failure == "nil" then return nil end
            if failure == "restricted" then return -8 end
            return index + 61, "Mage", nil, nil, "DAMAGER", 4
        end,
        issecretvalue = function(value) return value == -8 end,
        getHaste = function() if ratingReady then return spec == 62 and 33 or 12 end end,
        getCombatRating = function() if ratingReady then return 800 end end,
        statsProDB = { isVisible = true, showHaste = true, showOffensive = true,
            showCrit = false, showMastery = false, showVersatility = false },
        statsProArchonTargets = {
            schemaVersion = 6, snapshots = { mythicPlusCurrent = {
                capturedAt = "2026-11-11", specs = { MAGE = {
                    arcane = { targets = { haste = 1000 } },
                    fire = { targets = { haste = 2000 } },
                } },
            } },
        },
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local ticker
    for _, frame in ipairs(env.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then ticker = frame; break end
    end
    local function step(elapsed)
        ticker.scripts.OnUpdate(ticker, elapsed)
        env.__flushTimers(elapsed)
    end
    local function signal()
        env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
        env.__flushTimers(0)
        step(.12)
    end
    local first = test.profileState().profileID
    spec = 63
    signal()
    local second = test.profileState().profileID
    assert(first ~= second)
    spec = 62
    signal()
    signal()
    for _ = 1, 8 do
        env.__fireEvent("COMBAT_RATING_UPDATE")
        step(.01)
    end
    spec = 63
    step(.5)
    assert(test.profileState().profileID == second and addon.critRuntime.specID == 63,
        "an apparently unchanged ID must settle on the actual specialization")
    spec = 62
    signal()
    signal()
    for _ = 1, 6 do step(.5) end
    local arcane = test.buildRenderBlocks()[2]
    assert(arcane.targetRows[1].target == 1000 and arcane.values[1]:find("33.0%", 1, true))
    for _, problem in ipairs({ "nil", "error", "restricted" }) do
        failure = problem
        step(.5)
        assert(test.profileState().profileID == first and not addon.critRuntime.HasUnsettledSpecIdentity(),
            "one bad reading after confirmation cannot invalidate the active specialization")
    end
    failure, spec, ratingReady = nil, 63, false
    step(.5)
    assert(test.profileState().profileID == second and addon.critRuntime.specID == 63
        and #test.buildRenderBlocks()[2].labels == 0,
        "a late change must not combine the new target with the previous haste")
    ratingReady = true
    step(.5)
    local fire = test.buildRenderBlocks()[2]
    assert(fire.targetRows[1].target == 2000 and fire.values[1]:find("12.0%", 1, true))

    -- The zero-delay profile read can still contradict the HUD, or be
    -- unavailable until all scheduled attempts have been spent.
    local profiles = env.StatsProDB.profiles
    for _, problem in ipairs({ "bounce", "no-index", "error", "restricted", "guid", "lockdown", "entry" }) do
        spec = 62
        signal()
        signal()
        for _ = 1, 6 do step(.5) end
        spec = 63
        ticker.scripts.OnUpdate(ticker, .5)
        if problem == "bounce" then spec = 62 else failure = problem end
        if problem == "entry" then env.__fireEvent("PLAYER_REGEN_DISABLED") end
        env.__flushTimers(3)
        for _ = 1, 5 do step(1) end
        if problem == "entry" then
            assert(test.profileState().profileID == first, "combat event precedes the API")
            env.__fireEvent("PLAYER_REGEN_ENABLED")
        end
        failure, spec = nil, 63
        for _ = 1, 4 do step(.5) end
        assert(test.profileState().profileID == second and not addon.profileRuntime.pendingResolution,
            "a temporary " .. problem .. " cannot strand a visible HUD on the old profile")
        env.SlashCmdList.STATSPRO("hide")
        assert(profiles.p1.settings.isVisible and profiles[first].settings.isVisible
            and not profiles[second].settings.isVisible, "wrong owner after " .. problem)
        env.SlashCmdList.STATSPRO("show")
    end
    local current = test.profileState().settings
    current.showHaste, current.showMainStat = false, false
    test.cacheSettings()
    signal()
    for _ = 1, 5 do step(.5) end
    for _, problem in ipairs({ "ok", "error" }) do
        failure = problem
        local before = reads
        for _ = 1, 80 do
            env.__fireEvent("COMBAT_RATING_UPDATE")
            step(.01)
        end
        assert(reads - before <= 2, "forced redraws cannot poll for an unused Archon reference")
        assert(not addon.critRuntime.HasUnsettledSpecIdentity(), "a missed check must preserve other HUD readings")
    end
    failure = nil
    current.showHaste = true
    test.cacheSettings()
    env.SlashCmdList.STATSPRO("hide")
    assert(profiles[first].settings.isVisible and not profiles[second].settings.isVisible)
    signal()
    for _ = 1, 10 do step(.5) end
    local settled = reads
    for _ = 1, 5 do step(.5) end
    assert(reads == settled, "the settled hidden HUD must stop querying specialization")
    spec = 62
    for _, problem in ipairs({ "nil", "error", "restricted", "changed" }) do
        failure = problem
        env.SlashCmdList.STATSPRO("show")
        assert(not profiles[second].settings.isVisible, "write during " .. problem .. " spec lookup")
    end
    failure = nil
    step(.5)
    assert(test.profileState().profileID == first and addon.critRuntime.specID == 62,
        "a hidden HUD must also switch to the new profile")
    for _, problem in ipairs({ "no-index", "error" }) do
        failure = problem
        signal()
        env.__flushTimers(1)
        if problem == "error" then
            assert(addon.profileRuntime.contextRetryCount == 3 and not addon.profileRuntime.contextRetryToken,
                "exercise recovery after the last scheduled retry")
        else
            assert(test.profileState().profileID ~= first, "confirm the temporary no-spec fallback")
        end
        failure = nil
        for _ = 1, 6 do step(.5) end
        assert(test.profileState().profileID == first and not addon.profileRuntime.pendingResolution
            and not addon.profileRuntime.BlocksUserWrites(), "restore original spec after " .. problem)
    end
    env.SlashCmdList.STATSPRO("hide")
    failure = "error"
    signal()
    env.__flushTimers(1)
    for _ = 1, 10 do step(.5) end
    settled = reads
    for _ = 1, 5 do step(.5) end
    assert(reads == settled, "a hidden HUD cannot poll an unavailable specialization indefinitely")
    failure = nil
    env.SlashCmdList.STATSPRO("show")
    step(.5)
    assert(not addon.profileRuntime.pendingResolution and not addon.profileRuntime.BlocksUserWrites(),
        "a manual action must wake the lookup after the client recovers")
    env.SlashCmdList.STATSPRO("show")
    assert(test.profileState().settings.isVisible)
end

if not forever then
    local spec = 62
    local specReady = true
    local restricted = false
    local ratingReady = true
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1,
        unitGUID = function() return "Player-1-RETAIL-SPEC-CACHE" end,
        getSpecializationInfo = function()
            if specReady then return spec, "Mage", nil, nil, "DAMAGER", 4 end
        end,
        statsProDB = {
            showOffensive = true, showCrit = true, showHaste = false,
            showMastery = false, showVersatility = true, hideZeroOffensive = true,
        },
        getCritChance = function() return restricted and -9 or spec == 62 and 25 or 9 end,
        getRangedCritChance = function() return restricted and -8 or 8 end,
        getSpellCritChance = function() return restricted and -31 or spec == 62 and 12 or 31 end,
        getCombatRating = function() if ratingReady then return spec == 62 and 750 or 300 end end,
        getCombatRatingBonus = function() return restricted and -3 or spec == 62 and 10 or 3 end,
        getVersatilityBonus = function() return restricted and -8 or spec == 62 and 2 or 8 end,
        issecretvalue = function(value) return value == -9 or value == -8 or value == -31 or value == -3 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(test.profileOps.enableAccountWide(test.profileState().profileID))
    assert(addon:RunUpdateStatsSafe() and test.versatilityState().total == 12)
    local value, state = addon.GetBestCritChance()
    assert(value == 25 and state == "exact")
    restricted = true
    ratingReady = false

    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "pet")
    assert(addon:RunUpdateStatsSafe() and test.versatilityState().total == 12,
        "pet events do not evict a player's confirmed caches")
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(addon:RunUpdateStatsSafe() and test.versatilityState().rating == 750,
        "a same-spec player event preserves the last complete read")
    local ticker
    for _, frame in ipairs(env.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then
            ticker = frame
            break
        end
    end
    assert(ticker, "expected the normal HUD OnUpdate ticker")
    env.__flushTimers(0)
    ticker.scripts.OnUpdate(ticker, 0.11)
    value, state = addon.GetBestCritChance()
    assert(value == -9 and state == "liveProxy", "a late same-spec confirmation resumes the old fallback")

    specReady = false
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == nil and state == "restricted" and #test.buildRenderBlocks()[2].labels == 0,
        "an unsettled player spec cannot display the prior Crit or Versatility fallback")
    assert(test.versatilityState().total == 12, "an unsettled identity keeps the former cache intact")

    spec = 63
    restricted = false
    ratingReady = true
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == 31 and state == "exact" and test.versatilityState().rating == 750
        and test.versatilityState().total == 12, "clean interim samples display without changing the former cache")

    spec = 62
    restricted = true
    ratingReady = false
    specReady = true
    env.__flushTimers(0)
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == nil and state == "restricted",
        "a former ID after an unreadable event sample must wait for confirmation")
    ticker.scripts.OnUpdate(ticker, 0.11)
    value, state = addon.GetBestCritChance()
    assert(value == -9 and state == "liveProxy" and #test.buildRenderBlocks()[2].labels == 2,
        "if the previous spec is confirmed, its Crit and Versatility caches resume")

    spec = 63
    specReady = false
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(addon:RunUpdateStatsSafe())
    assert(test.versatilityState().total == 12, "transient missing identity does not become a spec change")
    specReady = true
    env.__flushTimers(0)
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    local vers = test.versatilityState()
    assert(value == nil and state == "restricted", "new spec cannot borrow the former Crit proxy")
    assert(vers.total == nil and vers.rating == nil and vers.percentVisible == nil,
        "new spec cannot borrow Versatility total, rating, or Hide Zero decision")
    assert(#test.buildRenderBlocks()[2].labels == 0, "restricted rows with no new-spec visibility do not use old decisions")

    restricted = false
    ratingReady = true
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == 31 and state == "exact" and test.versatilityState().total == 11,
        "new spec resumes normal clean readings")
    spec = 62
    restricted = true
    ratingReady = false
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == nil and state == "restricted" and test.versatilityState().total == nil,
        "returning to a previous spec does not resurrect its old sample")

    env.__flushTimers(0)
    restricted = false
    ratingReady = true
    assert(addon:RunUpdateStatsSafe() and test.versatilityState().total == 12)
    -- The event can precede the specialization API's update. An immediate
    -- read still reports the old clean ID, while deferred profile resolution
    -- sees the new ID once the client state settles.
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    spec = 63
    restricted = true
    ratingReady = false
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == nil and state == "restricted" and #test.buildRenderBlocks()[2].labels == 0,
        "a same-ID event sample cannot authorize old fallbacks before the deferred check")
    env.__flushTimers(0)
    assert(test.profileRuntimeState().activeSpecID == 63 and addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == nil and state == "restricted" and test.versatilityState().total == nil,
        "the deferred read clears old fallback samples when the client publishes a new ID")

    restricted = false
    ratingReady = true
    assert(addon:RunUpdateStatsSafe() and test.versatilityState().total == 11)
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(env.__flushTimers(0) == 1, "the event uses the existing zero-delay profile timer only")
    assert(test.profileRuntimeState().activeSpecID == 63, "profile resolution can still observe the old ID")
    ticker.scripts.OnUpdate(ticker, 0.05)
    spec = 62
    restricted = true
    ratingReady = false
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == nil and state == "restricted", "the old fallback is held while the late confirmation is pending")
    ticker.scripts.OnUpdate(ticker, 0.06)
    assert(addon:RunUpdateStatsSafe())
    value, state = addon.GetBestCritChance()
    assert(value == nil and state == "restricted" and test.versatilityState().total == nil,
        "a spec change after the zero-delay queue still invalidates the old stat caches")
    env.__flushTimers(0)
    assert(test.profileRuntimeState().activeSpecID == 62,
        "the same late confirmation refreshes the active profile context")

    restricted, ratingReady = false, true
    assert(addon:RunUpdateStatsSafe() and test.versatilityState().total == 12)
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    env.__flushTimers(0)
    specReady = false
    ticker.scripts.OnUpdate(ticker, 0.11)
    assert(test.profileRuntimeState().activeSpecID == 62)
    spec, specReady, restricted, ratingReady = 63, true, true, false
    assert(addon:RunUpdateStatsSafe())
    env.__flushTimers(0)
    assert(test.profileRuntimeState().activeSpecID == 63 and test.versatilityState().total == nil,
        "a render that first sees the new ID updates the profile after an unreadable recheck")

    specReady = false
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    env.__flushTimers(1)
    local exhausted = test.profileRuntimeState()
    assert(exhausted.pendingResolution and exhausted.contextRetryCount == 3
        and not exhausted.contextRetryScheduled, "the unreadable context exhausts its bounded retries")
    spec, specReady = 62, true
    ticker.scripts.OnUpdate(ticker, 0.11)
    env.__flushTimers(0)
    assert(test.profileRuntimeState().activeSpecID == 62 and not test.profileRuntimeState().pendingResolution,
        "a newly readable identity resumes exhausted profile resolution")
    print("Retail spec-scoped restricted stat recovery regressions passed")
end

if not forever then
    for _, case in ipairs({
        { "enUS", "full", 1, "Melee Crit:", "19.0%" },
        { "ruRU", "full", 2, "Крит дальнего боя:", "19.0%" },
        { "enUS", "full", 3, "Spell Crit:", "19.0%" },
        { "enUS", "short", 3, "C:", "19.0%" },
        { "enUS", "hidden", 3, "", "19.0%" },
    }) do
        local restricted, livePercent = false, 19
        local function crit(index)
            return restricted and -71 or (case[3] == index and 31 or 9)
        end
        local env, addon, test = loadStatsPro(case[1], {
            unitClassToken = "MAGE", specIndex = 1, specID = 64,
            statsProDB = {
                labelStyle = case[2], showOffensive = true, showCrit = true, showHaste = false,
                showMastery = false, showVersatility = false, showRating = true,
                showPercentage = true, hideZeroOffensive = true,
                showMainStat = false, showStamina = false, showDefensive = false,
                showTertiary = false, showDurability = false, showRepairCost = false, showItemLevel = false,
            },
            getCritChance = function() return crit(1) end,
            getRangedCritChance = function() return crit(2) end,
            getSpellCritChance = function() return crit(3) end,
            getCombatRating = function() return 420 end,
            issecretvalue = function(value) return value == -71 end,
            setFormattedText = function(_, _, value)
                assert(value == -71)
                return string.format("%.1f%%", livePercent)
            end,
        })
        env.__fireEvent("PLAYER_ENTERING_WORLD")
        local clean = test.buildRenderBlocks()[2]
        assert(#clean.labels == 1 and clean.values[1]:find("31.0%", 1, true))
        local cleanGeometry = test.panelVisualState()
        restricted = true
        for _, probe in ipairs({ { 19, case[5] }, { 33, case[5]:gsub("19", "33") } }) do
            livePercent = probe[1]
            assert(addon:RunUpdateStatsSafe())
            local geometry = test.panelVisualState()
            local current = test.buildRenderBlocks()[2]
            local label = current.labels[1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            assert(#current.labels == 1 and label == case[4], "the same Crit row exposes the active source")
            assert(current.ratings[1] == clean.ratings[1] and plain(current.values[1]) == probe[2],
                "the sourced percentage stays live and in its own column")
            assert(geometry.mainFrameHeight == cleanGeometry.mainFrameHeight
                and geometry.mainLastLineH == cleanGeometry.mainLastLineH
                and geometry.mainValuePoints[1][5] == cleanGeometry.mainValuePoints[1][5],
                "source notation does not move the value vertically or allocate a row")
            if case[2] == "hidden" then
                assert(geometry.mainRenderedLabelW == 0, "hidden labels allocate no width for the Crit source")
            end
        end
        if case[3] == 1 then
            env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
            local swapped = test.buildRenderBlocks()[2]
            assert(swapped.labels[1]:find("Crit:", 1, true)
                and not swapped.labels[1]:find("Melee Crit:", 1, true)
                and not swapped.values[1]:find("33.0%", 1, true),
                "an equipment change retires the previous winning Crit source")
        end
    end
    print("Retail localized Crit source rendering regressions passed")
end

if not forever then
    local spec, combat = 64, false
    local haste, mastery = 18.5, 24.8
    local rating = 300
    local protectedHaste, protectedMastery = {}, {}
    local hasteText, masteryText = "23.0%", "30.0%"
    local formatterReady = true
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1,
        getSpecializationInfo = function() return spec, "Mage", nil, nil, "DAMAGER", 4 end,
        statsProArchonTargets = archonTargetsFixture(),
        getHaste = function() return haste end,
        getMasteryEffect = function() return mastery, 1 end,
        getCombatRating = function() return rating end,
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return value == protectedHaste or value == protectedMastery end,
        setFormattedText = function(_, _, value)
            assert(formatterReady, "native formatter unavailable")
            assert(value == protectedHaste or value == protectedMastery)
            return value == protectedHaste and hasteText or masteryText
        end,
        roundToNearestString = function() error("rounding formatter unavailable") end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(test.profileOps.enableAccountWide(test.profileState().profileID))
    local settings = test.profileState().settings
    settings.showOffensive, settings.showHaste, settings.showMastery = true, true, true
    settings.showCrit, settings.showVersatility = false, false
    settings.showPercentage, settings.showRating, settings.hideZeroOffensive = true, false, false
    test.cacheSettings()
    local function assertPercentages(expectedHaste, expectedMastery, phase)
        assert(addon:RunUpdateStatsSafe(), phase)
        local block = test.buildRenderBlocks()[2]
        assert(#block.labels == 2, phase .. ": both rows must be visible")
        assert(plain(block.ratings[1] .. block.values[1]) == expectedHaste, phase .. ": Haste")
        assert(plain(block.ratings[2] .. block.values[2]) == expectedMastery, phase .. ": Mastery")
        return block
    end
    assertPercentages("18.5%", "24.8%", "clean seed")
    combat, haste, mastery = true, nil, nil
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    local fallback = assertPercentages("18.5%", "24.8%", "unavailable in combat")
    assert(fallback.targetRows[2] and fallback.targetRows[2].currentPct == nil,
        "the display fallback is not a live Mastery sample for Archon")
    settings.showRating, settings.hideZeroOffensive = true, true
    test.cacheSettings()
    assertPercentages("300 |18.5%", "300 |24.8%", "dual columns and Hide Zero")
    rating = nil
    assertPercentages("300 |18.5%", "300 |24.8%", "dual columns retain only readable rating snapshots")
    rating = 320
    assertPercentages("320 |18.5%", "320 |24.8%", "live ratings take priority")
    settings.showRating = false
    test.cacheSettings()
    haste, mastery = protectedHaste, protectedMastery
    assertPercentages("23.0%", "30.0%", "protected live values")
    hasteText, masteryText = "41.0%", "33.0%"
    assertPercentages("41.0%", "33.0%", "consecutive protected live values")
    formatterReady = false
    assertPercentages("18.5%", "24.8%", "both formatters failed")
    combat, haste, mastery = false, nil, nil
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assertPercentages("18.5%", "24.8%", "unavailable just after combat")
    haste, mastery = 20, 26
    assertPercentages("20.0%", "26.0%", "clean recovery")
    haste, mastery = 0, 0
    assert(#test.buildRenderBlocks()[2].labels == 0, "readable zeros respect Hide Zero")
    haste, mastery = nil, nil
    assert(#test.buildRenderBlocks()[2].labels == 0, "retained zeros respect Hide Zero")
    settings.hideZeroOffensive = false
    test.cacheSettings()
    assertPercentages("0.0%", "0.0%", "retained zeros are visible when requested")
    haste, mastery = 21, 34
    assertPercentages("21.0%", "34.0%", "seed before spec change")
    spec, haste, mastery = nil, nil, nil
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(#test.buildRenderBlocks()[2].labels == 0, "unresolved spec cannot borrow old percentages")
    spec = 63
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(#test.buildRenderBlocks()[2].labels == 0, "confirmed new spec cannot borrow old percentages")
    haste, mastery = 13, 17
    assertPercentages("13.0%", "17.0%", "new spec seeds its own fallback")
    haste, mastery = nil, nil
    assertPercentages("13.0%", "17.0%", "new spec fallback")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16)
    assert(#test.buildRenderBlocks()[2].labels == 0, "new equipment invalidates prior percentages")
    haste, mastery = 15, 19
    assertPercentages("15.0%", "19.0%", "seed before effective level change")
    haste, mastery = nil, nil
    env.__fireEvent("PLAYER_LEVEL_CHANGED", 80, 79)
    assert(#test.buildRenderBlocks()[2].labels == 0, "a changed level invalidates prior percentages")
    print("Retail Haste and Mastery display fallback regressions passed")
end

if not forever then
    local spec, combat, formatterReady = 64, false, true
    local pct, rating = {}, {}
    local livePercent, liveRating = "22.5%", "500"
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1,
        getSpecializationInfo = function() return spec, "Mage", nil, nil, "DAMAGER", 4 end,
        getCombatRatingBonus = function() return combat and pct or 10 end,
        getVersatilityBonus = function() return 0 end,
        getCombatRating = function() return combat and rating or 377 end,
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return value == pct or value == rating end,
        setFormattedText = function(_, _, value)
            assert(formatterReady)
            return value == pct and livePercent or liveRating
        end,
        roundToNearestString = function() error("native rounding unavailable") end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(test.profileOps.enableAccountWide(test.profileState().profileID))
    local settings = test.profileState().settings
    settings.showOffensive, settings.showVersatility = true, true
    settings.showCrit, settings.showHaste, settings.showMastery = false, false, false
    settings.showRating, settings.showPercentage, settings.hideZeroOffensive = true, true, true
    test.cacheSettings()
    local function expect(ratingText, percentText, phase)
        assert(addon:RunUpdateStatsSafe(), phase)
        local block = test.buildRenderBlocks()[2]
        assert(#block.labels == 1 and plain(block.ratings[1]) == ratingText
            and plain(block.values[1]) == percentText, phase)
    end
    expect("377 |", "10.0%", "clean Versatility seeds both columns")
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    expect("500 |", "22.5%", "protected Versatility displays live")
    livePercent, liveRating = "29.0%", "640"
    expect("640 |", "29.0%", "consecutive protected Versatility renders live")
    formatterReady = false
    expect("377 |", "10.0%", "failed native formatters preserve both clean columns")
    assert(test.versatilityState().rating == 377 and test.versatilityState().total == 10)
    settings.showRating = false
    test.cacheSettings()
    expect("10.0%", "", "percentage-only formatter failure preserves the clean total")
    spec = 63
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(#test.buildRenderBlocks()[2].labels == 0, "the new spec never uses the previous spec's fallback")
    combat = false
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    expect("10.0%", "", "Versatility recovers on the next clean reading")
    print("Retail Versatility protected formatter fallback regressions passed")
end

if not forever then
    local bonus, flat = 5, 4
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        getCombatRatingBonus = function() return bonus end,
        getVersatilityBonus = function() return flat end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    settings.showOffensive, settings.showVersatility = true, true
    settings.showCrit, settings.showHaste, settings.showMastery = false, false, false
    settings.showRating, settings.showPercentage, settings.hideZeroOffensive = false, true, true
    test.cacheSettings()
    local function expect(total, text, phase)
        assert(addon:RunUpdateStatsSafe(), phase)
        local block = test.buildRenderBlocks()[2]
        assert(test.versatilityState().total == total and #block.labels == 1
            and plain(block.ratings[1]) == text, phase)
    end
    expect(9, "9.0%", "a clean total seeds percentage-only Versatility")
    for _, component in ipairs({ 1e308, -1e308 }) do
        bonus, flat = component, component
        expect(9, "9.0%", "finite components with an overflowing sum preserve the last clean total")
        bonus, flat = nil, nil
        expect(9, "9.0%", "a later missing sample still sees the clean total")
    end
    bonus, flat = 7, 5
    expect(12, "12.0%", "Versatility recovers after overflow")
    print("Retail Versatility finite total regressions passed")
end

if not forever then
    local melee, ranged, spell = 15, 12, 17
    local restricted, formatterReady = {}, true
    local live = "22.5%"
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        getCritChance = function() return melee end,
        getRangedCritChance = function() return ranged end,
        getSpellCritChance = function() return spell end,
        issecretvalue = function(value) return value == restricted end,
        setFormattedText = function(_, _, value)
            assert(formatterReady and value == restricted)
            return live
        end,
        roundToNearestString = function() error("native rounding unavailable") end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    settings.showOffensive, settings.showCrit = true, true
    settings.showHaste, settings.showMastery, settings.showVersatility = false, false, false
    settings.showRating, settings.showPercentage, settings.hideZeroOffensive = false, true, true
    settings.labelStyle = "full"
    test.cacheSettings()
    local function expect(label, percent, phase)
        assert(addon:RunUpdateStatsSafe(), phase)
        local block = test.buildRenderBlocks()[2]
        assert(#block.labels == 1 and plain(block.labels[1]) == label
            and plain(block.ratings[1] .. block.values[1]) == percent, phase)
    end
    expect("Crit:", "17.0%", "clean Crit establishes the aggregate")
    melee, ranged, spell = restricted, restricted, restricted
    expect("Spell Crit:", "22.5%", "live proxy retains its actual source label")
    live = "31.0%"
    expect("Spell Crit:", "31.0%", "new protected value keeps updating")
    formatterReady = false
    expect("Crit:", "17.0%", "failed proxy formatting preserves the aggregate with its own label")
    melee, ranged, spell = nil, nil, nil
    expect("Crit:", "17.0%", "unavailable readings preserve the last complete aggregate")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 16)
    assert(#test.buildRenderBlocks()[2].labels == 0, "Crit cannot borrow the former gear's aggregate")
    melee, ranged, spell = 14, 18, 16
    expect("Crit:", "18.0%", "clean aggregate recovers")
    print("Retail Crit aggregate display fallback regressions passed")
end

if not forever then
    local unavailable = {}
    local agility, stamina, avoidance = 115, 130, 8
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "DRUID", specIndex = 2, specID = 103, primaryStat = 2,
        unitStat = function(_, statID)
            if statID == 2 then return agility, agility end
            if statID == 3 then return stamina, stamina end
        end,
        getAvoidance = function() return avoidance end,
        issecretvalue = function(value) return value == unavailable end,
        setFormattedText = function() error("native formatter unavailable") end,
        roundToNearestString = function() error("native rounding unavailable") end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    settings.showMainStat, settings.showStamina, settings.showTertiary, settings.showAvoidance = true, true, true, true
    settings.showLeech, settings.showSpeed, settings.showRating, settings.hideZeroTertiary = false, false, false, false
    settings.showPercentage = true
    test.cacheSettings()
    local function expect(primary, second, tertiary)
        assert(addon:RunUpdateStatsSafe())
        local blocks = test.buildRenderBlocks()
        assert(#blocks[1].labels == 2 and #blocks[3].labels == 1)
        assert(plain(blocks[1].ratings[1] .. blocks[1].values[1]) == primary)
        assert(plain(blocks[1].ratings[2] .. blocks[1].values[2]) == second)
        assert(plain(blocks[3].ratings[1] .. blocks[3].values[1]) == tertiary)
    end
    expect("115", "130", "8.0%")
    agility, stamina, avoidance = unavailable, unavailable, unavailable
    expect("115", "130", "8.0%")
    agility, stamina, avoidance = nil, nil, nil
    expect("115", "130", "8.0%")
    agility, stamina, avoidance = 125, 140, 11
    expect("125", "140", "11.0%")
    print("Retail primary and tertiary fallback regressions passed")
end

if not forever then
    local spec, rating, haste = 64, 1200, 13
    local armor, combat = 2500, false
    local versMode = "clean"
    local armorReads = 0
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1,
        getSpecializationInfo = function() if spec then return spec, "Mage", nil, nil, "DAMAGER", 4 end end,
        statsProArchonTargets = archonTargetsFixture(),
        statsProDB = {
            showCrit = false, showVersatility = true, showHaste = true, showMastery = false,
            showOffensive = true, showRating = true, showPercentage = true, hideZeroOffensive = true,
            showDefensive = true, showArmor = true, showDodge = false, showParry = false,
            showBlock = false, showStagger = false, hideZeroDefensive = true,
        },
        getCombatRating = function() return rating end,
        getHaste = function() return haste end,
        getCombatRatingBonus = function()
            if versMode == "nil" then return end
            if versMode == "failed" then error("the rating bonus is not ready") end
            return versMode == "clean" and 10 or -9
        end,
        getVersatilityBonus = function()
            if versMode == "nil" then return end
            if versMode == "protected" then return -9 end
            return versMode == "live" and 0 or 2
        end,
        unitArmor = function()
            armorReads = armorReads + 1
            return 0, armor
        end,
        unitEffectiveLevel = function() return 80 end,
        paperDollFrameGetArmorReduction = function(effectiveArmor) return effectiveArmor / 100 end,
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return value == -9 or value == -8 end,
        setFormattedText = function(_, _, value)
            if value == -8 then return "490" end
            assert(value == -9)
            return "18.0%"
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(test.profileOps.enableAccountWide(test.profileState().profileID))
    assert(addon:RunUpdateStatsSafe())
    local blocks = test.buildRenderBlocks()
    local priorMeta = blocks[2].targetRows[1]
    assert(priorMeta and priorMeta.comparisonState == "exact")
    assert(addon.archonTargets.ShowTooltip(env.UIParent, priorMeta))
    assert(blocks[4].values[1]:find("25.0%", 1, true) and not blocks[4].values[1]:find("(", 1, true))
    versMode, rating, combat = "partial", nil, true
    local priorArmorReads = armorReads
    armor = 1100
    assert(addon:RunUpdateStatsSafe())
    blocks = test.buildRenderBlocks()
    assert(plain(blocks[2].ratings[2]) == "1200 |" and plain(blocks[2].values[2]) == "12.0%",
        "both previous Versatility numbers use the normal formatting")
    assert(plain(blocks[4].values[1]) == "25.0%" and armorReads == priorArmorReads,
        "combat keeps the previous Armor percentage in its normal format")
    assert(blocks[2].targetRows[1].comparisonState == "lastKnown")

    versMode, rating = "protected", -8
    blocks = test.buildRenderBlocks()
    assert(plain(blocks[2].ratings[2]) == "490 |" and plain(blocks[2].values[2]) == "12.0%",
        "both protected components retain the plain previous total next to the live rating")
    assert(test.versatilityState().total == 12 and test.versatilityState().rating == 1200,
        "the protected sample leaves both clean caches intact")
    versMode, rating = "partial", nil

    local settings = test.profileState().settings
    settings.showPercentage = false
    test.cacheSettings()
    local ratingOnly = test.buildRenderBlocks()[2]
    assert(#ratingOnly.labels == 2 and plain(ratingOnly.ratings[1]) == "1200"
        and plain(ratingOnly.ratings[2]) == "1200",
        "rating-only Hide Zero retains previously readable Haste and Versatility ratings for the same gear")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    assert(#test.buildRenderBlocks()[2].labels == 0, "rating-only fallback cannot cross an equipment change")
    assert(not test.getArchonTooltip():IsShown() and not addon.archonTargets.ShowTooltip(env.UIParent, priorMeta),
        "gear swaps close and retire a previously rendered comparison")
    settings.showPercentage = true
    test.cacheSettings()
    assert(test.buildRenderBlocks()[2].targetRows[1].comparisonState == "targetOnly",
        "an unavailable post-swap rating does not reuse a comparison from previous gear")
    versMode = "clean"
    assert(test.buildRenderBlocks()[2].values[2]:find("12.0%", 1, true))
    versMode = "live"
    assert(test.buildRenderBlocks()[2].values[2]:find("18.0%", 1, true)
        and not test.buildRenderBlocks()[2].values[2]:find("(", 1, true),
        "a restricted Versatility component is still live when the other component is exact zero")

    settings.showRating, settings.showHaste, settings.hideZeroOffensive = false, false, false
    test.cacheSettings()
    versMode = "nil"
    local unavailable = test.buildRenderBlocks()[2]
    assert(#unavailable.labels == 1 and plain(unavailable.ratings[1]) == "12.0%",
        "temporarily unavailable Versatility retains the last confirmed percentage for the same gear")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    for _, outcome in ipairs({ "nil", "failed", "partial" }) do
        versMode = outcome
        unavailable = test.buildRenderBlocks()[2]
        assert(#unavailable.labels == 1 and unavailable.ratings[1]:find("?%", 1, true),
            outcome .. " Versatility keeps its enabled percentage row with no confirmed sample")
    end
    settings.hideZeroOffensive = true
    test.cacheSettings()
    assert(#test.buildRenderBlocks()[2].labels == 0,
        "cold unknown Versatility is hidden when Hide Zero is enabled")
    settings.showRating, settings.showHaste, versMode = true, true, "live"
    test.cacheSettings()

    rating = 100
    test.buildRenderBlocks()
    settings.showRating, rating = false, 0
    test.cacheSettings()
    test.buildRenderBlocks()
    settings.showRating, settings.showPercentage, rating = true, false, nil
    test.cacheSettings()
    assert(#test.buildRenderBlocks()[2].labels == 0,
        "a newer zero sample received while the rating column is hidden supersedes its old nonzero decision")
    settings.showRating, settings.showPercentage, rating = false, true, 670
    test.cacheSettings()
    test.buildRenderBlocks()
    settings.showRating, settings.showPercentage, rating = true, false, nil
    test.cacheSettings()
    local newlyVisible = test.buildRenderBlocks()[2]
    assert(#newlyVisible.labels == 2 and plain(newlyVisible.ratings[1]) == "670"
        and plain(newlyVisible.ratings[2]) == "670",
        "recent nonzero Haste and Versatility ratings stay eligible when their column becomes visible")
    settings.showPercentage = true
    test.cacheSettings()

    combat, armor = false, nil
    assert(addon:RunUpdateStatsSafe())
    assert(#test.buildRenderBlocks()[4].labels == 0,
        "leaving combat cannot restore an inaccessible Armor sample from the previous gear")
    armor = 1100
    assert(addon:RunUpdateStatsSafe())
    local currentArmor = test.buildRenderBlocks()[4].values[1]
    assert(currentArmor:find("11.0%", 1, true) and not currentArmor:find("(", 1, true))
    armor = 0
    assert(addon:RunUpdateStatsSafe() and #test.buildRenderBlocks()[4].labels == 0)
    combat = true
    assert(addon:RunUpdateStatsSafe() and #test.buildRenderBlocks()[4].labels == 0,
        "an explicitly stale zero continues to obey defensive Hide Zero")
    settings.hideZeroDefensive = false
    test.cacheSettings()
    assert(plain(test.buildRenderBlocks()[4].values[1]) == "0.0%",
        "the retained zero is visible when defensive Hide Zero is disabled")
    combat, settings.hideZeroDefensive = false, true
    test.cacheSettings()

    spec, haste = nil, -9
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED")
    assert(addon:RunUpdateStatsSafe() and #test.buildRenderBlocks()[2].labels == 0,
        "pending identity does not borrow a Haste or Versatility Hide Zero decision")
    spec = 63
    env.__flushTimers(0)
    for _, frame in ipairs(env.__frames) do
        if frame.scripts and frame.scripts.OnUpdate then
            frame.scripts.OnUpdate(frame, 0.11)
            break
        end
    end
    assert(addon.critRuntime.specID == 63 and not addon.critRuntime.specIdentityDirty)
    assert(addon:RunUpdateStatsSafe() and #test.buildRenderBlocks()[2].labels == 0,
        "newly confirmed spec cannot reuse the old Haste decision")
    haste = 22
    test.buildRenderBlocks()
    haste = -9
    local resumed = test.buildRenderBlocks()[2]
    assert(#resumed.labels == 1 and resumed.values[1]:find("18.0%", 1, true),
        "new context resumes direct protected Haste after a fresh Hide Zero decision")
    print("Retail provenance, context and gear comparison regressions passed")
end

if not forever then
    local level, armor, combat, restricted = 80, 2500, false, false
    local rating, ratingBonus = 490, 10
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProDB = {
            showOffensive = true, showVersatility = true, showCrit = false, showHaste = false, showMastery = false,
            showRating = true, showPercentage = true, hideZeroOffensive = false,
            showDefensive = true, showArmor = true, showDodge = false, showParry = false, showBlock = false,
            showStagger = false, hideZeroDefensive = true,
        },
        getCombatRating = function() if not restricted then return rating end end,
        getCombatRatingBonus = function() return restricted and -9 or (level == 80 and ratingBonus or 20) end,
        getVersatilityBonus = function() return restricted and -9 or 2 end,
        unitArmor = function() return 0, armor end,
        unitEffectiveLevel = function() return level end,
        paperDollFrameGetArmorReduction = function(effectiveArmor) return effectiveArmor / 100 end,
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return value == -9 end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(addon:RunUpdateStatsSafe())
    local blocks = test.buildRenderBlocks()
    assert(plain(blocks[2].values[1]) == "12.0%" and plain(blocks[4].values[1]) == "25.0%")
    -- A new stat modifier contributes through the native rating and percentage APIs.
    -- Do not multiply the full rating or add the modifier a second time.
    rating, ratingBonus = 510, 10.4
    env.__fireEvent("COMBAT_RATING_UPDATE")
    assert(addon:RunUpdateStatsSafe())
    blocks = test.buildRenderBlocks()
    assert(plain(blocks[2].ratings[1]) == "510 |" and plain(blocks[2].values[1]) == "12.4%",
        "a secondary-rating modifier uses the new native rating and bonus")
    rating, ratingBonus = 490, 10
    env.__fireEvent("COMBAT_RATING_UPDATE")
    assert(addon:RunUpdateStatsSafe())
    combat, restricted = true, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__fireEvent("PLAYER_LEVEL_CHANGED", 80, 80, false)
    assert(addon:RunUpdateStatsSafe())
    blocks = test.buildRenderBlocks()
    assert(plain(blocks[2].values[1]) == "12.0%" and plain(blocks[4].values[1]) == "25.0%",
        "an unchanged level preserves both previous percentages")

    level = 81
    env.__fireEvent("PLAYER_LEVEL_CHANGED", 80, 81, false)
    assert(addon:RunUpdateStatsSafe())
    blocks = test.buildRenderBlocks()
    assert(plain(blocks[2].ratings[1]) == "490 |" and plain(blocks[2].values[1]) == "?%"
        and #blocks[4].labels == 0, "a new level invalidates both previous percentages and preserves raw rating")

    combat, restricted, armor = false, false, 3600
    env.__fireEvent("PLAYER_REGEN_ENABLED")
    assert(addon:RunUpdateStatsSafe())
    blocks = test.buildRenderBlocks()
    assert(plain(blocks[2].values[1]) == "22.0%" and plain(blocks[4].values[1]) == "36.0%",
        "current statistics supersede the prior level's samples")

    combat, restricted = true, true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
    assert(addon:RunUpdateStatsSafe() and #test.buildRenderBlocks()[4].labels == 0,
        "a gear change invalidates Armor even while a fresh reduction is inaccessible")
    print("Retail level and equipment invalidate only their supported fallback values")
end

if not forever then
    local spec, armor = 64, 2500
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1,
        getSpecializationInfo = function() if spec then return spec, "Mage", nil, nil, "DAMAGER", 4 end end,
        statsProDB = {
            showDefensive = true, showArmor = true, showDodge = false, showParry = false,
            showBlock = false, showStagger = false, hideZeroDefensive = true,
        },
        unitArmor = function() return 0, armor end,
        unitEffectiveLevel = function() return 80 end,
        paperDollFrameGetArmorReduction = function(effectiveArmor) return effectiveArmor / 100 end,
    })
    local function armorValue()
        assert(addon:RunUpdateStatsSafe())
        return test.buildRenderBlocks()[4].values[1]
    end
    local function settleSpec(specID)
        spec = specID
        env.__flushTimers(0)
        for _, frame in ipairs(env.__frames) do
            if frame.scripts and frame.scripts.OnUpdate then
                frame.scripts.OnUpdate(frame, 0.11)
                break
            end
        end
        assert(addon.critRuntime.specID == specID and not addon.critRuntime.specIdentityDirty)
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(test.profileOps.enableAccountWide(test.profileState().profileID))
    assert(armorValue():find("25.0%", 1, true))

    spec, armor = nil, 7700
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(addon.critRuntime.specIdentityDirty)
    local pending = armorValue()
    assert(pending:find("77.0%", 1, true) and not pending:find("(", 1, true),
        "Armor still displays a current reading while specialization is pending")
    armor = nil
    assert(armorValue() == nil, "an unresolved specialization cannot display stored Armor")
    settleSpec(64)
    assert(plain(armorValue()) == "25.0%",
        "resolving the original spec preserves its own last clean reading instead of the pending sample")

    spec, armor = nil, 8800
    env.__fireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(armorValue():find("88.0%", 1, true))
    armor = nil
    settleSpec(63)
    assert(armorValue() == nil, "the new specialization cannot reuse either old or pending Armor")
    armor = 3400
    assert(armorValue():find("34.0%", 1, true))
    armor = nil
    assert(plain(armorValue()) == "34.0%", "the confirmed new spec stores its own clean reading")
    print("Retail Armor fallback isolates unresolved specialization readings")
end

if not forever then
    local reads = 0
    local coefficientUnavailable = false
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProArchonTargets = archonTargetsFixture(),
        statsProDB = {
            showOffensive = true, showCrit = false, showHaste = false,
            showMastery = true, showVersatility = false,
        },
        getCombatRating = function() return 300 end,
        getCombatRatingBonusForCombatRatingValue = function(_, value) return value / 100 end,
        getMasteryEffect = function()
            reads = reads + 1
            if reads % 2 == 0 then return 50, 4 end
            if coefficientUnavailable then return 20 end
            return 20, 2
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    reads = 0
    local meta = test.buildRenderBlocks()[2].targetRows[1]
    local expected = 20 + (meta.target / 100 - 3) * 2
    assert(reads == 1 and meta.currentPct == 20 and math.abs(meta.targetPct - expected) < 1e-6,
        "Mastery projection and displayed effect use the same client API result")
    assert(addon.archonTargets.ShowTooltip(env.UIParent, meta) and reads == 1)

    reads = 0
    coefficientUnavailable = true
    local unavailable = test.buildRenderBlocks()[2].targetRows[1]
    assert(unavailable.targetPct == nil and unavailable.currentPct == 20 and reads == 1,
        "a missing coefficient does not trigger another sample")
    assert(addon.archonTargets.ShowTooltip(env.UIParent, unavailable) and reads == 1,
        "an unavailable render coefficient cannot be replaced when opening the tooltip")

    reads = 0
    coefficientUnavailable = false
    local standalone = test.buildArchonTargetMeta("mastery", 300, env.CR_MASTERY, 20)
    assert(reads == 1 and math.abs(standalone.targetPct - expected) < 1e-6,
        "standalone metadata remains compatible without a pre-read sample")
    print("Retail Archon Mastery single-sample regressions passed")
end

if not forever then
    local fixture = archonTargetsFixture()
    local targets = fixture.snapshots.mythicPlusCurrent.specs.MAGE.frost.targets
    targets.crit, targets.versatility = 800, 700
    local ratings, concealed = { 600, 1100, 1000, 801 }, {}
    local held, reads = false, 0
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProArchonTargets = fixture,
        statsProDB = { showOffensive = true, showHaste = true, showCrit = false,
            showMastery = false, showVersatility = false },
        getCombatRating = function(cr) reads = reads + 1 return ratings[cr] end,
        issecretvalue = function(value) return rawequal(value, concealed) end,
    })
    env.IsShiftKeyDown = function() return held end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local meta = test.buildRenderBlocks()[2].targetRows[1]
    local function rows()
        reads = 0
        assert(addon.archonTargets.ShowTooltip(env.UIParent, meta))
        local result = {}
        for _, row in ipairs(test.getArchonTooltip().lines) do result[row.left] = row.right or true end
        return result
    end
    local brief = rows()
    assert(reads == 0 and brief["Shift · All ratings"] and brief["Difference:"]:find("+100", 1, true))
    held = true
    local expanded = rows()
    assert(reads == 4 and expanded.Crit == "600  /  800   (-200)" and expanded.Haste == "1100  /  1000   (+100)"
        and expanded.Mastery == "1000  /  1000   (0)" and expanded.Vers == "801  /  700   (+101)",
        "Shift compares four clean ratings including hidden stats in one sample")
    ratings[4] = concealed
    local restricted = rows()
    assert(not restricted.Crit and restricted["Current:"], "a protected sibling suppresses the entire overview")
    ratings[4], ratings[2] = 801, 1200
    assert(not rows().Crit, "a changed hovered rating cannot be mixed into an older comparison")
    held = concealed
    assert(rows()["Current:"] and reads == 0, "an unreadable modifier cannot trigger the overview")
    held = false
    test.getArchonTooltip():Hide()
    assert(addon:RunUpdateStatsSafe())
    for i, row in ipairs(test.panelTooltipState("main").lastTargetRows) do
        if row and row.statKey == "haste" then test.fireMainPanelTooltipOverlayForSmoke(i, "OnEnter") end
    end
    local function onScreen()
        local tooltip, visible = test.getArchonTooltip(), {}
        assert(tooltip:IsShown(), "the hovered comparison remains visible")
        for _, line in ipairs(tooltip.lines) do visible[line.left] = line.right or true end
        return visible
    end
    assert(onScreen()["Shift · All ratings"])
    held, reads = true, 0
    env.__fireEvent("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    assert(reads == 0, "the key callback does not resample ratings")
    advanceTicker(env, 0.001)
    assert(onScreen().Haste == "1200  /  1000   (+200)", "Shift press refreshes the comparison on the next frame")
    held = false
    env.__fireEvent("MODIFIER_STATE_CHANGED", "RSHIFT", 0)
    advanceTicker(env, 0.001)
    assert(onScreen()["Shift · All ratings"], "Shift release restores single-stat details on the next frame")
    print("Retail Archon neutral comparisons and Shift overview passed")
end

if not forever then
    local phase = "clean"
    local protectedCoefficient, protectedEffect = {}, {}
    local env, addon, test = loadStatsPro("enUS", {
        unitClassToken = "MAGE", specIndex = 1, specID = 64,
        statsProArchonTargets = archonTargetsFixture(),
        statsProDB = {
            showOffensive = true, showCrit = false, showHaste = false,
            showMastery = true, showVersatility = false, matchValueColorToStat = false,
        },
        getCombatRating = function()
            if phase == "clean" then return 800 end
            if phase == "mixed" then return 850 end
            if phase == "restricted" then return 875 end
        end,
        getMasteryEffect = function()
            if phase == "clean" then return 26, 2 end
            if phase == "restricted" then return protectedEffect, protectedCoefficient end
            return 41, protectedCoefficient
        end,
        getCombatRatingBonusForCombatRatingValue = function(_, value) return value / 100 end,
        issecretvalue = function(value) return rawequal(value, protectedCoefficient) or rawequal(value, protectedEffect) end,
        setFormattedText = function(_, _, value)
            assert(rawequal(value, protectedEffect), "only the protected effect reaches the client formatter")
            return "55.0%"
        end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function tooltipRows()
        local meta = test.buildRenderBlocks()[2].targetRows[1]
        assert(addon.archonTargets.ShowTooltip(env.UIParent, meta))
        local rows = {}
        for _, row in ipairs(test.getArchonTooltip().lines) do rows[row.left] = row.right end
        return rows, meta
    end
    local cleanRows = tooltipRows()
    assert(cleanRows["Reference:"] == "1000 (~30.0%)")

    phase = "mixed"
    local mixedRows, mixed = tooltipRows()
    assert(mixed.comparisonState == "exact" and mixedRows["Current:"] == "850 (~41.0%)"
        and mixedRows["Reference:"] == "1000" and mixedRows["Difference:"] == "-150",
        "an exact live rating cannot mix its clean percentage with an older Mastery target")

    phase = "restricted"
    local restrictedRows, restricted = tooltipRows()
    assert(restricted.comparisonState == "exact" and restrictedRows["Current:"] == "875 (~55.0%)"
        and restrictedRows["Reference:"] == "1000 (~30.0%)" and restrictedRows["Difference:"] == "-125",
        "a restricted effect remains live while only its clean rating participates in the comparison")

    phase = "unavailable"
    local cachedRows, lastKnown = tooltipRows()
    assert(lastKnown.comparisonState == "lastKnown"
        and cachedRows["Reference:"] == "1000 (~30.0%)" and cachedRows["Current:"] == "800 (~26.0%)"
        and cachedRows["Difference:"] == "-200 (~-4.0%)",
        "a partial Mastery sample does not overwrite the coherent last-known comparison")
    print("Retail Archon mixed Mastery percentage regressions passed")
end

if not forever then
    local env, _, test = loadStatsPro("enUS", {
        issecretvalue = function(value) return value == -21 or value == -22 end,
        setFormattedText = function(_, _, value) return value == -21 and "41.2%" or "63.7%" end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local function render(currentPct, currentPctDisplay)
        test.renderMainPanelForSmoke("Haste:", "875", "22.0%", 1, nil, nil, {
            {
                statKey = "haste", ratingCR = env.CR_HASTE_MELEE, target = 1000, current = 875,
                currentPct = currentPct, currentPctDisplay = currentPctDisplay,
                delta = -125, capturedAt = "2026-11-11", comparisonState = "exact",
            },
        })
    end
    render(22)
    test.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    local tooltip = test.getArchonTooltip()
    local measurements, anchors, visibleWrites = 0, 0, 0
    local measure = tooltip.bodyProbe.GetUnboundedStringWidth
    tooltip.bodyProbe.GetUnboundedStringWidth = function(...)
        measurements = measurements + 1
        return measure(...)
    end
    local clearPoints = tooltip.ClearAllPoints
    tooltip.ClearAllPoints = function(...)
        anchors = anchors + 1
        return clearPoints(...)
    end
    local region = tooltip.regions[4].rightText
    local setText = region.SetText
    region.SetText = function(...)
        visibleWrites = visibleWrites + 1
        return setText(...)
    end
    local measuredRows = tooltip.lines
    render(22)
    assert(tooltip.lines == measuredRows and type(tooltip.lines[1].height) == "number",
        "a clean layout reuse retains its measured row state")
    assert(measurements == 0 and anchors == 0 and visibleWrites == 0,
        "a shown tooltip does no geometry or visible text work for identical clean content")
    render(25)
    assert(measurements > 0 and visibleWrites > 0, "changed clean content updates geometry and text")

    env.__fireEvent("UI_SCALE_CHANGED")
    local beforeScale = measurements
    render(25)
    assert(measurements > beforeScale, "scale changes invalidate clean tooltip layout")

    render(nil, -21)
    local beforeProtected = visibleWrites
    render(nil, -22)
    assert(visibleWrites > beforeProtected and region:GetText():find("63.7%", 1, true),
        "two consecutive restricted updates remain live")

    tooltip:Hide()
    render(25)
    local beforeReopen = measurements
    test.fireMainPanelTooltipOverlayForSmoke(1, "OnEnter")
    assert(tooltip:IsShown() and measurements > beforeReopen,
        "opening a hidden tooltip does not reuse an old visible layout")
    test.renderMainPanelForSmoke("Haste:", "875", "22.0%", 1, nil, nil, {
        { statKey = "haste", ratingCR = env.CR_HASTE_MELEE, target = 1000, comparisonState = "targetOnly" },
    })
    assert(not region:IsShown() and region:GetText() == "",
        "a shorter tooltip clears previously visible text regions")
    print("Retail Archon stable tooltip layout regressions passed")
end

do
    local secret = {}
    local unavailable, durability, overall, equipped = true, 20, 115, 90
    local function readAverageItemLevel()
        if unavailable then return overall, secret end
        return overall, equipped
    end
    local env, addon, test = loadStatsPro("enUS", {
        statsProDB = {
            showMainStat = false, showStamina = false, showOffensive = false,
            showDefensive = false, showTertiary = false, showRepairCost = false,
            showItemLevel = true, showDurability = true, useAutoColorDurability = true,
            showRating = true, showPercentage = true,
        },
        getInventoryItemDurability = function(slot)
            if slot ~= 1 then return end
            if unavailable then return secret, secret end
            return durability, 100
        end,
        getAverageItemLevel = readAverageItemLevel,
        foreverAPIs = { GetAverageItemLevel = readAverageItemLevel },
        issecretvalue = function(value) return rawequal(value, secret) end,
    })
    local function getRow(key)
        for _, block in ipairs(test.buildRenderBlocks()) do
            if block.splitKey == key then
                return block.ratings[1], block.values[1]
            end
        end
        error("missing render block " .. key)
    end
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    assert(getRow("splitItemLevel") == nil, "cold partial item level cannot seed a pair")
    local coldRating, coldValue = getRow("splitDurability")
    assert(coldRating == "" and coldValue == "—", "cold unreadable durability shows a neutral dash")
    unavailable = false
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
    assert(addon:RunUpdateStatsSafe())
    local rating, value = getRow("splitItemLevel")
    local equippedCell = forever and value or rating
    assert(equippedCell:find("|cffff3333", 1, true)
        and plain(value) == (forever and "90|115" or "115"),
        "a current item-level gap triggers the warning")
    _, value = getRow("splitDurability")
    assert(plain(value) == "20.0%", "current durability renders without a stale marker")
    local lastGoodDurability = value

    unavailable = true
    env.__fireEvent("AUCTION_HOUSE_SHOW")
    env.__fireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
    assert(addon:RunUpdateStatsSafe())
    rating, value = getRow("splitItemLevel")
    equippedCell = forever and value or rating
    assert(not equippedCell:find("|cffff3333", 1, true)
        and plain(equippedCell) == (forever and "90|115" or "90 |")
        and plain(value) == (forever and "90|115" or "115"),
        "an incomplete item-level read keeps both previous values without an alert")
    _, value = getRow("splitDurability")
    assert(value == lastGoodDurability,
        "an incomplete scan keeps the previous durability number and color")

    local settings = test.profileState().settings
    settings.labelStyle, settings.showRating = "hidden", false
    test.cacheSettings()
    rating, value = getRow("splitItemLevel")
    assert(plain(rating) == "90|115" and value == "",
        "a stale item-level pair stays intact with hidden labels and a single column")

    durability, overall, equipped, unavailable = 65, 112, 110, false
    env.__fireEvent("AUCTION_HOUSE_CLOSED")
    env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
    assert(addon:RunUpdateStatsSafe())
    local recoveredRating, recoveredValue = getRow("splitItemLevel")
    assert(plain(recoveredRating) == "110|112" and recoveredValue == "",
        "item level uses the new complete read")
    rating = getRow("splitDurability")
    assert(plain(rating) == "65.0%", "durability uses the new complete scan")

    -- These two-slot averages are exactly 30% and 60%. Summing the
    -- individual percentages can put the result one float below the boundary.
    settings.useWorstDurability = false
    test.cacheSettings()
    local function expectColor(first, second, maximum, color)
        env.GetInventoryItemDurability = function(slot)
            if slot == 1 then return first, maximum end
            if slot == 16 then return second, maximum end
        end
        env.__fireEvent("UPDATE_INVENTORY_DURABILITY")
        assert(addon:RunUpdateStatsSafe())
        local reading = getRow("splitDurability")
        assert(reading:find("|cff" .. color, 1, true), "unexpected durability color at " .. plain(reading))
    end
    expectColor(2, 57, 100, "ff3333")
    expectColor(2, 58, 100, "ffcc33")
    expectColor(2, 59, 100, "ffcc33")
    expectColor(17, 54, 60, "ffcc33")
    expectColor(17, 55, 60, "33ff33")
    expectColor(17, 56, 60, "33ff33")
    print(flavor .. " gear HUD freshness regressions passed")
end


if not forever then
    local combat, reduction, reads = false, 0.3, 0
    local secretReduction = {}
    local env, addon, test = loadStatsPro("enUS", {
        unitGUID = function() return "Player-ArmorSettings" end,
        specIndex = 1, specID = 64,
        inCombatLockdown = function() return combat end,
        issecretvalue = function(value) return rawequal(value, secretReduction) end,
        unitArmor = function() reads = reads + 1; return 0, 5000 end,
        unitEffectiveLevel = function() return 90 end,
        getArmorEffectiveness = function() return reduction end,
    })
    env.__fireEvent("PLAYER_ENTERING_WORLD")
    local settings = test.profileState().settings
    settings.showDefensive, settings.showArmor = true, false
    test.cacheSettings()
    local function armorTooltip()
        local displayed
        addon.settingsDesign.AddRetailStatDetails("showArmor", function(label, value)
            assert(label == "Current:", "the armor tooltip labels the clean live result")
            displayed = value
        end)
        return displayed
    end
    local before = reads
    assert(addon:RunUpdateStatsSafe() and reads == before, "hidden Armor skips ticker reads")
    assert(armorTooltip() == "30.00%" and reads == before + 1, "unchecked Armor shows its live effect when hovered")
    settings.showArmor = true
    test.cacheSettings()
    assert(addon:RunUpdateStatsSafe())
    settings.showDefensive, reduction = false, 0.45
    test.cacheSettings()
    before = reads
    assert(addon:RunUpdateStatsSafe() and reads == before, "hidden Defensive Stats skips ticker reads")
    assert(armorTooltip() == "45.00%" and reads == before + 1, "hidden Defensive Stats does not make the Armor tooltip stale")
    reduction = secretReduction
    assert(armorTooltip() == nil, "restricted Armor does not display prior damage reduction as current")
    combat = true
    env.__fireEvent("PLAYER_REGEN_DISABLED")
    before = reads
    assert(armorTooltip() == nil and reads == before, "Armor tooltip respects combat restrictions before protected calls")
    print("Retail Armor Settings tooltip live-read regressions passed")
end
