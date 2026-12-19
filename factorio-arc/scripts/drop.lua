-- Orbital drop. The player drags the drop designator over a charted spot in the remote view of the
-- planet below their platform. The script checks the drop rules and the uplink cap, takes one bot
-- item from a drop bay (the kind picked in picker.lua, or the first found), and launches a cargo
-- pod from the platform hub to land exactly on that spot. When the pod lands, it becomes the bot,
-- or a wing of 3 Skimmers. A resupply crate drops the same way, with no drop rule or cap: it fills
-- the guns of the nearest Salvo or Warden in reach and spills what they can't take beside it.
--
-- storage.pods[pod unit_number] = {kind, count, force, player_index, aim, tick}
-- storage.drops = the last 20 landings, newest first:
--   {kind, aim, landed, units, surface, tick, launched_tick}, and for a crate {target, filled, spilled}

local bots = require("scripts.bots")
local patrol = require("scripts.patrol")
local uplink = require("scripts.uplink")

local drop = {}

drop.BAY = "arc-drop-bay"
drop.DESIGNATOR = "arc-drop-designator"

-- What each bot needs from the planet: flyers a lift ratio, pressure (hPa) / gravity (m/s2);
-- the Warden walks, so it needs only gravity.
drop.RULES =
{
  skimmer = {lift = 20},
  salvo = {lift = 50},
  warden = {gravity = 1},
}

-- what a drop can carry: the three bots and the resupply crate, in the picker's order (also the
-- order a drop with no pick takes them in)
drop.ORDER = {"skimmer", "salvo", "warden", "resupply"}
drop.ITEMS = {skimmer = "arc-skimmer-wing", salvo = "arc-salvo", warden = "arc-warden", resupply = "arc-resupply-crate"}

-- a crate's contents (its recipe's ingredients), and how far from where it lands it finds a bot
drop.CRATE = {{name = "piercing-rounds-magazine", count = 50}, {name = "rocket", count = 20}}
drop.CRATE_REACH = 16   -- covers a bot anywhere on its 12-tile patrol round the spot it was sent to
drop.CRATE_TAKERS = {"salvo", "warden"}

function drop.init()
  storage.pods = storage.pods or {}
  storage.drops = storage.drops or {}
end

local function bot_name(kind) return {"entity-name." .. bots.ENTITIES[kind]} end
local function item_name(kind) return {"item-name." .. drop.ITEMS[kind]} end

-- where each bot of one pod lands, around the pod: a wing of 3 lands in a triangle
local FORMATION =
{
  [1] = {{0, 0}},
  [3] = {{0, -1.6}, {-1.4, 0.9}, {1.4, 0.9}},
}

drop.on_launched = nil   -- set by control.lua: refreshes the picker's counts

-- Can this kind of bot drop on this surface? Returns true, or false and a message.
function drop.rule_ok(kind, surface)
  local rule = drop.RULES[kind]
  local pressure = surface.get_property("pressure")
  local gravity = surface.get_property("gravity")
  local lift = gravity > 0 and pressure / gravity or 0
  if rule.gravity and gravity < rule.gravity then
    return false, {"arc.drop-rule-gravity", bot_name(kind), rule.gravity, string.format("%g", gravity)}
  end
  if rule.lift and lift < rule.lift then
    return false, {"arc.drop-rule-lift", bot_name(kind), rule.lift, string.format("%.0f", lift)}
  end
  return true
end

-- Bots of a kind still in the air for this force.
local function in_flight(force, kind)
  local n = 0
  for _, pod in pairs(storage.pods) do
    if pod.force == force.name and pod.kind == kind then n = n + pod.count end
  end
  return n
end

-- Bots of a kind in play or on the way, and how many the force's powered uplinks allow.
function drop.usage(force, kind)
  return bots.count(force, kind) + in_flight(force, kind), bots.CAPS[kind] * uplink.powered(force)
end

