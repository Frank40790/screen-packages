-- Mainspring: an antique hand-wound watch. Shake it to wind the spring.
--   The gauge at the top is the power left in the spring.
--   As the spring runs low, the watch runs slow and falls behind; when it is empty it stops.
--   The jewel at 3 shows how far behind it is: green on time, red behind.
--   Wind it from empty and it is set to the right time again, as you would set a real one.
--   Through the window at 6 is the spring itself, tighter the more it is wound, and at 9 the
--   balance wheel, which swings wider with more power, and stops with none.
-- The indicator light: as bright as the power left, green when on time, turning red behind.

local RESERVES = { ["10 seconds"] = 10, ["1 minute"] = 60, ["10 minutes"] = 600, ["1 hour"] = 3600, ["6 hours"] = 6 * 3600, ["24 hours"] = 24 * 3600 }
local RESERVE_NAMES = { "10 seconds", "1 minute", "10 minutes", "1 hour", "6 hours", "24 hours" }
local SLOW = 0.25             -- below this much power the watch starts to lose time
local WIND = 0.004            -- power for each g of shaking, beyond the stillness
local STILL = 0.35            -- how much the sensor changes when it is only held
local BEATS = 6               -- the second hand ticks six times a second, as a real watch does

saved.power = type(saved.power) == "number" and math.max(0, math.min(1, saved.power)) or 1
saved.lag = type(saved.lag) == "number" and saved.lag or 0
saved.reserve = RESERVES[saved.reserve] and saved.reserve or "1 hour"
if saved.light == nil then saved.light = true end

local CREAM = ui.rgb(238, 228, 205)
local CREAM_EDGE = ui.rgb(214, 198, 166)
local INK = ui.rgb(54, 40, 28)
local FAINT_INK = ui.rgb(170, 150, 120)
local GOLD = ui.rgb(196, 156, 78)
local GOLD_DARK = ui.rgb(110, 80, 36)
local GOLD_LIGHT = ui.rgb(246, 218, 146)
local STEEL = ui.rgb(38, 60, 150)       -- blued steel, for the hands
local RED = ui.rgb(176, 42, 30)
local GREEN = ui.rgb(40, 140, 70)
local BRASS = ui.rgb(190, 150, 80)
local SHADOW = ui.rgb(40, 32, 26)

local power, lag = saved.power, saved.lag  -- 0 to 1, and seconds behind
local setting = false         -- the hands are running forward to the right time
local wound = 0               -- how far the barrel has turned, in radians, for drawing
local winding = 0             -- seconds left of the winding look
local swing = 0               -- the balance wheel, in radians
local ax, ay, az
local last = system.millis()
local clock = 0
local keptAt = 0

-- ---------- Time ----------

local function realSeconds()
  local h, m, s, ms = time.clock()
  return h * 3600 + m * 60 + s + (ms or 0) / 1000
end

-- How fast the watch runs, as a part of real time: full speed, slower as the spring runs out.
local function rate()
  if power <= 0 then return 0 end
  if power >= SLOW then return 1 end
  return 0.4 + 0.6 * power / SLOW
end

local function lagText()
  if power <= 0 and not setting then return "STOPPED" end
  local behind = math.floor(lag + 0.5)
  if behind < 5 then return "ON TIME" end
  if behind < 60 then return "-" .. behind .. " S" end
  if behind < 3600 then return "-" .. math.floor(behind / 60) .. " MIN" end
  return string.format("-%.1f H", behind / 3600)
end

-- 0 on time to 1 badly behind (ten minutes or more).
local function wrongness()
  return math.max(0, math.min(1, (lag - 5) / 600))
end

-- ---------- Each frame ----------

local function wind(dt)
  local x, y, z = motion.acceleration()
  if not x then return end
  if ax then
    local jerk = math.abs(x - ax) + math.abs(y - ay) + math.abs(z - az)
    if jerk > STILL then
      local wasEmpty = power <= 0
      power = math.min(1, power + (jerk - STILL) * WIND)
      wound = wound + (jerk - STILL) * 0.6
      winding = 0.4
      if wasEmpty then setting = true end  -- wound from empty: set it to the right time
    end
  end
  ax, ay, az = x, y, z
end

