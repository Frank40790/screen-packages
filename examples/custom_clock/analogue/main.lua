-- A watch face with hands. The second hand sweeps instead of ticking.

saved.seconds = saved.seconds ~= false  -- shown unless it was switched off
saved.accent = saved.accent or "Green"

local ACCENTS = { Green = ui.GREEN, Orange = ui.WARN, White = ui.WHITE }
local NAMES = { "Green", "Orange", "White" }

-- The point at this angle (degrees clockwise from 12) and distance from the middle.
local function at(angle, distance)
  local a = math.rad(angle)
  return 120 + distance * math.sin(a), 120 - distance * math.cos(a)
end

local function hand(angle, from, to, width, color)
  local x1, y1 = at(angle, from)
  local x2, y2 = at(angle, to)
  ui.stroke(x1, y1, x2, y2, width, color)
end

function draw()
  local h, m, s, ms = time.clock()
  local accent = ACCENTS[saved.accent] or ui.GREEN

  for i = 0, 59 do
    if i % 5 == 0 then
      hand(i * 6, 100, 112, 3, ui.WHITE)
    else
      hand(i * 6, 107, 112, 1, ui.DARK)
    end
  end

  if time.valid() then
    ui.label(172, string.upper(time.format("%a %d")), ui.GREY)
  end

  hand((h % 12 + m / 60) * 30, 0, 58, 7, ui.WHITE)
  hand((m + s / 60) * 6, 0, 88, 4, ui.WHITE)
  if saved.seconds then
    hand((s + ms / 1000) * 6, -18, 96, 2, accent)
  end
  ui.circle(120, 120, 6, saved.seconds and accent or ui.WHITE)
  ui.circle(120, 120, 2, ui.BLACK)
end

-- Its options on the phone: Settings, Watch face, Analogue.
function web()
  return {
    { "Second hand", id = "seconds", switch = saved.seconds },
    { "Colour", id = "accent", choice = saved.accent, options = NAMES },
  }
end

function message(name, value)
  if name == "seconds" then
    saved.seconds = value == true
  elseif name == "accent" and ACCENTS[value] then
    saved.accent = value
  end
end
