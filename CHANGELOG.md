# Changelog

## Unreleased

ProfCD 2.0: a new look for the window with foldable sections, a window look of your own, short commands, and fixes for the second account, taint and work in fights.

### New

- Settings reorganised: the Cooldowns page "Options" is now "Alerts" (chat notice and ready alert), "Show other characters" sits right above the list, the tab "Second account" is called "Linked account", and the Minimap button moved to Look > General.
- Shopping list: with a new VendorFloor, prices come through its price interface (the usual price from its scans), and the list fills again by itself when VendorFloor has a new scan or new shared prices while it is open. Older VendorFloor versions are read as before, then Auctionator.
- Settings in tabs (BencepoUI 33): Cooldowns, Shopping, Linked account and Look. A centred header with the logo next to the name, What's new, Report a bug and Website as round buttons, and Export and Import at the bottom. Sections inside a tab are always open; the window opens on the tab you used last; a tab taller than the screen scrolls.
- Report a bug (round bug button in the settings header): a window with the link for a new issue and a report to copy: version, game client, language, the errors this addon caught (with how often) and its last steps. "Clear errors" empties the list.
- When this addon causes a Lua error, a small message says so once per error and session (never in combat); a click opens the report.
- What's new: after an update, once per version, a window lists the changes of that version. Switch "Show after an update" in it; the round sparkle button in the settings header opens it any time.
- Share settings: Export gives your settings as one line of text, Import takes such a line and shows each change ("setting: now -> new") before anything is applied. Window positions, histories and records are not part of it.
- Shared toolkit updated to BencepoUI 35: the round buttons in the settings header (What's new, Report a bug, Website) keep at least 14 px from the logo; with a long name they move closer to the edge and get a little smaller instead of touching it, the close button takes the same size.
- Cooldowns tab in two pages, picked with a small switch under the tabs: List (your cooldowns) and Alerts (chat notice and ready alert). A long list no longer pushes the alerts out of the window; the window opens on the page you used last.
- Ready alert: a message on screen with a sound when a cooldown of one of your characters on this account is ready, also for alts while you play another character. At login one message lists what became ready while you were away. Click it to open the window. A new section "Ready alert" switches it, picks the sound (Ready check at first, or none), has a Test button and a switch per craft. Move the message in Edit Mode. The chat notice stays its own switch.
- Shopping list: a new section in the window lists, per character of this account, what to buy for one craft of each recipe that lacks mats (bags and bank), with prices from VendorFloor or Auctionator, the total, and the profit of a craft after the 5% auction house cut. Read only, nothing is bought.
- Appearance > window look: opacity and background colour of the addon's windows (apply at once; the settings window keeps its own colours and stays solid), the background can be switched off entirely, and an accent colour of your own (applies after a reload), with Reset look.
- Short command /pc opens the addon (next to the long one).
- /pcd menu (or /pcd alone) opens the window.

### Look

- The questions of ProfCD (link the other account, the link request on the other account, Unlink, forget a character) are small windows in ProfCD's look instead of the game's popups, so they no longer touch the game's popup frames.
- The logo in the game (header of the windows) is round now, without the dark square corners, so it fits every background colour.
- Shared settings window (BencepoUI 20): simpler and faster code, no visible change.
- Shared settings window (BencepoUI 21): the colour boxes of the window look (background and accent colour) open a small colour picker in the addon's look, with 16 presets and a hex field, instead of the game's. The prompt to reload after a style or accent change is a small window in the same look.
- Shared settings window (BencepoUI 22): a background colour of your own under Appearance > window look now also colours the panels and lists, darker than the frame so the texts stay readable. The colour picker offers a light silver grey instead of a second blue.
- Shared settings window (BencepoUI 23): with a bright background colour of your own (white, silver grey, yellow) the panels, lists and round buttons stay dark enough for their texts and icons to stand out. The settings window keeps the style's own colours completely, frame lines included.
- Shared settings window (BencepoUI 24): the round buttons at the top have no discs any more. With a background colour of your own the header gets a dark bar, so the name and the buttons stay readable on a bright colour. A new background colour applies at once everywhere, no reload needed.
- Shared settings window (BencepoUI 25): with a background colour of your own the top of the window is near black behind the title and the round buttons and fades into your colour below, without a hard edge.
- Shared toolkit updated to BencepoUI 26 (the auction house close button of VendorFloor and TransmogSweep without its ring); no visible change here.
- Shared toolkit updated to BencepoUI 27 (Edit Mode helper and snapping; the dark header gradient on a bright window background now lies above the background); no visible change here.
- Shared toolkit updated to BencepoUI 28 (auction house helpers for VendorFloor and TransmogSweep: centred tab text, the auction house window movable by its header); no visible change here.
- Shared toolkit updated to BencepoUI 29 (choices as dropdown rows in the Edit Mode panel, for SwingCast's strip presets later); no visible change here.
- Shared toolkit updated to BencepoUI 30 (a confirm dialog in the popup look, for ProfCD's questions later; Edit Mode panels can be redrawn by the addon); no visible change here.
- Readable without a background: with the window background off, the texts get an outline.
- Settings: the options of a section are centred from top to bottom; with one column also from left to right.
- Settings: switch labels and slider bars always stay inside their section (smaller font or a second line where needed).
- Section titles are centred; dropdowns stay inside the window (a long choice uses a smaller font) and show a chevron.
- No text in the windows is cut off any more: buttons, tiles and dropdowns grow or wrap to fit their text.
- New look of the settings window: the logo large at the top with the name in Cinzel, Report a bug, Ko-fi and the website as round buttons, the main actions as tiles with icons, sections with icons and switches instead of tick boxes.
- The cooldown list stays on top; the options below are in sections that open and close with a click on their heading (Options, Second account, Appearance), all closed at first. The window is only as tall as the list and the open sections.
- Colours of the Bencepo logo family (warm black, ProfCD green). Appearance > Style: Logo, Slate (the old blue grey) or Graphite; applies after a reload.
- Simpler code in ProfCD itself: one lookup for older game functions, chat lines through one helper, fewer repeated lines; no visible change.

### Fixes

- Ready alert: the Test button sits right of the sound box, on the same height, and no longer covers the box's arrow; with a long sound name the box stops before Test and the name takes a smaller font.
- The chat notice when a cooldown is ready comes the moment it is ready (it could be up to 20 seconds late), and ProfCD no longer checks every 20 seconds: one timer waits for the next ready time.
- Second account: a character record that was cut off when the other account logged out no longer spoils the next one, and a broken record part no longer causes a Lua error.
- Less work in fights: ProfCD no longer checks the cooldowns on every spell cast in combat, it checks once when the fight ends.
- Safer against hidden ("secret") game values in addon whispers, system lines and the target's name.
- Second account: the hint next to "Link other account" is no longer cut off.
- Fix: the settings toolkit no longer taints the game's popups and Escape menu (blocked actions such as stopping a cast or opening the spellbook).

## 1.1.2

- Internal: simpler Salt Shaker cooldown code, no change in behavior.

## 1.1.1

- Fixed: the Salt Shaker cooldown no longer disappears or resets after putting the shaker in the bank, mailing it to another character, or relogging.

## 1.1.0

- Two accounts at once: "Link other account" in the window links a second account that is played at the same time. Both then see the cooldowns and mats of every character of the other account, updated live while both are online (same realm and faction). Linking is done once and works for all characters; "Unlink" removes it on both sides.

## 1.0.5

- Settings window: "More from Bencepo" button in the footer links to all Bencepo addons (BencepoUI 6).
- Code cleanup, no change in behaviour.

## 1.0.4

- Fixed: chat notifications when a cooldown finishes while online are no longer missed before the 20-second check runs.
- The ProfCD window now scrolls when many characters and cooldowns are listed instead of growing past the screen edge, updates right away after crafts or bag changes, and no longer rebuilds its full layout every second.
- Lower overhead: profession reagent scanning is debounced on rapid `TRADE_SKILL_UPDATE` bursts, reagent counts are deduplicated and updated in place, and the ready-check ticker only runs when chat notices are enabled.
- Shared settings window updated to BencepoUI 5.

## 1.0.3

- Other characters can be forgotten with the x on their line in the window (after a question), e.g. a deleted or renamed character. No chat command needed.
- The shared settings window (BencepoUI) is now one version for all Bencepo addons: "Report a bug" sits in a footer of its own, and the hint in the title row no longer runs into the title.

## 1.0.2

- A character no longer shows up twice when the server reports a different realm name. Characters are now kept by their character ID; existing doubles are merged at login.

## 1.0.1

- New icon in the addon list and on the minimap button, part of the new Bencepo logo family.

## 1.0.0

- Minimap button with a tooltip: every tracked profession cooldown of all your characters, with the time left.
- Window with the mats status of each craft: in bags, in bank, or what is missing.
- Tracks every transmute on its own cooldown (Arcanite, Truesilver, Gold, elemental transmutes), Mooncloth and the Salt Shaker.
- Reagents are read from the profession window, so recipe changes in Forever are picked up.
- Macro "ProfCD" is created when the minimap button is turned off.
- Chat notice when a cooldown is ready. `/pcd forget <name>` removes a character.
- Settings in the window, with a "Report a bug" button.
