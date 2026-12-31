-- settingsui.lua
-- The Settings page: this character's own options, and their previews.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local A = sepgp_anim
local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end
local H, WHITE, button, card, cards, checkbox = shared.H, shared.WHITE, shared.button, shared.card, shared.cards, shared.checkbox
local colorWheel, dropdown, editbox, flat, headings, slider = shared.colorWheel, shared.dropdown, shared.editbox, shared.flat, shared.headings, shared.slider
local text = shared.text

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------
local TIERS = { { "T1", "T1 (Molten Core)" }, { "T2", "T2 (Blackwing Lair)" },
  { "T2.5", "T2.5 (Ahn'Qiraj)" }, { "T3", "T3 (Naxxramas)" } }
local CHANNELS = { "PARTY", "RAID", "GUILD", "OFFICER" }

---------------------------------------------------------------------------
-- Settings: this character's own options (everyone)
---------------------------------------------------------------------------
local SAMPLE_ITEM = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"
local SPEEDS = { { 1.6, "Slow" }, { 1, "Normal" }, { 0.6, "Fast" } }
local FPS = { 10, 15, 20, 25, 30 }
local TOAST_S = { 3, 4, 6, 8 }
local BANNER_S = { 4, 6, 8, 10 }

-- the bid window's preview: made-up raiders bid on the sample item, one
-- after another, during its countdown (names that aren't real people)
local PREVIEW_BIDS = {
  { 1.5, "bids_main", { "Brightmantle", "PALADIN", 1840, 620, 2.97 } },
  { 3.0, "bids_off", { "Oakenbrew", "DRUID", 960, 410, 2.34 } },
  { 4.5, "bids_main", { "Frostwhisker", "MAGE", 2210, 930, 2.38 } },
  { 6.0, "bids_flex", { "Thornwick", "ROGUE", 1500, 560, 2.68 } },
  { 7.5, "bids_tm", { "Emberlyn", "WARLOCK", 700, 300, 2.33 } },
  { 9.0, "bids_main", { "Stonebarrow", "WARRIOR", 1320, 700, 1.89 } },
}
local previewBids -- { saved = the real lists, fake = ours, at = start, next = index }
local function previewBidsEnd()
  local pb = previewBids
  if not pb then return end
  previewBids = nil
  -- (only ours are put back: a real bid that began since keeps its own)
  for k, list in pairs(pb.fake) do
    if sepgp[k] == list then sepgp[k] = pb.saved[k] end
  end
  if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
end
local function previewBidsStart()
  previewBidsEnd()
  local pb = { saved = {}, fake = {}, at = GetTime(), next = 1 }
  for _, k in ipairs({ "bids_main", "bids_flex", "bids_off", "bids_tm" }) do
    pb.saved[k] = sepgp[k]
    pb.fake[k] = {}
    sepgp[k] = pb.fake[k]
  end
  previewBids = pb
end

-- a bid in the preview: yours among the made-up ones (true: it was one)
local PREVIEW_LIST = { MS = "bids_main", FLEX = "bids_flex", OS = "bids_off", TM = "bids_tm" }
function UI.PreviewBid(keyword)
  local pb = previewBids
  if not pb then return false end
  -- (only on the sample item: a real bid window that opened since is real)
  if not (sepgp_bid_popup and sepgp_bid_popup.itemLink == SAMPLE_ITEM) then return false end
  local me = UnitName("player")
  for k, list in pairs(pb.fake) do
    for i = table.getn(list), 1, -1 do if list[i][1] == me then table.remove(list, i) end end
  end
  local k = PREVIEW_LIST[keyword]
  if k and sepgp[k] == pb.fake[k] then
    local _, cls = UnitClass("player")
    table.insert(sepgp[k], { me, cls, 1500, 600, 2.50 })
  end
  return true
end

local previewTimer = CreateFrame("Frame")
previewTimer:Hide()
previewTimer:SetScript("OnUpdate", function()
  local pb = previewBids
  if pb then
    local e = PREVIEW_BIDS[pb.next]
    if e and GetTime() - pb.at >= e[1] then
      pb.next = pb.next + 1
      if sepgp[e[2]] == pb.fake[e[2]] then
        local b = e[3]
        table.insert(sepgp[e[2]], { b[1], b[2], b[3], b[4], b[5] })
        if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
      end
    end
  end
  if UI.previewEnds and GetTime() >= UI.previewEnds then
    UI.previewEnds = nil
    this:Hide()
    if not sepgp._runningBid then sepgp:StopBidTimer() end
    -- (the made-up bids stay a moment after the bar drains, then go)
    UI.previewBidsOff = GetTime() + 4
    this.after = true
  end
end)
local previewAfter = CreateFrame("Frame")
previewAfter:SetScript("OnUpdate", function()
  if UI.previewBidsOff and GetTime() >= UI.previewBidsOff and not UI.previewEnds then
    UI.previewBidsOff = nil
    previewBidsEnd()
  end
end)

local STYLES = { { "normal", "Normal" }, { "compact", "Compact" }, { "slim", "Slim bar" } }
local STYLE_TEXT = {
  normal = "Everything: the item, the costs, who had it before, what you wear, your PR after, the bid buttons and everyone's bids.",
  compact = "The item, the costs and the bid buttons, then your bid and place in line. No info lines or bid list.",
  slim = "One bar: the item, your bid and place, the five bid buttons with their cost and the countdown. Click another button to change your bid.",
}
local DOCKS = { { "off", "Off (it floats)" }, { "right", "pfUI: right chat panel" }, { "left", "pfUI: left chat panel" },
}
local DOCK_ALIGN = { { "bottom", "Bottom" }, { "top", "Top" } }
local DOCK_STYLES = { { "compact", "Compact (fits a dock)" }, { "slim", "Slim bar" }, { "same", "As outside the dock" } }

-- in their groups, as the side menu shows them: key, name, icon, the grey
-- line under the name on the head
local SECTIONS = {
  { "windows", "Windows & Text", group = "Look", icon = "INV_Misc_Spyglass_02", sub = "Size, see-through and text of every window" },
  { "colors", "Colours", icon = "INV_Misc_Gem_Opal_01", sub = "The accent and the window's colours" },
  { "anim", "Animations", icon = "Spell_Nature_Lightning", sub = "How windows, lists and bars move" },
  { "sounds", "Sounds", icon = "Ability_Warrior_BattleShout", sub = "What plays when you win, and with the banner" },
  { "bid", "Bid Window", group = "Raid Night", icon = "INV_Misc_Coin_01", sub = "What every raider sees when an item is up for bids" },
  { "loot", "Loot", icon = "INV_Misc_Bag_10", sub = "The loot window, and giving items out" },
  { "dock", "Docking", icon = "INV_Misc_Gear_01", sub = "The bid window in a pfUI chat panel" },
  { "alerts", "Alerts", icon = "Spell_Holy_BorrowedTime", sub = "Toasts, banners and the bid timer" },
  { "calendar", "Calendar", group = "Pages", icon = "INV_Misc_Note_02", sub = "The calendar and soft-reserves" },
  { "rankings", "Rankings", icon = "Ability_DualWield", sub = "Threat for the tank score" },
  { "raidtools", "Raid Tools", officer = true, icon = "INV_Crown_01", sub = "For officers" },
  { "share", "Share Settings", group = "Other", icon = "INV_Letter_01", sub = "Copy them from another character, or as text" },
}
-- a section this player gets: Raid tools for officers; the rest for all
-- (Loot too: anyone can set it up before they loot a raid)
local function sectionShown(sct)
  -- (the Blizzard look keeps the game's own colours: no Colours section)
  -- nor the sections it ignores: Animations (it has none, but for the
  -- "You won" banner's, under Alerts) and Docking (pfUI's chat panels)
  if UI.Blizz() and (sct[1] == "colors" or sct[1] == "dock") then return false end
  if UI.Still() and sct[1] == "anim" then return false end
  if sct.officer then return admin() end
  return true
end
local AUTO_HIDE = { { "never", "Never" }, { "bid", "5 s after you bid" }, { "closed", "5 s after bidding closes" } }

-- The Settings tab: a sidebar of sections on the left, one section shown
-- on the right, the preview buttons under it.
function UI.builders.prefs(p)
  -- the side menu on the left, in groups (as Raid / Guild / Officer have
  -- theirs); the shown section on its right, under its head
  local K = UI.kit
  -- (the Blizzard look: as wide as the other pages' side menus, NAV_W)
  local SIDE = UI.Blizz() and 150 or 128
  local TOP = 44                       -- where the sections start
  local PX = SIDE + (UI.Blizz() and 12 or 10)
  local PW = UI.SETTINGS_W - PX        -- their width
  -- a second column inside a card: a little left of the middle, so a menu
  -- and its button, or a slider and what it says, end inside the card
  local COL2 = math.floor(PW * 0.42) + 6
  p.opts, p.sections, p.sectionButtons, p.cards = {}, {}, {}, {}

  -- the grey panel behind the sections: placed by two corners, like Raid
  -- Night's (a card sized with SetWidth/SetHeight drew only part of its
  -- backdrop in the game: a small square in its corner, no grey)
  local back = card(p)
  back:SetPoint("TOPLEFT", p, "TOPLEFT", PX, -TOP)
  back:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", PX + PW, 30)
  p.sectionBack = back
  -- a section: its title and controls, over that panel (no backdrop of its own)
  local function section(key, title, height)
    local c = card(p, title)
    cards[c] = nil
    c:SetBackdrop(nil)
    c.flatBg = nil
    if c.SetFrameLevel and back.GetFrameLevel then c:SetFrameLevel((back:GetFrameLevel() or 1) + 2) end
    -- (the head has the section's name: the card's own title goes)
    if c.title then c.title:Hide() headings[c.title] = nil end
    c:SetPoint("TOPLEFT", p, "TOPLEFT", PX, -TOP + 18)
    c:SetWidth(PW) c:SetHeight(height)
    c.flowSection = c
    c:Hide()
    p.sections[key] = c
    p.cards[key] = c
    return c
  end
  local function showSection(key)
    for _, sct in ipairs(SECTIONS) do
      if sct[1] == key and not sectionShown(sct) then key = "windows" end
    end
    if not p.sections[key] then key = "windows" end
    local was = p.section
    p.section = key
    UI:State().prefsSection = key
    for k, s in pairs(p.sections) do if k == key then s:Show() else s:Hide() end end
    for _, sct in ipairs(SECTIONS) do
      if sct[1] == key then p.head:Set(sct[2], sct.sub .. "  ·  this character only", sct.icon) end
    end
    -- a new section fades in from a little lower
    local s = p.sections[key]
    if was and was ~= key and s and A:On("tabs") and p:IsVisible() then
      A:Tween(s, "reveal", 0, 1, A:Dur("tabs", 0.22), function(o, v)
        o:SetAlpha(v)
        o:ClearAllPoints()
        o:SetPoint("TOPLEFT", p, "TOPLEFT", PX, -TOP + 18 - (1 - v) * 10)
      end, nil, A.ease.out)
    end
    p:Fit()
    -- its animated preview, on the right (preview.lua)
    if sepgp_preview and p:IsVisible() then sepgp_preview:Show(key) end
    p:PaintSections()
  end
  function p:PaintSections()
    -- the sections this player gets, down the side menu under their
    -- groups' names (a group with none shown loses its name too)
    local y, t, bg, bd = 0, UI:Accent()
    local groupL
    for _, sct in ipairs(SECTIONS) do
      if sct.group then
        groupL = p.groupLabels[sct.group]
        groupL:Hide()
      end
      local b = p.sectionButtons[sct[1]]
      local on = sectionShown(sct)
      UI.ShowIf(b, on)
      if on then
        if groupL and not groupL:IsShown() then
          if y > 0 then y = y + 6 end
          groupL:ClearAllPoints()
          if p.navBox then groupL:SetPoint("TOPLEFT", p.navBox, "TOPLEFT", 9, -y - 8)
          else groupL:SetPoint("TOPLEFT", p, "TOPLEFT", 4, -y - 2) end
          groupL:Show()
          y = y + (p.navBox and 18 or 16)
        end
        b:ClearAllPoints()
        if p.navBox then b:SetPoint("TOPLEFT", p.navBox, "TOPLEFT", 5, -y - 6) y = y + 30
        else b:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -y) y = y + 28 end
      end
    end
    -- (down the whole side to the footer, as the other pages' side menus;
    -- at least as tall as its sections need)
    if p.navBox then
      p.navBox:SetHeight(y + 12)
      local win = UI.frame
      if win then
        p.navBox:ClearAllPoints()
        p.navBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        p.navBox:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", UI.PadX(), 40)
      end
    end
    for k, b in pairs(p.sectionButtons) do
      local on = k == p.section
      b.bgColor = on and bg or { 0.08, 0.08, 0.09 }
      UI.SetBg(b, b.bgColor)
      if on then b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1) else b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1) end
      if on then b.label:SetTextColor(t[1], t[2], t[3]) else b.label:SetTextColor(0.8, 0.8, 0.8) end
      b.icon:SetVertexColor(on and 1 or 0.6, on and 1 or 0.6, on and 1 or 0.6)
      if on then b.stripe:SetVertexColor(t[1], t[2], t[3], 1) b.stripe:Show() else b.stripe:Hide() end
      if b.SetTabActive then b:SetTabActive(on) end
    end
    -- the chosen one's stripe grows in, its icon pops
    local sb = p.sectionButtons[p.section]
    if sb and p.paintedSection ~= p.section then
      p.paintedSection = p.section
      local isz = UI.Blizz() and 20 or 16
      A:Tween(sb.icon, "pop", isz + 6, isz, A:Dur("tabs", 0.25), function(o, v) o:SetWidth(v) o:SetHeight(v) end)
      A:Tween(sb.stripe, "grow", 2, 20, A:Dur("tabs", 0.2), function(o, v) o:SetHeight(v) end)
    end
  end
  p.ShowSection = function(_, key) showSection(key) end
  -- lays the sections out again and makes the window tall enough for the
  -- tallest of them (at a big text size): one height for every section and
  -- page, so the window doesn't jump from one size to the next
  function p:Fit()
    local need = 0
    for key, c in pairs(p.cards) do
      UI:Reflow(c)
      local s = p.sections[key]
      if s then need = math.max(need, (s:GetHeight() or 0) + TOP + 40 - (H - 106)) end
    end
    if p:IsVisible() then UI:Grow(need) end
  end

  -- the side menu: an icon, a name; the chosen one has a stripe on its left
  p.groupLabels = {}
  if UI.Blizz() then
    p.navBox = CreateFrame("Frame", nil, p)
    p.navBox:SetWidth(SIDE)
    p.navBox:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    UI.BlizzSunken(p.navBox)
  end
  for _, sct in ipairs(SECTIONS) do
    local key = sct[1]
    if sct.group then p.groupLabels[sct.group] = K.lbl(p.navBox or p, sct.group) end
    local b = button(p.navBox or p, sct[2], function() showSection(key) end)
    -- (the Blizzard look: as tall as the other pages' side buttons, their
    -- icon's size and place)
    local nbz = UI.Blizz()
    b:SetWidth(p.navBox and SIDE - 10 or SIDE) b:SetHeight(nbz and 30 or 25)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", nbz and 36 or 28, 0)
    b.label:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.label:SetJustifyH("LEFT")
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetTexture("Interface\\Icons\\" .. sct.icon)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ic:SetWidth(nbz and 20 or 16) ic:SetHeight(nbz and 20 or 16)
    ic:SetPoint("CENTER", b, "LEFT", nbz and 19 or 15, 0)
    b.icon = ic
    local stripe = b:CreateTexture(nil, "OVERLAY")
    stripe:SetTexture("Interface\\Buttons\\WHITE8X8")
    stripe:SetWidth(3) stripe:SetHeight(20)
    stripe:SetPoint("LEFT", b, "LEFT", 1, 0)
    stripe:Hide()
    b.stripe = stripe
    if UI.Blizz() then UI.BlizzNav(b) end
    p.sectionButtons[key] = b
  end
  -- the head: the section's name, its grey line, "..." (Show the Preview;
  -- Back to Defaults, red, asks first)
  local head = K.head(p)
  head:ClearAllPoints()
  head:SetPoint("TOPLEFT", p, "TOPLEFT", PX, 0)
  head:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  p.head = head
  -- (kept for old callers: the line on the head says it now)
  p.sideNote = K.null
  -- the preview panel, if it was closed
  local function showPreviewNow()
    UI:State().previewHidden = nil
    if sepgp_preview then sepgp_preview:Show(p.section) end
    p:Refresh()
  end
  p.showPreview = { click = showPreviewNow, shown = false,
    IsShown = function(self) return self.shown end, Show = function(self) self.shown = true end,
    Hide = function(self) self.shown = false end }
  p:SetScript("OnShow", function()
    if sepgp_preview then sepgp_preview:Show(p.section) end
    p:Fit()
  end)
  p:SetScript("OnHide", function()
    if sepgp_preview then sepgp_preview:Hide() end
  end)

  -- an option: a checkbox for A:Pref(key); motion = greyed out while the
  -- animations are off
  local function opt(parent, label, key, y, indent, motion, x)
    local c
    c = checkbox(parent, label, function(_, v)
      A:SetPref(key, v)
      p:Refresh()
      if c.onChange then c.onChange(v) end
    end)
    c:SetPoint("TOPLEFT", parent, "TOPLEFT", (x or 0) + (indent and 30 or 10), y)
    c.key, c.motion = key, motion
    table.insert(p.opts, c)
    return c
  end
  -- a small dropdown after a checkbox's label or a text (or at x, y)
  -- (an entry { title = "...", newColumn = true } is a heading; menu: a
  -- list for the menu, with headings, instead of `list`)
  local function pick(parent, after, width, list, key, fmt, picked, menuList, hover, closed)
    local d
    d = dropdown(parent, width, function()
      local out = {}
      for _, v in ipairs(menuList or list) do
        if type(v) == "table" and v.title then
          table.insert(out, { text = v.title, title = true, newColumn = v.newColumn })
        else
          local value = type(v) == "table" and v[1] or v
          local label = type(v) == "table" and v[2] or string.format(fmt, v)
          table.insert(out, { text = label, value = value, checked = A:Pref(key) == value })
        end
      end
      return out
    end, function(v) A:SetPref(key, v) p:Refresh() if picked then picked(v) end end,
      -- the preview plays the option under the mouse
      hover or function(v) sepgp_preview:Try(key, v) end,
      closed or function() sepgp_preview:Try(key, nil) end)
    d:SetPoint("LEFT", after, "RIGHT", 8, 0)
    d.key, d.list, d.fmt = key, list, fmt
    return d
  end
  local function lbl(parent, s, x, y)
    local t = text(parent, "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetText(s)
    t.flowWrap = true
    return t
  end
  local function grey(parent, s, x, y, w)
    local t = text(parent, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
    t:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    t:SetWidth(w or (PW - x - 12))
    t.sepgpWidth = w or (PW - x - 12)
    t:SetText(s)
    t.flowWrap = true
    return t
  end
  -- a dropdown in the card's right column, on the line of label `l`
  local function at(d, parent, y) d:ClearAllPoints() d:SetPoint("TOPLEFT", parent, "TOPLEFT", COL2, y + 5) return d end
  local bidChanged = function()
    if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
    if sepgp.PlaceBidPopup then sepgp:PlaceBidPopup() end
  end
  local look = function() UI:ApplyLook() end

  -- Windows: sizes
  local wc = section("windows", "Windows and text", 410)
  -- a slider for A:Pref(key) in the card's right column; `scale`: stored
  -- as v / scale (percentages)
  local function slide(parent, y, key, min, max, step, fmt, live, after, scale)
    scale = scale or 1
    -- (as long as leaves room after it for what it says, "100% of its width")
    local sl = slider(parent, math.min(190, PW - 12 - COL2 - 112), min, max, step, fmt, function(v)
      A:SetPref(key, v / scale)
      if after then after(v) end
      if not live then p:Refresh() end
    end, live)
    sl:SetPoint("TOPLEFT", parent, "TOPLEFT", COL2, y + 2)
    sl.key, sl.scale = key, scale
    table.insert(p.sliders, sl)
    return sl
  end
  local pctFmt = function(v) return string.format("%d%%", v) end
  p.sliders = {}
  lbl(wc, "BoW-EPGP windows", 12, -40)
  -- (applied once you let go: the window you drag it in changes size)
  local uiScale = slide(wc, -40, "uiScale", 50, 150, 5, pctFmt, false, look, 100)
  grey(wc, "This window, the master looter's roll window and the other BoW-EPGP windows. Applied when you let go.", 12, -58)
  lbl(wc, "Bid window and roll popup", 12, -92)
  local popScale = slide(wc, -92, "bidScale", 50, 150, 5, pctFmt, true, look, 100)
  grey(wc, "The windows every raider gets for a bid or a roll." .. (UI.Blizz() and "" or " Docked, the Docking size counts instead."), 12, -110)
  lbl(wc, "Text size", 12, -144)
  local textSize = slide(wc, -144, "textSize", 80, 140, 5, pctFmt, false, look, 100)
  grey(wc, "The text in every BoW-EPGP window, on its own: keeps lists readable in a small window.", 12, -162)
  lbl(wc, "List rows", 12, -196)
  local rowH = slide(wc, -196, "listRowH", 14, 28, 1, function(v) return v .. " px" end, false, look)
  opt(wc, "Every other list row a little lighter", "listStripes", -222).onChange = look
  opt(wc, "Lock the bid window and roll popup in place", "bidLock", -248)
  local resetPos = button(wc, "Put the bid window and roll popup back in place", function()
    if sepgp.ResetBidPopupPlace then sepgp:ResetBidPopupPlace() end
    say("Bid window and roll popup back in place: at the top of the screen, or in their dock.")
  end)
  resetPos:SetPoint("TOPLEFT", wc, "TOPLEFT", 12, -280)
  -- the look: the addon's own, or the game's frames and buttons
  -- (ForeverUI's look only while that addon is there, or while it is picked)
  local LOOKS = { modern = "Modern", blizzard = "Blizzard", forever = "ForeverUI" }
  local hasForever = UI.forever.Loaded()
  local THEMES = { { "modern", "Modern" }, { "blizzard", "Blizzard" } }
  if hasForever or A:Pref("theme") == "forever" then table.insert(THEMES, { "forever", "ForeverUI" }) end
  local themeL = lbl(wc, "Look", 12, -318)
  local theme = at(pick(wc, themeL, 150, THEMES, "theme", nil, function(v)
    if v ~= UI.LookName() then
      say("The " .. LOOKS[v] .. " look applies after a reload: click Reload Now, or type /reload.")
    end
  end, nil, function() end, function() end), wc, -318)
  grey(wc, "Modern: the addon's own look, in your colours. Blizzard: the game's own frames, buttons and tick boxes, in its gold, for those who like the classic look." .. (hasForever and " ForeverUI: to match that addon." or "") .. " Applies after a reload.", 12, -338)
  local reload = button(wc, "Reload Now", function() ReloadUI() end)
  reload:SetPoint("TOPLEFT", wc, "TOPLEFT", 12, -374)
  p.themeReload, p.themePick = reload, theme

  -- Bid window: style and dock
  local bc = section("bid", "Bid window", 316)
  local style = at(pick(bc, lbl(bc, "Style", 12, -38), 150, STYLES, "bidStyle", nil, bidChanged), bc, -38)
  local styleText = grey(bc, "", 12, -58)
  local minimized = opt(bc, "Open as the Slim bar (+ shows the whole window)", "bidMinimized", -92)
  local autoHide = at(pick(bc, lbl(bc, "Close by itself", 12, -124), 150, AUTO_HIDE, "bidAutoHide", nil, nil), bc, -124)
  opt(bc, "Ask before PASS (it closes the window)", "confirmPass", -148)
  lbl(bc, "|cffa8a8a8Show in the bid window:|r", 12, -180)
  opt(bc, "Item priority note", "infoPrio", -198, true).onChange = bidChanged
  opt(bc, "Who had it before", "infoHistory", -220, true).onChange = bidChanged
  opt(bc, "What you wear in that slot", "infoWorn", -242, true).onChange = bidChanged
  opt(bc, "Your PR if you win", "infoPR", -198, nil, nil, COL2).onChange = bidChanged
  opt(bc, "\"on your wishlist\"", "infoWish", -220, nil, nil, COL2).onChange = bidChanged
  opt(bc, "Where you'd stand", "infoStand", -242, nil, nil, COL2).onChange = bidChanged
  grey(bc, UI.Blizz() and "The loot window: Loot." or "To have it pop up in a pfUI chat panel: Docking. The loot window: Loot.", 12, -282)

  -- Docking: where the bid window pops up, and how big it is there
  local dc = section("dock", "Docking", 316)
  local dock = at(pick(dc, lbl(dc, "Dock the bid window", 12, -40), 170, DOCKS, "bidDock", nil, bidChanged), dc, -40)
  local dockText = grey(dc, "", 12, -62)
  lbl(dc, "Size in the dock", 12, -104)
  local dockSize = slide(dc, -104, "bidDockSize", 40, 100, 5, function(v) return string.format("%d%% of its width", v) end,
    true, bidChanged, 100)
  local alignL = lbl(dc, "Sits at its", 12, -136)
  local dockAlign = at(pick(dc, alignL, 110, DOCK_ALIGN, "bidDockAlign", nil, bidChanged), dc, -136)
  local dsL = lbl(dc, "Style in the dock", 12, -168)
  local dockStyle = at(pick(dc, dsL, 170, DOCK_STYLES, "bidDockStyle", nil, bidChanged), dc, -168)
  local dockLock = opt(dc, "Lock it to the dock (unticked: drag it to move it from there)", "bidDockLock", -200)
  dockLock.onChange = bidChanged
  local dockState = grey(dc, "", 12, -234)
  p.dockStyle, p.dsL = dockStyle, dsL
  p.dockSize, p.dockAlign, p.dockState, p.dockLock = dockSize, dockAlign, dockState, dockLock

  -- Colours: one of background, border or accent, picked on a colour
  -- wheel or from presets; the opacity
  local cc = section("colors", "Colours", 352)
  local TARGETS = {
    { "bg", "Background", "bgColor", "bgCustom", UI.BG_COLORS },
    { "border", "Border", "borderColor", "borderCustom", UI.BORDER_COLORS },
    { "accent", "Accent", "accent", "accentCustom", UI.ACCENTS },
  }
  local function target()
    for _, tg in ipairs(TARGETS) do if tg[1] == p.colorTarget then return tg end end
    return TARGETS[1]
  end
  p.colorTarget = "bg"
  -- coalesced: at most once a frame while the wheel turns
  local applier = CreateFrame("Frame", nil, cc)
  applier:Hide()
  applier:SetScript("OnUpdate", function() this:Hide() UI:ApplyColors() p:PaintColors() end)
  p.colorTargets = {}
  for i, tg in ipairs(TARGETS) do
    local which = tg[1]
    local b = button(cc, tg[2], function() p.colorTarget = which p:Refresh() end)
    b:SetWidth(118) b:SetHeight(24)
    b:SetPoint("TOPLEFT", cc, "TOPLEFT", 12 + (i - 1) * 124, -34)
    -- (on a light rim: a dark colour shows against the dark button)
    local rim = b:CreateTexture(nil, "ARTWORK")
    rim:SetTexture(WHITE)
    rim:SetVertexColor(0.62, 0.62, 0.66, 1)
    rim:SetWidth(14) rim:SetHeight(14)
    rim:SetPoint("LEFT", b, "LEFT", 7, 0)
    local sw = b:CreateTexture(nil, "OVERLAY")
    sw:SetTexture(WHITE)
    sw:SetWidth(12) sw:SetHeight(12)
    sw:SetPoint("CENTER", rim, "CENTER", 0, 0)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", sw, "RIGHT", 6, 0)
    b.swatch, b.which = sw, which
    p.colorTargets[which] = b
  end
  local wheel = colorWheel(cc, function(r, g, b)
    local tg = target()
    A:SetPref(tg[4], { r, g, b })
    A:SetPref(tg[3], "custom")
    applier:Show()
  end)
  wheel:SetPoint("TOPLEFT", cc, "TOPLEFT", 16, -70)
  -- (without a wheel: the game's colour picker)
  local gamePicker = button(cc, "Pick a colour...", function()
    local tg = target()
    UI:PickColor(tg[1], tg[3], tg[4], A:Pref(tg[3]), function() p:Refresh() end)
  end)
  gamePicker:SetPoint("TOPLEFT", cc, "TOPLEFT", 16, -70)
  if wheel.works then gamePicker:Hide() else wheel:Hide() end
  local presetL = lbl(cc, "|cffa8a8a8Presets|r", 206, -72)
  p.presets = {}
  for i = 1, 8 do
    -- a light plate with the colour inside: dark colours show on the dark page
    local sw = CreateFrame("Button", nil, cc)
    sw:SetWidth(26) sw:SetHeight(26)
    flat(sw, 0.3, 0.3, 0.33, 1, 0.55, 0.55, 0.6)
    sw:SetPoint("TOPLEFT", cc, "TOPLEFT", 206 + math.mod(i - 1, 4) * 32, -90 - math.floor((i - 1) / 4) * 32)
    local chip = sw:CreateTexture(nil, "ARTWORK")
    chip:SetTexture(WHITE)
    chip:SetPoint("TOPLEFT", sw, "TOPLEFT", 4, -4)
    chip:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", -4, 4)
    sw.chip = chip
    sw:SetScript("OnClick", function()
      local tg = target()
      A:SetPref(tg[3], this.id)
      UI:ApplyColors()
      p:Refresh()
    end)
    sw:SetScript("OnEnter", function()
      this:SetBackdropBorderColor(1, 1, 1, 1)
      GameTooltip:SetOwner(this, "ANCHOR_TOP")
      GameTooltip:SetText(this.name or "")
      GameTooltip:Show()
    end)
    sw:SetScript("OnLeave", function() GameTooltip:Hide() p:PaintColors() end)
    p.presets[i] = sw
  end
  local colorName = text(cc, "GameFontHighlightSmall", nil, nil, nil, "LEFT")
  colorName:SetPoint("TOPLEFT", cc, "TOPLEFT", 206, -152)
  colorName:SetWidth(PW - 220)
  local defaultBtn = button(cc, "Default", function()
    local tg = target()
    A:SetPref(tg[3], A.DEFAULTS[tg[3]])
    UI:ApplyColors()
    p:Refresh()
  end)
  defaultBtn:SetPoint("TOPLEFT", cc, "TOPLEFT", 206, -172)
  local pfNote = grey(cc, "", 206, -200, PW - 220)
  lbl(cc, "BoW-EPGP windows: opacity", 12, -238)
  local winAlpha = slide(cc, -238, "winAlpha", 20, 100, 5, pctFmt, true, function() UI:ApplyColors() end, 100)
  lbl(cc, "Bid window and roll popup: opacity", 12, -270)
  local popAlpha = slide(cc, -270, "popAlpha", 20, 100, 5, pctFmt, true, function() UI:ApplyColors() end, 100)
  grey(cc, "Lower lets the game show through. Opacity works with pfUI too.", 12, -298)
  -- the target buttons' swatches and the presets for the target
  local function colorOf(tg, id)
    if tg[1] == "accent" then
      if id == "class" then
        local _, class = UnitClass("player")
        local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if c then return c.r, c.g, c.b end
      end
      for _, c in ipairs(UI.ACCENTS) do if c[1] == id and c[3] then return c[3], c[4], c[5] end end
      return 1, 0.82, 0
    end
    if id == "class" then
      local _, class = UnitClass("player")
      local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
      if c then return c.r, c.g, c.b end
    elseif id == "none" then
      return UI:ThemeColor("bg")
    end
    for _, c in ipairs(tg[5]) do if c[1] == id and c[3] then return c[3], c[4], c[5] end end
    return 0.5, 0.5, 0.5
  end
  function p:PaintColors()
    for _, tg in ipairs(TARGETS) do
      local b = p.colorTargets[tg[1]]
      local r, g, bl
      if tg[1] == "accent" then local t = UI:Accent() r, g, bl = t[1], t[2], t[3]
      else r, g, bl = UI:ThemeColor(tg[1]) end
      b.swatch:SetVertexColor(r, g, bl, 1)
    end
    local tg = target()
    local cur = A:Pref(tg[3])
    local i = 0
    for _, c in ipairs(tg[5]) do
      if c[1] ~= "custom" then
        i = i + 1
        local sw = p.presets[i]
        if sw then
          sw.id, sw.name = c[1], c[2]
          local cr, cg, cb = colorOf(tg, c[1])
          sw.chip:SetVertexColor(cr, cg, cb, 1)
          -- a dark colour: the true one at the bottom, the same hue brighter
          -- at the top, so the dark presets can be told apart (black stays black)
          local m = math.max(cr, cg, cb)
          if m > 0 and m < 0.4 and sw.chip.SetGradient then
            local k = 0.5 / m
            sw.chip:SetGradient("VERTICAL", cr, cg, cb, cr * k, cg * k, cb * k)
          end
          -- the one picked: on a plate of the accent
          if cur == c[1] then
            local ac = UI:Accent()
            sw:SetBackdropColor(ac[1], ac[2], ac[3], 1) sw:SetBackdropBorderColor(1, 1, 1, 1)
          else
            sw:SetBackdropColor(0.3, 0.3, 0.33, 1) sw:SetBackdropBorderColor(0.55, 0.55, 0.6, 1)
          end
          sw:Show()
        end
      end
    end
    for j = i + 1, table.getn(p.presets) do p.presets[j]:Hide() end
    local name = "Your own colour"
    for _, c in ipairs(tg[5]) do if c[1] == cur and cur ~= "custom" then name = c[2] end end
    colorName:SetText(tg[2] .. ": |cffffffff" .. name .. "|r")
  end
  p.wheel, p.gamePicker, p.defaultBtn, p.colorName = wheel, gamePicker, defaultBtn, colorName

  -- Animations
  local ac = section("anim", "Animations", 326)
  local master = checkbox(ac, "Animations", function(_, v)
    A:SetOff(not v)
    p:Refresh()
  end)
  master:SetPoint("TOPLEFT", ac, "TOPLEFT", 10, -32)
  local speedL = lbl(ac, "Speed", 12, -64)
  local speed = pick(ac, speedL, 90, SPEEDS, "speed")
  local low = opt(ac, "Pause while the frame rate is under", "lowfps", -92, nil, true)
  local fps = pick(ac, low.labelText, 70, FPS, "fps", "%d FPS")
  -- two columns, each under its heading, on the same lines
  lbl(ac, "|cffffd100Everywhere|r", 12, -128)
  opt(ac, "Windows fade in and out", "windows", -148, nil, true)
  opt(ac, "Windows slide as they open", "slide", -172, true, true).sub = "windows"
  opt(ac, UI.Forever() and "Tabs: pages fade in, their bars grow" or "Tabs: the gold line slides, pages fade in", "tabs", -196, nil, true)
  opt(ac, "Lists and text boxes scroll smoothly", "scroll", -220, nil, true)
  opt(ac, "Buttons and rows ease their highlight", "hover", -244, nil, true)
  opt(ac, "Buttons sink when pressed", "press", -268, nil, true)
  opt(ac, "Timer bars pulse and shine", "shine", -292, nil, true)
  local inRaid = lbl(ac, "|cffffd100In raids|r", COL2 + 10, -128)
  opt(ac, "Standings: changed rows glow and count up", "changes", -148, nil, true, COL2)
  opt(ac, "Bid window slides in with the item's colour", "bidflash", -172, nil, true, COL2)
  opt(ac, "Bid window pulses red in the last 5 seconds", "urgent", -196, nil, true, COL2)
  grey(ac, "They pause by themselves when the frame rate drops.", COL2 + 10, -226, PW - COL2 - 24)

  -- Alerts
  -- (the drop-downs in the card's right column, one row each, as elsewhere)
  local lc = section("alerts", "Alerts", 342)
  local toasts = opt(lc, "Toasts in this window, for", "toasts", -36)
  local toastS = at(pick(lc, toasts.labelText, 90, TOAST_S, "toastSeconds", "%d s"), lc, -38)
  local banner = opt(lc, "\"You won\" banner, shown for", "banner", -70)
  local bannerS = at(pick(lc, banner.labelText, 90, BANNER_S, "bannerSeconds", "%d s"), lc, -72)
  local bsL = lbl(lc, "Banner style", 36, -106)
  -- (the preview plays the style picked; Try it shows it on the screen)
  local bannerStyle = at(pick(lc, bsL, 150, sepgp_fx.BANNER_STYLES, "bannerStyle"), lc, -106)
  local tryBanner = button(lc, "Try it", function() sepgp_fx:Won(SAMPLE_ITEM, "MS  ·  50 GP") end)
  tryBanner:SetPoint("LEFT", bannerStyle, "RIGHT", 8, 0)
  local confetti = opt(lc, "Celebration", "bannerConfetti", -138, true)
  confetti.sub = "banner"
  -- grouped in two columns; the preview plays the one under the mouse
  local extraPick = at(pick(lc, confetti.labelText, 150, sepgp_fx.EXTRAS, "bannerExtra", nil, nil,
    sepgp_fx:ExtrasMenu(), function(v) sepgp_preview:TryCelebration(v) end,
    function() sepgp_preview:TryCelebration(nil) end), lc, -140)
  local amL = lbl(lc, "Amount", 66, -174)
  local amountPick = at(pick(lc, amL, 150, sepgp_fx.AMOUNTS, "bannerAmount"), lc, -174)
  local itemCol = opt(lc, "In the item's colours", "bannerExtraItem", -202, true, nil, 30)
  itemCol.sub = "bannerConfetti"
  opt(lc, "Minimap icon glows when something needs you", "glow", -240)
  opt(lc, "\"Your night\" when you leave the raid (EP, items, PR, place)", "nightSummary", -266)
  opt(lc, "Banner when you make a boss's top 3 (Rankings, from Chronicle)", "chronBanner", -292)

  -- Sounds
  local sc = section("sounds", "Sounds", 210)
  local soundList = {}
  for _, snd in ipairs(sepgp_fx.SOUNDS) do table.insert(soundList, { snd[1], snd[2] }) end
  local sound = opt(sc, "Sound with the \"You won\" banner", "sound", -36)
  sound.sub = "banner"
  local soundPick = at(pick(sc, sound.labelText, 130, soundList, "winSound", nil, function(v) sepgp_fx:PlayWinSound(v) end), sc, -38)
  local play = button(sc, "Play", function() sepgp_fx:PlayWinSound() end)
  play:SetPoint("LEFT", soundPick, "RIGHT", 6, 0)
  grey(sc, "Your own file: put a win.wav in the addon's Sounds folder.", 36, -62)
  local bidSoundList = { { "off", "Off" } }
  for _, x in ipairs(soundList) do table.insert(bidSoundList, x) end
  local bsL = lbl(sc, "When the bid window pops up", 12, -104)
  local bidSoundPick = at(pick(sc, bsL, 130, bidSoundList, "bidSound", nil, function(v)
    if v ~= "off" then sepgp_fx:PlayWinSound(v) end
  end), sc, -104)
  local playBid = button(sc, "Play", function()
    local v = A:Pref("bidSound")
    if v and v ~= "off" then sepgp_fx:PlayWinSound(v) end
  end)
  playBid:SetPoint("LEFT", bidSoundPick, "RIGHT", 6, 0)
  local usL = lbl(sc, "Last 5 seconds, if you haven't bid", 12, -136)
  local urgentPick = at(pick(sc, usL, 130, bidSoundList, "urgentSound", nil, function(v)
    if v ~= "off" then sepgp_fx:PlayWinSound(v) end
  end), sc, -136)

  -- Loot: the master looter's loot window and the roll window with it
  local lootChanged = function()
    if sepgp_lootWin and sepgp_lootWin.Refresh then sepgp_lootWin:Refresh() end
    if sepgp_rollsMod and sepgp_rollsMod.Refresh then sepgp_rollsMod:Refresh() end
  end
  local loc = section("loot", "Loot", 368)
  local function lootHead(s, y)
    local t = UI.AccentText(text(loc, "GameFontNormalSmall", 1, 0.82, 0))
    t:SetPoint("TOPLEFT", loc, "TOPLEFT", 12, y)
    t:SetText(s)
  end
  opt(loc, "BoW-EPGP's loot window", "lootWindow", -36).onChange = lootChanged
  grey(loc, "For master loot raids. Off: the game's own loot window, or pfUI's.", 36, -60, PW - 48)
  lootHead("When you are the master looter", -92)
  local AWARD_MODES = { { "give", "Give to (pick who from a menu)" }, { "award", "Award to the winner (one click)" } }
  p.awardMode = at(pick(loc, lbl(loc, "Giving out an item", 12, -114), 240, AWARD_MODES, "awardMode", nil, function()
    lootChanged()
    if sepgp._awardInfo and sepgp.LayoutAwardSection then sepgp:LayoutAwardSection() end
  end), loc, -114)
  grey(loc, "Nothing is given until you click. With Award, right-click it for the Give to menu.", 12, -142, PW - 24)
  opt(loc, "The roll window sits under the loot window, as one", "rollAttach", -178).onChange = lootChanged
  opt(loc, "Your own roll buttons in the roll window (no roll popup for you)", "mlRollHere", -204).onChange = lootChanged
  opt(loc, "Show who D/E and Bank are, under the loot window", "lootRoles", -230).onChange = lootChanged
  opt(loc, "Raid leader: whisper raiders with an older BoW-EPGP to update (once each)", "versionNudge", -256)
  grey(loc, "D/E and Bank only get items while in the group. Right-click a player to set them.", 12, -288, PW - 24)
  grey(loc, "Roll length, announces and auto loot: Soft-res page, Loot master tools.", 12, -310)
  grey(loc, "A give to put right: History page, Undo or Move on its GP charge.", 12, -332)

  -- Calendar: soft-reserve sheets
  local cac = section("calendar", "Calendar and soft-reserves", 316)
  opt(cac, "Remind me in a raid when I haven't soft-reserved yet", "srRemind", -36)
  opt(cac, "Show what is reserved, and by whom, under a sheet", "calReserved", -62)
  opt(cac, "Item, class and spec icons in soft-reserve lists", "calIcons", -88)
  opt(cac, "Look up items the game hasn't seen yet (asks the server)", "calLookup", -114)
  grey(cac, "Without the look-up, items you haven't seen show a question mark and no rarity colour.", 12, -142, PW - 24)
  local cah = UI.AccentText(text(cac, "GameFontNormalSmall", 1, 0.82, 0))
  cah:SetPoint("TOPLEFT", cac, "TOPLEFT", 12, -174)
  cah:SetText("Soft-reserve sheets you open")
  opt(cac, "Take soft-reserves by whisper (\"!sr item\"), for players without BoW-EPGP", "calWhisper", -194)
  opt(cac, "Lock the sheet in use when the first boss is pulled", "srAutoLock", -220)
  opt(cac, "Ask me to let a late joiner pick once it's locked", "srLateAsk", -246)
  grey(cac, "Only matters if you open a sheet (Soft-res page, New SR sheet).", 12, -278, PW - 24)

  -- Rankings: live threat (livelog.lua)
  local rkc = section("rankings", "Rankings", 150)
  lbl(rkc, "|cffffd100Live threat|r", 12, -36)
  local liveStatus = text(rkc, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
  liveStatus:SetPoint("TOPLEFT", rkc, "TOPLEFT", 12, -58)
  local liveState = grey(rkc, "", 12, -80)
  p.rankings = { liveState = liveState, liveStatus = liveStatus }

  -- Raid tools (officers): inviting the sign-ups
  local rtc = section("raidtools", "Raid tools", 126)
  opt(rtc, "Invite sign-ups: whisper Late and Maybe when there's room", "inviteWhisper", -36)
  opt(rtc, "Invite offline sign-ups when they log in", "inviteOffline", -62)
  grey(rtc, "Officers only. Used by Invite sign-ups on a raid's card.", 12, -96)

  -- Share: copy another character's settings, or as text
  local shc = section("share", "Share", 250)
  lbl(shc, "Copy from another character", 12, -40)
  local fromPick
  fromPick = dropdown(shc, 200, function()
    local out = {}
    for _, k in ipairs(UI:OtherChars()) do table.insert(out, { text = k, value = k, checked = p.copyFrom == k }) end
    if table.getn(out) == 0 then out[1] = { text = "No other character yet", value = nil } end
    return out
  end, function(v) p.copyFrom = v p:Refresh() end)
  at(fromPick, shc, -40)
  local copyBtn = button(shc, "Copy", function()
    if p.copyFrom and UI:CopyPrefsFrom(p.copyFrom) then say("Settings copied from " .. p.copyFrom .. ".") end
  end)
  copyBtn:SetPoint("LEFT", fromPick, "RIGHT", 6, 0)
  grey(shc, "Each character's settings are kept once you log in with it.", 12, -62)
  lbl(shc, "As text, to share with a guildie", 12, -100)
  local box = editbox(shc, PW - 24)
  box:SetPoint("TOPLEFT", shc, "TOPLEFT", 12, -118)
  box:SetMaxLetters(0)
  local shareInfo = grey(shc, "Export puts your settings in the box: Ctrl+C. To use someone's, paste theirs and Import.", 12, -176)
  local exportBtn = button(shc, "Export", function()
    box:SetText(UI:ExportPrefs())
    box:SetFocus() box:HighlightText()
    shareInfo:SetText("Copied into the box: Ctrl+C now.")
  end)
  exportBtn:SetPoint("TOPLEFT", shc, "TOPLEFT", 12, -146)
  local importBtn = button(shc, "Import", function()
    local n, why = UI:ImportPrefs(box:GetText())
    if n then shareInfo:SetText(string.format("|cff7bd88fImported %d settings.|r", n))
    else shareInfo:SetText("|cffff8a6a" .. why .. "|r") end
  end)
  importBtn:SetPoint("LEFT", exportBtn, "RIGHT", 6, 0)
  p.fromPick, p.copyBtn, p.shareBox, p.shareInfo, p.exportBtn, p.importBtn = fromPick, copyBtn, box, shareInfo, exportBtn, importBtn

  -- previews, under the section
  -- (short names after "Preview:", so they fit beside Defaults)
  local pLabel = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  pLabel:SetText("Preview:")
  local pb = button(p, "Bid window", function()
    -- (bid_item alone isn't a bid: a looted item's price is kept there too)
    local pop = sepgp_bid_popup
    local live = sepgp._runningBid or sepgp._awaitingAward
      or (pop and pop:IsShown() and not pop.closed and not (UI.previewEnds and GetTime() < UI.previewEnds + 5))
    if live then
      say("A bid is open: no preview now.")
      return
    end
    previewBidsStart()
    UI.previewBidsOff = nil
    sepgp:ShowBidPopup(SAMPLE_ITEM, "[Choker of the Firelord]", 50, UnitName("player"))
    -- a short countdown to see the bar; at the end it drains, without
    -- closing bidding (no award buttons for a sample item)
    sepgp:StartBidTimer(12)
    UI.previewEnds = GetTime() + 12.3
    previewTimer:Show()
  end)
  pLabel:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", PX, 6)
  pb:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", PX + 52, 0)
  local pw = button(p, "\"You won\"", function() sepgp_fx:Won(SAMPLE_ITEM, "MS  ·  50 GP") end)
  pw:SetPoint("LEFT", pb, "RIGHT", 6, 0)
  local pt = button(p, "Toast", function()
    sepgp_fx:Toast("This is a toast: BoW-EPGP's messages show here for a few seconds.", true)
  end)
  pt:SetPoint("LEFT", pw, "RIGHT", 6, 0)
  local pl = button(p, "Loot window", function() sepgp_lootWin:Preview() end)
  pl:SetPoint("LEFT", pt, "RIGHT", 6, 0)
  local reset = button(p, "Defaults", function()
    A:Reset()
    UI:ApplyLook()
    if sepgp.UpdateBidPopupList then sepgp:UpdateBidPopupList() end
    p:Refresh()
    say("Settings back to their defaults.")
  end)
  -- (Defaults is in "..." now, red, asking first: this button stays for
  -- that menu and old callers, out of sight)
  reset:Hide()
  K.headMore(head, function()
    -- (no Hide the Preview: the window keeps its room for it, hidden it
    -- left an empty box)
    local items = {}
    table.insert(items, { text = "Share These Settings", func = function() showSection("share") end })
    table.insert(items, { text = "Back to Defaults (All Settings)", danger = true, func = function()
      this = reset
      reset:GetScript("OnClick")()
    end })
    return items
  end)
  head:PlaceMore()
  p.master, p.speed, p.fps, p.toastS, p.bannerS, p.soundPick, p.play = master, speed, fps, toastS, bannerS, soundPick, play
  p.previews = { bid = pb, won = pw, toast = pt, loot = pl, reset = reset }
  p.uiScale, p.popScale, p.style, p.dock, p.styleText, p.dockText = uiScale, popScale, style, dock, styleText, dockText
  p.winAlpha, p.popAlpha, p.pfNote = winAlpha, popAlpha, pfNote
  p.bidSoundPick, p.playBid, p.urgentPick = bidSoundPick, playBid, urgentPick
  p.textSize, p.rowH, p.autoHide = textSize, rowH, autoHide
  p.bannerStyle, p.tryBanner, p.extraPick, p.amountPick, p.itemCol = bannerStyle, tryBanner, extraPick, amountPick, itemCol

  local function label(d)
    local v = A:Pref(d.key)
    for _, x in ipairs(d.list) do
      if type(x) == "table" and x[1] == v then return x[2] end
    end
    return d.fmt and string.format(d.fmt, v) or tostring(v)
  end
  local function enable(c, on)
    if on then c:Enable() else c:Disable() end
    c.labelText:SetAlpha(on and 1 or 0.4)
  end
  function p:Refresh()
    p:Fit()
    local animOn = not sepgp_anim_off
    -- (Reload Now: only while the look picked isn't the one in use)
    -- (ForeverUI picked but not loaded: the Blizzard look is as close as it gets)
    local want = A:Pref("theme")
    if want == "forever" and not UI.forever.Loaded() then want = "blizzard" end
    UI.ShowIf(p.themeReload, want ~= UI.LookName())
    -- Rankings: did the server answer
    local LL, rk = sepgp_livelog, self.rankings
    if LL and rk then
      rk.liveStatus:SetText("Status: " .. (LL.answered and "|cff66ff66the server shares threat|r"
        or LL.supported == false and "|cffff8866this server doesn't share threat|r"
        or "|cffbbbbbbnot checked yet (target a boss in a raid)|r"))
      rk.liveState:SetText("In a boss fight, while you target the boss, the addon asks the server for everyone's threat "
        .. "(as TWThreat does on Turtle WoW), or just listens when TWThreat is installed. Nothing is shown during the fight. "
        .. "At the kill, the threat goes to the guild, and for that boss the tank score uses the real lead over the others "
        .. "and the real times someone else took the boss. Without it, the tank score uses WrynnPost's estimate from the log.")
    end
    master:SetChecked(animOn)
    for _, c in ipairs(self.opts) do
      c:SetChecked(A:Pref(c.key) and true or false)
      local on = true
      if c.motion and not animOn then on = false end
      if c.sub and not A:Pref(c.sub) then on = false end
      enable(c, on)
    end
    for _, d in ipairs({ speed, fps, toastS, bannerS, soundPick, style, dock, dockAlign, dockStyle,
        bidSoundPick, urgentPick, autoHide, bannerStyle, extraPick, amountPick, self.awardMode, self.themePick }) do d:SetLabel(label(d)) end
    for _, sl in ipairs(self.sliders) do sl:SetTo((tonumber(A:Pref(sl.key)) or 0) * sl.scale) end
    bannerStyle:SetEnabledState(A:Pref("banner"))
    tryBanner:SetEnabledState(A:Pref("banner"))
    local celebrate = A:Pref("banner") and A:Pref("bannerConfetti") and true or false
    extraPick:SetEnabledState(celebrate)
    amountPick:SetEnabledState(celebrate)
    amL:SetTextColor(celebrate and 1 or 0.5, celebrate and 1 or 0.5, celebrate and 1 or 0.5)
    if UI:State().previewHidden then p.showPreview:Show() else p.showPreview:Hide() end
    fromPick:SetLabel(p.copyFrom or (table.getn(UI:OtherChars()) > 0 and "Pick a character" or "No other character yet"))
    copyBtn:SetEnabledState(p.copyFrom and true or false)
    UI:SnapshotPrefs()
    self:RefreshColorPick()
    self:RefreshSound(animOn)
  end
  -- Colours: the target picked, the wheel on its colour
  function p:RefreshColorPick()
    local t, bgc, bd = UI:Accent()
    for which, b in pairs(p.colorTargets) do
      local on = which == p.colorTarget
      b.bgColor = on and bgc or { 0.08, 0.08, 0.09 }
      UI.SetBg(b, b.bgColor)
      if on then b:SetBackdropBorderColor(bd[1], bd[2], bd[3], 1) b.label:SetTextColor(t[1], t[2], t[3])
      else b:SetBackdropBorderColor(0.23, 0.23, 0.25, 1) b.label:SetTextColor(0.8, 0.8, 0.8) end
    end
    if p.colorTarget == "accent" then wheel:SetTo(t[1], t[2], t[3]) else wheel:SetTo(UI:ThemeColor(p.colorTarget)) end
    self:PaintColors()
  end
  function p:RefreshSound(animOn)
    local withSound = A:Pref("banner") and A:Pref("sound")
    soundPick:SetEnabledState(withSound)
    play:SetEnabledState(withSound)
    playBid:SetEnabledState(A:Pref("bidSound") ~= "off")
    speed:SetEnabledState(animOn)
    fps:SetEnabledState(animOn and A:Pref("lowfps"))
    toastS:SetEnabledState(A:Pref("toasts"))
    bannerS:SetEnabledState(A:Pref("banner"))
    speedL:SetAlpha(animOn and 1 or 0.4)
    inRaid:SetAlpha(animOn and 1 or 0.4)
    styleText:SetText(STYLE_TEXT[A:Pref("bidStyle")] or STYLE_TEXT.normal)
    self:RefreshDock()
  end
  -- (its own function: the client's Lua allows a function 32 upvalues)
  function p:RefreshDock()
    local hasPf = pfUI and true or false
    -- (My own spot is gone: it floats instead)
    if A:Pref("bidDock") == "custom" then A:SetPref("bidDock", "off") end
    local where = A:Pref("bidDock")
    local docked = where ~= "off"
    if docked and not hasPf then
      dockText:SetText("|cffff8a6aThat needs pfUI: without it, it floats.|r")
    elseif docked then
      dockText:SetText("It pops up in pfUI's " .. where .. " chat panel (or where it would be, if the panel has no chat: next to a meter like DPSMate).")
    else
      dockText:SetText("It pops up where you last dragged it. Dock it in a pfUI chat panel instead.")
    end
    dockLock:SetAlpha(docked and 1 or 0.4)
    dockSize:SetEnabledState(docked)
    dockAlign:SetEnabledState(docked)
    alignL:SetAlpha(docked and 1 or 0.4)
    dockStyle:SetEnabledState(docked)
    dsL:SetAlpha(docked and 1 or 0.4)
    local area = docked and sepgp.BidDockArea and sepgp:BidDockArea()
    if not docked then dockState:SetText("")
    elseif area then
      dockState:SetText(string.format("Dock found: %d x %d. The bid window fills up to %d%% of its width, at its %s, and never more than its height.",
        area.w, area.h, (A:Pref("bidDockSize") or 1) * 100 + 0.5, A:Pref("bidDockAlign") == "top" and "top" or "bottom"))
    else
      dockState:SetText("|cffff8a6aNo dock found: the bid window floats.|r")
    end
    pfNote:SetText((hasPf and "Default keeps pfUI's own colours; any other colour is used over them. " or "")
      .. "Drag on the wheel, or click a preset.")
  end
  showSection(UI:State().prefsSection or "windows")
end

-- for the files after this one
shared.CHANNELS = CHANNELS
shared.TIERS = TIERS
