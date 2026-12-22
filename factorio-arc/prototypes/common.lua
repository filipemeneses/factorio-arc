-- Shared definitions: the item subgroup, the foundry's recipe category and placement rules.

ARC = ARC or {}

-- Platform-only: pressure 0 and gravity 0. Airless modded moons have pressure 0 but some gravity,
-- so the gravity check keeps these buildings off them.
ARC.platform_only =
{
  {property = "pressure", min = 0, max = 0},
  {property = "gravity", min = 0, max = 0},
}

-- The working sound of a machine with welding arms and laser rams (the bot foundry and assembler):
-- `main` loops while it works, and the Electromagnetic plant's own arm and weld sounds play on the
-- frames where art/workcell.py moved its arms and fired its lasers. `timeline` is the table
-- workcell.py wrote beside the machine's sprites; `volume` scales the accents (a smaller machine
-- plays them softer).
function ARC.workcell_sound(main, timeline, volume)
  require("__core__/lualib/sound-util")
  local emp = "__space-age__/sound/entity/electromagnetic-plant/"
  local function one(file, v) return {filename = emp .. file .. ".ogg", volume = v * volume, audible_distance_modifier = 0.4} end
  local by_event =
  {
    move = function() return one("emp-arm-extend", 0.35) end,      -- servos: the arm sets off
    stop = function() return one("emp-arm-stop", 0.4) end,         -- it comes to rest on its spot
    weld = function() return one("emp-arm-weld", 0.5) end,         -- the torch's beam sizzles on
    retract = function() return one("emp-arm-retract", 0.35) end,  -- it lifts off
    fire = function()                                              -- a laser ram's shot crackles
      return {variations = sound_variations(emp .. "emp-electric", 5, 0.45 * volume), audible_distance_modifier = 0.4}
    end,
  }
  local accents = {}
  for _, e in ipairs(timeline.events) do
    accents[#accents + 1] = {sound = by_event[e.event](), frame = e.frame}
  end
  return
  {
    sound = main,
    fade_in_ticks = 4,
    fade_out_ticks = 20,
    sound_accents = accents,
    max_sounds_per_prototype = 3,
  }
end

-- Put a gun's muzzle flash, or its projectile's launch point, on the barrel drawn on a spider-vehicle
-- torso.
-- Measured in 2.1 (tests/vfx): for an instant-hit gun on a spider vehicle, the engine draws the
-- muzzle flash at (0, -2 * height) plus the gun's launch offset for the torso's facing, and it bobs
-- with the torso, so with vanilla offsets the flash floats a whole torso height above the gun: pass
-- `lift` = the vehicle's height to bring it down to the torso. A projectile (a rocket) starts one
-- height up, at the torso, plus the offset: a launcher passes lift 0 for a launch point on the torso,
-- or lift = height for one placed from the model's ground point (the Salvo's sheets). Its first
-- step, about 0.12 tiles along the facing, is where it is first drawn. (An older reading of 0.38
-- tiles ahead counted rockets fired during the test's skipped ticks; tests/vfx now follows them.)
-- The art kit renders with a 45-degree orthographic camera: a barrel tip `ahead` tiles in front of
-- the model's origin, `side` tiles to its right and `up` tiles above it shows
-- (side * cos a + ahead * sin a, 0.71 * (side * sin a - ahead * cos a - up)) from the torso's drawn
-- centre, for a facing angle a. The launch offset is given per facing
-- (projectile_creation_parameters, as worms use), 64 facings like the sprites, so the flash lands on
-- the drawn barrel whichever way the bot faces. The engine looks the facing up through the same
-- projection as the sprites (the entry for 33.75 degrees serves a torso at 45), so the two stay
-- matched; checked in screenshots at four facings.
function ARC.muzzle(gun, lift, ahead, up, side)
  side = side or 0
  local p = gun.attack_parameters
  local offsets = {}
  for i = 0, 63 do
    local a = i / 64 * 2 * math.pi
    local s, c = math.sin(a), math.cos(a)
    offsets[#offsets + 1] =
    {
      i / 64,
      {side * c + ahead * s, lift + 0.7071 * (side * s - ahead * c - up)},
    }
  end
  p.projectile_creation_parameters = offsets
  p.projectile_center = nil
  p.projectile_creation_distance = nil
end

data:extend(
{
  {
    type = "item-subgroup",
    name = "arc-bots",
    group = "combat",
    order = "z[arc-bots]",
  },
  -- light bots (the Skimmer wing, the resupply crate): the bot assembler and the bot foundry
  {
    type = "recipe-category",
    name = "arc-bot-assembly",
  },
  -- heavy bots (the Salvo, the Warden): the bot foundry only
  {
    type = "recipe-category",
    name = "arc-heavy-bot-assembly",
  },
})
