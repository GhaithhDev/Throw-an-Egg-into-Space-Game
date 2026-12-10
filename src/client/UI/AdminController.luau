--[[
	AdminController

	Drives Main.Frames.AdminPanel. The panel ships in every player's StarterGui,
	so this only wires itself up when the server confirms the local player is an
	admin - and every command is re-validated server-side regardless, since
	hiding a frame proves nothing.

	Layout it expects (built from the donor rows in the place):
		Header / TargetBar / Tabs / Player / Give / Mod / Me / Server / Events /
		Picker / InfoCard

	Rows are self-describing, so the wiring below is generic over every row:
	  - the row's Name is the command;
	  - a "Picker" attribute names the list its primary box chooses from;
	  - an InputFrame is its first value and a DurationInput its second
	    (a row may have neither);
	  - a "Kind" attribute says where a press goes:
	      (none)   RunCommand on the server, which toasts the outcome
	      "Local"  Admin/AdminSelfActions (Fly, Noclip, Freecam, Invisible,
	               Spectate); its button shows ON / OFF
	      "Info"   GetInfo on the server, shown in the InfoCard.
	Adding a row is a Studio change plus a command on the server (or in
	AdminSelfActions), not an edit here.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AurasConfig = require(ReplicatedStorage.Shared.Configs.AurasConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local EventsConfig = require(ReplicatedStorage.Shared.Configs.Events.EventsConfig)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrailsConfig = require(ReplicatedStorage.Shared.Configs.TrailsConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local UIRef = require(script.Parent.UIRef)

--//Modules
local AdminInfoCard = require(script.Parent.Parent.Admin.AdminInfoCard)
local AdminSelfActions = require(script.Parent.Parent.Admin.AdminSelfActions)

local AdminController = {}

local TAB_NAMES = { "Player", "Give", "Mod", "Me", "Server", "Events" }
-- Server-wide tabs ignore the target, so the bar is hidden rather than greyed:
-- a visible target next to a global action reads as if it were scoped.
local TARGETED_TABS = { Player = true, Give = true, Mod = true }

local ACTIVE_TAB_COLOR = Color3.fromRGB(206, 21, 46)
local INACTIVE_TAB_COLOR = Color3.fromRGB(74, 74, 78)
local DISABLED_TRANSPARENCY = 0.6

-- Irreversible or all-server actions take two presses.
local CONFIRM_COMMANDS = { SetCash = true, InstantNight = true, GrowAllEggs = true, ClearInventory = true, ResetData = true, Ban = true, Shutdown = true }
local CONFIRM_WINDOW = 3

-- Rows whose server handler doesn't exist yet stay inert instead of firing a
-- command that would only come back "Unknown command."
local UNWIRED_COMMANDS = {}

local STATUS_TEXT = {
	ThisServer = "online - this server",
	Queued = "queued - applies when online",
	NotFound = "no such Roblox user",
}

-- Shown when a Player/Give row is pressed with no resolved target. Split in
-- two because an empty box and a name the server couldn't find are different
-- mistakes, and "type a name" is actively misleading for the second.
local NO_TARGET_MESSAGE = "Type a target player name first!"
local BAD_TARGET_MESSAGE = "No Roblox user by that name - check the spelling!"

local function sortedByTitle(list)
	table.sort(list, function(a, b) return a.Title < b.Title end)
	return list
end

-- Each entry, then a copy of it per mutation ("Gold Chicken Egg"), so Grant
-- Egg / Grant Animal can give a mutated one. Searching "Rainbow" narrows the
-- list to those.
local function withMutations(list: { { Id: string, Title: string, Hint: string } })
	local all = table.clone(list)
	for _, item in list do
		for _, mutation in MutationsConfig.ORDER do
			table.insert(all, {
				Id = AdminConfig.MutatedId(item.Id, mutation),
				Title = MutationsConfig.DisplayName(item.Title, mutation),
				Hint = `{item.Hint} x{MutationsConfig.Mutations[mutation].Multiplier}`,
			})
		end
	end
	return sortedByTitle(all)
end

-- Every picker list is a shared config the client can read directly, so
-- choosing an item needs no remote at all.
local PICKER_SOURCES: { [string]: () -> { { Id: string, Title: string, Hint: string } } } = {
	Eggs = function()
		local list = {}
		for name, egg in EggsConfig.Eggs do
			table.insert(list, { Id = name, Title = name, Hint = egg.Rarity or "" })
		end
		return withMutations(list)
	end,
	Animals = function()
		local list = {}
		for name, pet in AnimalsConfig.Pets do
			table.insert(list, { Id = name, Title = name, Hint = `${pet.MoneyPerSecond}/s` })
		end
		return withMutations(list)
	end,
	Passes = function()
		-- Flattened to "Category/PassId" because ownership is namespaced by
		-- category (MonetizationService.buildOwnedKey) - the bare pass name
		-- isn't enough to grant with.
		local list = {}
		for category, passes in MonetizationConfig.GamePasses do
			for passId in passes do
				table.insert(list, { Id = `{category}/{passId}`, Title = passId, Hint = category })
			end
		end
		return sortedByTitle(list)
	end,
	Trails = function()
		local list = {}
		for id, item in TrailsConfig.Items do
			table.insert(list, { Id = id, Title = item.Name, Hint = `x{item.Multiplier} Speed` })
		end
		return sortedByTitle(list)
	end,
	Auras = function()
		local list = {}
		for id, item in AurasConfig.Items do
			table.insert(list, { Id = id, Title = item.Name, Hint = `x{item.Multiplier} Speed` })
		end
		return sortedByTitle(list)
	end,
	Events = function()
		local list = {}
		for id, event in EventsConfig.Events do
			table.insert(list, { Id = id, Title = event.Name or id, Hint = event.Description or "" })
		end
		return sortedByTitle(list)
	end,
	-- Teleport to Area: the ids server AdminTeleportSpots accepts, in area
	-- order rather than alphabetical, so the list reads nearest first.
	Destinations = function()
		local list = {
			{ Id = "Base", Title = "Your Base", Hint = "home" },
		}
		for index, area in EggsConfig.AreaOrder do
			table.insert(list, { Id = area, Title = area, Hint = `area {index}` })
		end
		return list
	end,
}

function AdminController.Start(Controllers)
	local isAdmin = Net:Invoke(RemoteConfig.Admin.GetStatus.Name)
	if not isAdmin then
		return
	end

	local panel = UIRef.Await({ "Main", "Frames", "AdminPanel" })
	local popupController = Controllers.PopupController
	local notificationController = Controllers.NotificationController

	local targetBar = panel:WaitForChild("TargetBar")
	local nameBox = targetBar.NameInput.TextBox
	local statusLabel = targetBar.Status
	local picker = panel:WaitForChild("Picker")
	local entryTemplate = picker:WaitForChild("Entry")
	local searchBar = panel:WaitForChild("SearchBar")
	local searchBox = searchBar.SearchInput.TextBox
	local searchCount = searchBar.Status

	local currentTarget: { UserId: number, Name: string, State: string }? = nil
	local actionButtons: { { Button: TextButton, NeedsTarget: boolean } } = {}

	------------------------------------------------------------------
	-- Picker
	------------------------------------------------------------------

	-- A ScrollingFrame child resolves BOTH its Position and its Size against
	-- AbsoluteCanvasSize, so growing the canvas to fit more entries would grow
	-- the entries too. Everything below is therefore expressed as a fraction of
	-- the panel's height and divided by the canvas scale at render time, which
	-- keeps each entry the same size on screen no matter how long the list is.
	-- The three constants are the donor row's own rhythm (0.08 tall, 0.0917
	-- apart, first at 0.062) measured against the original canvas scale of 2.
	local ENTRY_HEIGHT = 0.08 * 2
	local ENTRY_STEP = 0.0917 * 2
	local FIRST_ENTRY = 0.062 * 2
	local BOTTOM_PADDING = 0.06

	local pickerItems: { any } = {}
	local pickerCallback: (({ Id: string, Title: string }) -> ())? = nil

	local function clearEntries()
		for _, child in picker:GetChildren() do
			if child ~= entryTemplate then
				child:Destroy()
			end
		end
	end

	local function closePicker()
		picker.Visible = false
		searchBar.Visible = false
		pickerCallback = nil
		clearEntries()
	end

	local function renderEntries(items)
		clearEntries()

		-- An empty result set would otherwise be an unexplained blank scroll
		-- area, so it gets one inert row saying so.
		local isEmpty = #items == 0
		if isEmpty then
			items = { { Id = "NoMatches", Title = "No matches", Hint = "" } }
		end

		local windowScale = picker.AbsoluteSize.Y / math.max(1, panel.AbsoluteSize.Y)
		local contentScale = FIRST_ENTRY + math.max(0, #items - 1) * ENTRY_STEP
			+ ENTRY_HEIGHT / 2 + BOTTOM_PADDING
		-- Never shrink below the visible window, or short lists would scroll.
		local canvasScale = math.max(windowScale, contentScale)
		picker.CanvasSize = UDim2.fromScale(0, canvasScale)
		picker.CanvasPosition = Vector2.zero
		picker.ScrollingEnabled = contentScale > windowScale

		for index, item in items do
			local entry = entryTemplate:Clone()
			entry.Name = item.Id
			entry.Visible = true
			entry.Size = UDim2.fromScale(0.94, ENTRY_HEIGHT / canvasScale)
			entry.Position = UDim2.fromScale(0.5, (FIRST_ENTRY + (index - 1) * ENTRY_STEP) / canvasScale)
			entry.Title.Text = item.Title
			entry.Hint.Text = item.Hint
			if isEmpty then
				entry.SpawnFrame.Visible = false
			else
				entry.SpawnFrame.Toggle.Activated:Connect(function()
					local callback = pickerCallback
					closePicker()
					if callback then
						callback(item)
					end
				end)
			end
			entry.Parent = picker
		end
	end

	local function applyFilter()
		local query = searchBox.Text:lower():gsub("^%s+", ""):gsub("%s+$", "")
		if query == "" then
			renderEntries(pickerItems)
			searchCount.Text = `{#pickerItems} options`
			return
		end

		local matches = {}
		for _, item in pickerItems do
			if item.Title:lower():find(query, 1, true) or item.Hint:lower():find(query, 1, true) then
				table.insert(matches, item)
			end
		end
		renderEntries(matches)
		searchCount.Text = `{#matches} of {#pickerItems}`
	end

	local function openPicker(sourceName: string, onPicked: ({ Id: string, Title: string }) -> ())
		local source = PICKER_SOURCES[sourceName]
		if not source then
			warn(`AdminController: no picker source named "{sourceName}"`)
			return
		end

		pickerItems = source()
		pickerCallback = onPicked
		searchBox.Text = ""
		applyFilter()
		searchBar.Visible = true
		picker.Visible = true
	end

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		if picker.Visible then
			applyFilter()
		end
	end)

	------------------------------------------------------------------
	-- Target bar
	------------------------------------------------------------------

	-- Dims a target-less row's button but leaves it clickable: an Interactable =
	-- false button fires no Activated at all, so pressing one would give no
	-- feedback beyond the dimming itself. Clicking it now says what's missing,
	-- and the guard in wireRow is what actually blocks the command.
	local function refreshActionButtons()
		local enabled = currentTarget ~= nil and currentTarget.State ~= "NotFound"
		for _, entry in actionButtons do
			local usable = not entry.NeedsTarget or enabled
			entry.Button.BackgroundTransparency = usable and 0 or DISABLED_TRANSPARENCY
		end
	end

	local function resolveTarget()
		local text = nameBox.Text
		if text == "" then
			currentTarget = nil
			statusLabel.Text = "no target set"
			refreshActionButtons()
			return
		end

		statusLabel.Text = "checking..."
		local result = Net:Invoke(RemoteConfig.Admin.ResolveTarget.Name, text)
		if not result or result.State == "NotFound" then
			currentTarget = nil
			statusLabel.Text = STATUS_TEXT.NotFound
		else
			currentTarget = result
			nameBox.Text = result.Name
			statusLabel.Text = STATUS_TEXT[result.State] or result.State
		end
		refreshActionButtons()
	end

	nameBox.FocusLost:Connect(resolveTarget)

	------------------------------------------------------------------
	-- Rows
	------------------------------------------------------------------

	-- Toggle rows' button labels, so AdminSelfActions can flip them to OFF
	-- itself (a respawn switches everything off).
	local toggleLabels: { [string]: TextLabel } = {}
	AdminSelfActions.OnChanged(function(name, on)
		local label = toggleLabels[name]
		if label then
			label.Text = if on then AdminConfig.TOGGLE_ON_TEXT else AdminConfig.TOGGLE_OFF_TEXT
		end
	end)

	-- Where a press goes once the target and confirm checks have passed
	-- (see the header for the three kinds).
	local function sendRow(commandName: string, kind: string?, args: { [string]: any })
		if kind == "Local" then
			local ok, message = AdminSelfActions.Run(commandName, currentTarget)
			if not ok and message then
				notificationController.Show("error", message)
			end
		elseif kind == "Info" then
			local card, err = Net:Invoke(RemoteConfig.Admin.GetInfo.Name, commandName, args)
			if card then
				AdminInfoCard.Show(card)
			elseif err then
				notificationController.Show("error", err)
			end
		else
			Net:Invoke(RemoteConfig.Admin.RunCommand.Name, commandName, args)
		end
	end

	local function wireRow(row: Frame, needsTarget: boolean)
		local commandName = row.Name
		local kind = row:GetAttribute("Kind")
		local button = row.SpawnFrame.Toggle
		local buttonLabel = button.TextLabel
		local defaultText = buttonLabel.Text
		local primaryFrame = row:FindFirstChild("InputFrame")
		local primaryBox = primaryFrame and primaryFrame:FindFirstChild("TextBox") :: TextBox?
		local secondaryFrame = row:FindFirstChild("DurationInput")
		local secondaryBox = secondaryFrame and secondaryFrame:FindFirstChild("TextBox") :: TextBox?

		if kind == "Local" and commandName ~= "Spectate" then
			toggleLabels[commandName] = buttonLabel
			buttonLabel.Text = if AdminSelfActions.IsOn(commandName) then AdminConfig.TOGGLE_ON_TEXT else AdminConfig.TOGGLE_OFF_TEXT
		end

		if UNWIRED_COMMANDS[commandName] then
			button.Interactable = false
			button.BackgroundTransparency = DISABLED_TRANSPARENCY
			row.Hint.Text = "not implemented yet"
			return
		end

		local pickerName = row:GetAttribute("Picker")
		if pickerName and primaryBox then
			-- The box is TextEditable = false, so a click just focuses it;
			-- hand that off to the picker and release focus immediately.
			primaryBox.Focused:Connect(function()
				primaryBox:ReleaseFocus()
				openPicker(pickerName, function(item)
					primaryBox.Text = item.Title
					row:SetAttribute("PickedId", item.Id)
				end)
			end)
		end

		local awaitingConfirm = false
		local confirmToken = 0

		local function resetConfirm()
			awaitingConfirm = false
			buttonLabel.Text = defaultText
		end

		button.Activated:Connect(function()
			if needsTarget and not currentTarget then
				-- Clicking a button while the name box still has focus releases
				-- that focus first, so FocusLost's resolve is typically still
				-- waiting on the server at this moment - resolve again rather
				-- than rejecting a good name that just hasn't come back yet.
				if nameBox.Text ~= "" then
					resolveTarget()
				end
				if not currentTarget then
					notificationController.Show(
						"error",
						nameBox.Text == "" and NO_TARGET_MESSAGE or BAD_TARGET_MESSAGE
					)
					return
				end
			end

			if CONFIRM_COMMANDS[commandName] and not awaitingConfirm then
				awaitingConfirm = true
				buttonLabel.Text = "CONFIRM?"
				confirmToken += 1
				local token = confirmToken
				task.delay(CONFIRM_WINDOW, function()
					if awaitingConfirm and confirmToken == token then
						resetConfirm()
					end
				end)
				return
			end
			if awaitingConfirm then
				resetConfirm()
			end

			sendRow(commandName, kind, {
				UserId = currentTarget and currentTarget.UserId,
				Name = currentTarget and currentTarget.Name,
				A = row:GetAttribute("PickedId") or (primaryBox and primaryBox.Text),
				B = secondaryBox and secondaryBox.Text or nil,
			})
		end)

		table.insert(actionButtons, { Button = button, NeedsTarget = needsTarget })
	end

	for _, tabName in TAB_NAMES do
		local needsTarget = TARGETED_TABS[tabName] == true
		for _, row in panel[tabName]:GetChildren() do
			if row:IsA("Frame") then
				wireRow(row, needsTarget)
			end
		end
	end

	------------------------------------------------------------------
	-- Tabs
	------------------------------------------------------------------

	local function showTab(activeName: string)
		closePicker()
		AdminInfoCard.Hide()
		for _, tabName in TAB_NAMES do
			panel[tabName].Visible = (tabName == activeName)
			panel.Tabs[tabName].Toggle.BackgroundColor3 =
				(tabName == activeName) and ACTIVE_TAB_COLOR or INACTIVE_TAB_COLOR
		end
		targetBar.Visible = TARGETED_TABS[activeName] == true
	end

	for _, tabName in TAB_NAMES do
		panel.Tabs[tabName].Toggle.Activated:Connect(function()
			showTab(tabName)
		end)
	end

	------------------------------------------------------------------
	-- Open / close
	------------------------------------------------------------------

	-- AdminPanel has a valid CloseButton but a deliberately unset
	-- ToggleButton, so PopupController registered it and wired its close
	-- button but gave it no topbar icon - this keybind is the only way in.
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or input.KeyCode ~= AdminConfig.OPEN_KEYBIND then
			return
		end
		if panel.Visible then
			popupController.Close(panel)
		else
			popupController.Open(panel)
		end
	end)

	showTab("Player")
	closePicker()
	refreshActionButtons()
end

return AdminController
