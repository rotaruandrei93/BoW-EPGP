-- minimap.lua
-- The old windows' names opening the new one, and the minimap icon: its
-- tooltip, click and right-click menu.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local D = AceLibrary("Dewdrop-2.0")
local UI = sepgp_ui
local shared = UI.shared
local A = sepgp_anim
local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end
local GROUPS, flat, text = shared.GROUPS, shared.flat, shared.text

---------------------------------------------------------------------------
-- Old windows now open the new one
---------------------------------------------------------------------------
function sepgp_standings:Toggle(forceShow)
  if forceShow then UI:Open("standings") else UI:Toggle("standings") end
end
function sepgp_loot:Toggle(forceShow)
  if forceShow then UI:Open("loot") else UI:Toggle("loot") end
end
function sepgp_logs:Toggle(forceShow)
  if forceShow then UI:Open("log") else UI:Toggle("log") end
end

function sepgp_standings:Refresh()
  if UI:IsShown("standings") then UI:RefreshSoon() end
end
function sepgp_logs:Refresh()
  if UI:IsShown("log") then UI:RefreshSoon() end
  if UI:IsShown("standings") then UI:RefreshSoon() end
end
function sepgp_loot:Refresh()
  if UI:IsShown("loot") then UI:RefreshSoon() end
end
function sepgp:refreshPRTabletsSoon()
  UI:RefreshSoon()
end

---------------------------------------------------------------------------
-- Minimap icon: tooltip, click, right-click menu
---------------------------------------------------------------------------
sepgp.overrideMenu = true        -- our menu only, no FuBar position/hide entries
sepgp.hideWithoutStandby = true  -- hiding the icon must not switch the addon off

-- me: EP, GP, PR and place among the raiders
function UI:MyStanding()
  local me = UnitName("player")
  local holder = sepgp:epgpHolder(me)
  local ep, gp = sepgp:get_ep_v3(holder), sepgp:get_gp_v3(holder)
  if not (ep and gp) then return nil end
  gp = math.max(gp, sepgp.VARS.basegp, 1)
  local pr = ep / gp
  local place, total
  if GetNumRaidMembers() > 0 then
    place, total = 1, 0
    for i = 1, GetNumRaidMembers() do
      local n = GetRaidRosterInfo(i)
      if n then
        local h = sepgp:epgpHolder(n)
        local e2, g2 = sepgp:get_ep_v3(h), sepgp:get_gp_v3(h)
        if e2 and g2 then
          total = total + 1
          if n ~= me and e2 / math.max(g2, sepgp.VARS.basegp, 1) > pr then place = place + 1 end
        end
      end
    end
  end
  return { name = me, ep = ep, gp = gp, pr = pr, place = place, total = total }
end

local function lastChange()
  local H = sepgp_historyMod
  if not H then return nil end
  local me = UnitName("player")
  local l = H:store()
  for i = table.getn(l), 1, -1 do
    local e = l[i]
    if e.kind ~= "NOTE" then
      local rows = H:rowsFor(e, me)
      if table.getn(rows) > 0 then
        local f = H:forText(e, true)
        -- good for your PR: more EP, less GP
        local good = (e.kind == "GP") == (rows[1][2] < 0)
        return string.format("%+d %s%s", rows[1][2], e.kind, f ~= "" and (", " .. f) or ""), good, e.t
      end
    end
  end
end

