-- Reads the skill books and recipe magazines a player carries, one at a time, while they do other things.
-- Speed, XP multipliers, recipes and syncing all come from vanilla's own ISReadABook, so traits, glasses and
-- mods that change reading speed apply here too.

require "TimedActions/ISReadABook"

------------------------------------------------------------------ vanilla's reading rules

-- Vanilla gives anything without page numbers the reading time of five pages.
local PAGES_WHEN_UNNUMBERED = 5

local function pageCount(item)
	return item:getNumberOfPages() > 0 and item:getNumberOfPages() or PAGES_WHEN_UNNUMBERED
end

--- True for a skill book whose levels the player has already passed.
local function isOutgrown(player, item)
	local skill = SkillBook[item:getSkillTrained()]
	return skill ~= nil and item:getMaxLevelTrained() < player:getPerkLevel(skill.perk) + 1
end

local function isUsefulSkillBook(player, item)
	local skill = SkillBook[item:getSkillTrained()]
	if not skill or item:getNumberOfPages() <= 0 then return false end
	return item:getLvlSkillTrained() <= player:getPerkLevel(skill.perk) + 1
		and (SandboxVars.PassiveReading.ReadOutgrown or not isOutgrown(player, item))
		and player:getAlreadyReadPages(item:getFullType()) < item:getNumberOfPages()
end

--- Asks the same question as learnRecipe(), so an item it refuses to teach from isn't read over and over.
--- The true ignores the sandbox option that shows recipes you haven't learned.
local function teachesNewRecipe(player, item)
	local single = item:hasModData() and item:getModData().learnedRecipe
	if single and not player:isRecipeKnown(single, true) then return true end
	local recipes = item:getLearnedRecipes()
	for i = 0, recipes and recipes:size() - 1 or -1 do
		if not player:isRecipeKnown(recipes:get(i), true) then return true end
	end
	return false
end

local function pagesReadIn(action, minutes)
	-- Vanilla slows unhappy and drunk characters only when an action starts, and this one never does.
	local maxTime = action:adjustMaxTime(action.maxTime)
	-- An action lasts maxTime units, and one in-game minute is this many of them.
	local unitsPerMinute = 2 * getGameTime():getMinutesPerDay()
	return pageCount(action.item) * minutes * unitsPerMinute / maxTime
end

--- Book tooltips read the page count from the player's own copy of the character. On a server the game never updates
--- that copy, not even for reading by hand, so the count would stay where it was when they joined.
local function sharePageCount(player, item)
	if not isServer() or item:getNumberOfPages() <= 0 then return end
	local itemType = item:getFullType()
	sendServerCommand(player, "PassiveReading", "pages",
		{ player = player:getOnlineID(), itemType = itemType, pages = player:getAlreadyReadPages(itemType) })
end

-- Vanilla marks only the book as read, not the character. On a server that can leave a book finished by hand
-- one page short, and its last page would be read again here.
local vanillaComplete = ISReadABook.complete
function ISReadABook:complete()
	local result = vanillaComplete(self)
	if not self.forceStopped and self.item:getNumberOfPages() > 0 then
		self.character:setAlreadyReadPages(self.item:getFullType(), self.item:getNumberOfPages())
	end
	sharePageCount(self.character, self.item)
	return result
end

--- The game keeps one XP multiplier per skill, and complete() always replaces it. An outgrown book would swap the
--- bonus from a higher book for one the player can't use. Other mods still see the book being finished.
local function completeKeepingMultiplier(action)
	local vanillaAddXpMultiplier = addXpMultiplier
	addXpMultiplier = function() end
	local ok, err = pcall(action.complete, action)
	addXpMultiplier = vanillaAddXpMultiplier
	if not ok then error(err) end
end

------------------------------------------------------------------ reading by hand

-- The game tells only the client that a player is reading, so the server watches for turned pages instead.
local lastManualPage = {} -- server only: online ID -> world hours when they last turned a page by hand

local vanillaAnimEvent = ISReadABook.animEvent
function ISReadABook:animEvent(event, parameter)
	local turnedPage = event == "ReadAPage" and isServer()
	if turnedPage then
		lastManualPage[self.character:getOnlineID()] = getGameTime():getWorldAgeHours()
	end
	local result = vanillaAnimEvent(self, event, parameter)
	if turnedPage then sharePageCount(self.character, self.item) end
	return result
end

local function isReadingByHand(player, worldHours)
	if not isServer() then return player:isReading() end
	local last = lastManualPage[player:getOnlineID()]
	if not last then return false end
	local minutesPerPage = getSandboxOptions():getOptionByName("MinutesPerPage"):getValue()
	return (worldHours - last) * 60 < math.max(10, minutesPerPage * 2)
end

------------------------------------------------------------------ what to read

local function canRead(player, item)
	if not instanceof(item, "Literature") or item:hasTag(ItemTag.CONSUME_ON_READ) then return false end
	-- Seed packets, which teach a growing season. Flyers, newspapers and photos have this tag too.
	if item:hasTag(ItemTag.FAST_READ) then return false end
	-- Flyers and newspapers open a window when they're finished, so they stay a manual read.
	if item:hasModData() and item:getModData().printMedia then return false end
	if SkillBook[item:getSkillTrained()] then return isUsefulSkillBook(player, item) end
	return teachesNewRecipe(player, item)
