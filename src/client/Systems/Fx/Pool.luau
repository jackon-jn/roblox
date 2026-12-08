--!strict
-- Pools of pre-built emitters, beams, trails and lights, all under workspace.CurrentCamera.Fx.
-- Every acquire returns nil when its cap is reached: the effect is skipped and the game goes on.
-- The folder's attributes LiveEmitters / LiveBeams / LiveTrails / LiveLights show what is in use right now.

local TweenService = game:GetService("TweenService")

local Kits = require(script.Parent.Kits)
local Quality = require(script.Parent.Quality)
local T = require(script.Parent.Textures)

local Pool = {}

local MAX_EMITTERS = 80 -- PC, laptop and iPad budget (phones are not a target)
local MAX_BEAMS = 16
local MAX_TRAILS = 20
local MAX_LIGHTS = 8
local BEAM_TILE = 9 -- studs of beam one copy of the strip texture covers
local BEAM_FLOW = 2.5 -- TextureSpeed of a cored beam

export type Unit = {
	attachment: Attachment,
	emitter: ParticleEmitter,
	spec: Kits.Spec,
	color: Color3?,
	scale: number,
	rate: number, -- particles per second while it is a stream (0 = not streaming)
	carry: number,
}
export type BeamUnit = {
	a0: Attachment,
	a1: Attachment,
	beam: Beam, -- the outer layer, in the effect's colour
	inner: Beam, -- the thin white core; switched off for a look without one
	core: number, -- the core's share of the width (0 = no core)
	age: number,
	life: number,
	sweep: Vector3,
	shape: ((unit: BeamUnit, t: number) -> ())?, -- drives the beam each frame instead of the plain fade (t = 0..1)
	serial: number, -- changes each time the unit is handed out, so a holder can tell it is still theirs
}
export type TrailUnit = { part: Part, trail: Trail }
type LightUnit = { attachment: Attachment, light: PointLight }

local folder: Folder? = nil
local host: Part? = nil
local freeUnits: { [string]: { Unit } } = {}
local freeBeams: { BeamUnit } = {}
local freeTrails: { TrailUnit } = {}
local freeLights: { LightUnit } = {}
local liveBeams: { BeamUnit } = {}
local streams: { Unit } = {}
local live = { Emitters = 0, Beams = 0, Trails = 0, Lights = 0 }

local function count(kind: string, change: number)
	live[kind] += change
	if folder then
		folder:SetAttribute("Live" .. kind, live[kind])
	end
end

-- The folder dies with the camera it sits under; everything pooled in it dies too, so start again.
function Pool.folder(): Folder
	local current = folder
	if current and current.Parent == workspace.CurrentCamera then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "Fx"
	created.Parent = workspace.CurrentCamera
	folder = created
	host = nil
	freeUnits, freeBeams, freeTrails, freeLights, liveBeams, streams = {}, {}, {}, {}, {}, {}
	for kind in live do
		live[kind] = 0
	end
	return created
end

