-- Dot: a little jelly creature, looked after from the package's own page on the phone.
--   Tap near it     it hops over to have a look
--   Tap on it       it giggles
--   Hold on it      a pet: it loves that, and hearts float up
--   Drag it         pick it up and carry it about; let go while moving to throw it
--   Swipe elsewhere fling it across the screen, wheee
--   Leave it        it gets sleepy, and falls asleep: tap to wake it
--   Shake           it gets dizzy
--   Hold elsewhere  the menu, at the bottom: tap Colour for the next colour, Size for the next
--                   size, Scene for the next background, or Feed to drop in a snack for it to
--                   chase. It closes by itself.
--                   Scene changes what is behind it: black, night, sky, ocean or sunset.
-- The phone page can do the same: colour, size, scene and feeding.

saved.size = math.max(15, math.min(70, saved.size or 40))  -- what is in saved is kept for next time
saved.color = saved.color or { 127, 163, 91 }
saved.snacks = saved.snacks or 0
local taps = 0

local HOME_X, HOME_Y = 120, 124
local INK = ui.rgb(24, 26, 30)
local BLUSH = ui.rgb(255, 130, 150)
local HEART = ui.rgb(255, 90, 120)
local CRUMB = ui.rgb(240, 190, 90)

-- ---------- Scenes: what is behind it ----------
-- Each has a base colour, which things fade into, and bands of sky from top to bottom: 40 of
-- them, 6 pixels each, so the steps between them are too small to see.
local BANDS = 40

local function bands(top, bottom, count)
  local list = {}
  for i = 1, count do
    local k = (i - 1) / (count - 1)
    list[i] = ui.rgb(top[1] + (bottom[1] - top[1]) * k, top[2] + (bottom[2] - top[2]) * k, top[3] + (bottom[3] - top[3]) * k)
  end
  return list
end

local SCENES = {
  Black = { base = ui.BLACK, accent = ui.DIM },
  Night = { base = ui.rgb(14, 16, 40), bands = bands({ 6, 8, 26 }, { 24, 28, 66 }, BANDS), accent = ui.rgb(250, 240, 190) },
  Sky = { base = ui.rgb(150, 200, 245), bands = bands({ 80, 150, 230 }, { 190, 225, 255 }, BANDS), accent = ui.WHITE,
    hill = ui.rgb(96, 172, 92), farHill = ui.rgb(130, 196, 120) },
  Ocean = { base = ui.rgb(14, 60, 100), bands = bands({ 24, 100, 150 }, { 6, 28, 58 }, BANDS), accent = ui.rgb(150, 220, 255),
    sand = ui.rgb(196, 176, 120) },
  Sunset = { base = ui.rgb(180, 90, 90), bands = bands({ 60, 40, 110 }, { 255, 170, 100 }, BANDS), accent = ui.rgb(255, 214, 140),
    hill = ui.rgb(44, 30, 62) },
}
local SCENE_NAMES = { "Black", "Night", "Sky", "Ocean", "Sunset" }
if not SCENES[saved.scene] then saved.scene = "Black" end

local stars = {}
for i = 1, 22 do stars[i] = { math.random(20, 220), math.random(30, 190), math.random() * 6 } end
local bubbles = {}
for i = 1, 8 do bubbles[i] = { math.random(30, 210), math.random() * 260, 2 + math.random() * 4, math.random() * 6 } end
local clouds = { { 0, 58, 1 }, { 150, 92, 0.7 } }
local MOON_CUT = ui.rgb(14, 16, 40)

local function drawCloud(cx, cy, k, color)
  ui.circle(cx, cy, 14 * k, color)
  ui.circle(cx + 16 * k, cy + 3 * k, 11 * k, color)
  ui.circle(cx - 16 * k, cy + 4 * k, 10 * k, color)
  ui.rect(cx - 16 * k, cy + 4 * k, 32 * k, 10 * k, color)
end

