-- guildconfigui.lua
-- The Guild Config and Decay & Backups pages.
-- Split out of ui.lua; the .toc keeps them in order.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local shared = UI.shared
local function say(msg) sepgp:defaultPrint(msg) end
local CHANNELS, TIERS, W, button, card, checkbox = shared.CHANNELS, shared.TIERS, shared.W, shared.button, shared.card, shared.checkbox
local dropdown, editbox, labelled, pct, text = shared.dropdown, shared.editbox, shared.labelled, shared.pct, shared.text
local ago = shared.agoText

local function tierName(v)
  for _, t in ipairs(TIERS) do if t[1] == v then return t[2] end end
  return v or "?"
end

function UI.builders.settings(p)
  p.keepEdits = true -- roster updates must not wipe what is being typed
  -- the head: Guild Config, Settings / Decay & Backups
  local head = UI.kit.pairHead(p, "INV_Misc_Book_11", "Guild Config", { { "settings", "Settings" }, { "backups", "Decay & Backups" } }, "settings")
  head:Set(nil, "The guild's EPGP rules: saved in the guild info, the same for every officer")
  local cw = (W - 28 - 28) / 3
  local function col(title, i)
    local c = card(p, title)
    c:SetPoint("TOPLEFT", p, "TOPLEFT", (i - 1) * (cw + 14), -44)
    c:SetWidth(cw) c:SetHeight(250)
    return c
  end
  local prices, points, raid = col("Prices", 1), col("Points", 2), col("Raid", 3)
  p.v = {}
  local tier = dropdown(prices, cw - 24, function()
    local out = {}
    for _, t in ipairs(TIERS) do table.insert(out, { text = t[2], value = t[1], checked = p.v.tier == t[1] }) end
    return out
  end, function(v) p.v.tier = v p.tier:SetLabel(tierName(v)) end)
  labelled(prices, "Raid tier", tier, 12, -34)
  local offspec = editbox(prices, 70) labelled(prices, "Offspec price %", offspec, 12, -76)
  local minep = editbox(prices, 70) labelled(prices, "Minimum EP", minep, 12, -118)

  local decay = editbox(points, 70) labelled(points, "Decay %", decay, 12, -34)
  local alts = checkbox(points, "Alts earn for their main") alts:SetPoint("TOPLEFT", points, "TOPLEFT", 10, -78)
  local altpct = editbox(points, 70) labelled(points, "Alts EP %", altpct, 12, -106)
  local online = checkbox(points, "Raid EP: online only") online:SetPoint("TOPLEFT", points, "TOPLEFT", 10, -150)

  local timer = editbox(raid, 70) labelled(raid, "Bid timer (seconds)", timer, 12, -34)
  local chan = dropdown(raid, 110, function()
    local out = {}
    for _, c in ipairs(CHANNELS) do table.insert(out, { text = c, value = c, checked = p.v.chan == c }) end
    return out
  end, function(v) p.v.chan = v p.chan:SetLabel(v) end)
  labelled(raid, "Announce in", chan, 12, -76)
  local boss = checkbox(raid, "Boss-kill EP: auto") boss:SetPoint("TOPLEFT", raid, "TOPLEFT", 10, -120)
  local ontime = checkbox(raid, "On-time EP: auto") ontime:SetPoint("TOPLEFT", raid, "TOPLEFT", 10, -146)

  local info = text(p, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  info:SetPoint("TOPLEFT", prices, "BOTTOMLEFT", 0, -16)
  info:SetWidth(W - 230) info:SetJustifyH("LEFT")
  local save = UI.kit.primary(p, "Save and Push to Guild", function(this) p:Save() this:Flash() end)
  save:SetPoint("TOPRIGHT", raid, "BOTTOMRIGHT", 0, -12)
  -- do the other officers have the same settings?
  local oc = card(p)
  oc:SetPoint("TOPLEFT", prices, "BOTTOMLEFT", 0, -58)
  oc:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 0)
  local ot = text(oc, "GameFontNormal") ot:SetPoint("TOPLEFT", oc, "TOPLEFT", 12, -10) ot:SetText("Officers' settings")
  local officers = text(oc, "GameFontHighlightSmall", 0.81, 0.81, 0.81, "LEFT")
  officers:SetPoint("TOPLEFT", ot, "BOTTOMLEFT", 0, -6)
  officers:SetWidth(W - 28 - 24) officers:SetHeight(40)
  if officers.SetJustifyV then officers:SetJustifyV("TOP") end
  local ask = button(oc, "Check officers", function()
    sepgp_toolsMod:QueryOfficers()
    officers:SetText(sepgp_toolsMod:OfficersText())
  end)
  ask:SetPoint("TOPRIGHT", oc, "TOPRIGHT", -12, -8)
  sepgp_toolsMod.onSettings = function() if p:IsShown() then officers:SetText(sepgp_toolsMod:OfficersText()) end end
  p.officers, p.askOfficers = officers, ask
  p.tier, p.chan = tier, chan
  p.boxes = { offspec = offspec, minep = minep, decay = decay, altpct = altpct, timer = timer,
    alts = alts, online = online, boss = boss, ontime = ontime }

  function p:Refresh()
    self.v.tier, self.v.chan = sepgp_progress, sepgp_saychannel
    tier:SetLabel(tierName(sepgp_progress))
    chan:SetLabel(sepgp_saychannel or "GUILD")
    offspec:SetText(pct(sepgp_discount))
    minep:SetText(tostring(sepgp_minep or 0))
    decay:SetText(pct(1 - (sepgp_decay or sepgp.VARS.decay)))
    alts:SetChecked(sepgp_altspool and true or false)
    altpct:SetText(pct(sepgp_altpercent))
    online:SetChecked(sepgp_raid_ep_online_only ~= false)
    timer:SetText(tostring(sepgp_bidtimer or sepgp.VARS.bidtimer))
    boss:SetChecked(sepgp_bossaward_auto and true or false)
    ontime:SetChecked(sepgp_ontime_auto and true or false)
    local last = sepgp_settings_ts and tonumber(sepgp_settings_ts)
    info:SetText("Raid tier, decay, offspec price, minimum EP and alts are pushed to the whole guild."
      .. (last and last > 0 and ("  Last change: " .. date("%b/%d %H:%M", last) .. ".") or ""))
    self.officers:SetText(sepgp_toolsMod:OfficersText())
  end

  local function num(box, lo, hi, what)
    local n = tonumber(box:GetText() or "")
    if not n or n < lo or n > hi then
      say(string.format("%s must be a number from %s to %s.", what, lo, hi))
      return nil
    end
    return n
  end

  function p:Save()
    local o = num(offspec, 0, 100, "Offspec price %") if not o then return end
    local m = num(minep, 0, sepgp.VARS.max - 1, "Minimum EP") if not m then return end
    local d = num(decay, 1, 50, "Decay %") if not d then return end
    local a = num(altpct, 50, 100, "Alts EP %") if not a then return end
    local t = num(timer, 3, 30, "Bid timer") if not t then return end
    local synced = (sepgp_progress ~= self.v.tier) or (pct(sepgp_discount) ~= tostring(o))
      or (sepgp_minep ~= m) or (pct(1 - sepgp_decay) ~= tostring(d))
      or ((sepgp_altspool and true or false) ~= (alts:GetChecked() and true or false))
      or (pct(sepgp_altpercent) ~= tostring(a))
    sepgp_progress = self.v.tier
    sepgp_discount = o / 100
    sepgp_minep = math.floor(m)
    sepgp_decay = 1 - d / 100
    sepgp_altspool = alts:GetChecked() and true or false
    sepgp_altpercent = a / 100
    sepgp_raid_ep_online_only = online:GetChecked() and true or false
    sepgp_bidtimer = math.floor(t)
    sepgp_saychannel = self.v.chan
    sepgp_bossaward_auto = boss:GetChecked() and true or false
    sepgp_ontime_auto = ontime:GetChecked() and true or false
    sepgp:refreshPRTablets()
    if synced then
      sepgp:settingsChanged()
      say("Settings saved and pushed to the guild.")
    else
      say("Settings saved.")
    end
    self:Refresh()
  end