-- A kind with an item in a drop bay on this platform surface (the wanted kind, or the first
-- found), and that bay.
local function find_bot_item(surface, force, wanted)
  local bays = surface.find_entities_filtered{name = drop.BAY, force = force}
  for _, kind in ipairs(wanted and {wanted} or drop.ORDER) do
    for _, bay in pairs(bays) do
      if bay.get_inventory(defines.inventory.chest).get_item_count(drop.ITEMS[kind]) > 0 then
        return kind, bay
      end
    end
  end
end

-- Drop items of each kind in the drop bays on this platform surface.
function drop.bay_counts(surface, force)
  local counts = {}
  for _, kind in ipairs(drop.ORDER) do counts[kind] = 0 end
  for _, bay in pairs(surface.find_entities_filtered{name = drop.BAY, force = force}) do
    local inventory = bay.get_inventory(defines.inventory.chest)
    for _, kind in ipairs(drop.ORDER) do
      counts[kind] = counts[kind] + inventory.get_item_count(drop.ITEMS[kind])
    end
  end
  return counts
end

-- Launch a drop for this player onto position on surface: the given kind, else the player's pick,
-- else the first item found. Returns true and the kind, or false and a localised reason.
function drop.request(player, surface, position, kind)
  local planet = surface.planet
  if not planet then return false, {"arc.drop-not-planet"} end
  local platform = player.physical_surface.platform
  if not platform then return false, {"arc.drop-not-on-platform"} end
  local parked = platform.space_location
  if not (parked and parked.name == planet.name) then
    return false, {"arc.drop-not-over-planet", planet.prototype.localised_name}
  end
  if not player.force.is_chunk_charted(surface, {math.floor(position.x / 32), math.floor(position.y / 32)}) then
    return false, {"arc.drop-not-charted"}
  end

  local wanted = kind or (storage.picks and storage.picks[player.index])
  local bay
  kind, bay = find_bot_item(platform.surface, player.force, wanted)
  if not kind then
    return false, wanted and {"arc.drop-bay-empty-kind", item_name(wanted)} or {"arc.drop-bay-empty"}
  end
  local count = 1
  if kind ~= "resupply" then
    local ok, why = drop.rule_ok(kind, surface)
    if not ok then return false, why end
    count = bots.PER_ITEM[kind]
    local used, cap = drop.usage(player.force, kind)
    if used + count > cap then return false, {"arc.drop-cap", bot_name(kind), used, cap} end
  end

  local hub = platform.hub
  if not (hub and hub.valid) then return false, {"arc.drop-no-hub"} end
  local pod = hub.create_cargo_pod()
  if not pod then return false, {"arc.drop-no-hatch"} end

  local item = drop.ITEMS[kind]
  bay.get_inventory(defines.inventory.chest).remove({name = item, count = 1})
  -- the pod carries the item, so it still lands as cargo if this script is ever removed mid-flight
  local cargo = pod.get_inventory(defines.inventory.cargo_unit)
  if cargo then cargo.insert({name = item, count = 1}) end
  storage.pods[pod.unit_number] =
  {
    kind = kind, count = count, force = player.force.name, player_index = player.index,
    aim = {x = position.x, y = position.y}, tick = game.tick,
  }
  script.register_on_object_destroyed(pod)
  pod.cargo_pod_destination =
  {
    type = defines.cargo_destination.surface,
    surface = surface,
    position = position,
    land_at_exact_position = true,
  }
  if drop.on_launched then drop.on_launched(player) end
  return true, kind
end

-- The designator: drop on the middle of the dragged area.
function drop.on_player_selected_area(event)
  if event.item ~= drop.DESIGNATOR then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local a = event.area
  local position = {x = (a.left_top.x + a.right_bottom.x) / 2, y = (a.left_top.y + a.right_bottom.y) / 2}
  local ok, result = drop.request(player, event.surface, position)
  local text = ok and {"arc.drop-launched", item_name(result)} or result
  player.create_local_flying_text{text = text, position = position, surface = event.surface}
  if not ok then player.play_sound{path = "utility/cannot_build"} end
end

