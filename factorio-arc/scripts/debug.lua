-- Debug commands and the remote interface.
--   /arc-spawn <skimmer|salvo|warden> [count]
--                         spawn bots where you are looking (works in remote view of a planet)
--   /arc-warden [count]   the same for Wardens
--   /arc-orbit-test       put a drop-ready test platform over your planet and move you onto it:
--                         a drop bay with a Skimmer wing, a Salvo, 2 Wardens and 2 resupply crates,
--                         a powered command uplink, the designator in hand
--   /arc-status           list your bots, the bot cap, recent drops and the rogue bots on your surface
--   /arc-rogue <skimmer|salvo|warden> [count]
--                         spawn rogue bots where you are looking
--   /arc-rogue-arrival    send rogue bots to land near your character now, with the usual warning
-- In multiplayer only admins may use /arc-spawn, /arc-warden, /arc-orbit-test and the rogue commands.

local bots = require("scripts.bots")
local patrol = require("scripts.patrol")
local uplink = require("scripts.uplink")
local drop = require("scripts.drop")
local picker = require("scripts.picker")
local rogue = require("scripts.rogue")

local debug = {}

local function allowed(player)
  if game.is_multiplayer() and not player.admin then
    player.print({"arc.admin-only"})
    return false
  end
  return true
end

local function fmt(p) return string.format("[%.0f, %.0f]", p.x, p.y) end

