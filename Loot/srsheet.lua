-- srsheet.lua
-- Soft-reserves picked in game, with raidres' rules, instead of on
-- raidres.fly.dev (which has no way to be read from the game).
--
-- Anyone in the guild opens a sheet for a raid (SR is for the small raids
-- and pugs, often led by a raider); its opener and the officers manage it: the zone, how many items each raider
-- may reserve (1-3), the SR+ step (each week a raider reserves the same item
-- again and doesn't get it, their roll gets +step), hard-reserved items
-- nobody may reserve, and when it locks. Raiders pick items from the local
-- item list (srdb.lua). The sheet goes round the guild on the addon channel:
-- everyone with BoW-EPGP has every sheet, so the master looter has all picks.
-- "Use for this raid" puts the sheet's picks where the raidres import went
-- (sepgp_softres), so rolls work the same either way.
--
-- Messages (prefix "BoWSR", GUILD), each under 250 characters:
--   P;<sid>;<rev>;<i>;<n>;<part>   a sheet (Lua table text, in parts), sent
--                                  by its opener or an officer when it
--                                  changes (from anyone else: ignored)
--   K;<sid>;<t>;<ids>              your picks (comma-separated item ids)
--   F;<sid>;<t>;<name>;<ids>       a raider's picks, set for them by the
--                                  sheet's opener or an officer (players
--                                  without BoW-EPGP: by hand, or "!sr item"
--                                  whispered to the opener)
--   Q;<sid>:<rev>,...              at login: the sheets I have
--   D;<sid>                        a sheet deleted (its opener or officers)
-- Sheet text is read with sepgp_raidcal.parse, never run.
-- WoW 1.12 / Lua 5.0 compatible.

local SS = {}
sepgp_srsheet = SS
SS.PREFIX = "BoWSR"
local KEEP_DAYS = 120
local PART = 180

local function me() return UnitName("player") end
local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function admin() return sepgp and sepgp._isAdmin and sepgp._isAdmin() and true or false end

function SS:DB()
  if type(sepgp_srsheets) ~= "table" then sepgp_srsheets = {} end
  local d = sepgp_srsheets
  d.sheets = d.sheets or {}
  d.gone = d.gone or {}
  return d
end

---------------------------------------------------------------------------
-- The item list (srdb.lua)
---------------------------------------------------------------------------
function SS:Raids()
  return SEPGP_SRDB or {}
end

function SS:Raid(short)
  for _, r in ipairs(self:Raids()) do if r.short == short then return r end end
end

-- the raid's items: { {id=, boss=}, ... } in boss order, and a set of ids
function SS:Items(short)
  local r = self:Raid(short)
  local out, set = {}, {}
  if not r then return out, set end
  for _, b in ipairs(r.bosses or {}) do
    for _, id in ipairs(b.items or {}) do
      if not set[id] then
        set[id] = b.name
        table.insert(out, { id = id, boss = b.name })
      end
    end
  end
  return out, set
end

function SS:ItemName(id)
  local name = GetItemInfo and GetItemInfo(id)
  return name or (SEPGP_SRDB_NAMES and SEPGP_SRDB_NAMES[id]) or ("item " .. tostring(id))
end

-- the item's colour code by its rarity (epic until the game knows the item)
local QUALITY_HEX = { [0] = "|cff9d9d9d", [1] = "|cffffffff", [2] = "|cff1eff00", [3] = "|cff0070dd",
  [4] = "|cffa335ee", [5] = "|cffff8000", [6] = "|cffe6cc80" }
function SS:QualityHex(id)
  local _, _, q = GetItemInfo(id)
  return QUALITY_HEX[tonumber(q) or 4] or QUALITY_HEX[4]
end

local QUALITY_RGB = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 } }
function SS:QualityColor(id)
  local _, _, q = GetItemInfo(id)
  return QUALITY_RGB[tonumber(q) or 4] or QUALITY_RGB[4]
end

function SS:ItemLink(id)
  local name, link, q = GetItemInfo(id)
  if name and link and string.find(link, "|H") then return link end
  local _, _, _, hex = GetItemQualityColor and GetItemQualityColor(q or 4)
  return (hex or "|cffa335ee") .. "|Hitem:" .. id .. ":0:0:0|h[" .. self:ItemName(id) .. "]|h|r"
end

---------------------------------------------------------------------------
-- Sheets
---------------------------------------------------------------------------
-- id, opened by me, for a raid (short name) at raidAt
function SS:New(short, opts)
  local r = self:Raid(short)
  if not r then return nil, "Pick a raid." end
  opts = opts or {}
  local now = time()
  local sheet = {
    id = tostring(now) .. me(),
    raid = short, zone = r.zone, title = opts.title or r.label,
    by = me(), at = now, raidAt = tonumber(opts.raidAt) or now,
    per = math.max(1, math.min(3, tonumber(opts.per) or 1)),
    plus = math.max(0, math.min(50, tonumber(opts.plus) or 10)),
    lockAt = tonumber(opts.lockAt), locked = false,
    hr = {}, picks = {}, won = {},
    eventId = opts.eventId, rev = 1,
  }
  self:DB().sheets[sheet.id] = sheet
  self:Broadcast(sheet)
  self:Changed()
  return sheet
end

function SS:Get(id) return id and self:DB().sheets[id] end

-- may I change this sheet (its rules, lock, hard-reserves, delete it)?
-- Its opener may, whatever their rank, and the officers
function SS:CanManage(s)
  return s and (admin() or (s.by and s.by == me())) and true or false
end
local NOT_YOURS = "Only the sheet's opener or an officer can do that."

-- newest first; old ones dropped
function SS:List()
  local out = {}
  local cut = time() - KEEP_DAYS * 86400
  for id, s in pairs(self:DB().sheets) do
    if (s.raidAt or 0) < cut then self:DB().sheets[id] = nil else table.insert(out, s) end
  end
  table.sort(out, function(a, b)
    if (a.raidAt or 0) ~= (b.raidAt or 0) then return (a.raidAt or 0) > (b.raidAt or 0) end
    return a.id > b.id
  end)
  return out
