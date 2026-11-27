-- Tumbler: get a bead out of a vault of turning lock rings.
--   Hold the hub upright, like a steering wheel, and turn it. Real gravity rolls the bead.
--   Turn a ring's gap under the bead and it drops out into the next ring.
--   Out past the last ring, the vault is open: on to the next one, with more time.
--   Shake it to rattle the bead. Lay it down flat to pause.
-- Nothing is tapped while playing: the whole hub is the controller.
-- The indicator light warms as the bead gets out, clicks when it hits a wall hard,
-- and beats red when time is running out.

local CX, CY = 120, 128        -- the middle of the vault, a little low to keep clear of the back arrow
local CORE, OUTER = 20, 96     -- the radius of the innermost and the outermost ring
local BEAD = 5                 -- the bead's radius
local T = 1.5                  -- half a ring's thickness
local SPOKE = 1.5              -- half a spoke's thickness
local BOUNCE = 0.3             -- how much of its speed the bead keeps when it hits something
local DRAG = 1.6               -- how quickly the bead slows down, each second
local MAXV = 420               -- the bead's top speed, in pixels a second
local START, PER_VAULT, PER_GEM, BURN = 30, 12, 2, 5  -- seconds
local LOW = 8                  -- seconds left when the warning starts
local TAU = 2 * math.pi

-- What is kept. Check it, in case it is from another version or damaged.
if type(saved.axes) ~= "table" or #saved.axes ~= 3 then saved.axes = nil end
if saved.axes then
  for i = 1, 3 do
    if type(saved.axes[i]) ~= "number" then saved.axes = nil break end
  end
end
if type(saved.best) ~= "number" then saved.best = 0 end
if type(saved.runs) ~= "number" then saved.runs = 0 end
if type(saved.gravity) ~= "number" then saved.gravity = 5 end
if type(saved.mirror) ~= "boolean" then saved.mirror = false end

local BG = ui.rgb(6, 8, 14)
local VAULT = ui.rgb(16, 18, 30)
local BRASS = ui.rgb(214, 168, 82)
local SPOKES = ui.rgb(170, 126, 56)
local CORE_FILL = ui.rgb(34, 28, 22)
local SILVER = ui.rgb(226, 232, 245)
local GLOW = ui.rgb(110, 165, 255)
local GEM = ui.rgb(80, 232, 220)
local HOT = ui.rgb(255, 70, 40)
local TRACK = ui.rgb(34, 38, 50)
local RED = ui.rgb(255, 90, 70)

-- ---------- State ----------

local state = saved.axes and "title" or "flat"
local since, hold = 0, 0       -- seconds in this state; seconds a pose has been held
local last                     -- when update last ran
local clock = 0                -- seconds, for animation
local heard = false            -- the sensor has answered at least once

local ax, ay, az = 0, 0, 1     -- what the sensor says, in g
local shake = 0                -- how much that is changing, smoothed
local across = 0               -- how much of gravity lies across the screen, in g
local gx, gy = 0, 1            -- gravity across the screen, in g: to the right and down
local Dx, Dy, Rx, Ry = 0, -1, 1, 0  -- the screen's down and right, in the sensor's x and y
local flatSign = 1             -- learned while lying flat: which way the sensor's z points

local walls = {}               -- the rings, from the inside out
local level, points, vaults, timeLeft = 1, 0, 0, START
local bx, by, bvx, bvy = 0, 0, 0, 0   -- the bead, from the middle of the vault, and its speed
local impact, hitX, hitY = 0, 0, 0    -- the hardest knock in this frame, and where
local knockGlow = 0
local burnCool = 0             -- seconds before a hot ring can burn again
local note, noteFor, noteX, noteY, noteColor = nil, 0, 0, 0, ui.WHITE
local flash                    -- a short colour on the light: { r, g, b, seconds left, seconds in all }
local newBest = false

local trail = {}
for i = 1, 6 do trail[i] = { x = 0, y = 0 } end
local trailAt = 1
local sparks = {}
for i = 1, 8 do sparks[i] = { x = 0, y = 0, vx = 0, vy = 0, life = 0 } end
local sparkAt = 1

local function go(next)
  state = next
  since, hold = 0, 0
end

local function flashLight(r, g, b, seconds)
  flash = { r, g, b, seconds, seconds }
end

