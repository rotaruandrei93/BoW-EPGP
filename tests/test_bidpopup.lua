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

test("master looter: award box, a ranked board with the winner lit, Give to", function()
  local f = open()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp.bid_item = { link = "item:19364:0:0:0", linkFull = "[Ashkandi]", name = "[Ashkandi]", price = 50, off_price = 12, copies = 1 }
  bids({ { "Grumli", "Warrior", 100, 50, 2 }, { "Brannoc", "Warrior", 300, 100, 3.15 } })
  sepgp:OnBidCountdownEnd()
  local sec = f.awardSection
  ok(sec and sec:IsShown(), "award box shown")
  ok(string.find(sec.head:GetText(), "BIDDING CLOSED.-2 bids"), sec.head:GetText())
  local b1, b2 = sec.board[1], sec.board[2]
  ok(b1:IsShown() and b2:IsShown() and not sec.board[3]:IsShown(), "two rows on the board")
  ok(string.find(b1.name:GetText(), "Brannoc") and string.find(b1.tag:GetText(), "MS") and string.find(b1.pr:GetText(), "3.15"), "1st: Brannoc MS 3.15")
  ok(b1.winnerRow and b1.edge:IsShown(), "the winner is lit")
  ok(string.find(b2.name:GetText(), "Grumli") and string.find(b2.pr:GetText(), "2.00") and not b2.winnerRow, "2nd: Grumli")
  ok(string.find(sec.rows[1]:GetText(), "Top bid:.-Brannoc.-pays.-50 GP"), sec.rows[1]:GetText())
  ok(not f.listRows[1]:IsShown(), "the bid list steps aside for the board")
  ok(not f.buttonBar:IsShown(), "no bid buttons for the master looter now")
  eq(sec.award.label:GetText(), "Give to...")
  eq(sec.reopen.label:GetText(), "Reopen")
  eq(sec.cancel.label:GetText(), "Cancel")
  ok(sec.hint:IsShown(), "the click-another-row hint")
  -- every text on the board has a width and truncates: nothing spills
  for _, r in ipairs({ b1, b2 }) do
    for _, fs in ipairs({ r.num, r.name, r.tag, r.pr, r.after }) do
      ok(fs.sepgpTruncates and fs:GetWidth() > 0, "bounded text")
    end
  end
  -- a click on another bidder gives it to them instead
  click(b2)
  ok(wow.said("Winner changed %[Ashkandi%]: Grumli %(MS, PR 2.00%)"), "the change is announced")
  ok(sec.board[2].winnerRow and not sec.board[1].winnerRow, "Grumli lit now")
  ok(string.find(sec.rows[1]:GetText(), "Grumli"), "the line follows")
  local plan = sepgp:analyzeLootResolution(sepgp._awardInfo.data)
  eq(plan.winner.name, "Grumli")
  eq(plan.winner.gpCost, 50)
  -- and back to the top bid
  click(sec.board[1])
  eq(sec.award.label:GetText(), "Give to...")
  eq(sepgp:analyzeLootResolution(sepgp._awardInfo.data).winner.name, "Brannoc")
  click(b2)
  click(sec.cancel)
  ok(wow.said("Bid cancelled: %[Ashkandi%]"), "cancel announced")
  ok(not sec:IsShown(), "award box gone")
  eq(sepgp._awardPick, nil, "the pick is forgotten")
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

test("award box: a line that wraps pushes the next one down", function()
  local f = open()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp.bid_item = { link = "item:19364:0:0:0", linkFull = "[Ashkandi]", name = "[Ashkandi]", price = 50, off_price = 12, copies = 1 }
  bids({ { "Grumli", "Warrior", 100, 50, 2 }, { "Brannoc", "Warrior", 300, 100, 3.15 } })
  sepgp.bid_wants = { Zed = true }
  local function top(frame) local _, _, _, _, y = frame:GetPoint(1) return -y end
  sepgp:OnBidCountdownEnd()
  local sec = f.awardSection
  ok(string.find(sec.rows[2]:GetText(), "On wishlists, no bid: Zed"), sec.rows[2]:GetText())
  local gap = top(sec.rows[2]) - top(sec.rows[1])
  eq(gap, 15, "one line apart")
  sec.rows[1].GetHeight = function() return 24 end   -- the summary line wraps
  sepgp:OnBidCountdownEnd()
  ok(top(sec.rows[2]) - top(sec.rows[1]) >= 27, "two lines apart: " .. (top(sec.rows[2]) - top(sec.rows[1])))
  click(sec.cancel)
  sepgp.bid_wants = nil
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

-- the mock keeps no sizes: remember them on the window
local function sized(f)
  f.SetWidth = function(self, w) self.w = w end
  f.GetWidth = function(self) return self.w or 300 end
  f.SetHeight = function(self, h) self.h = h end
  f.GetHeight = function(self) return self.h or 200 end
  return f
end

test("styles: Compact drops the info lines and the list; Slim is one bar", function()
  local f = sized(open())
  sepgp.bids_main = { { "Grumli", "Warrior", 100, 50, 2 } }
  sepgp:UpdateBidPopupList()
  ok(f.listRows[1]:IsShown(), "Normal: the bid list")
  ok(f.prText:IsShown(), "Normal: your PR line")
  local normalH = f:GetHeight()
  sepgp_anim:SetPref("bidStyle", "compact")
  sepgp:UpdateBidPopupList()
  ok(not f.listRows[1]:IsShown(), "Compact: no list")
  ok(not f.prText:IsShown() and not f.historyText:IsShown(), "Compact: no info lines")
  ok(f.buttonBar:IsShown(), "Compact: the buttons")
  -- Slim: one bar, wide and short, the five buttons with bare costs
  sepgp_anim:SetPref("bidStyle", "slim")
  sepgp:UpdateBidPopupList()
  eq(f.mode, "slim")
  ok(f:GetWidth() > 500 and f:GetHeight() < 50, "a bar: " .. f:GetWidth() .. "x" .. f:GetHeight())
  ok(not f.title:IsShown() and not f.gpText:IsShown(), "no header or cost line")
  ok(f.buttonBar:IsShown(), "buttons")
  eq(f.bidButtons[1].cost:GetText(), "50")
  eq(f.bidButtons[5].cost:GetText(), "")
  ok(string.find(f.slimInfo:GetText(), "MS/FLEX .-50.-OS .-12"), f.slimInfo:GetText())
  -- bid: the button lights up and stays; another click changes it
  click(f.bidButtons[1])
  ok(f.buttonBar:IsShown(), "buttons stay after a bid")
  ok(not f.yourBid:IsShown(), "no Your bid box")
  ok(string.find(f.slimInfo:GetText(), "MS.- · "), f.slimInfo:GetText())
  ok(f.bidButtons[1].bgc[1] > 0.2, "your bid lit")
  click(f.bidButtons[3])
  eq(whispers(), "MS>Lootmaster,PASS>Lootmaster,OS>Lootmaster")
  ok(f.bidButtons[1].bgc[1] < 0.1 and f.bidButtons[3].bgc[2] > 0.2, "OS lit now")
  sepgp:SetBidPopupClosed(true)
  ok(string.find(f.slimInfo:GetText(), "closed"), f.slimInfo:GetText())
  eq(f.bidButtons[1]:GetAlpha(), 0.4, "greyed out")
  -- back to Normal: everything where it was
  sepgp_anim:SetPref("bidStyle", "normal")
  sepgp:SetBidPopupClosed(false)
  eq(f.mode, "normal")
  eq(f:GetWidth(), 300)
  ok(f.title:IsShown() and f.gpText:IsShown(), "header back")
  eq(f.bidButtons[5].cost:GetText(), "withdraw")
  eq(f.bidButtons[1].cost:GetText(), "50 GP")
end)

test("docked in a wide, short chat panel: the award box is made short, not tiny", function()
  local f = open()
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  local panel = CreateFrame("Frame", "pfChatRight", UIParent)
  panel.GetLeft = function() return 1400 end
  panel.GetBottom = function() return 20 end
  panel.GetWidth = function() return 470 end
  panel.GetHeight = function() return 190 end
  pfUI = { chat = { right = panel } }
  sepgp_anim:SetPref("bidDock", "right")
  sepgp_anim:SetPref("bidDockStyle", "same")
  sepgp.bid_item = { link = "item:19364:0:0:0", linkFull = "[Ashkandi]", name = "[Ashkandi]", price = 50, off_price = 12, copies = 1 }
  bids()
  sepgp:PlaceBidPopup()
  sepgp:OnBidCountdownEnd()
  local sec = f.awardSection
  ok(f.docked, "docked") ok(sec and sec:IsShown(), "award box")
  ok(sec.selBank:IsShown(), "nobody bid: Bank / Disenchant")
  local _, rel = sec.award:GetPoint(1)
  ok(rel == sec.selDE, "Award on the same row as Bank / Disenchant")
  ok(not f.statusText:IsShown(), "no hint line")
  ok(f:GetHeight() * f:GetScale() <= 190, "inside the panel")
  ok(f.tightHead and not f.title:IsShown() and not f.gpText:IsShown() and not f.itemSub:IsShown(), "a one-row header")
  ok(f:GetHeight() < 160, "short: " .. f:GetHeight())
  ok(f:GetScale() > 1, "so it's bigger in the panel: " .. f:GetScale())
  sepgp_anim:SetPref("bidDock", "off")
  pfUI, pfChatRight = nil, nil
  click(sec.cancel)
  sepgp:PlaceBidPopup()
  eq(sec.w, 280, "free again: its own width")
  sepgp:ShowAwardWindow(sepgp._awardInfo or { rows = {}, list = {}, copies = 1 })
  ok(not f.tightHead and f.title:IsShown(), "free: the usual header")
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
end)

test("Slim: the master looter's award box still gets the full window", function()
  local f = open()
  sepgp_anim:SetPref("bidStyle", "slim")
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  sepgp.bid_item = { link = "item:19364:0:0:0", linkFull = "[Ashkandi]", name = "[Ashkandi]", price = 50, off_price = 12, copies = 1 }
  bids({ { "Grumli", "Warrior", 100, 50, 2 } })
  sepgp:OnBidCountdownEnd()
  ok(f.awardSection:IsShown(), "award box")
  eq(f.mode, "normal")
  click(f.awardSection.cancel)
  eq(f.mode, "slim", "a bar again")
  wow.lootMethod, wow.lootMasterPartyID = nil, nil
  sepgp_anim:SetPref("bidStyle", "normal")
end)

test("scale, and docking in a pfUI chat panel", function()
  local f = sized(open())
  f:Hide()
  sepgp_anim:SetPref("bidScale", 1.2)
  sepgp_anim:SetPref("uiScale", 0.8)
  sepgp_ui:ApplyScales()
  eq(f:GetScale(), 1.2, "bid window")
  sepgp_ui:Open("standings")
  eq(sepgp_ui.frame:GetScale(), 0.8, "main window")
  sepgp_ui.frame:Hide()
  -- dragged somewhere: kept the next time
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 50, -50)
  this = f f.__scripts.OnDragStart()
  f.__scripts.OnDragStop()
  f:ClearAllPoints()
  sepgp:PlaceBidPopup()
  local p, _, _, x = f:GetPoint(1)
  eq(p .. x, "TOPLEFT50")
  -- docked: at the bottom of pfUI's right chat panel, made smaller to fit
  local function at(fr, l, b, w, h)
    fr.GetLeft = function() return l end
    fr.GetBottom = function() return b end
    fr.GetWidth = function() return w end
    fr.GetHeight = function() return h end
    return fr
  end
  local panel = at(CreateFrame("Frame", "pfChatRight", UIParent), 700, 20, 240, 160)
  local bar = at(CreateFrame("Frame", "pfPanelRight", UIParent), 702, 22, 236, 17)
  pfUI = { chat = { right = panel }, panel = { right = bar } }
  sepgp_anim:SetPref("bidDock", "right")
  sepgp_anim:SetPref("bidDockStyle", "same")
  f.h = 100
  sepgp:PlaceBidPopup()
  local pt, rel, rp, x, y = f:GetPoint(1)
  -- anchored to the panel itself: works when pfUI hides it
  eq(pt .. rp, "BOTTOMBOTTOMLEFT") ok(rel == panel, "on the panel")
  ok(f.docked, "docked")
  local k = f:GetScale()
  ok(math.abs(k - 236 / 300) < 0.01, "fits the panel's width: " .. k)
  ok(math.abs(x * k - 120) < 0.01, "its middle")
  ok(math.abs(y * k - (17 + 3 + 2)) < 0.01, "above pfUI's info bar: " .. y * k)
  -- and as tall as the dock: the window fills it, what's inside at the top
  ok(f.dockFilled and math.abs(f.h * k - (160 - 20 - 4)) < 0.5, "fills the dock's height: " .. f.h * k)
  eq(f.contentH, 100, "its own height kept")
  sepgp:PlaceBidPopup()
  ok(math.abs(f:GetScale() - k) < 0.001, "placed again: the same size (not shrunk by its own filling)")
  -- docked: locked to the dock (the default)
  this = f f.__scripts.OnDragStart()
  ok(not f.dragging, "locked to the dock")
  -- unlocked: dragged while docked, moved from its dock spot, and kept
  sepgp_anim:SetPref("bidDockLock", false)
  f.GetLeft, f.GetBottom = function() return 100 end, function() return 10 end
  this = f f.__scripts.OnDragStart()
  f.GetLeft, f.GetBottom = function() return 80 end, function() return 60 end
  f.__scripts.OnDragStop()
  f.GetLeft, f.GetBottom = nil, nil
  ok(f.docked, "still docked")
  local x2, y2
  pt, rel, rp, x2, y2 = f:GetPoint(1)
  ok(rel == panel and math.abs((x2 - x) * k + 20 * k) < 0.01 and math.abs((y2 - y) * k - 50 * k) < 0.01,
    "moved with the drag: " .. (x2 - x) * k .. "," .. (y2 - y) * k)
  -- Put back in place: in its dock again
  sepgp:ResetBidPopupPlace()
  pt, rel, rp, x2, y2 = f:GetPoint(1)
  ok(math.abs(x2 - x) < 0.01 and math.abs(y2 - y) < 0.01, "back in the dock")
  -- locked again: the move is ignored, it sits in its dock
  sepgp_ui:State().bidDockShift = { right = { -20, 50 } }
  sepgp_anim:SetPref("bidDockLock", true)
  sepgp:PlaceBidPopup()
  pt, rel, rp, x2, y2 = f:GetPoint(1)
  ok(math.abs(x2 - x) < 0.01 and math.abs(y2 - y) < 0.01, "locked: in the dock")
  sepgp_ui:State().bidDockShift = nil
  sepgp_anim:SetPref("bidDockLock", false)
  -- locked: not dragged
  sepgp_anim:SetPref("bidLock", true)
  this = f f.__scripts.OnDragStart()
  ok(not f.dragging, "locked")
  sepgp_anim:SetPref("bidLock", false)
  sepgp_anim:SetPref("bidDockLock", true)
  -- taller than the dock: as tall as the dock instead
  local realH = f.GetHeight
  f.GetHeight = function() return 400 end
  f.dockFilled = nil -- (as a new layout would: the content is now 400 tall)
  local bw
  f.bidButtons[1].SetWidth = function(self, v) bw = v end
  sepgp:PlaceBidPopup()
  k = f:GetScale()
  ok(math.abs(k - (160 - 20 - 4) / 400) < 0.01, "fits its height: " .. k)
  -- and stretched to fill the dock's width: wider, the buttons too
  ok(math.abs(f.fw * k - (240 - 4)) < 1, "fills the width: " .. f.fw * k)
  ok(bw and bw > 52, "wider buttons: " .. tostring(bw))
  f.GetHeight = realH
  f.h = 100
  f.dockFilled = nil
  -- hidden (no chat in it, a meter there): docks all the same
  panel:Hide()
  sepgp:PlaceBidPopup()
  ok(f.docked, "hidden panel: docked all the same")
  -- a smaller share, at the top
  sepgp_anim:SetPref("bidDockSize", 0.5) sepgp_anim:SetPref("bidDockAlign", "top")
  sepgp:PlaceBidPopup()
  pt, rel, rp, x, y = f:GetPoint(1)
  k = f:GetScale()
  ok(math.abs(k - 116 / 300) < 0.01, "half its width: " .. k)
  eq(pt, "TOP") ok(math.abs(y * k - 158) < 0.01, "at its top: " .. y * k)
  sepgp_anim:SetPref("bidDockSize", 1) sepgp_anim:SetPref("bidDockAlign", "bottom")
  -- Compact while docked (the default for a dock)
  sepgp_anim:SetPref("bidDockStyle", "compact")
  eq(sepgp.BidStyle(), "compact")
  sepgp_anim:SetPref("bidDockStyle", "same")
  -- no chat panel at all: above pfUI's info bar on that side
  pfChatRight = nil
  pfUI = { panel = { right = bar } }
  local a = sepgp:BidDockArea()
  ok(a.anchor == bar and a.y == 20 and a.h == 180, "above the bar")
  -- My own spot (older versions) is gone: it floats
  pfUI = nil
  sepgp_anim:SetPref("bidDock", "custom")
  sepgp_ui:State().bidDockRect = { 100, 300, 320, 120 }
  sepgp:PlaceBidPopup()
  ok(not f.docked, "an own spot floats")
  sepgp_anim:SetPref("bidDock", "off")
  sepgp_ui:State().bidDockRect = nil
  sepgp:PlaceBidPopup()
  ok(not f.docked, "free")
  eq(f:GetScale(), 1.2)
  pfUI = nil
  sepgp:ResetBidPopupPlace()
  local p2, _, _, _, y2 = f:GetPoint(1)
  eq(p2 .. y2, "TOP-260", "back at the top")
end)

test("Settings: a sidebar of sections, for raiders too", function()
  wow.canEditOfficerNote = nil
  open()
  sepgp_ui:State().prefsSection = nil
  sepgp_ui:Open("prefs")
  local p = sepgp_ui.pages.prefs
  for _, k in ipairs({ "windows", "bid", "colors", "anim", "alerts", "sounds" }) do
    ok(p.sectionButtons[k] and p.sections[k], "section " .. k)
  end
  ok(p.sections.windows:IsShown() and not p.sections.bid:IsShown(), "Windows first")
  this = p.sectionButtons.bid p.sectionButtons.bid.__scripts.OnClick()
  ok(p.sections.bid:IsShown() and not p.sections.windows:IsShown(), "Bid window")
  eq(sepgp_ui:State().prefsSection, "bid", "remembered")
  eq(p.style.label:GetText(), "Normal")
  eq(p.popScale.valueText:GetText(), "100%")
  -- Docking: a pfUI panel needs pfUI; My own spot (older versions) is gone
  sepgp_anim:SetPref("bidDock", "right") p:Refresh()
  ok(string.find(p.dockText:GetText(), "needs pfUI"), "no pfUI: " .. p.dockText:GetText())
  ok(string.find(p.dockState:GetText(), "No dock found"), p.dockState:GetText())
  eq(p.dockLock:GetChecked() and true or false, true, "locked to the dock by default")
  sepgp_anim:SetPref("bidDock", "custom") p:Refresh()
  eq(sepgp_anim:Pref("bidDock"), "off", "own spot: floats")
  eq(p.dockStyle.label:GetText(), "Compact (fits a dock)")
  eq(p.dockSize.valueText:GetText(), "100% of its width")
  sepgp_anim:SetPref("bidDock", "off") p:Refresh()
  eq(p.dockSize:GetAlpha(), 0.4, "size greyed out")
  sepgp_anim:SetPref("bidStyle", "slim") p:Refresh()
  eq(p.style.label:GetText(), "Slim bar")
  ok(string.find(p.styleText:GetText(), "One bar"), p.styleText:GetText())
  -- Defaults puts them back
  sepgp_anim:SetPref("uiScale", 1.3) sepgp_ui:ApplyLook()
  this = p.previews.reset p.previews.reset.__scripts.OnClick()
  eq(sepgp_anim:Pref("bidStyle"), "normal")
  eq(sepgp_ui.frame:GetScale(), 1)
  sepgp_ui.frame:Hide()
  wow.canEditOfficerNote = 1
end)

-- the mock keeps no backdrop colours: remember them on the frame
local function colours(f)
  f.SetBackdropColor = function(self, r, g, b, a) self.bgc = { r, g, b, a } end
  f.SetBackdropBorderColor = function(self, r, g, b, a) self.bdc = { r, g, b, a } end
  return f
end

test("Colours: background, border and opacity on the windows", function()
  local f = colours(open())
  sepgp_ui:Create()
  local m = colours(sepgp_ui.frame)
  sepgp_anim:SetPref("bgColor", "slate")
  sepgp_anim:SetPref("borderColor", "gold")
  sepgp_anim:SetPref("winAlpha", 0.7)
  sepgp_anim:SetPref("popAlpha", 0.5)
  sepgp_ui:ApplyLook()
  eq(table.concat(m.bgc, ","), "0.04,0.05,0.1,0.7", "main window")
  eq(table.concat(m.bdc, ","), "0.62,0.5,0.16,1")
  eq(m.bgc[4], m.flatBg[4], "kept for the fade-in")
  eq(f.bgc[4], 0.5, "bid window: its own opacity")
  -- the bid window's border settles on the chosen colour, also after the
  -- red pulse of the last seconds
  sepgp:SetBidPopupUrgent(false)
  eq(table.concat(f.bdc, ","), "0.62,0.5,0.16,1")
  -- class colour, none, custom from the colour picker
  sepgp_anim:SetPref("borderColor", "none")
  eq(table.concat({ sepgp_ui:ThemeColor("border") }, ","), "0.04,0.05,0.1")
  local picked = {}
  ColorPickerFrame = { SetColorRGB = function(_, r, g, b) picked.start = { r, g, b } end,
    GetColorRGB = function() return 0.2, 0.3, 0.4 end, Show = function() picked.shown = true end,
    SetFrameStrata = function() end }
  local was = ShowUIPanel
  ShowUIPanel = function(frame) frame:Show() end
  sepgp_ui:PickColor("bg", "bgColor", "bgCustom", "slate")
  ok(picked.shown, "picker opened")
  ColorPickerFrame.func()
  eq(sepgp_anim:Pref("bgColor"), "custom")
  eq(m.bgc[1] .. "," .. m.bgc[2] .. "," .. m.bgc[3], "0.2,0.3,0.4", "custom colour on the window")
  -- Cancel: the colour from before
  sepgp_ui:PickColor("bg", "bgColor", "bgCustom", "slate")
  ColorPickerFrame.cancelFunc()
  eq(sepgp_anim:Pref("bgColor"), "slate")
  ColorPickerFrame, ShowUIPanel = nil, was
  sepgp_anim_prefs = nil
  sepgp_ui:ApplyLook()
  eq(m.bgc[4], 0.95, "defaults again")
end)

test("Sounds: one when the bid window pops up, if chosen", function()
  local f = open()
  f:Hide()
  local played = {}
  local psf, ps = PlaySoundFile, PlaySound
  PlaySoundFile = function(x) table.insert(played, x) end
  PlaySound = function(x) table.insert(played, x) end
  sepgp:ShowBidPopup("|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r", "[Ashkandi]", "50", "Lootmaster")
  eq(table.getn(played), 0, "off by default")
  f:Hide()
  sepgp_anim:SetPref("bidSound", "coins")
  sepgp:ShowBidPopup("|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r", "[Ashkandi]", "50", "Lootmaster")
  eq(played[1], "LOOTWINDOWCOINSOUND")
  -- not again for an update of the open window
  sepgp:ShowBidPopup("|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r", "[Ashkandi]", "50", "Lootmaster")
  eq(table.getn(played), 1)
  PlaySoundFile, PlaySound = psf, ps
  sepgp_anim:SetPref("bidSound", "off")
end)

test("where you'd stand: your place for each bid, then what would move you up", function()
  local f = open()
  wow.find("Officer").officernote = "{150:100}"          -- PR 1.5
  sepgp:rosterChanged()
  bids({ { "Brannoc", "Warrior", 300, 100, 3 } }, {}, { { "Grumli", "Warrior", 100, 50, 2 } })
  sepgp:UpdateBidPopupList()
  eq(f.standText:GetText(), "If you bid now: MS 2nd · FLEX 2nd · OS 3rd")
  -- I bid OS and the master looter counts it: 3rd, behind Grumli
  click(f.bidButtons[3])
  bids({ { "Brannoc", "Warrior", 300, 100, 3 } }, {}, { { "Grumli", "Warrior", 100, 50, 2 }, { ME, "Warrior", 150, 100, 1.5 } })
  sepgp:UpdateBidPopupList()
  eq(f.standText:GetText(), "51 more EP would put you ahead of Grumli · MS would be 2nd")
  ok(f.standText:IsShown(), "shown")
  -- winning: nothing to say
  bids({}, {}, { { ME, "Warrior", 150, 100, 1.5 } })
  sepgp:UpdateBidPopupList()
  eq(f.standText:GetText(), "")
  -- turned off in Settings
  sepgp_anim:SetPref("infoStand", false)
  bids({ { "Brannoc", "Warrior", 300, 100, 3 } })
  sepgp:UpdateBidPopupList()
  ok(not f.standText:IsShown(), "off")
  sepgp_anim:SetPref("infoStand", true)
end)

test("bid window at 150%: the countdown bar stays inside, and the button labels are set again", function()
  local f = sepgp:CreateBidPopup()
  local bar = f.timerFill
  -- the game gives the stretched bar's width in other units on a scaled window
  local realW = bar.GetWidth
  bar.GetWidth = function() return 448 end
  local fw = f:GetWidth()
  local fillW
  local sw = bar.fill.SetWidth
  bar.fill.SetWidth = function(self, v) fillW = v end
  bar:SetProgress(1)
  ok(fillW <= fw - 2 + 0.01, "fill " .. fillW .. " in a window of " .. fw)
  bar:SetProgress(0.5)
  ok(math.abs(fillW - (fw - 2) / 2) < 0.01, "half")
  bar.GetWidth, bar.fill.SetWidth = realW, sw
  -- a new scale: the labels are set again (else "FLE" for FLEX)
  local lbl = f.bidButtons[2].label
  lbl.GetParent = function() return f.bidButtons[2] end
  f.bidButtons[2].GetParent = function() return f.buttonBar end
  f.buttonBar.GetParent = function() return f end
  local sets = 0
  local st = lbl.SetText
  lbl.SetText = function(self, t) sets = sets + 1 return st(self, t) end
  sepgp_anim:SetPref("bidScale", 1.5)
  sepgp_ui:ApplyScales()
  ok(sets >= 2, "set again: " .. sets)
  eq(lbl:GetText(), "FLEX")
  sets = 0
  pfUI = nil sepgp_anim:SetPref("bidDock", "off")
  f.textScale = 1.5
  f.SetScale(f, 1) f.GetScale = function() return 0.8 end
  sepgp:PlaceBidPopup()
  ok(sets >= 2, "docked or scaled by the window: set again")
  f.GetScale = nil
  lbl.SetText, lbl.GetParent = st, nil
  sepgp_anim:SetPref("bidScale", 1)
  sepgp_ui:ApplyScales()
end)

test("a new scale (docked): the texts are set again a couple of frames later, the title and buttons have fixed widths", function()
  local f = open()
  local UI = sepgp_ui
  local resets, was = 0, UI.ResetTexts
  UI.ResetTexts = function(self, win) if win == f then resets = resets + 1 end end
  f.textScale = 0.5          -- as if it was drawn at another scale
  sepgp:PlaceBidPopup()
  eq(resets, 1, "right away")
  ok(f.resetter:IsShown(), "and once more later")
  wow.advance(0.3)
  eq(resets, 2, "a couple of frames later")
  ok(not f.resetter:IsShown(), "then done")
  UI.ResetTexts = was
  eq(f.title.__w, 72, "the title has room for BoW-EPGP")
  for _, b in ipairs(f.bidButtons) do
    ok((b.label.__w or 0) > 0 and (b.cost.__w or 0) > 0, "a fixed width: " .. b.keyword)
  end
  f:Hide()
end)

test("Settings: Loot, Calendar and Raid tools sections; Raid tools for officers only", function()
  wow.canEditOfficerNote = nil
  open()
  sepgp_ui:Open("prefs")
  local p = sepgp_ui.pages.prefs
  p:PaintSections()
  for _, k in ipairs({ "loot", "calendar", "raidtools" }) do
    ok(p.sectionButtons[k] and p.sections[k], "section " .. k)
  end
  ok(not p.sectionButtons.raidtools:IsShown(), "raiders don't see Raid tools")
  -- Loot: only for whoever gives loot out (officers, leader, master looter)
  local lm, rl = wow.lootMethod, wow.raidLeader
  wow.lootMethod, wow.raidLeader = "group", nil
  p:PaintSections()
  ok(not p.sectionButtons.loot:IsShown(), "a raider: no Loot section")
  local _, _, _, _, yCal = p.sectionButtons.calendar:GetPoint(1)
  local _, _, _, _, ySounds = p.sectionButtons.sounds:GetPoint(1)
  eq(ySounds - yCal, 30, "no gap where it was")
  wow.lootMethod, wow.lootMasterPartyID = "master", 0
  p:PaintSections()
  ok(p.sectionButtons.loot:IsShown(), "the master looter: Loot")
  wow.lootMethod, wow.lootMasterPartyID, wow.raidLeader = lm, nil, rl
  local byKey = {}
  for _, c in ipairs(p.opts) do byKey[c.key] = c end
  for _, k in ipairs({ "lootWindow", "rollAttach", "mlRollHere", "lootRoles",
      "versionNudge", "undoBar", "calReserved", "calIcons", "calLookup", "calWhisper", "srAutoLock", "srRemind", "srLateAsk", "inviteWhisper", "inviteOffline" }) do
    ok(byKey[k], "option " .. k)
    eq(sepgp_anim:Pref(k), true, k .. " on by default")
  end
  this = byKey.mlRollHere byKey.mlRollHere:SetChecked(false) byKey.mlRollHere.__scripts.OnClick()
  eq(sepgp_anim:Pref("mlRollHere"), false, "off")
  eq(table.getn(sepgp_rollsMod:MyButtons()), 0, "no own roll buttons")
  sepgp_anim:SetPref("mlRollHere", true)
  wow.canEditOfficerNote = true
  p:PaintSections()
  ok(p.sectionButtons.raidtools:IsShown(), "officers do")
  this = p.sectionButtons.raidtools p.sectionButtons.raidtools.__scripts.OnClick()
  ok(p.sections.raidtools:IsShown(), "Raid tools shown")
  wow.canEditOfficerNote = nil
  this = p.sectionButtons.windows p.sectionButtons.windows.__scripts.OnClick()
end)

runTests()
