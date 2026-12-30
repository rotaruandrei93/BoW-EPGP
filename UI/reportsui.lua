-- reportsui.lua
-- The small windows: errors, an item's price, alts, and the reports (raid
-- check, versions, decay preview, checklist and the rest).
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local A = sepgp_anim
local function admin() return sepgp._isAdmin() end
local function say(msg) sepgp:defaultPrint(msg) end
local ago, button, card, classText, closeButton, editbox = shared.ago, shared.button, shared.card, shared.classText, shared.closeButton, shared.editbox
local flat, labelled, list, pct, text, uname = shared.flat, shared.labelled, shared.list, shared.pct, shared.text, shared.uname

---------------------------------------------------------------------------
-- Errors caught (diag.lua) and the last self-check, as text to copy
---------------------------------------------------------------------------
function UI:Errors()
  local D = sepgp_diag
  local f = self.errorsFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPErrors", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(520) f:SetHeight(370)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPErrors")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText("Errors and self-check")
    f.title = t
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local bg = card(f)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 74)
    local sf = CreateFrame("ScrollFrame", uname("Scroll"), bg)
    sf:SetPoint("TOPLEFT", bg, "TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -8, 8)
    local box = CreateFrame("EditBox", uname("ErrorsBox"), sf)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetWidth(480) box:SetHeight(240)
    box:SetMaxLetters(0)
    box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function() this:HighlightText() end)
    -- read only: typing puts the text back
    box:SetScript("OnTextChanged", function() if f.text and this:GetText() ~= f.text then this:SetText(f.text) end end)
    sf:SetScrollChild(box)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function()
      local max = math.max(0, box:GetHeight() - this:GetHeight())
      UI.ScrollTo(this, math.max(0, math.min(max, this:GetVerticalScroll() - (arg1 or 0) * 30)))
    end)
    bg:EnableMouse(true)
    bg:SetScript("OnMouseUp", function() box:SetFocus() end)
    local copy = button(f, "Select all", function() box:SetFocus() box:HighlightText() end)
    copy:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    local hint = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    hint:SetPoint("LEFT", copy, "RIGHT", 8, 0)
    hint:SetText("then Ctrl+C")
    local clear = button(f, "Clear errors", function() D:Clear() f:Refresh() end, true)
    clear:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
    local run = button(f, "Run self-check", function()
      D:SelfCheckCommand()
      f:Show()
      f:Refresh()
    end)
    run:SetPoint("RIGHT", clear, "LEFT", -6, 0)
    -- a problem report: what happened (typed here) and everything else
    local whatL = text(f, "GameFontHighlightSmall")
    whatL:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 50)
    whatL:SetText("What happened?")
    local what = editbox(f, 250)
    what:SetPoint("LEFT", whatL, "RIGHT", 8, 0)
    what:SetMaxLetters(200)
    local report = button(f, "Copy report", function() D:ReportCommand(what:GetText()) end)
    report:SetPoint("LEFT", what, "RIGHT", 6, 0)
    f.box, f.copy, f.clear, f.run, f.what, f.report = box, copy, clear, run, what, report
    -- the report in the box, selected, ready for Ctrl+C
    function f:ShowReport(note)
      if note and note ~= "" then self.what:SetText(note) end
      self.title:SetText("Problem report")
      self.text = D:Report(self.what:GetText())
      self.box:SetText(self.text)
      local lines = 1
      for _ in string.gfind(self.text, "\n") do lines = lines + 1 end
      self.box:SetHeight(math.max(240, lines * 14 + 20))
      A:Open(self)
      self.box:SetFocus()
      self.box:HighlightText()
    end
    function f:Refresh()
      self.title:SetText("Errors and self-check")
      local parts = { D:Text() }
      local sc = D:SelfCheckText()
      if sc then table.insert(parts, 1, sc) table.insert(parts, 2, "") end
      self.text = table.concat(parts, "\n")
      self.box:SetText(self.text)
      local lines = 1
      for _ in string.gfind(self.text, "\n") do lines = lines + 1 end
      self.box:SetHeight(math.max(240, lines * 14 + 20))
    end
    self.errorsFrame = f
  end
  A:Open(f)
  f:Refresh()
  return f
end

