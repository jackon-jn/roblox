--!strict
-- Shared combat state and the one damage / heal / shield path every source goes through (abilities, reactions,
-- damage over time, summons, enemies), so affinity effects and caps always apply.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local ReactionData = require(ReplicatedStorage.Shared.Abilities.Reactions)

export type StatusRecord = { owner: Player?, expiry: number, stacks: number, potency: number, noReact: boolean }
export type MarkRecord = { owner: Player?, expiry: number }

export type ModelState = {
	statuses: { [string]: StatusRecord },
	marks: { [string]: MarkRecord },
	shield: number,
	shieldExpiry: number,
	stagger: number,
	staggerUntil: number,
	staggerImmuneUntil: number,
	rootUntil: number,
	frozenUntil: number,
	disruptUntil: number,
	concealUntil: number,
	locks: { [string]: number },
	reactionDamage: { [Player]: { start: number, total: number } },
	lastCombat: number,
	healCut: number,
	healCutUntil: number,
	slowExtra: number,
	slowExtraUntil: number,
	speedBoost: number,
	speedBoostUntil: number,
	dodgeUntil: number,
	nextDot: number,
	lastAttacker: Player?,
	armors: { [string]: number }, -- super armor (no stagger, no knockback) per source: key -> end time
	castTax: number, -- extra windup on this model's next casts (Stasis from Delay Dart)
	castTaxUntil: number,
	-- the caster's own slows while channelling, blocking or armored (not capped like enemy slows), per source
	selfSlows: { [string]: { amount: number, expires: number } },
	ambushUntil: number, -- Illusion Devoted: the next hit before this time is an ambush (stealth or decoy swap)
	heldUntil: number, -- grabbed (Hold): cannot act until then
	liftedBy: Player?, -- who last launched this model (chase follow-up), and until when they can chase it (os.clock)
	chaseUntil: number,
	aim: Vector3?, -- the pointer this player streams while a steered technique runs (Combat.Aim; Cinder Rain)
}

export type Hit = {
	source: Player?,
	sourceModel: Model?,
	kind: "Direct" | "Basic" | "Reaction" | "Dot" | "Echo" | "Summon" | "Enemy" | "Affinity",
	domain: string?,
	coef: number?,
	flat: number?,
	castId: number?,
	techniqueId: string?,
	crit: boolean?,
	position: Vector3?,
	bonus: number?,
	released: boolean?, -- a hit held by Zero Hour, landing now that time resumes
}

export type Stats = {
	maxHealth: number,
	power: number,
	crit: number,
	speed: number,
	defense: number,
	regen: number,
	energyRegen: number,
	cooldown: number,
	stamina: number,
	staggerResist: number,
	healing: number,
}

export type Provider = {
	outgoing: (player: Player, target: Model, hit: Hit) -> number,
	incoming: (player: Player, hit: Hit) -> (number, boolean),
	onHit: (player: Player, target: Model, dealt: number, hit: Hit) -> (),
	onDamageTaken: (player: Player, dealt: number, hit: Hit) -> (),
	onCast: (player: Player, techniqueId: string) -> number,
	onDodge: (player: Player) -> (),
	onTakedown: (player: Player, target: Model) -> (),
	preventDeath: (player: Player, humanoid: Humanoid) -> boolean,
	onShieldBreak: (player: Player) -> (),
	onHealed: (player: Player, amount: number) -> (),
}

local Core = {}

Core.POWER = 100
Core.PLAYER_HEALTH = 600
Core.BASE_SPEED = 16
Core.COMBAT_TIMEOUT = 5
Core.BASE_CRIT = 0.05
Core.CRIT_MULT = 1.5
Core.MAX_OUTGOING_BONUS = 0.35
Core.MAX_MITIGATION = 0.6

Core.states = {} :: { [Model]: ModelState }
Core.stats = {} :: { [Player]: Stats }
Core.debuffBonus = {} :: { [Player]: number }

local function noop() end

