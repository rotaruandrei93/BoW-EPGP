-- comms.lua
-- Chat output and the addon messages: sending them, and handing each one
-- received to the file that reads it.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local shared = sepgp._shared
local function admin() return sepgp._isAdmin() end
local bidlink, out = shared.bidlink, shared.out

-------------------
-- Communication
-------------------
function sepgp:flashFrame(frame)
  local tabFlash = getglobal(frame:GetName().."TabFlash")
  if ( not frame.isDocked or (frame == SELECTED_DOCK_FRAME) or UIFrameIsFlashing(tabFlash) ) then
    return
  end
  tabFlash:Show()
  UIFrameFlash(tabFlash, 0.25, 0.25, 60, nil, 0.5, 0.5)
end

function sepgp:debugPrint(msg)
  if (sepgp._debugChat) then
    sepgp._debugChat:AddMessage(string.format(out,msg))
    self:flashFrame(sepgp._debugChat)
  else
    self:defaultPrint(msg)
  end
end

function sepgp:defaultPrint(msg)
  if not DEFAULT_CHAT_FRAME:IsVisible() then
    FCF_SelectDockFrame(DEFAULT_CHAT_FRAME)
  end
  DEFAULT_CHAT_FRAME:AddMessage(string.format(out,msg))
end

function sepgp:bidPrint(link,masterlooter,need,greed,bid)
  local mslink = string.gsub(bidlink["ms"],"$ML",masterlooter)
  local flexlink = string.gsub(bidlink["flex"],"$ML",masterlooter)
  local oslink = string.gsub(bidlink["os"],"$ML",masterlooter)
  local tmlink = string.gsub(bidlink["tm"],"$ML",masterlooter)
  local passlink = string.gsub(bidlink["pass"],"$ML",masterlooter)
  local msg = string.format("Click to bid on %s: %s %s %s %s %s", link, mslink, flexlink, oslink, tmlink, passlink)
  local chatframe
  if (SELECTED_CHAT_FRAME) then
    chatframe = SELECTED_CHAT_FRAME
  else
    if not DEFAULT_CHAT_FRAME:IsVisible() then
      FCF_SelectDockFrame(DEFAULT_CHAT_FRAME)
    end
    chatframe = DEFAULT_CHAT_FRAME
  end
  if (chatframe) then
    chatframe:AddMessage(" ")
    chatframe:AddMessage(string.format(out,msg),NORMAL_FONT_COLOR.r,NORMAL_FONT_COLOR.g,NORMAL_FONT_COLOR.b)
  end
end

function sepgp:simpleSay(msg)
  SendChatMessage(string.format("BoW-EPGP: %s",msg), sepgp_saychannel)
end

function sepgp:adminSay(msg)
  -- Strip stray color codes to prevent ChatThrottleLib errors from aux-addons,
  -- but keep real item hyperlinks (|cff..|Hitem:..|h[Name]|h|r) intact so the
  -- item stays clickable/hoverable in officer chat.
  local links = {}
  local protected = string.gsub(msg or "", "|c%x%x%x%x%x%x%x%x|Hitem:[%d:%-]+|h%[[^%]]*%]|h|r", function(link)
    table.insert(links, link)
    return "\1LINK" .. table.getn(links) .. "\2"
  end)
  local cleanMsg = self:stripColors(protected)
  cleanMsg = string.gsub(cleanMsg, "\1LINK(%d+)\2", function(i) return links[tonumber(i)] end)
  SendChatMessage(string.format("BoW-EPGP: %s", cleanMsg), "OFFICER")
end

function sepgp:widestAudience(msg)
  local channel = "SAY"
  if UnitInRaid("player") then
    if (IsRaidLeader() or IsRaidOfficer()) then
      channel = "RAID_WARNING"
    else
      channel = "RAID"
    end
  elseif UnitExists("party1") then
    channel = "PARTY"
  end
  SendChatMessage(msg, channel)
end

function sepgp:addonMessage(message,channel,sender)
  SendAddonMessage(self.VARS.prefix,message,channel,sender)
end

