-- Map settings for rogue bots (milestone 5). All runtime-global: they can change mid-game.

data:extend(
{
  {
    type = "bool-setting",
    name = "arc-rogue-arrivals",
    setting_type = "runtime-global",
    default_value = true,
    order = "a",
  },
  {
    type = "int-setting",
    name = "arc-rogue-first-arrival",
    setting_type = "runtime-global",
    default_value = 120,
    minimum_value = 0,
    maximum_value = 6000,
    order = "b",
  },
  {
    type = "int-setting",
    name = "arc-rogue-interval",
    setting_type = "runtime-global",
    default_value = 30,
    minimum_value = 1,
    maximum_value = 600,
    order = "c",
  },
  {
    type = "int-setting",
    name = "arc-rogue-max",
    setting_type = "runtime-global",
    default_value = 12,
    minimum_value = 0,
    maximum_value = 100,
    order = "d",
  },
  {
    type = "bool-setting",
    name = "arc-rogue-fight-biters",
    setting_type = "runtime-global",
    default_value = false,
    order = "e",
  },
})
