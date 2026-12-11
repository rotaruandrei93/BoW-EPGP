-- tour.lua
-- A short tour for new members, the first time a character opens the window:
-- what EP, GP and PR are, then the things a raider uses, each pointed at on
-- screen with an arrow and a gold frame: your own row in the Standings, a
-- sample bid window, raid sign-ups, the wishlist, the Guild pages, Settings
-- and the minimap icon (officers get one more step for their menu).
-- Back / Next / Skip; the minimap menu has "Tour" to see it again.
-- Characters that used the window before this came get a one-time hint
-- where to find it instead.
-- Loaded after ui.lua. WoW 1.12 / Lua 5.0 compatible.

local T = {}
sepgp_tour = T
local A, UI = sepgp_anim, sepgp_ui

local function admin() return sepgp._isAdmin and sepgp._isAdmin() end
local function tab(key) return function() return UI.tabButtons and UI.tabButtons[key] end end
local function group(key) return function() return UI.groupButtons and UI.groupButtons[key] end end

local SAMPLE = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"
local GOLD, GREEN, RED = "|cffffd100", "|cff7bd88f", "|cffff8a6a"

-- a sample bid window to point at (none while a real bid is open)
local function showSample()
  if sepgp._runningBid or sepgp._awaitingAward then return end
  local pop = sepgp.CreateBidPopup and sepgp:CreateBidPopup()
  if pop and pop:IsShown() and not pop.closed and not T.sample then return end
  local ok = pcall(function() sepgp:ShowBidPopup(SAMPLE, "[Choker of the Firelord]", 50, UnitName("player")) end)
  if ok then T.sample = pop end
end
local function hideSample()
  if T.sample then T.sample:Hide() T.sample = nil end
end

-- each step: title, text, target() (nil: the middle of the window), the page
-- to show, officers only, and what to do on the way in and out
T.STEPS = {
  { title = "Welcome to BoW-EPGP!",
    text = "Loot is shared out by points, and it only takes a minute to learn.\n\n"
      .. GREEN .. "EP|r (effort points): you earn them by raiding. Boss kills, being on time, standby.\n"
      .. RED .. "GP|r (gear points): you spend them when you win an item.\n"
      .. GOLD .. "PR = EP / GP|r: your priority. The highest PR wins the item.",
    page = "standings" },
  { title = "Your place",
    text = "This is you: your EP, GP and PR, and your place in the guild. Your row stays on top while the list "
      .. "scrolls. Raid more and win less, and you climb.\n\nRight-click any name to see their points history.",
    target = function()
      local p = UI.pages and UI.pages.standings
      if p and p.pin and p.pin:IsShown() then return p.pin end
      return UI.tabButtons and UI.tabButtons.standings
    end, page = "standings" },
  { title = "Bidding on loot",
    text = "When the master looter puts an item up, this window pops up. Click " .. GOLD .. "MS|r (main spec), "
      .. "FLEX, OS (off spec, cheaper) or TM (transmog, free and rolled). Each button shows what it costs, and "
      .. "the window shows where you'd stand.\n\nYou can also whisper the master looter MS, OS or PASS. "
      .. "Closed it by mistake? Type /bowepgp bid.",
    target = function() return T.sample end, enter = showSample, leave = hideSample },
  { title = "Raid sign-ups",
    text = "The guild's raids from Discord. Link Discord once, then pick your role and press Sign up, "
      .. "or Late, Maybe, Bench or Absent. Soft-reserve your items here too, or in the Soft-res page.",
    target = tab("calendar"), page = "calendar" },
  { title = "Your wishlist",
    text = "Add the items you're after. When one drops you're told, and entering a raid tells you which of "
      .. "them can drop there.\n\nQuick way: type /bowepgp want and shift-click the item.",
    target = tab("wishlist"), page = "wishlist" },
  { title = "The guild",
    text = "The guild bank (ask for an item with one click), who can craft what, and who's attuned to "
      .. "which raid.",
    target = group("guild"), page = "gbank" },
  { title = "For officers",
    text = "Your menu: Points gives EP and GP, Raid night has the checklist and the night's summary, "
      .. "Decay & Backups keeps everyone's points safe.",
    target = group("officer"), page = "points", officer = true },
  { title = "Make it yours",
    text = "Sizes, colours, the bid window's look and where it pops up, the \"You won!\" banner, sounds. "
      .. "Every change shows in a preview.",
    target = group("prefs"), page = "prefs" },
  { title = "The minimap icon",
    text = "Hover it for your points and place, click it to open this window, right-click it for a quick menu. "
      .. "\"Tour\" in that menu shows this again.\n\nHave fun raiding!",
    target = function() return sepgp.minimapFrame end },
}

