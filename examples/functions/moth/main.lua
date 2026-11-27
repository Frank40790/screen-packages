-- Night Moth: a moth gathers stardust around a lighthouse.
--   Tilt       fly
--   Tap        fold the wings, so that the light passes over you
--   Shake      break out of a web
--   Face down  hide from the owl, and count in your head: you cannot see the screen
-- Things to catch and to dodge:
--   Chain      grab stardust quickly, one after another, for x2 and then x3
--   Dodge      fold just as the light passes over you, for +2
--   Firefly    catch it and you glow: the glow saves you from one hit
--   Star       a shooting star streaks across: catch it for +5
--   Bat        later in the night: a red mark shows where one will come from, so move away
--   Flower     a moonflower blooms when you have lost a life: touch it to get the life back
-- The indicator light joins in: the lighthouse beam shines out of it as it sweeps past the top,
-- and it flashes for stardust, for danger, and for the owl.

local CX, CY = 120, 128       -- the lighthouse
local LAMP, EDGE = 22, 92     -- how close to it and how far from it the moth can go
local BEAM = 0.15             -- half the width of the light, in radians
local FOLD, REST = 0.8, 1.4   -- seconds folded, then before it can fold again
local SHAKE = 7               -- how much shaking breaks a web
local CHAIN = 2.5             -- seconds to the next stardust to keep a chain going
local BATS = 12               -- how much stardust before the bats come out

if type(saved.axes) ~= "table" or #saved.axes ~= 5 then saved.axes = nil end
saved.best = saved.best or 0
saved.nights = saved.nights or 0
saved.sensitivity = saved.sensitivity or 5
if saved.owl == nil then saved.owl = true end
if saved.bats == nil then saved.bats = true end

local NIGHT = ui.rgb(5, 7, 22)
local STAR = ui.rgb(60, 66, 100)
local LIGHT = ui.rgb(255, 214, 120)
local GOLD = ui.rgb(255, 180, 40)
local WING = ui.rgb(226, 214, 240)
local WING_EDGE = ui.rgb(150, 128, 180)
local SPOT = ui.rgb(90, 70, 120)
local BODY = ui.rgb(140, 112, 165)
local FOLDED = ui.rgb(120, 104, 130)
local STONE = ui.rgb(60, 56, 70)
local RAIL = ui.rgb(110, 100, 90)
local DUST = ui.rgb(150, 220, 255)
local SILK = ui.rgb(120, 124, 140)
local EYE = ui.rgb(255, 196, 0)
local RED = ui.rgb(255, 90, 70)
local FIRE = ui.rgb(190, 255, 90)
local BAT = ui.rgb(96, 82, 112)
local PETAL = ui.rgb(225, 232, 255)

local state = saved.axes and "title" or "learn"
local since = 0               -- seconds in this state
local step = 1                -- of learning
local problem = false         -- the last step of learning did not work
local last                    -- when update last ran
local clock = 0               -- seconds since the start, for animation

local ax, ay, az = 0, 0, 1    -- what the sensor says, in g
local jerk = 0                -- how much that just changed
local zeroX, zeroY = 0, 0     -- the tilt that means "stay still"
local learned = {}

local moth, beam, dusts, trap, owl
local score, lives, safe, fold, note, noteFor
local progress                -- stardust gathered, without the chain bonus: it sets how hard the night is
local chain, chainFor         -- the multiplier, and the seconds left to keep it
local dodged                  -- already given the dodge bonus for this pass of the light
local glowing                 -- a firefly's glow, which takes the next hit
local fly, star, bat, flower

local function go(next)
  state = next
  since = 0
end

local function say(text)
  note, noteFor = text, 1.4
end

-- ---------- The indicator light ----------

local flash          -- a short colour over everything else: { r, g, b, seconds left, seconds in all }
local newBest = false

local function flashLight(r, g, b, seconds)
  flash = { r, g, b, seconds, seconds }
end

local function hsv(h)  -- a bright colour all the way round the wheel, 0 to 1
  local k = function(n) local x = (n + h * 6) % 6; return math.max(0, math.min(1, math.min(x, 4 - x))) end
  return 255 * k(5), 255 * k(3), 255 * k(1)