-- Put count of an ammo item into a bot's gun slots, a unit at a time into the emptiest slot that
-- takes it, so every launcher gets its share. Returns how many went in.
local function load_evenly(inventory, name, count)
  local stack_size = prototypes.item[name].stack_size
  local given = 0
  while given < count do
    local best, best_count
    for i = 1, #inventory do
      local slot = inventory[i]
      local n = slot.valid_for_read and (slot.name == name and slot.count or nil) or 0
      if n and n < stack_size and (n > 0 or slot.can_set_stack({name = name, count = 1})) then
        if not best_count or n < best_count then best, best_count = slot, n end
      end
    end
    if not best then break end
    if best_count == 0 then best.set_stack({name = name, count = 1}) else best.count = best_count + 1 end
    given = given + 1
  end
  return given
end

-- The nearest Salvo or Warden of the force within reach of position whose guns take something
-- from a crate.
local function crate_target(surface, position, force)
  local best, best_d
  for _, kind in ipairs(drop.CRATE_TAKERS) do
    local found = surface.find_entities_filtered
    {
      name = bots.ENTITIES[kind], force = force, position = position, radius = drop.CRATE_REACH,
    }
    for _, entity in pairs(found) do
      local inventory = entity.get_inventory(defines.inventory.spider_ammo)
      local takes = false
      for _, stack in ipairs(drop.CRATE) do
        if inventory and inventory.can_insert({name = stack.name, count = 1}) then takes = true end
      end
      local d = (entity.position.x - position.x) ^ 2 + (entity.position.y - position.y) ^ 2
      if takes and (not best_d or d < best_d) then best, best_d = entity, d end
    end
  end
  return best
end

-- A crate landed: fill the target's guns, spill the rest beside it (or where the crate landed).
local function resupply(surface, position, force, owner)
  local target = crate_target(surface, position, force)
  local inventory = target and target.get_inventory(defines.inventory.spider_ammo)
  local filled, spilled = {}, {}
  for _, stack in ipairs(drop.CRATE) do
    local given = inventory and load_evenly(inventory, stack.name, stack.count) or 0
    if given > 0 then filled[stack.name] = given end
    local rest = stack.count - given
    if rest > 0 then
      surface.spill_item_stack
      {
        position = target and target.position or position,
        stack = {name = stack.name, count = rest},
        enable_looted = true, force = force, allow_belts = false,
      }
      spilled[stack.name] = rest
    end
  end
  if owner and owner.valid then
    local text = target and {"arc.resupply-filled", {"entity-name." .. target.name}} or {"arc.resupply-no-target"}
    owner.create_local_flying_text{text = text, position = position, surface = surface}
  end
  return target, filled, spilled
end

-- A pod reached the ground: it becomes the bots it carried, or a crate's ammo.
function drop.on_cargo_pod_finished_descending(event)
  local pod = event.cargo_pod
  if not (pod and pod.valid and pod.unit_number) then return end
  local rec = storage.pods[pod.unit_number]
  if not rec then return end
  storage.pods[pod.unit_number] = nil
  local surface, position = pod.surface, pod.position
  local cargo = pod.get_inventory(defines.inventory.cargo_unit)
  if cargo then cargo.clear() end
  pod.destroy()

  local force = game.forces[rec.force]
  local owner = game.get_player(rec.player_index)
  local record =
  {
    kind = rec.kind, aim = rec.aim, landed = {x = position.x, y = position.y}, units = {},
    surface = surface.name, tick = event.tick, launched_tick = rec.tick,
  }
  table.insert(storage.drops, 1, record)
  storage.drops[21] = nil
  if rec.kind == "resupply" then
    local target, filled, spilled = resupply(surface, position, force, owner)
    record.target = target and target.unit_number
    record.filled, record.spilled = filled, spilled
    return
  end

  local landed = record.units
  local formation = FORMATION[rec.count] or FORMATION[1]
  for i = 1, rec.count do
    local offset = formation[i] or {0, 0}
    local spot = {x = position.x + offset[1], y = position.y + offset[2]}
    local entity, bot = bots.spawn(bots.ENTITIES[rec.kind], surface, spot, force, owner)
    if entity then
      patrol.start(bot)
      landed[#landed + 1] = entity.unit_number
    end
  end
end

-- A pod lost in flight frees its place under the cap.
function drop.on_object_destroyed(event)
  if event.useful_id then storage.pods[event.useful_id] = nil end
end

return drop
