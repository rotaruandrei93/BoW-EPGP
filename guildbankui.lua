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

-- the side menu: icons are the game's own (Interface\\Icons)
local VIEWS = {
  { key = "alts", label = "Bank alts", title = "Bank alts", icon = "INV_Misc_Bag_08" },
  { key = "vault", label = "Vault", title = "The guild vault", icon = "INV_Misc_Coin_02" },
  { key = "requests", label = "Requests", title = "Requests", icon = "INV_Letter_01" },
  { key = "boards", label = "Boards", title = "For sale and wanted", icon = "INV_Misc_Note_01" },
  { key = "templates", label = "Templates", title = "Vault templates", icon = "INV_Misc_Gear_01", officer = true },
  { key = "crafters", label = "Crafters", title = "Crafters", icon = "Trade_BlackSmithing" },
  { key = "attunes", label = "Attunements", title = "Attunements", icon = "INV_Misc_Key_01" },
}
local ICONS = "Interface\\Icons\\"
local UNKNOWN = ICONS .. "INV_Misc_QuestionMark"
local PROF_ICON = {
  Alchemy = "Trade_Alchemy", Blacksmithing = "Trade_BlackSmithing", Enchanting = "Trade_Engraving",
  Engineering = "Trade_Engineering", Leatherworking = "INV_Misc_ArmorKit_17", Tailoring = "Trade_Tailoring",
  Cooking = "INV_Misc_Food_15", ["First Aid"] = "Spell_Holy_SealOfSacrifice", Mining = "Trade_Mining",
  Jewelcrafting = "INV_Misc_Gem_01", Survival = "Trade_Survival", Fishing = "Trade_Fishing",
}
local function profIcon(prof) return PROF_ICON[prof] and (ICONS .. PROF_ICON[prof]) or UNKNOWN end
-- an item's icon, if the client knows the item
local function itemIcon(id)
  if not id then return UNKNOWN end
  local _, _, _, _, _, _, _, _, tex = GetItemInfo(id)
  return tex or UNKNOWN
