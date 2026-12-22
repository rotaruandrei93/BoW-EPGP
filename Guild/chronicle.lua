-- chronicle.lua
-- Raid rankings from Chronicle (chronicleclassic.com), brought into the game
-- by the guild's bot (WrynnPost, raidcal.lua's RaidCalendar bot): it reads
-- the guild's new raid logs from Chronicle's public API and sends each raid
-- over the guild addon channel (prefix "RaidCal"):
--
--   CHRONR::{id=<log slug>, n=<raid>, t=<start, unix>, k=<boss kills>,
--            v=<format>, site=<Chronicle address>, pl={"Name:CLASS", ...},
--            b={{n=<boss>, s=<seconds>, d="i:dps:score,...", h="i:hps:score,..."}, ...}}
--
--   d / h: every player's DPS / HPS on that boss, best first; i = place in
--   pl; score = Chronicle's 0-100 parse ("" when none).
--
--   sp = each player's spec (Chronicle's reading), in pl's order; b[].x =
--   "i:deaths,..." for whoever died on that boss; b[].ps = "i:Spec,..." (v8)
--   for those whose spec on that boss isn't their spec in sp.
--
-- Details, asked when they're looked at: RCHROND::{id=<slug>, b=<boss, 0 =
-- whole raid>} -> CHROND::{id, b, s=<seconds>, d="<damage>", h="<healing>"
-- [, c="<consumables>" with b=0]}:
--   d / h: "i~ability~amount~hits~crits^...;..." (players best first)
--   c:     "i~item~uses~before the pull^...;..."
--
-- v: 2 or more from WrynnPost with the numbering fix. Before it, a player's
-- numbers could sit under someone else's name (a pug hunter shown as the top
-- healer); such raids still show, but we ask for them again until the bot
-- sends them right.
--
-- We ask with RCHRON::{have="<first 4 letters of the raids we have>"}; the
-- bot sends the ones we're missing, and everyone in the guild hears them.
-- New raids come unasked. Only the bot's messages count (raidcal.lua).
-- The Rankings page (rankingsui.lua) shows them.
-- WoW 1.12 / Lua 5.0 compatible.

local CH = {}
sepgp_chronicle = CH

CH.KEEP_RAIDS = 40
CH.KEEP_DAYS = 60
CH.ASK_GAP = 300        -- at most one ask every 5 minutes
CH.BOARD_DAYS = 30
CH.BOARD_MIN = 3        -- boss kills, to be on the guild board
CH.FORMAT = 15          -- raids older than this are asked for again (3: tanks, wipes, deaths; 4: the tank score; 5: tanks enemy by enemy; 6: only who was tanking; 7: swaps, Buru, cats; 8: every healer, spec per boss; 9: the boss's debuffs, death times right; 10: the trash; 11: the trash's tanks; 12: the wipes; 13: each wipe's time; 14: each wipe's tanks; 15: the trash's time and DPS as on Chronicle's page)

local function me() return UnitName("player") end
local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function pref(k) return not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) == false) end

-- data is kept per guild
function CH:DB()
  if type(sepgp_chronicle_db) ~= "table" then sepgp_chronicle_db = {} end
  local g = (GetGuildInfo and GetGuildInfo("player")) or "?"
  local d = sepgp_chronicle_db
  d[g] = d[g] or {}
  d[g].raids = d[g].raids or {}
  return d[g]
end

---------------------------------------------------------------------------
-- Colours: Chronicle's (and the log sites') score colours
---------------------------------------------------------------------------
function CH.color(score)
  if not score then return 0.45, 0.45, 0.45 end
  if score >= 100 then return 0.9, 0.8, 0.5 end
  if score >= 99 then return 0.89, 0.41, 0.66 end
  if score >= 95 then return 1, 0.5, 0 end
  if score >= 75 then return 0.64, 0.21, 0.93 end
  if score >= 50 then return 0, 0.44, 1 end
  if score >= 25 then return 0.12, 1, 0 end
  return 0.62, 0.62, 0.62
end

function CH.hex(score)
  local r, g, b = CH.color(score)
  return string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
end

-- short raid names, for small places
local SHORT = {
  ["Molten Core"] = "MC", ["Blackwing Lair"] = "BWL", ["Onyxia's Lair"] = "Ony", ["Zul'Gurub"] = "ZG",
  ["Ruins of Ahn'Qiraj"] = "AQ20", ["Temple of Ahn'Qiraj"] = "AQ40", ["Naxxramas"] = "Naxx",
  ["Emerald Sanctum"] = "ES", ["Lower Tower of Karazhan"] = "Kara10", ["Upper Tower of Karazhan"] = "Kara40",
  ["Upper Blackrock Spire"] = "UBRS", ["Blackrock Spire"] = "BRS",
}
function CH.short(name)
  if SHORT[name or ""] then return SHORT[name] end
  local s = ""
  for w in string.gfind(name or "?", "(%a)%a*") do s = s .. w end
  return s
end

