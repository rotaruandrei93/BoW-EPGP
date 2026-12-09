-- fx.lua
-- Touches on top of the window (all use anim.lua, all follow its off switch):
--   * Toasts: while the window is open, BoW-EPGP's chat messages ("Award
--     sent", "Price saved", "Undo done"...) also show as a small note in the
--     window's bottom-right corner for a few seconds. The chat line stays.
--   * "You won" banner: when the raid announcement says you won an item, a
--     banner with the item slides in at the top of the screen (with a sound,
--     /bowepgp winsound off or the Settings tab mutes it). Click to close.
--   * Minimap icon glow: the icon glows while something needs you (pending
--     trades for officers, a bid window you haven't answered, a new error).
--     Its tooltip says what.
-- Loaded after ui.lua. WoW 1.12 / Lua 5.0 compatible.

local F = { toasts = {}, pool = {} }
sepgp_fx = F
local A, UI = sepgp_anim, sepgp_ui

F.TOAST_SECONDS = 4
F.MAX_TOASTS = 3
F.TOAST_W = 340
F.BANNER_SECONDS = 6

---------------------------------------------------------------------------
-- Toasts
---------------------------------------------------------------------------
local function newToast()
  local t = table.remove(F.pool)
  if t then return t end
  t = CreateFrame("Frame", nil, UI.frame)
  UI.flat(t, 0.07, 0.07, 0.08, 0.97, 0.42, 0.35, 0.12)
  local bar = t:CreateTexture(nil, "ARTWORK")
  bar:SetTexture(1, 0.82, 0, 1)
  bar:SetWidth(2)
  bar:SetPoint("TOPLEFT", t, "TOPLEFT", 1, -1)
  bar:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", 1, 1)
  t.text = UI.text(t, "GameFontHighlightSmall", nil, nil, nil, "LEFT")
  t.text:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -6)
  t.text:SetWidth(F.TOAST_W - 20)
  t:SetWidth(F.TOAST_W)
  return t
end

-- toasts tick on their own (not with the animations): they go away even
-- with animations off
local ticker = CreateFrame("Frame")
ticker:Hide()
ticker:SetScript("OnUpdate", function() F:Tick() end)

-- force: show it even with toasts turned off (the Settings preview)
function F:Toast(msg, force)
  if not force and not A:Pref("toasts") then return end
  if not (UI.frame and UI.frame:IsShown() and not UI.frame.animClosing) then return end
  msg = tostring(msg or "")
  if msg == "" then return end
  local t = newToast()
  t:SetParent(UI.frame)
  t:SetFrameLevel((UI.frame:GetFrameLevel() or 1) + 20)
  t.text:SetText(msg)
  t:SetHeight(math.max(14, t.text:GetHeight() or 14) + 12)
  t.born, t.y = GetTime(), nil
  t:Hide()
  table.insert(self.toasts, t)
  while table.getn(self.toasts) > self.MAX_TOASTS do self:Drop(self.toasts[1], true) end
  self:Layout()
  A:Open(t, 0)
  ticker:Show()
  return t
end

-- newest at the bottom; the others slide up to make room
function F:Layout()
  local y = 34
  for i = table.getn(self.toasts), 1, -1 do
    local t = self.toasts[i]
    local to = y
    local put = function(f, v)
      f.y = v
      f:ClearAllPoints()
      f:SetPoint("BOTTOMRIGHT", UI.frame, "BOTTOMRIGHT", -14, v)
    end
    local d = A:Dur("windows", 0.15)
    if t.y then A:Tween(t, "y", t.y, to, d, put) else A:Stop(t, "y") put(t, to - 6) A:Tween(t, "y", to - 6, to, d, put) end
    y = y + (t:GetHeight() or 20) + 4
  end
end

