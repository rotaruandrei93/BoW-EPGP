-- bidround.lua
-- A bid round: opening it, collecting bids, the result and the winner.
-- Split out of BoW-EPGP.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")
local shared = sepgp._shared
local hexColorQuality = shared.hexColorQuality

---------
-- Bids
---------
local lootCall = {}
lootCall.whisp = {
  "^(w)[%s%p%c]+.+",".+[%s%p%c]+(w)$",".+[%s%p%c]+(w)[%s%p%c]+.*",".*[%s%p%c]+(w)[%s%p%c]+.+",
  "^(whisper)[%s%p%c]+.+",".+[%s%p%c]+(whisper)$",".+[%s%p%c]+(whisper)[%s%p%c]+.*",".*[%s%p%c]+(whisper)[%s%p%c]+.+",
  ".+[%s%p%c]+(bid)[%s%p%c]*.*",".*[%s%p%c]*(bid)[%s%p%c]+.+"
}
lootCall.ms = {
  ".+(%+).*",".*(%+).+", 
  "^(ms)[%s%p%c]+.+",".+[%s%p%c]+(ms)$",".+[%s%p%c]+(ms)[%s%p%c]+.*",".*[%s%p%c]+(ms)[%s%p%c]+.+", 
  ".+(mainspec).*",".*(mainspec).+"
}
lootCall.os = {
  ".+(%-).*",".*(%-).+", 
  "^(os)[%s%p%c]+.+",".+[%s%p%c]+(os)$",".+[%s%p%c]+(os)[%s%p%c]+.*",".*[%s%p%c]+(os)[%s%p%c]+.+", 
  ".+(offspec).*",".*(offspec).+"
}
lootCall.bs = { -- blacklist
  "^(roll)[%s%p%c]+.+",".+[%s%p%c]+(roll)$",".*[%s%p%c]+(roll)[%s%p%c]+.*"
}
-- Builds and sends the BID;ITEM message for the active round. target = nil
-- broadcasts to the raid; target = a name whispers it to just that raider.
function sepgp:sendBidItem(target)
  local item = self.bid_item
  if not (sepgp._runningBid and not self._bidsLocked and item and item.link) then return end
  local copies = tonumber(item.copies) or 1
  local copiesTxt = (copies > 1) and string.format(" x%d", copies) or ""
  local left = 0
  if self._bidEndsAt then
    left = math.floor(self._bidEndsAt - GetTime())
    if left < 0 then left = 0 end
  end
  local msg = string.format("BID;ITEM;%s;%s;%s;%s;%s;%d;%d",
    item.link, self._playerName, tostring(item.price or "?"),
    (item.name or "") .. copiesTxt, item.linkFull or "", left, self._bidRoundId or 0)
  if target then
    self:addonMessage(msg, "WHISPER", target)
  else
    self:addonMessage(msg, "RAID")
  end
end

-- While bids are open, re-send the item to the raid every few seconds so
-- raiders who missed the first message (dead, zoning, chat throttle during
-- fast listing) still get the bid window. Raiders who already have it ignore
-- the repeat (same round id).
function sepgp:BidResyncTick()
  if not (sepgp._runningBid and not self._bidsLocked and self.bid_item and self.bid_item.link and GetNumRaidMembers() > 0) then
    self:StopBidResync()
    return
  end
  self:sendBidItem(nil)
end

function sepgp:StartBidResync()
  self:StopBidResync()
  self:ScheduleRepeatingEvent("shootyepgpBidResync", self.BidResyncTick, 4, self)
end

function sepgp:StopBidResync()
  if self:IsEventScheduled("shootyepgpBidResync") then
    self:CancelScheduledEvent("shootyepgpBidResync")
  end
end