Core.provider = {
	outgoing = function()
		return 0
	end,
	incoming = function()
		return 0, false
	end,
	onHit = noop,
	onDamageTaken = noop,
	onCast = function()
		return 0
	end,
	onDodge = noop,
	onTakedown = noop,
	preventDeath = function()
		return false
	end,
	onShieldBreak = noop,
	onHealed = noop,
} :: Provider

local function folder(name: string): Folder
	local existing = workspace:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = workspace
	return created
end

Core.enemyFolder = folder("Enemies")
Core.entityFolder = folder("CombatEntities")

local EMPTY_STATS: Stats = {
	maxHealth = 0,
	power = 0,
	crit = 0,
	speed = 0,
	defense = 0,
	regen = 0,
	energyRegen = 0,
	cooldown = 0,
	stamina = 0,
	staggerResist = 0,
	healing = 0,
}

function Core.emptyStats(): Stats
	return table.clone(EMPTY_STATS)
end

function Core.statsOf(player: Player?): Stats
	return if player then Core.stats[player] or EMPTY_STATS else EMPTY_STATS
end

function Core.power(player: Player?): number
	return Core.POWER * (1 + Core.statsOf(player).power)
end

--[[
	Combat state for a model, created on first use and dropped when the model is destroyed.
]]
function Core.state(model: Model): ModelState
	local existing = Core.states[model]
	if existing then
		return existing
	end
	local created: ModelState = {
		statuses = {},
		marks = {},
		shield = 0,
		shieldExpiry = 0,
		stagger = 0,
		staggerUntil = 0,
		staggerImmuneUntil = 0,
		rootUntil = 0,
		frozenUntil = 0,
		disruptUntil = 0,
		concealUntil = 0,
		locks = {},
		reactionDamage = {},
		lastCombat = 0,
		healCut = 0,
		healCutUntil = 0,
		slowExtra = 0,
		slowExtraUntil = 0,
		speedBoost = 0,
		speedBoostUntil = 0,
		dodgeUntil = 0,
		nextDot = 0,
		lastAttacker = nil,
		armors = {},
		castTax = 0,
		castTaxUntil = 0,
		selfSlows = {},
		ambushUntil = 0,
		heldUntil = 0,
		liftedBy = nil,
		chaseUntil = 0,
	}
	Core.states[model] = created
	model.Destroying:Once(function()
		Core.states[model] = nil
	end)
	return created
end

function Core.humanoid(model: Model?): Humanoid?
	return if model then model:FindFirstChildOfClass("Humanoid") else nil
end

function Core.root(model: Model?): BasePart?
	local found = if model then model:FindFirstChild("HumanoidRootPart") else nil
	return if found and found:IsA("BasePart") then found else nil
end

function Core.alive(model: Model?): boolean
	local humanoid = Core.humanoid(model)
	return humanoid ~= nil and humanoid.Health > 0 and model ~= nil and model.Parent ~= nil
end

function Core.isEnemy(model: Model): boolean
	return CollectionService:HasTag(model, "Enemy")
end

function Core.isBoss(model: Model): boolean
	return model:GetAttribute("IsBoss") == true
end

--[[
	The player who owns a model: a player's character, or a summon, decoy or construct they created.
]]
function Core.ownerOf(model: Model): Player?
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		return player
	end
	local ownerId = model:GetAttribute("OwnerId")
	return if type(ownerId) == "number" then Players:GetPlayerByUserId(ownerId) else nil
end

function Core.isPlayerSide(model: Model): boolean
	return Players:GetPlayerFromCharacter(model) ~= nil or model:GetAttribute("OwnerId") ~= nil
end

--[[
	PvP. Players never hit each other unless both opted in: a duel pairs two players (Core.duels, set by the Duel
	system), and the Test-panel toggle (player attribute "PvP") makes every toggled player fair game for every
	other toggled player. "Fighters" are the characters of players in PvP; target queries include them (see
	Core.targetRoots) and every effect checks Core.hostileTo before it lands.
]]
Core.duels = {} :: { [Player]: Player }

