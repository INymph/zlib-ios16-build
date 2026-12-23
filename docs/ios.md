# iOS 16+ port

This branch is a local iOS 16+ port of [heartleo/zlib](https://github.com/heartleo/zlib) v0.0.19. It keeps the original web interface and Go server, and adds a native SwiftUI + `WKWebView` host with the Go core embedded as a static XCFramework. The embedded server listens on loopback only; the UI does not depend on an external server to start.

## Layout

| Path | Purpose |
| --- | --- |
| `mobile/zlibmobile.go` | Exports `Start`, `SetupToken`, and `Stop` for `gomobile bind`; serves the embedded web UI on `127.0.0.1` |
| `mobile/zlibmobile_test.go` | Checks embedded assets, CSP, the first-run token, and setup login |
| `ios/Zlib/AppModel.swift` | Owns application-support and download directories, setup token state, and server state |
| `ios/Zlib/WebView.swift` | Hosts `WKWebView`; handles downloads, file sharing, and external-link isolation |
| `ios/Zlib/RootView.swift` | Launch and retry screens, download notices, and the system share sheet |
| `ios/project.yml` | XcodeGen project: iOS 16.0 deployment target, arm64, bundle ID `com.inymph.zlib` |
| `.github/workflows/ios-build.yml` | Builds, ad-hoc signs, packages, and uploads the IPA on `macos-15-intel` |

## Port details

- The deployment target is iOS 16.0; the artifact is arm64 and runs on iOS 16.6.
- The module requires Go 1.26.12. `gomobile bind -target=ios` builds `Zlibmobile.xcframework`, and `go.mod` pins the `x/mobile` tool dependency for reproducible CI builds.
- On launch, the app creates its application-support and download directories. The Go server first tries `127.0.0.1:18766` and falls back to a kernel-assigned loopback port if it is occupied.
- CI rebuilds and embeds the web assets into the Go binary, so the IPA does not carry a separate static-assets directory.
- On first run, the user does not have to copy a setup token from terminal output. The native host passes the one-time token to the local page through a `WKUserScript` injected into main documents. Main-frame navigation is limited to the embedded loopback origin; external `http`, `https`, `mailto`, and `tel` links open through the system. This also keeps the setup-token script out of third-party main documents.
- `WKDownload` saves downloads under `Downloads` in the app's Documents directory. They appear in the Files app under On My iPhone > zlib, and the app can present the system share sheet for a finished download.
- The app icon and `Assets.car` ship in the bundle. CI checks that `Assets.car` exists so a PNG excluded by a broad ignore rule cannot silently produce an icon-less IPA.

## Local build on macOS

```bash
# Build the embedded web assets.
cd web
npm ci
npm run build
cd ..

# Build the iOS binding.
mkdir -p ios/vendor
gomobile bind -target=ios -o ios/vendor/Zlibmobile.xcframework ./mobile

# Generate and compile the Xcode project.
cd ios
xcodegen generate
xcodebuild -project zlib.xcodeproj -scheme zlib -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$PWD/build" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM="" build
```

The `ios-build.yml` workflow runs the same stages in CI, then runs `codesign --force --deep --sign -`, verifies the result with `codesign --verify --deep --strict`, checks `lipo -info`, and packages the app with `ditto` and `zip`. Pushes to `main` that touch `ios/**`, `mobile/**`, `web/**`, or the Go dependency files rebuild the IPA; the workflow can also be dispatched manually from the Actions page.

## Installation and signing

The artifact has an **ad-hoc signature**. It is not signed with an Apple Developer certificate and is not an App Store build. It can be installed through sideloading tools on devices and iOS versions they support, such as TrollStore where applicable, or re-signed with the user's own Apple ID through tools such as AltStore or Sideloadly. Free-account sideloading normally requires re-signing every seven days. Re-signing should not change the arm64 binary or the `MinimumOSVersion` value of 16.0 in `Info.plist`.

## Verification boundary and known risks

- CI has run and passed the web build, `go test ./mobile`, `gomobile bind`, the Xcode Release build, strict ad-hoc signature verification, the arm64 check, ZIP integrity checks, and the icon-resource and `Info.plist` checks.
- The CI environment has no physical iOS device. First launch, real-device `WKWebView` behavior, TrollStore or sideload installation, and remote Z-Library connectivity have not been tested on a device. Before relying on a release, test first launch, sign-in, download, and sharing on an iOS 16.6 device.
- When the app is backgrounded or terminated, the embedded server is not a standalone daemon; reopening the app starts it again.
- `Info.plist` keeps `NSAllowsArbitraryLoadsInWebContent` so remote HTTP content can load inside the web view. Main-frame navigation is restricted to the local loopback origin, but subresources and subframes can still load cleartext HTTP. Tightening ATS further is reasonable if the app only needs local content, but needs device testing.
- `UIFileSharingEnabled` exposes the app's Documents directory in the Files app. Downloaded files live there; the directory does not contain the admin password or setup token.
- The bundle includes no book content or third-party account. Z-Library connectivity and availability depend on the upstream service and the user's network.
