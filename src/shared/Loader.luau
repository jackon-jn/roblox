--!strict
-- Starts every system. Used by Main.server.luau and Main.client.luau, the only two entry scripts.
--
-- A "system" is one feature (Pets, Combat, PlayerData...). It is a ModuleScript, or a folder with an
-- init.luau, placed directly inside a Systems folder. It returns a table, and may have
-- a `start()` function. Each start() runs in its own thread, so one broken or slow system never
-- stops the others from starting.

local Loader = {}

function Loader.startAll(folders: { Instance })
	local systems: { [string]: any } = {}

	for _, folder in folders do
		for _, child in folder:GetChildren() do
			if not child:IsA("ModuleScript") then
				continue
			end
			local ok, result = pcall(require, child)
			if ok then
				systems[child:GetFullName()] = result
			else
				warn(`[Loader] {child:GetFullName()} failed to load: {result}`)
			end
		end
	end

	for name, system in systems do
		if type(system) == "table" and type(system.start) == "function" then
			task.spawn(function()
				local ok, err = pcall(system.start)
				if not ok then
					warn(`[Loader] {name}.start() failed: {err}`)
				end
			end)
		end
	end
end

return Loader
