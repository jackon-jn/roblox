--!strict
-- Checks which ambience bed a position gets: town, camp and cave win inside their radius, fields elsewhere.
local Zones = require(script.Parent.Zones)

return function()
	local zones: { Zones.Zone } = {
		{ kind = "town", position = Vector3.new(0, 10, 0), radius = 240 },
		{ kind = "camp", position = Vector3.new(500, 5, 0), radius = 50 },
		{ kind = "cave", position = Vector3.new(0, 30, 320), radius = 60 },
	}
	assert(Zones.pick(Vector3.new(100, 50, 100), zones) == "town", "inside the safe zone is town (height ignored)")
	assert(Zones.pick(Vector3.new(520, 5, 20), zones) == "camp", "inside a camp radius is camp")
	assert(Zones.pick(Vector3.new(0, 30, 300), zones) == "cave", "near the cave mouth is cave")
	assert(Zones.pick(Vector3.new(0, 0, 250), zones) == "town", "town edge, cave radius not reached")
	assert(Zones.pick(Vector3.new(0, 0, 270), zones) == "cave", "cave beats town where they overlap")
	assert(Zones.pick(Vector3.new(900, 0, 900), zones) == "fields", "open country is fields")
	assert(Zones.pick(Vector3.new(0, 0, 0), {}) == "fields", "no zones at all is fields")
end
