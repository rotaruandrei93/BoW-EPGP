-- Minimal World of Warcraft 1.12 API emulation so the addon can be loaded
-- and exercised outside the game (run with Lua 5.1, which still has the
-- Lua 5.0 compatibility functions WoW 1.12 uses: table.getn, string.gfind,
-- math.mod, implicit `arg`).
--
-- Only what the addon and its Ace2 libraries touch at load time, plus a fake
-- guild roster / raid / chat log that tests can drive, is implemented.

wow = { now = 1000, time = 1700000000, chat = {}, addon = {}, notes_written = {}, missing = {} }

-------------------------------------------------------------- generic objects
-- Frames, font strings, textures...: every method is a harmless no-op, except
-- the few that must hand back something usable.
local objMeta
local function newObject(kind, name)
  -- [0] is the userdata handle real widgets carry (Ace2 checks for it)
  local o = { [0] = true, __kind = kind, __scripts = {}, __events = {}, __shown = true }
  setmetatable(o, objMeta)
  if name then _G[name] = o end
  return o
end
objMeta = {
  __index = function(t, k)
    -- widget methods are CamelCase; lowercase keys are the addon's own fields
    if type(k) ~= "string" or not string.find(k, "^[A-Z]") then return nil end
    return function(self, ...)
      if k == "SetScript" then self.__scripts[arg[1]] = arg[2] return end
      if k == "GetScript" then return self.__scripts[arg[1]] end
      if k == "HasScript" then return true end
      if k == "RegisterEvent" then self.__events[arg[1]] = true return end
      if k == "UnregisterEvent" then self.__events[arg[1]] = nil return end
      if k == "UnregisterAllEvents" then self.__events = {} return end
      if k == "IsEventRegistered" then return self.__events[arg[1]] end
      if k == "Show" then self.__shown = true return end
      if k == "Hide" then self.__shown = false return end
      if k == "IsShown" or k == "IsVisible" then return self.__shown end
      if k == "SetAlpha" then self.__alpha = arg[1] return end
      if k == "SetScale" then self.__scale = arg[1] return end
      if k == "GetScale" then return self.__scale or 1 end
      if k == "SetFrameStrata" then self.__strata = arg[1] return end
      if k == "GetFrameStrata" then return self.__strata or "MEDIUM" end
      if k == "GetAlpha" then return self.__alpha or 1 end
      -- (recorded for the layout pictures: tests/layout.lua)
      if k == "SetWidth" then self.__w = arg[1] return end
      if k == "SetHeight" then self.__h = arg[1] return end
      if k == "SetAllPoints" then
        self.__points = { { "TOPLEFT", arg[1], "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", arg[1], "BOTTOMRIGHT", 0, 0 } }
        return
      end
      if k == "SetJustifyH" then self.__justify = arg[1] return end
      if k == "SetFont" then self.__fontSize = arg[2] return end
      if k == "SetTextColor" then self.__color = { arg[1], arg[2], arg[3] } return end
      if k == "SetTexture" then self.__tex = type(arg[1]) == "string" and arg[1] or self.__tex
        if type(arg[1]) == "number" then self.__color = { arg[1], arg[2], arg[3], arg[4] } end return end
      -- (no backdrop: no colours to draw)
      if k == "SetBackdrop" then self.__backdrop = arg[1] if arg[1] == nil then self.__bg, self.__border = nil, nil end return end
      if k == "SetBackdropColor" then self.__bg = { arg[1], arg[2], arg[3], arg[4] } return end
      if k == "SetBackdropBorderColor" then self.__border = { arg[1], arg[2], arg[3], arg[4] } return end
      if k == "SetVertexColor" then self.__vcolor = { arg[1], arg[2], arg[3], arg[4] } return end
      if k == "SetTexCoord" then self.__tc = { unpack(arg) } return end
      if k == "SetPoint" then
        self.__points = self.__points or {}
        table.insert(self.__points, { arg[1], arg[2], arg[3], arg[4], arg[5] })
        return
      end
      if k == "ClearAllPoints" then self.__points = nil return end
      if k == "GetNumPoints" then return table.getn(self.__points or {}) end
      if k == "GetPoint" then
        local pt = self.__points and self.__points[arg[1] or 1]
        if pt then return pt[1], pt[2], pt[3], pt[4], pt[5] end
        return nil
      end
      -- sliders and the colour wheel keep their value (a slider tells its
      -- OnValueChanged, as the client does)
      if k == "SetMinMaxValues" then self.__min, self.__max = arg[1], arg[2] return end
      if k == "GetMinMaxValues" then return self.__min or 0, self.__max or 1 end
      if k == "SetValue" then
        local v = arg[1]
        if self.__min then v = math.max(self.__min, math.min(self.__max, v)) end
        local was = self.__value
        self.__value = v
        if was ~= v and self.__scripts.OnValueChanged then
          local t0, a0 = this, arg1
          this, arg1 = self, v
          self.__scripts.OnValueChanged()
          this, arg1 = t0, a0
        end
        return
      end
      if k == "GetValue" then return self.__value or 0 end
      if k == "SetColorRGB" then self.__rgb = { arg[1], arg[2], arg[3] } return end
      if k == "GetColorRGB" then local c = self.__rgb or { 1, 1, 1 } return c[1], c[2], c[3] end
      if k == "SetText" then self.__text = arg[1] return end
      if k == "SetFont" then self.__fontSize = arg[2] return end
      if k == "GetText" then return self.__text end
      if k == "SetChecked" then self.__checked = arg[1] and 1 or nil return end
      if k == "GetChecked" then return self.__checked end
      if k == "GetName" then return self.__name end
      if k == "CreateFontString" or k == "CreateTexture" then
        local o = newObject(k)
        o.__parent = self
        if k == "CreateFontString" then o.__fontObject = arg[3] end
        self.__regions = self.__regions or {}
        table.insert(self.__regions, o)
        return o
      end
      -- a button's normal / pushed texture: made by its template or SetNormalTexture
      if k == "GetNormalTexture" or k == "GetPushedTexture" or k == "GetHighlightTexture" then
        self.__tex = self.__tex or {}
        self.__tex[k] = self.__tex[k] or newObject("Texture")
        return self.__tex[k]
      end
      -- (tests/layout.lua measures for real, to draw the screens)
      if wow.measure and (k == "GetWidth" or k == "GetHeight" or k == "GetStringWidth" or k == "GetLeft"
          or k == "GetRight" or k == "GetTop" or k == "GetBottom" or k == "GetCenter" or k == "GetEffectiveScale") then
        return wow.measure(self, k)
      end
      if k == "GetWidth" or k == "GetHeight" or k == "GetStringWidth"
        or k == "GetNumLines" or k == "GetFrameLevel" or k == "GetScale"
        or k == "GetEffectiveScale" or k == "GetLeft" or k == "GetRight"
        or k == "GetTop" or k == "GetBottom" or k == "GetCenter" then return 1 end
      if k == "GetTexture" then return type(self.__tex) == "string" and not wow.missing[self.__tex] and self.__tex or nil end
      if k == "GetParent" then return self.__parent or UIParent end
      if k == "GetFont" then return "Fonts\\FRIZQT__.TTF", 12, "" end
      if k == "GetTextColor" then return 1, 1, 1, 1 end
      if k == "GetRegions" then return unpack(self.__regions or {}) end
      if k == "GetChildren" then return unpack(self.__kids or {}) end
      if k == "GetObjectType" then
        return self.__kind == "CreateFontString" and "FontString" or self.__kind == "CreateTexture" and "Texture" or "Frame"
      end
      return nil
    end
  end,
}

