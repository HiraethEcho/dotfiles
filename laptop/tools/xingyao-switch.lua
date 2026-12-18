-- One stereo PCM, two mutually exclusive ACP ports. Leave other cards alone.
local utils = require ("common-utils")
local routes = {
  ["xingyao.speakers"] = "xingyao-speakers",
  ["xingyao.headphones"] = "xingyao-headphones",
}

local function sync_route (event)
  local source = event:get_source ()
  local metadata = source:call ("get-object-manager", "metadata"):lookup {
    Constraint { "metadata.name", "=", "default" }
  }
  local value = metadata and metadata:find (0, "default.audio.sink")
  local target = value and routes[Json.Raw (value):parse ().name]
  if not target then return end
  local card = source:call ("get-object-manager", "device"):lookup {
    Constraint { "device.name", "=", "alsa_card.pci-0000_c2_00.6" }
  }
  if not card then return end
  local output
  for p in card:iterate_params ("Route") do
    local r = utils.parseParam (p, "Route")
    if r.name == target then return end
    if r.direction == "Output" then output = r.device end
  end
  if not output then return end
  for p in card:iterate_params ("EnumRoute") do
    local r = utils.parseParam (p, "EnumRoute")
    if r.name == target then
      card:set_param ("Route", Pod.Object {
        "Spa:Pod:Object:Param:Route", "Route",
        index = r.index, device = output, save = true,
      })
      return
    end
  end
end

SimpleEventHook {
  name = "custom/xingyao-switch",
  interests = {
    EventInterest {
      Constraint { "event.type", "=", "metadata-changed" },
      Constraint { "metadata.name", "=", "default" },
      Constraint { "event.subject.key", "=", "default.audio.sink" },
    },
    EventInterest {
      Constraint { "event.type", "=", "device-params-changed" },
      Constraint { "device.name", "=", "alsa_card.pci-0000_c2_00.6" },
      Constraint { "event.subject.param-id", "=", "Route" },
    },
  },
  execute = sync_route,
}:register ()
