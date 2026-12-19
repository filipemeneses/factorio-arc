-- Orbital drop (milestone 2): the drop bay, the command uplink, the drop designator and its
-- shortcut. Placeholder art drawn from vanilla prototypes at load time.

local util = require("util")

local bay_tint = {r = 0.75, g = 0.8, b = 0.9}
local uplink_tint = {r = 0.7, g = 0.85, b = 1}

-- Drop bay: a 3x3 platform-only store for bot items. Pods launch from the platform hub (cargo
-- pods need a vanilla hatch); the bay is where the script takes the bot item from.
local bay = util.table.deepcopy(data.raw["container"]["steel-chest"])
bay.name = "arc-drop-bay"
bay.icon = nil
bay.icons = {{icon = "__base__/graphics/icons/steel-chest.png", tint = bay_tint}}
bay.minable = {mining_time = 0.5, result = "arc-drop-bay"}
bay.max_health = 600
bay.collision_box = {{-1.35, -1.35}, {1.35, 1.35}}
bay.selection_box = {{-1.5, -1.5}, {1.5, 1.5}}
bay.inventory_size = 20
bay.surface_conditions = ARC.platform_only
bay.fast_replaceable_group = nil
bay.next_upgrade = nil
bay.circuit_connector = nil
bay.circuit_wire_max_distance = nil
ARC.rescale_sprites(bay.picture, 3)
for _, layer in pairs(bay.picture.layers or {bay.picture}) do
  if not layer.draw_as_shadow then layer.tint = bay_tint end
end

-- Command uplink: a 2x2 platform-only building that draws 300 kW. Each powered uplink allows
-- 3 Skimmers, 1 Salvo and 1 Warden in play for its force.
local uplink =
{
  type = "electric-energy-interface",
  name = "arc-command-uplink",
  icons = {{icon = "__base__/graphics/icons/accumulator.png", tint = uplink_tint}},
  flags = {"placeable-neutral", "player-creation"},
  minable = {mining_time = 0.5, result = "arc-command-uplink"},
  max_health = 300,
  corpse = "accumulator-remnants",
  dying_explosion = "accumulator-explosion",
  collision_box = {{-0.9, -0.9}, {0.9, 0.9}},
  selection_box = {{-1, -1}, {1, 1}},
  surface_conditions = ARC.platform_only,
  gui_mode = "none",
  energy_source =
  {
    type = "electric",
    usage_priority = "secondary-input",
    buffer_capacity = "300kJ",
    input_flow_limit = "600kW",
  },
  energy_usage = "300kW",
  picture = accumulator_picture(uplink_tint),
}

-- Drop designator: drag it over a charted spot in the remote view of the planet below.
local designator_select =
{
  border_color = {r = 1, g = 0.55, b = 0.1},
  cursor_box_type = "not-allowed",
  mode = {"nothing"},
}

data:extend(
{
  bay,
  uplink,
  {
    type = "selection-tool",
    name = "arc-drop-designator",
    icons = {{icon = "__base__/graphics/icons/artillery-targeting-remote.png", tint = {r = 1, g = 0.75, b = 0.45}}},
    flags = {"only-in-cursor", "not-stackable", "spawnable"},
    auto_recycle = false,
    subgroup = "spawnables",
    order = "z[arc]-a[drop-designator]",
    stack_size = 1,
    select = designator_select,
    alt_select = util.table.deepcopy(designator_select),
  },
  {
    type = "shortcut",
    name = "arc-give-drop-designator",
    order = "z[arc]-a[drop-designator]",
    action = "spawn-item",
    item_to_spawn = "arc-drop-designator",
    technology_to_unlock = "arc-orbital-bot-foundry",
    unavailable_until_unlocked = true,
    icons = {{icon = "__base__/graphics/icons/shortcut-toolbar/mip/artillery-targeting-remote-x56.png", icon_size = 56}},
    small_icons = {{icon = "__base__/graphics/icons/shortcut-toolbar/mip/artillery-targeting-remote-x24.png", icon_size = 24}},
  },
  {
    type = "item",
    name = "arc-drop-bay",
    icons = bay.icons,
    subgroup = "arc-bots",
    order = "b[drop-bay]",
    place_result = "arc-drop-bay",
    stack_size = 10,
    weight = 100 * kg,
  },
  {
    type = "item",
    name = "arc-command-uplink",
    icons = uplink.icons,
    subgroup = "arc-bots",
    order = "c[uplink]",
    place_result = "arc-command-uplink",
    stack_size = 10,
    weight = 50 * kg,
  },
  {
    type = "recipe",
    name = "arc-drop-bay",
    enabled = false,
    energy_required = 10,
    ingredients =
    {
      {type = "item", name = "steel-plate", amount = 50},
      {type = "item", name = "low-density-structure", amount = 10},
      {type = "item", name = "processing-unit", amount = 5},
    },
    results = {{type = "item", name = "arc-drop-bay", amount = 1}},
  },
  {
    type = "recipe",
    name = "arc-command-uplink",
    enabled = false,
    energy_required = 15,
    ingredients =
    {
      {type = "item", name = "radar", amount = 2},
      {type = "item", name = "low-density-structure", amount = 10},
      {type = "item", name = "processing-unit", amount = 10},
    },
    results = {{type = "item", name = "arc-command-uplink", amount = 1}},
  },
})
