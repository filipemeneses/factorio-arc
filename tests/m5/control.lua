-- Milestone 5 test scenario for factorio-arc (rogue bots), run by tests/run.py m5.
--
-- On flat Nauvis grass, with the player's character given a huge health bonus so it can take fire:
--   force:     the arc-rogue force exists, fights players and leaves biters alone
--   patrol:    a rogue Skimmer wing far from the player patrols where it landed
--   hunt:      the character comes within 35 tiles; the wing closes in
--   warning:   every hit on the character comes after an aim line, at least the aim time later,
--              and inside a volley; volleys pause between them
--   lose:      the character jumps 200 tiles away; the wing searches where it last saw it
--   Salvo and Warden: each warns for its own aim time before its first hit
--   turret:    a gun turret kills a rogue Skimmer that warned it first; the rotor drops
--   player bots: a player Skimmer wing shoots down a rogue wing
--   biters:    a rogue Warden and biters leave each other alone; with the setting on they fight
--   arrivals:  scheduled by the timer, warned 10 s ahead, landed 60 to 90 tiles away by evolution,
--              cut to the per-planet cap, kept off Aquilo by the Salvo's drop rule, none in
--              peaceful mode or with arrivals off
--   cost:      the 0.5 s step with 50 rogues, timed by a profiler (notes.txt)
-- Runs at game speed 4. Writes script-output/arc-test/results.json, notes.txt and done.txt.

local OUT = "arc-test/"
local SPEED = 4

local results = {}
local state = {damage = {}, pairs = {}, hits = {}, deaths = {}}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end

local function arc(fn, ...) return remote.call("factorio-arc", fn, ...) end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function pos(p) return p and string.format("[%.1f, %.1f]", p.x, p.y) or "nil" end
local function entity(unit) return unit and game.get_entity_by_unit_number(unit) end
local function nauvis() return game.surfaces.nauvis end
local function character() return game.get_player(1).character end

local function finish()
  if state.finished then return end
  state.finished = true
  game.speed = 1
  helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
  helpers.write_file(OUT .. "done.txt", "done")
end

