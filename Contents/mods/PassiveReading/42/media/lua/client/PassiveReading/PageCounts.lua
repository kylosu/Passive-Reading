-- Keeps the page counts in book tooltips up to date on a server, which sends one after every page.

local function onServerCommand(module, command, args)
	if module ~= "PassiveReading" or command ~= "pages" then return end
	local player = getPlayerByOnlineID(args.player)
	if player then player:setAlreadyReadPages(args.itemType, args.pages) end
end

Events.OnServerCommand.Add(onServerCommand)
