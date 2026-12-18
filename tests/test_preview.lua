-- The animated previews beside the Settings tab.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local UI, A, P = sepgp_ui, sepgp_anim, sepgp_preview
local function click(b) this, arg1 = b, "LeftButton" b.__scripts.OnClick() end
local function prefs()
  setup({})
  sepgp_errors = nil
  UI:State().previewHidden = nil
  UI:Open("prefs")
  return UI.pages.prefs
end
-- plays a scene's whole loop at once: no errors, a caption every step
local function play(key)
  local s = P.scenes[key]
  local caps = {}
  local t = 0
  while t < s.period do
    s:update(t)
    caps[P.frame.caption:GetText() or ""] = true
    t = t + 0.1
  end
  return caps
end
local function has(caps, pat)
  for c in pairs(caps) do if string.find(c, pat) then return true end end
end

test("every section has a preview beside the window, and plays it without errors", function()
  local p = prefs()
  for _, k in ipairs({ "windows", "bid", "dock", "colors", "anim", "alerts", "sounds", "loot", "calendar",
      "rankings", "share", "raidtools" }) do
    click(p.sectionButtons[k])
    ok(P.frame:IsShown(), k .. ": shown")
    eq(P.current, k)
    play(k)
  end
  -- each caption follows its settings
  A:SetPref("inviteWhisper", false)
  click(p.sectionButtons.raidtools)
  ok(not has(play("raidtools"), "Late and Maybe"), "raid tools: no whisper when it's off")
  A:SetPref("inviteWhisper", true)
  ok(has(play("raidtools"), "Late and Maybe"), "raid tools: the whisper when it's on")
  A:SetPref("awardMode", "award")
  click(p.sectionButtons.loot)
  ok(has(play("loot"), "goes to the top roll"), "loot: award mode")
  A:SetPref("awardMode", "give")
  click(p.sectionButtons.bid)
  wow.advance(3)   -- the panel's own clock drives it
  eq(table.getn(sepgp_errors or {}), 0, "no errors")
  -- leaving the tab hides it
  UI:ShowTab("standings")
  ok(not P.frame:IsShown(), "gone with the tab")
  UI.frame:Hide()
end)

test("bid preview follows the bid window settings", function()
  local p = prefs()
  click(p.sectionButtons.bid)
  local s = P.scenes.bid
  local caps = play("bid")
  ok(has(caps, "A bid starts%."), "plain start")
  ok(has(caps, "the buttons fold into Your bid"), "Normal: Your bid box")
  ok(has(caps, "doesn't close by itself"), "never auto-closes")
  -- folded, asks before PASS, a sound, closes after the bid
  A:SetPref("bidMinimized", true) A:SetPref("confirmPass", true)
  A:SetPref("bidSound", "coins") A:SetPref("bidAutoHide", "bid")
  caps = play("bid")
  ok(has(caps, "with a sound") and has(caps, "opens folded"), "start")
  ok(has(caps, "%+ shows the whole window"), "unfolds")
  s:update(3.5)
  eq(s.win.buttons[5].label:GetText(), "Sure?", "PASS asks")
  s:update(7.5)
  eq(s.win:GetAlpha(), 0, "closed 5 s after the bid")
  ok(has(caps, "closes by itself 5 s after you bid"), "says so")
  -- Slim: one bar the whole time (the mock keeps no sizes: remember them)
  s.win.SetWidth = function(self, v) self.w = v end
  s.win.GetWidth = function(self) return self.w end
  s.win.SetHeight = function(self, v) self.h = v end
  s.win.GetHeight = function(self) return self.h end
  A:SetPref("bidMinimized", false) A:SetPref("bidStyle", "slim")
  s:update(5)
  ok(s.win:GetWidth() > 200 and s.win:GetHeight() < 40, "a bar")
  eq(s.win.buttons[1].label:GetText(), "MS")
  -- info lines
  A:SetPref("bidStyle", "normal") A:SetPref("infoPR", false)
  s:update(1)
  ok(not s.win.info[4].tex:IsShown() and s.win.info[1].tex:IsShown(), "PR line off, priority on")
  UI.frame:Hide()
end)

test("windows preview: rows, stripes, text size, lock", function()
  local p = prefs()
  click(p.sectionButtons.windows)
  local s = P.scenes.windows
  A:SetPref("listRowH", 22) A:SetPref("listStripes", true) A:SetPref("textSize", 1.2)
  s:update(1)
  ok(string.find(P.frame.caption:GetText(), "22 px rows with stripes, text 120%%"), P.frame.caption:GetText())
  local _, _, _, _, y = s.list.rows[2]:GetPoint(1)
  eq(y, -(16 + 22), "row height")
  -- dragged, or locked
  s:update(3.8)
  local _, _, _, x = s.pop:GetPoint(1)
  ok(x > 100, "dragged: " .. x)
  A:SetPref("bidLock", true)
  s:update(3.8)
  _, _, _, x = s.pop:GetPoint(1)
  ok(x < 40, "locked: " .. x)
  ok(string.find(P.frame.caption:GetText(), "Locked"), "says so")
  UI.frame:Hide()
end)

test("animations and alerts previews say what moves", function()
  local p = prefs()
  sepgp_anim_off = nil
  click(p.sectionButtons.anim)
  play("anim")
  ok(string.find(P.frame.caption:GetText(), "^Speed normal%. Moving: windows, tabs"), P.frame.caption:GetText())
  sepgp_anim_off = true
  P.scenes.anim:update(1)
  ok(string.find(P.frame.caption:GetText(), "off: everything jumps"), "off")
  click(p.sectionButtons.alerts)
  P.scenes.alerts:update(1)
  ok(P.scenes.alerts.toast:IsShown(), "toast")
  P.scenes.alerts:update(3.6)
  ok(P.scenes.alerts.banner:IsShown(), "banner")
  A:SetPref("toasts", false) A:SetPref("banner", false) A:SetPref("glow", false)
  P.scenes.alerts:update(1)
  ok(not P.scenes.alerts.toast:IsShown(), "toast off")
  eq(P.frame.caption:GetText(), "All alerts are off.")
  UI.frame:Hide()
end)

test("closing the preview keeps it closed; Show preview brings it back", function()
  local p = prefs()
  click(p.sectionButtons.colors)
  ok(P.frame:IsShown())
  P.scenes.colors:update(2)
  ok(string.find(P.frame.caption:GetText(), "95%% opaque"), P.frame.caption:GetText())
  click(P.frame.closeBtn)
  ok(not P.frame:IsShown(), "closed")
  ok(p.showPreview:IsShown(), "Show preview button")
  local found
  for _, it in ipairs(p.head.moreFn()) do if it.text == "Show the Preview" then found = it end end
  ok(found, "Show the Preview in \"...\"")
  click(p.sectionButtons.bid)
  ok(not P.frame:IsShown(), "stays closed")
  found.func()
  ok(P.frame:IsShown() and P.current == "bid", "back")
  ok(not p.showPreview:IsShown(), "button gone")
  UI.frame:Hide()
end)

runTests()
