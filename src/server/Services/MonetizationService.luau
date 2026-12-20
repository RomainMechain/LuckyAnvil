--!strict
-- Gamepasses (V1 : 2× XP). Plus tard : dev products (potion de chance) via ProcessReceipt.
--
-- La possession d'un gamepass est vérifiée à la connexion (UserOwnsGamePassAsync) et après un achat en jeu,
-- puis posée en attribut sur le joueur (`Pass_DoubleXp = true`). Un attribut posé par le serveur est
-- répliqué au client (pour l'affichage) mais un client ne peut pas le modifier pour les autres ni le serveur :
-- le serveur reste seul juge.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Monetization = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Monetization"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))

local PASS_COLOR = Color3.fromHex("#ffbf1f")

local MonetizationService = {}

local function attributeName(pass: Monetization.GamePass): string
	return `Pass_{pass.key}`
end

function MonetizationService.ownsPass(player: Player, pass: Monetization.GamePass): boolean
	return player:GetAttribute(attributeName(pass)) == true
end

-- Pose l'attribut (aussi utilisé par les outils de développement pour simuler un achat).
function MonetizationService.setPass(player: Player, pass: Monetization.GamePass, owned: boolean)
	player:SetAttribute(attributeName(pass), if owned then true else nil)
end

-- Multiplicateur d'XP des gamepasses du joueur (1 sans gamepass).
function MonetizationService.xpMultiplier(player: Player): number
	local mult = 1
	for _, pass in Monetization.GamePasses do
		if pass.xpMult and MonetizationService.ownsPass(player, pass) then
			mult *= pass.xpMult
		end
	end
	return mult
end

local function passById(id: number): Monetization.GamePass?
	for _, pass in Monetization.GamePasses do
		if pass.id ~= 0 and pass.id == id then
			return pass
		end
	end
	return nil
end

local function checkPasses(player: Player)
	for _, pass in Monetization.GamePasses do
		if pass.id ~= 0 then
			local ok, owned =
				pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
			if ok then
				if owned then
					MonetizationService.setPass(player, pass, true)
				end
			else
				warn(`[Monetization] Vérification du gamepass {pass.key} impossible : {owned}`)
			end
		end
	end
end

function MonetizationService:Init()
	Players.PlayerAdded:Connect(checkPasses)
	for _, player in Players:GetPlayers() do
		task.spawn(checkPasses, player)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, purchased: boolean)
			local pass = passById(passId)
			if purchased and pass then
				MonetizationService.setPass(player, pass, true)
				AnnounceService.tell(player, `Thanks! {pass.name} is now active.`, PASS_COLOR)
				print(`[Monetization] {player.Name} achète {pass.key}`)
			end
		end
	)
end

return MonetizationService
