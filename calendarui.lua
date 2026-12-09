-- calendarui.lua
-- The Calendar tab: the guild's raids from Discord (raidcal.lua) on the
-- left; on the right the chosen raid: who signed up, your sign-up, and its
-- soft-reserve sheet (srsheet.lua) with the item picker.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local K = UI.kit
local text, button, dropdown, card, list, editbox = K.text, K.button, K.dropdown, K.card, K.list, K.editbox
local W = K.W

local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end

local LEFT_W = 252
local RIGHT_W = W - 28 - LEFT_W - 8   -- 492

-- a one-line text that ends in "..." rather than running past its box
local function line(parent, font, width, r, g, b)
  local fs = text(parent, font or "GameFontHighlightSmall", r, g, b, "LEFT")
  fs:SetWidth(width)
  fs:SetHeight(14)
  fs.sepgpTruncates = true
  return fs
end

local STATUS = { Late = "Late", Bench = "Bench", Tentative = "Maybe", Absence = "Absent" }
local STATUS_COLOR = { Late = "ffd100", Bench = "a8a8a8", Tentative = "ffd100", Absence = "ff6a6a" }

-- "In", "Late", ... for your sign-up; "" when you have none
local function youText(su)
  if not su then return "" end
  local c = su.className
  if STATUS[c] then return "|cff" .. STATUS_COLOR[c] .. STATUS[c] .. "|r" end
  return "|cff40ff40In|r"
end

local function whenText(t)
  t = tonumber(t)
  if not t then return "?" end
  return date("%a %d", t) .. " " .. date("%H:%M", t)
end

-- the raid of the srdb list a Discord raid's title names, if any
local function guessRaid(title)
  title = string.lower(title or "")
  local best
  for _, r in ipairs(sepgp_srsheet:Raids()) do
    local short = string.lower(r.short)
    local plain = string.gsub(short, "%d+$", "")
    if string.find(title, string.lower(r.label), 1, true) or string.find(title, string.lower(r.zone), 1, true) then
      -- "Karazhan" names both halls: the label tells them apart
      if not best or string.find(title, string.lower(r.label), 1, true) then best = r.short end
    elseif string.find(" " .. title .. " ", "[^%w]" .. plain .. "[^%w]") and not best then
      best = r.short
    end
  end
  return best
end
UI.guessRaid = guessRaid

