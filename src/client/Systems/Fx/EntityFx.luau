--!strict
-- Dresses the server's persistent combat parts (fields, trails, clouds, traps, walls, cage segments, summons,
-- decoys, gates, anchors in workspace.CombatEntities) with a low-rate aura in their domain's material. Each one gets an invisible
-- local twin under the camera that follows it and carries the emitters; the server part is never touched.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Kits = require(script.Parent.Kits)
local Pool = require(script.Parent.Pool)

local EntityFx = {}

local FOLDER_NAME = "CombatEntities"
local MAX_DRESSED = 24

type Layer = { spec: Kits.Spec, rate: number, scale: number }

type Feed = { emitter: ParticleEmitter, rate: number, carry: number }
type Twin = { part: Part, feeds: { Feed } }

local dressed: { [BasePart]: Twin } = {}
local dressedCount = 0

local domainByColor: { [string]: string } = {}
for _, domain in Domains.list do
	domainByColor[domain.color:ToHex()] = domain.id
end

-- The server sets EntityKind but no domain yet, so the domain is read back from the part's colour.
local function domainOf(part: BasePart, kind: string): string
	local attribute = part:GetAttribute("Domain")
	if type(attribute) == "string" and Kits.byDomain[attribute] then
		return attribute
	end
	-- a dash or guard decoy is pink but not exactly the Illusion colour
	return domainByColor[part.Color:ToHex()] or (if kind == "Decoy" then "Illusion" else "Basic")
end

local function layersFor(kind: string, kit: Kits.Kit, radius: number): { Layer }
	local area = math.clamp(radius / 5, 0.6, 1.6)
	if kind == "Field" or kind == "Cloud" or kind == "Trail" or kind == "Lane" or kind == "Mud" then
		return {
			{ spec = kit.haze, rate = 6 * area, scale = area * 1.3 },
			{ spec = kit.bits, rate = 7 * area, scale = 0.8 },
		}
	elseif kind == "Trap" or kind == "Anchor" then
		return { { spec = kit.bits, rate = 4, scale = 0.6 } }
	elseif kind == "Wall" or kind == "Segment" then
		return { { spec = kit.bits, rate = 8, scale = 0.7 }, { spec = kit.haze, rate = 2, scale = 0.8 } }
	elseif kind == "Gate" then
		return { { spec = Kits.shared.vortex, rate = 1.5, scale = radius }, { spec = kit.bits, rate = 5, scale = 0.7 } }
	end
	-- summons, decoys, images and any kind added later
	return { { spec = kit.core, rate = 4, scale = 0.6 }, { spec = kit.bits, rate = 5, scale = 0.6 } }
end

local function undress(part: BasePart)
	local twin = dressed[part]
	if twin then
		dressed[part] = nil
		dressedCount -= 1
		twin.part:Destroy()
	end
end

local function dress(part: Instance)
	if not part:IsA("BasePart") or dressed[part] or dressedCount >= MAX_DRESSED then
		return
	end
	local kindAttribute = part:GetAttribute("EntityKind")
	-- a part without EntityKind is the exit of a gate pair
	local kind = if type(kindAttribute) == "string" then kindAttribute else "Gate"
	local color = part.Color
	local flat = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder
	local radius = math.max(part.Size.Y, part.Size.Z) / 2

	local twin = Pool.part("Entity" .. kind)
	local domain = domainOf(part, kind)
	twin:SetAttribute("Domain", domain)
	local feeds: { Feed } = {}
	for _, layer in layersFor(kind, Kits.byDomain[domain], radius) do
		local emitter = Pool.make(layer.spec, color, layer.scale)
		emitter.Shape = Enum.ParticleEmitterShape.Box
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		-- a disc lies on its side (its X axis points up), so "up" for its particles is the Right face
		emitter.EmissionDirection = if flat then Enum.NormalId.Right else Enum.NormalId.Top
		emitter.Parent = twin
		table.insert(feeds, { emitter = emitter, rate = layer.rate, carry = 0 })
	end
	dressed[part] = { part = twin, feeds = feeds }
	dressedCount += 1
end

--[[
	Keeps every twin on its part (summons walk, clouds drift, fields grow) and feeds its emitters; call once
	per frame. Fed by hand, not by Rate: the engine thins Rate out at low graphics quality until an aura is
	a particle or two. The rates here are the whole budget (about 6 to 14 live particles per entity).
]]
function EntityFx.step(dt: number)
	for part, entry in dressed do
		local twin = entry.part
		if part.Parent == nil then
			undress(part)
			continue
		elseif twin.Parent == nil then
			undress(part) -- the camera folder was replaced: build the twin again
			dress(part)
			continue
		end
		twin.CFrame = part.CFrame
		-- a round shape emits from the square that fits inside it, so nothing appears outside the edge
		local size = part.Size
		local round = part:IsA("Part") and part.Shape ~= Enum.PartType.Block
		twin.Size = if round then Vector3.new(size.X, size.Y * 0.7, size.Z * 0.7) else size
		for _, feed in entry.feeds do
			feed.carry += feed.rate * dt
			local amount = math.floor(feed.carry)
			if amount > 0 then
				feed.carry -= amount
				feed.emitter:Emit(amount)
			end
		end
	end
end

function EntityFx.start()
	local function watch(folder: Instance)
		if folder.Name ~= FOLDER_NAME then
			return
		end
		folder.ChildAdded:Connect(function(child)
			task.defer(dress, child) -- its attributes are set just after it is parented
		end)
		folder.ChildRemoved:Connect(function(child)
			if child:IsA("BasePart") then
				undress(child)
			end
		end)
		for _, child in folder:GetChildren() do
			dress(child)
		end
	end
	workspace.ChildAdded:Connect(watch)
	for _, child in workspace:GetChildren() do
		watch(child)
	end
end

return EntityFx
