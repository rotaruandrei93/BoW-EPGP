-- marketui.lua
-- Two pages under Guild, from the guild's bot (botextras.lua):
--   * AH Prices: search an item by name (or Shift-click one) for its 30-day
--     auction-house average, its lowest and highest day; every price the
--     guild has looked up, newest first.
--   * Census: who's online on the realm, from the bot's own /who scans:
--     Alliance and Horde, classes, races and levels; all, one side, or
--     level 60 only.
-- WoW 1.12 / Lua 5.0 compatible.

local UI = sepgp_ui
local K = UI.kit
local BX = sepgp_botextras
local A = sepgp_anim
local text, button, card = K.text, K.button, K.card

local W = K.W - 28
local GROW = math.max(0, (K.H or 500) - 500 - 14)
local SPLIT_H = 18
local ICONS = "Interface\\Icons\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local QUESTION = ICONS .. "INV_Misc_QuestionMark"
local QUALITY = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }

-- an animation that starts after `delay`: apply(obj, p) with p eased 0..1
-- (all at once, p = 1, when animations are off)
local function grow(obj, key, delay, dur, apply)
  local d, dl = 0, 0
  if A and A.Tween and A.Dur then d, dl = A:Dur("tabs", dur), A:Dur("tabs", delay) end
  if d <= 0 then if A and A.Stop then A:Stop(obj, key) end apply(obj, 1) return end
  local total = d + dl
  A:Tween(obj, key, 0, total, total, function(o, v)
    local q = (v - dl) / d
    if q < 0 then q = 0 elseif q > 1 then q = 1 end
    apply(o, A.ease.out(q))
  end, nil, A.ease.linear)
end
local function settle(obj, key, apply)
  if A and A.Stop then A:Stop(obj, key) end
  apply(obj, 1)
end

local function tex(parent, layer, r, g, b, a)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetTexture(WHITE)
  t:SetVertexColor(r or 1, g or 1, b or 1, a or 1)
  return t
end

-- a bar: the Blizzard look draws it with the game's own status bar (the
-- health bar's shading), not flat colour
local function barTex(parent, r, g, b, a)
  local t = tex(parent, "ARTWORK", r, g, b, a)
  if sepgp_ui.Blizz() then t:SetTexture("Interface\\TargetingFrame\\UI-StatusBar") t:SetVertexColor(r, g, b, 1) end
  return t
end
-- its track: dark, as the game's bars sit in
local function trackTex(parent)
  if sepgp_ui.Blizz() then return tex(parent, "BACKGROUND", 0, 0, 0, 0.5) end
  return tex(parent, "BACKGROUND", 1, 1, 1, 0.05)
end

local function iconBox(parent, size)
  local fr = parent:CreateTexture(nil, "BORDER")
  fr:SetTexture(0, 0, 0, 0.9)
  fr:SetWidth(size + 2) fr:SetHeight(size + 2)
  local ic = parent:CreateTexture(nil, "ARTWORK")
  ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ic:SetWidth(size) ic:SetHeight(size)
  ic:SetPoint("CENTER", fr, "CENTER", 0, 0)
  ic.frame = fr
  return ic
end

-- race portraits: the game's own character-create sheet. On this client
-- (Turtle's) it is 5 columns of 64px cells on a 512x256 texture: male rows
-- first, Alliance-ish row then Horde-ish row, Goblin and High Elf in column 5
local RACE_TEX = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races"
local RACE_CELL = { [1] = { 0, 0 }, [3] = { 1, 0 }, [7] = { 2, 0 }, [4] = { 3, 0 }, [9] = { 4, 0 },
  [6] = { 0, 1 }, [5] = { 1, 1 }, [8] = { 2, 1 }, [2] = { 3, 1 }, [10] = { 4, 1 } }
local function raceIcon(id)
  local cell = RACE_CELL[id]
  if not cell then return nil end
  local l, t = cell[1] * 0.125, cell[2] * 0.25
  -- (a hair inside the cell, off its edge)
  return RACE_TEX, { l + 0.004, l + 0.121, t + 0.008, t + 0.242 }
end

local function ago(t)
  local d = time() - (t or 0)
  if d < 60 then return "just now" end
  if d < 3600 then return math.floor(d / 60) .. " min ago" end
  if d < 172800 then return math.floor(d / 3600) .. " h ago" end
  return math.floor(d / 86400) .. " days ago"
end

-- what the client knows of an item: its name in its quality colour, its icon
local function itemLook(id, name)
  local n, _, q, _, _, _, _, _, icon
  if id and GetItemInfo then n, _, q, _, _, _, _, _, icon = GetItemInfo(id) end
  local shown = n or name or ("Item " .. (id or "?"))
  return "|cff" .. (QUALITY[q or 1] or "ffffff") .. shown .. "|r", icon or QUESTION
end

-- a row: icon, name, the value on the right, a note under the value; a click
local function row(parent, width, y, h)
  local r = CreateFrame("Button", nil, parent)
  r:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, y)
  r:SetWidth(width - 20) r:SetHeight(h - 2)
  r.hl = tex(r, "BACKGROUND", 1, 1, 1, 0)
  r.hl:SetPoint("TOPLEFT", r, "TOPLEFT", -8, 0)
  r.hl:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 8, 0)
  r.icon = iconBox(r, h - 6)
  r.icon.frame:SetPoint("LEFT", r, "LEFT", 1, 0)
  r.name = text(r, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
  r.name:SetPoint("LEFT", r, "LEFT", h + 2, 0)
  r.name:SetWidth(width - 20 - h - 128) r.name:SetHeight(14)
  r.name.sepgpTruncates = true
  r.value = text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "RIGHT")
  r.value:SetPoint("RIGHT", r, "RIGHT", -2, 0) r.value:SetWidth(120)
  r:SetScript("OnEnter", function()
    this.hl:SetVertexColor(1, 1, 1, 0.07)
    if this.id and GameTooltip and GameTooltip.SetHyperlink and GetItemInfo and GetItemInfo(this.id) then
      GameTooltip:SetOwner(this, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. this.id .. ":0:0:0")
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function() this.hl:SetVertexColor(1, 1, 1, 0) if GameTooltip then GameTooltip:Hide() end end)
  r:SetScript("OnClick", function() if this.go then this.go() end end)
  r:Hide()
  return r
