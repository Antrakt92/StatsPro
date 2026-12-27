<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/statspro.svg">
    <img src="docs/showcase/styles.gif" width="100%" alt="StatsPro for World of Warcraft Retail and Forever. The same HUD in Aurora, Runic, Arcane, Ember and Tactical.">
  </picture>
</p>

<p align="center">
  <strong>Keep your stats beside your action bars.</strong><br>
  Pick your stats, drag them into place and see what each one gives your character.
</p>

<p align="center">
  <a href="https://github.com/Antrakt92/StatsPro/releases/latest"><strong>Download Retail</strong></a>
  · <a href="https://www.curseforge.com/wow/addons/statspro/files/all?page=1&amp;pageSize=20&amp;gameVersionTypeId=88568&amp;showAlphaFiles=hide"><strong>Download Forever</strong></a>
  · <a href="https://www.curseforge.com/wow/addons/statspro">CurseForge</a>
  · <a href="https://addons.wago.io/addons/statspro">Wago</a>
</p>

<p align="center">
  <a href="#getting-started">Quick start</a> · <a href="#video-tour">Video</a> · <a href="#gallery">Gallery</a> · <a href="#languages-and-fonts">Languages &amp; fonts</a> · <a href="#faq">FAQ</a> · <a href="#commands">Commands</a> · <a href="#detailed-features">Full guide</a>
</p>

## Start with your own HUD

Open `/ss` outside combat. In **My HUD**, click **Add stats** and search for a row.
Drag it into place. In **Appearance**, hover to preview a style on your HUD
and click the one you want. **Stats** has the full list and color controls.
Click **Apply** to save all your edits together or **Discard** to start over.

<table>
  <tr><th width="50%">Retail · Try Arcane</th><th width="50%">Forever · Try Runic</th></tr>
  <tr><td align="center"><img src="screenshots/preview/retail-presets.png" alt="Hovering over Arcane changes the four stats in HUD Preview" width="430"></td><td align="center"><img src="screenshots/preview/forever-presets.png" alt="Eight styles in the gallery with Runic previewed on a Forever character" width="430"></td></tr>
</table>

*English screenshots from StatsPro 2.2.0 in WoW Addon Preview with sample characters.
The Split animation replays the pointer movement recorded in the editor.*

## Make room for the fight

On Retail, type `/statspro` outside combat. In **My HUD**, choose **Split**.
Drag **Haste** and **Vers** across to the side panel, then click **Apply**.
Each side keeps its own alignment.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="screenshots/preview/retail-split-editor.png">
    <img src="docs/showcase/split.gif" width="520" alt="Moving Haste and Vers to the side panel leaves Crit and Mastery on the main panel.">
  </picture>
</p>

Prefer one line? Choose **Horizontal** and raise **Max width** until all four stats fit under your bars.

<p align="center"><img src="screenshots/preview/retail-horizontal.png" alt="Four secondary stats in a horizontal Aurora HUD" width="840"></p>

<details>
<summary><strong>See the Split editor and both panels in HUD Preview</strong></summary>

<p align="center"><img src="screenshots/preview/retail-split-editor.png" alt="Vers selected on the side panel of the Retail Split editor next to HUD Preview" width="690"></p>

</details>

<details>
<summary><strong>See how to rename a row and align its column</strong></summary>

Type `/ss edit` outside combat to work directly on your HUD.

<p align="center"><img src="screenshots/preview/retail-edit-bar.png" alt="Edit HUD toolbar with Layout, Reset Layout, Undo, Discard and Apply" width="479"></p>

Right-click **Crit** and choose left alignment for names. Click **Rename**,
type **Critical Strike** and press Enter. Drag the numbered handle to widen
the column, then click **Apply**.

<table>
  <tr><th width="50%">After renaming</th><th width="50%">Right-click menu for Crit</th></tr>
  <tr><td align="center"><img src="screenshots/preview/retail-custom-label.png" alt="Critical Strike spelled out in a wider, left-aligned name column" width="332"></td><td align="center"><img src="screenshots/preview/retail-row-tools.png" alt="Right-click controls for the Crit label, color, number format and alignment" width="293"></td></tr>
</table>

</details>

### Tank in a dungeon, gear check in town

In **My HUD → Auto rows for this profile**, choose **Tank** for dungeons and
**Gear** for rest areas. Click **Apply** and close Settings. Your HUD switches
rows as you travel. The editor still shows the rows saved in your profile.

