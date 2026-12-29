-- In-game checks for Passive Reading. A 15-minute day makes one in-game minute 0.6 seconds.

require "ZomboidDevTests"

local Wait, Kit = ZomboidDevTests.Wait, ZomboidDevTests.Kit

local BOOK = "Base.BookCarpentry1" -- 220 pages, 2 minutes each at the default sandbox setting

local function worldMinutes() return getGameTime():getWorldAgeHours() * 60 end
local function pages(itemType) return getPlayer():getAlreadyReadPages(itemType) end

local function waitMinutes(c, minutes)
	c.state.waitStart = worldMinutes()
	return Wait.untilTrue(function() return worldMinutes() - c.state.waitStart >= minutes end, 50)
end

local function recordMessages()
	local messages = {}
	Kit.replace(HaloTextHelper, "addGoodText", function(original, player, text, ...)
		table.insert(messages, text)
		return original(player, text, ...)
	end)
	return messages
end

ZomboidDevTests.batch {
	id = "reading",
	sandbox = { Zombies = 6, DayLength = 1 },
	cases = {
		{
			id = "reading.book-in-bag-at-half-speed",
			steps = {
				function(c)
					local bag = Kit.give("Base.Bag_Schoolbag")
					c.state.item = bag:getItemContainer():AddItem(BOOK)
					c.state.hard = bag:getItemContainer():AddItem("Base.BookCarpentry3")
					getPlayer():setAlreadyReadPages(BOOK, 21)
					return waitMinutes(c, 30)
				end,
				function(c)
					local elapsed = worldMinutes() - c.state.waitStart
					local read = pages(BOOK) - 21
					c:evidence("minutes", elapsed)
					c:evidence("pages", read)
					c:near(elapsed / 2 * 0.5, read, 1.5, "pages read at half of normal speed")
					c:equal(pages(BOOK), c.state.item:getAlreadyReadPages(), "the book shows the same page")
					c:near(0.3, getPlayer():getXp():getMultiplier(Perks.Woodwork), 0.01, "10% read gives 10% of the x3 multiplier")
					c:equal(0, pages("Base.BookCarpentry3"), "a book that is too hard is left alone")
				end,
			},
		},
		{
			id = "reading.finishes-book",
			steps = {
				function(c)
					getPlayer():getModData().PassiveReading = nil -- the case before was reading the same book
					c.state.messages = recordMessages()
					Kit.give(BOOK)
					getPlayer():setAlreadyReadPages(BOOK, 218)
					return Wait.untilTrue(function() return pages(BOOK) == 220 end, 30)
				end,
				function(c)
					c:check(not c.timedOut, "the last pages are read")
					c:near(3, getPlayer():getXp():getMultiplier(Perks.Woodwork), 0.01, "full multiplier")
					return waitMinutes(c, 8)
				end,
				function(c)
					local shown = table.concat(c.state.messages, " | ")
					c:evidence("messages", shown)
					c:equal(2, #c.state.messages, "one start and one finish message, with no repeats")
				end,
			},
		},
		{
			id = "reading.magazine-teaches-recipes",
			steps = {
				function(c)
					c.state.messages = recordMessages()
					Kit.give("Base.CookingMag1")
					c:check(not getPlayer():getKnownRecipes():contains("MakeCakeBatter"), "recipe unknown at first")
					c.state.start = worldMinutes()
					return Wait.untilTrue(function() return getPlayer():getKnownRecipes():contains("MakeCakeBatter") end, 50)
				end,
				function(c)
					c:check(not c.timedOut, "the recipe is learned")
					c:check(getPlayer():getKnownRecipes():contains("MakePieDough"), "and the second one")
					c:near(20, worldMinutes() - c.state.start, 2.5, "10 minutes of reading takes 20")
					local shown = table.concat(c.state.messages, " | ")
					c:evidence("messages", shown)
					c:equal(2, #c.state.messages, "only a start and a finish message")
				end,
			},
		},
		{
			id = "reading.favourite-switches-and-reports-quarter",
			steps = {
				function(c)
					c.state.messages = recordMessages()
					Kit.give("Base.BookFishing1")
					Kit.give("Base.BookFarming1")
					return Wait.untilTrue(function() return #c.state.messages > 0 end, 10)
				end,
				function(c)
					-- Star whichever book wasn't picked.
					local farmingFirst = getPlayer():getModData().PassiveReading.current == "Base.BookFarming1"
					c.state.old = farmingFirst and "Base.BookFarming1" or "Base.BookFishing1"
					c.state.new = farmingFirst and "Base.BookFishing1" or "Base.BookFarming1"
					return waitMinutes(c, 10)
				end,
				function(c)
					c.state.oldPages = pages(c.state.old)
					c.state.newPages = 54 -- one page short of a quarter
					getPlayer():setAlreadyReadPages(c.state.new, c.state.newPages)
					getPlayer():getInventory():getFirstTypeRecurse(c.state.new):setFavorite(true)
					return waitMinutes(c, 10)
				end,
				function(c)
					c:near(c.state.oldPages, pages(c.state.old), 1, "the old book stops and keeps its place")
					c:check(pages(c.state.new) > c.state.newPages + 1, "the starred book is being read")
					local shown = table.concat(c.state.messages, " | ")
					c:evidence("messages", shown)
					c:check(string.find(shown, "25%", 1, true) ~= nil, "a quarter message appeared")
				end,
			},
		},
		{
			id = "reading.switched-off",
			steps = {
				function(c)
					Kit.onCleanup(function() SandboxVars.PassiveReading.Enabled = true end)
					SandboxVars.PassiveReading.Enabled = false
					Kit.give("Base.BookMetalWelding1")
					return waitMinutes(c, 10)
				end,
				function(c) c:equal(0, pages("Base.BookMetalWelding1"), "nothing is read") end,
			},
		},
		{
			id = "reading.pauses-asleep-and-reading-by-hand",
			steps = {
				function(c)
					Kit.give("Base.BookCooking1")
					local player = getPlayer()
					Kit.onCleanup(function() player:setAsleep(false) player:setReading(false) end)
					player:setAsleep(true)
					return waitMinutes(c, 10)
				end,
				function(c)
					c:equal(0, pages("Base.BookCooking1"), "nothing read while asleep")
					getPlayer():setAsleep(false)
					getPlayer():setReading(true)
					return waitMinutes(c, 10)
				end,
				function(c)
					c:equal(0, pages("Base.BookCooking1"), "nothing read while reading by hand")
					getPlayer():setReading(false)
					return waitMinutes(c, 10)
				end,
				function(c) c:check(pages("Base.BookCooking1") > 0, "reading carries on afterwards") end,
			},
		},
	},
}

------------------------------------------------------------------ Workshop page

local SPAWN_X, SPAWN_Y = 10695, 9383

--- Rooms with a window in one of the two walls that face the camera, nearest first.
local function indoorWindows()
	local found = {}
	for x = SPAWN_X - 35, SPAWN_X + 35 do
		for y = SPAWN_Y - 35, SPAWN_Y + 35 do
			local square = getCell():getGridSquare(x, y, 0)
			local window = square and square:getRoom() and square:getWindow()
			if window and square:isFree(false) then
				table.insert(found, { window = window, x = x, y = y, distance = math.abs(x - SPAWN_X) + math.abs(y - SPAWN_Y) })
			end
		end
	end
	table.sort(found, function(a, b) return a.distance < b.distance end)
	return found
end

--- One place, captured reading by hand and then barricading the window with the book in the inventory.
local function pageShots(index)
	return {
		id = "page-shots.window-" .. index,
		limit = 90,
		steps = {
			function() return Kit.teleport(SPAWN_X, SPAWN_Y, 0) end,
			function() return Wait.untilTrue(function() return #indoorWindows() >= index * 4 end, 15) end,
			function(c)
				-- Every fourth, so each case shows another room.
				c.state.place = indoorWindows()[index * 4 - 3]
				return Kit.teleport(c.state.place.x, c.state.place.y, 0)
			end,
			function(c)
				Kit.wearOutfit()
				getGameTime():setTimeOfDay(12)
				getPlayer():getModData().PassiveReading = nil
				getPlayer():setAlreadyReadPages(BOOK, 60)
				c.state.book = Kit.give(BOOK)
				getPlayer():faceThisObject(c.state.place.window)
				return Wait.seconds(3)
			end,
			function(c)
				ISTimedActionQueue.add(ISReadABook:new(getPlayer(), c.state.book))
				return Wait.seconds(2.5)
			end,
			function() return Kit.screenshot("by-hand-" .. index) end,
			function(c)
				ISTimedActionQueue.clear(getPlayer())
				local player = getPlayer()
				player:setPrimaryHandItem(Kit.give("Base.Hammer"))
				player:setSecondaryHandItem(Kit.give("Base.Plank"))
				for _ = 1, 4 do Kit.give("Base.Nails") end
				Kit.onCleanup(function() ISTimedActionQueue.clear(player) end)
				return Wait.seconds(1)
			end,
			function(c)
				c.state.messages = recordMessages()
				getPlayer():setAlreadyReadPages(BOOK, 109)
				local action = ISBarricadeAction:new(getPlayer(), c.state.place.window, false, false)
				action.maxTime = 1500 -- long enough to still be hammering when the message appears
				ISTimedActionQueue.add(action)
				return Wait.untilTrue(function()
					return string.find(table.concat(c.state.messages, "|"), "50%", 1, true) ~= nil
				end, 20)
			end,
			function(c)
				c:check(not c.timedOut, "the 50% message appeared")
				return Wait.seconds(0.4)
			end,
			function() return Kit.screenshot("passive-" .. index .. "a") end,
			function() return Wait.seconds(0.3) end,
			function() return Kit.screenshot("passive-" .. index .. "b") end,
		},
	}
end

-- Captures for the Workshop page. Not in runAll.
ZomboidDevTests.batch {
	id = "page-shots",
	sandbox = { Zombies = 6, DayLength = 1 },
	spawn = { x = SPAWN_X, y = SPAWN_Y, z = 0 },
	cases = { pageShots(1) },
}
