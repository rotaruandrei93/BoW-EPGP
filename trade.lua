-- trade.lua
-- Trade tracking: items a transmog holder must trade on to the real winner / disenchanter.
-- Split out of BoW-EPGP.lua; loaded right after it (see BoW-EPGP.toc).

local C = AceLibrary("Crayon-2.0")
local BC = AceLibrary("Babble-Class-2.2")
local G = AceLibrary("Gratuity-2.0")
local DF = AceLibrary("Deformat-2.0")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local function admin() return sepgp._isAdmin() end

-- ===================== Trade tracking (TM holder -> real winner / DE) =====================
-- A pending trade is created when a bid is resolved. It is cleared when the person
-- who gave OR received the item sees "Trade complete." and tells the raid (TRADEDONE).
-- If nothing arrives within 10 minutes, officers get the TRADE ALERT.
sepgp._pendingTrades = sepgp._pendingTrades or {}
sepgp._tradeSeq = sepgp._tradeSeq or 0

local function tradeItemName(s)
  if not s then return "" end
  s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
  s = string.gsub(s, "|H[^|]*|h", "")
  s = string.gsub(s, "|h", "")
  s = string.gsub(s, "|r", "")
  s = string.gsub(s, "[%[%]]", "")
  return s
end

function sepgp:adminSayLink(msg)
  -- like adminSay but keeps real item links clickable in officer chat
  SendChatMessage(string.format("BoW-EPGP: %s", msg), "OFFICER")
end

function sepgp:trackPendingTrade(from, to, item, specType, link)
  if not (from and to) then return end
  self._pendingTrades = self._pendingTrades or {}
  self._tradeSeq = (self._tradeSeq or 0) + 1
  local entry = {
    from = from, to = to, item = item, link = link, specType = specType,
    time = GetTime(), eventId = "sepgpTradeTimeout_" .. self._tradeSeq,
  }
  table.insert(self._pendingTrades, entry)
  self:ScheduleEvent(entry.eventId, function()
    local list = sepgp._pendingTrades
    for i = 1, table.getn(list) do
      if list[i] == entry then
        table.remove(list, i)
        local itemTxt = entry.link or entry.item or "item"
        if entry.specType == "DE" then
          sepgp:adminSayLink(string.format("[EPGP] TRADE TIMEOUT: %s -> %s for DE of %s (10 min expired)", entry.from, entry.to, itemTxt))
        else
          sepgp:adminSayLink(string.format("[EPGP] TRADE TIMEOUT: %s -> %s for %s (10 min expired)", entry.from, entry.to, itemTxt))
        end
        sepgp:writeDebugLog(string.format("TRADE_TIMEOUT | %s -> %s | %s", entry.from, entry.to, itemTxt))
        return
      end
    end
  end, 600)
end

function sepgp:completePendingTrade(from, to, itemName)
  local list = self._pendingTrades
  if (not list) or table.getn(list) == 0 or (not from) or (not to) then return false end
  local lf, lt = string.lower(from), string.lower(to)
  local ln = string.lower(tradeItemName(itemName))
  local found
  for i = 1, table.getn(list) do
    local e = list[i]
    if string.lower(e.from) == lf and string.lower(e.to) == lt then
      local en = string.lower(tradeItemName(e.item))
      if ln == "" or en == "" or en == ln then
        found = i
        break
      end
    end
  end
  if not found then return false end
  local e = table.remove(list, found)
  self:CancelScheduledEvent(e.eventId)
  local what = (e.specType == "DE") and "for disenchant" or (e.specType and ("as " .. e.specType) or "")
  self:adminSayLink(string.format("[TRADE COMPLETE] %s gave %s to %s %s - done %.1f min after the award", e.from, e.link or e.item or "the item", e.to, what, (GetTime() - e.time) / 60))
  self:writeDebugLog(string.format("TRADE_DONE | %s -> %s | %s", e.from, e.to, e.item or "?"))
  return true
end

