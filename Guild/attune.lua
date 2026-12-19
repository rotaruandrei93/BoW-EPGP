-- attune.lua
-- Raid attunements: which raids each guild member can enter. Each player's
-- BoW-EPGP finds their own (the item in their bags, bank or gear; the quest
-- turned in, or in the server's / pfQuest's / Questie's list of done
-- quests; being inside the raid or saved to it) and tells the guild.
-- Ported from Attunely by rotaruandrei93 (MIT). It speaks Attunely's own
-- messages (prefix "ATTUNE"), so players with either addon see each other:
--   S~ony:1,mc:0,...   my attunements          Q   everyone, send yours
--   R~<name>           <name>, send yours      O~<name>~<key>:<0/1>  an officer sets one
-- WoW 1.12 / Lua 5.0 compatible.

local AT = {}
sepgp_attune = AT
AT.PREFIX = "ATTUNE"

AT.RAIDS = {
  { key = "ony", label = "Onyxia", short = "Ony", item = "Drakefire Amulet", zone = "Onyxia's Lair" },
  { key = "mc", label = "Molten Core", short = "MC", quest = "Attunement to the Core", qid = 7848, zone = "Molten Core" },
  { key = "bwl", label = "Blackwing Lair", short = "BWL", quest = "Blackhand's Command", qid = 7761, zone = "Blackwing Lair" },
  { key = "es", label = "Emerald Sanctum", short = "ES", item = "Gemstone of Ysera", zone = "Emerald Sanctum" },
  { key = "nax", label = "Naxxramas", short = "Naxx", quest = "The Dread Citadel - Naxxramas", qid = 9121, zone = "Naxxramas" },
  { key = "kut", label = "Upper Karazhan Tower Key", short = "Kara key", item = "Upper Karazhan Tower Key" },
  { key = "ksm", label = "Karazhan Scepter", short = "Scepter", item = "Scepter of Medivh" },
}

local function me() return UnitName("player") end
local function say(msg) if sepgp and sepgp.defaultPrint then sepgp:defaultPrint(msg) end end
local function admin() return sepgp and sepgp._isAdmin and sepgp._isAdmin() and true or false end

function AT:Raid(key)
  for _, r in ipairs(self.RAIDS) do if r.key == key then return r end end
end

function AT:DB()
  if type(sepgp_attune_db) ~= "table" then sepgp_attune_db = {} end
  local d = sepgp_attune_db
  d.chars = d.chars or {}   -- this account's characters: [name] = { key = true }
  d.cache = d.cache or {}   -- others: [name] = { t = time, d = { key = true/false } }
  return d
end

function AT:Mine()
  local d = self:DB()
  local n = me()
  d.chars[n] = d.chars[n] or {}
  return d.chars[n]
end

---------------------------------------------------------------------------
-- Finding my own
---------------------------------------------------------------------------
local function linkHas(link, item) return link and string.find(link, "[" .. item .. "]", 1, true) end

function AT:ScanBags(bags)
  local mine = self:Mine()
  for _, r in ipairs(self.RAIDS) do
    if r.item and not mine[r.key] then
      for _, b in ipairs(bags) do
        local size = GetContainerNumSlots(b) or 0
        if b == -2 then size = math.max(size, (GetKeyRingSize and GetKeyRingSize()) or 0, 32) end
        for s = 1, size do
          if linkHas(GetContainerItemLink(b, s), r.item) then mine[r.key] = true end
        end
      end
      for slot = 0, 19 do
        if linkHas(GetInventoryItemLink("player", slot), r.item) then mine[r.key] = true end
      end
    end
  end
end

-- a quest turned in before: the server's list, pfQuest's or Questie's
function AT.QuestDone(id)
  if type(GetQuestsCompleted) == "function" then
    local ok, t = pcall(GetQuestsCompleted)
    if ok and type(t) == "table" and t[id] then return "server" end
  end
  local h = getglobal("pfQuest_history")
  if type(h) == "table" and h[id] then return "pfQuest" end
  local q = getglobal("Questie")
  if type(q) == "table" and type(q.db) == "table" and type(q.db.char) == "table"
    and type(q.db.char.complete) == "table" and q.db.char.complete[id] then return "Questie" end
  local qc = getglobal("QuestieCompletedQuests")
  if type(qc) == "table" and qc[id] then return "Questie" end
