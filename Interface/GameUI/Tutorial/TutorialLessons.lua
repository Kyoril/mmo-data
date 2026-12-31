-- What the tutorial teaches. TutorialEngine.lua decides when a hint is shown, Tutorial.lua draws it.
--
-- Nothing in here touches a frame. Conditions are asked several times a second and must be cheap and
-- free of side effects. They get the engine's session table:
--   session.windows[name]   true while the window of that name is open
--   session.now             the current time in ms
-- and may keep notes of their own in it.
--
-- Texts: TUTORIAL_<NAME>_TITLE and TUTORIAL_<NAME>_TEXT. With a binding, the text contains one %s for the
-- key, and TUTORIAL_<NAME>_TEXT_NOKEY is used while no key is bound.

-- The quest the guided start leads through ("The Boar Problem").
TUTORIAL_INTRO_QUEST = 1;

-- Lesson id of the guided start as a whole, and of fighting as the class with id 0.
TUTORIAL_LESSON_GUIDED = 1;
TUTORIAL_LESSON_CLASS = 40;
TUTORIAL_CLASS_COUNT = 5;

-- Spells the lessons ask about (src/shared/game/traversal.h).
local SPELL_GLIDER = 1436;
local SPELL_DASH = 1437;

local LESSON_EMOTE_BAR = 35;
local LESSON_BAGS = 36;

local EMOTES_LEVEL = 3;             -- when the guided start is over
local CLASS_UNLOCK_LEVEL = 5;       -- from here on the class trainers offer to teach another class
local REST_BELOW_HEALTH = 0.5;
local ACTION_BUTTON_COUNT = 24;
local UPGRADE_CHECK_INTERVAL = 1000; -- ms

local function Player()
	return GetUnit("player");
end

local function WindowIsOpen(name)
	return function(session)
		return session.windows[name] == true;
	end
end

-- Whether wearing the item instead of what is worn now is an obvious gain: its slot is empty, or it has
-- more armour or damage. Attributes are left to the player.
local function IsUpgrade(player, item)
	local kind = item:GetInventoryType();
	local slot = GetComparisonInventorySlot(kind, 0);
	if slot < 0 then
		return false;
	end

	local proficiency = item:GetProficiency();
	if item:GetRequiredLevel() > player:GetLevel() or (proficiency > 0 and not player:HasProficiency(proficiency)) then
		return false;
	end

	-- An off hand beside a two-hander is a decision, not an empty slot.
	if kind == "SHIELD" or kind == "HOLDABLE" or kind == "OFF_HAND_WEAPON" then
		local mainHand = GetInventorySlotItem("player", GetComparisonInventorySlot("TWO_HANDED_WEAPON", 0));
		if mainHand and mainHand:GetInventoryType() == "TWO_HANDED_WEAPON" then
			return false;
		end
	end

	local worn = GetInventorySlotItem("player", slot);
	if not worn then
		return true;
	end

	-- The second slot counts for rings and trinkets only: most classes cannot fight with two weapons.
	if kind == "FINGER" or kind == "TRINKET" then
		return GetInventorySlotItem("player", GetComparisonInventorySlot(kind, 1)) == nil;
	end
	return item:GetArmor() > worn:GetArmor() or item:GetDps() > worn:GetDps();
end

local function HasUpgradeInBags()
	local player = Player();
	for _, section in ipairs({ BAG_SLOT_CHARACTER, BAG_SLOT_REALM }) do
		for _, slot in ipairs(InventoryFrame_GetItemSlots(section)) do
			local item = GetInventorySlotItem("player", slot);
			if item and IsUpgrade(player, item) then
				return true;
			end
		end
	end
	return false;
end

-- By name, because the action bar may hold another rank.
local function IsOnActionBar(spellName)
	for index = 0, ACTION_BUTTON_COUNT - 1 do
		if IsActionButtonSpell(index) then
			local spell = GetActionButtonSpell(index);
			if spell and spell.name == spellName then
				return true;
			end
		end
	end
	return false;
