--!strict
-- Headless spec for the fuse plan: blasts run from the caster's end to the far end, after the spark, in order.
local Fuse = require(script.Parent.Fuse)

return function()
	-- an L-shaped fuse, 60 studs: laid from the origin, the caster stopped at (30, 0, 30)
	local points = { Vector3.new(0, 0, 0), Vector3.new(30, 0, 0), Vector3.new(30, 0, 30) }
	local nodes, times = Fuse.plan(points, 5, 20, Fuse.STRIKE)
	assert(nodes and #nodes == 13 and #times == 13, "60 studs at 5 apart is 13 blasts")
	assert((nodes[1] - points[3]).Magnitude < 1e-3, "the first blast is at the caster's end")
	assert((nodes[13] - points[1]).Magnitude < 1e-3, "the last blast is at the far end")
	assert((nodes[7] - points[2]).Magnitude < 1e-3, "the middle blast is at the corner")
	assert(math.abs(times[1] - (Fuse.STRIKE + Fuse.HOLD)) < 1e-6, "the first blast waits for the held pose")
	local run = 0
	for index = 2, #nodes do
		run += (nodes[index] - nodes[index - 1]).Magnitude
		assert(times[index] - times[index - 1] >= Fuse.GAP - 1e-6, "dominoes are at least GAP apart")
		assert(times[index] >= Fuse.STRIKE + run / Fuse.SPARK_SPEED - 1e-6, "no blast before the spark reaches it")
	end
	-- the blast count is capped, and a longer fuse takes longer
	local long, longTimes = Fuse.plan({ Vector3.zero, Vector3.new(150, 0, 0) }, 5, 20, Fuse.STRIKE)
	assert(long and #long == 20, "capped at maxBlasts")
	assert(longTimes[20] > times[13], "a longer fuse blows for longer")
	-- sparse blasts (15 studs apart or more) wait for the spark instead of the domino gap
	local sparse, sparseTimes = Fuse.plan({ Vector3.zero, Vector3.new(150, 0, 0) }, 5, 4, 0)
	assert(sparse and math.abs(sparseTimes[4] - 150 / Fuse.SPARK_SPEED) < 1e-6, "the far blast lands with the spark")
	-- too short to blow
	assert(Fuse.plan({ Vector3.zero }, 5, 20, 0) == nil, "one point is no fuse")
	assert(Fuse.plan({ Vector3.zero, Vector3.new(0.2, 0, 0) }, 5, 20, 0) == nil, "a stub is no fuse")
end
