-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- Character creation (CharCreate.xml): step 1 picks race, class and gender, step 2 the appearance
-- and the name. The client keeps the choices (Set/GetCharacterRace etc.) and renders CharCreateModel.

CHAR_CREATION_ERROR_STRING = {}
CHAR_CREATION_ERROR_STRING[1] = "CHAR_CREATE_ERR_ERROR"
CHAR_CREATION_ERROR_STRING[2] = "CHAR_CREATE_ERR_NAME_IN_USE"
CHAR_CREATION_ERROR_STRING[3] = "CHAR_CREATE_ERR_DISABLED"
CHAR_CREATION_ERROR_STRING[4] = "CHAR_CREATE_ERR_SERVER_LIMIT"
CHAR_CREATION_ERROR_STRING[5] = "CHAR_CREATE_ERR_ACCOUNT_LIMIT"
CHAR_CREATION_ERROR_STRING[6] = "CHAR_CREATE_ERR_ONLY_EXISTING"

-- Line glyphs of the classes, by class id (the Wayfinder set used in game).
CLASS_ICONS = {}
CLASS_ICONS[0] = "Interface/GameUI/Themes/Wayfinder/Textures/Mage.htex"
CLASS_ICONS[1] = "Interface/GameUI/Themes/Wayfinder/Textures/Warrior.htex"
CLASS_ICONS[2] = "Interface/GameUI/Themes/Wayfinder/Textures/Cleric.htex"
CLASS_ICONS[3] = "Interface/GameUI/Themes/Wayfinder/Textures/Acolyte.htex"
CLASS_ICONS[4] = "Interface/GameUI/Themes/Wayfinder/Textures/Scout.htex"

-- Two columns of choices, 536 wide with a 24 gap (the panel's content is 1096 wide).
local COLUMN_STEP = 560;
local CHOICE_HEIGHT = 104;
local CLASS_HEIGHT = 136;
local ROW_GAP = 16;
local SECTION_LABEL_HEIGHT = 60;		-- caption and its gap above the choices
local PROPERTY_ROW_HEIGHT = 112;

local STEP_BAR_ON = "FFE3C78F";
local STEP_BAR_OFF = "33D7C29A";
local PAGE_SLIDE = 64;

function CharCreate_OnLoad(this)
	SetCharCustomizeFrame(CharCreateModel);
	GlueFields_Register(NewCharacterNameBox);
end

-- Keep the avatar's original property name for lookups and cycling.
local function CustomizationLabel(name)
	local key = "CHAR_CUSTOM_" .. string.upper(name):gsub(" ", "_");
	local label = Localize(key);
	return label ~= key and label or name;
end

function CustomizationPropertyButton_UpdateValue(this)
	local propertyName = this.userData;
	local value = GetCustomizationValue(propertyName);
	if value then
		this:GetChild(3):SetText(CustomizationLabel(value));
	end
end

-- The camera moves between two framings: the whole body and a close-up of the head. They are also the
-- limits of the player's own zoom, which moves on the line between them.
local BODY_DISTANCE = 5.0;
local BODY_OFFSET = 1.0;
local HEAD_DISTANCE = 2.25;
local HEAD_OFFSET = 1.35;			-- at 100% body height

local previewZoom = 0;				-- 0 = whole body, 1 = head
local previewZoomChosen = false;	-- the player zoomed, so changing an option leaves the camera alone

-- The model frame eases the camera to its new place. CharCreateBackdrop is drawn through this camera,
-- so it follows by itself.
local function SetPreviewZoom(zoom)
	previewZoom = math.max(0, math.min(1, zoom));
	local headOffset = HEAD_OFFSET * GetCharacterHeight() / 100;
	CharCreateModel:SetProperty("Zoom", string.format("%.3f", BODY_DISTANCE + (HEAD_DISTANCE - BODY_DISTANCE) * previewZoom));
	CharCreateModel:SetProperty("OffsetY", string.format("%.3f", BODY_OFFSET + (headOffset - BODY_OFFSET) * previewZoom));
end

-- The appearance page frames the head, except while the height changes: that only shows on the whole
-- body, in front of a camera which stands still.
local function FramePreview(wholeBody)
	previewZoomChosen = false;
	SetPreviewZoom(wholeBody and 0 or 1);
end

-- The player's own zoom, by the mouse wheel or the buttons. Positive amounts move closer. It lasts until
-- the page or the body height changes.
local function ZoomPreview(amount)
	previewZoomChosen = true;
	SetPreviewZoom(previewZoom + amount);
end

function CustomizationPropertyButton_Cycle(this, forward)
	CycleCustomizationProperty(this.userData, forward);
	CustomizationPropertyButton_UpdateValue(this);
	if not previewZoomChosen then
		FramePreview(false);
	end
end

local function CreateHeightRow()
	local row = CharacterHeightRow:Clone();
	local valueLabel = row:GetChild(1);
	local slider = row:GetChild(2);

	row:GetChild(0):SetText(Localize("CHAR_HEIGHT"));
	valueLabel:SetText(string.format("%d%%", GetCharacterHeight()));

	-- The handler comes last, so that setting the range does not count as a choice.
	slider:SetMaximum(GetMaxCharacterHeight());
	slider:SetMinimum(GetMinCharacterHeight());
	slider:SetStep(1);
	slider:SetValue(GetCharacterHeight());
	slider:SetOnValueChangedHandler(function(_, value)
		local percent = math.floor(value + 0.5);
		if percent == GetCharacterHeight() then
			return;
		end

		SetCharacterHeight(percent);
		valueLabel:SetText(string.format("%d%%", percent));
		FramePreview(true);
	end);

	return row;
end

function SetupCustomization()
	local propertyCount = GetNumCustomizationProperties();
	CharCreatePropertyList:RemoveAllChildren();

	for i = 0, propertyCount - 1 do
		local propertyName = GetCustomizationProperty(i);

		local button = CustomizationPropertyButton:Clone();
		button:GetChild(0):SetText(CustomizationLabel(propertyName));
		button.userData = propertyName;
		CustomizationPropertyButton_UpdateValue(button);

		CharCreatePropertyList:AddChild(button);

		button:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, i * PROPERTY_ROW_HEIGHT);
		button:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, 0);
		button:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, 0);
	end

	local heightRow = CreateHeightRow();
	CharCreatePropertyList:AddChild(heightRow);
	heightRow:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, propertyCount * PROPERTY_ROW_HEIGHT);
	heightRow:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, 0);
	heightRow:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil, 0);

	CharCreatePropertyList:SetHeight((propertyCount + 1) * PROPERTY_ROW_HEIGHT);
