# Changelog

## 2.5.10 - 02-Jan-2027 — Archon stat target refresh

- Updated Retail Mythic+ and raid stat targets from the January 2 Archon check.

## 2.5.9 - 01-Jan-2027 — HUD, profile and repair fixes

- Updated Retail Mythic+ and raid stat targets from the January 1 Archon check.
- Kept HUD panels within the screen as the game window settles, preserved each Split panel's position while zooming, and restored the original position when cancelling a preview.
- Kept profile edits and Archon comparisons in sync when a specialization loads late or changes. Fixed stale edit indicators and kept role templates separate when resetting the current character.
- Made Settings keep drafts and typed names when switching panels or loading fonts. Font activation waits for unsaved edits, and font guidance and confirmation dialogs respect combat and other open dialogs.
- Made Stats Search and visibility hints follow the current area and selected columns, and kept explicit preset choices through class information changes.
- Fixed Retail Critical Strike fallback totals and kept repair prices visible as gear loads, with late corrections applied when the game confirms them.

## 2.5.8 - 31-Dec-2026 — Archon stat target refresh

- Updated Retail Mythic+ and raid stat targets from the December 31 Archon check.

## 2.5.7 - 30-Dec-2026 — Archon stat target refresh

- Updated Retail Mythic+ and raid stat targets from the December 30 Archon check.

## 2.5.6 - 29-Dec-2026 — Archon stat target refresh

- Updated Retail Mythic+ and raid stat targets from the December 29 Archon check.

## 2.5.5 - 28-Dec-2026 — Archon stat target refresh

- Updated Retail Mythic+ and raid stat targets from the December 28 Archon check.

## 2.5.4 - 27-Dec-2026 — HUD editing, gear changes and stat comparisons

### Gear and stats

- After a gear swap, Repair shows a dash while the price is uncertain. It no longer shows the previous item's cost, a partial bill or a misleading zero. Compare also skips unconfirmed durability readings.
- If the game reports a base stat and buffs without the final value, the HUD keeps the last confirmed reading. Compare leaves that stat out of a new snapshot until the total is available.
- Archon targets wait for a valid specialization when the game is still loading your character.
- Fixed very large values displaying as negative numbers and small percentages showing a minus sign when rounded to zero.

### Editing your HUD

- If combat interrupts a drag, the panel returns to its previous position. Right-clicking a row as combat starts can no longer open Settings.
- In narrow windows, Horizontal and Grid previews now use the HUD's style and visibility rules. Hidden rows stay available for editing.
- Unsaved font, language and theme changes pause during combat and return afterwards for the same profile. Using `/ss show` or `/ss hide` during that pause takes priority over an earlier visibility edit.
- Moving a slider back to its starting value keeps the selected theme. Undo and Apply preserve custom row colors alongside font changes. If Apply fails, StatsPro keeps the layout and appearance edits together.
- Percentages fit in the Quick Setup style samples on smaller screens.

### Settings and profiles

- Escape closes the active picker first. Returning to Compare keeps the snapshot name you were typing.
- Pasted searches now handle nonbreaking spaces and invisible separators consistently in Stats, Add stats and the settings search.
- New profile names, row labels and snapshot names need a visible character. Existing saved names remain accessible.
- If Antrakt UI Sans cannot load, StatsPro explains why it switched to a fallback font and remembers your selection.
- Fixed a Lua error in `/ss debug routing` with Compare open or stat change tracking enabled. Self-test reports also handle invalid readings more reliably.
- Updated the guide to show where to find Compare on the Stats tab and how to open Collections with `/ss collections`.

## 2.5.3 - 27-Dec-2026 — Archon stat target refresh

- Updated Retail Mythic+ and raid stat targets from the December 27 Archon check.

## 2.5.2 - 26-Dec-2026 — Independent HUD resize handles

### Resizing the HUD

- In Flat, Sectioned, Split and Grid, drag the side handle to change the gap between stat names and values. Drag the bottom handle to change the gap between rows. Drag the corner to scale the whole HUD, including the text.
- In Split, you can adjust spacing on each panel separately. The corner still scales both panels together.
- In Horizontal, the side and bottom handles set the maximum width and height. Dragging again now starts from the limit you set, even when the stats take up less space.
- Hover over a handle to see what it changes. The editor shows the current value while you drag. Right-click a handle to reset just that setting. Spacing handles disappear when there is no gap to adjust.
- Fixed a handle jumping to the opposite edge when changing the spacing of a right-anchored panel.
- If the game misses the mouse release or the screen size changes during a column resize, the editor restores the previous width.

Thanks to Corus for spotting that all three handles changed the scale in the same way.

## 2.5.1 - 26-Dec-2026 — Archon stat target refresh

- Updated Retail Mythic+ and raid stat targets from the December 26 Archon check.

## 2.5.0 - 26-Dec-2026 — Font comparison and more reliable gear readings

### Fonts and labels

- With **Antrakt Fonts 1.4.0** or later, Shift-click the **Font** arrow in **Appearance** to compare two fonts side by side. Start with your current size and outline, search by name or filter by favorites.
- Choose **Set as A** for the first font and select a second font for **B**. Click **Apply** in the comparison window to try B on your HUD, then **Apply** in StatsPro to save it. A regular click on the arrow opens the usual list, which also works without the comparison window.
- The list respects language support reported by Antrakt Fonts. A renamed stat that mixes writing systems can use a fallback font for its label alone. Other rows and values keep their font.
- An older comparison window can no longer apply a choice after you switch profiles, change language or refresh the font list. Selecting a font is blocked in combat.

### Durability and repair costs

- After a gear swap, **Compare stats** skips unconfirmed durability readings so the old item's condition cannot end up in a new snapshot. You can save the new reading as soon as it is ready, even if the repair price is still loading.
- Repair costs update when a delayed price arrives, even after the initial retries. Removing an item or equipping one without durability no longer keeps the rest of your gear out of comparisons.
- Average durability now turns yellow at exactly 30% and green at exactly 60%.

### Settings and profiles

- The profile import box keeps keyboard focus when you type, edit or paste a long code in several parts.
- If a list changes under the pointer during a click or drag, **Settings** search and **Add stats** no longer act on a different result.

## 2.4.0 - 25-Dec-2026 — HUD editing and settings search

### HUD editing and setup

- My HUD, Stats and Appearance share one draft. Switch between tabs without losing edits, see how many changes are pending, and choose whether to apply or discard them when you close Settings.
- Search for a stat or setting from the title bar. Hidden rows explain which rule or switch is hiding them and can take you to that control. Adding one stat from a disabled group leaves the other rows off.
- Hold **Before** to compare your draft with the saved HUD using current readings. Drag a corner to resize a panel or adjust wrapping in Horizontal mode. Supported controls can be reset individually.
- Quick Setup previews what each collection would add or remove. You can apply a collection in one step, with confirmation when the profile is shared.

### Readability and reliability

- Stat details explain character modifiers, rating gains and personal goals. Gear and buff change indicators follow the correct stat when rows move. Comparisons skip interrupted or invalid readings.
- HUD positions hold more reliably through resizing, scaling and Undo. Mixed-script labels and translated controls are easier to read, and profile dialogs clarify when changes are shared.
- Updated Mythic+ and raid stat targets from the December 25 Archon check.

## 2.3.15 - 24-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 24 Archon check.

## 2.3.14 - 23-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 23 Archon check.

## 2.3.13 - 22-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 22 Archon check.

## 2.3.12 - 21-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 21 Archon check.

## 2.3.11 - 21-Dec-2026 — More reliable Crit comparisons and HUD edits

### Critical strike and Archon

- When melee, ranged and spell Crit differ, the rating now follows the highest chance shown on the HUD. Settings, the Shift overview and diagnostics use the same attack type, including during specialization changes.
- If a full Crit chance cannot be calculated from an Archon target, StatsPro keeps the rating comparison without comparing a partial bonus to your total chance.

### HUD and gear

- Quick Setup and HUD Preview stay steadier as numbers change width. Icons line up with their rows again after font or scale changes.
- When Repair disappears, the remaining rows and tooltips close the gap, even in a custom order. Empty section headings disappear too.
- After a gear swap, durability and repair cost catch up if WoW returns the item, its condition and the final price at different times.

### Profiles and editing

- If Apply fails, your saved layout stays intact. The draft and its Undo history stay open so you can adjust it and try again.
- StatsPro protects existing profiles when an old or missing version marker suggests a fresh setup. It also checks that migrations and edits will fit when you next log in.
- Exporting a profile or sharing a design keeps the colors you see, even if an older profile stored them as text or out-of-range values.
- Dragging Refresh Rate takes one Undo. Color swatches follow the picker while the HUD updates and stay in sync after Undo or Discard.
- Settings that cannot be changed in combat are dimmed until combat ends. You can still search for stats.

## 2.3.10 - 19-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 19 Archon check.

## 2.3.9 - 18-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 18 Archon check.

## 2.3.8 - 17-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 17 Archon check.

## 2.3.7 - 16-Dec-2026 — Steadier HUD previews and gear updates

### HUD and preview

- Quick Setup and HUD Preview keep rows steady when a value changes by one digit or the repair price changes slightly.
- The HUD and editor now fit the same screen area after you resize the game window or change the UI scale, even if you were dragging a panel.

### Gear

- Durability and repair cost update when WoW takes a moment to load a gear swap, including swaps between two copies of the same item. An old price or a temporary zero can no longer prevent the updated repair bill from appearing.
- Item level, durability and repair cost can refresh in HUD Preview before you choose Apply, even when those rows are hidden on your saved HUD. Discard stops the extra checks.

### Fonts and settings

- The font picker lists each font file once. Your selection and favorites stay together when the same font has several names.
- Profile imports reject invalid font paths. Exports use a fallback for a broken path without changing your saved profile. You can still share a valid font choice with someone who hasn't installed it yet.
- The scale and refresh rate sliders recover from invalid saved values, including after Discard.

## 2.3.6 - 16-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 16 Archon check.
- GitHub release notes link to the remaining history if the full changelog exceeds GitHub's limit.

## 2.3.5 - 15-Dec-2026 — Archon stat targets

- Updated Mythic+ and raid stat targets from the December 15 Archon check.

## 2.3.4 - 15-Dec-2026 — HUD positioning, profiles and gear swaps

- When buffs add rows, Undo and Discard restore the panel's top edge. Combat, closing Settings or reloading mid-drag no longer lose the saved position. Changing theme and scale together or retrying a failed change keeps both panels in place.
- Copying **Stat and gear settings** preserves your theme and colors, including automatic durability colors. Use **Appearance settings** to copy them.
- Reopening **All stats** restores saved names, search results and switches. Closing another menu no longer interrupts language previews.
- Durability and repair cost recover when a slot briefly looks empty or shows the previous item's wear or price, even zero. The self-test reports pending readings. Retries stop automatically and can resume when the item loads.

## 2.3.2 - 14-Dec-2026 — Steadier layouts and reliable gear updates

### HUD and preview

- Horizontal and Grid keep space for a wider number after it wraps. When a value changes back and forth between 999 and 1,000, the rows stay in place. The same spacing carries over to the live HUD when you apply the layout or reopen Settings.
- On narrow screens, a wider repair cost can make the panel scale down to fit. Its top edge now stays put as the cost changes.
- If combat starts or you lock the HUD during a drag, the panel returns to its last drop. Moving it again also closes any old reset, wipe or import confirmation.

### Gear and stats

- Durability and repair cost now catch up after a gear swap even when the game reports the previous item's numbers for several updates. Checks resume after combat and stop automatically.
- Versatility keeps its last valid percentage if the game returns numbers too large to combine. It updates again on the next valid reading.

### Settings and profiles

- **All stats** finds a name you just typed in **My HUD**, even before you choose **Apply**. Search follows Undo, Redo and Discard.
- Changing tabs or entering combat closes open language, font and color pickers and clears temporary previews. Filtering out a stat also closes its color picker. Confirmed edits stay in your draft.
- Account-wide reset and SwiftStats import confirmations now follow the account profile independently of the current character's specialization.

## 2.3.1 - 14-Dec-2026 — Archon target refresh

- Refreshed Retail stat targets for Mythic+ and Normal, Heroic, and Mythic raids using the 14 December Archon check.

## 2.3.0 - 13-Dec-2026 — Steady previews and a flexible horizontal HUD

### A steadier HUD

- Fixed a flicker in Quick Setup where the preview could keep resizing and shifting even when the stats stayed the same. Tall panels also keep a steady scale near the edge of the screen.
- On narrow screens, a changing digit no longer makes Horizontal or Grid jump between the side preview and the editor. Switching back to a layout that fits brings the preview back.
- Hover over a font in **Appearance** to see it immediately in HUD Preview. Move away to restore the previous font and spacing.

### Move and fit your panels

