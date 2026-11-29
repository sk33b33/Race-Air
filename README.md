# Race Air

An original arcade air-racing game built in **Godot 4.5**. You race rocket cars around a floating neon circuit against AI rivals. Each match has **3 or 4 racers**: you plus 2 or 3 AI drivers.

**Car moves:** drive, boost, jump, double jump and air roll. There is also a drift.

![Race Air](docs/screenshot.png)
![Car close-up](docs/screenshot_car.png)

## Graphics
- **Renderer:** Forward+ with ACES tonemapping, bloom, screen-space reflections on the glossy road, SSAO, volumetric fog and soft moonlight shadows.
- **Cars:** each grid slot gets a different car, so no model appears twice in a race. You drive the Golf GTI. The AIs drive the Focus RS, the Roadster and (in 4-car races) the BMW M3 E30. Each car is recoloured per racer, and its own wheels spin, steer and move with the suspension. The roster is in `scripts/car_roster.gd`.
- **Car effects:** boost exhaust particles and light, light trails at speed, shock rings on jump and double jump, and sparks on hard landings.
- **Track:** a road deck with panel detail, lane dashes and edge lights that pulse forward. Hex-pattern energy-glass barriers with neon tube rails, support pylons, holographic rings, and a lit underside you see when jumping the gap.
- **World:** a procedural night sky with stars, nebula and a ringed planet. Below the track is a city skyline with randomly lit windows, blinking roof beacons and holo billboards, over a pulsing grid floor.
- **Feel:** camera shake on jumps and landings, FOV kick and speed lines when going fast, and a boost glow at the screen edges.
- **Menu toggles:**
  - **GRAPHICS: HIGH/LOW**: Low turns off SSR, SSAO, volumetric fog and shadows, and cuts particle counts.
  - **CAMERA FX: ON/OFF**: turns off shake, speed lines and FOV kick, if they make you motion-sick.

## Credits and licence
The car models are third-party assets:
- *2013 Volkswagen Golf Design Vision GTI* and *2009 Ford Focus RS* by Ddiaz Design, both CC BY-NC-SA 4.0.
- *2008 Tesla Roadster* by the 86 guy, CC BY 4.0.
- *BMW M3 Coupe (E30) 1986* by Lexyc16, CC BY-NC 4.0.

Because of the NonCommercial licences, builds that include them are **non-commercial only**. See [CREDITS.md](CREDITS.md).

