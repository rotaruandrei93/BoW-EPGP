-- The first-time tour of the window (tour.lua)
dofile((arg[1] or ".") .. "/tests/lib.lua")

local T, UI = sepgp_tour, sepgp_ui
local function click(b) this = b b.__scripts.OnClick() end

test("a new character gets the tour the first time it opens the window, once", function()
  setup({})
  T.auto = nil
  sepgp_ui_state = {}
  wow.canEditOfficerNote = nil                         -- a raider
  UI:Open("wishlist")
  local f = T.frame
  ok(f and f:IsShown(), "shown")
  eq(UI.current, "wishlist", "stays on the tab it opened")
  eq(f.title:GetText(), "Welcome to BoW-EPGP")
  ok(not f.back:IsShown(), "no Back on the first step")
  -- Next: the Standings tab, marked
  click(f.next)
  eq(f.title:GetText(), "Standings")
  eq(UI.current, "standings")
  ok(f.mark:IsShown(), "the tab is marked")
  -- raiders don't get the officers' step
  local titles = {}
  for _ = 1, 10 do
    table.insert(titles, f.title:GetText())
    if f.next.label:GetText() == "Done" then break end
    click(f.next)
  end
  ok(not string.find(table.concat(titles, ","), "For officers"), table.concat(titles, ","))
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

test("officers get their step; Skip ends it; a character that used the window before isn't shown it", function()
  setup({})
  T.auto = nil
  sepgp_ui_state = { tab = "points" }                   -- used before
  T.frame:Hide()
  UI:Open()
  ok(not T.frame:IsShown(), "not for a known character")
  eq(UI:State().toured, true)
  UI.frame:Hide()
  -- from the menu
  T:Start()
  ok(T.frame:IsShown())
  local seen = false
  for _ = 1, 10 do
    if T.frame.title:GetText() == "For officers" then seen = true end
    if T.frame.next.label:GetText() == "Done" then break end
    click(T.frame.next)
  end
  ok(seen, "officers' step")
  T:Start()
  click(T.frame.skip)
  ok(not T.frame:IsShown(), "skipped")
  UI.frame:Hide()
end)

runTests()
