-- anim.lua
-- Small animations for the window, the dialogs and the bid window.
-- WoW 1.12 has no animation API, so this is one OnUpdate driver that moves
-- numbers (alpha, positions, colours) from one value to another. The driver
-- frame is hidden (no OnUpdate at all) while nothing is moving.
--
--   A:Tween(obj, key, from, to, seconds, apply, done, ease)
--       apply(obj, value, progress) every frame; value is a number or a
--       table of numbers (a colour). A new tween with the same obj and key
--       replaces the old one (its `done` is not called).
--   A:Loop(obj, key, fn)  fn(obj, t) every frame until A:Stop(obj, key);
--       fn(obj, nil) once when animations are off (show the still state).
--   A:Open(frame), A:Close(frame, done)   fade (and slide) in and out.
--
-- Off: the Settings tab (each kind on its own, speed) or /bowepgp animations
-- off (per character), and on their own while the frame rate is low.
-- Everything then jumps to its end state.
-- Loaded before ui.lua. WoW 1.12 / Lua 5.0 compatible.

local A = { tweens = {}, loops = {} }
sepgp_anim = A

A.LOW_FPS = 15
A.OPEN = 0.16   -- seconds
A.CLOSE = 0.12
A.SLIDE = 8     -- pixels

-- the options (Settings tab), per character in sepgp_anim_prefs; a missing
-- one is its default. sepgp_anim_off is the main switch.
A.DEFAULTS = {
  speed = 1,            -- durations x this: 1.6 slow, 1 normal, 0.6 fast
  lowfps = true, fps = 15,
  windows = true,       -- windows and dialogs fade in and out
  slide = true,         -- ... and slide as they open
  tabs = true,          -- the tab underline slides, pages fade in
  scroll = true,        -- lists and text boxes glide
  hover = true,         -- buttons and rows ease their highlight
  press = true,         -- buttons sink when pressed
  shine = true,         -- timer bars pulse and shine
  changes = true,       -- Standings: changed rows glow and count up
  bidflash = true,      -- bid / roll window slides in, item colour flash
  urgent = true,        -- bid window pulses red in the last 5 seconds
  toasts = true, toastSeconds = 4,
  banner = true, bannerSeconds = 6, sound = true, winSound = "legendary",
  bannerStyle = "classic", bannerConfetti = false, bannerExtra = "confetti", bannerAmount = "normal", bannerExtraItem = false, nightSummary = true,   -- the "You won" banner's look
  glow = true,          -- minimap icon glows when something needs you
  -- Settings > Windows (not animations, but this character's look too)
  uiScale = 1,          -- BoW-EPGP's own windows
  bidScale = 1,         -- the raiders' popups: bid window and roll popup
  bidStyle = "normal",  -- bid window: normal, compact or slim (one bar)
  -- docked: off, pfUI's right or left chat panel, or a spot of your own;
  -- its size there (a share of the dock's width), at the bottom or the top
  -- and its style there: compact (default), slim, or "same" as outside
  bidDock = "off", bidDockLock = true, bidDockSize = 1, bidDockAlign = "bottom", bidDockStyle = "compact",
  lootWindow = true,        -- BoW-EPGP's loot window while you are the master looter
  lootWindowRaider = true,  -- and while someone else is
  bgColor = "dark", borderColor = "grey",   -- Settings > Colours
  winAlpha = 0.95, popAlpha = 0.95,         -- windows / bid window and roll popup
  bidSound = "off",     -- a sound when the bid window pops up
  urgentSound = "off",  -- a sound in the last 5 seconds, if you haven't bid
  accent = "gold",      -- buttons, tabs and headings
  theme = "modern",     -- the look: modern (the addon's) or blizzard (the game's frames and buttons)
  textSize = 1,         -- the windows' text, x this
  listRowH = 18,        -- list rows: 16 compact, 18 normal, 22 comfortable
  listStripes = false,  -- every other list row a little lighter
  bidLock = false,      -- the bid window and roll popup can't be dragged
  bidMinimized = false, -- the bid window opens as the Slim bar (+ expands it)
  bidAutoHide = "never",-- never, "bid" (after you bid), "closed" (after bidding)
  confirmPass = false,  -- PASS asks "Sure?" first
  infoPrio = true, infoHistory = true, infoWorn = true, infoPR = true, infoStand = true, infoWish = true,
  -- Settings > Loot (master looter)
  rollAttach = true,    -- the roll window sits under the loot window, as one
  mlRollHere = true,    -- your own roll buttons in the roll window (no popup)
  lootRoles = true,     -- the loot window's footer: who D/E and Bank are
  -- Settings > Calendar
  calReserved = true,   -- a sheet's card lists what is reserved, by whom
  calIcons = true,      -- item and spec icons in the soft-reserve lists
  calLookup = true,     -- asks the server for items the game hasn't seen
  srRelay = true,       -- take "!sr" whispers for the guild's sheets (passed to the opener)
  chronBanner = true,    -- a banner when a new Chronicle raid has you in a boss's top 3
  srHideWhispers = true, -- "!sr" whispers I answer, and my answers, out of my chat
  srRemind = true,      -- "You haven't soft-reserved yet" in a raid with an open sheet
  srLateAsk = true,     -- asked to let a late joiner pick on a locked sheet
  srAutoLock = true,    -- the sheet in use locks when the first boss is pulled
  calWhisper = true,    -- "!sr item" whispered to a sheet's opener reserves it for the player
  -- Settings > Raid tools (officers)
  versionNudge = true,  -- the raid leader whispers raiders with an older BoW-EPGP to update
  awardMode = "give", -- giving out loot: "give" (Give to..., a menu) or "award" (one click: Award to the winner)
  inviteWhisper = true, -- Invite sign-ups: whisper Late / Maybe when there's room
  inviteOffline = true, -- ... and invite offline sign-ups when they log in
}

function A:Prefs()
  if type(sepgp_anim_prefs) ~= "table" then sepgp_anim_prefs = {} end
  return sepgp_anim_prefs
end
function A:Pref(k)
  -- (the Blizzard look has no docking: pfUI's chat panels go with its skin)
  if k == "bidDock" and sepgp_ui and sepgp_ui.Blizz and sepgp_ui.Blizz() then return "off" end
  local v = self:Prefs()[k]
  -- (until 6.1.0 one setting did for both: whoever had it off keeps it off)
  if v == nil and k == "lootWindowRaider" then v = self:Prefs().lootWindow end
  if v == nil then return self.DEFAULTS[k] end
  return v
end
function A:SetPref(k, v)
  if k == "lootWindow" and self:Prefs().lootWindowRaider == nil then
    self:Prefs().lootWindowRaider = self:Pref("lootWindowRaider")
  end
  self:Prefs()[k] = v
  if v == false then self:Finish() end
end
function A:Reset()
  sepgp_anim_prefs = {}
  sepgp_anim_off = nil
end

function A:Enabled()
  if sepgp_anim_off then return false end
  -- (the Blizzard look: no modern motion, as the game's own windows)
  -- (but the "You won" banner plays as it does in the other look, while
  -- it is up: F:Play sets bannerFree)
  if sepgp_ui and sepgp_ui.Blizz and sepgp_ui.Blizz() and not self.bannerFree then return false end
  if self:Pref("lowfps") and GetFramerate and (GetFramerate() or 60) < (self:Pref("fps") or self.LOW_FPS) then return false end
  return true
end

-- one kind of animation on?
function A:On(feature)
  return self:Enabled() and (not feature or self:Pref(feature) ~= false)
end

-- its duration at the chosen speed; 0 (jump to the end) when it is off
function A:Dur(feature, seconds)
  if not self:On(feature) then return 0 end
  return seconds * (self:Pref("speed") or 1)
end

A.ease = {
  linear = function(t) return t end,
  out = function(t) t = 1 - t return 1 - t * t * t end,
  inout = function(t)
    if t < 0.5 then return 4 * t * t * t end
    local u = 2 - 2 * t
    return 1 - u * u * u / 2
  end,
}

local function lerp(a, b, p)
  if type(a) == "table" then
    local out = {}
    for i = 1, table.getn(a) do out[i] = a[i] + ((b[i] or a[i]) - a[i]) * p end
    return out
  end
  return a + (b - a) * p
end
A.lerp = lerp

-- one failing animation must not stop the others: it ends, its error is
-- kept (/bowepgp errors), the rest carry on
function A.failed(err)
  if sepgp_diag and sepgp_diag.Record then pcall(sepgp_diag.Record, sepgp_diag, "BoW-EPGP animation: " .. tostring(err)) end
end

local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function() A:Step(arg1 or 0.03) end)
A.driver = driver

local function wake()
  if next(A.tweens) or next(A.loops) then driver:Show() else driver:Hide() end
end

function A:Tween(obj, key, from, to, dur, apply, done, easing)
  local per = self.tweens[obj]
  if per then per[key] = nil if next(per) == nil then self.tweens[obj] = nil end end
  if not self:Enabled() or not dur or dur <= 0 then
    local okRun, err = pcall(apply, obj, to, 1)
    if not okRun then A.failed(err) elseif done then done(obj) end
    wake()
    return
  end
  local okRun, err = pcall(apply, obj, from, 0)
  if not okRun then A.failed(err) wake() return end
  per = self.tweens[obj] or {}
  self.tweens[obj] = per
  per[key] = { from = from, to = to, dur = dur, t = 0, apply = apply, done = done, ease = easing or self.ease.out }
  wake()
end

function A:Loop(obj, key, fn)
  if not self:Enabled() then
    self:Stop(obj, key)
    fn(obj, nil)
    return
  end
  local per = self.loops[obj] or {}
  self.loops[obj] = per
  if not per[key] then per[key] = { fn = fn, t = 0 } else per[key].fn = fn end
  wake()
end

function A:Stop(obj, key)
  local per = self.loops[obj]
  if per then per[key] = nil if next(per) == nil then self.loops[obj] = nil end end
  per = self.tweens[obj]
  if per then per[key] = nil if next(per) == nil then self.tweens[obj] = nil end end
  wake()
end

function A:Busy(obj, key)
  if self.tweens[obj] and self.tweens[obj][key] then return true end
  if self.loops[obj] and self.loops[obj][key] then return true end
  return false
end

-- finish every tween now (animations switched off)
function A:Finish()
  local finished = {}
  for obj, per in pairs(self.tweens) do
    for key, tw in pairs(per) do table.insert(finished, { obj, tw }) end
  end
  self.tweens = {}
  for _, f in ipairs(finished) do
    f[2].apply(f[1], f[2].to, 1)
    if f[2].done then f[2].done(f[1]) end
  end
  for obj, per in pairs(self.loops) do
    for _, lp in pairs(per) do lp.fn(obj, nil) end
  end
  self.loops = {}
  wake()
end

local failed = A.failed

function A:Step(dt)
  if not self:Enabled() then self:Finish() return end
  -- work on a copy: an animation may start or stop others while it runs
  local todo, finished = {}, {}
  for obj, per in pairs(self.tweens) do
    for key, tw in pairs(per) do table.insert(todo, { obj, key, tw }) end
  end
  for _, it in ipairs(todo) do
    local obj, key, tw = it[1], it[2], it[3]
    local per = self.tweens[obj]
    if per and per[key] == tw then
      tw.t = tw.t + dt
      local p = tw.t / tw.dur
      if p >= 1 then p = 1 end
      local okRun, err = pcall(tw.apply, obj, lerp(tw.from, tw.to, tw.ease(p)), p)
      if not okRun then failed(err) p = 1 end
      if p >= 1 then
        per[key] = nil
        if next(per) == nil then self.tweens[obj] = nil end
        if okRun then table.insert(finished, { obj, tw }) end
      end
    end
  end
  local loops = {}
  for obj, per in pairs(self.loops) do
    for key, lp in pairs(per) do table.insert(loops, { obj, key, lp }) end
  end
  for _, it in ipairs(loops) do
    local obj, key, lp = it[1], it[2], it[3]
    local per = self.loops[obj]
    if per and per[key] == lp then
      lp.t = lp.t + dt
      local okRun, err = pcall(lp.fn, obj, lp.t)
      if not okRun then
        failed(err)
        per[key] = nil
        if next(per) == nil then self.loops[obj] = nil end
      end
    end
  end
  for _, f in ipairs(finished) do
    if f[2].done then
      local okRun, err = pcall(f[2].done, f[1])
      if not okRun then failed(err) end
    end
  end
  wake()
end

---------------------------------------------------------------------------
-- Windows: fade and slide in, fade out
---------------------------------------------------------------------------
local function alpha(f, v) f:SetAlpha(v) end

-- the frame's single anchor, to slide it (nil when it has several)
local function anchor(f)
  if f.GetNumPoints and (f:GetNumPoints() or 0) ~= 1 then return nil end
  local p, rel, rp, x, y = f:GetPoint()
  if not p then return nil end
  return { p, rel, rp, x or 0, y or 0 }
end

-- show `frame` with a short fade, sliding up `dy` pixels (default A.SLIDE);
-- feature: the option it follows (default "windows")
function A:Open(frame, dy, feature)
  if not frame then return end
  local closing = frame.animClosing
  frame.animClosing = nil
  -- a new frame is shown from the start: its first Open still fades in
  if frame:IsShown() and not closing and frame.animSeen then return end
  frame.animSeen = true
  local from = closing and (frame:GetAlpha() or 0) or 0
  frame:SetAlpha(from)
  frame:Show()
  feature = feature or "windows"
  local dur = self:Dur(feature, self.OPEN)
  -- at the end: fully opaque, and the background colour set again (the
  -- game can lose a backdrop's own alpha while its frame fades)
  self:Tween(frame, "alpha", from, 1, dur, alpha, function(f)
    f:SetAlpha(1)
    local c = f.flatBg
    if c and f.SetBackdropColor then f:SetBackdropColor(c[1], c[2], c[3], c[4]) end
  end)
  dy = dy or self.SLIDE
  local slides = dur > 0 and (feature ~= "windows" or self:On("slide"))
  local a = (not closing) and slides and dy ~= 0 and anchor(frame)
  if a then
    frame.animHome = a
    self:Tween(frame, "slide", a[5] - dy, a[5], dur, function(f, y)
      f:ClearAllPoints()
      f:SetPoint(a[1], a[2], a[3], a[4], y)
    end)
  end
end

-- hide `frame` after a short fade; done() once hidden
function A:Close(frame, done, feature)
  if not frame then return end
  if not frame:IsShown() then if done then done(frame) end return end
  if frame.animClosing then return end
  -- a slide in cut short: put the window where it belongs
  local home = frame.animHome
  if home and self.tweens[frame] and self.tweens[frame].slide then
    frame:ClearAllPoints()
    frame:SetPoint(home[1], home[2], home[3], home[4], home[5])
  end
  self:Stop(frame, "slide")
  frame.animClosing = true
  self:Tween(frame, "alpha", frame:GetAlpha() or 1, 0, self:Dur(feature or "windows", self.CLOSE), alpha, function(f)
    f.animClosing = nil
    f:Hide()
    f:SetAlpha(1)
    if done then done(f) end
  end, self.ease.linear)
end

---------------------------------------------------------------------------
-- The switch
---------------------------------------------------------------------------
function A:SetOff(off)
  sepgp_anim_off = off and true or nil
  if off then self:Finish() end
end

function A:Command(v)
  v = string.lower(v or "")
  if v == "on" then self:SetOff(false)
  elseif v == "off" then self:SetOff(true)
  else self:SetOff(not sepgp_anim_off) end
  local fps = self:Pref("fps") or self.LOW_FPS
  sepgp:defaultPrint(sepgp_anim_off and "Animations are off." or
    ("Animations are on" .. ((self:Pref("lowfps") and GetFramerate and (GetFramerate() or 60) < fps) and
      " (paused while your frame rate is under " .. fps .. ")." or ".")))
  if sepgp_ui and sepgp_ui.Refresh then sepgp_ui:Refresh("prefs") end
end

-- GLOBALS: sepgp, sepgp_anim, sepgp_anim_off, sepgp_anim_prefs
