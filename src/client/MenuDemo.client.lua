--!nonstrict
--[[
	MenuDemo — wires the ported Menu up for VR and for Studio playtests.

	VR:     the board floats just above the left hand and follows it. The right
	        fingertip (a visible neon sphere) presses buttons it touches, with
	        haptics. Roblox's controller models are hidden.
	Studio: the board sits in front of the camera and left click presses buttons.
]]

local HapticService = game:GetService("HapticService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VRService = game:GetService("VRService")

local Menu = loadstring(game:HttpGet("https://raw.githubusercontent.com/Astralis-Development/VR-Gtag-Menu/refs/heads/main/src/shared/Menu.lua"))()

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- The fingertip marker and the menu replace Roblox's default hand models.
VRService.ControllerModels = Enum.VRControllerModelMode.Disabled
 
local BOARD_HAND = Enum.UserCFrame.LeftHand
local FINGER_HAND = Enum.UserCFrame.RightHand
local HAND_HEIGHT = 0.2
local FINGERTIP_RADIUS = 0.05
local FINGERTIP_FORWARD = 0.06

-- Menu -----------------------------------------------------------------------

local menu = Menu.new({
	Hand = "Left",
	Title = "Questie",
	Parent = workspace,
})

for i, name in ipairs({ "Test", "Test", "Test", "Test", "Test", "Test", "Page 2!!!" }) do
	menu:AddButton(name, function()
		print(string.format("%s[%d]", name, i))
	end)
end

-- Placement ------------------------------------------------------------------

local function getHandCFrame(kind)
	if not VRService.VREnabled or not VRService:GetUserCFrameEnabled(kind) then
		return nil
	end
	local offset = VRService:GetUserCFrame(kind)
	if offset == CFrame.identity then
		return nil
	end
	offset = offset.Rotation + offset.Position * camera.HeadScale
	return camera.CFrame * offset
end

local function faceCamera(position)
	local head = camera.CFrame.Position
	if (head - position).Magnitude < 0.1 then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, head, Vector3.yAxis)
end

local function placeMenu()
	local hand = getHandCFrame(BOARD_HAND)
	if hand then
		menu:PivotTo(faceCamera(hand.Position + Vector3.yAxis * HAND_HEIGHT))
	else
		menu:PivotTo(faceCamera((camera.CFrame * CFrame.new(0, -0.25, -2.5)).Position))
	end
end

-- Fingertip ------------------------------------------------------------------

local fingertip = Instance.new("Part")
fingertip.Name = "VR_Fingertip"
fingertip.Shape = Enum.PartType.Ball
fingertip.Size = Vector3.one * (FINGERTIP_RADIUS * 2)
fingertip.Anchored = true
fingertip.CanCollide = false
fingertip.CanQuery = false
fingertip.CanTouch = false
fingertip.CastShadow = false
fingertip.Color = Color3.fromRGB(255, 255, 255)
fingertip.Material = Enum.Material.Neon
fingertip.Transparency = 1 -- shown once a hand is tracked
fingertip.Parent = workspace

local function pulse(strength)
	pcall(function()
		HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, strength)
	end)
	task.delay(0.08, function()
		pcall(function()
			HapticService:SetMotor(Enum.UserInputType.Gamepad1, Enum.VibrationMotor.Small, 0)
		end)
	end)
end

local hovering = nil

RunService.RenderStepped:Connect(function()
	placeMenu()

	local hand = getHandCFrame(FINGER_HAND)
	local wantedTransparency = hand and 0 or 1
	if fingertip.Transparency ~= wantedTransparency then
		fingertip.Transparency = wantedTransparency
	end
	if not hand then
		hovering = nil
		return
	end

	local tip = (hand * CFrame.new(0, 0, -FINGERTIP_FORWARD)).Position
	fingertip.CFrame = CFrame.new(tip)

	local element = menu:GetElementAtPoint(tip, FINGERTIP_RADIUS)
	if element and element ~= hovering and element:Press() then
		pulse(0.6)
	end
	hovering = element
end)

-- Studio fallback ------------------------------------------------------------

UserInputService.InputBegan:Connect(function(input)
	if VRService.VREnabled or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end

	local mouse = player:GetMouse()
	local ray = camera:ScreenPointToRay(mouse.X, mouse.Y) -- Ignore gui inset, we want raw mouse position
	local element = menu:Raycast(ray.Origin, ray.Direction, 30)
	if element then
		element:Press()
	end
end)
