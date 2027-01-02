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

-- The hooks as vfox calls them: PreInstall resolves the version, the pixi archive
-- and its SHA-256, EnvKeys puts the binaries on PATH, Detect finds system installs.
local test = require("vfox.test")

-- Closures read state's fields when they run; see util_test.lua. The version list
-- and the .sha256 file are answered apart, because PreInstall asks for both.
local state = { answer = nil, checksum = nil, requested = {} }

--- A stub answers with a response table, or with a function that makes one, as versions_test does.
local function answerWith(answer, request)
    if type(answer) == "function" then
        ---@diagnostic disable-next-line: redundant-parameter
        return answer(request)
    end
    return answer
end

local plugin = test.load({
    os = "linux",
    arch = "amd64",
    env = {},
    http = function(request)
        table.insert(state.requested, request.url)
        if request.url:sub(-7) == ".sha256" then
            return answerWith(state.checksum, request)
        end
        return answerWith(state.answer, request)
    end,
})

local manifest = {
    status_code = 200,
    body = '<code>{"conda-forge": ["22.1.3", "22.1.0"]}</code>',
}

-- The archives of pixi v0.84.2 and the digests its .sha256 files hold.
local RELEASE = "https://github.com/prefix-dev/pixi/releases/latest/download/"
local LINUX_ARCHIVE = "pixi-x86_64-unknown-linux-musl.tar.gz"
local LINUX_DIGEST = "6d2a576bde0a7b26533a068fec0aea6e4ee21c36668efc1dc73fce90110906ae"
local DARWIN_ARCHIVE = "pixi-aarch64-apple-darwin.tar.gz"
local DARWIN_DIGEST = "039d4b48c7e17bc62a36faa2af1b13d0d187f5dd6e8fea17e0587302438df6e6"
local WINDOWS_ARM64_ARCHIVE = "pixi-aarch64-pc-windows-msvc.zip"
local WINDOWS_ARM64_DIGEST = "2c8d16e4f1a3600e587c0157ddb25f9a046b41da275e2125f0384e94841a45e6"

local function expect(got, want, label)
    assert(got == want, ("%s: want %q, got %q"):format(label, tostring(want), tostring(got)))
end

local function failure_of(fn)
    local ok, err = pcall(fn)
    assert(not ok, "expected an error")
    return tostring(err)
end

