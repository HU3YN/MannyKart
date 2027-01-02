# Manny Kart

**32 drivers · 15 vehicles · 32 courses · 9 modes**

Race a four-round Grand Prix, fight your way from eighth to first in Last Dash, or leave the starting grid behind and hunt for 12 stars in Free Drive.

## Download the desktop beta

Choose your platform below. On a Mac, open **Apple menu → About This Mac** and check the chip or processor.

| Platform | Download | How to start |
| --- | --- | --- |
| Mac with Apple Silicon (M1 or newer) | [Apple Silicon ZIP](https://github.com/HU3YN/MannyKart/raw/refs/heads/main/builds/MannyKart-macOS.zip) | Unzip in Finder and open `Manny Kart.app`. |
| Mac with Intel processor | [Intel ZIP](https://github.com/HU3YN/MannyKart/raw/refs/heads/main/builds/MannyKart-macOS-Intel.zip) | Unzip in Finder and open `Manny Kart.app`. |
| Windows | [Windows ZIP](https://github.com/HU3YN/MannyKart/raw/refs/heads/main/builds/MannyKart-Windows.zip) | Extract the entire ZIP and open `MannyKart.exe`. |

The Windows beta is unsigned. Apple has not notarized the Mac apps, so macOS may block them. [Source revision](https://github.com/HU3YN/MannyKart/commit/9d48a35) · [SHA-256 checksums](builds/SHA256SUMS.txt)

**First race** — Choose **Classic → Single Race**, pick a speed and bot difficulty, then choose a driver and vehicle. Try Sunset Lagoon. Hold **W** to accelerate, steer with **A / D**, hold **Space** through a turn and release to boost.

[Controls](#controls) · [Race modes](#race-modes) · [Laptop settings](#laptop-settings) · [Build from source](#open-or-rebuild-the-project)

![Manny Manifold leads the pack on the title screen](docs/screenshots/title.jpg)

## What's new in this beta

- **Drivers** — All 32 portraits have been refreshed. The 16 original drivers have new expressions and silhouettes. Look for the plain caps on Manny and Lou, the revised royal faces and Boo floating above the seat.
- **Garage** — Drivers now wrap their gloves around the steering wheel or handlebars. Try the same racer in a roadster and on a bike to see the difference.
- **Laptop graphics** — A new 3D resolution cap and separate sun shadow switch let you reduce rendering work while keeping menus and the HUD sharp. Auto adjusts for Retina displays on the base M1.
- **Quitting** — The game now stops audio before closing from the menu or window.

![Driver selection with all 32 updated portraits and the selected racer in a kart](docs/screenshots/drivers.jpg)

Manny Manifold is selected on a fresh install. The top two rows hold the 16 All Stars. In the third row, meet Remy the seaplane pilot, Lumi the snowy owl, Bram the stag and Zuzu the red panda alongside Pip, Mochi, Rook and Sol. The original eight racers complete the grid.

Select a driver to see their full name, signature kart and stats. Changing drivers brings up their default vehicle with its saved favorite or the driver's signature setup.

## Build your ride

![Garage vehicle selection and kart preview](docs/screenshots/garage.jpg)

In the garage, compare the three original karts with the Pocket Pop microcar, Mistral roadster, Comet GP, Nightfall supercar, Stingray speedster, Switchback rally car, Sandstorm desert racer, Big Stomp monster truck and Long Haul semi. Try the Vortex sport bike, Wildcat dirt bike or Outlaw chopper to lean through corners. The colours under each vehicle name show its handling class. Drag over the preview, press Q or E, or use the right stick to rotate it. Click **Front**, **Side** or **Rear** to inspect the model, or cycle through the views with C or the left face button.

Select a vehicle to open the paint shop. Click one of the eight paint sets, press R or tap the left face button on a controller to cycle through them. Adjust body, trim and rim colours separately. Each row has 24 colours and a star that restores the signature colour. Choose a gloss, satin, metallic or pearl finish and a wheel design. Click a swatch or use left and right to change a choice. Press Enter or A to advance through the rows. Select **Choose course** to save your setup. Esc or B returns to the garage.

**Save favorite** stores one look per vehicle, including its wheels and finish. Starred vehicles load that look automatically when you select them. Signature colours follow the driver.

| Paint shop | Keyboard | Xbox controller |
| --- | --- | --- |
| Save, update or remove this favorite | F | Y |
| Load the saved look, or reset an already loaded look to stock | L | RB |

Resetting to stock keeps your favorite. Load it again with L or RB. Removing the favorite leaves your current paint in place.

## Photograph your build

Open **Studio** from the garage or the paint shop with V or a right stick click. Inspect your driver under Gallery, Sunset or Midnight lighting. The studio returns you to your previous selection with your paint intact.

| Action | Keyboard and mouse | Xbox controller |
| --- | --- | --- |
| Orbit | Drag horizontally or press Left and Right | Left stick horizontally |
| Raise or lower camera | Drag vertically | Right stick vertically |
| Zoom | Mouse wheel or Up and Down | Left stick vertically |
| Toggle automatic spin | Enter or Space | A |
| Cycle lighting | L | X |
| Save a clean PNG | P or **Save photo** | Y |
| Return | Esc or right-click | B |

Select **Open folder** after saving to see the PNG at the game's current render resolution. The album lives in the game's user data folder, under `photos`. On Windows, paste `%APPDATA%\Godot\app_userdata\Starlight Circuit\photos` into File Explorer.

## Pick a destination

![Course cards and route previews on the track selection screen](docs/screenshots/courses.jpg)

Click a dot under the cup name to jump to a cup, or move left or right at the edge of the grid. Each card shows a view from the course, its outline and the special sections along the route.

Click **Preview**, press V or click the right stick to inspect a course full screen. The route highlights glides in mint, jumps in orange, dives in blue and cannons in pink. Browse the cup with the arrows or mouse wheel. Press Esc or B to return to the grid, or Enter or A to race. Grand Prix always starts with the first round.

## Race modes

### Classic

- **Single Race** pits you against seven rivals on any course.
- **Grand Prix** awards points across a cup of four races. Where you finish a race is where you start the next one. The Starway Cup runs past the koi and underwater gates of Koi Gardens, through the two cannons of Orbit Arcade, then past the seaplanes and seaside hotels of Aurelia Bay and beneath the lanterns of Moonpetal Lake.
- **Time Trial** lets you chase your best lap without other karts.

### Arcade

![Arcade menu with six race modes](docs/screenshots/arcade.jpg)

- **Duel** lets you choose one of the other 31 drivers as your computer-controlled rival. Pick your driver first, then choose your opponent. Item boxes are active.
- **Pure Race** puts eight karts on the grid without item boxes. Drift boosts, boost pads and rings still work.
- **Last Dash** starts you in eighth with one lap to take the lead. The game restores your usual lap count when you leave.
- **Turbo Rush** puts boosts in every box. Save a Twin Turbo charge for your next exit. The last three karts can also find Mega Jelly.
- **Elimination** puts 24 karts on Starway for three laps. Only the first 16 across the line after lap 1 go on, and only the first eight after lap 2.
- **Free Drive** lets you explore Starway's hills and side roads and find 12 stars.

Duel, Pure Race, Last Dash and Turbo Rush each keep separate records and offer the same 32 courses as Single Race.

Choose your speed class and bot difficulty, then pick your driver and kart. Navigate with the arrow keys, D-pad, stick or mouse. Press Enter, Space or A to confirm and Esc, Backspace or B to go back. During a race, press F4 to toggle the speed meter and race strip.

## Controls
| Action | Keyboard | Gamepad |
|---|---|---|
| Accelerate | W / Up | A or right trigger |
| Brake / reverse | S / Down | B or left trigger |
| Steer | A D / Left Right | Left stick or d-pad |
| Hop + drift (hold) | Space or Shift | Right bumper |
| Use item | E, F or Ctrl | Left bumper or X |
| Look back | Q | Y |
| Pause | Esc or P | Start |
| Fullscreen | F11 | |
| Frame-rate counter | F3 | |

The pre-race camera shows the course and your chosen driver and vehicle. Press accelerate or confirm after the first half-second to skip straight to the countdown.

Hold drift while turning. Sparks go green, then pink, then gold. Each stage gives a bigger boost when you release. Press accelerate just as the last countdown number disappears for a rocket start.

### Item boxes

Drive through a floating question mark with an empty slot. The ring on the road fills as the box recharges. Press the item button once the reel stops.

A red rocket warning below the reel shows the distance to a rocket closing in from behind. The beeps get faster as it approaches. If you hold a Flux Magnet, the warning turns green when you can catch the rocket. With a Bubble Shield active, the display shows protection time instead. The rim turns amber in the last two seconds.

| Item | How to use it |
|---|---|
| Pulse Pop | Spin rivals within 7 metres. A Bubble Shield blocks the wave. |
| Flux Magnet | Turn enemy rockets and goo within 14 metres into a boost. The first three hazards each add 0.55 seconds to the base 0.65 seconds. |
| Twin Turbo | Boost for 1.3 seconds and keep a Turbo Jelly for a second press. Wait for the first burst to end to get the full benefit. |
| Zap Rocket | Launch a homing rocket at the racer ahead. |
| Goo Blob | Drop a puddle behind you that spins racers out. |
| Turbo Jelly | Boost for 1.3 seconds. |
| Mega Jelly | Boost for 2.6 seconds. Available near the back of the pack. |
| Bubble Shield | Block one hit in the next 10 seconds. |

Tracks: the Manny Cup has Sunset Lagoon (tropical island), Redrock Canyon (desert), Frostpeak Pass (snowy mountains) and Midnight Causeway (night, glowing road). The Harbor, Petal, Lantern, Skyport, Wayfarer and Marquee Cups hold the twenty-four Horizons courses. Starway, the Elimination course, runs through Honeybell, Frostlight and Riviera, with a jump, a glide and a cannon flight.

Crossings on the Horizons courses: jumps and cannons launch you over a gap (steer in the air to line up the rings for extra speed and a landing boost); glides open a glider over your kart (fly through the three rings, then hold brake to dive for speed); underwater sections slow you down and make the kart slide more.

## Laptop settings

Open **Options** and use **Graphics**, **3D resolution cap** and **Sun shadows**. Press **F3** during a race to check the frame rate and current 3D resolution.

| Starting point | Graphics | 3D resolution cap | Sun shadows |
| --- | --- | --- | --- |
| Base M1 with Retina display | High | Auto | On |
| Older laptop or integrated GPU | Low | 720p | Off |
| Still dropping frames | Low | 540p | Off |

![Options showing Low graphics, a 720p cap and sun shadows off](docs/screenshots/options.jpg)

Auto lets the game adjust 3D resolution as you race. On a base M1 at typical Retina resolutions, High targets at most about 1.6 million pixels and Low about 1 million. Ultra allows full resolution. Manual caps of 540p, 720p, 900p and 1080p set a maximum height. The game can still render below that cap when the frame rate drops.

On supported Intel integrated graphics, the game automatically shortens scenery draw distance, reduces shadow detail and disables lens and boost blur. On Windows, Intel Iris Plus and UHD graphics use Direct3D through ANGLE.

## Saves and feedback

Returning players keep their driver, garage favorites, photos and records in the original Starlight Circuit save folder.

- Windows — `%APPDATA%\Godot\app_userdata\Starlight Circuit`
- macOS — `~/Library/Application Support/Godot/app_userdata/Starlight Circuit`

If the game closes unexpectedly, include your build revision, OS, GPU, graphics setting and the last screen or course you saw. On Windows, copy the latest log from `%APPDATA%\Godot\app_userdata\Starlight Circuit\logs` before restarting. Review it for personal information before sharing.

## Open or rebuild the project
1. Install Godot 4.7 (standard, not .NET) from godotengine.org.
2. Open Godot, Import, pick `project.godot` in this folder.
3. Press F5 to play. To make an .exe: Project > Export > Windows Desktop > Export Project (install export templates when Godot asks).

Command line (for testing): `MannyKart.exe -- --track=3 --char=2 --laps=1`

## Credits and licenses
Manny Kart uses Godot 4.7.2. Fonts include Changa One Italic, Rubik, Saira, Lilita One and Fredoka (SIL Open Font License 1.1). See [LICENSES.md](LICENSES.md).
