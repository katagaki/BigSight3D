# Tokyo Big Sight Explorer

Procedural 3D walkthrough of Tokyo Big Sight and its surrounding approaches.

- `BigSight/` — Native macOS SceneKit app (`BigSight.xcodeproj`), shared geometry (`Shared/`), and [verification suite](BigSight/Checks/README.md).
- `BigSightPack/` — Asset baker (`bake.sh`), Swift/Metal streaming loader (`Loader/`), validator (`bspack-check`), iOS app (`Example/`), and WebGPU viewer (`Web/`).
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
npm run build     # validate bundle for Cloudflare Workers
npm run deploy    # deploy to Cloudflare (review wrangler.jsonc first)
```

To refresh the exported model (macOS + Xcode), sync `BigSight/Shared` into `BigSightWeb/snapshot/` and run `npm run export && npm run build`.

## Data & Licenses

Shop and transit operator names, logos and trademarks belong to their respective owners. The repository ships procedural approximations. For local builds and exports, place optional transparent PNGs such as `familymart.png` and `twr-rinkai.png` in the gitignored `BigSight/Shared/Resources/Logos/` folder or set `BIGSIGHT_LOGOS_DIR` to their directory. Missing images fall back automatically. Set `BIGSIGHT_PROCEDURAL_LOGOS=1` when rebuilding shared packs and web data to exclude local artwork.

Storefronts approximate real tenants. The TFT model shows a selection of second-floor shops. Menus and layouts are illustrative. Map data is derived from OpenStreetMap (ODbL) and MLIT Project PLATEAU Koto-ku 2023 (see `BigSight/Shared/Resources/context.json`). Three.js and Carbon icon licenses live in `BigSightWeb/public/`.
