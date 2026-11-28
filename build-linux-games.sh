#!/usr/bin/env bash
# Build two native games using the SDK from an existing GPi Zero KNULLI build.
set -euo pipefail
if [[ ${1:-} != --inside ]]; then
  self=$(realpath "${BASH_SOURCE[0]}")
  build="$HOME/knulli-gpi-build/source/output/gpi-zero"
  work="$HOME/knulli-gpi-build/linux-games"
  [[ -x "$build/host/bin/arm-buildroot-linux-gnueabihf-g++" ]] || { echo "Finish building the GPi Zero toolchain first."; exit 1; }
  mkdir -p "$work"
  cd "$work"
  checkout() {
    local dir=$1 url=$2 rev=$3
    if [[ ! -d "$dir" ]]; then
      git clone --no-checkout "$url" "$dir"
    fi
    git -C "$dir" cat-file -e "$rev^{commit}" || git -C "$dir" fetch origin "$rev"
    git -C "$dir" archive "$rev" | tar -x -C "$4"
  }
  # Patch disposable source copies; repeated runs also work after a failed compile.
  session=$(mktemp -d "$work/build.XXXXXX")
  mkdir -p "$session/bubble" "$session/racer"
  checkout bubble.git https://github.com/dchau360/frozen-bubble-sdl2.git c3fcbad880827662c4bc9cb5cb85423c4269a20a "$session/bubble"
  checkout racer.git https://github.com/RKSimon/extremetuxracer.git ff576bc46ea92093b35d708ad657aa994a6789d2 "$session/racer"
  docker run --rm --user "$(id -u):$(id -g)" -v "$build:/gpi-zero:ro" \
    -v "$session:/games" -v "$self:/build-games.sh:ro" \
    -w /games knulli/knulli-build bash /build-games.sh --inside
  mv "$session/GPi-Linux-Games.zip" "$work/GPi-Linux-Games.zip"
  echo "Extract the contents of this ZIP into SHARE/roms/ports:"
  echo "$work/GPi-Linux-Games.zip"
  exit
fi
export CCACHE_DISABLE=1
export PATH="/gpi-zero/host/bin:$PATH"
cc=arm-buildroot-linux-gnueabihf-gcc
cxx=arm-buildroot-linux-gnueabihf-g++
sysroot=$("$cc" -print-sysroot)
export PKG_CONFIG_SYSROOT_DIR="$sysroot"
export PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig:$sysroot/usr/share/pkgconfig"
unset PKG_CONFIG_PATH
mkdir -p 'ports/linux-games/bubble/bin' 'ports/linux-games/bubble/share' 'ports/linux-games/racer'
python3 - <<'PY'
from pathlib import Path
p=Path("bubble/src/frozenbubble.cpp")
s=p.read_text().replace("resolution.x, resolution.y, fullscreen);","320, 240, fullscreen | SDL_WINDOW_FULLSCREEN_DESKTOP);")
s=s.replace("    // Suppress SDL_LOG_CATEGORY_ERROR", "    if (!renderer) renderer = SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);\n    // Suppress SDL_LOG_CATEGORY_ERROR")
p.write_text(s)
p=Path("racer/winsys.cpp")
s=p.read_text()
def span(start,end,text):
    global s
    a=s.index(start);b=s.index(end,a)
    s=s[:a]+text+s[b:]
span("#if defined(HAVE_GL_GLES1)", "CWinsys Winsys;", "")
span("Uint32 window_flags =", "SDL_GetWindowSize(window", """Uint32 window_flags = SDL_WINDOW_OPENGL | SDL_WINDOW_FULLSCREEN_DESKTOP;
    window = SDL_CreateWindow(WINDOW_TITLE, 0, 0, 320, 240, window_flags);
    if (!window) { fprintf(stderr, "%s\\n", SDL_GetError()); exit(1); }
    """)
span("#if !defined(HAVE_GL_GLES1)", "context = SDL_GL_CreateContext(window);", """SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_ES);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 1);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 1);
    SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE, 16);
    SetupVideoMode(MakeRes(320, 240));
    """)
