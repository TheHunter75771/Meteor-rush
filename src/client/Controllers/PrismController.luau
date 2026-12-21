--!strict
-- PrismController: makes Prism meteors run slowly through every color. Only looks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local PrismController = {}

local STEP = 0.1 -- seconds between color changes
local RANGE = 400 -- studs

local prisms: { [BasePart]: boolean } = {}

local function paint(meteor: BasePart, hue: number)
	local color = Color3.fromHSV(hue, 0.55, 1)
	meteor.Color = color
	local rock = meteor:FindFirstChild("Rock")
	if rock and rock:IsA("BasePart") then
		rock.Color = color
	end
	for _, child in meteor:GetChildren() do
		if child:IsA("PointLight") then
			child.Color = color
		elseif child:IsA("Sparkles") then
			child.SparkleColor = color
		elseif child:IsA("BasePart") and child.Name == "Chunk" then
			child.Color = color
		end
	end
end

local function watch(child: Instance)
	if child:IsA("BasePart") and child:GetAttribute("Kind") == "Prism" then
		prisms[child] = true
	end
end

function PrismController.init()
	-- MapService keeps every meteor in one folder.
	local folder = Workspace:WaitForChild("Map"):WaitForChild("Meteors")
	folder.ChildAdded:Connect(watch)
	folder.ChildRemoved:Connect(function(child)
		prisms[child :: any] = nil
	end)
	for _, child in folder:GetChildren() do
		watch(child)
	end

	local wait = 0
	RunService.Heartbeat:Connect(function(dt)
		wait += dt
		local camera = Workspace.CurrentCamera
		if wait < STEP or camera == nil or next(prisms) == nil then
			return
		end
		wait = 0
		local hue = (Workspace:GetServerTimeNow() * Config.RareMeteorRules.PrismSpeed) % 1
		for meteor in prisms do
			if (meteor.Position - camera.CFrame.Position).Magnitude < RANGE then
				paint(meteor, hue)
			end
		end
	end)
end

return PrismController
