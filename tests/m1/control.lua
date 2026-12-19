-- Milestone 1 test scenario for factorio-arc, run by tests/run_m1.py in a throwaway profile.
--
-- 1. Combat: spawn a Warden through the /arc-warden code path, ring it with biters, and check it
--    fires with no driver, kills them, and walks its patrol loop.
-- 2. Platform: the bot foundry is refused on Nauvis and placeable on a space platform.
-- 3. Orbit: move the player onto a platform parked over Nauvis, put them in remote view of the
--    Warden, spawn a second Warden from orbit and select both with a spidertron remote.
--    With config.wait_click > 0 the scenario then waits for a real remote order from orbit
--    (a person, or a driven mouse, clicks the ground) and checks the mod saw it.
-- Writes script-output/arc-test/results.json and done.txt.

local config = require("config")

local OUT = "arc-test/"
local results = {}
local state = {}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end

local function bot(unit) return remote.call("factorio-arc", "bot", unit) end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function pos(p) return p and string.format("[%.1f, %.1f]", p.x, p.y) or "nil" end

local function finish()
  if state.finished then return end
  state.finished = true
  helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
  helpers.write_file(OUT .. "done.txt", "done")
end

local function prepare_ground(surface)
  surface.request_to_generate_chunks({0, 0}, 4)
  surface.force_generate_chunk_requests()
  local area = {{-80, -80}, {80, 80}}
  for _, e in pairs(surface.find_entities_filtered{area = area}) do
    if e.type ~= "character" then e.destroy() end
  end
  surface.destroy_decoratives{area = area}
  local tiles = {}
  for x = -80, 79 do
    for y = -80, 79 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
  end
  surface.set_tiles(tiles)
end

-- the surface conditions of a prototype, checked against a surface's properties
local function conditions_met(name, surface)
  for _, c in pairs(prototypes.entity[name].surface_conditions or {}) do
    local v = surface.get_property(c.property)
    if v < c.min or v > c.max then return false end
  end
  return true
end

local steps = {}

