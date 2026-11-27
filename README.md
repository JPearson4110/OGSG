# OGSG Quality of Life 1.0.0

One addon for Retail WoW 12.1.5 (Interface 120105) with a set of quality-of-life modules.
Open it with `/ogsg`, the minimap addon compartment, Game Menu > Options > AddOns, or the EllesmereUI sidebar.

| Group | Module |
| --- | --- |
| Combat | No Target Alert (message + sound with no target, range warning bar, placement/snapping/Unlock Mode) |
| Ellesmere Tweaks | Resource Glow |
| Ellesmere Tweaks | CDM Resource Dim |
| Ellesmere Tweaks | Gossip exclusions |
| Quality of Life | Warband Bank gold |

## Install
1. Copy `OGSGQualityOfLife` into `World of Warcraft/_retail_/Interface/AddOns/`.
2. Log in and type `/ogsg`.

## Unavailable options
Each module checks what this game offers when you log in. If it needs something that is missing
(the Cooldown Manager, EllesmereUI, the Warband Bank...) it is listed greyed out with the reason and cannot be turned on.

## Efficiency and safety
- One event frame and one update timer for the whole addon. A module that is off registers no events and runs no timer.
- Rule-specific events (target auras, gateway) are only registered while that rule is in use.
- Cooldown Manager data is read through one shared read-only helper; nothing on Blizzard frames is hooked, replaced or written, except the fade of CDM icons that CDM Resource Dim applies (post-hooks on alpha only).
- Secret values are never compared or computed on; they are only forwarded to `SetAlphaFromBoolean` or discarded.
- Every handler runs protected; an error in one module is reported once and cannot stop the others.

There is one slash command, `/ogsg`. Module commands are sub-commands, for example `/ogsg nta move` or `/ogsg cdmres scope all`. `/ogsg debug` prints diagnostics and `/ogsg conflicts` lists other addons that overlap.

## Range bar (No Target Alert)

- Always shows the range to your target on a fixed 0-40 yd scale (any hostile target, in or out of combat).
- Three blocks: safe, warning (a few yards before the limit; size adjustable, default 5 yd), alert (past the limit).
- The limit is your class/spec default (Devourer Demon Hunter = 25 yd) unless you pick a custom range; custom is capped at 40.
- The range text shows only the block the target is currently in (e.g. "20-25 yd"), never the selected distance.
- The sound still only plays in combat in an instance (or the open-world option).

## Size and matching (No Target Alert)

Both the targeting message and the range bar have Width and Height settings (message: 0 = size to the text), plus "Match width to" / "Match height to". Pick any frame (EllesmereUI, ElvUI, Blizzard, or one you type) or "the frame it is anchored to"; the element copies that size and follows it when it changes (checked twice a second, only while a match is set).

## Account-wide or per character

Every module has a "Settings: Account-wide / This character" button in its header. Each character picks for itself.
- Account-wide -> This character: the character starts from a copy of the current account-wide values and keeps its own from then on.
- This character -> Account-wide: asks for confirmation first. The character's own values stay saved (unused) and the account-wide values are used.

## Other notes

- The range bar turns fully to the alert colour whenever the target is out of range, and stays that way until a clear in-range reading.
- Gossip exclusions: right-click an NPC's unit frame (target, focus or boss) and tick "Skip auto gossip for this NPC".
- Compatibility: the Overview page and `/ogsg conflicts` list separate addons that do the same job as a module (certain duplicates) and others that may overlap (found by name only).

## More notes

- Range bar: two ticks only (warning point and limit). Under the warning point the bar is green up to it; in the warning block the whole bar is yellow; past the limit the whole bar is red. Only the text shows the distance.
- Range text colour: follows the block colour by default, or pick one fixed colour.
- Range steps: with "Exact 5-yard steps (item checks)" on (the default) the range text reads 0-5, 5-10 ... 35-40 yd as you move. Off, it can only use the ranges of your own spells, so the blocks are wider.

- Range text: it always shows the distance to your target while you have one. "Show the bar" only hides the bar itself; the text stays.

- Click outside: the settings window and every list popup close when you click empty screen. The window's behaviour can be turned off on the Overview page (Interface).
- Warnings: deleting a tracker, removing a gossip exclusion, switching to account-wide settings and the reload prompt all ask inside the settings window.

- Layout: settings sit two to a row when the window is wide enough and stack when it is not. The window sizes itself to your screen and to the Window scale setting (up to 1100 x 780). Size and position for each element are on its own page (Targeting, Distance).

- No Target Alert has two independent features, the targeting alert and the range bar. Each has its own switch (Setup > Features, or on its own page). A feature that is off shows nothing, plays nothing and is skipped when placing; with both off the 5-times-a-second poll stops.

- Search: every list (sounds, fonts, bar textures, frames) has a "type to search by name" box and a match count. "Search all settings" at the top of the sidebar jumps to any setting by name.
- Sounds: each sound is one row with its play toggle, the sound and Test. The list covers the included sounds and everything LibSharedMedia provides. Blizzard sounds are not listed: type a game sound name or ID into the list's search box to use one.
- Pages: live previews stay pinned at the top of their page while the settings scroll. Commands and credits have their own page at the bottom of the sidebar.

- Minimap button: click to open, drag to move; it can be hidden on the Overview page.
- Gateway shard: one option, "Hide the shard when it is unusable". Off means it is never hidden.
- Range bar: the Range spells section lists your specialization, the default range, any selected talent that lengthens range (Balance Druid: Astral Influence, +3 yd) and the spell measuring each mark.
- Scope (account-wide or this character) is set per module, and so is the on/off state.
- Reloads: nothing in this addon needs a reload for normal changes. If a rare change does, the window shows a "Reload UI" bar and a prompt.

- Conflicts are checked at every login and reload: each finding is printed in chat and shown in one popup with a "Show details" button.
- The range bar has exactly three colours: in range, warning and out of range. The range text takes the colour of the block the target is in.

- Fonts: the game's own fonts are always listed, plus every font LibSharedMedia provides (so ElvUI, EllesmereUI and other packs show up). Pickers and lists size themselves to their text.
- The addon icon (Media/Icons/logo.tga) is used for the minimap button and the addon list.

## EllesmereUI

Website: https://ellesmereui.com/ - Discord: https://discord.com/invite/FtCsUSC - Source: https://github.com/EllesmereGaming/EllesmereUI. See CREDITS.md.


---

The addon lives in the `OGSGQualityOfLife` folder of this repository. To install it manually, copy that folder into `World of Warcraft/_retail_/Interface/AddOns/`.
