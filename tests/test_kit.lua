-- The pages' shared parts (kit.lua): the main button, the joined switch,
-- "Sure? Click again", the bar's "..." menu and fitting a line of parts.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local UI = sepgp_ui
local K = UI.kit

-- widths: what was set, text 6 px a letter
wow.measure = function(o, k)
  if k == "GetStringWidth" then return string.len(o.__text or "") * 6 end
  if k == "GetWidth" then return o.__w or 0 end
  if k == "GetHeight" then return o.__h or 0 end
  if k == "GetEffectiveScale" then return 1 end
  return 0
end

test("the main button's text reads on its colour", function()
  local dark = UI.TextOn({ 1, 0.82, 0 })
  ok(dark[1] < 0.2, "dark text on gold")
  local white = UI.TextOn({ 0, 0.3, 0.6 })
  eq(white[1], 1, "white text on the Shaman blue")
end)

test("the main button flashes, shines and keeps its text room", function()
  local p = CreateFrame("Frame", nil, UIParent)
  local done = 0
  local b = K.primary(p, "Give 50 EP", function() done = done + 1 end)
  ok(b:GetWidth() >= 56, "wide enough")
  b:GetScript("OnClick")()
  eq(done, 1, "clicked")
  b:SetEnabledState(false)
  b:SetEnabledState(true)
  b:Flash()
  wow.advance(2)
  ok(true, "no errors while it animates")
end)

test("asks first: the second click acts, three seconds later it has forgotten", function()
  local p = CreateFrame("Frame", nil, UIParent)
  local n = 0
  local b = K.armed(K.primary(p, "Clear", nil), function() n = n + 1 end)
  local click = function() this = b b:GetScript("OnClick")() end
  click()
  eq(n, 0, "the first click only asks")
  eq(b.label:GetText(), "Sure? Click Again")
  click()
  eq(n, 1, "the second acts")
  eq(b.label:GetText(), "Clear", "and the label is back")
  click()
  wow.advance(4)
  eq(b.label:GetText(), "Clear", "not clicked again: back as it was")
  click()
  eq(n, 1, "and the next click asks again")
end)

test("the joined switch moves to the one picked", function()
  local p = CreateFrame("Frame", nil, UIParent)
  local picked
  local s = K.seg(p, { { "items", "Items" }, { "req", "Requests" }, { "tpl", "Templates" } }, function(k) picked = k end)
  s:Set("items", true)
  local b = s.btns.req
  this = b
  b:GetScript("OnClick")()
  eq(picked, "req") eq(s.current, "req")
  wow.advance(1)
  local w = s:GetWidth()
  s:Only("tpl", false)
  ok(s:GetWidth() < w, "an officer's view hidden: shorter")
end)

test("the switch's slide is not cut short by a hover ending or a re-layout", function()
  local p = CreateFrame("Frame", nil, UIParent)
  local s = K.seg(p, { { "a", "Before" }, { "b", "After" } }, function() end)
  s:Set("a", true)
  local startL = s.L
  this = s.btns.b
  s.btns.b:GetScript("OnClick")()
  ok(sepgp_anim:Busy(s, "left") or sepgp_anim:Busy(s, "right"), "sliding")
  -- the mouse leaves, the page re-lays the switch out, the page refreshes
  s.btns.b:GetScript("OnLeave")()
  s:Layout()
  s:Set("b", true)
  ok(sepgp_anim:Busy(s, "left") or sepgp_anim:Busy(s, "right"), "still sliding")
  ok(s.L ~= s.btns.b.x or s.R ~= s.btns.b.x + s.btns.b.w, "not snapped to the end")
  wow.advance(1)
  eq(s.L, s.btns.b.x) eq(s.R, s.btns.b.x + s.btns.b.w)
  -- a different spot still snaps at once
  s:Set("a", true)
  eq(s.L, startL)
end)

test("a two-view page opened the first time: its switch slides in from the other view", function()
  local was = UI.pages and UI.pages.backups
  if UI.pages then UI.pages.backups = nil end
  UI:ShowTab("settings")
  wow.advance(1)
  UI:ShowTab("backups")
  eq(UI.current, "backups")
  eq(K.segLast["Guild Config"], "backups", "it arrived")
  local seg
  for x in pairs(UI.kitSegs) do
    if x.btns.backups and x.current == "backups" and x:IsVisible() then seg = x end
  end
  ok(seg, "the Backups page's switch")
  ok(sepgp_anim:Busy(seg, "left") or sepgp_anim:Busy(seg, "right"), "sliding from Settings")
  wow.advance(1)
end)

test("the \"...\" menu: officers under their heading, risky ones last in red", function()
  local items = K.menuItems({
    { text = "Remove", danger = true, func = function() end },
    { text = "Manage Alts", officer = true, func = function() end },
    { text = "Export", func = function() end },
  })
  eq(items[1].text, "Export")
  eq(items[2].text, "Officers") ok(items[2].title)
  eq(items[3].text, "Manage Alts")
  ok(items[4].divider)
  eq(items[5].text, "Remove") ok(items[5].confirm, "asks first")
end)

test("a risky menu item asks in place before it acts", function()
  local p = CreateFrame("Button", nil, UIParent)
  local n = 0
  local m = UI:OpenMenu(p, K.menuItems({ { text = "Reset", danger = true, func = function() n = n + 1 end } }), 120)
  local r = m.rows[1]
  this = r r:GetScript("OnClick")()
  eq(n, 0, "asked")
  ok(m:IsShown(), "the menu stays open")
  this = r r:GetScript("OnClick")()
  eq(n, 1, "then acted")
end)

test("a line of parts too long for its bar: gaps close, menus give room", function()
  local bar = CreateFrame("Frame", nil, UIParent)
  bar:SetWidth(250) bar:SetHeight(28)
  local a = CreateFrame("Frame", nil, bar) a:SetWidth(120) a:SetHeight(20)
  local d = CreateFrame("Frame", nil, bar) d:SetWidth(160) d:SetHeight(20) d.squeeze = true d.gap = 14
  K.fitLine(bar, { a, d }, nil, 4)
  ok(d:GetWidth() < 160, "the menu gave room")
  ok(d:GetWidth() >= 70, "but not below its least")
  bar:SetWidth(600)
  K.fitLine(bar, { a, d }, nil, 4)
  eq(d:GetWidth(), 160, "room again: back to its own width")
end)

runTests()
