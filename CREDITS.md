# Credits
Assets are CC0 (public domain, credit given anyway) unless the table says otherwise.

## Cars
| Asset | Author | Link | Licence | Files |
|---|---|---|---|---|
| "Fictional supercar - V12 Goblin" | ollitei | https://sketchfab.com/3d-models/fictional-supercar-v12-goblin-0a20e49ad5774d778567cb5c3f345786 | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/supercar` |
| Coupe "GTR+35" (CGTrader download, file 5744368) | not known | not known | not stated in the download. All rights stay with the author. If this is your model, open an issue on the game's GitHub page and it will be credited or removed | `assets/cars/gt` |
| Coupe "Aston Martin Vantage" (.blend, downloaded by the user) | not known | not known | not stated in the download. All rights stay with the author. If this is your model, open an issue on the game's GitHub page and it will be credited or removed | `assets/cars/rally` |
| Six-wheeler "Brabus G63 6x6" (two .fbx files, downloaded by the user) | not known | not known | not stated in the download. All rights stay with the author. If this is your model, open an issue on the game's GitHub page and it will be credited or removed | `assets/cars/offroad` |

Changes to the Goblin: scaled and split into parts, badges removed, new number plate, new paint, glass and light materials, cockpit parts added (`tools/prepare_car.py`, `tools/car_textures.py`).

Changes to the GT: badges, lettering and maker's names removed, triangles reduced from 2.07 million to 0.33 million, new tyres, number plate, steering wheel, instruments and linings, new materials, baked shading (`tools/prepare_gt.py`, `tools/car_pictures.py`).

Changes to the rally car: badges and lettering removed, triangles reduced from 1.79 to 0.31 million, raised on smaller wheels with own gravel tyres; added lamp pod, roof scoop, rear wing, skid plate, mud flaps, towing eyes, roll cage, harnesses, start numbers, steering wheel and instruments; new materials, baked shading (`tools/prepare_rally.py`, `tools/car_pictures.py`).

Changes to the 6x6: badges and lettering removed, triangles reduced from 4.77 to 0.30 million, brought to the real car's size, own calipers and grille meshes, a cabin built from scratch, new materials, baked shading (`tools/prepare_offroad.py`, `tools/car_pictures.py`).

## Motorbikes and rider
| Asset | Author | Link | Licence | Files |
|---|---|---|---|---|
| "BMW S1000RR 2019" | VTX | https://sketchfab.com/3d-models/bmw-s1000rr-2019-f842e86791ae4820aa7d45f76ecc94dc | [CC BY-NC-SA 4.0](http://creativecommons.org/licenses/by-nc-sa/4.0/) (credit required, no commercial use, share alike) | `assets/cars/s1000rr` |
| "Kawashaki ninja h2" | uploaded by Jonrss | https://sketchfab.com/3d-models/kawashaki-ninja-h2-73eebe213a3043d1a1eb277c8ce05b5f | stated as [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/). Its parts are named like files taken out of another game, so the uploader may not be the author. If this is your model, open an issue on the game's GitHub page and it will be credited or removed | `assets/cars/ninja` |
| Human Base Meshes v1.4.1, realistic male body | Blender Studio | https://www.blender.org/download/demo-files/ | CC0 | `assets/rider` |

Changes to the motorbikes: split into moving parts, brought to the real size, new glass, lamps and live instruments, baked ground shade (`tools/prepare_bikes.py`), new surfaces for the paint, tyres and brake discs (`pbr_material/h2_paint`, `bike_tyre`, `bike_disc`), number plates (`tools/build_plates.py`). The rider's leathers, gloves, boots and helmet are our own (`tools/prepare_rider.py`).

## Traffic
Reduced, repainted and without badges by `tools/prepare_traffic.py`; the wheels of the Crown and the horn (`tools/build_horn.py`) are our own.