function F:Drop(t, now)
  for i, x in ipairs(self.toasts) do if x == t then table.remove(self.toasts, i) break end end
  local function back(f) f:Hide() f:SetAlpha(1) f.y = nil table.insert(F.pool, f) end
  if now then
    A:Stop(t, "alpha") A:Stop(t, "y")
    t.animClosing = nil
    back(t)
  else
    A:Close(t, back)
  end
  self:Layout()
end

function F:Tick()
  local now = GetTime()
  local open = UI.frame and UI.frame:IsShown()
  for i = table.getn(self.toasts), 1, -1 do
    local t = self.toasts[i]
    if not open then self:Drop(t, true)
    elseif now - t.born >= (A:Pref("toastSeconds") or self.TOAST_SECONDS) and not t.animClosing then self:Drop(t) end
  end
  if table.getn(self.toasts) == 0 then ticker:Hide() end
end

-- every BoW-EPGP chat message also toasts while the window is open
local print0 = sepgp.defaultPrint
function sepgp:defaultPrint(msg)
  print0(self, msg)
  if not F.printing then
    F.printing = true
    pcall(F.Toast, F, msg)
    F.printing = nil
  end
end

---------------------------------------------------------------------------
-- "You won" banner
---------------------------------------------------------------------------
-- Styles (Settings > Alerts > Banner style):
--   classic  dark, gold border that turns the item's colour; slides down
--   glory    the item's colour glowing across it, a big title, sparks
--            flying off the icon; pops in
--   minimal  one slim line; fades in
--   center   no box: big outlined text in the middle of the screen, the
--            icon glowing above it; zooms in
--   guild    Blades of Wrynn: deep blue with a gold border; slides down
-- and Confetti, with any style.
F.BANNER_STYLES = {
  { "classic", "Classic" }, { "glory", "Glory" }, { "minimal", "Minimal" },
  { "center", "Center stage" }, { "guild", "Blades of Wrynn" },
}
local CONFETTI = { { 1, 0.82, 0 }, { 0.2, 0.55, 1 }, { 1, 0.35, 0.35 }, { 0.45, 0.9, 0.5 }, { 0.8, 0.5, 1 }, { 1, 1, 1 } }
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- a size and an outline for a text (the banner keeps its own sizes)
local function font(fs, size, outline)
  local path = GameFontNormal:GetFont()
  if path then fs:SetFont(path, size, outline and "OUTLINE" or "") end
end

-- overshoots a little, then settles (a "pop")
local function back(p)
  local c1 = 1.70158
  local q = p - 1
  return 1 + (c1 + 1) * q * q * q + c1 * q * q
end

-- particles: sparks off the icon, confetti falling from the banner
local function particle(b)
  for _, p in ipairs(b.particles) do if not p.alive then return p end end
  local t = b.fx:CreateTexture(nil, "OVERLAY")
  t:SetTexture(WHITE)
  local p = { tex = t }
  table.insert(b.particles, p)
  return p
end
function F:Burst(b, kind, color)
  if not A:On("windows") then return end
  local n = (kind == "confetti") and 36 or 14
  local now = GetTime()
  local w = b:GetWidth() or 300
  for i = 1, n do
    local p = particle(b)
    p.alive, p.born, p.kind = true, now, kind
    local t = p.tex
    if kind == "confetti" then
      local c = CONFETTI[math.mod(i, table.getn(CONFETTI)) + 1]
      t:SetVertexColor(c[1], c[2], c[3], 1)
      t:SetBlendMode("BLEND")
      local s = 3 + math.random(4)
      t:SetWidth(s) t:SetHeight(s + math.random(3))
      p.x, p.y = math.random(math.floor(w)) - w / 2, 4
      p.vx, p.vy = (math.random() - 0.5) * 60, 40 + math.random() * 60
      p.life, p.phase = 2.2 + math.random(), math.random() * 6
    else
      t:SetVertexColor(color.r, color.g, color.b, 1)
      t:SetBlendMode("ADD")
      t:SetWidth(3) t:SetHeight(3)
      local ang = (i / n) * 6.283 + math.random() * 0.3
      local sp = 70 + math.random() * 60
      p.x, p.y = 0, 0
      p.vx, p.vy = math.cos(ang) * sp, math.sin(ang) * sp
      p.life, p.phase = 0.7 + math.random() * 0.3, 0
    end
    t:Show()
  end
  b.fx:Show()
