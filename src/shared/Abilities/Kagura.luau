--!strict
--[[
	Kagura Wheel (Fire.FlameSweep): the clock and the geometry the server and every client share. The heel draws
	a ring round the caster, then the ring blooms petal by petal: `petals` petals light one after another,
	clockwise seen from above, the first one straight ahead of the caster. The server hits an enemy when the petal
	on its side lights (Combat/Mechanics/Melee); the client draws it (Fx/Showpieces/KaguraWheel).
]]

local Kagura = {}

Kagura.petals = 12
Kagura.bloom = 0.25 -- seconds after the release the first petal lights (the heel sweep draws the ring until then)
Kagura.step = 0.024 -- seconds between two petals

local FLAT = Vector3.new(1, 0, 1)

-- Seconds after the release that petal `petal` (1..petals) lights.
function Kagura.lightsAt(petal: number): number
	return Kagura.bloom + (petal - 1) * Kagura.step
end

-- The flat unit direction from the middle of the ring to petal `petal` (fractions allowed: the brush stroke).
function Kagura.direction(look: Vector3, petal: number): Vector3
	local angle = (petal - 1) * 2 * math.pi / Kagura.petals
	local right = look:Cross(Vector3.yAxis)
	return look * math.cos(angle) + right * math.sin(angle)
end

-- Which petal (1..petals) covers `position`; a point at the very middle counts as the first.
function Kagura.petalOf(origin: Vector3, look: Vector3, position: Vector3): number
	local offset = (position - origin) * FLAT
	if offset.Magnitude < 0.5 then
		return 1
	end
	local right = look:Cross(Vector3.yAxis)
	local angle = math.atan2(offset:Dot(right), offset:Dot(look)) % (2 * math.pi)
	return math.floor(angle / (2 * math.pi / Kagura.petals) + 0.5) % Kagura.petals + 1
end

return Kagura
