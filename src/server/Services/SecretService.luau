--!strict
-- Recettes cachées découvertes : tout ce qui récompense une trouvaille.
--   - carte de découverte (pouvoir de l'objet, bonus permanents, palier : Config/Secrets)
--   - premier découvreur MONDIAL de chaque secret, gravé pour toujours (DataStore)
--   - rotonde des secrets : modèles 3D posés dans le PlayerGui du joueur, donc envoyés à lui seul ; un secret
--     inconnu n'est qu'une silhouette d'un objet ordinaire de la même catégorie
--   - titre au-dessus de la tête

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Secrets = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Secrets"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local AnnounceService = require(script.Parent:WaitForChild("AnnounceService"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local GOLD = Color3.fromHex("#ffbf1f")
-- Les tests dans Studio ne doivent jamais prendre la place d'un vrai joueur
local STORE_NAME = if RunService:IsStudio() then "WorldFirsts_Studio" else "WorldFirsts"
local FIRSTS_REFRESH = 300 -- secondes entre deux lectures (découvertes des autres serveurs)
local SHOWCASE = "SecretShowcase" -- dossier dans le PlayerGui
local SILHOUETTES: { [string]: string } = {
	Weapon = "EpeeEnCuivre",
	Tool = "PiocheEnPierre",
	Intermediate = "Lingot",
	Trinket = "QuartzTaille",
}

type First = { userId: number, name: string, time: number }

local SecretService = {}

local firsts: { [string]: First } = {}
local store: DataStore? = nil

-- ===== Premier découvreur mondial =====

local function claimFirst(player: Player, recipeId: string): boolean
	local dataStore = store
	if not dataStore or firsts[recipeId] then
		return false
	end
	local won = false
	local ok, value = pcall(function()
		return dataStore:UpdateAsync(recipeId, function(old: any)
			if old then
				won = false
				return nil -- déjà trouvé : on ne touche à rien
			end
			won = true
			return { userId = player.UserId, name = player.Name, time = os.time() }, { player.UserId }
		end)
	end)
	if not ok then
		warn(`[Secrets] Premier découvreur de {recipeId} non enregistré : {value}`)
		return false
	end
	if won then
		firsts[recipeId] = { userId = player.UserId, name = player.Name, time = os.time() }
	end
	return won
end

local function loadFirsts()
	local dataStore = store
	if not dataStore then
		return
	end
	local changed = false
	for _, recipe in Recipes.Hidden do
		if not firsts[recipe.id] then
			local ok, value = pcall(function()
				return dataStore:GetAsync(recipe.id)
			end)
			if ok and typeof(value) == "table" then
				firsts[recipe.id] = value :: any
				changed = true
			end
		end
	end
	if changed then
		for _, player in Players:GetPlayers() do
			local profile = DataService.get(player)
			if profile then
				DataService.markDirty(profile)
			end
		end
	end
end

-- ===== Découverte =====

function SecretService.discovered(player: Player, profile: DataService.Profile, recipe: Recipes.Recipe)
	local count = Recipes.secretCount(profile.discovered)
	local milestone: Secrets.Milestone? = nil
	for _, candidate in Secrets.Milestones do
		if candidate.count == count then
			milestone = candidate
		end
	end
	local index = table.find(Recipes.Hidden, recipe) or 0
	AnnounceService.popup(player, "Secret", {
		name = recipe.name,
		power = recipe.power,
		page = index,
		count = count,
		total = #Recipes.Hidden,
		milestone = if milestone then { title = milestone.title, reward = milestone.reward } else nil,
	})
	-- L'accès au DataStore prend du temps : jamais dans la réponse de l'enclume
	task.spawn(function()
		if claimFirst(player, recipe.id) then
			profile.worldFirsts += 1
			DataService.markDirty(profile)
			AnnounceService.popup(player, "WorldFirst", { name = recipe.name })
			AnnounceService.announce(
				`WORLD FIRST! {player.DisplayName} is the first ever to forge the <font color="#ffbf1f">{recipe.name}</font>!`,
				GOLD
			)
		end
	end)
end

-- ===== Vue client =====

function SecretService.view(profile: DataService.Profile)
	local count = Recipes.secretCount(profile.discovered)
	local pages = {}
	for index, recipe in Recipes.Hidden do
		local known = profile.discovered[recipe.id] == true
		local first = firsts[recipe.id]
		pages[index] = {
			found = known,
			name = if known then recipe.name else nil,
			power = if known then recipe.power else nil,
			first = if first then first.name else nil,
		}
	end
	return { count = count, total = #Recipes.Hidden, pages = pages, bonuses = Secrets.bonuses(count) }
end

-- ===== Rotonde : modèles envoyés au joueur =====

local function silhouette(model: Model)
	for _, piece in model:GetDescendants() do
		if piece:IsA("BasePart") then
			piece.Color = Color3.fromRGB(24, 18, 40)
			piece.Material = Enum.Material.SmoothPlastic
			piece.Reflectance = 0
		elseif not piece:IsA("Model") then
			piece:Destroy()
		end
	end
end

local function refreshShowcase(player: Player, profile: DataService.Profile)
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local models = ServerStorage:FindFirstChild("Models")
	if not gui or not models then
		return
	end
	local folder = gui:FindFirstChild(SHOWCASE)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = SHOWCASE
		folder.Parent = gui
	end
	for index, recipe in Recipes.Hidden do
		local known = profile.discovered[recipe.id] == true
		local current = (folder :: Instance):FindFirstChild(tostring(index))
		if current and current:GetAttribute("Found") == known then
			continue
		end
		if current then
			current:Destroy()
		end
		local source = models:FindFirstChild(if known then recipe.model or "" else SILHOUETTES[recipe.category])
		if not source or not source:IsA("Model") then
			continue
		end
		local model = source:Clone()
		model.Name = tostring(index)
		if not known then
			silhouette(model)
		end
		for _, piece in model:GetDescendants() do
			if piece:IsA("BasePart") then
				piece.Anchored = true
				piece.CanCollide = false
				piece.CanQuery = false
				piece.CanTouch = false
			end
		end
		model:SetAttribute("Found", known)
		model.Parent = folder
	end
end

-- ===== Titre au-dessus de la tête =====

local function refreshTitle(player: Player, profile: DataService.Profile)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return
	end
	local title = Secrets.bonuses(Recipes.secretCount(profile.discovered)).title
	local pioneer = profile.worldFirsts > 0
	local existing = head:FindFirstChild("SecretTitle")
	local text = if pioneer then `Pioneer · {title or "Apprentice"}` else title
	if existing and existing:GetAttribute("Text") == text then
		return
	end
	if existing then
		existing:Destroy()
	end
	if not text then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "SecretTitle"
	gui:SetAttribute("Text", text)
	gui.Size = UDim2.fromOffset(260, 26)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.1, 0)
	gui.MaxDistance = 60
	gui.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.LuckiestGuy
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = if pioneer then GOLD else Color3.fromRGB(255, 196, 120)
	label.TextStrokeTransparency = 0.2
	label.TextStrokeColor3 = Color3.fromHex("#1a0f2e")
	label.Parent = gui
	gui.Parent = head
end

function SecretService:Start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		warn(`[Secrets] DataStore indisponible : {result}`)
	end

	local function refresh(player: Player)
		local profile = DataService.get(player)
		if profile then
			refreshTitle(player, profile)
			refreshShowcase(player, profile)
		end
	end
	DataService.onDirty(function(player)
		task.defer(refresh, player)
	end)
	local function onPlayer(player: Player)
		player.CharacterAppearanceLoaded:Connect(function()
			refresh(player)
		end)
		refresh(player)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
	while true do
		loadFirsts()
		task.wait(FIRSTS_REFRESH)
	end
end

return SecretService
