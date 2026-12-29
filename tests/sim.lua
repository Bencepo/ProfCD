-- Two simulated WoW clients running ProfCD, connected by a fake whisper channel.
local SRC = arg[1]
local clock, now = 0, 1700000000
local timers = {}
local online = {}  -- [name] = client
local systemLines = {} -- [client name] = { visible lines }

local tseq = 0
local function after(d, fn) tseq = tseq + 1; timers[#timers + 1] = { at = clock + d, fn = fn, n = tseq } end
local function advance(sec)
	local target = clock + sec
	while true do
		table.sort(timers, function(a, b) if a.at ~= b.at then return a.at < b.at end return a.n < b.n end)
		local t = timers[1]
		if not t or t.at > target then break end
		table.remove(timers, 1)
		clock = t.at
		t.fn()
	end
	clock = target
end

local allObjs = {} -- every frame, texture and font string made, in order
local function anyObj()
	local o = {}
	allObjs[#allObjs + 1] = o
	return setmetatable(o, { __index = function(_, k)
		if not k:match("^%u") then return nil end
		return function(self, ...)
			if k == "SetScript" then rawset(self, "_script_" .. select(1, ...), select(2, ...)) end
			if k == "CreateFontString" or k == "CreateTexture" then
				local r = anyObj()
				rawset(r, "parent", self)
				return r
			end
			if k == "SetText" then rawset(self, "text", tostring((...))) end
			if k == "SetShown" then rawset(self, "hidden", not (...)) end
			if k == "Show" then rawset(self, "hidden", false) end
			if k == "Hide" then rawset(self, "hidden", true) end
			if k == "GetStringWidth" then return 6 * #(rawget(self, "text") or "") end
			if k == "GetStringHeight" then return 12 end
			if k == "IsShown" then return false end
			return nil
		end
	end })
end

-- Accepts any field and any call: stands in for the window and its widgets.
local function loose()
	return setmetatable({}, {
		__index = function(t, k)
			if k == "IsShown" then return function() return false end end
			local v = loose(); rawset(t, k, v); return v
		end,
		__call = function() return loose() end,
	})
end

local function newClient(name, guid, spells)
	local c = { name = name, popups = {}, chat = {}, buttons = {}, toasts = {}, sounds = {} }
	local env = {}
	local filters = {}
	local frames = {}
	c.env = env
	setmetatable(env, { __index = _G })
	env._G = env
	env.format, env.date, env.time = string.format, os.date, function() return now + math.floor(clock) end
	env.GetTime = function() return 1000 + clock end
	env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	env.print = function(...) c.chat[#c.chat + 1] = table.concat({ ... }, " ") end
	env.C_Timer = {
		After = after,
		NewTimer = function(d, fn)
			local tm = { cancelled = false }
			c.timersMade = (c.timersMade or 0) + 1
			-- a logged out client runs no more timers (they share the saved variables)
			after(d, function() if not tm.cancelled and not c.gone then fn() end end)
			function tm:Cancel() self.cancelled = true end
			return tm
		end,
		NewTicker = function(d, fn)
			local tk = { cancelled = false }
			local function loop() if not tk.cancelled then fn(); after(d, loop) end end
			after(d, loop)
			function tk:Cancel() self.cancelled = true end
			return tk
		end,
	}
	env.CreateFrame = function(_, _, parent)
		local f = anyObj()
		rawset(f, "parent", parent)
		frames[#frames + 1] = f
		return f
	end
	env.SlashCmdList = {}
	env.UnitIsPlayer = function() return false end
	-- BencepoUI: the questions (UI:Confirm) and the window's buttons are recorded
	-- sections by key (closed until a test opens one), their first text recorded
	c.sections = {}
	local function newSection(key)
		local sec = setmetatable({ open = false, h = 0 }, getmetatable(loose()))
		sec.Button = function(_, label, _, fn) c.buttons[label] = fn; return loose() end
		sec.Text = function()
			local fs = setmetatable({}, getmetatable(loose()))
			fs.SetText = function(self, t) self.text = t end
			fs.GetStringHeight = function() return 120 end
			if rawget(sec, "text") == nil then sec.text = fs end
			return fs
		end
		c.sections[key] = sec
		return sec
	end
	local win = setmetatable({
		Section = function(_, key, _, h) local sec = newSection(key); sec.h = h; return sec end,
		IsShown = function() return c.winShown end,
		OnRefresh = function(_, fn) c.refresh = fn end,
	}, getmetatable(loose()))
	local UI = setmetatable({
		Coins = function(_, copper) return copper .. "c" end,
		Confirm = function(_, _, o) c.popups[#c.popups + 1] = { which = o.key, data = o.data, o = o } end,
		CreateWindow = function() return win end,
		Toast = function(_, _, o) c.toasts[#c.toasts + 1] = o; return loose() end,
		ToastAnchor = function(_, o) c.anchor = o end,
		PlaySound = function(_, pick) c.sounds[#c.sounds + 1] = pick end,
	}, getmetatable(loose()))
	env.UnitName = function() return name end
	env.UnitClass = function() return "Mage", "MAGE" end
	env.UnitGUID = function() return guid end
	env.GetRealmName = function() return "Forever" end
	env.ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing."
	env.ChatFrame_AddMessageEventFilter = function(_, fn) filters[#filters + 1] = fn end
	env.IsPlayerSpell = function(id) return spells[id] ~= nil end
	env.C_Spell = { GetSpellCooldown = function(id)
		local readyAt = spells[id]
		if not readyAt or readyAt <= env.GetTime() then return { startTime = 0, duration = 0 } end
		return { startTime = readyAt - 3600, duration = 3600 }
	end }
	env.C_Item = { GetItemCount = function(id, bank)
		if c.counts and c.counts[id] then return c.counts[id] end
		if id == 15846 then
			local n = c.shakerBags or 0
			if bank and c.clientBankOpen then n = n + (c.shakerBank or 0) end
			return n
		end
		return 2
	end }
	env.C_Container = { GetItemCooldown = function(id)
		if id == 15846 and (c.shakerBags or 0) > 0 then
			local en = c.shakerEnable or 1
			local readyAt = c.shakerReadyAt
			if readyAt and readyAt > env.GetTime() then
				return readyAt - 255600, 255600, en
			end
			return 0, 0, en
		end
		return 0, 0, 0
	end }
	env.Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3 } }
	env.C_ChatInfo = {
		RegisterAddonMessagePrefix = function() end,
		SendAddonMessage = function(prefix, msg, chan, to)
			assert(#msg <= 255, "message too long: " .. #msg)
			local target = online[to]
			after(0.05, function()
				if target then
					target.fire("CHAT_MSG_ADDON", prefix, msg, chan, name .. "-Forever")
				else
					local line = env.ERR_CHAT_PLAYER_NOT_FOUND_S:format(to)
					local hidden = false
					for _, fn in ipairs(filters) do if fn(nil, "CHAT_MSG_SYSTEM", line) then hidden = true end end
					if not hidden then c.chat[#c.chat + 1] = "SYSTEM: " .. line end
				end
			end)
			return 0
		end,
	}
	env.InCombatLockdown = function() return false end
	env.LibStub = function(lib) if lib == "BencepoUI-1.0" then return UI end end
	-- answer the last question: accept (with the edit box text) or not
	c.answer = function(text)
		local q = table.remove(c.popups)
		if q.o.onAccept then q.o.onAccept(q.data, text) end
		return q
	end
	env.GetMacroIndexByName = function() return 1 end
	-- Locales.lua first, with the addon's table, as the .toc loads it
	local ns = {}
	for _, file in ipairs({ (SRC:gsub("ProfCD%.lua$", "Locales.lua")), SRC }) do
		local chunk = assert(loadfile(file))
		setfenv(chunk, env)
		chunk("ProfCD", ns)
	end
	local evFrame = frames[#frames] -- the events frame is created last
	c.fire = function(ev, ...) evFrame._script_OnEvent(evFrame, ev, ...) end
	c.login = function(db)
		env.ProfCDDB = db
		online[name] = c
		c.fire("ADDON_LOADED", "ProfCD")
		c.fire("PLAYER_LOGIN")
		c.fire("PLAYER_ENTERING_WORLD")
	end
	c.logout = function()
		c.fire("PLAYER_LOGOUT")
		c.gone = true
		online[name] = nil
	end
	return c
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function check(cond, msg) if not cond then error("FAIL: " .. msg, 2) end print("ok  " .. msg) end

-- Account A: Alchy (transmute on cooldown) and an alt Tailor (Mooncloth), Account B: Bob, Bobalt
local dbA, dbB = {}, {}
local alchy = newClient("Alchy", "Player-5000-0000AAAA", { [17187] = 1000 + 3000, [11480] = 1000 + 100 })
local tailor = newClient("Tailor", "Player-5000-0000AAAB", { [18560] = 1000 + 50000 })
local bob = newClient("Bob", "Player-5000-0000BBBB", { [11479] = 1000 + 1800 })
local bobalt = newClient("Bobalt", "Player-5000-0000BBBC", { [17187] = 0 })

-- A plays Tailor once, then Alchy. B plays Bobalt once, then Bob.
tailor.login(dbA); advance(10); tailor.logout()
bobalt.login(dbB); advance(10); bobalt.logout()
alchy.login(dbA); bob.login(dbB); advance(10)
check(count(dbA.chars) == 2 and count(dbB.chars) == 2, "each account knows its own two characters")
check(#alchy.chat == 0 or not alchy.chat[1]:find("SYSTEM"), "no hello whispers before linking")

-- Alchy links Bob
alchy.env.SlashCmdList.PROFCD("")
alchy.buttons["Link other account"]()
check(alchy.popups[1] and alchy.popups[1].which == "linkAsk" and alchy.popups[1].o.edit, "Alchy gets the name question with an edit box")
alchy.answer("Bob")
advance(1)
check(bob.popups[1] and bob.popups[1].which == "link" and bob.popups[1].data == "Alchy"
	and bob.popups[1].o.args[1] == "Alchy", "Bob gets the link question")
bob.answer()
advance(30)
check(count(dbA.chars) == 4, "account A now shows 4 characters (got " .. count(dbA.chars) .. ")")
check(count(dbB.chars) == 4, "account B now shows 4 characters (got " .. count(dbB.chars) .. ")")
check(dbA.peers.Bob and dbA.peers.Bobalt and not dbA.peers.Alchy, "A peers: Bob, Bobalt")
check(dbB.peers.Alchy and dbB.peers.Tailor and not dbB.peers.Bob, "B peers: Alchy, Tailor")
check(dbB.chars["Player-5000-0000AAAA"].cds.tm17187 > 0, "B sees Alchy's Arcanite cooldown")
check(dbB.chars["Player-5000-0000AAAB"].cds.mooncloth > 0, "B sees Tailor's Mooncloth cooldown")
check(dbA.chars["Player-5000-0000BBBB"].cds.tm11479 > 0, "A sees Bob's Gold transmute cooldown")
check(dbA.chars["Player-5000-0000BBBB"].mats[3575][2] == 2, "mats come along")
check(dbA.chars["Player-5000-0000AAAA"].linked == nil, "own character stays unlinked")

-- broken record parts: out of range parts are dropped without a Lua error, and a part 1 left over
-- from a transfer cut off at logout does not spoil the next record under the same number
local function fromBob(msg) alchy.fire("CHAT_MSG_ADDON", "ProfCD", msg, "WHISPER", "Bob-Forever") end
fromBob("D90,5,2:xx"); fromBob("D90,6,2:yy"); fromBob("D90,0,2:zz")
check(true, "out of range record parts cause no error")
local rec = "1^Player-5000-0000BBBD^Bobtwo^Forever^MAGE^5000^1700000100^tm11479=0^11479^"
fromBob("D91,1,2:stale")
fromBob("D91,1,2:" .. rec:sub(1, 20)); fromBob("D91,2,2:" .. rec:sub(21))
check(dbA.chars["Player-5000-0000BBBD"] and dbA.chars["Player-5000-0000BBBD"].name == "Bobtwo", "a new part 1 replaces a stale one")

-- live update: Bob's Gold cooldown ends while both play
local before = dbA.chars["Player-5000-0000BBBB"].cds.tm11479
advance(1900)
bob.fire("SPELL_UPDATE_COOLDOWN"); advance(10)
check(dbA.chars["Player-5000-0000BBBB"].cds.tm11479 == 0 and before > 0, "A sees Bob's cooldown go ready live")

-- Next session: A logs in on Tailor, B on Bobalt. Hidden whispers to offline names stay hidden.
alchy.logout(); bob.logout(); advance(5)
tailor = newClient("Tailor", "Player-5000-0000AAAB", { [18560] = 1000 + 50000 })
tailor.login(dbA); advance(10)
local visible = 0
for _, l in ipairs(tailor.chat) do if l:find("SYSTEM") then visible = visible + 1 end end
check(visible == 0, "'not playing' errors are hidden (" .. visible .. " visible)")
bobalt = newClient("Bobalt", "Player-5000-0000BBBC", { [17187] = 0 })
bobalt.login(dbB); advance(30)
check(dbA.chars["Player-5000-0000BBBC"].seen > dbA.chars["Player-5000-0000BBBB"].seen, "Bobalt data refreshed on A after B logs in later")
check(tailor.env.ProfCDDB == dbA, "")

-- unlink from B
bobalt.env.SlashCmdList.PROFCD("")
bobalt.buttons["Unlink"]()
check(bobalt.popups[1] and bobalt.popups[1].which == "unlink", "Unlink asks first")
bobalt.answer()
advance(10)
check(count(dbA.chars) == 2 and count(dbB.chars) == 2, "unlink removes the other account on both sides")
check(next(dbA.peers) == nil and next(dbB.peers) == nil, "no peers left")
tailor.logout(); bobalt.logout(); advance(5)

-- Salt Shaker persistence tests
local dbS = {}
local lw = newClient("Tanner", "Player-5000-0000CCCC", {})
lw.shakerBags = 1
lw.login(dbS); advance(10)
check(dbS.chars["Player-5000-0000CCCC"].cds.saltshaker == 0, "Salt Shaker starts Ready when in bags")

-- Use Salt Shaker (triggers BAG_UPDATE_COOLDOWN only); in a fight the scan waits for its end
lw.env.InCombatLockdown = function() return lw.inCombat end
lw.inCombat = true
lw.shakerReadyAt = lw.env.GetTime() + 255600
lw.fire("BAG_UPDATE_COOLDOWN"); advance(2)
check(dbS.chars["Player-5000-0000CCCC"].cds.saltshaker == 0, "no scan on cooldown events in combat")
lw.inCombat = false
lw.fire("PLAYER_REGEN_ENABLED"); advance(2)
local savedCD = dbS.chars["Player-5000-0000CCCC"].cds.saltshaker
check(savedCD and savedCD > lw.env.time() + 250000, "BAG_UPDATE_COOLDOWN records 71h Salt Shaker cooldown")

-- Deposit Salt Shaker into bank, close bank (client GetItemCount(15846, true) now returns 0!), and log out
lw.clientBankOpen = true
lw.fire("BANKFRAME_OPENED"); advance(0.5)
lw.shakerBags, lw.shakerBank = 0, 1
lw.fire("PLAYERBANKSLOTS_CHANGED"); advance(0.5)
lw.clientBankOpen = false
lw.fire("BANKFRAME_CLOSED")
lw.fire("BAG_UPDATE_DELAYED"); advance(2)
lw.logout(); advance(100)
check(dbS.chars["Player-5000-0000CCCC"].cds.saltshaker == savedCD, "Salt Shaker CD survives closing bank and logging out")

-- Relog without opening bank (early BAG_UPDATE_DELAYED fires at 0.2s before 5s login timer)
lw = newClient("Tanner", "Player-5000-0000CCCC", {})
lw.shakerBags, lw.shakerBank, lw.clientBankOpen = 0, 1, false
lw.login(dbS)
advance(0.2); lw.fire("BAG_UPDATE_DELAYED")
advance(10)
check(dbS.chars["Player-5000-0000CCCC"].cds.saltshaker == savedCD, "Salt Shaker CD persists across relog with unopened bank")
lw.logout(); advance(100)

-- Relog with Salt Shaker in bags, even if client reports 0,0,0 (uncached) or 0,0,1 after relog
lw = newClient("Tanner", "Player-5000-0000CCCC", {})
lw.shakerBags, lw.shakerReadyAt, lw.shakerEnable = 1, nil, 1
lw.login(dbS)
advance(0.2); lw.fire("BAG_UPDATE_DELAYED")
advance(10)
check(dbS.chars["Player-5000-0000CCCC"].cds.saltshaker == savedCD, "Salt Shaker CD persists if client reports 0 while timer unexpired")

-- Mail shared Salt Shaker to an alt and open bank (0 in bags, 0 in bank) while CD is still running
lw.shakerBags, lw.shakerBank, lw.clientBankOpen = 0, 0, true
lw.fire("BANKFRAME_OPENED"); advance(1)
lw.clientBankOpen = false; lw.fire("BANKFRAME_CLOSED")
lw.logout(); advance(10)
check(dbS.chars["Player-5000-0000CCCC"].cds.saltshaker == savedCD, "Salt Shaker CD persists after mailing shaker to an alt")

-- Advance past cooldown expiration while Salt Shaker is back in the unopened bank: login announces Ready
lw = newClient("Tanner", "Player-5000-0000CCCC", {})
lw.shakerBags, lw.shakerBank, lw.clientBankOpen = 0, 1, false
dbS.chars["Player-5000-0000CCCC"].known.salt = true
advance(260000)
lw.login(dbS); advance(10)
local readySaid = false
for _, line in ipairs(lw.chat) do
	if line:find("Salt Shaker is ready") then readySaid = true end
end
check(readySaid, "login ready notice fires when banked Salt Shaker cooldown finishes offline")
check(dbS.chars["Player-5000-0000CCCC"].cds.saltshaker ~= nil, "banked Salt Shaker entry stays tracked when ready")
lw.logout()

-- Ready notice: one timer to the next ready time, no polling
local spellsN = { [11480] = 1000 + clock + 600, [11479] = 1000 + clock + 7200 }
local notee = newClient("Notee", "Player-5000-0000DDDD", spellsN)
notee.login({}); advance(10)
local function noticeSaid(what)
	for _, line in ipairs(notee.chat) do if line:find(what, 1, true) then return true end end
	return false
end
check(notee.timersMade == 1, "one timer to the next ready time (" .. tostring(notee.timersMade) .. ")")
advance(580)
check(not noticeSaid("Truesilver is ready"), "no notice before the cooldown is over")
advance(15)
check(noticeSaid("Truesilver is ready"), "notice when the cooldown is over, without any game event")
check(notee.timersMade == 2, "then one timer to the next cooldown")
notee.fire("SPELL_UPDATE_COOLDOWN"); advance(2)
check(notee.timersMade == 2, "a scan with the same next time keeps the timer")
notee.env.ProfCDDB.notify = false
notee.fire("SPELL_UPDATE_COOLDOWN"); advance(2)
advance(7200)
check(not noticeSaid("Gold is ready"), "no notice with the chat notice off")
notee.logout()

-- the texts the Shopping table shows in section sec, in the order they were made
local function shown(sec)
	local out = {}
	for _, o in ipairs(allObjs) do
		local p, ok = o, rawget(o, "text") ~= nil
		while p and p ~= sec do
			if rawget(p, "hidden") then ok = false end
			p = rawget(p, "parent")
		end
		if ok and p == sec then out[#out + 1] = o.text end
	end
	return table.concat(out, ";")
end

-- Shopping list: missing mats for one craft, prices from VendorFloor, else Auctionator, profit after the cut
local shopper = newClient("Shopper", "Player-5000-0000EEEE", { [17187] = 0, [18560] = 0 })
shopper.counts = { [12363] = 0, [14256] = 1 } -- no Arcane Crystal, one of two Felcloth
shopper.env.VendorFloorDB = { prices = {
	["12363:0:0:0"] = { [20000] = 1000, [20001] = 1200, [20002] = 1100 }, -- median 1100
	["12359:0:0:0"] = { [20000] = 300 },
	["12360:0:0:0"] = "broken", -- any other layout: no price from VendorFloor
} }
shopper.env.Auctionator = { API = { v1 = { GetAuctionPriceByItemID = function(caller, id)
	assert(caller == "ProfCD", "caller id")
	if id == 12360 then return 50000 end
	if id == 14256 then error("Auctionator failed") end
end } } }
shopper.login({}); advance(10)
shopper.env.SlashCmdList.PROFCD("")
local shop = shopper.sections.shopping
check(shop and shown(shop) == "", "the shopping list stays empty while its section is closed")
shop.open, shopper.winShown = true, true
shopper.refresh()
local txt = shown(shop)
-- a row reads: name, cost, sells, profit
check(txt:find("Arcanite;1100c;50000c;46100c |T", 1, true) ~= nil, "cost at VendorFloor's median, sale and profit after the 5% cut from Auctionator")
check(txt:find("Mooncloth;|cff8d97a5no price|r;|cff8d97a5no price|r;|cff8d97a5no price|r", 1, true) ~= nil, "a failing price source shows no price, and no profit")
check(txt:find("Total to buy|r  1100c  |cff8d97a51 without a price|r", 1, true) ~= nil, "total and the count without a price")
check(shop.h == 193, "the section grows with its rows (" .. tostring(shop.h) .. ")")
shopper.counts = { [12363] = 2, [14256] = 4 }
shopper.fire("BAG_UPDATE_DELAYED"); advance(2)
check(shown(shop):find("Nothing to buy", 1, true) ~= nil, "nothing to buy once the mats are there")
shopper.logout()

-- VendorFloor's API (VendorFloorAPI, mocked) leads over VendorFloorDB; its PricesUpdated fills the shown list again
local vfShop = newClient("Vfshop", "Player-5000-0000EEEF", { [17187] = 0 })
vfShop.counts = { [12363] = 0 }
local vfCbs, vfPrice = {}, { [12363] = 900 }
vfShop.env.VendorFloorDB = { prices = { ["12363:0:0:0"] = { [20000] = 1100 } } }
vfShop.env.VendorFloorAPI = { version = 1,
	GetPrice = function(id) local p = vfPrice[id]; if p then return p - 100, p, "scan", 10 end end,
	RegisterCallback = function(owner, event, fn) vfCbs[event] = { owner, fn } end }
vfShop.login({}); advance(10)
check(vfCbs.PricesUpdated ~= nil, "registered for VendorFloor's PricesUpdated at login")
vfShop.env.SlashCmdList.PROFCD("")
local vs = vfShop.sections.shopping
vs.open, vfShop.winShown = true, true
vfShop.refresh()
check(shown(vs):find("Arcanite;900c;", 1, true) ~= nil, "Arcane Crystal at the usual price of VendorFloor's API")
vfPrice[12363] = 1500
vfCbs.PricesUpdated[2]()
check(shown(vs):find("Arcanite;1500c;", 1, true) ~= nil, "PricesUpdated fills the shown list again")
vfPrice[12363] = nil
vfCbs.PricesUpdated[2]()
check(shown(vs):find("Arcanite;1100c;", 1, true) ~= nil, "no API price: VendorFloorDB as before")
vfShop.env.VendorFloorAPI.version = 0
vfPrice[12363] = 1500
vfCbs.PricesUpdated[2]()
check(shown(vs):find("Arcanite;1100c;", 1, true) ~= nil, "an API older than version 1 is not used")
vfShop.logout()

-- Ready alert: a toast for every character of this account, one list at login, once per ready time
local function toastHas(cl, i, what)
	local t = cl.toasts[i]
	return t and table.concat(t.lines, "\n"):find(what, 1, true) ~= nil
end
local dbR = {}
local spellsR = { [11480] = 1000 + clock + 600, [11479] = 1000 + clock + 7200 }
local main = newClient("Mainy", "Player-5000-0000FFF1", spellsR)
main.login(dbR); advance(10)
check(main.anchor and main.anchor.addon == "ProfCD" and main.anchor.key == "toastPos", "the toast anchor is registered with its saved position")
check(#main.toasts == 0, "no toast at login with nothing ready")
check(dbR.alert == true and dbR.alertSound == "kit:READY_CHECK", "alert on with the Ready check sound at first")
advance(600)
check(#main.toasts == 1 and toastHas(main, 1, "Mainy: Transmute: Truesilver"), "a toast when the cooldown is over, without any game event")
check(main.toasts[1].title == "Cooldown ready" and main.toasts[1].key == nil, "single toast title")
check(main.sounds[#main.sounds] == "kit:READY_CHECK", "with the chosen sound")
main.fire("SPELL_UPDATE_COOLDOWN"); advance(2)
check(#main.toasts == 1, "the scan after it does not repeat the toast")
-- Gold switched off per craft: no toast for it
dbR.alertOff.tm11479 = true
main.logout()
-- an alt with Mooncloth plays, logs out; its cooldown runs out while Mainy plays
local spellsA = { [18560] = 1000 + clock + 3000 }
local alt = newClient("Alty", "Player-5000-0000FFF2", spellsA)
alt.login(dbR); advance(10); alt.logout()
main = newClient("Mainy", "Player-5000-0000FFF1", spellsR)
main.login(dbR); advance(10)
check(#main.toasts == 0, "nothing new at login")
advance(3000)
check(#main.toasts == 1 and toastHas(main, 1, "Alty") and toastHas(main, 1, "Mooncloth"), "a toast for the alt's cooldown while Mainy plays")
advance(4200)
check(#main.toasts == 1, "no toast for a craft switched off")
main.logout()
-- offline: both run out (Gold back on); at login one toast lists them
dbR.alertOff.tm11479 = nil
alt = newClient("Alty", "Player-5000-0000FFF2", { [18560] = 1000 + clock + 100 })
alt.login(dbR); advance(10); alt.logout()
main = newClient("Mainy", "Player-5000-0000FFF1", { [11480] = 1000 + clock + 100 })
main.login(dbR); advance(10); main.logout()
advance(500)
local third = newClient("Thirdy", "Player-5000-0000FFF3", {})
third.login(dbR); advance(10)
check(#third.toasts == 1 and third.toasts[1].title == "Ready while you were away" and third.toasts[1].key == "away",
	"one toast at login for what became ready while away")
check(toastHas(third, 1, "Alty") and toastHas(third, 1, "Mooncloth") and toastHas(third, 1, "Mainy") and toastHas(third, 1, "Truesilver"),
	"it lists both characters")
check(#third.toasts[1].lines == 2, "and nothing else (" .. table.concat(third.toasts[1].lines, "; ") .. ")")
check(#third.sounds == 1, "with one sound")
third.logout()
third = newClient("Thirdy", "Player-5000-0000FFF3", {})
third.login(dbR); advance(10)
check(#third.toasts == 0, "not again at the next login")
third.logout()
-- alert off: nothing, and no backlog when it is switched on again
alt = newClient("Alty", "Player-5000-0000FFF2", { [18560] = 1000 + clock + 100 })
alt.login(dbR); advance(10); alt.logout()
dbR.alert = false
advance(500)
third = newClient("Thirdy", "Player-5000-0000FFF3", {})
third.login(dbR); advance(10)
check(#third.toasts == 0, "no toast with the alert off")
dbR.alert = true
third.logout(); third = newClient("Thirdy", "Player-5000-0000FFF3", {})
third.login(dbR); advance(10)
check(#third.toasts == 0, "no backlog after switching it on again")
third.logout()
-- own cooldown over while offline: listed at this character's own login, before the scan resets it
main = newClient("Mainy", "Player-5000-0000FFF1", { [11480] = 1000 + clock + 100 })
main.login(dbR); advance(10); main.logout()
advance(500)
main = newClient("Mainy", "Player-5000-0000FFF1", { [11480] = 0 })
main.login(dbR); advance(10)
check(#main.toasts == 1 and main.toasts[1].key == "away" and toastHas(main, 1, "Mainy: Transmute: Truesilver"),
	"own cooldown ready while away in the login toast")
check(dbR.chars["Player-5000-0000FFF1"].cds.tm11480 == 0, "and then shown as ready")
main.logout()

-- A German client: the game's names by id, English until an item is loaded
do
	local loaded = {}
	local ger = { [14342] = "Mondstoff", [15409] = "Verfeinertes Tiefsteinsalz", [15846] = "Salzstreuer" }
	rawset(_G, "GetLocale", function() return "de" .. "DE" end)
	local db = {}
	local d = newClient("Gerti", "Player-5000-0000DDDD", { [11480] = 1000 + clock + 100 })
	d.env.C_Item.GetItemNameByID = function(id) return loaded[id] and ger[id] end
	d.env.C_Item.RequestLoadItemDataByID = function() end
	d.env.C_Spell.GetSpellName = function(id) if id == 11480 then return "Transmutieren: Mithril in Echtsilber" end end
	d.login(db); advance(10)
	advance(200)
	check(toastHas(d, 1, "Transmutieren: Mithril in Echtsilber"), "transmute named by its spell")
	loaded[14342] = true
	d.fire("GET_ITEM_INFO_RECEIVED", 14342, true)
	d.env.SlashCmdList.PROFCD("")
	d.logout()
	rawset(_G, "GetLocale", nil)
end
print("all passed")
