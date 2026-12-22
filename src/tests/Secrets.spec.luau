--!strict
-- Bonus des pages retrouvées et nettoyage des réglages envoyés par le client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Config")
local Secrets = require(Config:WaitForChild("Secrets"))
local Settings = require(Config:WaitForChild("Settings"))

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	local none, three, all = Secrets.bonuses(0), Secrets.bonuses(3), Secrets.bonuses(10)
	check(none.luck == 0 and none.bag == 0 and none.title == nil, "Secrets : aucun bonus au départ")
	check(three.bag == 15 and three.title == "Keeper of Pages", "Secrets : paliers 1 et 3 cumulés")
	check(math.abs(all.luck - 0.25) < 1e-9, "Secrets : chance totale avec les 10 pages")
	local nextMilestone = Secrets.nextMilestone(3)
	check(nextMilestone ~= nil and nextMilestone.count == 6, "Secrets : palier suivant")
	check(Secrets.nextMilestone(10) == nil, "Secrets : plus de palier")

	local clean = Settings.sanitize({ sfx = 5, ambience = 0 / 0, shake = false, hack = "x" })
	check(clean.sfx == 1 and clean.ambience == 1, "Réglages : volumes bornés, NaN refusé")
	check(clean.shake == false and clean.forgeScene == true, "Réglages : interrupteurs")
	check((clean :: any).hack == nil, "Réglages : clé inconnue ignorée")
	check(Settings.sanitize("nope").sfx == 1, "Réglages : message invalide")
end
