-- ProfCD
-- Copyright (c) 2026 Bencepo. All rights reserved.
--
-- Profession cooldowns at a glance:
--   * hover the minimap button: remaining time of every tracked cooldown, for all
--     your characters
--   * click it: a window with the same timers and, per craft, whether the character
--     has the mats (in bags, in the bank, or what is missing)
-- Other characters are shown as of their last login. A second account played at the
-- same time can be linked: the two clients exchange their characters by addon whisper. Reagents are read from the
-- profession window whenever you open it, so recipe changes in Forever are picked up
-- on their own; until then the Classic recipes below are used.

local ADDON, ns = ...
local pairs, ipairs, next, type, tonumber = pairs, ipairs, next, type, tonumber
local floor, max, min, huge = math.floor, math.max, math.min, math.huge
local tconcat, tsort, tremove = table.concat, table.sort, table.remove
local format, date, time, GetTime, wipe = format, date, time, GetTime, wipe
local issecret = issecretvalue or function() return false end
local L = ns.L
local BUG_URL = "https://github.com/Bencepo/ProfCD/issues/new/choose"
local ACCENT = { 0.118, 0.784, 0.235, 1 } -- the green of the logo
local ACCENT_HEX = "|cff1ec83c"

local DEFAULTS = {
	showMinimap = true, -- minimap button
	showAlts = true,    -- other characters in tooltip and window
	notify = true,      -- chat notice when a cooldown is ready
	alert = true,       -- toast when a cooldown of a character of this account is ready
	alertSound = "kit:READY_CHECK", -- its sound (a BencepoUI sound pick)
}

-- Tracked cooldowns. In Forever every transmute has its own cooldown (Gold and
-- Truesilver 1 hour, Arcanite its own), so each recipe is an entry of its own.
-- icon: item id whose icon is shown. item: cooldown of an item instead of a spell.
-- reagents: { itemID, count } pairs, overwritten by what the profession window says.
-- result: { itemID, count } the craft makes (for the profit in the shopping list), likewise.
-- A transmute makes one of the item whose icon it shows, unless made says otherwise.
local function transmute(id, label, icon, reagents, made)
	return { key = "tm" .. id, label = "Transmute: " .. label, short = label, icon = icon, transmute = id,
		recipes = { { id = id, label = label, reagents = reagents, result = { icon, made or 1 } } } }
end

local TRACKED = {
	transmute(17187, "Arcanite", 12360, { { 12359, 1 }, { 12363, 1 } }),
	transmute(11480, "Truesilver", 6037, { { 3860, 1 } }),
	transmute(11479, "Gold", 3577, { { 3575, 1 } }),
	transmute(17559, "Air to Fire", 7078, { { 7082, 1 } }),
	transmute(17560, "Fire to Earth", 7076, { { 7078, 1 } }),
	transmute(17561, "Earth to Water", 7080, { { 7076, 1 } }),
	transmute(17562, "Water to Air", 7082, { { 7080, 1 } }),
	transmute(17563, "Undeath to Water", 7080, { { 12808, 1 } }),
	transmute(17564, "Water to Undeath", 12808, { { 7080, 1 } }),
	transmute(17565, "Life to Earth", 7076, { { 12803, 1 } }),
	transmute(17566, "Earth to Life", 12803, { { 7076, 1 } }),
	transmute(25146, "Elemental Fire", 7068, { { 7077, 1 } }, 3),
	{ key = "mooncloth", label = "Mooncloth", icon = 14342, nameItem = 14342, recipes = {
		{ id = 18560, label = "Mooncloth", nameItem = 14342, reagents = { { 14256, 2 } }, result = { 14342, 1 } },
	} },
	{ key = "saltshaker", label = "Salt Shaker", icon = 15846, nameItem = 15846, item = 15846, spell = 19566, recipes = {
		{ id = "salt", label = "Refined Deeprock Salt", nameItem = 15409, reagents = { { 8150, 1 } }, result = { 15409, 1 } },
	} },
}

-- The labels above and these names are English until the client has its own: items by id (asked from the
-- game, loaded asynchronously), transmutes by their spell's name (refreshNames).
local ITEM_NAMES = {
	[12359] = "Thorium Bar", [12363] = "Arcane Crystal", [3860] = "Mithril Bar", [3575] = "Iron Bar",
	[7082] = "Essence of Air", [7078] = "Essence of Fire", [7076] = "Essence of Earth",
	[7080] = "Essence of Water", [12808] = "Essence of Undeath", [12803] = "Living Essence",
	[7077] = "Heart of Fire", [14256] = "Felcloth", [8150] = "Deeprock Salt",
	[14342] = "Mooncloth", [15846] = "Salt Shaker", [15409] = "Refined Deeprock Salt",
}
local ENGLISH = not GetLocale or GetLocale():find("^en") ~= nil

local SPELL_RECIPE = {} -- [spellID] = recipe
local VALID_KEY, VALID_RECIPE = {}, {} -- for data received from the linked account
for _, cd in ipairs(TRACKED) do
	VALID_KEY[cd.key] = true
	for _, r in ipairs(cd.recipes) do
		VALID_RECIPE[r.id] = true
		if type(r.id) == "number" then SPELL_RECIPE[r.id] = r end
	end
end

local db, me, myRealm, myServer, win, scrollFrame, scrollChild, LDBIcon
local readyTimer, queueScan, queuePush, linkStatus, unlinkButton, shopSec

---------------------------------------------------------------- helpers
-- Older API functions, used only where the C_ namespaces are missing (looked up by name,
-- so LuaLS does not report them as deprecated).
local function legacyFn(name) return _G[name] end

local function itemCount(id, bank)
	if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id, bank) or 0 end
	local fn = legacyFn("GetItemCount")
	return fn and fn(id, bank) or 0
end

local nameWanted = {} -- item ids whose name is being loaded
local function clientItemName(id)
	local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
	if not n then
		local fn = legacyFn("GetItemInfo")
		if fn then n = (fn(id)) end
	end
	if not n and nameWanted[id] == nil and C_Item and C_Item.RequestLoadItemDataByID then
		nameWanted[id] = true
		C_Item.RequestLoadItemDataByID(id)
	end
	return n
end

local function itemName(id)
	return clientItemName(id) or ITEM_NAMES[id] or format(L["item %d"], id)
end

local alertChecks = {} -- the settings' "Alert for" switches, by TRACKED index

-- Craft names in the client's language: items by id, transmutes by the spell's name ("Transmute: ..."),
-- without its prefix for the short label. English clients keep the labels above.
local function refreshNames()
	for i, cd in ipairs(TRACKED) do
		local r = cd.recipes[1]
		if cd.transmute and not ENGLISH then
			local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(cd.transmute)
			if n and not issecret(n) and n ~= "" then
				-- both colons: the ASCII one and the full width one of Asian clients
				local short = n:gsub("^.-:%s*", ""):gsub("^.-\239\188\154%s*", "")
				cd.label, cd.short, r.label = n, short, short
			end
		end
		if cd.nameItem then cd.label = clientItemName(cd.nameItem) or cd.label end
		if r.nameItem then r.label = clientItemName(r.nameItem) or r.label end
		local check = alertChecks[i]
		if check and check.label then check.label:SetText(cd.short or cd.label) end
	end
end

local function itemIcon(id)
	if C_Item and C_Item.GetItemIconByID then
		local icon = C_Item.GetItemIconByID(id)
		if icon then return icon end
	end
	local fn = legacyFn("GetItemIcon")
	return (fn and fn(id)) or 134400
end

local function isKnown(id)
	local fn = legacyFn("IsPlayerSpell")
	if fn and fn(id) then return true end
	fn = legacyFn("IsSpellKnown")
	if fn and fn(id) then return true end
	if C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id, 0) then return true end
	return false
end

-- Seconds left, 0 when ready, nil when the value cannot be trusted right now.
local function normalize(start, duration, enable)
	if start == nil or duration == nil or issecret(start) or issecret(duration) then return nil end
	if enable ~= nil and not issecret(enable) and (enable == 0 or enable == false) then return nil end
	if duration == 0 then return 0 end
	if duration < 60 then return nil end -- global cooldown
	local t = GetTime()
	if start > t + 2147483.648 then start = start - 4294967.296 end
	return max(0, start + duration - t)
end

local function spellCD(id)
	if C_Spell and C_Spell.GetSpellCooldown then
		local info = C_Spell.GetSpellCooldown(id)
		if not info then return nil end
		return normalize(info.startTime, info.duration)
	end
	local fn = legacyFn("GetSpellCooldown")
	if fn then return normalize(fn(id)) end
end

-- Larger of two remaining times; nil only when both are nil.
local function maxRem(a, b)
	if not a then return b elseif not b then return a end
	return max(a, b)
end

---@type Enum.BagIndex[]
local BAG_IDS = { 0, 1, 2, 3, 4 }
local itemRequested = {}

