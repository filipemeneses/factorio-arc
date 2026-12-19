-- Flying bots (milestone 3): the Skimmer (light swarm drone, dropped as a wing of 3) and the Salvo
-- (heavy rocket drone). Both are spider-vehicles on four hidden legs: the legs draw nothing, make
-- no sound and collide with nothing, so a flyer steps over water and cliffs; the torso is drawn
-- high in the air layer.
--
-- Art comes from art/skimmer and art/salvo (factorio-art kit): 64 directions, a 6-frame fan loop and
-- a player-colour mask.

local util = require("util")

local SKIMMER = "arc-skimmer"
local SALVO = "arc-salvo"

-- Four hidden legs at the corners; diagonal pairs step together. A flyer's legs are only how the
-- engine moves it: they are never drawn.
local function hide_legs(name, reach)
  local legs = {}
  local corners = {{1, -1, 1}, {1, 1, 2}, {-1, 1, 1}, {-1, -1, 2}}
  for i, c in ipairs(corners) do
    legs[i] =
    {
      leg = name .. "-leg-" .. i,
      mount_position = {0.1 * c[1], 0.1 * c[2]},
      ground_position = {reach * c[1], reach * c[2]},
      walking_group = c[3],
    }
    local leg = data.raw["spider-leg"][name .. "-leg-" .. i]
    leg.localised_name = {"entity-name." .. name .. "-leg"}
    leg.graphics_set = {}
    leg.working_sound = nil
    leg.walking_sound_volume_modifier = 0
    leg.collision_mask = {layers = {}}           -- stands on water, cliffs and anything else
    leg.upper_leg_dying_trigger_effects = nil
    leg.lower_leg_dying_trigger_effects = nil
  end
  for i = 5, 8 do data.raw["spider-leg"][name .. "-leg-" .. i] = nil end
  return {legs = legs}
end

-- What the two flyers share once create_spidertron has made them.
local function make_flyer(name, height)
  local e = data.raw["spider-vehicle"][name]
  e.height = height
  e.alert_icon_shift = {0, -height}
  e.drawing_box_vertical_extension = height + 1
  e.trash_inventory_size = nil
  e.equipment_grid = nil
  e.allow_passengers = false                 -- remote-only
  e.minable = nil                            -- drops are one-way
  e.flags = {"placeable-neutral", "player-creation", "placeable-off-grid", "not-blueprintable",
             "not-deconstructable", "not-upgradable", "get-by-unit-number"}
  e.factoriopedia_simulation = nil
  e.working_sound = nil
  e.open_sound = nil
  e.close_sound = nil
  e.chunk_exploration_radius = 2
  return e
end

------------------------------------------------------------------------------------------------
-- Skimmer
------------------------------------------------------------------------------------------------

create_spidertron{name = SKIMMER, scale = 0.6, leg_scale = 1, leg_thickness = 1, leg_movement_speed = 1.4}
local skimmer = make_flyer(SKIMMER, 2.5)
-- A flyer's torso from the art kit's sheets (graphics/entity/NAME): 64 directions, a 6-frame fan loop
-- in the main layer; the mask, glow and shadow hold still.
local function flyer_graphics(name)
  local art = "__factorio-arc__/graphics/entity/" .. name .. "/"
  local function layer(file, extra)
    extra.priority = "high"
    extra.scale = 0.5
    extra.animation_speed = 0.5
    return util.sprite_load(art .. name .. "-" .. file, extra)
  end
  return
  {
    animation =
    {
      layers =
      {
        layer("mask", {direction_count = 64, frame_count = 1, repeat_count = 6, apply_runtime_tint = true}),
        layer("main", {direction_count = 64, frame_count = 6}),
        layer("glow", {direction_count = 64, frame_count = 1, repeat_count = 6, draw_as_glow = true,
                       blend_mode = "additive"}),
      },
    },
    shadow_animation = layer("shadow", {direction_count = 64, frame_count = 1, repeat_count = 6, draw_as_shadow = true}),
    render_layer = "air-object",
  }, {{icon = art .. name .. "-icon.png", icon_size = 64}}
end
skimmer.graphics_set, skimmer.icons = flyer_graphics(SKIMMER)
skimmer.icon = nil
skimmer.max_health = 250
skimmer.resistances = {}
skimmer.guns = {"arc-skimmer-gun"}
skimmer.automatic_weapon_cycling = false
skimmer.inventory_size = 0
skimmer.torso_rotation_speed = 0.02
skimmer.corpse = "medium-remnants"
skimmer.dying_explosion = "medium-explosion"
skimmer.minimap_representation.scale = 0.3
skimmer.selected_minimap_representation.scale = 0.3
skimmer.spider_engine = hide_legs(SKIMMER, 1.2)

