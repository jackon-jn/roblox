--!strict
-- Mechanic handlers (Movement). Each entry: mechanic id -> handler(cast, character, root, aim, context) -> handled.
-- Return false to fall back to the frame's baseline behaviour in FrameRunner. See FrameRunner.Context.

local FrameRunner = nil :: any -- type only; handlers get helpers from context.kit (no require cycle)
type Handler = (cast: any, character: Model, root: BasePart, aim: Vector3, context: any) -> boolean
local _ = FrameRunner

local handlers: { [string]: Handler } = {}

return handlers