local allFrames = {}
function CreateFrame(kind, name, parent)
  local f = newObject(kind, name)
  f.__name = name
  if type(parent) == "string" then parent = _G[parent] end
  f.__parent = parent
  if parent then parent.__kids = parent.__kids or {} table.insert(parent.__kids, f) end
  if name then wow.namedFrames[name] = true end
  table.insert(allFrames, f)
  return f
end

-- deliver an event to every frame registered for it (what the client does)
function wow.fire(event, ...)
  for _, f in ipairs(allFrames) do
    if f.__events[event] and f.__scripts.OnEvent then
      this, _G.event = f, event
      for i = 1, 9 do _G["arg" .. i] = arg[i] end
      f.__scripts.OnEvent()
    end
  end
end

-- run OnUpdate handlers for `seconds` of game time, in 0.1s steps
function wow.advance(seconds)
  local steps = math.ceil(seconds / 0.1)
  for _ = 1, steps do
    wow.now = wow.now + 0.1
    for _, f in ipairs(allFrames) do
      if f.__scripts.OnUpdate and f.__shown then -- the client only updates shown frames
        this, arg1 = f, 0.1
        f.__scripts.OnUpdate()
      end
    end
  end
end

UIParent = newObject("Frame", "UIParent")
WorldFrame = newObject("Frame", "WorldFrame")
GameTooltip = newObject("GameTooltip", "GameTooltip")
ItemRefTooltip = newObject("GameTooltip", "ItemRefTooltip")
DressUpFrame = newObject("Frame", "DressUpFrame")
UIErrorsFrame = newObject("Frame", "UIErrorsFrame")
GameFontNormal = newObject("Font", "GameFontNormal")
GameFontNormalSmall = newObject("Font", "GameFontNormalSmall")
GameTooltipText = newObject("Font", "GameTooltipText")
DropDownList1 = newObject("Frame", "DropDownList1")
DropDownList2 = newObject("Frame", "DropDownList2")
GameTooltipHeaderText = newObject("Font", "GameTooltipHeaderText")
GameFontHighlightSmall = newObject("Font", "GameFontHighlightSmall")
GameFontHighlightSmall = newObject("Font", "GameFontHighlightSmall")
DEFAULT_CHAT_FRAME = newObject("ScrollingMessageFrame", "DEFAULT_CHAT_FRAME")
DEFAULT_CHAT_FRAME.AddMessage = function(self, msg) table.insert(wow.chat, { "LOCAL", msg }) end
ChatFrame1 = DEFAULT_CHAT_FRAME
for i = 1, 7 do
  if i > 1 then _G["ChatFrame" .. i] = newObject("ScrollingMessageFrame", "ChatFrame" .. i) end
  _G["ChatFrame" .. i .. "Tab"] = newObject("Button", "ChatFrame" .. i .. "Tab")
  _G["ChatFrame" .. i .. "Tab"].__text = (i == 1) and "General" or ("Tab" .. i)
