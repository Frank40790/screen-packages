-- LED Lab: play with the indicator light. Choose a mode, colours, brightness and speed on the
-- phone, or on the screen:
--   Tap the outer ring      choose that colour, from the wheel round the edge
--   Drag round the ring     slide through the colours
--   Drag up or down inside  slide the setting named at the top, all the way in one go
--   Tap the light           on or off
--   Tap  -  or  +           less or more of the setting named at the top
--   Swipe up or down        the same: more or less of that setting
--   Tap the name at the top the next setting: brightness, speed, saturation, second colour
--   Tap the mode name       the next mode
--   Swipe left or right     the next mode, or the one before
--   Hold, or shake          surprise me: a mode and colours at random
-- The top 48 pixels belong to the hub's back arrow, so nothing there is for tapping.
-- A sleep timer on the phone fades the light out. It goes back to what the hub shows when it closes.

local MODES = { "Solid", "Breathe", "Fade", "Rainbow", "Blink", "Candle", "Heartbeat", "Party", "Police", "Storm", "Firefly" }
local ABOUT = {
  Solid = "One steady colour",
  Breathe = "Slow and calm",
  Fade = "Between two colours",
  Rainbow = "Every colour",
  Blink = "On and off",
  Candle = "A flickering flame",
  Heartbeat = "Lub-dub, lub-dub",
  Party = "New colour each beat",
  Police = "Red and blue",
  Storm = "Lightning in the dark",
  Firefly = "Glows here and there",
}
local SPEEDLESS = { Solid = true, Candle = true, Storm = true, Firefly = true }  -- these keep their own pace
local SLEEP = { "Off", "5 min", "15 min", "30 min", "60 min" }

-- What is kept for next time, with defaults, and checked in case an older version saved it.
local function setting(name, default, low, high)
  local v = saved[name]
  if type(default) == "number" then
    if type(v) ~= "number" then v = default end
    v = math.max(low, math.min(high, v))
  elseif type(v) ~= type(default) then
    v = default
  end
  saved[name] = v
end
setting("mode", "Breathe")
setting("hue", 200, 0, 360)
setting("hue2", 320, 0, 360)
setting("saturation", 100, 0, 100)
setting("brightness", 60, 0, 100)
setting("speed", 5, 1, 10)
setting("on", true)
if not ABOUT[saved.mode] then saved.mode = "Breathe" end

local last = system.millis()
local seconds = 0         -- since it opened
local r, g, b = 0, 0, 0   -- the colour at full brightness, for the screen
local hueNow = saved.hue  -- the colour being shown, round the wheel
local sent = { 0, 0, 0 }  -- what the light was given
local level = 0           -- how bright that is, 0 to 1, for the screen

local flame = 0.8         -- Candle
local beat, partyHue = -1, saved.hue  -- Party
local boltFor = 0                     -- Storm: how long the lightning lasts
local glowAt, glowFor = 0, 0          -- Firefly: when the glow began, and how long it lasts

local sleepAt, sleepChoice = nil, "Off"  -- when the sleep timer turns the light off, in seconds
local note, noteFor = nil, 0             -- a word on the screen for a moment
local picked = 0                         -- seconds the colour marker stays big after a tap

local ax, ay, az, shakeWait = nil, nil, nil, 0

-- What - and + change on the screen, in turn.
local ADJUST = {
  { id = "brightness", name = "BRIGHTNESS", words = "Brightness", step = 10, low = 0, high = 100, unit = "%" },
  { id = "speed", name = "SPEED", words = "Speed", step = 1, low = 1, high = 10, unit = "" },
  { id = "saturation", name = "SATURATION", words = "Saturation", step = 10, low = 0, high = 100, unit = "%" },
  { id = "hue2", name = "2ND COLOUR", words = "Second colour", step = 15, low = 0, high = 360, wrap = true },
}
local adjust = 1
local pressed = { minus = 0, plus = 0, top = 0, mode = 0 }  -- seconds each control stays lit

