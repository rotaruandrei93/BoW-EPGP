-- tour.lua
-- A short tour of the window the first time a character opens it: what EP,
-- GP and PR are, the bid window, the tabs that matter most, the minimap
-- icon. Back / Next / Skip; the minimap menu has "Tour" to see it again.
-- Characters that used the window before this came are not shown it.
-- Loaded after ui.lua. WoW 1.12 / Lua 5.0 compatible.

local T = {}
sepgp_tour = T
local A, UI = sepgp_anim, sepgp_ui

local function admin() return sepgp._isAdmin and sepgp._isAdmin() end
local function tab(key) return function() return UI.tabButtons and UI.tabButtons[key] end end

-- { title, text, target() (nil: the window's middle), tab to show, officers only }
T.STEPS = {
  { "Welcome to BoW-EPGP", "Loot is shared by points. You earn |cff7bd88fEP|r (effort points) for raiding: boss kills, being on time. "
    .. "You are charged |cffff8a6aGP|r (gear points) when you win an item. |cffffd100PR = EP / GP|r, and the highest PR wins.",
    nil, "standings" },
  { "Standings", "Everyone's EP, GP and PR, highest PR first; your row is highlighted. Click a column to sort by it, "
    .. "right-click a name for their history.", tab("standings"), "standings" },
  { "The bid window", "When the master looter puts an item up, a bid window pops up: |cffffd100MS|r (main spec), FLEX, "
    .. "OS (off spec, cheaper), TM (transmog, free, rolled) or PASS. Each button shows what it costs, and the window "
    .. "shows where you'd stand.", nil, "standings" },
  { "EP/GP Log", "Every change to your points: when, how much, for which boss or item, and which officer gave it. "
    .. "Type your name in Player to see yours and how your PR moved.", tab("log"), "log" },
  { "Wishlist", "Keep a list of the items you want. When one is up for bids you're told, and entering a raid "
    .. "tells you which of them can drop there.", tab("wishlist"), "wishlist" },
  { "For officers", "Points gives EP and GP. Raid night has the start-of-raid checklist and the end-of-raid wrap-up. "
    .. "Decay & Backups keeps everyone's points safe, and Check notes compares the notes with the log.",
    tab("raidnight"), "raidnight", true },
  { "Settings", "Make it yours: sizes, colours, the bid window's look and where it pops up, the \"You won\" banner "
    .. "and its celebration, sounds.", tab("prefs"), "prefs" },
  { "The minimap icon", "Hover it for your points and place; click it to open this window; right-click it for a menu "
    .. "(\"Tour\" shows this again). Have fun raiding!", nil, nil },
}

local function steps()
  local out = {}
  for _, s in ipairs(T.STEPS) do if not s[5] or admin() then table.insert(out, s) end end
  return out
end

local function frame()
  if T.frame then return T.frame end
  local f = CreateFrame("Frame", "BoWEPGPTour", UIParent)
  if sepgp_scale then sepgp_scale(f, "ui") end
  f:SetWidth(300) f:SetHeight(140)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:EnableMouse(true)
  UI.flat(f, 0.05, 0.05, 0.06, 0.98, 1, 0.82, 0)
  table.insert(UISpecialFrames, "BoWEPGPTour")
  f.title = UI.text(f, "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
  f.step = UI.text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
  f.step:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -12)
  f.body = UI.text(f, "GameFontHighlightSmall", nil, nil, nil, "LEFT")
  f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -30)
  f.body:SetWidth(276) f.body.sepgpWidth = 276
  f.next = UI.button(f, "Next", function() T:Go(T.at + 1) end)
  f.next:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 10)
  f.back = UI.button(f, "Back", function() T:Go(T.at - 1) end)
  f.back:SetPoint("RIGHT", f.next, "LEFT", -6, 0)
  f.skip = UI.button(f, "Skip", function() T:Stop() end)
  f.skip:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 10)
  -- a gold frame around what the step is about
  local mark = CreateFrame("Frame", nil, UIParent)
  mark:SetFrameStrata("FULLSCREEN_DIALOG")
  mark:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
  mark:SetBackdropBorderColor(1, 0.82, 0, 1)
  mark:Hide()
  f.mark = mark
  f:SetScript("OnHide", function() mark:Hide() end)
  T.frame = f
  return f
end

-- (stay: leave the window on the tab it opened on)
function T:Go(i, stay)
  local list = steps()
  if i < 1 then i = 1 end
  if i > table.getn(list) then self:Stop() return end
  self.at = i
  local s = list[i]
  if s[4] and not stay and UI.frame and UI.frame:IsShown() then UI:ShowTab(s[4]) end
  local f = frame()
  f.title:SetText(s[1])
  f.body:SetText(s[2])
  f.step:SetText(string.format("%d of %d", i, table.getn(list)))
  f.next.label:SetText(i == table.getn(list) and "Done" or "Next")
  if i == 1 then f.back:Hide() else f.back:Show() end
  local th = (sepgp_textHeight and sepgp_textHeight(f.body, 12)) or f.body:GetHeight() or 40
  f:SetHeight(math.max(110, 30 + th + 46))
  f:ClearAllPoints()
  local target = s[3] and s[3]()
  if target and target:IsShown() then
    f:SetPoint("TOP", target, "BOTTOM", 0, -14)
    f.mark:ClearAllPoints()
    f.mark:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
    f.mark:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
    f.mark:Show()
  else
    f.mark:Hide()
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
  if self.frame then self.frame:Hide() end
end

-- the first time a character opens the window (not ones that used it before)
local open0 = UI.Open
function UI:Open(key)
  local st = self:State()
  local fresh = not st.toured and not st.tab
  open0(self, key)
  if st.toured == nil and not fresh then st.toured = true end
  if fresh and T.auto ~= false and not st.toured and not T.frame then
    st.toured = false
    T:Go(1, true)
  end
end

-- GLOBALS: sepgp, sepgp_tour, sepgp_anim, sepgp_ui, sepgp_scale, sepgp_textHeight
