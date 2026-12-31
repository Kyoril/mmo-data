
StaticDialogs = {}

-- Space between the text (or edit box) and the buttons below it.
local BUTTON_SPACING = 24;

StaticDialogs["DEATH"] = {
	text = Localize("YOU_DIED"),
	button1 = Localize("DEATH_RELEASE"),
	button2 = nil,
	OnAccept = function()
		ReviveMe();
	end,
	timeout = 0,
	whileDead = true,
	interruptCinematic = true,
	notClosableByLogout = true
};

StaticDialogs["REVIVE_REQUEST"] = {
	text = Localize("REVIVE_REQUEST"),
	button1 = Localize("REVIVE_ACCEPT"),
	button2 = Localize("DECLINE"),
	button3 = Localize("DEATH_RELEASE"),
	OnAccept = function()
		-- Revive: accept the revival offered by another player.
		AcceptRevive();
	end,
	OnCancel = function()
		-- Decline: tell the server we declined, then fall back to the standard
		-- death dialog so the player can still choose to release their body.
		DeclineRevive();
		StaticDialog_Show("DEATH");
	end,
	OnAlt = function()
		-- Release Body: decline the revival and release the spirit immediately.
		DeclineRevive();
		ReviveMe();
	end,
	timeout = 60,
	whileDead = true,
	notClosableByLogout = true
};

StaticDialogs["PARTY_INVITE"] = {
	text = Localize("INVITATION"),
	button1 = Localize("ACCEPT"),
	button2 = Localize("DECLINE"),
	OnAccept = function()
		AcceptGroup();
	end,
	OnCancel = function()
		DeclineGroup();
	end,
	timeout = 60,
	whileDead = true
};

StaticDialogs["GUILD_INVITE"] = {
	text = Localize("GUILD_INVITATION"),
	button1 = Localize("ACCEPT"),
	button2 = Localize("DECLINE"),
	OnAccept = function()
		AcceptGuild();
	end,
	OnCancel = function()
		DeclineGuild();
	end,
	timeout = 60,
	whileDead = true
};

StaticDialogs["FRIEND_INVITE"] = {
	text = Localize("FRIEND_INVITE_WHO"),
	button1 = Localize("ACCEPT"),
	button2 = Localize("CANCEL"),
	hasEditBox = true,
	OnAccept = function()
		local text = StaticDialog.editBox:GetText();
		if (text and text ~= "") then
			FriendInviteByName(text);
		end
	end,
	timeout = 0,
	exclusive = false
};

StaticDialogs["DELETE_ITEM"] = {
	text = Localize("DELETE_ITEM"),
	button1 = Localize("YES"),
	button2 = Localize("NO"),
	OnAccept = function()
		DeleteCursorItem();
	end,
	timeout = 0,
	exclusive = false
};

StaticDialogs["DESTROY_ITEM"] = {
	text = Localize("DESTROY_ITEM"),
	button1 = Localize("YES"),
	button2 = Localize("NO"),
	OnAccept = function()
		-- This will be called when user confirms destruction
		local slotId = GetCursorItemSlot();
		if slotId then
			local item = GetInventorySlotItem("player", slotId);
			if item then
				-- Destroy the entire stack
				local count = item:GetStackCount();
				DestroyItem(slotId, count);
			end
		end
		ClearCursorItem();
	end,
	OnCancel = function()
		-- User cancelled, just clear the cursor
		ClearCursorItem();
	end,
	timeout = 0,
	exclusive = false
};

StaticDialogs["SPLIT_ITEM"] = {
	text = Localize("SPLIT_ITEM_PROMPT"),
	button1 = Localize("SPLIT_ITEM_ACCEPT"),
	button2 = Localize("CANCEL"),
	hasEditBox = true,
	OnAccept = function()
		SplitItemStack_Accept(StaticDialog.editBox:GetText());
	end,
	timeout = 0,
	exclusive = false
};

-- The inventory window knows which slot is for sale and its price.
local function BuyBagSlotDialog(textKey)
	return {
		text = Localize(textKey),
		button1 = Localize("YES"),
		button2 = Localize("NO"),
		GetMoney = function()
			return InventoryFrame_GetBuyPrice();
		end,
		OnAccept = function()
			InventoryFrame_ConfirmBuyBagSlot();
		end,
		timeout = 0,
		exclusive = false
	};
end

StaticDialogs["BUY_BAG_SLOT"] = BuyBagSlotDialog("BUY_BAG_SLOT_CONFIRM");
StaticDialogs["BUY_REALM_BAG_SLOT"] = BuyBagSlotDialog("BUY_REALM_BAG_SLOT_CONFIRM");

StaticDialogs["RESTART_REQUIRED"] = {
	text = Localize("OPTIONS_RESTART_REQUIRED"),
	button1 = Localize("OKAY"),
	button2 = nil,
	timeout = 0,
	whileDead = true,
	exclusive = false
};

