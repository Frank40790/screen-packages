-- How much goes through the hub's Wi-Fi. The ring is the last 56 seconds, newest on the right
-- of the back arrow. Tap for the next page.

local COUNT, DOTS = 56, 5
local GAP = math.rad(46)      -- left free for the back arrow
local DOWN, UP = ui.rgb(90, 190, 255), ui.rgb(255, 160, 70)
local FAINT = ui.rgb(36, 40, 48)

local page = 1                -- 1 Wi-Fi, 2 phones, 3 totals
local PATHS = { "wifi", "phones" }
local TITLES = { "WI-FI", "PHONES" }
local history = { wifi = {}, phones = {} }
local peak = { wifi = 0, phones = 0 }
local sampledAt = system.millis()

local spots = {}              -- where each dot of the ring is
for i = 1, COUNT do
  local angle = -math.pi / 2 + GAP / 2 + (2 * math.pi - GAP) * (i - 1) / (COUNT - 1)
  spots[i] = { x = math.cos(angle), y = math.sin(angle) }
end

-- Each dot is ten times the traffic of the one before, from 100 bytes a second.
local function dots(bytes)
  if bytes < 100 then return 0 end
  return math.min(DOTS, 1 + math.floor(math.log(bytes / 100, 10) + 0.001))
end

local function speedText(bytes)
  if bytes < 1000 then return string.format("%d B/s", bytes) end
  if bytes < 1000000 then return string.format(bytes < 10000 and "%.1f KB/s" or "%.0f KB/s", bytes / 1000) end
  return string.format("%.1f MB/s", bytes / 1000000)
end

local function sizeText(kb)
  if kb < 1024 then return kb .. " KB" end
  if kb < 1024 * 1024 then return string.format("%.1f MB", kb / 1024) end
  return string.format("%.2f GB", kb / 1024 / 1024)
end

function update()
  local now = system.millis()
  if now - sampledAt < 1000 then return end
  sampledAt = now - sampledAt > 3000 and now or sampledAt + 1000
  for _, path in ipairs(PATHS) do
    local down, up = network.speed(path)
    local list = history[path]
    table.insert(list, 1, { down = dots(down), up = dots(up) })
    list[COUNT + 1] = nil
    peak[path] = math.max(peak[path], down, up)
  end
end

function tap(x, y)
  page = page % 3 + 1
end

-- Down grows inwards from the edge, and up is the outermost dot.
local function drawRing(list)
  for i = 1, COUNT do
    local s, sample = spots[i], list[i]
    local down, up = sample and sample.down or 0, sample and sample.up or 0
    ui.circle(120 + s.x * 114, 120 + s.y * 114, 2, up > 0 and ui.mix(FAINT, UP, up / DOTS) or FAINT)
    for d = 1, down do
      local r = 108 - d * 5
      ui.circle(120 + s.x * r, 120 + s.y * r, 2, ui.mix(DOWN, ui.WHITE, d / DOTS * 0.5))
    end
  end
end

local function drawPath(path, title)
  drawRing(history[path])
  local down, up = network.speed(path)
  ui.label(72, title, ui.GREY)
  if path == "wifi" and not network.connected() then
    ui.heading(122, "No Wi-Fi", ui.WHITE)
    return
  elseif path == "phones" and network.joined() == 0 then
    ui.heading(122, "None joined", ui.WHITE)
    return
  end
  ui.heading(104, speedText(down), DOWN)
  ui.text(127, "down", ui.GREY)
  ui.text(151, speedText(up) .. "  up", UP)
  ui.label(174, path == "phones" and network.joined() .. " JOINED" or "PEAK " .. speedText(peak.wifi):upper(), ui.GREY)
end

function draw()
  if page < 3 then
    drawPath(PATHS[page], TITLES[page])
  else
    ui.label(60, "SINCE START", ui.GREY)
    local down, up = network.total("wifi")
    ui.text(88, "Wi-Fi down  " .. sizeText(down), DOWN)
    ui.text(112, "Wi-Fi up  " .. sizeText(up), UP)
    down, up = network.total("phones")
    ui.text(142, "Phones down  " .. sizeText(down), DOWN)
    ui.text(166, "Phones up  " .. sizeText(up), UP)
    ui.text(194, "Blocked  " .. network.blocked(), ui.GREY)
  end
  for i = 1, 3 do ui.circle(108 + (i - 1) * 12, page == 3 and 216 or 192, 2, i == page and ui.WHITE or ui.DARK) end
end

function web()
  local wifiDown, wifiUp = network.speed("wifi")
  local phonesDown, phonesUp = network.speed("phones")
  local totalDown, totalUp = network.total("wifi")
  local phonesTotalDown, phonesTotalUp = network.total("phones")
  return {
    { "Wi-Fi", network.connected() and "Connected" or "Not connected" },
    { "Wi-Fi down", speedText(wifiDown) },
    { "Wi-Fi up", speedText(wifiUp) },
    { "Wi-Fi total", sizeText(totalDown) .. " down, " .. sizeText(totalUp) .. " up" },
    { "Phones joined", network.joined() },
    { "Share internet", network.sharing() and "On" or "Off" },
    { "Phones down", speedText(phonesDown) },
    { "Phones up", speedText(phonesUp) },
    { "Phones total", sizeText(phonesTotalDown) .. " down, " .. sizeText(phonesTotalUp) .. " up" },
    { "Site lookups", network.lookups() },
    { "Blocked packets", network.blocked() },
  }
end
