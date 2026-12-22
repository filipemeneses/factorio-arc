-- Technologies: the bot assembler (with the drop gear and the Skimmer wing), Missile drones (the
-- bot foundry and the Salvo), then Heavy walkers (the Warden).

local icon = "__base__/graphics/technology/spidertron.png"

data:extend(
{
  {
    type = "technology",
    name = "arc-orbital-bot-foundry",
    icons = {{icon = icon, icon_size = 256, tint = {r = 0.72, g = 0.78, b = 0.92}}},
    prerequisites = {"space-platform", "space-science-pack", "rocketry"},
    effects =
    {
      {type = "unlock-recipe", recipe = "arc-bot-assembler"},
      {type = "unlock-recipe", recipe = "arc-drop-bay"},
      {type = "unlock-recipe", recipe = "arc-command-uplink"},
      {type = "unlock-recipe", recipe = "arc-skimmer-wing"},
      {type = "unlock-recipe", recipe = "arc-skimmer-wing-rebuild"},
    },
    unit =
    {
      count = 500,
      ingredients =
      {
        {"automation-science-pack", 1},
        {"logistic-science-pack", 1},
        {"military-science-pack", 1},
        {"chemical-science-pack", 1},
        {"space-science-pack", 1},
      },
      time = 60,
    },
  },
  {
    type = "technology",
    name = "arc-missile-drones",
    icons = {{icon = icon, icon_size = 256, tint = {r = 0.95, g = 0.6, b = 0.35}}},
    prerequisites = {"arc-orbital-bot-foundry", "explosive-rocketry", "utility-science-pack"},
    effects =
    {
      {type = "unlock-recipe", recipe = "arc-bot-foundry"},
      {type = "unlock-recipe", recipe = "arc-salvo"},
      {type = "unlock-recipe", recipe = "arc-salvo-rebuild"},
      {type = "unlock-recipe", recipe = "arc-resupply-crate"},
    },
    unit =
    {
      count = 750,
      ingredients =
      {
        {"automation-science-pack", 1},
        {"logistic-science-pack", 1},
        {"military-science-pack", 1},
        {"chemical-science-pack", 1},
        {"space-science-pack", 1},
        {"utility-science-pack", 1},
      },
      time = 60,
    },
  },
  {
    type = "technology",
    name = "arc-heavy-walkers",
    icons = {{icon = icon, icon_size = 256, tint = {r = 0.55, g = 0.58, b = 0.62}}},
    prerequisites = {"arc-missile-drones", "tungsten-steel", "metallurgic-science-pack"},
    effects =
    {
      {type = "unlock-recipe", recipe = "arc-warden"},
      {type = "unlock-recipe", recipe = "arc-warden-rebuild"},
    },
    unit =
    {
      count = 1000,
      ingredients =
      {
        {"automation-science-pack", 1},
        {"logistic-science-pack", 1},
        {"military-science-pack", 1},
        {"chemical-science-pack", 1},
        {"space-science-pack", 1},
        {"utility-science-pack", 1},
        {"metallurgic-science-pack", 1},
      },
      time = 60,
    },
  },
})
