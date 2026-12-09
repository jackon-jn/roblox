--!nocheck
-- Record of the 2026-12-10 inner-band pass: run in Studio (Edit datamodel, execute_luau) in Test, not headless.
-- Smooths the last cells inside the heartland edge (r 744..768) toward a line from the r=744 height to the
-- r=776 height, only along edge segments whose step (744..776, per 8 studs) was > 6; the weight tapers to 0
-- over 16 studs along the edge. Outside |768| stays flat to r=776 (R.height already blends there).
-- Run for N (many segments) and E (s = -760); S x=-96 sits beside the Plaza and W was already <= 6, so both were skipped.
-- Not repeatable as is: only runN is kept (the N segment list was the s values with step > 6 measured by ray, 100
-- of them; E ran with badS = {-760}). A ray miss returns 0 and would pull a column to y=0: check the list first.
-- IgnoreWater is false here, so a bad segment beside the Silverrun stream (N, x 164..204) may have lowered water voxels.
-- Result: E and W <= 6 per 8 over 752..776; S one point 7.4; N still 10-13 per 8 inside (the Greyspine foot is a
-- real slope of 30+ studs that a 24-stud band cannot absorb); N outside 768..776 4.3.
local T = workspace.Terrain
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { T }
local function gh(x, z)
	local r = workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -900, 0), rp)
	return if r then r.Position.Y else 0
end
local function smooth(a, b, v)
	local t = math.clamp((v - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- name N: strip x -768..768, z -776..-744 (r = -z). Other sides swap the axes.
local function runN(badS)
	local cur, tgt = {}, {}
	local lo, hi = 1e9, -1e9
	for si = 0, 383 do
		local s = -766 + 4 * si
		local d = 1e9
		for _, b in badS do
			d = math.min(d, math.abs(s - b))
		end
		local w = 1 - smooth(0, 16, d)
		local h744, h776 = gh(s, -744), gh(s, -776)
		cur[si], tgt[si] = {}, {}
		for ri = 0, 7 do
			local r = 746 + 4 * ri
			local c = gh(s, -r)
			local L = if r <= 768 then h744 + (h776 - h744) * (r - 744) / 24 else h776
			cur[si][ri], tgt[si][ri] = c, c + (L - c) * w
			lo, hi = math.min(lo, c, tgt[si][ri]), math.max(hi, c, tgt[si][ri])
		end
	end
	local y0, y1 = math.floor((lo - 12) / 4) * 4, math.ceil((hi + 12) / 4) * 4
	local reg = Region3.new(Vector3.new(-768, y0, -776), Vector3.new(768, y1, -744))
	local mats, occs = T:ReadVoxels(reg, 4)
	for a = 1, #mats do
		for b = 1, #mats[1][1] do
			local si, ri =
				math.floor((-768 + (a - 1) * 4 + 2 + 768) / 4), math.floor((math.abs(-776 + (b - 1) * 4 + 2) - 744) / 4)
			local t, c = tgt[si] and tgt[si][ri], cur[si] and cur[si][ri]
			if t and math.abs(t - c) > 0.1 then
				local top = Enum.Material.Grass
				for y = #mats[1], 1, -1 do
					if
						occs[a][y][b] > 0
						and mats[a][y][b] ~= Enum.Material.Water
						and mats[a][y][b] ~= Enum.Material.Air
					then
						top = mats[a][y][b]
						break
					end
				end
				for y = 1, #mats[1] do
					local occ = math.clamp((t - (y0 + (y - 1) * 4)) / 4, 0, 1)
					if occ > 0 then
						if
							not (
								occs[a][y][b] > 0.5
								and mats[a][y][b] ~= Enum.Material.Water
								and mats[a][y][b] ~= Enum.Material.Air
							)
						then
							mats[a][y][b] = top
						end
						occs[a][y][b] = occ
					elseif mats[a][y][b] ~= Enum.Material.Water then
						mats[a][y][b], occs[a][y][b] = Enum.Material.Air, 0
					end
				end
			end
		end
	end
	T:WriteVoxels(reg, 4, mats, occs)
end

return runN
