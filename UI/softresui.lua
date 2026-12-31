-- softresui.lua
-- The Soft-Res page: loot mode, the import, and who reserved what.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local function say(msg) sepgp:defaultPrint(msg) end
local W, button, card, checkbox, dropdown, editbox = shared.W, shared.button, shared.card, shared.checkbox, shared.dropdown, shared.editbox
local flat, list, text, uname = shared.flat, shared.list, shared.text, shared.uname

---------------------------------------------------------------------------
-- Soft-res: loot mode, the soft-reserve import, and who reserved what
---------------------------------------------------------------------------
local function buildSetup(p)
  local SR, R = sepgp_softresMod, sepgp_rollsMod
  local K = UI.kit
  local PW = W - 28
  -- the head: Soft-Res, the switch back to the sheets, "..." for the rest
  local head = K.head(p, "Spell_Holy_SealOfMight", "Soft-Res")
  p.head = head
  local seg = K.headSeg(head, { { "reserve", "Sheet" }, { "setup", "Loot Master Tools" } }, function(key)
    local page = UI.pages.softres
    page:ShowView(key) page:Refresh()
  end)
  seg:Set("setup", true)
  p.seg = seg
  local function clearAll() SR:Clear() p:Refresh() end
  p.clear = { click = clearAll }
  K.headMore(head, function()
    return {
      { text = "Roll Window", func = function() R:ShowWindow(GetNumLootItems() > 0 and R:LootItems() or nil) end },
      { text = "Clear the Soft-Reserves", danger = true, func = clearAll },
    }
  end)
  head:PlaceMore()
  -- (the old way back to the sheets: the switch now)
  p.back = { click = function() seg.btns.reserve:GetScript("OnClick")() end }

  -- three cards side by side: how loot goes out, what happens by itself,
  -- where the soft-reserves come from
  local GAPC = 8
  local CW = math.floor((PW - 2 * GAPC) / 3)
  local CH = 140
  local function box(i, title, sub)
    local c = card(p, title)
    c:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (CW + GAPC), -44)
    c:SetWidth(CW) c:SetHeight(CH)
    local s = text(c, "GameFontHighlightSmall", 0.6, 0.6, 0.6, "LEFT")
    s.SetText = nil
    s:SetPoint("TOPLEFT", c, "TOPLEFT", 12, -28)
    s:SetWidth(CW - 24) s:SetHeight(12)
    s.sepgpTruncates = true
    s:SetText(sub)
    return c
  end
  local c1 = box(1, "How Loot Goes Out", "For this raid.")
  local ml = K.lbl(c1, "Mode")
  ml:SetPoint("TOPLEFT", c1, "TOPLEFT", 12, -54)
  local mode = dropdown(c1, CW - 24 - 44, function()
    local m = SR:Mode()
    return { { text = "Auto (soft-reserve in ZG, AQ20, Lower Kara)", value = "auto", checked = m == "auto" },
             { text = "EPGP bids", value = "epgp", checked = m == "epgp" },
             { text = "Soft-reserve rolls", value = "sr", checked = m == "sr" } }
  end, function(v) SR:SetMode(v) p:Refresh() end)
  mode:SetPoint("TOPLEFT", c1, "TOPLEFT", 56, -48)
  local secL = K.lbl(c1, "Roll")
  secL:SetPoint("TOPLEFT", c1, "TOPLEFT", 12, -80)
  local secs = editbox(c1, 36, function()
    local n = tonumber(this:GetText() or "")
    if n and n >= 3 and n <= 60 then sepgp_roll_seconds = n end
  end)
  secs:SetPoint("TOPLEFT", c1, "TOPLEFT", 56, -75)
  local sL = text(c1, "GameFontHighlightSmall", 0.6, 0.6, 0.6)
  sL.SetText = nil
  sL:SetText("s")
  sL:SetPoint("LEFT", secs, "RIGHT", 4, 0)
  local announce = checkbox(c1, "List loot in raid chat", function(_, v) sepgp_roll_announce = v end)
  announce:SetPoint("TOPLEFT", c1, "TOPLEFT", 8, -96)
  local popup = checkbox(c1, "Roll popup for raiders", function(_, v) sepgp_roll_popup = v end)
  popup:SetPoint("TOPLEFT", c1, "TOPLEFT", 8, -116)

  -- RollFor's automation (autoloot.lua): only where its ticks sit changed
  local c2 = box(2, "Automatic", "What happens by itself, as before.")
  local autoLoot = checkbox(c2, "Auto-loot trash to me", function(_, v) sepgp_autoloot = v end)
  autoLoot:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -50)
  local autoMaster = checkbox(c2, "Master loot before a boss is pulled", function(_, v) sepgp_auto_master = v end)
  autoMaster:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -72)
  local autoGroup = checkbox(c2, "Group loot once the boss is looted", function(_, v) sepgp_auto_group = v end)
  autoGroup:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -94)
  -- main spec +1 (plusone.lua), and who has how many
  local plusOne = checkbox(c2, "+1 for main spec wins", function(_, v) sepgp_plusOne:SetOn(v) p:Refresh() end)
  plusOne:SetPoint("TOPLEFT", c2, "TOPLEFT", 8, -116)
  local ones = button(c2, "+1s", function(b) sepgp_plusOne:Menu(b) end)
  ones:SetHeight(20)
  ones:SetPoint("TOPRIGHT", c2, "TOPRIGHT", -10, -116)
  p.plusOne, p.ones = plusOne, ones

  -- import
  local a = box(3, "Import Soft-Reserves", "Paste an export, or pick a sheet.")
  local box = CreateFrame("EditBox", uname("SRImport"), a)
  box:SetMultiLine(false)
  box:SetAutoFocus(false)
  if box.SetMaxLetters then box:SetMaxLetters(0) end
  box:SetFontObject(GameFontHighlightSmall)
  box:SetTextInsets(6, 6, 0, 0)
  flat(box, 0.02, 0.02, 0.03, 1, 0.27, 0.27, 0.29)
  box:SetHeight(22)
  box:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -48)
  box:SetWidth(CW - 24)
  box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
  -- select what's there, so a paste replaces it instead of adding to it
  box:SetScript("OnEditFocusGained", function() this:HighlightText() end)
  box:SetScript("OnEnterPressed", function() this:ClearFocus() end)
  local imp = K.primary(a, "Import", function()
    local okImp, why = SR:Import(box:GetText())
    if okImp then
      box:SetText("")
      local i = SR:Info()
      say(string.format("Soft-reserves imported: %d players.", i.players))
      if this and this.Flash then this:Flash() end
    else
      say(why)
      -- select the text, so the next paste replaces it instead of going into it
      box:SetFocus()
      box:HighlightText()
    end
    p:Refresh()
  end)
  imp:SetHeight(22)
  -- or the guild's own SR sheets (Calendar tab): pick one, the rolls use it
  -- and follow its picks
  local SS = sepgp_srsheet
  local localSR = dropdown(a, CW - 24, function()
    local out = {}
    local cur = SS:Applied()
    for _, s in ipairs(SS:List()) do
      table.insert(out, { text = string.format("%s %s (%d)", date("%b %d", s.raidAt or time()), s.title or s.zone or "?", SS:Count(s)),
        value = s.id, checked = cur and cur.id == s.id })
    end
    if table.getn(out) == 0 then table.insert(out, { text = "No local SR sheet yet", title = true }) end
    table.insert(out, { text = "New sheet...", value = "new" })
    return out
  end, function(v)
    if v == "new" then
      local page = UI.pages.softres
      page:ShowView("reserve")
      page.reserve.sel = "new"
      UI:ShowTab("softres", "reserve")
      return
    end
    local s = SS:Get(v)
    if not s then return end
    SS:UseForRaid(s)
    say(string.format("Soft-reserves from the local SR sheet %s: %d players.", s.title or s.zone or "?", SS:Count(s)))
    p:Refresh()
  end)
  localSR:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -76)
  imp:SetPoint("TOPRIGHT", a, "TOPRIGHT", -12, -106)
  local remind = button(a, "Remind", function()
    local n = SR:Remind()
    say(n > 0 and string.format("Whispered %d raiders who haven't soft-reserved.", n) or "Everyone in the raid has soft-reserved.")
  end)
  remind:SetHeight(22)
  remind:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -106)

  -- misspelled names: a reservation counts for the raider it was meant for
  local nm = card(p, "Names That Didn't Match")
  nm:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44 - CH - GAPC)
  nm:SetWidth(PW) nm:SetHeight(76)
  local nmSub = text(nm, "GameFontHighlightSmall", 0.6, 0.6, 0.6, "LEFT")
  nmSub.SetText = nil
  nmSub:SetPoint("LEFT", nm.title, "RIGHT", 10, 0)
  nmSub:SetText("a reserve under another name: type it, then the raider it counts for")
  local resName = editbox(nm, 130)
  resName:SetPoint("TOPLEFT", nm, "TOPLEFT", 12, -30)
  local isL = text(nm, "GameFontHighlightSmall", 0.6, 0.6, 0.6)
  isL:SetText("counts for")
  isL:SetPoint("LEFT", resName, "RIGHT", 8, 0)
  local raider = editbox(nm, 130)
  raider:SetPoint("LEFT", isL, "RIGHT", 8, 0)
  local match = K.primary(nm, "Match", function()
    local okM, why = SR:Match(resName:GetText(), raider:GetText())
    if okM then resName:SetText("") raider:SetText("") else say(why) end
    p:Refresh()
  end)
  match:SetHeight(22)
  match:SetPoint("LEFT", raider, "RIGHT", 8, 0)
  local unmatch = button(nm, "Unmatch", function()
    if (resName:GetText() or "") ~= "" then SR:Unmatch(resName:GetText()) resName:SetText("") end
    p:Refresh()
  end, true)
  unmatch:SetHeight(22)
  unmatch:SetPoint("LEFT", match, "RIGHT", 6, 0)
  local matched = text(nm, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  matched:SetPoint("TOPLEFT", nm, "TOPLEFT", 12, -58)
  matched:SetWidth(PW - 24) matched:SetHeight(12)
  matched.sepgpTruncates = true
  -- how the soft-reserves stand: who is missing, who has none
  local info = text(p, "GameFontHighlightSmall", 0.66, 0.66, 0.66, "LEFT")
  info:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 2, -6)
  info:SetWidth(PW - 4)
  local L = list(p, { { title = "Item", width = 240 }, { title = "Soft-reserved by", width = 460 } }, 14)
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44 - 140 - 8 - 76 - 34)
  L:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 18)
  L.onEnter = function(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    GameTooltip:Show()
  end
  local note = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  note:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)
  note:SetText("Grey = not in the raid. Master looter: open a corpse to list and roll its loot.")
  -- the slash commands: on the head's tooltip
  head:EnableMouse(true)
  head:SetScript("OnEnter", function()
    GameTooltip:SetOwner(this, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine("Soft-Res: Loot Master Tools")
    GameTooltip:AddLine("/rf, /rr, /fr, /cr, /rfal", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  head:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p.mode, p.box, p.import, p.list, p.info, p.secs, p.announce = mode, box, imp, L, info, secs, announce
  p.remind, p.localSR = remind, localSR
  p.autoLoot, p.autoMaster, p.autoGroup, p.popup = autoLoot, autoMaster, autoGroup, popup
  p.resName, p.raider, p.match, p.unmatch, p.matched = resName, raider, match, unmatch, matched

  function p:Refresh()
    mode:SetLabel(SR:ModeText())
    -- the head's line: how loot goes out, who loots, what is imported
    local lm = sepgp.lootMasterName and sepgp:lootMasterName()
    local parts = { SR:ModeText() }
    if lm then table.insert(parts, "master looter: " .. lm) end
    table.insert(parts, SR:HasData() and string.format("%d players soft-reserved", SR:Info().players)
      or "no soft-reserves (every item is a free roll)")
    head:Set(nil, table.concat(parts, "  ·  "))
    local sheet = sepgp_srsheet:Applied()
    self.localSR:SetLabel(sheet and ("Local: " .. (sheet.title or sheet.zone or "?")) or "Use a local SR sheet")
    secs:SetText(tostring(R:Seconds()))
    announce:SetChecked(sepgp_roll_announce ~= false)
    autoLoot:SetChecked(sepgp_autoloot ~= false)
    autoMaster:SetChecked(sepgp_auto_master ~= false)
    autoGroup:SetChecked(sepgp_auto_group ~= false)
    self.plusOne:SetChecked(sepgp_plusOne:Enabled())
    local nOnes = table.getn(sepgp_plusOne:List())
    ones:SetLabel(nOnes > 0 and string.format("+1s (%d)", nOnes) or "+1s")
    UI.ShowIf(ones, sepgp_plusOne:Enabled())
    ones:SetEnabledState(sepgp:lootMaster())
    popup:SetChecked(sepgp_roll_popup ~= false)
    local m, maybe = SR:MatchText()
    local ms = (m ~= "") and ("Matched: " .. m) or "No names matched."
    if maybe ~= "" then ms = ms .. "  |cffffd100Maybe: " .. maybe .. "|r" end
    self.matched:SetText(ms)
    local data = {}
    for _, r in ipairs(SR:Rows()) do
      table.insert(data, { id = r.id, cells = { "|cffc08cff" .. r.name .. "|r", r.who } })
    end
    self.list:SetData(data)
    if SR:HasData() then
      local i = SR:Info()
      local sheet = sepgp_srsheet:Applied()
      local s = sheet and string.format("%d players%s, from the local SR sheet (follows its picks).", i.players,
          i.zone and (" in " .. i.zone) or "")
        or string.format("%d players%s, imported %s.", i.players, i.zone and (" in " .. i.zone) or "",
        date("%b %d %H:%M", i.at or time()))
      local wrong = SR:WrongRaid()
      if wrong then s = s .. "  |cffff4040These are for " .. wrong .. ", not " .. (GetRealZoneText() or "?") .. "!|r" end
      if GetNumRaidMembers() > 0 then
        local away = SR:Absent()
        -- a few names, then a count, so the line stays one line
        local function few(t)
          if table.getn(t) <= 5 then return table.concat(t, ", ") end
          return table.concat(t, ", ", 1, 4) .. string.format(" and %d more", table.getn(t) - 4)
        end
        if table.getn(away) > 0 then s = s .. "  |cffff8a6aNot in the raid: " .. few(away) .. "|r" end
        local none = SR:NoReserve()
        if table.getn(none) > 0 then s = s .. "  |cffffd100No reserve: " .. few(none) .. "|r" end
      end
      remind:SetLabel(string.format("Remind (%d)", table.getn(SR:NoReserve())))
      remind:SetEnabledState(table.getn(SR:NoReserve()) > 0)
      self.info:SetText(s)
    else
      self.info:SetText("No soft-reserves imported. Without them, every item is a free roll (MS / OS / TMOG).")
      remind:SetLabel("Remind")
      remind:SetEnabledState(false)
    end
  end
end

-- The Soft-res tab, the one place for soft-reserves:
--  reserve: the sheets; everyone picks their items here (calendarui.lua's
--           sheet panel, the sheets only)
--  setup:   the loot master's side (its Loot master tools button, for
--           everyone): loot mode, the raidres import, the sheet in use,
--           name matching

-- the Soft-res page on a sheet ("s:<id>"), picking its items; or on a new
-- one ("new"), for a Calendar raid
function UI:GoSoftRes(sel, event)
  self:ShowTab("softres", "reserve")
  local rv = self.pages.softres.reserve
  rv.sel, rv.viewing = sel, false
  rv.newEvent = sel == "new" and event or nil
  rv.newRaid = nil
  local s = sel ~= "new" and sepgp_srsheet:Get(string.sub(sel or "", 3))
  rv.picking = s and not sepgp_srsheet:IsLockedFor(s) and true or false
  rv:Refresh()
end

function UI.builders.softres(p)
  local K = UI.kit
  local S = CreateFrame("Frame", nil, p)
  S:SetAllPoints(p)
  buildSetup(S)
  -- the setup's parts, reachable from the page as before (p.mode, p.info...)
  for k, v in pairs(S) do
    if type(k) == "string" and k ~= "Refresh" and k ~= "ShowView" and p[k] == nil then p[k] = v end
  end
  local Rv = CreateFrame("Frame", nil, p)
  Rv:SetAllPoints(p)
  Rv.srOnly = true
  UI.builders.calendar(Rv)
  p.setup, p.reserve = S, Rv
  local st = UI:State()
  p.view = st.srView == "setup" and "setup" or "reserve"
  function p:ShowView(v) p.view = v st.srView = v end
  function p:Refresh()
    S:Refresh()
    -- (each view's switch on itself; it slides there from the other's)
    if p.view == "setup" then Rv:Hide() S:Show() K.segArrive(S.seg, "Soft-Res", "setup")
    else S:Hide() Rv:Show() Rv:Refresh() K.segArrive(Rv.seg, "Soft-Res", "reserve") end
  end
end
