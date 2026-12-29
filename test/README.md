# HWI Tests

## Running the tests

This folder contains test cases for HWI. To run these tests, `hwilib` will need to be installed to your python environment. You can install it by running `pip install -e .` in the repository root.

- `test_base58.py` tests Base58 and Groestlcoin Base58Check serialization.
- `test_bech32.py` tests Bech32 serialization. This is taken from the [reference implementation](https://github.com/sipa/bech32/blob/master/ref/python/tests.py).
- `test_bip32.py` tests BIP 32 extended key serialization and derivation.
- `test_descriptor.py` tests output descriptor parsing.
- `test_psbt.py` tests PSBT serialization. It implements the BIP 174 and BIP 370 test vectors.
- `test_trezor.py` tests the command line interface and the Trezor implementation using the Trezor One and Trezor Model T emulators.
- `test_keepkey.py` tests the command line interface and the KeepKey implementation using the KeepKey emulator.
- `test_ledger.py` tests the command line interface and the Ledger implementation using the legacy btchip API and the Groestlcoin app in Speculos.
- `test_udevrules.py` tests udev rule installation on Linux.

The device tests also use `groestlcoind` (Groestlcoin Core's regtest mode).

`setup_environment.sh` will build the selected emulator, simulator, and `groestlcoind`. Run it from the `test/` directory with one or more of the following options:

- `--trezor-1`
- `--trezor-t`
- `--keepkey`
- `--ledger`
- `--groestlcoind`
- `--all`

Artifacts are built into `test/work/`.

`run_tests.py` runs the tests. By default it runs the non-device tests. Device tests can be run by passing the corresponding option (`--trezor-1`, `--trezor-t`, `--keepkey`, `--ledger`), and `--all` enables all of them. When running device tests, `groestlcoind` is started automatically from `--groestlcoind` (default `work/groestlcoin/build/bin/groestlcoind`).

```shell
cd test
./setup_environment.sh --trezor-1 --keepkey --ledger --groestlcoind
./run_tests.py
./run_tests.py --trezor-1
```
