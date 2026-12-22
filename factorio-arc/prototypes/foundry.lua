-- Bot foundry: a 4x4 platform-only assembling machine that crafts bot items.
-- Art from art/foundry (factorio-art kit), in the manner of Space Age's platform buildings and sunk
-- into the deck: a shaft goes down through the platform's floor, where a half-built walker turns on a
-- cradle while two robots on ledges weld it and a laser ram on the gantry fires down on it. Low ivory
-- castings frame the shaft, with a parts belt from the hopper at the back and two fans at the front.
-- Layers, all on the machine's 64-frame clock, so they stop together when it stops:
--   base + anim (the robots, fans, gears, belt, ram) + shadow: the machine's animation;
--   spin (the cradle): a working visualisation drawn always;
--   glow (lamps) and lasers (art/workcell.py: the robots' torches and the ram's beam, weld glow and
--   sparks): working visualisations that fade out when it stops; the lasers flicker and light the pit.
-- Sound: the Electromagnetic plant's hum, and its arm and weld sounds on the frames where the robots
-- move and weld and the ram fires (the timeline workcell.py wrote). The rest is assembling machine 3.

local util = require("util")

local art = "__factorio-arc__/graphics/entity/arc-bot-foundry/"
local LOOP, SPEED = 64, 0.25          -- a quarter turn of the cradle a loop: 4.3 s at crafting speed 1
local TIMELINE = require("__factorio-arc__/graphics/entity/arc-bot-foundry/arc-bot-foundry-timeline")

local function layer(file, extra)
  extra.priority = "high"
  extra.scale = 0.5
  extra.animation_speed = SPEED
  return util.sprite_load(art .. file, extra)
end

local foundry = util.table.deepcopy(data.raw["assembling-machine"]["assembling-machine-3"])
foundry.name = "arc-bot-foundry"
foundry.icon = nil
foundry.icons = {{icon = art .. "arc-bot-foundry-icon.png", icon_size = 64}}
foundry.minable = {mining_time = 0.5, result = "arc-bot-foundry"}
foundry.corpse = "electromagnetic-plant-remnants"      -- the vanilla 4x4 crafter's wreck
foundry.max_health = 1000
foundry.collision_box = {{-1.8, -1.8}, {1.8, 1.8}}
foundry.selection_box = {{-2, -2}, {2, 2}}
foundry.crafting_categories = {"arc-heavy-bot-assembly", "arc-bot-assembly"}   -- every bot
foundry.crafting_speed = 1
foundry.energy_usage = "1.5MW"
foundry.surface_conditions = ARC.platform_only
foundry.fluid_boxes = nil
foundry.fluid_boxes_off_when_no_fluid_recipe = nil
foundry.next_upgrade = nil
foundry.fast_replaceable_group = nil
-- the vanilla connector sprites sit on a 3x3 body: no circuit wires yet
foundry.circuit_connector = nil
foundry.circuit_wire_max_distance = nil
foundry.drawing_box_vertical_extension = 0.8   -- the hopper stands above the box
foundry.graphics_set =
{
  -- the broken deck plates round the shaft, on the floor layer: belts and neighbours lie over them
  integration_patch = layer("arc-bot-foundry-patch", {}),
  integration_patch_render_layer = "floor",
  animation =
  {
    layers =
    {
      layer("arc-bot-foundry-base", {repeat_count = LOOP}),
      layer("arc-bot-foundry-anim", {frame_count = LOOP}),
      layer("arc-bot-foundry-shadow", {repeat_count = LOOP, draw_as_shadow = true}),
    },
  },
  working_visualisations =
  {
    {
      -- the cradle with its walker: always drawn, turning only while the foundry works
      always_draw = true,
      animation = layer("arc-bot-foundry-spin", {frame_count = LOOP}),
    },
    {
      -- the status lamp and the lamps in the shaft
      fadeout = true,
      animation = layer("arc-bot-foundry-glow", {repeat_count = LOOP, draw_as_glow = true, blend_mode = "additive"}),
    },
    {
      -- the welding lasers: the robots' torches and the ram's beam on the walker, the weld glow and its
      -- sparks. No constant_speed: the frames follow the machine's, so a torch fires as its robot welds
      fadeout = true,
      effect = "flicker",
      animation = layer("arc-bot-foundry-lasers", {frame_count = LOOP, draw_as_glow = true, blend_mode = "additive"}),
      light =
      {
        {intensity = 0.3, size = 3.5, shift = {-0.35, 0}, color = {0.55, 0.8, 1}},
        {intensity = 0.3, size = 3.5, shift = {0.35, 0}, color = {0.55, 0.8, 1}},
        {intensity = 0.25, size = 3, shift = {0, -0.2}, color = {0.55, 0.8, 1}},
      },
    },
  },
}
foundry.graphics_set_flipped = nil
foundry.working_sound = ARC.workcell_sound(
  {filename = "__space-age__/sound/entity/electromagnetic-plant/electromagnetic-plant-loop.ogg", volume = 0.5, audible_distance_modifier = 0.6},
  TIMELINE, 1)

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