-- Spawn bots of a kind where the player is looking (or at position, on that surface). Returns the
-- unit numbers made.
function debug.spawn(player, kind, count, position)
  local made = {}
  local name = bots.ENTITIES[kind]
  if not name then
    player.print({"arc.spawn-unknown", tostring(kind)})
    return made
  end
  local surface = player.surface              -- the surface being viewed, in remote view too
  if surface.platform then
    player.print({"arc.spawn-on-platform"})
    return made
  end
  count = math.max(1, math.min(tonumber(count) or 1, 10))
  local at = position or player.position
  for i = 1, count do
    local spot = {x = at.x + 2 * (i - 1), y = at.y}
    local entity, bot = bots.spawn(name, surface, spot, player.force, player)
    if not entity then
      player.print({"arc.spawn-failed", bot})
      break
    end
    patrol.start(bot)
    made[#made + 1] = entity.unit_number
  end
  if #made > 0 then
    player.print({"arc.spawned", #made, {"entity-name." .. name}, surface.name, fmt(at)})
  end
  return made
end

function debug.spawn_warden(player, parameter) return debug.spawn(player, "warden", parameter) end

-- /arc-spawn <kind> [count]
local function spawn_command(player, parameter)
  local kind, count = (parameter or ""):match("^%s*(%a+)%s*(%d*)")
  return debug.spawn(player, kind, tonumber(count))
end

-- Spawn rogue bots of a kind on surface at position. Returns the unit numbers made.
function debug.spawn_rogue(surface, kind, count, position)
  local made = {}
  count = math.max(1, math.min(tonumber(count) or 1, 20))
  for i = 1, count do
    local entity = rogue.spawn(surface, kind, {x = position.x + 2 * (i - 1), y = position.y})
    if not entity then break end
    made[#made + 1] = entity.unit_number
  end
  return made
end

-- /arc-rogue <kind> [count]
local function rogue_command(player, parameter)
  local kind, count = (parameter or ""):match("^%s*(%a+)%s*(%d*)")
  if not (kind and bots.ENTITIES[kind]) then
    player.print({"arc.spawn-unknown", tostring(kind)})
    return
  end
  if player.surface.platform then
    player.print({"arc.spawn-on-platform"})
    return
  end
  local made = debug.spawn_rogue(player.surface, kind, count, player.position)
  player.print({"arc.rogue-spawned", #made, {"entity-name." .. bots.ENTITIES[kind]}, fmt(player.position)})
end

-- /arc-rogue-arrival
local function arrival_command(player)
  local arrival, why = rogue.incoming(player)
  if not arrival then player.print({"arc.rogue-arrival-refused", why}) end
end

-- what /arc-orbit-test puts in the drop bay
debug.TEST_BAY = {["arc-skimmer-wing"] = 1, ["arc-salvo"] = 1, ["arc-warden"] = 2, ["arc-resupply-crate"] = 2}

-- Put a test platform over the player's planet and move the player onto it. contents: item name to
-- count for the drop bay (default debug.TEST_BAY). Returns the platform, or nil and the failed step.
function debug.orbit_test(player, contents)
  local planet = player.physical_surface.planet
  if not planet then
    player.print({"arc.orbit-test-no-planet"})
    return nil, "no-planet"
  end
  local platform = player.force.create_space_platform
  {
    name = "ARC test",
    planet = planet.name,
    starter_pack = "space-platform-starter-pack",
  }
  if not platform then
    player.print({"arc.orbit-test-failed", "create_space_platform"})
    return nil, "create_space_platform"
  end
  platform.apply_starter_pack()
  storage.test_platforms = storage.test_platforms or {}
  storage.test_platforms[player.index] = platform
  local ground = player.physical_surface
  player.force.chart(ground, {{player.physical_position.x - 96, player.physical_position.y - 96},
                              {player.physical_position.x + 96, player.physical_position.y + 96}})

  -- floor south of the hub, then a stocked drop bay and an uplink on cheat power
  local surface = platform.surface
  local tiles = {}
  for x = -12, 11 do
    for y = 5, 13 do tiles[#tiles + 1] = {name = "space-platform-foundation", position = {x, y}} end
  end
  surface.set_tiles(tiles)
  local force = player.force
  local bay = surface.create_entity{name = drop.BAY, position = {-7.5, 9.5}, force = force, raise_built = true}
  if bay then
    for item, count in pairs(type(contents) == "table" and contents or debug.TEST_BAY) do
      bay.insert({name = item, count = count})
    end
  end
  surface.create_entity{name = uplink.NAME, position = {-3, 9}, force = force, raise_built = true}
  surface.create_entity{name = "medium-electric-pole", position = {-0.5, 7.5}, force = force}
  local power = surface.create_entity{name = "electric-energy-interface", position = {1, 9}, force = force}
  if power then power.destructible = false end

  if not player.enter_space_platform(platform) then
    player.print({"arc.orbit-test-failed", "enter_space_platform"})
    return nil, "enter_space_platform"
  end
  player.cursor_stack.set_stack({name = drop.DESIGNATOR})
  player.print({"arc.orbit-test-ready", planet.prototype.localised_name})
  return platform
end

-- A plain-table snapshot of one bot, for /arc-status and the remote interface.
function debug.snapshot(bot)
  local e = bot.entity
  if not e.valid then return nil end
  return
  {
    unit_number = e.unit_number, kind = bot.kind, surface = e.surface.name,
    position = e.position, anchor = bot.anchor, health = e.health,
    waypoints = #e.autopilot_destinations, patrol_size = e.autopilot_patrol_size,
    ammo = e.get_inventory(defines.inventory.spider_ammo).get_item_count(),
    ammo_slots = (function()
      local inventory, slots = e.get_inventory(defines.inventory.spider_ammo), {}
      for i = 1, #inventory do slots[i] = inventory[i].valid_for_read and inventory[i].count or 0 end
      return slots
    end)(),
    follow_target = e.follow_target and e.follow_target.unit_number, escorting = bot.escorting,
    kills = bot.kills or 0, orbit_commands = bot.orbit_commands or 0, ground_commands = bot.ground_commands or 0,
  }
end

local function status(player)
  local n = 0
  for _, bot in pairs(storage.bots) do
    local e = bot.entity
    if e.valid and e.force == player.force then
      n = n + 1
      player.print({"arc.status-line",
        e.unit_number, bot.kind, e.surface.name, fmt(e.position), fmt(bot.anchor),
        #e.autopilot_destinations, e.autopilot_patrol_size, bot.kills or 0,
        bot.orbit_commands or 0, bot.ground_commands or 0})
    end
  end
  if n == 0 then player.print({"arc.status-none"}) end
  for _, kind in ipairs(bots.ORDER) do
    local used, cap = drop.usage(player.force, kind)
    player.print({"arc.status-cap", {"entity-name." .. bots.ENTITIES[kind]}, used, cap, uplink.powered(player.force)})
  end
  for i, d in ipairs(storage.drops) do
    if i > 5 then break end
    player.print({"arc.status-drop", {"entity-name." .. bots.ENTITIES[d.kind]}, d.surface, fmt(d.aim), fmt(d.landed),
      string.format("%.1f", (d.tick - d.launched_tick) / 60)})
  end
  for _, r in pairs(storage.rogues) do
    local e = r.entity
    if e.valid and e.surface == player.surface then
      player.print({"arc.status-rogue", e.unit_number, r.kind, fmt(e.position), r.phase,
        r.prey and r.prey.valid and r.prey.player and r.prey.player.name or "-", r.volleys})
    end
  end
end

-- Run fn(player, parameter) for a console command, if the player may use debug commands.
local function command(fn, check)
  return function(event)
    local player = game.get_player(event.player_index)
    if player and (not check or allowed(player)) then fn(player, event.parameter) end
  end
end

function debug.register_commands()
  commands.add_command("arc-spawn", {"arc.cmd-spawn"}, command(spawn_command, true))
  commands.add_command("arc-warden", {"arc.cmd-warden"}, command(debug.spawn_warden, true))
  commands.add_command("arc-orbit-test", {"arc.cmd-orbit-test"}, command(function(p) debug.orbit_test(p) end, true))
  commands.add_command("arc-status", {"arc.cmd-status"}, command(status, false))
  commands.add_command("arc-rogue", {"arc.cmd-rogue"}, command(rogue_command, true))
  commands.add_command("arc-rogue-arrival", {"arc.cmd-rogue-arrival"}, command(arrival_command, true))
end

-- remote.call("factorio-arc", ...): the same paths as the commands, for tests and other mods.
function debug.register_interface()
  remote.add_interface("factorio-arc",
  {
    spawn_warden = function(player_index, count)
      return debug.spawn_warden(game.get_player(player_index), count)
    end,
    spawn = function(player_index, kind, count, position)
      return debug.spawn(game.get_player(player_index), kind, count, position)
    end,
    orbit_test = function(player_index, contents)
      local platform, failed = debug.orbit_test(game.get_player(player_index), contents)
      return platform and platform.index, failed
    end,
    -- bot follows the entity with unit number target
    escort = function(unit_number, target)
      local bot = storage.bots[unit_number]
      local entity = game.get_entity_by_unit_number(target)
      if not (bot and entity) then return false end
      patrol.escort(bot, entity)
      return true
    end,
    -- send a bot to a position, as a remote order would
    send = function(unit_number, position)
      local bot = storage.bots[unit_number]
      if not (bot and bot.entity.valid) then return false end
      patrol.send(bot, position)
      return true
    end,
    pick = function(player_index, kind) picker.set(game.get_player(player_index), kind) end,
    picker_buttons = function(player_index)
      local frame = game.get_player(player_index).gui.left["arc-drop-picker"]
      if not frame then return nil end
      local buttons = {}
      for _, b in pairs(frame.children[1].children) do
        buttons[#buttons + 1] = {name = b.name, number = b.number, toggled = b.toggled}
      end
      return buttons
    end,
    bot = function(unit_number)
      local bot = storage.bots[unit_number]
      return bot and debug.snapshot(bot)
    end,
    -- the designator's path, without the drag: {ok, result = the bot kind or a localised reason}
    drop = function(player_index, surface_name, position, kind)
      local ok, result = drop.request(game.get_player(player_index), game.surfaces[surface_name], position, kind)
      return {ok = ok, result = result}
    end,
    drops = function() return storage.drops end,
    pods_in_flight = function() return table_size(storage.pods) end,
    rule_ok = function(kind, surface_name)
      local ok, why = drop.rule_ok(kind, game.surfaces[surface_name])
      return {ok = ok, why = why}
    end,
    usage = function(force_name, kind)
      local used, cap = drop.usage(game.forces[force_name], kind)
      return {used = used, cap = cap}
    end,
    -- rogue bots
    rogue_spawn = function(surface_name, kind, count, position)
      return debug.spawn_rogue(game.surfaces[surface_name], kind, count, position)
    end,
    rogue = function(unit_number)
      local r = storage.rogues[unit_number]
      return r and rogue.snapshot(r)
    end,
    rogues = function()
      local list = {}
      for _, r in pairs(storage.rogues) do list[#list + 1] = rogue.snapshot(r) end
      return list
    end,
    rogue_log = function() return storage.rogue_log end,
    rogue_arrivals = function() return storage.rogue_arrivals end,
    rogue_next = function(player_index) return storage.rogue_next[player_index] end,
    rogue_arrival = function(player_index)
      local arrival, why = rogue.incoming(game.get_player(player_index))
      return {arrival = arrival, why = why}
    end,
    rogue_group = function(surface_name)
      local group, evolution = rogue.group_for(game.surfaces[surface_name])
      return {group = group, evolution = evolution}
    end,
    -- stand in for a map setting (nil to use the setting again)
    rogue_override = function(key, value) storage.rogue_overrides[key] = value; rogue.update_relations() end,
    rogue_schedule = function() rogue.schedule() end,
    rogue_step = function() rogue.step() end,
  })
end

-- Count remote orders by where the player stood: on a platform (from orbit) or on the ground.
-- This is how milestone 1 records whether the remote reaches the planet from orbit.
function debug.on_player_used_spidertron_remote(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local from_orbit = player.physical_surface.platform ~= nil
  for _, entity in pairs(player.spidertron_remote_selection or {}) do
    local bot = bots.get(entity)
    if bot then
      if from_orbit then
        bot.orbit_commands = (bot.orbit_commands or 0) + 1
      else
        bot.ground_commands = (bot.ground_commands or 0) + 1
      end
    end
  end
  if from_orbit then
    player.print({"arc.remote-from-orbit", #(player.spidertron_remote_selection or {}), fmt(event.position)})
  end
end

-- Count kills per bot, to see that it fires.
function debug.on_entity_died(event)
  local bot = bots.get(event.cause)
  if bot then bot.kills = (bot.kills or 0) + 1 end
end

return debug
