<p align="center">
  <img src="screenshots/logo.png" alt="StatsPro logo" width="112" height="112">
</p>

<h1 align="center">StatsPro</h1>

<p align="center">
  Character stats and gear information for Retail and Forever.
</p>

<p align="center">
  <a href="https://github.com/Antrakt92/StatsPro/releases/latest"><strong>Download for Retail</strong></a>
  · <a href="https://www.curseforge.com/wow/addons/statspro/files/all?page=1&amp;pageSize=20&amp;gameVersionTypeId=88568&amp;showAlphaFiles=hide"><strong>Download for Forever</strong></a>
  · <a href="https://www.curseforge.com/wow/addons/statspro"><strong>CurseForge</strong></a>
  · <a href="https://addons.wago.io/addons/statspro"><strong>Wago</strong></a>
</p>

<p align="center">
  <a href="https://github.com/Antrakt92/StatsPro/releases"><img src="https://img.shields.io/github/v/release/Antrakt92/StatsPro?label=release&amp;color=22c55e" alt="Latest stable release"></a>
  <img src="https://img.shields.io/badge/WoW-Midnight-8b5cf6" alt="WoW: Midnight">
  <img src="https://img.shields.io/badge/WoW-Forever-3b82f6" alt="WoW: Forever">
</p>

StatsPro is a customizable stats and gear HUD for **World of Warcraft Retail:
Midnight** and the **WoW Forever**. Keep the stats you care about beside your
action bars, with optional gear information and settings you can share across
characters.

Retail includes Crit, Haste, Mastery, Versatility and bundled Archon references.
Forever has its own 46-row stat catalog, class-aware setups and per-character
profiles. Archon references are available only in Retail.