| Work | Author | Source | Licence | Used in |
|---|---|---|---|---|
| "2006 Mitsubishi Fuso" | tonielpro520 | https://sketchfab.com/3d-models/2006-mitsubishi-fuso-34ade13df9c543d3b5709b2f2f971b2e | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/traffic/fuso` |
| "[FREE] Ford Crown Victoria 2005" | Velrifea | https://sketchfab.com/3d-models/free-ford-crown-victoria-2005-91b2d4d7fe5b4197928c2f0315e24a67 | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/traffic/victoria` |
| "Generic Town Bus" | own.guest | https://sketchfab.com/3d-models/generic-town-bus-14fe03d792914d51b6c6250b393c44fd | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/traffic/bus` |
| "Honda Civic Type R -98 (Free Asset)" | tiedtke | https://sketchfab.com/3d-models/honda-civic-type-r-98-free-asset-b9604dd71c6546ec842702682019492a | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/traffic/civic` |
| "Retro Van" | zhe_kan | https://sketchfab.com/3d-models/retro-van-d13774f6fab545169390107eaedff77b | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/traffic/van` |
| "Tayota Prado 2010 3D Model" | Betier Models | https://sketchfab.com/3d-models/tayota-prado-2010-3d-model-acca60013e8b4adaaa0823389525b5b2 | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/traffic/prado` |
| "Toyota Crown Super Deluxe Mild Hybrid" | Andrasfi Games | https://sketchfab.com/3d-models/toyota-crown-super-deluxe-mild-hybrid-6e357d856df44d98a615cac1d0c30b56 | [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/cars/traffic/crown` |

## Skies, materials, rocks and plants (Poly Haven)
| Asset | Author | Link | Licence | Files |
|---|---|---|---|---|
| `qwantani_sunset_puresky` | Greg Zaal, Jarod Guest | https://polyhaven.com/a/qwantani_sunset_puresky | CC0 | `hdri_sky/coast.hdr` |
| `kloofendal_48d_partly_cloudy_puresky` | Greg Zaal, Jarod Guest | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky | CC0 | `hdri_sky/day.hdr` |
| `overcast_soil_puresky` | Jarod Guest, Sergej Majboroda | https://polyhaven.com/a/overcast_soil_puresky | CC0 | `hdri_sky/rain.hdr` |
| `kloofendal_28d_misty_puresky` | Greg Zaal, Jenelle van Heerden | https://polyhaven.com/a/kloofendal_28d_misty_puresky | CC0 | `hdri_sky/dust.hdr` |
| `asphalt_02` | Rob Tuytel | https://polyhaven.com/a/asphalt_02 | CC0 | `pbr_material/asphalt` |
| `leafy_grass` | Charlotte Baglioni | https://polyhaven.com/a/leafy_grass | CC0 | `pbr_material/grass` |
| `gravel_floor` | Jenelle van Heerden, Matterfield | https://polyhaven.com/a/gravel_floor | CC0 | `pbr_material/gravel` |
| `brown_mud` | Rob Tuytel | https://polyhaven.com/a/brown_mud | CC0 | `pbr_material/mud` |
| `coast_sand_01` | Rob Tuytel | https://polyhaven.com/a/coast_sand_01 | CC0 | `pbr_material/sand` |
| `concrete_floor_worn_001` | Dimitrios Savva, Rico Cilliers | https://polyhaven.com/a/concrete_floor_worn_001 | CC0 | `pbr_material/concrete` |
| `cliff_side` | James Ray Cock, Jenelle van Heerden, Dario Barresi | https://polyhaven.com/a/cliff_side | CC0 | `pbr_material/cliff` |
| `aerial_grass_rock` | Rob Tuytel | https://polyhaven.com/a/aerial_grass_rock | CC0 | `pbr_material/scrub` |
| `coast_sand_rocks_02` | Rob Tuytel | https://polyhaven.com/a/coast_sand_rocks_02 | CC0 | `pbr_material/sand_rocks` |
| `concrete_wall_004` | Dario Barresi, Charlotte Baglioni | https://polyhaven.com/a/concrete_wall_004 | CC0 | `pbr_material/wall` |
| `namaqualand_boulder_02` | Greg Zaal, Rico Cilliers | https://polyhaven.com/a/namaqualand_boulder_02 | CC0 | `assets/models/namaqualand_boulder_02` |
| `namaqualand_boulder_03` | Jenelle van Heerden, Dario Barresi | https://polyhaven.com/a/namaqualand_boulder_03 | CC0 | `assets/models/namaqualand_boulder_03` |
| `namaqualand_boulder_04` | Jenelle van Heerden | https://polyhaven.com/a/namaqualand_boulder_04 | CC0 | `assets/models/namaqualand_boulder_04` |
| `shrub_02` | Rico Cilliers | https://polyhaven.com/a/shrub_02 | CC0 | `assets/models/shrub_02` |
| `wild_rooibos_bush` | James Ray Cock, Jenelle van Heerden | https://polyhaven.com/a/wild_rooibos_bush | CC0 | `assets/models/wild_rooibos_bush` |
| `searsia_lucida` | James Ray Cock, Jenelle van Heerden | https://polyhaven.com/a/searsia_lucida | CC0 | `assets/models/searsia_lucida` |
| `grass_medium_01` | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/grass_medium_01 | CC0 | `assets/models/grass_medium_01` |
| `grass_medium_02` | Rico Cilliers | https://polyhaven.com/a/grass_medium_02 | CC0 | `assets/models/grass_medium_02` |
| `island_tree_01` | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/island_tree_01 | CC0 | `assets/models/island_tree_01` |
| `island_tree_02` | Rob Tuytel, Rico Cilliers | https://polyhaven.com/a/island_tree_02 | CC0 | `assets/models/island_tree_02` |

