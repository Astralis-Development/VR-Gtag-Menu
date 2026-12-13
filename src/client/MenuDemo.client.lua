local Menu = loadstring(game:HttpGet("https://raw.githubusercontent.com/Astralis-Development/VR-Gtag-Menu/refs/heads/main/src/shared/Menu.lua"))()

local Questie = Menu.new({
	Hand = "Left",
	Title = "Questie",
	Parent = workspace,
	Scale = 0.3,
	HapticsIntensity = 0,
})

Questie:CloseButton()
for i, name in ipairs({ "Test", "Test", "Test", "Test", "Test", "Test", "Page 2!!!" }) do
	Questie:AddButton(name, function()
		print(string.format("%s[%d]", name, i))
	end)
end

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

game:GetService("UserInputService").InputBegan:Connect(function(input)
	if Questie:IsVRActive() or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end

	local mouse = game:GetService("Players").LocalPlayer:GetMouse()
	local ray = workspace.CurrentCamera:ScreenPointToRay(mouse.X, mouse.Y)
	local element = Questie:Raycast(ray.Origin, ray.Direction, 30)
	if element then
		element:Press()
	end
end)