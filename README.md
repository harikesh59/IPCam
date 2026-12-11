# IPCam

A local IP camera viewer for macOS, iOS, Android, and Android TV, written in Dart and Flutter. No app account, backend, telemetry, ads, cloud sync, or runtime downloads. Camera credentials, when required by the camera, are stored with its configuration in device secure storage, with cloud synchronization disabled.

## Run

The project pins Flutter **3.47.9** / Dart **3.13.7** in `.fvmrc`. Xcode and CocoaPods are required for macOS.

```sh
fvm flutter pub get
fvm flutter run -d macos
```

If your `flutter` command already points to that version, the `fvm` prefix is optional.

```sh
fvm flutter test
fvm flutter analyze
fvm flutter build macos --release
open build/macos/Build/Products/Release/IPCam.app
```

For an incremental macOS build, refresh the outer ad-hoc signature after Flutter updates `App.framework`, then verify nested code:

```sh
codesign --force --sign - --preserve-metadata=entitlements,requirements,flags,runtime build/macos/Build/Products/Release/IPCam.app
codesign --verify --deep --strict build/macos/Build/Products/Release/IPCam.app
```

The release app is built locally with an ad-hoc signature. macOS may request Keychain approval again after a development rebuild changes the signature; approve that prompt directly in macOS. Developer ID signing and notarization are separate distribution steps.

## Add a camera

1. Connect your device and camera to the same network. Enable ONVIF and/or RTSP in the camera's settings.
2. Choose **Find cameras**. Discovery sends a bounded WS-Discovery multicast probe on local IPv4 interfaces; it does not sweep ports or change camera settings.
3. Select a result, give it a name, and enter device credentials only if required.
4. Choose **Read resolutions**, select one of the camera's advertised video profiles, and add it.
5. Change resolution from the camera tile, focus one camera, enable audio, edit details, or remove the camera from its menu.

If discovery finds nothing, allow IPCam under **System Settings → Privacy & Security → Local Network** and try **Add by address**. Some routers block multicast or isolate Wi-Fi devices. Discovery does not cross routed VLANs.

An ONVIF address is usually `http://192.168.1.9/onvif/device_service`; its port and path can vary by camera. `rtsp://192.168.1.9:554/ch01.264` is a **video stream address**, so select **RTSP stream** for that URL. A direct RTSP URL uses the camera's configured stream resolution. Select ONVIF to query available resolutions. Profiles are read, never reconfigured on the camera. Setup shows the resolutions reported by ONVIF; the live tile shows the resolution actually decoded, which can differ on cameras with stale profile metadata.

## Viewing and camera tools

- **Automatic recovery:** failed connections retry after 2, 4, 8, 16, then 30 seconds. Rejected credentials pause automatic retries so the app does not repeatedly submit a known-bad password. The offline tile shows when the camera was last seen.
- **IP changes:** a bounded discovery scan learns ONVIF device identifiers and follows a known camera to its new private IP. Rediscovery is throttled to once per minute during network failures. An unknown device at an old IP cannot replace a camera with a known identifier.
- **Automatic quality:** multi-camera grids use the smallest advertised profile; focus and single-camera views use the largest. Pick a specific profile from the tile to disable Auto. Automatic/manual quality is also available in camera settings. Direct RTSP entries have one configured stream.
- **Saved layout:** drag a tile’s handle onto another tile to reorder cameras. The toolbar selects large, medium, or small tiles. Order and preferred tile count are restored after relaunch; narrow windows reduce the column count as needed.
- **Groups:** assign an optional group in camera settings, filter with the group dropdown or sidebar, and use the sidebar group menu to rename or ungroup cameras. Ungrouping preserves every camera and its credentials.
- **Diagnostics:** the camera menu runs local address validation, checks the camera’s network port, reads ONVIF profiles, validates the RTSP address, and reports the current decoder state. Raw URLs, passwords, and protocol responses are not exported.
- **PTZ and presets:** the camera menu reads the camera’s actual capabilities. Supported pan/tilt and optical zoom controls move in short steps with an explicit stop and a camera-side one-second timeout. Only compatible advertised velocity ranges are enabled. Existing presets can be recalled. Direct RTSP entries need ONVIF setup to expose camera controls.
- **Monitoring:** the toolbar enters native full screen and hides navigation; Escape exits. The optional keep-awake toggle is remembered. Video playback itself does not override the toggle.

## Snapshots and local recording

Use a camera’s menu to save a PNG snapshot or start recording. A red **REC · Stop** button remains visible during recording. Open **Local captures → Show in Finder** to locate files. On iOS and Android, tap a capture to explicitly export it using the system share sheet. Captures and camera details are excluded from mobile backup.

Clips are Matroska (`.mkv`) files copied from the camera’s RTSP video and optional audio without re-encoding. Recording uses a second local connection to the selected camera profile. It continues when you focus another camera or filter groups. Automatic quality is held while that camera records to keep the clip consistent.

The default shared storage limit is 1 GB; change it in Local captures. Existing files are never deleted automatically. Move captures out of the folder or increase the limit to make room. The limit is checked once per second, so an active write can slightly exceed it before the recorder finishes. Stream interruption preserves whatever was captured; recording does not restart itself after a reconnect.

A minimal universal FFmpeg recorder is bundled in `Contents/Helpers`; users do not need Homebrew or FFmpeg installed. Credentials reach the helper through stdin, never process arguments or a temporary manifest file. The helper inherits the app’s sandbox rather than adding its own permissions. Build flags, exact upstream source, checksum, and license are in [macos/recorder/NOTICE.md](macos/recorder/NOTICE.md) and [tool/recorder/build.sh](tool/recorder/build.sh).

## Privacy and compatibility

