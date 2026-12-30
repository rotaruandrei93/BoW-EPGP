-- pointsui.lua
-- The Points page and the EP/GP Log.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end
local W, WHITE, button, card, checkbox, dropdown = shared.W, shared.WHITE, shared.button, shared.card, shared.checkbox, shared.dropdown
local editbox, itemString, labelled, list, properName, text = shared.editbox, shared.itemString, shared.labelled, shared.list, shared.properName, shared.text

---------------------------------------------------------------------------
-- Points
---------------------------------------------------------------------------
local function raidCount(onlineOnly)
  local n = 0
  for i = 1, GetNumRaidMembers() do
    local name, _, _, level, _, _, _, online = GetRaidRosterInfo(i)
    if name and (tonumber(level) or 0) >= sepgp.VARS.minlevel and (online or not onlineOnly) then n = n + 1 end
  end
  return n
end

local function bossPresets()
  local out, seen = {}, {}
  local zone = GetRealZoneText and GetRealZoneText() or ""
  for name, e in pairs(SEPGP_BOSS_AWARDS or {}) do
    local key = e.encounter or name
    if e.zone == zone and not seen[key] then
      seen[key] = true
      table.insert(out, { text = string.format("Boss kill: %s (%d EP)", key, e.ep), reason = "Boss kill: " .. key, ep = e.ep })
      if e.hard then
        table.insert(out, { text = string.format("Boss kill: %s Hard Mode (%d EP)", key, e.hard.ep), reason = "Boss kill: " .. key .. " (Hard Mode)", ep = e.hard.ep })
      end
    end
  end
  table.sort(out, function(a, b) return a.text < b.text end)
  table.insert(out, 1, { text = "Raid EP", reason = "Raid EP" })
  return out
end

