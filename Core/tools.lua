-- tools.lua
-- Officer and raid tools (the data side; the windows are in reportsui.lua):
--   * raid addon check: who in the raid has BoW-EPGP, which version
--   * decay preview: everyone's EP, GP and PR after the next decay
--   * officer note space: notes close to the 31-character limit
--   * officers' settings: who has the same guild settings as you
--   * attendance report (text for Discord)
--   * standby from online guild members who aren't in the raid
-- WoW 1.12 / Lua 5.0 compatible.

local T = {}
sepgp_toolsMod = T

local function say(msg) sepgp:defaultPrint(msg) end
local function me() return sepgp._playerName or UnitName("player") end

---------------------------------------------------------------------------
-- Raid addon check: VERQ asks, VERA;<version> answers (RAID channel)
---------------------------------------------------------------------------
T.WAIT = 4   -- seconds to wait for answers

function T:RaidCheck()
  if GetNumRaidMembers() == 0 then say("You are not in a raid.") return end
  self.check = { at = GetTime(), got = {} }
  self.check.got[me()] = sepgp._versionString or "?"
  sepgp:addonMessage("VERQ;0", "RAID")
  return self.check
end

-- a raider's client answers
function T:OnQuery(sender)
  if sepgp:inRaid(sender) then sepgp:addonMessage("VERA;" .. (sepgp._versionString or "?"), "RAID") end
end

function T:OnAnswer(sender, version)
  if not self.check then return end
  self.check.got[sender] = version
  if self.onChange then self.onChange() end
end

---------------------------------------------------------------------------
-- Guild versions: who in the guild runs which version, last seen when.
-- Heard from the VERSION line each client sends at login, the raid check's
-- answers, and "Ask the guild" (VERQ;G on GUILD: the online ones answer
-- VERA on GUILD, each after a short random wait).
---------------------------------------------------------------------------
function T:Versions()
  if type(sepgp_versions) ~= "table" then sepgp_versions = {} end
  return sepgp_versions
end

function T:Seen(name, version)
  if not name or not version or version == "" then return end
  self:Versions()[name] = { v = version, t = time() }
  if self.onGuildChange then self.onGuildChange() end
end

-- a guildmate logged in with an older version: one of us (the first whose
-- short random wait ends) answers with ours, so they hear a newer one is out
function T:OnVersion(sender, version)
  local mine = T.vernum(sepgp._versionString)
  local theirs = T.vernum(version)
  if theirs < mine then
    if not self.verReplyAt and GetTime() - (self.verReplied or -999) > 60 then
      self.verReplyAt = GetTime() + 1 + math.random(0, 50) / 10
      if self.autoFrame then self.autoFrame:Show() end
    end
  else
    self.verReplyAt = nil  -- someone as new as me said so: they've been told
  end
end

function T:AskGuild()
  if not (IsInGuild and IsInGuild()) then say("You are not in a guild.") return end
  self:Seen(me(), sepgp._versionString)
  self.guildAsked = GetTime()
  sepgp:addonMessage("VERQ;G", "GUILD")
end

-- someone asked the guild: answer in a moment (not all at once)
function T:OnGuildQuery()
  self.guildAnswerAt = GetTime() + math.random(0, 40) / 10
  if self.autoFrame then self.autoFrame:Show() end
end

-- the guild's members with a version seen, older first:
-- { {name=, class=, version=, at=, old=} }, plus how many have none seen
function T:GuildRows()
  local seen = self:Versions()
  seen[me()] = { v = sepgp._versionString or "?", t = time() }
  local rows, newest, without = {}, 0, 0
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class = GetGuildRosterInfo(i)
    local s = name and seen[name]
    if s then
      newest = math.max(newest, T.vernum(s.v))
      table.insert(rows, { name = name, class = class, version = s.v, at = s.t })
    elseif name then
      without = without + 1
    end
  end
  for _, r in ipairs(rows) do r.old = T.vernum(r.version) < newest end
  table.sort(rows, function(a, b)
    if a.old ~= b.old then return a.old end
    return a.name < b.name
  end)
  return rows, without
