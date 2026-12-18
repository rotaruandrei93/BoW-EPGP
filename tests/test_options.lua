-- Settings: text size, accent, list rows, the bid window's options
-- (lock, kept place, auto-hide, fold, sounds, PASS, info lines) and sharing.
dofile((arg[1] or ".") .. "/tests/lib.lua")

local UI, A = sepgp_ui, sepgp_anim
local ITEM = "|cffa335ee|Hitem:19364:0:0:0|h[Ashkandi]|h|r"
local function click(b) this, arg1 = b, "LeftButton" b.__scripts.OnClick() end
local function open()
  setup({ { "Brannoc", 4, "{300:100}" }, { "Grumli", 4, "{100:50}" } })
  raid({ { "Officer", 60, 1 }, { "Brannoc", 60, 1 }, { "Grumli", 60, 1 } })
  bids()
  wow.chat = {}
  local f = sepgp:CreateBidPopup()
  f:Hide()
  sepgp:ShowBidPopup(ITEM, "[Ashkandi]", "50", "Lootmaster")
  return f
end
local function whispered(word)
  for _, c in ipairs(wow.chat) do if c[1] == "WHISPER" and c[2] == word then return true end end
end

test("text size: every text follows it, and back", function()
  setup({})
  local fs = UI.text(UIParent, "GameFontHighlightSmall")
  local sizes = {}
  fs.SetFont = function(_, _, size) sizes[1] = size end
  A:SetPref("textSize", 1.2) UI:ApplyLook()
  ok(fs.resized, "resized")
  eq(sizes[1], 12 * 1.2)
  A:SetPref("textSize", 1) UI:ApplyLook()
  ok(not fs.resized, "back to the font's own size")
  -- set again at 100% (the client keeps a text's own size: going from 140%
  -- back to 100% left it at 140%)
  eq(sizes[1], 12, "the size itself is set back")
  A:SetPref("textSize", 1.4) UI:ApplyLook()
  eq(sizes[1], 12 * 1.4)
  A:SetPref("textSize", 1) UI:ApplyLook()
  eq(sizes[1], 12)
end)

test("rounded corners: the outline one screen pixel at any UI scale; colours as before", function()
  setup({})
  local cvar = GetCVar
  GetCVar = function(k) if k == "gxResolution" then return "1920x1200" end return cvar(k) end
  local f = CreateFrame("Frame", nil, UIParent)
  UI.kit.flat(f, 0.1, 0.1, 0.1, 1, 0.5, 0.4, 0.2)
  ok(f.rounded, "rounded")
  -- 768 units over 1200 pixels: a pixel is 0.64 of a unit (not 1, which the game could round away)
  ok(math.abs(f.ring[5].__h - 0.64) < 0.001, "the top line: one pixel, " .. tostring(f.ring[5].__h))
  ok(math.abs(f.ring[1].__w - 6 * 0.64) < 0.001, "a corner: six pixels")
  eq(f.ring[5].__vcolor[1], 0.5, "the outline in the border colour")
  -- the fill's rounded edge: textures in the lowest layer (the backdrop's own
  -- edge is drawn over the BORDER layer, where a switch's sliding fill is)
  eq(f.fills[1].__layer or "BACKGROUND", "BACKGROUND")
  eq(f.fills[5].__vcolor[1], 0.1, "the bands in the fill colour")
  ok(math.abs(f.fills[5].__h - 6 * 0.64) < 0.001, "a band as deep as a corner")
  local r, g = f:GetBackdropBorderColor()
  eq(g, 0.4, "and read back")
  -- no box (a Settings section over its panel): no corners or outline left over
  f:SetBackdrop(nil)
  ok(not f.ring[1]:IsShown() and not f.fills[5]:IsShown(), "corners and bands hidden with the box")
  GetCVar = cvar
end)

