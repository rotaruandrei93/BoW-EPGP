-- softres.lua
-- Soft-reserve (SR) raids: Zul'Gurub, Ruins of Ahn'Qiraj, Lower Karazhan Halls.
-- Lower and Upper Karazhan are both in the zone "Tower of Karazhan" but are
-- different raids: Lower is soft-reserve, Upper (Kara40) is EPGP. There the
-- last boss targeted decides; before any boss, a raid of 10 or fewer is
-- taken to be Lower Kara (a 10-player raid).
-- Loot there is rolled for (rolls.lua), not bid on with EP/GP, so in those
-- zones BoW-EPGP switches its EPGP loot handling off (no loot list with GP,
-- no bids, no GP prompts or trade tracking, no boss-kill EP prompt).
--
-- Loot mode (sepgp_lootmode, per character):
--   "auto" (default) = soft-reserve in the zones below, EPGP everywhere else
--   "sr" / "epgp"    = forced, until set back to auto
--
-- Soft-reserves are imported from raidres.fly.dev: its export string is
-- base64 of JSON { metadata, softreserves = { {name, items = { {id, sr_plus} }} },
-- hardreserves = { {id} } }. Stored per character in sepgp_softres.
-- WoW 1.12 / Lua 5.0 compatible.

local SR = {}
sepgp_softresMod = SR

SR.ZONES = { "Zul'Gurub", "Ruins of Ahn'Qiraj" }
SR.KARA = "Tower of Karazhan"
SR.LOWER_KARA_SIZE = 10
SR.LOWER_KARA = {}
for _, n in ipairs({ "Master Blacksmith Rolfen", "Brood Queen Araxxna", "Grizikil", "Clawlord Howlfang",
  "Lord Blackwald II", "Moroes" }) do SR.LOWER_KARA[n] = true end

local function say(msg) sepgp:defaultPrint(msg) end

---------------------------------------------------------------------------
-- Loot mode
---------------------------------------------------------------------------
function SR:ZoneIsSR(zone)
  zone = zone or (GetRealZoneText and GetRealZoneText()) or ""
  for _, z in ipairs(self.ZONES) do if z == zone then return true end end
  if zone == self.KARA then return self:KaraPart() == "lower" end
  return false
end

-- In Tower of Karazhan: "lower" or "upper"
function SR:KaraPart()
  if self.karaSeen then return self.karaSeen end
  return (GetNumRaidMembers() <= self.LOWER_KARA_SIZE) and "lower" or "upper"
end

-- a boss targeted in Tower of Karazhan tells which raid this is
function SR:NoteTarget(name)
  if not name or (GetRealZoneText and GetRealZoneText()) ~= self.KARA then return end
  local part
  if self.LOWER_KARA[name] then part = "lower"
  elseif SEPGP_BOSS_AWARDS and SEPGP_BOSS_AWARDS[name] and SEPGP_BOSS_AWARDS[name].zone == self.KARA then part = "upper" end
  if part and part ~= self.karaSeen then
    local was = sepgp:IsSoftResMode()
    self.karaSeen = part
    if was ~= sepgp:IsSoftResMode() then
      say("Loot mode: " .. (sepgp:IsSoftResMode() and "soft-reserve rolls (Lower Karazhan)" or "EPGP bids (Upper Karazhan)") .. ".")
      if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
    end
  end
end

local kev = CreateFrame("Frame")
kev:RegisterEvent("PLAYER_TARGET_CHANGED")
kev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
kev:SetScript("OnEvent", function()
  if event == "PLAYER_TARGET_CHANGED" then SR:NoteTarget(UnitName("target"))
  elseif (GetRealZoneText and GetRealZoneText()) ~= SR.KARA then SR.karaSeen = nil end
end)

function SR:Mode() return sepgp_lootmode or "auto" end

