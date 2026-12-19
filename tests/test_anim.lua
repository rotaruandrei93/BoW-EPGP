-- Animations (anim.lua) and the touches on top of the window (fx.lua): the
-- start and end states, the timing, and the off switch. How they look can
-- only be judged in the game.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local A, UI, F = sepgp_anim, sepgp_ui, sepgp_fx

local function on(members)
  setup(members or { { "Alice", 1, "{100:50}" }, { "Bob", 3, "{100:20}" } })
  sepgp_anim_off = nil
  A:Finish()
end
local function near(a, b) return math.abs((a or 0) - (b or 0)) < 0.01 end
local function fire(f, script, a1)
  this, arg1 = f, a1
  f.__scripts[script]()
end

test("a tween runs for its time, then the driver stops", function()
  on()
  local o, seen = {}, {}
  A:Tween(o, "x", 0, 10, 0.5, function(obj, v) obj.x = v table.insert(seen, v) end, function(obj) obj.done = true end)
  eq(o.x, 0, "starts at from")
  ok(A.driver:IsShown(), "driver running")
  wow.advance(0.2)
  ok(o.x > 0 and o.x < 10, "on its way: " .. o.x)
  ok(not o.done)
  wow.advance(0.4)
  eq(o.x, 10)
  ok(o.done, "done called")
  ok(not A.driver:IsShown(), "nothing moving: no OnUpdate")
  -- the same key again replaces it; the replaced one's done is not called
  local calls = 0
  A:Tween(o, "x", 0, 1, 1, function(obj, v) obj.x = v end, function() calls = calls + 1 end)
  A:Tween(o, "x", 5, 6, 0.2, function(obj, v) obj.x = v end)
  wow.advance(0.3)
  eq(o.x, 6) eq(calls, 0)
  -- colours
  A:Tween(o, "c", { 0, 0, 0 }, { 1, 0.5, 0 }, 0.2, function(obj, v) obj.c = v end)
  wow.advance(0.3)
  ok(near(o.c[1], 1) and near(o.c[2], 0.5), "colour lerp")
end)

test("a failing animation ends alone and is recorded; the others finish", function()
  on()
  sepgp_errors = nil
  local o = {}
  A:Tween(o, "bad", 0, 1, 0.3, function() error("Interface\\AddOns\\BoW-EPGP\\x.lua:1: boom") end)
  A:Tween(o, "good", 0, 1, 0.3, function(obj, v) obj.good = v end, function(obj) obj.done = true end)
  -- an animation that starts another one while the step runs
  A:Tween(o, "starter", 0, 1, 0.1, function(obj, v) if v > 0 then A:Tween(obj, "started" .. v, 0, 1, 0.1, function() end) end end)
  wow.advance(0.5)
  eq(o.good, 1) ok(o.done)
  ok(not A:Busy(o, "bad"), "the failing one ended")
  ok(sepgp_diag:Count() >= 1 and string.find(sepgp_errors[1].msg, "boom", 1, true), "recorded")
  -- (the new error makes the minimap icon pulse: seen, so it stops)
  sepgp_fx:SeenErrors()
  wow.advance(1.5)
  local left = {}
  for ob, per in pairs(A.tweens) do for k in pairs(per) do table.insert(left, "tween " .. k) end end
  for ob, per in pairs(A.loops) do for k in pairs(per) do table.insert(left, "loop " .. k) end end
  ok(not A.driver:IsShown(), "all done: " .. table.concat(left, ","))
end)

test("off, or a low frame rate: everything jumps to its end", function()
  on()
  local o = {}
  A:Command("off")
  ok(sepgp_anim_off and wow.said("Animations are off"), "switched off")
  A:Tween(o, "x", 0, 10, 1, function(obj, v) obj.x = v end)
  eq(o.x, 10, "at once")
  A:Command("on")
  ok(not sepgp_anim_off)
  A:Tween(o, "x", 0, 10, 1, function(obj, v) obj.x = v end)
  eq(o.x, 0)
  -- switching off mid-way finishes it
  A:Command("off")
  eq(o.x, 10, "finished")
  A:Command("on")
  local fr = GetFramerate
  GetFramerate = function() return 9 end
  A:Tween(o, "x", 0, 3, 1, function(obj, v) obj.x = v end)
  eq(o.x, 3, "low frame rate")
  GetFramerate = fr
  -- a loop shows its still state when off
  A:Command("off")
  local still
  A:Loop(o, "l", function(_, t) still = (t == nil) end)
  ok(still and not A:Busy(o, "l"))
  A:Command("on")
end)

