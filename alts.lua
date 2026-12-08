local T = AceLibrary("Tablet-2.0")
local D = AceLibrary("Dewdrop-2.0")
local C = AceLibrary("Crayon-2.0")

local BC = AceLibrary("Babble-Class-2.2")
local L = AceLibrary("AceLocale-2.2"):new("shootyepgp")

sepgp_alts = sepgp:NewModule("sepgp_alts", "AceDB-2.0")

function sepgp_alts:OnEnable()
  if not T:IsRegistered("sepgp_alts") then
    T:Register("sepgp_alts",
      "children", function()
        T:SetTitle(L["BoW-EPGP alts"])
        self:OnTooltipUpdate()
      end,
      "showTitleWhenDetached", true,
      "showHintWhenDetached", true,
      "cantAttach", true,
      "menu", function()
        D:AddLine(
          "text", L["Refresh"],
          "tooltipText", L["Refresh window"],
          "func", function() sepgp_alts:Refresh() end
        )
      end      
    )
  end
  if not T:IsAttached("sepgp_alts") then
    T:Open("sepgp_alts")
  end
end

function sepgp_alts:OnDisable()
  T:Close("sepgp_alts")
end

function sepgp_alts:Refresh()
  T:Refresh("sepgp_alts")
end

function sepgp_alts:setHideScript()
  local i = 1
  local tablet = getglobal(string.format("Tablet20DetachedFrame%d",i))
  while (tablet) and i<100 do
    if tablet.owner ~= nil and tablet.owner == "sepgp_alts" then
      sepgp:make_escable(string.format("Tablet20DetachedFrame%d",i),"add")
      tablet:SetScript("OnHide",nil)
      tablet:SetScript("OnHide",function()
          if not T:IsAttached("sepgp_alts") then
            T:Attach("sepgp_alts")
            this:SetScript("OnHide",nil)
          end
        end)
      break
    end    
    i = i+1
    tablet = getglobal(string.format("Tablet20DetachedFrame%d",i))
  end
end

function sepgp_alts:Top()
  if T:IsRegistered("sepgp_alts") and (T.registry.sepgp_alts.tooltip) then
    T.registry.sepgp_alts.tooltip.scroll=0
  end  
end

function sepgp_alts:Toggle(forceShow)
  self:Top()
  if T:IsAttached("sepgp_alts") then
    T:Detach("sepgp_alts") -- show
    if (T:IsLocked("sepgp_alts")) then
      T:ToggleLocked("sepgp_alts")
    end
    self:setHideScript()
  else
    if (forceShow) then
      sepgp_alts:Refresh()
    else
      T:Attach("sepgp_alts") -- hide
    end
  end
end

function sepgp_alts:OnClickItem(name)
  --ChatFrame_SendTell(name)
end

function sepgp_alts:BuildAltsTable()
  return sepgp.alts
end

function sepgp_alts:OnTooltipUpdate()
  local cat = T:AddCategory(
      "columns", 2,
      "text",  C:Orange(L["Main"]),   "child_textR",    1, "child_textG",    1, "child_textB",    1, "child_justify",  "LEFT",
      "text2", C:Orange(L["Alts"]),  "child_text2R",   0, "child_text2G",   1, "child_text2B",   0, "child_justify2", "RIGHT"
    )
  local t = self:BuildAltsTable()
  for main, alts in pairs(t) do
    local altstring = ""
    for alt,class in pairs(alts) do
      local coloredalt = C:Colorize(BC:GetHexColor(class), alt)
      if altstring == "" then
        altstring = coloredalt
      else
        altstring = string.format("%s, %s",altstring,coloredalt)
      end
    end
    cat:AddLine(
      "text", main,
      "text2", altstring--,
      --"func", "OnClickItem", "arg1", self, "arg2", main
    )
  end
end

---------------------------------------------------------------------------
-- Linking alts from the window (Standings > Alts): writes {Main} into the
-- alt's officer note, keeping its other tags ({EP:GP}, {X:Name}).
---------------------------------------------------------------------------
local function say(msg) sepgp:defaultPrint(msg) end

