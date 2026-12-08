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

-- every alt link in the guild: { {alt=, altClass=, main=, mainClass=, external=}, ... }
-- external = the main is in another guild and this alt (a "banker") holds
-- their points ({X:Main} in its officer note)
function sepgp:altLinks()
  local out = {}
  for i = 1, GetNumGuildMembers(1) do
    local name, _, _, _, class, _, _, officernote = GetGuildRosterInfo(i)
    if name then
      local main, mainClass = self:parseAlt(name, officernote)
      if main then table.insert(out, { alt = name, altClass = class, main = main, mainClass = mainClass }) end
      local ext = self:parseExternalTag(officernote)
      if ext then table.insert(out, { alt = name, altClass = class, main = ext, external = true }) end
    end
  end
  table.sort(out, function(a, b) if a.main ~= b.main then return a.main < b.main end return a.alt < b.alt end)
  return out
end

local X_TAG = "{X:[^}]*}"   -- banker: holds the points of a main in another guild

-- replace the alt's {Main} / {X:Main} tag with `tag` (nil = remove it)
local function writeTag(alt, tag)
  local idx, g = sepgp:guildIndex(alt)
  local note = sepgp:currentOfficerNote(idx) or ""
  note = string.gsub(note, MAIN_TAG, "")
  note = string.gsub(note, X_TAG, "")
  local new = note .. (tag or "")
  if string.len(new) > 31 then
    -- keep only the tags, drop free text
    local tags = ""
    for t in string.gfind(note, "{[^}]*}") do tags = tags .. t end
    new = tags .. (tag or "")
  end
  if string.len(new) > 31 then return false end
  sepgp:writeOfficerNote(idx, new)
  sepgp.external_mains = nil   -- rebuilt from the notes
  if GuildRoster then GuildRoster() end
  return true
end

-- the main this guild alt holds points for, if it is a banker
local function bankerFor(alt)
  local idx = sepgp:guildIndex(alt)
  return idx and sepgp:parseExternalTag(sepgp:currentOfficerNote(idx) or "")
end

-- A main in another guild: the guild alt holds their points ({X:Main}).
function sepgp:linkBanker(alt, main)
  if string.len(main) > 12 then say("That name is too long.") return end
  local was = bankerFor(alt)
  if was == main then say(alt .. " already holds " .. main .. "'s points.") return true end
  if was then say(alt .. " already holds " .. was .. "'s points. Unlink it first.") return end
  local other = self:resolveExternalMain(main)
  if other and other ~= alt then say(main .. "'s points are already on " .. other .. ".") return end
  if not writeTag(alt, "{X:" .. main .. "}") then
    say(alt .. "'s officer note is too full to add {X:" .. main .. "}.")
    return
  end
  if self.historyNote then self:historyNote(string.format("%s holds the points of %s (another guild)", alt, main)) end
  say(string.format("%s now holds the points of %s, who is not in the guild. %s bids and earns on them.", alt, main, main))
  return true
end

-- returns true when linked
function sepgp:linkAlt(alt, main)
  if not sepgp._isAdmin() then say("Linking alts is for officers.") return end
  alt, main = properName(alt), properName(main)
  if not (alt and main) then say("Type the alt's name and the main's name.") return end
  local ai, ag = self:guildIndex(alt)
  local mi, mg = self:guildIndex(main)
  if not (ai and ag == alt) then say(alt .. " is not in the guild.") return end
  if alt == main then say("An alt can't be its own main.") return end
  -- a main in another guild: this alt holds their points
  if not (mi and mg == main) then return self:linkBanker(alt, main) end
  local was = bankerFor(alt)
  if was then say(alt .. " holds " .. was .. "'s points. Unlink it first.") return end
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
  if not (ai and ag == alt) then say((alt or "?") .. " is not in the guild.") return end
  local ext = bankerFor(alt)
  writeTag(alt, nil)
  if ext then
    if self.historyNote then self:historyNote(string.format("%s no longer holds the points of %s", alt, ext)) end
    say(string.format("%s no longer holds %s's points. The EP and GP stay in %s's note.", alt, ext, alt))
    return true
  end
  if self.historyNote then self:historyNote(string.format("%s is no longer an alt", alt)) end
  say(alt .. " is no longer linked as an alt.")
  return true
end

