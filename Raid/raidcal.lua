-- raidcal.lua
-- Raid sign-ups through Discord (raid-helper.dev), by way of RaidCalendarBot:
-- a program a guild member runs, which logs into WoW as a character of its
-- own and answers addon messages on the guild channel (prefix "RaidCal").
-- BoW-EPGP speaks the same messages as the RaidCalendar addon, so the same
-- bot serves both.
--
--   link:     RDID {name}        -> DID {success, player, userId}
--             RDAUTH {userId}    -> (a DM on Discord to confirm) DAUTH {...}
--   bot:      RBSTATUS           -> BSTATUS {player, botName, discordBot, srAdmins}
--   raids:    REVENTS            -> EVENTS {events = {...}, player}
--             REVENT {id}        -> EVENT {the raid, with its sign-ups}
--   sign-up:  CHCHECK {userId, channelId}  -> CHCHECK_RESULT {success, channelId}
--             SIGNUP {eventId, userId, className, specName, channelId, name}
--             SIGNUP_EDIT {eventId, signupId, className, specName, channelId, name}
--                                -> SIGNUP_RESULT {success, eventId, signUp, lastUpdated}
-- Long answers come in chunks: "CT::<n>", then "C1::..." to "Cn::...".
--
-- The bot sends Lua table text. It is READ, never run: RC.parse below accepts
-- only tables, strings, numbers, true / false / nil. Only the bot's messages
-- are taken (the character named in BSTATUS), and BSTATUS only when the bot
-- sends it about itself, in answer to us.
-- Soft-reserves are not done here: they are picked in game (srsheet.lua).
-- WoW 1.12 / Lua 5.0 compatible.

-- the real error(), kept at load: "hide errors" addons (ShaguTweaks) swap
-- the global for one that does nothing, and the parser below relies on it
-- to stop on bad data (without it, it could loop)
local error = error
local RC = {}
sepgp_raidcal = RC
RC.PREFIX = "RaidCal"

local function me() return UnitName("player") end
local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end

function RC:DB()
  if type(sepgp_calendar) ~= "table" then sepgp_calendar = {} end
  local d = sepgp_calendar
  d.events = d.events or {}
  d.roles = d.roles or {}
  d.access = d.access or {}
  return d
end

---------------------------------------------------------------------------
-- Reading and writing Lua table text
---------------------------------------------------------------------------
-- value, or nil and why. Only data: { }, "strings", numbers, true/false/nil.
function RC.parse(s)
  if type(s) ~= "string" then return nil, "no text" end
  local pos, len = 1, string.len(s)
  local depth = 0
  local function ws()
    while pos <= len do
      local c = string.sub(s, pos, pos)
      if c == " " or c == "\t" or c == "\n" or c == "\r" then pos = pos + 1 else break end
    end
  end
  local value
  local function str()
    local q = string.sub(s, pos, pos)
    pos = pos + 1
    local out = {}
    while pos <= len do
      local c = string.sub(s, pos, pos)
      if c == q then pos = pos + 1 return table.concat(out) end
      if c == "\\" then
        local n = string.sub(s, pos + 1, pos + 1)
        if n == "n" then table.insert(out, "\n") pos = pos + 2
        elseif n == "t" then table.insert(out, "\t") pos = pos + 2
        elseif n == "r" then table.insert(out, "\r") pos = pos + 2
        elseif string.find(n, "%d") then
          local _, e, digits = string.find(s, "^(%d%d?%d?)", pos + 1)
          local code = tonumber(digits)
          if code > 255 then error("bad escape") end
          table.insert(out, string.char(code))
          pos = e + 1
        elseif n == "" then error("unfinished string")
        else table.insert(out, n) pos = pos + 2 end
      else
        table.insert(out, c)
        pos = pos + 1
      end
    end
    error("unfinished string")
  end
  local function num()
    local _, e, n = string.find(s, "^(%-?%d+%.?%d*[eE]?[%-+]?%d*)", pos)
    if not n or not tonumber(n) then error("bad number") end
    pos = e + 1
    return tonumber(n)
  end
  local function tbl()
    depth = depth + 1
    if depth > 30 then error("too deep") end
    pos = pos + 1
    local out, n = {}, 1
    while true do
      ws()
      local c = string.sub(s, pos, pos)
      if c == "}" then pos = pos + 1 depth = depth - 1 return out end
      if c == "" then error("unfinished table") end
      local key
      if c == "[" then
        pos = pos + 1
        ws()
        key = value()
        ws()
        if string.sub(s, pos, pos) ~= "]" then error("expected ]") end
        pos = pos + 1
        ws()
        if string.sub(s, pos, pos) ~= "=" then error("expected =") end
        pos = pos + 1
      else
        local _, e, word = string.find(s, "^([%a_][%w_]*)%s*=", pos)
        if word and string.sub(s, e + 1, e + 1) ~= "=" then
          key = word
          pos = e + 1
        end
      end
      ws()
      local v = value()
      if key == nil then out[n] = v n = n + 1 else out[key] = v end
      ws()
      c = string.sub(s, pos, pos)
      if c == "," or c == ";" then pos = pos + 1
      elseif c ~= "}" then error("expected , or }") end
    end
  end
  value = function()
    ws()
    local c = string.sub(s, pos, pos)
    if c == "{" then return tbl() end
    if c == "\"" or c == "'" then return str() end
    if c == "-" or string.find(c, "%d") then return num() end
    for word, v in pairs({ ["true"] = true, ["false"] = false, ["nil"] = "__nil", ["null"] = "__nil" }) do
      if string.sub(s, pos, pos + string.len(word) - 1) == word and not string.find(string.sub(s, pos + string.len(word), pos + string.len(word)), "[%w_]") then
        pos = pos + string.len(word)
        if v == "__nil" then return nil end
        return v
      end
    end
    error("unexpected " .. (c ~= "" and c or "end"))
  end
  local ok, res = pcall(function()
    local v = value()
    ws()
    if pos <= len then error("text after the value") end
    return v
  end)
  if not ok then return nil, res end
  return res
