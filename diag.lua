-- diag.lua
-- Finding problems in the game:
--   * Error catcher: Lua errors from BoW-EPGP's files are kept (the last 20,
--     with where they happened) in sepgp_errors, so they can be copied out of
--     the game (/bowepgp errors, or the minimap menu) instead of read off a
--     screenshot. The usual error handler (Blizzard's, BugSack...) still runs.
--   * Self-check (/bowepgp selfcheck): opens every tab and dialog of the
--     window, then looks for errors, text that is cut off, buttons that run
--     past their window's edge or sit on top of each other, and lists them.
-- Loaded last (after ui.lua). WoW 1.12 / Lua 5.0 compatible.

local D = {}
sepgp_diag = D

D.KEEP = 20
local function say(msg) sepgp:defaultPrint(msg) end

---------------------------------------------------------------------------
-- Error catcher
---------------------------------------------------------------------------
local function store()
  if type(sepgp_errors) ~= "table" then sepgp_errors = {} end
  return sepgp_errors
end

-- an error from one of our files (or one we raised in the self-check)
local function ours(msg, stack)
  local s = tostring(msg or "") .. "\n" .. tostring(stack or "")
  return string.find(s, "BoW%-EPGP") or string.find(s, "AddOns[\\/]BoW") ~= nil
end

function D:Record(msg, stack)
  local l = store()
  msg = tostring(msg or "?")
  -- the same error again: count it
  for _, e in ipairs(l) do
    if e.msg == msg then
      e.count = (e.count or 1) + 1
      e.t = time()
      return e
    end
  end
  local e = { t = time(), msg = msg, stack = stack, count = 1, version = sepgp._versionString }
  table.insert(l, e)
  while table.getn(l) > self.KEEP do table.remove(l, 1) end
  if not self.told then
    self.told = true
    say("|cffff8a6aBoW-EPGP hit an error.|r Type /bowepgp errors to copy it (and send it to whoever maintains the addon).")
  end
  if sepgp_ui and sepgp_ui.errorsFrame and sepgp_ui.errorsFrame:IsShown() then sepgp_ui.errorsFrame:Refresh() end
  return e
end

function D:Count() return table.getn(store()) end
function D:Clear() sepgp_errors = {} self.told = nil end

function D:Text()
  local l = store()
  if table.getn(l) == 0 then return "No BoW-EPGP errors recorded." end
  local out = {}
  table.insert(out, string.format("BoW-EPGP %s errors (%d), newest last:", tostring(sepgp._versionString), table.getn(l)))
  for i, e in ipairs(l) do
    table.insert(out, "")
    table.insert(out, string.format("%d. %s%s  (version %s)", i, date("%Y-%m-%d %H:%M", e.t),
      (e.count or 1) > 1 and string.format(", %d times", e.count) or "", tostring(e.version)))
    table.insert(out, e.msg)
    if e.stack and e.stack ~= "" then table.insert(out, e.stack) end
  end
  -- "|" starts colour and link codes in the game: show it doubled
  return (string.gsub(table.concat(out, "\n"), "|", "||"))
end

---------------------------------------------------------------------------
-- Problem report: everything someone fixing BoW-EPGP needs, as one text to
-- copy (the Errors window's Copy report, /bowepgp report). No names: your
-- role, not who you are.
---------------------------------------------------------------------------
local function safe(fn, default)
  local okRun, a, b, c, d = pcall(fn)
  if okRun then return a, b, c, d end
  return default
end

-- the addons that are loaded, ours left out
function D:Addons()
  local out = {}
  local n = safe(function() return GetNumAddOns() end, 0) or 0
  for i = 1, n do
    local name = safe(function() return GetAddOnInfo(i) end)
    if name and name ~= "BoW-EPGP" and safe(function() return IsAddOnLoaded(i) end) then
      table.insert(out, name)
    end
  end
  table.sort(out)
  return out
end

function D:Report(note)
  local out = {}
  local function add(s) table.insert(out, s) end
  local function line(k, v) add(string.format("%-11s %s", k .. ":", tostring(v))) end
  add("=== BoW-EPGP problem report, " .. date("%Y-%m-%d %H:%M") .. " ===")
  line("What", (note and note ~= "") and note or "(not filled in)")
  line("Version", sepgp._versionString or "?")
  local ver, build, bdate = safe(function() return GetBuildInfo() end)
  line("Client", string.format("%s build %s (%s), %s", tostring(ver), tostring(build), tostring(bdate),
    tostring(safe(function() return GetLocale() end, "?"))))
  -- the screen: scale is where most layout trouble comes from
  local useScale = safe(function() return GetCVar("useUiScale") end, "?")
  line("Screen", string.format("UI scale %s (%s), effective %.2f, %s", tostring(safe(function() return GetCVar("uiScale") end, "?")),
    (useScale == "1") and "on" or "off", tonumber((safe(function() return UIParent:GetEffectiveScale() end, 0))) or 0,
    tostring(safe(function() return GetCVar("gxResolution") end, "?"))))
  line("Running", string.format("%.0f FPS, %d KB Lua memory", tonumber((safe(function() return GetFramerate() end, 0))) or 0,
    tonumber((safe(function() return gcinfo() end, 0))) or 0))
  -- the player's situation, without their name
  local raid = safe(function() return GetNumRaidMembers() end, 0) or 0
  local method = safe(function() return GetLootMethod() end, "?")
  line("You", string.format("%s, %s, loot %s%s", sepgp._isAdmin and sepgp._isAdmin() and "officer" or "raider",
    raid > 0 and (raid .. " in raid") or "not in a raid", tostring(method),
    (sepgp.lootMaster and safe(function() return sepgp:lootMaster() end)) and ", you are master looter" or ""))
  local pf = sepgp_pfui and sepgp_pfui.IsEnabled and sepgp_pfui.IsEnabled()
  local pfv = pf and safe(function() return GetAddOnMetadata("pfUI", "Version") end)
  line("pfUI", pf and ("yes" .. (pfv and (" " .. pfv) or "")) or "no")
  if pf and sepgp_pfui.LastErrors then
    for k, v in pairs(sepgp_pfui.LastErrors()) do add("  pfUI " .. k .. ": " .. tostring(v)) end
  end
  local addons = self:Addons()
  line("Addons", table.getn(addons) .. " others loaded")
  if table.getn(addons) > 0 then add("  " .. table.concat(addons, ", ")) end
  line("Settings", sepgp_ui and sepgp_ui.ExportPrefs and sepgp_ui:ExportPrefs() or "?")
  add("")
  add(self:SelfCheckText() or "Self-check: not run.")
  add("")
  -- D:Text() doubles | for the text box; undo that here, once for the lot
  add((string.gsub(self:Text(), "||", "|")))
  local log = type(SEPGP_DEBUG_LOG) == "table" and SEPGP_DEBUG_LOG or {}
  local n = table.getn(log)
  if n > 0 then
    add("")
    add(string.format("Debug log (last %d of %d):", math.min(15, n), n))
    for i = math.max(1, n - 14), n do add("  " .. tostring(log[i])) end
  end
  add("=== end ===")
  return (string.gsub(table.concat(out, "\n"), "|", "||"))
end

-- runs the self-check, then shows the report in the Errors window
function D:ReportCommand(note)
  pcall(function() self:SelfCheck() end)
  local f = sepgp_ui and sepgp_ui:Errors()
  if f and f.ShowReport then f:ShowReport(note) end
  say("Problem report ready: Ctrl+C, then send it to whoever maintains BoW-EPGP.")
end

-- wrap whatever error handler is in place; again if another addon replaces it
local installed
function D:Install()
  if not (geterrorhandler and seterrorhandler) then return end
  local current = geterrorhandler()
  if current == installed then return end
  local inner = current
  installed = function(msg)
    local stack = debugstack and debugstack(2, 12, 0) or nil
    if ours(msg, stack) then pcall(D.Record, D, msg, stack) end
    if inner then return inner(msg) end
  end
  seterrorhandler(installed)
end
D:Install()
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function() D:Install() end)

-- runs fn; an error is recorded (not shown) and returned
function D:Try(what, fn)
  local okRun, err = pcall(fn)
  if okRun then return nil end
  self:Record(what .. ": " .. tostring(err), nil)
  return tostring(err)
end

---------------------------------------------------------------------------
-- Layout checks
---------------------------------------------------------------------------
local function rect(f)
  local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
  if not (l and r and t and b) then return nil end
  if r - l < 1 or t - b < 1 then return nil end
  return l, r, t, b
end

local function label(f)
  if f.label and f.label.GetText and f.label:GetText() then return '"' .. f.label:GetText() .. '"' end
  if f.GetText and f:GetObjectType() ~= "EditBox" and f:GetText() then return '"' .. string.sub(f:GetText(), 1, 40) .. '"' end
  if f.GetName and f:GetName() then return f:GetName() end
  return "a " .. string.lower(f:GetObjectType() or "frame")
end

local function shown(f)
  if f.IsVisible then return f:IsVisible() end
  return f:IsShown()
end

local function pack(...) return arg end

-- every problem in `root` (a window): { "text", ... }
-- what: the window's name for the report
function D:Inspect(root, what, out)
  out = out or {}
  local rl, rr, rt, rb = rect(root)
  local TOL = 2
  local function add(s) table.insert(out, what .. ": " .. s) end
  local function walk(f, inScroll)
    -- text: cut off in a button, or more lines than its height holds
    for _, r in ipairs(pack(f:GetRegions())) do
      if r.GetObjectType and r:GetObjectType() == "FontString" and shown(r) and (r:GetText() or "") ~= "" then
        local sw, w, h = r:GetStringWidth() or 0, r:GetWidth() or 0, r:GetHeight() or 0
        local _, size = r:GetFont()
        size = size or 12
        if f:GetObjectType() == "Button" and f.label == r and sw > (f:GetWidth() or 0) - 4 then
          add(string.format('the button text "%s" is wider than its button', string.sub(r:GetText(), 1, 40)))
        elseif w > 0 and h > 0 and h < size * 3 and not r.sepgpTruncates and sw > w + TOL and math.ceil(sw / w) > math.max(1, math.floor(h / size)) then
          add(string.format('"%s" is cut off (%d px of text in %d px)', string.sub(r:GetText(), 1, 40), sw, w))
        end
        if rl and not inScroll then
          local l, rr2 = r:GetLeft(), r:GetRight()
          local x = (r:GetJustifyH() == "RIGHT") and rr2 or l
          if l and rr2 and (l < rl - TOL or rr2 > rr + TOL) and sw > 0 then
            add(string.format('"%s" runs past the window\'s edge', string.sub(r:GetText(), 1, 40)))
          end
        end
      end
    end
    -- buttons: past the window's edge, or on top of one another
    local kids = pack(f:GetChildren())
    local buttons = {}
    for _, c in ipairs(kids) do
      if shown(c) then
        local isScroll = inScroll or c:GetObjectType() == "ScrollFrame"
        local cl, cr, ct, cb = rect(c)
        -- a frame around the whole window, at any depth, is a border or a
        -- shadow (pfUI's skin adds both, the shadow inside the border)
        local wraps = cl and rl and cl <= rl and cr >= rr and ct >= rt and cb <= rb
        if cl and rl and not isScroll and not wraps and (cl < rl - TOL or cr > rr + TOL or ct > rt + TOL or cb < rb - TOL) then
          -- which edges, by how much, and how big it is: enough to find it
          local past = {}
          if cl < rl - TOL then table.insert(past, string.format("left by %d", rl - cl)) end
          if cr > rr + TOL then table.insert(past, string.format("right by %d", cr - rr)) end
          if ct > rt + TOL then table.insert(past, string.format("top by %d", ct - rt)) end
          if cb < rb - TOL then table.insert(past, string.format("bottom by %d", rb - cb)) end
          add(string.format("%s runs past the window's edge (%s px; %dx%d)", label(c), table.concat(past, ", "), cr - cl, ct - cb))
        end
        if cl and c:GetObjectType() == "Button" and not c.isListRow then table.insert(buttons, { c, cl, cr, ct, cb }) end
        walk(c, isScroll)
      end
    end
    for i = 1, table.getn(buttons) do
      for j = i + 1, table.getn(buttons) do
        local a, b = buttons[i], buttons[j]
        local w = math.min(a[3], b[3]) - math.max(a[2], b[2])
        local h = math.min(a[4], b[4]) - math.max(a[5], b[5])
        if w > TOL and h > TOL then add(label(a[1]) .. " and " .. label(b[1]) .. " overlap") end
      end
    end
  end
  walk(root, false)
  return out
end

---------------------------------------------------------------------------
-- The self-check: every tab and dialog
---------------------------------------------------------------------------
local SAMPLE_ITEM = "|cffa335ee|Hitem:18814:0:0:0|h[Choker of the Firelord]|h|r"

function D:SelfCheck()
  local UI = sepgp_ui
  local problems, errors = {}, {}
  local function try(what, fn)
    local err = self:Try(what, fn)
    if err then table.insert(errors, what .. ": " .. err) end
  end
  local before = UI.current
  local wasShown = UI.frame and UI.frame:IsShown()
  local officer = sepgp._isAdmin()
  local checked = 0
  -- the tabs
  try("open the window", function() UI:Open() end)
  for _, key in ipairs({ "standings", "points", "log", "loot", "raidnight", "softres", "wishlist", "prefs", "settings", "backups" }) do
    local tab
    for _, t in ipairs(UI.tabs or {}) do if t.key == key then tab = t end end
    if officer or not (tab and tab.officer) then
      try("the " .. key .. " tab", function()
        UI:ShowTab(key)
        if UI.current == key and UI.frame then
          self:Inspect(UI.frame, "Tab " .. ((tab and tab.label) or key), problems)
          checked = checked + 1
        end
      end)
    end
  end
  -- the dialogs
  local dialogs = {}
  if officer then
    table.insert(dialogs, { "Alts", function() return UI:OpenAlts() end })
    table.insert(dialogs, { "Decay preview", function() return UI:DecayPreview() end })
    table.insert(dialogs, { "Note space", function() return UI:NoteSpace() end })
    table.insert(dialogs, { "Inactive players", function() return UI:Inactive() end })
    table.insert(dialogs, { "Wanted tonight", function() return UI:WantedTonight() end })
    table.insert(dialogs, { "Backup as text", function() return UI:BackupText() end })
    table.insert(dialogs, { "Item price and priority", function() return UI:ItemDialog(18814) end })
  end
  table.insert(dialogs, { "Errors", function() return UI:Errors() end })
  table.insert(dialogs, { "Copy / paste window", function()
    if sepgp_standings and sepgp_standings.Export then sepgp_standings:Export() end
    return getglobal("shooty_exportframe")
  end })
  for _, d in ipairs(dialogs) do
    try(d[1], function()
      local f = d[2]()
      if f then
        self:Inspect(f, d[1], problems)
        checked = checked + 1
        f:Hide()
      end
    end)
  end
  -- the bid window, unless a real bid is on
  if not (sepgp._runningBid or (sepgp.bid_item and sepgp.bid_item.linkFull)) then
    try("the bid window", function()
      sepgp:ShowBidPopup(SAMPLE_ITEM, "[Choker of the Firelord]", 50, sepgp._playerName or UnitName("player"))
      self:Inspect(SepgpBidPopup, "Bid window", problems)
      checked = checked + 1
      -- and once a bid is in ("Your bid" box)
      local bf = sepgp_bid_popup
      if bf then
        bf.currentBid = "MS"
        sepgp:UpdateBidPopupList()
        self:Inspect(SepgpBidPopup, "Bid window (your bid)", problems)
        checked = checked + 1
        bf.currentBid = nil
        -- the other styles too
        local prefs = sepgp_anim and sepgp_anim:Prefs()
        if prefs then
          local was = prefs.bidStyle
          for _, st in ipairs({ "compact", "slim" }) do
            prefs.bidStyle = st
            sepgp:UpdateBidPopupList()
            self:Inspect(SepgpBidPopup, "Bid window (" .. st .. ")", problems)
            checked = checked + 1
          end
          prefs.bidStyle = was
          sepgp:UpdateBidPopupList()
        end
      end
      sepgp:HideBidPopup()
    end)
  end
  -- the raiders' roll popup with a TMOG-first result, unless a roll is on
  local P = sepgp_rollPopup
  if P and P.Handle and not (P.cur and not P.cur.done) then
    try("the roll popup", function()
      local saved = { P.cur, P.result, P.hideAt }
      P:Handle("ROLL;S;NORMAL;30;1;-;" .. SAMPLE_ITEM .. ";-", "")
      P:Handle("ROLL;R;Alice;91;MS;91", "")
      P:Handle("ROLL;R;Bob;98;TM;98", "")
      P:Handle("ROLL;W;NORMAL;" .. SAMPLE_ITEM .. ";Alice:91:MS:Bob", "")
      if P.frame and P.frame:IsShown() then
        self:Inspect(P.frame, "Roll popup", problems)
        checked = checked + 1
        P.frame:Hide()
      end
      P.cur, P.result, P.hideAt = saved[1], saved[2], saved[3]
    end)
  end
  -- the master looter's roll window with a result, unless a roll is on
  local R = sepgp_rollsMod
  if R and R.Window and not R.cur and not R.result then
    try("the roll window", function()
      local wasOpen = R.frame and R.frame:IsShown()
      local savedItems = R.items
      R.result = { link = SAMPLE_ITEM, winners = {
        { name = "Alice", roll = 91, type = "MS", tm = "Bob" },
        { name = "Carl", roll = 64, type = "OS" } } }
      R.awardIndex = 1
      R:ShowWindow({})
      self:Inspect(R.frame, "Roll window", problems)
      checked = checked + 1
      R.result, R.awardIndex = nil, nil
      R.items = savedItems
      if wasOpen then R:Refresh() else R.frame:Hide() end
    end)
  end
  -- put the window back
  try("close the window", function()
    if before then UI:ShowTab(before) end
    if not wasShown and UI.frame then UI.frame:Hide() end
  end)
  self.last = { problems = problems, errors = errors, checked = checked, t = time() }
  return self.last
end

function D:SelfCheckCommand()
  local r = self:SelfCheck()
  say(string.format("Self-check: %d windows looked at, %d errors, %d layout problems.", r.checked,
    table.getn(r.errors), table.getn(r.problems)))
  for i, e in ipairs(r.errors) do if i <= 5 then say("|cffff8a6aError:|r " .. e) end end
  for i, p in ipairs(r.problems) do if i <= 10 then say("|cffffd100" .. p .. "|r") end end
  if table.getn(r.problems) > 10 then say(string.format("... and %d more: /bowepgp errors shows them all.", table.getn(r.problems) - 10)) end
  if table.getn(r.errors) + table.getn(r.problems) > 0 then
    say("/bowepgp errors shows everything as text to copy.")
  else
    say("|cff7bd88fNothing found.|r")
  end
  return r
end

-- the last self-check as text (for the Errors window)
function D:SelfCheckText()
  local r = self.last
  if not r then return nil end
  local out = { string.format("Self-check %s: %d windows, %d errors, %d layout problems.", date("%Y-%m-%d %H:%M", r.t),
    r.checked, table.getn(r.errors), table.getn(r.problems)) }
  for _, e in ipairs(r.errors) do table.insert(out, "  error: " .. e) end
  for _, p in ipairs(r.problems) do table.insert(out, "  " .. p) end
  return (string.gsub(table.concat(out, "\n"), "|", "||"))
end

-- GLOBALS: sepgp, sepgp_diag, sepgp_errors, sepgp_ui, SepgpBidPopup