test("the window fades and slides in, the X fades it out", function()
  on()
  UI:Open("standings")
  local f = UI.frame
  ok(f:IsShown())
  eq(f:GetAlpha(), 0, "starts clear")
  local _, _, _, _, y0 = f:GetPoint()
  wow.advance(0.3)
  eq(f:GetAlpha(), 1)
  local _, _, _, _, y1 = f:GetPoint()
  ok(y1 > y0, "slid up into place")
  -- close
  fire(UI.closeBtn, "OnClick")
  ok(f:IsShown(), "still fading out")
  wow.advance(0.3)
  ok(not f:IsShown(), "hidden")
  eq(f:GetAlpha(), 1, "ready for next time")
  local _, _, _, _, y2 = f:GetPoint()
  eq(y2, y1, "back where it belongs, no drift")
  -- open again while it is fading out: it comes back
  UI:Open()
  wow.advance(0.3)
  UI:Toggle()
  wow.advance(0.05)
  UI:Toggle()
  wow.advance(0.3)
  ok(f:IsShown() and f:GetAlpha() == 1, "reopened")
  local _, _, _, _, y3 = f:GetPoint()
  eq(y3, y1, "no drift")
  UI.frame:Hide()
end)

test("tabs: the gold line slides to the new tab, the page fades in", function()
  on()
  UI:Open("standings")
  wow.advance(0.3)
  local s, l = UI.groupButtons.raid, UI.groupButtons.guild
  eq(UI.underlineAt[1], s.tabX, "under Raid")
  UI:ShowTab("crafters")
  ok(UI.underlineAt[1] == s.tabX, "starts where it was")
  wow.advance(0.3)
  eq(UI.underlineAt[1], l.tabX, "under Guild")
  -- (a page without an entrance of its own: the whole page fades in)
  UI:ShowTab("prefs")
  eq(UI.pages.prefs:GetAlpha(), 0, "page fades in")
  wow.advance(0.3)
  eq(UI.pages.prefs:GetAlpha(), 1)
  UI.frame:Hide()
end)

