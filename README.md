# Tokyo Big Sight Explorer

Procedural 3D walkthrough of Tokyo Big Sight and its surrounding approaches.

- `BigSight/` — Native macOS SceneKit app (`BigSight.xcodeproj`), shared geometry (`Shared/`), and [verification suite](BigSight/Checks/README.md).
- `BigSightPack/` — Asset baker (`bake.sh`), Swift/Metal streaming loader (`Loader/`), validator (`bspack-check`), iOS app (`Example/`), and WebGPU viewer (`Web/`).
- `BigSightEvent/` — Swift package with the Comiket 109 simulation and its Metal renderer, used by the macOS and iOS apps.
- `BigSightWeb/` — Standalone Three.js / WebGL 2 viewer (`public/`).

## macOS App

Requires macOS with Xcode and Metal. Open `BigSight/BigSight.xcodeproj` or run checks from `BigSight/`:

```sh
./Checks/run.sh                              # geometry, route, and render checks -> ../Verification
./Checks/milestone.sh                        # keyboard, regression, and signed Release build
python3 Checks/preview.py [camera ...]       # incremental preview renders
python3 Checks/preview.py --affected --watch # re-render affected views on edit
```

## Asset Pack (iOS & WebGPU)

Requires macOS with Xcode. Run from `BigSightPack/`:

```sh
./bake.sh Example/BigSight.bspack
swift run -c release --package-path Loader bspack-check Example/BigSight.bspack
open Example/BigSightExplorer.xcodeproj
```

WebGPU viewer:

```sh
./bake.sh build/Web.bspack --web
node Web/serve.mjs build/Web.bspack          # http://localhost:8790
```

## Web Viewer (Three.js)

Requires Node 24+. Run from `BigSightWeb/`:

```sh
npm ci
npm run dev       # http://localhost:8787
npm test          # Playwright smoke test (`npx playwright install chromium` first)
node rinkai-test.mjs  # station and deck walkthrough in Chromium, no server required
node grounds-test.mjs # day schedules, booths, pedestrian clearances and traffic signals
npm run build     # validate bundle for Cloudflare Workers
npm run deploy    # deploy to Cloudflare (review wrangler.jsonc first)
```

The viewer opens in Japanese or English to match the browser. The button at the top right switches language and remembers the choice. Japanese text lives in `BigSightWeb/japanese.mjs`. Run `node locale-test.mjs` after adding text or a location.

To refresh the exported model (macOS + Xcode), sync `BigSight/Shared` into `BigSightWeb/snapshot/` and run `npm run export && npm run build`.

## Comiket 109

The simulation runs in the web viewer and in both apps:

- **Web viewer** — Select **C109**. The speed and **Cameras** buttons appear beside it.
- **iOS app** — Tap **C109** in Big Sight on iPhone or iPad. The speed and camera buttons appear beside it.
- **macOS app** — Choose **Comiket > Comiket 109…** (⌘E). The same menu holds **Clock Speed**, **Fixed Cameras** (⌘] and ⌘[) and **Exit Event**.

Open **Comiket Areas** for the waiting lot, corporate halls, food vans and photo spots. **Around Big Sight** takes you to the station, parks, waterfront and arena. Both groups are in the web location selector, **Go to** on iPhone and iPad, and **Go** on Mac. Press **M** on Mac to enlarge the map.

Choose December 29, 30 or 31, a ticket, arrival time and entrance. Start at the waiting area or skip directly to a table. The East parking lot has no cars while the event is on. Reopen **C109** to advance through that circle’s queue, change tables or exit. The clock runs in real time, so walking and waiting take as long as they should. At 5× or 10× the clock and queues speed up but people keep walking at normal pace. The dialog pauses the clock. Walking and flying remain available, and jumps between locations take no simulated time.