end

-- ---------- Which way is which ----------

-- The sensor may be mounted any way round, so the player shows which way is right and down.
local function learn()
  problem = false
  if step == 1 then
    learned.x, learned.y = ax, ay
    learned.up = az >= 0 and 1 or -1
    problem = math.abs(az) < 0.8
  else
    local x, y = ax - learned.x, ay - learned.y
    if step == 3 then  -- only the part that is across the first direction
      local along = x * learned.rx + y * learned.ry
      x, y = x - along * learned.rx, y - along * learned.ry
    end
    local size = math.sqrt(x * x + y * y)
    problem = size < 0.15
    if not problem then
      x, y = x / size, y / size
      if step == 2 then
        learned.rx, learned.ry = x, y
      else
        saved.axes = { learned.rx, learned.ry, x, y, learned.up }
        go("title")
      end
    end
  end
  if not problem then step = step + 1 end
end

local function steering()
  local a = saved.axes
  local x, y = ax - zeroX, ay - zeroY
  local full = 0.75 - 0.055 * saved.sensitivity  -- the tilt, in g, for full speed
  local function part(value)
    if math.abs(value) < 0.02 then return 0 end
    return math.max(-1, math.min(1, value / full))
  end
  return part(x * a[1] + y * a[2]), part(x * a[3] + y * a[4])
end

local function faceDown() return az * saved.axes[5] < -0.6 end
local function faceUp() return az * saved.axes[5] > 0.3 end

-- ---------- The night ----------

local function place(low, high)
  for _ = 1, 8 do
    local angle, r = math.random() * 2 * math.pi, low + math.random() * (high - low)
    local x, y = CX + r * math.cos(angle), CY + r * math.sin(angle)
    if (x - moth.x) ^ 2 + (y - moth.y) ^ 2 > 40 ^ 2 then return x, y end
  end
  return CX + (CX - moth.x) * 0.9, CY + (CY - moth.y) * 0.9
end

local function newDust()
  local x, y = place(36, EDGE - 6)
  local gold = math.random() < 0.15
  return { x = x, y = y, gold = gold, phase = math.random() * 6 }
end

local function start()
  zeroX, zeroY = ax, ay
  moth = { x = CX, y = CY + 60, vx = 0, vy = 0, stuck = 0 }
  beam = { angle = -math.pi / 2, speed = 0.6, way = 1, turn = 8 }
  dusts = {}
  for i = 1, 4 do dusts[i] = newDust() end
  trap = { wait = 12 }
  owl = { wait = 20 }
  score, lives, safe, fold = 0, 3, 2, -REST
  progress, chain, chainFor, dodged, glowing = 0, 0, 0, false, false
  fly = { wait = 16 }
  star = { wait = 9 }
  bat = { wait = 4 }
  flower = { wait = 8 }
  note, noteFor = nil, 0
  newBest = false
  saved.nights = saved.nights + 1
  go("play")
end

local function finish()
  if score > saved.best then
    saved.best = score
    newBest = true
    say("New best")
  end
  go("over")
end

-- glowSaves: the firefly's glow can take this hit (the light and bats, not the owl)
local function hurt(text, glowSaves)
  chain, chainFor = 0, 0
  if glowSaves and glowing then
    glowing = false
    safe = 1.5
    say("Glow saved you")
    flashLight(190, 255, 90, 0.7)
    return
  end
  flashLight(255, 20, 10, 0.7)
  lives = lives - 1
  safe = 2.5
  say(text)
  if lives <= 0 then finish() end
end

local function updateMoth(dt)
  local sx, sy = steering()
  local folded = fold > 0
  if folded or moth.stuck > 0 then sx, sy = 0, 0 end
  local drag = math.max(0, 1 - (folded and 6 or 2.4) * dt)
  moth.vx = (moth.vx + sx * 460 * dt) * drag
  moth.vy = (moth.vy + sy * 460 * dt) * drag
  if moth.stuck > 0 then moth.vx, moth.vy = 0, 0 end
  moth.x, moth.y = moth.x + moth.vx * dt, moth.y + moth.vy * dt

  -- Stay between the lighthouse and the edge of the night.
  local dx, dy = moth.x - CX, moth.y - CY
  local r = math.max(0.01, math.sqrt(dx * dx + dy * dy))
  local near = math.max(LAMP + 10, math.min(EDGE, r))
  if near ~= r then
    local ux, uy = dx / r, dy / r
    moth.x, moth.y = CX + ux * near, CY + uy * near
    local out = moth.vx * ux + moth.vy * uy
    moth.vx, moth.vy = moth.vx - 1.5 * out * ux, moth.vy - 1.5 * out * uy
  end
