#!/bin/bash
# build_sh_elf_min.sh: cadena sh-elf sin KallistiOS (binutils 2.42, gcc 14.2.0 con C y C++, newlib 4.4.0), para las
# pruebas sin sistema operativo de sim/dc/tests/bare y sim/dc/tests/sh4zam. Más corta que build_sh_elf.sh: sin parches,
# con newlib dentro del árbol de gcc y todo en precisión simple (-m4-single-only). Unos 25 minutos con 4 núcleos.
#   sudo apt-get install binutils-source gcc-14-source newlib-source libgmp-dev libmpfr-dev libmpc-dev libisl-dev texinfo bison flex
#   PREFIX=/opt/shz ./build_sh_elf_min.sh      y luego CROSS=/opt/shz/bin/sh-elf-
set -e
P=${PREFIX:-/opt/shz}; W=${WORK:-$HOME/build/shmin}; J=${J:-4}
mkdir -p $W; cd $W; export PATH=$P/bin:$PATH
[ -d binutils-2.42 ] || tar xf /usr/src/binutils/binutils-2.42.tar.xz
[ -d gcc-14.2.0 ] || tar xf /usr/src/gcc-14/gcc-14.2.0.tar.xz
[ -d newlib-4.4.0.20231231 ] || tar xf /usr/src/newlib/newlib-4.4.0.20231231.tar.xz
if [ ! -x $P/bin/sh-elf-as ]; then
	mkdir -p bb; cd bb; ../binutils-2.42/configure --target=sh-elf --prefix=$P --disable-werror --disable-nls --disable-gdb
	make -j$J MAKEINFO=true; make install MAKEINFO=true; cd ..
fi
for d in newlib libgloss; do ln -sfn ../newlib-4.4.0.20231231/$d gcc-14.2.0/$d; done
mkdir -p bg; cd bg
[ -f Makefile ] || ../gcc-14.2.0/configure --target=sh-elf --prefix=$P --with-newlib --enable-languages=c,c++ --disable-threads --disable-libssp \
	--disable-tls --disable-nls --disable-werror --disable-libstdcxx-pch --with-multilib-list=m4-single-only,m4-single --with-endian=little --with-cpu=m4-single-only
# gcc 14 da error donde newlib 4.4 declara funciones sin prototipo
F="-O2 -g0 -Wno-implicit-function-declaration -Wno-implicit-int -Wno-int-conversion"
make -j$J MAKEINFO=true CFLAGS_FOR_TARGET="$F" CXXFLAGS_FOR_TARGET="-O2 -g0"
make install MAKEINFO=true CFLAGS_FOR_TARGET="$F" CXXFLAGS_FOR_TARGET="-O2 -g0"
echo "listo: $P/bin/sh-elf-gcc"
