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
-- Off: /bowepgp animations off (per character), and on their own while the
-- frame rate is below A.LOW_FPS. Everything then jumps to its end state.
-- Loaded before ui.lua. WoW 1.12 / Lua 5.0 compatible.

local A = { tweens = {}, loops = {} }
sepgp_anim = A

A.LOW_FPS = 15
A.OPEN = 0.16   -- seconds
A.CLOSE = 0.12
A.SLIDE = 8     -- pixels

function A:Enabled()
  if sepgp_anim_off then return false end
  if GetFramerate and (GetFramerate() or 60) < self.LOW_FPS then return false end
  return true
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
    apply(obj, to, 1)
    if done then done(obj) end
    wake()
    return
  end
  per = self.tweens[obj] or {}
  self.tweens[obj] = per
  per[key] = { from = from, to = to, dur = dur, t = 0, apply = apply, done = done, ease = easing or self.ease.out }
  apply(obj, from, 0)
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

function A:Step(dt)
  if not self:Enabled() then self:Finish() return end
  local finished = {}
  for obj, per in pairs(self.tweens) do
    for key, tw in pairs(per) do
      tw.t = tw.t + dt
      local p = tw.t / tw.dur
      if p >= 1 then p = 1 end
      tw.apply(obj, lerp(tw.from, tw.to, tw.ease(p)), p)
      if p >= 1 then
        per[key] = nil
        table.insert(finished, { obj, tw })
      end
    end
    if next(per) == nil then self.tweens[obj] = nil end
  end
  for obj, per in pairs(self.loops) do
    for _, lp in pairs(per) do
      lp.t = lp.t + dt
      lp.fn(obj, lp.t)
    end
  end
  -- `done` may start new tweens: only after the loop over the table
  for _, f in ipairs(finished) do
    if f[2].done then f[2].done(f[1]) end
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

-- show `frame` with a short fade, sliding up `dy` pixels (default A.SLIDE)
function A:Open(frame, dy)
  if not frame then return end
  local closing = frame.animClosing
  frame.animClosing = nil
  -- a new frame is shown from the start: its first Open still fades in
  if frame:IsShown() and not closing and frame.animSeen then return end
  frame.animSeen = true
  local from = closing and (frame:GetAlpha() or 0) or 0
  frame:SetAlpha(from)
  frame:Show()
  self:Tween(frame, "alpha", from, 1, self.OPEN, alpha)
  dy = dy or self.SLIDE
  local a = (not closing) and dy ~= 0 and anchor(frame)
  if a then
    frame.animHome = a
    self:Tween(frame, "slide", a[5] - dy, a[5], self.OPEN, function(f, y)
      f:ClearAllPoints()
      f:SetPoint(a[1], a[2], a[3], a[4], y)
    end)
  end
end

-- hide `frame` after a short fade; done() once hidden
function A:Close(frame, done)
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
  self:Tween(frame, "alpha", frame:GetAlpha() or 1, 0, self.CLOSE, alpha, function(f)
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
  sepgp:defaultPrint(sepgp_anim_off and "Animations are off." or
    ("Animations are on" .. ((GetFramerate and (GetFramerate() or 60) < self.LOW_FPS) and
      " (paused while your frame rate is under " .. self.LOW_FPS .. ")." or ".")))
end

-- GLOBALS: sepgp, sepgp_anim, sepgp_anim_off
