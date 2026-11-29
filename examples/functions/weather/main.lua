-- The weather now, for a city chosen on the phone.
--   Tap, or swipe left       the next page: now, details, the next days, and the sun
--   Swipe right              the page before
--   Swipe down               fetch the weather again now
--   Hold                     Celsius or Fahrenheit
-- Weather data by Open-Meteo.com.

local REFRESH, RETRY = 15 * 60, 20   -- seconds

saved.city = saved.city or "Sydney"
saved.unit = saved.unit or "C"

local weather                 -- the latest answer, or nil
local asking                  -- what is being fetched: "place" or "weather", or nil
local ignore = false          -- the city changed while fetching
local problem                 -- why there is no weather, or nil
local nextAt = system.millis()
local page = 1
local PAGES = 4
local note, noteFor = nil, 0   -- a word at the bottom for a moment
local seconds, last = 0, system.millis()

-- ---------- Fetching ----------

local function after(wait) nextAt = system.millis() + wait * 1000 end

-- The screen's fonts only have plain letters, so accents are left off.
local PLAIN = {}
for letter, accented in pairs({ A = "ÀÁÂÃÄÅĀĂĄ", C = "ÇĆČ", D = "ĎĐ", E = "ÈÉÊËĒĖĘĚ", G = "ĞĢ", I = "ÌÍÎÏĪİ", L = "ĹĻĽŁ",
  N = "ÑŃŅŇ", O = "ÒÓÔÕÖØŌŐ", R = "ŔŘ", S = "ŚŞŠȘ", T = "ŢŤȚ", U = "ÙÚÛÜŪŮŰ", Y = "ÝŸ", Z = "ŹŻŽ",
  a = "àáâãäåāăą", c = "çćč", d = "ďđ", e = "èéêëēėęě", g = "ğģ", i = "ìíîïīı", l = "ĺļľł",
  n = "ñńņň", o = "òóôõöøōő", r = "ŕř", s = "śşšș", t = "ţťț", u = "ùúûüūůű", y = "ýÿ", z = "źżž" }) do
  for character in accented:gmatch(utf8.charpattern) do PLAIN[character] = letter end
end

local function plain(text)
  local kept = text:gsub("[\xC2-\xF4][\x80-\xBF]+", function(c) return PLAIN[c] or "" end):gsub("[^\x20-\x7E]", "")
  return kept
end

local function ask()
  local url
  if saved.place then
    asking = "weather"
    url = string.format("https://api.open-meteo.com/v1/forecast?latitude=%.3f&longitude=%.3f", saved.place.lat, saved.place.lon)
      .. "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
      .. "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max,uv_index_max"
      .. "&forecast_days=4&timezone=auto"
  else
    asking = "place"
    local city = saved.city:gsub("[^%w]", function(c) return string.format("%%%02X", c:byte()) end)
    url = "https://geocoding-api.open-meteo.com/v1/search?count=1&language=en&format=json&name=" .. city
  end
  local ok, why = internet.get(url)
  if not ok then
    asking = nil
    problem = why
    after(RETRY)
  end
end