local function itemCD(id)
	local best
	if C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemID and C_Container.GetContainerItemCooldown then
		for _, bag in ipairs(BAG_IDS) do
			for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
				if C_Container.GetContainerItemID(bag, slot) == id then
					best = maxRem(best, normalize(C_Container.GetContainerItemCooldown(bag, slot)))
				end
			end
		end
	end
	local rem
	if C_Container and C_Container.GetItemCooldown then
		rem = normalize(C_Container.GetItemCooldown(id))
	elseif C_Item and C_Item.GetItemCooldown then
		rem = normalize(C_Item.GetItemCooldown(id))
	else
		local fn = legacyFn("GetItemCooldown")
		if fn then rem = normalize(fn(id)) end
	end
	best = maxRem(best, rem)
	if (not best or best == 0) and C_Item and C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
		if not itemRequested[id] then
			itemRequested[id] = true
			if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
			queueScan(1)
		end
		return nil
	end
	return best
end

local function reagentsOf(r)
	return (type(r.id) == "number" and db.reagents[r.id]) or r.reagents
end

local function resultOf(r)
	return (type(r.id) == "number" and db.results[r.id]) or r.result
end

local function fmt(readyAt)
	local rem = readyAt - time()
	if rem <= 0 then return L["|cff60ff60Ready|r"] end
	local d, h, m = floor(rem / 86400), floor(rem % 86400 / 3600), floor(rem % 3600 / 60)
	if d > 0 then return format(L["%dd %dh"], d, h) end
	if h > 0 then return format(L["%dh %02dm"], h, m) end
	return format(L["%dm"], max(m, 1))
end

local function nameOf(c)
	local n = c.name
	-- realm suffix only for characters on another server (the realm name itself can vary)
	local other = (c.server and myServer) and c.server ~= myServer or (not c.server and c.realm ~= myRealm)
	if other then n = n .. "-" .. c.realm end
	local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
	if col and col.colorStr then return "|c" .. col.colorStr .. n .. "|r" end
	return n
end

local missingBuf = {}

