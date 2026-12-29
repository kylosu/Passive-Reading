-- Reads the skill books and recipe magazines a player carries, one at a time, while they do other things.
-- Speed, XP multipliers, recipes and syncing all come from vanilla's own ISReadABook, so traits, glasses and
-- mods that change reading speed apply here too.

require "TimedActions/ISReadABook"

-- Vanilla gives anything without page numbers the reading time of five pages.
local PAGES_WHEN_UNNUMBERED = 5

local lastWorldHours = nil
local lastManualPage = {} -- server only: online ID -> world hours when they last turned a page by hand

------------------------------------------------------------------ what can be read

local function isUsefulSkillBook(player, item)
	local skill = SkillBook[item:getSkillTrained()]
	if not skill or item:getNumberOfPages() <= 0 then return false end
	local nextLevel = player:getPerkLevel(skill.perk) + 1
	return item:getLvlSkillTrained() <= nextLevel
		and item:getMaxLevelTrained() >= nextLevel
		and player:getAlreadyReadPages(item:getFullType()) < item:getNumberOfPages()
end

--- Looks at the list of known recipes itself, because isRecipeKnown() says yes to everything when the
--- sandbox shows recipes you haven't learned.
local function teachesNewRecipe(player, item)
	local known = player:getKnownRecipes()
	local single = item:hasModData() and item:getModData().learnedRecipe
	if single and not known:contains(single) then return true end
	local recipes = item:getLearnedRecipes()
	return recipes ~= nil and not recipes:isEmpty() and not known:containsAll(recipes)
end

local function canRead(player, item)
	if not instanceof(item, "Literature") or item:hasTag(ItemTag.CONSUME_ON_READ) then return false end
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
--- then the easiest skill book.
local function readingOrder(item, currentKey)
	local order = SkillBook[item:getSkillTrained()] and item:getLvlSkillTrained() or 0
	if progressKey(item) ~= currentKey then order = order + 100 end
	if not item:isFavorite() then order = order + 1000 end
	return order
end

local function chooseItem(player, currentKey)
	local items = player:getInventory():getAllEvalRecurse(function(item) return canRead(player, item) end)
	local best, bestOrder = nil, nil
	for i = 0, items:size() - 1 do
		local item = items:get(i)
		local order = readingOrder(item, currentKey)
		if not best or order < bestOrder then best, bestOrder = item, order end
	end
	return best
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
	action:complete()
	tell(player, "IGUI_PassiveReading_Finished", action.item, "")
end

local function read(player, minutes, speed)
	local data = player:getModData()
	data.PassiveReading = data.PassiveReading or { progress = {} }
	local state = data.PassiveReading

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
	local numbered = item:getNumberOfPages() > 0
	local totalPages = numbered and item:getNumberOfPages() or PAGES_WHEN_UNNUMBERED
	-- An action lasts maxTime units, and one in-game minute is this many of them.
	local unitsPerMinute = 2 * getGameTime():getMinutesPerDay()
	local pages = (state.progress[key] or 0) + totalPages * minutes * speed * unitsPerMinute / action.maxTime

	if not numbered then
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
		-- complete() marks only the book as read. Without this the last pages would be read again forever.
		player:setAlreadyReadPages(item:getFullType(), totalPages)
		finish(player, action, state, key)
		return
	end
	player:setAlreadyReadPages(item:getFullType(), pagesRead)
	item:setAlreadyReadPages(pagesRead)
	ISReadABook.checkMultiplier(action)
	syncItemFields(player, item)
	tellQuarter(player, item, pagesBefore, pagesRead, totalPages)
end

------------------------------------------------------------------ when to read

local function isReadingByHand(player, worldHours)
	if not isServer() then return player:isReading() end
	local last = lastManualPage[player:getOnlineID()]
	if not last then return false end
	local minutesPerPage = getSandboxOptions():getOptionByName("MinutesPerPage"):getValue()
	return (worldHours - last) * 60 < math.max(10, minutesPerPage * 2)
end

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
		for i = 0, players:size() - 1 do
			update(players:get(i), minutes, speed, worldHours)
		end
	else
		for i = 0, getNumActivePlayers() - 1 do
			update(getSpecificPlayer(i), minutes, speed, worldHours)
		end
	end
end

-- The game tells only the client that a player is reading, so the server watches for turned pages instead.
local vanillaAnimEvent = ISReadABook.animEvent
function ISReadABook:animEvent(event, parameter)
	if event == "ReadAPage" and isServer() then
		lastManualPage[self.character:getOnlineID()] = getGameTime():getWorldAgeHours()
	end
	return vanillaAnimEvent(self, event, parameter)
end

Events.EveryOneMinute.Add(everyOneMinute)
