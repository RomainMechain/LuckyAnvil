--!strict
-- Gamepasses et dev products (via ProcessReceipt) : Config/Monetization.
--
-- La possession d'un gamepass est vérifiée à la connexion (UserOwnsGamePassAsync) et après un achat en jeu,
-- puis posée en attribut sur le joueur (`Pass_DoubleXp = true`). Un attribut posé par le serveur est
-- répliqué au client (pour l'affichage) mais un client ne peut pas le modifier pour les autres ni le serveur :
-- le serveur reste seul juge.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Monetization = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Monetization"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ConsumableService = require(script.Parent:WaitForChild("ConsumableService"))
local ServerLuckService = require(script.Parent:WaitForChild("ServerLuckService"))

local MAX_RECEIPTS = 50 -- achats gardés dans le profil (Roblox ne rejoue que les achats récents)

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
	local profile = DataService.get(player)
	if profile then
		DataService.markDirty(profile) -- la taille du sac peut changer
	end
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

local RETRIES = 4 -- Roblox ne répond pas toujours du premier coup : un joueur qui a payé ne doit pas en pâtir

local function checkPass(player: Player, pass: Monetization.GamePass)
	for attempt = 1, RETRIES do
		local ok, owned = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.id)
		if ok then
			if owned then
				MonetizationService.setPass(player, pass, true)
			end
			return
		end
		warn(`[Monetization] Vérification du gamepass {pass.key} impossible (essai {attempt}) : {owned}`)
		task.wait(2 ^ attempt)
	end
end

local function checkPasses(player: Player)
	for _, pass in Monetization.GamePasses do
		if pass.id ~= 0 then
			task.spawn(checkPass, player, pass)
		end
	end
end

-- ===== Règles par joueur =====
-- Certains pays ou âges n'ont pas le droit d'acheter ce qui agit sur un tirage. Tant que Roblox n'a pas répondu,
-- la vente reste fermée. L'attribut sert à l'affichage ; le serveur ouvre lui-même la fenêtre d'achat.

local PAID_LUCK = "PaidLuckAllowed"
local PROMPT_COOLDOWN = 1
local lastPrompt: { [Player]: number } = {}

local function checkPolicy(player: Player)
	for attempt = 1, RETRIES do
		local ok, policy = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
		if ok then
			player:SetAttribute(PAID_LUCK, policy.ArePaidRandomItemsRestricted == false)
			return
		end
		warn(`[Monetization] Règles de {player.Name} inconnues (essai {attempt}) : {policy}`)
		task.wait(2 ^ attempt)
	end
end

local function promptProduct(player: Player, key: unknown): boolean
	local now = os.clock()
	if now - (lastPrompt[player] or 0) < PROMPT_COOLDOWN or typeof(key) ~= "string" then
		return false
	end
	lastPrompt[player] = now
	local product = (Monetization.Products :: any)[key] :: Monetization.Product?
	if not product or product.id == 0 then
		return false
	end
	if product.random and player:GetAttribute(PAID_LUCK) ~= true then
		return false
	end
	MarketplaceService:PromptProductPurchase(player, product.id)
	return true
end

-- ===== Dev products =====
-- Roblox appelle ProcessReceipt après chaque paiement, et peut le rappeler pour le même achat (serveur planté,
-- joueur parti...). Méthode recommandée avec ProfileStore :
--   1. le PurchaseId déjà présent dans le profil → déjà donné, on ne redonne rien ;
--   2. sinon on donne l'objet et on note le PurchaseId dans le profil ;
--   3. on ne répond PurchaseGranted qu'une fois ce PurchaseId SAUVEGARDÉ (LastSavedData). Si le serveur
--      plante avant, Roblox rappellera ProcessReceipt sur un autre serveur, qui donnera l'objet.

local function productById(id: number): Monetization.Product?
	for _, product in Monetization.Products do
		if product.id == id then
			return product
		end
	end
	return nil
end

local function grantProduct(player: Player, profile: DataService.Profile, product: Monetization.Product)
	local message: string? = nil
	if product.consumable then
		message = ConsumableService.grantAndUse(profile, product.consumable)
	end
	if product.serverLuck then
		ServerLuckService.start(player, product.serverLuck.bonus, product.serverLuck.seconds)
	end
	AnnounceService.popup(player, "Purchase", { key = product.key, message = message })
	print(`[Monetization] {player.Name} achète {product.key}`)
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local product = productById(receipt.ProductId)
	local session = player and DataService.getSession(player)
	if not player or not product or not session or not session:IsActive() then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- Roblox réessaiera plus tard
	end
	local purchaseId = tostring(receipt.PurchaseId)
	local profile = session.Data

	if not table.find(profile.receipts, purchaseId) then
		local ok, err = pcall(grantProduct, player, profile, product)
		if not ok then
			warn(`[Monetization] Échec de l'achat {product.key} : {err}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		table.insert(profile.receipts, purchaseId)
		while #profile.receipts > MAX_RECEIPTS do
			table.remove(profile.receipts, 1)
		end
		session:Save()
	end

	local function isSaved(): boolean
		local saved = session.LastSavedData
		return saved ~= nil and saved.receipts ~= nil and table.find(saved.receipts, purchaseId) ~= nil
	end
	while not isSaved() do
		if not session:IsActive() then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		(session.OnAfterSave :: any):Wait()
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Outils de développement : donne un produit comme après un achat (sans passer par Roblox).
function MonetizationService.simulateProduct(player: Player, product: Monetization.Product)
	local profile = DataService.get(player)
	if profile then
		grantProduct(player, profile, product)
	end
end

function MonetizationService:Init()
	MarketplaceService.ProcessReceipt = processReceipt
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyRobux") :: RemoteFunction
	remote.OnServerInvoke = promptProduct
	local function onPlayer(player: Player)
		task.spawn(checkPolicy, player)
		checkPasses(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, purchased: boolean)
			local pass = passById(passId)
			if purchased and pass then
				MonetizationService.setPass(player, pass, true)
				AnnounceService.popup(player, "Purchase", { key = pass.key })
				print(`[Monetization] {player.Name} achète {pass.key}`)
			end
		end
	)
end

return MonetizationService
