-- Decides which tutorial hint is shown. No frame access: Tutorial.lua feeds events and time in and draws
-- what GetCurrent() returns, and the unit tests (client_ui_tests) run this file without a UI.
--
-- The guided start is never stored step by step. Its step follows from the character itself (quest 1 not
-- taken, in the log, complete), so a relog or a second character never lands on a step that does not fit.
-- Only walking, finding the area and looting are remembered, for the session.

TutorialEngine = {};

-- Quest status value "complete" (src/shared/game/quest.h).
local QUEST_STATUS_COMPLETE = 1;

local GUIDED_MAX_LEVEL = 3;        -- the guided start is for characters below this level
local WALK_DISTANCE = 5;           -- metres
local LOOT_HINT_KILLS = 2;         -- after that many kills there is no more reminder to loot
local HINT_GAP = 20000;            -- ms between two contextual hints
local HINT_VISIBLE_TIME = 30000;   -- ms until an ignored contextual hint counts as seen

local STEP_WALK, STEP_TALK, STEP_AREA, STEP_FIGHT, STEP_LOOT, STEP_RETURN = 1, 2, 3, 4, 5, 6;

local inWorld = false;     -- the character has entered the world
local session;             -- what is remembered until the next Reset()
local current = nil;       -- what is shown, see GetCurrent()
local currentLesson = nil; -- the contextual lesson behind it, nil for a guided step

local function NewSession()
	return {
		windows = {},
		startX = nil, startZ = nil,
		walked = false,
		areaFound = false,
		looted = false,
		now = nil,
		lastHintEnd = nil,  -- when the last contextual hint went away for good
		visible = {},       -- lesson id -> ms it has been shown
	};
end

session = NewSession();

local function IsActive()
	return inWorld and IsTutorialEnabled() and GetUnit("player") ~= nil;
end

local function Complete(lessonId)
	if not IsTutorialLessonDone(lessonId) then
		CompleteTutorialLesson(lessonId);
	end
end

-- The log entry of the intro quest. Its quest data may still be on the way, so only the entry's own
-- fields are used.
local function FindIntroQuest()
	for i = 0, GetNumQuestLogEntries() - 1 do
		local entry = GetQuestLogEntry(i);
		if entry and entry.id == TUTORIAL_INTRO_QUEST then
			return entry;
		end
	end
	return nil;
end

local function UpdateWalked()
	-- The first quest giver may be in reach already. Whoever talks to them needs no lesson in walking.
	session.walked = session.walked or session.windows["QuestFrame"] == true;
	if session.walked then
		return;
	end

	local x, _, z = GetPlayerPosition();
	if session.startX == nil then
		session.startX, session.startZ = x, z;
		return;
	end

	local dx, dz = x - session.startX, z - session.startZ;
	session.walked = dx * dx + dz * dz >= WALK_DISTANCE * WALK_DISTANCE;
end

-- The guided step the character is at, or nil if there is none right now.
local function GetGuidedStep()
	if IsTutorialLessonDone(TUTORIAL_LESSON_GUIDED) then
		return nil;
	end

	if IsTutorialIntroQuestRewarded() or GetUnit("player"):GetLevel() >= GUIDED_MAX_LEVEL then
		Complete(TUTORIAL_LESSON_GUIDED);
		return nil;
	end

	local quest = FindIntroQuest();
	if not quest then
		if not session.walked then
			return STEP_WALK;
		end
		-- Accepting is explained while the button to do so is on screen.
		return session.windows["QuestFrame"] and STEP_AREA or STEP_TALK;
	end

	local complete = quest.status == QUEST_STATUS_COMPLETE;
	local kills = GetQuestKillProgress(TUTORIAL_INTRO_QUEST);
	if complete or kills > 0 then
		-- The first fight is won, so its class needs no further explanation.
		local classId = GetActiveClassId();
		if classId >= 0 and classId < TUTORIAL_CLASS_COUNT then
			Complete(TUTORIAL_LESSON_CLASS + classId);
		end

		if complete then
			return STEP_RETURN;
		end

		-- A corpse may be empty or belong to a group member, so the hint does not insist.
		return not session.looted and kills <= LOOT_HINT_KILLS and STEP_LOOT or nil;
	end

	session.areaFound = session.areaFound or session.windows["WorldMapFrame"] == true or IsInQuestArea(TUTORIAL_INTRO_QUEST);
	return session.areaFound and STEP_FIGHT or STEP_AREA;
end

local function MakeHint(source, id, step)
	local name = source.name;
	if source.perClass then
		local classId = GetActiveClassId();
		if classId >= 0 and classId < TUTORIAL_CLASS_COUNT then
			name = "CLASS_" .. classId;
		end
	end

	local prefix = "TUTORIAL_" .. name;
	return {
		id = id,
		step = step,
		stepCount = step and #TutorialGuidedSteps or nil,
		titleKey = prefix .. "_TITLE",
		textKey = prefix .. "_TEXT",
		noKeyTextKey = source.binding and (prefix .. "_TEXT_NOKEY") or nil,
		binding = source.binding,
		target = source.target,
		button = step and "skip" or "gotit",
	};
end

