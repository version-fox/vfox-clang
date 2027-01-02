# End-to-end tests

[中文](zh-CN/e2e.md) | [English](e2e.md)

The end-to-end suites run the plugin with real vfox 1.1.0, in the way a user runs it:
`vfox add`, `vfox search`, `vfox install`, `vfox link --detect`. They are in `tests/e2e`,
a Go module that uses only the standard library. The offline Lua tests, which `vfox plugin test`
runs without network access or processes, are described in [development.md](development.md).

## What the suites check

The three CI jobs run the same five scenarios, from `tests/e2e/common/scenarios.go`:

1. **Search** lists the versions from the real manifest, and `vfox search clang -- --no-cache`
   lists them too (issue #3).
2. **HTTP failures** name their cause: a 404 names the status, a manifest without a list says
   so, and an unreachable mirror is reported as such (issue #6). A fake GitHub serves the
   wrong answers.
3. **A failed install** leaves no `.installing` marker and no partial `v-<version>` directory,
   both for a pixi that fails and for a version the manifest does not list (issue #4). The
   fake GitHub serves a version whose pixi always fails.
4. **Install with a space in HOME**: the real clang is installed from conda-forge into a home
   directory that contains a space, and the installed `clang --version` must name the version
   (issue #5). The installed `clang++` must build a C++ program that names the same version when it
   runs (issue #28). The pixi archive is checked against the SHA-256 that pixi publishes, so the install
   prints `Verifying checksum` and no warning about a missing checksum (issue #14).
   The test then renames the sandbox's `.vfox` directory and sets `VFOX_HOME` to its new
   path. The old launcher must fail. After `vfox install --reinstall`, `vfox exec` must
   report the same clang version and an `InstalledDir` under the new root (issue #30).
5. **A system clang is detected and linked**: a fake `clang` in a folder that `CONDA_PREFIX`
   names, `vfox link --detect clang --yes` links it, `vfox list clang` shows it, and a second run
   finds nothing new. In every job the scenario sets `CONDA_PREFIX` to a folder in the sandbox, so
   the runner's own LLVM installs stay out of the way. On `windows-latest`, `ProgramFiles` did not
   reach the plugin when the suite set it, and the search found the runner's Visual Studio and LLVM
   instead; the Windows folders of the plugin are checked by its offline tests.

The fake GitHub runs on the host and listens on `127.0.0.1`. The plugin reaches it through
`GITHUB_URL`.

## Linux: Ubuntu 26.04 containers

`tests/e2e/linux` builds an image from its `Dockerfile` (Ubuntu 26.04 with the CA bundle, nothing
else), then starts one container per scenario and removes it at the end of the scenario.
vfox, the plugin zip and the fake programs go into the container with `docker cp`, and every
command runs with `docker exec`. The container shares the host's network, so it reaches the fake
GitHub on the host. Its HOME is `/root/home with space`, and `PIXI_CACHE_DIR` points into it.

You need Docker and Go 1.27.5. From the repository root:

``` shell
cd tests/e2e
go test -v -timeout 55m -run TestE2E ./linux
```

One scenario only, by its subtest name:

``` shell
go test -v -timeout 55m -run 'TestE2E/install_with' ./linux
```

Rootless Docker works: the suite uses no bind mounts that the container has to write to.

## Windows: the runner itself

`tests/e2e/windows` runs on the Windows host, with no container: Windows containers would need a
Windows Docker engine and a much larger image for the same check. Each scenario gets a temporary
directory of its own, with a HOME named `home with space` inside it. The suite removes host
variables that would change vfox's behavior (`GITHUB_URL`, `Conda_Forge`, `CONDA_PREFIX`,
`VFOX_HOME`, `HOME`, `USERPROFILE`, `CI`) and sets only the ones a scenario needs. Every sandbox also sets `PIXI_CACHE_DIR` to a folder inside it, and on Windows `LOCALAPPDATA` and `APPDATA` to folders inside its HOME. pixi reads `PIXI_CACHE_DIR` before it asks Windows for the cache folder. On the `windows-latest` runner that question failed with `could not determine default cache directory`, so the sandbox does not depend on the answer.

CI runs the suite on two runners: `windows-latest` (x86_64) and `windows-11-arm` (arm64). Each one
downloads the vfox and pixi builds of its own architecture, so the arm64 run checks that clang from
conda-forge's `win-arm64` packages runs on arm64 Windows.

From the repository root, in PowerShell:

``` powershell
cd tests\e2e
go test -v -timeout 55m -run TestE2E .\windows
```

The suite is skipped on any other host. The C++ program of the install scenario needs the C++ build
tools of Visual Studio, as clang on Windows has no standard library of its own.

## macOS

On a Mac with Xcode 16.3 or newer, run this check from the repository root.
It installs clang 17.0.6, 18.1.1 and 19.1.0 in a temporary home. For each release it compiles,
links and runs a C and a C++ program that print the compiler version
([#39](https://github.com/version-fox/vfox-clang/issues/39)). Set `DEVELOPER_DIR` to select
a particular Xcode installation.

``` shell
cd tests/e2e
go test -count=1 -v -timeout 15m -run TestE2ELink ./macos
```

## Moving an install on Windows

This manual check for [#30](https://github.com/version-fox/vfox-clang/issues/30)
uses `vfox migrate` in 1.1.1. The suites pinned to 1.1.0 move `VFOX_HOME` instead.
Open a fresh PowerShell window in the repository root. Keep the temporary profile
settings in this window only, since `migrate` moves all SDKs in the profile.

``` powershell
$work = New-Item -ItemType Directory -Path "$env:TEMP/clang-$([guid]::NewGuid())" -ErrorAction Stop
$env:USERPROFILE = $env:HOME = $work.FullName
$env:VFOX_HOME = $null
$env:PIXI_CACHE_DIR = "$work/pixi-cache"
git archive --format=zip --output="$work/clang.zip" HEAD metadata.lua hooks lib
vfox add --source "$work/clang.zip" clang
vfox install --yes clang@23.1.7
vfox exec clang@23.1.7 -- clang --version
vfox migrate "$work/moved root"
if ($LASTEXITCODE -ne 0) { throw "Migration failed" }
vfox exec clang@23.1.7 -- clang --version
```

The first run should print 23.1.7. After migration the launcher still uses the
old path and fails with `os error 3`. In the same window, run

``` powershell
vfox install --reinstall --yes clang@23.1.7
vfox exec clang@23.1.7 -- clang --version
```

Check for version 23.1.7 and an `InstalledDir` under `moved root`. Close this
window to restore the original profile settings.

## Settings

| Setting   | Meaning                                                                                                             |
| :-------- | :------------------------------------------------------------------------------------------------------------------ |
| `VFOX_BIN` | A vfox binary to use instead of downloading the pinned release (the pinned version is 1.1.0; a downloaded archive is checked against its SHA-256, this binary is not).          |
| `TMPDIR`   | Where `t.TempDir()` puts the scenarios' files. Set it to a disk with room for a clang install.                      |
| `-short`   | `go test -short ./...` skips all suites and runs the unit tests of the helpers.                                    |

The pinned vfox archive is cached in the user cache directory (`vfox-clang-e2e/vfox-1.1.0`).

On Linux and Windows, network commands are retried up to five times, waiting longer each time,
because a download from GitHub or conda-forge can be cut short. A scenario that still fails shows
the output of its last attempt.

## What is not covered

- The macOS link check runs locally. CI runs the Linux and Windows suites.
- Linux arm64: the Linux suite runs on x86_64 containers only.
- Other vfox releases: the suites pin 1.1.0, the release the `vfox link` and `--` behavior is
  checked with.