local function hidden(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.one * 0.2
	return part
end

-- An invisible anchored part; a caller that keeps one destroys it itself.
function Pool.part(name: string): Part
	local part = hidden(name)
	part.Parent = Pool.folder()
	return part
end

local function getHost(): Part
	local parent = Pool.folder()
	local current = host
	if current and current.Parent == parent then
		return current
	end
	local created = hidden("Host")
	created.Parent = parent
	host = created
	return created
end

local function sequence(values: { number }, scale: number): NumberSequence
	local points = table.create(#values)
	for index, value in values do
		points[index] = NumberSequenceKeypoint.new((index - 1) / math.max(#values - 1, 1), value * scale)
	end
	return if #points == 1 then NumberSequence.new(values[1] * scale) else NumberSequence.new(points)
end

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new()
local DEFAULT_SHADES: { number } = { 0.6, 0, -0.3 }

local function colors(spec: Kits.Spec, color: Color3): ColorSequence
	local shades: { number } = spec.shades or DEFAULT_SHADES
	local points = table.create(#shades)
	for index, shade in shades do
		local mixed = if shade >= 0 then color:Lerp(WHITE, shade) else color:Lerp(BLACK, -shade)
		points[index] = ColorSequenceKeypoint.new((index - 1) / math.max(#shades - 1, 1), mixed)
	end
	return if #points == 1 then ColorSequence.new(points[1].Value) else ColorSequence.new(points)
end

local function paint(emitter: ParticleEmitter, spec: Kits.Spec, color: Color3, scale: number)
	emitter.Color = colors(spec, spec.tint or color)
	emitter.Size = sequence(spec.size, scale)
	emitter.Speed = NumberRange.new(spec.speed[1] * scale, spec.speed[2] * scale)
end

-- A new emitter built from a spec. Pooled ones come from Pool.acquire; persistent dressing keeps its own.
function Pool.make(spec: Kits.Spec, color: Color3, scale: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = spec.key
	emitter.Enabled = false
	emitter.Texture = spec.texture
	emitter.Rate = spec.rate or 20
	emitter.Lifetime = NumberRange.new(spec.life[1], spec.life[2])
	emitter.Transparency = sequence(spec.alpha or { 0, 0.2, 1 }, 1)
	local spread = spec.spread or 180
	emitter.SpreadAngle = if spec.fan then Vector2.new(180, 0) else Vector2.new(spread, spread)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = spec.accel or Vector3.zero
	emitter.Drag = spec.drag or 0
	if spec.rot then
		emitter.Rotation = NumberRange.new(spec.rot[1], spec.rot[2])
	end
	if spec.rotSpeed then
		emitter.RotSpeed = NumberRange.new(spec.rotSpeed[1], spec.rotSpeed[2])
	end
	emitter.LightEmission = spec.emission or 0.6
	emitter.LockedToPart = spec.locked == true
	emitter.LightInfluence = 0
	emitter.Brightness = spec.brightness or 1.5
	emitter.ZOffset = spec.zOffset or 0
	emitter.Orientation = spec.orient or Enum.ParticleOrientation.FacingCamera
	local grid = T.grid[spec.texture]
	if grid then
		-- a flipbook sheet: once over each particle's life, or looping at 24 fps with a random start frame
		emitter.FlipbookLayout = grid
		emitter.FlipbookMode = if spec.flipbook == false
			then Enum.ParticleFlipbookMode.Loop
			else Enum.ParticleFlipbookMode.OneShot
		emitter.FlipbookFramerate = NumberRange.new(24)
		emitter.FlipbookStartRandom = spec.flipbook == false
	end
	paint(emitter, spec, color, scale)
	return emitter
end

--[[
	Takes an emitter for one effect. It stays the caller's until Pool.release (the sizes and colours of an
	emitter also change its live particles, so two effects never share one).
]]
function Pool.acquire(spec: Kits.Spec, color: Color3, scale: number, life: number?): Unit?
	local parent = getHost()
	if live.Emitters >= MAX_EMITTERS then
		return nil
	end
	local free = freeUnits[spec.key]
	local pooled = if free then table.remove(free) else nil
	local unit: Unit
	if pooled then
		unit = pooled
		if unit.color ~= color or unit.scale ~= scale then
			paint(unit.emitter, spec, color, scale)
			unit.color, unit.scale = color, scale
		end
	else
		local attachment = Instance.new("Attachment")
		local emitter = Pool.make(spec, color, scale)
		emitter.Parent = attachment
		attachment.Parent = parent
		unit = {
			attachment = attachment,
			emitter = emitter,
			spec = spec,
			color = color,
			scale = scale,
			rate = 0,
			carry = 0,
		}
	end
	unit.emitter.Lifetime = if life then NumberRange.new(life) else NumberRange.new(spec.life[1], spec.life[2])
	count("Emitters", 1)
	return unit
end

-- Emitters still free under the cap: signatures draw their extra layers only while plenty are left, so the
-- essential looks of other players' casts are never starved.
function Pool.spare(): number
	return MAX_EMITTERS - live.Emitters
end

function Pool.release(unit: Unit)
	if unit.attachment.Parent ~= host then
		return -- its folder went away with the old camera; the counters were reset with it
	end
	count("Emitters", -1)
	local free = freeUnits[unit.spec.key] or {}
	freeUnits[unit.spec.key] = free
	table.insert(free, unit)
end

-- Stops a stream and returns the emitter once its last particles are gone.
function Pool.finish(unit: Unit)
	if unit.rate > 0 then
		unit.rate = 0
		local index = table.find(streams, unit)
		if index then
			table.remove(streams, index)
		end
	end
	task.delay(unit.emitter.Lifetime.Max + 0.05, Pool.release, unit)
end

-- One burst of `amount` particles at `cframe` (particles leave along its up axis).
function Pool.burst(spec: Kits.Spec, cframe: CFrame, color: Color3, scale: number, amount: number, life: number?)
	local unit = Pool.acquire(spec, color, scale, life)
	if unit then
		unit.attachment.WorldCFrame = cframe
		unit.emitter:Emit(amount)
		Pool.finish(unit)
	end
end

--[[
	A burst whose particles fly along `cframe`'s up axis at between `slow` and `fast` studs per second, whatever
	speed the spec has: with a spec that does not spread, they string out along a line (the lights down a beam).
]]
function Pool.shoot(
	spec: Kits.Spec,
	cframe: CFrame,
	color: Color3,
	scale: number,
	amount: number,
	slow: number,
	fast: number
)
	local unit = Pool.acquire(spec, color, scale)
	if unit then
		unit.attachment.WorldCFrame = cframe
		unit.emitter.Speed = NumberRange.new(slow, fast)
		unit.scale = -1 -- not the spec's speed any more: repaint at the next use
		unit.emitter:Emit(amount)
		Pool.finish(unit)
	end
end

--[[
	A continuous stream; the caller moves unit.attachment and ends it with Pool.finish. Pool.step emits it by
	hand: the engine thins out an emitter's own Rate at low graphics quality, which would hide bolts and cast
	tells exactly where they matter.
]]
function Pool.stream(spec: Kits.Spec, cframe: CFrame, color: Color3, scale: number, rate: number?): Unit?
	local unit = Pool.acquire(spec, color, scale)
	if unit then
		unit.attachment.WorldCFrame = cframe
		unit.rate = rate or spec.rate or 20
		unit.carry = 1 -- the first particle appears at once
		table.insert(streams, unit)
	end
	return unit
end

-- Sets how see-through a live beam is (0 = solid) and, if given, its width. A cored beam fades out at both ends.
function Pool.shapeBeam(unit: BeamUnit, alpha: number, width: number?)
	local fade = NumberSequence.new(alpha)
	if unit.core > 0 then
		fade = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.07, alpha),
			NumberSequenceKeypoint.new(0.93, alpha),
			NumberSequenceKeypoint.new(1, 1),
		})
		unit.inner.Transparency = fade
	end
	unit.beam.Transparency = fade
	if width then
		unit.beam.Width0, unit.beam.Width1 = width, width
		unit.inner.Width0, unit.inner.Width1 = width * unit.core, width * unit.core
	end
end

--[[
	A textured beam from one CFrame to another that fades out over `life` seconds. `sweep` moves it (studs per
	second). A flat beam lies in the plane of its ends. `shape` replaces the fade: it is called every frame and
	may move the ends or call Pool.shapeBeam (aim lines, tethers, channelled beams). A look with a core is drawn
	as two Beam instances on the same pair of ends; it still counts as one beam.
]]
function Pool.beam(
	from: CFrame,
	to: CFrame,
	look: Kits.BeamLook,
	color: Color3,
	life: number,
	flat: boolean?,
	sweep: Vector3?,
	shape: ((unit: BeamUnit, t: number) -> ())?
): BeamUnit?
	local parent = getHost()
	if live.Beams >= MAX_BEAMS then
		return nil
	end
	local unit: BeamUnit
	local pooledBeam = table.remove(freeBeams)
	if pooledBeam then
		unit = pooledBeam
	else
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Parent, a1.Parent = parent, parent
		local function layer(emission: number): Beam
			local beam = Instance.new("Beam")
			beam.LightEmission = emission
			beam.LightInfluence = 0
			beam.Brightness = 2
			beam.Segments = 10
			beam.Attachment0, beam.Attachment1 = a0, a1
			beam.Parent = parent
			return beam
		end
		local inner = layer(1)
		inner.Color = ColorSequence.new(WHITE)
		inner.ZOffset = 0.05
		inner.TextureMode, inner.TextureLength, inner.TextureSpeed = Enum.TextureMode.Wrap, BEAM_TILE, BEAM_FLOW
		unit = {
			a0 = a0,
			a1 = a1,
			beam = layer(0.6),
			inner = inner,
			core = 0,
			age = 0,
			life = life,
			sweep = Vector3.zero,
			serial = 0,
		}
	end
	local beam, inner = unit.beam, unit.inner
	local core = look.core or 0
	unit.a0.WorldCFrame, unit.a1.WorldCFrame = from, to
	unit.age, unit.life, unit.sweep = 0, life, sweep or Vector3.zero
	unit.shape = shape
	unit.core = core
	unit.serial += 1
	beam.Texture = look.texture
	-- a cored beam is a strip of light that flows toward its far end; any other texture is stretched once
	beam.TextureMode = if core > 0 then Enum.TextureMode.Wrap else Enum.TextureMode.Stretch
	beam.TextureLength = if core > 0 then BEAM_TILE else 1
	beam.TextureSpeed = if core > 0 then BEAM_FLOW else 0
	beam.CurveSize0 = (math.random() * 2 - 1) * look.jitter
	beam.CurveSize1 = (math.random() * 2 - 1) * look.jitter
	beam.FaceCamera = not flat
	beam.Color = ColorSequence.new(color:Lerp(WHITE, 0.2), color)
	beam.Enabled = true
	inner.Enabled = core > 0
	if core > 0 then
		inner.Texture = look.texture
		inner.CurveSize0, inner.CurveSize1 = beam.CurveSize0, beam.CurveSize1
		inner.FaceCamera = not flat
	end
	Pool.shapeBeam(unit, 0, look.width)
	count("Beams", 1)
	table.insert(liveBeams, unit)
	return unit
end

-- Feeds the streams and fades and moves the live beams; call once per frame.
function Pool.step(dt: number)
	-- after a frame hitch a stream catches up by at most 0.1 s, not with one big burst in one spot
	local streamDt = math.min(dt, 0.1)
	for _, unit in streams do
		unit.carry += unit.rate * streamDt
		local amount = math.floor(unit.carry)
		if amount > 0 then
			unit.carry -= amount
			unit.emitter:Emit(amount)
		end
	end
	for index = #liveBeams, 1, -1 do
		local unit = liveBeams[index]
		unit.age += dt
		if unit.age >= unit.life then
			unit.beam.Enabled = false
			unit.inner.Enabled = false
			table.remove(liveBeams, index)
			count("Beams", -1)
			table.insert(freeBeams, unit)
		else
			local shape = unit.shape
			if shape then
				shape(unit, unit.age / unit.life)
			else
				Pool.shapeBeam(unit, (unit.age / unit.life) ^ 2)
			end
			if unit.sweep ~= Vector3.zero then
				local move = unit.sweep * dt
				unit.a0.WorldPosition += move
				unit.a1.WorldPosition += move
			end
		end
	end
end

-- A moving point that leaves a soft streak of light behind it (bolts). Move `part`; give it back with Pool.dropTrail.
function Pool.trail(position: Vector3, color: Color3, width: number, life: number): TrailUnit?
	local parent = Pool.folder()
	if live.Trails >= MAX_TRAILS then
		return nil
	end
	local unit: TrailUnit
	local pooledTrail = table.remove(freeTrails)
	if pooledTrail then
		unit = pooledTrail
	else
		local part = hidden("Trail")
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.FaceCamera = true
		trail.Texture = Kits.RAY
		trail.TextureMode = Enum.TextureMode.Stretch
		trail.TextureLength = 1
		trail.LightEmission = 0.6
		trail.LightInfluence = 0
		trail.Brightness = 2
		trail.Transparency = NumberSequence.new(0.2, 1)
		trail.WidthScale = NumberSequence.new(1, 0.35)
		a0.Parent, a1.Parent, trail.Parent = part, part, part
		unit = { part = part, trail = trail }
	end
	local trail = unit.trail
	trail.Enabled = false -- no streak from where the pooled part was last
	unit.part.Position = position
	trail:Clear();
	(trail.Attachment0 :: Attachment).Position = Vector3.new(0, width / 2, 0);
	(trail.Attachment1 :: Attachment).Position = Vector3.new(0, -width / 2, 0)
	trail.Lifetime = life
	trail.Color = ColorSequence.new(color:Lerp(WHITE, 0.25), color)
	unit.part.Parent = parent
	trail.Enabled = true
	count("Trails", 1)
	return unit
end

function Pool.dropTrail(unit: TrailUnit)
	unit.trail.Enabled = false
	if unit.part.Parent ~= folder then
		return
	end
	task.delay(unit.trail.Lifetime, function()
		if unit.part.Parent == folder then
			unit.part.Parent = nil
			count("Trails", -1)
			table.insert(freeTrails, unit)
		end
	end)
end

-- A short flash of light (not on low graphics: dynamic lights are the first thing a weak device cannot afford).
function Pool.flash(position: Vector3, color: Color3, range: number)
	if not Quality.extras() or live.Lights >= MAX_LIGHTS then
		return
	end
	local parent = getHost()
	local unit: LightUnit
	local pooledLight = table.remove(freeLights)
	if pooledLight then
		unit = pooledLight
	else
		local attachment = Instance.new("Attachment")
		local light = Instance.new("PointLight")
		light.Shadows = false
		light.Parent = attachment
		attachment.Parent = parent
		unit = { attachment = attachment, light = light }
	end
	local light = unit.light
	unit.attachment.WorldPosition = position
	light.Color = color
	light.Range = math.clamp(range, 8, 24)
	light.Brightness = 3
	light.Enabled = true
	count("Lights", 1)
	TweenService:Create(light, TweenInfo.new(0.25), { Brightness = 0 }):Play()
	task.delay(0.25, function()
		light.Enabled = false
		if unit.attachment.Parent == host then
			count("Lights", -1)
			table.insert(freeLights, unit)
		end
	end)
end

return Pool