test("accent: buttons, headings and the selected tab", function()
  setup({})
  UI:Open("standings")
  local b = UI.button(UIParent, "Test")
  local tab = UI.tabButtons.standings
  A:SetPref("accent", "blue") UI:ApplyLook()
  local t, bg = UI:Accent()
  eq(t[1], 0.35)
  eq(b.bgColor[3], bg[3], "button background")
  eq(tab.bgColor[3], bg[3], "selected tab")
  -- the ticks too, made before or after the change
  local tick = UI.kit.checkbox(UIParent, "Tick")
  tick:SetChecked(true)
  eq(tick.tick.__vcolor[1], t[1], "a tick in the accent")
  A:SetPref("accent", "green") UI:ApplyLook()
  local t2 = UI:Accent()
  eq(tick.tick.__vcolor[2], t2[2], "repainted with the accent")
  A:SetPref("accent", "blue") UI:ApplyLook()
  -- a button coloured on purpose keeps its colour
  local chosen = UI.button(UIParent, "On")
  chosen.bgColor = { 0.3, 0.25, 0.08 }
  A:SetPref("accent", "green") UI:ApplyLook()
  eq(chosen.bgColor[1], 0.3, "kept")
  A:SetPref("accent", "gold") UI:ApplyLook()
  eq(b.bgColor[1], 0.16, "gold again")
  UI.frame:Hide()
end)

test("list rows: compact / comfortable, and stripes", function()
  setup({ { "Alice", 1, "{100:50}" }, { "Bob", 3, "{100:20}" }, { "Carl", 3, "{90:20}" } })
  UI:Open("standings")
  local L = UI.pages.standings.list
  A:SetPref("listRowH", 22) UI:ApplyLook()
  eq(L.rowH, 22)
  local _, _, _, _, y = L.rows[2]:GetPoint(1)
  eq(y, -18 - 22, "second row one comfortable row down")
  A:SetPref("listStripes", true) UI:ApplyLook()
  local striped = 0
  for i = 1, 3 do if L.rows[i].base and L.rows[i].base[4] == 0.035 then striped = striped + 1 end end
  ok(striped >= 1, "every other row lighter")
  A:SetPref("listStripes", false) A:SetPref("listRowH", 18) UI:ApplyLook()
  eq(L.rowH, 18)
  UI.frame:Hide()
end)

test("bid window: locked; its place kept between sessions", function()
  local f = open()
  A:SetPref("bidLock", true)
  this = f f.__scripts.OnDragStart()
  ok(not f.dragging, "locked")
  A:SetPref("bidLock", false)
  this = f f.__scripts.OnDragStart()
  f:ClearAllPoints() f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -80)
  f.__scripts.OnDragStop()
  eq(UI:State().bidPos[3], 40, "saved")
  -- next session: only the saved place
  f.freePoint = nil
  sepgp:PlaceBidPopup()
  local p, _, _, x = f:GetPoint(1)
  eq(p .. x, "TOPLEFT40")
  sepgp:ResetBidPopupPlace()
  eq(UI:State().bidPos, nil, "forgotten")
end)

test("bid window: closes by itself after you bid, or after bidding closes", function()
  local f = open()
  A:SetPref("bidAutoHide", "bid")
  click(f.bidButtons[1])
  ok(f:IsShown(), "still there")
  wow.advance(5.5)
  ok(not f:IsShown(), "closed 5 s after the bid")
  f = open()
  A:SetPref("bidAutoHide", "closed")
  click(f.bidButtons[1])
  wow.advance(6)
  ok(f:IsShown(), "stays after the bid")
  sepgp:SetBidPopupClosed(true)
  wow.advance(5.5)
  ok(not f:IsShown(), "closed after bidding closed")
  A:SetPref("bidAutoHide", "never")
  f = open()
  sepgp:SetBidPopupClosed(true)
  wow.advance(6)
  ok(f:IsShown(), "never: stays")
end)

test("bid window: opens folded; + shows it all, - folds it", function()
  local f = open()
  f:Hide()
  A:SetPref("bidMinimized", true)
  sepgp:ShowBidPopup(ITEM, "[Ashkandi]", "50", "Lootmaster")
  eq(f.mode, "slim", "folded")
  eq(f.minBtn.text:GetText(), "+")
  click(f.minBtn)
  eq(f.mode, "normal")
  eq(f.minBtn.text:GetText(), "-")
  click(f.minBtn)
  eq(f.mode, "slim")
  A:SetPref("bidMinimized", false)
  f:Hide()
  f = open()
  eq(f.mode, "normal", "a new item: as set")
end)

test("bid window: a sound in the last 5 seconds if you haven't bid", function()
  local f = open()
  local played = {}
  local ps = PlaySound
  PlaySound = function(x) table.insert(played, x) end
  A:SetPref("urgentSound", "raidwarning")
  sepgp:SetBidPopupUrgent(true)
  sepgp:SetBidPopupUrgent(true)
  eq(table.getn(played), 1, "once")
  eq(played[1], "RaidWarning")
  sepgp:SetBidPopupUrgent(false)
  click(f.bidButtons[1])
  sepgp:SetBidPopupUrgent(true)
  eq(table.getn(played), 1, "not once you bid")
  PlaySound = ps
  A:SetPref("urgentSound", "off")
end)

