-- window.lua
-- The main window: its tabs and side menus, footer, opening a page and its
-- entrance. UI.kit: the parts, for pages in their own files.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local A = sepgp_anim
local function admin() return sepgp._isAdmin() end
local ENTRY, FULL_W, GROUPS, GROUP_OF, H, ICONS = shared.ENTRY, shared.FULL_W, shared.GROUPS, shared.GROUP_OF, shared.H, shared.ICONS
local NAV_GAP, NAV_W, ROW_H, W, ago, button = shared.NAV_GAP, shared.NAV_W, shared.ROW_H, shared.W, shared.ago, shared.button
local card, cards, checkbox, classText, closeButton, dropdown = shared.card, shared.cards, shared.checkbox, shared.classText, shared.closeButton, shared.dropdown
local editbox, flat, labelled, list, nop, text = shared.editbox, shared.flat, shared.labelled, shared.list, shared.nop, shared.text
local uname = shared.uname

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
-- The Blizzard look's window, like the game's auction house: the menus
-- (Raid, Guild, ...) as the game's tabs under the window, so the pages start
-- a row higher (the window is that much shorter); the side menus as the
-- auction house's filters, gold names in a thin box, the picked one on a
-- blue bar.
function UI.TopY() return UI.Blizz() and (UI.gameArt and 40 or 46 + UI.BLZ_MORE) or 76 end
-- the space inside the window's sides: more inside the game's thick border
function UI.PadX() return UI.Blizz() and 20 + UI.BLZ_MORE or 14 end
local TAB_TEX = "Interface\\PaperDollInfoFrame\\UI-Character-"
function UI.BlizzTab(b)
  -- (the panel button's art off: a texture in the HIGHLIGHT layer shows on
  -- hover even hidden, so its image goes too)
  b.blzUp:Hide() b.blzDown:Hide()
  b.blzHl:SetTexture(nil) b.blzHl:SetAlpha(0) b.blzHl:Hide()
  b.blzUp, b.blzDown, b.blzHl = nil, nil, nil
  if b.icon then b.icon:Hide() end
  b:SetHeight(32)
  local function three(name, dy)
    local l, m, r = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    for _, t in ipairs({ l, m, r }) do t:SetTexture(TAB_TEX .. name) t:SetHeight(32) end
    l:SetWidth(20) l:SetTexCoord(0, 0.15625, 0, 1) l:SetPoint("TOPLEFT", b, "TOPLEFT", 0, dy)
    r:SetWidth(20) r:SetTexCoord(0.84375, 1, 0, 1) r:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, dy)
    m:SetTexCoord(0.15625, 0.84375, 0, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("TOPRIGHT", r, "TOPLEFT", 0, 0)
    return { l, m, r }
  end
  -- (these overlap by 16: ForeverUI's have less margin, so set in)
  if UI.Forever() then
    b.tabOff, b.tabOn = UI.forever.Tab(b, "BACKGROUND", false, 36, 0, nil, -4), UI.forever.Tab(b, "BACKGROUND", true, 42, 0, nil, -4)
  else
    b.tabOff, b.tabOn = three("InActiveTab", 0), three("ActiveTab", 0)
  end
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -2) hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 2)
  b.label:ClearAllPoints()
  function b:SetTabActive(on)
    for _, t in ipairs(self.tabOn) do if on then t:Show() else t:Hide() end end
    for _, t in ipairs(self.tabOff) do if on then t:Hide() else t:Show() end end
    self.label:ClearAllPoints()
    -- (ForeverUI's tabs are longer: the middle of what shows under the window)
    if UI.Forever() then self.label:SetPoint("CENTER", self, "CENTER", 0, on and -4 or -1)
    else self.label:SetPoint("CENTER", self, "CENTER", 0, on and 0 or 2) end
    if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
    -- (the picked tab doesn't light up on hover, as the game's)
    hl:SetAlpha(on and 0 or 1)
    self.tabIsOn = on and true or false
  end
  b:SetTabActive(false)
end
-- The Blizzard look: a small tab on top of a panel: the character
-- window's tabs turned upside down (the 1.12 client has no top tab art of
-- its own), 24 high, their ends kept; the picked one reaches 3 lower, into
-- the panel under it.
function UI.BlizzTopTab(b)
  local function three(name, low)
    local l, m, r = b:CreateTexture(nil, "BORDER"), b:CreateTexture(nil, "BORDER"), b:CreateTexture(nil, "BORDER")
    for _, t in ipairs({ l, m, r }) do t:SetTexture(TAB_TEX .. name) t:SetHeight(24) end
    local e = 0.15625
    l:SetWidth(12) l:SetTexCoord(0, e, 1, 0) l:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, low)
    r:SetWidth(12) r:SetTexCoord(1 - e, 1, 1, 0) r:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, low)
    m:SetTexCoord(e, 1 - e, 1, 0)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("TOPRIGHT", r, "TOPLEFT", 0, 0)
    return { l, m, r }
  end
  if UI.Forever() then
    b.tabOff, b.tabOn = UI.forever.Tab(b, "BORDER", false, 28, 0, true), UI.forever.Tab(b, "BORDER", true, 32, -3, true)
  else
    b.tabOff = three("InActiveTab", 0)
    b.tabOn = three("ActiveTab", -3)
  end
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  if hl.SetBlendMode then hl:SetBlendMode("ADD") end
  hl:SetAlpha(0.6)
  hl:SetTexCoord(0, 1, 1, 0)
  hl:SetPoint("TOPLEFT", b, "TOPLEFT", 6, -1) hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -6, 1)
  function b:SetTabActive(on)
    for _, t in ipairs(self.tabOn) do if on then t:Show() else t:Hide() end end
    for _, t in ipairs(self.tabOff) do if on then t:Hide() else t:Show() end end
    hl:SetAlpha(on and 0 or 1)
    self.label:ClearAllPoints()
    self.label:SetPoint("CENTER", self, "CENTER", 0, on and -2 or 0)
    if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
  end
  b:SetTabActive(false)