Rocks and plants were reduced for the game with `tools/prepare_props.py`; far trees in `billboard_imposters/` are pictures of the same models.

## Recordings (BigSoundBank)
| What | Source | Files |
|---|---|---|
| Recordings 2371 (screeching tires), 1714 (wind from inside), 1486 (air leak) | https://bigsoundbank.com | `assets/audio/sfx/squeal, wind, blowoff` |

## The cars' engines
| Recording | Author | Link | Licence | Files |
|---|---|---|---|---|
| "Nissan GT-R R35 (2016) w/ Fi EXHAUST Race Version Catback" (sound track) | FiExhaust | https://commons.wikimedia.org/wiki/File:Nissan_GT-R_with_Fi_Exhaust_-_engine_and_exhaust_sound_(YouTube_FC-YlgfD7sc).opus (from https://www.youtube.com/watch?v=FC-YlgfD7sc) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) (credit required) | `assets/audio/engines/gt` |
| "Lamborghini Murcielago LP640 with LOUD Straight Piped Fi Exhaust" (sound track) | FiExhaust | https://commons.wikimedia.org/wiki/File:Lamborghini_Murci%C3%A9lago_with_Fi_Exhaust_-_engine_and_exhaust_sound_(YouTube_iyWtAgi6R-s).opus (from https://www.youtube.com/watch?v=iyWtAgi6R-s) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) (credit required) | `assets/audio/engines/supercar` |
| "Aston Martin Vantage V8 (2019) True Sports Car Sound w/ Valvetronic Fi EXHAUST" (sound track) | FiExhaust | https://commons.wikimedia.org/wiki/File:Aston_Martin_Vantage_with_Fi_Exhaust_-_engine_and_exhaust_sound_(YouTube_jbOMIxGctC8).opus (from https://www.youtube.com/watch?v=jbOMIxGctC8) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) (credit required) | `assets/audio/engines/rally` |
| "2018 Aston Martin Vantage - Hot lap Portimao on board pure sound" (sound track) | L'argus | https://commons.wikimedia.org/wiki/File:Aston_Martin_Vantage_-_engine_and_exhaust_sound_(YouTube_xA18lwtmT54).opus (from https://www.youtube.com/watch?v=xA18lwtmT54) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) (credit required) | `assets/audio/engines/rally` |
| "Mercedes g63 AMG *BRUTAL SOUND* HD" (sound track) | DEXi | https://commons.wikimedia.org/wiki/File:Mercedes-Benz_G63_-_engine_and_exhaust_sound_(YouTube_gQpcuxAI_6U).opus (from https://www.youtube.com/watch?v=gQpcuxAI_6U) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) (credit required) | `assets/audio/engines/offroad` |
| "Mercedes-Benz E 63 AMG (W212) x PP-Performance x Fi Exhaust" (sound track) | FiExhaust | https://commons.wikimedia.org/wiki/File:Mercedes-Benz_E_63_AMG_(W212)_with_Fi_Exhaust_system_-_engine_and_exhaust_sound_(YouTube_pk3EPrMkGRQ).opus (from https://www.youtube.com/watch?v=pk3EPrMkGRQ) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) (credit required) | `assets/audio/engines/offroad` |
| "Mercedes-AMG W463 G63 G Class x Fi EXHAUST Ultra Edition" (sound track) | FiExhaust | https://commons.wikimedia.org/wiki/File:Mercedes-Benz_G_63_AMG_(W463)_with_Fi_Exhaust_-_engine_and_exhaust_sound_(YouTube_mb8DYaIiRr4).opus (from https://www.youtube.com/watch?v=mb8DYaIiRr4) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) (credit required) | `assets/audio/engines/offroad` |

