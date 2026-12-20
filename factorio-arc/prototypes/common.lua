-- Shared definitions: the item subgroup, the foundry's recipe category and placement rules.

ARC = ARC or {}

-- Platform-only: pressure 0 and gravity 0. Airless modded moons have pressure 0 but some gravity,
-- so the gravity check keeps these buildings off them.
ARC.platform_only =
{
  {property = "pressure", min = 0, max = 0},
  {property = "gravity", min = 0, max = 0},
}

-- Scale every sprite below t by k and move its shift to match. Used to draw a vanilla
-- 3x3 machine at another size as placeholder art.
function ARC.rescale_sprites(t, k)
  if type(t) ~= "table" then return end
  if (t.filename or t.filenames) and (t.width or t.size) then
    t.scale = (t.scale or 1) * k
    if t.shift then
      local x = t.shift.x or t.shift[1]
      local y = t.shift.y or t.shift[2]
      t.shift = {x * k, y * k}
    end
  end
  for _, v in pairs(t) do
    ARC.rescale_sprites(v, k)
  end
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
  {
    type = "recipe-category",
    name = "arc-bot-assembly",
  },
})
