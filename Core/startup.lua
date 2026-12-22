-- startup.lua
-- Login: saved settings, events, hooks on the game's windows.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

sepgp.alts = {}

function sepgp:OnInitialize() -- ADDON_LOADED (1) unless LoD
  if sepgp_saychannel == nil then sepgp_saychannel = "GUILD" end
  if sepgp_decay == nil then sepgp_decay = sepgp.VARS.decay end
  if sepgp_minep == nil then sepgp_minep = sepgp.VARS.minep end
  if sepgp_bidtimer == nil then sepgp_bidtimer = sepgp.VARS.bidtimer end
  if sepgp_progress == nil then sepgp_progress = "T3" end
  if sepgp_discount == nil then sepgp_discount = 0.25 end
  if sepgp_altspool == nil then sepgp_altspool = false end
  if sepgp_altpercent == nil then sepgp_altpercent = 1.0 end
  if sepgp_log == nil then sepgp_log = {} end
  if sepgp_looted == nil then sepgp_looted = {} end
  if sepgp_debug == nil then sepgp_debug = {} end
  self:RegisterDB("sepgp_fubar")
  self:RegisterDefaults("char",{})
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="OnInitialize"})
end

function sepgp:OnEnable() -- PLAYER_LOGIN (2)
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="OnEnable"})
  sepgp._playerLevel = UnitLevel("player")
  sepgp.extratip = (sepgp.extratip) or CreateFrame("GameTooltip","shootyepgp_tooltip",UIParent,"GameTooltipTemplate")
  if sepgp_pfui and sepgp_pfui.Register then
    sepgp_pfui.Register(sepgp.extratip, function() sepgp_pfui.SkinTooltip(sepgp.extratip) end)
  end
  -- sepgp.name is the real addon folder name (AceAddon-2.0 sets it from
  -- the folder that was loaded), so this still resolves if the folder
  -- ever ends up with a different name than "BoW-EPGP".
  sepgp._versionString = GetAddOnMetadata(sepgp.name or "BoW-EPGP","Version") or GetAddOnMetadata("BoW-EPGP","Version") or "?"
  sepgp._websiteString = GetAddOnMetadata(sepgp.name or "BoW-EPGP","X-Website") or GetAddOnMetadata("BoW-EPGP","X-Website")

  -- Register standalone slash commands for DE roster (bypass AceConsole formatting)
  SLASH_SEPGP_DEADD1 = "/deadd"
  SlashCmdList["SEPGP_DEADD"] = function(msg)
    sepgp:deRosterAdd(msg)
  end
  SLASH_SEPGP_DEREMOVE1 = "/deremove"
  SlashCmdList["SEPGP_DEREMOVE"] = function(msg)
    sepgp:deRosterRemove(msg)
  end
  SLASH_SEPGP_BANKER1 = "/banker"
  SlashCmdList["SEPGP_BANKER"] = function(msg)
    sepgp:SetBanker(msg)
  end
  SLASH_SEPGP_NOBID1 = "/nobid"
  SlashCmdList["SEPGP_NOBID"] = function(msg)
    sepgp:SetNoBidTarget(msg)
  end
  SLASH_SEPGP_DELIST1 = "/delist"
  SlashCmdList["SEPGP_DELIST"] = function(msg)
    sepgp:deRosterList()
  end
  
  if (IsInGuild()) then
    if (GetNumGuildMembers()==0) then
      GuildRoster()
    end
  end

  self:RegisterEvent("GUILD_ROSTER_UPDATE",function() 
      -- PERF: the roster/notes changed on the client; cached lookups must be
      -- re-validated. This is O(1) - the real work happens lazily.
      sepgp:rosterChanged()
      if (arg1) then -- member join /leave / note edit
        sepgp:SetRefresh(true, true)
      end
    end)
  self:RegisterEvent("RAID_ROSTER_UPDATE",function()
      sepgp:SetRefresh(true, true)
      sepgp:testLootPrompt()
    end)
  self:RegisterEvent("PARTY_MEMBERS_CHANGED",function()
      sepgp:SetRefresh(true, true)
      sepgp:testLootPrompt()
    end)
  self:RegisterEvent("PLAYER_ENTERING_WORLD",function()
      sepgp:SetRefresh(true, true)
      sepgp:testLootPrompt()
    end)
  self:RegisterEvent("CHAT_MSG_RAID","captureLootCall")
  self:RegisterEvent("CHAT_MSG_RAID_LEADER","captureLootCall")
  self:RegisterEvent("CHAT_MSG_RAID_WARNING","captureLootCall")
  self:RegisterEvent("CHAT_MSG_WHISPER","captureBid")
  self:RegisterEvent("CHAT_MSG_LOOT","captureLoot")
  self:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED","tradeLoot")
  self:RegisterEvent("TRADE_ACCEPT_UPDATE","tradeLoot")
  -- Trade completion tracking
  self:RegisterEvent("TRADE_SHOW", function()
    if UnitExists("target") then
      local tradeName = UnitName("target") or UnitName("NPC") or "?"
      sepgp:writeDebugLog("TRADE_OPEN | target=" .. tradeName)
    end
  end)
  self:RegisterEvent("TRADE_CLOSED", function()
    sepgp:writeDebugLog("TRADE_CLOSED")
  end)
  -- Feature 3: Show epic+ loot when corpse is opened
  self:RegisterEvent("LOOT_OPENED","onLootOpened")

  if AceLibrary("AceEvent-2.0"):IsFullyInitialized() then
    self:AceEvent_FullyInitialized()
  else
    self:RegisterEvent("AceEvent_FullyInitialized")
  end
