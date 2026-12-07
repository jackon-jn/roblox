--!strict
-- What a player character shows by itself: the idle aura of its affinity family (player attribute Affinity)
-- with a soft glow on the ground under it,
-- and the looks of the character attributes Blocking (a shield glow in front), Phasing (ghostly, see-through)
-- and Concealed (half see-through for yourself, almost gone for everyone else). Local decoration only: the
-- only things written on a character are LocalTransparencyModifier and, while it is concealed from this
-- client, its name tag.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Affinities = require(ReplicatedStorage.Shared.Affinity.Affinities)
local Kits = require(script.Parent.Kits)
local Pool = require(script.Parent.Pool)

local CharacterFx = {}

local AURA_RANGE = 80 -- studs from the camera; no aura particles beyond it
-- particles alive around one character: 4 on a touch device, 12 on PC
local AURA_ALIVE = if UserInputService.TouchEnabled then 4 else 12
local AURA_STRONG = 1.35 -- tier 3 and hybrids: 5.4 alive on touch, 16 on PC
local GLOW_RATE = 2.5 -- ground glows per second (each lives 0.8 s, so two overlap)
local FEET = Vector3.new(0, -2.85, 0) -- from the root of a standing character to just above the ground
local AURA_WIDTH = 1.6 -- studs to each side of the root
local PHASE_FADE = 0.6
local CONCEAL_SELF = 0.5
local CONCEAL_OTHER = 0.95
local SHIELD_COLOR = Color3.fromRGB(200, 225, 255)
local GHOST_COLOR = Color3.fromRGB(215, 235, 255)
-- in front of the chest, with the emitter's up axis pointing forward (the shield disc faces that way)
local SHIELD_OFFSET = CFrame.new(0, 0.3, -2.2) * CFrame.Angles(-math.pi / 2, 0, 0)

-- ground: the glow under the feet, not a particle around the body
type Feed = {
	attachment: Attachment,
	emitter: ParticleEmitter,
	aura: Kits.Aura,
	rate: number,
	carry: number,
	ground: boolean,
}
type Entry = {
	character: Model,
	affinity: any, -- the Affinity attribute the feeds were built for
	feeds: { Feed },
	fade: number, -- the LocalTransparencyModifier now applied (0 = none)
	faded: { any }, -- the parts and decals it is applied to
	nameTag: Enum.HumanoidDisplayDistanceType?, -- saved while the name is hidden
	shimmer: number,
	shield: Pool.Unit?,
}

local entries: { [Player]: Entry } = {}
local holder: Part? = nil

