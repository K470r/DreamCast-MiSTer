#!/bin/bash
# build_sh_elf.sh: cadena sh-elf para Dreamcast (binutils 2.42, gcc 14.2.0, newlib 4.4.0) con los parches de
# KallistiOS, tomando las fuentes de los paquetes de Ubuntu 24.04 (binutils-source, gcc-14-source, newlib-source),
# para entornos donde los espejos de GNU no se alcanzan. Donde sí se alcanzan, lo normal es utils/kos-chain de KOS.
#   sudo apt-get install binutils-source gcc-14-source newlib-source libgmp-dev libmpfr-dev libmpc-dev libisl-dev texinfo
#   KOS=~/src/kos ./build_sh_elf.sh      (KOS: un clon de github.com/KallistiOS/KallistiOS, por sus parches)
set -e
P=${PREFIX:-/opt/toolchains/dc/sh-elf}; KOS=${KOS:-$HOME/src/kos}; KC=$KOS/utils/kos-chain; W=${WORK:-$HOME/build/shchain}
mkdir -p $W; cd $W
[ -d binutils-2.42 ] || tar xf /usr/src/binutils/binutils-2.42.tar.xz
if [ ! -f gcc-14.2.0/.patched ]; then rm -rf gcc-14.2.0; tar xf /usr/src/gcc-14/gcc-14.2.0.tar.xz; cd gcc-14.2.0; patch -p1 < $KC/patches/historical/gcc-14.2.0-kos.diff; cp $KC/patches/gcc/gthr-kos.h libgcc/gthr-kos.h; cp $KC/patches/gcc/gthr-kos.h libgcc/config/sh/gthr-kos.h; sed -i "s#\$(srcdir)/config/sh/fake-kos.S#\$(srcdir)/config/fake-kos.c#" libgcc/config/sh/t-sh; cp $KC/patches/gcc/gthr-kos.h libgcc/config/sh/gthr-kos.h; sed -i "s#\$(srcdir)/config/sh/fake-kos.S#\$(srcdir)/config/fake-kos.c#" libgcc/config/sh/t-sh; cp $KC/patches/gcc/fake-kos.c libgcc/config/fake-kos.c; touch .patched; cd $W; fi
if [ ! -f newlib-4.4.0.20231231/.patched ]; then rm -rf newlib-4.4.0.20231231; tar xf /usr/src/newlib/newlib-4.4.0.20231231.tar.xz; cd newlib-4.4.0.20231231; mkdir -p newlib/libc/machine/sh/sys; cp $KOS/include/sys/lock.h newlib/libc/machine/sh/sys/lock.h; cp $KOS/include/sys/lock.h newlib/libc/include/sys/lock.h; patch -p1 < $KC/patches/historical/newlib-4.4.0.20231231-kos.diff; touch .patched; cd $W; fi
export PATH=$P/bin:$PATH
ML="--with-multilib-list=m4-single-only,m4-single,m4 --with-endian=little --with-cpu=m4-single"
if [ ! -x $P/bin/sh-elf-as ]; then rm -rf $W/b-binutils; mkdir $W/b-binutils; cd $W/b-binutils; ../binutils-2.42/configure --target=sh-elf --prefix=$P --disable-werror --disable-nls; make -j4; make install; fi
if [ ! -x $P/bin/sh-elf-gcc ]; then rm -rf $W/b-gcc1; mkdir $W/b-gcc1; cd $W/b-gcc1; ../gcc-14.2.0/configure --target=sh-elf --prefix=$P --without-headers --with-newlib --enable-languages=c --disable-libssp --disable-tls --disable-nls --disable-werror $ML; make -j4 all-gcc all-target-libgcc; make install-gcc install-target-libgcc; fi
if [ ! -f $P/sh-elf/lib/libc.a ]; then rm -rf $W/b-newlib; mkdir $W/b-newlib; cd $W/b-newlib; ../newlib-4.4.0.20231231/configure --target=sh-elf --prefix=$P --disable-newlib-supplied-syscalls --enable-newlib-multithread --disable-nls; make -j4; make install; fi
# encabezados de KOS en newlib como hace kos-chain (fixup-newlib): libgcc con hilos kos y g++ los necesitan
NI=$P/sh-elf/include; KI=$KOS/include
fixup() { mkdir -p $NI/sys $NI/machine; cp $KI/pthread.h $NI/; cp $KI/sys/_pthreadtypes.h $KI/sys/dirent.h $NI/sys/; cp $KI/machine/time.h $NI/machine/; ln -nsf $KI/kos $NI/kos; }
[ -f $P/sh-elf/lib/libc.a ] && fixup
if [ ! -x $P/bin/sh-elf-g++ ]; then rm -rf $W/b-gcc2; mkdir $W/b-gcc2; cd $W/b-gcc2; ../gcc-14.2.0/configure --target=sh-elf --prefix=$P --with-newlib --enable-languages=c,c++ --enable-threads=kos --disable-libssp --disable-tls --disable-nls --disable-werror $ML; make -j4; make install; fi
echo SHCHAIN_DONE
