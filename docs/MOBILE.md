# Mobile and Android TV

The app uses Flutter 3.47.9 / Dart 3.13.7, pinned in `.fvmrc`. No app account, backend, analytics, cloud camera list, or runtime binary download is added. Build dependencies are downloaded by the development tools only.

## Platforms

| Target | Minimum | Package |
| --- | --- | --- |
| iPhone / iPad | iOS 15 | `local.ipcam.ipcam` |
| Android phone / tablet | API 24 (Android 7) | `local.ipcam.ipcam` |
| Android TV / Google TV | API 24 | The same Android APK |
| macOS | macOS 12 | Existing desktop app |

## Build

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
flutter build ios --simulator
flutter build ios --release --no-codesign
```

Android needs Java 17, Android SDK 36, build-tools 36, and NDK 28.2.13676358. Use the SDK manager to install missing components; review any SDK licenses when prompted. Release APKs currently use Flutter's development signing key for local testing. Configure a private release key before Play Store publication. Do not commit signing keys or passwords.

iOS needs Xcode and CocoaPods. The FFmpegKit frameworks use Swift Package Manager with pinned checksums; media_kit's native dependencies currently use CocoaPods. The unsigned device build checks compilation and linking; it is not installable until signed. For a distributable archive, configure the Apple team in `ios/Runner.xcworkspace`, then use Xcode Archive or `flutter build ipa` with the appropriate signing/export setup.

## iOS signing and discovery

`Runner.entitlements` declares `com.apple.developer.networking.multicast`, required for ONVIF's UDP multicast discovery on physical iOS devices. The App ID and provisioning profile must be approved for this entitlement. Apple documents the requirement in [TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy) and provides an [entitlement request](https://developer.apple.com/contact/request/networking-multicast).

The local-network permission alert is separate from signing. Allow it when IPCam first accesses cameras. If automatic discovery finds nothing, check both the entitlement and Settings → Privacy & Security → Local Network. Manual ONVIF or RTSP connections use local unicast; a direct-connection build can omit the multicast entitlement if the development team cannot provision it, but automatic discovery then remains unavailable. Do not omit the entitlement and describe discovery as working.

The app requests local network access with a purpose string. ATS allows local camera networking. No location, phone camera, or microphone permission is needed to receive camera streams.

## Android and TV

The manifest allows local camera HTTP and RTSP and declares INTERNET, network/Wi-Fi state, and multicast-state permissions. Discovery holds a Wi-Fi multicast lock only during active scans and releases it on completion/cancel cleanup. SDK 36 is the current target. When raising the target to Android 17 / SDK 37, implement and request the new [ACCESS_LOCAL_NETWORK runtime permission](https://developer.android.com/privacy-and-security/local-network-permission) before camera access.

The same APK contains a Leanback launcher entry, a 320 × 180 banner, and an optional touchscreen declaration. TV controls use directional focus, Select / controller A, and Android Back. Arrow keys move focus; they do not physically move cameras. Camera movement requires explicitly selecting a named PTZ control. Camera menus support reordering without touch.

## Storage and lifecycle

- Credentials and the camera library use iOS Keychain or Android Keystore-backed encrypted storage. iOS keys are non-synchronizing and available only while unlocked on this device.
- Android backup and device-transfer rules exclude app data. Android captures use `noBackupFilesDir`; iOS captures use Application Support excluded from backup with complete file protection.
- Exports happen only when the user selects a capture. iOS uses the system activity sheet; Android uses a non-exported FileProvider granting temporary read access to the chosen file. TV needs an installed app that accepts the export; otherwise an error is shown and the file stays private.
- When mobile apps background, active recordings stop and finalize, playback stops, retry timers pause, and keep-awake is released. Returning reconnects cameras and restores the keep-awake preference. Recording never resumes automatically.
- Shared capture quotas preserve existing files. Uninstalling the app removes private captures, so export any files you want to keep first.

## Native smoke test

A service-level integration test exercises secure storage, RTSP decoding, PNG snapshots, native recording, MKV finalization, and background/resume using disposable test keys/files. It never reads or replaces the saved camera library. Supply an explicitly selected private RTSP test endpoint:

```sh
flutter test integration_test/mobile_services_test.dart -d DEVICE_ID \
  --dart-define=IPCAM_TEST_URL=rtsp://PRIVATE_IP:8554/test
```

Leave the define absent to skip this test. Prefer a local synthetic RTSP source without credentials. Widget tests separately cover narrow portrait, landscape with keyboard, and remote-only activation. Add `--dart-define=IPCAM_EXPECTED_CAMERA=PRIVATE_CAMERA_IP` to opt into a real LAN ONVIF discovery assertion.

Media tests use a synthetic source only. For a physical ADB device, a temporary `adb -s DEVICE_ID reverse tcp:8554 tcp:8554` tunnel lets the test use `rtsp://127.0.0.1:8554/test` without exposing a video server to the LAN. Remove that reverse tunnel when finished. The Smart TV Pro used here is 32-bit ARM and needs the `armeabi-v7a` / `armv7` APK; the ARM64 APK is for 64-bit Android devices.

See [validation evidence](VALIDATION.md) for what was actually run and any device/tooling limits.
