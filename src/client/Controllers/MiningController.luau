--!strict
--[[
	MiningController: everything the player does to mine.

	- Big MINE button (hold it to keep swinging). Mines the nearest meteor.
	- Tap or click a meteor to mine that one.
	- "+N" pop-ups when a hit lands.
	- A guide beam: points to the nearest meteor, or to your base when your
	  backpack is full.

	The client only sends requests. The server checks range, cooldown and
	backpack space (MiningService) and decides how much ore you get.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer

local MiningController = {}

local lastRequest = 0
local lastHint = 0
local holding = false

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function cooldown(): number
	local equipped = player:GetAttribute("EquippedPickaxe")
	local pickaxe = if typeof(equipped) == "string" then Pickaxes.get(equipped) else nil
	return if pickaxe then pickaxe.SwingCooldown else 0.6
end

local function isFull(): boolean
	local ore = player:GetAttribute("Ore")
	local capacity = player:GetAttribute("Capacity")
	return typeof(ore) == "number" and typeof(capacity) == "number" and ore >= capacity
end

local function landedMeteors(): { BasePart }
	local list: { BasePart } = {}
	local map = Workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Meteors")
	if folder == nil then
		return list
	end
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("Landed") == true then
			local health = child:GetAttribute("Health")
			if typeof(health) == "number" and health > 0 then
				table.insert(list, child)
			end
		end
	end
	return list
end

local function surfaceDistance(meteor: BasePart, position: Vector3): number
	return math.max(0, (meteor.Position - position).Magnitude - meteor.Size.X / 2)
end

local function hint(text: string)
	-- Avoid spamming the same hint while the button is held.
	local now = os.clock()
	if now - lastHint > 2 then
		lastHint = now
		HudController.notify(text, "info")
	end
end

-- Sends one mine request if the cooldown has passed. `meteorId` nil = nearest.
local function requestMine(meteorId: string?)
	local now = os.clock()
	if now - lastRequest < cooldown() then
		return
	end

	local root = getRoot()
	if root == nil then
		return
	end

	if isFull() then
		hint("Backpack full! Follow the beam to your base.")
		return
	end

	-- Quick local check so players get instant feedback. The server checks again.
	local inRange = false
	for _, meteor in landedMeteors() do
		local matches = meteorId == nil or meteor:GetAttribute("MeteorId") == meteorId
		if matches and surfaceDistance(meteor, root.Position) <= Config.Mining.Range then
			inRange = true
			break
		end
	end
	if not inRange then
		hint(if meteorId then "Get closer to that meteor!" else "No meteor in reach. Follow the beam!")
		return
	end

	lastRequest = now
	Remotes.get().Mine:FireServer(meteorId)
end

local function meteorAtScreenPoint(screenPoint: Vector2): string?
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local ray = camera:ViewportPointToRay(screenPoint.X, screenPoint.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance }
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if result then
		local id = result.Instance:GetAttribute("MeteorId")
		if typeof(id) == "string" then
			return id
		end
	end
	return nil
end

local function showHitPopup(meteorId: string, amount: number)
	for _, meteor in landedMeteors() do
		if meteor:GetAttribute("MeteorId") == meteorId then
			local gui = Instance.new("BillboardGui")
			gui.Size = UDim2.fromOffset(90, 40)
			gui.StudsOffset = Vector3.new(math.random(-2, 2), meteor.Size.X / 2 + 3, 0)
			gui.AlwaysOnTop = true
			gui.Adornee = meteor
			gui.Parent = player:WaitForChild("PlayerGui")
			local label = Ui.label({
				Name = "Amount",
				Text = `+{amount} ore`,
				Size = UDim2.fromScale(1, 1),
				Color = Color3.fromRGB(220, 170, 255),
				Parent = gui,
			})
			label.TextStrokeTransparency = 0.2
			TweenService:Create(gui, TweenInfo.new(0.8), { StudsOffset = gui.StudsOffset + Vector3.new(0, 4, 0) })
				:Play()
			TweenService:Create(label, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.delay(0.85, function()
				gui:Destroy()
			end)
			return
		end
	end
end

local function buildMineButton()
	local screen = Ui.getScreen()
	-- Sits above the mobile jump button, in easy reach of the right thumb.
	local button = Ui.button({
		Name = "MineButton",
		Text = "MINE",
		Size = UDim2.fromOffset(130, 130),
		Position = UDim2.new(1, -24, 1, -190),
		AnchorPoint = Vector2.new(1, 1),
		Color = Color3.fromRGB(230, 120, 40),
		Parent = screen,
	})
	Ui.corner(button, 65)

	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			holding = true
			task.spawn(function()
				while holding do
					requestMine(nil)
					task.wait(0.05)
				end
			end)
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			holding = false
		end
	end)
	-- Keyboard players can also hold E.
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.E then
			holding = true
			task.spawn(function()
				while holding do
					requestMine(nil)
					task.wait(0.05)
				end
			end)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.E then
			holding = false
		end
	end)
end

local function buildGuideBeam()
	local beam = Instance.new("Beam")
	beam.Name = "GuideBeam"
	beam.FaceCamera = true
	beam.Width0 = 0.6
	beam.Width1 = 0.6
	beam.LightEmission = 1
	beam.Transparency = NumberSequence.new(0.3, 0.8)
	beam.Segments = 1
	beam.Enabled = false

	local targetAttachment = Instance.new("Attachment")
	targetAttachment.Name = "GuideTarget"
	targetAttachment.Parent = Workspace.Terrain
	beam.Attachment1 = targetAttachment
	beam.Parent = Workspace.Terrain

	local function myPad(): BasePart?
		local index = player:GetAttribute("PlotIndex")
		local map = Workspace:FindFirstChild("Map")
		local plots = map and map:FindFirstChild("Plots")
		local plot = plots and typeof(index) == "number" and plots:FindFirstChild("Plot" .. index)
		local pad = plot and plot:FindFirstChild("DepositPad")
		return if pad and pad:IsA("BasePart") then pad else nil
	end

	task.spawn(function()
		while true do
			task.wait(0.2)
			local root = getRoot()
			local rootAttachment = root and root:FindFirstChild("RootAttachment")
			if root == nil or rootAttachment == nil or not rootAttachment:IsA("Attachment") then
				beam.Enabled = false
				continue
			end
			beam.Attachment0 = rootAttachment

			local target: Vector3? = nil
			if isFull() then
				local pad = myPad()
				target = pad and pad.Position
				beam.Color = ColorSequence.new(Color3.fromRGB(255, 200, 60))
			else
				local best: BasePart? = nil
				local bestDistance = math.huge
				for _, meteor in landedMeteors() do
					local distance = surfaceDistance(meteor, root.Position)
					if distance < bestDistance then
						best = meteor
						bestDistance = distance
					end
				end
				-- Hide the beam once you are already next to the meteor.
				if best and bestDistance > Config.Mining.Range then
					target = best.Position
				end
				beam.Color = ColorSequence.new(Color3.fromRGB(200, 120, 255))
			end

			if target then
				targetAttachment.WorldPosition = target
				beam.Enabled = true
			else
				beam.Enabled = false
			end
		end
	end)
end

function MiningController.init()
	buildMineButton()
	buildGuideBeam()

	-- Tap or click directly on a meteor.
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return -- the tap hit a button
		end
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			local id = meteorAtScreenPoint(Vector2.new(input.Position.X, input.Position.Y))
			if id then
				requestMine(id)
			end
		end
	end)

	Remotes.get().MineHit.OnClientEvent:Connect(function(meteorId: unknown, amount: unknown)
		if typeof(meteorId) == "string" and typeof(amount) == "number" then
			showHitPopup(meteorId, amount)
		end
	end)
end

return MiningController
