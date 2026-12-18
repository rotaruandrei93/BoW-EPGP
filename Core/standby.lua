-- standby.lua
-- Standby / bench list: players who are ready to come but not in the raid.
-- When "Standby gets raid EP" is on (the default), every raid-wide EP award
-- (Points tab, boss kills) also goes to everyone on the list who is not in
-- the raid. Officers can also give EP to the standby list alone.
-- Stored per guild in sepgp_standby (saved variable). WoW 1.12 / Lua 5.0.

local S = {}
sepgp_standbyMod = S

local function say(msg) sepgp:defaultPrint(msg) end

local function properName(s)
  s = string.gsub(s or "", "%s", "")
  if s == "" then return nil end
  return string.upper(string.sub(s, 1, 1)) .. string.lower(string.sub(s, 2))
end

function S:store()
  if type(sepgp_standby) ~= "table" then sepgp_standby = {} end
  local g = (GetGuildInfo("player")) or "?"
  if type(sepgp_standby[g]) ~= "table" then sepgp_standby[g] = {} end
  return sepgp_standby[g]
end

function S:Names()
  local out = {}
  for _, n in ipairs(self:store()) do table.insert(out, n) end
  table.sort(out)
  return out
end

function S:Has(name)
  for _, n in ipairs(self:store()) do if n == name then return true end end
  return false
end

-- returns true when added
function S:Add(name)
  name = properName(name)
  if not name then say("Type a player name.") return end
  if not (sepgp:guildIndex(name) or sepgp:resolveExternalMain(name)) then
    say(string.format("%s is not in the guild (or a registered external main).", name))
    return
  end
  if self:Has(name) then say(name .. " is already on standby.") return end
  table.insert(self:store(), name)
  return true
end

function S:Remove(name)
  local l = self:store()
  for i = table.getn(l), 1, -1 do
    if l[i] == name then table.remove(l, i) end
  end
end

function S:Clear()
  local g = (GetGuildInfo("player")) or "?"
  self:store()
  sepgp_standby[g] = {}
end

function S:IncludeInRaidEP() return sepgp_standby_raid_ep ~= false end

-- standby players who are not in the raid right now
function S:NotInRaid()
  local inRaid = {}
  for i = 1, GetNumRaidMembers() do
    local n = GetRaidRosterInfo(i)
    if n then inRaid[n] = true end
  end
  local out = {}
  for _, n in ipairs(self:Names()) do
    if not inRaid[n] then table.insert(out, n) end
  end
  return out
end

-- EP to the standby list only (one log entry). Returns how many got it.
function sepgp:award_standby_ep(ep, reason)
  if not sepgp._isAdmin() then return 0 end
  ep = self:num_round(tonumber(ep) or 0)
  local names = S:NotInRaid()
  if ep == 0 or table.getn(names) == 0 then return 0 end
  self:historyBegin("EP", reason or "Standby EP")
  for _, n in ipairs(names) do self:givename_ep(n, ep) end
  self:historyEnd()
  self:adminSay(string.format("[EPGP-AUDIT] %s gave %d EP to %d on standby: %s", UnitName("player"), ep,
    table.getn(names), table.concat(names, ", ")))
  self:refreshPRTablets()
  return table.getn(names)
end

-- GLOBALS: sepgp, sepgp_standby, sepgp_standby_raid_ep, sepgp_standbyMod

-- /bowepgp standby [name]
function sepgp:standbyCommand(v)
  if not sepgp._isAdmin() then say("Standby is managed by officers.") return end
  local name = properName(v)
  if not name then
    local names = S:Names()
    say(table.getn(names) > 0 and ("On standby: " .. table.concat(names, ", ")) or "Nobody is on standby.")
    return
  end
  if S:Has(name) then
    S:Remove(name)
    say(name .. " taken off standby.")
  elseif S:Add(name) then
    say(name .. " is on standby.")
  end
  if sepgp_ui and sepgp_ui.Refresh then sepgp_ui:Refresh("points") end
end