end

local function UpdateChecks(list, value)
	for i = 0, list:GetChildCount() - 1 do
		local button = list:GetChild(i);
		button:SetChecked(button.id == value);
	end
end

function OnRaceChanged()
	UpdateChecks(CharRaceList, GetCharacterRace());
end

function OnClassChanged()
	local classId = GetCharacterClass();
	UpdateChecks(CharClassList, classId);

	-- Localize returns the key itself for a class nobody has written a hint for yet.
	local key = "CLASS_HINT_" .. classId;
	local hint = Localize(key);
	CharClassHint:SetText(hint ~= key and hint or "");
end

function OnGenderChanged()
	UpdateChecks(CharGenderList, GetCharacterGender());
end

-- Places a choice in the two-column grid.
local function PlaceChoice(button, count, height)
	local column = count % 2;
	local row = math.floor(count / 2);
	button:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, nil, row * (height + ROW_GAP));
	button:SetAnchor(AnchorPoint.LEFT, AnchorPoint.LEFT, nil, column * COLUMN_STEP);
end

local function GridHeight(count, height)
	local rows = math.max(1, math.ceil(count / 2));
	return rows * height + (rows - 1) * ROW_GAP;
end

-- Fills the race choices from the server data.
function SetupRaceButtons()
	CharRaceList:RemoveAllChildren();

	local count = 0;
	local firstAvailableRaceId = -1;
	for i = 0, GetNumRaces() - 1 do
		local raceId = GetRaceId(i);
		if IsRaceAvailable(raceId) then
			local btn = ListCheckButtonBase:Clone();
			btn:SetText(GetRaceName(i));
			btn:SetCheckable(true);
			btn.id = raceId;

			CharRaceList:AddChild(btn);
			PlaceChoice(btn, count, CHOICE_HEIGHT);
			btn:SetClickedHandler(function(self)
				OnRaceChange_Clicked(self);
			end);

			count = count + 1;
			if firstAvailableRaceId == -1 then
				firstAvailableRaceId = raceId;
			end
		end
	end

	CharRaceSection:SetHeight(SECTION_LABEL_HEIGHT + GridHeight(count, CHOICE_HEIGHT));

	if firstAvailableRaceId ~= -1 and not IsRaceAvailable(GetCharacterRace()) then
		SetCharacterRace(firstAvailableRaceId);
		SetupCustomization();
	end