-- my place in the guild (everyone with EP), the best PR there, my PR change
-- this week and tonight's EP / GP
function UI:MyCard(s)
  local me = s.name
  local holder = sepgp:epgpHolder(me) or me
  local place, total, best = 1, 0, s.pr
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, _, _, _, onote = GetGuildRosterInfo(i)
    local ep, gp = sepgp:parseEPGP(onote)
    if name and ep and ep > 0 then
      local pr = ep / math.max(gp or 0, sepgp.VARS.basegp, 1)
      total = total + 1
      if name ~= holder and pr > s.pr then place = place + 1 end
      if pr > best then best = pr end
    end
  end
  s.gplace, s.gtotal, s.best = place, total, best
  local I = sepgp_insights
  if I and I.WeekChange then s.week = I:WeekChange({ [holder] = { s.ep, s.gp } })[holder] end
  -- tonight: what the log gave me since the night began
  s.tep, s.tgp, s.titem = 0, 0, nil
  local H = sepgp_historyMod
  if H and I then
    local key = I:NightKey()
    local l = H:store()
    for i = table.getn(l), 1, -1 do
      local e = l[i]
      if I:NightKey(e.t) ~= key then break end
      if (e.kind == "EP" or e.kind == "GP") and not e.undone and not e.undoOf then
        for _, r in ipairs(H:rowsFor(e, me)) do
          if e.kind == "EP" then s.tep = s.tep + (r[2] or 0) else s.tgp = s.tgp + (r[2] or 0) end
          if e.kind == "GP" and e.item and e.item ~= "" and not s.titem then s.titem = e.item end
        end
      end
    end
  end
  return s
end

local function ordinal(n)
  local m = math.mod(n, 100)
  local suf = "th"
  if m < 11 or m > 13 then
    local d = math.mod(n, 10)
    suf = (d == 1 and "st") or (d == 2 and "nd") or (d == 3 and "rd") or "th"
  end
  return n .. suf
end
UI.ordinal = ordinal

-- a text bar for the tooltip: `n` of 24 blocks lit
local function textBar(frac)
  local n = math.max(0, math.min(24, math.floor(24 * frac + 0.5)))
  -- (a bar is "||" in a game text: one alone starts a code, as |r)
  return "|cffffd100" .. string.rep("||", n) .. "|r|cff3a3a3a" .. string.rep("||", 24 - n) .. "|r"
end

-- The tooltip is a small card: EP, GP and PR side by side, your place in the
-- raid and the guild, the week's change, a PR bar and tonight's EP / GP.
function sepgp:OnTooltipUpdate()
  local T = AceLibrary("Tablet-2.0")
  local s = UI:MyStanding()
  if s then
    UI:MyCard(s)
    local tiles = T:AddCategory("columns", 3, "child_justify", "CENTER", "child_justify2", "CENTER", "child_justify3", "CENTER")
    tiles:AddLine("text", "|cffa8a8a8EP|r", "text2", "|cffa8a8a8GP|r", "text3", "|cffa8a8a8PR|r")
    tiles:AddLine("text", "|cffffffff" .. s.ep .. "|r", "text2", "|cffffffff" .. s.gp .. "|r",
      "text3", string.format("|cffffd100%.2f|r", s.pr))
    local cat = T:AddCategory("columns", 1)
    local where = {}
    if s.place and s.total and s.total > 0 then table.insert(where, ordinal(s.place) .. " in the raid") end
    if s.gtotal and s.gtotal > 0 then table.insert(where, ordinal(s.gplace) .. " in the guild") end
    if table.getn(where) > 0 then cat:AddLine("text", table.concat(where, " · ")) end
    if type(s.week) == "number" then
      if s.week >= 0.005 then cat:AddLine("text", string.format("|cff7bd88f+%.2f PR this week|r", s.week))
      elseif s.week <= -0.005 then cat:AddLine("text", string.format("|cffff8a6a%.2f PR this week|r", s.week))
      else cat:AddLine("text", "|cffa8a8a8PR unchanged this week|r") end
    end
    if s.best and s.best > 0 then cat:AddLine("text", textBar(s.pr / s.best)) end
    if s.tep ~= 0 or s.tgp ~= 0 then
      local t = "|cffa8a8a8Tonight:|r"
      if s.tep ~= 0 then t = t .. string.format(" |cff7bd88f%+d EP|r", s.tep) end
      if s.tgp ~= 0 then t = t .. string.format("%s|cffff8a6a%+d GP|r", s.tep ~= 0 and " · " or " ", s.tgp) end
      if s.titem then t = t .. " " .. s.titem end
      cat:AddLine("text", t)
    end
  else
    local cat = T:AddCategory("columns", 1)
    cat:AddLine("text", "|cffa8a8a8No EP/GP yet|r")
  end
  local cat = T:AddCategory("columns", 1)
  local last, good, t = lastChange()
  if last then
    local new = t and time() - t < 600 and "  |cffffd100new|r" or ""
    cat:AddLine("text", (good and "|cff7bd88f" or "|cffff8a6a") .. "Last: " .. last .. "|r" .. new)
  end
  local need = sepgp_fx and sepgp_fx:Attention() or {}
  if table.getn(need) > 0 then
    cat:AddLine("text", "|cffffd100Needs you:|r " .. table.concat(need, ", "))
  end
  T:SetHint("Click: window · Shift+click: log · Right-click: menu · Drag: move")
