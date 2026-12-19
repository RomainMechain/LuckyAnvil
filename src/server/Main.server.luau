--!strict
-- Point d'entrée serveur : charge chaque service de Services/, appelle Init() sur tous,
-- puis Start() sur tous. Init sert à préparer (remotes, références), Start à lancer la logique :
-- ainsi un service peut utiliser un autre service dans Start sans se soucier de l'ordre de chargement.

local ConfigValidator = require(script.Parent:WaitForChild("ConfigValidator"))
ConfigValidator.run()

local Services = script.Parent:WaitForChild("Services")

type Service = {
	Init: ((self: any) -> ())?,
	Start: ((self: any) -> ())?,
}

local loaded: { [string]: Service } = {}

for _, module in Services:GetChildren() do
	if module:IsA("ModuleScript") then
		loaded[module.Name] = (require :: any)(module)
	end
end

for _, service in loaded do
	if service.Init then
		service:Init()
	end
end

for _, service in loaded do
	if service.Start then
		task.spawn(service.Start, service)
	end
end

print(`[LuckyAnvil] Serveur prêt ({#Services:GetChildren()} service(s))`)