end

-- Fills the class choices from the server data.
function SetupClassButtons()
	CharClassList:RemoveAllChildren();

	local count = 0;
	local firstAvailableClassId = -1;
	for i = 0, GetNumClasses() - 1 do
		local classId = GetClassId(i);
		if IsClassAvailable(classId) then
			local btn = ClassCheckButtonBase:Clone();
			btn:SetText(GetClassName(i));
			btn:SetCheckable(true);
			btn.id = classId;
			btn:GetChild(0):SetProperty("Icon", CLASS_ICONS[classId] or "");

			CharClassList:AddChild(btn);
			PlaceChoice(btn, count, CLASS_HEIGHT);
			btn:SetClickedHandler(function(self)
				OnClassChange_Clicked(self);
			end);

			count = count + 1;
			if firstAvailableClassId == -1 then
				firstAvailableClassId = classId;
			end
		end
	end

	CharClassSection:SetHeight(SECTION_LABEL_HEIGHT + GridHeight(count, CLASS_HEIGHT));

	if firstAvailableClassId ~= -1 and not IsClassAvailable(GetCharacterClass()) then
		SetCharacterClass(firstAvailableClassId);
	end
end

-- Step header: caption, title and the progress bars.
local function SetStep(step)
	CharCreateStepCaption:SetText(string.format(Localize("CHAR_CREATE_STEP_FORMAT"), step, 2));
	CharCreateSelectionTitle:SetText(Localize(step == 1 and "CHAR_CREATE_STEP_ORIGIN" or "CHAR_CREATE_STEP_APPEARANCE"));
	GlueMotion.Color(CharCreateStep2Bar, "FillColor", step == 1 and STEP_BAR_ON or STEP_BAR_OFF, step == 1 and STEP_BAR_OFF or STEP_BAR_ON, 0.35);
end

-- Slides a page in from the given side.
local function EnterPage(page, fromRight)
	page:Show();
	page:SetOpacity(0);
	GlueMotion.Fade(page, 1, 0.35, 0.05);
	GlueMotion.Offset(page, "slide", AnchorPoint.LEFT, AnchorPoint.LEFT, nil,
		72 + (fromRight and PAGE_SLIDE or -PAGE_SLIDE), 72, 0.45, 0.05, GlueEase.OutQuint);
	GlueMotion.Offset(page, "slideRight", AnchorPoint.RIGHT, AnchorPoint.RIGHT, nil,
		-72 + (fromRight and PAGE_SLIDE or -PAGE_SLIDE), -72, 0.45, 0.05, GlueEase.OutQuint);
	GlueMotion.Enter(CharCreateSelectionTitle, AnchorPoint.TOP, AnchorPoint.BOTTOM, CharCreateStepCaption, 24, 16, 0, 0.35);
end

function CharCreate_Show()
	-- If no race or class is available, character creation is entirely disabled
	if not IsCharacterCreationAvailable() then
		GlueDialog_Show("CHAR_CREATE_ERR_DISABLED");
		return;
	end

	ResetCharCustomize();
	SetupCustomization();
	SetupRaceButtons();
	SetupClassButtons();

	OnRaceChanged();
	OnClassChanged();
	OnGenderChanged();

	CharSelect:Hide();
	CharCreate_ResetRotation();
	NewCharacterNameBox:SetText("");
	CharCreate_OnNameChanged();
	GlueStage_Show("create");
	CharCreate:Show();
	CharCreate_ShowSelectionPage();

	-- The panel slides in from the left, the light comes up behind the character.
	CharCreatePanel:SetOpacity(0);
	GlueMotion.Fade(CharCreatePanel, 1, 0.45);
	GlueMotion.Offset(CharCreatePanel, "slide", AnchorPoint.LEFT, AnchorPoint.LEFT, nil, 40, 120, 0.6, 0, GlueEase.OutQuint);
	CharCreateGlow:SetOpacity(0);
	GlueMotion.Fade(CharCreateGlow, 1, 1.2, 0.2);
	CharCreateBackdrop:SetOpacity(0);
	GlueMotion.Fade(CharCreateBackdrop, 1, 0.6);
