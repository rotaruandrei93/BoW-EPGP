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
  eq(row(1).act.label:GetText(), "Call bids")
  ok(not row(3):IsShown(), "the green isn't a row")
  ok(f.smallText:IsShown() and string.find(f.smallText:GetText(), "Essence of Fire"), "below the bid line")
  ok(string.find(f.count:GetText(), "2 items · 2 left"), f.count:GetText())
  -- Take all: the green
  click(f.take)
  eq(wow.looted[1], 3, "looted the green")
  LW:Refresh()
  ok(not f.smallText:IsShown(), "gone")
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
  ok(string.find(row(2).state:GetText(), "given to.*Bob"), row(2).state:GetText())
  ok(not row(2).act:IsShown(), "no buttons on a given item")
  eq(row(2):GetAlpha(), 0.5, "greyed")
  done()
end)

test("who wants it: wishlists on the row and first in the Give menu", function()
  masterRaid()
  sepgp_wishMod.raid = { Alice = { [16921] = true }, Bob = { [16921] = true } }
  open({ HALO })
  ok(string.find(row(1).tags:GetText(), "2 wishlists"), row(1).tags:GetText())
  ok(string.find(row(1).tags:GetText(), "top PR:.*Bob"), "Bob has the best PR")
  LW:GiveMenu(row(1).give, LW.items[1])
  local m = getglobal("BoWEPGPMenu")
  eq(m.rows[1].label:GetText(), "Wants it")
  ok(string.find(m.rows[2].label:GetText(), "^Bob"), m.rows[2].label:GetText())
  done()
end)

test("Call bids on all: one after another, the next once the last is given", function()
  masterRaid()
  local f = open({ ASHKANDI, HALO })
  click(f.callAll)
  ok(wow.said("for .*Ashkandi"), "first called")
  ok(not wow.said("for .*Halo"), "not the second yet")
  ok(string.find(f.callAll.label:GetText(), "Stop calling"), f.callAll.label:GetText())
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
  ok(string.find(row(1).info:GetText(), "your PR"), row(1).info:GetText())
  ok(string.find(row(1).tags:GetText(), "on your wishlist"), row(1).tags:GetText())
  sepgp_wishlist = {}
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

runTests()
