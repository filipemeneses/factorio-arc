-- Milestone 3 test scenario for factorio-arc (flying bots), run by tests/run.py m3.
--
-- Terrain on Nauvis: grass ±80, a line of cliffs at x = -45 from y = -76 to 76, and an island at
-- (40, 0) ringed by deep water from radius 6 to 24.
-- 1. A drop-ready platform; the drop picker shows bay counts and takes a pick.
-- 2. A Salvo (picked) and a Skimmer wing drop; a second wing is refused by the cap.
-- 3. The wing lands as 3 Skimmers in formation with full ammo; the Salvo has 4 loaded launchers.
-- 4. Biters attack: the flyers kill them, the Salvo fires its launchers in turn, Skimmer
--    ammo is topped back up.
-- 5. Crossing: a Skimmer and the Salvo cross the cliff line; two Skimmers fly onto the island; a
--    vanilla spidertron sent to the island does not get there. Then the first two fly to the
--    island too.
-- 6. Escort: two Skimmers follow a Warden as it walks, and patrol again when it dies.
-- 7. Crash: the Salvo dies over enemy walls and its wreck damages them.
-- 8. With config.wait_click > 0: a real remote order from orbit sends the Skimmers off the island,
--    across the water.
-- Writes script-output/arc-test/results.json and done.txt.

local config = require("config")

local OUT = "arc-test/"
local ISLAND = {x = 40, y = 0}
local CLIFF_X = -45
local CLIFF_TARGET = {x = -62, y = 0}
local WING_AIM = {x = -30.5, y = 0.5}
local SALVO_AIM = {x = -30.5, y = 12.5}

local results = {}
local state = {}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end

local function arc(fn, ...) return remote.call("factorio-arc", fn, ...) end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function pos(p) return p and string.format("[%.1f, %.1f]", p.x, p.y) or "nil" end
local function reason(r) return type(r) == "table" and tostring(r[1]) or tostring(r) end
local function entity(unit) return game.get_entity_by_unit_number(unit) end

local function finish()
  if state.finished then return end
  state.finished = true
  helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
  helpers.write_file(OUT .. "done.txt", "done")
end

