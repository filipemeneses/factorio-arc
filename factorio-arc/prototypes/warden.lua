-- Warden: the heavy four-legged walker that holds ground (Bastion role in the design doc).
-- Built from the vanilla spidertron constructor, then cut to four short, thick, splayed legs that
-- step in diagonal pairs.
-- Art: the torso from art/warden (factorio-art kit: 64 directions, a faceted shell with a disc on
-- top, whose side lobes take the player colour, and a glowing sensor) and the legs from
-- art/warden/make_legs.py (bronze armour, black ball knees, no player colour).
--
-- Sizes come from the art brief, in W, the shell's width: 2.4 tiles. The torso art draws heights at
-- 0.707 of their size (the game's 45 degree camera), so heights below are in those drawn tiles.

local util = require("util")

local NAME = "arc-warden"
local SCALE = 1.2          -- torso and collision size relative to a spidertron: the shell is 2.4 tiles wide
local SPEED = 0.6          -- leg speed relative to a spidertron
local HEIGHT = 0.51        -- the belly's bottom, the art's z = 0: 0.3 W (0.72 m) above the ground

-- create_spidertron is a global from base's entities.lua: it adds the vehicle and eight legs.
-- leg_scale 0.5 halves the step distances it derives from the leg size: the legs are short.
create_spidertron
{
  name = NAME,
  scale = SCALE,
  leg_scale = 0.5,
  leg_thickness = 1,
  leg_movement_speed = SPEED,
}

local warden = data.raw["spider-vehicle"][NAME]
warden.height = HEIGHT
warden.alert_icon_shift = {0, -HEIGHT - 0.8}
local art = "__factorio-arc__/graphics/entity/arc-warden/"
local function layer(file, extra)
  extra.priority = "high"
  extra.scale = 0.5
  return util.sprite_load(art .. file, extra)
end
warden.graphics_set =
{
  animation =
  {
    layers =
    {
      -- the tint mask goes over the main layer, as the kit packs them: the main layer is opaque
      -- under the lobes, so a mask drawn first would be hidden
      layer("arc-warden-main", {direction_count = 64}),
      layer("arc-warden-mask", {direction_count = 64, apply_runtime_tint = true}),
      layer("arc-warden-glow", {direction_count = 64, draw_as_glow = true, blend_mode = "additive"}),
    },
  },
  shadow_animation = layer("arc-warden-shadow", {direction_count = 64, draw_as_shadow = true}),
  render_layer = warden.graphics_set.render_layer,
  base_render_layer = warden.graphics_set.base_render_layer,
}
warden.icon = nil
warden.icons = {{icon = art .. "arc-warden-icon.png", icon_size = 64}}
warden.max_health = 4000
warden.resistances =
{
  {type = "physical", decrease = 10, percent = 70},
  {type = "explosion", decrease = 10, percent = 50},
  {type = "impact", decrease = 50, percent = 80},   -- as the spidertron: stepping on things is free
  {type = "fire", percent = 20},
  {type = "acid", percent = 20},
}
warden.guns = {"arc-warden-gatling"}
warden.automatic_weapon_cycling = true
warden.inventory_size = 10
warden.trash_inventory_size = nil
warden.equipment_grid = nil
warden.allow_passengers = false          -- remote-only
warden.minable = nil                     -- drops are one-way: no picking it back up
warden.flags = {"placeable-neutral", "player-creation", "placeable-off-grid", "not-blueprintable",
                "not-deconstructable", "not-upgradable", "get-by-unit-number"}
warden.chunk_exploration_radius = 3
warden.factoriopedia_simulation = nil

-- four legs from the belly's corners, splayed like a crab's: the front pair angled forward, the
-- back pair back. They step in diagonal pairs. Hips sit 0.3 W out (the art's hip housings, drawn at
-- the torso's height); feet rest 0.775 W out to the side and 0.65 W fore and aft, 1.55 W apart.
local layout =
{
  {mount = { 0.72, -0.48}, ground = { 1.86, -1.56}, group = 1},  -- right front
  {mount = { 0.72,  0.36}, ground = { 1.86,  1.56}, group = 2},  -- right back
  {mount = {-0.72, -0.48}, ground = {-1.86, -1.56}, group = 2},  -- left front
  {mount = {-0.72,  0.36}, ground = {-1.86,  1.56}, group = 1},  -- left back
}
local legs = {}
for i, l in ipairs(layout) do
  legs[i] =
  {
    leg = NAME .. "-leg-" .. i,
    mount_position = l.mount,
    ground_position = l.ground,
    walking_group = l.group,
    leg_hit_the_ground_trigger = get_leg_hit_the_ground_trigger(),
  }
end
warden.spider_engine.legs = legs
for i = 5, 8 do
  data.raw["spider-leg"][NAME .. "-leg-" .. i] = nil
end
-- the knee is the leg's highest point, about level with the shell's bottom edge: 0.46 W (1.1 m) up,
-- 72% of the way out, so the thigh runs out nearly level and the shin drops steeply to the toe
for i = 1, 4 do
  local leg = data.raw["spider-leg"][NAME .. "-leg-" .. i]
  leg.localised_name = {"entity-name.arc-warden-leg"}
  leg.knee_height = 0.78
  leg.knee_distance_factor = 0.72
end

-- Leg art from art/warden/make_legs.py. Each sheet has the lit frames in a row and their shadows in
-- the row below. The pieces are drawn at scale 0.5 at their final size; make_legs.py prints each
-- one's size, frames, joint and reach. The ends are short, as the legs are: the engine squashes them
-- only when a segment, as drawn, is shorter than its two ends' lengths together.
local LEGS = "__factorio-arc__/graphics/entity/arc-warden/legs/arc-warden-leg-"
-- The thigh and shin pieces come in LEG_DIRECTIONS frames, as Space Age's stomper legs do: renders
-- of the 3D leg pointing each way. The engine picks the frame for the leg's heading on the ground
-- (hip to toe, clockwise from north; frame k at k / LEG_DIRECTIONS of a turn, found by testing) and
-- turns each piece along its segment on screen. apply_projection is off because the frames go by
-- that heading as the game measures it. The knee is a ball, so it needs only one frame.
local LEG_DIRECTIONS = 32
local function leg_sprite(file, w, h, shift, row, dirs, extra)
  local s =
  {
    filename = LEGS .. file .. ".png",
    width = w,
    height = h,
    y = h * (row - 1),
    direction_count = dirs,
    line_length = dirs,
    apply_projection = false,
    scale = 0.5,
    shift = util.by_pixel(0, shift),
  }
  for k, v in pairs(extra or {}) do s[k] = v end
  return s
end
-- file, width, height, shift (screen px from the joint to the sprite's centre)
local PIECES =
{
  upper = {top_end = {"upper-top", 56, 36, 2}, middle = {"upper-middle", 56, 64, 0},
           bottom_end = {"upper-bottom", 60, 36, -3}},
  lower = {top_end = {"lower-top", 60, 40, 3}, middle = {"lower-middle", 60, 64, 0},
           bottom_end = {"lower-bottom", 60, 32, -6.5}},
}
-- where the stretched middle starts and ends, and each end's length (tiles), from the reaches
local LENGTHS =
{
  upper = {middle_offset_from_top = 0.2, middle_offset_from_bottom = 0.2, top_end_length = 0.34, bottom_end_length = 0.37},
  lower = {middle_offset_from_top = 0.2, middle_offset_from_bottom = 0.33, top_end_length = 0.4, bottom_end_length = 0.45},
}
local function leg_part(which, shadow)
  local part = util.table.deepcopy(LENGTHS[which])
  for key, p in pairs(PIECES[which]) do
    if shadow then
      part[key] = leg_sprite(p[1], p[2], p[3], p[4], 2, LEG_DIRECTIONS, {draw_as_shadow = true})
    else
      part[key] = leg_sprite(p[1], p[2], p[3], p[4], 1, LEG_DIRECTIONS)
    end
  end
  return part
end
for i = 1, 4 do
  data.raw["spider-leg"][NAME .. "-leg-" .. i].graphics_set =
  {
    upper_part = leg_part("upper"),
    lower_part = leg_part("lower"),
    upper_part_shadow = leg_part("upper", true),
    lower_part_shadow = leg_part("lower", true),
    joint = leg_sprite("joint", 56, 52, 0, 1, 1),
    joint_shadow = leg_sprite("joint", 56, 52, 0, 2, 1, {draw_as_shadow = true}),
    joint_turn_offset = 0,
  }
end

-- gatling gun: the tank machine gun, faster and longer-reaching. The art shows no gun: it fires from
-- the emitter low on the face.
local gun = util.table.deepcopy(data.raw["gun"]["tank-machine-gun"])
gun.name = "arc-warden-gatling"
gun.localised_name = nil
gun.order = "z[arc]-a[warden-gatling]"
gun.attack_parameters.cooldown = 3
gun.attack_parameters.range = 24
ARC.muzzle(gun, warden.height, 1.41, 0.64)  -- the emitter's tip: 1.41 tiles ahead, 0.64 up in the art

data:extend(
{
  gun,
  {
    type = "item",
    name = NAME,
    icons = warden.icons,
    subgroup = "arc-bots",
    order = "d[warden]",
    stack_size = 1,
    weight = 1 * tons,
    -- no place_result: a Warden reaches the ground only by orbital drop (milestone 2) or the
    -- debug command
  },
  {
    type = "recipe",
    name = NAME,
    categories = {"arc-heavy-bot-assembly"},
    enabled = false,
    energy_required = 90,
    ingredients =
    {
      {type = "item", name = "tungsten-plate", amount = 50},
      {type = "item", name = "low-density-structure", amount = 20},
      {type = "item", name = "electric-engine-unit", amount = 30},
      {type = "item", name = "processing-unit", amount = 20},
    },
    results = {{type = "item", name = NAME, amount = 1}},
  },
})
