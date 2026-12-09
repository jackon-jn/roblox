--!strict
-- Level, XP bar and gold on this player's screen, plus the reward popup. Reads the read-only player attributes
-- (Level, Xp, Gold) the server sets; the server decides every number and the client sends nothing.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Levels = require(ReplicatedStorage.Shared.Progression.Levels)
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)

local Progression = {}

local player = Players.LocalPlayer
local POPUP_SECONDS = 2.5
local LEVEL_LINE = 36 -- height of the "Level up!" headline

local function number(name: string, default: number): number
	local value = player:GetAttribute(name)
	return if type(value) == "number" then value else default
end

function Progression.start()
	local gui = Theme.screen("Progression", 4)
	local panel = Theme.panel(gui, { Position = UDim2.fromOffset(12, 56), Size = UDim2.fromOffset(170, 52) })
	Theme.pad(panel, 6)
	local level = Theme.label(panel, "", {
		Size = UDim2.new(0.5, 0, 0, 18),
		FontFace = Theme.font.bold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local gold = Theme.label(panel, "", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 0, 18),
		TextColor3 = Theme.color.gold,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local bar, fill = Theme.bar(panel, Theme.color.energy, {
		Position = UDim2.new(0, 0, 1, -16),
		Size = UDim2.new(1, 0, 0, 14),
	})
	local xpText = Theme.label(bar, "", {
		Size = UDim2.fromScale(1, 1),
		TextSize = Theme.size.small,
		ZIndex = 2,
	})
	Theme.fitText(xpText, Theme.size.small)

	local function refresh()
		local current = number("Level", 1)
		local xp = number("Xp", 0)
		local needed = Levels.xpToNext[current]
		level.Text = `Lv {current}`
		gold.Text = `{number("Gold", 0)} gold`
		fill.Size = UDim2.fromScale(if needed then math.clamp(xp / needed, 0, 1) else 1, 1)
		xpText.Text = if needed then `{xp} / {needed} XP` else "MAX"
	end
	for _, name in { "Level", "Xp", "Gold" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	-- the reward popup
	local popup = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 150),
		Size = UDim2.fromOffset(240, 56),
		Visible = false,
	})
	Theme.pad(popup, 6)
	local popupScale = Instance.new("UIScale")
	popupScale.Parent = popup
	-- the level-up line is the headline: title font, gold, above the reward line
	local levelText = Theme.label(popup, "", {
		Size = UDim2.new(1, 0, 0, LEVEL_LINE),
		FontFace = Theme.font.title,
		TextColor3 = Theme.color.gold,
		Visible = false,
	})
	Theme.fitText(levelText, Theme.size.title)
	local popupText = Theme.label(popup, "", {
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
	})
	Theme.fitText(popupText, Theme.size.heading)
	local popupToken = 0
	Net.onClient("Progression.Reward", function(reward: any)
		if type(reward) ~= "table" or type(reward.xp) ~= "number" or type(reward.gold) ~= "number" then
			return
		end
		local levelUp = type(reward.levelUp) == "number"
		levelText.Visible = levelUp
		levelText.Text = if levelUp then `Level up! Lv {reward.levelUp}` else ""
		popupText.Text = `+{reward.xp} XP  +{reward.gold} gold`
		popupText.Position = UDim2.fromOffset(0, if levelUp then LEVEL_LINE else 0)
		popupText.Size = UDim2.new(1, 0, 1, if levelUp then -LEVEL_LINE else 0)
		popup.Size = if levelUp then UDim2.fromOffset(300, 20 + LEVEL_LINE + 24) else UDim2.fromOffset(240, 44)
		popup.Visible = true
		if levelUp and not GuiService.ReducedMotionEnabled then
			popupScale.Scale = 1.25
			TweenService
				:Create(popupScale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
				:Play()
		else
			popupScale.Scale = 1
		end
		popupToken += 1
		local token = popupToken
		task.delay(POPUP_SECONDS, function()
			if popupToken == token then
				popup.Visible = false
			end
		end)
	end)
end

return Progression