end

function sepgp:OnClick(button)
  if IsShiftKeyDown() then UI:Toggle("log") else UI:Toggle() end
end

-- The right-click menu as data (also used by the tests). An entry with
-- `sub` opens a submenu; UI:MenuFlat() lists every entry, submenus included.
function UI:MenuItems()
  local officer = admin()
  local items = {}
  local I = "Interface\\Icons\\"
  local function item(label, fn, icon) return { text = label, func = fn, icon = icon and (I .. icon) } end
  local function add(label, fn, icon) table.insert(items, item(label, fn, icon)) end
  local function sep() table.insert(items, { sep = true }) end
  -- a heading: grouped in the order you use them on raid night
  local function head(label) table.insert(items, { text = label, title = true }) end
  local function sub(label, list, icon) table.insert(items, { text = label, sub = list, icon = icon and (I .. icon) }) end
  local errors = sepgp_diag and sepgp_diag:Count() or 0
  local errorsText = errors > 0 and string.format("Errors (%d)", errors) or "Errors"
  local trades = table.getn(sepgp._pendingTrades or {})
  add("Open window", function() UI:Open() end, "INV_Misc_Book_09")
  sep()
  if officer then
    head("RAID NIGHT")
    add("Start of raid checklist", function() UI:Checklist() end, "INV_Misc_Note_05")
    add("Show bid window", function() sepgp:RequestBidPopup() end, "INV_Misc_Coin_04")
    add("Wanted tonight", function() UI:WantedTonight() end, "INV_Scroll_03")
    table.insert(items, { text = string.format("Pending trades (%d)", trades), count = trades,
      func = function() sepgp:listPendingTrades() end, icon = I .. "INV_Misc_Bag_10" })
    add("Undo my last award", function() sepgp:undoLast() end, "Spell_Holy_BorrowedTime")
    add("Raid addon check", function() UI:RaidCheck() end, "INV_Misc_Spyglass_02")
    add("Consumables check", function() UI:Open("raidprep") end, "INV_Potion_41")
    add("Your night", function() sepgp_mynight:Show() end, "Spell_Nature_TimeStop")
    add("End of raid wrap-up", function() UI:Open("raidnight") end, "INV_Misc_PocketWatch_01")
    sep()
    -- the window's menus, each with its pages
    head("PAGES")
    for _, g in ipairs(GROUPS) do
      if not g.noNav then
        local list = {}
        for _, e in ipairs(g.entries) do
          local key = e.key
          table.insert(list, item(e.label, function() UI:Open(key) end, e.icon))
        end
        sub(g.label, list, g.icon)
      end
    end
    add("Settings", function() UI:Open("prefs") end, "INV_Misc_Wrench_01")
    sep()
    head("HELP")
    sub("Help & tools", {
      item("Tour of the window", function() sepgp_tour:Start() end, "INV_Misc_Map_01"),
      item("Rehearse a bid (no raid)", function() sepgp_rehearsal:Start() end, "INV_Misc_Coin_02"),
      item("Self-check", function() sepgp_diag:SelfCheckCommand() end, "INV_Misc_Gear_01"),
      item("Versions in the guild", function() UI:GuildVersions() end, "INV_Misc_Spyglass_02"),
      item(errorsText, function() UI:Errors() end, "Spell_Shadow_Curse"),
      item("Report a problem", function() sepgp_diag:ReportCommand() end, "INV_Letter_01"),
    }, "INV_Misc_QuestionMark")
  else
    head("YOU")
    add("Standings", function() UI:Open("standings") end, "INV_Misc_Book_09")
    add("My EP/GP history", function() UI:OpenLog(UnitName("player")) end, "INV_Misc_Note_02")
    add("My loot", function() UI:OpenLog(UnitName("player"), "LOOT") end, "INV_Misc_Bag_10")
    add("My night", function() sepgp_mynight:Show() end, "Spell_Nature_TimeStop")
    add("Wishlist", function() UI:Open("wishlist") end, "INV_Scroll_03")
    add("Soft-res", function() UI:Open("softres") end, "Spell_Holy_SealOfMight")
    add("Calendar & sign-ups", function() UI:Open("calendar") end, "INV_Misc_PocketWatch_01")
    add("Guild bank", function() UI:OpenGuild("alts") end, "INV_Misc_Bag_08")
    add("Crafters", function() UI:OpenGuild("crafters") end, "Trade_BlackSmithing")
    add("Attunements", function() UI:OpenGuild("attunes") end, "INV_Misc_Key_01")
    sep()
    head("RAID NIGHT")
    add("Show bid window", function() sepgp:RequestBidPopup() end, "INV_Misc_Coin_04")
    sep()
    head("HELP")
    add("Tour", function() sepgp_tour:Start() end, "INV_Misc_Map_01")
    add("Settings", function() UI:Open("prefs") end, "INV_Misc_Wrench_01")
    if errors > 0 then add(errorsText, function() UI:Errors() end, "Spell_Shadow_Curse") end
    add("Report a problem", function() sepgp_diag:ReportCommand() end, "INV_Letter_01")
  end
  sep()
  table.insert(items, { text = "Hide minimap icon", muted = true, func = function()
    sepgp:Hide()
    say("Minimap icon hidden. Type /bowepgp minimap to show it again.")
  end })
  -- no "Close": FuBarPlugin adds one at the bottom of its menu (ours has none)
  return items
