--!strict
-- Ground damage: a crater rim of rocks that punch up out of the floor and sink away, rocks flung through the air,
-- and flat marks on the ground (scorch, cracks). Rocks take the colour and material of the floor they come from.
-- Pooled local parts under the camera, moved here each frame (no physics). Local and cosmetic only.

local Pool = require(script.Parent.Pool)
local Quality = require(script.Parent.Quality)
local Space = require(script.Parent.Space)

local Debris = {}

local MAX_ROCKS = 72
local MAX_MARKS = 10
local GRAVITY = 70 -- studs per second squared on flung rocks
local RISE = 0.12 -- seconds a rim rock takes to punch up
local SINK = 1.2 -- seconds a rock takes to sink or shrink away
local MARK_FADE = 1 -- seconds a mark takes to fade at the end of its life

type Rock = {
	part: Part,
	age: number,
	life: number, -- total seconds, including the sink at the end
	from: CFrame, -- rim rocks: buried pose
	to: CFrame, -- rim rocks: raised pose
	velocity: Vector3?, -- flung rocks: current velocity (nil = rim rock)
	spin: Vector3,
	size: Vector3,
}
type Mark = { part: Part, decal: Decal, age: number, life: number, alpha: number }

local freeRocks: { Part } = {}
local rocks: { Rock } = {}
local freeMarks: { Part } = {}
local marks: { Mark } = {}

type Floor = Space.Floor

local function takeRock(): Part?
	if #rocks >= MAX_ROCKS then
		return nil
	end
	local folder = Pool.folder()
	local pooled = table.remove(freeRocks)
	if pooled and pooled.Parent == folder then
		return pooled
	end
	local part = Pool.part("Rock")
	part.CastShadow = false
	return part
end

-- Torn ground reads as rock, never as a plastic toy brick: a plastic floor gives slate, and no face shows studs.
local PLASTIC = { [Enum.Material.Plastic] = true, [Enum.Material.SmoothPlastic] = true }
local function dress(part: Part, floor: Floor, size: Vector3)
	part.Size = size
	part.Color = floor.color:Lerp(Color3.new(), math.random() * 0.25)
	part.Material = if PLASTIC[floor.material] then Enum.Material.Slate else floor.material
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.FrontSurface, part.BackSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.LeftSurface, part.RightSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Transparency = 0
end

local function randomTurn(): CFrame
	return CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
end

--[[
	A crater: `amount` rocks (scaled by device quality) punch up in a ring of `radius` studs, tilted outward, stay
	`linger` seconds and sink back into the floor.
]]
function Debris.crater(floor: Floor, radius: number, amount: number, linger: number)
	local count = Quality.count(amount)
	local turn = math.random() * math.pi * 2
	for index = 1, count do
		local part = takeRock()
		if part == nil then
			return
		end
		local angle = turn + index / count * math.pi * 2 + (math.random() - 0.5) * 0.4
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local big = radius * (0.18 + math.random() * 0.14)
		local size = Vector3.new(big * (0.8 + math.random() * 0.5), big * (1 + math.random() * 0.6), big)
		local at = floor.position + out * radius * (0.75 + math.random() * 0.3)
		-- tilted away from the centre, as if the blast pushed the ground up and out
		local raised = CFrame.lookAlong(at, out) * CFrame.Angles(-math.rad(25 + math.random() * 30), 0, 0)
		dress(part, floor, size)
		table.insert(rocks, {
			part = part,
			age = 0,
			life = linger + SINK,
			from = raised - Vector3.new(0, size.Y, 0),
			to = raised + Vector3.new(0, size.Y * 0.2, 0),
			spin = Vector3.zero,
			size = size,
		})
	end
end

--[[
	Ground slabs torn up in a ring: wide flat plates of the floor, tilted steeply out from the centre and half
	buried, as if the ground split and heaved (the big-move look). Held `linger` seconds, then they sink.
]]
function Debris.slabs(floor: Floor, radius: number, amount: number, linger: number)
	local count = Quality.count(amount)
	local turn = math.random() * math.pi * 2
	for index = 1, count do
		local part = takeRock()
		if part == nil then
			return
		end
		local angle = turn + index / count * math.pi * 2 + (math.random() - 0.5) * 0.3
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local wide = radius * (0.35 + math.random() * 0.2)
		local size = Vector3.new(wide, 0.8 + radius * 0.06, wide * (0.6 + math.random() * 0.4))
		local at = floor.position + out * radius * (0.6 + math.random() * 0.35)
		local raised = CFrame.lookAlong(at, out)
			* CFrame.Angles(math.rad(35 + math.random() * 30), 0, math.rad((math.random() - 0.5) * 20))
		dress(part, floor, size)
		table.insert(rocks, {
			part = part,
			age = 0,
			life = linger + SINK,
			from = raised - Vector3.new(0, wide * 0.6, 0),
			to = raised + Vector3.new(0, wide * 0.1, 0),
			spin = Vector3.zero,
			size = size,
		})
	end