end

function CharCreate_ShowSelectionPage()
	NewCharacterNameBox:ReleaseInput();
	CharCreatePage2:Hide();
	SetStep(1);
	EnterPage(CharCreatePage1, false);
	FramePreview(true);
end

function CharCreate_ShowCustomizationPage()
	CharCreatePage1:Hide();
	SetStep(2);
	EnterPage(CharCreatePage2, true);
	CharCreateShowOutfitButton:SetChecked(IsCharCreateOutfitVisible());
	FramePreview(false);
	NewCharacterNameBox:CaptureInput();
end

function OnRaceChange_Clicked(this)
	if not IsRaceAvailable(this.id) then
		OnRaceChanged();
		return;
	end
	SetCharacterRace(this.id);
	SetupCustomization();
	OnRaceChanged();
end

function OnClassChange_Clicked(this)
	if not IsClassAvailable(this.id) then
		OnClassChanged();
		return;
	end
	SetCharacterClass(this.id);
	OnClassChanged();
end

function OnGenderChange_Clicked(this)
	SetCharacterGender(this.id);
	SetupCustomization();
	OnGenderChanged();
end

function CharCreate_ToggleOutfit(this)
	SetCharCreateOutfitVisible(this:IsChecked());
end

-- Number of characters in a UTF-8 string. string.len counts bytes, and an umlaut is two.
function CharCreate_NameLength(text)
	local _, count = string.gsub(text, "[^\128-\191]", "");
	return count;
end

-- The name. The field itself only takes the letters and the length the realm accepts (MaxLength and
-- AllowedCharacters in CharCreate.xml). Once the player stops typing the realm is asked whether the
-- name is free; CHAR_NAME_CHECKED brings the answer. A name that is too short or taken locks the button.
local MIN_NAME_LENGTH = 3;
local NAME_CHECK_DELAY = 0.4;		-- seconds without a change before the realm is asked
local NAME_AVAILABLE = 0;			-- game::character_name_result
local NAME_IN_USE = 1;
local ERROR_NAME_IN_USE = 2;		-- CHAR_CREATION_FAILED code
local NAME_NEUTRAL = "FF9AA1A6";
local NAME_GOOD = "FF9CC48A";
local NAME_BAD = "FFE08A72";

local nameCheckDelay = nil;			-- seconds until the realm is asked, nil if there is nothing to ask

local function SetNameStatus(key, color, canCreate)
	NewCharacterNameStatus:SetText(key and Localize(key) or "");
	NewCharacterNameStatus:SetProperty("TextColor", color);
	if canCreate then
		CharCreateSubmitButton:Enable();
	else
		CharCreateSubmitButton:Disable();
	end
end

function CharCreate_OnNameChanged()
	local length = CharCreate_NameLength(NewCharacterNameBox:GetText());
	if length < MIN_NAME_LENGTH then
		nameCheckDelay = nil;
		SetNameStatus(length > 0 and "CHAR_NAME_STATUS_TOO_SHORT" or nil, NAME_NEUTRAL, false);
		return;
	end

	-- Until the answer is there the name counts as usable: the realm checks it again on creation.
	nameCheckDelay = NAME_CHECK_DELAY;
	SetNameStatus(nil, NAME_NEUTRAL, true);
end

local function CharCreate_OnNameChecked(self, name, result)
	-- An answer about a name that was changed meanwhile says nothing.
	if name ~= NewCharacterNameBox:GetText() then
		return;
	end
	if result == NAME_AVAILABLE then
		SetNameStatus("CHAR_NAME_STATUS_AVAILABLE", NAME_GOOD, true);
	else
		SetNameStatus(result == NAME_IN_USE and "CHAR_NAME_STATUS_IN_USE" or "CHAR_NAME_STATUS_INVALID", NAME_BAD, false);
	end