- Only literal private, link-local, or loopback **IPv4** camera endpoints are accepted. Hostnames, public addresses, IPv6, files, HTTP video playlists, and non-RTSP video responses are rejected.
- ONVIF requests bypass system HTTP proxies, reject redirects, and stay on the selected camera's address. Credentials and raw protocol/player errors are not printed or shown to users by the app.
- There is no internet permission distinction for LAN traffic on macOS; the sandbox's network-client entitlement permits camera connections. Both network entitlements are enabled because WS-Discovery needs to send and receive UDP packets. Discovery binds temporary sockets only during a scan; the app implements no TCP server. Apple documents this UDP requirement in its [network entitlement reference](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.network.client).
- The native video engine is bundled. It uses RTSP over TCP, decodes locally, and starts muted. Snapshots and manual MKV clips are written only to the app’s local capture folder. Recording ends when stopped, the stream fails, the storage limit is reached, or the app quits.
- ONVIF Media1/Media2 and WS-Security are handled by `easy_onvif`; HTTP Basic/Digest is handled by `http_auth`. Real camera firmware varies. Cameras that expose only a vendor cloud protocol are outside this version's scope.
- All four platforms share the camera library, ONVIF, discovery, playback, groups, diagnostics and capture logic. Native hosts handle secure storage, display sleep, and private capture exports. See [mobile and TV setup](docs/MOBILE.md) for build commands, signing, permissions, and validation boundaries.

## Code map

- `lib/services/discovery.dart`: bounded WS-Discovery scan, response parsing, socket cleanup.
- `lib/services/local_network.dart`: endpoint policy and credential-safe URL construction.
- `lib/services/onvif_client.dart`: camera profile/stream lookup and HTTP authentication.
- `lib/services/camera_repository.dart`: local secure library persistence.
- `lib/ui/`: responsive camera grid, discovery, setup, and native video rendering.
- `test/`: protocol fixtures, endpoint policy, persistence, and responsive form tests.

No BLoC, router, dependency-injection framework, local web server, or separate database is needed. Camera connection sessions stay alive independently of the widgets that display them.

## Local testing

`dart run tool/mock_camera.dart` starts a deterministic loopback ONVIF camera and prints its address. Add that address to test profile selection. It advertises 1280×720 and 640×360 and resolves video to `rtsp://127.0.0.1:8554/test`. The mock service is development-only and is not bundled in the app.

For real decoding validation, run [MediaMTX](https://github.com/bluenviron/mediamtx) with RTSP bound to `127.0.0.1:8554` and other protocols disabled, then publish a synthetic feed:

```sh
ffmpeg -re -f lavfi -i testsrc2=size=1280x720:rate=15 -an \
  -c:v libx264 -preset ultrafast -tune zerolatency -g 15 \
  -f rtsp -rtsp_transport tcp rtsp://127.0.0.1:8554/test
```

The fixture's low profile is selection-test metadata; both profiles resolve to this same test stream. Use a real camera to verify actual resolution switching and reconnect behavior.

With that synthetic feed running, the opt-in native recording integration test checks that the bundled recorder creates a playable MKV and finalizes it on stop:

```sh
IPCAM_RECORDING_TEST=1 fvm flutter test test/services/recorder_integration_test.dart
```

The regular test suite skips this external-fixture test. It covers profile selection, reconnect scheduling, device identity recovery, storage quotas, recorder input privacy, PTZ timeouts/stop, diagnostics, settings restoration, group operations, and responsive forms.

## References

Original implementation, with these open-source projects used to understand camera discovery and setup workflows:

- [CamDesk](https://github.com/622cc/CamDesk): macOS viewer and local ONVIF/profile setup.
- [OpenIPC Viewer](https://github.com/OpenIPC/viewer): network discovery and multi-camera interaction patterns.
- [easy_onvif](https://pub.dev/packages/easy_onvif): ONVIF protocol implementation.
- [media_kit](https://pub.dev/packages/media_kit): cross-platform native video playback.

Dependency notices remain in Flutter's license registry. Review native codec/player licenses along with signing and notarization before public distribution.


## Mobile and TV

- iOS 15+ and Android 7.0+ (API 24), including Android TV / Google TV.
- Android and TV use one APK with both phone and Leanback launcher entries. A touchscreen is optional.
- Phone layouts adapt to portrait, landscape, safe areas, and the on-screen keyboard. TV uses a compact header, visible focus, directional navigation, Select/A activation, and Back to leave a focused camera or monitoring mode.
- Camera menus offer **Move earlier / Move later**, so reordering does not depend on dragging.
- Mobile streams pause in the background and reconnect on return. Recording finalizes when the app backgrounds; background recording is not provided.
- Mobile recording uses the LGPL minimal [FFmpegKit fork](https://pub.dev/packages/ffmpeg_kit_flutter_new_min). It copies the camera's streams into MKV without re-encoding. Mobile input is passed to an in-process native API, with recording logs disabled; no child process arguments or plaintext credential files are created.
- Automatic iOS discovery requires Apple's multicast entitlement in the signing profile. See [setup](docs/MOBILE.md#ios-signing-and-discovery).


### Ready-to-install Android builds

The final testing APKs are in `dist/`:

- `IPCam-0.3.0-android-armv7.apk`: 32-bit ARM, including the Smart TV Pro tested here.
- `IPCam-0.3.0-android-arm64.apk`: 64-bit ARM phones, tablets, and TVs.
- `IPCam-0.3.0-android-x86_64.apk`: Intel/AMD Android devices.

Each APK supports phone and TV launchers. SHA-256 checksums are in `IPCam-0.3.0-android-SHA256SUMS.txt`. These release-mode builds use the development signing key for local testing. On TV, open **Apps → IPCam**, or **Settings → Apps → See all apps → IPCam → Open**. Cameras are configured separately on each device; choose Add camera to discover and name them.