-- A few words that float up from the bead.
local function say(text, color)
  note, noteFor, noteColor = text, 1.2, color or ui.WHITE
  noteX = math.max(50, math.min(190, CX + bx))
  noteY = math.max(60, math.min(200, CY + by - 16))
end

local function wrap(a)  -- an angle between -pi and pi
  return (a + math.pi) % TAU - math.pi
end

-- ---------- Which way is down ----------

-- The sensor may be mounted any way round. Lying flat tells which side the screen faces;
-- held upright, gravity shows which way the screen's bottom is. Right follows from the two.
local function useAxes()
  local a = saved.axes
  Dx, Dy = a[1], a[2]
  Rx, Ry = -a[3] * Dy, a[3] * Dx
  if saved.mirror then Rx, Ry = -Rx, -Ry end
end
if saved.axes then useAxes() end

local function learnFlat()
  flatSign = az >= 0 and 1 or -1
  flashLight(60, 120, 255, 0.4)
  go("upright")
end

local function learnUpright()
  saved.axes = { -ax / across, -ay / across, flatSign }
  useAxes()
  flashLight(40, 255, 90, 0.6)
  go("title")
end

-- ---------- Building a vault ----------

local function clearOf(list, a, room)   -- a is at least room away from everything in list
  for _, item in ipairs(list) do
    if math.abs(wrap(a - item.c)) < item.hw + room then return false end
  end
  return true
end

local function spokesClear(w, a, room)
  for _, s in ipairs(w.spokes) do
    if math.abs(wrap(a - s)) < room then return false end
  end
  return true
end

