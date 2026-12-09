-- The bid window: costs on the buttons, bidding folds the buttons into a
-- "Your bid" box with your place in line, and the master looter's award box.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local function click(b)
  this, arg1 = b, "LeftButton"
  b.__scripts.OnClick()
end
local function whispers()
  local out = {}
  for _, c in ipairs(wow.chat) do
    if c[1] == "WHISPER" then table.insert(out, c[2] .. ">" .. tostring(c[3])) end
  end
  return table.concat(out, ",")
end
local function listText(f)
  local out = {}
  for i = 1, f.listRowCount do
    local r = f.listRows[i]
    if r.isHead then table.insert(out, "#" .. (r.head:GetText() or ""))
    else table.insert(out, (r.num:GetText() or "") .. " " .. (r.name:GetText() or "") .. " " .. (r.pr:GetText() or "")) end
  end
  return table.concat(out, "\n")
end

local ME
local function open(name, gp)
  setup({ { "Brannoc", 4, "{300:100}" }, { "Grumli", 4, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 }, { "Grumli", 60, 1 } })
  sepgp_discount = 0.25
  ME = sepgp._playerName or UnitName("player")
  bids()
  wow.chat = {}
  sepgp:ShowBidPopup("|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r", name or "[Ashkandi]", gp or "50", "Lootmaster")
  return sepgp:CreateBidPopup()
end

test("the window shows the item, the costs, and the costs on the buttons", function()
  local f = open()
  ok(f:IsShown(), "window shown")
  eq(f.itemName:GetText(), "[Ashkandi]")
  ok(string.find(f.gpText:GetText(), "MS / FLEX |cffffd10050 GP|r", 1, true), "MS/FLEX cost")
  ok(string.find(f.gpText:GetText(), "OS |cffffd10012 GP|r", 1, true), "OS cost uses the guild's discount")
  eq(f.bidButtons[1].cost:GetText(), "50 GP", "MS button")
  eq(f.bidButtons[3].cost:GetText(), "12 GP", "OS button")
  eq(f.bidButtons[4].cost:GetText(), "0 GP", "TM button")
  ok(f.buttonBar:IsShown(), "buttons shown")
  ok(not f.yourBid:IsShown(), "no bid yet")
  ok(string.find(f.statusText:GetText(), "No bids yet"), "hint when nobody bid")
end)

test("several copies are read from the name", function()
  local f = open("[Ashkandi] x2")
  eq(f.copies, 2)
  ok(string.find(f.itemSub:GetText(), "2 copies"), "copies shown under the name")
end)

test("bidding whispers the master looter and folds the buttons into Your bid", function()
  local f = open()
  click(f.bidButtons[1])
  eq(whispers(), "MS>Lootmaster")
  ok(not f.buttonBar:IsShown(), "buttons folded")
  ok(f.yourBid:IsShown(), "Your bid shown")
  ok(string.find(f.yourBid.bid:GetText(), "MS"), "says MS")
  eq(f.yourBid.place:GetText(), "Waiting for the master looter")
end)

test("a wrapped info line pushes the rest down instead of running into it", function()
  local f = open()
  click(f.bidButtons[1])
  local function top(frame) local _, _, _, _, y = frame:GetPoint(1) return -y end
  f.prText:SetText("PR 15.09")
  f.prText.GetHeight = function() return 12 end
  sepgp:LayoutBidPopup()
  local oneLine = top(f.yourBid)
  f.prText.GetHeight = function() return 24 end   -- wraps onto a second line
  sepgp:LayoutBidPopup()
  eq(top(f.yourBid) - oneLine, 12, "Your bid box moved down by the extra line")
  -- the client says one line (its sizes come back small at UI scale 0.64),
  -- but the text is far too long for one: counted from its length
  f.prText:SetText("Your PR 15.09 |cffa8a8a8if you win:|r MS / FLEX 5.89  ·  OS 10.98 and then some more words to wrap")
  f.prText.GetHeight = function() return 12 end
  f.prText.GetStringWidth = function() return 200 end
  sepgp:LayoutBidPopup()
  ok(top(f.yourBid) - oneLine >= 12, "a long line still pushes the box down (" .. (top(f.yourBid) - oneLine) .. ")")
  local boxH
  f.yourBid.SetHeight = function(_, h) boxH = h end
  f.yourBid.place.GetHeight = function() return 24 end
  sepgp:LayoutBidPopup()
  ok(boxH and boxH >= 22 + 24, "Your bid box grows with a two-line status (" .. tostring(boxH) .. ")")
end)

