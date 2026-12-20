-- Salvo flight poses. A drone dips its nose to fly forward and lifts it to back away, but the engine
-- draws a spider-vehicle's body one way per facing, hovering or flying. So the Salvo's prototype
-- draws only its shadow and lights, and this script draws its body: three render objects per Salvo
-- (main, the colour mask, glow), each an animation of 64 frames, one per facing (prototypes/flyers.lua).
-- Every INTERVAL ticks it shows the frame for the drone's facing, in the pose for how it moves along
-- that facing: level when it hovers or drifts, forward when it flies ahead, back when it backs away.
--
-- A rogue Salvo backing off keeps its nose on what it backs away from (scripts/rogue.lua sets face),
-- so it leans back. Left alone the engine turns a spider's torso toward where it walks.
--
-- Momentum: a spider-vehicle starts at full speed and stops dead. So the script also holds each
-- Salvo's throttle, a sticker that lets it fly at n/20 of its speed (arc-throttle-n,
-- prototypes/flyers.lua). From rest it speeds up at ACCEL; it slows down at BRAKE to stop where
-- its orders end, or to CORNER of its speed at each corner of a patrol loop. It lifts its nose as
-- it brakes. The engine eases a spider to a lower throttle at about 0.0017 tiles a tick per tick
-- (tests/waves), so BRAKE stays under that and the drone arrives slow; it stops dead at its
-- destination whatever its speed.
--
-- storage.flight[unit_number] = {entity, objects = {main, mask, glow}, pose, frame, x, y, since,
--                                face = an entity or position to turn toward, or nil,
--                                throttle (0 to 1), level (the sticker's n, 20 for none), sticker,
--                                braking}

local flight = {}

flight.NAME = "arc-salvo"
flight.INTERVAL = 2
flight.LAYERS = {"main", "mask", "glow"}
flight.DEFAULT_COLOR = {r = 1, g = 0.5, b = 0, a = 0.5}   -- a spider-vehicle's mask colour when it has none

local LEAN = 0.08    -- tiles a tick along its facing: it leans forward above this, back below minus this
local LEVEL = 0.04   -- and levels out again once it is slower than this
local HOLD = 12      -- ticks a pose holds before it may change again
local TURN = 0.02    -- most of a turn the torso makes in INTERVAL ticks toward what it faces

local TOP_SPEED = 0.23           -- tiles a tick: a Salvo with no throttle (tests/waves measures it)
local ACCEL = TOP_SPEED / 90     -- tiles a tick gained each tick: 1.5 s from rest to top speed
local BRAKE = 0.0014             -- tiles a tick lost each tick: 2.7 s and 19 tiles from top speed to rest
local LAG = 16                   -- ticks the engine takes to follow a lower throttle: it brakes that much early
local ARRIVE = 1.9               -- tiles short of a destination where the engine counts it reached
local FLARE = 0.6                -- braking below this throttle, it lifts its nose
local SLOWEST = 0.1              -- the throttle it starts from
local CORNER = 0.5               -- the throttle at a corner of a patrol loop
local STEPS = 20                 -- throttle stickers: arc-throttle-1 to 19, n/20 of top speed

local function frame_of(orientation)
  return math.floor(orientation * 64 + 0.5) % 64
end

-- A render object on an entity is drawn from the entity's torso, one height up for a spider-vehicle
-- (measured in game), and the sheets are placed from the drone's ground point: offset them down.
local function draw(f)
  local e = f.entity
  local ground = {entity = e, offset = {0, e.prototype.height}}
  local color = e.color or flight.DEFAULT_COLOR
  for i, layer in ipairs(flight.LAYERS) do
    local old = f.objects[i]
    if old and old.valid then old.destroy() end
    f.objects[i] = rendering.draw_animation
    {
      animation = flight.NAME .. "-" .. f.pose .. "-" .. layer,
      target = ground, surface = e.surface, render_layer = "air-object",
      animation_speed = 0, animation_offset = f.frame,
      tint = layer == "mask" and color or nil,
    }
  end
end

-- Draw a Salvo's body (once: again only replaces it). Call after its colour is set.
function flight.attach(e)
  if not (e and e.valid and e.name == flight.NAME) then return nil end
  local f = storage.flight[e.unit_number]
  if not f then
    local p = e.position
    f = {entity = e, objects = {}, pose = "level", frame = frame_of(e.torso_orientation), x = p.x, y = p.y,
         since = game.tick, throttle = SLOWEST}
    storage.flight[e.unit_number] = f
  end
  draw(f)
  if not (f.sticker and f.sticker.valid) then      -- it starts slow from its first order
    f.level = math.ceil(SLOWEST * STEPS - 0.001)
    f.sticker = e.surface.create_entity{name = "arc-throttle-" .. f.level, position = e.position, target = e}
  end
  return f
end

-- Turn toward what the drone should face (an entity or a position), or stop doing so with nil.
function flight.face(e, what)
  local f = e and e.valid and storage.flight[e.unit_number]
  if f then f.face = what end
end

-- The pose a Salvo shows now: "level", "forward" or "back".
function flight.pose(e)
  local f = e and e.valid and storage.flight[e.unit_number]
  return f and f.pose
end

-- Its throttle now, 0 to 1 of top speed.
function flight.throttle(e)
  local f = e and e.valid and storage.flight[e.unit_number]
  return f and f.throttle
end

-- Every Salvo, on every surface: bodies for those that came before this script (old saves).
function flight.init()
  storage.flight = storage.flight or {}
  for _, surface in pairs(game.surfaces) do
    for _, e in pairs(surface.find_entities_filtered{name = flight.NAME}) do
      local f = storage.flight[e.unit_number]
      if not (f and f.objects[1] and f.objects[1].valid) then flight.attach(e) end
    end
  end
end

local function turn_toward(e, f)
  local what = f.face
  if type(what) == "userdata" then
    if not what.valid then f.face = nil return end
    what = what.position
  end
  local p = e.position
  local want = math.atan2(what.x - p.x, p.y - what.y) / (2 * math.pi) % 1
  local o = e.torso_orientation
  local d = (want - o + 0.5) % 1 - 0.5
  e.torso_orientation = (o + math.max(-TURN, math.min(TURN, d))) % 1
end

local function dist(a, b)
  return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- How far the drone flies before it must have slowed down, and the throttle it may have there:
-- the end of its orders (0), or the next corner of its patrol loop (CORNER). Nil when it follows.
local function stretch(e, p)
  local queue = e.autopilot_destinations
  if #queue == 0 then return nil end
  if e.autopilot_patrol_size > 0 then return dist(p, queue[1]), CORNER end
  local d, from = 0, p
  for _, q in ipairs(queue) do
    d, from = d + dist(from, q), q
  end
  return d, 0
end

-- Speed up toward top speed, no faster than it can still slow down in time, and put on the
-- throttle sticker for that.
local function throttle(f, e, p)
  local want = SLOWEST
  f.braking = false
  if #e.autopilot_destinations > 0 or e.follow_target then
    local now = f.throttle or SLOWEST
    local up = math.min(1, now + ACCEL * flight.INTERVAL / TOP_SPEED)
    local d, finish = stretch(e, p)
    if d then d = math.max(0, d - (finish == 0 and ARRIVE or 0) - (e.speed or 0) * LAG) end
    local cap = d and math.sqrt((finish * TOP_SPEED) ^ 2 + 2 * BRAKE * d) / TOP_SPEED or 1
    want = math.max(SLOWEST, math.min(up, cap))
    f.braking = want < now - 0.001 and want < FLARE
  end
  f.throttle = want
  local level = math.min(STEPS, math.ceil(want * STEPS - 0.001))
  local sticker = f.sticker
  if level == f.level and (level == STEPS or (sticker and sticker.valid)) then return end
  if sticker and sticker.valid then sticker.destroy() end
  f.sticker = level < STEPS and e.surface.create_entity{name = "arc-throttle-" .. level, position = p, target = e} or nil
  f.level = level
end

local function update(f, tick)
  local e = f.entity
  if f.face then turn_toward(e, f) end
  local o = e.torso_orientation
  local p = e.position
  throttle(f, e, p)
  local a = o * 2 * math.pi
  local along = ((p.x - f.x) * math.sin(a) - (p.y - f.y) * math.cos(a)) / flight.INTERVAL
  f.x, f.y = p.x, p.y
  local pose = f.pose
  if tick - f.since >= HOLD then
    if along < -LEAN or (f.braking and along > LEVEL) then pose = "back"   -- backing away, or pulling up
    elseif along > LEAN then pose = "forward"
    elseif math.abs(along) < LEVEL then pose = "level" end
  end
  local frame = frame_of(o)
  local objects = f.objects
  if pose ~= f.pose or not objects[1].valid then
    f.pose, f.frame, f.since = pose, frame, tick
    draw(f)
  elseif frame ~= f.frame then
    f.frame = frame
    for i = 1, #objects do objects[i].animation_frame = frame end
  end
end

function flight.on_nth_tick(event)
  for unit, f in pairs(storage.flight) do
    if f.entity.valid then
      update(f, event.tick)
    else
      storage.flight[unit] = nil   -- its render objects went with it
    end
  end
end

return flight