---------------------------------------------------------------------------
-- An item's GP price and priority note, for the guild (iteminfo.lua)
---------------------------------------------------------------------------
function UI:ItemDialog(id)
  if not admin() then say("Item prices and notes are set by officers.") return end
  local IT = sepgp_itemInfo
  id = IT:IdFrom(id)
  if not id then return end
  local f = self.itemFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPItemFrame", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(380) f:SetHeight(196)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPItemFrame")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetWidth(330) t:SetJustifyH("LEFT")
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local list = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -30)
    local gp = editbox(f, 80)
    labelled(f, "GP price (empty = price list)", gp, 12, -48)
    local prio = editbox(f, 356)
    labelled(f, "Priority note (bid window)", prio, 12, -92)
    local save = button(f, "Save for the guild", function()
      local v = gp:GetText() or ""
      if v ~= "" and not tonumber(v) then say("The GP price must be a number, or empty.") return end
      if IT:Set(f.id, v ~= "" and tonumber(v) or nil, prio:GetText()) then
        say("Saved and sent to the guild.")
        f:Hide()
        UI:RefreshSoon()
      end
    end)
    save:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    local clear = button(f, "Clear", function() gp:SetText("") prio:SetText("") end, true)
    clear:SetPoint("LEFT", save, "RIGHT", 6, 0)
    local by = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "RIGHT")
    by:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 16)
    f.title, f.list, f.gp, f.prio, f.save, f.by = t, list, gp, prio, save, by
    self.itemFrame = f
  end
  f.id = id
  f.title:SetText(sepgp_wishMod and sepgp_wishMod:Name(id) or ("Item " .. id))
  local lp = sepgp_prices:ListPrice(id)
  f.list:SetText(lp and string.format("Price list: %d GP (raid tier %s)", lp, tostring(sepgp_progress)) or "Not in the price list")
  local e = IT:Get(id)
  f.gp:SetText(e and e.gp and tostring(e.gp) or "")
  f.prio:SetText(e and e.note or "")
  f.by:SetText(e and e.by and string.format("Last set by %s, %s", e.by, ago(e.ts)) or "")
  A:Open(f)
  return f
end

---------------------------------------------------------------------------
-- Alts: link an alt to its main ({Main} in the alt's officer note)
---------------------------------------------------------------------------
local ALTS_W = 440
function UI:OpenAlts()
  if not admin() then say("Linking alts is for officers.") return end
  local f = self.altsFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPAltsFrame", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(ALTS_W) f:SetHeight(440)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPAltsFrame")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText("Alts")
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local alt = editbox(f, 120)
    labelled(f, "Alt", alt, 12, -34)
    local main = editbox(f, 120)
    labelled(f, "Main", main, 142, -34)
    local link = button(f, "Link", function()
      if sepgp:linkAlt(alt:GetText(), main:GetText()) then alt:SetText("") main:SetText("") end
      f:Refresh()
    end)
    link:SetPoint("TOPLEFT", f, "TOPLEFT", 272, -48)
    -- a player changes main: the new one takes over the points
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetTexture(0.15, 0.15, 0.17, 1) rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -80) rule:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -80)
    local plan
    local oldMain = editbox(f, 120, function() plan() end)
    labelled(f, "Old main", oldMain, 12, -88)
    local newMain = editbox(f, 120, function() plan() end)
    labelled(f, "New main", newMain, 142, -88)
    local move = button(f, "Change main", function()
      if sepgp:changeMain(oldMain:GetText(), newMain:GetText()) then oldMain:SetText("") newMain:SetText("") end
      f:Refresh()
    end)
    move:SetPoint("TOPLEFT", f, "TOPLEFT", 272, -102)
    local planText = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    planText:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -130)
    planText:SetWidth(ALTS_W - 24) planText:SetJustifyH("LEFT")
    function plan()
      if (oldMain:GetText() or "") == "" or (newMain:GetText() or "") == "" then
        planText:SetText("The new main takes over the EP and GP; the old main becomes their alt.")
        move:SetEnabledState(false)
        return
      end
      local pl, why = sepgp:changeMainPlan(oldMain:GetText(), newMain:GetText())
      if pl then
        planText:SetText(string.format("|cffffffff%s gets %d EP / %d GP; %s becomes their alt%s.|r", pl.new, pl.ep, pl.gp, pl.old,
          table.getn(pl.alts) > 0 and (", and so do " .. table.concat(pl.alts, ", ")) or ""))
      else
        planText:SetText("|cffff8a6a" .. why .. "|r")
      end
      move:SetEnabledState(pl and true or false)
    end
    f.oldMain, f.newMain, f.move, f.planText, f.plan = oldMain, newMain, move, planText, plan
    -- Main: a name and " (other guild)" on one line
    local L = list(f, { { title = "Alt", width = 110 }, { title = "Main", width = 190 }, { title = "", width = 70, justify = "RIGHT" } },
      12, function(row)
        row.unlink = button(row, "Unlink", function() sepgp:unlinkAlt(row.item.alt) f:Refresh() end, true)
        row.unlink:SetHeight(16)
        row.unlink:SetPoint("RIGHT", row, "RIGHT", -2, 0)
      end)
    L:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -152)
    L:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 40)
    local note = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66, "LEFT")
    note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 10)
    note:SetWidth(ALTS_W - 24)
    note:SetText("Writes {Main} into the alt's note. A main in another guild: {X:Main}, the alt holds their points.")
    f.alt, f.main, f.link, f.list = alt, main, link, L
    function f:Refresh()
      local data = {}
      for _, r in ipairs(sepgp:altLinks()) do
        local mainCell = r.external and (r.main .. " |cffa8a8a8(other guild)|r") or classText(r.main, r.mainClass)
        table.insert(data, { alt = r.alt, cells = { classText(r.alt, r.altClass), mainCell, "" } })
      end
      self.list:SetData(data)
      self.plan()
    end
    self.altsFrame = f
  end
  A:Open(f)
  f:Refresh()
  return f
