--!strict
-- The server hit pipeline for one technique hit on one target (Ability GDD section 11): bonuses, reaction selection,
-- direct damage, the reaction, the incoming status, then the technique's on-hit options.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Parent.Core)
local Hold = require(script.Parent.Hold)
local ReactionEngine = require(script.Parent.ReactionEngine)
local Status = require(script.Parent.Status)
local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)

export type Cast = {
	id: number,
	player: Player,
	technique: Techniques.Technique,
	domain: string,
	status: string?,
	coef: number,
	options: { [string]: any },
	origin: Vector3,
	reactions: number,
	reacted: { [Model]: boolean },
	marked: { [Model]: boolean },
	kind: "Direct" | "Summon",
	bonus: number?, -- extra outgoing bonus on every hit of this cast (class bonus: delayed hits)
	perfect: boolean?, -- the timed second press landed: empowered, and the client draws the perfect flash
}

local Hit = {}

local LIFESTEAL_CAP = 0.04
local AMBUSH_BONUS = 0.15 -- Illusion Devoted
local CHAIN_BONUS = 0.1 -- Lightning Devoted
local WALL_SLAM_STAGGER = 15 -- Force Devoted

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude

-- The same cast marked as a delayed hit: Time Attuned makes it hit harder (inside Core.damage's clamp).
function Hit.delayed(cast: Cast): Cast
	local copy = table.clone(cast)
	copy.bonus = (cast.bonus or 0) + Core.mod(cast.player, "delayedDamage")
	return copy
end

-- The same cast at `scale` times its coefficient. The part above 1 becomes outgoing bonus, so Core.damage's +35%
-- clamp covers it (MVP rule: coefficient at most 1.35x base). For hits that do not pass a scale to Hit.apply.
function Hit.scaled(cast: Cast, scale: number): Cast
	local copy = table.clone(cast)
	copy.coef = cast.coef * math.min(scale, 1)
	copy.bonus = (cast.bonus or 0) + math.max(scale - 1, 0)
	return copy
end

-- The extra bonus a chain jump gets on this target (Lightning Devoted: Charged enemies take more from chains).
function Hit.chainBonus(cast: Cast, target: Model): number
	return if Core.perk(cast.player, "ChargedChains") and Status.has(target, "Charged") then CHAIN_BONUS else 0
end

local function fromBehind(target: Model, origin: Vector3): boolean
	local root = Core.root(target)
	if root == nil then
		return false
	end
	local toAttacker = (origin - root.Position) * Vector3.new(1, 0, 1)
	if toAttacker.Magnitude < 0.1 then
		return false
	end
	return root.CFrame.LookVector:Dot(toAttacker.Unit) < -0.3
end

--[[
	Resolves one hit of a cast on a target. Returns the direct damage dealt.
]]
function Hit.apply(cast: Cast, target: Model, coefScale: number?, extraBonus: number?): number
	if not Core.alive(target) or not Core.hostileTo(cast.player, target) then
		return 0 -- not an enemy, and not this caster's PvP opponent
	end
	if target:GetAttribute("Swallowed") then
		return 0 -- in Event Horizon's pocket dimension
	end
	if Hold.heldByOther(target, cast.player) then
		return 0 -- a held player is only the holder's: nobody else may pile on (PvP fairness)
	end
	local options = cast.options
	local player = cast.player
	local damaging = not options.nonDamaging
	-- A scale above 1 (charge, heavy variant) counts as outgoing bonus, so Core's +35% clamp covers it too:
	-- the MVP rule is "coefficient at most 1.35x base before reactions".
	local scale = coefScale or 1
	local coef = cast.coef * math.min(scale, 1)
	local bonus = (cast.bonus or 0) + (extraBonus or 0) + math.max(scale - 1, 0)
	if options.bonusVs and Status.has(target, options.bonusVs.status) then
		bonus += options.bonusVs.mult - 1
	end
	if options.rearBonus and fromBehind(target, cast.origin) then
		bonus += options.rearBonus + Core.mod(player, "rearBonus")
	end

	local reaction, reactionStatus = nil, nil
	if damaging then
		reaction, reactionStatus = ReactionEngine.select(target, cast.domain, cast)
	end

	local dealt = 0
	local character = player.Character
	if damaging and coef > 0 and cast.kind == "Direct" and character and Core.perk(player, "AmbushHit") then
		local own = Core.state(character)
		if os.clock() < own.ambushUntil then
			own.ambushUntil = 0 -- only the first hit
			bonus += AMBUSH_BONUS
		end
	end
	if damaging and coef > 0 then
		dealt = Core.damage(target, {
			source = player,
			kind = cast.kind,
			coef = coef,
			domain = cast.domain,
			castId = cast.id,
			techniqueId = cast.technique.id,
			position = cast.origin,
			bonus = bonus,
		})
	end

	if reaction and reactionStatus then
		ReactionEngine.run(reaction, target, reactionStatus, player, cast)
	end

	local consumedOwn = reaction ~= nil and reaction.consume and reactionStatus == cast.status
	if cast.status and not cast.marked[target] and not consumedOwn then
		cast.marked[target] = true
		Status.apply(target, cast.status, player, Core.debuffBonus[player], false)
	end

	local root = Core.root(target)
	if root then
		local away = (root.Position - cast.origin) * Vector3.new(1, 0, 1)
		local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.zero
		local strength = 1 + Core.mod(player, "displacement") -- class bonus: pushes and pulls reach further
		if options.push then
			Status.shove(target, direction * options.push * strength)
			if Core.perk(player, "WallSlam") then
				wallParams.FilterDescendantsInstances = { Core.entityFolder, Core.enemyFolder, character :: any }
				if workspace:Raycast(root.Position, direction * (options.push * strength + 2), wallParams) then
					Core.addStagger(target, WALL_SLAM_STAGGER)
				end
			end
		end
		if options.pull then
			Status.shove(target, -direction * math.clamp(away.Magnitude - 2, 0, options.pull * strength))
		end
	end
	if options.lift then
		Status.apply(target, "Lifted", player, nil, true)
	end
	if options.stagger then
		Core.addStagger(target, options.stagger * (1 + Core.mod(player, "stagger")))
	end
	if options.slow then
		Status.slowFor(target, options.slow, 2)
	end
	if options.spread and cast.status then
		for index, other in ReactionEngine.enemiesNear(cast.origin, 10, target) do
			if index > options.spread then
				break
			end
			Status.apply(other, cast.status, player, nil, true)
		end
	end
	if options.lifesteal and dealt > 0 and player.Character then
		local humanoid = Core.humanoid(player.Character)
		if humanoid then
			local amount = dealt * options.lifesteal * (1 + Core.mod(player, "lifesteal"))
			Core.heal(player.Character, math.min(amount, humanoid.MaxHealth * LIFESTEAL_CAP), player)
		end
	end
	if options.consumeOwn and cast.status and character then
		local record = Status.consume(target, cast.status)
		if record and record.owner == player then
			local humanoid = Core.humanoid(character)
			if humanoid then
				Core.heal(character, humanoid.MaxHealth * 0.04, player)
			end
		end
	end
	if options.revealOnHit then
		Core.reveal(target, player)
	end
	if options.followup and dealt > 0 then
		-- an Echo skips Core's bonus clamp, so the delayed-hit bonus is clamped here (1.35x the followup base)
		local followup = options.followup * (1 + math.min(Core.mod(player, "delayedDamage"), Core.MAX_OUTGOING_BONUS))
		task.delay(0.5, function()
			if Core.alive(target) then
				Core.damage(target, { source = player, kind = "Echo", coef = followup, domain = cast.domain })
			end
		end)
	end
	return dealt
end

return Hit