end

-- the sheet of a Discord raid, if one was opened for it
function SS:ForEvent(eventId)
  if not eventId then return end
  for _, s in pairs(self:DB().sheets) do
    if s.eventId and tostring(s.eventId) == tostring(eventId) then return s end
  end
end

function SS:IsLocked(s)
  if not s then return true end
  if s.locked then return true end
  return s.lockAt and time() >= s.lockAt and true or false
end

-- locked for this player? A late joiner the opener let in (LetPick) picks
-- while it's locked for the rest
SS.LATE_WINDOW = 15 * 60
function SS:IsLockedFor(s, name)
  if not self:IsLocked(s) then return false end
  local u = s.late and s.late[name or me()]
  return not (u and time() < u)
end

-- the sheet's opener (or an officer) lets one player pick on a locked
-- sheet for 15 minutes (they joined late); they're whispered how
function SS:LetPick(s, name)
  if not self:CanManage(s) then return nil, NOT_YOURS end
  name = SS.NameOf(name)
  if not name then return nil, "Who?" end
  s.late = s.late or {}
  s.late[name] = time() + self.LATE_WINDOW
  s.rev = (s.rev or 1) + 1
  self:Broadcast(s)
  self:Changed()
  local whisper = not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref("calWhisper") == false)
  SendChatMessage(string.format("[SR] You can soft-reserve for %s now (15 minutes, %d each) in BoW-EPGP's Soft-res page.%s",
    s.title or s.zone or "the raid", s.per or 1, whisper and " No addon? Whisper me !sr <item>." or ""), "WHISPER", nil, name)
  return true
end

-- officers change a sheet: per, plus, lockAt, locked, title, hr
function SS:Edit(s, changes)
  if not self:CanManage(s) then return nil, NOT_YOURS end
  for k, v in pairs(changes) do
    if k == "per" then s.per = math.max(1, math.min(3, tonumber(v) or s.per))
    elseif k == "plus" then s.plus = math.max(0, math.min(50, tonumber(v) or s.plus))
    elseif k == "lockAt" or k == "locked" or k == "title" or k == "eventId" then s[k] = v end
  end
  s.rev = (s.rev or 1) + 1
  self:Broadcast(s)
  self:Changed()
  return true
end

-- hard-reserve an item (nobody may soft-reserve it); picks of it are dropped
function SS:ToggleHR(s, id)
  if not self:CanManage(s) then return nil, NOT_YOURS end
  s.hr = s.hr or {}
  if s.hr[id] then s.hr[id] = nil else
    s.hr[id] = true
    for _, p in pairs(s.picks or {}) do
      local keep = {}
      for _, x in ipairs(p.ids or {}) do if x ~= id then table.insert(keep, x) end end
      p.ids = keep
    end
  end
  s.rev = (s.rev or 1) + 1
  self:Broadcast(s)
  self:Changed()
  return true
end

function SS:Delete(s)
  if not self:CanManage(s) then return nil, NOT_YOURS end
  self:DB().sheets[s.id] = nil
  self:DB().gone[s.id] = time()
  self:Send("D;" .. s.id, s)
  self:Changed()
  return true
end

-- the item ids a raider reserved on a sheet
function SS:PicksOf(s, name)
  local p = s and s.picks and s.picks[name]
  return (p and p.ids) or {}
end

-- may these be the raider's picks? (nil and why, if not)
function SS:Check(s, ids, anyTime)
  if not s then return nil, "No such sheet." end
  if not anyTime and self:IsLockedFor(s) then return nil, "Soft-reserves for " .. (s.title or "this raid") .. " are locked." end
  if table.getn(ids) > (s.per or 1) then return nil, string.format("You can reserve %d item%s.", s.per, s.per == 1 and "" or "s") end
  local _, set = self:Items(s.raid)
  for _, id in ipairs(ids) do
    if not set[id] then return nil, "That item doesn't drop in " .. (s.zone or "this raid") .. "." end
    if s.hr and s.hr[id] then return nil, self:ItemName(id) .. " is hard-reserved." end
  end
  return true
end

-- "katy" -> "Katy" (a character's name as the game writes it)
function SS.NameOf(n)
  n = string.gsub(n or "", "[%s%p%d]", "")
  if n == "" then return nil end
  return string.upper(string.sub(n, 1, 1)) .. string.lower(string.sub(n, 2))
end

-- set my picks (the whole list) and tell the guild; with name, someone
-- else's (the sheet's opener or an officer, for a player without
-- BoW-EPGP; locked or not)
-- (via: the guildmate a whispered "!sr" came through, see Relay)
function SS:SetPicks(s, ids, name, via)
  local other = name and name ~= me()
  if other and not self:CanManage(s) then return nil, "Only the sheet's opener or an officer can reserve for someone else." end
  local okP, why = self:Check(s, ids, other)
  if not okP then return nil, why end
  local t = time()
  -- a second change in the same second still wins over the first
  local cur = s.picks and s.picks[name or me()]
  if cur and (cur.t or 0) >= t then t = cur.t + 1 end
  s.picks = s.picks or {}
  local list = {}
  for _, id in ipairs(ids) do table.insert(list, tostring(id)) end
  if other then
    s.picks[name] = { ids = ids, t = t, by = me(), via = via }
    self:Send("F;" .. s.id .. ";" .. t .. ";" .. name .. ";" .. table.concat(list, ",") .. (via and (";" .. via) or ""), s)
  else
    s.picks[me()] = { ids = ids, t = t }
    self:Send("K;" .. s.id .. ";" .. t .. ";" .. table.concat(list, ","), s)
  end
  self:Changed()
  return true
end

-- take one item off a raider's picks (the opener or an officer, or yours)
function SS:RemovePick(s, name, id)
  local ids = {}
  for _, x in ipairs(self:PicksOf(s, name)) do if x ~= id then table.insert(ids, x) end end
  return self:SetPicks(s, ids, name ~= me() and name or nil)
end

