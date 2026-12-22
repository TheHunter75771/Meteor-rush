--!strict
-- RobuxPrice: asks Roblox what a pass or product costs this player.

local MarketplaceService = game:GetService("MarketplaceService")

local RobuxPrice = {}

local TRIES = 5

-- Tries until Roblox answers, then calls `done`. Doesn't wait.
function RobuxPrice.load(id: number, infoType: Enum.InfoType, done: (price: number) -> ())
	task.spawn(function()
		for try = 1, TRIES do
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(id, infoType)
			end)
			if ok and info and typeof(info.PriceInRobux) == "number" then
				done(info.PriceInRobux)
				return
			end
			task.wait(try * 4)
		end
	end)
end

return RobuxPrice
