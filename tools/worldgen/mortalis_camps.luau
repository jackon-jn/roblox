--!nocheck
-- Mortalis bandit camps (2026-12-10, builder map, issue #82 item 4). Replaces P.camps() in mortalis_props.luau.
-- Run in Studio through MCP execute_luau (Edit mode, Test). Re-runnable: it clears Workspace.Map.Mortalis.BanditCamps.
-- Each camp is built around its marker (Workspace.Map.Mortalis.Markers, tag BanditCamp, attribute CampId); the markers
-- keep their tags and Radius, nothing tagged lives inside BanditCamps. Decoration is walk-through (MORTALIS.md).
-- A camp: a rough-outline palisade of uneven, leaning, sharpened logs, a gate facing the town (two tall posts, a beam,
-- a banner, two torches), a broken stretch with fallen logs, a fire off-centre with log seats and bedrolls, tents in one
-- corner, a supply corner (crate stacks, barrels), a weapon rack and a watchtower.
local M = {}

local root = workspace.Map.Mortalis
local TOWN = Vector3.new(-60, 0, 380)
local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.FilterDescendantsInstances = { workspace.Terrain }
local function gy(x, z)
	local r = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -800, 0), ground)
	return r and r.Position.Y or 30
end

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local BARK = rgb(96, 70, 48)
local PLANK = rgb(140, 104, 68)
local IRON = rgb(52, 50, 52)
local TENTS = { rgb(120, 52, 44), rgb(96, 80, 60), rgb(70, 66, 58), rgb(104, 72, 40) }

local function part(parent, name, size, cf, color, material, shape)
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Anchored = name, size, cf, true
	p.Color, p.Material = color, material or Enum.Material.Wood
	if shape then
		p.Shape = shape
	end
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
local function wedge(parent, name, size, cf, color, material)
	local p = Instance.new("WedgePart")
	p.Name, p.Size, p.CFrame, p.Anchored = name, size, cf, true
	p.Color, p.Material = color, material or Enum.Material.Wood
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	p.Parent = parent
	return p