test("Guild and Raid pages: cards fade in from the top, then their rows, and nothing is moved", function()
  on()
  UI:Open("standings")
  wow.advance(0.3)
  -- sizes as the client would give them: cards tall, rows short, top to bottom
  local tops, n = {}, 0
  wow.measure = function(o, k)
    if k == "GetWidth" then return 300 end
    if k == "GetHeight" then return o.__kids and table.getn(o.__kids) > 2 and 200 or 20 end
    if k == "GetTop" then if not tops[o] then n = n + 1 tops[o] = 1000 - n end return tops[o] end
    if k == "GetLeft" then return 0 end
    return 1
  end
  local ok1, err = pcall(function()
    sepgp_botextras:OnCensus({ t = time(), d = 1, q = 1, sc = 0, c = "1:1:60:10,2:3:60:8,4:4:50:5" })
    UI:ShowTab("census")
    local p = UI.pages.census
    -- every frame's anchors, to see none is changed
    local function anchors()
      local out = {}
      local function walk(f)
        for _, c in ipairs({ f:GetChildren() }) do
          local pts = {}
          for i = 1, c:GetNumPoints() do local a, b, cc, x, y = c:GetPoint(i) table.insert(pts, tostring(a) .. tostring(b) .. tostring(cc) .. tostring(x) .. tostring(y)) end
          out[c] = table.concat(pts, "|")
          walk(c)
        end
      end
      walk(p)
      return out
    end
    local before = anchors()
    local faded, rows = 0, {}
    for _, c in ipairs({ p:GetChildren() }) do
      if c:IsShown() and c:GetAlpha() == 0 then faded = faded + 1 end
      for _, r in ipairs({ c:GetChildren() }) do if r:IsShown() and A:Busy(r, "entrance") then table.insert(rows, r) end end
    end
    ok(faded > 2, "cards start hidden: " .. faded)
    ok(table.getn(rows) > 2, "rows come in too")
    wow.advance(0.2)
    local lo, hi = 2, -1
    for _, r in ipairs(rows) do lo = math.min(lo, r:GetAlpha()) hi = math.max(hi, r:GetAlpha()) end
    ok(hi > lo, "one after another: " .. lo .. " .. " .. hi)
    local mid = anchors()
    for f, a in pairs(before) do if mid[f] ~= a then ok(false, "an anchor moved mid-way") break end end
    wow.advance(2)
    for _, c in ipairs({ p:GetChildren() }) do if c:IsShown() then eq(c:GetAlpha(), 1) end end
    for _, r in ipairs(rows) do eq(r:GetAlpha(), 1) end
    local after = anchors()
    local same = true
    for f, a in pairs(before) do if after[f] ~= a then same = false end end
    ok(same, "every anchor as it was")
    -- animations off: whole at once
    UI:ShowTab("standings")
    sepgp_anim_off = true
    UI:ShowTab("census")
    for _, c in ipairs({ p:GetChildren() }) do if c:IsShown() then eq(c:GetAlpha(), 1, "off: no fade") end end
  end)
  wow.measure = nil
  sepgp_anim_off = nil
  if not ok1 then error(err) end
  UI.frame:Hide()
end)

test("dialogs fade in; buttons ease their hover colour and sink when pressed", function()
  on()
  local f = UI:Errors()
  eq(f:GetAlpha(), 0)
  wow.advance(0.3)
  eq(f:GetAlpha(), 1)
  f:Hide()
  UI:Open("standings")
  local b = UI.tabButtons.log
  local c0 = b.bgColor
  fire(b, "OnEnter")
  wow.advance(0.05)
  -- (lighter toward the accent)
  local d = 0.04 + UI:Accent()[1] * 0.07
  ok(b.curBg[1] > c0[1] and b.curBg[1] < c0[1] + d, "on its way")
  wow.advance(0.2)
  ok(near(b.curBg[1], c0[1] + d), "hover colour")
  local _, _, _, x0, y0 = b.label:GetPoint()
  fire(b, "OnMouseDown")
  local _, _, _, x, y = b.label:GetPoint()
  ok(x == x0 + 1 and y == y0 - 1, "pressed")
  fire(b, "OnMouseUp")
  _, _, _, x, y = b.label:GetPoint()
  ok(x == x0 and y == y0, "released")
  fire(b, "OnLeave")
  wow.advance(0.3)
  ok(near(b.curBg[1], c0[1]), "back")
  -- a dropdown's text is left-aligned (two anchors): a press keeps that
  local d = UI.button(UIParent, "x")
  d.label:ClearAllPoints()
  d.label:SetPoint("LEFT", d, "LEFT", 8, 0)
  d.label:SetPoint("RIGHT", d, "RIGHT", -16, 0)
  fire(d, "OnMouseDown")
  local p1, _, _, x1 = d.label:GetPoint(1)
  local p2, _, _, x2 = d.label:GetPoint(2)
  ok(p1 == "LEFT" and x1 == 9 and p2 == "RIGHT" and x2 == -15, "pressed, same anchors")
  fire(d, "OnMouseUp")
  p1, _, _, x1 = d.label:GetPoint(1)
  p2, _, _, x2 = d.label:GetPoint(2)
  ok(p1 == "LEFT" and x1 == 8 and p2 == "RIGHT" and x2 == -16, "released: still left-aligned, not centred")
  UI.frame:Hide()
end)