end
local WHITE = "Interface\\Buttons\\WHITE8X8"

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
  local A = sepgp_anim
  local st = UI:State()
  p.view = st.gbankView or "alts"
  local SIDE = 150
  local PX = SIDE + 14
  local CW = W - 28 - PX   -- the content's width

  -- the content, right of the side menu
  local c = CreateFrame("Frame", nil, p)
  c:SetPoint("TOPLEFT", p, "TOPLEFT", PX, 0)
  c:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  p.content = c

  -- the side menu: icon, name, a count on the right; the chosen one gets
  -- the accent and a stripe that grows in, its icon pops
  local tabs = {}
  local function choose(key)
    if p.view ~= key and A then
      A:Tween(c, "fade", 0.25, 1, A:Dur("fade", 0.22), function(o, v) o:SetAlpha(v) end)
      local b = tabs[key]
      if b then
        A:Tween(b.icon, "pop", 28, 20, A:Dur("fade", 0.25), function(o, v) o:SetWidth(v) o:SetHeight(v) end)
        A:Tween(b.stripe, "grow", 2, 24, A:Dur("fade", 0.2), function(o, v) o:SetHeight(v) end)
      end
    end
    p.view = key st.gbankView = key p.sel = nil p:Refresh()
  end
  local y = 0
  for _, v in ipairs(VIEWS) do
    local key = v.key
    local b = button(p, v.label, function() choose(key) end)
    b:SetWidth(SIDE) b:SetHeight(30)
    b:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -y)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", b, "LEFT", 36, 0)
    local frame = b:CreateTexture(nil, "BORDER")
    frame:SetTexture(0, 0, 0, 0.8)
    frame:SetWidth(22) frame:SetHeight(22)
    frame:SetPoint("LEFT", b, "LEFT", 8, 0)
    local ic = b:CreateTexture(nil, "ARTWORK")
    ic:SetTexture(ICONS .. v.icon)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ic:SetWidth(20) ic:SetHeight(20)
    ic:SetPoint("CENTER", frame, "CENTER", 0, 0)
    b.icon = ic
    local stripe = b:CreateTexture(nil, "OVERLAY")
    stripe:SetTexture(WHITE)
    stripe:SetWidth(3) stripe:SetHeight(24)
    stripe:SetPoint("LEFT", b, "LEFT", 1, 0)
    b.stripe = stripe
    local badge = text(b, "GameFontHighlightSmall", 0.6, 0.6, 0.6, "RIGHT")
    badge:SetPoint("RIGHT", b, "RIGHT", -8, 0)
    b.badge = badge
    b.view = v
    tabs[key] = b
    y = y + 34
  end
  -- under the menu: the bank's gold and what waits for an officer
  local sum = K.card(p)
  sum:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -y - 6)
  sum:SetWidth(SIDE) sum:SetHeight(58)
  local coin = sum:CreateTexture(nil, "ARTWORK")
  coin:SetTexture(ICONS .. "INV_Misc_Coin_01")
  coin:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  coin:SetWidth(26) coin:SetHeight(26)
  coin:SetPoint("TOPLEFT", sum, "TOPLEFT", 8, -8)
  local goldL = text(sum, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  goldL:SetPoint("TOPLEFT", coin, "TOPRIGHT", 8, 0)
  goldL:SetText("Bank alts' gold")
  local gold = line(sum, "GameFontHighlightSmall", SIDE - 50, 1, 0.82, 0)
  gold:SetPoint("TOPLEFT", goldL, "BOTTOMLEFT", 0, -2)
  local waiting = line(sum, "GameFontDisableSmall", SIDE - 16, 0.66, 0.66, 0.66)
  waiting:SetPoint("BOTTOMLEFT", sum, "BOTTOMLEFT", 8, 7)
  p.gold, p.waiting = gold, waiting

  -- the view's header: its icon, its title, a line about it; Find on the right
  local hframe = CreateFrame("Frame", nil, c)
  hframe:SetWidth(34) hframe:SetHeight(34)
  hframe:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
  K.flat(hframe, 0, 0, 0, 0.8, 0.42, 0.35, 0.12)
  local hicon = hframe:CreateTexture(nil, "ARTWORK")
  hicon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  hicon:SetPoint("TOPLEFT", hframe, "TOPLEFT", 2, -2)
  hicon:SetPoint("BOTTOMRIGHT", hframe, "BOTTOMRIGHT", -2, 2)
  local title = text(c, "GameFontNormalLarge", 1, 0.82, 0, "LEFT")
  title:SetPoint("TOPLEFT", hframe, "TOPRIGHT", 10, -1)
  local find = editbox(c, 130, function() p:Refresh() end)
  find:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, 0)
  local findL = label(c, "Find")
  findL:SetPoint("RIGHT", find, "LEFT", -6, 0)
  p.title, p.headIcon = title, hicon

  -- item icons in front of the rows
  local function decorate(row)
    local ic = row:CreateTexture(nil, "ARTWORK")
    ic:SetWidth(16) ic:SetHeight(16)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    ic:SetPoint("LEFT", row, "LEFT", 6, 0)
    row.icon = ic
  end
  local function renderRow(row, item)
    if not row.icon then return end
    if item.icon then row.icon:SetTexture(item.icon) row.icon:Show() else row.icon:Hide() end
  end

  -- the list, one for every view (columns set per view)
  local lists = {}
  local function mk(key, cols, top, bottom)
    if cols.indent == nil then cols.indent = 22 end
    local L = list(c, cols, 15, cols.indent > 0 and decorate or nil)
    L:SetPoint("TOPLEFT", c, "TOPLEFT", 0, top or -44)
    L:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, bottom or 62)
      for _, row in ipairs(L.rows) do for _, cell in ipairs(row.cells) do cell.sepgpTruncates = true end end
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
    L.renderRow = renderRow
    L:Hide()
    lists[key] = L
    return L
  end
  -- widths fit the content (CW = 588): indent + columns + gaps + scrollbar
  mk("alts", { { title = "Item", width = 230 }, { title = "Count", width = 50, justify = "RIGHT" }, { title = "On", width = 240 } })
  mk("vault", { { title = "Item", width = 320 }, { title = "Count", width = 70, justify = "RIGHT" } })
  mk("requests", { { title = "When", width = 74 }, { title = "Who", width = 80 }, { title = "Item", width = 170 },
    { title = "Qty", width = 28, justify = "RIGHT" }, { title = "From", width = 74 }, { title = "Status", width = 76 } })
  mk("boards", { { title = "Board", width = 56 }, { title = "Item", width = 180 }, { title = "Qty", width = 30, justify = "RIGHT" },
    { title = "Price", width = 74, justify = "RIGHT" }, { title = "Posted by", width = 80 }, { title = "When", width = 70 } })
  mk("crafters", { { title = "Makes", width = 220 }, { title = "Profession", width = 90 }, { title = "Known by", width = 216 } })
  local acols = { { title = "Name", width = 100 }, indent = 0 }
  for _, rd in ipairs(sepgp_attune.RAIDS) do table.insert(acols, { title = rd.short, width = 48, justify = "CENTER" }) end
  table.insert(acols, { title = "Seen", width = 66 })
  mk("attunes", acols)
  mk("templates", { { title = "Slot", width = 30, justify = "RIGHT" }, { title = "Item", width = 220 },
    { title = "Want", width = 40, justify = "RIGHT" }, { title = "Have", width = 40, justify = "RIGHT" }, { title = "", width = 150 } }, -44, 92)

  -- the header's second line: per view
  local info = line(c, "GameFontHighlightSmall", CW - 44, 0.75, 0.75, 0.75)
  info:SetPoint("TOPLEFT", hframe, "TOPRIGHT", 10, -21)

  -- the bottom: per view
  local bottom = {}
  local function at(key, f) bottom[key] = bottom[key] or {} table.insert(bottom[key], f) return f end
  local function row1(f, anchor, dx) if anchor then f:SetPoint("LEFT", anchor, "RIGHT", dx or 6, 0) else f:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 32) end end
  local function row2(f, anchor, dx) if anchor then f:SetPoint("LEFT", anchor, "RIGHT", dx or 6, 0) else f:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 0) end end

  -- bank alts: ask for the chosen item
  p.alt = nil
  local altDrop = at("alts", dropdown(c, 150, function()
    local out = { { text = "All bank alts", value = "", checked = p.alt == nil } }
    for _, a in ipairs(GB:Alts()) do table.insert(out, { text = a.name, value = a.name, checked = p.alt == a.name }) end
    return out
  end, function(v) p.alt = (v ~= "") and v or nil p.sel = nil p:Refresh() end))
  row1(altDrop)
  local selL = at("alts", line(c, "GameFontHighlightSmall", 220))
  row1(selL, altDrop, 10)
  local qtyL = at("alts", label(c, "Qty"))
  row2(qtyL)
  local qty = at("alts", editbox(c, 40))
  row2(qty, qtyL)
  local noteL = at("alts", label(c, "Note"))
  row2(noteL, qty, 10)
  local note = at("alts", editbox(c, 150))
  row2(note, noteL)
  local ask = at("alts", button(c, "Ask for it", function()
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
  local isBank = at("alts", checkbox(c, "This is a bank alt", function(_, v) GB:SetBankAlt(v) p:Refresh() end))
  isBank:SetPoint("LEFT", selL, "RIGHT", 8, 0)
  local sendNow = at("alts", button(c, "Send now", function() GB:Scan(true) p:Refresh() end))
  local forget = at("alts", button(c, "Forget this alt", function()
    if p.alt then local okF, why = GB:Forget(p.alt) if not okF then say(why) end p.alt = nil end
    p:Refresh()
  end, true))
  forget:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)

  -- requests: officers answer
  local approve = at("requests", button(c, "Approve", function() if p.sel then GB:Answer(p.sel, "approved") end p:Refresh() end))
  row2(approve)
  local deny = at("requests", button(c, "Deny", function() if p.sel then GB:Answer(p.sel, "denied") end p:Refresh() end, true))
  row2(deny, approve)
  local done = at("requests", button(c, "Given", function() if p.sel then GB:Answer(p.sel, "done") end p:Refresh() end))
  row2(done, deny)
  local reqHint = at("requests", line(c, "GameFontDisableSmall", 330, 0.66, 0.66, 0.66))
  row2(reqHint, done, 12)

  -- boards: officers post; anyone whispers the poster
  local itemL = at("boards", label(c, "Item"))
  row1(itemL)
  local boardItem = at("boards", K.linkBox(c, 180))
  row1(boardItem, itemL)
  local bqL = at("boards", label(c, "Qty"))
  row1(bqL, boardItem, 10)
  local bq = at("boards", editbox(c, 36))
  row1(bq, bqL)
  local bpL = at("boards", label(c, "Price (g)"))
  row1(bpL, bq, 10)
  local bp = at("boards", editbox(c, 46))
  row1(bp, bpL)
  local function post(kind)
    local id, suffix = itemOf(boardItem:GetText())
    local okP, why = GB:Post(kind, id, suffix, bq:GetText(), (tonumber(bp:GetText() or "") or 0) * 10000)
    if okP then boardItem:SetText("") bq:SetText("") bp:SetText("") else say(why) end
    p:Refresh()
  end
  local sell = at("boards", button(c, "For sale", function() post("sell") end))
  row1(sell, bp, 8)
  local want = at("boards", button(c, "Wanted", function() post("want") end))
  row1(want, sell, 4)
  local whisper = at("boards", button(c, "Whisper", function()
    local e = p.sel and GB:DB().board[p.sel]
    if e and ChatFrame_OpenChat then
      local id, suffix = sepgp_gbank.unkey(e.item)
      ChatFrame_OpenChat("/w " .. e.by .. " About " .. GB.nameOf(id, suffix) .. " on the guild bank board: ", DEFAULT_CHAT_FRAME)
    end
  end))
  row2(whisper)
  local takeDown = at("boards", button(c, "Take down", function()
    if p.sel then local okT, why = GB:TakeDown(p.sel) if not okT and why then say(why) end p.sel = nil end
    p:Refresh()
  end, true))
  row2(takeDown, whisper)
  local boardHint = at("boards", line(c, "GameFontDisableSmall", 330, 0.66, 0.66, 0.66))
  row2(boardHint, takeDown, 12)

  -- templates (officers): the vault tab, its slots, Restock
  p.tab = 1
  local tabDrop = at("templates", dropdown(c, 160, function()
    local out = {}
    local vt = GB:VaultTabs()
    if table.getn(vt) == 0 then for t = 1, 5 do table.insert(vt, { tab = t, name = "Tab " .. t }) end end
    for _, t in ipairs(vt) do table.insert(out, { text = t.tab .. ". " .. t.name, value = t.tab, checked = p.tab == t.tab }) end
    return out
  end, function(v) p.tab = v p.sel = nil p:Refresh() end))
  tabDrop:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 0, 64)
  local active = at("templates", checkbox(c, "Restock this tab", function(_, v) GB:SetActive(p.tab, v) p:Refresh() end))
  active:SetPoint("LEFT", tabDrop, "RIGHT", 8, 0)
  local copy = at("templates", button(c, "Copy the vault's layout", function()
    local n, why = GB:CopyLayout(p.tab)
    if n then say(n .. " slots copied to the template.") else say(why) end
    p:Refresh()
  end))
  copy:SetPoint("LEFT", active.labelText, "RIGHT", 14, 0)
  local tItemL = at("templates", label(c, "Item"))
  row1(tItemL)
  local tItem = at("templates", K.linkBox(c, 170))
  row1(tItem, tItemL)
  local tSlotL = at("templates", label(c, "Slot"))
  row1(tSlotL, tItem, 10)
  local tSlot = at("templates", editbox(c, 36))
  row1(tSlot, tSlotL)
  local tCountL = at("templates", label(c, "Count"))
  row1(tCountL, tSlot, 10)
  local tCount = at("templates", editbox(c, 40))
  row1(tCount, tCountL)
  local setSlot = at("templates", button(c, "Set", function()
    local id = itemOf(tItem:GetText())
    if not id then say("Shift+click an item into the box.") return end
    local slot = tonumber(tSlot:GetText() or "") or GB:FreeSlot(p.tab)
    local okS, why = GB:SetSlot(p.tab, slot, id, tCount:GetText())
    if not okS then say(why) else tItem:SetText("") tSlot:SetText("") tCount:SetText("") end
    p:Refresh()
  end))
  row1(setSlot, tCount, 8)
  local clearSlot = at("templates", button(c, "Remove", function()
    local slot = tonumber(p.sel or "")
    if slot then GB:SetSlot(p.tab, slot, nil) p.sel = nil end
    p:Refresh()
  end, true))
  row1(clearSlot, setSlot, 4)
  local restock = at("templates", button(c, "Restock", function()
    if GB.restock then GB:StopRestock("stopped.") else
      local okR, why = GB:Restock()
      if not okR then say(why) end
    end
    p:Refresh()
  end))
  restock:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 32)
  local tHint = at("templates", line(c, "GameFontDisableSmall", CW, 0.66, 0.66, 0.66))
  row2(tHint)

  -- crafters: the profession, whisper a crafter, officers tidy up
  local CR, AT = sepgp_crafters, sepgp_attune
  p.prof = nil
  local profDrop = at("crafters", dropdown(c, 150, function()
    local out = { { text = "All professions", value = "", checked = p.prof == nil } }
    for _, pr in ipairs(CR:Professions()) do table.insert(out, { text = pr, value = pr, checked = p.prof == pr }) end
    return out
  end, function(v) p.prof = (v ~= "") and v or nil p.sel = nil p:Refresh() end))
  row1(profDrop)
  local craftSel = at("crafters", line(c, "GameFontHighlightSmall", 410))
  row1(craftSel, profDrop, 10)
  local askCraft = at("crafters", button(c, "Whisper a crafter", function()
    local e = p.selCraft
    if not (e and ChatFrame_OpenChat) then return end
    local who = e.who[1]
    -- someone online, if any
    local online = {}
    for i = 1, GetNumGuildMembers(true) do
      local n, _, _, _, _, _, _, _, on = GetGuildRosterInfo(i)
      if n and on then online[n] = true end
    end
    for _, w in ipairs(e.who) do if online[w] then who = w break end end
    ChatFrame_OpenChat("/w " .. who .. " Could you make " .. (CR:Link(e.key) or e.name) .. " for me? ", DEFAULT_CHAT_FRAME)
  end))
  row2(askCraft)
  local shareMine = at("crafters", button(c, "Send my recipes", function() CR:Share(UnitName("player")) say("Your recipes went to the guild.") end))
  row2(shareMine, askCraft, 6)
  local purge = at("crafters", button(c, "Purge who left", function()
    local n, why = CR:Purge()
    say(n and (n .. " characters no longer in the guild removed.") or why)
    p:Refresh()
  end, true))
  purge:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
  local forgetC = at("crafters", button(c, "Forget a player", function()
    local e = p.selCraft
    local who = e and e.who[1]
    if who then local okF, why = CR:Forget(who) say(okF and (who .. "'s recipes removed.") or why) end
    p:Refresh()
  end, true))
  forgetC:SetPoint("RIGHT", purge, "LEFT", -6, 0)

  -- attunements: who, raid, post who's missing; officers set them
  p.who, p.aRaid = "guild", "mc"
  local whoDrop = at("attunes", dropdown(c, 110, function()
    return { { text = "Guild", value = "guild", checked = p.who == "guild" },
      { text = "Online", value = "online", checked = p.who == "online" },
      { text = "In the raid", value = "raid", checked = p.who == "raid" } }
  end, function(v) p.who = v p:Refresh() end))
  row1(whoDrop)
  local raidDrop = at("attunes", dropdown(c, 160, function()
    local out = {}
    for _, rd in ipairs(AT.RAIDS) do table.insert(out, { text = rd.label, value = rd.key, checked = p.aRaid == rd.key }) end
    return out
  end, function(v) p.aRaid = v p:Refresh() end))
  row1(raidDrop, whoDrop, 6)
  local postMissing = at("attunes", button(c, "Post who's missing", function()
    AT:PostMissing(p.aRaid, p.attNames or {})
  end))
  row1(postMissing, raidDrop, 6)
  local refreshAt = at("attunes", button(c, "Ask everyone", function()
    local okA, why = AT:RequestAll()
    if not okA then say(why) end
  end))
  refreshAt:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 32)
  local setAtt = at("attunes", button(c, "Mark attuned", function()
    local n = p.selName
    if not n then say("Click a player first.") return end
    local okS, why = AT:Set(n, p.aRaid, true)
    if not okS then say(why) end
    p:Refresh()
  end))
  row2(setAtt)
  local unsetAtt = at("attunes", button(c, "Mark not attuned", function()
    local n = p.selName
    if not n then say("Click a player first.") return end
    local okS, why = AT:Set(n, p.aRaid, false)
    if not okS then say(why) end
    p:Refresh()
  end, true))
  row2(unsetAtt, setAtt, 6)
  local attHint = at("attunes", line(c, "GameFontDisableSmall", 300, 0.66, 0.66, 0.66))
  row2(attHint, unsetAtt, 12)
  p.profDrop, p.askCraft, p.shareMine, p.purge, p.forgetC = profDrop, askCraft, shareMine, purge, forgetC
  p.whoDrop, p.raidDrop, p.postMissing, p.refreshAt, p.setAtt, p.unsetAtt = whoDrop, raidDrop, postMissing, refreshAt, setAtt, unsetAtt

  p.tabs, p.find, p.lists, p.info = tabs, find, lists, info
  -- the menu painted: the chosen one, the officers-only one, the counts
  local function paintMenu(officer)
    local t = UI:Accent()
    for key, b in pairs(tabs) do
      if b.view.officer and not officer then b:Hide() else b:Show() end
      local on = key == p.view
      K.paintViewTab(b, on)
      b.stripe:SetVertexColor(t[1], t[2], t[3], 1)
      if on then b.stripe:Show() b.icon:SetVertexColor(1, 1, 1) else b.stripe:Hide() b.icon:SetVertexColor(0.6, 0.6, 0.6) end
    end
    -- officers-only Templates hidden: close the gap
    local yy = 0
    for _, v in ipairs(VIEWS) do
      local b = tabs[v.key]
      if b:IsShown() then b:ClearAllPoints() b:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -yy) yy = yy + 34 end
    end
    sum:ClearAllPoints()
    sum:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -yy - 6)
    local alts, total = GB:Alts(), 0
    for _, a in ipairs(alts) do total = total + (a.gold or 0) end
    gold:SetText(table.getn(alts) > 0 and GB.money(total) or "|cff808080none yet|r")
    local pending, posts = 0, 0
    for _, rq in ipairs(GB:Requests()) do if rq.status == "pending" then pending = pending + 1 end end
    for _ in pairs(GB:DB().board) do posts = posts + 1 end
    local chars = 0
    for _ in pairs(sepgp_crafters:DB().chars) do chars = chars + 1 end
    tabs.alts.badge:SetText(table.getn(alts) > 0 and tostring(table.getn(alts)) or "")
    tabs.requests.badge:SetText(pending > 0 and ("|cffffd100" .. pending .. "|r") or "")
    tabs.boards.badge:SetText(posts > 0 and tostring(posts) or "")
    tabs.crafters.badge:SetText(chars > 0 and tostring(chars) or "")
    tabs.vault.badge:SetText(GB:DB().vault and GB:DB().vault.at and "|cff40ff40•|r" or "")
    waiting:SetText(pending > 0 and ("|cffffd100" .. pending .. "|r request(s) waiting") or "No requests waiting")
    for _, v in ipairs(VIEWS) do
      if v.key == p.view then title:SetText(v.title) hicon:SetTexture(ICONS .. v.icon) end
    end
  end
  p.altDrop, p.selL, p.qty, p.note, p.ask, p.isBank, p.sendNow, p.forget = altDrop, selL, qty, note, ask, isBank, sendNow, forget
  p.approve, p.deny, p.given = approve, deny, done
  p.boardItem, p.bq, p.bp, p.sell, p.want, p.whisper, p.takeDown = boardItem, bq, bp, sell, want, whisper, takeDown
  p.tabDrop, p.active, p.copy, p.tItem, p.tSlot, p.tCount, p.setSlot, p.clearSlot, p.restock =
    tabDrop, active, copy, tItem, tSlot, tCount, setSlot, clearSlot, restock

  local selBg = function() local a = UI:Accent() return { a[1], a[2], a[3], 0.16 } end

  function p:Refresh()
    local officer = admin()
    if p.view == "templates" and not officer then p.view = "alts" end
    paintMenu(officer)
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
        local r = { key = e.key, id = e.id, suffix = e.suffix, icon = itemIcon(e.id),
          cells = { (GB.linkOf(e.id, e.suffix)), tostring(e.count), table.concat(on, ", ") } }
        if p.sel == e.key then r.bg = selBg() p.selItem = e end
        table.insert(rows, r)
      end
      selL:SetText(p.selItem and ("Ask for: " .. GB.linkOf(p.selItem.id, p.selItem.suffix)) or "|cff808080Click an item to ask for it|r")
      altDrop:SetLabel(p.alt or "All bank alts")
      ask:SetEnabledState(p.selItem ~= nil)
      isBank:SetChecked(GB:IsBankAlt())
      if officer and p.alt then forget:Show() else forget:Hide() end
      if GB:IsBankAlt() then sendNow:Show() else sendNow:Hide() end
      sendNow:ClearAllPoints()
      if forget:IsShown() then sendNow:SetPoint("RIGHT", forget, "LEFT", -6, 0)
      else sendNow:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0) end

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
        table.insert(rows, { key = e.key, id = e.id, suffix = e.suffix, icon = itemIcon(e.id), cells = { (GB.linkOf(e.id, e.suffix)), tostring(e.count) } })
      end

    elseif p.view == "requests" then
      local all = GB:Requests()
      local pending = 0
      for _, r in ipairs(all) do
        local id, suffix = sepgp_gbank.unkey(r.item)
        if r.status == "pending" then pending = pending + 1 end
        if q == "" or string.find(string.lower(GB.nameOf(id, suffix) .. " " .. (r.by or "")), string.lower(q), 1, true) then
          local row = { key = r.id, id = id, suffix = suffix, icon = itemIcon(id),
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
            local row = { key = e.id, id = id, suffix = suffix, icon = itemIcon(id),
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
        local row = { key = tostring(r.slot), id = r.id, icon = itemIcon(r.id),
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
    if p.view == "crafters" then
      local all = CR:All(q, p.prof)
      local chars = 0
      for _ in pairs(CR:DB().chars) do chars = chars + 1 end
      info:SetText(table.getn(all) .. " recipes from " .. chars .. " characters. Open a profession window to add yours; \"?prof item\" in guild chat asks.")
      p.selCraft = nil
      for _, e in ipairs(all) do
        local who = e.who
        local isItem = string.sub(e.key, 1, 1) == "i"
        local row = { key = e.key, id = tonumber(string.sub(e.key, 3)),
          icon = isItem and itemIcon(tonumber(string.sub(e.key, 3))) or profIcon(e.prof),
          cells = { (CR:Link(e.key) or ("|cff71d5ff" .. e.name .. "|r")), e.prof, table.concat(who, ", ") } }
        if string.sub(e.key, 1, 1) ~= "i" then row.id = nil end
        if p.sel == e.key then row.bg = selBg() p.selCraft = e end
        table.insert(rows, row)
      end
      profDrop:SetLabel(p.prof or "All professions")
      craftSel:SetText(p.selCraft and ((CR:Link(p.selCraft.key) or p.selCraft.name) .. ": " .. table.concat(p.selCraft.who, ", ")) or "|cff808080Click a recipe|r")
      askCraft:SetEnabledState(p.selCraft ~= nil)
      if officer then purge:Show() forgetC:Show() forgetC:SetEnabledState(p.selCraft ~= nil) else purge:Hide() forgetC:Hide() end
    
    elseif p.view == "attunes" then
      local names = {}
      p.classOf = p.classOf or {}
      if p.who == "raid" then
        for i = 1, GetNumRaidMembers() do local n = GetRaidRosterInfo(i) if n then table.insert(names, n) end end
      else
        for i = 1, GetNumGuildMembers(true) do
          local n, _, _, _, class, _, _, _, online = GetGuildRosterInfo(i)
          if n and (p.who == "guild" or online) then table.insert(names, n) end
          if n then p.classOf[n] = class end
        end
      end
      table.sort(names)
      p.attNames = {}
      local have, missing = 0, 0
      for _, n in ipairs(names) do
        if q == "" or string.find(string.lower(n), string.lower(q), 1, true) then
          table.insert(p.attNames, n)
          local d, t = AT:Of(n)
          local cells = { p.classOf[n] and K.classText(n, p.classOf[n]) or n }
          for _, rd in ipairs(AT.RAIDS) do
            if not d or d[rd.key] == nil then table.insert(cells, "|cff808080?|r")
            elseif d[rd.key] then table.insert(cells, "|cff40ff40Yes|r")
            else table.insert(cells, "|cffff6a6aNo|r") end
          end
          table.insert(cells, n == UnitName("player") and "you" or (t and K.ago(t) or "no data"))
          if d then have = have + 1 if not d[p.aRaid] then missing = missing + 1 end end
          local row = { key = n, cells = cells, alpha = d and 1 or 0.6 }
          if p.sel == n then row.bg = selBg() p.selName = n end
          table.insert(rows, row)
        end
      end
      if not p.sel then p.selName = nil end
      local rd = AT:Raid(p.aRaid)
      info:SetText(string.format("%d of %d with BoW-EPGP (or Attunely) data. %d of them not attuned to %s.",
        have, table.getn(p.attNames), missing, rd.label))
      whoDrop:SetLabel(p.who == "raid" and "In the raid" or (p.who == "online" and "Online" or "Guild"))
      raidDrop:SetLabel(rd.label)
      if officer then setAtt:Show() unsetAtt:Show() else setAtt:Hide() unsetAtt:Hide() end
      attHint:SetText(officer and "Click a player, then mark the raid above. Their addon checks you're an officer."
        or "Each player's own addon finds their attunements.")
    end
    L:SetData(rows)
  end
end

-- GLOBALS: sepgp, sepgp_ui, sepgp_anim, sepgp_gbank, sepgp_crafters, sepgp_attune, GuildBank, ChatFrame_OpenChat, DEFAULT_CHAT_FRAME
