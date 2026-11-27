-- Imperium: a Roman dial. The numerals are not a font: each one is built from strokes like
-- carved capitals, thick and thin, with a bar across the top and bottom, and stands facing
-- out from the middle like the numerals on an old clock. Four is IIII, as watchmakers write it.
-- Breguet hands, a small sun that sweeps round as the seconds, and the date in Latin.

saved.palette = saved.palette or "Bronze"

local PALETTES = {
  Bronze = { dial = ui.rgb(10, 8, 6), vein = ui.rgb(28, 22, 16), band = ui.rgb(24, 18, 12),
    numeral = ui.rgb(150, 110, 60), now = ui.rgb(255, 205, 110), hand = ui.rgb(235, 190, 110),
    sun = ui.rgb(255, 170, 60), text = ui.rgb(120, 92, 56) },
  Silver = { dial = ui.rgb(6, 8, 12), vein = ui.rgb(22, 26, 32), band = ui.rgb(16, 20, 26),
    numeral = ui.rgb(130, 138, 150), now = ui.rgb(255, 255, 255), hand = ui.rgb(220, 226, 235),
    sun = ui.rgb(120, 190, 255), text = ui.rgb(100, 108, 120) },
  Ivory = { dial = ui.rgb(238, 230, 212), vein = ui.rgb(222, 212, 192), band = ui.rgb(228, 218, 198),
    numeral = ui.rgb(70, 60, 50), now = ui.rgb(150, 30, 30), hand = ui.rgb(40, 62, 150),
    sun = ui.rgb(150, 30, 30), text = ui.rgb(110, 96, 80) },
}
local NAMES = { "Bronze", "Silver", "Ivory" }

local NUMERALS = { "XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI" }
local DAYS = { "DIES LUNAE", "DIES MARTIS", "DIES MERCURII", "DIES IOVIS", "DIES VENERIS", "DIES SATURNI", "DIES SOLIS" }

-- ---------- Carved letters ----------
-- A letter is drawn in a box one unit high, centred on 0, with up being +v. Each stroke is
-- u1, v1, u2, v2 and whether it is thick. The bars across the whole numeral are added after.
local LETTERS = {
  I = { width = 0.22, strokes = { { 0, -0.5, 0, 0.5, true } } },
  V = { width = 0.72, strokes = { { -0.36, 0.5, 0, -0.5, true }, { 0.36, 0.5, 0, -0.5, false } } },
  X = { width = 0.72, strokes = { { -0.34, 0.5, 0.34, -0.5, true }, { 0.34, 0.5, -0.34, -0.5, false } } },
}
local GAP = 0.14

-- The strokes of a numeral, centred on x, y, size pixels high, facing away from the middle at
-- this angle (degrees clockwise from 12), or upright for 0. Worked out once, not in every frame.
local function measure(text)
  local width = -GAP
  for letter in text:gmatch(".") do width = width + LETTERS[letter].width + GAP end
  return width
end

