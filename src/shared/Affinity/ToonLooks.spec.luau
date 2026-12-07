--!strict
-- Headless spec for ToonLooks: every entry belongs to a real affinity and body and has valid asset ids and attachments.
local Affinities = require(script.Parent.Affinities)
local ToonLooks = require(script.Parent.ToonLooks)

local BODIES = { Boy = true, Girl = true }
local ATTACHMENTS = {
	HatAttachment = true,
	HairAttachment = true,
	FaceFrontAttachment = true,
	FaceCenterAttachment = true,
	NeckAttachment = true,
	BodyBackAttachment = true,
	BodyFrontAttachment = true,
	WaistBackAttachment = true,
	WaistFrontAttachment = true,
	WaistCenterAttachment = true,
	LeftShoulderAttachment = true,
	RightShoulderAttachment = true,
	LeftFootAttachment = true,
	RightFootAttachment = true,
}

local function isAsset(value: string): boolean
	return string.match(value, "^rbxassetid://%d+$") ~= nil
end

local checked = 0
for id, byBody in ToonLooks do
	assert(Affinities.byId[id] ~= nil, `ToonLooks: unknown affinity {id}`)
	for body, look in byBody do
		local where = `ToonLooks.{id}.{body}`
		assert(BODIES[body], `{where}: body must be Boy or Girl`)
		assert(isAsset(look.shirt) and isAsset(look.pants) and isAsset(look.face), `{where}: shirt/pants/face ids`)
		assert(#look.accessories > 0, `{where}: no accessories`)
		local names = {}
		for _, accessory in look.accessories do
			assert(isAsset(accessory.mesh) and isAsset(accessory.texture), `{where}.{accessory.name}: mesh/texture ids`)
			assert(ATTACHMENTS[accessory.attachment], `{where}.{accessory.name}: unknown attachment`)
			assert(names[accessory.name] == nil, `{where}: duplicate accessory {accessory.name}`)
			names[accessory.name] = true
			local s = accessory.scale
			assert(s.X > 0 and s.Y > 0 and s.Z > 0 and s.Magnitude < 20, `{where}.{accessory.name}: scale out of range`)
		end
		checked += 1
	end
end
assert(checked > 0, "ToonLooks: no looks")

return nil