end

---------------------------------------------------------------------------
-- Report dialogs: a list in its own small window (raid check, decay
-- preview, note space). o = { key=, title=, columns=, rows=function() ->
-- list data, note=function() -> text, buttons={ {label, fn} }, width= }
---------------------------------------------------------------------------
UI.reports = {}

function UI:Report(o)
  local f = self.reports[o.key]
  if not f then
    local w = o.width or 460
    f = CreateFrame("Frame", "BoWEPGPReport_" .. o.key, UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(w) f:SetHeight(o.height or 380)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPReport_" .. o.key)
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText(o.title)
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local prev = close
    f.buttons = {}
    for i = table.getn(o.buttons or {}), 1, -1 do
      local spec = o.buttons[i]
      local b = button(f, spec[1], function() spec[2](f) f:Refresh() end)
      b:SetHeight(20)
      b:SetPoint("RIGHT", prev, "LEFT", -6, 0)
      prev = b
      f.buttons[i] = b
    end
    local L = list(f, o.columns, 20, o.decorate)
    L:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -38)
    L:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 40)
    local note = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    note:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 8)
    note:SetWidth(w - 24) note:SetHeight(28) note:SetJustifyH("LEFT")
    if note.SetJustifyV then note:SetJustifyV("BOTTOM") end
    f.list, f.note, f.o = L, note, o
    function f:Refresh()
      self.list:SetData(self.o.rows())
      self.note:SetText(self.o.note and self.o.note() or "")
      if self.o.onRefresh then self.o.onRefresh(self) end
    end
    self.reports[o.key] = f
  end
  A:Open(f)
  f:Refresh()
  return f
end

local STATE_TEXT = {
  none = "|cffff8a6aNo BoW-EPGP|r", old = "|cffffd100Old version|r", offline = "|cffa8a8a8Offline|r",
  waiting = "|cffa8a8a8Waiting|r", ok = "|cff7bd88fOK|r",
}

