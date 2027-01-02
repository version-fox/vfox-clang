-- Copyright 2026 vfox-clang contributors
--
-- Licensed under the Apache License, Version 2.0 (the "License");
-- you may not use this file except in compliance with the License.
-- You may obtain a copy of the License at
--
--   http://www.apache.org/licenses/LICENSE-2.0
--
-- Unless required by applicable law or agreed to in writing, software
-- distributed under the License is distributed on an "AS IS" BASIS,
-- WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
-- See the License for the specific language governing permissions and
-- limitations under the License.

--- pixi downloads clang from conda-forge into the install directory. This module
--- names pixi's release assets and runs pixi with the paths quoted for the shell.
local util = require("util")

local pixi = {}

--- Maps the architecture vfox reports to the names pixi's assets use.
local ARCHITECTURES = {
    arm64 = "aarch64",
    amd64 = "x86_64",
}

--- Maps the platform vfox reports to the conda subdir that conda-forge names it by. The version
--- list has one entry per subdir, with the versions conda-forge publishes for that platform.
local SUBDIRS = {
    linux = { amd64 = "linux-64", arm64 = "linux-aarch64" },
    darwin = { amd64 = "osx-64", arm64 = "osx-arm64" },
    windows = { amd64 = "win-64", arm64 = "win-arm64" },
}

--- Returns the conda subdir of the platform, or nil when the plugin does not support the platform.
function pixi.subdir(osType, archType)
    local byArch = SUBDIRS[osType]
    if byArch == nil then
        return nil
    end
    return byArch[archType]
end

--- Names the platforms the plugin installs clang on, in the reason for any other platform.
local SUPPORTED = "Linux x86_64 and arm64, macOS x86_64 and arm64, and Windows x86_64 and arm64"

--- The reason on a musl system. pixi itself runs there, but conda-forge's clang does not.
local NEEDS_GLIBC = "Unsupported system: conda-forge's clang needs glibc, and this system uses musl. "
    .. "Install the clang of your distribution, then run `vfox link --detect clang` to use it."

--- Returns the archive name of pixi's latest release for the platform. Each
--- platform name is one vfox reports: darwin is macOS, and vfox never says macos.
--- For a platform the plugin does not support it returns nil and the reason, which
--- names the platform and the supported ones, and on Linux with musl the reason names
--- glibc. No error is raised.
function pixi.asset(osType, archType)
    local arch = ARCHITECTURES[archType]
    if arch ~= nil then
        if osType == "darwin" then
            return "pixi-" .. arch .. "-apple-darwin.tar.gz"
        elseif osType == "linux" then
            if util.isMusl() then
                return nil, NEEDS_GLIBC
            end
            return "pixi-" .. arch .. "-unknown-linux-musl.tar.gz"
        elseif osType == "windows" then
            return "pixi-" .. arch .. "-pc-windows-msvc.zip"
        end
    end
    local reason = "Unsupported platform: " .. tostring(osType) .. "-" .. tostring(archType)
    return nil, reason .. ". The plugin installs clang on " .. SUPPORTED .. "."
end

--- Returns the URL of the pixi archive for the platform, through GITHUB_URL when
--- a mirror is set. For a platform the plugin does not support it returns nil and
--- the reason, as pixi.asset does.
function pixi.downloadURL(osType, archType)
    local asset, reason = pixi.asset(osType, archType)
    if asset == nil then
        return nil, reason
    end
    return util.githubURL() .. "/prefix-dev/pixi/releases/latest/download/" .. asset
end

--- Returns the URL of the .sha256 file that pixi publishes next to the archive at url.
function pixi.checksumURL(url)
    return url .. ".sha256"
end

--- Returns the SHA-256 that a .sha256 file holds, in lowercase, or nil when its first word is not
--- 64 hexadecimal digits. The file holds the digest, two spaces and the archive name, as sha256sum
--- writes them. The name is not checked: the file comes from the archive's own address.
function pixi.parseChecksum(content)
    local digest = string.match(content, "^%s*(%S+)")
    if digest == nil or #digest ~= 64 or string.match(digest, "^%x+$") == nil then
        return nil
    end
    return string.lower(digest)
end

--- Returns the path of the pixi executable that PreInstall unpacked into path.
function pixi.binary(path)
    if util.isWindows() then
        return util.join(path, "pixi.exe")
    end
    return util.join(path, "pixi")
end

--- Returns the command that installs clang into path, without the redirection of
--- its output. PIXI_HOME=path puts the clang binaries into path/bin. The command sets
--- it, because the Lua runtimes of vfox and mise share no way to. The executable and
--- every argument are quoted for the platform's shell, so an install path with a space
--- works.
function pixi.command(path, version)
    local channel = util.env("Conda_Forge", "conda-forge")
    local home = "PIXI_HOME=" .. util.quote(path) .. " "
    if util.isWindows() then
        home = "set " .. util.quote("PIXI_HOME=" .. path) .. " && "
    end
    -- Even patch releases differ in whether they bundle ld64. Ask for it in
    -- clang's environment on macOS, without exposing it on the user's PATH.
    return home
        .. util.quote(pixi.binary(path))
        .. " global install "
        .. (util.osType() == "darwin" and "--with ld64 " or "")
        .. "-qc "
        .. util.quote(channel)
        .. " "
        .. util.quote("clang=" .. version)
end

--- Returns a command whose standard output is discarded. On Windows it must not start
--- with a quote: vfox passes the line to cmd.exe as it is, mise puts a pair of quotes
--- around it, and cmd.exe would remove a different pair in each.
function pixi.silenced(command)
    return command .. (util.isWindows() and " > nul" or " > /dev/null")
end

--- Installs clang into path with pixi. A failed command raises an error instead of
--- exiting the process, so vfox removes the partial install and its lock files.
function pixi.install(path, version)
    local command = pixi.command(path, version)
    local status = os.execute(pixi.silenced(command))
    if status ~= 0 then
        error("Failed to execute command: " .. command)
    end
    os.remove(pixi.binary(path))
end

return pixi
