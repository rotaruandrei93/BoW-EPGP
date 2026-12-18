-- worldcal.lua
-- What resets when, on Turtle WoW: raid resets (and which of your
-- characters are saved), the battleground of the day, where the Darkmoon
-- Faire is, Edge of Madness' boss, world boss kills (7-day lockout) and
-- world buff drops (Onyxia / Nefarian heads: 2 hours before the next).
-- The reset days per realm come from TurtleCalendar by sica42 (and
-- prodigeomix's fork: the Edge of Madness rotation on Eversong Wilds) and
-- contributors (MIT); the rest is written for BoW-EPGP.
--
-- Messages (prefix "BoWWC"):
--   K;<boss>;<time>     a world boss died (to the group, and the guild)
--   B;<O|N>;<A|H>;<time> a head went up in a capital (to the guild)
-- WoW 1.12 / Lua 5.0 compatible.

local WC = {}
sepgp_worldcal = WC
WC.PREFIX = "BoWWC"
local DAY = 86400
local WEEK = 7 * DAY

local function me() return UnitName("player") end

-- seconds since 1970 (UTC) of a UTC date, whatever the computer's zone
local MONTH_DAYS = { 0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334 }
local function leap(y) return (math.mod(y, 4) == 0 and math.mod(y, 100) ~= 0) or math.mod(y, 400) == 0 end
function WC.utc(y, mo, d, h)
  local p = y - 1
  local days = (y - 1970) * 365 + (math.floor(p / 4) - math.floor(p / 100) + math.floor(p / 400) - 477)
    + MONTH_DAYS[mo] + (d - 1)
  if mo > 2 and leap(y) then days = days + 1 end
  return days * DAY + (h or 0) * 3600
end
local U = WC.utc

-- each realm: { interval days, first reset }
local EU = {
  raid40 = { 7, U(2025, 9, 3, 3) }, ony = { 5, U(2025, 9, 1, 3) }, kara = { 5, U(2025, 9, 2, 3) },
  zg = { 3, U(2025, 8, 30, 3) }, tmh = { 7, U(2025, 8, 29, 3) },
}
local EU2 = {
  raid40 = { 7, U(2025, 9, 4, 3) }, ony = { 5, U(2025, 8, 31, 3) }, kara = { 5, U(2025, 8, 31, 3) },
  zg = { 3, U(2025, 8, 28, 3) }, tmh = { 7, U(2025, 8, 27, 3) },
}
WC.REALMS = {
  ["Eversong Wilds"] = { raid40 = { 7, U(2026, 8, 16, 4) }, ony = { 5, U(2026, 8, 20, 4) }, kara = { 5, U(2026, 8, 15, 4) },
    zg = { 3, U(2026, 8, 12, 4) }, tmh = { 7, U(2026, 8, 11, 4) } },
  ["Basin of Stars"] = EU2, ["Tel'Abim"] = EU2,
  ["Gehennas"] = EU, ["Nordanaar"] = EU, ["Ambershire"] = EU,
}
-- Edge of Madness: { days per boss, a turn's start, the order }.
-- Eversong Wilds (Capycraft): 12 days (four Zul'Gurub resets), from Friday
-- Oct 23 2026 04:00 UTC, Gri'lek > Wushoolay > Hazza'rah > Renataki: as
-- TurtleCalendar (prodigeomix's) had it from its kill logs (Oct 6
-- Hazza'rah, Oct 26 Gri'lek, Nov 4 Wushoolay), and Gri'lek on Dec 17.
-- Other realms: the canonical 14 days.
local EOM_CANON = { 14, U(2025, 3, 10, 23), { "Gri'lek", "Hazza'rah", "Renataki", "Wushoolay" } }
WC.EOM_REALMS = {
  ["Eversong Wilds"] = { 12, U(2026, 10, 23, 4), { "Gri'lek", "Wushoolay", "Hazza'rah", "Renataki" } },
}

-- the raids of each reset group (instance names as the game gives them)
WC.GROUPS = {
  { key = "raid40", label = "40-man raids", raids = { "Molten Core", "Blackwing Lair", "Ahn'Qiraj Temple", "Temple of Ahn'Qiraj",
    "Naxxramas", "Emerald Sanctum", "Tower of Karazhan" } },
  { key = "ony", label = "Onyxia's Lair", raids = { "Onyxia's Lair" } },
  { key = "kara", label = "Lower Karazhan Halls", raids = { "Lower Karazhan Halls" } },
  { key = "zg", label = "Zul'Gurub, Ruins of Ahn'Qiraj", raids = { "Zul'Gurub", "Ruins of Ahn'Qiraj" } },
  { key = "tmh", label = "Timbermaw Hold", raids = { "Timbermaw Hold" } },
}
WC.BGS = { "Alterac Valley", "Warsong Gulch", "Arathi Basin", "Blood Ring Arena", "Thorn Gorge" }
WC.EOM = { "Gri'lek", "Hazza'rah", "Renataki", "Wushoolay" } -- (the four; their order: WC:EomRule())
WC.BOSSES = {
  { key = "azuregos", name = "Azuregos", zone = "Azshara" },
  { key = "kazzak", name = "Lord Kazzak", zone = "Blasted Lands" },
  { key = "emeriss", name = "Emeriss", zone = "Dragons of Nightmare" },
  { key = "lethon", name = "Lethon", zone = "Dragons of Nightmare" },
  { key = "taerar", name = "Taerar", zone = "Dragons of Nightmare" },
  { key = "ysondre", name = "Ysondre", zone = "Dragons of Nightmare" },
  { key = "nerubian", name = "Nerubian Overseer", zone = "Eastern Plaguelands" },
  { key = "reaver", name = "Dark Reaver of Karazhan", zone = "Deadwind Pass" },
  { key = "ostarius", name = "Ostarius", zone = "Tanaris" },
  { key = "concavius", name = "Concavius", zone = "Desolace" },
  { key = "cowking", name = "Cow King", zone = "Turtle WoW" },
}
-- the yells in Stormwind / Orgrimmar when a head goes up
WC.YELLS = {
  { boss = "O", side = "A", text = "The dread lady, Onyxia, hangs from the arches!" },
  { boss = "N", side = "A", text = "Citizens of the Alliance, the Lord of Blackrock is slain!" },
  { boss = "O", side = "H", text = "The brood mother, Onyxia, has been slain!" },
  { boss = "N", side = "H", text = "NEFARIAN IS SLAIN! People of Orgrimmar" },
}
WC.HEAD = { O = "Onyxia's head", N = "Nefarian's head" }
WC.SIDE = { A = "Stormwind", H = "Orgrimmar" }
local BUFF_CD = 2 * 3600

function WC:DB()
  if type(sepgp_worldcal_db) ~= "table" then sepgp_worldcal_db = {} end
  local d = sepgp_worldcal_db
  d.saved = d.saved or {}   -- [char] = { [instance] = { id =, ends = } }
  d.bosses = d.bosses or {} -- [char] = { [key] = killed at }
  d.seen = d.seen or {}     -- [key] = last kill heard of
  d.heads = d.heads or {}   -- ["O-A"] = { t =, by = }
  return d
end

function WC:Realm()
  local r = (GetRealmName and GetRealmName()) or ""
  return self.REALMS[r] and r or "Eversong Wilds"
end

function WC:Now() return time() end

-- the next reset of a group (raid40 / ony / kara / zg / tmh)
function WC:NextReset(key, now)
  now = now or self:Now()
  local t = self.REALMS[self:Realm()][key]
  if not t then return nil end
  local every, first = t[1] * DAY, t[2]
  if now < first then return first end
  return first + (math.floor((now - first) / every) + 1) * every
end

-- days since 1970 (the day turns at midnight UTC, as on the server's clock)
local function dayNumber(now) return math.floor(now / DAY) end

-- the battleground of the day, tomorrow's, and when it changes
function WC:Battleground(now)
  now = now or self:Now()
  local n = dayNumber(now)
  return self.BGS[math.mod(n - 3, 5) + 1], self.BGS[math.mod(n - 2, 5) + 1], (n + 1) * DAY
end

-- where the Darkmoon Faire is: the place, when it moves (Sundays), and
-- whether it's packed up today (Wednesdays)
function WC:Faire(now)
  now = now or self:Now()
  local week = math.floor((dayNumber(now) - 3) / 7)
  local place = math.mod(week, 2) == 0 and "Thunder Bluff" or "Goldshire (Elwynn Forest)"
  local off = date("!*t", now).wday == 4
  return place, ((week + 1) * 7 + 3) * DAY, off
end

-- Edge of Madness: the boss these two weeks, when it changes, and how
-- it's known ("seen": one of the four seen in Zul'Gurub lately, by you or
-- a guildie; "set": an officer said which; nil: worked out from the
-- calendar alone, which the server's rotation can drift from)
function WC:EomRule() return self.EOM_REALMS[self:Realm()] or EOM_CANON end
local function cycleAt(t)
  local r = WC:EomRule()
  return math.floor((t - r[2]) / (r[1] * DAY))
end
local function wrap4(i) i = math.mod(i, 4) if i < 0 then i = i + 4 end return i end
function WC:EomIndex(name)
  for i, n in ipairs(self:EomRule()[3]) do if n == name then return i end end
end
function WC:EdgeOfMadness(now)
  now = now or self:Now()
  local rule = self:EomRule()
  local order, every, first = rule[3], rule[1] * DAY, rule[2]
  local cycle = cycleAt(now)
  local i, how = wrap4(cycle), nil
  -- (what was seen or set moves the rotation along; it stays moved)
  local e = self:DB().eom
  if type(e) == "table" and e.i and e.t and e.t <= now + 600 then
    i = wrap4(cycle + (e.i - 1) - wrap4(cycleAt(e.t)))
    if cycleAt(e.t) == cycle then how = e.how or "seen" end
  end
  return order[i + 1], first + (cycle + 1) * every, how, every
end
-- one of the four seen (or set), at t: the newest counts; shared with the guild
function WC:SawEom(name, t, how, quiet)
  local i = self:EomIndex(name)
  if not i then return end
  t = tonumber(t) or self:Now()
  local d = self:DB()
  local e = d.eom
  if type(e) == "table" and e.t and e.t >= t and not (how == "set" and e.i ~= i) then return end
  if type(e) == "table" and e.i == i and e.t and t - e.t < 3600 and e.how == how then return end
  d.eom = { i = i, t = t, how = how or "seen" }
  if not quiet and IsInGuild and IsInGuild() then
    SendAddonMessage(self.PREFIX, "E;" .. i .. ";" .. t .. ";" .. (how == "set" and "s" or "e"), "GUILD")
  end
  self:Changed()
  return true
end

---------------------------------------------------------------------------
-- My characters' lockouts
---------------------------------------------------------------------------
function WC:ReadSaved()
  if not GetNumSavedInstances then return end
  local list = {}
  local now = self:Now()
  for i = 1, GetNumSavedInstances() do
    local name, id, reset = GetSavedInstanceInfo(i)
    if name and reset then list[name] = { id = id, ends = now + reset } end
  end
  self:DB().saved[me()] = list
  self:Changed()
end

-- characters of mine saved to a group's raids: { "Name: MC, BWL" }
function WC:SavedFor(group, now)
  now = now or self:Now()
  local out = {}
  local names = {}
  for name in pairs(self:DB().saved) do table.insert(names, name) end
  table.sort(names)
  for _, name in ipairs(names) do
    local raids = {}
    for _, r in ipairs(group.raids) do
      local s = self:DB().saved[name][r]
      if s and s.ends > now then table.insert(raids, r) end
    end
    if table.getn(raids) > 0 then
      table.insert(out, (name == me() and "you" or name) .. (table.getn(group.raids) > 1 and (" (" .. table.concat(raids, ", ") .. ")") or ""))
    end
  end
  return out
end

---------------------------------------------------------------------------
-- World bosses
---------------------------------------------------------------------------
function WC:Boss(key)
  for _, b in ipairs(self.BOSSES) do if b.key == key then return b end end
end

function WC:BossByName(name)
  for _, b in ipairs(self.BOSSES) do if b.name == name then return b end end
end

-- a world boss died near me (or my group says so)
function WC:Killed(key, t, quiet)
  local d = self:DB()
  t = tonumber(t) or self:Now()
  d.bosses[me()] = d.bosses[me()] or {}
  if (d.bosses[me()][key] or 0) >= t - 300 then return end
  d.bosses[me()][key] = t
  d.seen[key] = math.max(d.seen[key] or 0, t)
  if not quiet then
    local ch = (GetNumRaidMembers() > 0 and "RAID") or ((GetNumPartyMembers and GetNumPartyMembers() > 0) and "PARTY")
    if ch then SendAddonMessage(self.PREFIX, "K;" .. key .. ";" .. t, ch) end
    if IsInGuild and IsInGuild() then SendAddonMessage(self.PREFIX, "K;" .. key .. ";" .. t, "GUILD") end
  end
  self:Changed()
end

-- my lockout on a boss: when it ends, or nil
function WC:BossLock(key, who, now)
  now = now or self:Now()
  local t = self:DB().bosses[who or me()] and self:DB().bosses[who or me()][key]
  if t and t + WEEK > now then return t + WEEK end
end

---------------------------------------------------------------------------
-- World buffs
---------------------------------------------------------------------------
function WC:Head(boss, side, t, by)
  local k = boss .. "-" .. side
  local h = self:DB().heads[k]
  t = tonumber(t) or self:Now()
  if h and math.abs(h.t - t) < 600 then return end
  self:DB().heads[k] = { t = t, by = by or me() }
  self:Changed()
  return true
end

-- heads up lately: { {text, ready} } ready = when the next can go up
function WC:Heads(now)
  now = now or self:Now()
  local out = {}
  for k, h in pairs(self:DB().heads) do
    local _, _, boss, side = string.find(k, "^(%a)%-(%a)$")
    if h.t + BUFF_CD > now - 3600 then
      table.insert(out, { boss = boss, side = side, t = h.t, ready = h.t + BUFF_CD, by = h.by })
    end
  end
  table.sort(out, function(a, b) return a.t > b.t end)
  return out
end

function WC:Changed()
  if sepgp_ui and sepgp_ui.IsShown and sepgp_ui:IsShown("calendar") then sepgp_ui:RefreshSoon() end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local f = CreateFrame("Frame")
WC.frame = f
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("UPDATE_INSTANCE_INFO")
f:RegisterEvent("CHAT_MSG_COMBAT_HOSTILE_DEATH")
f:RegisterEvent("CHAT_MSG_MONSTER_YELL")
f:RegisterEvent("CHAT_MSG_ADDON")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
f:SetScript("OnEvent", function()
  if event == "UPDATE_INSTANCE_INFO" then
    WC:ReadSaved()
  elseif event == "PLAYER_ENTERING_WORLD" then
    if RequestRaidInfo then RequestRaidInfo() end
  elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
    -- "Azuregos dies." (not "Shade of Taerar dies.": the name must be whole)
    local _, _, who = string.find(arg1 or "", "^(.+) dies%.$")
    local b = who and WC:BossByName(who)
    if b then WC:Killed(b.key) end
    if who and WC:EomIndex(who) then WC:SawEom(who) end
  elseif event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
    -- one of Edge of Madness' four, in Zul'Gurub: that's the boss now
    local unit = event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover"
    local name = UnitExists and UnitExists(unit) and UnitName(unit)
    if name and WC:EomIndex(name) and not (UnitPlayerControlled and UnitPlayerControlled(unit))
      and (GetRealZoneText and GetRealZoneText()) == "Zul'Gurub" then
      WC:SawEom(name)
    end
  elseif event == "CHAT_MSG_MONSTER_YELL" then
    for _, y in ipairs(WC.YELLS) do
      if string.find(arg1 or "", y.text, 1, true) then
        if WC:Head(y.boss, y.side) and IsInGuild and IsInGuild() then
          SendAddonMessage(WC.PREFIX, "B;" .. y.boss .. ";" .. y.side .. ";" .. WC:Now(), "GUILD")
        end
      end
    end
  elseif event == "CHAT_MSG_ADDON" and arg1 == WC.PREFIX and arg4 ~= me() then
    local _, _, key, t = string.find(arg2 or "", "^K;(%a+);(%d+)$")
    if key and WC:Boss(key) then
      t = tonumber(t)
      if t > WC:Now() + 600 or t < WC:Now() - WEEK then return end
      local d = WC:DB()
      d.seen[key] = math.max(d.seen[key] or 0, t)
      -- my group killed it: I'm saved too (died and ran back, say)
      if arg3 == "RAID" or arg3 == "PARTY" then
        if math.abs(WC:Now() - t) < 120 then WC:Killed(key, t, true) end
      end
      WC:Changed()
      return
    end
    local _, _, ei, et, eh = string.find(arg2 or "", "^E;([1-4]);(%d+);([se])$")
    if ei and arg3 == "GUILD" then
      et = tonumber(et)
      if et <= WC:Now() + 600 and et > WC:Now() - 28 * DAY then
        WC:SawEom(WC:EomRule()[3][tonumber(ei)], et, eh == "s" and "set" or "seen", true)
      end
      return
    end
    local _, _, boss, side, t2 = string.find(arg2 or "", "^B;([ON]);([AH]);(%d+)$")
    if boss and tonumber(t2) <= WC:Now() + 600 and tonumber(t2) > WC:Now() - BUFF_CD then
      WC:Head(boss, side, tonumber(t2), arg4)
    end
  end
end)

-- GLOBALS: sepgp, sepgp_worldcal, sepgp_worldcal_db, sepgp_ui
