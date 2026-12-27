# Realistic Racing Game: Design

Status: approved by the user 2026-12-27. Items marked **(my call)** were chosen by Claude, not requested, and can be changed.

## 1. What and why
A realistic racing game for Windows PC. The player chooses a car (supercars and off-roaders) and a map.
Cars should look, sound and drive like real ones. Graphics are the top priority.

**Success means**
- A screenshot from the chase camera could be mistaken for a photo at first glance.
- Each car feels clearly different to drive, and braking, sliding and jumps behave as expected.
- Each engine is recognisable by ear.
- Every component in section 4 exists under its own name and visibly or measurably works.

**Not included:** phones, browser, Playgama, online multiplayer, car upgrades, story or career mode.
**Failure would be:** a toy-like look, floaty "arcade" cars, engines that hum like a single tone, or a slideshow frame rate.

## 2. Constraints
- Development PC: RTX 3050 Laptop 6 GB, i5-13420H, 16 GB RAM, 1080p 144 Hz screen.
- Target: 60 fps at 1080p on High with FSR 2 upscaling on that PC. This is a goal to measure, not yet a tested result.
- Video memory budget: 4.5 GB on High.
- Ultra is for stronger PCs and may drop below 60 fps on the development PC.
- Only assets whose licence allows use in a game. Each one is listed in `CREDITS.md` with author, link and licence.
- Location: `C:\Users\VICTUS\OneDrive\Desktop\realistic-racing-game` (chosen by the user, 2026-12-27). It is inside OneDrive,
  so downloads, Godot itself and raw source files are kept outside it to limit what could sync.

## 3. Approaches considered
| Approach | Trade-off | Result |
|---|---|---|
| Unreal Engine 5 | Best visuals; about 100 GB, heavy for this laptop | Rejected by the user |
| **Godot 4** | Good visuals, small, fast to build; some effects must be written | **Chosen by the user** |
| Three.js | Fastest to build; browser limits visuals | Rejected: not high enough quality |

Version: Godot 4.8 stable, standard build, Forward+ renderer, Jolt physics, GDScript plus GLSL. **(my call)**

## 4. The 21 components
Each is its own named file or folder, and each has an on/off switch in a **Graphics Lab** screen **(my call)**, so its
effect can be seen directly. Culling, batching, imposters and pooling also show live numbers there.

| # | Component | Folder/file name | How it is made |
|---|---|---|---|
| 1 | Ambient Occlusion | `ambient_occlusion` | Godot SSAO, plus occlusion baked into cars and props |
| 2 | HDRI Sky | `hdri_sky` | Poly Haven HDRIs for sky light and reflections, one per map |
| 3 | Soft Shadows | `soft_shadows` | Sun shadows that soften with distance; soft shadows on key lamps |
| 4 | Planar Reflection | `planar_reflection` | Mirrored second camera for wet city road, puddles and calm water; blurred by roughness |
| 5 | Subsurface Scattering | `subsurface_scattering` | Leaves and grass lit from behind, light-cluster plastic, driver's skin |
| 6 | Particles | `particles` | GPU tyre smoke, dust, mud, gravel, spray, sparks, exhaust flame, leaves, rain |
| 7 | Volumetric Light | `volumetric_light` | Volumetric fog: sun shafts in forest, headlight and street-lamp beams |
| 8 | Motion Blur | `motion_blur` | Written as a compositor effect from per-pixel velocity; the player's car stays sharp; adjustable |
| 9 | Color Grade | `color_grade` | Filmic tone mapping plus one colour table per map |
| 10 | Frustum Culling | `frustum_culling` | Godot's built-in culling, with the world cut into chunks so it is effective |
| 11 | Occlusion Culling | `occlusion_culling` | Baked occluders for buildings, cliffs and terrain |
| 12 | Draw Call Batching | `draw_call_batching` | MultiMesh for trees, rocks, barriers and lamps; shared materials; merged static props |
| 13 | Billboard Imposters | `billboard_imposters` | Far trees and buildings become multi-angle pictures baked from the real model |
| 14 | Light Baking | `light_baking` | Lightmaps for city and tunnels; baked probes light the moving cars |
| 15 | Object Pooling | `object_pooling` | Reused particles, skid marks, debris, sounds and AI cars; nothing created during a race |
| 16 | Audio Synthesis | `audio_synthesis` | See section 7 |
| 17 | Procedural Generation | `procedural_generation` | Seeded roads from splines, terrain, foliage scatter, city blocks; same result every time |
| 18 | PBR Material | `pbr_material` | Scanned 2K-4K surfaces; car paint with clear coat, flakes, dirt and wetness |
| 19 | Wave Shader | `wave_shader` | Layered ocean waves with foam, depth colour and shoreline breaks |
| 20 | Atmospheric Scattering | `atmospheric_scattering` | Physically based haze that turns distant hills blue and sunset air warm |
| 21 | Volumetric Clouds | `volumetric_clouds` | Ray-marched clouds at reduced resolution, lit by the sun, blended with the HDRI |

HDRI, scattering and clouds all draw the sky. Rule: the HDRI supplies lighting and the far background with its own sun
matched to the game's sun; scattering adds haze over distance; clouds are drawn on top. At night, clouds are dim and city-lit.

## 5. Cars
Four original, unbranded cars **(my call:** real brand names and designs can cause legal trouble if the game is shared**)**.

