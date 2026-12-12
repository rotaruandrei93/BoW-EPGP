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
-- Greens, coins and mats: one line under the items, with Take all.
-- Alt+click an item calls for bids as before; Shift+click links it, Ctrl+
-- click tries it on.
-- WoW 1.12 / Lua 5.0 compatible.

local LW = {}
sepgp_lootWin = LW

local W, PAD, ROW_H, MAXROWS = 400, 10, 46, 10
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
-- whether this window shows the gives to undo (master looter, not turned off)
function LW:ShowsGives() return isML() and pref("undoBar") ~= false and not self.hiding end
-- the give of an item that can still be undone, or the last one (a preview:
-- its sample give, which goes round again so it's always there)
function LW:GiveOf(e)
  if self.preview then
    local g = self.previewGive
    if not g then return nil end
    if GetTime() - g.at > (sepgp_undoGive and sepgp_undoGive.WINDOW or 600) - 10 then g.at = GetTime() end
    if not e or sameItem(e.link, g.link) then return g end
    return nil
  end
  local UG = sepgp_undoGive
  if not UG then return nil end
  if not e then return UG:Current() end
  return UG:For(e.link, (self.givenTo and self.givenTo[e.slot]) or (self.receivedBy and self.receivedBy[itemId(e.link) or 0]))
end
local function previewSays()
  if sepgp_fx and sepgp_fx.Toast then sepgp_fx:Toast("Preview: nothing is handed out.", true) end
end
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

-- snapshot when it opens; a slot handed out stays listed, greyed, with who got it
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
      if big(link, q) then table.insert(items, e) else table.insert(small, e) end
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
  if not i then say(name .. " can't receive loot (not in range, or not eligible). Trade it after.") return end
  self.givenTo = self.givenTo or {}
  self.givenTo[e.slot] = name
  GiveMasterLoot(e.slot, i)
  if sepgp.RecordGive then sepgp:RecordGive(e.link, name) end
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
    .. "  |cff606060(right-click a player to set)|r"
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
  for slot = (GetNumLootItems() or 0), 1, -1 do
    local tex, _, _, q = GetLootSlotInfo(slot)
    local link = GetLootSlotLink(slot)
    local coin = (LootSlotIsCoin and LootSlotIsCoin(slot)) or (tex and not link)
    if coin or (link and not big(link, q)) then
      sent = sent + 1
      if not coin and ml and (q or 0) >= threshold then
        if mine then
          self.givenTo[slot] = me()
          GiveMasterLoot(slot, mine)
        else
          blocked = blocked + 1
          sent = sent - 1
        end
      else
        self.taking[slot] = GetTime()
        LootSlot(slot)
      end
    end
  end
  if blocked > 0 then say("You can't receive master loot here (not eligible); " .. blocked .. " item(s) left.") end
  if sent == 0 and blocked == 0 then say("Take all: nothing below the bid line to take.") end
  -- check in a moment: anything the game wouldn't hand over, the game's window does
  if sent > 0 then self.takeCheck = GetTime() + 1.2 end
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
    if coin or (link and not big(link, q)) then left = left + 1 end
  end
  if left == 0 then return end
  self.gameWindow = true
  self.hideAgain = nil
  if LootFrame then
    -- the game sets its page when it opens the loot itself; with ours open
    -- it never did, and its window breaks on it (LootFrame.lua:166)
    if not LootFrame.page then LootFrame.page = 1 end
    if ShowUIPanel then pcall(ShowUIPanel, LootFrame) end
    if not LootFrame:IsShown() then LootFrame:Show() end
  end
  say("Take all: the game kept " .. left .. " thing(s) on the corpse; its loot window is open, click them there.")
end
function LW:OnBindConfirm(slot)
  local t = self.taking and self.taking[slot]
  if t and GetTime() - t < 5 and ConfirmLootSlot then
    self.taking[slot] = nil
    ConfirmLootSlot(slot)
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
  GameTooltip:Show()
end

function LW:Frame()
  if self.frame then return self.frame end
  local U = sepgp_ui
  local text, flat, button = U.text, U.flat, U.button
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
    -- a give still to undo: the bar at the top of the screen takes over
    local UG = sepgp_undoGive
    if UG and UG:Current() and pref("undoBar") ~= false then
      LW.hiding = true
      UG:ShowBar()
      LW.hiding = nil
    end
    -- a roll still running: its window stands on its own again
    local R = sepgp_rollsMod
    if R and R.frame and R.frame:IsShown() then R:Refresh() end
  end)
  table.insert(UISpecialFrames, "BoWEPGPLootWindow")
  f:Hide()

  local title = text(f, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -9)
  title:SetText("|cffffd100BoW-|r|cff2f8cffEPGP|r")
  local sub = text(f, "GameFontHighlightSmall", 0.8, 0.8, 0.8)
  sub:SetPoint("LEFT", title, "RIGHT", 6, 0)
  f.sub = sub
  local close = U.closeButton(f, function() f:Hide() end)
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
  local count = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
  count:SetPoint("RIGHT", close, "LEFT", -8, 0)
  f.count = count
  local line = f:CreateTexture(nil, "ARTWORK")
  line:SetTexture(0.2, 0.2, 0.23, 1)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -29)
  line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -29)

  f.rows = {}
  for i = 1, MAXROWS do
    local r = CreateFrame("Button", nil, f)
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
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", PAD + 42, -5)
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
    -- buttons (master looter): Call bids / Roll, and Give
    r.give = button(r, "Give", function(b)
      -- a roll's result, with Settings > Loot > "Award to the winner": one
      -- click to the next winner (right-click: the menu)
      -- a given item: Trade to (the one who got it trades it over)
      if b.row.undo and LW.preview then previewSays()
      elseif b.row.undo and sepgp_undoGive then sepgp_undoGive:MoveMenu(b, b.row.undo)
      elseif b.award and arg1 ~= "RightButton" and sepgp_rollsMod then sepgp_rollsMod:AwardNext() LW:Refresh()
      else LW:GiveMenu(b, b.row.e) end
    end)
    r.give:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.give.row = r
    r.give:SetHeight(20)
    r.give:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
    r.act = button(r, "Call bids", function()
      local row = this.row
      local e = row.e
      if row.actKind == "undo" then
        if LW.preview then previewSays()
        elseif sepgp_undoGive then sepgp_undoGive:Undo(row.undo) end
      elseif row.actKind == "bank" or row.actKind == "de" then
        local who = sendTarget(row.actKind)
        if who then LW:Give(e, who) end
      else
        LW:Start(e)
      end
    end)
    r.act.row = r
    r.act:SetHeight(20)
    r.act:SetPoint("RIGHT", r.give, "LEFT", -4, 0)
    -- the result of a roll: give it to the winner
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
    r:Hide()
    f.rows[i] = r
  end

  -- below the bid line
  local smallHead = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  smallHead:SetText("Below the bid line")
  f.smallHead = smallHead
  f.take = button(f, "Take all", function() LW:TakeAll() end)
  f.take:SetHeight(18)
  f.smallText = text(f, "GameFontHighlightSmall", 0.85, 0.85, 0.85, "LEFT")
  f.smallText:SetWidth(W - 2 * PAD) f.smallText.sepgpWidth = W - 2 * PAD
  -- the footer (master looter, EPGP)
  f.callAll = button(f, "Call bids on all, one by one", function() LW:CallAll() end)
  f.bankRest = button(f, "Bank / D/E the rest", function() LW:BankRest() end)
  f.hint = text(f, "GameFontDisableSmall", 0.5, 0.5, 0.52, "LEFT")
  f.hint:SetWidth(W - 2 * PAD) f.hint.sepgpWidth = W - 2 * PAD
  -- who gets Bank / D/E (master looter): set by right-clicking a player
  f.roles = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
  f.roles:SetWidth(W - 2 * PAD) f.roles.sepgpWidth = W - 2 * PAD
  -- the last give (master looter): Undo / Trade to, as the bar at the top
  -- of the screen does while this window is closed (undogive.lua)
  local lg = CreateFrame("Frame", nil, f)
  lg:SetHeight(40)
  lg.line = lg:CreateTexture(nil, "ARTWORK")
  lg.line:SetTexture(0.2, 0.2, 0.23, 1)
  lg.line:SetHeight(1)
  lg.line:SetPoint("TOPLEFT", lg, "TOPLEFT", 0, 0)
  lg.line:SetPoint("TOPRIGHT", lg, "TOPRIGHT", 0, 0)
  lg.head = text(lg, "GameFontNormalSmall", 1, 0.82, 0, "LEFT")
  lg.head:SetPoint("TOPLEFT", lg, "TOPLEFT", PAD, -6)
  lg.head:SetText("Last give")
  lg.close = U.closeButton(lg, function()
    local UG = sepgp_undoGive
    if LW.preview then LW.previewDismissed = true
    elseif UG then UG.dismissed = UG:Current() end
    LW:Refresh()
  end)
  lg.close:SetPoint("RIGHT", lg, "RIGHT", -PAD, -3)
  lg.trade = button(lg, "Trade to", function()
    local UG = sepgp_undoGive
    if LW.preview then previewSays()
    elseif UG then UG:MoveMenu(this, this:GetParent().g) end
  end)
  lg.trade:SetHeight(20)
  lg.trade:SetPoint("RIGHT", lg.close, "LEFT", -4, 0)
  lg.undo = button(lg, "Undo", function()
    local UG = sepgp_undoGive
    if LW.preview then previewSays()
    elseif UG then UG:Undo(this:GetParent().g) end
  end)
  lg.undo:SetHeight(20)
  lg.undo:SetPoint("RIGHT", lg.trade, "LEFT", -4, 0)
  lg.text = text(lg, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "LEFT")
  lg.text:SetPoint("TOPLEFT", lg.head, "BOTTOMLEFT", 0, -3)
  lg.text:SetPoint("RIGHT", lg.undo, "LEFT", -8, 0)
  lg.text:SetHeight(12)
  lg.text.sepgpTruncates = true
  lg:Hide()
  f.lastGive = lg

  -- live: the countdowns, and calling the next item
  local tick = 0
  f:SetScript("OnUpdate", function()
    -- the countdown bars move every frame (the rest 5 times a second: a bar
    -- moved only then jumped along in steps)
    for i = 1, MAXROWS do
      local r = f.rows[i]
      if r:IsShown() and r.bar:IsShown() and r.e then
        local UG = sepgp_undoGive
        local p = r.undo and UG and UG:Left(r.undo) / UG.WINDOW or LW:Progress(r.e)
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

-- Alt+click: call for bids (as on the game's loot window); Shift: link it;
-- Ctrl: try it on; a click (master looter): who to give it to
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
  if isML() then self:GiveMenu(row.give, e) end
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
  local left = 0
  for _, e in ipairs(items) do if present(e) then left = left + 1 end end
  f.count:SetText(string.format("%d item%s · %d left", table.getn(items), table.getn(items) == 1 and "" or "s", left))
  f.sub:SetText("Loot" .. (self.source and (" · |cffffffff" .. self.source .. "|r") or ""))
  local y = 30
  local myName = me()
  for i = 1, MAXROWS do
    local r, e = f.rows[i], items[i]
    if e then
      r.e = e
      local here = present(e)
      r.gone = not here
      local q = quality(e.quality)
      r.icon:SetTexture(e.tex or "Interface\\Icons\\INV_Misc_QuestionMark")
      r.iconFrame:SetVertexColor(q[1], q[2], q[3], 1)
      r.name:SetText("|cff" .. hex(q) .. "[" .. nameOf(e.link) .. "]|r" .. ((e.qty or 1) > 1 and (" x" .. e.qty) or ""))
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
      -- given in the last 10 minutes: Undo / Trade to on the row
      local UG = sepgp_undoGive
      local g = (not here) and ml and UG and self:ShowsGives() and self:GiveOf(e)
      r.undo = g or nil
      if g then
        r.info:SetText(string.format("|cff7bd88fGiven to|r %s  ·  |cffa8a8a8%s to undo|r", g.name, UG.Clock(UG:Left(g))))
        st, prog = nil, UG:Left(g) / UG.WINDOW
      end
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
      elseif g then
        kind = "undo"
      end
      if kind == "bank" or kind == "de" then
        local who, k = sendTarget(kind)
        if who then kind = k else kind = (kind == "bank") and nil or "roll" end
      end
      -- a roll's result, with Settings > Loot > "Award to the winner": Award
      local award = (not kind) and here and ml and won and sr and sepgp:OneClickAward() and true or false
      local giveLabel = (kind == "undo" and "Trade to") or (award and "Award") or "Give"
      if r.give.award ~= award or r.give.mode ~= giveLabel then
        r.give.award, r.give.mode = award, giveLabel
        r.give:SetLabel(giveLabel)
      end
      r.state:ClearAllPoints()
      if kind then
        r.actKind = kind
        r.act:SetLabel((kind == "undo" and "Undo") or (kind == "bank" and "Bank") or (kind == "de" and "D/E") or (kind == "roll" and "Roll") or "Call bids")
        showGive, showAct = true, true
        rightW = r.give:GetWidth() + r.act:GetWidth() + 4
        r.state:SetPoint("RIGHT", r.act, "LEFT", -6, 0)
      elseif here and ml and (not st or (won and sr)) then
        -- (hard-reserved, nobody to bank it; or a roll's result: Give only,
        -- or Award with Settings > Loot > "Award to the winner")
        showGive = true
        rightW = r.give:GetWidth()
        r.state:SetPoint("RIGHT", r.give, "LEFT", -6, 0)
      else
        r.state:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
      end
      sepgp_ui.ShowIf(r.act, showAct) sepgp_ui.ShowIf(r.give, showGive)
      r.state:SetText(st or "")
      local sw = (st and (r.state:GetStringWidth() or 0) + 6 or 0) + rightW
      local textW = W - (PAD + 42) - PAD - sw - 4
      r.name:SetWidth(textW) r.info:SetWidth(textW) r.tags:SetWidth(textW)
      if prog and prog > 0 then
        r.bar:SetWidth(math.max(1, (W - 2) * math.min(1, prog)))
        -- (green: the time left to undo; gold: bids or a roll)
        if g then r.bar:SetTexture(0.48, 0.85, 0.56, 0.8) else r.bar:SetTexture(1, 0.82, 0, 0.85) end
        r.bar:Show()
      else
        r.bar:Hide()
      end
      local mine = string.find(r.tags:GetText() or "", "your wishlist") or string.find(r.tags:GetText() or "", "you soft")
      r.base = mine and { 1, 0.82, 0, 0.06 } or { 1, 1, 1, 0 }
      r.bg:SetTexture(unpack(r.base))
      r:SetAlpha((here or g) and 1 or 0.5)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -y)
      r:Show()
      y = y + ROW_H
    else
      r.e = nil
      r:Hide()
    end
  end
  -- below the bid line
  local smalls = {}
  for _, e in ipairs(self.small or {}) do
    if present(e) then
      if e.coin then table.insert(smalls, "|cffffd100" .. (e.text or "coins") .. "|r")
      else
        local q = quality(e.quality)
        table.insert(smalls, "|cff" .. hex(q) .. nameOf(e.link) .. "|r" .. ((e.qty or 1) > 1 and (" x" .. e.qty) or ""))
      end
    end
  end
  if table.getn(smalls) > 0 then
    y = y + 6
    f.smallHead:ClearAllPoints()
    f.smallHead:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y - 3)
    f.smallHead:Show()
    f.take:ClearAllPoints()
    f.take:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -y)
    f.take:Show()
    y = y + 22
    f.smallText:SetText(table.concat(smalls, "  ·  "))
    f.smallText:ClearAllPoints()
    f.smallText:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    f.smallText:Show()
    y = y + math.max(14, sepgp_textHeight(f.smallText, 12)) + 4
  else
    f.smallHead:Hide() f.take:Hide() f.smallText:Hide()
  end
  -- the footer
  -- (shown or hidden only on a change: hiding mid-click loses the click)
  local showAll, showRest = false, false
  if ml and left > 0 then
    y = y + 6
    local all = sr and "Roll all, one by one" or "Call bids on all, one by one"
    f.callAll:SetLabel(self.queue and string.format("Stop (%d left)", table.getn(self.queue)) or all)
    f.callAll:ClearAllPoints()
    f.callAll:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    showAll = true
    if sepgp.GetNoBidRecipient and sepgp:GetNoBidRecipient() and table.getn(self:Rest() or {}) > 0 then
      f.bankRest:ClearAllPoints()
      f.bankRest:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -y)
      showRest = true
    end
    y = y + 26
  end
  sepgp_ui.ShowIf(f.callAll, showAll)
  sepgp_ui.ShowIf(f.bankRest, showRest)
  if ml then
    f.hint:SetText(sr and "Click an item: who to give it to · Shift+click: link it"
      or "Alt+click: call for bids · click: who to give it to · Shift+click: link it")
  else
    f.hint:SetText("Shift+click: link an item · Ctrl+click: try it on")
  end
  y = y + 4
  f.hint:ClearAllPoints()
  f.hint:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
  y = y + 16
  if ml and not (sepgp_anim and not sepgp_anim:Pref("lootRoles")) then
    f.roles:SetText(LW:RolesText())
    f.roles:ClearAllPoints()
    f.roles:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -y)
    f.roles:Show()
    y = y + 14
  else
    f.roles:Hide()
  end
  -- the last give, at the bottom
  local lg, UG = f.lastGive, sepgp_undoGive
  local last = lg and UG and self:ShowsGives() and self:GiveOf()
  -- (a give with its row in this window has its buttons there already)
  if last then
    for i = 1, MAXROWS do if f.rows[i]:IsShown() and f.rows[i].undo == last then last = nil break end end
  end
  if last and UG.dismissed ~= last and not (self.preview and self.previewDismissed) then
    lg.g = last
    lg.text:SetText(string.format("Gave %s to %s  |cffa8a8a8%s|r", last.link, last.name, UG.Clock(UG:Left(last))))
    y = y + 4
    lg:ClearAllPoints()
    lg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -y)
    lg:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -y)
    sepgp_ui.ShowIf(lg, true)
    y = y + 40
  elseif lg then
    lg.g = nil
    sepgp_ui.ShowIf(lg, false)
  end
  f:SetHeight(y)
  -- the roll under it follows (a result whose item was just given goes)
  local R = sepgp_rollsMod
  if R and R.frame and R.frame:IsShown() then R:Refresh() end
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
  self.source = (UnitExists("target") and UnitIsDead("target")) and UnitName("target") or nil
  self:Place(f)
  f:Show()
  self:HideOthers()
  -- (the game's window can open after this, in the same frame)
  self.hideAgain = 2
  self:Refresh()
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
  -- the given sample, as a give that can still be undone (its buttons do nothing)
  local given = items[4]
  self.previewGive = given and { link = given.link, name = me(), at = GetTime() - 6 } or nil
  self.previewDismissed = nil
  self.queue, self.queueOn, self.gameWindow, self.takeCheck = nil, nil, nil, nil
  self.source = "Ragnaros"
  self:Place(f)
  f:Show()
  self:Refresh()
  if sepgp_fx and sepgp_fx.Toast then sepgp_fx:Toast("Loot window preview: its buttons do nothing. Escape closes it.", true) end
end

-- in a preview, the actions only say so
-- (not Rest: it only lists what is left, and the window reads it to draw)
for _, name in ipairs({ "CallBids", "Give", "Roll", "GiveMenu", "Start", "CallAll", "TakeAll", "TakeAllNow", "BankRest" }) do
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
ev:SetScript("OnEvent", function()
  if event == "LOOT_OPENED" then LW:OnOpened()
  elseif event == "LOOT_CLOSED" then LW:OnClosed()
  elseif event == "LOOT_SLOT_CLEARED" then
    if LW:Active() then LW:HideOthers() LW.hideAgain = 2 LW:Refresh() end
  elseif event == "CHAT_MSG_LOOT" then LW:OnLootMsg(arg1)
  elseif event == "LOOT_BIND_CONFIRM" then LW:OnBindConfirm(arg1)
  end
end)
ev:SetScript("OnUpdate", function()
  if LW.takeCheck and GetTime() >= LW.takeCheck then LW:CheckTaken() end
  if LW.hideAgain then
    LW.hideAgain = LW.hideAgain - 1
    if LW:Active() then LW:HideOthers() end
    if LW.hideAgain <= 0 then LW.hideAgain = nil end
  end
end)

-- GLOBALS: sepgp_fx, sepgp, sepgp_lootWin, sepgp_ui, sepgp_anim, sepgp_rollsMod, sepgp_softresMod, sepgp_wishMod
-- GLOBALS: sepgp_prices, sepgp_progress, sepgp_discount, sepgp_scale, sepgp_textHeight