test("bid window: Ask before PASS", function()
  local f = open()
  A:SetPref("confirmPass", true)
  click(f.bidButtons[5])
  eq(f.bidButtons[5].label:GetText(), "Sure?")
  ok(not whispered("PASS") and f:IsShown(), "not yet")
  wow.advance(3.5)
  eq(f.bidButtons[5].label:GetText(), "PASS", "taken back")
  click(f.bidButtons[5])
  click(f.bidButtons[5])
  ok(whispered("PASS") and not f:IsShown(), "passed")
  A:SetPref("confirmPass", false)
end)

test("bid window: info lines can be turned off", function()
  local f = open()
  ok(f.prText:IsShown(), "PR line")
  A:SetPref("infoPR", false)
  sepgp:UpdateBidPopupList()
  ok(not f.prText:IsShown(), "off")
  A:SetPref("infoPR", true)
end)

test("share: export / import as text, and copy from another character", function()
  setup({})
  A:SetPref("accent", "blue")
  A:SetPref("textSize", 1.1)
  A:SetPref("bidLock", true)
  A:SetPref("bgCustom", { 0.2, 0.3, 0.4 })
  local s = UI:ExportPrefs()
  ok(string.find(s, "^BoWEPGP%-SET1;"), s)
  sepgp_anim_prefs = nil
  eq(A:Pref("accent"), "gold")
  local n = UI:ImportPrefs("here you go: " .. s)
  eq(n, 5, s)  -- 4 and "animations off" (the tests run without them)
  eq(A:Pref("accent"), "blue") eq(A:Pref("textSize"), 1.1) eq(A:Pref("bidLock"), true)
  eq(A:Pref("bgCustom")[2], 0.3)
  local bad, why = UI:ImportPrefs("hello")
  ok(not bad and string.find(why, "isn't"), why)
  -- unknown keys and wrong types are left out
  eq(UI:ImportPrefs("BoWEPGP-SET1;nope=s:x;accent=n:3"), nil)
  -- another character's settings
  UI:SnapshotPrefs()
  sepgp_prefs_chars["Alt - Realm"] = { prefs = { accent = "red", listRowH = 22 } }
  eq(table.concat(UI:OtherChars(), ","), "Alt - Realm")
  ok(UI:CopyPrefsFrom("Alt - Realm"))
  eq(A:Pref("accent"), "red") eq(A:Pref("listRowH"), 22)
  eq(A:Pref("textSize"), 1, "only theirs")
  -- in the Settings tab
  UI:Open("prefs")
  local p = UI.pages.prefs
  p:ShowSection("share")
  click(p.exportBtn)
  ok(string.find(p.shareBox:GetText(), "accent=s:red", 1, true), p.shareBox:GetText())
  sepgp_anim_prefs = nil
  click(p.importBtn)
  eq(A:Pref("accent"), "red", "imported from the box")
  ok(string.find(p.shareInfo:GetText(), "Imported"), p.shareInfo:GetText())
  sepgp_anim_prefs = nil sepgp_prefs_chars = nil
  UI:ApplyLook()
  UI.frame:Hide()
end)