end

---------------------------------------------------------------------------
-- AH Prices
---------------------------------------------------------------------------
local LEFT_W = 372
local RIGHT_W = W - LEFT_W - 8
local PRICE_ROW = 24

UI.builders.market = function(p)
  p.offset = 0
  -- the head: AH Prices, where the prices come from; the item box and
  -- Search are its Find
  local head = K.head(p, "INV_Misc_Coin_05", "AH Prices")
  head:Set(nil, "From WrynnPost: the 30-day auction-house average. Type a name, or Shift-click an item.")
  p.head = head
  local box = K.linkBox and K.linkBox(head, 230) or K.editbox(head, 230)
  p.box = box
  -- type-ahead: the rest of a name we know, in grey after what's typed;
  -- Tab or Enter takes it (raw font strings: names keep their own case)
  local font = GameFontHighlightSmall
  local ghost = box:CreateFontString(nil, "OVERLAY")
  ghost:SetFontObject(font)
  ghost:SetTextColor(0.5, 0.5, 0.5)
  ghost:SetJustifyH("LEFT")
  ghost:Hide()
  local measure = box:CreateFontString(nil, "BACKGROUND")
  measure:SetFontObject(font)
  measure:Hide()
  p.ghost = ghost
  -- a space's width (a trailing space isn't counted by GetStringWidth)
  local function width(t)
    measure:SetText(t)
    return measure:GetStringWidth() or 0
  end
  local function spaceW()
    if not p.spaceW then
      local w = width("a a") - width("aa")
      p.spaceW = (w and w > 0) and w or 3
    end
    return p.spaceW
  end
  function p:Suggest()
    local t = box:GetText() or ""
    local full = BX.Complete and BX:Complete(t)
    self.completion = full
    if full and box.hasFocus then
      local _, _, trail = string.find(t, "( *)$")
      local x = 6 + width(t) + string.len(trail or "") * spaceW()
      ghost:ClearAllPoints()
      ghost:SetPoint("LEFT", box, "LEFT", x, 0)
      ghost:SetText(string.sub(full, string.len(t) + 1))
      ghost:Show()
    else
      ghost:SetText("")
      ghost:Hide()
    end
  end
  -- takes the completion: the whole name, as the game spells it
  function p:Accept()
    if not self.completion then return false end
    box:SetText(self.completion)
    self.completion = nil
    ghost:Hide()
    return true
  end
  box:SetScript("OnTextChanged", function() p:Suggest() end)
  box:SetScript("OnTabPressed", function() p:Accept() end)
  box:SetScript("OnEditFocusGained", function() this.hasFocus = true UI.linkTarget = this p:Suggest() end)
  box:SetScript("OnEditFocusLost", function() this.hasFocus = nil ghost:Hide() end)
  local function search()
    local what = box:GetText()
    local ok, why = BX:AskPrice(what)
    p.note = (not ok) and why or nil
    p:Refresh()
  end
  local go = K.primary(head, "Search", search)
  go:SetPoint("TOPRIGHT", head, "TOPRIGHT", 0, 2)
  box:SetPoint("RIGHT", go, "LEFT", -6, 0)
  local boxL = text(head, "GameFontNormalSmall", 0.7, 0.7, 0.7)
  boxL:SetText("Item")
  boxL:SetPoint("RIGHT", box, "LEFT", -6, 0)
  head.rightmost = boxL
  head:Fit()
  p.go = go

  -- left: the item picked, then what the name matched
  local L = card(p, "Price")
  L:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -44)
  L:SetWidth(LEFT_W) L:SetHeight(324 + GROW)
  p.left = L
  L.icon = iconBox(L, 40)
  L.icon.frame:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -36)
  L.name = text(L, "GameFontNormal", 1, 1, 1, "LEFT")
  L.name:SetPoint("TOPLEFT", L, "TOPLEFT", 64, -38)
  L.name:SetWidth(LEFT_W - 78) L.name:SetHeight(16) L.name.sepgpTruncates = true
  L.when = text(L, "GameFontDisableSmall", 0.6, 0.6, 0.6, "LEFT")
  L.when:SetPoint("TOPLEFT", L, "TOPLEFT", 64, -58)
  L.when:SetWidth(LEFT_W - 78)
  L.big = text(L, "GameFontNormalHuge", 1, 1, 1, "LEFT")
  L.big:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -90)
  L.big:SetWidth(LEFT_W - 28)
  L.bigSub = text(L, "GameFontDisableSmall", 0.65, 0.65, 0.65, "LEFT")
  L.bigSub:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -114)
  L.bigSub:SetText("30-DAY AVERAGE")
  -- lowest and highest day
  L.tiles = {}
  local tw = math.floor((LEFT_W - 28 - 6) / 2)
  for k, label in ipairs({ "LOWEST DAY", "HIGHEST DAY" }) do
    local t = CreateFrame("Frame", nil, L)
    t:SetPoint("TOPLEFT", L, "TOPLEFT", 14 + (k - 1) * (tw + 6), -134)
    t:SetWidth(tw) t:SetHeight(40)
    K.flat(t, 0.08, 0.08, 0.09, 0.95, 0.22, 0.22, 0.24)
    t.head = UI.AccentText(text(t, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
    t.head:SetPoint("TOPLEFT", t, "TOPLEFT", 8, -6)
    t.head:SetText(label)
    t.val = text(t, "GameFontHighlight", 1, 1, 1, "LEFT")
    t.val:SetPoint("TOPLEFT", t, "TOPLEFT", 8, -21) t.val:SetWidth(tw - 16)
    L.tiles[k] = t
  end
  L.matchHead = UI.AccentText(text(L, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  L.matchHead:SetPoint("TOPLEFT", L, "TOPLEFT", 14, -188)
  L.matches = {}
  for k = 1, math.floor((324 + GROW - 204 - 8) / PRICE_ROW) do
    L.matches[k] = row(L, LEFT_W, -204 - (k - 1) * PRICE_ROW, PRICE_ROW)
  end
  L.none = text(L, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
  L.none:SetPoint("TOP", L, "TOP", 0, -100)
  L.none:SetWidth(LEFT_W - 40)

  -- right: every price the guild has looked up
  local R = card(p, "Looked Up by the Guild")
  R:SetPoint("TOPLEFT", p, "TOPLEFT", LEFT_W + 8, -44)
  R:SetWidth(RIGHT_W) R:SetHeight(324 + GROW)
  p.right = R
  R.more = text(R, "GameFontDisableSmall", 0.55, 0.55, 0.55, "RIGHT")
  R.more:SetPoint("TOPRIGHT", R, "TOPRIGHT", -12, -12)
  R.rows = {}
  for k = 1, math.floor((324 + GROW - 34 - 8) / PRICE_ROW) do
    R.rows[k] = row(R, RIGHT_W, -34 - (k - 1) * PRICE_ROW, PRICE_ROW)
  end
  R:EnableMouseWheel(true)
  R:SetScript("OnMouseWheel", function() p.offset = math.max(0, p.offset - arg1 * 3) p:Refresh() end)
  R.none = text(R, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
  R.none:SetPoint("CENTER", R, "CENTER", 0, 0)
  R.none:SetWidth(RIGHT_W - 40)
  R.none:SetText("Nothing looked up yet. Prices anyone in the guild looks up show here.")

  local function priceText(pr)
    if not pr then return "|cff777777click to price|r" end
    if pr.none then return "|cff777777no sales|r" end
    return BX.money(pr.a)
  end
  local function pick(id)
    p.picked = id
    if not BX:Price(id) or (time() - (BX:Price(id).at or 0)) > 1800 then
      local ok, why = BX:AskPrice(id)
      p.note = (not ok) and why or nil
    end
    p:Refresh()
  end

  function p:Refresh()
    local last = BX.last
    local waiting = BX:Waiting()
    local id = self.picked or (last and last.i)
    -- the item: picked, or the one the last search priced
    local pr = BX:Price(id)
    if id then
      local name, icon = itemLook(id, pr and pr.n)
      L.icon:SetTexture(icon) L.icon.frame:Show() L.icon:Show()
      L.name:SetText(name)
      if pr and not pr.none then
        -- a new price counts up to itself
        local amount = pr.a
        if L.counted ~= id .. ":" .. tostring(amount) then
          L.counted = id .. ":" .. tostring(amount)
          grow(L.big, "count", 0, 0.7, function(o, f) o:SetText(BX.money(math.floor(amount * f + 0.5))) end)
        elseif not (A and A.Busy and A:Busy(L.big, "count")) then
          L.big:SetText(BX.money(amount))
        end
        L.bigSub:Show()
        L.tiles[1].val:SetText(BX.money(pr.lo)) L.tiles[2].val:SetText(BX.money(pr.hi))
        L.tiles[1]:Show() L.tiles[2]:Show()
        L.when:SetText((pr.d or 0) .. (pr.d == 1 and " day" or " days") .. " of sales  ·  checked " .. ago(pr.at))
      else
        L.big:SetText(pr and "|cff999999No sales in 30 days|r" or "|cff999999Asking WrynnPost...|r")
        L.bigSub:Hide() L.tiles[1]:Hide() L.tiles[2]:Hide()
        L.when:SetText(pr and ("checked " .. ago(pr.at)) or "")
      end
    else
      L.icon:Hide() L.icon.frame:Hide()
      L.name:SetText("") L.when:SetText("") L.big:SetText("")
      L.bigSub:Hide() L.tiles[1]:Hide() L.tiles[2]:Hide()
    end
    -- what the name matched
    local matches = last and last.matches or {}
    L.matchHead:SetText(table.getn(matches) > 1 and ("MATCHES FOR \"" .. string.upper(last.q or "") .. "\"") or "")
    for k, r in ipairs(L.matches) do
      local m = table.getn(matches) > 1 and matches[k]
      if m then
        local name, icon = itemLook(m.i, m.n)
        r.icon:SetTexture(icon)
        r.name:SetText((m.i == id and "|cffffd100> |r" or "") .. name)
        r.value:SetText(priceText(BX:Price(m.i)))
        r.id = m.i
        local mid = m.i
        r.go = function() pick(mid) end
        r:Show()
      else
        r.id, r.go = nil, nil
        r:Hide()
      end
    end
    local msg
    if self.note then msg = self.note
    elseif waiting and waiting.lost then msg = "WrynnPost didn't answer: it may be offline, or older than 5.8.8 (it needs the new jar)."
    elseif waiting then msg = "Asking WrynnPost..."
    elseif last and last.off then msg = "Price checks are turned off in WrynnPost's settings."
    elseif last and not id and table.getn(matches) == 0 then msg = "No item matches \"" .. (last.q or "") .. "\"."
    elseif last and not id then msg = "Pick one of the items below."
    elseif not id then msg = "Search an item to see what it sells for on the auction house." end
    if msg and (not id or self.note or (waiting and waiting.lost)) then
      L.none:SetText(msg) L.none:Show()
    else
      L.none:Hide()
    end
    -- the guild's prices
    local all = BX:Prices()
    local shown = table.getn(R.rows)
    self.offset = math.max(0, math.min(self.offset, table.getn(all) - shown))
    for k, r in ipairs(R.rows) do
      local pr2 = all[k + self.offset]
      if pr2 then
        local name, icon = itemLook(pr2.i, pr2.n)
        r.icon:SetTexture(icon)
        r.name:SetText(name .. "  |cff707070" .. ago(pr2.at) .. "|r")
        r.value:SetText(priceText(pr2))
        r.id = pr2.i
        local pid = pr2.i
        r.go = function() p.picked = pid p.note = nil p:Refresh() end
        r:Show()
      else
        r.id, r.go = nil, nil
        r:Hide()
      end
    end
    R.more:SetText(table.getn(all) > shown and ((self.offset + 1) .. "-" .. math.min(self.offset + shown, table.getn(all)) .. " of " .. table.getn(all)) or "")
    if table.getn(all) == 0 then R.none:Show() else R.none:Hide() end
  end
  -- a new search starts from its own answer
  local function onSearch() p.picked = nil end
  go:SetScript("OnClick", function() onSearch() search() end)
  box:SetScript("OnEnterPressed", function() p:Accept() this:ClearFocus() onSearch() search() end)
  p.Search = function(self2, what) box:SetText(what or "") onSearch() search() end
end

---------------------------------------------------------------------------
-- Census
---------------------------------------------------------------------------
local CLASS_ICON = {
  Warrior = "INV_Sword_27", Druid = "Ability_Druid_Maul", Paladin = "Spell_Holy_SealOfMight",
  Rogue = "INV_ThrowingKnife_04", Hunter = "INV_Weapon_Bow_07", Mage = "INV_Staff_13",
  Priest = "INV_Staff_30", Warlock = "Spell_Shadow_DeathCoil", Shaman = "Spell_Nature_BloodLust",
}
local ALLIANCE_C = { 0.29, 0.56, 1 }
local HORDE_C = { 0.9, 0.25, 0.22 }
local BC = AceLibrary and AceLibrary("Babble-Class-2.2")
local function classRGB(class)
  local hex = class and BC and BC:GetHexColor(class)
  if type(hex) ~= "string" or string.len(hex) < 6 then return 0.62, 0.62, 0.62 end
  return tonumber(string.sub(hex, 1, 2), 16) / 255, tonumber(string.sub(hex, 3, 4), 16) / 255,
    tonumber(string.sub(hex, 5, 6), 16) / 255
end
local CROW = 22

-- a list of bars: icon, name, bar, count, share
local function bars(parent, width, n, y)
  local out = {}
  for k = 1, n do
    local r = CreateFrame("Frame", nil, parent)
    r:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, y - (k - 1) * CROW)
    r:SetWidth(width - 20) r:SetHeight(CROW - 2)
    r.icon = iconBox(r, 16)
    r.icon.frame:SetPoint("LEFT", r, "LEFT", 1, 0)
    r.name = text(r, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    r.name:SetPoint("LEFT", r, "LEFT", 24, 0) r.name:SetWidth(76)
    r.track = trackTex(r)
    r.track:SetPoint("LEFT", r, "LEFT", 104, 0)
    r.barW = width - 20 - 104 - 92
    r.track:SetWidth(r.barW) r.track:SetHeight(12)
    -- Alliance's part, then Horde's
    r.a = barTex(r, ALLIANCE_C[1], ALLIANCE_C[2], ALLIANCE_C[3], 0.9)
    r.a:SetPoint("LEFT", r.track, "LEFT", 0, 0) r.a:SetHeight(12) r.a:SetWidth(1)
    r.h = barTex(r, HORDE_C[1], HORDE_C[2], HORDE_C[3], 0.9)
    r.h:SetPoint("LEFT", r.a, "RIGHT", 0, 0) r.h:SetHeight(12) r.h:SetWidth(1)
    r.value = text(r, "GameFontHighlightSmall", 0.93, 0.93, 0.93, "RIGHT")
    r.value:SetPoint("RIGHT", r, "RIGHT", -40, 0) r.value:SetWidth(48)
    r.share = text(r, "GameFontDisableSmall", 0.65, 0.65, 0.65, "RIGHT")
    r.share:SetPoint("RIGHT", r, "RIGHT", 0, 0) r.share:SetWidth(38)
    r:Hide()
    out[k] = r
  end
  return out
end

local function paintBars(list, items, total, growing)
  local most = 1
  for _, it in ipairs(items) do most = math.max(most, it.all) end
  for k, r in ipairs(list) do
    local it = items[k]
    if it then
      r.icon:SetTexture(it.icon or QUESTION)
      if it.coords then r.icon:SetTexCoord(it.coords[1], it.coords[2], it.coords[3], it.coords[4])
      else r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
      r.name:SetText(it.label)
      local wa = math.floor(r.barW * it.alliance / most + 0.5)
      local wh = math.floor(r.barW * it.horde / most + 0.5)
      -- (a bar of one colour only: its own colour, or the class's)
      local one = it.rgb
      if one then
        r.a:SetVertexColor(it.rgb[1], it.rgb[2], it.rgb[3], 0.9)
        r.a:SetAlpha(1) r.h:SetWidth(1) r.h:Hide()
      else
        r.a:SetVertexColor(ALLIANCE_C[1], ALLIANCE_C[2], ALLIANCE_C[3], 0.9)
        r.h:Show()
        -- with no Alliance part, Horde's starts at the track's own edge
        r.h:ClearAllPoints()
        if wa < 1 then r.h:SetPoint("LEFT", r.track, "LEFT", 0, 0) else r.h:SetPoint("LEFT", r.a, "RIGHT", 0, 0) end
        if wa < 1 then r.a:SetAlpha(0) else r.a:SetAlpha(1) end
        if wh < 1 then r.h:SetAlpha(0) else r.h:SetAlpha(1) end
      end
      -- the bar's width at f (0..1) of its way out
      local function at(o, f)
        if one then o.a:SetWidth(math.max(1, (wa + wh) * f))
        else o.a:SetWidth(math.max(1, wa * f)) o.h:SetWidth(math.max(1, wh * f)) end
      end
      if growing then grow(r, "bar", 0.1 + (k - 1) * 0.04, 0.6, at) else settle(r, "bar", at) end
      r.value:SetText(it.all)
      r.share:SetText(total > 0 and (math.floor(it.all * 100 / total + 0.5) .. "%") or "")
      r:Show()
    else
      r:Hide()
    end
  end
end

UI.builders.census = function(p)
  p.side = "all"
  p.max = false
  -- the head: Census, the sides as one switch, Level 60 Only; Refresh
  -- and New Scan in "..."
  local head = K.head(p, "INV_Misc_Spyglass_02", "Census")
  head:Set(nil, "Who's online on the realm, from WrynnPost's own /who scans")
  p.head = head
  local function askCensus(fresh)
    local ok, why = BX:AskCensus(fresh)
    if ok or why ~= "One moment..." then p.note = (not ok) and why or nil end
    p:Refresh()
  end
  K.headMore(head, function()
    return { { text = "Refresh", func = function() askCensus(false) end },
      { text = "New Scan", func = function() askCensus(true) end } }
  end)
  local m60 = K.checkbox(head, "Level 60 Only", function(_, v) p.max = v and true or false p.grow = true p:Refresh() p.grow = nil end):Boxed()
  m60:SetPoint("RIGHT", head.more, "LEFT", -8, 0)
  p.m60 = m60
  local seg = K.headSeg(head, { { "all", "Everyone" }, { "alliance", "Alliance" }, { "horde", "Horde" } }, function(key)
    p.side = key p.grow = true p:Refresh() p.grow = nil
  end)
  p.seg = seg
  -- (by name, for anything that asks for them)
  p.scan = { click = function() askCensus(true) end }
  p.ask = { click = function() askCensus(false) end }

  -- the numbers across the top
  p.tiles = {}
  local tw = math.floor((W - 18) / 4)
  for k = 1, 4 do
    local t = CreateFrame("Frame", nil, p)
    t:SetPoint("TOPLEFT", p, "TOPLEFT", (k - 1) * (tw + 6), -44)
    t:SetWidth(tw) t:SetHeight(54)
    K.flat(t, 0.06, 0.06, 0.07, 0.95, 0.2, 0.2, 0.22)
    t.head = UI.AccentText(text(t, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
    t.head:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -7)
    t.head:SetWidth(tw - 20)
    t.val = text(t, "GameFontHighlightLarge", 1, 1, 1, "LEFT")
    t.val:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -21)
    t.val:SetWidth(tw - 20)
    t.sub = text(t, "GameFontDisableSmall", 0.65, 0.65, 0.65, "LEFT")
    t.sub:SetPoint("TOPLEFT", t, "TOPLEFT", 10, -38) t.sub:SetWidth(tw - 20)
    p.tiles[k] = t
  end
  -- the realm by race: Alliance's races from the left, Horde's from the
  -- right, each in a shade of its side with its portrait
  p.split = CreateFrame("Frame", nil, p)
  p.split:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -103)
  p.split:SetWidth(W) p.split:SetHeight(SPLIT_H)
  p.split.segs = {}
  for k = 1, 12 do
    local g = CreateFrame("Frame", nil, p.split)
    g:SetHeight(SPLIT_H)
    g.bg = barTex(g, 1, 1, 1, 0.9)
    g.bg:SetAllPoints(g)
    g.icon = g:CreateTexture(nil, "OVERLAY")
    g.icon:SetWidth(SPLIT_H - 4) g.icon:SetHeight(SPLIT_H - 4)
    g.icon:SetPoint("LEFT", g, "LEFT", 2, 0)
    g.pct = text(g, "GameFontHighlightSmall", 1, 1, 1, "LEFT")
    g.pct:SetPoint("LEFT", g.icon, "RIGHT", 3, 0)
    g:EnableMouse(true)
    g:SetScript("OnEnter", function()
      if not this.label then return end
      GameTooltip:SetOwner(this, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(this.label)
      GameTooltip:AddLine(this.count .. " players  ·  " .. this.share, 1, 1, 1)
      GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function() GameTooltip:Hide() end)
    g:Hide()
    p.split.segs[k] = g
  end

  local H = 324 + GROW - 72 - (SPLIT_H - 7)
  local cw = math.floor((W - 8) / 2)
  local C = card(p, "Classes")
  C:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -103 - SPLIT_H - 6)
  C:SetWidth(cw) C:SetHeight(H)
  C.rows = bars(C, cw, 9, -34)
  p.classes = C
  local R = card(p, "Races")
  R:SetPoint("TOPLEFT", p, "TOPLEFT", cw + 8, -103 - SPLIT_H - 6)
  R:SetWidth(cw) R:SetHeight(H)
  R.rows = bars(R, cw, 10, -34)
  p.races = R
  -- levels: columns under the races when there's room, else in their place
  R.lvHead = UI.AccentText(text(R, "GameFontNormalSmall", 1, 0.72, 0.3, "LEFT"))
  R.lvHead:SetPoint("TOPLEFT", R, "TOPLEFT", 12, -34 - 10 * CROW - 6)
  R.lvHead:SetText("LEVELS")
  R.cols = {}
  local colTop = -34 - 10 * CROW - 22
  local colH = H + colTop - 26
  local colW = math.floor((cw - 24 - 6 * 6) / 7)
  for k = 1, 7 do
    local c = {}
    c.track = trackTex(R)
    c.track:SetWidth(colW) c.track:SetHeight(math.max(10, colH))
    c.track:SetPoint("TOPLEFT", R, "TOPLEFT", 12 + (k - 1) * (colW + 6), colTop)
    c.bar = barTex(R, 1, 0.82, 0.25, 0.85)
    c.bar:SetWidth(colW) c.bar:SetHeight(1)
    c.bar:SetPoint("BOTTOMLEFT", c.track, "BOTTOMLEFT", 0, 0)
    c.num = text(R, "GameFontHighlightSmall", 1, 1, 1, "CENTER")
    c.num:SetPoint("BOTTOM", c.bar, "TOP", 0, 1)
    c.lab = text(R, "GameFontDisableSmall", 0.6, 0.6, 0.6, "CENTER")
    c.lab:SetPoint("TOP", c.track, "BOTTOM", 0, -2)
    c.lab:SetText(k == 1 and "1-9" or k == 7 and "60" or ((k - 1) * 10 .. "-" .. ((k - 1) * 10 + 9)))
    c.h = math.max(10, colH)
    R.cols[k] = c
  end
  p.none = text(C, "GameFontHighlight", 0.85, 0.85, 0.85, "CENTER")
  p.none:SetPoint("CENTER", C, "CENTER", 0, 0)
  p.none:SetWidth(cw - 60)
  p.foot = text(p, "GameFontDisableSmall", 0.6, 0.6, 0.6, "LEFT")
  p.foot:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -103 - SPLIT_H - 6 - H - 8)
  p.foot:SetWidth(W)

  function p:Refresh()
    -- (bars grow on the way in, on a new view, and when the first census comes)
    local g = self.grow or (BX:Census() and not self.hadCensus) or nil
    self.hadCensus = BX:Census() and true or nil
    self.seg:Set(self.side)
    self.m60:SetChecked(self.max and true or false)
    local c = BX:Census()
    local side, max = self.side, self.max
    local function want(cell)
      if max and cell[3] < 60 then return false end
      if side == "alliance" then return BX.ALLIANCE[cell[1]] and true or false end
      if side == "horde" then return not BX.ALLIANCE[cell[1]] end
      return true
    end
    local byClass, byRace = BX:Count(2, want), BX:Count(1, want)
    local byLevel = BX:Count(3, function(cell)
      if side == "alliance" then return BX.ALLIANCE[cell[1]] and true or false end
      if side == "horde" then return not BX.ALLIANCE[cell[1]] end
      return true
    end)
    local total, al, ho, sixty = 0, 0, 0, 0
    for _, cell in ipairs(c and c.cells or {}) do
      if want(cell) then
        total = total + cell[4]
        if BX.ALLIANCE[cell[1]] then al = al + cell[4] else ho = ho + cell[4] end
      end
      if cell[3] >= 60 and (side == "all" or (side == "alliance") == (BX.ALLIANCE[cell[1]] and true or false)) then
        sixty = sixty + cell[4]
      end
    end
    local function pct(n) return total > 0 and (math.floor(n * 100 / total + 0.5) .. "%") or "" end
    local tiles = {
      { max and "LEVEL 60s ONLINE" or "PLAYERS ONLINE", c and total or "-", c and (side == "all" and "the whole realm" or (side == "alliance" and "Alliance" or "Horde")) or "" },
      { "ALLIANCE", c and al or "-", c and pct(al) or "" },
      { "HORDE", c and ho or "-", c and pct(ho) or "" },
      { "LEVEL 60", c and sixty or "-", c and "at the level cap" or "" },
    }
    for k, t in ipairs(self.tiles) do
      t.head:SetText(tiles[k][1]) t.sub:SetText(tiles[k][3])
      local v = tiles[k][2]
      if g and type(v) == "number" then
        grow(t, "count", (k - 1) * 0.06, 0.8, function(o, f) o.val:SetText(math.floor(v * f + 0.5)) end)
      else
        settle(t, "count", function(o) o.val:SetText(v) end)
      end
    end
    -- the race bar: Alliance's races (most first) from the left, Horde's after
    local order = {}
    for id, o in pairs(byRace) do if o.all > 0 then table.insert(order, { id = id, n = o.all }) end end
    table.sort(order, function(x, y)
      local ax, ay = BX.ALLIANCE[x.id] and 1 or 0, BX.ALLIANCE[y.id] and 1 or 0
      if ax ~= ay then return ax > ay end
      if x.n ~= y.n then return x.n > y.n end
      return x.id < y.id
    end)
    local x, nA, nH = 0, 0, 0
    for k, g in ipairs(self.split.segs) do
      local o = order[k]
      if o and total > 0 then
        local w = (k == table.getn(order)) and (W - x) or math.floor(W * o.n / total + 0.5)
        g:ClearAllPoints() g:SetPoint("TOPLEFT", self.split, "TOPLEFT", x, 0)
        -- (a dark gap of 2 between races)
        g:SetWidth(math.max(1, w - 2))
        x = x + w
        -- its side's colour (the gaps part the races)
        local base = BX.ALLIANCE[o.id] and ALLIANCE_C or HORDE_C
        g.bg:SetVertexColor(base[1], base[2], base[3], 0.95)
        local rt, rc = raceIcon(o.id)
        if rt and w >= SPLIT_H + 2 then
          g.icon:SetTexture(rt) g.icon:SetTexCoord(rc[1], rc[2], rc[3], rc[4]) g.icon:Show()
        else
          g.icon:Hide()
        end
        g.label = BX.RACES[o.id] or ("Race " .. o.id)
        g.count = o.n
        g.share = pct(o.n)
        -- the race and its share where they fit; else the share; else nothing
        local room = w - SPLIT_H - 8
        g.pct:SetWidth(math.max(1, room))
        local name, share = BX.RACES[o.id] or "", pct(o.n)
        local shown = ""
        for _, try in ipairs({ name .. "  " .. share, share }) do
          g.pct:SetText(try)
          local tw = g.pct:GetStringWidth() or 0
          if tw > 1 and tw <= room then shown = try break end
          -- (no width to measure: by its length)
          if tw <= 1 and string.len(try) * 6 <= room then shown = try break end
        end
        g.pct:SetText(shown)
        g:Show()
      else
        g.label = nil
        g:Hide()
      end
    end
    if total > 0 then self.split:Show() else self.split:Hide() end
    -- classes, most first, in their colour on one side; split on Everyone
    local items = {}
    for id, o in pairs(byClass) do
      local name = BX.CLASSES[id] or ("Class " .. id)
      local r, g, b = classRGB(name)
      table.insert(items, { label = "|cff" .. string.format("%02x%02x%02x", r * 255, g * 255, b * 255) .. name .. "|r",
        icon = CLASS_ICON[name] and (ICONS .. CLASS_ICON[name]), all = o.all, alliance = o.alliance, horde = o.horde,
        rgb = side ~= "all" and { r, g, b } or nil })
    end
    table.sort(items, function(x, y) if x.all ~= y.all then return x.all > y.all end return x.label < y.label end)
    paintBars(self.classes.rows, items, total, g)
    local races = {}
    for id, o in pairs(byRace) do
      local rt, rc = raceIcon(id)
      table.insert(races, { id = id, label = BX.RACES[id] or ("Race " .. id), all = o.all, alliance = o.alliance, horde = o.horde,
        icon = rt or (ICONS .. (BX.ALLIANCE[id] and "INV_BannerPVP_02" or "INV_BannerPVP_01")), coords = rc })
    end
    table.sort(races, function(x, y) if x.all ~= y.all then return x.all > y.all end return x.label < y.label end)
    paintBars(self.races.rows, races, total, g)
    -- levels in brackets of ten, 60 on its own
    local cols = { 0, 0, 0, 0, 0, 0, 0 }
    for lv, o in pairs(byLevel) do
      local k = lv >= 60 and 7 or (math.floor(lv / 10) + 1)
      cols[k] = cols[k] + o.all
    end
    local most = 1
    for _, n in ipairs(cols) do most = math.max(most, n) end
    for k, col in ipairs(self.races.cols) do
      local hgt = col.h * cols[k] / most
      local function rise(o, f) o.bar:SetHeight(math.max(1, hgt * f)) end
      if g then grow(col, "rise", 0.25 + (k - 1) * 0.05, 0.6, rise) else settle(col, "rise", rise) end
      col.num:SetText(c and cols[k] or "")
    end
    -- what the bot said, or why there's nothing
    local foot = {}
    if c then
      table.insert(foot, "Scanned " .. ago(c.t) .. ((c.d and c.d > 0) and (" in " .. math.floor(c.d / 60) .. " min " .. math.mod(c.d, 60) .. " s") or "")
        .. (c.q and ("  ·  " .. c.q .. " /who queries") or ""))
      if c.ap then table.insert(foot, "a few big groups only partly counted") end
    end
    if BX.scanning then table.insert(foot, "|cffffd100a new scan is running|r") end
    if self.note then table.insert(foot, "|cffff8080" .. self.note .. "|r")
    elseif BX.note then table.insert(foot, BX.note) end
    if BX.censusAsked and GetTime() - BX.censusAsked.at > 15 then
      table.insert(foot, "|cffff8080WrynnPost didn't answer: it may be offline, or older than 5.8.8 (it needs the new jar)|r")
    elseif BX.censusAsked then table.insert(foot, "asking WrynnPost...") end
    table.insert(foot, "From WrynnPost's own /who scans")
    for k, part in ipairs(foot) do
      foot[k] = string.gsub(part, "^(|c%x%x%x%x%x%x%x%x)(%l)", function(c, l) return c .. string.upper(l) end)
      foot[k] = string.gsub(foot[k], "^(%l)", string.upper)
    end
    self.foot:SetText(table.concat(foot, "  ·  "))
    if not c then
      self.none:SetText(BX.scanning and "WrynnPost is counting the realm.\nThe census shows here in a few minutes." or
        BX.censusAsked and "Asking WrynnPost for the census..." or
        "No census yet.\nRefresh asks WrynnPost for its last one; New Scan starts a new one.")
      self.none:Show()
    else
      self.none:Hide()
    end
    -- the first look asks for the bot's census by itself, once
    if not self.asked and not c then
      self.asked = true
      BX:AskCensus(false)
    end
  end
  -- while a scan runs, ask again each minute (the page open only)
  p:SetScript("OnUpdate", function()
    if BX.scanning and (not BX.censusAt or GetTime() - BX.censusAt > 60) then
      BX:AskCensus(false)
    end
  end)
end

-- GLOBALS: sepgp_ui, sepgp_botextras, AceLibrary, GameTooltip