local function steps()
  local out = {}
  for _, s in ipairs(T.STEPS) do if not s.officer or admin() then table.insert(out, s) end end
  return out
end

local W = 320

local function frame()
  if T.frame then return T.frame end
  local f = CreateFrame("Frame", "BoWEPGPTour", UIParent)
  if sepgp_scale then sepgp_scale(f, "ui") end
  f:SetWidth(W) f:SetHeight(140)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:EnableMouse(true)
  UI.flat(f, 0.05, 0.05, 0.06, 0.98, 1, 0.82, 0)
  table.insert(UISpecialFrames, "BoWEPGPTour")
  f.title = UI.text(f, "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
  f.step = UI.text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
  f.step:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -12)
  f.body = UI.text(f, "GameFontHighlightSmall", nil, nil, nil, "LEFT")
  f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -30)
  f.body:SetWidth(W - 24) f.body.sepgpWidth = W - 24
  f.next = UI.button(f, "Next", function() T:Go(T.at + 1) end)
  f.next:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 12)
  f.back = UI.button(f, "Back", function() T:Go(T.at - 1) end)
  f.back:SetPoint("RIGHT", f.next, "LEFT", -6, 0)
  f.skip = UI.button(f, "Skip tour", function() T:Stop() end)
  f.skip:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 12)
  -- how far along: a thin bar along the bottom edge
  local track = f:CreateTexture(nil, "ARTWORK")
  track:SetTexture(1, 1, 1, 0.08)
  track:SetHeight(3)
  track:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 1, 1)
  track:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  local bar = f:CreateTexture(nil, "OVERLAY")
  bar:SetTexture(1, 0.82, 0, 0.9)
  bar:SetHeight(3)
  bar:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", 0, 0)
  f.bar = bar
  -- the arrow from the box to what the step is about
  local arrow = f:CreateTexture(nil, "OVERLAY")
  arrow:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\caret")
  arrow:SetWidth(22) arrow:SetHeight(22)
  arrow:SetVertexColor(1, 0.82, 0)
  arrow:Hide()
  f.arrow = arrow
  -- a gold frame around it, gently pulsing
  local mark = CreateFrame("Frame", nil, UIParent)
  mark:SetFrameStrata("FULLSCREEN_DIALOG")
  mark:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
  mark:SetBackdropBorderColor(1, 0.82, 0, 1)
  mark:Hide()
  f.mark = mark
  f:SetScript("OnHide", function()
    mark:Hide()
    A:Stop(mark, "pulse")
    local s = T.list and T.at and T.list[T.at]
    if s and s.leave then s.leave() end
  end)
  T.frame = f
  return f
end

-- where the box goes: beside a small target (a menu button, the minimap
-- icon), under or over a wide one, whichever side has room
local function place(f, target)
  local okE, l, r, t, b, sw, sh, ts, fs = pcall(function()
    return target:GetLeft(), target:GetRight(), target:GetTop(), target:GetBottom(),
      UIParent:GetWidth(), UIParent:GetHeight(), target:GetEffectiveScale(), f:GetEffectiveScale()
  end)
  local side = "below"
  if okE and l and r and t and b and sw and sh then
    local us = UIParent:GetEffectiveScale()
    local k = (ts or 1) / (us or 1)                 -- target units to screen units
    local fw, fh = W * (fs or 1) / (us or 1), (f:GetHeight() or 140) * (fs or 1) / (us or 1)
    local narrow = (r - l) * k < 220
    if narrow and r * k + 30 + fw < sw then side = "right"
    elseif narrow and l * k - 30 - fw > 0 then side = "left"
    elseif b * k - 30 - fh > 0 then side = "below"
    else side = "above" end
  end
  local a = f.arrow
  a:ClearAllPoints()
  if side == "right" then
    f:SetPoint("LEFT", target, "RIGHT", 24, 0)
    a:SetPoint("RIGHT", f, "LEFT", 2, 0)
    a:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)           -- the tip to the left
  elseif side == "left" then
    f:SetPoint("RIGHT", target, "LEFT", -24, 0)
    a:SetPoint("LEFT", f, "RIGHT", -2, 0)
    a:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1)           -- the tip to the right
  elseif side == "below" then
    f:SetPoint("TOP", target, "BOTTOM", 0, -24)
    a:SetPoint("BOTTOM", f, "TOP", 0, -2)
    a:SetTexCoord(0, 1, 1, 0)                       -- the tip up
  else
    f:SetPoint("BOTTOM", target, "TOP", 0, 24)
    a:SetPoint("TOP", f, "BOTTOM", 0, 2)
    a:SetTexCoord(0, 1, 0, 1)                       -- the tip down
  end
  a:Show()
  return side