---------------------------------------------------------------------------
-- Change main: a player's new main takes over their EP and GP. The old main
-- becomes an alt of the new one ({New} in its note) and keeps {0:base};
-- the old main's other alts follow to the new main. Logged as one EP and one
-- GP entry (undo both to take the points back; the tags stay).
---------------------------------------------------------------------------
-- what would happen, or nil and why not: { ep=, gp=, alts={...} }
function sepgp:changeMainPlan(old, new)
  old, new = properName(old), properName(new)
  if not (old and new) then return nil, "Type the old main and the new main." end
  if old == new then return nil, "That is the same character." end
  local oi, og = self:guildIndex(old)
  local ni, ng = self:guildIndex(new)
  if not (oi and og == old) then return nil, old .. " is not in the guild." end
  if not (ni and ng == new) then return nil, new .. " is not in the guild." end
  local oldNote = self:currentOfficerNote(oi) or ""
  if self:parseAlt(old, oldNote) then return nil, old .. " is an alt, not a main." end
  if bankerFor(old) then return nil, old .. " holds the points of a main in another guild." end
  local ep, gp = self:parseEPGP(oldNote)
  if not (ep and gp) then return nil, old .. " has no EP/GP to move." end
  local newNote = self:currentOfficerNote(ni) or ""
  local main = self:parseAlt(new, newNote)
  if main and main ~= old then return nil, new .. " is an alt of " .. main .. ". Unlink it first." end
  if bankerFor(new) then return nil, new .. " holds the points of a main in another guild." end
  local nep, ngp = self:parseEPGP(newNote)
  if nep and (nep > 0 or ngp > sepgp.VARS.basegp) then
    return nil, string.format("%s has points of their own (%d EP, %d GP). Move or reset them first.", new, nep, ngp)
  end
  if string.len(new) > 12 then return nil, "That name is too long for a main tag." end
  local alts = {}
  for _, l in ipairs(self:altLinks()) do
    if not l.external and l.main == old and l.alt ~= new then table.insert(alts, l.alt) end
  end
  return { old = old, new = new, ep = ep, gp = gp, alts = alts }
end

function sepgp:changeMain(old, new)
  if not sepgp._isAdmin() then say("Changing mains is for officers.") return end
  local plan, why = self:changeMainPlan(old, new)
  if not plan then say(why) return end
  old, new = plan.old, plan.new
  self:backupNotes("before main change " .. old .. " > " .. new)
  -- the new main is no alt any more
  if self:parseAlt(new, self:currentOfficerNote((self:guildIndex(new))) or "") then writeTag(new, nil) end
  local ni = self:guildIndex(new)
  self:update_epgp_v3(plan.ep, plan.gp, ni, new, self:currentOfficerNote(ni))
  local oi = self:guildIndex(old)
  self:update_epgp_v3(0, sepgp.VARS.basegp, oi, old, self:currentOfficerNote(oi))
  local reason = string.format("Main change: %s to %s", old, new)
  if plan.ep ~= 0 then
    self:historyBegin("EP", reason)
    self:historyRow("EP", new, plan.ep)
    self:historyRow("EP", old, -plan.ep)
    self:historyEnd()
  end
  local dgp = plan.gp - sepgp.VARS.basegp
  if dgp ~= 0 then
    self:historyBegin("GP", reason)
    self:historyRow("GP", new, dgp)
    self:historyRow("GP", old, -dgp)
    self:historyEnd()
  end
  writeTag(old, "{" .. new .. "}")
  for _, a in ipairs(plan.alts) do writeTag(a, "{" .. new .. "}") end
  self:adminSay(string.format("[EPGP-AUDIT] %s moved %s's %d EP / %d GP to the new main %s%s", UnitName("player"),
    old, plan.ep, plan.gp, new, table.getn(plan.alts) > 0 and (" (alts moved too: " .. table.concat(plan.alts, ", ") .. ")") or ""))
  say(string.format("%s is now the main with %d EP / %d GP. %s is an alt of %s.", new, plan.ep, plan.gp, old, new))
  self:refreshPRTablets()
  return true
end

-- GLOBALS: sepgp_saychannel,sepgp_groupbyclass,sepgp_groupbyarmor,sepgp_groupbyrole,sepgp_raidonly,sepgp_decay,sepgp_minep,sepgp_reservechannel,sepgp_main,sepgp_progress,sepgp_discount,sepgp_log,sepgp_dbver,sepgp_looted
-- GLOBALS: sepgp,sepgp_prices,sepgp_standings,sepgp_bids,sepgp_loot,sepgp_reserves,sepgp_alts,sepgp_logs
