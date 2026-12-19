-- Milestone 2 test scenario for factorio-arc (orbital drop), run by tests/run.py m2.
--
-- 1. Drop rules on Nauvis, Aquilo and a platform surface.
-- 2. /arc-orbit-test builds a drop-ready platform: drop bay with 2 Wardens, powered uplink.
-- 3. Refusals: uncharted spot, a platform as target, the uplink cap.
-- 4. A drop through the designator's code path lands a Warden on the aimed spot.
-- 5. A second uplink raises the cap; the second drop lands too; an empty bay refuses.
-- 6. A platform moved to another planet refuses drops to Nauvis.
-- 7. With config.wait_click > 0: a real drag of the designator in remote view drops a Warden
--    where the drag was centred.
-- Writes script-output/arc-test/results.json and done.txt.

local config = require("config")

local OUT = "arc-test/"
local results = {}
local state = {}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end

local function arc(fn, ...) return remote.call("factorio-arc", fn, ...) end

local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end

local function pos(p) return p and string.format("[%.1f, %.1f]", p.x, p.y) or "nil" end

local function reason(r) return type(r) == "table" and tostring(r[1]) or tostring(r) end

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

-- Run fn once a drop newer than `count` has landed, or fail after `seconds`.
local waits = {}
local function wait_for_landing(count, seconds, name, fn)
  waits[#waits + 1] = {count = count, deadline = game.tick + seconds * 60, name = name, fn = fn}
end

local function poll_waits()
  for i = #waits, 1, -1 do
    local w = waits[i]
    local drops = arc("drops")
    if #drops > w.count then
      table.remove(waits, i)
      local ok, err = pcall(w.fn, drops[1])
      if not ok then check(w.name .. " ran", false, err); finish() end
    elseif game.tick > w.deadline then
      table.remove(waits, i)
      check(w.name, false, "no landing in time")
      finish()
    end
  end
end

local function landed_check(name, d)
  check(name .. ": lands on the aimed spot", dist(d.aim, d.landed) <= 1.0,
    "aimed " .. pos(d.aim) .. ", landed " .. pos(d.landed) .. ", " .. string.format("%.1f s", (d.tick - d.launched_tick) / 60))
  local unit = d.units[1]
  local bot = unit and arc("bot", unit)
  check(name .. ": the pod becomes a Warden", bot ~= nil and bot.surface == "nauvis", bot and pos(bot.position))
  if bot then
    check(name .. ": the Warden starts its patrol", bot.waypoints == 4 and bot.patrol_size == 4,
      bot.waypoints .. " waypoints, patrol size " .. bot.patrol_size)
  end
  local leftovers = game.surfaces.nauvis.count_entities_filtered{name = "cargo-pod-container", position = d.landed, radius = 4}
  check(name .. ": no cargo container left behind", leftovers == 0, leftovers)
end

local steps = {}

steps[60] = function()
  local p = game.get_player(1)
  local nauvis = game.surfaces.nauvis
  prepare_ground(nauvis)
  game.forces.enemy.kill_all_units()
  game.map_settings.enemy_expansion.enabled = false
  if p.character then p.character.destructible = false end
  game.forces.player.chart(nauvis, {{-96, -96}, {96, 96}})

  local r = arc("rule_ok", "warden", "nauvis")
  check("rules: Warden may drop on Nauvis", r.ok)
  game.planets.aquilo.create_surface()
  r = arc("rule_ok", "warden", "aquilo")
  check("rules: Warden may drop on Aquilo (gravity 15)", r.ok)
  r = arc("rule_ok", "skimmer", "aquilo")
  check("rules: Skimmer may drop on Aquilo (lift 20)", r.ok)
  r = arc("rule_ok", "salvo", "aquilo")
  check("rules: Salvo refused on Aquilo (lift 20 < 50)", not r.ok, reason(r.why))
end

steps[120] = function()
  local p = game.get_player(1)
  local platform_index, failed = arc("orbit_test", p.index, {["arc-warden"] = 2})
  check("setup: /arc-orbit-test builds a drop-ready platform", platform_index ~= nil, failed)
  state.platform = platform_index and p.force.platforms[platform_index]
end

steps[180] = function()
  local p = game.get_player(1)
  local platform = state.platform
  if not platform then return end
  local surface = platform.surface
  local bay = surface.find_entities_filtered{name = "arc-drop-bay"}[1]
  state.bay = bay
  check("setup: drop bay holds 2 Wardens", bay and bay.get_item_count("arc-warden") == 2, bay and bay.get_item_count("arc-warden"))
  local u = arc("usage", "player", "warden")
  check("cap: one powered uplink allows 1 Warden", u.used == 0 and u.cap == 1, u.used .. " / " .. u.cap)
  check("setup: designator in hand", p.cursor_stack.valid_for_read and p.cursor_stack.name == "arc-drop-designator")

  local r = arc("drop", p.index, "nauvis", {x = 2000, y = 2000})
  check("refuse: uncharted spot", not r.ok and reason(r.result) == "arc.drop-not-charted", reason(r.result))
  r = arc("drop", p.index, surface.name, {x = 0, y = 0})
  check("refuse: a platform as target", not r.ok and reason(r.result) == "arc.drop-not-planet", reason(r.result))

  state.aim1 = {x = 12.5, y = 6.5}
  r = arc("drop", p.index, "nauvis", state.aim1)
  check("drop 1: launches", r.ok, r.ok and r.result or reason(r.result))
  check("drop 1: takes the Warden from the bay", bay.get_item_count("arc-warden") == 1, bay.get_item_count("arc-warden"))
  check("drop 1: one pod in flight", arc("pods_in_flight") == 1, arc("pods_in_flight"))
  r = arc("drop", p.index, "nauvis", {x = -12, y = 6})
  check("refuse: cap counts the Warden still falling", not r.ok and reason(r.result) == "arc.drop-cap", reason(r.result))

  wait_for_landing(0, 90, "drop 1", function(d)
    landed_check("drop 1", d)
    -- a second powered uplink raises the cap
    surface.create_entity{name = "arc-command-uplink", position = {-3, 11}, force = p.force, raise_built = true}
    state.second_uplink_tick = game.tick
  end)
end

local function second_drop()
  local p = game.get_player(1)
  local u = arc("usage", "player", "warden")
  check("cap: a second uplink allows 2 Wardens", u.used == 1 and u.cap == 2, u.used .. " / " .. u.cap)
  state.aim2 = {x = -14.5, y = 9.5}
  local r = arc("drop", p.index, "nauvis", state.aim2)
  check("drop 2: launches under the raised cap", r.ok, r.ok and r.result or reason(r.result))
  r = arc("drop", p.index, "nauvis", {x = 0, y = 20})
  check("refuse: empty drop bay", not r.ok and reason(r.result) == "arc.drop-bay-empty", reason(r.result))
  wait_for_landing(1, 90, "drop 2", function(d)
    landed_check("drop 2", d)
    -- move the platform: drops to Nauvis must now be refused
    state.bay.insert({name = "arc-warden", count = 1})
    state.platform.space_location = "vulcanus"
    local r2 = arc("drop", p.index, "nauvis", {x = 0, y = 20})
    check("refuse: platform not parked over the target planet", not r2.ok and reason(r2.result) == "arc.drop-not-over-planet",
      reason(r2.result))
    state.platform.space_location = "nauvis"
    state.ready_for_drag = game.tick + 30
  end)
end

local function setup_drag()
  local p = game.get_player(1)
  local platform = state.platform
  -- a third uplink so the cap leaves room for one more Warden
  platform.surface.create_entity{name = "arc-command-uplink", position = {2, 12}, force = p.force, raise_built = true}
  p.cursor_stack.set_stack({name = "arc-drop-designator"})
  p.set_controller{type = defines.controllers.remote, surface = "nauvis", position = {x = 0, y = -20}}
  p.zoom = 0.5
  check("drag setup: remote view of Nauvis from the platform",
    p.surface.name == "nauvis" and p.physical_surface.platform ~= nil, p.surface.name .. " from " .. p.physical_surface.name)
  state.drag_deadline = game.tick + config.wait_click * 60
  helpers.write_file(OUT .. "ready.txt",
    "remote view of Nauvis from the platform, designator in hand; drag it over a spot on the ground")
  wait_for_landing(2, config.wait_click + 90, "drag drop", function(d)
    landed_check("drag drop (real input)", d)
    finish()
  end)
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
  if state.second_uplink_tick and event.tick == state.second_uplink_tick + 30 then
    local ok, err = pcall(second_drop)
    if not ok then check("second drop ran", false, err); finish() end
  end
  if state.ready_for_drag and event.tick == state.ready_for_drag then
    if (config.wait_click or 0) > 0 then
      local ok, err = pcall(setup_drag)
      if not ok then check("drag setup ran", false, err); finish() end
    else
      finish()
    end
  end
  if event.tick % 30 == 0 then poll_waits() end
  if event.tick > 60 * 60 * 6 + (config.wait_click or 0) * 60 then
    check("scenario finished in time", false)
    finish()
  end
end)
