--!strict
--[[
	GuideDots: the trail that shows you where to go.

	A single row of small glowing dots drifts from you toward the target, just above
	the grass. It fades in a few steps ahead of you, so it never sticks to your
	character, and fades out again farther on. Dots are measured in pixels on the
	screen and fade away close to the camera, so one can never fill the view. MiningController decides the target
	and the color; everything that points somewhere (meteors, your base, ore
	beacons, quests) goes through here, so it always looks the same.

	Only this player sees the dots. All numbers are in Config.Guide.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Ui)

local GuideDots = {}

type Dot = {
	Spot: BasePart, -- invisible, carries the glow
	Glow: BillboardGui,
	Rings: { Frame }, -- see-through circles on top of each other, widest first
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
local trees: { Vector3 } = {} -- the feet of the trees nearby
local treesAt = -math.huge

-- A glow without a hard edge. Neon parts looked like flat discs up close, and a
-- soft picture would need an upload, so it is a few circles that add up.
local function newDot(parent: Instance, along: number): Dot
	local spot = Instance.new("Part")
	spot.Name = "Dot"
	spot.Size = Vector3.one * 0.1
	spot.Anchored = true
	spot.CanCollide = false
	spot.CanTouch = false
	spot.CanQuery = false
	spot.CastShadow = false
	spot.Transparency = 1
	spot.Parent = parent

	local glow = Instance.new("BillboardGui")
	glow.Name = "Glow"
	glow.LightInfluence = 0 -- as bright at night as by day
	glow.Active = false
	glow.Enabled = false
	glow.Adornee = spot
	glow.Parent = spot

	local rings: { Frame } = {}
	for index, ring in Config.Guide.Rings do
		local frame = Instance.new("Frame")
		frame.Name = "Ring"
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		frame.Size = UDim2.fromScale(ring.Size, ring.Size)
		frame.BorderSizePixel = 0
		frame.ZIndex = index
		frame.Parent = glow
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
		table.insert(rings, frame)
	end
	return { Spot = spot, Glow = glow, Rings = rings, Along = along, Ground = nil, Height = 0 }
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

-- How wide a dot is on the screen, in pixels, this far from the camera.
function GuideDots.pixels(away: number): number
	local guide = Config.Guide
	local far = math.clamp((away - guide.CameraFadeTo) / (guide.Length - guide.CameraFadeTo), 0, 1)
	return guide.NearPixels + (guide.FarPixels - guide.NearPixels) * far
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

local function findTrees(from: Vector3)
	treesAt = os.clock()
	table.clear(trees)
	for _, tree in CollectionService:GetTagged("SwayTree") do
		if tree:IsA("Model") then
			local foot = tree:GetPivot().Position
			if ((foot - from) * FLAT).Magnitude < Config.Guide.Length + Config.Guide.TreeReach then
				table.insert(trees, foot)
			end
		end
	end
end

-- How close the straight line from `eye` to `spot` comes to a standing pole at `pole`, seen from above.
function GuideDots.passes(eye: Vector3, spot: Vector3, pole: Vector3): number
	local line = (spot - eye) * FLAT
	local toPole = (pole - eye) * FLAT
	local along = math.clamp(toPole:Dot(line) / math.max(line:Dot(line), 0.01), 0, 1)
	return (toPole - line * along).Magnitude
end

-- Fir branches hang down to the ground and hid most of the trail in the woods.
-- Dots behind branches are drawn over them, but never over a trunk, a wall, a
-- hill or your own character.
local function behindBranches(eye: Vector3, spot: Vector3, body: Vector3): boolean
	local guide = Config.Guide
	if GuideDots.passes(eye, spot, body) < guide.BodyWidth then
		return false
	end
	for _, foot in trees do
		if GuideDots.passes(eye, spot, foot) < guide.TreeReach then
			return Workspace:Raycast(eye, spot - eye, rayParams) == nil
		end
	end
	return false
end

local function forgetGround()
	for _, dot in dots do
		dot.Ground = nil
	end
end

local function hide()
	for _, dot in dots do
		dot.Glow.Enabled = false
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
	if os.clock() - treesAt > guide.TreeEvery then
		findTrees(from)
	end

	-- A few dots look for the ground each frame; the others keep what they know.
	for _ = 1, math.min(guide.LookupsPerFrame, #dots) do
		local dot = dots[nextLookup]
		dot.Ground = if dot.Ground then groundBelow(from + direction * dot.Along, dot.Ground, feet) else nil
		if dot.Glow.Enabled then
			dot.Glow.AlwaysOnTop = behindBranches(eye, dot.Spot.Position, from)
		end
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
		local away = (position - eye).Magnitude
		local strength = GuideDots.strength(dot.Along, distance)
			* smooth(away, guide.CameraFadeFrom, guide.CameraFadeTo)
			* shown
		dot.Glow.Enabled = strength > 0.01
		if dot.Glow.Enabled then
			local pixels = GuideDots.pixels(away)
			dot.Spot.CFrame = CFrame.new(position)
			dot.Glow.Size = UDim2.fromOffset(pixels, pixels)
			for ringIndex, ring in dot.Rings do
				ring.BackgroundTransparency = 1 - strength * guide.Rings[ringIndex].Strength
			end
		end
	end
end

-- Points the trail at a place, or puts it away with nil.
function GuideDots.set(place: Vector3?, color: Color3)
	target = place
	if place == nil then
		return -- keeps its color while it fades out
	end
	for _, dot in dots do
		for index, ring in dot.Rings do
			ring.BackgroundColor3 = color:Lerp(Color3.new(1, 1, 1), Config.Guide.Rings[index].White)
		end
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
		table.insert(dots, newDot(made, (index - 1) * Config.Guide.Length / count))
	end
	RunService.RenderStepped:Connect(step)
end

return GuideDots
