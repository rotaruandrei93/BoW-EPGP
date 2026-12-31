-- The ForeverUI look (Settings > Windows > Look): the Blizzard look's
-- layout in the pictures of the ForeverUI addon, only while it is loaded.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local UI, A = sepgp_ui, sepgp_anim
local FV = "^Interface\\AddOns\\ForeverUI\\art\\"
local there = nil
IsAddOnLoaded = function(n) if n == "ForeverUI" then return there end return nil end
local function pick(theme)
  A:SetPref("theme", theme)
  UI.blizzLatched, UI.foreverLatched, UI.gameArt = nil, nil, nil
end
local function forever(tx) return string.find(tx and tx.__tex or "", FV) and true or false end

test("without ForeverUI loaded: the Blizzard look instead", function()
  there = nil
  pick("forever")
  ok(UI.Blizz() and not UI.Forever(), "the Blizzard look")
  eq(UI.LookName(), "blizzard")
  eq(UI.SlotArt(), "Interface\\Buttons\\UI-Quickslot2")
end)

test("the other looks don't use it, even with ForeverUI there", function()
  there = 1
  pick("blizzard")
  ok(UI.Blizz() and not UI.Forever(), "Blizzard") eq(UI.LookName(), "blizzard")
  pick("modern")
  ok(not UI.Blizz() and not UI.Forever(), "Modern") eq(UI.LookName(), "modern")
end)

test("with it: the window, its tabs, side menu, switches, dropdowns and close button in its art", function()
  there = 1
  pick("forever")
  ok(UI.Blizz() and UI.Forever() and UI.GameArt(), "on, laid out as the Blizzard look")
  eq(UI.LookName(), "forever")
  setup({ { "Brannoc", 4, "{300:100}" }, { "Grumli", 4, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 }, { "Grumli", 60, 1 } })
  UI:Open("standings")
  local n = 0
  for _, r in ipairs({ UI.frame.blzMetal:GetRegions() }) do ok(forever(r), r.__tex) n = n + 1 end
  ok(n >= 8, "four corners and four sides")
  ok(forever(UI.frame.blzTiles[1]), "its stone")
  ok(UI.frame.foreverKeep, "ForeverUI's own skinner leaves the window alone")
  ok(forever(UI.groupButtons.raid.tabOn[1]) and UI.groupButtons.raid.tabOn[1].__shown, "the tabs under the window")
  local nav = UI.tabButtons.standings
  ok(forever(nav.blzBg) and forever(nav.blzSel) and nav.blzSel.__shown, "the side menu, the picked one lit")
  local sw = UI.pages.standings.seg.btns[UI.pages.standings.seg.current]
  ok(forever(sw.blzTabOn.parts[1]) and sw.blzTabOn:IsShown() and not sw.blzTabOff:IsShown(), "a switch, the picked one open")
  local d = UI.kit.dropdown(UI.frame, 120, function() return {} end, function() end)
  ok(forever(d.arrow) and forever(d.blzArt[1]) and forever(d.blzGlow), "a dropdown")
  d:SetEnabledState(false)
  eq(d.arrow.__tc[3], UI.forever.PIC.ddDisabled[4])
  local c = UI.kit.checkbox(UI.frame, "x")
  ok(forever(c.rim) and forever(c.tick), "a tick box")
end)

test("a long menu's scroll thumb, its ends hidden with it", function()
  local items = {}
  for i = 1, 60 do table.insert(items, { text = "Row " .. i, func = function() end }) end
  local m = UI:OpenMenu(UI.frame, items, 160)
  ok(m.sbar and forever(m.sbar) and m.sbar.caps[1].__shown, "the thumb and its ends")
  UI:OpenMenu(UI.closeBtn, { { text = "One", func = function() end } }, 160)
  ok(not m.sbar.__shown and not m.sbar.caps[1].__shown and not m.sbar.caps[2].__shown, "gone in a short one")
  UI:CloseMenu()
end)

