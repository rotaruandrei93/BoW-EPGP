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
CH.FORMAT = 2           -- raids older than this are asked for again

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
    site = type(t.site) == "string" and string.sub(t.site, 1, 80) or nil, pl = {}, b = {} }
  for i, p in ipairs(t.pl) do
    if type(p) ~= "string" then return end
    raid.pl[i] = string.sub(p, 1, 40)
  end
  for _, b in ipairs(t.b) do
    if type(b) == "table" and type(b.n) == "string" then
      table.insert(raid.b, { n = string.sub(b.n, 1, 60), s = tonumber(b.s) or 0,
        d = type(b.d) == "string" and b.d or "", h = type(b.h) == "string" and b.h or "" })
    end
  end
  return raid
end

function CH:Store(t)
  local raid = valid(t)
  if not raid then return end
  local d = self:DB()
  local new = d.raids[raid.id] == nil
  d.raids[raid.id] = raid
  d.got = time()
  self:Prune()
  return raid, new
end

function CH:Prune()
  local d = self:DB()
  local cut = time() - self.KEEP_DAYS * 86400
  for id, r in pairs(d.raids) do if (r.t or 0) < cut then d.raids[id] = nil end end
  local list = self:Raids()
  for i = self.KEEP_RAIDS + 1, table.getn(list) do d.raids[list[i].id] = nil end
end

-- newest first
function CH:Raids()
  local out = {}
  for _, r in pairs(self:DB().raids) do table.insert(out, r) end
  table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
  return out
end

function CH:Raid(id) return id and self:DB().raids[id] end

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
function CH:Entries(raid, boss, metric)
  local out = {}
  local s = (metric == "hps") and boss.h or boss.d
  for i, v, sc in string.gfind(s or "", "(%d+):(%d+):(%d*)") do
    local name, class = who(raid, i)
    if name then table.insert(out, { name = name, class = class, value = tonumber(v), score = tonumber(sc) }) end
  end
  return out
end

-- healers on this boss: their healing beats their damage
local function healers(self, raid, boss)
  local hv, out = {}, {}
  for _, e in ipairs(self:Entries(raid, boss, "hps")) do hv[e.name] = e.value end
  for _, e in ipairs(self:Entries(raid, boss, "dps")) do
    if hv[e.name] and hv[e.name] > e.value then out[e.name] = true end
  end
  for name in pairs(hv) do
    local found
    for _, e in ipairs(self:Entries(raid, boss, "dps")) do if e.name == name then found = true end end
    if not found then out[name] = true end
  end
  return out
end

-- the list for a boss (bossIndex) or the whole raid (nil): the whole raid's
-- value is each player's average over the bosses, by fight length; its
-- score, the average of their scores. Healers are left out of damage and
-- damage dealers out of healing.
function CH:Rows(raid, bossIndex, metric)
  if not raid then return {} end
  local bosses = bossIndex and { raid.b[bossIndex] } or raid.b
  local acc, order = {}, {}
  for _, b in ipairs(bosses) do
    if b then
      local heal = healers(self, raid, b)
      for _, e in ipairs(self:Entries(raid, b, metric)) do
        local isHealer = heal[e.name]
        if (metric == "hps") == (isHealer and true or false) then
          local a = acc[e.name]
          if not a then
            a = { name = e.name, class = e.class, sum = 0, secs = 0, scores = 0, n = 0 }
            acc[e.name] = a
            table.insert(order, a)
          end
          local w = math.max(1, b.s or 1)
          a.sum, a.secs = a.sum + e.value * w, a.secs + w
          if e.score then a.scores, a.n = a.scores + e.score, a.n + 1 end
        end
      end
    end
  end
  local rows = {}
  for _, a in ipairs(order) do
    table.insert(rows, { name = a.name, class = a.class, value = math.floor(a.sum / a.secs + 0.5),
      score = a.n > 0 and math.floor(a.scores / a.n + 0.5) or nil })
  end
  table.sort(rows, function(x, y)
    if x.value ~= y.value then return x.value > y.value end
    return x.name < y.name
  end)
  return rows
end

-- the guild board: each player's average score over the boss kills of the
-- last days (at least BOARD_MIN of them), best first
-- the guild board: average DPS / HPS per boss kill over the last 30 days,
-- best first (the average score beside it)
function CH:Board(metric, days)
  local cut = time() - (days or self.BOARD_DAYS) * 86400
  local acc, order = {}, {}
  for _, raid in ipairs(self:Raids()) do
    if (raid.t or 0) >= cut then
      for i in ipairs(raid.b) do
        for _, r in ipairs(self:Rows(raid, i, metric)) do
          local a = acc[r.name]
          if not a then
            a = { name = r.name, class = r.class, sum = 0, n = 0, scores = 0, sn = 0, best = 0 }
            acc[r.name] = a
            table.insert(order, a)
          end
          a.sum, a.n = a.sum + (r.value or 0), a.n + 1
          if r.score then a.scores, a.sn = a.scores + r.score, a.sn + 1 end
          a.best = math.max(a.best, r.value or 0)
        end
      end
    end
  end
  local rows = {}
  for _, a in ipairs(order) do
    if a.n >= self.BOARD_MIN then
      table.insert(rows, { name = a.name, class = a.class, value = math.floor(a.sum / a.n + 0.5), n = a.n,
        score = a.sn > 0 and math.floor(a.scores / a.sn + 0.5) or nil, best = a.best })
    end
  end
  table.sort(rows, function(x, y)
    if x.value ~= y.value then return x.value > y.value end
    if x.n ~= y.n then return x.n > y.n end
    return x.name < y.name
  end)
  return rows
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
              best[key] = { boss = b.n, value = r.value, score = r.score, raid = raid.n, t = raid.t }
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

-- ask the bot for the raids we're missing
function CH:Ask(force)
  local RC = sepgp_raidcal
  if not (RC and self:Bot()) then return false end
  if not force and self.askedAt and GetTime() - self.askedAt < self.ASK_GAP then return false end
  self.askedAt = GetTime()
  local have = {}
  local cut = time() - 30 * 86400
  for _, r in ipairs(self:Raids()) do
    -- an old-format raid isn't "had": the bot sends it again, numbered right
    if (r.t or 0) >= cut and (r.v or 1) >= self.FORMAT and table.getn(have) < 30 then table.insert(have, string.sub(r.id, 1, 4)) end
  end
  return RC:Send("RCHRON", { have = table.concat(have, ",") })
end

-- a message from the bot (raidcal.lua checked it is the bot)
function CH:OnBot(cmd, data)
  if cmd ~= "CHRONR" then return end
  local raid, new = self:Store(data)
  if not raid then return end
  if new then self:Placed(raid) end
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

-- at login, once the bot is known: ask (a little later, not all at once)
local f = CreateFrame("Frame")
f:Hide()
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function()
  if CH.started then return end
  CH.started = true
  CH:Prune()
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
