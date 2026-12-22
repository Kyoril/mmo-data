-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
-- Login screen logic (AccountLogin.xml) and the events of the login and realm handshake.

-- Children of AccountLoginContent fade in one after another, in this order.
local ENTRANCE_ORDER = {
	"AccountLoginCaption", "AccountLoginHeadline",
	"AccountNameLabel", "AccountNameField",
	"AccountPasswordLabel", "AccountPasswordField",
	"RememberAccountNameCheck", "RememberAccountNameLabel",
	"LoginButton",
};
local ENTRANCE_STAGGER = 0.045;
local CONTENT_LEFT = 260;
local SLIDE_DISTANCE = 72;

-- Reads a boolean console variable, which is missing entirely until it is first set.
local function IsCvarOn(val)
	return val == "1" or val == "true";
end

-- Slides the login column in and fades its parts in one after another.
local function PlayEntrance(delay)
	delay = delay or 0;
	AccountLoginContent:SetOpacity(1);
	GlueMotion.Offset(AccountLoginContent, "slide", AnchorPoint.LEFT, AnchorPoint.LEFT, nil,
		CONTENT_LEFT - SLIDE_DISTANCE, CONTENT_LEFT, 0.6, delay, GlueEase.OutQuint);
	for index, name in ipairs(ENTRANCE_ORDER) do
		local frame = _G[name];
		frame:SetOpacity(0);
		GlueMotion.Fade(frame, 1, 0.4, delay + (index - 1) * ENTRANCE_STAGGER);
	end
end

-- Puts the keyboard where the player has to type next.
local function FocusFirstEmptyField()
	if AccountNameField:GetText() ~= "" then
		AccountPasswordField:CaptureInput();
	else
		AccountNameField:CaptureInput();
	end
end

-- For whatever opens above the login screen (the options dialog): gives up the keyboard, and takes
-- it back afterwards.
function AccountLogin_ReleaseFields()
	AccountNameField:ReleaseInput();
	AccountPasswordField:ReleaseInput();
end

function AccountLogin_FocusFields()
	FocusFirstEmptyField();
end

-- Shows the login screen (with its entrance) on the gate stage.
function AccountLogin_Show()
	GlueStage_Show("gate");
	AccountLogin:Show();
	LoginButton:Enable();
	PlayEntrance(0.05);
	FocusFirstEmptyField();
end

-- Back to the login screen from anywhere (realm dropped, session kicked, back from the realm list).
function AccountLogin_Return()
	GlueDialog_Hide();
	RealmListFrame:Hide();
	CharSelect:Hide();
	CharCreate:Hide();
	CharSelect_ForgetNewCharacter();
	AccountPasswordField:SetText("");
	AccountLogin_Show();
end

-- Slides the login column out to the left, then calls done.
function AccountLogin_Leave(done)
	AccountNameField:ReleaseInput();
	AccountPasswordField:ReleaseInput();
	GlueMotion.Offset(AccountLoginContent, "slide", AnchorPoint.LEFT, AnchorPoint.LEFT, nil,
		CONTENT_LEFT, CONTENT_LEFT - SLIDE_DISTANCE, 0.25, 0, GlueEase.InCubic);
	GlueMotion.Fade(AccountLoginContent, 0, 0.22, 0, function()
		AccountLogin:Hide();
		AccountLoginContent:SetOpacity(1);
		AccountLoginContent:Show();
		if done then done(); end
	end, GlueEase.InCubic);
end

-- Called when the "remember account name" checkbox was clicked. The client clears the stored
-- account name by itself whenever the option is switched off, so only the option is written
-- here. The password is never stored.
function AccountLogin_OnRememberAccountNameToggled()
	SetCVar("rememberAccountName", RememberAccountNameCheck:IsChecked() and "1" or "0");
	RunConsoleCommand("saveconfig");
end

-- Initiates a login attempt using the values from the name and password fields.
function AccountLogin_Login()
	if not LoginButton:IsEnabled(false) then
		return;
	end

	local username = AccountNameField:GetText();
	local password = AccountPasswordField:GetText();

	LoginButton:Disable();
	GlueDialog_Show("CONNECTING");
	RunConsoleCommand("login " .. username .. " " .. password);
end

-- Called when the realm list was received: the login column makes way for the realm list.
function AccountLogin_OnRealmList()
	-- The list is re-sent every few seconds while the realm list is open: update it in place so
	-- the selection, scroll position and screen stay put.
	if RealmListFrame:IsVisible() then
		RealmList_Update();
		return;
	end

	-- A refresh that lands while a realm connection is in progress must not replace its dialog.
	if GlueDialog:IsVisible() and GlueDialog.which == "CONNECTING_TO_REALM" then
		return;
	end

	GlueDialog_Hide();
	if AccountLogin:IsVisible() then
		AccountLogin_Leave(function() RealmList_Show(); end);
	else
		RealmList_Show();
	end
