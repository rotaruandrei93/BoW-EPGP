-- The error catcher, the layout checks, /bowepgp selfcheck and the grouped
-- minimap menu.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local D, UI = sepgp_diag, sepgp_ui

local function guild()
  setup({ { "Alice", 1, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  sepgp_errors = nil
  D.told = nil
end

test("errors from BoW-EPGP are kept to copy; others only go to the usual handler", function()
  guild()
  local handler = geterrorhandler()
  local okRun = pcall(handler, "Interface\\AddOns\\BoW-EPGP\\ui.lua:10: attempt to index |cffff0000nil|r")
  ok(not okRun, "the usual handler still runs")
  pcall(handler, "Interface\\AddOns\\BoW-EPGP\\ui.lua:10: attempt to index |cffff0000nil|r")
  eq(D:Count(), 1, "the same error is counted, not repeated")
  eq(sepgp_errors[1].count, 2)
  ok(wow.said("BoW%-EPGP hit an error"), "told once")
  -- another addon's error (its stack doesn't mention us)
  local was = debugstack
  debugstack = function() return "Interface\\AddOns\\Other\\x.lua:1: in main chunk" end
  pcall(handler, "Interface\\AddOns\\Other\\x.lua:1: oops")
  debugstack = was
  eq(D:Count(), 1, "not ours")
  -- as text: | doubled so it shows as typed
  local text = D:Text()
  ok(string.find(text, "attempt to index ||cffff0000nil||r", 1, true), text)
  ok(string.find(text, "2 times", 1, true), text)
  local f = UI:Errors()
  ok(string.find(f.box:GetText(), "attempt to index", 1, true), "in the window")
  this = f.clear f.clear.__scripts.OnClick()
  eq(D:Count(), 0, "cleared")
  -- at most 20 kept
  for i = 1, 25 do D:Record("BoW-EPGP error " .. i) end
  eq(D:Count(), 20)
  eq(sepgp_errors[20].msg, "BoW-EPGP error 25")
end)

-- fake frames with real geometry for the layout checks
local function fake(kind, l, r, t, b, o)
  o = o or {}
  local f = { kids = {}, regs = {} }
  function f:GetObjectType() return kind end
  function f:GetLeft() return l end
  function f:GetRight() return r end
  function f:GetTop() return t end
  function f:GetBottom() return b end
  function f:GetWidth() return o.width or (r - l) end
  function f:GetHeight() return o.height or (t - b) end
  function f:IsVisible() return not o.hidden end
  function f:IsShown() return not o.hidden end
  function f:GetChildren() return unpack(self.kids) end
  function f:GetRegions() return unpack(self.regs) end
  function f:GetText() return o.text end
  function f:GetStringWidth() return o.sw or 0 end
  function f:GetFont() return "font", 12 end
  function f:GetJustifyH() return "LEFT" end
  function f:GetName() return o.name end
  return f
end
local function child(p, c) table.insert(p.kids, c) return c end
local function region(p, r) table.insert(p.regs, r) return r end

test("layout checks: cut-off text, past the edge, overlapping buttons", function()
  local win = fake("Frame", 0, 400, 300, 0)
  -- a button too narrow for its label
  local b1 = child(win, fake("Button", 10, 60, 290, 270))
  b1.label = region(b1, fake("FontString", 15, 55, 285, 275, { text = "Award 50 EP to 40 raiders", sw = 140 }))
  -- two buttons on top of each other
  child(win, fake("Button", 100, 180, 290, 270, { name = "First" }))
  child(win, fake("Button", 150, 230, 290, 270, { name = "Second" }))
  -- past the right edge
  child(win, fake("Button", 350, 430, 200, 180, { name = "Wide" }))
  -- a one-line text with a fixed size, too long
  region(win, fake("FontString", 10, 110, 150, 136, { text = "A long sentence that does not fit", sw = 260 }))
  -- a list cell: one line, cut off with "..." in the game
  region(win, fake("FontString", 10, 120, 120, 102, { text = "Stormbringer (other guild)", sw = 156 }))
  -- fine: fits, a hidden button outside, a scroll child taller than the window
  child(win, fake("Button", 10, 90, 100, 80, { name = "Fine" }))
  child(win, fake("Button", 500, 600, 100, 80, { name = "Hidden", hidden = true }))
  -- pfUI's skin: a backdrop and a shadow a little bigger than the window
  local border = child(win, fake("Frame", -1, 401, 301, -1))
  child(border, fake("Frame", -5, 405, 305, -5))
  local sf = child(win, fake("ScrollFrame", 10, 390, 60, 10))
  child(sf, fake("Frame", 10, 390, 60, -500))
  local out = D:Inspect(win, "Test")
  local all = table.concat(out, "\n")
  ok(string.find(all, 'Test: the button text "Award 50 EP to 40 raiders" is wider than its button', 1, true), all)
  ok(string.find(all, "First and Second overlap", 1, true), all)
  ok(string.find(all, "Wide runs past the window's edge (right by 30 px; 80x20)", 1, true), all)
  ok(string.find(all, '"A long sentence that does not fit" is cut off', 1, true), all)
  ok(not string.find(all, "Fine") and not string.find(all, "Hidden"), all)
  ok(not string.find(all, "a frame runs past"), "the scroll child is exempt: " .. all)
  ok(string.find(all, '"Stormbringer (other guild)" is cut off', 1, true), all)
  eq(table.getn(out), 5, all)
end)

test("self-check opens every tab and dialog without errors and puts the window back", function()
  guild()
  UI:Open("loot")
  UI.frame:Hide()
  local r = D:SelfCheck()
  eq(table.getn(r.errors), 0, table.concat(r.errors, "\n"))
  ok(r.checked >= 21, "9 tabs, 8 dialogs, the bid window twice, the roll popup and window: " .. r.checked)
  ok(not UI.frame:IsShown(), "closed again")
  eq(UI.current, "loot", "back on the tab you had")
  ok(not SepgpBidPopup:IsShown(), "the sample bid window is closed")
  D:SelfCheckCommand()
  ok(wow.said("Self%-check: %d+ windows looked at, 0 errors"), "reported")
  ok(string.find(D:SelfCheckText(), "Self-check", 1, true), "as text")
  -- a raider: only their tabs, no officer dialogs
  wow.canEditOfficerNote = nil
  r = D:SelfCheck()
  eq(table.getn(r.errors), 0, table.concat(r.errors, "\n"))
  ok(r.checked < 14, "raider tabs only: " .. r.checked)
  wow.canEditOfficerNote = 1
end)

test("a failing window is reported by the self-check, not thrown", function()
  guild()
  local was = UI.NoteSpace
  UI.NoteSpace = function() error("Interface\\AddOns\\BoW-EPGP\\ui.lua:1: broken") end
  local r = D:SelfCheck()
  UI.NoteSpace = was
  eq(table.getn(r.errors), 1)
  ok(string.find(r.errors[1], "^Note space: .*broken"), r.errors[1])
  ok(D:Count() >= 1, "kept with the errors")
end)

test("minimap menu: grouped under headings, Raid night first; raiders get a short one", function()
  guild()
  local top = UI:MenuItems()
  local heads, subs = {}, {}
  for _, it in ipairs(top) do
    if it.title then table.insert(heads, it.text) ok(not it.func, "a heading does nothing") end
    if it.sub then subs[it.text] = it.sub end
  end
  eq(table.concat(heads, ","), "RAID NIGHT,PAGES,HELP")
  eq(top[1].text, "Open window")
  eq(top[table.getn(top)].text, "Hide minimap icon")
  -- FuBarPlugin adds the "Close" line itself: ours would show it twice
  for _, it in ipairs(UI:MenuFlat()) do ok(it.text ~= "Close", "no Close of our own") end
  eq(table.getn(subs["Raid"]), 7, "the window's menus, each with its pages")
  eq(table.getn(subs["Guild"]), 8, "with AH Prices and Census, and the bank's views (Templates with them)")
  eq(table.getn(subs["Officer"]), 6)
  eq(subs["Raid"][1].text, "Standings")
  ok(subs["Raid"][1].icon, "with icons")
  local flat = {}
  for _, it in ipairs(UI:MenuFlat()) do if it.text then flat[it.text] = true end end
  ok(flat["Points"] and flat["Wanted tonight"] and flat["Self-check"] and flat["Errors"], "all there")
  -- an error shows its count
  D:Record("BoW-EPGP x")
  flat = {}
  for _, it in ipairs(UI:MenuFlat()) do if it.text then flat[it.text] = true end end
  ok(flat["Errors (1)"], "count")
  -- raiders: a short menu without submenus
  wow.canEditOfficerNote = nil
  local names = {}
  for _, it in ipairs(UI:MenuItems()) do
    ok(not it.sub, "no submenus for raiders")
    if it.text then table.insert(names, it.text) end
  end
  eq(table.concat(names, ","), "Open window,YOU,Standings,My EP/GP history,My loot,My night,Wishlist,Soft-res,Calendar & sign-ups,Guild bank,Crafters,Attunements,RAID NIGHT,Show bid window,HELP,Tour,Settings,Errors (1),Report a problem,Hide minimap icon")
  wow.canEditOfficerNote = 1
end)


test("minimap menu: our own, with icons; submenus open on the side with room", function()
  guild()
  local owner = CreateFrame("Button", nil, UIParent)
  owner.GetCenter = function() return 1000, 600 end -- near the right edge
  sepgp:OpenMenu(owner)
  ok(UI:MinimapMenuOpen(), "open")
  local m = UI.mmMenu
  eq(m.side, "LEFT", "the screen edge is on the right")
  local raidRow, openRow
  for _, r in ipairs(m.rows) do
    if r.__shown and r.item and r.item.text == "Raid" then raidRow = r end
    if r.__shown and r.item and r.item.text == "Open window" then openRow = r end
  end
  ok(raidRow and raidRow.arrow.__shown, "a submenu shows its arrow")
  ok(openRow.icon.__shown, "lines have icons")
  -- opening to the left: the arrows on the left, the icons on the right
  eq(raidRow.arrow.__points[1][1], "LEFT", "the arrow on the left")
  eq(openRow.icon.__points[1][1], "RIGHT", "the icon on the right")
  this = raidRow raidRow.__scripts.OnEnter()
  ok(UI.mmSub:IsShown(), "hover opens the submenu")
  local p, _, rp = UI.mmSub:GetPoint()
  eq(p, "TOPRIGHT", "to the left")
  eq(rp, "TOPLEFT")
  local opened
  local was = UI.Open
  UI.Open = function(_, k) opened = k end
  local first = UI.mmSub.rows[1]
  eq(first.item.text, "Standings")
  this = first first.__scripts.OnClick()
  UI.Open = was
  eq(opened, "standings")
  ok(not UI:MinimapMenuOpen() and not UI.mmSub:IsShown(), "a pick closes it")
  -- the other side
  owner.GetCenter = function() return 100, 600 end
  sepgp:OpenMenu(owner)
  eq(UI.mmMenu.side, "RIGHT")
  sepgp:OpenMenu(owner)
  ok(not UI:MinimapMenuOpen(), "right-click again closes it")
end)

test("problem report: everything to fix a problem, in one text, without names", function()
  guild()
  sepgp_errors = nil
  pcall(geterrorhandler(), "Interface\\AddOns\\BoW-EPGP\\ui.lua:10: attempt to index |cffff0000nil|r")
  sepgp_anim:SetPref("accent", "blue")
  SEPGP_DEBUG_LOG = { "12:00 | bid opened", "12:01 | bid closed" }
  local gna, gai, ial = GetNumAddOns, GetAddOnInfo, IsAddOnLoaded
  GetNumAddOns = function() return 3 end
  GetAddOnInfo = function(i) return ({ "BoW-EPGP", "pfUI", "Bagshui" })[i] end
  IsAddOnLoaded = function() return 1 end
  local gci = gcinfo
  gcinfo = function() return 2048, 4096 end -- the game's gcinfo returns two numbers
  D:ReportCommand("crash on right-click")
  gcinfo = gci
  local f = UI.errorsFrame
  ok(f:IsShown(), "shown")
  eq(f.title:GetText(), "Problem Report")
  local r = f.box:GetText()
  for _, want in ipairs({ "What: +crash on right%-click", "Version:", "Client:", "Screen: +UI scale", "2048 KB Lua memory", "You: +officer",
      "Addons: +2 others loaded", "Bagshui, pfUI", "Settings: +BoWEPGP%-SET1;.-accent=s:blue",
      "Self%-check ", "attempt to index ||cffff0000nil||r", "Debug log %(last 2 of 2%)", "bid closed", "=== end ===" }) do
    ok(string.find(r, want), "has " .. want)
  end
  ok(not string.find(r, "Alice") and not string.find(r, UnitName("player") or "?", 1, true), "no names")
  ok(wow.said("Problem report ready"), "told")
  -- the button uses what is typed
  f.what:SetText("froze")
  this = f.report f.report.__scripts.OnClick()
  ok(string.find(f.box:GetText(), "What: +froze"), "typed note")
  -- back to the errors view
  f:Refresh()
  eq(f.title:GetText(), "Errors and Self-Check")
  GetNumAddOns, GetAddOnInfo, IsAddOnLoaded = gna, gai, ial
  SEPGP_DEBUG_LOG = nil
  f:Hide()
end)

test("copy / paste window: text box inside the window, Import button inside it", function()
  guild()
  local rank = wow.myRank
  wow.myRank = 0
  local f = getglobal("shooty_exportframe")
  local scroll = getglobal("shooty_exportscroll")
  sepgp_standings:Export()
  local p = {}
  D:Inspect(f, "Copy", p)
  eq(table.getn(p), 0, table.concat(p, "\n"))
  sepgp_standings:Import()
  ok(f.action:IsShown(), "Import shows its button")
  local _, _, _, _, y = scroll:GetPoint(2)
  eq(y, 40, "text area ends above the button")
  sepgp_standings:Export()
  ok(not f.action:IsShown(), "no Import button for Export")
  f:Hide()
  wow.myRank = rank
end)

test("load check: quiet when every part loaded; names a part that didn't", function()
  eq(table.getn(sepgp_loadcheck()), 0, "all loaded")
  local was = sepgp.OpenMenu
  sepgp.OpenMenu = nil -- as if minimap.lua stopped before its end
  local m = sepgp_loadcheck()
  eq(table.getn(m), 1)
  eq(m[1][1], "UI\\minimap.lua")
  sepgp.OpenMenu = was
end)

test("load check: updated with the game running, the new files aren't loaded: says to restart", function()
  local b = sepgp_ui.builders
  local was = b.points
  b.points = nil
  local m = sepgp_loadcheck()
  b.points = was
  eq(table.getn(m), 1)
  eq(m[1][1], "UI\\pointsui.lua")
end)

runTests()