local function drawScene(t)
  local scene = SCENES[saved.scene]
  if scene.bands then
    local h = 240 / #scene.bands
    for i, c in ipairs(scene.bands) do ui.rect(0, (i - 1) * h, 240, h, c) end
  else
    ui.rect(0, 0, 240, 240, scene.base)
  end
  if saved.scene == "Night" then
    for _, st in ipairs(stars) do
      local twinkle = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(t * 2 + st[3]))
      ui.circle(st[1], st[2], 1.2, ui.mix(scene.base, ui.WHITE, twinkle))
    end
    ui.circle(176, 60, 13, scene.accent)          -- a crescent moon
    ui.circle(182, 55, 11, MOON_CUT)
  elseif saved.scene == "Sky" then
    for _, c in ipairs(clouds) do
      local cx = (c[1] + t * 7 * c[3]) % 300 - 30
      drawCloud(cx, c[2], c[3], scene.accent)
    end
    ui.circle(60, 330, 150, scene.farHill)
    ui.circle(170, 350, 160, scene.hill)
  elseif saved.scene == "Ocean" then
    for _, b in ipairs(bubbles) do
      local by = 230 - (b[2] + t * 18) % 260
      local bx = b[1] + 5 * math.sin(t * 1.5 + b[4])
      ui.ring(bx, by, b[3], 1.2, scene.accent)
    end
    ui.circle(120, 350, 140, scene.sand)
  elseif saved.scene == "Sunset" then
    ui.circle(120, 196, 40, ui.mix(scene.accent, scene.base, 0.4))  -- the sun, and its glow
    ui.circle(120, 196, 30, scene.accent)
    ui.circle(120, 360, 165, scene.hill)
  end
  return scene.base
end

local x, y, vx, vy = HOME_X, HOME_Y, 0, 0
local wobble = 0        -- how much it jiggles, 0 to 1
local puff = 0          -- a little bigger just after eating
local lookX, lookY = HOME_X, HOME_Y + 40
local mood = "happy"    -- happy, giggle, surprised, sleepy, asleep, dizzy, hungry
local moodFor = 0       -- seconds left of a passing mood
local idle = 0          -- seconds since anything happened
local blinkIn = 3
local blinking = 0
local clock = 0
local last = system.millis()
local crumb             -- { x, y, vy } while there is a snack
local bits = {}         -- hearts, sparkles and z's, floating away
local ripples = {}
local ax, ay, az
local bodyColor = ui.WHITE  -- for the eyelids
local BG = ui.BLACK         -- the scene's base colour this frame, which things fade into

local function feel(name, seconds)
  mood, moodFor = name, seconds or 0
  idle = 0
end

