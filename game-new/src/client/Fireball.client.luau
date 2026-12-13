--!strict
-- Fireball input and sending. Q starts a charge; a tap (under TAP_TIME) latches it and it grows while you move.
-- Left click throws far, right click lobs a close crater, a second Q press throws. Holding Q and letting go throws.
-- The client only sends intent (an aim point and lob or not); the server owns the clock, damage and hits.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Fireball.Config)
local Feel = require(script.Parent.FireballFx.Feel)
local Kit = require(script.Parent.FireballFx.Kit)
local LeashedSun = require(script.Parent.FireballFx.LeashedSun)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("FireballRemotes")
local castRemote = remotes:WaitForChild("Cast") :: RemoteEvent
local releaseRemote = remotes:WaitForChild("Release") :: RemoteEvent
local fxRemote = remotes:WaitForChild("Fx") :: RemoteEvent

Kit.start()
Feel.start()
LeashedSun.start()

local charging = false
local latched = false
local keyHeld = false
local downAt = 0
local chargeId = 0 -- bumps on every cast so an old timeout cannot reset a new charge

-- Hint label near the cursor, only while charging ----------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "FireballHint"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")
local hint = Instance.new("TextLabel")
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.GothamBlack
hint.TextSize = 14
hint.TextColor3 = Color3.fromRGB(255, 205, 70)
hint.TextStrokeTransparency = 0.3
hint.Size = UDim2.fromOffset(160, 18)
hint.Text = "CLICK THROW   RIGHT-CLICK LOB"
hint.Parent = gui

UserInputService.InputChanged:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		hint.Position = UDim2.fromOffset(input.Position.X - 80, input.Position.Y + 36)
	end
end)

local function setCharging(on: boolean)
	charging = on
	if not on then
		latched, keyHeld = false, false
	end
	gui.Enabled = on and UserInputService.MouseEnabled
end

-- Aim: the point under the pointer (or screen centre on touch) ------------------------------------------------------
local function aimPoint(): Vector3?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local at = if UserInputService.MouseEnabled then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
	local ray = camera:ViewportPointToRay(at.X, at.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: any, camera }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * Config.AIM_RANGE, params)
	return if hit then hit.Position else ray.Origin + ray.Direction * Config.AIM_RANGE
end

local function release(lob: boolean)
	if not charging then
		return
	end
	local aim = aimPoint()
	if aim == nil then
		return
	end
	setCharging(false)
	releaseRemote:FireServer(aim, lob)
end

local function begin()
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local aim = aimPoint()
	if humanoid == nil or humanoid.Health <= 0 or aim == nil then
		return
	end
	setCharging(true)
	keyHeld, downAt = true, os.clock()
	chargeId += 1
	local id = chargeId
	castRemote:FireServer(aim)
	-- if the server never answers, do not stay stuck in a charge
	task.delay(Config.WINDUP + Config.MAX_HOLD + 2, function()
		if charging and chargeId == id then
			setCharging(false)
		end
	end)
end

UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
	if processed then
		return
	end
	if input.KeyCode == Config.KEY then
		if not charging then
			begin()
		elseif latched then
			release(false)
		end
	elseif charging and input.UserInputType == Enum.UserInputType.MouseButton1 then
		release(false)
	elseif charging and input.UserInputType == Enum.UserInputType.MouseButton2 then
		release(true)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.KeyCode ~= Config.KEY or not keyHeld or not charging then
		return
	end
	keyHeld = false
	if os.clock() - downAt < Config.TAP_TIME then
		latched = true
	else
		release(false)
	end
end)

-- Never trip or ragdoll ----------------------------------------------------------------------------------------------
local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	setCharging(false)
end
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

-- Messages from the server ---------------------------------------------------------------------------------------------
local function slide(displacement: Vector3, seconds: number)
	local root = if player.Character then player.Character.PrimaryPart else nil
	if root == nil then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.MaxForce = 1e6
	velocity.VectorVelocity = displacement / seconds
	velocity.Parent = root
	task.delay(seconds, function()
		velocity:Destroy()
		attachment:Destroy()
	end)
end

fxRemote.OnClientEvent:Connect(function(kind: unknown, payload: unknown)
	if type(kind) ~= "string" or type(payload) ~= "table" then
		return
	end
	local fx = payload :: any
	if kind == "Shove" then
		if typeof(fx.displacement) == "Vector3" and type(fx.seconds) == "number" and fx.seconds > 0 then
			slide(fx.displacement, math.min(fx.seconds, 1))
		end
		return
	end
	if kind == "Denied" then
		setCharging(false)
		return
	end
	if (kind == "End" or kind == "Throw") and fx.caster == player.Character then
		setCharging(false)
	end
	LeashedSun.handle(kind, fx)
end)
