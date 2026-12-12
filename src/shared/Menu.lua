--!nonstrict
--[[
	Menu — a world-space, part-based menu board built entirely from code.

	Port of the hand-built `Workspace.Menu` model:

		MenuBase      2 x 3.1 x 0.1 plate
		NamePart      1.4 x 0.3 x 0.1 title bar, sitting on top of the plate
		Rounding x2   0.1 x 0.3 x 0.3 wedges that round the shoulders
		Buttons       1.8 x 0.4 x 0.1, six per page, 0.1 in front of the plate
		Next/Previous 1.8 x 0.4 x 0.1 page arrows, 1 stud left of the board

	Everything is created at runtime, so a menu can be spawned, skinned, paged
	and destroyed. See `MenuDemo.client.lua` for hand attachment and the
	touch/mouse input wiring.

		Menu.new(hand, plateColor, buttonColor, textColor)   -- old call style
		Menu.new{ Hand = "Right", Title = "Settings", ... }  -- config style

	The config table accepts Hand, Title, MaxButtons, ButtonSpacing,
	ButtonOffset, PlateColor / ButtonColor / TextColor (or
	Colors = { Plate, Button, Text }), Parent, CFrame, and the old
	positional colors.

		menu:AddButton("Respawn", function(button) end)
		menu:NextPage() / menu:PrevPage() / menu:SetPage(n)
		menu:PivotTo(cframe)                 -- move the whole board
		menu:GetElementAtPoint(point, radius)
		menu:ActivateAtPoint(point, radius)
		menu:Raycast(origin, direction, distance)
		menu:Destroy()
]]

local TweenService = game:GetService("TweenService")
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
	MaxButtons = 6,
	ButtonSpacing = 0.5,
	ButtonOffset = 0.1,
}

-- Helpers --------------------------------------------------------------------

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
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 50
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
	self.ButtonSpacing = config.ButtonSpacing or DEFAULTS.ButtonSpacing
	self.ButtonOffset = config.ButtonOffset or DEFAULTS.ButtonOffset
	self.PlateColor = resolveColor(config, "Plate", DEFAULT_COLORS.Plate)
	self.ButtonColor = resolveColor(config, "Button", DEFAULT_COLORS.Button)
	self.TextColor = resolveColor(config, "Text", DEFAULT_COLORS.Text)

	self.Pivot = CFrame.identity
	self.Page = 1
	self.PageCount = 1
	self.Destroyed = false

	self._buttons = {}
	self._offsets = {}
	self._elementByPart = {}

	self.Model = Instance.new("Model")
	self.Model.Name = "VR_Menu_" .. self.Hand
	self.Model:SetAttribute("Hand", self.Hand)

	self.Plate = newPart("MenuBase", PLATE_SIZE, self.PlateColor, self.Model)
	self:_Place(self.Plate, CFrame.new())

	self.NamePart = newPart("NamePart", NAME_SIZE, self.PlateColor, self.Model)
	self:_Place(self.NamePart, CFrame.new(0, NAME_Y, 0))
	self.NameLabel = attachText(self.NamePart, self.Title, self.TextColor)

	local roundingRight = newPart("RoundingRight", CORNER_SIZE, self.PlateColor, self.Model)
	roundingRight.Shape = Enum.PartType.Wedge
	self:_Place(roundingRight, CFrame.new(CORNER_X, NAME_Y, 0) * CFrame.Angles(0, -HALF_TURN, 0))

	local roundingLeft = newPart("RoundingLeft", CORNER_SIZE, self.PlateColor, self.Model)
	roundingLeft.Shape = Enum.PartType.Wedge
	self:_Place(roundingLeft, CFrame.new(-CORNER_X, NAME_Y, 0) * CFrame.Angles(0, HALF_TURN, 0))

	self.PreviousElement = self:_AddElement(
		"PreviousPage",
		"Previous Page",
		function()
			self:PrevPage()
		end,
		CFrame.new(PAGE_BUTTON_X, PAGE_PREVIOUS_Y, BUTTON_DEPTH)
	)
	self.PreviousElement.IsPageArrow = true

	self.NextElement = self:_AddElement(
		"NextPage",
		"Next Page",
		function()
			self:NextPage()
		end,
		CFrame.new(PAGE_BUTTON_X, PAGE_NEXT_Y, BUTTON_DEPTH)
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

	return self
end

function Menu:_Place(part, offset)
	self._offsets[part] = offset
	part.CFrame = self.Pivot * offset
end

function Menu:_SlotY(slot)
	return PLATE_HALF_HEIGHT - self.ButtonOffset - BUTTON_SIZE.Y * 0.5 - (slot - 1) * self.ButtonSpacing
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

	element.Part = newPart(name, BUTTON_SIZE, self.ButtonColor, self.Model)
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
		self:_Place(button.Part, CFrame.new(0, self:_SlotY(button.Slot), BUTTON_DEPTH))
		button:_SetShown(button.Page == self.Page and button.Enabled)
	end

	local multiplePages = self.PageCount > 1
	self.PreviousElement:_SetShown(multiplePages and self.Page > 1 and self.PreviousElement.Enabled)
	self.NextElement:_SetShown(multiplePages and self.Page < self.PageCount and self.NextElement.Enabled)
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
	if self.Destroyed then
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
	if self.Destroyed or direction.Magnitude < 1e-4 then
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
