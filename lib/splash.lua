-- the opening: the forest floor cut through. A spore takes in the soil
-- and its threads feel their way up, forking as they go; where each one
-- arrives, a letter of the title grows. Then a signal runs out along the
-- net, each letter lights as it passes, and it climbs on to the surface
-- where mushrooms push up into the air. Silent; any key skips it.

local Title = include("lib/title")

local S = {}

S.DUR = 3.3
local WORD = "mycelium"
local SC = 2
local TY = 18                         -- the title's ascender line
local GROUND = 11                     -- the soil's surface
local SX, SY = 64, 51                 -- where the spore takes
local GROW0, GROW = 0.3, 0.75         -- the threads set out, and take this long
local FILL = 0.3                      -- a letter grows from where its thread arrives
local SIG0, SIG_V = 1.7, 80           -- the signal sets out, at px a second
local SUB0 = 2.35
local UP = { [1] = 1, [5] = 2, [8] = 3 } -- the letters a thread climbs from, to a mushroom of this kind
local STEMS = { 5, 6, 8 }
local CAPS = { { 1, 3, 3 }, { 3, 5, 7 }, { 3, 9 } } -- each kind's cap, its rows' widths

local function ease(x) x = util.clamp(x, 0, 1); return 1 - (1 - x) ^ 3 end
local function smooth(x) x = util.clamp(x, 0, 1); return x * x * (3 - 2 * x) end
local function lv(x) return util.clamp(math.floor(x + 0.5), 0, 15) end

-- the same scatter every time
local function hash(i, k)
  local h = math.sin(i * 12.9898 + k * 78.233) * 43758.5453
  return h - math.floor(h)
end

