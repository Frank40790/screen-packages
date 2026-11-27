-- A dot that is controlled from the package's own page on the phone.

saved.size = saved.size or 40  -- what is in saved is kept for next time
saved.color = saved.color or { 127, 163, 91 }
local taps = 0

function tap(x, y)
  taps = taps + 1
end

-- From page.html. Whatever is returned goes back to the page.
function message(name, value)
  if name == "size" then
    saved.size = math.max(5, math.min(90, value))
  elseif name == "color" then
    saved.color = value
  elseif name == "reset" then
    taps = 0
  end
  return { size = saved.size, taps = taps }
end

function draw()
  ui.circle(120, 125, saved.size, ui.rgb(saved.color[1], saved.color[2], saved.color[3]))
end
