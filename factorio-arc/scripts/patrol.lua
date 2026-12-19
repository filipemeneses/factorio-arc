-- Cheap patrol AI. Each bot keeps an anchor: where it landed, then wherever the remote last sent
-- it. When the bot runs out of orders it queues a loop of waypoints around the anchor and lets
-- the engine walk it (autopilot_patrol_size), so no script runs per tick.
--
-- Escort: a bot told to follow another (the remote on a friendly bot or vehicle, or
-- patrol.escort) follows it with the engine's follow_target. When the escorted entity is
-- destroyed, its escort patrols where it stands.
-- storage.escorts[escorted unit_number] = {[bot unit_number] = true}

local bots = require("scripts.bots")

local patrol = {}

patrol.RADIUS = 12   -- tiles around the anchor
patrol.POINTS = 4    -- waypoints in the loop

local TAU = 2 * math.pi

-- Queue a fresh patrol loop around the bot's anchor.
function patrol.start(bot)
  local entity = bot.entity
  if not (entity and entity.valid) then return end
  if entity.follow_target then return end          -- escorting: leave it alone
  local a = bot.anchor
  local phase = math.random() * TAU
  entity.autopilot_patrol_size = 0
  entity.autopilot_destination = nil               -- clears the queue
  for i = 0, patrol.POINTS - 1 do
    local angle = phase + i * TAU / patrol.POINTS
    local r = patrol.RADIUS * (0.5 + 0.5 * math.random())
    entity.add_autopilot_destination({x = a.x + r * math.cos(angle), y = a.y + r * math.sin(angle)})
  end
  entity.autopilot_patrol_size = patrol.POINTS
end

-- A bot finished its orders: patrol around wherever it was last sent.
function patrol.on_spider_command_completed(event)
  local bot = bots.get(event.vehicle)
  if not bot then return end
  if #event.vehicle.autopilot_destinations > 0 then return end   -- still has orders
  patrol.start(bot)
end

-- Remember that bot escorts target, so it can go back to patrolling when the target is gone.
function patrol.track_escort(bot, target)
  if not (target and target.valid and target.unit_number) then return end
  storage.escorts = storage.escorts or {}
  local escort = storage.escorts[target.unit_number]
  if not escort then
    escort = {}
    storage.escorts[target.unit_number] = escort
    script.register_on_object_destroyed(target)
  end
  escort[bot.entity.unit_number] = true
  bot.escorting = target.unit_number
end

-- Send a bot to position, as a remote order would: the spot becomes its anchor.
function patrol.send(bot, position)
  local entity = bot.entity
  bot.anchor = {x = position.x, y = position.y}
  bot.escorting = nil
  entity.follow_target = nil
  entity.autopilot_patrol_size = 0
  entity.autopilot_destination = nil
  entity.add_autopilot_destination(position)
end

-- Send a bot to follow target.
function patrol.escort(bot, target)
  local entity = bot.entity
  entity.autopilot_patrol_size = 0
  entity.autopilot_destination = nil
  entity.follow_target = target
  patrol.track_escort(bot, target)
end

-- The player sent bots somewhere with the remote: that spot becomes their new anchor. A remote
-- order on a friendly entity makes the bots follow it.
function patrol.on_player_used_spidertron_remote(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  for _, entity in pairs(player.spidertron_remote_selection or {}) do
    local bot = bots.get(entity)
    if bot then
      bot.anchor = event.position
      bot.commanded_tick = event.tick
      bot.commanded_by = player.index
      bot.escorting = nil
      if entity.follow_target then patrol.track_escort(bot, entity.follow_target) end
    end
  end
end

-- An escorted entity is gone: each bot still escorting it patrols where it stands.
function patrol.on_object_destroyed(event)
  local escort = storage.escorts and event.useful_id and storage.escorts[event.useful_id]
  if not escort then return end
  storage.escorts[event.useful_id] = nil
  for unit in pairs(escort) do
    local bot = storage.bots[unit]
    if bot and bot.entity.valid and bot.escorting == event.useful_id then
      bot.escorting = nil
      bot.entity.follow_target = nil
      bot.anchor = bot.entity.position
      patrol.start(bot)
    end
  end
end

return patrol
