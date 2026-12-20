# BigSightPack

Bakes the procedural Big Sight world into a streamable asset package and loads it on iPhone without building the scene on the device. TFT, Kokusai-Tenjijo Station, the Yurikamome and Rinkai approaches, the venue and every connecting route are included.

This export is independent of the Mac and web builds. It reads `BigSight/Shared` without changing it and shares no code with `BigSightWeb`.

| Part | Path | Purpose |
| --- | --- | --- |
| Baker | `bake.sh`, `Bake/` | Mac command-line tool that builds the SceneKit scene once and writes the package |
| Loader | `Loader/` | Swift package: manifest, streaming, Metal renderer, navigation, `PackExplorerView` |
| Checker | `Loader/Sources/bspack-check` | Mac tool that validates a package and renders reference views |
| Web viewer | `Web/` | WebGPU viewer in plain JavaScript that streams a package baked with `--web` |
| Example | `Example/` | iOS app that explores the package offline, with a built-in soak test |

## From a clean checkout

Requires a Mac with Xcode 27. Nothing else to install.

```sh
cd BigSightPack
./bake.sh Example/BigSight.bspack           # about 2 min the first time, 25 s afterwards
swift run -c release --package-path Loader bspack-check Example/BigSight.bspack
open Example/BigSightExplorer.xcodeproj     # run the BigSightExplorer scheme on an iPhone
```

`bake.sh [OUTPUT_DIR] [--surface-texture 4096] [--sign-texture 512] [--shadow-texel 0.3] [--mid-feature 10] [--sharp-loss 2] [--web]` compiles `BigSight/Shared/*.swift` together with `Bake/*.swift`, builds the scene, and writes the package. The compiled baker is cached in `build/bake` and rebuilt when any source changes. The default output is `build/BigSight.bspack`. Two bakes of the same sources give byte-identical packages.

## Adding the package to your own app

1. Bake, then drag `BigSight.bspack` into the Xcode project as a **folder reference** (blue folder) in the app target.
2. Add the local Swift package `BigSightPack/Loader` and link the `BigSightPack` library.
3. Open the package, show the view and spawn at an entrance:

```swift
import BigSightPack

let url = Bundle.main.url(forResource: "BigSight", withExtension: "bspack")!
let pack = try Pack(url: url)

var configuration = PackConfiguration()
configuration.memoryBudget = 416 << 20

let view = try PackExplorerView(pack: pack, configuration: configuration)
let session = view.session
session.teleport(to: pack.entrances[0])

session.input.move = SIMD2(0, 1)                        // walk; drive from a joystick
session.input.yaw += 0.1                                // look
session.liftDirection = 1                               // ride the lift you are standing in
_ = session.walk(to: pack.spawn(named: "West Atrium")!) // plan and follow a route
session.follow(pack.manifest.navigation.routes[0])      // follow a baked route
session.setLayer("East 1–2 partition", shown: true)     // close an operable wall
```

`PackExplorerView` is an `MTKView` that updates the session each frame, streams tiles around the walker and responds to memory warnings. Everything runs offline from the bundle. For a custom renderer, use `PackStreamer`, `PackNavigation` and the manifest directly.

## Package format

A `.bspack` is a directory. Version 4, `format` = `bigsight.pack`.

| File | Contents |
| --- | --- |
| `manifest.json` | Everything below, plus statistics and the list of bake losses |
| `tiles/*.bstile` | Static geometry, one file per tier, location, floor and grid cell |
| `shared.bstile` | Meshes drawn many times (trees, repeated fittings), stored once |
| `movables.bstile` | Lift cars, landing doors, sliding doors, gates, escalator and moving walk treads, and the plaza display slides |
| `shadow.bin` | Sun shadow map: 16-bit heights seen from the sun, LZFSE |
| `textures/<hash>.ktx` | KTX 1.1, sRGB ASTC, full mip chain, deduplicated by content |
| `navigation.bin` | Collision solids, lifts and conveyors for the whole site |

### Conventions

- Units are metres. Right-handed, +Y up, +X east, +Z south.
- Yaw is radians about +Y; zero faces −Z (north), positive turns towards −X (west).
- Front faces wind counter-clockwise. UV origin is top-left. Colours are sRGB with straight alpha; the renderer blends premultiplied, as SceneKit does.
- All positions are world positions; tiles carry no transform.

### Manifest

