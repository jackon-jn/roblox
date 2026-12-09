--!strict
--[[
	Props a move leaves hanging in the sky that a later beat (by another module) plays against. Inferno Pillar's
	"second sun" stays at the top of the column for a while: the chase that follows the launch is fought in
	silhouette against it, and the throw pulls the sun down into the fist (Interact Chase/Throw/Slam ask here).
]]

local Sky = {}

export type Sun = { at: Vector3, ends: number, parts: { BasePart }, color: Color3, used: boolean }

local suns: { Sun } = {}

function Sky.addSun(sun: Sun)
	table.insert(suns, sun)
end

-- A live sun within `range` of `position` (the launched body flies up into it), or nil.
function Sky.sunNear(position: Vector3, range: number): Sun?
	local now = os.clock()
	for index = #suns, 1, -1 do
		local sun = suns[index]
		local first: BasePart? = sun.parts[1]
		if now > sun.ends or first == nil or first.Parent == nil then
			table.remove(suns, index)
		elseif (sun.at - position).Magnitude <= range then
			return sun
		end
	end
	return nil
end

return Sky
