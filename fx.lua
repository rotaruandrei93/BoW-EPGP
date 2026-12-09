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
local function banner()
  if F.banner then return F.banner end
  local b = CreateFrame("Button", "BoWEPGPWonBanner", UIParent)
  b:SetWidth(380) b:SetHeight(64)
  b:SetPoint("TOP", UIParent, "TOP", 0, -120)
  -- above the BoW-EPGP window (HIGH), below tooltips
  b:SetFrameStrata("FULLSCREEN_DIALOG")
  UI.flat(b, 0.05, 0.05, 0.06, 0.96, 1, 0.82, 0)
  local iconFrame = CreateFrame("Frame", nil, b)
  iconFrame:SetWidth(44) iconFrame:SetHeight(44)
  iconFrame:SetPoint("LEFT", b, "LEFT", 10, 0)
  UI.flat(iconFrame, 0, 0, 0, 1, 0.64, 0.21, 0.93)
  local icon = iconFrame:CreateTexture(nil, "ARTWORK")
  icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 2, -2)
  icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -2, 2)
  local shine = iconFrame:CreateTexture(nil, "OVERLAY")
  shine:SetAllPoints(icon)
  shine:SetTexture("Interface\\Buttons\\WHITE8X8")
  shine:SetBlendMode("ADD")
  shine:SetAlpha(0)
  local title = UI.text(b, "GameFontNormalLarge", 1, 0.82, 0, "LEFT")
  title:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 10, -1)
  title:SetText("You won!")
  local item = UI.text(b, "GameFontHighlight", nil, nil, nil, "LEFT")
  item:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
  local sub = UI.text(b, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  sub:SetPoint("TOPLEFT", item, "BOTTOMLEFT", 0, -2)
  b.icon, b.iconFrame, b.shine, b.title, b.item, b.sub = icon, iconFrame, shine, title, item, sub
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function() A:Close(this) end)
  b:SetScript("OnUpdate", function()
    if this.hideAt and GetTime() >= this.hideAt then this.hideAt = nil A:Close(this) end
  end)
  b:Hide()
  F.banner = b
  return b
end

-- link: the item; detail: e.g. "MS · 50 GP" (also the Settings preview)
function F:Won(link, detail)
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
  b.item:SetText(link or "?")
  b.sub:SetText(detail or "")
  local w = math.max(b.title:GetStringWidth() or 0, b.item:GetStringWidth() or 0, b.sub:GetStringWidth() or 0)
  b:SetWidth(math.max(260, w + 84))
  b.hideAt = GetTime() + (A:Pref("bannerSeconds") or self.BANNER_SECONDS)
  if b:IsShown() and not b.animClosing then b:Hide() end
  b:ClearAllPoints()
  b:SetPoint("TOP", UIParent, "TOP", 0, -120)
  A:Open(b, -24)
  b.shine:SetVertexColor(qc.r, qc.g, qc.b)
  A:Tween(b.shine, "alpha", 0.9, 0, A:Dur("windows", 0.9), function(t, v) t:SetAlpha(v) end)
  A:Tween(b, "border", { 1, 0.82, 0 }, { qc.r, qc.g, qc.b }, A:Dur("windows", 1.2), function(f, c) f:SetBackdropBorderColor(c[1], c[2], c[3], 1) end)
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