- Drag an unlocked panel by any row, including its values or empty space. To change the order, drag rows in **My HUD**. Double-click a name there to rename it.
- In **Horizontal**, set **Max width** to choose where rows wrap. Set **Max height** to fit more stats per line and scale the text down if needed. Slide either control all the way left for **Auto**. Both limits travel with your profile.
- Horizontal panels can sit closer to the bottom of the screen. If a drag is interrupted, the panel returns to its last position.

## 2.2.0 - 13-Dec-2026 — One draft for your whole HUD

### Start with the HUD you play with

- The first time you open Settings with `/ss`, you land on **My HUD**. StatsPro remembers your last tab for the rest of the session. **Add stats** puts the cursor in the search box. Use **All stats** for the full list, filters and color swatches. **Only enabled** follows your changes as you make or undo them.
- Quick Setup starts with a role and a live preview. On first use, StatsPro suggests Tank or DPS for a matching role and Compact otherwise. Expand **Layout and style** to try a collection or put together your own look. Choose **Keep my stats** to keep your rows.
- Reopen Quick Setup from **All stats** or type `/ss setup` with Settings closed. You can try another look without losing your current choices.

### Edit once, save once

- Move between **My HUD**, **Appearance**, **All stats** and **Edit HUD** with the same draft. Change rows, colors, layout, panel positions, scale, font and language together. Use **Undo** and **Redo** to compare changes, then **Apply** or **Discard**. Language still applies across your account.
- In **Split**, drag a number to the other panel to move the whole row. **Mirror** now waits for **Apply**. Changing scale after a drag keeps the panel where you dropped it. An interrupted drag leaves the saved position intact.
- Alignment controls follow the columns you can edit. Repair coins stay aligned on the right. Renaming a primary stat starts with its actual name even when labels are hidden.
- **Appearance** opens with four recommended styles. Choose **All styles** for the full gallery, A/B comparisons and **Share design**. Saved and shared styles pick up pending color changes while leaving rows and panel positions alone.

### Keep the saved HUD intact

- Combat pauses the preview and shows your saved HUD. Apply or discard your edits before importing a profile, resetting settings or switching setups. If a save fails, you can retry it without rebuilding your draft.
- Font and language previews clear when you switch profiles. Fonts that load late get another chance after login. Hovering over an unavailable font clears the previous sample.
- Trying the lowest durability reading or previewing repair costs no longer changes the average on your saved HUD.

## 2.1.1 - 13-Dec-2026 — Archon target refresh

- Updated Archon stat targets for all 40 Retail specializations across Mythic+ and Normal, Heroic, and Mythic raids. The addon shows 13 December as the latest source check.

## 2.1.0 - 13-Dec-2026 — HUD collections, row styles and stat comparisons

### Keep your HUD in place

- Panels now grow down from the top edge you placed. When a temporary stat appears or disappears, the top stays put. Split panels resize independently. The editor follows the same rule.
- In Split, use **Mirror** to place the other unlocked panel across the screen. This saves its position immediately. **Align to grid** clears custom cell offsets in Flat, Sectioned and Split.

### Try a complete look

- Open **Quick Setup** or `/ss setup` to try Minimal, Gladiator, Mythic, Aurora, Classic, Tactical, Dashboard or Obsidian. Hover to preview, click to keep the preview open, then apply. Pick a role or choose **Keep my stats** to use your own rows. Scale and panel positions stay put.
- In **Appearance Presets**, use **Share design** to exchange colors, text size, outline and opacity between Retail and Forever. Preview the design before applying it. Your font choice, rows and layout stay yours. Class colors now follow the receiving character even if the game reports the class late.

### Style individual rows

- In **Layout** or `/ss edit`, choose Auto style, Number only, Bar, Target, Change, Card, Icon or Ring. Set a goal in the row’s units, including rating, percentage or equipped item level. Change can show differences on one row even when **Show stat changes** is off.
- Choose 80%, 100% or 125% size, adjust fill and border, or copy a style to other rows. Compatible formats and colors carry over. Ctrl-click to select individual rows or Shift-click for a range. **Reset Layout** also clears row styles and goals.
- Preview automatic rows for the open world, dungeons, raids, PvP or rest areas. Switch the combat preview on or off and see why a row is missing. The preview uses your current gear and form.

### See what changed

- Set a **Focus key** in Layout or keep the default hover controls. Hold Alt, Ctrl or Shift outside combat to open details for a supported row. Focus highlights the available Archon comparisons for Crit, Haste, Mastery and Versatility.
- Open **Compare stats** or type `/ss compare` outside combat with the HUD visible. Compare current readings with the moment you opened the window, the last gear swap when available, or up to four named snapshots per character and specialization. Deleting a snapshot asks for confirmation.
- Enable **Show stat changes** for a brief summary after a gear swap. Comparisons include buffs and skip readings that cannot be compared in the same units. The new shortcut is also listed in `/ss help`.

The expanded English guide on GitHub includes 32 interface captures, short animations, a trailer and a video walkthrough.

## 2.0.0 - 12-Dec-2026 — Build your HUD where you play

StatsPro 2.0 brings the new HUD editor to Retail and Forever under one version number. If you already installed Retail 1.32.0, you have the new controls. Your saved profiles and layouts carry over.

### Fixes for players who already have the editor

- Fixed a display issue that could leave only the first stat and Repair visible on the HUD and in HUD Preview, including when entering combat. Each column now has room for all its rows at fractional scales.
- Setup, Settings, Profiles and Edit HUD now use the same mint SP icon as the AddOns list.

### What’s new in StatsPro 2.0

#### Start with your character

- Open `/ss setup` outside combat with Settings closed. Try Compact, DPS or Tank on your character, then compare five layouts and five looks, all with your own stats.
- Choose Default, Class accent, Aurora, Studio or Midnight, or keep your current appearance. **Use this setup** gets you playing. **Apply & edit HUD** puts the controls on your screen.
- Search for the stat you want using its full name, a short label or your own name for it. **Only enabled** shows just the rows you use.

#### Edit directly on the HUD

- Click **Edit HUD** or type `/ss edit`. Drag anywhere on a row's name or background. Other rows move aside and the highlighted gap shows where yours will land.
- Double-click a name or click the pencil to rename it. Clear the name to restore the original. Select a row to change its color or alignment. Click a number to align its column separately.
- Right-click to hide a row or send it to the other Split panel. Position and align each panel independently. Drag an unlocked panel by the top handle to snap it to the screen center or the other panel. Hold Shift to move freely.
- Panel positions save when you release the handle. Lock the panel to keep it in place while editing rows. Return to **Layout** without losing the draft, or use **Apply** and **Done**. Combat pauses editing and brings back the regular HUD.

#### Make the layout fit

- Use Flat for one list, Sectioned for groups or Split for two panels. Drag a numbered handle to set a minimum column width. Right-click it for automatic sizing. Long values can expand to fit.
- Horizontal wraps across the screen. Grid pairs stats in two columns and drops to one when space is tight. Both manage spacing automatically. Edit in the live side preview. Oversized panels scale to fit. Horizontal and Grid keep a compact preview on smaller screens.
- Search **Add stats** and click or drag a result into place. **+ Hidden** includes enabled rows that have no reading yet. Ctrl-click to select several rows, or Shift-click for a range. Move them across panels, spot split categories or reorder entire groups in Sectioned.
- Adjust gaps, alignment and the position of individual numbers. Hover over a swatch to see which rows share its color. A dot marks unsaved changes. Try **Undo** and **Redo**, then **Apply** to keep the draft, including scale and colors. **Discard** or closing Settings cancels it.
- Pending edits are protected when changing a profile, setup or style. **Reset Layout** clears custom labels, widths, row and cell placement, and visibility rules as well as individual number formats.

#### Let rows follow your activity

- Show a stat in or out of combat, in a dungeon, raid or PvP, or in a particular Druid form when available. Show durability and repair only when something needs fixing.
- Choose rows for the open world, dungeons, raids, battlegrounds and arenas, or rest areas in **Auto rows for this profile**. Choose a role, Gear or a copy of your rows. **Profile rows** restores the usual selection.
- The editor shows the underlying profile. Automatic choices stay with that profile and take effect after you apply and close Settings. An empty selection can no longer overwrite a saved choice.
- Dim the HUD outside combat independently. **Show stat changes** briefly shows gains and losses or lights up compact rows. Comparisons restart after a restricted reading. **Reduce motion** removes the fade. These two preferences and the refresh interval apply account-wide.

#### Keep more than one look

- Hover over any of 26 styles to try it. Move away to go back, or click to hold a preview until you apply or cancel. Tactical adds percentage bars, Dashboard gives rows their own backgrounds, Runic adds gold trim and Class crest uses your class colors.
- Save a look or preview in **A** or **B** to compare across characters. Replacing a favorite takes a second click. Styles preserve stats, layout, scale and panel positions. Manual changes return to Custom and clear decorative trim.
- Browse characters and specializations without changing their assignments. **Profiles → My setups** keeps up to 12 named combinations of stats, layout and appearance. Apply, update or delete a copy independently.

#### Understand each reading

- On supported rows, enable both global value columns and click **123|%** to cycle between rating, percentage and both. Turning off a global column temporarily takes priority.
- Archon tooltips show your specialization, the snapshot, comparison bars and the gap to each reference. Hold Shift to see all four secondary ratings together when the sample is complete, even for hidden rows.
- References stay visible during restricted readings. The tooltip labels a previous comparison **Last known comparison**. Use these benchmarks for context, not as caps.
- Hover over durability to compare the average with your weakest slot. When repair is enabled, the tooltip includes the cost once the full amount is known.

#### Readability and controls

- Settings groups related controls, uses class accents and keeps actions within reach as you scroll. Smaller screens get better window placement, preview sizing and room for translated labels, colors and starter cards.
- Long labels stay on the same line as their values at fractional UI scales. The last row has enough room to render. A custom name can use a font that covers its alphabet while the numbers keep your chosen font.

## 1.32.0 - 12-Dec-2026 — Edit your HUD where you play

### Start with your own stats

- Open the new first-run setup or type `/ss setup` outside combat with Settings closed. Try Compact, DPS or Tank with live values from your character.
- Compare five layouts and five starter looks on the same screen. Try Default, Class accent, Aurora, Studio or Midnight. Your current appearance stays intact unless you choose a style.
- Choose **Use this setup** to start playing or **Apply & edit HUD** to place and fine-tune your panels right away.
- Find a stat by its full name, abbreviation or custom label. **Only enabled** shortens the list to your current choices.

### Move and edit rows on screen

- Click **Edit HUD** or type `/ss edit` to move Settings out of the way. Select a row on the HUD to edit its name, color or alignment. Click a number to align its column independently.
- Drag a whole row by its name or background. The rows make room and the highlighted gap shows exactly where it will land. Double-click a name or use the pencil to rename it. Clear the field to restore the original.
- Right-click a row to hide it or send it to the other Split panel. Each panel keeps its own alignment and position.
- Drag the handle above an unlocked panel to move it. Guides help line it up with the screen center or the other panel. Hold Shift to move freely. Positions save immediately. Locking a panel still allows row edits.
- Set minimum column widths with the numbered handles in Flat, Sectioned and Split. Right-click a handle to restore automatic sizing. Longer readings can still expand the column.
- Return to **Layout** with your draft intact or apply your changes and choose **Done**. Editing pauses when combat starts and the normal HUD takes over.

### Arrange the whole layout in one place

- **Horizontal** wraps rows across the screen. **Grid** pairs stats in two columns and switches to one on narrower screens. Both handle cell spacing automatically.
- Edit in the live side preview when space allows. Smaller windows keep a compact preview for Horizontal and Grid. Oversized panels adapt to the available space.
- Search **Add stats**, toggle a row or drag it into position. **+ Hidden** lets you arrange enabled rows before their values become available.
- Ctrl-click to select multiple rows or Shift-click for a range. Move a selection between Split panels, see partially split categories at a glance and rearrange whole groups in Sectioned.
- Choose a row to see its controls. Hover over the color swatch to check which other stats will change with it. Adjust row and column gaps, alignment and individual number positions.
- **Undo** and **Redo** let you try changes safely. A dot marks an unsaved Layout draft. **Apply** saves edits including scale, colors and value settings. **Discard** or closing Settings cancels the draft.
- **Reset Layout** also clears custom names, widths, placement, visibility rules and individual value formats. Pending changes are protected when switching profiles, setups or styles.

### Show the right rows at the right time

- Give individual rows combat, out-of-combat, dungeon, raid or PvP conditions. Druids can tie a row to their current form when available. Show durability or repair only when gear is damaged.
- In **Auto rows for this profile**, choose different rows for the open world, dungeons, raids, battlegrounds and arenas, or rest areas. Pick a role, Gear or a copy of your current selection. Choose **Profile rows** to follow the profile again.
- The editor always shows the underlying profile. Automatic selections stay local to it and take effect after you apply and close Settings. Copying an empty selection can no longer replace a saved choice.
- Dim the HUD outside combat without changing its in-combat opacity.
- Turn on **Show stat changes** for brief signed gains and losses. Tight rows light up instead. Comparisons restart after a restricted reading to avoid misleading jumps. **Reduce motion** removes the fade. Both preferences and the refresh interval apply across your account.