test("You won banner: each style, sparks and confetti", function()
  setup({})
  local F = sepgp_fx
  local ITEMW = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"
  local function sized(b)
    b.SetWidth = function(self, v) self.w = v end
    b.GetWidth = function(self) return self.w or 300 end
    b.SetHeight = function(self, v) self.h = v end
    b.GetHeight = function(self) return self.h or 64 end
    return b
  end
  for _, st in ipairs(F.BANNER_STYLES) do
    local b = F:Won(ITEMW, "MS  ·  50 GP", st[1])
    if not b.w then sized(b) b = F:Won(ITEMW, "MS  ·  50 GP", st[1]) end
    eq(b.style, st[1])
    ok(b:IsShown(), st[1] .. " shown")
  end
  -- Center stage: no box, in the middle, big title
  local b = F:Won(ITEMW, "MS", "center")
  eq(b.flatBg[4], 0, "no box (and the fade-in won't put one back)")
  local pt = b:GetPoint(1)
  eq(pt, "CENTER")
  eq(b.title:GetText(), "YOU WON!")
  -- Minimal: one line with the item and the detail
  b = F:Won(ITEMW, "MS", "minimal")
  ok(not b.title:IsShown(), "no title")
  ok(string.find(b.item:GetText(), "^You Won .-Choker.-MS"), b.item:GetText())
  eq(b.h, 32)
  -- Blades of Wrynn
  b = F:Won(ITEMW, "MS", "guild")
  ok(b.strips[1]:IsShown() and b.strips[F.STRIPS]:IsShown() and b.logo:IsShown(), "the cloth (in strips) and the logo")
  eq(b.title:GetText(), "YOU WON!")
  ok(b.title:IsShown())
  eq(b:GetScale(), F.GUILD_SCALE, "smaller")
  -- the wind: the strips ripple up and down as time goes on
  local function tops()
    local t = {}
    for i = 1, F.STRIPS do local _, _, _, _, y = b.strips[i]:GetPoint(1) table.insert(t, y) end
    return t
  end
  sepgp_anim_off = nil
  local before = tops()
  F:BannerTick(b, 0.5)
  local after, moved = tops(), false
  for i = 1, F.STRIPS do if math.abs(after[i] - before[i]) > 0.01 then moved = true end end
  ok(moved, "the cloth moves in the wind")
  -- the logo's blue fire flickers and throws embers
  ok(b.logoFire:IsShown() and b.tongues[1]:IsShown(), "the logo's fire")
  local a1 = b.logoFire:GetAlpha()
  F:BannerTick(b, 0.37)
  ok(math.abs(b.logoFire:GetAlpha() - a1) > 0.001, "it flickers")
  local embers = 0
  for _, q in ipairs(b.particles) do if q.alive and q.kind == "ember" then embers = embers + 1 end end
  ok(embers > 0, "embers rise from the logo")
  sepgp_anim_off = true
  eq(b.flatBg[4], 0, "no box: the cloth is the banner")
  -- Raid warning: one big line, no box
  b = F:Won(ITEMW, "MS", "warning")
  ok(string.find(b.item:GetText(), "^You won .-Choker.-!$"), b.item:GetText())
  eq(b.flatBg[4], 0)
  -- the chosen style by default
  A:SetPref("bannerStyle", "glory")
  b = F:Won(ITEMW, "MS")
  eq(b.style, "glory")
  -- sparks (Glory) and confetti, only with animations on
  local alive = function()
    local n = 0
    for _, p in ipairs(b.particles) do if p.alive then n = n + 1 end end
    return n
  end
  eq(alive(), 0, "animations off: none")
  sepgp_anim_off = nil
  A:SetPref("bannerConfetti", true)
  b = F:Won(ITEMW, "MS")
  eq(alive(), 18 + 60, "sparks and confetti")
  ok(b.fx:IsShown(), "moving")
  -- confetti from the banner's corners, turning over (its width changes)
  local piece
  for _, q in ipairs(b.particles) do if q.kind == "confetti" then piece = q break end end
  wow.advance(0.5)
  ok(piece.tex:IsShown(), "flying")
  -- stars twinkle while it is shown; all gone once it has closed
  wow.advance(9)
  eq(alive(), 0, "gone after a few seconds")
  ok(not b.fx:IsShown(), "stopped")
  -- the other celebrations
  local count = function(kind)
    local n = 0
    for _, q in ipairs(b.particles) do if q.alive and q.kind == kind then n = n + 1 end end
    return n
  end
  A:SetPref("bannerStyle", "classic")
  local function others()
    local n = 0
    for _, q in ipairs(b.particles) do
      if q.alive and q.kind ~= "spark" and q.kind ~= "star" and q.kind ~= "confetti" then n = n + 1 end
    end
    return n
  end
  for _, e in ipairs(F.EXTRAS) do
    A:SetPref("bannerExtra", e[1])
    b = F:Won(ITEMW, "MS")
    if e[1] == "random" then ok(b.extra and b.extra ~= "random", "random picks one: " .. tostring(b.extra))
    else eq(b.extra, e[1]) end
    if e[1] == "confetti" then ok(count("confetti") > 0, "confetti")
    elseif e[1] ~= "random" then ok(others() > 0, e[2] .. " flies") eq(count("confetti"), 0, e[2] .. ": no confetti") end
    -- it runs to the end without an error
    for _ = 1, 140 do wow.advance(0.1) end
    eq(alive(), 0, e[2] .. " is over")
  end
  -- the crossed blades are behind the banner
  A:SetPref("bannerExtra", "blades")
  b = F:Won(ITEMW, "MS")
  local blades = 0
  for _, q in ipairs(b.particles) do if q.alive and q.kind == "blade" then blades = blades + 1 ok(q.behind, "behind") end end
  eq(blades, 2)
  ok(b.back:IsShown(), "the frame behind is shown")
  wow.advance(9)
  -- the loot bag bursts into coins and gems
  A:SetPref("bannerExtra", "lootbag")
  b = F:Won(ITEMW, "MS")
  eq(count("bag"), 1)
  for _ = 1, 15 do wow.advance(0.1) end
  ok(count("coins") > 0 and count("gems") > 0, "it spills out")
  wow.advance(9)
  -- how much: light is fewer than heavy
  A:SetPref("bannerExtra", "snow")
  A:SetPref("bannerAmount", "light")
  b = F:Won(ITEMW, "MS")
  local few = count("snow")
  wow.advance(12)
  A:SetPref("bannerAmount", "heavy")
  b = F:Won(ITEMW, "MS")
  ok(count("snow") > few * 2, few .. " < " .. count("snow"))
  wow.advance(12)
  -- never more than MAX_PARTICLES on a banner, however much is asked for
  A:SetPref("bannerExtra", "comets")
  b = F:Won(ITEMW, "MS")
  for _ = 1, 3 do F:Celebrate(b, "snow", "classic") end
  for _ = 1, 30 do wow.advance(0.1) end
  ok(table.getn(b.particles) <= F.MAX_PARTICLES, table.getn(b.particles) .. " textures")
  wow.advance(14)
  A:SetPref("bannerAmount", "normal")
  -- in the item's colours: the confetti takes the item's quality colour
  A:SetPref("bannerExtra", "confetti")
  A:SetPref("bannerExtraItem", true)
  b = F:Won(ITEMW, "MS")
  local mine, others2 = 0, 0
  for _, q in ipairs(b.particles) do
    if q.alive and q.kind == "confetti" then
      local in_ = false
      for _, c in ipairs(b.itemPal) do if q.color == c then in_ = true end end
      if in_ then mine = mine + 1 else others2 = others2 + 1 end
    end
  end
  ok(mine > 0 and others2 == 0, "the item's colours only")
  wow.advance(9)
  A:SetPref("bannerExtraItem", false)
  -- fireworks: the rockets burst into sparks
  A:SetPref("bannerExtra", "fireworks")
  b = F:Won(ITEMW, "MS")
  local burst = false
  for _ = 1, 20 do wow.advance(0.1) if count("burst") > 0 then burst = true end end
  ok(burst, "rockets burst")
  wow.advance(9)
  A:SetPref("bannerExtra", "confetti")
  sepgp_anim_off = true
  b:Hide()
end)