end
-- The Blizzard look: a switch's buttons (In the Raid / Guild / Alts, the
-- Rankings tabs) as the game's red buttons; the picked one held down, lit,
-- its name white
-- (as the Friends list's Friends / Ignore: the game's small tabs, the
-- picked one open, lit, its name white; the others dimmer, gold)
local HELP_TAB = "Interface\\HelpFrame\\HelpFrameTab-"
function UI.BlizzToggle(b)
  if b.blzUp then b.blzUp:Hide() b.blzDown:Hide() end
  b.blzUp, b.blzDown = nil, nil
  UI.NoDepth(b)
  b.SetBackdropColor, b.SetBackdropBorderColor = nil, nil
  b:SetBackdrop(nil)
  b.SetBackdropColor, b.SetBackdropBorderColor = nop, nop
  if b.stripe then b.stripe:Hide() b.stripe.Show = function() end end
  -- the tab's art in three: its ends 16 wide, the middle stretched; a bit
  -- taller than the button, its open foot at the button's bottom
  local function slices(name)
    local l, m, r = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    for _, t in ipairs({ l, m, r }) do t:SetTexture(HELP_TAB .. name) end
    l:SetWidth(16) l:SetTexCoord(0, 0.25, 0, 1)
    l:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 7) l:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", -2, -3)
    r:SetWidth(16) r:SetTexCoord(0.75, 1, 0, 1)
    r:SetPoint("TOPRIGHT", b, "TOPRIGHT", 2, 7) r:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -3)
    m:SetTexCoord(0.25, 0.75, 0, 1)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
    local g = { parts = { l, m, r } }
    function g:Show() for _, x in ipairs(self.parts) do x:Show() end self.shown = true end
    function g:Hide() for _, x in ipairs(self.parts) do x:Hide() end self.shown = false end
    function g:IsShown() return self.shown end
    g.shown = true
    return g
  end
  if not b.blzTabOn then
    if UI.Forever() then
      -- (their feet on the list's border, the picked one's over it)
      b.blzTabOn = UI.forever.Group(UI.forever.Tab(b, "BACKGROUND", true, 40, -7, true))
      b.blzTabOff = UI.forever.Group(UI.forever.Tab(b, "BACKGROUND", false, 34, -6, true))
    else
      b.blzTabOn, b.blzTabOff = slices("Active"), slices("Inactive")
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    -- (the character sheet's own tab highlight)
    hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    -- (the glow is drawn high in its picture: set lower, its middle on the tab's)
    hl:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -3) hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, -11)
    b.blzTabHl = hl
  end
  -- b:AsButton(true): the game's red panel button instead (a row of them
  -- standing free, not on a panel's edge); the one picked shown pressed
  function b:AsButton(on)
    on = on and true or false
    if self.asButton == on then return end
    self.asButton = on
    if on and not self.blzBtnUp then
      local function three(name)
        local l, m, r = self:CreateTexture(nil, "BACKGROUND"), self:CreateTexture(nil, "BACKGROUND"), self:CreateTexture(nil, "BACKGROUND")
        for _, t in ipairs({ l, m, r }) do t:SetTexture("Interface\\Buttons\\UI-Panel-Button-" .. name) end
        l:SetWidth(12) l:SetTexCoord(0, 0.09375, 0, 0.6875)
        l:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0) l:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, 0)
        r:SetWidth(12) r:SetTexCoord(0.53125, 0.625, 0, 0.6875)
        r:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, 0) r:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
        m:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
        m:SetPoint("TOPLEFT", l, "TOPRIGHT", 0, 0) m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT", 0, 0)
        local g = { parts = { l, m, r } }
        function g:Show() for _, x in ipairs(self.parts) do x:Show() end end
        function g:Hide() for _, x in ipairs(self.parts) do x:Hide() end end
        return g
      end
      if UI.Forever() then self.blzBtnUp, self.blzBtnDown = UI.forever.Toggle(self), UI.forever.Toggle(self, true)
      else self.blzBtnUp, self.blzBtnDown = three("Up"), three("Down") end
    end
    local hl = self.blzTabHl
    hl:ClearAllPoints()
    if on then
      self.blzTabOn:Hide() self.blzTabOff:Hide()
      hl:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
      hl:SetTexCoord(0, 0.625, 0, 0.6875)
      hl:SetAlpha(1)
      hl:SetAllPoints(self)
    else
      if self.blzBtnUp then self.blzBtnUp:Hide() self.blzBtnDown:Hide() end
      hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
      hl:SetTexCoord(0, 1, 0, 1)
      hl:SetAlpha(1)
      hl:SetPoint("TOPLEFT", self, "TOPLEFT", 2, -3) hl:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -2, -11)
    end
    self:SetTabActive(self.tabOn)
  end
  function b:SetTabActive(on)
    self.tabOn = on
    if self.asButton then
      if on then self.blzBtnUp:Hide() self.blzBtnDown:Show() else self.blzBtnDown:Hide() self.blzBtnUp:Show() end
      if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
      if self.label.ClearAllPoints then
        self.label:ClearAllPoints()
        self.label:SetPoint("CENTER", self, "CENTER", on and 1 or 0, on and -1 or 0)
      end
      return
    end
    if on then self.blzTabOff:Hide() self.blzTabOn:Show() else self.blzTabOn:Hide() self.blzTabOff:Show() end
    if on then self.label:SetTextColor(1, 1, 1) else self.label:SetTextColor(1, 0.82, 0) end
    -- (in the middle of the tab as drawn: a tab not chosen is drawn lower)
    if self.label.ClearAllPoints then
      self.label:ClearAllPoints()
      self.label:SetPoint("CENTER", self, "CENTER", 0, on and -1 or -3)
    end
    if self.UnlockHighlight then self:UnlockHighlight() end
  end
  b:SetTabActive(false)
end
function UI.BlizzNav(b)
  -- the side menus as the game's category lists (the auction house's
  -- filters, the Options window): the filter button's art, the game's
  -- highlight on hover, the picked one on a gold bar with white text
  if b.blzUp then b.blzUp:Hide() b.blzDown:Hide() end
  b.blzUp, b.blzDown = nil, nil
  UI.NoDepth(b)
  b.SetBackdropColor, b.SetBackdropBorderColor = nil, nil
  b:SetBackdrop(nil)
  b.SetBackdropColor, b.SetBackdropBorderColor = nop, nop
  -- the auction house filter's stone bar under each name
  if not b.blzBg then
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\AuctionFrame\\UI-AuctionFrame-FilterBg")
    bg:SetTexCoord(0, 0.53125, 0, 0.625)
    bg:SetAllPoints(b)
    b.blzBg = bg
  end
  if not b.blzHl then
    b.blzHl = b:CreateTexture(nil, "HIGHLIGHT")
    b.blzHl:SetAllPoints(b)
  end
  b.blzHl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
  b.blzHl:SetTexCoord(0, 1, 0, 1)
  if b.blzHl.SetBlendMode then b.blzHl:SetBlendMode("ADD") end
  b.blzHl:SetVertexColor(1, 1, 1, 1)
  local sel = b:CreateTexture(nil, "BORDER")
  sel:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
  if sel.SetBlendMode then sel:SetBlendMode("ADD") end
  sel:SetVertexColor(1, 0.82, 0, 0.85)
  sel:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1) sel:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
  if UI.Forever() then
    local FV = UI.forever
    FV.Set(b.blzBg, "nav") FV.Set(sel, "navSel") FV.Set(b.blzHl, "navHl")
    sel:SetVertexColor(1, 1, 1, 1)
    if sel.SetBlendMode then sel:SetBlendMode("BLEND") end
    sel:ClearAllPoints() sel:SetAllPoints(b)
  end
  sel:Hide()
  b.blzSel = sel
  -- (the Modern stripe never shows)
  if b.stripe then b.stripe:Hide() b.stripe.Show = function() end end
  function b:SetTabActive(on)
    if on then sel:Show() self.label:SetTextColor(1, 1, 1) else sel:Hide() self.label:SetTextColor(1, 0.82, 0) end
    if self.icon then self.icon:SetVertexColor(1, 1, 1) end
    if self.UnlockHighlight then self:UnlockHighlight() end
  end
