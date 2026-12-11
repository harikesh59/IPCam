#!/bin/sh
set -eu
# Rebuild the bundled stream-copy recorder from the unmodified official source.
project_dir=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
source_dir=${1:?Pass the extracted ffmpeg-9.1 source directory}
source_dir=$(CDPATH= cd -- "$source_dir" && pwd)
for target_arch in arm64 x86_64; do
  task_build_dir="$project_dir/build/recorder/$target_arch"
  mkdir -p "$task_build_dir"
  case "$target_arch" in arm64) ffmpeg_arch=aarch64 ;; *) ffmpeg_arch=x86_64 ;; esac
  (
    cd "$task_build_dir"
    "$source_dir/configure" --cc=clang --arch="$ffmpeg_arch" --target-os=darwin --enable-cross-compile \
      --extra-cflags="-arch $target_arch -mmacosx-version-min=12.0" \
      --extra-ldflags="-arch $target_arch -mmacosx-version-min=12.0" \
      --disable-everything --disable-autodetect --disable-doc --disable-debug --disable-asm \
      --disable-shared --enable-static --disable-programs --enable-ffmpeg --enable-network \
      --disable-gpl --disable-nonfree --disable-version3 --pkg-config=false \
      --enable-protocol=file,pipe,tcp,udp,rtp \
      --enable-demuxer=concat,rtsp,sdp,rtp \
      --enable-muxer=matroska --enable-parser=h264,hevc,aac,mjpeg \
      --enable-bsf=extract_extradata,aac_adtstoasc --enable-filter=null,anull > configure.log 2>&1
    make -j4 ffmpeg > build.log 2>&1
  )
  echo "Built recorder for $target_arch"
done
lipo -create "$project_dir/build/recorder/arm64/ffmpeg" "$project_dir/build/recorder/x86_64/ffmpeg" \
  -output "$project_dir/macos/recorder/ipcam-recorder"
cp "$source_dir/COPYING.LGPLv2.1" "$project_dir/macos/recorder/COPYING.LGPLv2.1"
echo 'Universal recorder ready'
