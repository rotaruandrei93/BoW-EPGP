-- lootwindow.lua
-- BoW-EPGP's own loot window: shown in place of the game's (or pfUI's) when
-- a corpse is opened in a master-loot raid. Off in Settings > Bid window.
--
-- Master looter, EPGP raids: each item with its GP, bind, who wants it
-- (wishlists, the best PR among them), Call bids / Give, the bidding
-- countdown, and who it went to. Call bids on all calls them one after
-- another (the next once the last is given); Bank / D/E the rest.
-- Master looter, soft-reserve raids: who soft-reserved it (or HR / free
-- roll), Roll / Give (Give lists the soft-reservers first, and Raid roll),
-- the roll's countdown and its winner, with Award.
-- Raiders: the price and their PR after it, where they'd stand, their
-- wishlist and soft-reserves picked out, and what's going on with each item.
-- Greens, coins and mats: rows of their own, in the corpse's order, each
-- with Take (and Give for the master looter); Take the Rest takes them all.
-- Alt+click an item calls for bids as before; Shift+click links it, Ctrl+
-- click tries it on (the row's tooltip says so).
-- WoW 1.12 / Lua 5.0 compatible.

local LW = {}
sepgp_lootWin = LW

local W, PAD, ROW_H, ROW_S, MAXROWS, HEAD = 430, 10, 46, 42, 18, 34
local QC = { [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 },
  { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 }, { 0.9, 0.8, 0.5 } }

local function pref(k) return sepgp_anim and sepgp_anim:Pref(k) end
local function me() return sepgp._playerName or UnitName("player") end
local function say(msg) sepgp:defaultPrint(msg) end
local function itemString(link)
  local _, _, s = string.find(link or "", "|H(item:[%-%d:]+)|h")
  return s
end
local function itemId(link)
  local _, _, id = string.find(link or "", "item:(%d+)")
  return tonumber(id)
end
local function sameItem(a, b)
  local x, y = itemId(a), itemId(b)
  return x and y and x == y
end
local function nameOf(link)
  local _, _, n = string.find(link or "", "|h%[(.-)%]|h")
  return n or link or "?"
end
local function quality(q) return QC[q or 1] or QC[1] end
local function hex(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-- master loot in a raid: the window takes over (the game's stays for the rest)
function LW:Wanted()
  if pref("lootWindow") == false then return false end
  if GetNumRaidMembers() == 0 then return false end
  local method = GetLootMethod and GetLootMethod()
  return method == "master"
end
function LW:Active() return self.frame and self.frame:IsShown() and true or false end
local function isML() return (LW.preview or sepgp:lootMaster()) and true or false end
local function softRes() return sepgp.IsSoftResMode and sepgp:IsSoftResMode() end

---------------------------------------------------------------------------
-- What's in the corpse
---------------------------------------------------------------------------
-- the bid line: the items handed out with bids or rolls (the rest is
-- "below the bid line": greens, mats, coins)
local function big(link, q)
  if softRes() then
    local threshold = (GetLootThreshold and GetLootThreshold()) or 2
    return (q or 0) >= threshold or table.getn(sepgp_softresMod:For(link)) > 0
  end
  return (q or 0) >= 3
end

-- one for everyone in the raid, turned in for reputation: Qiraji Lord's
-- Insignia, Ancient Qiraji Artifact. Never bid on, rolled for or assigned
-- (the game refuses to hand them out as master loot): each clicks their own.
local ONE_EACH = { [21229] = true, [21230] = true }
local function oneEach(link) return ONE_EACH[tonumber(itemId(link) or 0) or 0] or false end
LW.oneEach = oneEach

-- a quest item
local function questItem(link)
  if oneEach(link) then return true end
  -- (1.12: name, link, quality, min level, type, sub-type, ...)
  local _, _, _, _, kind = GetItemInfo(itemString(link) or link or "")
  return kind ~= nil and (kind == "Quest" or kind == QUEST)
end
-- can a raider (not the master looter) click it off the corpse? Coins,
-- anything under the loot threshold, and quest items (each gets their own)
local function raiderTakes(link, q, coin)
  if coin then return true end
  if not link then return false end
  local threshold = (GetLootThreshold and GetLootThreshold()) or 2
  return (q or 0) < threshold or questItem(link)
end
LW.raiderTakes = raiderTakes

-- a line in the debug log (the problem report shows the last ones): what
-- Take all did with each slot, so a corpse that wouldn't loot can be told
local function trace(fmt, a1, a2, a3, a4, a5)
  if sepgp and sepgp.writeDebugLog then
    pcall(function() sepgp:writeDebugLog("LOOTWIN | " .. string.format(fmt, a1, a2, a3, a4, a5)) end)
  end
end
local function nameOfLink(link)
  local _, _, n = string.find(link or "", "%[(.-)%]")
  return n or "?"
end

-- snapshot when it opens; a slot handed out stays listed, greyed, with who got it
-- (a raider's quest items go below the bid line, with Take all)
function LW:Read()
  local items, small = {}, {}
  local n = GetNumLootItems() or 0
  for slot = 1, n do
    local tex, name, qty, q = GetLootSlotInfo(slot)
    local link = GetLootSlotLink(slot)
    local coin = LootSlotIsCoin and LootSlotIsCoin(slot)
    if coin then
      table.insert(small, { slot = slot, text = string.gsub(name or "", "\n", " "), coin = true })
    elseif link and LootSlotIsItem(slot) then
      local e = { slot = slot, link = link, tex = tex, qty = qty or 1, quality = q }
      if big(link, q) and not oneEach(link) and (isML() or not questItem(link)) then table.insert(items, e) else table.insert(small, e) end
    end
  end
  return items, small
end

-- still in its slot?
local function present(e)
  if LW.preview then return not e.gone end
  if e.coin then return LootSlotIsCoin and LootSlotIsCoin(e.slot) end
  local l = GetLootSlotLink(e.slot)
  return l and sameItem(l, e.link) and LootSlotIsItem(e.slot)
end

---------------------------------------------------------------------------
-- Who wants it, prices, PR
---------------------------------------------------------------------------
local function pr(name)
  local holder = sepgp.epgpHolder and sepgp:epgpHolder(name) or name
  local ep, gp = sepgp:get_ep_v3(holder), sepgp:get_gp_v3(holder)
  if not (ep and gp) then return nil, nil, nil end
  return ep / math.max(gp, sepgp.VARS.basegp, 1), ep, gp
end
local function price(link)
  local s = itemString(link)
  local p = s and sepgp_prices and sepgp_prices:GetPrice(s, sepgp_progress)
  if not p or p <= 0 then return nil end
  return p, math.floor(p * (sepgp_discount or 0.25))
end
-- raiders who shared this item on their wishlist (and are in the raid)
local function wishers(link)
  local Wm, id, out = sepgp_wishMod, itemId(link), {}
  if not (Wm and Wm.raid and id) then return out end
  local inRaid = {}
  for i = 1, GetNumRaidMembers() do
    local n = GetRaidRosterInfo(i)
    if n then inRaid[n] = true end
  end
  for name, ids in pairs(Wm.raid) do
    if inRaid[name] and ids[id] then table.insert(out, { name = name, pr = pr(name) }) end
  end
  table.sort(out, function(a, b) return (a.pr or 0) > (b.pr or 0) end)
  return out
end
local function candidates()
  local out = {}
  for i = 1, 40 do
    local n = GetMasterLootCandidate(i)
    if n then out[n] = i end
  end
  return out
end

-- You are the master looter, but the game takes nobody for this corpse's
-- loot: the server treats the kill as group loot whatever the raid's setting
-- says. Nothing on it can be assigned; it can only be clicked off.
-- (the list can come a moment after the window opens)
function LW:Unassignable()
  if self.preview or not sepgp:lootMaster() or not self.openedAt then return false end
  if GetTime() - self.openedAt < 1.5 then return false end
  return next(candidates()) == nil
end
local NO_MASTER = "the game treats this corpse as group loot, though master loot is on: nothing on it can be assigned."

-- the banker and the first disenchanter (/banker, /deadd), if set
local function bankName() return sepgp.GetBanker and sepgp:GetBanker() or nil end
local function deName() return sepgp.GetDisenchanter and sepgp:GetDisenchanter() or nil end
-- who gets what nobody wants: kind "bank" or "de" first, else the other
local function sendTarget(kind)
  if kind == "bank" then
    if bankName() then return bankName(), "bank" end
    if deName() then return deName(), "de" end
  else
    if deName() then return deName(), "de" end
    if bankName() then return bankName(), "bank" end
  end
end
LW.SendTarget = sendTarget

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
function LW:CallBids(e)
  if not (e and present(e)) then return end
  sepgp:widestAudience(string.format("Whisper %s MS, FLEX, OS, or TM for %s", me(), e.link))
  self.called[e.slot] = true
  self:Refresh()
end

function LW:Give(e, name)
  if not (e and present(e)) then return end
  local i = candidates()[name]
  if not i and self:Unassignable() then
    say("Not given: " .. NO_MASTER .. " " .. name .. " can open it and click the item.") return
  end
  if not i then say(name .. " can't receive loot (not in range, or not eligible). Trade it after.") return end
  self.givenTo = self.givenTo or {}
  self.givenTo[e.slot] = name
  GiveMasterLoot(e.slot, i)
  -- a roll's result: that copy is given (soft-reserve)
  local R = sepgp_rollsMod
  if R and R.Given then R:Given(name, e.link) end
  self:Refresh()
end

function LW:Roll(e)
  local R = sepgp_rollsMod
  if not (R and e and present(e)) then return end
  self.called[e.slot] = true
  R:Start({ link = e.link, slot = e.slot })
  R:ShowWindow(R:LootItems())
  self:Refresh()
end

-- the menu of who to give it to: who wants it (soft-reservers, wishlists),
-- the banker / disenchanter, then the whole raid in columns
function LW:GiveMenu(owner, e)
  local items, cand, seen = {}, candidates(), {}
  local function add(name, right)
    if seen[name] or not cand[name] then return end
    seen[name] = true
    table.insert(items, { text = name .. (right and ("  |cffa8a8a8" .. right .. "|r") or ""),
      func = function() LW:Give(e, name) end })
  end
  if softRes() then
    local R = sepgp_rollsMod
    -- a finished roll on it: its winners, then the others who rolled
    local winners, rolled
    if R and R.GiveChoices then winners, rolled = R:GiveChoices(e.link) end
    if winners and table.getn(winners) > 0 then
      table.insert(items, { text = "Won the roll", title = true })
      for _, x in ipairs(winners) do add(x[1], x[2]) end
    end
    if rolled and table.getn(rolled) > 0 then
      table.insert(items, { text = "Rolled", title = true })
      for _, x in ipairs(rolled) do add(x[1], x[2]) end
    end
    if R then table.insert(items, { text = "Raid roll", func = function() R:RaidRoll({ link = e.link, slot = e.slot }) end }) end
    local sr = sepgp_softresMod:For(e.link)
    if table.getn(sr) > 0 then
      table.insert(items, { text = "Soft-reserved", title = true })
      for _, r in ipairs(sr) do add(r.name, "SR") end
    end
  else
    local w = wishers(e.link)
    if table.getn(w) > 0 then
      table.insert(items, { text = "Wants it", title = true })
      for _, x in ipairs(w) do add(x.name, x.pr and string.format("PR %.2f", x.pr) or nil) end
    end
  end
  local bank, de = bankName(), deName()
  if (bank and cand[bank] and not seen[bank]) or (de and cand[de] and not seen[de]) then
    table.insert(items, { text = "Bank / D/E", title = true })
    if bank then add(bank, "bank") end
    if de then add(de, "D/E") end
  end
  local names = {}
  for n in pairs(cand) do if not seen[n] then table.insert(names, n) end end
  table.sort(names)
  local per = 12
  for i, n in ipairs(names) do
    if math.mod(i - 1, per) == 0 then
      table.insert(items, { text = i == 1 and "Raid" or " ", title = true, newColumn = (i > 1) or (table.getn(items) >= per) })
    end
    add(n)
  end
  if table.getn(items) == 0 then table.insert(items, { text = "Nobody can receive it", title = true }) end
  sepgp_ui:OpenMenu(owner, items, 160)
end

-- "D/E: Bob · Bank: Alice", a saved one who isn't in the group marked
function LW:RolesText()
  local function one(label, saved, here)
    if not saved then return label .. ": |cff808080none|r" end
    if not here then return label .. ": |cff808080" .. saved .. "|r |cffff6a6a(not in the group)|r" end
    return label .. ": |cffffffff" .. saved .. "|r"
  end
  local de = sepgp.GetDisenchanter and sepgp:GetDisenchanter(true)
  local bank = sepgp.GetBanker and sepgp:GetBanker(true)
  return one("D/E", de, de and sepgp:InMyGroup(de)) .. "  ·  " .. one("Bank", bank, bank and sepgp:InMyGroup(bank))
    .. "  |cff606060(set them in \"...\")|r"
end

-- starts the bids (EPGP) or the roll (soft-reserve) on one item
function LW:Start(e)
  if softRes() then self:Roll(e) else self:CallBids(e) end
end
-- the busy part: bids or a roll running
local function busy()
  if softRes() then
    local R = sepgp_rollsMod
    return R and R.cur and R.cur.rolling
  end
  return sepgp.BidTimerLeft and sepgp:BidTimerLeft()
end
-- calls bids (rolls) on each item still there, one after another: the next
-- once the one before is given. Hard-reserved items are skipped.
function LW:CallAll()
  if self.queue then self.queue = nil self.queueOn = nil self:Refresh() return end
  local q = {}
  for _, e in ipairs(self.items or {}) do
    local hr = softRes() and sepgp_softresMod:IsHardReserved(e.link)
    if present(e) and not self.called[e.slot] and not hr then table.insert(q, e) end
  end
  if table.getn(q) == 0 or busy() then return end
  self.queue = q
  local first = table.remove(q, 1)
  self.queueOn = first
  self:Start(first)
end

function LW:QueueTick()
  local q = self.queue
  if not q then return end
  -- the one being bid on: given (gone from its slot) -> the next
  local cur = self.queueOn
  if cur and present(cur) then return end
  if busy() then return end
  -- (given some other way meanwhile: skipped)
  while q[1] and not present(q[1]) do table.remove(q, 1) end
  if table.getn(q) == 0 then self.queue = nil self.queueOn = nil self:Refresh() return end
  local nextE = table.remove(q, 1)
  self.queueOn = nextE
  self:Start(nextE)
end

-- Master loot: an item at or above the loot threshold (green by default)
-- can't be clicked off the corpse, even by the master looter, so it goes to
-- them as an assignment; coins and anything below, a plain loot click. A
-- bind-on-pickup item among them is confirmed: you asked to take it.
function LW:TakeAll()
  local ok, err = pcall(function() LW:TakeAllNow() end)
  if not ok then say("Take all failed: " .. tostring(err)) end
  self:Refresh()
end
-- (reads the corpse as it is now: slots move as things are looted)
function LW:TakeAllNow()
  local threshold = (GetLootThreshold and GetLootThreshold()) or 2
  local ml = isML()
  local mine = ml and candidates()[me()]
  self.taking = {}
  self.givenTo = self.givenTo or {}
  local blocked, sent = 0, 0
  trace("take all: %s, %d slots, threshold %d", ml and "master looter" or "raider", GetNumLootItems() or 0, threshold)
  for slot = (GetNumLootItems() or 0), 1, -1 do
    local r = self:TakeSlot(slot, ml, mine, threshold)
    if r == "sent" then sent = sent + 1 elseif r == "blocked" then blocked = blocked + 1 end
  end
  if blocked > 0 then say("You can't receive master loot here (not eligible); " .. blocked .. " item(s) left.") end
  if sent == 0 and blocked == 0 then say(ml and "Take all: nothing below the bid line to take." or "Take all: nothing here you can take; the master looter hands out the rest.") end
  -- check in a moment: anything the game wouldn't hand over, the game's window does
  if sent > 0 then self.takeCheck = GetTime() + 1.2 end
end
-- one slot, as Take all takes it: "sent", "blocked" (master loot that can't
-- come to me) or nil (not one to take)
function LW:TakeSlot(slot, ml, mine, threshold)
  local tex, _, _, q = GetLootSlotInfo(slot)
  local link = GetLootSlotLink(slot)
  local coin = (LootSlotIsCoin and LootSlotIsCoin(slot)) or (tex and not link)
  trace("slot %d: %s q%s%s", slot, coin and "coins" or nameOfLink(link), tostring(q), (link and questItem(link)) and " quest" or "")
  if not ml then
    -- a raider: what the game lets them take (the rest is the master looter's)
    if raiderTakes(link, q, coin) then
      self.taking[slot] = GetTime()
      LootSlot(slot)
      return "sent"
    end
  elseif coin or (link and (oneEach(link) or not big(link, q))) then
    if not coin and not oneEach(link) and (q or 0) >= threshold and not self:Unassignable() then
      if mine then
        self.givenTo[slot] = me()
        GiveMasterLoot(slot, mine)
      else
        return "blocked"
      end
    else
      self.taking[slot] = GetTime()
      LootSlot(slot)
    end
    return "sent"
  end
end
-- Take on one row: that slot alone, as Take all would take it
function LW:TakeOne(e)
  if not (e and present(e)) then return end
  local ml = isML()
  self.taking = self.taking or {}
  self.givenTo = self.givenTo or {}
  local r = self:TakeSlot(e.slot, ml, ml and candidates()[me()], (GetLootThreshold and GetLootThreshold()) or 2)
  if r == "blocked" then say("You can't receive master loot here (not eligible).") end
  if r == "sent" then self.takeCheck = GetTime() + 1.2 end
  self:Refresh()
end
-- an item to hand out, clicked off a corpse that can't be assigned from. (A
-- bind-on-pickup one: the game asks, and that is left to you.)
function LW:Click(e)
  if not (e and present(e)) then return end
  trace("clicked: slot %d %s", e.slot, nameOfLink(e.link))
  LootSlot(e.slot)
end
-- how many rows Take the Rest would take
function LW:TakeCount()
  local n, ml = 0, isML()
  for _, e in ipairs(self.small or {}) do
    if present(e) and (ml or e.coin or raiderTakes(e.link, e.quality, e.coin)) then n = n + 1 end
  end
  return n
end
-- some things the game refuses to loot from an addon's click; show its own
-- window so they can be clicked off by hand
function LW:CheckTaken()
  self.takeCheck = nil
  if not (self.small and self.frame and self.frame:IsShown()) then return end
  local left = 0
  for slot = 1, (GetNumLootItems() or 0) do
    local tex, _, _, q = GetLootSlotInfo(slot)
    local link = GetLootSlotLink(slot)
    local coin = (LootSlotIsCoin and LootSlotIsCoin(slot)) or (tex and not link)
    if isML() then
      if coin or (link and (oneEach(link) or not big(link, q))) then left = left + 1 end
    elseif raiderTakes(link, q, coin) then
      left = left + 1
    end
    if left > 0 and (coin or link) then trace("kept by the game: slot %d %s q%s", slot, coin and "coins" or nameOfLink(link), tostring(q)) end
  end
  if left == 0 then return end
  self.gameWindow = true
  self.hideAgain = nil
  if LootFrame then
    -- the game sets its page when it opens the loot itself; with ours open
    -- it never did, and its window breaks on it (LootFrame.lua:166)
    if not LootFrame.page then LootFrame.page = 1 end
    LootFrame.numLootItems = GetNumLootItems() or 0
    if ShowUIPanel then pcall(ShowUIPanel, LootFrame) end
    if not LootFrame:IsShown() then LootFrame:Show() end
    if LootFrame_Update then pcall(LootFrame_Update) end
  end
  say("Take all: the game kept " .. left .. " thing(s) on the corpse; its loot window is open, click them there.")
end
function LW:OnBindConfirm(slot)
  local t = self.taking and self.taking[slot]
  trace("bind on pickup asked: slot %s, %s", tostring(slot), (t and GetTime() - t < 5) and "confirmed" or "left to you")
  if t and GetTime() - t < 5 then
    self.taking[slot] = nil
    -- (a client without ConfirmLootSlot: a second click is the yes)
    local yes = ConfirmLootSlot or LootSlot
    yes(slot)
    if StaticPopup_Hide then StaticPopup_Hide("LOOT_BIND") end
  end
end

StaticPopupDialogs["SEPGP_LOOTWIN_BANK_REST"] = {
  text = "Give %s to %s?",
  button1 = YES or "Yes",
  button2 = NO or "No",
  OnAccept = function() LW:BankRest(true) end,
  timeout = 0, whileDead = 1, hideOnEscape = 1,
}
-- the items nobody is in line for: not being bid on or rolled for, and (in
-- soft-reserve raids) not soft-reserved by someone in the raid
function LW:Rest()
  local rest = {}
  local onBid = sepgp.bid_item and sepgp.bid_item.linkFull
  local R = sepgp_rollsMod
  local rolling = R and R.cur and R.cur.rolling and R.cur.link
  local resLink = R and R.result and not R.result.none and R.result.link
  for _, e in ipairs(self.items or {}) do
    local skip = (not present(e))
    if softRes() then
      skip = skip or (rolling and sameItem(rolling, e.link)) or (resLink and sameItem(resLink, e.link))
        or table.getn(sepgp_softresMod:PresentFor(e.link)) > 0
    else
      skip = skip or (onBid and sameItem(onBid, e.link))
    end
    if not skip then table.insert(rest, e) end
  end
  return rest
end
-- every item nobody is in line for, to the banker / disenchanter
function LW:BankRest(sure)
  local who = sepgp.GetNoBidRecipient and sepgp:GetNoBidRecipient()
  if not who then say("No banker or disenchanter set (/banker, /deadd).") return end
  local rest = self:Rest()
  if table.getn(rest) == 0 then return end
  if not sure then
    local d = StaticPopup_Show("SEPGP_LOOTWIN_BANK_REST",
      table.getn(rest) == 1 and rest[1].link or (table.getn(rest) .. " items"), who)
    return d
  end
  for _, e in ipairs(rest) do self:Give(e, who) end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function rowTooltip(row)
  local s = itemString(row.e and row.e.link)
  if not s then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetHyperlink(s)
  -- the shortcuts, under the item
  GameTooltip:AddLine(" ")
  if isML() and not softRes() and not row.e.small then
    GameTooltip:AddLine("Alt+click: call for bids · click: who to give it to", 0.6, 0.6, 0.6)
  elseif isML() then
    GameTooltip:AddLine("Click: who to give it to", 0.6, 0.6, 0.6)
  end
  GameTooltip:AddLine("Shift+click: link it · Ctrl+click: try it on", 0.6, 0.6, 0.6)
  GameTooltip:Show()
end

local A = function() return sepgp_anim end
-- a row's place: its slot in the list, and how far it still has to slide in
local function placeRow(r)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", r.owner, "TOPLEFT", 1 + (r.slide or 0), -(r.y or 0))
end
local function rowAlpha(r)
  r:SetAlpha((r.baseAlpha or 1) * (r.shown or 1))
end

-- the "..." menu: the rest to Bank / D/E, who they are, the pages for loot
function LW:MoreItems()
  local items = {}
  local ml = isML()
  if ml then
    local who = sepgp.GetNoBidRecipient and sepgp:GetNoBidRecipient()
    local rest = table.getn(self:Rest() or {})
    if who and rest > 0 then
      table.insert(items, { text = string.format("Bank / D/E the Rest (%d) to %s", rest, who), func = function() LW:BankRest() end })
    end
    local function pick(label, set)
      table.insert(items, { text = label, func = function()
        local list, cand = {}, candidates()
        local names = {}
        for n in pairs(cand) do table.insert(names, n) end
        table.sort(names)
        for _, n in ipairs(names) do
          local name = n
          table.insert(list, { text = name, func = function() set(name) LW:Refresh() end })
        end
        if table.getn(list) == 0 then table.insert(list, { text = "Nobody in the group", title = true }) end
        sepgp_ui:OpenMenu(LW.frame.more, list, 150)
      end })
    end
    pick("Set the Disenchanter", function(n) sepgp:deRosterAdd(n) end)
    pick("Set the Bank", function(n) sepgp:SetBanker(n) end)
  end
  if ml and softRes() and sepgp_plusOne:Enabled() then
    table.insert(items, { text = "Main Spec +1s", func = function() sepgp_plusOne:Menu(LW.frame.more) end })
  end
  if softRes() or ml then
    table.insert(items, { text = "Soft-Reserves", func = function() sepgp_ui:Open("softres") end })
  end
  table.insert(items, { text = "Loot Settings", func = function()
    sepgp_ui:Open("prefs")
    local p = sepgp_ui.pages and sepgp_ui.pages.prefs
    if p and p.ShowSection then p:ShowSection("loot") end
  end })
  return items
end

function LW:Frame()
  if self.frame then return self.frame end
  local U = sepgp_ui
  local K = U.kit
  local text, flat, button = U.text, U.flat, U.button
  -- the Blizzard look: room inside the game's thick border
  local blz = U.Blizz()
  if blz then PAD, HEAD = 18, 48 end
  local f = CreateFrame("Frame", "BoWEPGPLootWindow", UIParent)
  if sepgp_scale then sepgp_scale(f, "ui") end
  f:SetWidth(W) f:SetHeight(200)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  flat(f, 0.03, 0.03, 0.04, 0.95, 0.29, 0.29, 0.32)
  f:EnableMouse(true) f:SetMovable(true)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function() this:StartMoving() end)
  f:SetScript("OnDragStop", function()
    this:StopMovingOrSizing()
    local p, _, rp, x, y = this:GetPoint(1)
    local st = sepgp_ui:State()
    if st and p then st.lootPos = { p, rp or p, x or 0, y or 0 } end
  end)
  -- closing it closes the loot (Escape too)
  f:SetScript("OnHide", function()
    sepgp_ui:CloseMenu()
    LW.queue, LW.queueOn = nil, nil
    if LW.preview then LW.preview = nil return end
    if not LW.closing then CloseLoot() end
    -- a roll still running: its window stands on its own again
    local R = sepgp_rollsMod
    if R and R.frame and R.frame:IsShown() then R:Refresh() end
  end)
  table.insert(UISpecialFrames, "BoWEPGPLootWindow")
  f:Hide()

  -- the head: Loot, where from, how many; "..." and X on the right
  local title = text(f, "GameFontNormal")
  -- (the Blizzard look: after the portrait in the top-left corner)
  title:SetPoint("TOPLEFT", f, "TOPLEFT", blz and 66 or PAD, blz and -16 or -11)
  title:SetText("Loot")
  f.title = title
  local sub = text(f, "GameFontHighlightSmall", 1, 1, 1)
  sub:SetPoint("LEFT", title, "RIGHT", 8, 0)
  f.sub = sub
  local close = U.closeButton(f, function() f:Hide() end)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  local more = button(f, "...", function(b)
    local items = K.menuItems(LW:MoreItems())
    if table.getn(items) > 0 then sepgp_ui:OpenMenu(b, items, 190) end
  end)
  more:SetWidth(28) more:SetHeight(20)
  more:SetPoint("RIGHT", close, "LEFT", -6, 0)
  f.more = more
  -- the Blizzard look: the title on the auction house's title bar, the
  -- close button at its end ("..." just inside it)
  if blz then
    -- the game's loot window: solid, on the stone, in the dialog border;
    -- the title bar after the portrait, its texts in its middle
    U.BlizzTitleBar(f, close, 28)
    if f.blzRim then f.blzRim:Hide() end
    f.blzBar:SetPoint("TOPLEFT", f, "TOPLEFT", 52, f.blzBar.game and -3 or -8)
    -- (its texts on the bar's own frame: on the window they were under the
    -- bar's art, which is above the window)
    title:Hide() sub:Hide()
    title = text(f.blzBar, "GameFontNormal")
    title:SetText("Loot")
    f.title = title
    sub = text(f.blzBar, "GameFontHighlightSmall", 1, 1, 1)
    sub:SetPoint("LEFT", title, "RIGHT", 8, 0)
    f.sub = sub
    title:SetPoint("LEFT", f.blzBar, "LEFT", 14, 0)
    more:ClearAllPoints()
    more:SetPoint("RIGHT", close, "LEFT", -U.BarGap(), 0)
    -- (inside the band, as tall as the close button)
    more:SetHeight(18)
    -- the game's loot window's portrait: the skull in a round rim,
    -- over the top-left corner
    local pf = CreateFrame("Frame", nil, f)
    pf.blzSkip = true
    pf:SetWidth(64) pf:SetHeight(64)
    pf:SetPoint("TOPLEFT", f, "TOPLEFT", -8, 8)
    -- (over the iron bars)
    if pf.SetFrameLevel then pf:SetFrameLevel(((f.blzMetal or f.blzBar.metal):GetFrameLevel() or 0) + 2) end
    local back = pf:CreateTexture(nil, "BACKGROUND")
    -- (a hard-edged disc, out under the ring's band: no stone between)
    back:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\disc")
    back:SetVertexColor(0, 0, 0, 1)
    back:SetWidth(U.GameArt() and 66 or 60) back:SetHeight(U.GameArt() and 66 or 60)
    back:SetPoint("CENTER", pf, "CENTER", 0, 0)
    local skull = pf:CreateTexture(nil, "ARTWORK")
    skull:SetTexture("Interface\\TargetingFrame\\TargetDead")
    skull:SetWidth(52) skull:SetHeight(52)
    skull:SetPoint("CENTER", pf, "CENTER", 0, 0)
    local ring = pf:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\portring")
    ring:SetAllPoints(pf)
    -- (Turtle's frame: the ring of its own character sheet, cut from the
    -- same picture as the frame, its middle on the skull)
    -- (its clean top-left quarter, mirrored into all four: the sheet has
    -- frame and stone in the other corners, which lay over the rows)
    if U.GameArt() then
      ring:Hide()
      local l, rr, t, b = 11.5 / 720, 109.5 / 720, 6 / 720, 104 / 720
      for _, q in ipairs({ { "BOTTOMRIGHT", l, rr, t, b }, { "BOTTOMLEFT", rr, l, t, b },
                           { "TOPRIGHT", l, rr, b, t }, { "TOPLEFT", rr, l, b, t } }) do
        local tx = pf:CreateTexture(nil, "OVERLAY")
        tx:SetTexture(U.BLZ_TW_L)
        tx:SetTexCoord(q[2], q[3], q[4], q[5])
        tx:SetWidth(35) tx:SetHeight(35)
        tx:SetPoint(q[1], pf, "CENTER", 0, 0)
      end
    end
    f.blzPortrait = pf
  end
  local count = text(blz and f.blzBar or f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  count:SetPoint("LEFT", sub, "RIGHT", 6, 0)
  count:SetPoint("RIGHT", more, "LEFT", -8, 0)
  count.sepgpTruncates = true
  f.count = count
  -- the Blizzard look: the title, its source and count together in the
  -- middle of the band (between the portrait and the "..." button)
  if blz then
    count:ClearAllPoints()
    count:SetPoint("LEFT", sub, "RIGHT", 6, 0)
    function f:CentreTitle()
      local tw, sw2, cw = self.title:GetStringWidth() or 0, self.sub:GetStringWidth() or 0, self.count:GetStringWidth() or 0
      local room = W - 52 - 14 - 21 - U.BarGap() - 34 - 8
      local total = tw + 8 + sw2 + 6 + cw
      if total > room then cw = math.max(20, cw - (total - room)) total = room end
      self.count:SetWidth(cw + 2)
      self.title:ClearAllPoints()
      self.title:SetPoint("LEFT", self.blzBar, "LEFT", 14 + math.floor((room - total) / 2), 0)
    end
  end
  local line = f:CreateTexture(nil, "ARTWORK")
  line:SetTexture(0.2, 0.2, 0.23, 1)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -HEAD + 1)
  line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -HEAD + 1)
  if blz then line:Hide() K.dots(more) end

  f.rows = {}
  for i = 1, MAXROWS do
    local r = CreateFrame("Button", nil, f)
    r.owner = f
    r:SetWidth(W - 2) r:SetHeight(ROW_H)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    local bg = r:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(r)
    bg:SetTexture(1, 1, 1, 0)
    r.bg = bg
    local sep = r:CreateTexture(nil, "BORDER")
    sep:SetTexture(0.12, 0.12, 0.14, 1)
    sep:SetHeight(1)
    sep:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    sep:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
    r.sep = sep
    local frame = r:CreateTexture(nil, "ARTWORK")
    frame:SetWidth(34) frame:SetHeight(34)
    frame:SetPoint("LEFT", r, "LEFT", PAD - 1, 0)
    frame:SetTexture(1, 1, 1, 1)
    r.iconFrame = frame
    local icon = r:CreateTexture(nil, "OVERLAY")
    icon:SetWidth(30) icon:SetHeight(30)
    icon:SetPoint("CENTER", frame, "CENTER", 0, 0)
    if icon.SetTexCoord then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    r.icon = icon
    r.name = text(r, "GameFontNormal", 1, 1, 1, "LEFT")
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", PAD + 45, -5)
    r.name.sepgpTruncates = true
    r.name:SetHeight(14)
    r.info = text(r, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
    r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.info.sepgpTruncates = true
    r.info:SetHeight(12)
    r.tags = text(r, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
    r.tags:SetPoint("TOPLEFT", r.info, "BOTTOMLEFT", 0, -2)
    r.tags.sepgpTruncates = true
    r.tags:SetHeight(12)
    r.state = text(r, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "RIGHT")
    r.state:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
    -- buttons (master looter): Call Bids / Roll on the right, in gold; Give
    -- (who to: a menu, its caret says so) before it
    r.act = K.primary(r, "Call Bids", function()
      local row = this.row
      local e = row.e
      if this.Flash then this:Flash() end
      if row.actKind == "bank" or row.actKind == "de" then
        local who = sendTarget(row.actKind)
        if who then LW:Give(e, who) end
      else
        LW:Start(e)
      end
    end)
    r.act.row = r
    r.act:SetHeight(20)
    r.act:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
    r.give = button(r, "Give", function(b)
      -- a roll's result, with Settings > Loot > "Award to the winner": one
      -- click to the next winner (right-click: the menu)
      if b.click then LW:Click(b.row.e)
      elseif b.award and arg1 ~= "RightButton" and sepgp_rollsMod then sepgp_rollsMod:AwardNext() LW:Refresh()
      else LW:GiveMenu(b, b.row.e) end
    end)
    r.give:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.give.row = r
    r.give:SetHeight(20)
    local caret = r.give:CreateTexture(nil, "OVERLAY")
    caret:SetTexture("Interface\\AddOns\\BoW-EPGP\\Textures\\caret")
    caret:SetWidth(12) caret:SetHeight(12)
    if sepgp_ui and sepgp_ui.AccentTex then sepgp_ui.AccentTex(caret) else caret:SetVertexColor(1, 0.78, 0.35) end
    caret:SetPoint("RIGHT", r.give, "RIGHT", -4, 0)
    r.give.caret = caret
    r.give.label:ClearAllPoints()
    r.give.label:SetPoint("CENTER", r.give, "CENTER", -5, 0)
    -- Take: one green, a stack of mats, the coins (as Take the Rest would)
    r.take = button(r, "Take", function() LW:TakeOne(this.row.e) end)
    r.take.row = r
    r.take:SetHeight(20)
    -- the Blizzard look: Call Bids, Roll, Bank, D/E and Take all as wide,
    -- so every row's Give lines up under the one above
    if blz then
      local aw = math.max(r.act:GetWidth() or 0, r.take:GetWidth() or 0, 60)
      r.act:SetWidth(aw) r.act.fixedWidth = true
      r.take:SetWidth(aw)
    end
    -- the countdown, along the bottom of the row
    local bar = r:CreateTexture(nil, "OVERLAY")
    bar:SetTexture(1, 0.82, 0, 0.85)
    bar:SetHeight(2)
    bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
    r.bar = bar
    r:SetScript("OnEnter", function()
      if this.e and not this.gone then this.bg:SetTexture(1, 1, 1, 0.05) end
      rowTooltip(this)
    end)
    r:SetScript("OnLeave", function() this.bg:SetTexture(unpack(this.base or { 1, 1, 1, 0 })) GameTooltip:Hide() end)
    r:SetScript("OnClick", function() LW:OnRowClick(this, arg1) end)
    -- the Blizzard look: the game's loot buttons: the icon in its slot,
    -- the name on the loot window's name plate, the slot lit on hover;
    -- no lines between them
    if blz then
      sep:Hide()
      bg:Hide()
      frame:SetTexture(nil)
      local slot = r:CreateTexture(nil, "OVERLAY")
      slot:SetTexture("Interface\\Buttons\\UI-Quickslot2")
      slot:SetWidth(60) slot:SetHeight(60)
      slot:SetPoint("CENTER", icon, "CENTER", 0, 0)
      r.slot = slot
      local plate = r:CreateTexture(nil, "BACKGROUND")
      -- (a dark band the icon's height, across the row under its buttons:
      -- the quest name plate stretched that far went blurry and faded)
      plate:SetTexture(0, 0, 0, 0.55)
      plate:SetHeight(icon:GetHeight() or 36)
      plate:SetPoint("LEFT", icon, "RIGHT", 4, 0)
      plate:SetPoint("RIGHT", r, "RIGHT", -(PAD - 8), 0)
      r.plate = plate
      local hl = r:CreateTexture(nil, "HIGHLIGHT")
      hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
      if hl.SetBlendMode then hl:SetBlendMode("ADD") end
      hl:SetAllPoints(icon)
    end
    r:Hide()
    f.rows[i] = r
  end

  -- the Blizzard look: the rows in one sunken box, as the pages' lists
  if blz then
    local box = CreateFrame("Frame", nil, f)
    box.blzSkip = nil
    U.flat(box, 0.05, 0.05, 0.06, 0.9, 0.18, 0.18, 0.2)
    if U.paintCard then U.paintCard(box) end
    if box.SetFrameLevel and f.GetFrameLevel then box:SetFrameLevel(f:GetFrameLevel() or 1) end
    -- (deeper than a page's card: darker inside, a long shadow from the
    -- top and left edges, a light rim on the bottom and right)
    box.flatBg = { 0, 0, 0, 0.75 }
    if box.blzSetBg then box.blzSetBg(box, 0, 0, 0, 0.75) else box:SetBackdropColor(0, 0, 0, 0.75) end
    local function shade(layer) local t = box:CreateTexture(nil, layer or "BORDER") t:SetTexture("Interface\\Buttons\\WHITE8X8") return t end
    -- (its stone much darker than a page's card)
    if box.blzInsetTiles then box.blzInsetTiles.rgb = { 0.16, 0.16, 0.16 } box.blzInsetTiles.lay() end
    -- (the card's own shadows hidden: these deeper ones instead)
    if box.blzDepth then for k = 1, 4 do if box.blzDepth[k] then box.blzDepth[k]:Hide() box.blzDepth[k].Show = function() end end end end
    for _, x in ipairs(box.blzDeep or {}) do x:Hide() x.Show = function() end end
    local top = shade()
    top:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3) top:SetPoint("TOPRIGHT", box, "TOPRIGHT", -3, -3)
    top:SetHeight(34)
    top:SetGradientAlpha("VERTICAL", 0, 0, 0, 0, 0, 0, 0, 0.95)
    local left = shade()
    left:SetPoint("TOPLEFT", box, "TOPLEFT", 3, -3) left:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 3, 3)
    left:SetWidth(22)
    left:SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0.85, 0, 0, 0, 0)
    -- (a lighter shadow inside the bottom and right too: a basin, not a step)
    local bshade = shade()
    bshade:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 3, 3) bshade:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    bshade:SetHeight(14)
    bshade:SetGradientAlpha("VERTICAL", 0, 0, 0, 0.45, 0, 0, 0, 0)
    local rshade = shade()
    rshade:SetPoint("TOPRIGHT", box, "TOPRIGHT", -3, -3) rshade:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    rshade:SetWidth(12)
    rshade:SetGradientAlpha("HORIZONTAL", 0, 0, 0, 0, 0, 0, 0, 0.4)
    local bottom = shade("ARTWORK")
    bottom:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 3, 3) bottom:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    bottom:SetHeight(1) bottom:SetVertexColor(1, 1, 1, 0.16)
    local right = shade("ARTWORK")
    right:SetPoint("TOPRIGHT", box, "TOPRIGHT", -3, -3) right:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -3, 3)
    right:SetWidth(1) right:SetVertexColor(1, 1, 1, 0.12)
    for _, r in ipairs(f.rows) do
      -- a fine groove under each row: a dark line over a faint light one
      if r.sep then
        r.sep.Show = nil
        r.sep:SetTexture(0, 0, 0, 0.7)
        r.sep:ClearAllPoints()
        r.sep:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 8, 1) r.sep:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -8, 1)
        local lite = r:CreateTexture(nil, "BORDER")
        lite:SetTexture(1, 1, 1, 0.07) lite:SetHeight(1)
        lite:SetPoint("TOPLEFT", r.sep, "BOTTOMLEFT", 0, 0) lite:SetPoint("TOPRIGHT", r.sep, "BOTTOMRIGHT", 0, 0)
        r.sepLite = lite
      end
      if r.plate then r.plate:Hide() r.plate.Show = function() end end
      if r.SetFrameLevel then r:SetFrameLevel((box:GetFrameLevel() or 1) + 1) end
    end
    box:Hide()
    f.rowBox = box
  end
  -- the strip under the rows: Take the Rest, Call Bids on All (gold, last);
  -- who D/E and Bank are under them
  local sline = f:CreateTexture(nil, "ARTWORK")
  sline:SetTexture(0.2, 0.2, 0.23, 1)
  sline:SetHeight(1)
  if blz then sline:SetTexture(nil) end
  f.stripLine = sline
  f.take = button(f, "Take the Rest", function() LW:TakeAll() end)
  f.take:SetHeight(22)
  f.callAll = K.primary(f, "Call Bids on All, One by One", function() LW:CallAll() end)
  f.callAll:SetHeight(22)
  -- (Bank / D/E the rest: in "..." now; this stays for old callers)
  f.bankRest = button(f, "Bank / D/E the Rest", function() LW:BankRest() end)
  f.bankRest:Hide()
  -- who gets Bank / D/E (master looter): set in "..."
  f.roles = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  f.roles:SetWidth(W - 2 * PAD) f.roles.sepgpWidth = W - 2 * PAD

  -- live: the countdowns, and calling the next item
  local tick = 0
  f:SetScript("OnUpdate", function()
    -- the countdown bars move every frame (the rest 5 times a second: a bar
    -- moved only then jumped along in steps)
    for i = 1, MAXROWS do
      local r = f.rows[i]
      if r:IsShown() and r.bar:IsShown() and r.e then
        local p = LW:Progress(r.e)
        if p and p > 0 then r.bar:SetWidth(math.max(1, (W - 2) * math.min(1, p))) end
      end
    end
    tick = tick + (arg1 or 0.1)
    if tick < 0.2 then return end
    tick = 0
    LW:QueueTick()
    LW:Refresh()
  end)
  self.frame = f
  return f
end

-- the window opens: it fades in, its rows come in one after another from
-- the right; the tallest part last
function LW:Reveal()
  local f = self.frame
  local An = A()
  if not (f and An and An:On("windows")) then return end
  An:Tween(f, "open", 0, 1, An:Dur("windows", 0.18), function(o, v) o:SetAlpha(v) end, nil, An.ease.out)
  local n = 0
  for i = 1, MAXROWS do
    local r = f.rows[i]
    if r:IsShown() then
      n = n + 1
      local delay = (n - 1) * 0.045
      local dur = 0.32
      local total = An:Dur("windows", delay + dur)
      local k = total > 0 and (delay / (delay + dur)) or 0
      An:Tween(r, "reveal", 0, 1, total, function(o, t)
        local p = k < 1 and math.max(0, (t - k) / (1 - k)) or 1
        p = An.ease.back and An.ease.back(math.min(1, p)) or p
        o.shown = math.max(0, math.min(1, p))
        o.slide = (1 - p) * 24
        rowAlpha(o) placeRow(o)
      end, function(o) o.shown, o.slide = 1, 0 rowAlpha(o) placeRow(o) end, An.ease.linear)
    end
  end
end

-- a row just handed out: a green wash, then it settles grey
local function given(r)
  local An = A()
  if not (An and An:On("windows")) then return end
  An:Tween(r.bg, "given", 0.28, 0, An:Dur("windows", 0.7), function(o, v) o:SetTexture(0.35, 0.85, 0.45, v) end,
    function(o) o:SetTexture(unpack(r.base or { 1, 1, 1, 0 })) end, An.ease.out)
  An:Tween(r, "dim", 1, 0.5, An:Dur("windows", 0.5), function(o, v) o.baseAlpha = v rowAlpha(o) end, nil, An.ease.inout)
end
LW.RowGiven = given

-- Alt+click: call for bids (as on the game's loot window); Shift: link it;
-- Ctrl: try it on; a click (master looter): who to give it to; a click
-- (raider): take it, as on the game's window
function LW:OnRowClick(row, button)
  local e = row.e
  if not e or row.gone then return end
  if IsShiftKeyDown() and ChatFrameEditBox and ChatFrameEditBox:IsVisible() then
    ChatFrameEditBox:Insert(e.link) return
  end
  if IsControlKeyDown() and DressUpItemLink then DressUpItemLink(e.link) return end
  if IsAltKeyDown() and isML() and not softRes() then
    if button == "RightButton" then
      sepgp:widestAudience(string.format("Whisper %s OS for %s (offspec)", me(), e.link))
    else
      self:CallBids(e)
    end
    return
  end
  if isML() then self:GiveMenu(row.give, e)
  elseif not self.preview and present(e) then
    self.taking = self.taking or {}
    self.taking[e.slot] = GetTime()
    LootSlot(e.slot)
  end
end

---------------------------------------------------------------------------
-- Each item's line and state
---------------------------------------------------------------------------
local function bidCount()
  local n = 0
  for _, k in ipairs({ "bids_main", "bids_flex", "bids_off", "bids_tm" }) do n = n + table.getn(sepgp[k] or {}) end
  return n
end

-- how much of the item's countdown is left (0 to 1), or nil: a roll
-- (soft-res) or the bidding on it
function LW:Progress(e)
  if softRes() then
    local R = sepgp_rollsMod
    local cur = R and R.cur
    if cur and cur.rolling and cur.endsAt and sameItem(cur.link, e.link) then
      local secs = cur.seconds or 8
      return secs > 0 and math.max(0, cur.endsAt - GetTime()) / secs or 0
    end
    return nil
  end
  local bi = sepgp.bid_item
  if bi and bi.linkFull and sameItem(bi.linkFull, e.link) and sepgp.BidTimerLeft then
    local left, total = sepgp:BidTimerLeft()
    if left then return (total or 1) > 0 and left / total or 0 end
  end
end

-- { text, r, g, b, progress } for the item now
function LW:State(e, row)
  if not present(e) then
    local who = self.givenTo[e.slot] or self.receivedBy[itemId(e.link) or 0]
    if not who and self.taking and self.taking[e.slot] then return "|cff7bd88ftaken|r" end
    return who and ("|cff7bd88fgiven to|r " .. who) or "|cff7bd88fgiven|r"
  end
  if softRes() then
    local R = sepgp_rollsMod
    if R and R.cur and R.cur.rolling and sameItem(R.cur.link, e.link) then
      local left = R.cur.endsAt and math.max(0, R.cur.endsAt - GetTime()) or 0
      local n = 0
      for _ in pairs(R.cur.rolls or {}) do n = n + 1 end
      return string.format("|cffffd100rolling · %d s|r\n%d roll%s", math.ceil(left), n, n == 1 and "" or "s"),
        (R.cur.seconds or 8) > 0 and left / (R.cur.seconds or 8) or 0
    end
    if R and R.result and sameItem(R.result.link, e.link) then
      if R.result.none then return "|cffa8a8a8no rolls|r", nil, nil, true end
      return "|cff7bd88fwon by|r " .. (R:NextWinnerText() or "?"), nil, true
    end
    return nil
  end
  local bi = sepgp.bid_item
  if bi and bi.linkFull and sameItem(bi.linkFull, e.link) then
    -- (not "a and f()": that keeps only f()'s first value, and total was nil)
    local left, total
    if sepgp.BidTimerLeft then left, total = sepgp:BidTimerLeft() end
    local n = bidCount()
    local bids = string.format("%d bid%s", n, n == 1 and "" or "s")
    if left then
      total = tonumber(total) or 0
      return string.format("|cffffd100bidding · %d s|r\n%s", math.ceil(left), bids), total > 0 and left / total or 0
    end
    return "|cffffaa33bids closed|r\n" .. bids
  end
  if self.queue then
    for _, q in ipairs(self.queue) do if q == e then return "|cffa8a8a8next|r" end end
  end
  return nil
end

function LW:Refresh()
  local f = self.frame
  if not (f and f:IsShown()) then return end
  local ml, sr = isML(), softRes()
  local items = self.items or {}
  -- every row, in the corpse's order: the items with bids, then (in their
  -- slots) greens, mats and coins
  local all = {}
  for _, e in ipairs(items) do e.small = nil table.insert(all, e) end
  for _, e in ipairs(self.small or {}) do e.small = true table.insert(all, e) end
  table.sort(all, function(a, b) return (a.slot or 0) < (b.slot or 0) end)
  local left = 0
  for _, e in ipairs(items) do if present(e) then left = left + 1 end end
  f.title:SetTextColor(1, 0.82, 0)
  f.sub:SetText(self.source or "")
  f.count:SetText(string.format("%s%d item%s · %d left", self.source and "· " or "",
    table.getn(items), table.getn(items) == 1 and "" or "s", left))
  if f.CentreTitle then f:CentreTitle() end
  local y = HEAD
  local myName = me()
  local threshold = (GetLootThreshold and GetLootThreshold()) or 2
  for i = 1, MAXROWS do
    local r, e = f.rows[i], all[i]
    if e then
      local fresh = r.e ~= e
      r.e = e
      local here = present(e)
      -- (given since the last look: it says so with a little wash)
      if not fresh and r.gone == false and not here then given(r) end
      if fresh then r.baseAlpha = nil end
      r.gone = not here
      if e.small then
        self:SmallRow(r, e, here, ml, threshold)
      else
        self:BigRow(r, e, here, ml, sr, myName)
      end
      local h = e.small and ROW_S or ROW_H
      r:SetHeight(h)
      -- (every row's icon one size, so the column lines up; a short row
      -- is still tall enough for a gap above and below it)
      local fs = 38
      r.iconFrame:SetWidth(fs) r.iconFrame:SetHeight(fs)
      r.iconFrame:ClearAllPoints()
      r.iconFrame:SetPoint("LEFT", r, "LEFT", PAD - 1 + (f.rowBox and 4 or 0), 0)
      r.icon:SetWidth(fs - 4) r.icon:SetHeight(fs - 4)
      if not (A() and A():Busy(r, "dim")) then r.baseAlpha = here and 1 or 0.5 end
      rowAlpha(r)
      r.y = y
      placeRow(r)
      r:Show()
      y = y + h
    else
      r.e = nil
      r:Hide()
    end
  end
  -- the rows' box: from the first row to the last, 4 round them; a groove
  -- between rows (none under the last)
  if f.rowBox then
    local lastR
    for i = 1, MAXROWS do
      local rr = f.rows[i]
      if rr.sepLite then
        if rr.e then rr.sep:Show() rr.sepLite:Show() lastR = rr else rr.sep:Hide() rr.sepLite:Hide() end
      end
    end
    if lastR then lastR.sep:Hide() lastR.sepLite:Hide() end
    if y > HEAD then
      f.rowBox:ClearAllPoints()
      f.rowBox:SetPoint("TOPLEFT", f, "TOPLEFT", 5, -(HEAD - 7))
      f.rowBox:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", -5, -(y + 7))
      f.rowBox:Show()
    else f.rowBox:Hide() end
    y = y + 7
  end
  -- the strip
  -- (shown or hidden only on a change: hiding mid-click loses the click)
  local showAll = ml and left > 0
  local nTake = self:TakeCount()
  local showTake = nTake > 0
  local showRoles = ml and not (sepgp_anim and not sepgp_anim:Pref("lootRoles"))
  if showAll then
    local allLabel = sr and "Roll All, One by One" or "Call Bids on All, One by One"
    f.callAll:SetLabel(self.queue and string.format("Stop (%d left)", table.getn(self.queue)) or allLabel)
  end
  if showTake then f.take:SetLabel(string.format("Take the Rest (%d)", nTake)) end
  sepgp_ui.ShowIf(f.callAll, showAll)
  sepgp_ui.ShowIf(f.take, showTake)
  if showAll or showTake or showRoles then
    y = y + 6
    f.stripLine:ClearAllPoints()
    f.stripLine:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -y)
    f.stripLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -y)
    f.stripLine:Show()
    y = y + 7
  else
    f.stripLine:Hide()
  end
  if showAll or showTake then
    local rightmost = showAll and f.callAll or f.take
    rightmost:ClearAllPoints()
    rightmost:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -y)
    if showAll and showTake then
      f.take:ClearAllPoints()
      -- (the Blizzard look: one at each side, no empty corner)
      if sepgp_ui.Blizz() then f.take:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
      else f.take:SetPoint("RIGHT", f.callAll, "LEFT", -6, 0) end
    end
    y = y + 28
  end
  if showRoles then
    f.roles:SetText(LW:RolesText())
    f.roles:ClearAllPoints()
    f.roles:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    f.roles:Show()
    y = y + 16
  else
    f.roles:Hide()
  end
  f:SetHeight(y + (sepgp_ui.Blizz() and 16 or 4))
  -- the roll under it follows (a result whose item was just given goes)
  local R = sepgp_rollsMod
  if R and R.frame and R.frame:IsShown() then R:Refresh() end
