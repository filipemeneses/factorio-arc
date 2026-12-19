-- Skimmers never run dry: every 10 seconds each landed Skimmer's gun slot is topped back up. Their
-- bullet is an ammo category only the Skimmer gun takes, so the supply can't be taken out and used.

local bots = require("scripts.bots")

local ammo = {}

ammo.INTERVAL = 600   -- ticks

function ammo.refill()
  for _, bot in pairs(storage.bots) do
    if bot.kind == "skimmer" and bot.entity.valid then bots.fill_ammo(bot.entity, "skimmer") end
  end
end

return ammo
