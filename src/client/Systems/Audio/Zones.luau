--!strict
-- Picks which ambience bed a position belongs to. Pure: the caller reads the tagged world parts and passes
-- them in as zones, so this runs headless in the spec.

export type Zone = { kind: string, position: Vector3, radius: number }

local Zones = {}

-- A camp or a cave mouth beats the town; open country is the fallback.
local PRIORITY = { "camp", "cave", "town" }
Zones.DEFAULT = "fields"

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

function Zones.pick(position: Vector3, zones: { Zone }): string
	for _, kind in PRIORITY do
		for _, zone in zones do
			if zone.kind == kind and flatDistance(position, zone.position) <= zone.radius then
				return kind
			end
		end
	end
	return Zones.DEFAULT
end

return Zones
