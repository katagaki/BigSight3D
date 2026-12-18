# Big Sight builds

Pull requests, pushes to main, v-prefixed tags and manual runs build both ZIPs. Download the mac and web artifacts in Actions. Extract BigSight.app.zip on macOS. Serve the contents of BigSightWeb.zip at the root of a static HTTP site, preserving the binary files unchanged. The workflow publishes both ZIPs to a GitHub release on a version tag push. Manual runs build and test only.

Both macOS jobs select Xcode 27.3 on the xcode-27 runner. Every run exports the current BigSight/Shared sources and context on macOS in an empty directory. Linux replaces the checked-in model with this export before building the SPA. The export is an intermediate artifact and never writes back to Git. For a local snapshot refresh follow BigSightWeb/README.md. The Mac job runs the geometry, route and keyboard checks. GPU image comparisons remain local.

## Optional repository secrets

Without Apple credentials the Mac build uses ad-hoc signing. Gatekeeper may block downloaded apps. To sign and notarize version tags, configure all five secrets together.

- APPLE_P12_BASE64 contains a base64-encoded Developer ID Application certificate with its private key.
- APPLE_P12_PASSWORD unlocks the PKCS#12 file.
- APPLE_KEY_BASE64 contains a base64-encoded App Store Connect team API private key (.p8) with notarization access.
- APPLE_KEY_ID and APPLE_ISSUER_ID identify that key and issuer.

Set CLOUDFLARE_ACCOUNT_ID and CLOUDFLARE_API_TOKEN to enable deployment of the tested web archive on successful main pushes. Scope the token to Workers Scripts Edit on the target account. Confirm the Worker name in BigSightWeb/wrangler.jsonc and disable any duplicate Workers Builds integration first. With neither secret set, the deployment step is skipped. Partial credential sets fail the corresponding job.