test("the mouse wheel glides through a list a row at a time", function()
  local m = {}
  for i = 1, 60 do table.insert(m, { "P" .. string.char(64 + math.mod(i - 1, 26) + 1) .. i, 3, "{" .. (100 + i) .. ":10}" }) end
  on(m)
  UI:Open("standings")
  local L = UI.pages.standings.list
  eq(L.offset, 0)
  fire(L, "OnMouseWheel", -1)
  ok(L.offset < 3, "not there at once")
  wow.advance(0.3)
  eq(L.offset, 3, "three rows down")
  fire(L, "OnMouseWheel", -1)
  fire(L, "OnMouseWheel", -1)
  wow.advance(0.3)
  eq(L.offset, 9, "two quick turns add up")
  UI.frame:Hide()
end)

test("standings: a changed row glows and its numbers count to the new value", function()
  on()
  UI:Open("standings")
  local p = UI.pages.standings
  local function row(name)
    for _, r in ipairs(p.list.rows) do if r.item and r.item.name == name then return r end end
  end
  wow.find("Bob").officernote = "{200:20}"
  p:Refresh()
  ok(p.changes.Bob and p.changes.Bob.up, "Bob's PR went up")
  ok(not p.changes.Alice, "Alice did not change")
  wow.advance(0.3)
  local ep = tonumber(row("Bob").cells[3]:GetText())
  ok(ep > 100 and ep < 200, "counting: " .. ep)
  wow.advance(2)
  eq(row("Bob").cells[3]:GetText(), "200", "the new value")
  ok(not next(p.changes) and not A:Busy(p, "glow"), "glow over")
  -- GP up = PR down: red
  wow.find("Alice").officernote = "{100:80}"
  p:Refresh()
  ok(p.changes.Alice and not p.changes.Alice.up, "PR down")
  UI.frame:Hide()
end)

test("bid window slides in with the item's colour; the last seconds pulse red", function()
  on()
  sepgp:ShowBidPopup("|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r", "[Choker of the Firelord]", 50, "Officer")
  local f = SepgpBidPopup
  ok(f:IsShown() and f:GetAlpha() == 0, "fading in")
  ok(A:Busy(f, "slide") and A:Busy(f.iconFlash, "alpha") and A:Busy(f, "border"))
  wow.advance(1.2)
  eq(f:GetAlpha(), 1)
  ok(not A:Busy(f, "border"), "settled")
  sepgp:SetBidPopupUrgent(true)
  ok(A:Busy(f, "urgent") and f.timerFill.urgent, "pulsing")
  sepgp:HideBidPopup()
  ok(not A:Busy(f, "urgent") and not f.timerFill.urgent, "stopped with the window")
end)

test("You won: a banner for your own win, not for someone else's", function()
  on()
  wow.player.name = "Bob"
  local link = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"
  arg1 = "[EPGP] Alice won " .. link .. " (MS) - Awarded 50 GP - PR: 1.00 (EP: 100 / GP: 100)"
  wow.fire("CHAT_MSG_RAID", arg1, "Officer")
  ok(not (F.banner and F.banner:IsShown()), "not mine")
  wow.fire("CHAT_MSG_RAID", "[EPGP] Bob won " .. link .. " (MS) - Awarded 50 GP - PR: 1.00 (EP: 100 / GP: 100)", "Officer")
  local b = F.banner
  ok(b and b:IsShown(), "mine")
  eq(b:GetFrameStrata(), "FULLSCREEN_DIALOG", "above the window")
  eq(b.item:GetText(), link)
  eq(b.sub:GetText(), "MS  ·  50 GP")
  wow.advance(7)
  ok(not b:IsShown(), "goes away by itself")
  -- an alt on its main's points: Main(Alt)
  wow.fire("CHAT_MSG_RAID_LEADER", "[EPGP] Alice(Bob) won " .. link .. " (OS) - PR: 1.00 (EP: 100 / GP: 100)", "Officer")
  ok(b:IsShown(), "as an alt")
  eq(b.sub:GetText(), "OS")
  fire(b, "OnClick")
  wow.advance(0.3)
  ok(not b:IsShown(), "click closes it")
  -- the sound can be turned off
  F:SoundCommand("off")
  ok(not sepgp_anim:Pref("sound"))
  F:SoundCommand("on")
  ok(sepgp_anim:Pref("sound"))
  wow.player.name = "Officer"
end)