end

-- the newest version seen ("5.1" > "5.0.3"), by numbers
local function vernum(v)
  local out, i = 0, 0
  for n in string.gfind(v or "", "(%d+)") do
    i = i + 1
    if i <= 3 then out = out + tonumber(n) * math.pow(1000, 3 - i) end
  end
  return out
end
T.vernum = vernum

---------------------------------------------------------------------------
-- The nudge: the raid leader (or the master looter, when the leader has no
-- BoW-EPGP) checks the raid by itself when it forms and when people join,
-- and whispers once each who has an older version to update. With a
-- soft-reserve sheet of theirs in use, those without the addon are told
-- how to reserve by whisper (!sr item). Settings > Loot.
---------------------------------------------------------------------------
T.URL = "github.com/rotaruandrei93/BoW-EPGP/releases"
T.nudged, T.srTold = {}, {}

local function pref(k) return not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) == false) end
local function short(v)
  local _, _, n = string.find(v or "", "^(%d+[%.%d]*)")
  return n or v or "?"
end
T.short = short

-- do I check and whisper for this raid?
function T:Checker()
  if GetNumRaidMembers() == 0 then return false end
  if IsRaidLeader() then return true end
  return sepgp:lootMaster() and true or false
end

-- the whispers, once the answers are in
function T:Nudge()
  local c = self.check
  if not c or not self:Checker() then return end
  -- the master looter steps in only when the leader has no BoW-EPGP
  if not IsRaidLeader() then
    for i = 1, GetNumRaidMembers() do
      local name, rank = GetRaidRosterInfo(i)
      if rank == 2 and c.got[name] then return end
    end
  end
  local mine = vernum(sepgp._versionString)
  local SS = sepgp_srsheet
  local sheet = pref("calWhisper") and SS and SS.WhisperSheet and SS:WhisperSheet()
  for _, r in ipairs(self:CheckRows()) do
    if r.name ~= me() then
      if r.version and vernum(r.version) < mine and pref("versionNudge") and not self.nudged[r.name] then
        self.nudged[r.name] = true
        SendChatMessage(string.format("[BoW-EPGP] You have %s; %s is out (soft-reserve sheets and loot need it). Download: %s",
          short(r.version), short(sepgp._versionString), self.URL), "WHISPER", nil, r.name)
      elseif r.state == "none" and sheet and not self.srTold[r.name] then
        self.srTold[r.name] = true
        -- the addon first; a whisper only if they can't install it now
        SendChatMessage(string.format("[SR] Soft-reserves for %s (%d each) are in BoW-EPGP: %s Can't install it now? Whisper me !sr <item>.",
          sheet.title or sheet.zone or "this raid", sheet.per or 1, self.URL), "WHISPER", nil, r.name)
      end
    end
  end
end

-- the raid changed: once it settles (8 s), check again if someone joined
-- or the last check is old (5 min)
local auto = CreateFrame("Frame")
auto:Hide()
auto:RegisterEvent("RAID_ROSTER_UPDATE")
auto:SetScript("OnEvent", function()
  local n = GetNumRaidMembers() or 0
  if n == 0 then T.lastCount = 0 return end
  if n > (T.lastCount or 0) or not T.check or GetTime() - T.check.at > 300 then
    T.dueAt = GetTime() + 8
    this:Show()
  end
  T.lastCount = n
end)
auto:SetScript("OnUpdate", function()
  local now = GetTime()
  if T.dueAt and now >= T.dueAt then
    T.dueAt = nil
    if T:Checker() and (pref("versionNudge") or pref("calWhisper")) then
      T:RaidCheck()
      T.nudgeAt = now + T.WAIT + 1
    end
  end
  if T.nudgeAt and now >= T.nudgeAt then
    T.nudgeAt = nil
    T:Nudge()
  end
  if T.guildAnswerAt and now >= T.guildAnswerAt then
    T.guildAnswerAt = nil
    sepgp:addonMessage("VERA;" .. (sepgp._versionString or "?"), "GUILD")
  end
  if T.verReplyAt and now >= T.verReplyAt then
    T.verReplyAt, T.verReplied = nil, now
    sepgp:addonMessage(string.format("VERSION;%s;%d", sepgp._versionString or "?",
      (sepgp._version and sepgp._version.major) or 0), "GUILD")
  end
  if not T.dueAt and not T.nudgeAt and not T.guildAnswerAt and not T.verReplyAt then this:Hide() end
end)
T.autoFrame = auto

