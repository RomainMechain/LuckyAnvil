--!strict
-- Point d'entrée client : même principe que côté serveur, avec les Controllers.

local Controllers = script.Parent:WaitForChild("Controllers")

type Controller = {
	Init: ((self: any) -> ())?,
	Start: ((self: any) -> ())?,
}

local loaded: { [string]: Controller } = {}

for _, module in Controllers:GetChildren() do
	if module:IsA("ModuleScript") then
		loaded[module.Name] = (require :: any)(module)
	end
end

for _, controller in loaded do
	if controller.Init then
		controller:Init()
	end
end

for _, controller in loaded do
	if controller.Start then
		task.spawn(controller.Start, controller)
	end
end

print(`[LuckyAnvil] Client prêt ({#Controllers:GetChildren()} controller(s))`)