-- Hue 0 to 360, saturation and value 0 to 1, to 0 to 255 each.
local function hsv(h, s, v)
  h = (h % 360) / 60
  local i = math.floor(h) % 6
  local f = h - math.floor(h)
  local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
  local rgb = ({ { v, t, p }, { q, v, p }, { p, v, t }, { p, q, v }, { t, p, v }, { v, p, q } })[i + 1]
  return rgb[1] * 255, rgb[2] * 255, rgb[3] * 255
end

-- Eyes see brightness on a curve, so a slider at half looks like half.
local function perceived(x) return x ^ 2.2 end

-- A bump from 0 up to 1 and back, centred on c, w wide on each side.
local function bump(t, c, w) return math.max(0, 1 - math.abs(t - c) / w) ^ 2 end

local function say(text)
  note, noteFor = text, 1.6
end

local function setMode(name)
  saved.mode = name
  note, noteFor = nil, 0
end

local function surprise()
  local name
  repeat name = MODES[math.random(#MODES)] until name ~= saved.mode
  saved.mode = name
  saved.hue = math.random(0, 359)
  saved.hue2 = (saved.hue + math.random(90, 270)) % 360
  saved.saturation = 100
  saved.on = true
  say("Surprise!")
end

local function setSleep(choice)
  local minutes = tonumber(choice:match("%d+"))
  sleepChoice = minutes and choice or "Off"
  sleepAt = minutes and seconds + minutes * 60 or nil
end

-- The light for one frame: the hue, saturation and how bright, 0 to 1, for this mode.
local function pattern(dt)
  local rate = 0.1 + saved.speed * 0.12          -- cycles a second, from slow to quick
  local phase = seconds * rate
  local t = phase % 1
  local hue, sat, wave = saved.hue, saved.saturation / 100, 1
  local mode = saved.mode

  if mode == "Breathe" then
    wave = 0.5 - 0.5 * math.cos(phase * 2 * math.pi)
  elseif mode == "Fade" then
    local k = 0.5 - 0.5 * math.cos(phase * 2 * math.pi)
    local d = ((saved.hue2 - saved.hue + 540) % 360) - 180   -- the short way round the colour wheel
    hue = saved.hue + d * k
  elseif mode == "Rainbow" then
    hue = saved.hue + phase * 120
  elseif mode == "Blink" then
    wave = t < 0.5 and 1 or 0
  elseif mode == "Candle" then
    flame = flame + (0.55 + math.random() * 0.45 - flame) * 0.35
    wave = flame
    hue = saved.hue % 360 < 60 and saved.hue or 28   -- warm, unless a warm hue was chosen
  elseif mode == "Heartbeat" then
    local h = (seconds * rate * 0.8) % 1
    wave = math.max(0.06, bump(h, 0.08, 0.08), 0.65 * bump(h, 0.26, 0.08))
  elseif mode == "Party" then
    local now = math.floor(phase * 2)
    if now ~= beat then
      beat = now
      partyHue = (partyHue + math.random(70, 290)) % 360
    end
    hue = partyHue
    wave = 1 - 0.75 * ((phase * 2) % 1)
  elseif mode == "Police" then
    local u = (t * 2) % 1
    hue = t < 0.5 and 0 or 230
    sat = 1
    wave = (u < 0.18 or (u > 0.3 and u < 0.48)) and 1 or 0
  elseif mode == "Storm" then
    hue, sat = 225, 0.85
    if boltFor <= 0 and math.random() < dt * 0.35 then
      boltFor = 0.12 + math.random() * 0.25
    end
    boltFor = boltFor - dt
    if boltFor > 0 then
      local flicker = math.random() < 0.3 and 0.35 or 1   -- lightning stutters
      sat, wave = 0.08, flicker
    else
      wave = 0.1 + 0.04 * math.sin(seconds * 0.7)
    end
  elseif mode == "Firefly" then
    local into = seconds - glowAt
    if into > glowFor + 0.4 and math.random() < dt * 0.8 then
      glowAt, glowFor = seconds, 0.8 + math.random() * 1.2
      into = 0
    end
    wave = into < glowFor and math.sin(math.pi * into / glowFor) or 0
  end
  return hue, sat, wave
end

function update()
  local now = system.millis()
  local dt = math.max(0, math.min(0.1, (now - last) / 1000))
  last = now
  seconds = seconds + dt
  noteFor = math.max(0, noteFor - dt)
  picked = math.max(0, picked - dt)
  for k, v in pairs(pressed) do pressed[k] = math.max(0, v - dt) end

  -- Shake for a surprise.
  if motion then
    local x, y, z = motion.acceleration()
    shakeWait = math.max(0, shakeWait - dt)
    if x then
      if ax and shakeWait <= 0 and math.abs(x - ax) + math.abs(y - ay) + math.abs(z - az) > 1.6 then
        surprise()
        shakeWait = 1.2
      end
      ax, ay, az = x, y, z
    end
  end

  -- The sleep timer: dims through its last minute, then turns the light off.
  local dim = 1
  if sleepAt then
    local left = sleepAt - seconds
    if left <= 0 then
      saved.on = false
      sleepAt, sleepChoice = nil, "Off"
      say("Good night")
    else
      dim = math.min(1, left / 60)
    end
  end

  local hue, sat, wave = pattern(dt)
  hueNow = hue % 360
  level = saved.on and wave * dim * saved.brightness / 100 or 0
  sent[1], sent[2], sent[3] = hsv(hue, sat, perceived(level))
  led.set(sent[1], sent[2], sent[3])
  r, g, b = hsv(hue, sat, 1)  -- the colour itself, for the screen
end

-- ---------- The controls on the screen ----------

local function usable(a)
  if a.id == "speed" then return not SPEEDLESS[saved.mode] end
  if a.id == "hue2" then return saved.mode == "Fade" end
  return true
end

local function adjusting()
  if not usable(ADJUST[adjust]) then adjust = 1 end
  return ADJUST[adjust]
end

local function valueText(a)
  if a.id == "hue2" then return math.floor(saved.hue2) .. "" end
  return math.floor(saved[a.id] + 0.5) .. a.unit
end

local function nextSetting()
  repeat adjust = adjust % #ADJUST + 1 until usable(ADJUST[adjust])
  local a = ADJUST[adjust]
  say(a.words .. "  " .. valueText(a))
end

local function nudge(sign)
  local a = adjusting()
  local v = saved[a.id] + sign * a.step
  if a.wrap then
    v = v % 360
  else
    v = math.max(a.low, math.min(a.high, v))
  end
  saved[a.id] = v
  if a.id == "brightness" and v > 0 then saved.on = true end
  say(a.words .. "  " .. valueText(a))
end

local function stepMode(way)
  for i, name in ipairs(MODES) do
    if name == saved.mode then
      setMode(MODES[(i - 1 + way) % #MODES + 1])
      return
    end
  end
end

function tap(x, y)
  local dx, dy = x - 120, y - 120
  if dx * dx + dy * dy > 84 * 84 then  -- the colour wheel round the edge
    saved.hue = math.floor((math.deg(math.atan(dx, -dy)) + 360) % 360)
    saved.on = true
    picked = 1
  elseif y < 76 then                    -- the name of the setting (taps above 48 never arrive)
    pressed.top = 0.25
    nextSetting()
  elseif y < 140 and math.abs(dx) > 44 then
    local sign = dx < 0 and -1 or 1
    pressed[sign < 0 and "minus" or "plus"] = 0.25
    nudge(sign)
  elseif y < 140 then                   -- the light itself
    saved.on = not saved.on
    if saved.on and saved.brightness == 0 then saved.brightness = 50 end
    say(saved.on and "On" or "Off")
  else                                  -- the mode name
    pressed.mode = 0.25
    stepMode(1)
  end
end

-- Dragging: round the ring for the colour, or up and down inside it for the setting.
local dragging            -- "hue", "value", or "none" for a sideways drag, left to swipe()
local dragFrom            -- the setting's value when the drag began
local ignoreSwipe = 0     -- a drag that did something is not a swipe as well

function drag(x, y, startX, startY)
  if not dragging then
    local sx, sy = startX - 120, startY - 120
    if sx * sx + sy * sy > 84 * 84 then
      dragging = "hue"
    elseif math.abs(y - startY) > math.abs(x - startX) then
      dragging, dragFrom = "value", saved[adjusting().id]
    else
      dragging = "none"
    end
  end
  if dragging == "hue" then
    local dx, dy = x - 120, y - 120
    saved.hue = math.floor((math.deg(math.atan(dx, -dy)) + 360) % 360)
    saved.on = true
    picked = 1
  elseif dragging == "value" then
    local a = adjusting()
    local v = dragFrom + (startY - y) / 120 * (a.high - a.low)  -- 120 pixels up is the whole way
    if a.wrap then
      v = math.floor(v) % 360
    else
      v = math.floor(math.max(a.low, math.min(a.high, v)) + 0.5)
    end
    saved[a.id] = v
    if a.id == "brightness" and v > 0 then saved.on = true end
    pressed.top = 0.25
    say(a.words .. "  " .. valueText(a))
  end
end

function drop(x, y)
  if dragging and dragging ~= "none" then ignoreSwipe = system.millis() + 300 end
  dragging = nil
end

function swipe(direction)
  if (dragging and dragging ~= "none") or system.millis() < ignoreSwipe then return end
  if direction == "left" then
    pressed.mode = 0.25
    stepMode(1)
  elseif direction == "right" then
    pressed.mode = 0.25
    stepMode(-1)
  elseif direction == "up" then
    pressed.plus = 0.25
    nudge(1)
  elseif direction == "down" then
    pressed.minus = 0.25
    nudge(-1)
  end
end

function hold(x, y)
  surprise()
end

-- ---------- Drawing ----------

local function point(radius, angle)  -- degrees clockwise from the top
  local a = math.rad(angle)
  return 120 + radius * math.sin(a), 120 - radius * math.cos(a)
end

local WHEEL = {}  -- the colour wheel, worked out once for each saturation
local wheelFor

local function drawWheel()
  local sat = saved.saturation
  if wheelFor ~= sat then
    wheelFor = sat
    for i = 0, 35 do
      local cr, cg, cb = hsv(i * 10 + 5, math.max(0.25, sat / 100), 1)
      WHEEL[i] = ui.mix(ui.BLACK, ui.rgb(cr, cg, cb), 0.55)
    end
  end
  for i = 0, 35 do ui.arc(120, 120, 119, 6, i * 10, i * 10 + 10.5, WHEEL[i]) end
  -- the colour now, as a bead on the wheel
  local x, y = point(114, hueNow)
  local size = picked > 0 and 6 + 3 * picked or 6
  ui.circle(x, y, size, ui.WHITE)
  ui.circle(x, y, size - 2.5, ui.rgb(r, g, b))
end

-- The setting that - and + change: its name, and an arc over the top filled as far as it goes.
local function drawSetting(shown)
  local a = adjusting()
  local p = (saved[a.id] - a.low) / (a.high - a.low)
  local color = shown
  if a.id == "hue2" then
    local cr, cg, cb = hsv(saved.hue2, saved.saturation / 100, 1)
    color = ui.rgb(cr, cg, cb)
    local x, y = point(114, saved.hue2)  -- and its own bead on the wheel
    ui.circle(x, y, 5, ui.GREY)
    ui.circle(x, y, 3, color)
  end
  ui.arc(120, 120, 106, 3, -50, 50, ui.DARK)
  if p > 0 then ui.arc(120, 120, 106, 3, -50, -50 + 100 * p, saved.on and color or ui.DIM) end
  local x, y = point(104.5, -50 + 100 * p)
  ui.circle(x, y, 3, saved.on and ui.WHITE or ui.DIM)
  ui.label(60, a.name .. "  " .. valueText(a), pressed.top > 0 and ui.WHITE or ui.GREY)
end

-- A round - or + button.
local function drawButton(x, y, plus, lit)
  ui.circle(x, y, lit and 17 or 15, lit and ui.DIM or ui.DARK)
  ui.stroke(x - 6, y, x + 6, y, 2.5, ui.WHITE)
  if plus then ui.stroke(x, y - 6, x, y + 6, 2.5, ui.WHITE) end
end

-- The light itself: an orb as bright as the light is.
local function drawOrb(shown)
  local cx, cy = 120, 104
  local glow = 0.12 + 0.88 * level
  ui.circle(cx, cy, 32, ui.mix(ui.BLACK, shown, 0.15 + 0.85 * level))
  ui.circle(cx - 10, cy - 11, 7, ui.mix(ui.mix(ui.BLACK, shown, 0.15 + 0.85 * level), ui.WHITE, 0.35 * glow))
  if not saved.on then ui.write(cx, cy, "OFF", 1, ui.GREY) end
end

-- Which mode: a dot for each, along a curve at the bottom.
local function drawModes(shown)
  local gap = 6
  for i, name in ipairs(MODES) do
    local x, y = point(103, 180 + ((#MODES + 1) / 2 - i) * gap)
    if name == saved.mode then
      ui.circle(x, y, 3.5, saved.on and shown or ui.WHITE)
    else
      ui.circle(x, y, 2, ui.DIM)
    end
  end
end

function draw()
  ui.rect(0, 0, 240, 240, ui.BLACK)
  local shown = ui.rgb(r, g, b)
  drawWheel()
  drawSetting(shown)
  drawOrb(shown)
  drawButton(52, 104, false, pressed.minus > 0)
  drawButton(188, 104, true, pressed.plus > 0)
  if sleepAt then
    ui.label(143, "SLEEP " .. math.ceil((sleepAt - seconds) / 60) .. " MIN", ui.DIM)
  end
  ui.heading(164, saved.mode, pressed.mode > 0 and saved.on and shown or ui.WHITE)
  local words = noteFor > 0 and note or (saved.on and ABOUT[saved.mode] or "Light off")
  local color = noteFor > 0 and ui.LIGHT or ui.GREY
  if ui.measure(words) > ui.width(188) - 30 then
    ui.write(120, 188, words, 1, color)  -- smaller, rather than run off the edge
  else
    ui.text(188, words, color)
  end
  drawModes(shown)
end

-- ---------- The phone page ----------

function web()
  local rows = {
    { "Light", id = "on", switch = saved.on },
    { "Mode", id = "mode", choice = saved.mode, options = MODES },
    { "Surprise me", id = "surprise", button = true },
    { "Colour", id = "hue", slider = saved.hue, min = 0, max = 360, step = 1 },
  }
  if saved.mode == "Fade" then
    rows[#rows + 1] = { "Second colour", id = "hue2", slider = saved.hue2, min = 0, max = 360, step = 1 }
  end
  rows[#rows + 1] = { "Saturation", id = "saturation", slider = saved.saturation, min = 0, max = 100 }
  rows[#rows + 1] = { "Brightness", id = "brightness", slider = saved.brightness, min = 0, max = 100 }
  if not SPEEDLESS[saved.mode] then
    rows[#rows + 1] = { "Speed", id = "speed", slider = saved.speed, min = 1, max = 10 }
  end
  rows[#rows + 1] = { "Sleep timer", id = "sleep", choice = sleepChoice, options = SLEEP }
  rows[#rows + 1] = { "Now", string.format("R %d  G %d  B %d", math.floor(sent[1] + 0.5), math.floor(sent[2] + 0.5), math.floor(sent[3] + 0.5)) }
  return rows
end

local LIMITS = { hue = { 0, 360 }, hue2 = { 0, 360 }, saturation = { 0, 100 }, brightness = { 0, 100 }, speed = { 1, 10 } }

function message(name, value)
  if name == "on" then
    saved.on = value == true
  elseif name == "mode" and ABOUT[value] then
    setMode(value)
  elseif name == "surprise" then
    surprise()
  elseif name == "sleep" and type(value) == "string" then
    setSleep(value)
  elseif LIMITS[name] and type(value) == "number" then
    saved[name] = math.max(LIMITS[name][1], math.min(LIMITS[name][2], value))
  end
end