end

-- every entry, submenus included, in order
function UI:MenuFlat()
  local out = {}
  for _, it in ipairs(self:MenuItems()) do
    table.insert(out, it)
    for _, s in ipairs(it.sub or {}) do table.insert(out, s) end
  end
  return out
end

---------------------------------------------------------------------------
-- The minimap right-click menu: our own, not the shared dropdown. A header
-- with the addon's icon, icons on every line, gold headings, submenus that
-- open on the side there is room for (their arrow points that way), a
-- hover stripe and a quick fade/slide in.
---------------------------------------------------------------------------
local MM_ROW, MM_HEAD, MM_W = 22, 20, 214
local ARROW = "Interface\\AddOns\\BoW-EPGP\\Textures\\caret"

local mmCatcher
-- the accent (Settings > Colours): the menu's border, header, headings,
-- the row lit and its stripe, the arrows
local function mmA(a) local c = UI:Accent() return c[1], c[2], c[3], a end
local function mmPaint(m)
  local c = UI:Accent()
  m:SetBackdropBorderColor(0.06 + c[1] * 0.5, 0.06 + c[2] * 0.5, 0.06 + c[3] * 0.5, 1)
  if m.headBg then m.headBg:SetTexture(mmA(0.07)) end
  if m.headLine then m.headLine:SetTexture(mmA(0.45)) end
  for _, r in ipairs(m.rows) do
    r.stripe:SetTexture(mmA(0.9))
    r.line:SetTexture(mmA(0.25))
    r.right:SetTextColor(mmA(1))
    r.arrow:SetVertexColor(mmA(1))
  end
