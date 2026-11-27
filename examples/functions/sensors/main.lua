-- Shows the board's own sensors. Tap for the next one; the phone shows them all.

local page = 1
local x, y, z = 0, 0, 0
local celsius = 0
local signal

saved.unit = saved.unit or "C"  -- what is in saved is kept for next time

function update()
  local a, b, c = motion.acceleration()
  if a then x, y, z = a, b, c end
  celsius = system.temperature()
  signal = system.wifi()
end

local function nextPage()
  page = page % 3 + 1
end

function tap(x, y)
  nextPage()
end

local function degrees()
  return saved.unit == "F" and celsius * 9 / 5 + 32 or celsius
end

local function show(name, value, unit)
  ui.label(84, name, ui.GREY)
  ui.heading(124, value)
  ui.text(160, unit, ui.GREY)
end

-- The page on the phone: readings and controls.
function web()
  return {
    { "Motion", string.format("%.2f  %.2f  %.2f g", x, y, z) },
    { "Chip", string.format("%.1f °%s", degrees(), saved.unit) },
    { "Wi-Fi", signal and signal .. " dBm" or "Offline" },
    { "Temperature", choice = saved.unit, options = { "C", "F" }, id = "unit" },
    { "Next page", button = true, id = "next" },
  }
end

-- A control was used on the phone.
function message(name, value)
  if name == "unit" then
    saved.unit = value
  elseif name == "next" then
    nextPage()
  end
end

function draw()
  if page == 1 then
    show("MOTION", string.format("%.1f  %.1f  %.1f", x, y, z), "g")
  elseif page == 2 then
    show("CHIP", string.format("%.1f", degrees()), "degrees " .. saved.unit)
  else
    show("WI-FI", signal and tostring(signal) or "Offline", signal and "dBm" or "")
  end
  for i = 1, 3 do
    ui.circle(104 + i * 8, 200, 2, i == page and ui.WHITE or ui.DARK)
  end
end
