--!strict
--[[
	Chips: loose bits of broken stone for effects, with real broken edges. They fall
	and bounce by themselves; whoever makes one sets its speed and removes it.
]]

local NatureMeshes = require(script.Parent.NatureMeshes)

local Chips = {}

local LONGEST = 1.24 -- studs, the longest side of a stone piece at scale 1

function Chips.make(parent: Instance, size: number, color: Color3, material: Enum.Material, at: CFrame): BasePart
	local piece = "Stone" .. math.random(1, 2)
	local chip = NatureMeshes.place(parent, piece, at, size / LONGEST, color, material)
	if chip == nil then
		-- Until the stones are uploaded: a wedge.
		local wedge = Instance.new("WedgePart")
		wedge.Size = Vector3.new(size, size * 0.7, size * 0.9)
		wedge.Color = color
		wedge.Material = material
		wedge.CFrame = at
		wedge.Parent = parent
		chip = wedge
	end
	local stone = chip :: BasePart
	stone.Name = "Chip"
	stone.CanCollide = true
	stone.CanQuery = false
	stone.CanTouch = false
	stone.Anchored = false
	return stone
end

return Chips