-- Bid sync (BID;...) is sent by the master looter / raid leader on the RAID
-- addon channel. Raiders from OTHER guilds (external mains) can't find that
-- sender in THEIR guild roster, so the plain guild check used to drop every
-- bid message and their bid window never opened. Accept the sender if they
-- are a guild member (old behaviour) OR hold authority in our raid: raid
-- leader, assistant, or the current master looter.
function sepgp:isBidSyncSender(sender)
  if not sender or sender == "" then return false end
  -- Bid windows are only run by the raid leader / master looter (test bids
  -- by officers). Any other guild member used to be accepted, which let
  -- anyone open, close or fill other raiders' bid windows.
  if not self:inRaid(sender) then return false end
  if self:isOfficerSender(sender) then return true end
  for i=1,GetNumRaidMembers() do
    local name, rank = GetRaidRosterInfo(i)
    if name == sender then
      if rank and rank >= 1 then return true end -- 2 = leader, 1 = assistant
      break
    end
  end
  local method, partyID, raidID = GetLootMethod()
  if method == "master" and raidID and raidID > 0 then
    if UnitName("raid"..raidID) == sender then return true end
  end
  return false
end

function sepgp:addonComms(prefix,message,channel,sender)
  if prefix ~= self.VARS.prefix then return end -- we don't care for messages from other addons
  if sender == self._playerName then return end -- we don't care for messages from ourselves

  -- Raid addon check (tools.lua): anyone in the raid asks / answers
  local T = sepgp_toolsMod
  if T and message == "VERQ;G" then
    if channel == "GUILD" then T:OnGuildQuery() end
    return
  end
  if T and string.sub(message, 1, 5) == "VERQ;" then
    if self:inRaid(sender) then T:OnQuery(sender) end
    return
  end
  if T and string.sub(message, 1, 5) == "VERA;" then
    if channel == "GUILD" or self:inRaid(sender) then T:Seen(sender, string.sub(message, 6)) end
    if self:inRaid(sender) then T:OnAnswer(sender, string.sub(message, 6)) end
    return
  end
  -- Wishlists for tonight's raid (wishlist.lua)
  if sepgp_wishMod and string.sub(message, 1, 5) == "WISH;" then
    if self:inRaid(sender) then sepgp_wishMod:ReceiveShare(sender, message) end
    return
  end
  if sepgp_wishMod and string.sub(message, 1, 6) == "WISHQ;" then
    if self:isBidSyncSender(sender) then sepgp_wishMod:Share(GetRealZoneText()) end
    return
  end
  -- Item prices and priority notes (iteminfo.lua)
  if sepgp_itemInfo and string.sub(message, 1, 6) == "IINFO;" then
    sepgp_itemInfo:Receive(sender, message)
    return
  end
  if sepgp_itemInfo and string.sub(message, 1, 7) == "IINFOQ;" then
    sepgp_itemInfo:Answer(string.sub(message, 8))
    return
  end
  -- Officers comparing guild settings (tools.lua)
  if T and string.sub(message, 1, 5) == "SETQ;" then
    if admin() and self:isOfficerSender(sender) then T:Answer() end
    return
  end
  if T and string.sub(message, 1, 9) == "SETSTATE;" then
    if self:isOfficerSender(sender) then
      local _, _, what, ts = string.find(message, "^SETSTATE;([^;]*);(%d+)")
      if what then T:Record(sender, what, ts) end
    end
    return
  end

  -- Feature 1: Handle bid sync messages from master looter (guild OR raid authority,
  -- so external-guild raiders get the bid window too)
  local bid_prefix = string.sub(message, 1, 4)
  if bid_prefix == "BID;" then
    -- Any raider can ask the master looter to send the current bid window
    -- again (dead / zoning / missed message). Only the client running the
    -- active bid answers, and only to someone in the raid.
    if string.sub(message, 1, 8) == "BID;REQ;" then
      if (IsRaidLeader() or self:lootMaster()) and self:inRaid(sender) then
        self:sendBidItem(sender)
      end
      return
    end
    -- What a bidder wears in the item's slot (bidpopup.lua: PlaceBid)
    if string.sub(message, 1, 9) == "BID;WORN;" then
      if self:inRaid(sender) then
        local ids = {}
        for id in string.gfind(string.sub(message, 10), "(%d+)") do table.insert(ids, tonumber(id)) end
        self.bid_worn = self.bid_worn or {}
        self.bid_worn[sender] = ids
      end
      return
    end
    -- A raider has the item on their wishlist (wishlist.lua)
    if string.sub(message, 1, 9) == "BID;WANT;" then
      if self:inRaid(sender) and sepgp_wishMod then sepgp_wishMod:Receive(sender, string.sub(message, 10)) end
      return
    end
    if self:isBidSyncSender(sender) then
      self:handleBidSync(message, sender, channel)
    end
    return
  end

  -- Soft-reserve rolls run by the master looter (rolls.lua -> rollpopup.lua)
  if string.sub(message, 1, 5) == "ROLL;" then
    if self:isBidSyncSender(sender) and sepgp_rollPopup then sepgp_rollPopup:Handle(message, sender) end
    return
  end

  -- The main spec +1s of a soft-reserve raid (plusone.lua)
  if string.sub(message, 1, 5) == "PONE;" then
    if sepgp_plusOne then sepgp_plusOne:Receive(message, sender) end
    return
  end

  -- Trade completion reports (from the giver or receiver, any raid member)
  if string.sub(message, 1, 10) == "TRADEDONE;" then
    if self:inRaid(sender) then self:handleTradeDone(message, sender) end
    return
  end

  local name_g,class,rank = self:verifyGuildMember(sender,true)
  if not (name_g) then return end -- all other addon messages: guild members only

  local who,what,amount
  for name,epgp,change in string.gfind(message,"([^;]+);([^;]+);([^;]+)") do
    who=name
    what=epgp
    amount=tonumber(change)
  end
  if (who) and (what) and (amount) then
    local msg
    local for_main = (sepgp_main and (who == sepgp_main))
    if (who == self._playerName) or (for_main) then
      if what == "EP" then
        if amount < 0 then
          msg = string.format(L["You have received a %d EP penalty."],amount)
        else
          msg = string.format(L["You have been awarded %d EP."],amount)
        end
      elseif what == "GP" then
        msg = string.format(L["You have gained %d GP."],amount)
      end
    elseif who == "ALL" and what == "DECAY" then
      msg = string.format(L["%s%% decay to EP and GP."],amount)
      if self:isOfficerSender(sender) then self:noteDecay(sender, amount) end
    elseif who == "RAID" and what == "AWARD" then
      msg = string.format(L["%d EP awarded to Raid."],amount)
    elseif who == "VERSION" then
      if sepgp_toolsMod then sepgp_toolsMod:Seen(sender, what) sepgp_toolsMod:OnVersion(sender, what) end
      local out_of_date, version_type = self:parseVersion(self._versionString,what)
      if (out_of_date) and self._newVersionNotification == nil then
        self._newVersionNotification = true -- only inform once per session
        self:defaultPrint(string.format(L["New %s version available: |cff00ff00%s|r"],version_type,what))
        self:defaultPrint(string.format(L["Visit %s to update."],self._websiteString))
      end
      if (IsGuildLeader()) then
        self:shareSettings()
      end
    elseif who == "SETTINGS" then
      -- Only officers (ranks that can edit officer notes) may push settings.
      -- Anyone else is ignored, otherwise any guild member could push e.g. a
      -- 0% decay factor that wipes the roster on the next officer decay.
      -- `amount` is when the settings were last changed: older ones are
      -- ignored, so an officer's change is not undone by someone (e.g. the
      -- GM logging in) still holding the previous values.
      local s_ok = self:isOfficerSender(sender)
      if s_ok and sepgp_toolsMod then sepgp_toolsMod:Record(sender, what, amount) end
      if s_ok and amount < (sepgp_settings_ts or 0) then
        s_ok = false
        -- the sender is behind: answer with ours so they catch up
        if admin() then self:shareSettings() end
      end
      if s_ok then sepgp_settings_ts = amount end
      for progress,discount,decay,minep,alts,altspct in string.gfind(s_ok and what or "", "([^:]+):([^:]+):([^:]+):([^:]+):([^:]+):([^:]+)") do
        discount = tonumber(discount)
        decay = tonumber(decay)
        minep = tonumber(minep)
        alts = (alts == "true") and true or false
        altspct = tonumber(altspct)
        local validTier = { ["T1"]=true, ["T2"]=true, ["T2.5"]=true, ["T3"]=true }
        if not validTier[progress] then progress = nil end
        if discount and (discount < 0 or discount > 1) then discount = nil end
        if decay and (decay < 0.5 or decay >= 1) then decay = nil end
        if minep and (minep < 0 or minep > sepgp.VARS.max) then minep = nil end
        if altspct and (altspct < 0 or altspct > 1) then altspct = nil end
        local settings_notice
        if progress and progress ~= sepgp_progress then
          sepgp_progress = progress
          settings_notice = L["New raid progress"]
        end
        if discount and discount ~= sepgp_discount then
          sepgp_discount = discount
          if (settings_notice) then
            settings_notice = settings_notice..L[", offspec price %"]
          else
            settings_notice = L["New offspec price %"]
          end
        end
        if minep and minep ~= sepgp_minep then
          sepgp_minep = minep
          settings_notice = L["New Minimum EP"]
          sepgp:refreshPRTablets()
        end
        if decay and decay ~= sepgp_decay then
          sepgp_decay = decay
          if (admin()) then
            if (settings_notice) then
              settings_notice = settings_notice..L[", decay %"]
            else
              settings_notice = L["New decay %"]
            end
          end
        end
        if alts ~= nil and alts ~= sepgp_altspool then
          sepgp_altspool = alts
          if (admin()) then
            if (settings_notice) then
              settings_notice = settings_notice..L[", alts"]
            else
              settings_notice = L["New Alts"]
            end
          end          
        end
        if altspct and altspct ~= sepgp_altpercent then
          sepgp_altpercent = altspct
          if (admin()) then
            if (settings_notice) then
              settings_notice = settings_notice..L[", alts EP %"]
            else
              settings_notice = L["New Alts EP %"]
            end
          end          
        end
        if (settings_notice) and settings_notice ~= "" then
          local sender_rank = string.format("%s(%s)",C:Colorize(BC:GetHexColor(class),sender),rank)
          settings_notice = settings_notice..string.format(L[" settings accepted from %s"],sender_rank)
          self:defaultPrint(settings_notice)
          if sepgp_ui then sepgp_ui:Refresh(nil, true) end
        end
      end
    end
    if msg and msg~="" then
      self:defaultPrint(msg)
      self:my_epgp(for_main)
    end
  end