function update()
  local now = system.millis()
  local dt = math.max(0, math.min(0.5, (now - last) / 1000))
  last = now
  clock = clock + dt
  if clock > 100000 then clock = 0 end
  winding = math.max(0, winding - dt)

  wind(dt)

  if setting then
    -- the hands hurry forward to the right time, faster the further they have to go
    lag = lag - math.max(30, lag * 3) * dt
    if lag <= 0 then lag, setting = 0, false end
  else
    local running = rate()
    lag = lag + (1 - running) * dt
    power = math.max(0, power - dt * running / RESERVES[saved.reserve])
  end
  lag = lag % 43200  -- twelve hours behind looks the same as on time

  -- the balance swings wider with more power
  local amplitude = power > 0 and (0.5 + 1.0 * math.min(1, power / 0.6)) or 0
  swing = amplitude * math.sin(clock * 2 * math.pi * 2.5)

  -- keep it for next time, now and then rather than in every frame
  if clock - keptAt > 2 or clock < keptAt then
    keptAt = clock
    saved.power, saved.lag = power, lag
  end

  if saved.light then
    local w = 0.03 + 0.6 * power
    if power <= 0 then w = 0.08 * (0.5 + 0.5 * math.sin(clock * 3)) end
    if winding > 0 then w = math.min(1, w + 0.25) end
    local bad = power <= 0 and 1 or wrongness()
    led.set(255 * bad * w, 255 * (1 - bad) * w, 30 * (1 - bad) * w)
  end
end

-- ---------- Drawing ----------

local function point(cx, cy, angle, distance)  -- degrees clockwise from 12
  local a = math.rad(angle)
  return cx + distance * math.sin(a), cy - distance * math.cos(a)
end