end

-- quest ids for a title, from pfQuest's list (Turtle has its own ids)
local idCache = {}
function AT.QuestIds(title)
  if idCache[title] then return idCache[title] end
  local ids = {}
  local db = getglobal("pfDB")
  if type(db) == "table" and type(db.quests) == "table" then
    for _, sub in pairs(db.quests) do
      if type(sub) == "table" then
        for id, v in pairs(sub) do
          if type(id) == "number" and type(v) == "table" and v.T == title then ids[id] = true end
        end
      end
    end
  end
  idCache[title] = ids
  return ids
end

function AT:ScanQuests()
  local mine = self:Mine()
  if type(QueryQuestsCompleted) == "function" then pcall(QueryQuestsCompleted) end
  for _, r in ipairs(self.RAIDS) do
    if r.quest and not mine[r.key] then
      local src = r.qid and AT.QuestDone(r.qid)
      if not src then for id in pairs(AT.QuestIds(r.quest)) do src = src or AT.QuestDone(id) end end
      if src then mine[r.key] = true say(r.label .. " attunement found (" .. src .. ").") end
    end
  end
end

-- inside the raid, or saved to it: attuned
function AT:ScanPlaces()
  local mine = self:Mine()
  local zone = GetRealZoneText and GetRealZoneText()
  local saved = {}
  if GetNumSavedInstances then
    for i = 1, GetNumSavedInstances() do
      local name = GetSavedInstanceInfo(i)
      if name then saved[name] = true end
    end
  end
  for _, r in ipairs(self.RAIDS) do
    if r.zone and not mine[r.key] and (zone == r.zone or saved[r.zone]) then mine[r.key] = true end
  end
end

function AT:ScanKills()
  local k = self:FromKills()[me()]
  if not k then return end
  local mine = self:Mine()
  for key in pairs(k.d) do mine[key] = true end
end

function AT:ScanAll()
  self:ScanBags({ -2, 0, 1, 2, 3, 4 })
  self:ScanKills()
  self:ScanQuests()
  self:ScanPlaces()
end

-- a quest just turned in
function AT:QuestTurnedIn(title)
  local mine = self:Mine()
  for _, r in ipairs(self.RAIDS) do
    if r.quest and title == r.quest and not mine[r.key] then
      mine[r.key] = true
      say(r.label .. " attunement recorded.")
      self.sendAt = GetTime() + 2
      self.frame:Show()
    end
  end
end

---------------------------------------------------------------------------
-- Telling the guild
---------------------------------------------------------------------------
function AT:Status()
  local mine, parts = self:Mine(), {}
  for _, r in ipairs(self.RAIDS) do table.insert(parts, r.key .. ":" .. (mine[r.key] and 1 or 0)) end
  return table.concat(parts, ",")
end

function AT.parse(s)
  local d = {}
  for k, v in string.gfind(s or "", "(%w+):(%d)") do d[k] = (v == "1") end
  return d
end

function AT:Send(msg)
  if IsInGuild and IsInGuild() then SendAddonMessage(self.PREFIX, msg, "GUILD") end
end

function AT:Broadcast(force)
  local s = self:Status()
  if force or s ~= self.lastSent then
    self.lastSent = s
    self:Send("S~" .. s)
  end
end

function AT:RequestAll()
  if self.lastAsk and GetTime() - self.lastAsk < 15 then return nil, "Asked a moment ago." end
  self.lastAsk = GetTime()
  self:Send("Q")
  return true
end

