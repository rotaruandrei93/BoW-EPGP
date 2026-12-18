-- bosslog.lua
-- Boss log: when each boss died, how many wipes it took, and who was in the
-- raid at each kill (so the Raid night summary can say who left early).
-- Every client with the addon keeps its own (no sync), account-wide per
-- guild in sepgp_bosslog[guild] = { {t=, boss=, kind="kill"|"wipe", raid={names}} },
-- 60 days.
-- A fight starts when you are in combat and you or a raider targets a boss
-- from BossAwards.lua that is alive and fighting; it ends with the boss's
-- death (all bosses of a multi-boss encounter), or when nobody in the raid is
-- in combat any more: a wipe if half the raid or more is dead.
-- WoW 1.12 / Lua 5.0 compatible.

local B = {}
sepgp_bossLog = B

B.KEEP_DAYS = 60
B.CALM = 4          -- seconds with nobody in combat: the fight is over

local function guildKey() return (GetGuildInfo("player")) or "?" end

function B:store()
  if type(sepgp_bosslog) ~= "table" then sepgp_bosslog = {} end
  local g = guildKey()
  if type(sepgp_bosslog[g]) ~= "table" then sepgp_bosslog[g] = {} end
  return sepgp_bosslog[g]
end

local function keyOf(name)
  local e = SEPGP_BOSS_AWARDS and SEPGP_BOSS_AWARDS[name]
  return e and (e.encounter or name)
end

local function encounterSize(key)
  local n = 0
  for name, e in pairs(SEPGP_BOSS_AWARDS or {}) do
    if (e.encounter or name) == key then n = n + 1 end
  end
  return math.max(n, 1)
end

local function raidNames()
  local out = {}
  for i = 1, GetNumRaidMembers() do
    local n = GetRaidRosterInfo(i)
    if n then table.insert(out, n) end
  end
  table.sort(out)
  return out
end

function B:Add(kind, boss)
  local l = self:store()
  table.insert(l, { t = time(), boss = boss, kind = kind, raid = raidNames() })
  local oldest = time() - self.KEEP_DAYS * 86400
  while l[1] and l[1].t < oldest do table.remove(l, 1) end
end

---------------------------------------------------------------------------
-- The fight
---------------------------------------------------------------------------
B.fight = nil   -- { key=, since=, dead={name=true}, calm=0 }

function B:Engage(name)
  local key = keyOf(name)
  if not key then return end
  if self.fight and self.fight.key == key then return end
  self.fight = { key = key, since = GetTime(), dead = {}, calm = 0 }
  -- the soft-reserve sheet in use locks (srsheet.lua)
  if sepgp_srsheet and sepgp_srsheet.OnPull then pcall(sepgp_srsheet.OnPull, sepgp_srsheet) end
end

function B:OnDeath(name)
  local key = keyOf(name)
  if not key then return end
  local f = self.fight
  if not (f and f.key == key) then
    -- killed before we noticed the fight
    f = { key = key, since = GetTime(), dead = {}, calm = 0 }
    self.fight = f
  end
  f.dead[name] = true
  local n = 0
  for _ in pairs(f.dead) do n = n + 1 end
  if n >= encounterSize(key) then
    self:Add("kill", key)
    self.fight = nil
  end
end

local function deadShare()
  local n, dead = 0, 0
  for i = 1, GetNumRaidMembers() do
    local u = "raid" .. i
    if UnitExists(u) then
      n = n + 1
      if UnitIsDeadOrGhost(u) then dead = dead + 1 end
    end
  end
  return n > 0 and dead / n or 0
end

local function anyoneFighting()
  if UnitAffectingCombat("player") then return true end
  for i = 1, GetNumRaidMembers() do
    if UnitAffectingCombat("raid" .. i) then return true end
  end
  return false
end

-- every second in a raid
function B:Tick()
  if GetNumRaidMembers() == 0 then self.fight = nil return end
  if not self.fight then
    if not UnitAffectingCombat("player") then return end
    for _, u in ipairs({ "target", "targettarget" }) do
      local n = UnitExists(u) and UnitName(u)
      if n and keyOf(n) and not UnitIsDead(u) and UnitAffectingCombat(u) then self:Engage(n) return end
    end
    for i = 1, GetNumRaidMembers() do
      local u = "raid" .. i .. "target"
      local n = UnitExists(u) and UnitName(u)
      if n and keyOf(n) and not UnitIsDead(u) and UnitAffectingCombat(u) then self:Engage(n) return end
    end
    return
  end
  if anyoneFighting() then self.fight.calm = 0 return end
  self.fight.calm = self.fight.calm + 1
  if self.fight.calm >= self.CALM then
    if deadShare() >= 0.5 then self:Add("wipe", self.fight.key) end
    self.fight = nil
  end