test("toasts: messages show in the window's corner and go away", function()
  on()
  sepgp:defaultPrint("Not open: no toast")
  eq(table.getn(F.toasts), 0)
  UI:Open("standings")
  wow.advance(0.3)
  sepgp:defaultPrint("Award sent")
  ok(wow.said("Award sent"), "still in chat")
  eq(table.getn(F.toasts), 1)
  eq(F.toasts[1].text:GetText(), "Award Sent")
  for i = 1, 4 do sepgp:defaultPrint("Message " .. i) end
  eq(table.getn(F.toasts), 3, "three at most")
  eq(F.toasts[3].text:GetText(), "Message 4", "newest last")
  wow.advance(5)
  eq(table.getn(F.toasts), 0, "gone after a few seconds")
  -- with animations off they still go away
  A:Command("off")
  sepgp:defaultPrint("x")
  wow.advance(5)
  eq(table.getn(F.toasts), 0)
  A:Command("on")
  UI.frame:Hide()
  wow.advance(0.1)
end)

test("minimap icon glows while something needs you", function()
  on()
  sepgp.minimapFrame = CreateFrame("Button")
  F:SeenErrors()
  wow.advance(1.1)
  ok(not F.glowing, "nothing to do")
  sepgp._pendingTrades = { { item = "x" } }
  wow.advance(1.1)
  ok(F.glowing and sepgp.minimapFrame.bowGlow:IsShown(), "pending trade")
  eq(F:Attention()[1], "1 pending trade")
  ok(A:Busy(sepgp.minimapFrame.bowGlow, "pulse"), "pulsing")
  sepgp._pendingTrades = {}
  wow.advance(1.1)
  ok(not F.glowing and not sepgp.minimapFrame.bowGlow:IsShown(), "done")
  -- a new error, until the Errors window is opened
  sepgp_diag:Record("BoW-EPGP test error")
  wow.advance(1.1)
  ok(F.glowing, "new error")
  ok(string.find(F:Attention()[1], "1 new error", 1, true))
  UI:Errors():Hide()
  wow.advance(1.1)
  ok(not F.glowing, "seen")
  sepgp.minimapFrame = nil
end)