test("Settings > Alerts: banner style, Try it, confetti; the preview follows", function()
  setup({})
  UI:State().previewHidden = nil
  UI:Open("prefs")
  local p = UI.pages.prefs
  p:ShowSection("alerts")
  eq(p.bannerStyle.label:GetText(), "Classic")
  local tried
  local won = sepgp_fx.Won
  sepgp_fx.Won = function(_, link, detail, style) tried = style or A:Pref("bannerStyle") end
  click(p.tryBanner)
  eq(tried, "classic")
  sepgp_fx.Won = won
  local P = sepgp_preview
  for _, st in ipairs(sepgp_fx.BANNER_STYLES) do
    A:SetPref("bannerStyle", st[1])
    A:SetPref("bannerConfetti", true)
    local t = 0
    while t < P.scenes.alerts.period do P.scenes.alerts:update(t) t = t + 0.1 end
    P.scenes.alerts:update(4)
    ok(string.find(P.frame.caption:GetText(), st[2], 1, true), P.frame.caption:GetText())
    ok(string.find(P.frame.caption:GetText(), "confetti", 1, true), "confetti said")
  end
  -- the celebration picked is named, and its picker follows the tick box
  A:SetPref("bannerExtra", "fireworks") p:Refresh()
  eq(p.extraPick.label:GetText(), "Fireworks")
  P.scenes.alerts:update(4)
  ok(string.find(P.frame.caption:GetText(), "fireworks", 1, true), P.frame.caption:GetText())
  eq(p.amountPick.label:GetText(), "Normal")
  ok(p.itemCol:IsShown())
  A:SetPref("bannerConfetti", false) p:Refresh()
  eq(p.extraPick.enabledState, false)
  eq(p.amountPick.enabledState, false)
  A:SetPref("bannerExtra", "confetti") A:SetPref("bannerConfetti", true)
  -- banner off: its style can't be picked
  A:SetPref("banner", false) p:Refresh()
  eq(p.bannerStyle.enabledState, false)
  UI.frame:Hide()
end)

