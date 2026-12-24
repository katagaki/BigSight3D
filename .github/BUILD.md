# Big Sight builds

Pull requests, pushes to main, v-prefixed tags and manual runs build the web viewer on Linux. Download the web artifact in Actions. Serve the contents of BigSightWeb.zip at the root of a static HTTP site, preserving the binary files unchanged. The workflow publishes the ZIP to a GitHub release on a version tag push. Manual runs build only.

The build uses the model checked in under BigSightWeb/public. After changing BigSight/Shared, refresh and commit that export as described in the root README.

The macOS and iOS apps are not built here. Build them locally with Xcode.

Cloudflare deploys the web app through its own Git integration, not this workflow.