test("Settings tab: every option, for raiders too, and each one works", function()
  on()
  wow.canEditOfficerNote = nil
  UI:Open("prefs")
  eq(UI.current, "prefs", "raiders have it")
  local p = UI.pages.prefs
  local byKey = {}
  for _, c in ipairs(p.opts) do byKey[c.key] = c end
  for _, k in ipairs({ "lowfps", "windows", "slide", "tabs", "scroll", "hover", "press", "shine",
      "changes", "bidflash", "urgent", "toasts", "banner", "sound", "glow" }) do
    ok(byKey[k], "option " .. k)
  end
  local function click(c, v) c:SetChecked(v) this = c c.__scripts.OnClick() end
  -- one kind off: that kind jumps, the others still move
  click(byKey.windows, false)
  eq(A:Pref("windows"), false)
  ok(not byKey.slide:IsEnabled() or byKey.slide.labelText:GetAlpha() < 1, "slide greyed out")
  local f = UI:Errors()
  f:Hide() f = UI:Errors()
  eq(f:GetAlpha(), 1, "no fade")
  f:Hide()
  ok(A:Dur("tabs", 1) > 0, "tabs still on")
  click(byKey.windows, true)
  -- speed
  A:SetPref("speed", 0.6)
  ok(near(A:Dur("tabs", 1), 0.6), "fast")
  p:Refresh()
  eq(p.speed.label:GetText(), "Fast")
  -- frame rate threshold
  local fr = GetFramerate
  GetFramerate = function() return 18 end
  A:SetPref("fps", 20)
  ok(not A:Enabled(), "paused under 20")
  A:SetPref("lowfps", false)
  ok(A:Enabled(), "pausing turned off")
  GetFramerate = fr
  -- main switch greys out the motion options, not the toasts / banner
  click(p.master, false)
  ok(sepgp_anim_off, "off")
  eq(byKey.hover.labelText:GetAlpha(), 0.4)
  eq(byKey.toasts.labelText:GetAlpha(), 1)
  click(p.master, true)
  ok(not sepgp_anim_off)
  -- toasts off, and their time
  click(byKey.toasts, false)
  sepgp:defaultPrint("quiet")
  eq(table.getn(F.toasts), 0, "no toast")
  click(byKey.toasts, true)
  A:SetPref("toastSeconds", 8)
  sepgp:defaultPrint("longer")
  wow.advance(5)
  eq(table.getn(F.toasts), 1, "still there after 5 s")
  wow.advance(4)
  eq(table.getn(F.toasts), 0)
  -- banner off
  click(byKey.banner, false)
  wow.player.name = "Bob"
  wow.fire("CHAT_MSG_RAID", "[EPGP] Bob won [X] (MS) - PR: 1.00 (EP: 1 / GP: 1)", "Officer")
  ok(not (F.banner and F.banner:IsShown()), "no banner")
  wow.player.name = "Officer"
  -- glow off
  sepgp.minimapFrame = CreateFrame("Button")
  sepgp._pendingTrades = { {} }
  wow.canEditOfficerNote = 1
  click(byKey.glow, false)
  wow.advance(1.1)
  ok(not F.glowing, "no glow")
  sepgp._pendingTrades, sepgp.minimapFrame = {}, nil
  -- previews and defaults
  this = p.previews.won p.previews.won.__scripts.OnClick()
  ok(F.banner:IsShown(), "banner preview")
  this = p.previews.toast p.previews.toast.__scripts.OnClick()
  ok(table.getn(F.toasts) >= 1, "toast preview")
  -- a looted item's price left in bid_item isn't an open bid
  sepgp.bid_item = { linkFull = "|cffa335ee|Hitem:19137:0:0:0|h[Onslaught Girdle]|h|r", price = 100 }
  wow.reset()
  this = p.previews.bid p.previews.bid.__scripts.OnClick()
  ok(not wow.said("A bid is open"), "not refused for a leftover item")
  ok(SepgpBidPopup:IsShown() and SepgpBidPopup.timerFill:IsShown(), "bid preview counts down")
  wow.advance(9)
  ok(A:Busy(SepgpBidPopup, "urgent"), "last seconds pulse")
  wow.advance(4.5)
  ok(not SepgpBidPopup.timerFill:IsShown() and not SepgpBidPopup.closed, "drained; bidding not closed")
  sepgp:HideBidPopup()
  this = p.previews.reset p.previews.reset.__scripts.OnClick()
  ok(A:Pref("glow") and A:Pref("speed") == 1 and A:Pref("toastSeconds") == 4, "defaults")
  UI.frame:Hide()
  wow.advance(10)
end)

