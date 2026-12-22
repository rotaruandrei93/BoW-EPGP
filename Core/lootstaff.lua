-- lootstaff.lua
-- Debug log, names, and who may handle loot: the banker, the disenchanters.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

----------------------------------------------
-- Utility Functions
----------------------------------------------

-- Extract displayable item name from an item link string.
-- Input:  "|cffa335ee|Hitem:21682:0:0:0|h[Bile-Covered Gauntlets]|h|r"
-- Output: "|cffa335ee[Bile-Covered Gauntlets]|r"
function sepgp:extractItemName(itemLink)
  if not itemLink or itemLink == "" then return nil end
  local _, _, color, name = string.find(itemLink, "(|c%x+).-(%[.+%])")
  if color and name then
    return color .. name .. "|r"
  end
  return itemLink
end

-- Persistent debug log. Writes to SEPGP_DEBUG_LOG SavedVariable.
-- Survives /reload and logout. Check WTF/Account/<acct>/SavedVariables/BoW-EPGP.lua
function sepgp:writeDebugLog(msg)
  if not SEPGP_DEBUG_LOG then SEPGP_DEBUG_LOG = {} end
  local timestamp = date("%Y-%m-%d %H:%M:%S")
  table.insert(SEPGP_DEBUG_LOG, timestamp .. " | " .. msg)
  -- Cap at 2000 entries to prevent SavedVariables bloat. Trimmed in one
  -- batch (every 200 writes) instead of shifting the whole table on every write.
  local n = table.getn(SEPGP_DEBUG_LOG)
  if n > 2200 then
    local drop = n - 2000
    for i = 1, 2000 do SEPGP_DEBUG_LOG[i] = SEPGP_DEBUG_LOG[i + drop] end
    for i = n, 2001, -1 do SEPGP_DEBUG_LOG[i] = nil end
  end
end

-- Who may change banker / disenchanter / no-bid settings: raid leader, raid
-- assistants (officers) or the master looter. Outside a group everyone may
-- (it only touches their own saved settings).
function sepgp:canManageLoot()
  if GetNumRaidMembers() > 0 then
    return (IsRaidLeader() or IsRaidOfficer() or self:lootMaster()) and true or false
  end
  if GetNumPartyMembers() > 0 then
    return ((IsPartyLeader and IsPartyLeader()) or self:lootMaster()) and true or false
  end
  return true
end

function sepgp:denyLootManage()
  self:defaultPrint("|cffff0000Only the raid leader, an assistant or the master looter can change the banker / disenchanter.|r")
end

-- DE Roster: tracks which raid members can disenchant.
-- Stored in sepgp_de_roster SavedVariable (per-character).
-- Usage: /bowepgp de add Fieldwalker
--        /bowepgp de remove Fieldwalker
--        /bowepgp de list
if not sepgp_de_roster then sepgp_de_roster = {} end

-- Strip WoW color codes from a string for clean chat messages
function sepgp:stripColors(str)
  if not str then return "" end
  str = string.gsub(str, "|c%x%x%x%x%x%x%x%x", "")
  str = string.gsub(str, "|r", "")
  str = string.gsub(str, "|H[^|]*|h", "")
  str = string.gsub(str, "|h", "")
  return str
end

-- Normalize player name: first letter uppercase, rest lowercase (WoW standard)
function sepgp:normalizeName(name)
  if not name or name == "" then return nil end
  name = string.gsub(name, "^%s+", "")
  name = string.gsub(name, "%s+$", "")
  if name == "" then return nil end
  return string.upper(string.sub(name, 1, 1)) .. string.lower(string.sub(name, 2))
end

function sepgp:deRosterAdd(name)
  if not self:canManageLoot() then self:denyLootManage() return false end
  name = self:normalizeName(name)
  if not name then
    self:defaultPrint("Usage: /deadd PlayerName")
    return
  end
  -- Only one disenchanter at a time: adding someone replaces whoever was set
  for k in pairs(sepgp_de_roster) do sepgp_de_roster[k] = nil end
  sepgp_de_roster[name] = true
  sepgp_de_primary = name
  self:defaultPrint(string.format("Added %s to DE roster.", name))
  self:writeDebugLog("DE_ROSTER_ADD | " .. name)
  return true
end

function sepgp:deRosterRemove(name)
  if not self:canManageLoot() then self:denyLootManage() return false end
  name = self:normalizeName(name)
  if not name then
    self:defaultPrint("Usage: /deremove PlayerName")
    return
  end
  -- Remove all case variants
  self:deRosterClean(name)
  self:defaultPrint(string.format("Removed %s from DE roster.", name))
  self:writeDebugLog("DE_ROSTER_REMOVE | " .. name)
  return true
end

-- Remove all case variants of a name from the roster
function sepgp:deRosterClean(normalized)
  local lower = string.lower(normalized)
  local toRemove = {}
  for existing, _ in pairs(sepgp_de_roster) do
    if string.lower(existing) == lower then
      table.insert(toRemove, existing)
    end
  end
  for _, key in ipairs(toRemove) do
    sepgp_de_roster[key] = nil
  end