-- an officer marks a raid done (or not) for a player; their addon checks
-- that it came from an officer
function AT:Set(name, key, on)
  local r = self:Raid(key)
  if not r then return nil, "No such raid." end
  if name == me() then
    self:Mine()[key] = on and true or nil
    self:Broadcast(true)
    self:Changed()
    return true
  end
  if not admin() then return nil, "Only officers set another player's attunements." end
  self:Send("O~" .. name .. "~" .. key .. ":" .. (on and 1 or 0))
  return true
end

-- who was inside a raid, by the boss log's kills (who was in the raid
-- group at each kill; every client keeps its own): [name] = { d = { key = true }, t }
function AT:FromKills()
  local bl = sepgp_bossLog and sepgp_bossLog.store and sepgp_bossLog:store() or {}
  local n = table.getn(bl)
  if self.kills and self.killsN == n and self.killsLast == bl[n] then return self.kills end
  local zoneOf, keyOf, out = {}, {}, {}
  for boss, e in pairs(SEPGP_BOSS_AWARDS or {}) do
    if e.zone then zoneOf[boss] = e.zone if e.encounter then zoneOf[e.encounter] = e.zone end end
  end
  for _, r in ipairs(self.RAIDS) do if r.zone then keyOf[r.zone] = r.key end end
  for _, k in ipairs(bl) do
    local key = k.kind == "kill" and keyOf[zoneOf[k.boss or ""] or ""]
    if key then
      for _, who in ipairs(k.raid or {}) do
        local o = out[who] or { d = {}, t = 0 }
        o.d[key] = true
        if (k.t or 0) > o.t then o.t = k.t end
        out[who] = o
      end
    end
  end
  self.kills, self.killsN, self.killsLast = out, n, bl[n]
  return out
end

-- a player's attunements: d = { key = true/false, unknown: nil } or nil,
-- age (nil for me), and "kills" when only the boss log knows of them
function AT:Of(name)
  if name == me() then
    local d = {}
    for _, r in ipairs(self.RAIDS) do d[r.key] = self:Mine()[r.key] and true or false end
    return d
  end
  local c = self:DB().cache[name]
  local k = self:FromKills()[name]
  if c and k then
    local d = {}
    for key, v in pairs(c.d) do d[key] = v end
    for key in pairs(k.d) do d[key] = true end
    return d, c.t
  end
  if c then return c.d, c.t end
  if k then return k.d, k.t, "kills" end
end

-- who is missing a raid, among `names`
function AT:Missing(key, names)
  local out, unknown = {}, {}
  for _, n in ipairs(names) do
    local d = self:Of(n)
    if not d or d[key] == nil then table.insert(unknown, n) elseif not d[key] then table.insert(out, n) end
  end
  return out, unknown
end

-- "Not attuned to Molten Core: A, B" in raid / party / guild chat
function AT:PostMissing(key, names)
  local r = self:Raid(key)
  local miss = self:Missing(key, names)
  local text = table.getn(miss) == 0 and ("Everyone listed is attuned to " .. r.label .. ".")
    or ("Not attuned to " .. r.label .. ": " .. table.concat(miss, ", "))
  if string.len(text) > 250 then text = string.sub(text, 1, 246) .. "..." end
  local ch = (GetNumRaidMembers() > 0 and "RAID") or (GetNumPartyMembers and GetNumPartyMembers() > 0 and "PARTY") or "GUILD"
  SendChatMessage(text, ch)
  return text, ch
end

function AT:Changed()
  if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("gbank") then sepgp_ui:RefreshSoon() end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
