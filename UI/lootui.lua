-- lootui.lua
-- The Loot page, Raid Night and the Wishlist.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local function admin() return sepgp._isAdmin() end
local W, button, card, dropdown, itemString, list = shared.W, shared.button, shared.card, shared.dropdown, shared.itemString, shared.list
local text, uname = shared.text, shared.uname

---------------------------------------------------------------------------
-- Loot
---------------------------------------------------------------------------
StaticPopupDialogs["SEPGP_UI_CLEAR_LOOT"] = {
  text = "Clear the loot list? (EP/GP and the EP/GP log are not changed.)",
  button1 = YES or "Yes",
  button2 = NO or "No",
  OnAccept = function()
    sepgp_looted = {}
    sepgp:defaultPrint("Loot info cleared")
    UI:Refresh("loot")
  end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}

-- the bid a loot entry went for: a short tag in the bid's colour
local LOOT_BIDS = {
  { "MS", "msgp", "ff5a5a" }, { "FLEX", "flexgp", "ffaa33" }, { "OS", "osgp", "44cc66" },
  { "TM", "tmgp", "33dddd" }, { "D/E", "bankde", "b48cff" },
}
local function lootBid(action)
  local v = sepgp.VARS
  for _, b in ipairs(LOOT_BIDS) do
    if action == v[b[2]] then return b[1], b[3] end
  end
  return nil
end
-- "Dec/05 21:14:09" -> "Dec/05", "21:14"
local function lootWhen(t)
  local _, _, day, hm = string.find(t or "", "^(%a+/%d+)%s+(%d+:%d+)")
  return day or (t or "?"), hm or ""
end
-- "Dec/05" -> "Thu Dec 05" (this year, or last year for a date still ahead)
local MONTHS = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }
local function lootDayLabel(day)
  local _, _, mon, d = string.find(day or "", "^(%a+)/(%d+)$")
  local m = mon and MONTHS[mon]
  if not m then return day end
  local okT, label = pcall(function()
    local now = time()
    local y = tonumber(date("%Y", now))
    local t = time({ year = y, month = m, day = tonumber(d), hour = 12 })
    if t > now + 86400 then t = time({ year = y - 1, month = m, day = tonumber(d), hour = 12 }) end
    return date("%a %b %d", t)
  end)
  return okT and label or day
end

