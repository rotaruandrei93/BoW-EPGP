-- BoW-EPGP's loot window: in place of the game's in master-loot raids.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local LW = sepgp_lootWin
local ASHKANDI = "|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi, Greatsword of the Brotherhood]|h|r"
local HALO = "|cffa335ee|Hitem:16921:0:0:0|h[Halo of Transcendence]|h|r"
local GREEN = "|cff1eff00|Hitem:7078:0:0:0|h[Essence of Fire]|h|r"

local function masterRaid()
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{300:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 } })
  wow.lootMethod, wow.lootMasterPartyID, wow.lootMasterRaidID, wow.raidLeader = "master", 0, 1, 1
  SELECTED_CHAT_FRAME = DEFAULT_CHAT_FRAME
  sepgp_wishMod.raid = {}
  wow.reset()
end
local function open(items)
  wow.loot = items
  wow.lootQuality = { [3] = 2 }
  if LW.frame then LW.frame:Hide() end
  wow.fire("LOOT_OPENED")
  return LW.frame
end
local function click(b) this, arg1 = b, "LeftButton" b.__scripts.OnClick() end
local function row(i) return LW.frame.rows[i] end
local function done()
  LW.closing = true
  if LW.frame then LW.frame:Hide() end
  LW.closing = nil
  sepgp_ui:CloseMenu()
end