end

-- the text column: up to what sits on the row's right
local function fitText(r, rightW, st)
  local sw = (st and (r.state:GetStringWidth() or 0) + 6 or 0) + rightW
  local textW = W - (PAD + 45) - PAD - sw - 4 - (r.owner.rowBox and 4 or 0)
  r.name:SetWidth(textW) r.info:SetWidth(textW) r.tags:SetWidth(textW)
  -- the name and the lines under it, together on the row's middle (the
  -- icon's and its name plate's)
  local lines = ((r.tags:GetText() or "") ~= "") and 3 or 2
  local h = 14 + (lines - 1) * 14
  r.name:ClearAllPoints()
  local rh = r:GetHeight() or ROW_H
  if rh < 20 then rh = ROW_H end
  r.name:SetPoint("TOPLEFT", r, "TOPLEFT", PAD + 45 + (r.owner.rowBox and 4 or 0), -math.floor((rh - h) / 2))
end
local function qName(e)
  local q = quality(e.quality)
  -- (the Blizzard look: no brackets, as the game's loot window)
  local o, c = "[", "]"
  if sepgp_ui and sepgp_ui.Blizz and sepgp_ui.Blizz() then o, c = "", "" end
  return "|cff" .. hex(q) .. o .. nameOf(e.link) .. c .. "|r" .. ((e.qty or 1) > 1 and (" x" .. e.qty) or "")
end
-- Give's width: its label, and its caret
local function giveLabel(b, label)
  if b.mode == label then return end
  b.mode = label
  b:SetLabel(label)
  b:SetWidth(math.max(52, (b.label:GetStringWidth() or 24) + 30))
end

-- a green, a stack of mats, the coins: Take (and Give for the master looter)
function LW:SmallRow(r, e, here, ml, threshold)
  if e.coin then
    r.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
    r.iconFrame:SetVertexColor(1, 0.82, 0, 1)
    r.name:SetText("|cffffd100" .. (e.text or "Coins") .. "|r")
    r.info:SetText("Coins · shared by the game")
  else
    local q = quality(e.quality)
    r.icon:SetTexture(e.tex or "Interface\\Icons\\INV_Misc_QuestionMark")
    r.iconFrame:SetVertexColor(q[1], q[2], q[3], 1)
    r.name:SetText(qName(e))
    if e.bind == nil then
      local okb, b = pcall(function() return sepgp:itemBinding(itemString(e.link)) end)
      e.bind = (okb and b and b ~= sepgp.VARS.nobind) and b or false
    end
    local info = {}
    if questItem(e.link) then table.insert(info, "Quest item · one each")
    else
      if e.bind then table.insert(info, e.bind) end
      table.insert(info, "no bids")
    end
    r.info:SetText(table.concat(info, " · "))
  end
  r.tags:SetText("")
  local showTake = here and (ml or raiderTakes(e.link, e.quality, e.coin)) and true or false
  local showGive = here and ml and not e.coin and not oneEach(e.link) and (e.quality or 0) >= threshold
    and not self:Unassignable() and true or false
  r.give.click = nil
  r.give.caret:Show()
  sepgp_ui.ShowIf(r.act, false)
  sepgp_ui.ShowIf(r.take, showTake)
  if showGive then giveLabel(r.give, "Give") end
  sepgp_ui.ShowIf(r.give, showGive)
  r.take:ClearAllPoints()
  r.take:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
  r.give:ClearAllPoints()
  if showTake then r.give:SetPoint("RIGHT", r.take, "LEFT", -4, 0) else r.give:SetPoint("RIGHT", r, "RIGHT", -PAD, 0) end
  local st = self:State(e, r)
  r.state:ClearAllPoints()
  local anchor = (showGive and r.give) or (showTake and r.take) or nil
  if anchor then r.state:SetPoint("RIGHT", anchor, "LEFT", -6, 0) else r.state:SetPoint("RIGHT", r, "RIGHT", -PAD, 0) end
  r.state:SetText(st or "")
  fitText(r, (showTake and r.take:GetWidth() + 4 or 0) + (showGive and r.give:GetWidth() + 4 or 0), st)
  r.bar:Hide()
  r.base = { 1, 1, 1, 0 }
  if not (A() and A():Busy(r.bg, "given")) then r.bg:SetTexture(unpack(r.base)) end
end

-- an item with bids or rolls
function LW:BigRow(r, e, here, ml, sr, myName)
  local q = quality(e.quality)
  r.icon:SetTexture(e.tex or "Interface\\Icons\\INV_Misc_QuestionMark")
  r.iconFrame:SetVertexColor(q[1], q[2], q[3], 1)
  r.name:SetText(qName(e))
  -- the second line: price, and for a raider their PR after it
  local p, off = price(e.link)
  local info = {}
  if e.bind == nil then
    local okb, b = pcall(function() return sepgp:itemBinding(itemString(e.link)) end)
    e.bind = (okb and b and b ~= sepgp.VARS.nobind) and b or false
  end
  if e.bind then table.insert(info, e.bind) end
  if sr then
    local srs = sepgp_softresMod:For(e.link)
    if sepgp_softresMod:IsHardReserved(e.link) then table.insert(info, "|cffff6a6aHard-reserved|r")
    elseif table.getn(srs) > 0 then table.insert(info, "|cff33ddddSR:|r " .. sepgp_softresMod:Names(srs))
    else table.insert(info, "Free roll") end
  elseif p then
    table.insert(info, string.format("|cffffd100MS %d GP|r · OS %d", p, off))
    if not ml then
      local now, ep, gp = pr(myName)
      if now then table.insert(info, string.format("your PR %.2f > %.2f", now, ep / math.max(gp + p, 1))) end
    end
  end
  r.info:SetText(table.concat(info, " · "))
  -- the third line: who wants it / you want it
  local tags = {}
  if sr then
    for _, x in ipairs(sepgp_softresMod:For(e.link)) do
      if x.name == myName then table.insert(tags, "|cff7bd88fyou soft-reserved it|r") break end
    end
  else
    if sepgp_wishMod and sepgp_wishMod:Has(e.link) then table.insert(tags, "|cff7bd88fon your wishlist|r") end
    if ml then
      local w = wishers(e.link)
      if table.getn(w) == 1 then table.insert(tags, "|cffffd100wishlist:|r " .. w[1].name)
      elseif table.getn(w) > 1 then
        table.insert(tags, string.format("|cffffd100%d wishlists|r", table.getn(w)))
        if w[1].pr then table.insert(tags, string.format("|cff33ddddtop PR:|r %s %.2f", w[1].name, w[1].pr)) end
      end
    end
  end
  r.tags:SetText(table.concat(tags, " · "))
  -- the state, the countdown bar, the buttons
  local st, prog, won, none = self:State(e, r)
  -- shown or hidden only when that changes: hiding a button mid-click
  -- (this runs 5 times a second) loses the click
  local showAct, showGive = false, false
  r.actKind = nil
  local rightW = 0
  local hr = sr and sepgp_softresMod:IsHardReserved(e.link)
  -- the main button: Call bids / Roll; Bank for a hard-reserved item;
  -- D/E once nobody rolled (to the other one when that isn't set)
  local kind
  if here and ml then
    if not st then kind = hr and "bank" or (sr and "roll" or "call")
    elseif none then kind = "de" end
  end
  if kind == "bank" or kind == "de" then
    local who, k = sendTarget(kind)
    if who then kind = k else kind = (kind == "bank") and nil or "roll" end
  end
  -- a roll's result, with Settings > Loot > "Award to the winner": Award
  local award = (not kind) and here and ml and won and sr and sepgp:OneClickAward() and true or false
  -- (nothing can be assigned: Take clicks it off the corpse)
  local click = here and ml and self:Unassignable() or false
  if click then award = false end
  r.give.award, r.give.click = award, click
  sepgp_ui.ShowIf(r.give.caret, not click)
  giveLabel(r.give, (click and "Take") or (award and "Award") or "Give")
  r.state:ClearAllPoints()
  r.give:ClearAllPoints()
  if kind then
    r.actKind = kind
    local label = (kind == "bank" and "Bank") or (kind == "de" and "D/E") or (kind == "roll" and "Roll") or "Call Bids"
    if r.act.kind ~= label then r.act.kind = label r.act:SetLabel(label) end
    showGive, showAct = true, true
    r.give:SetPoint("RIGHT", r.act, "LEFT", -4, 0)
    rightW = r.give:GetWidth() + r.act:GetWidth() + 4
    r.state:SetPoint("RIGHT", r.give, "LEFT", -6, 0)
  elseif here and ml and (not st or (won and sr)) then
    -- (hard-reserved, nobody to bank it; or a roll's result: Give only,
    -- or Award with Settings > Loot > "Award to the winner")
    showGive = true
    r.give:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
    rightW = r.give:GetWidth()
    r.state:SetPoint("RIGHT", r.give, "LEFT", -6, 0)
  else
    r.give:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
    r.state:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
  end
  sepgp_ui.ShowIf(r.act, showAct) sepgp_ui.ShowIf(r.give, showGive)
  sepgp_ui.ShowIf(r.take, false)
  r.state:SetText(st or "")
  fitText(r, rightW, st)
  if prog and prog > 0 then
    r.bar:SetWidth(math.max(1, (W - 2) * math.min(1, prog)))
    r.bar:SetTexture(1, 0.82, 0, 0.85)
    r.bar:Show()
  else
    r.bar:Hide()
  end
  local mine = string.find(r.tags:GetText() or "", "your wishlist") or string.find(r.tags:GetText() or "", "you soft")
  r.base = mine and { 1, 0.82, 0, 0.06 } or { 1, 1, 1, 0 }
  if not (A() and A():Busy(r.bg, "given")) then r.bg:SetTexture(unpack(r.base)) end
end

---------------------------------------------------------------------------
-- Taking over from the game's (and pfUI's) loot window
---------------------------------------------------------------------------
-- hidden without closing the loot (their OnHide would)
local function hideQuietly(fr)
  if not (fr and fr.IsShown and fr:IsShown()) then return end
  local h = fr:GetScript("OnHide")
  fr:SetScript("OnHide", nil)
  -- (the game's window is a panel: HideUIPanel keeps the panels' layout right)
  if fr == LootFrame and HideUIPanel then
    if not pcall(HideUIPanel, fr) then fr:Hide() end
  else
    fr:Hide()
  end
  if fr:IsShown() then fr:Hide() end
  fr:SetScript("OnHide", h)
end
function LW:HideOthers()
  if self.gameWindow then return end
  hideQuietly(LootFrame)
  if type(pfUI) == "table" and type(pfUI.loot) == "table" then hideQuietly(pfUI.loot) end
end

function LW:Place(f)
  f:ClearAllPoints()
  local st = sepgp_ui and sepgp_ui.State and sepgp_ui:State()
  local p = st and st.lootPos
  if type(p) == "table" and p[1] then
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 80, -160)
  end