-- add / remove one item (the picker's click). A second click on a picked
-- item takes it off; with the list full, the oldest pick makes room.
function SS:Toggle(s, id, name)
  local ids = {}
  local had
  if name == me() then name = nil end
  for _, x in ipairs(self:PicksOf(s, name or me())) do
    if x == id and not had then had = true else table.insert(ids, x) end
  end
  if not had then
    if table.getn(ids) >= (s.per or 1) then table.remove(ids, 1) end
    table.insert(ids, id)
  end
  return self:SetPicks(s, ids, name)
end

-- SR+: how many raids in a row (before this one, same raid) the raider
-- reserved this item without getting it, times the step
function SS:Plus(s, name, id)
  if not (s and (s.plus or 0) > 0) then return 0 end
  local before = {}
  for _, o in pairs(self:DB().sheets) do
    if o.raid == s.raid and o.id ~= s.id and (o.raidAt or 0) < (s.raidAt or 0) then table.insert(before, o) end
  end
  table.sort(before, function(a, b) return (a.raidAt or 0) > (b.raidAt or 0) end)
  local n = 0
  for _, o in ipairs(before) do
    local has
    for _, x in ipairs(self:PicksOf(o, name)) do if x == id then has = true end end
    if not has then break end
    if o.won and o.won[name .. ":" .. id] then break end
    n = n + 1
  end
  return n * s.plus
end

-- who reserved what: { [id] = { {name, rolls, plus} } }, { [name] = {ids} }
function SS:Table(s)
  local items, players = {}, {}
  for name, p in pairs(s.picks or {}) do
    if table.getn(p.ids or {}) > 0 then
      players[name] = {}
      for _, id in ipairs(p.ids) do
        if not (s.hr and s.hr[id]) then
          items[id] = items[id] or {}
          local found
          for _, r in ipairs(items[id]) do if r.name == name then found = r end end
          if found then found.rolls = found.rolls + 1
          else
            local plus = self:Plus(s, name, id)
            table.insert(items[id], { name = name, rolls = 1, plus = plus > 0 and plus or nil, via = p.via })
          end
          table.insert(players[name], id)
        end
      end
    end
  end
  return items, players
end

function SS:Count(s)
  local n = 0
  for _, p in pairs(s.picks or {}) do if table.getn(p.ids or {}) > 0 then n = n + 1 end end
  return n
end

-- the master looter rolls from this sheet's picks (where the raidres
-- import goes)
function SS:Apply(s)
  local items, players = self:Table(s)
  local hr = {}
  for id in pairs(s.hr or {}) do hr[id] = true end
  -- names matched by hand stay matched when the same sheet is used again
  local old = type(sepgp_softres) == "table" and sepgp_softres.sheet == s.id and sepgp_softres or {}
  sepgp_softres = { items = items, players = players, hr = hr, at = time(), raid = s.id, sheet = s.id,
    instances = { s.zone }, manual = old.manual, noauto = old.noauto }
  self.applied = s.id
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
  return true
end

-- the sheet in use, if the soft-reserves came from one
function SS:Applied()
  local cur = type(sepgp_softres) == "table" and sepgp_softres.sheet
  return cur and self:Get(cur)
end

-- a soft-reserve roll was won: SR+ for that item starts again next week
function SS:Won(name, item)
  local s = self:Applied()
  local id = sepgp_softresMod and sepgp_softresMod.itemId and sepgp_softresMod.itemId(item)
  if not (s and id and name) then return end
  s.won = s.won or {}
  s.won[name .. ":" .. id] = true
  if self:CanManage(s) then
    s.rev = (s.rev or 1) + 1
    self:Broadcast(s)
  end
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local queue = {}

-- to the guild; with s, also to the raid while it is that raid's sheet
-- (pugs outside the guild get it there)
function SS:Send(msg, s)
  if IsInGuild and IsInGuild() then table.insert(queue, { msg, "GUILD" }) end
  if s and self:Current(s) then table.insert(queue, { msg, "RAID" }) end
  self.frame:Show()
end

-- is s the sheet of the raid I'm in? (in use for the rolls, or for a
-- raid around now)
-- Inside a raid's zone only that raid's sheets count (in Molten Core a
-- Zul'Gurub sheet stays quiet: no reminders, no late-joiner asks, no lock
-- on the first pull); outside, a raid from 3 hours ago to 12 hours from now.
function SS:RaidZoneHere()
  local z = GetRealZoneText and GetRealZoneText() or ""
  for _, r in ipairs(self:Raids()) do if r.zone == z then return z end end
end
function SS:Current(s)
  if not (s and (GetNumRaidMembers() or 0) > 0) then return false end
  local here = self:RaidZoneHere()
  if here and s.zone ~= here then return false end
  if here and self.applied == s.id then return true end
  local d = (s.raidAt or 0) - time()
  return d <= 12 * 3600 and d >= (here and -12 or -3) * 3600
end

-- "Use for this raid": its picks go to the rolls, and the raid gets the
-- sheet (pugs outside the guild, and anyone missing it)
function SS:UseForRaid(s)
  self:Apply(s)
  if (GetNumRaidMembers() or 0) > 0 then self:Broadcast(s) end
  return true
end

-- the sheet I manage for the raid I'm in: the one in use for the rolls,
-- else one for a raid from 12 hours ago to 12 hours from now
function SS:RaidSheet()
  local a = self:Applied()
  if a and self:CanManage(a) and self:Current(a) then return a end
  for _, s in ipairs(self:List()) do
    if self:CanManage(s) and self:Current(s) then return s end
  end
end

-- someone joined the raid after its sheet locked, with nothing reserved:
-- the sheet's opener is asked whether to let them pick (srprompts.lua)
function SS:WatchJoins()
  local n = GetNumRaidMembers() or 0
  if n == 0 then self.roster = nil return end
  local now = {}
  for i = 1, n do
    local name = GetRaidRosterInfo(i)
    if name then now[name] = true end
  end
  local before = self.roster
  self.roster = now
  if not before then return end
  if sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref("srLateAsk") == false then return end
  local s = self:RaidSheet()
  if not (s and self:IsLocked(s)) then return end
  self.lateAsked = self.lateAsked or {}
  for name in pairs(now) do
    if not before[name] and name ~= me() and table.getn(self:PicksOf(s, name)) == 0
        and not (s.late and s.late[name]) and not self.lateAsked[s.id .. name] then
      self.lateAsked[s.id .. name] = true
      if sepgp_srPrompts then sepgp_srPrompts:AskLate(s, name) end
    end
  end