end

-- Rocks thrown up and out from the floor point at up to `speed` studs per second; they fall, then shrink away.
function Debris.fling(floor: Floor, amount: number, speed: number, scale: number)
	for _ = 1, Quality.count(amount) do
		local part = takeRock()
		if part == nil then
			return
		end
		local big = scale * (0.4 + math.random() * 0.6)
		local size = Vector3.new(big, big * (0.7 + math.random() * 0.5), big)
		local angle = math.random() * math.pi * 2
		local velocity = Vector3.new(math.cos(angle), 0, math.sin(angle)) * speed * (0.3 + math.random() * 0.5)
			+ Vector3.new(0, speed * (0.7 + math.random() * 0.5), 0)
		dress(part, floor, size)
		local start = CFrame.new(floor.position + Vector3.new(0, big, 0)) * randomTurn()
		table.insert(rocks, {
			part = part,
			age = 0,
			life = 0.9 + math.random() * 0.4 + SINK,
			from = start,
			to = start,
			velocity = velocity,
			spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 18,
			size = size,
		})
	end
end

--[[
	A flat mark on the floor (scorch, cracks) `size` studs across, held `life` seconds and faded out at the end.
	`alpha` is its transparency while it shows; a glowing mark (cracks) can be coloured.
]]
function Debris.mark(floor: Floor, texture: string, size: number, life: number, color: Color3?, alpha: number?)
	while #marks >= MAX_MARKS do
		local oldest = table.remove(marks, 1) :: Mark -- the oldest gives way at once
		oldest.decal.Transparency = 1
		table.insert(freeMarks, oldest.part)
	end
	local folder = Pool.folder()
	local part = table.remove(freeMarks)
	local decal: Decal
	if part and part.Parent == folder then
		decal = part:FindFirstChildOfClass("Decal") :: Decal
	else
		part = Pool.part("Mark")
		decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Parent = part
	end
	local mark = part :: Part
	mark.Size = Vector3.new(size, 0.05, size)
	-- lying on the floor, turned at random so repeated marks do not line up
	mark.CFrame = Space.facing(floor.position + floor.normal * 0.06, floor.normal)
		* CFrame.Angles(0, math.random() * math.pi * 2, 0)
	decal.Texture = texture
	decal.Color3 = color or Color3.new(1, 1, 1)
	decal.Transparency = alpha or 0
	table.insert(marks, { part = mark, decal = decal, age = 0, life = life, alpha = alpha or 0 })
end

local function stepRock(rock: Rock, dt: number): boolean
	rock.age += dt
	local part = rock.part
	if rock.age >= rock.life or part.Parent == nil then
		return false
	end
	local sinking = math.clamp((rock.age - (rock.life - SINK)) / SINK, 0, 1)
	if rock.velocity then
		local velocity = rock.velocity :: Vector3
		velocity -= Vector3.new(0, GRAVITY * dt, 0)
		rock.velocity = velocity
		local spin = rock.spin * dt
		rock.from = (rock.from + velocity * dt) * CFrame.Angles(spin.X, spin.Y, spin.Z)
		part.CFrame = rock.from
		part.Size = rock.size * (1 - sinking)
	else
		local rise = math.clamp(rock.age / RISE, 0, 1)
		local pose = rock.from:Lerp(rock.to, 1 - (1 - rise) ^ 3)
		part.CFrame = pose - Vector3.new(0, rock.size.Y * 1.2 * sinking, 0)
	end
	return true
end

function Debris.step(dt: number)
	for index = #rocks, 1, -1 do
		local rock = rocks[index]
		if not stepRock(rock, dt) then
			table.remove(rocks, index)
			rock.part.Transparency = 1
			table.insert(freeRocks, rock.part)
		end
	end
	for index = #marks, 1, -1 do
		local mark = marks[index]
		mark.age += dt
		if mark.age >= mark.life or mark.part.Parent == nil then
			table.remove(marks, index)
			mark.decal.Transparency = 1
			table.insert(freeMarks, mark.part)
		else
			local fade = math.clamp((mark.age - (mark.life - MARK_FADE)) / MARK_FADE, 0, 1)
			mark.decal.Transparency = mark.alpha + (1 - mark.alpha) * fade
		end
	end
end

return Debris