end

function sepgp:OnDisable()
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="OnDisable"})
  self:UnregisterAllEvents()
end

function sepgp:AceEvent_FullyInitialized() -- SYNTHETIC EVENT, later than PLAYER_LOGIN, PLAYER_ENTERING_WORLD (3)
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="AceEvent_FullyInitialized"})
  if self._hasInitFull then return end
  
  for i=1,NUM_CHAT_WINDOWS do
    local tab = getglobal("ChatFrame"..i.."Tab")
    local cf = getglobal("ChatFrame"..i)
    local tabName = tab:GetText()
    if tab ~= nil and (string.lower(tabName) == "debug") then
      sepgp._debugChat = cf
      ChatFrame_RemoveAllMessageGroups(sepgp._debugChat)
      sepgp._debugChat:SetMaxLines(1024)
      break
    end
  end

  local delay = 2
  if self:IsEventRegistered("AceEvent_FullyInitialized") then
    self:UnregisterEvent("AceEvent_FullyInitialized")
    delay = 3
  end  
  if not self:IsEventScheduled("shootyepgpChannelInit") then
    self:ScheduleEvent("shootyepgpChannelInit",self.delayedInit,delay,self)
  end

  -- if pfUI loaded, skin the extra tooltip
  if not IsAddOnLoaded("pfUI-addonskins") then
    if (pfUI) and pfUI.api and pfUI.api.CreateBackdrop and pfUI_config and pfUI_config.tooltip and pfUI_config.tooltip.alpha then
      pfUI.api.CreateBackdrop(sepgp.extratip,nil,nil,tonumber(pfUI_config.tooltip.alpha))
    end
  end
  -- hook GiveMasterLoot to catch loot assign to members too far for chat parsing
  self:SecureHook("GiveMasterLoot")
  -- hook SetItemRef to parse our client bid links
  self:Hook("SetItemRef")
  -- hook tooltip to add our GP values
  self:TipHook()
  -- hook LootFrameItem_OnClick to add our own click handlers for bid calls
  self:SecureHook("LootFrameItem_OnClick")
  -- hook ContainerFrameItemButton_OnClick to add our own click handlers for bid calls
  self:Hook("ContainerFrameItemButton_OnClick")
  -- hook pfUI loot module :(
  if pfUI ~= nil and pfUI.loot ~= nil and type(pfUI.loot.UpdateLootFrame) == "function" then
    self:SecureHook(pfUI.loot, "UpdateLootFrame", "pfUI_UpdateLootFrame")
  end
  -- add Banker / Disenchanter shortcuts to the master loot menu
  self:HookLootDropdown()
  self._hasInitFull = true
end


function sepgp:TipHook()
  self:SecureHook(GameTooltip, "SetHyperlink", function(this, itemstring)
    sepgp:AddDataToTooltip(GameTooltip, nil, itemstring)
  end)
  self:SecureHook(GameTooltip, "SetBagItem", function(this, bag, slot)
    local itemLink = GetContainerItemLink(bag, slot)
    local ml_tip
    if (itemLink) then
      local is_master = (sepgp:lootMaster()) and true or nil
      local link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
      if (link_found) then
        local bind = is_master and (self:itemBinding(itemString) or "") or ""
        ml_tip = is_master and bind == sepgp.VARS.boe
        if (ml_tip) then
          local frame = GetMouseFocus()
          -- only a button that is this very bag slot (the game's bags, and
          -- bag addons built on its item button, like pfUI's): Alt+middle
          -- click needs the middle button registered. Other bag addons'
          -- buttons (Bagshui, ...) set up their clicks themselves.
          local par = frame and frame.GetParent and frame:GetParent()
          local isSlot = frame and frame.GetID and par and par.GetID
            and frame:GetID() == slot and par:GetID() == bag
          if (frame) and isSlot and (frame.IsFrameType ~= nil) and (frame:IsFrameType("Button")) then
            if not (frame._hasExtraClicks) then
              frame:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
              frame._hasExtraClicks = true              
            end
          end
        end
      end
    end
    sepgp:AddDataToTooltip(GameTooltip, itemLink, nil, ml_tip)
  end
  )
  self:SecureHook(GameTooltip, "SetLootItem", function(this, slot)
    local is_master = (sepgp:lootMaster()) and true or nil
    if (is_master) then
      local frame = GetMouseFocus()
      if (frame) and (frame.IsFrameType ~= nil) and (frame:IsFrameType("Button"))  then
        if not (frame._hasExtraClicks) then
          frame:RegisterForClicks("LeftButtonUp","RightButtonUp","MiddleButtonUp")
          frame._hasExtraClicks = true              
        end
      end
    end
    sepgp:AddDataToTooltip(GameTooltip, GetLootSlotLink(slot), nil, is_master)
  end
  )
  self:SecureHook(GameTooltip, "SetLootRollItem", function(this, id)
    sepgp:AddDataToTooltip(GameTooltip, GetLootRollItemLink(id))
  end
  ) 
  self:HookScript(GameTooltip, "OnHide", function()
    if sepgp.extratip:IsVisible() then sepgp.extratip:Hide() end
    self.hooks[GameTooltip]["OnHide"]()
  end
  )
  self:HookScript(ItemRefTooltip, "OnHide", function()
    if sepgp.extratip:IsVisible() then sepgp.extratip:Hide() end
    self.hooks[ItemRefTooltip]["OnHide"]()
  end
  )
  if (AtlasLootTooltip) then
    self:SecureHook(AtlasLootTooltip, "SetHyperlink", function(this, itemstring)
      sepgp:AddDataToTooltip(AtlasLootTooltip,nil,itemstring)
    end)
    self:HookScript(AtlasLootTooltip, "OnHide", function()
      if sepgp.extratip:IsVisible() then sepgp.extratip:Hide() end
      self.hooks[AtlasLootTooltip]["OnHide"]()
    end)
  end
end

function sepgp:delayedInit()
  --table.insert(sepgp_debug,{[date("%b/%d %H:%M:%S")]="delayedInit"})
  -- migrate EPGP storage if needed
  self:parseVersion(sepgp._versionString)
  local major_ver = self._version.major or 0
  -- Added nil check for migration function to prevent Lua error
  -- when a migration path doesn't exist (e.g. v3tov5 skipping v4). Previously
  -- crashed with "attempt to call field '?' (a nil value)" on guild leaders.
  if IsGuildLeader() and ( (sepgp_dbver == nil) or (major_ver > sepgp_dbver) ) then
    local migrationName = string.format("v%dtov%d",(sepgp_dbver or 2),major_ver)
    if sepgp[migrationName] then
      sepgp[migrationName](sepgp)
    else
      self:defaultPrint(string.format("BoW-EPGP: No migration needed (%s), updating dbver.", migrationName))
      sepgp_dbver = major_ver
    end
  end
  -- init comms
  self:RegisterChatCommand({"/bowepgp"},self.cmdtable())
  self:RegisterEvent("CHAT_MSG_ADDON","addonComms")  
  -- broadcast our version
  local addonMsg = string.format("VERSION;%s;%d",sepgp._versionString,major_ver)
  self:addonMessage(addonMsg,"GUILD")
  if (IsGuildLeader()) then
    self:shareSettings()
  end
  -- safe officer note setting when we are admin
  if (admin()) then
    if not self:IsHooked("GuildRosterSetOfficerNote") then
      self:Hook("GuildRosterSetOfficerNote")
    end
  end
  self:defaultPrint(string.format(L["v%s Loaded."],sepgp._versionString))
end
