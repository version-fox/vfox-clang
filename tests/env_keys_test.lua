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

-- Some builds of clang on macOS need help finding the SDK's system headers.
local plugin = require("vfox.test").load({ os = "darwin", arch = "arm64" })
local sdk = "/Applications/Xcode Beta.app/SDKs/MacOSX.sdk"
local state = { output = sdk .. "\n", env = {}, calls = 0 }

os.getenv = function(name)
    return state.env[name]
end

io.popen = function(command)
    assert(command:find("xcrun --show-sdk-path", 1, true))
    state.calls = state.calls + 1
    if state.output == nil then
        return nil
    end
    return {
        read = function(_, format)
            assert(format == "*a")
            return state.output
        end,
        close = function() end,
    }
end

local function keys(version)
    return plugin:EnvKeys({ path = "/opt/clang", main = { version = version } })
end

local result = keys("15.0.7")
assert(result[1].key == "PATH" and result[1].value == "/opt/clang/bin")
assert(#result == 2, "clang 15 on macOS needs the SDK in addition to PATH")
assert(result[2].key == "SDKROOT" and result[2].value == sdk)

assert(keys("11.1.0")[2].value == sdk)
assert(keys("12.0.1")[2].value == sdk)
assert(#keys("9.0.1") == 1)
RUNTIME.archType = "amd64"
assert(keys("14.0.6")[2].value == sdk)
for _, version in ipairs({
    "10.0.0",
    "10.0.1",
    "13.0.0",
    -- Check both ends of each range that needs the SDK.
    "16.0.0",
    "16.0.5",
    "17.0.1",
    "17.0.5",
    "18.1.1",
    "18.1.7",
}) do
    local entry = keys(version)[2]
    assert(entry and entry.key == "SDKROOT" and entry.value == sdk, "use the SDK for clang " .. version)
end
local legacy = plugin:EnvKeys({ path = "/opt/clang", sdkInfo = { clang = { version = "14.0.6" } } })
assert(legacy[2].value == sdk)
state.env.SDKROOT = "/custom.sdk"
assert(#keys("15.0.7") == 1, "leave the user's SDKROOT alone")
state.env.SDKROOT = nil
assert(#keys("13.0.1") == 1)
assert(#keys("16.0.6") == 1)
assert(#keys("17.0.6") == 1)
assert(#keys("18.1.8") == 1)
assert(#keys("19.1.0") == 1)
assert(#keys("22.1.3") == 1)
assert(#keys(nil) == 1)
RUNTIME.osType = "linux"
assert(#keys("15.0.7") == 1)
RUNTIME.osType = "windows"
assert(#keys("14.0.6") == 1)
assert(state.calls == 14, "do not run xcrun when the SDK is not needed")

RUNTIME.osType = "darwin"
state.output = "\n"
assert(#keys("15.0.7") == 1, "ignore empty xcrun output")
state.output = "unavailable\n"
assert(#keys("15.0.7") == 1, "ignore output that is not an absolute SDK path")
state.output = nil
assert(#keys("15.0.7") == 1, "keep PATH when xcrun cannot run")
