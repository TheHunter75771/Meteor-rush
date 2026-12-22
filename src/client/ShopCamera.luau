--!strict
--[[
	ShopCamera: glides the camera to an item in a shop, and back again.

	The item is framed inside a part of the screen (`Area`), so the card with its
	stats never covers it. Closing glides back to where the camera was, measured
	from the player, and then hands the camera back to Roblox.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ShopCamera = {}

export type Shot = {
	At: Vector3, -- middle of the item
	Outward: Vector3, -- from the item toward the customer
	Size: Vector2, -- width and height to fit, in studs
	Area: Rect, -- the free part of the screen, in pixels
	Right: number?, -- studs the camera may slide to each side before it meets a wall
	Left: number?,
}

local STEP_NAME = "ShopCamera"
local WALL_GAP = 1.2 -- studs the camera stays away from a wall
local GIVE_UP = 2 -- seconds: hand the camera back even if the glide hasn't quite landed

local mode: "Off" | "Shop" | "Leaving" = "Off"
local shot: Shot? = nil
local position, positionSpeed = Vector3.zero, Vector3.zero
local look, lookSpeed = Vector3.zero, Vector3.zero
local fov, fovSpeed = 70, 0
local homePosition, homeLook, homeFov = Vector3.zero, Vector3.zero, 70 -- measured from the player
local leftAt = 0
local whenDone: (() -> ())? = nil

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- Eases toward a goal with a soft start and a soft stop. Safe to redirect
-- halfway, because it keeps its speed.
local function follow(from: any, goal: any, speed: any, dt: number): (any, any)
	-- 4.7 makes it 95% of the way there after GlideTime.
	local omega = 4.7 / Config.ShopView.GlideTime
	local x = omega * dt
	local decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
	local change = from - goal
	local push = (speed + change * omega) * dt
	return goal + (change + push) * decay, (speed - push * omega) * decay
end

-- Where the camera must be so the item fills its part of the screen.
function ShopCamera.frame(what: Shot, screen: Vector2): (Vector3, Vector3, number)
	local view = Config.ShopView
	local aspect = screen.X / screen.Y
	local tall = math.tan(math.rad(view.Fov / 2))
	local fitHeight = what.Size.Y / (view.Fill * what.Area.Height / screen.Y * 2 * tall)
	local fitWidth = what.Size.X / (view.Fill * what.Area.Width / screen.X * 2 * tall * aspect)
	local distance = math.max(fitHeight, fitWidth, view.MinDistance)
	if distance > view.MaxDistance then
		-- No room to step back further (the shopkeeper is there), so widen the lens.
		tall = math.min(tall * distance / view.MaxDistance, math.tan(math.rad(view.MaxFov / 2)))
		distance = view.MaxDistance
	end
	-- Slide sideways, without turning, to put the item in the middle of the area.
	local middleX = (what.Area.Min.X + what.Area.Max.X) / screen.X - 1
	local middleY = 1 - (what.Area.Min.Y + what.Area.Max.Y) / screen.Y
	local right = (-what.Outward):Cross(Vector3.yAxis).Unit
	local across = -middleX * distance * tall * aspect
	local allowed = math.clamp(across, -(what.Left or math.huge), what.Right or math.huge)
	local up = Vector3.yAxis * (-middleY * distance * tall)
	-- Next to a wall there is no room for all of it, so turn a little for the rest.
	local turn = math.atan(across / distance) - math.atan(allowed / distance)
	local from = what.At + what.Outward * distance + right * allowed + up
	local ahead = -what.Outward * math.cos(turn) + right * math.sin(turn)
	return from, from + ahead * distance, math.deg(2 * math.atan(tall))
end

local function finish()
	RunService:UnbindFromRenderStep(STEP_NAME)
	mode = "Off"
	shot = nil
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = homeFov
		camera.CameraType = Enum.CameraType.Custom
	end
	local callback = whenDone
	whenDone = nil
	if callback then
		callback()
	end
end

local function step(dt: number)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local goalPosition, goalLook, goalFov
	if mode == "Shop" and shot then
		goalPosition, goalLook, goalFov = ShopCamera.frame(shot, camera.ViewportSize)
	else
		local root = rootPosition()
		if root == nil then
			finish()
			return
		end
		goalPosition, goalLook, goalFov = root + homePosition, root + homeLook, homeFov
	end
	dt = math.min(dt, 0.1)
	position, positionSpeed = follow(position, goalPosition, positionSpeed, dt)
	look, lookSpeed = follow(look, goalLook, lookSpeed, dt)
	fov, fovSpeed = follow(fov, goalFov, fovSpeed, dt)
	if mode == "Leaving" and ((position - goalPosition).Magnitude < 0.1 or os.clock() - leftAt > GIVE_UP) then
		finish()
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(position, look)
	camera.Focus = CFrame.new(look)
	camera.FieldOfView = fov
end

-- How far the camera can go to one side of an item before it is too close to a wall.
local function room(what: Shot, side: Vector3): number
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local character = Players.LocalPlayer.Character
	params.FilterDescendantsInstances = if character then { character } else {}
	local reach = Config.ShopView.MaxDistance
	local hit = Workspace:Raycast(what.At + what.Outward * reach * 0.8, side * reach, params)
	return if hit then math.max(0, hit.Distance - WALL_GAP) else reach
end

-- Glides to an item. Call again to move on to another one.
function ShopCamera.aim(what: Shot)
	local camera = Workspace.CurrentCamera
	local root = rootPosition()
	if camera == nil or root == nil then
		return
	end
	local right = (-what.Outward):Cross(Vector3.yAxis).Unit
	what.Right, what.Left = room(what, right), room(what, -right)
	shot = what
	if mode == "Off" then
		position, positionSpeed = camera.CFrame.Position, Vector3.zero
		look = position + camera.CFrame.LookVector * (what.At - position).Magnitude
		lookSpeed = Vector3.zero
		fov, fovSpeed = camera.FieldOfView, 0
		homePosition, homeLook, homeFov = position - root, look - root, fov
		RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, step)
	end
	whenDone = nil
	mode = "Shop"
end

-- Glides back to the player, then calls `done`.
function ShopCamera.leave(done: () -> ())
	if mode ~= "Shop" then
		if mode == "Off" then
			done()
		end
		return
	end
	mode = "Leaving"
	leftAt = os.clock()
	whenDone = done
end

return ShopCamera
