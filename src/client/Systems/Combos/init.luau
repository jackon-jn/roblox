--!strict
-- Combo banner: when a reaction (combo) fires that this player caused or was hit by, a big banner at the top
-- centre names it, shows its recipe in status and domain colours and says what it did. Up to 3 stack, newest on
-- top; a repeat of a banner still on screen bumps its counter instead of adding a copy. The caster also gets a
-- short screen tint and a sound. The world effect and label are drawn by Fx.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local ComboLookup = require(ReplicatedStorage.Shared.Abilities.ComboLookup)
local Net = require(ReplicatedStorage.Shared.Net)
local Reactions = require(ReplicatedStorage.Shared.Abilities.Reactions)
local Theme = require(script.Parent.Parent.Theme)

local Combos = {}

local MAX_WIDTH = 420
local MAX_BANNERS = 3
local SMALL_SCREEN = 450 -- viewport height below this is a phone in landscape: smaller text, 2 banners
local IN_SECONDS = 0.15
local HOLD_SECONDS = 1.2
local OUT_SECONDS = 0.3
local FLASH_SECONDS = 0.12
local FLASH_TRANSPARENCY = 0.85
local SOUND = "rbxasset://sounds/impact_explosion_03.mp3" -- ships with the Roblox client; no upload

type Banner = {
	name: string,
	slot: Frame,
	card: CanvasGroup,
	scale: UIScale,
	title: TextLabel,
	count: number,
	token: number, -- changes on every bump, so an old hide timer does nothing
}

local player = Players.LocalPlayer
local live: { Banner } = {} -- oldest first

-- Status and domain colours as text: dark ones are lifted so they read on the dark banner.
function Combos.readable(color: Color3): Color3
	return if Theme.onColor(color) == Theme.color.text then color:Lerp(Color3.new(1, 1, 1), 0.55) else color
end

-- "Wet + Fire   or   ..." as rich text, each word in its own colour.
function Combos.recipeText(reaction: Reactions.Reaction): string
	local recipes = {}
	for _, terms in ComboLookup.recipes(reaction) do
		local words = {}
		for _, term in terms do
			table.insert(words, `<font color="#{Combos.readable(term.color):ToHex()}">{term.text}</font>`)
		end
		table.insert(recipes, table.concat(words, " + "))
	end
	return table.concat(recipes, "   or   ")
end

local function remove(banner: Banner)
	local index = table.find(live, banner)
	if index then
		table.remove(live, index)
	end
	banner.slot:Destroy()
end

-- Pop in (again, on a bump), hold, then fade out.
local function play(banner: Banner)
	banner.token += 1
	local token = banner.token
	banner.card.GroupTransparency = 0
	banner.scale.Scale = 1.3
	banner.card.Position = UDim2.fromOffset(0, -18)
	local pop = TweenInfo.new(IN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(banner.scale, pop, { Scale = 1 }):Play()
	TweenService:Create(banner.card, pop, { Position = UDim2.fromOffset(0, 0) }):Play()
	task.delay(IN_SECONDS + HOLD_SECONDS, function()
		if banner.token ~= token or not banner.slot.Parent then
			return
		end
		local fade = TweenService:Create(banner.card, TweenInfo.new(OUT_SECONDS), { GroupTransparency = 1 })
		fade.Completed:Connect(function()
			if banner.token == token then
				remove(banner)
			end
		end)
		fade:Play()
	end)
end

local function build(stack: Frame, reaction: Reactions.Reaction, order: number, small: boolean): Banner
	local color = Combos.readable(ComboLookup.color(reaction))
	-- the slot keeps the banner's place in the stack while the card inside it pops and slides
	local slot = Theme.box(stack, {
		Name = reaction.id,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
	local card = Instance.new("CanvasGroup")
	card.Name = "Card"
	card.BackgroundColor3 = Theme.color.ink
	card.BackgroundTransparency = 0.15
	card.BorderSizePixel = 0
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	Theme.corner(card)
	Theme.stroke(card, color, 2)
	Theme.pad(card, if small then 4 else 8)
	Theme.list(card, Enum.FillDirection.Vertical, 2)
	local scale = Instance.new("UIScale")
	scale.Parent = card
	local title = Theme.paragraph(card, reaction.name, {
		Name = "Title",
		FontFace = Theme.font.title,
		TextSize = if small then 22 else 34,
		TextColor3 = color,
		TextStrokeTransparency = 0.4,
		TextStrokeColor3 = Theme.color.ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 1,
	})
	Theme.paragraph(card, Combos.recipeText(reaction), {
		Name = "Recipe",
		RichText = true,
		FontFace = Theme.font.bold,
		TextSize = if small then Theme.size.small else 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 2,
	})
	Theme.paragraph(card, ComboLookup.summary(reaction), {
		Name = "Summary",
		TextSize = if small then 11 else Theme.size.body,
		TextColor3 = Theme.color.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 3,
	})
	card.Parent = slot
	return { name = reaction.name, slot = slot, card = card, scale = scale, title = title, count = 1, token = 0 }
end

function Combos.start()
	local gui = Theme.screen("Combos", 15) -- above the Test panel (10), below notices (20)
	local stack = Theme.box(gui, {
		Name = "Stack",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.new(1, -16, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(MAX_WIDTH, math.huge)
	limit.Parent = stack
	Theme.list(stack, Enum.FillDirection.Vertical, 4)

	-- The caster's tint: its own gui so it covers the whole screen, under every other gui.
	local flashGui = Theme.screen("ComboFlash", -1)
	flashGui.IgnoreGuiInset = true
	local flash = Theme.box(flashGui, {
		Name = "Flash",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = false,
	})

	local sound = Instance.new("Sound")
	sound.Name = "Combo"
	sound.SoundId = SOUND
	sound.Volume = 0.3
	sound.PlaybackSpeed = 1.5
	sound.Parent = gui

	local order = 0
	Net.onClient("Combat.Reaction", function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local reaction = Reactions.byName[payload.name]
		local isCaster = payload.caster == player.UserId
		local isTarget = payload.target ~= nil and payload.target == player.Character
		if not reaction or not (isCaster or isTarget) then
			return
		end

		local banner: Banner? = nil
		for _, candidate in live do
			if candidate.name == reaction.name then
				banner = candidate
			end
		end
		if banner then
			banner.count += 1
			banner.title.Text = `{reaction.name}  x{banner.count}`
		else
			local small = gui.AbsoluteSize.Y < SMALL_SCREEN
			order -= 1 -- newest on top
			local created = build(stack, reaction, order, small)
			table.insert(live, created)
			while #live > (if small then MAX_BANNERS - 1 else MAX_BANNERS) do
				remove(live[1])
			end
			banner = created
		end
		play(banner :: Banner)

		if isCaster then
			flash.BackgroundColor3 = ComboLookup.color(reaction)
			flash.BackgroundTransparency = FLASH_TRANSPARENCY
			TweenService:Create(flash, TweenInfo.new(FLASH_SECONDS), { BackgroundTransparency = 1 }):Play()
			SoundService:PlayLocalSound(sound)
		end
	end)
end

return Combos
