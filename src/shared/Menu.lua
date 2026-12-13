--!nonstrict
--[[
	Menu — a world-space, part-based menu board built entirely from code.

	Port of the hand-built `Workspace.Menu` model:

		MenuBase      2 x 3.1 x 0.1 plate
		NamePart      1.4 x 0.3 x 0.1 title bar, sitting on top of the plate
		Rounding x2   0.1 x 0.3 x 0.3 wedges that round the shoulders
		Buttons       1.8 x 0.4 x 0.1, six per page, 0.1 in front of the plate
		Next/Previous 1.8 x 0.4 x 0.1 page arrows, 1 stud left of the board

	Those are the base dimensions; every board multiplies them by `Scale`
	(default 0.5, so the default menu is half these numbers).

	Everything is created at runtime, so a menu can be spawned, skinned, paged
	and destroyed.

	VR is built in: when a headset is present the board rides on the hand it
	is on, its face on that controller's inward side, stays hidden until the
	hand's grip (L1 / R1) is held, and presses buttons with the opposite
	hand's fingertip. Roblox's controller models are hidden, and presses
	pulse the haptics.

		Menu.new(hand, plateColor, buttonColor, textColor)   -- old call style
		Menu.new{ Hand = "Right", Title = "Settings", ... }  -- config style

	The config table accepts Hand, Title, MaxButtons, ButtonSpacing,
	ButtonOffset, Scale, PlateColor / ButtonColor / TextColor (or
	Colors = { Plate, Button, Text }), Parent, CFrame, and the old
	positional colors, plus VR / VRHeight / Haptics / HapticsIntensity /
	Fingertip / HideControllers. Scale defaults to 0.5; pass 1 for the
	original size.

		menu:AddButton("Respawn", function(button) end)
		menu:CloseButton("Close")            -- adds a button that destroys the menu
		menu:AddCleanup(connection, instance) -- extra things to dispose on destroy
		menu:NextPage() / menu:PrevPage() / menu:SetPage(n)
		menu:PivotTo(cframe)                 -- move the whole board
		menu:GetElementAtPoint(point, radius)
		menu:ActivateAtPoint(point, radius)
		menu:Raycast(origin, direction, distance)
		menu:EnableVR() / menu:DisableVR() / menu:IsVRActive()
		menu:SetVisible(bool) / menu:IsVisible()
		menu:Destroy()
]]

local HapticService = game:GetService("HapticService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")
local Workspace = game:GetService("Workspace")

local Menu = {}
Menu.__index = Menu

Menu.Button = {}
Menu.Button.__index = Menu.Button

-- Layout ---------------------------------------------------------------------
-- Offsets are relative to the plate's center. The board's front faces -Z.

local PLATE_SIZE = Vector3.new(2, 3.1, 0.1)
local NAME_SIZE = Vector3.new(1.4, 0.3, 0.1)
local CORNER_SIZE = Vector3.new(0.1, 0.3, 0.3)
local BUTTON_SIZE = Vector3.new(1.8, 0.4, 0.1)

local PLATE_HALF_HEIGHT = PLATE_SIZE.Y * 0.5
local NAME_Y = PLATE_HALF_HEIGHT + NAME_SIZE.Y * 0.5
local CORNER_X = NAME_SIZE.X * 0.5 + CORNER_SIZE.Z * 0.5

local BUTTON_DEPTH = -0.1
local PAGE_BUTTON_X = -2
local PAGE_PREVIOUS_Y = -0.75
local PAGE_NEXT_Y = -1.25

local HALF_TURN = math.pi * 0.5

local DEFAULT_COLORS = {
	Plate = Color3.fromRGB(91, 93, 105),
	Button = Color3.fromRGB(99, 95, 98),
	Text = Color3.fromRGB(255, 255, 255),
}

local DEFAULTS = {
	Hand = "Right",
	Title = "Menu",
	Scale = 0.5,
	MaxButtons = 6,
	ButtonSpacing = 0.5,
	ButtonOffset = 0.1,
}

local VR_DEFAULTS = {
	HandHeight = 0.2,
	HapticsIntensity = 0.6,
	FingertipRadius = 0.05,
	FingertipForward = 0.06,
}

local USER_CFRAME = {
	Left = Enum.UserCFrame.LeftHand,
	Right = Enum.UserCFrame.RightHand,
}

local OPPOSITE_HAND = {
	Left = "Right",
	Right = "Left",
}

