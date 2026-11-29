# ai-quota-probe

AI 额度助手的 **S0 探针**：只做两件事，用来验证可行性。

1. **登录探针**：内置 WebView 打开各平台登录页，登录后读 Cookie 与 localStorage，可一键复制。
2. **接口探针**：填 URL / Header / Body，直接看状态码与响应，用来验证余额接口和字段路径。

## 怎么装

到 Actions 产物页下载 `ai-quota-apk`，解压得到 `app-release.apk`，用文件管理器点开安装（需要允许「安装未知来源」）。

## 怎么用（S0 任务清单）

对每个平台：

1. 「登录探针」→ 点平台 chip → 在 WebView 里登录。
2. 登录成功后点「读 Cookie」，确认条数不为 0。
3. 找签到页：把 URL 栏改成签到页地址，点「打开」，看能否正常显示。
4. 点「复制」，把摘要贴回来（**值会被带出来，贴之前自行删掉敏感部分**）。

接口：

1. 「接口探针」→ URL 填端点，Headers 填 `Authorization: Bearer sk-...`。
2. 发送，看返回 JSON；敏感 key 请先自行打码再贴。

## 本地构建

工程只提交 `lib/` 与 `pubspec.yaml`；CI 里用 `flutter create` 生成 `android/` 再打包，避免把生成的 Gradle 文件堆进仓库。

本机是 aarch64，Flutter 的 Linux SDK 只有 x64，且 aapt2 只有 x86-64，所以**这台手机无法本地编译**，必须走 CI。

## 许可

AGPL-3.0（见仓库根 LICENSE）。