test("every page, the bid, roll and loot windows open in it", function()
  for key in pairs(UI.tabButtons) do
    local okP, err = pcall(function() UI:Open(key) end)
    ok(okP, key .. ": " .. tostring(err))
  end
  for _, fn in ipairs({ function() sepgp_lootWin:Preview() sepgp_lootWin:Refresh() end,
    function() sepgp:CreateBidPopup()
      sepgp:ShowBidPopup("|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r", "[Ashkandi]", "50", "Officer") end }) do
    local okP, err = pcall(fn)
    ok(okP, tostring(err))
  end
  -- the bid window: the classic roll frame in ForeverUI's art
  local f = sepgp:CreateBidPopup()
  eq(f.mode, "roll")
  local r = f.roll
  ok(f.blzBar:IsShown() and f.blzBar.metal:IsShown(), "its title bar")
  ok(f.closeBtn.__shown ~= false and f.closeBtn:GetFrameLevel() ~= nil, "a close button")
  this = f.closeBtn f.closeBtn:GetScript("OnClick")()
  ok(not f:IsShown(), "closes it") f:Show()
  ok(forever(r.dragon) and r.dragon.__shown ~= false, "its dragon")
  -- a picture the ForeverUI installed doesn't have: the game's stays
  local P = UI.forever.PIC
  P.gone = { "hud\\gone", 0, 1, 0, 1 }
  wow.missing["Interface\\AddOns\\ForeverUI\\art\\hud\\gone"] = true
  ok(not UI.forever.Has("gone") and UI.forever.Has("drake"), "told apart")
  P.gone = nil
  ok(r.dragon.__tc[1] > r.dragon.__tc[2], "turned over, round the icon")
  ok(r.itemBox.shown and not r.rim, "the item in its box, no game bar border")
  ok(forever(r.itemBox.rim.foreverBorder.TOPLEFT) and sepgp_lootWin.frame.rowBox.edge.foreverBorder, "in the bronze border")
  ok(not r.bidBox.shown, "no bids: no box for them")
  sepgp.bids_main = { { "Brannoc", "Warrior", 10, 5, 2 } }
  sepgp:UpdateBidPopupList()
  ok(r.bidBox.shown, "the bids in theirs")
  local bp = { r.bidBox.rim:GetPoint(2) }
  ok(-bp[5] < f.__h - 8, "inside the window")
  sepgp.bids_main = {}
  sepgp:UpdateBidPopupList()
  ok(not r.bidBox.shown, "gone with the last bid")
  ok(f.blzMetal.__shown ~= false, "the bronze frame stays")
  -- the buttons: up, held down, greyed out
  local b = f.bidButtons[1]
  ok(string.find(b.blzUp.parts[1].__tex, "128%-redbutton%-left%-c60"), "red in a bronze rim")
  ok(string.find(b.blzDown.parts[2].__tex, "pressed"), "pressed")
  local take = sepgp_lootWin.frame.take
  take:SetEnabledState(false)
  ok(string.find(take.blzUp.parts[3].__tex, "right%-disabled"), "disabled")
  take:SetEnabledState(true)
  ok(not string.find(take.blzUp.parts[3].__tex, "disabled"), "and back")
  -- the countdown: the fill is cut off, not squeezed; red at the end
  local bar = f.timerFill
  bar:SetProgress(1)
  local full = bar.fill.__tc[2] - bar.fill.__tc[1]
  bar:SetProgress(0.5)
  ok(forever(bar.fill) and math.abs((bar.fill.__tc[2] - bar.fill.__tc[1]) / full - 0.5) < 0.01, "half of it")
  bar:SetColor(1, 0.3, 0.3)
  ok(string.find(bar.fill.__tex, "interrupted"), "red")
  bar:SetColor(1, 0.82, 0)
  ok(string.find(bar.fill.__tex, "standard"), "gold again")
  -- the window's title on the main menu's header
  ok(forever(UI.blzPlate.foreverHead[1]) and UI.blzTitle:GetParent() == UI.blzPlate, "the header")
  local row = sepgp_lootWin.frame.rows[1]
  ok(forever(row.slot) and not row.iconFrame.__shown, "an item's colour on its slot, no square behind")
  row.iconFrame:SetVertexColor(1, 0, 0, 1)
  ok(row.slot.__vcolor[1] > row.slot.__vcolor[2], "tinted")
end)

test("it moves as the Modern look does; the Blizzard look stays still", function()
  there = 1
  local fps = GetFramerate
  GetFramerate = function() return 60 end
  A:SetOff(false)
  pick("blizzard")
  ok(UI.Still() and not A:Enabled(), "Blizzard: still")
  pick("forever")
  ok(not UI.Still() and A:Enabled() and A:On("windows"), "on")
  UI.pages.prefs = nil
  UI:ShowTab("prefs")
  ok(UI.pages.prefs.sectionButtons.anim.__shown and not UI.pages.prefs.sectionButtons.dock.__shown, "Settings > Animations")
  -- the bid window's bronze pulses red, and is itself again after
  local f = sepgp:CreateBidPopup()
  f:Show()
  sepgp:SetBidPopupUrgent(true)
  ok(A:Busy(f, "urgent"), "pulsing")
  for i = 1, 4 do A:Step(0.05) end
  local piece = f.blzMetal:GetRegions()
  ok(piece.__vcolor[1] == 1 and piece.__vcolor[2] < 0.9, "red")
  sepgp:SetBidPopupUrgent(false)
  eq(piece.__vcolor[2], 1)
  -- every page and popup with it on, all of it played: no errors
  local bad = {}
  local rec = sepgp_diag.Record
  sepgp_diag.Record = function(_, e) table.insert(bad, tostring(e)) end
  local played = 0
  for k in pairs(UI.pages) do
    UI:Open(k)
    if next(A.tweens) or next(A.loops) then played = played + 1 end
    for i = 1, 25 do A:Step(0.1) end
  end
  ok(played > 5, "pages move: " .. played)
  sepgp:ShowBidPopup("|cffa335ee|Hitem:16901:0:0:0|h[Stormrage Legguards]|h|r", "Stormrage Legguards", 50, "Officer")
  for i = 1, 25 do A:Step(0.1) end
  eq(piece.__vcolor[1], 1) eq(piece.__vcolor[3], 1)
  sepgp_diag.Record = rec
  eq(bad[1], nil)
  UI.frame:Hide()
  A:SetOff(true)
  ok(not A:Enabled(), "and off when switched off")
  GetFramerate = fps
end)

test("Settings offers it while ForeverUI is there, or while it is picked", function()
  local function offered()
    UI.pages.prefs = nil
    UI:ShowTab("prefs")
    for _, ch in ipairs(UI.pages.prefs.themePick.choices()) do if ch.value == "forever" then return true end end
    return false
  end
  there = 1
  A:SetPref("theme", "blizzard")
  ok(offered(), "there")
  there = nil
  A:SetPref("theme", "forever")
  ok(offered(), "picked, though not there")
  A:SetPref("theme", "blizzard")
  ok(not offered(), "neither")
end)

runTests()