- `coordinates`, `bounds`, `environment` (sun, fog, the sky panorama, the lighting probe, light strengths, camera `exposure`, `bloom` threshold and intensity, `shadowDistance`, and the shadow map with its world-to-map matrix).
- `tiers`: cell size, minimum feature size, load and unload radius.
- `locations`: id, name, bounds and floor bands (`label`, `minY`, `maxY`).
- `materials`: colour, texture index, UV transform, blend mode, culling, depth write, emission, metalness, roughness, an optional `scroll` rate for handrails and an optional `belt` (step pitch and speed) for treads. `shadow` is false for surfaces the sun passes through, `glow` marks emission taken from the diffuse texture, `multiply` is a second texture with its own UV transform (and `multiplyHidden`, the one used while `multiplyLayer` is hidden), `physical` marks physically based surfaces and `fade` is a node's opacity.
- `textures`: file, size, mip count, format, bytes.
- `tiles`: id, file, tier, location, floor, optional layer, bounds, triangle count, file and resident bytes, and the materials, textures and shared meshes the tile depends on.
- `shaders`: the Mac build's SceneKit surface and fragment shader modifiers as Metal text, with their argument values, referenced by each material's `shader`.
- `sharedMeshes`, `movables` (kinds `liftCar`, `liftDoor`, `proximity`, `belt`, `slide`), `layers` (each with the navigation `barriers` it raises while shown) and `clocks` (material and time zones of each world clock row).
- `spawnPoints`: name, position, yaw, floor, location, and whether it is an entrance.
- `areas`: named outlines with floor labels, for "where am I".
- `navigation`: file, grid size, lifts (stops, car size, doors), `connections` (stairs, escalators, lifts, moving walks, teleports with both ends) and baked `routes`.

### Tile file

Little-endian. A 24-byte header (`BSTL`, version, chunk count, instance-group count, payload bytes, vertex bytes), then 44-byte chunk records (material, vertex and index ranges, bounds), then 36-byte instance-group records (shared mesh, matrix range, bounds), then one LZFSE payload holding vertices, indices and instance matrices. The payload decompresses straight into a single Metal buffer.

A vertex is 24 bytes: `float32` position, signed-normalised `int8` normal, `float32` UV. Indices are `uint16`; a chunk never exceeds 65,535 vertices.

### How the scene is split

- **Location and floor**: Station, TFT, Conference Tower, West, South and East Halls, and the site with its connecting routes. Each is cut into floor bands, so other floors of a building load later and evict sooner.
- **Level of detail**: additive tiers chosen by the size of each connected piece of geometry. `far` (pieces of 24 m and up, 256 m cells) is always resident and gives the whole skyline. `mid` (pieces of 10 m and up, plus lettering, planting and joined runs such as railings and cladding, 64 m cells) is resident across the whole site too. `near` (everything else, 32 m cells) loads within 205 m, so furniture and signs are in view as far as the buildings around them. Nothing is drawn twice and no geometry is simplified, so there is no popping between versions of a mesh. Identical vertices are stored once per tile.
- **Deduplication**: materials are merged by value, textures by content hash, and geometry used four or more times is stored once and instanced.
- **Textures**: repeating surfaces are ASTC at up to 4096 px. Each is tried at 8×8 and decoded again; if the result differs from the source by more than `--sharp-loss` (2 of 255, root mean square), as patterned floors do, it is stored at 4×4. Signs and posters are ASTC 4×4 at up to 512 px so text stays readable. Every texture has mipmaps.
- **Movables**: lift cars and doors are separate from static geometry and are driven by the navigation state, or by distance for automatic doors and gates. Treads keep their flight's run and rise in each vertex and are placed by the vertex shader, so steps travel, stay level and tuck in at the combs as on the Mac. The plaza display shows one slide part every 15 s.
- **Layers**: parts the Mac build can show or hide are optional tiles: the four East partitions, the South A+B partition, the West passage shutters, the Galleria event posters, and the Galleria roof shades, which start shown and swap the light pattern on the aisle floor when hidden. `PackSession.setLayer(_:shown:)` shows or hides one and raises or parks its collision barriers. Like the Mac build, it refuses to close a wall on the walker. `PackConfiguration.enabledLayers` adds to the layers shown at the start.

### Navigation