end

local function updateBeam(dt)
  beam.turn = beam.turn - dt
  if beam.turn <= 0 then
    beam.way = -beam.way
    beam.turn = 5 + math.random() * 6
  end
  local target = beam.way * math.min(1.7, 0.6 + progress * 0.018)
  beam.speed = beam.speed + (target - beam.speed) * math.min(1, 2 * dt)
  beam.angle = beam.angle + beam.speed * dt

  local away = (math.atan(moth.y - CY, moth.x - CX) - beam.angle + math.pi) % (2 * math.pi) - math.pi
  if math.abs(away) >= BEAM then
    dodged = false
  elseif fold > 0 then  -- folded right as the light went over: well timed
    if not dodged then
      dodged = true
      score = score + 2
      chainFor = math.max(chainFor, CHAIN)
      say("Dodged  +2")
      flashLight(255, 240, 200, 0.4)
    end
  elseif safe <= 0 then
    hurt("Too bright", true)
  end
end

local function near(x, y, r)
  return (x - moth.x) ^ 2 + (y - moth.y) ^ 2 < r * r
end

local function updateDust(dt)
  chainFor = math.max(0, chainFor - dt)
  if chainFor <= 0 then chain = 0 end
  for i, d in ipairs(dusts) do
    if near(d.x, d.y, 15) then
      local points, before = d.gold and 3 or 1, chain
      chain = math.min(3, chain + 1)
      chainFor = CHAIN
      progress = progress + points
      score = score + points * chain
      if d.gold then
        say(chain > 1 and "Gold x" .. chain or "Gold")
      elseif chain > before and chain > 1 then
        say("Chain x" .. chain)
      end
      if d.gold then
        flashLight(255, 170, 20, 0.45)
      else
        flashLight(60, 190, 255, 0.25)
      end
      dusts[i] = newDust()
    end
  end
end

local function updateWeb(dt)
  if moth.stuck > 0 then
    if jerk > 0.35 then moth.stuck = moth.stuck - jerk end
    if moth.stuck <= 0 then
      moth.stuck = 0
      score = score + 2
      safe = math.max(safe, 1)
      trap = { wait = 10 + math.random() * 8 }
      say("Free")
      flashLight(170, 90, 255, 0.5)
    end
  elseif trap.x then
    if (trap.x - moth.x) ^ 2 + (trap.y - moth.y) ^ 2 < 15 ^ 2 then moth.stuck = SHAKE end
  else
    trap.wait = trap.wait - dt
    if trap.wait <= 0 then
      trap.x, trap.y = place(46, EDGE - 12)
    end
  end
end

-- A firefly circles the lighthouse for a while. Catch it to glow.
local function updateFirefly(dt)
  if not fly.theta then
    if not glowing then fly.wait = fly.wait - dt end
    if fly.wait <= 0 then
      fly = { theta = math.random() * 2 * math.pi, way = math.random() < 0.5 and -1 or 1, life = 12, t = 0 }
      say("Catch the firefly")
    end
    return
  end
  fly.t, fly.life = fly.t + dt, fly.life - dt
  fly.theta = fly.theta + fly.way * 0.45 * dt
  local r = 62 + 18 * math.sin(fly.t * 1.1)
  fly.x, fly.y = CX + r * math.cos(fly.theta), CY + r * math.sin(fly.theta)
  if near(fly.x, fly.y, 16) then
    glowing = true
    say("Glow: safe once")
    flashLight(190, 255, 90, 0.6)
    fly = { wait = 20 + math.random() * 12 }
  elseif fly.life <= 0 then
    fly = { wait = 14 + math.random() * 8 }
  end
end

