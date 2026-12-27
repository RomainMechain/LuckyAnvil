--!strict
-- Boost de chance pour tout le serveur, offert par un joueur (dev product ServerLuck). S'ajoute à la potion de chacun,
-- toujours sous le plafond Rarities.Luck.Max. Un nouvel achat prolonge la durée, le bonus ne se cumule pas.
-- Le boost vit avec ce serveur : il continue si l'acheteur part.

local Players = game:GetService("Players")

local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))

local COLOR = Color3.fromHex("#ff9be6")

local ServerLuckService = {}

function ServerLuckService.start(buyer: Player, bonus: number, seconds: number)
	local now = workspace:GetServerTimeNow()
	local ends = (workspace:GetAttribute("ServerLuckUntil") :: number?) or 0
	workspace:SetAttribute("ServerLuckBonus", bonus)
	workspace:SetAttribute("ServerLuckBy", buyer.DisplayName)
	workspace:SetAttribute("ServerLuckUntil", math.max(now, ends) + seconds)
	for _, player in Players:GetPlayers() do
		if player ~= buyer then -- l'acheteur a sa carte de remerciement
			AnnounceService.popup(
				player,
				"ServerLuck",
				{ by = buyer.DisplayName, bonus = bonus, minutes = seconds // 60 }
			)
		end
	end
	AnnounceService.chat(`{buyer.DisplayName} gave SERVER LUCK to everyone for {seconds // 60} minutes!`, COLOR)
end

return ServerLuckService