local GRIP_BUTTON = {
	Left = Enum.KeyCode.ButtonL1,
	Right = Enum.KeyCode.ButtonR1,
}

-- Which way the board's face points, from the controller it is mounted on:
-- the inward side (right face of the left hand, left face of the right hand).
local HAND_SIDE = {
	Left = 1,
	Right = -1,
}

-- True once any menu has switched Roblox's hand models off.
local controllersHidden = false

-- Helpers --------------------------------------------------------------------

-- Text canvases are rendered at this many pixels on their longest edge so the
-- labels stay sharp at any `Scale`.
local TEXT_CANVAS_EDGE = 1024

local function newPart(name, size, color, parent)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true
	part.CanTouch = true
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.LeftSurface = Enum.SurfaceType.Smooth
	part.RightSurface = Enum.SurfaceType.Smooth
	part.FrontSurface = Enum.SurfaceType.Smooth
	part.BackSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function attachText(part, text, textColor)
	local surface = Instance.new("SurfaceGui")
	surface.Name = "SurfaceGui"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	-- A fixed canvas keeps text sharp no matter how small Scale is.
	local width = math.max(part.Size.X, 1e-3)
	local height = math.max(part.Size.Y, 1e-3)
	local pixelScale = TEXT_CANVAS_EDGE / math.max(width, height)
	surface.CanvasSize = Vector2.new(
		math.max(1, math.round(width * pixelScale)),
		math.max(1, math.round(height * pixelScale))
	)
	surface.ClipsDescendants = true
	surface.LightInfluence = 1
	surface.Brightness = 1
	surface.AlwaysOnTop = false
	surface.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "TextLabel"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Position = UDim2.fromScale(0, 0)
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.DenkOne
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.ZIndex = 1
	label.Parent = surface

	return label
end

local function partContainsPoint(part, point, radius)
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size * 0.5
	return math.abs(localPoint.X) <= half.X + radius
		and math.abs(localPoint.Y) <= half.Y + radius
		and math.abs(localPoint.Z) <= half.Z + radius
end

-- Disposes one object registered through Menu:AddCleanup.
local function disposeCleanup(object)
	local kind = typeof(object)
	if kind == "RBXScriptConnection" then
		if object.Connected then
			object:Disconnect()
		end
	elseif kind == "Instance" then
		object:Destroy()
	elseif type(object) == "function" then
		local ok, err = pcall(object)
		if not ok then
			warn("[Menu] cleanup callback failed: " .. tostring(err))
		end
	elseif type(object) == "thread" then
		pcall(task.cancel, object)
	elseif object ~= nil then
		warn("[Menu] AddCleanup cannot dispose " .. kind)
	end
end

local function normalizeHand(value)
	local hand = tostring(value or DEFAULTS.Hand)
	hand = hand:sub(1, 1):upper() .. hand:sub(2):lower()
	if hand ~= "Left" and hand ~= "Right" then
		error('Menu: Hand must be "Left" or "Right", got ' .. tostring(value), 3)
	end
	return hand
end

local function resolveColor(config, key, default)
	local direct = config[key .. "Color"]
	if direct ~= nil then
		return direct
	end
	local colors = config.Colors
	if typeof(colors) == "table" and colors[key] ~= nil then
		return colors[key]
	end
	return default
end

-- Returns the headset-space CFrame of a tracked hand, in world space, or nil.
local function getUserCFrame(kind)
	if not RunService:IsClient() then
		return nil
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ok, enabled = pcall(function()
		return VRService.VREnabled
	end)
	if not ok or not enabled then
		return nil
	end
	if not VRService:GetUserCFrameEnabled(kind) then
		return nil
	end
	local offset = VRService:GetUserCFrame(kind)
	if offset == CFrame.identity then
		return nil
	end
	offset = offset.Rotation + offset.Position * camera.HeadScale
	return camera.CFrame * offset
end

-- Menu -----------------------------------------------------------------------