-- { {name=, class=, version=, state="ok"|"old"|"none"|"waiting"} }, sorted:
-- missing and old first
function T:CheckRows()
  local c = self.check
  if not c then return {} end
  local newest = 0
  for _, v in pairs(c.got) do newest = math.max(newest, vernum(v)) end
  local waiting = (GetTime() - c.at) < self.WAIT
  local rows = {}
  for i = 1, GetNumRaidMembers() do
    local name, _, _, _, class, _, _, online = GetRaidRosterInfo(i)
    if name then
      local v = c.got[name]
      local state
      if v then state = (vernum(v) < newest) and "old" or "ok"
      elseif not online then state = "offline"
      else state = waiting and "waiting" or "none" end
      table.insert(rows, { name = name, class = class, version = v, state = state })
    end
  end
  local order = { none = 1, old = 2, offline = 3, waiting = 4, ok = 5 }
  table.sort(rows, function(a, b)
    if order[a.state] ~= order[b.state] then return order[a.state] < order[b.state] end
    return a.name < b.name
  end)
  return rows
end

---------------------------------------------------------------------------
-- Decay preview
---------------------------------------------------------------------------
-- { {name=, class=, ep=, gp=, ep2=, gp2=, pr=, pr2=, belowMin=} }, PR after decay first
function T:DecayPreview()
  local d = sepgp_decay or sepgp.VARS.decay
  local base = sepgp.VARS.basegp
  local minep = sepgp_minep or 0
  local rows = {}
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class = GetGuildRosterInfo(i)
    local note = sepgp:currentOfficerNote(i)
    local ep, gp = sepgp:parseEPGP(note or "")
    if name and ep and gp then
      local ep2, gp2 = sepgp:num_round(ep * d), sepgp:num_round(gp * d)
      local holder = sepgp.external_mains_reverse and sepgp.external_mains_reverse[name]
      table.insert(rows, { name = holder or name, holder = holder and name or nil, class = class, ep = ep, gp = gp,
        ep2 = ep2, gp2 = gp2, pr = ep / math.max(gp, base, 1), pr2 = ep2 / math.max(gp2, base, 1),
        belowMin = ep >= minep and ep2 < minep })
    end
  end
  table.sort(rows, function(a, b) if a.pr2 ~= b.pr2 then return a.pr2 > b.pr2 end return a.name < b.name end)
  return rows
end

---------------------------------------------------------------------------
-- Officer note space (31 characters)
---------------------------------------------------------------------------
T.NOTE_MAX = 31
T.NOTE_WARN = 5   -- warn when this few characters are left

-- { {name=, note=, left=, ep=, gp=} } with the fullest first
function T:NoteSpace()
  local rows = {}
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local note = sepgp:currentOfficerNote(i) or ""
    local left = self.NOTE_MAX - string.len(note)
    -- an EP:GP block grows a digit as points grow: warn early when it has one
    local ep, gp = sepgp:parseEPGP(note)
    if name and note ~= "" and left <= self.NOTE_WARN then
      table.insert(rows, { name = name, note = note, left = left, ep = ep, gp = gp })
    end
  end
  table.sort(rows, function(a, b) if a.left ~= b.left then return a.left < b.left end return a.name < b.name end)
  return rows
end

---------------------------------------------------------------------------
-- Officers' settings: SETQ asks, SETSTATE;<settings>;<when> answers
---------------------------------------------------------------------------
T.officers = {}

function T:MySettings()
  return string.format("%s:%s:%s:%s:%s:%s", tostring(sepgp_progress), tostring(sepgp_discount), tostring(sepgp_decay),
    tostring(sepgp_minep), tostring(sepgp_altspool), tostring(sepgp_altpercent))
