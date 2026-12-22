-- epgp.lua
-- EP and GP: reading and writing officer notes, awards, decay, reset, and
-- the roster.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local T = AceLibrary("Tablet-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end
local function sanitizeNote(prefix, epgp, postfix) return sepgp._sanitizeNote(prefix, epgp, postfix) end

-- Explicit refresh (button clicks, awards, ...): immediate, exactly as before.
-- Tablet:Refresh itself does nothing while the standings window is closed.
function sepgp:refreshPRTablets()
  self._lastPRRefresh = GetTime()
  sepgp_standings:Refresh()
end

-- Event-driven refresh (guild roster / raid roster / party changes).
-- Officer-note edits (EP awards) flood every member with guild roster
-- updates; each one used to rebuild the whole standings table. Now:
--  * nothing at all happens while the standings window is closed (it is built
--    from scratch when it is opened anyway), and
--  * while it is open, bursts are coalesced to at most one rebuild per 1.5s
--    (the first one runs immediately, the last one of a burst is never lost).
local PR_REFRESH_GAP = 1.5
function sepgp:refreshPRTabletsSoon()
  local reg = T.registry and T.registry.sepgp_standings
  local tt = reg and reg.tooltip
  if not (tt and tt:IsShown()) then return end
  local now = GetTime()
  local since = now - (self._lastPRRefresh or 0)
  if since >= PR_REFRESH_GAP then
    self._lastPRRefresh = now
    sepgp_standings:Refresh()
  elseif not self:IsEventScheduled("shootyepgpPRRefresh") then
    self:ScheduleEvent("shootyepgpPRRefresh", function()
      sepgp._lastPRRefresh = GetTime()
      sepgp_standings:Refresh()
    end, PR_REFRESH_GAP - since)
  end
end

---------------------
-- EPGP Operations
---------------------
---------------------------------------------------------------------------
-- Notes we just wrote (read-your-own-writes)
--
-- EP/GP are read from this client's copy of the guild roster, which only
-- shows a new officer note once the server sends the roster back. Two
-- changes to the same player before that (two items charged back to back,
-- an award right before decay) would both start from the old note, and the
-- first change would be lost. So every note we write is remembered until the
-- roster shows it, and reads use it in the meantime. If the roster shows
-- anything else instead (another officer's edit), or after 30s, the roster
-- wins again.
---------------------------------------------------------------------------
local pendingNotes = {}
local PENDING_NOTE_TTL = 30

function sepgp:clearPendingNotes()
  pendingNotes = {}
  if sepgp_guard then sepgp_guard:Reset() end
end

-- Officer note of roster index idx as it stands after our own recent writes.
function sepgp:currentOfficerNote(idx)
  local name,_,_,_,_,_,_,rosterNote = GetGuildRosterInfo(idx)
  if not name then return nil end
  rosterNote = rosterNote or ""
  local key = string.lower(name)
  local p = pendingNotes[key]
  if p then
    if rosterNote == p.note or rosterNote ~= p.before or (GetTime() - p.t) > PENDING_NOTE_TTL then
      pendingNotes[key] = nil   -- roster caught up, or someone else changed it
    else
      return p.note
    end
  end
  return rosterNote
end

-- Write an officer note and remember it until the roster shows it.
function sepgp:writeOfficerNote(idx, note)
  local name,_,_,_,_,_,_,rosterNote = GetGuildRosterInfo(idx)
  if name then
    local key = string.lower(name)
    local p = pendingNotes[key]
    -- keep the original "before" while an earlier write is still pending
    local before = (p and self:currentOfficerNote(idx) == p.note) and p.before or (rosterNote or "")
    pendingNotes[key] = { note = note, before = before, t = GetTime() }
    -- looked at again once the roster catches up (guard.lua)
    if sepgp_guard then sepgp_guard:Wrote(name, before, note) end
  end
  GuildRosterSetOfficerNote(idx, note, true)
end

function sepgp:init_notes_v3(guild_index,name,officernote)
  local ep,gp = self:get_ep_v3(name,officernote), self:get_gp_v3(name,officernote)
  if not (ep and gp) then
    local initstring = string.format("{%d:%d}",0,sepgp.VARS.basegp)
    local newnote = string.format("%s%s",officernote,initstring)
    newnote = string.gsub(newnote,"(.*)({%d+:%d+})(.*)",sanitizeNote)
    officernote = newnote
  else
    officernote = string.gsub(officernote,"(.*)({%d+:%d+})(.*)",sanitizeNote)
  end
  self:writeOfficerNote(guild_index,officernote)
  return officernote
end

function sepgp:update_epgp_v3(ep,gp,guild_index,name,officernote,special_action)
  officernote = self:init_notes_v3(guild_index,name,officernote)
  local newnote
  if (ep) then
    ep = math.max(0,self:num_round(ep))
    newnote = string.gsub(officernote,"(.*{)(%d+)(:)(%d+)(}.*)",function(head,oldep,divider,oldgp,tail)
      return string.format("%s%s%s%s%s",head,ep,divider,oldgp,tail)
      end)
  end
  if (gp) then
    gp =  math.max(sepgp.VARS.basegp,self:num_round(gp))
    if (newnote) then
      newnote = string.gsub(newnote,"(.*{)(%d+)(:)(%d+)(}.*)",function(head,oldep,divider,oldgp,tail)
        return string.format("%s%s%s%s%s",head,oldep,divider,gp,tail)
        end)
    else
      newnote = string.gsub(officernote,"(.*{)(%d+)(:)(%d+)(}.*)",function(head,oldep,divider,oldgp,tail)
        return string.format("%s%s%s%s%s",head,oldep,divider,gp,tail)
        end)
    end
  end
  if (newnote) then
    -- the new numbers can be wider than the old ones: clip again to stay within 31
    newnote = string.gsub(newnote,"(.*)({%d+:%d+})(.*)",sanitizeNote)
    self:writeOfficerNote(guild_index,newnote)
  end
end

function sepgp:update_ep_v3(getname,ep)
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local officernote = self:currentOfficerNote(idx)
    self:update_epgp_v3(ep,nil,idx,g,officernote)
  end
end

function sepgp:update_gp_v3(getname,gp)
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local officernote = self:currentOfficerNote(idx)
    self:update_epgp_v3(nil,gp,idx,g,officernote)
  end
end

function sepgp:get_ep_v2(getname,note) -- gets ep by name or note
  if (note) then
    if tonumber(note)==nil then return 0 end
  end
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class, _, note, officernote, _, _ = GetGuildRosterInfo(i)
    if tonumber(note)==nil then note=0 end
    if (name==getname) then return tonumber(note) end
  end
  return(0)
end

---------------------------------------------------------------------------
-- Guild roster lookup cache (PERF)
--
-- Looking a member up by name used to walk the whole guild roster and (for the
-- EP/GP getters) run a pattern match on every officer note on the way. That
-- ran for every addon message, every tooltip, every award and, worst of all,
-- once per alt while the standings were built (guild size x alts x string.lower
-- garbage). Now: one name -> index map, rebuilt lazily, and every hit is
-- re-validated against the live roster so it can never return a wrong member.
---------------------------------------------------------------------------
local rosterIdx, rosterIdxN, rosterIdxDirty, rosterIdxT = nil, 0, true, 0
sepgp._noteVer = 0

-- Called when the client's copy of the roster/notes may have changed.
function sepgp:rosterChanged()
  rosterIdxDirty = true
  self._noteVer = (self._noteVer or 0) + 1
  self._tipEPGP = nil -- tooltip's own EP/GP may have changed
end

local function rebuildRosterIdx()
  local n = GetNumGuildMembers(1)
  local map = {}
  for i = 1, n do
    local nm = GetGuildRosterInfo(i)
    if nm then map[string.lower(nm)] = i end
  end
  rosterIdx, rosterIdxN, rosterIdxDirty, rosterIdxT = map, n, false, GetTime()
end

-- Returns roster index, exact roster name  (or nil when not in the guild).
-- Case-insensitive, like verifyGuildMember always was.
function sepgp:guildIndex(name)
  if type(name) ~= "string" or name == "" then return nil end
  if (not rosterIdx) or rosterIdxN ~= GetNumGuildMembers(1) then rebuildRosterIdx() end
  local key = string.lower(name)
  local idx = rosterIdx[key]
  if idx then
    local g = GetGuildRosterInfo(idx)
    if g and string.lower(g) == key then return idx, g end
    -- roster was re-sorted / changed under us
    rebuildRosterIdx()
    idx = rosterIdx[key]
    if idx then
      g = GetGuildRosterInfo(idx)
      if g then return idx, g end
    end
    return nil
  end
  if rosterIdxDirty or (GetTime() - rosterIdxT) > 5 then
    -- something changed since the map was built (or it is simply old - safety
    -- net, at most one rebuild per 5s): a miss may be a new member
    rebuildRosterIdx()
    idx = rosterIdx[key]
    if idx then
      local g = GetGuildRosterInfo(idx)
      if g then return idx, g end
    end
  end
  return nil
end

-- {EP:GP} out of an officer note. Same result as the two old patterns
-- (".*{(%d+):%d+}.*" / ".*{%d+:(%d+)}.*"), but notes without any "{" - most of
-- the guild - are rejected with one plain-text search instead of a pattern.
function sepgp:parseEPGP(officernote)
  if (not officernote) or (not string.find(officernote,"{",1,true)) then return nil, nil end
  local _,_,ep,gp = string.find(officernote,".*{(%d+):(%d+)}.*")
  ep, gp = tonumber(ep), tonumber(gp)
  -- GP is never below base GP (update_epgp_v3 enforces it); a hand-edited
  -- note with less would otherwise make PR = ep/0.
  if gp then gp = math.max(gp, sepgp.VARS.basegp, 1) end
  return ep, gp
end

function sepgp:get_ep_v3(getname,officernote) -- gets ep by name or note
  if (officernote) then
    return (self:parseEPGP(officernote))
  end
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local on = self:currentOfficerNote(idx)
    if on then return (self:parseEPGP(on)) end
  end
  return
end

function sepgp:get_gp_v2(getname,officernote) -- gets gp by name or officernote
  if (officernote) then
    if tonumber(officernote)==nil then return sepgp.VARS.basegp end
  end
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class, _, note, officernote, _, _ = GetGuildRosterInfo(i)
    if tonumber(officernote)==nil then officernote=sepgp.VARS.basegp end
    if (name==getname) then return tonumber(officernote) end
  end
  return(sepgp.VARS.basegp)
end

function sepgp:get_gp_v3(getname,officernote) -- gets gp by name or officernote
  if (officernote) then
    local _,gp = self:parseEPGP(officernote)
    return gp
  end
  local idx, g = self:guildIndex(getname)
  if idx and g == getname then
    local on = self:currentOfficerNote(idx)
    if on then
      local _,gp = self:parseEPGP(on)
      return gp
    end
  end
  return
end

function sepgp:award_raid_ep(ep, reason) -- awards ep to raid members in zone
  ep = self:num_round(tonumber(ep) or 0) -- notes hold whole numbers; announce what is saved
  if GetNumRaidMembers()>0 then
    if self.historyBegin then self:historyBegin("EP", reason or "Raid EP") end
    -- Offline raiders are skipped unless the "Raid EP: online only" option
    -- is turned off (nil = on, the default).
    local onlineOnly = (sepgp_raid_ep_online_only ~= false)
    local awarded, skipped = {}, {}
    for i = 1, GetNumRaidMembers(true) do
      local name, rank, subgroup, level, class, fileName, zone, online, isDead = GetRaidRosterInfo(i)
      if name and (tonumber(level) or 0) >= sepgp.VARS.minlevel then
        if online or not onlineOnly then
          self:givename_ep(name,ep)
          table.insert(awarded, name)
        else
          table.insert(skipped, name)
        end
      end
    end
    -- the standby list gets the same EP (standby.lua)
    local standby = {}
    if sepgp_standbyMod and sepgp_standbyMod:IncludeInRaidEP() then
      for _, n in ipairs(sepgp_standbyMod:NotInRaid()) do
        self:givename_ep(n, ep)
        table.insert(standby, n)
      end
    end
    if self.historyEnd then self:historyEnd() end
    self:simpleSay(string.format(L["Giving %d EP to all raidmembers"],ep))
    if table.getn(standby) > 0 then
      local line = string.format("Standby also gets %d EP: %s", ep, table.concat(standby, ", "))
      if string.len(line) > 230 then line = string.sub(line, 1, 227) .. "..." end
      self:simpleSay(line)
    end
    self:adminSay(string.format("[EPGP-AUDIT] %s awarded %d EP to %d raid members", UnitName("player"), ep, table.getn(awarded)))
    if table.getn(skipped) > 0 then
      local line = string.format("[EPGP-AUDIT] No EP (offline): %s", table.concat(skipped, ", "))
      if string.len(line) > 230 then line = string.sub(line, 1, 227) .. "..." end
      self:adminSay(line)
    end
    self:addToLog(string.format(L["Giving %d EP to all raidmembers"],ep))
    local addonMsg = string.format("RAID;AWARD;%s",ep)
    self:addonMessage(addonMsg,"RAID")
    self:refreshPRTablets()
  else UIErrorsFrame:AddMessage(L["You aren't in a raid dummy"],1,0,0)end
end

function sepgp:givename_ep(getname,ep,reason) -- awards ep to a single character
  if not (admin()) then return end
  ep = self:num_round(tonumber(ep) or 0) -- notes hold whole numbers; messages show what is saved
  local postfix, alt = ""
  local ext_orig
  local ext_alt = self:resolveExternalMain(getname)
  if (ext_alt) then
    ext_orig = getname
    getname = ext_alt
    postfix = string.format(" (banker alt for %s)",ext_orig)
  end
  if (sepgp_altspool) then
    local main = self:parseAlt(getname)
    if (main) then
      alt = getname
      getname = main
      ep = self:num_round(sepgp_altpercent*ep)
      postfix = string.format(L[", %s\'s Main."],alt)
    end
  end
  local oldep = (self:get_ep_v3(getname) or 0)
  local newep = ep + oldep
  self:update_ep_v3(getname,newep)
  if self.historyRow then self:historyRow("EP", getname, ep, alt or ext_orig, nil, nil, reason or "Manual") end
  self:debugPrint(string.format(L["Giving %d EP to %s%s."],ep,getname,postfix))
  if ep < 0 then -- inform admins and victim of penalties
    local msg = string.format(L["%s EP Penalty to %s%s."],ep,getname,postfix)
    self:adminSay(msg)
    self:addToLog(msg)
    local addonMsg = string.format("%s;%s;%s",getname,"EP",ep)
    self:addonMessage(addonMsg,"GUILD")
  end
end

-- ItemName parameter replaces bid_item global lookup.
-- All callers now pass the item name from their own data table, not from
-- the shared bid_item which gets overwritten when multiple items are looted.
-- Added routeInfo parameter for enhanced officer chat messages.
-- routeInfo is an optional string like "TM: Fieldwalker - Route: Fieldwalker(TM) -> Morow(MS)"
function sepgp:givename_gp(getname, gp, itemName, specType, routeInfo) -- assigns gp to a single character
  if not (admin()) then return end
  gp = self:num_round(tonumber(gp) or 0) -- notes hold whole numbers; messages show what is saved
  local postfix, alt = ""
  local ext_orig
  local ext_alt = self:resolveExternalMain(getname)
  if (ext_alt) then
    ext_orig = getname
    getname = ext_alt
    postfix = string.format(" (banker alt for %s)",ext_orig)
  end
  if (sepgp_altspool) then
    local main = self:parseAlt(getname)
    if (main) then
      alt = getname
      getname = main
      postfix = string.format(L[", %s\'s Main."],alt)
    end
  end
  local oldgp = (self:get_gp_v3(getname) or sepgp.VARS.basegp)
  local newgp = gp + oldgp
  self:update_gp_v3(getname,newgp)
  if self.historyRow then
    self:historyRow("GP", getname, gp, alt or ext_orig,
      itemName or (sepgp.bid_item and sepgp.bid_item.name) or nil, specType,
      routeInfo or ((not itemName) and "Manual") or nil)
  end
  self:debugPrint(string.format(L["Giving %d GP to %s%s."],gp,getname,postfix))
  local msg = string.format(L["Awarding %d GP to %s%s. (Previous: %d, New: %d)"],gp,getname,postfix,oldgp,math.max(sepgp.VARS.basegp,newgp))
  -- Use passed itemName (from popup data), fall back to bid_item only as last resort
  local itemInfo = ""
  if itemName and itemName ~= "" then
    itemInfo = " for " .. itemName
  elseif itemName == nil and sepgp.bid_item and sepgp.bid_item.name and sepgp.bid_item.name ~= "" then
    itemInfo = " for " .. sepgp.bid_item.name
  end
  local specInfo = ""
  if specType and specType ~= "" then
    specInfo = " (" .. specType .. ")"
  end
  -- Enhanced officer chat with route info
  local routeSuffix = ""
  if routeInfo and routeInfo ~= "" then
    routeSuffix = " - " .. routeInfo
  end
  self:adminSay(string.format("[EPGP-AUDIT] %s awarded %d GP to %s%s%s%s (was %d, now %d)%s", UnitName("player"), gp, getname, postfix, itemInfo, specInfo, oldgp, math.max(sepgp.VARS.basegp,newgp), routeSuffix))
  self:addToLog(msg)
  -- Debug log
  sepgp:writeDebugLog(string.format("GP_CHARGE | %s | +%d GP | %s | %s | was=%d now=%d | %s", getname, gp, specType or "?", itemName or "?", oldgp, math.max(sepgp.VARS.basegp, newgp), routeInfo or ""))
  local addonMsg = string.format("%s;%s;%s",getname,"GP",gp)
  self:addonMessage(addonMsg,"GUILD")
end

function sepgp:decay_epgp_v3()
  if not (admin()) then return end
  self:backupNotes(string.format("before decay %s%%", (1-sepgp_decay)*100))
  for i = 1, GetNumGuildMembers(1) do
    local name = GetGuildRosterInfo(i)
    local officernote = self:currentOfficerNote(i)
    local ep,gp = self:get_ep_v3(name,officernote), self:get_gp_v3(name,officernote)
    if (ep and gp) then
      ep = self:num_round(ep*sepgp_decay)
      gp = self:num_round(gp*sepgp_decay)
      self:update_epgp_v3(ep,gp,i,name,officernote)
    end
  end
  local msg = string.format(L["All EP and GP decayed by %s%%"],(1-sepgp_decay)*100)
  self:simpleSay(msg)
  if not (sepgp_saychannel=="OFFICER") then self:adminSay(msg) end
  -- also announce the decay in guild chat (skip if it was already sent there)
  if sepgp_saychannel ~= "GUILD" and IsInGuild() then
    SendChatMessage(string.format("[EPGP] %s", self:stripColors(msg)), "GUILD")
  end
  self:adminSay(string.format("[EPGP-AUDIT] %s applied decay %s%%", UnitName("player"), (1-sepgp_decay)*100))
  self:noteDecay(UnitName("player"), (1-sepgp_decay)*100)
  if self.historyNote then self:historyNote(string.format("Decay %s%%", (1-sepgp_decay)*100)) end
  local addonMsg = string.format("ALL;DECAY;%s",(1-(sepgp_decay or sepgp.VARS.decay))*100)
  self:addonMessage(addonMsg,"GUILD")
  self:addToLog(msg)
  self:refreshPRTablets()
end

function sepgp:gp_reset_v3()
  if (IsGuildLeader()) then
    self:backupNotes("before reset")
    for i = 1, GetNumGuildMembers(1) do
      local name = GetGuildRosterInfo(i)
      local officernote = self:currentOfficerNote(i)
      local ep,gp = self:get_ep_v3(name,officernote), self:get_gp_v3(name,officernote)
      if (ep and gp) then
        self:update_epgp_v3(0,sepgp.VARS.basegp,i,name,officernote)
      end
    end
    local msg = L["All EP and GP has been reset to 0/%d."]
    self:debugPrint(string.format(msg,sepgp.VARS.basegp))
    self:adminSay(string.format("[EPGP-AUDIT] %s reset all EP/GP to 0/%d", UnitName("player"), sepgp.VARS.basegp))
    self:addToLog(string.format(msg,sepgp.VARS.basegp))
    if self.historyNote then self:historyNote(string.format("Reset to 0/%d", sepgp.VARS.basegp)) end
  end
end

function sepgp:capcalc(ep,gp,gain)
  -- CAP_EP = EP_GAIN*DECAY/(1-DECAY) CAP_PR = CAP_EP/base_gp
  local pr = ep/gp
  local ep_decayed = self:num_round(ep*sepgp_decay)
  local gp_decayed = math.max(sepgp.VARS.basegp,self:num_round(gp*sepgp_decay))
  local pr_decay = tonumber(string.format("%.03f",pr))-tonumber(string.format("%.03f",ep_decayed/gp_decayed))
  if (pr_decay < 0.5) then 
    pr_decay = 0 
  else
    pr_decay = -tonumber(string.format("%.02f",pr_decay))
  end
  local cycle_gain = tonumber(gain)
  local cap_ep, cap_pr
  if (cycle_gain) then
    cap_ep = self:num_round(cycle_gain*sepgp_decay/(1-sepgp_decay))
    cap_pr = tonumber(string.format("%.03f",cap_ep/sepgp.VARS.basegp))
  end
  return pr_decay, cap_ep, cap_pr
end

function sepgp:my_epgp_announce(use_main)
  local ep,gp
  if (use_main) then
    ep,gp = (self:get_ep_v3(sepgp_main) or 0), (self:get_gp_v3(sepgp_main) or sepgp.VARS.basegp)
  else
    ep,gp = (self:get_ep_v3(self._playerName) or 0), (self:get_gp_v3(self._playerName) or sepgp.VARS.basegp)
  end
  local pr = ep/gp
  local msg = string.format(L["You now have: %d EP %d GP |cffffff00%.03f|r|cffff7f00PR|r."], ep,gp,pr)
  self:defaultPrint(msg)
  local pr_decay, cap_ep, cap_pr = self:capcalc(ep,gp)
  if pr_decay < 0 then
    msg = string.format(L["Close to EPGP Cap. Next Decay will change your |cffff7f00PR|r by |cffff0000%.4g|r."],pr_decay)
    self:defaultPrint(msg)
  end
end

function sepgp:my_epgp(use_main)
  GuildRoster()
  self:ScheduleEvent("shootyepgpRosterRefresh",self.my_epgp_announce,3,self,use_main)
end

---------
-- Menu
---------
sepgp.hasIcon = "Interface\\PetitionFrame\\GuildCharter-Icon"
sepgp.title = "BoW-EPGP"
sepgp.defaultMinimapPosition = 180
sepgp.defaultPosition = "RIGHT"
sepgp.cannotDetachTooltip = true
sepgp.tooltipHiddenWhenEmpty = false
sepgp.independentProfile = true
-- OnTooltipUpdate / OnClick / OnMenuRequest (the minimap icon) are in minimap.lua.

function sepgp:SetRefresh(flag, soon)
  if (flag) then
    if (soon) then
      self:refreshPRTabletsSoon()
    else
      self:refreshPRTablets()
    end
  end
end

function sepgp:buildRosterTable()
  local g, r = { }, { }
  local numGuildMembers = GetNumGuildMembers(1)
  self:buildExternalMainsTable()
  if (sepgp_raidonly) and GetNumRaidMembers() > 0 then
    for i = 1, GetNumRaidMembers(true) do
      local name, rank, subgroup, level, class, fileName, zone, online, isDead = GetRaidRosterInfo(i) 
      if (name) then
        r[name] = true
      end
    end
  end
  sepgp.alts = {}
  for i = 1, numGuildMembers do
    local member_name,_,_,level,class,_,note,officernote,_,_ = GetGuildRosterInfo(i)
    local main, main_class, main_rank = self:parseAlt(member_name,officernote)
    local is_raid_level = tonumber(level) and level >= sepgp.VARS.minlevel
    if (main) then
      if ((self._playerName) and (member_name == self._playerName)) then
        if (not sepgp_main) or (sepgp_main and sepgp_main ~= main) then
          sepgp_main = main
          self:defaultPrint(L["Your main has been set to %s"],sepgp_main)
        end
      end
      main = C:Colorize(BC:GetHexColor(main_class), main)
      sepgp.alts[main] = sepgp.alts[main] or {}
      sepgp.alts[main][member_name] = class
    end
    if (sepgp_raidonly) and next(r) then
      if r[member_name] and is_raid_level then
        table.insert(g,{["name"]=member_name,["class"]=class})
      end
    else
      if is_raid_level then
        table.insert(g,{["name"]=member_name,["class"]=class})
      end
    end    
  end
  for extname_lower, entry in pairs(sepgp.external_mains or {}) do
    if (sepgp_raidonly) and next(r) then
      if r[entry.ext_name] then
        table.insert(g,{["name"]=entry.ext_name,["class"]=entry.class})
      end
    else
      table.insert(g,{["name"]=entry.ext_name,["class"]=entry.class})
    end
  end
  return g
end
