--!strict
-- Headless spec for Wire Reaper's paths (`lune run test`): the dragged body never overlaps the caster, it is buried
-- in the far wall at the slam, and every facing along both paths stays valid (no NaN, look never along up).
local Choreo = require(script.Parent.Choreo)

return function()
	local geo: Choreo.Geometry = {
		caster = Vector3.new(0, 3, 0),
		target = Vector3.new(0, 3, -10),
		forward = Vector3.new(0, 0, -1),
		ground = 0,
		wallFar = Vector3.new(0, 0, -42),
	}
	local R = Choreo.REAPER
	local caster = Choreo.reaperCaster(geo)
	local victim = Choreo.reaperVictim(geo)
	local flat = Vector3.new(1, 0, 1)

	local closest = math.huge
	for time = R.dragFrom + 0.2, R.release, 0.02 do
		local a = Choreo.sample(caster, time).Position * flat
		local b = Choreo.sample(victim, time).Position * flat
		closest = math.min(closest, (a - b).Magnitude)
	end
	assert(closest > 2.2, `the dragged body stays clear of the caster (closest {closest})`)

	local hit = Choreo.sample(victim, R.slam).Position
	assert(math.abs(hit.Z - -41) < 0.6, `the body is buried in the far wall at the slam (z {hit.Z})`)

	for time = 0, R.ends, 0.01 do
		for _, path in { caster, victim } do
			local frame = Choreo.sample(path, time)
			local look, up = frame.LookVector, frame.UpVector
			assert(look == look and up == up, `facing is a number at {time}`)
			assert(math.abs(look:Dot(up)) < 0.01, `look and up stay square at {time}`)
		end
	end
end
