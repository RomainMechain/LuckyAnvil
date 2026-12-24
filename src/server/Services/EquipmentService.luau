--!strict
-- Équipement : 3 emplacements (pioche, hache, arme), dégâts de chaque objet, et les Tools Roblox en main.
--
-- Le joueur choisit ce qu'il équipe (sac → EQUIP, remote Equip). Un emplacement vide est rempli tout seul
-- avec le meilleur objet possédé (premier outil forgé, objet équipé vendu...).
-- Chaque objet équipé devient un Tool dans le sac à dos Roblox. Le client passe de l'un à l'autre tout seul
-- (HarvestController) : hache sur un arbre, pioche sur un minerai, arme au repos. Le serveur ne fait pas
-- confiance au Tool tenu : il calcule les dégâts d'après les objets équipés du profil et le type de nœud.
--
-- Les modèles 3D sont préparés une fois en mode édition (MapBuilder.prepareTools) dans
-- ServerStorage.ToolModels, avec le pivot à la poignée.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Economy = require(Config:WaitForChild("Economy"))
local Depths = require(Config:WaitForChild("Depths"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Traits = require(Config:WaitForChild("Traits"))
local Recipes = require(ServerStorage:WaitForChild("Recipes"))
local Equipment = require(ServerStorage:WaitForChild("Equipment"))
local Icons = require(ServerStorage:WaitForChild("Icons"))
local DataService = require(script.Parent:WaitForChild("DataService"))

export type Slot = Equipment.Slot

local TOOL_ATTRIBUTE = "LuckyTool" -- emplacement du Tool : Pickaxe, Axe, Weapon ou Hands
local UID_ATTRIBUTE = "ItemUid"
local HANDS = "Hands"
local TOOL_LENGTH: { [string]: number } = { Pickaxe = 4.2, Axe = 4.2, Weapon = 4.6 } -- studs
local HANDS_CHECK = 0.5 -- secondes entre deux vérifications qu'un outil est bien en main
local EQUIP_COOLDOWN = 0.3
local EQUIP_BEST = "best" -- demande spéciale du remote Equip : le plus puissant dans chaque emplacement

local EquipmentService = {}

local lastEquip: { [Player]: number } = {}

-- ===== Dégâts =====

function EquipmentService.slotOf(itemId: string): Slot?
	local def = Equipment.ById[itemId]
	return if def then def.slot else nil
end

-- Dégâts d'un objet : base × rareté × (1 + bonus des traits), arrondis au dixième.
function EquipmentService.damageOf(item: DataService.Item): number
	local def = Equipment.ById[item.id]
	if not def then
		return 0
	end
	local rarity = Rarities.ById[item.rarity]
	local bonus = 0
	for _, traitId in item.traits do
		local trait = Traits.ById[traitId]
		if trait and trait.damageBonus then
			bonus += trait.damageBonus
		end
	end
	local damage = def.damage * (if rarity then rarity.statMult else 1) * (1 + bonus)
	return math.floor(damage * 10 + 0.5) / 10
end

local function findItem(profile: DataService.Profile, uid: string): DataService.Item?
	for _, item in profile.items do
		if item.uid == uid then
			return item
		end
	end
	return nil
end

function EquipmentService.equippedItem(profile: DataService.Profile, slot: Slot): DataService.Item?
	local uid = profile.equipped[slot]
	local item = if uid then findItem(profile, uid) else nil
	if item and EquipmentService.slotOf(item.id) == slot then
		return item
	end
	return nil
end

-- Effets cumulés des objets équipés : effets de recette (Recipes.effects) et trait « Lucky ».
export type GearEffects = {
	blacksmithXpBonus: number, -- 0,10 = +10 % d'XP de Forgeron
	luckBonus: number, -- ajouté au multiplicateur de chance de l'établi
	pureNodeChanceMult: number,
	ancientNodeChanceMult: number,
	-- pouvoirs uniques des objets cachés (Recipes.Effects)
	fullRefund: boolean,
	oreSense: boolean,
	swingSpeed: number,
	saveChance: number,
	doubleChance: number,
	weakSpotMult: number,
	veinDamageMult: number,
	shockwave: number,
	rerollCommon: number,
}

function EquipmentService.effects(profile: DataService.Profile): GearEffects
	local total: GearEffects = {
		blacksmithXpBonus = 0,
		luckBonus = 0,
		pureNodeChanceMult = 1,
		ancientNodeChanceMult = 1,
		fullRefund = false,
		oreSense = false,
		swingSpeed = 0,
		saveChance = 0,
		doubleChance = 0,
		weakSpotMult = 1,
		veinDamageMult = 1,
		shockwave = 0,
		rerollCommon = 0,
	}
	local lucky = 0
	for _, slot in Equipment.Slots do
		local item = EquipmentService.equippedItem(profile, slot)
		local recipe = item and Recipes.ById[item.id]
		if item and recipe then
			local effects = recipe.effects
			if effects then
				total.blacksmithXpBonus += effects.blacksmithXpBonus or 0
				total.luckBonus += effects.luckBonus or 0
				total.pureNodeChanceMult *= effects.pureNodeChanceMult or 1
				total.ancientNodeChanceMult *= effects.ancientNodeChanceMult or 1
				total.fullRefund = total.fullRefund or effects.fullRefund == true
				total.oreSense = total.oreSense or effects.oreSense == true
				total.swingSpeed += effects.swingSpeed or 0
				total.saveChance += effects.saveChance or 0
				total.doubleChance += effects.doubleChance or 0
				total.weakSpotMult *= effects.weakSpotMult or 1
				total.veinDamageMult *= effects.veinDamageMult or 1
				total.shockwave = math.max(total.shockwave, effects.shockwave or 0)
				total.rerollCommon += effects.rerollCommon or 0
			end
			if table.find(item.traits, "Lucky") then
				lucky += Traits.ById.Lucky.value
			end
		end
	end
	total.pureNodeChanceMult *= 1 + lucky
	total.ancientNodeChanceMult *= 1 + lucky
	return total
end

function EquipmentService.isEquipped(profile: DataService.Profile, item: DataService.Item): boolean
	local slot = EquipmentService.slotOf(item.id)
	return slot ~= nil and profile.equipped[slot] == item.uid
end

-- Dégâts d'un coup de récolte selon le type de nœud (Config/Resources.hitKind) et l'emplacement utilisé.
function EquipmentService.harvestDamage(profile: DataService.Profile, hitKind: string?): (number, string)
	local pickaxe = EquipmentService.equippedItem(profile, "Pickaxe")
	if hitKind == "Wood" then
		local axe = EquipmentService.equippedItem(profile, "Axe")
		if axe then
			return EquipmentService.damageOf(axe), "Axe"
		end
		if pickaxe then
			local damage = EquipmentService.damageOf(pickaxe) * Economy.Harvest.WrongToolMult
			return math.max(Economy.Harvest.BareHandsDamage, math.floor(damage * 10 + 0.5) / 10), "Pickaxe"
		end
	elseif pickaxe then
		return EquipmentService.damageOf(pickaxe), "Pickaxe"
	end
	return Economy.Harvest.BareHandsDamage, HANDS
end

-- Dégâts d'un coup d'arme (gardien des Profondeurs) ; sans arme, la pioche fait la moitié.
function EquipmentService.weaponDamage(profile: DataService.Profile): number
	local weapon = EquipmentService.equippedItem(profile, "Weapon")
	if weapon then
		return EquipmentService.damageOf(weapon)
	end
	return math.max(
		Economy.Harvest.BareHandsDamage,
		EquipmentService.harvestDamage(profile, "Stone") * Depths.Guardian.PickaxeFactor
	)
end

-- Un de nos Tools est-il en main ?
function EquipmentService.isHolding(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end
	for _, child in character:GetChildren() do
		if child:IsA("Tool") and child:GetAttribute(TOOL_ATTRIBUTE) then
			return true
		end
	end
	return false
end

-- Objet le plus puissant possédé pour cet emplacement
local function bestFor(profile: DataService.Profile, slot: Slot): DataService.Item?
	local best, bestDamage = nil, -1
	for _, item in profile.items do
		if EquipmentService.slotOf(item.id) == slot then
			local damage = EquipmentService.damageOf(item)
			if damage > bestDamage then
				best, bestDamage = item, damage
			end
		end
	end
	return best
end

-- Remplit les emplacements vides (ou dont l'objet n'existe plus) avec le meilleur objet possédé.
local function autoFill(profile: DataService.Profile): boolean
	local changed = false
	for _, slot in Equipment.Slots do
		if not EquipmentService.equippedItem(profile, slot) then
			local best = bestFor(profile, slot)
			local wanted = if best then best.uid else nil
			if profile.equipped[slot] ~= wanted then
				profile.equipped[slot] = wanted
				changed = true
			end
		end
	end
	return changed
end

-- ===== Tools Roblox =====

local function newHandle(): Part
	-- Poignée invisible « Handle » : le script Animate ne joue l'animation de coup que si elle existe.
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 0.4, 0.4)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.CanQuery = false
	handle.CanTouch = false
	handle.Massless = true
	return handle
end

-- Rareté visible sur l'objet tenu (docs/04, « Rareté visuelle »), avec des effets seulement : reflet dès Peu
-- commun, scintillement en Rare, contour et particules en Épique, aura et lumière en Légendaire et Mythique.
local function decorate(model: Model, handle: BasePart, rarityId: string)
	local rarity = Rarities.ById[rarityId]
	if not rarity or rarity.index < 1 then
		return
	end
	-- tête ou lame : la pièce la plus haute porte les particules
	local head: BasePart? = nil
	local highest = -math.huge
	for _, piece in model:GetDescendants() do
		if piece:IsA("BasePart") then
			local y = handle.CFrame:PointToObjectSpace(piece.Position).Y
			if y > highest then
				head, highest = piece, y
			end
			if piece.Material == Enum.Material.Metal then
				piece.Reflectance = 0.05 * rarity.index
				piece.Color = piece.Color:Lerp(rarity.color, 0.07 * rarity.index)
			end
		end
	end
	if not head or rarity.index < 2 then
		return
	end
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = if rarity.id == "Mythic"
		then ColorSequence.new(rarity.color, Color3.new(0, 0, 0))
		else ColorSequence.new(Color3.new(1, 1, 1), rarity.color)
	sparkle.LightEmission = 0.9
	sparkle.LightInfluence = 0
	sparkle.Size = NumberSequence.new(0.14 + 0.03 * rarity.index, 0)
	sparkle.Lifetime = NumberRange.new(0.5, 0.9)
	sparkle.Speed = NumberRange.new(0.3, 1.2)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Rate = ({ [2] = 1.5, [3] = 7, [4] = 14, [5] = 26 })[rarity.index] or 1.5
	sparkle.Parent = head
	if rarity.index >= 3 then
		local outline = Instance.new("Highlight")
		outline.FillTransparency = if rarity.index >= 5 then 0.75 else 1
		outline.FillColor = rarity.color
		outline.OutlineColor = rarity.color
		outline.OutlineTransparency = 0.25
		outline.DepthMode = Enum.HighlightDepthMode.Occluded
		outline.Adornee = model
		outline.Parent = model
	end
	if rarity.index >= 4 then
		local light = Instance.new("PointLight")
		light.Color = rarity.color
		light.Range = 9
		light.Brightness = 1.4
		light.Parent = head
	end
end

local function buildTool(slot: string, item: DataService.Item?): Tool
	local tool = Instance.new("Tool")
	tool.CanBeDropped = false
	tool:SetAttribute(TOOL_ATTRIBUTE, slot)
	tool:SetAttribute(UID_ATTRIBUTE, if item then item.uid else "")
	local handle = newHandle()
	handle.Parent = tool

	local recipe = if item then Recipes.ById[item.id] else nil
	tool.Name = if recipe then recipe.name else "Hands"
	local icon = if item then Icons[item.id] else nil
	if icon and icon ~= "" then
		tool.TextureId = icon
	end

	local models = ServerStorage:FindFirstChild("ToolModels")
	local template = recipe and recipe.model and models and models:FindFirstChild(recipe.model)
	if not template or not template:IsA("Model") then
		if recipe then
			warn(`[Equipment] Modèle de {recipe.id} absent de ServerStorage.ToolModels (MapBuilder.prepareTools)`)
		end
		return tool -- mains nues : coup de poing, sans modèle
	end

	local model = template:Clone()
	local _, size = model:GetBoundingBox()
	local length = TOOL_LENGTH[slot] or 4.2
	model:ScaleTo(model:GetScale() * length / math.max(size.X, size.Y, size.Z))
	handle.CFrame = model:GetPivot()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = part
			weld.Parent = part
		end
	end
	model.Parent = tool
	if item then
		tool:SetAttribute("Rarity", item.rarity)
		decorate(model, handle, item.rarity)
	end
	-- Modèles construits le long de +Y, poignée à l'origine : manche droit, tête vers l'avant (réglé en jeu).
	tool.Grip = CFrame.Angles(0, math.rad(90), 0)
	return tool
end

-- Met les Tools du joueur en accord avec ses emplacements équipés (sans toucher à ceux qui n'ont pas changé).
local function refresh(player: Player)
	local profile = DataService.get(player)
	local character = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not profile or not character or not backpack or not humanoid then
		return
	end

	-- Tools voulus : un par emplacement équipé, et les mains nues s'il n'y a pas de pioche
	local wanted: { [string]: DataService.Item | false } = {}
	for _, slot in Equipment.Slots do
		local item = EquipmentService.equippedItem(profile, slot)
		if item and slot ~= "Trinket" then -- un bijou ne se tient pas en main
			wanted[slot] = item
		end
	end
	if not wanted.Pickaxe then
		wanted[HANDS] = false
	end

	local held: string? = nil
	local tools: { [string]: Tool } = {}
	for _, container in { character, backpack } :: { Instance } do
		for _, child in container:GetChildren() do
			local slot = child:IsA("Tool") and child:GetAttribute(TOOL_ATTRIBUTE)
			if typeof(slot) == "string" then
				local want = wanted[slot]
				local wantedUid = if want then want.uid else ""
				if want ~= nil and child:GetAttribute(UID_ATTRIBUTE) == wantedUid and not tools[slot] then
					tools[slot] = child :: Tool
					if container == character then
						held = slot
					end
				else
					child:Destroy() -- objet déséquipé, vendu, ou doublon
				end
			end
		end
	end
	for slot, item in wanted do
		if not tools[slot] then
			local tool = buildTool(slot, if item then item else nil)
			tool.Parent = backpack
			tools[slot] = tool
		end
	end

	-- Rien en main (ou l'objet tenu a changé) : l'arme au repos, sinon la pioche, sinon les mains
	if not held then
		local tool = tools.Weapon or tools.Pickaxe or tools[HANDS] or tools.Axe
		if tool then
			humanoid:EquipTool(tool)
		end
	end
end

-- ===== Remote Equip =====

local function equip(player: Player, uid: unknown): { ok: boolean, message: string? }
	local now = os.clock()
	if now - (lastEquip[player] or 0) < EQUIP_COOLDOWN then
		return { ok = false }
	end
	lastEquip[player] = now
	local profile = DataService.get(player)
	if not profile or typeof(uid) ~= "string" then
		return { ok = false }
	end
	if uid == EQUIP_BEST then
		local changed = 0
		for _, slot in Equipment.Slots do
			local best, current = bestFor(profile, slot), EquipmentService.equippedItem(profile, slot)
			-- à dégâts égaux on garde l'objet du joueur
			if best and (not current or EquipmentService.damageOf(best) > EquipmentService.damageOf(current)) then
				profile.equipped[slot] = best.uid
				changed += 1
			end
		end
		if changed == 0 then
			return { ok = false, message = "You already wear your strongest gear!" }
		end
		DataService.markDirty(profile)
		return { ok = true, message = "Strongest gear equipped!" }
	end
	local item = findItem(profile, uid)
	local slot = item and EquipmentService.slotOf(item.id)
	if not item or not slot then
		return { ok = false, message = "You can't equip that." }
	end
	profile.equipped[slot] = item.uid
	DataService.markDirty(profile)
	local recipe = Recipes.ById[item.id]
	return { ok = true, message = `{recipe and recipe.name or "Item"} equipped!` }
end

-- Remote Protect : un objet protégé ne peut être ni vendu, ni recyclé. Renvoie le nouvel état.
local function protect(player: Player, uid: unknown): { ok: boolean, protected: boolean? }
	local now = os.clock()
	local profile = DataService.get(player)
	if not profile or typeof(uid) ~= "string" or now - (lastEquip[player] or 0) < EQUIP_COOLDOWN then
		return { ok = false }
	end
	lastEquip[player] = now
	local item = findItem(profile, uid)
	if not item then
		return { ok = false }
	end
	item.protected = if item.protected then nil else true
	DataService.markDirty(profile)
	return { ok = true, protected = item.protected == true }
end

function EquipmentService:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local remote = remotes:WaitForChild("Equip") :: RemoteFunction
	remote.OnServerInvoke = equip
	local protectRemote = remotes:WaitForChild("Protect") :: RemoteFunction
	protectRemote.OnServerInvoke = protect
end

function EquipmentService:Start()
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid")
			refresh(player)
		end)
		if player.Character then
			task.spawn(refresh, player)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(function(player)
		lastEquip[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	-- Profil chargé, objet forgé, vendu ou équipé : emplacements vides remplis, Tools mis à jour.
	DataService.onDirty(function(player)
		task.defer(function()
			local profile = DataService.get(player)
			if profile and autoFill(profile) then
				DataService.markDirty(profile) -- relance onDirty : la 2e fois autoFill ne change plus rien
				return
			end
			refresh(player)
		end)
	end)
	-- Filet de sécurité : si le profil est chargé avant l'apparition du personnage, Roblox vide le sac à dos juste
	-- après CharacterAdded. La barre d'outils étant masquée, le joueur ne pourrait plus rien récolter.
	while true do
		task.wait(HANDS_CHECK)
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 and not EquipmentService.isHolding(player) then
				refresh(player)
			end
		end
	end
end

return EquipmentService