-- A shooting star streaks across the night, from one side to the other.
local function updateStar(dt)
  if not star.x then
    star.wait = star.wait - dt
    if star.wait <= 0 then
      local from = math.random() * 2 * math.pi
      local to = from + math.pi + (math.random() - 0.5) * 1.6
      local x, y = CX + 120 * math.cos(from), CY + 120 * math.sin(from)
      local dx, dy = CX + 120 * math.cos(to) - x, CY + 120 * math.sin(to) - y
      local length = math.sqrt(dx * dx + dy * dy)
      star = { x = x, y = y, vx = dx / length * 120, vy = dy / length * 120, life = length / 120 }
      say("Shooting star!")
    end
    return
  end
  star.x, star.y = star.x + star.vx * dt, star.y + star.vy * dt
  star.life = star.life - dt
  if near(star.x, star.y, 16) then
    score = score + 5
    say("Star  +5")
    flashLight(255, 255, 255, 0.6)
    star = { wait = 14 + math.random() * 10 }
  elseif star.life <= 0 then
    star = { wait = 10 + math.random() * 8 }
  end
end

-- Later in the night, bats: a red mark on the edge, then one swoops straight at where the moth was.
local function updateBat(dt)
  if not saved.bats or progress < BATS then return end
  if bat.vx then
    bat.x, bat.y = bat.x + bat.vx * dt, bat.y + bat.vy * dt
    bat.life = bat.life - dt
    if bat.life <= 0 then
      bat = { wait = math.max(5, 14 - progress * 0.08) + math.random() * 6 }
    elseif safe <= 0 and near(bat.x, bat.y, 13) then
      hurt("A bat!", true)
    end
  elseif bat.warn then
    bat.warn = bat.warn - dt
    if bat.warn <= 0 then
      local x, y = CX + 125 * math.cos(bat.angle), CY + 125 * math.sin(bat.angle)
      local dx, dy = moth.x - x, moth.y - y
      local length = math.max(1, math.sqrt(dx * dx + dy * dy))
      bat = { x = x, y = y, vx = dx / length * 140, vy = dy / length * 140, life = 260 / 140 }
    end
  else
    bat.wait = bat.wait - dt
    if bat.wait <= 0 then
      -- from the far side of the moth, so there is time to see it coming
      local angle = math.atan(moth.y - CY, moth.x - CX) + math.pi + (math.random() - 0.5) * 2.4
      bat = { warn = 1.3, angle = angle }
      say("Bat! Move away")
    end
  end
end

-- A moonflower blooms when a life has been lost: touch it to get the life back.
local function updateFlower(dt)
  if flower.x then
    flower.t, flower.life = flower.t + dt, flower.life - dt
    if near(flower.x, flower.y, 15) then
      lives = math.min(3, lives + 1)
      say("+1 life")
      flashLight(255, 120, 200, 0.6)
      flower = { wait = 30 + math.random() * 15 }
    elseif flower.life <= 0 then
      flower = { wait = 18 + math.random() * 10 }
    end
  elseif lives < 3 then
    flower.wait = flower.wait - dt
    if flower.wait <= 0 then
      local x, y = place(46, EDGE - 10)
      flower = { x = x, y = y, life = 9, t = 0 }
      say("A moonflower!")
    end
  end
end

local function updatePlay(dt)
  safe = math.max(0, safe - dt)
  fold = math.max(-REST, fold - dt)
  updateMoth(dt)
  updateDust(dt)
  updateWeb(dt)
  updateFirefly(dt)
  updateStar(dt)
  updateFlower(dt)
  updateBat(dt)
  if state ~= "play" then return end
  updateBeam(dt)
  if state ~= "play" or not saved.owl then return end
  owl.wait = owl.wait - dt
  if owl.wait <= 0 and moth.stuck == 0 then
    owl.count = math.random(3, 6)
    go("owl")
  end
end

-- ---------- The owl ----------

local function owlLeaves()
  owl.wait = 22 + math.random() * 10
  safe = 2.5
  if lives > 0 then go("play") end
end

local function updateOwl()
  if faceDown() then
    go("hide")
  elseif since > 4 then
    hurt("The owl saw you")
    owlLeaves()
  end
end