end

function T:QueryOfficers()
  self.asked = GetTime()
  sepgp:addonMessage("SETQ;0", "GUILD")
end

function T:Answer()
  sepgp:addonMessage(string.format("SETSTATE;%s;%d", self:MySettings(), sepgp_settings_ts or 0), "GUILD")
end

-- an officer's settings arrived (asked for, or pushed)
function T:Record(sender, what, ts)
  if not sender or sender == me() then return end
  self.officers[sender] = { what = what, ts = tonumber(ts) or 0, t = time() }
  if self.onSettings then self.onSettings() end
end

local SETTING_NAMES = { "raid tier", "offspec price", "decay", "minimum EP", "alts", "alts EP %" }

-- { {name=, same=, diff="decay, minimum EP", newer=bool, t=} }
function T:OfficerRows()
  local mine = {}
  for v in string.gfind(self:MySettings(), "([^:]+)") do table.insert(mine, v) end
  local rows = {}
  for name, o in pairs(self.officers) do
    local theirs, diff = {}, {}
    for v in string.gfind(o.what or "", "([^:]+)") do table.insert(theirs, v) end
    for i = 1, 6 do
      local a, b = mine[i], theirs[i]
      if tonumber(a) and tonumber(b) then
        if math.abs(tonumber(a) - tonumber(b)) > 0.0001 then table.insert(diff, SETTING_NAMES[i]) end
      elseif a ~= b then table.insert(diff, SETTING_NAMES[i]) end
    end
    table.insert(rows, { name = name, same = table.getn(diff) == 0, diff = table.concat(diff, ", "),
      newer = o.ts > (sepgp_settings_ts or 0), t = o.t })
  end
  table.sort(rows, function(a, b) return a.name < b.name end)
  return rows
end

function T:OfficersText()
  local rows = self:OfficerRows()
  if table.getn(rows) == 0 then
    return self.asked and "No officer has answered yet." or "Ask the officers online whether their settings match yours."
  end
  local parts = {}
  for _, r in ipairs(rows) do
    if r.same then table.insert(parts, "|cff7bd88f" .. r.name .. ": same|r")
    else
      table.insert(parts, string.format("|cffff8a6a%s: %s differ%s|r", r.name, r.diff, r.newer and " (theirs is newer)" or " (yours is newer)"))
    end
  end
  return table.concat(parts, "   ")
end

---------------------------------------------------------------------------
-- Attendance report
---------------------------------------------------------------------------
-- text lines: everyone with raid EP in the last N nights, lowest first, and
-- who missed the last `recent` nights in a row
function T:AttendanceLines(recent)
  local I = sepgp_insights
  recent = recent or 3
  local att, nights = I:Attendance()
  local lines = {}
  if nights == 0 then return { "No raid nights in the EP/GP log yet." } end
  local list = {}
  for name, n in pairs(att) do table.insert(list, { name = name, n = n }) end
  table.sort(list, function(a, b) if a.n ~= b.n then return a.n < b.n end return a.name < b.name end)
  local last = I:Nights(recent)
  table.insert(lines, string.format("BoW-EPGP attendance: last %d raid nights (%s to %s)", nights,
    I:Nights(nights)[nights] and I:Nights(nights)[nights].label or "?", last[1] and last[1].label or "?"))
  table.insert(lines, "")
  -- missed the last `recent` nights (but came before)
  local recentAtt = I:Attendance(recent)
  local missed = {}
  for _, e in ipairs(list) do
    if not recentAtt[e.name] then table.insert(missed, e.name) end
  end
  table.sort(missed)
  if table.getn(last) >= recent then
    table.insert(lines, string.format("Missed the last %d nights (%d): %s", recent, table.getn(missed),
      table.getn(missed) > 0 and table.concat(missed, ", ") or "nobody"))
    table.insert(lines, "")
  end
  table.insert(lines, "Nights attended:")
  for _, e in ipairs(list) do
    table.insert(lines, string.format("  %2d/%d  %3d%%  %s", e.n, nights, math.floor(e.n * 100 / nights + 0.5), e.name))
  end
  return lines