end
local function stepParticles(b, dt)
  local any = false
  local now = GetTime()
  for _, p in ipairs(b.particles) do
    if p.alive then
      local age = now - p.born
      if age >= p.life then
        p.alive = nil
        p.tex:Hide()
      else
        any = true
        p.x = p.x + p.vx * dt
        if p.kind == "confetti" then
          p.vy = p.vy - 90 * dt           -- falls
          p.x = p.x + math.sin(age * 5 + p.phase) * 20 * dt   -- flutters
        else
          p.vx, p.vy = p.vx * 0.94, p.vy * 0.94
        end
        p.y = p.y + p.vy * dt
        p.tex:ClearAllPoints()
        if p.kind == "confetti" then
          p.tex:SetPoint("CENTER", b, "BOTTOM", p.x, p.y - 4)
        else
          p.tex:SetPoint("CENTER", b.iconFrame, "CENTER", p.x, p.y)
        end
        p.tex:SetAlpha(1 - math.max(0, (age - p.life * 0.6) / (p.life * 0.4)))
      end
    end
  end
  if not any then b.fx:Hide() end
end

local function banner()
  if F.banner then return F.banner end
  local b = CreateFrame("Button", "BoWEPGPWonBanner", UIParent)
  b:SetWidth(380) b:SetHeight(64)
  b:SetPoint("TOP", UIParent, "TOP", 0, -120)
  -- above the BoW-EPGP window (HIGH), below tooltips
  b:SetFrameStrata("FULLSCREEN_DIALOG")
  UI.flat(b, 0.05, 0.05, 0.06, 0.96, 1, 0.82, 0)
  -- a colour wash over the background (Glory, Blades of Wrynn)
  local grad = b:CreateTexture(nil, "BORDER")
  grad:SetTexture(WHITE)
  grad:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
  grad:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
  grad:Hide()
  local iconFrame = CreateFrame("Frame", nil, b)
  iconFrame:SetWidth(44) iconFrame:SetHeight(44)
  iconFrame:SetPoint("LEFT", b, "LEFT", 10, 0)
  UI.flat(iconFrame, 0, 0, 0, 1, 0.64, 0.21, 0.93)
  -- a soft glow behind the icon (Glory, Center stage)
  local glow = b:CreateTexture(nil, "ARTWORK")
  glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  glow:SetBlendMode("ADD")
  glow:SetPoint("CENTER", iconFrame, "CENTER", 0, 0)
  glow:Hide()
  local icon = iconFrame:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -2, 2)
  local shine = iconFrame:CreateTexture(nil, "OVERLAY")
  shine:SetAllPoints(icon)
  shine:SetTexture(WHITE)
  shine:SetBlendMode("ADD")
  shine:SetAlpha(0)
  local title = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  local item = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  local sub = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  sub:SetTextColor(0.66, 0.66, 0.66)
  b.icon, b.iconFrame, b.shine, b.title, b.item, b.sub, b.grad, b.glow = icon, iconFrame, shine, title, item, sub, grad, glow
  -- particles live on their own frame, above the banner
  local fx = CreateFrame("Frame", nil, b)
  fx:SetAllPoints(b)
  fx:SetFrameLevel((b:GetFrameLevel() or 1) + 5)
  fx:SetScript("OnUpdate", function() stepParticles(b, arg1 or 0.03) end)
  fx:Hide()
  b.fx, b.particles = fx, {}
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function() A:Close(this) end)
  b.t = 0
  b:SetScript("OnUpdate", function()
    this.t = this.t + (arg1 or 0.03)
    if this.hideAt and GetTime() >= this.hideAt then this.hideAt = nil A:Close(this) end
    -- the glow breathes
    if this.glow:IsShown() then
      local k = A:On("shine") and (0.55 + 0.35 * math.sin(this.t * 3)) or 0.7
      this.glow:SetAlpha(k)
    end
  end)
  b:Hide()
  F.banner = b
  return b
