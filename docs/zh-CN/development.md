# 开发

[中文](development.md) | [English](../development.md)

本页面向修改插件的人，说明仓库的结构、CI 运行的每项检查及其本地运行方式，以及测试所依赖的规则。

## 目录结构

| 路径                      | 内容                                                                                    |
| :------------------------ | :-------------------------------------------------------------------------------------- |
| `metadata.lua`            | 插件元数据。发布工作流会更新版本号。                                                     |
| `Injection.lua`           | vfox 注入的对象（`RUNTIME`），仅供编辑器提示。请勿修改。                                 |
| `hooks/`                  | vfox 钩子：`available`、`pre_install`、`post_install`、`env_keys`、`detect`。             |
| `lib/`                    | 钩子使用的模块：`util`、`versions`、`pixi`、`detect_clang`。                             |
| `tests/*_test.lua`        | 离线钩子测试，由 `vfox plugin test .` 运行。                                             |
| `tests/shell_quoting.lua` | 在 glua 下用真实的 `/bin/sh` 运行 `pixi.install`。                                       |
| `tests/e2e/`              | Go 编写的端到端套件（见 [e2e.md](e2e.md)）。                                             |
| `.github/`                | 工作流、版本列表工具（`UpdateVersionList.cr`）、Dependabot 配置。                         |
| `.devcontainer/`          | 开发容器，见 [开发容器](#开发容器)。                                                     |
| `.licenserc.yaml`         | 许可证头检查的设置。                                                                     |
| `docs/`                   | 本文档，英文版在 `docs/` 下，中文版在 `docs/zh-CN/` 下。                                  |

## 检查项

CI 在每个 Pull Request 上运行以下检查，每一项都可以在本地运行。

| 检查           | 命令                                                                                       | 工具                          |
| :------------- | :----------------------------------------------------------------------------------------- | :---------------------------- |
| Lua 格式       | `stylua --check .`                                                                         | stylua 2.5.2                  |
| Lua 类型       | `lua-language-server --check . --checklevel=Warning`                                       | lua-language-server 3.19.1    |
| Go 格式        | 在 `tests/e2e` 中执行 `gofmt -l .`，输出必须为空                                           | gofmt，Go 1.27.5              |
| Go vet         | 在 `tests/e2e` 中执行 `go vet ./...` 与 `GOOS=windows go vet ./...`                        | Go                            |
| Go 单元测试    | 在 `tests/e2e` 中执行 `go test -short ./...`                                               | Go                            |
| 工作流检查     | `actionlint`                                                                               | actionlint 1.7.12             |
| 许可证头       | `license-eye header check -c .licenserc.yaml`                                              | SkyWalking Eyes 0.9.0         |
| 离线插件测试   | `vfox plugin test .`                                                                       | vfox 1.1.0                    |
| shell 引号测试 | `go run github.com/yuin/gopher-lua/cmd/glua@v1.1.1 tests/shell_quoting.lua`                | Go                            |
| 端到端         | `go test -run TestE2E ./linux` 与 `./windows`，见 [e2e.md](e2e.md)                         | Docker、Go                    |
| mise           | 见[用 mise 检查](#用-mise-检查)                                                            | mise 2026.12.22、vfox 1.1.1   |

Go 相关命令在 `tests/e2e` 中执行，其余命令在仓库根目录执行。

请使用上表中的版本：新版 stylua 的格式化结果可能不同，新版 vfox 的行为也可能不同于插件所依据的版本。

## 用 mise 检查

mise 工作流（`.github/workflows/mise.yml`）在 Linux、macOS 和 Windows 上运行。它先用 mise 通过本插件安装 clang，再用它编译一个 C 程序，然后让 `vfox link --detect` 查找 mise 自己安装的 clang。若要手动运行，请先提交改动，并使用临时的数据目录，以免影响你自己的安装：

``` shell
export MISE_DATA_DIR="$(mktemp -d)" VFOX_HOME="$(mktemp -d)"
mise plugins link --force clang-ci "$PWD"
mise install clang-ci@21.1.7
mise exec clang-ci@21.1.7 -- clang --version   # clang version 21.1.7

mise install clang@21.1.7
git archive --format=zip --output="$VFOX_HOME/clang.zip" HEAD
vfox add --source "$VFOX_HOME/clang.zip" clang
vfox link --detect clang --yes                 # 列出该目录下的 installs/clang/21.1.7
```

请选用本机其他 LLVM 都没有的版本，因为插件对每个版本只列出一次。

## 编写 Lua

- 每个已有文件顶部的 Apache 2.0 许可证头都要保留，新文件请从 `lib/util.lua` 复制。缺少许可证头时许可证检查会失败。
- 使用 stylua 格式化；`stylua.toml` 设定每行 120 列、四个空格缩进。
- 模块返回一个表，钩子调用这些模块。共用的辅助函数放在 `lib/util.lua`。
- 不要调用 `os.exit`。退出进程会跳过 vfox 的清理，于是失败的安装会留下标记和不完整的目录（issue #4）。失败时应当抛出错误，并写明出了什么问题。钩子中抛出的错误会附带 Lua 栈回溯，因此对于插件无法满足的请求（例如不支持的平台，或平台列表中没有的版本），应当打印原因且不返回任何结果；请使用 `hooks/pre_install.lua` 中的 `refusal`，因为 1.0.0 之前的 vfox 遇到 `nil` 可能会崩溃。vfox 随后会以它自己的消息停止安装。
- 传给 shell 的每个路径和参数都要用 `util.quote` 加引号：Unix 上是单引号，Windows 上是 cmd.exe 所需的双引号。在 Windows 上，传给 `os.execute` 的命令行不要以引号开头：cmd.exe 会去掉这种命令行最外层的引号，而 mise 还会自己再加一对（参见 `pixi.silenced`）。
- mise 也会运行这些钩子。它使用 Lua 5.1，没有 vfox 额外提供的函数，例如 `os.setenv`。
- 读取命令输出时用 `read("*a")` 整体读取，再自行切分行。Windows 上 vfox 的 `io.popen` 句柄只有 `read` 和 `close`，`lines` 只存在于 Unix。在 Linux 上调用 `lines` 的测试会通过，同样的代码却会在 Windows runner 上失败。

## 编写离线测试

`vfox plugin test .` 会在各自独立的 VM 中运行每个 `tests/**/*_test.lua`。每个文件都要调用一次 `require("vfox.test").load(...)`。选项可以设置操作系统、架构、环境变量，以及一个回答请求的 `http` 处理器。在测试 VM 中：

- `os.execute` 与 `io.popen` 被禁用。需要它们的测试应当用桩函数替换。
- `os.exit` 会抛出错误，因此调用了 `os.exit` 的钩子会让测试失败。
- `io.open` 可用。读取文件的测试应当对它打桩，使测试不依赖运行测试的机器。

**闭包不能看到主代码块之后被重新赋值的局部变量。** 在测试 VM 中，捕获了 `answer` 的函数会保留该局部变量创建时的值，即使测试之后又给它赋了新值。因此，桩函数读取的状态应当放在表中，修改表的字段而不是重新赋值局部变量：

``` lua
local state = { answer = nil }
test.load({ http = function() return state.answer end })
state.answer = { status_code = 404, body = "" }   -- 处理器能看到这个值
```

若要测试另一个平台，请设置 `RUNTIME.osType` 和 `RUNTIME.archType`，钩子在运行时读取它们。

## 更新版本列表

Check Updates Periodically 工作流（`.github/workflows/update-version-list.yml`）每次运行时都会用 Crystal 1.22.3 从 `.github/UpdateVersionList.cr` 构建工具，因此仓库中不保存二进制文件。本地构建方法：

``` shell
crystal build --release --no-debug .github/UpdateVersionList.cr -o /tmp/UpdateVersionList
/tmp/UpdateVersionList -o /tmp/manifest.md
```

只有清单发生变化时，工具才会写出 `manifest.md`：conda-forge 上有列表中缺少的版本，或者某个平台上发布的版本变了。每次运行都会补上比列表中最旧版本更新的所有缺失版本，无论自上次运行以来发布了多少个。清单包含 conda-forge 列表，并在每个 conda 子目录（如 `linux-64`、`win-arm64`）下列出该列表中 conda-forge 为它发布的版本。它的输出就是 `manifest` 发布页的正文，插件从那里读取版本列表。工具从 prefix.dev 接口读取每个版本的平台。以下任一情况发生时，工具都会报错停止，且不写出任何内容：清单或 prefix.dev 无法读取，或 prefix.dev 返回错误；prefix.dev 上没有任何 clang 版本；列表中某个版本在那里没有平台信息；列表中没有任何版本发布于某个子目录。

## 开发容器

`.devcontainer/` 提供一个 Linux 开发环境，其中的检查工具版本与上文一致，并装有离线测试所用的 vfox 版本以及 Docker 命令行。它挂载了宿主机的 Docker 套接字，因此端到端套件会在宿主机的守护进程上启动容器，与你工作的容器并列。容器与宿主机共享网络，因为套件需要通过 `127.0.0.1` 访问宿主机上的假 GitHub。

可以用任何支持 Dev Containers 规范的工具打开，例如 VS Code 的 **Dev Containers: Reopen in Container**，或命令行：

``` shell
devcontainer up --workspace-folder .
devcontainer exec --workspace-folder . bash
```

在 rootless 的 Docker 主机上，先把挂载指向它的套接字：`export DOCKER_SOCK="$XDG_RUNTIME_DIR/docker.sock"`。Windows 套件不在容器中运行，它需要 Windows 主机（见 [e2e.md](e2e.md)）。

## 发布

参见 [README](../../README_CN.md#发布插件) 中的“发布插件”一节。
