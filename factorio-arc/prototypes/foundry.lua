-- Bot foundry: a 4x4 platform-only assembling machine that crafts bot items.
-- Placeholder art: the vanilla assembling machine 3, drawn at 4/3 size and tinted.

local util = require("util")

local tint = {r = 0.72, g = 0.78, b = 0.92}

local foundry = util.table.deepcopy(data.raw["assembling-machine"]["assembling-machine-3"])
foundry.name = "arc-bot-foundry"
foundry.icon = nil
foundry.icons = {{icon = "__base__/graphics/icons/assembling-machine-3.png", tint = tint}}
foundry.minable = {mining_time = 0.5, result = "arc-bot-foundry"}
foundry.max_health = 1000
foundry.collision_box = {{-1.8, -1.8}, {1.8, 1.8}}
foundry.selection_box = {{-2, -2}, {2, 2}}
foundry.crafting_categories = {"arc-bot-assembly"}
foundry.crafting_speed = 1
foundry.energy_usage = "1.5MW"
foundry.surface_conditions = ARC.platform_only
foundry.fluid_boxes = nil
foundry.fluid_boxes_off_when_no_fluid_recipe = nil
foundry.next_upgrade = nil
foundry.fast_replaceable_group = nil
-- the vanilla connector sprites sit on a 3x3 body; no circuit wires until the art is real
foundry.circuit_connector = nil
foundry.circuit_wire_max_distance = nil
ARC.rescale_sprites(foundry.graphics_set, 4 / 3)
if foundry.graphics_set and foundry.graphics_set.animation then
  for _, layer in pairs(foundry.graphics_set.animation.layers or {foundry.graphics_set.animation}) do
    if not layer.draw_as_shadow then layer.tint = tint end
  end
end

data:extend(
{
  foundry,
  {
    type = "item",
    name = "arc-bot-foundry",
    icons = foundry.icons,
    subgroup = "arc-bots",
    order = "a[foundry]",
    place_result = "arc-bot-foundry",
    stack_size = 10,
    weight = 200 * kg,
  },
  {
    type = "recipe",
    name = "arc-bot-foundry",
    enabled = false,
    energy_required = 20,
    ingredients =
    {
      {type = "item", name = "assembling-machine-3", amount = 2},
      {type = "item", name = "low-density-structure", amount = 20},
      {type = "item", name = "processing-unit", amount = 10},
      {type = "item", name = "steel-plate", amount = 50},
    },
    results = {{type = "item", name = "arc-bot-foundry", amount = 1}},
  },
})
