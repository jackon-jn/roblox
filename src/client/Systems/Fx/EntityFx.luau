--!strict
-- Dresses the server's persistent combat parts (fields, storms, cages, domes, traps, walls, summons, gates ...
-- in workspace.CombatEntities) with a low-rate look: the part's EntityKind gives the shape and its domain the
-- material. Each one gets an invisible local twin under the camera that follows it and carries the emitters;
-- on the server part only LocalTransparencyModifier is written, which stays on this client (a plain plate under
-- a storm or an aura is made fainter; a hidden trap is made fainter for everyone but its owner).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Kits = require(script.Parent.Kits)
local Pool = require(script.Parent.Pool)

local EntityFx = {}

local FOLDER_NAME = "CombatEntities"
local MAX_DRESSED = 24

-- at: where the particles appear. nil = anywhere inside the part, "point" = its centre, "surface" = on the
-- shell of a ball.
type Layer = { spec: Kits.Spec, rate: number, scale: number, at: ("point" | "surface")? }

type Feed = { emitter: ParticleEmitter, rate: number, carry: number }
-- shell: it emits from its skin, so the twin keeps the part's full size. pad: studs added round the part.
type Twin = { part: Part, feeds: { Feed }, shell: boolean, pad: Vector3 }

-- Cage ice is Glass, which hides particles behind it: its sparkle and mist sit just outside the pane.
local SEGMENT_PAD = Vector3.new(1, 1.5, 2.5)
-- These kinds are carried by their particles: the server's plain neon plate under them is made fainter.
local FAINT_PLATE = { Aura = 0.6, Storm = 0.6, Cage = 0.4 }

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
	local shared = Kits.shared
	local area = math.clamp(radius / 5, 0.6, 1.6)
	if kind == "Storm" then -- a spinning funnel over the disc
		return {
			{ spec = shared.funnel, rate = 9, scale = area, at = "point" },
			{ spec = kit.bits, rate = 8, scale = 0.9 },
			{ spec = kit.haze, rate = 3, scale = area },
		}
	elseif kind == "Aura" then -- the domain's material burning around the caster, inside a ring
		return {
			{ spec = kit.core, rate = 26, scale = 1.3 },
			{ spec = kit.bits, rate = 10, scale = 0.8 },
			{ spec = shared.beat, rate = 3, scale = radius, at = "point" },
		}
	elseif kind == "HazardLine" then -- a wall of the domain's material along the line
		return {
			{ spec = kit.core, rate = 30, scale = 1.25 },
			{ spec = kit.bits, rate = 10, scale = 0.9 },
			{ spec = kit.haze, rate = 3, scale = 1 },
		}
	elseif kind == "Cage" then -- the chilled floor inside the ring: mist and glints
		return { { spec = kit.haze, rate = 5, scale = area }, { spec = kit.bits, rate = 5, scale = 0.9 } }
	elseif kind == "Segment" then -- cage ice: 8 of these stand at once, so each one is cheap
		return { { spec = kit.bits, rate = 3, scale = 0.9 }, { spec = kit.haze, rate = 1.5, scale = 0.7 } }
	elseif kind == "Node" then -- crackling sparks
		return {
			{ spec = Kits.byDomain.Lightning.core, rate = 5, scale = 0.7, at = "point" },
			{ spec = kit.bits, rate = 8, scale = 0.6, at = "point" },
		}
	elseif kind == "Tripwire" then -- glints running along the wire
		return { { spec = shared.sheen, rate = 9, scale = 0.7 }, { spec = kit.bits, rate = 3, scale = 0.4 } }
	elseif kind == "Snare" then
		return {
			{ spec = shared.beat, rate = 1.5, scale = radius, at = "point" },
			{ spec = kit.bits, rate = 4, scale = 0.6 },
		}
	elseif kind == "Dome" then -- glints on the bubble's skin and a slow pulse inside it
		return {
			{ spec = Kits.byDomain.Light.bits, rate = 18, scale = 1.2, at = "surface" },
			{ spec = shared.dome, rate = 1.5, scale = radius * 0.8, at = "point" },
		}
	elseif kind == "OrbitStone" then
		return {
			{ spec = shared.glow, rate = 14, scale = 1, at = "point" },
			{ spec = kit.bits, rate = 3, scale = 0.5, at = "point" },
		}
	elseif kind == "Image" or kind == "Decoy" then -- a ghostly afterimage
		return { { spec = shared.ghost, rate = 6, scale = 0.9 }, { spec = kit.bits, rate = 3, scale = 0.6 } }
	elseif kind == "GrappleAnchor" then
		return {
			{ spec = shared.magnet, rate = 2.5, scale = 1, at = "point" },
			{ spec = kit.bits, rate = 5, scale = 0.6, at = "point" },
		}
	elseif kind == "Regrowth" then -- a healing patch: soft glints rising inside a slow ring
		return {
			{ spec = Kits.reaction.heal.spec, rate = 7, scale = 0.7 },
			{ spec = kit.bits, rate = 5, scale = 0.7 },
			{ spec = shared.beat, rate = 1.5, scale = radius, at = "point" },
		}
	elseif kind == "Mud" or kind == "Lane" then -- a slick surface
		return {
			{ spec = shared.sheen, rate = 7 * area, scale = 1 },
			{ spec = kit.haze, rate = 3 * area, scale = area },
		}
	elseif kind == "Field" or kind == "Cloud" or kind == "Trail" then
		return {
			{ spec = kit.haze, rate = 6 * area, scale = area * 1.3 },
			{ spec = kit.bits, rate = 7 * area, scale = 0.8 },
		}
	elseif kind == "Trap" or kind == "Anchor" then
		return { { spec = kit.bits, rate = 4, scale = 0.6 } }
	elseif kind == "Wall" then
		return { { spec = kit.bits, rate = 8, scale = 0.7 }, { spec = kit.haze, rate = 2, scale = 0.8 } }
	elseif kind == "Gate" then
		return { { spec = shared.vortex, rate = 1.5, scale = radius }, { spec = kit.bits, rate = 5, scale = 0.7 } }
	end
	-- summons and any kind added later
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
	-- a hidden trap (small, dark, see-through) gives no sign of itself to anyone but its owner
	if kind == "Trap" and part.Transparency >= 0.7 and part:GetAttribute("OwnerId") ~= Players.LocalPlayer.UserId then
		part.LocalTransparencyModifier = 0.5
		return
	end
	local color = part.Color
	local flat = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder
	local radius = math.max(part.Size.Y, part.Size.Z) / 2

	local twin = Pool.part("Entity" .. kind)
	local domain = domainOf(part, kind)
	twin:SetAttribute("Domain", domain)
	local feeds: { Feed } = {}
	for _, layer in layersFor(kind, Kits.byDomain[domain], radius) do
		local emitter = Pool.make(layer.spec, color, layer.scale)
		-- a disc lies on its side (its X axis points up), so "up" for its particles is the Right face
		emitter.EmissionDirection = if flat then Enum.NormalId.Right else Enum.NormalId.Top
		if layer.at == "point" then
			local centre = Instance.new("Attachment")
			centre.Parent = twin
			emitter.Parent = centre
		else
			local shell = layer.at == "surface"
			emitter.Shape = if shell then Enum.ParticleEmitterShape.Sphere else Enum.ParticleEmitterShape.Box
			emitter.ShapeStyle = if shell
				then Enum.ParticleEmitterShapeStyle.Surface
				else Enum.ParticleEmitterShapeStyle.Volume
			emitter.Parent = twin
		end
		table.insert(feeds, { emitter = emitter, rate = layer.rate, carry = 0 })
	end
	part.LocalTransparencyModifier = FAINT_PLATE[kind] or 0
	dressed[part] = {
		part = twin,
		feeds = feeds,
		shell = kind == "Dome",
		pad = if kind == "Segment" then SEGMENT_PAD else Vector3.zero,
	}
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
		local round = part:IsA("Part") and part.Shape ~= Enum.PartType.Block and not entry.shell
		twin.Size = if round then Vector3.new(size.X, size.Y * 0.7, size.Z * 0.7) else size + entry.pad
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
