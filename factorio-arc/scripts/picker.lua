-- Drop picker: while the drop designator is in the player's cursor, a small panel shows one button
-- per bot kind and one for resupply crates, with the count in the drop bays on the player's
-- platform. Clicking a kind makes the next drops take that kind; clicking it again goes back to the
-- first found.
-- storage.picks[player_index] = kind

local drop = require("scripts.drop")

local picker = {}

local FRAME = "arc-drop-picker"
local PREFIX = "arc-pick-"

function picker.init()
  storage.picks = storage.picks or {}
end

local function holds_designator(player)
  local stack = player.cursor_stack
  return stack and stack.valid_for_read and stack.name == drop.DESIGNATOR
end

function picker.hide(player)
  local frame = player.gui.left[FRAME]
  if frame then frame.destroy() end
end

-- Draw the panel, or redraw it with fresh counts.
function picker.show(player)
  picker.hide(player)
  local surface = player.physical_surface
  local counts = surface.platform and drop.bay_counts(surface, player.force) or {}
  local pick = storage.picks[player.index]
  local frame = player.gui.left.add{type = "frame", name = FRAME, caption = {"arc.picker-title"}}
  local row = frame.add{type = "flow", direction = "horizontal"}
  for _, kind in ipairs(drop.ORDER) do
    local item = drop.ITEMS[kind]
    row.add
    {
      type = "sprite-button",
      name = PREFIX .. kind,
      sprite = "item/" .. item,
      number = counts[kind] or 0,
      toggled = pick == kind,
      style = "slot_button",
      tooltip = {"arc.picker-tooltip", {"item-name." .. item}, counts[kind] or 0},
    }
  end
end

-- Redraw the panel if the player has it open.
function picker.refresh(player)
  if player.gui.left[FRAME] then picker.show(player) end
end

-- Set or clear a player's pick. kind = nil clears it.
function picker.set(player, kind)
  storage.picks[player.index] = kind
  picker.refresh(player)
end

function picker.on_player_cursor_stack_changed(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  if holds_designator(player) then picker.show(player) else picker.hide(player) end
end

function picker.on_gui_click(event)
  local element = event.element
  if not (element and element.valid and element.name:sub(1, #PREFIX) == PREFIX) then return end
  local player = game.get_player(event.player_index)
  local kind = element.name:sub(#PREFIX + 1)
  if not (player and drop.ITEMS[kind]) then return end
  picker.set(player, storage.picks[player.index] ~= kind and kind or nil)
end

return picker
