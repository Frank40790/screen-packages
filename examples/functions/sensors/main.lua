-- Shows the board's own sensors. Tap or swipe left for the next one, swipe right for the one
-- before; the phone shows them all.
--   Motion  a spirit level: the bubble floats to the high side, and turns green when it is flat
--   Chip    a gauge from cool to hot, and the last minute under it
--   Wi-Fi   signal bars, and the last minute under them

local PAGES = { "MOTION", "CHIP", "WI-FI" }
local KEEP = 60                          -- seconds of history
local COOL, HOT = 20, 90                 -- the ends of the chip gauge, in °C

local BLUE = ui.rgb(80, 160, 255)
local GREEN = ui.rgb(90, 220, 140)
local AMBER = ui.rgb(255, 190, 60)
local RED = ui.rgb(255, 80, 60)
local GLASS = ui.rgb(28, 34, 44)
local BUBBLE = ui.rgb(150, 210, 255)

saved.unit = saved.unit or "C"  -- what is in saved is kept for next time

local page = 1
local x, y, z = 0, 0, 1
local bx, by = 0, 0              -- the bubble, smoothed, -1 to 1
local celsius = 0
local signal
local temps, signals = {}, {}    -- once a second, oldest first; false where there was no Wi-Fi
local last = system.millis()
local sampledAt = last
local clock = 0

