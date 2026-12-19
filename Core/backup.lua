-- backup.lua
-- Safety net for guild-wide EPGP changes.
--
-- * A copy of everyone's {EP:GP} is saved (account-wide saved variable
--   sepgp_backups, last MAX_BACKUPS kept) before every decay, reset and
--   restore, and on demand with /bowepgp backup.
-- * /bowepgp backups lists them, /bowepgp restore <n> puts one back
--   (officers only, after a confirmation).
-- * Decay asks for confirmation first and says when decay last ran
--   (sepgp_last_decay, also learned from other officers' decay messages).

local MAX_BACKUPS = 5
local RECENT_DECAY = 3 * 24 * 3600   -- warn when decay ran less than this ago

local function guildName()
  return (GetGuildInfo("player")) or "?"
end

local function ago(t)
  local d = time() - (t or 0)
  if d < 3600 then return string.format("%d min ago", math.floor(d / 60)) end
  if d < 172800 then return string.format("%d h ago", math.floor(d / 3600)) end
  return string.format("%d days ago", math.floor(d / 86400))
end

---------------------------------------------------------------------------
-- Backups
---------------------------------------------------------------------------
-- Saves everyone's EP/GP; returns the backup and how many members it holds.
function sepgp:backupNotes(reason)
  sepgp_backups = sepgp_backups or {}
  local notes, n = {}, 0
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    if name then
      local ep, gp = self:parseEPGP(self:currentOfficerNote(i))
      if ep and gp then
        notes[name] = { ep, gp }
        n = n + 1
      end
    end
  end
  local b = { t = time(), date = date("%Y-%m-%d %H:%M"), by = UnitName("player"),
              reason = reason or "manual", guild = guildName(), count = n, notes = notes }
  table.insert(sepgp_backups, b)
  while table.getn(sepgp_backups) > MAX_BACKUPS do table.remove(sepgp_backups, 1) end
  return b, n
end

-- Backups of this guild, newest first: { {index=, backup=}, ... }
function sepgp:listBackups()
  local list = {}
  local g = guildName()
  for i = table.getn(sepgp_backups or {}), 1, -1 do
    local b = sepgp_backups[i]
    if b.guild == g then table.insert(list, { index = i, backup = b }) end
  end
  return list
end

function sepgp:printBackups()
  local list = self:listBackups()
  if table.getn(list) == 0 then
    self:defaultPrint("No EPGP backups yet. One is made before every decay/reset, or with /bowepgp backup.")
    return
  end
  self:defaultPrint("EPGP backups (newest first) - /bowepgp restore <number>:")
  for n, e in ipairs(list) do
    local b = e.backup
    self:defaultPrint(string.format("  %d. %s  %s  by %s  (%d members)", n, b.date, b.reason, b.by or "?", b.count or 0))
  end
end

-- Writes the backup's EP/GP back. Members not in the backup are left alone.
-- Returns how many notes changed.
function sepgp:restoreBackup(b)
  if not (self._isAdmin() and b) then return 0 end
  self:backupNotes("before restore")
  local changed = 0
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local saved = name and b.notes[name]
    if saved then
      local note = self:currentOfficerNote(i)
      local ep, gp = self:parseEPGP(note)
      if ep ~= saved[1] or gp ~= saved[2] then
        self:update_epgp_v3(saved[1], saved[2], i, name, note)
        changed = changed + 1
      end
    end
  end
  local msg = string.format("[EPGP-AUDIT] %s restored the EPGP backup from %s (%s): %d notes changed",
    UnitName("player"), b.date, b.reason, changed)
  self:adminSay(msg)
  self:addToLog(msg)
  if self.historyNote then self:historyNote(string.format("Restored backup from %s (%d notes)", b.date, changed)) end
  self:refreshPRTablets()
  return changed
end

---------------------------------------------------------------------------
-- Backup as text: copy it into Discord, paste it back on any character.
-- BOWEPGP1#<guild>#<YYYY-MM-DD HH:MM>#Name:EP:GP,Name:EP:GP,...#<check>
-- ("#", not "|": a "|" in an edit box can be read as a colour or link code)
---------------------------------------------------------------------------
local function checksum(s)
  local a, b = 1, 0
  for i = 1, string.len(s) do
    a = math.mod(a + string.byte(s, i), 65521)
    b = math.mod(b + a, 65521)
  end
  return string.format("%04x%04x", math.mod(b, 65536), math.mod(a, 65536))
end
sepgp._backupChecksum = checksum

function sepgp:exportBackupText()
  local parts = {}
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local ep, gp = self:parseEPGP(name and self:currentOfficerNote(i) or "")
    if name and ep and gp then table.insert(parts, string.format("%s:%d:%d", name, ep, gp)) end
  end
  table.sort(parts)
  local body = string.format("BOWEPGP1#%s#%s#%s", guildName(), date("%Y-%m-%d %H:%M"), table.concat(parts, ","))
  return body .. "#" .. checksum(body), table.getn(parts)
end

-- reads the text back into a backup (not applied: Restore does that).
-- Returns the backup, or nil and why.
function sepgp:readBackupText(text)
  text = string.gsub(text or "", "[\r\n]", "")
  text = string.gsub(text, "%s+$", "")
  local _, _, body, check = string.find(text, "(BOWEPGP1#.*)#(%x+)$")
  if not body then return nil, "That isn't a BoW-EPGP backup text. Copy all of it, from BOWEPGP1 to the end." end
  if checksum(body) ~= check then return nil, "The backup text is incomplete or was changed. Copy it again." end
  local _, _, guild, when, list = string.find(body, "^BOWEPGP1#([^#]*)#([^#]*)#(.*)$")
  if guild ~= guildName() then return nil, "That backup is from another guild (" .. tostring(guild) .. ")." end
  local notes, n = {}, 0
  for name, ep, gp in string.gfind(list or "", "([^:,]+):(%d+):(%d+)") do
    notes[name] = { tonumber(ep), tonumber(gp) }
    n = n + 1
  end
  if n == 0 then return nil, "That backup holds nobody." end
  return { t = time(), date = string.sub(when, 1, 16), by = UnitName("player"), reason = "pasted text",
    guild = guild, count = n, notes = notes }
end

-- how many members a backup would change
function sepgp:backupDiff(b)
  local changed = 0
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local saved = name and b.notes[name]
    if saved then
      local ep, gp = self:parseEPGP(self:currentOfficerNote(i) or "")
      if ep ~= saved[1] or gp ~= saved[2] then changed = changed + 1 end
    end
  end
  return changed
end

-- adds a pasted backup to the list (newest), to restore like any other
function sepgp:importBackupText(text)
  if not self._isAdmin() then return nil, "Only officers can import backups." end
  local b, why = self:readBackupText(text)
  if not b then return nil, why end
  sepgp_backups = sepgp_backups or {}
  table.insert(sepgp_backups, b)
  while table.getn(sepgp_backups) > MAX_BACKUPS do table.remove(sepgp_backups, 1) end
  return b
end

-- /bowepgp restore <n>: n as numbered by /bowepgp backups
function sepgp:requestRestore(arg)
  if not self._isAdmin() then
    self:defaultPrint("Only officers can restore EPGP.")
    return
  end
  local n = tonumber(arg)
  local e = n and self:listBackups()[n]
  if not e then
    self:defaultPrint("No such backup. See /bowepgp backups.")
    return
  end
  self._restoreChoice = e.backup
  StaticPopup_Show("SEPGP_CONFIRM_RESTORE", e.backup.date, e.backup.reason)
end

StaticPopupDialogs["SEPGP_CONFIRM_RESTORE"] = {
  text = "|cffff0000Restore ALL EPGP to the backup from %s (%s)?|r\nEveryone's EP and GP go back to those values. A backup of the current values is made first.",
  button1 = TEXT(OKAY),
  button2 = TEXT(CANCEL),
  OnAccept = function()
    local b = sepgp._restoreChoice
    sepgp._restoreChoice = nil
    local n = sepgp:restoreBackup(b)
    sepgp:defaultPrint(string.format("Restored: %d notes changed.", n))
  end,
  OnCancel = function() sepgp._restoreChoice = nil end,
  timeout = 0,
  whileDead = 1,
  exclusive = 1,
  showAlert = 1,
  hideOnEscape = 1,
}

---------------------------------------------------------------------------
-- Decay confirmation
---------------------------------------------------------------------------
-- Remember a decay (ours, or another officer's announced in guild).
function sepgp:noteDecay(by, pct)
  sepgp_last_decay = { t = time(), by = by, pct = pct, guild = guildName() }
end

function sepgp:lastDecayText()
  local d = sepgp_last_decay
  if not (d and d.t and d.guild == guildName()) then return "", false end
  local recent = (time() - d.t) < RECENT_DECAY
  local txt = string.format("\nLast decay: %s%% by %s, %s.", tostring(d.pct or "?"), d.by or "?", ago(d.t))
  if recent then txt = "|cffff0000" .. txt .. "\nAre you sure it should run again already?|r" end
  return txt, recent
end

function sepgp:requestDecay()
  if not self._isAdmin() then return end
  local pct = (1 - (sepgp_decay or sepgp.VARS.decay)) * 100
  StaticPopup_Show("SEPGP_CONFIRM_DECAY", tostring(pct), (self:lastDecayText()))
end

StaticPopupDialogs["SEPGP_CONFIRM_DECAY"] = {
  text = "Decay ALL EP and GP by %s%%?%s\nA backup is made first (/bowepgp backups).",
  button1 = TEXT(OKAY),
  button2 = TEXT(CANCEL),
  OnAccept = function() sepgp:decay_epgp_v3() end,
  timeout = 0,
  whileDead = 1,
  exclusive = 1,
  showAlert = 1,
  hideOnEscape = 1,
}
