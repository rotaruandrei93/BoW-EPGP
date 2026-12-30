-- tests/layout.lua: pictures of every screen, without the game.
-- Opens each page (and the popups) in the emulated client, works out where
-- every frame, text and texture lands from its anchors, and writes one dump
-- per screen; tests/layout_draw.py turns the dumps into PNGs to look at.
-- Text widths are estimated (the game measures them), so a picture shows the
-- layout (boxes, edges, alignment), not the exact glyphs.
-- Usage: lua5.1 tests/layout.lua . OUTDIR
dofile((arg[1] or ".") .. "/tests/lib.lua")
local OUT = arg[2] or "out/layout"
os.execute("mkdir -p " .. OUT)
-- LAYOUT_THEME=blizzard: the screens in the Blizzard look
if os.getenv("LAYOUT_THEME") == "blizzard" then sepgp_ui.blizzLatched = true end
-- LAYOUT_THEME=forever: in the ForeverUI look (its pictures by their paths)
if os.getenv("LAYOUT_THEME") == "forever" then sepgp_ui.blizzLatched, sepgp_ui.foreverLatched, sepgp_ui.gameArt = true, true, true end
-- LAYOUT_GAMEART=1: with the client's own metal frame (Turtle's FrameGeneral files)
if os.getenv("LAYOUT_GAMEART") then sepgp_ui.gameArt = true end

local FONT = {
  GameFontNormal = 12, GameFontHighlight = 12, GameFontDisable = 12, GameFontNormalLarge = 16,
  GameFontHighlightLarge = 16, GameFontNormalHuge = 20, GameFontNormalSmall = 10,
  GameFontHighlightSmall = 10, GameFontDisableSmall = 10, GameFontRedSmall = 10, GameFontGreenSmall = 10,
  NumberFontNormal = 12, NumberFontNormalSmall = 10, ChatFontNormal = 12, GameTooltipText = 12,
}
-- LAYOUT_WIDE=1.3: every text that much wider (a bigger Text Size, a wider font)
local WIDE = tonumber(os.getenv("LAYOUT_WIDE") or "") or 1
local SW, SH = tonumber(os.getenv("LAYOUT_SW") or "") or 1365, 768 -- (LAYOUT_SW=1024: a 4:3 screen)
-- the fonts' own sizes (UI.FitText and the like read them)
for name, size in pairs(FONT) do
  local f, sz = getglobal(name), size
  if type(f) == "table" then rawset(f, "GetFont", function() return "Fonts\\FRIZQT__.TTF", sz, "" end) end
end -- UIParent in its own units (16:9)

local function plain(t)
  t = string.gsub(t or "", "|c%x%x%x%x%x%x%x%x", "")
  t = string.gsub(t, "|r", "")
  t = string.gsub(t, "|H.-|h", "")
  t = string.gsub(t, "|h", "")
  t = string.gsub(t, "|T.-|t", "  ")
  return t
end
local function lines(t)
  local n = 1
  for _ in string.gfind(t, "\n") do n = n + 1 end
  return n
end
local function fontSize(o)
  return o.__fontSize or FONT[o.__fontObject or ""] or 12
end
-- the text's own width, as the game would measure it (roughly)
local function textW(o)
  local t, w = plain(o.__text), 0
  for l in string.gfind(t .. "\n", "(.-)\n") do w = math.max(w, string.len(l)) end
  return w * fontSize(o) * 0.52 * WIDE
end

local function escale(o)
  local s, n = 1, 0
  while o and n < 40 do s = s * (o.__scale or 1) o = o.__parent n = n + 1 end
  return s
end

local rects
local function rect(o, depth)
  if o == UIParent or o == WorldFrame then return 0, 0, SW, SH end
  if rects[o] == false then return nil end
  if rects[o] ~= nil then return unpack(rects[o]) end
  rects[o] = false
  if (depth or 0) > 60 then return nil end
  local pts = o.__points
  -- a scroll frame's child: at its top left (the game places it)
  if (not pts or table.getn(pts) == 0) and o.__parent and o.__parent.__kind == "ScrollFrame" then
    pts = { { "TOPLEFT", o.__parent, "TOPLEFT", 0, 0 } }
  end
  if not pts or table.getn(pts) == 0 then return nil end
  local s = escale(o)
  local w, h = (o.__w or 0) * s, (o.__h or 0) * s
  if o.__kind == "CreateFontString" then
    if not o.__w or o.__w == 0 then w = textW(o) * s end
    if not o.__h or o.__h == 0 then h = fontSize(o) * 1.2 * lines(plain(o.__text)) * s end
  end
  local l, r, cx, b, t, cy
  for _, p in ipairs(pts) do
    local rel = p[2]
    if type(rel) == "string" then rel = _G[rel] end
    rel = rel or o.__parent or UIParent
    local rp = p[3] or p[1]
    local rl, rb, rr, rt = rect(rel, (depth or 0) + 1)
    if not rl then return nil end
    local ax = string.find(rp, "LEFT") and rl or (string.find(rp, "RIGHT") and rr or (rl + rr) / 2)
    local ay = string.find(rp, "TOP") and rt or (string.find(rp, "BOTTOM") and rb or (rb + rt) / 2)
    local x, y = ax + (p[4] or 0) * s, ay + (p[5] or 0) * s
    local pt = p[1]
    if string.find(pt, "LEFT") then l = x elseif string.find(pt, "RIGHT") then r = x else cx = x end
    if string.find(pt, "TOP") then t = y elseif string.find(pt, "BOTTOM") then b = y else cy = y end
  end
  if l and r then elseif l then r = l + w elseif r then l = r - w elseif cx then l, r = cx - w / 2, cx + w / 2 end
  if t and b then elseif t then b = t - h elseif b then t = b + h elseif cy then b, t = cy - h / 2, cy + h / 2 end
  if not (l and b) then return nil end
  rects[o] = { l, b, r, t }
  return l, b, r, t
end

local function shown(o)
  local n = 0
  while o and n < 40 do
    if o.__shown == false then return false end
    if (o.__alpha or 1) <= 0.01 then return false end
    o = o.__parent n = n + 1
  end
  return true
end

local function esc(v) return (string.gsub(string.gsub(tostring(v or ""), "\t", " "), "\n", "\\n")) end
local function col(c) if not c then return "" end return string.format("%.2f,%.2f,%.2f,%.2f", c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1) end