function sepgp:clearPendingTradesFor(name)
  local list = self._pendingTrades or {}
  local ln = string.lower(name or "")
  local n, i = 0, 1
  while i <= table.getn(list) do
    local e = list[i]
    if string.lower(e.from) == ln or string.lower(e.to) == ln then
      table.remove(list, i)
      self:CancelScheduledEvent(e.eventId)
      n = n + 1
    else
      i = i + 1
    end
  end
  return n
end

function sepgp:listPendingTrades()
  local list = self._pendingTrades or {}
  if table.getn(list) == 0 then
    self:defaultPrint("No pending trades.")
    return
  end
  for i = 1, table.getn(list) do
    local e = list[i]
    self:defaultPrint(string.format("Pending: %s -> %s | %s | %.1f min ago", e.from, e.to, e.link or e.item or "?", (GetTime() - e.time) / 60))
  end
end

function sepgp:handleTradeDone(message, sender)
  local _, _, giver, receiver, item = string.find(message, "^TRADEDONE;([^;]+);([^;]+);(.*)$")
  if not (giver and receiver) then return end
  local ls = string.lower(sender or "")
  if ls ~= string.lower(giver) and ls ~= string.lower(receiver) then return end
  self:completePendingTrade(giver, receiver, item)
end

function sepgp:reportTradeDone(giver, receiver, itemLink)
  local name = tradeItemName(itemLink)
  self:completePendingTrade(giver, receiver, name)
  if GetNumRaidMembers() > 0 then
    self:addonMessage(string.format("TRADEDONE;%s;%s;%s", giver, receiver, name), "RAID")
  end
end

-- Watches OUR OWN trades (works for any raider with the addon, not only the officer).
local tradeSnap = { partner = nil, live = nil, final = nil, done = false }

local function tradeTakeSnapshot()
  local snap = { mine = {}, theirs = {} }
  for id = 1, 6 do
    local l = GetTradePlayerItemLink(id)
    if l then table.insert(snap.mine, l) end
    local t = GetTradeTargetItemLink(id)
    if t then table.insert(snap.theirs, t) end
  end
  tradeSnap.live = snap
end

local function tradeOnComplete()
  if tradeSnap.done then return end
  local src = tradeSnap.final or tradeSnap.live
  if (not src) or (not tradeSnap.partner) then return end
  tradeSnap.done = true
  local me = sepgp._playerName
  for i = 1, table.getn(src.mine) do
    sepgp:reportTradeDone(me, tradeSnap.partner, src.mine[i])
  end
  for i = 1, table.getn(src.theirs) do
    sepgp:reportTradeDone(tradeSnap.partner, me, src.theirs[i])
  end
end

local tradeWatcher = CreateFrame("Frame")
tradeWatcher:RegisterEvent("TRADE_SHOW")
tradeWatcher:RegisterEvent("TRADE_ACCEPT_UPDATE")
tradeWatcher:RegisterEvent("TRADE_PLAYER_ITEM_CHANGED")
tradeWatcher:RegisterEvent("TRADE_TARGET_ITEM_CHANGED")
tradeWatcher:RegisterEvent("UI_INFO_MESSAGE")
tradeWatcher:RegisterEvent("CHAT_MSG_SYSTEM")
tradeWatcher:SetScript("OnEvent", function()
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  if event == "TRADE_SHOW" then
    tradeSnap.partner = UnitName("NPC") or UnitName("target")
    tradeSnap.live, tradeSnap.final, tradeSnap.done = nil, nil, false
    tradeTakeSnapshot()
  elseif event == "TRADE_ACCEPT_UPDATE" then
    tradeTakeSnapshot()
    if arg1 == 1 and arg2 == 1 then tradeSnap.final = tradeSnap.live end
  elseif event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED" then
    tradeTakeSnapshot()
  elseif event == "UI_INFO_MESSAGE" or event == "CHAT_MSG_SYSTEM" then
    if arg1 == (ERR_TRADE_COMPLETE or "Trade complete.") then tradeOnComplete() end
  end
end)
-- =================== end trade tracking ===================