## The motorbikes' engines
| Recording | Author | Link | Licence | Files |
|---|---|---|---|---|
| "It's sunset o'clock - let's rev it! Pure Sound, S1000RR, Sc-Project" (sound track) | Mr. Revhead | https://www.youtube.com/watch?v=pl5E75Eb4ms | CC BY, as stated on YouTube (credit required) | `assets/audio/engines/s1000rr` |
| 578059 | Joe.L85 | https://freesound.org/s/578059/ | CC0 | `assets/audio/engines/s1000rr` |
| "Ninja H2 Dyno, BIG Power Tuning!" (sound track) | Lamb Chop Rides | https://www.youtube.com/watch?v=UyeI1q-yNfw | CC BY, as stated on YouTube (credit required) | `assets/audio/engines/ninja` |
| "Ninja H2 FULL SYSTEM! Installation & Sound Tests" (sound track) | Lamb Chop Rides | https://www.youtube.com/watch?v=Bw434Wjo2oA | CC BY, as stated on YouTube (credit required) | `assets/audio/engines/ninja` |
| "Kawasaki H2R DYNOJET" (sound track) | Dirk Martens | https://www.youtube.com/watch?v=uvQZpOcHa98 | CC BY, as stated on YouTube (credit required) | `assets/audio/engines/ninja` |

The whistle and the chirp of the Ninja's supercharger are made by `tools/build_bike_sfx.py`.

Changes to all engine recordings: cut into short pieces, re-timed to steady engine speeds and joined to loops (`tools/build_recorded_engine.py`). The licences of the cars' recordings are those stated on Wikimedia Commons, where the files still wait for a licence review.

## Wheels on loose ground (freesound.org, all CC0)
| Recording | Author | Link | Files |
|---|---|---|---|
| 97605 Driving a car over a gravel road | cognito perceptu | https://freesound.org/s/97605/ | `assets/audio/sfx/roll_gravel, roll_dirt` |
| 685233 Car driving at fast speed on dirt road | felix.blume | https://freesound.org/s/685233/ | `assets/audio/sfx/roll_dirt, roll_grass, roll_gravel, skid_loose` |
| 251662 Tires on Gravel Road 2 | OBXJohn | https://freesound.org/s/251662/ | `assets/audio/sfx/skid_loose` |

## Weather (freesound.org)
| Recording | Author | Link | Licence | Files |
|---|---|---|---|---|
| 136971 Heavy Rain Loop | DWOBoyle | https://freesound.org/s/136971/ | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/audio/sfx/rain` |
| 578717 Cars drive by on wet street | GregorQuendel | https://freesound.org/s/578717/ | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) (credit required) | `assets/audio/sfx/roll_wet` |
| 874299 Rain on a car roof | gyzhor | https://freesound.org/s/874299/ | CC0 | `assets/audio/sfx/rain_roof` |
| 104320 Desert Simple | Proxima4 | https://freesound.org/s/104320/ | CC0 | `assets/audio/sfx/storm` |

Changes: cut, filtered, evened out in loudness and joined to loops (`tools/build_weather_sound.py`). The wiper sound is our own.

Everything else (the steering wheels and instruments, maps, clouds, surf, other sounds, code) was made for this game. Engine: Godot 4.8 (MIT).
