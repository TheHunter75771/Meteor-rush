--!strict
-- StepOn: whether someone is standing on a step-on button (TycoonService, RocketService).

local StepOn = {}

local EDGE = 0.2 -- studs around a button that still count
local JUMP_HEIGHT = 5 -- a body's middle is about 3 studs up when standing

function StepOn.isOn(button: BasePart, position: Vector3): boolean
	local offset = button.CFrame:PointToObjectSpace(position)
	return math.abs(offset.X) <= button.Size.X / 2 + EDGE
		and math.abs(offset.Z) <= button.Size.Z / 2 + EDGE
		and offset.Y > 0
		and offset.Y < JUMP_HEIGHT
end

return StepOn