StaticDialogs["RESET_TUTORIAL"] = {
	text = Localize("TUTORIAL_RESET_CONFIRM"),
	button1 = Localize("ACCEPT"),
	button2 = Localize("CANCEL"),
	OnAccept = function()
		ResetTutorial();
		OptionsFrame_HostValueReplaced("TutorialEnabled");
	end,
	timeout = 0,
	whileDead = true
};

StaticDialogs["TRADE_REQUEST"] = {
	text = Localize("TRADE_REQUEST_INCOMING"),
	button1 = Localize("ACCEPT"),
	button2 = Localize("DECLINE"),
	OnAccept = function()
		AcceptTradeInvite();
	end,
	OnCancel = function()
		DeclineTradeInvite();
	end,
	timeout = 60,
	exclusive = true,
	whileDead = false
};

-- Outgoing guild actions are separate from the incoming GUILD_INVITE prompt.
StaticDialogs["GUILD_SEND_INVITE"] = {
	text = Localize("GUILD_INVITE_PROMPT"), button1 = Localize("ACCEPT"), button2 = Localize("CANCEL"),
	hasEditBox = true, timeout = 0, exclusive = false,
	OnAccept = function() GuildFrame_SendInvite(); end
};
StaticDialogs["GUILD_REMOVE_MEMBER"] = {
	text = Localize("GUILD_REMOVE_CONFIRM"), button1 = Localize("YES"), button2 = Localize("NO"),
	timeout = 0, exclusive = false,
	OnAccept = function() GuildFrame_ConfirmRemove(); end
};

StaticDialogs["GUILD_EDIT_MOTD"] = {
	text = "%s",
	button1 = Localize("GUILD_MOTD_SAVE"),
	button2 = Localize("CANCEL"),
	hasEditBox = true,
	timeout = 0,
	exclusive = false,
	OnAccept = function() GuildFrame_SaveMOTD(); end
};

-- Renames the persistent pet. The client and the server both validate the name and report a
-- refused one through PET_RESULT.
StaticDialogs["RENAME_PET"] = {
	text = Localize("PET_RENAME_PROMPT"),
	button1 = Localize("ACCEPT"),
	button2 = Localize("CANCEL"),
	hasEditBox = true,
	OnAccept = function()
		local name = StaticDialog.editBox:GetText();
		if (name and name ~= "") then
			PetRename(name);
		end
	end,
	timeout = 0,
	exclusive = false
};

function StaticDialog_OnLoad(self)

end