-- Opens a bidding round for an item (used for new bids AND for Re-bid).
function sepgp:startBidRound(itemString, itemLink, coloredName, gp_cost, copies, isRebid)
  copies = tonumber(copies) or 1
  sepgp.bid_item.link = itemString
  sepgp.bid_item.linkFull = itemLink
  sepgp.bid_item.name = coloredName
  sepgp.bid_item.price = gp_cost
  sepgp.bid_item.off_price = gp_cost and math.floor(gp_cost * sepgp_discount) or nil
  sepgp.bid_item.copies = copies
  sepgp._bidsLocked = false
  self:ScheduleEvent("shootyepgpBidTimeout",self.clearBids,300,self)
  sepgp._runningBid = true
  self:debugPrint("Capturing Bids for 5min.")
  local item_display = sepgp.bid_item.linkFull or sepgp.bid_item.name or "Unknown"
  local copiesTxt = (copies > 1) and string.format(" x%d", copies) or ""
  local verb = isRebid and "Bids reopened" or "Bids open"
  local gp_txt = gp_cost or "?"
  SendChatMessage(string.format("[EPGP] %s: %s%s (GP: %s) - Whisper me MS, FLEX, OS, or TM to bid!", verb, item_display, copiesTxt, tostring(gp_txt)), "RAID_WARNING")
  self:ScheduleEvent("shootyepgpBidMsg2", function()
    SendChatMessage("[EPGP] MS = Main Spec, FLEX = MS but willing to pass, OS = Off Spec, TM = Transmog (0 GP), PASS = withdraw current bid", "RAID")
  end, 1.5)
  self:addonMessage("BID;CLEAR;0", "RAID")
  local bidName = (sepgp.bid_item.name or "") .. copiesTxt
  local bidLink = sepgp.bid_item.linkFull or ""
  local bidDuration = math.floor(tonumber(sepgp_bidtimer or sepgp.VARS.bidtimer) or 0)
  self._bidRoundId = math.floor(GetTime() * 10)
  self._bidEndsAt = (bidDuration > 0) and (GetTime() + bidDuration) or nil
  local item_msg = string.format("BID;ITEM;%s;%s;%s;%s;%s;%d;%d", itemString, self._playerName, tostring(gp_txt), bidName, bidLink, bidDuration, self._bidRoundId)
  self:addonMessage(item_msg, "RAID")
  self:StartBidResync()
  self:ShowBidPopup(itemLink, bidName, gp_txt, self._playerName)
  sepgp_bids:bidCountdown()
end

