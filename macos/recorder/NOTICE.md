# IPCam recorder

Unmodified FFmpeg 9.1, built as a standalone stream-copy helper with GPL, nonfree, and LGPLv3 components disabled. License: LGPL 2.1 or later. Copyright FFmpeg contributors.

Source: https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz
SHA-256: 1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433

Reproduce from the exact source archive with `tool/recorder/build.sh /path/to/ffmpeg-9.1`. The build script contains all configuration flags. No FFmpeg source files are modified. The helper is universal arm64/x86_64, statically links its FFmpeg libraries, and requires only macOS system libraries. Replacing the helper with another compatible LGPL build is supported at the same bundle path.

It receives a single validated local RTSP URL through stdin, copies video and optional audio into Matroska, and performs no transcoding, discovery, update checks, analytics, or remote service access. Its sandbox entitlements inherit IPCam's already configured sandbox.