-- true while loot is rolled for (soft-reserve) instead of bid on with EPGP
function sepgp:IsSoftResMode()
  local m = SR:Mode()
  if m == "sr" then return true end
  if m == "epgp" then return false end
  return SR:ZoneIsSR()
end

function SR:SetMode(m)
  if m ~= "sr" and m ~= "epgp" then m = "auto" end
  sepgp_lootmode = (m ~= "auto") and m or nil
  local now = sepgp:IsSoftResMode() and "soft-reserve rolls" or "EPGP bids"
  local how = (m == "auto") and "automatic by zone" or "set by hand"
  say(string.format("Loot mode: %s (%s).", now, how))
  if sepgp_ui and sepgp_ui.Refresh then sepgp_ui:Refresh() end
end

function SR:ModeText()
  local m = self:Mode()
  local now = sepgp:IsSoftResMode() and "Soft-reserve" or "EPGP"
  if m == "auto" then
    if (GetRealZoneText and GetRealZoneText()) == self.KARA then
      return now .. " (auto, " .. (self:KaraPart() == "lower" and "Lower" or "Upper") .. " Kara)"
    end
    return now .. " (auto)"
  end
  return now .. " (set by hand)"
end

---------------------------------------------------------------------------
-- base64 and JSON (small, Lua 5.0, no bit library)
---------------------------------------------------------------------------
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64V = {}
for i = 1, 64 do B64V[string.sub(B64, i, i)] = i - 1 end

function SR.decodeBase64(s)
  s = string.gsub(s or "", "[^%w%+/=]", "")
  local out, n = {}, 0
  local buf, bits = 0, 0
  for i = 1, string.len(s) do
    local c = string.sub(s, i, i)
    if c == "=" then break end
    local v = B64V[c]
    if not v then return nil end
    buf = buf * 64 + v
    bits = bits + 6
    if bits >= 8 then
      bits = bits - 8
      local p = 2 ^ bits
      local byte = math.floor(buf / p)
      buf = buf - byte * p
      n = n + 1
      out[n] = string.char(byte)
    end
  end
  return table.concat(out)
end

-- code point -> UTF-8 (names with accents come as \uXXXX)
local function utf8(cp)
  if cp < 128 then return string.char(cp) end
  if cp < 2048 then return string.char(192 + math.floor(cp / 64), 128 + math.mod(cp, 64)) end
  return string.char(224 + math.floor(cp / 4096), 128 + math.mod(math.floor(cp / 64), 64), 128 + math.mod(cp, 64))
end

