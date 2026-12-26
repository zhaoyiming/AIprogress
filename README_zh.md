# AIprogress

[English](README.md) · **简体中文**

在 Mac 桌面查看 Codex 和 Antigravity 的剩余额度、重置时间，以及 DeepSeek API 余额。支持小号和中号原生小组件。

[安装](#安装)　·　[数据来源](#数据来源)　·　[凭据与隐私](#凭据与隐私)　·　[开发与验证](#开发与验证)

![小号与中号小组件，使用模拟额度和余额](docs/images/widget-preview.png)

*预览使用模拟数据。百分比表示剩余额度，横杠表示服务没有返回这个时间窗口的数据。*

## 数据来源

| 服务 | 显示内容 | 使用前准备 |
| --- | --- | --- |
| OpenAI Codex | 5 小时、每周额度与重置时间 | 在本机登录 Codex，主应用通过 `account/rateLimits/read` 查询 |
| Google Antigravity | Gemini 和 Claude/GPT 共享额度分别显示 | 在本机登录 `agy`，确认 `agy usage --json` 可用 |
| DeepSeek | API 账户余额 | 在应用内配置 API Key |

“Claude/GPT 共享”指 Antigravity 账户内的额度池，无需单独的 Claude 订阅。项目还保留了 Cursor、Qwen Token Plan、火山引擎和 Qoder 的数据源，可按需启用。

## 安装

需要 macOS 14 或更高版本，以及带 Swift 6 工具链的完整 Xcode。当前提供源码，供本机编译使用。

```sh
git clone https://github.com/zhaoyiming/AIprogress.git
cd AIprogress
open AIprogress.xcodeproj
```

1. 在 Xcode 的 **Signing & Capabilities** 中，为 `AIprogress` 和 `QuotaWidget` 两个 target 选择自己的同一个开发团队。仓库没有预填签名信息。
2. 回到终端，在仓库目录运行 `LOCAL_COMPACT=1 ./scripts/install.sh`。脚本按本机架构构建、验证签名并安装到 `/Applications`。更新时请先退出旧版 AIprogress。
3. 在应用中启用需要的数据源。右键点按桌面，选择**编辑小组件**，搜索 **AIprogress** 并添加。

启用 Codex 或 Antigravity 后，关闭窗口会保留主应用在后台运行，约每 5 分钟尝试刷新。按 ⌘Q 完全退出会暂停这两项查询。小组件实际显示更新的时间还取决于 macOS 的调度。

## 凭据与隐私

- Codex 和 Antigravity 使用本机已登录的命令行工具。小组件读取整理后的额度快照。
- 签名构建可在 Xcode 为主应用和小组件同时启用 **Keychain Sharing**，指定同一访问组 `$(AppIdentifierPrefix)io.github.zhaoyiming.AIprogress.shared` 并匹配签名描述文件。退出旧版，先打开主应用。应用将凭据写入钥匙串并回读验证，确认一致才移除原 JSON。冲突副本会保留。升级时请保持访问组不变。
- 无上述权限的构建沿用本地文件。启用钥匙串后会阻止回退写入。手动输入的 API Key 和 Cookie 会以**未加密的 JSON** 存在本机小组件容器的 `credentials.json`，文件权限为 `0600`。同一用户权限下的程序仍可能读取它。请勿将该文件、登录凭据或含真实余额的截图提交到仓库或 Issue。
- 查询时各数据源会访问对应服务。预览脚本使用虚构数据，无需登录。

## 开发与验证

```sh
./scripts/test.sh
swift build
LOCAL_COMPACT=1 NO_SIGN=1 ./scripts/build.sh
./scripts/widget-preview.sh
```

`swift build` 编译共享模块 QuotaCore。`build.sh` 构建完整应用和扩展，输出到 `dist/AIprogress.app`。未签名构建仅用于编译验证，实际添加小组件需要签名。预览图由 `scripts/WidgetPreview/main.swift` 渲染。

## 致谢与许可

本项目基于沈凯（skysh3n）的 [ModelQuotaBar](https://github.com/skysh3n/ModelQuotaBar/tree/19b668a6009c0762392c54df67d8596349a5c44e)，加入了 Codex 和 Antigravity 额度查询、组合小组件和轻量构建选项。保留原作者版权声明，按 [MIT 许可证](LICENSE) 发布。