Collision is baked from the same solids the Mac build walks on and is loaded whole (0.5 MB), so stairs, escalators, lifts and teleports keep working across tile boundaries. `PackNavigation` gives ground height, collision resolution, conveyor motion and lift simulation. `route(from:to:)` plans across floors, using lifts and escalators. Six routes are baked and walked by the checker, including Station to venue and Venue to TFT.

## Streaming and memory

`PackStreamer` ranks tiles by distance over load radius, counting other floors as 2.5 times farther. It loads in that order on background queues (two at a time by default), uploads each tile as one buffer, and evicts the lowest-ranked tiles when the budget is exceeded. Textures are reference-counted and freed with their last tile. A memory warning shrinks the working budget to 70% (down to 40% after repeated warnings) and releases the buffers immediately; `purge()` drops everything but the base.

| Setting | Default | Meaning |
| --- | --- | --- |
| `memoryBudget` | 416 MB | Resident tile geometry plus textures |
| `maxConcurrentLoads` | 2 | Tiles decoding at once |
| `radiusScale` | 1 | Scales mid and near radii |
| `skippedTextureLevels` | 0 | Drops top mip levels on large textures |
| `propDistance` | 1200 m | Draw distance for instanced props |

### Baseline device and budget

The baseline is **iPhone SE (3rd generation)**: 4 GB of memory, A15, the smallest memory of the phones that can run the current iOS. The budget:

| | Budget |
| --- | --- |
| Streamed assets (`memoryBudget`) | 416 MB |
| Whole-app footprint | 512 MB, far below the foreground limit on a 4 GB phone |
| Frame time | 16.7 ms at the median |

### Measurements

**No physical iPhone was available for this pass**, so the numbers below come from the iPhone SE (3rd generation) *simulator* on an Apple Silicon Mac. Memory figures carry over reasonably well; cold start, load times and frame times do not, and must be re-measured on the real phone with the same `-soak YES` run before the budget is treated as proven.

| | Result |
| --- | --- |
| Device | iPhone SE (3rd generation) simulator, iOS 27.3 |
| Package size | 265 MB (118 MB tiles, 141 MB textures, 3.4 MB shadow map, 0.5 MB navigation) |
| Source scene | 9.59 M triangles in 3,123 tiles, 1,022 textures, 1,206 materials, 177 surface shaders |
| Cold start to a complete view | 1.8 to 3.0 s over five runs |
| Peak resident assets | 400 MB of the 416 MB budget, including the 37 MB shadow map |
| Peak app footprint | 501 to 511 MB over four runs, of the 512 MB target |
| Footprint after each of 10 rounds of jumps | 394 to 405 MB, level from round 4 |
| Jump to a complete view | 0.02 to 0.12 s |
| Frame time while walking and jumping | 16.7 ms median, 17.2 to 18.4 ms at the 95th percentile (display-capped), and 20 to 32 ms on the first jump into the West Atrium while its shaders compile |
| Station to venue walk, 596 m | 112 s, 0.05 s with any tile outstanding |
| Tile loads, evictions, failures | 15,508 loads, 14,096 evictions, 0 failures |
| Memory warnings, terminations | None |
| Whole-site profile, chosen by the app when launched with `-available 2048` | 530 MB of assets, 662 MB footprint, level across all rounds; jumps complete with no tile outstanding; 18.6 to 19.3 ms at the 95th percentile |

The soak walks Station to venue (four height bands) and Entrance to West 4F, then makes ten rounds of jumps between TFT East Atrium, East 7 · 8 Link Space, West Atrium and East Galleria. `bspack-check` additionally confirms on the Mac that every spawn point has floor geometry under it, so no jump lands on a missing floor.

## Checks

`bspack-check PACK [--budget MB] [--poses POSES_JSON] [--render OUT_DIR NAME ...]` verifies that every file and reference resolves, that all three required locations have geometry, that every spawn point stands on walkable ground with floor geometry under it, that each baked route can be walked end to end by the run-time walker (stairs, escalators and lifts included), that repeated jumps between distant areas return to exactly the same resident bytes, that the budget holds, that a purge releases everything, that every partition and shutter barrier blocks only while its layer is shown and never closes on the walker, that treads are present, and that every surface shader compiles. `--render` (with `--layers` to show every layer, `--hide=LAYER`, `--time=SECONDS` for the animation clock, `--size=WxH` and `--baked-shadows` before the names that follow) draws views with the loader, using the same camera poses as `Checks/preview.py` so they can be laid beside frames from the Mac build.

