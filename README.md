# VR Gtag Menu

A code-built, world-space VR menu board for Roblox — the `Workspace.Menu`
model ported to a Rojo project.

The board is a `Model` assembled at runtime: a plate, a title bar with rounded
shoulders, up to six buttons per page, and previous/next page arrows. Nothing
is hand-placed, so a menu can be spawned, re-skinned, paged and destroyed from
a script.

```
src/shared/Menu.lua            -> ReplicatedStorage.Shared.Menu (ModuleScript)
src/client/MenuDemo.client.lua -> StarterPlayerScripts.Client.MenuDemo (LocalScript)
```

## Run it

```sh
rokit install     # installs Rojo 7.7.1
rojo serve        # then connect from Studio with the Rojo plugin
```

The original `Workspace.Menu` reference model is left untouched; the project
only manages `ReplicatedStorage.Shared` and `StarterPlayerScripts.Client`.

## Usage

```lua
local Menu = require(game.ReplicatedStorage.Shared.Menu)

local menu = Menu.new({
    Hand = "Right",          -- the hand the board follows in VR
    Title = "GTag Menu",
    Parent = workspace,
})

local combat = menu:AddCategory("Combat")
combat:AddButton("Respawn", function(button)
    print("respawn", button.Text)
end)
combat:AddToggle("Auto Parry", false, function(enabled)
    print("auto parry", enabled)
end)

menu:PivotTo(CFrame.new(0, 5, -10))   -- plate center; board front faces -Z
```

### Constructing

```lua
-- Config table
Menu.new{
    Hand = "Left" | "Right",       -- default "Right"
    Title = "Menu",                -- default "Menu"
    MaxButtons = 6,                -- buttons per page, default 6
    Scale = 0.5,                   -- whole board scale, default 0.5 (half size)
    ButtonSpacing = 0.5,           -- base gap between button centers; × Scale
    ButtonOffset = 0.1,            -- base gap from the plate's top edge; × Scale

    PlateColor = Color3.fromRGB(91, 93, 105),
    ButtonColor = Color3.fromRGB(99, 95, 98),
    TextColor = Color3.fromRGB(255, 255, 255),
    ActivatedColor = Color3.fromRGB(76, 175, 80), -- toggles while on
    -- or Colors = { Plate = ..., Button = ..., Text = ..., Activated = ... }

    Parent = workspace,            -- default workspace; false keeps it detached
    CFrame = CFrame.identity,      -- initial placement

    -- VR (see below)
    VR = true,                     -- auto-enable when a headset is present
    VRHeight = 0.2,                -- studs above the hand
    Haptics = true,                -- pulse on press
    HapticsIntensity = 0.6,        -- pulse strength, 0..1
    Fingertip = true,              -- draw the neon fingertip ball
    FingertipRadius = 0.05,
    FingertipForward = 0.06,       -- distance from the opposite hand
    HideControllers = true,        -- VRService.ControllerModels = Disabled

    -- VR input sampling (see VR input below)
    TriggerPressThreshold = 0.15,  -- analog trigger counts as down
    GripPressThreshold = 0.30,     -- analog grip counts as down
    ThumbstickDeadzone = 0.15,     -- stick values below this read as 0
}

-- Old positional style still works
Menu.new("right", plateColor, buttonColor, textColor)
```

### Methods

