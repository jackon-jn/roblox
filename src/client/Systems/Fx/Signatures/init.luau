--!strict
--[[
	Per-technique looks. The generic effects (Fx init) draw a technique from its frame's shape and its domain's
	material, so two techniques with one mechanic look alike. A signature makes a technique look like what it
	does: one file per domain (Fire.luau ...) returns { [techniqueId] = Signature }.

	A Signature may give, all optional:
	- a handler per Combat.Fx kind (Cast, Bolt, BoltEnd, Slash, Blast, Telegraph, Ring, Beam, Hit). It runs before
	  the generic handler; returning true means the signature drew it all and the generic handler is skipped.
	- `bolt`: emitter specs that replace the generic bolt's core / orb / head while it flies, and `impact`, drawn
	  where the bolt ends instead of the generic splash.
	- `entity`: dresses the technique's persistent field (EntityKind HazardLine, Aura, Trail ...). It returns the
	  emitter layers for the field's twin, or nil to keep the generic ones; it may also play a one-off intro.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Techniques = require(ReplicatedStorage.Shared.Abilities.Techniques)
local Kits = require(script.Parent.Kits)

export type Layer = Kits.Layer
export type Signature = Kits.Signature

local byTechnique: { [string]: Signature } = {}

for _, module in script:GetChildren() do
	if module:IsA("ModuleScript") then
		local signatures: { [string]: Signature } = (require :: any)(module)
		for id, signature in signatures do
			-- a typo in an id would silently fall back to the generic look: fail loudly instead
			assert(Techniques.byId[id], `Fx signature {module.Name}: unknown technique {id}`)
			byTechnique[id] = signature
		end
	end
end

return {
	byTechnique = byTechnique,
}