end

local function UpdateNameCheck(elapsed)
	if not nameCheckDelay then
		return;
	end
	nameCheckDelay = nameCheckDelay - elapsed;
	if nameCheckDelay <= 0 then
		nameCheckDelay = nil;
		CheckCharacterName(NewCharacterNameBox:GetText());
	end
end

function CharCreate_Submit()
	-- The enter key gets here as well
	if not CharCreateSubmitButton:IsEnabled(false) then
		return;
	end

	local name = NewCharacterNameBox:GetText();

	if CharCreate_NameLength(name) < MIN_NAME_LENGTH then
		GlueDialog_Show("CHAR_CREATE_NAME_TOO_SHORT");
		return;
	end
	if CharCreate_NameLength(name) > 12 then
		GlueDialog_Show("CHAR_CREATE_NAME_TOO_LONG");
		return;
	end
	-- Reject names containing whitespace or digits.
	if string.match(name, "%s") or string.match(name, "%d") then
		GlueDialog_Show("CHAR_CREATE_ERR_INVALID_NAME");
		return;
	end

	GlueDialog_Show("CREATING_CHARACTER");
	CharSelect_ExpectNewCharacter();
	CreateCharacter(name);
end

function CharSelect_Cancel()
	NewCharacterNameBox:ReleaseInput();
	GlueMotion.Fade(CharCreatePanel, 0, 0.2, 0, function()
		CharCreate:Hide();
		CharCreatePanel:SetOpacity(1);
		CharCreatePanel:Show();
		CharList_Show();
	end);
end