test("win sounds: a choice of sounds, picking one plays it", function()
  on()
  local played = {}
  local psf, ps = PlaySoundFile, PlaySound
  PlaySoundFile = function(f) table.insert(played, f) end
  PlaySound = function(k) table.insert(played, "kit:" .. k) end
  ok(table.getn(F.SOUNDS) >= 5, "several")
  -- the default: BoW-EPGP's own Legendary
  F:Won("|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r", "MS")
  eq(played[1], "Interface\\AddOns\\BoW-EPGP\\Sounds\\win_legendary.wav")
  -- the addon's own files are in the addon (all but your own win.wav)
  for _, snd in ipairs(F.SOUNDS) do
    if snd.file and snd[1] ~= "own" then
      local path = string.gsub(string.gsub(snd.file, "^Interface\\AddOns\\BoW%-EPGP\\", ""), "\\", "/")
      ok(io.open((arg[1] or ".") .. "/" .. path, "rb"), "file " .. path)
    end
  end
  played = {}
  F:SoundCommand("lootdrop")
  eq(played[1], "Interface\\AddOns\\BoW-EPGP\\Sounds\\win_lootdrop.wav")
  ok(io.open((arg[1] or ".") .. "/Sounds/README.txt"), "the folder for your own file is there")
  -- Jackpot: coin sounds one after another
  played = {}
  F:PlayWinSound("jackpot")
  eq(table.getn(played), 1, "the first at once")
  wow.advance(1)
  eq(table.getn(played), 6, "the rest on time")
  eq(played[6], "kit:MONEYFRAMEOPEN")
  -- the Settings tab: pick one, it plays
  UI:Open("prefs")
  local p = UI.pages.prefs
  this = p.soundPick p.soundPick.__scripts.OnClick()
  ok(BoWEPGPMenu, "menu")
  played = {}
  A:SetPref("winSound", "purse") F:PlayWinSound("purse")
  eq(played[1], "kit:igBackPackCoinSelect")
  p:Refresh()
  eq(p.soundPick.label:GetText(), "Coin Purse")
  played = {}
  this = p.play p.play.__scripts.OnClick()
  eq(played[1], "kit:igBackPackCoinSelect", "Play button")
  -- slash command by name; your own file
  played = {}
  F:SoundCommand("own")
  eq(A:Pref("winSound"), "own")
  eq(played[1], "Interface\\AddOns\\BoW-EPGP\\Sounds\\win.wav")
  ok(wow.said("Win sound: Your own file"))
  F:SoundCommand("off")
  played = {}
  F:Won("x", "MS")
  eq(table.getn(played), 0, "off: silent")
  PlaySoundFile, PlaySound = psf, ps
  UI.frame:Hide()
  wow.advance(10)
end)

test("the self-check still passes with animations on", function()
  on()
  local r = sepgp_diag:SelfCheck()
  eq(table.getn(r.errors), 0, table.concat(r.errors, "\n"))
  wow.advance(2)
  ok(not UI.frame:IsShown(), "window put back")
end)


test("Census bars grow out and its numbers count up; an AH price counts up to itself", function()
  on()
  UI:Open("standings")
  local BX = sepgp_botextras
  BX:OnCensus({ t = time(), d = 1, q = 1, sc = 0, c = "1:1:60:10,2:3:60:8,4:4:50:5" })
  UI:ShowTab("census")
  local p = UI.pages.census
  local r = p.classes.rows[1]
  wow.advance(0.12)
  local w0 = r.a.__w
  ok(p.tiles[1].val:GetText() ~= 23, "the total is still counting")
  wow.advance(2)
  ok(r.a.__w > w0, "the bar grew: " .. tostring(w0) .. " -> " .. tostring(r.a.__w))
  eq(p.tiles[1].val:GetText(), 23, "counted to the total")
  -- the price
  BX:KeepPrice({ i = 13452, n = "Elixir of the Mongoose", a = 25500, lo = 20000, hi = 30000, d = 30, at = time() })
  BX.last = { q = "elixir of the mongoose", i = 13452 }
  UI:ShowTab("market")
  local big = UI.pages.market.left.big
  wow.advance(0.1)
  ok(big:GetText() ~= BX.money(25500), "counting: " .. tostring(big:GetText()))
  wow.advance(1.5)
  eq(big:GetText(), BX.money(25500))
  UI.frame:Hide()
end)

test("the Next Raid box opens that raid in the Calendar", function()
  on()
  local now = time()
  sepgp_raidcal_db = nil
  local RC = sepgp_raidcal
  if RC.DB then RC:DB() end
  UI:Open("standings")
  -- two raids from Discord; the sooner one is the box's
  local ok1 = pcall(function()
    RC:DB().events = { ev2 = { id = "ev2", title = "Molten Core", startTime = now + 7200 },
      ev1 = { id = "ev1", title = "Blackwing Lair", startTime = now + 3600 } }
  end)
  ok(ok1, "raids from Discord")
  local first = RC:Upcoming()[1]
  eq(first.id, "ev1", "the sooner one")
  UI:LayoutNav()
  ok(UI.summary.go, "the box can be clicked")
  this = UI.summary UI.summary.__scripts.OnMouseUp()
  eq(UI.currentEntry, "calendar", "the Calendar")
  eq(UI.pages.calendar.sel, "e:" .. first.id, "on that raid")
  UI.frame:Hide()
end)

