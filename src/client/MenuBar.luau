--!strict
--[[
	MenuBar: the row of small round-cornered buttons beside the shower timer.

	Every window that opens from the HUD adds its button here, so they line up and
	never cover each other. Each has its name written on it. Lower Order numbers stand further left.
]]

local Ui = require(script.Parent.Ui)

local MenuBar = {}

export type Entry = {
	Button: TextButton,
	setBadge: (on: boolean) -> (), -- a red dot: there is something new inside
}

local SIZE = 56
local GAP = 6

local row: Frame? = nil

local function getRow(): Frame
	if row then
		return row
	end
	local frame = Instance.new("Frame")
	frame.Name = "MenuBar"
	frame.Position = UDim2.fromOffset(210, -1)
	frame.Size = UDim2.fromOffset(0, SIZE)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.BackgroundTransparency = 1
	frame.Parent = Ui.getScreen()
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	row = frame
	return frame
end

function MenuBar.add(
	props: {
		Name: string,
		Label: string, -- one short word: what is inside
		Order: number,
		Color: Color3,
		Icon: (Ui.IconProps) -> any,
		Activated: () -> (),
	}
): Entry
	local button = Ui.button({
		Name = props.Name,
		Text = "",
		Size = UDim2.fromOffset(SIZE, SIZE),
		Color = props.Color,
		Parent = getRow(),
	})
	button.LayoutOrder = props.Order
	Ui.corner(button, 14)
	-- The padding is there for text. Without it the icon can sit in the middle.
	local padding = button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding:Destroy()
	end
	props.Icon({
		Size = 35,
		Position = UDim2.new(0.5, 0, 0, 21),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = button,
	})
	local label = Ui.label({
		Name = "Label",
		Text = props.Label,
		Size = UDim2.new(1, -2, 0, 20),
		Position = UDim2.new(0.5, 0, 1, -4),
		AnchorPoint = Vector2.new(0.5, 1),
		Parent = button,
	})
	label.ZIndex = 2
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.Size = UDim2.fromOffset(15, 15)
	badge.Position = UDim2.new(1, -3, 0, 3)
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.BackgroundColor3 = Ui.Colors.Bad
	badge.Visible = false
	badge.ZIndex = 3
	badge.Parent = button
	Ui.corner(badge, 8)
	Ui.stroke(badge, Ui.Colors.Outline, 2)
	button.Activated:Connect(function()
		props.Activated()
	end)
	return {
		Button = button,
		setBadge = function(on)
			badge.Visible = on
		end,
	}
end

return MenuBar