end
UISpecialFrames, StaticPopupDialogs, UnitPopupButtons, UnitPopupMenus = {}, {}, {}, {}
NUM_CHAT_WINDOWS = 7
ITEM_QUALITY_COLORS = {}
for i = -1, 7 do ITEM_QUALITY_COLORS[i] = { r = 1, g = 1, b = 1, hex = "|cff" .. i .. "fffff" } end
RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })

-- Global strings: any UPPERCASE constant the client defines reads as its own name.
-- Child regions a frame template would create ("<FrameName>Icon",
-- "<FrameName>Text", ...) appear on first use.
wow.namedFrames = {}
setmetatable(_G, { __index = function(t, k)
  if type(k) ~= "string" then return end
  -- (not the addon's own saved variables, which start out nil)
  if string.find(k, "^[A-Z][A-Z0-9_]+$") and not string.find(k, "^SEPGP") then return k end
  for prefix in pairs(wow.namedFrames) do
    if string.len(k) > string.len(prefix) and string.sub(k, 1, string.len(prefix)) == prefix then
      local o = newObject("Region")
      rawset(t, k, o)
      return o
    end
  end
end })
YES, NO, OKAY, CANCEL, ACCEPT = "Yes", "No", "Okay", "Cancel", "Accept"
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
ITEM_BIND_ON_PICKUP, ITEM_BIND_ON_EQUIP = "Binds when picked up", "Binds when equipped"
ITEM_BIND_ON_USE, ITEM_BIND_QUEST = "Binds when used", "Quest Item"
ITEM_SPELL_TRIGGER_ONUSE = "Use:"
ERR_TRADE_COMPLETE = "Trade complete."
MAX_TRADABLE_ITEMS = 7

------------------------------------------------------------------- basics
-- Lua 5.0 kept an explicit table size (table.setn); 5.1 only raises an error.
-- The size is always the array length here, so a no-op is equivalent.
table.setn = function() end
-- Lua 5.0's ipairs (WoW 1.12): ipairs(t, n) with a second value is one step
-- of the loop, not its start, so `for _, x in ipairs(f())` breaks when f()
-- returns more than one value. Fail loudly the same way.
local ipairs51 = ipairs
function ipairs(t, i)
  if i ~= nil then error("ipairs called with a second value (WoW's Lua 5.0 does not start a loop then): " .. tostring(i), 2) end
  return ipairs51(t)
end
function GetTime() return wow.now end
function time(t) if t then return os.time(t) end return wow.time end
date = os.date
function GetLocale() return "enUS" end
function GetBuildInfo() return "1.12.1", "5875", "Sep 19 2006", 11200 end
function GetCVar() return "0" end
function GetRealmName() return "TestRealm" end
function GetFramerate() return 60 end
function TEXT(s) return s end
function getglobal(n) return _G[n] end
function setglobal(n, v) _G[n] = v end
strfind, strsub, strlen, strlower, strupper, format = string.find, string.sub, string.len, string.lower, string.upper, string.format
gsub, strrep, strbyte, strchar = string.gsub, string.rep, string.byte, string.char
tinsert, tremove, getn, foreach = table.insert, table.remove, table.getn, table.foreach
mod, floor, ceil, abs, max, min = math.mod, math.floor, math.ceil, math.abs, math.max, math.min
function strtrim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end
function hooksecurefunc() end
-- Ace2 works out which addon is calling from the path in the stack trace
function debugstack() return "[C]: ?\nInterface\\AddOns\\BoW-EPGP\\BoW-EPGP.lua:1: in main chunk\n" end
wow.errorhandler = function(e) error(e, 0) end
function geterrorhandler() return wow.errorhandler end
function seterrorhandler(f) wow.errorhandler = f end
function IsAddOnLoaded() return nil end
function LoadAddOn() return nil end
function GetNumAddOns() return 0 end
function GetAddOnInfo() return nil end
wow.meta = {}   -- "## Field: value" lines of the .toc, filled by wow.loadAddon
function GetAddOnMetadata(addon, field) return wow.meta[field] end
function InCombatLockdown() return nil end
function IsShiftKeyDown() return wow.shift end
function IsControlKeyDown() end
function IsAltKeyDown() end
function PlaySound() end
function PlaySoundFile() end
function UIFrameFlash() end
function UIFrameIsFlashing() end
function GetMouseFocus() end
function GetCursorPosition() return 0, 0 end
function EnumerateFrames() end
function GetScreenWidth() return 1024 end
function GetScreenHeight() return 768 end
function StaticPopup_FindVisible() end
function StaticPopup_Show(which) wow.lastPopup = which return newObject("Frame") end
function StaticPopup_Hide() end
function CloseDropDownMenus() end
function ToggleDropDownMenu() end
function UIDropDownMenu_Initialize() end
function UIDropDownMenu_AddButton() end
function ChatFrame_OnEvent() end
function ChatFrame_RemoveAllMessageGroups() end
function ChatFrame_RemoveChannel() end
function ChatFrame_SendTell() end
function FCF_SelectDockFrame() end
function UnitPopup_OnClick() end
function UnitPopup_HideButtons() end
function SetItemRef() end
function LootFrameItem_OnClick() end
function ContainerFrameItemButton_OnClick() end
wow.channels = {}
function GetChannelName(name) return wow.channels[name] or 0 end
function JoinChannelByName(name) wow.channels[name] = 5 end
function ListChannels() end
function RegisterCVar() end
SlashCmdList = {}

------------------------------------------------------------------- player
wow.player = { name = "Officer", class = "Warrior", level = 60 }
function UnitName(unit)
  if unit == "player" then return wow.player.name end
  local _, _, i = string.find(unit or "", "^raid(%d+)$")
  if i then local m = wow.raid[tonumber(i)] return m and m.name end
  if unit == "target" and wow.target then return wow.target.name end
  -- wow.units[unit] = { name =, dead = }: "mouseover", "raid2target", ...
  if wow.units[unit or ""] then return wow.units[unit].name end
end
wow.units = {}
function UnitIsDead(unit) if wow.units[unit] then return wow.units[unit].dead end return unit == "target" and wow.target and wow.target.dead or nil end
function UnitClass(unit) return wow.player.class, string.upper(wow.player.class) end
function UnitLevel() return 60 end
function UnitRace() return "Human", "Human" end
function UnitSex() return 2 end
function UnitExists(u) return UnitName(u) ~= nil end
function UnitIsUnit(a, b) return UnitName(a) == UnitName(b) end
-- wow.combat[unit] = true: in combat ("player", "target", "raid3", ...)
wow.combat = {}
function UnitAffectingCombat(u) return wow.combat[u] end
function UnitIsPlayer(u) local n = UnitName(u) if not n then return nil end if n == UnitName("player") then return 1 end for i = 1, GetNumRaidMembers() do if GetRaidRosterInfo(i) == n then return 1 end end return nil end
-- wow.dead[name] = true: a raider who is dead
wow.dead = {}
function UnitIsDeadOrGhost(u) local n = UnitName(u) return n and wow.dead[n] end
function UnitCanCooperate() return 1 end
function UnitFactionGroup() return "Alliance", "Alliance" end
function UnitInParty() end
function UnitIsConnected() return 1 end
function GetNumPartyMembers() return wow.party or 0 end
function IsPartyLeader() end

------------------------------------------------------------------- guild
-- wow.guild = { {name=, rankIndex=, level=, class=, note=, officernote=, online=}, ... }
-- wow.rankFlags[rankIndex+1] = { [12] = 1 } -> "Edit Officer Note" etc.
wow.guild, wow.rankFlags, wow.myRank = {}, {}, 0
wow.rankNames = { "Guild Master", "Officer", "Squire", "Member" }
function IsInGuild() return 1 end
wow.guildName = "Blades of Wrynn"
function GetGuildInfo(unit) return wow.guildName, wow.rankNames[wow.myRank + 1], wow.myRank end
function GetNumGuildMembers() return table.getn(wow.guild) end
function GetGuildRosterInfo(i)
  local m = wow.guild[i]
  if not m then return end
  return m.name, wow.rankNames[m.rankIndex + 1] or "Member", m.rankIndex, m.level or 60,
    m.class or "Warrior", "Zone", m.note or "", m.officernote or "", m.online, "", m.class
end
function GuildRoster() end
function GuildRosterSetPublicNote(i, note) wow.guild[i].note = note end
function GuildRosterSetOfficerNote(i, note)
  table.insert(wow.notes_written, { wow.guild[i].name, note })
  if wow.delayNoteWrites then
    table.insert(wow.pendingWrites, { i, note })
  else
    wow.guild[i].officernote = note
  end
end
wow.pendingWrites = {}
-- the server's roster update arrives: apply writes that were held back
function wow.flushNoteWrites()
  for _, w in ipairs(wow.pendingWrites) do wow.guild[w[1]].officernote = w[2] end
  wow.pendingWrites = {}
end
function CanEditOfficerNote() return wow.canEditOfficerNote end
function CanViewOfficerNote() return 1 end
function CanEditPublicNote() return 1 end
function IsGuildLeader() return wow.myRank == 0 end
function GuildControlGetNumRanks() return table.getn(wow.rankNames) end
function GuildControlGetRankName(i) return wow.rankNames[i] end
local ctlRank = 1
function GuildControlSetRank(i) ctlRank = i end
function GuildControlGetRankFlags() return unpack(wow.rankFlags[ctlRank] or {}) end

function wow.member(name, rankIndex, officernote, extra)
  local m = { name = name, rankIndex = rankIndex or 3, officernote = officernote or "", online = 1, level = 60, class = "Warrior" }
  for k, v in pairs(extra or {}) do m[k] = v end
  table.insert(wow.guild, m)
  return m
end
function wow.find(name)
  for _, m in ipairs(wow.guild) do if m.name == name then return m end end
end

------------------------------------------------------------------- raid
-- wow.raid = { {name=, rank=(0/1/2), level=, class=, zone=, online=}, ... }
wow.raid = {}
function GetNumRaidMembers() return table.getn(wow.raid) end
function GetRaidRosterInfo(i)
  local m = wow.raid[i]
  if not m then return end
  return m.name, m.rank or 0, m.group or 1, m.level, m.class or "Warrior", string.upper(m.class or "WARRIOR"), m.zone or "Molten Core", m.online, nil
end
function UnitInRaid(u) return table.getn(wow.raid) > 0 and 1 or nil end
-- invites and groups: wow.invited = {names}; wow.groupCalls = {{"set", i, g} / {"swap", i, j}}
wow.invited, wow.groupCalls, wow.party = {}, {}, 0
function InviteByName(n) table.insert(wow.invited, n) end
function ConvertToRaid() wow.converted = true end
function SetRaidSubgroup(i, g) table.insert(wow.groupCalls, { "set", i, g }) wow.raid[i].group = g end
function SwapRaidSubgroup(i, j)
  table.insert(wow.groupCalls, { "swap", i, j })
  wow.raid[i].group, wow.raid[j].group = wow.raid[j].group or 1, wow.raid[i].group or 1
end
-- buffs: wow.buffs[name] = { "Well Fed", ... }; resistances: wow.res[school]
wow.buffs, wow.res = {}, {}
function UnitBuff(unit, i)
  local list = wow.buffs[UnitName(unit) or ""] or {}
  return list[i] and "Interface\\Icons\\Buff" or nil
end
function UnitResistance(unit, school) local v = wow.res[school] or 0 return v, v, 0, 0 end
function IsRaidLeader() return wow.raidLeader end
function IsRaidOfficer() return wow.raidLeader end
function GetLootMethod() return wow.lootMethod or "group", wow.lootMasterPartyID, wow.lootMasterRaidID end
function GetRealZoneText() return wow.zone or "Molten Core" end
function GetZoneText() return GetRealZoneText() end
function IsInInstance() return 1, "raid" end

------------------------------------------------------------------- loot / items
-- wow.loot = { itemLink, ... } is the open corpse; master loot candidates are
-- the raid members. wow.bagsFull[name] makes a give fail like full bags.
wow.loot, wow.bagsFull, wow.given = {}, {}, {}
function GetNumLootItems() return table.getn(wow.loot) end
function GetLootSlotLink(i) return wow.loot[i] or nil end
-- wow.lootQuality[slot] overrides the quality (default epic)
wow.lootQuality = {}
function GetLootSlotInfo(i) if wow.loot[i] then return "icon", "item", 1, wow.lootQuality[i] or 4 end end
-- wow.coin[slot] = "37 Gold 12 Silver" marks a coin slot
wow.coin = {}
function LootSlotIsCoin(i) return wow.coin[i] and true or nil end
-- loot a slot yourself: it empties
wow.looted = {}
function LootSlot(i) table.insert(wow.looted, i) wow.loot[i] = false wow.coin[i] = nil end
function CloseLoot() wow.lootClosed = (wow.lootClosed or 0) + 1 end
-- the raid leader changes the loot method (master: the leader loots)
function SetLootMethod(method, who)
  wow.lootMethod = method
  wow.lootMasterPartyID = (method == "master") and 0 or nil
  wow.lootSetTo = { method, who }
end
function LootSlotIsItem(i) return wow.loot[i] and true or nil end
function GetMasterLootCandidate(i) local m = wow.raid[i] return m and m.name end
function GiveMasterLoot(slot, cand)
  local who = wow.raid[cand] and wow.raid[cand].name
  if wow.bagsFull[who] then wow.fire("UI_ERROR_MESSAGE", "Inventory is full.") return end
  table.insert(wow.given, { who, wow.loot[slot] })
  wow.loot[slot] = false   -- slot emptied (stays numbered, like the client)
end
-- wow.items[id] = { name, link, quality, minLevel, type, subType, stack, equipLoc, texture }
wow.items = {}
function GetItemInfo(ref)
  local _, _, id = string.find(tostring(ref or ""), "(%d+)")
  local it = id and wow.items[tonumber(id)]
  if it then return unpack(it) end
end
-- wow.equipped[slot] = link
wow.equipped = {}
function GetInventoryItemLink(unit, slot) if unit == "player" then return wow.equipped[slot] end end
-- /roll: recorded; tests deliver the system message themselves (wow.roll)
wow.rolled = {}
function RandomRoll(lo, hi) table.insert(wow.rolled, { lo, hi }) end
function GetLootThreshold() return 2 end
-- a "Name rolls N (lo-hi)" system message, as the client sends it
function wow.roll(name, n, lo, hi)
  wow.fire("CHAT_MSG_SYSTEM", string.format("%s rolls %d (%d-%d)", name, n, lo or 1, hi or 100))
end
function GetContainerItemLink() end
function GetContainerNumSlots() return 0 end
function GetContainerItemInfo() end
function GetLootRollItemLink() end
function GetTradePlayerItemLink() end
function GetTradeTargetItemLink() end

------------------------------------------------------------------- chat
function SendChatMessage(msg, channel, lang, target)
  table.insert(wow.chat, { channel, msg, target })
end
function SendAddonMessage(prefix, msg, channel, target)
  table.insert(wow.addon, { prefix, msg, channel, target })
end
function wow.said(pattern, channel)
  for _, c in ipairs(wow.chat) do
    if (not channel or c[1] == channel) and string.find(c[2] or "", pattern) then return c[2] end
  end
end
function wow.reset()
  wow.chat, wow.addon, wow.notes_written = {}, {}, {}
  wow.target, wow.lastPopup = nil, nil
end

function IsAddOnLoadOnDemand() end
------------------------------------------------------------------- load the addon
-- Loads every file listed in the .toc, in order, like the client does, then
-- fires the login events.
function wow.loadAddon(root)
  local toc = assert(io.open(root .. "/BoW-EPGP.toc")):read("*a")
  for field, value in string.gfind(toc, "## ([%w%-]+):%s*([^\r\n]*)") do wow.meta[field] = value end
  for line in string.gfind(toc, "[^\r\n]+") do
    if not string.find(line, "^##") and string.find(line, "%.lua%s*$") then
      local path = root .. "/" .. string.gsub(string.gsub(line, "%s+$", ""), "\\", "/")
      local src = assert(io.open(path, "rb")):read("*a")
      src = string.gsub(src, "^\239\187\191", "") -- the client skips a UTF-8 BOM
      local chunk = assert(loadstring(src, "@" .. path))
      chunk()
    end
  end
  wow.fire("ADDON_LOADED", "BoW-EPGP")
  wow.fire("VARIABLES_LOADED")
  wow.fire("PLAYER_LOGIN")
  wow.fire("PLAYER_ENTERING_WORLD")
  wow.fire("MEETINGSTONE_CHANGED") -- one of the events Ace2 waits for before "fully initialized"
  wow.advance(10)
end
