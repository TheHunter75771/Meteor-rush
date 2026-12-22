--!strict
--[[
	WayLights: lights on a plot that show its owner where to go next.

	Each light is on in one situation only:
	  "Carrying"  while the backpack holds ore: the drop pad and its sign
	  "Paid"      with Coins and no ore: the way to the village and its sign
	The words on a sign go dark with it, so a sign never competes with the place
	a new player should walk to first.
	The server builds every light switched on and marks it. The owner's client
	(WayController) switches it; everyone else just sees it on.
]]

local CollectionService = game:GetService("CollectionService")

local WayLights = {}

export type When = "Carrying" | "Paid"

WayLights.TAG = "WayLight"

local UNLIT = Color3.fromRGB(88, 92, 98) -- bare steel
local FADE = 0.82 -- how much of the color goes when a light is off

-- Call this once the part has its color and words.
function WayLights.mark(part: BasePart, when: When, words: boolean?)
	part:SetAttribute("When", when)
	part:SetAttribute("Lit", part.Color)
	part:SetAttribute("Glows", part.Material == Enum.Material.Neon)
	-- The paint on the drop pad stays readable; only signs go dark.
	part:SetAttribute("Words", words == true)
	CollectionService:AddTag(part, WayLights.TAG)
end

-- Which lights are on for a player with this much ore and this many Coins.
function WayLights.isOn(when: any, ore: number, coins: number): boolean
	if when == "Carrying" then
		return ore > 0
	end
	return ore <= 0 and coins > 0
end

function WayLights.set(part: BasePart, on: boolean)
	local lit = part:GetAttribute("Lit")
	if typeof(lit) ~= "Color3" then
		return
	end
	if part:GetAttribute("Words") == true then
		for _, child in part:GetChildren() do
			if child:IsA("SurfaceGui") then
				child.Enabled = on
			end
		end
		return
	end
	part.Color = if on then lit else lit:Lerp(UNLIT, FADE)
	if part:GetAttribute("Glows") == true then
		part.Material = if on then Enum.Material.Neon else Enum.Material.Metal
	end
end

return WayLights
