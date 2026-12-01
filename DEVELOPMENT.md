# Development

Requires macOS 13+ within Raycast's supported versions, Raycast, Node.js 24 LTS/npm and Xcode with a Swift 6 toolchain compatible with the locked Swift bridge dependencies. The official bridge documents Xcode 16.3+; current dependency compatibility must be established by the build. Xcode is for building/development, not an intended dependency for Store users.

From the project folder, these commands work in fish:

```fish
npm ci
npm test
npm run lint
npm run build
npm run typecheck
npm run dev
```

`npm run dev` registers the extension for development in Raycast. Alternatively use Raycast's Import Extension command and select this folder. To replace the watched development output with an optimized local build, stop the development process and run `npx ray build -e dist` without the project's `-o dist` override; the default CLI output updates the locally registered extension. The watch process is not required for subsequent use. This remains a locally managed installation until replaced with the Store version.

`swift:../swift` imports trigger the official CLI's native compilation and generated interfaces. Do not add `@main` or `main.swift` to the Swift executable target; those belong to the bridge generator. Keep both `package-lock.json` and `swift/Package.resolved` committed.

In development builds, List Displays performs a read-only eligibility inspection and offers Inspect Window Eligibility in its Actions menu. Reports contain application names and numeric bounds, never window titles or contents. Local logs also retain operation counts, skip reasons and geometry differences for diagnosis.

The bridge version pinned here omits Swift input dependencies from its TypeScript generator build command, which can leave generated interfaces stale after changing exported functions. The prebuild/predev hooks invalidate only the generated interfaces while retaining compiled dependencies. After changing exported Swift signatures during a running watch session, restart `npm run dev`, or run `npm run refresh:swift` before the next rebuild.

The GitHub Actions workflow builds and checks both macOS ARM and Intel runners. CI cannot prove desktop Accessibility behavior, inactive Spaces behavior, or a Free subscription's runtime behavior.

## Release process

Keep this repository as the canonical source. Record tested scenarios and remaining limitations in [TESTING.md](TESTING.md) and [VALIDATION.md](VALIDATION.md), prepare real Store screenshots and verify author/profile metadata. The owner reviewed the final evidence and authorized local installation, public repository visibility and Store submission on December 1, 2026. A standalone source repository is separate from the required submission PR in [raycast/extensions](https://github.com/raycast/extensions).

Submit through the publish script or an equivalent pull request to the official repository. Store acceptance is subject to [Raycast's guidelines](https://manual.raycast.com/extensions-guidelines) and [technical review](https://developers.raycast.com/basics/prepare-an-extension-for-store). Native calls use public APIs and the official bridge. Raycast Free runtime remains unverified; the extension does not import the Pro-only Window Management API.

## Store source export

Run `npm run export:store -- <empty-output-folder>` to prepare the Store sources. The exporter keeps Git-tracked runtime sources, the Swift build hook, user documentation, icon and approved PNG files under metadata. New source/metadata files must be added to Git before export; untracked scratch files and symbolic links are not exported. Tests, reports, the per-extension license, repository workflows and test/export scripts stay in this repository. The Store lockfile is regenerated offline from the canonical lockfile. The destination must be empty.

The canonical ARM/Intel workflow and tests are the development gates; the exported package is validated separately before updating the official PR.
