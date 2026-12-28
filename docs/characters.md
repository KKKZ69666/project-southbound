# MILESTONE 87 — Character & Animation Pipeline

## Pipeline & Licensing
- **Authoring Tool:** Blender 4.5.9 LTS (headless) + MPFB 2.0.18 extension
- **Source Assets:** MakeHuman Community System Assets Pack (`mh_sys_cc0.zip`) — **CC0 1.0 Public Domain**
- **Reproducible Scripts:**
  - `tools/character_pipeline/build_characters.py` — Generates RyuDX and 3 NPC base body GLBs + `assets/characters/manifest.json` + Workbench visual QA previews.
  - `tools/character_pipeline/anim_library.py` — Generates 28 biomechanically authored in-place animations on the `game_engine` skeleton (30 FPS, world-space delta rotations converted to bone-local quaternions).

## Exported Characters
| ID | File | Height | Variants |
|----|------|--------|----------|
| `ryudx` | `assets/characters/ryudx/ryudx.glb` | 1.72 m | Streetwear jacket + jeans (`male_casualsuit05`), white sneakers (`shoes05`), short black hair (`short04`) |
| `npc_male_avg` | `assets/characters/npc/npc_male_avg.glb` | 1.72 m | 3 hairstyles, 5 outfits (casual, striped, tee, work overalls, suit), 3 shoe types |
| `npc_male_heavy` | `assets/characters/npc/npc_male_heavy.glb` | 1.72 m | 2 hairstyles, 3 outfits, 2 shoe types |
| `npc_female_avg` | `assets/characters/npc/npc_female_avg.glb` | 1.70 m | 3 hairstyles, 4 outfits (casual, sport, elegant), 2 shoe types |

## Animations (28 Clips on All Bodies)
Looping clips (`CharacterAnimator` enforces `Animation.LOOP_LINEAR` on load):
- `idle`, `idle_alt`, `walk` (1.45 m/s), `jog` (3.40 m/s), `sprint` (6.00 m/s), `crouch_idle`, `crouch_walk` (1.10 m/s), `fall`, `talk`, `work`, `wait_lean`, `sit_drive`.

One-shot clips:
- `crouch_down`, `stand_up`, `turn_left_90`, `turn_right_90`, `walk_start`, `walk_stop`, `jump_start`, `land`, `interact`, `pickup`, `door_open`, `car_enter`, `car_exit`, `hit_react`, `punch`, `react_flee_look`.

## Known Stage 1 Limitations
- Procedural keyframe animations do not animate individual finger joints or facial blendshapes (planned for Stage 3 cutscenes).
- Multi-outfit NPC GLBs embed all variant meshes in one file and toggle visibility at runtime; `npc_female_avg`'s tightest casual top has minor skin poke-through at extreme arm angles (will be further refined with per-outfit body masks or normal-offset solidify in Stage 2).
