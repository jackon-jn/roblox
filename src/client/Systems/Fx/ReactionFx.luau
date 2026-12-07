--!strict
-- The world effect of a reaction (combo): a gold ring and flare, clearly bigger than a normal hit, the
-- signature burst of the reaction's family (more and bigger pieces for a stronger reaction), and a large label
-- with its name. The screen banner is not here
-- (the Combos system draws it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Reactions = require(ReplicatedStorage.Shared.Abilities.Reactions)
local Kits = require(script.Parent.Kits)
local Pool = require(script.Parent.Pool)
local Theme = require(script.Parent.Parent.Parent.Theme)

local ReactionFx = {}

local LABEL_SECONDS = 1.2
local MAX_LABELS = 6

local liveLabels = 0

-- The family is read from what the reaction does (Reactions.luau), most specific result first.
function ReactionFx.familyOf(reaction: Reactions.Reaction): string
	if reaction.name == "Shatter" then
		return "shatter" -- ice breaking: its own shards, not the plain stagger flare
	elseif reaction.pull then
		return "pull"
	elseif reaction.freeze then
		return "freeze"
	elseif reaction.delayed then
		return "delayed"
	elseif reaction.arc then
		return "chain"
	elseif reaction.heal or reaction.stamina then
		return "heal"
	elseif reaction.shieldAlly then
		return "shield"
	elseif reaction.cloud then
		return "cloud"
	elseif reaction.splash then
		return "explosion"
	elseif reaction.spread then
		return "spread"
	elseif reaction.disrupt or reaction.reveal or reaction.removeDecoys or reaction.healCut then
		return "cleanse"
	elseif reaction.kind == "Hit" then
		return "stagger" -- plain damage and stagger
	end
	return "construct" -- field, construct, ally and gate reactions
end

local function radiusOf(reaction: Reactions.Reaction): number
	local area = reaction.splash or reaction.cloud or reaction.pull or reaction.arc
	return if area then area.radius else 6
end

-- 0.8 (a status swap) to 1.6 (the hardest hitters), from the damage and stagger the reaction deals.
function ReactionFx.strengthOf(reaction: Reactions.Reaction): number
	local power = (reaction.damage or 0)
		+ (if reaction.splash then reaction.splash.coef else 0)
		+ (if reaction.arc then reaction.arc.coef else 0)
		+ (if reaction.delayed then reaction.delayed.coef else 0)
		+ (reaction.stagger or 0) / 50
	return math.clamp(0.8 + power * 0.4, 0.8, 1.6)
end

local function label(name: string, position: Vector3)
	if liveLabels >= MAX_LABELS then
		return
	end
	liveLabels += 1
	local anchor = Pool.part("ReactionLabel")
	anchor.Position = position + Vector3.new(0, 5, 0)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(420, 64)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = 250
	local text = Theme.label(billboard, name, {
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.title,
		TextSize = 44,
		TextColor3 = Kits.GOLD,
		TextStrokeColor3 = Theme.color.ink,
		TextStrokeTransparency = 0,
		TextWrapped = false,
	})
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = text
	billboard.Parent = anchor

	TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	local fade = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, LABEL_SECONDS - 0.35)
	TweenService:Create(text, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(anchor, TweenInfo.new(LABEL_SECONDS), { Position = anchor.Position + Vector3.new(0, 2, 0) })
		:Play()
	task.delay(LABEL_SECONDS, function()
		liveLabels -= 1
		anchor:Destroy()
	end)
end

-- `floor` is the ground under `position`, where the ring lies.
function ReactionFx.play(name: string, position: Vector3, floor: Vector3)
	local reaction = Reactions.byName[name]
	local family = Kits.reaction[if reaction then ReactionFx.familyOf(reaction) else "stagger"]
	local radius = if reaction then radiusOf(reaction) else 6
	local strength = if reaction then ReactionFx.strengthOf(reaction) else 1
	local at = CFrame.new(position)

	Pool.burst(Kits.shared.ring, CFrame.new(floor), Kits.GOLD, radius * 1.2, 1, 0.5)
	Pool.burst(Kits.shared.impact, at, Kits.GOLD, 2.2 * strength, 2)
	local count = if family.count > 1 then math.min(math.ceil(family.count * strength), 24) else 1
	Pool.burst(family.spec, at, family.color, math.clamp(radius / 7, 0.8, 1.4) * strength, count)
	Pool.flash(position, Kits.GOLD, radius * 2)
	label(name, position)
end

return ReactionFx
