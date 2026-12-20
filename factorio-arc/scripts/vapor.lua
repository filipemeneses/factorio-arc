-- Jet vapor: every INTERVAL ticks, each Salvo near a player throws a puff of vapor (the particle
-- arc-jet-vapor, prototypes/flyers.lua) from each of its four jet nozzles. A puff leaves along the
-- way its jet blows (out from the drone and down), slows, rises as warm air does and fades. It stays
-- where it was thrown, so a drone on the move leaves a thinning trail.
--
-- The nozzles come from the Salvo's model (art/salvo/build/fa-salvo.blend): x to the drone's right,
-- y ahead, z up from the ground under it, in tiles. The sprites draw it with the art kit's 45 degree
-- camera, so a point shows at (x cos a + y sin a, 0.707 (x sin a - y cos a - z)) from the drone's
-- position for a facing a, as in ARC.muzzle. A particle is drawn its height above its position, so
-- the model's ground offset goes in its position and its height (times 0.707) in its height.

local vapor = {}

vapor.INTERVAL = 3          -- ticks between puffs from each nozzle
vapor.REACH = 96            -- tiles from a player (or their remote view) within which Salvos puff
vapor.PARTICLE = "arc-jet-vapor"

local SALVO = "arc-salvo"
local K = 0.7071
local SPEED = 0.045         -- tiles a tick as a puff leaves the nozzle
local FRAME_SPEED = 16 / 48 -- the puff's 16 frames over its 48-tick life
local INSET = 0.3           -- tiles up the jet from its nozzle where a puff starts: the pod, drawn over
                            -- the vapor, hides its start, so it comes out of the jet

-- x, y, z of each nozzle, then the way it blows
local NOZZLES =
{
  {-1.89, 1.15, 2.36, -0.79, 0.26, -0.55},
  {1.89, 1.15, 2.36, 0.79, 0.26, -0.55},
  {-1.89, -1.01, 2.36, -0.81, -0.17, -0.56},
  {1.89, -1.01, 2.36, 0.81, -0.17, -0.56},
}

local function puff(e)
  local a = e.torso_orientation * 2 * math.pi
  local s, c = math.sin(a), math.cos(a)
  local p, surface = e.position, e.surface
  for _, n in ipairs(NOZZLES) do
    local ox, oy, oz = n[4], n[5], n[6]
    local x, y, z = n[1] - INSET * ox, n[2] - INSET * oy, n[3] - INSET * oz
    local v = SPEED * (0.7 + 0.6 * math.random())
    surface.create_particle
    {
      name = vapor.PARTICLE,
      position = {p.x + x * c + y * s, p.y + K * (x * s - y * c)},
      height = K * z,
      movement = {v * (ox * c + oy * s), v * K * (ox * s - oy * c)},
      vertical_speed = v * K * oz,
      frame_speed = FRAME_SPEED,
    }
  end
end

function vapor.on_nth_tick()
  local viewers = {}
  for _, player in pairs(game.connected_players) do
    viewers[#viewers + 1] = {surface = player.surface.index, position = player.position}
  end
  if #viewers == 0 then return end
  local reach = vapor.REACH * vapor.REACH
  for _, registry in pairs({storage.bots, storage.rogues}) do
    for _, bot in pairs(registry or {}) do
      local e = bot.entity
      if e.valid and e.name == SALVO then
        local p, surface = e.position, e.surface.index
        for _, viewer in ipairs(viewers) do
          local q = viewer.position
          if viewer.surface == surface and (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 < reach then
            puff(e)
            break
          end
        end
      end
    end
  end
end

return vapor