test("a list's rows share the space left under the last one, so they reach the bottom", function()
  on()
  UI:Open("standings")
  local L = UI.kit.list(CreateFrame("Frame", nil, UIParent), { { title = "Item", width = 100 } }, 15)
  ok(L, "a list")
  -- a 520 px list with 24 px rows: 20 fit (18 + 480), 22 px over
  local rowH = L.rowH
  wow.measure = function(o, k)
    if o == L then
      if k == "GetTop" then return 1000 end
      if k == "GetBottom" then return 1000 - (18 + 20 * rowH + rowH / 2) end
    end
    for r, row in ipairs(L.rows) do
      if o == row and k == "GetTop" then return 1000 - 18 - (r - 1) * (L.step or rowH) end
    end
    return 1
  end
  local ok1, err = pcall(function() L:Fit() end)
  wow.measure = nil
  ok(ok1, tostring(err))
  eq(L.nrows, 20, "the rows that fit")
  ok(math.abs(L.step - (20 * rowH + rowH / 2) / 20) < 1e-6, "each a little taller: " .. tostring(L.step))
  eq(L.rows[2].__h, L.step, "rows as tall as their spacing")
  -- fitting again (the same height) keeps them
  wow.measure = function(o, k)
    if o == L then
      if k == "GetTop" then return 1000 end
      if k == "GetBottom" then return 1000 - (18 + 20 * rowH + rowH / 2) end
    end
    for r, row in ipairs(L.rows) do
      if o == row and k == "GetTop" then return 1000 - 18 - (r - 1) * L.step end
    end
    return 1
  end
  pcall(function() L:Fit() end)
  wow.measure = nil
  eq(L.nrows, 20, "still 20")
  UI.lists[L] = nil
  UI.frame:Hide()
end)

test("another view of the same page: no page entrance, its head and switch never fade", function()
  on()
  UI:Open("gbank")
  wow.advance(2)
  local p = UI.pages.gbank
  UI:ShowTab("requests")
  eq(p:GetAlpha(), 1, "the page stays")
  ok(not A:Busy(p, "alpha"), "no page fade")
  for _, c in ipairs({ p:GetChildren() }) do
    if c.kitStatic and c:IsShown() then eq(c:GetAlpha(), 1, "head, bar and strip stay") end
  end
  wow.advance(2)
  UI:ShowTab("gbank")
  eq(p:GetAlpha(), 1, "and back")
  UI.frame:Hide()
end)

test("a switch on two pages (Raid Night, Guild Config, Soft-Res) slides from the view left", function()
  on()
  local function sliding()
    for sg in pairs(UI.kitSegs) do
      if sg:IsVisible() and (A:Busy(sg, "left") or A:Busy(sg, "right")) then return sg end
    end
  end
  -- (the game runs a page's OnShow when it's shown; this harness doesn't)
  local function show(key)
    UI:ShowTab(key)
    local pg = UI.pages[UI.shownPage]
    if pg.__scripts and pg.__scripts.OnShow then this = pg pg.__scripts.OnShow() end
  end
  show("raidprep")
  wow.advance(2)
  show("raidnight")
  local sg = sliding()
  ok(sg, "Raid Night: After slides in from Before")
  eq(sg and sg.current, "raidnight", "to After")
  wow.advance(2)
  ok(not sliding(), "and settles")
  show("raidprep")
  ok(sliding(), "and back")
  wow.advance(2)
  show("settings")
  wow.advance(2)
  show("backups")
  ok(sliding(), "Guild Config: Decay & Backups slides in")
  wow.advance(2)
  local sr = UI.pages.softres
  UI:ShowTab("softres")
  wow.advance(2)
  sr:ShowView(sr.view == "setup" and "reserve" or "setup") sr:Refresh()
  ok(sliding(), "Soft-Res: the other view slides in")
  UI.frame:Hide()
end)

runTests()