-- Returns the value, or nil and an error. With `allowTrailing`, anything
-- after the first complete value is ignored (text pasted after an export).
-- Never raises a Lua error, not even a caught one: the importer tries several
-- cuts of the pasted text and most of them fail, and some error-catching
-- addons print every error() call, caught or not ("ERROR: JSON: ..." in chat).
function SR.decodeJSON(s, allowTrailing)
  local pos = 1
  local len = string.len(s)
  local failed
  local value
  local function ws()
    local _, e = string.find(s, "^[ \n\r\t]*", pos)
    pos = e + 1
  end
  local function err(what)
    if not failed then failed = "JSON: " .. what .. " at " .. pos end
  end
  local function str()
    pos = pos + 1   -- opening quote
    local parts = {}
    while true do
      local a, b = string.find(s, '^[^"\\]+', pos)
      if a then table.insert(parts, string.sub(s, a, b)) pos = b + 1 end
      local c = string.sub(s, pos, pos)
      if c == '"' then pos = pos + 1 break end
      if c ~= "\\" then err("unterminated string") return end
      local e = string.sub(s, pos + 1, pos + 1)
      if e == "u" then
        local hex = string.sub(s, pos + 2, pos + 5)
        local cp = tonumber(hex, 16)
        if not cp then err("bad \\u") return end
        table.insert(parts, utf8(cp))
        pos = pos + 6
      else
        local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
        table.insert(parts, map[e] or e)
        pos = pos + 2
      end
    end
    return table.concat(parts)
  end
  function value()
    ws()
    local c = string.sub(s, pos, pos)
    if c == "{" then
      pos = pos + 1
      local t = {}
      ws()
      if string.sub(s, pos, pos) == "}" then pos = pos + 1 return t end
      while true do
        ws()
        if string.sub(s, pos, pos) ~= '"' then err("expected key") return end
        local k = str()
        if failed then return end
        ws()
        if string.sub(s, pos, pos) ~= ":" then err("expected :") return end
        pos = pos + 1
        local v = value()
        if failed then return end
        t[k] = v
        ws()
        local d = string.sub(s, pos, pos)
        pos = pos + 1
        if d == "}" then return t end
        if d ~= "," then err("expected , or }") return end
      end
    elseif c == "[" then
      pos = pos + 1
      local t = {}
      ws()
      if string.sub(s, pos, pos) == "]" then pos = pos + 1 return t end
      while true do
        local v = value()
        if failed then return end
        table.insert(t, v)
        ws()
        local d = string.sub(s, pos, pos)
        pos = pos + 1
        if d == "]" then return t end
        if d ~= "," then err("expected , or ]") return end
      end
    elseif c == '"' then
      return str()
    elseif string.sub(s, pos, pos + 3) == "true" then pos = pos + 4 return true
    elseif string.sub(s, pos, pos + 4) == "false" then pos = pos + 5 return false
    elseif string.sub(s, pos, pos + 3) == "null" then pos = pos + 4 return nil
    else
      local a, b = string.find(s, "^%-?%d+%.?%d*[eE]?[%+%-]?%d*", pos)
      if not a then err("unexpected character") return end
      pos = b + 1
      return tonumber(string.sub(s, a, b))
    end
  end
  -- pcall only for the unexpected (e.g. absurdly deep nesting); a plain
  -- parse failure never gets here as an error
  local okv, v = pcall(value)
  if not okv then return nil, "JSON: " .. tostring(v) end
  if not failed and not allowTrailing then
    ws()
    if pos <= len then err("trailing characters") end
  end
  if failed then return nil, failed end
  return v
end

---------------------------------------------------------------------------
-- Soft-reserve data
---------------------------------------------------------------------------
local function store()
  if type(sepgp_softres) ~= "table" then sepgp_softres = {} end
  return sepgp_softres
end

local function properName(s)
  if not s or s == "" then return nil end
  return string.upper(string.sub(s, 1, 1)) .. string.lower(string.sub(s, 2))
end

-- The export as data, or nil and why. The box may hold more than the export:
-- text left from an earlier paste, in front, behind, or around the new paste
-- when it went into the middle of the old text. An export starts with
-- base64 "eyJ" ('{"'), so every such place is tried, the last (newest) first,
-- reading one complete JSON object from there and ignoring what follows.
-- Inner objects of an export also start with "eyJ" sometimes; they're not
-- taken for one because they don't have its top-level keys.
function SR.readExport(text)
  text = string.gsub(text or "", "[^%w%+/=]", "")
  local why
  local function try(t)
    local raw = SR.decodeBase64(t)
    if not raw or raw == "" then why = why or "not base64" return nil end
    local data, e = SR.decodeJSON(raw, true)
    if type(data) == "table" and (data.softreserves or data.hardreserves or data.metadata) then return data end
    why = why or e or "not a soft-reserve export"
  end
  local starts = {}
  local from = 1
  while true do
    local at = string.find(text, "eyJ", from, true)
    if not at then break end
    table.insert(starts, at)
    from = at + 1
  end
  for i = table.getn(starts), 1, -1 do
    local data = try(string.sub(text, starts[i]))
    if data then return data end
  end
  local data = try(text)
  if data then return data end
  return nil, why
end

