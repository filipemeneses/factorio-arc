-- Rogue bots (milestone 5) are the player's bots on a hostile force, so they need no entities of
-- their own: only the warning sounds they play before a volley. Each reuses a vanilla sound file.

data:extend(
{
  -- Skimmer: a laser turret waking up
  {
    type = "sound",
    name = "arc-lock-on",
    filename = "__base__/sound/fight/laser-turret-activate-1.ogg",
    volume = 0.6,
    category = "game-effect",
  },
  -- Salvo: a longer, lower lock-on
  {
    type = "sound",
    name = "arc-lock-on-heavy",
    filename = "__base__/sound/fight/flamethrower-turret-activate-1.ogg",
    volume = 0.8,
    category = "game-effect",
  },
  -- Warden: its gatling spinning up
  {
    type = "sound",
    name = "arc-spin-up",
    filename = "__base__/sound/fight/gun-turret-activate-1.ogg",
    volume = 0.9,
    category = "game-effect",
  },
})
