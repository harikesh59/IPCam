# IPCam

A local-only IP camera viewer for **macOS, iOS, Android, and Android TV**. Discover ONVIF cameras, name them, choose a stream, and watch directly over your network.

**No app account. No cloud sync. No telemetry or ads.** Camera credentials stay in device secure storage.

[Download builds](#downloads) · [Screenshots](#screenshots) · [Add a camera](#add-a-camera) · [Build from source](#build-from-source) · [Privacy](#privacy-and-compatibility)

[![IPCam on Android TV](docs/images/android-tv.png)](docs/images/android-tv.png)

## Downloads

**[IPCam 0.3.0 development builds](https://github.com/harikesh59/IPCam/releases/tag/v0.3.0)**

| Platform | Download | Requirements / status |
| --- | --- | --- |
| macOS | [Universal app ZIP](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-macOS.zip) | macOS 12+, Apple Silicon or Intel. Ad-hoc signed; not notarized. |
| Android | [ARM64 APK](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-android-arm64.apk) · [ARMv7 APK](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-android-armv7.apk) · [x86_64 APK](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-android-x86_64.apk) | Android 7.0+ / API 24. Development-key signed. |
| Android TV / Google TV | [ARMv7 APK](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-android-armv7.apk) · [ARM64 APK](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-android-arm64.apk) | Same APK as Android, with a TV launcher and remote navigation. Smart TV Pro validation used ARMv7. |
| iOS / iPadOS | [Unsigned developer IPA](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-ios-unsigned.ipa) | iOS 15+. **Requires Apple signing before installation.** Physical-device validation is pending. |

[SHA-256 checksums](https://github.com/harikesh59/IPCam/releases/download/v0.3.0/IPCam-0.3.0-SHA256SUMS.txt)

These are development builds. iOS discovery needs Apple's multicast entitlement in the provisioning profile. See [mobile signing and setup](docs/MOBILE.md#ios-signing-and-discovery). Installers are attached to the release; generated builds are excluded from Git history.

<details>
<summary><strong>Which Android APK should I choose?</strong></summary>

- **ARM64:** most modern Android phones, tablets, and 64-bit TVs.
- **ARMv7:** 32-bit ARM devices, including the tested Smart TV Pro.
- **x86_64:** Intel/AMD Android devices and compatible emulators.

On TV, open **Apps → IPCam**. If the launcher has not refreshed, use **Settings → Apps → See all apps → IPCam → Open**.

</details>

## Screenshots

Click a screenshot to open it at full size. The TV image was captured from the development emulator. Desktop and phone previews are rendered from the actual app widgets with an empty camera library; they contain no camera footage or credentials.

### Desktop library

[![Desktop camera library](docs/images/desktop.png)](docs/images/desktop.png)

<details open>
<summary><strong>Phone layout and camera setup</strong></summary>

<p>
<a href="docs/images/phone.png"><img src="docs/images/phone.png" alt="Phone camera library" width="280"></a>
<a href="docs/images/camera-setup.png"><img src="docs/images/camera-setup.png" alt="Phone camera setup form" width="280"></a>
</p>

</details>

## Features

- **Discover and configure:** bounded ONVIF WS-Discovery, manual RTSP setup, camera names, and available stream profiles.
- **Watch multiple cameras:** responsive grids, focused views, groups, saved order, and automatic grid/focus quality selection.
- **Recover connections:** bounded retry backoff, last-seen status, and camera identity tracking after local IP changes.
- **Capture locally:** PNG snapshots, stream-copy MKV recording, a shared storage limit, and explicit mobile exports.
- **Use camera controls:** capability-aware PTZ, optical zoom, existing presets, and local connection diagnostics.
- **Monitor comfortably:** full-screen mode, optional keep-awake, visible TV focus, and remote-friendly camera reordering.

Mobile recording finalizes when the app backgrounds. Playback reconnects on return; recording does not restart automatically. Camera profiles and settings are read without reconfiguring the camera.

## Add a camera

1. Connect your device and camera to the same local network. Enable ONVIF and/or RTSP on the camera.
2. Choose **Add camera / Find cameras** and select a discovered device.
3. Give it a name. Enter camera credentials only if the device requires them.
4. Read available resolutions, select a profile, and save.

Use **Add by address** if discovery is unavailable. For example, `http://192.168.1.20/onvif/device_service` is an ONVIF service address, while `rtsp://192.168.1.20:554/ch01.264` is a direct RTSP stream. Camera ports and paths vary by model. Direct RTSP entries use the camera's configured resolution; ONVIF exposes selectable profiles.

<details>
<summary><strong>Discovery or playback troubleshooting</strong></summary>

- Keep cameras and the viewer on the same network. Multicast discovery does not cross routed VLANs; some routers isolate Wi-Fi devices.
- Allow local-network access when the operating system asks. iOS also needs a correctly provisioned multicast entitlement.
- Enable ONVIF in camera settings, or try the device's RTSP URL directly.
- Use **Camera options → Connection diagnostics** to check local connectivity, ONVIF, and decoding.
- Rejected credentials pause retries. Update the camera username/password before retrying.

See [mobile/TV setup](docs/MOBILE.md) and [validation evidence](docs/VALIDATION.md).

</details>

## Build from source

Flutter **3.47.9** / Dart **3.13.7** is pinned in `.fvmrc`. Install that Flutter version directly or use FVM:

```sh
fvm install
fvm flutter pub get
fvm flutter analyze
fvm flutter test
fvm flutter run -d macos
```

Package the platform installers and checksums:

```sh
./tool/package_builds.sh android
./tool/package_builds.sh macos
./tool/package_builds.sh ios
# Or build all three on a Mac with both toolchains installed:
./tool/package_builds.sh all
```

Outputs go to `dist/`. The script uses FVM when available, otherwise `flutter` from PATH. macOS packages are ad-hoc signed and verified; iOS packages remain unsigned. Android packages currently use the development signing key.

<details>
<summary><strong>Toolchains, tests, and screenshot generation</strong></summary>

- **Android / TV:** Java 17, Android SDK 36, build-tools 36, NDK 28.2.13676358.
- **macOS / iOS:** Xcode and CocoaPods. iOS device distribution needs an appropriate Apple team and provisioning profile.
- **Tests:** the unit/widget suite covers endpoint policy, ONVIF profiles and authentication, discovery parsing, reconnects, persistence, capture quotas, PTZ bounds, and phone/TV layouts.
- **Native media tests:** [mobile instructions](docs/MOBILE.md#native-smoke-test) describe synthetic-stream testing. [Validation evidence](docs/VALIDATION.md) distinguishes completed checks from device limitations.
- **UI previews:** run `IPCAM_SCREENSHOTS=1 fvm flutter test test/readme_screenshots_test.dart` to regenerate the empty desktop and phone screenshots. The TV screenshot is a captured emulator image.

The bundled macOS recorder can be rebuilt from the unmodified upstream FFmpeg source using [tool/recorder/build.sh](tool/recorder/build.sh). Its source checksum and build flags are recorded in [the recorder notice](macos/recorder/NOTICE.md).

</details>

## Privacy and compatibility

- No backend, app login, analytics, cloud camera library, or runtime binary downloads.
- Only literal private, link-local, or loopback **IPv4** camera endpoints are accepted. Hostnames, public addresses, IPv6, and vendor cloud-only protocols are outside this version's scope.
- Credentials use local secure storage with synchronization disabled. Mobile backup rules exclude camera data and captures.
- Video starts muted and uses RTSP over TCP. Snapshots and recordings stay local; mobile sharing occurs only through an explicit export action.
- Recording uses a second local connection and copies the selected stream without re-encoding. Existing captures are never deleted automatically when the quota is reached.

## Project map and references

`lib/services/` contains discovery, ONVIF, playback sessions, secure persistence, and capture storage. `lib/ui/` contains the responsive interface. `test/` and `integration_test/` contain protocol fixtures and device checks.

This is an original implementation informed by [CamDesk](https://github.com/622cc/CamDesk) and [OpenIPC Viewer](https://github.com/OpenIPC/viewer). Playback uses [media_kit](https://pub.dev/packages/media_kit), camera protocols use [easy_onvif](https://pub.dev/packages/easy_onvif), and mobile capture uses the minimal [FFmpegKit fork](https://pub.dev/packages/ffmpeg_kit_flutter_new_min). Native libraries and dependencies retain their respective licenses and notices.