-- (extra: more frames drawn over it, such as the tour's box)
local function dump(root, name, extra)
  rects = {}
  local f = assert(io.open(OUT .. "/" .. name .. ".txt", "w"))
  local rl, rb, rr, rt = rect(root)
  f:write(string.format("ROOT\t%.1f\t%.1f\t%.1f\t%.1f\n", rl or 0, rb or 0, rr or 0, rt or 0))
  local function walk(o, depth)
    if not shown(o) then return end
    local l, b, r, t = rect(o)
    if l then
      local kind = o.__kind
      if kind == "CreateFontString" then
        if o.__text and o.__text ~= "" then
          -- no width of its own: the game sizes it to the text, which then
          -- sits on the side it is anchored by
          local just = o.__justify or "CENTER"
          local p1 = o.__points and o.__points[1]
          if (not o.__w or o.__w == 0) and o.__points and table.getn(o.__points) == 1 and p1 then
            just = string.find(p1[1], "LEFT") and "LEFT" or (string.find(p1[1], "RIGHT") and "RIGHT" or "CENTER")
          end
          -- then its font object and the text with its colour codes (for
          -- tests/readme_draw.py's pictures)
          f:write(string.format("TEXT\t%d\t%.1f\t%.1f\t%.1f\t%.1f\t%s\t%.1f\t%s\t%.1f\t%s\t%s\t%s\n", depth, l, b, r, t,
            just, fontSize(o) * escale(o), col(o.__color), textW(o) * escale(o), esc(plain(o.__text)),
            o.__fontObject or "", esc(o.__text)))
        end
      elseif kind == "CreateTexture" then
        -- the texture's colour times its vertex colour
        local c = o.__color or { 1, 1, 1, 1 }
        local v = o.__vcolor or { 1, 1, 1, 1 }
        local m = (o.__color or o.__vcolor) and { (c[1] or 1) * (v[1] or 1), (c[2] or 1) * (v[2] or 1),
          (c[3] or 1) * (v[3] or 1), (c[4] or 1) * (v[4] or 1) } or nil
        -- (then its texture coordinates, which turn or flip an image)
        f:write(string.format("TEX\t%d\t%.1f\t%.1f\t%.1f\t%.1f\t%s\t%s\t%s\n", depth, l, b, r, t, col(m), esc(o.__tex),
          o.__tc and table.concat(o.__tc, ",") or ""))
      else
        -- (then whether a check button is ticked)
        f:write(string.format("FRAME\t%d\t%.1f\t%.1f\t%.1f\t%.1f\t%s\t%s\t%s\t%s\t%s\n", depth, l, b, r, t, kind, col(o.__bg),
          col(o.__border), o.__checked and "1" or "", o.rounded and "1" or ""))
      end
    end
    for _, x in ipairs(o.__regions or {}) do walk(x, depth + 1) end
    for _, x in ipairs(o.__kids or {}) do walk(x, depth + 1) end
  end
  walk(root, 0)
  for _, x in ipairs(extra or {}) do walk(x, 0) end
  f:close()
end

-- the addon asks for sizes and edges as it lays out: answer as the game would
wow.measure = function(o, k)
  if k == "GetEffectiveScale" then return escale(o) end
  if k == "GetStringWidth" then return textW(o) end
  local saved = rects
  rects = {}
  local l, b, r, t = rect(o)
  rects = saved
  local s = escale(o)
  if k == "GetWidth" then
    if l then return (r - l) / s end
    if o.__kind == "CreateFontString" and not o.__w then return textW(o) end
    return o.__w or 0
  elseif k == "GetHeight" then
    if l then return (t - b) / s end
    return o.__h or 0
  end
  if not l then return nil end
  if k == "GetLeft" then return l / s elseif k == "GetRight" then return r / s
  elseif k == "GetTop" then return t / s elseif k == "GetBottom" then return b / s
  elseif k == "GetCenter" then return (l + r) / 2 / s, (b + t) / 2 / s end
end

---------------------------------------------------------------------------
-- a guild with some data in it
---------------------------------------------------------------------------
local members = {}
local names = { "Ironshield", "Alice", "Arameoss", "Benji", "Azoran", "Lagodass", "Toomato", "Flashheal",
  "Holeecow", "Zeno", "Berenar", "Guenhyvvar", "Seltis", "Lirownz", "Bazouka", "Alphaq" }
local classes = { "Warrior", "Mage", "Paladin", "Priest", "Druid", "Rogue", "Hunter", "Warlock", "Shaman" }
for i, n in ipairs(names) do
  table.insert(members, { n, i == 1 and 1 or (i < 4 and 2 or 4), string.format("{%d:%d}", 100 + i * 37, 50 + i * 11),
    { class = i == 1 and "Warrior" or classes[math.mod(i * 5, 9) + 1] } })
end
-- a Wednesday evening in December, so the dates and countdowns look like a real week
wow.time = os.time({ year = 2026, month = 12, day = 9, hour = 20, min = 30 })
setup(members)
wow.canEditOfficerNote = 1
UnitName = function(u) if u == "player" then return "Ironshield" end return nil end
local UI = sepgp_ui

-- sample data, so each page has rows to look at
local function item(id, name, q, kind, icon)
  wow.items[id] = { name, string.format("|cff%s|Hitem:%d:0:0:0|h[%s]|h|r", q == 4 and "a335ee" or "1eff00", id, name), q,
    60, kind or "Armor", kind or "Cloth", 1, "", "Interface\\Icons\\" .. (icon or "INV_Misc_QuestionMark") }
end
item(14152, "Robe of the Archmage", 4, "Cloth", "INV_Chest_Cloth_25") item(16901, "Stormrage Legguards", 4, "Leather", "INV_Pants_06")
item(17076, "Bonereaver's Edge", 4, "Two-Handed Swords", "INV_Sword_12")
item(2589, "Linen Cloth", 1, "Trade Goods", "INV_Fabric_Linen_01") item(13444, "Major Mana Potion", 1, "Consumable", "INV_Potion_76")
item(13446, "Major Healing Potion", 1, "Consumable", "INV_Potion_54")
item(20725, "Nexus Crystal", 4, "Trade Goods", "INV_Enchant_ShardNexusLarge") item(12360, "Arcanite Bar", 2, "Trade Goods", "INV_Misc_StoneTablet_05")
item(18562, "Elementium Ore", 4, "Trade Goods", "INV_Ore_Thorium_02")
pcall(function()
  sepgp:historyBegin("EP", "Boss kill: Ragnaros")
  for i = 2, 9 do sepgp:historyRow("EP", names[i], 2) end
  sepgp:historyEnd()
end)
pcall(function() sepgp:historyRow("GP", "Alice", 120, nil, wow.items[17076][2], "MS", "won the bid") end)
pcall(function() sepgp:historyRow("GP", "Guenhyvvar", 45, nil, wow.items[16901][2], "OS", "") end)
pcall(function() sepgp:historyNote("Raid start: Molten Core") end)
local bl = sepgp_bossLog:store()
table.insert(bl, { t = time() - 3600, boss = "Nefarian", kind = "kill", raid = { "Alice", "Benji", "Zeno" } })
table.insert(bl, { t = time() - 1800, boss = "Ragnaros", kind = "kill", raid = { "Alice", "Benji", "Toomato" } })
-- the bank
local GB = sepgp_gbank
local g = GB:GuildKey()
GB:DB().banks.Bankyalt = { items = { ["2589:0"] = 120, ["13444:0"] = 18, ["13446:0"] = 22, ["20725:0"] = 3, ["12360:0"] = 7 },
  gold = 2345678, at = time() - 7200, guild = g }
-- the guild vault (Turtle's guild bank), read by an officer
GB:DB().vault = { items = { ["2589:0"] = 60, ["13444:0"] = 10, ["14048:0"] = 40, ["12809:0"] = 12 }, tabs = {},
  at = time() - 1800, by = "Ironshield", guild = g, gold = 8765432 }
GB:DB().requests["Alice-1-1"] = { id = "Alice-1-1", item = "13444:0", qty = 5, alt = "Bankyalt", by = "Alice", status = "pending", at = time() - 600, note = "for Naxx", guild = g }
GB:DB().board["b1"] = { id = "b1", kind = "want", item = "18562:0", qty = 4, price = 15000, by = "Benji", at = time() - 900, guild = g }
-- crafters, attunements
local CRd = sepgp_crafters:DB()
CRd.chars.Alice = { t = time() - 300, recipes = { ["i:14152"] = "Tailoring", ["i:2589"] = "Tailoring" } }
CRd.chars.Benji = { t = time() - 9000, recipes = { ["i:12360"] = "Alchemy", ["i:13444"] = "Alchemy", ["i:13446"] = "Alchemy" } }
-- more, so the README's pictures have something to show
item(13442, "Mighty Rage Potion", 1, "Consumable", "INV_Potion_41")
item(13452, "Elixir of the Mongoose", 1, "Consumable", "INV_Potion_32")
item(20748, "Brilliant Mana Oil", 1, "Consumable", "INV_Potion_100")
item(12809, "Guardian Stone", 2, "Trade Goods", "INV_Misc_StoneTablet_04")
item(12655, "Enchanted Thorium Bar", 2, "Trade Goods", "INV_Ingot_Eternium")
item(14048, "Bolt of Runecloth", 1, "Trade Goods", "INV_Fabric_Linen_03")
item(15564, "Rugged Armor Kit", 1, "Trade Goods", "INV_Misc_ArmorKit_09")
item(16203, "Greater Eternal Essence", 2, "Trade Goods", "INV_Enchant_EssenceEternalLarge")
item(12644, "Dense Sharpening Stone", 1, "Trade Goods", "INV_Stone_SharpeningStone_05")
item(18045, "Tender Wolf Steak", 1, "Consumable", "INV_Misc_Food_47")
item(13461, "Greater Arcane Protection Potion", 1, "Consumable", "INV_Potion_83")
item(19440, "Powerful Anti-Venom", 1, "Consumable", "INV_Drink_14")
CRd.chars.Benji = CRd.chars.Benji or { t = time() - 3600, recipes = {} }
CRd.chars.Benji.recipes["i:13442"] = "Alchemy"
CRd.chars.Benji = CRd.chars.Benji or { t = time() - 3600, recipes = {} }
CRd.chars.Benji.recipes["i:13452"] = "Alchemy"
CRd.chars.Zeno = CRd.chars.Zeno or { t = time() - 3600, recipes = {} }
CRd.chars.Zeno.recipes["i:20748"] = "Enchanting"
CRd.chars.Holeecow = CRd.chars.Holeecow or { t = time() - 3600, recipes = {} }
CRd.chars.Holeecow.recipes["i:12809"] = "Blacksmithing"
CRd.chars.Holeecow = CRd.chars.Holeecow or { t = time() - 3600, recipes = {} }
CRd.chars.Holeecow.recipes["i:12655"] = "Blacksmithing"
CRd.chars.Alice = CRd.chars.Alice or { t = time() - 3600, recipes = {} }
CRd.chars.Alice.recipes["i:14048"] = "Tailoring"
CRd.chars.Arameoss = CRd.chars.Arameoss or { t = time() - 3600, recipes = {} }
CRd.chars.Arameoss.recipes["i:15564"] = "Leatherworking"
CRd.chars.Zeno = CRd.chars.Zeno or { t = time() - 3600, recipes = {} }
CRd.chars.Zeno.recipes["i:16203"] = "Enchanting"
CRd.chars.Holeecow = CRd.chars.Holeecow or { t = time() - 3600, recipes = {} }
CRd.chars.Holeecow.recipes["i:12644"] = "Blacksmithing"
CRd.chars.Toomato = CRd.chars.Toomato or { t = time() - 3600, recipes = {} }
CRd.chars.Toomato.recipes["i:18045"] = "Cooking"
CRd.chars.Lagodass = CRd.chars.Lagodass or { t = time() - 3600, recipes = {} }
CRd.chars.Lagodass.recipes["i:13461"] = "Alchemy"
CRd.chars.Flashheal = CRd.chars.Flashheal or { t = time() - 3600, recipes = {} }
CRd.chars.Flashheal.recipes["i:19440"] = "First Aid"
for k, v in pairs({ ["13442:0"] = 40, ["13452:0"] = 25, ["20748:0"] = 12, ["12809:0"] = 6, ["12655:0"] = 30, ["14048:0"] = 60, ["15564:0"] = 20, ["16203:0"] = 14, ["12644:0"] = 50, ["18045:0"] = 80, ["13461:0"] = 15, ["19440:0"] = 20 }) do GB:DB().banks.Bankyalt.items[k] = v end
local ATd = sepgp_attune:DB()
ATd.cache.Arameoss = { t = time() - 86400 * 3, d = { ony = true, mc = true, bwl = false, es = false, nax = false, kut = false, ksm = false } }
ATd.cache.Lagodass = { t = time() - 3600, d = { ony = true, mc = true, bwl = true, es = true, nax = true, kut = true, ksm = false } }
-- a raid on the calendar
pcall(function()
  local function fromBot(msg) wow.fire("CHAT_MSG_ADDON", "RaidCal", msg, "GUILD", "Calbot") end
  fromBot('BSTATUS::{["player"]="Ironshield",["botName"]="Calbot",["discordBot"]="Raid Bot",["srAdmins"]={}}')
  local start = time() + 86400
  local cls = '["cl"]={{["n"]="Tank",["ty"]="primary",["sc"]={{["n"]="Protection"},{["n"]="Protection1"},{["n"]="Guardian"}}},' ..
    '{["n"]="Warrior",["ty"]="primary",["sc"]={{["n"]="Arms"},{["n"]="Fury"}}},{["n"]="Druid",["ty"]="primary",["sc"]={{["n"]="Balance"},{["n"]="Feral"},{["n"]="Restoration"}}},' ..
    '{["n"]="Paladin",["ty"]="primary",["sc"]={{["n"]="Holy1"},{["n"]="Retribution"}}},{["n"]="Rogue",["ty"]="primary",["sc"]={{["n"]="Combat"}}},' ..
    '{["n"]="Mage",["ty"]="primary",["sc"]={{["n"]="Frost"}}},{["n"]="Shaman",["ty"]="primary",["sc"]={{["n"]="Restoration"}}},{["n"]="Absence",["ty"]="default"}}'
  local function su(i, n, c, sp) return string.format('{["i"]=%d,["p"]=%d,["u"]="%d",["n"]="%s",["cs"]="%s"%s}', i, i, 900 + i, n, c, sp and (',["sp"]="' .. sp .. '"') or "") end
  local sus = table.concat({ su(12, "Ironshield", "Tank", "Protection"), su(5, "Hulkie", "Warrior", "Fury"), su(1, "Morywa", "Druid", "Feral"),
    su(9, "Luka (Azoran)", "Druid", "Restoration"), su(6, "Zeno", "Paladin", "Holy1"), su(8, "Arameoss", "Paladin", "Retribution"),
    su(2, "Knewal", "Rogue", "Combat"), su(4, "KatyBree", "Rogue", "Combat"), su(11, "Solon", "Mage", "Frost"),
    su(10, "Donzill/Dvinit", "Shaman", "Restoration"), su(3, "Turururu", "Absence"), su(7, "Shydosin", "Mage", "Frost"),
    su(14, "Storm", "Mage", "Frost"), su(13, "Hoptu", "Tentative"), su(15, "Benji/Touren", "Absence"), su(16, "Epicnamedude", "Absence") }, ",")
  local ev = string.format('{["i"]="111",["tl"]="Blackwing Lair",["s"]=%d,["et"]=%d,["le"]="Ironshield",["su"]=12,["ci"]="555",["t"]="7",["li"]=40,' ..
    cls .. ',["si"]={' .. sus .. '}}', start, start + 3 * 3600)
  fromBot('DAUTH::{["success"]=true,["player"]="Ironshield",["userId"]="912"}')
  fromBot('EVENTS::{["events"]={{["i"]="111",["tl"]="Molten Core",["s"]=' .. start .. ',["l"]=40}},["player"]="Ironshield"}')
  local msg = "EVENT::" .. ev
  local n = math.ceil(string.len(msg) / 240)
  fromBot("CT::" .. n)
  for i = 1, n do fromBot("C" .. i .. "::" .. string.sub(msg, (i - 1) * 240 + 1, i * 240)) end
end)

-- a consumables check (Officer > Raid prep)
do
  local P = sepgp_prep
  local function row(name, class, flask, elixirs, food, res, src)
    P.rows[name] = { class = class, online = 1, flask = flask, elixirs = elixirs or {}, food = food,
      res = res or {}, src = src or "addon" }
    table.insert(P.order, name)
  end
  P.rows, P.order, P.at = {}, {}, time() - 60
  row("Ironshield", "Warrior", "Flask of the Titans", { "Elixir of the Mongoose", "Juju Power" }, "Well Fed",
    { fire = 212, nature = 30, frost = 15, shadow = 40 })
  row("Hulkie", "Warrior", nil, { "Elixir of the Giants" }, "Well Fed", { fire = 180, nature = 10, frost = 10, shadow = 10 })
  row("Morywa", "Druid", nil, { "Elixir of the Mongoose" }, nil, { fire = 95, nature = 40, frost = 25, shadow = 25 })
  row("Zeno", "Paladin", "Distilled Wisdom", {}, "Well Fed", { fire = 160, nature = 5, frost = 5, shadow = 70 })
  row("Knewal", "Rogue", nil, {}, nil, nil, "scan")
  row("Solon", "Mage", "Supreme Power", { "Greater Arcane Elixir" }, "Well Fed", { fire = 140, nature = 0, frost = 30, shadow = 10 })
  row("Alphaq", "Shaman", nil, { "Mana Regeneration" }, "Well Fed", { fire = 120, nature = 15, frost = 15, shadow = 15 })
end

local screens = {}
local function shot(name) table.insert(screens, name) dump(UI.frame, name) end

UI:Open("standings")
for _, g in ipairs(UI.groups) do
  for _, e in ipairs(g.entries) do
    local okS, err = pcall(function() UI:ShowTab(e.key) end)
    if okS then
      local okD, errD = pcall(shot, g.key .. "-" .. e.key)
      if not okD then print("dump " .. e.key .. ": " .. tostring(errD)) end
    else print("open " .. e.key .. ": " .. tostring(err)) end
  end
end
-- each Settings section
local p = UI.pages.prefs
if p and p.sectionButtons then
  for k, b in pairs(p.sectionButtons) do
    this = b
    if b.__scripts.OnClick then pcall(b.__scripts.OnClick) end
    -- its preview, partway through (the shot is otherwise its first frame)
    local P = sepgp_preview
    local sc = P and P.current and P.scenes[P.current]
    if sc and sc.frame then pcall(sc.update, sc, sc.period * 0.45) end
    pcall(shot, "settings-" .. k)
  end
end
-- the soft-reserve picker (Calendar: Choose items)
pcall(function()
  local SS = sepgp_srsheet
  UI:ShowTab("calendar")
  local cp = UI.pages.calendar
  local sh = SS:ForEvent("111") or SS:New("ZG", { per = 1, plus = 10, raidAt = time() + 86400, eventId = "111" })
  local items = SS:Items(sh.raid)
  local icons = { "INV_Helmet_01", "INV_Chest_Plate16", "INV_Weapon_ShortBlade_04", "INV_Misc_Bag_09", "INV_Boots_05" }
  for i, it in ipairs(items) do
    if i <= 12 then
      local q = (i == 3 or i == 8) and 3 or (i == 6) and 5 or 4
      wow.items[it.id] = { SS:ItemName(it.id), "item:" .. it.id, q, 60, "Armor", "Plate", 1, "INVTYPE_HEAD",
        "Interface\\Icons\\" .. icons[math.mod(i, 5) + 1] }
    end
  end
  cp.sel = "e:111"
  cp.picking = true
  cp:Refresh()
  pcall(shot, "calendar-picker")
  cp.find:SetText("hexxer")
  cp:Refresh()
  pcall(shot, "calendar-picker-find")
  cp.find:SetText("")
  cp.picking = false
  -- what is reserved: on the event's card (the button, then over the card),
  -- and under a sheet with no Discord raid
  local function fill(sheet)
    local picks = { Ironshield = { 1, 4 }, Hulkie = { 1 }, Zeno = { 3 }, Solon = { 2, 6 }, Knewal = { 1 }, Arameoss = { 8 }, KatyBree = { 6 } }
    sheet.picks = sheet.picks or {}
    for who, idx in pairs(picks) do
      local ids = {}
      for _, i in ipairs(idx) do table.insert(ids, items[i].id) end
      sheet.picks[who] = { ids = ids, t = time() }
    end
  end
  fill(sh)
  cp:Refresh()
  this = cp.resBtn
  cp.resBtn.__scripts.OnClick()
  pcall(shot, "calendar-reservations")
  cp.viewing = false
  local s2 = SS:New("ZG", { per = 2, plus = 10, raidAt = time() + 2 * 86400 })
  fill(s2)
  cp.sel = "s:" .. s2.id
  cp:Refresh()
  pcall(shot, "calendar-sheet")
  cp.sel = "e:111"
end)
-- the popups raiders see
local function popShot(name, frame)
  if not frame then print("no frame for " .. name) return end
  local okD, errD = pcall(dump, frame, name)
  if okD then table.insert(screens, name) else print("dump " .. name .. ": " .. tostring(errD)) end
end
UI.frame:Hide()
local okB, errB = pcall(function()
  sepgp:ShowBidPopup(wow.items[16901][2], "[Stormrage Legguards]", 50, "Ironshield")
  sepgp.bids_main = { { "Alphaq", "Shaman", 692, 226, 3.06 }, { "Flashheal", "Druid", 396, 138, 2.87 } }
  sepgp.bids_flex = { { "Lagodass", "Priest", 322, 116, 2.78 } }
  sepgp.bids_off = { { "Ironshield", "Warrior", 137, 61, 2.25 } }
  sepgp.bids_tm = {}
  sepgp:UpdateBidPopupList()
end)
if not okB then print("bid popup: " .. tostring(errB)) end
local bidF = sepgp.CreateBidPopup and sepgp:CreateBidPopup()
popShot("popup-bid", bidF)
if bidF then bidF:Hide() end
local okW, errW = pcall(function() sepgp_fx:Won(wow.items[14152][2], "MS  ·  50 GP") end)
if not okW then print("banner: " .. tostring(errW)) end
popShot("popup-won", sepgp_fx.banner)
if sepgp_fx.banner then sepgp_fx.banner:Hide() end
local okR, errR = pcall(function()
  local RP = sepgp_rollPopup
  RP:Handle("ROLL:S;SR;20;1;-;" .. wow.items[18562][2] .. ";Ironshield:10:1,Zeno:0:1,Benji:0:1,Azoran:0:1", "Ironshield")
  RP:Handle("ROLL:R;Zeno;91;MS;91", "Ironshield")
  RP:Handle("ROLL:R;Azoran;79;OS;79", "Ironshield")
  RP:Handle("ROLL:R;Benji;64;MS;64", "Ironshield")
end)
if not okR then print("roll popup: " .. tostring(errR)) end
popShot("popup-roll", sepgp_rollPopup.frame or BoWEPGPRollPopup)
-- the master looter's one window: the loot, and the roll under it
pcall(function()
  if sepgp_rollPopup.frame then sepgp_rollPopup.frame:Hide() end
  local LW, R = sepgp_lootWin, sepgp_rollsMod
  raid({ { "Ironshield", 60, 1 }, { "Rimorol", 60, 1 }, { "Tururururu", 60, 1 }, { "Zeno", 60, 1 } })
  wow.lootMethod, wow.lootMasterPartyID, wow.lootMasterRaidID, wow.raidLeader = "master", 0, 1, 1
  sepgp_anim:SetPref("lootWindow", true)
  wow.loot = { wow.items[18562][2], wow.items[16901][2], wow.items[14152][2] }
  wow.fire("LOOT_OPENED")
  LW:Roll({ link = wow.loot[3], slot = 3 })
  wow.roll("Rimorol", 21)
  wow.roll("Tururururu", 1)
  local screen = CreateFrame("Frame")
  screen:SetAllPoints(UIParent)
  local okD, errD = pcall(dump, screen, "ml-loot-roll", { LW.frame, R.frame })
  if okD then table.insert(screens, "ml-loot-roll") else print("dump ml: " .. tostring(errD)) end
end)
-- what a raider (not an officer) sees
pcall(function()
  wow.canEditOfficerNote = nil
  UI:Open("softres")
  pcall(shot, "raider-softres")
  local sp = UI.pages.softres.reserve
  sp.picking = true sp:Refresh()
  pcall(shot, "raider-softres-pick")
  sp.picking = false
  local sw = UI.pages.softres
  wow.canEditOfficerNote = 1
  sepgp_plusone_on, sepgp_plusones = true, { n = { Alice = 1, Benji = 2 } }
  sw:ShowView("setup") sw:Refresh()
  pcall(shot, "ml-softres-setup")
  sepgp_plusone_on, sepgp_plusones = nil, nil
  sw:ShowView("reserve") sw:Refresh()
  wow.canEditOfficerNote = nil
  UI:Open("calendar")
  local cp = UI.pages.calendar
  cp:Refresh()
  pcall(shot, "raider-calendar")
  wow.canEditOfficerNote = 1
end)
-- every page a plain raider can open (not an officer, not leading or
-- master looting, didn't open the soft-reserve sheet): "rv-<page>"
pcall(function()
  wow.canEditOfficerNote = nil
  local lm, rl = wow.lootMethod, wow.raidLeader
  wow.lootMethod, wow.raidLeader = "group", nil
  local by = {}
  for _, sh in ipairs(sepgp_srsheet:List()) do by[sh] = sh.by sh.by = "Hulkie" end
  UI:Open("standings")
  for _, g in ipairs(UI.groups) do
    if not g.officer then
      for _, e in ipairs(g.entries) do
        if not e.officer and pcall(function() UI:ShowTab(e.key) end) then pcall(shot, "rv-" .. e.key) end
      end
    end
  end
  UI:ShowTab("prefs")
  local pp = UI.pages.prefs
  for k, b in pairs(pp and pp.sectionButtons or {}) do
    if b:IsShown() then
      this = b
      if b.__scripts.OnClick then pcall(b.__scripts.OnClick) end
      pcall(shot, "rv-settings-" .. k)
    end
  end
  for sh, v in pairs(by) do sh.by = v end
  wow.lootMethod, wow.raidLeader = lm, rl
  wow.canEditOfficerNote = 1
end)
-- the soft-reserve prompts: the reminder and the late joiner
pcall(function()
  local P, SS = sepgp_srPrompts, sepgp_srsheet
  local sh = SS:List()[1]
  if not sh then return end
  local f = P:Remind()
  f.sheet = sh
  f.text:SetText(string.format("You haven't soft-reserved for |cffffd100%s|r yet |cffa8a8a8(%d each, locks 20:30)|r", sh.title or sh.zone, sh.per or 1))
  f:Show()
  local okD, errD = pcall(dump, f, "prompt-remind")
  if okD then table.insert(screens, "prompt-remind") else print("dump remind: " .. tostring(errD)) end
  f:Hide()
  P.lateQueue = {}
  P:AskLate(sh, "Katybree")
  okD, errD = pcall(dump, P.late, "prompt-late")
  if okD then table.insert(screens, "prompt-late") else print("dump late: " .. tostring(errD)) end
  P.late:Hide()
end)
-- the Rankings page, with made-up raids from Chronicle
pcall(function()
  local CH = sepgp_chronicle
  sepgp_chronicle_db = nil
  -- the game's class colours (the emulated client paints every class white)
  local CC = { WARRIOR = { 0.78, 0.61, 0.43 }, ROGUE = { 1, 0.96, 0.41 }, MAGE = { 0.41, 0.8, 0.94 },
    WARLOCK = { 0.58, 0.51, 0.79 }, HUNTER = { 0.67, 0.83, 0.45 }, PRIEST = { 1, 1, 1 }, DRUID = { 1, 0.49, 0.04 },
    PALADIN = { 0.96, 0.55, 0.73 }, SHAMAN = { 0, 0.44, 0.87 } }
  for k, c in pairs(CC) do rawset(RAID_CLASS_COLORS, k, { r = c[1], g = c[2], b = c[3] }) end
  local roster = { UnitName("player") .. ":WARRIOR", "Brakka:ROGUE", "Elunea:MAGE", "Vexmora:WARLOCK", "Thornak:HUNTER",
    "Sylvari:PRIEST", "Kaelith:DRUID", "Moradin:PALADIN", "Zuljin:SHAMAN", "Grimlok:WARRIOR", "Nyxara:MAGE",
    "Fenwick:ROGUE", "Ashlee:PRIEST", "Durgan:PALADIN", "Ravyn:WARLOCK", "Ilsa:HUNTER" }
  local healer = { [6] = true, [7] = true, [8] = true, [13] = true, [14] = true }
  local specs = { "Fury", "Combat", "Fire", "Affliction", "Marksmanship", "Holy", "Restoration", "Holy", "Enhancement",
    "Fury", "Frost", "Combat", "Discipline", "Holy", "Destruction", "Beast Mastery" }
  local seed = 7
  local function rnd(n) seed = math.mod(seed * 1103515245 + 12345, 2147483648) return math.mod(seed, n) end
  local raids = {
    { "bw1x", "Blackwing Lair", 2, { "Razorgore the Untamed", "Vaelastrasz the Corrupt", "Broodlord Lashlayer", "Firemaw", "Ebonroc", "Flamegor", "Chromaggus", "Nefarian" } },
    { "mc2y", "Molten Core", 6, { "Lucifron", "Magmadar", "Gehennas", "Garr", "Baron Geddon", "Shazzrah", "Sulfuron Harbinger", "Golemagg the Incinerator", "Majordomo Executus", "Ragnaros" } },
    { "bw3z", "Blackwing Lair", 9, { "Razorgore the Untamed", "Vaelastrasz the Corrupt", "Broodlord Lashlayer", "Firemaw", "Ebonroc", "Flamegor" } },
    { "zg4w", "Zul'Gurub", 13, { "High Priestess Jeklik", "High Priest Venoxis", "High Priestess Mar'li", "Bloodlord Mandokir", "High Priest Thekal", "Hakkar" } },
    { "bw5o", "Blackwing Lair", 38, { "Razorgore the Untamed", "Vaelastrasz the Corrupt", "Broodlord Lashlayer" } },
    { "mc6o", "Molten Core", 45, { "Lucifron", "Magmadar", "Gehennas", "Garr" } },
  }
  for _, rd in ipairs(raids) do
    local b = {}
    for _, boss in ipairs(rd[4]) do
      local d, h = {}, {}
      for i = 1, table.getn(roster) do
        local base = healer[i] and 60 or (520 + (17 - i) * 22)
        local v = base + rnd(180)
        local sc = math.max(5, math.min(100, 100 - i * 5 + rnd(30) - 8))
        table.insert(d, { i, v, sc })
        if healer[i] then table.insert(h, { i, 420 + rnd(380), math.max(10, math.min(100, 95 - rnd(50))) }) end
      end
      table.sort(d, function(x, y) return x[2] > y[2] end)
      table.sort(h, function(x, y) return x[2] > y[2] end)
      local function str(t) local o = {} for _, e in ipairs(t) do table.insert(o, e[1] .. ":" .. e[2] .. ":" .. e[3]) end return table.concat(o, ",") end
      -- tanks: the player and Grimlok (warriors), Kaelith (a bear) now and then
      local n1, n2 = 40 + rnd(60), 10 + rnd(20)
      local tk = "1:" .. n1 .. ":" .. math.floor(n1 * (25 + rnd(20)) / 100) .. ":" .. math.floor(rnd(80) / 10) .. ":" .. math.floor(rnd(30) / 10) .. ":" .. (180 + rnd(220)) ..
        ":" .. (450 + rnd(300)) .. ":D"
      local off = rnd(3) == 0 and 7 or 10
      tk = tk .. "," .. off .. ":" .. n2 .. ":" .. math.floor(n2 * (20 + rnd(20)) / 100) .. ":" .. rnd(4) .. ":" .. rnd(2) .. ":" .. (120 + rnd(200)) ..
        ":" .. (300 + rnd(300)) .. ":" .. (off == 7 and "B" or "F")
      local died = rnd(3) == 0
      table.insert(b, { n = boss, s = 60 + rnd(200), d = str(d), h = str(h), x = died and ("4:1," .. (9 + rnd(5)) .. ":1") or "",
        w = rnd(4) == 0 and (1 + rnd(2)) or 0, tk = tk, pu = rnd(12), cl = rnd(5), tp = 700 + rnd(300), dl = died and ("4:" .. (20 + rnd(60)) .. ":Shadow Flame," .. (9 + rnd(5)) .. ":" .. (90 + rnd(60)) .. ":Melee") or "" })
    end
    CH:Store({ id = rd[1], n = rd[2], t = time() - rd[3] * 86400, k = table.getn(b), site = "https://capy.chronicleclassic.com",
      pl = roster, sp = specs, b = b, v = 4, wu = rd[1] == "bw3z" and "Chromaggus:3,Nefarian:2" or nil })
  end
  -- the newest raid's details: abilities and consumables (made up)
  local ab = { "Sinister Strike~Auto Attack~Eviscerate~Blade Flurry~Thorium Grenade", "Bloodthirst~Auto Attack~Whirlwind~Heroic Strike~Execute~Deep Wound",
    "Fireball~Scorch~Fire Blast~Ignite", "Shadow Bolt~Corruption~Curse of Agony~Siphon Life" }
  local function detail(i)
    local names, out, amt = {}, {}, 60000 - i * 2500
    for n in string.gfind(ab[math.mod(i, 4) + 1], "[^~]+") do table.insert(names, n) end
    for k, n in ipairs(names) do
      local hits = 8 + rnd(40)
      table.insert(out, n .. "~" .. math.floor(amt / (k * 1.4)) .. "~" .. hits .. "~" .. rnd(hits))
    end
    return i .. "~" .. table.concat(out, "^")
  end
  local dl = {}
  for i = 1, table.getn(roster) do if not healer[i] then table.insert(dl, detail(i)) end end
  local cons = { "Elixir of the Mongoose~2~1^Juju Power~2~0^Winterfall Firewater~2~1^Spirit of Zanza~1~1^Major Healthstone~1~0^Food (Well Fed)~1~1",
    "Greater Arcane Elixir~2~1^Mana Potion~3~0^Flask of Supreme Power~1~1^Dark Rune~2~0^Food (Well Fed)~1~1", "Elixir of the Sages~1~1^Mana Potion~4~0^Mageblood Potion~2~2" }
  local cl = {}
  for i = 1, table.getn(roster) do table.insert(cl, i .. "~" .. cons[math.mod(i, 3) + 1]) end
  local tl = {}
  for i = 1, table.getn(roster) do table.insert(tl, i .. "~Melee~" .. (i == 1 and 260000 or 12000 + rnd(8000)) .. "~90~3^Shadow Flame~" .. (14000 + rnd(9000)) .. "~4~0^Flame Buffet~" .. (6000 + rnd(4000)) .. "~12~0") end
  CH:StoreDetails({ id = "bw1x", b = 0, s = 1500, t = table.concat(tl, ";"), d = table.concat(dl, ";"), h = "6~Greater Heal~90000~40~6^Renew~30000~60~0;7~Healing Touch~85000~30~5^Rejuvenation~40000~50~0",
    c = table.concat(cl, ";") })
  sepgp_chronicle_db[(GetGuildInfo and GetGuildInfo("player")) or "?"].got = time() - 720
  UI:ShowTab("rankings")
  local rp = UI.pages.rankings
  rp.view, rp.metric, rp.boss = "raids", "dps", nil
  rp:Refresh() this = rp.rows[4] rp.rows[4].__scripts.OnEnter() pcall(shot, "rankings-raid") rp.rows[4].__scripts.OnLeave()
  rp.boss, rp.metric = 1, "hps"
  rp:Refresh() pcall(shot, "rankings-boss-healing")
  -- the wipes: two on the first boss, three on one never killed (made up)
  local r1 = CH:Raid("bw1x")
  r1.wp = { { n = r1.b[1].n, s = 150, c = 2, a = { 70, 80 }, d = r1.b[1].d, h = r1.b[1].h,
      t = { { pu = 3, cl = 0, tp = 300, tk = "1:50:15:4:2:320:520:D" }, { pu = 6, cl = 1, tp = 320, tk = "1:20:5:1:1:350:480:D,10:30:9:0:3:300:410:F" } } },
    { n = "The Prophet of Old", s = 240, c = 3, a = { 60, 90, 90 }, d = r1.b[1].d, h = r1.b[1].h,
      t = { { tk = "" }, { pu = 2, cl = 0, tp = 280, tk = "10:40:12:0:2:260:430:F" }, { tk = "" } } } }
  CH:Touch()
  rp.boss, rp.metric, rp.wipes = 1, "dps", true
  rp:Refresh() pcall(shot, "rankings-boss-wipes")
  rp.boss, rp.wipeK = nil, 2
  rp:Refresh() pcall(shot, "rankings-wiped-only")
  rp.metric, rp.wipeK, rp.boss, rp.scope = "tanks", nil, nil, "all"
  rp:Refresh() pcall(shot, "rankings-tanks-wipes")
  rp.metric, rp.wipeK, rp.wipes = "dps", nil, nil
  rp.view, rp.boss = "guild", nil
  rp:Refresh() pcall(shot, "rankings-guild")
  rp.metric = "dps"
  rp:Refresh() pcall(shot, "rankings-guild-dps")
  rp.view, rp.metric = "you", "dps"
  rp:Refresh() pcall(shot, "rankings-you")
  rp.view, rp.metric = "raids", "records"
  rp:Refresh() pcall(shot, "rankings-records")
  rp.view, rp.metric = "you", "records"
  rp:Refresh() pcall(shot, "rankings-you-records")
  rp.view, rp.metric = "raids", "records"
  rp.view, rp.metric, rp.raidId, rp.cPlayer = "raids", "consumes", "bw1x", nil
  rp:Refresh() pcall(shot, "rankings-consumes")
  rp.cAll = true
  rp:Refresh() pcall(shot, "rankings-consumes-all")
  rp.cAll = false
  -- the details card, beside a row (moved into the window for the picture)
  rp.view, rp.metric, rp.boss = "raids", "dps", nil
  rp:Refresh()
  -- the mouse on the row's bar, as in the game
  local oldCursor = GetCursorPosition
  local okc, cx, cy = pcall(function() local l = rp.rows[2]:GetLeft() local _, y = rp.rows[2]:GetCenter() return l + 60, y end)
  if okc and cx then GetCursorPosition = function() return cx, cy end end
  this = rp.rows[2] rp.rows[2].__scripts.OnEnter()
  GetCursorPosition = oldCursor
  local tip = sepgp_rank2.tip
  if tip then
    pcall(shot, "rankings-details")
    rp.rows[2].__scripts.OnLeave()
  end
  sepgp_rank2:ShowLink(rp) pcall(shot, "rankings-link") rp.popup:Hide()
  -- tanks, the class filter, the consumes check
  rp.view, rp.metric, rp.raidId = "raids", "tanks", "bw1x"
  rp:Refresh() pcall(shot, "rankings-tanks")
  rp.view = "guild"
  rp:Refresh() pcall(shot, "rankings-guild-tanks")
  rp.view, rp.classFilter = "guild", "Warrior"
  rp:Refresh() pcall(shot, "rankings-guild-class")
  rp.classFilter = nil
  rp.view, rp.metric = "raids", "consumes"
  rp:Refresh()
  sepgp_rank3:ShowConsumeCheck(rp) rp.cpop.ep:SetText("5") pcall(shot, "rankings-consumes-check") rp.cpop:Hide()
  sepgp_chronicle_db = nil
  rp.view = "raids"
end)
-- AH Prices and the Census (botextras.lua, marketui.lua), with made-up data
pcall(function()
  local BX = sepgp_botextras
  sepgp_market_db = nil
  local now = time()
  local items = { { 13452, "Elixir of the Mongoose", 25500, 21000, 31000, 27, 60 }, { 12640, "Lionheart Helm", 9000000, 8000000, 9900000, 4, 300 },
    { 13446, "Major Healing Potion", 6800, 5100, 8200, 30, 900 }, { 2589, "Linen Cloth", 45, 30, 80, 30, 1500 },
    { 20007, "Mageblood Potion", 15500, 12000, 19000, 22, 4000 }, { 12451, "Juju Power", 9200, 7000, 11000, 18, 7000 },
    { 13510, "Flask of the Titans", 412000, 380000, 455000, 29, 20000 }, { 15417, "Devilsaur Leather", 31000, 26000, 36000, 25, 90000 } }
  for _, it in ipairs(items) do
    BX:KeepPrice({ i = it[1], n = it[2], a = it[3], lo = it[4], hi = it[5], d = it[6], at = now - it[7] })
  end
  BX.last = { q = "mongoose", i = 13452, matches = { { i = 13452, n = "Elixir of the Mongoose" }, { i = 13491, n = "Recipe: Elixir of the Mongoose" } } }
  UI:Open("market")
  local mp = UI.pages.market
  mp.box:SetText("mongoose")
  mp:Refresh() pcall(shot, "market")
  -- matches, none picked yet; the box completing a name
  local keepLast = BX.last
  BX.last = { q = "flask of supreme", matches = { { i = 13512, n = "Flask of Supreme Power" }, { i = 13491, n = "Recipe: Flask of Supreme Power" } } }
  mp.picked = nil
  mp.box.hasFocus = true
  mp.box:SetText("flask of t")
  mp:Suggest()
  mp:Refresh() pcall(shot, "market-matches")
  mp.box.hasFocus = nil mp:Suggest()
  BX.last = keepLast
  local cells = {}
  local spread = { [1] = 9, [3] = 5, [4] = 8, [7] = 3, [10] = 4, [2] = 9, [5] = 7, [6] = 5, [8] = 6, [9] = 4 }
  local classes = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }
  for race, w in pairs(spread) do
    for k, cl in ipairs(classes) do
      local ok = not ((cl == 2 and not BX.ALLIANCE[race]) or (cl == 7 and BX.ALLIANCE[race]))
      if ok then
        for _, lv in ipairs({ 60, 60, 58, 45, 32, 19, 7 }) do
          local n = math.mod(w * 7 + k * 3 + lv, 9) + (lv == 60 and w or 0)
          if n > 0 then table.insert(cells, race .. ":" .. cl .. ":" .. lv .. ":" .. n) end
        end
      end
    end
  end
  sepgp_market_db.census = nil
  BX.scanning = true
  UI:Open("census")
  UI.pages.census:Refresh() pcall(shot, "census-scanning")
  BX.scanning = nil
  BX:OnCensus({ t = now - 720, d = 214, q = 268, sc = 0, c = table.concat(cells, ",") })
  UI:Open("census")
  UI.pages.census:Refresh() pcall(shot, "census")
  UI.pages.census.side = "horde" UI.pages.census.max = true
  UI.pages.census:Refresh() pcall(shot, "census-horde60")
  UI.pages.census.side = "all" UI.pages.census.max = false
end)
-- the loot window's preview (Settings: Preview loot window)
pcall(function()
  local LW = sepgp_lootWin
  if LW.frame then LW.closing = true LW.frame:Hide() LW.closing = nil end
  LW:Preview()
  local okD, errD = pcall(dump, LW.frame, "loot-preview")
  if okD then table.insert(screens, "loot-preview") else print("dump loot-preview: " .. tostring(errD)) end
  LW.frame:Hide()
end)
-- the tour, a few of its steps
pcall(function()
  wow.canEditOfficerNote = nil
  UI:Open("standings")
  sepgp_tour:Start()
  local TF = sepgp_tour.frame
  -- the whole screen, with nothing else on it
  local screen = CreateFrame("Frame")
  screen:SetAllPoints(UIParent)
  local function tourShot(name)
    local okD, errD = pcall(dump, screen, name, { UI.frame, TF.mark, TF, sepgp:CreateBidPopup() })
    if okD then table.insert(screens, name) else print("dump " .. name .. ": " .. tostring(errD)) end
  end
  for i = 1, 6 do
    sepgp_tour:Go(i)
    tourShot("tour-" .. i)
  end
  sepgp_tour:Stop()
  wow.canEditOfficerNote = 1
end)
print(table.getn(screens) .. " screens")