---------------------------------------------------------------------------
-- The raids
---------------------------------------------------------------------------
-- a raid as the bot sent it, checked
local function valid(t)
  if type(t) ~= "table" or type(t.id) ~= "string" or t.id == "" or type(t.n) ~= "string" then return end
  if not tonumber(t.t) or type(t.pl) ~= "table" or type(t.b) ~= "table" then return end
  local raid = { id = string.sub(t.id, 1, 40), n = string.sub(t.n, 1, 60), t = tonumber(t.t), k = tonumber(t.k) or 0, v = tonumber(t.v) or 1,
    site = type(t.site) == "string" and string.sub(t.site, 1, 80) or nil, pl = {}, sp = {}, b = {},
    wu = type(t.wu) == "string" and string.sub(t.wu, 1, 400) or nil }
  for i, p in ipairs(t.pl) do
    if type(p) ~= "string" then return end
    raid.pl[i] = string.sub(p, 1, 40)
  end
  if type(t.sp) == "table" then
    for i, p in ipairs(t.sp) do raid.sp[i] = type(p) == "string" and string.sub(p, 1, 24) or "" end
  end
  for _, b in ipairs(t.b) do
    if type(b) == "table" and type(b.n) == "string" then
      table.insert(raid.b, { n = string.sub(b.n, 1, 60), s = tonumber(b.s) or 0,
        d = type(b.d) == "string" and b.d or "", h = type(b.h) == "string" and b.h or "",
        x = type(b.x) == "string" and b.x or "", w = tonumber(b.w) or 0,
        dl = type(b.dl) == "string" and b.dl or nil, tk = type(b.tk) == "string" and b.tk or nil,
        -- (v4, for the tank score: aggro lost, cleaves into the raid, the others' top threat a second)
        pu = tonumber(b.pu), cl = tonumber(b.cl), tp = tonumber(b.tp),
        -- (v8: the spec on this boss of those who played another than in sp)
        ps = type(b.ps) == "string" and string.sub(b.ps, 1, 600) or nil,
        -- (v9: the % of the fight the boss had its armour, attack power and attack speed debuffs)
        db = type(b.db) == "string" and string.sub(b.db, 1, 20) or nil })
    end
  end
  -- (v12: the wipes, boss by boss, from the log: { n, s = seconds, c = wipes, d, h = "i:amount,..." })
  if type(t.wp) == "table" then
    raid.wp = {}
    for _, w in ipairs(t.wp) do
      if type(w) == "table" and type(w.n) == "string" and tonumber(w.s) then
        -- (a: each wipe's seconds, in order, WrynnPost 5.8.30)
        local each = {}
        for x in string.gfind(type(w.a) == "string" and w.a or "", "%d+") do
          if table.getn(each) < 49 then table.insert(each, tonumber(x)) end
        end
        -- (t: each wipe's tanks, "aggro lost:cleaves:others' threat|tank line;...", WrynnPost 5.8.31)
        local tanks = {}
        for one in string.gfind(type(w.t) == "string" and w.t or "", "[^;]+") do
          local _, _, pu, cl, tp, tk = string.find(one, "^(%d+):(%d+):(%d+)|(.*)$")
          if table.getn(tanks) < 49 then
            table.insert(tanks, pu and { pu = tonumber(pu), cl = tonumber(cl), tp = tonumber(tp), tk = tk } or { tk = "" })
          end
        end
        table.insert(raid.wp, { n = string.sub(w.n, 1, 60), s = tonumber(w.s), c = tonumber(w.c) or 1, a = each, t = tanks,
          d = type(w.d) == "string" and w.d or "", h = type(w.h) == "string" and w.h or "" })
      end
    end
    if table.getn(raid.wp) == 0 then raid.wp = nil end
  end
  -- (v10: the trash, from Chronicle's own trash records)
  if type(t.tr) == "table" and tonumber(t.tr.s) then
    raid.tr = { s = tonumber(t.tr.s), d = type(t.tr.d) == "string" and t.tr.d or "",
      h = type(t.tr.h) == "string" and t.tr.h or "",
      -- (5.8.27: the trash's tanks, all its fights together, over ts seconds)
      ts = tonumber(t.tr.ts), tk = type(t.tr.tk) == "string" and t.tr.tk or nil,
      pu = tonumber(t.tr.pu), cl = tonumber(t.tr.cl), tp = tonumber(t.tr.tp) }
  end
  return raid
end

function CH:Store(t)
  local raid = valid(t)
  if not raid then return end
  local d = self:DB()
  local new = d.raids[raid.id] == nil
  -- the same raid uploaded by someone else (same instance, started within
  -- 15 minutes): the copy the bot sends now replaces it, so it isn't counted
  -- twice on the boards
  for id, r in pairs(d.raids) do
    if id ~= raid.id and r.n == raid.n and math.abs((r.t or 0) - raid.t) <= 900 then
      d.raids[id] = nil
      new = false
    end
  end
  d.raids[raid.id] = raid
  d.got = time()
  self:Touch()
  self:Prune()
  local pbs = self:Bests(raid)
  return raid, new, pbs
end

function CH:Prune()
  local d = self:DB()
  local cut = time() - self.KEEP_DAYS * 86400
  for id, r in pairs(d.raids) do if (r.t or 0) < cut then d.raids[id] = nil end end
  local list = self:Raids()
  for i = self.KEEP_RAIDS + 1, table.getn(list) do d.raids[list[i].id] = nil end
  self:Touch()
end

-- newest first
function CH:Raids()
  local out = {}
  for _, r in pairs(self:DB().raids) do table.insert(out, r) end
  table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
  return out
end

function CH:Raid(id) return id and self:DB().raids[id] end

-- a player's spec on a raid ("Restoration"), or nil; with boss, the one they
-- played on that boss (a tank who went fury or arms for a fight)
local function specOf(raid, i, boss)
  if boss and boss.ps then
    for j, sp in string.gfind(boss.ps, "(%d+):([^,]+)") do
      if tonumber(j) == tonumber(i) and sp ~= "Unknown" then return sp end
    end
  end
  local s = raid.sp and raid.sp[tonumber(i) or 0]
  if s and s ~= "" and s ~= "Unknown" then return s end
end
CH.spec = specOf

-- how often player i died on a boss
local function deathsOf(boss, i)
  for j, n in string.gfind(boss.x or "", "(%d+):(%d+)") do
    if tonumber(j) == tonumber(i) then return tonumber(n) end
  end
  return 0
end
CH.deaths = deathsOf

-- "Name:CLASS" -> name, class ("Warrior")
local function who(raid, i)
  local p = raid.pl[tonumber(i) or 0]
  if not p then return end
  local _, _, name, class = string.find(p, "^(.-):(%u*)$")
  if not name then return p end
  if class and class ~= "" then class = string.upper(string.sub(class, 1, 1)) .. string.lower(string.sub(class, 2)) end
  return name, class
end
CH.who = who

-- one boss's list: { {name, class, value, score} } best first
-- (read once per boss and kept: a boss's strings never change, a raid sent
-- again comes with new boss tables)
local parsed = setmetatable({}, { __mode = "k" })
function CH:Entries(raid, boss, metric)
  local per = parsed[boss]
  if not per then per = {} parsed[boss] = per end
  local key = (metric == "hps") and "hps" or "dps"
  if per[key] and per.raid == raid then return per[key] end
  if per.raid ~= raid then per.dps, per.hps, per.raid = nil, nil, raid end
  local out = {}
  local s = (metric == "hps") and boss.h or boss.d
  for i, v, sc in string.gfind(s or "", "(%d+):(%d+):(%d*)") do
    local name, class = who(raid, i)
    if name then
      table.insert(out, { name = name, class = class, value = tonumber(v), score = tonumber(sc), i = tonumber(i),
        spec = specOf(raid, i, boss), deaths = deathsOf(boss, i) })
    end
  end
  per[key] = out
  return out
end

-- the raid's healers: over the whole raid their healing beats their damage
-- (by boss it swung: a feral on Viscidus, 22 DPS and 23 HPS, went missing
-- from the damage list)
local healerSets = setmetatable({}, { __mode = "k" })
local function healers(self, raid)
  local out = healerSets[raid]
  if out then return out end
  local hv, dv = {}, {}
  out = {}
  for _, b in ipairs(raid.b or {}) do
    local w = math.max(1, b.s or 1)
    for _, e in ipairs(self:Entries(raid, b, "hps")) do hv[e.name] = (hv[e.name] or 0) + e.value * w end
    for _, e in ipairs(self:Entries(raid, b, "dps")) do dv[e.name] = (dv[e.name] or 0) + e.value * w end
  end
  for name, h in pairs(hv) do
    if not dv[name] or h > dv[name] then out[name] = true end
  end
  healerSets[raid] = out
  return out
end

-- the list for a boss (bossIndex) or the whole raid (nil): the whole raid's
-- value is, as on Chronicle, each player's damage (or healing) on all the
-- bosses over all the bosses' time: a boss they missed or did nothing on
-- counts as nothing, not left out. Its score, the average of their scores.
-- The raid's healers are left out of damage and its damage dealers out of
-- healing.
-- the trash's list: { {name, class, value, amount, i} }, kept like a boss's
local trashParsed = setmetatable({}, { __mode = "k" })
function CH:TrashEntries(raid, metric)
  local tr = raid and raid.tr
  if not tr then return {} end
  local per = trashParsed[tr]
  if not per then per = {} trashParsed[tr] = per end
  local key = (metric == "hps") and "hps" or "dps"
  if per[key] and per.raid == raid then return per[key] end
  if per.raid ~= raid then per.dps, per.hps, per.raid = nil, nil, raid end
  local out = {}
  for i, v, amount in string.gfind((key == "hps") and tr.h or tr.d, "(%d+):(%d+):(%d+)") do
    local name, class = who(raid, i)
    if name then
      table.insert(out, { name = name, class = class, value = tonumber(v), amount = tonumber(amount), i = tonumber(i),
        spec = specOf(raid, i), deaths = 0 })
    end
  end
  per[key] = out
  return out
end

-- the raid's time in combat: the bosses' (scope nil), the trash's ("trash")
-- or both ("all"); with bossIndex, that boss's
function CH:Secs(raid, bossIndex, scope, wipes)
  if not raid then return 0 end
  local secs = 0
  if bossIndex then
    local b = raid.b[bossIndex]
    if not b then return 0 end
    secs = b.s or 0
    if wipes then for _, w in ipairs(raid.wp or {}) do if w.n == b.n then secs = secs + w.s end end end
    return secs
  end
  if scope ~= "trash" then
    for _, b in ipairs(raid.b) do secs = secs + (b.s or 0) end
    if wipes then for _, w in ipairs(raid.wp or {}) do secs = secs + w.s end end
  end
  if scope and raid.tr then secs = secs + (raid.tr.s or 0) end
  return secs
end

-- the bosses wiped on and never killed: { {k = place in wp, n = name, c = wipes} }
function CH:WipedOnly(raid)
  local out, killed = {}, {}
  for _, b in ipairs(raid and raid.b or {}) do killed[b.n] = true end
  for k, w in ipairs(raid and raid.wp or {}) do
    if not killed[w.n] then table.insert(out, { k = k, n = w.n, c = w.c or 1 }) end
  end
  return out
end

-- the list for a boss wiped on only (k: its place in wp): what each did over its wipes
function CH:WipeRows(raid, k, metric)
  local w = raid and raid.wp and raid.wp[k]
  if not w then return {} end
  local heal = healers(self, raid)
  local dealt = {}
  for i in string.gfind(w.d, "(%d+):%d+") do dealt[tonumber(i)] = true end
  local rows = {}
  for i, amt in string.gfind((metric == "hps") and w.h or w.d, "(%d+):(%d+)") do
    local name, class = who(raid, i)
    -- (healers by the raid's kills; someone who only healed here, on healing)
    if name and ((metric == "hps") == (heal[name] and true or false) or (metric == "hps" and not dealt[tonumber(i)])) then
      table.insert(rows, { name = name, class = class, value = math.floor(tonumber(amt) / math.max(1, w.s) + 0.5),
        i = tonumber(i), spec = specOf(raid, i), deaths = 0 })
    end
  end
  table.sort(rows, function(x, y)
    if x.value ~= y.value then return x.value > y.value end
    return x.name < y.name
  end)
  return rows
end

-- a killed boss's place in wp (nil: no wipes on it)
function CH:WipeK(raid, bossIndex)
  local b = raid and bossIndex and raid.b[bossIndex]
  for k, w in ipairs(b and raid.wp or {}) do if w.n == b.n then return k end end
end

-- one wipe on its own (the m-th wipe on the k-th boss of wp), from the
-- details WrynnPost sends for it: what each did over that wipe; nil when the
-- details aren't here yet
function CH:AttemptRows(raid, k, m, metric)
  local det = self:Details(raid, self.AttemptB(k, m))
  if not det then return end
  local heal = healers(self, raid)
  local function sums(s)
    local out = {}
    for entry in string.gfind(s or "", "[^;]+") do
      local _, _, i, rest = string.find(entry, "^(%d+)~(.*)$")
      if i then
        local t = 0
        for amt in string.gfind(rest, "[^~%^]+~(%d+)~%d+~%d+") do t = t + tonumber(amt) end
        out[tonumber(i)] = t
      end
    end
    return out
  end
  local dealt = sums(det.d)
  local rows = {}
  local secs = math.max(1, det.s or 1)
  for i, amt in pairs((metric == "hps") and sums(det.h) or dealt) do
    local name, class = who(raid, i)
    if name and amt > 0 and ((metric == "hps") == (heal[name] and true or false) or (metric == "hps" and not dealt[i])) then
      table.insert(rows, { name = name, class = class, value = math.floor(amt / secs + 0.5), i = i, spec = specOf(raid, i), deaths = 0 })
    end
  end
  table.sort(rows, function(x, y)
    if x.value ~= y.value then return x.value > y.value end
    return x.name < y.name
  end)
  return rows
end

-- how many wipes the raid had (or on a boss), from WrynnPost 5.8.29
function CH:Wipes(raid, bossIndex)
  local n = 0
  local b = bossIndex and raid.b[bossIndex]
  for _, w in ipairs(raid and raid.wp or {}) do
    if not bossIndex or (b and w.n == b.n) then n = n + (w.c or 1) end
  end
  return n
end

-- the trash alone ("trash": each player's own trash DPS, as Chronicle has it);
-- or, adding up amounts over time, the bosses (one, bossIndex, or all) with
-- their wipes (wipes), the trash too ("all"): everything they did over all
-- that time, as Chronicle counts a report with its wipes. Scores and deaths:
-- from the kills (Chronicle scores kills only).
local function wipeAmounts(raid, w, metric)
  local out = {}
  for i, amt in string.gfind((metric == "hps") and w.h or w.d, "(%d+):(%d+)") do out[tonumber(i)] = tonumber(amt) end
  return out
end
local function scoped(self, raid, bossIndex, metric, scope, wipes)
  local heal = healers(self, raid)
  local function mine(name) return (metric == "hps") == (heal[name] and true or false) end
  local rows = {}
  if scope == "trash" then
    for _, e in ipairs(self:TrashEntries(raid, metric)) do
      if mine(e.name) then
        table.insert(rows, { name = e.name, class = e.class, value = e.value, i = e.i, spec = e.spec, deaths = 0 })
      end
    end
  else
    local acc, order = {}, {}
    local function into(i)
      local a = acc[i]
      if not a then
        local name, class = who(raid, i)
        if not name or not mine(name) then return nil end
        a = { name = name, class = class, sum = 0, i = i, spec = specOf(raid, i), deaths = 0, scores = 0, n = 0 }
        acc[i] = a
        table.insert(order, a)
      end
      return a
    end
    local bosses = bossIndex and { raid.b[bossIndex] } or raid.b
    local names = {}
    for _, b in ipairs(bosses) do
      names[b.n] = true
      for _, e in ipairs(self:Entries(raid, b, metric)) do
        local a = into(e.i)
        if a then
          a.sum = a.sum + e.value * math.max(1, b.s or 1)
          a.deaths = a.deaths + (e.deaths or 0)
          if e.score then a.scores, a.n = a.scores + e.score, a.n + 1 end
        end
      end
    end
    if wipes then
      for _, w in ipairs(raid.wp or {}) do
        if not bossIndex or names[w.n] then
          for i, amt in pairs(wipeAmounts(raid, w, metric)) do
            local a = into(i)
            if a then a.sum = a.sum + amt end
          end
        end
      end
    end
    if scope == "all" then
      for _, e in ipairs(self:TrashEntries(raid, metric)) do
        local a = into(e.i)
        if a then a.sum = a.sum + e.amount end
      end
    end
    local total = 0
    for _, b in ipairs(bosses) do total = total + math.max(1, b.s or 1) end
    if wipes then
      for _, w in ipairs(raid.wp or {}) do if not bossIndex or names[w.n] then total = total + w.s end end
    end
    if scope == "all" then total = total + ((raid.tr and raid.tr.s) or 0) end
    for _, a in ipairs(order) do
      table.insert(rows, { name = a.name, class = a.class, value = math.floor(a.sum / math.max(1, total) + 0.5),
        score = (not scope and a.n > 0) and math.floor(a.scores / a.n + 0.5) or nil,
        i = a.i, spec = a.spec, deaths = a.deaths })
    end
  end
  table.sort(rows, function(x, y)
    if x.value ~= y.value then return x.value > y.value end
    return x.name < y.name
  end)
  return rows
end

function CH:Rows(raid, bossIndex, metric, scope, wipes)
  if not raid then return {} end
  if bossIndex then scope = nil end
  if scope and not raid.tr then return {} end
  if wipes and not raid.wp then wipes = nil end
  if scope or wipes then return scoped(self, raid, bossIndex, metric, scope, wipes) end
  local bosses = bossIndex and { raid.b[bossIndex] } or raid.b
  local acc, order = {}, {}
  local heal = healers(self, raid)
  local total = 0
  for _, b in ipairs(bosses) do if b then total = total + math.max(1, b.s or 1) end end
  for _, b in ipairs(bosses) do
    if b then
      for _, e in ipairs(self:Entries(raid, b, metric)) do
        local isHealer = heal[e.name]
        if (metric == "hps") == (isHealer and true or false) then
          local a = acc[e.name]
          if not a then
            a = { name = e.name, class = e.class, sum = 0, secs = 0, scores = 0, n = 0, i = e.i, spec = e.spec, deaths = 0 }
            acc[e.name] = a
            table.insert(order, a)
          end
          local w = math.max(1, b.s or 1)
          a.sum, a.secs = a.sum + e.value * w, a.secs + w
          a.deaths = a.deaths + (e.deaths or 0)
          if e.score then a.scores, a.n = a.scores + e.score, a.n + 1 end
        end
      end
    end
  end
  local rows = {}
  for _, a in ipairs(order) do
    table.insert(rows, { name = a.name, class = a.class, value = math.floor(a.sum / math.max(1, total) + 0.5),
      score = a.n > 0 and math.floor(a.scores / a.n + 0.5) or nil, i = a.i, spec = a.spec, deaths = a.deaths })
  end
  table.sort(rows, function(x, y)
    if x.value ~= y.value then return x.value > y.value end
    return x.name < y.name
  end)
  return rows
end

-- the guild board: average DPS / HPS per boss kill over the last 30 days
-- (or, with from, the 30 days before that: for the trend), best first, the
-- average score beside it. Tanks aren't on the damage board: not where they
-- played Protection, nor on a boss they tanked (a fury-prot tank's damage).
-- best: the fight it was best in (raid id, boss), to open it from the board.
function CH:Board(metric, days, from)
  local now = time() - (from or 0) * 86400
  local cut = now - (days or self.BOARD_DAYS) * 86400
  local acc, order = {}, {}
  for _, raid in ipairs(self:Raids()) do
    if (raid.t or 0) >= cut and (raid.t or 0) < now then
      for i, b in ipairs(raid.b) do
        local tanked = {}
        if metric == "dps" then
          for j in string.gfind(b.tk or "", "(%d+):[^,]*") do tanked[tonumber(j)] = true end
        end
        for _, r in ipairs(self:Rows(raid, i, metric)) do
          if not (metric == "dps" and (r.spec == "Protection" or tanked[r.i])) then
            local a = acc[r.name]
            if not a then
              a = { name = r.name, class = r.class, sum = 0, n = 0, scores = 0, sn = 0, best = 0, deaths = 0 }
              acc[r.name] = a
              table.insert(order, a)
            end
            a.sum, a.n = a.sum + (r.value or 0), a.n + 1
            a.deaths = a.deaths + (r.deaths or 0)
            a.spec = a.spec or r.spec
            if r.score then a.scores, a.sn = a.scores + r.score, a.sn + 1 end
            if (r.value or 0) > a.best then a.best, a.bestRaid, a.bestBoss = r.value, raid.id, i end
          end
        end
      end
    end
  end
  local rows = {}
  for _, a in ipairs(order) do
    if a.n >= self.BOARD_MIN then
      table.insert(rows, { name = a.name, class = a.class, value = math.floor(a.sum / a.n + 0.5), n = a.n,
        score = a.sn > 0 and math.floor(a.scores / a.sn + 0.5) or nil, best = a.best,
        bestRaid = a.bestRaid, bestBoss = a.bestBoss, deaths = a.deaths, spec = a.spec })
    end
  end
  table.sort(rows, function(x, y)
    if x.value ~= y.value then return x.value > y.value end
    if x.n ~= y.n then return x.n > y.n end
    return x.name < y.name
  end)
  return rows
end

-- the last 30 days of damage (or healing), boss by boss: each boss's best
-- single fight { boss, name, class, value, raid, b, kills }, the bosses of the
-- newest raids first; with class, that class's best only. Tanks' damage is
-- left out as on the board. out.fights: the boss kills counted.
function CH:BossTops(metric, class, days)
  local cut = time() - (days or self.BOARD_DAYS) * 86400
  local byBoss, order, fights = {}, {}, 0
  for _, raid in ipairs(self:Raids()) do
    if (raid.t or 0) >= cut then
      for i, b in ipairs(raid.b) do
        fights = fights + 1
        local tanked = {}
        if metric == "dps" then
          for j in string.gfind(b.tk or "", "(%d+):[^,]*") do tanked[tonumber(j)] = true end
        end
        local top = byBoss[b.n]
        if not top then
          top = { boss = b.n, kills = 0 }
          byBoss[b.n] = top
          table.insert(order, top)
        end
        top.kills = top.kills + 1
        for _, r in ipairs(self:Rows(raid, i, metric)) do
          if (not class or r.class == class) and not (metric == "dps" and (r.spec == "Protection" or tanked[r.i]))
            and (r.value or 0) > (top.value or 0) then
            top.name, top.class, top.value, top.raid, top.b = r.name, r.class, r.value, raid.id, i
          end
        end
      end
    end
  end
  local out = {}
  for _, top in ipairs(order) do if top.name then table.insert(out, top) end end
  out.fights = fights
  return out
end

-- name -> its average on the board of the 30 days before these: the trend
function CH:Before(metric)
  local out = {}
  for _, r in ipairs(self:Board(metric, self.BOARD_DAYS, self.BOARD_DAYS)) do out[r.name] = r.value end
  return out
end

---------------------------------------------------------------------------
-- Records: the guild's best on each boss, and its kill times
---------------------------------------------------------------------------
-- { {boss, dps = {name, class, value, raid, b}, hps = ..., fastest = {s, raid, b},
--    kills = { {t, s, raid, b} } oldest first, wipes, pull (the first kill's
--    pull: wipes before it + 1), first = {name, class, n} (first to die most)} }
-- in the order first killed; then bosses wiped on and never killed (no kills)
-- With name: only the raids they were in, and their own best damage and
-- healing on each boss (with their place in that fight).
function CH:Records(name)
  local byBoss, order, firsts = {}, {}, {}
  local function present(raid)
    for i = 1, table.getn(raid.pl) do if who(raid, i) == name then return true end end
  end
  local raids = self:Raids()
  local function recOf(name)
    local rec = byBoss[name]
    if not rec then
      rec = { boss = name, kills = {}, wipes = 0 }
      byBoss[name] = rec
    end
    return rec
  end
  for k = table.getn(raids), 1, -1 do
   local raid = raids[k]
   if not name or present(raid) then
    for boss, n in string.gfind(raid.wu or "", "([^:,]+):(%d+)") do
      local rec = recOf(boss)
      rec.wipes = rec.wipes + tonumber(n)
    end
    for i, b in ipairs(raid.b) do
      local rec = recOf(b.n)
      if table.getn(rec.kills) == 0 then
        table.insert(order, rec)
        rec.pull = rec.wipes + (b.w or 0) + 1
      end
      rec.wipes = rec.wipes + (b.w or 0)
      -- who died first
      local _, _, fi = string.find(b.dl or "", "^(%d+):")
      local fname, fclass
      if fi then fname, fclass = who(raid, fi) end
      if fname then
        firsts[b.n] = firsts[b.n] or {}
        local f = firsts[b.n][fname] or { name = fname, class = fclass, n = 0 }
        f.n = f.n + 1
        firsts[b.n][fname] = f
      end
      table.insert(rec.kills, { t = raid.t, s = b.s, raid = raid.id, b = i })
      if (b.s or 0) > 0 and (not rec.fastest or b.s < rec.fastest.s) then rec.fastest = { s = b.s, raid = raid.id, b = i } end
      for _, metric in ipairs({ "dps", "hps" }) do
        local rows, top, place = self:Rows(raid, i, metric), nil, nil
        if name then
          for j, r in ipairs(rows) do if r.name == name then top, place = r, j end end
        else
          top = rows[1]
        end
        if top and (not rec[metric] or top.value > rec[metric].value) then
          rec[metric] = { name = top.name, class = top.class, value = top.value, raid = raid.id, b = i, t = raid.t,
            place = place, of = table.getn(rows) }
        end
      end
    end
   end
  end
  for _, rec in ipairs(order) do
    for _, f in pairs(firsts[rec.boss] or {}) do
      if not rec.first or f.n > rec.first.n or (f.n == rec.first.n and f.name < rec.first.name) then rec.first = f end
    end
  end
  -- not killed yet
  local open = {}
  for _, rec in pairs(byBoss) do if table.getn(rec.kills) == 0 then table.insert(open, rec) end end
  table.sort(open, function(x, y) return x.boss < y.boss end)
  for _, rec in ipairs(open) do table.insert(order, rec) end
  return order
end

---------------------------------------------------------------------------
-- Deaths and tanks (from the bot's b.dl and b.tk)
---------------------------------------------------------------------------
-- who died on a boss, in order: { {name, class, i, sec, by} }
function CH:DeathList(raid, boss)
  local out = {}
  for i, sec, by in string.gfind(boss and boss.dl or "", "(%d+):(%d+):([^,]*)") do
    local name, class = who(raid, i)
    if name then table.insert(out, { name = name, class = class, i = tonumber(i), sec = tonumber(sec), by = by }) end
  end
  return out
end

-- a boss's tanks (whoever took a quarter or more of its melee):
-- { {name, class, i, swings, avoided, blocked, crits, dtps, avoid (0..1)} }
-- the raid's boss tanks: whoever tanked a boss of it (by their place in pl)
local bossTankers = setmetatable({}, { __mode = "k" })
local function tankedABoss(raid)
  local set = bossTankers[raid]
  if set then return set end
  set = {}
  for _, b in ipairs(raid.b or {}) do
    for i in string.gfind(b.tk or "", "(%d+):[^,]*") do set[tonumber(i)] = true end
  end
  bossTankers[raid] = set
  return set
end

function CH:Tanks(raid, boss)
  local out = {}
  -- on the trash, only the raid's boss tanks: trash turns on a damage
  -- dealer or a healer often enough to look like tanking
  local only = boss and boss.trash and tankedABoss(raid)
  for entry in string.gfind(boss and boss.tk or "", "[^,]+") do
    local _, _, i, n, a, bl, c, dt, rest = string.find(entry, "^(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):?(.*)$")
    local name, class
    if i then name, class = who(raid, i) end
    n = tonumber(n or 0)
    if name and n > 0 and (not only or only[tonumber(i)]) then
      -- (v4: estimated threat a second and the build)
      local _, _, tps, style = string.find(rest or "", "^(%d*):?(%a*)")
      table.insert(out, { name = name, class = class, i = tonumber(i), swings = n, avoided = tonumber(a),
        blocked = tonumber(bl), crits = tonumber(c), dtps = tonumber(dt), avoid = tonumber(a) / n,
        deaths = deathsOf(boss, i), spec = specOf(raid, i, boss), tps = tonumber(tps or ""),
        style = CH.STYLES[style or ""] })
    end
  end
  return out
end

-- a tank's build, as the bot read it from the abilities they used
CH.STYLES = { D = "Deep Prot", F = "Fury-Prot", A = "Arms-Prot", B = "Bear", P = "Paladin" }

---------------------------------------------------------------------------
-- The tank score (0-100): each time someone tanked a boss.
--   threat 45: Chronicle's rank for their damage on that boss (0-100, among
--   everyone of their spec on the server who killed it: a tank's threat is
--   mostly its damage) 25, their lead over the raid's top damage dealer 10,
--   few boss swings on others (aggro lost) 10;
--   little damage per boss hit that landed 20 (armour, blocks, cooldowns);
--   few frontal hits (cleaves) into the raid 10; swings avoided or blocked
--   10, few crits taken 5; the boss's debuffs kept up 10 (Sunder Armor at 5
--   stacks half of it, an attack power and an attack speed debuff a quarter
--   each).
-- Then times how long they lived: no deaths 1; a death 0.5 at the pull up
-- to 0.9 at the kill, and a tenth less for each more.
-- The parts other than Chronicle's rank compare them with the guild's other
-- tankings, by how big the gap is (a little worse is a little lower, not the
-- bottom): with those of the same boss when there are 3 or more, else with
-- every tanking of the last 30 days (damage per hit only ever with the same
-- boss: it depends on the boss). A main tank (most of the boss's swings) and
-- an off-tank (a third or less of the main tank's) are compared each with
-- their own kind on what depends on it (threat, damage per hit, avoidance,
-- crits) when there are 3 or more of them. Without Chronicle's rank (an
-- older bot) the threat counts the log's estimated threat a second instead.
---------------------------------------------------------------------------
CH.TANK_WEIGHTS = { rank = 25, lead = 10, pulls = 10, hit = 20, cleaves = 10, mitig = 10, crits = 5, debuffs = 10 }
local TANK_LOW = { pulls = true, hit = true, cleaves = true, crits = true }
-- (compared with every tanking when the boss has few: these don't depend on the boss)
local TANK_ANY_BOSS = { lead = true, pulls = true, cleaves = true, mitig = true, crits = true }
-- (compared with tanks of the same kind, main or off: these depend on it)
local TANK_BY_ROLE = { lead = true, hit = true, mitig = true, crits = true, tps = true }
CH.OFF_TANK = 0.6     -- fewer swings than this share of the fight's top tank's: an off-tank

-- how much a tanking counts, by how long they lived (0.5..1): deaths on the
-- boss, and the second of the first (nil: unknown, counted as halfway)
function CH.Survived(deaths, sec, secs)
  deaths = deaths or 0
  if deaths <= 0 then return 1 end
  local alive = 0.5
  if sec and secs and secs > 0 then alive = math.max(0, math.min(1, sec / secs)) end
  return (0.5 + 0.4 * alive) * math.pow(0.9, deaths - 1)
end

-- the boss's debuffs as one number (0-100): armour half, attack power and speed a quarter each
function CH.Debuffs(db)
  if type(db) ~= "string" then return nil end
  local _, _, a, p, s = string.find(db, "^(%d+):(%d+):(%d+)$")
  if not a then return nil end
  return 0.5 * tonumber(a) + 0.25 * tonumber(p) + 0.25 * tonumber(s)
end

-- where v stands against the others in list (0..1, 0.5 = level): for each
-- other, half a point more or less by the share it is better or worse by
local function standing(list, v, low)
  if v == nil then return 0.5 end
  local sum, n, skipped = 0, 0, false
  for _, x in ipairs(list) do
    if x == v and not skipped then
      skipped = true
    else
      local top = math.max(math.abs(v), math.abs(x))
      local d = top > 0 and (v - x) / top or 0
      if low then d = -d end
      sum, n = sum + 0.5 + 0.5 * d, n + 1
    end
  end
  if n == 0 then return 0.5 end
  return sum / n
end
CH.standing = standing

-- a tank's damage taken per boss hit that landed (not avoided), or nil
function CH.PerHit(t, b)
  local landed = (t.swings or 0) - (t.avoided or 0)
  if not (t.dtps and b and (b.s or 0) > 0 and landed > 0) then return nil end
  return math.floor(t.dtps * b.s / landed + 0.5)
end

-- Chronicle's rank (0-100) for a player's damage on a boss, or nil
function CH:RankOn(raid, b, name)
  for _, e in ipairs(self:Entries(raid, b, "dps")) do
    if e.name == name then return e.score end
  end
end

-- the live threat kept for a boss of a raid (livelog.lua), or nil: the
-- same boss, killed in the hours after the raid's start
function CH:Live(raid, b)
  local d = self:DB()
  if type(d.live) ~= "table" or not (raid and raid.t and b and b.n) then return nil end
  for _, rec in ipairs(d.live) do
    if (rec.key == b.n or (rec.n and rec.n[b.n])) and rec.t >= raid.t - 600 and rec.t <= raid.t + 10 * 3600 then
      return rec
    end
  end
end

-- from the live threat: a tank's real threat a second, its lead over the
-- others' best, and how often others took the boss (nil without it)
local function measured(rec, tanks, name)
  local mine = rec.p[name]
  if not mine then return nil end
  local secs, top, pulls = math.max(1, rec.s or 1), 0, 0
  for who, r in pairs(rec.p) do
    if not tanks[who] then
      top = math.max(top, r.th / secs)
      pulls = pulls + (r.took or 0)
    end
  end
  local tps = mine.th / secs
  return { tps = math.floor(tps + 0.5), lead = top > 0 and tps / top or nil, pulls = pulls }
end

-- every tanking of the last `days`: { {raid, bi, boss, t (a CH:Tanks row), parts, score} }
-- the raid's trash as a fight of its own, for the tanks (all its fights
-- together), or nil; kept for as long as the raid is
local trashBosses = setmetatable({}, { __mode = "k" })
function CH:TrashBoss(raid)
  local tr = raid and raid.tr
  if not (tr and tr.tk and tr.tk ~= "" and (tr.ts or 0) > 0) then return nil end
  local b = trashBosses[tr]
  if not b then
    b = { n = "Trash", s = tr.ts, tk = tr.tk, pu = tr.pu, cl = tr.cl, tp = tr.tp, trash = true }
    trashBosses[tr] = b
  end
  return b
end

-- each wipe as a fight of its own, for the tanks: { n, s, tk, pu, cl, tp,
-- wipe = m, k = its boss's place in wp, bi = its details number }
local wipeFights = setmetatable({}, { __mode = "k" })
function CH:WipeFights(raid)
  local wp = raid and raid.wp
  if not wp then return {} end
  local out = wipeFights[wp]
  if out then return out end
  out = {}
  for k, w in ipairs(wp) do
    for m, t in ipairs(w.t or {}) do
      if t.tk and t.tk ~= "" then
        table.insert(out, { n = w.n, s = (w.a and w.a[m]) or math.floor(w.s / math.max(1, w.c or 1)), tk = t.tk,
          pu = t.pu, cl = t.cl, tp = t.tp, wipe = m, k = k, bi = self.AttemptB(k, m) })
      end
    end
  end
  wipeFights[wp] = out
  return out
end

function CH:TankEntries(days)
  local cut = time() - (days or self.BOARD_DAYS) * 86400
  -- (kept until a raid comes in or goes: CH:Touch)
  local ck = days or 0
  if self.tankCache and self.tankCache[ck] then return self.tankCache[ck] end
  local list, byBoss = {}, {}
  for _, raid in ipairs(self:Raids()) do
    if (raid.t or 0) >= cut then
      -- the bosses, then the trash (bi 0; scored against other trash only)
      local fights = {}
      for bi, b in ipairs(raid.b) do fights[bi] = b end
      local tb = self:TrashBoss(raid)
      if tb then fights[0] = tb end
      -- (and each wipe: bi its details number; scored against wipes on the same boss)
      local order = {}
      for bi = (tb and 0 or 1), table.getn(raid.b) do table.insert(order, { bi, fights[bi] }) end
      for _, f in ipairs(self:WipeFights(raid)) do table.insert(order, { f.bi, f }) end
      for _, o in ipairs(order) do
        local bi, b = o[1], o[2]
        local tks, live = self:Tanks(raid, b), (not b.trash and not b.wipe) and self:Live(raid, b) or nil
        local tankSet, most = {}, 0
        for _, t in ipairs(tks) do tankSet[t.name] = true; most = math.max(most, t.swings) end
        -- the first death of each (v9: the seconds are right)
        local firstDeath = {}
        if (raid.v or 1) >= 9 then
          for _, dd in ipairs(self:DeathList(raid, b)) do
            if not firstDeath[dd.name] then firstDeath[dd.name] = dd.sec end
          end
        end
        for _, t in ipairs(tks) do
          local e = { raid = raid, bi = bi, boss = b, t = t, trash = b.trash, wipe = b.wipe,
            role = (t.swings < most * self.OFF_TANK) and "off" or "main", died = firstDeath[t.name] }
          local mins = math.max(1, b.s or 60) / 60
          e.v = {
            rank = self:RankOn(raid, b, t.name), tps = t.tps,
            lead = (t.tps and b.tp and b.tp > 0) and t.tps / b.tp or nil,
            pulls = b.pu and b.pu / mins, cleaves = b.cl and b.cl / mins,
            hit = CH.PerHit(t, b), mitig = (t.avoided + t.blocked) / math.max(1, t.swings),
            crits = t.crits / math.max(1, t.swings), deaths = t.deaths, debuffs = CH.Debuffs(b.db),
          }
          -- the server's own threat, when someone recorded it: the lead and
          -- the aggro lost are real (the threat a second stays the log's
          -- estimate, so every fight of a boss is on the same scale)
          local m = live and measured(live, tankSet, t.name)
          if m then
            e.live = m
            if m.lead then e.v.lead = m.lead end
            e.v.pulls = m.pulls / mins
          end
          table.insert(list, e)
          local group = b.wipe and ("wipe|" .. b.n) or b.n
          byBoss[group] = byBoss[group] or {}
          table.insert(byBoss[group], e)
        end
      end
    end
  end
  -- each part's values of a set of tankings: { part = {values} }, all of
  -- them and by kind (main or off)
  local function columns(es)
    local cols = { main = {}, off = {} }
    for k in pairs(self.TANK_WEIGHTS) do cols[k], cols.main[k], cols.off[k] = {}, {}, {} end
    cols.tps, cols.main.tps, cols.off.tps = {}, {}, {}
    for _, e in ipairs(es) do
      for k in pairs(cols.main) do
        if e.v[k] ~= nil then
          table.insert(cols[k], e.v[k])
          table.insert(cols[e.role][k], e.v[k])
        end
      end
    end
    return cols
  end
  -- every boss tanking's values, for the parts that don't depend on the boss
  -- (the trash's left out: boss scores stay as they were)
  local bossOnly = {}
  for _, e in ipairs(list) do if not e.trash and not e.wipe then table.insert(bossOnly, e) end end
  local all = columns(bossOnly)
  -- the values to compare e's part k with: the same boss's, of the same kind
  -- when there are 3 or more; else every boss's (for what doesn't depend on it)
  local function against(cols, e, k)
    if TANK_BY_ROLE[k] and table.getn(cols[e.role][k]) >= 3 then return cols[e.role][k] end
    if not TANK_ANY_BOSS[k] or table.getn(cols[k]) >= 3 then return cols[k] end
    if TANK_BY_ROLE[k] and table.getn(all[e.role][k]) >= 3 then return all[e.role][k] end
    return all[k]
  end
  for _, group in pairs(byBoss) do
    local cols = columns(group)
    for _, e in ipairs(group) do
      local sum, parts = 0, {}
      for k, w in pairs(self.TANK_WEIGHTS) do
        local st
        if k == "rank" then
          -- Chronicle's own rank; else the estimated threat against the others on the boss
          st = e.v.rank and math.max(0, math.min(1, e.v.rank / 100)) or standing(against(cols, e, "tps"), e.v.tps)
        else
          st = standing(against(cols, e, k), e.v[k], TANK_LOW[k])
        end
        parts[k] = st
        sum = sum + st * w
      end
      -- how long they lived: the whole score shrinks
      parts.deaths = CH.Survived(e.v.deaths, e.died, e.boss.s)
      e.parts, e.score = parts, math.floor(sum * parts.deaths + 0.5)
    end
  end
  self.tankCache = self.tankCache or {}
  self.tankCache[ck] = list
  return list
end

-- a tanking's score (from CH:TankEntries), or nil
function CH:TankScore(raid, bi, name)
  for _, e in ipairs(self:TankEntries(self:TankDays(raid))) do
    if e.raid == raid and e.bi == bi and e.t.name == name then return e.score, e end
  end
end

CH.TANK_MIN = 3   -- bosses tanked, to be on the tank board
CH.TANK_SURE = 2  -- a board's average is pulled toward 50 as if by this many middling fights

-- the days of tanking a raid's scores come from: the last 30, or all kept
-- for a raid older than that
function CH:TankDays(raid)
  if raid and (raid.t or 0) < time() - self.BOARD_DAYS * 86400 then return self.KEEP_DAYS end
  return nil
end

-- the tank board: over the last 30 days, each tank's average tank score
-- (CH:TankEntries), best first; with the share of boss swings avoided,
-- blocks, crits taken, damage and threat a second, deaths, their build and
-- the average of each part of the score. best: their best-scored fight.
-- With raid: that raid's tanks only (a boss is enough to be on it).
-- Wipes: with each wipe's tanking too (a raid's, WrynnPost 5.8.31). pick: one
-- boss, "Name" (its kill, and its wipes with wipes), "Name#0" (the kill),
-- "Name#m" (its m-th wipe)
function CH.TankFits(e, scope, wipes, pick)
  if pick then
    local _, _, n, m = string.find(pick, "^(.-)#(%d+)$")
    n, m = n or pick, tonumber(m)
    if e.trash or e.boss.n ~= n then return false end
    if m then return (m == 0 and not e.wipe) or (m > 0 and e.boss.wipe == m) end
    return not e.wipe or (wipes and true or false)
  end
  if e.wipe then return (wipes and scope ~= "trash") and true or false end
  -- the bosses (scope nil), the trash ("trash") or both ("all")
  return (scope == "all") or ((scope == "trash") == (e.trash and true or false))
end

function CH:TankBoard(days, raid, scope, wipes, pick)
  local acc, order = {}, {}
  if raid and not days then days = self:TankDays(raid) end
  if not raid then wipes, pick = nil, nil end
  for _, e in ipairs(self:TankEntries(days)) do
   if (not raid or e.raid == raid) and CH.TankFits(e, scope, wipes, pick) then
    local t = e.t
    local a = acc[t.name]
    if not a then
      a = { name = t.name, class = t.class, n = 0, swings = 0, avoided = 0, blocked = 0, crits = 0, dt = 0, deaths = 0,
        hit = 0, hitN = 0,
        score = 0, tps = 0, tpsN = 0, parts = {}, styles = {}, best = -1 }
      acc[t.name] = a
      table.insert(order, a)
    end
    a.n = a.n + 1
    a.swings, a.avoided, a.blocked, a.crits = a.swings + t.swings, a.avoided + t.avoided, a.blocked + t.blocked, a.crits + t.crits
    a.dt, a.deaths, a.score = a.dt + t.dtps, a.deaths + t.deaths, a.score + (e.score or 0)
    if t.tps then a.tps, a.tpsN = a.tps + t.tps, a.tpsN + 1 end
    if e.v and e.v.hit then a.hit, a.hitN = a.hit + e.v.hit, a.hitN + 1 end
    for k, v in pairs(e.parts or {}) do a.parts[k] = (a.parts[k] or 0) + v end
    if t.style then a.styles[t.style] = (a.styles[t.style] or 0) + 1 end
    a.spec = a.spec or t.spec
    if (e.score or 0) > a.best then a.best, a.bestRaid, a.bestBoss = e.score or 0, e.raid.id, e.bi end
   end
  end
  local rows = {}
  for _, a in ipairs(order) do
    if a.n >= (raid and 1 or self.TANK_MIN) then
      local style, most = nil, 0
      for st, c in pairs(a.styles) do if c > most then style, most = st, c end end
      local parts = {}
      for k, v in pairs(a.parts) do parts[k] = v / a.n end
      -- few fights say little: the average leans toward a middling 50
      local k = self.TANK_SURE
      local avg = math.floor(a.score / a.n + 0.5)
      local score = math.floor((a.score + 50 * k) / (a.n + k) + 0.5)
      table.insert(rows, { name = a.name, class = a.class, n = a.n, swings = a.swings, avoided = a.avoided,
        blocked = a.blocked, crits = a.crits, avoid = a.avoided / math.max(1, a.swings),
        score = score, value = score, avg = avg, parts = parts, style = style,
        hit = a.hitN > 0 and math.floor(a.hit / a.hitN + 0.5) or nil,
        tps = a.tpsN > 0 and math.floor(a.tps / a.tpsN + 0.5) or nil,
        dtps = math.floor(a.dt / a.n + 0.5), deaths = a.deaths, spec = a.spec,
        bestRaid = a.bestRaid, bestBoss = a.bestBoss, bestScore = a.best })
    end
  end
  table.sort(rows, function(x, y)
    if x.score ~= y.score then return x.score > y.score end
    if x.n ~= y.n then return x.n > y.n end
    return x.name < y.name
  end)
  -- the place among tanks of the same build
  local seen = {}
  for _, r in ipairs(rows) do
    if r.style then
      seen[r.style] = (seen[r.style] or 0) + 1
      r.stylePlace = seen[r.style]
    end
  end
  for _, r in ipairs(rows) do if r.style then r.styleOf = seen[r.style] end end
  return rows
end

-- the best of a class on a boss over the last 30 days: {name, value, raid, b}
function CH:ClassBest(bossName, metric, class, days)
  local cut = time() - (days or self.BOARD_DAYS) * 86400
  local best
  for _, raid in ipairs(self:Raids()) do
    if (raid.t or 0) >= cut then
      for bi, b in ipairs(raid.b) do
        if b.n == bossName then
          for _, r in ipairs(self:Rows(raid, bi, metric)) do
            if r.class == class and (not best or r.value > best.value) then
              best = { name = r.name, class = r.class, value = r.value, raid = raid.id, b = bi }
            end
          end
        end
      end
    end
  end
  return best
end

---------------------------------------------------------------------------
-- The consumes check (officers): who went without
---------------------------------------------------------------------------
-- groups an officer can ask for; an item counts for a group when its name
-- matches one of the patterns
CH.CONSUME_GROUPS = {
  { key = "flask", label = "Flask", match = { "^Flask of" } },
  { key = "elixir", label = "Elixir", match = { "Elixir", "Concoction", "^Juju Power", "^Juju Might", "Firewater",
    "Mageblood", "^R%.O%.I%.D%.S", "Scorpok", "Cerebral Cortex", "Lung Juice" } },
  { key = "food", label = "Food", match = { "^Food", "Sunfruit" } },
  { key = "prot", label = "Protection potion", match = { "Protection Potion" } },
}

-- everyone in the raid's log: { {name, class, missing = {labels}, has = {labels}} }
-- want: key -> true. nil when the consumables aren't here yet.
function CH:ConsumeCheck(raid, want)
  local list = self:Consumes(raid)
  if not list then return end
  local byName = {}
  for _, p in ipairs(list) do byName[p.name] = p end
  local out = {}
  for i in ipairs(raid.pl) do
    local name, class = who(raid, i)
    if name then
      local p = byName[name]
      local row = { name = name, class = class, missing = {}, has = {} }
      for _, g in ipairs(self.CONSUME_GROUPS) do
        if want[g.key] then
          local ok
          for _, it in ipairs(p and p.items or {}) do
            for _, m in ipairs(g.match) do if string.find(it.name, m) then ok = true end end
          end
          table.insert(ok and row.has or row.missing, g.label)
        end
      end
      table.insert(out, row)
    end
  end
  table.sort(out, function(x, y)
    local a, b = table.getn(x.missing), table.getn(y.missing)
    if a ~= b then return a > b end
    return x.name < y.name
  end)
  return out
end

---------------------------------------------------------------------------
-- Personal bests: each player's best on each boss, kept past the raids
---------------------------------------------------------------------------
function CH:PB(name, boss, metric)
  local pb = self:DB().pb
  return pb and pb[name] and pb[name][boss] and pb[name][boss][metric]
end

-- a raid's numbers against everyone's bests; the ones beaten (an earlier
-- best there, and this one higher) are returned: { {name, boss, metric, value, was} }
function CH:Bests(raid)
  local d = self:DB()
  d.pb = d.pb or {}
  local beaten = {}
  for i, b in ipairs(raid.b) do
    for _, metric in ipairs({ "dps", "hps" }) do
      for _, r in ipairs(self:Rows(raid, i, metric)) do
        local p = d.pb[r.name] or {}
        d.pb[r.name] = p
        p[b.n] = p[b.n] or {}
        local cur = p[b.n][metric]
        if not cur or r.value > cur.v then
          if cur and cur.id ~= raid.id then
            table.insert(beaten, { name = r.name, boss = b.n, metric = metric, value = r.value, was = cur.v })
          end
          p[b.n][metric] = { v = r.value, id = raid.id, t = raid.t, b = i }
        end
      end
    end
  end
  return beaten
end

---------------------------------------------------------------------------
-- Details: abilities and consumables, asked for when looked at
---------------------------------------------------------------------------
CH.DETAIL_RAIDS = 14    -- details kept for the raids looked at last
CH.DETAIL_GAP = 30      -- seconds between asks for the same thing
CH.DETAIL_V = 3         -- details older than this are asked for once more (2: protection potions by spell, 3: Elixir of Rapid Growth)

-- the details' number for the trash and for the bosses and trash together
-- (a boss is its place from 1, all the bosses 0)
CH.TRASH_B, CH.ALL_B = 900, 901
-- (+ 1000: with the wipes; the trash has none)
CH.WIPES_B = 1000
CH.WIPED_B = 500 -- (+ k: the k-th boss of the wipes, never killed; always with the wipes)
-- (3000 + (k - 1) * 50 + m: the m-th wipe on the k-th boss of the wipes, on its own)
CH.ATTEMPT_B = 3000
function CH.AttemptB(k, m) return CH.ATTEMPT_B + (k - 1) * 50 + m end

-- what a details number shows: { boss = index, scope, wipes, k = place in wp,
-- m = the one wipe, label }
function CH:Picked(raid, b)
  local v = {}
  if b > self.ATTEMPT_B then
    v.k, v.m = math.floor((b - self.ATTEMPT_B - 1) / 50) + 1, math.mod(b - self.ATTEMPT_B - 1, 50) + 1
  else
    v.wipes = b >= self.WIPES_B or nil
    local base = math.mod(b, self.WIPES_B)
    if base > self.WIPED_B and base < self.TRASH_B then v.k = base - self.WIPED_B
    elseif base == self.TRASH_B then v.scope = "trash"
    elseif base == self.ALL_B then v.scope = "all"
    elseif base > 0 then v.boss = base end
  end
  local w = v.k and raid.wp and raid.wp[v.k]
  if v.k and w then
    for i, x in ipairs(raid.b) do if x.n == w.n then v.boss = i end end
    if not v.m then v.wipes = true end
  end
  local name = (w and w.n) or (v.boss and raid.b[v.boss] and raid.b[v.boss].n)
  v.label = (v.m and (name .. "  ·  Wipe " .. v.m)) or (v.k and (name .. "  ·  Wipes"))
    or ((name or (v.scope == "trash" and "Trash") or (v.scope == "all" and "Bosses + Trash") or "Bosses")
      .. (v.wipes and " + Wipes" or ""))
  return v
end

-- the list for what a details number shows (nil: a wipe's details not here yet)
function CH:PickedRows(raid, b, metric)
  local v = self:Picked(raid, b)
  if v.m then return self:AttemptRows(raid, v.k, v.m, metric) end
  if v.k and not v.boss then return self:WipeRows(raid, v.k, metric) end
  return self:Rows(raid, v.boss, metric, v.scope, v.wipes)
end

-- its time in combat
function CH:PickedSecs(raid, b)
  local v = self:Picked(raid, b)
  local w = v.k and raid.wp and raid.wp[v.k]
  if v.m then
    local det = self:Details(raid, b)
    return (w and w.a and w.a[v.m]) or (det and det.s) or 0
  end
  if v.k and not v.boss then return w and w.s or 0 end
  return self:Secs(raid, v.boss, v.scope, v.wipes)
end
function CH.ScopeB(scope, boss, wipes)
  if scope == "trash" then return CH.TRASH_B end
  local b = (scope == "all") and CH.ALL_B or (boss or 0)
  if wipes then b = b + CH.WIPES_B end
  return b
end

function CH:Details(raid, b)
  local det = raid and self:DB().det
  return det and det[raid.id] and det[raid.id][b or 0]
end

-- ask the bot (once in a while); false when we have it or can't ask
function CH:AskDetails(raid, b)
  b = b or 0
  if not raid then return false end
  local have = self:Details(raid, b)
  local k = raid.id .. "#" .. b
  -- (kept from an older bot: asked once more this session, still shown meanwhile)
  self.detRedo = self.detRedo or {}
  if have and ((have.v or 1) >= self.DETAIL_V or self.detRedo[k]) then return false end
  local RC = sepgp_raidcal
  if not (RC and self:Bot()) then return false end
  self.detAsked = self.detAsked or {}
  if self.detAsked[k] and GetTime() - self.detAsked[k] < self.DETAIL_GAP then return false end
  self.detAsked[k] = GetTime()
  if have then self.detRedo[k] = true end
  return RC:Send("RCHROND", { id = raid.id, b = b })
end

function CH:StoreDetails(t)
  if type(t) ~= "table" or type(t.id) ~= "string" then return end
  local raid = self:Raid(t.id)
  local b = tonumber(t.b)
  local base = b and math.mod(b, self.WIPES_B)
  local wipedOnly = base and base > self.WIPED_B and base < self.TRASH_B and b >= self.WIPES_B
    and raid and raid.wp and raid.wp[base - self.WIPED_B]
  -- (one wipe on its own: 3000 + (k - 1) * 50 + m)
  local attempt
  if raid and b and b > self.ATTEMPT_B then
    local k, m = math.floor((b - self.ATTEMPT_B - 1) / 50) + 1, math.mod(b - self.ATTEMPT_B - 1, 50) + 1
    local w = raid.wp and raid.wp[k]
    attempt = w and m <= (w.c or 1)
    if not attempt then return end
  end
  if not raid or not b or b < 0 or (b >= 2 * self.WIPES_B and not attempt)
    or (not attempt and base > table.getn(raid.b) and base ~= self.TRASH_B and base ~= self.ALL_B and not wipedOnly) then return end
  local d = self:DB()
  d.det = d.det or {}
  d.det[raid.id] = d.det[raid.id] or {}
  d.det[raid.id][b] = { s = tonumber(t.s) or 0, d = type(t.d) == "string" and t.d or "", h = type(t.h) == "string" and t.h or "",
    t = type(t.t) == "string" and t.t or nil, v = tonumber(t.v) or 1 }
  if b == 0 and type(t.c) == "string" then d.det[raid.id].c = t.c end
  if b == 0 and type(t.g) == "string" then d.det[raid.id].g = t.g end
  -- the details of the raids looked at last are kept (it kept the 8
  -- newest, so an older raid's details were dropped as soon as they came,
  -- and its hover card waited for them for ever)
  d.det[raid.id].at = time()
  local order = {}
  for id, e in pairs(d.det) do
    if self:Raid(id) then table.insert(order, { id = id, at = e.at or 0 }) else d.det[id] = nil end
  end
  table.sort(order, function(x, y) return x.at > y.at end)
  for k = self.DETAIL_RAIDS + 1, table.getn(order) do d.det[order[k].id] = nil end
  return raid, b
end

-- one player's abilities on a boss (b, 0 = whole raid): { {name, amount, hits,
-- crits, share} } best first, and the fight's seconds; nil when not here yet
function CH:Abilities(raid, b, metric, i)
  local det = self:Details(raid, b)
  if not det then return end
  local s = (metric == "hps") and det.h or (metric == "taken") and det.t or det.d
  if metric == "taken" and not s then return end
  local want = tostring(i)
  for entry in string.gfind(s or "", "[^;]+") do
    local _, _, who, rest = string.find(entry, "^(%d+)~(.*)$")
    if who == want then
      local out, total = {}, 0
      for name, amt, hits, crits in string.gfind(rest, "([^~%^]+)~(%d+)~(%d+)~(%d+)") do
        local a = { name = name, amount = tonumber(amt), hits = tonumber(hits), crits = tonumber(crits) }
        total = total + a.amount
        table.insert(out, a)
      end
      for _, a in ipairs(out) do a.share = total > 0 and a.amount / total or 0 end
      return out, det.s, total
    end
  end
  return {}, det.s, 0
end

-- gold: copper as "12g 30s"
function CH.gold(c)
  c = math.floor((c or 0) + 0.5)
  if c >= 10000 then
    local s = math.floor(math.mod(c, 10000) / 100)
    return math.floor(c / 10000) .. "g" .. (s > 0 and (" " .. s .. "s") or "")
  end
  return math.floor(c / 100) .. "s"
end

-- the raid's consumables: { {name, class, i, total, pre, gold, items = { {name, uses, pre, price, gold} }} }
-- most used first; nil when not here yet. price / gold: copper, at the
-- auction house's 30-day average (from the bot; nil for what has none)
function CH:Consumes(raid)
  local det = raid and self:DB().det
  det = det and det[raid.id]
  if not det or not det.c then return end
  local price = {}
  for item, c in string.gfind(det.g or "", "([^~%^]+)~(%d+)") do price[item] = tonumber(c) end
  local out = {}
  for entry in string.gfind(det.c, "[^;]+") do
    local _, _, i, rest = string.find(entry, "^(%d+)~(.*)$")
    local name, class = who(raid, i)
    if name then
      local p = { name = name, class = class, i = tonumber(i), total = 0, pre = 0, items = {} }
      for item, uses, pre in string.gfind(rest, "([^~%^]+)~(%d+)~(%d+)") do
        local it = { name = item, uses = tonumber(uses), pre = tonumber(pre), price = price[item] }
        it.gold = it.price and it.price * it.uses
        table.insert(p.items, it)
        p.total, p.pre = p.total + tonumber(uses), p.pre + tonumber(pre)
        if it.gold then p.gold = (p.gold or 0) + it.gold end
      end
      table.insert(out, p)
    end
  end
  table.sort(out, function(x, y)
    if x.total ~= y.total then return x.total > y.total end
    return x.name < y.name
  end)
  return out
end

-- the raid's address on Chronicle
function CH:Link(raid)
  if not raid then return end
  return (raid.site or "https://capy.chronicleclassic.com") .. "/instances/" .. raid.id
end

-- one player: per raid their average score (newest first), their best per
-- boss, and overall
function CH:Player(name, metric, days)
  local cut = time() - (days or self.BOARD_DAYS) * 86400
  local out = { raids = {}, bosses = {}, scores = 0, n = 0 }
  local best = {}
  for _, raid in ipairs(self:Raids()) do
    if (raid.t or 0) >= cut then
      local rs, rn = 0, 0
      for i, b in ipairs(raid.b) do
        for _, r in ipairs(self:Rows(raid, i, metric)) do
          if r.name == name then
            if r.score then rs, rn = rs + r.score, rn + 1 end
            local key = b.n
            local cur = best[key]
            if not cur or (r.score or -1) > (cur.score or -1) or ((r.score or -1) == (cur.score or -1) and r.value > cur.value) then
              best[key] = { boss = b.n, value = r.value, score = r.score, raid = raid.n, t = raid.t, id = raid.id, b = i }
            end
          end
        end
      end
      if rn > 0 then
        table.insert(out.raids, { raid = raid.n, t = raid.t, score = math.floor(rs / rn + 0.5) })
        out.scores, out.n = out.scores + rs, out.n + rn
      end
    end
  end
  for _, b in pairs(best) do table.insert(out.bosses, b) end
  table.sort(out.bosses, function(x, y)
    if (x.score or -1) ~= (y.score or -1) then return (x.score or -1) > (y.score or -1) end
    return x.boss < y.boss
  end)
  out.score = out.n > 0 and math.floor(out.scores / out.n + 0.5) or nil
  out.top = out.bosses[1]
  return out
end

-- damage or healing: what this player is ranked in more
function CH:RoleOf(name)
  local d, h = self:Player(name, "dps"), self:Player(name, "hps")
  if h.n > d.n then return "hps" end
  return "dps"
end

---------------------------------------------------------------------------
-- The bot
---------------------------------------------------------------------------
function CH:Bot() return sepgp_raidcal and sepgp_raidcal:DB().bot end

-- does any boss of the raid have its tanks?
function CH:HasTanks(r)
  for _, b in ipairs(r.b or {}) do if b.tk and b.tk ~= "" then return true end end
  return false
end

-- ask the bot for the raids we're missing
function CH:Ask(force)
  local RC = sepgp_raidcal
  if not (RC and self:Bot()) then return false end
  if not force and self.askedAt and GetTime() - self.askedAt < self.ASK_GAP then return false end
  self.askedAt = GetTime()
  local have = {}
  local cut = time() - 30 * 86400
  for _, r in ipairs(self:Raids()) do
    -- an old-format raid isn't "had": the bot sends it again, numbered right.
    -- Nor is one with no tanks on any boss: the bot read it before Chronicle
    -- had its whole log, and it may have read it fully since.
    if (r.t or 0) >= cut and (r.v or 1) >= self.FORMAT and self:HasTanks(r) and table.getn(have) < 30 then
      table.insert(have, string.sub(r.id, 1, 4))
    end
  end
  self.askT = time()
  return RC:Send("RCHRON", { have = table.concat(have, ",") })
end

-- what to say about the bot after an ask: it didn't answer, or it's older
-- than this addon (its raids come in an older format), or nothing
function CH:BotNote()
  if self.oldBot or (self.botFormat and self.botFormat < self.FORMAT) then
    return "WrynnPost is an older version: start WrynnPost " .. self.BOT_VERSION .. " for the latest numbers"
  end
  local t = self.askT
  if t and time() - t >= 20 and (self.okAt or 0) < t and (self:DB().got or 0) < t then
    return "WrynnPost didn't answer: is it online?"
  end
  -- it answered, with no raids: it hasn't read Chronicle (yet)
  if t and (self.okAt or 0) >= t and self.botRaids == 0 then
    return "WrynnPost has no raids yet: it may still be reading Chronicle (Refresh again in a few minutes)"
  end
end
CH.BOT_VERSION = "6.1.2"

-- a message from the bot (raidcal.lua checked it is the bot)
function CH:OnBot(cmd, data)
  if cmd == "CHROND" then
    if self:StoreDetails(data) and sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("rankings") then sepgp_ui:RefreshSoon() end
    return
  end
  if cmd == "CHRONOK" then
    -- the bot heard our ask (WrynnPost 5.8.0 and later)
    self.okAt, self.botFormat, self.botRaids = time(), tonumber(data and data.f), tonumber(data and data.n)
    if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("rankings") then sepgp_ui:RefreshSoon() end
    return
  end
  if cmd ~= "CHRONR" then return end
  local raid, new, pbs = self:Store(data)
  if not raid then return end
  -- (a raid in an older format: the bot is older than this addon)
  self.oldBot = (raid.v or 1) < self.FORMAT or nil
  if new and not self:Placed(raid) then self:NewBest(raid, pbs) end
  if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("rankings") then sepgp_ui:RefreshSoon() end
end

-- a new raid where I made the top 3 (damage or healing) on a boss: a banner
-- for the best of them, if the raid is recent
function CH:Placed(raid)
  if not pref("chronBanner") or (raid.t or 0) < time() - 2 * 86400 then return end
  local mine = me()
  local best
  for i, b in ipairs(raid.b) do
    for _, metric in ipairs({ "dps", "hps" }) do
      for place, r in ipairs(self:Rows(raid, i, metric)) do
        if place > 3 then break end
        if r.name == mine and (not best or place < best.place or (place == best.place and (r.score or 0) > (best.score or 0))) then
          best = { place = place, boss = b.n, value = r.value, score = r.score, metric = metric }
        end
      end
    end
  end
  if not best then return end
  self.lastPlaced = best
  local what = (best.metric == "hps") and "healing" or "damage"
  local ords = { "1st", "2nd", "3rd" }
  local head = (best.place == 1) and "Top " .. what or (ords[best.place] .. " in " .. what)
  local detail = string.format("%s  ·  %d %s%s", raid.n, best.value, (best.metric == "hps") and "HPS" or "DPS",
    best.score and ("  ·  score " .. best.score) or "")
  if sepgp_fx and sepgp_fx.Ranked then sepgp_fx:Ranked(head, best.boss, detail, best.place) end
  return best
end

-- no top 3, but a personal best of mine: a banner for that
function CH:NewBest(raid, pbs)
  if not pref("chronBanner") or (raid.t or 0) < time() - 2 * 86400 then return end
  local mine, best = me()
  for _, p in ipairs(pbs or {}) do
    if p.name == mine and (not best or (p.value - p.was) / math.max(1, p.was) > (best.value - best.was) / math.max(1, best.was)) then best = p end
  end
  if not best then return end
  self.lastBest = best
  local unit = (best.metric == "hps") and "HPS" or "DPS"
  local detail = string.format("%s  ·  %d %s  (was %d)", raid.n, best.value, unit, best.was)
  if sepgp_fx and sepgp_fx.Ranked then sepgp_fx:Ranked("Personal best", best.boss, detail, 1) end
  return best
end

-- at login, once the bot is known: ask (a little later, not all at once)
local f = CreateFrame("Frame")
f:Hide()
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function()
  if CH.started then return end
  CH.started = true
  CH:Prune()
  -- personal bests from the raids kept before they were tracked (oldest first)
  local d = CH:DB()
  if not d.pbBuilt then
    local raids = CH:Raids()
    for k = table.getn(raids), 1, -1 do CH:Bests(raids[k]) end
    d.pbBuilt = true
  end
  CH.askAt = GetTime() + 20 + math.random(0, 40)
  this:Show()
end)
f:SetScript("OnUpdate", function()
  if CH.askAt and GetTime() >= CH.askAt then
    CH.askAt = nil
    if not CH:Ask(true) then CH.askAt = GetTime() + 15 end -- bot not known yet
    if not CH.askAt then this:Hide() end
  end
end)
CH.frame = f

-- GLOBALS: sepgp, sepgp_chronicle, sepgp_chronicle_db, sepgp_raidcal, sepgp_ui, sepgp_fx, sepgp_anim

---------------------------------------------------------------------------
-- Kept answers: the lists and boards are worked out from the bot's strings,
-- which is slow for many raids (Records goes through every boss of every
-- raid). Each answer is kept until a raid comes in or goes, or for an hour.
---------------------------------------------------------------------------
local kept, keptDb, keptAt = {}, nil, 0
function CH:Touch() kept = {} self.tankCache = nil end

local function keyOf(v)
  if type(v) == "table" then return v.id or "?" end
  return tostring(v)
end

local function keep(name)
  local raw = CH[name]
  CH[name] = function(self, a, b, c, d, e)
    local db, now = self:DB(), time()
    -- (the boards' 30 days move with the clock: worked out again each hour)
    if db ~= keptDb or now - keptAt > 3600 or now < keptAt then kept, keptDb, keptAt = {}, db, now end
    local k = name .. "|" .. keyOf(a) .. "|" .. keyOf(b) .. "|" .. keyOf(c) .. "|" .. keyOf(d) .. "|" .. keyOf(e)
    local v = kept[k]
    if v == nil then
      v = raw(self, a, b, c, d, e)
      kept[k] = (v == nil) and false or v
    end
    if v == false then return nil end
    return v
  end
end
for _, name in ipairs({ "Rows", "Board", "BossTops", "Records", "TankBoard", "ClassBest", "Player" }) do keep(name) end