### Keep your favorite looks and setups

- Preview 26 appearance presets on your HUD. Hover to try one, move away to restore your look or click to keep the preview until you apply or cancel it.
- Try **Tactical** for percentage bars, **Dashboard** for separate row backgrounds, **Runic** for gold trim or **Class crest** for class colors. Manual styling returns to Custom and clears decorative trim.
- Save your current look or a preview in **A** or **B** and compare them across characters. Replacing a saved look takes a second click. Switching styles preserves your rows, layout, scale and panel positions.
- Browse characters and specializations without changing assignments. **Profiles → My setups** stores up to 12 named copies of your stats, layout and appearance. Apply, update or delete a copy without reassigning characters.

### Read the details behind the numbers

- With both global value columns enabled, select a supported row and use **123|%** to cycle between rating, percentage and both. Turning off a global column temporarily overrides individual choices.
- Archon tooltips show your specialization, snapshot details, comparison bars and the difference from the reference. Hold Shift to compare all four secondary ratings together when a complete sample is available, including rows hidden on the HUD.
- Restricted readings keep the reference visible. A previous comparison is labeled **Last known** in the tooltip. The references are benchmarks, not caps.
- Hover over Durability to compare your average with the weakest equipped slot. Repair cost appears when enabled and the full cost is known.

### Settings and readability

- Settings now uses class accents, grouped controls and actions that stay in reach while scrolling. Improved window positioning, scrolling and preview sizing on smaller screens.
- Keep each label beside its own value when text measurements round differently at certain UI scales. A long label can no longer wrap onto the next stat. The last row also has room for fractional line heights.
- Long translated labels, color options and starter cards fit better at smaller UI scales. Custom labels can use a compatible font for their alphabet while numbers keep your selected HUD font.
- Retail now uses the same mint SP icon as Forever.

## 1.31.1 - 12-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.31.0 - 11-Dec-2026 — Direct HUD layout editing

- Edit the HUD directly in Layout. Grab a row by its name or background and see exactly where it will land before releasing it. Move rows between panels in Split mode and position numeric cells independently.
- Align names and values with controls above their columns. Fixed mouse input over the grid so dragging and double-click renaming work in the game client.
- Keep the Layout scroll position stable and center text in dropdown fields.
- Use Antrakt UI Sans from Antrakt Fonts. Existing selections retain their font identity, and StatsPro falls back to game fonts when the collection is unavailable.
- Skip measuring the hidden side panel in single-panel layouts.

## 1.30.1 - 11-Dec-2026 — Settings scrolling and Archon targets

- Fixed Settings scrolling when changing the HUD layout, previewing presets, or filtering stats. Centered the text in dropdown fields.
- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.30.0 - 10-Dec-2026 — Split HUD editor and Settings

### HUD layout and Settings

- Edit Main and Side panels together in Split mode. Drag rows within a panel or move them directly between panels. Select a label, rating, or value to align that column independently on the active panel.
- Double-click a stat label to rename it. Clear the name to restore the default. Custom labels follow their rows and carry over in profile exports.
- Use Fine positioning for individual cells, categories, and spacing. The editor keeps Apply and Cancel visible while you scroll, and its values line up with the live HUD.
- Search the Stats tab by name or abbreviation, including names with accents, or filter to enabled stats. The Settings header shows when a profile is shared. Refresh Rate is directly accessible, and appearance changes preview on the HUD.
- Keep Settings and its dropdowns within smaller game windows.

### Reliability

- Retain the last complete durability reading while replacement gear settles. Retry conflicting equipment reads before updating durability or repair estimates.
- Recover the live combat display after a temporary failure to initialize the protected stat formatter.
- Keep font favorites usable when multiple paths refer to the same face, including lists saved by earlier versions. Retry Antrakt Fonts activation if the game temporarily withholds its state.
- Finish `/ss selftest` on time when combat state is intermittent, distinguish unsettled gear from a clean reading, and reopen the saved report through Settings if the copy window was deferred.
- Reject invalid reset commands without opening a confirmation for a different reset.

### Downloads and packaging

- Clarified installation and client-specific downloads on GitHub. Added a build-status badge, and kept read-only marketplace checks separate from deployments.
- Strengthened archive validation so the reported manifest matches the actual ZIP. Compare manifests before writing, and protect the reference manifest and verified archive from accidental overwrite.

## 1.29.6 - 10-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.29.5 - 09-Dec-2026 — HUD categories and profile fixes

- Sectioned mode keeps each category together after rearranging stats in Flat mode. The Layout editor follows the same order as the HUD.
- HUD diagnostics now report the applied layouts, including custom row order and inline repair cost.
- Automatic Retail profile names use the available space when a long specialization name is shortened.
- Release checks reject malformed marketplace version lists and unexpected archive metadata.

## 1.29.4 - 09-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.29.3 - 08-Dec-2026 — HUD layout and profile fixes

- Reorder stats within a category or drag them to a category boundary to move the whole group. The order stays in place when hidden stats return.
- Keep Main and Side layouts independent after reopening Settings or sharing a profile. Larger layouts now export successfully.
- Restore the saved font when closing its preview, even if the game temporarily rejects the refresh timer.
- Tightened CurseForge version validation during publishing.

## 1.29.2 - 08-Dec-2026 — HUD dividers and Archon targets

- Added thin dividers between stat categories in Split HUD mode when using grouped short labels.
- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.29.1 - 07-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.29.0 - 06-Dec-2026 — Split HUD layouts and Archon targets

- Main and Side panels now keep independent layouts in Split mode, including row order, alignment and spacing.
- Split mode can group stats by category. Short labels use compact gaps between groups.
- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.28.6 - 05-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.28.5 - 05-Dec-2026 — HUD layout, durability, and profile fixes

- The HUD Layout editor cancels a drag when a stat row or cell disappears. Ordinary value changes leave the drag active.
- Durability keeps its last complete reading while replacement gear loads. Repair estimates wait for complete gear data. Confirmed items without durability are excluded once their readings settle.
- Importing a newly exported default HUD layout resets custom positioning and spacing. Older codes with no HUD layout field keep the destination layout.
- Simplified how Settings controls reset their hover and pressed states, and tightened the Lua 5.1 local-variable limit check.

## 1.28.4 - 04-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.28.3 - 03-Dec-2026 — Layout, durability, and font fixes

- Fixed overlapping labels and values in the Layout editor when HUD labels are hidden. The editor keeps its labels so you can identify each row.
- The Layout editor cancels the drag if a live update replaces or hides the stat you grabbed.
- Keep the last complete durability reading when equipped gear temporarily returns an empty result. Repair cost waits for a complete reading.
- Keep the font picker and Shared Fonts notice within smaller game windows. The open notice follows language changes.
- Prevent selecting or favoriting the wrong font when the font list refreshes during a click.
- The Armor tooltip in Settings reads current damage reduction even when Armor is disabled on the HUD.
- Improved validation of Archon snapshots and CurseForge game versions during packaging.
- Consolidated shared Settings code and Spanish translation tables.

## 1.28.2 - 03-Dec-2026 — HUD layout and live stat fixes

- Fixed row dragging near the edges of the Layout grid so it preserves column alignment.
- Fixed HUD cell placement when custom positions collide, including layouts with a Repair row.
- The Layout editor continues to show current values when the HUD is hidden.
- Movement Speed now keeps its last known visibility when the game restricts the current value and Hide Zero Values is enabled.

## 1.28.1 - 03-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.
- Updated the documentation to reflect the stable Forever release channel.

## 1.28.0 - 03-Dec-2026 — Visual HUD layout editor

- Open **Layout** to edit a live preview of your HUD. Drag the grip on the left to reorder rows, or drag individual cells to snap them into place.
- Click a label, rating, or percentage cell to select its column, then choose **Left**, **Center**, or **Right**. Dragging stays inside the existing grid and keeps the HUD width stable.
- Adjust row and column spacing, check the result with **HUD Preview**, and save with **Apply**. Use **Undo** or **Reset Layout** to restore an earlier or default arrangement.
- Use consistent stat labels across the HUD, the Stats tab, and the layout editor in each supported language.
- Added support for WoW 12.1.7.
- Improved recovery when the game restricts the Settings color picker.

## 1.27.2 - 01-Dec-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.27.1 - 30-Nov-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.27.0 - 30-Nov-2026 — Stat details in Settings

- Hover a stat name or checkbox on the Stats tab to see what it does and the values available for your character.
- Rated stats show their current rating and percentage when available. The explanation stays visible when the game restricts the readings.

## 1.26.3 - 29-Nov-2026 — Keep stat readings visible and tooltips on screen

- Keep the last readable values for Crit, Versatility, and other offensive, primary, defensive, and tertiary stats when live readings or formatting are temporarily unavailable. Resume live updates when the game can display them.
- Keep hidden percentages from creating an empty Speed row in rating-only mode. Clear saved readings when specialization, equipment, or effective level changes.
- Open stat tooltips on the side with available space near the edge of the screen.

## 1.26.2 - 29-Nov-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.26.1 - 28-Nov-2026 — Keep Haste and Mastery visible in combat

- Keep the last readable Haste and Mastery percentages when the game temporarily cannot supply or display a live value. This also keeps percentage-only rows visible through combat transitions.
- Resume live updates as soon as the game can display the current value. Clear the saved readings when your specialization, equipment, or effective level changes.

## 1.26.0 - 28-Nov-2026 — Clearer localized gear labels

- Show full names for Durability and Repair in Full label mode. Use compact, distinct labels in Short mode.

## 1.25.8 - 28-Nov-2026 — HUD fitting and repair recovery

- Keep the HUD and stat tooltips within small game windows. Restore the selected HUD scale when the window has room again.
- Keep Quick Setup and profile controls reachable on small screens. Restore the previous HUD scale if a Settings change fails.
- Refresh durability and repair costs after combat and recover repair costs when game data is delayed after closing the auction house.
- Clear outdated Versatility and armor percentages when your level changes, and clear outdated armor percentages when you change equipment.

## 1.25.7 - 27-Nov-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.25.6 - 26-Nov-2026 — Archon target refresh

- Updated Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.25.5 - 26-Nov-2026 — Cleaner HUD numbers

- Show HUD ratings and percentages without brackets or parentheses. When a full value is temporarily unavailable, keep the last reliable reading in the same format.
- Keep the usual HUD formatting for durability and item level while gear data is temporarily unavailable.

## 1.25.4 - 26-Nov-2026 — HUD and Settings recovery

- Keep hover tooltips on the correct stat row if a HUD resize is interrupted.
- Restore font previews, Settings changes, and deferred diagnostic reports when game timers fail.

## 1.25.3 - 25-Nov-2026 — Archon target refresh

- Refreshed Retail Archon stat targets for Mythic+ and Normal, Heroic, and Mythic raids.

## 1.25.2 - 24-Nov-2026 — Archon target refresh

- Refresh Mythic+ and raid stat targets using Archon data checked on 24 November.

## 1.25.1 - 23-Nov-2026 — Gear and Settings recovery

- Refresh durability and repair costs when the game finishes loading equipped items after the initial retries.
- Restore HUD interactions after dragging if the game fails to start the timer.
- Recover saved fonts and the font picker after timer failures, and restore Escape navigation when returning to Settings.

## 1.25.0 - 23-Nov-2026 — More reliable HUD readings

- Keep stat and gear panels updating when a reading or text measurement is temporarily unavailable.
- Keep Archon comparisons reliable during combat and while rating columns are hidden.
- Restore profile updates if a timer fails and keep confirmed realm names while character data loads.
- Refresh Mythic+ and raid stat targets using Archon data checked on 23 November.

## 1.24.19 - 22-Nov-2026 — Archon target refresh

- Refresh Archon stat targets for Mythic+ and raids using data checked on 22 November.

## 1.24.18 - 21-Nov-2026 — Archon target refresh

- Refresh Archon stat targets for Mythic+ and raids using data checked on 21 November.

## 1.24.17 - 20-Nov-2026 — Archon target refresh

- Refresh Archon stat targets for Mythic+ and raids using data checked on 20 November.

## 1.24.16 - 20-Nov-2026 — Reliable stats and gear readings

- Mark the last reliable Versatility, Armor, durability, and item level when a fresh reading is unavailable. Keep old gear and specialization data out of current comparisons.
- Identify the source of a live Crit value when the game withholds the other Crit values needed to find the highest one.
- Wait for complete gear data before showing a repair total. Keep stat columns aligned as the repair row appears, changes width, or disappears.

## 1.24.15 - 19-Nov-2026 — Repair display at the auction house

