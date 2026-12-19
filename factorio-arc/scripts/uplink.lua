-- Command uplinks: each powered uplink raises its force's bot cap.
-- storage.uplinks[unit_number] = LuaEntity

local uplink = {}

uplink.NAME = "arc-command-uplink"

function uplink.init()
  storage.uplinks = storage.uplinks or {}
end

function uplink.add(entity)
  storage.uplinks[entity.unit_number] = entity
  script.register_on_object_destroyed(entity)
end

-- Rebuild the registry from the map (mod added to a save, or updated).
function uplink.rescan()
  storage.uplinks = {}
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered{name = uplink.NAME}) do
      uplink.add(entity)
    end
  end
end

function uplink.on_built(event)
  local entity = event.entity
  if entity and entity.valid and entity.name == uplink.NAME then uplink.add(entity) end
end

function uplink.on_object_destroyed(event)
  if event.useful_id then storage.uplinks[event.useful_id] = nil end
end

-- Uplinks of this force that have power right now.
function uplink.powered(force)
  local n = 0
  for id, entity in pairs(storage.uplinks) do
    if not entity.valid then
      storage.uplinks[id] = nil
    elseif entity.force == force and entity.energy > 0 then
      n = n + 1
    end
  end
  return n
end

uplink.BUILT_FILTER = {{filter = "name", name = uplink.NAME}}

return uplink