end

function sepgp:deRosterList()
  local names = {}
  for name, _ in pairs(sepgp_de_roster) do
    table.insert(names, name)
  end
  if table.getn(names) == 0 then
    self:defaultPrint("DE roster is empty. Use /deadd PlayerName")
  else
    self:defaultPrint("DE roster: " .. table.concat(names, ", "))
  end
end

-- Who gets an item nobody bid on: the banker or a disenchanter.
-- /banker Name sets the banker, /deadd Name adds disenchanters, and
-- /nobid banker|de picks which one is tried first (default: de).
-- Falls back to the other one when the preferred one isn't set.
-- First-choice disenchanter: the one picked via "Set Disenchanter" when still
-- on the roster, otherwise the first name on the roster alphabetically.
-- is name in your raid or party now? (not in a group: yes, nothing to check)
function sepgp:InMyGroup(name)
  if not name then return false end
  local ln = string.lower(name)
  local nr = (GetNumRaidMembers and GetNumRaidMembers()) or 0
  if nr > 0 then
    for i = 1, nr do
      local n = GetRaidRosterInfo(i)
      if n and string.lower(n) == ln then return true end
    end
    return false
  end
  local np = (GetNumPartyMembers and GetNumPartyMembers()) or 0
  if np > 0 then
    if string.lower(UnitName("player") or "") == ln then return true end
    for i = 1, np do
      if string.lower(UnitName("party" .. i) or "") == ln then return true end
    end
    return false
  end
  return true
end

-- The banker and the disenchanter count only while they are in your group:
-- loot can't be given to someone who isn't there (a disenchanter set on an
-- earlier night stayed the D/E target). anywhere = true: the setting as saved.
-- Settings > Loot: "Award to Name" (one click gives it to the winner) in
-- place of Give to... (a menu). Either way the master looter clicks.
function sepgp:OneClickAward()
  return sepgp_anim and sepgp_anim.Pref and sepgp_anim:Pref("awardMode") == "award" or false
end

function sepgp:GetBanker(anywhere)
  local b = sepgp_banker
  if b == "" then b = nil end
  if b and not anywhere and not self:InMyGroup(b) then return nil end
  return b
end

function sepgp:GetDisenchanter(anywhere)
  local de = self:GetDisenchanterSaved()
  if de and not anywhere and not self:InMyGroup(de) then return nil end
  return de
end

function sepgp:GetDisenchanterSaved()
  local de = nil
  if sepgp_de_roster then
    local names = {}
    for name, v in pairs(sepgp_de_roster) do
      if v == true then table.insert(names, name) end
    end
    table.sort(names)
    de = names[1]
    if sepgp_de_primary and sepgp_de_roster[sepgp_de_primary] == true then de = sepgp_de_primary end
  end
  return de
end

function sepgp:GetNoBidRecipient()
  local de = self:GetDisenchanter()
  local bank = self:GetBanker()
  if sepgp_nobid_target == "banker" then
    if bank then return bank, "bank" end
    if de then return de, "DE" end
  else
    if de then return de, "DE" end
    if bank then return bank, "bank" end
  end
  return nil, nil
end

function sepgp:SetBanker(msg)
  msg = msg or ""
  local name = self:normalizeName(msg)
  if not name then
    if sepgp_banker and sepgp_banker ~= "" then
      self:defaultPrint("Banker: " .. sepgp_banker .. "  (/banker clear to remove)")
    else
      self:defaultPrint("No banker set. Usage: /banker PlayerName")
    end
    return
  end
  if not self:canManageLoot() then self:denyLootManage() return false end
  if string.lower(name) == "clear" then
    sepgp_banker = nil
    self:defaultPrint("Banker cleared.")
    return
  end
  sepgp_banker = name
  self:defaultPrint(string.format("Banker set to %s.", name))
  return true
end

function sepgp:SetNoBidTarget(msg)
  msg = string.lower(msg or "")
  if (string.find(msg, "bank") or string.find(msg, "de")) and not self:canManageLoot() then
    self:denyLootManage()
    return
  end
  if string.find(msg, "bank") then
    sepgp_nobid_target = "banker"
    self:defaultPrint("Unbid items now go to the banker first (disenchanter if no banker is set).")
  elseif string.find(msg, "de") then
    sepgp_nobid_target = "de"
    self:defaultPrint("Unbid items now go to the disenchanter first (banker if no disenchanter is set).")
  else
    self:defaultPrint("Usage: /nobid banker  or  /nobid de   (now: " .. (sepgp_nobid_target or "de") .. ")")
  end
end

function sepgp:isDisenchanter(name)
  if not name then return false end
  local normalized = self:normalizeName(name)
  return sepgp_de_roster[name] == true or (normalized and sepgp_de_roster[normalized] == true)
end
