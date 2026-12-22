-- Pictures for the logo, run by tests/run.py portrait: each bot whole (legs, body, shadow), facing
-- south-east, on a white and on a dark lab floor, with an empty plate of each floor. From the four
-- pictures art/logo/make_logo.py works out what the bot covers, and cuts it out.
-- Writes script-output/arc-test/<kind>-<white|dark>.png, plate-<kind>-<white|dark>.png, results.json
-- and done.txt.

local OUT = "arc-test/"
local FACING = 28 / 64
local SPOTS = {warden = {x = -16.5, y = 0.5}, salvo = {x = 0.5, y = 0.5}, skimmer = {x = 16.5, y = 0.5}}
local FLOORS = {"lab-white", "lab-dark-1"}
local results, bots, finished = {}, {}, false

local function floor(name)
  local tiles = {}
  for x = -32, 31 do for y = -16, 15 do tiles[#tiles + 1] = {name = name, position = {x, y}} end end
  game.surfaces.nauvis.set_tiles(tiles)
end

local function shots(prefix, name)
  for kind, spot in pairs(SPOTS) do
    game.take_screenshot
    {
      surface = game.surfaces.nauvis, position = {spot.x, spot.y - 0.5}, resolution = {768, 768}, zoom = 2,
      path = OUT .. prefix .. kind .. "-" .. name .. ".png", show_entity_info = false, hide_clouds = true,
      daytime = 0, force_render = true, anti_alias = true,
    }
  end
end

-- 120 ticks between the floors: a whole number of the fans' loops
local steps =
{
  [60] = function()
    local s = game.surfaces.nauvis
    s.request_to_generate_chunks({0, 0}, 3)
    s.force_generate_chunk_requests()
    for _, e in pairs(s.find_entities_filtered{area = {{-48, -32}, {48, 32}}}) do
      if e.valid and e.type ~= "character" then e.destroy() end
    end
    s.destroy_decoratives{area = {{-48, -32}, {48, 32}}}
    s.always_day = true
    game.forces.enemy.kill_all_units()
    local c = game.get_player(1).character
    if c then c.teleport({0, 40}) end
    floor(FLOORS[1])
  end,
  [90] = function() shots("plate-", "white") end,
  [100] = function() floor(FLOORS[2]) end,
  [130] = function() shots("plate-", "dark") end,
  [140] = function()
    for kind, spot in pairs(SPOTS) do
      local unit = remote.call("factorio-arc", "spawn", 1, kind, 1, spot)[1]
      bots[kind] = unit and game.get_entity_by_unit_number(unit)
      results[#results + 1] = {name = kind .. " stands on the floor", ok = bots[kind] ~= nil and bots[kind].valid}
    end
  end,
  [360] = function() shots("", "dark") end,
  [370] = function() floor(FLOORS[1]) end,
  [480] = function() shots("", "white") end,
  [500] = function() helpers.write_file(OUT .. "results.json", helpers.table_to_json(results)) end,
  [540] = function()
    finished = true
    helpers.write_file(OUT .. "done.txt", "done")
  end,
}

script.on_event(defines.events.on_tick, function(event)
  if finished then return end
  if steps[event.tick] then steps[event.tick]() end
  for kind, e in pairs(bots) do
    if e.valid then
      e.autopilot_destination = nil
      e.torso_orientation = FACING
      if event.tick == 141 then e.teleport(SPOTS[kind]) end
    end
  end
end)
