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

local util = require("util")

-- The conda-forge builds of clang 11, 12, 14 and 15 can miss the macOS SDK.
-- Other compilers in the same shell also read SDKROOT, so only supply it
-- for those versions and never replace the user's choice.
local function macos_sdk(ctx)
    if util.osType() ~= "darwin" or os.getenv("SDKROOT") ~= nil then
        return nil
    end
    local info = ctx.main or (ctx.sdkInfo and ctx.sdkInfo.clang)
    local major = info and info.version and info.version:match("^(%d+)%.")
    if major ~= "11" and major ~= "12" and major ~= "14" and major ~= "15" then
        return nil
    end

    local handle = io.popen("/usr/bin/xcrun --show-sdk-path 2>/dev/null", "r")
    if handle then
        local path = util.trim(handle:read("*a") or "")
        handle:close()
        if path:sub(1, 1) == "/" then
            return path
        end
    end
    return nil
end

--- Puts the clang binaries that pixi installed in the install directory on PATH.
function PLUGIN:EnvKeys(ctx)
    local keys = {
        {
            key = "PATH",
            value = util.join(ctx.path, "bin"),
        },
    }
    local sdk = macos_sdk(ctx)
    if sdk then
        table.insert(keys, { key = "SDKROOT", value = sdk })
    end
    return keys
end
