--!strict
--[[
	EventChip: one small line for something that goes on for a while, like a giant
	meteor or the traveling merchant: a picture, its name, the time left, an arrow and
	how far it is. The chips hang under the player list at the right, out of the view.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Look = require(script.Parent.Look)
local TopBar = require(script.Parent.TopBar)
local TopSpot = require(script.Parent.TopSpot)
local Ui = require(script.Parent.Ui)

local EventChip = {}

local WIDTH, HEIGHT = TopBar.CHIP, 40
local GAP = 6 -- between two chips

local open: { [Frame]: boolean } = {}

export type Chip = {
	Frame: Frame,
	setOpen: (on: boolean) -> (),
	-- `near` is how close is close enough to need no arrow.
	set: (name: string, seconds: number, spot: Vector3?, near: number) -> (),
	point: (spot: Vector3?) -> (), -- turns the arrow, every frame
}

local function rootPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- How far away a spot is along the ground, or nil without a character.
function EventChip.distanceTo(spot: Vector3): number?
	local from = rootPosition()
	return if from then ((spot - from) * Vector3.new(1, 0, 1)).Magnitude else nil
end

function EventChip.formatTime(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- Turns an arrow toward a spot, as seen from the camera.
function EventChip.pointArrow(arrow: TextLabel, spot: Vector3?)
	local camera = Workspace.CurrentCamera
	local from = rootPosition()
	if camera and from and spot then
		local away = (spot - from) * Vector3.new(1, 0, 1)
		local right = camera.CFrame.RightVector
		local ahead = -right:Cross(Vector3.yAxis)
		arrow.Rotation = math.deg(math.atan2(away:Dot(right), away:Dot(ahead)))
	end
end

function EventChip.new(name: string, order: number, icon: (Ui.IconProps) -> GuiObject, color: Color3): Chip
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.LayoutOrder = order
	frame.Visible = false
	frame.Parent = TopBar.getColumn()
	Ui.chunky(frame, 14, 3)
	icon({
		Size = 28,
		Position = UDim2.new(0, 6, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = frame,
	})
	local title = Look.leftLabel(frame, "Title", Vector2.new(130, 22), Vector2.new(40, 9), color)
	local clock = Look.leftLabel(frame, "Time", Vector2.new(46, 22), Vector2.new(176, 9), Ui.Colors.Gold)
	local arrow = Ui.label({
		Name = "Arrow",
		Text = "▲",
		Size = UDim2.fromOffset(18, 18),
		Position = UDim2.fromOffset(238, HEIGHT / 2),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = color,
		Parent = frame,
	})
	local far = Look.leftLabel(frame, "Distance", Vector2.new(54, 20), Vector2.new(253, 10), Ui.Colors.Soft)

	return {
		Frame = frame,
		setOpen = function(on)
			Ui.setOpen(frame, on)
			open[frame] = on or nil
			local height = 0
			for _ in open do
				height += HEIGHT + GAP
			end
			TopSpot.setChips(height)
		end,
		set = function(text, seconds, spot, near)
			title.Text = text
			clock.Text = EventChip.formatTime(seconds)
			local distance = if spot then EventChip.distanceTo(spot) else nil
			local away = distance ~= nil and distance > near
			arrow.Visible = away
			far.Text = if distance and away then `{math.floor(distance / 5 + 0.5) * 5} m` elseif spot then "Here" else ""
		end,
		point = function(spot)
			EventChip.pointArrow(arrow, spot)
		end,
	}
end

return EventChip
