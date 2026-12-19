-- Milestone 4 test scenario for factorio-arc (salvage and resupply), run by tests/run.py m4.
--
-- The whole loop, scripted, on two planets: build -> drop -> resupply -> die -> salvage -> rocket up
-- -> rebuild -> drop again.
-- Nauvis: a Skimmer wing, a Salvo and a Warden land 60 tiles apart. Resupply crates land on an empty
-- spot (everything spills), on the Salvo (rockets in, magazines spill) and on the Warden (magazines
-- up to a full slot, the rest spills). All bots die and drop their parts; a rocket takes the parts
-- to the platform hub; the foundry rebuilds the wing, the Salvo and the Warden from them; the
-- rebuilt wing drops on Nauvis again.
-- Vulcanus: the platform moves there; the rebuilt Salvo and Warden drop, a crate refills the
-- Warden, both die, a rocket from Vulcanus takes their parts up, the foundry rebuilds the Warden
-- and it drops on Vulcanus again.
-- Runs at game speed 8. Writes script-output/arc-test/results.json and done.txt.

local OUT = "arc-test/"
local SPEED = 8

local AIM =
{
  wing = {x = 0.5, y = 40.5},
  salvo = {x = -30.5, y = 0.5},
  warden = {x = 30.5, y = 0.5},
  empty = {x = 0.5, y = -40.5},
}
local SILO = {x = 52.5, y = -40.5}
local FOUNDRY = {x = 4.5, y = 9.5}       -- on the test platform, inside its pole's supply area
local BAY = {x = -7.5, y = 9.5}

local results = {}
local state = {}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end

