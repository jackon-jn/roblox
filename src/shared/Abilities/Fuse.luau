--!strict
--[[
	Blazing Step's fuse going off ("Matchstrike"): the timing both sides share. The caster's heel strikes the
	match at the near end of the fuse (where the sprint stopped); a spark races the line toward the far end (where
	the sprint began) and the blasts fall after it like dominoes. The server plans the blasts with `plan` and sends
	the plan once; the client only draws it.
]]

local Fuse = {}

Fuse.STRIKE = 0.3 -- seconds from the recast to the heel strike (the skid and the turn fill them)
Fuse.HOLD = 0.2 -- seconds the strike pose is held before the first blast (also the time to step off the near end)
Fuse.GAP = 0.05 -- seconds between two dominoes
Fuse.SPARK_SPEED = 300 -- studs/s the spark runs the fuse

--[[
	The blasts of a fuse laid along `points` (in the order it was laid). Returns the blast points, nearest the
	caster first, and when each goes off in seconds after the recast (`strike` = when the spark starts: 0 for a
	fuse that burns down by itself). A blast never goes off before the spark has reached it, nor less than GAP
	after the one before it, so a longer fuse takes longer. Nil when the fuse is too short to blow.
]]
function Fuse.plan(points: { Vector3 }, spacing: number, maxBlasts: number, strike: number): ({ Vector3 }?, { number })
	local lengths: { number } = {}
	local total = 0
	for index = 2, #points do
		lengths[index] = (points[index] - points[index - 1]).Magnitude
		total += lengths[index]
	end
	if #points < 2 or total < 0.5 then
		return nil, {}
	end
	local blasts = math.clamp(math.floor(total / spacing) + 1, 2, maxBlasts)
	local nodes: { Vector3 }, times: { number } = {}, {}
	for blast = 0, blasts - 1 do
		local fromCaster = total * blast / (blasts - 1) -- studs the spark has run when it gets here
		local want = total - fromCaster -- the same spot, measured from where the fuse began
		local point = points[#points]
		for index = 2, #points do
			if want <= lengths[index] or index == #points then
				point = points[index - 1]:Lerp(points[index], math.clamp(want / math.max(lengths[index], 0.01), 0, 1))
				break
			end
			want -= lengths[index]
		end
		local sparkHere = strike + fromCaster / Fuse.SPARK_SPEED
		nodes[blast + 1] = point
		times[blast + 1] = if blast == 0 then strike + Fuse.HOLD else math.max(times[blast] + Fuse.GAP, sparkHere)
	end
	return nodes, times
end

return Fuse