--[[
	Mechanics that need something to act on (a target in reach) register a check here. Combat runs it before the
	cast takes energy or starts its cooldown: a message back refuses the cast for free, so the player can press again
	at once.
]]
Core.castChecks = {} :: { [string]: (player: Player, root: BasePart, aim: Vector3) -> string? }
Core.fightersChanged = {} :: { () -> () } -- called after the fighter list changes (overlap filters refresh)
local fighterSet: { [Model]: boolean } = {}
local fighterList: { Model } = {}

function Core.pvp(a: Player, b: Player): boolean
	if a == b then
		return false
	end
	if Core.duels[a] == b then
		return true
	end
	return a:GetAttribute("PvP") == true and b:GetAttribute("PvP") == true
end

-- Rebuilds the fighter list (a duel started or ended, a toggle changed, a fighter respawned).
function Core.refreshFighters()
	table.clear(fighterSet)
	table.clear(fighterList)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local dueling = (Core.duels :: any)[player] ~= nil
		if character and (dueling or player:GetAttribute("PvP") == true) then
			fighterSet[character] = true
			table.insert(fighterList, character)
		end
	end
	for _, callback in Core.fightersChanged do
		task.spawn(callback)
	end
end

-- An enemy, or a player character in PvP (it is still only hit by its own opponents: Core.hostileTo).
function Core.isTarget(model: Model): boolean
	return Core.isEnemy(model) or fighterSet[model] == true
end

-- What target queries look through: the enemy folder and the PvP fighters' characters.
function Core.targetRoots(): { Instance }
	local roots: { Instance } = { Core.enemyFolder }
	for _, character in fighterList do
		table.insert(roots, character)
	end
	return roots
end

-- Every model a target loop walks: the enemies and the PvP fighters.
function Core.combatants(): { Model }
	local all: { Model } = {}
	for _, model in Core.enemyFolder:GetChildren() do
		if model:IsA("Model") then
			table.insert(all, model)
		end
	end
	for _, character in fighterList do
		table.insert(all, character)
	end
	return all
end

-- May `player` (or what they own) hurt `target`? Enemies always; a player-side target only when in PvP with them.
function Core.hostileTo(player: Player?, target: Model): boolean
	if Core.isEnemy(target) then
		return true
	end
	local owner = Core.ownerOf(target)
	return player ~= nil and owner ~= nil and Core.pvp(player, owner)
end

function Core.hostile(a: Model, b: Model): boolean
	if Core.isEnemy(a) ~= Core.isEnemy(b) then
		return true
	end
	local ownerA, ownerB = Core.ownerOf(a), Core.ownerOf(b)
	return ownerA ~= nil and ownerB ~= nil and Core.pvp(ownerA, ownerB)
end

function Core.modelFromPart(part: BasePart): Model?
	local current: Instance? = part
	while current and current ~= workspace do
		if current:IsA("Model") and current:FindFirstChildOfClass("Humanoid") then
			return current
		end
		current = current.Parent
	end
	return nil
end

--[[
	Defensive mechanics (parry, block, absorb, death-defy...) register here. Each hook sees every damaging hit on a
	target before shields and returns the amount that still goes through (0 = negated). `floor` is the least the
	hit may be reduced to: defense, affinity mitigation and every hook reduction share the one MAX_MITIGATION
	budget, so a hook that reduces must end with math.max(amount, floor). Hooks must be cheap and must not deal
	damage themselves inline (use task.defer), so damage never recurses.
]]
-- Class bonus modifiers per player (Shared.Abilities.Resonance), set by Combat when the loadout changes.
Core.resonances = {} :: { [Player]: { [string]: any } }

local EMPTY_MODIFIERS = table.freeze({})

function Core.resonance(player: Player?): { [string]: any }
	return (if player then Core.resonances[player] else nil) or EMPTY_MODIFIERS
end