-- 1. combat
steps[60] = function()
  local p = game.get_player(1)
  local nauvis = game.surfaces.nauvis
  prepare_ground(nauvis)
  game.forces.enemy.kill_all_units()
  if p.character then p.character.destructible = false end
  p.teleport({0, -50})
  game.forces.player.chart(nauvis, {{-128, -128}, {128, 128}})

  local made = remote.call("factorio-arc", "spawn_warden", p.index, 1)
  state.w1 = made[1]
  local w = state.w1 and bot(state.w1)
  check("spawn: /arc-warden path creates a Warden", w ~= nil, w and pos(w.position))
  if not w then return end
  check("spawn: Warden takes the player's colour", game.get_entity_by_unit_number(state.w1).color ~= nil)
  check("spawn: starts with ammo", w.ammo > 0, w.ammo)
  check("patrol: 4-waypoint loop queued on landing", w.waypoints == 4 and w.patrol_size == 4,
    w.waypoints .. " waypoints, patrol size " .. w.patrol_size)
  state.w1_start, state.w1_ammo = w.position, w.ammo

  state.biters = {}
  for i = 1, 16 do
    local a = i / 16 * 2 * math.pi
    local name = (i % 4 == 0) and "medium-biter" or "small-biter"
    local at = {x = w.position.x + 18 * math.cos(a), y = w.position.y + 18 * math.sin(a)}
    state.biters[#state.biters + 1] = nauvis.create_entity{name = name, position = at, force = "enemy"}
  end
end

steps[60 + 900] = function()
  local w = bot(state.w1)
  local dead = 0
  for _, b in pairs(state.biters) do
    if not b.valid then dead = dead + 1 end
  end
  check("combat: Warden survives", w ~= nil and w.health > 0, w and string.format("%.0f / 4000 health", w.health))
  if not w then return end
  check("combat: fires with no driver (ammo used)", w.ammo < state.w1_ammo, state.w1_ammo .. " -> " .. w.ammo)
  check("combat: biters killed", dead >= 12, dead .. " / 16")
  check("combat: kills credited to the Warden", w.kills > 0, w.kills)
  check("patrol: Warden walks its loop", dist(w.position, state.w1_start) > 2,
    pos(state.w1_start) .. " -> " .. pos(w.position))
end

-- 2. platform-only foundry, 3. orbit
steps[60 + 960] = function()
  local p = game.get_player(1)
  local nauvis = game.surfaces.nauvis
  check("foundry: surface conditions refuse Nauvis", not conditions_met("arc-bot-foundry", nauvis))
  local planet_place = nauvis.can_place_entity{name = "arc-bot-foundry", position = {30, 30}, force = "player",
    build_check_type = defines.build_check_type.manual}
  check("info: can_place_entity on Nauvis (manual check)", true, tostring(planet_place))

  local platform_index, failed = remote.call("factorio-arc", "orbit_test", p.index)
  check("orbit: /arc-orbit-test makes a platform and moves the player onto it", platform_index ~= nil, failed)
  state.platform_index = platform_index
end

steps[60 + 1020] = function()
  local p = game.get_player(1)
  local platform = state.platform_index and p.force.platforms[state.platform_index]
  if not platform then return end
  check("orbit: player physically on the platform", p.physical_surface.platform ~= nil, p.physical_surface.name)
  check("orbit: platform parked at Nauvis", platform.space_location and platform.space_location.name == "nauvis",
    platform.space_location and platform.space_location.name)

  local surface = platform.surface
  check("foundry: surface conditions allow the platform", conditions_met("arc-bot-foundry", surface))
  -- the starter pack lays a small floor around the hub: extend it so a 4x4 has room
  local tiles = {}
  for x = -20, 19 do
    for y = 6, 15 do tiles[#tiles + 1] = {name = "space-platform-foundation", position = {x, y}} end
  end
  surface.set_tiles(tiles)
  local floor = surface.count_tiles_filtered{name = "space-platform-foundation"}
  local foundry, tried = nil, 0
  for y = 8, 13 do
    for x = -16, 16, 2 do
      tried = tried + 1
      if surface.can_place_entity{name = "arc-bot-foundry", position = {x, y}, force = "player",
          build_check_type = defines.build_check_type.manual} then
        foundry = surface.create_entity{name = "arc-bot-foundry", position = {x, y}, force = "player"}
        break
      end
    end
    if foundry then break end
  end
  check("foundry: placeable on the platform", foundry ~= nil,
    (foundry and pos(foundry.position) or ("no spot in " .. tried .. " tries")) .. ", " .. floor .. " floor tiles")
  if foundry then
    p.force.recipes["arc-warden"].enabled = true
    local ok, err = pcall(foundry.set_recipe, "arc-warden")
    local recipe = foundry.get_recipe()
    check("foundry: takes the Warden recipe", ok and recipe and recipe.name == "arc-warden",
      ok and (recipe and recipe.name) or err)
  end

  local w1 = game.get_entity_by_unit_number(state.w1)
  if not (w1 and w1.valid) then return end
  p.centered_on = w1
  check("orbit: remote view shows Nauvis from the platform", p.surface.name == "nauvis" and p.physical_surface.platform ~= nil,
    p.surface.name .. " viewed from " .. p.physical_surface.name)
  local made = remote.call("factorio-arc", "spawn_warden", p.index, 1)
  local w2 = made[1] and game.get_entity_by_unit_number(made[1])
  check("orbit: /arc-warden from orbit spawns on the viewed planet", w2 ~= nil and w2.surface.name == "nauvis",
    w2 and w2.surface.name)
  state.w2 = made[1]
  p.cursor_stack.set_stack({name = "spidertron-remote"})
  p.spidertron_remote_selection = w2 and {w1, w2} or {w1}
  p.zoom = 0.6
  state.selected = #(p.spidertron_remote_selection or {})
  check("orbit: remote holds a selection of bots on the planet below", state.selected >= 1, state.selected)
  local wardens = game.surfaces.nauvis.find_entities_filtered{name = "arc-warden"}
  local legs = game.surfaces.nauvis.count_entities_filtered{type = "spider-leg"}
  check("orbit: exactly the 2 spawned Wardens exist", #wardens == 2,
    #wardens .. " Wardens, " .. legs .. " legs")
  state.click_deadline = game.tick + (config.wait_click or 0) * 60
  if (config.wait_click or 0) > 0 then
    helpers.write_file(OUT .. "ready.txt", "remote view of Nauvis from the platform; right-click the ground to send the Wardens")
  end
end

local function poll_click()
  if not state.click_deadline or state.finished then return end
  local orders, per = 0, {}
  for i, unit in pairs({state.w1, state.w2}) do
    local b = unit and bot(unit)
    if b then
      orders = orders + b.orbit_commands
      per[#per + 1] = "Warden " .. i .. ": " .. b.orbit_commands .. " order(s), anchor " .. pos(b.anchor)
    end
  end
  if orders > 0 then
    check("orbit: a remote order from orbit reached the bots", true, table.concat(per, "; "))
    finish()
  elseif game.tick >= state.click_deadline then
    if (config.wait_click or 0) > 0 then
      check("orbit: a remote order from orbit reached the bots", false, "no order within " .. config.wait_click .. " s")
    end
    local p = game.get_player(1)
    check("orbit: remote selection still held", #(p.spidertron_remote_selection or {}) == state.selected,
      #(p.spidertron_remote_selection or {}))
    finish()
  end
end

script.on_event(defines.events.on_tick, function(event)
  local step = steps[event.tick]
  if step then
    local ok, err = pcall(step)
    if not ok then
      check("scenario step at tick " .. event.tick .. " ran", false, err)
      finish()
    end
  end
  if event.tick % 30 == 0 then poll_click() end
  if event.tick > 60 + 1020 + (config.wait_click or 0) * 60 + 600 then finish() end
end)
