-- 0.5.1 splits bot assembly over two machines: the new bot assembler (light bots) is what the first
-- technology unlocks now, and the bot foundry (every bot, the heavy ones only there) moved to
-- Missile drones. A force that already has the first technology gets the assembler; one that had
-- the foundry keeps it.
for _, force in pairs(game.forces) do
  local tech = force.technologies["arc-orbital-bot-foundry"]
  local recipe = force.recipes["arc-bot-assembler"]
  if tech and tech.researched and recipe then recipe.enabled = true end
end
