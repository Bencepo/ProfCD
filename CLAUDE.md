# Notes for Claude

ProfCD: profession cooldown tracker for WoW Forever (Lua 5.1, modern C_Spell/C_Item/C_Container APIs). Minimap button (LibDBIcon) with a tooltip of all characters' cooldowns, a BencepoUI window with the mats status per craft. Author and rights holder: Bencepo. All rights reserved, no open-source license.

## Layout

- `ProfCD.lua`: everything (tracked list, scanning, tooltip, window, macro, events).
- `Libs/`: LibStub, CallbackHandler, LibDataBroker, LibDBIcon (minimap button), BencepoUI (shared settings-window toolkit of all Bencepo addons). `opts.bugUrl` gives the "Report a bug" button. BencepoUI must be the same file in each addon (canonical: minor 22, Dec 2026: sections (centred titles), banner, styles, sound picks, crest header, tiles, switches, compact header, texts never cut, dropdowns kept inside the window, skin helpers for own frames, UI:RoundButton, UI:ArtTex, UI:Coins, buttons with icons, centred compact header, UI:SkinAHTabs, UI:SkinCloseButton, labels and slider bars fit their section, sections centred (top to bottom, one-column ones also left to right), window look per addon (UI:Look, sec:WindowLook, UI:Paint: opacity and background live, accent after reload), opts.addon required, own reload prompt and colour picker in the look of UI:ShowLink (StaticPopupDialogs and ColorPickerFrame untouched), UI:PickColor for an addon's own colours (optional opacity slider), UI:AskReload(T, text), a background colour of the window look also colours panels and wells; art in Libs/BencepoUI/art: icons, shapes, Cinzel font under OFL; the radar card art (radar_face*, arc*, glow_sq, sweep, donut*) only in Bonanza, the one addon using it). Change it in one repo, bump the LibStub minor, copy it to the others: two different copies with the same minor make the result depend on load order.
- `media/logo.png`: project logo for CurseForge, Wago and the website (not packaged).

## Forever facts (from Ben)

- Transmutes do NOT share a cooldown in Forever: Gold and Truesilver have 1 hour each, Arcanite its own. Every recipe is its own entry in `TRACKED` (helper `transmute()`).
- Cooldown durations are never hardcoded: they come from `C_Spell.GetSpellCooldown` / `C_Container.GetItemCooldown`. Durations under 60 s are treated as the GCD and ignored.

## Rules

- Data: `ProfCDDB.chars["Name-Realm"]` = { name, realm, class, cds = { key = readyAt (epoch, 0 = ready) }, known = { recipeId = true }, mats = { itemID = { bags, bags+bank } }, seen }. Alts are shown as of `seen`.
- Account link (multiboxing): `db.peers` = { name = true } holds the characters of the linked account on this server; their records sit in `db.chars` with `linked = true` and are never sent back. Hidden addon whispers (prefix "ProfCD"): `H` hello at login, `L` link request (popup on the other side), `A` accepted, `U` unlinked, `D<seq>,<i>,<n>:` chunked character record (`encodeChar`, fields joined by `^`). Whispers to offline peers produce "No player named ..." system lines; `filterNotFound` hides them. Own characters always win over received data; received records only replace older ones (`seen`). Two simulated clients with mocked API: `lua5.1 tests/sim.lua ProfCD.lua` (not packaged); the in-game test needs two accounts.
- Reagents: hardcoded Classic defaults, replaced by `db.reagents[spellID]` read from the open profession window (`learnReagents`, Classic trade skill API).
- Salt Shaker: item cooldown is read from the bag slot / item / use-spell (19566) on `BAG_UPDATE_COOLDOWN`; bank contents can only be read while `BANKFRAME_OPENED` is active, so outside the bank a previously seen shaker (and any unexpired cooldown, e.g. after mailing a shared shaker or across relog) is kept.
- Macro: account macro "ProfCD" (`/pcd`) is created when the minimap button is turned off (always) and at login when it is hidden (only once, `db.macroMade`), so a deleted macro is not forced back. Not in combat: deferred to `PLAYER_REGEN_ENABLED`.
- Scans are coalesced (`queueScan`), never per event. Window redraws once a second only while shown.
- English only: UI texts and descriptions, no translations, no `Notes-xxXX` in the .toc. Buttons instead of chat commands (forgetting an alt: the x on its line). Settings in the BencepoUI window, not in Blizzard's options.
- CI runs luacheck and LuaLS with the WoW API annotations; LuaLS must report zero diagnostics or the release stops. New Blizzard globals go into `.luarc.json`; older API fallbacks go through `LEGACY` so they do not show as deprecated.
- Release: new version heading at the top of `CHANGELOG.md` (`## 1.0.1`), push to `main`; the workflow tags, builds and uploads to CurseForge and Wago (secrets `CF_API_KEY`, `WAGO_API_TOKEN`). The release reaches players right away, so test changes in the game before pushing.
- Release rhythm (Ben, Nov 2026): at most one release per addon per week. Tested changes are collected under `## Unreleased` at the top of `CHANGELOG.md` (the workflow only releases a numbered heading, so pushes to `main` with `## Unreleased` release nothing); the weekly release renames it to the version. Exception: hotfixes for Lua errors or a broken core feature go out at once.
- Comments (Ben, Dec 2026): before each release read the comments on CurseForge (and Wago, if any) and take open requests and bug reports into the release. After the release, reply to everyone whose topic it covers (what changed, which version). Every reply is drafted first and posted only after Ben's go.