local function updateHide()
  if not faceUp() then return end
  local late = since - owl.count
  if late < -0.5 then
    hurt("Too soon")
  elseif late <= 1 then
    score = score + 5
    say("Perfect  +5")
    flashLight(30, 255, 70, 0.8)
  else
    score = score + 1
    say("Safe  +1")
    flashLight(40, 150, 255, 0.5)
  end
  owlLeaves()
end

-- What the indicator light shows, each frame.
local function updateLight(dt)
  local r, g, b = 0, 0, 0
  if state == "title" then  -- a warm, slow glow, like a lighthouse far off
    local w = 0.2 + 0.25 * (0.5 + 0.5 * math.sin(clock * 1.4))
    r, g, b = 255 * w, 170 * w, 60 * w
  elseif state == "play" then
    -- The beam shines out of the light as it sweeps past the top of the screen, where the light is.
    local away = (beam.angle + math.pi / 2 + math.pi) % (2 * math.pi) - math.pi
    local shine = math.max(0, 1 - math.abs(away) / 0.7) ^ 2
    local w = 0.03 + 0.7 * shine
    r, g, b = 255 * w, 200 * w, 90 * w
    if moth.stuck > 0 then  -- caught: a violet pulse, to say shake
      local p = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(clock * 14))
      r, g, b = 150 * p, 60 * p, 255 * p
    elseif bat.warn then  -- a bat is coming: a quick red blink
      if clock % 0.3 < 0.15 then r, g, b = 255, 30, 20 end
    end
  elseif state == "owl" then  -- the owl's eyes, blinking now and then
    local open = (clock % 1.7) < 1.5 and 1 or 0.05
    r, g, b = 200 * open, 120 * open, 0
  elseif state == "hide" then  -- dark: it must not give the count away
    r, g, b = 0, 0, 0
    flash = nil
  elseif state == "over" then
    if newBest then
      r, g, b = hsv(clock * 0.4 % 1)
      r, g, b = r * 0.5, g * 0.5, b * 0.5
    else  -- dawn: orange that fades
      local w = 0.06 + 0.5 * math.max(0, 1 - since / 3)
      r, g, b = 255 * w, 110 * w, 30 * w
    end
  else  -- learning which way is which
    r, g, b = 20, 20, 30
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
  if last then since = since + math.max(0, (now - last) / 1000) end  -- real time, for counting
  last = now
  clock = clock + dt
  if clock > 1000 then clock = 0 end  -- keeps the numbers precise

  local x, y, z = motion.acceleration()
  if x then
    jerk = math.abs(x - ax) + math.abs(y - ay) + math.abs(z - az)
    ax, ay, az = x, y, z
  end

  if noteFor and noteFor > 0 then noteFor = noteFor - dt end
  if state == "play" then
    updatePlay(dt)
  elseif state == "owl" then
    updateOwl()
  elseif state == "hide" then
    updateHide()
  end
  updateLight(dt)
end

function tap(x, y)
  if state == "learn" then
    learn()
  elseif state == "title" then
    start()
  elseif state == "play" then
    if fold <= -REST then fold = FOLD end
  elseif state == "over" and since > 1 then
    start()
  end
end

-- ---------- Drawing ----------

local stars = {}
for i = 1, 22 do
  stars[i] = { x = math.random(20, 220), y = math.random(45, 225), phase = math.random() * 6 }
end

local function drawNight()
  ui.rect(0, 0, 240, 240, NIGHT)
  for _, s in ipairs(stars) do
    ui.circle(s.x, s.y, 1, ui.mix(NIGHT, STAR, 0.6 + 0.4 * math.sin(clock * 2 + s.phase)))
  end
end