end

-- Lays the banner out in a style. qc: the item's quality colour.
function F:StyleBanner(b, style, qc, link, detail)
  local function place(fs, ...) fs:ClearAllPoints() fs:SetPoint(unpack(arg)) end
  -- also what a fade-in puts back at its end (anim.lua)
  local function bg(r, g, bl, a) b:SetBackdropColor(r, g, bl, a) b.flatBg = { r, g, bl, a } end
  b.style = style
  b.grad:Hide() b.glow:Hide()
  b.title:Show() b.sub:Show() b.iconFrame:Show()
  b.item:SetText(link or "?")
  b.sub:SetText(detail or "")
  b.title:SetTextColor(1, 0.82, 0)
  b.item:SetJustifyH("LEFT") b.title:SetJustifyH("LEFT") b.sub:SetJustifyH("LEFT")
  font(b.item, 13) font(b.sub, 10)
  local function iconAt(size, ...)
    b.iconFrame:SetWidth(size) b.iconFrame:SetHeight(size)
    place(b.iconFrame, unpack(arg))
  end
  local function widthFor(pad)
    local w = math.max(b.title:IsShown() and b.title:GetStringWidth() or 0, b.item:GetStringWidth() or 0, b.sub:GetStringWidth() or 0)
    return math.max(260, w + pad)
  end
  if style == "minimal" then
    b.title:Hide() b.sub:Hide()
    b.item:SetText("You won " .. (link or "?") .. ((detail and detail ~= "") and ("  |cffa8a8a8" .. detail .. "|r") or ""))
    iconAt(22, "LEFT", b, "LEFT", 5, 0)
    place(b.item, "LEFT", b.iconFrame, "RIGHT", 8, 0)
    b:SetHeight(32)
    b:SetWidth(math.max(200, (b.item:GetStringWidth() or 0) + 46))
    bg(0.05, 0.05, 0.06, 0.88)
    b:SetBackdropBorderColor(qc.r, qc.g, qc.b, 1)
    return { "TOP", 0, -130 }, "fade"
  elseif style == "center" then
    b.title:SetText("YOU WON!")
    font(b.title, 30, true) font(b.item, 17, true) font(b.sub, 12, true)
    b.title:SetJustifyH("CENTER") b.item:SetJustifyH("CENTER") b.sub:SetJustifyH("CENTER")
    iconAt(48, "TOP", b, "TOP", 0, -8)
    place(b.title, "TOP", b.iconFrame, "BOTTOM", 0, -10)
    place(b.item, "TOP", b.title, "BOTTOM", 0, -6)
    place(b.sub, "TOP", b.item, "BOTTOM", 0, -4)
    b.glow:SetWidth(120) b.glow:SetHeight(120) b.glow:SetVertexColor(qc.r, qc.g, qc.b) b.glow:Show()
    b:SetWidth(440) b:SetHeight(150)
    bg(0, 0, 0, 0)
    b:SetBackdropBorderColor(0, 0, 0, 0)
    return { "CENTER", 0, 140 }, "zoom"
  end
  -- the boxed ones: icon left, three lines
  local big = style == "glory"
  b.title:SetText(style == "guild" and "Blades of Wrynn  ·  You won!" or (big and "YOU WON!" or "You won!"))
  font(b.title, big and 22 or 16, big)
  iconAt(big and 52 or 44, "LEFT", b, "LEFT", big and 14 or 10, 0)
  place(b.title, "TOPLEFT", b.iconFrame, "TOPRIGHT", big and 14 or 10, big and 2 or -1)
  place(b.item, "TOPLEFT", b.title, "BOTTOMLEFT", 0, -3)
  place(b.sub, "TOPLEFT", b.item, "BOTTOMLEFT", 0, -2)
  b:SetHeight(big and 80 or 64)
  b:SetWidth(widthFor(big and 100 or 84))
  if big then
    bg(0.03, 0.03, 0.04, 0.97)
    b:SetBackdropBorderColor(qc.r, qc.g, qc.b, 1)
    b.grad:SetGradientAlpha("HORIZONTAL", qc.r, qc.g, qc.b, 0.5, qc.r, qc.g, qc.b, 0)
    b.grad:Show()
    b.title:SetTextColor(math.min(1, qc.r + 0.35), math.min(1, qc.g + 0.35), math.min(1, qc.b + 0.35))
    b.glow:SetWidth(110) b.glow:SetHeight(110) b.glow:SetVertexColor(qc.r, qc.g, qc.b) b.glow:Show()
    return { "TOP", 0, -110 }, "pop"
  elseif style == "guild" then
    bg(0.03, 0.07, 0.17, 0.97)
    b:SetBackdropBorderColor(1, 0.82, 0, 1)
    b.grad:SetGradientAlpha("VERTICAL", 0.02, 0.05, 0.12, 0, 0.15, 0.35, 0.75, 0.55)
    b.grad:Show()
    return { "TOP", 0, -120 }, "slide"
  end
  bg(0.05, 0.05, 0.06, 0.96)
  b:SetBackdropBorderColor(1, 0.82, 0, 1)
  return { "TOP", 0, -120 }, "slide"