end

---------------------------------------------------------------------------
-- Decay & Backups
---------------------------------------------------------------------------
function UI.builders.backups(p)
  local cw = (W - 28 - 14) / 2
  local head = UI.kit.pairHead(p, "INV_Misc_Book_11", "Guild Config", { { "settings", "Settings" }, { "backups", "Decay & Backups" } }, "backups")
  head:Set(nil, "Decay, reset, and the officer-note backups (a backup is saved before each change)")
  local a = card(p, "Decay")
  a:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  a:SetWidth(cw) a:SetHeight(330)
  local last = text(a, "GameFontHighlightSmall") last:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -34)
  last:SetWidth(cw - 24) last:SetJustifyH("LEFT")
  local dsub = text(a, "GameFontDisableSmall", 0.66, 0.66, 0.66) dsub:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -6)
  dsub:SetText("A backup is saved first. You will be asked to confirm.")
  local decay = button(a, "Decay", function() sepgp:requestDecay() end)
  decay:SetPoint("TOPLEFT", dsub, "BOTTOMLEFT", 0, -10)
  local preview = button(a, "Preview", function() UI:DecayPreview() end)
  preview:SetPoint("LEFT", decay, "RIGHT", 6, 0)
  p.decay, p.preview = decay, preview
  local rule = a:CreateTexture(nil, "ARTWORK")
  rule:SetTexture(0.15, 0.15, 0.17, 1) rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -130) rule:SetPoint("TOPRIGHT", a, "TOPRIGHT", -12, -130)
  local rt = text(a, "GameFontNormal") rt:SetPoint("TOPLEFT", a, "TOPLEFT", 12, -142) rt:SetText("Reset")
  local rs = text(a, "GameFontDisableSmall", 0.66, 0.66, 0.66) rs:SetPoint("TOPLEFT", rt, "BOTTOMLEFT", 0, -4)
  rs:SetText(string.format("Sets everyone to 0 EP / %d GP. Guild Master only.", sepgp.VARS.basegp))
  local reset = button(a, "Reset all EP/GP", function() StaticPopup_Show("SHOOTY_EPGP_CONFIRM_RESET") end, true)
  reset:SetPoint("TOPLEFT", rs, "BOTTOMLEFT", 0, -10)
  local inactive = button(a, "Inactive players", function() UI:Inactive() end)
  inactive:SetPoint("LEFT", reset, "RIGHT", 6, 0)
  p.inactive = inactive

  local b = card(p, "Backups (last 5)")
  b:SetPoint("TOPLEFT", a, "TOPRIGHT", 14, 0)
  b:SetWidth(cw) b:SetHeight(330)
  local now = button(b, "Back up now", function()
    local _, n = sepgp:backupNotes("manual")
    say(string.format("Backed up EPGP of %d members.", n))
    p:Refresh()
  end)
  now:SetPoint("TOPRIGHT", b, "TOPRIGHT", -12, -8)
  local asText = button(b, "As text", function() UI:BackupText() end)
  asText:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -12, 10)
  p.asText = asText
  local space = button(b, "Note space", function() UI:NoteSpace() end)
  space:SetPoint("RIGHT", now, "LEFT", -6, 0)
  p.noteSpace = space
  local check = button(b, "Check notes", function() UI:CheckNotes() end)
  check:SetPoint("RIGHT", asText, "LEFT", -6, 0)
  p.checkNotes = check
  p.slots = {}
  for i = 1, 5 do
    local s = CreateFrame("Frame", nil, b)
    s:SetHeight(44)
    s:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -40 - (i - 1) * 50)
    s:SetPoint("RIGHT", b, "RIGHT", -12, 0)
    s.date = text(s, "GameFontHighlightSmall") s.date:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -6)
    s.sub = text(s, "GameFontDisableSmall", 0.66, 0.66, 0.66) s.sub:SetPoint("TOPLEFT", s.date, "BOTTOMLEFT", 0, -3)
    local n = i
    s.restore = button(s, "Restore", function() sepgp:requestRestore(n) end)
    s.restore:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    p.slots[i] = s
  end
  local none = text(b, "GameFontDisableSmall", 0.66, 0.66, 0.66)
  none:SetPoint("TOPLEFT", b, "TOPLEFT", 12, -44)
  none:SetText("No backups yet.")

  function p:Refresh()
    local d = sepgp_last_decay
    if d and d.t then
      last:SetText(string.format("Last decay: |cffffffff%s%%, %s|r by %s", tostring(d.pct or "?"), ago(d.t), d.by or "?"))
    else
      last:SetText("Last decay: none recorded")
    end
    decay:SetLabel(string.format("Decay everyone by %s%%", pct(1 - (sepgp_decay or sepgp.VARS.decay))))
    reset:SetEnabledState(IsGuildLeader() and true or false)
    local l = sepgp:listBackups()
    for i = 1, 5 do
      local s, e = self.slots[i], l[i]
      if e then
        s.date:SetText(e.backup.date or "?")
        s.sub:SetText(string.format("%s · %d members · by %s", e.backup.reason or "", e.backup.count or 0, e.backup.by or "?"))
        s:Show()
      else
        s:Hide()
      end
    end
    if table.getn(l) == 0 then none:Show() else none:Hide() end
  end
end