end

-- Whether the spell of that name is something to put on the action bar. Dash has a key instead.
local function IsButtonSpell(spellName)
	local index = 0;
	local spell = GetSpell(index);
	while spell do
		if spell.name == spellName then
			return spell:IsAbility() and not IsPassiveSpell(spell) and spell.id ~= SPELL_DASH;
		end
		index = index + 1;
		spell = GetSpell(index);
	end
	return false;
end

local function HasAura(spellId)
	local player = Player();
	for index = 0, player:GetAuraCount() - 1 do
		local aura = player:GetAura(index);
		local spell = aura and aura:GetSpell();
		if spell and spell.id == spellId then
			return true;
		end
	end
	return false;
end

-- The steps of the guided start, in order. When a step is done is decided by the engine.
--   target    names what the hint points at (see Tutorial.lua), nil for nothing
--   inCombat  the step may be shown during a fight
--   perClass  the texts are those of the active class
--   untaken   shown instead while quest 1 is not in the log
TutorialGuidedSteps = {
	{ name = "WALK", binding = "MOVEFORWARD" },
	{ name = "TALK" },
	{
		name = "AREA", target = "QuestTrackerFrame", binding = "TOGGLEWORLDMAP",
		untaken = { name = "ACCEPT" },
	},
	{ name = "FIGHT", target = "ActionButton1", inCombat = true, perClass = true },
	{ name = "LOOT" },
	{ name = "RETURN", target = "QuestTrackerFrame" },
};