function SR:Import(text)
  if string.gsub(text or "", "%s", "") == "" then return nil, "Paste the soft-reserve export from raidres.fly.dev first." end
  local data, e = SR.readExport(text)
  if type(data) ~= "table" then
    return nil, "That isn't a whole raidres export (" .. (e or "?") .. "). On raidres.fly.dev copy the export again, click the box, Ctrl+V, then Import."
  end
  local items, players, hr = {}, {}, {}
  for _, entry in ipairs(data.softreserves or {}) do
    local name = properName(entry.name)
    if name then
      players[name] = players[name] or {}
      for _, it in ipairs(entry.items or {}) do
        local id = tonumber(it.id)
        if id then
          items[id] = items[id] or {}
          local found
          for _, r in ipairs(items[id]) do if r.name == name then found = r end end
          if found then
            found.rolls = found.rolls + 1
          else
            table.insert(items[id], { name = name, rolls = 1, plus = tonumber(it.sr_plus) })
          end
          table.insert(players[name], id)
        end
      end
    end
  end
  for _, it in ipairs(data.hardreserves or {}) do
    local id = tonumber(it.id)
    if id then hr[id] = true end
  end
  local s = store()
  s.items, s.players, s.hr = items, players, hr
  s.at = time()
  s.raid = data.metadata and data.metadata.id or nil
  s.instances = data.metadata and data.metadata.instances or nil
  return true
end

function SR:Clear()
  sepgp_softres = {}
end

function SR:HasData()
  local s = store()
  return s.items ~= nil and next(s.players or {}) ~= nil
end

function SR:Info()
  local s = store()
  local n = 0
  for _ in pairs(s.players or {}) do n = n + 1 end
  local zone = s.instances and s.instances[1] or nil
  return { players = n, at = s.at, raid = s.raid, zone = zone }
end

local function itemId(v)
  if type(v) == "number" then return v end
  local _, _, id = string.find(v or "", "item:(%d+)")
  return tonumber(id)
end
SR.itemId = itemId

function SR:IsHardReserved(item)
  local id = itemId(item)
  return id and store().hr and store().hr[id] and true or false
end

-- who soft-reserved the item: { {name=, rolls=, plus=, reserved=}, ... }
-- name is the raider it counts for: a misspelled reservation matched to a
-- raider (below) shows under the raider's name, and reserved holds the
-- name it was reserved under.
function SR:For(item)
  local id = itemId(item)
  local out, by = {}, {}
  local matched = self:Matches()
  for _, r in ipairs(id and store().items and store().items[id] or {}) do
    local m = matched[r.name]
    local name = m and m.name or r.name
    if by[name] then
      by[name].rolls = by[name].rolls + (r.rolls or 1)
    else
      by[name] = { name = name, rolls = r.rolls or 1, plus = r.plus, reserved = m and r.name or nil }
      table.insert(out, by[name])
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- name -> true for everyone in the raid now
local function raidNames()
  local out = {}
  for i = 1, GetNumRaidMembers() do
    local n = GetRaidRosterInfo(i)
    if n then out[n] = true end
  end
  return out
end
SR.raidNames = raidNames

-- soft-reservers of the item who are in the raid now and haven't had theirs;
-- and the names of those who have
function SR:PresentFor(item)
  local here = raidNames()
  local out, had = {}, {}
  local left, spent = self:Left(item)
  for _, r in ipairs(left) do if here[r.name] then table.insert(out, r) end end
  for _, r in ipairs(spent) do if here[r.name] then table.insert(had, r.name) end end
  return out, had
end

