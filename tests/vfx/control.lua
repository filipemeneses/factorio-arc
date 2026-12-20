-- Gun-fire placement check for factorio-arc, run by tests/run.py vfx.
--
-- One bot of each kind (player force, standing still) fires at an unarmed enemy gun turret 10 tiles
-- east, healed every tick. The scenario holds each torso at 8 facings in turn (60 ticks each) and
-- records where each muzzle effect appears, relative to the bot: the gunshot flash for bullets,
-- each rocket where it is first seen for the Salvo. "salvo rocket" lines follow a rocket for two more
-- ticks: its first step is about 0.12 tiles, so it started one step back from where it was first seen.
-- It writes the mean offset per facing to notes.txt and takes close screenshots
-- (script-output/arc-test/shot-<kind>-<facing>.png) at the first flash of 4 facings; a small magenta
-- ring marks each flash, so it can be compared with where the gun is drawn.
-- Writes script-output/arc-test/results.json and done.txt.

local OUT = "arc-test/"
local KINDS = {"skimmer", "salvo", "warden"}
local SPOT = {skimmer = {x = 0.5, y = -30.5}, salvo = {x = 0.5, y = 0.5}, warden = {x = 0.5, y = 30.5}}
local MUZZLE = {skimmer = "explosion-gunshot", warden = "explosion-gunshot", salvo = "rocket"}
local START, HOLD, FACINGS = 120, 60, 8
local PICTURE = {[1] = true, [3] = true, [5] = true, [7] = true}

local results, notes = {}, {}
local state = {bots = {}, targets = {}, seen = {}, sums = {}, pictured = {}, last = {}, tracks = {}}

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

local function height(name)
  local ok, h = pcall(function() return prototypes.entity[name].height end)
  return ok and h or 0
end

script.on_event(defines.events.on_tick, function(event)
  local tick = event.tick
  if state.finished then return end
  if tick == 60 then
    flatten(64)
    game.forces.enemy.kill_all_units()
    surface().always_day = true
    local c = game.get_player(1).character
    if c then c.teleport({-40, 0}) end
    state.heights = {}
    for _, kind in ipairs(KINDS) do
      local unit = arc("spawn", 1, kind, 1, SPOT[kind])[1]
      local e = game.get_entity_by_unit_number(unit)
      state.bots[kind] = e
      state.heights[kind] = height(e.name)
      local p = SPOT[kind]
      local t = surface().create_entity{name = "gun-turret", position = {p.x + 10, p.y}, force = "enemy"}
      state.targets[#state.targets + 1] = t
      state.sums[kind] = {}
    end
  elseif tick > 60 and tick < START + HOLD * FACINGS then
    for _, target in pairs(state.targets) do if target.valid then target.health = target.max_health end end
    local index = math.max(0, math.floor((tick - START) / HOLD))
    local facing = index / FACINGS
    for _, kind in ipairs(KINDS) do
      local e = state.bots[kind]
      if e and e.valid then
        e.autopilot_destination = nil
        e.torso_orientation = facing
        -- the first 10 ticks of a facing are not counted, as a flash from the old facing may linger,
        -- but rockets are followed through them: one fired then is not taken for a new one later
        if tick >= START then
          local counting = (tick - START) % HOLD >= 10
          local sum = state.sums[kind][index] or {n = 0, x = 0, y = 0}
          state.sums[kind][index] = sum
          local now = {}
          for _, m in pairs(surface().find_entities_filtered{name = MUZZLE[kind], position = e.position, radius = 7}) do
            now[#now + 1] = m.position
            local born = string.format("%s %.3f %.3f", kind, m.position.x, m.position.y)
            -- a rocket moves every tick: it is new only where no rocket was a tick ago
            local fresh = not state.seen[born]
            if fresh and kind == "salvo" then
              for _, q in pairs(state.last[kind] or {}) do
                if (q.x - m.position.x) ^ 2 + (q.y - m.position.y) ^ 2 < 0.8 ^ 2 then fresh = false break end
              end
            end
            state.seen[born] = true
            if fresh and counting and kind == "salvo" and #state.tracks < 48 then
              -- follow the rocket for two more ticks: its step backs out where it started
              state.tracks[#state.tracks + 1] = {rocket = m, facing = facing, bot = e.position, path = {m.position}}
            end
            if fresh and counting then
              sum.n = sum.n + 1
              sum.x = sum.x + m.position.x - e.position.x
              sum.y = sum.y + m.position.y - e.position.y
              rendering.draw_circle{surface = surface(), target = m.position, radius = 0.12, width = 2,
                color = {r = 1, g = 0, b = 1}, time_to_live = 20}
              local shot = kind .. "-" .. index
              if PICTURE[index] and not state.pictured[shot] then
                state.pictured[shot] = true
                game.take_screenshot
                {
                  surface = surface(), position = {e.position.x, e.position.y - state.heights[kind]},
                  resolution = {512, 512}, zoom = 4, path = OUT .. "shot-" .. shot .. ".png",
                  show_entity_info = false, hide_clouds = true, daytime = 0, force_render = true, anti_alias = true,
                }
              end
            end
          end
          state.last[kind] = now
        end
      end
    end
  end
  for _, tr in pairs(state.tracks) do
    if #tr.path < 3 and tr.rocket.valid and tr.seen_tick ~= tick then
      if tr.seen_tick then tr.path[#tr.path + 1] = tr.rocket.position end
      tr.seen_tick = tick
    end
  end
  if tick == START + HOLD * FACINGS then
    for _, tr in pairs(state.tracks) do
      local q = {}
      for _, pos in ipairs(tr.path) do q[#q + 1] = string.format("(%.2f, %.2f)", pos.x - tr.bot.x, pos.y - tr.bot.y) end
      notes[#notes + 1] = string.format("salvo rocket at facing %.3f: %s", tr.facing, table.concat(q, " "))
    end
    for _, kind in ipairs(KINDS) do
      local seen, parts = 0, {}
      for index = 0, FACINGS - 1 do
        local sum = state.sums[kind][index]
        if sum and sum.n > 0 then
          seen = seen + 1
          notes[#notes + 1] = string.format("%s facing %.3f: (%.3f, %.3f) from %d", kind, index / FACINGS,
            sum.x / sum.n, sum.y / sum.n, sum.n)
          parts[#parts + 1] = string.format("%.3f (%.2f, %.2f)", index / FACINGS, sum.x / sum.n, sum.y / sum.n)
        end
      end
      check(kind .. ": muzzle offset at each facing (height " .. state.heights[kind] .. ")", seen == FACINGS,
        table.concat(parts, " | "))
    end
    helpers.write_file(OUT .. "notes.txt", table.concat(notes, "\n") .. "\n")
    helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
  elseif tick == START + HOLD * FACINGS + 60 then
    state.finished = true
    helpers.write_file(OUT .. "done.txt", "done")
  end
end)