-- Seen from above, facing up. Its wings beat by getting shorter and longer.
local function drawMoth(x, y, folded, stuck)
  if folded then  -- wings swept back along the body, like a resting moth
    for side = -1, 1, 2 do
      ui.stroke(x + side * 1, y - 4, x + side * 6, y + 9, 7, FOLDED)
      ui.stroke(x + side * 1, y - 3, x + side * 5, y + 8, 3, WING_EDGE)
    end
    ui.stroke(x, y - 5, x, y + 6, 4, BODY)
    ui.circle(x, y - 7, 2, BODY)
    for side = -1, 1, 2 do ui.stroke(x + side, y - 8, x + side * 4, y - 12, 1, BODY) end
    return
  end
  local beat = math.sin(clock * (stuck and 40 or 22))
  local k = 0.55 + 0.45 * (0.5 + 0.5 * beat)  -- how open the wings are
  for side = -1, 1, 2 do
    -- hind wing, then fore wing over it: a darker edge, a pale middle, and an eye-spot
    -- swept back a little, the way a moth holds them, not up like a butterfly
    ui.stroke(x + side * 2, y + 2, x + side * 9 * k, y + 9, 8, WING_EDGE)
    ui.stroke(x + side * 2, y + 2, x + side * 8 * k, y + 8, 4, WING)
    ui.stroke(x + side * 2, y - 2, x + side * 15 * k, y - 1, 10, WING_EDGE)
    ui.stroke(x + side * 2, y - 2, x + side * 14 * k, y - 1, 6, WING)
    ui.circle(x + side * 10 * k, y - 1, 1.5, SPOT)
  end
  ui.stroke(x, y - 4, x, y + 8, 4, BODY)       -- the body, narrowing to the tail
  ui.stroke(x, y + 4, x, y + 10, 2.5, BODY)
  ui.circle(x, y - 6, 2.5, BODY)                -- the head
  for side = -1, 1, 2 do                         -- feathery antennae
    ui.stroke(x + side, y - 8, x + side * 4, y - 14, 1, BODY)
    ui.stroke(x + side * 4, y - 14, x + side * 6, y - 15, 1, BODY)
  end
end

-- A cone of light from the lighthouse, fading as it goes out, with a soft edge around it.
local function drawBeam(angle)
  local towards = math.deg(angle) + 90  -- ui.arc counts from 12 o'clock
  local half = math.deg(BEAM)
  for i = 0, 5 do
    local outer = LAMP + 4 + (i + 1) * 16
    ui.arc(CX, CY, outer, 16, towards - half * 2, towards + half * 2, ui.mix(NIGHT, LIGHT, 0.16 - 0.022 * i))
    ui.arc(CX, CY, outer, 16, towards - half, towards + half, ui.mix(NIGHT, LIGHT, 0.75 - 0.1 * i))
  end
end

-- The lighthouse from above: its gallery, the lantern, and the lens catching the light.
local function drawLamp(text, angle)
  ui.circle(CX, CY, LAMP + 7, ui.mix(NIGHT, LIGHT, 0.12))
  ui.circle(CX, CY, LAMP, STONE)
  ui.ring(CX, CY, LAMP, 2, RAIL)
  ui.circle(CX, CY, LAMP - 5, LIGHT)
  ui.circle(CX, CY, LAMP - 11, ui.mix(LIGHT, ui.WHITE, 0.6))
  if angle then
    ui.circle(CX + (LAMP - 7) * math.cos(angle), CY + (LAMP - 7) * math.sin(angle), 3, ui.WHITE)
  end
  if text then ui.write(CX, CY, text, 2, ui.rgb(70, 46, 10)) end
end

-- A sparkle of stardust: four points, eight for gold, twinkling.
local function drawDust(d)
  local glow = 0.5 + 0.5 * math.sin(clock * 5 + d.phase)
  local color = d.gold and GOLD or DUST
  local size = (d.gold and 6 or 4.5) * (0.75 + 0.35 * glow)
  ui.circle(d.x, d.y, size + 2, ui.mix(NIGHT, color, 0.12 + 0.12 * glow))
  ui.stroke(d.x - size, d.y, d.x + size, d.y, 1.5, color)
  ui.stroke(d.x, d.y - size, d.x, d.y + size, 1.5, color)
  if d.gold then
    local s = size * 0.6
    ui.stroke(d.x - s, d.y - s, d.x + s, d.y + s, 1, color)
    ui.stroke(d.x - s, d.y + s, d.x + s, d.y - s, 1, color)
  end
  ui.circle(d.x, d.y, 2, ui.WHITE)
end