end

-- link: the item; detail: e.g. "MS · 50 GP" (also the Settings preview);
-- style: one of F.BANNER_STYLES (default: the chosen one)
function F:Won(link, detail, style)
  local b = banner()
  local _, _, ref = string.find(link or "", "(item:[%-%d:]+)")
  local quality, tex
  if ref then
    local _n, _l, _m, _t, _s, _st, _e
    _n, _l, quality, _m, _t, _s, _st, _e, tex = GetItemInfo(ref)
  end
  b.icon:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
  local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] or { r = 0.64, g = 0.21, b = 0.93 }
  b.iconFrame:SetBackdropBorderColor(qc.r, qc.g, qc.b, 1)
  style = style or A:Pref("bannerStyle") or "classic"
  if b:IsShown() and not b.animClosing then b:Hide() end
  A:Stop(b, "zoom") A:Stop(b, "border")
  b:SetScale(1)
  local at, entry = self:StyleBanner(b, style, qc, link, detail)
  b.hideAt = GetTime() + (A:Pref("bannerSeconds") or self.BANNER_SECONDS)
  b:ClearAllPoints()
  b:SetPoint(at[1], UIParent, at[1], at[2], at[3])
  if entry == "slide" then
    A:Open(b, -24)
  else
    A:Open(b, 0)
    if entry ~= "fade" then
      -- grows from its anchor point: the offset is scaled along with it
      local from = (entry == "zoom") and 1.5 or 0.7
      A:Tween(b, "zoom", from, 1, A:Dur("windows", entry == "zoom" and 0.35 or 0.45), function(f, v)
        f:SetScale(v)
        f:ClearAllPoints()
        f:SetPoint(at[1], UIParent, at[1], at[2] / v, at[3] / v)
      end, nil, entry == "pop" and back or A.ease.out)
    end
  end
  b.shine:SetVertexColor(qc.r, qc.g, qc.b)
  A:Tween(b.shine, "alpha", 0.9, 0, A:Dur("windows", 0.9), function(t, v) t:SetAlpha(v) end)
  if style == "classic" then
    A:Tween(b, "border", { 1, 0.82, 0 }, { qc.r, qc.g, qc.b }, A:Dur("windows", 1.2), function(f, c) f:SetBackdropBorderColor(c[1], c[2], c[3], 1) end)
  end
  if style == "glory" or style == "center" then self:Burst(b, "spark", qc) end
  if A:Pref("bannerConfetti") then self:Burst(b, "confetti", qc) end
  if A:Pref("sound") then self:PlayWinSound() end
  return b
