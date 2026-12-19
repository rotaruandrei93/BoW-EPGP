-- raidinvite.lua
-- Officers: invite a Calendar raid's sign-ups (raidcal.lua) in one click,
-- like raid-helper's in-game invites.
--   * everyone signed up In (a role or class) who is online is invited; the
--     group turns into a raid on its own once the first one joins
--   * offline sign-ups can't be whispered (the game drops whispers to
--     players who are offline): they are invited when they log in
--   * while the raid has room, Late and Maybe sign-ups who are online get a
--     whisper: "whisper me inv". Anyone on the list who whispers inv is invited
--   * Sort groups: tanks in group 1, healers spread over the groups, then
--     melee, then ranged
--   * C'Thun groups: every group alike, for the spots around C'Thun
--     (Eye Beam jumps between players close together): healers, tanks,
--     melee and ranged each spread evenly over all the groups; each group's
--     biggest DPS (Chronicle's 30-day board) gets the group's mark, as on
--     the usual C'Thun map: 1 skull, 2 cross, 3 square, 4 moon, 5 triangle,
--     6 diamond, 7 circle, 8 star
-- WoW 1.12 / Lua 5.0 compatible.

local INV = {}
sepgp_invite = INV

local WINDOW = 2 * 3600            -- how long logins and whispers are watched
local LATE = { Late = true, Tentative = true }
local SKIP = { Bench = true, Absence = true }
local ROLE_OF_CLASS = { Warrior = "Melee", Rogue = "Melee", Hunter = "Ranged", Mage = "Ranged",
  Warlock = "Ranged", Priest = "Healer", Druid = "Healer", Paladin = "Healer", Shaman = "Healer" }

local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function admin() return sepgp._isAdmin and sepgp._isAdmin() end
local function me() return UnitName("player") end
local function lower(s) return string.lower(s or "") end
-- an option (Settings > Raid tools); on unless turned off
local function pref(k) return not (sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref(k) == false) end

-- the guild, by lower-case name: { name, class, online }
function INV:Guild()
  local out = {}
  for i = 1, (GetNumGuildMembers and GetNumGuildMembers(true)) or 0 do
    local n, _, _, _, class, _, _, _, online = GetGuildRosterInfo(i)
    if n then out[lower(n)] = { name = n, class = class, online = online and true or false } end
  end
  return out
end

-- the guild member a sign-up name means: "Ironshield", "ironshield (tank)",
-- "Bob / Ironshield", "Ironshield-alt"... the first word that is a member
function INV.match(signName, guild)
  local s = signName or ""
  if guild[lower(s)] then return guild[lower(s)] end
  for w in string.gfind(s, "%a+") do
    if guild[lower(w)] then return guild[lower(w)] end
  end
end

-- who is in the group now, by lower-case name
function INV:InGroup()
  local out = {}
  local n = GetNumRaidMembers() or 0
  if n > 0 then
    for i = 1, n do
      local name = GetRaidRosterInfo(i)
      if name then out[lower(name)] = true end
    end
  else
    for i = 1, (GetNumPartyMembers and GetNumPartyMembers()) or 0 do
      local name = UnitName("party" .. i)
      if name then out[lower(name)] = true end
    end
  end
  out[lower(me())] = true
  return out
end

-- the raid's sign-ups, sorted out: in (to invite), late (Late / Maybe),
-- and the names no guild member matches
function INV:Sort(e)
  local guild = self:Guild()
  local out = { going = {}, late = {}, unknown = {}, roles = {} }
  for _, s in ipairs((e and e.signUps) or {}) do
    local c = s.className or "?"
    if not SKIP[c] then
      local m = INV.match(s.name, guild)
      if not m then
        table.insert(out.unknown, s.name or "?")
      else
        local role = (sepgp_ui and sepgp_ui.rosterRole and sepgp_ui.rosterRole(c, s.specName)) or ROLE_OF_CLASS[m.class or ""]
        out.roles[lower(m.name)] = role
        table.insert(LATE[c] and out.late or out.going, { name = m.name, class = m.class, online = m.online, role = role })
      end
    end
  end
  return out
end

local function canInvite()
  if (GetNumRaidMembers() or 0) > 0 then return IsRaidLeader() or IsRaidOfficer() end
  if (GetNumPartyMembers and GetNumPartyMembers() or 0) > 0 then return IsPartyLeader and IsPartyLeader() end
  return true
end

-- invite now, or hold back while a party is full (it turns into a raid first)
function INV:Invite(name)
  if (GetNumRaidMembers() or 0) == 0 then
    local party = (GetNumPartyMembers and GetNumPartyMembers() or 0) + (self.sentParty or 0)
    if party >= 4 then
      table.insert(self.queue, name)
      return
    end
    self.sentParty = (self.sentParty or 0) + 1
  end
  InviteByName(name)
end

-- may I invite this raid's sign-ups? Officers, the opener of its
-- soft-reserve sheet (whatever their rank), and whoever leads the raid
function INV:MayRun(e)
  if admin() then return true end
  local SS = sepgp_srsheet
  local s = e and SS and SS.ForEvent and SS:ForEvent(e.id)
  if s and SS:CanManage(s) then return true end
  return (GetNumRaidMembers() or 0) > 0 and (IsRaidLeader() or IsRaidOfficer()) and true or false
end

-- the Calendar's "Invite sign-ups"
function INV:Start(e)
  if not self:MayRun(e) then return nil, "Only officers, the raid's SR sheet opener or its leader can invite its sign-ups." end
  if not e then return nil, "Pick a raid first." end
  if not canInvite() then return nil, "You need to lead the raid, or be an assistant, to invite." end
  local s = self:Sort(e)
  local here = self:InGroup()
  self.queue, self.sentParty = {}, 0
  self.event = e
  self.roles = s.roles
  self.waiting, self.asked = {}, {}
  self.untilT = time() + WINDOW
  local invited, offline, asked = {}, {}, {}
  for _, p in ipairs(s.going) do
    local k = lower(p.name)
    if not here[k] then
      if p.online then
        self:Invite(p.name)
        table.insert(invited, p.name)
      elseif pref("inviteOffline") then
        self.waiting[k] = true
        table.insert(offline, p.name)
      end
    end
  end
  -- room left: ask the Late and Maybe sign-ups who are online
  local limit = tonumber(e.limit) or 0
  if limit <= 0 then limit = 40 end
  local room = limit - table.getn(s.going)
  if room > 0 and pref("inviteWhisper") then
    local msg = string.format("There's room in %s tonight. Whisper me inv to join.", e.title or "the raid")
    for _, p in ipairs(s.late) do
      local k = lower(p.name)
      if not here[k] and p.online and table.getn(asked) < room then
        self.asked[k] = true
        SendChatMessage(msg, "WHISPER", nil, p.name)
        table.insert(asked, p.name)
      end
    end
  end
  local parts = { string.format("Invites for %s: %d sent.", e.title or "the raid", table.getn(invited)) }
  if table.getn(offline) > 0 then
    table.insert(parts, "Offline, invited when they log in: " .. table.concat(offline, ", ") .. ".")
  end
  if table.getn(asked) > 0 then
    table.insert(parts, "Late/Maybe asked to whisper inv: " .. table.concat(asked, ", ") .. ".")
  end
  if table.getn(s.unknown) > 0 then
    table.insert(parts, "Not in the guild under that name: " .. table.concat(s.unknown, ", ") .. ".")
  end
  say(table.concat(parts, " "))
  return { invited = invited, offline = offline, asked = asked, unknown = s.unknown }
end

function INV:Active() return self.untilT and time() < self.untilT end

-- a whisper of "inv" from someone on the list
function INV:OnWhisper(msg, sender)
  if not (self:Active() and sender) then return end
  local m = lower(string.gsub(msg or "", "^%s*(.-)%s*$", "%1"))
  if m ~= "inv" and m ~= "invite" then return end
  local k = lower(sender)
  if self.asked[k] or self.waiting[k] or (self.roles and self.roles[k]) then
    if not self:InGroup()[k] then self:Invite(sender) end
  end
end

-- "Name has come online." (the guild's login message)
function INV:OnSystem(msg)
  if not (self:Active() and msg) then return end
  local _, _, who = string.find(msg, "%[(.-)%]")
  if not who then _, _, who = string.find(msg, "^(%S+) has come online") end
  if who and self.waiting[lower(who)] then
    self.waiting[lower(who)] = nil
    self:Invite(who)
    say(who .. " logged in: invited.")
  end
end

-- the party filled up while invites were held back: make it a raid, then
-- send the rest
function INV:OnRoster()
  if not self.queue then return end
  local raid = GetNumRaidMembers() or 0
  if raid == 0 and (GetNumPartyMembers and GetNumPartyMembers() or 0) > 0 and table.getn(self.queue) > 0 then
    ConvertToRaid()
    return
  end
  if raid > 0 then
    self.sentParty = 0
    while table.getn(self.queue) > 0 do InviteByName(table.remove(self.queue, 1)) end
  end
end

---------------------------------------------------------------------------
-- Groups
---------------------------------------------------------------------------
-- members: { {name, role}, ... } in raid order. Returns [name] = group:
-- tanks in group 1 (then 2...), healers spread one at a time over the
-- groups in use, then melee, then ranged, filling from group 1 up.
function INV.plan(members)
  local n = table.getn(members)
  local G = math.max(1, math.min(8, math.ceil(n / 5)))
  local count, heal, out = {}, {}, {}
  for g = 1, 8 do count[g], heal[g] = 0, 0 end
  local function put(name, g) out[name] = g count[g] = count[g] + 1 end
  local function first()
    for g = 1, 8 do if count[g] < 5 then return g end end
  end
  local by = { Tank = {}, Healer = {}, Melee = {}, Ranged = {}, Other = {} }
  for _, m in ipairs(members) do table.insert(by[by[m.role or ""] and m.role or "Other"], m.name) end
  for _, name in ipairs(by.Tank) do put(name, first()) end
  for _, name in ipairs(by.Healer) do
    local best
    for g = 1, G do
      if count[g] < 5 and (not best or heal[g] < heal[best]) then best = g end
    end
    best = best or first()
    put(name, best)
    heal[best] = heal[best] + 1
  end
  for _, key in ipairs({ "Melee", "Other", "Ranged" }) do
    for _, name in ipairs(by[key]) do put(name, first()) end
  end
  return out
end

-- C'Thun: each group takes a spot around the room, so all 8 spots are used
-- however many came (a short raid has groups of 1 or 2), and every group
-- gets its share of each role: healers first, then tanks, melee, ranged,
-- each one to the group with the fewest of that role (then the fewest
-- people, then the lowest number). Returns [name] = group.
function INV.planCthun(members)
  local n = table.getn(members)
  local G = math.max(1, math.min(8, n))
  local count, has, out = {}, {}, {}
  for g = 1, 8 do count[g] = 0 end
  local by = { Tank = {}, Healer = {}, Melee = {}, Ranged = {}, Other = {} }
  for _, m in ipairs(members) do table.insert(by[by[m.role or ""] and m.role or "Other"], m.name) end
  for _, key in ipairs({ "Healer", "Tank", "Melee", "Ranged", "Other" }) do
    for g = 1, 8 do has[g] = 0 end
    for _, name in ipairs(by[key]) do
      local best
      for g = 1, G do
        if count[g] < 5 and (not best or has[g] < has[best] or (has[g] == has[best] and count[g] < count[best])) then best = g end
      end
      if not best then for g = 1, 8 do if count[g] < 5 then best = g break end end end
      out[name] = best
      count[best] = count[best] + 1
      has[best] = has[best] + 1
    end
  end
  return out
end

-- the moves to get from the groups now to the plan: SetRaidSubgroup into
-- a group with room, else a swap with someone who doesn't belong there.
-- cur: [name] = {index, group}; want: [name] = group.
-- Returns { {"set", index, group} or {"swap", index1, index2} }.
function INV.moves(cur, want)
  local count, at, out = {}, {}, {}
  for g = 1, 8 do count[g] = 0 end
  for name, c in pairs(cur) do count[c.group] = count[c.group] + 1 at[name] = c.group end
  local names = {}
  for name in pairs(cur) do table.insert(names, name) end
  table.sort(names)
  for _ = 1, 3 do
    local moved = false
    for _, name in ipairs(names) do
      local g = want[name]
      if g and at[name] ~= g then
        if count[g] < 5 then
          table.insert(out, { "set", cur[name].index, g })
          count[at[name]] = count[at[name]] - 1
          count[g] = count[g] + 1
          at[name] = g
          moved = true
        else
          for _, other in ipairs(names) do
            if at[other] == g and want[other] ~= g then
              table.insert(out, { "swap", cur[name].index, cur[other].index })
              at[other] = at[name]
              at[name] = g
              moved = true
              break
            end
          end
        end
      end
    end
    if not moved then break end
  end
  return out
end

-- a raid member's role: from the sign-ups when we invited, else the
-- Calendar's next raid, else by class
function INV:RoleOf(name, class)
  local k = lower(name)
  if self.roles and self.roles[k] then return self.roles[k] end
  local RC = sepgp_raidcal
  if RC and not self.calRoles then
    local e = RC:Upcoming()[1]
    self.calRoles = e and self:Sort(e).roles or {}
  end
  if self.calRoles and self.calRoles[k] then return self.calRoles[k] end
  return ROLE_OF_CLASS[class or ""]
end

-- the C'Thun map's marks by group (the game's numbers: 1 star, 2 circle,
-- 3 diamond, 4 triangle, 5 moon, 6 square, 7 cross, 8 skull)
INV.CTHUN_MARK = { 8, 7, 6, 5, 4, 3, 2, 1 }
local MARK_NAME = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }

-- whom to mark in each group: members { {name, role, dps} }, groups
-- [name] = group. The highest DPS among the damage dealers (no healers or
-- tanks); with no DPS known, a damage dealer anyway (melee first), else
-- whoever is there (a group of one healer still gets its spot's mark).
-- Returns [group] = name.
function INV.cthunMarks(members, groups)
  local pick, rank = {}, {}
  local ROLE_RANK = { Melee = 3, Ranged = 3, Other = 2, Tank = 1, Healer = 0.5 }
  for _, m in ipairs(members) do
    local g = groups[m.name]
    local rr = ROLE_RANK[m.role or "Other"] or (m.role ~= "Healer" and 2) or 0
    if g and rr > 0 then
      local key = { rr >= 3 and 1 or 0, m.dps or -1, rr, m.role == "Melee" and 1 or 0 }
      local cur = rank[g]
      local better = not cur
      if cur then
        for k = 1, 4 do
          if key[k] ~= cur[k] then better = key[k] > cur[k] break end
        end
      end
      if better then pick[g], rank[g] = m.name, key end
    end
  end
  return pick
end

-- the marks on the raid (raid leader or assistant): for groups [name] = group
function INV:MarkCthun(groups)
  if not SetRaidTarget then return 0 end
  local CH = sepgp_chronicle
  local dps = {}
  if CH and CH.Board then
    local okB, rows = pcall(function() return CH:Board("dps") end)
    if okB and type(rows) == "table" then for _, r in ipairs(rows) do dps[r.name] = r.value end end
  end
  local members, unit = {}, {}
  for i = 1, GetNumRaidMembers() or 0 do
    local name, _, group, _, class = GetRaidRosterInfo(i)
    if name then
      table.insert(members, { name = name, role = self:RoleOf(name, class), dps = dps[name] })
      unit[name] = "raid" .. i
    end
  end
  local picks, said = INV.cthunMarks(members, groups), {}
  self.cthunMarked = {}
  for g = 1, 8 do
    local name = picks[g]
    if name and unit[name] then
      SetRaidTarget(unit[name], INV.CTHUN_MARK[g])
      self.cthunMarked[name] = INV.CTHUN_MARK[g]
      table.insert(said, string.format("%d %s %s", g, MARK_NAME[INV.CTHUN_MARK[g]], name))
    end
  end
  if table.getn(said) > 0 then say("C'Thun marks: " .. table.concat(said, ", ") .. ".") end
  return table.getn(said)
end

-- how: nil (tanks in group 1) or "cthun" (every group alike, and marked)
function INV:SortGroups(how)
  if not self:MayRun(self.event) then return nil, "Only officers, the raid's SR sheet opener or its leader can sort it." end
  local n = GetNumRaidMembers() or 0
  if n == 0 then return nil, "You're not in a raid." end
  if not (IsRaidLeader() or IsRaidOfficer()) then return nil, "You need to lead the raid, or be an assistant." end
  self.calRoles = nil
  local members, cur = {}, {}
  for i = 1, n do
    local name, _, group, _, class = GetRaidRosterInfo(i)
    if name then
      table.insert(members, { name = name, role = self:RoleOf(name, class) })
      cur[name] = { index = i, group = group or 1 }
    end
  end
  local want = (how == "cthun" and INV.planCthun or INV.plan)(members)
  -- C'Thun: the groups as they were, for Undo C'Thun (the first sort's,
  -- when it's pressed again)
  if how == "cthun" and not self.beforeCthun then
    self.beforeCthun = {}
    for name, c in pairs(cur) do self.beforeCthun[name] = c.group end
  end
  local moves = INV.moves(cur, want)
  for _, m in ipairs(moves) do
    if m[1] == "set" then SetRaidSubgroup(m[2], m[3]) else SwapRaidSubgroup(m[2], m[3]) end
  end
  local what = (how == "cthun") and "for C'Thun: healers, tanks, melee and ranged spread evenly, one group per spot"
    or "tanks in group 1, healers spread out"
  say(table.getn(moves) == 0 and "The groups are already sorted." or
    string.format("Groups sorted %s (%d moves).", what, table.getn(moves)))
  -- (marked by the plan: the moves reach the roster a moment later)
  if how == "cthun" then self:MarkCthun(want) end
  return moves
end

-- C'Thun is over: everyone back in the group they were in before C'Thun
-- Groups (those who joined since stay where they are), and its marks off
function INV:UndoCthun()
  local before = self.beforeCthun
  if not before then return nil, "Nothing to undo: C'Thun Groups wasn't used (since the last undo)." end
  local n = GetNumRaidMembers() or 0
  if n == 0 then return nil, "You're not in a raid." end
  if not (IsRaidLeader() or IsRaidOfficer()) then return nil, "You need to lead the raid, or be an assistant." end
  local cur, want, unit = {}, {}, {}
  for i = 1, n do
    local name, _, group = GetRaidRosterInfo(i)
    if name then
      cur[name] = { index = i, group = group or 1 }
      want[name] = before[name] or group or 1
      unit[name] = "raid" .. i
    end
  end
  local moves = INV.moves(cur, want)
  for _, m in ipairs(moves) do
    if m[1] == "set" then SetRaidSubgroup(m[2], m[3]) else SwapRaidSubgroup(m[2], m[3]) end
  end
  -- the marks C'Thun Groups set, if they're still the ones on those players
  local cleared = 0
  if SetRaidTarget then
    for name, icon in pairs(self.cthunMarked or {}) do
      local u = unit[name]
      if u and (not GetRaidTargetIndex or GetRaidTargetIndex(u) == icon) then
        SetRaidTarget(u, 0)
        cleared = cleared + 1
      end
    end
  end
  self.beforeCthun, self.cthunMarked = nil, nil
  say(string.format("C'Thun undone: groups as before (%d moves), %d marks off.", table.getn(moves), cleared))
  return moves
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_WHISPER")
ev:RegisterEvent("CHAT_MSG_SYSTEM")
ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:SetScript("OnEvent", function()
  if event == "CHAT_MSG_WHISPER" then INV:OnWhisper(arg1, arg2)
  elseif event == "CHAT_MSG_SYSTEM" then INV:OnSystem(arg1)
  else INV:OnRoster() end
end)