end
local function mmBuild(name, withHeader)
  local m = CreateFrame("Frame", name, UIParent)
  if sepgp_scale then sepgp_scale(m, "ui", true) end
  m:SetFrameStrata("TOOLTIP")
  m:SetClampedToScreen(true)
  -- (the Blizzard look: the game's own menus, black in a thin grey border)
  m.blzMenu = true
  flat(m, 0.05, 0.05, 0.06, 0.97, 0.55, 0.45, 0.14)
  m.accentParts = {}
  m:EnableMouse(true)
  m:Hide()
  m.rows = {}
  if withHeader then
    local h = m:CreateTexture(nil, "BACKGROUND")
    h:SetTexture(mmA(0.07))
    m.headBg = h
    local MI = UI.MenuInset()
    h:SetPoint("TOPLEFT", m, "TOPLEFT", 1 + MI, -1 - MI)
    h:SetPoint("TOPRIGHT", m, "TOPRIGHT", -1 - MI, -1 - MI)
    h:SetHeight(38)
    local line = m:CreateTexture(nil, "ARTWORK")
    line:SetTexture(mmA(0.45))
    m.headLine = line
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, 0)
    line:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT", 0, 0)
    local ic = m:CreateTexture(nil, "ARTWORK")
    ic:SetWidth(28) ic:SetHeight(28)
    ic:SetPoint("TOPLEFT", m, "TOPLEFT", 8 + MI, -6 - MI)
    ic:SetTexture(sepgp.hasIcon or "Interface\\Icons\\INV_Misc_Coin_04")
    m.logo = ic
    local t = text(m, "GameFontNormal", 1, 0.82, 0, "LEFT")
    m.headTitle = t
    t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 8, -1)
    t:SetText("BoW-|cff3fa9ffEPGP|r")
    local sub = text(m, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
    sub:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -2)
    m.sub = sub
    m.top = 40 + UI.MenuInset()
  else
    m.top = 3 + UI.MenuInset()
  end
  return m
end