-- A web: spokes and rings.
local function drawWeb(x, y)
  for i = 0, 5 do
    local a = i * math.pi / 3 + 0.3
    ui.stroke(x, y, x + 17 * math.cos(a), y + 17 * math.sin(a), 1, SILK)
  end
  for r = 6, 16, 5 do ui.ring(x, y, r, 1, SILK) end
end

-- A firefly: a little green light, pulsing.
local function drawFirefly(x, y)
  local p = 0.5 + 0.5 * math.sin(clock * 6)
  ui.circle(x, y, 8 + 3 * p, ui.mix(NIGHT, FIRE, 0.14 + 0.14 * p))
  ui.circle(x, y, 3.5, ui.mix(FIRE, ui.WHITE, 0.5 * p))
  for side = -1, 1, 2 do ui.stroke(x, y - 1, x + side * 5, y - 4 - 2 * p, 2, ui.mix(NIGHT, PETAL, 0.5)) end
end

-- A shooting star: a bright head and a tail that fades behind it.
local function drawStar(s)
  local speed = math.sqrt(s.vx * s.vx + s.vy * s.vy)
  local ux, uy = s.vx / speed, s.vy / speed
  for i = 1, 3 do
    local tail = 46 - (i - 1) * 14
    ui.stroke(s.x, s.y, s.x - ux * tail, s.y - uy * tail, i, ui.mix(NIGHT, LIGHT, 0.25 * i + 0.1))
  end
  ui.circle(s.x, s.y, 3.5, ui.WHITE)
end

-- A bat, flapping, with red eyes.
local function drawBat(x, y)
  local lift = 4 * math.sin(clock * 26)
  for side = -1, 1, 2 do
    ui.stroke(x, y, x + side * 8, y - 3 - lift, 3, BAT)
    ui.stroke(x + side * 8, y - 3 - lift, x + side * 15, y + 2 - 2 * lift, 2, BAT)
    ui.stroke(x + side * 8, y - 3 - lift, x + side * 10, y + 3, 2, BAT)
  end
  ui.circle(x, y, 5, BAT)
  for side = -1, 1, 2 do
    ui.stroke(x + side * 2, y - 4, x + side * 4, y - 8, 2, BAT)  -- ears
    ui.circle(x + side * 2, y - 1, 1, RED)
  end
end

-- Where the next bat will come from: a red mark on the edge of the night, blinking.
local function drawBatWarning(angle)
  if clock % 0.3 > 0.18 then return end
  local towards = math.deg(angle) + 90
  ui.arc(CX, CY, 104, 4, towards - 14, towards + 14, RED)
  ui.write(CX + 90 * math.cos(angle), CY + 90 * math.sin(angle), "!", 2, RED)
end

-- A moonflower: five pale petals that open, and blink before it closes.
local function drawFlower(f)
  if f.life < 2 and math.sin(clock * 14) < -0.3 then return end
  local open = math.min(1, f.t * 2)
  ui.circle(f.x, f.y, 13 * open, ui.mix(NIGHT, PETAL, 0.12))
  for i = 0, 4 do
    local a = i * 2 * math.pi / 5 + clock * 0.4
    ui.circle(f.x + 6 * open * math.cos(a), f.y + 6 * open * math.sin(a), 4 * open, PETAL)
  end
  ui.circle(f.x, f.y, 3, GOLD)
end

local function drawPlay()
  drawNight()
  drawBeam(beam.angle)
  if trap.x then drawWeb(trap.x, trap.y) end
  if flower.x then drawFlower(flower) end
  for _, d in ipairs(dusts) do drawDust(d) end
  if fly.x then drawFirefly(fly.x, fly.y) end
  drawLamp(tostring(score), beam.angle)
  if chain > 1 then  -- the chain: how many times, and a ring round the lamp for the time left
    ui.arc(CX, CY, LAMP + 5, 3, 0, 360 * chainFor / CHAIN, GOLD)
    ui.write(CX, CY + LAMP + 14, "x" .. chain, 1, GOLD)
  end
  if star.x then drawStar(star) end
  if bat.warn then drawBatWarning(bat.angle) end
  if glowing then
    ui.circle(moth.x, moth.y, 18, ui.mix(NIGHT, FIRE, 0.12))
    ui.ring(moth.x, moth.y, 19 + 1.5 * math.sin(clock * 5), 1.5, ui.mix(NIGHT, FIRE, 0.7))
  end
  if safe <= 0 or math.sin(clock * 30) > -0.3 then  -- blinks while nothing can hurt it
    drawMoth(moth.x, moth.y, fold > 0, moth.stuck > 0)
  end
  if bat.vx then drawBat(bat.x, bat.y) end
  for i = 1, 3 do ui.circle(96 + i * 12, 230, 3, i <= lives and RED or ui.DARK) end
  if moth.stuck > 0 then
    ui.heading(72, "Shake!", WING)
    local part = moth.stuck / SHAKE
    ui.rect(120 - 30 * part, 92, 60 * part, 3, SILK)
  elseif noteFor > 0 then
    ui.text(72, note, WING)
  end