| Call | Result |
| --- | --- |
| `menu:AddButton(text, callback?)` | Adds a button to the default `"Main"` category, returns it |
| `menu:AddToggle(text, default?, callback?)` | Adds a toggle to the default `"Main"` category |
| `menu:AddCategory(name)` | Creates a category page and returns it; categories populate the main page |
| `menu:OpenCategory(categoryOrName)` / `menu:Back()` | Enters a category or returns to the category list |
| `menu:GetCategory()` / `menu:GetCategories()` | Active category (nil on the main page) / listed categories |
| `category:AddButton(text, callback?)` | Adds a button to that category |
| `category:AddToggle(text, default?, callback?)` | Adds a toggle to that category |
| `category:CloseButton(text?)` | Adds a close button inside that category |
| `category:RemoveButton(button)` / `category:ClearButtons()` | Removes that category's buttons |
| `button:Press()` | Flashes, then runs `callback(button)` under `pcall` |
| `button:SetText(text)` | Updates the label and part name |
| `button:SetEnabled(bool)` | Shows or hides it from its page |
| `toggle:GetValue()` / `toggle:SetValue(bool, silent?)` / `toggle:Toggle(silent?)` | Reads or changes the state; the callback runs unless `silent` |
| `menu:RemoveButton(button)` / `menu:ClearButtons()` | Removes buttons from every category and reflows |
| `menu:CloseButton(text?)` | Adds a button (default `"Close"`) that calls `menu:Destroy()` |
| `menu:AddCleanup(...)` | Registers objects to dispose in `menu:Destroy()` — connections are disconnected, instances destroyed, functions called, threads cancelled |
| `menu:NextPage()` / `menu:PrevPage()` / `menu:SetPage(n)` | Paging, returns whether the page changed |
| `menu:GetPage()` / `menu:GetPageCount()` | Current page state |
| `menu:SetTitle(text)` | Updates the title bar |
| `menu:PivotTo(cframe)` / `menu:GetPivot()` | Moves the whole board |
| `menu:GetElementAtPoint(point, radius?)` | Interactive element (button, category, Back or arrow) containing a world point |
| `menu:ActivateAtPoint(point, radius?)` | Same, and presses it |
| `menu:Raycast(origin, direction, distance?)` | First interactive element along a ray |
| `menu:EnableVR()` / `menu:DisableVR()` | Turns the hand tracking on or off (auto on with a headset) |
| `menu:IsVRActive()` | Whether the board is currently hand-tracked |
| `menu:IsButtonDown(name)` | Face button state for `"A"`, `"B"`, `"X"` or `"Y"` |
| `menu:GetGrip(side)` / `menu:IsGripDown(side)` | Analog grip `0..1` and threshold check (`L1` / `R1`) |
| `menu:GetTrigger(side)` / `menu:IsTriggerDown(side)` | Analog trigger `0..1` and threshold check (`L2` / `R2`) |
| `menu:GetJoystick(side)` | `{ X, Y, Down, Magnitude }`; `Down` is the stick click (`L3` / `R3`) |
| `menu:GetJoystickX(side)` / `menu:GetJoystickY(side)` | Thumbstick axes with the deadzone applied |
| `menu:IsJoystickDown(side)` / `menu:IsStickClickDown(side)` | Thumbstick click state |
| `menu:GetVRInput()` | One snapshot of every button, grip, trigger and stick |
| `menu:SetVisible(bool)` / `menu:IsVisible()` | Shows or hides the whole board |
| `menu:Destroy()` | Disconnects VR, clears callbacks, runs cleanup, and removes the model and fingertip |

`menu.Model` is the generated `Model`; `menu.Plate`, `menu.NamePart` and
`menu.NameLabel` are exposed for customisation.

### Categories and toggles

`menu:AddCategory(name)` creates a category and puts it on the main page. Once
there is at least one category, the main page lists the categories as buttons;
opening one shows its buttons plus a **Back** button in the left column. Calling
`menu:AddButton` / `menu:AddToggle` without a category uses the default `"Main"`
category, and a menu with no explicit categories shows that category's buttons
directly — menus written before categories existed keep working.

```lua
local combat = menu:AddCategory("Combat")
combat:AddButton("Respawn", function() ... end)

local autoParry = combat:AddToggle("Auto Parry", false, function(enabled)
    print("auto parry", enabled)
end)

combat:CloseButton()          -- close from inside the category
autoParry:SetValue(true, true) -- update without firing the callback
```

Toggles use `ButtonColor` while off and `ActivatedColor` while on. `AddToggle`
takes `(text, default?, callback?)`; the callback receives `(enabled, toggle)`.
`toggle:SetValue(value, silent?)` updates the state silently when `silent` is
true, and `toggle:Toggle(silent?)` flips it.

### Closing and cleanup

`menu:CloseButton()` appends a normal button (page-aware, like `AddButton`) to
the default `"Main"` category that calls `menu:Destroy()` when pressed.
`menu:AddCleanup(...)` accepts any mix of `RBXScriptConnection`s, `Instance`s,
functions and threads, and `Destroy` disconnects, destroys, calls or cancels
each of them after clearing every button callback.

```lua
local connection = someEvent:Connect(handler)
local gui = Instance.new("ScreenGui")

menu:AddCleanup(connection, gui, function()
    print("menu closed")
end)
menu:CloseButton()
```

## VR

VR handling lives in the library, not in the demo. On a client with a headset
`Menu.new` calls `Menu:EnableVR()`, which:

- moves the board to `Hand`'s position (0.2 studs up in controller space) and
  mounts it on the controller's inward side — the right side of the left hand,
  the left side of the right hand — so it turns with the controller instead of
  facing the camera;
- keeps the board **hidden until that hand's grip is held** — `L1` when
  `Hand = "Left"`, `R1` when `Hand = "Right"` — and hides it again on release;
- moves a white neon fingertip ball on the opposite hand; touching a button
  presses it once, with a haptic pulse scaled by `HapticsIntensity` (0–1);
- sets `VRService.ControllerModels` to `Disabled` so Roblox's hand models are
  replaced by the menu;
- runs on `RenderStepped` and disconnects with `menu:Destroy()`.

Outside VR (`VRService.VREnabled` is false, or the server), `EnableVR` does
nothing and the board stays visible where you put it. Pass `VR = false` to opt
out entirely. `SetVisible` hides the board's parts, labels and hitboxes while
keeping each button's page state.

## VR input

The menu can also be used as a VR input source. Each getter samples the
`Gamepad1` mirror, so it works with or without a headset:

| Input | Mapping |
| --- | --- |
| `A`, `B` | right controller face buttons |
| `X`, `Y` | left controller face buttons |
| Grip | `L1` (left) / `R1` (right), analog `0..1` |
| Trigger | `L2` (left) / `R2` (right), analog `0..1` |
| Thumbstick | `Thumbstick1` (left) / `Thumbstick2` (right) |
| Stick click | `L3` (left) / `R3` (right) |

