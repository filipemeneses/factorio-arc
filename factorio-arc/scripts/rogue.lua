-- Rogue bots (milestone 5): Skimmers, Salvos and Wardens on a hostile force, arc-rogue. They arrive
-- near players on planets, patrol where they land, hunt a player character they detect, and warn
-- before every volley: a red aim line and a warning sound, then a short burst of fire, then a pause.
-- They are the player's bots on another force, so they drop the same salvage when destroyed.
--
-- A Salvo fights in waves instead. It ranges: it aims from afar, nose on its target, and fires 1 or
-- 2 rockets. After a pause it pushes: it flies at the target with the aim line on it and fires 4
-- rockets on the way in, then pulls back to its distance, still facing it. Hit by an enemy, it backs
-- away from the attacker, waits, and starts again from the ranging shots. The script fires its
-- rockets itself (rogue_shots), so a wave fires exactly so many, at the target it aimed at.
--
-- No on_tick handler: a timer every 5 ticks lands due arrivals and steps a sixth of the rogue bots,
-- so each rogue steps every 0.5 s and the work is spread over the ticks between. A timer every
-- minute schedules arrivals.
--
-- storage.rogues[unit_number] = {entity, kind, anchor, phase, phase_end, target, prey, last_seen,
--                                dest, volleys, first_aim_tick, marks (the aim line and ring),
--                                Salvo: wave ("range" or "push"), next_wave, steer, rearm}
-- storage.rogue_shots = list of {unit, tick, target, tube}: a Salvo's rockets still to fire
-- storage.rogue_arrivals = list of {surface, position, group, tick, player_index}, not landed yet
-- storage.rogue_next[player_index] = tick of that player's next arrival
-- storage.rogue_log = the last 50 events, newest last: {event, unit, kind, tick, ...}

local bots = require("scripts.bots")
local patrol = require("scripts.patrol")
local drop = require("scripts.drop")
local flight = require("scripts.flight")

local rogue = {}

rogue.FORCE = "arc-rogue"
rogue.COLOR = {r = 0.85, g = 0.12, b = 0.1}
rogue.STEP = 5                  -- ticks between timer calls
rogue.SLICES = 6                -- each call steps one slice of the rogues: each rogue every 30 ticks
rogue.SCHEDULE = 3600           -- ticks between arrival checks
rogue.ARRIVAL_WARNING = 600     -- ticks from the arrival message to the landing
rogue.ARRIVAL_DISTANCE = {60, 90}

-- Per kind, in tiles and ticks: how far it sees a player, how far it keeps from one it hunts, and its
-- volley rhythm (aim = the warning before it fires, fire = how long it fires, cool = the pause after).
-- height = where the aim line starts, above the bot's ground position (the Salvo's: its launchers);
-- a line on an entity is drawn from its torso, the prototype's height up, so it starts that less.
-- waves (the Salvo): rockets in a ranging shot and a push, ticks between rockets, the push's warning,
-- how close a push goes, the pause after ranging (cool follows a push), and when hit: how far it
-- backs off, for how long, how long it waits before the next wave, and how soon it backs off again.
rogue.KINDS =
{
  skimmer = {detect = 40, keep = 8, aim = 60, fire = 150, cool = 90, height = 2.5, sound = "arc-lock-on"},
  salvo =
  {
    detect = 50, keep = 26, aim = 120, cool = 180, height = 0.6, sound = "arc-lock-on-heavy",
    waves = {range = {1, 2}, push = 4, gap = 25, push_aim = 90, close = 12, pause = 90,
             back = 14, retreat = 150, regroup = 300, rearm = 900},
  },
  warden = {detect = 32, keep = 14, aim = 90, fire = 180, cool = 120, height = 1.8, sound = "arc-spin-up"},
}
rogue.LOSE = 1.5   -- a hunt ends when the prey is this many times the detection range away

-- what arrives, by enemy evolution on the surface
rogue.GROUPS =
{
  {evolution = 0.6, group = {"skimmer", "skimmer", "skimmer", "salvo", "warden"}},
  {evolution = 0.3, group = {"skimmer", "skimmer", "skimmer", "salvo"}},
  {evolution = 0, group = {"skimmer", "skimmer", "skimmer"}},
}

local SETTINGS =
{
  arrivals = "arc-rogue-arrivals",
  first = "arc-rogue-first-arrival",
  interval = "arc-rogue-interval",
  max = "arc-rogue-max",
  fight_biters = "arc-rogue-fight-biters",
}

