-- Bot registry: every live bot with its kind and patrol anchor.
-- storage.bots[unit_number] = {entity = LuaEntity, kind = string, anchor = MapPosition}

local flight = require("scripts.flight")

local bots = {}

bots.KINDS =
{
  ["arc-skimmer"] = "skimmer",
  ["arc-salvo"] = "salvo",
  ["arc-warden"] = "warden",
}

-- per kind: the bot entity, the item that carries it, how many bots one item lands, and how many
-- each powered uplink allows
bots.ENTITIES = {skimmer = "arc-skimmer", salvo = "arc-salvo", warden = "arc-warden"}
bots.ITEMS = {skimmer = "arc-skimmer-wing", salvo = "arc-salvo", warden = "arc-warden"}
bots.PER_ITEM = {skimmer = 3, salvo = 1, warden = 1}
bots.CAPS = {skimmer = 3, salvo = 1, warden = 1}
bots.ORDER = {"skimmer", "salvo", "warden"}   -- bot kinds in listing order (drop.ORDER adds crates)

-- How many bots of a kind the force has in play.
function bots.count(force, kind)
  local n = 0
  for _, bot in pairs(storage.bots) do
    if bot.kind == kind and bot.entity.valid and bot.entity.force == force then n = n + 1 end
  end
  return n
end

-- ammo a freshly spawned bot carries in each gun's slot. Skimmers are topped up forever (ammo.lua);
-- the others are refilled by resupply crates (drop.lua). A Salvo's 40 rockets clear a medium or big
-- nest at evolution 0.5; a large nest needs a crate or two (first balance pass, tests/balance).
bots.STARTING_AMMO =
{
  skimmer = {name = "arc-skimmer-rounds", count = 100},
  salvo = {name = "rocket", count = 10},
  warden = {name = "piercing-rounds-magazine", count = 100},
}

-- Fill every gun slot of a bot that holds less than its starting ammo.
function bots.fill_ammo(entity, kind)
  local ammo = bots.STARTING_AMMO[kind]
  local inventory = ammo and entity.get_inventory(defines.inventory.spider_ammo)
  if not inventory then return end
  for i = 1, #inventory do
    local stack = inventory[i]
    if not (stack.valid_for_read and stack.name == ammo.name and stack.count >= ammo.count) then
      stack.set_stack(ammo)
    end
  end
end

function bots.init()
  storage.bots = storage.bots or {}
end

function bots.get(entity)
  return entity and entity.valid and entity.unit_number and storage.bots[entity.unit_number]
end

-- Make a new bot entity ready: owner colour, targeting with no driver, registry entry.
function bots.register(entity, owner)
  local kind = bots.KINDS[entity.name]
  if not kind then return nil end
  if owner and owner.valid then entity.color = owner.color end
  entity.vehicle_automatic_targeting_parameters =
  {
    auto_target_without_gunner = true,
    auto_target_with_gunner = true,
  }
  local bot = {entity = entity, kind = kind, anchor = entity.position}
  storage.bots[entity.unit_number] = bot
  script.register_on_object_destroyed(entity)
  flight.attach(entity)                 -- a Salvo's body, in its colour
  return bot
end

-- Create a bot of the given prototype near position. Returns the entity, or nil and a reason.
function bots.spawn(name, surface, position, force, owner)
  local kind = bots.KINDS[name]
  if not kind then return nil, "unknown-bot" end
  local spot = surface.find_non_colliding_position(name, position, 24, 0.5)
  if not spot then return nil, "no-room" end
  local entity = surface.create_entity
  {
    name = name,
    position = spot,
    force = force,
    create_build_effect_smoke = true,
    raise_built = true,
  }
  if not entity then return nil, "no-room" end
  bots.fill_ammo(entity, kind)
  return entity, bots.register(entity, owner)
end

function bots.on_object_destroyed(event)
  if event.type == defines.target_type.entity and event.useful_id then
    storage.bots[event.useful_id] = nil
  end
end

return bots
