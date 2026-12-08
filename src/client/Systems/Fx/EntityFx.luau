--!strict
-- Dresses the server's persistent combat parts (fields, storms, cages, domes, traps, walls, summons, gates ...
-- in workspace.CombatEntities): the part's EntityKind gives the shape and its domain the material. Each one gets
-- a local twin under the camera that follows it and carries the look: emitters (a rune seal or a soft pool on the
-- ground, flames, haze), and for a summon a small figure built from a few local parts. The server's plain neon
-- plate or block is made nearly invisible on this client. On the server part only LocalTransparencyModifier is
-- written, which stays on this client (a hidden trap is made fainter for everyone but its owner).
-- The emitters run on their own Rate: they are decoration, so the engine may thin them out on a weak phone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Domains = require(ReplicatedStorage.Shared.Abilities.Domains)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)
local Debris = require(script.Parent.Debris)
local Figures = require(script.Parent.Figures)
local Kits = require(script.Parent.Kits)
local MoveBook = require(script.Parent.MoveBook)
local Moves = require(script.Parent.Moves)
local Pool = require(script.Parent.Pool)
local Rigs = require(script.Parent.Rigs)
local Sfx = require(script.Parent.Sfx)
local Space = require(script.Parent.Space)
local Signatures = require(script.Parent.Signatures)
local T = require(script.Parent.Textures)

local EntityFx = {}