local function properName(s)
  s = string.gsub(s or "", "%s", "")
  if s == "" then return nil end
  return string.upper(string.sub(s, 1, 1)) .. string.lower(string.sub(s, 2))
end

local MAIN_TAG = "{%a%a%a*}"   -- same shape parseAlt reads

-- every alt link: { {alt=, altClass=, main=, mainClass=, external=}, ... }
-- (external = the alt is not in the guild; listed in its main's EPGP note)
function sepgp:altLinks()
  local out = {}
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class, _, _, officernote = GetGuildRosterInfo(i)
    if name then
      local main, mainClass = self:parseAlt(name, officernote)
      if main then table.insert(out, { alt = name, altClass = class, main = main, mainClass = mainClass }) end
    end
  end
  if self.buildExternalMainsTable then self:buildExternalMainsTable() end
  for _, e in pairs(self.external_mains or {}) do
    if e.viaAlt then table.insert(out, { alt = e.viaAlt, main = e.ext_name, mainClass = e.class, external = true }) end
  end
  table.sort(out, function(a, b) if a.main ~= b.main then return a.main < b.main end return a.alt < b.alt end)
  return out
end

local function writeTag(alt, tag)
  local idx, g = sepgp:guildIndex(alt)
  local note = sepgp:currentOfficerNote(idx) or ""
  note = string.gsub(note, MAIN_TAG, "")
  local new = note .. (tag or "")
  if string.len(new) > 31 then
    -- keep only the tags, drop free text
    local tags = ""
    for t in string.gfind(note, "{[^}]*}") do tags = tags .. t end
    new = tags .. (tag or "")
  end
  if string.len(new) > 31 then return false end
  sepgp:writeOfficerNote(idx, new)
  if GuildRoster then GuildRoster() end
  return true
end

---------------------------------------------------------------------------
-- Alts outside the guild: kept as a list in the note that holds the main's
-- EPGP ({X:Main,Alt,...} on an external main's banker alt, {A:Alt,...} on a
-- guild main's own note). Officer notes hold 31 characters, so there is room
-- for one or two.
---------------------------------------------------------------------------
-- the note holding the EPGP of `main`: guild index, holder name, banker?
local function holderOf(main)
  local mi, mg = sepgp:guildIndex(main)
  if mi and mg == main then return mi, mg, false end
  if sepgp.buildExternalMainsTable then sepgp:buildExternalMainsTable() end
  local e = sepgp.external_mains and sepgp.external_mains[string.lower(main)]
  if e and not e.viaAlt then
    local bi = sepgp:guildIndex(e.alt)
    if bi then return bi, e.alt, true end
  end
end

-- rewrite the outside-the-guild alt list on note `idx`
local function writeAltList(idx, banker, alts)
  local note = sepgp:currentOfficerNote(idx) or ""
  local list = table.concat(alts, ",")
  if banker then
    note = string.gsub(note, "{X:([%a]+)[^}]*}", function(m) return "{X:" .. m .. (list ~= "" and ("," .. list) or "") .. "}" end)
  else
    note = string.gsub(note, "{A:[^}]*}", "")
    if list ~= "" then note = note .. "{A:" .. list .. "}" end
  end
  if string.len(note) > 31 then
    -- keep only the tags, drop free text
    local tags = ""
    for t in string.gfind(note, "{[^}]*}") do tags = tags .. t end
    note = tags
  end
  if string.len(note) > 31 then return false end
  sepgp:writeOfficerNote(idx, note)
  sepgp.external_mains = nil   -- rebuilt from the roster
  if GuildRoster then GuildRoster() end
  return true
end

local function outsideAlts(idx)
  local _, alts = sepgp:parseExternalTag(sepgp:currentOfficerNote(idx) or "")
  return alts or {}
end

function sepgp:linkOutsideAlt(alt, main)
  local idx, holder, banker = holderOf(main)
  if not idx then say(main .. " is not in the guild or a registered external main.") return end
  if not banker and self:parseAlt(main, self:currentOfficerNote(idx)) then
    say(main .. " is an alt itself. Link to their main instead.")
    return
  end
  if self.buildExternalMainsTable then self:buildExternalMainsTable() end
  local e = self.external_mains and self.external_mains[string.lower(alt)]
  if e and not e.viaAlt then say(alt .. " is an external main; their EPGP is on " .. e.alt .. ".") return end
  -- linked elsewhere already: move it
  if e and e.viaAlt then self:unlinkOutsideAlt(alt, true) end
  local alts = outsideAlts(idx)
  for _, a in ipairs(alts) do if a == alt then say(alt .. " is already an alt of " .. main .. ".") return true end end
  table.insert(alts, alt)
  if not writeAltList(idx, banker, alts) then
    say(holder .. "'s officer note is too full to add " .. alt .. ".")
    return
  end
  if self.historyNote then self:historyNote(string.format("%s (not in the guild) linked as an alt of %s", alt, main)) end
  say(string.format("%s is now an alt of %s (EPGP on %s's note).", alt, main, holder))
  return true
end

function sepgp:unlinkOutsideAlt(alt, quiet)
  if self.buildExternalMainsTable then self:buildExternalMainsTable() end
  local e = self.external_mains and self.external_mains[string.lower(alt)]
  if not (e and e.viaAlt) then return end
  local idx = self:guildIndex(e.alt)
  if not idx then return end
  local keep = {}
  for _, a in ipairs(outsideAlts(idx)) do if a ~= e.viaAlt then table.insert(keep, a) end end
  local ext = self:parseExternalTag(self:currentOfficerNote(idx) or "")
  writeAltList(idx, ext ~= nil, keep)
  if not quiet then
    if self.historyNote then self:historyNote(string.format("%s is no longer an alt", e.viaAlt)) end
    say(e.viaAlt .. " is no longer linked as an alt.")
  end
  return true
end

-- returns true when linked
function sepgp:linkAlt(alt, main)
  if not sepgp._isAdmin() then say("Linking alts is for officers.") return end
  alt, main = properName(alt), properName(main)
  if not (alt and main) then say("Type the alt's name and the main's name.") return end
  if alt == main then say("An alt can't be its own main.") return end
  local ai, ag = self:guildIndex(alt)
  local mi, mg = self:guildIndex(main)
  if not (ai and ag == alt) then return self:linkOutsideAlt(alt, main) end
  if not (mi and mg == main) then
    say(alt .. " is in the guild, so its main has to be too. (Alts outside the guild can be linked to anyone.)")
    return
  end
  if alt == main then say("An alt can't be its own main.") return end
  local _, _, _, _, _, _, _, mainNote = GetGuildRosterInfo(mi)
  if self:parseAlt(main, self:currentOfficerNote(mi) or mainNote) then
    say(main .. " is an alt itself. Link to their main instead.")
    return
  end
  if string.len(main) > 12 then say("That name is too long for a main tag.") return end
  if not writeTag(alt, "{" .. main .. "}") then
    say(alt .. "'s officer note is too full to add {" .. main .. "}.")
    return
  end
  if self.historyNote then self:historyNote(string.format("%s linked as an alt of %s", alt, main)) end
  say(string.format("%s is now an alt of %s.", alt, main))
  return true
end

function sepgp:unlinkAlt(alt)
  if not sepgp._isAdmin() then say("Linking alts is for officers.") return end
  alt = properName(alt)
  local ai, ag = self:guildIndex(alt or "")
  if not (ai and ag == alt) then
    if alt and self:unlinkOutsideAlt(alt) then return true end
    say((alt or "?") .. " is not in the guild.")
    return
  end
  writeTag(alt, nil)
  if self.historyNote then self:historyNote(string.format("%s is no longer an alt", alt)) end
  say(alt .. " is no longer linked as an alt.")
  return true
end

-- GLOBALS: sepgp_saychannel,sepgp_groupbyclass,sepgp_groupbyarmor,sepgp_groupbyrole,sepgp_raidonly,sepgp_decay,sepgp_minep,sepgp_reservechannel,sepgp_main,sepgp_progress,sepgp_discount,sepgp_log,sepgp_dbver,sepgp_looted
-- GLOBALS: sepgp,sepgp_prices,sepgp_standings,sepgp_bids,sepgp_loot,sepgp_reserves,sepgp_alts,sepgp_logs