end

-- (stay: leave the window on the page it opened on)
function T:Go(i, stay)
  local list = steps()
  if i < 1 then i = 1 end
  local old = self.list and self.at and self.list[self.at]
  if old and old.leave and old ~= list[i] then old.leave() end
  if i > table.getn(list) then self:Stop() return end
  self.list, self.at = list, i
  local s = list[i]
  if s.page and not stay and UI.frame and UI.frame:IsShown() then UI:ShowTab(s.page) end
  if s.enter then s.enter() end
  local f = frame()
  f.title:SetText(s.title)
  f.body:SetText(s.text)
  local n = table.getn(list)
  f.step:SetText(string.format("%d of %d", i, n))
  f.next.label:SetText(i == n and "Done" or "Next")
  if i == 1 then f.back:Hide() else f.back:Show() end
  if i == n then f.skip:Hide() else f.skip:Show() end
  f.bar:SetWidth(math.max(1, (W - 2) * i / n))
  local th = (sepgp_textHeight and sepgp_textHeight(f.body, 12)) or f.body:GetHeight() or 40
  f.body:SetHeight(th)
  f:SetHeight(math.max(110, 30 + th + 50))
  f:ClearAllPoints()
  local target = s.target and s.target()
  if target and target:IsShown() then
    self.side = place(f, target)
    f.mark:ClearAllPoints()
    f.mark:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
    f.mark:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
    f.mark:Show()
    A:Loop(f.mark, "pulse", function(m, t)
      if not t then m:SetAlpha(1) return end
      m:SetAlpha(0.55 + 0.45 * math.abs(math.sin(t * 3)))
    end)
  else
    self.side = nil
    f.arrow:Hide()
    f.mark:Hide()
    A:Stop(f.mark, "pulse")
    if UI.frame and UI.frame:IsShown() then f:SetPoint("CENTER", UI.frame, "CENTER", 0, 0)
    else f:SetPoint("CENTER", UIParent, "CENTER", 0, 80) end
  end
  if not f:IsShown() then A:Open(f) end
end

function T:Start()
  UI:Open("standings")
  self:Go(1)
end

function T:Stop()
  UI:State().toured = true
  local s = self.list and self.at and self.list[self.at]
  if s and s.leave then s.leave() end
  self.list, self.at = nil, nil
  if self.frame then self.frame:Hide() end
end

-- the first time a character opens the window (not ones that used it
-- before: they get a hint where the tour is, once)
local open0 = UI.Open
function UI:Open(key)
  local st = self:State()
  local fresh = not st.toured and not st.tab
  open0(self, key)
  if st.toured == nil and not fresh then st.toured = true end
  if fresh and T.auto ~= false and not st.toured and not T.frame then
    st.toured = false
    st.tourHint = true
    T:Go(1, true)
  elseif not fresh and not st.tourHint and T.auto ~= false then
    st.tourHint = true
    if sepgp_fx and sepgp_fx.Toast then
      pcall(sepgp_fx.Toast, sepgp_fx, "New: a short tour of BoW-EPGP. Right-click the minimap icon, then Tour.", true)
    end
  end
end

-- GLOBALS: sepgp, sepgp_tour, sepgp_anim, sepgp_ui, sepgp_scale, sepgp_textHeight, sepgp_fx
