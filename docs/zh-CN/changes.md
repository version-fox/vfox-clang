# 变更记录

[中文](changes.md) | [English](../changes.md)

按发布版本列出用户能感受到的变化。GitHub 的 Release 页面列出了对应的 PR。

## 未发布

### 新增

- `vfox link --detect clang` 现在能找到 [mise](https://mise.jdx.dev) 安装的 clang，包括 mise 自己安装的，以及 mise 通过本插件安装的。见 [link.md](link.md)（[#44](https://github.com/version-fox/vfox-clang/issues/44)）。

### 修复

- mise 现在可以通过本插件安装 clang：`mise use vfox:version-fox/vfox-clang`。此前安装会以 `attempt to call field 'setenv' (a nil value)` 停止（[#43](https://github.com/version-fox/vfox-clang/issues/43)）。
- `vfox search clang` 现在会列出 22.1.4 至 22.1.8 和 23.1.0 至 23.1.5，这些版本也可以安装了。此前更新版本列表时只会加入当时最新的版本，其余版本都被漏掉。插件会下载该列表，因此 0.5.5 同样受益（[#27](https://github.com/version-fox/vfox-clang/issues/27)）。
- 在 macOS 上，每次安装 clang 时插件都会请求安装 `ld64`。未设置 `SDKROOT` 时，插件还会为更多版本查找 SDK。部分旧版软件包仍无法链接或运行程序，参见 [macOS 限制](../../README_CN.md#macos-限制)（[#39](https://github.com/version-fox/vfox-clang/issues/39)）。
- 在 macOS 上，clang 14 和 15 现在可以找到 `stdio.h` 等系统头文件了。如果未设置 `SDKROOT`，插件会使用 `xcrun` 返回的 SDK 路径（[#40](https://github.com/version-fox/vfox-clang/issues/40)）。
- 在 Alpine 等使用 musl 的 Linux 系统上，`vfox install clang` 与 `vfox search clang` 会以一条消息停止，消息说明需要 glibc，并给出 `vfox link --detect clang`。此前，安装在 x86_64 上以 Lua 栈回溯结束，在 arm64 上则对一个无法启动的 clang 报告成功（[#29](https://github.com/version-fox/vfox-clang/issues/29)）。参见[故障排查](troubleshooting.md#unsupported-system-conda-forges-clang-needs-glibc)。
- 插件拒绝安装时（例如 `vfox search clang` 未列出的版本），0.6.10 至 0.10.0 等较旧的 vfox 不再崩溃。

## 0.5.5（2026-11-24）

### 新增

- Windows arm64：插件现在可以在该平台上安装 clang，安装包来自 pixi 的 `pixi-aarch64-pc-windows-msvc.zip`，clang 来自 conda-forge 的 `win-arm64` 包（[#18](https://github.com/version-fox/vfox-clang/issues/18)）。参见[平台](../../README_CN.md#平台)。

### 变更

- `vfox search clang` 列出的是你所用平台上 conda-forge 发布的版本，不再是所有平台共用的同一份列表。在 macOS arm64 上，它不再列出 conda-forge 没有发布的 10.0.0 与 10.0.1；在 Windows arm64 上，只列出最新版本。没有 pixi 安装包的平台不列出任何版本。
- 所选版本不在该平台的列表中时，安装会以一条说明原因的消息停止，不再附带栈回溯。

### 修复

- 不受支持的平台会以一条消息停止安装，消息写出该平台及受支持的平台，且不再附带 Lua 栈回溯（[#17](https://github.com/version-fox/vfox-clang/issues/17)）。参见[故障排查](troubleshooting.md#unsupported-platform-x-y)。

## 0.5.4（2026-11-23）

### 修复

- pixi 的安装包在 vfox 解压之前，会与 pixi 在其旁边发布的 SHA-256 核对。此前安装会打印 `Checksum is not provided` 并跳过这项校验（[#14](https://github.com/version-fox/vfox-clang/issues/14)）。没有发布 SHA-256 的版本仍会安装，并打印该警告。如果读不到 SHA-256，安装会以错误停止，见 [故障排查](troubleshooting.md#无法获取安装包的-sha-256)。

## 0.5.3（2026-11-22）

### 新增

- `vfox link --detect clang` 会查找本机已有的 LLVM 安装并将其链接进来，vfox 直接使用它们，而不必再下载一份。需要 vfox 1.1.0 或更高版本。见 [link.md](link.md)。
- 插件的测试：用 `vfox plugin test` 运行的离线 Lua 钩子测试、用真实 `/bin/sh` 执行安装命令的引号测试，以及分别在 Ubuntu 26.04 容器和 Windows runner 上运行的端到端测试。见 [development.md](development.md) 与 [e2e.md](e2e.md)。
- CI 中的检查：Lua 格式与类型、Go 格式、vet 与单元测试、工作流检查和许可证头。Dependabot 会跟进 Action、Go 模块与 Docker 镜像的更新。
- `.devcontainer/` 提供开发容器，内含 CI 所固定版本的检查工具与 Docker 命令行，端到端套件可以在其中运行。见 [development.md](development.md#开发容器)。
- 中英文文档：README、[使用系统 clang](link.md)、[故障排查](troubleshooting.md)、[开发](development.md)、[端到端测试](e2e.md) 与本变更记录。

### 修复

- `vfox search clang -- --no-cache` 会删除 vfox 为版本列表保存的缓存文件 `.available.cache`，然后打印列表。此前的版本删除的是一个 vfox 从不创建的文件，并且在打印任何内容之前就退出了（[#3](https://github.com/version-fox/vfox-clang/issues/3)）。vfox 会把每个结果存在以参数为键的条目下，并在调用结束后整体回写缓存，所以普通的搜索可能会一直显示之前的列表，直到缓存过期；见 [故障排查](troubleshooting.md#列表没有刷新)。
- README 改为写 `vfox search clang -- --no-cache`。`vfox search clang --no-cache` 在 vfox 1.1.0 与 1.0.13 上都会失败（[vfox#808](https://github.com/version-fox/vfox/issues/808)）。
- 安装失败后不再留下 `.installing` 标记和不完整的 `v-<版本>` 目录：钩子改为抛出错误，而不是调用 `os.exit`，因此 vfox 会自行清理（[#4](https://github.com/version-fox/vfox-clang/issues/4)）。
- pixi 命令会对程序与参数加引号（Unix 与 Windows 均是），因此主目录包含空格时也能安装（[#5](https://github.com/version-fox/vfox-clang/issues/5)）。
- HTTP 请求失败时会说明原因：状态码不是 200 时写出状态码，清单中没有版本列表时明确说明，网络错误则保留原始信息。不再出现关于 nil 值的 Lua 报错（[#6](https://github.com/version-fox/vfox-clang/issues/6)）。
- 识别 macOS。vfox 报告的平台名是 `darwin`，而插件检查的是 `macos`，因此 macOS 上的每次安装都会以 `Unsupported environment` 停止（[#7](https://github.com/version-fox/vfox-clang/issues/7)）。
- 版本列表工具改为在 Update version list 工作流中由源码构建，仓库不再提交 23 MB 的二进制文件。工具中的正则表达式与插件一样，只匹配第一个 `<code>` 块（[#8](https://github.com/version-fox/vfox-clang/issues/8)）。
- 源文件带上 Apache 2.0 许可证头。