-- Turning the character. A drag anywhere beside the panel turns it (presses on the character and
-- the backdrop reach CharCreate, the panel's own controls keep theirs), and so do the two buttons
-- under it: holding one keeps turning, a short press turns by ROTATE_TAP_STEP.
local LEFT_MOUSE_BUTTON = 1;
local DEFAULT_YAW = -120;			-- matches the Yaw property of CharCreateModel
local ROTATE_DEGREES_PER_PIXEL = 0.4;
local ROTATE_DRAG_THRESHOLD = 6;	-- pixels before a press becomes a drag
local ROTATE_HOLD_SPEED = 180;		-- degrees per second while a button is held
local ROTATE_TAP_STEP = 45;			-- a press turns at least this far
local ROTATE_TAP_EASE = 12;			-- how quickly the rest of that step is turned (per second)

local rotateDrag = nil;		-- { x, rotating } while the left button is down beside the panel
local rotateHold = nil;		-- { direction, turned } while a rotate button is held
local rotatePending = 0;	-- degrees of short presses still to turn

-- Zooming: the mouse wheel, or the two zoom buttons. A press zooms one step, holding it goes on.
local ZOOM_WHEEL_STEP = 0.15;		-- share of the whole zoom range per wheel notch
local ZOOM_TAP_STEP = 0.2;
local ZOOM_HOLD_DELAY = 0.25;		-- seconds before a held button goes on zooming
local ZOOM_HOLD_SPEED = 0.8;		-- share of the range per second

local zoomHold = nil;		-- { direction, time } while a zoom button is held

function CharCreate_ResetRotation()
	rotateDrag = nil;
	rotateHold = nil;
	rotatePending = 0;
	CharCreateModel:ResetYaw();
	CharCreateModel:Yaw(DEFAULT_YAW);
end

local function CharCreate_OnMouseDown(self, button)
	if button ~= LEFT_MOUSE_BUTTON or GlueDialog:IsVisible() then
		return false;
	end
	rotateDrag = { x = GetCursorPosition().x, rotating = false };
	return true;
end

local function CharCreate_OnMouseUp(self, button)
	if button == LEFT_MOUSE_BUTTON then
		rotateDrag = nil;
	end
end

local function CharCreate_OnMouseMove(self, x, y, deltaX, deltaY)
	if not rotateDrag then
		return;
	end
	if not rotateDrag.rotating then
		if math.abs(GetCursorPosition().x - rotateDrag.x) < ROTATE_DRAG_THRESHOLD then
			return;
		end
		rotateDrag.rotating = true;
		rotatePending = 0;
	end
	CharCreateModel:Yaw(deltaX * ROTATE_DEGREES_PER_PIXEL);
end

-- direction: 1 turns like a drag to the right, -1 like a drag to the left.
local function SetupRotateButton(button, direction)
	button:SetOnMouseDownHandler(function(self, mouseButton)
		if mouseButton == LEFT_MOUSE_BUTTON then
			rotateHold = { direction = direction, turned = 0 };
		end
	end);
	button:SetOnMouseUpHandler(function(self, mouseButton)
		if mouseButton == LEFT_MOUSE_BUTTON and rotateHold then
			-- A short press still turns a noticeable step.
			rotatePending = rotatePending + rotateHold.direction * math.max(0, ROTATE_TAP_STEP - rotateHold.turned);
			rotateHold = nil;
		end
	end);
end

function CharCreate_OnMouseWheel(self, delta)
	if GlueDialog:IsVisible() then
		return;
	end
	ZoomPreview(delta * ZOOM_WHEEL_STEP);
end

-- direction: 1 moves closer, -1 away.
local function SetupZoomButton(button, direction)
	button:SetOnMouseDownHandler(function(self, mouseButton)
		if mouseButton == LEFT_MOUSE_BUTTON then
			zoomHold = { direction = direction, time = 0 };
			ZoomPreview(direction * ZOOM_TAP_STEP);
		end
	end);
	button:SetOnMouseUpHandler(function(self, mouseButton)
		if mouseButton == LEFT_MOUSE_BUTTON then
			zoomHold = nil;
		end
	end);
end

function CharCreate_OnUpdate(self, elapsed)
	UpdateNameCheck(elapsed);

	if zoomHold then
		zoomHold.time = zoomHold.time + elapsed;
		if zoomHold.time > ZOOM_HOLD_DELAY then
			ZoomPreview(zoomHold.direction * ZOOM_HOLD_SPEED * elapsed);
		end
	end
	if rotateHold then
		local degrees = ROTATE_HOLD_SPEED * elapsed;
		rotateHold.turned = rotateHold.turned + degrees;
		CharCreateModel:Yaw(rotateHold.direction * degrees);
	end
	if rotatePending ~= 0 then
		local step = rotatePending * math.min(1, elapsed * ROTATE_TAP_EASE);
		if math.abs(rotatePending - step) < 0.1 then
			step = rotatePending;
		end
		rotatePending = rotatePending - step;
		CharCreateModel:Yaw(step);
	end
end

function CharCreate_OnHide(self)
	rotateDrag = nil;
	rotateHold = nil;
	rotatePending = 0;
	zoomHold = nil;
	nameCheckDelay = nil;
end

-- From OnLoad: the loader copies the templates' script handlers onto the buttons after this file
-- ran, which would drop handlers set at file scope.
function CharCreate_SetupPreviewControls()
	CharCreate:SetOnMouseDownHandler(CharCreate_OnMouseDown);
	CharCreate:SetOnMouseUpHandler(CharCreate_OnMouseUp);
	CharCreate:SetOnMouseMoveHandler(CharCreate_OnMouseMove);
	SetupRotateButton(CharCreateRotateLeftButton, -1);
	SetupRotateButton(CharCreateRotateRightButton, 1);
	CharCreate:SetOnMouseWheelHandler(CharCreate_OnMouseWheel);
	SetupZoomButton(CharCreateZoomOutButton, -1);
	SetupZoomButton(CharCreateZoomInButton, 1);
end

CharCreate:RegisterEvent("CHAR_NAME_CHECKED", CharCreate_OnNameChecked);

CharCreate:RegisterEvent("CHAR_CREATION_FAILED", function(self, errorCode)
	if errorCode == ERROR_NAME_IN_USE then
		CharCreate_OnNameChecked(self, NewCharacterNameBox:GetText(), NAME_IN_USE);
	end
	CharSelect_ForgetNewCharacter();
	GlueDialog_Show("CHAR_CREATION_ERROR", CHAR_CREATION_ERROR_STRING[errorCode]);
end)