local function arc(fn, ...) return remote.call("factorio-arc", fn, ...) end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function pos(p) return p and string.format("[%.1f, %.1f]", p.x, p.y) or "nil" end
local function reason(r) return type(r) == "table" and tostring(r[1]) or tostring(r) end
local function entity(unit) return unit and game.get_entity_by_unit_number(unit) end
local function list(t)
  local keys, out = {}, {}
  for k in pairs(t or {}) do keys[#keys + 1] = k end
  table.sort(keys)
  for _, k in ipairs(keys) do out[#out + 1] = k .. " " .. t[k] end
  return #out > 0 and table.concat(out, ", ") or "none"
end

local function finish()
  if state.finished then return end
  state.finished = true
  game.speed = 1
  helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
  helpers.write_file(OUT .. "done.txt", "done")
end

------------------------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------------------------

local function flatten(surface, tile, radius)
  surface.request_to_generate_chunks({0, 0}, math.ceil(radius / 32) + 1)
  surface.force_generate_chunk_requests()
  local area = {{-radius, -radius}, {radius, radius}}
  for _, e in pairs(surface.find_entities_filtered{area = area}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  surface.destroy_decoratives{area = area}
  local tiles = {}
  for x = -radius, radius - 1 do
    for y = -radius, radius - 1 do tiles[#tiles + 1] = {name = tile, position = {x, y}} end
  end
  surface.set_tiles(tiles)
end

local function player() return game.get_player(1) end
local function platform() return player().force.platforms[1] end

local function drop(surface_name, aim, kind)
  local r = arc("drop", 1, surface_name, aim, kind)
  return r.ok, r.ok and r.result or reason(r.result)
end

-- the newest landing aimed at aim
local function landing(aim)
  for _, d in pairs(arc("drops")) do
    if dist(d.aim, aim) < 0.01 then return d end
  end
end

-- item counts on the ground within radius of position
local function ground_items(surface, position, radius, pick_up)
  local counts = {}
  for _, e in pairs(surface.find_entities_filtered{type = "item-entity", position = position, radius = radius}) do
    counts[e.stack.name] = (counts[e.stack.name] or 0) + e.stack.count
    if pick_up then e.destroy() end
  end
  return counts
end

local function ammo_slots(unit)
  local e = entity(unit)
  local inventory = e and e.get_inventory(defines.inventory.spider_ammo)
  local slots = {}
  for i = 1, inventory and #inventory or 0 do slots[i] = inventory[i].valid_for_read and inventory[i].count or 0 end
  return slots
end

local function set_ammo(unit, name, count)
  local inventory = entity(unit).get_inventory(defines.inventory.spider_ammo)
  for i = 1, #inventory do inventory[i].set_stack({name = name, count = count}) end
end

local function hub_inventory() return platform().hub.get_inventory(defines.inventory.hub_main) end

-- salvage on the ground within 3 tiles of any of the spots where bots died, each item counted once
local function salvage_near(surface, spots)
  local found = {}
  for _, e in pairs(surface.find_entities_filtered{type = "item-entity", area = {{-100, -100}, {100, 100}}}) do
    if e.stack.name:find("^arc%-") then
      for _, spot in pairs(spots) do
        if dist(e.position, spot) <= 3 then
          found[e.stack.name] = (found[e.stack.name] or 0) + e.stack.count
          break
        end
      end
    end
  end
  return found
end

local function build_silo(surface)
  local force = player().force
  local silo = surface.create_entity{name = "rocket-silo", position = SILO, force = force}
  surface.create_entity{name = "medium-electric-pole", position = {SILO.x - 7, SILO.y + 6}, force = force}
  local power = surface.create_entity{name = "electric-energy-interface", position = {SILO.x - 9, SILO.y + 8}, force = force}
  if power then power.destructible = false end
  silo.rocket_parts = prototypes.entity["rocket-silo"].rocket_parts_required
  return silo
end

------------------------------------------------------------------------------------------------
-- Step queue: each step waits for its condition (or its timeout, in game seconds), then runs.
------------------------------------------------------------------------------------------------

local queue = {}
local function step(name, seconds, ready, run)
  queue[#queue + 1] = {name = name, seconds = seconds, ready = ready, run = run}
end

local function advance(tick)
  local s = queue[1]
  if not s then return end
  s.started = s.started or tick
  local ok, is_ready = pcall(s.ready or function() return true end)
  if not ok then is_ready = true end
  local timed_out = tick - s.started > s.seconds * 60
  if not (is_ready or timed_out) then return end
  table.remove(queue, 1)
  local ran, err = pcall(s.run, timed_out and not is_ready)
  if not ran then
    check(s.name .. " ran", false, err)
    queue = {}
    finish()
  end
end

------------------------------------------------------------------------------------------------
-- Shared loop pieces
------------------------------------------------------------------------------------------------

-- Fly a rocket with everything picked up near the given spots to the platform hub.
local function launch_salvage(surface, label)
  local silo = state.silo
  local picked = {}
  for _, spot in pairs(state.salvage_spots) do
    for name, n in pairs(ground_items(surface, spot, 20, true)) do picked[name] = (picked[name] or 0) + n end
  end
  local rocket = silo.get_inventory(defines.inventory.rocket_silo_rocket)
  for name, n in pairs(picked) do rocket.insert({name = name, count = n}) end
  local launched = silo.launch_rocket({type = defines.cargo_destination.station, station = platform().hub})
  check(label .. ": a rocket takes the salvage up", launched, "cargo " .. list(picked))
  state.sent = picked
end

local function hub_has(items)
  local inventory = hub_inventory()
  for name, n in pairs(items) do
    if inventory.get_item_count(name) < n then return false end
  end
  return true
end

-- Set the foundry to a rebuild recipe: salvage parts come from the hub, the rest is inserted.
local function start_rebuild(recipe)
  local foundry = state.foundry
  foundry.set_recipe(recipe)
  local hub = hub_inventory()
  local from_hub = {}
  for _, ingredient in pairs(prototypes.recipe[recipe].ingredients) do
    local n = ingredient.amount
    if prototypes.item[ingredient.name].subgroup.name == "arc-salvage" then
      n = hub.remove({name = ingredient.name, count = n})
      from_hub[ingredient.name] = n
    end
    if n > 0 then foundry.insert({name = ingredient.name, count = n}) end
  end
  state.crafting = {recipe = recipe, product = prototypes.recipe[recipe].products[1].name, from_hub = from_hub, tick = game.tick}
end

local function rebuilt()
  local c = state.crafting
  return state.foundry.get_inventory(defines.inventory.crafter_output).get_item_count(c.product) > 0
end

-- Take the product to the drop bay.
local function finish_rebuild(label)
  local c = state.crafting
  local output = state.foundry.get_inventory(defines.inventory.crafter_output)
  local made = output.remove({name = c.product, count = 1})
  local bay = platform().surface.find_entity("arc-drop-bay", BAY)
  if made > 0 then bay.insert({name = c.product, count = made}) end
  check(label, made == 1, string.format("%s from %s in %.0f s", c.product, list(c.from_hub), (game.tick - c.tick) / 60))
end

------------------------------------------------------------------------------------------------
-- Nauvis
------------------------------------------------------------------------------------------------

step("setup", 1, nil, function()
  game.speed = SPEED
  local p = player()
  local nauvis = game.surfaces.nauvis
  flatten(nauvis, "grass-1", 80)
  game.forces.enemy.kill_all_units()
  game.map_settings.enemy_expansion.enabled = false
  if p.character then
    p.character.destructible = false
    p.character.teleport({0, -70})
  end
  local force = p.force
  for _, tech in pairs({"arc-orbital-bot-foundry", "arc-missile-drones", "arc-heavy-walkers"}) do
    force.technologies[tech].researched = true
  end
  force.chart(nauvis, {{-100, -100}, {100, 100}})
  local platform_index, failed = arc("orbit_test", p.index,
    {["arc-skimmer-wing"] = 1, ["arc-salvo"] = 1, ["arc-warden"] = 1, ["arc-resupply-crate"] = 4})
  check("setup: drop-ready platform", platform_index ~= nil, failed)

  -- recipes: unlocked by the right research, salvage in place of processing units
  local function ingredients(recipe)
    local t = {}
    for _, i in pairs(prototypes.recipe[recipe].ingredients) do t[i.name] = i.amount end
    return t
  end
  local wing, salvo, warden = ingredients("arc-skimmer-wing-rebuild"), ingredients("arc-salvo-rebuild"), ingredients("arc-warden-rebuild")
  check("recipes: rebuild recipes and the crate unlocked by research",
    force.recipes["arc-skimmer-wing-rebuild"].enabled and force.recipes["arc-salvo-rebuild"].enabled and
    force.recipes["arc-warden-rebuild"].enabled and force.recipes["arc-resupply-crate"].enabled)
  check("recipes: wing rebuild takes 3 rotors, no processing units",
    wing["arc-skimmer-rotor"] == 3 and wing["processing-unit"] == nil, list(wing))
  check("recipes: Salvo rebuild takes 1 guidance core, 5 processing units",
    salvo["arc-salvo-guidance-core"] == 1 and salvo["processing-unit"] == 5, list(salvo))
  check("recipes: Warden rebuild takes 1 leg servo, 15 processing units",
    warden["arc-warden-leg-servo"] == 1 and warden["processing-unit"] == 15, list(warden))
end)

step("drops", 1, nil, function()
  local buttons = arc("picker_buttons", 1)
  local counts = buttons and #buttons == 4 and (buttons[1].number .. ", " .. buttons[2].number .. ", " ..
    buttons[3].number .. ", " .. buttons[4].number)
  check("picker: a fourth button for resupply crates", counts == "1, 1, 1, 4",
    counts and ("skimmer, salvo, warden, crate = " .. counts) or "no panel")
  for _, kind in pairs({"skimmer", "salvo"}) do
    local ok, r = drop("nauvis", AIM[kind == "skimmer" and "wing" or kind], kind)
    check("drop: " .. kind .. " launches", ok, r)
  end
end)

-- a second pair a few seconds later, so the hub always has a free hatch
step("drops 2", 5, function() return false end, function()
  local ok, r = drop("nauvis", AIM.warden, "warden")
  check("drop: warden launches", ok, r)
  ok, r = drop("nauvis", AIM.empty, "resupply")
  check("drop: a crate launches with every cap full", ok, r)
end)

step("landings", 60, function() return #arc("drops") >= 4 end, function(timed_out)
  if timed_out then check("4 pods land", false, #arc("drops")) end
  local wing, salvo, warden = landing(AIM.wing), landing(AIM.salvo), landing(AIM.warden)
  state.skimmers, state.salvo, state.warden = wing.units, salvo.units[1], warden.units[1]
  local empty = landing(AIM.empty)
  local spilled = ground_items(game.surfaces.nauvis, AIM.empty, 6)
  check("crate on an empty spot: nothing in reach, all of it spills",
    empty and empty.target == nil and spilled["piercing-rounds-magazine"] == 50 and spilled["rocket"] == 20,
    "on the ground: " .. list(spilled))
  -- a used-up Salvo and Warden
  set_ammo(state.salvo, "rocket", 2)
  set_ammo(state.warden, "piercing-rounds-magazine", 80)
  local ok1, r1 = drop("nauvis", AIM.salvo, "resupply")
  local ok2, r2 = drop("nauvis", AIM.warden, "resupply")
  check("drop: crates aimed at the Salvo and the Warden", ok1 and ok2, r1 .. ", " .. r2)
  state.salvo_bot = arc("bot", state.salvo)
  state.warden_bot = arc("bot", state.warden)
end)

step("resupply", 60, function() return #arc("drops") >= 6 end, function(timed_out)
  if timed_out then check("both crates land", false, #arc("drops")) end
  local nauvis = game.surfaces.nauvis
  local s, w
  for _, d in pairs(arc("drops")) do
    if d.kind == "resupply" and dist(d.aim, AIM.salvo) < 0.01 then s = d end
    if d.kind == "resupply" and dist(d.aim, AIM.warden) < 0.01 then w = d end
  end
  local salvo_slots, warden_slots = ammo_slots(state.salvo), ammo_slots(state.warden)
  check("crate on the Salvo: 20 rockets shared over its 4 launchers",
    s and s.target == state.salvo and table.concat(salvo_slots, ", ") == "7, 7, 7, 7",
    "slots " .. table.concat(salvo_slots, ", ") .. "; filled " .. list(s and s.filled))
  check("crate on the Salvo: the magazines it can't use spill beside it",
    s and s.spilled and s.spilled["piercing-rounds-magazine"] == 50 and not s.spilled["rocket"], "spilled " .. list(s and s.spilled))
  check("crate on the Warden: magazines fill its slot to 100",
    w and w.target == state.warden and warden_slots[1] == 100, "slot " .. tostring(warden_slots[1]) .. "; filled " .. list(w and w.filled))
  check("crate on the Warden: the rest spills (30 magazines, 20 rockets)",
    w and w.spilled and w.spilled["piercing-rounds-magazine"] == 30 and w.spilled["rocket"] == 20, "spilled " .. list(w and w.spilled))
  local near = ground_items(nauvis, entity(state.warden).position, 8)
  check("crate on the Warden: the spill lies beside it", (near["rocket"] or 0) == 20, "within 8 tiles: " .. list(near))
  local u = arc("usage", "player", "salvo")
  check("cap: crates don't count", u.used == 1, u.used .. " / " .. u.cap)

  -- every bot dies where it stands; remember where, to pick up the salvage
  state.salvage_spots = {}
  for _, unit in pairs(state.skimmers) do
    local e = entity(unit)
    state.salvage_spots[#state.salvage_spots + 1] = e.position
    e.die(game.forces.enemy)
  end
  for _, unit in pairs({state.salvo, state.warden}) do
    local e = entity(unit)
    state.salvage_spots[#state.salvage_spots + 1] = e.position
    e.die(game.forces.enemy)
  end
  -- clear the empty-spot crate's spill; the rest is cleared next to the salvage
  ground_items(nauvis, AIM.empty, 8, true)
end)

step("salvage", 2, nil, function()
  local nauvis = game.surfaces.nauvis
  local found = salvage_near(nauvis, state.salvage_spots)
  -- the crates' ammo is not salvage: take it away before the rocket is loaded
  for _, spot in pairs(state.salvage_spots) do
    for _, e in pairs(nauvis.find_entities_filtered{type = "item-entity", position = spot, radius = 20}) do
      if not e.stack.name:find("^arc%-") then e.destroy() end
    end
  end
  check("salvage: each bot drops its part where it dies",
    found["arc-skimmer-rotor"] == 3 and found["arc-salvo-guidance-core"] == 1 and found["arc-warden-leg-servo"] == 1,
    list(found))
  local used = 0
  for _, kind in pairs({"skimmer", "salvo", "warden"}) do used = used + arc("usage", "player", kind).used end
  check("salvage: dead bots free the cap", used == 0, used)
  state.silo = build_silo(nauvis)
end)

step("silo", 120, function() return state.silo.rocket_silo_status == defines.rocket_silo_status.rocket_ready end,
function(timed_out)
  if timed_out then check("Nauvis: the silo readies a rocket", false, state.silo.rocket_silo_status) return end
  launch_salvage(game.surfaces.nauvis, "Nauvis")
end)

step("rocket", 120, function() return hub_has(state.sent) end, function(timed_out)
  check("Nauvis: the salvage reaches the platform hub", not timed_out, list(state.sent))
  state.foundry = platform().surface.create_entity{name = "arc-bot-foundry", position = FOUNDRY, force = "player"}
  start_rebuild("arc-skimmer-wing-rebuild")
end)

step("rebuild wing", 60, rebuilt, function(timed_out)
  if timed_out then check("rebuild: Skimmer wing", false, "nothing made") return end
  finish_rebuild("rebuild: a Skimmer wing from 3 rotors")
  start_rebuild("arc-salvo-rebuild")
end)

step("rebuild salvo", 90, rebuilt, function(timed_out)
  if timed_out then check("rebuild: Salvo", false, "nothing made") return end
  finish_rebuild("rebuild: a Salvo from its guidance core")
  start_rebuild("arc-warden-rebuild")
end)

step("rebuild warden", 120, rebuilt, function(timed_out)
  if timed_out then check("rebuild: Warden", false, "nothing made") return end
  finish_rebuild("rebuild: a Warden from its leg servo")
  local ok, r = drop("nauvis", AIM.wing, "skimmer")
  check("Nauvis loop: the rebuilt wing drops again", ok, r)
  state.drops_before = #arc("drops")
end)

step("wing again", 60, function() return #arc("drops") > state.drops_before end, function(timed_out)
  local d = landing(AIM.wing)
  check("Nauvis loop: the rebuilt wing lands as 3 Skimmers", not timed_out and d and #d.units == 3 and entity(d.units[1]) ~= nil,
    d and (#d.units .. " Skimmers") or "no landing")

  -- Vulcanus
  local vulcanus = game.planets.vulcanus.surface or game.planets.vulcanus.create_surface()
  flatten(vulcanus, "volcanic-ash-flats", 64)
  player().force.chart(vulcanus, {{-64, -64}, {64, 64}})
  platform().space_location = "vulcanus"
  state.vulcanus = vulcanus
end)

local function charted(surface, p)
  return player().force.is_chunk_charted(surface, {math.floor(p.x / 32), math.floor(p.y / 32)})
end

step("vulcanus", 30, function()
  return charted(state.vulcanus, AIM.salvo) and charted(state.vulcanus, AIM.warden)
end, function(timed_out)
  check("Vulcanus: the platform is parked there and the ground charted",
    not timed_out and platform().space_location.name == "vulcanus", platform().space_location.name)
  local ok1, r1 = drop("vulcanus", AIM.salvo, "salvo")
  local ok2, r2 = drop("vulcanus", AIM.warden, "warden")
  check("Vulcanus: the rebuilt Salvo and Warden drop", ok1 and ok2, r1 .. ", " .. r2)
  state.drops_before = #arc("drops")
end)

step("vulcanus landings", 60, function() return #arc("drops") >= state.drops_before + 2 end, function(timed_out)
  local s, w = landing(AIM.salvo), landing(AIM.warden)
  local ok = not timed_out and s.surface == "vulcanus" and w.surface == "vulcanus"
  check("Vulcanus: both land", ok, s.surface .. ", " .. w.surface)
  state.salvo, state.warden = s.units[1], w.units[1]
  set_ammo(state.warden, "piercing-rounds-magazine", 50)
  local okc, rc = drop("vulcanus", AIM.warden, "resupply")
  check("Vulcanus: a crate aimed at the Warden", okc, rc)
  state.drops_before = #arc("drops")
end)

step("vulcanus resupply", 60, function() return #arc("drops") > state.drops_before end, function(timed_out)
  local d = arc("drops")[1]
  local slots = ammo_slots(state.warden)
  check("Vulcanus: the crate refills the Warden to 100", not timed_out and d.target == state.warden and slots[1] == 100,
    "slot " .. tostring(slots[1]) .. "; filled " .. list(d.filled))
  state.salvage_spots = {}
  for _, unit in pairs({state.salvo, state.warden}) do
    local e = entity(unit)
    state.salvage_spots[#state.salvage_spots + 1] = e.position
    e.die(game.forces.enemy)
  end
end)

step("vulcanus salvage", 2, nil, function()
  local found = salvage_near(state.vulcanus, state.salvage_spots)
  for _, spot in pairs(state.salvage_spots) do
    for _, e in pairs(state.vulcanus.find_entities_filtered{type = "item-entity", position = spot, radius = 20}) do
      if not e.stack.name:find("^arc%-") then e.destroy() end
    end
  end
  check("Vulcanus: the Salvo and the Warden drop their parts",
    found["arc-salvo-guidance-core"] == 1 and found["arc-warden-leg-servo"] == 1, list(found))
  state.silo = build_silo(state.vulcanus)
end)

step("vulcanus silo", 120, function() return state.silo.rocket_silo_status == defines.rocket_silo_status.rocket_ready end,
function(timed_out)
  if timed_out then check("Vulcanus: the silo readies a rocket", false, state.silo.rocket_silo_status) return end
  launch_salvage(state.vulcanus, "Vulcanus")
end)

step("vulcanus rocket", 120, function() return hub_has(state.sent) end, function(timed_out)
  check("Vulcanus: the salvage reaches the platform hub", not timed_out, list(state.sent))
  start_rebuild("arc-warden-rebuild")
end)

step("vulcanus rebuild", 120, rebuilt, function(timed_out)
  if timed_out then check("Vulcanus: rebuild Warden", false, "nothing made") return end
  finish_rebuild("Vulcanus: a Warden rebuilt from its leg servo")
  local ok, r = drop("vulcanus", AIM.warden, "warden")
  check("Vulcanus loop: the rebuilt Warden drops again", ok, r)
  state.drops_before = #arc("drops")
end)

step("vulcanus again", 60, function() return #arc("drops") > state.drops_before end, function(timed_out)
  local d = landing(AIM.warden)
  check("Vulcanus loop: the rebuilt Warden lands", not timed_out and d.surface == "vulcanus" and entity(d.units[1]) ~= nil,
    d and pos(d.landed) or "no landing")
  finish()
end)

script.on_event(defines.events.on_tick, function(event)
  if state.finished then return end
  if event.tick < 60 then return end
  if event.tick % 15 == 0 then advance(event.tick) end
  if event.tick > 60 * 60 * 20 then
    check("scenario finished in time", false, queue[1] and queue[1].name)
    finish()
  end
end)