function Menu.new(handOrConfig, plateColor, buttonColor, textColor)
	local config
	if typeof(handOrConfig) == "table" then
		config = handOrConfig
	else
		config = {
			Hand = handOrConfig,
			PlateColor = plateColor,
			ButtonColor = buttonColor,
			TextColor = textColor,
		}
	end

	local self = setmetatable({}, Menu)

	self.Hand = normalizeHand(config.Hand)
	self.Title = tostring(config.Title or DEFAULTS.Title)
	self.MaxButtons = math.max(1, math.floor(config.MaxButtons or DEFAULTS.MaxButtons))
	self.PlateColor = resolveColor(config, "Plate", DEFAULT_COLORS.Plate)
	self.ButtonColor = resolveColor(config, "Button", DEFAULT_COLORS.Button)
	self.TextColor = resolveColor(config, "Text", DEFAULT_COLORS.Text)

	self.Scale = math.max(0.05, config.Scale or DEFAULTS.Scale)
	local scale = self.Scale
	self.ButtonSpacing = (config.ButtonSpacing or DEFAULTS.ButtonSpacing) * scale
	self.ButtonOffset = (config.ButtonOffset or DEFAULTS.ButtonOffset) * scale

	self._plateSize = PLATE_SIZE * scale
	self._nameSize = NAME_SIZE * scale
	self._cornerSize = CORNER_SIZE * scale
	self._buttonSize = BUTTON_SIZE * scale
	self._nameY = NAME_Y * scale
	self._cornerX = CORNER_X * scale
	self._buttonDepth = BUTTON_DEPTH * scale
	self._pageButtonX = PAGE_BUTTON_X * scale
	self._pagePreviousY = PAGE_PREVIOUS_Y * scale
	self._pageNextY = PAGE_NEXT_Y * scale

	self.VR = config.VR ~= false
	self.VRHeight = config.VRHeight or VR_DEFAULTS.HandHeight
	self.Haptics = config.Haptics ~= false
	self.HapticsIntensity = math.clamp(
		tonumber(config.HapticsIntensity) or VR_DEFAULTS.HapticsIntensity,
		0,
		1
	)
	self.Fingertip = config.Fingertip ~= false
	self.FingertipRadius = config.FingertipRadius or VR_DEFAULTS.FingertipRadius
	self.FingertipForward = config.FingertipForward or VR_DEFAULTS.FingertipForward
	self.HideControllers = config.HideControllers ~= false

	self.Visible = true
	self._vrConnection = nil
	self._fingertip = nil
	self._hovering = nil

	self.Pivot = CFrame.identity
	self.Page = 1
	self.PageCount = 1
	self.Destroyed = false

	self._buttons = {}
	self._offsets = {}
	self._elementByPart = {}
	self._cleanup = {}

	self.Model = Instance.new("Model")
	self.Model.Name = "VR_Menu_" .. self.Hand
	self.Model:SetAttribute("Hand", self.Hand)

	self.Plate = newPart("MenuBase", self._plateSize, self.PlateColor, self.Model)
	self:_Place(self.Plate, CFrame.new())

	self.NamePart = newPart("NamePart", self._nameSize, self.PlateColor, self.Model)
	self:_Place(self.NamePart, CFrame.new(0, self._nameY, 0))
	self.NameLabel = attachText(self.NamePart, self.Title, self.TextColor)

	local roundingRight = newPart("RoundingRight", self._cornerSize, self.PlateColor, self.Model)
	roundingRight.Shape = Enum.PartType.Wedge
	self:_Place(roundingRight, CFrame.new(self._cornerX, self._nameY, 0) * CFrame.Angles(0, -HALF_TURN, 0))
	self.RoundingRight = roundingRight

	local roundingLeft = newPart("RoundingLeft", self._cornerSize, self.PlateColor, self.Model)
	roundingLeft.Shape = Enum.PartType.Wedge
	self:_Place(roundingLeft, CFrame.new(-self._cornerX, self._nameY, 0) * CFrame.Angles(0, HALF_TURN, 0))
	self.RoundingLeft = roundingLeft

	self.PreviousElement = self:_AddElement(
		"PreviousPage",
		"Previous Page",
		function()
			self:PrevPage()
		end,
		CFrame.new(self._pageButtonX, self._pagePreviousY, self._buttonDepth)
	)
	self.PreviousElement.IsPageArrow = true

	self.NextElement = self:_AddElement(
		"NextPage",
		"Next Page",
		function()
			self:NextPage()
		end,
		CFrame.new(self._pageButtonX, self._pageNextY, self._buttonDepth)
	)
	self.NextElement.IsPageArrow = true

	self:_Reflow()
	self:PivotTo(config.CFrame or CFrame.identity)

	local parent = config.Parent
	if parent == nil then
		parent = Workspace
	end
	if parent then
		self.Model.Parent = parent
	end

	self._parent = parent
	if self.VR then
		self:EnableVR()
	end

	return self
