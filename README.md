# Race Air

An original arcade air-racing game built in **Godot 4.5**. You race rocket cars around a floating neon circuit against AI rivals. Each match has **3 or 4 racers**: you plus 2 or 3 AI drivers.

**Car moves:** drive, boost, jump, double jump and air roll. There is also a drift.

![Race Air](docs/screenshot.png)
![Car close-up](docs/screenshot_car.png)

## Graphics
- **Renderer:** Forward+ with ACES tonemapping, bloom, screen-space reflections on the glossy road, SSAO, volumetric fog and soft moonlight shadows.
- **Cars:** each grid slot gets a different car, so no model appears twice in a race. You drive the Golf GTI. The AIs drive the Focus RS, the Roadster and (in 4-car races) the BMW M3 E30. Each car is recoloured per racer, and its own wheels spin, steer and move with the suspension. The roster is in `scripts/car_roster.gd`.
- **Car detail:** windows are dark, reflective tinted glass that mirrors the neon city; headlights have bright lens glints; the body leans out of corners (more in a drift) and dives under braking while the wheels stay planted; the underglow is a flat glow lying on the floor around the whole car (the car's outline, brightest just outside it, in your paint or underglow colour; it brightens with boost and follows the Car lights setting); and the brake discs glow hot orange under hard braking and drifting, then cool down.
- **Car effects:** light trails at speed, shock rings on jump and double jump, and sparks on hard landings.
- **Boost:** each exhaust burns a shaped, flickering flame (white-hot core, turbulent tongues, shock diamonds) that grows with speed; lighting the boost fires a flash, an expanding shock ring and a burst of sparks, then embers and glowing ribbons stream behind the car. The underglow brightens and the paint picks up a warm sheen, the camera drops back a little (boosting never shakes the camera or vibrates the phone), and the screen edges get a radial motion blur. Flame colours follow your CAR SETUP choice. The blur is a graphics switch (**Boost motion blur**, on for High only) and is skipped on Low.
- **Track detail:** rumble-kerb blocks along both edges, lane lights that chase forward in sequence, glowing barrier posts every 10 m (cyan on the left, pink on the right), a painted start grid, and pulsing boost pads with a column of light so they show from far away.
- **Track:** a road deck with panel detail, lane dashes and edge lights that pulse forward. Hex-pattern energy-glass barriers with neon tube rails, support pylons, holographic rings, and a lit underside you see when jumping the gap.
- **World:** a procedural night sky with stars, nebula, aurora, shooting stars and a low cloud bank lit by the city. Below the track is a city skyline of towers turned off the street grid (some with setbacks, wide podium bases and slender needle towers), rooftop plant rooms, skybridges between neighbouring towers, brightly lit shopfronts and a glow at street level, and windows with blinds, TVs and LED bands, blinking roof beacons and holo billboards, over a pulsing grid floor.
- **Feel:** camera shake on jumps and landings, FOV kick and speed lines when going fast, and a boost glow at the screen edges.
- **Graphics settings** (☰ → **Graphics**, applied live, even mid-race):
  - **Quality preset:** LOW / MED / HIGH, or CUSTOM once you change anything.
  - **Performance:** render resolution (50–100 %), frame rate limit (30 / 60 / max), anti-aliasing, FPS counter. With distance blur on, anti-aliasing uses SMAA instead of MSAA (MSAA breaks the blur's depth and smears the whole picture).
  - **Effects:** bloom, boost motion blur, distance blur slider, reflections, ambient occlusion, volumetric fog, shadows (off/low/high), glass refraction, particles, car lights and beams, track lamp lights, high detail.
  - **Background:** sky motion (aurora, shooting stars, twinkle), searchlights, floating motes.
  - If a phone lags, start with LOW, then lower the resolution or cap at 30/60 FPS. Glass refraction off avoids a full-screen copy every frame.
- **Camera settings** (☰ → **Camera**): chase distance, height and field-of-view sliders, Camera FX (shake, speed lines, FOV kick) on/off, and reset.

## Sound and music
All sound effects and both music tracks are **original**. They're synthesised from scratch by `tools/gen_audio.py`, which uses numpy and ffmpeg; no samples or third-party audio are used.

- **Music:**
  - a dreamy synthwave loop for the title and garage,
  - a driving 116 bpm synthwave track for races, with drums, bass, arpeggio and lead.
  - They crossfade between menu and race.
- **Cars:**
  - an engine whose pitch follows speed and throttle,
  - boost roar, drift screech, and wind that rises with speed and in the air,
  - jump, double-jump, landing, boost-burst, boost-pad, impact and respawn sounds.
  - AI cars are positional, so you hear rivals go past.
- **Race:** countdown beeps and GO, lap and final-lap chimes, and a finish fanfare.
- **UI:** button clicks, carousel ticks and a lock "clunk", menu whoosh, and the title-enter sound.
- **Volume:** ☰ → Audio has **Music** and **Sound FX** sliders, saved in your profile.

To change or regenerate the audio, edit `tools/gen_audio.py` and run `python3 tools/gen_audio.py`. It writes to `assets/audio/`.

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

### Android
The project is set up for Android:
- landscape orientation,
- the Mobile renderer on phones,
- ETC2/ASTC texture compression,
- the LOW graphics preset by default on a first run,
- on-screen touch controls,
- vibration (☰ → Controls → Vibration / rumble). In the Android export preset, tick **Permissions → Vibrate** or the phone won't vibrate.

To build an APK:
1. In Godot, open **Editor → Manage Export Templates** and install the templates.
2. Set the Android SDK path and a debug keystore in **Editor Settings → Export → Android**.
3. Open **Project → Export → Add… → Android** and export.

Export presets aren't committed, because `export_presets.cfg` is git-ignored and holds machine-specific paths.

## Title screen and garage
- **Touch to enter:** the title screen shows the Race Air key art (`assets/ui/title.png`) and waits for any tap, click, key or pad button.
- **Logo in the city:** the building ad screens cycle between the RACE AIR logo (`assets/ui/logo.png`) and animated patterns, and the big floating sign shows the logo.
- **Calm backdrop:** in the garage the race track, its scenery, the billboards and the giant spires are hidden and the skyline is dimmed, so the carousel is the centre piece. They all return for races.
- **Showroom carousel:** all four cars sit on a floating neon turntable. **Swipe or drag** left/right to spin it. It keeps its momentum, friction slows it, and once it's slow enough the nearest car glides into the centre and locks. ◀ ▶, the arrow keys or the d-pad step one car at a time.
- **Tabs** (translucent neon tiles):
  - **SHOWROOM** shows the car's name and performance tiles: top speed, acceleration, handling, boost and air control. The cars differ slightly but are balanced.
  - **UPGRADES** spends credits on five parts for the car on show: **engine** (top speed, acceleration), **handling**, **brakes**, **boost** (thrust and refill) and **aero** (air control). Five levels each, per car; the showroom bars follow. Upgrades apply to your car only.
  - **CAR SETUP** has paint swatches plus **rims**, **underglow** and **boost flame** colours, all applied live and saved per car. Dimmed "?" options unlock with achievements.
  - **RACE** picks the **mode** (Race / Time Trial / Championship), the **track**, the **AI difficulty** (Easy / Normal / Hard), 3 or 4 racers and 1–9 laps.
- **RACE ▶** (or Enter / pad A) opens the **track selection screen**: one card per circuit with an overhead map (coloured by height), length, loops, tunnels, metres upside down, trapdoor and your best lap. Tap a card to pick it (tap again or press RACE ▶ to go); ◀ ▶ and Enter work too, and ◀ GARAGE goes back. Then the race starts. You race the car in the centre, and the AIs take the other cars.
- **☰ side menu** (or Esc / Start) slides out with:
  - a pilot header with your editable name and record,
  - **Profile**, **Graphics**, **Camera**, **Audio**, **Controls**, **Credits** and **Quit**, each expanding into neon cards with switches, segmented choices and sliders.
- **Saving:** the profile, car choice, paints and race settings are saved locally in `user://profile.cfg`.

## Modes and extras
- **Tracks:** **Skyline Circuit** (about 2 km: two vertical loops, a ramp jump, a climbing 360° helix, a trapdoor over a lower road, a second tunnel and a long ceiling run with about 90 m upside down) and **Spiral Heights** (a climbing 360° spiral that passes over its own entry, a **trapdoor**, a big jump, a tunnel, a ceiling run and a banked hairpin).
- **Trapdoors** (all three tracks): on a straight after a big feature. They are open about half the time (stripes flash red first). Fall through and you land on a **lower road** that runs underneath and climbs back to merge into the main track.
- **Crossover** (about 1.9 km): a figure eight whose two halves cross on a **bridge** (one road passes over the other). It has a ramp jump, a vertical loop in each half, a trapdoor over a lower road, and a long ceiling run with about 90 m upside down.
- **Aurora Ridge** (about 1.9 km, Aurora Fjord world under the northern lights): a fast rectangle of sweepers. A long run-up and ramp jump, a chicane, a vertical loop, a hill with a tunnel on its crest, and a long north straight with the space jump and forks.
- **Race:** you against 2–3 AI. **AI difficulty** changes their engines, cornering, boost use and how hard they catch up.
- **Time Trial:** solo against the clock. Your best lap per track is saved and replays as a see-through **ghost car**, and sector splits show how far ahead or behind the ghost you are.
- **Championship:** four races that alternate the tracks, with points 10 · 6 · 3 · 1. Standings show after every race. In the final round the podium shows the championship top three, with a golden trophy if you win.
- **Tutorial:** your first race is a guided drive (drive, steer, boost, jump, double jump, air roll) using your own buttons. PAUSE skips it, and you can replay it from ☰ → Controls.
- **Minimap:** top right, with a dot for every car (and the ghost in Time Trial).
- **Start and finish:** a camera flyover of the grid before the countdown (any input skips it), and a neon **podium** with confetti after the race.
- **Replay:** press REPLAY on the results screen. Play/pause, 0.5×/1×/2×, scrub the timeline, follow any car, and switch the camera between AUTO, CHASE and trackside TV shots.
- **Photo mode:** from the pause menu or a replay. Orbit the car by dragging, zoom (wheel or pinch), set the lens, hide the UI and **SAVE** a PNG to your Pictures folder (or the game's data folder).
- **Flips:** jump, then jump again with the stick pushed: forward = front flip, back = back flip, sideways = side flip, each with a push that way. Stick in the middle = normal double jump.
- **Supersonic demolitions:** above about 200 km/h your car goes SUPERSONIC (white streaks, a sonic crack, shown on the speedometer). Hit another car like that and it explodes in a fireball and respawns a second later, standing still. AI cars can demolish you too.
- **Tail-light trails:** every car leaves red streaks from its rear lights while moving.
- **Vibration:** phones vibrate and gamepads rumble on landings, jumps, boost pads and knocks (not while boosting). Set the strength (or off) in ☰ → Controls.
- **Credits:** earned by playing, never bought. Race prize 1st 300 / 2nd 200 / 3rd 120 / 4th 60 (x0.7 on Easy, x1.5 on Hard), time trial 100 (+150 for a new best lap), +500 for winning a championship, and 150 or more for each achievement.
- **Achievements:** nine goals, such as winning a race, a 360° air roll in one jump, 3 seconds of air, winning on Hard, or winning a championship. A banner slides in when you earn one, and the list is in ☰ → Profile. They unlock extra paints, rims, underglow and flame colours. Everything is earned by playing; nothing is for sale.

## How a match works
- Pick your car and race settings in the garage.
- After the flyover and a 3‑2‑1 countdown, race around the circuit. Your place, lap, time, speed and boost show on the HUD.
- The track deck is **semi-translucent glass**, so you see the city below through it. Lane markings and edge lights stay solid.
- Two **360° tunnels**: the launch tube after the start line and the landing tube after the jump. The road curls up into a closed glass pipe, and you can drive up the walls and right round the ceiling.
- Skyline Circuit (about 1.1 km) has a **36 m vertical loop** right after the start, **banked turns**, a **ramp with a gap** (hit it fast and boost; if you come up short, use your double jump) and a **ceiling run**: the road rolls upside down and stays inverted for about 30 m, so you drive along the ceiling, then rolls back round (360° in total). While your wheels are on the road, gravity pulls you toward the road surface, so you stay on through the loop and corkscrew. In the air, normal gravity takes over again.
- **Boost pads** (orange chevrons) refill 40 boost. Boost also recharges slowly while your wheels are on the ground.
- **Space jumps** (violet ramps with glowing posts, on every circuit): a launch wedge, a wide gap and low gravity while you are in the air. Hold air roll for a full spin over the gap to earn +50 boost.
- **Magnetic traps** (yellow tiles under a violet gantry): drive over them and you are pulled up onto a temporary ceiling, driving upside down with your **steering reversed** for a few seconds. The ceiling fades away when you are released and you drop back onto the road.
- **Wormholes** (swirling blue portals across the road): drive through and you pop out of the orange portal 140 m further on, speed kept (Skyline has two, Spiral Heights one; Crossover has no room yet). It is a shortcut, and race places account for it.
- **Forks** (the road splits in two for a short stretch and rejoins): the left branch has boost pads, the right one an electric orb. Every circuit has one. The AI picks a branch at random.
- **Electric orbs** (crackling blue balls floating over the road) shock your car for 2 seconds: no steering, throttle or boost, and you slow to a crawl. Steer around them or jump over them.
- If you fall off the track or get stuck, press **R** to respawn. A fall respawns you automatically. You respawn rolling, and before the ramp you get a run-up.
- When you finish, the autopilot drives your car while the AI finish. Then the results appear: **Race Again** or **Main Menu**.

## Controls
| Action | Keyboard | Gamepad (Xbox layout) | Touch (Android) |
|---|---|---|---|
| Accelerate / brake-reverse | W / S (or ↑ / ↓) | RT / LT | Joystick up / down |
| Steer | A / D (or ← / →) | Left stick | Joystick left / right |
| Jump | Space | A | **B** |
| **Double jump** | Space again while airborne | A again while airborne | **B** again while airborne |
| Boost | Shift | B | **A** |
| **Air roll** left / right | Q / E (or hold Alt + A/D) | LB / RB | **X** = roll left; add **RL** / **RR**, or **AR** (hold + move the stick = free air roll) in the editor |
| **Flip** | Space again + direction while airborne | A again + left stick | **B** again + joystick |
| Look back | C | Right-stick click | Hold **Y** |
| Pitch in the air | W (nose down) / S (nose up) | Left stick up/down | Joystick up/down |
| Yaw in the air | A / D | Left stick left/right | Joystick left/right |
| Drift | Ctrl | X | DR (add in editor) |
| Reset to track | R | Y | R (add in editor) |
| Pause | Esc | Start | II |

These are the defaults. Keyboard and gamepad buttons can be changed: see below.

### Rebinding keys and gamepad buttons (PC)
Open ☰ → **Controls** → **CUSTOMIZE KEYS & GAMEPAD**. Every action has three slots: **KEY**, **ALT KEY** and **GAMEPAD**.
- Click a slot, then press the new key or mouse button (key slots), or the gamepad button, trigger or stick direction (gamepad slot).
- **Esc** cancels and **Backspace** / **Delete** clears the slot. When rebinding Pause, Esc is bound instead.
- A warning appears under an action if its input is also used by another action. Drive/brake and the air nose up/down keys share keys on purpose and don't warn.
- **RESET ALL** restores the defaults. Bindings are saved in your profile, and the button guide in the menu shows your current keys.

### Touch controls and the controls editor
On touchscreens the game shows:
- a joystick in the bottom-left corner,
- a diamond of buttons in the bottom-right: **Y** look back on top, **X** air roll on the left, **B** jump on the right, **A** boost at the bottom,
- a small pause button.

To change them, open ☰ → **Controls**:
- **On-screen controls: AUTO / ON / OFF** sets when they show. Auto means touchscreens only.
- **CUSTOMIZE LAYOUT** opens the editor:
  - **Tap** a control to show a red **✕**, then tap the ✕ to remove it.
  - **Long-press** a control, then drag it to move it.
  - **+ ADD BUTTON** brings back removed controls or adds extras: drift, reset, pause, RL / RR (air roll left / right) and AR (free air roll: hold it and move the stick).
- **Auto accelerate** (☰ → Controls → DRIVING): your car drives forward by itself, and brake / stick down still brakes and reverses. On by default on a phone's first run.
- **STICK** (☰ → Controls): the **movement dead spot** (how far the stick must move before the car steers or drives, also used for gamepads) the **steering sensitivity** (50-200%, how strongly the car steers for a given push; keyboard, pad and touch) and the **flip dead spot** (how far to push it on the second jump to flip instead of double jumping).
  - **RESET LAYOUT** restores the default, and **DONE** saves your layout to your profile.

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
scripts/graphics.gd    Graphics presets and settings, applied live
scripts/showroom.gd    Garage turntable: display cars, swipe/momentum/lock carousel, showroom camera
scripts/profile.gd     Saved profile, stats, car choice, paints, race settings
scripts/ui/            Neon UI kit (neon.gd), title screen, garage UI with tabs and side menu, touch controls + editor
scripts/audio/         Sound (buses, effects, music crossfade) and CarAudio (engine, boost, drift, wind, one-shots)
tools/gen_audio.py     Synthesises every sound effect and music track (original audio)
scripts/scenery.gd     Track-side dressing and city life (lamps, boards, tunnels' hoops, searchlights, screens)
scripts/track.gd       Circuit generated from a spline: road, walls, ramp gap, boost pads, start arch
scripts/ai_controller.gd       AI driver (racing line, braking for bends, boost, air levelling)
scripts/player_controller.gd   Reads player input into the car
scripts/input_setup.gd         Keyboard + gamepad bindings, rebinding and their save format
scripts/ui/binding_editor.gd   Keys & gamepad rebinding screen
scripts/chase_camera.gd        Chase camera
scripts/hud.gd                 Menu, HUD, pause and results UI
scripts/boost_pad.gd           Boost refill pads
shaders/               Road, barriers, rails, car paint, sky, towers, pylons, holograms, screen FX
```

## Tuning
All handling values are `@export` vars at the top of `scripts/car.gd` (speed, grip, turn rate, boost, jump/double-jump strength, air pitch/yaw/roll rates). Each circuit is a layout function in `scripts/track.gd` (`_layout_skyline`, `_layout_spiral`). Add, move or raise its control points to reshape it; `gap_xz` and `tunnels` set where the jump gap and tunnels sit.

## Automated checks
These run headless (no window):
```bash
godot --headless --path . -- --mechtest   # verifies jump, double jump, air roll and boost; exit code 0 = pass
godot --headless --path . -- --autotest   # full 4-AI, 3-lap race; prints standings and exits 0 if everyone finishes
godot --headless --path . -- --carouseltest  # garage carousel: flings lose energy, always lock onto a car, steps land right
godot --headless --path . -- --tunneltest    # a car drives a full 360° round the tunnel with its wheels on the surface
godot --headless --path . -- --autotest --track=1   # the same race on Spiral Heights (--track=2 for Crossover, --track=3 for Aurora Ridge; --difficulty=0..2 for AI level)
godot --headless --path . -- --trialtest     # Time Trial: laps timed, ghost saved, then replayed next to the car
godot --headless --path . -- --tutorialtest  # a scripted driver completes every tutorial step
godot --headless --path . -- --replaytest    # AI race, then the whole replay plays back
godot --headless --path . -- --champtest     # four-round all-AI championship with points and alternating tracks
godot --headless --path . -- --demotest      # a supersonic hit wrecks a car; it respawns 1 s later, standing still
godot --headless --path . -- --traptest --track=1   # a car falls through the open trapdoor, drives the lower road and merges back (also --track=2)
```
Screenshot helper (needs a display): `godot --path . -- --shot=out.png --shot-time=10` (add `--low` for Low graphics)
