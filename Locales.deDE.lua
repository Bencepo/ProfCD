-- ProfCD: German localization (deDE).
-- Copyright (c) 2026 Bencepo. All rights reserved. See LICENSE.
-- Load after Locales.lua, before the other files. Missing texts stay English.
local _, ns = ...
if not ns or type(ns.L) ~= "table" or GetLocale() ~= "deDE" then return end

local de = {
	-- item and spell names come from the game
	["item %d"] = "Gegenstand %d",
	-- times and mats
	["|cff60ff60Ready|r"] = "|cff60ff60Bereit|r",
	["%dd %dh"] = "%dT %dh",
	["%dh %02dm"] = "%dh %02dm",
	["%dm"] = "%dm",
	["|cffff6060Missing: %s|r"] = "|cffff6060Fehlt: %s|r",
	["|cffffd24dMats in bank|r"] = "|cffffd24dMaterial auf der Bank|r",
	["|cff60ff60Mats in bags|r"] = "|cff60ff60Material in Taschen|r",
	-- ready alert and chat
	["Ready while you were away"] = "Während du weg warst bereit",
	["Cooldowns ready"] = "Abklingzeiten bereit",
	["Cooldown ready"] = "Abklingzeit bereit",
	["Ready alert (test)"] = "Bereit-Alarm (Test)",
	["%s is ready."] = "%s ist bereit.",
	["%s are ready."] = "%s sind bereit.",
	["unlinked the other account."] = "Verknüpfung mit dem anderen Account gelöst.",
	["that is this character. Enter a character of your other account."] = "Das ist dieser Charakter. Gib einen Charakter deines anderen Accounts ein.",
	["asked %s to link. Accept it on the other account."] = "%s um Verknüpfung gebeten. Nimm sie auf dem anderen Account an.",
	["linked with %s."] = "Mit %s verknüpft.",
	["%s unlinked the other account."] = "%s hat die Verknüpfung mit dem anderen Account gelöst.",
	["forgot %s."] = "%s vergessen.",
	["no other character named %s."] = "Kein anderer Charakter namens %s.",
	["no free account macro slot. Type /pcd to open the window."] = "Kein freier Makroplatz für den Account. Tippe /pcd, um das Fenster zu öffnen.",
	["created the macro \"%s\" (/macro, general tab). Put it on a bar: one click opens the window, the next closes it."] = "Makro „%s“ erstellt (/macro, Reiter Allgemein). Leg es auf eine Leiste: Ein Klick öffnet das Fenster, der nächste schließt es.",
	-- questions
	["%s asks to link ProfCD with this account. While both accounts are played, each sees the cooldowns and mats of the other. Only accept for your own other account."] = "%s möchte ProfCD mit diesem Account verknüpfen. Solange beide gespielt werden, sieht jeder die Abklingzeiten und das Material des anderen. Nimm nur an, wenn es dein eigener Account ist.",
	["Link with your other account: name of the character played there (on this realm, same faction)."] = "Mit deinem anderen Account verknüpfen: Name des dort gespielten Charakters (gleicher Realm, gleiche Fraktion).",
	["Forget %s? Its cooldowns and mats leave ProfCD until it logs in again."] = "%s vergessen? Abklingzeiten und Material verschwinden aus ProfCD, bis sich der Charakter wieder einloggt.",
	["Unlink the other account? Its characters leave ProfCD on both accounts."] = "Verknüpfung lösen? Die Charaktere des anderen Accounts verschwinden auf beiden Accounts aus ProfCD.",
	-- minimap tooltip
	["No profession cooldowns known yet."] = "Noch keine Berufs-Abklingzeiten bekannt.",
	["|cffffffffClick:|r mats and details"] = "|cffffffffKlick:|r Material und Details",
	["|cffffffffDrag:|r move this button"] = "|cffffffffZiehen:|r Button verschieben",
	-- window
	["profession cooldowns"] = "Berufs-Abklingzeiten",
	["Forget this character"] = "Charakter vergessen",
	["Removes its cooldowns and mats from ProfCD, e.g. a deleted or renamed character. It comes back when it logs in."] = "Entfernt Abklingzeiten und Material aus ProfCD, z. B. bei gelöschtem oder umbenanntem Charakter. Er kommt beim Einloggen zurück.",
	["this character"] = "dieser Charakter",
	["as of %s"] = "Stand %s",
	["%s, other account"] = "%s, anderer Account",
	["|cff8d97a5No profession cooldowns known yet. Log in once with each crafter.|r"] = "|cff8d97a5Noch keine Berufs-Abklingzeiten. Logge jeden Handwerker einmal ein.|r",
	["Cooldowns"] = "Abklingzeiten",
	["Shopping"] = "Einkauf",
	["Linked account"] = "Verknüpfung",
	["Look"] = "Aussehen",
	["List"] = "Liste",
	["Alerts"] = "Alarme",
	["Show other characters"] = "Andere Charaktere zeigen",
	["Cooldowns and mats of your other characters, as of their last login."] = "Abklingzeiten und Material deiner anderen Charaktere, Stand des letzten Logins.",
	-- shopping list
	["Shopping list"] = "Einkaufsliste",
	["RECIPE"] = "REZEPT",
	["TO BUY"] = "EINKAUFEN",
	["BUY COST"] = "KOSTEN",
	["SELLS FOR"] = "ERLÖS",
	["PROFIT"] = "GEWINN",
	["no price"] = "kein Preis",
	["+ no price"] = "+ ohne Preis",
	["Nothing to buy: every known craft has its mats in the bags or the bank."] = "Nichts zu kaufen: Für jedes bekannte Rezept liegt das Material in den Taschen oder auf der Bank.",
	["Mats for one craft each. Profit: sale after the 5% cut minus all mats."] = "Material für je eine Herstellung. Gewinn: Erlös nach 5% AH-Gebühr minus alles Material.",
	["Total to buy"] = "Einkauf gesamt",
	["%d without a price"] = "%d ohne Preis",
	-- alerts
	["Chat notice"] = "Chatmeldung",
	["Chat notice when ready"] = "Chatmeldung, wenn bereit",
	["A line in the chat when a cooldown of this character is ready."] = "Eine Zeile im Chat, wenn eine Abklingzeit dieses Charakters bereit ist.",
	["Ready alert"] = "Bereit-Alarm",
	["A message on screen, with a sound, when a cooldown of a character of this account is ready. At login one message lists what became ready while you were away. Move it in Edit Mode."] = "Eine Meldung mit Ton, wenn eine Abklingzeit eines Charakters dieses Accounts bereit ist. Beim Einloggen nennt eine Meldung, was inzwischen bereit wurde. Verschieben im Bearbeitungsmodus.",
	["Sound"] = "Ton",
	["Played with the ready alert."] = "Wird mit dem Bereit-Alarm gespielt.",
	["Test"] = "Test",
	["Shows a sample alert with its sound."] = "Zeigt einen Beispielalarm mit Ton.",
	["Alert for:"] = "Alarm für:",
	-- linked account
	["Play two accounts at once? Link them to see both in ProfCD."] = "Zwei Accounts gleichzeitig? Verknüpfe sie, um beide in ProfCD zu sehen.",
	["Linked, online: |cff60ff60%s|r"] = "Verknüpft, online: |cff60ff60%s|r",
	["Linked (%d characters), other account not online"] = "Verknüpft (%d Charaktere), anderer Account offline",
	["Link other account"] = "Account verknüpfen",
	["Play two accounts at the same time? Link them once and each sees the cooldowns and mats of the other's characters while both are online. Target a character of the other account first to fill in its name."] = "Spielst du zwei Accounts gleichzeitig? Einmal verknüpft, sieht jeder die Abklingzeiten und das Material der anderen Charaktere, solange beide online sind. Nimm vorher einen Charakter des anderen Accounts ins Ziel, dann steht sein Name schon da.",
	["Unlink"] = "Trennen",
	["Removes the link and the characters of the other account, on both accounts."] = "Entfernt die Verknüpfung und die Charaktere des anderen Accounts, auf beiden Accounts.",
	-- look
	["Window"] = "Fenster",
	["Style"] = "Stil",
	["Colours of ProfCD's window. Applies after reloading the interface."] = "Farben des ProfCD-Fensters. Gilt nach dem Neuladen der Oberfläche.",
	["A new style applies after reloading the interface (/reload)."] = "Ein neuer Stil gilt nach dem Neuladen der Oberfläche (/reload).",
	["General"] = "Allgemein",
	["Minimap button"] = "Minikarten-Button",
	["Show the ProfCD button at the minimap. Turned off, a macro \"ProfCD\" is made for you: one click opens this window, the next closes it. /pcd works too."] = "Zeigt den ProfCD-Button an der Minikarte. Ausgeschaltet bekommst du ein Makro „ProfCD“: Ein Klick öffnet dieses Fenster, der nächste schließt es. /pcd geht auch.",
}

for key, value in pairs(de) do ns.L[key] = value end
