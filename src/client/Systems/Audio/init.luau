--!strict
-- Audio (client only, no remotes): area ambience beds, UI sounds, reward and hurt/death sounds, and the
-- master/music/effects volumes. Uses the Audio API: every AudioPlayer is wired through a bus fader
-- (music or sfx) into one master fader and the AudioDeviceOutput.
-- Combat hit/whoosh sounds already live in Fx (Fx/Sfx.luau); this system does not duplicate them.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Panel = require(script.Panel)
local Settings = require(script.Settings)
local SoundBank = require(script.SoundBank)
local Zones = require(script.Zones)

local Audio = {}

local MAX_VOICES = 6 -- one-shots playing at once (phone budget); extra ones are skipped
local FADE_SECONDS = 2.5 -- ambience crossfade
local ZONE_CHECK_SECONDS = 0.5
local COOLDOWN = { xp_tick = 0.25, player_hurt = 0.5, enemy_death = 0.15, ui_click = 0.05 } -- seconds per role

-- Tagged world parts that define a zone, with the radius used when the part has no Radius attribute.
local ZONE_TAGS = {
	{ tag = "SafeZone", kind = "town", radius = 240 },
	{ tag = "BanditCamp", kind = "camp", radius = 50 },
	{ tag = "DungeonEntrance", kind = "cave", radius = 60 },
}

local player = Players.LocalPlayer
local root = Instance.new("Folder")
root.Name = "Audio"
local buses: { [string]: AudioFader } = {}
local effects = Instance.new("SoundGroup")
effects.Name = "Effects"
local voices = 0
local lastPlayed: { [string]: number } = {}
local bed: { name: string, fader: AudioFader, player: AudioPlayer }? = nil
local zoneParts: { [BasePart]: Zones.Zone } = {}