function UI.builders.loot(p)
  local K = UI.kit
  -- the head: Loot, the totals; Find (player or item). The bar: which bids;
  -- Pending Trades and Clear in "..."
  local head = K.head(p, "INV_Misc_Bag_10", "Loot")
  local find = K.find(head, 150, function() p:Refresh() end)
  p.find, p.head = find, head
  local bar = K.bar(p)
  p.bidFilter = nil
  local bids = dropdown(bar, 130, function()
    local out = { { text = "All Bids", value = false, checked = not p.bidFilter } }
    for _, b in ipairs(LOOT_BIDS) do
      table.insert(out, { text = "|cff" .. b[3] .. b[1] .. "|r Only", value = b[1], checked = p.bidFilter == b[1] })
    end
    table.insert(out, { text = "Not Handed Out", value = "none", checked = p.bidFilter == "none" })
    return out
  end, function(v) p.bidFilter = v or nil p:Refresh() end)
  bids.squeeze = true
  p.bids = bids
  local hint = K.lbl(bar, "")
  hint.SetText = nil
  hint:SetText("Shift+click: link in chat · Ctrl+click: try on")
  hint.gap = 16
  bar:Set({ K.lbl(bar, "Show"), bids, hint })
  local trades = { label = "Pending Trades" }
  function trades:SetLabel(t) self.label = t end
  bar:Actions(function()
    return { { text = trades.label, func = function() sepgp:listPendingTrades() end },
      { text = "Clear the List", danger = true, func = function()
        sepgp_looted = {}
        sepgp:defaultPrint("Loot info cleared")
        UI:Refresh("loot")
      end } }
  end)
  p.trades, p.bar = trades, bar
  local sumText = { SetText = function(self, t) self.t = t head:Set(nil, t) end, GetText = function(self) return self.t end }
  p.sumText = sumText

  local L = list(p, {
    { title = "", width = 16 }, { title = "Item", width = 262 },
    { title = "Winner", width = 140 }, { title = "Bid", width = 70 },
    { title = "GP", width = 50, justify = "RIGHT" }, { title = "Time", width = 60, justify = "RIGHT" },
  }, 18, function(row)
    -- the item's icon, in a thin frame of its quality colour
    local ib = row:CreateTexture(nil, "ARTWORK")
    ib:SetPoint("LEFT", row, "LEFT", 5, 0)
    ib:SetTexture(1, 1, 1, 1)
    row.iconBorder = ib
    local ic = row:CreateTexture(nil, "OVERLAY")
    ic:SetPoint("CENTER", ib, "CENTER", 0, 0)
    if ic.SetTexCoord then ic:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    row.icon = ic
  end)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, UI.Blizz() and -86 or -78)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  p.list = L
  L.renderRow = function(row, item)
    local s = (row.GetHeight and row:GetHeight()) or 18
    local k = math.max(12, math.min(22, s - 3))
    row.iconBorder:SetWidth(k) row.iconBorder:SetHeight(k)
    row.icon:SetWidth(k - 2) row.icon:SetHeight(k - 2)
    -- a night's heading runs across the row (it has the other cells empty)
    row.cells[2]:SetWidth(item.header and 600 or 262)
    if item.header or not item.icon then
      row.icon:Hide() row.iconBorder:Hide()
    else
      row.icon:SetTexture(item.icon)
      local q = item.qc or { 0.4, 0.4, 0.4 }
      row.iconBorder:SetVertexColor(q[1], q[2], q[3], 0.9)
      row.icon:Show() row.iconBorder:Show()
    end
  end
  L.onEnter = function(row, item)
    if item.header then return end
    local s = itemString(item.link)
    if s then
      GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
      GameTooltip:SetHyperlink(s)
      if item.when then GameTooltip:AddLine(item.when, 0.66, 0.66, 0.66) end
      GameTooltip:Show()
    end
  end
  L.onClick = function(row, item)
    if item.header or not item.link then return end
    if IsShiftKeyDown() and ChatFrameEditBox and ChatFrameEditBox:IsVisible() then
      ChatFrameEditBox:Insert(item.link)
    elseif IsControlKeyDown() and DressUpItemLink then
      DressUpItemLink(item.link)
    end
  end
  local empty = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66, "CENTER")
  empty:SetPoint("TOP", L, "TOP", 0, -60)
  empty:SetWidth(420)
  p.empty = empty

  function p:Refresh()
    local li = sepgp.loot_index
    local v = sepgp.VARS
    local q = string.lower(self.find:GetText() or "")
    local rows, days, order = {}, {}, {}
    local total = { items = 0, gp = 0 }
    local counts = {}
    for _, d in ipairs(sepgp_loot:BuildLootTable()) do
      local action = d[li.action]
      local tag, hex = lootBid(action)
      local link, who = d[li.item] or "", d[li.player] or ""
      local match = q == "" or string.find(string.lower(who), q, 1, true)
        or string.find(string.lower(link), q, 1, true)
      local bidOk = not self.bidFilter or (self.bidFilter == "none" and not tag) or self.bidFilter == tag
      if match and bidOk then
        local gp = 0
        if action == v.msgp or action == v.flexgp then gp = d[li.price] or 0
        elseif action == v.osgp then gp = d[li.off_price] or 0 end
        local day, hm = lootWhen(d[li.time])
        if not days[day] then days[day] = { items = 0, gp = 0 } table.insert(order, day) end
        local zone = li.zone and d[li.zone]
        if zone and not days[day].zone then days[day].zone = zone end
        days[day].items = days[day].items + 1
        days[day].gp = days[day].gp + gp
        total.items = total.items + 1
        total.gp = total.gp + gp
        counts[tag or "none"] = (counts[tag or "none"] or 0) + 1
        local _, _, quality, _, _, _, _, _, tex = GetItemInfo(itemString(link) or "")
        local qc
        if quality and GetItemQualityColor then
          local r, g, b = GetItemQualityColor(quality)
          if r then qc = { r, g, b } end
        end
        local winner = d[li.player_c] or who
        local _, _, name = string.find(link, "|h%[(.-)%]|h")
        for _, t in ipairs(sepgp._pendingTrades or {}) do
          if t.to == who and (t.link == link or (name and t.item and string.find(t.item, name, 1, true))) then
            winner = winner .. " |cffffaa33(to trade)|r" break
          end
        end
        table.insert(rows, { day = day, link = link, icon = tex, qc = qc, when = d[li.time],
          cells = { "", link, winner,
            tag and ("|cff" .. hex .. tag .. "|r") or "|cffff6a6anot given|r",
            gp > 0 and ("|cffffd100" .. gp .. "|r") or "|cff8080800|r",
            "|cffa8a8a8" .. hm .. "|r" } })
      end
    end
    -- grouped by day, newest first (as BuildLootTable sorts them)
    local data, lastDay = {}, nil
    for _, r in ipairs(rows) do
      if r.day ~= lastDay then
        lastDay = r.day
        local dd = days[r.day]
        local c = UI:Accent()
        table.insert(data, { header = true, bg = { c[1], c[2], c[3], 0.10 },
          cells = { "", string.format("|cffffd100%s|r  |cffa8a8a8%s%d item%s · %d GP|r", lootDayLabel(r.day),
            dd.zone and (dd.zone .. " · ") or "", dd.items, dd.items == 1 and "" or "s", dd.gp), "", "", "", "" } })
      end
      table.insert(data, r)
    end
    self.list:SetData(data)
    -- totals line
    local parts = { string.format("|cffffffff%d|r |cffa8a8a8item%s|r   |cffffd100%d|r |cffa8a8a8GP|r",
      total.items, total.items == 1 and "" or "s", total.gp) }
    for _, b in ipairs(LOOT_BIDS) do
      if counts[b[1]] then table.insert(parts, string.format("|cff%s%s|r %d", b[3], b[1], counts[b[1]])) end
    end
    if counts.none then table.insert(parts, string.format("|cffff6a6anot given|r %d", counts.none)) end
    self.sumText:SetText(table.concat(parts, "   "))
    local n = table.getn(sepgp._pendingTrades or {})
    trades:SetLabel(n > 0 and string.format("Pending Trades (|cffffaa33%d|r)", n) or "Pending Trades (0)")
    bids:SetLabel(({ MS = "MS Only", FLEX = "FLEX Only", OS = "OS Only", TM = "TM Only", ["D/E"] = "D/E Only", none = "Not Handed Out" })[self.bidFilter or ""] or "All Bids")
    bar:Place()
    if table.getn(sepgp_looted or {}) == 0 then
      self.empty:SetText("No loot yet. Items you hand out as master looter show up here, by night.")
      self.empty:Show()
    elseif table.getn(rows) == 0 then
      self.empty:SetText("Nothing matches. Clear Find, or pick All bids.")
      self.empty:Show()
    else
      self.empty:Hide()
    end
  end