local function gotPlace(data)
  local found = type(data.results) == "table" and data.results[1]
  if not found then
    problem = "City not found"
    after(REFRESH)
    return
  end
  local name = plain(tostring(found.name))
  saved.place = { name = #name > 0 and name or plain(saved.city), lat = found.latitude, lon = found.longitude }
  after(0)
end

local function gotWeather(data)
  local now, daily = data.current, data.daily
  if type(now) ~= "table" or type(daily) ~= "table" then
    problem = "Strange answer"
    after(RETRY)
    return
  end
  weather = { code = now.weather_code or 0, day = now.is_day == 1, temperature = now.temperature_2m or 0,
    feels = now.apparent_temperature or 0, humidity = now.relative_humidity_2m or 0, wind = now.wind_speed_10m or 0,
    time = type(now.time) == "string" and now.time or nil, at = system.millis(), days = {} }
  local function pick(list, i) return type(list) == "table" and list[i] or nil end
  for i = 1, 4 do
    local date = type(daily.time) == "table" and daily.time[i]
    if date then
      weather.days[i] = { date = date, code = pick(daily.weather_code, i) or 0, high = pick(daily.temperature_2m_max, i) or 0,
        low = pick(daily.temperature_2m_min, i) or 0, rise = pick(daily.sunrise, i), set = pick(daily.sunset, i),
        rain = pick(daily.precipitation_probability_max, i), uv = pick(daily.uv_index_max, i) }
    end
  end
  after(REFRESH)
end

function update()
  local now = system.millis()
  local dt = math.max(0, math.min(200, now - last)) / 1000
  seconds = (seconds + dt) % 1000
  last = now
  noteFor = math.max(0, noteFor - dt)

  if asking then
    local status, data = internet.result()
    if not status then return end
    local was = asking
    asking = nil
    if ignore then
      ignore = false
      after(0)
    elseif status ~= 200 or type(data) ~= "table" then
      problem = status == 0 and "No answer" or "Error " .. status
      after(RETRY)
    else
      problem = nil
      if was == "place" then gotPlace(data) else gotWeather(data) end
    end
  elseif internet.connected() and now - nextAt >= 0 then
    ask()
  end
end

-- ---------- Words ----------

local function words(code)
  if code == 0 then return "Clear" end
  if code <= 2 then return "Partly cloudy" end
  if code == 3 then return "Cloudy" end
  if code <= 48 then return "Fog" end
  if code <= 57 then return "Drizzle" end
  if code <= 67 then return "Rain" end
  if code <= 77 then return "Snow" end
  if code <= 82 then return "Showers" end
  if code <= 86 then return "Snow showers" end
  return "Thunderstorm"
end

local function kind(code)
  if code == 0 then return "clear" end
  if code <= 2 then return "partly" end
  if code == 3 then return "cloudy" end
  if code <= 48 then return "fog" end
  if code >= 95 then return "storm" end
  if (code >= 71 and code <= 77) or code == 85 or code == 86 then return "snow" end
  return "rain"
end

local function degrees(celsius)
  local value = saved.unit == "F" and celsius * 9 / 5 + 32 or celsius
  return math.floor(value + 0.5)
end

local function weekday(date)
  local y, m, d = date:match("(%d+)-(%d+)-(%d+)")
  if not y then return "" end
  y, m, d = math.tointeger(y), math.tointeger(m), math.tointeger(d)
  local t = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
  if m < 3 then y = y - 1 end
  local day = (y + y // 4 - y // 100 + y // 400 + t[m] + d) % 7
  return ({ "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" })[day + 1]
end

-- ---------- Colours ----------

local SUN, SUNGLOW = ui.rgb(255, 200, 60), ui.rgb(255, 170, 40)
local MOON = ui.rgb(238, 236, 220)
local DROP, FLAKE, BOLT = ui.rgb(130, 180, 255), ui.rgb(240, 246, 255), ui.rgb(255, 225, 90)

-- The sky at the top of the screen, by day and by night. It fades to near black at the bottom.
local SKY = {
  clear = { ui.rgb(40, 120, 215), ui.rgb(18, 26, 72) },
  partly = { ui.rgb(55, 115, 190), ui.rgb(20, 28, 66) },
  cloudy = { ui.rgb(78, 92, 116), ui.rgb(32, 36, 50) },
  fog = { ui.rgb(100, 108, 118), ui.rgb(40, 44, 52) },
  rain = { ui.rgb(46, 66, 98), ui.rgb(22, 28, 46) },
  snow = { ui.rgb(92, 112, 150), ui.rgb(36, 44, 70) },
  storm = { ui.rgb(52, 46, 78), ui.rgb(24, 20, 40) },
}
local BANDS = 60  -- 4 pixels each: the steps between them are too small to see
local top, bottom = SKY.cloudy[2], ui.BLACK
local band, bandKey = {}, nil  -- the colour of each band, worked out again only when the sky changes

local function skyAt(y) return ui.mix(top, bottom, math.max(0, math.min(1, y / 240)) * 0.85) end

local function drawSky(what, day, flash)
  top = SKY[what][day and 1 or 2]
  if flash > 0 then top = ui.mix(top, ui.WHITE, flash) end
  bottom = ui.mix(top, ui.BLACK, 0.85)
  local key = what .. (day and "d" or "n") .. flash
  if key ~= bandKey then
    bandKey = key
    for i = 0, BANDS - 1 do band[i] = skyAt((i + 0.5) * 240 / BANDS) end
  end
  local h = 240 / BANDS
  for i = 0, BANDS - 1 do ui.rect(0, i * h, 240, h, band[i]) end
end

-- ---------- Icons, drawn around x, y at scale s ----------

local function cloud(x, y, s, color)
  ui.stroke(x - 16 * s, y + 8 * s, x + 16 * s, y + 8 * s, 20 * s, color)  -- the flat, round-ended base
  ui.circle(x - 13 * s, y + 3 * s, 11 * s, color)
  ui.circle(x + 1 * s, y - 5 * s, 15 * s, color)
  ui.circle(x + 15 * s, y + 3 * s, 10 * s, color)
end

local function sun(x, y, s)
  ui.circle(x, y, 27 * s, ui.mix(skyAt(y), SUNGLOW, 0.25))
  for i = 0, 7 do
    local a = i * math.pi / 4 + seconds * 0.25
    local c, d = math.cos(a), math.sin(a)
    ui.stroke(x + 22 * s * c, y + 22 * s * d, x + 30 * s * c, y + 30 * s * d, math.max(1, 4 * s), SUNGLOW)
  end
  ui.circle(x, y, 17 * s, SUN)
end

local function moon(x, y, s)
  ui.circle(x, y, 18 * s, MOON)
  ui.circle(x + 9 * s, y - 6 * s, 16 * s, skyAt(y - 6 * s))
end

local function stars(x, y, s)
  for i = 0, 4 do
    local glow = 0.3 + 0.3 * math.sin(seconds * 2 + i * 1.9)
    ui.circle(x + math.sin(i * 2.4) * 40 * s, y + math.cos(i * 1.7) * 26 * s, math.max(1, 1.5 * s), ui.mix(skyAt(y), ui.WHITE, glow))
  end
end

-- Drops or flakes falling from under a cloud at x, y, within a short distance.
local function falling(x, y, s, snow)
  local count, fall = snow and 6 or 7, 18 * s
  for i = 0, count - 1 do
    local speed = snow and 0.35 or 1.6
    local p = (seconds * speed + i * 0.37) % 1
    local dx = (i - (count - 1) / 2) * 7 * s
    local dy = y + 16 * s + p * fall
    local color = ui.mix(skyAt(dy), snow and FLAKE or DROP, 1 - p * 0.7)
    if snow then
      ui.circle(x + dx + 3 * s * math.sin(seconds * 2 + i), dy, math.max(1, 2 * s), color)
    else
      ui.stroke(x + dx, dy, x + dx - 2 * s, dy + 6 * s, math.max(1, 2 * s), color)
    end
  end
end

local function bolt(x, y, s)
  local points = { 2, 12, -4, 24, 2, 24, -4, 36 }
  for i = 1, 5, 2 do
    ui.stroke(x + points[i] * s, y + points[i + 1] * s, x + points[i + 2] * s, y + points[i + 3] * s, math.max(1, 3 * s), BOLT)
  end
end

local function icon(what, day, x, y, s)
  local light = ui.mix(skyAt(y), ui.WHITE, day and 0.85 or 0.6)
  local shade = ui.mix(skyAt(y), ui.WHITE, day and 0.45 or 0.3)
  if what == "clear" then
    if day then sun(x, y, s) else stars(x, y, s); moon(x, y, s) end
  elseif what == "partly" then
    if day then sun(x + 12 * s, y - 10 * s, s * 0.8) else moon(x + 12 * s, y - 10 * s, s * 0.8) end
    cloud(x - 6 * s + 2 * s * math.sin(seconds * 0.5), y + 6 * s, s, light)
  elseif what == "fog" then
    cloud(x, y - 6 * s, s * 0.9, shade)
    for i = 0, 2 do
      local shift = 5 * s * math.sin(seconds * 0.6 + i * 2)
      ui.stroke(x - 22 * s + shift, y + (14 + i * 8) * s, x + 22 * s + shift, y + (14 + i * 8) * s, math.max(1, 4 * s), light)
    end
  else
    cloud(x + 12 * s, y - 8 * s, s * 0.75, shade)
    if what == "storm" then bolt(x, y, s) end
    if what == "rain" or what == "storm" then falling(x, y, s, false) end
    if what == "snow" then falling(x, y, s, true) end
    cloud(x - 4 * s, y, s, what == "storm" and shade or light)
  end
end

-- ---------- Numbers ----------

-- Size 5 digits are 47 pixels wide and a minus 27, so the degree sign can follow the number.
local function temperature(x, y, value, size, color)
  local text = tostring(value)
  local digit, minus = size == 5 and 47 or size == 4 and 26 or 18, size == 5 and 27 or size == 4 and 15 or 10
  local width = #text * digit - (text:sub(1, 1) == "-" and digit - minus or 0)
  local ring = math.max(2, digit // 8)
  ui.write(x - ring, y, text, size, color)
  ui.ring(x - ring + width / 2 + ring + 2, y - digit * 0.55, ring + 1, math.max(1, ring // 2), color)
end

-- ---------- Called by the hub ----------

local flash = 0

local function say(text)
  note, noteFor = text, 1.5
end

function tap(x, y)
  if weather then page = page % PAGES + 1 end
end

function swipe(direction)
  if direction == "left" and weather then
    page = page % PAGES + 1
  elseif direction == "right" and weather then
    page = (page - 2) % PAGES + 1
  elseif direction == "down" then  -- pull down to fetch again
    if not internet.connected() then
      say("OFFLINE")
    elseif not asking then
      after(0)
      say("UPDATING")
    end
  end
end

function hold(x, y)
  saved.unit = saved.unit == "C" and "F" or "C"
  say(saved.unit == "C" and "CELSIUS" or "FAHRENHEIT")
end

local function dots()
  if noteFor > 0 then
    ui.label(226, note, ui.WHITE)
  elseif not internet.connected() then
    ui.label(226, "OFFLINE", ui.LIGHT)
  elseif asking and weather then  -- fetching again: a small turning arc
    local a = seconds * 360 % 360
    ui.arc(120, 226, 7, 2, a, a + 250, ui.LIGHT)
  else
    for i = 1, PAGES do ui.circle(120 + (i - (PAGES + 1) / 2) * 12, 228, 2.5, i == page and ui.WHITE or ui.DIM) end
  end
end

local function drawMessage()
  drawSky("cloudy", false, 0)
  icon("cloudy", false, 120, 78, 1.3)
  if not internet.connected() then
    ui.heading(148, "No Wi-Fi", ui.WHITE)
    ui.text(178, "Connect in Settings", ui.LIGHT)
  elseif problem then
    ui.heading(148, problem, ui.WHITE)
    ui.text(178, problem == "City not found" and "Change it on the phone" or "Trying again", ui.LIGHT)
  else
    ui.heading(148, "Loading", ui.WHITE)
    ui.text(178, saved.place and saved.place.name or plain(saved.city), ui.LIGHT)
  end
end

local WARM, COOL = ui.rgb(255, 170, 80), ui.rgb(120, 180, 255)
local UV_LOW, UV_MID, UV_HIGH, UV_TOP = ui.rgb(110, 210, 110), ui.rgb(250, 210, 70), ui.rgb(255, 140, 50), ui.rgb(240, 70, 70)
local RANGE = {}  -- the colours of today's range arc, cool to warm, made once
for i = 0, 17 do RANGE[i] = ui.mix(COOL, WARM, i / 17) end

-- A number with a small degree ring after it, for any text size: ui.measure says how wide it is.
local function degreeText(x, y, value, size, color)
  local text = tostring(value)
  local w, h = ui.measure(text, size)
  local ring = math.max(2, h // 7)
  ui.write(x - ring - 1, y, text, size, color)
  ui.ring(x - ring - 1 + w / 2 + ring + 2, y - h * 0.32, ring + 1, math.max(1, ring // 2), color)
end

-- Page 1. Round the edge, today's low to high, with a dot for now; in the middle, the weather.
local function drawNow(what)
  local today = weather.days[1]
  if today then
    local span = math.max(1, today.high - today.low)
    for i = 0, 17 do  -- from 225 round the top to 135: open at the bottom
      ui.arc(120, 120, 116, 5, 225 + i * 15, 225 + (i + 1) * 15 + 0.5, RANGE[i])
    end
    local p = math.max(0, math.min(1, (weather.temperature - today.low) / span))
    local mx, my = ui.at(225 + 270 * p, 113.5)
    ui.circle(mx, my, 7, ui.WHITE)
    ui.circle(mx, my, 4, ui.mix(COOL, WARM, p))
    local lx, ly = ui.at(225, 98)
    local hx, hy = ui.at(135, 98)
    degreeText(lx + 4, ly, degrees(today.low), 2, COOL)
    degreeText(hx - 4, hy, degrees(today.high), 2, WARM)
  end
  icon(what, weather.day, 120, 76, 0.95)
  temperature(120, 138, degrees(weather.temperature), 5, ui.WHITE)
  ui.write(120, 178, words(weather.code), 2, ui.WHITE)
  ui.label(198, string.upper(saved.place and saved.place.name or ""), ui.LIGHT)
end

-- A dial: a track, filled as far as part (0 to 1), with the value and its name inside.
local function dial(x, y, part, name, color)
  ui.arc(x, y, 31, 4, -135, 135, ui.mix(skyAt(y), ui.WHITE, 0.18))
  part = math.max(0, math.min(1, part))
  if part > 0 then ui.arc(x, y, 31, 4, -135, -135 + 270 * part, color) end
  ui.write(x, y + 17, name, 1, ui.LIGHT)
end

-- Page 2. Four dials: feels like, humidity, chance of rain and wind, and the UV under them.
local function drawDetails()
  local today = weather.days[1] or {}
  local feels = degrees(weather.feels)
  dial(80, 96, (weather.feels + 10) / 50, "FEELS", ui.mix(COOL, WARM, (weather.feels + 5) / 40))
  degreeText(80, 92, feels, 2, ui.WHITE)

  local humidity = math.floor(weather.humidity + 0.5)
  dial(160, 96, humidity / 100, "HUMID", DROP)
  ui.write(160, 92, humidity .. "%", 2, ui.WHITE)

  local rain = today.rain and math.floor(today.rain + 0.5)
  dial(80, 166, (rain or 0) / 100, "RAIN", DROP)
  ui.write(80, 162, rain and rain .. "%" or "-", 2, ui.WHITE)

  local wind = math.floor(weather.wind + 0.5)
  dial(160, 166, wind / 60, "KM/H", ui.LIGHT)
  ui.write(160, 162, tostring(wind), 2, ui.WHITE)

  local uv = today.uv and math.floor(today.uv + 0.5)
  if uv then
    local word, color = "LOW", UV_LOW
    if uv >= 8 then word, color = "VERY HIGH", UV_TOP elseif uv >= 6 then word, color = "HIGH", UV_HIGH
    elseif uv >= 3 then word, color = "MODERATE", UV_MID end
    ui.label(212, "UV " .. uv .. "  " .. word, color)
  end
end

-- Page 3. A row for today and each of the next three days: the day, its weather, and a bar from
-- its low to its high, all on one scale so the days can be compared at a glance.
local function drawDays()
  local lo, hi
  for i = 1, 4 do
    local day = weather.days[i]
    if day then lo, hi = math.min(lo or day.low, day.low), math.max(hi or day.high, day.high) end
  end
  if not lo then
    ui.text(120, "No forecast", ui.LIGHT)
    return
  end
  local span = math.max(1, hi - lo)
  local left, right = 124, 170   -- the bars
  for i = 1, 4 do
    local day = weather.days[i]
    if day then
      local y = 70 + (i - 1) * 37
      ui.write(46, y, i == 1 and "Today" or weekday(day.date), 1, i == 1 and ui.WHITE or ui.LIGHT)
      icon(kind(day.code), true, 80, y - 2, 0.36)
      ui.write(104, y, tostring(degrees(day.low)), 2, ui.mix(COOL, ui.WHITE, 0.4))
      ui.stroke(left, y, right, y, 6, ui.mix(skyAt(y), ui.WHITE, 0.14))
      local x1 = left + (day.low - lo) / span * (right - left)
      local x2 = left + (day.high - lo) / span * (right - left)
      ui.stroke(x1, y, math.max(x1 + 0.5, x2), y, 6, ui.mix(COOL, WARM, (day.high - lo) / span))
      ui.write(190, y, tostring(degrees(day.high)), 2, ui.WHITE)
    end
  end
end

-- ---------- The sun ----------

local function minutes(text)  -- "2026-11-30T05:41" to minutes since midnight
  if type(text) ~= "string" then return nil end
  local h, m = text:match("T(%d+):(%d+)")   -- two values: kept apart from "and", which would drop one
  if not h then return nil end
  return tonumber(h) * 60 + tonumber(m)
end

local function clockText(mins)
  mins = math.floor(mins) % 1440
  return string.format("%02d:%02d", mins // 60, mins % 60)
end

local function lengthText(mins)
  mins = math.floor(mins + 0.5)
  if mins < 60 then return mins .. "m" end
  return (mins // 60) .. "h " .. (mins % 60) .. "m"
end

-- The sun's path from sunrise to sunset over a horizon, and where it is now.
local function drawSun()
  local today = weather.days[1] or {}
  local rise, set, nowAt = minutes(today.rise), minutes(today.set), minutes(weather.time)
  if not (rise and set and nowAt) then
    ui.text(120, "No sun times", ui.LIGHT)
    return
  end
  nowAt = (nowAt + (system.millis() - weather.at) / 60000) % 1440
  local cx, cy, r = 120, 158, 82
  local p = (nowAt - rise) / math.max(1, set - rise)
  local up = p >= 0 and p <= 1
  local track = ui.mix(skyAt(cy), ui.WHITE, 0.2)
  ui.arc(cx, cy, r, 2, -90, 90, track)
  ui.stroke(cx - r - 14, cy, cx + r + 14, cy, 1.5, ui.mix(skyAt(cy), ui.WHITE, 0.4))
  if up then
    local angle = -90 + 180 * p
    if p > 0.01 then ui.arc(cx, cy, r, 3, -90, angle, SUNGLOW) end
    local sx, sy = ui.at(angle, r - 1, cx, cy)
    ui.circle(sx, sy, 13, ui.mix(skyAt(sy), SUNGLOW, 0.35))
    ui.circle(sx, sy, 8, SUN)
    ui.label(108, "DAYLIGHT LEFT", ui.LIGHT)
    ui.write(120, 132, lengthText(set - nowAt), 3, ui.WHITE)
  else
    moon(cx, 88, 0.6)
    local nextRise = minutes((weather.days[2] or {}).rise) or rise
    local wait = nowAt < rise and rise - nowAt or 1440 - nowAt + nextRise
    ui.label(108, "SUNRISE IN", ui.LIGHT)
    ui.write(120, 132, lengthText(wait), 3, ui.WHITE)
  end
  ui.write(cx - r + 6, cy + 16, clockText(rise), 1, SUN)
  ui.write(cx + r - 6, cy + 16, clockText(set), 1, SUNGLOW)
  ui.label(196, "DAY " .. string.upper(lengthText(set - rise)), ui.GREY)
end

function draw()
  if not weather then
    drawMessage()
    return
  end
  local what = kind(weather.code)
  if what == "storm" then  -- now and then the sky lights up
    if flash > 0 then flash = flash - 1 elseif math.random() < 0.01 then flash = 6 end
  end
  drawSky(what, weather.day, flash > 0 and (flash % 2 == 0 and 0.5 or 0.15) or 0)
  if page == 1 then
    drawNow(what)
  elseif page == 2 then
    drawDetails()
  elseif page == 3 then
    drawDays()
  else
    drawSun()
  end
  dots()
end

-- ---------- From page.html ----------

function message(name, value)
  if name == "city" and type(value) == "string" then
    local city = value:gsub("^%s+", ""):gsub("%s+$", "")
    if #city > 0 and #city <= 40 then
      saved.city, saved.place = city, nil
      weather, problem, page = nil, nil, 1
      ignore = asking ~= nil
      after(0)
    end
  elseif name == "unit" and (value == "C" or value == "F") then
    saved.unit = value
  end
  return {
    wifi = internet.connected(),
    city = saved.city,
    place = saved.place and saved.place.name,
    unit = saved.unit,
    problem = problem,
    temperature = weather and degrees(weather.temperature),
    words = weather and words(weather.code),
  }
end