test("Settings: sliders for sizes and opacity (sizes once let go, opacity at once)", function()
  setup({})
  UI:State().previewHidden = nil
  UI:Open("prefs")
  local p = UI.pages.prefs
  p:ShowSection("windows")
  eq(p.uiScale.valueText:GetText(), "100%")
  -- dragging the window size: nothing until let go
  p.uiScale:SetValue(85)
  eq(p.uiScale.valueText:GetText(), "85%", "the value as it moves")
  eq(A:Pref("uiScale"), 1, "not yet")
  this = p.uiScale p.uiScale.__scripts.OnMouseUp()
  eq(A:Pref("uiScale"), 0.85)
  eq(UI.frame:GetScale(), 0.85, "applied")
  -- steps: 87 snaps to 85, the mouse wheel steps by 5
  p.uiScale:SetValue(112) this = p.uiScale p.uiScale.__scripts.OnMouseUp()
  eq(A:Pref("uiScale"), 1.1)
  this, arg1 = p.uiScale, 1 p.uiScale.__scripts.OnMouseWheel()
  eq(A:Pref("uiScale"), 1.15)
  -- the popups' size: at once
  p.popScale:SetValue(70)
  eq(A:Pref("bidScale"), 0.7, "live")
  -- rows in pixels
  p.rowH:SetValue(21) this = p.rowH p.rowH.__scripts.OnMouseUp()
  eq(A:Pref("listRowH"), 21)
  eq(p.rowH.valueText:GetText(), "21 px")
  -- opacity, at once
  p:ShowSection("colors")
  p.winAlpha:SetValue(60)
  eq(A:Pref("winAlpha"), 0.6)
  eq(UI:Opacity("ui"), 0.6)
  -- Defaults: the sliders go back too
  click(p.previews.reset)
  eq(p.uiScale.valueText:GetText(), "100%")
  eq(p.winAlpha.valueText:GetText(), "95%")
  UI.frame:Hide()
end)

test("Colours: a wheel and presets for background, border or accent; over pfUI too", function()
  setup({})
  UI:Open("prefs")
  local p = UI.pages.prefs
  p:ShowSection("colors")
  local m = UI.frame
  m.SetBackdropColor = function(self, r, g, b, a) self.bgc = { r, g, b, a } end
  -- the wheel: your own background colour, at once (once a frame)
  eq(p.colorTarget, "bg")
  p.wheel:SetColorRGB(0.2, 0.1, 0.3)
  this = p.wheel p.wheel.__scripts.OnColorSelect()
  eq(A:Pref("bgColor"), "custom")
  wow.advance(0.1)
  eq(table.concat({ m.bgc[1], m.bgc[2], m.bgc[3] }, ","), "0.2,0.1,0.3", "on the window")
  ok(string.find(p.colorName:GetText(), "Your Own Colour"), p.colorName:GetText())
  -- presets for the border
  click(p.colorTargets.border)
  eq(p.colorTarget, "border")
  local gold
  for _, sw in ipairs(p.presets) do if sw.id == "gold" then gold = sw end end
  click(gold)
  eq(A:Pref("borderColor"), "gold")
  ok(gold.chip.__vcolor and gold.chip.__vcolor[1] > gold.chip.__vcolor[3], "the preset's colour (gold) on its chip")
  ok(gold.__bg[1] ~= 0.3, "the one picked stands out")
  ok(string.find(p.colorName:GetText(), "Border: .*Gold"), p.colorName:GetText())
  -- the accent: on the wheel too
  click(p.colorTargets.accent)
  p.wheel:SetColorRGB(0.1, 0.9, 0.4)
  this = p.wheel p.wheel.__scripts.OnColorSelect()
  eq(A:Pref("accent"), "custom")
  local t = UI:Accent()
  eq(table.concat(t, ","), "0.1,0.9,0.4")
  click(p.defaultBtn)
  eq(A:Pref("accent"), "gold")
  -- with pfUI: its colours until you pick one, then yours over them
  local bd = CreateFrame("Frame")
  bd.GetBackdropColor = function() return 0.1, 0.1, 0.1, 1 end
  bd.GetBackdropBorderColor = function() return 0.2, 0.2, 0.2, 1 end
  bd.SetBackdropColor = function(self, r, g, b, a) self.bgc = { r, g, b, a } end
  bd.SetBackdropBorderColor = function(self, r, g, b, a) self.bdc = { r, g, b, a } end
  local w = CreateFrame("Frame")
  sepgp_scale(w, "ui")
  w.backdrop = bd
  A:SetPref("bgColor", "dark") A:SetPref("borderColor", "grey")
  UI:LookFrame(w)
  eq(table.concat(bd.bgc, ","), "0.1,0.1,0.1,0.95", "pfUI's colour, our opacity")
  eq(bd.bdc[1], 0.2)
  A:SetPref("bgColor", "slate") A:SetPref("borderColor", "gold")
  UI:LookFrame(w)
  eq(table.concat(bd.bgc, ","), "0.04,0.05,0.1,0.95", "ours over pfUI")
  eq(bd.bdc[1], 0.62)
  A:SetPref("bgColor", "dark")
  UI:LookFrame(w)
  eq(bd.bgc[1], 0.1, "back to pfUI's")
  sepgp_anim_prefs = nil
  UI:ApplyLook()
  UI.frame:Hide()
end)

