-- Main spec +1 (Loot/plusone.lua): soft-reserve raids, the master looter's side.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local R, O, UI, P = sepgp_rollsMod, sepgp_plusOne, sepgp_ui, sepgp_rollPopup
local ITEM = "|cffa335ee|Hitem:19876:0:0:0|h[Soul Corrupter's Necklace]|h|r"
local OTHER = "|cff0070dd|Hitem:19920:0:0:0|h[Primalist's Band]|h|r"

local function zg(on)
  setup({ { "Alice", 3, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{50:20}" } })
  raid({ { "Officer", 60, 1 }, { "Alice", 60, 1 }, { "Bob", 60, 1 }, { "Carl", 60, 1 } })
  wow.zone = "Zul'Gurub"
  sepgp_anim:SetPref("lootWindow", false)
  wow.lootMethod, wow.lootMasterPartyID, wow.raidLeader = "master", 0, 1
  sepgp_lootmode, sepgp_softres = nil, nil
  R.cur, R.result, R.awardIndex, R.announced, R.history = nil, nil, nil, {}, {}
  O.res = nil
  sepgp_plusone_on, sepgp_plusones = on, nil
  wow.loot, wow.given, wow.rolled = { ITEM, OTHER }, {}, {}
  wow.reset()
end
local function done()
  wow.zone, wow.lootMethod, wow.lootMasterPartyID, wow.raidLeader, wow.loot = nil, nil, nil, nil, {}
  sepgp_plusone_on, sepgp_plusones, sepgp_softres = nil, nil, nil
end
local function got(name, item) wow.fire("CHAT_MSG_LOOT", string.format(LOOT_ITEM, name, item)) end

test("off: the highest roll wins, nothing is counted", function()
  zg(nil)
  sepgp_plusones = { n = { Bob = 3 } }
  R:Start(ITEM)
  wow.roll("Bob", 90) wow.roll("Alice", 40)
  R:FinishNow()
  eq(R.result.winners[1].name, "Bob")
  R:Award("Bob")
  eq(O:Get("Bob"), 3)
  done()
end)

test("a main spec win counts when the item is given, once; the next roll goes to fewer +1s", function()
  zg(true)
  R:Start(ITEM)
  ok(wow.said("MS: fewest %+1s first"), "raiders are told")
  wow.roll("Bob", 90) wow.roll("Alice", 40)
  R:FinishNow()
  eq(R.result.winners[1].name, "Bob")
  eq(O:Get("Bob"), 0, "not before it is given")
  R:Award("Bob")
  got("Bob", ITEM)
  eq(O:Get("Bob"), 1, "once, though chat says it too")
  wow.reset()
  R:Start(OTHER)
  wow.roll("Bob", 95) wow.roll("Alice", 12) wow.roll("Carl", 99, 1, 99)
  R:FinishNow()
  eq(R.result.winners[1].name, "Alice", "a lower roll, but no +1; OS after MS")
  ok(wow.said("Alice wins .* with a 12, ahead of Bob's 95 %(%+1%)"), "and says why")
  eq(R.result.rolls[2].name, "Bob") eq(R.result.rolls[3].name, "Carl")
  -- given from the game's own menu: only chat tells
  got("Alice", OTHER)
  eq(O:Get("Alice"), 1)
  done()
end)

test("OS, TMOG and soft-reserve wins don't count, and soft-reserve rolls ignore +1s", function()
  zg(true)
  R:Start(ITEM)
  wow.roll("Bob", 90, 1, 99)
  R:FinishNow()
  R:Award("Bob")
  eq(O:Get("Bob"), 0, "OS")
  O:DB().n.Bob = 2
  sepgp_softres = { items = {} }
  local was = sepgp_softresMod.PresentFor
  sepgp_softresMod.PresentFor = function() return { { name = "Alice", rolls = 1 }, { name = "Bob", rolls = 1 } } end
  R:Start(OTHER)
  wow.roll("Alice", 50) wow.roll("Bob", 50)
  eq(R.cur.kind, "TIE")
  wow.roll("Alice", 10) wow.roll("Bob", 60)
  eq(R.result.winners[1].name, "Bob", "the soft-reserve's tie too")
  R:Award("Bob")
  sepgp_softresMod.PresentFor = was
  eq(O:Get("Bob"), 2, "SR")
  done()
end)

test("equal rolls with different +1s are no tie", function()
  zg(true)
  O:DB().n.Bob = 1
  R:Start(ITEM)
  wow.roll("Bob", 50) wow.roll("Alice", 50)
  R:FinishNow()
  eq(R.result.winners[1].name, "Alice")
  zg(true)
  O:DB().n.Bob, O:DB().n.Alice = 1, 1
  R:Start(ITEM)
  wow.roll("Bob", 50) wow.roll("Alice", 50)
  R:FinishNow()
  eq(R.cur.kind, "TIE", "the same +1s: rolled again")
  R:Cancel()
  done()
end)

test("transmog first, two copies, a winner who passed, an item to trade", function()
  zg(true)
  R:Start(ITEM)
  wow.roll("Bob", 90) wow.roll("Carl", 98, 1, 98)
  R:FinishNow()
  R:Award("Carl")
  eq(O:Get("Bob"), 1, "the winner, not who has it first") eq(O:Get("Carl"), 0)
  zg(true)
  wow.loot = { ITEM, ITEM }
  R:Start(ITEM, 2)
  wow.roll("Bob", 90) wow.roll("Alice", 80) wow.roll("Carl", 70)
  R:FinishNow()
  R:Award("Bob") got("Bob", ITEM) R:Award("Alice") got("Alice", ITEM)
  eq(O:Get("Bob"), 1) eq(O:Get("Alice"), 1) eq(O:Get("Carl"), 0)
  zg(true)
  R:Start(ITEM)
  wow.roll("Bob", 90) wow.roll("Alice", 80)
  R:FinishNow()
  R:Award("Alice")
  eq(O:Get("Alice"), 1, "who got it") eq(O:Get("Bob"), 0, "passed")
  zg(true)
  R:Start(ITEM)
  wow.roll("Bob", 90)
  R:FinishNow()
  R:Award("Officer") got("Officer", ITEM)
  eq(O:Get("Bob"), 1, "taken by the master looter, to trade") eq(O:Get("Officer"), 0)
  zg(true)
  wow.loot = {}
  R:Start(ITEM)
  wow.roll("Bob", 90)
  R:FinishNow()
  eq(O:Get("Bob"), 1, "rolled from the bags: counts at the win")
  got("Bob", ITEM)
  eq(O:Get("Bob"), 1)
  done()
end)

test("only the master looter counts and changes them", function()
  zg(true)
  O:DB().n.Bob = 1
  wow.lootMasterPartyID = 1
  ok(not O:Active())
  R:Start(ITEM)   -- (the raid leader may still roll: without the +1s)
  wow.roll("Bob", 90) wow.roll("Alice", 40)
  R:FinishNow()
  eq(R.result.winners[1].name, "Bob")
  done()
end)

test("kept through a break; from zero in another raid or hours later", function()
  zg(true)
  O:Touch()
  O:DB().n.Bob = 2
  O:Touch()
  eq(O:Get("Bob"), 2)
  wow.zone = "Ruins of Ahn'Qiraj"
  O:Touch()
  eq(O:Get("Bob"), 0, "another raid")
  O:DB().n.Bob = 2
  O:DB().at = time() - O.RESET_AFTER - 10
  O:Touch()
  eq(O:Get("Bob"), 0, "the next raid night")
  done()
end)

test("the menu: undo the last, one more, one off, reset", function()
  zg(true)
  O:Add("Bob", ITEM)
  local owner = CreateFrame("Button", nil, UIParent)
  local menu
  local open = UI.OpenMenu
  UI.OpenMenu = function(...) menu = open(unpack(arg)) return menu end
  local function click(pat)
    for _, r in ipairs(menu.rows) do
      if r:IsShown() and string.find(r.label:GetText() or "", pat) then
        this = r r:GetScript("OnClick")() return r
      end
    end
    local all = {} for _, r in ipairs(menu.rows) do table.insert(all, tostring(r:IsShown()) .. "=" .. tostring(r.label:GetText())) end
    error("no " .. pat .. " in " .. table.concat(all, " / "))
  end
  local function pick(pat) O:Menu(owner) return click(pat) end
  pick("Undo the Last: Bob")
  eq(O:Get("Bob"), 0)
  pick("^Bob") click("Add One")
  eq(O:Get("Bob"), 1, "by hand")
  pick("^Bob") click("Add One")
  pick("^Bob") click("Take One Off")
  eq(O:Get("Bob"), 1)
  O:Set("Bob", 2)
  local r = pick("Reset Everyone")
  eq(O:Get("Bob"), 2, "asks first")
  this = r r:GetScript("OnClick")()
  eq(O:Get("Bob"), 0)
  UI.OpenMenu = open
  done()
end)

test("the raiders' popup ranks by the +1s it is sent; the roll window shows them", function()
  zg(true)
  O:DB().n.Bob = 1
  R:Start(ITEM)
  wow.roll("Bob", 90)
  local sent
  for _, m in ipairs(wow.addon) do if string.find(m[2], "^ROLL;R;Bob;90;MS;90;1$") then sent = true end end
  ok(sent, "the +1 goes with the roll")
  wow.roll("Alice", 20)
  eq(P.ranked(P.cur.rolls)[1].name, "Alice")
  ok(string.find(R.frame.lines[2]:GetText(), "Bob.*MS %+1"), R.frame.lines[2]:GetText())
  R:Cancel()
  done()
end)

test("Loot Master Tools: the tick, and the +1s button only for the master looter", function()
  zg(nil)
  UI:Open("softres")
  local pg = UI.pages.softres
  pg:ShowView("setup") pg:Refresh()
  local p = pg.setup
  ok(not p.plusOne:GetChecked()) ok(not p.ones:IsShown())
  this = p.plusOne p.plusOne:SetChecked(1) p.plusOne:GetScript("OnClick")()
  ok(O:Enabled()) ok(p.ones:IsShown()) ok(p.ones.enabledState ~= false)
  wow.lootMasterPartyID = 1
  p:Refresh()
  eq(p.ones.enabledState, false)
  pg:ShowView("reserve")
  UI.frame:Hide()
  done()
end)

runTests()
