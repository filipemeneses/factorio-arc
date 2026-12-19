-- Rogue bots (milestone 5): Skimmers, Salvos and Wardens on a hostile force, arc-rogue. They arrive
-- near players on planets, patrol where they land, hunt a player character they detect, and warn
-- before every volley: a red aim line and a warning sound, then a short burst of fire, then a pause.
-- They are the player's bots on another force, so they drop the same salvage when destroyed.
--
-- No on_tick handler: a timer every 5 ticks lands due arrivals and steps a sixth of the rogue bots,
-- so each rogue steps every 0.5 s and the work is spread over the ticks between. A timer every
-- minute schedules arrivals.
--
-- storage.rogues[unit_number] = {entity, kind, anchor, phase, phase_end, target, prey, last_seen,
--                                dest, volleys, first_aim_tick}
-- storage.rogue_arrivals = list of {surface, position, group, tick, player_index}, not landed yet
-- storage.rogue_next[player_index] = tick of that player's next arrival
-- storage.rogue_log = the last 50 events, newest last: {event, unit, kind, tick, ...}

local bots = require("scripts.bots")
local patrol = require("scripts.patrol")
local drop = require("scripts.drop")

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
-- height = where the aim line starts, above the bot's ground position.
rogue.KINDS =
{
  skimmer = {detect = 40, keep = 8, aim = 60, fire = 150, cool = 90, height = 2.5, sound = "arc-lock-on"},
  salvo = {detect = 50, keep = 24, aim = 120, fire = 120, cool = 240, height = 3, sound = "arc-lock-on-heavy"},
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

-- The warning: a red line from the bot to its target and a sound, for as long as it aims.
local function aim(r, k, target, tick)
  local e = r.entity
  r.phase, r.phase_end, r.target = "aim", tick + k.aim, target
  rendering.draw_line
  {
    surface = e.surface, from = {entity = e, offset = {0, -k.height}}, to = target,
    color = {r = 1, g = 0.1, b = 0.05, a = 0.85}, width = 2, time_to_live = k.aim,
  }
  rendering.draw_circle
  {
    surface = e.surface, target = target, radius = 1, color = {r = 1, g = 0.1, b = 0.05, a = 0.85},
    width = 2, time_to_live = k.aim,
  }
  e.surface.play_sound{path = k.sound, position = e.position}
  r.first_aim_tick = r.first_aim_tick or tick
  log_event({event = "aim", unit = e.unit_number, kind = r.kind, tick = tick, target = target.name,
             target_unit = target.unit_number})
end

local function step_one(r, tick, prey_list)
  local e = r.entity
  local k = rogue.KINDS[r.kind]
  local here = e.position
  hunt(r, k, here, prey_list)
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
  if not r or r.prey then return end
  if #event.vehicle.autopilot_destinations > 0 then return end
  patrol.start(r)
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
    color = e.color,
  }
end

return rogue