local function EndHint(lesson)
	Complete(lesson.id);
	if lesson == currentLesson then
		session.lastHintEnd = session.now;
		current = nil;
		currentLesson = nil;
	end
end

-- Completes contextual lessons that are over and returns the one to show, if any.
local function PickLesson(blocked, inCombat, guidedStep)
	local picked = nil;
	for _, lesson in ipairs(TutorialLessons) do
		if not IsTutorialLessonDone(lesson.id) then
			local shown = (session.visible[lesson.id] or 0) > 0 or lesson == currentLesson;
			local wanted = lesson.condition(session);
			if wanted and lesson.isDone and lesson.isDone(session) then
				EndHint(lesson);
			elseif not wanted and shown and (lesson.doneWhenGone or (lesson.isDone and lesson.isDone(session))) then
				EndHint(lesson);
			elseif wanted or (lesson == currentLesson and not lesson.onlyWhileWanted) then
				local allowed = not blocked and (lesson.inCombat or not inCombat)
					and (lesson.interrupts or not guidedStep);

				-- A hint that is on screen, or was only hidden for a moment, does not wait again.
				local waits = not lesson.noGap and not shown and session.lastHintEnd ~= nil
					and session.now - session.lastHintEnd < HINT_GAP;
				if allowed and not waits then
					if lesson.interrupts then
						return lesson;
					end
					if not picked or lesson == currentLesson then
						picked = lesson;
					end
				end
			end
		end
	end
	return picked;
end

-- Forgets the session: after entering the world and whenever the account's progress was replaced.
function TutorialEngine.Reset()
	session = NewSession();
	current = nil;
	currentLesson = nil;
end

-- Takes a UI event. Besides client events there are WINDOW_SHOWN and WINDOW_HIDDEN with the name of a
-- window, which Tutorial.lua raises.
function TutorialEngine.OnEvent(event, ...)
	if event == "PLAYER_ENTER_WORLD" then
		TutorialEngine.Reset();
		inWorld = true;
	elseif event == "TUTORIAL_STATE_CHANGED" then
		TutorialEngine.Reset();
	elseif event == "WINDOW_SHOWN" then
		session.windows[...] = true;
	elseif event == "WINDOW_HIDDEN" then
		session.windows[...] = nil;
	elseif event == "LOOT_ITEM_RECEIVED" or event == "LOOT_MONEY_NOTIFY" then
		session.looted = true;
	elseif event == "QUEST_ABANDONED" then
		local _, questId = ...;
		if questId == TUTORIAL_INTRO_QUEST then
			session.walked = true;
			session.areaFound = false;
			session.looted = false;
		end
	end

	if not IsActive() then
		return;
	end

	for _, lesson in ipairs(TutorialLessons) do
		if lesson.onEvent and lesson.onEvent[event] then
			lesson.onEvent[event](session, ...);
		end
	end

	if currentLesson and currentLesson.doneEvents then
		local done = currentLesson.doneEvents[event];
		if done == true or (done and done(...)) then
			EndHint(currentLesson);
		end
	end
end

-- Advances to the given time (ms) and decides what is shown. While blocked (cutscene, title card, chat
-- input) nothing is, and the time a hint has left stands still.
function TutorialEngine.Update(nowMs, blocked)
	local elapsed = session.now and nowMs - session.now or 0;
	session.now = nowMs;

	if not IsActive() then
		current = nil;
		currentLesson = nil;
		return;
	end

	if currentLesson then
		local visible = (session.visible[currentLesson.id] or 0) + elapsed;
		session.visible[currentLesson.id] = visible;
		if visible >= HINT_VISIBLE_TIME then
			EndHint(currentLesson);
		end
	end

	if not blocked then
		UpdateWalked();
	end

	local inCombat = IsPlayerInCombat();
	local step = GetGuidedStep();
	local lesson = PickLesson(blocked, inCombat, step);
	if lesson then
		if lesson ~= currentLesson then
			currentLesson = lesson;
			current = MakeHint(lesson, lesson.id, nil);
		end
		return;
	end

	currentLesson = nil;
	current = nil;
	if step and not blocked and (not inCombat or TutorialGuidedSteps[step].inCombat) then
		local source = TutorialGuidedSteps[step];
		if source.untaken and not FindIntroQuest() then
			source = source.untaken;
		end
		current = MakeHint(source, TUTORIAL_LESSON_GUIDED, step);
	end
end

-- What to show: nil, or a table with id, step and stepCount (guided steps only), titleKey, textKey,
-- noKeyTextKey and binding (hints about a key only), target and button ("skip" or "gotit").
function TutorialEngine.GetCurrent()
	return current;
end

-- The key to name in a hint out of those bound to an action: the shortest, so W rather than UP or NUMPAD8.
function TutorialEngine.PickKey(keys)
	local best = nil;
	for _, key in ipairs(keys or {}) do
		if key ~= "" and (best == nil or #key < #best) then
			best = key;
		end
	end
	return best;
end

-- The player has read a contextual hint.
function TutorialEngine.Acknowledge()
	if currentLesson and IsActive() then
		EndHint(currentLesson);
	end
end

-- The player does not want the tutorial. It can be switched on again in the options.
function TutorialEngine.Skip()
	current = nil;
	currentLesson = nil;
	SetTutorialEnabled(false);
end