end

---------------------------------------------------------------------------
-- Standby from the guild: online, level 60 mains not in the raid
---------------------------------------------------------------------------
function T:OnlineNotInRaid()
  local inRaid = {}
  for i = 1, GetNumRaidMembers() do
    local n = GetRaidRosterInfo(i)
    if n then inRaid[n] = true end
  end
  local out = {}
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, level, _, _, _, officernote, online = GetGuildRosterInfo(i)
    if name and online and (tonumber(level) or 0) >= 60 and not inRaid[name] and name ~= me()
      and not sepgp:parseAlt(name, officernote) then
      table.insert(out, name)
    end
  end
  table.sort(out)
  return out
end

---------------------------------------------------------------------------
-- Loot report: per player, over the last N weeks: items won, GP spent,
-- nights attended, and "dry spells" (came often, won nothing)
---------------------------------------------------------------------------
local function plain(link) return sepgp_insights:PlainItem(link) end

function T:LootReport(weeks)
  local I = sepgp_insights
  weeks = weeks or 4
  local since = time() - weeks * 7 * 86400
  local att, nights = I:Attendance(nil, since)
  local people = {}
  local function person(n)
    if not people[n] then people[n] = { name = n, items = {}, gp = 0, att = 0 } end
    return people[n]
  end
  for n, k in pairs(att) do person(n).att = k end
  local l = sepgp_historyMod:store()
  for i = 1, table.getn(l) do
    local e = l[i]
    if e.t >= since and e.kind == "GP" and e.item and e.item ~= "" and not e.undoOf and not e.undone then
      for _, r in ipairs(e.rows) do
        if (r[2] or 0) >= 0 then
          local p = person(r[3] or r[1])
          table.insert(p.items, plain(e.item))
          p.gp = p.gp + (r[2] or 0)
        end
      end
    end
  end
  local list = {}
  for _, p in pairs(people) do table.insert(list, p) end
  table.sort(list, function(a, b)
    if table.getn(a.items) ~= table.getn(b.items) then return table.getn(a.items) > table.getn(b.items) end
    if a.gp ~= b.gp then return a.gp > b.gp end
    return a.name < b.name
  end)
  local lines = {}
  local function add(x) table.insert(lines, x) end
  add(string.format("BoW-EPGP loot report: last %d weeks (%s to %s), %d raid nights", weeks,
    date("%b %d", since), date("%b %d", time()), nights))
  if nights == 0 and table.getn(list) == 0 then add("") add("Nothing in the EP/GP log for those weeks.") return lines end
  -- dry spells: half the nights or more, nothing won
  local dry = {}
  for _, p in ipairs(list) do
    if table.getn(p.items) == 0 and nights > 0 and p.att * 2 >= nights then table.insert(dry, p) end
  end
  table.sort(dry, function(a, b) if a.att ~= b.att then return a.att > b.att end return a.name < b.name end)
  add("")
  add(string.format("Dry spells - came to half the nights or more, won nothing (%d):", table.getn(dry)))
  for _, p in ipairs(dry) do add(string.format("  %s  %d/%d nights", p.name, p.att, nights)) end
  if table.getn(dry) == 0 then add("  nobody") end
  add("")
  add("Items won:")
  local any
  for _, p in ipairs(list) do
    local n = table.getn(p.items)
    if n > 0 then
      any = true
      local shown = {}
      for i = 1, math.min(n, 4) do table.insert(shown, p.items[i]) end
      add(string.format("  %s  %d item%s, %d GP, %d/%d nights: %s%s", p.name, n, n == 1 and "" or "s", p.gp, p.att, nights,
        table.concat(shown, ", "), n > 4 and string.format(" and %d more", n - 4) or ""))
    end
  end
  if not any then add("  none") end
  return lines
end

---------------------------------------------------------------------------
-- Inactive players: points, but no raid EP for N weeks
---------------------------------------------------------------------------
T.inactiveWeeks = 4