local function add(kind, px, py, pvx, pvy, life)
  bits[#bits + 1] = { kind = kind, x = px, y = py, vx = pvx, vy = pvy, life = life, all = life }
end

local function size() return saved.size * (1 + 0.18 * puff) end

-- ---------- What it does ----------

local function hop(tx, ty)
  local dx, dy = tx - x, ty - y
  local d = math.max(1, math.sqrt(dx * dx + dy * dy))
  local strength = math.min(420, d * 4.5)
  vx, vy = vx + dx / d * strength, vy + dy / d * strength
  wobble = 1
end

local function feed()
  crumb = { x = math.random(50, 190), y = 20, vy = 0, sway = math.random() * 6 }
  feel("hungry")
end

-- ---------- The menu on the screen ----------

local PALETTE = { { 127, 163, 91 }, { 230, 230, 230 }, { 255, 120, 90 }, { 90, 150, 255 },
                  { 255, 196, 70 }, { 190, 120, 255 }, { 255, 130, 190 }, { 80, 220, 200 } }  -- as on page.html
local SIZES = { 25, 40, 55, 70 }
local SWATCHES = {}  -- the palette as colours to draw, and where each sits on the button
for i, c in ipairs(PALETTE) do
  local a = math.rad((i - 1) * 45)
  SWATCHES[i] = { color = ui.rgb(c[1], c[2], c[3]), dx = 11 * math.sin(a), dy = -11 * math.cos(a) }
end
local COLOR_NAMES = { "GREEN", "WHITE", "CORAL", "BLUE", "GOLD", "VIOLET", "PINK", "TEAL" }
local SIZE_NAMES = { [25] = "SMALL", [40] = "MEDIUM", [55] = "LARGE", [70] = "HUGE" }
local BUTTONS = { { x = 54 }, { x = 98 }, { x = 142 }, { x = 186 } }  -- colour, size, scene, feed
local BUTTON_Y = 186
local MENU_TIME = 6        -- seconds it stays open after the last use
local menuFor = 0          -- seconds left open
local hintFor = 4          -- the hint that says how to open it, when the function opens
local lit, litFor = 0, 0   -- the button just tapped
local caption, captionFor = nil, 0  -- one word under the buttons for what just changed

local function colorIndex()
  for i, c in ipairs(PALETTE) do
    if c[1] == saved.color[1] and c[2] == saved.color[2] and c[3] == saved.color[3] then return i end
  end
  return 0
end

local function nextColor()
  local c = PALETTE[colorIndex() % #PALETTE + 1]
  saved.color = { c[1], c[2], c[3] }
  caption, captionFor = COLOR_NAMES[colorIndex()], 1.2
  wobble = 1
  feel("giggle", 0.8)
end

local function nextSize()
  local pick = SIZES[1]
  for _, option in ipairs(SIZES) do
    if option > saved.size + 1 then
      pick = option
      break
    end
  end
  saved.size = pick
  caption, captionFor = SIZE_NAMES[pick], 1.2
  wobble = 1
  feel("surprised", 0.6)
end

local function nextScene()
  for i, name in ipairs(SCENE_NAMES) do
    if name == saved.scene then
      saved.scene = SCENE_NAMES[i % #SCENE_NAMES + 1]
      break
    end
  end
  caption, captionFor = string.upper(saved.scene), 1.2
  feel("surprised", 0.6)
end

local function openMenu()
  menuFor, hintFor = MENU_TIME, 0
end

-- A tap while the menu is open: a button, or anywhere else to close it. True if it was used.
local function pressMenu(tx, ty)
  if menuFor <= 0 then return false end
  for i, b in ipairs(BUTTONS) do
    if (tx - b.x) ^ 2 + (ty - BUTTON_Y) ^ 2 < 24 ^ 2 then
      lit, litFor, menuFor = i, 0.25, MENU_TIME
      if i == 1 then
        nextColor()
      elseif i == 2 then
        nextSize()
      elseif i == 3 then
        nextScene()
      else
        if not crumb then feed() end
        menuFor = 0.3   -- out of the way, so it can chase the snack
      end
      return true
    end
  end
  menuFor = 0
  return true
end

-- ---------- Touch ----------

function tap(tx, ty)
  if pressMenu(tx, ty) then return end
  taps = taps + 1
  ripples[#ripples + 1] = { x = tx, y = ty, age = 0 }
  lookX, lookY = tx, ty
  local wasAsleep = mood == "asleep" or mood == "sleepy"
  if (tx - x) ^ 2 + (ty - y) ^ 2 < size() ^ 2 then
    if wasAsleep then
      feel("surprised", 1)
    else
      feel("giggle", 1.3)
      for _ = 1, 3 do add("heart", x + math.random(-10, 10), y - size() * 0.6, math.random(-25, 25), -40 - math.random() * 30, 1.4) end
    end
    wobble = 1
  else
    feel(wasAsleep and "surprised" or "happy", wasAsleep and 0.8 or 0)
    hop(tx, ty)
  end
end

-- A finger held still: on it, a pet; anywhere else, the menu.
function hold(hx, hy)
  lookX, lookY = hx, hy
  if (hx - x) ^ 2 + (hy - y) ^ 2 < (size() * 1.2) ^ 2 then
    feel("loved", 2.5)
    wobble = 0.6
  else
    openMenu()
  end
end

-- A swipe flings it that way, and it bounces off the edge.
local FLING = { left = { -1, 0 }, right = { 1, 0 }, up = { 0, -1 }, down = { 0, 1 } }

-- Picked up: where on it the finger is, and the finger's last place and time, for a throw.
local grab
local ignoreSwipe = 0

function drag(fx, fy, startX, startY)
  local now = system.millis()
  if not grab then
    if (startX - x) ^ 2 + (startY - y) ^ 2 > (size() * 1.1) ^ 2 then return end  -- not on it
    grab = { x - startX, y - startY, fx, fy, now }
    feel("surprised", 0.6)
  end
  local nx, ny = fx + grab[1], fy + grab[2]
  local ox, oy = nx - 120, ny - 120             -- kept on the round screen
  local room, d = 112 - size(), math.sqrt(ox * ox + oy * oy)
  if d > room then nx, ny = 120 + ox / d * room, 120 + oy / d * room end
  local seconds = math.max(0.01, (now - grab[5]) / 1000)
  -- how fast it is being moved, smoothed, so letting go throws it
  vx = vx * 0.5 + (fx - grab[3]) / seconds * 0.5
  vy = vy * 0.5 + (fy - grab[4]) / seconds * 0.5
  grab[3], grab[4], grab[5] = fx, fy, now
  x, y = nx, ny
  lookX, lookY = x + vx * 0.2, y + vy * 0.2
  wobble = math.max(wobble, 0.5)
  idle = 0
  if mood ~= "surprised" then feel("surprised", 0.3) end  -- wide eyes, all the way
end

function drop(fx, fy)
  if not grab then return end
  grab = nil
  ignoreSwipe = system.millis() + 300
  local speed = math.sqrt(vx * vx + vy * vy)
  if speed > 900 then vx, vy = vx / speed * 900, vy / speed * 900 end
  wobble = 1
  feel(speed > 250 and "surprised" or "happy", speed > 250 and 0.8 or 0)
end

function swipe(direction)
  if grab or system.millis() < ignoreSwipe then return end  -- it was carried, not flung
  local way = FLING[direction]
  if not way then return end
  vx, vy = vx + way[1] * 650, vy + way[2] * 650
  lookX, lookY = x + way[1] * 100, y + way[2] * 100
  wobble = 1
  feel("surprised", 0.7)
end

local function updateCrumb(dt)
  if not crumb then return end
  -- it floats down, swaying, and stops halfway if not caught
  crumb.vy = math.min(50, crumb.vy + 60 * dt)
  if crumb.y < 190 then crumb.y = crumb.y + crumb.vy * dt end
  crumb.x = crumb.x + math.sin(clock * 2 + crumb.sway) * 20 * dt
  lookX, lookY = crumb.x, crumb.y
  local dx, dy = crumb.x - x, crumb.y - y
  local d = math.max(1, math.sqrt(dx * dx + dy * dy))
  vx, vy = vx + dx / d * 520 * dt, vy + dy / d * 520 * dt
  if d < size() * 0.8 then
    crumb = nil
    saved.snacks = saved.snacks + 1
    puff, wobble = 1, 1
    feel("giggle", 1.4)
    for i = 1, 6 do
      local a = i * math.pi / 3
      add("spark", x, y, math.cos(a) * 70, math.sin(a) * 70, 0.6)
    end
  end
end

local function updateBody(dt)
  if grab then  -- carried: it goes where the finger takes it
    wobble = math.max(0, wobble - dt * 0.9)
    return
  end
  if not crumb then  -- a soft spring home, a little higher while the menu is open
    local homeY = menuFor > 0 and HOME_Y - 26 or HOME_Y
    vx = vx + (HOME_X - x) * 7 * dt
    vy = vy + (homeY - y) * 7 * dt
  end
  local friction = math.max(0, 1 - 3.2 * dt)
  vx, vy = vx * friction, vy * friction
  x, y = x + vx * dt, y + vy * dt
  -- stay on the round screen
  local dx, dy = x - 120, y - 120
  local room = 112 - size()
  local d = math.sqrt(dx * dx + dy * dy)
  if d > room then
    x, y = 120 + dx / d * room, 120 + dy / d * room
    local out = (vx * dx + vy * dy) / d
    vx, vy = vx - 1.8 * out * dx / d, vy - 1.8 * out * dy / d
    wobble = math.max(wobble, 0.8)
  end
  wobble = math.max(0, wobble - dt * 0.9)
  puff = math.max(0, puff - dt * 0.6)
end

local function updateMood(dt)
  idle = idle + dt
  if moodFor > 0 then
    moodFor = moodFor - dt
    if moodFor <= 0 then mood = crumb and "hungry" or "happy" end
  elseif not crumb then
    if idle > 40 and mood ~= "asleep" then
      mood = "asleep"
    elseif idle > 25 and idle <= 40 then
      mood = "sleepy"
    end
  end
  if mood == "loved" and math.random() < dt * 5 then
    add("heart", x + math.random(-15, 15), y - size() * 0.7, math.random(-20, 20), -35 - math.random() * 25, 1.6)
  end
  if mood == "asleep" and math.random() < dt * 0.8 then
    add("z", x + size() * 0.5, y - size() * 0.6, 12, -22, 2.2)
  end
  -- blinking, and the eyes wandering when there is nothing to look at
  blinkIn = blinkIn - dt
  if blinkIn <= 0 then blinking, blinkIn = 0.14, 2.5 + math.random() * 4 end
  blinking = math.max(0, blinking - dt)
  if idle > 3 and not crumb and math.random() < dt * 0.5 then
    lookX, lookY = x + math.random(-60, 60), y + math.random(-40, 60)
  end
end

local function updateShake()
  local sx, sy, sz = motion.acceleration()
  if not sx then return end
  if ax and math.abs(sx - ax) + math.abs(sy - ay) + math.abs(sz - az) > 1.4 and mood ~= "dizzy" then
    feel("dizzy", 2.2)
    wobble = 1
    vx, vy = vx + math.random(-200, 200), vy + math.random(-200, 200)
  end
  ax, ay, az = sx, sy, sz
end

function update()
  local now = system.millis()
  local dt = math.max(0, math.min(0.05, (now - last) / 1000))
  last = now
  clock = clock + dt
  if clock > 1000 then clock = 0 end
  menuFor = math.max(0, menuFor - dt)
  hintFor = math.max(0, hintFor - dt)
  litFor = math.max(0, litFor - dt)
  captionFor = math.max(0, captionFor - dt)

  updateShake()
  updateCrumb(dt)
  updateBody(dt)
  updateMood(dt)

  for i = #bits, 1, -1 do
    local b = bits[i]
    b.x, b.y, b.life = b.x + b.vx * dt, b.y + b.vy * dt, b.life - dt
    if b.life <= 0 then table.remove(bits, i) end
  end
  for i = #ripples, 1, -1 do
    ripples[i].age = ripples[i].age + dt
    if ripples[i].age > 0.6 then table.remove(ripples, i) end
  end
end

-- ---------- Drawing ----------

local function drawHeart(hx, hy, s, color)
  ui.circle(hx - 2.6 * s, hy, 3 * s, color)
  ui.circle(hx + 2.6 * s, hy, 3 * s, color)
  ui.stroke(hx - 4.6 * s, hy + 1.5 * s, hx, hy + 6.5 * s, 3 * s, color)
  ui.stroke(hx + 4.6 * s, hy + 1.5 * s, hx, hy + 6.5 * s, 3 * s, color)
end

-- The body: a middle and a ring of beads whose distance wobbles and stretches as it moves,
-- which together make a soft, jelly outline.
local function drawBody(R, color)
  local speed = math.sqrt(vx * vx + vy * vy)
  local stretch = math.min(0.3, speed / 900)
  local along = math.atan(vy, vx)
  local breathe = mood == "asleep" and 0.04 * math.sin(clock * 1.6) or 0.015 * math.sin(clock * 3)
  local bead = R * 0.36
  local shadow = BG == ui.BLACK and ui.mix(ui.BLACK, color, 0.12) or ui.mix(BG, ui.BLACK, 0.3)
  ui.circle(x + 4, y + R * 0.9, R * 0.75, shadow)  -- a shadow
  for i = 0, 17 do
    local a = i / 18 * 2 * math.pi
    local r = R * (1 + breathe + wobble * 0.1 * math.sin(3 * a + clock * 14) + stretch * math.cos(2 * (a - along)))
    ui.circle(x + (r - bead) * math.cos(a), y + (r - bead) * math.sin(a), bead, color)
  end
  ui.circle(x, y, R * 0.8, color)
  ui.circle(x - R * 0.38, y - R * 0.42, R * 0.16, ui.mix(color, ui.WHITE, 0.45))  -- shine
end

local function drawFace(R)
  local joy = mood == "giggle" or mood == "loved"
  local ex, ey, er = R * 0.33, y - R * 0.12, math.max(3, R * 0.17)
  local dx, dy = lookX - x, lookY - ey
  local d = math.max(1, math.sqrt(dx * dx + dy * dy))
  local px, py = dx / d * er * 0.45, dy / d * er * 0.45
  local closed = blinking > 0 or mood == "asleep"
  local w = math.max(1.5, R * 0.05)

  for side = -1, 1, 2 do
    local cx = x + side * ex
    if joy then                     -- ^ ^
      ui.stroke(cx - er, ey + er * 0.3, cx, ey - er * 0.5, w, INK)
      ui.stroke(cx, ey - er * 0.5, cx + er, ey + er * 0.3, w, INK)
    elseif closed then
      ui.stroke(cx - er, ey, cx + er, ey, w, INK)
    elseif mood == "dizzy" then     -- the pupils go round and round
      ui.circle(cx, ey, er, ui.WHITE)
      local a = clock * 10 * side
      ui.circle(cx + math.cos(a) * er * 0.45, ey + math.sin(a) * er * 0.45, er * 0.5, INK)
    else
      local open = mood == "sleepy" and 0.55 or 1
      local big = mood == "surprised" and 1.25 or 1
      ui.circle(cx, ey, er * big, ui.WHITE)
      ui.circle(cx + px, ey + py * open, er * 0.55 * (mood == "surprised" and 0.7 or 1), INK)
      ui.circle(cx + px - er * 0.2, ey + py - er * 0.25, er * 0.18, ui.WHITE)
      if open < 1 then  -- heavy lids
        ui.rect(cx - er - 1, ey - er - 1, er * 2 + 2, er * 0.9, bodyColor)
      end
    end
  end

  if joy or mood == "hungry" then
    for side = -1, 1, 2 do ui.circle(x + side * R * 0.55, y + R * 0.12, R * 0.12, ui.mix(BLUSH, ui.WHITE, 0.2)) end
  end

  local my = y + R * 0.22
  if mood == "surprised" or mood == "hungry" then
    ui.circle(x, my + 2, math.max(2.5, R * (mood == "hungry" and 0.1 + 0.03 * math.sin(clock * 12) or 0.12)), INK)
  elseif mood == "dizzy" then
    ui.stroke(x - R * 0.15, my, x + R * 0.15, my + 2, w, INK)
  elseif mood ~= "asleep" then
    ui.arc(x, my - R * 0.06, R * (joy and 0.24 or 0.18), w, 100, 260, INK)
  end
end

local function drawCrumb()
  local s = 1 + 0.15 * math.sin(clock * 6)
  ui.circle(crumb.x, crumb.y, 9 * s, ui.mix(BG, CRUMB, 0.25))
  ui.circle(crumb.x, crumb.y, 5.5, CRUMB)
  ui.circle(crumb.x - 1.5, crumb.y - 1.5, 1.8, ui.mix(CRUMB, ui.WHITE, 0.6))
end

local function drawMenu(color)
  for i, b in ipairs(BUTTONS) do
    local on = litFor > 0 and lit == i
    ui.circle(b.x, BUTTON_Y, on and 20 or 18, on and ui.DIM or ui.DARK)
    if i == 1 then       -- a little palette: every colour round the edge, this one bigger and in the middle
      local now = colorIndex()
      for k, sw in ipairs(SWATCHES) do
        ui.circle(b.x + sw.dx, BUTTON_Y + sw.dy, k == now and 3.5 or 2.2, sw.color)
      end
      ui.circle(b.x, BUTTON_Y, 5, color)
    elseif i == 2 then   -- a dot as big as it is now
      ui.circle(b.x, BUTTON_Y, 4 + 9 * (saved.size - 15) / 55, color)
    elseif i == 3 then   -- the scene now, in a little window
      local scene = SCENES[saved.scene]
      ui.circle(b.x, BUTTON_Y, 12, scene.bands and scene.bands[BANDS // 2] or scene.base)
      ui.ring(b.x, BUTTON_Y, 12, 1.5, ui.GREY)
      ui.circle(b.x + 4, BUTTON_Y - 4, 3, scene.accent)
    else                 -- a snack
      ui.circle(b.x, BUTTON_Y, 7, CRUMB)
      ui.circle(b.x - 2, BUTTON_Y - 2, 2.2, ui.mix(CRUMB, ui.WHITE, 0.6))
    end
  end
  -- no word under each button, as they do not fit side by side: just what changed, in the middle
  if captionFor > 0 and caption then
    ui.label(BUTTON_Y + 30, caption, ui.mix(BG, ui.WHITE, math.min(1, captionFor * 2)))
  end
end

function draw()
  local color = ui.rgb(saved.color[1], saved.color[2], saved.color[3])
  bodyColor = color
  BG = drawScene(clock)
  for _, r in ipairs(ripples) do
    local p = r.age / 0.6
    ui.ring(r.x, r.y, 6 + 28 * p, 2, ui.mix(color, BG, p))
  end
  if crumb then drawCrumb() end
  local R = size()
  drawBody(R, color)
  drawFace(R)
  for _, b in ipairs(bits) do
    local fade = b.life / b.all
    if b.kind == "heart" then
      drawHeart(b.x, b.y, 0.8 + 0.4 * (1 - fade), ui.mix(BG, HEART, fade))
    elseif b.kind == "spark" then
      ui.circle(b.x, b.y, 2.5 * fade + 1, ui.mix(BG, CRUMB, fade))
    else
      ui.write(b.x, b.y, "z", fade > 0.5 and 2 or 1, ui.mix(BG, saved.scene == "Black" and ui.GREY or ui.WHITE, fade))
    end
  end
  if menuFor > 0 then
    drawMenu(color)
  elseif hintFor > 0 then
    ui.label(212, "HOLD FOR MENU", ui.mix(BG, saved.scene == "Black" and ui.GREY or ui.WHITE, math.min(1, hintFor)))
  end
end

-- ---------- The phone ----------

local WORDS = {
  happy = "Happy", giggle = "Giggling", surprised = "Surprised", sleepy = "Sleepy",
  asleep = "Asleep", dizzy = "Dizzy", hungry = "Hungry", loved = "Loved",
}

-- From page.html. Whatever is returned goes back to the page.
function message(name, value)
  if name == "size" and type(value) == "number" then
    saved.size = math.max(15, math.min(70, value))
    wobble = 1
  elseif name == "color" and type(value) == "table" then
    saved.color = value
    wobble = 1
  elseif name == "scene" and SCENES[value] then
    saved.scene = value
  elseif name == "feed" then
    if not crumb then feed() end
  elseif name == "wake" then
    feel("surprised", 0.8)
  elseif name == "reset" then
    taps = 0
  end
  return { size = saved.size, taps = taps, snacks = saved.snacks, mood = WORDS[mood] or "Happy", scene = saved.scene }
end