end

-- the raid's sheet goes round when the first boss is pulled: locked
-- (Settings > Calendar), with a line in raid chat
function SS:OnPull()
  local s = self:Applied()
  if not (s and self:CanManage(s) and not self:IsLocked(s) and self:Current(s)) then return end
  if sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref("srAutoLock") == false then return end
  -- once only: unlocked again by hand (a late joiner), the next pulls leave it
  local d = self:DB()
  d.pullLocked = d.pullLocked or {}
  if d.pullLocked[s.id] then return end
  if self:Edit(s, { locked = true }) then
    d.pullLocked[s.id] = true
    SendChatMessage(string.format("[SR] Soft-reserves for %s are locked: the first boss is pulled.", s.title or s.zone or "the raid"), "RAID")
  end
end

-- the rules and where to reserve, in raid chat (party / guild if not in a
-- raid): in BoW-EPGP, with where to get it (whispers stay a quiet last
-- resort: the reminder whisper to those without it mentions them)
function SS:Announce(s)
  local lockText = ""
  if s.lockAt and not s.locked then lockText = " Locks " .. date("%H:%M", s.lockAt) .. "." end
  local chan = ((GetNumRaidMembers() or 0) > 0 and "RAID") or ((GetNumPartyMembers and GetNumPartyMembers() or 0) > 0 and "PARTY") or "GUILD"
  local text = string.format("[SR] %s soft-reserves%s: %d each%s.%s Reserve in BoW-EPGP (Soft-res page). Get it: %s",
    s.title or s.zone or "?", self:IsLocked(s) and " (locked)" or " open",
    s.per or 1, (s.plus or 0) > 0 and (", SR+ " .. s.plus .. " a week") or "", lockText,
    (sepgp_toolsMod and sepgp_toolsMod.URL) or "github.com/rotaruandrei93/BoW-EPGP/releases")
  SendChatMessage(text, chan)
  return text, chan
end

-- what goes round: everything but the local "applied" state
local function wire(s)
  return {
    id = s.id, raid = s.raid, zone = s.zone, title = s.title, by = s.by, at = s.at, raidAt = s.raidAt,
    per = s.per, plus = s.plus, lockAt = s.lockAt, locked = s.locked and true or false,
    hr = s.hr, picks = s.picks, won = s.won, eventId = s.eventId, rev = s.rev, late = s.late,
  }
end

function SS:Broadcast(s)
  local text = sepgp_raidcal.flatten(wire(s))
  local n = math.ceil(string.len(text) / PART)
  for i = 1, n do
    self:Send(string.format("P;%s;%d;%d;%d;%s", s.id, s.rev or 1, i, n, string.sub(text, (i - 1) * PART + 1, i * PART)), s)
  end
end

-- the sheets I have, for others to send me newer ones
function SS:Ask()
  local parts = {}
  for _, s in ipairs(self:List()) do table.insert(parts, s.id .. ":" .. (s.rev or 1)) end
  -- the newest few fit in one message
  local msg = "Q;"
  for _, p in ipairs(parts) do
    if string.len(msg) + string.len(p) + 1 > 240 then break end
    msg = msg .. p .. ","
  end
  self:Send(msg)
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local parts = {}

local function clean(v)
  return type(v) == "string" and string.sub(v, 1, 60) or nil
end

-- merge a sheet received from an officer
function SS:Merge(t, sender)
  if type(t) ~= "table" or type(t.id) ~= "string" then return end
  local d = self:DB()
  if d.gone[t.id] then return end
  local s = d.sheets[t.id]
  local picks = {}
  for name, p in pairs(type(t.picks) == "table" and t.picks or {}) do
    if type(name) == "string" and type(p) == "table" and type(p.ids) == "table" then
      local ids = {}
      for _, id in ipairs(p.ids) do if tonumber(id) then table.insert(ids, tonumber(id)) end end
      picks[name] = { ids = ids, t = tonumber(p.t) or 0, via = clean(p.via) }
    end
  end
  if not s or (tonumber(t.rev) or 0) >= (s.rev or 0) then
    local old = s and s.picks or {}
    -- its opener stays its opener (only an officer's copy can say who it is)
    local by = (s and s.by) or clean(t.by) or sender
    s = {
      id = t.id, raid = clean(t.raid), zone = clean(t.zone), title = clean(t.title), by = by,
      at = tonumber(t.at), raidAt = tonumber(t.raidAt), per = tonumber(t.per) or 1, plus = tonumber(t.plus) or 0,
      lockAt = tonumber(t.lockAt), locked = t.locked == true, eventId = t.eventId and tostring(t.eventId),
      rev = tonumber(t.rev) or 1, hr = {}, won = {}, picks = old,
    }
    for id, v in pairs(type(t.hr) == "table" and t.hr or {}) do if tonumber(id) and v then s.hr[tonumber(id)] = true end end
    for k, v in pairs(type(t.won) == "table" and t.won or {}) do if type(k) == "string" and v then s.won[k] = true end end
    -- late joiners let in: name -> until when
    for k, v in pairs(type(t.late) == "table" and t.late or {}) do
      if type(k) == "string" and tonumber(v) then s.late = s.late or {} s.late[clean(k)] = tonumber(v) end
    end
    d.sheets[s.id] = s
  end
  -- picks: the newer of each raider's
  for name, p in pairs(picks) do
    local mine = s.picks[name]
    if not mine or (p.t or 0) > (mine.t or 0) then s.picks[name] = p end
  end
  self:Changed()
end

-- picks from a guildmate's copy of a sheet I run: the newer of each raider's
function SS:MergePicks(s, t)
  local changed
  s.picks = s.picks or {}
  for name, p in pairs(type(t.picks) == "table" and t.picks or {}) do
    if type(name) == "string" and type(p) == "table" and type(p.ids) == "table" and tonumber(p.t) then
      local ids = {}
      for _, id in ipairs(p.ids) do if tonumber(id) then table.insert(ids, tonumber(id)) end end
      local _, set = self:Items(s.raid)
      local okIds = table.getn(ids) <= (s.per or 1)
      for _, id in ipairs(ids) do if not set[id] or (s.hr and s.hr[id]) then okIds = false end end
      local mine = s.picks[name]
      if okIds and (not mine or tonumber(p.t) > (mine.t or 0)) then
        s.picks[name] = { ids = ids, t = tonumber(p.t), by = clean(p.by), via = clean(p.via) }
        changed = true
      end
    end
  end
  if changed then
    -- (and everyone gets the sheet as I now have it)
    s.rev = (s.rev or 1) + 1
    self:Broadcast(s)
    self:Changed()
  end
end

function SS:InGuild(name)
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers(true)) or 0 do
    if GetGuildRosterInfo(i) == name then return true end
  end
  return false
