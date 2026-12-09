--!strict
-- Headless spec for Kagura (`lune run test`): petals run clockwise from straight ahead, and every enemy round
-- the ring is hit by exactly the petal that points at it.
local Kagura = require(script.Parent.Kagura)

return function()
	local origin = Vector3.new(5, 3, -7)
	local look = Vector3.new(0, 0, -1) -- facing -Z: right is +X
	assert(Kagura.petalOf(origin, look, origin + Vector3.new(0, 0, -8)) == 1, "straight ahead is petal 1")
	assert(Kagura.petalOf(origin, look, origin + Vector3.new(8, 0, 0)) == 4, "to the right is petal 4 (clockwise)")
	assert(Kagura.petalOf(origin, look, origin + Vector3.new(0, 0, 8)) == 7, "behind is petal 7")
	assert(Kagura.petalOf(origin, look, origin + Vector3.new(-8, 0, 0)) == 10, "to the left is petal 10")
	assert(Kagura.petalOf(origin, look, origin + Vector3.new(0, 9, 0.1)) == 1, "the middle counts as petal 1")
	assert(Kagura.petalOf(origin, look, origin + Vector3.new(-1, 4, -8)) == 1, "just left of ahead rounds to 1")

	-- each petal's own direction maps back to that petal, whatever way the caster faces
	for _, facing in { look, Vector3.new(1, 0, 0), Vector3.new(0.6, 0, 0.8) } do
		for petal = 1, Kagura.petals do
			local at = origin + Kagura.direction(facing, petal) * 6
			assert(Kagura.petalOf(origin, facing, at) == petal, `petal {petal} points at itself`)
		end
	end

	-- the petals light in order, the last one after the first
	assert(Kagura.lightsAt(1) == Kagura.bloom, "the first petal lights at the bloom")
	assert(Kagura.lightsAt(Kagura.petals) > Kagura.lightsAt(1), "the ring takes time to bloom")
end
