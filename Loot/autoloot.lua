-- autoloot.lua
-- Soft-reserve raids (ZG, AQ20, Lower Kara), in place of RollFor's:
--   * auto-loot: when the master looter opens a corpse, items below the loot
--     threshold (greys, whites, and greens at the usual threshold) that are
--     not bind-on-pickup or quest items, and items on the zone's auto-loot
--     list, go straight to the master looter. Soft- or hard-reserved items
--     never do. Hold Shift while opening to skip it.
--     /rfal add <item> | /rfal remove <item> | /rfal  (list) - per zone
--   * master loot before the boss: once the raid leader points at or targets
--     a living boss, or anyone in the raid targets one, and the loot method
--     isn't master loot, it is set to master loot (the leader is the looter).
--   * group loot after the boss: once every slot of a boss corpse is looted,
--     the loot method goes back to group loot.
--   The server refuses to change the loot method in combat: a change due in
--   a fight is made as soon as the fight is over.
-- Each can be turned off on the Soft-res tab. Only in soft-reserve mode.
-- WoW 1.12 / Lua 5.0 compatible.

local A = {}
sepgp_autolootMod = A

local SR = sepgp_softresMod
local function say(msg) sepgp:defaultPrint(msg) end
local function me() return sepgp._playerName or UnitName("player") end

