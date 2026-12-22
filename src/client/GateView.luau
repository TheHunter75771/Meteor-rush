--!strict
--[[
	GateView: tells whether you stand at the rebirth gate. Its sign is high up, so the
	bars at the top of the screen (giant meteor, world events) step aside there.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local GateView = {}

local DISTANCE = 45 -- studs
local CHECK_TIME = 0.3 -- seconds

local near = false
local running = false
local listeners: { () -> () } = {}

local function check(): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for _, gate in CollectionService:GetTagged("RebirthGate") do
		if gate:IsA("Model") and (gate:GetPivot().Position - root.Position).Magnitude < DISTANCE then
			return true
		end
	end
	return false
end

function GateView.isNear(): boolean
	return near
end

-- Runs whenever you walk up to the gate or away from it.
function GateView.onChanged(listener: () -> ())
	table.insert(listeners, listener)
	if running then
		return
	end
	running = true
	task.spawn(function()
		while true do
			local now = check()
			if now ~= near then
				near = now
				for _, each in listeners do
					task.spawn(each)
				end
			end
			task.wait(CHECK_TIME)
		end
	end)
end

return GateView