For the corporate exhibits, jump to **West Hall 4** or **South Hall 3**. The [C109 corporate booth map](https://www.comiket.co.jp/info-a/C109/C109kigyou/C109_Kigyou_Booth_Pamphlet.pdf#page=10) supplies 127 numbered plots across West 3–4 and South 3–4. Exhibits open at 10:30 and close at 17:00 on days 1 and 2 and 16:00 on day 3. Signs use booth numbers and categories. The stands, prices, book covers and individual shoppers are illustrative.

At lunchtime try **East 2 Loading Yard** for food vans or **East 8 Photo Area** for photographers and costumed visitors. **East 7 Antenna Area**, **West 4B Truck Yard** and **Restaurant Avenue Garden** also have event stops. [Food locations and hours](https://www.comiket.co.jp/info-a/C109/C109Food.html) change through the day. The East parking vans leave at 11:00. Day 3 adds New Year’s Eve soba from 13:30. East 4–6 are closed for C109.

Outside the venue, follow the station crowds to the East crossing or take the bridge towards **Aomi Bridge Landing** and **Toyota Arena Tokyo**. **Ariake East Quay** looks over the port. **Tokyo Rinkai Disaster Prevention Park** and **Sona Area Tokyo** lead to the park promenade and visitor centre. The surrounding district is modelled as exterior scenery. The [park map](https://www.tokyorinkai-koen.jp/map/) and [arena map](https://www.toyota-arena-tokyo.jp/about-the-arena/arena-map/) inform the landmarks.

The CiRCLES C109 catalogue maps provide the numbered table positions for East 1–3, East 7, West 1–2 and South 1–2. The three dates have 5,601, 5,549 and 5,513 tables respectively. The CiRCLES text catalogue matches 33,014 Web Catalog IDs to a/b spaces across the three days. Each day has 52 additional numbered map positions without matching catalogue entries. These are excluded from circle selection. Tables are 1.80 × 0.45 × 0.70 m and sit flush within each row. Rows shift or split where a wall or pillar in the venue model would cross them.

- The [C109 admission guide, pages 18–19](https://www.comiket.co.jp/info-a/C109/C109CtlgNotes.pdf#page=18) supplies opening times, waiting areas and routing. Early entry starts at 10:30, morning at 11:00 and afternoon around 12:30. Afternoon and arrivals from noon use West/South. Early West/South collects wristbands on the plaza from 08:00 and then waits on the roof. The [event schedule](https://www.comiket.co.jp/info-a/C109/C109Info.html) sets the circle closing time at 16:00.
- Block plates follow the printed map labels. The model uses [reported island-end signage](https://detail.chiebukuro.yahoo.co.jp/qa/question_detail/q11177714861) and [queue-tail signs](https://he-wrote-sth.hatenablog.com/entry/comike). Heights, individual sign positions and the fit to the 3D building are approximate.
- **Join line** is the time you reach the queue. Winter is the default. **Season** switches clothing and the admission model to summer while retaining C109 maps and ticket rules. The estimator indicates sample count and extrapolation. See [historical inputs and assumptions](BigSightWeb/queue-history.md).
- **Hall crowd** defaults to Packed. Choose Photo baseline to remove the extra density. Walking slows near other visitors. Fly mode remains unrestricted.
- **Table rows** shows estimated visitors per ten tables, including visible queues. Cross aisles have additional foot traffic between blocks. The [C108 photo samples](BigSightWeb/queue-history.md#hall-crowd-estimates) cover East 2, East 7 and South 2. West uses a pooled fallback. These summer snapshots provide a rough scale for the winter layout.
- **Circle wait** models a/b spaces separately. Import aggregate interest with a local CSV headed `wcid,count`. Missing counts use a simulated popularity: a few wall circles draw hundreds of people, row ends draw more than mid-row tables, and most tables have no line. Popular circles sell out and some sellers pack up early. The two historical examples apply a fixed duration to the selected table. Neither predicts a specific circle's sales. Travel is instant and visible queues stop at obstacles.

Reopen **C109** after visiting a table to inspect an independent visitor. **Next visitor** switches shoppers and **Locate visitor** jumps to the selected shopper and marks them. The inspection panel shows the destination, queue position and bags.

Visitors enter and leave through the doorways listed in `BigSightWeb/doors.mjs`. Jumping to another hall or time fills it immediately. From then on, new arrivals walk in, served customers rejoin the crowd, and the circle halls start to empty at 16:00. The upper exhibition floors keep their own closing hours. `BigSightWeb/concourse.mjs` moves people between the station side, the halls and the Connecting Bridge along the venue's escalators. Lines for popular wall circles continue outside through the hall shutters. `BigSightWeb/lot.mjs`, `BigSightWeb/promenade.mjs` and `BigSightWeb/rooftop.mjs` lay out the East, morning West, afternoon and early West waiting lines. You start at the tail of the line for your ticket and arrival time. **Cameras** switches to eight [fixed views](BigSightWeb/queue-history.md#fixed-cameras) over the lines, including the hotel rooms attendees film them from.

`BigSightEvent/Sources/BigSightEvent/` ports these modules to Swift with the same numbers, so change both together. Each app passes its own model to `EventVenue`, calls `EventSession` every frame and draws the snapshot with `EventRenderer`. Run `swift test --package-path BigSightEvent` after a change.

Both versions read the booth plots, walking paths, road lanes and artwork from [the event resources](BigSightEvent/Sources/BigSightEvent/Resources). To regenerate the 24 covers, run `swift BigSightEvent/Artwork/Prints.swift BigSightEvent/Sources/BigSightEvent/Resources/prints.png` from the repository root, then run `npm run export` in `BigSightWeb`. The [registration guide](BigSight/Checks/README.md#station-skyline-ariake-frontier-and-plateau-context) covers the district and vehicle lanes.

Run `node visitor-test.mjs` for trips, queues and seasonal clearance. Run `node event-test.mjs` in `BigSightWeb` with the dev server running. To regenerate the derived layout using NumPy and OpenCV, run `python3 extract-c109.py /path/to/copy-of-webcatalog109Image1.db`. The extractor reads only LWMP maps from the copied database. It matches printed numbers against East 1–3 and uses manually transcribed block labels. Run `python3 extract-spaces.py /path/to/copy-of-webcatalog109.db` after changing the layout to regenerate the aligned catalogue IDs. Copy `c109.json` and `spaces.json` into `BigSightEvent/Sources/BigSightEvent/Resources/` afterwards. No names, contact details, account favorites or aggregate counts are bundled.

## Data & Licenses

Shop and transit operator names, logos and trademarks belong to their respective owners. The repository ships procedural approximations. For local builds and exports, place optional transparent PNGs such as `familymart.png` and `twr-rinkai.png` in the gitignored `BigSight/Shared/Resources/Logos/` folder or set `BIGSIGHT_LOGOS_DIR` to their directory. Missing images fall back automatically. Set `BIGSIGHT_PROCEDURAL_LOGOS=1` when rebuilding shared packs and web data to exclude local artwork.

Storefronts approximate real tenants. TFT shops follow the operator’s floor map. Menus and layouts are illustrative. Map data is derived from OpenStreetMap (ODbL) and MLIT Project PLATEAU Koto-ku 2023 (see `BigSight/Shared/Resources/context.json`). Three.js and Carbon icon licenses live in `BigSightWeb/public/`.