end

local function drawOwl()
  drawNight()
  local open = math.min(1, since * 1.5)
  for side = -1, 1, 2 do
    local x = 120 + side * 36
    ui.circle(x, 98, 30 * open, EYE)
    ui.circle(x, 98, 14 * open, ui.BLACK)
    ui.circle(x - 5, 92, 4 * open, ui.WHITE)
  end
  ui.circle(120, 128, 5 * open, GOLD)
  ui.heading(160, "Face down", ui.WHITE)
  ui.text(188, "Count to " .. owl.count, EYE)
  local left = math.max(0, 1 - since / 4)
  ui.rect(120 - 45 * left, 208, 90 * left, 3, RED)
end

local LEARN = {
  { "Lay flat", "screen up, then tap" },
  { "Tilt right", "hold it, then tap" },
  { "Tilt down", "towards you, then tap" },
}

local function drawLearn()
  drawNight()
  ui.label(76, "STEP " .. math.min(step, 3) .. " OF 3", ui.GREY)
  local words = LEARN[math.min(step, 3)]
  ui.heading(112, words[1], ui.WHITE)
  ui.text(144, words[2], ui.GREY)
  if problem then
    ui.text(184, step == 1 and "Not flat yet" or "Tilt it more", RED)
  end
end

function draw()
  if state == "learn" then
    drawLearn()
  elseif state == "title" then
    drawNight()
    drawBeam(clock * 0.8)
    drawLamp(nil, clock * 0.8)
    drawMoth(CX + 58 * math.cos(clock * 0.8 + 2), CY + 58 * math.sin(clock * 0.8 + 2))
    ui.heading(66, "Night Moth", ui.WHITE)
    ui.text(196, "Tap to fly", LIGHT)
    if saved.best > 0 then ui.label(222, "BEST " .. saved.best, ui.GREY) end
  elseif state == "play" then
    drawPlay()
  elseif state == "owl" then
    drawOwl()
  elseif state == "hide" then
    ui.rect(0, 0, 240, 240, ui.BLACK)
  else
    drawNight()
    ui.label(78, score >= saved.best and score > 0 and "NEW BEST" or "DAWN", LIGHT)
    ui.heading(118, tostring(score), ui.WHITE)
    ui.text(150, "stardust", ui.GREY)
    if since > 1 then ui.text(190, "Tap to fly again", LIGHT) end
  end
end

-- ---------- The page on the phone ----------

function web()
  local playing = state == "play" or state == "owl" or state == "hide"
  return {
    { "Stardust", playing and score or "-" },
    { "Best", saved.best },
    { "Nights", saved.nights },
    { "Sensitivity", slider = saved.sensitivity, min = 1, max = 10 },
    { "Owl", switch = saved.owl },
    { "Bats", switch = saved.bats },
    { "Set up tilt again", button = true, id = "learn" },
    { "Clear best", button = true, id = "clear" },
  }
end

function message(name, value)
  if name == "Sensitivity" then
    saved.sensitivity = math.max(1, math.min(10, value))
  elseif name == "Owl" then
    saved.owl = value
  elseif name == "Bats" then
    saved.bats = value
    if not value and bat then bat = { wait = 4 } end  -- call off one already on its way
  elseif name == "learn" then
    step, problem = 1, false
    go("learn")
  elseif name == "clear" then
    saved.best = 0
  end
end
