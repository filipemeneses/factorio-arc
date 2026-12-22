-- Salvage and resupply (milestone 4).
-- Every bot drops one named part when it dies (its prototype's loot). Sent back up by rocket, the
-- part goes into a rebuild recipe that needs fewer processing units: 1 part saves 5, and a wing's 3
-- rotors replace the wing's 3. The resupply crate is dropped like a bot and refills the nearest
-- Salvo or Warden (scripts/drop.lua); its recipe is its contents.
-- Placeholder icons: vanilla item icons, tinted.

local util = require("util")

local PARTS =
{
  {
    name = "arc-skimmer-rotor", bot = "arc-skimmer", item = "arc-skimmer-wing", order = "e[skimmer-wing]",
    icon = "__base__/graphics/icons/electric-engine-unit.png", tint = {r = 0.62, g = 0.85, b = 0.95},
    stack_size = 50, weight = 20 * kg, parts = 3, saves = 3,
  },
  {
    name = "arc-salvo-guidance-core", bot = "arc-salvo", item = "arc-salvo", order = "f[salvo]",
    icon = "__base__/graphics/icons/processing-unit.png", tint = {r = 0.95, g = 0.6, b = 0.35},
    stack_size = 20, weight = 50 * kg, parts = 1, saves = 5,
  },
  {
    name = "arc-warden-leg-servo", bot = "arc-warden", item = "arc-warden", order = "d[warden]",
    icon = "__base__/graphics/icons/engine-unit.png", tint = {r = 0.55, g = 0.58, b = 0.62},
    stack_size = 20, weight = 100 * kg, parts = 1, saves = 5,
  },
}

local prototypes = {}

for i, p in ipairs(PARTS) do
  -- the part, dropped on the ground where the bot dies
  local bot = data.raw["spider-vehicle"][p.bot]
  bot.loot = {{type = "item", name = p.name, amount = 1}}
  prototypes[#prototypes + 1] =
  {
    type = "item",
    name = p.name,
    icons = {{icon = p.icon, tint = p.tint}},
    subgroup = "arc-salvage",
    order = string.format("a[%d]", i),
    stack_size = p.stack_size,
    weight = p.weight,
  }

  -- the rebuild recipe: the bot's own recipe with parts in place of processing units
  local base = data.raw.recipe[p.item]
  local ingredients = {}
  for _, ingredient in ipairs(base.ingredients) do
    local amount = ingredient.amount
    if ingredient.name == "processing-unit" then amount = amount - p.saves end
    if amount > 0 then
      ingredients[#ingredients + 1] = {type = ingredient.type, name = ingredient.name, amount = amount}
    end
  end
  ingredients[#ingredients + 1] = {type = "item", name = p.name, amount = p.parts}
  local item = data.raw.item[p.item]
  local icons = util.table.deepcopy(item.icons)
  icons[#icons + 1] = {icon = p.icon, tint = p.tint, scale = 0.25, shift = {-8, 8}}
  prototypes[#prototypes + 1] =
  {
    type = "recipe",
    name = p.item .. "-rebuild",
    localised_name = {"recipe-name.arc-rebuild", {"item-name." .. p.item}},
    icons = icons,
    subgroup = "arc-bots",
    order = p.order .. "-b[rebuild]",
    categories = util.table.deepcopy(base.categories),     -- made where the bot itself is made
    enabled = false,
    energy_required = base.energy_required,
    ingredients = ingredients,
    results = {{type = "item", name = p.item, amount = 1}},
    allow_productivity = false,
  }
end

local crate_icons =
{
  {icon = "__base__/graphics/icons/iron-chest.png", tint = {r = 0.95, g = 0.75, b = 0.45}},
  {icon = "__base__/graphics/icons/rocket.png", scale = 0.3, shift = {-7, 7}},
  {icon = "__base__/graphics/icons/piercing-rounds-magazine.png", scale = 0.3, shift = {7, 7}},
}

data:extend(prototypes)
data:extend(
{
  {
    type = "item-subgroup",
    name = "arc-salvage",
    group = "intermediate-products",
    order = "z[arc-salvage]",
  },
  {
    type = "item",
    name = "arc-resupply-crate",
    icons = crate_icons,
    subgroup = "arc-bots",
    order = "g[resupply-crate]",
    stack_size = 10,
    weight = 100 * kg,
  },
  {
    type = "recipe",
    name = "arc-resupply-crate",
    categories = {"arc-bot-assembly"},
    enabled = false,
    energy_required = 10,
    -- keep in step with drop.CRATE in scripts/drop.lua: the crate holds exactly its ingredients
    ingredients =
    {
      {type = "item", name = "piercing-rounds-magazine", amount = 50},
      {type = "item", name = "rocket", amount = 20},
    },
    results = {{type = "item", name = "arc-resupply-crate", amount = 1}},
    allow_productivity = false,
  },
})