The example app has a button for partitions, shutters and the roof shades beside "Go to", and `-place "East Hall 1"` starts at a named place. It also runs the on-device version of these checks: launch with `-soak YES` (optionally `-rounds N`, `-budget MB`, `-radius SCALE`, or `-available MB` to stand in for the memory the phone reports). It times the cold start, walks Station to venue and Entrance to West 4F, then jumps repeatedly between TFT East Atrium, East 7 · 8 Link Space, West Atrium and East Galleria, and writes `Documents/soak.json` with footprint, frame times and load counts for each step.

## Lighting

The loader does not use SceneKit, so its look is rebuilt from baked data:

- **Sky**: the Mac build's panorama, clouds included, is baked as a texture and drawn behind the scene.
- **Sun shadows**: within 40 m of the viewer the loader draws a 2048 px shadow map each frame from everything that casts on the Mac, moving parts included, so nearby edges are about 4 cm sharp and a closed gate or partition blocks the sun. Beyond that it uses a 0.3 m height map baked from the static scene (5826 × 3348, 37 MB resident, 3.4 MB on disk), joined by a second live map of only the moving parts and layers out to the Mac's 420 m shadow distance, where shadows end as they do there. Each surface carries the Mac node's `castsShadow` flag. Translucent surfaces cast, as in SceneKit. The two live maps take 16 MB; `PackRenderer.liveShadows = false` falls back to the baked map alone.
- **Ambient light and reflections**: the Mac build lights surfaces from a separate pale lighting environment, not from the visible sky. That probe is baked as a small texture. Its coarsest rows give the ambient light for each surface direction, and every surface reflects it through the usual split-sum response for its metalness and roughness, with a GGX sun highlight. `environment.sunStrength`, `ambientStrength` and `shadowFloor` come from the Mac scene's sun intensity, lighting environment intensity and shadow colour.
- **Exposure and bloom**: the scene is drawn in high dynamic range, then scaled by the Mac camera's exposure (sky and unlit surfaces included) and bloomed with its threshold and intensity.
- **Transparency**: blending follows SceneKit's rules, checked against it: output is premultiplied, highlights and glow on physically based surfaces are not dimmed by opacity, and a physically based surface ignores `transparency` unless its colour, texture or shader makes it translucent. The entrance canopy is solid for that reason.
- **Emission and multiply textures**: emission from a texture and the Galleria deck's shade masks are kept, and the masks feed the shaders that read them.
- **Surface shaders**: the Mac build shapes most of its interiors with SceneKit shader modifiers (window light on floors, warm bounce, stone grain, blown-out glazing). The baker keeps all 177 as text and the loader runs them unchanged inside its own fragment shader, behind small stand-ins for SceneKit's `_surface`, `scn_frame`, `scn_node` and `_output`. They compile in the background the first time a material is seen, so a material draws plain for a moment; call `PackRenderer.prepareShaders()` to compile them all up front (about 12 s on a Mac).
- **Motion**: escalator and moving walk treads travel at belt speed, handrails scroll with them, the plaza display rotates its programme, and the 6F world clocks are drawn on the device each minute.

## How close it is to the Mac build

`bspack-check --render` draws the Mac build's reference poses with the loader. Against the Mac frames the mean absolute difference per channel is:

| View | Difference |
| --- | --- |
| Tower from the station approach | 1.9% |
| Tower elevation | 1.4% |
| West Atrium | 1.6% |
| East Galleria | 2.6% |
| Parking garage | 1.1% |

Everything the Mac build can do in the scene works here: escalators, moving walks, lifts, automatic doors, gates, teleports, partitions, shutters, event posters, roof shades, the plaza display and the world clocks.

What still differs:

- The package holds every piece of the scene. `PackConfiguration.fitted(toAvailable: PackMemory.available)`, which the example uses, keeps the whole site resident when the process has 1.2 GB or more available, and then nothing is distance-limited. Below that the streaming profile applies: loose pieces under 10 m, such as furniture and single signs, are drawn within 205 m, where a 1 m object is about three pixels wide on the baseline phone, and everything larger, with lettering, planting, railings, cladding and instanced props, is drawn across the whole site.
- Lighting is a reimplementation of SceneKit's, not SceneKit, which is where the 1 to 3% above comes from.
- The Mac app's own interface (minimap and key hints) is not part of the package.

## Web viewer