-- rows { {name=, class=, ep=, gp=, last=t or nil} }, and how far the log goes back
function T:Inactive(weeks)
  weeks = weeks or self.inactiveWeeks
  local cutoff = time() - weeks * 7 * 86400
  local seen = {}
  local l = sepgp_historyMod:store()
  local oldest = l[1] and l[1].t or time()
  for i = 1, table.getn(l) do
    local e = l[i]
    if sepgp_insights.isRaidEP(e) or sepgp_insights.isStandby(e) then
      for _, r in ipairs(e.rows) do
        for _, n in ipairs({ r[1], r[3] }) do
          if n and (not seen[n] or seen[n] < e.t) then seen[n] = e.t end
        end
      end
    end
  end
  local rows = {}
  local base = sepgp.VARS.basegp
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class = GetGuildRosterInfo(i)
    local ep, gp = sepgp:parseEPGP(sepgp:currentOfficerNote(i) or "")
    if name and ep and (ep > 0 or gp > base) then
      local ext = sepgp.external_mains_reverse and sepgp.external_mains_reverse[name]
      local last = seen[name] or (ext and seen[ext])
      if not last or last < cutoff then
        table.insert(rows, { name = name, ext = ext, class = class, ep = ep, gp = gp, last = last })
      end
    end
  end
  table.sort(rows, function(a, b)
    if (a.last or 0) ~= (b.last or 0) then return (a.last or 0) < (b.last or 0) end
    return a.name < b.name
  end)
  return rows, oldest
end

-- 0 EP / base GP, logged (one EP and one GP entry), after a backup
function T:ResetPlayers(names, reason)
  if not sepgp._isAdmin() then return 0 end
  if table.getn(names) == 0 then return 0 end
  sepgp:backupNotes(reason or "inactive reset")
  reason = reason or "Inactive: reset"
  local base = sepgp.VARS.basegp
  local n = 0
  sepgp:historyBegin("EP", reason)
  local gps = {}
  for _, name in ipairs(names) do
    local idx = sepgp:guildIndex(name)
    local ep, gp = sepgp:parseEPGP(idx and sepgp:currentOfficerNote(idx) or "")
    if ep and gp then
      sepgp:update_epgp_v3(0, base, idx, name, sepgp:currentOfficerNote(idx))
      if ep > 0 then sepgp:historyRow("EP", name, -ep) end
      if gp > base then table.insert(gps, { name, base - gp }) end
      n = n + 1
    end
  end
  sepgp:historyEnd()
  if table.getn(gps) > 0 then
    sepgp:historyBegin("GP", reason)
    for _, g in ipairs(gps) do sepgp:historyRow("GP", g[1], g[2]) end
    sepgp:historyEnd()
  end
  sepgp:adminSay(string.format("[EPGP-AUDIT] %s reset %d inactive players to 0 EP / %d GP: %s", UnitName("player"), n, base,
    table.concat(names, ", ")))
  sepgp:refreshPRTablets()
  return n
end

---------------------------------------------------------------------------
-- Start-of-raid checklist: what an officer looks at before the first pull,
-- in one place. { {what=, state="ok"|"warn"|"info", text=} }
---------------------------------------------------------------------------
-- a few names, then "and N more" (a list row has one line)
local function few(list, max)
  max = max or 4
  if table.getn(list) <= max then return table.concat(list, ", ") end
  local t = {}
  for i = 1, max do t[i] = list[i] end
  return table.concat(t, ", ") .. string.format(" and %d more", table.getn(list) - max)
end
T.few = few