-- A numeric modifier, 0 when absent.
function Core.mod(player: Player?, key: string): number
	local value = Core.resonance(player)[key]
	return if type(value) == "number" then value else 0
end

-- True if the player's class bonuses include this named perk (Resonance `perk`).
function Core.perk(player: Player?, name: string): boolean
	local perks = Core.resonance(player).perks
	return perks ~= nil and perks[name] == true
end

-- Class-bonus perks that need other Combat modules register here (Combat/init): after a heal with a source,
-- and after a takedown. They run deferred, so a heal or hit inside one never recurses into its caller.
Core.healHooks = {} :: { (target: Model, gained: number, source: Player) -> () }
Core.takedownHooks = {} :: { (source: Player, target: Model) -> () }

local BASE_REVEAL = 3 -- seconds a reveal lasts when the technique gives no time of its own

--[[
	Reveals a target: `Revealed` is when, `RevealedUntil` (server time) is how long. Light Attuned adds time.
]]
function Core.reveal(target: Model, owner: Player?, seconds: number?)
	target:SetAttribute("Revealed", os.clock())
	local untilTime = workspace:GetServerTimeNow() + (seconds or BASE_REVEAL) + Core.mod(owner, "revealSeconds")
	local current = target:GetAttribute("RevealedUntil")
	target:SetAttribute("RevealedUntil", if type(current) == "number" then math.max(current, untilTime) else untilTime)
end

-- Co-op: a hook that returns true has taken over a lethal hit on a player (it set the health itself), so no lethal
-- damage is applied. Run after `preventDeath`. Empty by default, so nothing changes without the Party system.
Core.downHooks = {} :: { (player: Player, humanoid: Humanoid, hit: Hit) -> boolean }
Core.incomingHooks = {} :: { (target: Model, hit: Hit, amount: number, attacker: Model?, floor: number) -> number }

-- Casts in their windup, by caster. Interrupting one cancels it (no refund) before it fires.
Core.pendingCasts = {} :: { [Model]: { cancelled: boolean, technique: string, dodged: boolean? } }

function Core.interrupt(model: Model): boolean
	local pending = Core.pendingCasts[model]
	if pending == nil or pending.cancelled then
		return false
	end
	pending.cancelled = true
	Core.pendingCasts[model] = nil
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		Core.notice(player, "Interrupted")
	end
	local root = Core.root(model)
	if root then
		Core.popup(root.Position + Vector3.new(0, 2, 0), "Interrupted", Color3.fromRGB(240, 120, 220))
	end
	return true
end

function Core.armored(model: Model): boolean
	local state = Core.states[model]
	if state then
		local now = os.clock()
		for _, expires in state.armors do
			if now < expires then
				return true
			end
		end
	end
	return false
end

-- Super armor from one source (`key`) until `expires` (os.clock time); 0 ends that source's armor only.
function Core.setArmor(model: Model, key: string, expires: number)
	local armors = Core.state(model).armors
	if expires > os.clock() then
		armors[key] = expires
	else
		armors[key] = nil
	end
end

local airParams = RaycastParams.new()
airParams.FilterType = Enum.RaycastFilterType.Exclude
local AIR_GAP = 3.5 -- studs of empty space under the feet that count as off the ground

--[[
	True if a model is off the ground, by a server raycast under its feet. Humanoid.FloorMaterial is not used: for
	a player's character it is simulated on that player's client and is not reliable on the server.
]]
function Core.airborne(model: Model): boolean
	local humanoid, root = Core.humanoid(model), Core.root(model)
	if humanoid == nil or root == nil then
		return false
	end
	airParams.FilterDescendantsInstances = { model, Core.entityFolder, Core.enemyFolder }
	local reach = root.Size.Y / 2 + humanoid.HipHeight + AIR_GAP
	return workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), airParams) == nil
end

function Core.popup(position: Vector3, text: string, color: Color3)
	Net.fireAll("Combat.Popup", position, text, color)
end

function Core.notice(player: Player, text: string)
	Net.fire("Combat.Notice", player, text)
