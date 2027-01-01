# Changelog

## Unreleased

- Shopping tab: the profit column is gone, so the list is about what to buy. VendorFloor shows the profit of every recipe under Buy > Crafting.
- Settings: the tooltips of window opacity and background colour say what they change here.

## 2.1.0

- German translation: on a German client the addon speaks German.
- Item and recipe names are the game's own on every client language.
- New: ProfCD also runs on Classic Era.
- Settings: the small page switch is easier to read, with larger and brighter text.
- Cooldown list: two missing materials with long names are no longer cut off.

## 2.0.1

- Settings window: Cancel in the colour picker no longer saves a colour, and imported looks keep working without a reload; the version shows only once.
- Shopping tab: the list is now a table like the cooldown list, per character, with the recipe, the mats to buy, their cost, what the result sells for and the profit.
- Shopping list: the profit is shown in coin colours, with a small green arrow up for a profit and a red arrow down for a loss.

## 2.0.0

ProfCD 2.0: a ready alert on screen, a shopping list with prices and profit, a new look with tabs, and fixes for the linked account, taint and work in fights.

### New

- Ready alert: a message on screen with a sound when a cooldown of one of your characters is ready, also for alts while you play another character. At login one message lists what became ready while you were away; click it to open the window. Sound, a switch per craft and a Test button on the Alerts page; move the message in Edit Mode.
- Shopping list: per character, what to buy for one craft of each recipe that lacks mats (bags and bank), with prices from VendorFloor or Auctionator, the total and the profit after the 5% auction house cut. Nothing is bought. It updates by itself when VendorFloor has new prices.
- Settings in tabs: Cooldowns (pages List and Alerts), Shopping, Linked account and Look, with Export and Import at the bottom.
- Share settings: Export gives your settings as one line of text; Import shows every change before anything is applied.
- What's new: after an update a window lists the changes once; the sparkle button in the settings header opens it any time.
- Report a bug: the bug button in the settings header gives the link for a new issue and a report to copy (version, client, the errors the addon caught). When the addon causes a Lua error, a small message says so once (never in combat).
- Window look: opacity, background colour (or none) and an accent colour of your own.
- Short commands: /pc, /pcd menu.

### Look

- New window in ProfCD green (styles Logo, Slate, Graphite), with tiles, icons and switches. No text is cut off any more.
- The questions (link the other account, unlink, forget a character) are small windows in ProfCD's look instead of the game's popups.

### Fixes

- The chat notice comes the moment a cooldown is ready (it could be up to 20 seconds late), and ProfCD no longer checks every 20 seconds.
- Less work in fights: cooldowns are checked once when the fight ends, not on every cast.
- Linked account: a record cut off at logout no longer spoils the next one or causes a Lua error.
- Safer against values the game hides from addons.
- No more taint: the game's popups and Escape menu stay untouched (no more blocked actions).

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
