-- Item prices and priority notes, change main, loot report, inactive
-- players, standby attendance, backup as text, wishlists for tonight's raid,
-- the boss log and the PR-after-win line in the bid window.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local UI, I, H, T, IT, W = sepgp_ui, sepgp_insights, sepgp_historyMod, sepgp_toolsMod, sepgp_itemInfo, sepgp_wishMod
local DAY = 86400
local BASE = sepgp.VARS.basegp
local CHOKER = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"

local function click(b, mouse)
  this, arg1 = b, mouse or "LeftButton"
  b.__scripts.OnClick()
end
local function sent(pattern)
  for _, a in ipairs(wow.addon) do if a[1] == sepgp.VARS.prefix and string.find(a[2] or "", pattern) then return a[2] end end
end
local function guild()
  setup({ { "Alice", 1, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{50:20}" },
          { "Dana", 3, "{50:20}" }, { "Eve", 3, "{8:20}" }, { "Bobalt", 4, "{Bob}" } })
  sepgp_history, sepgp_standby, sepgp_item_info, sepgp_bosslog, sepgp_wishlist = nil, nil, nil, nil, nil
  sepgp_backups = nil
  W.raid = {}
  wow.combat, wow.dead = {}, {}
end
local function raidOf(names)
  local r = {}
  for _, n in ipairs(names) do table.insert(r, { n, 60, 1 }) end
  raid(r)
end
local n = 0
local function put(daysAgo, kind, reason, rows, item)
  n = n + 1
  H:insert({ id = "m" .. n, t = wow.time - daysAgo * DAY, by = "Officer", kind = kind, reason = reason, item = item, rows = rows })
end
local function epRows(names, d)
  local r = {}
  for _, nm in ipairs(names) do table.insert(r, { nm, d or 5 }) end
  return r
end

test("item price and priority note: set, shared, used by prices and the bid window", function()
  guild()
  local list = sepgp_prices:GetPrice(18814, "T3")
  ok(list and list > 0, "has a list price")
  ok(IT:Set(CHOKER, 77, "Prio: healers; not for hunters|r"), "set")
  eq(sepgp_prices:GetPrice(18814, "T3"), 77, "officers' price wins")
  eq(sepgp_prices:GetPrice(CHOKER, "T1"), 77)
  eq(sepgp_prices:ListPrice(18814, "T3"), list, "the list price is still there")
  eq(IT:Note(18814), "Prio: healers  not for hunters r", "no ; or | in notes")
  local m = sent("^IINFO;18814;")
  ok(m and string.find(m, ";77;Officer;Prio"), tostring(m))
  -- the bid window shows the priority
  sepgp:ShowBidPopup(CHOKER, "[Choker of the Firelord]", 77, "Officer")
  ok(string.find(SepgpBidPopup.prioText:GetText(), "^Priority: Prio: healers"), SepgpBidPopup.prioText:GetText())
  sepgp:HideBidPopup()
  -- clearing goes back to the list price
  IT:Set(18814, nil, "")
  eq(sepgp_prices:GetPrice(18814, "T3"), list)
  eq(IT:Note(18814), nil)
end)

test("item info from other officers: newest wins, raiders' ignored, login catch-up", function()
  guild()
  addonMsg("IINFO;18814;1000;40;Alice;Tanks first", "Alice")
  eq(IT:Price(18814), 40) eq(IT:Note(18814), "Tanks first")
  addonMsg("IINFO;18814;900;10;Alice;older", "Alice")
  eq(IT:Price(18814), 40, "older is ignored")
  addonMsg("IINFO;18814;2000;1;Bob;bob was here", "Bob")
  eq(IT:Price(18814), 40, "Bob is not an officer")
  addonMsg("IINFO;18814;3000;-;Alice;", "Alice")
  eq(IT:Price(18814), nil, "cleared by Alice")
  -- someone logs in and asks: we (an officer) answer with what is newer
  wow.reset()
  IT:Set(16795, 12, "x")
  wow.reset()
  addonMsg("IINFOQ;0", "Carl")
  wow.advance(5)
  ok(sent("^IINFO;16795;"), "answered")
  ok(sent("^IINFO;18814;"), "the cleared one too")
end)

test("item dialog from the Wishlist tab (officers, right-click)", function()
  guild()
  UI:Open("wishlist")
  local p = UI.pages.wishlist
  p.find:SetText("Choker of the Fire")
  p:Refresh()
  local row = p.found.rows[1]
  ok(row.item and row.item.id == 18814, "found")
  click(row, "RightButton")
  local f = BoWEPGPItemFrame
  ok(f and f:IsShown(), "dialog")
  f.gp:SetText("55")
  f.prio:SetText("Healers")
  click(f.save)
  eq(IT:Price(18814), 55)
  eq(IT:Note(18814), "Healers")
  p:Refresh()
  ok(string.find(p.found.data[1].cells[1], "Healers"), "note in the list")
end)

test("change main: the new main takes the points, the old one and its alts follow", function()
  guild()
  wow.member("Bobby", 3, "")
  local plan = sepgp:changeMainPlan("bob", "bobby")
  eq(plan.ep, 100) eq(plan.gp, 20) eq(plan.alts[1], "Bobalt")
  ok(sepgp:changeMain("Bob", "Bobby"))
  eq(note("Bobby"), "{100:20}")
  eq(note("Bob"), "{0:" .. BASE .. "}{Bobby}")
  eq(note("Bobalt"), "{Bobby}", "alts moved")
  -- logged, and undo takes the points back
  local l = H:store()
  local ep, gp
  for _, e in ipairs(l) do
    if e.reason == "Main change: Bob to Bobby" then if e.kind == "EP" then ep = e else gp = e end end
  end
  ok(ep and gp, "an EP and a GP entry")
  sepgp:historyUndo(ep)
  sepgp:historyUndo(gp)
  eq(note("Bobby"), "{0:" .. BASE .. "}")
  ok(string.find(note("Bob"), "{100:20}", 1, true), note("Bob"))
  -- refusals
  ok(not sepgp:changeMainPlan("Bobalt", "Carl"), "an alt is not a main")
  local _, why = sepgp:changeMainPlan("Carl", "Dana")
  ok(string.find(why, "points of their own"), why)
  ok(not sepgp:changeMainPlan("Carl", "Nobody"), "not in the guild")
end)

test("change main from the Alts dialog", function()
  guild()
  wow.member("Danny", 3, "")
  local f = UI:OpenAlts()
  f.oldMain:SetText("Dana") f.newMain:SetText("Danny")
  f.plan()
  ok(string.find(f.planText:GetText(), "Danny gets 50 EP / 20 GP"), f.planText:GetText())
  click(f.move)
  eq(note("Danny"), "{50:20}")
end)

test("standby EP counts as attending that raid night", function()
  guild()
  put(2, "EP", "On time: MC", epRows({ "Officer", "Alice", "Bob", "Carl", "Dana" }))
  put(2, "EP", "Standby EP", epRows({ "Eve", "Finn", "Gus", "Hal", "Ivy" }))
  local att, nights = I:Attendance()
  eq(nights, 1, "standby on its own is not a raid night")
  eq(att.Eve, 1, "Eve on standby attended")
  put(5, "EP", "Standby EP", epRows({ "Eve", "Finn", "Gus", "Hal", "Ivy" }))
  att, nights = I:Attendance()
  eq(nights, 1, "a standby-only night is no raid night")
  eq(att.Eve, 1)
end)

test("loot report: items, GP, nights, dry spells", function()
  guild()
  local all = { "Officer", "Alice", "Bob", "Carl", "Dana" }
  put(20, "EP", "On time", epRows(all))
  put(13, "EP", "On time", epRows(all))
  put(6, "EP", "On time", epRows(all))
  put(40, "EP", "On time", epRows(all))   -- before the 4 weeks
  put(13, "GP", nil, { { "Alice", 50 } }, CHOKER)
  put(6, "GP", nil, { { "Alice", 30 } }, "|cffa335ee|Hitem:16795:0:0:0|h[Arcanist Crown]|h|r")
  put(6, "GP", nil, { { "Bob", 40 } }, CHOKER)
  local text = table.concat(T:LootReport(4), "\n")
  ok(string.find(text, "last 4 weeks .- 3 raid nights"), text)
  ok(string.find(text, "Alice  2 items, 80 GP, 3/3 nights: %[Choker of the Firelord%], %[Arcanist Crown%]"), text)
  ok(string.find(text, "Dry spells.-\n  Carl  3/3 nights\n  Dana  3/3 nights\n  Officer  3/3 nights"), text)
  -- on the Raid night tab
  UI:Open("raidnight")
  local p = UI.pages.raidnight
  p.night = "loot4"
  p:Refresh()
  ok(string.find(p.box:GetText(), "Dry spells"), "shown")
end)

test("inactive players: listed, reset logged after a backup", function()
  guild()
  local all = { "Officer", "Alice", "Bob", "Carl", "Bobalt" }
  put(60, "EP", "On time", epRows({ "Officer", "Alice", "Bob", "Carl", "Dana" }))
  put(3, "EP", "On time", epRows(all))
  local rows = T:Inactive(4)
  local names = {}
  for _, r in ipairs(rows) do table.insert(names, r.name) end
  eq(table.concat(names, ","), "Eve,Dana", "Eve never seen, Dana 60 days ago")
  local f = UI:Inactive()
  eq(table.getn(f.list.data), 2)
  ok(not string.find(f.note:GetText(), "only goes back"), "the log goes back far enough")
  eq(T:ResetPlayers({ "Dana", "Eve" }), 2)
  eq(note("Dana"), "{0:" .. BASE .. "}")
  eq(note("Eve"), "{0:" .. BASE .. "}")
  ok(sepgp_backups and table.getn(sepgp_backups) == 1, "backup first")
  local att = I:Attendance()
  eq(att.Dana, 1, "the reset (negative EP) is no raid night")
end)

test("backup as text: copy, paste back as a backup, refuse broken text", function()
  guild()
  wow.guildName = "Blades of Wrynn"
  local s, cnt = sepgp:exportBackupText()
  ok(string.find(s, "^BOWEPGP1#Blades of Wrynn#"), s)
  ok(not string.find(s, "|", 1, true), "no | in the text")
  ok(string.find(s, "Alice:100:50"), s)
  eq(cnt, 6, "everyone with EP/GP (not Bobalt)")
  local b = sepgp:readBackupText("  \n" .. s .. "\n")
  ok(b and b.count == 6, "read back")
  eq(b.notes.Bob[1], 100)
  ok(not sepgp:readBackupText(string.gsub(s, "Alice:100", "Alice:900")), "changed text is refused")
  ok(not sepgp:readBackupText(string.sub(s, 1, 40)), "cut text is refused")
  -- points change, the pasted backup puts them back through Restore
  sepgp:givename_ep("Alice", 50)
  local f = UI:BackupText()
  f.box:SetText(s)
  click(f.import)
  ok(string.find(f.info:GetText(), "1 differ from now"), f.info:GetText())
  local list = sepgp:listBackups()
  eq(list[1].backup.reason, "pasted text")
  sepgp:restoreBackup(list[1].backup)
  eq(note("Alice"), "{100:50}")
  wow.guildName = nil
end)

test("wishlists for tonight: raiders share what drops here, officers see it", function()
  guild()
  raidOf({ "Officer", "Alice", "Bob" })
  wow.zone = "Molten Core"
  sepgp_wishlist = { [18814] = true, [16795] = true, [19019] = true }
  wow.reset()
  wow.fire("ZONE_CHANGED_NEW_AREA")
  local m = sent("^WISH;1;")
  ok(m and string.find(m, "16795") and string.find(m, "18814") and not string.find(m, "19019"), tostring(m))
  ok(wow.said("From your wishlist, 2 can drop in Molten Core"), "told the raider")
  addonMsg("WISH;1;18814", "Alice", "RAID")
  addonMsg("WISH;1;18814,16795", "Eve", "RAID")   -- not in the raid
  local wanted = W:Wanted("Molten Core")
  eq(table.getn(wanted), 2)
  eq(wanted[1].id, 18814) eq(table.concat(wanted[1].who, ","), "Alice,Officer")
  local f = UI:WantedTonight()
  eq(table.getn(f.list.data), 2)
  -- an officer asks again: raiders answer
  wow.reset()
  addonMsg("WISHQ;0", "Bob", "RAID")
  ok(not sent("^WISH;"), "Bob is neither an officer nor raid lead")
  addonMsg("WISHQ;0", "Alice", "RAID")
  ok(sent("^WISH;1;"), "answered an officer")
  wow.zone = nil
end)

test("boss log: wipes, the kill, and who left early in the night summary", function()
  guild()
  raidOf({ "Officer", "Alice", "Bob", "Carl" })
  local B = sepgp_bossLog
  -- a wipe on Ragnaros
  wow.target = { name = "Ragnaros" }
  wow.combat = { player = true, target = true }
  wow.advance(1.5)
  ok(B.fight and B.fight.key == "Ragnaros", "fight noticed")
  wow.combat = {}
  wow.dead = { Officer = true, Alice = true, Bob = true }
  wow.advance(5)
  ok(not B.fight, "over")
  eq(B:store()[1].kind, "wipe")
  -- a reset (few dead) is no wipe
  wow.dead = {}
  wow.combat = { player = true, target = true }
  wow.advance(1.5)
  wow.combat = {}
  wow.advance(5)
  eq(table.getn(B:store()), 1, "not a wipe")
  -- two-boss encounter: killed when both die
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Basalthar dies.")
  eq(table.getn(B:store()), 1, "one of two")
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Smoldaris dies.")
  eq(B:store()[2].kind, "kill")
  -- Carl leaves, then Ragnaros dies
  raidOf({ "Officer", "Alice", "Bob" })
  wow.fire("CHAT_MSG_COMBAT_HOSTILE_DEATH", "Ragnaros dies.")
  local lines = table.concat(B:Lines(I:NightKey(wow.time)), "\n")
  ok(string.find(lines, "Bosses: 2 killed, 1 wipes"), lines)
  ok(string.find(lines, "Ragnaros %(1 wipe%)"), lines)
  ok(string.find(lines, "Left early .-: Carl"), lines)
  -- in the Raid night summary, even without EP that night
  local text = table.concat(I:Summary(I:NightKey(wow.time)), "\n")
  ok(string.find(text, "Bosses: 2 killed"), text)
  wow.target = nil
end)

test("bid window: your PR if you win", function()
  guild()
  sepgp_discount = 0.5
  wow.find("Officer").officernote = "{100:40}"
  sepgp:ShowBidPopup(CHOKER, "[Choker of the Firelord]", 60, "Alice")
  eq(SepgpBidPopup.prText:GetText(), "Your PR 2.50 |cffa8a8a8if you win:|r MS / FLEX 1.00  ·  OS 1.43")
  sepgp:HideBidPopup()
end)

runTests()