end

-- A guild-wide setting was changed on this client: stamp it (never going
-- backwards, in case another officer's clock ran ahead) and, when we are an
-- officer, push it to the guild.
function sepgp:settingsChanged()
  sepgp_settings_ts = math.max(time(), (sepgp_settings_ts or 0) + 1)
  if (admin()) then
    self:shareSettings(true)
  end
end

-- True when sender is the Guild Master or in a guild rank allowed to edit
-- officer notes (the same right admin() checks on our own character).
-- Rank flags: GuildControlSetRank takes the 1-based rank, flag 12 of
-- GuildControlGetRankFlags is "Edit Officer Note".
function sepgp:isOfficerSender(sender)
  local idx = self:guildIndex(sender)
  if not idx then return false end
  local _, _, rankIndex = GetGuildRosterInfo(idx)
  if rankIndex == nil then return false end
  if rankIndex == 0 then return true end
  if not (GuildControlSetRank and GuildControlGetRankFlags) then return false end
  -- GuildControlSetRank changes the rank the Guild Control window shows: put
  -- it back if that window is open.
  local shown = GuildControlPopupFrame and GuildControlPopupFrame:IsVisible() and GuildControlPopupFrame.rank
  local ok, flags = pcall(function()
    GuildControlSetRank(rankIndex + 1)
    return { GuildControlGetRankFlags() }
  end)
  if shown then pcall(GuildControlSetRank, shown) end
  return ok and flags and (flags[12] == 1 or flags[12] == true) or false
end

function sepgp:shareSettings(force)
  local now = GetTime()
  if self._lastSettingsShare == nil or (now - self._lastSettingsShare > 30) or (force) then
    self._lastSettingsShare = now
    local addonMsg = string.format("SETTINGS;%s:%s:%s:%s:%s:%s;%d",sepgp_progress,sepgp_discount,sepgp_decay,sepgp_minep,tostring(sepgp_altspool),sepgp_altpercent,sepgp_settings_ts or 0)
    self:addonMessage(addonMsg,"GUILD")
  end
end