end

-- "[EPGP] Name won [Item] (MS) - Awarded 50 GP - PR: ..." (an alt: Main(Alt))
function F:OnRaidMessage(msg)
  local _, _, who, link, spec, rest = string.find(msg or "", "^%[EPGP%] (%S+) won (.-) %(([%a ]+)%)(.*)$")
  if not who or not A:Pref("banner") then return end
  local me = UnitName("player")
  local _, _, alt = string.find(who, "%((.-)%)$")
  if who ~= me and alt ~= me then return end
  -- the same announcement twice (two officers' addons): once
  if self.lastWon == msg and self.lastWonAt and GetTime() - self.lastWonAt < 10 then return end
  self.lastWon, self.lastWonAt = msg, GetTime()
  local _, _, gp = string.find(rest or "", "Awarded (%d+) GP")
  local detail = spec .. (gp and ("  ·  " .. gp .. " GP") or "")
  return self:Won(link, detail)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_RAID")
ev:RegisterEvent("CHAT_MSG_RAID_LEADER")
ev:SetScript("OnEvent", function() F:OnRaidMessage(arg1) end)

-- the sounds the banner can play: BoW-EPGP's own (Sounds\), the game's
-- coin sounds (kit = a PlaySound name the game's own windows use), Jackpot
-- (several of them in a row), or a file the player puts in Sounds\win.wav
local DIR = "Interface\\AddOns\\BoW-EPGP\\Sounds\\"
F.OWN_FILE = DIR .. "win.wav"
F.SOUNDS = {
  { "legendary", "Legendary", file = DIR .. "win_legendary.wav" },
  { "lootdrop", "Loot drop", file = DIR .. "win_lootdrop.wav" },
  { "coins", "Loot coins", kit = "LOOTWINDOWCOINSOUND" },
  { "jackpot", "Jackpot", seq = {
    { 0, "LOOTWINDOWCOINSOUND" }, { 0.12, "igBackPackCoinSelect" }, { 0.24, "LOOTWINDOWCOINSOUND" },
    { 0.38, "igBackPackCoinOK" }, { 0.55, "LOOTWINDOWCOINSOUND" }, { 0.75, "MONEYFRAMEOPEN" } } },
  { "purse", "Coin purse", kit = "igBackPackCoinSelect" },
  { "counted", "Coins counted", kit = "igBackPackCoinOK" },
  { "money", "Money window", kit = "MONEYFRAMEOPEN" },
  { "raidwarning", "Raid warning", kit = "RaidWarning" },
  { "readycheck", "Ready check", kit = "ReadyCheck" },
  { "own", "Your own file", file = F.OWN_FILE },
}

function F:Sound(key)
  for _, s in ipairs(self.SOUNDS) do if s[1] == key then return s end end
  return self.SOUNDS[1]
end

-- plays a sequence's later sounds on time (on its own: not an animation)
local queue = CreateFrame("Frame")
queue:Hide()
queue:SetScript("OnUpdate", function()
  local now, left = GetTime(), false
  for i = table.getn(F.queued or {}), 1, -1 do
    local q = F.queued[i]
    if now >= q[1] then PlaySound(q[2]) table.remove(F.queued, i) else left = true end
  end
  if not left then this:Hide() end
end)

-- key: which one (default: the chosen one)
function F:PlayWinSound(key)
  local s = self:Sound(key or A:Pref("winSound"))
  if s.seq then
    self.queued = {}
    for _, step in ipairs(s.seq) do
      if step[1] <= 0 then PlaySound(step[2]) else table.insert(self.queued, { GetTime() + step[1], step[2] }) end
    end
    if table.getn(self.queued) > 0 then queue:Show() end
  elseif s.kit then
    PlaySound(s.kit)
  else
    PlaySoundFile(s.file)
  end
  return s
end

-- /bowepgp winsound on | off | <name>
function F:SoundCommand(v)
  v = string.lower(v or "")
  local named
  for _, s in ipairs(self.SOUNDS) do if s[1] == v then named = s end end
  if named then
    A:SetPref("winSound", named[1])
    A:SetPref("sound", true)
    self:PlayWinSound()
  elseif v == "on" then A:SetPref("sound", true)
  elseif v == "off" then A:SetPref("sound", false)
  else A:SetPref("sound", not A:Pref("sound")) end
  if A:Pref("sound") then
    local names = {}
    for _, s in ipairs(self.SOUNDS) do table.insert(names, s[1]) end
    sepgp:defaultPrint(string.format("Win sound: %s. Others: /bowepgp winsound <%s>.", self:Sound(A:Pref("winSound"))[2], table.concat(names, " | ")))
  else
    sepgp:defaultPrint("No sound when you win an item.")
  end
  if UI.Refresh then UI:Refresh("prefs") end
end

---------------------------------------------------------------------------
-- Minimap icon glow
---------------------------------------------------------------------------
-- what needs you now: { "2 pending trades", ... }
function F:Attention()
  local out = {}
  if sepgp._isAdmin and sepgp._isAdmin() then
    local n = table.getn(sepgp._pendingTrades or {})
    if n > 0 then table.insert(out, string.format("%d pending trade%s", n, n == 1 and "" or "s")) end
  end
  local bid = sepgp_bid_popup
  if bid and bid:IsShown() and not bid.closed and not bid.currentBid then
    table.insert(out, "a bid window you haven't answered")
  end
  local D = sepgp_diag
  if D then
    local n = D:Count()
    if self.errorsSeen == nil or n < self.errorsSeen then self.errorsSeen = n end
    if n > self.errorsSeen then
      table.insert(out, string.format("%d new error%s (/bowepgp errors)", n - self.errorsSeen, n - self.errorsSeen == 1 and "" or "s"))
    end
  end
  return out
end

function F:SeenErrors()
  self.errorsSeen = sepgp_diag and sepgp_diag:Count() or 0
end

local function glowFor(owner)
  if owner.bowGlow then return owner.bowGlow end
  local g = owner:CreateTexture(nil, "OVERLAY")
  g:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  g:SetBlendMode("ADD")
  g:SetVertexColor(1, 0.82, 0)
  g:SetWidth(58) g:SetHeight(58)
  g:SetPoint("CENTER", owner, "CENTER", 0, 0)
  g:Hide()
  owner.bowGlow = g
  return g
end

function F:UpdateGlow()
  local owner = sepgp.minimapFrame
  if not (owner and owner.CreateTexture) then return end
  local g = glowFor(owner)
  local need = A:Pref("glow") and table.getn(self:Attention()) > 0
  if need and not g:IsShown() then
    g:Show()
    A:Loop(g, "pulse", function(t, tm)
      t:SetAlpha(tm and (0.45 + 0.4 * math.sin(tm * 3.5)) or 0.7)
    end)
  elseif not need and g:IsShown() then
    A:Stop(g, "pulse")
    g:Hide()
  end
  self.glowing = need
end

local check = CreateFrame("Frame")
check:SetScript("OnUpdate", function()
  this.t = (this.t or 0) - (arg1 or 0)
  if this.t > 0 then return end
  this.t = 1
  F:UpdateGlow()
end)

-- opening the Errors window counts them as seen
local errors0 = UI.Errors
function UI:Errors()
  local f = errors0(self)
  F:SeenErrors()
  return f
end

-- GLOBALS: sepgp, sepgp_fx, sepgp_anim, sepgp_ui, sepgp_diag, sepgp_bid_popup
