-- Warden: the heavy six-legged walker that holds ground (Bastion role in the design doc).
-- Built from the vanilla spidertron constructor, then trimmed to six legs in a tripod gait.
-- Art: the torso from art/warden (factorio-art kit: 64 directions, a player-colour mask, glowing eye
-- slit) and the legs from art/warden/make_legs.py; the armour plates take the player colour.

local util = require("util")

local NAME = "arc-warden"
local SCALE = 1.2          -- torso and leg size relative to a spidertron
local SPEED = 0.6          -- leg speed relative to a spidertron

-- create_spidertron is a global from base's entities.lua: it adds the vehicle and eight legs
create_spidertron
{
  name = NAME,
  scale = SCALE,
  leg_scale = 1,
  leg_thickness = 1.3,
  leg_movement_speed = SPEED,
}

local warden = data.raw["spider-vehicle"][NAME]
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
      layer("arc-warden-mask", {direction_count = 64, apply_runtime_tint = true}),
      layer("arc-warden-main", {direction_count = 64}),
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

-- six legs, three a side, in two tripods: front and back on one side move with the middle of
-- the other side
local function by_px(x, y) return util.by_pixel(x * SCALE, y * SCALE) end
local G = SCALE
local layout =
{
  {mount = by_px( 15, -22), ground = { 2.3 * G, -2.6 * G}, group = 1},  -- right front
  {mount = by_px( 25,  -3), ground = { 3.3 * G,  0      }, group = 2},  -- right middle
  {mount = by_px( 15,  17), ground = { 2.3 * G,  2.6 * G}, group = 1},  -- right back
  {mount = by_px(-15, -22), ground = {-2.3 * G, -2.6 * G}, group = 2},  -- left front
  {mount = by_px(-25,  -3), ground = {-3.3 * G,  0      }, group = 1},  -- left middle
  {mount = by_px(-15,  17), ground = {-2.3 * G,  2.6 * G}, group = 2},  -- left back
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
data.raw["spider-leg"][NAME .. "-leg-7"] = nil
data.raw["spider-leg"][NAME .. "-leg-8"] = nil
for i = 1, 6 do
  local leg = data.raw["spider-leg"][NAME .. "-leg-" .. i]
  leg.localised_name = {"entity-name.arc-warden-leg"}
end

-- Leg art from art/warden/make_legs.py: an armoured thigh plate and a round knee cap in the player
-- colour, a banded hydraulic shin and a clawed foot pad. Each sheet stacks the lit sprite, its
-- shadow and (where it has armour) the tint mask; the sizes and joint points follow vanilla's leg
-- sheets, so vanilla's leg lengths and joint offsets still apply.
local LEGS = "__factorio-arc__/graphics/entity/arc-warden/legs/arc-warden-leg-"
local K = 1.3              -- leg sprite size relative to a spidertron's (its leg_thickness)
local function leg_sprite(file, w, h, scale, shift, row, extra)
  local s =
  {
    filename = LEGS .. file .. ".png",
    width = w,
    height = h,
    y = h * (row - 1),
    direction_count = 1,
    line_length = 1,
    scale = scale * K,
    shift = util.by_pixel(shift[1] * K, shift[2] * K),
  }
  for k, v in pairs(extra or {}) do s[k] = v end
  return s
end
-- file, width, height, sprite scale, shift (px), has a mask row
local PIECES =
{
  upper = {top_end = {"upper-top", 48, 86, 0.5, {0, 18}, true}, middle = {"upper-middle", 80, 256, 0.25, {0, 0}, true},
           bottom_end = {"upper-bottom", 44, 58, 0.5, {0, -9}, true}},
  lower = {top_end = {"lower-top", 48, 98, 0.5, {0, 19.5}, true}, middle = {"lower-middle", 56, 384, 0.25, {0, 0}, false},
           bottom_end = {"lower-bottom", 52, 92, 0.5, {0, -21}, true}},
}
local function leg_part(which, index, shadow)
  local part = util.table.deepcopy(get_leg_graphics_properties(K, index)[which .. "_part"])
  for key, p in pairs(PIECES[which]) do
    if shadow then
      part[key] = leg_sprite(p[1], p[2], p[3], p[4], p[5], 2, {draw_as_shadow = true})
    else
      local layers = {leg_sprite(p[1], p[2], p[3], p[4], p[5], 1)}
      if p[6] then layers[2] = leg_sprite(p[1], p[2], p[3], p[4], p[5], 3, {apply_runtime_tint = true}) end
      part[key] = {layers = layers}
    end
  end
  return part
end
for i = 1, 6 do
  data.raw["spider-leg"][NAME .. "-leg-" .. i].graphics_set =
  {
    upper_part = leg_part("upper", i),
    lower_part = leg_part("lower", i),
    upper_part_shadow = leg_part("upper", i, true),
    lower_part_shadow = leg_part("lower", i, true),
    joint =
    {
      layers =
      {
        leg_sprite("joint", 30, 32, 0.5, {0, 0}, 1),
        leg_sprite("joint", 30, 32, 0.5, {0, 0}, 3, {apply_runtime_tint = true}),
      },
    },
    joint_shadow = leg_sprite("joint", 30, 32, 0.5, {0, 0}, 2, {draw_as_shadow = true}),
    joint_turn_offset = get_spidertron_leg_joint_rotation_offsets(K, i),
  }
end

-- gatling gun: the tank machine gun, faster and longer-reaching
local gun = util.table.deepcopy(data.raw["gun"]["tank-machine-gun"])
gun.name = "arc-warden-gatling"
gun.localised_name = nil
gun.order = "z[arc]-a[warden-gatling]"
gun.attack_parameters.cooldown = 3
gun.attack_parameters.range = 24
ARC.muzzle(gun, warden.height, 2.15, 0.35)   -- the barrel ring's muzzle: 2.15 tiles ahead, 0.35 up in the art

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
    categories = {"arc-bot-assembly"},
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
