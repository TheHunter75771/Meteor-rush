--!strict
--[[
	PlotSigns: signs that say which plot is whose, such as the arches on the
	village roads and the name sign in front of each warehouse.

	A builder calls mark() on a sign's board. PlotService calls setOwner()
	when a player takes or leaves a plot, and every sign for it updates.
]]

local CollectionService = game:GetService("CollectionService")

local WorldParts = require(script.Parent.WorldParts)

local PlotSigns = {}

local TAG = "PlotSign"
local FREE = "FREE PLOT"

-- Puts "PLOT n" and a line for the owner on the front of `board`.
-- `nameOnly` leaves the number out. Words that are already on it are replaced.
function PlotSigns.mark(
	board: BasePart,
	index: number,
	color: Color3,
	font: Enum.Font,
	maxDistance: number,
	nameOnly: boolean?
)
	for _, old in board:GetChildren() do
		if old:IsA("SurfaceGui") then
			old:Destroy()
		end
	end
	local gui = WorldParts.surfaceScreen(board, "PlotSign", Enum.NormalId.Front)
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0.3
	gui.MaxDistance = maxDistance
	if not nameOnly then
		WorldParts.screenText(
			gui,
			"Plot",
			`PLOT {index}`,
			UDim2.fromScale(0.04, 0.04),
			UDim2.fromScale(0.92, 0.5),
			color,
			font
		)
	end
	WorldParts.screenText(
		gui,
		"Owner",
		FREE,
		UDim2.fromScale(0.04, if nameOnly then 0.1 else 0.56),
		UDim2.fromScale(0.92, if nameOnly then 0.8 else 0.38),
		color,
		font
	)
	board:SetAttribute("PlotIndex", index)
	CollectionService:AddTag(board, TAG)
end

-- Shows `username` on every sign of a plot, or "FREE PLOT" when it is nil.
function PlotSigns.setOwner(index: number, username: string?)
	for _, board in CollectionService:GetTagged(TAG) do
		if board:GetAttribute("PlotIndex") ~= index then
			continue
		end
		local gui = board:FindFirstChild("PlotSign")
		local label = gui and gui:FindFirstChild("Owner")
		if label and label:IsA("TextLabel") then
			label.Text = if username then `@{username}` else FREE
		end
	end
end

return PlotSigns
