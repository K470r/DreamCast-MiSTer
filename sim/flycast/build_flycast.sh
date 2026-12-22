#!/bin/bash
# build_flycast.sh [carpeta]: baja Flycast (GPL-2, github.com/flyinghead/flycast) en una carpeta fuera del repo,
# lo compila como núcleo libretro sin Vulkan y compila fcref (el frontend sin ventana de este directorio).
# freetype no hace falta para el núcleo libretro, así que no se baja.
set -e
S=$(cd "$(dirname "$0")" && pwd)
F=${1:-$HOME/src/flycast}
if [ ! -d $F/.git ]; then git clone --depth 1 https://github.com/flyinghead/flycast.git $F; fi
cd $F
for m in $(git config --file .gitmodules --get-regexp path | awk '{print $2}' | grep -v freetype); do
	git submodule update --init --depth 1 $m 2>/dev/null || { want=$(git ls-tree HEAD $m | awk '{print $3}'); git -C $m fetch -q --depth 1 origin $want && git -C $m checkout -q $want; }
done
git -C core/deps/tinygettext submodule update --init --depth 1
cmake -B build-lr -DLIBRETRO=ON -DCMAKE_BUILD_TYPE=Release -DUSE_VULKAN=OFF >/dev/null
cmake --build build-lr -j${JOBS:-4}
g++ -O2 -std=c++17 -I$F/core/deps/libretro-common/include -o $S/fcref $S/fcref.cpp -lEGL -lGL -ldl -lz
echo "listo: $F/build-lr/flycast_libretro.so y $S/fcref"