end

function SS:FromOfficer(sender)
  return sepgp and sepgp.isOfficerSender and sepgp:isOfficerSender(sender) and true or false
end

-- a sheet from sender: theirs (they opened it), or any from an officer; a
-- member passing on someone else's sheet may only send what we don't have
-- yet, or a newer copy that keeps its opener and its rules (a late joiner
-- gets it even with nobody else online)
function SS:MaySend(t, sender)
  if self:FromOfficer(sender) then return true end
  local s = self:DB().sheets[t.id]
  local by = (s and s.by) or t.by
  if by == sender then return true end
  -- someone else's sheet, passed on: never one we have (its opener or an
  -- officer changes it), and its id is its opener's (time .. name)
  -- (an officer's sheet only from an officer: anyone could claim one)
  if s or type(t.by) ~= "string" or self:FromOfficer(t.by) then return false end
  return string.sub(t.id, -string.len(t.by)) == t.by
end

-- passing on a sheet (see Q): after a few seconds, unless someone did
local later = {}
local laterFrame = CreateFrame("Frame")
laterFrame:Hide()
laterFrame:SetScript("OnUpdate", function()
  local now = GetTime()
  local left = false
  for sid, x in pairs(later) do
    if now >= x.at then
      later[sid] = nil
      local s = SS:Get(sid)
      if s then SS:Broadcast(s) end
    else left = true end
  end
  if not left then this:Hide() end
end)
function SS:Later(s)
  if later[s.id] then return end
  later[s.id] = { at = GetTime() + 2 + math.random() * 4, rev = s.rev or 1 }
  laterFrame:Show()
end
function SS:Answered(sid, rev)
  local x = later[sid]
  if x and (rev or 0) >= x.rev then later[sid] = nil end
end
SS.later = later

function SS:OnMessage(msg, sender)
  local _, _, cmd, rest = string.find(msg, "^(%u);(.*)$")
  if not cmd then return end
  local d = self:DB()
  if cmd == "P" then
    local _, _, sid, rev, i, n, part = string.find(rest, "^([^;]+);(%d+);(%d+);(%d+);(.*)$")
    if not sid then return end
    i, n = tonumber(i), tonumber(n)
    if n < 1 or n > 200 then return end
    local key = sender .. "|" .. sid .. "|" .. rev
    if i == 1 then parts[key] = { n = n, got = {} } end
    local p = parts[key]
    if not p or p.n ~= n then return end
    p.got[i] = part
    for j = 1, n do if not p.got[j] then return end end
    parts[key] = nil
    local t = sepgp_raidcal.parse(table.concat(p.got))
    if type(t) == "table" and t.id == sid then
      if self:MaySend(t, sender) then
        self:Merge(t, sender)
      elseif d.sheets[sid] and self:CanManage(d.sheets[sid]) and self:InGuild(sender) then
        -- a guildmate's copy of my sheet: only its picks (made while I
        -- was offline), the newest of each raider's
        self:MergePicks(d.sheets[sid], t)
      end
      -- (someone answered: no need for ours)
      self:Answered(sid, tonumber(rev))
    end
  elseif cmd == "K" then
    local _, _, sid, t, list = string.find(rest, "^([^;]+);(%d+);(.*)$")
    local s = sid and d.sheets[sid]
    if not s then return end
    local ids = {}
    for id in string.gfind(list or "", "(%d+)") do table.insert(ids, tonumber(id)) end
    t = tonumber(t)
    local cur = s.picks and s.picks[sender]
    if cur and (cur.t or 0) >= t then return end
    -- the same rules as when picking, except the lock: a pick made just
    -- before it locked may arrive a moment after
    if table.getn(ids) > (s.per or 1) then return end
    local _, set = self:Items(s.raid)
    for _, id in ipairs(ids) do if not set[id] or (s.hr and s.hr[id]) then return end end
    -- (a late joiner let in picks in their window)
    local late = s.late and s.late[sender]
    if s.lockAt and t > s.lockAt + 60 and not (late and t <= late + 60) then return end
    s.picks = s.picks or {}
    s.picks[sender] = { ids = ids, t = t }
    self:Changed()
  elseif cmd == "F" then
    -- picks set for a raider by the sheet's opener or an officer
    local _, _, sid, t, name, list = string.find(rest, "^([^;]+);(%d+);([^;]+);(.*)$")
    local s = sid and d.sheets[sid]
    if not s or not (self:FromOfficer(sender) or (s.by and s.by == sender)) then return end
    -- "...;ids;Benji": whispered to a guildmate (Relay)
    local _, _, idsPart, via = string.find(list or "", "^([^;]*);(%a+)$")
    if idsPart then list = idsPart end
    local ids = {}
    for id in string.gfind(list or "", "(%d+)") do table.insert(ids, tonumber(id)) end
    t = tonumber(t)
    local cur = s.picks and s.picks[name]
    if cur and (cur.t or 0) >= t then return end
    if table.getn(ids) > (s.per or 1) then return end
    local _, set = self:Items(s.raid)
    for _, id in ipairs(ids) do if not set[id] or (s.hr and s.hr[id]) then return end end
    s.picks = s.picks or {}
    s.picks[name] = { ids = ids, t = t, by = sender, via = via }
    self:Changed()
  elseif cmd == "R" then
    -- a "!sr" whispered to a guildmate (not the sheet's opener): everyone
    -- keeps it until the sheet has it; its opener (or an officer) puts it on
    local _, _, sid, t, name, list = string.find(rest, "^([^;]+);(%d+);([^;]+);(.*)$")
    local s = sid and d.sheets[sid]
    if not s or not SS.NameOf(name) then return end
    -- "...;ids;Benji": the guildmate it was whispered to
    local _, _, idsPart, via = string.find(list or "", "^([^;]*);(%a+)$")
    if idsPart then list = idsPart end
    local ids = {}
    for id in string.gfind(list or "", "(%d+)") do table.insert(ids, tonumber(id)) end
    local r = self:Hold(s, name, ids, tonumber(t), via or sender)
    if r and self:CanManage(s) then self:Take(r) end
  elseif cmd == "Q" then
    -- the asker is missing a sheet, or has an older one: officers and its
    -- opener send it now; anyone else who has it sends it a few seconds
    -- later, if nobody did by then (no officer or opener online)
    if sender == me() then return end
    local theirs = {}
    for sid, rev in string.gfind(rest, "([^:,]+):(%d+)") do theirs[sid] = tonumber(rev) end
    -- the asker runs a sheet we hold whispered reserves for: pass them on
    self:ResendTo(sender)
    -- the asker still has a sheet that was deleted while they were away: an
    -- officer or its opener tells them (once each)
    for sid in pairs(theirs) do
      if d.gone[sid] and (admin() or string.gsub(sid, "^%d+", "") == me()) then self:Send("D;" .. sid) end
    end
    local n = 0
    for _, s in ipairs(self:List()) do
      if n >= 5 then break end
      if not theirs[s.id] or theirs[s.id] < (s.rev or 1) then
        n = n + 1
        if self:CanManage(s) then self:Broadcast(s) else self:Later(s) end
      elseif (s.by == sender or self:FromOfficer(sender)) and not self:CanManage(s)
          and (s.raidAt or 0) >= time() - 86400 and next(s.picks or {}) then
        -- its opener (or an officer) just came online: our copy goes to
        -- them, for the picks made while they were away (one of us sends)
        n = n + 1
        self:Later(s)
      end
    end
  elseif cmd == "D" then
    local s = d.sheets[rest]
    if s and (self:FromOfficer(sender) or (s.by and s.by == sender)) then
      d.sheets[rest] = nil
      d.gone[rest] = time()
      self:Changed()
    end
  end
end

function SS:Changed()
  self:Prune()
  -- the sheet in use for the rolls follows its picks
  local a = self:Applied()
  if a then self:Apply(a) end
  -- "you haven't reserved yet" follows (srprompts.lua)
  if sepgp_srPrompts then sepgp_srPrompts:Soon(1) end
  if sepgp_ui and sepgp_ui.IsShown and (sepgp_ui:IsShown("calendar") or sepgp_ui:IsShown("softres")) then sepgp_ui:RefreshSoon() end
end

---------------------------------------------------------------------------
-- "!sr <item>" whispered to a sheet's opener (or an officer) by a player
-- without BoW-EPGP: reserved for them on the sheet they manage for the
-- next raid. "!sr" alone: what they have; "!sr clear": none.
---------------------------------------------------------------------------
-- the sheet a whisper is for: one I manage, not locked, the one in use
-- for the rolls first, else the next raid's (from 12 hours ago)
function SS:WhisperSheet()
  local a = self:Applied()
  if a and self:CanManage(a) and not self:IsLocked(a) then return a end
  local best
  for _, s in ipairs(self:List()) do
    if self:CanManage(s) and not self:IsLocked(s) and (s.raidAt or 0) >= time() - 12 * 3600 then
      if not best or (s.raidAt or 0) < (best.raidAt or 0) then best = s end
    end
  end
  return best
end

-- the raid's items matching a link, an item id or (part of) a name:
-- { id, ... }
function SS:FindItems(s, q)
  local out = {}
  local _, set = self:Items(s.raid)
  for id in string.gfind(q, "item:(%d+)") do
    if set[tonumber(id)] then table.insert(out, tonumber(id)) end
  end
  if table.getn(out) > 0 then return out end
  q = string.lower(string.gsub(string.gsub(q, "^%s+", ""), "%s+$", ""))
  if q == "" then return out end
  for _, it in ipairs((self:Items(s.raid))) do
    local n = string.lower(self:ItemName(it.id))
    if n == q then return { it.id } end
    if string.find(n, q, 1, true) then table.insert(out, it.id) end
  end
  return out
end

-- whom a "!sr" whisper is for: a sheet I run (put on at once), else the
-- guild's next sheet run by someone else (I pass it on: Relay)
local function prefOn(k) return not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) == false) end
function SS:WhisperTarget(name)
  if prefOn("calWhisper") then
    local s = self:WhisperSheet()
    local a = self:RaidSheet()
    -- (the sheet in use, locked: say so rather than nothing)
    if not s and a and self:IsLocked(a) then s = a end
    if s then return s, false end
  end
  if prefOn("srRelay") and IsInGuild and IsInGuild() then
    local s = self:RelaySheet(name)
    if s then return s, true end
  end