local FOLDER_NAME = "CombatEntities"
local MAX_DRESSED = 24
local MAX_ALIVE = 70 -- particles alive on one entity
local RICH = 2.2 -- particle rate multiplier on the PC and iPad budget (thinned by MAX_ALIVE)
local ORBIT_SPEED = 3 -- radians per second
local SUMMON_NOTE = 3 -- seconds a noted summon cast waits for its part
local FRESH = 0.6 -- seconds after its birth a field still counts as new (its intro plays)
local EMERGE = 1.1 -- seconds a melee summon takes to climb out of the ground (the server's wake time)
local RIG_FOLLOW = 14 -- how fast a summon body catches up with its server part (per second)
local RIG_SCALE = 1.35 -- a summoned warrior stands a head taller than its summoner

type Layer = Signatures.Layer

type Twin = {
	part: Part,
	kind: string,
	flat: boolean, -- the part is a disc lying on the ground: the twin stands upright on it
	shell: boolean, -- it emits from its skin, so the twin keeps the part's full size
	pad: Vector3, -- studs added round the part
	rim: { Attachment }, -- these jump round the disc's edge
	figure: Figures.Figure?, -- a summon's body
	rig: { model: Model, root: BasePart, born: number, placed: number, scale: number }?, -- a jointed body (Rigs)
	owner: number?, -- orbit stones: whose they are
}

-- Cage ice is Glass, which hides particles behind it: its sparkle and mist sit just outside the pane.
local SEGMENT_PAD = Vector3.new(1, 1.5, 2.5)
-- The look is carried by the twin: the server's plain plate under it is made this much fainter (1 = hidden).
local FAINT_PLATE: { [string]: number } = {
	Field = 0.9,
	Trail = 0.9,
	HazardLine = 0.93,
	Aura = 0.93,
	Storm = 0.9,
	Cage = 0.85,
	Regrowth = 0.85,
	Mud = 0.7,
	Lane = 0.7,
	Cloud = 0.6,
	Summon = 1,
	OrbitStone = 1,
}
local LIQUID = { Water = true, Poison = true, Blood = true }

local dressed: { [BasePart]: Twin } = {}
local dressedCount = 0
local orbits: { [number]: { BasePart } } = {} -- the orbit stones each player has left, by UserId
local summonNotes: { [number]: { kind: string, at: number } } = {}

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

local function layersFor(kind: string, kit: Kits.Kit, radius: number, domain: string): { Layer }
	local shared = Kits.shared
	local area = math.clamp(radius / 5, 0.6, 1.6)
	if kind == "Storm" then -- a spinning funnel over the disc, walled by streaks that shoot up from its rim
		return {
			{ spec = shared.funnel, rate = 10, scale = area, at = "point" },
			{ spec = shared.updraft, rate = 12, scale = area, at = "rim" },
			{ spec = kit.bits, rate = 6, scale = 0.9 },
		}
	elseif kind == "Aura" then -- a ring of the domain's material burning round the caster, on a rune seal
		return {
			{ spec = shared.seal, rate = 1.25, scale = radius, at = "point" },
			{ spec = kit.core, rate = 16, scale = 1.5, at = "rim" },
			{ spec = kit.bits, rate = 5, scale = 0.8 },
		}
	elseif kind == "HazardLine" then -- a wall of the domain's material along the line
		return {
			{ spec = kit.core, rate = 14, scale = 1.7 },
			{ spec = shared.blaze, rate = 5, scale = 1 },
			{ spec = kit.bits, rate = 5, scale = 0.9 },
		}
	elseif kind == "Cage" then -- the chilled floor inside the ring: a seal, mist and glints
		return {
			{ spec = shared.seal, rate = 1.25, scale = radius, at = "point" },
			{ spec = kit.haze, rate = 3, scale = area },
			{ spec = kit.bits, rate = 4, scale = 0.9 },
		}
	elseif kind == "Segment" then -- cage ice: 8 of these stand at once, so each one is cheap
		return { { spec = kit.bits, rate = 2, scale = 0.9 }, { spec = kit.haze, rate = 1, scale = 0.7 } }
	elseif kind == "Node" then -- crackling sparks
		return {
			{ spec = Kits.byDomain.Lightning.core, rate = 4, scale = 0.7, at = "point" },
			{ spec = kit.bits, rate = 5, scale = 0.6, at = "point" },
		}
	elseif kind == "Tripwire" then -- glints running along the wire
		return { { spec = shared.sheen, rate = 6, scale = 0.7 }, { spec = kit.bits, rate = 2, scale = 0.4 } }
	elseif kind == "Snare" then
		return {
			{ spec = shared.beat, rate = 1.5, scale = radius, at = "point" },
			{ spec = kit.bits, rate = 3, scale = 0.6 },
		}
	elseif kind == "Dome" then -- glints on the bubble's skin and a slow pulse inside it
		return {
			{ spec = Kits.byDomain.Light.bits, rate = 12, scale = 1.2, at = "surface" },
			{ spec = shared.dome, rate = 1.5, scale = radius * 0.8, at = "point" },
		}
	elseif kind == "OrbitStone" then
		return {
			{ spec = shared.glow, rate = 10, scale = 1, at = "point" },
			{ spec = kit.bits, rate = 2, scale = 0.5, at = "point" },
		}
	elseif kind == "Image" or kind == "Decoy" then -- a ghostly afterimage
		return { { spec = shared.ghost, rate = 4, scale = 0.9 }, { spec = kit.bits, rate = 2, scale = 0.6 } }
	elseif kind == "GrappleAnchor" then
		return {
			{ spec = shared.magnet, rate = 2.5, scale = 1, at = "point" },
			{ spec = kit.bits, rate = 4, scale = 0.6, at = "point" },
		}
	elseif kind == "Regrowth" then -- a healing patch: soft glints rising from a rune seal
		return {
			{ spec = shared.seal, rate = 1.25, scale = radius, at = "point" },
			{ spec = Kits.reaction.heal.spec, rate = 4, scale = 0.7 },
			{ spec = kit.bits, rate = 3, scale = 0.7 },
		}
	elseif kind == "Mud" or kind == "Lane" then -- a slick surface
		return {
			{ spec = shared.sheen, rate = 5 * area, scale = 1 },
			{ spec = kit.haze, rate = 2 * area, scale = area },
		}
	elseif kind == "Field" or kind == "Trail" then
		-- a soft pool of the domain's colour; a liquid one is glossy (glints on its surface), any other hazy
		return {
			{ spec = shared.pool, rate = 1.25, scale = radius, at = "point" },
			if LIQUID[domain]
				then { spec = shared.sheen, rate = 5 * area, scale = 1.1 }
				else { spec = kit.haze, rate = 3 * area, scale = area * 1.3 },
			{ spec = if LIQUID[domain] then kit.core else kit.bits, rate = 4 * area, scale = 0.8 },
		}
	elseif kind == "Cloud" then
		return {
			{ spec = kit.haze, rate = 4 * area, scale = area * 1.3 },
			{ spec = kit.bits, rate = 4 * area, scale = 0.8 },
		}
	elseif kind == "Trap" or kind == "Anchor" then
		return { { spec = kit.bits, rate = 4, scale = 0.6 } }
	elseif kind == "Wall" then
		return { { spec = kit.bits, rate = 5, scale = 0.7 }, { spec = kit.haze, rate = 1.5, scale = 0.8 } }
	elseif kind == "Gate" then
		return { { spec = shared.vortex, rate = 1.5, scale = radius }, { spec = kit.bits, rate = 4, scale = 0.7 } }
	end
	-- summons (the figure is the look) and any kind added later
	return { { spec = kit.bits, rate = 3, scale = 0.6 } }
end

-- A seal or pool is one or two long-lived particles: PC gets no more of those, only more of the lively layers.
local function rateOf(layer: Layer): number
	return if layer.spec.locked then layer.rate else layer.rate * RICH
end

-- A wall of fire stands on a strip of light along its line (the one Beam an entity may have).
local function groundStrip(twin: Part, part: BasePart, color: Color3)
	local half = part.Size.X / 2
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	-- flat on the ground: a beam's width runs along its attachments' Y axis, here across the line
	local low = -part.Size.Y / 2 + 0.1
	a0.CFrame = CFrame.fromMatrix(Vector3.new(-half, low, 0), Vector3.yAxis, Vector3.zAxis)
	a1.CFrame = CFrame.fromMatrix(Vector3.new(half, low, 0), Vector3.yAxis, Vector3.zAxis)
	local beam = Instance.new("Beam")
	beam.Attachment0, beam.Attachment1 = a0, a1
	beam.FaceCamera = false
	beam.Texture = T.ray
	beam.TextureMode = Enum.TextureMode.Wrap
	beam.TextureLength = 7
	beam.TextureSpeed = 0.6
	beam.Width0, beam.Width1 = part.Size.Z * 2.2, part.Size.Z * 2.2
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = 0.6
	beam.LightInfluence = 0
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.12, 0.25),
		NumberSequenceKeypoint.new(0.88, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	a0.Parent, a1.Parent, beam.Parent = twin, twin, twin
end

-- Which body a summon gets. The server part only says block or ball, so the technique that was just cast by its
-- owner (EntityFx.noteSummon) decides; without one (joined late), the shape and the domain do.
local function figureKind(part: BasePart, domain: string): string
	local owner = part:GetAttribute("OwnerId")
	local note = if type(owner) == "number" then summonNotes[owner] else nil
	local summon = if note and os.clock() - note.at < SUMMON_NOTE then note.kind else nil
	if summon == nil then
		local block = part:IsA("Part") and part.Shape == Enum.PartType.Block
		summon = if block
			then "Melee"
			elseif domain == "Nature" then "Plant"
			elseif domain == "Construct" then "Turret"
			else "Ranged"
	end
	if summon == "Melee" then
		return if domain == "Undead" then "Skeleton" else "Golem"
	elseif summon == "Plant" or summon == "Turret" then
		return summon
	end
	return "Drone"
end

local function undress(part: BasePart)
	local twin = dressed[part]
	if twin then
		dressed[part] = nil
		dressedCount -= 1
		twin.part:Destroy()
		local stones = if twin.owner then orbits[twin.owner] else nil
		local index = if stones then table.find(stones, part) else nil
		if stones and index then
			table.remove(stones, index)
		end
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
	-- a technique's signature may dress its own field (and play an intro); otherwise the kind's generic look
	local techniqueId = part:GetAttribute("Technique")
	local signature = if type(techniqueId) == "string" then Signatures.byTechnique[techniqueId] else nil
	local own: { Layer }? = nil
	if signature and signature.entity then
		local born = part:GetAttribute("Born")
		local fresh = type(born) == "number" and workspace:GetServerTimeNow() - born < FRESH
		local ok, result = pcall(signature.entity, twin, part, color, kind, fresh)
		if ok then
			own = result
		else
			warn(`[Fx] signature for {techniqueId} failed: {result}`)
		end
	end
	local layers = own or layersFor(kind, Kits.byDomain[domain], radius, domain)
	local alive = 0
	for _, layer in layers do
		alive += rateOf(layer) * layer.spec.life[2]
	end
	local thin = math.min(1, MAX_ALIVE / alive)
	local rim: { Attachment } = {}
	for _, layer in layers do
		local emitter = Pool.make(layer.spec, color, layer.scale)
		emitter.Rate = rateOf(layer) * thin
		if layer.at == "point" or layer.at == "rim" then
			local anchor = Instance.new("Attachment")
			anchor.Parent = twin
			emitter.Parent = anchor
			if layer.at == "rim" then
				table.insert(rim, anchor)
			end
		else
			local shell = layer.at == "surface"
			emitter.Shape = if shell
				then Enum.ParticleEmitterShape.Sphere
				elseif flat then Enum.ParticleEmitterShape.Disc
				else Enum.ParticleEmitterShape.Box
			emitter.ShapeStyle = if shell
				then Enum.ParticleEmitterShapeStyle.Surface
				else Enum.ParticleEmitterShapeStyle.Volume
			emitter.Parent = twin
		end
		emitter.Enabled = true
	end

	local entry: Twin = {
		part = twin,
		kind = kind,
		flat = flat,
		shell = kind == "Dome",
		pad = if kind == "Segment" then SEGMENT_PAD else Vector3.zero,
		rim = rim,
	}
	if kind == "HazardLine" then
		groundStrip(twin, part, color)
	elseif kind == "Summon" and figureKind(part, domain) == "Skeleton" then
		local scale = RIG_SCALE * part.Size.Y / 2.4
		local model, root = Rigs.skeleton(color, twin, scale)
		local born = part:GetAttribute("Born")
		local bornAt = if type(born) == "number" then born else 0
		entry.rig = { model = model, root = root, born = bornAt, placed = os.clock(), scale = scale }
		local ground = Space.ground(part.Position)
		root.CFrame = CFrame.new(ground + Vector3.new(0, -2, 0)) * part.CFrame.Rotation
		local wait = bornAt - workspace:GetServerTimeNow() -- a pack climbs out one after another (Born ahead)
		if wait > -FRESH then
			task.delay(math.max(wait, 0), function()
				if model.Parent == nil then
					return
				end
				-- the ground tears open in a ring of torn slabs, a grave-glow rises, and it claws its way out
				Moves.play(model, MoveBook.emerge, 0)
				Sfx.play("ground_crack", ground)
				Sfx.play("rumble", ground, { duration = EMERGE })
				Sfx.play("bass_boom", ground)
				Pool.burst(Kits.byDomain.Basic.haze, CFrame.new(ground), Color3.fromRGB(120, 110, 95), 1.8, 10)
				Pool.burst(Kits.shared.ring, CFrame.new(ground), color, 6, 1)
				Pool.burst(Kits.shared.column, CFrame.new(ground), color, 1.6, 6, EMERGE)
				Pool.burst(Kits.shared.inward, CFrame.new(ground), color, 4, 2, EMERGE * 0.7)
				Pool.flash(ground + Vector3.new(0, 2, 0), color, 14)
				local floor = Space.floor(part.Position)
				if floor then
					Debris.crater(floor, 3.2, 10, EMERGE + 2.5)
					Debris.slabs(floor, 5, 6, EMERGE + 2.5)
					Debris.fling(floor, 8, 35, 0.6)
					Debris.mark(floor, T.crack, 10, EMERGE + 5, color, 0.05)
				end
			end)
		end
	elseif kind == "Summon" then
		entry.figure = Figures.build(figureKind(part, domain), color, part.Size.Y / 2.4, twin)
	elseif kind == "OrbitStone" then
		-- the server's stone is hidden: this twin is the stone, and it circles its owner (see step)
		twin.Shape = Enum.PartType.Ball
		twin.Material = Enum.Material.Slate
		twin.Color = color
		twin.Transparency = 0
		local owner = part:GetAttribute("OwnerId")
		if type(owner) == "number" then
			entry.owner = owner
			local stones = orbits[owner] or {}
			orbits[owner] = stones
			table.insert(stones, part)
		end
	end
	part.LocalTransparencyModifier = FAINT_PLATE[kind] or 0
	dressed[part] = entry
	dressedCount += 1
end

-- An orbit stone's place: evenly spread with the others its owner has left, circling the owner's root.
local function orbitCFrame(part: BasePart, owner: number): CFrame?
	local player = Players:GetPlayerByUserId(owner)
	local character = if player then player.Character else nil
	local root = if character then character.PrimaryPart else nil
	local stones = orbits[owner]
	local index = if stones then table.find(stones, part) else nil
	if root == nil or stones == nil or index == nil then
		return nil
	end
	local reach = ((part.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude
	local angle = os.clock() * ORBIT_SPEED + index * (2 * math.pi / #stones)
	local distance = math.clamp(reach, 3, 6)
	return CFrame.new(root.Position + Vector3.new(math.cos(angle) * distance, 0.5, math.sin(angle) * distance))
end

-- Keeps every twin on its part (summons walk, clouds drift, fields grow); call once per frame.
function EntityFx.step()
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
		local size = part.Size
		if entry.owner then
			twin.Size = size
			twin.CFrame = orbitCFrame(part, entry.owner) or part.CFrame
		elseif entry.flat then
			-- a disc lies on its side (its X axis points up): the twin stands upright on it, so "up" is up
			twin.Size = Vector3.new(size.Y, size.X, size.Z)
			twin.CFrame = CFrame.new(part.Position)
			for _, anchor in entry.rim do
				local angle = math.random() * 2 * math.pi
				anchor.Position = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (size.Y / 2 * 0.85)
			end
		else
			twin.Size = if entry.shell then size else size + entry.pad
			twin.CFrame = part.CFrame
		end
		if entry.figure then
			Figures.place(entry.figure, part.CFrame)
		end
		local rig = entry.rig
		if rig then
			-- the body stands on the ground under the server part, rising out of it while it is newly summoned
			local now = os.clock()
			local dt = now - rig.placed
			rig.placed = now
			local age = workspace:GetServerTimeNow() - rig.born
			local rise = math.clamp(age / EMERGE, 0, 1)
			local sunk = (Rigs.HIP_HEIGHT + 1.2) * (1 - rise) ^ 2
			local ground = part.Position.Y - size.Y / 2 - 0.5
			local look = part.CFrame.LookVector * Vector3.new(1, 0, 1)
			local facing = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
			local goal = CFrame.lookAlong(
				Vector3.new(part.Position.X, ground + (Rigs.HIP_HEIGHT - sunk) * rig.scale, part.Position.Z),
				facing
			)
			local before = rig.root.Position
			rig.root.CFrame = rig.root.CFrame:Lerp(goal, math.min(1, dt * RIG_FOLLOW))
			local speed = ((rig.root.Position - before) * Vector3.new(1, 0, 1)).Magnitude / math.max(dt, 1e-3)
			if rise >= 1 and speed > 3 and not Moves.isPlaying(rig.model) then
				Moves.play(rig.model, MoveBook.stalk, 0)
			end
		end
	end
end

-- The jointed body standing in for a summon's server part, if it has one.
function EntityFx.rigOf(part: Instance): Model?
	local entry = if part:IsA("BasePart") then dressed[part] else nil
	return if entry and entry.rig then entry.rig.model else nil
end

-- A summon technique was cast: its part arrives a moment later and takes its body from this.
function EntityFx.noteSummon(caster: Model, techniqueId: string)
	local player = Players:GetPlayerFromCharacter(caster)
	local technique = Techniques.byId[techniqueId]
	local kind = if technique then technique.options.summon else nil
	if player and type(kind) == "string" then
		summonNotes[player.UserId] = { kind = kind, at = os.clock() }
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
	Players.PlayerRemoving:Connect(function(player)
		orbits[player.UserId] = nil
		summonNotes[player.UserId] = nil
	end)
end

return EntityFx