-- Skimmer gun: the submachine gun, firing a bullet only this gun takes, so the endless supply can't
-- be taken out and used elsewhere.
local skimmer_gun = util.table.deepcopy(data.raw["gun"]["submachine-gun"])
skimmer_gun.name = "arc-skimmer-gun"
skimmer_gun.localised_name = nil
skimmer_gun.hidden = true
skimmer_gun.auto_recycle = false
skimmer_gun.order = "z[arc]-b[skimmer-gun]"
skimmer_gun.attack_parameters.ammo_category = nil
skimmer_gun.attack_parameters.ammo_categories = {"arc-skimmer-rounds"}
skimmer_gun.attack_parameters.range = 18
ARC.muzzle(skimmer_gun, skimmer.height, 0.82, 0.30)   -- the twin chin guns: 0.82 tiles ahead, 0.30 up in the art

local rounds = util.table.deepcopy(data.raw["ammo"]["piercing-rounds-magazine"])
rounds.name = "arc-skimmer-rounds"
rounds.localised_name = nil
rounds.ammo_category = "arc-skimmer-rounds"
rounds.hidden = true
rounds.auto_recycle = false
rounds.order = "z[arc]-c[skimmer-rounds]"
rounds.stack_size = 100

------------------------------------------------------------------------------------------------
-- Salvo
------------------------------------------------------------------------------------------------

create_spidertron{name = SALVO, scale = 0.9, leg_scale = 1, leg_thickness = 1, leg_movement_speed = 1}
local salvo = make_flyer(SALVO, 3)
salvo.graphics_set, salvo.icons = flyer_graphics(SALVO)
salvo.icon = nil
salvo.max_health = 1500
salvo.resistances =
{
  {type = "physical", decrease = 5, percent = 60},
  {type = "impact", decrease = 50, percent = 80},
}
-- four launchers cycle into a volley: copies of the spidertron's (range 36), firing in turn from the
-- left and the right pod's tube cluster
local salvo_launchers = {}
salvo.guns = {}
for i = 1, 4 do
  local launcher = util.table.deepcopy(data.raw["gun"]["spidertron-rocket-launcher-" .. i])
  launcher.name = "arc-salvo-launcher-" .. i
  launcher.localised_name = {"item-name.arc-salvo-launcher"}
  launcher.hidden = true
  launcher.auto_recycle = false
  launcher.order = "z[arc]-d[salvo-launcher-" .. i .. "]"
  launcher.attack_parameters.projectile_orientation_offset = nil
  -- the pod mouths: 0.58 tiles ahead, 0.66 up, 0.68 to either side in the art
  ARC.muzzle(launcher, 0, 0.58, 0.66, i % 2 == 1 and -0.68 or 0.68, ARC.ROCKET_LEAD)
  salvo_launchers[i] = launcher
  salvo.guns[i] = launcher.name
end
salvo.automatic_weapon_cycling = true
salvo.inventory_size = 0
salvo.corpse = "big-remnants"
salvo.dying_explosion = "big-explosion"
-- a destroyed Salvo falls: its wreck explodes on whatever is below
salvo.dying_trigger_effect =
{
  {
    type = "nested-result",
    action =
    {
      type = "area",
      radius = 5,
      action_delivery =
      {
        type = "instant",
        target_effects = {{type = "damage", damage = {amount = 300, type = "explosion"}}},
      },
    },
  },
  {type = "create-entity", entity_name = "big-explosion"},
}
salvo.minimap_representation.scale = 0.45
salvo.selected_minimap_representation.scale = 0.45
salvo.spider_engine = hide_legs(SALVO, 1.6)

------------------------------------------------------------------------------------------------
-- Items and recipes
------------------------------------------------------------------------------------------------

data:extend(salvo_launchers)
data:extend(
{
  skimmer_gun,
  rounds,
  {type = "ammo-category", name = "arc-skimmer-rounds", hidden = true},
  {
    type = "item",
    name = "arc-skimmer-wing",
    icons = skimmer.icons,
    subgroup = "arc-bots",
    order = "e[skimmer-wing]",
    stack_size = 5,
    weight = 200 * kg,
  },
  {
    type = "item",
    name = SALVO,
    icons = salvo.icons,
    subgroup = "arc-bots",
    order = "f[salvo]",
    stack_size = 1,
    weight = 500 * kg,
  },
  {
    type = "recipe",
    name = "arc-skimmer-wing",
    categories = {"arc-bot-assembly"},
    enabled = false,
    energy_required = 30,
    ingredients =
    {
      {type = "item", name = "low-density-structure", amount = 6},
      {type = "item", name = "electric-engine-unit", amount = 6},
      {type = "item", name = "processing-unit", amount = 3},
      {type = "item", name = "piercing-rounds-magazine", amount = 100},
    },
    results = {{type = "item", name = "arc-skimmer-wing", amount = 1}},
  },
  {
    type = "recipe",
    name = SALVO,
    categories = {"arc-bot-assembly"},
    enabled = false,
    energy_required = 60,
    ingredients =
    {
      {type = "item", name = "low-density-structure", amount = 20},
      {type = "item", name = "electric-engine-unit", amount = 10},
      {type = "item", name = "processing-unit", amount = 10},
      {type = "item", name = "rocket-launcher", amount = 4},
    },
    results = {{type = "item", name = SALVO, amount = 1}},
  },
})
