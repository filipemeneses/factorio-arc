-- Flying bots (milestone 3): the Skimmer (light swarm drone, dropped as a wing of 3) and the Salvo
-- (heavy rocket drone). Both are spider-vehicles on four hidden legs: the legs draw nothing, make
-- no sound and collide with nothing, so a flyer steps over water and cliffs; the torso is drawn
-- in the air layer, above everything on the ground.
--
-- Art comes from art/skimmer and art/salvo (factorio-art kit): 64 directions and a player-colour
-- mask. The Skimmer's sheets loop its fans over 6 frames; the Salvo's hold still and draw its hover
-- (0.7 tiles under the rocket pod) into the picture, shadow included, and come in three poses
-- (level, leaning forward, leaning back) that a script swaps as it flies.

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
-- A flyer's torso from the art kit's sheets (graphics/entity/NAME): 64 directions.
--   frames     the main layer's loop; the mask, glow and shadow hold still
--   mask_over  the player-colour mask goes over the main sprite (the kit's order since the Salvo),
--              not under it
--   drop       for sheets that draw the hover themselves, shadow included: the engine draws the
--              torso one height up and its shadow one height east (measured in tests/look: 1.16
--              tiles for a height of 1.2), so drop = height moves the torso layers down and the
--              shadow west by as much, and the picture lands where the kit drew it
local function flyer_graphics(name, o)
  local art = "__factorio-arc__/graphics/entity/" .. name .. "/"
  local frames, drop = o.frames, o.drop or 0
  local function layer(file, extra, torso)
    extra.priority = "high"
    extra.scale = 0.5
    extra.animation_speed = 0.5
    extra.direction_count = 64
    if file ~= "main" then
      extra.frame_count, extra.repeat_count = 1, frames > 1 and frames or nil
    else
      extra.frame_count = frames
    end
    local l = util.sprite_load(art .. name .. "-" .. file, extra)
    if drop ~= 0 then
      local x, y = l.shift[1] or l.shift.x, l.shift[2] or l.shift.y
      l.shift = torso and {x, y + drop} or {x - drop, y}
    end
    return l
  end
  local mask = layer("mask", {apply_runtime_tint = true}, true)
  local main = layer("main", {}, true)
  local glow = layer("glow", {draw_as_glow = true, blend_mode = "additive"}, true)
  local layers = o.mask_over and {main, mask, glow} or {mask, main, glow}
  return
  {
    animation = {layers = layers},
    shadow_animation = layer("shadow", {draw_as_shadow = true}),
    render_layer = "air-object",
  }, {{icon = art .. name .. "-icon.png", icon_size = 64}}
end
skimmer.graphics_set, skimmer.icons = flyer_graphics(SKIMMER, {frames = 6, mask_over = true})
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

-- The art (art/salvo/salvo.yaml) draws the drone hovering low, its rocket pod 0.7 tiles up and its
-- shadow on the ground. The torso's height puts the engine's idea of the body (selection, alert icon,
-- where rockets start) on the wing, 1.2 tiles up on screen, and the sheets move down by as much.
local SALVO_HEIGHT = 1.2
create_spidertron{name = SALVO, scale = 0.9, leg_scale = 1, leg_thickness = 1, leg_movement_speed = 1}
local salvo = make_flyer(SALVO, SALVO_HEIGHT)
salvo.graphics_set, salvo.icons = flyer_graphics(SALVO, {frames = 1, mask_over = true, drop = SALVO_HEIGHT})
-- The Salvo leans into its flight, and the engine draws a spider-vehicle's body one way per facing
-- whether it hovers or flies. So the engine draws only its shadow and its lights, and the script
-- draws the body (scripts/flight.lua) in one of three poses: level, forward (nose 16 degrees down, as
-- it flies ahead) and back (nose 12 degrees up, as it backs away), art/salvo/make_tilt.py. Each pose's
-- main, mask and glow layer is an animation of 64 frames, one per facing, which the script steps
-- through as the drone turns. Those sheets keep the kit's shift: the script draws them at the
-- drone's ground position, not one height up.
salvo.graphics_set.animation =
  {filename = "__core__/graphics/empty.png", priority = "high", width = 1, height = 1, direction_count = 1}
local salvo_poses = {}
for pose, sheet in pairs({level = SALVO, forward = SALVO .. "-forward", back = SALVO .. "-back"}) do
  for _, file in ipairs({"main", "mask", "glow"}) do
    local extra = {priority = "high", scale = 0.5, frame_count = 64, animation_speed = 1}
    if file == "glow" then extra.draw_as_glow, extra.blend_mode = true, "additive" end
    local a = util.sprite_load("__factorio-arc__/graphics/entity/arc-salvo/" .. sheet .. "-" .. file, extra)
    a.type, a.name = "animation", SALVO .. "-" .. pose .. "-" .. file
    salvo_poses[#salvo_poses + 1] = a
  end
end
salvo.graphics_set.light =
{
  -- the lantern in the nose: a soft glow round the drone and a headlight cone ahead, as on the car
  {minimum_darkness = 0.3, intensity = 0.3, size = 6, color = {1, 0.95, 0.85}},
  {
    type = "oriented", minimum_darkness = 0.3, intensity = 0.6, size = 2, color = {1, 0.95, 0.85},
    picture = {filename = "__core__/graphics/light-cone.png", priority = "extra-high", flags = {"light"},
               scale = 2, width = 200, height = 200},
    shift = {0, -13},
  },
}
salvo.selection_box = {{-2, -1.6}, {2, 0.9}}   -- the wing and the four jets, round the torso
salvo.drawing_box_vertical_extension = 3
salvo.icon = nil
salvo.max_health = 1500
salvo.resistances =
{
  {type = "physical", decrease = 5, percent = 60},
  {type = "impact", decrease = 50, percent = 80},
}
-- four launchers cycle into a volley: copies of the spidertron's (range 36), firing in turn from the
-- left and the right launcher's 2 x 2 tubes under the wing. Tube mouths in the art (part_boxes in the
-- kit's report): 0.11 tiles behind the centre, 0.35 and 0.51 to either side, 0.83 and 0.96 up.
local SALVO_TUBES = {{-0.51, 0.96}, {0.51, 0.96}, {-0.35, 0.83}, {0.35, 0.83}}   -- side, up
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
  -- a rocket starts at the torso: lift = the height brings it down to the model's ground point
  ARC.muzzle(launcher, SALVO_HEIGHT, -0.11, SALVO_TUBES[i][2], SALVO_TUBES[i][1])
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

-- Jet vapor: puffs the four nozzles throw out and leave hanging in the air as the drone flies on
-- (scripts/vapor.lua). One puff rendered in Blender (art/salvo/make_vapor.py), in 3 variants of 16
-- frames, from a tight breath at the nozzle to a loose cloud; it slows, rises and fades.
local vapor_pictures = {}
for v = 1, 3 do
  vapor_pictures[v] =
  {
    filename = "__factorio-arc__/graphics/entity/arc-salvo/arc-salvo-vapor.png",
    priority = "high", width = 80, height = 80, y = 80 * (v - 1), frame_count = 16, line_length = 16,
    scale = 0.5,
    tint = {0.25, 0.25, 0.25, 0.25},   -- a quarter as thick as rendered: puffs overlap into a faint stream
  }
end
-- Throttle: a spider-vehicle starts at full speed and stops dead. A sticker's vehicle_speed_modifier
-- scales its speed (0.5 halved a Salvo's, measured in game; target_movement_modifier and
-- target_movement_max do not do that), so scripts/flight.lua keeps one of these on each Salvo and
-- swaps it as the drone flies: arc-throttle-N lets it fly at N/20 of its speed.
local throttles = {}
for n = 1, 19 do
  throttles[n] =
  {
    type = "sticker", name = "arc-throttle-" .. n, flags = {"not-on-map"}, hidden = true,
    duration_in_ticks = 3600,       -- the script renews it; left alone, it wears off
    vehicle_speed_modifier = n / 20,
  }
end

local jet_vapor =
{
  type = "optimized-particle",
  name = "arc-jet-vapor",
  pictures = vapor_pictures,
  life_time = 48,                  -- vapor.lua plays the 16 frames over it
  fade_away_duration = 24,
  render_layer = "smoke",          -- just under the drone (air-object): the pods hide where it leaves
  movement_modifier = 0.9,         -- the jet's push dies away within half a tile
  vertical_acceleration = 0.0016,  -- and the warm vapor rises
}

------------------------------------------------------------------------------------------------
-- Items and recipes
------------------------------------------------------------------------------------------------

data:extend(salvo_launchers)
data:extend(salvo_poses)
data:extend(throttles)
data:extend(
{
  jet_vapor,
  -- a rogue Salvo's script-fired rockets (scripts/rogue.lua) sound like its launchers
  util.merge{data.raw["gun"]["spidertron-rocket-launcher-1"].attack_parameters.sound,
             {type = "sound", name = "arc-salvo-launch", category = "weapon"}},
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
    categories = {"arc-heavy-bot-assembly"},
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