end

---------------------------------------------------------------------------
-- Raid night: a summary of one night from the EP/GP log, ready to copy
---------------------------------------------------------------------------
function UI.builders.raidnight(p)
  local I = sepgp_insights
  local K = UI.kit
  -- the head: Raid Night, Before (Raid Prep) / After; Thank the Raid
  local head = K.pairHead(p, "Spell_Nature_TimeStop", "Raid Night", { { "raidprep", "Before" }, { "raidnight", "After" } }, "raidnight")
  head:Set(nil, "How the night went; Text: the same to copy to Discord")
  local thank = K.primary(head, "Thank the Raid", function(this) UI:ThankRaid() this:Flash() end)
  thank:SetPoint("TOPRIGHT", head, "TOPRIGHT", 0, 2)
  head.rightmost = thank
  head:Fit()
  local bar = K.bar(p)
  local nl = K.lbl(bar, "Night")
  p.night = nil
  local pick = dropdown(bar, 170, function()
    local out = {}
    for _, n in ipairs(I:Nights(20)) do
      table.insert(out, { text = n.label, value = n.key, checked = p.night == n.key })
    end
    if table.getn(out) == 0 then table.insert(out, { text = "No raid nights in the log yet", value = false }) end
    table.insert(out, 1, { text = "Loot report (8 weeks)", value = "loot8", checked = p.night == "loot8" })
    table.insert(out, 1, { text = "Loot report (4 weeks)", value = "loot4", checked = p.night == "loot4" })
    table.insert(out, 1, { text = "Attendance report", value = "attendance", checked = p.night == "attendance" })
    return out
  end, function(v) if v then p.night = v p:Refresh() end end)
  pick.squeeze = true
  local sel = button(bar, "Select All", function()
    p.box:SetFocus()
    p.box:HighlightText()
  end)
  sel.gap = 10
  local hint = K.lbl(bar, "Ctrl+C")
  hint.SetText = nil
  hint:SetText("then Ctrl+C")
  -- the night as cards, or as the text for Discord
  p.mode = UI:State().nightMode or "cards"
  local modeSeg = K.seg(bar, { { "cards", "Overview" }, { "text", "Text" } }, function(key)
    p.mode = key UI:State().nightMode = key p:Refresh()
  end, 22)
  modeSeg.kitStatic = true
  modeSeg.gap = 10
  p.modeSeg = modeSeg
  bar:Set({ nl, pick, modeSeg, sel, hint })
  bar:Actions(function()
    return { { text = "Checklist", func = function() UI:Checklist() end },
      { text = "Wanted Tonight", func = function() UI:WantedTonight() end },
      { text = "Addon Check", func = function() UI:RaidCheck() end } }
  end)
  p.bar = bar
  local check = { click = function() UI:RaidCheck() end }
  local wanted = { click = function() UI:WantedTonight() end }
  local list = { click = function() UI:Checklist() end }
  p.raidCheck, p.wanted, p.thank, p.checklist = check, wanted, thank, list

  local bg = card(p)
  bg:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -78)
  bg:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local sf = CreateFrame("ScrollFrame", uname("Scroll"), bg)
  sf:SetPoint("TOPLEFT", bg, "TOPLEFT", 10, -10)
  sf:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -10, 10)
  local box = CreateFrame("EditBox", uname("Summary"), sf)
  box:SetMultiLine(true)
  box:SetAutoFocus(false)
  box:SetFontObject(GameFontHighlightSmall)
  box:SetWidth(W - 28 - 24)
  box:SetHeight(300)
  box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  -- read only: typing puts the summary back
  box:SetScript("OnTextChanged", function()
    if p.text and this:GetText() ~= p.text then this:SetText(p.text) end
  end)
  sf:SetScrollChild(box)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function()
    local max = math.max(0, box:GetHeight() - this:GetHeight())
    UI.ScrollTo(this, math.max(0, math.min(max, this:GetVerticalScroll() - (arg1 or 0) * 30)))
  end)
  bg:EnableMouse(true)
  bg:SetScript("OnMouseUp", function() box:SetFocus() end)
  p.box, p.pick, p.textCard = box, pick, bg
  if sepgp_nightui then sepgp_nightui:Build(p) end

  function p:Refresh()
    if not self.night then
      local n = I:Nights(1)[1]
      self.night = n and n.key or I:NightKey(time())
    end
    local label = self.night
    for _, n in ipairs(I:Nights(20)) do if n.key == self.night then label = n.label end end
    local lines
    if self.night == "attendance" then
      label = "Attendance report"
      lines = sepgp_toolsMod:AttendanceLines(3)
    elseif self.night == "loot4" or self.night == "loot8" then
      local wk = self.night == "loot4" and 4 or 8
      label = string.format("Loot report (%d weeks)", wk)
      lines = sepgp_toolsMod:LootReport(wk)
    else
      -- the latest night is the wrap-up: also how the standings moved
      local latest = I:Nights(1)[1]
      lines = (latest and latest.key == self.night) and I:WrapUp(self.night) or I:Summary(self.night)
    end
    pick:SetLabel(label)
    self.text = table.concat(lines, "\n")
    self.box:SetText(self.text)
    self.box:SetHeight(math.max(300, table.getn(lines) * 14 + 20))
    -- a night: as cards (or its text); the reports are text only
    local report = self.night == "attendance" or self.night == "loot4" or self.night == "loot8"
    local cards = not report and self.mode ~= "text" and self.overview ~= nil
    K.vis(modeSeg, not report)
    -- (instantly: a click on it slides it by itself)
    modeSeg:Set(self.mode == "text" and "text" or "cards", true)
    K.vis(sel, not cards) K.vis(hint, not cards)
    K.vis(self.textCard, not cards)
    if self.overview then
      K.vis(self.overview, cards)
      if cards then sepgp_nightui:Paint(self, self.night) end
    end
    bar:Place()
  end