-- The families whose auras an affinity shows: its own, or its parents' for a Convergent hybrid.
local function buildFeeds(entry: Entry, id: any, parent: Part)
	for _, feed in entry.feeds do
		feed.attachment:Destroy()
	end
	entry.feeds = {}
	entry.affinity = id
	local affinity = if type(id) == "string" then Affinities.byId[id] else nil
	if affinity == nil then
		return
	end
	local families: { string } = {}
	if affinity.family == "Convergent" then
		for _, parentId in affinity.parents do
			local from = Affinities.byId[parentId]
			if from and Kits.auras[from.family] then
				table.insert(families, from.family)
			end
		end
	elseif Kits.auras[affinity.family] then
		families = { affinity.family }
	end
	local alive = AURA_ALIVE * (if affinity.tier >= 3 then AURA_STRONG else 1) / math.max(#families, 1)
	for _, family in families do
		local aura = Kits.auras[family]
		local attachment = Instance.new("Attachment")
		local emitter = Pool.make(aura.spec, GHOST_COLOR, 1)
		emitter.Parent = attachment
		attachment.Parent = parent
		table.insert(entry.feeds, {
			attachment = attachment,
			emitter = emitter,
			aura = aura,
			rate = alive / aura.spec.life[2], -- rate x longest life = particles alive
			carry = math.random(),
			ground = false,
		})
	end
	local first = Kits.auras[families[1]]
	if first then
		local attachment = Instance.new("Attachment")
		local emitter = Pool.make(Kits.shared.footGlow, first.spec.tint or GHOST_COLOR, 1)
		emitter.Parent = attachment
		attachment.Parent = parent
		table.insert(entry.feeds, {
			attachment = attachment,
			emitter = emitter,
			aura = first,
			rate = GLOW_RATE,
			carry = 1,
			ground = true,
		})
	end
end

local function setFade(entry: Entry, fade: number, hideName: boolean)
	if fade > 0 then
		if entry.fade == 0 then
			entry.faded = {}
			for _, item in entry.character:GetDescendants() do
				if item:IsA("BasePart") or item:IsA("Decal") then
					table.insert(entry.faded, item)
				end
			end
		end
		-- every frame: the camera script also writes this on the local character
		for _, item in entry.faded do
			item.LocalTransparencyModifier = fade
		end
	elseif entry.fade > 0 then
		for _, item in entry.faded do
			item.LocalTransparencyModifier = 0
		end
		entry.faded = {}
	end
	entry.fade = fade

	local humanoid = entry.character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if hideName and entry.nameTag == nil then
			entry.nameTag = humanoid.DisplayDistanceType
			humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		elseif not hideName and entry.nameTag then
			humanoid.DisplayDistanceType = entry.nameTag
			entry.nameTag = nil
		end
	end
end

local function clear(player: Player)
	local entry = entries[player]
	if entry then
		entries[player] = nil
		setFade(entry, 0, false)
		for _, feed in entry.feeds do
			feed.attachment:Destroy()
		end
		if entry.shield then
			Pool.finish(entry.shield)
		end
	end
end

local function around(root: BasePart, low: number, high: number): Vector3
	return root.Position
		+ Vector3.new(
			(math.random() * 2 - 1) * AURA_WIDTH,
			low + math.random() * (high - low),
			(math.random() * 2 - 1) * AURA_WIDTH
		)
end

-- Call once per frame.
function CharacterFx.step(dt: number)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local eye = camera.CFrame.Position
	local parent = if holder and holder:IsDescendantOf(workspace) then holder else Pool.part("Auras")
	if parent ~= holder then
		-- first frame, or the camera folder was replaced and the aura emitters went with it
		holder = parent
		for _, entry in entries do
			entry.feeds = {}
			entry.affinity = false
		end
	end

	for player, entry in entries do
		if player.Character ~= entry.character or entry.character.PrimaryPart == nil then
			clear(player)
		end
	end

	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = if character then character.PrimaryPart else nil
		if character == nil or root == nil then
			continue
		end
		local entry = entries[player]
		if entry == nil then
			entry = { character = character, affinity = false, feeds = {}, fade = 0, faded = {}, shimmer = 0 }
			entries[player] = entry
		end

		local isMine = player == Players.LocalPlayer
		local concealed = character:GetAttribute("Concealed") == true
		local hidden = concealed and not isMine
		local fade = if concealed
			then (if isMine then CONCEAL_SELF else CONCEAL_OTHER)
			elseif character:GetAttribute("Phasing") == true then PHASE_FADE
			else 0
		setFade(entry, fade, hidden)
		if fade > 0 then
			-- a ghostly shimmer: lively while phasing, only a rare wisp where someone is concealed
			entry.shimmer += dt * (if concealed then 1.5 else 10)
			if entry.shimmer >= 1 then
				entry.shimmer = 0
				Pool.burst(Kits.shared.ghost, CFrame.new(around(root, -2, 2)), GHOST_COLOR, 0.7, 1)
			end
		end

		local shield = entry.shield
		if character:GetAttribute("Blocking") == true then
			if shield == nil then
				shield = Pool.stream(Kits.shared.shield, root.CFrame * SHIELD_OFFSET, SHIELD_COLOR, 1)
				entry.shield = shield
			end
			if shield then
				shield.attachment.WorldCFrame = root.CFrame * SHIELD_OFFSET
			end
		elseif shield then
			Pool.finish(shield)
			entry.shield = nil
		end

		local id = player:GetAttribute("Affinity")
		if id ~= entry.affinity then
			buildFeeds(entry, id, parent)
		end
		if hidden or (root.Position - eye).Magnitude > AURA_RANGE then
			continue
		end
		for _, feed in entry.feeds do
			feed.carry += feed.rate * dt
			if feed.carry >= 1 then
				feed.carry -= 1
				feed.attachment.WorldPosition = if feed.ground
					then root.Position + FEET
					else around(root, feed.aura.low, feed.aura.high)
				feed.emitter:Emit(1)
			end
		end
	end
end

function CharacterFx.start()
	Players.PlayerRemoving:Connect(clear)
end

return CharacterFx