-- bosses of the soft-reserve raids (RollFor's list)
A.BOSSES = {}
for _, n in ipairs({
  -- Zul'Gurub
  "High Priestess Jeklik", "High Priest Venoxis", "Witherbark Speaker", "High Priestess Mar'li",
  "Vilebranch Speaker", "Bloodlord Mandokir", "Ohgan", "Gri'lek", "Hazza'rah", "Renataki", "Wushoolay",
  "Gahz'ranka", "High Priest Thekal", "Zealot Zath", "Zealot Lor'Khan", "High Priestess Arlokk",
  "Jin'do the Hexxer", "Hakkar",
  -- Ruins of Ahn'Qiraj
  "Kurinnaxx", "General Rajaxx", "Moam", "Buru the Gorger", "Ayamiss the Hunter", "Ossirian the Unscarred",
  -- Lower Karazhan (zone: Tower of Karazhan)
  "Master Blacksmith Rolfen", "Brood Queen Araxxna", "Grizikil", "Clawlord Howlfang", "Lord Blackwald II", "Moroes",
}) do A.BOSSES[n] = true end

function A:IsBoss(name) return name and self.BOSSES[name] or false end

-- options (per character; on unless turned off)
function A:AutoLootOn() return sepgp_autoloot ~= false end
function A:AutoMasterOn() return sepgp_auto_master ~= false end
function A:AutoGroupOn() return sepgp_auto_group ~= false end

---------------------------------------------------------------------------
-- The per-zone auto-loot list
---------------------------------------------------------------------------
local function zone() return (GetRealZoneText and GetRealZoneText()) or "" end

local function zoneList(z, create)
  if type(sepgp_autoloot_items) ~= "table" then sepgp_autoloot_items = {} end
  z = z or zone()
  if create and not sepgp_autoloot_items[z] then sepgp_autoloot_items[z] = {} end
  return sepgp_autoloot_items[z] or {}
end

function A:OnList(item, z)
  local id = SR.itemId(item)
  return id and zoneList(z)[id] or false
end

function A:Add(item, z)
  local id = SR.itemId(item)
  if not id then return nil end
  zoneList(z, true)[id] = true
  return true
end

function A:Remove(item, z)
  local id = SR.itemId(item)
  if not id then return nil end
  zoneList(z, true)[id] = nil
  return true
end

function A:Items(z)
  local out = {}
  for id in pairs(zoneList(z)) do table.insert(out, id) end
  table.sort(out)
  return out
end

-- /rfal [add|remove <item>]
function A:Command(msg)
  local _, _, verb, rest = string.find(msg or "", "^%s*(%a*)%s*(.*)$")
  verb = string.lower(verb or "")
  if verb == "add" or verb == "remove" then
    local id = SR.itemId(rest)
    if not id then say("Usage: /rfal " .. verb .. " <shift-click an item>") return end
    if verb == "add" then self:Add(id) else self:Remove(id) end
    say(string.format("%s %s the auto-loot list for %s.", rest, verb == "add" and "added to" or "removed from", zone()))
    return
  end
  local names = {}
  for _, id in ipairs(self:Items()) do
    table.insert(names, (sepgp_prices and sepgp_prices:Name(id)) or GetItemInfo("item:" .. id .. ":0:0:0") or ("item " .. id))
  end
  say(string.format("Auto-loot list for %s: %s", zone(), table.getn(names) > 0 and table.concat(names, ", ") or "empty"))
  say("/rfal add <item> | /rfal remove <item>. Auto-loot is " .. (self:AutoLootOn() and "on" or "off") .. " (Soft-res tab).")
end

---------------------------------------------------------------------------
-- Auto-loot
---------------------------------------------------------------------------
-- a hidden tooltip to read "Binds when picked up" / "Quest Item"
local tip
local function bindText(slot)
  if not tip then
    tip = CreateFrame("GameTooltip", "BoWEPGPScanTip", nil, "GameTooltipTemplate")
  end
  if not (tip.SetOwner and tip.SetLootItem) then return nil end
  tip:SetOwner(WorldFrame, "ANCHOR_NONE")
  tip:ClearLines()
  tip:SetLootItem(slot)
  local bop = (type(ITEM_BIND_ON_PICKUP) == "string" and ITEM_BIND_ON_PICKUP ~= "ITEM_BIND_ON_PICKUP") and ITEM_BIND_ON_PICKUP or "Binds when picked up"
  local quest = (type(ITEM_BIND_QUEST) == "string" and ITEM_BIND_QUEST ~= "ITEM_BIND_QUEST") and ITEM_BIND_QUEST or "Quest Item"
  for i = 2, math.min(tip:NumLines() or 0, 6) do
    local fs = getglobal("BoWEPGPScanTipTextLeft" .. i)
    local t = fs and fs.GetText and fs:GetText()
    if t == bop then return "BOP" end
    if t == quest then return "QUEST" end
  end
end
A.bindText = bindText

-- should the item in this loot slot go to the master looter by itself?
function A:Wants(slot)
  local link = GetLootSlotLink(slot)
  if not (link and LootSlotIsItem(slot)) then return false end
  if SR:IsHardReserved(link) or table.getn(SR:For(link)) > 0 then return false end
  if self:OnList(link) then return true end
  local _, _, _, quality = GetLootSlotInfo(slot)
  local threshold = (GetLootThreshold and GetLootThreshold()) or 2
  if (quality or 99) >= threshold then return false end
  return A.bindText(slot) == nil
end

local function myCandidate()
  local name = me()
  for i = 1, 40 do
    if GetMasterLootCandidate(i) == name then return i end
  end
end

-- returns the slots it gave out
function A:Run()
  local given = {}
  if not (self:AutoLootOn() and sepgp:IsSoftResMode() and sepgp:lootMaster()) then return given end
  if IsShiftKeyDown and IsShiftKeyDown() then return given end
  local cand = myCandidate()
  if not cand then return given end
  for slot = GetNumLootItems(), 1, -1 do
    if self:Wants(slot) then
      local link = GetLootSlotLink(slot)
      GiveMasterLoot(slot, cand)
      given[slot] = true
      if sepgp_autoloot_quiet ~= true then say("Auto-looted " .. link .. ".") end
    end
  end
  return given
end

---------------------------------------------------------------------------
-- Master loot on the boss, group loot after it
---------------------------------------------------------------------------
local function leading() return GetNumRaidMembers() > 0 and IsRaidLeader() end
local function fighting() return UnitAffectingCombat and UnitAffectingCombat("player") and true or false end
local function livingBoss(unit)
  local name = UnitName(unit)
  if A:IsBoss(name) and not UnitIsDead(unit) then return name end
end

-- master loot for the boss at `unit`, if it's time for it. once: only the
-- first time this boss is seen since the last fight (so a leader who puts
-- group loot back by hand keeps it)
function A:MasterFor(unit, once)
  if not (self:AutoMasterOn() and sepgp:IsSoftResMode() and leading()) then return end
  local name = livingBoss(unit)
  if not name then return end
  self.groupDue = nil
  if GetLootMethod() == "master" then return end
  self.seen = self.seen or {}
  if fighting() then
    -- (the server refuses it now: said once a fight)
    if not self.toldFight then
      self.toldFight = true
      say(string.format("%s: loot is still on %s, and the server doesn't allow changing it in combat.", name, tostring(GetLootMethod())))
    end
    return
  end
  if once and self.seen[name] then return end
  self.seen[name] = true
  SetLootMethod("master", me())
  say(string.format("Master loot on for %s.", name))
  return true
end

function A:OnTargetChanged() self:MasterFor("target") end

-- once a second, for the raid leader: a boss anyone in the raid targets
-- (whoever pulls does it first), and a change the last fight held up
function A:Watch()
  if not (leading() and sepgp:IsSoftResMode()) then self.groupDue = nil return end
  if fighting() then self.fought = true return end
  if self.fought then self.fought, self.seen, self.toldFight = nil, nil, nil end
  if self:AutoMasterOn() and GetLootMethod() ~= "master" then
    for i = 1, GetNumRaidMembers() do
      if self:MasterFor("raid" .. i .. "target", true) then return end
    end
  end
  if self.groupDue then self:GroupAfter(self.groupDue) end
end

-- group loot, the boss's corpse being empty; in combat (the next trash):
-- after it
function A:GroupAfter(name)
  self.groupDue = nil
  if not (self:AutoGroupOn() and sepgp:IsSoftResMode() and leading()) then return end
  if GetLootMethod() ~= "master" then return end
  if fighting() then self.groupDue = name return end
  SetLootMethod("group")
  say(string.format("%s looted: group loot on.", name))
end

-- counting what's left on a boss corpse
function A:OnLootOpened()
  self.corpse = nil
  local name = UnitName("target")
  if self:IsBoss(name) and UnitIsDead("target") then
    local left = 0
    for slot = 1, GetNumLootItems() do
      if GetLootSlotLink(slot) or (LootSlotIsCoin and LootSlotIsCoin(slot)) then left = left + 1 end
    end
    self.corpse = { name = name, left = left }
  end
end

function A:OnSlotCleared()
  local c = self.corpse
  if not c then return end
  c.left = c.left - 1
  if c.left > 0 then return end
  self.corpse = nil
  self:GroupAfter(c.name)
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_TARGET_CHANGED")
ev:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
ev:RegisterEvent("LOOT_SLOT_CLEARED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if event == "PLAYER_TARGET_CHANGED" then
    -- some clients send this with a number when the target is set for you
    if type(arg1) ~= "number" then A:OnTargetChanged() end
  elseif event == "UPDATE_MOUSEOVER_UNIT" then A:MasterFor("mouseover", true)
  elseif event == "LOOT_SLOT_CLEARED" then A:OnSlotCleared()
  elseif event == "LOOT_CLOSED" then A.corpse = nil
  elseif event == "PLAYER_LOGIN" then A:RegisterSlash()
  end
end)
local since = 0
ev:SetScript("OnUpdate", function()
  since = since + (arg1 or 0)
  if since < 1 then return end
  since = 0
  A:Watch()
end)
-- LOOT_OPENED is handled by rolls.lua, which runs auto-loot first

function A:RegisterSlash()
  if self.slashDone then return end
  self.slashDone = true
  if SlashCmdList["RFAL"] then return end
  SLASH_RFAL1 = "/rfal"
  SlashCmdList["RFAL"] = function(msg) A:Command(msg) end
end
if IsLoggedIn and IsLoggedIn() then A:RegisterSlash() end

-- GLOBALS: sepgp, sepgp_autolootMod, sepgp_softresMod, sepgp_prices, sepgp_autoloot, sepgp_auto_master
-- GLOBALS: sepgp_auto_group, sepgp_autoloot_items, sepgp_autoloot_quiet
