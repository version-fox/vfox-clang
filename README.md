# vfox-clang

[中文](README_CN.md) | [English](README.md)

[Clang](https://clang.llvm.org/) plugin for [vfox](https://vfox.dev/). The clang
packages come from [conda-forge](https://conda-forge.org/), installed by
[pixi](https://pixi.sh/), so `vfox search clang` lists the versions conda-forge publishes for
your platform. Not every platform has every version; see [Platforms](#platforms).

## Requirements

- [vfox](https://github.com/version-fox/vfox) 0.5.1 or later. Linking clang that is already on the machine
  (`vfox link --detect clang`) needs vfox 1.1.0 or later; see [docs/link.md](docs/link.md).
- Linux (x86_64, arm64), macOS (x86_64, arm64) or Windows (x86_64, arm64).
- Network access to GitHub and conda-forge while installing. See [Mirrors](#mirrors)
  for networks where they are slow or blocked.

## Install

After installing [vfox](https://github.com/version-fox/vfox), add the plugin:

``` shell
vfox add clang
```

List the versions and pick one:

``` shell
vfox search clang
```

vfox keeps a plain search for 12 hours. With vfox 1.1.1 or later, fetch the list again with:

``` shell
vfox search clang --no-cache
```

`vfox search clang -- --no-cache` works on every supported vfox version; the `--` is
required only by vfox 1.1.0 and earlier. See
[docs/troubleshooting.md](docs/troubleshooting.md#the-list-does-not-refresh) for the
cache behavior of each version.

Install the latest version with the `latest` tag, or a version from the list:

``` shell
vfox install clang@latest
vfox install clang@22.1.3
vfox use clang@22.1.3
```

The newest version in the list is marked `latest`.

On macOS, the plugin asks pixi to install conda-forge's `ld64` in clang's environment.
The linker stays off your shell's `PATH`. Check the [macOS limitations](#macos-limitations)
before picking an older release.
If an existing install fails with `-lto_library library filename must be 'libLTO.dylib'`,
update the plugin and reinstall that version, for example `vfox install --reinstall clang@17.0.6`.

After `vfox migrate` or a move of the vfox home, reinstall each clang version
installed by the plugin, for example `vfox install --reinstall --yes clang@23.1.7`.
The [launchers still point to the old directory](docs/troubleshooting.md#clang-stops-working-after-a-move).

## C++

`clang++` is installed with `clang`, in the same version. It uses the C++ standard library of this table.
The oldest and the newest release of each major version were tried with a small program:

| Platform | C++ standard library | Versions that built the program |
| :------- | :------------------- | :------------------------------ |
| Linux    | installed with clang, from conda-forge | 19.1.0 and later; for older ones see below |
| macOS    | the one of Xcode | 19.1.0 and later; for older ones see below |
| Windows  | the one of Visual Studio; install its C++ build tools | 22.1.0 and later with Visual Studio 2026 (MSVC 14.52), which refuses older ones |

Clang 18 and older on Linux need the C++ library of the system. Install your distribution's `g++` and name it
to `clang++`. On Debian 13 (x86_64) this worked for 9.0.1 to 18.1.8:

``` shell
clang++ --gcc-toolchain=/usr --sysroot=/ main.cpp -o main
```

A program built on Linux with 19.1.0 to 20.1.7 or 21.1.0 to 21.1.6 loads the `libstdc++` of the system. Where that
one is older, as on Debian 12 and Ubuntu 22.04, the program stops with ``version `GLIBCXX_3.4.32' not found``.
Put the library into the program instead:

``` shell
clang++ -static-libstdc++ main.cpp -o main
```

Some versions on Linux build nothing, C included, when the install path has a space
([#51](https://github.com/version-fox/vfox-clang/issues/51)).

The C++ library of a new Xcode refuses many older versions of clang on macOS.
C programs do not use it. These were tried:

| Xcode | Target | Built the program | Did not build it |
| :---- | :----- | :---------------- | :--------------- |
| 26.6  | arm64  | 13.0.1, 16.0.6, 17.0.6, 18.1.8 | 9.0.1, 11.0.0, 12.0.1, 13.0.0, 14.0.6, 15.0.7, 16.0.0–16.0.5, 17.0.1–17.0.5, 18.1.1 |
| 16.4  | arm64  | 13.0.1, 16.0.0, 16.0.6, 17.0.1, 17.0.2, 17.0.6, 18.1.1, 18.1.8 | 14.0.6, 15.0.7 |
| 16.4  | x86_64 | 16.0.0, 16.0.6, 17.0.6, 18.1.1, 18.1.8 | the oldest and the newest of 9 to 15; 17.0.1, which builds no C either (see [macOS limitations](#macos-limitations)) |

## Use a clang that is already installed

If LLVM is already on the machine, for example from Homebrew, the LLVM installer, apt or
Visual Studio, vfox can use it without downloading another copy:

``` shell
vfox link --detect clang
```

The plugin looks in the usual places for each platform and lists what it finds. See
[docs/link.md](docs/link.md) for the places and the rules.

## Environment variables

| Environment variables | Default value         | Description                                                |
| :-------------------- | :-------------------- | :--------------------------------------------------------- |
| Conda_Forge           | `conda-forge`         | conda channel that clang is installed from                 |
| GITHUB_URL            | `https://github.com/` | GitHub base URL, for the version list and for pixi         |

Usage:

``` shell
export Conda_Forge=https://prefix.dev/conda-forge
export GITHUB_URL=https://mirror.example.com/https://github.com/
```

Some macOS packages miss system headers such as `stdio.h`. If `SDKROOT` is unset, the plugin
uses `xcrun --show-sdk-path` for clang 10–12, 13.0.0, 14–15, 16.0.0–16.0.5, 17.0.1–17.0.5
and 18.1.1–18.1.7.
Other compilers in the same shell also read `SDKROOT`. To limit the setting to one
command, use `vfox exec clang@15.0.7 -- clang -c t.c`.

## Mirrors

`GITHUB_URL` moves the GitHub downloads the plugin makes to a mirror: the version list
(`<GITHUB_URL>/version-fox/vfox-clang/releases/manifest`), and the pixi archive and the
`.sha256` file that pixi publishes next to it (`<GITHUB_URL>/prefix-dev/pixi/releases/latest/download/…`).
The plugin checks the archive against that SHA-256. A mirror that answers the `.sha256` address
with neither the file nor a 404 stops the install; see
[troubleshooting](docs/troubleshooting.md#failed-to-get-the-sha-256-of-the-archive).
`Conda_Forge` is the conda channel that pixi installs clang from, and may be a mirror of
conda-forge such as `https://prefix.dev/conda-forge`. Set them before the command that needs them.

## Platforms

| Platform     | Architecture | pixi archive                                    |
| :----------- | :----------- | :---------------------------------------------- |
| Linux        | x86_64       | `pixi-x86_64-unknown-linux-musl.tar.gz`         |
| Linux        | arm64        | `pixi-aarch64-unknown-linux-musl.tar.gz`        |
| macOS        | x86_64       | `pixi-x86_64-apple-darwin.tar.gz`               |
| macOS        | arm64        | `pixi-aarch64-apple-darwin.tar.gz`              |
| Windows      | x86_64       | `pixi-x86_64-pc-windows-msvc.zip`               |
| Windows      | arm64        | `pixi-aarch64-pc-windows-msvc.zip`              |

Install paths may contain spaces, as a Windows user profile or a macOS account name
often does.

`vfox search clang` lists the versions that conda-forge publishes for the platform you are on, so some
platforms list fewer. On Windows arm64 the list may hold only the newest version. A platform
without a pixi archive lists nothing; see [troubleshooting](docs/troubleshooting.md#unsupported-platform-x-y).

### macOS limitations

A package can install successfully even when its linker cannot build a usable program.
These versions failed a C build or run on macOS 27.0.1 with Xcode 27.3 and pixi 0.87.0:

| Package | Clang versions | What failed |
| :------ | :------------- | :---------- |
| `osx-64` | 9.0.1, 10.0.0 | The bundled linker could not read the SDK's `libSystem.tbd`. |
| `osx-64` | 13.0.0, 14.0.0, 15.0.0–15.0.4, 17.0.1 | Clang still called Apple's linker, which rejected the versioned libLTO filename. |
| `osx-arm64` | 11.0.0, 11.0.1, 12.0.0 | With a space in the install path, the linker left an unsigned executable and macOS stopped it at launch. |

The tests ran on Apple silicon, using Rosetta for `osx-64`. Results can vary with the SDK
and the package builds pixi selects. Clang 17.0.6 built and ran the same program on both targets.
See the [macOS link test](docs/e2e.md#macos) to check a local setup.

## Documentation

- [Changelog](docs/changes.md)
- [Using a system clang](docs/link.md)
- [Troubleshooting](docs/troubleshooting.md)
- [Development](docs/development.md) and [end-to-end tests](docs/e2e.md)

## Releasing this plugin

Maintainers can publish from **Actions → Plugin → Run workflow** on the default
branch by entering a stable plugin version without the `v` prefix. The shared
workflow updates `metadata.lua`, creates the version commit and tag, and publishes
the ZIP and manifest in this repository. No local tag or extra release token is
needed. Pull requests run checks only; a PR title does not trigger publication.

Existing version-tag pushes are supported when `PLUGIN.version` already matches
the tag. If publication fails, re-run the original failed job to resume it.

The workflow follows the shared `@v1` release-tool version. Updating the tool does
not release this plugin. See the [shared workflow documentation](https://github.com/version-fox/plugin-manifest-action)
for the package contract and first-rollout requirements.

## License

[Apache License 2.0](LICENSE)