function AT:OnMessage(msg, sender, channel)
  local kind, body = string.sub(msg, 1, 1), string.sub(msg, 3)
  if kind == "S" then
    self:DB().cache[sender] = { t = time(), d = AT.parse(body) }
    self:Changed()
  elseif kind == "Q" then
    self.sendAt = GetTime() + 2 + math.random(0, 100) / 10
    self.frame:Show()
  elseif kind == "R" then
    if string.lower(body) == string.lower(me()) then
      self.sendAt = GetTime() + 0.5
      self.frame:Show()
    end
  elseif kind == "O" then
    local _, _, who, key, v = string.find(body, "^([^~]+)~(%w+):(%d)$")
    if who and string.lower(who) == string.lower(me()) and self:Raid(key) then
      if sepgp and sepgp.isOfficerSender and sepgp:isOfficerSender(sender) then
        self:Mine()[key] = (v == "1") or nil
        say(sender .. " set " .. self:Raid(key).label .. " to " .. (v == "1" and "attuned" or "not attuned") .. " for you.")
        self:Broadcast(true)
        self:Changed()
      else
        say("Ignored an attunement change from " .. sender .. " (not an officer).")
      end
    end
  end
end

---------------------------------------------------------------------------
-- Once: what Attunely had saved
---------------------------------------------------------------------------
function AT:ImportOld()
  local d = self:DB()
  if d.imported or type(AttuneDB) ~= "table" then return 0 end
  d.imported = time()
  local n = 0
  for name, keys in pairs(type(AttuneDB.chars) == "table" and AttuneDB.chars or {}) do
    if type(keys) == "table" then
      d.chars[name] = d.chars[name] or {}
      for k, v in pairs(keys) do if v and self:Raid(k) then d.chars[name][k] = true n = n + 1 end end
    end
  end
  for name, c in pairs(type(AttuneDB.cache) == "table" and AttuneDB.cache or {}) do
    if type(c) == "table" and type(c.d) == "table" and not d.cache[name] then
      d.cache[name] = { t = tonumber(c.t) or 0, d = c.d }
      n = n + 1
    end
  end
  return n
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
f:Hide()
AT.frame = f
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
f:RegisterEvent("UPDATE_INSTANCE_INFO")
f:RegisterEvent("BAG_UPDATE")
f:RegisterEvent("BANKFRAME_OPENED")
f:SetScript("OnEvent", function()
  if event == "CHAT_MSG_ADDON" then
    if arg1 == AT.PREFIX and arg4 ~= me() then AT:OnMessage(arg2 or "", arg4, arg3) end
  elseif event == "BANKFRAME_OPENED" then
    AT:ScanBags({ -1, 5, 6, 7, 8, 9, 10 })
    AT.sendAt = GetTime() + 1
    f:Show()
  elseif event == "PLAYER_ENTERING_WORLD" then
    if not AT.started then
      AT.started = true
      AT:ImportOld()
      -- the raids I'm saved to (they come back with UPDATE_INSTANCE_INFO)
      if RequestRaidInfo then RequestRaidInfo() end
      AT.loginAt = GetTime() + 15
    else
      AT.sendAt = GetTime() + 2
    end
    f:Show()
  else
    if not AT.scanAt then AT.scanAt = GetTime() + 2 end
    f:Show()
  end
end)
f:SetScript("OnUpdate", function()
  local now = GetTime()
  if AT.loginAt and now >= AT.loginAt then
    AT.loginAt = nil
    AT:ScanAll()
    AT:Broadcast(true)
    AT:Send("Q")
  end
  if AT.scanAt and now >= AT.scanAt then
    AT.scanAt = nil
    AT:ScanAll()
    AT:Broadcast(false)
  end
  if AT.sendAt and now >= AT.sendAt then
    AT.sendAt = nil
    AT:ScanAll()
    AT:Broadcast(true)
  end
  if not (AT.loginAt or AT.scanAt or AT.sendAt) then f:Hide() end
end)

-- a quest turned in (the title is gone once the reward is taken)
local origReward = GetQuestReward
if origReward then
  GetQuestReward = function(choice)
    local title = GetTitleText and GetTitleText()
    origReward(choice)
    if title then pcall(AT.QuestTurnedIn, AT, title) end
  end
end

-- GLOBALS: sepgp_bossLog, SEPGP_BOSS_AWARDS, RequestRaidInfo
-- GLOBALS: sepgp, sepgp_attune, sepgp_attune_db, sepgp_ui, AttuneDB, GetQuestReward, GetTitleText
