-- guildbankui.lua
-- The Guild bank tab: what the bank alts hold (and asking for it), Turtle
-- WoW's guild vault, requests, the bank's for-sale and wanted boards, and
-- the vault's templates with Restock. Logic in guildbank.lua.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local K = UI.kit
local text, button, dropdown, list, editbox, checkbox = K.text, K.button, K.dropdown, K.list, K.editbox, K.checkbox
local W = K.W

local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end

local function line(parent, font, width, r, g, b, justify)
  local fs = text(parent, font or "GameFontHighlightSmall", r, g, b, justify or "LEFT")
  fs:SetWidth(width)
  fs:SetHeight(14)
  fs.sepgpTruncates = true
  return fs
end

local function label(parent, s)
  local l = text(parent, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  l:SetText(s)
  return l
end

local VIEWS = {
  { key = "alts", label = "Bank alts" },
  { key = "vault", label = "Vault" },
  { key = "requests", label = "Requests" },
  { key = "boards", label = "Boards" },
  { key = "templates", label = "Templates", officer = true },
}

local STATUS_COLOR = { pending = "ffd100", approved = "40ff40", denied = "ff6a6a", done = "a8a8a8" }

local function when(t)
  if not t or t == 0 then return "never" end
  return K.ago(t)
end

-- id and suffix of an item link or name typed in a box
local function itemOf(s)
  local id, suffix = sepgp_gbank.parseLink(s)
  if id then return id, suffix end
  local n = tonumber(s or "")
  if n then return n, 0 end
end

function UI.builders.gbank(p)
  local GB = sepgp_gbank
  local st = UI:State()
  p.view = st.gbankView or "alts"

  -- views
  local tabs = {}
  local x = 0
  for _, v in ipairs(VIEWS) do
    local key = v.key
    local b = button(p, v.label, function() p.view = key st.gbankView = key p.sel = nil p:Refresh() end)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", x, 0)
    b.view = v
    tabs[key] = b
    x = x + b:GetWidth() + 4
  end
  local find = editbox(p, 140, function() p:Refresh() end)
  find:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  local findL = label(p, "Find")
  findL:SetPoint("RIGHT", find, "LEFT", -6, 0)

  -- the list, one for every view (columns set per view)
  local lists = {}
  local function mk(key, cols, top, bottom)
    local L = list(p, cols, 15)
    L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, top or -58)
    L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, bottom or 56)
    for _, row in ipairs(L.rows) do for _, c in ipairs(row.cells) do c.sepgpTruncates = true end end
    L.onEnter = function(row, item)
      if not item.id then return end
      GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
      GameTooltip:SetHyperlink("item:" .. item.id .. ":0:" .. (item.suffix or 0) .. ":0")
      if item.tip then for _, t in ipairs(item.tip) do GameTooltip:AddLine(t, 0.8, 0.8, 0.8) end end
      GameTooltip:Show()
    end
    L.onClick = function(row, item)
      p.sel = item.key
      p:Refresh()
    end
    L:Hide()
    lists[key] = L
    return L
  end
  mk("alts", { { title = "Item", width = 260 }, { title = "Count", width = 60, justify = "RIGHT" }, { title = "On", width = 380 } })
  mk("vault", { { title = "Item", width = 320 }, { title = "Count", width = 70, justify = "RIGHT" } })
  mk("requests", { { title = "When", width = 80 }, { title = "Who", width = 100 }, { title = "Item", width = 220 },
    { title = "Qty", width = 36, justify = "RIGHT" }, { title = "From", width = 100 }, { title = "Status", width = 110 } })
  mk("boards", { { title = "Board", width = 70 }, { title = "Item", width = 250 }, { title = "Qty", width = 40, justify = "RIGHT" },
    { title = "Price / reward", width = 110, justify = "RIGHT" }, { title = "Posted by", width = 110 }, { title = "When", width = 80 } })
  mk("templates", { { title = "Slot", width = 40, justify = "RIGHT" }, { title = "Item", width = 300 },
    { title = "Want", width = 50, justify = "RIGHT" }, { title = "Have", width = 50, justify = "RIGHT" }, { title = "", width = 180 } }, -58, 84)

  -- second line: per view
  local info = line(p, "GameFontHighlightSmall", W - 28, 0.75, 0.75, 0.75)
  info:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -32)

  -- the bottom: per view
  local bottom = {}
  local function at(key, f) bottom[key] = bottom[key] or {} table.insert(bottom[key], f) return f end
  local function row1(f, anchor, dx) if anchor then f:SetPoint("LEFT", anchor, "RIGHT", dx or 6, 0) else f:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 26) end end
  local function row2(f, anchor, dx) if anchor then f:SetPoint("LEFT", anchor, "RIGHT", dx or 6, 0) else f:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0) end end

  -- bank alts: ask for the chosen item
  p.alt = nil
  local altDrop = at("alts", dropdown(p, 170, function()
    local out = { { text = "All bank alts", value = "", checked = p.alt == nil } }
    for _, a in ipairs(GB:Alts()) do table.insert(out, { text = a.name, value = a.name, checked = p.alt == a.name }) end
    return out
  end, function(v) p.alt = (v ~= "") and v or nil p.sel = nil p:Refresh() end))
  row1(altDrop)
  local selL = at("alts", line(p, "GameFontHighlightSmall", 300))
  row1(selL, altDrop, 10)
  local qtyL = at("alts", label(p, "Qty"))
  row2(qtyL)
  local qty = at("alts", editbox(p, 40))
  row2(qty, qtyL)
  local noteL = at("alts", label(p, "Note"))
  row2(noteL, qty, 10)
  local note = at("alts", editbox(p, 200))
  row2(note, noteL)
  local ask = at("alts", button(p, "Ask for it", function()
    local e = p.selItem
    if not e then say("Click an item first.") return end
    local from = p.alt
    if not from then
      -- the alt with the most of it
      local best = 0
      for name, n in pairs(e.alts) do if n > best then best, from = n, name end end
    end
    GB:Request(e.id, e.suffix, qty:GetText(), from, note:GetText())
    qty:SetText("") note:SetText("")
    p:Refresh()
  end))
  row2(ask, note, 8)
  local isBank = at("alts", checkbox(p, "This character is a bank alt", function(_, v) GB:SetBankAlt(v) p:Refresh() end))
  isBank:SetPoint("LEFT", ask, "RIGHT", 16, 0)
  local sendNow = at("alts", button(p, "Send now", function() GB:Scan(true) p:Refresh() end))
  sendNow:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 26)
  local forget = at("alts", button(p, "Forget this alt", function()
    if p.alt then local okF, why = GB:Forget(p.alt) if not okF then say(why) end p.alt = nil end
    p:Refresh()
  end, true))
  forget:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)

  -- requests: officers answer
  local approve = at("requests", button(p, "Approve", function() if p.sel then GB:Answer(p.sel, "approved") end p:Refresh() end))
  row2(approve)
  local deny = at("requests", button(p, "Deny", function() if p.sel then GB:Answer(p.sel, "denied") end p:Refresh() end, true))
  row2(deny, approve)
  local done = at("requests", button(p, "Given", function() if p.sel then GB:Answer(p.sel, "done") end p:Refresh() end))
  row2(done, deny)
  local reqHint = at("requests", line(p, "GameFontDisableSmall", 420, 0.66, 0.66, 0.66))
  row2(reqHint, done, 12)

  -- boards: officers post; anyone whispers the poster
  local itemL = at("boards", label(p, "Item"))
  row1(itemL)
  local boardItem = at("boards", K.linkBox(p, 220))
  row1(boardItem, itemL)
  local bqL = at("boards", label(p, "Qty"))
  row1(bqL, boardItem, 10)
  local bq = at("boards", editbox(p, 40))
  row1(bq, bqL)
  local bpL = at("boards", label(p, "Price (g)"))
  row1(bpL, bq, 10)
  local bp = at("boards", editbox(p, 50))
  row1(bp, bpL)
  local function post(kind)
    local id, suffix = itemOf(boardItem:GetText())
    local okP, why = GB:Post(kind, id, suffix, bq:GetText(), (tonumber(bp:GetText() or "") or 0) * 10000)
    if okP then boardItem:SetText("") bq:SetText("") bp:SetText("") else say(why) end
    p:Refresh()
  end
  local sell = at("boards", button(p, "For sale", function() post("sell") end))
  row1(sell, bp, 8)
  local want = at("boards", button(p, "Wanted", function() post("want") end))
  row1(want, sell, 4)
  local whisper = at("boards", button(p, "Whisper", function()
    local e = p.sel and GB:DB().board[p.sel]
    if e and ChatFrame_OpenChat then
      local id, suffix = sepgp_gbank.unkey(e.item)
      ChatFrame_OpenChat("/w " .. e.by .. " About " .. GB.nameOf(id, suffix) .. " on the guild bank board: ", DEFAULT_CHAT_FRAME)
    end
  end))
  row2(whisper)
  local takeDown = at("boards", button(p, "Take down", function()
    if p.sel then local okT, why = GB:TakeDown(p.sel) if not okT and why then say(why) end p.sel = nil end
    p:Refresh()
  end, true))
  row2(takeDown, whisper)
  local boardHint = at("boards", line(p, "GameFontDisableSmall", 440, 0.66, 0.66, 0.66))
  row2(boardHint, takeDown, 12)

  -- templates (officers): the vault tab, its slots, Restock
  p.tab = 1
  local tabDrop = at("templates", dropdown(p, 160, function()
    local out = {}
    local vt = GB:VaultTabs()
    if table.getn(vt) == 0 then for t = 1, 5 do table.insert(vt, { tab = t, name = "Tab " .. t }) end end
    for _, t in ipairs(vt) do table.insert(out, { text = t.tab .. ". " .. t.name, value = t.tab, checked = p.tab == t.tab }) end
    return out
  end, function(v) p.tab = v p.sel = nil p:Refresh() end))
  tabDrop:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 54)
  local active = at("templates", checkbox(p, "Restock this tab", function(_, v) GB:SetActive(p.tab, v) p:Refresh() end))
  active:SetPoint("LEFT", tabDrop, "RIGHT", 8, 0)
  local copy = at("templates", button(p, "Copy the vault's layout", function()
    local n, why = GB:CopyLayout(p.tab)
    if n then say(n .. " slots copied to the template.") else say(why) end
    p:Refresh()
  end))
  copy:SetPoint("LEFT", active.labelText, "RIGHT", 14, 0)
  local tItemL = at("templates", label(p, "Item"))
  row1(tItemL)
  local tItem = at("templates", K.linkBox(p, 220))
  row1(tItem, tItemL)
  local tSlotL = at("templates", label(p, "Slot"))
  row1(tSlotL, tItem, 10)
  local tSlot = at("templates", editbox(p, 40))
  row1(tSlot, tSlotL)
  local tCountL = at("templates", label(p, "Count"))
  row1(tCountL, tSlot, 10)
  local tCount = at("templates", editbox(p, 46))
  row1(tCount, tCountL)
  local setSlot = at("templates", button(p, "Set", function()
    local id = itemOf(tItem:GetText())
    if not id then say("Shift+click an item into the box.") return end
    local slot = tonumber(tSlot:GetText() or "") or GB:FreeSlot(p.tab)
    local okS, why = GB:SetSlot(p.tab, slot, id, tCount:GetText())
    if not okS then say(why) else tItem:SetText("") tSlot:SetText("") tCount:SetText("") end
    p:Refresh()
  end))
  row1(setSlot, tCount, 8)
  local clearSlot = at("templates", button(p, "Remove", function()
    local slot = tonumber(p.sel or "")
    if slot then GB:SetSlot(p.tab, slot, nil) p.sel = nil end
    p:Refresh()
  end, true))
  row1(clearSlot, setSlot, 4)
  local restock = at("templates", button(p, "Restock", function()
    if GB.restock then GB:StopRestock("stopped.") else
      local okR, why = GB:Restock()
      if not okR then say(why) end
    end
    p:Refresh()
  end))
  restock:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 26)
  local tHint = at("templates", line(p, "GameFontDisableSmall", W - 28, 0.66, 0.66, 0.66))
  row2(tHint)

  p.tabs, p.find, p.lists, p.info = tabs, find, lists, info
  p.altDrop, p.selL, p.qty, p.note, p.ask, p.isBank, p.sendNow, p.forget = altDrop, selL, qty, note, ask, isBank, sendNow, forget
  p.approve, p.deny, p.given = approve, deny, done
  p.boardItem, p.bq, p.bp, p.sell, p.want, p.whisper, p.takeDown = boardItem, bq, bp, sell, want, whisper, takeDown
  p.tabDrop, p.active, p.copy, p.tItem, p.tSlot, p.tCount, p.setSlot, p.clearSlot, p.restock =
    tabDrop, active, copy, tItem, tSlot, tCount, setSlot, clearSlot, restock

  local selBg = function() local a = UI:Accent() return { a[1], a[2], a[3], 0.16 } end

  function p:Refresh()
    local officer = admin()
    if p.view == "templates" and not officer then p.view = "alts" end
    for key, b in pairs(tabs) do
      if b.view.officer and not officer then b:Hide() else b:Show() end
      K.paintViewTab(b, key == p.view)
    end
    for key, L in pairs(lists) do if key == p.view then L:Show() else L:Hide() end end
    for key, fs in pairs(bottom) do for _, f in ipairs(fs) do if key == p.view then f:Show() else f:Hide() end end end
    local q = find:GetText() or ""
    local L = lists[p.view]
    local rows = {}

    if p.view == "alts" then
      local alts = GB:Alts()
      local parts = {}
      for _, a in ipairs(alts) do
        if not p.alt or p.alt == a.name then
          table.insert(parts, string.format("%s: %d items, %s, %s%s", a.name, a.count, GB.money(a.gold), when(a.at),
            a.relayedBy and (" (passed on by " .. a.relayedBy .. ")") or ""))
        end
      end
      info:SetText(table.getn(alts) == 0 and
        "No bank alt has sent its bags yet. On the bank alt: tick \"This character is a bank alt\", then open its bank."
        or table.concat(parts, "  ·  "))
      p.selItem = nil
      for _, e in ipairs(GB:Stock(q, p.alt)) do
        local on = {}
        for name, n in pairs(e.alts) do table.insert(on, name .. " " .. n) end
        table.sort(on)
        local r = { key = e.key, id = e.id, suffix = e.suffix,
          cells = { (GB.linkOf(e.id, e.suffix)), tostring(e.count), table.concat(on, ", ") } }
        if p.sel == e.key then r.bg = selBg() p.selItem = e end
        table.insert(rows, r)
      end
      selL:SetText(p.selItem and ("Ask for: " .. GB.linkOf(p.selItem.id, p.selItem.suffix)) or "|cff808080Click an item to ask for it|r")
      altDrop:SetLabel(p.alt or "All bank alts")
      ask:SetEnabledState(p.selItem ~= nil)
      isBank:SetChecked(GB:IsBankAlt())
      if GB:IsBankAlt() then sendNow:Show() else sendNow:Hide() end
      if officer and p.alt then forget:Show() else forget:Hide() end

    elseif p.view == "vault" then
      local stock, v = GB:VaultStock(q)
      if v then
        info:SetText(string.format("Turtle WoW's guild bank, read by %s %s. Open it at a banker to bring this up to date.", v.by or "?", when(v.at)))
      elseif GB.HasVault() then
        info:SetText("Open the guild bank at a banker once: its contents show here, and an officer's copy goes to the guild.")
      else
        info:SetText("No guild bank seen yet. (Turtle WoW's guild bank: an officer opens it once and everyone sees it here.)")
      end
      for _, e in ipairs(stock) do
        table.insert(rows, { key = e.key, id = e.id, suffix = e.suffix, cells = { (GB.linkOf(e.id, e.suffix)), tostring(e.count) } })
      end

    elseif p.view == "requests" then
      local all = GB:Requests()
      local pending = 0
      for _, r in ipairs(all) do
        local id, suffix = sepgp_gbank.unkey(r.item)
        if r.status == "pending" then pending = pending + 1 end
        if q == "" or string.find(string.lower(GB.nameOf(id, suffix) .. " " .. (r.by or "")), string.lower(q), 1, true) then
          local row = { key = r.id, id = id, suffix = suffix,
            tip = (r.note and r.note ~= "") and { "Note: " .. r.note } or nil,
            cells = { date("%b %d %H:%M", r.at or 0), r.by or "?", (GB.linkOf(id, suffix)), tostring(r.qty or 1), r.alt or "?",
              "|cff" .. (STATUS_COLOR[r.status] or "ffffff") .. r.status .. "|r" .. (r.by2 and (" · " .. r.by2) or "") } }
          if p.sel == r.id then row.bg = selBg() end
          table.insert(rows, row)
        end
      end
      info:SetText(pending > 0 and (pending .. " waiting for an officer.") or "No requests waiting. Ask for items on Bank alts.")
      local sel = p.sel and GB:DB().requests[p.sel]
      for _, b in ipairs({ approve, deny, done }) do
        if officer then b:Show() b:SetEnabledState(sel ~= nil) else b:Hide() end
      end
      reqHint:SetText(officer and "Click a request, then answer. The raider is whispered." or "Officers answer requests; you get a whisper.")

    elseif p.view == "boards" then
      info:SetText("What the guild bank sells, and what it wants (with a reward). Click one and Whisper the officer who posted it.")
      for _, kind in ipairs({ "sell", "want" }) do
        for _, e in ipairs(GB:Board(kind)) do
          local id, suffix = sepgp_gbank.unkey(e.item)
          if q == "" or string.find(string.lower(GB.nameOf(id, suffix)), string.lower(q), 1, true) then
            local row = { key = e.id, id = id, suffix = suffix,
              cells = { kind == "sell" and "|cff40ff40For sale|r" or "|cffffd100Wanted|r", (GB.linkOf(id, suffix)),
                tostring(e.qty), GB.money(e.price), e.by or "?", when(e.at) } }
            if p.sel == e.id then row.bg = selBg() end
            table.insert(rows, row)
          end
        end
      end
      local sel = p.sel and GB:DB().board[p.sel]
      for _, f in ipairs({ boardItem, bq, bp, sell, want }) do if officer then f:Show() else f:Hide() end end
      for _, f in ipairs({ itemL, bqL, bpL }) do if officer then f:Show() else f:Hide() end end
      whisper:SetEnabledState(sel ~= nil and sel.by ~= UnitName("player"))
      if sel and sel.by == UnitName("player") then takeDown:Show() else takeDown:Hide() end
      boardHint:SetText(officer and "Shift+click an item into the box, then For sale or Wanted." or "")

    elseif p.view == "templates" then
      local vt = GB:VaultTabs()
      local tabName = "Tab " .. p.tab
      for _, t in ipairs(vt) do if t.tab == p.tab then tabName = t.name end end
      tabDrop:SetLabel(p.tab .. ". " .. tabName)
      active:SetChecked(GB:IsActive(p.tab))
      local open = GB:VaultOpen()
      local short = 0
      for _, s in ipairs(GB:Shortfall()) do short = short + 1 end
      info:SetText(open and string.format("The guild bank is open. %d slot(s) below their template in the tabs to restock.", short)
        or "Open the guild bank at a banker to restock. Templates are kept per guild.")
      for _, r in ipairs(GB:TemplateRows(p.tab)) do
        local have
        if open then
          local it = GuildBank.items[p.tab] and GuildBank.items[p.tab][r.slot]
          if type(it) == "table" and tonumber(it.itemID) == r.id then have = tonumber(it.count) or 1
          elseif type(it) == "table" and it.itemID then have = -1
          else have = 0 end
        end
        local state = ""
        if have == -1 then state = "|cffff6a6aholds another item|r"
        elseif have and have < r.count then state = "|cffffd100short " .. (r.count - have) .. "|r"
        elseif have then state = "|cff40ff40full|r" end
        local row = { key = tostring(r.slot), id = r.id,
          cells = { tostring(r.slot), (GB.linkOf(r.id)), tostring(r.count), have and (have >= 0 and tostring(have) or "?") or "-", state } }
        if p.sel == tostring(r.slot) then row.bg = selBg() end
        table.insert(rows, row)
      end
      restock:SetLabel(GB.restock and "Stop" or "Restock")
      restock:SetEnabledState(open or GB.restock ~= nil)
      copy:SetEnabledState(open)
      clearSlot:SetEnabledState(p.sel ~= nil)
      tHint:SetText("Shift+click an item into the box; Slot empty = the next free one. Restock fills the ticked tabs from your bags (and your bank, when open).")
    end
    L:SetData(rows)
  end
end

-- GLOBALS: sepgp, sepgp_ui, sepgp_gbank, GuildBank, ChatFrame_OpenChat, DEFAULT_CHAT_FRAME
