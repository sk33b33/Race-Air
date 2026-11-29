# Race Air — project instructions

Race Air is an original arcade air-racing game in **Godot 4.5 / GDScript**. A match has 3–4 racers: 1 human plus AI. Cars drive, boost, jump, double jump and air roll. (The starter kit this grew from was called "Neon Velocity" and targeted Unreal. That name and engine no longer apply.)

## Conventions
- Scenes are built in code from `scenes/main.tscn` → `scripts/main.gd`. Keep it that way unless a `.tscn` clearly helps.
- Controllers (player/AI) only write the car's `in_*` intent fields. `car.gd` owns all physics.
- Visuals only read state: `car_visuals.gd` (car), `world_builder.gd` (environment), `screen_fx.gd`. Never put physics in them.
- Expensive rendering features must respect `Graphics.high_quality` (Low tier must stay playable on weak GPUs).
- Shaders: expose tunables as `uniform`s with `group_uniforms` and hints; comment non-obvious maths.
- The race manager (`main.gd`) owns progress, places and respawns. The HUD (`hud.gd`) only displays state.
- Tuning lives in `@export` vars, not scattered magic numbers.
- Physics runs at 120 Hz. Car forces and velocity changes happen in `Car._integrate_forces`.
- Use original names, shapes, colours and audio only. Don't copy existing games' content.
- Exception: the car model in `assets/models/golf_gti.glb` is a third-party asset under CC BY-NC-SA 4.0 (see `CREDITS.md`). Keep its credit in `CREDITS.md` and on the main menu. Don't add commercial features (selling, paid builds) while it is in the game. Credit any new third-party asset the same way.

## Validate every change
```bash
godot --headless --path . --import                 # refresh class cache after adding class_name scripts
godot --headless --path . -- --mechtest            # jump / double jump / air roll / boost
godot --headless --path . -- --autotest            # full AI race must finish with 0 exit code
```
Never claim either check passed without running it.