function T:Checklist()
  local rows = {}
  local function add(what, state, s) table.insert(rows, { what = what, state = state, text = s }) end
  local n = GetNumRaidMembers()
  if n == 0 then
    add("Raid", "warn", "You are not in a raid.")
    return rows
  end
  local offline, outside = {}, {}
  if sepgp.buildExternalMainsTable then pcall(sepgp.buildExternalMainsTable, sepgp) end
  for i = 1, n do
    local name, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
    if name then
      if not online then table.insert(offline, name) end
      if not sepgp:guildIndex(name) and not (sepgp.external_mains or {})[string.lower(name)] then
        table.insert(outside, name)
      end
    end
  end
  add("Raid", "ok", string.format("%d in the raid.", n))
  if table.getn(offline) > 0 then
    add("Offline", "warn", string.format("%s%s", few(offline),
      sepgp_raid_ep_online_only ~= false and ": no raid EP while offline." or "."))
  end
  if table.getn(outside) > 0 then
    add("Not in the guild", "info", few(outside) .. ": no points to bid with.")
  end
  local SR = sepgp_softresMod
  local sr = sepgp:IsSoftResMode()
  add("Loot mode", "info", SR and SR:ModeText() or (sr and "Soft-reserve" or "EPGP"))
  local method, _, raidID = GetLootMethod()
  if sr then
    if SR:HasData() then
      local wrong = SR:WrongRaid()
      if wrong then add("Soft-reserves", "warn", "Imported for " .. wrong .. ", not this raid.")
      else add("Soft-reserves", "ok", string.format("%d players reserved.", SR:Info().players)) end
      local none = SR:NoReserve()
      if table.getn(none) > 0 then
        add("No reservation", "warn", string.format("%s (Soft-res tab: Remind).", few(none, 3)))
      end
    else
      add("Soft-reserves", "warn", "None imported: Soft-res tab, paste the raidres.fly.dev export.")
    end
    if method ~= "master" then
      local auto = sepgp_autolootMod and sepgp_autolootMod:AutoMasterOn()
      add("Loot method", auto and "info" or "warn", auto and "Master loot comes on when the raid leader targets a boss."
        or "Not master loot, and the switch on the boss is off.")
    end
  else
    if method == "master" then
      local who = (raidID and GetRaidRosterInfo(raidID)) or "?"
      add("Loot method", "ok", "Master loot: " .. who .. ".")
    else
      add("Loot method", "warn", "Not master loot: set it before the first boss, or bids can't be awarded.")
    end
  end
  local S = sepgp_standbyMod
  if S then
    local names = S:Names()
    add("Standby", "info", table.getn(names) > 0 and string.format("%s%s", few(names),
      S:IncludeInRaidEP() and " (get raid EP)." or ".") or "Nobody on standby.")
  end
  local OT = sepgp_ontime
  local ot = OT and OT.Summary and OT:Summary()
  add("On-time EP", "info", ot or "RaidCalendar isn't loaded: give it by hand on the Points tab.")
  add("Boss-kill EP", "info", sepgp_bossaward_auto and "Given by itself after each kill." or "Asked after each kill.")
  local trades = table.getn(sepgp._pendingTrades or {})
  if trades > 0 then add("Pending trades", "warn", string.format("%d from before: minimap menu > Raid > Pending trades.", trades)) end
  -- the raid addon check (asked when the list opens)
  local c = self.check
  if c and GetTime() - c.at < 600 then
    if GetTime() - c.at < self.WAIT then
      add("Addon", "info", "Asking the raid...")
    else
      local without, old = {}, {}
      for _, r in ipairs(self:CheckRows()) do
        if r.state == "none" then table.insert(without, r.name) elseif r.state == "old" then table.insert(old, r.name) end
      end
      if table.getn(without) + table.getn(old) == 0 then add("Addon", "ok", "Everyone has BoW-EPGP, the newest version.")
      else
        local t = {}
        if table.getn(without) > 0 then table.insert(t, "without: " .. few(without, 3)) end
        if table.getn(old) > 0 then table.insert(t, "old: " .. few(old, 3)) end
        add("Addon", "warn", table.concat(t, "; ") .. ". They bid by whisper.")
      end
    end
  end
  return rows
end

-- GLOBALS: sepgp, sepgp_toolsMod, sepgp_insights, sepgp_decay, sepgp_minep, sepgp_progress, sepgp_discount
-- GLOBALS: sepgp_altspool, sepgp_altpercent, sepgp_settings_ts