-- who in the raid has the addon, and which version
function UI:RaidCheck()
  local T = sepgp_toolsMod
  if not T:RaidCheck() then return end
  local f = self:Report({ key = "raidcheck", title = "Raid addon check", width = 420,
    columns = { { title = "Name", width = 140 }, { title = "Version", width = 90 }, { title = "", width = 130 } },
    buttons = { { "Whole guild", function() UI:GuildVersions() end }, { "Check again", function() T:RaidCheck() end } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:CheckRows()) do
        table.insert(out, { cells = { classText(r.name, r.class), r.version or "-", STATE_TEXT[r.state] } })
      end
      return out
    end,
    note = function()
      local n, without, old = 0, 0, 0
      for _, r in ipairs(T:CheckRows()) do
        n = n + 1
        if r.state == "none" then without = without + 1 elseif r.state == "old" then old = old + 1 end
      end
      if T.check and GetTime() - T.check.at < T.WAIT then return "Asking the raid..." end
      return string.format("%d in the raid: %d without the addon, %d on an older version.", n, without, old)
    end })
  T.onChange = function() if f:IsShown() then f:Refresh() end end
  -- refresh once more when the wait is over (no answer = no addon)
  f.wait = T.WAIT + 0.1
  f:SetScript("OnUpdate", function()
    if not this.wait then return end
    this.wait = this.wait - (arg1 or 0)
    if this.wait <= 0 then this.wait = nil this:Refresh() end
  end)
  return f
end

-- who in the guild runs which version (for officers: who to remind)
local function ago(t)
  local d = math.floor((time() - (t or 0)) / 86400)
  if d <= 0 then return "Today" elseif d == 1 then return "Yesterday" end
  return d .. " days ago"
end
function UI:GuildVersions()
  local T = sepgp_toolsMod
  local f = self:Report({ key = "guildversions", title = "BoW-EPGP versions in the guild", width = 440,
    columns = { { title = "Name", width = 140 }, { title = "Version", width = 130 }, { title = "Last seen", width = 100 } },
    buttons = { { "Ask the guild", function() T:AskGuild() end } },
    rows = function()
      local out = {}
      for _, r in ipairs((T:GuildRows())) do
        local v = r.old and ("|cffffd100" .. r.version .. "|r") or r.version
        table.insert(out, { cells = { classText(r.name, r.class), v, ago(r.at) } })
      end
      return out
    end,
    note = function()
      if T.guildAsked and GetTime() - T.guildAsked < 6 then return "Asking the guild..." end
      local rows, without = T:GuildRows()
      local old = 0
      for _, r in ipairs(rows) do if r.old then old = old + 1 end end
      return string.format("%d on an older version (yellow, at the top). %d guild members haven't been seen with BoW-EPGP. "
        .. "Versions are heard when people log in; Ask the guild asks whoever is online now.", old, without)
    end })
  T.onGuildChange = function() if f:IsShown() then f:Refresh() end end
  f.wait = 6.1
  f:SetScript("OnUpdate", function()
    if not this.wait then return end
    this.wait = this.wait - (arg1 or 0)
    if this.wait <= 0 then this.wait = nil this:Refresh() end
  end)
  return f
end

-- everyone's EP, GP and PR after the next decay
function UI:DecayPreview()
  local T = sepgp_toolsMod
  return self:Report({ key = "decay", title = "Decay preview", width = 560,
    columns = { { title = "Name", width = 130 }, { title = "EP", width = 80, justify = "RIGHT" },
      { title = "GP", width = 80, justify = "RIGHT" }, { title = "PR", width = 100, justify = "RIGHT" },
      { title = "", width = 100 } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:DecayPreview()) do
        table.insert(out, { cells = { classText(r.name, r.class),
          string.format("%d |cffa8a8a8>|r %d", r.ep, r.ep2), string.format("%d |cffa8a8a8>|r %d", r.gp, r.gp2),
          string.format("%.2f |cffa8a8a8>|r |cffffd100%.2f|r", r.pr, r.pr2),
          r.belowMin and "|cffff8a6aBelow min EP|r" or "" },
          bg = r.belowMin and { 1, 0.3, 0.2, 0.1 } or nil })
      end
      return out
    end,
    note = function()
      local n = 0
      for _, r in ipairs(T:DecayPreview()) do if r.belowMin then n = n + 1 end end
      return string.format("Decay of %s%%, nothing changed yet. Minimum EP is %d: %d would fall below it.",
        pct(1 - (sepgp_decay or sepgp.VARS.decay)), sepgp_minep or 0, n)
    end })
end