end

local function isArray(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  for i = 1, n do if t[i] == nil then return false end end
  return true
end

-- the bot reads Lua table text: {["key"]=value,...}, arrays {a,b}
function RC.flatten(v)
  local t = type(v)
  if t == "table" then
    local items = {}
    if isArray(v) then
      for i = 1, table.getn(v) do table.insert(items, RC.flatten(v[i])) end
    else
      -- sorted by their text; each value looked up by its own key (a
      -- number key, e.g. a hard-reserved item id, isn't its text)
      local keys = {}
      for k in pairs(v) do table.insert(keys, k) end
      table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
      for _, k in ipairs(keys) do table.insert(items, "[\"" .. tostring(k) .. "\"]=" .. RC.flatten(v[k])) end
    end
    return "{" .. table.concat(items, ",") .. "}"
  elseif t == "string" then
    return "\"" .. string.gsub(string.gsub(v, "\\", "\\\\"), "\"", "\\\"") .. "\""
  elseif t == "number" or t == "boolean" then
    return tostring(v)
  end
  return "nil"
end

-- the bot's short keys and values ("#33" for "Healer"), spelled out
local KEYS = {
  a = "announcements", n = "name", ct = "closingTime", s = "startTime", cl = "classes", l = "lastUpdated",
  e = "entryTime", d = "description", le = "leaderName", ch = "channelType", ld = "leaderId", si = "signUps",
  cn = "channelName", ef = "effectiveName", r = "roleName", c = "color", et = "endTime", i = "id",
  se = "serverId", t = "templateId", da = "date", ro = "roles", st = "status", cs = "className",
  sp = "specName", p = "position", ti = "time", u = "userId", tl = "title", ty = "type", li = "limit",
  ci = "channelId", sc = "specs", di = "displayTitle", su = "signUpCount", co = "closeTime",
}
local VALUES = {}
for i, v in ipairs({ "Tanks", "Arms", "Fury", "Protection", "Protection1", "Holy", "Holy1", "Retribution",
  "Guardian", "Combat", "Demonology", "Destruction", "Enhancement", "Dps", "Feral", "Assassination",
  "Subtlety", "Survival", "Beastmastery", "Arcane", "Fire", "Frost", "Affliction", "Marksmanship",
  "Balance", "Shadow", "Smite", "Elemental", "Ranged", "Discipline", "Restoration", "Restoration1",
  "Healer", "Late", "Bench", "Tentative", "Absence", "Healers", "Melee", "Tank", "primary",
  "Druid", "DruidBalance", "DruidFeral", "DruidRestoration", "DruidBear", "Hunter", "HunterBeastMastery",
  "HunterMarksmanship", "HunterSurvival", "Mage", "MageArcane", "MageFire", "MageFrost", "Paladin",
  "PaladinHoly", "PaladinProtection", "PaladinRetribution", "Priest", "PriestDiscipline", "PriestHoly",
  "PriestShadow", "Rogue", "RogueSwords", "RogueDaggers", "RogueMaces", "Shaman", "ShamanElemental",
  "ShamanEnchancement", "ShamanRestoration", "ShamanTank", "Warlock", "WarlockAffliction", "Demonology",
  "Destruction", "Warrior", "WarriorArms", "WarriorFury", "WarriorProtection" }) do
  VALUES["#" .. i] = v
end

function RC.decode(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for k, v in pairs(t) do
    if type(v) == "table" then v = RC.decode(v)
    elseif type(v) == "string" then v = VALUES[v] or v end
    out[KEYS[k] or k] = v
  end
  return out
end

-- raid-helper titles carry Discord emoji codes: "<:mc:123> Molten Core"
local function cleanTitle(s)
  s = string.gsub(s or "", "<a?:[%w_]+:%d+>", "")
  s = string.gsub(s, "^%s+", "")
  return s
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
function RC:Send(cmd, data)
  local msg = cmd .. "::" .. (data and RC.flatten(data) or "")
  if string.len(msg) + string.len(self.PREFIX) > 250 then
    say("Calendar: that message is too long to send.")
    return false
  end
  if not IsInGuild or not IsInGuild() then return false end
  SendAddonMessage(self.PREFIX, msg, "GUILD")
  return true
end

function RC:Changed()
  if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("calendar") then sepgp_ui:RefreshSoon() end
end

-- the bot answers who it is (asked at login and from the Calendar tab)
function RC:AskBot()
  self.askedBot = GetTime()
  return self:Send("RBSTATUS")
end

-- step 1 of linking: who is this on Discord?
function RC:FindDiscord(name)
  name = string.gsub(name or "", "^%s*(.-)%s*$", "%1")
  if name == "" then return nil, "Type your Discord name first." end
  self.linking = { name = name, step = "find" }
  self:Send("RDID", { name = name })
  self:Changed()
  return true
end

-- step 2: ask Discord to confirm (a DM from the bot)
function RC:Authorize(userId)
  self.linking = { userId = userId, step = "confirm" }
  self:Send("RDAUTH", { userId = userId })
  self:Changed()
end

function RC:Unlink()
  local d = self:DB()
  d.discordId = nil
  self.linking = nil
  self:Changed()
end

function RC:RequestEvents()
  self.requested = GetTime()
  return self:Send("REVENTS")
end

function RC:RequestEvent(id)
  return self:Send("REVENT", { id = id })
end

-- may this Discord user sign up in the raid's channel? (the bot checks)
function RC:CheckAccess(eventId)
  local d = self:DB()
  local e = d.events[eventId]
  if not (e and d.discordId and e.channelId) then return end
  self:Send("CHCHECK", { userId = d.discordId, channelId = e.channelId, renew = false })
end

---------------------------------------------------------------------------
-- The raids
---------------------------------------------------------------------------
-- upcoming raids, soonest first (ended more than 3 hours ago: gone)
function RC:Upcoming()
  local d = self:DB()
  local now = time()
  local out = {}
  for _, e in pairs(d.events) do
    local ends = tonumber(e.endTime) or ((tonumber(e.startTime) or 0) + 3 * 3600)
    if ends > now - 3 * 3600 then table.insert(out, e) end
  end
  table.sort(out, function(a, b)
    local x, y = tonumber(a.startTime) or 0, tonumber(b.startTime) or 0
    if x ~= y then return x < y end
    return tostring(a.id) < tostring(b.id)
  end)
  return out
end

-- your sign-up in a raid, or nil
function RC:MySignup(e)
  local id = self:DB().discordId
  if not (e and id) then return nil end
  for _, s in ipairs(e.signUps or {}) do
    if tostring(s.userId) == tostring(id) then return s end
  end
end

-- the roles you can sign up as: { {name=class, specs={names}} } (the
-- template's "primary" classes); and the other choices (Late, Bench,
-- Tentative, Absence)
function RC:Choices(e)
  local main, other = {}, {}
  for _, c in ipairs((e and e.classes) or {}) do
    if c.type == "primary" then
      local specs = {}
      for _, sp in ipairs(c.specs or {}) do table.insert(specs, sp.name) end
      table.insert(main, { name = c.name, specs = specs })
    else
      table.insert(other, c.name)
    end
  end
  return main, other
end

-- sign-ups per role, as on raid-helper: { [className] = count }
function RC:Counts(e)
  local out, total = {}, 0
  for _, s in ipairs((e and e.signUps) or {}) do
    local c = s.className or "?"
    out[c] = (out[c] or 0) + 1
    if c ~= "Absence" and c ~= "Tentative" and c ~= "Late" and c ~= "Bench" then total = total + 1 end
  end
  return out, total
end

-- remembered role per raid template, like the RaidCalendar addon
function RC:Role(e)
  local r = self:DB().roles[tostring(e and e.templateId or "")]
  if r then return r.className, r.specName end
end
function RC:SetRole(e, className, specName)
  self:DB().roles[tostring(e.templateId or "")] = { className = className, specName = specName }
end

-- Sign up (or change your sign-up). className: a role or class of the
-- template, or "Late" / "Bench" / "Tentative" / "Absence".
function RC:SignUp(eventId, className, specName)
  local d = self:DB()
  local e = d.events[eventId]
  if not e then return nil, "That raid isn't known yet. Click Refresh." end
  if not d.discordId then return nil, "Link your Discord first." end
  if not className then return nil, "Pick a role first." end
  -- a status goes with itself as its spec, as raid-helper keeps it (Late /
  -- Late): with none, the bot sent an empty one, refused as "Invalid Spec Name"
  if not specName and (className == "Late" or className == "Tentative" or className == "Bench"
    or className == "Absence") then specName = className end
  -- a role remembered from another kind of raid may not be in this one's:
  -- raid-helper would refuse it ("Invalid Spec Name"), so ask here instead
  if e.classes and table.getn(e.classes) > 0 and specName ~= className then
    local found, specOk
    for _, c in ipairs(e.classes) do
      if c.name == className then
        found = true
        if not c.specs or table.getn(c.specs) == 0 then specOk = true end
        for _, sp in ipairs(c.specs or {}) do if sp.name == specName then specOk = true end end
      end
    end
    if not (found and specOk) then
      return nil, "This raid has no " .. tostring(className) .. (specName and (" (" .. specName .. ")") or "") .. " to sign up as: pick your role again."
    end
  end
  local name = d.useCharName and me() or nil
  local mine = self:MySignup(e)
  if mine then
    self:Send("SIGNUP_EDIT", { eventId = e.id, signupId = mine.id, className = className, specName = specName,
      channelId = e.channelId, name = name })
  else
    self:Send("SIGNUP", { eventId = e.id, userId = d.discordId, className = className, specName = specName,
      channelId = e.channelId, name = name })
  end
  self.pending = { eventId = e.id, at = GetTime() }
  self:Changed()
  return true
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local chunks = {}

function RC:FromBot(sender)
  local bot = self:DB().bot
  return bot and sender == bot
end

function RC:OnCommand(cmd, data, sender)
  local d = self:DB()
  local mine = type(data) == "table" and data.player == me()
  if cmd == "BSTATUS" then
    -- only the bot's own answer to us
    if mine and data.botName and data.botName == sender then
      d.bot, d.discordBot, d.srAdmins = sender, data.discordBot, data.srAdmins
      self.botSeen = GetTime()
      self:Changed()
    end
    return
  end
  if not self:FromBot(sender) then return end
  self.botSeen = GetTime()
  -- Chronicle raid rankings (chronicle.lua)
  if string.sub(cmd, 1, 5) == "CHRON" then
    if sepgp_chronicle then sepgp_chronicle:OnBot(cmd, data) end
    return
  end
  -- auction-house prices and the realm census (botextras.lua)
  if cmd == "PRICE" or cmd == "CENSUS" then
    if sepgp_botextras then sepgp_botextras:OnBot(cmd, data) end
    return
  end
  if cmd == "DID" then
    if mine then
      if data.success and data.userId and data.userId ~= "" then
        self:Authorize(data.userId)
      else
        self.linking = { step = "notfound", name = self.linking and self.linking.name }
        self:Changed()
      end
    end
  elseif cmd == "DAUTH" then
    if mine then
      if data.success then
        d.discordId = data.userId
        self.linking = nil
        say("Calendar: your Discord is linked. You can sign up for raids now.")
        self:RequestEvents()
      else
        self.linking = { step = "refused" }
      end
      self:Changed()
    end
  elseif cmd == "CHCHECK_RESULT" then
    if mine and data.channelId then
      d.access[tostring(data.channelId)] = data.success and true or false
      self:Changed()
    end
  elseif cmd == "EVENTS" then
    data = RC.decode(data)
    if data.error then if mine then say("Calendar: " .. tostring(data.error)) end return end
    local seen = {}
    for _, ev in ipairs(data.events or {}) do
      if ev.id then
        local id = tostring(ev.id)
        seen[id] = true
        local old = d.events[id]
        if old then
          old.isPublic = ev.isPublic
          old.signUpCount = ev.signUpCount or old.signUpCount
          if mine and (tonumber(ev.lastUpdated) or 0) > (tonumber(old.lastUpdated) or 0) then self:RequestEvent(id) end
        else
          ev.id = id
          ev.title = cleanTitle(ev.title)
          d.events[id] = ev
          if mine then self:RequestEvent(id) end
        end
      end
    end
    for id in pairs(d.events) do if not seen[id] then d.events[id] = nil end end
    d.lastUpdated = time()
    self:Changed()
  elseif cmd == "EVENT" then
    data = RC.decode(data)
    if not data.id then return end
    data.id = tostring(data.id)
    data.title = cleanTitle(data.title)
    data.signUps = data.signUps or {}
    d.events[data.id] = data
    self:Changed()
  elseif cmd == "SIGNUP_RESULT" then
    data = RC.decode(data)
    local e = data.eventId and d.events[tostring(data.eventId)]
    if data.success and e and type(data.signUp) == "table" then
      e.signUps = e.signUps or {}
      local found
      for i, s in ipairs(e.signUps) do
        if tostring(s.id) == tostring(data.signUp.id) then e.signUps[i] = data.signUp found = true end
      end
      if not found then table.insert(e.signUps, data.signUp) end
      e.lastUpdated = tonumber(data.lastUpdated) or e.lastUpdated
      if mine then
        self.pending = nil
        say("Calendar: signed up for " .. (e.title or "the raid") .. " as " .. tostring(data.signUp.className) .. ".")
      end
      self:Changed()
    elseif mine then
      self.pending = nil
      say("Calendar: sign-up failed: " .. tostring(data.status or "unknown error"))
      self:Changed()
    end
  end
end

function RC:OnAddon(prefix, msg, channel, sender)
  if prefix ~= self.PREFIX or not msg or sender == me() then return end
  local _, _, cmd, rest = string.find(msg, "^([_%u%d]-)::(.*)$")
  if not cmd then return end
  -- chunks: only the bot sends them
  if cmd == "CT" then
    if not self:FromBot(sender) then return end
    chunks[sender] = { total = tonumber(rest) or 0, parts = {} }
    return
  end
  local _, _, nChunk = string.find(cmd, "^C(%d+)$")
  if nChunk then
    local c = chunks[sender]
    if not (c and self:FromBot(sender)) then return end
    c.parts[tonumber(nChunk)] = rest
    if tonumber(nChunk) == c.total then
      local all = {}
      for i = 1, c.total do
        if not c.parts[i] then chunks[sender] = nil return end
        table.insert(all, c.parts[i])
      end
      chunks[sender] = nil
      local text = table.concat(all)
      local _, _, cmd2, rest2 = string.find(text, "^([_%u%d]-)::(.*)$")
      if cmd2 then self:Handle(cmd2, rest2, sender) end
    end
    return
  end
  self:Handle(cmd, rest, sender)
end

function RC:Handle(cmd, text, sender)
  local data = {}
  if text and string.gsub(text, "%s", "") ~= "" then
    local v, err = RC.parse(text)
    if type(v) ~= "table" then
      if sepgp and sepgp.writeDebugLog then sepgp:writeDebugLog("RAIDCAL bad data " .. cmd .. ": " .. tostring(err)) end
      return
    end
    data = v
  end
  self:OnCommand(cmd, data, sender)
end

-- once: the Discord link and remembered roles of the RaidCalendar addon
-- (its saved data is there while it is installed)
function RC:ImportOld()
  local d = self:DB()
  if d.imported or type(RaidCalendarDB) ~= "table" then return end
  d.imported = time()
  local us = type(RaidCalendarDB.user_settings) == "table" and RaidCalendarDB.user_settings or {}
  if not d.discordId and type(us.discord_id) == "string" and us.discord_id ~= "" then d.discordId = us.discord_id end
  if d.useCharName == nil and us.use_character_name ~= nil then d.useCharName = us.use_character_name and true or false end
  for k, v in pairs(us) do
    local _, _, tid, what = string.find(tostring(k), "^(.+)_(%a+Name)$")
    if tid and (what == "className" or what == "specName") and type(v) == "string" then
      d.roles[tid] = d.roles[tid] or {}
      if d.roles[tid][what] == nil then d.roles[tid][what] = v end
    end
  end
  return true
end

-- events
local f = CreateFrame("Frame")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    RC:OnAddon(arg1, arg2, arg3, arg4)
  elseif event == "PLAYER_ENTERING_WORLD" and not RC.started then
    RC.started = true
    RC:ImportOld()
    -- who the bot is; the raid list once it's known
    if IsInGuild and IsInGuild() then
      RC:AskBot()
      if RC:DB().bot then RC:RequestEvents() end
    end
  end
end)
RC.frame = f

-- GLOBALS: sepgp, sepgp_raidcal, sepgp_calendar, sepgp_ui, RaidCalendarDB
