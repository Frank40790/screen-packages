-- Dot Time: the little jelly creature from the Dot function, keeping the time.
--   The ring of small dots fills up as the minutes go by, and the twelve larger dots are the hours.
--   A bright crumb goes round as the seconds, and Dot's eyes follow it.
--   Each new minute it gives a little hop, and on the hour it jumps for joy.
--   At night it falls asleep, if that is chosen on the phone. Shake it and it gets dizzy.
--   Tap on it and it giggles. Tap anywhere else and it hops and looks there.
--   Tap it while it sleeps and it wakes up, surprised, for a few seconds.

local COLORS = {
  Green = { 127, 163, 91 }, White = { 230, 230, 230 }, Coral = { 255, 120, 90 }, Blue = { 90, 150, 255 },
  Gold = { 255, 196, 70 }, Violet = { 190, 120, 255 }, Pink = { 255, 130, 190 }, Teal = { 80, 220, 200 },
}
local COLOR_NAMES = { "Green", "White", "Coral", "Blue", "Gold", "Violet", "Pink", "Teal" }

saved.color = COLORS[saved.color] and saved.color or "Green"
saved.hours24 = saved.hours24 ~= false
saved.sleeps = saved.sleeps ~= false   -- asleep from 10 at night to 7 in the morning

local INK = ui.rgb(24, 26, 30)
local BLUSH = ui.rgb(255, 130, 150)
local HEART = ui.rgb(255, 90, 120)
local CRUMB = ui.rgb(255, 214, 120)
local TRACK = ui.rgb(34, 36, 42)

local CX, CY, R = 120, 100, 34   -- where Dot sits, and how big it is

local palette, paletteFor           -- the colours made from the chosen one, made again only when it changes
local function colors()
  if paletteFor ~= saved.color then
    paletteFor = saved.color
    local c = COLORS[saved.color]
    local body = ui.rgb(c[1], c[2], c[3])
    palette = {
      body = body,
      asleep = ui.mix(ui.BLACK, body, 0.55),
      shine = ui.mix(body, ui.WHITE, 0.45),
      lit = ui.mix(ui.BLACK, body, 0.85),
      dim = ui.mix(ui.BLACK, body, 0.35),
      shadow = ui.mix(ui.BLACK, body, 0.12),
    }
  end
  return palette
end

-- Worked out once: where each minute and hour dot goes.
local minuteSpots, hourSpots = {}, {}
for i = 0, 59 do
  local x, y = ui.at(i * 6, 110)
  minuteSpots[i] = { x, y }
end
for i = 0, 11 do
  local x, y = ui.at(i * 30, 97)
  hourSpots[i] = { x, y }
end

local last = system.millis()
local clock = 0
local lastMinute
local hopAt = -10       -- when the last hop began
local hopBig = false    -- a big hop, on the hour
local wobble = 0
local dizzy = 0         -- seconds left
local awake = 0         -- seconds left awake after a tap in the night
local surprised = 0     -- seconds of wide eyes
local giggle = 0        -- seconds of ^ ^
local lookAt, lookFor = nil, 0  -- where a tap was, and how long to keep looking there
local ripples = {}
local blinkIn, blinking = 3, 0
local bits = {}         -- hearts and z's floating away
local ax, ay, az

local function add(kind, x, y, vx, vy, life)
  if #bits < 24 then bits[#bits + 1] = { kind = kind, x = x, y = y, vx = vx, vy = vy, life = life, all = life } end
end

local function asleep(h)
  return saved.sleeps and dizzy <= 0 and awake <= 0 and (h >= 22 or h < 7)
end