`Web/` draws the same package in a browser with WebGPU. It has no build step and no run-time dependencies: the page loads the JavaScript modules as they are.

```sh
./bake.sh build/Web.bspack --web            # the package, in the form browsers can read
cd Web
node serve.mjs ../build/Web.bspack          # http://localhost:8790
npm install && node check.mjs ../build/Web.bspack   # optional: the checks below, under Dawn for Node
```

`--web` changes three things and nothing else, so the Swift loader and `bspack-check` read a web package too:

- Tile, navigation and shadow payloads use raw DEFLATE, which browsers decode natively, instead of LZFSE. The manifest says `"compression": "deflate"`.
- Textures encoded 8×8 are kept to sizes that are whole blocks, as WebGPU requires. Five textures become 4×4.
- `textures-bc/` holds every texture again as BC1, or BC3 with alpha, for desktop GPUs that cannot decode ASTC. The manifest names the folder in `fallbackTextures`, and each texture carries `fallbackBytes`. A browser downloads only one of the two sets.

A web package is 371 MB (111 MB tiles, 157 MB ASTC textures, 96 MB BC textures) in about 5,200 files. Serve the folder from any static host at `pack/` beside the page, or pass `?pack=URL`. `?place=NAME` starts at a named place and `?budget=MB` changes the 416 MB asset budget.

| File | Role |
| --- | --- |
| `pack.js` | Manifest, tile and KTX readers, texture cache and the streamer, ported from `Streamer.swift` |
| `renderer.js`, `shaders.js` | The Metal renderer in WebGPU and WGSL: live and baked shadows, split-sum lighting, exposure, bloom, transparency rules |
| `translate.js` | Translates the 177 surface shaders from the Metal dialect in the manifest to WGSL when each is first seen |
| `navigation.js`, `session.js` | Walking, collision, conveyors, lifts, layers and barriers, ported from `Navigation.swift` and `Session.swift` |
| `app.js`, `index.html` | The page: a place list, the partitions, shutters and shades menu, fly, lift buttons, keyboard, mouse and touch |

Controls: WASD or the arrow keys move and turn, Shift runs, Space jumps, F toggles flying, Q and E change height while flying, and dragging looks around. On a touch screen the left half is a movement stick and the right half looks around.

`node check.mjs PACK [--poses POSES_JSON] [--bc] [--render OUT_DIR NAME ...]` runs the viewer's own modules under Dawn: every surface shader translates and compiles, buffer offsets meet WebGPU's alignment rules, the walker stands and walks, no validation error is reported, and named views render to PNG. `--bc` uses the BC textures.

Mean absolute difference on the five reference views:

| View | WebGPU against the Metal renderer | WebGPU against the Mac build | With BC textures against the Mac build |
| --- | --- | --- | --- |
| Station from the tower | 0.15% | 1.8% | 1.8% |
| Tower elevation | 0.16% | 1.4% | 1.5% |
| West Atrium | 0.24% | 1.5% | 1.7% |
| East Galleria | 0.20% | 2.6% | 2.7% |
| Parking garage | 0.15% | 1.0% | 1.3% |

The page was driven in headless Chrome 160 with WebGPU on an Apple Silicon Mac: it loads, holds 60 frames a second in the Entrance Hall, West Atrium and TFT East Atrium, and walking, looking, the place list, the layers menu and touch input work. It has not been run in Safari, on a phone, or on a GPU without ASTC outside Dawn. The iPhone simulator's Safari reports no WebGPU adapter, so it cannot stand in for a phone.

What the web viewer does not have that the Swift loader does:

- Route planning and guided walks (`Route.swift` is not ported). Places are reached by jumping or walking.
- Memory-warning handling. Browsers do not report memory pressure, so only the fixed budget applies.
- The wall clocks use the browser's fonts, and are left at their baked face under Dawn, which has no canvas.
- BC1 and BC3 are coarser than ASTC, so GPUs on the fallback see slightly softer textures.

## Reusing the web exporter

`BigSightWeb/main.swift` and `pack.mjs` were evaluated and not reused. The web exporter patches the shared sources with `sed` and `awk` to capture meshes as they are made, which ties it to the current code layout, and its output targets glTF-style buffers for Three.js. This baker instead builds the unmodified scene and walks the finished node tree, so it follows changes to `BigSight/Shared` without edits. The idea of 64 m spatial tiles with a finer detail level did carry over and became the tiers above.