end

-- Called when the character list is ready: show the characters.
function AccountLogin_OnCharList()
	GlueDialog_Hide();
	CharList_Show();
	if pendingCharListError then
		GlueDialog_Show("ENTER_WORLD_FAILED", pendingCharListError);
		pendingCharListError = nil;
	end
end

function AccountLogin_AuthError(frame, errorCode)
	GlueDialog_Hide();
	LoginButton:Enable();
	GlueDialog_Show("AUTH_ERROR", AUTH_ERROR_STRING[errorCode]);
end

function AccountLogin_OnConnect()
	GlueDialog_Show("CONNECTING");
end

-- Called when the AccountLogin frame is loaded.
function AccountLogin_OnLoad()
	GlueFields_Register(AccountNameField);
	GlueFields_Register(AccountPasswordField);

	AccountLogin:RegisterEvent("AUTH_SUCCESS", function()
		GlueDialog_Show("RETRIEVE_REALM_LIST");
	end);
	AccountLogin:RegisterEvent("AUTH_FAILED", AccountLogin_AuthError);

	AccountLogin:RegisterEvent("REALM_AUTH_SUCCESS", function()
		GlueDialog_Show("RETRIEVE_CHAR_LIST");
	end);
	AccountLogin:RegisterEvent("REALM_AUTH_FAILED", function(frame, errorCode)
		GlueDialog_Hide();
		LoginButton:Enable();
		GlueDialog_Show("REALM_AUTH_ERROR", REALM_AUTH_ERROR_STRING[errorCode]);
	end);

	-- Shown while connecting to a realm (e.g. auto-connecting to the last used realm right after the
	-- realm list arrives). On cancel/confirm it returns to the realm list.
	AccountLogin:RegisterEvent("CONNECTING_TO_REALM", function()
		GlueDialog_Show("CONNECTING_TO_REALM");
	end);

	-- Realm dropped while still in the GlueUI: back to login with an error.
	AccountLogin:RegisterEvent("REALM_DISCONNECTED", function(frame, kickReason)
		-- If the realm just rejected our auth session (e.g. not allowed to connect), the
		-- REALM_AUTH_ERROR dialog is already showing and sends the player back to the realm list on
		-- confirm. The connection close that follows must not replace it.
		if GlueDialog.which == "REALM_AUTH_ERROR" then
			return;
		end

		AccountLogin_Return();

		-- The realm sends a reason when it terminated the session on purpose (account signed in
		-- elsewhere, banned). Anything else is an ordinary drop and gets the generic message.
		local reasonText = kickReason and KICK_REASON_STRING[kickReason];
		if reasonText then
			GlueDialog_Show("SESSION_KICKED_ERROR", reasonText);
		else
			GlueDialog_Show("REALM_DISCONNECTED_ERROR");
		end
	end);

	-- The login server terminated this session, most commonly because the account was signed in
	-- somewhere else while we sat on the realm list. The disconnect follows immediately.
	AccountLogin:RegisterEvent("ACCOUNT_KICKED", function(frame, kickReason)
		-- A reason this client build does not know still means the session is gone, so say
		-- something generic rather than leaving the player on a screen that no longer works.
		local reasonText = (kickReason and KICK_REASON_STRING[kickReason]) or "REALM_DISCONNECTED";
		AccountLogin_Return();
		GlueDialog_Show("SESSION_KICKED_ERROR", reasonText);
	end);

	AccountLogin:RegisterEvent("REALM_LIST", AccountLogin_OnRealmList);
	AccountLogin:RegisterEvent("CHAR_LIST", AccountLogin_OnCharList);
	-- GlueDialog.lua is loaded later, so its functions are looked up when the events fire.
	AccountLogin:RegisterEvent("LOGIN_QUEUE_STATUS", function(frame, position)
		LoginQueue_OnStatus(frame, position);
	end);
	AccountLogin:RegisterEvent("LOGIN_QUEUE_READY", function()
		LoginQueue_OnReady();
	end);
	AccountLogin:RegisterEvent("ENTER_WORLD_REQUESTED", function()
		CharSelect_OnEnterWorldRequested();
	end);
	AccountLogin:RegisterEvent("LOGIN_CONNECT", AccountLogin_OnConnect);

	-- The account name of the last login is only kept while the option is enabled, so an empty
	-- value means there is nothing to restore.
	RememberAccountNameCheck:SetChecked(IsCvarOn(GetCVar("rememberAccountName")));

	local rememberedAccountName = GetCVar("accountName") or "";
	if rememberedAccountName ~= "" then
		AccountNameField:SetText(rememberedAccountName);
	end

	if not realmConnector:IsConnected() then
		FocusFirstEmptyField();
		PlayEntrance(0.45);
	end
end
