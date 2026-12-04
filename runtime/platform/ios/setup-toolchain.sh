#!/bin/bash
# The iOS toolchain: SDL3, SPIRV-Cross's C API and FFmpeg (H.264 + AAC decoders), all static, built from pinned
# sources for arm64 iPhones (iOS 15.0 and later) on a Mac with Xcode. Dear ImGui is compiled by runtime/build.py
# (third_party/imgui) with the same compiler flags.
# Into $ATIV_IOS_TOOLCHAIN (default ~/toolchains/ativ-ios).
set -euo pipefail
SDL=3.4.16
SDL_SHA=7322236cd12090c3eb40b9728be4d49c76f66ad17d04369584d4ecad5cf77c68
SPIRV_CROSS=vulkan-sdk-1.4.363.0
SPIRV_CROSS_SHA=f708982e88b763ef5b0394ed468fc2c3628f68cdab89f2e7a946cd628c04e721
FFMPEG=7.1.1
FFMPEG_SHA=733984395e0dbbe5c046abda2dc49a5544e7e0e1e2366bba849222ae9e3a03b1
MIN=15.0
D=${ATIV_IOS_TOOLCHAIN:-$HOME/toolchains/ativ-ios}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$D/dl"; cd "$D/dl"
verify() { local h; h=$(shasum -a 256 "$1" | awk '{print $1}'); [[ $h == "$2" ]] && return; echo "checksum mismatch: $1 (expected $2, got $h)"; rm -f "$1"; exit 1; }
fetch() { [[ -f $2 ]] || { curl -fL --retry 5 --retry-all-errors -o "$2.part" "$1" && verify "$2.part" "$3" && mv -f "$2.part" "$2"; }; }
fetch "https://github.com/libsdl-org/SDL/releases/download/release-$SDL/SDL3-$SDL.tar.gz" "SDL3-$SDL.tar.gz" "$SDL_SHA"
fetch "https://github.com/KhronosGroup/SPIRV-Cross/archive/refs/tags/$SPIRV_CROSS.tar.gz" "SPIRV-Cross-$SPIRV_CROSS.tar.gz" "$SPIRV_CROSS_SHA"
fetch "https://ffmpeg.org/releases/ffmpeg-$FFMPEG.tar.xz" "ffmpeg-$FFMPEG.tar.xz" "$FFMPEG_SHA"
cd "$D"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
CLANG=$(xcrun --sdk iphoneos -f clang)
J=$(sysctl -n hw.ncpu)
CM=(-G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=$MIN -DCMAKE_INSTALL_LIBDIR=lib)

if [[ ! -f SDL3/lib/libSDL3.a ]]; then
  rm -rf sdl-src sdl-build; mkdir sdl-src; tar xzf "dl/SDL3-$SDL.tar.gz" -C sdl-src --strip-components 1
  cmake -S sdl-src -B sdl-build "${CM[@]}" -DCMAKE_INSTALL_PREFIX="$D/SDL3" \
    -DSDL_SHARED=OFF -DSDL_STATIC=ON -DSDL_TESTS=OFF -DSDL_TEST_LIBRARY=OFF -DSDL_EXAMPLES=OFF -DSDL_INSTALL_DOCS=OFF > sdl-configure.log 2>&1
  cmake --build sdl-build -j"$J" > sdl-build.log 2>&1
  cmake --install sdl-build >> sdl-build.log 2>&1
fi

if [[ ! -f spirv-cross/lib/libspirv-cross-c.a ]]; then
  rm -rf spirv-src spirv-build; mkdir spirv-src; tar xzf "dl/SPIRV-Cross-$SPIRV_CROSS.tar.gz" -C spirv-src --strip-components 1
  cmake -S spirv-src -B spirv-build "${CM[@]}" -DCMAKE_INSTALL_PREFIX="$D/spirv-cross" \
    -DCMAKE_MACOSX_BUNDLE=OFF -DSPIRV_CROSS_SHARED=OFF -DSPIRV_CROSS_STATIC=ON -DSPIRV_CROSS_CLI=OFF -DSPIRV_CROSS_ENABLE_TESTS=OFF > spirv-configure.log 2>&1
  cmake --build spirv-build -j"$J" > spirv-build.log 2>&1
  cmake --install spirv-build >> spirv-build.log 2>&1
fi

if [[ ! -f ffmpeg/lib/libavcodec.a || ! -f ffmpeg/lib/libnativ_rawdec.a ]]; then
  rm -rf ffmpeg ffmpeg-src; mkdir ffmpeg-src; tar xJf "dl/ffmpeg-$FFMPEG.tar.xz" -C ffmpeg-src --strip-components 1
  F="-arch arm64 -miphoneos-version-min=$MIN -isysroot $SDK"
  ( cd ffmpeg-src
    ./configure --prefix="$D/ffmpeg" --enable-cross-compile --target-os=darwin --arch=arm64 \
      --cc="$CLANG" --as="$CLANG" --host-cc="/usr/bin/xcrun --sdk macosx clang" \
      --extra-cflags="$F" --extra-ldflags="$F" \
      --enable-static --disable-shared --enable-pic --disable-everything --disable-programs --disable-doc --disable-network --disable-autodetect \
      --disable-avdevice --disable-avformat --disable-swscale --disable-swresample --disable-avfilter --disable-debug \
      --enable-decoder=h264 --enable-parser=h264 --enable-parser=hevc --enable-decoder=aac > ../ffmpeg-configure.log 2>&1
    make -j"$J" > ../ffmpeg-build.log 2>&1
    make install >> ../ffmpeg-build.log 2>&1
    "$CLANG" $F -O2 -I. -c "$HERE/../ffmpeg/rawdec.c" -o rawdec.o
    xcrun --sdk iphoneos ar rcs "$D/ffmpeg/lib/libnativ_rawdec.a" rawdec.o )
fi
mkdir -p spirv-cross/share/licenses ffmpeg/share/licenses
[[ -f spirv-src/LICENSE ]] && cp spirv-src/LICENSE spirv-cross/share/licenses/LICENSE
[[ -f ffmpeg-src/COPYING.LGPLv2.1 ]] && cp ffmpeg-src/LICENSE.md ffmpeg-src/COPYING.LGPLv2.1 ffmpeg/share/licenses/
for f in SDL3/lib/libSDL3.a spirv-cross/lib/libspirv-cross-c.a ffmpeg/lib/libavcodec.a ffmpeg/lib/libavutil.a ffmpeg/lib/libnativ_rawdec.a; do
  [[ -f $f ]] || { echo "MISSING $f"; exit 1; }
done
echo "iOS toolchain ready: $D (iOS $MIN, arm64; SDL3 $SDL, SPIRV-Cross $SPIRV_CROSS, FFmpeg $FFMPEG)"
