local Menu = loadstring(game:HttpGet("https://raw.githubusercontent.com/Astralis-Development/VR-Gtag-Menu/refs/heads/main/src/shared/Menu.lua"))()
local Questie = Menu.new({
	Hand = "Left",
	Title = "Questie",
	Parent = workspace,
	Scale = 0.3,
	HapticsIntensity = 0,
})

local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local CPlayer = Questie:AddCategory("Player")
CPlayer:AddButton("Reset", function()
	local char = LocalPlayer.Character
	if char then
		local hum = char:FindFirstChild("Humanoid")
		if hum then
			hum.Health = 0
		end
	end
end)

Questie:CloseButton()

-- Screen support for testing
if not Questie:IsVRActive() then
	local position = (workspace.CurrentCamera.CFrame * CFrame.new(0, -0.25, -2.5)).Position
	local head = workspace.CurrentCamera.CFrame.Position
	local placed
	if (head - position).Magnitude < 0.1 then
		placed = CFrame.new(position)
	else
		placed = CFrame.lookAt(position, head, Vector3.yAxis)
	end
	Questie:PivotTo(placed)
end

UserInputService.InputBegan:Connect(function(input)
	if Questie:IsVRActive() or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end

	local mouse = LocalPlayer:GetMouse()
	local ray = workspace.CurrentCamera:ScreenPointToRay(mouse.X, mouse.Y)
	local element = Questie:Raycast(ray.Origin, ray.Direction, 30)
	if element then
		element:Press()
	end
end)