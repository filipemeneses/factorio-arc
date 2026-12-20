-- Art check for factorio-arc, run by tests/run.py look: pictures of a bot in game, standing and walking.
--
-- A player bot and a rogue bot of one kind (config.kind, the Warden unless run.py --kind says) stand
-- on flat grass, a vanilla spidertron beside them for scale. The scenario holds both torsos at 4
-- facings in turn and takes a close screenshot of each (script-output/arc-test/look-<facing>.png),
-- one at night (look-night.png), then sends them walking and takes a few more (look-walk-<n>.png),
-- and one wide picture of all three (look-wide.png). Pictures only: the checks are that the bots
-- exist; notes.txt gives the player bot's height and selection box. Writes results.json and done.txt.

local OUT = "arc-test/"
local config = require("config")
local KIND = config.kind or "warden"
local NAME = "arc-" .. KIND
local SPOT, ROGUE_SPOT, PEER_SPOT = {x = 0.5, y = 0.5}, {x = 8.5, y = 0.5}, {x = -8.5, y = 0.5}
local START, HOLD, FACINGS = 120, 90, 4
local WALK = START + HOLD * FACINGS
local WALK_SHOTS = {WALK + 60, WALK + 100, WALK + 140, WALK + 180}

local results, notes = {}, {}
local state = {}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end
local function arc(fn, ...) return remote.call("factorio-arc", fn, ...) end
local function surface() return game.surfaces.nauvis end

local function flatten(r)
  local s = surface()
  s.request_to_generate_chunks({0, 0}, 3)
  s.force_generate_chunk_requests()
  local area = {{-r, -r}, {r, r}}
  for _, e in pairs(s.find_entities_filtered{area = area}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  s.destroy_decoratives{area = area}
  local tiles = {}
  for x = -r, r - 1 do for y = -r, r - 1 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles)
end

local function shot(name, position, zoom, resolution, daytime)
  game.take_screenshot
  {
    surface = surface(), position = position, resolution = resolution or {768, 768}, zoom = zoom,
    path = OUT .. name .. ".png", show_entity_info = false, hide_clouds = true, daytime = daytime or 0,
    force_render = true, anti_alias = true,
  }
end

local function bots() return {state.bot, state.rogue} end

script.on_event(defines.events.on_tick, function(event)
  local tick = event.tick
  if state.finished then return end
  if tick == 60 then
    flatten(64)
    game.forces.enemy.kill_all_units()
    surface().always_day = true
    local c = game.get_player(1).character
    if c then c.teleport({-40, 20}) end
    local unit = arc("spawn", 1, KIND, 1, SPOT)[1]
    state.bot = unit and game.get_entity_by_unit_number(unit)
    local made = arc("rogue_spawn", "nauvis", KIND, 1, ROGUE_SPOT)
    local first = type(made) == "table" and made[1] or made
    state.rogue = type(first) == "number" and game.get_entity_by_unit_number(first) or first
    if not (state.rogue and state.rogue.valid) then
      state.rogue = surface().find_entities_filtered{name = NAME, force = "enemy", limit = 1}[1]
    end
    state.peer = surface().create_entity{name = "spidertron", position = PEER_SPOT, force = "player"}
    check("a player " .. KIND .. " stands at the spot", state.bot and state.bot.valid)
    check("a rogue " .. KIND .. " stands beside it", state.rogue and state.rogue.valid)
    if state.bot and state.bot.valid then
      local e, b = state.bot, state.bot.selection_box
      notes[#notes + 1] = string.format("%s height %.2f; selection box (%.2f, %.2f) to (%.2f, %.2f) from its position",
        NAME, prototypes.entity[NAME].height, b.left_top.x - e.position.x, b.left_top.y - e.position.y,
        b.right_bottom.x - e.position.x, b.right_bottom.y - e.position.y)
    end
  elseif tick > 60 and tick < WALK then
    local index = math.max(0, math.floor((tick - START) / HOLD))
    for _, e in pairs(bots()) do
      if e and e.valid then
        e.autopilot_destination = nil
        e.torso_orientation = index / FACINGS
      end
    end
    if tick >= START and (tick - START) % HOLD == HOLD - 1 and state.bot and state.bot.valid then
      local p = state.bot.position
      shot("look-" .. index, {p.x + 4, p.y - 0.5}, 2, {1024, 512})
      if index == 0 then shot("look-night", {p.x + 4, p.y - 4}, 1, {1024, 512}, 0.5) end
    end
  elseif tick == WALK then
    for _, e in pairs(bots()) do
      if e and e.valid then e.autopilot_destination = {e.position.x - 3, e.position.y + 14} end
    end
  elseif tick > WALK and tick <= WALK_SHOTS[#WALK_SHOTS] then
    for n, t in ipairs(WALK_SHOTS) do
      if tick == t and state.bot and state.bot.valid then
        local p = state.bot.position
        shot("look-walk-" .. n, {p.x + 4, p.y - 0.5}, 2, {1024, 512})
      end
    end
  elseif tick == WALK_SHOTS[#WALK_SHOTS] + 30 then
    for _, e in pairs(bots()) do if e and e.valid then e.autopilot_destination = nil end end
  elseif tick == WALK_SHOTS[#WALK_SHOTS] + 150 then
    if state.bot and state.bot.valid then
      local p = state.bot.position
      shot("look-wide", {p.x, p.y - 0.5}, 1, {1280, 640})
    end
    helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
    helpers.write_file(OUT .. "notes.txt", table.concat(notes, "\n") .. "\n")
  elseif tick == WALK_SHOTS[#WALK_SHOTS] + 210 then
    state.finished = true
    helpers.write_file(OUT .. "done.txt", "done")
  end
end)
