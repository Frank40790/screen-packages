-- Hours, minutes and seconds fill three thick rings with rounded ends.
-- The seconds ring glows towards its head like a comet, and wipes itself away as each minute
-- begins; the minute ring sends out a soft pulse when it moves on. In the middle: the time, the
-- date, whether the hub is online, and the battery when there is one.

saved.hours24 = saved.hours24 ~= false
saved.theme = saved.theme or "Classic"

local THEMES = {
  Classic = { ui.GREEN, ui.WHITE, ui.GREY },
  Sunset = { ui.rgb(255, 130, 60), ui.rgb(255, 70, 130), ui.rgb(160, 90, 230) },
  Ocean = { ui.rgb(70, 225, 255), ui.rgb(50, 140, 255), ui.rgb(40, 200, 170) },
  Mono = { ui.WHITE, ui.LIGHT, ui.DIM },
}
local NAMES = { "Classic", "Sunset", "Ocean", "Mono" }

local W = 12                       -- how thick each ring is
local OUTER = { 118, 103, 88 }     -- outer edge of the seconds, minutes and hours rings
local TRACK = ui.rgb(30, 30, 30)
local MARK = ui.rgb(70, 70, 70)
local WIPE = 0.6                   -- seconds the full seconds ring takes to wipe away
local PULSE = 0.9                  -- seconds a minute pulse lasts

local lastMinute, pulseFrom = nil, -10
local clockSeconds = 0             -- seconds since the face opened, for the pulse

local function point(radius, angle)
  local a = math.rad(angle)
  return 120 + radius * math.sin(a), 120 - radius * math.cos(a)
end

-- An arc from one angle to another (degrees clockwise from the top), with rounded ends.
local function capped(outer, from, to, color)
  if to - from < 0.5 then return end
  ui.arc(120, 120, outer, W, from, to, color)
  local x, y = point(outer - W / 2, from)
  ui.circle(x, y, W / 2, color)
  x, y = point(outer - W / 2, to)
  ui.circle(x, y, W / 2, color)
end

local function track(outer)
  ui.ring(120, 120, outer, W, TRACK)
end

-- The seconds: a dim body, then a head that brightens, as if it were moving fast.
local function comet(outer, angle, color)
  local tail = math.min(angle, 60)
  local body = ui.mix(TRACK, color, 0.35)
  capped(outer, 0, angle - tail + 1, body)
  local steps = 5
  for i = 1, steps do
    local from = angle - tail + tail * (i - 1) / steps
    local to = angle - tail + tail * i / steps
    ui.arc(120, 120, outer, W, from, to + 0.5, ui.mix(body, color, i / steps))
  end
  local x, y = point(outer - W / 2, angle)
  ui.circle(x, y, W / 2, color)
end

function update()
  local _, m = time.clock()
  clockSeconds = clockSeconds + 1 / 30
  if lastMinute and m ~= lastMinute then pulseFrom = clockSeconds end
  lastMinute = m
end

function draw()
  local colors = THEMES[saved.theme] or THEMES.Classic
  local h, m, s, ms = time.clock()
  local second = s + ms / 1000

  -- A pulse runs out from the minutes ring as each minute begins.
  local age = clockSeconds - pulseFrom
  if age >= 0 and age < PULSE then
    local p = age / PULSE
    ui.ring(120, 120, OUTER[2] + 4 + p * 16, 2, ui.mix(colors[2], ui.BLACK, p))
  end

  for _, outer in ipairs(OUTER) do track(outer) end
  for i = 0, 11 do  -- every five seconds
    local x, y = point(OUTER[1] - W / 2, i * 30)
    ui.circle(x, y, 1.5, MARK)
  end

  -- Seconds: at the start of each minute the full ring wipes away while the new one begins.
  if second < WIPE then
    capped(OUTER[1], 360 * second / WIPE, 360, ui.mix(TRACK, colors[1], 0.35 * (1 - second / WIPE)))
  end
  if second > 0.2 then comet(OUTER[1], second * 6, colors[1]) end

  capped(OUTER[2], 0, (m + second / 60) * 6, colors[2])
  capped(OUTER[3], 0, (h % 12 + m / 60) * 30, colors[3])

  -- The middle.
  local online = network.connected()
  ui.label(68, online and "ONLINE" or "OFFLINE", online and colors[1] or ui.DIM)
  local shown = saved.hours24 and string.format("%02d:%02d", h, m) or string.format("%d:%02d", (h + 11) % 12 + 1, m)
  ui.write(120, 110, shown, 4, ui.WHITE)
  if time.valid() then
    ui.write(120, 146, string.upper(time.format("%a %d %b")), 1, ui.GREY)
  end
  local charge = battery.percent()
  if charge then
    local low = charge < 20
    ui.arc(120, 120, 74, 3, 150, 210, TRACK)
    if charge > 0 then ui.arc(120, 120, 74, 3, 210 - 60 * charge / 100, 210, low and ui.WARN or colors[1]) end
    ui.write(120, 172, charge .. "%", 1, low and ui.WARN or ui.DIM)
  end
end

function web()
  return {
    { "Colours", id = "theme", choice = saved.theme, options = NAMES },
    { "24-hour time", id = "hours24", switch = saved.hours24 },
  }
end

function message(name, value)
  if name == "hours24" then
    saved.hours24 = value == true
  elseif name == "theme" and THEMES[value] then
    saved.theme = value
  end
end
