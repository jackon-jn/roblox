--!strict
-- Duels on this player's screen: a "Duel" prompt on every other player's character (hold E to challenge them),
-- the invite card with Accept / Decline, a banner while a duel runs (with Forfeit), and the result. The server
-- (Systems/Duel) decides everything; this only asks and shows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)

local Duel = {}

local player = Players.LocalPlayer
local PVP_ENABLED = false -- PvP is on hold: no "Duel" prompt (the server has the same constant and refuses anyway)
local INVITE_SECONDS = 12 -- the server's invite life

local function promptOn(other: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root == nil or not root:IsA("BasePart") or root:FindFirstChild("DuelPrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DuelPrompt"
	prompt.ActionText = "Duel"
	prompt.ObjectText = other.DisplayName
	prompt.HoldDuration = 0.5
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function()
		Net.fireServer("Duel.Invite", other)
	end)
	prompt.Parent = root
end

local function watch(other: Player)
	if other == player or not PVP_ENABLED then
		return
	end
	other.CharacterAdded:Connect(function(character)
		promptOn(other, character)
	end)
	if other.Character then
		task.spawn(promptOn, other, other.Character)
	end
end

function Duel.start()
	local gui = Theme.screen("Duel", 5)
	-- the invite card
	local card = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.fromOffset(320, 96),
		Visible = false,
	})
	Theme.pad(card, 10)
	local question = Theme.label(card, "", {
		Size = UDim2.new(1, 0, 0, 36),
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
	})
	local accept = Theme.button(card, "Accept", {
		Position = UDim2.new(0, 0, 1, -34),
		Size = UDim2.new(0.5, -4, 0, 34),
		BackgroundColor3 = Theme.color.gold,
		TextColor3 = Theme.color.ink,
	})
	local decline = Theme.button(card, "Decline", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 1, -34),
		Size = UDim2.new(0.5, -4, 0, 34),
	})
	Theme.stroke(decline)
	-- the banner while a duel runs
	local banner = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(300, 40),
		Visible = false,
	})
	local title = Theme.label(banner, "", {
		Size = UDim2.new(1, -96, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
		TextColor3 = Theme.color.health,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local forfeit = Theme.button(banner, "Forfeit", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(80, 28),
	})
	Theme.stroke(forfeit)

	local inviter: Player? = nil
	local inviteToken = 0
	local function answer(yes: boolean)
		if inviter then
			Net.fireServer("Duel.Respond", inviter, yes)
		end
		inviter = nil
		card.Visible = false
	end
	accept.Activated:Connect(function()
		answer(true)
	end)
	decline.Activated:Connect(function()
		answer(false)
	end)
	forfeit.Activated:Connect(function()
		Net.fireServer("Duel.Forfeit")
	end)

	Net.onClient("Duel.Invited", function(from: any)
		if typeof(from) ~= "Instance" or not from:IsA("Player") then
			return
		end
		inviter = from
		inviteToken += 1
		local token = inviteToken
		question.Text = `{from.DisplayName} challenges you to a duel`
		card.Visible = true
		task.delay(INVITE_SECONDS, function()
			if inviteToken == token and card.Visible then
				answer(false)
			end
		end)
	end)
	Net.onClient("Duel.Started", function(opponent: any)
		if typeof(opponent) == "Instance" and opponent:IsA("Player") then
			title.Text = `DUEL vs {opponent.DisplayName}`
			banner.Visible = true
		end
	end)
	Net.onClient("Duel.Ended", function(result: any)
		local text = if result == "won"
			then "You won the duel"
			elseif result == "lost" then "You lost the duel"
			else `Duel over ({tostring(result)})`
		title.Text = text
		task.delay(3, function()
			if title.Text == text then
				banner.Visible = false
			end
		end)
	end)

	Players.PlayerAdded:Connect(watch)
	for _, other in Players:GetPlayers() do
		watch(other)
	end
end

return Duel
