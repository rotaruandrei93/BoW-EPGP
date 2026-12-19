-- The Blizzard look (Settings > Windows > Look): the game's own frames,
-- buttons and tick boxes. Every page, the bid window and the loot window are
-- built in it without an error.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local UI, A = sepgp_ui, sepgp_anim
-- (read once a session, as after a reload with it picked)
A:SetPref("theme", "blizzard")
UI.blizzLatched = nil
ok(UI.Blizz(), "the Blizzard look is on")

local ITEM = "|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r"

test("the window: the iron frame; buttons, tick boxes and dropdowns the game's", function()
  setup({ { "Brannoc", 4, "{300:100}" }, { "Grumli", 4, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 }, { "Grumli", 60, 1 } })
  UI:Open("standings")
  local bd = UI.frame.__backdrop
  ok(bd and not bd.edgeFile and UI.frame.blzMetal, "the iron frame, no dialog border")
  ok(not UI.frame.rounded, "no rounded corners")
  ok(UI.frame.blzRock and UI.frame.flatBg[4] == 1, "solid: the dialog background on black, not see-through")
  -- the menus: the game's tabs under the window, the picked one active
  local raidTab = UI.groupButtons.raid
  local _, rel, rp = raidTab:GetPoint(1)
  eq(rel, UI.frame) eq(rp, "BOTTOMLEFT")
  ok(raidTab.tabOn[1].__shown and not raidTab.tabOff[1].__shown, "Raid's tab active")
  ok(UI.groupButtons.guild.tabOff[1].__shown, "Guild's not")
  ok(not raidTab.blzHl, "no panel-button glow on a tab's hover")
  local _, _, _, _, ty = raidTab:GetPoint(1)
  ok(ty == 6 and raidTab.tabIsOn, "the tabs flush under the window's border")
  ok(not UI.frame.blzInner, "one border")
  -- the side menu: the picked one on the blue bar
  ok(UI.tabButtons.standings.SetTabActive, "side menu as the game's filters")
  ok(string.find(UI.tabButtons.standings.blzBg.__tex or "", "FilterBg"), "each on the auction house filter's bar")
  -- the stone: our own, tiled
  ok(string.find(UI.frame.blzRock.__tex or "", "BoW%-EPGP\\Textures\\stone"), "our own stone, tiled")
  -- texts just inside the border moved in past it; the close button stays
  UI.BlizzInset(UI.frame) -- (the client runs it as the window shows)
  local fp = { UI.foot:GetPoint(1) }
  ok(fp[4] >= UI.BLZ_EDGE and fp[5] >= UI.BLZ_EDGE, "the footer clear of the thick border")
  -- the iron frame (our own art) round the window, no dialog border; the
  -- title band across the top, closed off by an iron bar, the close button
  -- in a section of its own at its end; the name on a plate over the top
  -- edge; the footer's band under an iron bar
  ok(UI.frame.blzMetal and UI.frame.blzMetal.T == 8, "the iron frame")
  ok(not UI.frame.__backdrop.edgeFile, "no dialog border")
  ok(not UI.frame.blzRim, "no rim")
  ok(UI.blzTitleBar and UI.blzTitleBar.metal and UI.blzTitleBar.closeBar, "the title band, its bars")
  eq(UI.blzTitle:GetText(), "BoW-EPGP")
  ok(UI.blzTitle:GetParent() == UI.blzPlate and UI.blzPlate.blzMetal, "the name on its plate")
  local pp = { UI.blzPlate:GetPoint(1) }
  ok(pp[1] == "TOP" and pp[5] > 0, "the plate over the top edge")
  ok(UI.blzFootBar, "the footer's bar")
  local cp = { UI.closeBtn:GetPoint(1) }
  eq(cp[2], UI.blzTitleBar)
  -- the switches on top: the Friends list's small tabs, the picked one open
  local seg = UI.pages.standings.seg
  local sw = seg.btns[seg.current]
  ok(string.find(sw.blzTabOn.parts[2].__tex or "", "HelpFrameTab%-Active"), "the game's tab art")
  ok(sw.blzTabOn:IsShown() and not sw.blzTabOff:IsShown(), "the picked one open")
  local other = seg.btns[seg.current == "alts" and "guild" or "alts"]
  ok(other.blzTabOff:IsShown() and not other.blzTabOn:IsShown(), "the others not")

  -- no modern motion
  ok(not A:Enabled(), "animations off")
  -- a button: the red panel button, pressed while held
  local b = UI.kit.primary(UI.frame, "Go", function() end)
  ok(b.blzUp and string.find(b.blzUp.parts[2].__tex or "", "UI%-Panel%-Button%-Up") and b.blzUp.parts[1].__w == 12, "panel button")
  this = b
  UI.Press(b, true)
  ok(b.blzDown:IsShown() and not b.blzUp:IsShown(), "pressed")
  UI.Press(b, false)
  ok(b.blzUp:IsShown(), "up again")
  b:SetEnabledState(false)
  ok(string.find(b.blzUp.parts[2].__tex, "Disabled"), "disabled")
  -- a tick box
  local c = UI.kit.checkbox(UI.frame, "Something", function() end)
  ok(string.find(c.rim.__tex or "", "UI%-CheckBox%-Up"), "the game's tick box")
  -- the accent: gold, whatever was picked
  A:SetPref("accent", "blue")
  eq(UI:Accent()[1], 1) eq(UI:Accent()[3], 0)
  A:SetPref("accent", "gold")
  -- a box: the tooltip's border; a grey edge in the game's light grey
  local box = CreateFrame("Frame", nil, UI.frame)
  UI.flat(box, 0.05, 0.05, 0.06, 1, 0.29, 0.29, 0.32)
  ok(string.find(box.__backdrop.edgeFile, "UI%-Tooltip%-Border"), "tooltip border")
  eq(box.__border[1], 0.7)
  -- a coloured edge keeps its hue
  box:SetBackdropBorderColor(0.5, 0.1, 0.1, 1)
  eq(box.__border[1], 1) ok(box.__border[2] < 0.3, "still red")
end)