-- The contextual hints. If several could be shown, the first of this list wins.
--   id            stored in the database: never reuse or renumber one
--   condition     the reason for the hint exists right now
--   isDone        the player has done what the hint is about
--   doneEvents    events that mean the same while the hint is shown (true, or a function that gets the arguments)
--   onEvent       events the lesson takes notes on, shown or not (function that gets session and arguments)
--   doneWhenGone  the hint is done when its reason is gone
--   onlyWhileWanted  the hint leaves the screen with its reason, without being done, and comes back with it
--   inCombat      may be shown during a fight
--   noGap         may be shown right after another hint
--   interrupts    replaces whatever is shown
TutorialLessons = {
	{
		id = 24, name = "DEATH", target = "StaticDialog",
		inCombat = true, noGap = true, interrupts = true, doneWhenGone = true,
		condition = function()
			return not Player():IsAlive();
		end,
	},
	{
		id = 27, name = "VENDOR", target = "VendorFrame", noGap = true, doneWhenGone = true,
		condition = WindowIsOpen("VendorFrame"),
	},
	{
		id = 28, name = "TRAINER", target = "TrainerFrame", noGap = true, doneWhenGone = true,
		condition = WindowIsOpen("TrainerFrame"),
	},
	{
		id = 35, name = "EMOTE_BAR", target = "EmoteList", noGap = true, doneWhenGone = true,
		condition = WindowIsOpen("EmoteList"),
	},
	{
		id = 23, name = "REST", binding = "SITORSTAND",
		condition = function()
			local player = Player();
			return player:IsAlive() and player:GetHealth() < player:GetMaxHealth() * REST_BELOW_HEALTH;
		end,
		-- Food makes the character sit down, too.
		isDone = function()
			return IsPlayerSitting();
		end,
	},
	{
		id = 20, name = "ATTRIBUTES", target = "MENUBAR_TOOLTIP_CHARACTER", binding = "TOGGLECHARACTERWINDOW",
		condition = function()
			return Player():GetAvailableAttributePoints() > 0;
		end,
		isDone = WindowIsOpen("CharacterWindow"),
	},
	{
		id = 21, name = "TALENTS", target = "MENUBAR_TOOLTIP_TALENTS", binding = "TOGGLETALENTS",
		condition = function()
			return Player():GetTalentPoints() > 0;
		end,
		isDone = WindowIsOpen("TalentFrame"),
	},
	{
		id = 22, name = "UPGRADE", target = "MENUBAR_TOOLTIP_INVENTORY", binding = "TOGGLEINVENTORY",
		condition = function(session)
			-- Looks at every item, so not each time it is asked.
			if session.upgradeCheckAt == nil or session.now >= session.upgradeCheckAt then
				session.upgradeCheckAt = session.now + UPGRADE_CHECK_INTERVAL;
				session.hasUpgrade = HasUpgradeInBags();
			end
			return session.hasUpgrade;
		end,
		doneEvents = { EQUIPMENT_CHANGED = true },
	},
	{
		id = 36, name = "BAGS", target = "InventoryFrame", noGap = true, onlyWhileWanted = true,
		condition = WindowIsOpen("InventoryFrame"),
	},
	{
		id = 37, name = "REALM_BAGS", target = "InventoryFrame", onlyWhileWanted = true,
		condition = function(session)
			return session.windows["InventoryFrame"] == true and IsTutorialLessonDone(LESSON_BAGS);
		end,
	},
	{
		id = 26, name = "SPELL", target = "MENUBAR_TOOLTIP_SPELLBOOK", binding = "TOGGLESPELLBOOK",
		doneWhenGone = true,
		onEvent = {
			SPELL_LEARNED = function(session, name)
				session.learnedSpell = name;
			end,
		},
		condition = function(session)
			local name = session.learnedSpell;
			return name ~= nil and IsButtonSpell(name) and not IsOnActionBar(name);
		end,
		isDone = WindowIsOpen("SpellBook"),
	},
	{
		id = 29, name = "PROFESSIONS", target = "MENUBAR_TOOLTIP_PROFESSIONS", binding = "TOGGLEPROFESSIONS",
		condition = function()
			return HasProfessions();
		end,
		isDone = WindowIsOpen("CraftingFrame"),
	},
	{
		id = 31, name = "DUNGEON",
		condition = function()
			return IsInInstance();
		end,
	},
	{
		id = 30, name = "GROUP", target = "PartyMember1",
		condition = function()
			return HasPartyMember(1);
		end,
	},
	{
		id = 32, name = "DASH", binding = "DASH",
		condition = function()
			return IsPlayerSpellKnown(SPELL_DASH);
		end,
		isDone = function()
			return HasAura(SPELL_DASH);
		end,
	},
	{
		id = 33, name = "GLIDER", binding = "JUMP",
		condition = function()
			return IsPlayerSpellKnown(SPELL_GLIDER)
				and GetInventorySlotItem("player", GetComparisonInventorySlot("GLIDER", 0)) ~= nil;
		end,
		isDone = function()
			return IsPlayerGliding();
		end,
	},
	{
		id = 25, name = "CLASSES",
		condition = function()
			return Player():GetLevel() >= CLASS_UNLOCK_LEVEL;
		end,
	},
	{
		id = 34, name = "EMOTES", target = "MENUBAR_TOOLTIP_EMOTES",
		condition = function()
			-- Whoever has had the window open needs nobody to point at it.
			return Player():GetLevel() >= EMOTES_LEVEL and not IsTutorialLessonDone(LESSON_EMOTE_BAR);
		end,
		isDone = WindowIsOpen("EmoteList"),
	},
};

for classId = 0, TUTORIAL_CLASS_COUNT - 1 do
	table.insert(TutorialLessons, {
		id = TUTORIAL_LESSON_CLASS + classId, name = "CLASS_" .. classId, target = "ActionButton1",
		inCombat = true, noGap = true,
		condition = function()
			if GetActiveClassId() ~= classId then
				return false;
			end

			local target = GetUnit("target");
			return target ~= nil and target:IsAlive() and target:IsHostile();
		end,
		doneEvents = {
			PLAYER_SPELL_CAST_FINISH = function(succeeded)
				return succeeded;
			end,
		},
	});
end