-- A tap: on it, a giggle; elsewhere, a hop and a look. In the night it wakes it up for a while.
function tap(x, y)
  local h = time.clock()
  ripples[#ripples + 1] = { x = x, y = y, age = 0 }
  if #ripples > 4 then table.remove(ripples, 1) end
  if asleep(h) then
    awake, surprised = 8, 0.9
    wobble = 1
    return
  end
  hopAt, hopBig, wobble = clock, false, 1
  if (x - CX) ^ 2 + (y - CY) ^ 2 < (R * 1.3) ^ 2 then
    giggle = 1.3
    for _ = 1, 3 do add("heart", CX + math.random(-12, 12), CY - R * 0.6, math.random(-25, 25), -40 - math.random() * 30, 1.5) end
  else
    lookAt, lookFor = { x, y }, 1.6
  end
end

function update()
  local now = system.millis()
  local dt = math.max(0, math.min(0.1, (now - last) / 1000))
  last = now
  clock = clock + dt
  if clock > 100000 then clock, hopAt = 0, -10 end

  local h, m = time.clock()

  -- a hop each new minute, and a big one with hearts on the hour
  if lastMinute and m ~= lastMinute and not asleep(h) then
    hopAt, hopBig = clock, m == 0
    wobble = 1
    if m == 0 then
      for _ = 1, 6 do add("heart", CX + math.random(-20, 20), CY - R * 0.6, math.random(-30, 30), -40 - math.random() * 30, 1.8) end
    end
  end
  lastMinute = m

  -- a shake makes it dizzy, and wakes it up for a moment
  local x, y, z = motion.acceleration()
  if x then
    if ax and math.abs(x - ax) + math.abs(y - ay) + math.abs(z - az) > 1.4 then
      dizzy, wobble = 2.5, 1
    end
    ax, ay, az = x, y, z
  end
  dizzy = math.max(0, dizzy - dt)
  awake = math.max(0, awake - dt)
  surprised = math.max(0, surprised - dt)
  giggle = math.max(0, giggle - dt)
  lookFor = math.max(0, lookFor - dt)
  for i = #ripples, 1, -1 do
    ripples[i].age = ripples[i].age + dt
    if ripples[i].age > 0.6 then table.remove(ripples, i) end
  end
  wobble = math.max(0, wobble - dt * 0.8)

  blinkIn = blinkIn - dt
  if blinkIn <= 0 then blinking, blinkIn = 0.14, 2.5 + math.random() * 4 end
  blinking = math.max(0, blinking - dt)

  if asleep(h) and math.random() < dt * 0.6 then
    add("z", CX + R * 0.6, CY - R * 0.7, 10, -18, 2.4)
  end
  for i = #bits, 1, -1 do
    local b = bits[i]
    b.x, b.y, b.life = b.x + b.vx * dt, b.y + b.vy * dt, b.life - dt
    if b.life <= 0 then table.remove(bits, i) end
  end
end

-- ---------- Drawing ----------

local function drawHeart(x, y, s, color)
  ui.circle(x - 2.6 * s, y, 3 * s, color)
  ui.circle(x + 2.6 * s, y, 3 * s, color)
  ui.stroke(x - 4.6 * s, y + 1.5 * s, x, y + 6.5 * s, 3 * s, color)
  ui.stroke(x + 4.6 * s, y + 1.5 * s, x, y + 6.5 * s, 3 * s, color)
end

-- The ring: a dot for each minute gone by this hour, the hours, and the seconds crumb.
local function drawDial(p, h, m, sweep, sleeping)
  for i = 0, 59 do
    local spot = minuteSpots[i]
    if i % 5 ~= 0 then
      if i <= m then
        ui.circle(spot[1], spot[2], 2.2, sleeping and p.dim or p.lit)
      else
        ui.circle(spot[1], spot[2], 1.5, TRACK)
      end
    end
  end
  local hour = h % 12
  for i = 0, 11 do
    local spot = hourSpots[i]
    local minuteSpot = minuteSpots[i * 5]
    ui.circle(minuteSpot[1], minuteSpot[2], 3, i * 5 <= m and (sleeping and p.dim or p.lit) or TRACK)
    if i == hour then
      ui.circle(spot[1], spot[2], 5, sleeping and p.dim or p.body)
    else
      ui.circle(spot[1], spot[2], 2.5, ui.DIM)
    end
  end
  if not sleeping then
    local sx, sy = ui.at(sweep * 6, 110)
    ui.circle(sx, sy, 6, ui.mix(ui.BLACK, CRUMB, 0.3))
    ui.circle(sx, sy, 3.5, CRUMB)
    return sx, sy
  end
end

local function drawDot(p, lookX, lookY, sleeping, joy)
  -- the hop: up and down, with a squash as it lands
  local t = clock - hopAt
  local length = hopBig and 1.2 or 0.45
  local lift, squash = 0, 0
  if t < length then
    local k = t / length
    lift = math.sin(k * math.pi) * (hopBig and 26 or 9)
    squash = (k > 0.8) and (k - 0.8) / 0.2 * 0.12 or 0
  end
  local x, y = CX, CY - lift
  local breathe = sleeping and 0.04 * math.sin(clock * 1.6) or 0.015 * math.sin(clock * 3)
  local color = sleeping and p.asleep or p.body

  ui.circle(CX + 3, CY + R * 0.95, R * (0.75 - lift / 80), p.shadow)
  local bead = R * 0.36
  for i = 0, 15 do
    local a = i / 16 * 2 * math.pi
    local r = R * (1 + breathe + wobble * 0.1 * math.sin(3 * a + clock * 14))
    local sx = 1 + squash          -- wider and lower as it lands
    local sy = 1 - squash
    ui.circle(x + (r - bead) * math.cos(a) * sx, y + (r - bead) * math.sin(a) * sy, bead, color)
  end
  ui.circle(x, y, R * 0.8, color)
  ui.circle(x - R * 0.38, y - R * 0.42, R * 0.16, sleeping and p.asleep or p.shine)

  -- the face
  local ex, ey, er = R * 0.33, y - R * 0.12, R * 0.17
  local w = 2
  for side = -1, 1, 2 do
    local cx = x + side * ex
    if joy then
      ui.stroke(cx - er, ey + er * 0.3, cx, ey - er * 0.5, w, INK)
      ui.stroke(cx, ey - er * 0.5, cx + er, ey + er * 0.3, w, INK)
    elseif sleeping or blinking > 0 then
      ui.stroke(cx - er, ey, cx + er, ey, w, INK)
    elseif dizzy > 0 then
      ui.circle(cx, ey, er, ui.WHITE)
      local a = clock * 10 * side
      ui.circle(cx + math.cos(a) * er * 0.45, ey + math.sin(a) * er * 0.45, er * 0.5, INK)
    else
      local dx, dy = lookX - cx, lookY - ey
      local d = math.max(1, math.sqrt(dx * dx + dy * dy))
      local wide = surprised > 0
      ui.circle(cx, ey, er * (wide and 1.25 or 1), ui.WHITE)
      ui.circle(cx + dx / d * er * 0.45, ey + dy / d * er * 0.45, er * (wide and 0.4 or 0.55), INK)
    end
  end
  if joy then
    for side = -1, 1, 2 do ui.circle(x + side * R * 0.55, y + R * 0.12, R * 0.12, BLUSH) end
  end
  local my = y + R * 0.22
  if dizzy > 0 then
    ui.stroke(x - R * 0.15, my, x + R * 0.15, my + 2, w, INK)
  elseif surprised > 0 then
    ui.circle(x, my + 2, R * 0.1, INK)   -- a little "o"
  elseif not sleeping then
    ui.arc(x, my - R * 0.06, R * (joy and 0.24 or 0.18), w, 100, 260, INK)
  end
end

function draw()
  local p = colors()
  local h, m, s, ms = time.clock()
  local sleeping = asleep(h)
  local sweep = s + (ms or 0) / 1000
  local joy = not sleeping and dizzy <= 0 and surprised <= 0
    and (giggle > 0 or (lookFor <= 0 and clock - hopAt < (hopBig and 2 or 0.6)))

  local sx, sy = drawDial(p, h, m, sweep, sleeping)
  for _, r in ipairs(ripples) do
    local k = r.age / 0.6
    ui.ring(r.x, r.y, 6 + 26 * k, 2, ui.mix(p.body, ui.BLACK, k))
  end
  local lx, ly = sx or CX, sy or CY + 60
  if lookFor > 0 then lx, ly = lookAt[1], lookAt[2] end
  drawDot(p, lx, ly, sleeping, joy)

  for _, b in ipairs(bits) do
    local fade = b.life / b.all
    if b.kind == "heart" then
      drawHeart(b.x, b.y, 0.8 + 0.4 * (1 - fade), ui.mix(ui.BLACK, HEART, fade))
    else
      ui.write(b.x, b.y, "z", fade > 0.5 and 2 or 1, ui.mix(ui.BLACK, ui.GREY, fade))
    end
  end

  local shown = saved.hours24 and string.format("%02d:%02d", h, m) or string.format("%d:%02d", (h + 11) % 12 + 1, m)
  ui.write(120, 168, shown, 4, sleeping and ui.GREY or ui.WHITE)
  if time.valid() then
    ui.label(196, string.upper(time.format("%a %d %b")), ui.GREY)
  end
end

-- ---------- The phone ----------

function web()
  return {
    { "Colour", id = "color", choice = saved.color, options = COLOR_NAMES },
    { "24-hour time", id = "hours24", switch = saved.hours24 },
    { "Sleeps at night", id = "sleeps", switch = saved.sleeps },
  }
end

function message(name, value)
  if name == "color" and COLORS[value] then
    saved.color = value
  elseif name == "hours24" then
    saved.hours24 = value == true
  elseif name == "sleeps" then
    saved.sleeps = value == true
  end
end
