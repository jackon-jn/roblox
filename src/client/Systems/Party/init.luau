--!strict
-- Co-op on this player's screen: a party panel (members, invite buttons for other players, Leave), the invite
-- card with Accept / Decline, a "Revive" hold prompt on downed teammates, a downed countdown and the revive
-- bar. The server (Systems/Party) decides everything; this only asks and shows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Theme = require(script.Parent.Parent.Theme)

local Party = {}

local player = Players.LocalPlayer

type State = { leader: number, members: { { userId: number, name: string } } }

local function addRevivePrompt(other: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root == nil or not root:IsA("BasePart") or root:FindFirstChild("RevivePrompt") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RevivePrompt"
	prompt.ActionText = "Revive"
	prompt.ObjectText = other.DisplayName
	prompt.HoldDuration = 0.5 -- the server's 3 s hold is what counts
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Enabled = character:GetAttribute("Downed") == true
	character:GetAttributeChangedSignal("Downed"):Connect(function()
		prompt.Enabled = character:GetAttribute("Downed") == true
	end)
	prompt.Triggered:Connect(function()
		Net.fireServer("Party.ReviveStart", other.UserId)
	end)
	prompt.PromptButtonHoldEnded:Connect(function()
		Net.fireServer("Party.ReviveCancel")
	end)
	prompt.Parent = root
end

local function watch(other: Player)
	if other == player then
		return
	end
	other.CharacterAdded:Connect(function(character)
		addRevivePrompt(other, character)
	end)
	if other.Character then
		task.spawn(addRevivePrompt, other, other.Character)
	end
end

function Party.start()
	local gui = Theme.screen("Party", 5)

	-- party panel
	local panel = Theme.panel(gui, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(170, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	Theme.pad(panel, 8)
	Theme.list(panel, Enum.FillDirection.Vertical)
	local rows = Theme.box(panel, { Size = UDim2.fromScale(1, 0), AutomaticSize = Enum.AutomaticSize.Y })
	Theme.list(rows, Enum.FillDirection.Vertical, 4)

	local state: State? = nil
	local function refresh()
		Theme.clear(rows)
		Theme.label(rows, if state then "Party" else "Invite to party", {
			Size = UDim2.new(1, 0, 0, 20),
			FontFace = Theme.font.bold,
			TextColor3 = Theme.color.gold,
			LayoutOrder = 0,
		})
		local inParty: { [number]: boolean } = {}
		if state then
			for _, member in state.members do
				inParty[member.userId] = true
				Theme.label(rows, member.name .. (if member.userId == state.leader then " *" else ""), {
					Size = UDim2.new(1, 0, 0, 20),
					TextXAlignment = Enum.TextXAlignment.Left,
					LayoutOrder = 1,
				})
			end
		end
		local canInvite = state == nil or state.leader == player.UserId
		if canInvite then
			for _, other in Players:GetPlayers() do
				if other ~= player and not inParty[other.UserId] then
					local invite = Theme.button(rows, "Invite " .. other.DisplayName, {
						Size = UDim2.new(1, 0, 0, Theme.size.row),
						LayoutOrder = 2,
					})
					Theme.fitText(invite)
					invite.Activated:Connect(function()
						Net.fireServer("Party.Invite", other.UserId)
					end)
				end
			end
		end
		if state then
			local leave = Theme.button(rows, "Leave", { Size = UDim2.new(1, 0, 0, Theme.size.row), LayoutOrder = 3 })
			leave.Activated:Connect(function()
				Net.fireServer("Party.Leave")
			end)
		end
	end
	refresh()

	-- invite card
	local card = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 150),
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
	local inviterId = 0
	local inviteToken = 0
	accept.Activated:Connect(function()
		Net.fireServer("Party.Accept", inviterId)
		card.Visible = false
	end)
	decline.Activated:Connect(function()
		card.Visible = false
	end)

	-- downed countdown and revive bar
	local status = Theme.panel(gui, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -120),
		Size = UDim2.fromOffset(280, 52),
		Visible = false,
	})
	Theme.pad(status, 8)
	local statusText = Theme.label(status, "", {
		Size = UDim2.new(1, 0, 0, 22),
		FontFace = Theme.font.bold,
		TextSize = Theme.size.heading,
	})
	local _, reviveFill = Theme.bar(status, Theme.color.stamina, {
		Position = UDim2.new(0, 0, 1, -14),
		Size = UDim2.new(1, 0, 0, 12),
	})
	reviveFill.Size = UDim2.fromScale(0, 1)
	local reviveToken = 0

	local function updateDowned()
		local character = player.Character
		local until_ = if character then character:GetAttribute("DownedUntil") else nil
		if character and character:GetAttribute("Downed") == true and type(until_) == "number" then
			status.Visible = true
			task.spawn(function()
				while character:GetAttribute("Downed") == true do
					statusText.Text = `Downed: {math.max(0, math.ceil(until_ - workspace:GetServerTimeNow()))}s`
					task.wait(0.2)
				end
				status.Visible = false
			end)
		else
			status.Visible = false
		end
	end
	player.CharacterAdded:Connect(function(character)
		character:GetAttributeChangedSignal("Downed"):Connect(updateDowned)
	end)
	if player.Character then
		player.Character:GetAttributeChangedSignal("Downed"):Connect(updateDowned)
	end

	Net.onClient("Party.State", function(data: any)
		state = if type(data) == "table" then data :: State else nil
		refresh()
	end)
	Net.onClient("Party.Invited", function(data: any)
		if type(data) ~= "table" or type(data.userId) ~= "number" then
			return
		end
		inviterId = data.userId
		inviteToken += 1
		local token = inviteToken
		question.Text = `{tostring(data.name)} invites you to a party`
		card.Visible = true
		task.delay(60, function()
			if inviteToken == token then
				card.Visible = false
			end
		end)
	end)
	Net.onClient("Party.Revive", function(data: any)
		reviveToken += 1
		local token = reviveToken
		if type(data) ~= "table" or type(data.duration) ~= "number" then
			reviveFill.Size = UDim2.fromScale(0, 1)
			if player.Character and player.Character:GetAttribute("Downed") ~= true then
				status.Visible = false
			end
			return
		end
		status.Visible = true
		statusText.Text = if data.target == player.UserId then "Being revived..." else "Reviving..."
		local startedAt = os.clock()
		task.spawn(function()
			while reviveToken == token do
				reviveFill.Size = UDim2.fromScale(math.min(1, (os.clock() - startedAt) / data.duration), 1)
				task.wait(0.05)
			end
		end)
	end)

	Players.PlayerAdded:Connect(function(other)
		watch(other)
		refresh()
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	for _, other in Players:GetPlayers() do
		watch(other)
	end
end

return Party