local function build_terrain(surface)
  surface.request_to_generate_chunks({0, 0}, 4)
  surface.force_generate_chunk_requests()
  local area = {{-80, -80}, {80, 80}}
  for _, e in pairs(surface.find_entities_filtered{area = area}) do
    if e.type ~= "character" then e.destroy() end
  end
  surface.destroy_decoratives{area = area}
  local tiles = {}
  for x = -80, 79 do
    for y = -80, 79 do
      local d = dist({x = x + 0.5, y = y + 0.5}, ISLAND)
      tiles[#tiles + 1] = {name = (d > 6.5 and d < 24) and "deepwater" or "grass-1", position = {x, y}}
    end
  end
  surface.set_tiles(tiles)
  local cliffs = 0
  for y = -76, 76, 4 do
    if surface.create_entity{name = "cliff", position = {CLIFF_X, y}, cliff_orientation = "north-to-south"} then
      cliffs = cliffs + 1
    end
  end
  return cliffs
end

------------------------------------------------------------------------------------------------
-- A queue of steps: each waits for its condition (or its timeout), then runs.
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

-- remember the first tick each watched bot came within radius of its target
local watches = {}
local function watch(key, unit, target, radius)
  local e = entity(unit)
  local start = e and e.position or target
  watches[key] = {unit = unit, target = target, radius = radius, since = game.tick, last = start,
                  straight = dist(start, target), path = 0}
end
local function poll_watches(tick)
  for _, w in pairs(watches) do
    local e = entity(w.unit)
    if e and not w.arrived then
      w.path = w.path + dist(w.last, e.position)
      w.last = e.position
      if dist(e.position, w.target) <= w.radius then w.arrived = tick end
    end
  end
end
local function arrived(key) return watches[key] and watches[key].arrived end
-- flew there in about a straight line, not round the end of the cliffs or the water
local function straight(key) local w = watches[key]; return w.path < 1.3 * w.straight + 6 end
local function watch_detail(key)
  local w = watches[key]
  local e = entity(w.unit)
  return (w.arrived and string.format("%.1f s", (w.arrived - w.since) / 60) or "not there") ..
    string.format(", flew %.0f tiles for %.0f straight", w.path, w.straight) .. ", now " .. pos(e and e.position)
end

------------------------------------------------------------------------------------------------
-- The test
------------------------------------------------------------------------------------------------

local function drops() return arc("drops") end

step("setup", 1, nil, function()
  local p = game.get_player(1)
  local nauvis = game.surfaces.nauvis
  local cliffs = build_terrain(nauvis)
  check("terrain: cliff line built", cliffs >= 30, cliffs .. " cliffs")
  game.forces.enemy.kill_all_units()
  game.map_settings.enemy_expansion.enabled = false
  if p.character then
    p.character.destructible = false
    p.character.teleport({0, -70})
  end
  game.forces.player.chart(nauvis, {{-100, -100}, {100, 100}})
  local platform_index, failed = arc("orbit_test", p.index,
    {["arc-skimmer-wing"] = 2, ["arc-salvo"] = 1, ["arc-warden"] = 1})
  check("setup: drop-ready platform", platform_index ~= nil, failed)
end)

step("picker", 1, nil, function()
  local p = game.get_player(1)
  local buttons = arc("picker_buttons", p.index)
  local shown = buttons and #buttons == 4
  local counts = shown and (buttons[1].number .. ", " .. buttons[2].number .. ", " .. buttons[3].number ..
    ", " .. buttons[4].number)
  check("picker: shown with the designator in hand, bay counts per kind", shown and counts == "2, 1, 1, 0",
    shown and ("skimmer, salvo, warden, crate = " .. counts) or "no panel")
  arc("pick", p.index, "salvo")
  buttons = arc("picker_buttons", p.index)
  check("picker: a pick toggles its button", buttons and buttons[2].toggled and not buttons[1].toggled)
  local r = arc("drop", p.index, "nauvis", SALVO_AIM)
  check("drop: the picked kind launches (Salvo)", r.ok and r.result == "salvo", r.ok and r.result or reason(r.result))
  arc("pick", p.index, nil)
  r = arc("drop", p.index, "nauvis", WING_AIM, "skimmer")
  check("drop: a Skimmer wing launches", r.ok and r.result == "skimmer", r.ok and r.result or reason(r.result))
  local u = arc("usage", "player", "skimmer")
  check("cap: the falling wing counts as 3 Skimmers", u.used == 3 and u.cap == 3, u.used .. " / " .. u.cap)
  r = arc("drop", p.index, "nauvis", {x = -20, y = -20}, "skimmer")
  check("refuse: a second wing over the cap", not r.ok and reason(r.result) == "arc.drop-cap", reason(r.result))
  buttons = arc("picker_buttons", p.index)
  check("picker: counts follow the bay", buttons and buttons[1].number == 1 and buttons[2].number == 0,
    buttons and (buttons[1].number .. ", " .. buttons[2].number .. ", " .. buttons[3].number))
end)

step("landings", 60, function() return #drops() >= 2 end, function(timed_out)
  if timed_out then check("both pods land", false, #drops() .. " landed"); return end
  local wing, salvo
  for _, d in pairs(drops()) do
    if d.kind == "skimmer" then wing = d else salvo = d end
  end
  check("wing: lands as 3 Skimmers", #wing.units == 3, #wing.units)
  local far, patrolling, full = 0, 0, 0
  for _, unit in pairs(wing.units) do
    local b = arc("bot", unit)
    far = math.max(far, dist(b.anchor, wing.aim))   -- anchor = where it landed
    if b.waypoints == 4 and b.patrol_size == 4 then patrolling = patrolling + 1 end
    if b.ammo == 100 then full = full + 1 end
  end
  check("wing: lands in formation round the aim", far <= 2.5, string.format("farthest %.1f tiles", far))
  check("wing: every Skimmer patrols", patrolling == 3, patrolling)
  check("wing: every Skimmer has a full gun", full == 3, full)
  state.skimmers = wing.units
  state.salvo = salvo.units[1]
  local s = arc("bot", state.salvo)
  check("salvo: lands on its aim", dist(salvo.landed, salvo.aim) <= 1, "aimed " .. pos(salvo.aim) .. ", landed " .. pos(salvo.landed))
  check("salvo: 4 launchers loaded", #s.ammo_slots == 4 and s.ammo == 40, table.concat(s.ammo_slots, ", "))
  local e = entity(state.skimmers[1])
  check("skimmer: takes the owner's colour", e.color and math.abs(e.color.r - game.get_player(1).color.r) < 0.01)
  -- biters attack the landing site
  local nauvis = game.surfaces.nauvis
  state.biters = 0
  for i = 1, 10 do
    local a = i * 2 * math.pi / 10
    if nauvis.create_entity{name = "small-biter", position = {-30 + 16 * math.cos(a), 6 + 16 * math.sin(a)}, force = "enemy"} then
      state.biters = state.biters + 1
    end
  end
  state.combat_tick = game.tick
end)

local function biters_left()
  return game.surfaces.nauvis.count_entities_filtered{type = "unit", force = "enemy", area = {{-80, -80}, {80, 80}}}
end

step("combat", 45, function() return biters_left() == 0 end, function(timed_out)
  check("combat: the flyers kill the biters", not timed_out, (state.biters - biters_left()) .. " of " .. state.biters)
  local kills, lowest = 0, 100
  for _, unit in pairs(state.skimmers) do
    local b = arc("bot", unit)
    if b then kills = kills + b.kills end
  end
  local s = arc("bot", state.salvo)
  kills = kills + (s and s.kills or 0)
  check("combat: kills credited to the flyers", kills == state.biters, kills)
  -- in turn: each rocket comes from the next launcher, so as many launchers fired as rockets, up
  -- to 4 (how many rockets it gets off depends on how fast the Skimmers kill the biters)
  local used, fired = 0, 0
  for _, n in pairs(s.ammo_slots) do
    if n < 10 then used = used + 1 end
    fired = fired + (10 - n)
  end
  check("salvo: fires its launchers in turn", fired >= 1 and used == math.min(fired, 4),
    table.concat(s.ammo_slots, ", ") .. "; " .. fired .. " rockets from " .. used .. " launchers")
  local alive = 0
  for _, unit in pairs(state.skimmers) do if entity(unit) then alive = alive + 1 end end
  check("combat: the wing survives small biters", alive == 3, alive)
  state.refill_after = (math.floor(game.tick / 600) + 1) * 600 + 30
end)

step("refill", 15, function() return game.tick >= state.refill_after end, function()
  local full = 0
  for _, unit in pairs(state.skimmers) do
    local b = arc("bot", unit)
    if b and b.ammo == 100 then full = full + 1 end
  end
  check("skimmer: ammo topped back up after the fight", full == #state.skimmers, full)
  -- crossings: one Skimmer and the Salvo over the cliff line, two Skimmers onto the island, and a
  -- vanilla spidertron that should not reach the island
  local s1, s2, s3 = state.skimmers[1], state.skimmers[2], state.skimmers[3]
  arc("send", s1, CLIFF_TARGET)
  arc("send", state.salvo, {x = CLIFF_TARGET.x, y = CLIFF_TARGET.y + 4})
  arc("send", s2, ISLAND)
  arc("send", s3, {x = ISLAND.x, y = ISLAND.y + 2})
  watch("s1 cliff", s1, CLIFF_TARGET, 3)
  watch("salvo cliff", state.salvo, {x = CLIFF_TARGET.x, y = CLIFF_TARGET.y + 4}, 3)
  watch("s2 island", s2, ISLAND, 3)
  watch("s3 island", s3, {x = ISLAND.x, y = ISLAND.y + 2}, 3)
  local spider = game.surfaces.nauvis.create_entity{name = "spidertron", position = {0, 30}, force = "player"}
  spider.add_autopilot_destination(ISLAND)
  state.spider = spider
end)

step("cross 1", 60, function()
  return arrived("s1 cliff") and arrived("salvo cliff") and arrived("s2 island") and arrived("s3 island")
end, function()
  check("cross cliffs: Skimmer", arrived("s1 cliff") and straight("s1 cliff"), watch_detail("s1 cliff"))
  check("cross cliffs: Salvo", arrived("salvo cliff") and straight("salvo cliff"), watch_detail("salvo cliff"))
  check("cross water: Skimmer onto the island", arrived("s2 island") and straight("s2 island"), watch_detail("s2 island"))
  check("cross water: second Skimmer onto the island", arrived("s3 island") and straight("s3 island"), watch_detail("s3 island"))
  -- engine behaviour, not a goal: in 2.1 a vanilla spidertron's legs stand in water too
  local d = dist(state.spider.position, ISLAND)
  check("engine: a vanilla spidertron also walks through the water", d <= 8,
    string.format("%.0f tiles from the island, at %s", d, pos(state.spider.position)))
  state.spider.destroy()
  arc("send", state.skimmers[1], {x = ISLAND.x - 2, y = ISLAND.y - 2})
  arc("send", state.salvo, {x = ISLAND.x + 2, y = ISLAND.y - 2})
  watch("s1 island", state.skimmers[1], {x = ISLAND.x - 2, y = ISLAND.y - 2}, 3)
  watch("salvo island", state.salvo, {x = ISLAND.x + 2, y = ISLAND.y - 2}, 3)
end)

step("cross 2", 75, function() return arrived("s1 island") and arrived("salvo island") end, function()
  check("cross cliffs and water: Skimmer from beyond the cliffs to the island", arrived("s1 island") and straight("s1 island"),
    watch_detail("s1 island"))
  check("cross cliffs and water: Salvo from beyond the cliffs to the island", arrived("salvo island") and straight("salvo island"),
    watch_detail("salvo island"))
  -- escort: a Warden walks north from the shore; two Skimmers follow it
  local p = game.get_player(1)
  p.set_controller{type = defines.controllers.remote, surface = "nauvis", position = {x = 0, y = -30}}
  local made = arc("spawn", p.index, "warden", 1)
  state.warden = made[1]
  check("escort: Warden spawned", state.warden ~= nil)
  arc("escort", state.skimmers[2], state.warden)
  arc("escort", state.skimmers[3], state.warden)
  arc("send", state.warden, {x = 0, y = -55})
  watch("warden walk", state.warden, {x = 0, y = -55}, 3)
end)

local function escort_near()
  local w = entity(state.warden)
  local near = 0
  for i = 2, 3 do
    local e = entity(state.skimmers[i])
    if w and e and dist(e.position, w.position) < 10 then near = near + 1 end
  end
  return near
end

step("escort", 40, function() return arrived("warden walk") and escort_near() == 2 end, function()
  local w = entity(state.warden)
  local following, where = 0, {}
  for i = 2, 3 do
    local b = arc("bot", state.skimmers[i])
    if b and b.follow_target == state.warden and b.escorting == state.warden then following = following + 1 end
    where[#where + 1] = b and (pos(b.position) .. " waypoints " .. b.waypoints .. " speed " ..
      string.format("%.2f", entity(state.skimmers[i]).speed)) or "gone"
  end
  check("escort: the Warden walks 25 tiles", arrived("warden walk"), watch_detail("warden walk"))
  check("escort: both Skimmers follow it from the island", following == 2 and escort_near() == 2,
    escort_near() .. " within 10 tiles, " .. following .. " following; Warden " .. pos(w.position) ..
    "; Skimmers " .. table.concat(where, "; "))
  w.die()
end)

step("escort ends", 2, nil, function()
  local patrolling = 0
  for i = 2, 3 do
    local b = arc("bot", state.skimmers[i])
    if b and b.follow_target == nil and b.escorting == nil and b.waypoints == 4 and b.patrol_size == 4 then
      patrolling = patrolling + 1
    end
  end
  check("escort: when the Warden dies, its escort patrols again", patrolling == 2, patrolling)
  -- the Salvo flies back to land for the crash test
  arc("send", state.salvo, {x = -20.5, y = -20.5})
  watch("salvo home", state.salvo, {x = -20.5, y = -20.5}, 1.5)
end)

step("crash", 60, function() return arrived("salvo home") end, function()
  local s = entity(state.salvo)
  local nauvis = game.surfaces.nauvis
  local at = s.position
  local walls = {}
  for _, o in pairs({{2, 0}, {-2, 0}, {0, 2}, {0, -2}}) do
    local wall = nauvis.create_entity{name = "stone-wall", position = {at.x + o[1], at.y + o[2]}, force = "enemy"}
    if wall then walls[#walls + 1] = wall end
  end
  s.die()
  local hurt = 0
  for _, wall in pairs(walls) do
    if not wall.valid or wall.health < wall.max_health then hurt = hurt + 1 end
  end
  check("crash: the falling Salvo damages what is below", #walls == 4 and hurt == 4,
    hurt .. " of " .. #walls .. " walls hurt")
  local u = arc("usage", "player", "salvo")
  check("crash: the Salvo frees its cap slot", u.used == 0, u.used .. " / " .. u.cap)
end)

-- real input: right-click across the water from orbit
local function setup_click()
  local p = game.get_player(1)
  local selection = {}
  for _, unit in pairs(state.skimmers) do
    local e = entity(unit)
    if e then
      selection[#selection + 1] = e
      arc("send", unit, {x = ISLAND.x, y = ISLAND.y})
    end
  end
  p.cursor_stack.set_stack({name = "spidertron-remote"})
  p.spidertron_remote_selection = selection
  p.centered_on = selection[1]          -- remote view of Nauvis, following the first Skimmer
  p.zoom = 0.6
  check("click setup: remote view of Nauvis from the platform, Skimmers selected",
    p.surface.name == "nauvis" and p.physical_surface.platform ~= nil and #p.spidertron_remote_selection == #selection,
    #selection .. " selected, viewing " .. p.surface.name .. ", standing on " .. p.physical_surface.name)
  state.orders_before = 0
  for _, unit in pairs(state.skimmers) do
    local b = arc("bot", unit)
    if b then state.orders_before = state.orders_before + b.orbit_commands end
  end
  helpers.write_file(OUT .. "ready.txt",
    "remote view of the island from orbit, Skimmers selected; right-click land east of the water ring")
end

local function orbit_orders()
  local n = 0
  for _, unit in pairs(state.skimmers) do
    local b = arc("bot", unit)
    if b then n = n + b.orbit_commands end
  end
  return n
end

step("click setup", 25, function()
  for _, unit in pairs(state.skimmers) do
    local e = entity(unit)
    if e and dist(e.position, ISLAND) > 4 then return false end
  end
  return true
end, function()
  if (config.wait_click or 0) == 0 then finish(); return end
  setup_click()
end)

step("click", math.max(config.wait_click or 0, 1), function() return orbit_orders() > state.orders_before end, function(timed_out)
  if timed_out then check("click: a remote order from orbit", false, "no order"); finish(); return end
  state.target = arc("bot", state.skimmers[1]).anchor
  check("click: a remote order from orbit", true, "sent to " .. pos(state.target))
  for i, unit in pairs(state.skimmers) do watch("click " .. i, unit, state.target, 4) end
end)

step("click crossing", 60, function()
  for i in pairs(state.skimmers) do if not arrived("click " .. i) then return false end end
  return true
end, function()
  local off = dist(state.target, ISLAND)
  check("click: the order is across the water", off > 24, string.format("%.0f tiles from the island centre", off))
  local n = 0
  for i in pairs(state.skimmers) do if arrived("click " .. i) then n = n + 1 end end
  check("click: the Skimmers cross the water to it", n == #state.skimmers, n .. " of " .. #state.skimmers ..
    "; first: " .. watch_detail("click 1"))
  -- a close look at the wing for a screenshot
  local p = game.get_player(1)
  p.centered_on = entity(state.skimmers[1])
  p.zoom = 2
  helpers.write_file(OUT .. "look.txt", "close view of the wing")
end)

step("look", 20, function() return false end, function() finish() end)

script.on_event(defines.events.on_tick, function(event)
  if state.finished then return end
  if event.tick < 60 then return end
  if event.tick % 15 == 0 then
    poll_watches(event.tick)
    advance(event.tick)
  end
  if event.tick > 60 * 60 * 10 + (config.wait_click or 0) * 60 then
    check("scenario finished in time", false, queue[1] and queue[1].name)
    finish()
  end
end)