local queue = {}
local function step(name, seconds, ready, run)
  queue[#queue + 1] = {name = name, seconds = seconds, ready = ready, run = run}
end
local function never() return false end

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
-- Helpers
------------------------------------------------------------------------------------------------

local ARENA = 224

local function flatten(surface)
  surface.request_to_generate_chunks({0, 0}, math.ceil(ARENA / 32) + 1)
  surface.force_generate_chunk_requests()
  local area = {{-ARENA, -ARENA}, {ARENA, ARENA}}
  for _, e in pairs(surface.find_entities_filtered{area = area}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  surface.destroy_decoratives{area = area}
  local tiles = {}
  for x = -ARENA, ARENA - 1 do
    for y = -ARENA, ARENA - 1 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
  end
  surface.set_tiles(tiles)
end

local function rogue(unit) return arc("rogue", unit) end
local function rogues() return arc("rogues") end

local function log_events(kind, after)
  local out = {}
  for _, e in pairs(arc("rogue_log")) do
    if e.event == kind and (not after or e.tick >= after) then out[#out + 1] = e end
  end
  return out
end

-- log events of one kind for any of these units
local function unit_events(kind, units)
  local set, out = {}, {}
  for _, u in pairs(units) do set[u] = true end
  for _, e in pairs(arc("rogue_log")) do
    if e.event == kind and set[e.unit] then out[#out + 1] = e end
  end
  return out
end

local function destroy_rogues()
  for _, r in pairs(rogues()) do
    local e = entity(r.unit_number)
    if e then e.destroy() end
  end
end

local function render_count(kind)
  local n = 0
  for _, o in pairs(rendering.get_all_objects("factorio-arc")) do
    if o.valid and o.type == kind then n = n + 1 end
  end
  return n
end

local function count_kinds(units)
  local counts = {}
  for _, u in pairs(units) do
    local r = rogue(u)
    if r then counts[r.kind] = (counts[r.kind] or 0) + 1 end
  end
  local out = {}
  for _, k in ipairs({"skimmer", "salvo", "warden"}) do
    if counts[k] then out[#out + 1] = k .. " " .. counts[k] end
  end
  return table.concat(out, ", ")
end

local function pair(to, from) return state.pairs[to .. "<-" .. from] or 0 end

-- Damage log: hits on the character (tick, cause unit, amount) and damage between forces.
script.on_event(defines.events.on_entity_damaged, function(event)
  local e = event.entity
  local from = event.force and event.force.name or "?"
  local key = e.force.name .. "<-" .. from
  state.pairs[key] = (state.pairs[key] or 0) + event.final_damage_amount
  if e.type == "character" then
    local cause = event.cause and event.cause.valid and event.cause.unit_number
    state.hits[#state.hits + 1] = {tick = event.tick, cause = cause, force = from, amount = event.final_damage_amount}
  end
end)

script.on_event(defines.events.on_entity_died, function(event)
  local e = event.entity
  if e.unit_number then state.deaths[e.unit_number] = e.position end
end, {{filter = "type", type = "spider-vehicle"}})

local function hits_from(units)
  local set, out = {}, {}
  for _, u in pairs(units) do set[u] = true end
  for _, h in pairs(state.hits) do
    if h.cause and set[h.cause] then out[#out + 1] = h end
  end
  return out
end

------------------------------------------------------------------------------------------------
-- Steps
------------------------------------------------------------------------------------------------

step("setup", 1, nil, function()
  game.speed = SPEED
  local surface = nauvis()
  flatten(surface)
  game.forces.enemy.kill_all_units()
  game.map_settings.enemy_expansion.enabled = false
  game.forces.enemy.set_evolution_factor(0, surface)
  game.forces.player.character_health_bonus = 1000000
  game.forces.player.chart(surface, {{-ARENA, -ARENA}, {ARENA, ARENA}})
  arc("rogue_override", "arrivals", false)
  character().teleport({0, 0})

  local force = game.forces["arc-rogue"]
  check("force: the arc-rogue force exists, with a map colour", force ~= nil and force.custom_color ~= nil,
    force and force.custom_color and string.format("r %.2f g %.2f b %.2f", force.custom_color.r,
      force.custom_color.g, force.custom_color.b))
  check("force: rogues and players are enemies", force.is_enemy(game.forces.player) and game.forces.player.is_enemy(force))
  check("force: rogues and biters cease fire both ways",
    force.get_cease_fire(game.forces.enemy) and game.forces.enemy.get_cease_fire(force))

  state.wing = arc("rogue_spawn", "nauvis", "skimmer", 3, {x = 100, y = 0})
end)

step("patrol", 5, never, function()
  local r = rogue(state.wing[1])
  check("spawn: 3 rogue Skimmers on the rogue force, in rogue red", #state.wing == 3 and r.force == "arc-rogue"
    and r.color and r.color.r > 0.8 and r.color.g < 0.2, r.force .. string.format(", colour r %.2f g %.2f", r.color.r, r.color.g))
  check("spawn: guns off until a volley, ammo loaded", r.targeting == false and r.ammo == 100,
    "targeting " .. tostring(r.targeting) .. ", ammo " .. r.ammo)
  local patrolling, hunting = 0, 0
  for _, u in pairs(state.wing) do
    local s = rogue(u)
    if s.patrol_size == 4 then patrolling = patrolling + 1 end
    if s.prey then hunting = hunting + 1 end
  end
  check("patrol: 100 tiles from the player, the wing patrols where it landed", patrolling == 3 and hunting == 0
    and #log_events("aim") == 0, patrolling .. " patrolling, " .. hunting .. " hunting")
  state.lines_max = 0
  state.t_hunt = game.tick
  character().teleport({65, 0})
end)

step("hunt", 20, function()
  state.lines_max = math.max(state.lines_max, render_count("line"))
  local c = character()
  for _, u in pairs(state.wing) do
    local e = entity(u)
    if e and dist(e.position, c.position) <= 12 then return #hits_from(state.wing) >= 3 end
  end
  return false
end, function(timed_out)
  local hunts = unit_events("hunt", state.wing)
  local first_hunt = hunts[1] and hunts[1].tick
  check("hunt: the wing spots the character 35 tiles away", #hunts == 3 and (first_hunt - state.t_hunt) <= 60,
    #hunts .. " hunting, the first " .. (first_hunt and string.format("%.1f s", (first_hunt - state.t_hunt) / 60) or "never")
    .. " after the character arrived")
  local c = character()
  local nearest = 999
  for _, u in pairs(state.wing) do
    local e = entity(u)
    if e then nearest = math.min(nearest, dist(e.position, c.position)) end
  end
  check("hunt: the wing closes in", nearest <= 12, string.format("nearest %.1f tiles", nearest))
  state.t_fight = game.tick
end)

step("volleys", 12, never, function()
  local aims = unit_events("aim", state.wing)
  local fires = unit_events("fire", state.wing)
  local hits = hits_from(state.wing)
  check("warning: aim lines drawn", state.lines_max >= 1 and #aims >= 1, "up to " .. state.lines_max .. " lines at once, "
    .. #aims .. " aims")
  -- every hit lands in a volley that started at least the aim time (1 s) after that bot's aim
  local first_aim = {}
  for _, a in ipairs(aims) do first_aim[a.unit] = first_aim[a.unit] or a.tick end
  local early, outside = 0, 0
  for _, h in pairs(hits) do
    if not first_aim[h.cause] or h.tick < first_aim[h.cause] + 60 then early = early + 1 end
    local inside = false
    for _, f in pairs(fires) do
      if f.unit == h.cause and h.tick >= f.tick and h.tick <= f.tick + 150 + 31 then inside = true end
    end
    if not inside then outside = outside + 1 end
  end
  local first_hit = hits[1]
  check("warning: the first hit comes at least 1 s after the aim line", #hits > 0 and early == 0,
    first_hit and string.format("first hit %.2f s after its bot's first aim; %d hits, %d too early",
      (first_hit.tick - first_aim[first_hit.cause]) / 60, #hits, early) or "no hits")
  check("warning: every hit lands inside a volley", #hits > 0 and outside == 0, #hits .. " hits, " .. outside .. " outside")
  local most = 0
  for _, u in pairs(state.wing) do
    local r = rogue(u)
    if r then most = math.max(most, r.volleys) end
  end
  check("volleys: a Skimmer fires in bursts with pauses between", most >= 2,
    most .. " volleys in 12 s (aim 1 s, fire 2.5 s, pause 1.5 s)")
  local r = rogue(state.wing[1])
  check("volleys: rogues never run dry", r and r.ammo >= 99, r and ("ammo " .. r.ammo))
  state.t_lost = game.tick
  state.last_pos = character().position
  character().teleport({-120, 0})
end)

step("lose", 15, function()
  for _, u in pairs(state.wing) do
    local r = rogue(u)
    if r and (r.prey or r.patrol_size ~= 4) then return false end
  end
  return true
end, function(timed_out)
  local lost = unit_events("lost", state.wing)
  local r = rogue(state.wing[1])
  check("lose: 185 tiles away, the wing loses the character", #lost == 3, #lost .. " lost")
  check("lose: it patrols where it last saw the character", not timed_out and r and dist(r.anchor, state.last_pos) <= 15,
    r and ("anchor " .. pos(r.anchor) .. ", character was at " .. pos(state.last_pos)))
  state.hits_before = #state.hits
  state.salvo = arc("rogue_spawn", "nauvis", "salvo", 1, {x = -120, y = -40})[1]
  state.warden = arc("rogue_spawn", "nauvis", "warden", 1, {x = -120, y = 28})[1]
end)

step("salvo and warden", 40, function()
  return #hits_from({state.salvo}) > 0 and #hits_from({state.warden}) > 0
end, function(timed_out)
  for _, b in pairs({{unit = state.salvo, name = "Salvo", aim = 120}, {unit = state.warden, name = "Warden", aim = 90}}) do
    local aims = unit_events("aim", {b.unit})
    local hits = hits_from({b.unit})
    local gap = aims[1] and hits[1] and (hits[1].tick - aims[1].tick)
    check(b.name .. ": warns " .. b.aim / 60 .. " s before its first hit", gap and gap >= b.aim,
      gap and string.format("first hit %.2f s after the first aim, %d hits", gap / 60, #hits) or "no hit")
  end
  destroy_rogues()
  -- turret: a rogue Skimmer 12 tiles from a loaded gun turret
  local turret = nauvis().create_entity{name = "gun-turret", position = {100, 120}, force = "player"}
  turret.insert({name = "piercing-rounds-magazine", count = 50})
  state.turret_rogue = arc("rogue_spawn", "nauvis", "skimmer", 1, {x = 112, y = 120})[1]

  -- player bots: a player wing 15 tiles from a rogue wing
  state.player_wing = arc("spawn", 1, "skimmer", 3, {x = 150, y = -150})
  state.rogue_wing = arc("rogue_spawn", "nauvis", "skimmer", 3, {x = 165, y = -150})
  state.rogue_wing_spots = {}
  for _, u in pairs(state.rogue_wing) do state.rogue_wing_spots[#state.rogue_wing_spots + 1] = entity(u).position end
end)

step("turret and player bots", 40, function()
  if entity(state.turret_rogue) then return false end
  for _, u in pairs(state.rogue_wing) do if entity(u) then return false end end
  return true
end, function(timed_out)
  local aims = unit_events("aim", {state.turret_rogue})
  check("turret: the rogue Skimmer warns the turret", aims[1] and aims[1].target == "gun-turret",
    aims[1] and ("aimed at " .. aims[1].target) or "no aim")
  check("turret: the turret shoots it down", entity(state.turret_rogue) == nil)
  local rotors = 0
  local spot = state.deaths[state.turret_rogue]
  for _, e in pairs(spot and nauvis().find_entities_filtered{type = "item-entity", position = spot, radius = 3} or {}) do
    if e.stack.name == "arc-skimmer-rotor" then rotors = rotors + e.stack.count end
  end
  check("turret: a rogue drops salvage where it dies", rotors == 1, rotors .. " rotor at " .. pos(spot))
  local left = 0
  for _, u in pairs(state.rogue_wing) do if entity(u) then left = left + 1 end end
  local player_left = 0
  for _, u in pairs(state.player_wing) do if entity(u) then player_left = player_left + 1 end end
  check("player bots: a player wing shoots down a rogue wing", left == 0 and pair("arc-rogue", "player") > 0,
    string.format("rogues left %d of 3, player Skimmers left %d of 3, damage to rogues %.0f, to the player wing %.0f",
      left, player_left, pair("arc-rogue", "player"), pair("player", "arc-rogue")))
  -- biters next to a rogue Warden
  destroy_rogues()
  for _, e in pairs(nauvis().find_entities_filtered{type = "spider-vehicle", force = "player"}) do e.destroy() end
  state.biter_warden = arc("rogue_spawn", "nauvis", "warden", 1, {x = 0, y = -150})[1]
  state.biters = {}
  for k = 1, 5 do
    local b = nauvis().create_entity{name = "medium-biter", position = {6, -152 + k}, force = "enemy"}
    state.biters[#state.biters + 1] = b
    b.commandable.set_command{type = defines.command.attack_area, destination = {0, -150}, radius = 15,
      distraction = defines.distraction.by_anything}
  end
end)

step("biters at peace", 10, never, function()
  local alive = 0
  for _, b in pairs(state.biters) do if b.valid then alive = alive + 1 end end
  check("biters: rogues and biters leave each other alone", pair("arc-rogue", "enemy") == 0
    and pair("enemy", "arc-rogue") == 0 and alive == 5 and entity(state.biter_warden) ~= nil,
    string.format("damage to rogues %.0f, to biters %.0f, biters alive %d of 5", pair("arc-rogue", "enemy"),
      pair("enemy", "arc-rogue"), alive))
  arc("rogue_override", "fight_biters", true)
  for _, b in pairs(state.biters) do
    if b.valid then
      b.commandable.set_command{type = defines.command.attack_area, destination = {0, -150}, radius = 15,
        distraction = defines.distraction.by_anything}
    end
  end
end)

step("biters at war", 30, function() return pair("enemy", "arc-rogue") > 0 and pair("arc-rogue", "enemy") > 0 end,
function(timed_out)
  check("biters: with the setting on, rogues and biters fight", not timed_out,
    string.format("damage to biters %.0f, to the rogue Warden %.0f", pair("enemy", "arc-rogue"), pair("arc-rogue", "enemy")))
  arc("rogue_override", "fight_biters", nil)
  local force = game.forces["arc-rogue"]
  check("biters: the setting off again restores the cease-fire", force.get_cease_fire(game.forces.enemy)
    and game.forces.enemy.get_cease_fire(force))
  -- arrivals
  destroy_rogues()
  for _, b in pairs(state.biters) do if b.valid then b.destroy() end end
  game.forces.enemy.set_evolution_factor(0.7, nauvis())
  arc("rogue_override", "arrivals", true)
  arc("rogue_override", "first", 0)
  arc("rogue_override", "interval", 1)
  arc("rogue_override", "max", 12)
  state.t_sched = game.tick
  arc("rogue_schedule")
  local pending = arc("rogue_arrivals")
  local a = pending[1]
  local c = character()
  check("arrivals: the timer plans one near the player", #pending == 1 and a.player_index == 1,
    #pending .. " pending")
  local d = a and dist(a.position, c.position)
  check("arrivals: 60 to 90 tiles from the character", d and d >= 59.9 and d <= 90.1, d and string.format("%.1f tiles", d))
  check("arrivals: at evolution 0.7, a wing, a Salvo and a Warden", a and #a.group == 5,
    a and table.concat(a.group, ", "))
  check("arrivals: the landing spot is marked 10 s ahead", render_count("circle") >= 1 and a and a.tick - a.planned == 600,
    a and string.format("%d circle(s), lands %.0f s after the warning", render_count("circle"), (a.tick - a.planned) / 60))
  local due = arc("rogue_next", 1)
  check("arrivals: the next one is due in 45 to 75 s at a 1-minute interval",
    due and due - state.t_sched >= 2700 and due - state.t_sched <= 4500,
    due and string.format("in %.0f s", (due - state.t_sched) / 60))
  arc("rogue_schedule")
  check("arrivals: not again before it is due", #arc("rogue_arrivals") == 1, #arc("rogue_arrivals") .. " pending")
  state.arrival = a
end)

step("arrival lands", 15, function() return #arc("rogue_arrivals") == 0 end, function(timed_out)
  local landed = log_events("landed", state.t_sched)
  local l = landed[1]
  local near = 0
  for _, u in pairs(l and l.units or {}) do
    local e = entity(u)
    if e and dist(e.position, state.arrival.position) <= 12 then near = near + 1 end
  end
  check("arrivals: 5 rogues land on the marked spot", l and #l.units == 5 and near == 5,
    l and (count_kinds(l.units) .. "; " .. near .. " within 12 tiles") or "none landed")
  local alerts = game.get_player(1).get_alerts{type = defines.alert_type.custom}
  local n = 0
  for _, by_type in pairs(alerts) do for _, list in pairs(by_type) do n = n + #list end end
  check("arrivals: the player gets a map alert", n >= 1, n .. " custom alert(s)")
  -- cap: 5 on the planet, max 6 -> room for 1; max 5 -> none
  arc("rogue_override", "max", 6)
  local r = arc("rogue_arrival", 1)
  check("arrivals: cut to the per-planet cap", r.arrival and #r.arrival.group == 1,
    r.arrival and (#r.arrival.group .. " with 5 on the planet and a cap of 6") or r.why)
  arc("rogue_override", "max", 5)
  r = arc("rogue_arrival", 1)
  check("arrivals: none past the cap", r.arrival == nil and r.why == "none-allowed", tostring(r.why))
  -- composition by evolution and drop rules
  arc("rogue_override", "max", 100)
  local groups = {}
  for _, evo in pairs({0.1, 0.4}) do
    game.forces.enemy.set_evolution_factor(evo, nauvis())
    groups[evo] = arc("rogue_group", "nauvis").group
  end
  check("arrivals: a wing at evolution 0.1, plus a Salvo at 0.4", #groups[0.1] == 3 and #groups[0.4] == 4,
    table.concat(groups[0.1], ", ") .. " | " .. table.concat(groups[0.4], ", "))
  game.planets.aquilo.create_surface()
  game.forces.enemy.set_evolution_factor(0.7, "aquilo")
  local aquilo = arc("rogue_group", "aquilo").group
  check("arrivals: on Aquilo the Salvo's drop rule keeps it out", #aquilo == 4 and table.concat(aquilo, ",")
    == "skimmer,skimmer,skimmer,warden", table.concat(aquilo, ", "))
  nauvis().peaceful_mode = true
  r = arc("rogue_arrival", 1)
  check("arrivals: none in peaceful mode", r.why == "peaceful", tostring(r.why))
  nauvis().peaceful_mode = false
  arc("rogue_override", "arrivals", false)
  local before = #arc("rogue_arrivals")
  state.next_before = arc("rogue_next", 1)
  arc("rogue_schedule")
  check("arrivals: none with the setting off", #arc("rogue_arrivals") == before)
  -- cost: 50 rogues, 25 hunting the character and 25 out of its sight
  destroy_rogues()
  local c = character().position
  for i = 1, 25 do
    local a = i * 2 * math.pi / 25
    arc("rogue_spawn", "nauvis", i % 5 == 0 and "warden" or "skimmer", 1, {x = c.x + 20 * math.cos(a), y = c.y + 20 * math.sin(a)})
    arc("rogue_spawn", "nauvis", i % 5 == 0 and "salvo" or "skimmer", 1, {x = 120 + 30 * math.cos(a), y = 120 + 30 * math.sin(a)})
  end
end)

step("cost", 4, never, function()
  local n = #rogues()
  local profiler = helpers.create_profiler()
  for _ = 1, 100 do arc("rogue_step") end
  profiler.stop()
  profiler.divide(100)
  local hunting = 0
  for _, r in pairs(rogues()) do if r.prey then hunting = hunting + 1 end end
  helpers.write_file(OUT .. "notes.txt", {"", "cost: stepping all ", n, " rogues once (each steps every 0.5 s, a sixth of them per 5 ticks), ", hunting,
    " of them hunting, average of 100 runs: ", profiler})
  check("cost: the step ran with 50 rogues", n == 50, n .. " rogues, " .. hunting .. " hunting; time in notes")
  finish()
end)

script.on_event(defines.events.on_tick, function(event)
  if state.finished then return end
  if event.tick < 60 then return end
  if event.tick % 15 == 0 then advance(event.tick) end
  if event.tick > 60 * 60 * 15 then
    check("scenario finished in time", false, queue[1] and queue[1].name)
    finish()
  end
end)
