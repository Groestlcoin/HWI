#! /usr/bin/env bash

while [[ $# -gt 0 ]]; do
    case $1 in
        --trezor-1)
        build_trezor_1=1
        shift
        ;;
        --trezor-t)
        build_trezor_t=1
        shift
        ;;
        --ledger)
        build_ledger=1
        shift
        ;;
        --keepkey)
        build_keepkey=1
        shift
        ;;
        --groestlcoind)
        build_groestlcoind=1
        shift
        ;;
        --all)
        build_trezor_1=1
        build_trezor_t=1
        build_ledger=1
        build_keepkey=1
        build_groestlcoind=1
        shift
        ;;
    esac
done

# Makes debugging easier
set -ex

# Go into the working directory
mkdir -p work
cd work

# Pinned firmware versions
TREZOR_VERSION="core/v2.9.6"
KEEPKEY_VERSION="v7.10.0"
SPECULOS_VERSION="74f4d9afd430a5759838f19d2feb677cb5edd8ad"  # Requires Python >=3.10 (v0.25.11+); includes GCC 15 build fix


if [[ -n ${build_trezor_1} || -n ${build_trezor_t} ]]; then
    # Clone trezor-firmware if it doesn't exist, or update it if it does
    if [ ! -d "trezor-firmware" ]; then
        git clone --recursive --depth 1 --shallow-submodules --branch ${TREZOR_VERSION} https://github.com/trezor/trezor-firmware.git
        cd trezor-firmware
    else
        cd trezor-firmware
        git fetch

        # Determine if we need to pull. From https://stackoverflow.com/a/3278427
        UPSTREAM=${1:-'@{u}'}
        LOCAL=$(git rev-parse @)
        REMOTE=$(git rev-parse "$UPSTREAM")
        BASE=$(git merge-base @ "$UPSTREAM")

        if [ $LOCAL = $REMOTE ]; then
            echo "Up-to-date"
        elif [ $LOCAL = $BASE ]; then
            git pull
        fi
    fi

    # Remove .venv so that poetry can symlink everything correctly
    find . -type d -name ".venv" -exec rm -rf {} +

    if [[ -n ${build_trezor_1} ]]; then
        # Build trezor one emulator. This is pretty fast, so rebuilding every time is ok
        # But there should be some caching that makes this faster
        uv sync
        cd legacy
        export EMULATOR=1 TREZOR_TRANSPORT_V1=1 DEBUG_LINK=1 HEADLESS=1
        export CC=gcc-12
        uv run script/setup
        uv run script/cibuild
        # Delete any emulator.img file
        find . -name "emulator.img" -exec rm {} \;
        cd ..
    fi

    if [[ -n ${build_trezor_t} ]]; then
        # Pin the Rust nightly to the one trezor-firmware ${TREZOR_VERSION} expects
        # (see its shell.nix: rust-bin.nightly."2025-04-15"). The rolling "nightly"
        # channel has drifted and newer nightlies reject the firmware's
        # reexport_test_harness_main attribute with error E0658.
        TREZOR_RUST_NIGHTLY="nightly-2025-04-15"
        rustup toolchain install ${TREZOR_RUST_NIGHTLY}
        rustup default ${TREZOR_RUST_NIGHTLY}
        rustup component add rustfmt --toolchain ${TREZOR_RUST_NIGHTLY}
        rustup component add rust-src --toolchain ${TREZOR_RUST_NIGHTLY}-x86_64-unknown-linux-gnu
        # Build trezor t emulator. This is pretty fast, so rebuilding every time is ok
        # But there should be some caching that makes this faster
        git am ../../data/trezor-t-build.patch
        uv sync
        cd core
        uv run make build_unix
        # Delete any emulator.img file
        find . -name "trezor.flash" -exec rm {} \;
        cd ..
    fi
    cd ..
fi