local function last_request()
    return state.requested[#state.requested]
end

-- EnvKeys: PATH points at the bin directory, with the platform's separator.
local keys = plugin:EnvKeys({ path = "/opt/clang-22.1.3" })
expect(keys[1].key, "PATH", "EnvKeys key")
expect(keys[1].value, "/opt/clang-22.1.3/bin", "EnvKeys linux value")
RUNTIME.osType = "windows"
keys = plugin:EnvKeys({ path = "C:\\clang-22.1.3" })
expect(keys[1].value, "C:\\clang-22.1.3\\bin", "EnvKeys windows value")
RUNTIME.osType = "linux"

-- PreInstall: latest is the first version, and the archive matches the platform.
-- pixi publishes no .sha256 here, so PreInstall returns no checksum and vfox warns.
state.answer = manifest
state.checksum = { status_code = 404, body = "Not Found" }
local install = plugin:PreInstall({ version = "latest" })
expect(install.version, "22.1.3", "latest resolves to the first version")
expect(install.url, RELEASE .. LINUX_ARCHIVE, "linux archive")
expect(install.sha256, nil, "no published SHA-256 gives no checksum")
expect(last_request(), RELEASE .. LINUX_ARCHIVE .. ".sha256", "the .sha256 is requested next to the archive")

-- A published SHA-256 is returned, so vfox checks the archive before it unpacks it.
state.checksum = { status_code = 200, body = LINUX_DIGEST .. "  " .. LINUX_ARCHIVE .. "\n" }
install = plugin:PreInstall({ version = "22.1.0" })
expect(install.version, "22.1.0", "a listed version resolves to itself")
expect(install.sha256, LINUX_DIGEST, "the published SHA-256 is returned")

RUNTIME.osType = "darwin"
RUNTIME.archType = "arm64"
state.checksum = { status_code = 200, body = DARWIN_DIGEST .. "  " .. DARWIN_ARCHIVE .. "\n" }
install = plugin:PreInstall({ version = "22.1.3" })
expect(install.url, RELEASE .. DARWIN_ARCHIVE, "darwin arm64 archive")
expect(install.sha256, DARWIN_DIGEST, "darwin arm64 SHA-256")
expect(last_request(), RELEASE .. DARWIN_ARCHIVE .. ".sha256", "darwin arm64 .sha256 URL")
RUNTIME.osType = "linux"
RUNTIME.archType = "amd64"

-- Windows arm64 has an archive of its own, and its SHA-256 is requested next to it.
RUNTIME.osType = "windows"
RUNTIME.archType = "arm64"
state.checksum = { status_code = 200, body = WINDOWS_ARM64_DIGEST .. "  " .. WINDOWS_ARM64_ARCHIVE .. "\n" }
install = plugin:PreInstall({ version = "22.1.3" })
expect(install.url, RELEASE .. WINDOWS_ARM64_ARCHIVE, "windows arm64 archive")
expect(install.sha256, WINDOWS_ARM64_DIGEST, "windows arm64 SHA-256")
expect(last_request(), RELEASE .. WINDOWS_ARM64_ARCHIVE .. ".sha256", "windows arm64 .sha256 URL")
RUNTIME.osType = "linux"
RUNTIME.archType = "amd64"

-- A platform without an archive returns no result and prints the reason, which names the platform
-- and the supported ones. It raises no error, so vfox prints no stack traceback, and it requests
-- nothing: the version list is not read either.
local realPrint = print
local printed = {}
print = function(...)
    table.insert(printed, table.concat({ ... }, "\t"))
end
RUNTIME.osType = "freebsd"
local requestsBeforeUnsupported = #state.requested
local noResult = plugin:PreInstall({ version = "latest" })
print = realPrint
RUNTIME.osType = "linux"
expect(noResult, nil, "an unsupported platform returns no result")
expect(#printed, 1, "an unsupported platform prints the reason once")
assert(
    printed[1]:find("Unsupported platform: freebsd-amd64. The plugin installs clang on Linux x86_64", 1, true),
    "the reason names the platform and the supported ones: " .. printed[1]
)
expect(#state.requested, requestsBeforeUnsupported, "an unsupported platform requests nothing")

-- The search on the same platform lists nothing and prints the same reason.
local printedSearch = {}
print = function(...)
    table.insert(printedSearch, table.concat({ ... }, "\t"))
end
RUNTIME.osType = "freebsd"
local listed = plugin:Available({ args = {} })
print = realPrint
RUNTIME.osType = "linux"
expect(#listed, 0, "the search on an unsupported platform lists no version")
expect(#printedSearch, 1, "the search on an unsupported platform prints the reason once")
assert(printedSearch[1]:find("Unsupported platform: freebsd-amd64.", 1, true), printedSearch[1])

-- On musl (Alpine) conda-forge's clang cannot start: both hooks print the reason once, which names
-- glibc and the way out, and request nothing. vfox does not name the C library, so ldd is asked.
-- The answers are the ones of Alpine and of Debian 13.
local realPopen = io.popen
local function withLdd(output, hook)
    local lines = {}
    io.popen = function(command)
        expect(command, "ldd --version 2>&1", "the command that names the C library")
        if output == nil then
            error("popen not supported")
        end
        return {
            read = function()
                return output
            end,
            close = function() end,
        }
    end
    print = function(...)
        table.insert(lines, table.concat({ ... }, "\t"))
    end
    local ok, result = pcall(hook)
    print = realPrint
    io.popen = realPopen
    assert(ok, tostring(result))
    return result, lines
end
local function preInstall()
    return plugin:PreInstall({ version = "22.1.3" })
end
local function available()
    return plugin:Available({ args = {} })
end

local MUSL = "musl libc (x86_64)\nVersion 1.2.5\nDynamic Program Loader\n"
local GLIBC = "ldd (Debian GLIBC 2.41-12+deb13u4) 2.41\n"
local requestsBeforeMusl = #state.requested
local onMusl, reasons = withLdd(MUSL, preInstall)
expect(onMusl, nil, "musl returns no result")
expect(#reasons, 1, "musl prints the reason once")
assert(reasons[1]:find("needs glibc", 1, true), "the reason names glibc: " .. reasons[1])
assert(reasons[1]:find("`vfox link --detect clang`", 1, true), "the reason names the way out: " .. reasons[1])
local listedOnMusl, searchReasons = withLdd(MUSL, available)
expect(#listedOnMusl, 0, "the search on musl lists no version")
expect(#searchReasons, 1, "the search on musl prints the reason once")
expect(searchReasons[1], reasons[1], "the search prints the reason the install prints")
expect(#state.requested, requestsBeforeMusl, "musl requests nothing")

-- vfox before 1.0.0 crashes on nil, so it gets an empty table, which vfox.test hands back with
-- vfox's own fields in it, all without a value.
local realVersion = RUNTIME.version
for version, old in pairs({ ["0.5.1"] = true, ["0.10.0"] = true, ["1.0.0"] = false, ["1.1.1"] = false }) do
    RUNTIME.version = version
    for label, request in pairs({
        ["a musl system"] = function()
            return withLdd(MUSL, preInstall)
        end,
        ["an unlisted version"] = function()
            return withLdd(GLIBC, function()
                return plugin:PreInstall({ version = "1.0.0" })
            end)
        end,
    }) do
        local answer = request()
        label = label .. " with vfox " .. version
        expect(type(answer), old and "table" or "nil", label)
        expect(answer and answer.version, old and "" or nil, label .. ", the version")
        expect(answer and answer.url, old and "" or nil, label .. ", the archive")
    end
end
RUNTIME.version = realVersion

-- With glibc, or when ldd cannot be asked, nothing changes. Other systems are not asked at all.
state.checksum = { status_code = 404, body = "Not Found" }
for _, output in ipairs({ GLIBC, "sh: 1: ldd: not found\n", false }) do
    expect(withLdd(output or nil, preInstall).version, "22.1.3", "installs where ldd says " .. tostring(output))
    expect(#withLdd(output or nil, available), 2, "lists where ldd says " .. tostring(output))
end
RUNTIME.osType = "darwin"
expect(withLdd(MUSL, preInstall).version, "22.1.3", "macOS does not ask ldd")
RUNTIME.osType = "linux"

-- Windows arm64 has a list of its own: 22.1.3 is not published there, so it is refused, and
-- latest is the newest version that is.
state.answer = {
    status_code = 200,
    body = '<code>{"conda-forge": ["23.1.6", "22.1.3"], "win-arm64": ["23.1.6"]}</code>',
}
state.checksum = { status_code = 200, body = WINDOWS_ARM64_DIGEST .. "  " .. WINDOWS_ARM64_ARCHIVE .. "\n" }
RUNTIME.osType = "windows"
RUNTIME.archType = "arm64"
install = plugin:PreInstall({ version = "latest" })
expect(install.version, "23.1.6", "latest is the newest version published for the platform")
local refusedPrinted = {}
print = function(...)
    table.insert(refusedPrinted, table.concat({ ... }, "\t"))
end
local refused = plugin:PreInstall({ version = "22.1.3" })
print = realPrint
expect(refused, nil, "a version the platform lacks returns no result")
expect(#refusedPrinted, 1, "a version the platform lacks prints the reason once")
assert(refusedPrinted[1]:find("Unsupported version: 22.1.3.", 1, true), "refused: " .. refusedPrinted[1])
assert(refusedPrinted[1]:find("for this platform", 1, true), "the reason says the list is for this platform")
RUNTIME.osType = "linux"
RUNTIME.archType = "amd64"
state.answer = manifest

-- A SHA-256 that cannot be read stops the install: a published value is never skipped.
state.checksum = { status_code = 500, body = "Internal Server Error" }
local message = failure_of(function()
    plugin:PreInstall({ version = "22.1.3" })
end)
assert(
    message:find("Failed to get the SHA-256 of the archive: status 500", 1, true),
    "a 500 names the status: " .. message
)

state.checksum = { status_code = 200, body = "<html>Not a checksum</html>" }
message = failure_of(function()
    plugin:PreInstall({ version = "22.1.3" })
end)
assert(message:find("has no SHA-256 value", 1, true), "a page is not a SHA-256: " .. message)

state.checksum = function()
    return nil, "dial tcp 127.0.0.1:1: connect: connection refused"
end
message = failure_of(function()
    plugin:PreInstall({ version = "22.1.3" })
end)
assert(message:find("Failed to request the SHA-256 of the archive", 1, true), "transport: " .. message)
assert(message:find("connection refused", 1, true), "transport keeps the cause: " .. message)

-- An unlisted version is refused with the reason, which names the search command, and no result.
-- It is refused before the SHA-256 is asked for, so only the version list is requested.
local requestsBefore = #state.requested
local unlistedPrinted = {}
print = function(...)
    table.insert(unlistedPrinted, table.concat({ ... }, "\t"))
end
local unlisted = plugin:PreInstall({ version = "1.0.0" })
print = realPrint
expect(unlisted, nil, "an unlisted version returns no result")
expect(#unlistedPrinted, 1, "an unlisted version prints the reason once")
assert(unlistedPrinted[1]:find("Unsupported version: 1.0.0.", 1, true), "unlisted version: " .. unlistedPrinted[1])
assert(unlistedPrinted[1]:find("vfox search clang", 1, true), "the reason names the search command")
expect(#state.requested, requestsBefore + 1, "an unlisted version requests no SHA-256")
expect(last_request(), "https://github.com/version-fox/vfox-clang/releases/manifest", "the version list URL")

-- Detect with nothing installed returns an empty list. The test VM disables
-- io.popen, and the real file system is not this test's business: nothing exists.
io.open = function()
    return nil
end
io.popen = function()
    return nil
end
expect(#plugin:Detect({}), 0, "Detect finds nothing on an empty system")
