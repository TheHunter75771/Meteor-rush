--!strict
--[[
	GuideDots: the trail that shows you where to go.

	A single row of small glowing dots drifts from you toward the target, just above
	the grass. It fades in a few steps ahead of you, so it never sticks to your
	character, and fades out again farther on. MiningController decides the target
	and the color; everything that points somewhere (meteors, your base, ore
	beacons, quests) goes through here, so it always looks the same.

	Only this player sees the dots. All numbers are in Config.Guide.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Ui)

local GuideDots = {}

type Dot = {
	Core: BasePart,
	Halo: BasePart,
	Along: number, -- studs from the player
	Ground: number?, -- height of the ground below it, nil until it has been looked up
	Height: number, -- where it floats now; follows Ground smoothly
}

local FLAT = Vector3.new(1, 0, 1)

local dots: { Dot } = {}
local folder: Folder? = nil
local target: Vector3? = nil
local shown = 0 -- 0 to 1, so the whole trail fades in and out
local lastTarget = Vector3.zero -- still used while the trail fades out
local lastFrom = Vector3.zero
local nextLookup = 1
local rayParams = RaycastParams.new()

local function newBall(name: string, parent: Instance): BasePart
	local ball = Instance.new("Part")
	ball.Name = name
	ball.Shape = Enum.PartType.Ball
	ball.Material = Enum.Material.Neon
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanTouch = false
	ball.CanQuery = false
	ball.CastShadow = false
	ball.Transparency = 1
	ball.Parent = parent
	return ball
end

-- 0 at `from`, 1 at `to`, without a hard edge.
local function smooth(value: number, from: number, to: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

-- How solid a dot is, `along` studs from the player, with the target `distance` away.
function GuideDots.strength(along: number, distance: number): number
	local guide = Config.Guide
	return smooth(along, guide.FadeInFrom, guide.FadeInTo)
		* (1 - smooth(along, guide.FadeOutFrom, guide.Length))
		* (1 - smooth(along, distance - guide.EndGap - guide.EndFade, distance - guide.EndGap))
end

-- Finds the ground below a point. Starting only a little above the last known
-- height keeps the trail under trees and roofs instead of on top of them. Where
-- that is already inside a hillside, a second look from higher up finds the slope.
local function groundBelow(at: Vector3, near: number, feet: number): number
	local guide = Config.Guide
	local hit = Workspace:Raycast(
		Vector3.new(at.X, near + guide.LookUp, at.Z),
		Vector3.new(0, -guide.LookDown, 0),
		rayParams
	) or Workspace:Raycast(
		Vector3.new(at.X, math.max(near, feet) + guide.LookHigh, at.Z),
		Vector3.new(0, -guide.LookHigh - guide.LookDown, 0),
		rayParams
	)
	return if hit then hit.Position.Y else feet
end

local function forgetGround()
	for _, dot in dots do
		dot.Ground = nil
	end
end

local function hide()
	for _, dot in dots do
		dot.Core.Transparency = 1
		dot.Halo.Transparency = 1
	end
	forgetGround()
end

local function step(dt: number)
	local guide = Config.Guide
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local camera = Workspace.CurrentCamera
	local wanted = target ~= nil and not Ui.isFocused()
	local before = shown
	shown = math.clamp(shown + (if wanted then dt else -dt) / guide.FadeTime, 0, 1)
	if shown == 0 or root == nil or not root:IsA("BasePart") or camera == nil then
		if before > 0 then
			shown = 0
			hide()
		end
		return
	end

	local goal = target or lastTarget
	lastTarget = goal
	local from = root.Position
	local flat = (goal - from) * FLAT
	local distance = flat.Magnitude
	local direction = if distance > 0.1 then flat / distance else Vector3.zero
	local feet = from.Y - guide.RootHeight
	local eye = camera.CFrame.Position
	rayParams.FilterDescendantsInstances = { character :: Instance }
	if (from - lastFrom).Magnitude > guide.LookHigh then
		forgetGround() -- just teleported: the old heights mean nothing here
	end
	lastFrom = from

	-- A few dots look for the ground each frame; the others keep what they know.
	for _ = 1, math.min(guide.LookupsPerFrame, #dots) do
		local dot = dots[nextLookup]
		dot.Ground = if dot.Ground then groundBelow(from + direction * dot.Along, dot.Ground, feet) else nil
		nextLookup = nextLookup % #dots + 1
	end

	for index, dot in dots do
		dot.Along += guide.Speed * dt
		if dot.Along >= guide.Length then
			-- Back to the start, where it is invisible. Your own ground is right there.
			dot.Along %= guide.Length
			dot.Ground = feet
			dot.Height = feet
		end
		if dot.Ground == nil then
			-- The trail just appeared: look at once, so no dot starts inside a hill.
			dot.Height = groundBelow(from + direction * dot.Along, feet, feet)
			dot.Ground = dot.Height
		end
		local ground = dot.Ground or feet
		dot.Height += (ground - dot.Height) * math.min(1, dt * guide.Follow)

		local spot = from + direction * dot.Along
		local bob = math.sin(os.clock() * guide.BobSpeed + index) * guide.Bob
		local position = Vector3.new(spot.X, dot.Height + guide.Hover + bob, spot.Z)
		-- Far dots grow a little, so they stay readable on a phone.
		local size = math.clamp((position - eye).Magnitude * guide.SizePerStud, guide.MinSize, guide.MaxSize)
		local strength = GuideDots.strength(dot.Along, distance) * shown
		local place = CFrame.new(position)
		dot.Core.Size = Vector3.one * size
		dot.Core.CFrame = place
		dot.Core.Transparency = 1 - strength * guide.CoreStrength
		dot.Halo.Size = Vector3.one * size * guide.HaloSize
		dot.Halo.CFrame = place
		dot.Halo.Transparency = 1 - strength * guide.HaloStrength
	end
end

-- Points the trail at a place, or puts it away with nil.
function GuideDots.set(place: Vector3?, color: Color3)
	target = place
	if place == nil then
		return -- keeps its color while it fades out
	end
	for _, dot in dots do
		dot.Core.Color = color
		dot.Halo.Color = color
	end
end

function GuideDots.init()
	if folder then
		return
	end
	local made = Instance.new("Folder")
	made.Name = "GuideDots"
	made.Parent = Workspace
	folder = made
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true -- leaves and grass don't count as ground
	local count = math.max(1, math.floor(Config.Guide.Length / Config.Guide.Spacing))
	for index = 1, count do
		table.insert(dots, {
			Core = newBall("Dot", made),
			Halo = newBall("Glow", made),
			Along = (index - 1) * Config.Guide.Length / count,
			Ground = nil,
			Height = 0,
		})
	end
	RunService.RenderStepped:Connect(step)
end

return GuideDots