end

function LW:OnOpened()
  -- real loot ends a preview
  if self.preview then self.closing = true self.frame:Hide() self.closing = nil self.preview = nil end
  if not self:Wanted() then return end
  -- the game's window may still be shown later (Take all, or by hand): its
  -- page must be set, or its buttons and tooltips throw (LootFrame.lua:166, :210)
  if LootFrame and not LootFrame.page then LootFrame.page = 1 end
  local f = self:Frame()
  self.items, self.small = self:Read()
  if table.getn(self.items) == 0 and table.getn(self.small) == 0 then return end
  self.givenTo, self.called, self.receivedBy = {}, {}, {}
  self.queue, self.queueOn = nil, nil
  self.gameWindow, self.takeCheck = nil, nil
  self.openedAt = GetTime()
  self.assignCheck = isML() and GetTime() + 1.6 or nil
  self.source = (UnitExists("target") and UnitIsDead("target")) and UnitName("target") or nil
  self:Place(f)
  f:Show()
  self:HideOthers()
  -- (the game's window can open after this, in the same frame)
  self.hideAgain = 2
  self:Refresh()
  self:Reveal()
end

-- a moment after it opened: can anything be assigned?
function LW:CheckAssign()
  self.assignCheck = nil
  if not self:Active() then return end
  local n = 0
  for _ in pairs(candidates()) do n = n + 1 end
  local method, party, raid = GetLootMethod()
  trace("opened: method %s (%s, %s), %d can be given loot, %d slots", tostring(method), tostring(party), tostring(raid), n, GetNumLootItems() or 0)
  if self:Unassignable() and table.getn(self.items or {}) > 0 then
    say("Careful: " .. NO_MASTER .. " Roll as usual, then the winner opens the corpse and clicks the item. Take puts it in your own bags.")
    self:Refresh()
  end
end

-- the game starts a group loot roll while the raid is on master loot
function LW:OnGroupRoll()
  if GetNumRaidMembers() == 0 or not sepgp:lootMaster() then return end
  if self.rollSaid and GetTime() - self.rollSaid < 60 then return end
  self.rollSaid = GetTime()
  trace("group loot roll started under master loot")
  say("The game is rolling this kill's loot as group loot, though master loot is on. If everyone passes, it can't be assigned: decide who gets it, and have only them press Need.")
end

function LW:OnClosed()
  if not self.frame then return end
  self.closing = true
  self.frame:Hide()
  self.closing = nil
end

-- "Name receives loot: [item]." - who got a slot given some other way
function LW:OnLootMsg(msg)
  if not self:Active() then return end
  local who, link
  local DF = AceLibrary and AceLibrary("Deformat-2.0")
  if DF then
    who, link = DF:Deformat(msg, LOOT_ITEM)
    if not who then link = DF:Deformat(msg, LOOT_ITEM_SELF) who = link and me() end
  end
  local id = itemId(link)
  if who and id then self.receivedBy[id] = who end
end

---------------------------------------------------------------------------
-- Preview (Settings: Preview loot window): sample items, laid out as in a
-- raid you master-loot; its buttons do nothing
---------------------------------------------------------------------------
local SAMPLES = {
  { 18814, "Choker of the Firelord", 4, "INV_Jewelry_Necklace_17" },
  { 16922, "Leggings of Transcendence", 4, "INV_Pants_08" },
  { 17076, "Bonereaver's Edge", 4, "INV_Sword_12" },
  { 18823, "Aged Core Leather Gloves", 4, "INV_Gauntlets_26", given = true },
  { 17011, "Lava Core", 3, "INV_Misc_Gem_Opal_01", small = true },
  { 7068, "Elemental Fire", 1, "INV_Elemental_Primal_Fire", small = true, qty = 2 },
}
local QHEX = { [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000" }
function LW:Preview()
  if self:Active() and not self.preview then
    if sepgp and sepgp.defaultPrint then sepgp:defaultPrint("The loot window is open: no preview now.") end
    return
  end
  local f = self:Frame()
  self.preview = true
  local items, small = {}, {}
  for i, it in ipairs(SAMPLES) do
    local link = "|c" .. QHEX[it[3]] .. "|Hitem:" .. it[1] .. ":0:0:0|h[" .. it[2] .. "]|h|r"
    local _, _, _, _, _, _, _, _, tex = GetItemInfo(it[1])
    local e = { slot = i, link = link, tex = tex or ("Interface\\Icons\\" .. it[4]), qty = it.qty or 1, quality = it[3], gone = it.given }
    if it.small then table.insert(small, e) else table.insert(items, e) end
  end
  table.insert(small, { slot = 99, text = "12 Gold, 40 Silver", coin = true })
  self.items, self.small = items, small
  self.givenTo, self.called, self.receivedBy = { [4] = me() }, {}, {}
  self.queue, self.queueOn, self.gameWindow, self.takeCheck = nil, nil, nil, nil
  self.source = "Ragnaros"
  self:Place(f)
  f:Show()
  self:Refresh()
  self:Reveal()
  if sepgp_fx and sepgp_fx.Toast then sepgp_fx:Toast("Loot window preview: its buttons do nothing. Escape closes it.", true) end
end

-- in a preview, the actions only say so
-- (not Rest: it only lists what is left, and the window reads it to draw)
for _, name in ipairs({ "CallBids", "Give", "Roll", "GiveMenu", "Start", "CallAll", "TakeAll", "TakeAllNow", "BankRest", "TakeOne" }) do
  local real = LW[name]
  LW[name] = function(self, a1, a2, a3)
    if self.preview then
      if sepgp_fx and sepgp_fx.Toast then sepgp_fx:Toast("Preview: nothing is handed out.", true) end
      return
    end
    return real(self, a1, a2, a3)
  end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("LOOT_SLOT_CLEARED")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:RegisterEvent("LOOT_BIND_CONFIRM")
ev:RegisterEvent("START_LOOT_ROLL")
ev:SetScript("OnEvent", function()
  if event == "LOOT_OPENED" then LW:OnOpened()
  elseif event == "LOOT_CLOSED" then LW:OnClosed()
  elseif event == "LOOT_SLOT_CLEARED" then
    if LW:Active() then LW:HideOthers() LW.hideAgain = 2 LW:Refresh() end
    -- the game's window, opened by Take all: its button for that slot goes.
    -- (With pfUI or another loot addon the game's window gets no loot
    -- events of its own, so it kept showing what was looted.)
    if LW.gameWindow and LootFrame and LootFrame:IsShown() and LootFrame_Update then
      LootFrame.numLootItems = GetNumLootItems() or 0
      if not LootFrame.page then LootFrame.page = 1 end
      pcall(LootFrame_Update)
    end
  elseif event == "CHAT_MSG_LOOT" then LW:OnLootMsg(arg1)
  elseif event == "START_LOOT_ROLL" then LW:OnGroupRoll()
  elseif event == "LOOT_BIND_CONFIRM" then LW:OnBindConfirm(arg1)
  end
end)
ev:SetScript("OnUpdate", function()
  if LW.assignCheck and GetTime() >= LW.assignCheck then LW:CheckAssign() end
  if LW.takeCheck and GetTime() >= LW.takeCheck then LW:CheckTaken() end
  if LW.hideAgain then
    LW.hideAgain = LW.hideAgain - 1
    if LW:Active() then LW:HideOthers() end
    if LW.hideAgain <= 0 then LW.hideAgain = nil end
  end
end)

-- GLOBALS: sepgp_fx, sepgp, sepgp_lootWin, sepgp_ui, sepgp_anim, sepgp_rollsMod, sepgp_softresMod, sepgp_wishMod
-- GLOBALS: sepgp_prices, sepgp_progress, sepgp_discount, sepgp_scale, sepgp_textHeight
