-- Sprout Farm: a little idle farm. Crops grow in real time, even while it is closed.
--   Tap an empty plot      plant the seed shown in the middle (it costs a few coins)
--   Tap a ripe crop        harvest it for coins
--   Tap a growing crop     how long it has left
--   Tap the seed           the next seed you have
--   Hold                   harvest everything ripe, and plant every empty plot
--   Swipe left or right    the garden, or the shop
-- In the shop: more plots, a watering can (faster growth), rich soil (better prices), a busy bee
-- that harvests and replants for you, and new seeds, which come with the days.
-- A day is eight minutes. Starberries sell for double at night. Catch the golden butterfly.
-- The indicator light glows green while something is ripe.

local DAY = 480                  -- seconds in a day
local AWAY_MAX = 12 * 3600       -- at most this much time away is counted
local SKY_BANDS = 38             -- 4 pixels each, down behind the hill

-- ---------- Crops ----------

local CROPS = {
  { name = "Radish", grow = 20, cost = 2, sell = 5, day = 1, unlock = 0, fruit = { 222, 70, 122 } },
  { name = "Carrot", grow = 60, cost = 5, sell = 14, day = 1, unlock = 30, fruit = { 250, 140, 40 } },
  { name = "Tomato", grow = 180, cost = 15, sell = 48, day = 2, unlock = 150, fruit = { 232, 56, 44 } },
  { name = "Pumpkin", grow = 600, cost = 50, sell = 190, day = 4, unlock = 700, fruit = { 240, 130, 30 } },
  { name = "Sunflower", grow = 1800, cost = 150, sell = 700, day = 7, unlock = 3000, fruit = { 255, 206, 50 } },
  { name = "Starberry", grow = 7200, cost = 500, sell = 3200, day = 12, unlock = 15000, fruit = { 150, 230, 255 }, night = true },
}
for _, c in ipairs(CROPS) do c.color = ui.rgb(c.fruit[1], c.fruit[2], c.fruit[3]) end

-- ---------- What is kept ----------

local function number(v, default, low, high)
  if type(v) ~= "number" then return default end
  return math.max(low, math.min(high, math.floor(v)))
end