## What does that number mean?

<table>
  <tr><th width="50%">Retail · Archon comparison</th><th width="50%">Forever · Stat breakdown</th></tr>
  <tr><td align="center"><img src="screenshots/preview/retail-archon.png" alt="Haste on an Arms Warrior, 930 rating against a Mythic+ reference of 1008" width="302"></td><td align="center"><img src="screenshots/preview/forever-agility.png" alt="Attack power, armor, crit and dodge from Agility in Forever" width="377"></td></tr>
</table>

**Retail** compares your rating with an Archon snapshot for your specialization.
In this example, the Warrior has 930 Haste, 78 below the Mythic+ reference of 1008.
Hold Shift for all four ratings when a complete reading is available.

**Forever** shows what your current stats contribute. Here, 20 Agility gives
40 ranged attack power. Hover the resulting stat to see the sources the
client can confirm.

## Video tour

[**Watch the 90-second tour**](https://www.youtube.com/watch?v=mFfk5EBAfqQ) ·
[Split panels](https://www.youtube.com/watch?v=mFfk5EBAfqQ&t=15s) ·
[Fonts](https://www.youtube.com/watch?v=mFfk5EBAfqQ&t=44s) ·
[Forever stats](https://www.youtube.com/watch?v=mFfk5EBAfqQ&t=55s) ·
[Retail gear comparison](https://www.youtube.com/watch?v=mFfk5EBAfqQ&t=73s)

The video shows StatsPro 2.1 in WoW Addon Preview. The **Layout** tab is now called **My HUD**.

## Languages and fonts

In **Appearance**, hover over a language to preview the translation on your HUD.
Choose a language or **Auto** to follow your game, then click **Apply**.
The language setting covers your whole account.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="screenshots/preview/retail-flat.png">
    <img src="docs/showcase/languages.gif" width="840" alt="The same four stats in all 11 language options, typeset with the HUD labels from WoW Addon Preview.">
  </picture>
</p>

**English** · Deutsch · Español (España) · Español (Latinoamérica) · Français ·
Italiano · Português (Brasil) · 한국어 · Русский · 简体中文 · 繁體中文

In **Appearance → Font**, hover to try a typeface and click its star to pin
it at the top. The list shows fonts that can display the selected language.
[Antrakt Fonts](https://www.curseforge.com/wow/addons/antrakt-fonts) adds
the shared collection to both clients.

## Gallery

### Five ways to arrange the same stats

Here’s one Forever tank in the Studio theme. Keep a single list, group it
by category, split it around your action bars or use the space beneath them.

<table>
  <tr><th width="50%">Flat · one list</th><th width="50%">Sectioned · grouped by category</th></tr>
  <tr><td align="center"><img src="screenshots/preview/forever-flat.png" alt="Tank stats in one list" width="262"></td><td align="center"><img src="screenshots/preview/forever-sectioned.png" alt="Tank stats grouped by character, utility, defense and gear" width="262"></td></tr>
</table>

<details>
<summary><strong>See Split, Grid and Horizontal on the same character</strong></summary>

<table>
  <tr><th width="50%">Split · main panel</th><th width="50%">Split · side panel</th></tr>
  <tr><td align="center"><img src="screenshots/preview/forever-main.png" alt="Strength, Stamina and Movement Speed in the main panel" width="253"></td><td align="center"><img src="screenshots/preview/forever-side.png" alt="Defensive stats and gear costs in a separate panel" width="201"></td></tr>
</table>

In `/ss edit`, right-click the **Dodge** value on the side panel. You can align the
values, hide the row or move it back to the main panel.

<table>
  <tr><th width="50%">Selecting a value</th><th width="50%">Moving the row</th></tr>
  <tr><td align="center"><img src="screenshots/preview/forever-selected.png" alt="Dodge selected on the Forever side panel with the values handle visible" width="203"></td><td align="center"><img src="screenshots/preview/forever-row-tools.png" alt="Dodge value alignment and the option to move it to the main panel" width="286"></td></tr>
</table>

**Grid** pairs the rows in two columns and falls back to one if space runs out.

<p align="center"><img src="screenshots/preview/forever-grid.png" alt="Two-column Tank layout in Studio" width="537"></p>

**Horizontal** balances rows automatically. Set **Max width** to choose where they wrap.

<p align="center"><img src="screenshots/preview/forever-horizontal.png" alt="All ten Tank stats in a horizontal strip" width="892"></p>

</details>

<details>
<summary><strong>Compare Compact layouts in Retail</strong></summary>

<table>
  <tr><th width="50%">Flat</th><th width="50%">Sectioned</th></tr>
  <tr><td align="center"><img src="screenshots/preview/retail-flat.png" alt="Compact Aurora HUD with both rating and percentage" width="234"></td><td align="center"><img src="screenshots/preview/retail-sectioned.png" alt="Four secondary stats under the Offensive heading" width="287"></td></tr>
</table>

**Grid** keeps ratings and percentages together.

<p align="center"><img src="screenshots/preview/retail-grid.png" alt="Two-column Aurora layout" width="484"></p>

</details>

### Find a look you like

Choose **Appearance → All styles** and hover over any of the **26 themes**
to try it on your HUD. Click to keep a style in your draft. Save two favorites
in **A** and **B** to switch between them on any character.

<details>
<summary><strong>See Tactical, Dashboard and Runic on the HUD</strong></summary>

**Tactical** puts a bar behind each supported percentage.

<p align="center"><img src="screenshots/preview/retail-tactical.png" alt="Tactical percentage bars behind secondary stats" width="462"></p>

**Dashboard** separates the rows into tiles.

<p align="center"><img src="screenshots/preview/retail-dashboard.png" alt="Dashboard with a separate background for each stat" width="482"></p>

**Runic** adds a gold border to the panel.

<p align="center"><img src="screenshots/preview/forever-runic.png" alt="Gold trim on a Runic grid with stats, durability and repair cost" width="616"></p>

</details>

### From a starting preset to your own HUD

<details>
<summary><strong>Quick Setup on both clients</strong></summary>

<table>
  <tr><th width="50%">Retail · Compact, DPS and Tank</th><th width="50%">Forever · five role presets</th></tr>
  <tr><td align="center"><img src="screenshots/preview/retail-quick-setup.png" alt="Compact, DPS and Tank in Quick Setup with a preview of the four Compact stats" width="410"></td><td align="center"><img src="screenshots/preview/forever-quick-setup.png" alt="Tank in Quick Setup with Layout and style expanded and Studio selected" width="410"></td></tr>
</table>

</details>

<details>
<summary><strong>Choose stats, drag rows and adjust the grid</strong></summary>

Use **Stats** to find a row or change its color. Switch to **My HUD** to place it.

<table>
  <tr><th width="50%">Forever · Stats</th><th width="50%">Retail · My HUD</th></tr>
  <tr><td align="center"><img src="screenshots/preview/forever-stats.png" alt="Stats with search, Only enabled, role presets and color swatches" width="410"></td><td align="center"><img src="screenshots/preview/retail-layout.png" alt="My HUD with Flat selected, alignment controls and row and column spacing" width="410"></td></tr>
</table>

Choose **Grid** and click **Add stats**. Change the spacing between rows
and columns while you watch the preview.

<p align="center"><img src="screenshots/preview/retail-add-stats.png" alt="Grid with Add stats open, a Hidden rows filter and a live two-column preview" width="730"></p>

</details>

<details>
<summary><strong>Switch rows by activity and save profiles</strong></summary>

<table>
  <tr><th width="50%">Forever · Auto rows</th><th width="50%">Retail · Profiles and sharing</th></tr>
  <tr><td align="center"><img src="screenshots/preview/forever-auto-rows.png" alt="Tank rows for dungeons and Gear for rest areas with the Dungeon preview selected" width="410"></td><td align="center"><img src="screenshots/preview/retail-profiles.png" alt="Profiles and sharing for an Arms Warrior" width="410"></td></tr>
</table>

Save up to 12 named combinations of rows, layout and appearance in **My setups**.
These six names are examples you can use for your own character.

<p align="center"><img src="screenshots/preview/retail-my-setups.png" alt="Six saved setups named for different activities" width="511"></p>

</details>

<details>
<summary><strong>Trace melee crit back to Agility in Forever</strong></summary>

In the same example, Agility contributes 5 percentage points to the
character’s 6.84% melee crit chance.

<p align="center"><img src="screenshots/preview/forever-crit.png" alt="Agility contribution to melee critical strike chance" width="377"></p>

</details>

## Installation

<img src="screenshots/logo.png" width="48" height="48" align="left" alt="The mint SP icon in the AddOns list">

Install through [CurseForge](https://www.curseforge.com/wow/addons/statspro)
or [Wago](https://addons.wago.io/addons/statspro), choosing the build for your client.
For a manual install, download the packaged addon ZIP for your client and
extract its `StatsPro` folder into `Interface/AddOns`. On GitHub, find that ZIP
under **Assets**.

| Client | Packaged download | Release history |
|---|---|---|
| Retail: Midnight | [Latest Retail release](https://github.com/Antrakt92/StatsPro/releases/latest) | [Retail changelog](CHANGELOG.md) |
| WoW Forever | [Forever files on CurseForge](https://www.curseforge.com/wow/addons/statspro/files/all?page=1&pageSize=20&gameVersionTypeId=88568&showAlphaFiles=hide) | [Forever changelog](CHANGELOG-FOREVER.md) |

Retail and Forever update independently. Classic Era and other Classic branches
are unsupported. For a manual install, add the matching [Antrakt Fonts](https://www.curseforge.com/wow/addons/antrakt-fonts) package for the full typeface collection.

## Getting started

1. Choose a role in Quick Setup. To reopen it, close Settings and type `/ss setup` outside combat.
   Retail offers **Compact**, **DPS** and **Tank**. Forever offers **Compact**,
   **Physical**, **Caster**, **Healer** and **Tank**.
2. Expand **Layout and style** to see how each option looks. Choose **Use this setup** to
   start playing or **Apply & edit HUD** to place the panels on your screen.
3. In the HUD editor, grab any part of an unlocked panel to move it.
   Click **Apply** to save its position, then **Done** to return to play.
4. Type `/ss` or `/statspro` to open Settings. In **My HUD**, you can lock
   panel positions and edit the rows at any time outside combat.

To use one setup across all your alts, open **Profiles...** and choose
**Use these settings everywhere...**. Separate character/spec setups remain
available if you prefer.

Outside combat, you can also right-click the HUD to open Settings.
On **My HUD**, click **Add stats** and start typing. For the full list, open
**Stats** and search by name, a custom label or an abbreviation like `iLvl`.
**Only enabled** filters the list to your selections. You can also open
**Role presets** or return to **Quick Setup** from this tab.

Changes travel with you across all three tabs and **Edit HUD**. Try a new
font, move a panel and turn a row on, then click **Apply** once. **Undo**
steps back one edit. **Discard** returns to the saved HUD.

<details>
<summary><strong>Shared fonts and language support</strong></summary>

Both builds use [Antrakt Fonts](https://github.com/Antrakt92/AntraktFonts) for
Antrakt UI Sans and the additional font collection. Install a build that includes
Antrakt UI Sans for the same client. If the collection is unavailable, StatsPro
uses the available game fonts. Open **Appearance → Font** for collection details.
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

</details>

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
role keeps your appearance and custom colors unless you also pick a theme.

All five Forever presets include movement speed, durability and repair cost, with
**Hide Zero** enabled. Compact, Caster and Healer include an adaptive
**Mana Regen / 5 sec** row for classes that use mana. With that five-second row
on its own, it switches to the casting rate in combat and returns to the normal
rate afterward.

The start screen offers five layouts and five starter styles. Click any
combination to see it with your character’s current stats. Both **Use this setup**
and **Apply & edit HUD** save your choices to the active profile. If the HUD
is hidden, type `/ss show` to enable editing. Choosing **Split** with Retail
**Compact** adds Item Level so the second panel has something to show.
Close the window or press Escape to keep your current settings. The welcome
window opens automatically only once. To try it again, close Settings and
type `/ss setup` outside combat.

In **Quick Setup**, expand **Layout and style** and try the eight collections
of rows, layout and appearance. Hover over a collection to try it, then click
to keep the preview open. Use **Keep my stats** to pair the new layout and
colors with your own rows, or pick a role. Applying a collection keeps your
scale and panel positions and updates the active profile, including an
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

Hover **Durability** on either client to see average durability and your most
worn slot. The tooltip includes the repair total when repair tracking is on and
the scan is complete. On Forever, hover a regeneration row to compare the
available rates in the same units as the HUD. Hover a Forever crit row to
see what Agility or Intellect contributes. A separate rating bonus appears
only when the client provides one for that attack type.

## Layouts

- **Flat** shows your chosen rows in one list.
- **Sectioned** groups rows under category headings.
- **Split** gives you two panels with independent positions and alignment.
- **Horizontal** places stats side by side. **Max width** controls wrapping.
  **Max height** fits the whole block into a shorter space by packing more
  stats per line and scaling the text if needed. If the text feels small,
  move one or both sliders all the way left to **Auto**.
- **Grid** pairs stats in two columns, falling back to one on narrow screens.

Choose a mode at the top of **My HUD**. Open **Add stats** to search and
toggle rows. Drag a result into position. Select **Hidden rows** to arrange enabled stats
that have no visible reading yet.

Drag a row by its name or background. The highlighted gap shows where it will
land. Hold **Ctrl** to select several rows or
**Shift** to select a range. In **Split**, drop the selection on the other panel
to move it there. A dash in a category checkbox means its rows are split.
Moving a row across groups in **Sectioned** changes the order of whole groups.

Click a row to see its controls above the list. Click the pencil or
double-click the name, edit it and press **Enter**. Clear the name to restore
the original label. If a custom name uses a different alphabet, StatsPro looks
for a compatible font for that name and keeps your chosen HUD font.

Hover over a color swatch to see which stats share that color.
Click it to try a new color, then confirm in the picker and choose
**Apply** to save.

Use the visibility menu to show a row only in raids or during combat.
Durability and repair can appear only when gear is damaged. If a form is
available, choose **Current form** to associate the row with it. Changing
form or entering combat leaves the active profile intact.

On Retail, enable both **Show Rating** and **Show Percentage** to choose a
format for each supported row. Click **123|%** to cycle between percentage,
rating and both. Turning off either global column overrides these choices
until you turn it back on.

Click a name, a number or a column heading to reveal its three alignment
buttons. In Split, each panel keeps its own alignment. Use the gap sliders
to adjust spacing.
In Flat, Sectioned and Split, drag a number sideways to adjust its position.
Horizontal and Grid place cells automatically.

Click **Edit HUD** or type `/ss edit` to move Settings out of the way.
Select a stat directly on the HUD to change its name or color. Click a number
to align its column. In Retail, you can also switch between rating, percentage
or both on supported rows.

In Flat, Sectioned or Split, select a column and drag the numbered handle
to set its minimum width. Near the bottom of the screen the handle appears
above the panel. Right-click it to restore automatic sizing. Longer values
can still widen a column. Repair cost always sizes itself. Horizontal and Grid use automatic spacing.
Right-click a HUD row in the editor to hide it or move it to the other
panel in Split mode.

To reorder individual rows, go to **My HUD** and drag a row to the insertion
line in the list. Double-click a name there to rename it. Press Enter to
confirm or Escape to cancel.

Drag anywhere on an unlocked panel to move it. Guides appear near
the center of the screen and at matching edges or centers of the other Split
panel. Release to snap into place or hold Shift to move freely. In the editor,
click **Apply** to save the position. Locking the position still lets you edit rows.

Use **Apply** or **Discard**, then **Done** to return to play.
Click **Layout** or press Escape to return to Settings with your draft intact.
You can also edit rows on an unlocked HUD with **My HUD** open, or in the
side preview when there's room.
During combat, the regular HUD returns and editing pauses.
On narrow screens, Horizontal and Grid show a compact preview above the list.

**Undo** reverses the last edit. Use **Redo** to restore it.
**Reset Layout** clears custom placement, column widths, names, formats,
row styles, goals and visibility rules. **Apply** saves the draft, including scale,
colors and value settings. **Discard** reverts the draft, as does closing Settings.
Under **My HUD → Account**, enable **Show stat changes** to briefly see gains
and losses next to supported rows. A change from 16% to 19% displays as
**+3.0%**. When space is tight, the row itself lights up. The comparison
restarts after a restricted reading. **Reduce motion** removes the fade.
Both options and the refresh interval take effect across your account.

Open **My HUD → Auto rows for this profile** to choose separate rows for the
open world, dungeons, raids, battlegrounds and arenas, or rest areas.
For example, select **Gear** for rest areas and **Copy current rows** for raids.
The copy remembers which stats you enabled at that point. Choose **Profile
rows** to follow the profile again. You can also lower the HUD opacity outside
combat. Apply and close Settings to see the automatic selection. The editor
always shows your underlying profile. These choices stay local to the profile.

Preview automatic rows for each location with combat on or off. The preview
explains which rules apply and uses your current gear and form.

In **Row style**, give a stat a bar, ring, icon or card. Set a target in the
row’s units or use **Change** to follow a single stat. Ctrl-click to select
individual rows or Shift-click for a range. Use **Copy style** and **Paste
style** to reuse the look. **Align to grid** removes cell offsets in Flat,
Sectioned and Split. In an unlocked Split layout, **Mirror** places the other panel
across the screen. Click **Apply** to keep both positions.

Panels grow downward as rows appear, with rating and percentage columns aligned.
Fresh and reset panels have a transparent background; add a darker backing in
**Appearance** for more contrast. When unlocked, temporary outlines and drag
handles help you position them.

### Focus and comparison

In **My HUD**, choose Alt, Ctrl or Shift as your **Focus key** to see stat
details outside combat. **Hover only** is the default. Retail highlights
available Archon comparisons. Forever highlights confirmed links between
stats, even across Split panels.

With the HUD visible outside combat, type `/ss compare` or open **Compare stats**
on the **Stats** tab. Check **Before**, **Now** and **Change** against the opening
values or the last gear swap when available. Save up to four named snapshots
per character (per specialization in Retail). Buffs count too. Enable
**Show stat changes** for a short summary after swapping gear.

## Profiles and appearance

Open **Profiles** to browse characters and, in Retail, their specializations.
Selecting a card shows its details and keeps your active assignment intact.

Use **Profiles → My setups → Save as** to keep a named copy of your current
settings. You can save up to 12 setups, for example one for PvP and one for
raiding. Select a saved name to apply it, update it or delete the saved copy.
Applying a setup keeps your character and specialization assignments.

### One setup for all your characters

StatsPro remembers settings for each character and specialization in Retail,
and for each character in Forever. Forever does not switch profiles automatically
when talents change.

For the same HUD on every alt, open **Profiles...**, select the setup
you want and choose **Use these settings everywhere...**. This creates an
account-wide copy for all existing and future characters, including Retail
specializations.

**Return to specialization settings...** in Retail, or **Return to character
settings...** in Forever, restores your previous assignments.
The account-wide setup stays saved, so **Use account-wide settings...** can
activate it again later.

### Copy or share a setup

In **Profiles & sharing**, copy **Stat and gear settings**, **Layout settings**,
**Appearance settings** or **All settings** from another character or Retail
specialization. You can also share one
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

Use **Appearance → All styles → Share design** to send colors, text size, outline
and opacity between Retail and Forever. Preview the design before applying it.
Your font face, rows and panel layout stay in place. Full profile codes still
require the same game client.

Changes to font, text size, outline and background are visible on the HUD as
you adjust them on **Appearance**. A font coverage warning offers a shortcut
to compatible fonts for the selected language. Language applies to the whole
account.

Start with four recommended styles or open **All styles** to compare all
26 sample HUDs. **Tactical** shows a bar behind supported percentages
from 0 to 100. **Dashboard** gives each row a separate background. **Runic**
uses gold trim, while **Class crest** picks up your class color.

Hover over a card to try it on your HUD. Move away
to restore your current look, or click to keep the preview until you apply or cancel it.
Changing its styling manually switches to Custom and removes the theme's
decorative trim. **Apply** and **Discard** stay
at the bottom of the window as you scroll.

Use **Save style** to store your current look or a selected preview in **A**
or **B**. Click the swatches to compare the two looks on your HUD. Click
**Apply** to keep one. Replacing a saved look takes a second click.
Both slots are available to other characters on the same account and client.

Appearance themes change presentation while keeping your chosen stats, layout,
scale and panel positions. They apply to the current character or Retail
specialization's settings, or the active account-wide setup. Settings remembers
your tab and scroll position during the game session.

</details>

## Archon reference snapshots — Retail only

Hover Crit, Haste, Mastery or Versatility to see an **Archon reference rating for
your specialization**, the snapshot date and a comparison with your current
rating when available. The two bars share a scale so you can compare
their lengths directly.

Choose from the available datasets in Settings:

- **Mythic+:** the current key bracket or High Keys, across all dungeons.
- **Raid:** Normal, Heroic or Mythic, across all bosses.

**Difference** is your rating minus the reference. Hold **Shift** to see
all four ratings together when the client provides a complete sample.
If WoW restricts the comparison during combat, cached values are marked
**Last known comparison**. When no safe comparison is available, the reference remains
visible on its own.

**Use these ratings for context.** The sample describes other players in your
specialization. Simulate your own character to compare upgrades.

Snapshots ship inside the addon and are not fetched live. Available datasets
depend on your specialization. When an Archon Normal or Heroic page is
unavailable, that spec's affected difficulty stays out of the selector, with no
old ratings or substitute difficulty shown for that selection. Mythic+ current-affix
routes use Archon's rolling 14-day sample. No companion app is required.

## Localization

The [11 language options](#languages-and-fonts) translate the HUD, Settings,
profile tools and tooltips in both builds. Language, motion and refresh rate are account-wide.
Your active profile controls the HUD appearance and visible rows.

## FAQ

**How do I reopen the welcome screen?**<br>
Close Settings and type `/statspro setup` outside combat. Preview a role,
layout and style before applying them to your active profile.

**Why did a row disappear?**<br>
Type `/statspro show` if the whole HUD is hidden. For a single stat, check
**Hide Zero Values**, the row’s visibility rule and **Auto rows for this profile**.
Choose **Profile rows** for the current activity to use the rows from your editor.

**How do I move just one panel?**<br>
Type `/statspro edit` outside combat and drag the unlocked panel by a label,
number or gap. Hold Shift to move freely. Click **Apply** to keep the new position,
then **Done** to return to play.

**Can I share a layout without changing my friend’s colors?**<br>
Open **Profiles... → Export / import profile...** and send your profile string.
Your friend can select just **Layout settings** in the import preview. Both players
need the same client edition. The `/statspro import` command
is for [SwiftStats settings](#moving-from-swiftstats).

**Can I use the same setup on my alts?**<br>
Choose **Profiles... → Use these settings everywhere...**. You can also keep
separate character profiles and, on Retail, separate profiles by specialization.

**Why do I see fewer fonts than in the tour?**<br>
Check that the [matching font package](#installation) is installed and enabled.
Only compatible fonts appear for your language. If the package is missing,
StatsPro uses game fonts and remembers your choices and favorites.

## Commands

| Command | Action |
|---|---|
| `/ss` or `/statspro` | Open Settings |
| `/ss edit` | Edit rows on the HUD or return to My HUD outside combat |
| `/ss setup` | Reopen the start screen outside combat with Settings closed |
| `/ss collections` | Open Quick Setup with Collections expanded outside combat with Settings closed |
| `/ss compare` | Compare visible stats and save snapshots outside combat |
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
on your first StatsPro login. To import settings later, follow these steps.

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

For the full release history, see [`CHANGELOG.md`](CHANGELOG.md) for Retail
or [`CHANGELOG-FOREVER.md`](CHANGELOG-FOREVER.md) for Forever. See
[Contributing](CONTRIBUTING.md) for developer setup and verification.

[![Build and package checks](https://github.com/Antrakt92/StatsPro/actions/workflows/checks.yml/badge.svg?branch=main)](https://github.com/Antrakt92/StatsPro/actions/workflows/checks.yml)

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
| [ApplicantScout](https://github.com/Antrakt92/ApplicantScout-Addon) | Check Warcraft Logs and RaiderIO for applicants and groups with the Windows companion. |
| [Do You Need It?](https://github.com/Antrakt92/Do-You-Need-It-) | Compare group loot, review roll history and send optional whispers. |

More projects: [Nexus Mods](https://www.nexusmods.com/profile/Antrakt92) · [GitHub](https://github.com/Antrakt92) · [Ko-fi](https://ko-fi.com/antrakt92).

## License

You may modify and share my original work under the [Antrakt Attribution and CurseForge Rewards License 1.4](https://github.com/Antrakt92/StatsPro/blob/main/LICENSE) without asking first. Substantial reuse requires credit, a link to [StatsPro](https://www.curseforge.com/wow/addons/statspro) and a positive share of the derivative project's CurseForge Reward Points if it earns them. You choose the percentage; there is no fixed minimum. See the full license for exceptions and third-party terms.

SwiftStats-derived code remains MIT. [Third-party material](https://github.com/Antrakt92/StatsPro/blob/main/THIRD-PARTY-NOTICES.md) keeps its own terms.
