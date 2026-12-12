--!nonstrict
--[[
	MenuDemo — the Menu library wires up VR on its own: the board follows the
	left hand, only appears while L1 is held, and the right fingertip presses
	buttons. This script just creates the menu and adds buttons.

	Without a headset the board is parked in front of the camera so it can be
	clicked with the mouse.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Menu = loadstring(game:HttpGet("https://raw.githubusercontent.com/Astralis-Development/VR-Gtag-Menu/refs/heads/main/src/shared/Menu.lua"))()

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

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

-- Without a headset the library leaves the board where it is; park it in front
-- of the camera so the mouse fallback below can reach it.
if not menu:IsVRActive() then
	local position = (camera.CFrame * CFrame.new(0, -0.25, -2.5)).Position
	local head = camera.CFrame.Position
	local placed
	if (head - position).Magnitude < 0.1 then
		placed = CFrame.new(position)
	else
		placed = CFrame.lookAt(position, head, Vector3.yAxis)
	end
	menu:PivotTo(placed)
end

-- Studio fallback ------------------------------------------------------------

UserInputService.InputBegan:Connect(function(input)
	if menu:IsVRActive() or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end

	local mouse = player:GetMouse()
	local ray = camera:ScreenPointToRay(mouse.X, mouse.Y) -- Ignore gui inset, we want raw mouse position
	local element = menu:Raycast(ray.Origin, ray.Direction, 30)
	if element then
		element:Press()
	end
end)
