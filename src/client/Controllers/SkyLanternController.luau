--!strict
--[[
	SkyLanternController: paper lanterns that float up from the square while the
	northern lights shine. On this device only, and only near the village.

	Each lantern is two parts that are used again and again: it rises, drifts with
	the wind, grows dim and starts over from another spot in the square.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.VillageLayout)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local NatureController = require(script.Parent.NatureController)

local SkyLanternController = {}

local MOST, FEWEST = 34, 10
local FLIGHT = 80 -- seconds from the square until it is gone
local RISE = 2.1 -- studs a second
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end
local PAPER = { Color3.fromRGB(255, 176, 92), Color3.fromRGB(255, 150, 84), Color3.fromRGB(255, 204, 128) }

type Lantern = {
	Paper: Part,
	Rim: Part,
	From: Vector3,
	Age: number, -- seconds; below 0 it is still waiting in the square
	Sway: number,
	Flying: boolean,
}

local lanterns: { Lantern } = {}
local random = Random.new()

local function newPart(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function restart(lantern: Lantern, wait: number)
	local angle, away = random:NextNumber(0, math.pi * 2), random:NextNumber(23, Layout.SquareRadius - 6)
	lantern.From = Vector3.new(math.cos(angle) * away, 5, math.sin(angle) * away)
	lantern.Age = -wait
	lantern.Paper.Transparency = 1
	lantern.Rim.Transparency = 1
end

local function build(folder: Folder)
	local count = math.max(FEWEST, math.round(MOST * NatureController.quality()))
	for i = 1, count do
		local size = random:NextNumber(0.85, 1.25)
		table.insert(lanterns, {
			Paper = newPart(
				folder,
				"SkyLantern",
				Vector3.new(2.1, 1.6, 1.6) * size,
				PAPER[i % 3 + 1],
				Enum.Material.Neon
			),
			Rim = newPart(
				folder,
				"SkyLanternRim",
				Vector3.new(0.18, 1.7, 1.7) * size,
				Color3.fromRGB(120, 62, 40),
				Enum.Material.Wood
			),
			From = Vector3.zero,
			Age = 0,
			Sway = random:NextNumber(0, 6),
			Flying = false,
		})
	end
end

function SkyLanternController.init()
	local folder = Instance.new("Folder")
	folder.Name = "SkyLanterns"
	local flying = false
	RunService.Heartbeat:Connect(function(dt)
		local on = WorldEvents.isOn("Aurora")
		if not on and not flying then
			return
		end
		local camera = Workspace.CurrentCamera
		local near = camera ~= nil and camera.CFrame.Position.Magnitude < Config.Village.VillagerRange * 1.5
		folder.Parent = if near then Workspace else nil
		if #lanterns == 0 then
			build(folder)
		end
		if on and not flying then
			for i, lantern in lanterns do
				lantern.Flying = true
				restart(lantern, 3 + i * FLIGHT / #lanterns * 0.6)
			end
		end
		flying = false
		for _, lantern in lanterns do
			if not lantern.Flying then
				continue
			end
			flying = true
			lantern.Age += dt
			local age = lantern.Age
			if age < 0 or age > FLIGHT then
				if on and age > FLIGHT then
					restart(lantern, random:NextNumber(0, 6))
				elseif not on then
					-- The lights are over: those still in the air finish their flight.
					lantern.Flying = false
					lantern.Paper.Transparency = 1
					lantern.Rim.Transparency = 1
				end
				continue
			end
			if not near then
				continue
			end
			local sway = lantern.Sway
			local drift = Vector3.new(
				math.sin(age * 0.21 + sway) * 5 + age * 0.35,
				age * RISE + math.sin(age * 0.6 + sway) * 0.5,
				math.cos(age * 0.17 + sway * 2) * 5 - age * 0.2
			)
			local tilt = CFrame.Angles(math.sin(age * 0.7 + sway) * 0.09, 0, math.cos(age * 0.6 + sway) * 0.09)
			local middle = CFrame.new(lantern.From + drift) * tilt
			lantern.Paper.CFrame = middle * UPRIGHT
			lantern.Rim.CFrame = middle * CFrame.new(0, -lantern.Paper.Size.X / 2, 0) * UPRIGHT
			local fade = math.clamp(age / 2, 0, 1) * math.clamp((FLIGHT - age) / 14, 0, 1)
			fade = math.round(fade * 50) / 50 -- in steps, so it isn't a new look every frame
			lantern.Paper.Transparency = 1 - 0.92 * fade
			lantern.Rim.Transparency = 1 - fade
		end
	end)
end

return SkyLanternController