`side` is `"Left"` or `"Right"` and defaults to the menu's `Hand`. Getters
return `false` / `0` when no controller state is available.

```lua
if menu:IsButtonDown("A") then
    print("A pressed")
end

local grip = menu:GetGrip("Left")          -- 0..1
if menu:IsGripDown("Left") then            -- >= GripPressThreshold
    print("left grip", grip)
end

local trigger = menu:GetTrigger("Right")   -- 0..1
if menu:IsTriggerDown("Right") then        -- >= TriggerPressThreshold
    print("right trigger", trigger)
end

local stick = menu:GetJoystick("Left")     -- { X, Y, Down, Magnitude }
print(stick.X, stick.Y, menu:IsStickClickDown("Left"))

local input = menu:GetVRInput()
print(input.A, input.Left.Grip, input.Right.Joystick.X)
```

`GetVRInput()` reads the gamepad once and returns:

```lua
{
    A = false, B = false, X = false, Y = false,
    Left = {
        Trigger = 0, TriggerDown = false,
        Grip = 0, GripDown = false,
        Primary = false, Secondary = false, -- X/Y on the left hand
        Joystick = { X = 0, Y = 0, Down = false, Magnitude = 0 },
    },
    Right = {
        Trigger = 0, TriggerDown = false,
        Grip = 0, GripDown = false,
        Primary = false, Secondary = false, -- A/B on the right hand
        Joystick = { X = 0, Y = 0, Down = false, Magnitude = 0 },
    },
}
```

Analog values use the input's `Position.Z`; a pressed input reporting zero
depth counts as `1`. Trigger, grip and deadzone thresholds are configurable
through `Menu.new`.

## Layout (`Scale = 0.5`)

All offsets are relative to the plate center. The board's front face is **-Z**.
The values below are the default half-size board; `Scale = 1` restores the
original `Workspace.Menu` dimensions (2 × 3.1 plate, 1.8 × 0.4 buttons).

| Piece | Size | Offset | Color |
| --- | --- | --- | --- |
| `MenuBase` | 1 × 1.55 × 0.05 | `0, 0, 0` | `91, 93, 105` |
| `NamePart` | 0.7 × 0.15 × 0.05 | `0, 0.85, 0` | `91, 93, 105` |
| `RoundingRight` / `RoundingLeft` | 0.05 × 0.15 × 0.15 wedge | `±0.425, 0.85, 0`, rotated ±90° about Y | `91, 93, 105` |
| Buttons | 0.9 × 0.2 × 0.05 | first `0, 0.625, -0.05`, step `-0.25` on Y | `99, 95, 98` |
| `PreviousPage` | 0.9 × 0.2 × 0.05 | `-1, -0.375, -0.05` | `99, 95, 98` |
| `NextPage` | 0.9 × 0.2 × 0.05 | `-1, -0.625, -0.05` | `99, 95, 98` |
| `Back` (inside a category) | 0.9 × 0.2 × 0.05 | `-1, 0.125, -0.05` | `99, 95, 98` |

Each part gets a `SurfaceGui` on `Front` with a `DenkOne` `TextLabel`
(`TextScaled`). The canvas uses `FixedSize` sizing with a 1024-pixel long edge
(aspect matched to the part), so the title and button labels stay sharp at any
`Scale` instead of shrinking with the board. Six buttons at the default
`ButtonOffset` and `ButtonSpacing` exactly fill the plate at any `Scale`;
larger values can overflow. `ButtonSpacing` and `ButtonOffset` are base values
like every other dimension, so they are multiplied by `Scale` too.

## Demo script

`MenuDemo` builds the sample menu: `Hand = "Left"`, title `"Questie"`, and a
`Player` category containing a `Reset` button. VR comes from the library.

The demo loads the library with `loadstring(game:HttpGet(...))` from this
repo's `main` branch, so `Menu.lua` must be pushed for changes to take effect
in that runtime. The Rojo mapping below is for Studio work.

## Differences from the original stub

- `Part.BackgroundColor3` does not exist — the port uses `Part.Color`.
- The button colour was aliased to the plate colour; the port uses the built
  value `99, 95, 98` (the default `112, 108, 111` was never used).
- Menus are `Model`s parented to `workspace` instead of a `Folder` named
  `VR_Menu` in the DataModel, and the two `Rounding` parts now have unique names.
- `MAX_BUTTONS`, `BUTTON_V_OFFSET` and `BUTTON_SPACING` are constructor
  options; defaults match the `IntValue`/`NumberValue` children of `MenuBase`.
- `ButtonTemplate` is no longer needed: its size, face and text styling are
  applied to every generated button.
- Button creation, paging and press callbacks are implemented.

The base geometry was verified in Studio against the reference model: part
positions, sizes and colours match, and paging, hit-testing, raycasts, enabling
and removal all behave. `Scale` multiplies every part size and offset, so
`Scale = 1` reproduces the reference exactly and the default `0.5` halves it.