saved.coins = number(saved.coins, 10, 0, 2000000000)
saved.plotCount = number(saved.plotCount, 3, 3, 6)
saved.water = number(saved.water, 0, 0, 5)
saved.soil = number(saved.soil, 0, 0, 5)
saved.seeds = number(saved.seeds, 1, 1, #CROPS)
saved.seed = number(saved.seed, 1, 1, saved.seeds)
saved.harvested = number(saved.harvested, 0, 0, 2000000000)
saved.bee = saved.bee == true
if type(saved.plots) ~= "table" then saved.plots = {} end
for i = 1, 6 do
  local p = saved.plots[i]
  if type(p) ~= "table" or type(p.c) ~= "number" or type(p.t) ~= "number" then saved.plots[i] = { c = 0, t = 0 } end
end

-- ---------- Time ----------
-- Whole seconds since the start of 2026, from the hub's clock, kept as whole numbers: decimals
-- here have only about 7 digits, too few for times this big.

local function epoch()
  if not time.valid() then return nil end
  local y, mo, d = time.date()
  local h, mi, s = time.clock()
  y, mo, d = math.floor(y), math.floor(mo), math.floor(d)
  h, mi, s = math.floor(h), math.floor(mi), math.floor(s)
  if mo <= 2 then y = y - 1 end
  local era = y // 400
  local yoe = y - era * 400
  local doy = (153 * ((mo + 9) % 12) + 2) // 5 + d - 1
  local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
  local days = era * 146097 + doe - 719468 - 20454
  return days * 86400 + h * 3600 + mi * 60 + s
end

local openMillis = system.millis()
local openEpoch = epoch() or (type(saved.at) == "number" and math.floor(saved.at) or 0)
local nowI, frac = openEpoch, 0  -- now, in whole seconds, and the part of a second
saved.start = type(saved.start) == "number" and math.floor(saved.start) or openEpoch
if saved.start > openEpoch then saved.start = openEpoch end  -- the clock was set back

local function age(t) return math.max(0, (nowI - t) + frac) end

local function growTime(c) return CROPS[c].grow / (1 + 0.25 * saved.water) end

local function dayNumber() return (nowI - saved.start) // DAY + 1 end

local function phase() return (((nowI - saved.start) % DAY) + frac) / DAY end

local function isNight()
  local p = phase()
  return p >= 0.68 and p < 0.97
end

local function value(c, night)
  local v = math.floor(CROPS[c].sell * (1 + 0.25 * saved.soil))
  if CROPS[c].night and night then v = v * 2 end
  return v
end

local function ripe(plot) return plot.c > 0 and age(plot.t) >= growTime(plot.c) end

-- ---------- While it was closed ----------

local away         -- { seconds, coins, ripe } for the welcome back card, or nil
do
  local last = type(saved.at) == "number" and math.floor(saved.at) or nil
  if last and epoch() and openEpoch - last > 60 then
    local gone, gained = openEpoch - last, 0
    if saved.bee then  -- the bee kept harvesting and replanting
      for i = 1, saved.plotCount do
        local plot = saved.plots[i]
        if plot.c > 0 then
          local g = growTime(plot.c)
          local cycles = math.floor(math.min(openEpoch - plot.t, AWAY_MAX) / g)
          if cycles > 0 then
            gained = gained + cycles * (value(plot.c, false) - CROPS[plot.c].cost)
            saved.harvested = saved.harvested + cycles
            plot.t = math.max(plot.t + math.floor(cycles * g), openEpoch - AWAY_MAX)
          end
        end
      end
      saved.coins = math.min(2000000000, saved.coins + gained)
    end
    local ready = 0
    for i = 1, saved.plotCount do if ripe(saved.plots[i]) then ready = ready + 1 end end
    if gained > 0 or ready > 0 then away = { gone, gained, ready } end
  end
end
saved.at = openEpoch

-- ---------- The shop ----------

local PLOT_COST = { [4] = 40, [5] = 200, [6] = 900 }
local function waterCost() return math.floor(50 * 3 ^ saved.water) end
local function soilCost() return math.floor(80 * 3 ^ saved.soil) end
local BEE_COST, BEE_DAY = 400, 3

-- Each row: what it is, what it costs, whether it can be bought, and what buying does.
local function shopRows()
  local rows = {}
  local day = dayNumber()
  local nextPlot = saved.plotCount + 1
  rows[#rows + 1] = { kind = "plot", name = "Plot " .. math.min(6, nextPlot) .. "/6",
    cost = PLOT_COST[nextPlot], done = nextPlot > 6 }
  rows[#rows + 1] = { kind = "water", name = "Watering can " .. saved.water,
    cost = saved.water < 5 and waterCost() or nil, done = saved.water >= 5 }
  rows[#rows + 1] = { kind = "soil", name = "Rich soil " .. saved.soil,
    cost = saved.soil < 5 and soilCost() or nil, done = saved.soil >= 5 }
  rows[#rows + 1] = { kind = "bee", name = "Busy bee", cost = BEE_COST, done = saved.bee,
    locked = day < BEE_DAY and BEE_DAY or nil }
  local k = saved.seeds + 1
  if CROPS[k] then
    rows[#rows + 1] = { kind = "seed", crop = k, name = CROPS[k].name .. " seeds", cost = CROPS[k].unlock,
      locked = day < CROPS[k].day and CROPS[k].day or nil }
  else
    rows[#rows + 1] = { kind = "seed", crop = #CROPS, name = "All seeds", done = true }
  end
  return rows
end

-- ---------- The moment ----------

local page = 1                  -- 1 the garden, 2 the shop
local clock = 0
local last = openMillis
local savedAt = 0
local note, noteFor = nil, 0
local pops = {}                 -- "+12" rising from a harvest
local bee = { x = 120, y = 110, target = nil }
local fly = { wait = 60 }       -- the golden butterfly
local confirmReset = 0
local lit = 0                   -- the shop row just tapped, and for how long
local litFor = 0

local PLOT_SPOTS = { { 120, 148 }, { 76, 148 }, { 164, 148 }, { 120, 190 }, { 76, 190 }, { 164, 190 } }

local function say(text)
  note, noteFor = text, 1.6
end

local function short(n)
  if n >= 1000000 then return string.format("%.1fM", n / 1000000) end
  if n >= 10000 then return string.format("%.1fK", n / 1000) end
  return tostring(math.floor(n))
end

local function duration(seconds)
  seconds = math.max(0, math.floor(seconds + 0.5))
  if seconds < 60 then return seconds .. "s" end
  if seconds < 3600 then return (seconds // 60) .. "m " .. (seconds % 60) .. "s" end
  return (seconds // 3600) .. "h " .. (seconds % 3600 // 60) .. "m"
end

local function pop(text, x, y, color)
  if #pops >= 10 then table.remove(pops, 1) end
  pops[#pops + 1] = { text = text, x = x, y = y, life = 1.2, color = color }
end

local GOLD = ui.rgb(255, 205, 70)

local function growing()
  for i = 1, saved.plotCount do if saved.plots[i].c > 0 then return true end end
  return false
end

local function plant(i, c)
  local cost = CROPS[c].cost
  -- never stuck: with no coins and nothing growing, a radish is free
  if saved.coins < CROPS[1].cost and c == 1 and not growing() then cost = 0 end
  if saved.coins < cost then return false end
  saved.coins = saved.coins - cost
  saved.plots[i] = { c = c, t = nowI }
  if cost > 0 then pop("-" .. cost, PLOT_SPOTS[i][1], PLOT_SPOTS[i][2] - 16, ui.LIGHT) end
  return true
end

local function harvest(i, replant)
  local plot = saved.plots[i]
  local c = plot.c
  local v = value(c, isNight())
  saved.coins = math.min(2000000000, saved.coins + v)
  saved.harvested = saved.harvested + 1
  saved.plots[i] = { c = 0, t = 0 }
  pop("+" .. v, PLOT_SPOTS[i][1], PLOT_SPOTS[i][2] - 22, GOLD)
  if replant then plant(i, c) end
end

local function buy(row)
  if row.done then say("All done") return end
  if row.locked then say("Comes on day " .. row.locked) return end
  if saved.coins < row.cost then say("Need " .. short(row.cost - saved.coins) .. " more") return end
  saved.coins = saved.coins - row.cost
  if row.kind == "plot" then
    saved.plotCount = saved.plotCount + 1
  elseif row.kind == "water" then
    saved.water = saved.water + 1
  elseif row.kind == "soil" then
    saved.soil = saved.soil + 1
  elseif row.kind == "bee" then
    saved.bee = true
  else
    saved.seeds = row.crop
    saved.seed = row.crop
  end
  say("Bought!")
end

-- ---------- Touch ----------

local ROW_Y = { 82, 110, 138, 166, 194 }

function tap(x, y)
  if away then away = nil return end
  if page == 2 then
    for i, row in ipairs(shopRows()) do
      if math.abs(y - ROW_Y[i]) < 14 and math.abs(x - 120) < 96 then
        lit, litFor = i, 0.25
        buy(row)
        return
      end
    end
    return
  end
  -- the butterfly
  if fly.x and (x - fly.x) ^ 2 + (y - fly.y) ^ 2 < 22 ^ 2 then
    local bonus = 10 * dayNumber()
    saved.coins = saved.coins + bonus
    pop("+" .. bonus, fly.x, fly.y - 10, GOLD)
    say("Lucky!")
    fly = { wait = 90 + math.random() * 60 }
    return
  end
  -- the seed
  if math.abs(y - 100) < 15 and math.abs(x - 120) < 64 then
    saved.seed = saved.seed % saved.seeds + 1
    return
  end
  for i = 1, 6 do
    local spot = PLOT_SPOTS[i]
    if (x - spot[1]) ^ 2 + (y - spot[2]) ^ 2 < 24 ^ 2 then
      if i > saved.plotCount then
        say("More plots in the shop")
      else
        local plot = saved.plots[i]
        if plot.c == 0 then
          if not plant(i, saved.seed) then say("Need " .. CROPS[saved.seed].cost .. " coins") end
        elseif ripe(plot) then
          harvest(i, false)
        else
          say(CROPS[plot.c].name .. "  " .. duration(growTime(plot.c) - age(plot.t)))
        end
      end
      return
    end
  end
end

function hold(x, y)
  if page ~= 1 then return end
  local got, planted = 0, 0
  for i = 1, saved.plotCount do
    local plot = saved.plots[i]
    if ripe(plot) then
      harvest(i, false)
      got = got + 1
    end
    if saved.plots[i].c == 0 and plant(i, saved.seed) then planted = planted + 1 end
  end
  if got + planted == 0 then say("Nothing to do yet") end
end

function swipe(direction)
  if away then away = nil return end
  if direction == "left" then page = 2 elseif direction == "right" then page = 1 end
end

-- ---------- Each frame ----------

local function updateBee(dt)
  if not saved.bee then return end
  local t = bee.target
  if t and not ripe(saved.plots[t]) then t = nil end
  if not t then
    for i = 1, saved.plotCount do
      if ripe(saved.plots[i]) then
        t = i
        break
      end
    end
  end
  bee.target = t
  local tx, ty
  if t then
    tx, ty = PLOT_SPOTS[t][1], PLOT_SPOTS[t][2] - 14
  else
    tx, ty = 120 + 46 * math.sin(clock * 0.5), 122 + 6 * math.sin(clock * 1.7)
  end
  local dx, dy = tx - bee.x, ty - bee.y
  local d = math.sqrt(dx * dx + dy * dy)
  local step = math.min(d, 70 * dt)
  if d > 0.01 then bee.x, bee.y = bee.x + dx / d * step, bee.y + dy / d * step end
  if t and d < 4 then
    harvest(t, true)
    bee.target = nil
  end
end

local function updateFly(dt)
  if not fly.x then
    fly.wait = fly.wait - dt
    if fly.wait <= 0 and page == 1 then
      local fromLeft = math.random() < 0.5
      fly = { x = fromLeft and -10 or 250, y = 80 + math.random() * 30, way = fromLeft and 1 or -1, t = 0 }
    end
    return
  end
  fly.t = fly.t + dt
  fly.x = fly.x + fly.way * 28 * dt
  fly.y = fly.y + math.sin(fly.t * 2.2) * 18 * dt
  if fly.x < -20 or fly.x > 260 then fly = { wait = 90 + math.random() * 60 } end
end

local function updateLight()
  local any = false
  for i = 1, saved.plotCount do
    if ripe(saved.plots[i]) then
      any = true
      break
    end
  end
  if any then
    local w = 0.08 + 0.22 * (0.5 + 0.5 * math.sin(clock * 2.2))
    led.set(60 * w, 255 * w, 80 * w)
  else
    led.set(0, 0, 0)
  end
end

function update()
  local now = system.millis()
  local dt = math.max(0, math.min(0.1, (now - last) / 1000))
  last = now
  clock = clock + dt
  if clock > 100000 then clock = 0 end
  local ms = now - openMillis
  nowI, frac = openEpoch + ms // 1000, (ms % 1000) / 1000

  noteFor = math.max(0, noteFor - dt)
  litFor = math.max(0, litFor - dt)
  confirmReset = math.max(0, confirmReset - dt)
  for i = #pops, 1, -1 do
    local p = pops[i]
    p.y, p.life = p.y - 18 * dt, p.life - dt
    if p.life <= 0 then table.remove(pops, i) end
  end
  updateBee(dt)
  updateFly(dt)
  updateLight()

  if clock - savedAt > 5 or clock < savedAt then
    savedAt = clock
    saved.at = nowI
  end
end

-- ---------- The sky ----------
-- Key moments of the day, each with the colour at the top of the sky and at the horizon, and how
-- light it is. Between them the colours ease slowly, so the sky never jumps.

local KEYS = {
  { 0.00, { 74, 84, 156 }, { 250, 172, 140 }, 0.6 },   -- dawn
  { 0.10, { 86, 156, 232 }, { 196, 228, 250 }, 1.0 },  -- morning
  { 0.50, { 70, 140, 228 }, { 182, 220, 250 }, 1.0 },  -- afternoon
  { 0.62, { 92, 72, 150 }, { 255, 152, 100 }, 0.65 },  -- sunset
  { 0.72, { 14, 18, 46 }, { 42, 42, 92 }, 0.22 },      -- night
  { 0.92, { 12, 16, 42 }, { 38, 40, 88 }, 0.2 },
  { 1.00, { 74, 84, 156 }, { 250, 172, 140 }, 0.6 },   -- dawn again
}

local function ease(k) return k * k * (3 - 2 * k) end

local function skyNow(p)
  for i = 1, #KEYS - 1 do
    local a, b = KEYS[i], KEYS[i + 1]
    if p >= a[1] and p <= b[1] then
      local k = ease((p - a[1]) / (b[1] - a[1]))
      local function lerp(x, y) return x + (y - x) * k end
      local top = ui.rgb(lerp(a[2][1], b[2][1]), lerp(a[2][2], b[2][2]), lerp(a[2][3], b[2][3]))
      local low = ui.rgb(lerp(a[3][1], b[3][1]), lerp(a[3][2], b[3][2]), lerp(a[3][3], b[3][3]))
      return top, low, lerp(a[4], b[4])
    end
  end
  return ui.BLACK, ui.BLACK, 0.2
end

local GRASS_DAY, GRASS_NIGHT = ui.rgb(118, 190, 96), ui.rgb(34, 62, 58)
local FAR_DAY, FAR_NIGHT = ui.rgb(150, 206, 120), ui.rgb(44, 74, 70)
local SOIL_DAY, SOIL_NIGHT = ui.rgb(122, 84, 54), ui.rgb(56, 42, 38)
local SOIL_EDGE_DAY, SOIL_EDGE_NIGHT = ui.rgb(92, 60, 38), ui.rgb(40, 30, 28)
local SUN, MOON = ui.rgb(255, 226, 130), ui.rgb(236, 236, 220)
local CLOUD = ui.WHITE
local LEAF, LEAF_DARK = ui.rgb(84, 176, 74), ui.rgb(56, 132, 60)
local STEM = ui.rgb(70, 150, 64)
local SEED = ui.rgb(210, 180, 120)
local PILL = ui.rgb(20, 24, 34)

local stars = {}
for i = 1, 16 do stars[i] = { math.random(24, 216), math.random(52, 118), math.random() * 6 } end

local band = {}
local light = 1

local function drawSky(p)
  local top, low, l = skyNow(p)
  light = l
  for i = 0, SKY_BANDS - 1 do
    band[i] = ui.mix(top, low, i / (SKY_BANDS - 1))
    ui.rect(0, i * 4, 240, 4, band[i])
  end
  -- stars, as the light goes
  local dark = math.max(0, math.min(1, (0.6 - light) / 0.35))
  if dark > 0.02 then
    for _, s in ipairs(stars) do
      local tw = 0.5 + 0.5 * math.sin(clock * 2 + s[3])
      ui.circle(s[1], s[2], 1.2, ui.mix(band[s[2] // 4] or top, ui.WHITE, dark * (0.4 + 0.6 * tw)))
    end
  end
  -- the sun by day and the moon by night, rising from behind the hill
  local up, body
  if p < 0.66 then up, body = p / 0.66, SUN else up, body = (p - 0.66) / 0.34, MOON end
  local bx, by = ui.at(-78 + 156 * up, 98, 120, 150)
  local behind = band[math.max(0, math.min(SKY_BANDS - 1, by // 4))] or top
  ui.circle(bx, by, 16, ui.mix(behind, body, 0.25))
  ui.circle(bx, by, 10, body)
  if body == MOON then ui.circle(bx + 5, by - 3, 8, behind) end
  -- two clouds drifting, by day
  local day = math.max(0, math.min(1, (light - 0.4) / 0.5))
  if day > 0.05 then
    for k = 0, 1 do
      local cx = (clock * (5 + k * 3) + k * 140) % 300 - 30
      local cy = 70 + k * 22
      local color = ui.mix(band[cy // 4], CLOUD, 0.75 * day)
      ui.circle(cx, cy, 9, color)
      ui.circle(cx + 11, cy + 2, 7, color)
      ui.circle(cx - 11, cy + 3, 6, color)
    end
  end
end

local function drawHills()
  ui.circle(30, 330, 214, ui.mix(FAR_NIGHT, FAR_DAY, light))
  ui.circle(150, 362, 236, ui.mix(GRASS_NIGHT, GRASS_DAY, light))
end

-- ---------- Crops ----------

local function drawRipe(c, x, y)
  local fruit = CROPS[c].color
  if c == 1 then          -- radish
    ui.circle(x - 3, y - 12, 4, LEAF)
    ui.circle(x + 3, y - 13, 4, LEAF_DARK)
    ui.circle(x, y - 3, 7, fruit)
    ui.circle(x - 2, y - 5, 2, ui.mix(fruit, ui.WHITE, 0.6))
  elseif c == 2 then      -- carrot
    for k = -1, 1 do ui.stroke(x, y - 4, x + k * 5, y - 16 + math.abs(k) * 2, 2.5, LEAF) end
    ui.stroke(x, y - 4, x, y + 5, 8, fruit)
    ui.stroke(x, y + 5, x, y + 9, 4, fruit)
  elseif c == 3 then      -- tomato
    ui.circle(x, y - 7, 10, LEAF_DARK)
    ui.circle(x - 5, y - 6, 4.5, fruit)
    ui.circle(x + 5, y - 3, 4.5, fruit)
    ui.circle(x + 1, y - 12, 4.5, fruit)
  elseif c == 4 then      -- pumpkin
    ui.circle(x - 8, y - 11, 4, LEAF)
    ui.circle(x, y - 4, 11, fruit)
    ui.ring(x, y - 4, 6, 1.5, ui.mix(fruit, ui.BLACK, 0.25))
    ui.stroke(x, y - 14, x + 3, y - 18, 3, STEM)
  elseif c == 5 then      -- sunflower
    ui.stroke(x, y, x, y - 20, 3, STEM)
    ui.circle(x + 5, y - 9, 4, LEAF)
    for k = 0, 7 do
      local px, py = ui.at(k * 45, 7, x, y - 25)
      ui.circle(px, py, 3.6, fruit)
    end
    ui.circle(x, y - 25, 4.5, ui.rgb(120, 76, 40))
  else                    -- starberry: it glows, more at night
    local glow = 0.25 + 0.4 * (1 - light)
    ui.circle(x, y - 7, 13, ui.mix(LEAF_DARK, fruit, glow * 0.6))
    ui.circle(x, y - 6, 9, ui.rgb(40, 110, 100))
    for k = 0, 2 do
      local px, py = ui.at(k * 120 + clock * 20, 5, x, y - 8)
      ui.circle(px, py, 5, ui.mix(fruit, ui.WHITE, glow))
    end
  end
end

-- A crop at x, y (the middle of its soil), p of the way grown.
local function drawCrop(c, x, y, p)
  if p < 0.2 then
    ui.circle(x, y, 2.5, SEED)
  elseif p < 0.55 then
    ui.stroke(x, y, x, y - 6, 2, STEM)
    ui.circle(x - 3, y - 7, 3, LEAF)
    ui.circle(x + 3, y - 8, 3, LEAF)
  elseif p < 1 then
    ui.stroke(x, y, x, y - 10, 2.5, STEM)
    ui.circle(x - 5, y - 10, 4.5, LEAF)
    ui.circle(x + 5, y - 11, 4.5, LEAF_DARK)
    ui.circle(x, y - 3, 3, CROPS[c].color)
  else
    drawRipe(c, x, y + math.sin(clock * 3 + x) * 1.2)
  end
end

local function drawPlots()
  local soil = ui.mix(SOIL_NIGHT, SOIL_DAY, light)
  local edge = ui.mix(SOIL_EDGE_NIGHT, SOIL_EDGE_DAY, light)
  local grass = ui.mix(GRASS_NIGHT, GRASS_DAY, light)
  for i = 1, 6 do
    local x, y = PLOT_SPOTS[i][1], PLOT_SPOTS[i][2]
    if i > saved.plotCount then  -- not bought yet
      ui.ring(x, y, 17, 1.5, ui.mix(grass, ui.WHITE, 0.25))
      ui.stroke(x - 5, y, x + 5, y, 2, ui.mix(grass, ui.WHITE, 0.35))
      ui.stroke(x, y - 5, x, y + 5, 2, ui.mix(grass, ui.WHITE, 0.35))
    else
      local plot = saved.plots[i]
      ui.circle(x, y, 18, edge)
      ui.circle(x, y, 15, soil)
      if plot.c > 0 then
        local p = age(plot.t) / growTime(plot.c)
        if p >= 1 then
          local glow = 0.5 + 0.5 * math.sin(clock * 3 + i)
          ui.ring(x, y, 22, 2, ui.mix(grass, GOLD, 0.5 + 0.5 * glow))
        else
          ui.arc(x, y, 22, 2, 0, 360 * p, ui.mix(grass, ui.WHITE, 0.6))
        end
        drawCrop(plot.c, x, y, p)
      end
    end
  end
end

local function drawBee()
  if not saved.bee then return end
  local x, y = bee.x, bee.y + math.sin(clock * 9) * 1.5
  local flap = 2 + 1.2 * math.sin(clock * 40)
  ui.circle(x - 2, y - 4, flap, ui.rgb(230, 240, 255))
  ui.circle(x + 2, y - 4, flap, ui.rgb(230, 240, 255))
  ui.circle(x, y, 4.5, ui.rgb(255, 200, 40))
  ui.stroke(x - 1, y - 4, x - 1, y + 4, 1.5, ui.rgb(40, 30, 20))
  ui.stroke(x + 2, y - 3.5, x + 2, y + 3.5, 1.5, ui.rgb(40, 30, 20))
end

local function drawFly()
  if not fly.x then return end
  local flap = math.abs(math.sin(fly.t * 12))
  ui.circle(fly.x - 4 * flap, fly.y - 2, 5 * (0.4 + 0.6 * flap), GOLD)
  ui.circle(fly.x + 4 * flap, fly.y - 2, 5 * (0.4 + 0.6 * flap), GOLD)
  ui.circle(fly.x, fly.y, 1.8, ui.rgb(90, 60, 20))
end

-- Text that starts at x, rather than centred on it.
local function writeFrom(x, y, text, size, color)
  local w = ui.measure(text, size)
  ui.write(x + w / 2, y, text, size, color)
end

local function writeTo(x, y, text, size, color)
  local w = ui.measure(text, size)
  ui.write(x - w / 2, y, text, size, color)
end

local function coin(x, y, r)
  ui.circle(x, y, r, GOLD)
  ui.circle(x - r * 0.3, y - r * 0.3, r * 0.35, ui.rgb(255, 236, 170))
end

-- The day and the coins, under the back arrow.
local function drawTop()
  writeFrom(44, 60, "DAY " .. dayNumber(), 1, ui.WHITE)
  coin(138, 60, 5)
  writeFrom(148, 60, short(saved.coins), 2, ui.WHITE)
end

local function drawSeed()
  local c = saved.seed
  ui.stroke(68, 100, 172, 100, 24, ui.mix(band[25] or PILL, PILL, 0.55))
  ui.circle(78, 100, 7, CROPS[c].color)
  writeFrom(92, 100, CROPS[c].name, 1, ui.WHITE)
  coin(160, 100, 3.5)
  writeTo(154, 100, tostring(CROPS[c].cost), 1, GOLD)
  if saved.seeds > 1 then  -- a hint that there are more
    ui.circle(180, 100, 1.5, ui.LIGHT)
    ui.circle(186, 100, 1.5, ui.LIGHT)
  end
end

local function drawNote()
  if noteFor <= 0 then return end
  local fade = math.min(1, noteFor * 3)
  ui.write(121, 123, note, 1, ui.BLACK)  -- a shadow, so it reads on any sky
  ui.write(120, 122, note, 1, ui.mix(band[30] or ui.BLACK, ui.WHITE, fade))
end

local function drawPops()
  for _, p in ipairs(pops) do
    ui.write(p.x, p.y, p.text, 1, p.color)
  end
end

local function drawDots()
  for i = 1, 2 do ui.circle(114 + (i - 1) * 12, 226, 2.5, i == page and ui.WHITE or ui.mix(ui.BLACK, ui.WHITE, 0.4)) end
end

local ROW_ON, ROW_OFF = ui.rgb(36, 44, 58), ui.rgb(24, 28, 36)

local function rowIcon(row, x, y)
  if row.kind == "plot" then
    ui.circle(x, y, 8, SOIL_EDGE_DAY)
    ui.circle(x, y, 6, SOIL_DAY)
  elseif row.kind == "water" then
    ui.circle(x, y + 2, 6, ui.rgb(100, 170, 255))
    ui.stroke(x, y + 2, x, y - 7, 5, ui.rgb(100, 170, 255))
  elseif row.kind == "soil" then
    ui.circle(x, y, 7, SOIL_DAY)
    ui.circle(x + 3, y - 3, 2, GOLD)
  elseif row.kind == "bee" then
    ui.circle(x, y, 6, ui.rgb(255, 200, 40))
    ui.stroke(x - 1, y - 5, x - 1, y + 5, 1.5, ui.rgb(40, 30, 20))
    ui.circle(x - 3, y - 6, 2.5, ui.rgb(230, 240, 255))
  else
    ui.circle(x, y, 7, CROPS[row.crop].color)
  end
end

local ROW_LIT = ui.rgb(60, 72, 92)

-- The shop: a rounded row for each thing, as wide as the circle allows at its height.
local function drawShop()
  if noteFor > 0 then
    ui.label(60, note, ui.WHITE)
  else
    ui.label(60, "SHOP", ui.WHITE)
    coin(158, 60, 4)
    writeFrom(166, 60, short(saved.coins), 1, GOLD)
  end
  for i, row in ipairs(shopRows()) do
    local y = ROW_Y[i]
    local half = math.min(76, ui.width(y + 8) / 2 - 24)
    local x0, x1 = 120 - half, 120 + half
    local can = not row.done and not row.locked and row.cost and saved.coins >= row.cost
    ui.stroke(x0, y, x1, y, 24, (litFor > 0 and lit == i) and ROW_LIT or (can and ROW_ON or ROW_OFF))
    rowIcon(row, x0 + 1, y)
    writeFrom(x0 + 14, y, row.name, 1, (row.done or row.locked) and ui.GREY or ui.WHITE)
    if row.done then
      writeTo(x1 + 6, y, "DONE", 1, ui.GREY)
    elseif row.locked then
      writeTo(x1 + 6, y, "DAY " .. row.locked, 1, ui.GREY)
    else
      writeTo(x1 + 6, y, short(row.cost), 1, can and GOLD or ui.mix(GOLD, ui.BLACK, 0.45))
    end
  end
end

local function drawAway()
  ui.stroke(70, 120, 170, 120, 96, ui.rgb(20, 24, 34))
  ui.label(88, "WELCOME BACK", ui.LIGHT)
  ui.write(120, 106, "Away " .. duration(away[1]), 1, ui.WHITE)
  if away[2] > 0 then
    coin(98, 130, 6)
    writeFrom(108, 130, "+" .. short(away[2]), 2, GOLD)
  else
    ui.write(120, 130, away[3] .. " ripe", 2, GOLD)
  end
  ui.label(154, "TAP TO CARRY ON", ui.GREY)
end

function draw()
  local p = phase()
  drawSky(p)
  drawHills()
  if page == 1 then
    drawTop()
    drawSeed()
    drawPlots()
    drawBee()
    drawFly()
    drawPops()
    drawNote()
  else
    -- the shop sits on the same sky, over a dark panel
    ui.circle(120, 150, 100, ui.mix(ui.BLACK, band[30] or ui.BLACK, 0.25))
    drawShop()
  end
  if away then drawAway() end
  drawDots()
end

-- ---------- The phone ----------

function web()
  return {
    { "Coins", short(saved.coins) },
    { "Day", dayNumber() },
    { "Harvested", saved.harvested },
    { "Plots", saved.plotCount .. " of 6" },
    { "Watering can", "Level " .. saved.water },
    { "Rich soil", "Level " .. saved.soil },
    { "Busy bee", saved.bee and "Working" or "Not yet" },
    { confirmReset > 0 and "Tap again to start over" or "Start a new farm", button = true, id = "reset" },
  }
end

function message(name, value)
  if name == "reset" then
    if confirmReset > 0 then
      saved.coins, saved.plotCount, saved.water, saved.soil = 10, 3, 0, 0
      saved.seeds, saved.seed, saved.harvested, saved.bee = 1, 1, 0, false
      for i = 1, 6 do saved.plots[i] = { c = 0, t = 0 } end
      saved.start, saved.at = nowI, nowI
      away, page, confirmReset = nil, 1, 0
    else
      confirmReset = 5
    end
  end
end
