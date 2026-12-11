-- livelog.lua
-- Two things that make the Rankings come sooner and the tank score truer,
-- each used only when what it needs is there:
--
-- 1. Live threat. Some servers (Turtle WoW's threat API, the one TWThreat by
--    Xerron/MarcelineVQ uses: https://github.com/MarcelineVQ/TWThreat) answer
--    an addon message "TWT_UDTSv4" with the real threat list of your target:
--    "TWTv4=name:tank:threat:percent:melee;...". During a boss fight, while
--    you target the boss, we ask every 2 seconds (or only listen, when
--    TWThreat is installed and asks already). Nothing answers after a few
--    asks: the server doesn't have it, and we stop asking until the next
--    login. Kept for each player: the threat they built (rises only: a
--    threat drop or wipe doesn't take it away) and how often they took the
--    boss. At the kill it goes to the guild (prefix "BoWLive"), and the tank
--    score uses it for that boss (chronicle.lua, CH:Live): the tank's lead
--    over the others' real threat and the real aggro lost, in place of the
--    bot's estimate. Our own code, the message format read from TWThreat.
--
-- 2. Uploading the log. Chronicle Sidekick (with ChronicleCompanion, by
--    Emyrk: https://github.com/Emyrk/ChronicleCompanion) uploads the combat
--    log to Chronicle from the game. "Upload Now" (Settings > Alerts), or by
--    itself when you leave a raid instance after a kill if you turn it on,
--    calls its ArchiveAndUpload and tells WrynnPost (RCHRONUP), which then
--    looks at Chronicle every 2 minutes until the raid is in, instead of
--    every 20.
-- WoW 1.12 / Lua 5.0 compatible.

local L = {}
sepgp_livelog = L

L.PREFIX = "BoWLive"
L.API = "TWTv4="
L.ASK = "TWT_UDTSv4"
L.GAP = 2           -- seconds between asks
L.PROBES = 4        -- asks without an answer: the server doesn't have it
L.MIN_PACKETS = 5   -- fewer and the fight isn't sent
L.KEEP_DAYS = 60
L.KEEP = 200

local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function pref(k) return sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) end

local function keyOf(name)
  local e = SEPGP_BOSS_AWARDS and name and SEPGP_BOSS_AWARDS[name]
  return e and (e.encounter or name)
end

---------------------------------------------------------------------------
-- Live threat
---------------------------------------------------------------------------
-- the fight being recorded: { key, since, t, p = {name = {th, last, took}}, holder, n = {npc = true}, packets }
L.fight = nil

function L:Start(key)
  self.fight = { key = key, since = GetTime(), t = time(), p = {}, n = {}, packets = 0 }
  self.askedAt = 0
end

-- the boss we target, if it is the fight's
function L:Target()
  local f = self.fight
  local n = f and UnitExists("target") and UnitName("target")
  if n and not UnitIsPlayer("target") and keyOf(n) == f.key then return n end
end

-- one answer from the server: "...TWTv4=name:tank:threat:perc:melee;...[#TMTv1=...]"
function L:Packet(msg)
  self.answered = true
  local f = self.fight
  if not f then return end
  local npc = self:Target()
  if not npc then return end
  f.n[npc] = true
  local _, e = string.find(msg, self.API, 1, true)
  local body = string.sub(msg, (e or 0) + 1)
  local hash = string.find(body, "#", 1, true)
  if hash then body = string.sub(body, 1, hash - 1) end
  f.packets = f.packets + 1
  for entry in string.gfind(body, "[^;]+") do
    local _, _, name, tank, th = string.find(entry, "^([^:]+):(%d):(%-?%d+)")
    th = tonumber(th)
    if name and th then
      local r = f.p[name]
      if not r then r = { th = 0, took = 0 } f.p[name] = r end
      if r.last then
        if th > r.last then r.th = r.th + (th - r.last) end
      else
        r.th = math.max(th, 0)
      end
      r.last = th
      if tank == "1" and f.holder ~= name then
        if f.holder then r.took = r.took + 1 end
        f.holder = name
      end
    end
  end
end

-- every second: follow bosslog.lua's fight, ask the server
function L:Tick()
  local B = sepgp_bossLog
  local bf = B and B.fight
  if bf and not self.fight then self:Start(bf.key) end
  if self.fight and (not bf or bf.key ~= self.fight.key) then self:End() end
  if bf and self.fight then self:Ask() end
end

function L:Ask()
  if self.supported == false or (IsAddOnLoaded and IsAddOnLoaded("TWThreat")) then return end
  if not self:Target() or GetTime() - (self.askedAt or 0) < self.GAP then return end
  self.askedAt = GetTime()
  SendAddonMessage(self.ASK, "limit=40", "RAID")
  self.asks = (self.asks or 0) + 1
  if not self.answered and self.asks >= self.PROBES then self.supported = false end
end

-- the fight is over: a kill (bosslog.lua's last entry) goes to the guild
function L:End()
  local f = self.fight
  self.fight = nil
  if not f or f.packets < self.MIN_PACKETS then return end
  local log = sepgp_bossLog and sepgp_bossLog:store() or {}
  local last = log[table.getn(log)]
  if not (last and last.kind == "kill" and last.boss == f.key and last.t >= f.t) then return end
  self:Send({ key = f.key, t = f.t, s = math.max(1, math.floor(GetTime() - f.since + 0.5)), n = f.n, p = f.p })
end

-- to the guild, in pieces: H;id;key;secs;t;npc|npc   P;id;name:threat:took,...   E;id
function L:Send(rec)
  self:Store(rec)
  if not (IsInGuild and IsInGuild()) then return end
  local id = string.sub(UnitName("player") or "?", 1, 12) .. math.mod(rec.t, 100000)
  local npcs = {}
  for n in pairs(rec.n) do table.insert(npcs, n) end
  SendAddonMessage(self.PREFIX, "H;" .. id .. ";" .. rec.key .. ";" .. rec.s .. ";" .. rec.t .. ";" .. table.concat(npcs, "|"), "GUILD")
  local line = ""
  for name, r in pairs(rec.p) do
    local one = name .. ":" .. math.floor(r.th) .. ":" .. (r.took or 0)
    if string.len(line) + string.len(one) > 200 then
      SendAddonMessage(self.PREFIX, "P;" .. id .. ";" .. line, "GUILD")
      line = ""
    end
    line = (line == "") and one or (line .. "," .. one)
  end
  if line ~= "" then SendAddonMessage(self.PREFIX, "P;" .. id .. ";" .. line, "GUILD") end
  SendAddonMessage(self.PREFIX, "E;" .. id, "GUILD")
end

-- the pieces from someone else
L.incoming = {}
function L:OnMessage(msg, from)
  if from == UnitName("player") then return end
  local _, _, kind, id, rest = string.find(msg, "^(%a);([^;]+);?(.*)$")
  if not kind then return end
  if kind == "H" then
    local _, _, key, s, t, npcs = string.find(rest, "^([^;]+);(%d+);(%d+);?(.*)$")
    if not key then return end
    local rec = { key = key, s = tonumber(s), t = tonumber(t), n = {}, p = {} }
    for n in string.gfind(npcs or "", "[^|]+") do rec.n[n] = true end
    self.incoming[from .. id] = rec
  elseif kind == "P" then
    local rec = self.incoming[from .. id]
    if not rec then return end
    for name, th, took in string.gfind(rest, "([^:,]+):(%d+):(%d+)") do
      rec.p[name] = { th = tonumber(th), took = tonumber(took) }
    end
  elseif kind == "E" then
    local rec = self.incoming[from .. id]
    self.incoming[from .. id] = nil
    if rec and rec.t and rec.t <= time() + 600 then self:Store(rec) end
  end
end

-- kept with the Chronicle raids (per guild); the same kill from several
-- people is one: each player's highest numbers
function L:Store(rec)
  local CH = sepgp_chronicle
  if not CH then return end
  local d = CH:DB()
  if type(d.live) ~= "table" then d.live = {} end
  local clean = { key = rec.key, s = rec.s, t = rec.t, n = {}, p = {} }
  for n in pairs(rec.n or {}) do clean.n[n] = true end
  for name, r in pairs(rec.p or {}) do clean.p[name] = { th = math.floor(r.th or 0), took = r.took or 0 } end
  for _, old in ipairs(d.live) do
    if old.key == clean.key and math.abs((old.t or 0) - clean.t) < 300 then
      for n in pairs(clean.n) do old.n[n] = true end
      for name, r in pairs(clean.p) do
        local o = old.p[name]
        if not o then old.p[name] = r
        else o.th, o.took = math.max(o.th, r.th), math.max(o.took, r.took) end
      end
      old.s = math.max(old.s or 0, clean.s or 0)
      if CH.Touch then CH:Touch() end
      return
    end
  end
  table.insert(d.live, clean)
  local cut = time() - self.KEEP_DAYS * 86400
  local k = 1
  while d.live[k] do
    if (d.live[k].t or 0) < cut then table.remove(d.live, k) else k = k + 1 end
  end
  while table.getn(d.live) > self.KEEP do table.remove(d.live, 1) end
  if CH.Touch then CH:Touch() end
end

---------------------------------------------------------------------------
-- Uploading the log through Chronicle Sidekick
---------------------------------------------------------------------------
-- ChronicleSidekick, whether it's ready, and why not
function L:Sidekick()
  local S = ChronicleSidekick
  if type(S) ~= "table" or type(S.ArchiveAndUpload) ~= "function" or type(S.Ready) ~= "function" then return nil end
  if S.Poll then pcall(S.Poll, S) end
  local ok, ready, why = pcall(S.Ready, S)
  if not ok then return S, false, "Sidekick isn't answering" end
  return S, ready, why
end

function L:Upload(auto)
  local S, ready, why = self:Sidekick()
  if not S then
    if not auto then say("Uploading the log needs ChronicleCompanion and the Chronicle Sidekick app.") end
    return false
  end
  if not ready then
    say("The log wasn't uploaded: " .. tostring(why or "Sidekick isn't ready") .. ".")
    return false
  end
  local ok, done = pcall(S.ArchiveAndUpload, S)
  if not (ok and done) then return false end
  self.kills = 0
  -- WrynnPost looks at Chronicle every 2 minutes until the raid is in
  if sepgp_raidcal and sepgp_raidcal.Send then sepgp_raidcal:Send("RCHRONUP", {}) end
  say("Your log is on its way to Chronicle. The Rankings get it a few minutes after Chronicle has read it.")
  return true
end

-- leaving a raid instance after a kill: upload, if turned on
function L:Zone()
  local inside, kind = IsInInstance()
  if inside and (kind == "raid" or GetNumRaidMembers() > 0) then self.inRaid = true return end
  if self.inRaid and not inside then
    self.inRaid = false
    if (self.kills or 0) > 0 and pref("chronUpload") then self:Upload(true) end
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    if arg1 == L.PREFIX then
      if arg3 == "GUILD" then L:OnMessage(arg2 or "", arg4) end
    elseif arg2 and string.find(arg2, L.API, 1, true) then
      L:Packet(arg2)
    end
  else
    L:Zone()
  end
end)
f.t = 0
f:SetScript("OnUpdate", function()
  this.t = this.t + (arg1 or 0)
  if this.t < 1 then return end
  this.t = 0
  if GetNumRaidMembers() == 0 then L.fight = nil return end
  L:Tick()
  -- kills in this instance (bosslog.lua's newest entry), for the upload
  local log = sepgp_bossLog and sepgp_bossLog:store()
  local last = log and log[table.getn(log)]
  if last and last.t ~= L.lastT then
    if L.lastT and last.kind == "kill" and L.inRaid then L.kills = (L.kills or 0) + 1 end
    L.lastT = last.t
  end
end)
L.frame = f

-- GLOBALS: sepgp, sepgp_livelog, sepgp_bossLog, sepgp_chronicle, sepgp_raidcal, sepgp_anim, SEPGP_BOSS_AWARDS, ChronicleSidekick