end

-- the guild's next sheet that someone else runs: the soonest one open to
-- this player, else the soonest (to say it's locked); up to a week ahead
function SS:RelaySheet(name)
  local now, open, any = time()
  for _, s in ipairs(self:List()) do
    local at = s.raidAt or 0
    if s.by and not self:CanManage(s) and at >= now - 12 * 3600 and at <= now + 7 * 86400 then
      if not any or at < (any.raidAt or 0) then any = s end
      if not self:IsLockedFor(s, name) and (not open or at < (open.raidAt or 0)) then open = s end
    end
  end
  return open or any
end

local function online(name)
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers(true)) or 0 do
    local n, _, _, _, _, _, _, _, on = GetGuildRosterInfo(i)
    if n == name then return on and true or false end
  end
  return false
end

function SS:OnWhisper(msg, sender)
  local _, _, q = string.find(msg or "", "^%s*![Ss][Rr]%s*(.*)$")
  if not (q and sender) or sender == me() then return end
  local s, relay = self:WhisperTarget(sender)
  if not s then return end
  local name = sender
  local function reply(text) SendChatMessage("[SR] " .. text, "WHISPER", nil, sender) end
  -- what they have: on the sheet, or waiting to go on it (passed on)
  local function current()
    local r = relay and self:Held(s, name)
    return r and r.ids or self:PicksOf(s, name)
  end
  local function mineText()
    local t = {}
    for _, id in ipairs(current()) do table.insert(t, self:ItemLink(id)) end
    return table.getn(t) > 0 and table.concat(t, ", ") or "nothing"
  end
  local runs = relay and (" " .. (s.by or "?") .. " runs the sheet.") or ""
  local lq = string.lower(q)
  if lq == "" or lq == "help" then
    reply(string.format("%s: you reserved %s. Whisper me !sr <item link or name> (%d each), !sr clear for none.%s",
      s.title or s.zone or "?", mineText(), s.per or 1, runs))
    return
  end
  -- locked: changes only by the opener's own hand (Reserve for), or once
  -- unlocked (the Lock button: a late joiner)
  if self:IsLockedFor(s, name) then
    reply(string.format("Soft-reserves for %s are locked. You reserved %s. Ask %s if you joined late.",
      s.title or s.zone or "?", mineText(), relay and (s.by or "the raid leader") or me()))
    return
  end
  -- passed on to the sheet's opener (they're told whether it's at once)
  local function pass(ids, done)
    local okC, why = self:Check(s, ids, true)
    if not okC then reply(why) return end
    self:Relay(s, name, ids)
    if online(s.by) then
      reply(done .. " Passed to " .. s.by .. ", who runs the sheet and will confirm.")
    else
      reply(done .. " " .. s.by .. " runs the sheet and is offline: it goes on when they log in.")
    end
  end
  if lq == "clear" then
    if relay then pass({}, "Clearing your soft-reserves for " .. (s.title or s.zone or "the raid") .. ".") return end
    local okC, why = self:SetPicks(s, {}, name)
    reply(okC and "Your soft-reserves are cleared." or why)
    return
  end
  local found = self:FindItems(s, q)
  if table.getn(found) == 0 then reply("No item like that drops in " .. (s.zone or "this raid") .. ".") return end
  if table.getn(found) > 1 then
    local t = {}
    for i = 1, math.min(3, table.getn(found)) do table.insert(t, self:ItemName(found[i])) end
    reply("Which one? " .. table.concat(t, ", ") .. (table.getn(found) > 3 and ", ..." or ""))
    return
  end
  local id = found[1]
  for _, x in ipairs(current()) do
    if x == id then reply("You already reserved " .. self:ItemLink(id) .. ". You have: " .. mineText() .. ".") return end
  end
  if relay then
    -- as the picker does: with the list full, the oldest makes room
    local ids = {}
    for _, x in ipairs(current()) do table.insert(ids, x) end
    if table.getn(ids) >= (s.per or 1) then table.remove(ids, 1) end
    table.insert(ids, id)
    pass(ids, string.format("Got it: %s for %s.", self:ItemLink(id), s.title or s.zone or "the raid"))
    return
  end
  local okT, why = self:Toggle(s, id, name)
  if not okT then reply(why) return end
  reply(string.format("Reserved %s. You have: %s.", self:ItemLink(id), mineText()))
  if sepgp_ui and sepgp_ui.RefreshSoon then sepgp_ui:RefreshSoon() end
