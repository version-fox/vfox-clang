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

-- Only set SDKROOT for the builds that miss system headers. Other compilers
-- in the same shell also read it, and patch releases can differ.
local function needs_sdk(version)
    local major = version and tonumber(version:match("^(%d+)%.") or "")
    if not major then
        return false
    end
    return (major >= 10 and major <= 15 and version ~= "13.0.1")
        or (major == 16 and version ~= "16.0.6")
        or (major == 17 and version ~= "17.0.6")
        or (major == 18 and version ~= "18.1.8")
end

local function macos_sdk(ctx)
    if util.osType() ~= "darwin" or os.getenv("SDKROOT") ~= nil then
        return nil
    end
    local info = ctx.main or (ctx.sdkInfo and ctx.sdkInfo.clang)
    if not info or not needs_sdk(info.version) then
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