| Car | Layout | Mass | Power | 0-100 km/h | Top speed |
|---|---|---|---|---|---|
| Supercar (changed 2026-12-27: figures of a Lamborghini Murcielago LP640) | Mid V12, AWD, 6-speed | 1,665 kg | 631 hp | about 3.4 s | 340 km/h |
| GT (changed 2026-12-27: figures of a 2017 Nissan GT-R) | Front twin-turbo V6, AWD, 6-speed | 1,782 kg | 565 hp | about 3.0 s | 315 km/h |
| Rally car (changed 2026-12-27: a rally-prepared Aston Martin Vantage) | Front twin-turbo V8, AWD, 6-speed | 1,530 kg | 503 hp | about 3.7 s | 240 km/h |
| Off-road 6x6 (changed 2026-12-27: figures of a Brabus 700 6x6) | Twin-turbo V8, six driven wheels, 7-speed, low range | 3,775 kg | 690 hp | about 7.4 s | 160 km/h (limited) |

- **Models:** CC-BY or CC0 downloads, cleaned in Blender: separate wheels, steering wheel, brake lights, glass, interior and
  three detail levels. Badges are removed. Models that look ripped from other games are not used, whatever licence they claim.
- Sketchfab downloads need an account, so the user downloads the chosen files. A shortlist with pictures comes first.
- If no suitable model exists for a class, the choices are shown to the user, including low-cost paid ones. Nothing is bought without their say.
- **Showroom:** turntable, studio lighting, 8 paint colours, stats, engine start on selection.
- **Damage:** scratches, dirt build-up and loose sparks, no bent bodywork. **(my call)**

## 6. Driving physics
- Four suspension rays per car with spring, damper and anti-roll bar, stepped at 120 Hz with smaller internal steps for tyres.
- Tyre force from slip ratio and slip angle (Pacejka-style curve), limited by combined grip and wheel load.
- Engine torque curve, clutch, gearbox, turbo lag, limited-slip differentials, engine braking, brake bias.
- Drag, downforce, rolling resistance, real centre of mass, weight transfer.
- Surfaces: dry tarmac, wet tarmac, gravel, mud, grass, sand; each with grip, drag, roughness, particles and sound.
- Assists: ABS, traction control, stability, automatic gears. On by default, each can be turned off.
- Controls: keyboard (smoothed steering) and gamepad with vibration. Wheels only as generic controllers.
- **Check:** automatic tests measure 0-100, 100-0 braking, top speed and cornering grip. They must land within 10% of the
  car table, 100-0 braking in 31-45 m depending on car, and dry cornering of 0.75 g (4x4) to 1.3 g (supercar).

## 7. Sound
- **Engine:** short loops at 6-8 RPM points, on and off throttle, blended live by RPM, load and gear.
  Built from licensed recordings where good ones exist. Where they do not, loops are synthesised from the engine's real
  firing order, cylinder count and exhaust resonance, layered with recorded texture.
- **Synthesised live:** turbo whistle, gear whine, wind, and exhaust crackle on lift-off.
- **Recorded:** tyre squeal, gravel, mud, rain, kerbs, collisions, ambience.
- Inside and outside cameras sound different; tunnels echo; passing cars have Doppler shift.
- The user approves each engine by ear before it is final.

## 8. Maps
| Map | Setting | Surfaces | Shows off |
|---|---|---|---|
| Coast | Sunset highway circuit, cliffs, tunnel, ocean, about 6 km | Tarmac, sand | Waves, scattering, clouds, reflections |
| Forest | Misty morning mountain trail, about 5 km | Gravel, mud, grass | Light shafts, leaves, mud, dust, jumps |
| City | Rainy night street circuit, about 4 km | Wet tarmac | Planar reflections, baked light, neon, headlights |

Roads have kerbs, camber, cracks, patches, lines, tyre marks and dirt edges, because clean surfaces look fake.
All cars can enter all maps; the menu shows how well each suits the map.

## 9. Racing
- **Race:** 1-10 laps (3 by default) against 5 AI cars, three difficulty levels. **Time trial:** best lap saved with a ghost car.
- AI uses the same physics as the player, follows a racing line, brakes for corners, overtakes and recovers when stuck.
- On screen: speed, gear, RPM, position, lap, times, minimap, wrong-way warning, reset to track.
- Cameras: chase, hood, cockpit, look back. Pause and a photo mode with free camera. **(my call: photo mode)**
- Flow: title > car > map > mode > race > results. Settings and best laps are saved on the PC.
- Collisions slow and scuff cars but never end a race.

## 10. Graphics settings
Low, Medium, High, Ultra and Custom. Low exists only for weaker PCs; the look is designed at High and Ultra.
First launch picks a preset by a short test. Shaders are prepared during loading to avoid stutter.

## 11. Build order
Each stage ends with something the user can run and judge. No later stage starts until the driving in stage 1 feels right.
1. **Drive:** Godot set up; physics, tests and engine sound with a stand-in car on a test track.
2. **One finished slice:** supercar on the Coast map at final quality. This proves the realism and the frame rate.
3. **Racing:** AI, laps, HUD, menus, showroom, time trial.
4. **Forest** map with rally car and 4x4.
5. **City** map with GT car.
6. **Finish:** settings, optimisation, Graphics Lab, Windows `.exe`.

If High misses 60 fps at stage 2, the frame time of each component is measured and the costliest are tuned.
No component is removed without asking the user.

## 12. Left to the builder
Scene layout, script structure, exact tuning values, asset choice within the licence rule, menu styling, game title.