function UI.builders.points(p)
  local cw = (W - 28 - 14) / 2
  local K = UI.kit
  -- the head: Points, what's going on in the raid
  local head = K.head(p, "INV_Misc_Coin_01", "Points")
  p.head = head
  -- EP to the raid
  local a = card(p, "The Raid")
  a:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  a:SetWidth(cw) a:SetHeight(220)
  p.reason = { text = "Raid EP", reason = "Raid EP" }
  local reason = dropdown(a, cw - 24, function()
    local out = {}
    for _, pr in ipairs(bossPresets()) do
      local v = pr
      table.insert(out, { text = pr.text, value = v, checked = p.reason.text == pr.text })
    end
    return out
  end, function(v)
    p.reason = v
    if v.ep then p.amount:SetText(tostring(v.ep)) end
    p:Refresh()
  end)
  labelled(a, "Reason", reason, 12, -34)
  local amount = editbox(a, 80, function() p:UpdateLabels() end)
  labelled(a, "Amount", amount, 12, -76)
  p.amount = amount
  local online = checkbox(a, "Online raiders only", function(_, v)
    sepgp_raid_ep_online_only = v
    p:UpdateLabels()
  end)
  online:SetPoint("TOPLEFT", a, "TOPLEFT", 10, -120)
  local award = K.primary(a, "Award", function(this)
    local n = tonumber(amount:GetText() or "")
    if not n or n <= 0 or n >= sepgp.VARS.max or n ~= math.floor(n) then
      say(string.format("Enter a whole number of EP from 1 to %d.", sepgp.VARS.max - 1))
      return
    end
    if GetNumRaidMembers() == 0 then say("You are not in a raid.") return end
    sepgp:award_raid_ep(n, p.reason.reason)
    this:Flash()
    p:Refresh()
  end)
  award:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -152)
  p.reasonBtn, p.online, p.award = reason, online, award

  -- One player
  local b = card(p, "One Player")
  b:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0)
  b:SetWidth(cw) b:SetHeight(220)
  local player = editbox(b, 160, function() p:UpdateLabels() end)
  labelled(b, "Player", player, 12, -34)
  p.kind = "EP"
  -- EP or GP: one switch
  local kindSeg = K.seg(b, { { "EP", "EP" }, { "GP", "GP" } }, function(k) p.kind = k p:UpdateLabels() end, 22)
  kindSeg:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -78)
  local epBox, gpBox = kindSeg.btns.EP, kindSeg.btns.GP
  p.kindSeg = kindSeg
  local amt = editbox(b, 70, function() p:UpdateLabels() end)
  local amtL = text(b, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  amtL:SetText("Amount")
  amtL:SetPoint("LEFT", kindSeg, "RIGHT", 16, 0)
  amt:SetPoint("LEFT", amtL, "RIGHT", 6, 0)
  local why = editbox(b, cw - 24)
  labelled(b, "Reason (shows in the log)", why, 12, -108)
  local give = K.primary(b, "Give", function(this)
    local name = properName(player:GetText())
    local n = tonumber(amt:GetText() or "")
    if not name then say("Type a player name.") return end
    if not (sepgp:guildIndex(name) or sepgp:resolveExternalMain(name)) then
      say(string.format("%s is not in the guild (or a registered external main).", name))
      return
    end
    if not n or n == 0 or n ~= math.floor(n) or math.abs(n) >= sepgp.VARS.max then
      say(string.format("Enter a whole number from -%d to %d, not 0.", sepgp.VARS.max - 1, sepgp.VARS.max - 1))
      return
    end
    local r = why:GetText() or ""
    if r == "" then r = "Manual" end
    if p.kind == "EP" then
      sepgp:givename_ep(name, n, r)
    else
      sepgp:givename_gp(name, n, "", nil, r)
    end
    say(string.format("%+d %s to %s (%s).", n, p.kind, name, r))
    this:Flash()
    amt:SetText("")
    why:SetText("")
    p:UpdateLabels()
    sepgp:refreshPRTablets()
  end)
  give:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -152)
  p.player, p.amt, p.why, p.give, p.epBox, p.gpBox = player, amt, why, give, epBox, gpBox

  -- Boss-kill and on-time EP
  local c = card(p)
  c:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -14)
  c:SetWidth(cw) c:SetHeight(64)
  local ct = text(c, "GameFontNormal") ct:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -12) ct:SetText("Boss-kill EP")
  local cs = text(c, "GameFontDisableSmall", 0.66, 0.66, 0.66) cs:SetPoint("TOPLEFT", ct, "BOTTOMLEFT", 0, -4)
  local auto = checkbox(c, "Auto", function(_, v) sepgp_bossaward_auto = v p:Refresh() end)
  auto:SetPoint("RIGHT", c, "RIGHT", -50, 0)
  p.bossSub, p.bossAuto = cs, auto

  local o = card(p)
  o:SetPoint("TOPLEFT", c, "TOPRIGHT", 14, 0)
  o:SetWidth(cw) o:SetHeight(64)
  local ot = text(o, "GameFontNormal") ot:SetPoint("TOPLEFT", o, "TOPLEFT", 12, -12) ot:SetText("On-time EP")
  local os = text(o, "GameFontDisableSmall", 0.66, 0.66, 0.66) os:SetPoint("TOPLEFT", ot, "BOTTOMLEFT", 0, -4)
  os:SetWidth(cw - 120) os:SetJustifyH("LEFT")
  local now = button(o, "Award now", function()
    if sepgp_ontime and sepgp_ontime.Command then sepgp_ontime.Command("now") end
  end)
  now:SetPoint("RIGHT", o, "RIGHT", -12, 0)
  p.onSub = os

  -- Standby / bench (standby.lua)
  local SB = sepgp_standbyMod
  local sb = card(p)
  sb:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, -14)
  sb:SetWidth(W - 28) sb:SetHeight(76)
  local st = text(sb, "GameFontNormal") st:SetPoint("TOPLEFT", sb, "TOPLEFT", 12, -12) st:SetText("Standby")
  local names = text(sb, "GameFontHighlightSmall", 0.81, 0.81, 0.81, "LEFT")
  names:SetPoint("TOPLEFT", st, "BOTTOMLEFT", 0, -6)
  names:SetWidth(330) names:SetHeight(36)
  -- (the Blizzard look's buttons are wider: the row is placed from the
  -- card's right side, the note wraps before it)
  local blzRow = UI.Blizz()
  if names.SetJustifyV then names:SetJustifyV("TOP") end
  local sbName = editbox(sb, 110)
  if not blzRow then sbName:SetPoint("TOPLEFT", sb, "TOPLEFT", 360, -10) end
  local sbAdd = button(sb, "Add", function()
    if SB:Add(sbName:GetText()) then sbName:SetText("") end
    p:Refresh()
  end)
  if not blzRow then sbAdd:SetPoint("LEFT", sbName, "RIGHT", 6, 0) end
  local sbRemove = button(sb, "Remove", function()
    local n = properName(sbName:GetText())
    if n then SB:Remove(n) sbName:SetText("") end
    p:Refresh()
  end)
  if not blzRow then sbRemove:SetPoint("LEFT", sbAdd, "RIGHT", 6, 0) end
  local sbClear = K.armed(button(sb, "Clear", nil, true), function() SB:Clear() p:Refresh() end)
  if not blzRow then sbClear:SetPoint("LEFT", sbRemove, "RIGHT", 6, 0) end
  local sbOnline = button(sb, "Add online", function()
    local n = 0
    for _, name in ipairs(sepgp_toolsMod:OnlineNotInRaid()) do
      if not SB:Has(name) and SB:Add(name) then n = n + 1 end
    end
    say(n > 0 and string.format("%d online guild members added to standby.", n) or "Nobody online to add: every level 60 main online is in the raid or on standby.")
    p:Refresh()
  end)
  if blzRow then
    sbOnline:SetPoint("TOPRIGHT", sb, "TOPRIGHT", -12, -10)
    sbClear:SetPoint("RIGHT", sbOnline, "LEFT", -4, 0)
    sbRemove:SetPoint("RIGHT", sbClear, "LEFT", -4, 0)
    sbAdd:SetPoint("RIGHT", sbRemove, "LEFT", -4, 0)
    sbName:SetPoint("RIGHT", sbAdd, "LEFT", -6, 0)
    local used = 12 + 18 + 6 + 110
    for _, o in ipairs({ sbOnline, sbClear, sbRemove, sbAdd }) do used = used + (o:GetWidth() or 60) end
    names:SetWidth(math.max(160, (W - 28) - 12 - used - 12))
  else
    sbOnline:SetPoint("LEFT", sbClear, "RIGHT", 6, 0)
  end
  p.sbOnline = sbOnline
  local sbInclude = checkbox(sb, "Gets raid EP", function(_, v)
    sepgp_standby_raid_ep = v
    p:Refresh()
  end)
  if blzRow then sbInclude:SetPoint("TOPLEFT", sbName, "BOTTOMLEFT", -4, -8)
  else sbInclude:SetPoint("TOPLEFT", sb, "TOPLEFT", 356, -42) end
  local sbGive = K.primary(sb, "Give EP to Standby", function(this)
    local n = tonumber(amount:GetText() or "")
    if not n or n <= 0 or n ~= math.floor(n) then say("Enter the EP amount in the EP to the raid box.") return end
    local got = sepgp:award_standby_ep(n, "Standby EP")
    if got == 0 then say("Nobody on standby (outside the raid).") else say(string.format("%d EP to %d on standby.", n, got)) this:Flash() end
    p:Refresh()
  end)
  sbGive:SetPoint("TOPRIGHT", sb, "TOPRIGHT", -12, -44)
  p.sbName, p.sbAdd, p.sbRemove, p.sbClear, p.sbInclude, p.sbGive, p.sbNames = sbName, sbAdd, sbRemove, sbClear, sbInclude, sbGive, names

  function p:Prefill(name, kind)
    self.player:SetText(name or "")
    self.kind = kind or "EP"
    self:UpdateLabels()
    self.amt:SetFocus()
  end

  function p:UpdateLabels()
    local onlineOnly = sepgp_raid_ep_online_only ~= false
    self.online:SetChecked(onlineOnly)
    local inRaid = GetNumRaidMembers() > 0
    local n = tonumber(self.amount:GetText() or "") or 0
    local count = raidCount(onlineOnly)
    local off = raidCount(false) - raidCount(true)
    self.online.labelText:SetText(onlineOnly and off > 0 and string.format("Online raiders only (%d offline skipped)", off) or "Online raiders only")
    if self.online.FitHit then self.online:FitHit() end
    local standby = (sepgp_standbyMod and sepgp_standbyMod:IncludeInRaidEP()) and table.getn(sepgp_standbyMod:NotInRaid()) or 0
    local extra = standby > 0 and string.format(" + %d standby", standby) or ""
    self.award:SetLabel(inRaid and string.format("Award %d EP to %d raiders%s", n, count, extra) or "Award EP (not in a raid)")
    local sbn = table.getn(sepgp_standbyMod:NotInRaid())
    self.sbGive:SetLabel(string.format("Give %d EP to %d on standby", n, sbn))
    self.sbGive:SetEnabledState(n > 0 and sbn > 0)
    self.award:SetEnabledState(inRaid and n > 0)
    self.kindSeg:Set(self.kind)
    local who = properName(self.player:GetText()) or "player"
    local a = tonumber(self.amt:GetText() or "") or 0
    self.give:SetLabel(string.format("Give %+d %s to %s", a, self.kind, who))
    self.give:SetEnabledState(a ~= 0 and who ~= "player")
  end

  function p:Refresh()
    self.reasonBtn:SetLabel(self.reason.text)
    if (self.amount:GetText() or "") == "" then
      self.amount:SetText(tostring(self.reason.ep or sepgp:suggestedAwardEP() or 0))
    end
    self.bossAuto:SetChecked(sepgp_bossaward_auto and true or false)
    self.bossSub:SetText(sepgp_bossaward_auto and "Awarded automatically after the loot is handed out"
      or "Asks after the last item is handed out")
    local s = sepgp_ontime and sepgp_ontime.Summary and sepgp_ontime:Summary()
    self.onSub:SetText(s or "Needs the RaidCalendar addon")
    local sbNames = sepgp_standbyMod:Names()
    self.sbNames:SetText(table.getn(sbNames) > 0 and ("On standby: " .. table.concat(sbNames, ", "))
      or "Nobody on standby. Add players who are ready to come but not in the raid.")
    self.sbInclude:SetChecked(sepgp_standbyMod:IncludeInRaidEP())
    self:UpdateLabels()
    -- the head's line: the raid now
    local inRaid = GetNumRaidMembers() > 0
    local n = table.getn(sepgp_standbyMod:NotInRaid())
    self.head:Set(nil, (inRaid and string.format("%d in the raid", raidCount(false)) or "Not in a raid")
      .. (n > 0 and string.format(" · %d on standby", n) or "") .. (sepgp_bossaward_auto and " · boss-kill EP automatic" or ""))
  end
end

---------------------------------------------------------------------------
-- EP/GP Log
---------------------------------------------------------------------------
-- kind: nil (all), "EP", "GP" or "LOOT" (items only)
function UI:OpenLog(name, kind)
  self:Open("log")
  local p = self.pages.log
  if p then p.filter:SetText(name or "") p.kindFilter = kind p:Refresh() end
end

function UI.builders.log(p)
  local H = sepgp_historyMod
  local K = UI.kit
  -- the head: EP/GP Log, how many, Find Player; the bar: what to show
  local head = K.head(p, "INV_Misc_Note_02", "EP/GP Log")
  local filter = K.find(head, 150, function() p:Refresh() end, "Find Player")
  local bar = K.bar(p)
  local showL = K.lbl(bar, "Show")
  p.kindFilter, p.since = nil, nil
  local kinds = dropdown(bar, 110, function()
    return { { text = "EP and GP", value = false, checked = not p.kindFilter },
             { text = "EP Only", value = "EP", checked = p.kindFilter == "EP" },
             { text = "GP Only", value = "GP", checked = p.kindFilter == "GP" },
             { text = "Loot Only", value = "LOOT", checked = p.kindFilter == "LOOT" } }
  end, function(v) p.kindFilter = v or nil p:Refresh() end)
  kinds.squeeze = true
  local SINCE = { { false, "Any Time" }, { 7, "This Week" }, { 30, "Last 30 Days" } }
  local since = dropdown(bar, 110, function()
    local out = {}
    for _, o in ipairs(SINCE) do table.insert(out, { text = o[2], value = o[1], checked = (p.since or false) == o[1] }) end
    return out
  end, function(v) p.since = v or nil p:Refresh() end)
  since.squeeze = true
  -- one player's PR over the last 8 weeks: a bar a week, oldest first
  local trend = CreateFrame("Frame", nil, bar)
  trend:SetWidth(200) trend:SetHeight(20)
  trend.gap = 16
  trend:EnableMouse(true)
  trend.label = text(trend, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  trend.label:SetPoint("LEFT", trend, "LEFT", 0, 0)
  trend.label:SetText("PR, 8 weeks")
  trend.bars = {}
  for b = 1, 9 do
    local t = trend:CreateTexture(nil, "ARTWORK")
    t:SetTexture(WHITE)
    UI.AccentTex(t, 0.75)
    t:SetWidth(6)
    t:SetPoint("BOTTOMLEFT", trend, "BOTTOMLEFT", 66 + (b - 1) * 8, 1)
    trend.bars[b] = t
  end
  trend.value = text(trend, "GameFontHighlightSmall")
  trend.value:SetPoint("LEFT", trend, "LEFT", 66 + 9 * 8 + 4, 0)
  trend:SetScript("OnEnter", function()
    if not this.points then return end
    GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("PR at the end of each week", 1, 0.82, 0)
    for _, pt in ipairs(this.points) do
      GameTooltip:AddDoubleLine(date("%b %d", pt.t), pt.pr and string.format("%.2f", pt.pr) or "-", 0.8, 0.8, 0.8, 1, 1, 1)
    end
    GameTooltip:Show()
  end)
  trend:SetScript("OnLeave", function() GameTooltip:Hide() end)
  trend:Hide()
  p.trend = trend
  function p:ShowTrend(name)
    local pts = name and sepgp:guildIndex(name) and sepgp_insights:PRTrend(name, 8)
    if not pts then trend:Hide() trend.points = nil return end
    local lo, hi
    for _, pt in ipairs(pts) do
      if pt.pr then lo = math.min(lo or pt.pr, pt.pr) hi = math.max(hi or pt.pr, pt.pr) end
    end
    for b, pt in ipairs(pts) do
      local bar = trend.bars[b]
      if pt.pr then
        local k = (hi > lo) and ((pt.pr - lo) / (hi - lo)) or 0.5
        bar:SetHeight(3 + 15 * k)
        bar:SetAlpha(b == table.getn(pts) and 1 or 0.6)
        bar:Show()
      else
        bar:Hide()
      end
    end
    local first
    for _, pt in ipairs(pts) do if pt.pr and not first then first = pt.pr end end
    trend.value:SetText(string.format("%.2f > %.2f", first or 0, pts[table.getn(pts)].pr or 0))
    trend.points = pts
    trend:Show()
  end

  bar:Set({ showL, kinds, since, trend })
  p.bar = bar

  -- the list: click a line to pick it; what it can do is in the strip
  local L = list(p, {
    { title = "Time", width = 76 }, { title = "Player", width = 140 },
    { title = "Change", width = 66, justify = "RIGHT" }, { title = "For", width = 290 },
    -- (an undone line says so after who gave it: a column of its own ran
    -- past the list's edge)
    { title = "By", width = 130 },
  }, 19)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, UI.Blizz() and -86 or -78) -- (the game's column tabs stand taller)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 34)
  L.onClick = function(row, item, mouse)
    if mouse == "RightButton" then return end
    p.sel = (p.sel ~= item.entry) and item.entry or nil
    p:Refresh()
  end
  -- the strip: the picked entry, Move and Undo (officers)
  local strip = K.strip(p)
  local move = button(strip, "Move to Another Player", function() if p.sel then sepgp:confirmMove(p.sel) end end)
  local undo = K.primary(strip, "Undo", function() if p.sel then sepgp:confirmUndo(p.sel) end end)
  strip:Set({}, { move, undo })
  p.strip, p.undo, p.move = strip, undo, move
  L.onEnter = function(row, item)
    local e = item.entry
    local s = itemString(e.item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    if s then
      GameTooltip:SetHyperlink(s)
    else
      GameTooltip:AddLine(H:describe(e), 1, 0.82, 0)
      local shown = 0
      for _, r in ipairs(item.rows) do
        if shown < 30 then
          GameTooltip:AddLine(string.format("%s %+d", (r[3] and r[3] ~= r[1]) and (r[1] .. " (" .. r[3] .. ")") or r[1], r[2]), 1, 1, 1)
        end
        shown = shown + 1
      end
      if shown > 30 then GameTooltip:AddLine(string.format("and %d more", shown - 30), 0.66, 0.66, 0.66) end
    end
    GameTooltip:AddLine(string.format("by %s, %s", e.by, date("%b/%d %H:%M", e.t)), 0.66, 0.66, 0.66)
    GameTooltip:Show()
  end
  p.list, p.filter = L, filter

  function p:Refresh()
    local name = self.filter:GetText() or ""
    if name == "" then name = nil end
    local officer = admin()
    local l = H:store()
    local data = {}
    local after = self.since and (time() - self.since * 86400) or nil
    local selItem
    for i = table.getn(l), 1, -1 do
      local e = l[i]
      local rows = name and H:rowsFor(e, name) or e.rows
      local kindOk = (not self.kindFilter) or e.kind == self.kindFilter
        or (self.kindFilter == "LOOT" and e.kind == "GP" and e.item and e.item ~= "")
      if after and (e.t or 0) < after then kindOk = false end
      if kindOk and ((e.kind == "NOTE" and not name) or table.getn(rows) > 0) then
        local change = H:changeText(e, rows)
        if e.undone then change = "|cff808080" .. change .. "|r"
        elseif e.undoOf then change = "|cffffd100" .. change .. "|r"
        elseif e.kind == "EP" then change = "|cff7bd88f" .. change .. "|r"
        elseif e.kind == "GP" then change = "|cffff8a6a" .. change .. "|r" end
        local forText = (e.kind == "NOTE") and ("|cffffd100" .. (e.reason or "") .. "|r") or H:forText(e)
        if e.undoOf then forText = "|cffcfcfcfundo: |r" .. forText end
        local picked = self.sel == e
        table.insert(data, { entry = e, rows = rows, officer = officer, key = e.id,
          alpha = e.undone and 0.55 or 1, bg = picked and UI.SelBg() or nil,
          cells = { "|cffa8a8a8" .. date("%b/%d %H:%M", e.t) .. "|r", H:whoText(e, rows), change, forText,
            "|cffa8a8a8" .. (e.by or "") .. "|r" .. (e.undone and "  |cffff8a8aUndone|r" or "") } })
      end
    end
    self.list:SetData(data)
    self:ShowTrend(name)
    head:Set(nil, string.format("%d entries · shared with the guild", table.getn(data)))
    local labels = { EP = "EP Only", GP = "GP Only", LOOT = "Loot Only" }
    kinds:SetLabel(labels[self.kindFilter or ""] or "EP and GP")
    for _, o in ipairs(SINCE) do if (self.since or false) == o[1] then since:SetLabel(o[2]) end end
    bar:Place()
    -- the strip: what's picked, and what an officer can do with it
    local e = self.sel
    local found = false
    for _, d in ipairs(data) do if d.entry == e then found = true end end
    if not found then e, self.sel = nil, nil end
    local can = officer and e and H:canUndo(e)
    K.vis(undo, officer) K.vis(move, officer)
    undo:SetEnabledState(can and true or false)
    move:SetEnabledState((can and e.kind == "GP" and table.getn(e.rows) == 1) and true or false)
    if e then
      strip:Say("Selected: " .. H:whoText(e, e.rows) .. " " .. H:changeText(e, e.rows) .. (e.item and e.item ~= "" and (" " .. e.item) or ""))
    else
      strip:Say(officer and "Click a line to Undo it or move it to another player." or "Shared with the guild: every officer's changes, as they happen.")
    end
    strip:Place()
  end
end