-- A setting's value; a test can override it through the remote interface.
function rogue.setting(key)
  local override = storage.rogue_overrides and storage.rogue_overrides[key]
  if override ~= nil then return override end
  return settings.global[SETTINGS[key]].value
end

local function dist(a, b)
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

local function log_event(entry)
  local log = storage.rogue_log
  log[#log + 1] = entry
  if #log > 50 then table.remove(log, 1) end
end

-- the weapon range of each kind, read from its guns
local ranges = {}
local function range(kind)
  if not ranges[kind] then
    local r = 0
    for _, gun in pairs(prototypes.entity[bots.ENTITIES[kind]].guns or {}) do
      r = math.max(r, gun.attack_parameters.range)
    end
    ranges[kind] = r
  end
  return ranges[kind]
end

------------------------------------------------------------------------------------------------
-- Force
------------------------------------------------------------------------------------------------

function rogue.force()
  return game.forces[rogue.FORCE]
end

-- Biters and rogues leave each other alone unless the setting says they fight.
function rogue.update_relations()
  local force, enemy = rogue.force(), game.forces.enemy
  if not (force and enemy) then return end
  local peace = not rogue.setting("fight_biters")
  force.set_cease_fire(enemy, peace)
  enemy.set_cease_fire(force, peace)
end

function rogue.init()
  storage.rogues = storage.rogues or {}
  storage.rogue_arrivals = storage.rogue_arrivals or {}
  storage.rogue_next = storage.rogue_next or {}
  storage.rogue_log = storage.rogue_log or {}
  storage.rogue_overrides = storage.rogue_overrides or {}
  storage.rogue_shots = storage.rogue_shots or {}
  if not rogue.force() then game.create_force(rogue.FORCE) end
  rogue.force().custom_color = rogue.COLOR
  rogue.update_relations()
end

function rogue.on_runtime_mod_setting_changed(event)
  if event.setting == SETTINGS.fight_biters then rogue.update_relations() end
end

------------------------------------------------------------------------------------------------
-- Rogue bots
------------------------------------------------------------------------------------------------

local function set_targeting(entity, on)
  entity.vehicle_automatic_targeting_parameters = {auto_target_without_gunner = on, auto_target_with_gunner = on}
end

-- Create a rogue bot of a kind near position. Returns the entity, or nil and a reason.
function rogue.spawn(surface, kind, position)
  local name = bots.ENTITIES[kind]
  if not name then return nil, "unknown-bot" end
  local spot = surface.find_non_colliding_position(name, position, 24, 0.5)
  if not spot then return nil, "no-room" end
  local entity = surface.create_entity
  {
    name = name, position = spot, force = rogue.FORCE, create_build_effect_smoke = true, raise_built = true,
  }
  if not entity then return nil, "no-room" end
  entity.color = rogue.COLOR
  flight.attach(entity)           -- a Salvo's body, in rogue red
  bots.fill_ammo(entity, kind)
  set_targeting(entity, false)    -- it fires only in a volley, after the warning
  local r = {entity = entity, kind = kind, anchor = spot, phase = "idle", phase_end = 0, volleys = 0}
  storage.rogues[entity.unit_number] = r
  script.register_on_object_destroyed(entity)
  patrol.start(r)
  return entity, r
end

function rogue.get(entity)
  return entity and entity.valid and entity.unit_number and storage.rogues[entity.unit_number]
end

-- Rogues on a surface.
function rogue.count(surface)
  local n = 0
  for _, r in pairs(storage.rogues) do
    if r.entity.valid and r.entity.surface == surface then n = n + 1 end
  end
  return n
end

-- Player characters a rogue on this surface could hunt.
local function prey_on(surface, force)
  local list = {}
  for _, player in pairs(game.connected_players) do
    local c = player.character
    if c and c.valid and c.surface == surface and force.is_enemy(c.force) then list[#list + 1] = c end
  end
  return list
end


-- Hunt: follow the nearest player character within detection range, keeping k.keep tiles from it;
-- when it gets away, search where it was last seen.
local function hunt(r, k, here, prey_list)
  local e = r.entity
  local prey = r.prey
  if prey and not (prey.valid and dist(here, prey.position) <= k.detect * rogue.LOSE) then
    r.prey, r.dest = nil, nil
    r.anchor = r.last_seen or here
    log_event({event = "lost", unit = e.unit_number, kind = r.kind, tick = game.tick})
    patrol.start(r)
    return
  end
  if not prey then
    local best = k.detect
    for _, c in pairs(prey_list) do
      local d = dist(here, c.position)
      if d <= best then prey, best = c, d end
    end
    if not prey then return end
    r.prey = prey
    log_event({event = "hunt", unit = e.unit_number, kind = r.kind, tick = game.tick,
               player = prey.player and prey.player.index})
  end
  local p = prey.position
  r.last_seen = {x = p.x, y = p.y}
  if r.steer then return end          -- a Salvo pushing in or backing off steers itself
  local d = dist(here, p)
  if d > k.keep + 2 then
    local dest = {x = p.x + (here.x - p.x) / d * k.keep, y = p.y + (here.y - p.y) / d * k.keep}
    if not r.dest or dist(dest, r.dest) > 3 or #e.autopilot_destinations == 0 then
      e.autopilot_patrol_size = 0
      e.autopilot_destination = nil
      e.add_autopilot_destination(dest)
      r.dest = dest
    end
  elseif #e.autopilot_destinations > 0 then
    e.autopilot_patrol_size = 0
    e.autopilot_destination = nil     -- close enough: hold here
    r.dest = nil
  end
end

-- What a rogue aims at: the nearest player character in range, else the nearest enemy military
-- target in range (a turret, a player's bot, a biter when they fight).
local function find_target(r, here, prey_list)
  local reach = range(r.kind)
  local best, target = reach, nil
  for _, c in pairs(prey_list) do
    local d = dist(here, c.position)
    if d <= best then target, best = c, d end
  end
  if target then return target end
  return r.entity.surface.find_nearest_enemy{position = here, max_distance = reach, force = rogue.FORCE}
end

-- The warning: a red line from the bot to its target and a sound, for as long as it aims (warn
-- ticks, k.aim by default) and linger ticks more.
local function aim(r, k, target, tick, warn, linger)
  local e = r.entity
  warn = warn or k.aim
  local ttl = warn + (linger or 0)
  r.phase, r.phase_end, r.target = "aim", tick + warn, target
  r.marks =
  {
    rendering.draw_line
    {
      surface = e.surface, from = {entity = e, offset = {0, e.prototype.height - k.height}}, to = target,
      color = {r = 1, g = 0.1, b = 0.05, a = 0.85}, width = 2, time_to_live = ttl,
    },
    rendering.draw_circle
    {
      surface = e.surface, target = target, radius = 1, color = {r = 1, g = 0.1, b = 0.05, a = 0.85},
      width = 2, time_to_live = ttl,
    },
  }
  e.surface.play_sound{path = k.sound, position = e.position}
  r.first_aim_tick = r.first_aim_tick or tick
  log_event({event = "aim", unit = e.unit_number, kind = r.kind, tick = tick, target = target.name,
             target_unit = target.unit_number})
end

------------------------------------------------------------------------------------------------
-- Salvo waves
------------------------------------------------------------------------------------------------

-- The Salvo's launcher tubes in its model (prototypes/flyers.lua): side, up, all 0.11 tiles behind
-- the centre. A point of the model shows at (x cos a + y sin a, 0.707 (x sin a - y cos a - z)) from
-- the drone's position for a facing a, where its launchers' rockets start.
local SALVO_TUBES = {{-0.51, 0.96}, {0.51, 0.96}, {-0.35, 0.83}, {0.35, 0.83}}
local TUBE_AHEAD = -0.11

local function launch(r, target, tube)
  local e = r.entity
  local a = e.torso_orientation * 2 * math.pi
  local s, c = math.sin(a), math.cos(a)
  local side, up = SALVO_TUBES[tube][1], SALVO_TUBES[tube][2]
  local p = e.position
  local from = {x = p.x + side * c + TUBE_AHEAD * s, y = p.y + 0.7071 * (side * s - TUBE_AHEAD * c - up)}
  local surface = e.surface
  surface.create_entity
  {
    name = "rocket", position = from, target = target, source = e, force = e.force, speed = 0.1,
    max_range = range(r.kind) * 1.5,
  }
  surface.create_entity{name = "explosion-hit", position = from}
  surface.play_sound{path = "arc-salvo-launch", position = from}
end

-- Fire the rockets that are due.
local function fire_shots(tick)
  local shots = storage.rogue_shots
  for i = #shots, 1, -1 do
    local shot = shots[i]
    if tick >= shot.tick then
      table.remove(shots, i)
      local r = storage.rogues[shot.unit]
      if r and r.entity.valid and shot.target.valid then launch(r, shot.target, shot.tube) end
    end
  end
end

local function drop_shots(r)
  local shots, unit = storage.rogue_shots, r.entity.unit_number
  for i = #shots, 1, -1 do
    if shots[i].unit == unit then table.remove(shots, i) end
  end
end

local function clear_marks(r)
  for _, mark in pairs(r.marks or {}) do
    if mark.valid then mark.destroy() end
  end
  r.marks = nil
end

-- Fly to spot, where a Salvo steers itself (steer: "push", "pull" or "retreat").
local function steer(r, spot, how)
  local e = r.entity
  e.autopilot_patrol_size = 0
  e.autopilot_destination = nil
  e.add_autopilot_destination(spot)
  r.steer, r.dest = how, nil
end

-- A spot at distance d from target's position, on this side of it.
local function standoff(here, target, d)
  local p = target.position
  local gap = math.max(dist(here, p), 0.1)
  return {x = p.x + (here.x - p.x) / gap * d, y = p.y + (here.y - p.y) / gap * d}
end

-- A wave or a retreat is over: back to hunting its prey, or to patrolling.
local function stand_down(r, phase, ticks, tick)
  r.phase, r.phase_end, r.steer, r.target = phase, tick + ticks, nil, nil
  flight.face(r.entity, nil)
  if not r.prey then patrol.start(r) end
end

local function back_off(r, k, from, tick)
  local w, e = k.waves, r.entity
  drop_shots(r)
  clear_marks(r)
  local here, p = e.position, from.position
  local gap = math.max(dist(here, p), 0.1)
  steer(r, {x = here.x + (here.x - p.x) / gap * w.back, y = here.y + (here.y - p.y) / gap * w.back}, "retreat")
  flight.face(e, from)              -- nose on the attacker: it leans back as it backs away
  r.phase, r.phase_end, r.target = "retreat", tick + w.retreat, nil
  r.next_wave, r.rearm = "range", tick + w.rearm
  log_event({event = "retreat", unit = e.unit_number, kind = r.kind, tick = tick, from = from.name})
end

local function step_waves(r, k, tick, here, prey_list)
  local w, e = k.waves, r.entity
  if r.phase == "idle" then
    local target = find_target(r, here, prey_list)
    if not target then return end
    flight.face(e, target)
    if r.next_wave == "push" then
      r.wave = "push"
      aim(r, k, target, tick, w.push_aim, w.push * w.gap)
      steer(r, standoff(here, target, w.close), "push")
    else
      r.wave = "range"
      aim(r, k, target, tick)
    end
    return
  end
  local t = r.target
  if r.steer == "push" and t and t.valid and dist(here, t.position) > w.close + 2 then
    steer(r, standoff(here, t, w.close), "push")     -- keep after a moving target
  end
  if tick < r.phase_end then return end
  if r.phase == "aim" then
    if t and t.valid and dist(here, t.position) <= range(r.kind) + (r.wave == "push" and 12 or 2) then
      local n = r.wave == "push" and w.push or math.random(w.range[1], w.range[2])
      for i = 1, n do
        table.insert(storage.rogue_shots, {unit = e.unit_number, tick = tick + (i - 1) * w.gap, target = t, tube = (i - 1) % 4 + 1})
      end
      r.phase, r.phase_end = "fire", tick + (n - 1) * w.gap + 10
      r.volleys = r.volleys + 1
      log_event({event = "fire", unit = e.unit_number, kind = r.kind, tick = tick, wave = r.wave, rockets = n})
    else
      r.next_wave = "range"
      stand_down(r, "idle", 0, tick)
    end
  elseif r.phase == "fire" then
    bots.fill_ammo(e, r.kind)
    if r.wave == "range" then
      r.next_wave = "push"
      r.phase, r.phase_end = "cool", tick + w.pause
    else
      r.next_wave = "range"
      r.phase, r.phase_end = "cool", tick + k.cool
      if t and t.valid and dist(here, t.position) < k.keep - 2 then
        steer(r, standoff(here, t, k.keep), "pull")   -- pull back to its distance, still facing it
      end
    end
  elseif r.phase == "retreat" then
    stand_down(r, "regroup", w.regroup, tick)
  else                                 -- the end of a cool or a regroup
    stand_down(r, "idle", 0, tick)
  end
end

local function step_one(r, tick, prey_list)
  local e = r.entity
  local k = rogue.KINDS[r.kind]
  local here = e.position
  hunt(r, k, here, prey_list)
  if k.waves then return step_waves(r, k, tick, here, prey_list) end
  if r.phase == "idle" then
    local target = find_target(r, here, prey_list)
    if target then aim(r, k, target, tick) end
  elseif tick >= r.phase_end then
    if r.phase == "aim" then
      local t = r.target
      if t and t.valid and dist(here, t.position) <= range(r.kind) + 2 then
        r.phase, r.phase_end = "fire", tick + k.fire
        r.volleys = r.volleys + 1
        set_targeting(e, true)
        log_event({event = "fire", unit = e.unit_number, kind = r.kind, tick = tick})
      else
        r.phase = "idle"
      end
    elseif r.phase == "fire" then
      set_targeting(e, false)
      bots.fill_ammo(e, r.kind)        -- rogues never run dry
      r.phase, r.phase_end = "cool", tick + k.cool
    else
      r.phase = "idle"
    end
    if r.phase ~= "aim" then r.target = nil end
  end
end

------------------------------------------------------------------------------------------------
-- Arrivals
------------------------------------------------------------------------------------------------

-- The group that arrives on surface at its enemy evolution, without kinds its drop rules forbid,
-- cut to fit the surface's room under the cap.
function rogue.group_for(surface)
  local evolution = game.forces.enemy.get_evolution_factor(surface)
  local group = {}
  for _, g in ipairs(rogue.GROUPS) do
    if evolution >= g.evolution then
      for _, kind in ipairs(g.group) do
        if drop.rule_ok(kind, surface) then group[#group + 1] = kind end
      end
      break
    end
  end
  local room = rogue.setting("max") - rogue.count(surface)
  while #group > math.max(room, 0) do table.remove(group) end
  return group, evolution
end

-- Plan an arrival near a player's character: warn them, then land the group ARRIVAL_WARNING ticks
-- later. Returns the arrival, or nil and a reason.
function rogue.incoming(player)
  local c = player.character
  if not (c and c.valid) then return nil, "no-character" end
  local surface = c.surface
  if surface.platform or not surface.planet then return nil, "not-on-planet" end
  if surface.peaceful_mode then return nil, "peaceful" end
  local group = rogue.group_for(surface)
  if #group == 0 then return nil, "none-allowed" end
  local angle = math.random() * 2 * math.pi
  local d = rogue.ARRIVAL_DISTANCE[1] + math.random() * (rogue.ARRIVAL_DISTANCE[2] - rogue.ARRIVAL_DISTANCE[1])
  local position = {x = c.position.x + d * math.cos(angle), y = c.position.y + d * math.sin(angle)}
  surface.request_to_generate_chunks(position, 1)
  local arrival =
  {
    surface = surface.index, position = position, group = group, tick = game.tick + rogue.ARRIVAL_WARNING,
    player_index = player.index, planned = game.tick,
  }
  table.insert(storage.rogue_arrivals, arrival)
  rendering.draw_circle
  {
    surface = surface, target = position, radius = 6, color = {r = 1, g = 0.1, b = 0.05, a = 0.6},
    width = 4, draw_on_ground = true, time_to_live = rogue.ARRIVAL_WARNING,
  }
  player.print({"arc.rogue-incoming", #group, string.format("[gps=%.0f,%.0f,%s]", position.x, position.y, surface.name)})
  log_event({event = "incoming", tick = game.tick, player = player.index, count = #group, position = position})
  return arrival
end

local function land(arrival)
  local surface = game.surfaces[arrival.surface]
  if not surface then return end
  local chunk = {x = math.floor(arrival.position.x / 32), y = math.floor(arrival.position.y / 32)}
  if not surface.is_chunk_generated(chunk) then
    surface.request_to_generate_chunks(arrival.position, 0)
    surface.force_generate_chunk_requests()
  end
  local made = {}
  for i, kind in ipairs(arrival.group) do
    local a = i * 2 * math.pi / #arrival.group
    local spot = {x = arrival.position.x + 3 * math.cos(a), y = arrival.position.y + 3 * math.sin(a)}
    local entity = rogue.spawn(surface, kind, spot)
    if entity then made[#made + 1] = entity end
  end
  arrival.landed = #made
  if #made == 0 then return end
  surface.create_entity{name = "big-explosion", position = arrival.position}
  local player = game.get_player(arrival.player_index)
  if player and player.connected then
    player.add_custom_alert(made[1], {type = "virtual", name = "signal-alert"}, {"arc.rogue-landed", #made}, true)
  end
  log_event({event = "landed", tick = game.tick, player = arrival.player_index, count = #made,
             units = (function() local u = {} for _, e in pairs(made) do u[#u + 1] = e.unit_number end return u end)()})
end

-- Every minute: plan an arrival near each player whose time has come.
function rogue.schedule()
  if not rogue.setting("arrivals") then return end
  local tick = game.tick
  if tick < rogue.setting("first") * 3600 then return end
  local interval = rogue.setting("interval") * 3600
  for _, player in pairs(game.connected_players) do
    local due = storage.rogue_next[player.index]
    if not due or tick >= due then
      local arrival, why = rogue.incoming(player)
      -- not on a planet, or nothing may land: try again next minute
      if arrival or why == "none-allowed" then
        storage.rogue_next[player.index] = tick + math.floor(interval * (0.75 + 0.5 * math.random()))
      end
    end
  end
end

------------------------------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------------------------------

-- Every 5 ticks: land due arrivals, then step the rogues of one slice (all of them when slice is
-- nil, for tests).
function rogue.step(slice)
  local tick = game.tick
  local pending = storage.rogue_arrivals
  for i = #pending, 1, -1 do
    if tick >= pending[i].tick then
      land(table.remove(pending, i))
    end
  end
  if not next(storage.rogues) then return end
  fire_shots(tick)
  local force = rogue.force()
  local prey = {}
  for id, r in pairs(storage.rogues) do
    if not slice or id % rogue.SLICES == slice then
      local e = r.entity
      if e.valid then
        local surface = e.surface
        prey[surface.index] = prey[surface.index] or prey_on(surface, force)
        step_one(r, tick, prey[surface.index])
      else
        storage.rogues[id] = nil
      end
    end
  end
end

function rogue.on_nth_tick(event)
  rogue.step((event.tick / rogue.STEP) % rogue.SLICES)
end

function rogue.on_spider_command_completed(event)
  local r = rogue.get(event.vehicle)
  if not r or r.prey or r.steer then return end
  if #event.vehicle.autopilot_destinations > 0 then return end
  patrol.start(r)
end

-- A rogue Salvo hit by an enemy backs away from it, at most once every waves.rearm ticks.
function rogue.on_entity_damaged(event)
  local r = rogue.get(event.entity)
  local w = r and rogue.KINDS[r.kind].waves
  if not w or r.phase == "retreat" or game.tick < (r.rearm or 0) then return end
  local from = event.cause
  if not (from and from.valid) then from = r.prey and r.prey.valid and r.prey or r.target end
  if not (from and from.valid) or from.force == r.entity.force then return end
  back_off(r, rogue.KINDS[r.kind], from, game.tick)
end

function rogue.on_object_destroyed(event)
  if event.useful_id and storage.rogues then storage.rogues[event.useful_id] = nil end
end

-- A plain-table snapshot of one rogue, for tests and /arc-status.
function rogue.snapshot(r)
  local e = r.entity
  if not e.valid then return nil end
  local t = e.vehicle_automatic_targeting_parameters
  return
  {
    unit_number = e.unit_number, kind = r.kind, surface = e.surface.name, force = e.force.name,
    position = e.position, anchor = r.anchor, health = e.health, phase = r.phase, volleys = r.volleys,
    first_aim_tick = r.first_aim_tick, targeting = t and t.auto_target_without_gunner,
    prey = r.prey and r.prey.valid and r.prey.unit_number or nil, last_seen = r.last_seen,
    waypoints = #e.autopilot_destinations, patrol_size = e.autopilot_patrol_size,
    ammo = e.get_inventory(defines.inventory.spider_ammo).get_item_count(),
    color = e.color, wave = r.wave, steer = r.steer, pose = flight.pose(e), orientation = e.torso_orientation,
    throttle = flight.throttle(e),
  }
end

return rogue