---------------------------------------------------------------------------
-- One soft-reserve is good for one copy. An item that drops again in the
-- same raid goes to the soft-reservers who haven't had theirs; with none
-- left it is a free roll.
-- A soft-reserve is spent when its raider receives the item. Won but not
-- handed over yet, it waits (pend), and is spent when another copy beside it
-- is rolled for. The master looter counts; the list is kept and sent to the
-- raid with the main spec +1s (plusone.lua: used, usedFor), so another
-- master looter goes on from it, and it starts again in another raid.
---------------------------------------------------------------------------
SR.pend = {}    -- [item id] = { winners whose copy isn't handed over }
SR.ahead = {}   -- ["Name:id"] = { won=, direct= }: copies counted before chat tells of them

local function me() return sepgp._playerName or UnitName("player") end

-- whose list it is: the sheet (or raidres raid) in use
local function sheetKey()
  local k = string.gsub(tostring(store().raid or ""), "[;:,]", "")
  return k
end

function SR:UsedBy(name, id)
  local O = sepgp_plusOne
  local d = O:DB()
  if not d.used or d.usedFor ~= sheetKey() or O:Old() then return 0 end
  return d.used[name .. ":" .. id] or 0
end

-- the soft-reservers still in line (rolls: what they have left), and those
-- who have had theirs
function SR:Left(item)
  local id = itemId(item)
  local left, spent = {}, {}
  for _, r in ipairs(self:For(item)) do
    local n = (r.rolls or 1) - self:UsedBy(r.name, id)
    if n > 0 then r.rolls = n table.insert(left, r) else table.insert(spent, r) end
  end
  return left, spent
end

-- does this addon count: the master looter's, or with no master loot the
-- raid leader's
function SR:Counts()
  if GetNumRaidMembers() == 0 or not sepgp:IsSoftResMode() then return false end
  return (sepgp:lootMaster() or (IsRaidLeader() and GetLootMethod() ~= "master")) and true or false
end

function SR:Spend(name, id)
  local O = sepgp_plusOne
  local mine
  for _, r in ipairs(self:For(id)) do if r.name == name then mine = r end end
  if not mine then return end
  O:Touch()
  local n = self:UsedBy(name, id)
  if n >= (mine.rolls or 1) then return end
  local d = O:DB()
  if not d.used or d.usedFor ~= sheetKey() then d.used, d.usedFor = {}, sheetKey() end
  d.used[name .. ":" .. id] = n + 1
  O:Changed()
end

local function aheadOf(name, id)
  local k = name .. ":" .. id
  SR.ahead[k] = SR.ahead[k] or { won = 0, direct = 0 }
  return SR.ahead[k]
end

local function spendWon(names, id)
  for _, n in ipairs(names) do
    SR:Spend(n, id)
    local a = aheadOf(n, id)
    a.won = a.won + 1
  end
end

-- a roll finished: its soft-reserve winners. An item that isn't in the open
-- loot window (it is in the bags, to be traded) counts now
function SR:RollWon(link, winners, inLoot)
  local id = itemId(link)
  if not id then return end
  local names = {}
  for _, w in ipairs(winners or {}) do if w.type == "SR" then table.insert(names, w.name) end end
  self.pend[id] = nil
  if table.getn(names) == 0 then return end
  if inLoot then self.pend[id] = names elseif self:Counts() then spendWon(names, id) end
end

-- another roll on the item: with more copies in the loot window than winners
-- waiting it is the next copy, else the same one is rolled again
function SR:NextRoll(link)
  local id = itemId(link)
  local p = id and self.pend[id]
  if not p then return end
  self.pend[id] = nil
  local copies = 0
  for slot = 1, (GetNumLootItems() or 0) do
    if itemId(GetLootSlotLink(slot) or "") == id then copies = copies + 1 end
  end
  if copies > table.getn(p) and self:Counts() then spendWon(p, id) end
end

-- `name` got the item. byMe: given by you just now (chat says it too, after)
function SR:Got(name, link, byMe)
  local id = itemId(link)
  if not (id and name and store().items and store().items[id]) then return end
  -- the winner it was for: whoever got it, or one the master looter took it for
  local p, who = self.pend[id], name
  local function takeWaiting(looter)
    if not p then return end
    local at
    for i, n in ipairs(p) do if n == name then at = i end end
    if not at and name == looter then who = p[1] end
    table.remove(p, at or 1)
    if table.getn(p) == 0 then self.pend[id] = nil end
    return true
  end
  if not self:Counts() then takeWaiting(sepgp_plusOne.Looter()) return end
  local a = aheadOf(name, id)
  if byMe then a.direct = a.direct + 1
  elseif a.direct > 0 then a.direct = a.direct - 1 return end
  if a.won > 0 then a.won = a.won - 1 return end
  if not takeWaiting(me()) and name == me() then
    -- taken by the master looter, nothing rolled: to hand it out, if
    -- someone else is still in line
    for _, r in ipairs((self:PresentFor(id))) do if r.name ~= name then return end end
  end
  self:Spend(who, id)
end

---------------------------------------------------------------------------
-- Name matching: a reservation made under a misspelled name ("Zoe" for
-- "Zoë", "Bobb" for "Bob") counts for the raider it was meant for.
--   * auto: raiders who reserved nothing are compared with reservers who are
--     not in the raid; a close enough name (similarity >= 0.57) is matched,
--     a weaker one (>= 0.4) is only suggested
--   * by hand: SR:Match(reserved, raider), SR:Unmatch(reserved)
---------------------------------------------------------------------------
SR.TOP, SR.LOW = 0.57, 0.4

-- how alike two names are, 0..1 (common pieces, longest first)
function SR.similarity(a, b)
  a, b = string.lower(a or ""), string.lower(b or "")
  local n, m = string.len(a), string.len(b)
  if n == 0 or m == 0 then return 0 end
  if n > m then a, b, n, m = b, a, m, n end
  local score = 0
  local i = n
  while i >= 1 do
    local found = false
    for j = 1, string.len(a) - i + 1 do
      local piece = string.sub(a, j, j + i - 1)
      local at = string.find(b, piece, 1, true)
      if at then
        score = score + (2 * i) * (2 * i)
        a = string.sub(a, 1, j - 1) .. string.sub(a, j + i)
        b = string.sub(b, 1, at - 1) .. string.sub(b, at + i)
        found = true
        break
      end
    end
    -- a piece this long may match again further on; else try shorter
    if not found then i = i - 1 end
    if i > string.len(a) then i = string.len(a) end
  end
  return math.sqrt(score / ((n + m) * (n + m)))
end

-- edits (insert, delete or change one letter) to turn a into b
function SR.levenshtein(a, b)
  a, b = string.lower(a or ""), string.lower(b or "")
  local n, m = string.len(a), string.len(b)
  if n == 0 then return m end
  if m == 0 then return n end
  local prev = {}
  for j = 0, m do prev[j] = j end
  for i = 1, n do
    local cur = { [0] = i }
    local ca = string.byte(a, i)
    for j = 1, m do
      local cost = (ca == string.byte(b, j)) and 0 or 1
      cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
    end
    prev = cur
  end
  return prev[m]
end

-- reserved name -> { name = raider, manual = true | score = similarity },
-- and suggestions too weak to apply: { {reserved=, name=, score=}, ... }
function SR:Matches()
  local s = store()
  local out, used = {}, {}
  for res, raider in pairs(s.manual or {}) do
    out[res] = { name = raider, manual = true }
    used[raider] = true
  end
  local sugg = {}
  if GetNumRaidMembers() == 0 or not s.players then return out, sugg end
  local here = raidNames()
  local free, away = {}, {}
  for n in pairs(here) do
    if not s.players[n] and not used[n] then table.insert(free, n) end
  end
  for n in pairs(s.players) do
    if not here[n] and not out[n] and not (s.noauto and s.noauto[n]) then table.insert(away, n) end
  end
  if table.getn(free) == 0 or table.getn(away) == 0 then return out, sugg end
  local cands = {}
  for _, p in ipairs(free) do
    for _, a in ipairs(away) do
      table.insert(cands, { name = p, reserved = a, lev = SR.levenshtein(p, a), score = SR.similarity(p, a) })
    end
  end
  -- fewest edits first, then the most alike
  table.sort(cands, function(x, y)
    if x.lev ~= y.lev then return x.lev < y.lev end
    if x.score ~= y.score then return x.score > y.score end
    if x.reserved ~= y.reserved then return x.reserved < y.reserved end
    return x.name < y.name
  end)
  local taken, sugg1 = {}, {}
  for _, c in ipairs(cands) do
    if not taken[c.name] and not out[c.reserved] and c.score >= SR.TOP then
      out[c.reserved] = { name = c.name, score = c.score }
      taken[c.name] = true
    end
  end
  local suggested = {}
  for _, c in ipairs(cands) do
    if not taken[c.name] and not out[c.reserved] and not suggested[c.reserved] and c.score >= SR.LOW then
      suggested[c.reserved] = true
      table.insert(sugg, c)
    end
  end
  return out, sugg
end

-- the reservation made as `reserved` counts for `raider`
function SR:Match(reserved, raider)
  reserved, raider = properName(reserved), properName(raider)
  local s = store()
  if not (reserved and raider) then return nil, "Usage: /bowepgp srmatch <reserved name> <raider>" end
  if not (s.players and s.players[reserved]) then return nil, reserved .. " didn't soft-reserve anything." end
  if reserved == raider then return self:Unmatch(reserved) end
  s.manual = s.manual or {}
  s.manual[reserved] = raider
  if s.noauto then s.noauto[reserved] = nil end
  return true
end

-- undo a match (by hand or auto); an auto match isn't made again
function SR:Unmatch(reserved)
  reserved = properName(reserved)
  local s = store()
  if not reserved then return nil end
  if s.manual then s.manual[reserved] = nil end
  s.noauto = s.noauto or {}
  s.noauto[reserved] = true
  return true
end

-- "Bob as Bobb, Zoë as Zoe (auto)" and "Carl as Karl?" for the Soft-res tab
function SR:MatchText()
  local m, sugg = self:Matches()
  local parts = {}
  for res, v in pairs(m) do
    table.insert(parts, string.format("%s as %s%s", v.name, res, v.manual and "" or " (auto)"))
  end
  table.sort(parts)
  local maybe = {}
  for _, c in ipairs(sugg) do table.insert(maybe, string.format("%s as %s?", c.name, c.reserved)) end
  return table.concat(parts, ", "), table.concat(maybe, ", ")
end

-- "A, B [2 rolls] (+10)"
function SR:Names(list)
  local parts = {}
  for _, r in ipairs(list) do
    local s = r.name
    if (r.rolls or 1) > 1 then s = s .. string.format(" [%d rolls]", r.rolls) end
    if r.plus and r.plus > 0 then s = s .. string.format(" (+%d)", r.plus) end
    table.insert(parts, s)
  end
  return table.concat(parts, ", ")
end

-- For the Soft-res tab: one row per soft-reserved item, and who is missing.
function SR:Rows()
  local s = store()
  local here = raidNames()
  local inRaid = GetNumRaidMembers() > 0
  local rows = {}
  for id, list in pairs(s.items or {}) do
    local names = {}
    for _, r in ipairs(self:For(id)) do
      local label = r.name
      if r.reserved then label = label .. " (as " .. r.reserved .. ")" end
      if (r.rolls or 1) > 1 then label = label .. string.format(" x%d", r.rolls) end
      if r.plus and r.plus > 0 then label = label .. string.format(" +%d", r.plus) end
      if inRaid and not here[r.name] then label = "|cff808080" .. label .. "|r" end
      table.insert(names, label)
    end
    table.sort(names)
    table.insert(rows, { id = id, name = (sepgp_prices and sepgp_prices:Name(id)) or GetItemInfo("item:" .. id .. ":0:0:0") or ("Item " .. id),
      who = table.concat(names, ", "), count = table.getn(list) })
  end
  for id in pairs(s.hr or {}) do
    table.insert(rows, { id = id, name = GetItemInfo("item:" .. id .. ":0:0:0") or ("Item " .. id), who = "|cffff8a6aHard-reserved|r", count = 0, hr = true })
  end
  table.sort(rows, function(a, b) return a.name < b.name end)
  return rows
end

-- soft-reservers who are not in the raid and not matched to a raider
function SR:Absent()
  local here = raidNames()
  local matched = self:Matches()
  local out = {}
  for name in pairs(store().players or {}) do
    if not here[name] and not (matched[name] and here[matched[name].name]) then table.insert(out, name) end
  end
  table.sort(out)
  return out
end

---------------------------------------------------------------------------
-- Checks after an import
---------------------------------------------------------------------------
-- the soft-reserves are for another raid than the one you are in?
-- returns the raid they are for, or nil when they match (or can't tell)
function SR:WrongRaid()
  local s = store()
  local zone = (GetRealZoneText and GetRealZoneText()) or ""
  if not (s.instances and s.instances[1]) or not self:ZoneIsSR(zone) then return nil end
  local function same(a, b)
    if a == b then return true end
    -- Lower Karazhan is in the zone Tower of Karazhan
    return string.find(a, "Karazhan", 1, true) and string.find(b, "Karazhan", 1, true) and true or false
  end
  for _, inst in ipairs(s.instances) do
    if type(inst) == "string" and same(inst, zone) then return nil end
  end
  return tostring(s.instances[1])
end

-- raiders who reserved nothing (and aren't matched to a reservation)
function SR:NoReserve()
  local s = store()
  if not s.players then return {} end
  local matched = {}
  for _, m in pairs(self:Matches()) do matched[m.name] = true end
  local out = {}
  for n in pairs(raidNames()) do
    if not s.players[n] and not matched[n] then table.insert(out, n) end
  end
  table.sort(out)
  return out
end

-- whisper raiders who reserved nothing
function SR:Remind()
  local who = self:NoReserve()
  local s = store()
  local id = s.raid and (" Raid ID: " .. s.raid .. ".") or ""
  for _, n in ipairs(who) do
    SendChatMessage("You haven't soft-reserved anything yet on raidres.fly.dev." .. id .. " Reserve before the first boss.", "WHISPER", nil, n)
  end
  return table.getn(who)
end

-- /bowepgp srmatch <reserved> <raider> | /bowepgp srmatch <reserved> (undo)
function SR:MatchCommand(v)
  local _, _, a, b = string.find(v or "", "^%s*(%S+)%s*(%S*)")
  if not a then
    local m, maybe = self:MatchText()
    say("Matched names: " .. (m ~= "" and m or "none") .. (maybe ~= "" and ("  Maybe: " .. maybe) or ""))
    say("/bowepgp srmatch <reserved name> <raider> matches, /bowepgp srmatch <reserved name> undoes it.")
    return
  end
  if b == "" then
    self:Unmatch(a)
    say(properName(a) .. "'s soft-reserves are no longer matched to anyone.")
  else
    local okM, why = self:Match(a, b)
    if okM then say(string.format("%s's soft-reserves now count for %s.", properName(a), properName(b))) else say(why) end
  end
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
end

-- /bowepgp mode [auto|sr|epgp]
function SR:Command(v)
  v = string.lower(v or "")
  if v == "" then say("Loot mode: " .. self:ModeText() .. ". /bowepgp mode auto | sr | epgp") return end
  if v ~= "auto" and v ~= "sr" and v ~= "epgp" then say("Usage: /bowepgp mode auto | sr | epgp") return end
  self:SetMode(v)
end

-- GLOBALS: SEPGP_BOSS_AWARDS
-- GLOBALS: sepgp, sepgp_softres, sepgp_lootmode, sepgp_softresMod, sepgp_prices, sepgp_ui
