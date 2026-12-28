# Changelog — MILESTONE 87

## [0.1.0-stage1] — 2026-12-28
### Added
- Official **MILESTONE 87** Godot 4.7.2-stable project (Mobile renderer, Jolt Physics, ETC2/ASTC texture compression, landscape Android configuration).
- Playable protagonist **RyuDX** (`assets/characters/ryudx/ryudx.glb`) built with Blender 4.5.9 LTS + MPFB 2.0.18 + MakeHuman CC0 assets, full `game_engine` skeleton, and 28 animations.
- 3 multi-variant NPC base body GLBs (`npc_male_avg`, `npc_male_heavy`, `npc_female_avg`) sharing the `game_engine` rig and 28-clip animation library.
- 19 CC0 ambientCG 1K PBR material texture sets (albedo, OpenGL normal, roughness) and cached `MaterialLibrary`.
- Playable **Simpang 87** open-world town (`WorldBuilder`) with connected road grid, sidewalks, crosswalks, 4 districts, Tugu Milestone 87 landmark, openable doors, inspectable objects, pickups, parked Surya 87 sedan, vegetation, and distant volcanic & skyline landmarks.
- Third-person `PlayerController`, stride-matched `CharacterAnimator`, and collision-avoiding `ThirdPersonCamera`.
- `NPCManager`, `NPCController`, and `NPCAppearance` populating Simpang 87 with 12 inhabitants across all 8 required roles.
- Unified `InteractionManager` + `Interactable` hierarchy (`DoorInteractable`, `InspectInteractable`, `PickupInteractable`, `VehicleInteractable`, NPC dialogue).
- Multi-touch Android `MobileHUD` (`VirtualJoystick`, `CameraTouchPad`, `MinimapRadar`, action buttons, dialogue UI, pause menu, `Low`/`Medium`/`High` graphics presets, and MILESTONE 87 title screen).
- Headless automated test suite (`tools/test_stage1.gd`), Android `export_presets.cfg`, and GitHub Actions Android APK workflow (`.github/workflows/android-build.yml`).