s=s.replace("context = SDL_GL_CreateContext(window);","context = SDL_GL_CreateContext(window);\n    if (!context) { fprintf(stderr, \"%s\\n\", SDL_GetError()); exit(1); }")
span("#if defined(HAVE_GL_GLES1)", "    SDL_Quit ();", "    SDL_GL_DeleteContext(context);\n    SDL_DestroyWindow(window);\n")
span("#if defined(HAVE_GL_GLES1)", "\n}", "    SDL_GL_SwapWindow(window);")
s=s.replace("SetupVideoMode (param.res_type);\n\t\t\t\t\tReshape", "Reshape")
s=s.replace("#define USE_JOYSTICK true","#define USE_JOYSTICK false") # .sh.keys supplies menu and race controls
p.write_text(s)
p=Path("racer/bh.h");p.write_text(p.read_text().replace('#include "SDL2/SDL_syswm.h"','').replace('#include <EGL/egl.h>',''))
p=Path("racer/ft_font.h");p.write_text(p.read_text().replace('#ifndef __gl_h_', '#if !defined(__gl_h_) && !defined(HAVE_GL_GLES1)'))
PY
pc=/gpi-zero/host/bin/pkg-config
cd bubble
"$cc" -O2 -c third_party/iniparser/dictionary.c third_party/iniparser/iniparser.c
sources=(src/*.cpp)
native=()
for src in "${sources[@]}"; do [[ $src == *_wasm.cpp ]] || native+=("$src"); done
"$cxx" -O2 -std=gnu++17 -pthread -DDATA_DIR='"./share/frozen-bubble"' -Ithird_party/iniparser \
  $("$pc" --cflags sdl2 SDL2_image SDL2_ttf SDL2_mixer) "${native[@]}" dictionary.o iniparser.o \
  $("$pc" --libs sdl2 SDL2_image SDL2_ttf SDL2_mixer) -latomic -o ../ports/linux-games/bubble/bin/frozen-bubble
cp -a share ../ports/linux-games/bubble/share/frozen-bubble
cp COPYING AUTHORS ../ports/linux-games/bubble/
cd ../racer
gl=-lGLESv1_CM
if [[ ! -e "$sysroot/usr/lib/libGLESv1_CM.so" ]]; then gl=-lGLESv2; fi
make -j4 CXX="$cxx" LD="$cxx" GLES=1 CXXFLAGS="-std=gnu++11 -O2 -DOS_LINUX -DHAVE_GL_GLES1 $("$pc" --cflags freetype2 sdl2 SDL2_image SDL2_mixer)" \
  LDFLAGS="$("$pc" --libs freetype2 sdl2 SDL2_image SDL2_mixer) $gl -lm"
cp -a etr data COPYING ../ports/linux-games/racer/
cd ../ports
cat > 'Frozen Bubble.sh' <<'LAUNCH'
#!/bin/sh
cd "$(dirname "$0")/linux-games/bubble" || exit 1
exec ./bin/frozen-bubble
LAUNCH
cat > 'Extreme Tux Racer.sh' <<'LAUNCH'
#!/bin/sh
cd "$(dirname "$0")/linux-games/racer" || exit 1
exec ./etr
LAUNCH
chmod +x ./*.sh
python3 - <<'PY'
from pathlib import Path
import json,zipfile
keys={'up':'UP','down':'DOWN','left':'LEFT','right':'RIGHT','a':'ENTER','b':'SPACE','x':'ESC','start':'ENTER'}
Path("Extreme Tux Racer.sh.keys").write_text(json.dumps({"actions_player1":[{"trigger":k,"type":"key","target":"KEY_"+v} for k,v in keys.items()]},indent=2))
with zipfile.ZipFile('../GPi-Linux-Games.zip','w',zipfile.ZIP_DEFLATED) as z:
    for p in sorted(Path('.').rglob('*')):
        if p.is_file(): z.write(p)
PY