if [[ -n ${build_keepkey} ]]; then
    poetry run pip install protobuf
    pip install protobuf
    # Clone keepkey firmware if it doesn't exist, or update it if it does
    keepkey_setup_needed=false
    if [ ! -d "keepkey-firmware" ]; then
        git clone --recursive --depth 1 --shallow-submodules --branch ${KEEPKEY_VERSION} https://github.com/keepkey/keepkey-firmware.git
        cd keepkey-firmware
        keepkey_setup_needed=true
    else
        cd keepkey-firmware
        cd deps/googletest
        git reset --hard HEAD~1 # Undo git-am for checking and updating
        cd ../..
        git reset --hard HEAD~1 # Undo git-am for checking and updating
        git fetch

        # Determine if we need to pull. From https://stackoverflow.com/a/3278427
        UPSTREAM=${1:-'@{u}'}
        LOCAL=$(git rev-parse @)
        REMOTE=$(git rev-parse "$UPSTREAM")
        BASE=$(git merge-base @ "$UPSTREAM")

        if [ $LOCAL = $REMOTE ]; then
            echo "Up-to-date"
        elif [ $LOCAL = $BASE ]; then
            git pull
            keepkey_setup_needed=true
        fi
    fi
    # Apply patches to make simulator build
    git am ../../data/keepkey-build.patch
    cd deps/googletest
    git am ../../../../data/keepkey-googletest.patch
    cd ../../

    # Build the simulator. This is cached, but it is also fast
    if [ "$keepkey_setup_needed" == true ] ; then
        git clean -ffdx
        git clone https://github.com/nanopb/nanopb.git -b nanopb-0.3.9.4
    fi
    cd nanopb
    git am ../../../data/nanopb-deprecated-mode.patch
    cd generator/proto
    make
    cd ../../../
    export PATH=$PATH:`pwd`/nanopb/generator
    cmake -C cmake/caches/emulator.cmake . -DNANOPB_DIR=nanopb/ -DPROTOC_BINARY=/usr/local/bin/protoc -DCMAKE_POLICY_VERSION_MINIMUM=3.5
    make
    # Delete any emulator.img file
    find . -name "emulator.img" -exec rm {} \;
    cd ..
fi

if [[ -n ${build_ledger} ]]; then
    # Clone ledger simulator Speculos if it doesn't exist, or update it if it does
    if [ ! -d "speculos" ]; then
        git clone --recursive --depth 1 --shallow-submodules --revision ${SPECULOS_VERSION} https://github.com/LedgerHQ/speculos.git
    else
        pushd speculos
        git fetch

        # Determine if we need to pull. From https://stackoverflow.com/a/3278427
        UPSTREAM=${1:-'@{u}'}
        LOCAL=$(git rev-parse @)
        REMOTE=$(git rev-parse "$UPSTREAM")
        BASE=$(git merge-base @ "$UPSTREAM")

        if [ $LOCAL = $REMOTE ]; then
            echo "Up-to-date"
        elif [ $LOCAL = $BASE ]; then
            git pull
        fi
        popd
    fi

    poetry run pip install -e ./speculos
    pip install -e ./speculos

    cd speculos

    # Build the simulator. This is cached, but it is also fast
    mkdir -p build
    cmake -Bbuild -S .
    make -C build/

    cd ..
fi

if [[ -n ${build_groestlcoind} ]]; then
    # Clone groestlcoind if it doesn't exist, or update it if it does
    groestlcoind_setup_needed=false
    if [ ! -d "groestlcoin" ]; then
        git clone https://github.com/groestlcoin/groestlcoin.git
        cd groestlcoin
        groestlcoind_setup_needed=true
    else
        cd groestlcoin
        git reset --hard origin/master
        git fetch

        # Determine if we need to pull. From https://stackoverflow.com/a/3278427
        UPSTREAM=${1:-'@{u}'}
        LOCAL=$(git rev-parse @)
        REMOTE=$(git rev-parse "$UPSTREAM")
        BASE=$(git merge-base @ "$UPSTREAM")

        if [ $LOCAL = $REMOTE ]; then
            echo "Up-to-date"
        elif [ $LOCAL = $BASE ]; then
            git pull
            groestlcoind_setup_needed=true
        fi
    fi

    # Build groestlcoind. This is super slow, but it is cached so it runs fairly quickly.
    pushd depends
    make -j $(nproc) NO_QT=1 NO_QR=1 NO_ZMQ=1 NO_UPNP=1 NO_NATPMP=1 NO_USDT=1
    popd

    # Do the build
    cmake -B build --toolchain depends/x86_64-pc-linux-gnu/toolchain.cmake -DBUILD_TESTS=OFF -DBUILD_BENCH=OFF
    cmake --build build -j $(nproc) --target groestlcoind
fi