test("master looter: the loot opens in BoW-EPGP's window, with GP, buttons and the greens below", function()
  masterRaid()
  LootFrame = CreateFrame("Frame", "LootFrame")
  local closedByIt = 0
  LootFrame:SetScript("OnHide", function() closedByIt = closedByIt + 1 end)
  LootFrame:Show()
  local f = open({ ASHKANDI, HALO, GREEN })
  ok(f and f:IsShown(), "shown")
  ok(not LootFrame:IsShown() and closedByIt == 0 and not wow.lootClosed, "the game's window hidden, the loot still open")
  ok(string.find(row(1).name:GetText(), "Ashkandi"), row(1).name:GetText())
  ok(string.find(row(1).info:GetText(), "MS %d+ GP"), row(1).info:GetText())
  ok(row(1).act:IsShown() and row(1).give:IsShown(), "Call bids and Give")
  eq(row(1).act.label:GetText(), "Call Bids")
  ok(row(3):IsShown() and string.find(row(3).name:GetText(), "Essence of Fire"), "the green has a row of its own")
  ok(row(3).take:IsShown() and row(3).give:IsShown() and not row(3).act:IsShown(), "Take and Give on it, no Call Bids")
  ok(string.find(f.count:GetText(), "2 Items · 2 Left"), f.count:GetText())
  eq(f.take.label:GetText(), "Take the Rest (1)")
  -- Take all: the green is at the loot threshold, so master loot assigns it
  -- to me (a loot click can't take it)
  click(f.take)
  eq(wow.given[1] and wow.given[1][1], "Officer", "the green assigned to me")
  eq(wow.looted[1], nil, "not a loot click")
  LW:Refresh()
  ok(not row(3).take:IsShown() and string.find(row(3).state:GetText() or "", "Given to"), "taken: it says so")
  ok(not f.take:IsShown(), "nothing left to take")
  done()
end)

test("Call bids calls for bids; Give gives it, and the row says who got it", function()
  masterRaid()
  local f = open({ ASHKANDI, HALO })
  click(row(1).act)
  ok(wow.said("^Whisper Officer MS, FLEX, OS, or TM for .*Ashkandi", "RAID_WARNING"), "called")
  -- the give menu: the raid, by name
  LW:GiveMenu(row(2).give, LW.items[2])
  local m = getglobal("BoWEPGPMenu")
  local bob
  for _, r in ipairs(m.rows) do if r:IsShown() and string.find(r.label:GetText() or "", "^Bob") then bob = r end end
  ok(bob, "Bob in the menu")
  this = bob bob.__scripts.OnClick()
  eq(wow.given[1][1], "Bob", "given") ok(string.find(wow.given[1][2], "Halo"), "the Halo")
  LW:Refresh()
  ok(string.find(row(2).state:GetText(), "Given to.*Bob"), row(2).state:GetText())
  ok(not row(2).act:IsShown(), "no buttons on a given item")
  eq(row(2):GetAlpha(), 0.5, "greyed")
  done()
end)

test("who wants it: wishlists on the row and first in the Give menu", function()
  masterRaid()
  sepgp_wishMod.raid = { Alice = { [16921] = true }, Bob = { [16921] = true } }
  open({ HALO })
  ok(string.find(row(1).tags:GetText(), "2 Wishlists"), row(1).tags:GetText())
  ok(string.find(row(1).tags:GetText(), "Top PR:.*Bob"), "Bob Has the Best PR")
  LW:GiveMenu(row(1).give, LW.items[1])
  local m = getglobal("BoWEPGPMenu")
  eq(m.rows[1].label:GetText(), "Wants It")
  ok(string.find(m.rows[2].label:GetText(), "^Bob"), m.rows[2].label:GetText())
  done()
end)

test("Call bids on all: one after another, the next once the last is given", function()
  masterRaid()
  local f = open({ ASHKANDI, HALO })
  click(f.callAll)
  ok(wow.said("for .*Ashkandi"), "first called")
  ok(not wow.said("for .*Halo"), "not the second yet")
  ok(string.find(f.callAll.label:GetText(), "^Stop"), f.callAll.label:GetText())
  LW:Give(LW.items[1], "Bob")
  LW:QueueTick()
  ok(wow.said("for .*Halo"), "second called after the first was given")
  done()
end)

test("closing the window closes the loot; the loot closing closes the window", function()
  masterRaid()
  local f = open({ HALO })
  f:Hide() this = f f.__scripts.OnHide()   -- (the mock doesn't run OnHide by itself)
  eq(wow.lootClosed, 1, "CloseLoot")
  f = open({ HALO })
  local hide = f.Hide
  f.Hide = function(self) hide(self) this = self self.__scripts.OnHide() end
  wow.fire("LOOT_CLOSED")
  f.Hide = nil
  ok(not f:IsShown(), "closed")
  eq(wow.lootClosed, 1, "not closed twice")
end)

test("raiders: no buttons, their PR after it and their wishlist", function()
  masterRaid()
  wow.lootMasterPartyID, wow.lootMasterRaidID = 1, 2   -- Alice loots
  sepgp_wishlist = { [16921] = true }
  open({ HALO })
  ok(not row(1).act:IsShown() and not row(1).give:IsShown(), "no buttons")
  ok(string.find(row(1).info:GetText(), "Your PR"), row(1).info:GetText())
  ok(string.find(row(1).tags:GetText(), "On Your Wishlist"), row(1).tags:GetText())
  sepgp_wishlist = {}
  done()
end)

test("raiders: Take all takes what the game lets them (quest items, under the threshold), a click takes an item", function()
  masterRaid()
  wow.lootMasterPartyID, wow.lootMasterRaidID = 1, 2   -- Alice loots
  local INSIGNIA = "|cff1eff00|Hitem:21229:0:0:0|h[Qiraji Lord's Insignia]|h|r"
  local WHITE = "|cffffffff|Hitem:4306:0:0:0|h[Silk Cloth]|h|r"
  wow.items[21229] = { "Qiraji Lord's Insignia", INSIGNIA, 3, 0, "Quest", "Quest", 1, "", "icon" }
  local f = open({ HALO, INSIGNIA, WHITE })
  wow.lootQuality = { [2] = 3, [3] = 1 }
  LW.items, LW.small = LW:Read()
  LW:Refresh()
  eq(table.getn(LW.items), 1, "only the Halo on the bid line")
  ok(f.take:IsShown(), "Take all")
  ok(string.find(row(2).name:GetText(), "Insignia") and row(2).take:IsShown(), "the insignia: Take")
  ok(string.find(row(2).info:GetText(), "Quest Item"), row(2).info:GetText())
  ok(not row(2).give:IsShown(), "raiders can't give")
  wow.looted = {}
  click(f.take)
  eq(table.getn(wow.looted), 2, "the insignia and the cloth taken")
  ok(wow.loot[1], "the Halo left: the master looter's")
  -- nothing kept back: the game's window isn't opened
  wow.advance(1.5)
  ok(not LW.gameWindow, "no game window")
  -- a click on an item takes it (the game says no to the master looter's)
  wow.loot = { HALO, false, false }
  wow.looted = {}
  click(row(1))
  eq(wow.looted[1], 1, "clicked: asked for")
  done()
end)

test("the game's window, opened when the game kept something: a looted item's button goes from it", function()
  masterRaid()
  wow.lootMasterPartyID, wow.lootMasterRaidID = 1, 2   -- Alice loots
  local INSIGNIA = "|cff1eff00|Hitem:21229:0:0:0|h[Qiraji Lord's Insignia]|h|r"
  wow.items[21229] = { "Qiraji Lord's Insignia", INSIGNIA, 3, 0, "Quest", "Quest", 1, "", "icon" }
  local keepFrame, keepUpdate, keepLoot = LootFrame, LootFrame_Update, LootSlot
  LootFrame = CreateFrame("Frame", "LootFrame", UIParent)
  local updates = 0
  LootFrame_Update = function() updates = updates + 1 end
  LootSlot = function() end   -- the game keeps it
  local f = open({ HALO, INSIGNIA })
  click(f.take)
  wow.advance(1.5)
  ok(LW.gameWindow and LootFrame:IsShown(), "the game's window opened")
  eq(LootFrame.numLootItems, 2, "it knows the corpse")
  ok(updates >= 1, "drawn")
  -- looted by hand there: its button goes
  local before = updates
  wow.loot[2] = false
  wow.fire("LOOT_SLOT_CLEARED", 2)
  ok(updates > before, "redrawn after the slot cleared")
  LootFrame, LootFrame_Update, LootSlot = keepFrame, keepUpdate, keepLoot
  done()
end)

test("raiders: a bind-on-pickup white (one for everyone) is taken by Take all and confirmed; the debug log says so", function()
  masterRaid()
  wow.lootMasterPartyID, wow.lootMasterRaidID = 1, 2   -- Alice loots
  local IDOL = "|cffffffff|Hitem:20876:0:0:0|h[Idol of Death]|h|r"
  local f = open({ HALO, IDOL })
  wow.lootQuality = { [2] = 1 }
  LW.items, LW.small = LW:Read()
  LW:Refresh()
  local confirmed
  ConfirmLootSlot = function(slot) confirmed = slot end
  SEPGP_DEBUG_LOG = {}
  wow.looted = {}
  click(f.take)
  eq(wow.looted[1], 2, "the white taken")
  wow.fire("LOOT_BIND_CONFIRM", 2)
  eq(confirmed, 2, "bind on pickup confirmed")
  ConfirmLootSlot = nil
  local log = table.concat(SEPGP_DEBUG_LOG, "\n")
  ok(string.find(log, "take all: raider") and string.find(log, "Idol of Death q1") and string.find(log, "confirmed"), log)
  done()
end)

test("soft-reserve raids: who reserved it, Roll starts the roll", function()
  masterRaid()
  wow.zone = "Zul'Gurub"
  local SR = sepgp_softresMod
  local ITEM = "|cffa335ee|Hitem:19876:0:0:0|h[Soul Corrupter's Necklace]|h|r"
  SR:Clear()
  sepgp_softres = { items = { [19876] = { { name = "Alice", rolls = 1 }, { name = "Bob", rolls = 1 } } } }
  open({ ITEM })
  ok(string.find(row(1).info:GetText(), "SR:.*Alice"), row(1).info:GetText())
  eq(row(1).act.label:GetText(), "Roll")
  click(row(1).act)
  ok(sepgp_rollsMod.cur and sepgp_rollsMod.cur.rolling, "rolling")
  LW:Refresh()
  ok(string.find(row(1).state:GetText(), "rolling"), row(1).state:GetText())
  sepgp_rollsMod:Cancel()
  sepgp_softres = nil
  wow.zone = nil
  done()
end)

test("a raider's own setting: the game's window for them, BoW-EPGP's when they master-loot", function()
  masterRaid()
  local prefs = sepgp_anim:Prefs()
  prefs.lootWindow, prefs.lootWindowRaider = nil, nil
  LootFrame = CreateFrame("Frame", "LootFrame")
  sepgp_anim:SetPref("lootWindowRaider", false)
  local f = open({ HALO })
  ok(f and f:IsShown(), "master looter: ours")
  done()
  wow.lootMasterPartyID, wow.lootMasterRaidID = nil, 2
  LootFrame:Show()
  f = open({ HALO })
  ok(not f:IsShown() and LootFrame:IsShown(), "raider: the game's, left alone")
  sepgp_anim:SetPref("lootWindowRaider", true)
  f = open({ HALO })
  ok(f:IsShown() and not LootFrame:IsShown(), "on again: ours")
  done()
  -- the master looter's tick leaves the raider's alone
  prefs.lootWindowRaider = nil
  sepgp_anim:SetPref("lootWindow", false)
  eq(sepgp_anim:Pref("lootWindowRaider"), true)
  -- turned off before there were two: off for both
  prefs.lootWindowRaider = nil
  eq(sepgp_anim:Pref("lootWindowRaider"), false)
  prefs.lootWindow = nil
  LootFrame = nil
end)

test("off in Settings, or not master loot: the game's window as before", function()
  masterRaid()
  sepgp_anim:SetPref("lootWindow", false)
  local f = open({ HALO })
  ok(not (f and f:IsShown()), "off")
  sepgp_anim:SetPref("lootWindow", true)
  wow.lootMethod = "group"
  f = open({ HALO })
  ok(not (f and f:IsShown()), "group loot")
end)

test("soft-reserve raids: Bank on a hard-reserved item, D/E after nobody rolled, bank / D/E in Give", function()
  masterRaid()
  wow.zone = "Zul'Gurub"
  sepgp_banker = "Alice"
  sepgp_de_roster = { Bob = true }
  local HR = "|cffa335ee|Hitem:19802:0:0:0|h[Heart of Hakkar]|h|r"
  local FREE = "|cff0070dd|Hitem:19920:0:0:0|h[Primalist's Band]|h|r"
  sepgp_softres = { items = {}, hard = { [19802] = true } }
  local SR = sepgp_softresMod
  local isHR = SR.IsHardReserved
  SR.IsHardReserved = function(_, item) return string.find(item or "", "item:19802") and true or false end
  local f = open({ HR, FREE })
  eq(row(1).act.label:GetText(), "Bank", "hard-reserved: Bank")
  eq(row(2).act.label:GetText(), "Roll")
  -- the Give menu has the banker and the disenchanter
  LW:GiveMenu(row(2).give, LW.items[2])
  local m, labels = getglobal("BoWEPGPMenu"), {}
  for _, r in ipairs(m.rows) do if r:IsShown() then table.insert(labels, r.label:GetText() or "") end end
  local all = table.concat(labels, "|")
  ok(string.find(all, "Raid Roll") and string.find(all, "Bank / D/E") and string.find(all, "Alice.*Bank")
    and string.find(all, "Bob.*D/E"), all)
  sepgp_ui:CloseMenu()
  -- nobody rolls on the band: D/E
  click(row(2).act)
  sepgp_rollsMod:FinishNow()
  LW:Refresh()
  ok(string.find(row(2).state:GetText(), "No Rolls"), row(2).state:GetText())
  eq(row(2).act.label:GetText(), "D/E", "D/E after no rolls")
  click(row(2).act)
  eq(wow.given[1][1], "Bob", "to the disenchanter")
  -- the roll board offers the same: raid roll, bank, D/E
  local R = sepgp_rollsMod
  R.result = { link = HR, none = true, winners = {}, kind = "NORMAL" }
  R:ShowWindow({})
  ok(R.frame.bank:IsShown() and string.find(R.frame.bank.label:GetText(), "Bank · Alice"), "bank on the board")
  ok(R.frame.de:IsShown() and string.find(R.frame.de.label:GetText(), "D/E · Bob"), "D/E on the board")
  ok(R.frame.raidroll:IsShown(), "raid roll")
  click(R.frame.bank)
  eq(wow.given[2][1], "Alice", "banked from the board")
  ok(not R.result, "done")
  R.frame:Hide()
  -- Bank / D/E the rest: nothing soft-reserved is left, so both are in it
  SR.IsHardReserved = isHR
  sepgp_softres, sepgp_banker, sepgp_de_roster, wow.zone = nil, nil, {}, nil
  done()
end)

test("the roll board: the item in the header never runs under the X", function()
  masterRaid()
  local R = sepgp_rollsMod
  R.result = { link = "|cffa335ee|Hitem:19876:0:0:0|h[Soul Corrupter's Necklace]|h|r", none = true, winners = {} }
  R:ShowWindow({})
  local f = R.frame
  local pts = {}
  for i = 1, 2 do local p, rel, rp = f.sub:GetPoint(i) table.insert(pts, (p or "") .. ">" .. (rp or "")) end
  -- left of the countdown, which is left of the X
  local _, rel2 = f.sub:GetPoint(2)
  ok(rel2 == f.timerText, "bounded by the countdown")
  local _, rel3 = f.timerText:GetPoint(1)
  ok(rel3 == f.close, "the countdown is left of the X")
  ok(string.find(f.sub:GetText(), "Roll · .*Soul Corrupter"), f.sub:GetText())
  R.result = nil
  f:Hide()
end)

test("Take all: coins and items under the threshold are clicked; bind-on-pickup confirmed", function()
  masterRaid()
  wow.loot = { ASHKANDI, "|cffffffff|Hitem:2589:0:0:0|h[Linen Cloth]|h|r" }
  wow.lootQuality = { [2] = 1 }
  if LW.frame then LW.frame:Hide() end
  wow.fire("LOOT_OPENED")
  local f = LW.frame
  local confirmed
  ConfirmLootSlot = function(slot) confirmed = slot end
  click(f.take)
  eq(wow.looted[1], 2, "The White: a Loot Click")
  wow.fire("LOOT_BIND_CONFIRM", 2)
  eq(confirmed, 2, "its bind confirmed (I asked to take it)")
  confirmed = nil
  wow.fire("LOOT_BIND_CONFIRM", 1)
  eq(confirmed, nil, "not an item I didn't ask for")
  ConfirmLootSlot = nil
  done()
end)

test("Take all: what the game won't hand over opens its own loot window", function()
  masterRaid()
  wow.loot = { ASHKANDI, "|cffffffff|Hitem:14047:0:0:0|h[Runecloth]|h|r" }
  wow.lootQuality = { [2] = 1 }
  LootFrame = CreateFrame("Frame", "LootFrame")
  LootFrame.page = nil
  LootFrame:Hide()
  if LW.frame then LW.frame:Hide() end
  wow.fire("LOOT_OPENED")
  local real = LootSlot
  LootSlot = function() end -- the game ignores the click
  click(LW.frame.take)
  eq(LootFrame:IsShown() and true or false, false, "not yet")
  wow.advance(1.5)
  eq(LootFrame:IsShown() and true or false, true, "The Game's Window Comes Up")
  eq(LootFrame.page, 1, "with its page set (the game's own code adds to it)")
  eq(LW.frame:IsShown() and true or false, true, "ours stays for the big items")
  LootSlot = real
  LootFrame = nil
  done()
end)

test("the roll sits under the loot window as one window; it goes when there's nothing to show", function()
  masterRaid()
  local R = sepgp_rollsMod
  R.cur, R.result = nil, nil
  local f = open({ ASHKANDI, HALO })
  LW:Roll({ link = ASHKANDI, slot = 1 })
  local rf = R.frame
  ok(rf:IsShown(), "the roll shows")
  eq(rf.attached, f, "under the loot window")
  ok(not rf.title:IsShown() and not rf.close:IsShown(), "no title or X of its own")
  eq(rf:GetWidth(), f:GetWidth(), "as wide")
  ok(rf.mine[1]:IsShown(), "your roll buttons")
  ok(not (sepgp_rollPopup.frame and sepgp_rollPopup.frame:IsShown()), "no popup for you")
  -- nobody rolls; the item is given from its row: the result goes
  R:FinishNow()
  ok(R.result and R.result.none, "no one rolled")
  ok(rf:IsShown(), "the result shows")
  wow.loot[1] = nil
  LW:Refresh()
  ok(R.result == nil and not rf:IsShown(), "item gone: the roll part goes")
  -- the loot closes mid-roll: the roll stands alone again
  wow.loot[1] = ASHKANDI
  LW:Refresh()
  LW:Roll({ link = ASHKANDI, slot = 1 })
  LW.closing = true
  f:Hide()
  this = f f.__scripts.OnHide()                       -- (the mock's Hide doesn't run it)
  LW.closing = nil
  ok(rf:IsShown() and not rf.attached, "on its own")
  ok(rf.title:IsShown() and rf.close:IsShown(), "with its title and X")
  R:Cancel()
  rf:Hide()
end)

test("refreshes don't hide the buttons mid-click; the countdown bar moves every frame", function()
  masterRaid()
  local R = sepgp_rollsMod
  R.cur, R.result = nil, nil
  local f = open({ ASHKANDI, HALO })
  local act = row(2).act
  ok(act:IsShown(), "a button")
  local hides = 0
  local hide = act.Hide
  act.Hide = function(self) hides = hides + 1 return hide(self) end
  for _ = 1, 5 do LW:Refresh() end
  eq(hides, 0, "never hidden and shown again while it stays")
  act.Hide = nil
  -- a roll (soft-res): the row's bar goes down between the window's refreshes
  sepgp_lootmode = "sr"
  LW:Refresh()
  LW:Roll({ link = ASHKANDI, slot = 1 })
  local bar = row(1).bar
  ok(bar:IsShown(), "the countdown bar")
  -- (the mock's GetWidth is always 1: read what was set)
  local w1 = bar.__w
  wow.advance(0.1)
  local w2 = bar.__w
  ok(w2 < w1, string.format("smaller a frame later: %s -> %s", tostring(w1), tostring(w2)))
  R:Cancel()
  sepgp_lootmode = nil
  done()
end)

test("soft-reserve: after a roll the row has Give, its menu has the winner and the rollers first; nothing is given on its own", function()
  masterRaid()
  sepgp_lootmode = "sr"
  local R = sepgp_rollsMod
  R.cur, R.result, R.awardIndex = nil, nil, nil
  open({ ASHKANDI })
  click(row(1).act)
  wow.roll("Alice", 40, 1, 100)
  wow.roll("Bob", 70, 1, 100)
  R:FinishNow()
  LW:Refresh()
  ok(string.find(row(1).state:GetText(), "Won by.-Bob"), row(1).state:GetText())
  ok(row(1).give:IsShown() and not row(1).act:IsShown(), "Give on the row")
  eq(table.getn(wow.given), 0, "nothing given on its own")
  eq(R.frame.award.label:GetText(), "Give to", "and Give to in the roll part")
  local items
  local was = sepgp_ui.OpenMenu
  sepgp_ui.OpenMenu = function(_, _, list) items = list end
  click(row(1).give)
  sepgp_ui.OpenMenu = was
  local t = {}
  for _, it in ipairs(items) do table.insert(t, it.text) end
  t = table.concat(t, "\n")
  ok(string.find(t, "^Won the roll\nBob.-MS 70 · won.-\nRolled\nAlice.-MS 40"), t)
  -- the second one is given it instead
  for _, it in ipairs(items) do if it.func and string.find(it.text, "Alice", 1, true) == 1 then it.func() break end end
  eq(wow.given[1][1], "Alice", "to the one picked")
  ok(not R.result, "the result is done")
  R.frame:Hide()
  sepgp_lootmode = nil
  done()
end)

test("a disenchanter or banker who isn't in the raid is not used, and the footer says so", function()
  masterRaid()
  sepgp_de_roster, sepgp_de_primary = { Arameoss = true }, "Arameoss"   -- set on an earlier night
  sepgp_banker = "Bob"
  eq(sepgp:GetDisenchanter(), nil, "not in the raid: no disenchanter")
  eq(sepgp:GetDisenchanter(true), "Arameoss", "the setting is kept")
  eq(sepgp:GetBanker(), "Bob", "the banker is here")
  eq(LW.SendTarget("de"), "Bob", "D/E goes to the banker instead")
  local f = open({ ASHKANDI })
  ok(string.find(f.roles:GetText(), "D/E: .-Arameoss.-not in the group"), f.roles:GetText())
  ok(string.find(f.roles:GetText(), "Bank: .-Bob"), "the banker")
  -- the Give menu: no Arameoss
  local items
  local was = sepgp_ui.OpenMenu
  sepgp_ui.OpenMenu = function(_, _, list) items = list end
  LW:GiveMenu(row(1).give, LW.items[1])
  sepgp_ui.OpenMenu = was
  for _, it in ipairs(items) do ok(not string.find(it.text, "Arameoss"), "not offered: " .. it.text) end
  -- set someone in the raid: they're used
  sepgp:deRosterAdd("Alice")
  eq(sepgp:GetDisenchanter(), "Alice", "the new one")
  LW:Refresh()
  ok(string.find(f.roles:GetText(), "D/E: .-Alice") and not string.find(f.roles:GetText(), "Arameoss"), f.roles:GetText())
  -- nobody bid (EPGP): to the one who is here
  sepgp_banker = nil
  sepgp_de_roster, sepgp_de_primary = { Arameoss = true }, "Arameoss"
  eq(sepgp:GetNoBidRecipient(), nil, "nobody to send it to")
  sepgp_de_roster, sepgp_de_primary, sepgp_banker = {}, nil, nil
  done()
end)

test("Settings: Preview loot window: sample loot, buttons that hand nothing out", function()
  setup({ { "Alice", 3, "{100:50}" } })
  wow.reset()
  done()
  LW:Preview()
  local f = LW.frame
  ok(f:IsShown() and LW.preview, "shown, as a preview")
  ok(string.find(f.count:GetText(), "4 Items"), f.count:GetText())
  ok(string.find(row(1).name:GetText(), "Choker of the Firelord"), "sample items")
  ok(row(1).act:IsShown() and row(1).give:IsShown(), "laid out as for a master looter")
  ok(string.find(row(4).state:GetText() or "", "Given to"), "One Already Given")
  click(row(1).act)
  click(row(1).give)
  eq(table.getn(wow.given), 0, "nothing given")
  ok(not sepgp.bid_item or not sepgp._runningBid, "no bids called")
  f:Hide()
  this = f f.__scripts.OnHide()
  ok(not wow.lootClosed, "closing it doesn't close any loot")
  ok(not LW.preview, "the preview is over")
  -- real loot takes its place
  masterRaid()
  LW:Preview()
  local real = open({ ASHKANDI, HALO })
  ok(not LW.preview and real:IsShown(), "real loot ends the preview")
  ok(string.find(row(1).name:GetText(), "Ashkandi"), "the real items")
  LW:Preview()
  ok(not LW.preview, "no preview over real loot")
  done()
end)

test("bidding on an item: the row shows the countdown and its share left, without an error", function()
  masterRaid()
  local f = open({ ASHKANDI, HALO })
  click(row(1).act)
  sepgp.bid_item = sepgp.bid_item or {}
  sepgp.bid_item.linkFull = sepgp.bid_item.linkFull or ASHKANDI
  sepgp:StartBidTimer(20)
  wow.advance(5)
  local okR, err = pcall(function() LW:Refresh() end)
  ok(okR, tostring(err))
  local text, p = LW:State(LW.items[1], row(1))
  ok(string.find(text or "", "bidding"), tostring(text))
  ok(p and p > 0.6 and p < 0.8, "about three quarters left: " .. tostring(p))
  sepgp:StopBidTimer()
  done()
end)

test("Records: who died first most carries their class", function()
  local CH = sepgp_chronicle
  setup({ { "Alice", 3, "{100:50}" } })
  sepgp_chronicle_db = nil
  CH:Store({ id = "fd000001", v = 9, n = "Zul'Gurub", t = time() - 3600, k = 1, pl = { "Alice:PRIEST", "Bob:ROGUE" },
    b = { { n = "Hakkar", s = 100, d = "2:500:50", h = "1:600:90", x = "2:1", w = 0, dl = "2:30:Melee" } } })
  local rec = CH:Records()[1]
  eq(rec.first.name, "Bob") eq(rec.first.class, "Rogue", "the class, for its colour")
end)

test("the preview with a banker or disenchanter set: drawn without an error, Bank / D/E the rest shown", function()
  masterRaid()
  local get = sepgp.GetNoBidRecipient
  sepgp.GetNoBidRecipient = function() return "Bob" end
  local okP, err = pcall(function() LW:Preview() LW:Refresh() end)
  local found
  for _, it in ipairs(LW:MoreItems()) do if string.find(it.text or "", "^Bank / D/E the Rest") then found = it end end
  sepgp.GetNoBidRecipient = get
  ok(okP, tostring(err))
  ok(found, "Bank / D/E the rest, in \"...\"")
  done()
end)

test("Take on one row takes that slot alone; \"...\" sets the disenchanter", function()
  masterRaid()
  local LINEN = "|cffffffff|Hitem:2589:0:0:0|h[Linen Cloth]|h|r"
  wow.loot = { ASHKANDI, LINEN, GREEN }
  wow.lootQuality = { [2] = 1, [3] = 2 }
  if LW.frame then LW.frame:Hide() end
  wow.fire("LOOT_OPENED")
  local f = LW.frame
  eq(f.take.label:GetText(), "Take the Rest (2)")
  ok(not row(2).give:IsShown(), "under the threshold: no Give, just Take")
  click(row(2).take)
  eq(wow.looted[1], 2, "the linen, a loot click")
  eq(table.getn(wow.given), 0, "nothing else")
  local set
  for _, it in ipairs(LW:MoreItems()) do if it.text == "Set the Disenchanter" then set = it end end
  ok(set, "Set the Disenchanter")
  local list
  local was = sepgp_ui.OpenMenu
  sepgp_ui.OpenMenu = function(_, _, l) list = l end
  set.func()
  sepgp_ui.OpenMenu = was
  for _, it in ipairs(list) do if it.text == "Bob" then it.func() end end
  eq(sepgp:GetDisenchanter(), "Bob", "Bob is the disenchanter")
  sepgp_de_roster, sepgp_de_primary = {}, nil
  done()
end)

test("the Qiraji Lord's Insignia and Ancient Qiraji Artifact: the master looter clicks their own, never assigns or rolls them", function()
  masterRaid()
  local INS = "|cff0070dd|Hitem:21229:0:0:0|h[Qiraji Lord's Insignia]|h|r"
  local ART = "|cff0070dd|Hitem:21230:0:0:0|h[Ancient Qiraji Artifact]|h|r"
  wow.loot = { INS, ASHKANDI, ART }
  wow.lootQuality = { [1] = 3, [3] = 3 }
  wow.looted, wow.given = {}, {}
  if LW.frame then LW.frame:Hide() end
  wow.fire("LOOT_OPENED")
  local f = LW.frame
  eq(table.getn(LW.items), 1, "only the sword to hand out")
  ok(row(1).take:IsShown() and not row(1).give:IsShown() and not row(1).act:IsShown(), "Take alone")
  click(row(1).take)
  eq(wow.looted[1], 1, "a loot click")
  -- 1.12 has no ConfirmLootSlot: the second click is the yes
  wow.fire("LOOT_BIND_CONFIRM", 1)
  eq(wow.looted[2], 1, "confirmed")
  click(f.take)
  eq(wow.looted[3], 3, "Take the Rest: the other")
  eq(table.getn(wow.given), 0, "nothing assigned")
  done()
end)

runTests()