function sepgp:captureLootCall(text, sender)
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  -- PERF: every path below needs an item link; nearly all raid chat has none.
  if (not text) or (not string.find(text, "|Hitem:", 1, true)) then return end
  -- Skip our own [EPGP] announcements to prevent cascade: our RAID_WARNING
  -- messages contain |Hitem: links which would re-trigger this handler.
  if string.find(text, "^%[EPGP%]") then return end
  -- "Random Rolling [item]" raid warning: the item is being decided by a plain
  -- /roll, not by bids. Remember it so that when the master looter then hands
  -- the item to the roll winner we don't treat it as "no bids -> bank/DE".
  if string.find(string.lower(text), "random%s+roll", 1) and string.find(text, "|Hitem:", 1, true) then
    local _, _, rrLink = string.find(text, "(|c%x+|H[eimt:%d]+|h%[[^%]]+%]|h|r)")
    if rrLink then
      self._randomRollItems = self._randomRollItems or {}
      self._randomRollItems[rrLink] = GetTime()
      self:writeDebugLog("RANDOM_ROLL_ANNOUNCED | " .. tostring(rrLink))
    end
    return
  end
  -- Skip our own Boss Loot list lines ("<item> - GP: 14 (OS: 7)"). They no
  -- longer start with [EPGP], and their " - " dash was being read as an OS
  -- bid call, which opened bids for every item in the list.
  if string.find(text, "GP: %d+ %(OS: %d+%)") then return end
  if not (string.find(text, "|Hitem:", 1, true)) then return end
  local linkstriptext, count = string.gsub(text,"|c%x+|H[eimt:%d]+|h%[[^%]]+%]|h|r"," ; ")
  if count > 1 then return end
  local lowtext = string.lower(linkstriptext)
  local whisperkw_found, mskw_found, oskw_found, link_found, blacklist_found
  for _,f in ipairs(lootCall.bs) do
    blacklist_found = string.find(lowtext,f)
    if (blacklist_found) then return end
  end
  local _, itemLink, itemColor, itemString, itemName
  for _,f in ipairs(lootCall.whisp) do
    whisperkw_found = string.find(lowtext,f)
    if (whisperkw_found) then break end
  end
  for _,f in ipairs(lootCall.ms) do
    mskw_found = string.find(lowtext,f)
    if (mskw_found) then break end
  end
  for _,f in ipairs(lootCall.os) do
    oskw_found = string.find(lowtext,f)
    if (oskw_found) then break end
  end
  if (whisperkw_found) or (mskw_found) or (oskw_found) then
    _,_,itemLink = string.find(text,"(|c%x+|H[eimt:%d]+|h%[[^%]]+%]|h|r)")
    if (itemLink) and (itemLink ~= "") then
      link_found, _, itemColor, itemString, itemName = string.find(itemLink, "^(|c%x+)|H(.+)|h(%[.+%])")
    end
    if (link_found) then
      local quality = hexColorQuality[itemColor] or -1
      local gp_cost = sepgp_prices:GetPrice(itemString, sepgp_progress)
      -- FIX: quest-trophy items like Head of Onyxia (both faction
      -- versions) are below rare quality, so the old "quality >= 3"
      -- check silently blocked bid calls for them even though
      -- prices.lua explicitly prices them for GP bidding. Now the
      -- item is also let through if it has a real GP price, regardless
      -- of its native item quality.
      if (quality >= 3) or (gp_cost and gp_cost > 0) then
        if (IsRaidLeader() or self:lootMaster()) and (sender == self._playerName) then
          -- Multiple copies: put "x2" (or "2x") in the call, e.g.
          -- "[Judgement Legplates] x2 MS/OS". Top N bidders win (MS > FLEX > OS, then PR).
          local copies = 1
          local ctext = " " .. lowtext .. " "
          local _, _, cn = string.find(ctext, "[%s%p]x%s?(%d+)[%s%p]")
          if not cn then _, _, cn = string.find(ctext, "[%s%p](%d+)%s?x[%s%p]") end
          cn = tonumber(cn)
          if cn and cn >= 1 and cn <= 5 then
            copies = cn   -- typed x1..x5 always wins
          else
            -- automatic: count how many of this item are in the open loot window
            local _, _, wantId = string.find(itemString, "item:(%d+)")
            local n = GetNumLootItems and GetNumLootItems() or 0
            local found = 0
            if wantId then
              for i = 1, n do
                local l = GetLootSlotLink(i)
                if l then
                  local _, _, id = string.find(l, "item:(%d+)")
                  if id == wantId then found = found + 1 end
                end
              end
            end
            if found >= 2 then copies = math.min(found, 5) end
          end
          self:clearBids(true)
          self:startBidRound(itemString, itemLink, string.format("%s%s|r",itemColor,itemName), gp_cost, copies, false)
        end
        self:bidPrint(itemLink,sender,mskw_found,oskw_found,whisperkw_found)
      end
    end
  end
end

-- Bid keyword matching: exact match only after stripping spaces and lowercasing.
-- Case insensitive, space tolerant (e.g., "M S" or " ms " both match "ms").
-- Only these exact keywords register: ms, os, tm, flex, pass. All else silently ignored.
local function parseBidKeyword(text)
  if not text then return nil end
  local stripped = string.gsub(string.lower(text), "%s", "")
  if stripped == "ms" or stripped == "need" then return "ms"
  elseif stripped == "flex" then return "flex"
  elseif stripped == "os" or stripped == "greed" then return "os"
  elseif stripped == "tm" or stripped == "transmog" then return "tm"
  elseif stripped == "pass" then return "pass"
  else return nil end