function UI.builders.calendar(p)
  local RC, SS = sepgp_raidcal, sepgp_srsheet
  p.sel = nil           -- "e:<eventId>" or "s:<sheetId>"
  p.picking = false

  -- top: Discord and the bot
  -- two views: the raids (sign-ups, soft-reserves) and the resets
  local st = UI:State()
  p.view = st.calView or "raids"
  local vRaids = button(p, "Raids", function() p.view = "raids" st.calView = "raids" p:Refresh() end)
  vRaids:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  local vResets = button(p, "Resets", function() p.view = "resets" st.calView = "resets" p:Refresh() end)
  vResets:SetPoint("LEFT", vRaids, "RIGHT", 4, 0)
  local status = line(p, "GameFontHighlightSmall", 270, 0.66, 0.66, 0.66)
  status:SetPoint("LEFT", vResets, "RIGHT", 10, 0)
  local refresh = button(p, "Refresh", function()
    if not RC:DB().bot then RC:AskBot() end
    RC:RequestEvents()
    SS:Ask()
    p:Refresh()
  end)
  refresh:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  local unlink = button(p, "Unlink Discord", function() RC:Unlink() p:Refresh() end, true)
  unlink:SetPoint("RIGHT", refresh, "LEFT", -6, 0)
  local newSheet = button(p, "New SR sheet", function() p.sel = "new" p.picking = false p:Refresh() end)
  newSheet:SetPoint("RIGHT", unlink, "LEFT", -6, 0)

  -- left: the raids
  local L = list(p, { { title = "When", width = 70 }, { title = "Raid", width = 120 }, { title = "You", width = 32 } }, 18)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -34)
  L:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  L:SetWidth(LEFT_W)
  L.onClick = function(row, item)
    if p.sel ~= item.key then p.newRaid = nil p.role = nil end
    p.sel = item.key
    p.picking = false
    if item.eventId then RC:RequestEvent(item.eventId) RC:CheckAccess(item.eventId) end
    p:Refresh()
  end
  for _, row in ipairs(L.rows) do for _, c in ipairs(row.cells) do c.sepgpTruncates = true end end

  -- right: the chosen raid
  local R = card(p)
  R:SetPoint("TOPLEFT", p, "TOPLEFT", LEFT_W + 8, -34)
  R:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local IN = RIGHT_W - 24
  local title = line(R, "GameFontNormal", IN)
  title:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -10)
  local sub = line(R, "GameFontHighlightSmall", IN, 0.75, 0.75, 0.75)
  sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  local roles = line(R, "GameFontDisableSmall", IN, 0.66, 0.66, 0.66)
  roles:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -4)

  -- your sign-up
  local signHead = line(R, "GameFontNormalSmall", IN, 1, 0.72, 0.3)
  signHead:SetPoint("TOPLEFT", roles, "BOTTOMLEFT", 0, -12)
  signHead:SetText("YOUR SIGN-UP")
  local mine = line(R, "GameFontHighlightSmall", IN)
  mine:SetPoint("TOPLEFT", signHead, "BOTTOMLEFT", 0, -4)
  p.role = nil
  local role = dropdown(R, 150, function()
    local out = {}
    local e = p.event
    local main = RC:Choices(e)
    for _, c in ipairs(main) do
      if table.getn(c.specs) == 0 then
        table.insert(out, { text = c.name, value = c.name .. "|", checked = p.role == c.name .. "|" })
      else
        table.insert(out, { text = c.name, title = true })
        for _, sp in ipairs(c.specs) do
          local v = c.name .. "|" .. sp
          table.insert(out, { text = "  " .. sp, value = v, checked = p.role == v })
        end
      end
    end
    if table.getn(out) == 0 then table.insert(out, { text = "This raid has no roles yet", value = false }) end
    return out
  end, function(v)
    if not v then return end
    p.role = v
    p:Refresh()
  end)
  role:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -6)
  local function roleParts()
    if not p.role then return nil end
    local _, _, c, sp = string.find(p.role, "^([^|]*)|(.*)$")
    return c, (sp ~= "" and sp or nil)
  end
  local function doSign(className, specName)
    local okS, why = RC:SignUp(p.event.id, className, specName)
    if not okS then say(why) end
    p:Refresh()
  end
  local sign = button(R, "Sign up", function()
    local c, sp = roleParts()
    if c then RC:SetRole(p.event, c, sp) end
    doSign(c, sp)
  end)
  sign:SetPoint("LEFT", role, "RIGHT", 6, 0)
  local statusBtns = {}
  local prev = sign
  for _, st in ipairs({ "Late", "Tentative", "Bench", "Absence" }) do
    local key = st
    local b = button(R, STATUS[st], function() doSign(key, nil) end)
    b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    statusBtns[st] = b
    prev = b
  end
  -- not linked: link here
  local linkL = line(R, "GameFontHighlightSmall", IN, 0.75, 0.75, 0.75)
  linkL:SetPoint("TOPLEFT", mine, "BOTTOMLEFT", 0, -4)
  local linkName = editbox(R, 160, nil, function(e) p.doLink() end)
  linkName:SetPoint("TOPLEFT", linkL, "BOTTOMLEFT", 0, -4)
  local link = button(R, "Link Discord", function() p.doLink() end)
  link:SetPoint("LEFT", linkName, "RIGHT", 6, 0)
  function p.doLink()
    local okL, why = RC:FindDiscord(linkName:GetText())
    if not okL then say(why) end
    p:Refresh()
  end

  -- the soft-reserve sheet
  local srHead = line(R, "GameFontNormalSmall", IN, 1, 0.72, 0.3)
  srHead:SetText("SOFT-RESERVES")
  local rules = line(R, "GameFontHighlightSmall", IN, 0.75, 0.75, 0.75)
  rules:SetPoint("TOPLEFT", srHead, "BOTTOMLEFT", 0, -4)
  local picks = {}
  for i = 1, 3 do
    local fs = line(R, "GameFontHighlightSmall", IN)
    fs:SetPoint("TOPLEFT", rules, "BOTTOMLEFT", 0, -4 - (i - 1) * 16)
    picks[i] = fs
  end
  local choose = button(R, "Choose items", function() p.picking = true p:Refresh() end)
  local apply = button(R, "Use for this raid", function()
    if p.sheet then SS:Apply(p.sheet) say("Soft-reserves for this raid: " .. (p.sheet.title or "?") .. ", " .. SS:Count(p.sheet) .. " raiders.") end
    p:Refresh()
  end)
  apply:SetPoint("LEFT", choose, "RIGHT", 6, 0)
  local lock = button(R, "Lock", function()
    if p.sheet then
      local okE, why = SS:Edit(p.sheet, { locked = not SS:IsLocked(p.sheet), lockAt = SS:IsLocked(p.sheet) and false or p.sheet.lockAt })
      if not okE then say(why) end
    end
    p:Refresh()
  end)
  lock:SetPoint("LEFT", apply, "RIGHT", 6, 0)
  local del = button(R, "Delete", function()
    if p.sheet then SS:Delete(p.sheet) p.sel = nil end
    p:Refresh()
  end, true)
  del:SetPoint("LEFT", lock, "RIGHT", 6, 0)

  -- officers open a sheet: raid, picks each, SR+ step
  p.newRaid, p.newPer, p.newPlus = nil, 1, 10
  local raidDrop = dropdown(R, 170, function()
    local out = {}
    for _, r in ipairs(SS:Raids()) do table.insert(out, { text = r.label, value = r.short, checked = p.newRaid == r.short }) end
    return out
  end, function(v) p.newRaid = v p:Refresh() end)
  local perDrop = dropdown(R, 90, function()
    local out = {}
    for n = 1, 3 do table.insert(out, { text = n .. " each", value = n, checked = p.newPer == n }) end
    return out
  end, function(v) p.newPer = v p:Refresh() end)
  perDrop:SetPoint("LEFT", raidDrop, "RIGHT", 6, 0)
  local plusDrop = dropdown(R, 90, function()
    local out = {}
    for _, n in ipairs({ 0, 5, 10, 20 }) do table.insert(out, { text = n == 0 and "No SR+" or ("SR+ " .. n), value = n, checked = p.newPlus == n }) end
    return out
  end, function(v) p.newPlus = v p:Refresh() end)
  plusDrop:SetPoint("LEFT", perDrop, "RIGHT", 6, 0)
  local open = button(R, "Open", function()
    local e = p.event
    local s, why = SS:New(p.newRaid, { per = p.newPer, plus = p.newPlus,
      raidAt = e and e.startTime or time(), lockAt = e and tonumber(e.startTime) or nil,
      eventId = e and e.id or nil, title = e and e.title or nil })
    if not s then say(why) else p.sel = e and ("e:" .. e.id) or ("s:" .. s.id) end
    p:Refresh()
  end)
  open:SetPoint("LEFT", plusDrop, "RIGHT", 6, 0)

  -- the picker: the raid's items, click to reserve
  local pickHead = line(R, "GameFontNormalSmall", IN - 80, 1, 0.72, 0.3)
  pickHead:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -12)
  local done = button(R, "Done", function() p.picking = false p:Refresh() end)
  done:SetPoint("TOPRIGHT", R, "TOPRIGHT", -10, -8)
  local P = list(R, { { title = "Item", width = 190 }, { title = "Boss", width = 110 }, { title = "Reserved by", width = 136 } }, 16)
  P:SetPoint("TOPLEFT", R, "TOPLEFT", 8, -36)
  P:SetPoint("BOTTOMRIGHT", R, "BOTTOMRIGHT", -8, 8)
  for _, row in ipairs(P.rows) do for _, c in ipairs(row.cells) do c.sepgpTruncates = true end end
  P.onEnter = function(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    if item.hr then GameTooltip:AddLine("Hard-reserved", 1, 0.4, 0.4) end
    if admin() then GameTooltip:AddLine("Shift+click: hard-reserve", 0.6, 0.6, 0.6) end
    GameTooltip:Show()
  end
  P.onClick = function(row, item)
    local s = p.sheet
    if not s then return end
    local okT, why
    if IsShiftKeyDown and IsShiftKeyDown() and admin() then
      okT, why = SS:ToggleHR(s, item.id)
    else
      okT, why = SS:Toggle(s, item.id)
    end
    if not okT then say(why) end
    p:Refresh()
  end

  local empty = text(R, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  empty:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -12)
  empty:SetWidth(IN)

  p.status, p.refresh, p.unlink, p.newSheet, p.list, p.card = status, refresh, unlink, newSheet, L, R
  p.vRaids, p.vResets = vRaids, vResets
  p.title, p.sub, p.roles, p.mine, p.roleDrop, p.sign, p.statusBtns = title, sub, roles, mine, role, sign, statusBtns
  p.linkL, p.linkName, p.link = linkL, linkName, link
  p.srHead, p.rules, p.picks, p.choose, p.apply, p.lock, p.del = srHead, rules, picks, choose, apply, lock, del
  p.raidDrop, p.perDrop, p.plusDrop, p.open = raidDrop, perDrop, plusDrop, open
  p.pickHead, p.done, p.picker, p.empty = pickHead, done, P, empty

  local signParts = { mine, role, sign, linkL, linkName, link, signHead }
  for _, b in pairs(statusBtns) do table.insert(signParts, b) end
  local srParts = { srHead, rules, choose, apply, lock, del, raidDrop, perDrop, plusDrop, open }
  for _, fs in ipairs(picks) do table.insert(srParts, fs) end
  local headParts = { title, sub, roles }
  local function show(t, on) for _, x in ipairs(t) do if on then x:Show() else x:Hide() end end end

  -- the soft-reserve block, under `anchor`
  local function paintSheet(anchor, s, e)
    srHead:ClearAllPoints()
    srHead:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -14)
    srHead:Show()
    rules:Show()
    for _, fs in ipairs(picks) do fs:SetText("") fs:Show() end
    choose:Hide() apply:Hide() lock:Hide() del:Hide()
    raidDrop:Hide() perDrop:Hide() plusDrop:Hide() open:Hide()
    if not s then
      if admin() then
        rules:SetText("No soft-reserve sheet for this raid yet. Open one:")
        if not p.newRaid then p.newRaid = guessRaid(e and e.title) end
        local r = p.newRaid and SS:Raid(p.newRaid)
        raidDrop:SetLabel(r and r.label or "Pick a raid")
        perDrop:SetLabel(p.newPer .. " each")
        plusDrop:SetLabel(p.newPlus == 0 and "No SR+" or ("SR+ " .. p.newPlus))
        raidDrop:ClearAllPoints()
        raidDrop:SetPoint("TOPLEFT", rules, "BOTTOMLEFT", 0, -6)
        raidDrop:Show() perDrop:Show() plusDrop:Show() open:Show()
        open:SetEnabledState(p.newRaid ~= nil)
      else
        rules:SetText("No soft-reserve sheet for this raid yet. An officer opens one.")
      end
      return
    end
    local locked = SS:IsLocked(s)
    local lockText
    if s.locked then lockText = "|cffff6a6alocked|r"
    elseif s.lockAt then lockText = (locked and "|cffff6a6alocked " or "locks ") .. whenText(s.lockAt) .. (locked and "|r" or "")
    else lockText = "open" end
    local nhr = 0
    for _ in pairs(s.hr or {}) do nhr = nhr + 1 end
    rules:SetText(string.format("%s · %d each · %s · %s · %d raiders%s", s.zone or "?", s.per or 1,
      (s.plus or 0) > 0 and ("SR+ " .. s.plus .. " a week") or "no SR+", lockText, SS:Count(s),
      nhr > 0 and (" · " .. nhr .. " hard-reserved") or ""))
    local ids = SS:PicksOf(s, UnitName("player"))
    for i = 1, 3 do
      local id = ids[i]
      if id then
        local plus = SS:Plus(s, UnitName("player"), id)
        picks[i]:SetText(SS:ItemLink(id) .. (plus > 0 and ("  |cff40ff40+" .. plus .. "|r") or ""))
      elseif i <= (s.per or 1) then
        picks[i]:SetText("|cff808080(nothing reserved)|r")
      end
    end
    local below = picks[math.max(1, math.min(3, s.per or 1))]
    choose:ClearAllPoints()
    choose:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -8)
    choose:Show()
    choose:SetEnabledState(not locked)
    if admin() then
      apply:Show() lock:Show() del:Show()
      lock:SetLabel(locked and "Unlock" or "Lock")
      local applied = SS:Applied()
      apply:SetLabel(applied and applied.id == s.id and "In use (update)" or "Use for this raid")
    end
  end

  -- the resets: raid resets with your saved characters, the BG of the
  -- day, the Darkmoon Faire, Edge of Madness, world bosses and world buffs
  local WC = sepgp_worldcal
  local RS = list(p, { { title = "", width = 200 }, { title = "Next", width = 150 }, { title = "In", width = 84 },
    { title = "Your characters", width = 260 } }, 18)
  RS:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -34)
  RS:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  for _, row in ipairs(RS.rows) do for _, c in ipairs(row.cells) do c.sepgpTruncates = true end end
  RS:Hide()
  p.resets = RS
  local function inText(t, now)
    local d = (t or now) - now
    if d <= 0 then return "now" end
    if d >= 86400 then return string.format("%dd %dh", math.floor(d / 86400), math.floor(math.mod(d, 86400) / 3600)) end
    if d >= 3600 then return string.format("%dh %dm", math.floor(d / 3600), math.floor(math.mod(d, 3600) / 60)) end
    return string.format("%dm", math.ceil(d / 60))
  end
  local function at(t) return date("%a %b %d, %H:%M", t) end
  local function head(rows, text)
    table.insert(rows, { key = "h" .. text, cells = { "|cffffb84d" .. string.upper(text) .. "|r", "", "", "" } })
  end
  function p:Resets()
    local now = time()
    local rows = {}
    head(rows, "Raid resets")
    for _, g in ipairs(WC.GROUPS) do
      local t = WC:NextReset(g.key, now)
      local saved = WC:SavedFor(g, now)
      table.insert(rows, { key = g.key, cells = { g.label, t and at(t) or "?", t and inText(t, now) or "",
        table.getn(saved) > 0 and ("|cffff8a6aSaved: " .. table.concat(saved, ", ") .. "|r") or "|cff40ff40none saved|r" } })
    end
    head(rows, "This week")
    local bg, nextBg, bgAt = WC:Battleground(now)
    table.insert(rows, { key = "bg", cells = { "Battleground of the day", bg, inText(bgAt, now), "tomorrow: " .. nextBg } })
    local place, moves, off = WC:Faire(now)
    table.insert(rows, { key = "dmf", cells = { "Darkmoon Faire", off and ("closed today (" .. place .. ")") or place,
      inText(moves, now), "moves on Sunday" } })
    local eom, eomAt = WC:EdgeOfMadness(now)
    table.insert(rows, { key = "eom", cells = { "Edge of Madness (ZG)", eom, inText(eomAt, now), "changes every 2 weeks" } })
    head(rows, "World buffs")
    local heads = WC:Heads(now)
    if table.getn(heads) == 0 then
      table.insert(rows, { key = "nohead", cells = { "|cff808080No head seen in the last hours|r", "", "", "" } })
    end
    for _, h in ipairs(heads) do
      local ready = h.ready <= now
      table.insert(rows, { key = "head" .. h.boss .. h.side, cells = { WC.HEAD[h.boss] .. ", " .. WC.SIDE[h.side],
        "up " .. date("%H:%M", h.t), ready and "|cff40ff40can drop|r" or inText(h.ready, now),
        "seen by " .. (h.by or "?") } })
    end
    head(rows, "World bosses (7-day lockout)")
    for _, b in ipairs(WC.BOSSES) do
      local lock = WC:BossLock(b.key, nil, now)
      local seen = WC:DB().seen[b.key]
      table.insert(rows, { key = "wb" .. b.key, cells = { b.name, lock and ("you: free " .. at(lock)) or "|cff40ff40you can kill it|r",
        lock and inText(lock, now) or "", seen and ("last kill heard of: " .. date("%b %d %H:%M", seen)) or "" } })
    end
    RS:SetData(rows)
  end

  function p:Refresh()
    K.paintViewTab(vRaids, p.view == "raids")
    K.paintViewTab(vResets, p.view == "resets")
    if p.view == "resets" then
      L:Hide() R:Hide() RS:Show()
      newSheet:Hide()
      status:SetText("Realm: " .. WC:Realm() .. " · times in your clock")
      return self:Resets()
    end
    RS:Hide() L:Show() R:Show()
    local d = RC:DB()
    local bot = d.bot
    local s
    if not bot then
      s = "|cffff8a6aNo Discord bot answering.|r Sign-ups need RaidCalendarBot running in the guild."
    elseif not d.discordId then
      s = "Bot: " .. bot .. " · |cffffd100Discord not linked|r"
    else
      s = "Bot: " .. bot .. " · |cff40ff40Discord linked|r"
    end
    if d.lastUpdated then s = s .. " · updated " .. K.ago(d.lastUpdated) end
    status:SetText(s)
    if d.discordId then unlink:Show() else unlink:Hide() end
    if admin() then newSheet:Show() else newSheet:Hide() end

    -- the list: Discord raids, then sheets of no raid
    local rows = {}
    for _, e in ipairs(RC:Upcoming()) do
      table.insert(rows, { key = "e:" .. e.id, eventId = e.id, t = tonumber(e.startTime) or 0,
        cells = { whenText(e.startTime), e.title or "?", youText(RC:MySignup(e)) } })
    end
    local now = time()
    for _, sh in ipairs(SS:List()) do
      local linked = sh.eventId and d.events[tostring(sh.eventId)]
      if not linked and (sh.raidAt or 0) > now - 2 * 86400 then
        table.insert(rows, { key = "s:" .. sh.id, sheetId = sh.id, t = sh.raidAt or 0,
          cells = { whenText(sh.raidAt), "|cffc08cffSR|r " .. (sh.title or sh.zone or "?"), "" } })
      end
    end
    table.sort(rows, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.key < b.key end)
    for _, r in ipairs(rows) do
      if r.key == p.sel then r.bg = { UI:Accent()[1], UI:Accent()[2], UI:Accent()[3], 0.16 } end
    end
    if not p.sel and rows[1] then p.sel = rows[1].key end
    L:SetData(rows)

    -- what's chosen
    local e, sh
    local _, _, kind, id = string.find(p.sel or "", "^(%a):(.*)$")
    if kind == "e" then e = d.events[id] sh = e and SS:ForEvent(e.id)
    elseif kind == "s" then sh = SS:Get(id) end
    if p.sel == "new" then e = nil sh = nil
    elseif kind and not e and not sh and rows[1] then
      -- the raid is gone (ended, or deleted): the next one
      p.sel = rows[1].key
      return self:Refresh()
    end
    p.event, p.sheet = e, sh

    show(headParts, false) show(signParts, false) show(srParts, false)
    pickHead:Hide() done:Hide() P:Hide() empty:Hide()

    if p.picking and sh then
      local items = SS:Items(sh.raid)
      local tbl = SS:Table(sh)
      local myIds = {}
      for _, x in ipairs(SS:PicksOf(sh, UnitName("player"))) do myIds[x] = true end
      local data = {}
      for _, it in ipairs(items) do
        local who = {}
        for _, r in ipairs(tbl[it.id] or {}) do table.insert(who, r.name .. (r.plus and ("+" .. r.plus) or "")) end
        local name = SS:ItemName(it.id)
        local row = { id = it.id, hr = sh.hr and sh.hr[it.id],
          cells = { (myIds[it.id] and "|cffffd100" or "|cffc08cff") .. name .. "|r", it.boss, table.concat(who, ", ") } }
        if row.hr then row.cells[1] = "|cff808080" .. name .. "|r" row.cells[3] = "|cffff6a6aHard-reserved|r" end
        if myIds[it.id] then row.bg = { UI:Accent()[1], UI:Accent()[2], UI:Accent()[3], 0.18 } end
        table.insert(data, row)
      end
      local n = table.getn(SS:PicksOf(sh, UnitName("player")))
      pickHead:SetText(string.format("PICK %d OF %d · %s%s", n, sh.per or 1, string.upper(sh.zone or "?"),
        SS:IsLocked(sh) and " · LOCKED" or ""))
      pickHead:Show() done:Show() P:Show()
      P:SetData(data)
      return
    end

    if p.sel == "new" then
      if not admin() then p.sel = nil return end
      title:SetText("New soft-reserve sheet")
      sub:SetText("For a raid that isn't on Discord. Raiders pick their items in the Calendar tab.")
      title:Show() sub:Show()
      paintSheet(sub, nil, nil)
      return
    end

    if not e and not sh then
      empty:SetText(bot and "No raids coming up. Click Refresh to ask the bot." or
        "Raids show here from Discord (raid-helper) once RaidCalendarBot answers in the guild.\n\nOfficers can still open soft-reserve sheets: New SR sheet.")
      empty:Show()
      return
    end

    if e then
      title:SetText(e.title or "?")
      local ends = tonumber(e.endTime)
      sub:SetText(string.format("%s %s%s%s · %d signed up", date("%A %b %d", tonumber(e.startTime) or 0),
        date("%H:%M", tonumber(e.startTime) or 0), ends and ("-" .. date("%H:%M", ends)) or "",
        e.leaderName and (" · led by " .. e.leaderName) or "", tonumber(e.signUpCount) or table.getn(e.signUps or {})))
      local counts = RC:Counts(e)
      local parts = {}
      local mainRoles = RC:Choices(e)
      for _, c in ipairs(mainRoles) do table.insert(parts, c.name .. " " .. (counts[c.name] or 0)) end
      for _, st in ipairs({ "Late", "Tentative", "Bench", "Absence" }) do
        if (counts[st] or 0) > 0 then table.insert(parts, STATUS[st] .. " " .. counts[st]) end
      end
      roles:SetText(table.concat(parts, " · "))
      show(headParts, true)

      signHead:Show()
      local su = RC:MySignup(e)
      if not d.discordId then
        mine:SetText("Not linked to Discord.")
        mine:Show()
        local lk = RC.linking
        if lk and lk.step == "confirm" then linkL:SetText("|cffffd100Check Discord: the bot sent you a message to confirm.|r")
        elseif lk and lk.step == "find" then linkL:SetText("Looking for " .. (lk.name or "?") .. " on Discord...")
        elseif lk and lk.step == "notfound" then linkL:SetText("|cffff6a6aNo one called " .. (lk.name or "?") .. " on the guild's Discord.|r")
        elseif lk and lk.step == "refused" then linkL:SetText("|cffff6a6aNot confirmed on Discord. Try again.|r")
        else linkL:SetText("Your Discord name (not the display name), to sign up from the game:") end
        linkL:Show() linkName:Show() link:Show()
        link:SetEnabledState(bot ~= nil)
      else
        if su then
          local c = su.className
          if STATUS[c] then mine:SetText("You're down as |cff" .. STATUS_COLOR[c] .. STATUS[c] .. "|r.")
          else mine:SetText("|cff40ff40Signed up|r as " .. tostring(c) .. (su.specName and (" (" .. su.specName .. ")") or "")) end
        else
          mine:SetText("You haven't signed up yet.")
        end
        if RC.pending then mine:SetText(mine:GetText() .. "  |cffffd100Sending...|r") end
        if e.channelId and d.access[tostring(e.channelId)] == false then
          mine:SetText("|cffff6a6aYou can't sign up in this raid's Discord channel.|r")
        end
        if not p.role then
          local c, sp = RC:Role(e)
          if c then p.role = c .. "|" .. (sp or "") end
        end
        local c, sp = roleParts()
        role:SetLabel(c and (sp and (c .. " · " .. sp) or c) or "Pick your role")
        mine:Show() role:Show() sign:Show()
        sign:SetLabel(su and not STATUS[su.className] and "Change" or "Sign up")
        sign:SetEnabledState(c ~= nil and not RC.pending)
        for _, b in pairs(statusBtns) do b:Show() b:SetEnabledState(not RC.pending) end
      end
      paintSheet((d.discordId and role) or link, sh, e)
    else
      title:SetText((sh.title or sh.zone or "?"))
      sub:SetText(string.format("%s · opened by %s", date("%A %b %d %H:%M", sh.raidAt or 0), sh.by or "?"))
      title:Show() sub:Show()
      paintSheet(sub, sh, nil)
    end
  end
end

-- GLOBALS: sepgp, sepgp_ui, sepgp_raidcal, sepgp_srsheet, sepgp_worldcal