end

---------------------------------------------------------------------------
-- "!sr" whispered to a guildmate who doesn't run the sheet: they pass it
-- on over the guild (R), and every BoW-EPGP keeps it until the sheet has
-- it, so it reaches the opener even if they log in later. The opener's
-- copy shows who it came through ("via").
---------------------------------------------------------------------------
local function heldKey(sid, name) return sid .. ";" .. name end
function SS:HeldAll()
  local d = self:DB()
  d.relay = d.relay or {}
  return d.relay
end
function SS:Held(s, name) return self:HeldAll()[heldKey(s.id, name)] end

-- keep one (the newest for that raider); nil if older than what we have
function SS:Hold(s, name, ids, t, via)
  if not t then return end
  local all = self:HeldAll()
  local k = heldKey(s.id, name)
  local cur = all[k]
  if cur and (cur.t or 0) >= t then
    -- (the same one from someone else: no need to send it again)
    if self.resend then self.resend[k] = nil end
    return
  end
  local p = s.picks and s.picks[name]
  if p and (p.t or 0) >= t then return end
  all[k] = { sid = s.id, name = name, ids = ids, t = t, via = via }
  return all[k]
end

function SS:Relay(s, name, ids)
  local t = time()
  local cur = self:Held(s, name)
  if cur and (cur.t or 0) >= t then t = cur.t + 1 end
  local r = self:Hold(s, name, ids, t, me())
  local list = {}
  for _, id in ipairs(ids) do table.insert(list, tostring(id)) end
  self:Send("R;" .. s.id .. ";" .. t .. ";" .. name .. ";" .. table.concat(list, ",") .. ";" .. me())
  return r
end

