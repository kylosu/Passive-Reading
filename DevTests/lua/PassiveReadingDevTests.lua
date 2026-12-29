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

--- Past the levels that the first aiming book trains.
local function outgrowAimingBook()
	local player = getPlayer()
	Kit.onCleanup(function() player:setPerkLevelDebug(Perks.Aiming, 0) end)
	player:setPerkLevelDebug(Perks.Aiming, 3)
	player:getModData().PassiveReading = nil
end

local function readOutgrownBooks()
	Kit.onCleanup(function() SandboxVars.PassiveReading.ReadOutgrown = false end)
	SandboxVars.PassiveReading.ReadOutgrown = true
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
		{
			id = "reading.unhappiness-slows-it-like-normal-reading",
			steps = {
				function(c)
					local player = getPlayer()
					Kit.onCleanup(function() player:getStats():set(CharacterStat.UNHAPPINESS, 0) end)
					Kit.listen("OnTick", function() player:getStats():set(CharacterStat.UNHAPPINESS, 100) end)
					return Wait.untilTrue(function() return player:getMoodles():getMoodleLevel(MoodleType.UNHAPPY) == 4 end, 10)
				end,
				function(c)
					c:check(not c.timedOut, "as unhappy as possible")
					Kit.give("Base.BookTailoring1")
					return waitMinutes(c, 40)
				end,
				function(c)
					local elapsed = worldMinutes() - c.state.waitStart
					c:evidence("minutes", elapsed)
					c:evidence("pages", pages("Base.BookTailoring1"))
					c:near(elapsed / 2 * 0.5 / 2, pages("Base.BookTailoring1"), 1.5, "half of the usual passive speed")
				end,
			},
		},
		{
			id = "reading.speed-setting",
			steps = {
				function(c)
					Kit.onCleanup(function() SandboxVars.PassiveReading.Speed = 50 end)
					SandboxVars.PassiveReading.Speed = 100
					Kit.give("Base.BookElectrician1")
					return waitMinutes(c, 20)
				end,
				function(c)
					local elapsed = worldMinutes() - c.state.waitStart
					c:near(elapsed / 2, pages("Base.BookElectrician1"), 1.5, "100% is the speed of normal reading")
				end,
			},
		},
		{
			id = "reading.leaves-seed-packets-alone",
			steps = {
				function(c)
					c.state.messages = recordMessages()
					c.state.season = Kit.give("Base.CarrotBagSeed2"):getLearnedRecipes():get(0)
					c:check(not getPlayer():getKnownRecipes():contains(c.state.season), "growing season unknown at first")
					return waitMinutes(c, 10)
				end,
				function(c)
					c:check(not getPlayer():getKnownRecipes():contains(c.state.season), "growing season still unknown")
					c:equal(0, #c.state.messages, "no messages")
				end,
			},
		},
		{
			id = "reading.know-all-recipes-skips-magazines",
			steps = {
				function(c)
					local player = getPlayer()
					Kit.onCleanup(function() player:setKnowAllRecipes(false) end)
					player:setKnowAllRecipes(true)
					Kit.give("Base.CookingMag2")
					Kit.give("Base.BookMechanic1")
					return waitMinutes(c, 10)
				end,
				function(c) c:check(pages("Base.BookMechanic1") > 0, "the skill book is read instead") end,
			},
		},
		{
			id = "reading.schematics-of-one-type",
			steps = {
				function(c)
					for _, recipe in ipairs({ "PassiveReadingTestA", "PassiveReadingTestB" }) do
						Kit.give("Base.ArmorSchematic"):getModData().learnedRecipe = recipe
					end
					local known = getPlayer():getKnownRecipes()
					Kit.onCleanup(function() known:remove("PassiveReadingTestA") known:remove("PassiveReadingTestB") end)
					return Wait.untilTrue(function()
						return known:contains("PassiveReadingTestA") and known:contains("PassiveReadingTestB")
					end, 50)
				end,
				function(c) c:check(not c.timedOut, "both recipes are learned") end,
			},
		},
		{
			id = "reading.illiterate",
			steps = {
				function(c)
					Kit.addTrait(CharacterTrait.ILLITERATE)
					Kit.give("Base.BookFirstAid1")
					return waitMinutes(c, 10)
				end,
				function(c) c:equal(0, pages("Base.BookFirstAid1"), "nothing is read") end,
			},
		},
		{
			id = "reading.outgrown-book-is-skipped-by-default",
			steps = {
				function(c)
					outgrowAimingBook()
					Kit.give("Base.BookAiming1"):setFavorite(true)
					return waitMinutes(c, 10)
				end,
				function(c) c:equal(0, pages("Base.BookAiming1"), "nothing is read, even as a favourite") end,
			},
		},
		{
			id = "reading.outgrown-book-when-switched-on",
			steps = {
				function(c)
					outgrowAimingBook()
					readOutgrownBooks()
					-- Less than the outgrown book's own bonus, so either way of replacing it would show.
					getPlayer():getXp():addXpMultiplier(Perks.Aiming, 0.5, 3, 4)
					getPlayer():setAlreadyReadPages("Base.BookAiming1", 212)
					c.state.outgrown = Kit.give("Base.BookAiming1")
					Kit.give("Base.BookMasonry1")
					return waitMinutes(c, 10)
				end,
				function(c)
					c:equal(212, pages("Base.BookAiming1"), "the outgrown book waits")
					c:check(pages("Base.BookMasonry1") > 0, "for the one that still helps")
					c.state.outgrown:setFavorite(true)
					return Wait.untilTrue(function() return pages("Base.BookAiming1") == 220 end, 40)
				end,
				function(c)
					c:check(not c.timedOut, "as a favourite it is read to the end")
					c:near(0.5, getPlayer():getXp():getMultiplier(Perks.Aiming), 0.01, "the bonus from the higher book is kept")
				end,
			},
		},
		{
			-- On a server a book finished by hand can leave the character a page short.
			id = "reading.finishing-by-hand-counts-every-page",
			steps = {
				function(c)
					Kit.onCleanup(function() SandboxVars.PassiveReading.Enabled = true end)
					SandboxVars.PassiveReading.Enabled = false
					local book = Kit.give("Base.BookTrapping1")
					getPlayer():setAlreadyReadPages("Base.BookTrapping1", 219)
					ISReadABook:new(getPlayer(), book):complete()
					c:equal(220, pages("Base.BookTrapping1"), "the character has read the whole book")
				end,
			},
		},
	},
}