local function mmRow(m, i)
  local r = m.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, m)
  r.menu = m
  r:SetHeight(MM_ROW)
  r.hl = r:CreateTexture(nil, "BACKGROUND")
  r.hl:SetAllPoints(r)
  r.hl:SetTexture(mmA(0))
  r.stripe = r:CreateTexture(nil, "ARTWORK")
  r.stripe:SetTexture(mmA(0.9))
  r.stripe:SetWidth(2)
  r.stripe:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -2)
  r.stripe:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 2)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetWidth(16) r.icon:SetHeight(16)
  r.icon:SetPoint("LEFT", r, "LEFT", 9, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.label = text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
  r.label:SetPoint("LEFT", r, "LEFT", 32, 0)
  r.right = text(r, "GameFontNormalSmall", 1, 0.82, 0, "RIGHT")
  r.right:SetPoint("RIGHT", r, "RIGHT", -8, 0)
  r.arrow = r:CreateTexture(nil, "ARTWORK")
  r.arrow:SetWidth(12) r.arrow:SetHeight(12)
  r.arrow:SetPoint("RIGHT", r, "RIGHT", -6, 0)
  r.arrow:SetTexture(ARROW)
  r.arrow:SetVertexColor(mmA(1))
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetTexture(mmA(0.25))
  r.line:SetHeight(1)
  r.line:SetPoint("LEFT", r.label, "RIGHT", 6, 0)
  r.line:SetPoint("RIGHT", r, "RIGHT", -8, 0)
  r:SetScript("OnEnter", function()
    local it = this.item
    if not it or it.title then return end
    local mm = this.menu
    if mm.hot and mm.hot ~= this then mm.hot.hl:SetTexture(mmA(0)) mm.hot.stripe:Hide() end
    mm.hot = this
    this.hl:SetTexture(mmA(0.13))
    this.stripe:Show()
    this.label:SetTextColor(1, 1, 1)
    if mm.isRoot then
      if it.sub then UI:MinimapSub(this, it) else UI:MinimapSub(nil) end
    end
  end)
  r:SetScript("OnLeave", function()
    local it = this.item
    if not it or it.title then return end
    -- a submenu's row stays lit while its submenu is open
    if it.sub and UI.mmSub and UI.mmSub:IsShown() and UI.mmSub.from == this then return end
    this.hl:SetTexture(mmA(0))
    this.stripe:Hide()
    if it.muted then this.label:SetTextColor(0.6, 0.6, 0.6) else this.label:SetTextColor(0.93, 0.93, 0.93) end
  end)
  r:SetScript("OnClick", function()
    local it = this.item
    if not it or it.title then return end
    if it.sub then UI:MinimapSub(this, it) return end
    UI:CloseMinimapMenu()
    if it.func then it.func() end
  end)
  m.rows[i] = r
  return r
end

-- lay the lines out; returns the menu's height
local function mmFill(m, items, side)
  local y, n = m.top, 0
  m.hot = nil
  for _, it in ipairs(items) do
    if it.sep then
      y = y + 5
    else
      n = n + 1
      local r = mmRow(m, n)
      r.item = it
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", m, "TOPLEFT", 1 + UI.MenuInset(), -y)
      r:SetPoint("TOPRIGHT", m, "TOPRIGHT", -1 - UI.MenuInset(), -y)
      r.hl:SetTexture(mmA(0))
      r.stripe:Hide()
      r.label:ClearAllPoints()
      if it.title then
        r:SetHeight(MM_HEAD)
        r.label:SetPoint("LEFT", r, "LEFT", 10, -2)
        r.label:SetTextColor(mmA(1))
        r.label:SetText(string.upper(it.text or ""))
        r.icon:Hide() r.arrow:Hide() r.right:SetText("")
        r.line:Show()
        y = y + MM_HEAD
      else
        r:SetHeight(MM_ROW)
        -- the menu by the screen's right edge opens its submenus to the left:
        -- its rows mirrored, the arrows on the left (where they open), the
        -- icons on the right
        local left = side == "LEFT"
        r.icon:ClearAllPoints() r.arrow:ClearAllPoints() r.right:ClearAllPoints()
        if left then
          r.arrow:SetPoint("LEFT", r, "LEFT", 6, 0)
          r.icon:SetPoint("RIGHT", r, "RIGHT", -9, 0)
          r.label:SetPoint("LEFT", r, "LEFT", 22, 0)
          r.right:SetPoint("RIGHT", r.icon, "LEFT", -6, 0)
        else
          r.icon:SetPoint("LEFT", r, "LEFT", 9, 0)
          r.arrow:SetPoint("RIGHT", r, "RIGHT", -6, 0)
          r.label:SetPoint("LEFT", r, "LEFT", 32, 0)
          r.right:SetPoint("RIGHT", r, "RIGHT", -8, 0)
        end
        r.label:SetText(it.text or "")
        if it.muted then r.label:SetTextColor(0.6, 0.6, 0.6) else r.label:SetTextColor(0.93, 0.93, 0.93) end
        r.line:Hide()
        if it.icon then r.icon:SetTexture(it.icon) r.icon:Show() else r.icon:Hide() end
        r.right:SetText(it.count and it.count > 0 and tostring(it.count) or "")
        if it.sub then
          r.arrow:Show()
          -- the arrow points where the submenu opens
          -- (the down caret, turned: left or right)
          if side == "LEFT" then r.arrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) else r.arrow:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1) end
        else
          r.arrow:Hide()
        end
        y = y + MM_ROW
      end
      r:Show()
    end
  end
  for i = n + 1, table.getn(m.rows) do m.rows[i]:Hide() end
  mmPaint(m)
  return y + 4 + UI.MenuInset()
end

local function mmAppear(m, dx)
  m:SetAlpha(0)
  m:Show()
  local p, rel, rp, x0, y0 = m:GetPoint()
  A:Tween(m, "mmIn", 0, 1, A:Dur("windows", 0.12), function(f, v)
    f:SetAlpha(v)
    if p and dx ~= 0 then
      f:ClearAllPoints()
      f:SetPoint(p, rel, rp, (x0 or 0) + dx * (1 - v), y0 or 0)
    end
  end)
end

function UI:CloseMinimapMenu()
  if self.mmSub then self.mmSub:Hide() end
  if self.mmMenu then self.mmMenu:Hide() end
  if mmCatcher then mmCatcher:Hide() end
end

function UI:MinimapMenuOpen()
  return self.mmMenu and self.mmMenu:IsShown() and true or false
end