-- the opener (or an officer): put a passed-on reserve on the sheet
function SS:Take(r)
  local s = self:Get(r.sid)
  if not (s and self:CanManage(s)) then return end
  local p = s.picks and s.picks[r.name]
  if p and (p.t or 0) >= r.t then self:HeldAll()[heldKey(r.sid, r.name)] = nil return end
  local fresh = time() - r.t < 600
  local function tell(text) if fresh then SendChatMessage("[SR] " .. text, "WHISPER", nil, r.name) end end
  -- asked before it locked (or in a late joiner's window), or still open
  local late = s.late and s.late[r.name]
  local inTime = not self:IsLocked(s) or (s.lockAt and r.t <= s.lockAt + 60 and not s.locked)
    or (late and r.t <= late + 60)
  self:HeldAll()[heldKey(r.sid, r.name)] = nil
  if not inTime then tell("Soft-reserves for " .. (s.title or s.zone or "the raid") .. " were locked: not added.") return end
  local okP, why = self:SetPicks(s, r.ids, r.name, r.via)
  if not okP then tell(why) return end
  local t = {}
  for _, id in ipairs(r.ids) do table.insert(t, self:ItemLink(id)) end
  tell(string.format("On the %s sheet: %s (asked through %s).", s.title or s.zone or "?",
    table.getn(t) > 0 and table.concat(t, ", ") or "nothing", r.via or "?"))
end

-- drop what the sheets have (or whose sheet is gone, or long over)
function SS:Prune()
  local all, now = self:HeldAll(), time()
  -- deleted sheets: remembered as long as a copy of one could still be kept
  local d = self:DB()
  for sid, t in pairs(d.gone) do
    if t < now - (KEEP_DAYS + 60) * 86400 then d.gone[sid] = nil end
  end
  for k, r in pairs(all) do
    local s = self:Get(r.sid)
    local p = s and s.picks and s.picks[r.name]
    if not s or (p and (p.t or 0) >= (r.t or 0)) or (s.raidAt or 0) < now - 86400 then all[k] = nil end
  end
end

-- the opener (or an officer) is online and asked for sheets: those we hold
-- for their sheets go again, a few seconds on, unless someone sends them
function SS:ResendTo(sender)
  self.resend = self.resend or {}
  local officer = self:FromOfficer(sender)
  local any
  for k, r in pairs(self:HeldAll()) do
    local s = self:Get(r.sid)
    if s and (officer or s.by == sender) then
      self.resend[k] = GetTime() + 1 + math.random() * 4
      any = true
    end
  end
  if any then self.frame:Show() end
end
function SS:ResendDue()
  if not self.resend then return end
  local now = GetTime()
  for k, at in pairs(self.resend) do
    if now >= at then
      self.resend[k] = nil
      local r = self:HeldAll()[k]
      if r then
        local list = {}
        for _, id in ipairs(r.ids) do table.insert(list, tostring(id)) end
        -- (with the guildmate it was first whispered to)
        self:Send("R;" .. r.sid .. ";" .. r.t .. ";" .. r.name .. ";" .. table.concat(list, ",") .. ";" .. (r.via or me()))
      end
    end
  end
  return next(self.resend) ~= nil
end

---------------------------------------------------------------------------
-- The "!sr" whispers I answer, and my "[SR]" answers, out of my chat
-- (Settings: on unless turned off). The sender still sees theirs.
---------------------------------------------------------------------------
function SS:HideWhisper(event, msg, sender)
  if not prefOn("srHideWhispers") then return false end
  if event == "CHAT_MSG_WHISPER" then
    return string.find(msg or "", "^%s*![Ss][Rr]") and sender ~= me() and self:WhisperTarget(sender) and true or false
  elseif event == "CHAT_MSG_WHISPER_INFORM" then
    -- also the guild bank's answer to a requester without the addon
    return (string.find(msg or "", "^%[SR%] ") or string.find(msg or "", "^%[BoW%-EPGP%] Your guild bank request"))
      and true or false
  end
  return false
end
if ChatFrame_OnEvent then
  local orig = ChatFrame_OnEvent
  ChatFrame_OnEvent = function(event)
    if (event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_WHISPER_INFORM") and SS:HideWhisper(event, arg1, arg2) then return end
    return orig(event)
  end
end

local f = CreateFrame("Frame")
f:Hide()
f.t = 0
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("CHAT_MSG_WHISPER")
f:RegisterEvent("RAID_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    -- the guild; or the raid (a pug outside the guild), from someone in it
    if arg1 == SS.PREFIX and arg4 ~= me() and (arg3 == "GUILD"
        or (arg3 == "RAID" and sepgp and sepgp.inRaid and sepgp:inRaid(arg4))) then
      SS:OnMessage(arg2 or "", arg4)
    end
  elseif event == "CHAT_MSG_WHISPER" then
    SS:OnWhisper(arg1, arg2)
  elseif event == "RAID_ROSTER_UPDATE" then
    SS:WatchJoins()
    -- joined a raid from outside the guild: ask it for its sheet
    local inRaid = (GetNumRaidMembers() or 0) > 0
    if inRaid and not SS.raidAsked and not (IsInGuild and IsInGuild()) then
      SS.raidAsked = true
      SendAddonMessage(SS.PREFIX, "Q;", "RAID")
    elseif not inRaid then
      SS.raidAsked = nil
    end
  elseif event == "PLAYER_ENTERING_WORLD" and not SS.asked then
    SS.asked = true
    SS.askAt = GetTime() + 20
    f:Show()
  end
end)
-- one message every 0.2 s, so a long sheet doesn't trip the chat limit
f:SetScript("OnUpdate", function()
  if SS.askAt and GetTime() >= SS.askAt then SS.askAt = nil SS:Ask() end
  local resending = SS:ResendDue()
  f.t = f.t - (arg1 or 0)
  if f.t > 0 then return end
  local m = table.remove(queue, 1)
  if m then
    SendAddonMessage(SS.PREFIX, m[1], m[2])
    f.t = 0.2
  elseif not SS.askAt and not resending then
    f:Hide()
  end
end)
SS.frame = f
function SS:Flush()
  while table.getn(queue) > 0 do
    local m = table.remove(queue, 1)
    SendAddonMessage(self.PREFIX, m[1], m[2])
  end
end

-- GLOBALS: sepgp, sepgp_srsheet, sepgp_srsheets, sepgp_softres, sepgp_softresMod, sepgp_raidcal, sepgp_ui, SEPGP_SRDB, SEPGP_SRDB_NAMES