-- Exp Recovery saves XP missed without a book and pays it when the book is finished. Run with --set exp-recovery.
ZomboidDevTests.batch {
	id = "exp-recovery",
	sandbox = { Zombies = 6, DayLength = 1 },
	cases = {
		{
			id = "exp-recovery.pays-for-an-outgrown-book",
			steps = {
				function(c)
					outgrowAimingBook()
					readOutgrownBooks()
					getPlayer():getModData().ExpRecovery = { Aiming = { 75, 0, 0, 0, 0 } }
					getPlayer():setAlreadyReadPages("Base.BookAiming1", 217)
					Kit.give("Base.BookAiming1")
					c.state.xp = getPlayer():getXp():getXP(Perks.Aiming)
					return Wait.untilTrue(function() return pages("Base.BookAiming1") == 220 end, 30)
				end,
				function(c)
					c:check(not c.timedOut, "the book is finished")
					c:near(75, getPlayer():getXp():getXP(Perks.Aiming) - c.state.xp, 0.1, "the saved XP is paid")
					c:equal(0, getPlayer():getModData().ExpRecovery.Aiming[1], "and is no longer saved")
				end,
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

------------------------------------------------------------------ Workshop cover

local FRAME_MS, FRAMES = 100, 35

-- The living room north of the spawn. Both shots are taken here, so they share a backdrop.
local COVER_X, COVER_Y = 10696, 9393

--- The room's own armchair stands in a corner behind a bookcase, so its twin goes in the open.
local function placeArmchair(x, y)
	local seating, sprite = SeatingManager.getInstance(), nil
	for ox = -4, 4 do
		for oy = -4, 4 do
			local square = getCell():getGridSquare(COVER_X + ox, COVER_Y + oy, 0)
			local objects = square and square:getRoom() and square:getObjects()
			for i = 0, objects and objects:size() - 1 or -1 do
				local object = objects:get(i)
				if object:getSprite() and seating:getTilePositionCount(object) > 0
						and tostring(seating:getFacingDirection(object)) == "S" then
					sprite = sprite or object:getSprite():getName()
				end
			end
		end
	end
	assert(sprite, "no armchair in the room")
	local square = getCell():getGridSquare(x, y, 0)
	local chair = IsoObject.new(square, sprite, "", false)
	square:AddTileObject(chair)
	square:RecalcProperties()
	square:RecalcAllWithNeighbours(true)
	Kit.onCleanup(function() square:transmitRemoveItemFromSquare(chair) end)
	return chair
end

local function setTheScene()
	Kit.wearOutfit()
	getGameTime():setTimeOfDay(12)
	getCore():setOptionPanCameraWhileAiming(false)
	for _ = 1, 8 do getCore():doZoomScroll(0, -1) end
	for _, window in ipairs({ getPlayerInventory(0), getPlayerLoot(0), getPlayerHotbar(0) }) do
		window:setVisible(false)
		Kit.onCleanup(function() window:setVisible(true) end)
	end
	getPlayer():getModData().PassiveReading = nil
	getPlayer():setAlreadyReadPages(BOOK, 60)
	return Kit.give(BOOK)
end

--- Swinging a bat at zombies while the 50% message shows. `offsets` says where the zombies start; he faces the first.
local function fightShot(name, offsets)
	return {
		id = "cover-shots." .. name,
		limit = 90,
		steps = {
			function() return Kit.teleport(COVER_X, COVER_Y, 0) end,
			function()
				setTheScene()
				local bat = Kit.give("Base.BaseballBat")
				getPlayer():setPrimaryHandItem(bat)
				getPlayer():setSecondaryHandItem(bat)
				return Wait.seconds(2)
			end,
			function(c)
				c.state.messages = recordMessages()
				getPlayer():setAlreadyReadPages(BOOK, 109)
				return Wait.untilTrue(function()
					return string.find(table.concat(c.state.messages, "|"), "50%", 1, true) ~= nil
				end, 20)
			end,
			function(c)
				c:check(not c.timedOut, "the 50% message appeared")
				local player, zombies = getPlayer(), {}
				for _, at in ipairs(offsets) do
					local zombie = Kit.zombie(at[1], at[2])
					zombie:setHealth(1000)
					zombie:faceThisObject(player)
					table.insert(zombies, zombie)
				end
				Kit.onCleanup(function() player:setIsAiming(false) end)
				local start, frame, lastSwing = getTimestampMs(), 0, 0
				Kit.listen("OnTick", function()
					for _, zombie in ipairs(zombies) do
						if not zombie:getTarget() then zombie:setTarget(player) end
					end
					player:faceThisObject(zombies[1])
					player:setIsAiming(true)
					if getTimestampMs() - lastSwing > 700 then
						lastSwing = getTimestampMs()
						player:DoAttack(1)
					end
				end)
				return Wait.untilTrue(function()
					if getTimestampMs() - start >= frame * FRAME_MS then
						getCore():TakeFullScreenshot(string.format("%s-%02d.png", name, frame))
						frame = frame + 1
					end
					return frame >= FRAMES
				end, 30)
			end,
			function() return Wait.seconds(1) end,
		},
	}
end

--- Reading by hand in an armchair.
local function chairShot()
	return {
		id = "cover-shots.chair",
		limit = 90,
		steps = {
			function() return Kit.teleport(COVER_X, COVER_Y + 1, 0) end,
			function(c)
				c.state.book = setTheScene()
				local chair = placeArmchair(COVER_X, COVER_Y)
				ISWorldObjectContextMenu.onRest(chair, 0)
				return Wait.untilTrue(function() return getPlayer():isSittingOnFurniture() end, 15)
			end,
			function(c)
				c:check(not c.timedOut, "he sits down")
				return Wait.seconds(2)
			end,
			function(c)
				ISTimedActionQueue.add(ISReadABook:new(getPlayer(), c.state.book))
				return Wait.seconds(3)
			end,
			function() return Kit.screenshot("chair-a") end,
			function() return Wait.seconds(1) end,
			function() return Kit.screenshot("chair-b") end,
		},
	}
end

-- Captures for the Workshop cover: pick the best swing. Not in runAll. The chair goes last, because he stays seated.
ZomboidDevTests.batch {
	id = "cover-shots",
	sandbox = { Zombies = 6, DayLength = 1 },
	spawn = { x = SPAWN_X, y = SPAWN_Y, z = 0 },
	cases = {
		fightShot("fight-right", { { 1, -1 }, { 2, -1 }, { -1, 1 } }),
		fightShot("fight-front", { { 1, 0 }, { 1, -1 }, { -1, 0 } }),
		chairShot(),
	},
}
