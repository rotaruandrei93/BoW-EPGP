-- The first-time tour for new members (tour.lua)
dofile((arg[1] or ".") .. "/tests/lib.lua")

local T, UI = sepgp_tour, sepgp_ui
local function click(b) this = b b.__scripts.OnClick() end
-- to the step with this title (at most 12 clicks)
local function to(title)
  for _ = 1, 12 do
    if T.frame.title:GetText() == sepgp_ui.Title(title) then return true end
    click(T.frame.next)
  end
end

test("a new character gets the tour the first time it opens the window, once", function()
  setup({})
  T.auto = nil
  sepgp_ui_state = {}
  wow.canEditOfficerNote = nil                         -- a raider
  UI:Open("wishlist")
  local f = T.frame
  ok(f and f:IsShown(), "shown")
  eq(UI.current, "wishlist", "stays on the page it opened")
  eq(f.title:GetText(), "Welcome to BoW-EPGP!")
  ok(not f.back:IsShown(), "no Back on the first step")
  ok(f.skip:IsShown(), "Skip on the first step")
  ok(not f.arrow:IsShown(), "nothing to point at yet")
  -- Next: your place in the Standings, marked, with an arrow
  click(f.next)
  eq(f.title:GetText(), "Your Place")
  eq(UI.current, "standings")
  ok(f.mark:IsShown(), "marked")
  ok(f.arrow:IsShown(), "an arrow to it")
  -- raiders don't get the officers' step
  local titles = {}
  for _ = 1, 12 do
    table.insert(titles, f.title:GetText())
    if f.next.label:GetText() == "Done" then break end
    click(f.next)
  end
  local seen = table.concat(titles, ",")
  ok(not string.find(seen, "For Officers"), seen)
  ok(string.find(seen, "Raid Sign%-Ups") and string.find(seen, "The Guild") and string.find(seen, "Minimap"), seen)
  ok(not f.skip:IsShown(), "no Skip on the last step")
  click(f.next)                                         -- Done
  ok(not f:IsShown(), "closed")
  eq(UI:State().toured, true)
  -- not again
  UI.frame:Hide()
  UI:Open("standings")
  ok(not f:IsShown(), "once")
  wow.canEditOfficerNote = 1
  UI.frame:Hide()
end)

test("the bidding step shows a sample bid window, and takes it away after", function()
  setup({})
  T.auto = nil
  T:Start()
  ok(to("Bidding on loot"), "the step")
  local pop = sepgp:CreateBidPopup()
  ok(pop:IsShown(), "a sample bid window")
  ok(string.find(pop.itemName:GetText() or "", "Choker"), pop.itemName:GetText())
  ok(T.frame.mark:IsShown(), "pointed at")
  click(T.frame.next)
  ok(not pop:IsShown(), "gone at the next step")
  click(T.frame.back)
  ok(pop:IsShown(), "back again")
  click(T.frame.skip)
  ok(not pop:IsShown(), "gone when the tour ends")
  -- not over a real bid
  sepgp._runningBid = true
  T:Start()
  to("Bidding on loot")
  ok(not pop:IsShown(), "no sample while a bid is open")
  ok(not T.frame.arrow:IsShown(), "nothing to point at")
  sepgp._runningBid = nil
  click(T.frame.skip)
  UI.frame:Hide()
end)

test("officers get their step; Skip ends it; a character that used the window before gets a hint once", function()
  setup({})
  T.auto = nil
  sepgp_ui_state = { tab = "points" }                   -- used before
  T.frame:Hide()
  local toasts = {}
  local toast0 = sepgp_fx.Toast
  sepgp_fx.Toast = function(_, msg) table.insert(toasts, msg) end
  UI:Open()
  ok(not T.frame:IsShown(), "no tour for a known character")
  eq(UI:State().toured, true)
  eq(table.getn(toasts), 1, "a hint")
  ok(string.find(toasts[1] or "", "Tour"), toasts[1])
  UI.frame:Hide()
  UI:Open()
  eq(table.getn(toasts), 1, "the hint once")
  sepgp_fx.Toast = toast0
  UI.frame:Hide()
  -- from the menu
  T:Start()
  ok(T.frame:IsShown())
  ok(to("For officers"), "officers' step")
  eq(UI.current, "points")
  T:Start()
  click(T.frame.skip)
  ok(not T.frame:IsShown(), "skipped")
  UI.frame:Hide()
end)

runTests()
