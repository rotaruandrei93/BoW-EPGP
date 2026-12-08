-- Attendance, my loot, recent wins, raid-night summary, standby, alt linking
-- and the wishlist.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local H, I, UI = sepgp_historyMod, sepgp_insights, sepgp_ui
local DAY = 86400

local function click(b, mouse)
  this, arg1 = b, mouse or "LeftButton"
  b.__scripts.OnClick()
end
local function type_(box, t)
  box:SetText(t)
  this = box
  if box.__scripts.OnTextChanged then box.__scripts.OnTextChanged() end
end

local SIX = { "Officer", "Alice", "Bob", "Carl", "Dana", "Eve" }
local function guild()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{50:20}" },
          { "Dana", 3, "{50:20}" }, { "Eve", 3, "{50:20}" }, { "Finn", 3, "{50:20}" }, { "Bobalt", 4, "" } })
  sepgp_history, sepgp_standby, sepgp_standby_raid_ep, sepgp_wishlist = nil, nil, nil, nil
  wow.advance(5)
  wow.reset()
end
local function raidOf(names)
  local r = {}
  for _, n in ipairs(names) do table.insert(r, { n, 60, 1 }) end
  raid(r)
end
-- an entry as if recorded `daysAgo` days ago at 21:00
local n = 0
local function put(daysAgo, kind, reason, names, delta, item, spec)
  n = n + 1
  local rows = {}
  for _, nm in ipairs(names) do table.insert(rows, { nm, delta or 5 }) end
  local t = wow.time - daysAgo * DAY
  H:insert({ id = "t" .. n, t = t, by = "Officer", kind = kind, reason = reason, item = item, spec = spec, rows = rows })
end

test("attendance counts raid nights with raid EP, shown on Standings", function()
  guild()
  put(3, "EP", "On time: MC", SIX)
  put(3, "EP", "Boss kill: Rag", SIX)           -- same night, counted once
  put(2, "EP", "On time: BWL", { "Officer", "Alice", "Bob", "Carl", "Dana" })
  put(1, "EP", "Manual", { "Eve" })             -- one player: not a raid night
  local att, nights = I:Attendance()
  eq(nights, 2, "two raid nights")
  eq(att.Alice, 2) eq(att.Eve, 1) eq(att.Finn, nil)
  UI:Open("standings")
  local found
  for _, it in ipairs(UI.pages.standings.list.data) do
    if it.name == "Eve" then found = it.cells[6] end
  end
  ok(found and string.find(found, "1/2"), "Eve shows 1/2: " .. tostring(found))
end)

test("Loot only filter: a player's items and what they paid", function()
  guild()
  put(1, "EP", "On time: MC", SIX)
  put(1, "GP", nil, { "Bob" }, 50, SWORD, "MS")
  put(1, "GP", "Manual", { "Bob" }, 5)
  UI:OpenLog("Bob", "LOOT")
  local data = UI.pages.log.list.data
  eq(table.getn(data), 1, "only the item")
  ok(string.find(data[1].cells[4], "Thunderfury"), "the item")
  local items = {}
  for _, it in ipairs(UI:MenuItems()) do if it.text then items[it.text] = true end end
  ok(items["Wishlist"] and items["Raid night"], "officer menu has Raid night and Wishlist")
end)