end

function UI:Create()
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", "BoWEPGPMainFrame", UIParent)
  if sepgp_scale then sepgp_scale(f, "ui") end
  -- (the Blizzard look: its thick border's room on each side; no menus
  -- on top, so shorter)
  f:SetWidth(FULL_W + (UI.Blizz() and 12 + 2 * UI.BLZ_MORE or 0)) f:SetHeight(H - (UI.Blizz() and 30 - 2 * UI.BLZ_MORE - 8 or 0))
  self.pendingH = tonumber(self:State().extraH)
  f:SetFrameStrata("HIGH")
  -- in front of other addons' frames on the same layer (Outfitter's bar,
  -- say): raised when it opens and when it is clicked
  if f.SetToplevel then f:SetToplevel(true) end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    local p, _, rp, x, y = this:GetPoint()
    sepgp_ui_pos = { p, rp, x, y }
  end)
  f:SetScript("OnHide", function() UI:CloseMenu() end)
  -- (raising it moves its frames up: the tabs go back behind and in front)
  local function relevel()
    for _, b in pairs(UI.groupButtons or {}) do
      if b.SetTabActive and b.tabIsOn ~= nil then b:SetTabActive(b.tabIsOn) end
    end
  end
  f:SetScript("OnShow", function()
    if this.Raise then this:Raise() end
    relevel()
    if UI.Blizz() then UI.BlizzInset(this) end
  end)
  if UI.Blizz() then f:SetScript("OnMouseUp", function() relevel() end) end
  local pos = sepgp_ui_pos
  if type(pos) == "table" and pos[1] then
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  end
  -- (the Blizzard look: a thick border, a thin rim inside it)
  if UI.Blizz() then f.blzThick = true end
  flat(f, 0.03, 0.03, 0.04, 0.95, 0.29, 0.29, 0.32)
  f:Hide()
  table.insert(UISpecialFrames, "BoWEPGPMainFrame")

  local title = text(f, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
  title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  local sub = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
  -- (the version alone: what the TOC adds after a dash is the guild again)
  sub:SetText("Blades of Wrynn · " .. string.gsub(sepgp._versionString or "", "%-.*$", ""))
  local close = closeButton(f)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", UI.Blizz() and -15 or -8, UI.Blizz() and -15 or -10)
  self.closeBtn = close
  local who = text(f, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "RIGHT")
  who:SetPoint("RIGHT", close, "LEFT", -8, 0)
  who:SetWidth(260) -- (set again to the room there is, when it's written)
  self.titleSub = sub
  self.who = who
  -- the Blizzard look: the title on a bar of its own along the top, inside
  -- the window's border (as the auction house's "Browse Auctions"): a thin
  -- metal rim round it, the name in the middle, the close button at its
  -- right end in the same rim
  if UI.Blizz() then
    -- the Blizzard look: the iron frame round the window; a title band
    -- across its top (the guild and version on its left, who you are on
    -- its right, the close button in a section of its own at its end), the
    -- name on a plate of its own in the middle standing over the frame's
    -- top edge; the footer on a band of its own at the foot
    local bar = UI.BlizzTitleBar(f, close, 30, 0.6)
    self.blzTitleBar = bar
    local plate = CreateFrame("Frame", nil, f)
    plate.blzSkip = true
    plate:SetWidth(190) plate:SetHeight(UI.GameArt() and 34 or 36)
    -- (the sheet's look: its middle on the title bar's, 12.8 down)
    plate:SetPoint("TOP", f, "TOP", 0, UI.GameArt() and 8 or 10)
    if plate.SetFrameLevel then plate:SetFrameLevel((f:GetFrameLevel() or 0) + 15) end
    if UI.Forever() then
      -- (ForeverUI: the main menu's header, a diamond at each corner)
      UI.forever.Header(plate, 50)
      plate:SetWidth(240)
      plate:SetPoint("TOP", f, "TOP", 0, 15)
    else
      -- (in Turtle's frame the fill stays inside its rounded corners)
      plate:SetBackdrop(UI.GameArt() and UI.BLZ_SOLID_IN or UI.BLZ_SOLID)
      plate:SetBackdropColor(0.05, 0.045, 0.04, 1)
      UI.BlizzTiles(plate, UI.BLZ_STONE, 256, UI.GameArt() and 5 or 3, nil, 0.45, 0.45, 0.45)
      UI.MetalFrame(plate)
    end
    self.blzPlate = plate
    title:Hide()
    title = text(plate, UI.Forever() and "GameFontNormalHuge" or "GameFontNormalLarge")
    title:SetPoint("CENTER", plate, "CENTER", 0, 0)
    title:SetText("BoW-EPGP")
    self.blzTitle = title
    -- the footer's band: an iron bar over it
    local foot = UI.MetalHolder(f, f)
    UI.MetalH(foot, f, 28, true)
    self.blzFootBar = foot
    -- (texts on the bar itself: the window's own would be under it)
    local sub2 = text(bar, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    sub2:SetText(sub:GetText())
    sub:Hide()
    sub2:SetPoint("LEFT", bar, "LEFT", 12, 0)
    local who2 = text(bar, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "RIGHT")
    who2:SetWidth(260)
    who:Hide()
    who2:SetPoint("RIGHT", close, "LEFT", -UI.BarGap(), 0)
    self.titleSub, self.who = sub2, who2
  end

  -- the menus at the top: an icon and a name
  self.groupButtons = {}
  for _, g in ipairs(GROUPS) do
    local grp = g
    local b = button(f, g.label, function() UI:ShowGroup(grp.key) end)
    b:SetHeight(26)
    b.group = g
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetTexture(ICONS .. g.icon)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ic:SetWidth(18) ic:SetHeight(18)
    ic:SetPoint("LEFT", b, "LEFT", 6, 0)
    b.icon = ic
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", ic, "RIGHT", 6, 0)
    if UI.Blizz() then UI.BlizzTab(b) end
    self.groupButtons[g.key] = b
  end
  -- the Blizzard look: the side menu a list in a sunken box, as the game's
  -- category lists (the options window, the quest log)
  if UI.Blizz() then
    local nb = CreateFrame("Frame", nil, f)
    nb:SetWidth(NAV_W) nb:SetHeight(40)
    UI.BlizzSunken(nb)
    nb:Hide()
    self.navBox = nb
  end
  -- the side menus: an icon, a name, a count on the right; the chosen one
  -- has a stripe on its left
  for _, g in ipairs(GROUPS) do
    for _, e in ipairs(g.entries) do
      local key = e.key
      if g.noNav then
        self.tabButtons[key] = self.groupButtons[g.key]
      else
        local b = button(self.navBox or f, e.label, function() UI:ShowTab(key) end)
        b:SetWidth(self.navBox and NAV_W - 10 or NAV_W) b:SetHeight(30)
        b.entry, b.tab = e, e
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", b, "LEFT", 36, 0)
        local holder = b:CreateTexture(nil, "BORDER")
        holder:SetTexture(0, 0, 0, 0.8)
        holder:SetWidth(22) holder:SetHeight(22)
        holder:SetPoint("LEFT", b, "LEFT", 8, 0)
        local ic = b:CreateTexture(nil, "ARTWORK")
        ic:SetTexture(ICONS .. e.icon)
        ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        ic:SetWidth(20) ic:SetHeight(20)
        ic:SetPoint("CENTER", holder, "CENTER", 0, 0)
        b.icon = ic
        local stripe = b:CreateTexture(nil, "OVERLAY")
        stripe:SetTexture("Interface\\Buttons\\WHITE8X8")
        stripe:SetWidth(3) stripe:SetHeight(24)
        stripe:SetPoint("LEFT", b, "LEFT", 1, 0)
        stripe:Hide()
        b.stripe = stripe
        local badge = text(b, "GameFontHighlightSmall", 0.6, 0.6, 0.6, "RIGHT")
        badge:SetPoint("RIGHT", b, "RIGHT", -8, 0)
        b.badge = badge
        if UI.Blizz() then
          UI.BlizzNav(b)
          holder:Hide()
          ic:SetTexCoord(0, 1, 0, 1)
          local slot = b:CreateTexture(nil, "OVERLAY")
          slot:SetTexture(UI.SlotArt())
          slot:SetWidth(36) slot:SetHeight(36)
          slot:SetPoint("CENTER", ic, "CENTER", 0, 0)
        end
        b:Hide()
        self.tabButtons[key] = b
      end
    end
  end
  -- under a side menu: a few figures for that menu (UI.summaries)
  local sum = card(f)
  sum:SetWidth(NAV_W) sum:SetHeight(58)
  -- (the Blizzard look: sunk into the window as the side menu's box is)
  if UI.Blizz() then
    cards[sum] = nil
    sum.SetBackdropColor, sum.SetBackdropBorderColor = nil, nil
    UI.BlizzSunken(sum)
    sum.SetBackdropColor, sum.SetBackdropBorderColor = nop, nop
  end
  sum:Hide()
  local sIcon = sum:CreateTexture(nil, "ARTWORK")
  sIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  sIcon:SetWidth(26) sIcon:SetHeight(26)
  sIcon:SetPoint("TOPLEFT", sum, "TOPLEFT", 8, -8)
  sum.icon = sIcon
  sum.label = text(sum, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  sum.label:SetPoint("TOPLEFT", sIcon, "TOPRIGHT", 8, 0)
  sum.label:SetWidth(NAV_W - 50) sum.label:SetHeight(12) sum.label.sepgpTruncates = true
  sum.value = UI.AccentText(text(sum, "GameFontHighlightSmall", 1, 0.82, 0, "LEFT"))
  sum.value:SetPoint("TOPLEFT", sum.label, "BOTTOMLEFT", 0, -2)
  sum.value:SetWidth(NAV_W - 50) sum.value:SetHeight(14) sum.value.sepgpTruncates = true
  sum.sub = text(sum, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  sum.sub:SetPoint("BOTTOMLEFT", sum, "BOTTOMLEFT", 8, 7)
  sum.sub:SetWidth(NAV_W - 16) sum.sub:SetHeight(12) sum.sub.sepgpTruncates = true
  -- hover: more, when the menu gives it (a list of lines)
  sum:EnableMouse(true)
  sum:SetScript("OnEnter", function()
    if not this.tip then return end
    GameTooltip:SetOwner(this, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", this, "BOTTOMLEFT", 0, -4)
    for i, l in ipairs(this.tip) do
      if i == 1 then GameTooltip:AddLine(l, 1, 0.82, 0) else GameTooltip:AddLine(l, 0.85, 0.85, 0.85, 1) end
    end
    GameTooltip:Show()
  end)
  sum:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- a click: where the figures come from (the next raid: that raid in the Calendar)
  sum:SetScript("OnMouseUp", function() if this.go then GameTooltip:Hide() this.go() end end)
  self.summary = sum
  local rule = f:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(0.23, 0.23, 0.25, 1)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -66)
  rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -66)
  if UI.Blizz() then rule:Hide() end
  -- a gold line under the selected tab; it slides to the next one
  local under = f:CreateTexture(nil, "OVERLAY")
  under:SetTexture(UI:Accent()[1], UI:Accent()[2], UI:Accent()[3], 1)
  under:SetHeight(2)
  under:Hide()
  self.underline = under

  -- (its own size: the window widens for the Settings preview, the pages
  -- don't)
  local content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY())
  self.navW = 0
  content:SetWidth(W - 28) content:SetHeight(H - 106)
  self.content = content
  -- the height Settings last needed (a big text size), from the start
  if self.pendingH then local e = self.pendingH self.pendingH = nil self:Grow(e) end

  local foot = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  -- (the Blizzard look: on its strip under the pages' panel)
  -- (Turtle's frame: its middle on the middle of the strip, between the
  -- bar at 28 and the frame's bottom edge, about 5 thick)
  if UI.Blizz() and UI.gameArt then
    foot:SetPoint("LEFT", f, "BOTTOMLEFT", UI.PadX(), 18)
  else
    foot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.PadX(), UI.Blizz() and 14 or 10)
  end
  self.foot = foot
  local hint = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
  -- (Turtle's frame: in the middle of the strip between its two lines)
  if UI.Blizz() and UI.gameArt then
    hint:SetPoint("RIGHT", f, "BOTTOMRIGHT", -UI.PadX(), 18)
  else
    hint:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -UI.PadX(), UI.Blizz() and 14 or 10)
  end
  hint:SetText("/bowepgp  ·  drag the title to move")

  if sepgp_pfui and sepgp_pfui.Register then
    sepgp_pfui.Register(f, function()
      sepgp_pfui.SkinFrame(f)
      UI:LookFrame(f)
    end)
  end
  self.frame = f
  return f
end

-- How tall a text is drawn: a label (no width of its own) is one line a
-- row; a text that wraps is measured by the client, or else estimated
function UI.TextHeight(fs)
  local _, size = fs:GetFont()
  size = tonumber(size) or 12
  if not fs.sepgpWidth then
    local _, nl = string.gsub(fs:GetText() or "", "\n", "")
    return (nl + 1) * (size + 2)
  end
  local h = fs:GetHeight()
  if h and h > 2 then return h end
  return sepgp_textHeight and sepgp_textHeight(fs) or (size + 2)
end

-- The window grows taller by `extra` (a Settings section that needs more
-- room at a big text size), its top left staying where it is; 0: back
function UI:Grow(extra)
  local f = self.frame
  extra = math.max(0, math.floor((extra or 0) + 0.5))
  if not f or (self.extraH or 0) == extra then return end
  self.extraH = extra
  -- (kept: the window opens at that height next time, without a jump)
  self:State().extraH = extra > 0 and extra or nil
  if not A:Busy(f, "slide") then
    local l, t = f:GetLeft(), f:GetTop()
    if l and t then
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    end
  end
  f:SetHeight(H - (UI.Blizz() and 30 - 2 * UI.BLZ_MORE - 8 or 0) + extra)
  if self.content then self.content:SetHeight(H - 106 + extra) end
end

-- Lays a settings card out again for the text size: a text that wraps onto
-- more lines than it was given room for pushes everything under it down,
-- and the card's section grows by as much. Only what is anchored by its
-- TOPLEFT to the card's TOPLEFT moves (each keeps its first place as
-- flowX, flowY); texts marked .flowWrap are measured.
function UI:Reflow(card)
  if not card then return 0 end
  local items = {}
  local function take(o)
    if type(o) ~= "table" or not o.GetPoint then return end
    if not o.flowY then
      local pt, rel, rp, x, y = o:GetPoint(1)
      if pt ~= "TOPLEFT" or rel ~= card or rp ~= "TOPLEFT" or type(y) ~= "number" then return end
      o.flowX, o.flowY = x, y
    end
    table.insert(items, o)
  end
  if card.GetRegions then for _, r in ipairs({ card:GetRegions() }) do take(r) end end
  if card.GetChildren then for _, c in ipairs({ card:GetChildren() }) do take(c) end end
  table.sort(items, function(a, b) return a.flowY > b.flowY end)
  -- how far each text overflows into what is under it
  local pushes = {}
  local n = table.getn(items)
  for i, o in ipairs(items) do
    if o.flowWrap and o:IsShown() and sepgp_textHeight then
      local below
      for j = i + 1, n do
        if items[j].flowY < o.flowY - 1 then below = items[j].flowY break end
      end
      local room = below and (o.flowY - below - 3)
      local h = UI.TextHeight(o)
      if room and h > room then table.insert(pushes, { o.flowY, h - room }) end
    end
  end
  local total = 0
  for _, ps in ipairs(pushes) do total = total + ps[2] end
  for _, o in ipairs(items) do
    local shift = 0
    for _, ps in ipairs(pushes) do if o.flowY < ps[1] - 1 then shift = shift + ps[2] end end
    o:ClearAllPoints()
    o:SetPoint("TOPLEFT", card, "TOPLEFT", o.flowX, o.flowY - shift)
  end
  local sct = card.flowSection
  if sct then
    sct.flowBaseH = sct.flowBaseH or sct:GetHeight()
    sct:SetHeight(sct.flowBaseH + total)
  end
  return total
end

-- (the window keeps one width now: the preview has its room in Settings)
-- (the preview's room is part of the window: nothing to widen)
function UI:Widen(extra, done)
  if done then done() end
end
function UI:LayoutTabs()
  local x = 14
  local officer = admin()
  -- the Blizzard look: the game's tabs under the window, overlapping a little
  if UI.Blizz() then
    -- (from the window's left corner, flush under its border)
    x = 4
    for _, g in ipairs(GROUPS) do
      local b = self.groupButtons[g.key]
      -- (ForeverUI's: the same room round every name and the same gap, 15
      -- and 4, as the tabs over a list; their art starts 8 in)
      local lap = 16
      if UI.Forever() then
        lap = 12
        b:SetWidth(math.floor((b.label:GetStringWidth() or 40) + 46.5))
      else b:SetWidth(math.max(70, (b.label:GetStringWidth() or 40) + 40)) end
      if g.officer and not officer then b:Hide()
      else
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self.frame, "BOTTOMLEFT", x, 6)
        b.tabX = x
        b:Show()
        x = x + b:GetWidth() - lap
      end
    end
    return
  end
  for _, g in ipairs(GROUPS) do
    local b = self.groupButtons[g.key]
    b:SetWidth(math.max(60, (b.label:GetStringWidth() or 40) + 42))
    if g.officer and not officer then
      b:Hide()
    else
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -38)
      b.tabX = x
      b:Show()
      x = x + b:GetWidth() + 6
    end
  end
end

-- a menu: the page last open in it
function UI:ShowGroup(gkey)
  local last = self:State().groupLast
  local key = type(last) == "table" and last[gkey]
  for _, g in ipairs(GROUPS) do
    if g.key == gkey then
      if not (key and ENTRY[key] and (not ENTRY[key].officer or admin())) then key = g.entries[1].key end
    end
  end
  self:ShowTab(key)
end

-- the side menu of the shown menu: its entries, their counts, the figures
-- under it; the window as wide as it needs
function UI:LayoutNav()
  local e = ENTRY[self.currentEntry or ""]
  local g = e and GROUP_OF[e.key]
  local f = self.frame
  if not (g and f) then return end
  local officer = admin()
  for _, gg in ipairs(GROUPS) do
    if not gg.noNav then
      for _, en in ipairs(gg.entries) do self.tabButtons[en.key]:Hide() end
    end
  end
  local navW = g.noNav and 0 or (NAV_W + NAV_GAP)
  local y = 0
  local nb = self.navBox
  if not g.noNav then
    for _, en in ipairs(g.entries) do
      local b = self.tabButtons[en.key]
      if (officer or not en.officer) and not en.navAs then
        b:ClearAllPoints()
        if nb then b:SetPoint("TOPLEFT", nb, "TOPLEFT", 5, -5 - y)
        else b:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY() - y) end
        b:Show()
        local badge = UI.badges[en.key]
        local okB, txt = true, ""
        if badge then okB, txt = pcall(badge) end
        b.badge:SetText(okB and txt or "")
        y = y + (nb and 30 or 34)
      end
    end
  end
  if nb then
    nb:ClearAllPoints()
    nb:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY())
    -- (down the whole side, to the footer; the figure at its foot)
    nb:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", UI.PadX(), 40)
    UI.ShowIf(nb, not g.noNav and y > 0)
    if y > 0 then y = y + 14 end
  end
  local sum = self.summary
  local fill = UI.summaries[g.key]
  local okS, ic, label, value, sub, tip, go = false
  if fill then okS, ic, label, value, sub, tip, go = pcall(fill) end
  if okS and ic then
    sum:ClearAllPoints()
    if nb and nb:IsShown() then
      sum:SetPoint("BOTTOMLEFT", nb, "BOTTOMLEFT", 5, 5)
      sum:SetWidth(NAV_W - 10)
      sum.sub:SetWidth(NAV_W - 26) sum.label:SetWidth(NAV_W - 60) sum.value:SetWidth(NAV_W - 60)
      if sum.SetFrameLevel then sum:SetFrameLevel((nb:GetFrameLevel() or 1) + 2) end
    else sum:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX(), -UI.TopY() - y - 6) end
    sum.icon:SetTexture(ICONS .. ic)
    sum.label:SetText(label or "") sum.value:SetText(value or "") sum.sub:SetText(sub or "")
    sum.tip = type(tip) == "table" and tip or nil
    sum.go = type(go) == "function" and go or nil
    sum:Show()
  else
    sum:Hide()
  end
  -- the pages keep their width; the window grows by the side menu
  self.content:ClearAllPoints()
  self.content:SetPoint("TOPLEFT", f, "TOPLEFT", UI.PadX() + navW, -UI.TopY())
  self.navW = navW
  self.content:SetWidth(g.noNav and UI.SETTINGS_W or (W - 28))
end

-- the counts in the side menus and the figures under them
UI.badges, UI.summaries = {}, {}
local function n(x) return (x and x > 0) and tostring(x) or "" end
-- the guild bank: its bank alts, and the vault once read
UI.badges.gbank = function()
  local v = sepgp_gbank:DB().vault
  return n(table.getn(sepgp_gbank:Alts()) + ((v and v.at) and 1 or 0))
end
UI.badges.requests = function()
  -- officers: all waiting; a raider: theirs
  local k, me, officer = 0, UnitName("player"), admin()
  for _, rq in ipairs(sepgp_gbank:Requests()) do
    if rq.status == "pending" and (officer or rq.by == me) then k = k + 1 end
  end
  return k > 0 and ("|cffffd100" .. k .. "|r") or ""
end
UI.badges.boards = function()
  -- what the Boards page lists (this guild's)
  return n(table.getn(sepgp_gbank:Board("sell")) + table.getn(sepgp_gbank:Board("want")))
end
UI.badges.crafters = function()
  local k = 0
  for _ in pairs(sepgp_crafters:DB().chars) do k = k + 1 end
  return n(k)
end
UI.badges.calendar = function() return n(table.getn(sepgp_raidcal:Upcoming())) end
UI.summaries.guild = function()
  local GB = sepgp_gbank
  local alts, total, pending = GB:Alts(), 0, 0
  for _, a in ipairs(alts) do total = total + (a.gold or 0) end
  -- officers: all waiting; a raider: theirs
  local me, officer = UnitName("player"), admin()
  for _, rq in ipairs(GB:Requests()) do
    if rq.status == "pending" and (officer or rq.by == me) then pending = pending + 1 end
  end
  local waiting
  if officer then
    waiting = pending > 0 and ("|cffffd100" .. pending .. "|r " .. (pending == 1 and "request" or "requests") .. " waiting") or "No requests waiting"
  else
    waiting = pending > 0 and ("|cffffd100" .. pending .. "|r of your requests waiting") or "None of your requests waiting"
  end
  -- the guild bank's gold: the vault's and the bank alts'
  local v = GB:DB().vault
  local vg = v and (not v.guild or v.guild == GB:GuildKey()) and v.gold
  if vg then total = total + vg end
  return "INV_Misc_Coin_01", "Guild bank gold", (table.getn(alts) > 0 or vg) and GB.money(total) or "|cff808080none yet|r",
    waiting, nil, function() UI:OpenGuild("alts") end
end
UI.summaries.raid = function()
  local e = sepgp_raidcal:Upcoming()[1]
  if not e then return "INV_Misc_PocketWatch_01", "Next raid", "|cff808080none planned|r", "From Discord, when linked" end
  local t = tonumber(e.startTime) or 0
  local now = time()
  local function span(secs)
    secs = math.max(0, secs)
    local d, h, m = math.floor(secs / 86400), math.floor(math.mod(secs, 86400) / 3600), math.floor(math.mod(secs, 3600) / 60)
    if d > 0 then return d .. "d " .. h .. "h" end
    if h > 0 then return h .. "h " .. m .. "m" end
    return m .. "m"
  end
  -- (times are your computer's clock, not the server's)
  local h, m
  if GetGameTime then h, m = GetGameTime() end
  local tip = { e.title or "Raid", date("%A %b %d, %H:%M", t) .. " on your clock.",
    string.format("Server time now: %02d:%02d.", h or 0, m or 0), "From the Discord calendar.",
    "|cff999999Click: open it in the Calendar (sign-ups, groups, soft-reserves)|r" }
  local id = e.id
  local function go() UI:OpenRaid(id) end
  if t <= now then
    return "INV_Misc_PocketWatch_01", "|cff40ff40Raid now|r", e.title or "?",
      "started " .. span(now - t) .. " ago · " .. date("%H:%M", t), tip, go
  end
  return "INV_Misc_PocketWatch_01", "Next raid", e.title or "?",
    "in " .. span(t - now) .. " · " .. date("%a %H:%M", t), tip, go
end

-- the Calendar on one raid (its sign-ups, groups and soft-reserves)
function UI:OpenRaid(eventId)
  self:Open("calendar")
  local p = self.pages.calendar
  if p and eventId then
    p.sel = "e:" .. eventId
    if p.Refresh then p:Refresh() end
  end
end

function UI:Footer()
  local parts = {}
  if GetNumRaidMembers() > 0 then
    local n, on = 0, 0
    for i = 1, GetNumRaidMembers() do
      local name, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
      if name then n = n + 1 if online then on = on + 1 end end
    end
    table.insert(parts, string.format("%s · %d in raid · %d online", GetRealZoneText() or "", n, on))
    local method, _, raidID = GetLootMethod()
    if method == "master" and raidID then
      local ml = GetRaidRosterInfo(raidID)
      if ml then table.insert(parts, "Master looter: " .. ml) end
    end
  else
    table.insert(parts, "Not in a raid")
  end
  self.foot:SetText(table.concat(parts, "     "))
  local me = UnitName("player") or "?"
  local _, class = UnitClass("player")
  self.who:SetText("You: " .. classText(me, UnitClass("player")) .. " · " .. (admin() and "Officer" or "Raider"))
  -- as wide as the room between the version and the close button
  local okW, room = pcall(function()
    -- (the Blizzard look: from the name in the middle of the title bar)
    if self.blzPlate then return self.closeBtn:GetLeft() - UI.BarGap() - self.blzPlate:GetRight() - 12 end
    return self.closeBtn:GetLeft() - self.titleSub:GetRight() - 20
  end)
  if okW and room and room > 60 then self.who:SetWidth(room) end
  UI.FitText(self.who)
end

-- remembered between sessions: last tab, Standings class filter and sort
function UI:State()
  if type(sepgp_ui_state) ~= "table" then sepgp_ui_state = {} end
  return sepgp_ui_state
end

local ENTRANCE
function UI:ShowTab(key, view)
  self:Create()
  -- (the Vault entry, before 5.8.31: the Guild bank, filtered to the vault)
  if key == "vault" then
    local p = self.pages and self.pages.gbank
    if p then p.alt = sepgp_gbank.VAULT p.sel = nil end
    self:State().gbankView = p and "alts" or "vault"
    key, view = "gbank", nil
  end
  local e = self:EntryFor(key, view)
  if not e or (e.officer and not admin()) then e = ENTRY.standings end
  -- a page with views shown without one: the view it is on
  if not view and not ENTRY[key] then
    local p = self.pages[e.tab]
    local cur = (p and p.view) or (e.tab == "gbank" and self:State().gbankView) or (e.tab == "calendar" and self:State().calView)
    local ev = cur and self:EntryFor(e.tab, cur)
    if ev and (not ev.officer or admin()) then e = ev end
  end
  key = e.tab
  self.current = key
  self.currentEntry = e.key
  self:State().tab = e.key
  local g = GROUP_OF[e.key]
  local last = self:State().groupLast
  if type(last) ~= "table" then last = {} self:State().groupLast = last end
  last[g.key] = e.key
  -- the Settings preview only goes with the Settings tab
  if key ~= "prefs" and sepgp_preview then sepgp_preview:Hide() end
  -- and so does the room a Settings section may need
  local changed = self.shownEntry ~= e.key
  -- another view of the same page (Guild Bank's Items / Requests / Boards /
  -- Templates, Raid Night's Before / After): the page stays, only its list
  -- comes in. A whole-page fade here faded the switch just clicked.
  local function family(k) local en = ENTRY[k or ""] return en and (en.navAs or en.key) or k end
  local sameFamily = self.shownEntry and family(self.shownEntry) == family(e.key)
  if sameFamily then UI.kitReveal = UI.kitReveal or GetTime() end
  self:LayoutNav()
  self:PaintTabs(e.key)
  self:MoveUnderline(g.key)
  for k, p in pairs(self.pages) do if k ~= key then p:Hide() end end
  local page = self.pages[key]
  local built = false
  if not page then
    page = CreateFrame("Frame", nil, self.content)
    page:SetAllPoints(self.content)
    self.builders[key](page)
    self.pages[key] = page
    built = true
  end
  page:Show()
  -- (a page just built was born shown: no OnShow, so its switch would sit
  -- on the view instead of sliding there from the other one)
  if built and page.kitArrive then page.kitArrive() end
  self.shownPage = key
  self.shownEntry = e.key
  if e.view and page.ShowView then page:ShowView(e.view) end
  -- the new page's content fades in
  local entrance = changed and not sameFamily
  if entrance and ENTRANCE[e.key] then page.grow = true end
  if entrance and not ENTRANCE[e.key] then A:Tween(page, "alpha", 0, 1, A:Dur("tabs", 0.15), function(f, v) f:SetAlpha(v) end) end
  if not entrance then A:Stop(page, "alpha") page:SetAlpha(1) end
  if page.Refresh then page:Refresh() end
  if entrance and ENTRANCE[e.key] then UI:Entrance(page, ENTRANCE[e.key] == "cards") end
  page.grow = nil
  UI:CloseMenu()
end

---------------------------------------------------------------------------
-- A page's entrance: its cards and tiles fade in from the top down, the
-- rows in them one after another. Only looks (the alpha, nothing moved):
-- the page is whole at once when animations are off.
---------------------------------------------------------------------------
ENTRANCE = { gbank = true, requests = true, boards = true, crafters = true,
  attunes = true, market = true, census = true,
  standings = true, log = true, wishlist = true, calendar = true, softres = true, resets = true,
  -- (Rankings' rows have their own entrance: only its cards fade in)
  rankings = "cards" }

local function shownKids(f)
  local out = {}
  local kids = { f:GetChildren() }
  for _, c in ipairs(kids) do
    if c:IsShown() and c.GetTop and c:GetTop() and (c:GetWidth() or 0) > 30 and not c.kitStatic then table.insert(out, c) end
  end
  table.sort(out, function(x, y)
    local tx, ty = math.floor(x:GetTop() or 0), math.floor(y:GetTop() or 0)
    if tx ~= ty then return tx > ty end
    return (x:GetLeft() or 0) < (y:GetLeft() or 0)
  end)
  return out
end

-- fade in after `delay`. Only the alpha: a frame's anchors are never
-- touched (the client gives an anchor to an unnamed frame back without it,
-- so one put back would land somewhere else)
local function enter(f, delay, dur)
  local d, dl = A:Dur("tabs", dur), A:Dur("tabs", delay)
  if d <= 0 then return end
  -- (a list row already sliding in: one animation on it, not two)
  if A:Busy(f, "reveal") then return end
  f:SetAlpha(0)
  local total = d + dl
  A:Tween(f, "entrance", 0, total, total, function(o, v)
    local q = (v - dl) / d
    if q < 0 then q = 0 elseif q > 1 then q = 1 end
    o:SetAlpha(A.ease.out(q))
  end, function(o) o:SetAlpha(1) end, A.ease.linear)
end

function UI:Entrance(page, cardsOnly, pick)
  if not (A and A.On and A:On("tabs")) then return end
  local t = 0
  for _, card in ipairs(shownKids(page)) do
   if not pick or pick(card) then
    enter(card, t, 0.2)
    -- the card's rows, one after another (the first 12; the rest with the
    -- last), quick: the page is whole in about half a second
    local rows, n = {}, 0
    for _, r in ipairs(shownKids(card)) do
      if (r:GetHeight() or 0) <= 44 then table.insert(rows, r) end
      -- (rows in a list frame inside the card)
      if (r:GetHeight() or 0) > 44 then
        for _, rr in ipairs(shownKids(r)) do if (rr:GetHeight() or 0) <= 44 then table.insert(rows, rr) end end
      end
    end
    if cardsOnly then rows = {} end
    for i, r in ipairs(rows) do
      n = math.min(i, 12)
      enter(r, t + 0.04 + n * 0.02, 0.2)
    end
    -- (a page of many parts: the later ones together, not ever later)
    t = math.min(t + 0.04, 0.12)
   end
  end
end
-- whether f is a card (K.card)
function UI.IsCard(f) return cards[f] and true or false end

-- the selected tab in the accent colour
function UI:PaintTabs(key)
  key = (ENTRY[key] and key) or self.currentEntry or key
  -- (a view picked on its page: its page's entry is lit)
  if ENTRY[key] and ENTRY[key].navAs then key = ENTRY[key].navAs end
  local g = GROUP_OF[key]
  local t, bg, bd = UI:Accent()
  local blz = UI.Blizz()
  for gk, b in pairs(self.groupButtons or {}) do
    local on = g and gk == g.key
    if blz and b.LockHighlight and not b.SetTabActive then if on then b:LockHighlight() else b:UnlockHighlight() end end
    if on then
      b.bgColor = bg
      UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
      b.label:SetTextColor(t[1], t[2], t[3])
      b.icon:SetVertexColor(1, 1, 1)
    else
      b.bgColor = { 0.08, 0.08, 0.09 }
      UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1)
      b.label:SetTextColor(0.8, 0.8, 0.8)
      b.icon:SetVertexColor(0.65, 0.65, 0.65)
    end
    if b.SetTabActive then b:SetTabActive(on) end
  end
  for k, b in pairs(self.tabButtons) do
    if b.entry then
      local on = k == key
      if blz and b.LockHighlight and not b.SetTabActive then if on then b:LockHighlight() else b:UnlockHighlight() end end
      if on then
        b.bgColor = bg
        UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1)
        b.label:SetTextColor(t[1], t[2], t[3])
        b.stripe:SetVertexColor(t[1], t[2], t[3], 1)
        b.stripe:Show()
        b.icon:SetVertexColor(1, 1, 1)
      else
        b.bgColor = { 0.08, 0.08, 0.09 }
        UI.SetBg(b, b.bgColor) b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1)
        b.label:SetTextColor(0.8, 0.8, 0.8)
        b.stripe:Hide()
        b.icon:SetVertexColor(0.6, 0.6, 0.6)
      end
      if b.SetTabActive then b:SetTabActive(on) end
    end
  end
  -- the chosen entry's icon pops, its stripe grows in
  local sb = self.tabButtons[key]
  if sb and sb.entry and self.paintedEntry ~= key then
    self.paintedEntry = key
    A:Tween(sb.icon, "pop", 27, 20, A:Dur("tabs", 0.25), function(o, v) o:SetWidth(v) o:SetHeight(v) end)
    A:Tween(sb.stripe, "grow", 2, 24, A:Dur("tabs", 0.2), function(o, v) o:SetHeight(v) end)
  end
end

-- the gold line slides from the tab it was under to `key`'s
function UI:MoveUnderline(key)
  local u, b = self.underline, self.groupButtons and self.groupButtons[key]
  if not (u and b and b.tabX) then return end
  if UI.Blizz() then u:Hide() return end
  local x, w = b.tabX, b:GetWidth() or 40
  local apply = function(t, v)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", self.frame, "TOPLEFT", v[1], -64)
    t:SetWidth(math.max(1, v[2]))
    self.underlineAt = v
  end
  u:Show()
  if not self.underlineAt or not self.frame:IsShown() then
    A:Stop(u, "move")
    apply(u, { x, w })
  else
    A:Tween(u, "move", self.underlineAt, { x, w }, A:Dur("tabs", 0.18), apply, nil, A.ease.inout)
  end
end

function UI:Open(key)
  local f = self:Create()
  self:FitRounds()
  self:LayoutTabs()
  self:Footer()
  A:Open(f)
  key = key or self.currentEntry or self:State().tab or "standings"
  self:ShowTab(key)
  if key == "standings" then
    if sepgp.extRemote then sepgp.extRemote:OnOpen() end
  end
end

-- the Guild tab on one of its views
function UI:OpenGuild(view)
  -- (the vault is the Guild bank's now, filtered to it)
  if view == "vault" then
    local p = self.pages and self.pages.gbank
    if p then view = "alts" p.alt = sepgp_gbank.VAULT p.sel = nil end
  end
  self:State().gbankView = view
  local e = self:EntryFor("gbank", view) or ENTRY.gbank
  self:Open(e.key)
end

function UI:Toggle(key)
  if self.frame and self.frame:IsShown() and not self.frame.animClosing and (not key or key == self.current) then
    A:Close(self.frame)
  else
    self:Open(key)
  end
end

function UI:IsShown(key)
  return self.frame and self.frame:IsShown() and (not key or self.current == key)
end

-- force: also refresh a tab that holds unsaved edits (Settings)
function UI:Refresh(key, force)
  if not self:IsShown(key) then return end
  local p = self.pages[self.current]
  self:Footer()
  if p and p.Refresh and (force or not p.keepEdits) then p:Refresh() end
end

-- coalesce roster-update bursts into one refresh a second
local soon = CreateFrame("Frame")
soon:Hide()
soon:SetScript("OnUpdate", function()
  this.t = (this.t or 0) - (arg1 or 0)
  if this.t <= 0 then this:Hide() UI:Refresh() if UI.frame and UI.frame:IsShown() then UI:LayoutNav() end end
end)
function UI:RefreshSoon()
  if not self:IsShown() then return end
  if not soon:IsShown() then soon.t = 1 soon:Show() end
end

UI.builders = {}

-- the helpers, for tabs built in their own files (calendarui.lua)
UI.kit = { text = text, flat = flat, button = button, closeButton = closeButton, editbox = editbox,
  checkbox = checkbox, dropdown = dropdown, card = card, list = list, labelled = labelled,
  classText = classText, uname = uname, ago = ago, W = W, H = H, ROW_H = ROW_H }