- Keep showing the repair cost at the auction house when it is available. Hide the repair row while the cost is unknown and check again when the auction window closes.

## 1.24.14 - 19-Nov-2026 — Readable names and HUD spacing

- Show character, realm, profile, and font names in their original scripts across Settings and Appearance, even when the menu language differs. Recover the bundled name font if it loads late.
- Keep HUD labels and values visually separate, including when combat restricts some stat values.

## 1.24.13 - 19-Nov-2026 — Archon target refresh

- Refresh Mythic+ and raid stat targets using Archon data checked on 19 November.

## 1.24.12 - 18-Nov-2026 — Gear HUD recovery and clearer tooltips

- Recover durability, repair and item level when the game temporarily fails to schedule an update. Keep the last reliable durability reading while equipment data is incomplete.
- Restore precise formatting after a brief display error on protected stats. Wrap long help text in Settings.
- Keep `/ss selftest all` working when another addon's diagnostic report is unreadable.

## 1.24.11 - 18-Nov-2026 — Archon target refresh

- Refresh Mythic+ and raid stat targets using Archon data checked on 18 November.

## 1.24.10 - 17-Nov-2026 — Archon target refresh

- Refresh Mythic+ and raid stat targets using Archon data checked on 17 November.

## 1.24.9 - 16-Nov-2026 — Gear HUD and Settings recovery

- Refresh durability and repair totals when gear data arrives late, including after swapping an item.
- Keep the percent sign on protected stats when the game withholds a displayable value.
- Keep Settings and Profile Manager sized to the game window and preserve scroll position when switching tabs. Localize recovery and preview guidance.
- End `/ss selftest` cleanly when the game cannot start its sampling timer.

## 1.24.8 - 16-Nov-2026 — Archon target refresh

- Refresh Mythic+ and raid stat targets using Archon data checked on 16 November.

## 1.24.7 - 15-Nov-2026 — Archon targets and gear HUD fixes

- Refresh Mythic+ and raid stat targets using Archon data checked on 15 November.
- Keep the last complete durability reading and wait for a full repair estimate when equipped gear temporarily stops reporting. Give repair coin icons room at the edge of the screen.

## 1.24.6 - 14-Nov-2026 — Archon target refresh

- Refresh Mythic+ and raid stat targets using Archon data checked on 14 November.

## 1.24.5 - 13-Nov-2026 — Archon target refresh

- Refresh Mythic+ and raid stat targets using Archon data checked on 13 November.

## 1.24.4 - 12-Nov-2026 — Archon and HUD recovery

- Refresh bundled Mythic+ and raid targets from Archon data checked on 12 November.
- Keep Retail profiles and stat samples in sync when the game reports a specialization change late. Improve Archon Haste and Mastery comparisons.
- Recover HUD positions, saved fonts, and deferred self-test reports without interrupting active dialogs or previews.

## 1.24.3 - 11-Nov-2026 — Profile sharing and HUD fixes

- Preserve panel positions when sharing a profile between screen sizes, and export the preferred font from older profiles.
- Restore saved fonts that become available after login, and retry movement speed percentage formatting after combat when the game previously rejected it.
- Apply Hide Zero to the displayed stat columns, recover repair prices as item data arrives, and show when an Archon target is unavailable for the selected difficulty.
- Keep saved profiles intact when profile storage fills up and make cleanup available from Profiles & sharing.
- Improve combat and repair reporting in `/ss selftest` and skip redundant HUD layout updates.

## 1.24.1 - 11-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 11 November.

## 1.23.8 - 10-Nov-2026 — Archon targets and movement speed

- Refresh bundled M+ and raid targets from Archon data checked on 10 November.
- Keep combat movement speed displayed as a percentage when the game uses a decimal comma.

## 1.23.7 - 09-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 9 November.

## 1.23.6 - 08-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 8 November.

## 1.23.5 - 06-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 6 November.

## 1.23.4 - 05-Nov-2026 — Shared font installation