-- Every ring has a way out. A spoke can block a channel, but only one per channel, so each
-- channel is one long corridor and every gap in it can be reached: no vault is impossible.
-- The spoke goes on the short way round, so the bead has to go the long way.
local function build()
  local n = math.min(5, 3 + (level - 1) // 2)
  local step = (OUTER - CORE) / (n - 1)
  walls = {}
  for k = 1, n do
    walls[k] = { r = CORE + (k - 1) * step, angle = math.random() * TAU, speed = 0,
                 gaps = {}, hazards = {}, spokes = {}, gems = {} }
  end

  local spokeChance = level < 2 and 0 or level < 4 and 0.6 or 0.85
  local out = math.random() * TAU        -- where this ring's way out is, on the screen
  for k = 1, n do
    local w = walls[k]
    local hw = (BEAD + 5) / w.r          -- a gap is 20 pixels along the ring
    if k > 1 then
      local inner = walls[k - 1]
      local spoke = math.random() < spokeChance
      local dir = math.random() < 0.5 and -1 or 1
      local apart = math.rad(spoke and math.random(110, 250) or math.random(30, 330))
      local from = out
      out = (out + dir * apart) % TAU
      if spoke then
        local nearIn = (BEAD + 5) / inner.r + 12 / inner.r   -- room to drop out beside it
        local nearOut = hw + 12 / w.r
        local room = TAU - apart - nearIn - nearOut
        if room > 0.1 then
          local s = from - dir * (nearIn + math.random() * room)
          w.spokes[1] = (s - w.angle) % TAU
        end
      end
    end
    w.gaps[1] = { c = (out - w.angle) % TAU, hw = hw }
  end

  -- Later vaults: a second gap here and there, which only leads out into the next ring.
  if level >= 4 then
    for k = 2, n do
      local w = walls[k]
      if math.random() < 0.35 then
        for _ = 1, 6 do
          local c = math.random() * TAU
          if clearOf(w.gaps, c, w.gaps[1].hw + 0.4) and spokesClear(w, c, w.gaps[1].hw + 0.3) then
            w.gaps[2] = { c = c, hw = w.gaps[1].hw }
            if w.gaps[2].c < w.gaps[1].c then w.gaps[1], w.gaps[2] = w.gaps[2], w.gaps[1] end
            break
          end
        end
      end
    end
  end

  -- From vault 3, rings turn by themselves.
  if level >= 3 then
    local chance = math.min(0.7, 0.1 * level)
    local top = math.min(40, 4 + 4 * level)
    for k = 1, n do
      if math.random() < chance then
        walls[k].speed = math.rad(math.random(8, top)) * (math.random() < 0.5 and -1 or 1)
      end
    end
  end

  -- From vault 5, some turning rings have a hot patch. Touching it costs time.
  if level >= 5 then
    for k = 2, n do
      local w = walls[k]
      if w.speed ~= 0 and math.random() < 0.5 then
        local hw = math.rad(math.random(9, 14))
        local c = (w.gaps[1].c + math.pi + (math.random() - 0.5) * 1.2) % TAU
        if clearOf(w.gaps, c, hw + 0.25) and spokesClear(w, c, hw + 0.2) then
          w.hazards[1] = { c = c, hw = hw }
        end
      end
    end
  end

  -- Gems lie along the rings, where the bead rolls. Each one gives time.
  for k = 2, n do
    local w = walls[k]
    if math.random() < 0.55 then
      for _ = 1, 6 do
        local a = math.random() * TAU
        if spokesClear(w, a, 0.4) and clearOf(w.gaps, a, 0.25) and clearOf(w.hazards, a, 0.3) then
          w.gems[1] = { a = a, taken = false }
          break
        end
      end
    end
  end

  bx, by, bvx, bvy = 0, 0, 0, 0
  for _, p in ipairs(trail) do p.x, p.y = 0, 0 end
end

-- ---------- The game ----------

local function start()
  level, points, vaults, timeLeft = 1, 0, 0, START
  burnCool, noteFor, newBest = 0, 0, false
  saved.runs = saved.runs + 1
  build()
  go("intro")
end

local function finish()
  timeLeft = 0
  newBest = points > saved.best
  if newBest then saved.best = points end
  flashLight(255, 30, 10, 1)
  go("over")
end

local function escape()
  vaults = vaults + 1
  points = points + 10
  timeLeft = timeLeft + PER_VAULT
  say("+" .. PER_VAULT .. "s", ui.GREEN)
  flashLight(40, 255, 90, 0.8)
  local r = math.max(1, math.sqrt(bx * bx + by * by))
  bvx, bvy = bx / r * 200, by / r * 200
  go("escape")
end

local function burn(nx, ny)
  if burnCool > 0 then return end
  burnCool = 1.2
  timeLeft = timeLeft - BURN
  bvx, bvy = bvx + nx * 160, bvy + ny * 160
  say("-" .. BURN .. "s", RED)
  flashLight(255, 40, 10, 0.6)
end

-- ---------- The bead's physics ----------

-- Move the bead out of something by depth, along nx, ny, and bounce it off.
-- wvx, wvy is how fast that thing is moving where it touches.
local function knock(nx, ny, depth, wvx, wvy)
  bx, by = bx + nx * depth, by + ny * depth
  local into = (bvx - wvx) * nx + (bvy - wvy) * ny
  if into < 0 then
    bvx = bvx - (1 + BOUNCE) * into * nx
    bvy = bvy - (1 + BOUNCE) * into * ny
    if -into > impact then impact, hitX, hitY = -into, bx - nx * BEAD, by - ny * BEAD end
  end
end

-- A rounded bar pointing out from the middle at angle a, from radius r1 to r2,
-- turning at speed radians a second. A bar with r1 == r2 is a round end of a ring.
local function bar(a, r1, r2, half, speed)
  local ux, uy = math.sin(a), -math.cos(a)
  local t = bx * ux + by * uy
  if t < r1 then t = r1 elseif t > r2 then t = r2 end
  local dx, dy = bx - t * ux, by - t * uy
  local reach = BEAD + half
  local d2 = dx * dx + dy * dy
  if d2 >= reach * reach then return end
  local d = math.sqrt(d2)
  local nx, ny
  if d > 0.001 then
    nx, ny = dx / d, dy / d
  else
    nx, ny, d = -uy, ux, 0
  end
  knock(nx, ny, reach - d, -speed * t * uy, speed * t * ux)
end

-- A ring: the bead bounces off it, unless it is over a gap, where only the gap's ends are in the way.
local function ring(w, r)
  local off = r - w.r
  local reach = BEAD + T
  if off >= reach or off <= -reach or r < 0.001 then return end
  local theta = math.atan(bx, -by)
  for _, g in ipairs(w.gaps) do
    if math.abs(wrap(theta - w.angle - g.c)) < g.hw then
      bar(w.angle + g.c - g.hw, w.r, w.r, T, w.speed)
      bar(w.angle + g.c + g.hw, w.r, w.r, T, w.speed)
      return
    end
  end
  local side = off >= 0 and 1 or -1
  local nx, ny = side * bx / r, side * by / r
  local tx, ty = -by / r, bx / r          -- along the ring, clockwise
  local along = w.speed * w.r
  knock(nx, ny, reach - math.abs(off), along * tx, along * ty)
  -- A turning ring drags the bead a little with it.
  local pull = (along - (bvx * tx + bvy * ty)) * 0.06
  bvx, bvy = bvx + pull * tx, bvy + pull * ty
  for _, h in ipairs(w.hazards) do
    if math.abs(wrap(theta - w.angle - h.c)) < h.hw then burn(nx, ny) end
  end
end

local function collect()
  for k = 2, #walls do
    local w = walls[k]
    for _, gem in ipairs(w.gems) do
      if not gem.taken then
        local a, r = w.angle + gem.a, w.r - T - BEAD - 1
        local dx, dy = bx - r * math.sin(a), by + r * math.cos(a)
        if dx * dx + dy * dy < 81 then
          gem.taken = true
          points = points + 2
          timeLeft = timeLeft + PER_GEM
          say("+" .. PER_GEM .. "s", GEM)
          flashLight(60, 255, 220, 0.4)
        end
      end
    end
  end
end

local function physics(dt)
  for _, w in ipairs(walls) do w.angle = (w.angle + w.speed * dt) % TAU end
  local G = 260 + 50 * saved.gravity      -- pixels a second, each second, for 1 g
  local speed = math.sqrt(bvx * bvx + bvy * bvy) + G * dt
  local steps = math.max(1, math.min(12, math.ceil(speed * dt / 2.5)))  -- at most 2.5 pixels a step
  local h = dt / steps
  local drag = math.max(0, 1 - DRAG * h)
  for _ = 1, steps do
    -- The sensor feels shakes as well as gravity, so shaking the hub rattles the bead, as it would a real one.
    bvx = (bvx + gx * G * h) * drag
    bvy = (bvy + gy * G * h) * drag
    local s2 = bvx * bvx + bvy * bvy
    if s2 > MAXV * MAXV then
      local k = MAXV / math.sqrt(s2)
      bvx, bvy = bvx * k, bvy * k
    end
    bx, by = bx + bvx * h, by + bvy * h
    local r = math.sqrt(bx * bx + by * by)
    for k = 1, #walls do
      local w = walls[k]
      ring(w, r)
      if k > 1 and #w.spokes > 0 then
        local r1 = walls[k - 1].r + T + 1 + SPOKE   -- 1 pixel short of the ring inside: too narrow to pass
        for _, s in ipairs(w.spokes) do bar(w.angle + s, r1, w.r, SPOKE, w.speed) end
      end
    end
  end
  collect()
end

local function beadRadius()
  return math.sqrt(bx * bx + by * by)
end

-- ---------- Sparks, the trail and the light ----------

local function updateSparks(dt)
  if impact > 90 then
    knockGlow = math.max(knockGlow, math.min(1, impact / 320))
    for _ = 1, impact > 200 and 3 or 2 do
      local s = sparks[sparkAt]
      sparkAt = sparkAt % #sparks + 1
      local a = math.random() * TAU
      s.x, s.y = hitX, hitY
      s.vx, s.vy = math.cos(a) * 60, math.sin(a) * 60
      s.life = 0.35
    end
  end
  impact = 0
  for _, s in ipairs(sparks) do
    if s.life > 0 then
      s.life = s.life - dt
      s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
    end
  end
end

local function hsv(h)  -- a bright colour all the way round the wheel, 0 to 1
  local k = function(n) local x = (n + h * 6) % 6; return math.max(0, math.min(1, math.min(x, 4 - x))) end
  return 255 * k(5), 255 * k(3), 255 * k(1)
end

local function updateLight(dt)
  local r, g, b = 0, 0, 0
  if state == "play" or state == "intro" then
    -- Cold blue deep in the vault, warming to gold as the bead gets out.
    local depth, br = 0, beadRadius()
    for _, w in ipairs(walls) do
      if br > w.r then depth = depth + 1 end
    end
    local p = depth / #walls
    r, g, b = (30 + 225 * p) * 0.2, (60 + 120 * p) * 0.2, (220 - 170 * p) * 0.2
    if state == "play" and timeLeft < LOW then  -- a heartbeat that gets faster
      local rate = 1.2 + (LOW - timeLeft) * 0.35
      local beat = math.max(0, math.sin(clock * rate * TAU)) ^ 6
      r, g, b = r + (255 - r) * beat, g * (1 - beat), b * (1 - beat)
    end
  elseif state == "escape" then
    local f = math.max(0, 1 - since / 1.2)
    r, g, b = 40 * f, 255 * f, 90 * f
  elseif state == "paused" then
    local w = 0.04 + 0.12 * (0.5 + 0.5 * math.sin(clock * 2))
    r, g, b = 160 * w, 190 * w, 255 * w
  elseif state == "title" then
    local w = 0.08 + 0.2 * (0.5 + 0.5 * math.sin(clock * 1.5)) + 0.6 * hold
    r, g, b = 255 * w, 170 * w, 70 * w
  elseif state == "over" then
    if newBest then
      r, g, b = hsv(clock * 0.4 % 1)
      r, g, b = r * 0.5, g * 0.5, b * 0.5
    else
      local f = 0.04 + 0.5 * math.max(0, 1 - since / 2)
      r, g, b = 255 * f, 60 * f, 30 * f
    end
  elseif state == "flat" or state == "upright" then
    local w = 0.05 + 0.5 * math.min(1, hold)
    r, g, b = 60 * w, 120 * w, 255 * w
  end
  if knockGlow > 0 then  -- a white click
    r, g, b = r + (255 - r) * knockGlow, g + (255 - g) * knockGlow, b + (255 - b) * knockGlow
    knockGlow = math.max(0, knockGlow - dt * 7)
  end
  if flash then
    local p = flash[4] / flash[5]
    r, g, b = r + (flash[1] - r) * p, g + (flash[2] - g) * p, b + (flash[3] - b) * p
    flash[4] = flash[4] - dt
    if flash[4] <= 0 then flash = nil end
  end
  led.set(r, g, b)
end

-- ---------- Called by the hub ----------

function update()
  local now = system.millis()
  local dt = last and math.max(0, math.min(0.1, (now - last) / 1000)) or 0
  last = now
  since = since + dt
  clock = (clock + dt) % 1000

  local x, y, z = motion.acceleration()
  if x then
    if heard then
      local change = math.abs(x - ax) + math.abs(y - ay) + math.abs(z - az)
      shake = shake + (change - shake) * math.min(1, dt * 10)
    end
    heard = true
    ax, ay, az = x, y, z
  end
  across = math.sqrt(ax * ax + ay * ay)
  gx = -(ax * Rx + ay * Ry)
  gy = -(ax * Dx + ay * Dy)

  if noteFor > 0 then noteFor = noteFor - dt end
  burnCool = math.max(0, burnCool - dt)

  if not heard then
    -- nothing to do until the sensor answers
  elseif state == "flat" then
    if math.abs(az) > 0.85 and across < 0.35 and shake < 0.06 then hold = hold + dt else hold = 0 end
    if hold > 0.8 then learnFlat() end
  elseif state == "upright" then
    if across > 0.8 and math.abs(az) < 0.5 and shake < 0.08 then hold = hold + dt else hold = 0 end
    if hold > 1 then learnUpright() end
  elseif state == "title" then
    for _, w in ipairs(walls) do w.angle = (w.angle + w.speed * dt) % TAU end
    if across > 0.75 then hold = hold + dt else hold = math.max(0, hold - dt * 2) end
    if hold > 1 then start() end
  elseif state == "intro" then
    if since > 1 then go("play") end
  elseif state == "play" then
    timeLeft = timeLeft - dt
    physics(dt)
    if beadRadius() > walls[#walls].r + T + BEAD + 1 then
      escape()
    elseif timeLeft <= 0 then
      finish()
    else
      if across < 0.35 then hold = hold + dt else hold = 0 end
      if hold > 1 then go("paused") end
    end
  elseif state == "paused" then
    if across > 0.6 then hold = hold + dt else hold = 0 end
    if hold > 0.4 then
      go("play")
      say("Go", ui.WHITE)
    end
  elseif state == "escape" then
    bx, by = bx + bvx * dt, by + bvy * dt
    if since > 1.2 then
      level = level + 1
      build()
      go("intro")
    end
  end

  if state == "play" or state == "escape" then
    trailAt = trailAt % #trail + 1
    trail[trailAt].x, trail[trailAt].y = bx, by
  end
  updateSparks(dt)
  updateLight(dt)
end

function tap(x, y)
  if state == "flat" and math.abs(az) > 0.6 then
    learnFlat()
  elseif state == "upright" and across > 0.6 then
    learnUpright()
  elseif state == "title" then
    start()
  elseif state == "over" and since > 1 then
    start()
  end
end

-- ---------- Drawing ----------

local function point(a, r)
  return CX + r * math.sin(a), CY - r * math.cos(a)
end

local function clamp01(v)
  return math.max(0, math.min(1, v))
end

-- One ring: brass arcs between its gaps, round ends, hot patches, its spokes and its gem.
local function drawRing(k, w, show, spin)
  local base = w.angle + spin
  local color = ui.mix(VAULT, BRASS, show)
  local gaps = w.gaps
  for i = 1, #gaps do
    local g, nextG = gaps[i], gaps[i % #gaps + 1]
    local from = (base + g.c + g.hw) % TAU
    local length = ((nextG.c - nextG.hw) - (g.c + g.hw)) % TAU
    ui.arc(CX, CY, w.r + T, 2 * T, math.deg(from), math.deg(from + length), color)
    local x1, y1 = point(from, w.r)
    local x2, y2 = point(from + length, w.r)
    ui.circle(x1, y1, T, color)
    ui.circle(x2, y2, T, color)
  end
  for _, h in ipairs(w.hazards) do
    local from = (base + h.c - h.hw) % TAU
    local heat = 0.55 + 0.45 * math.sin(clock * 9)
    ui.arc(CX, CY, w.r + T + 1, 2 * T + 2, math.deg(from), math.deg(from + 2 * h.hw),
           ui.mix(VAULT, HOT, show * heat))
  end
  if k > 1 then
    local spokeColor = ui.mix(VAULT, SPOKES, show)
    local r1 = walls[k - 1].r + T + 1 + SPOKE
    for _, s in ipairs(w.spokes) do
      local x1, y1 = point(base + s, r1)
      local x2, y2 = point(base + s, w.r)
      ui.stroke(x1, y1, x2, y2, 2 * SPOKE, spokeColor)
    end
    for _, gem in ipairs(w.gems) do
      if not gem.taken then
        local x, y = point(base + gem.a, w.r - T - BEAD - 1)
        local glow = 0.5 + 0.5 * math.sin(clock * 5 + k)
        ui.circle(x, y, 6, ui.mix(VAULT, GEM, show * (0.15 + 0.15 * glow)))
        ui.circle(x, y, 3.5, ui.mix(VAULT, GEM, show))
        ui.circle(x, y, 1.5, ui.mix(VAULT, ui.WHITE, show))
      end
    end
  end
end

local function drawVault(dim)
  ui.circle(CX, CY, OUTER + 5, VAULT)
  ui.circle(CX, CY, CORE - T, CORE_FILL)
  for k, w in ipairs(walls) do
    local show, spin = dim or 1, 0
    if state == "intro" then
      -- The tumblers swing into place one after another, from the middle out.
      local p = clamp01((since - (k - 1) * 0.12) / 0.35)
      show, spin = p, (1 - p) * (1 - p) * (k % 2 == 0 and 2 or -2)
    elseif state == "escape" then
      -- Unlocked: they spin away and fade.
      show = clamp01(1 - since / 1)
      spin = since * since * 5 * (k % 2 == 0 and 1 or -1)
    end
    if show > 0 then drawRing(k, w, show, spin) end
  end
end

local function drawBead()
  local fade = state == "escape" and clamp01(1 - since / 0.8) or 1
  if fade <= 0 then return end
  for i = 1, #trail - 1 do
    local p = trail[(trailAt - i - 1) % #trail + 1]
    ui.circle(CX + p.x, CY + p.y, BEAD * (1 - i / 8), ui.mix(VAULT, GLOW, fade * 0.3 * (1 - i / #trail)))
  end
  local x, y = CX + bx, CY + by
  ui.circle(x, y, BEAD + 3, ui.mix(VAULT, GLOW, 0.3 * fade))
  ui.circle(x, y, BEAD, ui.mix(VAULT, SILVER, fade))
  ui.circle(x - 1.5, y - 1.5, 1.8, ui.mix(VAULT, ui.WHITE, fade))
end

local function drawSparks()
  for _, s in ipairs(sparks) do
    if s.life > 0 then
      ui.circle(CX + s.x, CY + s.y, 1.5, ui.mix(VAULT, ui.WHITE, s.life / 0.35))
    end
  end
end

-- The time left, as a ring round the edge of the screen, and in the core once the bead is out of it.
local function drawTime()
  local low = timeLeft < LOW
  local color = low and (math.sin(clock * 12) > 0 and RED or ui.mix(BG, RED, 0.5)) or ui.GREEN
  ui.arc(120, 120, 119, 3, 0, 360, TRACK)
  ui.arc(120, 120, 119, 3, 0, 360 * clamp01(timeLeft / 60), color)
  if beadRadius() > CORE + BEAD then
    ui.write(CX, CY + 1, tostring(math.max(0, math.ceil(timeLeft))), 2, low and RED or ui.GREY)
  end
end

local function drawNote()
  if noteFor <= 0 or not note then return end
  local rise = (1.2 - noteFor) * 16
  ui.write(noteX, noteY - rise, note, 2, ui.mix(VAULT, noteColor, clamp01(noteFor * 2)))
end

local function drawHold(color)
  if hold > 0 then ui.arc(120, 120, 119, 3, 0, 360 * clamp01(hold), color) end
end

local LEARN = {
  flat = { "STEP 1 OF 2", "Lay it flat", "screen up, on a table" },
  upright = { "STEP 2 OF 2", "Hold it upright", "still, like a picture" },
}

function draw()
  ui.rect(0, 0, 240, 240, BG)
  if not heard and since > 1 then
    ui.heading(112, "No motion sensor", ui.WHITE)
    ui.text(146, "Tumbler needs it", ui.GREY)
    return
  end

  if state == "flat" or state == "upright" then
    local words = LEARN[state]
    ui.label(80, words[1], ui.GREY)
    ui.heading(114, words[2], ui.WHITE)
    ui.text(146, words[3], ui.GREY)
    ui.text(186, "or tap when ready", ui.DIM)
    drawHold(GLOW)
    return
  end

  if state == "title" then
    if #walls == 0 then
      level = 4
      build()
      for _, w in ipairs(walls) do
        if w.speed == 0 then w.speed = math.rad(math.random(10, 24)) * (math.random() < 0.5 and -1 or 1) end
      end
    end
    drawVault(0.35)
    ui.heading(104, "Tumbler", BRASS)
    ui.text(138, "Hold it upright", SILVER)
    ui.text(160, "and turn it", ui.GREY)
    if saved.best > 0 then ui.label(206, "BEST " .. saved.best, ui.GREY) end
    drawHold(BRASS)
    return
  end

  if state == "over" then
    drawVault(0.2)
    ui.label(76, newBest and "NEW BEST" or "OUT OF TIME", newBest and BRASS or RED)
    ui.heading(112, tostring(points), ui.WHITE)
    ui.text(144, vaults == 1 and "1 vault open" or vaults .. " vaults open", ui.GREY)
    if saved.best > 0 and not newBest then ui.label(170, "BEST " .. saved.best, ui.GREY) end
    if since > 1 then ui.text(198, "Tap to try again", BRASS) end
    return
  end

  drawVault()
  drawSparks()
  drawBead()
  drawTime()
  drawNote()

  if state == "intro" then
    ui.label(CY - 40, "VAULT " .. level, BRASS)
  elseif state == "paused" then
    ui.circle(CX, CY, 62, BG)
    ui.ring(CX, CY, 62, 2, BRASS)
    ui.heading(CY - 8, "Paused", ui.WHITE)
    ui.text(CY + 20, "Pick it up", ui.GREY)
  end
end

-- ---------- The page on the phone ----------

function web()
  local playing = state == "intro" or state == "play" or state == "paused" or state == "escape"
  return {
    { "Vault", playing and level or "-" },
    { "Time left", playing and string.format("%d s", math.max(0, math.ceil(timeLeft))) or "-" },
    { "Points", points },
    { "Best", saved.best },
    { "Runs", saved.runs },
    { "Gravity", slider = saved.gravity, min = 1, max = 10, id = "gravity" },
    { "Swap left and right", switch = saved.mirror, id = "mirror" },
    { "Set up the tilt again", button = true, id = "learn" },
    { "Clear best", button = true, id = "clear" },
  }
end

function message(name, value)
  if name == "gravity" and type(value) == "number" then
    saved.gravity = math.max(1, math.min(10, math.floor(value + 0.5)))
  elseif name == "mirror" then
    saved.mirror = value == true
    if saved.axes then useAxes() end
  elseif name == "learn" then
    go("flat")
  elseif name == "clear" then
    saved.best = 0
  end
end
