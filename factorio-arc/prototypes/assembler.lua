-- Bot assembler: a 3x3 platform-only assembling machine for the light bots (the Skimmer wing and the
-- resupply crate); the 4x4 bot foundry (foundry.lua) builds those and the heavy ones.
-- Art from art/assembler (factorio-art kit, the foundry's little sister): a bay sunk into the deck,
-- where a stripped-down Skimmer turns on a turntable while one robot on a ledge welds it, framed by low
-- ivory castings, a cowled drum and a fan.
-- Layers, all on the machine's 64-frame clock, so they stop together when it stops:
--   base + anim (the robot, the fan) + shadow: the machine's animation;
--   spin (the turntable and its drone): a working visualisation drawn always;
--   glow (lamps) and lasers (art/workcell.py: the robot's torch, weld glow and sparks): working
--   visualisations that fade out when it stops; the torch flickers and lights the bay.
-- Sound: the assembling machine 3's, and the Electromagnetic plant's arm and weld sounds, softer, on
-- the frames where the robot moves and welds (the timeline workcell.py wrote).

local util = require("util")

local art = "__factorio-arc__/graphics/entity/arc-bot-assembler/"
local LOOP, SPEED = 64, 0.25          -- two welds and a quarter turn of the drone a loop: 4.3 s at speed 1
local TIMELINE = require("__factorio-arc__/graphics/entity/arc-bot-assembler/arc-bot-assembler-timeline")

local function layer(file, extra)
  extra.priority = "high"
  extra.scale = 0.5
  extra.animation_speed = SPEED
  return util.sprite_load(art .. file, extra)
end

local assembler = util.table.deepcopy(data.raw["assembling-machine"]["assembling-machine-3"])
local am3_sound = assembler.working_sound and assembler.working_sound.sound
assembler.name = "arc-bot-assembler"
assembler.icon = nil
assembler.icons = {{icon = art .. "arc-bot-assembler-icon.png", icon_size = 64}}
assembler.minable = {mining_time = 0.4, result = "arc-bot-assembler"}
assembler.corpse = "assembling-machine-3-remnants"
assembler.max_health = 500
assembler.collision_box = {{-1.3, -1.3}, {1.3, 1.3}}
assembler.selection_box = {{-1.5, -1.5}, {1.5, 1.5}}
assembler.crafting_categories = {"arc-bot-assembly"}
assembler.crafting_speed = 1
assembler.energy_usage = "600kW"
assembler.surface_conditions = ARC.platform_only
assembler.fluid_boxes = nil
assembler.fluid_boxes_off_when_no_fluid_recipe = nil
assembler.next_upgrade = nil
assembler.fast_replaceable_group = nil
-- the vanilla connector sprites are drawn for the assembling machine's own body: no circuit wires yet
assembler.circuit_connector = nil
assembler.circuit_wire_max_distance = nil
assembler.drawing_box_vertical_extension = 0.6  -- the castings at the back stand above the box
assembler.graphics_set =
{
  -- the broken deck plates round the shaft, on the floor layer: belts and neighbours lie over them
  integration_patch = layer("arc-bot-assembler-patch", {}),
  integration_patch_render_layer = "floor",
  animation =
  {
    layers =
    {
      layer("arc-bot-assembler-base", {repeat_count = LOOP}),
      layer("arc-bot-assembler-anim", {frame_count = LOOP}),
      layer("arc-bot-assembler-shadow", {repeat_count = LOOP, draw_as_shadow = true}),
    },
  },
  working_visualisations =
  {
    {
      -- the turntable and its drone: always drawn, turning only while the assembler works
      always_draw = true,
      animation = layer("arc-bot-assembler-spin", {frame_count = LOOP}),
    },
    {
      -- the status lamp and the bay lamp
      fadeout = true,
      animation = layer("arc-bot-assembler-glow", {repeat_count = LOOP, draw_as_glow = true, blend_mode = "additive"}),
    },
    {
      -- the robot's torch on the drone, the weld glow and its sparks, in step with the robot
      fadeout = true,
      effect = "flicker",
      animation = layer("arc-bot-assembler-lasers", {frame_count = LOOP, draw_as_glow = true, blend_mode = "additive"}),
      light = {{intensity = 0.25, size = 2.5, shift = {-0.1, -0.1}, color = {0.55, 0.8, 1}}},
    },
  },
}
assembler.graphics_set_flipped = nil
assembler.working_sound = ARC.workcell_sound(am3_sound, TIMELINE, 0.7)

data:extend(
{
  assembler,
  {
    type = "item",
    name = "arc-bot-assembler",
    icons = assembler.icons,
    subgroup = "arc-bots",
    order = "a[assembler]",
    place_result = "arc-bot-assembler",
    stack_size = 10,
    weight = 100 * kg,
  },
  {
    type = "recipe",
    name = "arc-bot-assembler",
    enabled = false,
    energy_required = 10,
    ingredients =
    {
      {type = "item", name = "assembling-machine-3", amount = 1},
      {type = "item", name = "low-density-structure", amount = 10},
      {type = "item", name = "processing-unit", amount = 5},
      {type = "item", name = "steel-plate", amount = 20},
    },
    results = {{type = "item", name = "arc-bot-assembler", amount = 1}},
  },
})