end

--- Schematics share one item type and differ only in the recipe they carry.
local function progressKey(item)
	return item:hasModData() and item:getModData().learnedRecipe or item:getFullType()
end

--- Lowest goes first: favourites, then whatever is already being read, then recipes because they're quick,
--- then the easiest skill book. Outgrown books wait until nothing else is left.
local function readingOrder(player, item, currentKey)
	local order = SkillBook[item:getSkillTrained()] and item:getLvlSkillTrained() or 0
	if progressKey(item) ~= currentKey then order = order + 100 end
	if isOutgrown(player, item) then order = order + 200 end
	if not item:isFavorite() then order = order + 1000 end
	return order
end

local function chooseItem(player, currentKey)
	local items = player:getInventory():getAllEvalRecurse(function(item) return canRead(player, item) end)
	local best, bestOrder = nil, nil
	for i = 0, items:size() - 1 do
		local item = items:get(i)
		local order = readingOrder(player, item, currentKey)
		if not best or order < bestOrder then best, bestOrder = item, order end
	end
	return best
end

------------------------------------------------------------------ progress

-- Whole pages are kept by the game. The rest is in the player's mod data: parts of a page, progress through
-- magazines and what is being read now.
local serverStates = {} -- server only: player -> the table in their mod data

--- A client that sends its mod data replaces the server's copy, so the server holds on to its table and puts it back.
local function readingState(player)
	local data = player:getModData()
	local state = serverStates[player] or data.PassiveReading or { progress = {} }
	data.PassiveReading = state
	if isServer() then serverStates[player] = state end
	return state
end

local function forgetPlayersWhoLeft(players)
	local present = {}
	for i = 0, players:size() - 1 do
		local player = players:get(i)
		present[player] = serverStates[player]
	end
	serverStates = present
end

------------------------------------------------------------------ reading

local function tell(player, textKey, item, detail)
	HaloTextHelper.addGoodText(player, getText(textKey, item:getDisplayName(), detail))
end

--- Skill books take days, so they also report each quarter.
local function tellQuarter(player, item, pagesBefore, pagesNow, totalPages)
	local quarter = math.floor(pagesNow * 4 / totalPages)
	if quarter > math.floor(pagesBefore * 4 / totalPages) then
		tell(player, "IGUI_PassiveReading_Progress", item, (quarter * 25) .. "%")
	end
end

local function finish(player, action, state, key)
	state.progress[key] = nil
	state.current = nil
	if isOutgrown(player, action.item) then
		completeKeepingMultiplier(action)
	else
		action:complete()
	end
	tell(player, "IGUI_PassiveReading_Finished", action.item, "")
end

local function read(player, minutes, speed)
	local state = readingState(player)
	local item = chooseItem(player, state.current)
	if not item then
		state.current = nil
		return
	end
	local key = progressKey(item)
	if state.current ~= key then
		state.current = key
		tell(player, "IGUI_PassiveReading_Started", item, "")
	end

	local action = ISReadABook:new(player, item)
	local totalPages = pageCount(item)
	local pages = (state.progress[key] or 0) + pagesReadIn(action, minutes) * speed

	if item:getNumberOfPages() <= 0 then
		if pages >= totalPages then
			finish(player, action, state, key)
		else
			state.progress[key] = pages
		end
		return
	end

	-- The game stores whole pages itself, so only the remainder is kept here.
	local wholePages = math.floor(pages)
	state.progress[key] = pages - wholePages
	if wholePages == 0 then return end

	local pagesBefore = player:getAlreadyReadPages(item:getFullType())
	local pagesRead = pagesBefore + wholePages
	if pagesRead >= totalPages then
		finish(player, action, state, key)
		return
	end
	player:setAlreadyReadPages(item:getFullType(), pagesRead)
	item:setAlreadyReadPages(pagesRead)
	if not isOutgrown(player, item) then ISReadABook.checkMultiplier(action) end
	syncItemFields(player, item)
	sharePageCount(player, item)
	tellQuarter(player, item, pagesBefore, pagesRead, totalPages)
end

------------------------------------------------------------------ when to read

local lastWorldHours = nil

local function update(player, minutes, speed, worldHours)
	if not player or player:isDead() or player:isAsleep() then return end
	if player:hasTrait(CharacterTrait.ILLITERATE) or isReadingByHand(player, worldHours) then return end
	read(player, minutes, speed)
end

local function everyOneMinute()
	-- In multiplayer the server keeps everyone's progress.
	if isClient() then return end

	-- Measured rather than assumed to be one minute, because a fast clock can skip some.
	local worldHours = getGameTime():getWorldAgeHours()
	local minutes = lastWorldHours and (worldHours - lastWorldHours) * 60 or 0
	lastWorldHours = worldHours
	if minutes <= 0 or not SandboxVars.PassiveReading.Enabled then return end
	local speed = SandboxVars.PassiveReading.Speed / 100

	if isServer() then
		local players = getOnlinePlayers()
		forgetPlayersWhoLeft(players)
		for i = 0, players:size() - 1 do
			update(players:get(i), minutes, speed, worldHours)
		end
	else
		for i = 0, getNumActivePlayers() - 1 do
			update(getSpecificPlayer(i), minutes, speed, worldHours)
		end
	end
end

Events.EveryOneMinute.Add(everyOneMinute)
