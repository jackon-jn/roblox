--!strict
-- The only server Script. Each feature is a system module in Systems/ (see CLAUDE.md, "Code layout").
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Loader = require(ReplicatedStorage.Shared.Loader)

Loader.startAll({ script.Parent.Systems })