local function wire(source: Instance, target: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = root
end

local function newFader(name: string, target: Instance?): AudioFader
	local fader = Instance.new("AudioFader")
	fader.Name = name
	fader.Parent = root
	if target then
		wire(fader, target)
	end
	return fader
end

local function applyVolumes()
	local values = Settings.get()
	buses.master.Volume = values.master
	buses.music.Volume = values.music
	buses.sfx.Volume = values.sfx
	-- Fx's combat Sounds join this group (Fx/Sfx.luau), so the effects slider reaches them too.
	effects.Volume = values.master * values.sfx
end

-- Sound can never break the game: a bad id or a missing role is silence.
local function newPlayer(entry: SoundBank.Entry, target: Instance): AudioPlayer
	local p = Instance.new("AudioPlayer")
	p.Asset = `rbxassetid://{entry.id}`
	p.Looping = entry.looped
	p.Volume = entry.volume
	p.Parent = root
	wire(p, target)
	return p
end

function Audio.play(role: string, pitch: number?)
	local entry = SoundBank[role]
	if not entry or entry.looped then
		return
	end
	local now = os.clock()
	if now - (lastPlayed[role] or 0) < (COOLDOWN[role] or 0) or voices >= MAX_VOICES then
		return
	end
	lastPlayed[role] = now
	voices += 1
	local ok = pcall(function()
		local p = newPlayer(entry, buses.sfx)
		p.PlaybackSpeed = pitch or (0.95 + math.random() * 0.1)
		local done = false
		local function finish()
			if not done then
				done = true
				voices -= 1
				p:Destroy()
			end
		end
		p.Ended:Connect(finish)
		task.delay(entry.length / p.PlaybackSpeed + 1, finish) -- Ended can be missed if the asset never loads
		p:Play()
	end)
	if not ok then
		voices -= 1
	end
end

local function setBed(name: string)
	if bed and bed.name == name then
		return
	end
	local old = bed
	bed = nil
	local entry = SoundBank["amb_" .. name]
	if entry then
		local ok, made = pcall(function()
			local fader = newFader("Bed_" .. name, buses.music)
			fader.Volume = 0
			local p = newPlayer(entry, fader)
			p:Play()
			TweenService:Create(fader, TweenInfo.new(FADE_SECONDS), { Volume = 1 }):Play()
			return { name = name, fader = fader, player = p }
		end)
		if ok then
			bed = made
		end
	end
	if old then
		local tween = TweenService:Create(old.fader, TweenInfo.new(FADE_SECONDS), { Volume = 0 })
		tween.Completed:Once(function()
			old.player:Destroy()
			old.fader:Destroy()
		end)
		tween:Play()
	end
end

local function zoneFor(kind: string, defaultRadius: number, part: BasePart)
	local radius = part:GetAttribute("Radius")
	zoneParts[part] = {
		kind = kind,
		position = part.Position,
		radius = if type(radius) == "number" then radius else defaultRadius,
	}
end

local function watchZones()
	for _, def in ZONE_TAGS do
		local function add(part: Instance)
			if part:IsA("BasePart") then
				zoneFor(def.kind, def.radius, part)
			end
		end
		for _, part in CollectionService:GetTagged(def.tag) do
			add(part)
		end
		CollectionService:GetInstanceAddedSignal(def.tag):Connect(add)
		CollectionService:GetInstanceRemovedSignal(def.tag):Connect(function(part)
			zoneParts[part :: BasePart] = nil
		end)
	end
	task.spawn(function()
		while true do
			local character = player.Character
			local rootPart = character and character:FindFirstChild("HumanoidRootPart")
			if rootPart and rootPart:IsA("BasePart") then
				local list = {}
				for _, zone in zoneParts do
					table.insert(list, zone)
				end
				setBed(Zones.pick(rootPart.Position, list))
			end
			task.wait(ZONE_CHECK_SECONDS)
		end
	end)
end

-- A bigger panel opening or closing: a direct child of a ScreenGui, wide enough not to be a HUD meter.
local function isPanel(gui: Instance): boolean
	return gui:IsA("GuiObject") and gui.Parent ~= nil and gui.Parent:IsA("ScreenGui") and gui.AbsoluteSize.X >= 200
end

local function watchUi()
	local playerGui = player:WaitForChild("PlayerGui")
	local function watch(d: Instance)
		if d:IsA("GuiButton") then
			d.Activated:Connect(function()
				Audio.play("ui_click")
			end)
		elseif d:IsA("Frame") and d.Parent and d.Parent:IsA("ScreenGui") and d.Parent.Name ~= "Audio" then
			d:GetPropertyChangedSignal("Visible"):Connect(function()
				if isPanel(d) then
					Audio.play(if d.Visible then "ui_open" else "ui_close")
				end
			end)
		end
	end
	for _, d in playerGui:GetDescendants() do
		watch(d)
	end
	playerGui.DescendantAdded:Connect(watch)
end

local function onIncrease(name: string, role: string)
	local last = player:GetAttribute(name)
	player:GetAttributeChangedSignal(name):Connect(function()
		local value = player:GetAttribute(name)
		if type(value) == "number" and type(last) == "number" and value > last then
			Audio.play(role, 1)
		end
		last = value
	end)
end

local function watchHurt(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	local last = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		if health < last and health > 0 then
			Audio.play("player_hurt")
		end
		last = health
	end)
end

local function watchEnemy(enemy: Instance)
	local humanoid = enemy:FindFirstChildOfClass("Humanoid") or enemy:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Once(function()
			Audio.play("enemy_death")
		end)
	end
end

function Audio.start()
	for _, name in { "master", "music", "sfx" } do
		buses[name] = newFader(name)
	end
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = root
	wire(buses.master, output)
	wire(buses.music, buses.master)
	wire(buses.sfx, buses.master)
	root.Parent = SoundService
	effects.Parent = SoundService
	Settings.load()
	applyVolumes()
	Settings.changed:Connect(applyVolumes)
	Panel.build()

	watchZones()
	watchUi()
	onIncrease("Xp", "xp_tick")
	onIncrease("Gold", "gold_pickup")
	onIncrease("Level", "level_up")
	if player.Character then
		task.spawn(watchHurt, player.Character)
	end
	player.CharacterAdded:Connect(watchHurt)
	for _, enemy in CollectionService:GetTagged("Enemy") do
		task.spawn(watchEnemy, enemy)
	end
	CollectionService:GetInstanceAddedSignal("Enemy"):Connect(watchEnemy)
end

return Audio