end

---------------------------------------------------------------------------
-- Wishlist: items you want; the bid window and the master looter see it
---------------------------------------------------------------------------
function UI.builders.wishlist(p)
  local WL = sepgp_wishMod
  local cw = (W - 28 - 14) / 2
  local function itemTip(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    GameTooltip:Show()
  end

  -- the head: Wishlist, how it works; the item search is its Find
  local head = UI.kit.head(p, "INV_Scroll_03", "Wishlist")
  local find = UI.kit.find(head, 180, function() p:Refresh() end, "Find Item")
  local a = card(p, "Items")
  a:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  a:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
  a:SetWidth(cw)
  local found = list(a, { { title = "Item", width = cw - 120 }, { title = "GP", width = 50, justify = "RIGHT" } }, 14)
  found:SetPoint("TOPLEFT", a, "TOPLEFT", 8, -32)
  found:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT", -8, 8)
  found.onClick = function(row, item, mouse)
    if mouse == "RightButton" and admin() then UI:ItemDialog(item.id) return end
    WL:Add(item.id) p:Refresh()
  end
  found.onEnter = itemTip

  local b = card(p, "My Wishlist")
  b:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0)
  b:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
  b:SetWidth(cw)
  local mine = list(b, { { title = "Item", width = cw - 120 }, { title = "GP", width = 50, justify = "RIGHT" } }, 16)
  mine:SetPoint("TOPLEFT", b, "TOPLEFT", 8, -32)
  mine:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -8, 8)
  mine.onClick = function(row, item, mouse)
    if mouse == "RightButton" and admin() then UI:ItemDialog(item.id) return end
    WL:Remove(item.id) p:Refresh()
  end
  mine.onEnter = itemTip

  local note = { SetText = function(_, t) head:Set(nil, t) end }
  p.find, p.found, p.mine, p.head = find, found, mine, head

  local function cells(it, on)
    local IT = sepgp_itemInfo
    local prio = IT and IT:Note(it.id)
    local own = IT and IT:Price(it.id)
    return { (on and "|cff7bd88f" or "|cffc08cff") .. it.name .. "|r" .. (prio and (" |cffffd100(" .. prio .. ")|r") or ""),
      it.gp and ((own and "|cffffd100" or "") .. tostring(it.gp) .. (own and "|r" or "")) or "-" }
  end
  function p:Refresh()
    note:SetText(admin() and "Click to add or remove · right-click: the item's GP and note for the guild (gold: set by officers)"
      or "Click to add or remove · the master looter sees it when the item is up for bids")
    local data = {}
    for _, it in ipairs(sepgp_prices:Search(self.find:GetText() or "", 60)) do
      local on = WL:Has(it.id)
      table.insert(data, { id = it.id, cells = cells(it, on), alpha = on and 0.6 or 1 })
    end
    self.found:SetData(data)
    local my = {}
    for _, it in ipairs(WL:Items()) do table.insert(my, { id = it.id, cells = cells(it, true) }) end
    self.mine:SetData(my)
  end
end
