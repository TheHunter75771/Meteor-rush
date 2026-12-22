--!strict
--[[
	LaunchCabin: the inside of the capsule, for the shots of the pilot.

	The shell comes from ReplicatedStorage.RocketSite. The screens, buttons and lamps
	on it are small glowing parts made here. It hangs high above the map, and moves
	into the space scene once the film is there, so its window shows what is outside.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Launch = require(ReplicatedStorage.Shared.Launch)
local LaunchParts = require(script.Parent.LaunchParts)

local LaunchCabin = {}

local HOME = CFrame.new(0, 3600, 0) -- under the space scene's room
local BUTTONS = {
	Color3.fromRGB(255, 176, 66),
	Color3.fromRGB(96, 226, 130),
	Color3.fromRGB(240, 82, 62),
	Color3.fromRGB(110, 200, 255),
	Color3.fromRGB(240, 240, 232),
}

export type Cabin = {
	Folder: Folder,
	All: LaunchParts.Mover,
	At: CFrame,
	Fire: PointLight, -- the engines' glow through the window
	Blinkers: { BasePart },
	Loose: { BasePart }, -- small things that float once there is no weight
}

local function lit(parent: Instance, size: Vector3, cframe: CFrame, color: Color3): Part
	local part = LaunchParts.hidden(parent, "Lit", size, cframe)
	part.Transparency = 0
	part.Material = Enum.Material.Neon
	part.Color = color
	return part
end

local function lamp(parent: Instance, at: Vector3, color: Color3, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = LaunchParts.hidden(parent, "Lamp", Vector3.one * 0.2, HOME * CFrame.new(at))
	return light
end

function LaunchCabin.build(site: Instance): Cabin?
	local shell = site:FindFirstChild("Cabin")
	if shell == nil then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "LaunchCabin"
	local copy = shell:Clone() :: Model
	for _, part in copy:GetChildren() do
		if part:IsA("BasePart") then
			part.CFrame = HOME * part.CFrame
			part.CastShadow = false
		end
	end
	copy.Parent = folder

	local random = Random.new(4)
	local blinkers: { BasePart } = {}
	-- Three screens with rows of readings, and buttons under them.
	for screen = -1, 1 do
		local desk = HOME * CFrame.new(screen * 1.75, 3.11, -3.1) * CFrame.Angles(math.rad(31), 0, 0)
		lit(folder, Vector3.new(1.4, 0.03, 0.94), desk, Color3.fromRGB(8, 38, 48))
		for row = 1, 6 do
			local long = random:NextNumber(0.2, 0.95)
			local tone = if random:NextNumber() < 0.25 then BUTTONS[1] else Color3.fromRGB(96, 224, 220)
			local at = desk * CFrame.new((long - 1.2) / 2, 0.02, -0.46 + row * 0.13)
			local bar = lit(folder, Vector3.new(long, 0.02, 0.045), at, tone)
			if row % 3 == 0 then
				table.insert(blinkers, bar)
			end
		end
		for column = -3, 3 do
			local at = HOME * CFrame.new(screen * 1.75 + column * 0.19, 2.72, -2.52) * CFrame.Angles(math.rad(64), 0, 0)
			local button = lit(folder, Vector3.new(0.12, 0.06, 0.12), at, BUTTONS[random:NextInteger(1, #BUTTONS)])
			if column % 2 == 0 then
				table.insert(blinkers, button)
			end
		end
	end
	-- Strips of light along the ceiling.
	for _, side in { -1, 1 } do
		lit(
			folder,
			Vector3.new(0.14, 0.1, 3.4),
			HOME * CFrame.new(side * 1.9, 7.55, 0.4) * CFrame.Angles(0, 0, math.rad(side * 14)),
			Color3.fromRGB(255, 240, 214)
		)
	end
	lamp(folder, Vector3.new(0, 6.4, -0.6), Color3.fromRGB(255, 238, 214), 12, 2.2)
	lamp(folder, Vector3.new(0, 3.7, -2.5), Color3.fromRGB(110, 220, 230), 7, 1.1)
	local fire = lamp(folder, Vector3.new(0, 4.6, -4), Color3.fromRGB(255, 160, 84), 14, 0)

	local loose: { BasePart } = {}
	for i, size in { Vector3.new(0.1, 0.1, 0.8), Vector3.new(0.34, 0.42, 0.34), Vector3.new(0.5, 0.03, 0.36) } do
		local part = LaunchParts.hidden(folder, "Loose", size, HOME * CFrame.new(0, -0.1, 0))
		part.Material = Enum.Material.SmoothPlastic
		part.Color = ({ Color3.fromRGB(230, 176, 60), Color3.fromRGB(196, 66, 48), Color3.fromRGB(236, 232, 214) })[i]
		loose[i] = part
	end

	local cabin: Cabin = {
		Folder = folder,
		All = LaunchParts.mover({ folder }),
		At = HOME,
		Fire = fire,
		Blinkers = blinkers,
		Loose = loose,
	}
	return cabin
end

-- `at` is where the cabin's floor should be, or nil for its usual place. It is only there
-- while the camera is `inside`, or it would hang in front of the ship in space.
function LaunchCabin.update(cabin: Cabin, t: number, at: CFrame?, inside: boolean)
	local parent = if inside then Workspace else nil
	if cabin.Folder.Parent ~= parent then
		cabin.Folder.Parent = parent
	end
	if not inside then
		return
	end
	local want = at or HOME
	if want ~= cabin.At then
		cabin.At = want
		LaunchParts.move(cabin.All, HOME, HOME:Inverse() * want)
	end
	for i, part in cabin.Blinkers do
		part.Transparency = if (t * (0.7 + i % 5 * 0.33) + i * 0.37) % 1 < 0.7 then 0 else 0.75
	end
	local thrust = if t < Launch.Space then Launch.thrust(t) else 0
	cabin.Fire.Brightness = 3.4 * thrust * (0.7 + 0.5 * math.noise(t * 13, 4.2))
	for i, part in cabin.Loose do
		local floats = t > Launch.Space
		part.Transparency = if floats then 0 else 1
		if floats then
			local s = t * 0.35 + i * 2.1
			local spot = Vector3.new(-1.9 + i * 0.9, 4.7 + 0.35 * math.sin(s), -1.6 + 0.4 * math.cos(s * 0.8 + i))
			part.CFrame = want * CFrame.new(spot) * CFrame.Angles(s, s * 1.3 + i, s * 0.6)
		end
	end
end

function LaunchCabin.destroy(cabin: Cabin)
	cabin.Folder:Destroy()
end

return LaunchCabin