test("one window size for every page; the Settings preview sits inside it", function()
  setup({})
  UI:State().previewHidden = nil
  UI:Open("standings")
  local f = UI.frame
  local widths = {}
  local set = f.SetWidth
  f.SetWidth = function(self, v) table.insert(widths, v) set(self, v) end
  UI:ShowTab("prefs")
  UI.pages.prefs:ShowSection("bid")
  eq(table.getn(widths), 0, "the window keeps its width")
  eq(sepgp_preview.side, "inside", "inside the window")
  local pt, rel = sepgp_preview.frame:GetPoint(1)
  ok(rel == UI.content, "right of the page")
  eq(UI.SETTINGS_W, 942 - 28 - UI.PREVIEW_ROOM, "the settings: the page less the preview's room")
  UI:ShowTab("standings")
  UI:ShowTab("gbank", "crafters")
  eq(table.getn(widths), 0, "still the same width")
  f.SetWidth = set
  f:Hide()
end)

test("dropdown lists open above the bid window and roll popup", function()
  setup({})
  UI:OpenMenu(nil, { { text = "Off" }, { text = "Right chat panel" } }, 120, true)
  eq(BoWEPGPMenu:GetFrameStrata(), "TOOLTIP")
  ok(BoWEPGPMenu:IsShown())
  UI:CloseMenu()
end)

test("Settings > Alerts: the celebrations, grouped in two columns, play in the preview under the mouse", function()
  setup({})
  UI:State().previewHidden = nil
  UI:Open("prefs")
  local p = UI.pages.prefs
  p:ShowSection("alerts")
  A:SetPref("bannerConfetti", true) p:Refresh()
  click(p.extraPick)
  local m = BoWEPGPMenu
  ok(m:IsShown(), "open")
  local titles, cols, picks = {}, {}, 0
  for _, r in ipairs(m.rows) do
    if r:IsShown() then
      local _, _, _, x = r:GetPoint(1)
      cols[x] = true
      if r.isTitle then table.insert(titles, r.label:GetText()) else picks = picks + 1 end
    end
  end
  eq(table.concat(titles, ","), "Party,Sky,Guild,Loot,Surprise")
  eq(picks, table.getn(sepgp_fx.EXTRAS), "every one listed once")
  local n = 0
  for _ in pairs(cols) do n = n + 1 end
  eq(n, 2, "two columns")
  -- the mouse on "Lion's roar": the preview plays it; closing goes back
  local roar
  for _, r in ipairs(m.rows) do if r:IsShown() and r.label:GetText() == "Lion's Roar" then roar = r end end
  this = roar roar.__scripts.OnEnter()
  eq(sepgp_preview.tryExtra, "roar")
  sepgp_preview.scenes.alerts:update(1)
  eq(sepgp_preview.scenes.alerts.banner.extra, "roar", "played at once")
  -- picking it sets it
  this = roar roar.__scripts.OnClick()
  eq(A:Pref("bannerExtra"), "roar")
  m.__scripts.OnHide()
  eq(sepgp_preview.tryExtra, nil, "back to the one picked")
  A:SetPref("bannerExtra", "confetti")
  UI.frame:Hide()
end)

