--!strict
-- Combat sound: Sfx.play (3D one-shot), Sfx.loop (3D loop with a fading stop) and Sfx.ui (2D).
-- Roles and asset ids live in SoundBank; callers only ever name a role.
-- Sounds are pooled under workspace.CurrentCamera.Sfx, at most MAX_LIVE at once (extra ones are skipped).
-- Sound can never break an effect: every entry point is pcall-wrapped, and a bad id is just silence.

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local SoundBank = require(script.Parent.SoundBank)

local Sfx = {}

local MAX_LIVE = 24
local ROLL_MIN = 12 -- studs at full volume
local ROLL_MAX = 120 -- studs where a sound is gone
local FADE = 0.25 -- default seconds for a loop's stop and for options.duration

export type Options = {
	volume: number?, -- multiplies the bank volume
	pitch: number?, -- multiplies the random pitch
	duration: number?, -- fade out after this many seconds (a 1 s rumble from a 5 s clip)
}
export type Handle = { stop: (self: Handle, fade: number?) -> () }
type Target = Vector3 | Instance | nil -- nil = 2D

type Unit = {
	attachment: Attachment,
	sound: Sound,
	serial: number, -- changes each time the unit is handed out, so a late fade can tell it was reused
	endsAt: number, -- os.clock() when a one-shot is over; math.huge for a loop
}

local NO_HANDLE: Handle = { stop = function() end }

-- Local test files (unpublished, PlaceId 0, opened in Studio for automated tests) play no combat sound: the user
-- works next to them and hears every test otherwise. Published places (Test and the real game) are unaffected.
local SILENT = game:GetService("RunService"):IsStudio() and game.PlaceId == 0

local folder: Folder? = nil
local host: Part? = nil
local free: { Unit } = {}
local live: { Unit } = {}
local lastVariant: { [string]: number } = {}
local preloaded = false

-- The folder dies with the camera it sits under; everything pooled in it dies too, so start again.
local function getHost(): (Folder, Part)
	local currentFolder, currentHost = folder, host
	if currentFolder and currentHost and currentFolder.Parent == workspace.CurrentCamera then
		return currentFolder, currentHost
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "Sfx"
	local newHost = Instance.new("Part")
	newHost.Name = "Host"
	newHost.Anchored = true
	newHost.CanCollide = false
	newHost.CanQuery = false
	newHost.CanTouch = false
	newHost.Transparency = 1
	newHost.Size = Vector3.one * 0.2
	newHost.CFrame = CFrame.identity
	newHost.Parent = newFolder
	newFolder.Parent = workspace.CurrentCamera
	folder, host, free, live = newFolder, newHost, {}, {}
	return newFolder, newHost
end

local function release(unit: Unit)
	unit.serial += 1
	unit.sound:Stop()
	if host and unit.attachment.Parent and unit.sound.Parent then
		unit.attachment.Parent = host
		unit.sound.Parent = unit.attachment
		table.insert(free, unit)
	end -- otherwise the part it rode on was destroyed and took it along: forget it
end

-- Returns finished one-shots (and anything destroyed with its parent) to the pool.
local function sweep()
	local now = os.clock()
	for index = #live, 1, -1 do
		local unit = live[index]
		if now >= unit.endsAt or unit.sound.Parent == nil or unit.attachment.Parent == nil then
			table.remove(live, index)
			release(unit)
		end
	end
end

local function fadeOut(unit: Unit, seconds: number)
	local serial = unit.serial
	TweenService:Create(unit.sound, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Volume = 0 }):Play()
	task.delay(seconds, function()
		local index = table.find(live, unit)
		if index and unit.serial == serial then
			table.remove(live, index)
			release(unit)
		end
	end)
end