end

function Core.fx(fx: { [string]: any })
	Net.fireAll("Combat.Fx", fx)
end

-- A reaction (combo) fired: every client draws it; the caster and the hit player also get the big banner.
function Core.reaction(position: Vector3, name: string, caster: Player?, target: Model?)
	Net.fireAll("Combat.Reaction", {
		name = name,
		position = position,
		caster = if caster then caster.UserId else 0,
		target = target,
	})
end

local function markCombat(model: Model?)
	if model == nil then
		return
	end
	Core.state(model).lastCombat = os.clock()
	local player = Players:GetPlayerFromCharacter(model)
	if player then
		player:SetAttribute("InCombat", true)
	end
end

function Core.inCombat(player: Player): boolean
	local character = player.Character
	if character == nil then
		return false
	end
	local state = Core.states[character]
	return state ~= nil and os.clock() - state.lastCombat < Core.COMBAT_TIMEOUT
end

local function setShieldAttribute(model: Model, state: ModelState)
	model:SetAttribute("Shield", math.floor(state.shield))
end

--[[
	Gives a model a shield that absorbs damage. Shields do not stack past half of max health.
]]
function Core.addShield(model: Model, amount: number, duration: number)
	local humanoid = Core.humanoid(model)
	if humanoid == nil or amount <= 0 then
		return
	end
	local state = Core.state(model)
	state.shield = math.min(state.shield + amount, humanoid.MaxHealth * 0.5)
	state.shieldExpiry = math.max(state.shieldExpiry, os.clock() + duration)
	setShieldAttribute(model, state)
	local root = Core.root(model)
	if root then
		Core.popup(root.Position, `+{math.floor(amount)} shield`, Color3.fromRGB(150, 220, 255))
	end
end

function Core.expireShield(model: Model, state: ModelState)
	if state.shield > 0 and os.clock() > state.shieldExpiry then
		state.shield = 0
		setShieldAttribute(model, state)
	end
end

--[[
	Heals a model, applying healing bonuses and healing reduction. Returns the health actually restored.
]]
function Core.heal(target: Model, amount: number, source: Player?): number
	local humanoid = Core.humanoid(target)
	if humanoid == nil or humanoid.Health <= 0 or amount <= 0 then
		return 0
	end
	local state = Core.state(target)
	local targetPlayer = Players:GetPlayerFromCharacter(target)
	local scaled = amount * (1 + Core.statsOf(targetPlayer).healing + Core.mod(source, "healing"))
	if os.clock() < state.healCutUntil then
		scaled *= 1 - state.healCut
	end
	local gained = math.min(scaled, humanoid.MaxHealth - humanoid.Health)
	if gained <= 0 then
		return 0
	end
	humanoid.Health += gained
	local root = Core.root(target)
	if root and gained >= 1 then
		Core.popup(root.Position, `+{math.floor(gained)}`, Color3.fromRGB(110, 240, 120))
	end
	if targetPlayer then
		Core.provider.onHealed(targetPlayer, gained)
	end
	if source then
		for _, hook in Core.healHooks do
			task.defer(hook, target, gained, source)
		end
	end
	return gained
end

local function reactionAllowance(state: ModelState, source: Player, amount: number): number
	local now = os.clock()
	local ledger = state.reactionDamage[source]
	if ledger == nil or now - ledger.start > ReactionData.DAMAGE_CAP_WINDOW then
		ledger = { start = now, total = 0 }
		state.reactionDamage[source] = ledger
	end
	local cap = ReactionData.DAMAGE_CAP * Core.power(source)
	local allowed = math.clamp(cap - ledger.total, 0, amount)
	ledger.total += allowed
	return allowed
end

local function absorbWithShield(target: Model, state: ModelState, amount: number): number
	if state.shield <= 0 then
		return amount
	end
	local absorbed = math.min(state.shield, amount)
	state.shield -= absorbed
	setShieldAttribute(target, state)
	if state.shield <= 0 then
		local player = Players:GetPlayerFromCharacter(target)
		if player then
			Core.provider.onShieldBreak(player)
		end
	end
	return amount - absorbed
