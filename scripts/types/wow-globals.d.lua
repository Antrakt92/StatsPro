---@meta

---@return number x
---@return number y
function GetCursorPosition() end

---@return number
function GetTime() end

-- Minimal definitions for WoW globals that StatsPro intentionally reads through
-- _G before the client or a named frame guarantees their runtime presence.

---@class (exact) StatsProFontPickerFrame
---@field IsShown fun(self: StatsProFontPickerFrame): boolean
---@field Hide fun(self: StatsProFontPickerFrame)

---@class (exact) StatsProDropdownFrame
---@field GetName fun(self: StatsProDropdownFrame): string?

-- GetThumbTexture returns a SimpleTexture assembled from texture and resizing
-- interfaces; this structural type keeps those public methods visible to LuaLS.
---@class (exact) StatsProSliderThumb
---@field SetTexture fun(self: StatsProSliderThumb, texture: string)
---@field SetSize fun(self: StatsProSliderThumb, width: number, height: number)
---@field SetVertexColor fun(self: StatsProSliderThumb, r: number, g: number, b: number, a: number)

---@class (exact) StatsProStaticPopupEditBox
---@field SetText fun(self: StatsProStaticPopupEditBox, text: string)
---@field GetText fun(self: StatsProStaticPopupEditBox): string
---@field HighlightText fun(self: StatsProStaticPopupEditBox)
---@field SetFocus fun(self: StatsProStaticPopupEditBox)
---@field GetParent fun(self: StatsProStaticPopupEditBox): StatsProStaticPopupDialog

---@class (exact) StatsProStaticPopupDialog
---@field Hide fun(self: StatsProStaticPopupDialog)
---@field GetEditBox fun(self: StatsProStaticPopupDialog): StatsProStaticPopupEditBox

---@class (exact) StatsProStaticPopupDefinition
---@field text string
---@field button1 string
---@field button2? string
---@field OnAccept? fun()
---@field OnCancel? fun()
---@field hasEditBox? boolean
---@field editBoxWidth? number
---@field OnShow? fun(self: StatsProStaticPopupDialog, data: any)
---@field EditBoxOnEnterPressed? fun(editBox: StatsProStaticPopupEditBox)
---@field EditBoxOnEscapePressed? fun(editBox: StatsProStaticPopupEditBox)
---@field timeout number
---@field whileDead boolean
---@field hideOnEscape boolean
---@field exclusive? boolean
---@field preferredIndex number

---@type number
MAX_SPELL_SCHOOLS = 7

---@type (fun(): number?)?
GetShapeshiftFormID = nil

---@type (fun(): boolean, string)?
IsInInstance = nil

---@type (fun(): boolean)?
IsResting = nil

---@type (fun(): boolean)?
IsControlKeyDown = nil

---@type (fun(): boolean)?
IsAltKeyDown = nil

---@type (fun(): boolean)?
IsShiftKeyDown = nil

---@type (fun(button?: string): boolean)?
IsMouseButtonDown = nil

---@type (fun(): number, number)?
GetHealthRegen = nil

---@type (fun(): number, number)?
GetManaRegen = nil

---@type (fun(): number)?
GetOverrideAPBySpellPower = nil

---@type (fun(): boolean)?
HasSPEffectsAttackPower = nil

---@class (exact) StatsProStringUtil
---@field RoundToNearestString fun(value: number): string

---@type StatsProStringUtil?
C_StringUtil = nil

---@param unit string
---@param slot number
---@return number? itemID
function GetInventoryItemID(unit, slot) end

---@class (exact) StatsProClassInfo
---@field classID number
---@field classFile string
---@field className string

---@class (exact) StatsProCreatureInfoAPI
---@field GetClassInfo fun(classID: number): StatsProClassInfo?

---@type StatsProCreatureInfoAPI?
C_CreatureInfo = nil

---@class (exact) StatsProItemAPI
---@field IsItemDataCachedByID fun(itemID: number): boolean
---@field GetItemInventoryTypeByID? fun(itemID: number): number?

---@type StatsProItemAPI?
C_Item = nil

---@type (fun(addonName: string): boolean, boolean)?
IsAddOnLoaded = nil

---@class (exact) StatsProCurrencyAPI
---@field GetCoinTextureString fun(amount: number, fontHeight: number): string
---@field GetCoinText? fun(amount: number, separator: string): string

---@type StatsProCurrencyAPI?
C_CurrencyInfo = nil

---@class (exact) StatsProPaperDollAPI
---@field GetArmorEffectiveness? fun(armor: number, level: number): number
---@field GetArmorEffectivenessAgainstTarget? fun(armor: number): number?
---@field OffhandHasShield? fun(): boolean
---@field GetStaggerPercentage? fun(unit: string): number

---@type StatsProPaperDollAPI?
C_PaperDollInfo = nil

---@param value number
---@param options table
---@return string
function AbbreviateNumbers(value, options) end

---@class (exact) StatsProUIFileAsset
---@field IsKnownFile fun(filePath: string): boolean

---@type StatsProUIFileAsset?
C_UIFileAsset = nil

---@class (exact) StatsProFontObject
---@field SetFont fun(self: StatsProFontObject, fontFile: string, height: number, flags: string)
---@field GetFont fun(self: StatsProFontObject): fontFile: string?, height: number?, flags: string?

---@param name string
---@return StatsProFontObject
function CreateFont(name) end

---@type table<string, StatsProStaticPopupDefinition>
StaticPopupDialogs = {}

---@param which string
---@return table?
function StaticPopup_Show(which, ...) end

---@param which string
function StaticPopup_Hide(which) end

---@param specID number
---@param gender? number
---@return number? specID
---@return string? name
---@return string? description
---@return number? icon
---@return string? role
---@return string? classFile
---@return string? className
function GetSpecializationInfoByID(specID, gender) end

---@param target any
---@param method string
---@param hook function
function hooksecurefunc(target, method, hook) end

---@param value any
---@return boolean
function issecrettable(value) return false end

---@param value any
---@return boolean
function issecretvalue(value) return false end

---@type StatsProFontPickerFrame?
StatsProFontPicker = nil

---@type StatsProDropdownFrame?
UIDROPDOWNMENU_OPEN_MENU = nil

---@type table?
SwiftStatsDB = nil

---@type table?
SwiftStatsLocalDB = nil

---@type table?
StatsProSelfTest = nil

---@type table?
DoYouNeedItSelfTest = nil

---@type table?
ApplicantScoutSelfTest = nil

---@return string? version
---@return string? build
---@return string? date
---@return number? tocversion
function GetBuildInfo() end

---@type number?
WOW_PROJECT_ID = nil

---@class (exact) StatsProDamageClassEnum
---@field Holy number
---@field Fire number
---@field Nature number
---@field Frost number
---@field Shadow number
---@field Arcane number

---@class (exact) StatsProPlayerInteractionTypeEnum
---@field Auctioneer number

---@class (exact) StatsProInventoryTypeEnum
---@field IndexHoldableType number
---@field IndexRelicType number

---@class (exact) StatsProEnum
---@field Damageclass StatsProDamageClassEnum
---@field PlayerInteractionType? StatsProPlayerInteractionTypeEnum
---@field InventoryType? StatsProInventoryTypeEnum

---@type StatsProEnum?
Enum = nil

---@return string? zoneName
function GetZoneText() end

---@type boolean?
__STATSPRO_ARCHON_TARGETS_MODULE = nil

---@type table
AntraktWindowLayers = nil

---@type table?
AntraktFonts = nil

---@type table?
AntraktFontNoticeCoordinator = nil
