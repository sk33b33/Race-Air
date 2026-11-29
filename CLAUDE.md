# Race Air — project instructions

Race Air is an original arcade air-racing game in **Godot 4.5 / GDScript**. A match has 3–4 racers: 1 human plus AI. Cars drive, boost, jump, double jump and air roll. (The starter kit this grew from was called "Neon Velocity" and targeted Unreal. That name and engine no longer apply.)

## Conventions
- Scenes are built in code from `scenes/main.tscn` → `scripts/main.gd`. Keep it that way unless a `.tscn` clearly helps.
- Controllers (player/AI) only write the car's `in_*` intent fields. `car.gd` owns all physics.
- Visuals only read state: `car_visuals.gd` (car), `world_builder.gd` (environment), `screen_fx.gd`. Never put physics in them.
- Expensive rendering features must respect `Graphics.high_quality` (Low tier must stay playable on weak GPUs).
- Shaders: expose tunables as `uniform`s with `group_uniforms` and hints; comment non-obvious maths.
- The race manager (`main.gd`) owns progress, places and respawns. The HUD (`hud.gd`) only displays state.
- Flow: title (`ui/title_screen.gd`) → garage (`showroom.gd` 3D carousel + `ui/garage_ui.gd`) → race → back to garage. UI pieces emit signals; `main.gd` wires them. New UI uses the `Neon` helpers in `ui/neon.gd` for a consistent look.
- Tuning lives in `@export` vars, not scattered magic numbers.
- Physics runs at 120 Hz. Car forces and velocity changes happen in `Car._integrate_forces`.
- Use original names, shapes, colours and audio only. Don't copy existing games' content.
- Exception: the car models in `assets/models/` are third-party assets (CC BY-NC-SA 4.0, CC BY-NC 4.0 and CC BY 4.0, see `CREDITS.md`). Keep their credits in `CREDITS.md` and in `CarRoster` (shown on the main menu). Don't add commercial features (selling, paid builds) while NC-licensed models are in the game. Credit any new third-party asset the same way.
- Each grid slot uses a different `CarRoster` entry (no repeated models in a race). To add a car, add a roster entry: its glb path, a regex for its wheel mesh names, and its paint material names. If the model merges all four tyres into one mesh, list that material under `split`. Pre-steered wheels are straightened automatically.
- Touch controls (`ui/touch_controls.gd`) only press the normal input actions; layouts live in `Profile.touch_layout`. Keep gameplay input in actions, never touch-specific.
- Tunnels (`Track.TUNNELS`) are closed pipes built by morphing the road+walls profile into a circle (`Track.tunnel_profile`); their surface is also the collision mesh.
- The track supports loops and rolls: frames come from `Track._build_frames` (parallel transport in the loop, per-control-point roll, heartline offset). Cars use surface gravity while in contact (`Car._integrate_forces`).

## Validate every change
```bash
godot --headless --path . --import                 # refresh class cache after adding class_name scripts
godot --headless --path . -- --mechtest            # jump / double jump / air roll / boost
godot --headless --path . -- --autotest            # full AI race must finish with 0 exit code
godot --headless --path . -- --carouseltest        # garage carousel physics must PASS
godot --headless --path . -- --tunneltest          # a car must drive 360 degrees round the tunnel
```
Never claim either check passed without running it.
