--!strict
-- Combo banner: when a reaction (combo) fires that this player caused or was hit by, a big banner at the top
-- centre names it, shows its recipe in status and domain colours and says what it did. Up to 3 stack, newest on
-- top; a repeat of a banner still on screen bumps its counter instead of adding a copy. Each pops in with a shine
-- sweep and a glow border that settles, then fades out whole. The caster also gets a short screen tint and a sound.
-- The world effect and label are drawn by Fx.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ComboLookup = require(ReplicatedStorage.Shared.Abilities.ComboLookup)
local Net = require(ReplicatedStorage.Shared.Net)
local Reactions = require(ReplicatedStorage.Shared.Abilities.Reactions)
local Theme = require(script.Parent.Parent.Theme)

local Combos = {}

local MAX_WIDTH = 420
local SMALL_WIDTH = 340 -- on a phone: clear of the ability buttons on the right
local MAX_BANNERS = 3
local SMALL_SCREEN = 450 -- viewport height below this is a phone in landscape: smaller text, 2 banners
local TOUCH_TOP = 38 -- touch: the stack starts under the HUD's bar strip (top left)
local CARD_TRANSPARENCY = 0.15
local GLOW, BORDER = 6, 2 -- the border's thickness at pop-in and once settled
local GLOW_SECONDS = 0.35
local SHINE_SECONDS = 0.25
local WHITE = Color3.new(1, 1, 1)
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
	stroke: UIStroke,
	shine: Frame,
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

-- Pop in (again, on a bump) with a shine sweep and a glow border, hold, then fade out. The border is not part of
-- GroupTransparency, so it fades alongside it (no empty box left behind).
local function play(banner: Banner)
	banner.token += 1
	local token = banner.token
	local card, stroke = banner.card, banner.stroke
	card.GroupTransparency = 0
	stroke.Transparency = 0
	stroke.Thickness = GLOW
	banner.scale.Scale = 1.3
	card.Position = UDim2.fromOffset(0, -18)
	banner.shine.Position = UDim2.fromScale(-0.4, 0)
	local pop = TweenInfo.new(IN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(banner.scale, pop, { Scale = 1 }):Play()
	TweenService:Create(card, pop, { Position = UDim2.fromOffset(0, 0) }):Play()
	TweenService:Create(stroke, TweenInfo.new(GLOW_SECONDS), { Thickness = BORDER }):Play()
	TweenService
		:Create(
			banner.shine,
			TweenInfo.new(SHINE_SECONDS, Enum.EasingStyle.Linear),
			{ Position = UDim2.fromScale(1, 0) }
		)
		:Play()
	task.delay(IN_SECONDS + HOLD_SECONDS, function()
		if banner.token ~= token or not banner.slot.Parent then
			return
		end
		local out = TweenInfo.new(OUT_SECONDS)
		TweenService:Create(stroke, out, { Transparency = 1 }):Play()
		local fade = TweenService:Create(card, out, { GroupTransparency = 1 })
		fade.Completed:Connect(function()
			if banner.token == token then
				remove(banner)
			end
		end)
		fade:Play()
	end)
end

local function build(stack: Frame, reaction: Reactions.Reaction, order: number, small: boolean): Banner
	local color = ComboLookup.color(reaction)
	local bright = Combos.readable(color):Lerp(WHITE, 0.35)
	-- the slot keeps the banner's place in the stack while the card inside it pops and slides
	local slot = Theme.box(stack, {
		Name = reaction.id,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
	local card = Instance.new("CanvasGroup")
	card.Name = "Card"
	card.BackgroundTransparency = 1 -- the Fill child is the background, so it fades with the group
	card.BorderSizePixel = 0
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	Theme.corner(card)
	-- a band of the reaction colour fading into ink (on its own frame: a gradient on the group would tint the text)
	local fill = Theme.box(card, {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = CARD_TRANSPARENCY,
		BackgroundColor3 = WHITE,
		ZIndex = 0,
	})
	local band = Instance.new("UIGradient")
	band.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.color.ink:Lerp(color, 0.45)),
		ColorSequenceKeypoint.new(0.4, Theme.color.ink),
		ColorSequenceKeypoint.new(1, Theme.color.ink),
	})
	band.Parent = fill
	local stroke = Theme.stroke(card, bright, BORDER)
	local scale = Instance.new("UIScale")
	scale.Parent = card
	Theme.box(card, { -- side bar in the reaction colour
		Name = "Bar",
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundTransparency = 0,
		BackgroundColor3 = color,
	})
	local body = Theme.box(card, {
		Name = "Body",
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Theme.pad(body, if small then 4 else 8)
	Theme.list(body, Enum.FillDirection.Vertical, 2)
	local title = Theme.paragraph(body, reaction.name, {
		Name = "Title",
		FontFace = Theme.font.title,
		TextSize = if small then 26 else 40,
		TextColor3 = bright,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 1,
	})
	local ink = Instance.new("UIStroke") -- on a TextLabel a UIStroke outlines the text
	ink.Color = Theme.color.ink
	ink.Thickness = 2
	ink.Parent = title
	Theme.paragraph(body, Combos.recipeText(reaction), {
		Name = "Recipe",
		RichText = true,
		FontFace = Theme.font.bold,
		TextSize = if small then Theme.size.small else Theme.size.body,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 2,
	})
	Theme.paragraph(body, ComboLookup.summary(reaction), {
		Name = "Summary",
		TextSize = if small then 11 else Theme.size.body,
		TextColor3 = Theme.color.muted,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 3,
	})
	-- a slanted white streak that crosses the card once on pop-in (the CanvasGroup clips it)
	local shine = Theme.box(card, {
		Name = "Shine",
		Position = UDim2.fromScale(-0.4, 0),
		Size = UDim2.fromScale(0.4, 1),
		BackgroundTransparency = 0,
		BackgroundColor3 = WHITE,
		ZIndex = 2,
	})
	local streak = Instance.new("UIGradient")
	streak.Rotation = 20
	streak.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	streak.Parent = shine
	card.Parent = slot
	return {
		name = reaction.name,
		slot = slot,
		card = card,
		stroke = stroke,
		shine = shine,
		scale = scale,
		title = title,
		count = 1,
		token = 0,
	}
end

function Combos.start()
	local gui = Theme.screen("Combos", 15) -- above the Test panel (10), below notices (20)
	local stack = Theme.box(gui, {
		Name = "Stack",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, if UserInputService.TouchEnabled then TOUCH_TOP else 4),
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
			limit.MaxSize = Vector2.new(if small then SMALL_WIDTH else MAX_WIDTH, math.huge)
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