local function start(role: string, at: Target, looped: boolean, options: Options?): Unit?
	local variants = SoundBank[role]
	if not variants or #variants == 0 then
		return nil
	end
	local parent, hostPart = getHost()
	Sfx.preload()
	sweep()
	if #live >= MAX_LIVE then
		return nil
	end

	-- Never the same variant twice in a row.
	local index = math.random(#variants)
	if index == lastVariant[role] then
		index = index % #variants + 1
	end
	lastVariant[role] = index
	local variant = variants[index]

	local pooled = table.remove(free)
	local unit: Unit
	if pooled then
		unit = pooled
	else
		local sound = Instance.new("Sound")
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = ROLL_MIN
		sound.RollOffMaxDistance = ROLL_MAX
		unit = { attachment = Instance.new("Attachment"), sound = sound, serial = 0, endsAt = 0 }
	end
	local attachment, sound = unit.attachment, unit.sound
	sound.SoundGroup = SoundService:FindFirstChild("Effects") :: SoundGroup? -- Audio's effects slider; nil if absent

	-- A part carries the sound along; anything else is a fixed point; no target is 2D.
	if typeof(at) == "Instance" and at:IsA("BasePart") then
		attachment.Parent = at
		attachment.Position = Vector3.zero
		sound.Parent = attachment
	elseif at ~= nil then
		local position = if typeof(at) == "Vector3"
			then at
			elseif at:IsA("Attachment") then at.WorldPosition
			elseif at:IsA("PVInstance") then at:GetPivot().Position
			else hostPart.Position
		attachment.Parent = hostPart
		attachment.WorldPosition = position
		sound.Parent = attachment
	else
		attachment.Parent = hostPart
		sound.Parent = parent -- not under a part or attachment = heard everywhere
	end

	local pitch = (variant.pitchMin + math.random() * (variant.pitchMax - variant.pitchMin))
		* (if options and options.pitch then options.pitch else 1)
	sound.SoundId = "rbxassetid://" .. variant.id
	sound.Volume = variant.volume * (if options and options.volume then options.volume else 1)
	sound.PlaybackSpeed = pitch
	sound.Looped = looped
	sound.TimePosition = if looped then 0 else variant.skip -- Play() starts from the last TimePosition set
	sound:Play()

	unit.serial += 1
	unit.endsAt = if looped then math.huge else os.clock() + (variant.length - variant.skip) / pitch + 0.1
	table.insert(live, unit)
	if options and options.duration then
		local serial = unit.serial
		task.delay(options.duration, function()
			if unit.serial == serial then
				fadeOut(unit, FADE)
			end
		end)
	end
	return unit
end

-- Loads every bank sound once so the first cast is not late or silent. Safe to call any time.
function Sfx.preload()
	if preloaded then
		return
	end
	preloaded = true
	task.spawn(pcall, function()
		-- Sound instances, not id strings: a bare string is fetched as an image ("Asset type does not match")
		local sounds: { Instance } = {}
		for _, variants in SoundBank do
			for _, variant in variants do
				local sound = Instance.new("Sound")
				sound.SoundId = "rbxassetid://" .. variant.id
				table.insert(sounds, sound)
			end
		end
		ContentProvider:PreloadAsync(sounds)
	end)
end

-- A 3D one-shot at a point, or riding a part. Skipped when MAX_LIVE sounds are already playing.
function Sfx.play(role: string, at: Vector3 | Instance, options: Options?)
	if SILENT then
		return
	end
	pcall(start, role, at, false, options)
end

-- A 2D one-shot (menus, the local player's own feedback).
function Sfx.ui(role: string, options: Options?)
	if SILENT then
		return
	end
	pcall(start, role, nil, false, options)
end

-- A 3D loop. Always returns a handle; handle:stop(fade?) fades it out (default FADE seconds).
function Sfx.loop(role: string, at: Vector3 | Instance, options: Options?): Handle
	if SILENT then
		return NO_HANDLE
	end
	local ok, unit = pcall(start, role, at, true, options)
	if not ok or not unit then
		return NO_HANDLE
	end
	local serial = unit.serial
	return {
		stop = function(_self: Handle, fade: number?)
			if unit.serial == serial then
				serial = -1 -- a second stop does nothing
				pcall(fadeOut, unit, fade or FADE)
			end
		end,
	}
end

return Sfx
