--!strict
-- The server hit pipeline for one technique hit on one target (Ability GDD section 11): bonuses, reaction selection,
-- direct damage, the reaction, the incoming status, then the technique's on-hit options.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Core = require(script.Parent.Core)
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
}

local Hit = {}

local LIFESTEAL_CAP = 0.04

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
function Hit.apply(cast: Cast, target: Model, coefScale: number?): number
	if not Core.alive(target) or not Core.isEnemy(target) then
		return 0
	end
	local options = cast.options
	local player = cast.player
	local damaging = not options.nonDamaging
	local coef = cast.coef * (coefScale or 1)
	local bonus = 0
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
		if options.push then
			Status.shove(target, direction * options.push)
		end
		if options.pull then
			Status.shove(target, -direction * math.clamp(away.Magnitude - 2, 0, options.pull))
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
	local character = player.Character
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
		target:SetAttribute("Revealed", os.clock())
	end
	if options.followup and dealt > 0 then
		task.delay(0.5, function()
			if Core.alive(target) then
				Core.damage(target, { source = player, kind = "Echo", coef = options.followup, domain = cast.domain })
			end
		end)
	end
	return dealt
end

return Hit