local function keep(list, value)
  list[#list + 1] = value
  if #list > KEEP then table.remove(list, 1) end
end

function update()
  local now = system.millis()
  local dt = math.max(0, math.min(0.1, (now - last) / 1000))
  last = now
  clock = clock + dt

  local a, b, c = motion.acceleration()
  if a then x, y, z = a, b, c end
  celsius = system.temperature() or celsius
  signal = system.wifi()

  -- The bubble goes the other way to gravity, and settles like one in a real level.
  local tx, ty = -x, -y
  local size = math.sqrt(tx * tx + ty * ty)
  if size > 1 then tx, ty = tx / size, ty / size end
  local k = math.min(1, dt * 7)
  bx, by = bx + (tx - bx) * k, by + (ty - by) * k

  if now - sampledAt >= 1000 then
    sampledAt = now
    keep(temps, celsius)
    keep(signals, signal or false)
  end
end

local function nextPage()
  page = page % #PAGES + 1
end

function tap()
  nextPage()
end

function swipe(direction)
  if direction == "left" then
    nextPage()
  elseif direction == "right" then
    page = (page - 2) % #PAGES + 1
  end
end

local function degrees(c)
  c = c or celsius
  return saved.unit == "F" and c * 9 / 5 + 32 or c
end

local function tilt()
  return math.deg(math.atan(math.sqrt(x * x + y * y), math.abs(z)))
end

local function quality(dbm)
  if not dbm then return 0, "Offline", ui.DIM end
  if dbm > -55 then return 4, "Excellent", GREEN end
  if dbm > -67 then return 3, "Good", GREEN end
  if dbm > -75 then return 2, "Fair", AMBER end
  if dbm > -85 then return 1, "Weak", RED end
  return 0, "Very weak", RED
end

-- From cool blue, through green and amber, to red, for p from 0 to 1.
local function heat(p)
  p = math.max(0, math.min(1, p)) * 3
  if p < 1 then return ui.mix(BLUE, GREEN, p) end
  if p < 2 then return ui.mix(GREEN, AMBER, p - 1) end
  return ui.mix(AMBER, RED, p - 2)
end

local function point(cx, cy, radius, angle)  -- degrees clockwise from the top
  local a = math.rad(angle)
  return cx + radius * math.sin(a), cy - radius * math.cos(a)
end

-- A small line chart of a list, in a box, scaled from lo to hi. Gaps (false) break the line.
local function spark(list, left, right, top, bottom, lo, hi, color)
  ui.stroke(left, bottom, right, bottom, 1, ui.DARK)
  local px, py
  for i, v in ipairs(list) do
    if v then
      local sx = left + (right - left) * (i - 1) / (KEEP - 1)
      local p = (v - lo) / math.max(0.001, hi - lo)
      local sy = bottom - (bottom - top) * math.max(0, math.min(1, p))
      if px then ui.stroke(px, py, sx, sy, 2, color) end
      px, py = sx, sy
    else
      px = nil
    end
  end
  if px then ui.circle(px, py, 3, ui.WHITE) end
end

local function range(list)
  local lo, hi
  for _, v in ipairs(list) do
    if v then
      lo, hi = math.min(lo or v, v), math.max(hi or v, v)
    end
  end
  return lo, hi
end

-- ---------- The pages ----------

local function drawMotion()
  local cx, cy = 120, 124
  local angle = tilt()
  local flat = angle < 2
  -- the glass of the level, with rings and a cross to aim for
  ui.circle(cx, cy, 66, GLASS)
  ui.ring(cx, cy, 66, 2, ui.DIM)
  ui.ring(cx, cy, 44, 1, ui.DARK)
  ui.stroke(cx - 60, cy, cx + 60, cy, 1, ui.DARK)
  ui.stroke(cx, cy - 60, cx, cy + 60, 1, ui.DARK)
  ui.ring(cx, cy, 18, 2, flat and GREEN or ui.DIM)
  -- the bubble, with a glint
  local px, py = cx + bx * 50, cy + by * 50
  local color = flat and GREEN or BUBBLE
  ui.circle(px, py, 15, ui.mix(GLASS, color, 0.35))
  ui.circle(px, py, 12, color)
  ui.circle(px - 4, py - 4, 3.5, ui.mix(color, ui.WHITE, 0.7))
  if flat then
    ui.heading(206, "Level", GREEN)
  else
    ui.heading(206, string.format("%d deg", math.floor(angle + 0.5)), ui.WHITE)
  end
end

local function drawChip()
  local from, to = -130, 130
  local p = (celsius - COOL) / (HOT - COOL)
  local steps = 26
  for i = 0, steps - 1 do
    if i ~= 12 and i ~= 13 then  -- leave the top clear for the back arrow
      local a, b = from + (to - from) * i / steps, from + (to - from) * (i + 1) / steps
      local color = heat(i / (steps - 1))
      local lit = (i + 0.5) / steps <= p
      ui.arc(120, 120, 104, 10, a + 0.6, b - 0.6, lit and color or ui.mix(ui.BLACK, color, 0.18))
    end
  end
  local nx, ny = point(120, 120, 99, from + (to - from) * math.max(0, math.min(1, p)))
  ui.circle(nx, ny, 8, ui.WHITE)
  ui.circle(nx, ny, 5, heat(p))

  ui.label(62, "CHIP", ui.GREY)
  ui.write(120, 100, string.format("%.1f", degrees()), 4, ui.WHITE)
  ui.text(132, "degrees " .. saved.unit, ui.GREY)
  local lo, hi = range(temps)
  if lo then
    spark(temps, 72, 168, 150, 178, math.min(lo, hi - 2), math.max(hi, lo + 2), heat(p))
    ui.label(202, string.format("LOW %.0f  HIGH %.0f", degrees(lo), degrees(hi)), ui.GREY)
  end
end

local function drawWifi()
  local bars, word, color = quality(signal)
  local cx, cy = 120, 146
  for i = 1, 4 do
    ui.arc(cx, cy, 16 + i * 17, 10, -42, 42, i <= bars and color or ui.DARK)
  end
  ui.circle(cx, cy - 4, 7, bars > 0 and color or ui.DARK)
  ui.label(50, "WI-FI", ui.GREY)
  ui.heading(168, signal and signal .. " dBm" or "Offline", ui.WHITE)
  ui.text(188, signal and word or "Not connected", signal and color or ui.GREY)
  if range(signals) then spark(signals, 84, 156, 200, 214, -95, -35, color) end
end

function draw()
  ui.rect(0, 0, 240, 240, ui.BLACK)
  if page == 1 then
    ui.label(52, "MOTION", ui.GREY)
    drawMotion()
  elseif page == 2 then
    drawChip()
  else
    drawWifi()
  end
  for i = 1, #PAGES do
    ui.circle(120 + (i - 2) * 10, 228, 2.5, i == page and ui.WHITE or ui.DARK)
  end
end

-- ---------- The phone page ----------

function web()
  local _, word = quality(signal)
  return {
    { "Motion", string.format("%.2f  %.2f  %.2f g", x, y, z) },
    { "Tilt", string.format("%.1f°", tilt()) },
    { "Chip", string.format("%.1f °%s", degrees(), saved.unit) },
    { "Wi-Fi", signal and signal .. " dBm, " .. word or "Offline" },
    { "Temperature", choice = saved.unit, options = { "C", "F" }, id = "unit" },
    { "Next page", button = true, id = "next" },
  }
end

function message(name, value)
  if name == "unit" and (value == "C" or value == "F") then
    saved.unit = value
  elseif name == "next" then
    nextPage()
  end
end
