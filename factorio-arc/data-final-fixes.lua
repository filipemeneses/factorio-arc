-- Skimmer rounds have their own ammo category (so the script's endless refill can't be farmed for
-- real magazines), so research that boosts bullets would pass them by. Give them every bullet damage
-- and shooting speed bonus, including modded ones: this runs after all other mods' data.

for _, tech in pairs(data.raw.technology) do
  local added = {}
  for _, effect in pairs(tech.effects or {}) do
    if (effect.type == "ammo-damage" or effect.type == "gun-speed") and effect.ammo_category == "bullet" then
      added[#added + 1] = {type = effect.type, ammo_category = "arc-skimmer-rounds", modifier = effect.modifier, hidden = true}
    end
  end
  for _, effect in pairs(added) do table.insert(tech.effects, effect) end
end
