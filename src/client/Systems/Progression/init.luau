--!strict
-- Level, XP bar and gold on this player's screen, plus the reward popup. Reads the read-only player attributes
-- (Level, Xp, Gold) the server sets; the server decides every number and the client sends nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Levels = require(ReplicatedStorage.Shared.Progression.Levels)
local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)

local Progression = {}

local player = Players.LocalPlayer
local POPUP_SECONDS = 2.5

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
		local lines = { `+{reward.xp} XP  +{reward.gold} gold` }
		if type(reward.levelUp) == "number" then
			table.insert(lines, 1, `Level up! Lv {reward.levelUp}`)
		end
		popupText.Text = table.concat(lines, "\n")
		popup.Size = UDim2.fromOffset(240, 20 + 22 * #lines)
		popup.Visible = true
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
