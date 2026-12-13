--!nonstrict
--[[
	Menu — a world-space, part-based menu board built entirely from code.

	Port of the hand-built `Workspace.Menu` model, restyled as a dark,
	accented panel:

		MenuBase      2.3 x 3.9 x 0.12 dark plate
		MenuPanel     2.14 x 3.74 face inset with a slim outer border
		NamePart      2.14 x 0.44 header bar with the title and a red X close
		HeaderAccent  thin accent line under the header
		Buttons       1.94 x 0.38, six per page
		Footer        2.14 x 0.34 bar with < / > page arrows and a page count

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
	ButtonOffset, Scale, Parent, CFrame, the old positional colors, and
	color keys as Plate / Panel / Header / Button / Text / Muted / Divider /
	Accent / Activated / ActivatedText / Close (the *Color suffixes also
	work). A color may be a Color3 or a function returning one, called once
	when the menu is built. It also accepts VR / VRHeight / Haptics /
	HapticsIntensity / Fingertip / HideControllers. Scale defaults to 0.5;
	pass 1 for the full base size. VR input thresholds:
	TriggerPressThreshold (0.15), GripPressThreshold (0.30) and
	ThumbstickDeadzone (0.15).

	The header always carries a red X close button; the footer always
	shows < / > page arrows, greyed out when that direction is unavailable.

		menu:AddCategory("Combat")           -- categories are the main page
		category:AddButton("Respawn", function() end)
		category:AddToggle("Auto Parry", true, function(on) end)
		menu:AddButton("Respawn", function() end)  -- default "Main" category
		menu:CloseButton()                   -- returns the built-in header X
		menu:AddCleanup(connection, instance) -- extra things to dispose on destroy
		menu:NextPage() / menu:PrevPage() / menu:SetPage(n)
		menu:OpenCategory(category) / menu:Back() / menu:GetCategory()
		menu:PivotTo(cframe)                 -- move the whole board
		menu:GetElementAtPoint(point, radius)
		menu:ActivateAtPoint(point, radius)
		menu:Raycast(origin, direction, distance)
		menu:EnableVR() / menu:DisableVR() / menu:IsVRActive()
		menu:IsButtonDown("A") / ("B") / ("X") / ("Y")
		menu:GetGrip(side) / menu:IsGripDown(side)          -- L1 / R1
		menu:GetTrigger(side) / menu:IsTriggerDown(side)    -- L2 / R2
		menu:GetJoystick(side) / GetJoystickX / GetJoystickY -- { X, Y, Down }
		menu:IsJoystickDown(side) / menu:IsStickClickDown(side) -- L3 / R3
		menu:GetVRInput()                    -- one snapshot of everything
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

Menu.Toggle = setmetatable({}, { __index = Menu.Button })
Menu.Toggle.__index = Menu.Toggle

Menu.Category = {}
Menu.Category.__index = Menu.Category

-- Layout ---------------------------------------------------------------------
-- Offsets are relative to the plate's center. The board's front faces -Z.

local PLATE_SIZE = Vector3.new(2.3, 3.9, 0.12)
local PANEL_SIZE = Vector3.new(2.14, 3.74, 0.04)
local HEADER_SIZE = Vector3.new(2.14, 0.44, 0.05)
local ACCENT_LINE_SIZE = Vector3.new(2, 0.025, 0.03)
local FOOTER_SIZE = Vector3.new(2.14, 0.34, 0.04)
local DIVIDER_SIZE = Vector3.new(2, 0.02, 0.03)

local BUTTON_SIZE = Vector3.new(1.94, 0.38, 0.08)
local PAGE_ARROW_SIZE = Vector3.new(0.42, 0.3, 0.08)
local PAGE_INDICATOR_SIZE = Vector3.new(0.8, 0.28, 0.03)
local CLOSE_SIZE = Vector3.new(0.34, 0.34, 0.08)
local BACK_SIZE = Vector3.new(0.48, 0.28, 0.08)

local HEADER_Y = 1.67
local ACCENT_LINE_Y = 1.43
local CONTENT_TOP = 1.37
local PAGE_ARROW_X = 0.84
local FOOTER_Y = -1.73
local DIVIDER_Y = -1.53
local CLOSE_X = -0.86
local BACK_X = 0.79

local PLATE_DEPTH = 0
local PANEL_DEPTH = -0.075
local HEADER_DEPTH = -0.09
local ACCENT_DEPTH = -0.12
local BUTTON_DEPTH = -0.14
local CONTROL_DEPTH = -0.16

local DEFAULT_COLORS = {
	Plate = Color3.fromRGB(13, 15, 19),
	Panel = Color3.fromRGB(22, 25, 32),
	Header = Color3.fromRGB(27, 31, 40),
	Button = Color3.fromRGB(35, 41, 54),
	Text = Color3.fromRGB(232, 234, 240),
	Muted = Color3.fromRGB(125, 132, 150),
	Divider = Color3.fromRGB(45, 52, 66),
	Accent = Color3.fromRGB(207, 171, 105),
	Activated = Color3.fromRGB(207, 171, 105),
	ActivatedText = Color3.fromRGB(26, 24, 20),
	Close = Color3.fromRGB(194, 75, 75),
}

local DEFAULTS = {
	Hand = "Right",
	Title = "Menu",
	Scale = 0.5,
	MaxButtons = 6,
	ButtonSpacing = 0.47,
	ButtonOffset = 0.1,
	CategoryName = "Main",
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

local TRIGGER_BUTTON = {
	Left = Enum.KeyCode.ButtonL2,
	Right = Enum.KeyCode.ButtonR2,
}

local STICK_CLICK_BUTTON = {
	Left = Enum.KeyCode.ButtonL3,
	Right = Enum.KeyCode.ButtonR3,
}

local THUMBSTICK_BUTTON = {
	Left = Enum.KeyCode.Thumbstick1,
	Right = Enum.KeyCode.Thumbstick2,
}

-- Left controller face buttons are X (primary) and Y (secondary); the right
-- controller has A (primary) and B (secondary).
local FACE_BUTTONS = {
	Left = { Primary = Enum.KeyCode.ButtonX, Secondary = Enum.KeyCode.ButtonY },
	Right = { Primary = Enum.KeyCode.ButtonA, Secondary = Enum.KeyCode.ButtonB },
}

local FACE_BUTTON_KEYCODES = {
	A = Enum.KeyCode.ButtonA,
	B = Enum.KeyCode.ButtonB,
	X = Enum.KeyCode.ButtonX,
	Y = Enum.KeyCode.ButtonY,
}

local INPUT_DEFAULTS = {
	TriggerPressThreshold = 0.15,
	GripPressThreshold = 0.30,
	ThumbstickDeadzone = 0.15,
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

local function attachText(part, text, textColor, options)
	options = options or {}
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
	label.Position = UDim2.fromScale(options.PaddingLeft or 0, 0)
	label.Size = UDim2.fromScale(
		math.max(0.01, 1 - (options.PaddingLeft or 0) - (options.PaddingRight or 0)),
		1
	)
	label.Font = options.Font or Enum.Font.GothamMedium
	label.Text = text
	label.TextColor3 = textColor
	label.TextScaled = true
	label.TextXAlignment = options.Align or Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.ZIndex = 1
	label.Parent = surface

	return label
end

local function attachAccentBar(surface, color)
	local bar = Instance.new("Frame")
	bar.Name = "AccentBar"
	bar.BackgroundColor3 = color
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.Position = UDim2.fromScale(0, 0)
	bar.Size = UDim2.fromScale(0.012, 1)
	bar.ZIndex = 0
	bar.Parent = surface
	return bar
end

-- Draws a shaft beside the < / > glyph so the footer controls read as arrows.
local function attachArrowStem(element, pointingLeft)
	local label = element.Label
	local stem = Instance.new("Frame")
	stem.Name = "ArrowStem"
	stem.BackgroundColor3 = label.TextColor3
	stem.BorderSizePixel = 0
	stem.ZIndex = 0
	if pointingLeft then
		label.Position = UDim2.fromScale(0.02, 0)
		label.Size = UDim2.fromScale(0.55, 1)
		stem.Position = UDim2.fromScale(0.42, 0.465)
	else
		label.Position = UDim2.fromScale(0.43, 0)
		label.Size = UDim2.fromScale(0.55, 1)
		stem.Position = UDim2.fromScale(0.14, 0.465)
	end
	stem.Size = UDim2.fromScale(0.44, 0.07)
	stem.Parent = label.Parent
	element.ArrowStem = stem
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

local function normalizeSide(value, default)
	local side = tostring(value or default or DEFAULTS.Hand)
	side = side:sub(1, 1):upper() .. side:sub(2):lower()
	if side ~= "Left" and side ~= "Right" then
		return nil
	end
	return side
end

-- Reads the Gamepad1 mirror Roblox exposes for VR controllers. Returns an
-- empty table when no controller state is available.
local function readGamepadState()
	local ok, state = pcall(function()
		return UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1)
	end)
	if not ok or type(state) ~= "table" then
		return {}
	end
	return state
end

local function inputIsDown(input)
	return input ~= nil and (input.UserInputState == Enum.UserInputState.Begin
		or input.UserInputState == Enum.UserInputState.Change)
end

-- Analog depth of a trigger/grip. Some runtimes report a full press with a
-- zero Z, so a down input with no depth counts as 1.
local function inputAnalogValue(input)
	if not inputIsDown(input) then
		return 0
	end
	local position = input.Position
	local depth = position and position.Z or 0
	if depth <= 0 then
		return 1
	end
	return math.clamp(depth, 0, 1)
end

-- Resolves a color from `config`: `AccentColor` or the shorter `Accent` key,
-- falling back to `Colors.Accent`. A function value is called once with no
-- arguments, so a menu can be themed from outside state; it must return a
-- Color3, otherwise the default is used.
local function resolveColor(config, key, default)
	local value = config[key .. "Color"]
	if value == nil then
		value = config[key]
	end
	if value == nil then
		local colors = config.Colors
		if typeof(colors) == "table" then
			value = colors[key]
		end
	end
	if typeof(value) == "function" then
		local ok, result = pcall(value)
		if ok then
			value = result
		else
			warn("[Menu] " .. key .. " color function failed: " .. tostring(result))
			value = nil
		end
	end
	local kind = typeof(value)
	if kind == "Color3" then
		return value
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
	self.PanelColor = resolveColor(config, "Panel", DEFAULT_COLORS.Panel)
	self.HeaderColor = resolveColor(config, "Header", DEFAULT_COLORS.Header)
	self.ButtonColor = resolveColor(config, "Button", DEFAULT_COLORS.Button)
	self.TextColor = resolveColor(config, "Text", DEFAULT_COLORS.Text)
	self.MutedColor = resolveColor(config, "Muted", DEFAULT_COLORS.Muted)
	self.DividerColor = resolveColor(config, "Divider", DEFAULT_COLORS.Divider)
	self.AccentColor = resolveColor(config, "Accent", DEFAULT_COLORS.Accent)
	self.ActivatedColor = resolveColor(config, "Activated", DEFAULT_COLORS.Activated)
	self.ActivatedTextColor = resolveColor(config, "ActivatedText", DEFAULT_COLORS.ActivatedText)
	self.CloseColor = resolveColor(config, "Close", DEFAULT_COLORS.Close)

	self.Scale = math.max(0.05, config.Scale or DEFAULTS.Scale)
	local scale = self.Scale
	self.ButtonSpacing = (config.ButtonSpacing or DEFAULTS.ButtonSpacing) * scale
	self.ButtonOffset = (config.ButtonOffset or DEFAULTS.ButtonOffset) * scale

	self._plateSize = PLATE_SIZE * scale
	self._panelSize = PANEL_SIZE * scale
	self._headerSize = HEADER_SIZE * scale
	self._accentLineSize = ACCENT_LINE_SIZE * scale
	self._footerSize = FOOTER_SIZE * scale
	self._dividerSize = DIVIDER_SIZE * scale
	self._buttonSize = BUTTON_SIZE * scale
	self._pageArrowSize = PAGE_ARROW_SIZE * scale
	self._pageIndicatorSize = PAGE_INDICATOR_SIZE * scale
	self._closeSize = CLOSE_SIZE * scale
	self._backSize = BACK_SIZE * scale

	self._headerY = HEADER_Y * scale
	self._accentLineY = ACCENT_LINE_Y * scale
	self._contentTop = CONTENT_TOP * scale
	self._pageArrowX = PAGE_ARROW_X * scale
	self._footerY = FOOTER_Y * scale
	self._dividerY = DIVIDER_Y * scale
	self._closeX = CLOSE_X * scale
	self._backX = BACK_X * scale

	self._plateDepth = PLATE_DEPTH * scale
	self._panelDepth = PANEL_DEPTH * scale
	self._headerDepth = HEADER_DEPTH * scale
	self._accentDepth = ACCENT_DEPTH * scale
	self._buttonDepth = BUTTON_DEPTH * scale
	self._controlDepth = CONTROL_DEPTH * scale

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

	-- VR input sampling thresholds for GetGrip / GetTrigger / GetJoystick.
	self.TriggerPressThreshold = math.clamp(
		tonumber(config.TriggerPressThreshold) or INPUT_DEFAULTS.TriggerPressThreshold,
		0,
		1
	)
	self.GripPressThreshold = math.clamp(
		tonumber(config.GripPressThreshold) or INPUT_DEFAULTS.GripPressThreshold,
		0,
		1
	)
	self.ThumbstickDeadzone = math.clamp(
		tonumber(config.ThumbstickDeadzone) or INPUT_DEFAULTS.ThumbstickDeadzone,
		0,
		1
	)

	self.Visible = true
	self._vrConnection = nil
	self._fingertip = nil
	self._hovering = nil
	self._pressCooldown = 0

	self.Pivot = CFrame.identity
	self.Page = 1
	self.PageCount = 1
	self.Destroyed = false

	self._categories = {}
	self._defaultCategory = nil
	self._activeCategory = nil
	self._offsets = {}
	self._elementByPart = {}
	self._cleanup = {}

	self.Model = Instance.new("Model")
	self.Model.Name = "VR_Menu_" .. self.Hand
	self.Model:SetAttribute("Hand", self.Hand)

	self.Plate = newPart("MenuBase", self._plateSize, self.PlateColor, self.Model)
	self:_Place(self.Plate, CFrame.new(0, 0, self._plateDepth))

	self.Panel = newPart("MenuPanel", self._panelSize, self.PanelColor, self.Model)
	self:_Place(self.Panel, CFrame.new(0, 0, self._panelDepth))

	self.NamePart = newPart("NamePart", self._headerSize, self.HeaderColor, self.Model)
	self:_Place(self.NamePart, CFrame.new(0, self._headerY, self._headerDepth))
	self.NameLabel = attachText(self.NamePart, self.Title, self.TextColor, {
		Font = Enum.Font.GothamBold,
		PaddingLeft = 0.22,
		PaddingRight = 0.22,
	})

	self.HeaderAccent = newPart("HeaderAccent", self._accentLineSize, self.AccentColor, self.Model)
	self:_Place(self.HeaderAccent, CFrame.new(0, self._accentLineY, self._accentDepth))

	self.Footer = newPart("MenuFooter", self._footerSize, self.HeaderColor, self.Model)
	self:_Place(self.Footer, CFrame.new(0, self._footerY, self._headerDepth))

	self.FooterDivider = newPart("FooterDivider", self._dividerSize, self.DividerColor, self.Model)
	self:_Place(self.FooterDivider, CFrame.new(0, self._dividerY, self._accentDepth))

	self.PageIndicator = newPart("PageIndicator", self._pageIndicatorSize, self.PanelColor, self.Model)
	self:_Place(self.PageIndicator, CFrame.new(0, self._footerY, self._buttonDepth))
	self.PageIndicatorLabel = attachText(self.PageIndicator, "1 / 1", self.MutedColor)

	self.CloseElement = self:_AddElement(
		"Close",
		"X",
		function()
			self:Destroy()
		end,
		CFrame.new(self._closeX, self._headerY, self._controlDepth),
		nil,
		self._closeSize
	)
	self.CloseElement.IsClose = true
	self.CloseElement.BaseColor = self.CloseColor
	self.CloseElement.Part.Color = self.CloseColor
	self.CloseElement.Label.TextColor3 = Color3.fromRGB(255, 246, 246)
	self.CloseElement.Label.Font = Enum.Font.GothamBold
	self.CloseElement.AccentBar.Visible = false

	self.PreviousElement = self:_AddElement(
		"PreviousPage",
		"<",
		function()
			self:PrevPage()
		end,
		CFrame.new(self._pageArrowX, self._footerY, self._buttonDepth),
		nil,
		self._pageArrowSize
	)
	self.PreviousElement.IsPageArrow = true
	self.PreviousElement.Label.Font = Enum.Font.GothamBold
	self.PreviousElement.AccentBar.Visible = false
	attachArrowStem(self.PreviousElement, true)

	self.NextElement = self:_AddElement(
		"NextPage",
		">",
		function()
			self:NextPage()
		end,
		CFrame.new(-self._pageArrowX, self._footerY, self._buttonDepth),
		nil,
		self._pageArrowSize
	)
	self.NextElement.IsPageArrow = true
	self.NextElement.Label.Font = Enum.Font.GothamBold
	self.NextElement.AccentBar.Visible = false
	attachArrowStem(self.NextElement, false)

	self.BackElement = self:_AddElement(
		"Back",
		"Back",
		function()
			self:Back()
		end,
		CFrame.new(self._backX, self._headerY, self._controlDepth),
		nil,
		self._backSize
	)
	self.BackElement.IsBack = true
	self.BackElement.Label.Font = Enum.Font.GothamBold
	self.BackElement.Label.TextColor3 = self.AccentColor
	self.BackElement.AccentBar.Visible = false

	self._boardParts = {
		self.Plate,
		self.Panel,
		self.NamePart,
		self.HeaderAccent,
		self.Footer,
		self.FooterDivider,
		self.PageIndicator,
	}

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
	return self._contentTop - self.ButtonOffset - self._buttonSize.Y * 0.5 - (slot - 1) * self.ButtonSpacing
end

function Menu:_AddElement(name, text, callback, offset, class, size)
	local element = setmetatable({}, class or Menu.Button)
	element.Menu = self
	element.Text = text
	element.Callback = callback
	element.Enabled = true
	element.Page = 1
	element.Slot = nil
	element.IsPageArrow = false
	element._shown = true

	element.Size = size or self._buttonSize
	element.Part = newPart(name, element.Size, self.ButtonColor, self.Model)
	element.Label = attachText(element.Part, text, self.TextColor)
	element.SurfaceGui = element.Label.Parent
	element.AccentBar = attachAccentBar(element.SurfaceGui, self.AccentColor)

	self:_Place(element.Part, offset)
	self._elementByPart[element.Part] = element

	return element
end

function Menu:_CreateCategory(name, isDefault)
	local category = setmetatable({}, Menu.Category)
	category.Menu = self
	category.Name = tostring(name or DEFAULTS.CategoryName)
	category.Buttons = {}
	category.IsDefault = isDefault and true or false

	category.Element = self:_AddElement(
		"Category - " .. category.Name,
		category.Name,
		function()
			self:OpenCategory(category)
		end,
		CFrame.new()
	)
	category.Element.IsCategory = true
	category.Element.Category = category
	category.Element:_SetShown(false)

	if isDefault then
		self._defaultCategory = category
	else
		table.insert(self._categories, category)
	end

	return category
end

function Menu:_GetDefaultCategory()
	if not self._defaultCategory then
		self:_CreateCategory(DEFAULTS.CategoryName, true)
	end
	return self._defaultCategory
end

function Menu:_AllCategories()
	local categories = {}
	if self._defaultCategory then
		table.insert(categories, self._defaultCategory)
	end
	for _, category in ipairs(self._categories) do
		table.insert(categories, category)
	end
	return categories
end

function Menu:_ListedCategories()
	local categories = {}
	if self._defaultCategory and #self._defaultCategory.Buttons > 0 then
		table.insert(categories, self._defaultCategory)
	end
	for _, category in ipairs(self._categories) do
		table.insert(categories, category)
	end
	return categories
end

function Menu:_CurrentButtons()
	if self._activeCategory then
		return self._activeCategory.Buttons
	end

	-- With no explicit categories the default category is the whole menu,
	-- which keeps menus written before categories existed working as before.
	if #self._categories > 0 then
		local elements = {}
		for _, category in ipairs(self:_ListedCategories()) do
			table.insert(elements, category.Element)
		end
		return elements
	end

	if self._defaultCategory then
		return self._defaultCategory.Buttons
	end
	return {}
end

function Menu:_Reflow()
	-- Hide every element first so buttons from other categories, unlisted
	-- categories and the Back control never linger from a previous layout.
	self.BackElement:_SetShown(false)
	self.CloseElement:_SetShown(false)
	self.PreviousElement:_SetShown(false)
	self.NextElement:_SetShown(false)
	for _, category in ipairs(self:_AllCategories()) do
		category.Element:_SetShown(false)
		for _, button in ipairs(category.Buttons) do
			button:_SetShown(false)
		end
	end

	local buttons = self:_CurrentButtons()
	local count = #buttons
	self.PageCount = math.max(1, math.ceil(count / self.MaxButtons))
	self.Page = math.clamp(self.Page, 1, self.PageCount)

	for index, button in ipairs(buttons) do
		button.Page = math.ceil(index / self.MaxButtons)
		button.Slot = ((index - 1) % self.MaxButtons) + 1
		self:_Place(button.Part, CFrame.new(0, self:_SlotY(button.Slot), self._buttonDepth))
		button:_SetShown(self.Visible and button.Page == self.Page and button.Enabled)
	end

	self.PageIndicatorLabel.Text = string.format("%d / %d", self.Page, self.PageCount)

	if self._activeCategory then
		self.BackElement:_SetShown(self.Visible and self.BackElement.Enabled)
	end

	self.CloseElement:_SetShown(self.Visible and self.CloseElement.Enabled)

	-- Page arrows always sit in the footer; unavailable directions stay
	-- visible but grey out and stop accepting presses.
	self.PreviousElement:_SetAvailable(self.Page > 1)
	self.NextElement:_SetAvailable(self.Page < self.PageCount)
	self.PreviousElement:_SetShown(self.Visible)
	self.NextElement:_SetShown(self.Visible)
end

function Menu:_ApplyBoardVisibility()
	local shown = self.Visible
	for _, part in ipairs(self._boardParts) do
		part.Transparency = shown and 0 or 1
		part.CanQuery = shown
		part.CanTouch = shown
	end
	if self.NameLabel and self.NameLabel.Parent then
		self.NameLabel.Parent.Enabled = shown
	end
	if self.PageIndicatorLabel and self.PageIndicatorLabel.Parent then
		self.PageIndicatorLabel.Parent.Enabled = shown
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
	return self:IsGripDown(self.Hand)
end

-- VR input --------------------------------------------------------------------
-- State getters that read the Gamepad1 mirror, the same mapping Roblox uses
-- for VR controllers:
--
--   A / B          right controller face buttons
--   X / Y          left controller face buttons
--   Grip L1 / R1   left / right grip, analog
--   Trigger L2/R2  left / right trigger, analog
--   Stick L3 / R3  left / right thumbstick click
--   Thumbstick1/2  left / right thumbstick
--
-- `side` is "Left" or "Right" and defaults to the menu's Hand. Values are
-- available whether or not VR is currently enabled.

function Menu:_InputSide(side)
	if side == nil then
		return self.Hand
	end
	local normalized = normalizeSide(side, self.Hand)
	if not normalized then
		error('Menu: side must be "Left" or "Right", got ' .. tostring(side), 3)
	end
	return normalized
end

function Menu:_ReadGamepad()
	local byKeyCode = {}
	for _, input in ipairs(readGamepadState()) do
		if input.KeyCode ~= nil then
			byKeyCode[input.KeyCode] = input
		end
	end
	return byKeyCode
end

function Menu:_ReadJoystick(gamepad, side)
	local input = gamepad[THUMBSTICK_BUTTON[side]]
	local x, y = 0, 0
	if inputIsDown(input) and input.Position then
		x = math.clamp(input.Position.X, -1, 1)
		y = math.clamp(input.Position.Y, -1, 1)
	end
	local magnitude = math.sqrt(x * x + y * y)
	if magnitude < self.ThumbstickDeadzone then
		x, y, magnitude = 0, 0, 0
	end
	return {
		X = x,
		Y = y,
		Down = inputIsDown(gamepad[STICK_CLICK_BUTTON[side]]),
		Magnitude = magnitude,
	}
end

-- Face buttons: name is "A", "B", "X" or "Y" (case-insensitive, and an
-- optional "Button" prefix is accepted).
function Menu:IsButtonDown(name)
	local text = tostring(name or ""):upper()
	if text:sub(1, 6) == "BUTTON" then
		text = text:sub(7)
	end
	local keyCode = FACE_BUTTON_KEYCODES[text]
	if not keyCode then
		error('Menu:IsButtonDown expects "A", "B", "X" or "Y", got ' .. tostring(name), 2)
	end
	return inputIsDown(self:_ReadGamepad()[keyCode])
end

function Menu:GetTrigger(side)
	local normalized = self:_InputSide(side)
	return inputAnalogValue(self:_ReadGamepad()[TRIGGER_BUTTON[normalized]])
end

function Menu:IsTriggerDown(side)
	return self:GetTrigger(side) >= self.TriggerPressThreshold
end

function Menu:GetGrip(side)
	local normalized = self:_InputSide(side)
	return inputAnalogValue(self:_ReadGamepad()[GRIP_BUTTON[normalized]])
end

function Menu:IsGripDown(side)
	return self:GetGrip(side) >= self.GripPressThreshold
end

function Menu:GetJoystick(side)
	local normalized = self:_InputSide(side)
	return self:_ReadJoystick(self:_ReadGamepad(), normalized)
end

function Menu:GetJoystickX(side)
	return self:GetJoystick(side).X
end

function Menu:GetJoystickY(side)
	return self:GetJoystick(side).Y
end

-- The thumbstick click (L3 / R3), matching the `Down` field of GetJoystick.
function Menu:IsJoystickDown(side)
	return self:GetJoystick(side).Down
end

function Menu:IsStickClickDown(side)
	return self:IsJoystickDown(side)
end

-- One read of every VR input, useful when several getters are needed in the
-- same frame:
--
--   { A, B, X, Y,
--     Left = { Trigger, TriggerDown, Grip, GripDown, Primary, Secondary, Joystick },
--     Right = { ... } }
function Menu:GetVRInput()
	local gamepad = self:_ReadGamepad()

	local function sideState(side)
		local trigger = inputAnalogValue(gamepad[TRIGGER_BUTTON[side]])
		local grip = inputAnalogValue(gamepad[GRIP_BUTTON[side]])
		return {
			Trigger = trigger,
			TriggerDown = trigger >= self.TriggerPressThreshold,
			Grip = grip,
			GripDown = grip >= self.GripPressThreshold,
			Primary = inputIsDown(gamepad[FACE_BUTTONS[side].Primary]),
			Secondary = inputIsDown(gamepad[FACE_BUTTONS[side].Secondary]),
			Joystick = self:_ReadJoystick(gamepad, side),
		}
	end

	return {
		A = inputIsDown(gamepad[FACE_BUTTON_KEYCODES.A]),
		B = inputIsDown(gamepad[FACE_BUTTON_KEYCODES.B]),
		X = inputIsDown(gamepad[FACE_BUTTON_KEYCODES.X]),
		Y = inputIsDown(gamepad[FACE_BUTTON_KEYCODES.Y]),
		Left = sideState("Left"),
		Right = sideState("Right"),
	}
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
	tip.Material = Enum.Material.SmoothPlastic
	tip.Color = Color3.fromRGB(245, 246, 250)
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
	if element and element ~= self._hovering
		and os.clock() >= self._pressCooldown
		and element:Press() then
		self:_Pulse()
		-- Category, Back and page presses swap the layout under the fingertip;
		-- hold off long enough that the next frame cannot press the new button.
		self._pressCooldown = os.clock() + 0.25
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

-- Categories -----------------------------------------------------------------

function Menu:AddCategory(name)
	assert(not self.Destroyed, "Menu:AddCategory on a destroyed menu")
	local category = self:_CreateCategory(name or "Category", false)
	self:_Reflow()
	return category
end

function Menu:OpenCategory(categoryOrName)
	if self.Destroyed then
		return false
	end
	if categoryOrName == nil then
		return self:Back()
	end

	local category = categoryOrName
	if type(category) == "string" then
		category = nil
		for _, candidate in ipairs(self:_ListedCategories()) do
			if candidate.Name == categoryOrName then
				category = candidate
				break
			end
		end
	end

	if type(category) ~= "table" or category.Menu ~= self then
		return false
	end
	if category == self._activeCategory then
		return false
	end

	self._activeCategory = category
	self.Page = 1
	self:_Reflow()
	return true
end

function Menu:Back()
	if self.Destroyed or not self._activeCategory then
		return false
	end
	self._activeCategory = nil
	self.Page = 1
	self:_Reflow()
	return true
end

function Menu:GetCategory()
	return self._activeCategory
end

function Menu:GetCategories()
	return self:_ListedCategories()
end

function Menu:AddButton(text, callback)
	assert(not self.Destroyed, "Menu:AddButton on a destroyed menu")
	return self:_GetDefaultCategory():AddButton(text, callback)
end

function Menu:AddToggle(text, default, callback)
	assert(not self.Destroyed, "Menu:AddToggle on a destroyed menu")
	return self:_GetDefaultCategory():AddToggle(text, default, callback)
end

function Menu:RemoveButton(button)
	for _, category in ipairs(self:_AllCategories()) do
		if category:RemoveButton(button) then
			return true
		end
	end
	return false
end

function Menu:ClearButtons()
	for _, category in ipairs(self:_AllCategories()) do
		category:ClearButtons()
	end
	self.Page = 1
	self:_Reflow()
end

function Menu:CloseButton()
	-- The top-right X is built in; this stays as a compatibility alias for
	-- scripts written before the header close control existed.
	return self.CloseElement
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

	for _, button in ipairs(self:_CurrentButtons()) do
		if button._shown and partContainsPoint(button.Part, point, radius) then
			return button
		end
	end

	if self._activeCategory and self.BackElement._shown and partContainsPoint(self.BackElement.Part, point, radius) then
		return self.BackElement
	end
	if self.CloseElement._shown and partContainsPoint(self.CloseElement.Part, point, radius) then
		return self.CloseElement
	end
	if self.PreviousElement._shown and self.PreviousElement.Enabled and partContainsPoint(self.PreviousElement.Part, point, radius) then
		return self.PreviousElement
	end
	if self.NextElement._shown and self.NextElement.Enabled and partContainsPoint(self.NextElement.Part, point, radius) then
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
	for _, category in ipairs(self:_AllCategories()) do
		category.Element.Callback = nil
		for _, button in ipairs(category.Buttons) do
			button.Callback = nil
		end
	end
	self.BackElement.Callback = nil
	self.CloseElement.Callback = nil
	self.PreviousElement.Callback = nil
	self.NextElement.Callback = nil

	-- Dispose anything the user registered before the board itself goes away.
	for _, object in ipairs(self._cleanup) do
		disposeCleanup(object)
	end
	table.clear(self._cleanup)

	self.Model:Destroy()
	table.clear(self._categories)
	self._defaultCategory = nil
	self._activeCategory = nil
	table.clear(self._offsets)
	table.clear(self._elementByPart)
end

-- Category -------------------------------------------------------------------

function Menu.Category:AddButton(text, callback)
	assert(not self.Menu.Destroyed, "Menu.Category:AddButton on a destroyed menu")
	text = tostring(text)

	local button = self.Menu:_AddElement("Btn - " .. text, text, callback, CFrame.new())
	button.Category = self
	table.insert(self.Buttons, button)
	self.Menu:_Reflow()

	return button
end

function Menu.Category:AddToggle(text, default, callback)
	assert(not self.Menu.Destroyed, "Menu.Category:AddToggle on a destroyed menu")
	if type(default) == "function" and callback == nil then
		callback = default
		default = false
	end
	text = tostring(text)

	local toggle = self.Menu:_AddElement("Toggle - " .. text, text, callback, CFrame.new(), Menu.Toggle)
	toggle.Category = self
	toggle.Value = default == true
	toggle:_ApplyColor()
	table.insert(self.Buttons, toggle)
	self.Menu:_Reflow()

	return toggle
end

function Menu.Category:CloseButton()
	return self.Menu:CloseButton()
end

function Menu.Category:RemoveButton(button)
	for index, candidate in ipairs(self.Buttons) do
		if candidate == button then
			table.remove(self.Buttons, index)
			self.Menu._offsets[button.Part] = nil
			self.Menu._elementByPart[button.Part] = nil
			button.Callback = nil
			button.Part:Destroy()
			self.Menu:_Reflow()
			return true
		end
	end
	return false
end

function Menu.Category:ClearButtons()
	for _, button in ipairs(self.Buttons) do
		self.Menu._offsets[button.Part] = nil
		self.Menu._elementByPart[button.Part] = nil
		button.Callback = nil
		button.Part:Destroy()
	end
	table.clear(self.Buttons)
	self.Menu:_Reflow()
end

function Menu.Category:GetName()
	return self.Name
end

function Menu.Category:GetButtons()
	return self.Buttons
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
	local interactive = self._shown and self.Enabled
	self.Part.Transparency = self._shown and 0 or 1
	self.Part.CanQuery = interactive
	self.Part.CanTouch = interactive
	if self.SurfaceGui then
		self.SurfaceGui.Enabled = self._shown
	end
end

-- Page arrows stay on screen in every state; unavailable directions turn
-- grey and stop accepting presses instead of disappearing.
function Menu.Button:_SetAvailable(available)
	self.Enabled = available and true or false
	if not self.IsPageArrow then
		return
	end

	local menu = self.Menu
	local activeColor = menu.AccentColor:Lerp(menu.PlateColor, 0.78)
	local inactiveColor = menu.ButtonColor:Lerp(menu.PlateColor, 0.7)
	self.BaseColor = self.Enabled and activeColor or inactiveColor
	self.Part.Color = self.BaseColor
	if self.Label then
		self.Label.TextColor3 = self.Enabled and menu.AccentColor or menu.MutedColor
	end
	if self.ArrowStem then
		self.ArrowStem.BackgroundColor3 = self.Label.TextColor3
	end
end

function Menu.Button:_BaseColor()
	return self.BaseColor or self.Menu.ButtonColor
end

function Menu.Button:_Flash()
	local base = self:_BaseColor()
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

-- Toggle ---------------------------------------------------------------------

function Menu.Toggle:SetText(text)
	text = tostring(text)
	self.Text = text
	self.Part.Name = "Toggle - " .. text
	if self.Label then
		self.Label.Text = text
	end
end

function Menu.Toggle:_BaseColor()
	return self.Value and self.Menu.ActivatedColor or self.Menu.ButtonColor
end

function Menu.Toggle:_ApplyColor()
	if self.Part then
		self.Part.Color = self:_BaseColor()
	end
	if self.Label then
		self.Label.TextColor3 = self.Value and self.Menu.ActivatedTextColor or self.Menu.TextColor
	end
	if self.AccentBar then
		self.AccentBar.BackgroundColor3 = self.Value and self.Menu.ActivatedTextColor or self.Menu.AccentColor
		self.AccentBar.BackgroundTransparency = self.Value and 0.1 or 0.15
	end
end

function Menu.Toggle:GetValue()
	return self.Value
end

function Menu.Toggle:_FireCallback()
	if not self.Callback then
		return
	end
	local ok, err = pcall(self.Callback, self.Value, self)
	if not ok then
		warn("[Menu] " .. self.Part.Name .. " toggle callback failed: " .. tostring(err))
	end
end

function Menu.Toggle:SetValue(value, silent)
	value = value ~= false
	local changed = self.Value ~= value
	self.Value = value
	self:_ApplyColor()
	if changed and not silent then
		self:_FireCallback()
	end
	return changed
end

function Menu.Toggle:Toggle(silent)
	return self:SetValue(not self.Value, silent)
end

function Menu.Toggle:Press()
	if self.Menu.Destroyed or not self._shown or not self.Enabled then
		return false
	end

	self.Value = not self.Value
	self:_ApplyColor()
	self:_Flash()
	self:_FireCallback()

	return true
end

return Menu
