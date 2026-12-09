-- guard.lua
-- Two officers changing one player's points at the same moment.
--
-- Points live in officer notes, and each client reads them from its own copy
-- of the guild roster, which the server refreshes every few seconds. If
-- officer A and officer B both change Alice within those seconds, the second
-- write starts from the old note and the first change is lost.
-- (BoW-EPGP.lua's pendingNotes already covers our own back-to-back writes.)
--
-- Every award also reaches the other officers at once, on the shared EP/GP
-- log (history.lua). So after we write a note, we look at it again once the
-- roster has had time to catch up:
--   * it shows our change (and any change another officer logged meanwhile
--     on top): fine;
--   * it shows another officer's logged change but not ours: theirs was
--     written over ours. We put ours back, and say so in officer chat;
--   * anything else: we can't tell what happened, so we change nothing and
--     tell the officer to check the EP/GP Log.
-- Each officer only puts back its own change, so nothing is counted twice.
-- Loaded after history.lua. WoW 1.12 / Lua 5.0 compatible.

local G = { watch = {}, remote = {} }
sepgp_guard = G

G.CHECK_AFTER = 8     -- seconds after our last write to a player
G.RETRY = 6           -- the roster hasn't shown our write yet: ask again
G.TRIES = 3
G.WINDOW = 40         -- another officer's change this close counts

local function epgp(note)
  local _, _, ep, gp = string.find(note or "", "{(%d+):(%d+)}")
  if ep then return tonumber(ep), tonumber(gp) end
end

local function rosterNote(name)
  local idx = sepgp:guildIndex(name)
  if not idx then return end
  local _, _, _, _, _, _, _, note = GetGuildRosterInfo(idx)
  return note, idx
end

local ticker = CreateFrame("Frame")
ticker:Hide()
ticker:SetScript("OnUpdate", function()
  this.wait = (this.wait or 0) - (arg1 or 0)
  if this.wait > 0 then return end
  this.wait = 0.5
  G:Tick()
end)

-- BoW-EPGP.lua: we wrote `after` over `before` for `name`
function G:Wrote(name, before, after)
  local bep, bgp = epgp(before)
  local wep, wgp = epgp(after)
  if not (name and bep and wep) then return end
  local key = string.lower(name)
  local w = self.watch[key]
  if not w then
    w = { name = name, bep = bep, bgp = bgp, first = GetTime(), skip = {} }
    -- another officer's change the roster has shown since it arrived is in
    -- `before` already: not one that could be written over
    for _, c in ipairs(self.remote[key] or {}) do
      if c.sep ~= bep or c.sgp ~= bgp then w.skip[c] = true end
    end
    self.watch[key] = w
  end
  w.wep, w.wgp = wep, wgp
  w.checkAt, w.tries = GetTime() + self.CHECK_AFTER, 0
  ticker:Show()
end

-- a log note that changes everyone's points (not an alt link)
local function everyone(e)
  if e.kind ~= "NOTE" then return false end
  local r = e.reason or ""
  return (string.find(r, "^Decay") or string.find(r, "^Reset") or string.find(r, "^Restored")
    or string.find(r, "^Imported")) and true or false
end
G.everyone = everyone

-- history.lua: an entry, ours (mine) or from another officer
function G:Logged(e, mine)
  if not e then return end
  if e.t and time() - e.t > 120 then return end      -- old news from a catch-up
  if everyone(e) then
    -- decay, reset, restore, import: every note changes; don't judge these,
    -- and check the notes against the log from here on (once the roster
    -- shows it, for another officer's)
    self.watch = {}
    self.markAt = GetTime() + (mine and 2 or 20)
    if not mine and GuildRoster then GuildRoster() end
    ticker:Show()
    return
  end
  if mine or e.by == UnitName("player") then return end
  if e.kind ~= "EP" and e.kind ~= "GP" then return end
  for _, r in ipairs(e.rows or {}) do
    local key = string.lower(r[1] or "")
    local list = self.remote[key] or {}
    self.remote[key] = list
    -- (and what the roster showed when it arrived)
    local sep, sgp = epgp(sepgp:currentOfficerNote(sepgp:guildIndex(r[1]) or 0))
    table.insert(list, { t = GetTime(), ep = (e.kind == "EP") and r[2] or 0, gp = (e.kind == "GP") and r[2] or 0,
      sep = sep, sgp = sgp })
  end
end

-- the other officers' changes to `key` since we started writing it (at most 4)
local function others(self, key, w)
  local out = {}
  for _, c in ipairs(self.remote[key] or {}) do
    if c.t >= w.first - self.WINDOW and not w.skip[c] and table.getn(out) < 4 then table.insert(out, c) end
  end
  return out
end

-- does some set of `list` add up to (dep, dgp)?
local function sums(list, dep, dgp, i)
  i = i or 1
  if dep == 0 and dgp == 0 then return true end
  if i > table.getn(list) then return false end
  local c = list[i]
  return sums(list, dep - c.ep, dgp - c.gp, i + 1) or sums(list, dep, dgp, i + 1)
end

function G:Check(key, w)
  local note, idx = rosterNote(w.name)
  local fep, fgp = epgp(note)
  if not fep then return true end
  local dep, dgp = w.wep - w.bep, w.wgp - w.bgp
  if dep == 0 and dgp == 0 then return true end
  local list = others(self, key, w)
  -- not there yet and nobody else touched it: give the roster more time
  if fep == w.bep and fgp == w.bgp and w.tries < self.TRIES then
    w.tries = w.tries + 1
    w.checkAt = GetTime() + self.RETRY
    if GuildRoster then GuildRoster() end
    return false
  end
  local fine = sums(list, fep - w.wep, fgp - w.wgp)
  local lost = sums(list, fep - w.bep, fgp - w.bgp)
  if fine and not lost then return true end
  if lost and not fine and not w.repair then
    self.watch[key] = nil
    local ep = math.max(0, fep + dep)
    local gp = math.max(sepgp.VARS.basegp, fgp + dgp)
    sepgp:update_epgp_v3(ep, gp, idx, w.name, note)
    local what = {}
    if dep ~= 0 then table.insert(what, string.format("%+d EP", dep)) end
    if dgp ~= 0 then table.insert(what, string.format("%+d GP", dgp)) end
    local msg = string.format("%s: another officer's change at the same moment wrote over mine; put back %s.",
      w.name, table.concat(what, " "))
    sepgp:adminSay(msg)
    sepgp:defaultPrint("|cffff7f00" .. msg .. "|r")
    -- (the fix is checked like any write, but never fixed again)
    local again = self.watch[key]
    if again then again.repair = true end
    return true
  end
  sepgp:defaultPrint(string.format("|cffff7f00%s's EP/GP is %d:%d, not the %d:%d expected: another change came at "
    .. "the same moment. Check the EP/GP Log.|r", w.name, fep, fgp, w.wep, w.wgp))
  return true
end

function G:Tick()
  local now, any = GetTime(), false
  if self.markAt then
    if now >= self.markAt then self.markAt = nil self:Mark() else any = true end
  end
  for key, w in pairs(self.watch) do
    if now >= w.checkAt then
      if self:Check(key, w) and self.watch[key] == w then self.watch[key] = nil end
    end
    if self.watch[key] then any = true end
  end
  -- forget other officers' changes nobody is waiting on
  for key, list in pairs(self.remote) do
    while list[1] and now - list[1].t > self.WINDOW * 2 do table.remove(list, 1) end
    if not list[1] then self.remote[key] = nil end
  end
  if not any then ticker:Hide() end
end

function G:Reset()
  self.watch, self.remote, self.markAt = {}, {}, nil
end

---------------------------------------------------------------------------
-- Notes against the log: from a starting point (everyone's EP/GP, saved
-- after each decay, reset, restore or import, or when first asked), add up
-- the log; whose note says something else was changed outside BoW-EPGP, or
-- lost. Saved per guild in sepgp_checkpoint.
---------------------------------------------------------------------------
local function guildKey() return (GetGuildInfo("player")) or "?" end

function G:Mark()
  sepgp_checkpoint = type(sepgp_checkpoint) == "table" and sepgp_checkpoint or {}
  local notes, n = {}, 0
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local ep, gp = epgp(sepgp:currentOfficerNote(i))
    if name and ep then notes[name] = { ep, gp } n = n + 1 end
  end
  if n == 0 then return end
  -- the entries of this very second are in the notes already
  local now, seen = time(), {}
  for _, e in ipairs(sepgp_historyMod:store()) do if e.t >= now then seen[e.id] = true end end
  sepgp_checkpoint[guildKey()] = { t = now, date = date("%Y-%m-%d %H:%M"), notes = notes, seen = seen }
  return sepgp_checkpoint[guildKey()]
end

function G:Checkpoint()
  return type(sepgp_checkpoint) == "table" and sepgp_checkpoint[guildKey()] or nil
end

-- { rows = { {name=, ep=, gp=, lep=, lgp=} }, since =, entries = } or
-- nil and why ("none": no starting point yet; "everyone": a decay or the
-- like since, by another officer, before ours was saved)
function G:Compare()
  local cp = self:Checkpoint()
  if not cp then return nil, "none" end
  local base = sepgp.VARS.basegp
  local want, entries = {}, 0
  for name, v in pairs(cp.notes) do want[string.lower(name)] = { v[1], v[2] } end
  for _, e in ipairs(sepgp_historyMod:store()) do
    if e.t > cp.t or (e.t == cp.t and not (cp.seen and cp.seen[e.id])) then
      if everyone(e) then return nil, "everyone", e end
      if e.kind == "EP" or e.kind == "GP" then
        entries = entries + 1
        for _, r in ipairs(e.rows or {}) do
          local key = string.lower(r[1] or "")
          local w = want[key] or { 0, base }
          want[key] = w
          if e.kind == "EP" then w[1] = math.max(0, w[1] + r[2]) else w[2] = math.max(base, w[2] + r[2]) end
        end
      end
    end
  end
  local rows = {}
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local ep, gp = epgp(sepgp:currentOfficerNote(i))
    local w = name and ep and want[string.lower(name)]
    if w and (w[1] ~= ep or w[2] ~= gp) then
      table.insert(rows, { name = name, ep = ep, gp = gp, lep = w[1], lgp = w[2] })
    end
  end
  table.sort(rows, function(a, b) return a.name < b.name end)
  return { rows = rows, since = cp.date, entries = entries }
end
