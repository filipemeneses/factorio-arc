-- Art and placement check for the Bot foundry and the Bot assembler, run by tests/run.py foundry.
--
-- Parks a space platform at Nauvis (the mod's orbit_test), lays floor and places, west to east: the
-- electromagnetic plant (the vanilla 4x4 crafter), the foundry, the assembler and an assembling
-- machine 3 (the vanilla 3x3 crafter), all powered. The foundry builds a Warden, the assembler a
-- Skimmer wing. Checks: both are refused on Nauvis and allowed on the platform and work; the
-- assembler refuses the heavy Warden and the foundry takes light bots too; the first technology
-- unlocks the assembler, Missile drones the foundry. Along the floor's south edge stand the other
-- Space Age platform buildings, for comparison: a thruster and an asteroid collector (both need the
-- edge), a crusher, the cryogenic plant, the foundry, a recycler and a chemical plant.
-- The drop bay and the command uplink stand between the rows: bay-uplink.png, and uplink-<n>.png (4
-- frames, 40 ticks apart: the dish turns while powered).
-- Pictures in script-output/arc-test/: platform.png (both rows at 32 px a tile, the game's default
-- zoom), platform-row1.png and platform-row2.png (64 px a tile, the sprites' full resolution),
-- foundry-close.png (64 px a tile), foundry-row.png (beside the peers, 32 px a tile),
-- foundry-night.png (at midnight: the lamps, lasers and their light), foundry-laser-<n>.png (16
-- frames at night, 8 ticks apart: one cycle of the three laser rams firing in turn),
-- foundry-anim-<n>.png (8 frames, 32 ticks apart: the cradle turns) and foundry-idle.png (no
-- ingredients left: the cradle stops), assembler-close.png, assembler-night.png and
-- assembler-laser-<n>.png (8 frames at night, 8 ticks apart). Writes results.json, notes.txt and done.txt.

local OUT = "arc-test/"
local results, notes, state = {}, {}, {}
local FOUNDRY, PEER_W, ASSEMBLER, PEER_E = {0, 12}, {-7, 12}, {5.5, 12.5}, {10.5, 12.5}
local BAY, UPLINK = {-5.5, 20.5}, {-1, 20}
local FLOOR = {x = {-17, 14}, y = {6, 27}}       -- the south edge is at y = 28: open space beyond
-- the Space Age platform buildings along the south edge (name, position, direction)
local LINEUP =
{
  {"thruster", {-14, 25.5}},
  {"asteroid-collector", {-9.5, 27.5}, defines.direction.south},
  {"crusher", {-6, 26.5}},
  {"cryogenic-plant", {-1.5, 25.5}},
  {"foundry", {4.5, 25.5}},
  {"recycler", {8, 26}},
  {"chemical-plant", {11.5, 26.5}},
}
local ANIM_START, ANIM_STEP, ANIM_COUNT = 700, 32, 8
local LASER_START, LASER_STEP, LASER_COUNT = 470, 8, 16     -- 2 animation frames apart: 32 frames in all

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end

local function conditions_met(name, surface)
  for _, c in pairs(prototypes.entity[name].surface_conditions or {}) do
    local v = surface.get_property(c.property)
    if v < c.min or v > c.max then return false end
  end
  return true
end

local function status_name(e)
  for k, v in pairs(defines.entity_status) do if v == e.status then return k end end
  return tostring(e.status)
end

local function shot(name, position, zoom, resolution, daytime)
  game.take_screenshot
  {
    surface = state.surface, position = position, resolution = resolution, zoom = zoom,
    path = OUT .. name .. ".png", show_entity_info = false, hide_clouds = true, daytime = daytime or 0,
    force_render = true, anti_alias = true,
  }
end

local function feed(e, recipe, crafts)
  local ok, err = pcall(e.set_recipe, recipe)
  if not ok then return false, err end
  local inv = e.get_inventory(defines.inventory.crafter_input)
  for _, ing in pairs(prototypes.recipe[recipe].ingredients) do
    if ing.type == "item" then inv.insert{name = ing.name, count = ing.amount * crafts} end
  end
  return true
end

local steps = {}

steps[60] = function()
  local p = game.get_player(1)
  if p.character then p.character.destructible = false end
  check("foundry: surface conditions refuse Nauvis", not conditions_met("arc-bot-foundry", game.surfaces.nauvis))
  check("assembler: surface conditions refuse Nauvis", not conditions_met("arc-bot-assembler", game.surfaces.nauvis))
  local function unlocks(tech, recipe)
    for _, e in pairs(prototypes.technology[tech].effects) do
      if e.type == "unlock-recipe" and e.recipe == recipe then return true end
    end
    return false
  end
  check("the first technology unlocks the assembler", unlocks("arc-orbital-bot-foundry", "arc-bot-assembler"))
  check("Missile drones unlocks the foundry", unlocks("arc-missile-drones", "arc-bot-foundry")
    and not unlocks("arc-orbital-bot-foundry", "arc-bot-foundry"))
  local index, failed = remote.call("factorio-arc", "orbit_test", p.index)
  check("a platform parked at Nauvis", index ~= nil, failed)
  state.platform_index = index
end

steps[120] = function()
  local p = game.get_player(1)
  local platform = state.platform_index and p.force.platforms[state.platform_index]
  if not platform then return end
  local surface = platform.surface
  state.surface = surface
  check("foundry: surface conditions allow the platform", conditions_met("arc-bot-foundry", surface))
  local tiles = {}
  for x = FLOOR.x[1], FLOOR.x[2] do
    for y = FLOOR.y[1], FLOOR.y[2] do tiles[#tiles + 1] = {name = "space-platform-foundation", position = {x, y}} end
  end
  surface.set_tiles(tiles)
  local placed = {}
  for _, b in ipairs(LINEUP) do
    local ok, ent = pcall(surface.create_entity, {name = b[1], position = b[2], direction = b[3], force = "player"})
    placed[#placed + 1] = b[1] .. (ok and ent and " placed" or (" not placed: " .. tostring(ent)))
  end
  notes[#notes + 1] = "Space Age lineup: " .. table.concat(placed, "; ")
  local manual = defines.build_check_type.manual
  check("foundry: placeable on the platform floor",
    surface.can_place_entity{name = "arc-bot-foundry", position = FOUNDRY, force = "player", build_check_type = manual})
  local f = surface.create_entity{name = "arc-bot-foundry", position = FOUNDRY, force = "player"}
  local w = surface.create_entity{name = "electromagnetic-plant", position = PEER_W, force = "player"}
  local e = surface.create_entity{name = "assembling-machine-3", position = PEER_E, force = "player"}
  check("assembler: placeable on the platform floor",
    surface.can_place_entity{name = "arc-bot-assembler", position = ASSEMBLER, force = "player", build_check_type = manual})
  local a = surface.create_entity{name = "arc-bot-assembler", position = ASSEMBLER, force = "player"}
  state.assembler = a
  check("assembler: built", a and a.valid)
  if a then
    for _, r in pairs({"arc-skimmer-wing", "arc-warden", "arc-salvo"}) do p.force.recipes[r].enabled = true end
    local heavy, err = pcall(a.set_recipe, "arc-warden")
    local got = a.get_recipe()
    local cats = {}
    for c in pairs(prototypes.entity["arc-bot-assembler"].crafting_categories) do cats[#cats + 1] = c end
    notes[#notes + 1] = string.format("assembler set_recipe(arc-warden): %s %s; recipe now %s; categories %s; warden in %s",
      tostring(heavy), tostring(err), got and got.name or "none", table.concat(cats, ","),
      table.concat(prototypes.recipe["arc-warden"].categories or {prototypes.recipe["arc-warden"].category}, ","))
    check("assembler: refuses the Warden", not (got and got.name == "arc-warden"))
    local ok, err = feed(a, "arc-skimmer-wing", 2)
    check("assembler: takes the Skimmer wing recipe", ok, err)
  end
  for name, at in pairs({["arc-drop-bay"] = BAY, ["arc-command-uplink"] = UPLINK}) do
    check(name .. ": placeable on the platform floor",
      surface.can_place_entity{name = name, position = at, force = "player", build_check_type = manual})
    local b = surface.create_entity{name = name, position = at, force = "player"}
    check(name .. ": built", b and b.valid)
    if name == "arc-command-uplink" then state.uplink = b end
  end
  surface.create_entity{name = "substation", position = {0, 17}, force = "player"}
  surface.create_entity{name = "substation", position = {8, 17}, force = "player"}
  surface.create_entity{name = "substation", position = {-9, 17}, force = "player"}
  local eei = surface.create_entity{name = "electric-energy-interface", position = {3, 18}, force = "player"}
  if eei then eei.power_production = 1e9; eei.electric_buffer_size = 1e10 end
  state.foundry = f
  check("foundry: built", f and f.valid)
  if f then
    p.force.recipes["arc-warden"].enabled = true
    p.force.recipes["arc-skimmer-wing"].enabled = true
    local light = pcall(f.set_recipe, "arc-skimmer-wing")
    check("foundry: takes the light Skimmer wing too", light)
    local ok, err = feed(f, "arc-warden", 1)
    check("foundry: takes the Warden recipe", ok, err)
    local b = f.selection_box
    notes[#notes + 1] = string.format("foundry selection box (%.2f, %.2f) to (%.2f, %.2f)",
      b.left_top.x - f.position.x, b.left_top.y - f.position.y, b.right_bottom.x - f.position.x, b.right_bottom.y - f.position.y)
  end
  if w then
    p.force.recipes["electronic-circuit"].enabled = true
    local ok, err = feed(w, "electronic-circuit", 400)
    notes[#notes + 1] = "electromagnetic plant recipe: " .. tostring(ok and "electronic-circuit" or err)
  end
  if e then feed(e, "iron-gear-wheel", 400) end
  p.teleport({0, 30}, surface)
end

steps[420] = function()
  local f = state.foundry
  if not (f and f.valid) then return end
  check("foundry: working", f.status == defines.entity_status.working, status_name(f))
  local a = state.assembler
  if a and a.valid then
    check("assembler: working", a.status == defines.entity_status.working, status_name(a))
    shot("assembler-close", {ASSEMBLER[1], ASSEMBLER[2] - 0.8}, 2, {768, 704})
    shot("assembler-night", {ASSEMBLER[1], ASSEMBLER[2] - 0.8}, 2, {768, 704}, 0.5)
  end
  local u = state.uplink
  check("arc-command-uplink: working", u and u.valid and u.status == defines.entity_status.working, u and u.valid and status_name(u))
  shot("bay-uplink", {-3.5, 20}, 2, {1024, 640})
  shot("foundry-close", {FOUNDRY[1], FOUNDRY[2] - 1}, 2, {1024, 896})
  shot("foundry-row", {2, FOUNDRY[2] - 1}, 1, {1600, 640})
  shot("platform", {-1.5, 18}, 1, {2048, 1408})
  shot("platform-row1", {2, FOUNDRY[2] - 1}, 2, {3072, 896})
  shot("platform-row2", {-2.5, 25}, 2, {4096, 896})
  shot("foundry-night", {FOUNDRY[1], FOUNDRY[2] - 1}, 2, {1024, 896}, 0.5)
end

for n = 1, LASER_COUNT do
  steps[LASER_START + (n - 1) * LASER_STEP] = function()
    if state.foundry and state.foundry.valid then
      shot("foundry-laser-" .. n, {FOUNDRY[1], FOUNDRY[2] - 1.2}, 2, {512, 448}, 0.5)
    end
    if n <= 8 and state.assembler and state.assembler.valid then
      shot("assembler-laser-" .. n, {ASSEMBLER[1], ASSEMBLER[2] - 0.8}, 2, {384, 352}, 0.5)
    end
  end
end

for n = 1, ANIM_COUNT do
  steps[ANIM_START + (n - 1) * ANIM_STEP] = function()
    if state.foundry and state.foundry.valid then
      shot("foundry-anim-" .. n, {FOUNDRY[1], FOUNDRY[2] - 1.5}, 2, {640, 640})
    end
  end
end

for n = 1, 4 do
  steps[701 + n * 40] = function() shot("uplink-" .. n, {UPLINK[1], UPLINK[2] - 0.4}, 2, {384, 384}) end
end

local IDLE = ANIM_START + ANIM_COUNT * ANIM_STEP + 30
steps[IDLE] = function()
  local f = state.foundry
  if not (f and f.valid) then return end
  f.get_inventory(defines.inventory.crafter_input).clear()
  f.set_recipe(nil)
end

steps[IDLE + 120] = function()
  local f = state.foundry
  if f and f.valid then
    notes[#notes + 1] = "foundry status with no recipe: " .. status_name(f)
    shot("foundry-idle", {FOUNDRY[1], FOUNDRY[2] - 1}, 2, {1024, 896})
  end
  helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
  helpers.write_file(OUT .. "notes.txt", table.concat(notes, "\n") .. "\n")
end

steps[IDLE + 180] = function()
  state.finished = true
  helpers.write_file(OUT .. "done.txt", "done")
end

script.on_event(defines.events.on_tick, function(event)
  if state.finished then return end
  local step = steps[event.tick]
  if step then step() end
end)
