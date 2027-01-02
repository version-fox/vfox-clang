# Changes

[中文](zh-CN/changes.md) | [English](changes.md)

What changed in each release, as a user notices it. GitHub's release pages list the pull requests.

## Unreleased

### Added

- `vfox link --detect clang` finds the clang that [mise](https://mise.jdx.dev) installed, both mise's
  own and one that mise installed through this plugin. See [link.md](link.md)
  ([#44](https://github.com/version-fox/vfox-clang/issues/44)).

### Fixed

- mise can install clang through this plugin, with `mise use vfox:version-fox/vfox-clang`. Before, the
  install stopped with `attempt to call field 'setenv' (a nil value)`
  ([#43](https://github.com/version-fox/vfox-clang/issues/43)).
- `vfox search clang` lists 22.1.4 to 22.1.8 and 23.1.0 to 23.1.5, and they can be installed. The
  version list had skipped every version that was not the newest one when it was updated. It is fixed
  for 0.5.5 too, as the plugin downloads the list
  ([#27](https://github.com/version-fox/vfox-clang/issues/27)).
- On macOS, the plugin requests `ld64` for every clang install and finds the SDK for additional
  releases when `SDKROOT` is unset. Some older packages still fail to link or run.
  See [macOS limitations](../README.md#macos-limitations)
  ([#39](https://github.com/version-fox/vfox-clang/issues/39)).
- On macOS, clang 14 and 15 can now find system headers such as `stdio.h`. If `SDKROOT` is unset,
  the plugin uses the SDK path reported by `xcrun` ([#40](https://github.com/version-fox/vfox-clang/issues/40)).
- On Alpine and other Linux systems with musl, `vfox install clang` and `vfox search clang` stop with a
  message that names glibc and `vfox link --detect clang`. Before, the install ended in a Lua stack
  traceback on x86_64, and on arm64 it reported success for a clang that could not start
  ([#29](https://github.com/version-fox/vfox-clang/issues/29)). See
  [troubleshooting.md](troubleshooting.md#unsupported-system-conda-forges-clang-needs-glibc).
- Older vfox releases, such as 0.6.10 to 0.10.0, no longer crash when the plugin refuses an install, for
  example of a version that `vfox search clang` does not list.

## 0.5.5 (2026-11-24)

### Added

- Windows arm64: the plugin installs clang there, from pixi's `pixi-aarch64-pc-windows-msvc.zip` and
  conda-forge's `win-arm64` packages ([#18](https://github.com/version-fox/vfox-clang/issues/18)).
  See [Platforms](../README.md#platforms).

### Changed

- `vfox search clang` lists the versions that conda-forge publishes for the platform you are on, not one
  list for every platform. On macOS arm64 it no longer lists 10.0.0 and 10.0.1, which conda-forge does not
  publish there; on Windows arm64 it lists only the latest version. On a platform without a pixi archive it
  lists nothing.
- A version the platform does not list is refused with a message that says so, and no stack traceback.

### Fixed

- An unsupported platform stops the install with a message that names the platform and the supported
  ones, and no Lua stack traceback ([#17](https://github.com/version-fox/vfox-clang/issues/17)). See
  [troubleshooting.md](troubleshooting.md#unsupported-platform-x-y).

## 0.5.4 (2026-11-23)

### Fixed

- pixi's archive is checked against the SHA-256 that pixi publishes next to it, before vfox unpacks it.
  Before, the install printed `Checksum is not provided` and skipped the check
  ([#14](https://github.com/version-fox/vfox-clang/issues/14)). A release that publishes no SHA-256 still
  installs, with that warning. If the SHA-256 cannot be read, the install stops; see
  [troubleshooting.md](troubleshooting.md#failed-to-get-the-sha-256-of-the-archive).

## 0.5.3 (2026-11-22)

### Added

- `vfox link --detect clang` finds the LLVM installations already on the machine and links them, so
  vfox uses them instead of downloading another copy. It needs vfox 1.1.0 or later. See [link.md](link.md).
- Tests for the plugin: offline hook tests run by `vfox plugin test`, a shell test that runs the
  install command through the real `/bin/sh`, and end-to-end suites on Ubuntu 26.04 containers and on
  the Windows runner. See [development.md](development.md) and [e2e.md](e2e.md).
- Checks in CI: Lua formatting and types, Go formatting, vet and unit tests, workflow lint, and
  license headers. Dependabot keeps the actions, the Go module and the Docker image up to date.
- A development container in `.devcontainer/`, with the tools the checks use at the versions CI pins and
  the Docker CLI, so the end-to-end suite can run from inside it. See [development.md](development.md#development-container).
- Documentation in English and Chinese: the README, [using a system clang](link.md),
  [troubleshooting](troubleshooting.md), [development](development.md), [end-to-end tests](e2e.md),
  and this changelog.

### Fixed

- `vfox search clang -- --no-cache` removes vfox's cache file for the list, which is
  `.available.cache`, and prints the list. Earlier releases removed a file that vfox never creates, and
  they exited before printing anything ([#3](https://github.com/version-fox/vfox-clang/issues/3)).
  vfox keeps each result under the arguments and writes the cache back after the call, so a
  plain search may keep the previous list until the cache expires; see
  [troubleshooting.md](troubleshooting.md#the-list-does-not-refresh).
- The README shows `vfox search clang -- --no-cache`. `vfox search clang --no-cache` fails with
  vfox 1.1.0 and 1.0.13 ([vfox#808](https://github.com/version-fox/vfox/issues/808)).
- A failed install no longer leaves a `.installing` marker and a partial `v-<version>` directory:
  the hooks raise an error instead of calling `os.exit`, so vfox cleans up
  ([#4](https://github.com/version-fox/vfox-clang/issues/4)).
- The pixi command quotes its program and arguments, on Unix and Windows, so an install works in a
  HOME that contains a space ([#5](https://github.com/version-fox/vfox-clang/issues/5)).
- A failed HTTP request reports its cause: a status other than 200 names the status, a manifest
  without a version list says so, and a network error keeps its message. None of them raises a Lua
  error about a nil value any more ([#6](https://github.com/version-fox/vfox-clang/issues/6)).
- macOS is recognised. vfox reports `darwin`, and the plugin checked for `macos`, so every macOS
  install stopped with `Unsupported environment` ([#7](https://github.com/version-fox/vfox-clang/issues/7)).
- The version list tool is built from its source in the Update version list workflow, and the
  23 MB binary is no longer committed. The tool's regular expression stops at the first `<code>`
  block, as the plugin's does ([#8](https://github.com/version-fox/vfox-clang/issues/8)).
- Source files carry the Apache 2.0 license header.