-- Worked out once: the minute track and the hour markers.
local ticks = {}
for i = 0, 59 do
  if i % 5 ~= 0 then
    local x1, y1 = point(120, 120, i * 6, 98)
    local x2, y2 = point(120, 120, i * 6, 103)
    ticks[#ticks + 1] = { x1, y1, x2, y2 }
  end
end
local markers = {}
for hour = 0, 11 do
  if hour % 3 ~= 0 then
    for side = -1, 1, 2 do  -- a pair of fine batons
      local x1, y1 = point(120, 120, hour * 30 + side * 1.6, 90)
      local x2, y2 = point(120, 120, hour * 30 + side * 1.6, 103)
      markers[#markers + 1] = { x1, y1, x2, y2 }
    end
  end
end
local NUMBERS = { { 0, "12" }, { 90, "3" }, { 180, "6" }, { 270, "9" } }

local function drawCase()
  ui.circle(120, 120, 120, GOLD_DARK)
  ui.circle(120, 120, 118, GOLD)
  ui.ring(120, 120, 115, 2, GOLD_LIGHT)
  ui.ring(120, 120, 111, 1, GOLD_DARK)
  ui.circle(120, 120, 109, CREAM_EDGE)
  ui.circle(120, 120, 105, CREAM)
  ui.ring(120, 120, 104, 1, FAINT_INK)  -- the minute track
  ui.ring(120, 120, 97, 1, FAINT_INK)
  for _, t in ipairs(ticks) do ui.stroke(t[1], t[2], t[3], t[4], 1, FAINT_INK) end
  for _, t in ipairs(markers) do ui.stroke(t[1], t[2], t[3], t[4], 1.5, INK) end
  for _, n in ipairs(NUMBERS) do
    local x, y = point(120, 120, n[1], 82)
    ui.write(x, y, n[2], 2, INK)
  end
end

-- The power reserve, under 12: a fan from empty to full, and a needle.
local function drawReserve()
  local cx, cy = 120, 74
  local from, to = -70, 70
  ui.arc(cx, cy, 24, 4, from, to, CREAM_EDGE)
  local low = power < SLOW
  if power > 0 then ui.arc(cx, cy, 24, 4, from, from + (to - from) * power, low and RED or GOLD_DARK) end
  for i = 0, 4 do
    local x1, y1 = point(cx, cy, from + (to - from) * i / 4, 25)
    local x2, y2 = point(cx, cy, from + (to - from) * i / 4, 29)
    ui.stroke(x1, y1, x2, y2, 1, INK)
  end
  local nx, ny = point(cx, cy, from + (to - from) * power, 19)
  ui.stroke(cx, cy, nx, ny, 2, STEEL)
  ui.circle(cx, cy, 3, STEEL)
  ui.write(cx, cy + 10, "RESERVE", 1, low and RED or FAINT_INK)
end

-- The window at 6: the mainspring coiled in its barrel, more turns packed in the more it is wound.
local function drawSpring()
  local cx, cy = 120, 167
  ui.circle(cx, cy, 25, GOLD_DARK)
  ui.circle(cx, cy, 23, SHADOW)
  ui.ring(cx, cy, 21, 2, BRASS)
  local turns = 2 + 3 * power
  local steps = 32
  local px, py
  for i = 0, steps do
    local t = i / steps
    local a = wound + t * turns * 2 * math.pi
    local r = 4 + 15 * t ^ (0.6 + 0.8 * power)  -- wound tight, it hugs the arbor
    local x, y = cx + r * math.cos(a), cy + r * math.sin(a)
    if px then ui.stroke(px, py, x, y, 1.5, GOLD_LIGHT) end
    px, py = x, y
  end
  ui.circle(cx, cy, 4, BRASS)
  ui.circle(cx, cy, 1.5, SHADOW)
end

-- The window at 9: the balance wheel and its hairspring.
local function drawBalance()
  local cx, cy = 67, 120
  ui.circle(cx, cy, 19, GOLD_DARK)
  ui.circle(cx, cy, 17, SHADOW)
  local px, py
  for i = 0, 14 do  -- the hairspring, breathing with the swing
    local a = i / 14 * 4 * math.pi + swing * 0.5
    local r = 2 + 5 * i / 14
    local x, y = cx + r * math.cos(a), cy + r * math.sin(a)
    if px then ui.stroke(px, py, x, y, 1, ui.mix(SHADOW, GOLD_LIGHT, 0.6)) end
    px, py = x, y
  end
  ui.ring(cx, cy, 14, 2.5, BRASS)
  for k = 0, 1 do
    local a = swing + k * math.pi / 2
    ui.stroke(cx - 13 * math.cos(a), cy - 13 * math.sin(a), cx + 13 * math.cos(a), cy + 13 * math.sin(a), 1.5, BRASS)
  end
  ui.circle(cx, cy, 2.5, RED)  -- a ruby jewel at the pivot
end

-- At 3: a jewel, green on time and red behind, and how far behind.
local function drawLag()
  local cx, cy = 171, 112
  local bad = power <= 0 and 1 or wrongness()
  local color = ui.mix(GREEN, RED, bad)
  ui.circle(cx, cy, 6, GOLD_DARK)
  ui.circle(cx, cy, 4.5, color)
  ui.circle(cx - 1.5, cy - 1.5, 1.5, ui.mix(color, ui.WHITE, 0.6))
  ui.write(cx, cy + 15, lagText(), 1, bad > 0.05 and RED or INK)
end

-- A Breguet hand: a slim shaft, a hollow moon near the tip, and a fine point.
local function breguet(angle, moon, length, width)
  local x1, y1 = point(120, 120, angle, -10)
  local x2, y2 = point(120, 120, angle, moon - 5)
  ui.stroke(x1, y1, x2, y2, width, STEEL)
  local mx, my = point(120, 120, angle, moon)
  ui.circle(mx, my, 6, STEEL)
  ui.circle(mx, my, 3.5, CREAM)
  local x3, y3 = point(120, 120, angle, moon + 5)
  local x4, y4 = point(120, 120, angle, length)
  ui.stroke(x3, y3, x4, y4, math.max(1.5, width - 1), STEEL)
end

local function drawHands()
  local shown = (realSeconds() - lag) % 43200
  if power <= 0 and not setting then shown = math.floor(shown) end
  local h = shown / 3600
  local m = (shown % 3600) / 60
  -- the second hand ticks in beats, unless it is being set
  local s = shown % 60
  if not setting then s = math.floor(s * BEATS) / BEATS end

  breguet(h * 30, 38, 54, 3.5)
  breguet(m * 6, 62, 92, 2.5)
  local x1, y1 = point(120, 120, s * 6, -22)
  local x2, y2 = point(120, 120, s * 6, 96)
  ui.stroke(x1, y1, x2, y2, 1, RED)
  ui.circle(120, 120, 5, STEEL)
  ui.circle(120, 120, 2.5, RED)
  ui.circle(120, 120, 1, GOLD_LIGHT)
end

function draw()
  drawCase()
  drawReserve()
  drawSpring()
  drawBalance()
  drawLag()
  if power <= 0 and not setting and math.sin(clock * 4) > -0.2 then
    ui.write(120, 136, "SHAKE TO WIND", 1, RED)
  elseif winding > 0 then
    ui.write(120, 136, "WINDING", 1, GOLD_DARK)
  end
  drawHands()
end

-- ---------- The phone ----------

function web()
  return {
    { "Power", math.floor(power * 100 + 0.5) .. "%" },
    { "Time", lagText() == "ON TIME" and "On time" or lagText():lower() },
    { "Power reserve", id = "reserve", choice = saved.reserve, options = RESERVE_NAMES },
    { "Indicator light", id = "light", switch = saved.light },
    { "Wind fully", id = "wind", button = true },
    { "Set the time", id = "set", button = true },
  }
end

function message(name, value)
  if name == "reserve" and RESERVES[value] then
    saved.reserve = value
  elseif name == "light" then
    saved.light = value == true
    if not saved.light then led.set(0, 0, 0) end
  elseif name == "wind" then
    power, winding = 1, 0.6
  elseif name == "set" then
    setting = lag > 0
  end
  saved.power, saved.lag = power, lag
end