end

function Menu:_Place(part, offset)
	self._offsets[part] = offset
	part.CFrame = self.Pivot * offset
end

function Menu:_SlotY(slot)
	return self._plateSize.Y * 0.5 - self.ButtonOffset - self._buttonSize.Y * 0.5 - (slot - 1) * self.ButtonSpacing
end

function Menu:_AddElement(name, text, callback, offset)
	local element = setmetatable({}, Menu.Button)
	element.Menu = self
	element.Text = text
	element.Callback = callback
	element.Enabled = true
	element.Page = 1
	element.Slot = nil
	element.IsPageArrow = false
	element._shown = true

	element.Part = newPart(name, self._buttonSize, self.ButtonColor, self.Model)
	element.Label = attachText(element.Part, text, self.TextColor)
	element.SurfaceGui = element.Label.Parent

	self:_Place(element.Part, offset)
	self._elementByPart[element.Part] = element

	return element
end

function Menu:_Reflow()
	local count = #self._buttons
	self.PageCount = math.max(1, math.ceil(count / self.MaxButtons))
	self.Page = math.clamp(self.Page, 1, self.PageCount)

	for index, button in ipairs(self._buttons) do
		button.Page = math.ceil(index / self.MaxButtons)
		button.Slot = ((index - 1) % self.MaxButtons) + 1
		self:_Place(button.Part, CFrame.new(0, self:_SlotY(button.Slot), self._buttonDepth))
		button:_SetShown(self.Visible and button.Page == self.Page and button.Enabled)
	end

	local multiplePages = self.PageCount > 1
	self.PreviousElement:_SetShown(self.Visible and multiplePages and self.Page > 1 and self.PreviousElement.Enabled)
	self.NextElement:_SetShown(self.Visible and multiplePages and self.Page < self.PageCount and self.NextElement.Enabled)
end

function Menu:_ApplyBoardVisibility()
	local shown = self.Visible
	for _, part in ipairs({ self.Plate, self.NamePart, self.RoundingLeft, self.RoundingRight }) do
		part.Transparency = shown and 0 or 1
		part.CanQuery = shown
		part.CanTouch = shown
	end
	if self.NameLabel and self.NameLabel.Parent then
		self.NameLabel.Parent.Enabled = shown
	end
end

function Menu:SetVisible(visible)
	visible = visible ~= false
	if self.Visible == visible then
		return false
	end
	self.Visible = visible
	self:_ApplyBoardVisibility()
	self:_Reflow()
	if not visible then
		self._hovering = nil
	end
	return true
end

function Menu:IsVisible()
	return self.Visible
end

-- VR --------------------------------------------------------------------------
-- When a headset is present the board rides on `Hand`, mounted on that
-- controller's inward side, and only shows while that hand's grip button is
-- held. The opposite hand's fingertip presses buttons. Everything runs off
-- RenderStepped, client only.

function Menu:EnableVR()
	if self.Destroyed or self._vrConnection then
		return false
	end
	if not RunService:IsClient() then
		return false
	end
	local ok, enabled = pcall(function()
		return VRService.VREnabled
	end)
	if not ok or not enabled then
		return false
	end

	if self.HideControllers and not controllersHidden then
		pcall(function()
			VRService.ControllerModels = Enum.VRControllerModelMode.Disabled
		end)
		controllersHidden = true
	end

	if self.Fingertip then
		self:_GetFingertip()
	end
	self:_SetFingertipVisible(false)
	self:SetVisible(false)

	self._vrConnection = RunService.RenderStepped:Connect(function()
		self:_UpdateVR()
	end)

	return true
end

function Menu:DisableVR()
	if self._vrConnection then
		self._vrConnection:Disconnect()
		self._vrConnection = nil
	end
	if self._fingertip then
		self._fingertip:Destroy()
		self._fingertip = nil
	end
	self._hovering = nil
	if not self.Destroyed then
		self:SetVisible(true)
	end
end

function Menu:IsVRActive()
	return self._vrConnection ~= nil
end

function Menu:_IsGripDown()
	local ok, state = pcall(function()
		return UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
	end)
	if not ok or type(state) ~= "table" then
		return false
	end

	local key = GRIP_BUTTON[self.Hand]
	for _, input in ipairs(state) do
		if input.KeyCode == key and (input.UserInputState == Enum.UserInputState.Begin
			or input.UserInputState == Enum.UserInputState.Change) then
			return true
		end
	end
	return false
