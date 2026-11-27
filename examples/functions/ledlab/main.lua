-- LED Lab: play with the indicator light. Choose a mode, colours, brightness and speed on the
-- phone; tap the screen for the next mode. The light goes back to what the hub shows when it closes.

local MODES = { "Solid", "Breathe", "Fade", "Rainbow", "Blink", "Candle" }
local ABOUT = {
  Solid = "One steady colour",
  Breathe = "Slowly brighter and dimmer",
  Fade = "From one colour to the other",
  Rainbow = "Through every colour",
  Blink = "On and off",
  Candle = "A flickering flame",
}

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

local start = system.millis()
local r, g, b = 0, 0, 0   -- the colour at full brightness, for the screen
local sent = { 0, 0, 0 }  -- what the light was given
local level = 0           -- how bright that is, 0 to 1, for the screen
local flame = 0.8

-- Hue 0 to 360, saturation and value 0 to 1, to 0 to 255 each.
local function hsv(h, s, v)
  h = (h % 360) / 60
  local i = math.floor(h)
  local f = h - i
  local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
  local rgb = ({ { v, t, p }, { q, v, p }, { p, v, t }, { p, q, v }, { t, p, v }, { v, p, q } })[i + 1]
  return rgb[1] * 255, rgb[2] * 255, rgb[3] * 255
end

-- Eyes see brightness on a curve, so a slider at half looks like half.
local function perceived(x) return x ^ 2.2 end

function update()
  local seconds = (system.millis() - start) / 1000
  local rate = 0.1 + saved.speed * 0.12          -- cycles a second, from slow to quick
  local phase = seconds * rate
  local hue, wave = saved.hue, 1

  if saved.mode == "Breathe" then
    wave = 0.5 - 0.5 * math.cos(phase * 2 * math.pi)
  elseif saved.mode == "Fade" then
    local t = 0.5 - 0.5 * math.cos(phase * 2 * math.pi)
    local d = ((saved.hue2 - saved.hue + 540) % 360) - 180   -- the short way round the colour wheel
    hue = saved.hue + d * t
  elseif saved.mode == "Rainbow" then
    hue = saved.hue + phase * 120
  elseif saved.mode == "Blink" then
    wave = (phase % 1) < 0.5 and 1 or 0
  elseif saved.mode == "Candle" then
    flame = flame + (0.55 + math.random() * 0.45 - flame) * 0.35
    wave = flame
    hue = saved.hue % 360 < 60 and saved.hue or 28   -- warm, unless a warm hue was chosen
  end

  level = saved.on and wave * saved.brightness / 100 or 0
  sent[1], sent[2], sent[3] = hsv(hue, saved.saturation / 100, perceived(level))
  led.set(sent[1], sent[2], sent[3])
  r, g, b = hsv(hue, saved.saturation / 100, 1)  -- the colour itself, for the screen
end

function tap(x, y)
  for i, name in ipairs(MODES) do
    if name == saved.mode then
      saved.mode = MODES[i % #MODES + 1]
      return
    end
  end
end

function draw()
  local shown = ui.rgb(r, g, b)
  -- The colour, as bright as the light is, but never too dark to see.
  ui.circle(120, 104, 48, ui.mix(ui.BLACK, shown, 0.15 + 0.85 * level))
  ui.ring(120, 104, 62, 3, ui.DARK)
  ui.arc(120, 104, 62, 3, 0, 360 * saved.brightness / 100, saved.on and shown or ui.DIM)
  ui.heading(184, saved.mode, ui.WHITE)
  ui.text(208, saved.on and ABOUT[saved.mode] or "Light off", ui.GREY)
  for i = 1, #MODES do
    ui.circle(120 + (i - (#MODES + 1) / 2) * 10, 228, 2, MODES[i] == saved.mode and ui.WHITE or ui.DIM)
  end
end

-- The phone page.
function web()
  local rows = {
    { "Light", id = "on", switch = saved.on },
    { "Mode", id = "mode", choice = saved.mode, options = MODES },
    { "Colour", id = "hue", slider = saved.hue, min = 0, max = 360, step = 1 },
  }
  if saved.mode == "Fade" then
    rows[#rows + 1] = { "Second colour", id = "hue2", slider = saved.hue2, min = 0, max = 360, step = 1 }
  end
  rows[#rows + 1] = { "Saturation", id = "saturation", slider = saved.saturation, min = 0, max = 100 }
  rows[#rows + 1] = { "Brightness", id = "brightness", slider = saved.brightness, min = 0, max = 100 }
  if saved.mode ~= "Solid" and saved.mode ~= "Candle" then  -- the candle flickers at its own pace
    rows[#rows + 1] = { "Speed", id = "speed", slider = saved.speed, min = 1, max = 10 }
  end
  rows[#rows + 1] = { "Now", string.format("R %d  G %d  B %d", math.floor(sent[1] + 0.5), math.floor(sent[2] + 0.5), math.floor(sent[3] + 0.5)) }
  return rows
end

local LIMITS = { hue = { 0, 360 }, hue2 = { 0, 360 }, saturation = { 0, 100 }, brightness = { 0, 100 }, speed = { 1, 10 } }

function message(name, value)
  if name == "on" then
    saved.on = value == true
  elseif name == "mode" and ABOUT[value] then
    saved.mode = value
  elseif LIMITS[name] and type(value) == "number" then
    saved[name] = math.max(LIMITS[name][1], math.min(LIMITS[name][2], value))
  end
end