-- a thread from a to b: a curve that sets out sideways and turns up, with
-- a tremble along it and short side branches, as hyphae grow
local function path(ax, ay, bx, by, seed)
  local p = {}
  local cx, cy = ax + (bx - ax) * 0.8, ay - 2 - hash(seed, 4) * 4
  local N, s = 12, 0
  for j = 0, N do
    local u = j / N
    local x = (1 - u) ^ 2 * ax + 2 * u * (1 - u) * cx + u * u * bx
    local y = (1 - u) ^ 2 * ay + 2 * u * (1 - u) * cy + u * u * by
    local dx = 2 * (1 - u) * (cx - ax) + 2 * u * (bx - cx)
    local dy = 2 * (1 - u) * (cy - ay) + 2 * u * (by - cy)
    local d = math.max(math.sqrt(dx * dx + dy * dy), 1e-6)
    local wob = math.sin(u * math.pi) * (hash(seed * 31 + j, 5) - 0.5) * 3
    x, y = x - dy / d * wob, y + dx / d * wob
    if j > 0 then s = s + math.sqrt((x - p[j][1]) ^ 2 + (y - p[j][2]) ^ 2) end
    p[j + 1] = { x, y, s = s, a = math.atan(dy, dx) }
  end
  p.len = s
  p.branches = {}
  for j = 3, 9, 2 do
    if hash(seed * 7 + j, 6) < 0.75 then
      local q = p[j + 1]
      local a = q.a + ((j % 4 == 1) and 0.9 or -0.9)
      local l = 3 + hash(seed * 7 + j, 7) * 4
      p.branches[#p.branches + 1] = { q[1], q[2], q[1] + math.cos(a) * l, q[2] + math.sin(a) * l, s = q.s }
    end
  end
  return p
end

local function draw_path(p, len)
  if len <= 0 then return end
  screen.move(p[1][1], p[1][2])
  for j = 2, #p do
    local a, b = p[j - 1], p[j]
    if b.s <= len then
      screen.line(b[1], b[2])
    else
      local u = (len - a.s) / math.max(b.s - a.s, 1e-6)
      screen.line(a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u)
      break
    end
  end
  screen.stroke()
end

local function point_at(p, s)
  for j = 2, #p do
    local a, b = p[j - 1], p[j]
    if b.s >= s then
      local u = (s - a.s) / math.max(b.s - a.s, 1e-6)
      return a[1] + (b[1] - a[1]) * u, a[2] + (b[2] - a[2]) * u
    end
  end
  return p[#p][1], p[#p][2]
end

local cells, x0, threads
local function layout()
  if cells then return end
  cells = Title.cell_list(WORD, SC)
  x0 = math.floor(64 - Title.cells(WORD) * SC / 2)
  -- each letter's lowest and highest row, and the middle of each
  local lo, hi, n = {}, {}, 0
  for _, c in ipairs(cells) do
    local i = c[3]
    n = math.max(n, i)
    if not lo[i] or c[2] > lo[i] then lo[i] = c[2] end
    if not hi[i] or c[2] < hi[i] then hi[i] = c[2] end
  end
  local fx, fn, hx, hn = {}, {}, {}, {}
  for _, c in ipairs(cells) do
    local i = c[3]
    if c[2] == lo[i] then fx[i] = (fx[i] or 0) + c[1]; fn[i] = (fn[i] or 0) + 1 end
    if c[2] == hi[i] then hx[i] = (hx[i] or 0) + c[1]; hn[i] = (hn[i] or 0) + 1 end
  end
  -- a thread from the spore to each letter's foot, and from some letters'
  -- tops on up to the surface
  threads = {}
  for i = 1, n do
    local footx, footy = x0 + fx[i] / fn[i] + SC / 2, TY + lo[i] + SC
    local th = path(SX, SY, footx, footy, i)
    th.foot = { footx, footy }
    th.t0 = GROW0 + hash(i, 3) * 0.2
    th.arrive = th.t0 + GROW
    th.sig = SIG0 + th.len / SIG_V
    th.far = 0
    if UP[i] then
      local topx = math.floor(x0 + hx[i] / hn[i] + SC / 2)
      local up = path(topx, TY + hi[i] - 1, topx + math.floor((hash(i, 8) - 0.5) * 6), GROUND + 1, i + 20)
      up.branches = {}
      up.x = topx + math.floor((hash(i, 8) - 0.5) * 6)
      up.kind = UP[i]
      up.t0 = th.arrive + FILL
      up.sig = th.sig
      up.top = th.sig + up.len / SIG_V
      th.up = up
    end
    threads[i] = th
  end
  -- a letter grows out from its foot
  for _, c in ipairs(cells) do
    local th = threads[c[3]]
    c.d = math.sqrt((x0 + c[1] + SC / 2 - th.foot[1]) ^ 2 + (TY + c[2] + SC / 2 - th.foot[2]) ^ 2)
    th.far = math.max(th.far, c.d)
  end
  for _, c in ipairs(cells) do
    local th = threads[c[3]]
    c.t = th.arrive + c.d / th.far * FILL
  end
end

-- a mushroom pushing up at x: u from 0 (nothing yet) to 1 (open)
local function mushroom(x, u, kind, l)
  if u <= 0 then return end
  local h = math.max(1, math.floor(STEMS[kind] * ease(u / 0.6) + 0.5))
  local open = ease((u - 0.3) / 0.7)
  screen.level(lv(l * 0.7))
  screen.rect(x, GROUND - h, 1, h)
  screen.fill()
  local rows = CAPS[kind]
  local y = GROUND - h - #rows
  screen.level(lv(l))
  for r, w in ipairs(rows) do
    local ww = 1 + 2 * math.floor((w - 1) / 2 * open + 0.5)
    screen.rect(x - (ww - 1) / 2, y + r - 1, ww, 1)
    screen.fill()
  end
  -- the fly agaric's spots
  if kind == 2 and open > 0.9 then
    screen.level(lv(l * 0.25))
    screen.rect(x - 2, y + 1, 1, 1)
    screen.rect(x + 1, y + 2, 1, 1)
    screen.fill()
  end
end

-- the signal: a bright pulse at s along p, with a fading trail
local function pulse(p, s, fade)
  if s <= 0 or s > p.len + 1 then return end
  for k, l in ipairs({ 15, 9, 5 }) do
    local d = s - (k - 1) * 2
    if d > 0 then
      local x, y = point_at(p, math.min(d, p.len))
      screen.level(lv(l * fade))
      screen.rect(math.floor(x), math.floor(y), 1, 1)
      screen.fill()
    end
  end
end

function S.draw(t)
  layout()
  screen.clear()
  screen.aa(0)
  screen.line_width(1)
  local fade = util.clamp((S.DUR - t) / 0.4, 0, 1)
  -- the soil, its grains, the surface and the leaves fallen on it
  screen.level(lv(1 * fade))
  screen.rect(0, GROUND + 1, 128, 64 - GROUND - 1)
  screen.fill()
  for i = 1, 45 do
    screen.level(lv((2 + math.floor(hash(i, 12) * 2)) * fade))
    screen.rect(math.floor(hash(i, 10) * 128), math.floor(GROUND + 3 + hash(i, 11) * 42), 1, 1)
    screen.fill()
  end
  screen.level(lv(4 * fade))
  screen.rect(0, GROUND, 128, 1)
  screen.fill()
  screen.level(lv(3 * fade))
  for i = 1, 12 do
    screen.rect(math.floor(hash(i, 13) * 126), GROUND - 1, 2, 1)
  end
  screen.fill()
  -- the threads, dimmer once the title has grown
  local tl = 6 - 3 * smooth((t - 1.5) / 0.5)
  for _, th in ipairs(threads) do
    local grown = th.len * util.clamp((t - th.t0) / GROW, 0, 1)
    screen.level(lv(tl * fade))
    draw_path(th, grown)
    screen.level(lv(math.max(1, tl - 2) * fade))
    for _, b in ipairs(th.branches) do
      local u = util.clamp((grown - b.s) / 5, 0, 1)
      if u > 0 then
        screen.move(b[1], b[2])
        screen.line(b[1] + (b[3] - b[1]) * u, b[2] + (b[4] - b[2]) * u)
        screen.stroke()
      end
    end
    -- the growing tip, bright
    if grown > 0 and grown < th.len then
      local x, y = point_at(th, grown)
      screen.level(lv(13 * fade))
      screen.rect(math.floor(x), math.floor(y), 1, 1)
      screen.fill()
    end
    if th.up then
      screen.level(lv(tl * fade))
      draw_path(th.up, th.up.len * util.clamp((t - th.up.t0) / 0.2, 0, 1))
    end
  end
  -- the spore: it takes with a ring, then stays the net's heart
  if t < GROW0 + 0.1 and lv(10 * (1 - t / (GROW0 + 0.1)) * fade) >= 2 then
    local a = t / (GROW0 + 0.1)
    screen.level(lv(10 * (1 - a) * fade))
    screen.move(SX + 1 + a * 5, SY)
    screen.circle(SX, SY, 1 + a * 5)
    screen.stroke()
  end
  screen.level(lv((t < GROW0 and 15 or 9) * fade))
  screen.rect(SX - 1, SY - 1, 2, 2)
  screen.fill()
  -- the signal running out through the net, and on up to the surface
  for _, th in ipairs(threads) do
    pulse(th, (t - SIG0) * SIG_V, fade)
    if th.up then pulse(th.up, (t - th.up.sig) * SIG_V, fade) end
  end
  -- each letter rings as the signal reaches it (a ring no brighter than
  -- the soil would be a dark one on it: not drawn)
  for _, th in ipairs(threads) do
    local a = t - th.sig
    local l = lv(8 * (1 - a / 0.35) * fade)
    if a >= 0 and l >= 2 then
      local r = 1.5 + a * 18
      screen.level(l)
      screen.move(th.foot[1] + r, th.foot[2])
      screen.circle(th.foot[1], th.foot[2], r)
      screen.stroke()
    end
  end
  -- the title, each letter growing from its foot, lit when the signal comes
  for _, c in ipairs(cells) do
    if t >= c.t then
      local th = threads[c[3]]
      local l = (t >= th.sig or t - c.t < 0.08) and 15 or 11
      screen.level(lv(l * fade))
      screen.rect(x0 + c[1], TY + c[2], SC, SC)
      screen.fill()
    end
  end
  -- the mushrooms, pushing up where the signal comes out
  for _, th in ipairs(threads) do
    if th.up then mushroom(th.up.x, (t - th.up.top) / 0.45, th.up.kind, 12 * fade) end
  end
  -- the line under it
  if t > SUB0 then
    screen.font_face(1)
    screen.font_size(8)
    screen.level(lv(util.clamp((t - SUB0) / 0.35, 0, 1) * 10 * fade))
    screen.move(64, 63)
    screen.text_center("a fungus, and what it carries")
  end
end

return S