test("the list is grouped in winning order and shows your place in line", function()
  local f = open()
  click(f.bidButtons[1])
  sepgp.bids_main = { { "Grumli", "Warrior", 100, 50, 2 }, { ME, "Warrior", 1, 1, 2.95 }, { "Brannoc", "Warrior", 1, 1, 3.15 } }
  sepgp.bids_off = { { "Thalrin", "Rogue", 1, 1, 2.63 } }
  sepgp.bids_tm = { { "Veyra", "Warlock" } }
  sepgp:UpdateBidPopupList()
  local t = listText(f)
  ok(string.find(t, "^#|cffff5a5aMS  3|r\n1 .-Brannoc.- PR 3.15\n2 .-" .. ME .. ".-%(you%).- PR 2.95\n3 .-Grumli.- PR 2.00\n#|cff44cc66OS  1|r\n4 .-Thalrin.- PR 2.63\n#|cff33ddddTM  1|r\n .-Veyra.- roll$"), t)
  eq(f.listRows[2].tag:GetText(), "leading", "the winner is marked")
  ok(f.listRows[3].bg:IsShown(), "your row is highlighted")
  eq(f.yourBid.place:GetText(), "2nd in line, behind Brannoc")
end)

test("Change brings the buttons back; a new bid sends PASS first", function()
  local f = open()
  click(f.bidButtons[1])
  click(f.yourBid.change)
  ok(f.buttonBar:IsShown(), "buttons back")
  click(f.bidButtons[2])
  eq(whispers(), "MS>Lootmaster,PASS>Lootmaster,FLEX>Lootmaster")
  ok(string.find(f.yourBid.bid:GetText(), "FLEX"), "now FLEX")
end)

test("PASS withdraws and closes the window", function()
  local f = open()
  click(f.bidButtons[5])
  eq(whispers(), "PASS>Lootmaster")
  ok(not f:IsShown(), "closed")
end)

test("when bidding closes, the buttons and Change go away", function()
  local f = open()
  click(f.bidButtons[4])
  sepgp:StartBidTimer(20)
  wow.advance(1)
  eq(f.timerText:GetText(), "19 s")
  sepgp:StopBidTimer("Closed")
  eq(f.timerText:GetText(), "closed")
  ok(not f.buttonBar:IsShown(), "no buttons")
  ok(not f.yourBid.change:IsShown(), "no Change")
  eq(f.statusText:GetText(), "Bidding closed.")
end)

test("master looter: award box with the winner, the cost and who is next", function()
  local f = open()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp.bid_item = { link = "item:19364:0:0:0", linkFull = "[Ashkandi]", name = "[Ashkandi]", price = 50, off_price = 12, copies = 1 }
  bids({ { "Grumli", "Warrior", 100, 50, 2 }, { "Brannoc", "Warrior", 300, 100, 3.15 } })
  sepgp:OnBidCountdownEnd()
  local sec = f.awardSection
  ok(sec and sec:IsShown(), "award box shown")
  ok(string.find(sec.rows[1]:GetText(), "Winner: .-Brannoc.-MS.-PR 3.15"), sec.rows[1]:GetText())
  ok(string.find(sec.rows[2]:GetText(), "Award charges.-50 GP"), sec.rows[2]:GetText())
  ok(string.find(sec.rows[3]:GetText(), "Next in line: Grumli %(MS, PR 2.00%)"), sec.rows[3]:GetText())
  ok(not f.buttonBar:IsShown(), "no bid buttons for the master looter now")
  eq(sec.award.label:GetText(), "Award")
  eq(sec.reopen.label:GetText(), "Reopen")
  eq(sec.cancel.label:GetText(), "Cancel")
  click(sec.cancel)
  ok(wow.said("Bid cancelled: %[Ashkandi%]"), "cancel announced")
  ok(not sec:IsShown(), "award box gone")
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

test("award box: a row that wraps pushes the next one down", function()
  local f = open()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp.bid_item = { link = "item:19364:0:0:0", linkFull = "[Ashkandi]", name = "[Ashkandi]", price = 50, off_price = 12, copies = 1 }
  bids({ { "Grumli", "Warrior", 100, 50, 2 }, { "Brannoc", "Warrior", 300, 100, 3.15 } })
  local function top(frame) local _, _, _, _, y = frame:GetPoint(1) return -y end
  sepgp:OnBidCountdownEnd()
  local sec = f.awardSection
  local gap = top(sec.rows[2]) - top(sec.rows[1])
  eq(gap, 15, "one line apart")
  sec.rows[1].GetHeight = function() return 24 end   -- the winner line wraps
  sepgp:OnBidCountdownEnd()
  ok(top(sec.rows[2]) - top(sec.rows[1]) >= 27, "two lines apart: " .. (top(sec.rows[2]) - top(sec.rows[1])))
  click(sec.cancel)
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

runTests()