local function matStatus(c, r)
	wipe(missingBuf)
	local inBank, n = false, huge
	for _, rg in ipairs(reagentsOf(r)) do
		local id, need = rg[1], rg[2]
		local m = c.mats[id]
		local bags, total = m and m[1] or 0, m and m[2] or 0
		n = min(n, floor(total / need))
		if bags < need then
			if total >= need then
				inBank = true
			else
				missingBuf[#missingBuf + 1] = (need - total) .. "x " .. itemName(id)
			end
		end
	end
	if #missingBuf > 0 then return format(L["|cffff6060Missing: %s|r"], tconcat(missingBuf, ", ")) end
	local txt = inBank and L["|cffffd24dMats in bank|r"] or L["|cff60ff60Mats in bags|r"]
	if n ~= huge and n > 1 then txt = txt .. " |cff8d97a5(" .. n .. "x)|r" end
	return txt
end

local function sortCharsByName(a, b) return a.name < b.name end
local charBuf, altBuf = {}, {}

local function charList(alts)
	wipe(charBuf)
	charBuf[1] = me
	if alts then
		wipe(altBuf)
		for _, c in pairs(db.chars) do
			if c ~= me and next(c.cds) then altBuf[#altBuf + 1] = c end
		end
		tsort(altBuf, sortCharsByName)
		for i = 1, #altBuf do charBuf[i + 1] = altBuf[i] end
	end
	return charBuf
end

---------------------------------------------------------------- notices
local announced = {}
local loginReadyDone = false
local function say(msg) print(ACCENT_HEX .. "ProfCD:|r " .. msg) end

-- Questions in ProfCD's look (BencepoUI's own popup, not the game's StaticPopupDialogs).
-- The key works like a popup name: a second question with the same key takes its place.
-- Colours for questions and toasts: the window's, or before the window exists the logo family
-- with ProfCD's green and the player's style on top.
local function theme()
	local UI = LibStub("BencepoUI-1.0")
	return win and win.T or UI:ApplyStyle({ accent = ACCENT }, db.style, UI:Look(db))
end

local function confirm(o)
	o.title = "ProfCD"
	return LibStub("BencepoUI-1.0"):Confirm(theme(), o)
end

-- Ready alert: a toast (BencepoUI) when a cooldown of a character of this account is ready,
-- the linked account's characters left out. c.alerted[key] is the ready time already handled,
-- so each ready time shows once (an alt keeps its old ready time until it logs in again).
-- At login one toast lists what became ready while away. Handled ready times are marked
-- even with the alert off, so switching it on later brings no backlog.
local openWindow -- set with the window code
local alertBuf = {} -- pairs: character, cooldown

local function alertWanted(cd) return db.alert and not db.alertOff[cd.key] end

local function showAlert(list, login, test)
	local UI = LibStub("BencepoUI-1.0")
	local lines = {}
	for i = 1, #list, 2 do lines[#lines + 1] = nameOf(list[i]) .. ": " .. list[i + 1].label end
	local title = login and L["Ready while you were away"] or (#lines > 1 and L["Cooldowns ready"] or L["Cooldown ready"])
	if test then title = L["Ready alert (test)"] end
	UI:PlaySound(db.alertSound, "READY_CHECK")
	UI:Toast(theme(), {
		addon = ADDON, key = login and "away" or nil, title = title, lines = lines,
		icon = itemIcon(list[2].icon),
		onClick = function() openWindow() end,
	})
end

-- Marks a ready time as handled; a new one goes into alertBuf unless silent or switched off.
local function addAlert(c, cd, ra, silent)
	c.alerted = c.alerted or {}
	if c.alerted[cd.key] == ra then return end
	c.alerted[cd.key] = ra
	if not silent and alertWanted(cd) then
		alertBuf[#alertBuf + 1] = c
		alertBuf[#alertBuf + 1] = cd
	end
end

-- All own characters' cooldowns whose saved ready time has passed. silent: only mark them.
local function collectAlerts(login, silent)
	if not (db and me) then return end
	wipe(alertBuf)
	local now = time()
	for _, c in ipairs(charList(true)) do
		if not c.linked then
			for _, cd in ipairs(TRACKED) do
				local ra = c.cds[cd.key]
				if ra and ra > 0 and ra <= now then addAlert(c, cd, ra, silent) end
			end
		end
	end
	if #alertBuf > 0 then showAlert(alertBuf, login) end
end

local function announceList(ready)
	if ready and #ready > 0 then
		say(format(#ready > 1 and L["%s are ready."] or L["%s is ready."], tconcat(ready, ", ")))
	end
end

local function checkReady(login)
	if not (me and db and db.notify) then return end
	local now, ready = time(), nil
	for _, cd in ipairs(TRACKED) do
		local ra = me.cds[cd.key]
		if ra and ra <= now and announced[cd.key] ~= ra then
			announced[cd.key] = ra
			if login or ra > 0 then
				ready = ready or {}
				ready[#ready + 1] = cd.label
			end
		end
	end
	announceList(ready)
end

-- One timer to the next ready time, no polling: of this character for the chat notice, of every
-- character of this account for the ready alert. Set again after every scan (a craft starts a
-- cooldown) and when a switch changes.
local timerAt -- when the timer fires
local scheduleReady
local function onReadyTimer()
	readyTimer, timerAt = nil, nil
	checkReady(false)
	collectAlerts(false)
	scheduleReady()
end

scheduleReady = function()
	local nextAt
	if loginReadyDone and db then
		local now = time()
		if db.notify then
			for _, ra in pairs(me.cds) do
				if ra > now and (not nextAt or ra < nextAt) then nextAt = ra end
			end
		end
		if db.alert then
			for _, c in pairs(db.chars) do
				if not c.linked then
					for key, ra in pairs(c.cds) do
						if ra > now and not db.alertOff[key] and (not nextAt or ra < nextAt) then nextAt = ra end
					end
				end
			end
		end
	end
	if nextAt == timerAt then return end
	if readyTimer then readyTimer:Cancel() end
	readyTimer, timerAt = nil, nextAt
	-- a second late: time() counts whole seconds, the cooldown must be over when it fires
	if nextAt then readyTimer = C_Timer.NewTimer(nextAt - time() + 1, onReadyTimer) end
end

---------------------------------------------------------------- scanning
local drawWindow
local seenMats = {}
local bankOpen = false

-- Before the delayed login scan (force) cooldowns and bank contents are unreliable.
local function scan(force)
	if not me or not (loginReadyDone or force) then return end
	local now = time()
	local justReady
	wipe(alertBuf)
	for _, cd in ipairs(TRACKED) do
		local prev = me.cds[cd.key]
		local any, unsure, best = false, false, 0
		local inBags = cd.item and itemCount(cd.item, false) > 0
		for _, r in ipairs(cd.recipes) do
			local known
			if cd.item then
				-- Bank contents can only be read while the bank is open; outside the bank keep
				-- a previously seen shaker (and never drop an active cooldown, e.g. mailed to an alt).
				if inBags then
					known = true
				elseif bankOpen then
					known = itemCount(cd.item, true) > 0 or (prev ~= nil and prev > now)
				else
					known = me.known[r.id] or prev ~= nil
				end
			else
				known = isKnown(r.id)
			end
			me.known[r.id] = known or nil
			if known then
				any = true
				local rem
				if cd.item then
					if inBags then rem = itemCD(cd.item) end -- the cooldown only shows while it is in the bags
					local srem = cd.spell and spellCD(cd.spell)
					if srem and srem > 0 then rem = maxRem(rem, srem) end
					-- a 0 reading never cuts short a saved timer (plausibility window: one week)
					if rem == 0 and prev and prev > now and prev - now <= 7 * 86400 then
						rem = nil
					end
				else
					rem = spellCD(r.id)
				end
				if rem == nil then unsure = true elseif rem > best then best = rem end
			end
		end
		if not any then
			me.cds[cd.key] = nil
		elseif best > 0 then
			me.cds[cd.key] = floor(now + best + 0.5)
		elseif not unsure or prev == nil then
			-- Detect a cooldown finishing while online before overwriting its timestamp with 0.
			if loginReadyDone and prev and prev > 0 then addAlert(me, cd, prev) end
			if loginReadyDone and prev and prev > 0 and announced[cd.key] ~= prev then
				announced[cd.key] = 0
				if db and db.notify then
					justReady = justReady or {}
					justReady[#justReady + 1] = cd.label
				end
			elseif prev and prev > 0 and announced[cd.key] == prev then
				announced[cd.key] = 0
			end
			me.cds[cd.key] = 0
		end
	end
	-- mats of every known craft: bags and bags + bank (deduplicated per reagent ID)
	wipe(seenMats)
	for _, cd in ipairs(TRACKED) do
		for _, r in ipairs(cd.recipes) do
			if me.known[r.id] then
				for _, rg in ipairs(reagentsOf(r)) do
					local id = rg[1]
					if not seenMats[id] then
						seenMats[id] = true
						local bags = itemCount(id, false)
						local total = max(itemCount(id, true), bags)
						local slot = me.mats[id]
						if slot then
							slot[1], slot[2] = bags, total
						else
							me.mats[id] = { bags, total }
						end
					end
				end
			end
		end
	end
	me.seen = now
	announceList(justReady)
	if #alertBuf > 0 then showAlert(alertBuf, false) end
	scheduleReady()
	drawWindow()
	queuePush()
end

-- Reagents as the open profession window lists them (Classic trade skill API).
local function learnReagents()
	if not (GetNumTradeSkills and GetTradeSkillRecipeLink and GetTradeSkillNumReagents) then return end
	for i = 1, GetNumTradeSkills() or 0 do
		local link = GetTradeSkillRecipeLink(i)
		local id = link and tonumber(link:match("enchant:(%d+)"))
		if id and SPELL_RECIPE[id] then
			local list = {}
			for j = 1, GetTradeSkillNumReagents(i) or 0 do
				local _, _, need = GetTradeSkillReagentInfo(i, j)
				local rl = GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, j)
				local item = rl and tonumber(rl:match("item:(%d+)"))
				if item and need and need > 0 then list[#list + 1] = { item, need } end
			end
			if #list > 0 then db.reagents[id] = list end
			-- what it makes (for the profit in the shopping list)
			local il = GetTradeSkillItemLink and GetTradeSkillItemLink(i)
			local item = il and tonumber(il:match("item:(%d+)"))
			local made = GetTradeSkillNumMade and GetTradeSkillNumMade(i)
			if item then db.results[id] = { item, (made and made > 0) and made or 1 } end
		end
	end
end

local reagentsQueued = false
local function runLearnReagents()
	reagentsQueued = false
	learnReagents()
end

local function queueLearnReagents()
	if reagentsQueued then return end
	reagentsQueued = true
	C_Timer.After(0.3, runLearnReagents)
end

local scanQueued = false
local function runQueuedScan()
	scanQueued = false
	scan()
end

queueScan = function(delay)
	if not loginReadyDone or scanQueued then return end
	scanQueued = true
	C_Timer.After(delay or 1, runQueuedScan)
end

---------------------------------------------------------------- account link
-- Two accounts played at the same time (multiboxing) can share their characters:
-- the two game clients whisper each other hidden addon messages. Linking is done
-- once, from any character of each account; after the first exchange every character
-- of the other account is known (db.peers) and the link works from all of them.
-- Characters of the other account are kept in db.chars with linked = true.
local PREFIX, PROTO, CHUNK = "ProfCD", "1", 230
local peerOnline = {}  -- [name] = true once that character answered this session
local pendingLink = {} -- [lower name] = true: this client asked it to link
local whispered = {}   -- [lower name] = GetTime() of the last hidden whisper
local outQueue, tokens, sendTicker = {}, 8, nil
local inbox, msgSeq = {}, 0
local lastSig

local function shortName(n) return n and n:match("^[^-]+") end
local function sameServer(c) return (c.server and myServer) and c.server == myServer or (not c.server and c.realm == myRealm) end
local function isPeer(name) return name and db.peers[name] and name ~= me.name end

local function pumpSend()
	tokens = min(8, tokens + 0.25) -- the client allows a burst, then about one message per second
	while tokens >= 1 and outQueue[1] do
		local m = outQueue[1]
		if not m.loud then whispered[m.to:lower()] = GetTime() end
		local res = C_ChatInfo.SendAddonMessage(PREFIX, m.msg, "WHISPER", m.to)
		local throttled = Enum and Enum.SendAddonMessageResult and res == Enum.SendAddonMessageResult.AddonMessageThrottle
		if throttled then tokens = 0; return end
		tremove(outQueue, 1)
		tokens = tokens - 1
	end
	if not outQueue[1] and sendTicker then
		sendTicker:Cancel()
		sendTicker = nil
	end
end

local function send(to, msg, loud)
	outQueue[#outQueue + 1] = { to = to, msg = msg, loud = loud }
	if not sendTicker then
		sendTicker = C_Timer.NewTicker(0.25, pumpSend)
		pumpSend()
	end
end

local function encodeChar(c, noSeen)
	local cds, known, mats = {}, {}, {}
	for k, v in pairs(c.cds) do cds[#cds + 1] = k .. "=" .. v end
	for k in pairs(c.known) do known[#known + 1] = tostring(k) end
	for id, m in pairs(c.mats) do mats[#mats + 1] = id .. ":" .. m[1] .. ":" .. m[2] end
	tsort(cds); tsort(known); tsort(mats)
	return tconcat({ PROTO, c.guid or "", c.name, c.realm or "", c.class or "", c.server or "",
		noSeen and 0 or (c.seen or 0), tconcat(cds, ","), tconcat(known, ","), tconcat(mats, ",") }, "^")
end

local function split(s, sep)
	local t, i = {}, 1
	while true do
		local j = s:find(sep, i, true)
		if not j then t[#t + 1] = s:sub(i); return t end
		t[#t + 1] = s:sub(i, j - 1)
		i = j + 1
	end
end

local function decodeChar(s)
	local f = split(s, "^")
	if f[1] ~= PROTO or #f ~= 10 or f[3] == "" then return nil end
	local seen = tonumber(f[7])
	if not seen then return nil end
	local c = { guid = f[2] ~= "" and f[2] or nil, name = f[3], realm = f[4], class = f[5],
		server = f[6] ~= "" and f[6] or nil, seen = seen, cds = {}, known = {}, mats = {}, linked = true }
	for k, v in f[8]:gmatch("([^,=]+)=(%d+)") do
		if VALID_KEY[k] then c.cds[k] = tonumber(v) end
	end
	for k in f[9]:gmatch("[^,]+") do
		local id = tonumber(k) or k
		if VALID_RECIPE[id] then c.known[id] = true end
	end
	for id, b, t in f[10]:gmatch("(%d+):(%d+):(%d+)") do
		c.mats[tonumber(id)] = { tonumber(b), tonumber(t) }
	end
	return c
end

local function mergeChar(c)
	local key = c.guid or (c.name .. "-" .. c.realm)
	local cur = db.chars[key]
	if cur == me or (cur and not cur.linked) then return end -- characters of this account keep their own data
	if cur and (cur.seen or 0) > c.seen then return end
	db.chars[key] = c
	if sameServer(c) and c.name ~= me.name then db.peers[c.name] = true end
end

local function sendChar(to, c)
	local data = encodeChar(c)
	msgSeq = msgSeq + 1
	local n = math.ceil(#data / CHUNK)
	for i = 1, n do
		send(to, "D" .. msgSeq .. "," .. i .. "," .. n .. ":" .. data:sub((i - 1) * CHUNK + 1, i * CHUNK))
	end
end

-- Every character of this account goes over, also the ones without cooldowns: the
-- other side needs their names to reach this account when they are played.
local function sendAll(to)
	for _, c in pairs(db.chars) do
		if not c.linked then sendChar(to, c) end
	end
end

local function updateLinkStatus()
	if not linkStatus then return end
	local n, online = 0, {}
	for name in pairs(db.peers) do
		n = n + 1
		if peerOnline[name] then online[#online + 1] = name end
	end
	if n == 0 then
		linkStatus:SetText(L["Play two accounts at once? Link them to see both in ProfCD."])
	elseif #online > 0 then
		linkStatus:SetText(format(L["Linked, online: |cff60ff60%s|r"], tconcat(online, ", ")))
	else
		linkStatus:SetText(format(L["Linked (%d characters), other account not online"], n))
	end
	unlinkButton:SetShown(n > 0)
	-- the whole width when Unlink is hidden, so the text is never cut
	linkStatus:SetWidth(n > 0 and 300 or 398)
end

local function peerSeen(name)
	if peerOnline[name] then return end
	peerOnline[name] = true
	sendAll(name)
	updateLinkStatus()
end

-- This character changed: tell the other account if it is online.
local pushQueued = false
local function runPush()
	pushQueued = false
	local sig = encodeChar(me, true)
	if sig == lastSig then return end
	lastSig = sig
	for name in pairs(peerOnline) do sendChar(name, me) end
end
queuePush = function()
	if pushQueued or not next(peerOnline) then return end
	pushQueued = true
	C_Timer.After(3, runPush)
end

local function sayHello()
	lastSig = encodeChar(me, true)
	for name in pairs(db.peers) do
		if name ~= me.name then send(name, "H") end
	end
end

local function unlinkLocal()
	for key, c in pairs(db.chars) do
		if c.linked then db.chars[key] = nil end
	end
	wipe(db.peers)
	wipe(peerOnline)
	updateLinkStatus()
	drawWindow()
end

local function unlinkAll()
	for name in pairs(peerOnline) do send(name, "U") end
	unlinkLocal()
	say(L["unlinked the other account."])
end

local function requestLink(name)
	name = shortName(strtrim(name or ""))
	if not name or name == "" then return end
	if name:lower() == me.name:lower() then say(L["that is this character. Enter a character of your other account."]); return end
	pendingLink[name:lower()] = true
	send(name, "L", true) -- loud: a "not playing" error is the answer the player needs here
	say(format(L["asked %s to link. Accept it on the other account."], name))
end

local function acceptLink(name)
	db.peers[name] = true
	send(name, "A")
	peerSeen(name)
	say(format(L["linked with %s."], name))
end

local function onAddonMessage(prefix, msg, channel, sender)
	if issecret(prefix) or issecret(msg) or issecret(sender) then return end
	if prefix ~= PREFIX or channel ~= "WHISPER" or not (db and me) then return end
	local name = shortName(sender)
	if not name or name == me.name then return end
	local kind = msg:sub(1, 1)
	if kind == "L" then
		if isPeer(name) then peerOnline[name] = nil; peerSeen(name)
		else
			confirm({ key = "link", args = { name }, data = name, cancel = DECLINE, onAccept = acceptLink,
				text = L["%s asks to link ProfCD with this account. While both accounts are played, each sees the cooldowns and mats of the other. Only accept for your own other account."] })
		end
		return
	elseif kind == "A" then
		if not pendingLink[name:lower()] then return end
		pendingLink[name:lower()] = nil
		db.peers[name] = true
		say(format(L["linked with %s."], name))
	end
	if not isPeer(name) then return end
	if kind == "H" then
		peerOnline[name] = nil; peerSeen(name) -- a new login: send everything again
	elseif kind == "U" then
		unlinkLocal()
		say(format(L["%s unlinked the other account."], name))
	elseif kind == "D" then
		peerSeen(name)
		local seq, i, n, part = msg:match("^D(%d+),(%d+),(%d+):(.*)$")
		i, n = tonumber(i), tonumber(n)
		if not (seq and i and n and i >= 1 and i <= n and n <= 20) then return end
		local id = name .. seq
		local box = inbox[id]
		-- whispers arrive in order: part 1 starts afresh, so a record cut off when the other
		-- account logged out never mixes with the next one under the same number
		if not box or i == 1 then box = { got = 0 }; inbox[id] = box end
		if not box[i] then box[i] = part; box.got = box.got + 1 end
		if box.got < n then return end
		inbox[id] = nil
		local c = decodeChar(tconcat(box, "", 1, n))
		if c then
			mergeChar(c)
			drawWindow()
		end
	else
		peerSeen(name)
	end
end

-- Whispers to characters of the other account that are not played right now make the
-- server answer "No player named ... is currently playing". Those lines are hidden.
local notFoundPattern
local function filterNotFound(_, _, text)
	if not (notFoundPattern and text) or issecret(text) then return false end
	local n = shortName(text:match(notFoundPattern))
	local t = n and whispered[n:lower()]
	if t and GetTime() - t < 10 then
		if peerOnline[n] then peerOnline[n] = nil; updateLinkStatus() end
		return true
	end
	return false
end

local function initLink()
	if not (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) then return end
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	if ERR_CHAT_PLAYER_NOT_FOUND_S then
		notFoundPattern = "^" .. ERR_CHAT_PLAYER_NOT_FOUND_S:gsub("[%%%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("%%%%s", "(.+)") .. "$"
		ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", filterNotFound)
	end
end

local function askLink()
	local target
	if UnitIsPlayer("target") and not UnitIsUnit("target", "player") and UnitIsFriend("player", "target") then
		local n = UnitName("target")
		if not issecret(n) then target = shortName(n) end
	end
	confirm({ key = "linkAsk", edit = { default = target }, onAccept = function(_, name) requestLink(name) end,
		text = L["Link with your other account: name of the character played there (on this realm, same faction)."] })
end

---------------------------------------------------------------- tooltip
local function fillTooltip(tt)
	scan()
	tt:AddLine("ProfCD", ACCENT[1], ACCENT[2], ACCENT[3])
	local any = false
	for _, c in ipairs(charList(db.showAlts)) do
		if next(c.cds) then
			any = true
			tt:AddLine(" ")
			tt:AddLine(nameOf(c))
			for _, cd in ipairs(TRACKED) do
				local ra = c.cds[cd.key]
				if ra then
					tt:AddDoubleLine("|T" .. itemIcon(cd.icon) .. ":14|t " .. cd.label, fmt(ra), 0.9, 0.9, 0.9, 1, 1, 1)
				end
			end
		end
	end
	if not any then tt:AddLine(L["No profession cooldowns known yet."], 0.6, 0.6, 0.6) end
	tt:AddLine(" ")
	tt:AddLine(L["|cffffffffClick:|r mats and details"], 0.8, 0.8, 0.8)
	tt:AddLine(L["|cffffffffDrag:|r move this button"], 0.8, 0.8, 0.8)
end

---------------------------------------------------------------- window
local rows = {}
local MAX_VIEW_H = 376 -- the List page (banner + switch row) stays under 85 % of a 768 screen

-- Forget another character (its cooldowns and mats), after a question.
local function forgetChar(c)
	if c == me then return end
	for key, x in pairs(db.chars) do
		if x == c then db.chars[key] = nil end
	end
	drawWindow()
end

local function getRow(i)
	if rows[i] then return rows[i] end
	local parent = scrollChild
	local r = {}
	r.icon = parent:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(16, 16)
	r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	r.label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.label:SetJustifyH("LEFT")
	r.time = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.time:SetJustifyH("RIGHT")
	r.status = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.status:SetJustifyH("LEFT")
	r.status:SetWidth(226)
	r.status:SetWordWrap(false)
	-- x on the line of another character: forget it
	r.forget = CreateFrame("Button", nil, parent)
	r.forget:SetSize(16, 16)
	local x = r.forget:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	x:SetPoint("CENTER")
	x:SetText("x")
	x:SetTextColor(0.55, 0.59, 0.65)
	r.forget:SetFontString(x)
	r.forget:SetScript("OnEnter", function(self)
		x:SetTextColor(1, 0.4, 0.4)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L["Forget this character"])
		GameTooltip:AddLine(L["Removes its cooldowns and mats from ProfCD, e.g. a deleted or renamed character. It comes back when it logs in."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	r.forget:SetScript("OnLeave", function()
		x:SetTextColor(0.55, 0.59, 0.65)
		GameTooltip:Hide()
	end)
	r.forget:SetScript("OnClick", function(self)
		if self.c then
			confirm({ key = "forget", args = { self.c.name }, data = self.c, accept = YES, cancel = NO, onAccept = forgetChar,
				text = L["Forget %s? Its cooldowns and mats leave ProfCD until it logs in again."] })
		end
	end)
	r.forget:Hide()
	rows[i] = r
	return r
end

-- Names from the game can be longer than the English ones: a smaller font until the name ends before
-- the time.
local function fitName(r)
	local room = 284 - 22 - (tonumber(r.time:GetStringWidth()) or 0) - 6
	if (tonumber(r.label:GetStringWidth()) or 0) <= room then return end
	local file, size, flags = r.label:GetFont()
	if not (file and size) then return end
	r.shrunk = true
	while size > 8 and (tonumber(r.label:GetStringWidth()) or 0) > room do
		size = size - 1
		r.label:SetFont(file, size, flags or "")
	end
end

-- Two missing materials with long names do not fit the status either: smaller, down to 8.
local function fitStatus(r)
	if r.statusShrunk then
		r.status:SetFontObject("GameFontHighlightSmall")
		r.statusShrunk = nil
	end
	local function wide() return (tonumber(r.status.GetUnboundedStringWidth and r.status:GetUnboundedStringWidth() or r.status:GetStringWidth()) or 0) > 226 end
	if not wide() then return end
	local file, size, flags = r.status:GetFont()
	if not (file and size) then return end
	r.statusShrunk = true
	while size > 8 and wide() do
		size = size - 1
		r.status:SetFont(file, size, flags or "")
	end
end

local function placeRow(i, y, kind, icon, label, timeTxt, status, other)
	local parent = scrollChild
	local r = getRow(i)
	if kind == "char" and i > 1 then y = y - 8 end
	local hasIcon = icon ~= nil
	if r.y ~= y then
		r.icon:ClearAllPoints()
		r.icon:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
		r.time:ClearAllPoints()
		r.time:SetPoint("TOPRIGHT", parent, "TOPLEFT", 284, y - 2)
		r.status:ClearAllPoints()
		r.status:SetPoint("TOPLEFT", parent, "TOPLEFT", 300, y - 3)
		r.forget:ClearAllPoints()
		r.forget:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y)
	end
	if r.y ~= y or r.hasIcon ~= hasIcon then
		r.label:ClearAllPoints()
		r.label:SetPoint("TOPLEFT", parent, "TOPLEFT", hasIcon and 22 or 0, y - 2)
		r.hasIcon = hasIcon
	end
	r.y = y
	if icon then r.icon:SetTexture(icon) end
	r.icon:SetShown(hasIcon)
	if r.kind ~= kind then
		r.label:SetFontObject(kind == "char" and "GameFontNormal" or "GameFontHighlight")
		r.kind = kind
	end
	if r.shrunk then
		r.label:SetFontObject(kind == "char" and "GameFontNormal" or "GameFontHighlight")
		r.shrunk = nil
	end
	r.label:SetText(label)
	r.label:Show()
	r.time:SetText(timeTxt or "")
	r.time:Show()
	if kind == "cd" then fitName(r) end
	r.status:SetText(status or "")
	fitStatus(r)
	r.status:Show()
	r.forget.c = other
	r.forget:SetShown(other ~= nil)
	return y - (kind == "char" and 22 or 18)
end

---------------------------------------------------------------- shopping list
-- Prices, read only: VendorFloor's price through its API (VendorFloorAPI, version 1 and later: the
-- usual price of its scans, else the lowest of the last one), else its saved usual price (median
-- of its daily prices, VendorFloorDB, older versions), else Auctionator's latest price. All are
-- optional; any other data layout gives no price.
local AH_CUT = 0.95 -- the auction house keeps 5% of a sale
local priceBuf = {}

local function vendorFloorPrice(id)
	local vf = _G["VendorFloorDB"]
	local h = type(vf) == "table" and type(vf.prices) == "table" and vf.prices[id .. ":0:0:0"]
	if type(h) ~= "table" then return nil end
	wipe(priceBuf)
	for _, v in pairs(h) do
		if type(v) == "number" and v > 0 and v < huge then priceBuf[#priceBuf + 1] = v end
	end
	local n = #priceBuf
	if n == 0 then return nil end
	tsort(priceBuf)
	if n % 2 == 1 then return priceBuf[(n + 1) / 2] end
	return (priceBuf[n / 2] + priceBuf[n / 2 + 1]) / 2
end

local function auctionatorPrice(id)
	local A = _G["Auctionator"]
	local api = type(A) == "table" and type(A.API) == "table" and A.API.v1
	if type(api) ~= "table" or type(api.GetAuctionPriceByItemID) ~= "function" then return nil end
	local ok, p = pcall(api.GetAuctionPriceByItemID, ADDON, id)
	if ok and type(p) == "number" and p > 0 and p < huge then return p end
	return nil
end

local function vfAPI()
	local api = _G["VendorFloorAPI"]
	if type(api) == "table" and type(api.version) == "number" and api.version >= 1 then return api end
	return nil
end

local function vfApiPrice(id)
	local api = vfAPI()
	if not api or type(api.GetPrice) ~= "function" then return nil end
	local ok, low, usual = pcall(api.GetPrice, id)
	if not ok then return nil end
	if type(usual) == "number" and usual > 0 and usual < huge then return usual end
	if type(low) == "number" and low > 0 and low < huge then return low end
	return nil
end

local function priceOf(id) return vfApiPrice(id) or vendorFloorPrice(id) or auctionatorPrice(id) end

local MUTED = "|cff8d97a5"

-- The mark next to a profit: a small green arrow up, or a red one down for a loss (the amount
-- itself is shown without a sign). Each with its leading space.
local ARROW = "|TInterface\\AddOns\\ProfCD\\Libs\\BencepoUI\\art\\chevron_down:12:12:0:0:32:32:0:32:%d:%d:%d:%d:%d|t"
local GAIN = " " .. ARROW:format(32, 0, 108, 197, 140) -- the texture points down: flipped
local LOSS = " " .. ARROW:format(0, 32, 230, 92, 80)

-- One recipe of one character: the mats to buy, their cost, how many lack a price, what the
-- result sells for and the profit of a craft (both nil when a price is missing).
local function shoppingFor(c, r)
	local mats, cost, unpriced = {}, 0, 0
	---@type number|nil
	local matCost = 0 -- all mats of one craft; nil once a price is missing
	for _, rg in ipairs(reagentsOf(r)) do
		local id, need = rg[1], rg[2]
		local m = c.mats[id]
		local p, short = priceOf(id), need - (m and m[2] or 0)
		matCost = matCost and p and matCost + p * need
		if short > 0 then
			mats[#mats + 1] = { id = id, count = short, cost = p and p * short }
			if p then cost = cost + p * short else unpriced = unpriced + 1 end
		end
	end
	local res = resultOf(r)
	local rp = res and priceOf(res[1])
	local sells = rp and floor(rp * res[2] + 0.5)
	local profit = rp and matCost and floor(rp * res[2] * AH_CUT - matCost + 0.5)
	return mats, cost, unpriced, sells, profit
end

-- What to buy for one craft of each known recipe whose mats are missing (bags + bank), per
-- character of this account (not the linked one's), and the total.
local function shoppingData()
	local groups, total, unpriced = {}, 0, 0
	for _, c in ipairs(charList(db.showAlts)) do
		local group
		for _, cd in ipairs(TRACKED) do
			for _, r in ipairs(cd.recipes) do
				if not c.linked and c.known[r.id] then
					local mats, cost, nop, sells, profit = shoppingFor(c, r)
					if #mats > 0 then
						if not group then
							group = { name = nameOf(c) }
							groups[#groups + 1] = group
						end
						total, unpriced = total + cost, unpriced + nop
						group[#group + 1] = { icon = cd.icon, label = r.label, mats = mats, cost = cost,
							unpriced = nop, sells = sells, profit = profit }
					end
				end
			end
		end
	end
	return groups, total, unpriced
end

-- The table of the Shopping tab (Ben, Dec 26: a table like the Cooldowns list): recipe, mats to
-- buy, their cost, what the result sells for and the profit, grouped by character. A number
-- column is as wide as its widest text and the recipe name wraps, so nothing is ever cut.
local SHOP_HEADS = { L["RECIPE"], L["TO BUY"], L["BUY COST"], L["SELLS FOR"], L["PROFIT"] }
local SHOP_MIN = { 0, 80, 80, 80, 90 }
local SHOP_PAD, SHOP_GAP, SHOP_SLOT = 10, 8, 22
local SHOP_STEP = SHOP_SLOT + SHOP_GAP
local NONE = {}
local NO_PRICE = MUTED .. L["no price"] .. "|r"
local shopView

local function textOn(parent, font, color)
	local fs = parent:CreateFontString(nil, "OVERLAY", font)
	fs:SetTextColor(color[1], color[2], color[3])
	return fs
end

local function lineOn(parent)
	local t = parent:CreateTexture(nil, "BORDER")
	local c = win.T.line
	t:SetColorTexture(c[1], c[2], c[3], 1)
	t:SetHeight(1)
	t:SetPoint("TOPLEFT", 1, 0)
	t:SetPoint("TOPRIGHT", -1, 0)
	return t
end

-- A panel with a 1 px line border, as the window's cards.
local function panelOn(sec, UI, color)
	local f = CreateFrame("Frame", nil, sec, "BackdropTemplate")
	f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	UI:Paint(f, color, 1)
	local l = win.T.line
	f:SetBackdropBorderColor(l[1], l[2], l[3], 1)
	return f
end

local function buildShopView(sec, UI)
	local T = win.T
	local v = { sec = sec, rows = {}, heads = {} }
	local card = panelOn(sec, UI, T.panel)
	card:SetPoint("TOPLEFT", sec, "TOPLEFT", 12, -8)
	card:SetPoint("TOPRIGHT", sec, "TOPRIGHT", -12, -8)
	v.card = card
	for i, title in ipairs(SHOP_HEADS) do
		v.heads[i] = textOn(card, "GameFontHighlightSmall", T.muted)
		v.heads[i]:SetText(title)
	end
	v.empty = textOn(card, "GameFontHighlight", T.muted)
	v.empty:SetPoint("CENTER")
	v.empty:SetWidth(520)
	v.empty:SetText(L["Nothing to buy: every known craft has its mats in the bags or the bank."])
	local box = panelOn(sec, UI, T.well)
	box:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -8)
	box:SetPoint("TOPRIGHT", card, "BOTTOMRIGHT", 0, -8)
	box:SetHeight(32)
	v.box = box
	v.total = textOn(box, "GameFontHighlight", T.text)
	v.total:SetPoint("CENTER")
	v.foot = textOn(sec, "GameFontHighlightSmall", T.muted)
	v.foot:SetPoint("TOP", box, "BOTTOM", 0, -8)
	v.foot:SetText(L["Mats for one craft each. Profit: sale after the 5% cut minus all mats."])
	return v
end

local function slotEnter(self)
	local m = self.mat
	if not m then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:AddLine(m.count .. "x " .. itemName(m.id))
	GameTooltip:AddLine(m.cost and LibStub("BencepoUI-1.0"):Coins(m.cost) or L["no price"], 1, 1, 1)
	GameTooltip:Show()
end

local function slotLeave() GameTooltip:Hide() end

local function shopSlot(row, i)
	local s = row.slots[i]
	if s then return s end
	s = CreateFrame("Frame", nil, row.frame)
	s:SetSize(SHOP_SLOT, SHOP_SLOT)
	s:EnableMouse(true)
	s.icon = s:CreateTexture(nil, "ARTWORK")
	s.icon:SetAllPoints()
	s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	s.count = s:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	s.count:SetPoint("BOTTOMRIGHT", 4, -3)
	s:SetScript("OnEnter", slotEnter)
	s:SetScript("OnLeave", slotLeave)
	row.slots[i] = s
	return s
end

local function shopRow(v, n)
	local row = v.rows[n]
	if row then return row end
	local f = CreateFrame("Frame", nil, v.card)
	row = { frame = f, slots = {} }
	row.shade = f:CreateTexture(nil, "BACKGROUND")
	row.shade:SetPoint("TOPLEFT", 1, 0)
	row.shade:SetPoint("BOTTOMRIGHT", -1, 0)
	row.shade:SetColorTexture(0, 0, 0, 0.3)
	lineOn(f)
	row.icon = f:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(24, 24)
	row.icon:SetPoint("LEFT", SHOP_PAD, 0)
	row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	row.name = textOn(f, "GameFontHighlight", win.T.text)
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(true)
	row.cost = textOn(f, "GameFontHighlight", win.T.text)
	row.sells = textOn(f, "GameFontHighlight", win.T.text)
	row.profit = textOn(f, "GameFontNormal", win.T.text)
	row.nums = { row.cost, row.sells, row.profit }
	v.rows[n] = row
	return row
end

-- Fills the table; returns the height it takes in the section.
local function fillShopView(v, UI, groups, total, unpriced)
	local coins = function(copper) return UI:Coins(copper) end
	local width = tonumber(v.sec:GetWidth()) or 0
	if width <= 0 then width = 580 end
	local cardW = width - 24
	-- texts first: the columns are measured from them
	local col = { unpack(SHOP_MIN) }
	local function fit(i, fs) col[i] = max(col[i], floor((tonumber(fs:GetStringWidth()) or 0) + 6.5)) end
	for i = 2, 5 do fit(i, v.heads[i]) end
	local n = 0
	for _, group in ipairs(groups) do
		n = n + 1
		local row = shopRow(v, n)
		row.name:SetText(group.name)
		row.e = nil
		for _, e in ipairs(group) do
			n = n + 1
			row = shopRow(v, n)
			row.name:SetText(e.label)
			row.icon:SetTexture(itemIcon(e.icon))
			row.e, row.tall = e, e.unpriced > 0 and e.cost > 0
			if e.unpriced == 0 then
				row.cost:SetText(coins(e.cost))
			elseif row.tall then
				row.cost:SetText(coins(e.cost) .. "\n" .. MUTED .. L["+ no price"] .. "|r")
			else
				row.cost:SetText(NO_PRICE)
			end
			row.sells:SetText(e.sells and coins(e.sells) or NO_PRICE)
			local p = e.profit
			if p then
				local mark = p < 0 and LOSS or p > 0 and GAIN or ""
				row.profit:SetText(coins(p < 0 and -p or p) .. mark)
			else
				row.profit:SetText(NO_PRICE)
			end
			col[2] = max(col[2], #e.mats * SHOP_STEP)
			fit(3, row.cost); fit(4, row.sells); fit(5, row.profit)
		end
	end
	-- centre of each number column, from the right edge
	local cx, right = {}, SHOP_PAD
	for i = 5, 2, -1 do
		cx[i] = right + col[i] / 2
		right = right + col[i] + SHOP_GAP
	end
	local nameX = SHOP_PAD + 24 + SHOP_GAP
	local nameW = max(60, cardW - nameX - right)

	local none = n == 0
	v.empty:SetShown(none)
	v.box:SetShown(not none)
	v.foot:SetShown(not none)
	for i, head in ipairs(v.heads) do
		head:ClearAllPoints()
		if i == 1 then
			head:SetPoint("LEFT", v.card, "TOPLEFT", SHOP_PAD, -13)
		else
			head:SetPoint("CENTER", v.card, "TOPRIGHT", -cx[i], -13)
		end
		head:SetShown(not none)
	end

	local y = none and 48 or 26
	for r = 1, n do
		local row = v.rows[r]
		local e, f = row.e, row.frame
		row.shade:SetShown(not e)
		row.icon:SetShown(e ~= nil)
		for _, fs in ipairs(row.nums) do fs:SetShown(e ~= nil) end
		row.name:ClearAllPoints()
		row.name:SetPoint("LEFT", f, "LEFT", e and nameX or SHOP_PAD, 0)
		row.name:SetWidth(e and nameW or cardW - 2 * SHOP_PAD)
		local h = 22
		if e then
			h = max(row.tall and 40 or 34, floor((tonumber(row.name:GetStringHeight()) or 0) + 14))
			for i, fs in ipairs(row.nums) do
				fs:ClearAllPoints()
				fs:SetPoint("CENTER", f, "RIGHT", -cx[i + 2], 0)
			end
		end
		local mats = e and e.mats or NONE
		local x = cx[2] + (#mats * SHOP_STEP - SHOP_GAP) / 2
		for i, m in ipairs(mats) do
			local s = shopSlot(row, i)
			s.mat = m
			s.icon:SetTexture(itemIcon(m.id))
			s.count:SetText(m.count)
			s:ClearAllPoints()
			s:SetPoint("LEFT", f, "RIGHT", -x + (i - 1) * SHOP_STEP, 0)
			s:Show()
		end
		for i = #mats + 1, #row.slots do row.slots[i]:Hide() end
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", v.card, "TOPLEFT", 0, -y)
		f:SetPoint("TOPRIGHT", v.card, "TOPRIGHT", 0, -y)
		f:SetHeight(h)
		f:Show()
		y = y + h
	end
	for i = n + 1, #v.rows do v.rows[i].frame:Hide() end
	v.card:SetHeight(y + 1)
	if none then return 8 + y + 1 + 8 end
	local sum = MUTED .. L["Total to buy"] .. "|r  " .. coins(total)
	if unpriced > 0 then sum = sum .. "  " .. MUTED .. format(L["%d without a price"], unpriced) .. "|r" end
	v.total:SetText(sum)
	v.foot:SetWidth(cardW)
	-- card, gap, total box, gap, footnote, gap
	return 8 + y + 1 + 8 + 32 + 8 + floor((tonumber(v.foot:GetStringHeight()) or 12) + 0.5) + 8
end

-- Fills the section while it is open; returns true when its height changed.
local function updateShopping()
	if not (shopSec and shopSec.open) then return false end
	local UI = LibStub("BencepoUI-1.0")
	shopView = shopView or buildShopView(shopSec, UI)
	local h = fillShopView(shopView, UI, shoppingData())
	if h == shopSec.h then return false end
	shopSec.h = h
	return true
end

-- VendorFloor's "PricesUpdated" (a new scan, shared prices): the shopping list is filled again
-- when it is shown. Registered once at login (VendorFloor may load after ProfCD).
local vfHook = {}
function vfHook.Register()
	local api = vfAPI()
	if vfHook.done or not api or type(api.RegisterCallback) ~= "function" then return end
	vfHook.done = pcall(api.RegisterCallback, vfHook, "PricesUpdated", function()
		if win and win:IsShown() and updateShopping() then win:Relayout() end
	end)
end

drawWindow = function()
	if not (win and win:IsShown()) then return end
	local i, y = 0, 0
	for _, c in ipairs(charList(db.showAlts)) do
		if next(c.cds) then
			local sub = c == me and L["this character"] or format(L["as of %s"], date("%d.%m. %H:%M", c.seen or 0))
			if c.linked then sub = format(L["%s, other account"], sub) end
			i = i + 1
			y = placeRow(i, y, "char", nil, nameOf(c) .. "  |cff8d97a5" .. sub .. "|r", nil, nil, c ~= me and c or nil)
			for _, cd in ipairs(TRACKED) do
				local ra = c.cds[cd.key]
				if ra then
					local r = cd.recipes[1]
					i = i + 1
					y = placeRow(i, y, "cd", itemIcon(cd.icon), cd.label, fmt(ra), c.known[r.id] and matStatus(c, r), nil)
				end
			end
		end
	end
	if i == 0 then
		i = 1
		y = placeRow(i, y, "char", nil, L["|cff8d97a5No profession cooldowns known yet. Log in once with each crafter.|r"])
	end
	for j = i + 1, #rows do
		local r = rows[j]
		r.icon:Hide(); r.label:Hide(); r.time:Hide(); r.status:Hide(); r.forget:Hide()
	end
	local contentH = max(-y, 24)
	local viewH = min(contentH, MAX_VIEW_H)
	scrollChild:SetHeight(contentH)
	scrollFrame:SetHeight(viewH)
	-- the list sits in the always visible box on top; the window follows its height
	local box = win.banner
	box.h = viewH + 12 + 26 -- 26: the row of "Show other characters" above the list
	box:SetHeight(box.h)
	updateShopping()
	win:Relayout()
end

-- Players without the minimap button get an account-wide macro "ProfCD" (/pcd):
-- one click opens the window, the next closes it. Made when the button is turned
-- off; at login only once, so a macro the player deleted is not forced back.
local MACRO_NAME = "ProfCD"
local macroPending, macroForce = false, false

local function ensureMacro(force)
	if not CreateMacro or not GetMacroIndexByName then return end
	if GetMacroIndexByName(MACRO_NAME) > 0 then db.macroMade = true; return end
	if db.macroMade and not force then return end
	if InCombatLockdown() then macroPending, macroForce = true, macroForce or force; return end
	if GetNumMacros() >= (MAX_ACCOUNT_MACROS or 120) then
		say(L["no free account macro slot. Type /pcd to open the window."])
		return
	end
	local ok = pcall(CreateMacro, MACRO_NAME, "INV_Misc_PocketWatch_01", "/pcd", nil)
	if not ok then ok = pcall(CreateMacro, MACRO_NAME, "INV_MISC_QUESTIONMARK", "/pcd", nil) end
	if ok then
		db.macroMade = true
		say(format(L["created the macro \"%s\" (/macro, general tab). Put it on a bar: one click opens the window, the next closes it."], MACRO_NAME))
	end
end

local function applyMinimap(fromOption)
	if not LDBIcon then return end
	db.minimap.hide = not db.showMinimap
	if db.showMinimap then LDBIcon:Show(ADDON) else LDBIcon:Hide(ADDON) end
	if not db.showMinimap then ensureMacro(fromOption) end
end

local function buildWindow()
	local UI = LibStub("BencepoUI-1.0")
	-- colours of the logo family with ProfCD's green; the player's style (Appearance) on top
	local THEME = UI:ApplyStyle({ accent = ACCENT }, db.style, UI:Look(db))
	win = UI:CreateWindow({
		name = "ProfCDWindow", title = "ProfCD", addon = "ProfCD", subtitle = L["profession cooldowns"],
		width = 580, height = 200, theme = THEME, db = db, posKey = "winPos",
		bugUrl = BUG_URL, tabs = true, site = "https://bencepo.github.io/profcd/",
		onShow = function() scan(); drawWindow() end,
	})
	-- tabs (BencepoUI 33), in this order; the sections below pick theirs with win:Tab(key)
	for _, t in ipairs({ { "cds", L["Cooldowns"], "hourglass" }, { "shop", L["Shopping"], "basket" },
		{ "link", L["Linked account"], "link" }, { "look", L["Look"], "palette" } }) do
		win:Tab(t[1], t[2], t[3])
	end
	-- the Cooldowns tab in two pages (BencepoUI 34, Ben's design A): the list, and its alerts, so a long
	-- list never pushes them out of the window. Menu audit (Dec 25): the page "Options" became "Alerts"
	-- (its minimap switch is on Look, "Show other characters" above the list); a saved page follows.
	if type(db.uiPage) == "table" and db.uiPage.cds == "options" then db.uiPage.cds = "alerts" end
	local cdPages = win:Tab("cds"):SubTabs({ { "list", L["List"], "hourglass" }, { "alerts", L["Alerts"], "bell" } })
	-- always visible: the cooldown list, with the switch that changes what it shows above it
	local box = cdPages.list:Banner(158)
	-- the list sits on a card (crest windows draw no box around the banner)
	UI:Paint(box, win.T.panel, 1)
	box:SetBackdropBorderColor(win.T.line[1], win.T.line[2], win.T.line[3], 1)
	scrollFrame = CreateFrame("ScrollFrame", nil, box, "UIPanelScrollFrameTemplate")
	box:Check(12, -4, L["Show other characters"], L["Cooldowns and mats of your other characters, as of their last login."],
		function() return db.showAlts end, function(v) db.showAlts = v; drawWindow() end)
	scrollFrame:SetPoint("TOPLEFT", 4, -32)
	scrollFrame:SetPoint("TOPRIGHT", -24, -32)
	scrollFrame:SetHeight(120)
	scrollChild = CreateFrame("Frame", nil, scrollFrame)
	scrollChild:SetWidth(524)
	scrollChild:SetHeight(1)
	scrollFrame:SetScrollChild(scrollChild)

	-- collapsible sections, all closed at first
	-- shopping list: closed at first like the others, filled while open
	win:Tab("shop")
	local sec = win:Section("shopping", L["Shopping list"], 40, "basket")
	shopSec = sec
	win:OnRefresh(function() if updateShopping() then win:Relayout() end end)

	sec = cdPages.alerts:Section("chat", L["Chat notice"], 32, "list")
	sec:Check(16, -8, L["Chat notice when ready"], L["A line in the chat when a cooldown of this character is ready."],
		function() return db.notify end, function(v) db.notify = v; scheduleReady() end)

	sec = cdPages.alerts:Section("alert", L["Ready alert"], 198, "bell")
	sec:Check(16, -8, L["Ready alert"], L["A message on screen, with a sound, when a cooldown of a character of this account is ready. At login one message lists what became ready while you were away. Move it in Edit Mode."],
		function() return db.alert end, function(v)
			db.alert = v
			if v then collectAlerts(false, true) end
			scheduleReady()
		end)
	local sound = sec:Dropdown(200, -6, L["Sound"], 170, UI:SoundChoices(), function() return db.alertSound end, function(v)
		db.alertSound = v
		UI:PlaySound(v)
	end, L["Played with the ready alert."])
	local test = sec:Button(L["Test"], 70, function() showAlert({ me, TRACKED[1] }, false, true) end,
		L["Shows a sample alert with its sound."])
	-- right of the sound box, on its vertical centre: it follows the box when a long sound name
	-- widens it
	test:SetPoint("LEFT", sound, "RIGHT", 10, 0)
	-- the box grows to its longest choice; it stops where Test would leave the section, and the
	-- chosen name then takes the small font (as the toolkit does at the window's edge)
	sec:OnRefresh(function()
		local room = (sec:GetWidth() or 0) - 200 - 10 - test:GetWidth() - 16
		if room < 170 or sound:GetWidth() <= room then return end
		sound:SetWidth(room)
		for _, r in ipairs({ sound:GetRegions() }) do
			if r.GetObjectType and r:GetObjectType() == "FontString" then
				r:SetFontObject((r:GetStringWidth() or 0) > room - 28 and "GameFontHighlightSmall" or "GameFontHighlight")
			end
		end
	end)
	sec:Text(16, -62, L["Alert for:"], 200)
	for i, cd in ipairs(TRACKED) do
		local col, row = (i - 1) % 3, floor((i - 1) / 3)
		alertChecks[i] = sec:Check(16 + col * 184, -82 - row * 22, cd.short or cd.label, nil,
			function() return not db.alertOff[cd.key] end, function(v)
				db.alertOff[cd.key] = (not v) or nil
				if v then collectAlerts(false, true) end
				scheduleReady()
			end)
	end

	win:Tab("link")
	sec = win:Section("link", L["Linked account"], 36, "link")
	local link = sec:Button(L["Link other account"], 140, askLink,
		L["Play two accounts at the same time? Link them once and each sees the cooldowns and mats of the other's characters while both are online. Target a character of the other account first to fill in its name."])
	link:SetPoint("TOPLEFT", 16, -8)
	linkStatus = sec:Text(166, -14, "", 398)
	unlinkButton = sec:Button(L["Unlink"], 70, function()
		confirm({ key = "unlink", accept = YES, cancel = NO, onAccept = unlinkAll,
			text = L["Unlink the other account? Its characters leave ProfCD on both accounts."] })
	end,
		L["Removes the link and the characters of the other account, on both accounts."])
	unlinkButton:SetPoint("TOPRIGHT", -16, -8)
	updateLinkStatus()

	win:Tab("look")
	sec = win:Section("style", L["Window"], 56, "palette")
	local function currentStyle() return db.style or "logo" end
	sec:Dropdown(16, -6, L["Style"], 200, UI:StyleChoices(), currentStyle, function(v)
		if v == currentStyle() then return end
		db.style = v
		UI:AskReload()
	end, L["Colours of ProfCD's window. Applies after reloading the interface."])
	sec:Text(270, -10, L["A new style applies after reloading the interface (/reload)."], 280)
	sec:WindowLook(UI:Look(db))
	-- the minimap switch sits here in every Bencepo addon (menu audit, Dec 25)
	sec = win:Section("general", L["General"], 32, "gear")
	sec:Check(16, -8, L["Minimap button"], L["Show the ProfCD button at the minimap. Turned off, a macro \"ProfCD\" is made for you: one click opens this window, the next closes it. /pcd works too."],
		function() return db.showMinimap end, function(v) db.showMinimap = v; applyMinimap(true) end)
	win:Footer()

	local acc = 0
	win:HookScript("OnShow", function() acc = 0 end)
	win:HookScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc >= 15 then acc = 0; drawWindow() end
	end)
end

local function toggleWindow()
	if not (db and me) then return end
	if not win then buildWindow() end
	win:Toggle()
end

openWindow = function()
	if not (db and me) then return end
	if not win then buildWindow() end
	if not win:IsShown() then win:Toggle() end
end

---------------------------------------------------------------- minimap, slash
local function registerMinimap()
	local LDB = LibStub("LibDataBroker-1.1", true)
	LDBIcon = LibStub("LibDBIcon-1.0", true)
	if not (LDB and LDBIcon) then return end
	local obj = LDB:NewDataObject(ADDON, {
		type = "launcher",
		text = ADDON,
		icon = "Interface\\AddOns\\ProfCD\\Icons\\minimap",
		OnClick = function() toggleWindow() end,
		OnTooltipShow = fillTooltip,
	})
	db.minimap.hide = not db.showMinimap
	LDBIcon:Register(ADDON, obj, db.minimap)
end

function ProfCD_OnCompartmentClick() toggleWindow() end

SLASH_PROFCD1 = "/profcd"
SLASH_PROFCD2 = "/pcd"
SLASH_PROFCD3 = "/pc"
SlashCmdList.PROFCD = function(msg)
	if not (db and me) then return end
	msg = strtrim(msg or "")
	local UIt = LibStub("BencepoUI-1.0")
	if UIt.Trail then UIt:Trail(ADDON, "/pcd " .. msg) end
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	if cmd == "forget" and arg ~= "" then
		local target = arg:lower()
		local removed = false
		for key, c in pairs(db.chars) do
			if c ~= me and (c.name:lower() == target or key:lower() == target) then
				db.chars[key] = nil
				removed = true
			end
		end
		say(format(removed and L["forgot %s."] or L["no other character named %s."], arg))
		drawWindow()
	elseif cmd == "minimap" then
		db.showMinimap = not db.showMinimap
		applyMinimap(true)
		if win and win:IsShown() then win:Refresh() end
	else
		toggleWindow()
	end
end

---------------------------------------------------------------- events
local LOGIN_EVENTS = {
	"PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN",
	"SPELL_UPDATE_COOLDOWN", "SPELLS_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE",
	"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
	"PLAYER_LOGOUT", "PLAYER_REGEN_ENABLED", "CHAT_MSG_ADDON",
}

local combatScan = false
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self, event, arg1, ...)
	if event == "CHAT_MSG_ADDON" then
		onAddonMessage(arg1, ...)
	elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
		-- only for a name asked for: redraw once it is there
		if nameWanted[arg1] and clientItemName(arg1) then
			nameWanted[arg1] = false
			refreshNames()
			drawWindow()
		end
	elseif event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		self:UnregisterEvent("ADDON_LOADED")
		ProfCDDB = ProfCDDB or {}
		db = ProfCDDB
		for k, v in pairs(DEFAULTS) do
			if db[k] == nil then db[k] = v end
		end
		for _, k in ipairs({ "chars", "reagents", "results", "minimap", "peers", "alertOff" }) do db[k] = db[k] or {} end
		-- Report a bug, What's new and settings strings (BencepoUI 33): the options, no characters
		local UI = LibStub("BencepoUI-1.0")
		if UI.Register then
			UI:Register(ADDON, { sv = db, bugUrl = BUG_URL, site = "https://bencepo.github.io/profcd/", whatsNew = ns and ns.WhatsNew,
				theme = function() return win and win.T or UI:ApplyStyle({ accent = ACCENT }, db.style, UI:Look(db)) end,
				share = { version = 1, db = function() return db end, defaults = DEFAULTS,
					keys = function()
						local list = { "alertOff", "look", "style" }
						for k in pairs(DEFAULTS) do
							if not k:lower():find("pos") and not k:lower():find("made") then list[#list + 1] = k end
						end
						table.sort(list)
						return list
					end } })
		end
	elseif event == "PLAYER_LOGIN" then
		self:UnregisterEvent("PLAYER_LOGIN")
		vfHook.Register()
		myRealm = GetRealmName()
		local name = UnitName("player")
		local class = select(2, UnitClass("player"))
		-- Characters are kept by their GUID: the realm name the server reports can change
		-- (seen on Forever), which made the same character show up twice. Older entries of
		-- this character (same GUID, or same name and class without a GUID) are merged.
		local guid = UnitGUID("player")
		if guid and issecret(guid) then guid = nil end
		myServer = guid and guid:match("^Player%-(%d+)%-")
		local key = guid or (name .. "-" .. myRealm)
		local best
		for k, c in pairs(db.chars) do
			if k == key or (guid and c.guid == guid) or (not c.guid and c.name == name and c.class == class) then
				if not best or (c.seen or 0) > (best.seen or 0) then best = c end
				db.chars[k] = nil
			end
		end
		me = best or {}
		db.chars[key] = me
		me.name, me.realm, me.class, me.guid, me.server = name, myRealm, class, guid, myServer
		me.cds = me.cds or {}
		me.known = me.known or {}
		me.mats = me.mats or {}
		me.alerted = me.alerted or {}
		me.linked = nil
		db.peers[name] = nil -- a character of this account is never a peer
		initLink()
		pcall(self.RegisterEvent, self, "GET_ITEM_INFO_RECEIVED")
		pcall(self.RegisterEvent, self, "ITEM_DATA_LOAD_RESULT")
		refreshNames()
		for id in pairs(ITEM_NAMES) do clientItemName(id) end -- ask for them now, before the window shows
		LibStub("BencepoUI-1.0"):ToastAnchor({ addon = ADDON, db = db, key = "toastPos", theme = theme() })
		registerMinimap()
		if not db.showMinimap then ensureMacro(false) end
		for _, e in ipairs(LOGIN_EVENTS) do
			pcall(self.RegisterEvent, self, e)
		end
	elseif event == "PLAYER_ENTERING_WORLD" then
		if not self.loggedIn then
			self.loggedIn = true
			-- cooldowns and spells are not reliable in the first moments after login
			C_Timer.After(5, function()
				collectAlerts(true) -- before the scan sets this character's ready times to 0
				scan(true)
				loginReadyDone = true
				checkReady(true)
				scheduleReady()
				sayHello()
			end)
		else
			queueScan(2)
		end
	elseif event == "BANKFRAME_OPENED" then
		bankOpen = true
		queueScan(0.2)
	elseif event == "BANKFRAME_CLOSED" then
		bankOpen = false
	elseif event == "PLAYERBANKSLOTS_CHANGED" then
		if bankOpen then queueScan(0.2) end
	elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" then
		queueLearnReagents()
		queueScan(1)
	elseif event == "PLAYER_REGEN_ENABLED" then
		if macroPending then
			macroPending = false
			ensureMacro(macroForce)
			macroForce = false
		end
		if combatScan then
			combatScan = false
			queueScan(1)
		end
	elseif event == "PLAYER_LOGOUT" then
		scan()
	elseif InCombatLockdown() then
		-- cooldown and bag events fire with every spell in a fight; nothing to craft there,
		-- so one scan after the fight is enough
		combatScan = true
	else
		queueScan(1)
	end
end)
