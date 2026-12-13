local Lib = loadstring(game:HttpGet("https://raw.githubusercontent.com/Astralis-Development/VR-Gtag-Menu/refs/heads/main/src/shared/Menu.lua"))()
local Questie = Lib.new({
    Hand = "Left",
    Title = "Questie",
    Parent = workspace,
    Scale = 0.3,
    HapticsIntensity = 0,
    AccentColor = function()
        return Color3.fromHSV(tick() * 35, 1, 1)
    end
})

local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer

local CSettings = Questie:AddCategory("Settings")
CSettings:CloseButton()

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

local CVisual = Questie:AddCategory("Visual")
CVisual:AddButton("Summon Part", function()
    task.spawn(function()
        local char = LocalPlayer.Character
        if char then
            local Part = Instance.new("Part")
            Part.Parent = workspace
            Part.Name = "X"
            Part.CFrame = workspace.CurrentCamera.CFrame * CFrame.new(3, 0, 0)
            task.wait(5)
            Part:Destroy()
        end

    end)
end)