end
local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end
local function light(p, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color, l.Range, l.Brightness, l.Shadows = color, range, brightness, false
	l.Parent = p
end
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis up

local function angDist(a, b)
	return math.abs((a - b + math.pi) % (2 * math.pi) - math.pi)
end

-- a spot on the ground at polar offset (r, a) from c, with the ground height
local function spot(c, r, a)
	local x, z = c.X + r * math.cos(a), c.Z + r * math.sin(a)
	return Vector3.new(x, gy(x, z), z)
end

local function tent(parent, base, yaw, s, color)
	local m = model(parent, "Tent")
	local cf = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	wedge(m, "Cloth", Vector3.new(9 * s, 6 * s, 4 * s), cf * CFrame.new(0, 3 * s, -2 * s), color, Enum.Material.Fabric)
	wedge(
		m,
		"Cloth",
		Vector3.new(9 * s, 6 * s, 4 * s),
		cf * CFrame.new(0, 3 * s, 2 * s) * CFrame.Angles(0, math.pi, 0),
		color,
		Enum.Material.Fabric
	)
	for _, sx in { -4.6, 4.6 } do
		part(m, "Pole", Vector3.new(0.4, 7 * s, 0.4), cf * CFrame.new(sx * s, 3.5 * s, 0), BARK)
	end
	part(m, "Rug", Vector3.new(3, 0.2, 4 * s), cf * CFrame.new(0, 0.1, 5.2 * s), rgb(84, 64, 44), Enum.Material.Fabric)
end

local function campfire(parent, base)
	local m = model(parent, "Campfire")
	for i = 0, 7 do
		local a = i / 8 * 2 * math.pi
		part(
			m,
			"Stone",
			Vector3.new(1.4, 1, 1.2),
			CFrame.new(base + Vector3.new(2.4 * math.cos(a), 0.4, 2.4 * math.sin(a))) * CFrame.Angles(0, -a, 0),
			rgb(110, 108, 104),
			Enum.Material.Slate
		)
	end
	local logs = part(
		m,
		"Log",
		Vector3.new(3.4, 0.7, 0.7),
		CFrame.new(base + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0.6, 0),
		rgb(60, 44, 32),
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	part(
		m,
		"Log",
		Vector3.new(3.4, 0.7, 0.7),
		CFrame.new(base + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, -0.6, 0),
		rgb(60, 44, 32),
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	local fire = Instance.new("Fire")
	fire.Size, fire.Heat = 4, 6
	fire.Parent = logs
	light(logs, rgb(255, 150, 70), 24, 1.6)
end

local function watchtower(parent, base, yaw)
	local m = model(parent, "Watchtower")
	local cf = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	for _, sx in { -3, 3 } do
		for _, sz in { -3, 3 } do
			part(m, "Leg", Vector3.new(1, 18, 1), cf * CFrame.new(sx, 9, sz), BARK)
		end
	end
	part(m, "Floor", Vector3.new(8.5, 0.8, 8.5), cf * CFrame.new(0, 14, 0), PLANK, Enum.Material.WoodPlanks)
	for _, r in
		{
			CFrame.new(0, 15.5, -4),
			CFrame.new(0, 15.5, 4),
			CFrame.new(-4, 15.5, 0) * CFrame.Angles(0, math.pi / 2, 0),
			CFrame.new(4, 15.5, 0) * CFrame.Angles(0, math.pi / 2, 0),
		}
	do
		part(m, "Rail", Vector3.new(8.5, 0.5, 0.4), cf * r, BARK)
	end
	wedge(m, "Roof", Vector3.new(10, 3, 5), cf * CFrame.new(0, 19.5, -2.5), rgb(110, 60, 46), Enum.Material.Fabric)
	wedge(
		m,
		"Roof",
		Vector3.new(10, 3, 5),
		cf * CFrame.new(0, 19.5, 2.5) * CFrame.Angles(0, math.pi, 0),
		rgb(110, 60, 46),
		Enum.Material.Fabric
	)
	for i = 1, 6 do -- ladder
		part(m, "Rung", Vector3.new(2, 0.3, 0.3), cf * CFrame.new(0, i * 2.2, 3.7), BARK)
	end
end

local function crate(parent, p, s, yaw)
	local c = part(
		parent,
		"Crate",
		Vector3.new(3, 3, 3) * s,
		CFrame.new(p + Vector3.new(0, 1.5 * s, 0)) * CFrame.Angles(0, yaw, 0),
		PLANK,
		Enum.Material.WoodPlanks
	)
	return c
end

local function barrel(parent, p, tipped)
	local cf = CFrame.new(p + Vector3.new(0, tipped and 1.2 or 1.6, 0))
	if tipped then
		cf = cf * CFrame.Angles(0, 0.8, 0)
	else
		cf = cf * UPRIGHT
	end
	part(parent, "Barrel", Vector3.new(3.2, 2.4, 2.4), cf, rgb(110, 78, 48), Enum.Material.Wood, Enum.PartType.Cylinder)
	for _, o in { -0.9, 0.9 } do
		part(
			parent,
			"BarrelBand",
			Vector3.new(0.2, 2.5, 2.5),
			cf * CFrame.new(o, 0, 0),
			IRON,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
end

local function torch(parent, p)
	part(parent, "TorchPost", Vector3.new(0.4, 5, 0.4), CFrame.new(p + Vector3.new(0, 2.5, 0)), BARK)
	local f = part(
		parent,
		"TorchFlame",
		Vector3.new(0.9, 1.2, 0.9),
		CFrame.new(p + Vector3.new(0, 5.4, 0)),
		rgb(255, 170, 80),
		Enum.Material.Neon
	)
	light(f, rgb(255, 150, 70), 20, 1.3)
end

local function buildCamp(folder, c, id)
	local rng = Random.new(2001 + id)
	local R = 42
	local gateA = math.atan2(TOWN.Z - c.Z, TOWN.X - c.X)
	local brokenA = gateA + rng:NextNumber(1.9, 2.5) * (if rng:NextNumber() < 0.5 then 1 else -1)
	local ph1, ph2 = rng:NextNumber(0, 6), rng:NextNumber(0, 6)
	local rot = rng:NextNumber(0, math.pi)
	-- rough outline: radius wobbles, the ring is squashed and turned
	local function outline(a)
		local r = R * (1 + 0.08 * math.sin(2 * a + ph1) + 0.05 * math.sin(3 * a + ph2))
		local x, z = r * math.cos(a), r * math.sin(a) * 0.84
		return Vector3.new(c.X + x * math.cos(rot) - z * math.sin(rot), 0, c.Z + x * math.sin(rot) + z * math.cos(rot))
	end
	local gateHalf = 0.14

	-- palisade
	local a = 0
	local logs = 0
	while a < 2 * math.pi do
		local w = rng:NextNumber(1.9, 2.7)
		local p = outline(a)
		local r = (p - c).Magnitude
		local dGate, dBroken = angDist(a, gateA), angDist(a, brokenA)
		local skip = dGate < gateHalf or (dBroken < 0.16 and rng:NextNumber() < 0.45)
		if not skip then
			local y = gy(p.X, p.Z)
			local h = rng:NextNumber(7, 11.5)
			local broken = dBroken < 0.16
			if broken then
				h = rng:NextNumber(2.5, 5)
			end
			local lean = if rng:NextNumber() < 0.18 or broken
				then rng:NextNumber(-0.3, 0.3)
				else rng:NextNumber(-0.08, 0.08)
			local toward = CFrame.lookAt(p, Vector3.new(c.X, p.Y, c.Z)) -- local Z points to the centre
			local cf = toward
				* CFrame.new(0, h / 2 - 1.2, 0)
				* CFrame.Angles(lean, rng:NextNumber(-0.2, 0.2), rng:NextNumber(-0.06, 0.06))
			cf = cf + Vector3.new(0, y - p.Y, 0)
			local tone = rng:NextNumber(-14, 14)
			local color = rgb(96 + tone, 70 + tone * 0.8, 48 + tone * 0.6)
			local log = part(folder, "Palisade", Vector3.new(w, h, w * 0.9), cf, color)
			log.Name = "Palisade"
			if not broken and rng:NextNumber() < 0.7 then
				local tip = wedge(
					folder,
					"Palisade",
					Vector3.new(w, 1.8, w * 0.9),
					cf * CFrame.new(0, h / 2 + 0.9, 0) * CFrame.Angles(0, math.pi / 2 * rng:NextInteger(0, 3), 0),
					color
				)
				tip.Name = "Palisade"
			end
			logs += 1
		end
		a += w / r * 1.02
	end
	-- fallen logs in the broken stretch
	for k = 1, 3 do
		local p = outline(brokenA + (k - 2) * 0.1)
		local pi = (Vector3.new(c.X, 0, c.Z) - p).Unit
		local base = Vector3.new(p.X + pi.X * (2 + k * 1.5), gy(p.X, p.Z) + 0.9, p.Z + pi.Z * (2 + k * 1.5))
		part(
			folder,
			"Palisade",
			Vector3.new(rng:NextNumber(7, 9), 1.8, 1.8),
			CFrame.new(base) * CFrame.Angles(0, rng:NextNumber(0, math.pi), rng:NextNumber(-0.1, 0.1)),
			rgb(88, 64, 44),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end

	-- gate: two tall posts, a beam, a banner, two torches
	local pl, pr = outline(gateA - gateHalf - 0.02), outline(gateA + gateHalf + 0.02)
	for _, p in { pl, pr } do
		local y = gy(p.X, p.Z)
		part(folder, "Palisade", Vector3.new(3, 15, 3), CFrame.new(p.X, y + 6.3, p.Z), rgb(82, 58, 40))
		part(
			folder,
			"Palisade",
			Vector3.new(3, 1.6, 3),
			CFrame.new(p.X, y + 14.1, p.Z) * CFrame.Angles(0, 0.78, 0),
			rgb(70, 50, 36)
		)
	end
	local mid = (pl + pr) / 2
	local gyMid = gy(mid.X, mid.Z)
	local beamLen = (pl - pr).Magnitude
	part(
		folder,
		"GateBeam",
		Vector3.new(1.3, 1.3, beamLen),
		CFrame.lookAt(Vector3.new(mid.X, gyMid + 11, mid.Z), Vector3.new(pl.X, gyMid + 11, pl.Z)),
		rgb(76, 54, 38)
	)
	local out = (Vector3.new(mid.X, 0, mid.Z) - Vector3.new(c.X, 0, c.Z)).Unit
	for _, p in { pl, pr } do
		torch(folder, Vector3.new(p.X + out.X * 2.5, gy(p.X, p.Z), p.Z + out.Z * 2.5))
	end
	local bm = model(folder, "Banner")
	local bp = Vector3.new(pl.X + out.X * 3, gy(pl.X, pl.Z), pl.Z + out.Z * 3)
	part(bm, "Pole", Vector3.new(0.5, 17, 0.5), CFrame.new(bp + Vector3.new(0, 8.5, 0)), BARK)
	part(
		bm,
		"Cloth",
		Vector3.new(0.2, 7, 3.8),
		CFrame.lookAt(bp + Vector3.new(0, 12.5, 0) + out * 0.1, bp + Vector3.new(0, 12.5, 0) + out)
			* CFrame.Angles(0, math.pi / 2, 0)
			* CFrame.new(1.9, 0, 0),
		rgb(140, 34, 34),
		Enum.Material.Fabric
	)

	-- fire off-centre, seats and bedrolls around it
	local fp = spot(c, 9, gateA + 1.25)
	campfire(folder, fp)
	for k = 0, 2 do
		local ba = k * 2.1 + 0.4
		local sp = fp + Vector3.new(math.cos(ba) * 6, 0.55, math.sin(ba) * 6)
		part(
			folder,
			"Seat",
			Vector3.new(6, 1.1, 1.1),
			CFrame.lookAt(sp, fp + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, math.pi / 2, 0),
			rgb(78, 58, 42),
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
	end
	for k = 0, 2 do
		local ba = 2.9 + k * 0.55
		local bp2 = fp + Vector3.new(math.cos(ba) * 10, 0, math.sin(ba) * 10)
		local cf = CFrame.lookAt(
			Vector3.new(bp2.X, gy(bp2.X, bp2.Z) + 0.3, bp2.Z),
			Vector3.new(fp.X, gy(bp2.X, bp2.Z) + 0.3, fp.Z)
		)
		part(folder, "Bedroll", Vector3.new(2.3, 0.6, 5.6), cf, TENTS[(k % 3) + 1], Enum.Material.Fabric)
		part(
			folder,
			"Pillow",
			Vector3.new(1.8, 0.5, 1.2),
			cf * CFrame.new(0, 0.5, 2.2),
			rgb(180, 168, 140),
			Enum.Material.Fabric
		)
	end

	-- tents in one corner, not evenly spaced
	local tcA = gateA + math.pi * 0.72
	local tc = spot(c, 24, tcA)
	for k, o in { Vector2.new(-9, -2), Vector2.new(5, -8), Vector2.new(8, 8) } do
		local p = Vector3.new(tc.X + o.X, 0, tc.Z + o.Y)
		tent(
			folder,
			Vector3.new(p.X, gy(p.X, p.Z), p.Z),
			tcA + rng:NextNumber(-0.7, 0.7),
			rng:NextNumber(0.85, 1.15),
			TENTS[k]
		)
	end

	-- supply corner: stacked crates and barrels
	local sa = gateA - 1.35
	local sc = spot(c, 27, sa)
	local yaw = sa + 0.3
	for k = 0, 2 do
		local p = sc + Vector3.new(math.cos(sa + 1.57) * k * 3.4, 0, math.sin(sa + 1.57) * k * 3.4)
		crate(folder, p, 1, yaw + rng:NextNumber(-0.1, 0.1))
		if k < 2 then
			crate(folder, p + Vector3.new(0, 3, 0), 1, yaw + rng:NextNumber(-0.2, 0.2))
		end
		if k == 0 then
			crate(folder, p + Vector3.new(0, 6, 0), 0.85, yaw + 0.3)
		end
	end
	for k = 0, 2 do
		barrel(
			folder,
			sc + Vector3.new(math.cos(sa - 1.57) * (4 + k * 2.8), 0, math.sin(sa - 1.57) * (4 + k * 2.8)),
			false
		)
	end
	barrel(folder, sc + Vector3.new(math.cos(sa) * -5, 0, math.sin(sa) * -5), true)

	-- weapon rack inside the gate: two posts, a bar, spears and swords leaning on it
	local rp = spot(c, R - 11, gateA + 0.42)
	local rcf = CFrame.lookAt(rp, Vector3.new(c.X, rp.Y, c.Z))
	for _, sx in { -3, 3 } do
		part(folder, "RackPost", Vector3.new(0.6, 6, 0.6), rcf * CFrame.new(sx, 3, 0), BARK)
	end
	part(folder, "RackBar", Vector3.new(6.6, 0.5, 0.5), rcf * CFrame.new(0, 4.4, 0), BARK)
	part(folder, "RackBar", Vector3.new(6.6, 0.5, 0.5), rcf * CFrame.new(0, 1.8, 0), BARK)
	for k = -2, 2 do
		local lean = CFrame.new(k * 1.1, 3.4, 0.5) * CFrame.Angles(-0.22, 0, 0)
		part(folder, "Spear", Vector3.new(0.2, 7.2, 0.2), rcf * lean, rgb(110, 84, 58))
		part(
			folder,
			"SpearHead",
			Vector3.new(0.5, 1, 0.12),
			rcf * lean * CFrame.new(0, 4, 0),
			rgb(150, 150, 156),
			Enum.Material.Metal
		)
	end

	-- watchtower on the side away from the gate
	local tp = spot(c, 31, gateA - 2.1)
	watchtower(folder, tp, rng:NextNumber(0, 1))
	return logs
end

function M.run()
	local camps = root.BanditCamps
	camps:ClearAllChildren()
	local report = {}
	for _, marker in root.Markers:GetChildren() do
		local id = marker:GetAttribute("CampId")
		if id and marker:HasTag("BanditCamp") then
			local f = Instance.new("Folder")
			f.Name = "Camp" .. id
			f.Parent = camps
			table.insert(report, "Camp" .. id .. " logs " .. buildCamp(f, marker.Position, id))
			task.wait()
		end
	end
	return table.concat(report, "; ")
end

return M
