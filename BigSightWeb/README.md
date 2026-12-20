# Tokyo Big Sight Explorer

This standalone snapshot uses Three.js and WebGL 2. It needs a touchscreen or keyboard, a browser with gzip DecompressionStream support and an HTTP server. Only public/ goes to Cloudflare. All assets are local. The site has no server code, external APIs or database.

## Run and deploy

Use Node 24 or newer and npm in this directory. The exported map is included.

    npm ci
    npm run dev

Open http://localhost:8787. In a second terminal, run the browser smoke test against that server with the following commands.

    npx playwright install chromium
    npm test

The screenshots go in raw/. For a deployment check and then a live deployment to your own Cloudflare account, use the following commands. Review the Worker name in wrangler.jsonc before publishing. Deploying to an existing name updates that Worker.

    npm run build
    npx wrangler deploy --dry-run
    npx wrangler login
    npm run deploy

For Workers Builds, set this folder as the project root, use npm run build and deploy with npx wrangler deploy. Include public/ in source control. Do not configure a separate Worker entry point. Keep .bin files as opaque bytes. They contain application-level gzip streams which the viewer decompresses. The build checks the free plan file count and per-file limit.

## Explore

On touchscreens, drag the left joystick to move. Swipe the scene with another finger to look around. The double chevron toggles faster movement. Tap Walk to enter flight mode and hold the up or down arrow to change altitude. Tap the question mark to reopen these tips.

WASD moves, Shift speeds up, drag or use arrow keys to look around. F switches between walking and flying. Q and E change flight altitude. R returns to the selected destination. The selector jumps directly to 307 viewpoints, including the TFT East Atrium, West halls, Skybridge and Rinkai Line platform. The map follows the site grid. The compass points north. In Walk mode the R03 concourse map shows exits C, B and A and the route toward Tokyo Big Sight. On B1 the strip shows your position along the whole platform. The lift distance measures separation along the platform. Yellow dots mark stairs and escalators. A turquoise square marks the lift.

At the Rinkai gates the blue no-entry flaps swing back as you approach and close when you leave. The historical lane indicators remain visible and all 13 passages are walkable.

In Walk mode, the six Rinkai escalator lanes carry standing riders at 0.75 m/s horizontally. The two central banks have opposing lanes. The single lanes beside the stairs run up to the gates. The Rinkai and Yagura lifts work in Walk mode. Approach the landing, wait for the door to open and stand inside for one second. At Yagura, exit through the opposite door. On B1 the turquoise marker shows the lift and yellow markers show the stairs and escalators.

Run `node rinkai-test.mjs` with Chromium installed to check the station and deck routes without a local server. The check walks both the open square and covered route in both directions, follows the curb strip between three bus boarding areas, checks the nine trees beside the open walk, walks all thirteen ticket gates and checks the four platform ticket gate signs, escalator lane directions, step speed, standing ride, stairs, step-free round trip, platform edges and both station maps.

## Refresh the model

The frozen Swift sources under snapshot/ are independent of the native project. To update, copy the desired version of its Shared folder into snapshot/ and confirm the insertion point in export.sh still exists. On a Mac with Xcode and a graphical session, run npm run export and npm run build. The exporter generates temporary Swift files and raw geometry under raw/. The packer writes 64 m tiles with separate fine detail and a global layer for large spans. Recheck views and limits after each refresh. Older unreferenced assets can be avoided by exporting into an empty public/data folder. Update public/context.json from snapshot/Resources/context.json when the context changes.

This is an unofficial walkthrough. The promenade uses the native tree meshes and placements, streamed in one shared file and drawn in batches. Native lighting, planting elsewhere, animated doors, moving escalators and elevator controls are not reproduced in full. Collision and floor selection are approximate. Fly or reset if stuck. The map is not for safety or accessibility decisions.

Surrounding geographic data © OpenStreetMap contributors, ODbL. See https://www.openstreetmap.org/copyright and the included public/context.json. Three.js license is in public/three-license.txt.

Use the map and keyboard buttons to toggle the minimap and shortcut bar. Run `node layout-test.mjs` against the local server to check responsive controls. Run `node touch-test.mjs` to test touch input in mobile Chromium emulation. The UI uses system fonts. Carbon icons and their license are served locally in public/ui/.
