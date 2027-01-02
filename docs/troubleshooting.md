# Troubleshooting

[中文](zh-CN/troubleshooting.md) | [English](troubleshooting.md)

## The list does not refresh

vfox keeps a plain `vfox search clang` in the plugin's cache file for
`cache.availableHookDuration`, 12 hours by default. With vfox 1.1.1 or later, a search
with arguments is not cached: it calls the plugin every time and neither reads nor writes
an entry. Therefore:

- `vfox search clang --no-cache` clears the cached list and fetches the current one.
- The next plain `vfox search clang` calls the plugin again, then caches that fresh list.
- `vfox search clang -- --no-cache` does the same; the separator is optional.

With vfox 1.1.0 and earlier, use the portable form with the separator:
`vfox search clang -- --no-cache`. Those versions cache each argument list separately,
so a later no-cache search can reuse its own entry until it expires, and a plain search
can keep the older list. Setting `cache.availableHookDuration` to `0` disables the
available-hook cache globally for every plugin, not only clang. Restore the default with
`vfox config --unset cache.availableHookDuration`.

## Failed to get versions: status 404

The plugin reads the version list from `<GITHUB_URL>/version-fox/vfox-clang/releases/manifest`.
A status other than 200 means that address does not serve the list: a wrong or outdated
`GITHUB_URL`, or a mirror that is down. Open the address in a browser, or with
`curl -I`, and fix `GITHUB_URL`.

## Failed to get versions: the manifest has no version list

The page answered with 200 but has no `<code>` block for the plugin to read. Usually a
captive portal or a proxy page answered instead of GitHub. Check the network and the mirror,
then search again.

## Failed to get versions: the version list is not valid JSON

The `<code>` block is there, but its content is not valid JSON. Usually an intermediary
answered with another page. Handle it the same way.

## Failed to get versions: the version list has no conda-forge entry

The list is valid JSON, but it has no `conda-forge` entry. The manifest always has one, so the
address serves something else. Check `GITHUB_URL`, then search again.

## Failed to get versions: the version list has no version for X

The list is valid JSON, but its entry for your platform's conda subdir, X (such as `win-arm64`), is
empty. The workflow never writes an empty entry, so the address serves something else. Check
`GITHUB_URL`, then search again.

## Failed to request the version list

The request did not reach the server at all: no network, a DNS error, a refused connection,
or a proxy that drops it. Check the connection and the `GITHUB_URL` value.

## Failed to get the SHA-256 of the archive

Before the install, the plugin reads the SHA-256 that pixi publishes next to the archive, at
`<GITHUB_URL>/prefix-dev/pixi/releases/latest/download/<archive>.sha256`. A 404 means pixi publishes
no SHA-256 for the archive: the install goes on, and vfox prints `Checksum is not provided`. Any other
answer stops the install:

- `status N`, for a status other than 200 or 404: the address does not serve the file. Check
  `GITHUB_URL` and the mirror, as for the version list.
- `has no SHA-256 value`: the address answered with a page that is not a SHA-256 file. Usually an
  intermediary answered. Check the network and the mirror.

## Failed to request the SHA-256 of the archive

The request did not reach the server: no network, a DNS error, a refused connection, or a proxy that
drops it. Check the connection and the `GITHUB_URL` value, as for the version list.

## The archive does not match its SHA-256

Symptom: the install prints `Verifying checksum <sha256>...`, then `Checksum error, file: <path>`, and
it stops before the archive is unpacked.

The downloaded archive is not the one whose SHA-256 pixi published. Usually the download was cut short
or changed on the way, or a mirror holds another file. Run the install again. If pixi published a new
release while the install ran, the archive and its SHA-256 can come from two releases; the next install
gets both from the new one.

## Failed to execute command: ... pixi ... global install

pixi could not install clang from the conda channel. The message shows the command that
failed; the output printed above it, from pixi, says why. Common causes are a blocked or
slow conda-forge and a `Conda_Forge` value that is not a channel. Run the install again: a
failed install leaves nothing behind, so the retry starts clean.

## Unsupported version: X

The version is not in the list for your platform, which is the list `vfox search clang` shows.
Run `vfox search clang` for the versions, or `vfox search clang -- --no-cache` if the list is old.
The install stops with that message and without a stack traceback; the line after it,
`no installable runtime provided`, is vfox's report of the stop. Platforms differ in their
versions; see [Platforms](../README.md#platforms).

## Unsupported platform: X-Y

vfox reports the platform as `<OS>-<architecture>`, for example `freebsd-amd64`, and the
message names it. The plugin installs clang on Linux x86_64 and arm64, macOS x86_64 and arm64,
and Windows x86_64 and arm64. On any other platform the install stops before it downloads
anything. The line after the message, `no installable runtime provided`, is vfox's report of
that stop. `vfox search clang` lists no version on such a platform, and prints the same message.

## Unsupported system: conda-forge's clang needs glibc

The system uses musl as its C library, as Alpine does, and conda-forge builds its Linux clang for
glibc. The plugin recognises musl by the output of `ldd --version`. The install stops before it
downloads anything, and `vfox search clang` lists no version. `vfox install clang@latest` prints only
`no available versions`, because vfox does not show the message while it looks for the latest version.

Use the clang of the distribution instead. On Alpine:

``` shell
apk add clang
vfox link --detect clang
```

This needs vfox 1.1.0 or later; see [link.md](link.md).

## unexpected EOF while downloading

The connection was cut in the middle of a download, most often on an unstable network or a
mirror. Run the same command again.

## `vfox link --detect clang` finds nothing

- The installation must hold `bin/clang`, or `bin\clang.exe` on Windows, in one of the places
  listed in [link.md](link.md).
- `clang --version` must print `clang version X.Y.Z`. Apple's clang is never used.
- An installation under `.vfox` is never reported, because vfox installed it.

## Clang stops working after a move

After `vfox migrate` or a move of the vfox home, `clang --version` can fail with
`No such file or directory` or `Couldn't spawn the child process`. If the original
directory still exists, the command can silently run the old copy.

The [pixi launchers](https://pixi.sh/latest/global_tools/trampolines/) in `bin`
read absolute paths from `bin/trampoline_configuration/*.json`. Moving the files
leaves those paths unchanged. Run `vfox list clang` and reinstall each affected
version at its final location. For example, for 23.1.7, run

``` shell
vfox install --reinstall --yes clang@23.1.7
vfox exec clang@23.1.7 -- clang --version
```

Check that `InstalledDir` is under the new root. Reinstalling can download the
packages again. This applies to versions installed with `vfox install`. A system
clang added with [`vfox link`](link.md) has its own installation directory.

## An install was interrupted

If vfox was killed in the middle of an install, it leaves an `.installing` marker and a
partial `v-<version>` directory in its cache directory for that version. The next
`vfox install` of the same version removes the partial directory and starts over. A
failed install that vfox reports as an error cleans up after itself.