test("Settings lists: the preview plays the option under the mouse (here: banner style)", function()
  setup({})
  UI:State().previewHidden = nil
  UI:Open("prefs")
  local p = UI.pages.prefs
  p:ShowSection("alerts")
  A:SetPref("banner", true) A:SetPref("bannerStyle", "classic") p:Refresh()
  click(p.bannerStyle)
  local m, glory = BoWEPGPMenu
  for _, r in ipairs(m.rows) do if r:IsShown() and r.label:GetText() == "Glory" then glory = r end end
  this = glory glory.__scripts.OnEnter()
  eq(sepgp_preview.try.bannerStyle, "glory")
  sepgp_preview.scenes.alerts:update(1)
  eq(sepgp_preview.scenes.alerts.banner.style, "glory", "played at once")
  eq(A:Pref("bannerStyle"), "classic", "not saved")
  m.__scripts.OnHide()
  eq(sepgp_preview.try.bannerStyle, nil, "back")
  UI.frame:Hide()
end)

test("settings: a text that wraps onto more lines pushes what's under it down", function()
  setup({})
  local sct = CreateFrame("Frame", nil, UIParent)
  sct.GetHeight = function() return 300 end
  local hs = {}
  sct.SetHeight = function(self, v) table.insert(hs, v) end
  local card = CreateFrame("Frame", nil, sct)
  card.flowSection = sct
  local label = card:CreateFontString()
  label:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -40) label.flowWrap = true
  label:SetText("BoW-EPGP windows")
  label.GetHeight = function() return 14 end
  local grey = card:CreateFontString()
  grey:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -58) grey.flowWrap = true grey.sepgpWidth = 200
  grey:SetText("This window, the master looter's roll window and the other windows. Applied when you let go.")
  grey.GetHeight = function() return 42 end      -- three lines at a bigger text size
  local slider = CreateFrame("Slider", nil, card)
  slider:SetPoint("TOPLEFT", card, "TOPLEFT", 300, -38)
  local next = card:CreateFontString()
  next:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -92)
  local nextSlider = CreateFrame("Slider", nil, card)
  nextSlider:SetPoint("TOPLEFT", card, "TOPLEFT", 300, -90)
  card.GetRegions = function() return label, grey, next end
  card.GetChildren = function() return slider, nextSlider end
  local pushed = UI:Reflow(card)
  ok(pushed > 0, "pushed: " .. pushed)
  local _, _, _, _, y = next:GetPoint(1)
  ok(y <= -58 - 42, "the next label is under the text: " .. y)
  _, _, _, _, y = nextSlider:GetPoint(1)
  eq(y, -90 - pushed, "its slider too")
  _, _, _, _, y = slider:GetPoint(1)
  eq(y, -38, "what's beside it stays")
  eq(hs[table.getn(hs)], 300 + pushed, "the section grows")
  -- back to a smaller text: back in place
  grey.GetHeight = function() return 28 end
  eq(UI:Reflow(card), 0)
  _, _, _, _, y = next:GetPoint(1)
  eq(y, -92)
end)

test("settings: the window grows for a section that needs more room, and keeps that height", function()
  setup({})
  UI:Open("standings")
  local f = UI.frame
  local hs = {}
  f.SetHeight = function(self, v) table.insert(hs, v) end
  UI:ShowTab("prefs")
  local p = UI.pages.prefs
  p:ShowSection("windows")
  local s = p.sections.windows
  s.GetHeight = function() return 560 end
  p:Fit()
  eq(hs[table.getn(hs)], 560 + 44 + 40 + 106, "taller (the section, under its head)")
  local n = table.getn(hs)
  UI:ShowTab("standings")
  eq(table.getn(hs), n, "the same height on the other pages: no jump")
  eq(UI:State().extraH, 560 + 44 + 40 + 106 - 600, "remembered for the next time the window opens")
  f:Hide()
end)

test("the preview has no close button: Settings' \"...\" hides and shows it", function()
  setup({})
  UI:State().previewHidden = nil
  UI:Open("prefs")
  local p = UI.pages.prefs
  p:ShowSection("windows")
  local P = sepgp_preview
  ok(not P.frame.closeBtn.__shown, "no X on the preview")
  local function item(name)
    for _, it in ipairs(p.head.moreFn()) do if it.text == name then return it end end
  end
  ok(item("Hide the Preview") and not item("Show the Preview"), "Hide in the menu while it shows")
  item("Hide the Preview").func()
  ok(UI:State().previewHidden, "hidden")
  ok(item("Show the Preview") and not item("Hide the Preview"), "then Show")
  item("Show the Preview").func()
  ok(not UI:State().previewHidden, "back")
  UI.frame:Hide()
end)

runTests()