-- open (row, item) or close (nil) the submenu
function UI:MinimapSub(row, it)
  local s = self.mmSub
  if not row then if s then s:Hide() end return end
  if not s then
    s = mmBuild("BoWEPGPMiniMenuSub", false)
    self.mmSub = s
  end
  if s:IsShown() and s.from == row then return end
  local prev = s.from
  s.from = row
  if prev and prev ~= row and prev.item and not prev.item.title then
    prev.hl:SetTexture(1, 0.82, 0, 0) prev.stripe:Hide()
    prev.label:SetTextColor(0.93, 0.93, 0.93)
  end
  local side = self.mmMenu and self.mmMenu.side or "RIGHT"
  s:SetWidth(MM_W - 24 + 2 * UI.MenuInset())
  s:SetHeight(mmFill(s, it.sub, side))
  s:ClearAllPoints()
  if side == "LEFT" then
    s:SetPoint("TOPRIGHT", row, "TOPLEFT", -3, 3)
  else
    s:SetPoint("TOPLEFT", row, "TOPRIGHT", 3, 3)
  end
  mmAppear(s, side == "LEFT" and 6 or -6)
end

function UI:MinimapMenu(owner)
  if self:MinimapMenuOpen() then self:CloseMinimapMenu() return end
  if not mmCatcher then
    mmCatcher = CreateFrame("Button", "BoWEPGPMiniMenuCatcher", UIParent)
    mmCatcher:SetAllPoints(UIParent)
    mmCatcher:SetFrameStrata("FULLSCREEN")
    mmCatcher:EnableMouse(true)
    mmCatcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mmCatcher:SetScript("OnClick", function() UI:CloseMinimapMenu() end)
    mmCatcher:Hide()
  end
  local m = self.mmMenu
  if not m then
    m = mmBuild("BoWEPGPMiniMenu", true)
    m.isRoot = true
    m:SetScript("OnHide", function()
      if UI.mmSub then UI.mmSub:Hide() end
      if mmCatcher then mmCatcher:Hide() end
    end)
    table.insert(UISpecialFrames, "BoWEPGPMiniMenu")
    self.mmMenu = m
  end
  pcall(function() AceLibrary("Tablet-2.0"):Close() end)
  pcall(function() AceLibrary("Dewdrop-2.0"):Close() end)
  m.sub:SetText(admin() and "Officer menu" or "Raider menu")
  -- the side with room: away from the screen edge the button is on
  local sw = GetScreenWidth() or 1024
  local ox = owner and owner.GetCenter and owner:GetCenter()
  local onRight = ox and ox > sw / 2
  m.side = onRight and "LEFT" or "RIGHT"
  m:SetWidth(MM_W + 2 * UI.MenuInset())
  m:SetHeight(mmFill(m, self:MenuItems(), m.side))
  m:ClearAllPoints()
  if owner then
    if onRight then
      m:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT", 4, 4)
    else
      m:SetPoint("TOPLEFT", owner, "BOTTOMRIGHT", -4, 4)
    end
  else
    m:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
  mmCatcher:Show()
  mmAppear(m, 0)
  return m
end

-- right-click on the minimap / FuBar icon: ours instead of the shared dropdown
function sepgp:OpenMenu(frame)
  UI:MinimapMenu(frame or (self.GetFrame and self:GetFrame()))
end

function sepgp:OnMenuRequest(level, value)
  local list = UI:MenuItems()
  if level and level > 1 then
    local found
    for _, it in ipairs(list) do if it.sub and it.text == value then found = it.sub end end
    if not found then return end
    list = found
  end
  for _, it in ipairs(list) do
    if it.sep then
      D:AddLine()
    elseif it.title then
      D:AddLine("text", it.text, "isTitle", true, "textR", 1, "textG", 0.82, "textB", 0)
    elseif it.sub then
      D:AddLine("text", it.text, "hasArrow", true, "value", it.text)
    else
      local fn = it.func
      local muted = it.text == "Hide minimap icon"
      D:AddLine("text", it.text, "func", function() D:Close() fn() end,
        "textR", muted and 0.66 or 1, "textG", muted and 0.66 or 1, "textB", muted and 0.66 or 1)
    end
  end
end

function UI:ToggleMinimap()
  if (sepgp.minimapFrame and sepgp.minimapFrame:IsShown()) or (sepgp.frame and sepgp.frame:IsShown()) then
    sepgp:Hide()
    say("Minimap icon hidden. Type /bowepgp minimap to show it again.")
  else
    sepgp:Show()
  end
end
