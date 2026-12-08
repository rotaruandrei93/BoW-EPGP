-- softres.lua
-- Soft-reserve (SR) raids: Zul'Gurub, Ruins of Ahn'Qiraj, Lower Karazhan Halls.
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

SR.ZONES = { "Zul'Gurub", "Ruins of Ahn'Qiraj", "Lower Karazhan Halls", "Karazhan" }

local function say(msg) sepgp:defaultPrint(msg) end

---------------------------------------------------------------------------
-- Loot mode
---------------------------------------------------------------------------
function SR:ZoneIsSR(zone)
  zone = zone or (GetRealZoneText and GetRealZoneText()) or ""
  for _, z in ipairs(self.ZONES) do if z == zone then return true end end
  return false
end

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
  if m == "auto" then return now .. " (auto)" end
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

-- Returns the value, or nil and an error.
function SR.decodeJSON(s)
  local pos = 1
  local len = string.len(s)
  local value
  local function ws()
    local _, e = string.find(s, "^[ \n\r\t]*", pos)
    pos = e + 1
  end
  local function err(what) error("JSON: " .. what .. " at " .. pos, 0) end
  local function str()
    pos = pos + 1   -- opening quote
    local parts = {}
    while true do
      local a, b = string.find(s, '^[^"\\]+', pos)
      if a then table.insert(parts, string.sub(s, a, b)) pos = b + 1 end
      local c = string.sub(s, pos, pos)
      if c == '"' then pos = pos + 1 break end
      if c ~= "\\" then err("unterminated string") end
      local e = string.sub(s, pos + 1, pos + 1)
      if e == "u" then
        local hex = string.sub(s, pos + 2, pos + 5)
        local cp = tonumber(hex, 16)
        if not cp then err("bad \\u") end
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
        if string.sub(s, pos, pos) ~= '"' then err("expected key") end
        local k = str()
        ws()
        if string.sub(s, pos, pos) ~= ":" then err("expected :") end
        pos = pos + 1
        t[k] = value()
        ws()
        local d = string.sub(s, pos, pos)
        pos = pos + 1
        if d == "}" then return t end
        if d ~= "," then err("expected , or }") end
      end
    elseif c == "[" then
      pos = pos + 1
      local t = {}
      ws()
      if string.sub(s, pos, pos) == "]" then pos = pos + 1 return t end
      while true do
        table.insert(t, value())
        ws()
        local d = string.sub(s, pos, pos)
        pos = pos + 1
        if d == "]" then return t end
        if d ~= "," then err("expected , or ]") end
      end
    elseif c == '"' then
      return str()
    elseif string.sub(s, pos, pos + 3) == "true" then pos = pos + 4 return true
    elseif string.sub(s, pos, pos + 4) == "false" then pos = pos + 5 return false
    elseif string.sub(s, pos, pos + 3) == "null" then pos = pos + 4 return nil
    else
      local a, b = string.find(s, "^%-?%d+%.?%d*[eE]?[%+%-]?%d*", pos)
      if not a then err("unexpected character") end
      pos = b + 1
      return tonumber(string.sub(s, a, b))
    end
  end
  local okRun, res = pcall(function()
    local v = value()
    ws()
    if pos <= len then err("trailing characters") end
    return v
  end)
  if okRun then return res end
  return nil, res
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

-- Import a raidres.fly.dev export string. Returns true, or nil and why.
function SR:Import(text)
  text = string.gsub(text or "", "%s", "")
  if text == "" then return nil, "Paste the soft-reserve export from raidres.fly.dev first." end
  local raw = SR.decodeBase64(text)
  if not raw or raw == "" then return nil, "That doesn't look like a raidres export (not base64)." end
  local data, e = SR.decodeJSON(raw)
  if type(data) ~= "table" then return nil, "Couldn't read the soft-reserve data. " .. (e or "") end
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

-- who soft-reserved the item: { {name=, rolls=, plus=}, ... } (copies)
function SR:For(item)
  local id = itemId(item)
  local out = {}
  for _, r in ipairs(id and store().items and store().items[id] or {}) do
    table.insert(out, { name = r.name, rolls = r.rolls, plus = r.plus })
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

-- soft-reservers of the item who are in the raid now
function SR:PresentFor(item)
  local here = raidNames()
  local out = {}
  for _, r in ipairs(self:For(item)) do
    if here[r.name] then table.insert(out, r) end
  end
  return out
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
    for _, r in ipairs(list) do
      local label = r.name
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

-- soft-reservers who are not in the raid (only meaningful in a raid)
function SR:Absent()
  local here = raidNames()
  local out = {}
  for name in pairs(store().players or {}) do
    if not here[name] then table.insert(out, name) end
  end
  table.sort(out)
  return out
end

-- /bowepgp mode [auto|sr|epgp]
function SR:Command(v)
  v = string.lower(v or "")
  if v == "" then say("Loot mode: " .. self:ModeText() .. ". /bowepgp mode auto | sr | epgp") return end
  if v ~= "auto" and v ~= "sr" and v ~= "epgp" then say("Usage: /bowepgp mode auto | sr | epgp") return end
  self:SetMode(v)
end

-- GLOBALS: sepgp, sepgp_softres, sepgp_lootmode, sepgp_softresMod, sepgp_prices, sepgp_ui