- Ask CurseForge to install [Antrakt Fonts](https://www.curseforge.com/wow/addons/antrakt-fonts) alongside StatsPro. The shared collection updates separately; saved font choices and the included multilingual fallback remain available when it is missing or disabled.

## 1.23.2 - 05-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 5 November.

## 1.23.1 - 05-Nov-2026 — Shared fonts and steadier windows

- Move additional fonts to optional [Antrakt Fonts](https://github.com/Antrakt92/AntraktFonts), shared by compatible addons. Keep a readable multilingual baseline and preserve selected fonts, imported choices and favorites when the collection is unavailable.
- Keep installation independent of the font package while its first release is being reviewed. The addon works with its included multilingual baseline.
- Explain once why fonts use a separate package, including when it is already installed. Font settings distinguish missing, disabled and unloaded packages.
- Enable an installed font package and reload the interface with one click from Font settings.
- Preview fonts across the HUD and Settings while keeping Font and Language fields and their menus stationary; restore ordinary Settings typography when preview ends.
- Group the addon under Antrakt92 in the AddOns list.
- Keep close controls visible and clickable when switching between addon windows.
- Thanks to [chenrylee](https://github.com/chenrylee) for suggesting a separate font package ([StatsPro #10](https://github.com/Antrakt92/StatsPro/issues/10)).

## 1.22.13 - 04-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 4 November.

## 1.22.12 - 03-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 3 November.

## 1.22.11 - 02-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 2 November.

## 1.22.10 - 01-Nov-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 1 November.

## 1.22.9 - 31-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 31 October.

## 1.22.8 - 30-Oct-2026 — Archon targets and clearer guides

- Refresh bundled M+ and raid targets from Archon data checked on 30 October.
- Clarify installation, shared profile setup and Forever downloads; reorganize the player and contributor guides.

## 1.22.7 - 29-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 29 October.

## 1.22.6 - 28-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 28 October.

## 1.22.5 - 27-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 27 October.

## 1.22.4 - 26-Oct-2026 — Archon targets and reuse guidance

- Refresh bundled M+ and raid targets from Archon data checked on 26 October.
- Simplify the license and reuse guidance while retaining third-party notices.

## 1.22.3 - 25-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 25 October.

## 1.22.2 - 24-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 24 October.

## 1.22.1 - 23-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 23 October.
- Restore Normal and Heroic targets for specializations whose Archon pages are available again.

## 1.22.0 - 22-Oct-2026 — Available raid targets

- Hide unavailable Normal and Heroic targets for affected specializations without reusing old ratings or another difficulty.
- Refresh available M+ and raid targets from Archon data checked on 22 October.

## 1.21.6 - 21-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 21 October.
- Let derivative authors choose their positive CurseForge reward share, with no fixed minimum.

## 1.21.5 - 20-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 20 October.

## 1.21.4 - 19-Oct-2026 — Archon target refresh

- Refresh bundled M+ and raid targets from Archon data checked on 19 October.
- Simplify the getting-started and client-version guidance.

## 1.21.3 - 18-Oct-2026 — Archon targets and window fixes

- Refresh bundled M+ and raid targets from Archon data checked on 18 October.
- Keep Settings and popups in the correct order when switching between addons.
- Clarify where the support and feedback links lead.

## 1.21.1 - 18-Oct-2026 — Self-test report fix

- Show the self-test report when Settings and Profiles are closed.
- Prevent an invisible report window from blocking mouse input.

## 1.21.0 - 17-Oct-2026 — Font favorites and compact Settings

- Expand the included collection to 46 fonts, with Cyrillic, Chinese, Japanese and Korean styles.
- Show compatible fonts for your selected language and display language names in their own script.
- Add font favorites, saved across profiles and sessions.
- Give Settings dropdowns a compact design with clearer hover and selection states.
- Fix font switching, startup warnings and dropdowns opening twice.

## 1.20.0 - 17-Oct-2026 — Fonts and language menus

- Add 12 included font faces, available without a separate font addon.
- Replace country flags with language names in the language menu.
- Make language and font hover previews more responsive while preserving your saved selection.

## 1.19.1 - 17-Oct-2026 — Repair and language fixes

### Fixed

- Restore durability and repair-cost displays on Retail 12.1.5.
- Restore readable Settings and language previews for Russian, Korean and both Chinese translations.
- Recover automatically when a Settings font change is temporarily unavailable.
- Keep language flags and available fonts visible in Appearance.

## 1.19.0 - 17-Oct-2026 — Fresh targets and Forever stat updates

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 17 October.**
- Forever beta now shows off-hand hit and effective attack power, with appearance themes applied to every stat color.
- Keep Retail and Forever beta downloads on their separate release channels.

## 1.18.4 - 16-Oct-2026 — Midnight 12.1.5 support

### Updated

- Update Retail compatibility to Midnight 12.1.5.

### Fixed

- Keep Heroic stat references available when Mythic data has no entries for your class.

## 1.18.3 - 16-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 16 October.**
- Clarified installation guidance for separate Retail and Forever beta downloads.

## 1.18.2 - 15-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 15 October.**

## 1.18.1 - 14-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 14 October.**

## 1.18.0 - 13-Oct-2026 — WoW Forever support

### Added

- Support WoW Forever's beta client with a separate download alongside Retail.
- Choose class-aware Compact, Physical, Caster, Healer or Tank setups, with 45 optional character, combat, resistance and utility stats.
- Customize Forever stat colors and share profiles between characters. Archon references remain Retail-only.

### Fixed

- Keep Forever Quick Setup buttons inside the window and separate Item Level and Durability controls.
- Improve localized stat labels, profile dialogs and diagnostics for Forever.

## 1.17.21 - 13-Oct-2026 — Clearer stat target tooltips

### Fixed

- Make stat target tooltips more compact, with aligned values and a centered snapshot date beneath the selected profile.
- Remove repeated difficulty names and keep tooltips beside the HUD.

## 1.17.20 - 13-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 13 October.**

## 1.17.19 - 12-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 12 October.**

## 1.17.18 - 11-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 11 October.**

## 1.17.17 - 10-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 10 October.**

## 1.17.16 - 09-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 9 October.**

## 1.17.15 - 08-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 8 October.**

## 1.17.14 - 07-Oct-2026 — Archon targets and reuse terms

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 7 October.**
- Clarified reuse terms: one 10% CurseForge reward share per derivative project covers all reused Antrakt92 projects; earlier grants and third-party licenses remain valid.

## 1.17.13 - 06-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 6 October.**

## 1.17.12 - 05-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 5 October.**

## 1.17.11 - 04-Oct-2026 — Archon targets and distribution updates

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 4 October.**
- Simplified command documentation and clarified attribution and CurseForge reward-sharing terms; existing MIT permissions remain valid.
- Future releases are distributed through CurseForge, Wago and GitHub; WoWInterface publication has ended.

## 1.17.10 - 03-Oct-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid targets were refreshed from Archon data checked on 3 October.**

## 1.17.9 - 02-Oct-2026 — Combat and settings reliability

### Fixed

- Handle unavailable combat state and restricted stat formatting safely.
- Recover settings preset previews after a UI error.
- Clarify that diagnostic transition counts measure value availability.

## 1.17.7 - 02-Oct-2026 — Archon snapshot verification

### Updated

- **Bundled M+ and raid targets were checked against Archon on 2 October; ratings remain unchanged and the snapshot date now reflects that check.**

## 1.17.6 - 01-Oct-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.17.5 - 30-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.17.4 - 29-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.17.3 - 28-Sep-2026 — Archon target refresh

### Updated

- **Bundled M+ and raid target ratings were refreshed from Archon on 28 September.**

## 1.17.2 - 27-Sep-2026 — Crit comparisons and diagnostic reliability

### Fixed

- **Crit comparisons and Hide Zero stay consistent when combat restricts some stat values.** Live values remain visible without treating partial readings as exact Archon percentages.
- **Combat self-tests stop correctly when the sample limit is reached.** Incomplete recovery no longer produces a successful result.
- **Package checks and Windows verification tools handle release tags and special characters in paths more reliably.**

## 1.17.1 - 27-Sep-2026 — Archon targets and addon links

### Updated

- **Bundled M+ and raid target ratings were refreshed from Archon on 27 September.**
- **The README now links to ApplicantScout and DoYouNeedIt.**

## 1.17.0 - 26-Sep-2026 — Combat diagnostics and live stats

### Added

- **New in-game combat self-test with a copyable report.** `/ss selftest all` prints existing StatsPro, DoYouNeedIt and ApplicantScout report summaries in chat.

### Fixed

- **Live combat stats now update more reliably during procs and buffs.**
- **Locked panels and combat correctly prevent dragging.**

### Updated

- **Bundled M+ and raid target ratings were refreshed from Archon on 26 September.**

## 1.16.23 - 24-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.22 - 24-Sep-2026 — Midnight PTR compatibility

### Updated

- **The same addon package now loads on Retail 12.1.0 and the 12.1.5 PTR.**

## 1.16.20 - 23-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.19 - 22-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.18 - 21-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.17 - 20-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.16 - 19-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.15 - 18-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.14 - 17-Sep-2026 — Archon targets and setup guidance

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**
- Clarified installation, Quick Setup, profile sharing, and contributor guidance.

## 1.16.13 - 16-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.12 - 15-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.11 - 14-Sep-2026 — Archon target refresh

### Updated

- M+ and raid stat targets refreshed from Archon on 14 September for all 40 specializations.
- The current M+ snapshot now reflects Archon's +7 to +21 range.

### Fixed

- Target updates continue to work when Archon's highest observed M+ key changes.

## 1.16.10 - 13-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.8 - 12-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.7 - 11-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.6 - 10-Sep-2026 — Archon targets and complete changelogs

### Updated

- Bundled M+ and raid stat targets refreshed from Archon on 10 September for all 40 specializations.

### Fixed

- GitHub release notes, marketplace changelogs, and release archives now retain the full published changelog history.

## 1.16.5 - 09-Sep-2026 — Gear and font recovery

### Fixed

- Durability and repair rows recover when equipped items finish loading late.
- Cancelling a font or language preview restores the saved font after an interrupted update.

### Updated

- Bundled M+ and raid stat targets refreshed from Archon on 9 September for all 40 specializations.
- Improved timeout recovery in development checks.

## 1.16.4 - 08-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.3 - 07-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.2 - 06-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.16.1 - 05-Sep-2026 — Verified release recovery

### Fixed

- Release preparation now rejects unsupported tag types before uploading files, preventing a verification failure after publication.

### Included

- All 1.16.0 improvements: saved-settings recovery, more convenient Settings navigation, font and profile fixes, reliable repair rows, and live combat stat updates.
- The complete 5 September Archon refresh for all 40 specializations, including the current **+7 to +20** M+ bracket.

## 1.16.0 - 05-Sep-2026 — Settings and profile recovery

### Added

- Recover saved setups replaced by imports from **Profiles & sharing... → Advanced... → Recover saved settings...**.

### Improved

- Preset sections start collapsed, and Settings remembers your tab and scroll position.
- Font browsing keeps its position as new fonts become available.

### Fixed

- Imported profiles preserve their font choice, and older profiles with long names export correctly.
- Canceling color previews restores original colors; sliders stay synchronized after preset previews.
- Repair costs recover reliably after equipment changes, long repair labels fit correctly, and coin icons resize immediately with the font.
- Interrupted panel drags stop cleanly without changing another profile's saved position.
- Versatility ratings continue updating during restricted combat states.
- WenQuanYi Zen Hei correctly supports Korean and Cyrillic; compatible fonts loaded later restore language coverage automatically.

### Updated

- Archon M+ and raid targets were refreshed on 5 September across all 40 specializations. The current M+ bracket now displays **+7 to +20**.

## 1.15.4 - 04-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.15.3 - 03-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.15.2 - 02-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.15.1 - 01-Sep-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.15.0 - 31-Aug-2026 — Account-wide profiles

### Added

- **One account-wide setup can now apply to every existing and future character and specialization.** Return to specialization settings at any time without losing the saved assignments, then resume the same account-wide setup later.

### Fixed

- **Profile switching and recovery are more resilient when the active specialization changes, a settings update fails, or saved profile data is incomplete.**
- **Profiles & sharing keeps its actions, selections, and tooltips synchronized through combat, imports, resets, and account-wide transitions.**

### Updated

- **Bundled available M+ and raid target ratings were refreshed from the latest Archon data.**

## 1.14.5 - 30-Aug-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.14.4 - 29-Aug-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.14.3 - 27-Aug-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.14.2 - 25-Aug-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.14.1 - 24-Aug-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.14.0 - 23-Aug-2026 — Mythic target fallback

### Added

- **Raid Mythic targets now remain available when Archon lacks usable data for individual specializations.** Those specializations automatically use the corresponding Raid Heroic target instead.

### Updated

- **Bundled available M+ and raid target ratings were refreshed from the latest Archon data.**

## 1.13.4 - 22-Aug-2026 — Archon target refresh

### Updated

- **Bundled available M+ and raid target ratings were refreshed from latest Archon data.**

## 1.13.3 - 21-Aug-2026 — Archon selector reliability

### Fixed

- **Archon target details now remain visible immediately after switching Mythic+ range or raid difficulty.**

## 1.13.2 - 21-Aug-2026 — Archon profile safeguards

### Added

- **Archon targets can now be selected by every profile currently available from Archon.** Current Mythic+, Raid Normal, and Raid Heroic are bundled now; High Keys and Raid Mythic appear automatically when complete data becomes available.

### Fixed

- **The target selector now shows Archon's verified difficulty range and never offers a placeholder dataset when generated data is missing.** Existing High Keys preferences keep their original meaning and fall back safely while that profile is unavailable.
- **Archon collection and packaging now fail closed on unexpected difficulty ranges, sample windows, stale source metadata, partial profiles, and one-through-five-profile archive layouts.**

### Updated

- **Bundled current Mythic+ and Raid Normal/Heroic target ratings were refreshed from the latest available Archon data.**

## 1.12.15 - 13-Aug-2026 — Drag fix and Archon target refresh

### Fixed

- **Panels now start dragging from the cursor on a fresh installation instead of jumping away from the click point.**

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.13 - 12-Aug-2026 — Retail 12.1 compatibility

### Updated

- **StatsPro now targets World of Warcraft Retail 12.1.0 only.**

## 1.12.12 - 12-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.11 - 11-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.10 - 10-Aug-2026 — Live dungeon Movement

### Fixed

- **Movement now shows its live percentage in dungeons and other restricted combat.** Speed buffs and slows update the HUD instead of falling back to `?%`.

## 1.12.9 - 10-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.8 - 09-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.7 - 08-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.6 - 07-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.5 - 05-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.4 - 04-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.3 - 03-Aug-2026 — Preset and font picker hotfixes

### Fixed

- **DPS and Tank Quick Setup presets now enable Hide Zero Values for offensive, tertiary, and defensive stats.** Empty optional rows stay out of the HUD immediately after previewing or applying either preset.
- **The font picker once again clearly highlights the row under the cursor while previewing fonts.**

## 1.12.2 - 03-Aug-2026 — Settings and runtime reliability

### Fixed

- **Settings now opens reliably even when a newly created FontString cannot accept a direct font during client startup.** Config labels inherit their owned FontObject before receiving text, and failed font rollbacks no longer call `SetText` on an unconfigured region.
- **Movement keeps its percentage contract during restricted combat without attempting to convert a protected yards-per-second value.** When the client withholds the number, StatsPro now reports an honest unknown state instead of reusing or inventing a percentage.
- **Rapid consecutive panel drags now keep the click guard until the newest drag finishes, preventing an older timer from opening Settings unexpectedly.**

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from Archon on 03-Aug-2026.**

## 1.12.1 - 01-Aug-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.12.0 - 01-Aug-2026 — Quick Setup and live combat stats

### Added

- **New players can preview Compact, DPS, or Tank directly on the real HUD before saving anything.** DPS includes secondary and tertiary stats plus gear condition, while Tank adds defensive rows in the same compact panel.
- **Profiles can now be exported and imported through a versioned, preview-first format.** Stats, Layout, and Appearance remain independently selectable, and every import creates a safe detached profile without overwriting existing assignments.

### Fixed

- **Crit, Haste, Mastery, and other permitted values now keep their live decimal display during restricted combat.** Crit follows its last verified paper-doll source, and Mastery target tooltips retain the clean percentage calculated by the game client.
- **Movement now follows the player's actual current speed, including slows, boosts, mounts, swimming, and flight.** Secret tertiary values use the same display-only safety boundary as secondary stats.
- **Quick Setup now survives combat transitions without saving a preview accidentally, and its DPS and Tank layouts stay compact without category headers or unnecessary primary-stat rows.** Fresh panel backgrounds are transparent by default.

## 1.11.1 - 31-Jul-2026 — Font startup follow-through and runtime fixes

### Fixed

- **SharedMedia fonts now activate through an attached FontObject and are accepted only after their effective font can be read back.** Saved loose-font choices remain intact while cold assets settle, pending fonts retry without poisoning the cache, and late registrations refresh the picker. Thanks again to [@tflo](https://github.com/tflo) for the outstanding investigation that identified the missing FontObject activation step.
- **Settings no longer opens as an empty window after the typography cleanup.** Custom labels now receive their locale-aware font before their first text assignment, with a strict regression check matching Retail's actual FontString contract.
- **Restricted-combat target tooltips now show live rating and percentage values when the client permits display, while clearly withholding Missing/Over comparisons that addon code cannot calculate safely.** Composite Crit shows an honest unknown value instead of choosing an arbitrary source.
- **Item-level and durability caches now recover from transient empty API reads with bounded retries and clear genuinely stale gear values once an empty result is confirmed.**
- **Preset checkboxes, language and font previews, and Profiles reopening now preserve the user's first action without duplicate refreshes or stale scroll state.**

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from Archon on 31-Jul-2026.**

## 1.11.0 - 31-Jul-2026 — Softer Settings, simpler sharing, and reliable fonts

### Changed

- **Profiles & sharing now focuses on direct copy, share, and stop-sharing actions for each specialization, with less common reset, role-default, and cleanup tools under Advanced.**
- **Settings now uses a softer blue theme and more readable typography.** Dropdowns open from the whole field without tiny arrows, and checkboxes use clear tick states with immediate feedback.

### Fixed

- **Loose SharedMedia fonts are now activated during cold startup, so saved custom fonts and the complete picker catalogue become available immediately while invalid or missing paths still fail safely.** Thanks to [@tflo](https://github.com/tflo) for the detailed testing and FontObject investigation.
- **Archon tooltips now show the live externally buffed percentage in restricted combat instead of an older value**, without using protected values for target or delta calculations.
- **Boxed-row hover fills, tabs, scrollbars, and title-bar icons now align and highlight consistently.** The empty Side-panel edit outline also no longer appears outside Split mode.
- **New characters no longer allocate an unused hidden settings record, and single-specialization Profiles views no longer waste space on a redundant status line.**
- **Appearance preset previews and programmatic checkbox changes now refresh cleanly without stale or duplicated visual state.**

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.21 - 30-Jul-2026 — Settings, profiles, and font polish

### Fixed

- **Late-loading SharedMedia fonts now keep picker previews, tooltips, and ordering aligned as the catalogue fills in.** Thanks again to [@tflo](https://github.com/tflo) for the exceptionally detailed font report and diagnostics.
- **Profile Manager actions now stay inside the available pane at narrow window sizes, and renamed profiles refresh their visible tooltips immediately.**
- **Settings dialogs now release hidden text focus and close only StatsPro-owned dropdowns, avoiding stale input or interference with another addon's menu.**
- **SwiftStats imports now keep account-wide choices separate and correctly mark imported appearance settings as custom.**

## 1.10.20 - 30-Jul-2026 — SharedMedia font startup recovery

### Fixed

- **SharedMedia fonts now survive cold client starts, and the font menu repopulates as late-loaded fonts become available.** Thanks to [@tflo](https://github.com/tflo) for the detailed report, diagnostics, and suggested fixes.

## 1.10.19 - 30-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.18 - 29-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.17 - 28-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.16 - 26-Jul-2026 — Combat stats, profiles, and release hardening

### Fixed

- **Restricted combat stats now keep updating live.** Temporary Haste procs and Bloodlust no longer leave the HUD frozen on an older value, while unreadable composite values remain safe and honest.
- **Held Archon tooltips now refresh with the current row state** and close safely when their row disappears or moves.
- **Profile and SavedVariables recovery is more resilient** to malformed or interrupted state without weakening rollback or future-schema protections.
- **Profile Manager now uses its footer space for content, resizes safely with the game window, and keeps localized fallback text in the selected output language.**
- **The intentionally chosen Ko-fi heart is restored beside the Settings title-bar controls.**

### Improved

- **Release packaging and marketplace publication now use stricter credential, artifact, process, redirect, and version-boundary checks.**

## 1.10.15 - 25-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.14 - 24-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.13 - 23-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.12 - 22-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.11 - 21-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.10 - 20-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.9 - 19-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.8 - 16-Jul-2026 — Durability login recovery

### Fixed

- **Durability now recovers automatically when equipped-item data is still loading after login or reload.** It no longer stays at `?` until visiting a vendor, changing equipment, or leaving combat.
- **Durability and Repair Cost now recover independently.** Delayed durability data no longer consumes the retry budget needed for repair-cost loading.

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.7 - 16-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.6 - 15-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.5 - 14-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.4 - 13-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.10.3 - 13-Jul-2026 — Reliability and release hardening

### Fixed

- **Profile switching now recovers safely after interrupted specialization or context changes.** Automatically generated profile names stay within their limits, and invisible Unicode line or paragraph separators are rejected.
- **Restricted durability keeps the last complete reading instead of replacing it with partial data.** Late item-tooltip hydration also uses bounded retries so Repair Cost can recover without endless refresh work.
- **The font picker receives the first Escape keypress, while profile and Settings confirmations close before combat can make them unsafe.**

### Improved

- **Distribution updates are now more reliable across GitHub, CurseForge, Wago, and WoWInterface, including interrupted-release recovery and exact platform-version checks.**
- **The public guide and screenshot gallery now reflect the current Profile Manager, appearance presets, and Settings layout.**

## 1.10.2 - 12-Jul-2026 — Profiles, presets, and Settings overhaul

### Added

- **Profiles now follow each character and specialization automatically.** Existing settings migrate safely, while each spec can keep its own visible stats, layout, colors, and defensive choices.
- **A new Profile Manager supports creating, duplicating, renaming, assigning, swapping, copying selected setting groups, resetting, deleting, and reviewing profiles across visited characters.**
- **Role templates and bulk actions can seed future Tank, Healer, and Damage profiles, reuse one profile across known specs, or split shared specs into independent copies.**
- **SwiftStats import now creates an independent profile for the current character and spec.** `/ss reset` resets only the active profile, while `/ss wipe` and `/ss reset all` explicitly reset all StatsPro data.
- **Six appearance presets—Default, Classic, Clean Dark, Midnight, Monochrome, and High Contrast—support live preview, Apply, and Cancel without changing layout, visible stats, language, or assignments.** Default matches the new 14px, full-opacity, outlined, 15%-background HUD style with per-stat value colors.
- **Fresh and reset profiles now use the Default presentation:** rating and percentage values, full labels, Mythic+ tooltip targets, and stat-matched value colors.
- **When frames are unlocked, opening Settings shows clear panel outlines and drag handles outside combat, making panel placement easier.**
- **Settings now provides two compact title-bar icons that open copy-ready Ko-fi and project contact links.**

### Improved

- **Settings has been rebuilt with a polished three-tab shell, consistent controls, clearer states and tooltips, localized labels, and a responsive scroll area.** It adapts live to resolution or UI-scale changes and keeps long labels reachable.
- **Reset now sits directly below Manage in the active-profile header, while Ko-fi and Contact sit beside the title-bar close control.** The redundant bottom Close row is gone, leaving more room for settings.
- **Archon target hovers remain useful when Midnight restricts live stat values.** They retain target metadata, show a clearly labelled last-known comparison when available, and recover exact comparisons when clean reads return.
- **Section headers are brighter, cold-combat panel geometry stays readable, and wide-screen panel positions are preserved.**

### Fixed

- **Crit now matches Blizzard's paper-doll aggregation, Versatility no longer shows partial totals, and Armor uses the documented effectiveness API.**
- **Item level refreshes from Blizzard's authoritative event and floors equipped and overall values like the Character panel, including correct warning thresholds.**
- **Missing or invalid fonts recover safely; enGB and localized AddOn-list summaries use the correct presentation; font-coverage warnings wrap correctly and use localized language names instead of internal script codes.**
- **Repair cost retries are bounded when item data is incomplete, avoiding endless refresh work while preserving later recovery.**
- **Color previews no longer interfere with another addon's picker or persist when cancelled, closing Settings, reloading, or logging out.**
- **Newer-schema SavedVariables remain inspectable but read-only, preventing an older StatsPro build from overwriting newer data.**
- **Profile dialogs preserve the expected Escape order; long localized controls such as Worst Slot fit cleanly, and any truncated Settings text remains available through its tooltip.**
- **The Appearance tab now removes unused preview space, keeping Typography directly below presets until preview actions are actually needed.**
- **Profile Manager now shows Blizzard's localized specialization names for offline characters instead of raw numeric spec IDs.**
- **Checkbox labels now keep a clear visual gap from their checked-state icons throughout Settings.**

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from 12-Jul-2026 Archon data.**

## 1.9.59 - 10-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.58 - 09-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.56 - 08-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.55 - 07-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.54 - 06-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.53 - 05-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.52 - 03-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.51 - 02-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.50 - 01-Jul-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.49 - 30-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.48 - 29-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.47 - 28-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.46 - 26-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.45 - 25-Jun-2026 — PTR marketplace compatibility

### Fixed

- **PTR compatibility now publishes through marketplaces while WoWInterface still exposes only Midnight aggregate metadata.** The addon still advertises Retail 12.0.7 and PTR 12.1.0 in its TOC.

### Changed

- **Retail compatibility metadata now targets 12.0.7 and the 12.1.0 PTR.** StatsPro no longer advertises the retired older interface in the TOC or public compatibility copy.

## 1.9.43 - 25-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.42 - 24-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.41 - 21-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.40 - 20-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.39 - 19-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.38 - 18-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.37 - 17-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.36 - 16-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.35 - 15-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.34 - 14-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.33 - 12-Jun-2026 — Runtime and release hardening

### Fixed

- **Stats and repair rows now recover after temporarily unreadable Midnight data** instead of remaining blank or stale.

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.30 - 12-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.29 - 11-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.28 - 10-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.27 - 09-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.26 - 08-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.25 - 06-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.24 - 03-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.23 - 02-Jun-2026 — Movement speed display

### Fixed

- **Movement now matches the Blizzard character panel instead of the highest possible speed mode** — ground mounts no longer show the faster flying value while grounded, and run-speed buffs correctly update back down when they expire.

### Changed

- **The tertiary Speed row and setting are now labelled Movement across supported languages**, while existing choices remain unchanged.

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.22 - 01-Jun-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.21 - 31-May-2026 — HUD fixes and release checks

### Fixed

- **Rating rows stay visible through protected or missing stat reads** — rating-only rows such as Versatility and Speed no longer disappear when a percentage, bonus, or protected read is unavailable while the rating itself is still available.
- **Initial HUD refreshes no longer surface addon errors** when stats are temporarily unreadable during login or `/reload`.
- **Invalid saved display or language choices now fall back safely** instead of leaving their dropdowns inconsistent.
- **Item Level remains visible when labels are hidden** — hidden-label mode keeps the enabled Item Level values aligned with the rest of the HUD instead of suppressing the row.

## 1.9.20 - 31-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.19 - 30-May-2026 — Rating rows, HUD layering, and release checks

### Fixed

- **Rating-only offensive and tertiary rows stay visible when their rating is available** — rows such as Versatility and Speed no longer disappear in rating-only mode when the percentage or bonus read is missing, zero, or protected while the rating itself is readable.
- **Stats panels now sit behind raid frames and other higher-priority UI** — the always-on HUD uses background frame strata instead of overlapping gameplay panels.

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.18 - 29-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.17 - 28-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.16 - 27-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.15 - 26-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.14 - 25-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.13 - 24-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.12 - 23-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.11 - 22-May-2026 — Combat crit fallback hardening

### Fixed

- **Crit updates stay safer when spell crit reads are protected in combat** — StatsPro now guards the spell-crit fallback path so melee/ranged crit can continue driving the HUD when Midnight returns protected spell crit values.

## 1.9.10 - 21-May-2026 — Midnight combat stat fixes

### Fixed

- **Stats now keep updating more reliably during combat and Mythic+ runs** when Blizzard temporarily protects stat reads.
- **Hidden zero-value rows stay hidden when their stat becomes protected in combat** — absent stats no longer pop back onto the HUD as misleading `0` rows.
- **Right-click no longer opens Settings during combat** — accidental clicks in keys will not bring up the configuration window.

### Improved

- **`/ss debug live` now gives better support output for combat stat reads** — diagnostics report live Crit, Haste, Mastery, and Versatility API states when a key still needs investigation.

## 1.9.9 - 21-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.8 - 20-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.7 - 19-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.6 - 18-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.5 - 17-May-2026 — Help and documentation cleanup

### Fixed

- **`/ss help` now lists every supported discovery command** — the in-game help text includes the `/statspro` alias and `/ss help` itself, matching the README and marketplace command lists.

### Improved

- **README and marketplace descriptions now cover all supported WoW addon locales** without a hardcoded locale count.
- **README, CurseForge, and WoWInterface descriptions now include complete text command lists** alongside the command image.

## 1.9.4 - 17-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.3 - 16-May-2026 — Runtime and release hardening

### Fixed

- **Versatility no longer briefly appears as `0.0%`** when it is temporarily unreadable after login or during combat.

## 1.9.2 - 16-May-2026 — Archon target refresh

### Updated

- **Bundled M+ High Keys and Raid Mythic All Bosses target ratings were refreshed from latest Archon data.**

## 1.9.1 - 15-May-2026 — Localization polish

### Improved

- **Archon target hovers and `/ss` confirmations now follow the selected output language** — target tooltip labels, snapshot month names, and normal slash-command responses localize together, while `/ss debug*` diagnostics remain English for support.

## 1.9.0 - 15-May-2026 — Archon target tooltips

### Added

- **Archon target tooltips for secondary stats** — hover Crit, Haste, Mastery, or Versatility to compare your current rating against generated Archon targets, including Target, Current, Missing / Over / Matched, and the snapshot source date.
- **Mythic+ and Raid target profiles** — choose whether hover targets use Archon M+ High Keys or Raid Mythic All Bosses data from `/ss` → Layout → Value Display → Tooltip Targets.
- **Generated target data for every current Midnight spec** — the bundled snapshot covers all 40 Retail specs, including Demon Hunter Devourer, with no in-game web requests or runtime scraping.

### Improved

- **Archon tooltip percentages now account more accurately for stat conversion, Mastery scaling, and diminishing returns.**
- **Target hover presentation is easier to scan** — labels now use colons, snapshot dates use `DD-Mmm-YY`, Current can inherit the stat color when Match Value Color to Stat is enabled, and Missing / Over / Matched keep their own status colors.

### Fixed

- **StatsPro now appears under Combat in the modern AddOn List** across supported client locales, while keeping legacy `X-Category` metadata for addon managers.
- **Target hover rows no longer block normal panel interactions** such as right-click settings and drag behavior.
- **Archon tooltips no longer error or show invalid comparisons** when the current rating is unavailable.

### Changed

- **The project logo is cleaner and easier to read at small sizes** — the old `SP` monogram header was removed so the icon focuses on the StatsPro HUD itself.

## 1.8.0 - 14-May-2026 — Readability and branding

### Added

- **Readability controls in Appearance** — choose Text Outline (`None`, `Outline`, or `Thick Outline`) and add an optional translucent panel background without changing the default transparent HUD.
- **Localized settings labels for the new controls** across all 11 retail locales.

### Changed

- **StatsPro branding has been refreshed** — the README logo and packaged AddOn List icon now use the current stats-panel logo.

## 1.7.1 - 10-May-2026 — Runtime hardening

### Fixed

- **Rare unreadable or malformed stat values no longer break the HUD.**
- **Closing Settings, switching color swatches, or resetting defaults now reliably cancels unconfirmed color previews.**
- **Font and locale hover previews restore reliably** — closing the font picker or language dropdown after browsing previews now forces the committed font back onto the HUD instead of occasionally leaving a hovered preview active.
- **`/ss debug bucket` no longer errors** when stat values are temporarily unreadable.

## 1.7.0 - 10-May-2026 — Defensive and gear feedback pass

Suggested by [@tflo](https://github.com/tflo) in issues #2, #3, and #4. Thank you for the detailed feedback and testing notes.

### Added

- **Optional Stagger row for Brewmaster Monks** — Stagger now lives with the Defensive stats and has its own checkbox and color swatch. It stays hidden for non-Brewmaster specs even when zero values are shown.

### Changed

- **Item Level now belongs to Gear** — Sectioned mode groups iLvl under the Gear heading with Durability and Repair, and fresh/reset Split layouts send Item Level to the side panel with the other gear rows.
- **Block is class-aware** — Block stays visible for Warriors, Paladins, and Shamans, but hides on classes that cannot block even when `Hide Zero Values` is off. Dodge and Parry remain unchanged.

## 1.6.4 - 08-May-2026 — Verification and startup hardening

### Fixed

- **Item Level follows the selected language on the HUD** — the row now localizes with the rest of the stat labels instead of always showing `iLvl`.
- **Corrupted saved settings no longer prevent StatsPro from starting**; invalid values fall back safely.
- **Legacy settings with invalid version data now migrate safely** instead of being skipped.

## 1.6.2 - 06-May-2026 — Item Level row alignment fix

### Fixed

- **Item Level remains on one line in Sectioned mode**, keeping its separator and every row below it aligned at narrow panel widths.

### Changed

- **Item Level separator is now a gray pipe** (`iLvl: 277 | 277`) instead of a gray slash, matching the visual style used between rating and percent on Crit, Haste, Mastery, Vers, Leech, and Speed.

## 1.6.1 - 06-May-2026 — Performance hardening

### Improved

- **Item Level now updates promptly after gear or bag changes** with less background work.
- **Hidden stat panels now use fewer resources.**
- **Refresh Rate changes are more efficient** without affecting live Appearance previews.

### Fixed

- **Invalid saved Scale, Font Size, Text Opacity, or Refresh Rate values now fall back safely.**
- **Versatility rating reads are skipped when Rating display is off** while percentage display continues updating normally.

## 1.6.0 - 05-May-2026 — Item Level + configurable layout blocks

### Added

- **Item Level row** — optional `iLvl` display showing equipped / overall item level, with a warning color when your bags significantly out-level what you are wearing. Suggested by [@tflo](https://github.com/tflo) (issue #1).
- **Configurable Split mode** — choose which logical blocks live in the side panel: Character, Item Level, Offensive, Tertiary, Defensive, Durability, and Repair Cost.
- **Independent Repair Cost toggle** — repair cost can now be shown without also enabling Durability.
- **Stats / Layout / Appearance settings tabs** — settings are reorganized around what you are changing: stat rows, frame/layout behavior, and visual/localization choices.

### Fixed

- **Repair Cost now appears automatically** when delayed item data becomes available after login or visiting a vendor.
- **Armor damage reduction no longer flickers to 0 during transient unreadable 12.x stat reads** — the addon keeps the last clean value until fresh readable data arrives.
- **Korean, Chinese, and Russian font compatibility is more reliable** across Blizzard font variants.
- **Invalid saved color values no longer break rendering** and now fall back safely.
- **Sectioned mode now matches the new layout model** — it shows headers for visible Character, Item Level, Offensive, Tertiary, Defensive, and Gear blocks instead of only the old Defensive divider.
- **Settings launcher localization stays in sync** after language changes.

### Changed

- **Repair Cost is OFF by default for fresh/reset profiles** so it only appears when explicitly enabled.

## 1.5.0 - 04-May-2026 — Right-click opens Settings

### Added

- **Right-click on the stats panel opens Settings** — no need to remember `/ss`. Works regardless of whether the panel is locked or unlocked. Drag-aware: drag-then-release won't accidentally open Settings.

### Behavior change

- Locking the panel no longer makes it click-through to the underlying UI. Right-click on the panel now opens Settings; left-click does nothing visible. **Trade-off:** if your panel sits over the gameplay area, right-click-drag camera control through the panel area no longer works. Recommended fix: drag the panel to a margin / corner where click-through doesn't matter, or use `/ss hide` to temporarily hide it.

Suggested by [@tflo](https://github.com/tflo) (issue #1).

## 1.4.0 - 04-May-2026 — Stamina row

### Added

- **Show Stamina** — new optional toggle in Stats → Primary Stat Ratings, default OFF. Sits next to Show Main Stat with its own color picker (default pastel green). Shows your Stamina value (the third primary stat — contributes to your max health pool), with raid buffs / flask / food included. Useful for tanks watching effective HP and for any spec wanting to see the contribution of consumables.

Suggested by [@tflo](https://github.com/tflo) (issue #1).

## 1.3.2 - 03-May-2026 — Localization polish

### Fixed

- **Font picker on CJK clients without LibSharedMedia** — Korean / Simplified Chinese / Traditional Chinese installs without an LSM-providing addon (BigWigs, ElvUI, etc.) now see the canonical client-shipped script-native font as an additional picker option, and the dropdown caption matches what's actually rendering on screen. No change on non-CJK clients or with LSM installed.
- **Auto-language dropdown nested parens** — Russian / Spanish / Portuguese / Korean / Chinese clients no longer see `Auto (current: <Lang> (English))`; the English suffix is stripped from the Auto display only — explicit-pick menu items keep the full bilingual label for disambiguation.

## 1.3.1 - 03-May-2026 — Branding fix

### Fixed

- **AddOn List icon updated** to our own StatsPro logo (was a legacy fork-era icon).

## 1.3.0 - 03-May-2026 — Auto main stat + text opacity

Both features in this release were suggested by **tflo** (GitHub Issue #1) — a fellow WoW addon developer (PetWalker, Auto Quest Tracker Mk III, Goyita, Move 'em All, Auto Discount Repair, and several others). Thank you for the thoughtful and detailed feedback — much appreciated!

### Added

- **Show Main Stat** — new toggle that auto-detects your spec's primary stat (Strength / Agility / Intellect) and shows only that one. Replaces the three separate "Show Strength / Agility / Intellect" toggles — your Brewmaster's Agility, your Mage's Intellect, your Warrior's Strength all auto-resolve from the modern spec API. The two non-main primary stats are practically irrelevant to any spec, so this saves screen space without losing useful information. A single Main Stat color picker sits next to the toggle in Stats → Primary Stat Ratings (default gold) — change it once, applies to whichever stat your active spec uses.
- **Text Opacity slider** — adjust panel text transparency (25%–100%, default 100%). Located in the Appearance tab directly under Font Size. Useful if you find the default text too prominent and prefer a more subtle on-screen look (try 80–90% — what tflo originally suggested).

### Migrated

- Show Main Stat replaces the separate Strength, Agility, and Intellect toggles. It turns on automatically if any of those rows was enabled; otherwise it remains off.
- The three primary-stat colors are replaced by one Main Stat color. Existing custom colors carry over when possible; users with different colors for each stat may need to choose a new shared color.

## 1.2.2 - 02-May-2026 — Repair cost loads correctly after login

### Fixed

- **Repair cost now appears automatically after login** once item data is ready, without toggling the setting or swapping gear.

## 1.2.1 - 02-May-2026 — Settings window adapts to small screens

### Fixed

- **Settings window now fits on low-resolution screens and high UI-scale setups.** Previously the Reset and Close buttons could sit below the visible screen edge if your game window was small (e.g. 1024×768) or your UI Scale slider was set high — the window is now capped to ~90% of the game-window height and the inner tabs scroll if content overflows. At typical resolutions (1080p / 1440p / 4K with default UI scale) you'll see no change.

## 1.2.0 - 01-May-2026 — Full settings UI localization

### Added

- **The entire Settings window now localizes** — tabs, section headers, every checkbox / slider / dropdown label, buttons, the launcher tooltip, and the font-coverage warning. All 11 retail locales covered, with live updates on Language dropdown change without `/reload`. enUS and ruRU are native quality; the other nine (deDE / esES / esMX / frFR / itIT / ptBR / koKR / zhCN / zhTW) are best-effort drafts — native-speaker corrections welcome via GitHub Issues.

### Fixed

- **Turning on Show Repair Cost now displays the current value immediately** instead of waiting for a gear change.
- **Settings UI labels no longer render as `?`-boxes** when previewing or committing a non-Latin locale (Russian / Chinese) on an English client. Settings labels now auto-switch to a glyph-compatible font — same logic the stat panels were already using.
- **Section headers no longer corrupt non-ASCII letters** when rendered uppercase in localized languages. Previously Russian "Основные характеристики" produced byte garbage at the section header on non-Russian clients.
- **Font picker hover-preview no longer leaves panels stuck on a previewed font** after closing the picker. Closing without picking always reverts to the committed font, including edge cases with rapid scrolling and unusual close paths.
- **Hovering a language preview no longer leaves panels on a fallback font** after committing a different locale — e.g. hovering Russian then clicking German on an English client used to leave panels rendered in Arial Narrow despite German only needing the default Latin font.
- **Closing the Settings window via Esc no longer leaves orphan dropdown menus** visible on screen.
- **Reset to Defaults now correctly restores the Settings window's font** along with everything else.

### Improved

- **Font picker hover-preview is smoother during rapid scrolling** — redundant re-applies are deduped, and the mouse drifting to picker padding auto-cancels the preview instead of leaving it stuck.
- **Font Size and language previews feel more responsive**, and the font picker opens faster with large SharedMedia lists.

### Known limitations

- **Korean / Chinese label preview on non-CJK clients** still requires a SharedMedia font with CJK coverage installed (unchanged from prior versions). Without one, labels render as `?`-boxes; the inline warning makes the issue visible.

## 1.1.8 - 30-Apr-2026 — Settings UI restructure + multi-column font picker

### Added

- **Multi-column font picker replaces the alphabetical sub-menu dropdown.** Click the Font field in Appearance → Typography and the full font list opens as a scrollable 3-column grid — no more drilling through `2-A` / `B-C` / `D-F` letter buckets. Hover any font to preview it on your panels live; click to commit; close the picker without picking to revert. The currently-selected font is tinted and the grid auto-scrolls to center it on open.
- **Hover-preview for the Language dropdown.** Open Appearance → Localization → Language and hover any locale to see your panel labels switch live to that language. Close the dropdown without clicking to revert; click to commit. When your committed font can't render the hovered locale's glyphs (e.g. Russian on an English client with the default Latin-only font), the preview also temporarily switches to a glyph-compatible fallback so labels render correctly during hover — same auto-switch the commit path already does.
- **Per-stat color customization for Strength, Agility, and Intellect.** Each primary stat now has its own inline swatch, and existing custom primary-stat colors are preserved on upgrade.

### Changed

- **Settings tab order is now `Stats | Defensive | Appearance`** (was `Display | Stats | Defensive`). The former "Display" tab is renamed to "Appearance" and moved to the end — new users land on Stats first (most common configuration); appearance tweaks are one tab away when needed. The settings window also reopens on Stats by default.
- **Display Format toggles moved from Appearance to Stats tab top** — Show Rating / Show Percentage / value-color toggles now live next to the stat toggles they affect, instead of in a separate tab.
- **Appearance tab reorganized** — sliders are grouped under their conceptual section instead of trailing as orphan rows. Frame & Position holds Visibility / Lock / Layout / Scale / Refresh Rate; Typography holds Font / Font Size; Localization sits at the bottom (typically set once and never revisited).
- **Tertiary stats (Leech / Avoidance / Speed) now use a 2-column grid** matching Offensive and Defensive sections, instead of a single-column list.
- **Inline color swatches everywhere.** Offensive stat toggles (Crit / Haste / Mastery / Versatility) and the value-color picks for Show Rating / Show Percentage now use the same inline-with-checkbox swatch layout already used in Defensive and Tertiary sections — replacing the older mix of inline and separate-row swatches.

## 1.1.7 - 30-Apr-2026 — Polish & UX

### Fixed

- **Font dropdown caption now updates immediately after a language switch triggers an automatic font swap.** Previously the dropdown still showed the old font name even though the active font had changed — for example, switching to Russian on an English client silently auto-switched to Arial Narrow but the dropdown kept saying "Friz Quadrata TT".
- **Launcher description text in the Blizzard AddOns panel no longer clips off the right edge** on narrow Settings windows or low-resolution displays.

### Added

- **`/ss reset` slash command.** Resets all settings to defaults without opening the settings window — handy for quick recovery without losing the current screen context.

## 1.1.6 - 29-Apr-2026 — Settings UI polish

### Fixed

- **Durability color swatch is now always clickable.** Previously it appeared greyed out and unresponsive when "Auto Color by Threshold" was on (the default). The override color you pick still takes effect only when Auto Color is turned off — nothing else changed about the threshold behavior.
- **Tertiary stats sub-toggles (Show Leech / Avoidance / Speed) now form a clean single-column layout** with their color swatches aligned vertically. Previously the 3-stat 2-column grid produced an asymmetric L-shape of swatches.
- **All color swatches across Settings now form clean aligned columns**, regardless of label length or chosen language. Previously swatches drifted horizontally based on rendered label width — e.g. "Crit Color:" and "Versatility Color:" pushed swatches to different x positions per row.
- **Color swatches throughout Settings now have consistent sizing.** Previously the labeled "Stat Color:" pickers in the Display tab used larger swatches than the inline checkbox swatches in Stats / Defensive tabs — visually inconsistent. Now all swatches share one size and styling.
- **Section header color swatches (e.g. the shared Primary stat swatch next to the "PRIMARY STAT RATINGS" header) now sit right next to the header text** with the same gap as everywhere else, instead of at a fixed offset that left wide empty space.
- **Third-party font replacements no longer change StatsPro's default font unexpectedly.** Installed fonts can still be selected manually.
- **Display tab dropdowns (`Display Mode`, `Language`, `Font`) now share a single column with matching width.** Previously the `Display Mode` dropdown sat far to the right while the other two clung close to their labels and rendered at three different sizes. All three now share the same left edge (column adapts to label widths in any locale) and the same body width. The Language dropdown's collapsed text is shown in compact form (e.g. `English` / `Русский` / `中文 简体`) so it fits without truncation; the menu still shows full descriptive labels when opened.
- **Removed unnecessary empty space below Language** when no font-coverage warning is shown.
- **The Font dropdown remains usable with large SharedMedia libraries** by grouping long font lists into compact alphabetical submenus.

### Added

- **Localized stat-color labels and their alignment now update immediately** when Language changes, without `/reload`.

## 1.1.5 - 29-Apr-2026 — Honest font coverage on cross-locale picks

### Fixed

- **Selecting Russian on a non-Russian client now switches to Blizzard's Arial Narrow automatically** for clearer Cyrillic text.
- **Existing cross-locale language choices now recover to a compatible font automatically** on the next login.
- **The font-coverage warning now appears correctly** when the selected locale still lacks a compatible font.

### Known limitations

- **Korean / Chinese on non-CJK clients** still requires a SharedMedia font with CJK coverage (NotoSansCJK, SourceHanSans, WenQuanYi, etc.) — Blizzard doesn't ship CJK glyphs on non-CJK client builds, and bundled CJK fonts are too large (5-20MB) to ship inside the addon. Install one of the SharedMedia CJK addons from CurseForge for clean rendering. Without one, labels render as `?`-boxes and the inline warning will stay visible.

## 1.1.4 - 28-Apr-2026 — LSM CJK font auto-detect

### Fixed

- **Common SharedMedia CJK fonts no longer trigger false coverage warnings**; NotoCJK and SourceHan also work correctly for Russian.

### Known limitations

- **Some CJK fonts with generic filenames may still show a false coverage warning**; you can ignore it or report the font family on GitHub Issues.
- **With multiple CJK fonts installed, automatic selection may not choose your preferred font**; select it manually for best results.

## 1.1.3 - 28-Apr-2026 — Settings window layering fix

### Fixed

- **Settings now opens above raid frames and other HUD add-ons.**

## 1.1.2 - 28-Apr-2026 — Fix empty panels + empty settings on v1.1.x

### Fixed

- **Panels render empty and settings window opens blank on v1.1.0 / v1.1.1.** Hotfix — no DB reset needed, all preferences preserved.

## 1.1.1 - 28-Apr-2026 — Migration fix for opted-out users

### Fixed

- **Migration honors the v1.0.x "use localized labels = off" opt-out** — earlier v1.1.0 adopters with the toggle off were silently re-enabled. If affected: open Display → Localization → pick "English".

## 1.1.0 - 28-Apr-2026 — Manual locale override + auto-switch font

### Added

- **New Language dropdown in Display → Localization** lets you choose any supported locale regardless of the WoW client language, replacing the earlier localization toggle.
- **Auto-switch font when picked locale needs glyphs the current font lacks.** Saves your previous font, switches to the locale-aware default, restores on switching back. Manually picking a font clears the auto-switch memory.
- **Inline warning under the Language dropdown** when no installed font covers the picked locale's glyphs. Doesn't block the choice.

### Known limitations

- **LSM CJK fonts treated as Latin-only by the auto-switch logic** — picking a CJK locale fires a "font may not cover glyphs" warning even if your LSM font does cover them. Workaround: pick the LSM font manually via the Font dropdown after switching locale.

## 1.0.12 - 27-Apr-2026 — Per-locale TOC Notes

### Added

- **The AddOn List description is now localized** for all supported non-English retail locales. Native-speaker corrections are welcome via GitHub Issues.

## 1.0.11 - 27-Apr-2026 — Localized color-picker labels + Localization toggle preview fix

### Added

- **Color-picker rows in the Display tab now show localized stat names** (e.g. ruRU `Крит Цвет:`, zhCN `暴击 颜色:`, deDE `Krit Farbe:`). The two non-stat rows ("Rating Color" / "Percentage Color") still show those words in English; only "Color" is localized.

### Fixed

- **Localization-toggle previews no longer render as `?` boxes on CJK clients.**

## 1.0.10 - 27-Apr-2026 — Locale-aware default font (CJK fix) + RGBToHex hardening

### Fixed

- **Localized stat labels now render correctly out of the box on CJK clients** with a locale-appropriate default font.
- **Existing users on the old default font upgrade automatically**, while explicit font choices are preserved.
- **Font re-applies cleanly within the upgrade session** — no broken-glyph flash for CJK users until next `/reload`.
- **Out-of-range saved color values now fall back safely** instead of breaking color rendering.

## 1.0.9 - 27-Apr-2026 — Carry forward settings from upstream SwiftStats (TaylorSay)

### Added

- **One-time settings carry-forward from the original SwiftStats by TaylorSay.** Users moving from CurseForge SwiftStats to StatsPro keep their panel position, font, scale, and per-stat colors on first launch.

## 1.0.8 - 27-Apr-2026 — Primary stats now show effective (buffed) values + armor combat-taint guard

### Fixed

- **Primary stats now match Blizzard's character sheet while buffed** instead of showing an understated base value.
- **Armor damage reduction no longer disappears mid-pull** when Midnight temporarily restricts the underlying stat data.

## 1.0.7 - 27-Apr-2026 — Translation polish + Korean Armor/Defensive disambiguation

### Fixed

- **The Defensive panel no longer freezes in Split mode** when all Offensive stats are disabled.
- **One-time SwiftStats settings import now runs reliably on first login** regardless of addon load order.
- **koKR: Armor and Defensive section header no longer collide.** Armor stays `방어`; Defensive divider becomes `수비`.
- **koKR: Parry/Block now distinguishable.** Parry `쳐막`, Block `막기` (matches WoW Korean client / community convention).

### Changed

- **Translation polish across deDE / esES / esMX / frFR / itIT / ptBR / ruRU.** Most 3-char abbreviations expanded to 4-char readable forms. Selected swap-outs:
  - **ruRU:** Parry `Пар` → `Пари`, Leech `Кров` → `Вамп`, Durability `Прч` → `Проч`.
  - **deDE:** Vers `Viel` → `Viels`, Strength `Stä` → `Stär`, Durability `Halt` → `Haltb`.
  - **frFR:** Strength `For` → `Forc`, Durability `Dur` → `Dura`, Dodge `Esq` → `Esqu`.
  - **esES / esMX:** Haste `Cel` → `Cele`, Leech `Suc` → `Robo`, Strength `Fue` → `Fuer`, Agility `Agi` → `Agil`, Dodge `Esq` → `Esqu`.
  - **itIT:** Parry `Par` → `Para`, Armor `Arm` → `Armat`, Strength `For` → `Forz`, Agility `Ag` → `Agil`, Repair `Rip` → `Ripa`.
  - **ptBR:** Strength `For` → `Forç`, Agility `Agi` → `Agil`, Dodge `Esq` → `Esqu`.
  - enUS / zhCN / zhTW unchanged (already match official WoW client terminology).

## 1.0.6 - 27-Apr-2026 — Localized stat labels (all 11 WoW locales)

### Added

- **Stat labels now display in your WoW client's language by default** across all 11 retail locales (deDE, esES, esMX, frFR, itIT, koKR, ptBR, ruRU, zhCN, zhTW; enUS unchanged). Hand-curated short forms matching StatsPro's compact 4-7 char visual language. Examples: ruRU `Крит / Хаст / Маст`, zhCN `暴击 / 急速 / 精通`, deDE `Krit / Tempo / Meist`.
- **Sectioned-mode divider is also localized** (e.g. ruRU `— Защита —`, zhCN `— 防御 —`, frFR `— Défense —`).
- **"Use localized stat names" toggle on the Display tab** — non-English clients can switch back to compact English labels. Hidden on enUS clients.
- **Translation quality note** — ruRU is user-confirmed; the other 9 locales are best-effort drafts. Native-speaker corrections welcome via GitHub Issues.

### Fixed

- **Repair-row label no longer flickers blank for one frame after a font change.** Pre-existing v1.0.5 issue; closed here because the bug becomes more visible with non-English labels.

### Behavior change for non-English-locale users

- **First `/reload` after upgrade switches your panel from English to localized labels.** To keep English: Display tab → Localization → uncheck "Use localized stat names". enUS clients see no change.

### Known limitation

- **Stat Colors color-picker rows in the settings window still show English labels.** The on-screen panel is fully localized; only the config-UI rows aren't yet.

## 1.0.5 - 26-Apr-2026 — Offensive toggles + leak-free reset

### Added

- **Master "Show Offensive Stats" toggle on the Stats tab** — Crit / Haste / Mastery / Versatility each have their own visibility checkbox plus a master toggle. Includes an opt-in `Hide Zero Values` filter (default off).
- **`/ss debug` slash subcommand** — prints addon, settings, and panel diagnostics for troubleshooting.

### Fixed

- **Defensive sub-toggles now grey out when master is off** (matches existing Tertiary / Durability dependency-disable pattern).
- **Reset to Defaults now refreshes the existing Settings window correctly** without duplicated or orphaned controls.
- **Repair coin moved to its own row below stats** — was sharing a row with the `Repair:` label and could overlap stat content in narrow panel layouts (visual mash like `Repair55..88..12`).

## 1.0.4 - 26-Apr-2026 — Combat-safe lock toggle

### Fixed

- **Lock Frames changes made during combat now apply correctly** when combat ends.
- **Imported SwiftStats colors no longer remain linked to the original add-on**, so editing colors in either add-on does not alter the other.
- **SwiftStats imports now receive all StatsPro defaults** even when legacy version data happens to match.

### Improved

- **Repair cost uses its own auto-fit row** — the panel widens only when the complete repair row is wider than the stat rows, while stat columns retain their compact alignment.
- **Tertiary sub-toggles grey out when master is off** (matches Defensive tab pattern).
- **Font dropdown refreshes on each open** — fonts registered via LibSharedMedia after StatsPro loads now appear without `/reload`.

## 1.0.3 - 26-Apr-2026 — Refresh-rate slider

### Added

- **Refresh Rate slider** on the Display tab (range `0.1s – 1.0s`, default `0.5s`) replaces the old manual console workaround.

## 1.0.2 - 26-Apr-2026 — Dynamic version display

### Fixed

- **Settings and Blizzard's AddOns panel now show the current StatsPro version** instead of a stale hardcoded value.

## 1.0.1 - 26-Apr-2026 — Single-column display polish

### Changed

- **Single-column layout when only one display dimension is on** — toggling `Show Rating` or `Show Percentage` off now stacks every visible number in one RIGHT-justified column. Previously non-rating rows (Primary / Defensives / Durability / Repair) collapsed to a degenerate empty layout in the value column.

### Fixed

- **Single-display modes no longer leave a wide gap or truncate percentages.**
- **Protected in-combat stat text no longer causes repeated UI errors.**

## 1.0.0 - 26-Apr-2026 — Initial release

First public release under the StatsPro name. Inspired by SwiftStats v2.1 by TaylorSay (MIT), with substantial StatsPro-specific development.

### Added

- **Defensive stats panel** — Dodge, Parry, Block, Armor (as % damage reduction). Independent visibility toggle, per-stat color swatches, hide-zero option.
- **Durability tracking** — choose average or worst-slot percentage with familiar one-decimal precision.
- **Auto-color durability** — green ≥60%, yellow ≥30%, red <30%. Override via custom color when auto-color is off.
- **Repair cost** — live vendor-style gold, silver, and copper display on its own line below durability.
- **Display modes** — Flat (one panel, all stats), Sectioned (one panel with `— Defensive —` divider), Split (separate draggable panels).
- **Multi-panel positioning** — defensive panel independently draggable in Split mode.
- **Master visibility toggle** — show/hide all panels via checkbox or `/ss toggle`.
- **Settings UI rewrite** — three-tab config window (Display / Stats / Defensive) with inline color swatches and dependency-aware enable/disable.
- **Scrollable settings window** — full Stats / Defensive content reachable on small monitors and windowed-mode layouts. Scroll resets to top on tab switch.
- **Native Blizzard Settings panel integration** — registers under `Esc → Options → AddOns → StatsPro`. Coexists with `/ss` and the launcher button.

### Changed

- **Default text alignment** — `RIGHT` (was `LEFT`). Migrated automatically; explicit user choices preserved.
- **Armor damage reduction remains stable** when Midnight temporarily restricts armor data.
- **Versatility** — split into rating + flat dual-source display, with combat-safe caching.
- **Repair cost uses Midnight-compatible item data** so restricted tooltip values no longer break the row.

### Fixed

- **Misaligned rating + percentage columns** — rating is now its own RIGHT-justified third FontString between label and value, so all rating right-edges line up vertically and the percent column has a clean fixed left edge.
- **Frame positions now persist reliably** after moving a panel.
- **Panel positions are preserved across `/reload`** even after unusual drag paths.
- **Durability % differing from vendor** — default switched to average (matches vendor display); worst-slot mode preserved as opt-in.
- **Combat-protected stat reads no longer trigger addon errors.**

### Removed

- **Minimap button** — same actions reachable via `/ss toggle`, the Blizzard Settings entry, or the master visibility checkbox. Frees minimap real estate.
- **Legacy slash subcommands** (`move`, `unlock`, `lock`, `reset`, `scale N`, `size N`) — replaced by the redesigned Settings window. Remaining commands: `/ss` (open config), `/ss show`, `/ss hide`, `/ss toggle`, `/ss help`.

### Migrated

- Existing **SwiftStatsLocal** users keep all settings on first launch, and the original add-on's saved data is left untouched.
