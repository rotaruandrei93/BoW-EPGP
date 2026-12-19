-- guildbank.lua
-- The guild's stock, in one place:
--   * Bank alts: a character marked as a bank alt sends its bags, bank and
--     gold to the guild whenever its bank changes. Everyone keeps a copy, so
--     the list is there while the alt is offline; when someone asks and the
--     alt doesn't answer, a member with a copy passes it on (marked as such,
--     with its real age). Raiders ask for items; officers approve or deny.
--     Officers keep a "for sale" and a "wanted" board for the bank.
--     (Ported from GuildBankViewer by rotaruandrei93, MIT.)
--   * Turtle WoW's own guild bank (the vault): whoever opens it sends its
--     contents, so members can look without going to a banker. Officers
--     set templates (what each slot should hold, how many) and Restock
--     deposits from their bags (and bank, when open) to match.
--
-- Messages (prefix "BoWGB", GUILD), each under 250 characters:
--   S;<alt>;<i>;<n>;<part>      bank alt's own stock (sender must be the alt)
--   R;<alt>;<i>;<n>;<part>      passed on for an offline alt
--   V;<i>;<n>;<part>            the Turtle vault's contents (officers)
--   F;<alt>                     forget a bank alt (the alt or an officer)
--   Q                           at login: please send what you have
--   K;<id>;<item>;<qty>;<alt>;<note>   a request (requester = sender)
--   A;<id>;<status>             request approved / denied / done (officers)
--   C;<id>                      a request cancelled (its requester)
--   M;<kind>;<id>;<item>;<qty>;<price>  a board entry (officers)
--   X;<id>                      a board entry taken down (its poster)
-- Catch-up after a Q (so what changed while someone was offline reaches them):
--   W;<id>;<item>;<qty>;<alt>;<by>;<at>;<status>;<by2>;<at2>;<note>  a request as I know it
--   N;<by>;<kind>;<id>;<item>;<qty>;<price>;<at>  a board entry (poster = by, an officer)
--   Y;<by>;<id>;<at>            a board entry its poster took down (officers send these)
-- Stock is "<time>~<gold>~<id>:<suffix>:<count>;..." (Turtle items carry a
-- random-suffix id in the link's third field: kept apart).
-- WoW 1.12 / Lua 5.0 compatible.

local GB = {}
sepgp_gbank = GB
GB.PREFIX = "BoWGB"
local PART = 200
local RELAY_WAIT = 3
local RELAY_JITTER = 4
local COOLDOWN = 30
local VAULT_TABS, VAULT_SLOTS = 5, 98

local function me() return UnitName("player") end
local function select9(_, _, _, _, _, _, _, _, ninth) return ninth end
local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function admin() return sepgp and sepgp._isAdmin and sepgp._isAdmin() and true or false end

function GB:DB()
  if type(sepgp_gbank_db) ~= "table" then sepgp_gbank_db = {} end
  local d = sepgp_gbank_db
  d.banks = d.banks or {}
  d.requests = d.requests or {}
  d.board = d.board or {}
  d.templates = d.templates or {}
  d.gone = d.gone or {}       -- [board entry id] = when it was taken down
  d.forgot = d.forgot or {}   -- [bank alt] = when it was forgotten
  return d
end

function GB:Char()
  if type(sepgp_gbank_char) ~= "table" then sepgp_gbank_char = {} end
  return sepgp_gbank_char
end

-- data is kept per guild: an alt in another guild doesn't see ours
function GB:GuildKey()
  if not (IsInGuild and IsInGuild()) then return nil end
  local g = GetGuildInfo("player")
  if not g or g == "" then return nil end
  return ((GetRealmName and GetRealmName()) or "") .. "-" .. g
end

---------------------------------------------------------------------------
-- Items
---------------------------------------------------------------------------
-- id and random-suffix id of a link
function GB.parseLink(link)
  local _, _, id, suffix = string.find(link or "", "item:(%d+):%-?%d*:?(%-?%d*)")
  if not id then return nil end
  return tonumber(id), tonumber(suffix) or 0
end

function GB.key(id, suffix) return id .. ":" .. (suffix or 0) end

function GB.unkey(k)
  local _, _, id, suffix = string.find(k or "", "^(%d+):(%-?%d+)$")
  return tonumber(id), tonumber(suffix) or 0
end

---------------------------------------------------------------------------
-- Items this client hasn't seen yet show as "[item 11370]" with a "?" icon:
-- ask the server for them, a few a second (a hidden tooltip set to the item
-- makes the client fetch it), and redraw the page once they're known.
---------------------------------------------------------------------------
GB.LOAD_GAP = 0.1   -- seconds between two rounds of asks
GB.LOAD_BATCH = 4   -- items asked each round (about 40 a second)
GB.LOAD_TRIES = 4
GB.LOAD_MAX = 2000  -- the most waiting at once
GB.LOAD_RETRY = 1.5 -- seconds before the same item is asked again
local wantQ, wantTried, queued, wantAt = {}, {}, {}, {}
local loader, loadTip

-- What we learned of an item, kept between sessions (sepgp_itemcache), so
-- the names and icons are there at once next login, even when the game's
-- own cache has forgotten them: name, quality, icon.
function GB.Info(id)
  id = tonumber(id)
  if not id then return end
  local name, _, q, _, _, _, _, _, tex = GetItemInfo(id)
  if type(sepgp_itemcache) ~= "table" then sepgp_itemcache = {} end
  if name then
    local c = sepgp_itemcache[id]
    if not c or c[1] ~= name or c[3] ~= tex then sepgp_itemcache[id] = { name, q, tex } end
    return name, q, tex
  end
  local c = sepgp_itemcache[id]
  if c then return c[1], c[2], c[3], true end
end

function GB.Want(id)
  id = tonumber(id)
  if not id or id <= 0 then return end
  if (wantTried[id] or 0) >= GB.LOAD_TRIES or wantTried[id] == -1 then return end
  if GetItemInfo and GetItemInfo(id) then return end
  if queued[id] or table.getn(wantQ) >= GB.LOAD_MAX then return end
  queued[id] = true
  table.insert(wantQ, id)
  if not loader and CreateFrame then
    loader = CreateFrame("Frame")
    loader.wait, loader.asked, loader.redraw = 0, {}, 0
    loader:SetScript("OnUpdate", function()
      this.wait = this.wait - (arg1 or 0)
      this.redraw = this.redraw - (arg1 or 0)
      if this.wait > 0 then return end
      this.wait = GB.LOAD_GAP
      -- those asked that arrived: kept, and the page redrawn (twice a second at most)
      local arrived = false
      for i = table.getn(this.asked), 1, -1 do
        local aid = this.asked[i]
        if GetItemInfo(aid) then
          wantTried[aid] = -1
          GB.Info(aid)
          table.remove(this.asked, i)
          arrived = true
        end
      end
      if arrived then this.dirty = true end
      if this.dirty and this.redraw <= 0 then this.dirty = nil this.redraw = 0.5 GB:Changed() end
      if table.getn(wantQ) == 0 then
        -- the last ones may still arrive: watched a moment longer
        this.idle = (this.idle or 0) + GB.LOAD_GAP
        if not this.dirty and (table.getn(this.asked) == 0 or this.idle > GB.LOAD_RETRY) then
          this.asked, this.idle = {}, 0 this:Hide()
        end
        return
      end
      this.idle = 0
      if not loadTip then
        loadTip = CreateFrame("GameTooltip", "BoWEPGPItemLoadTip", nil, "GameTooltipTemplate")
      end
      local n, now, seen = 0, GetTime(), 0
      while n < GB.LOAD_BATCH and seen < table.getn(wantQ) do
        local nextId = table.remove(wantQ, 1)
        seen = seen + 1
        if GetItemInfo(nextId) then
          queued[nextId] = nil
          wantTried[nextId] = -1 GB.Info(nextId) this.dirty = true
        elseif (wantAt[nextId] or 0) > now then
          table.insert(wantQ, nextId) -- (asked a moment ago: its turn later)
        else
          n = n + 1
          wantTried[nextId] = (wantTried[nextId] or 0) + 1
          wantAt[nextId] = now + GB.LOAD_RETRY
          loadTip:SetOwner(UIParent, "ANCHOR_NONE")
          pcall(loadTip.SetHyperlink, loadTip, "item:" .. nextId .. ":0:0:0")
          loadTip:Hide()
          table.insert(this.asked, nextId)
          -- not there yet: asked again later (behind the others)
          if wantTried[nextId] < GB.LOAD_TRIES then table.insert(wantQ, nextId) else queued[nextId] = nil end
        end
      end
    end)
  end
  if loader then loader:Show() end
end
-- (for the tests)
function GB.WantQueue() return wantQ end

function GB.linkOf(id, suffix)
  local s = "item:" .. id .. ":0:" .. (suffix or 0) .. ":0"
  local name, _, q = GetItemInfo and GetItemInfo(s)
  if not name then
    local cached
    name, q, _, cached = GB.Info(id)
    if not name or cached then GB.Want(id) end
  end
  local _, _, _, hex = GetItemQualityColor and GetItemQualityColor(q or 1)
  return (hex or "|cffffffff") .. "|H" .. s .. "|h[" .. (name or ("item " .. id)) .. "]|h|r", name
end

function GB.nameOf(id, suffix)
  local _, name = GB.linkOf(id, suffix)
  return name or ("item " .. tostring(id))
end

function GB.money(c)
  c = tonumber(c) or 0
  local g, s, k = math.floor(c / 10000), math.floor(math.mod(c, 10000) / 100), math.mod(c, 100)
  if g > 0 then return string.format("%dg %ds", g, s) end
  if s > 0 then return string.format("%ds %dc", s, k) end
  return k .. "c"
end

function GB.pack(items, gold, t)
  local parts = {}
  for k, n in pairs(items or {}) do table.insert(parts, k .. ":" .. n) end
  table.sort(parts)
  return (t or time()) .. "~" .. (gold or 0) .. "~" .. table.concat(parts, ";")
end

function GB.unpack(s)
  local _, _, t, gold, rest = string.find(s or "", "^(%d+)~(%d+)~(.*)$")
  if not t then return nil end
  local items = {}
  for id, suffix, n in string.gfind(rest, "(%d+):(%-?%d+):(%d+)") do
    items[id .. ":" .. suffix] = (items[id .. ":" .. suffix] or 0) + tonumber(n)
  end
  return tonumber(t), tonumber(gold), items
end

---------------------------------------------------------------------------
-- Sending (throttled, in parts)
---------------------------------------------------------------------------
local queue = {}

function GB:Send(msg)
  if not (IsInGuild and IsInGuild()) then return end
  -- "%" breaks other addons' chat code: never send it
  msg = string.gsub(msg, "%%", "")
  table.insert(queue, msg)
  self.frame:Show()
end

function GB:SendParts(head, payload)
  local n = math.max(1, math.ceil(string.len(payload) / PART))
  for i = 1, n do
    self:Send(head .. ";" .. i .. ";" .. n .. ";" .. string.sub(payload, (i - 1) * PART + 1, i * PART))
  end
end

function GB:Flush()
  while table.getn(queue) > 0 do SendAddonMessage(self.PREFIX, table.remove(queue, 1), "GUILD") end
end

function GB:Changed()
  if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("gbank") then sepgp_ui:RefreshSoon() end
  -- the editor in the guild bank window (gbankster.lua) shows the same templates
  if sepgp_gbankster and sepgp_gbankster.Refresh then sepgp_gbankster.Refresh() end
end

---------------------------------------------------------------------------
-- Bank alts
---------------------------------------------------------------------------
function GB:IsBankAlt() return self:Char().isBank and true or false end

function GB:SetBankAlt(on)
  self:Char().isBank = on and true or nil
  if on then
    say("This character is a guild bank alt now: its bags and bank go to the guild when you open the bank.")
    self:Scan(true)
  else
    self:Forget(me())
  end
  self:Changed()
end

-- the bank's contents only load once the bank has been opened this session
function GB:BankLoaded()
  return (GetContainerNumSlots(-1) or 0) > 0
end

function GB:ScanBags()
  local items = {}
  local function bag(b)
    for s = 1, (GetContainerNumSlots(b) or 0) do
      local link = GetContainerItemLink(b, s)
      if link then
        local _, n = GetContainerItemInfo(b, s)
        local id, suffix = GB.parseLink(link)
        if id then
          local k = GB.key(id, suffix)
          items[k] = (items[k] or 0) + ((n and n > 0) and n or 1)
        end
      end
    end
  end
  for b = 0, 4 do bag(b) end
  bag(-1)
  for b = 5, 10 do bag(b) end
  return items
end

-- send my stock (bank alts, once the bank has loaded)
function GB:Scan(force)
  if not self:IsBankAlt() then return end
  if not self:BankLoaded() then
    if force then say("Open your bank once, so its contents can be read.") end
    return
  end
  local items, gold, now = self:ScanBags(), GetMoney(), time()
  local sig = GB.pack(items, gold, 0)
  if sig == self.lastSig and not force then return end
  self.lastSig = sig
  self:DB().banks[me()] = { items = items, gold = gold, at = now, guild = self:GuildKey() }
  self.answered = self.answered or {}
  self.answered[me()] = GetTime()
  self:SendParts("S;" .. me(), GB.pack(items, gold, now))
  self:Changed()
end

function GB:Forget(alt)
  if alt ~= me() and not admin() then return nil, "Only officers can forget another bank alt." end
  self:DB().banks[alt] = nil
  self:DB().forgot[alt] = time()
  self:Send("F;" .. alt)
  self:Changed()
  return true
end

-- bank alts of this guild: { {name, at, gold, relayedBy, count} } newest first
function GB:Alts()
  local out, g = {}, self:GuildKey()
  for name, b in pairs(self:DB().banks) do
    if not b.guild or b.guild == g then
      local n = 0
      for _ in pairs(b.items or {}) do n = n + 1 end
      table.insert(out, { name = name, at = b.at, gold = b.gold, relayedBy = b.relayedBy, count = n })
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- every item on the bank alts: { {key, id, suffix, count, alts = {name = n}} }
function GB:Stock(filter, alt)
  local byKey, g = {}, self:GuildKey()
  filter = filter and string.lower(filter) or nil
  for name, b in pairs(self:DB().banks) do
    if (not b.guild or b.guild == g) and (not alt or alt == name) then
      for k, n in pairs(b.items or {}) do
        local e = byKey[k]
        if not e then
          local id, suffix = GB.unkey(k)
          e = { key = k, id = id, suffix = suffix, count = 0, alts = {} }
          byKey[k] = e
        end
        e.count = e.count + n
        e.alts[name] = (e.alts[name] or 0) + n
      end
    end
  end
  local out = {}
  for _, e in pairs(byKey) do
    e.name = GB.nameOf(e.id, e.suffix)
    if not filter or filter == "" or string.find(string.lower(e.name), filter, 1, true) then table.insert(out, e) end
  end
  table.sort(out, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
  end)
  return out
end

-- the guild bank as one list: the vault and the bank alts, each item once,
-- with where it is (e.vault: the vault's count; e.alts: each alt's).
-- from: nil (everywhere), GB.VAULT (the vault only) or a bank alt's name
function GB:BankStock(filter, from)
  local byKey, out = {}, {}
  if from ~= GB.VAULT then
    for _, e in ipairs(self:Stock(filter, from)) do
      e.vault = 0
      byKey[e.key] = e
      table.insert(out, e)
    end
  end
  if not from or from == GB.VAULT then
    for _, v in ipairs((self:VaultStock(filter))) do
      local e = byKey[v.key]
      if not e then
        e = { key = v.key, id = v.id, suffix = v.suffix, name = v.name, count = 0, alts = {}, vault = 0 }
        byKey[v.key] = e
        table.insert(out, e)
      end
      e.vault = e.vault + v.count
      e.count = e.count + v.count
    end
  end
  table.sort(out, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
  end)
  return out
end

-- where to ask for an item: the place with the most of it
function GB.bestSource(e)
  local best, from = e.vault or 0, (e.vault or 0) > 0 and GB.VAULT or nil
  for name, n in pairs(e.alts or {}) do
    if n > best or (n == best and from and from ~= GB.VAULT and name < from) then best, from = n, name end
  end
  return from
end

---------------------------------------------------------------------------
-- Requests
---------------------------------------------------------------------------
GB.VAULT = "Guild vault" -- a request's "from" when it is for the guild bank itself
function GB:Request(id, suffix, qty, alt, note)
  qty = math.max(1, math.floor(tonumber(qty) or 1))
  if not (id and alt) then return nil, "Pick an item." end
  note = string.sub(string.gsub(note or "", "[;~|%%]", ""), 1, 60)
  local rid = me() .. "-" .. time() .. "-" .. math.random(100, 999)
  self:DB().requests[rid] = { id = rid, item = GB.key(id, suffix), qty = qty, alt = alt, by = me(),
    status = "pending", at = time(), note = note, guild = self:GuildKey() }
  self:Send(string.format("K;%s;%s;%d;%s;%s", rid, GB.key(id, suffix), qty, alt, note))
  say(string.format("Asked the guild bank for %dx %s.", qty, GB.nameOf(id, suffix)))
  self:Changed()
  return rid
end

-- seen running BoW-EPGP (the guild's version list, tools.lua)
function GB:HasAddon(name)
  return type(sepgp_versions) == "table" and sepgp_versions[name] ~= nil
end

-- online now, by the guild roster (a whisper to someone offline only fails)
function GB:Online(name)
  local idx = sepgp and sepgp.guildIndex and sepgp:guildIndex(name)
  if not idx then return true end  -- not in the roster we know: try anyway
  local online = select9(GetGuildRosterInfo(idx))
  return online and true or false
end

function GB:Answer(rid, status)
  if not admin() then return nil, "Only officers answer requests." end
  local r = self:DB().requests[rid]
  if not r then return nil, "No such request." end
  if r.status == "cancelled" then return nil, r.by .. " cancelled that request." end
  r.status, r.by2, r.at2 = status, me(), time()
  self:Send("A;" .. rid .. ";" .. status)
  -- the addon tells its own users; a whisper only for those without it
  if r.by ~= me() and status ~= "done" and not GB:HasAddon(r.by) and GB:Online(r.by) then
    local id, suffix = GB.unkey(r.item)
    SendChatMessage(string.format("[BoW-EPGP] Your guild bank request for %dx %s was %s.", r.qty, GB.nameOf(id, suffix), status),
      "WHISPER", nil, r.by)
  end
  self:Changed()
  return true
end

-- the requester takes back a request nobody answered yet
function GB:Cancel(rid)
  local r = self:DB().requests[rid]
  if not r then return nil, "No such request." end
  if r.by ~= me() then return nil, "Only " .. (r.by or "?") .. " can cancel that request." end
  if r.status ~= "pending" then return nil, "An officer already answered it." end
  r.status, r.by2, r.at2 = "cancelled", me(), time()
  self:Send("C;" .. rid)
  self:Changed()
  return true
end

-- requests of this guild, pending first, then newest; answered ones go after
-- 30 days, and ones no officer answered after 60 (the requester is told)
local PENDING_DAYS = 60
GB.PENDING_DAYS = PENDING_DAYS
function GB:Requests()
  local out, g, cut = {}, self:GuildKey(), time() - 30 * 86400
  local stale = time() - PENDING_DAYS * 86400
  for rid, r in pairs(self:DB().requests) do
    if r.status ~= "pending" and (r.at or 0) < cut then self:DB().requests[rid] = nil
    elseif r.status == "pending" and (r.at or 0) < stale then
      self:DB().requests[rid] = nil
      if r.by == me() and (not r.guild or r.guild == g) then
        local id, suffix = GB.unkey(r.item)
        say(string.format("Your guild bank request for %dx %s was taken off the list: no officer answered it in %d days.",
          r.qty or 1, GB.nameOf(id, suffix), PENDING_DAYS))
      end
    elseif not r.guild or r.guild == g then table.insert(out, r) end
  end
  table.sort(out, function(a, b)
    local pa, pb = a.status == "pending", b.status == "pending"
    if pa ~= pb then return pa end
    return (a.at or 0) > (b.at or 0)
  end)
  return out
end

---------------------------------------------------------------------------
-- The bank's boards: for sale (price) and wanted (reward)
---------------------------------------------------------------------------
function GB:Post(kind, id, suffix, qty, price)
  if not admin() then return nil, "Only officers post to the bank's boards." end
  if kind ~= "sell" and kind ~= "want" then return nil, "?" end
  if not id then return nil, "Shift+click an item into the box first." end
  qty = math.max(1, math.floor(tonumber(qty) or 1))
  price = math.max(0, math.floor(tonumber(price) or 0))
  local eid = me() .. "-" .. time() .. "-" .. math.random(100, 999)
  self:DB().board[eid] = { id = eid, kind = kind, item = GB.key(id, suffix), qty = qty, price = price, by = me(),
    at = time(), guild = self:GuildKey() }
  self:Send(string.format("M;%s;%s;%s;%d;%d", kind, eid, GB.key(id, suffix), qty, price))
  self:Changed()
  return eid
end

function GB:TakeDown(eid)
  local e = self:DB().board[eid]
  if not e then return end
  if e.by ~= me() then return nil, "Only " .. e.by .. " can take that down." end
  self:DB().board[eid] = nil
  self:DB().gone[eid] = time()
  self:Send("X;" .. eid)
  self:Changed()
  return true
end

function GB:Board(kind)
  local out, g = {}, self:GuildKey()
  for _, e in pairs(self:DB().board) do
    if e.kind == kind and (not e.guild or e.guild == g) then table.insert(out, e) end
  end
  table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
  return out
end

---------------------------------------------------------------------------
-- Turtle WoW's guild bank (the vault)
---------------------------------------------------------------------------
local function turtle() return type(GuildBank) == "table" and type(GuildBank.items) == "table" end
GB.HasVault = turtle

-- the item id of a vault slot's entry: a number, or the first number in a
-- string ("13445", "13445:0:0:0", "item:13445:...") or in its link
local function idOf(it)
  if type(it) ~= "table" then return nil end
  for _, f in ipairs({ "itemID", "itemId", "id", "link", "itemLink" }) do
    local v = it[f]
    -- (Turtle leaves an emptied slot as itemID 0, count 0)
    local n = tonumber(v)
    if not n and type(v) == "string" then
      local _, _, d = string.find(v, "item:(%d+)")
      if not d then _, _, d = string.find(v, "(%d+)") end
      n = tonumber(d)
    end
    if n then
      if n > 0 then return n end
      return nil
    end
  end
end
GB.vaultId = idOf
-- Shift+click on a vault slot (Turtle's GuildBankFrameItem<n> buttons call
-- the global GuildBankSlot_OnClick) while one of our item boxes is shown:
-- the slot goes to our page instead (GB.onVaultShiftClick); otherwise the
-- game's own click runs as usual.
function GB:HookVault()
  if self.vaultHooked or type(GuildBankSlot_OnClick) ~= "function" then return end
  self.vaultHooked = true
  local orig = GuildBankSlot_OnClick
  GuildBankSlot_OnClick = function(button)
    if button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown() and GB.onVaultShiftClick then
      local id = this and this.GetID and this:GetID()
      local fr = id and getglobal("GuildBankFrameItem" .. id)
      local tab = GuildBank and GuildBank.currentTab or 1
      local it = fr and GB:VaultItem(tab, fr.slot or id)
      local link
      if it then
        link = GB.linkOf(idOf(it), tonumber(it.randomProperty) or 0)
      end
      if fr and GB.onVaultShiftClick(tab, fr.slot or id, link, it and (tonumber(it.count) or 1)) then return end
    end
    return orig(button)
  end
end

-- the vault entry in a tab's slot, or nil
function GB:VaultItem(tab, slot)
  if not turtle() then return nil end
  local t = GuildBank.items[tab]
  local it = type(t) == "table" and (t[slot] or t[tostring(slot)]) or nil
  if idOf(it) then return it end
end

function GB:VaultOpen()
  return turtle() and GuildBankFrame and GuildBankFrame.IsVisible and GuildBankFrame:IsVisible() and true or false
end

function GB:VaultTabs()
  local out = {}
  if not turtle() then return out end
  local n = (GuildBank.tabs and tonumber(GuildBank.tabs.numTabs)) or VAULT_TABS
  for t = 1, math.min(n, VAULT_TABS) do
    local info = GuildBank.tabs and GuildBank.tabs.info and GuildBank.tabs.info[t]
    table.insert(out, { tab = t, name = (info and info.name) or ("Tab " .. t) })
  end
  return out
end

-- read the open vault: totals per item and tab names; officers send it on
function GB:ReadVault()
  if not turtle() then return end
  local items, tabs = {}, {}
  for _, t in ipairs(self:VaultTabs()) do
    tabs[t.tab] = t.name
    for _, it in pairs(GuildBank.items[t.tab] or {}) do
      local id = idOf(it)
      if id then
        local k = GB.key(id, tonumber(it.randomProperty) or 0)
        items[k] = (items[k] or 0) + (tonumber(it.count) or 1)
      end
    end
  end
  if next(items) == nil then return end
  local d = self:DB()
  local now = time()
  -- its gold, as Turtle's guild bank window has it (once the server said)
  local gold = tonumber(GuildBank.money)
  if gold and gold <= 0 then gold = d.vault and d.vault.gold or nil end
  local sig = GB.pack(items, gold or 0, 0)
  d.vault = { items = items, tabs = tabs, at = now, by = me(), guild = self:GuildKey(), gold = gold }
  if admin() and sig ~= self.lastVault then
    self.lastVault = sig
    self:SendParts("V", GB.pack(items, gold or 0, now))
  end
  self:Changed()
end

function GB:VaultStock(filter)
  local v = self:DB().vault
  if not v or (v.guild and v.guild ~= self:GuildKey()) then return {}, nil end
  local out = {}
  filter = filter and string.lower(filter) or nil
  for k, n in pairs(v.items or {}) do
    local id, suffix = GB.unkey(k)
    local name = GB.nameOf(id, suffix)
    if not filter or filter == "" or string.find(string.lower(name), filter, 1, true) then
      table.insert(out, { key = k, id = id, suffix = suffix, count = n, name = name })
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out, v
end

-- a template slot: { itemID, itemLink, count } (the guild bank window's
-- editor writes these too); older ones had only id
function GB.normEntry(w)
  if type(w) ~= "table" then return nil end
  local id = tonumber(w.itemID) or tonumber(w.id)
  if not id and w.itemLink then local _, _, d = string.find(w.itemLink, "item:(%d+)") id = tonumber(d) end
  if not id then return nil end
  w.itemID, w.id = id, nil
  w.count = math.max(1, math.floor(tonumber(w.count) or 1))
  if not w.itemLink then w.itemLink = (GB.linkOf(id)) end
  return w
end
function GB.entry(id, count) return GB.normEntry({ itemID = id, count = count }) end

-- templates: what each vault slot should hold, per guild and tab
function GB:Template(tab)
  local g = self:GuildKey() or "?"
  local d = self:DB().templates
  d[g] = d[g] or { tabs = {}, active = {} }
  d[g].tabs[tab] = d[g].tabs[tab] or {}
  return d[g].tabs[tab], d[g]
end

function GB:IsActive(tab)
  local _, all = self:Template(tab)
  return all.active[tab] and true or false
end

function GB:SetActive(tab, on)
  local _, all = self:Template(tab)
  all.active[tab] = on and true or nil
  self:Changed()
end

-- the slots of a tab's template: { {slot, id, count} } by slot
function GB:TemplateRows(tab)
  local t = self:Template(tab)
  local out = {}
  for slot, w in pairs(t) do
    -- (a slot copied without an item id, by an older version, is dropped)
    if GB.normEntry(w) then
      table.insert(out, { slot = tonumber(slot) or slot, id = w.itemID, count = w.count })
    else
      t[slot] = nil
    end
  end
  table.sort(out, function(a, b) return a.slot < b.slot end)
  return out
end

function GB:SetSlot(tab, slot, id, count)
  slot = tonumber(slot)
  if not (slot and slot >= 1 and slot <= VAULT_SLOTS) then return nil, "A slot is 1 to " .. VAULT_SLOTS .. "." end
  local t = self:Template(tab)
  if not id then t[slot] = nil
  else t[slot] = GB.entry(id, count) end
  self:Changed()
  return true
end

-- the first slot of the tab neither in the template nor holding something else
function GB:FreeSlot(tab)
  local t = self:Template(tab)
  for s = 1, VAULT_SLOTS do
    if not t[s] then
      if not self:VaultItem(tab, s) then return s end
    end
  end
end

-- the open vault's tab as its template: every slot, the count in it now
function GB:CopyLayout(tab)
  if not self:VaultOpen() then return nil, "Open the guild bank first." end
  local t = self:Template(tab)
  local n = 0
  for s = 1, VAULT_SLOTS do
    local it = self:VaultItem(tab, s)
    if it then
      t[s] = GB.entry(idOf(it), tonumber(it.count) or 1)
      n = n + 1
    end
  end
  self:Changed()
  return n
end

-- what's short: { {tab, slot, id, want, have, need, wrong} }
function GB:Shortfall()
  local out = {}
  if not turtle() then return out end
  for _, t in ipairs(self:VaultTabs()) do
    if self:IsActive(t.tab) then
      for _, r in ipairs(self:TemplateRows(t.tab)) do
        local it = self:VaultItem(t.tab, r.slot)
        local have = (it and idOf(it) == r.id) and (tonumber(it.count) or 1) or 0
        local wrong = it and idOf(it) ~= r.id
        if have < r.count then
          table.insert(out, { tab = t.tab, slot = r.slot, id = r.id, want = r.count, have = have,
            need = r.count - have, wrong = wrong and true or nil })
        end
      end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- Restock: one deposit at a time, each waiting for the vault to show it
---------------------------------------------------------------------------
local BANK_BAGS = { -1, 5, 6, 7, 8, 9, 10 }

-- my unbound stacks of an item: { {bag, slot, count} }, bags first
local function stacks(id, bags)
  local out = {}
  for _, b in ipairs(bags) do
    for s = 1, (GetContainerNumSlots(b) or 0) do
      local link = GetContainerItemLink(b, s)
      local lid = link and GB.parseLink(link)
      if lid == id then
        local _, n, locked = GetContainerItemInfo(b, s)
        if not locked then table.insert(out, { bag = b, slot = s, count = (n and n > 0) and n or 1 }) end
      end
    end
  end
  return out
end

local function emptyBagSlot()
  for b = 0, 4 do
    for s = 1, (GetContainerNumSlots(b) or 0) do
      if not GetContainerItemLink(b, s) then return b, s end
    end
  end
end

function GB:Restock()
  if not self:VaultOpen() then return nil, "Open the guild bank first." end
  if self.restock then return nil, "Already restocking." end
  local jobs, skipped = {}, 0
  for _, s in ipairs(self:Shortfall()) do
    if s.wrong then skipped = skipped + 1 else table.insert(jobs, s) end
  end
  if table.getn(jobs) == 0 then
    return nil, skipped > 0 and (skipped .. " template slot(s) hold another item: move it first.") or "Nothing to restock."
  end
  self.restock = { jobs = jobs, missing = {}, skipped = skipped, wait = nil, done = 0 }
  self.frame:Show()
  self:Changed()
  return true
end

function GB:StopRestock(why)
  local r = self.restock
  if not r then return end
  self.restock = nil
  local short = {}
  for id, n in pairs(r.missing) do table.insert(short, n .. "x " .. GB.nameOf(id)) end
  if why then say("Restock stopped: " .. why)
  elseif table.getn(short) > 0 then say("Restock done (" .. r.done .. " deposits). Not enough of: " .. table.concat(short, ", "))
  else say("Restock done: " .. r.done .. " deposits.") end
  if r.skipped > 0 then say(r.skipped .. " slot(s) hold another item and were left alone.") end
  self:Changed()
end

local function vaultCount(tab, slot, id)
  local it = GuildBank.items[tab] and GuildBank.items[tab][slot]
  if idOf(it) == id then return tonumber(it.count) or 1 end
  return 0
end

-- one step: called from OnUpdate
function GB:RestockStep()
  local r = self.restock
  if not r then return end
  if not self:VaultOpen() then return self:StopRestock("the guild bank was closed.") end
  local now = GetTime()
  if r.wait then
    -- the last action shows (the slot grew, or the item reached the bag), or
    -- 3 seconds passed: on with the next
    local w = r.wait
    local shown
    if w.kind == "deposit" then shown = vaultCount(w.tab, w.slot, w.id) > w.before
    else shown = GetContainerItemLink(w.bag, w.slot) ~= nil end
    if not shown and now - w.at < 3 then return end
    if shown and w.kind == "deposit" then r.done = r.done + 1 end
    r.wait = nil
  end
  local job = r.jobs[1]
  if not job then return self:StopRestock() end
  local need = job.want - vaultCount(job.tab, job.slot, job.id)
  if need <= 0 then table.remove(r.jobs, 1) return end
  local inBags = stacks(job.id, { 0, 1, 2, 3, 4 })
  if table.getn(inBags) > 0 then
    local s = inBags[1]
    local n = math.min(need, s.count)
    if GuildBank.currentTab ~= job.tab and GuildBankFrameTab_OnClick then pcall(GuildBankFrameTab_OnClick, job.tab) end
    r.wait = { kind = "deposit", tab = job.tab, slot = job.slot, id = job.id, before = vaultCount(job.tab, job.slot, job.id), at = now }
    GuildBank:Send(string.format("DepositItem:%d:%d:%d:%d:%d", s.bag, s.slot, job.tab, job.slot, n))
    return
  end
  -- none in the bags: from the bank, if it's open, into an empty bag slot
  local inBank = self:BankLoaded() and BankFrame and BankFrame:IsVisible() and stacks(job.id, BANK_BAGS) or {}
  local eb, es = emptyBagSlot()
  if table.getn(inBank) > 0 and eb then
    local s = inBank[1]
    if CursorHasItem and CursorHasItem() then return self:StopRestock("something is on the cursor.") end
    PickupContainerItem(s.bag, s.slot)
    PickupContainerItem(eb, es)
    r.wait = { kind = "move", bag = eb, slot = es, at = now }
    return
  end
  r.missing[job.id] = (r.missing[job.id] or 0) + need
  table.remove(r.jobs, 1)
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local parts = {}
local function gather(key, i, n, part)
  i, n = tonumber(i), tonumber(n)
  if not (i and n) or n < 1 or n > 400 then return end
  if i == 1 or not parts[key] or parts[key].n ~= n then parts[key] = { n = n, got = {} } end
  parts[key].got[i] = part
  for j = 1, n do if not parts[key].got[j] then return end end
  local all = table.concat(parts[key].got, "", 1, n)
  parts[key] = nil
  return all
end

local function officer(sender)
  return sepgp and sepgp.isOfficerSender and sepgp:isOfficerSender(sender) and true or false
end

function GB:OnMessage(msg, sender)
  local _, _, cmd, rest = string.find(msg, "^(%u);?(.*)$")
  if not cmd then return end
  local d = self:DB()
  local g = self:GuildKey()
  if cmd == "S" or cmd == "R" then
    local _, _, alt, i, n, part = string.find(rest, "^([^;]+);(%d+);(%d+);(.*)$")
    if not alt then return end
    -- a character only sends its own stock; anyone may pass on an alt's
    if cmd == "S" and alt ~= sender then return end
    local all = gather(cmd .. alt .. sender, i, n, part)
    if not all then return end
    local t, gold, items = GB.unpack(all)
    if not t then return end
    -- forgotten: an old copy passed on doesn't bring it back (the alt itself can)
    if cmd == "R" and d.forgot[alt] and t <= d.forgot[alt] then return end
    if cmd == "S" then d.forgot[alt] = nil end
    self.answered = self.answered or {}
    self.answered[alt] = GetTime()
    local old = d.banks[alt]
    if cmd == "S" or not old or (old.at or 0) < t then
      d.banks[alt] = { items = items, gold = gold, at = t, guild = g, relayedBy = cmd == "R" and sender or nil }
      self:Changed()
    end
  elseif cmd == "V" then
    if not officer(sender) then return end
    local _, _, i, n, part = string.find(rest, "^(%d+);(%d+);(.*)$")
    local all = i and gather("V" .. sender, i, n, part)
    if not all then return end
    local t, gold, items = GB.unpack(all)
    if t and (not d.vault or (d.vault.at or 0) < t) then
      d.vault = { items = items, tabs = {}, at = t, by = sender, guild = g, gold = (gold and gold > 0) and gold or nil }
      self:Changed()
    end
  elseif cmd == "F" then
    if rest == sender or officer(sender) then
      d.banks[rest] = nil
      d.forgot[rest] = time()
      self:Changed()
    end
  elseif cmd == "Q" then
    local now = time()
    if self:IsBankAlt() and now - (self.lastAnswer or 0) >= COOLDOWN then
      self.lastAnswer = now
      self.lastSig = nil
      self:Scan()
    end
    -- other alts: pass on my copy if nobody answers for them soon
    self.relays = self.relays or {}
    local t0 = GetTime()
    for alt, b in pairs(d.banks) do
      if alt ~= me() and b.guild == g then
        table.insert(self.relays, { alt = alt, at = t0 + RELAY_WAIT + math.random(0, RELAY_JITTER * 10) / 10, asked = t0 })
      end
    end
    -- officers send the vault
    if admin() and now - (self.lastBoards or 0) >= COOLDOWN then
      self.lastBoards = now
      if d.vault and d.vault.guild == g then self:SendParts("V", GB.pack(d.vault.items, 0, d.vault.at)) end
    end
    -- requests and the boards as I know them: officers a moment later, anyone
    -- else a while later, and then only if no officer did
    if now - (self.lastSync or 0) >= COOLDOWN and not self.syncAt then
      self.syncAt = GetTime() + (admin() and (1 + math.random(0, 30) / 10) or (6 + math.random(0, 50) / 10))
      self.syncSeen, self.syncGot = nil, {}
    end
    self.frame:Show()
  elseif cmd == "K" then
    local _, _, rid, item, qty, alt, note = string.find(rest, "^([^;]+);(%d+:%-?%d+);(%d+);([^;]+);(.*)$")
    if not rid or d.requests[rid] then return end
    d.requests[rid] = { id = rid, item = item, qty = tonumber(qty), alt = alt, by = sender, status = "pending",
      at = time(), note = string.sub(note or "", 1, 60), guild = g }
    if admin() then
      local id, suffix = GB.unkey(item)
      say(string.format("%s asks the guild bank for %sx %s (%s).", sender, qty, GB.nameOf(id, suffix), alt))
    end
    self:Changed()
  elseif cmd == "A" then
    if not officer(sender) then return end
    local _, _, rid, status = string.find(rest, "^([^;]+);(%a+)$")
    local r = rid and d.requests[rid]
    if r and r.status ~= "cancelled" and (status == "approved" or status == "denied" or status == "done") then
      r.status, r.by2, r.at2 = status, sender, time()
      if r.by == me() and status ~= "done" then
        local id, suffix = GB.unkey(r.item)
        say(string.format("Your guild bank request for %dx %s was %s by %s.", r.qty or 1, GB.nameOf(id, suffix), status, sender))
      end
      self:Changed()
    end
  elseif cmd == "C" then
    local r = d.requests[rest]
    if r and r.by == sender and r.status == "pending" then
      r.status, r.by2, r.at2 = "cancelled", sender, time()
      self:Changed()
    end
  elseif cmd == "M" then
    if not officer(sender) then return end
    local _, _, kind, eid, item, qty, price = string.find(rest, "^(%a+);([^;]+);(%d+:%-?%d+);(%d+);(%d+)$")
    if not kind or (kind ~= "sell" and kind ~= "want") or d.gone[eid] then return end
    d.board[eid] = { id = eid, kind = kind, item = item, qty = tonumber(qty), price = tonumber(price), by = sender,
      at = d.board[eid] and d.board[eid].at or time(), guild = g }
    self:Changed()
  elseif cmd == "X" then
    local e = d.board[rest]
    if e and e.by == sender then d.board[rest] = nil d.gone[rest] = time() self:Changed() end
  elseif cmd == "W" or cmd == "N" or cmd == "Y" then
    self:Merge(cmd, rest, sender)
  end
end

---------------------------------------------------------------------------
-- Catch-up: requests answered, board entries posted or taken down while
-- someone was offline reach them when they (or the officer) log in
---------------------------------------------------------------------------
local REQ_DAYS, GONE_DAYS, SYNC_MAX = 30, 60, 80

function GB.wireRequest(r)
  return string.format("W;%s;%s;%d;%s;%s;%d;%s;%s;%d;%s", r.id, r.item, r.qty or 1, r.alt or "?", r.by or "?",
    r.at or 0, r.status or "pending", r.by2 or "", r.at2 or 0, r.note or "")
end

function GB:Merge(cmd, rest, sender)
  local d, g = self:DB(), self:GuildKey()
  local key
  if cmd == "W" then
    local _, _, rid, item, qty, alt, by, at, status, by2, at2, note =
      string.find(rest, "^([^;]+);(%d+:%-?%d+);(%d+);([^;]+);([^;]+);(%d+);(%a+);([^;]*);(%d+);(.*)$")
    if not rid then return end
    key = "W" .. rid
    at, at2 = tonumber(at), tonumber(at2)
    if status ~= "pending" and status ~= "approved" and status ~= "denied" and status ~= "done"
      and status ~= "cancelled" then return end
    -- an answer counts only if an officer gave it; a cancel, if the requester did
    if status == "cancelled" then
      if by2 ~= by then status, by2, at2 = "pending", "", 0 end
    elseif status ~= "pending" and not officer(by2) then status, by2, at2 = "pending", "", 0 end
    local r = d.requests[rid]
    if not r then
      if status ~= "pending" and at < time() - REQ_DAYS * 86400 then return end
      if status == "pending" and at < time() - PENDING_DAYS * 86400 then return end
      d.requests[rid] = { id = rid, item = item, qty = tonumber(qty), alt = alt, by = by, status = status,
        at = at, note = string.sub(note or "", 1, 60), guild = g,
        by2 = (by2 ~= "") and by2 or nil, at2 = (at2 > 0) and at2 or nil }
      self:Changed()
    elseif status ~= "pending" and (r.status == "pending" or (r.at2 or 0) < at2) then
      local was = r.status
      r.status, r.by2, r.at2 = status, by2, at2
      if r.by == me() and was == "pending" and status ~= "done" and status ~= "cancelled" then
        local id, suffix = GB.unkey(r.item)
        say(string.format("Your guild bank request for %dx %s was %s by %s.", r.qty or 1, GB.nameOf(id, suffix), status, by2))
      end
      self:Changed()
    end
  elseif cmd == "N" then
    local _, _, by, kind, eid, item, qty, price, at =
      string.find(rest, "^([^;]+);(%a+);([^;]+);(%d+:%-?%d+);(%d+);(%d+);(%d+)$")
    if not by or (kind ~= "sell" and kind ~= "want") then return end
    key = "N" .. eid
    if d.gone[eid] or not officer(by) then return end
    local e = d.board[eid]
    if not e then
      d.board[eid] = { id = eid, kind = kind, item = item, qty = tonumber(qty), price = tonumber(price), by = by,
        at = tonumber(at), guild = g }
      self:Changed()
    end
  elseif cmd == "Y" then
    local _, _, by, eid, at = string.find(rest, "^([^;]+);([^;]+);(%d+)$")
    if not by then return end
    key = "Y" .. eid
    if not (sender == by or officer(sender)) then return end
    if not d.gone[eid] then d.gone[eid] = tonumber(at) end
    local e = d.board[eid]
    if e and e.by == by then d.board[eid] = nil self:Changed() end
  end
  -- someone answered the last Q: what they sent, I needn't
  if key and self.syncGot then self.syncGot[key] = true self.syncSeen = true end
end

-- what to send: everything I know (mine = only what's mine to tell)
function GB:SyncMessages(mine)
  local d, g, out = self:DB(), self:GuildKey(), {}
  local got = self.syncGot or {}
  local cut = time() - REQ_DAYS * 86400
  local pcut = time() - PENDING_DAYS * 86400
  local reqs = {}
  for _, r in pairs(d.requests) do
    if (not r.guild or r.guild == g) and (r.at or 0) >= (r.status == "pending" and pcut or cut)
        and (not mine or r.by == me() or r.by2 == me()) and not got["W" .. r.id] then
      table.insert(reqs, r)
    end
  end
  table.sort(reqs, function(a, b) return (a.at or 0) > (b.at or 0) end)
  for i = 1, math.min(table.getn(reqs), SYNC_MAX) do table.insert(out, GB.wireRequest(reqs[i])) end
  for _, e in pairs(d.board) do
    if (not e.guild or e.guild == g) and (not mine or e.by == me()) and not got["N" .. e.id] then
      table.insert(out, string.format("N;%s;%s;%s;%s;%d;%d;%d", e.by, e.kind, e.id, e.item, e.qty, e.price, e.at or 0))
    end
  end
  local gcut = time() - GONE_DAYS * 86400
  for eid, t in pairs(d.gone) do if t < gcut then d.gone[eid] = nil end end
  if admin() then
    for eid, t in pairs(d.gone) do
      if not got["Y" .. eid] then
        local _, _, by = string.find(eid, "^(.-)%-%d+%-%d+$")
        if by and (not mine or by == me()) then table.insert(out, string.format("Y;%s;%s;%d", by, eid, t)) end
      end
    end
  end
  for alt, t in pairs(d.forgot) do
    if t < time() - GONE_DAYS * 86400 then d.forgot[alt] = nil
    elseif mine and not d.banks[alt] and (admin() or alt == me()) then table.insert(out, "F;" .. alt) end
  end
  return out
end

-- my Q's answer is due: everything, or (someone answered first) what they left out
function GB:SyncNow()
  self.syncAt = nil
  self.lastSync = time()
  local mine = self.syncSeen and not admin()
  for _, m in ipairs(self:SyncMessages(mine)) do self:Send(m) end
  self.syncSeen, self.syncGot = nil, nil
end

-- relays that came due: pass on an alt's stock nobody else answered for
function GB:Relays()
  local now = GetTime()
  local i = 1
  while self.relays and i <= table.getn(self.relays) do
    local r = self.relays[i]
    if now >= r.at then
      table.remove(self.relays, i)
      local b = self:DB().banks[r.alt]
      self.answered = self.answered or {}
      self.relayed = self.relayed or {}
      if b and (self.answered[r.alt] or -1) <= r.asked and now - (self.relayed[r.alt] or 0) >= COOLDOWN then
        self.relayed[r.alt], self.answered[r.alt] = now, now
        self:SendParts("R;" .. r.alt, GB.pack(b.items, b.gold, b.at))
      end
    else
      i = i + 1
    end
  end
end

---------------------------------------------------------------------------
-- Once: what GuildBankViewer and GuildBankster had saved
---------------------------------------------------------------------------
function GB:ImportOld()
  local d = self:DB()
  local n = 0
  if not d.importedGBV and type(GuildBankViewerDB) == "table" then
    d.importedGBV = time()
    for alt, b in pairs(type(GuildBankViewerDB.banks) == "table" and GuildBankViewerDB.banks or {}) do
      if type(b) == "table" and type(b.items) == "table" and not d.banks[alt] then
        local items = {}
        for k, c in pairs(b.items) do
          local _, _, id, suffix = string.find(tostring(k), "^(%d+):?(%-?%d*)$")
          if id and tonumber(c) then items[GB.key(id, tonumber(suffix) or 0)] = tonumber(c) end
        end
        d.banks[alt] = { items = items, gold = tonumber(b.gold) or 0, at = tonumber(b.lastUpdate) or 0,
          guild = b.guild, relayedBy = b.relayedBy }
        n = n + 1
      end
    end
    for rid, t in pairs(type(GuildBankViewerDB.tickets) == "table" and GuildBankViewerDB.tickets or {}) do
      if type(t) == "table" and tonumber(t.itemID) and not d.requests[rid] then
        d.requests[rid] = { id = rid, item = GB.key(tonumber(t.itemID), 0), qty = tonumber(t.qty) or 1, alt = t.altName,
          by = t.requester, status = t.status or "pending", at = tonumber(t.ts) or 0, guild = t.guild }
        n = n + 1
      end
    end
    local function board(src, kind, amountKey, byKey)
      for eid, e in pairs(type(src) == "table" and src or {}) do
        if type(e) == "table" and tonumber(e.itemID) and not d.board[eid] then
          d.board[eid] = { id = eid, kind = kind, item = GB.key(tonumber(e.itemID), 0), qty = tonumber(e.qty) or 1,
            price = tonumber(e[amountKey]) or 0, by = e[byKey], at = tonumber(e.ts) or 0, guild = e.guild }
          n = n + 1
        end
      end
    end
    board(GuildBankViewerDB.listings, "sell", "price", "seller")
    board(GuildBankViewerDB.bounties, "want", "reward", "poster")
  end
  if not self:Char().importedGBV and type(GuildBankViewerCharDB) == "table" then
    self:Char().importedGBV = true
    if GuildBankViewerCharDB.isBankAlt then self:Char().isBank = true end
  end
  if not d.importedGBS and type(GuildBanksterDB) == "table" then
    d.importedGBS = time()
    local g = self:GuildKey()
    local guildName = GetGuildInfo and GetGuildInfo("player")
    local src = guildName and GuildBanksterDB[guildName]
    if g and type(src) == "table" and type(src.templates) == "table" then
      for tab, slots in pairs(src.templates) do
        if tonumber(tab) and type(slots) == "table" then
          local t = self:Template(tonumber(tab))
          for slot, w in pairs(slots) do
            if tonumber(slot) and type(w) == "table" and tonumber(w.itemID) and not t[tonumber(slot)] then
              t[tonumber(slot)] = GB.entry(tonumber(w.itemID), tonumber(w.count) or 1)
              n = n + 1
            end
          end
        end
      end
      for tab, on in pairs(type(src.templateActiveStates) == "table" and src.templateActiveStates or {}) do
        if tonumber(tab) and on then self:SetActive(tonumber(tab), true) end
      end
    end
  end
  return n
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:Hide()
f.t = 0
GB.frame = f
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("BANKFRAME_OPENED")
f:RegisterEvent("BANKFRAME_CLOSED")
f:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
f:RegisterEvent("PLAYERBANKBAGSLOTS_CHANGED")
f:RegisterEvent("BAG_UPDATE")
f:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    if arg1 == GB.PREFIX and arg3 == "GUILD" and arg4 ~= me() then GB:OnMessage(arg2 or "", arg4) end
  elseif event == "PLAYER_ENTERING_WORLD" then
    if not GB.started then
      GB.started = true
      GB:ImportOld()
      GB.askAt = GetTime() + 25
      f:Show()
    end
  elseif GB:IsBankAlt() then
    -- the bank changed: send it a moment later (a few changes, one message)
    if event == "BANKFRAME_OPENED" or GB:BankLoaded() then
      GB.scanAt = GetTime() + (event == "BANKFRAME_OPENED" and 1 or 3)
      f:Show()
    end
  end
end)
f:SetScript("OnUpdate", function()
  local now = GetTime()
  if GB.askAt and now >= GB.askAt then
    GB.askAt = nil
    GB:Send("Q")
    -- and what's mine to tell, for whoever missed it while I was away
    GB.syncGot = nil
    for _, m in ipairs(GB:SyncMessages(true)) do GB:Send(m) end
  end
  if GB.syncAt and now >= GB.syncAt then GB:SyncNow() end
  if GB.scanAt and now >= GB.scanAt then GB.scanAt = nil GB:Scan() end
  GB:Relays()
  if GB.restock then GB:RestockStep() end
  -- the vault: read it while it's open
  if GB:VaultOpen() then
    GB:HookVault()
    GB.vaultT = (GB.vaultT or 0) - (arg1 or 0)
    if GB.vaultT <= 0 then GB.vaultT = 5 GB:ReadVault() end
  end
  f.t = f.t - (arg1 or 0)
  if f.t <= 0 then
    local m = table.remove(queue, 1)
    if m then
      SendAddonMessage(GB.PREFIX, m, "GUILD")
      f.t = 0.25
    end
  end
  if table.getn(queue) == 0 and not GB.askAt and not GB.scanAt and not GB.restock and not GB.syncAt
    and not (GB.relays and table.getn(GB.relays) > 0) and not GB:VaultOpen() then
    f:Hide()
  end
end)
-- the vault sends no event we can use: every 2 s, a look whether it's open
local watch = CreateFrame("Frame")
watch.t = 0
watch:SetScript("OnUpdate", function()
  watch.t = watch.t - (arg1 or 0)
  if watch.t > 0 then return end
  watch.t = 2
  if GB:VaultOpen() and not f:IsShown() then f:Show() end
end)
GB.watch = watch

-- GLOBALS: sepgp, sepgp_gbank, sepgp_gbank_db, sepgp_gbank_char, sepgp_ui, GuildBank, GuildBankFrame, GuildBankFrameTab_OnClick
-- GLOBALS: GuildBankViewerDB, GuildBankViewerCharDB, GuildBanksterDB, BankFrame
