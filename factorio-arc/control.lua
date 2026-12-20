-- Orbital Bot Foundry, control stage. No on_tick handler: everything runs on events, plus timers:
-- every 10 s Skimmer ammo is topped up, every 5 ticks a sixth of the rogue bots step, every 3 ticks
-- Salvos near a player puff jet vapor, every 2 ticks Salvos lean their script-drawn bodies and ease
-- their throttle (momentum), and every minute rogue arrivals are scheduled.

local bots = require("scripts.bots")
local patrol = require("scripts.patrol")
local ammo = require("scripts.ammo")
local uplink = require("scripts.uplink")
local drop = require("scripts.drop")
local picker = require("scripts.picker")
local rogue = require("scripts.rogue")
local debug = require("scripts.debug")
local vapor = require("scripts.vapor")
local flight = require("scripts.flight")

local function init()
  bots.init()
  uplink.init()
  drop.init()
  picker.init()
  rogue.init()
  flight.init()
end

script.on_init(function()
  init()
  uplink.rescan()
end)

script.on_configuration_changed(function()
  init()
  uplink.rescan()
end)

-- unit numbers are unique, so one handler clears whichever registry held the entity
script.on_event(defines.events.on_object_destroyed, function(event)
  bots.on_object_destroyed(event)
  patrol.on_object_destroyed(event)
  uplink.on_object_destroyed(event)
  drop.on_object_destroyed(event)
  rogue.on_object_destroyed(event)
end)

for _, name in pairs({"on_built_entity", "on_robot_built_entity", "on_space_platform_built_entity",
                      "script_raised_built", "script_raised_revive"}) do
  script.on_event(defines.events[name], uplink.on_built, uplink.BUILT_FILTER)
end

drop.on_launched = picker.refresh
script.on_event(defines.events.on_player_selected_area, drop.on_player_selected_area)
script.on_event(defines.events.on_player_alt_selected_area, drop.on_player_selected_area)
script.on_event(defines.events.on_cargo_pod_finished_descending, drop.on_cargo_pod_finished_descending)
script.on_event(defines.events.on_player_cursor_stack_changed, picker.on_player_cursor_stack_changed)
script.on_event(defines.events.on_gui_click, picker.on_gui_click)

script.on_event(defines.events.on_spider_command_completed, function(event)
  patrol.on_spider_command_completed(event)
  rogue.on_spider_command_completed(event)
end)
script.on_nth_tick(ammo.INTERVAL, ammo.refill)
script.on_nth_tick(rogue.STEP, rogue.on_nth_tick)
script.on_nth_tick(rogue.SCHEDULE, rogue.schedule)
script.on_nth_tick(vapor.INTERVAL, vapor.on_nth_tick)
script.on_nth_tick(flight.INTERVAL, flight.on_nth_tick)
script.on_event(defines.events.on_runtime_mod_setting_changed, rogue.on_runtime_mod_setting_changed)
-- a rogue Salvo backs off when hit
script.on_event(defines.events.on_entity_damaged, rogue.on_entity_damaged, {{filter = "name", name = "arc-salvo"}})

script.on_event(defines.events.on_player_used_spidertron_remote, function(event)
  patrol.on_player_used_spidertron_remote(event)
  debug.on_player_used_spidertron_remote(event)
end)

script.on_event(defines.events.on_entity_died, debug.on_entity_died,
  {{filter = "type", type = "unit"}, {filter = "type", type = "unit-spawner"}, {filter = "type", type = "turret"},
   {filter = "type", type = "segmented-unit"}, {filter = "type", type = "spider-unit"}})

debug.register_commands()
debug.register_interface()