end

local DAMAGE_COLORS = {
	Direct = Color3.fromRGB(255, 240, 200),
	Basic = Color3.fromRGB(230, 230, 230),
	Reaction = Color3.fromRGB(255, 200, 60),
	Dot = Color3.fromRGB(255, 150, 90),
	Echo = Color3.fromRGB(200, 170, 255),
	Summon = Color3.fromRGB(200, 230, 255),
	Enemy = Color3.fromRGB(255, 90, 90),
	Affinity = Color3.fromRGB(240, 210, 120),
}

--[[
	Deals damage to a model and runs every rule that depends on it. Returns the damage dealt (0 if blocked).
]]
-- Zero Hour: hits landed on a body frozen by their caster wait here until time resumes (Showpiece.TimeStop).
local timeQueue: { [Model]: { Hit } } = setmetatable({}, { __mode = "k" }) :: any
local MAX_QUEUED = 8

function Core.takeTimeQueue(target: Model): { Hit }
	local queue = timeQueue[target] or {}
	timeQueue[target] = nil
	return queue
end

local function takenOver(player: Player, humanoid: Humanoid, hit: Hit): boolean
	for _, hook in Core.downHooks do
		if hook(player, humanoid, hit) then
			return true
		end
	end
	return false
end

function Core.damage(target: Model, hit: Hit): number
	local humanoid = Core.humanoid(target)
	if humanoid == nil or humanoid.Health <= 0 or target:FindFirstChildOfClass("ForceField") then
		return 0
	end
	if target:GetAttribute("Swallowed") then
		return 0 -- inside Event Horizon's pocket: out of this world until it is spat out
	end
	local frozenBy = target:GetAttribute("TimeFrozen")
	if frozenBy ~= nil and hit.source and hit.source.UserId == frozenBy and not hit.released then
		local queue = timeQueue[target] or {}
		timeQueue[target] = queue
		if #queue < MAX_QUEUED then
			local held = table.clone(hit)
			held.released = true
			table.insert(queue, held)
			local root = Core.root(target)
			Core.fx({ kind = "TimeMark", target = target, position = if root then root.Position else hit.position })
		end
		return 0
	end
	local attacker: Model? = hit.sourceModel or (if hit.source then hit.source.Character else nil)
	if attacker and not Core.hostile(attacker, target) then
		return 0
	end
	local source = hit.source
	local state = Core.state(target)
	local amount = hit.flat or (hit.coef or 0) * Core.power(source)

	if source and (hit.kind == "Direct" or hit.kind == "Basic" or hit.kind == "Summon") then
		local raw = (hit.bonus or 0) + Core.provider.outgoing(source, target, hit)
		local airborne = Core.mod(source, "airborne") -- Wind Devoted: direct hits while off the ground
		if airborne > 0 and hit.kind == "Direct" and source.Character and Core.airborne(source.Character) then
			raw += airborne
		end
		local bonus = math.clamp(raw, -0.5, Core.MAX_OUTGOING_BONUS)
		amount *= 1 + bonus
		if hit.kind ~= "Summon" and math.random() < Core.BASE_CRIT + Core.statsOf(source).crit then
			amount *= Core.CRIT_MULT
			hit.crit = true
		end
	end
	if state.statuses.Fractured then
		amount *= 1.1
	end
	if source and hit.kind == "Reaction" then
		amount = reactionAllowance(state, source, amount)
	end

	-- one mitigation budget: defense, affinity mitigation and the defensive hooks together take off at most 60%
	local floor = amount * (1 - Core.MAX_MITIGATION)
	local targetPlayer = Players:GetPlayerFromCharacter(target)
	if targetPlayer then
		local mitigation, evaded = Core.provider.incoming(targetPlayer, hit)
		local root = Core.root(target)
		if os.clock() < state.dodgeUntil then
			if root then
				Core.popup(root.Position, "Dodged", Color3.fromRGB(200, 200, 255))
			end
			return 0
		end
		if evaded then
			if root then
				Core.popup(root.Position, "Evaded", Color3.fromRGB(200, 200, 255))
			end
			return 0
		end
		local total = math.clamp(Core.statsOf(targetPlayer).defense + mitigation, 0, Core.MAX_MITIGATION)
		amount *= 1 - total
	end

	for _, hook in Core.incomingHooks do
		amount = hook(target, hit, amount, attacker, floor)
		if amount <= 0 then
			markCombat(target)
			markCombat(attacker)
			return 0
		end
	end

	amount = absorbWithShield(target, state, amount)
	if amount <= 0 then
		markCombat(target)
		markCombat(attacker)
		return 0
	end

	local wasAlive = humanoid.Health > 0
	if
		targetPlayer
		and humanoid.Health - amount <= 0
		and (Core.provider.preventDeath(targetPlayer, humanoid) or takenOver(targetPlayer, humanoid, hit))
	then
		amount = 0
	else
		humanoid.Health = math.max(0, humanoid.Health - amount)
	end
	state.lastAttacker = source or state.lastAttacker
	markCombat(target)
	markCombat(attacker)

	local root = Core.root(target)
	if root and amount >= 1 then
		local text = if hit.crit then `{math.floor(amount)}!` else tostring(math.floor(amount))
		Core.popup(root.Position, text, DAMAGE_COLORS[hit.kind] or DAMAGE_COLORS.Direct)
		if hit.kind ~= "Dot" and hit.kind ~= "Affinity" then
			-- hit feel: impact flash on the target; the attacker's and the victim's clients add shake
			Core.fx({
				kind = "Hit",
				target = target,
				attacker = attacker,
				position = root.Position,
				crit = hit.crit == true,
				heavy = amount >= 0.6 * Core.power(source),
				color = DAMAGE_COLORS[hit.kind] or DAMAGE_COLORS.Direct,
				domain = hit.domain,
				technique = hit.techniqueId, -- the client draws a technique's own impact (Fx signatures)
			})
		end
	end

	if source and (hit.kind == "Direct" or hit.kind == "Summon") and amount > 0 then
		Core.provider.onHit(source, target, amount, hit)
	end
	if targetPlayer and amount > 0 then
		Core.provider.onDamageTaken(targetPlayer, amount, hit)
	end
	if wasAlive and humanoid.Health <= 0 and source then
		Core.provider.onTakedown(source, target)
		for _, hook in Core.takedownHooks do
			task.defer(hook, source, target)
		end
	end
	return amount