end

function Menu:_GetFingertip()
	if self._fingertip and self._fingertip.Parent then
		return self._fingertip
	end

	local tip = Instance.new("Part")
	tip.Name = "VR_MenuFingertip"
	tip.Shape = Enum.PartType.Ball
	tip.Size = Vector3.one * (self.FingertipRadius * 2)
	tip.Anchored = true
	tip.CanCollide = false
	tip.CanQuery = false
	tip.CanTouch = false
	tip.CastShadow = false
	tip.Material = Enum.Material.Neon
	tip.Color = Color3.fromRGB(255, 255, 255)
	tip.Transparency = 1
	tip.Parent = self._parent or Workspace

	self._fingertip = tip
	return tip
end

function Menu:_SetFingertipVisible(visible)
	local tip = self._fingertip
	if not tip or not tip.Parent then
		return
	end
	local transparency = (visible and self.Fingertip) and 0 or 1
	if tip.Transparency ~= transparency then
		tip.Transparency = transparency
	end
end

function Menu:_Pulse(strength)
	local intensity = math.clamp(strength or self.HapticsIntensity or VR_DEFAULTS.HapticsIntensity, 0, 1)
	if not self.Haptics or intensity <= 0 then
		return
	end
	local motor = Enum.VibrationMotor.Small
	pcall(function()
		HapticService:SetMotor(Enum.UserInputType.Gamepad1, motor, intensity)
	end)
	task.delay(0.08, function()
		pcall(function()
			HapticService:SetMotor(Enum.UserInputType.Gamepad1, motor, 0)
		end)
	end)
end

function Menu:_UpdateVR()
	if self.Destroyed then
		return
	end

	local handCFrame = getUserCFrame(USER_CFRAME[self.Hand])
	if not handCFrame then
		self:SetVisible(false)
		self:_SetFingertipVisible(false)
		return
	end

	-- Mount the board on the controller's inward face: the right side of the
	-- left hand, the left side of the right hand. It turns with the controller
	-- instead of facing the headset.
	local center = handCFrame * CFrame.new(0, self.VRHeight, 0)
	local side = center.RightVector * HAND_SIDE[self.Hand]
	self:PivotTo(CFrame.lookAt(center.Position, center.Position + side, center.UpVector))
	self:SetVisible(self:_IsGripDown())

	local fingerCFrame = getUserCFrame(USER_CFRAME[OPPOSITE_HAND[self.Hand]])
	if not fingerCFrame then
		self:_SetFingertipVisible(false)
		self._hovering = nil
		return
	end

	local tip = (fingerCFrame * CFrame.new(0, 0, -self.FingertipForward)).Position
	local fingertip = self._fingertip
	if fingertip and fingertip.Parent then
		fingertip.CFrame = CFrame.new(tip)
	end
	self:_SetFingertipVisible(true)

	if not self.Visible then
		self._hovering = nil
		return
	end

	local element = self:GetElementAtPoint(tip, self.FingertipRadius)
	if element and element ~= self._hovering and element:Press() then
		self:_Pulse()
	end
	self._hovering = element
end

function Menu:PivotTo(cframe)
	if self.Destroyed then
		return
	end
	self.Pivot = cframe
	for part, offset in pairs(self._offsets) do
		if part.Parent then
			part.CFrame = cframe * offset
		end
	end
end

function Menu:GetPivot()
	return self.Pivot
end

function Menu:AddButton(text, callback)
	assert(not self.Destroyed, "Menu:AddButton on a destroyed menu")
	text = tostring(text)

	local button = self:_AddElement("Btn - " .. text, text, callback, CFrame.new())
	table.insert(self._buttons, button)
	self:_Reflow()

	return button
end

function Menu:RemoveButton(button)
	for index, candidate in ipairs(self._buttons) do
		if candidate == button then
			table.remove(self._buttons, index)
			self._offsets[button.Part] = nil
			self._elementByPart[button.Part] = nil
			button.Part:Destroy()
			self:_Reflow()
			return true
		end
	end
	return false
end

function Menu:ClearButtons()
	for _, button in ipairs(self._buttons) do
		self._offsets[button.Part] = nil
		self._elementByPart[button.Part] = nil
		button.Part:Destroy()
	end
	self._buttons = {}
	self.Page = 1
	self:_Reflow()