test("every page opens in it", function()
  setup({ { "Brannoc", 4, "{300:100}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 } })
  UI:Open("standings")
  local keys = {}
  for k in pairs(UI.builders) do table.insert(keys, k) end
  table.sort(keys)
  for _, k in ipairs(keys) do
    local okS, err = pcall(function() UI:ShowTab(k) wow.advance(0.5) end)
    ok(okS, k .. ": " .. tostring(err))
  end
  -- a dropdown: the game's own (the label frame's art) with its arrow
  local d = UI.kit.dropdown and UI.kit.dropdown(UI.frame, 120, function() return {} end, function() end)
  if d then
    ok(d.blzArt and string.find(d.blzArt[2].__tex or "", "CharacterCreate%-LabelFrame"), "the game's dropdown art")
    ok(d.blzArt[1].__w and d.blzArt[1].__w < 25, "its ends kept")
    ok(string.find(d.arrow.__tex or "", "ScrollDown"), "the game's arrow")
  end
  -- Settings: the Look dropdown says which look is picked
  A:SetPref("theme", "blizzard")
  UI:ShowTab("prefs") UI.pages.prefs:Refresh()
  eq(UI.pages.prefs.themePick.label:GetText(), "Blizzard")
  ok(not UI.pages.prefs.themeReload.__shown, "no Reload Now: it's the look in use")
  A:SetPref("theme", "modern") UI.pages.prefs:Refresh()
  ok(UI.pages.prefs.themeReload.__shown, "Reload Now once another is picked")
  ok(not UI.pages.prefs.sectionButtons.colors.__shown, "no Colours section: the game's own colours")
  ok(not UI.pages.prefs.sectionButtons.anim.__shown and not UI.pages.prefs.sectionButtons.dock.__shown, "no Animations or Docking")
  local sec = UI.pages.prefs.sections.windows
  ok(not (sec.blzDepth and sec.blzDepth[1].__shown), "a section without a box has no shadow lines either")
  A:SetPref("bidDock", "chat")
  eq(A:Pref("bidDock"), "off")
  A:SetPref("bidDock", "off")
  UI.frame:Hide()
end)

test("the bid window and the loot window", function()
  setup({ { "Brannoc", 4, "{300:100}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 } })
  bids()
  local okB, err = pcall(function()
    local f = sepgp:CreateBidPopup()
    sepgp:ShowBidPopup(ITEM, "[Ashkandi]", "50", "Lootmaster")
    -- the game's group loot roll frame: one item, five bid buttons
    eq(f.mode, "roll")
    ok(string.find(f.__backdrop.edgeFile or "", "Gold%-Border") and f.__backdrop.edgeSize == 24, "the game's gold border, a size smaller")
    ok(string.find(f.roll.dragon.__tex or "", "Gold%-Dragon"), "the dragon over its side")
    ok(f.closeBtn.__shown == false and f.minBtn.__shown == false, "no close or fold: PASS closes it")
    ok(f.blzStoneOff and f.blzMetal.__shown == false, "no stone, no iron frame")
    eq(f.__h, 124)
    for _, b in ipairs(f.bidButtons) do ok(b.blzUp and b.__shown ~= false, b.keyword .. ": a red button") end
    -- the bids so far: each bidder with their bid, in winning order
    bids({ { "Grumli", "WARRIOR", 100, 50, 2.0 }, { "Brannoc", "PALADIN", 300, 100, 3.0 } }, {}, { { "Zed", "MAGE", 10, 10, 1.0 } })
    sepgp:UpdateBidPopupList()
    ok(string.find(string.lower(f.roll.bids:GetText() or ""), "3 bids") and string.find(f.roll.bids:GetText(), "Brannoc"), "3 bids, Brannoc leads")
    ok(string.find(f.roll.bidRows[1].l:GetText() or "", "Brannoc") and string.find(f.roll.bidRows[1].l:GetText(), "MS"), "1st: Brannoc MS")
    ok(string.find(f.roll.bidRows[3].l:GetText() or "", "Zed") and string.find(f.roll.bidRows[3].l:GetText(), "OS"), "3rd: Zed OS")
    ok(string.find(f.roll.bidRows[1].r:GetText() or "", "Winning") and string.find(f.roll.bidRows[1].r:GetText(), "PR 3.00"), "Brannoc winning, PR 3.00")
    eq(f.roll.bidRows[2].r:GetText(), "PR 2.00")
    eq(f.__h, 124 + 14 + 3 * 13 + 2)
    bids()
    sepgp:UpdateBidPopupList()
    eq(f.__h, 124)
    ok(not f.roll.bidRows[1].l.__shown, "no bids: no list")
    sepgp:PlaceBid("FLEX")
    ok(f.bidButtons[2].blzDown:IsShown() and not f.bidButtons[1].blzDown:IsShown(), "your bid held down")
    ok(string.find(f.slimInfo:GetText() or "", "FLEX"), "and said under the name")
    sepgp:SetBidPopupClosed(true)
    ok(string.find(string.lower(f.slimInfo:GetText() or ""), "closed"), "closed")
    -- the master looter's award box: the window again
    sepgp:ShowAwardWindow({ rows = {}, list = {}, copies = 1 })
    eq(f.mode, "normal")
    ok(not f.blzStoneOff and f.blzMetal and f.blzMetal.__shown ~= false, "the stone window in its iron frame")
    ok(f.roll.dragon.__shown == false and f.closeBtn.__shown ~= false, "no dragon; its close button")
    sepgp:HideAwardWindow()
    f:Hide()
  end)
  ok(okB, tostring(err))
  local okL, err2 = pcall(function() sepgp_lootWin:Preview() sepgp_lootWin:Refresh() end)
  ok(okL, tostring(err2))
  local lw = sepgp_lootWin.frame
  ok(lw.blzPortrait and lw.blzBar, "the loot window: the skull portrait and the title bar")
end)

test("with Turtle's own frame (cut from its character sheet): its pieces, its title band, the X in its box", function()
  setup({ { "Brannoc", 4, "{300:100}" } })
  local was = UI.gameArt
  UI.gameArt = true
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetWidth(300) f:SetHeight(200)
  f:SetBackdrop(UI.BLZ_SOLID)
  UI.BlizzWindow(f)
  ok(f.blzMetal and f.blzMetal.game, "the game's frame")
  local files = {}
  for _, r in ipairs({ f.blzMetal:GetRegions() }) do if r.__tex then files[r.__tex] = true end end
  ok(files[UI.BLZ_TW_R] and files[UI.BLZ_TW_L], "its corners and edges, from the character sheet's pictures")
  local close = CreateFrame("Button", nil, f)
  local bar = UI.BlizzTitleBar(f, close, 26)
  ok(bar.game and bar.h == 18, "its title band")
  files = {}
  for _, r in ipairs({ bar.metal:GetRegions() }) do if r.__tex then files[r.__tex] = true end end
  ok(files[UI.BLZ_TW_L] and files[UI.BLZ_TW_R], "the sheet's title bar and its close box")
  local p, rel, rp, x, y = close:GetPoint(1)
  ok(p == "CENTER" and rel == f and rp == "TOPRIGHT" and x == -12 and y == -13, "the X in its box")
  ok(not bar.closeBar, "no bar of ours beside it")
  UI.gameArt = was
end)

test("the You Won banner still plays its animations; nothing else does", function()
  setup({ { "Brannoc", 4, "{300:100}" } })
  sepgp_anim_off = nil -- (the tests' own switch off: the look's alone)
  ok(not A:Enabled(), "still")
  local F = sepgp_fx
  local okW, err = pcall(function() F:Won(ITEM, "50 GP") end)
  ok(okW, tostring(err))
  ok(A:Enabled(), "the banner moves")
  local b = A.bannerFree
  ok(b, "the banner")
  this = b
  local hide = b:GetScript("OnHide")
  if hide then hide() end
  ok(not A:Enabled(), "still again once it's gone")
  sepgp_anim_off = true
end)

runTests()