-- the items of this raid that raiders have on their wishlists
function UI:WantedTonight()
  local WL = sepgp_wishMod
  local zone = GetRealZoneText and GetRealZoneText() or ""
  local f = self:Report({ key = "wanted", title = "Wanted tonight", width = 560,
    columns = { { title = "Item", width = 190 }, { title = "GP", width = 36, justify = "RIGHT" }, { title = "Wanted by", width = 280 } },
    buttons = { { "Ask the raid", function() WL:Ask() end } },
    rows = function()
      local out = {}
      for _, it in ipairs(WL:Wanted(GetRealZoneText())) do
        table.insert(out, { id = it.id, cells = { "|cffc08cff" .. it.name .. "|r" .. (it.prio and (" |cffffd100(" .. it.prio .. ")|r") or ""),
          it.gp and tostring(it.gp) or "-", table.concat(it.who, ", ") } })
      end
      return out
    end,
    note = function()
      local z = GetRealZoneText and GetRealZoneText() or ""
      if not (sepgp_prices.ZoneItems and sepgp_prices:ZoneItems(z)) then
        return "Go into a raid with a price list (MC, Onyxia, BWL, ES, AQ40, Naxx, Upper Kara) to see this."
      end
      local n = 0
      for _ in pairs(WL.raid) do n = n + 1 end
      return string.format("%s: %d raiders with the addon told us their wishlist. Raiders send it when they enter; Ask the raid sends it again.", z, n)
    end })
  f.list.onEnter = function(row, item)
    GameTooltip:SetOwner(row, "ANCHOR_CURSOR")
    GameTooltip:SetHyperlink("item:" .. item.id .. ":0:0:0")
    GameTooltip:Show()
  end
  return f
end

-- players with points and no raid EP for some weeks: reset, or make an alt
function UI:Inactive()
  local T = sepgp_toolsMod
  local f
  local function weeksBtn(n)
    return { n .. " weeks", function() T.inactiveWeeks = n end }
  end
  f = self:Report({ key = "inactive", title = "Inactive players", width = 520,
    columns = { { title = "Name", width = 120 }, { title = "EP", width = 50, justify = "RIGHT" },
      { title = "GP", width = 50, justify = "RIGHT" }, { title = "Last raid", width = 90 }, { title = "", width = 120 } },
    buttons = { weeksBtn(4), weeksBtn(8), weeksBtn(12), { "Reset all listed", function()
      local names = {}
      for _, r in ipairs((T:Inactive())) do table.insert(names, r.name) end
      if table.getn(names) == 0 then return end
      UI._resetNames = names
      StaticPopup_Show("BOWEPGP_RESET_INACTIVE", table.getn(names), sepgp.VARS.basegp)
    end } },
    decorate = function(row)
      row.reset = button(row, "Reset", function()
        T:ResetPlayers({ row.item.name })
        say(string.format("%s reset to 0 EP / %d GP (backup saved; undo in the log).", row.item.name, sepgp.VARS.basegp))
        f:Refresh()
      end, true)
      row.reset:SetHeight(16)
      row.reset:SetPoint("RIGHT", row, "RIGHT", -2, 0)
      row.alt = button(row, "Make alt", function()
        local a = UI:OpenAlts()
        a.alt:SetText(row.item.name)
        a.main:SetFocus()
      end)
      row.alt:SetHeight(16)
      row.alt:SetPoint("RIGHT", row.reset, "LEFT", -4, 0)
    end,
    rows = function()
      local out = {}
      for _, r in ipairs((T:Inactive())) do
        table.insert(out, { name = r.name, cells = { classText(r.name, r.class) .. (r.ext and (" |cffa8a8a8(" .. r.ext .. ")|r") or ""),
          tostring(r.ep), tostring(r.gp), r.last and ago(r.last) or "|cffa8a8a8not in the log|r", "" } })
      end
      return out
    end,
    note = function()
      local rows, oldest = T:Inactive()
      local s = string.format("No raid EP for %d weeks: %d players. Reset = 0 EP / %d GP, logged, backup first.",
        T.inactiveWeeks, table.getn(rows), sepgp.VARS.basegp)
      if oldest > time() - T.inactiveWeeks * 7 * 86400 then
        s = s .. " |cffff8a6aThe log only goes back " .. ago(oldest) .. ": it may list active players.|r"
      end
      return s
    end,
    onRefresh = function(fr)
      for i, b in ipairs(fr.buttons) do
        if i <= 3 then b.bgColor = (T.inactiveWeeks == i * 4) and { 0.3, 0.25, 0.08 } or { 0.16, 0.14, 0.06 }
          b:SetBackdropColor(b.bgColor[1], b.bgColor[2], b.bgColor[3], 1) end
      end
    end })
  return f