## Run it
1. Install [Godot 4.5](https://godotengine.org/download) (the standard build; you don't need .NET).
2. Open Godot, click **Import**, and select `project.godot` in this folder.
3. Press **F5** (Run Project).

The first time you open the project, Godot imports it. That creates the `.godot/` folder, which git ignores.

## Title screen and garage
- **Touch to enter:** the title screen waits for any tap, click, key or pad button.
- **Showroom carousel:** all four cars sit on a floating neon turntable. **Swipe or drag** left/right to spin it. It keeps its momentum, friction slows it, and once it's slow enough the nearest car glides into the centre and locks. ◀ ▶, the arrow keys or the d-pad step one car at a time.
- **Tabs** (translucent neon tiles):
  - **SHOWROOM** shows the car's name and performance tiles: top speed, acceleration, handling, boost and air control. The cars differ slightly but are balanced.
  - **CAR SETUP** has paint swatches that repaint the car live, saved per car.
  - **RACE** sets 3 or 4 racers and 1–9 laps.
- **RACE ▶** (or Enter / pad A) starts. You race the car in the centre, and the AIs take the other cars.
- **☰ side menu** (or Esc / Start) slides out with:
  - **Profile:** editable pilot name, plus races, wins, podiums and best time.
  - **Settings:** graphics High/Low and camera effects.
  - **Controls**, **Credits** and **Quit**.
- **Saving:** the profile, car choice, paints and race settings are saved locally in `user://profile.cfg`.

## How a match works
- Pick your car and race settings in the garage.
- After a 3‑2‑1 countdown, race around the circuit. Your place, lap, time, speed and boost show on the HUD.
- The circuit (about 1.1 km) has a **36 m vertical loop** right after the start, **banked turns**, a **ramp with a gap** (hit it fast and boost; if you come up short, use your double jump) and a **360° corkscrew** where you drive upside down. While your wheels are on the road, gravity pulls you toward the road surface, so you stay on through the loop and corkscrew. In the air, normal gravity takes over again.
- **Boost pads** (orange chevrons) refill 40 boost. Boost also recharges slowly while your wheels are on the ground.
- If you fall off the track or get stuck, press **R** to respawn. A fall respawns you automatically. You respawn rolling, and before the ramp you get a run-up.
- When you finish, the autopilot drives your car while the AI finish. Then the results appear: **Race Again** or **Main Menu**.

## Controls
| Action | Keyboard | Gamepad (Xbox layout) |
|---|---|---|
| Accelerate / brake-reverse | W / S (or ↑ / ↓) | RT / LT |
| Steer | A / D (or ← / →) | Left stick |
| Jump | Space | A |
| **Double jump** | Space again while airborne | A again while airborne |
| Boost | Shift | B |
| **Air roll** left / right | Q / E | LB / RB |
| Pitch in the air | W (nose down) / S (nose up) | Left stick up/down |
| Yaw in the air | A / D | Left stick left/right |
| Drift | Ctrl | X |
| Reset to track | R | Y |
| Pause | Esc | Start |

You get one air jump per airtime. It works after a ground jump, and also after driving off the ramp.

## Project layout
```
project.godot          Godot project (120 Hz physics, physics interpolation on)
scenes/main.tscn       Entry scene (everything else is built in code)
scripts/main.gd        Race manager: menu → countdown → race → results, progress, places, respawn
scripts/car.gd         Arcade car physics: raycast suspension, drive, grip, boost, jump/double jump, air control
scripts/car_roster.gd  The cars: one model per grid slot (file, wheel names, paint materials, credit)
scripts/car_visuals.gd Loads/fits/recolours each car model, rigs its wheels, lights, boost particles, trails, jump/landing FX (visual only)
assets/models/         Car models (.glb) and their extracted textures
scripts/light_trail.gd Light-trail ribbons
scripts/world_builder.gd  Environment/post-processing, sky, skyline city, billboards, quality switch
scripts/screen_fx.gd   Speed lines / boost tint / vignette overlay
scripts/graphics.gd    Graphics quality setting
scripts/showroom.gd    Garage turntable: display cars, swipe/momentum/lock carousel, showroom camera
scripts/profile.gd     Saved profile, stats, car choice, paints, race settings
scripts/ui/            Neon UI kit (neon.gd), title screen, garage UI with tabs and side menu
scripts/track.gd       Circuit generated from a spline: road, walls, ramp gap, boost pads, start arch
scripts/ai_controller.gd       AI driver (racing line, braking for bends, boost, air levelling)
scripts/player_controller.gd   Reads player input into the car
scripts/input_setup.gd         Keyboard + gamepad bindings
scripts/chase_camera.gd        Chase camera
scripts/hud.gd                 Menu, HUD, pause and results UI
scripts/boost_pad.gd           Boost refill pads
shaders/               Road, barriers, rails, car paint, sky, towers, pylons, holograms, screen FX
```

## Tuning
All handling values are `@export` vars at the top of `scripts/car.gd` (speed, grip, turn rate, boost, jump/double-jump strength, air pitch/yaw/roll rates). The track layout is the `CONTROL_POINTS` list in `scripts/track.gd`. Add, move or raise points to reshape the circuit. `GAP_START_XZ` / `GAP_END_XZ` control where the jump gap sits.

## Automated checks
These run headless (no window):
```bash
godot --headless --path . -- --mechtest   # verifies jump, double jump, air roll and boost; exit code 0 = pass
godot --headless --path . -- --autotest   # full 4-AI, 3-lap race; prints standings and exits 0 if everyone finishes
godot --headless --path . -- --carouseltest  # garage carousel: flings lose energy, always lock onto a car, steps land right
```
Screenshot helper (needs a display): `godot --path . -- --shot=out.png --shot-time=10` (add `--low` for Low graphics)
