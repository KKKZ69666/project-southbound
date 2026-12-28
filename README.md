# MILESTONE 87

> **Repository codename:** `project-southbound`  
> **Official game title:** **MILESTONE 87**  
> **Protagonist:** **RyuDX**  
> **Engine:** Godot 4.7.2-stable (GDScript, Mobile Renderer, Jolt Physics)  
> **Primary Platform:** Android (ARM64 APK)

An original, third-person open-world action-adventure set in the fictional Indonesian-inspired town of **Simpang 87**, built from the ground up for mobile performance with classic open-world freedom, recognizable districts, living NPCs, and multi-touch Android controls.

---

## Stage 1 — Foundation (Completed)

- **Playable Protagonist — RyuDX**: Full-body, rigged 3D humanoid (`assets/characters/ryudx/ryudx.glb`, MPFB2 `game_engine` skeleton) with grounded modern streetwear (dark jacket over striped shirt, indigo jeans, white sneakers) and **28 animations** (idle, idle_alt, walk, jog, sprint, crouch_idle, crouch_walk, crouch_down, stand_up, turn_left/right_90, walk_start/stop, jump_start, fall, land, interact, talk, pickup, door_open, car_enter, car_exit, sit_drive, hit_react, punch, work, wait_lean, react_flee_look).
- **Simpang 87 Open-World Hub**: Connected road grid with lane markings, crosswalks, raised sidewalks, and 4 distinct districts:
  - **Bundaran Simpang 87** (central roundabout & **Tugu Milestone 87** landmark with inspectable plaque)
  - **Kampung Melati** (NW residential tiled-roof houses, openable safehouse door, empty gravel lot, perimeter fences)
  - **Pasar & Ruko Selatan** (SW 2-story *ruko* shophouses, **Warung Kopi Nusantara** with openable door, street food stall)
  - **Bengkel Motor Jaya & Taman Kota / Kantor Timur** (SE workshop + parked **Surya 87** sedan, NE public park, gazebo, notice board, mid-rise office buildings, distant **Gunung Selatan** volcano & skyline)
- **Third-Person Controller & Camera**: Camera-relative walk/jog/sprint/crouch/jump/melee, stamina & health, stride-matched animation playback (`CharacterAnimator`), and `SpringArm3D` collision-avoiding follow camera with 3 distance presets.
- **NPC System & Variation**: 12 inhabitants across all 8 roles (`civilian`, `shopkeeper`, `mechanic`, `driver`, `mission_contact`, `security`, `worker`, `resident`) with 3 MPFB2 base body types, role-based clothing/hair/shoes variation, sidewalk waypoint navigation, obstacle avoidance, and distance-based Android animation culling.
- **Contextual Interaction System**: Nearest-target detection with facing priority, dynamic prompts, openable hinged doors, inspectable landmarks, floating health/stamina/collectible pickups, NPC dialogue, and vehicle cabin entry/exit.
- **Android Touch Controls & HUD**: Multi-touch left `VirtualJoystick`, simultaneous right-side `CameraTouchPad`, functional Jump/Sprint/Crouch/Jab/Interact/Cam/Pause buttons, circular `MinimapRadar`, district banner, dialogue UI, and `Low / Medium / High` graphics presets.

---

## Project Structure

```text
assets/
  characters/          # RyuDX & NPC rigged/animated GLBs + manifest.json
  textures/            # CC0 1K PBR sets (albedo/normal/roughness) from ambientCG
scenes/main/main.tscn  # Main entry scene
scripts/
  core/                # GameSettings, GameEvents, InputSetup, PlayerInput, MainGame
  player/              # PlayerController, CharacterAnimator
  camera/              # ThirdPersonCamera
  npc/                 # NPCController, NPCAppearance, NPCManager
  interaction/         # Interactable, InteractionManager, Door, Inspect, Pickup, Vehicle
  world/               # MaterialLibrary, WorldBuilder, DistrictTracker
  ui/                  # MobileHUD, VirtualJoystick, CameraTouchPad, MinimapRadar
tools/
  fetch_textures.py    # Reproducible CC0 ambientCG texture fetcher
  test_stage1.gd       # Headless Godot 4 automated Stage 1 verification suite
  character_pipeline/  # Blender 4.5 + MPFB2 character & animation build scripts
```

---

## Running & Building

### Desktop / Headless Test
```bash
godot --headless --path . --import
godot --headless --path . -s tools/test_stage1.gd
```

### Android APK Export
```bash
godot --headless --path . --export-debug "Android" "build/milestone87-stage1-debug.apk"
```

Automated CI builds are configured in [`.github/workflows/android-build.yml`](.github/workflows/android-build.yml) using pinned Godot `4.7.2-stable`.

---

## Asset Licensing

All third-party assets used in MILESTONE 87 are **CC0 1.0 Public Domain**:
- **Environment PBR textures**: [ambientCG](https://ambientcg.com/license) (CC0 1.0).
- **Character base meshes, clothing, hair, skins**: MakeHuman Community CC0 System Assets via MPFB2 (CC0 1.0). See [`docs/characters.md`](docs/characters.md).
