# Validation evidence

## Mobile and TV 0.3

Checked on 2026-12-11:

- The full unit/widget suite passes: 44 tests; the external recorder and screenshot-generation cases are skipped by default. Narrow portrait (360 × 640), landscape (640 × 360), keyboard insets, phone discovery actions, and TV directional/Select activation have explicit widget coverage.
- Android debug APK builds and installs on an Android TV API 36 ARM64 emulator. The app launches, and its 1920 × 1080 home layout and visible initial focus were inspected from a read-only screenshot.
- On the user's physical **Smart TV Pro**, Android 14 / API 34 / 32-bit ARM / Mali-G52 GLES 3.2, all three native tests pass: secure storage; sustained 640 × 360 H.264 playback while recording; PNG snapshots; finalized MKV duration/video streams; recording finalization on background pause and reconnection without auto-recording on resume; and ONVIF discovery of the known local camera at `192.168.1.9`.
- Media tests use a synthetic stream sent through a temporary ADB reverse tunnel, so no camera footage or credentials are captured. The discovery test only reads ONVIF advertisements. Test keys and files are removed.
- GPU snapshot readback returned an empty image on the 32-bit TV. Mobile snapshots now decode one PNG directly from the RTSP stream using the native FFmpeg API. Live feeds also suppress media_kit's automatic surface-attachment seek, which can end non-seekable RTSP playback ([upstream issue](https://github.com/media-kit/media-kit/issues/1445)).
- Android manifests contain phone and Leanback launchers, optional touchscreen/Leanback features, and local discovery permissions. The debug APK passes 16 KB ZIP alignment; all 14 bundled ARM64 shared libraries have at least 16 KB ELF LOAD alignment.
- iOS simulator and unsigned ARM64 device release builds succeed. The device app is about 55 MB. Local-network purpose/ATS settings and multicast signing entitlement are configured.
- macOS release still builds, and deep/strict signature verification passes after refreshing the outer ad-hoc signature (Flutter updated the embedded App.framework in an incremental build). Existing entitlements were preserved. Adding the minimal FFmpegKit plugin increases the macOS bundle to about 133 MB; mobile uses its in-process API while macOS keeps the existing sandbox-inherited helper.

### Limits

- iOS native runtime testing is blocked by this environment: the simulator installed the app, but launch and screenshots stalled even after one clean reboot. No Simulator.app UI bundle is available. Physical iPhone execution and discovery are unverified.
- Physical iOS discovery requires an Apple provisioning profile approved for the multicast entitlement. An unsigned build cannot be installed as a normal iOS app.
- CUA cannot bind the standalone Qt Android emulator window. Native remote key input, phone UI interaction, capture exports, and Android Back were not manually exercised. Remote activation and phone dialog layouts were tested in Flutter's widget harness; Android TV launch/layout and native media services were tested on the emulator.
- The TV emulator cannot create a usable MPV GLES video context with either host or SwiftShader rendering, so continuous native media validation was moved to the physical TV. Real LAN ONVIF discovery now passes on that TV.
- Android release signing currently uses the development key for testing; Play Store distribution needs a private release key. iOS signing/App Store distribution and macOS notarization remain separate steps.
- Existing saved macOS cameras and credentials were not modified; no physical camera was moved or reconfigured. The TV initially had no IPCam installation. Temporary test packages were removed by Flutter; after validation, the ARMv7 release **0.3.0 (1003)** was installed permanently and launched successfully through its Leanback entry point (cold launch about 1.1 seconds).
- Final analyzer is clean; 44 unit/widget tests pass (external recorder and screenshot-generation cases skipped by default). The opt-in macOS recorder integration case also passed separately.

## macOS 0.2 validation (previous release)

Validated on the development Mac on 2026-12-11. Existing camera entries and their order were preserved.

## Automated checks

- Unit/widget suite passes, covering discovery parsing, identity-based IP recovery, reconnect backoff, quality selection, local-only input validation, secure persistence, saved layout/settings, group filtering/renaming/ungrouping, capture quotas, and recording input privacy.
- The real editor flow test verifies that group assignment and manual resolution selection preserve camera credentials, endpoint, and device identity.
- HTTP and SOAP authentication faults remain distinct from network failures. PTZ tests verify advertised capabilities, one-second movement timeout, explicit stop, and rejection of invalid/unsupported movements.
- The opt-in recorder integration test passed with a synthetic loopback RTSP source: a playable MKV was created and finalized on Stop.
- Flutter analyzer reports no issues.
- Release 0.2.0 builds successfully for arm64 and x86_64. Deep, strict code-signature verification passes for the app and its bundled recorder.

## Native app observations

- All three saved cameras displayed live video.
- Grid streams decoded at 864 × 480. Focusing a camera selected the main stream and decoded at 2560 × 1440; returning to the grid restored 480p.
- A PNG snapshot was saved locally and verified as 864 × 480.
- Recording in the sandboxed app produced a playable 33.996-second MKV with HEVC video and PCM μ-law audio. It continued while another camera was focused and finalized on Stop.
- Reordering cameras preserved live playback, and the original order was restored.
- Native full screen entered successfully, and Escape returned to the normal view.
- The explicit keep-awake setting created and released its own macOS assertion. Video widgets no longer hold a separate display-sleep assertion when the setting is off.
- The recorder helper is signed with only app-sandbox and inherit entitlements. It adds no independent sandbox permissions.

## Validation boundaries

- No real camera was physically moved. PTZ commands and stop behavior were verified against the loopback fixture; capability inspection on an existing camera showed unavailable controls without offering unsupported actions.
- Manual interaction with the running app interrupted the remaining dialog checks. Group operations and editor persistence were verified with unit/widget tests; diagnostics were verified with read-only loopback protocol tests and native dialog rendering.
- Runtime validation was on Apple Silicon. The recorder helper and macOS release target are built for both arm64 and x86_64; no Intel Mac was available for execution.
- At version 0.2, public distribution signing/notarization and mobile targets were separate work. Development builds may trigger macOS Keychain approval after their ad-hoc signature changes.