function StaticDialog_Show(which, text_arg1, text_arg2)

	local info = StaticDialogs[which];
	if (not info) then
		return nil;
	end

	local player = GetUnit("player");
	if (not player:IsAlive() and not info.whileDead) then
		if (info.OnCancel) then
			info.OnCancel();
		end
		return nil;
	end

	if (info.exclusive) then
		local frame = StaticDialog;
		if (frame:IsVisible() and StaticDialogs[frame.which].exclusive) then
			frame:Hide();

			local OnCancel = StaticDialogs[frame.which].OnCancel;
			if (OnCancel) then
				OnCancel(frame.data, "override");
			end
		end
	end

	if (info.cancels) then
		local frame = StaticDialog;
		if (frame:IsVisible() and (frame.which == info.cancels)) then
			frame:Hide();

			local OnCancel = StaticDialogs[frame.which].OnCancel;
			if (OnCancel) then
				OnCancel(frame.data, "override");
			end
		end
	end

	if (which == "DEATH") then
		local frame = StaticDialog;
		if (frame:IsVisible() and not StaticDialogs[frame.which].whileDead) then
			frame:Hide();

			local OnCancel = StaticDialogs[frame.which].OnCancel;
			if (OnCancel) then
				OnCancel(frame.data, "override");
			end
		end
	end

	local dialog = StaticDialog;
	if (dialog:IsVisible() and dialog.which == which) then
		dialog:Hide();

		local OnCancel = StaticDialogs[dialog.which].OnCancel;
		if (OnCancel) then
			OnCancel(dialog.data, "override");
		end
	end

	dialog = StaticDialog;
	if (not dialog) then
		info.OnCancel();
		return nil;
	end

	local text = _G[dialog:GetName().."Label"];
	text:SetText(string.format(StaticDialogs[which].text, text_arg1, text_arg2));
	text:SetHeight(text:GetTextHeight());

	-- Handle edit box if needed
	local editBox = _G[dialog:GetName().."EditBox"];
	if (StaticDialogs[which].hasEditBox) then
		editBox:SetText("");
		editBox:Show();
		dialog.editBox = editBox;
	else
		editBox:Hide();
		dialog.editBox = nil;
	end

	-- A sum of money below the text, e.g. a price
	local moneyFrame = _G[dialog:GetName().."MoneyFrame"];
	if (info.GetMoney) then
		RefreshMoneyFrame(moneyFrame:GetName(), info.GetMoney(), false, false, false);
		moneyFrame:ClearAnchors();
		moneyFrame:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, text, 16);
		moneyFrame:SetAnchor(AnchorPoint.H_CENTER, AnchorPoint.H_CENTER, text, 0);
		moneyFrame:Show();
	else
		moneyFrame:Hide();
	end

	-- Set the buttons of the dialog
	local button1 = _G[dialog:GetName().."Button1"];
	local button2 = _G[dialog:GetName().."Button2"];
	local button3 = _G[dialog:GetName().."Button3"];

	local lastElement = StaticDialogs[which].hasEditBox and editBox or info.GetMoney and moneyFrame or text;

	if ( StaticDialogs[which].button3 ) then
		-- Three-button layout: the middle button is centered, the others flank it.
		button1:ClearAnchors();
		button2:ClearAnchors();
		button3:ClearAnchors();

		button2:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, lastElement, BUTTON_SPACING);
		button2:SetAnchor(AnchorPoint.H_CENTER, AnchorPoint.H_CENTER, lastElement, 0);
		button2:SetWidth(180);
		button2:SetText(StaticDialogs[which].button2);
		button2:Show();

		button1:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, button2, 0);
		button1:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.LEFT, button2, -20);

		button3:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, button2, 0);
		button3:SetAnchor(AnchorPoint.LEFT, AnchorPoint.RIGHT, button2, 20);
		button3:SetWidth(180);
		button3:SetText(StaticDialogs[which].button3);
		button3:Show();
	elseif ( StaticDialogs[which].button2 and
	   ( not StaticDialogs[which].DisplayButton2 or StaticDialogs[which].DisplayButton2() ) ) then
		button1:ClearAnchors();
		button2:ClearAnchors();
		button1:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, lastElement, BUTTON_SPACING);
		button1:SetAnchor(AnchorPoint.RIGHT, AnchorPoint.H_CENTER, lastElement, -6);
		button2:SetAnchor(AnchorPoint.TOP, AnchorPoint.TOP, button1, 0);
		button2:SetAnchor(AnchorPoint.LEFT, AnchorPoint.RIGHT, button1, 16);
		button2:SetText(StaticDialogs[which].button2);
		local width = button2:GetTextWidth();
		if ( width > 180 ) then
			button2:SetWidth(width + 40);
		else
			button2:SetWidth(180);
		end
		button2:Show();
		button3:Hide();
	else
		button1:ClearAnchors();
		button1:SetAnchor(AnchorPoint.TOP, AnchorPoint.BOTTOM, lastElement, BUTTON_SPACING);
		button1:SetAnchor(AnchorPoint.H_CENTER, AnchorPoint.H_CENTER, lastElement, 0);
		button2:Hide();
		button3:Hide();
	end

	if ( StaticDialogs[which].button1 ) then
		button1:SetText(StaticDialogs[which].button1);
		local width = button1:GetTextWidth();
		if ( width > 180 ) then
			button1:SetWidth(width + 40);
		else
			button1:SetWidth(180);
		end
		button1:Show();
	else
		button1:Hide();
	end

	-- Set the miscellaneous variables for the dialog
	dialog.which = which;
	dialog.timeleft = StaticDialogs[which].timeout;
	-- Clear out data
	dialog.data = nil;

	if ( StaticDialogs[which].StartDelay ) then
		dialog.startDelay = StaticDialogs[which].StartDelay();
		button1:Disable();
	else
		dialog.startDelay = nil;
		button1:Enable();
	end

	-- Calculate dialog height based on contents
	local dialogHeight = 32 + text:GetTextHeight() + 8;
	if (dialog.editBox) then
		dialogHeight = dialogHeight + dialog.editBox:GetHeight() + 16;
	end
	if (info.GetMoney) then
		dialogHeight = dialogHeight + moneyFrame:GetHeight() + 16;
	end
	dialogHeight = dialogHeight + BUTTON_SPACING + button1:GetHeight() + 32;
	dialog:SetHeight(dialogHeight);

	-- Show the glue dialog
	StaticDialog:Show();

	-- Ensure we have the focus on the edit box if there is one
	if (dialog.editBox) then
		dialog.editBox:CaptureInput();
	end

	return dialog;
end

function StaticDialog_Hide()
	StaticDialog_Button2Clicked()
end

function StaticDialog_Button1Clicked()
	StaticDialog:Hide();
	
	if (StaticDialogs[StaticDialog.which].OnAccept) then
		StaticDialogs[StaticDialog.which].OnAccept()
	end
end

function StaticDialog_Button2Clicked()
	StaticDialog:Hide();

	if (StaticDialogs[StaticDialog.which].OnCancel) then
		StaticDialogs[StaticDialog.which].OnCancel()
	end
end

function StaticDialog_Button3Clicked()
	StaticDialog:Hide();

	if (StaticDialogs[StaticDialog.which].OnAlt) then
		StaticDialogs[StaticDialog.which].OnAlt()
	end
end