local function carve(text, x, y, size, angle)
  local width = measure(text)
  local a = math.rad(angle)
  local rx, ry = math.cos(a), math.sin(a)    -- along the numeral
  local ox, oy = math.sin(a), -math.cos(a)   -- its top, away from the middle
  local function at(u, v) return x + (rx * u + ox * v) * size, y + (ry * u + oy * v) * size end
  local strokes, u = {}, -width / 2
  for letter in text:gmatch(".") do
    local shape = LETTERS[letter]
    local middle = u + shape.width / 2
    for _, s in ipairs(shape.strokes) do
      local x1, y1 = at(middle + s[1], s[2])
      local x2, y2 = at(middle + s[3], s[4])
      strokes[#strokes + 1] = { x1, y1, x2, y2, s[5] }
    end
    u = u + shape.width + GAP
  end
  local reach = width / 2 + 0.12  -- the bars stand out a little past the letters
  for _, v in ipairs({ 0.5, -0.5 }) do
    local x1, y1 = at(-reach, v)
    local x2, y2 = at(reach, v)
    strokes[#strokes + 1] = { x1, y1, x2, y2, false }
  end
  return strokes
end

local function engrave(strokes, thick, thin, color)
  for _, s in ipairs(strokes) do ui.stroke(s[1], s[2], s[3], s[4], s[5] and thick or thin, color) end
end

local function toRoman(n)
  local out = ""
  for _, step in ipairs({ { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IIII" }, { 1, "I" } }) do
    while n >= step[1] do
      out, n = out .. step[2], n - step[1]
    end
  end
  return out
end

-- ---------- Made once ----------

local numerals = {}
for hour = 0, 11 do numerals[hour] = carve(NUMERALS[hour + 1], 120 + 88 * math.sin(math.rad(hour * 30)), 120 - 88 * math.cos(math.rad(hour * 30)), 15, hour * 30) end

-- Faint veins in the stone, always in the same places.
local veins = {}
do
  local x, y = 30, 60
  for i = 1, 7 do
    local nx, ny = x + 30 + (i * 37) % 23, y + ((i * 53) % 41) - 14
    veins[i] = { x, y, nx, ny }
    x, y = nx, ny
  end
end

local date, dateKey = nil, nil
local DATE_Y, DATE_SIZE, DOT_SPACE = 166, 9, 10

-- ---------- Drawing ----------

local function point(angle, distance)
  local a = math.rad(angle)
  return 120 + distance * math.sin(a), 120 - distance * math.cos(a)
end

-- A Breguet hand: a slender shaft, a hollow ring, and a fine tip.
local function breguet(angle, ring, radius, length, width, color, dial)
  local x1, y1 = point(angle, -12)
  local x2, y2 = point(angle, ring - radius)
  ui.stroke(x1, y1, x2, y2, width, color)
  local cx, cy = point(angle, ring)
  ui.circle(cx, cy, radius, color)
  ui.circle(cx, cy, radius - 2, dial)
  local x3, y3 = point(angle, ring + radius)
  local x4, y4 = point(angle, length)
  ui.stroke(x3, y3, x4, y4, math.max(1, width - 1), color)
end

local function drawDate(p)
  local y, m, d, wd = time.date()
  local key = y * 10000 + m * 100 + d
  if key ~= dateKey then  -- a new day: carve the day and month once, centred together
    dateKey = key
    local day, month = toRoman(d), toRoman(m)
    local dayWidth, monthWidth = measure(day) * DATE_SIZE, measure(month) * DATE_SIZE
    local left = 120 - (dayWidth + DOT_SPACE + monthWidth) / 2
    date = {
      day = carve(day, left + dayWidth / 2, DATE_Y, DATE_SIZE, 0),
      month = carve(month, left + dayWidth + DOT_SPACE + monthWidth / 2, DATE_Y, DATE_SIZE, 0),
      dot = left + dayWidth + DOT_SPACE / 2,
      weekday = DAYS[wd],
    }
  end
  ui.label(78, date.weekday, p.text)
  engrave(date.day, 1.6, 1, p.numeral)
  ui.circle(date.dot, DATE_Y, 1.5, p.numeral)
  engrave(date.month, 1.6, 1, p.numeral)
end

function draw()
  local p = PALETTES[saved.palette] or PALETTES.Bronze
  local h, m, s, ms = time.clock()
  local second = s + ms / 1000

  -- The stone, its veins, and the band the numerals stand on.
  ui.circle(120, 120, 120, p.dial)
  for _, v in ipairs(veins) do ui.stroke(v[1], v[2], v[3], v[4], 1, p.vein) end
  ui.ring(120, 120, 104, 32, p.band)

  -- The minute track: a dot for each minute and a bar for every fifth.
  for i = 0, 59 do
    if i % 5 == 0 then
      local x1, y1 = point(i * 6, 106)
      local x2, y2 = point(i * 6, 113)
      ui.stroke(x1, y1, x2, y2, 2, p.numeral)
    else
      local x, y = point(i * 6, 110)
      ui.circle(x, y, 1, p.numeral)
    end
  end

  -- The numerals. The hour that is now shines, breathing slowly once a minute.
  local current = h % 12
  local glow = 0.75 + 0.25 * math.cos(second / 60 * math.pi * 2)
  for hour = 0, 11 do
    local color = hour == current and ui.mix(p.numeral, p.now, glow) or p.numeral
    engrave(numerals[hour], 2.6, 1.2, color)
  end

  if time.valid() then drawDate(p) end

  -- The sun goes round as the seconds, with a tail that fades behind it.
  local angle = second * 6
  for i = 3, 1, -1 do
    ui.arc(120, 120, 111, 2, angle - i * 12, angle - (i - 1) * 12, ui.mix(p.band, p.sun, (4 - i) / 4))
  end
  local sx, sy = point(angle, 110)
  ui.circle(sx, sy, 5, ui.mix(p.band, p.sun, 0.35))
  ui.circle(sx, sy, 3, p.sun)

  breguet((h % 12 + m / 60) * 30, 44, 7, 58, 3, p.hand, p.dial)
  breguet((m + second / 60) * 6, 66, 5, 82, 2, p.hand, p.dial)
  ui.circle(120, 120, 5, p.hand)
  ui.circle(120, 120, 2, p.dial)
end

-- On the phone: Settings, Watch face, Imperium.
function web()
  return {
    { "Metal", id = "palette", choice = saved.palette, options = NAMES },
  }
end

function message(name, value)
  if name == "palette" and PALETTES[value] then saved.palette = value end
end