test("recent wins show in the bid list and the award box", function()
  guild()
  put(0.1, "GP", nil, { "Bob" }, 50, SWORD, "MS")
  put(3, "GP", nil, { "Bob" }, 50, SWORD, "MS")   -- days ago: not tonight
  eq(I:RecentWins("Bob"), 1)
  raidOf(SIX)
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp:ShowBidPopup("[Ashkandi]", "[Ashkandi]", "50", "Officer")
  sepgp.bid_item = { link = "item:19364:0:0:0", linkFull = "[Ashkandi]", name = "[Ashkandi]", price = 50, off_price = 12, copies = 1 }
  bids({ { "Bob", "Warrior", 100, 20, 5 }, { "Alice", "Mage", 100, 50, 2 } })
  sepgp:UpdateBidPopupList()
  local f = sepgp:CreateBidPopup()
  ok(string.find(f.listRows[2].pr:GetText(), "won 1"), "Bob: won 1")
  ok(not string.find(f.listRows[3].pr:GetText(), "won"), "Alice: nothing")
  sepgp:OnBidCountdownEnd()
  local all = {}
  for i = 1, 10 do if f.awardSection.rows[i]:IsShown() then table.insert(all, f.awardSection.rows[i]:GetText()) end end
  ok(string.find(table.concat(all, "\n"), "Bob has won 1 item tonight"), table.concat(all, "\n"))
  sepgp:SkipPendingLoot()
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

test("raid night summary: EP, loot, and who missed on-time EP", function()
  guild()
  put(0.1, "EP", "On time: MC", { "Officer", "Alice", "Bob", "Carl", "Dana" })
  put(0.09, "EP", "Boss kill: Lucifron", SIX, 2)
  put(0.08, "GP", nil, { "Bob" }, 50, SWORD, "MS")
  UI:Open("raidnight")
  local t = UI.pages.raidnight.box:GetText()
  ok(string.find(t, "EP awards %(2%), up to 7 EP per raider"), t)
  ok(string.find(t, "%+5 EP  On time: MC %(5 raiders%)"), "on-time line")
  ok(string.find(t, "Bob  %[Thunderfury%]  MS  50 GP"), "loot line, plain item name")
  ok(string.find(t, "Missed on%-time EP %(1%): Eve"), "Eve missed on-time")
end)

test("standby gets raid EP; Give EP to standby; can be turned off", function()
  guild()
  raidOf({ "Officer", "Alice", "Bob" })
  UI:Open("points")
  local p = UI.pages.points
  type_(p.sbName, "finn")
  click(p.sbAdd)
  eq(table.concat(sepgp_standbyMod:Names(), ","), "Finn")
  type_(p.sbName, "Nobody")
  click(p.sbAdd)
  eq(table.getn(sepgp_standbyMod:Names()), 1, "unknown name refused")
  type_(p.amount, "5")
  ok(string.find(p.award.label:GetText(), "+ 1 standby"), p.award.label:GetText())
  click(p.award)
  eq(note("Finn"), "{55:20}", "standby got the raid EP")
  ok(wow.said("Standby also gets 5 EP: Finn"), "announced")
  click(p.sbGive)
  eq(note("Finn"), "{60:20}", "standby-only EP")
  p.sbInclude:SetChecked(nil)   -- the client toggles it before OnClick
  click(p.sbInclude)
  click(p.award)
  eq(note("Finn"), "{60:20}", "not included when off")
  eq(note("Alice"), "{110:50}")
end)

test("alts: link writes {Main}, refuses alt-of-alt, unlink removes it", function()
  guild()
  local f = UI:OpenAlts()
  type_(f.alt, "bobalt") type_(f.main, "Bob")
  click(f.link)
  eq(note("Bobalt"), "{Bob}")
  eq(f.list.data[1].alt, "Bobalt", "listed")
  ok(not sepgp:linkAlt("Carl", "Bobalt"), "can't link to an alt")
  eq(note("Carl"), "{50:20}", "unchanged")
  ok(sepgp:linkAlt("Bobalt", "Alice"), "relink")
  eq(note("Bobalt"), "{Alice}", "old main tag replaced")
  click(f.list.rows[1].unlink)
  eq(note("Bobalt"), "")
  sepgp:linkAlt("Dana", "Bob")
  eq(note("Dana"), "{50:20}{Bob}", "EP:GP kept")
end)

test("wishlist: search, add, the bid window and the master looter see it", function()
  guild()
  raidOf(SIX)
  UI:Open("wishlist")
  local p = UI.pages.wishlist
  type_(p.find, "manahide")
  eq(p.found.data[1].id, 55092, "found by name")
  click(p.found.rows[1])
  ok(sepgp_wishMod:Has(55092), "added")
  eq(table.getn(p.mine.data), 1, "on my list")
  -- a bid opens on it: my window says so and tells the raid
  wow.addon = {}
  sepgp:ShowBidPopup("|cffa335ee|Hitem:55092:0:0:0|h[Manahide Slippers]|h|r", "[Manahide Slippers]", "30", "Lootmaster")
  local f = sepgp:CreateBidPopup()
  ok(string.find(f.itemSub:GetText(), "on your wishlist"), "bid window says so")
  local told = 0
  for _, m in ipairs(wow.addon) do if m[2] == "BID;WANT;55092" then told = told + 1 end end
  eq(told, 1, "raid told once")
  sepgp:ShowBidPopup("|cffa335ee|Hitem:55092:0:0:0|h[Manahide Slippers]|h|r", "[Manahide Slippers]", "30", "Lootmaster")
  told = 0
  for _, m in ipairs(wow.addon) do if m[2] == "BID;WANT;55092" then told = told + 1 end end
  eq(told, 1, "not again for a re-send")
  -- another raider wants it too
  addonMsg("BID;WANT;55092", "Alice", "RAID")
  addonMsg("BID;WANT;12345", "Bob", "RAID")
  ok(sepgp.bid_wants.Alice and not sepgp.bid_wants.Bob, "only the item up for bids counts")
  bids({ { "Alice", "Mage", 100, 50, 2 } })
  sepgp:UpdateBidPopupList()
  ok(string.find(f.listRows[2].tag:GetText(), "wishlist"), "marked in the bid list")
  -- remove from the list again
  click(p.mine.rows[1])
  ok(not sepgp_wishMod:Has(55092), "removed")
  sepgp_wishMod:Command("|cffa335ee|Hitem:55092:0:0:0|h[Manahide Slippers]|h|r")
  ok(sepgp_wishMod:Has(55092), "/bowepgp want adds")
end)

test("alts outside the guild: listed in the main's note or the banker's", function()
  guild()
  wow.member("Bank", 4, "{100:20}{X:Grimtooth}")
  sepgp.external_mains = nil
  -- an external main's alt: on the banker
  ok(sepgp:linkAlt("grimalt", "Grimtooth"), "linked")
  eq(note("Bank"), "{100:20}{X:Grimtooth,Grimalt}")
  eq(sepgp:resolveExternalMain("Grimalt"), "Bank", "EPGP on the banker")
  eq(sepgp:resolveExternalMain("Grimtooth"), "Bank", "the main still resolves")
  -- a guild main's alt in another guild: on the main's note
  ok(sepgp:linkAlt("Outalt", "Bob"))
  eq(note("Bob"), "{100:20}{A:Outalt}")
  eq(sepgp:resolveExternalMain("Outalt"), "Bob")
  local f = UI:OpenAlts()
  local seen = {}
  for _, d in ipairs(f.list.data) do seen[d.alt] = d.cells[1] end
  ok(seen.Grimalt and string.find(seen.Grimalt, "other guild"), "listed")
  ok(seen.Outalt, "listed")
  -- one row per main in the standings
  local rows = 0
  for _, m in ipairs(sepgp:buildRosterTable()) do if m.name == "Grimtooth" or m.name == "Grimalt" then rows = rows + 1 end end
  eq(rows, 1, "Grimtooth once, no Grimalt row")
  -- an alt in the guild can't have an outside main
  ok(not sepgp:linkAlt("Carl", "Grimtooth"), "refused")
  eq(note("Carl"), "{50:20}")
  -- unlink
  ok(sepgp:unlinkAlt("Grimalt"))
  eq(note("Bank"), "{100:20}{X:Grimtooth}")
  eq(sepgp:resolveExternalMain("Grimalt"), nil)
  ok(sepgp:unlinkAlt("Outalt"))
  eq(note("Bob"), "{100:20}")
end)

test("dropdowns: open, pick, click again to close", function()
  guild()
  UI:Open("softres")
  local p = UI.pages.softres
  click(p.mode)
  local m = BoWEPGPMenu
  ok(m and m:IsShown(), "menu open")
  eq(m.rows[1].label:GetText(), "Auto (soft-reserve in ZG, AQ20, Lower Kara)")
  click(p.mode)
  ok(not m:IsShown(), "closed by clicking the dropdown again")
  click(p.mode)
  click(m.rows[3])
  eq(sepgp_lootmode, "sr", "picked")
  ok(not m:IsShown(), "closed after picking")
  sepgp_lootmode = nil
  -- right-click on a player in Standings
  UI:Open("standings")
  local row = UI.pages.standings.list.rows[1]
  click(row, "RightButton")
  ok(m:IsShown() and m.rows[1].isTitle, "player menu")
  BoWEPGPMenuCatcher.__scripts.OnClick()
  ok(not m:IsShown(), "a click elsewhere closes it")
  -- hovering a tab doesn't leave it lit
  local tab = UI.tabButtons.points
  this = tab tab.__scripts.OnEnter() tab.__scripts.OnLeave()
  eq(tab.bgColor[1], 0.08, "back to the unselected colour")
end)

runTests()