end

StaticPopupDialogs["BOWEPGP_RESET_INACTIVE"] = {
  text = "|cffff0000Reset %d inactive players to 0 EP / %d GP?|r\nA backup is saved first, and the log can undo it.",
  button1 = TEXT(OKAY),
  button2 = TEXT(CANCEL),
  OnAccept = function()
    local n = sepgp_toolsMod:ResetPlayers(UI._resetNames or {})
    UI._resetNames = nil
    say(string.format("%d players reset.", n))
    if UI.reports.inactive and UI.reports.inactive:IsShown() then UI.reports.inactive:Refresh() end
  end,
  OnCancel = function() UI._resetNames = nil end,
  timeout = 0, whileDead = 1, exclusive = 1, showAlert = 1, hideOnEscape = 1,
}

-- everyone's EP/GP as text to keep in Discord, and pasting one back
function UI:BackupText()
  if not admin() then say("Backups are for officers.") return end
  local f = self.backupTextFrame
  if not f then
    f = CreateFrame("Frame", "BoWEPGPBackupText", UIParent)
    if sepgp_scale then sepgp_scale(f, "ui") end
    f:SetWidth(460) f:SetHeight(300)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() this:StartMoving() end)
    f:SetScript("OnDragStop", function() this:StopMovingOrSizing() end)
    flat(f, 0.03, 0.03, 0.04, 0.97, 0.29, 0.29, 0.32)
    table.insert(UISpecialFrames, "BoWEPGPBackupText")
    local t = text(f, "GameFontNormal")
    t:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
    t:SetText("Backup as text")
    local close = closeButton(f)
    close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -8)
    local bg = card(f)
    bg:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -36)
    bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 64)
    local sf = CreateFrame("ScrollFrame", uname("Scroll"), bg)
    sf:SetPoint("TOPLEFT", bg, "TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", bg, "BOTTOMRIGHT", -8, 8)
    local box = CreateFrame("EditBox", uname("BackupBox"), sf)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetWidth(420) box:SetHeight(180)
    box:SetMaxLetters(0)
    box:SetScript("OnEscapePressed", function() this:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function() this:HighlightText() end)
    sf:SetScrollChild(box)
    bg:EnableMouse(true)
    bg:SetScript("OnMouseUp", function() box:SetFocus() end)
    local info = text(f, "GameFontDisableSmall", 0.66, 0.66, 0.66)
    info:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 40)
    info:SetWidth(436) info:SetJustifyH("LEFT")
    local export = button(f, "Copy current EP/GP", function()
      local s, n = sepgp:exportBackupText()
      box:SetText(s)
      box:SetFocus()
      box:HighlightText()
      info:SetText(string.format("%d members. Ctrl+C now, and paste it somewhere safe (Discord).", n))
    end)
    export:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 12)
    local import = button(f, "Add as a backup", function()
      local b, why = sepgp:importBackupText(box:GetText())
      if not b then info:SetText("|cffff8a6a" .. why .. "|r") return end
      info:SetText(string.format("|cff7bd88fAdded: the backup from %s, %d members, %d differ from now.|r Use Restore on it to put it back.",
        b.date, b.count, sepgp:backupDiff(b)))
      if UI.pages.backups then UI.pages.backups:Refresh() end
    end)
    import:SetPoint("LEFT", export, "RIGHT", 6, 0)
    f.box, f.info, f.export, f.import = box, info, export, import
    self.backupTextFrame = f
  end
  f.box:SetText("")
  f.info:SetText("Copy the current EP/GP as text, or paste a copied text and add it as a backup.")
  A:Open(f)
  return f
end

-- officer notes close to the 31-character limit
function UI:NoteSpace()
  local T = sepgp_toolsMod
  return self:Report({ key = "notes", title = "Officer note space", width = 440,
    columns = { { title = "Name", width = 110 }, { title = "Officer note", width = 210 }, { title = "Left", width = 50, justify = "RIGHT" } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:NoteSpace()) do
        local c = r.left <= 1 and "ff8a6a" or "ffd100"
        table.insert(out, { cells = { r.name, r.note, string.format("|cff%s%d|r", c, r.left) } })
      end
      return out
    end,
    note = function()
      local n = table.getn(T:NoteSpace())
      if n == 0 then return string.format("Every officer note has more than %d characters free.", T.NOTE_WARN) end
      return string.format("%d notes have %d or fewer of 31 characters left. EP and GP grow a digit as they rise; shorten the free text.", n, T.NOTE_WARN)
    end })
