--!strict
--[[
	Film: is the trailer mode running (Studio only, see TrailerService)?

	While it films, the services that change the world by themselves (weather,
	meteors, showers, giants, events) and everything that pays or saves hold still.
]]

local Workspace = game:GetService("Workspace")

local Film = {}

Film.ATTRIBUTE = "Filming" -- on Workspace

function Film.isOn(): boolean
	return Workspace:GetAttribute(Film.ATTRIBUTE) == true
end

return Film