Retail and Forever include a compact multilingual font. Additional faces use
the shared [Antrakt Fonts](https://www.curseforge.com/wow/addons/antrakt-fonts) collection.
CurseForge installation requests the matching collection; StatsPro also works
without that package.

<p align="center">
  <a href="#installation">Install</a>
  · <a href="#getting-started">Quick setup</a>
  · <a href="#detailed-features">Features</a>
  · <a href="#commands">Commands</a>
  · <a href="#help-feedback-and-development">Help</a>
</p>

| Layouts and fonts | Stats and gear | Profiles |
|---|---|---|
| Flat, Sectioned or Split layouts, fonts and appearance themes. | Optional stat, item-level, durability and repair rows; Retail-only Archon references. | Character profiles, account-wide settings and profile sharing. |

![StatsPro showing character stats beside the action bars during normal play](screenshots/09-flat-in-game.jpg)

*Earlier in-game capture; the current interface differs.*

## Installation

Install through [CurseForge](https://www.curseforge.com/wow/addons/statspro)
or [Wago](https://addons.wago.io/addons/statspro), choosing the build for your client.
For a manual install, download the addon ZIP for your client and extract its
`StatsPro` folder into your client's `Interface/AddOns` folder. On GitHub, choose
the packaged addon ZIP under **Assets**.

| Client | Download | Release history |
|---|---|---|
| Retail: Midnight | [Latest Retail release](https://github.com/Antrakt92/StatsPro/releases/latest) | [Retail changelog](CHANGELOG.md) |
| WoW Forever | [Forever files](https://www.curseforge.com/wow/addons/statspro/files/all?page=1&pageSize=20&gameVersionTypeId=88568&showAlphaFiles=hide) | [Forever changelog](CHANGELOG-FOREVER.md) |

Retail and Forever update independently. Classic Era and other Classic branches
are unsupported.

## Getting started

1. Type `/ss` or `/statspro` to open Settings.
2. Preview a Quick Setup preset, then click **Use this setup**.
   Retail offers **Compact**, **DPS** and **Tank**; Forever offers **Compact**,
   **Physical**, **Caster**, **Healer** and **Tank**.
3. Drag the unlocked panels into place, then lock them in Settings.

To use one setup across all your alts, open **Profiles & sharing...** and choose
**Use these settings everywhere...**. Separate character/spec setups remain
available if you prefer.

Outside combat, you can also right-click the HUD to open Settings.
To choose another setup later, expand **Quick Setup**
at the top of the **Stats** tab. Search by a stat name or an abbreviation like
`iLvl`, or select **Only enabled** to review the active choices.

### Shared fonts

Both builds include a compact multilingual baseline and support the optional
[Antrakt Fonts](https://github.com/Antrakt92/AntraktFonts) collection through LibSharedMedia. The collection is shared by
compatible addons and updates independently, so routine StatsPro updates no longer
download the whole collection again. StatsPro works without it; open
**Appearance → Font** for collection details and available download links.
New CurseForge files declare the collection as a required installation dependency.
Delivery depends on a matching file and your client channel settings; an already
installed package can remain disabled. For manual installation, download the
matching Retail or Forever build from [CurseForge](https://www.curseforge.com/wow/addons/antrakt-fonts).
The linked GitHub project contains source and contributor instructions.
If the collection is installed but disabled, enable it from that information
window; the same click reloads the interface to activate it.
Existing installs receive one explanation of the shared-font transition, including
when the collection is already installed. Closing it acknowledges the transition;
ordinary updates do not repeat it. Later package removal leaves guidance in Font settings.
Your chosen font and favorites remain saved when the collection is unavailable;
StatsPro temporarily uses a compatible fallback. Fonts registered by other addons
also remain available. Only faces compatible with the selected language appear.
Click the star beside a font to keep it at the top; favorites are shared across
profiles. Hover previews the HUD and Settings text; leaving or choosing a font
restores the usual Settings typography.

## Detailed features

<details>
<summary>More setups, available stats, layouts and profile tools</summary>

### Quick Setup

**Retail**

| Setup | What it shows |
|---|---|
| **Compact** | The four secondary stats |
| **DPS** | Secondary and tertiary stats, item level, durability and repair cost |
| **Tank** | The DPS setup with defensive stats added |

**Forever**

| Setup | What it shows |
|---|---|
| **Compact** | Essentials for your class |
| **Physical** | Attack power, hit, crit, haste and expertise; ranged stats for Hunters |
| **Caster** | Spell hit, crit, haste and your class's spell schools |
| **Healer** | Healing power, mana regeneration, spell crit and haste |
| **Tank** | Armor, defense, avoidance, melee hit and expertise |

Forever's starting rows follow your class. Hybrid classes can choose a role preset
or select individual rows; presets do not infer your talent build. Applying a
setup keeps your appearance and custom colors.

All five Forever presets include movement speed, durability and repair cost, with
**Hide Zero** enabled. Compact, Caster and Healer include an adaptive
**Mana Regen / 5 sec** row for classes that use mana. With that five-second row
on its own, it switches to the casting rate in combat and returns to the normal
rate afterward.

Click a setup to preview it before applying. Closing the first-login panel or
pressing Escape keeps your current settings; it will not reopen at the next login.
Quick Setup changes rows and layout while keeping your font, colors, scale and
panel positions. It applies to the settings currently in use, including an active
account-wide setup.

If an existing Forever profile shows only Stamina and you want the starter rows
for your class, open **Quick Setup**, preview **Compact**, and choose
**Use this setup**. To change only this character, return to character settings
if account-wide settings are active, and make the character independent if it
shares a setup with others.

## Stats and gear rows

### Retail

| Area | Available rows |
|---|---|
| **Secondary stats** | Crit, Haste, Mastery, Versatility |
| **Character** | Main stat, selected automatically for your specialization; Stamina |
| **Tertiary and movement** | Leech, Avoidance, ground movement speed |
| **Defensive** | Dodge, Parry, Block, Brewmaster Stagger, Armor damage reduction |
| **Gear** | Equipped and overall item level, durability, lowest-durability slot, repair cost |

Every row is optional. Rated stats can show rating, percentage or both. Defensive
rows depend on your class and specialization. Repair cost uses gold, silver and
copper icons.

Movement shows your current ground run speed, including slows, boosts and ground
mounts. Normal speed is about 100%; the value remains meaningful while stationary.

### Forever

Choose which stats to show on the HUD.

- All five attributes: Strength, Agility, Stamina, Intellect and Spirit.
- Separate melee, ranged and spell crit, hit and haste; melee and ranged attack
  power; expertise, armor penetration and spell penetration.
- Offhand hit, shown separately from melee hit.
- Spell power by school and healing power.
- Armor, defense, Dodge, Parry, Block, block value and school resistances.
- Mana regeneration outside and during casting, per second or per five seconds.
- Health regeneration per second or per five seconds (HP5).
- Movement speed for your current travel mode, shown as a percentage of base
  ground run speed.

Optional item level, durability and repair cost use the same gear controls.
Attributes and stat families have separate editable colors. Short labels keep
combat types, spell schools and resistances distinct; hover a stat checkbox to
read its full name. Some values may show `?` when unavailable or when a compound
value cannot be read safely in combat.

Forever Settings show **Forever** beside the version. Hover a stat checkbox
for its full name and an explanation of unavailable values. Turning a section
off disables its individual controls while keeping your selections.

## Layouts

- **Flat:** a simple list of your chosen rows.
- **Sectioned:** rows grouped under category headings.
- **Split:** two independently movable panels, with selected groups on each.

Open **Layout** and choose a **Display Mode** at the top. In **Split**, drag a
stat row to reorder it or move it directly to the other panel. Click a name,
rating, or value to align that column on the selected panel. Double-click a name
to edit it, then press Enter. Clear the name and press Enter to restore the
default label. Custom names travel with their stats.

Open **Fine positioning** in Split for individual cell positions, gaps, and
category placement. In Flat or Sectioned, the grid is already open. Drag its left grip to
reorder rows or drag a cell to move it. Select a label, rating, or value to align
that column with **Left**, **Center**, or **Right**.

**Undo** reverses recent row moves in the two-panel view or edits to the active
grid in Fine positioning. **Reset Layout** restores the active grid's defaults.
**Apply** and **Cancel** stay visible while you scroll. Apply saves the mode,
placements and grid edits together. Cancel or closing Settings discards the draft.

Panels resize to fit their rows, with rating and percentage columns aligned.
Fresh and reset panels have a transparent background; add a darker backing in
**Appearance** for more contrast. When unlocked, temporary outlines and drag
handles help you position them.

## Profiles and appearance

### One setup for all your characters

StatsPro remembers settings for each character and specialization in Retail,
and for each character in Forever. Forever does not switch profiles automatically
when talents change.

For the same HUD on every alt, open **Profiles & sharing...**, select the setup
you want and choose **Use these settings everywhere...**. This creates an
account-wide copy for all existing and future characters, including Retail
specializations.

**Return to specialization settings...** in Retail, or **Return to character
settings...** in Forever, restores your previous assignments.
The account-wide setup stays saved, so **Use account-wide settings...** can
activate it again later.

### Copy or share a setup

In **Profiles & sharing...**, copy **Stats**, **Layout**, **Appearance** or all
settings from another character or Retail specialization. You can also share one
set of settings between them. The Settings header shows how many characters or
specializations use the current shared profile. **Make this specialization independent...** in
Retail, or **Make this character independent...** in Forever, gives it its own
copy again.

Use **Export / import profile...** to share a profile string with another player.
Imports show a preview and let you choose which sections to use before applying.

<details>
<summary>Import behavior and saved-settings recovery</summary>

Retail strings start with `SPP1:`; Forever strings start with `SPF1:`. Share
strings with players using the same client flavor; cross-flavor imports are
rejected. The import preview shows the profile name, format version and included sections. Unchecked sections inherit your current
settings. Imported sections create a new independent profile for the selected
character or Retail specialization, or a new account-wide copy when that mode
is active.

Existing profiles, other assignments, language and refresh rate are preserved. To display an imported custom font, it must also be installed on
the receiving client; otherwise StatsPro uses a fallback font.

To recover a setup replaced by an import, choose **Advanced → Recover saved
settings...** in the profile tools. Select a saved setup, review the summary and
confirm. Recovery creates a separate copy for the selected character or Retail
specialization, or a new account-wide copy. It keeps the saved source, replaced
setup and other assignments. Recovery is available only when an unused saved
setup exists.

Other **Advanced** tools let you reset current settings, forget an offline
character, choose Tank, Healer and Damage starting settings for new
specializations in Retail, manage the saved account-wide setup or delete unused
profiles. Role-template assignment is hidden in Forever.

</details>

### Appearance themes

Changes to font, text size, outline and background are visible on the HUD as
you adjust them on **Appearance**. A font coverage warning offers a shortcut
to compatible fonts for the selected language. Language applies to the whole
account.

Adjust fonts, colors and scale yourself, or expand **Appearance Presets** to
preview **Default**, **Classic**, **Clean Dark**, **Midnight**, **Monochrome** or
**High Contrast**. Choose **Apply** to keep a theme or **Cancel preview** to
return to your saved appearance.

Appearance themes change presentation while keeping your chosen stats, layout,
scale and panel positions. They apply to the current character or Retail
specialization's settings, or the active account-wide setup. Settings remembers
your tab and scroll position during the game session.

<details>
<summary>Settings screenshots — earlier interface version</summary>

These screenshots show an earlier version of Settings. Some controls and labels
have changed; use the instructions above for current profile and Quick Setup tools.

![Stats controls in an earlier version of Settings](screenshots/settings-overview-v1.10.2.jpg)

![Layout controls in an earlier version of Settings](screenshots/layout-settings-v1.10.2.jpg)

![Appearance presets in an earlier version of Settings](screenshots/appearance-presets-v1.10.2.jpg)

</details>

</details>

## Archon reference snapshots — Retail only

Hover Crit, Haste, Mastery or Versatility to see an **Archon reference rating for
your specialization**, the snapshot date and a comparison with your current
rating when available.

Choose from the available datasets in Settings:

- **Mythic+:** the current key bracket or High Keys, across all dungeons.
- **Raid:** Normal, Heroic or Mythic, across all bosses.

The tooltip shows **Missing**, **Over** or **Matched** against the reference.
If WoW restricts the comparison during combat, cached values are marked
**Last known**. When no safe comparison is available, the reference remains
visible on its own.

**These are reference values, not stat caps or personalized gearing
recommendations.** Use simulations to evaluate upgrades for your own character.

Snapshots ship inside the addon and are not fetched live. Available datasets
depend on your specialization. When an Archon Normal or Heroic page is
unavailable, that spec's affected difficulty stays out of the selector, with no
old ratings or substitute difficulty shown for that selection. Mythic+ current-affix
routes use Archon's rolling 14-day sample. No companion app is required.

## Localization

The HUD, Settings, profile tools and tooltips support all current WoW client
languages in both builds. Leave the language on **Auto** to follow your WoW client, or select
another language in Settings.

Language and refresh rate are account-wide. HUD appearance and visible rows
follow your current character or Retail specialization's settings, or the active
account-wide setup.

<details>
<summary>View the language preview</summary>

![StatsPro localization preview across current Retail addon locales](screenshots/localization.png)

</details>

## Commands

| Command | Action |
|---|---|
| `/ss` or `/statspro` | Open Settings |
| `/ss show` | Show the HUD |
| `/ss hide` | Hide the HUD |
| `/ss toggle` | Toggle HUD visibility |
| `/ss help` | List available commands |
| `/statspro import` | Import compatible legacy SwiftStats settings into a new character, Retail specialization or account-wide profile |

<details>
<summary>Diagnostics and reset commands</summary>

| Command | Action |
|---|---|
| `/ss selftest` | Collect out-of-combat and combat diagnostic samples, then show a copyable report |
| `/ss selftest all` | Print existing StatsPro, DoYouNeedIt and ApplicantScout report summaries in chat |
| `/ss debug` | Print support information |
| `/ss reset` | Confirm and reset the settings currently in use; the warning identifies affected characters, Retail specializations or account-wide scope |
| `/ss wipe` or `/ss reset all` | Confirm and reset all profiles, assignments, role templates, account settings and saved positions |

</details>

Retail and WoW Forever use the same commands and aliases.
All commands also work with `/statspro`. Use it if `/ss` conflicts with another
command. To control visibility with a keybind, put `/ss toggle` in a macro and
bind it to a key.

## Moving from SwiftStats

StatsPro carries over compatible SwiftStats settings when both addons are loaded
on your first StatsPro login. If StatsPro has already started:

1. Enable SwiftStats and StatsPro together.
2. Log in and run `/reload`.
3. Run `/statspro import` and confirm.
4. Check the new `SwiftStats Import` profile, then disable or uninstall SwiftStats.

The import creates a new profile for the current character, including its Retail
specialization, or a new account-wide copy when that mode is active. Existing
StatsPro profiles, other assignments, account settings and the original SwiftStats
settings are preserved.

## Compatibility

- **Retail — Midnight:** 12.1.7.
- **WoW Forever:** the separate build includes the Forever stat catalog and per-character profiles.
- **Classic Era and other Classic branches:** not supported by either build.

Forever updates may change available APIs. For combat-stat problems, run
`/ss selftest` outside combat, fight a creature, then leave combat to collect the
report. `/ss debug live` identifies restricted values without printing them.

## Help, feedback, and development

Open a [GitHub issue](https://github.com/Antrakt92/StatsPro/issues) for bugs,
translation corrections or feature requests. Include your WoW build, StatsPro
version, client flavor (Retail or Forever), class/spec and steps to reproduce the
problem. Add a screenshot for
visual issues. For combat-stat or Archon-tooltip issues, include the output of
`/statspro debug live` from the affected state.

See [`CHANGELOG.md`](CHANGELOG.md) for release history and
[`CONTRIBUTING.md`](CONTRIBUTING.md) for developer setup and verification.

StatsPro is free to use. Optional support is available through
[Ko-fi](https://ko-fi.com/antrakt92) or
[GitHub Sponsors](https://github.com/sponsors/Antrakt92).

## Acknowledgements

- **[@tflo](https://github.com/tflo)** — product and UX feedback across stats,
  layout, settings, labels and gear presentation.
- **[TaylorSay](https://www.curseforge.com/members/taylorsay)** — author of
  [SwiftStats](https://www.curseforge.com/wow/addons/swiftstats), the MIT-licensed
  project that originally inspired StatsPro.
- **[LibSharedMedia-3.0](https://www.curseforge.com/wow/addons/libsharedmedia-3-0)** —
  font selection support.
- **[chenrylee](https://github.com/chenrylee)** — suggested sharing the font
  collection as a separate package ([issue #10](https://github.com/Antrakt92/StatsPro/issues/10)).

## More by Antrakt

| Addon | What it does |
|---|---|
| [Dungeon Pro](https://github.com/Antrakt92/DungeonPro) | Dungeon quest preparation and navigation for Forever beta. |
| [ApplicantScout](https://github.com/Antrakt92/ApplicantScout-Addon) | Warcraft Logs and RaiderIO for applicants and groups; Windows companion required. |
| [Do You Need It?](https://github.com/Antrakt92/Do-You-Need-It-) | Group loot comparisons, history and optional whispers for Retail and Forever beta. |

## License

You may modify and share my original work under the [Antrakt Attribution and CurseForge Rewards License 1.4](https://github.com/Antrakt92/StatsPro/blob/main/LICENSE) without asking first. Substantial reuse requires credit, a link to [StatsPro](https://www.curseforge.com/wow/addons/statspro) and a positive share of the derivative project's CurseForge Reward Points if it earns them. You choose the percentage; there is no fixed minimum. See the full license for exceptions and third-party terms.

SwiftStats-derived code remains MIT. [Third-party material](https://github.com/Antrakt92/StatsPro/blob/main/THIRD-PARTY-NOTICES.md) keeps its own terms.
