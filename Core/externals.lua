-- externals.lua
-- Alts, and external mains (players from other guilds on a banker alt).
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

---------------
-- Alts
---------------
function sepgp:parseAlt(name,officernote)
  if (officernote) then
    -- a main tag needs "{" + two letters; almost no note has one
    if not string.find(officernote,"{%a%a") then return nil end
    local _,_,_,main,_ = string.find(officernote or "","(.*){([%a][%a]%a*)}(.*)")
    if type(main)=="string" and (string.len(main) < 13) then
      main = self:camelCase(main)
      local g_name, g_class, g_rank, g_officernote = self:verifyGuildMember(main)
      if (g_name) then
        return g_name, g_class, g_rank, g_officernote
      else
        return nil
      end
    else
      return nil
    end
  else
    local idx, g_name = self:guildIndex(name)
    if idx and g_name == name then
      local _,_,_,_,_,_,_,g_officernote = GetGuildRosterInfo(idx)
      return self:parseAlt(g_name, g_officernote or "")
    end
  end
  return nil
end

---------------
-- External Mains (banker alts holding EPGP for players in other guilds)
---------------
-- Tag format: on a low-level "banker" alt that IS in this guild, add
-- {X:Name} to its officer note, alongside the normal {EP:GP} block, e.g.
--   {120:45}{X:Grimtooth}
-- "Grimtooth" is the real character name of the person's main, which
-- lives in a different guild. All EPGP for "Grimtooth" is then stored
-- and read from this alt's officer note.
function sepgp:parseExternalTag(officernote)
  if not officernote then return nil end
  local _,_,ext = string.find(officernote,"{X:([%a][%a]*)}")
  if ext then
    return self:camelCase(ext)
  end
  return nil
end

function sepgp:buildExternalMainsTable()
  local numGuildMembers = GetNumGuildMembers(1)
  if (numGuildMembers == 0) then
    -- Roster isn't loaded yet. Request it and leave the cache unset so the
    -- next lookup rebuilds, instead of caching an empty table for the
    -- whole session and silently failing every external main lookup.
    GuildRoster()
    sepgp.external_mains = nil
    sepgp.external_mains_reverse = nil
    return
  end
  -- PERF: this runs for every standings build / bid / award. The result only
  -- changes when the roster or a note changes (_noteVer), so reuse it.
  if sepgp.external_mains and sepgp.external_mains_reverse
     and sepgp._extVer == sepgp._noteVer and sepgp._extN == numGuildMembers then
    return
  end
  sepgp.external_mains = {}
  sepgp.external_mains_reverse = {}
  for i = 1, numGuildMembers do
    local name, _, _, _, class, _, _, officernote, _, _ = GetGuildRosterInfo(i)
    -- tag looks like {X:Name}: skip the pattern for notes that cannot hold one
    if name and officernote and string.find(officernote,"{X:",1,true) then
      local ext = self:parseExternalTag(officernote)
      if ext then
        sepgp.external_mains[string.lower(ext)] = {alt = name, class = class, officernote = officernote, ext_name = ext}
        sepgp.external_mains_reverse[name] = ext
      end
    end
  end
  sepgp._extVer, sepgp._extN = sepgp._noteVer, numGuildMembers
end

-- Given a real character name (which may not be in this guild), returns
-- the in-guild "banker alt" name/class/officernote holding their EPGP,
-- or nil if `name` isn't a registered external main.
function sepgp:resolveExternalMain(name)
  if not name then return nil end
  if not sepgp.external_mains then self:buildExternalMainsTable() end
  if not sepgp.external_mains then return nil end
  local entry = sepgp.external_mains[string.lower(name)]
  if entry then
    return entry.alt, entry.class, entry.officernote
  end
  return nil
end

-- Returns the class for a looter name, whether they are a direct guild
-- member or a registered external main (EPGP held on an in-guild banker
-- alt). Second return is true when the name resolved as an external main.
-- Used by the loot capture chain so external mains are not dropped before
-- the award GP window is shown.
function sepgp:resolveLooterClass(name)
  if not name then return nil end
  local _, class = self:verifyGuildMember(name, true)
  if (class) then return class, false end
  local ext_alt, ext_class = self:resolveExternalMain(name)
  if (ext_alt) then return ext_class, true end
  return nil
end

function sepgp:externalMainsList()
  self:buildExternalMainsTable()
  local found = false
  self:defaultPrint("External mains linked to banker alts:")
  for extname, entry in pairs(sepgp.external_mains or {}) do
    found = true
    local ep = self:get_ep_v3(entry.alt, entry.officernote) or 0
    local gp = self:get_gp_v3(entry.alt, entry.officernote) or sepgp.VARS.basegp
    self:defaultPrint(string.format("  %s -> banker alt %s (EP %d, GP %d)", extname, entry.alt, ep, gp))
  end
  if not found then
    self:defaultPrint("  (none registered)")
  end
end
