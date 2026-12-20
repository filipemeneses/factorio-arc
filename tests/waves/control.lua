-- Salvo waves and flight poses for factorio-arc, run by tests/run.py waves.
--
-- On flat grass a rogue Salvo finds the player's character 40 tiles away (the character has a
-- huge health bonus, so it takes the fire):
--   ranging:  it aims for 2 s, then fires 1 or 2 rockets
--   push:     after a pause it flies at the character with the aim line on it, firing 4 rockets on
--             the way in, leaning forward, then pulls back to its distance
--   hit:      damaged by the character, it backs away facing it, leaning back
--   regroup:  it waits, then starts again with a ranging shot
--   player:   a player Salvo sent across the field leans forward on the way and levels out after
--   momentum: it starts slow, builds up to top speed, and slows down before it stops, nose up
--   body:     each Salvo's body is three script-drawn animations whose frame follows its facing
-- Pictures: waves-range.png, waves-push.png, waves-retreat.png, waves-player.png. Each check reads
-- what is drawn (the mod's render objects), not only the script's state. Runs at game speed 2.
-- Writes script-output/arc-test/results.json, notes.txt and done.txt.

local OUT = "arc-test/"
local SPEED = 2

local results, notes = {}, {}
local state = {hits = {}, samples = {}}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end

local function arc(fn, ...) return remote.call("factorio-arc", fn, ...) end
local function dist(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function entity(unit) return unit and game.get_entity_by_unit_number(unit) end
local function surface() return game.surfaces.nauvis end
local function character() return game.get_player(1).character end

local function finish()
  if state.finished then return end
  state.finished = true
  game.speed = 1
  helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
  helpers.write_file(OUT .. "notes.txt", table.concat(notes, "\n") .. "\n")
  helpers.write_file(OUT .. "done.txt", "done")
end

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
-- Helpers
------------------------------------------------------------------------------------------------

local ARENA = 96

local function flatten()
  local s = surface()
  s.request_to_generate_chunks({0, 0}, math.ceil(ARENA / 32) + 1)
  s.force_generate_chunk_requests()
  local area = {{-ARENA, -ARENA}, {ARENA, ARENA}}
  for _, e in pairs(s.find_entities_filtered{area = area}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  s.destroy_decoratives{area = area}
  local tiles = {}
  for x = -ARENA, ARENA - 1 do
    for y = -ARENA, ARENA - 1 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
  end
  s.set_tiles(tiles)
end

local function shot(name, position)
  game.take_screenshot
  {
    surface = surface(), position = position, resolution = {1280, 720}, zoom = 1, path = OUT .. name .. ".png",
    show_entity_info = false, hide_clouds = true, daytime = 0, force_render = true, anti_alias = true,
  }
end

-- What the mod draws for a Salvo's body: its animation objects, the pose they show and their frame.
local function body(e)
  local found = {}
  for _, o in pairs(rendering.get_all_objects("factorio-arc")) do
    if o.valid and o.type == "animation" and o.target and o.target.entity == e then found[#found + 1] = o end
  end
  local pose = found[1] and found[1].animation:match("^arc%-salvo%-(%a+)%-")
  return {count = #found, pose = pose, frame = found[1] and found[1].animation_frame, objects = found}
end

local function events(kind, after, unit)
  local out = {}
  for _, e in pairs(arc("rogue_log")) do
    if e.event == kind and e.tick >= (after or 0) and (not unit or e.unit == unit) then out[#out + 1] = e end
  end
  return out
end

local function hits_since(tick)
  local n = 0
  for _, h in pairs(state.hits) do
    if h.tick >= tick and h.cause == state.unit then n = n + 1 end
  end
  return n
end

-- the samples taken since tick (one per tick): phase, wave, steer, pose drawn, distance
local function samples_since(tick, upto)
  local out = {}
  for _, s in pairs(state.samples) do
    if s.tick >= tick and (not upto or s.tick <= upto) then out[#out + 1] = s end
  end
  return out
end

script.on_event(defines.events.on_entity_damaged, function(event)
  local e = event.entity
  if e.type == "character" then
    local cause = event.cause and event.cause.valid and event.cause.unit_number
    state.hits[#state.hits + 1] = {tick = event.tick, cause = cause, amount = event.final_damage_amount}
  end
end)

------------------------------------------------------------------------------------------------
-- Steps
------------------------------------------------------------------------------------------------

step("setup", 1, nil, function()
  game.speed = SPEED
  flatten()
  game.forces.enemy.kill_all_units()
  surface().always_day = true
  game.forces.player.character_health_bonus = 1000000
  local c = character()
  c.teleport({0, 0})
  c.health = c.max_health
  state.unit = arc("rogue_spawn", "nauvis", "salvo", 1, {x = 40, y = 0})[1]
  state.salvo = entity(state.unit)
  check("setup: a rogue Salvo 40 tiles from the character", state.salvo ~= nil)
  local b = state.salvo and body(state.salvo)
  check("body: three animations drawn for the Salvo", b and b.count == 3, b and (b.count .. " objects"))
  state.t0 = game.tick
end)

step("ranging", 20, function()
  return #events("fire", state.t0, state.unit) >= 1
end, function(timed_out)
  local aim = events("aim", state.t0, state.unit)[1]
  local fire = events("fire", state.t0, state.unit)[1]
  check("ranging: it aims, then fires", not timed_out and aim and fire, fire and ("wave " .. tostring(fire.wave)))
  if not (aim and fire) then return end
  check("ranging: the first wave fires 1 or 2 rockets", fire.wave == "range" and fire.rockets >= 1 and fire.rockets <= 2,
    tostring(fire.rockets) .. " rockets, wave " .. tostring(fire.wave))
  check("ranging: 2 s of warning", fire.tick - aim.tick >= 120, (fire.tick - aim.tick) .. " ticks")
  state.range_fire, state.range_rockets = fire, fire.rockets
  local c, e = character(), state.salvo
  notes[#notes + 1] = string.format("ranging from %.1f tiles", dist(c.position, e.position))
  shot("waves-range", {x = (c.position.x + e.position.x) / 2, y = (c.position.y + e.position.y) / 2})
end)

step("push", 20, function()
  local pushes = events("fire", state.range_fire and state.range_fire.tick + 1 or state.t0, state.unit)
  if not pushes[1] then return false end
  state.push_fire = pushes[1]
  if not state.push_shot and game.tick >= pushes[1].tick + 40 then
    state.push_shot = true
    local e = state.salvo
    shot("waves-push", {x = e.position.x - 6, y = e.position.y})
  end
  local r = arc("rogue", state.unit)
  return r and r.phase == "cool" and game.tick >= pushes[1].tick + 120
end, function(timed_out)
  local fire = state.push_fire
  check("push: a wave of 4 rockets follows the ranging shot", fire and fire.wave == "push" and fire.rockets == 4,
    fire and (tostring(fire.rockets) .. " rockets, wave " .. tostring(fire.wave)) or "none")
  if not fire then return end
  local aim = events("aim", state.range_fire.tick + 1, state.unit)[1]
  local during = samples_since(aim and aim.tick or fire.tick, fire.tick + 85)
  local start, closest, forward = during[1] and during[1].distance, 999, 0
  for _, s in pairs(during) do
    closest = math.min(closest, s.distance)
    if s.pose == "forward" then forward = forward + 1 end
  end
  check("push: it flies at the character", start and closest < start - 6,
    string.format("from %.1f to %.1f tiles", start or -1, closest))
  check("push: it leans forward on the way in", forward >= 20, forward .. " ticks of " .. #during .. " leaning forward")
  local hits = hits_since(state.range_fire.tick)
  check("push: every rocket fired reaches the character", hits == state.range_rockets + 4,
    hits .. " hits from " .. (state.range_rockets + 4) .. " rockets")
  notes[#notes + 1] = string.format("push: %.1f -> %.1f tiles, %d hits", start or -1, closest, hits)
end)

step("pull back", 8, function()
  local r = arc("rogue", state.unit)
  return r and r.phase == "idle"
end, function()
  local c, e = character(), state.salvo
  check("pull back: after the push it is back near its distance", dist(c.position, e.position) >= 20,
    string.format("%.1f tiles", dist(c.position, e.position)))
  state.hit_tick = game.tick
  e.damage(100, "player", "physical", character(), character())   -- source, cause
end)

step("hit", 6, function()
  local r = arc("rogue", state.unit)
  if r and r.phase == "retreat" and not state.retreat_shot and game.tick >= state.hit_tick + 60 then
    state.retreat_shot = true
    local e = state.salvo
    shot("waves-retreat", {x = e.position.x - 4, y = e.position.y})
  end
  return r and r.phase == "regroup"
end, function(timed_out)
  local retreat = events("retreat", state.hit_tick, state.unit)[1]
  check("hit: the Salvo backs off from what hit it", retreat and retreat.from == "character",
    retreat and ("from " .. tostring(retreat.from)) or "no retreat")
  local during = samples_since(state.hit_tick, game.tick)
  local start, far, back, facing = during[1] and during[1].distance, 0, 0, nil
  for _, s in pairs(during) do
    far = math.max(far, s.distance)
    if s.pose == "back" then back = back + 1 end
  end
  check("hit: it backs away", start and far > start + 8, string.format("from %.1f to %.1f tiles", start or -1, far))
  check("hit: it leans back as it goes", back >= 20, back .. " ticks of " .. #during .. " leaning back")
  local e, c = state.salvo, character()
  local want = math.atan2(c.position.x - e.position.x, e.position.y - c.position.y) / (2 * math.pi) % 1
  local off = math.abs((e.torso_orientation - want + 0.5) % 1 - 0.5)
  check("hit: its nose stays on the character", off < 0.04, string.format("%.3f of a turn off", off))
  state.regroup_tick = game.tick
end)

step("regroup", 20, function()
  return #events("aim", state.regroup_tick, state.unit) >= 1
end, function(timed_out)
  local aim = events("aim", state.regroup_tick, state.unit)[1]
  local r = arc("rogue", state.unit)
  check("regroup: it comes back and ranges again", aim and r and r.wave == "range",
    aim and string.format("aimed %.1f s after the hit, wave %s", (aim.tick - state.hit_tick) / 60, tostring(r and r.wave)) or "no aim")
  check("regroup: it waits before the next wave", aim and aim.tick - state.hit_tick >= 400,
    aim and ((aim.tick - state.hit_tick) .. " ticks") or "")
  if state.salvo.valid then state.salvo.destroy() end
  local units = arc("spawn", 1, "salvo", 1, {x = -40, y = 30})
  state.player = entity(units[1])
  state.player.autopilot_destination = {x = 40, y = 30}
  state.t_player = game.tick
  state.player_poses, state.track = {}, {}
end)

step("player", 30, function()
  local e = state.player
  local b = body(e)
  state.player_poses[b.pose or "none"] = (state.player_poses[b.pose or "none"] or 0) + 1
  state.top_speed = math.max(state.top_speed or 0, e.speed or 0)
  local dest = {x = 40, y = 30}
  local st = e.stickers and e.stickers[1]
  state.track[#state.track + 1] = {t = game.tick - state.t_player, speed = e.speed or 0, d = dist(e.position, dest), pose = b.pose,
    level = st and st.valid and st.name:match("%d+$") or "-", x = e.position.x}
  if not state.player_shot and game.tick >= state.t_player + 150 then
    state.player_shot = true
    shot("waves-player", {x = e.position.x, y = e.position.y - 1})
  end
  -- there: stop it (a player bot that runs out of orders starts patrolling at once)
  local queue = e.autopilot_destinations
  if #queue == 0 or dist(queue[1], dest) > 1 then
    e.autopilot_destination = nil
    return true
  end
  return false
end, function(timed_out)
  check("player: a player Salvo leans forward as it flies", (state.player_poses.forward or 0) >= 30,
    serpent.line(state.player_poses))
  -- momentum: slow off the mark, up to speed over a second or more, and slowing before it stops
  local early, fast_at, near, flare = 0, nil, 0, 0
  for _, s in ipairs(state.track) do
    if s.t <= 15 then early = math.max(early, s.speed) end
    if not fast_at and s.speed >= 0.18 then fast_at = s.t end
    if s.d <= 4 then near = math.max(near, s.speed) end
    if s.d <= 12 and s.pose == "back" then flare = flare + 1 end
  end
  check("momentum: it starts slow", early < 0.08, string.format("%.3f tiles a tick in its first 15 ticks", early))
  check("momentum: it builds up to top speed", fast_at and fast_at >= 45 and state.top_speed >= 0.19,
    string.format("0.18 tiles a tick after %s ticks, top %.3f", tostring(fast_at), state.top_speed))
  check("momentum: it slows down before it stops", near > 0 and near < 0.16,
    string.format("%.3f tiles a tick at most in its last 4 tiles", near))
  check("momentum: it lifts its nose as it brakes", flare >= 6, flare .. " ticks leaning back in its last 12 tiles")
  local last = state.track[#state.track]
  check("momentum: it is slow when it gets there", last and last.speed < 0.07,
    last and string.format("%.3f tiles a tick, %.1f tiles from the spot", last.speed, last.d))
  local start
  for _, s in ipairs(state.track) do
    if s.speed > 0 then start = s.t break end
  end
  notes[#notes + 1] = string.format("player Salvo: moving %s ticks after its order, 0.18 tiles a tick after %s",
    tostring(start), tostring(fast_at))
  notes[#notes + 1] = string.format("player Salvo top speed %.3f tiles a tick", state.top_speed or 0)
  state.t_stop = game.tick
end)

step("body", 3, function() return game.tick >= state.t_stop + 40 end, function()
  local e = state.player
  local b = body(e)
  check("body: it levels out once it stops", b.pose == "level", tostring(b.pose))
  e.torso_orientation = 0.25
  state.t_turn = game.tick
end)

step("frame", 1, function() return game.tick >= state.t_turn + 4 end, function()
  local b = body(state.player)
  check("body: the frame follows its facing (east is frame 16 of 64)", b.frame == 16, tostring(b.frame))
  finish()
end)

script.on_event(defines.events.on_tick, function(event)
  if state.finished then return end
  if event.tick < 60 then return end
  local e = state.salvo
  if e and e.valid then
    local r = arc("rogue", state.unit)
    local b = body(e)
    state.samples[#state.samples + 1] =
    {
      tick = event.tick, phase = r and r.phase, wave = r and r.wave, steer = r and r.steer, pose = b.pose,
      distance = dist(e.position, character().position),
    }
  end
  advance(event.tick)
end)