end

-- start of the raid: what to look at before the first pull (tools.lua)
local CHECK_MARK = { ok = "|cff7bd88fOK|r", warn = "|cffff8a6aLook|r", info = "|cffa8a8a8-|r" }
function UI:Checklist()
  local T = sepgp_toolsMod
  if GetNumRaidMembers() > 0 then T:RaidCheck() end
  local f = self:Report({ key = "checklist", title = "Start of raid checklist", width = 560, height = 360,
    columns = { { title = "", width = 40 }, { title = "Check", width = 110 }, { title = "", width = 370 } },
    buttons = { { "Check again", function() if GetNumRaidMembers() > 0 then T:RaidCheck() end end } },
    rows = function()
      local out = {}
      for _, r in ipairs(T:Checklist()) do
        table.insert(out, { cells = { CHECK_MARK[r.state], r.what, r.text } })
      end
      return out
    end,
    note = function()
      local n = 0
      for _, r in ipairs(T:Checklist()) do if r.state == "warn" then n = n + 1 end end
      return n == 0 and "Nothing to look at. Have a good raid!" or string.format("%d to look at.", n)
    end })
  T.onChange = function() if f:IsShown() then f:Refresh() end end
  f.wait = T.WAIT + 0.1
  f:SetScript("OnUpdate", function()
    if not this.wait then return end
    this.wait = this.wait - (arg1 or 0)
    if this.wait <= 0 then this.wait = nil this:Refresh() end
  end)
  return f
end

-- end of the raid: one line in raid chat (asks first)
function UI:ThankRaid()
  local line = sepgp_insights:WrapUpLine()
  if GetNumRaidMembers() == 0 then say("You are not in a raid. It would say: " .. line) return end
  StaticPopupDialogs["BOWEPGP_THANK_RAID"] = {
    text = "Say in raid chat?\n\n" .. line, button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function() SendChatMessage(line, "RAID") end,
    timeout = 0, whileDead = 1, hideOnEscape = 1,
  }
  StaticPopup_Show("BOWEPGP_THANK_RAID")
end

-- officer notes against the EP/GP log (guard.lua)
function UI:CheckNotes()
  local G = sepgp_guard
  if not G:Checkpoint() then G:Mark() end
  local function result() local r, why, e = G:Compare() return r, why, e end
  return self:Report({ key = "checknotes", title = "Officer notes against the log", width = 470,
    columns = { { title = "Name", width = 110 }, { title = "Note", width = 75, justify = "RIGHT" },
      { title = "Log says", width = 75, justify = "RIGHT" }, { title = "Difference", width = 170 } },
    buttons = { { "Start again from now", function() G:Mark() end } },
    rows = function()
      local out = {}
      local r = result()
      for _, x in ipairs(r and r.rows or {}) do
        local d = {}
        if x.ep ~= x.lep then table.insert(d, string.format("%+d EP", x.ep - x.lep)) end
        if x.gp ~= x.lgp then table.insert(d, string.format("%+d GP", x.gp - x.lgp)) end
        table.insert(out, { name = x.name, cells = { x.name, x.ep .. ":" .. x.gp, x.lep .. ":" .. x.lgp,
          "|cffff8a6a" .. table.concat(d, ", ") .. "|r" } })
      end
      return out
    end,
    note = function()
      local r, why, e = result()
      if why == "everyone" then
        return string.format("%s on %s changed everyone's points after the starting point. Start again from now.",
          e.reason or "A decay", date("%b %d", e.t))
      elseif not r then
        return "No officer notes to check yet."
      elseif table.getn(r.rows) == 0 then
        return string.format("Every note matches the log since %s (%d awards).", r.since, r.entries)
      end
      return string.format("%d notes don't match the log since %s: changed by hand, or an award missing from your log. "
        .. "Their EP/GP Log shows what was given.", table.getn(r.rows), r.since)
    end })
end

-- for the files after this one
shared.agoText = ago