end

function Menu:CloseButton(text)
	return self:AddButton(text or "Close", function()
		self:Destroy()
	end)
end

function Menu:AddCleanup(...)
	assert(not self.Destroyed, "Menu:AddCleanup on a destroyed menu")
	for index = 1, select("#", ...) do
		local object = select(index, ...)
		if object ~= nil then
			table.insert(self._cleanup, object)
		end
	end
	return self
end

function Menu:SetPage(page)
	if self.Destroyed then
		return false
	end
	page = math.clamp(math.floor(page), 1, self.PageCount)
	if page == self.Page then
		return false
	end
	self.Page = page
	self:_Reflow()
	return true
end

function Menu:NextPage()
	return self:SetPage(self.Page + 1)
end

function Menu:PrevPage()
	return self:SetPage(self.Page - 1)
end

function Menu:GetPage()
	return self.Page
end

function Menu:GetPageCount()
	return self.PageCount
end

function Menu:SetTitle(title)
	self.Title = tostring(title)
	if self.NameLabel then
		self.NameLabel.Text = self.Title
	end
end

function Menu:GetElementAtPoint(point, radius)
	if self.Destroyed or not self.Visible then
		return nil
	end
	radius = radius or 0

	for _, button in ipairs(self._buttons) do
		if button._shown and partContainsPoint(button.Part, point, radius) then
			return button
		end
	end

	if self.PreviousElement._shown and partContainsPoint(self.PreviousElement.Part, point, radius) then
		return self.PreviousElement
	end
	if self.NextElement._shown and partContainsPoint(self.NextElement.Part, point, radius) then
		return self.NextElement
	end

	return nil
end

function Menu:ActivateAtPoint(point, radius)
	local element = self:GetElementAtPoint(point, radius)
	if element and element:Press() then
		return element
	end
	return nil
end

function Menu:Raycast(origin, direction, distance)
	if self.Destroyed or not self.Visible or direction.Magnitude < 1e-4 then
		return nil
	end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { self.Model }

	local result = Workspace:Raycast(origin, direction.Unit * (distance or 20), params)
	if not result then
		return nil
	end

	return self._elementByPart[result.Instance]
end

function Menu:Destroy()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	self:DisableVR()

	-- Drop every press callback so stale button references go inert.
	for _, button in ipairs(self._buttons) do
		button.Callback = nil
	end
	self.PreviousElement.Callback = nil
	self.NextElement.Callback = nil

	-- Dispose anything the user registered before the board itself goes away.
	for _, object in ipairs(self._cleanup) do
		disposeCleanup(object)
	end
	table.clear(self._cleanup)

	self.Model:Destroy()
	table.clear(self._buttons)
	table.clear(self._offsets)
	table.clear(self._elementByPart)
end

-- Button ---------------------------------------------------------------------

function Menu.Button:SetText(text)
	text = tostring(text)
	self.Text = text
	if not self.IsPageArrow then
		self.Part.Name = "Btn - " .. text
	end
	if self.Label then
		self.Label.Text = text
	end
end

function Menu.Button:SetEnabled(enabled)
	self.Enabled = enabled and true or false
	if not self.Menu.Destroyed then
		self.Menu:_Reflow()
	end
end

function Menu.Button:_SetShown(shown)
	self._shown = shown and true or false
	self.Part.Transparency = self._shown and 0 or 1
	self.Part.CanQuery = self._shown
	self.Part.CanTouch = self._shown
	if self.SurfaceGui then
		self.SurfaceGui.Enabled = self._shown
	end
end

function Menu.Button:_Flash()
	local base = self.Menu.ButtonColor
	local highlight = base:Lerp(Color3.new(1, 1, 1), 0.35)

	TweenService:Create(self.Part, TweenInfo.new(0.06), { Color = highlight }):Play()
	task.delay(0.08, function()
		if self.Part.Parent then
			TweenService:Create(self.Part, TweenInfo.new(0.15), { Color = base }):Play()
		end
	end)
end

function Menu.Button:Press()
	if self.Menu.Destroyed or not self._shown or not self.Enabled then
		return false
	end

	self:_Flash()

	if self.Callback then
		local ok, err = pcall(self.Callback, self)
		if not ok then
			warn("[Menu] " .. self.Part.Name .. " callback failed: " .. tostring(err))
		end
	end

	return true
end

return Menu
