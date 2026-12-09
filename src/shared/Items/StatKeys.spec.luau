--!strict
-- Checks the item stat keys match the engine's attribute keys (the same set as Combat/Core Stats).
local Attributes = require(script.Parent.Parent.Affinity.Attributes)
local StatKeys = require(script.Parent.StatKeys)

return function()
	local seen: { [string]: boolean } = {}
	for _, key in StatKeys do
		assert(Attributes[key] ~= nil, `unknown stat key {key}`)
		assert(not seen[key], `duplicate stat key {key}`)
		seen[key] = true
	end
	for key in Attributes :: { [string]: number } do
		assert(seen[key], `stat key {key} missing from StatKeys`)
	end
end