end
sepgp._parseBidKeyword = parseBidKeyword -- testmode.lua
function sepgp:captureBid(text, sender)
  if sepgp.IsSoftResMode and sepgp:IsSoftResMode() then return end -- loot is rolled for (rolls.lua)
  if not (sepgp._runningBid) then return end
  if sepgp._bidsLocked then return end -- countdown over, waiting for Award / Re-bid
  if not (IsRaidLeader() or self:lootMaster()) then return end
  if not sepgp.bid_item.link then return end

  local keyword = parseBidKeyword(text)
  if not keyword then return end -- silently ignore non-bid whispers

  -- Handle PASS: remove sender from all bid lists
  if keyword == "pass" then
    local function removeBid(list)
      for i = table.getn(list), 1, -1 do
        if list[i][1] == sender then
          table.remove(list, i)
        end
      end
    end
    removeBid(sepgp.bids_main)
    removeBid(sepgp.bids_flex)
    removeBid(sepgp.bids_off)
    removeBid(sepgp.bids_tm)
    sepgp._bidsBlacklist[sender] = nil -- allow re-bidding after pass
    self:addonMessage(string.format("BID;PASS;%s", sender), "RAID")
    self:UpdateBidPopupList()
    return
  end

  if not self:inRaid(sender) then return end
  if sepgp._bidsBlacklist[sender] ~= nil then return end -- already bid

  -- Handle TM: just name and class, no PR needed
  if keyword == "tm" then
    local class = self:bidderClass(sender)
    if class then
      sepgp._bidsBlacklist[sender] = true
      table.insert(sepgp.bids_tm, {sender, class})
      self:addonMessage(string.format("BID;TM;%s;%s", sender, class), "RAID")
      self:UpdateBidPopupList()
    end
    return
  end

  -- MS, FLEX, OS: need PR data
  local idx, g_name = self:guildIndex(sender)
  if idx and g_name == sender then
    local _, _, _, _, class = GetGuildRosterInfo(idx)
    local officernote = self:currentOfficerNote(idx)
    local ep = (self:get_ep_v3(sender, officernote) or 0)
    local gp = (self:get_gp_v3(sender, officernote) or sepgp.VARS.basegp)
    local main_name
    if (sepgp_altspool) then
      local main, main_class, main_rank, main_offnote = self:parseAlt(sender, officernote)
      if (main) then
        ep = (self:get_ep_v3(main) or 0)
        gp = (self:get_gp_v3(main) or sepgp.VARS.basegp)
        main_name = main
      end
    end
    self:recordBid(keyword, sender, class, ep, gp, main_name)
    return
  end

  -- sender isn't a direct guild member; check if they're a registered
  -- external main (their EPGP lives on a banker alt inside this guild)
  local ext_alt, ext_class = self:resolveExternalMain(sender)
  if (ext_alt) then
    local ep = (self:get_ep_v3(ext_alt) or 0)
    local gp = (self:get_gp_v3(ext_alt) or sepgp.VARS.basegp)
    self:recordBid(keyword, sender, ext_class, ep, gp)
  end
end