end

--[[
	Adds stagger buildup. At the threshold the target is staggered briefly, then immune for a while.
]]
function Core.addStagger(target: Model, amount: number)
	local state = Core.state(target)
	local now = os.clock()
	if now < state.staggerImmuneUntil or Core.armored(target) or amount <= 0 then
		return
	end
	local targetPlayer = Players:GetPlayerFromCharacter(target)
	local scaled = amount * (1 - Core.statsOf(targetPlayer).staggerResist)
	state.stagger = math.min(100, state.stagger + scaled)
	if state.stagger >= 100 then
		state.stagger = 0
		state.staggerUntil = now + 1
		state.staggerImmuneUntil = now + 5
		local root = Core.root(target)
		if root then
			Core.popup(root.Position + Vector3.new(0, 2, 0), "Staggered", Color3.fromRGB(255, 220, 120))
		end
	end
	target:SetAttribute("Stagger", math.floor(state.stagger))
end

function Core.canAct(model: Model): boolean
	if model:GetAttribute("Downed") == true then
		return false -- Co-op: a downed player casts and attacks nothing
	end
	local state = Core.states[model]
	if state == nil then
		return true
	end
	local now = os.clock()
	return now >= state.staggerUntil and now >= state.frozenUntil and now >= state.heldUntil
end

return Core