end

local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_COMBAT_HOSTILE_DEATH")
f:SetScript("OnEvent", function()
  local _, _, name = string.find(arg1 or "", "^(.+) dies%.$")
  if name and GetNumRaidMembers() > 0 then B:OnDeath(name) end
end)
f.t = 0
f:SetScript("OnUpdate", function()
  this.t = this.t + (arg1 or 0)
  if this.t < 1 then return end
  this.t = 0
  B:Tick()
end)

---------------------------------------------------------------------------
-- For the Raid night summary
---------------------------------------------------------------------------
-- lines for the night `key` (insights NightKey), or nil when nothing was logged
-- how many bosses were killed that night
function B:Kills(key)
  local n = 0
  for _, e in ipairs(self:store()) do
    if e.kind == "kill" and sepgp_insights:NightKey(e.t) == key then n = n + 1 end
  end
  return n > 0 and n or nil
end

function B:Lines(key)
  local I = sepgp_insights
  local kills, wipes, order = {}, {}, {}
  for _, e in ipairs(self:store()) do
    if I:NightKey(e.t) == key then
      if e.kind == "kill" then
        table.insert(kills, e)
        if not wipes[e.boss] then wipes[e.boss] = 0 end
      else
        wipes[e.boss] = (wipes[e.boss] or 0) + 1
      end
      if not order[e.boss] then order[e.boss] = e.t end
    end
  end
  local any = table.getn(kills) > 0
  for _ in pairs(wipes) do any = true end
  if not any then return nil end
  local lines = {}
  local total = 0
  for _, n in pairs(wipes) do total = total + n end
  table.insert(lines, string.format("Bosses: %d killed, %d wipes", table.getn(kills), total))
  local killed = {}
  for _, e in ipairs(kills) do
    killed[e.boss] = true
    local w = wipes[e.boss] or 0
    table.insert(lines, string.format("  %s  %s%s", date("%H:%M", e.t), e.boss,
      w > 0 and string.format(" (%d wipe%s)", w, w == 1 and "" or "s") or ""))
  end
  for boss, w in pairs(wipes) do
    if not killed[boss] and w > 0 then
      table.insert(lines, string.format("  -      %s: not killed, %d wipe%s", boss, w, w == 1 and "" or "s"))
    end
  end
  -- left early: in the raid at the first kill, gone by the last
  if table.getn(kills) >= 2 then
    local last = {}
    for _, n in ipairs(kills[table.getn(kills)].raid or {}) do last[n] = true end
    local gone = {}
    for _, n in ipairs(kills[1].raid or {}) do if not last[n] then table.insert(gone, n) end end
    if table.getn(gone) > 0 then
      table.insert(lines, string.format("Left early (at %s, gone by %s): %s", kills[1].boss,
        kills[table.getn(kills)].boss, table.concat(gone, ", ")))
    end
  end
  return lines
end

-- the same night as data, for the Raid Night cards:
-- { kills = { {t=, boss=, wipes=} }, unkilled = { {boss=, wipes=, t=} }, wipes = n,
--   gone = { names }, goneAt = boss, goneBy = boss } or nil
function B:Night(key)
  local I = sepgp_insights
  local kills, wipes, first = {}, {}, {}
  for _, e in ipairs(self:store()) do
    if I:NightKey(e.t) == key then
      if e.kind == "kill" then table.insert(kills, e)
      else wipes[e.boss] = (wipes[e.boss] or 0) + 1 end
      if not first[e.boss] then first[e.boss] = e.t end
    end
  end
  local out = { kills = {}, unkilled = {}, wipes = 0, gone = {} }
  local any = table.getn(kills) > 0
  local killed = {}
  for _, e in ipairs(kills) do
    killed[e.boss] = true
    table.insert(out.kills, { t = e.t, boss = e.boss, wipes = wipes[e.boss] or 0 })
  end
  for boss, n in pairs(wipes) do
    any = true
    out.wipes = out.wipes + n
    if not killed[boss] and n > 0 then table.insert(out.unkilled, { boss = boss, wipes = n, t = first[boss] }) end
  end
  if not any then return nil end
  table.sort(out.unkilled, function(a, b) return (a.t or 0) < (b.t or 0) end)
  if table.getn(kills) >= 2 then
    local last = {}
    for _, n in ipairs(kills[table.getn(kills)].raid or {}) do last[n] = true end
    for _, n in ipairs(kills[1].raid or {}) do if not last[n] then table.insert(out.gone, n) end end
    out.goneAt, out.goneBy = kills[1].boss, kills[table.getn(kills)].boss
  end
  return out
end

-- GLOBALS: sepgp, sepgp_bosslog, sepgp_bossLog, sepgp_insights, SEPGP_BOSS_AWARDS
