-- Balance measurements for factorio-arc, run by tests/run.py balance.
-- Fights run in arenas on flat Nauvis grass, with every bullet, shooting speed and explosive upgrade
-- a player can research before leaving Nauvis. Round 1, at enemy evolution 0.5 (about where a player
-- is when they reach space platforms): fights a bot should win. Round 2, at evolution 0.9: behemoths
-- and large nests, to find where each bot stops. The fights of a round run at once; a fight ends when
-- its enemies are all dead (won), its bots are all dead (lost), or after 180 s (timed out). Every
-- result is reported with its numbers; the checks pass when the fight finished, so read the details.
-- Writes script-output/arc-test/results.json and done.txt.

local OUT = "arc-test/"
local SPEED = 4
local LIMIT = 180 * 60

local results = {}
local state = {fights = {}, round = 0}

local function check(name, ok, detail)
  results[#results + 1] = {name = name, ok = ok and true or false, detail = detail ~= nil and tostring(detail) or nil}
end
local function arc(fn, ...) return remote.call("factorio-arc", fn, ...) end
local function entity(unit) return unit and game.get_entity_by_unit_number(unit) end

-- A fight: a name, the bot kind and count, what it fights (a wave of units, or a nest of spawners
-- and worms), and where the bots stand: "in" = sent into the nest, a number = that many tiles short
-- of it.
local SMALL = {spawners = 2, worm = "small-worm-turret", worms = 2}
local MEDIUM = {spawners = 2, worm = "medium-worm-turret", worms = 2}
local BIG = {spawners = 2, worm = "big-worm-turret", worms = 2}
local LARGE_BIG = {spawners = 6, worm = "big-worm-turret", worms = 6}
local BEHEMOTH = {spawners = 4, worm = "behemoth-worm-turret", worms = 4}

local ROUNDS =
{
  {
    evolution = 0.5,
    fights =
    {
      {name = "wing vs 10 medium biters", kind = "skimmer", count = 3, wave = {["medium-biter"] = 10}},
      {name = "wing vs 5 big biters", kind = "skimmer", count = 3, wave = {["big-biter"] = 5}},
      {name = "wing into a small-worm nest", kind = "skimmer", count = 3, nest = SMALL, stand = "in"},
      {name = "Salvo vs 20 medium biters", kind = "salvo", count = 1, wave = {["medium-biter"] = 20}},
      {name = "Salvo vs 10 big biters", kind = "salvo", count = 1, wave = {["big-biter"] = 10}},
      {name = "Salvo 30 tiles off a medium-worm nest", kind = "salvo", count = 1, nest = MEDIUM, stand = 30},
      {name = "Salvo 30 tiles off a big-worm nest", kind = "salvo", count = 1, nest = BIG, stand = 30},
      {name = "Warden vs 10 big biters", kind = "warden", count = 1, wave = {["big-biter"] = 10}},
      {name = "Warden into a medium-worm nest", kind = "warden", count = 1, nest = MEDIUM, stand = "in"},
      {name = "Warden into a big-worm nest", kind = "warden", count = 1, nest = BIG, stand = "in"},
    },
  },
  {
    evolution = 0.9,
    fights =
    {
      {name = "wing vs 20 big biters", kind = "skimmer", count = 3, wave = {["big-biter"] = 20}},
      {name = "wing vs 3 behemoth biters", kind = "skimmer", count = 3, wave = {["behemoth-biter"] = 3}},
      {name = "wing into a big-worm nest", kind = "skimmer", count = 3, nest = BIG, stand = "in"},
      {name = "Salvo vs 5 behemoth biters", kind = "salvo", count = 1, wave = {["behemoth-biter"] = 5}},
      {name = "Salvo 30 tiles off a large nest (6 spawners, 6 big worms)", kind = "salvo", count = 1, nest = LARGE_BIG, stand = 30},
      {name = "Salvo 30 tiles off a behemoth-worm nest", kind = "salvo", count = 1, nest = BEHEMOTH, stand = 30},
      {name = "Warden vs 20 big biters", kind = "warden", count = 1, wave = {["big-biter"] = 20}},
      {name = "Warden vs 5 behemoth biters", kind = "warden", count = 1, wave = {["behemoth-biter"] = 5}},
      {name = "Warden into a large nest (6 spawners, 6 big worms)", kind = "warden", count = 1, nest = LARGE_BIG, stand = "in"},
      {name = "Warden into a behemoth-worm nest", kind = "warden", count = 1, nest = BEHEMOTH, stand = "in"},
    },
  },
}

local function arena_centre(i)
  local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
  return {x = -240 + col * 160, y = -160 + row * 160}
end
local ARENA = {{-320, -240}, {320, 240}}

local function flatten(surface)
  surface.request_to_generate_chunks({0, 0}, 10)
  surface.force_generate_chunk_requests()
  for _, e in pairs(surface.find_entities_filtered{area = ARENA}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  surface.destroy_decoratives{area = ARENA}
  local tiles = {}
  for x = ARENA[1][1], ARENA[2][1] - 1 do
    for y = ARENA[1][2], ARENA[2][2] - 1 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
  end
  surface.set_tiles(tiles)
end

local function enemies(fight)
  return game.surfaces.nauvis.find_entities_filtered
  {
    force = "enemy", type = {"unit", "unit-spawner", "turret"}, position = fight.centre, radius = 75,
  }
end

local function ammo(unit)
  local e = entity(unit)
  return e and e.get_inventory(defines.inventory.spider_ammo).get_item_count() or 0
end

local function start(i, def)
  local surface = game.surfaces.nauvis
  local centre = arena_centre(i)
  local fight = {def = def, centre = centre, units = {}, ammo0 = {}, health0 = 0, tick = game.tick}
  -- enemies 30 tiles east of the bots' spot
  local target = {x = centre.x + 30, y = centre.y}
  local spot = centre
  if def.nest then
    local n = def.nest
    for k = 1, n.spawners do
      local a = k * 2 * math.pi / n.spawners
      surface.create_entity{name = "biter-spawner", position = {target.x + 8 * math.cos(a), target.y + 8 * math.sin(a)}, force = "enemy"}
    end
    for k = 1, n.worms do
      local a = (k + 0.5) * 2 * math.pi / n.worms
      surface.create_entity{name = n.worm, position = {target.x + 4 * math.cos(a), target.y + 4 * math.sin(a)}, force = "enemy"}
    end
    if def.stand ~= "in" then spot = {x = target.x - def.stand, y = target.y} end
  end
  local made = arc("spawn", 1, def.kind, def.count, spot)
  for _, unit in pairs(made) do
    fight.units[#fight.units + 1] = unit
    fight.ammo0[unit] = ammo(unit)
    fight.health0 = fight.health0 + entity(unit).max_health
    if def.stand == "in" then arc("send", unit, target) end
  end
  if def.wave then
    for name, n in pairs(def.wave) do
      for k = 1, n do
        local a = k * 2 * math.pi / n
        local biter = surface.create_entity{name = name, position = {target.x + 4 * math.cos(a), target.y + 4 * math.sin(a)}, force = "enemy"}
        if biter then
          biter.commandable.set_command
          {
            type = defines.command.attack_area, destination = spot, radius = 20,
            distraction = defines.distraction.by_anything,
          }
        end
      end
    end
  end
  fight.enemies0 = #enemies(fight)
  state.fights[i] = fight
end

local function report(fight, outcome)
  fight.done = true
  local alive, health, used = 0, 0, 0
  for _, unit in pairs(fight.units) do
    local e = entity(unit)
    if e then
      alive = alive + 1
      health = health + e.health
      used = used + (fight.ammo0[unit] - ammo(unit))
    end
  end
  local def = fight.def
  local ammo_note = def.kind == "skimmer" and "" or string.format(", ammo used by survivors %d of %d", used, fight.ammo0[fight.units[1]] or 0)
  check(string.format("evolution %.1f: %s", state.evolution, def.name), outcome ~= "timed out",
    string.format("%s in %.0f s; %d of %d bots left, health %.0f%%; enemies left %d of %d at start%s",
    outcome, (game.tick - fight.tick) / 60, alive, #fight.units, 100 * health / fight.health0,
    #enemies(fight), fight.enemies0, ammo_note))
end

local function poll()
  local open = 0
  for _, fight in pairs(state.fights) do
    if not fight.done then
      local alive = 0
      for _, unit in pairs(fight.units) do if entity(unit) then alive = alive + 1 end end
      if alive == 0 then report(fight, "LOST")
      elseif #enemies(fight) == 0 then report(fight, "WON")
      elseif game.tick - fight.tick > LIMIT then report(fight, "timed out")
      else open = open + 1 end
    end
  end
  return open
end

-- clear the arenas of the last round and start the next; false when there is none
local function next_round()
  local surface = game.surfaces.nauvis
  for _, e in pairs(surface.find_entities_filtered{area = ARENA}) do
    if e.valid and e.type ~= "character" then e.destroy() end
  end
  state.round = state.round + 1
  local round = ROUNDS[state.round]
  if not round then return false end
  state.evolution = round.evolution
  game.forces.enemy.set_evolution_factor(round.evolution, surface)
  state.fights = {}
  for i, def in ipairs(round.fights) do start(i, def) end
  return true
end

local function research()
  -- upgrades researchable with Nauvis science packs only
  local nauvis_packs = {["automation-science-pack"] = true, ["logistic-science-pack"] = true,
    ["military-science-pack"] = true, ["chemical-science-pack"] = true, ["production-science-pack"] = true,
    ["utility-science-pack"] = true, ["space-science-pack"] = true}
  local researched = {}
  for name, tech in pairs(game.forces.player.technologies) do
    if name:find("^physical%-projectile%-damage") or name:find("^weapon%-shooting%-speed") or name:find("^stronger%-explosives") then
      local ok = tech.prototype.max_level == tech.prototype.level   -- skip the infinite ones
      for _, ingredient in pairs(tech.research_unit_ingredients) do
        if not nauvis_packs[ingredient.name] then ok = false end
      end
      if ok then
        tech.researched = true
        researched[#researched + 1] = name
      end
    end
  end
  table.sort(researched)
  return table.concat(researched, ", ")
end

script.on_event(defines.events.on_tick, function(event)
  if state.finished then return end
  if event.tick == 60 then
    game.speed = SPEED
    local surface = game.surfaces.nauvis
    flatten(surface)
    game.forces.enemy.kill_all_units()
    game.map_settings.enemy_expansion.enabled = false
    check("research: upgrades in effect", true, research())
    local p = game.get_player(1)
    if p.character then
      p.character.destructible = false
      p.character.teleport({0, 0})
    end
    game.forces.player.chart(surface, ARENA)
  elseif event.tick == 120 then
    next_round()
  elseif event.tick > 120 and event.tick % 30 == 0 then
    if poll() == 0 and not next_round() then
      state.finished = true
      game.speed = 1
      helpers.write_file(OUT .. "results.json", helpers.table_to_json(results))
      helpers.write_file(OUT .. "done.txt", "done")
    end
  end
end)
