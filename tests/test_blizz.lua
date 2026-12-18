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

test("the window: the game's dialog frame; buttons, tick boxes and dropdowns the game's", function()
  setup({ { "Brannoc", 4, "{300:100}" }, { "Grumli", 4, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 }, { "Grumli", 60, 1 } })
  UI:Open("standings")
  local bd = UI.frame.__backdrop
  ok(bd and string.find(bd.edgeFile or "", "UI%-DialogBox%-Border"), "dialog border")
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
  ok(ty > 0 and raidTab.tabIsOn, "the tabs tucked under the window's border, the picked one in front")
  -- the side menu: the picked one on the blue bar
  ok(UI.tabButtons.standings.SetTabActive, "side menu as the game's filters")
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
  -- a dropdown: a dark box (the tooltip's border) with the game's arrow
  local d = UI.kit.dropdown and UI.kit.dropdown(UI.frame, 120, function() return {} end, function() end)
  if d then
    ok(d.__backdrop and string.find(d.__backdrop.edgeFile or "", "UI%-Tooltip%-Border"), "a box")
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
  UI.frame:Hide()
end)

test("the bid window and the loot window", function()
  setup({ { "Brannoc", 4, "{300:100}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 } })
  bids()
  local okB, err = pcall(function()
    local f = sepgp:CreateBidPopup()
    sepgp:ShowBidPopup(ITEM, "[Ashkandi]", "50", "Lootmaster")
    ok(f.closeBtn.__w == 30 and f.closeBtn.__backdrop, "the game's close button, in its rim")
    ok(f.minBtn.blzUp, "fold: a panel button")
    f:Hide()
  end)
  ok(okB, tostring(err))
  local okL, err2 = pcall(function() sepgp_lootWin:Preview() sepgp_lootWin:Refresh() end)
  ok(okL, tostring(err2))
end)

runTests()