-- Class of a bidder: guild member, or external main (banker alt's class).
function sepgp:bidderClass(name)
  local idx, g_name = self:guildIndex(name)
  if idx and g_name == name then
    local _, _, _, _, class = GetGuildRosterInfo(idx)
    return class
  end
  local ext_alt, ext_class = self:resolveExternalMain(name)
  if ext_alt then return ext_class end
end

-- Store an MS/FLEX/OS bid and tell the raid (other clients fill their bid
-- windows from this). main_name is set for an alt bidding on its main's EPGP.
local bidSpecs = { ms = { "bids_main", "MS" }, flex = { "bids_flex", "FLEX" }, os = { "bids_off", "OS" } }
function sepgp:recordBid(keyword, name, class, ep, gp, main_name)
  local spec = bidSpecs[keyword]
  if not spec then return end
  sepgp._bidsBlacklist[name] = true
  local pr = ep / gp
  local entry = { name, class, ep, gp, pr }
  if main_name then entry[6] = main_name end
  table.insert(sepgp[spec[1]], entry)
  local msg = string.format("BID;%s;%s;%s;%d;%d;%.2f", spec[2], name, tostring(class), ep, gp, pr)
  if main_name then msg = msg .. ";" .. main_name end
  self:addonMessage(msg, "RAID")
  self:UpdateBidPopupList()
end

-- Tell every raider's client to close the bid popup. Only the client that
-- ran the bid (master looter / raid leader) broadcasts; receivers handle
-- BID;CLEAR in handleBidSync (HideBidPopup + wipe local bid state).
function sepgp:broadcastBidClear()
  if GetNumRaidMembers() > 0 and (IsRaidLeader() or self:lootMaster()) then
    self:addonMessage("BID;CLEAR;0", "RAID")
  end
end

function sepgp:clearBids(reset)
  if reset~=nil then
    self:debugPrint(L["Clearing old Bids"])
  end
  -- Feature 2: Announce bid results before clearing (only if we have bids and are master looter)
  if (IsRaidLeader() or self:lootMaster()) then
    self:announceBidResults()
  end
  sepgp.bid_item = {}
  sepgp.bids_main = {}
  sepgp.bids_flex = {}
  sepgp.bids_off = {}
  sepgp.bids_tm = {}
  -- Clear TM roll state so the next bid item gets a fresh roll
  sepgp.tm_winner = nil
  sepgp.tm_winner2 = nil
  sepgp.tm_roll_id = nil
  sepgp._bidsBlacklist = {}
  if self:IsEventScheduled("shootyepgpBidTimeout") then
    self:CancelScheduledEvent("shootyepgpBidTimeout")
  end
  sepgp._runningBid = false
  sepgp._bidsLocked = false
  sepgp._awaitingAward = nil
  self:StopBidResync()
  if self.HideAwardWindow then self:HideAwardWindow() end
  sepgp_bids._counterText = ""
  self:UpdateBidPopupList()
  self:HideBidPopup()
  self:broadcastBidClear()
end

-- /bowepgp bids: local-only status printout for the ML. The old bids window
-- showed this live in a Tablet frame; now everything below already gets
-- broadcast to raid chat as it happens (bid announcements, countdown ticks,
-- winner announcement), so this is just a manual "where do things stand
-- right now" check that only the caller sees.
function sepgp:printBidStatus()
  if not (sepgp.bid_item and (sepgp.bid_item.link or sepgp.bid_item.name)) then
    self:defaultPrint("No active bid.")
    return
  end
  self:defaultPrint(string.format("Current bid: %s (GP: %s)", sepgp.bid_item.linkFull or sepgp.bid_item.name or "?", tostring(sepgp.bid_item.price or "?")))
  local function listBids(label, list)
    if table.getn(list) == 0 then return end
    local names = {}
    for i = 1, table.getn(list) do
      table.insert(names, list[i][1])
    end
    self:defaultPrint(string.format("%s: %s", label, table.concat(names, ", ")))
  end
  listBids("MS", sepgp.bids_main)
  listBids("FLEX", sepgp.bids_flex)
  listBids("OS", sepgp.bids_off)
  listBids("TM", sepgp.bids_tm)
  if table.getn(sepgp.bids_main) == 0 and table.getn(sepgp.bids_flex) == 0 and table.getn(sepgp.bids_off) == 0 and table.getn(sepgp.bids_tm) == 0 then
    self:defaultPrint("No bids yet.")
  end
end

-- Order of bids within one spec (entries are {name, class, ep, gp, pr, ...}).
-- Same rule as the standings window: when a Minimum EP is set, bidders who
-- reach it always rank above those who don't; then highest PR; then name,
-- so ties are resolved the same way on every client.
function sepgp.bidSort(a, b)
  local minep = tonumber(sepgp_minep) or 0
  if minep > 0 then
    local a_over = (tonumber(a[3]) or 0) >= minep
    local b_over = (tonumber(b[3]) or 0) >= minep
    if a_over ~= b_over then return a_over end
  end
  local pa, pb = tonumber(a[5]) or 0, tonumber(b[5]) or 0
  if pa ~= pb then return pa > pb end
  return tostring(a[1]) < tostring(b[1])
end

---------------------------------
-- Feature 2: Bid Results Announce
---------------------------------
function sepgp:announceBidResults()
  local has_ms = table.getn(sepgp.bids_main) > 0
  local has_flex = table.getn(sepgp.bids_flex) > 0
  local has_os = table.getn(sepgp.bids_off) > 0
  local has_tm = table.getn(sepgp.bids_tm) > 0
  if (not has_ms) and (not has_flex) and (not has_os) and (not has_tm) then return end

  -- Sort bids by PR descending before announcing
  local pr_sort = sepgp.bidSort

  -- One line per spec, "Name (PR)" highest first, split to fit chat.
  local function announceSpec(list, label)
    if table.getn(list) == 0 then return end
    table.sort(list, pr_sort)
    local head = "[EPGP] " .. label .. " Bids: "
    local line = head
    for i = 1, table.getn(list) do
      local part = string.format("%s (%.2f)", list[i][1], list[i][5])
      if line == head then
        line = line .. part
      elseif string.len(line) + 2 + string.len(part) > 240 then
        self:widestAudience(line)
        line = "[EPGP] " .. label .. " Bids (cont): " .. part
      else
        line = line .. ", " .. part
      end
    end
    self:widestAudience(line)
  end
  announceSpec(sepgp.bids_main, "MS")
  announceSpec(sepgp.bids_flex, "FLEX")
  announceSpec(sepgp.bids_off, "OS")

  -- TM roll (if any TM bids). 2026-04-06: Now uses shared rollTmWinners()
  -- helper. Previously this function had its own math.random calls separate
  -- from rollAndAnnounceTM and analyzeLootResolution.
  if has_tm then
    local tm_count = table.getn(sepgp.bids_tm)

    -- Get the (possibly already-rolled) winners from the shared helper.
    self:rollTmWinners()

    local tm_names = {}
    for i = 1, tm_count do
      table.insert(tm_names, string.format("[%d]:%s", i, sepgp.bids_tm[i][1]))
    end
    self:widestAudience("[EPGP] TM Bidders: " .. table.concat(tm_names, ", "))

    if tm_count == 1 then
      self:widestAudience(string.format("[EPGP] Transmog: %s wins (auto-win, 1 bidder) - %s", sepgp.tm_winner, (sepgp.bid_item and sepgp.bid_item.linkFull) or "item"))
    else
      -- Show assignments so raid can see who is what number
      local assignMsg = "[EPGP] TM Roll: "
      for i = 1, tm_count do
        if i > 1 then assignMsg = assignMsg .. ", " end
        assignMsg = assignMsg .. string.format("%s=#%d", sepgp.bids_tm[i][1], i)
      end
      self:widestAudience(assignMsg)
      -- Find tm_winner's position in bids_tm so the announcement matches reality
      local roll1Idx, roll2Idx
      for i = 1, tm_count do
        if sepgp.bids_tm[i][1] == sepgp.tm_winner then roll1Idx = i; break end
      end
      self:widestAudience(string.format("[EPGP] Rolling 1-%d ... result: %d -> %s wins TM#1", tm_count, roll1Idx or 0, sepgp.tm_winner))
      if sepgp.tm_winner2 then
        local remCount = tm_count - 1
        local pos = 0
        for i = 1, tm_count do
          if i ~= roll1Idx then
            pos = pos + 1
            if sepgp.bids_tm[i][1] == sepgp.tm_winner2 then roll2Idx = pos; break end
          end
        end
        self:widestAudience(string.format("[EPGP] Rolling 1-%d (remaining) ... result: %d -> %s wins TM#2", remCount, roll2Idx or 0, sepgp.tm_winner2))
      end
      self:widestAudience(string.format("[EPGP] Transmog winners: TM#1 %s, TM#2 %s - 0 GP - %s", sepgp.tm_winner, sepgp.tm_winner2 or "none", (sepgp.bid_item and sepgp.bid_item.linkFull) or "item"))
    end
  end
end

----------------------------------------------
-- Winner announcement (single player to /raid)
----------------------------------------------
-- Name of the character whose officer note holds playerName's EPGP: the
-- in-guild banker alt for an external main, then the main when alts share
-- their main's pool. Same resolution order as givename_ep / givename_gp.
-- Second return: the main's name when name is an alt using the main's pool.
function sepgp:epgpHolder(name)
  local ext_alt = self:resolveExternalMain(name)
  if ext_alt then name = ext_alt end
  if (sepgp_altspool) then
    local main = self:parseAlt(name)
    if main then return main, (not ext_alt) and main or nil end
  end
  return name
end

-- ItemDisplayName parameter replaces bid_item global lookup.
-- gpCharged (optional): the GP just awarded/charged for this item; when given,
-- it is shown in the raid announcement.
function sepgp:announceWinner(playerName, specType, itemDisplayName, gpCharged)
  if not UnitInRaid("player") then return end
  local holder, main = self:epgpHolder(playerName)
  local ep = self:get_ep_v3(holder) or 0
  local gp = self:get_gp_v3(holder) or sepgp.VARS.basegp
  local pr = ep / gp
  -- Use passed itemDisplayName (now expected to be the real |Hitem:..|h
  -- link, not the color-only extractItemName output), fall back to
  -- bid_item.linkFull (also a real link) and only then the non-clickable
  -- bid_item.name as a last resort.
  local itemName = ""
  if itemDisplayName and itemDisplayName ~= "" then
    itemName = " " .. itemDisplayName
  elseif sepgp.bid_item and sepgp.bid_item.linkFull and sepgp.bid_item.linkFull ~= "" then
    itemName = " " .. sepgp.bid_item.linkFull
  elseif sepgp.bid_item and sepgp.bid_item.name and sepgp.bid_item.name ~= "" then
    itemName = " " .. sepgp.bid_item.name
  end
  -- Colored/bracketed item name (from extractItemName) is kept as-is now,
  -- so the item shows highlighted in raid chat just like the TRADE ALERT
  -- and bid-open messages do -- previously this stripped the color codes
  -- right before sending, so only this message came out plain.
  local gpText = ""
  local gpNum = tonumber(gpCharged)
  if gpNum then
    gpText = string.format(" - Awarded %d GP", gpNum)
  end
  -- an alt on its main's points is shown as Main(Alt)
  local shownName = main and main ~= playerName and string.format("%s(%s)", main, playerName) or playerName
  local msg = string.format("[EPGP] %s won%s (%s)%s - PR: %.2f (EP: %d / GP: %d)", shownName, itemName, specType, gpText, pr, ep, gp)
  SendChatMessage(msg, "RAID")
  sepgp:writeDebugLog(string.format("ANNOUNCE | %s won%s (%s) GP=%s PR=%.2f", playerName, itemName, specType, tostring(gpNum), pr))
end

-- Clear bids without announcing results (used after GP is awarded and winner announced)
function sepgp:clearBidsQuiet()
  sepgp.bid_item = {}
  sepgp.bids_main = {}
  sepgp.bids_flex = {}
  sepgp.bids_off = {}
  sepgp.bids_tm = {}
  sepgp._awardPick = nil
  -- Clear TM roll state so the next bid item gets a fresh roll
  sepgp.tm_winner = nil
  sepgp.tm_winner2 = nil
  sepgp.tm_roll_id = nil
  sepgp._bidsBlacklist = {}
  if self:IsEventScheduled("shootyepgpBidTimeout") then
    self:CancelScheduledEvent("shootyepgpBidTimeout")
  end
  sepgp._runningBid = false
  sepgp._bidsLocked = false
  sepgp._awaitingAward = nil
  self:StopBidResync()
  if self.HideAwardWindow then self:HideAwardWindow() end
  sepgp_bids._counterText = ""
  self:HideBidPopup()
  self:broadcastBidClear()
end
