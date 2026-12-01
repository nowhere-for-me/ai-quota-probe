# 聚核 · AI 额度助手

把散在各家控制台的 **AI 余额、积分、配额**收进一个本地 Android App；需要时手动点一下签到。

**聚核（JuHe）** —— 把散在各家控制台的 AI 余额、积分、配额收进一个本地 App。

**当前状态：v0.5.0。额度侧 6 个源可用（含 WorkBuddy 积分）；WorkBuddy 支持扫码登录，凭据可直接用于签到与查积分。**
所有凭据只存在这台手机上，没有服务器、没有遥测、没有上传。

---

## 现在能做什么

| 能力 | 状态 |
|---|---|
| 总览：余额合计（USD 按汇率折算 + 积分折算估值）、刷新时间、失败数 | ✅ |
| 5 个额度源：DeepSeek / Kimi / 硅基流动 / OpenRouter / 自定义中转站 | ✅ |
| 平台详情：各窗口剩余、进度条、30 天走势 | ✅ |
| 添加账号 / 刷新（打开即刷新 + 网络失败自动重试） | ✅ |
| 首启引导（隐私承诺 → 选平台 → 加第一个账号） | ✅ |
| **签到：WorkBuddy / Trae**（先探后领、设备号派生、9074 重试） | ⚠️ 协议实现完成，**未用真账号验证** |
| 刷新日志面板（逐条结果、耗时、失败原因，仅存内存） | ✅ |
| 积分 → 余额估算（单价可改，标注来源） | ✅ |
| 备份导出/导入（口令加密，走剪贴板） | ✅ |
| Qoder / ZCode / MiniMax 签到 | ⏳ 未做 |
| 智谱、Claude、ChatGPT 额度 | ⏳ 未做（见「已知限制」） |

## 安装

到 [Releases](../../releases) 下载 `juhe-0.5.0.apk`，用文件管理器点开安装（需允许「安装未知来源」）。

首次打开会走引导：勾选隐私说明 → 选平台 → 粘一个 API Key（比如 DeepSeek）→ 看到真实余额。

## API 管理

设置 → **API 管理**：查看所有账号、凭据掩码、删除账号。

第一次进入要**设一个密码**（至少 4 位，只存 `盐 + 迭代哈希`，不存明文）；之后每次进入都要输。
忘记密码只能清空数据重设——这是本地保护，不是保险箱。

还没选平台时粘上 Key，可点「本机识别 Key 格式（不联网）」查看前缀提示。通用 `sk-` 不能区分签发方；应用不会轮询各家试 Key，也不会根据提示自动选平台。请确认签发平台，再点「保存并测试」。切换已选平台会清空原凭据。

网页读余额只在配置的 HTTPS 站点读取：只展示已知余额字段的数值和 HTTP 状态，不展示接口返回的原文。需要重新登录时，可先完成登录，再回到原站点读取。

## 关于签名

构建用的签名 keystore 固定在仓库 Secret 里（`ANDROID_DEBUG_KEYSTORE_B64`），
所以**后续版本可以覆盖安装**，不需要卸载重装。

v0.6.1 及更早的包每次构建签名都不同，从旧版升到 v0.6.2 需要一次「导出备份 → 卸载 → 重装 → 导入备份」。

## 隐私设计

- API Key / Cookie 存在 **Android Keystore**（`flutter_secure_storage`），SQLite 里只有引用名
- 没有自建服务端，请求从手机直连各平台
- 无崩溃上报、无第三方 SDK 上报
- 系统备份已关闭（`allowBackup=false`），防止数据库被云备份带走
- **卸载即丢**；要留数据就用「设置 → 导出备份」，导出一段口令加密的文本

## 支持的平台

| 平台 | 方式 | 说明 |
|---|---|---|
| DeepSeek | `GET /user/balance` | 官方接口，已验证真实调用 |
| Kimi | `GET /v1/users/me/balance` | 主余额 + 现金/代金券拆分 |
| 硅基流动 | `GET /v1/user/info` | 成功码是 20000 |
| OpenRouter | `/api/v1/credits` → 退化到 `/auth/key` | 看总 credits 需要 provisioning key |
| 自定义中转站 | `/api/user/self` → `/v1/dashboard/billing/*` → `/v1/credits` | new-api 的 `quota_per_unit` 可配（默认 500000） |

## 签到

签到是**手动**的：不会后台自动跑，也不会偷偷请求。

- 入口：底部「签到」页，每行一个按钮 + 「全部签到」（严格串行）
- 流程：**先查「今天是否已领」**，已领不会再发领取请求
- 凭据：可以点「在 App 内登录」直接扫码/手机号登录，自动识别 JWT 并填入；也可以手动粘客户端里的 JWT。两者都只存本机 Keystore
- 失败即停：401 归「登录过期」、429 归「被拦截」，不会反复重试触发风控

### WorkBuddy：扫码登录（推荐）

不是抓 Cookie，而是走网关的登录协议：

```
POST /v2/plugin/auth/state?platform=workbuddy  → { state, authUrl }
GET  /v2/plugin/auth/token?state=...           → 11217 等待 / 0|200 成功
```

在 App 内打开 `authUrl` 登录，后台每 2 秒轮询一次，成功后自动填入凭据（accessToken + uid + domain）。
拿到的是**给 API 用的 token**，所以签到与积分查询都能直接用。

### App 内登录怎么拿凭据（备用）

点「在 App 内登录」→ 在 App 里完成登录 → 点「我已登录，读取凭据」：

1. 读 `localStorage` 与 `document.cookie`
2. 用 JWT 形状正则扫出所有候选，列出「来源」（如 `localStorage.access_token`）
3. 顺带识别 `refreshToken` 与 `deviceId`（有就用真实的，没有才派生）
4. 你选一个候选填入

只读取存储，**不做任何页面点击**。

协议细节（来自对社区实现的对齐，非猜测）：

| 平台 | 端点 | 关键点 |
|---|---|---|
| WorkBuddy | `/v2/billing/meter/checkin-activity-status` → `daily-checkin` | `X-User-Id` 取 JWT sub；`400 + 10001` 归「已签到」 |
| Trae | `api.trae.cn/.../checkin_credits/status` → `claim` | `authorization: Cloud-IDE-JWT`；`x-device-id` 必须纯数字；`9074` 换设备号重试一次 |

## 积分估值

积分无法直接当钱用，所以折算一律标 `≈`，并且**单价可改**。

| 平台 | 默认单价 | 来源 |
|---|---|---|
| WorkBuddy | ¥0.0156 / 积分 | 高级版 ¥140 / 9000 积分（官方价格页，2026-11） |
| Trae | ¥0.0223 / 积分 | Pro ¥89 / 4000 积分（社区实测账单） |
| 其它 | ¥0.02 兜底 | 同类工具均值 |

同一平台不同套餐单价差 2~3 倍，所以「余额」和「估算」在代码里**始终分开存**，只在展示时相加——单价错了你也能一眼看出哪部分是猜的。

## 已知限制

- **Claude / ChatGPT 未接入**：`claude.ai` 在本机网络被区域封锁，`chatgpt.com` 与 `api.openai.com` 不可达（DNS 投毒/超时）。纯本地无代理做不了。
- **智谱未接入**：订阅用量接口需要登录态，尚未实测。
- **WorkBuddy / Trae 签到未用真账号验证**：协议对齐社区实现，但接口可能已变，UI 上标了「未验证」。
- Token 余量多数平台不提供，只能按余额估算（尚未实现）。
- 备份走剪贴板，没有文件选择器。
- 签到只有 WorkBuddy / Trae；Qoder 国内、ZCode、MiniMax 还没做，Qoder 国际版做不了（依赖原生设备组件）。

## 开发

```bash
flutter pub get
flutter analyze
flutter test
```

真机联调（需要 Key，默认跳过）：

```bash
DEEPSEEK_KEY=sk-xxx flutter test test/live_deepseek_test.dart
```

**不要提交真实 Key**：CI 会跑 gitleaks 风格检查（待接入），测试只从环境变量读。

目录：

```
lib/
├─ core/       错误模型、统一额度模型
├─ data/       SQLite 表、Repository、Keystore 封装
├─ providers/  各平台适配器 + 注册表
├─ checkin/    签到 DSL、runner、串行队列
├─ backup/     口令加密备份
├─ widgets/    动效与曲线
├─ features/   总览 / 详情 / 签到 / 设置 / 引导 / 调试台
└─ state/      取数编排
```

## 许可

AGPL-3.0。参考过的开源项目：

- [QuotaPanel](https://github.com/open-tecmz/quotapanel)（Apache-2.0）：额度接口调研
- [CreditDaddy](https://github.com/techysy/CreditDaddy)（AGPL-3.0）：签到链路思路

本项目为 Dart 重写，未直接复制上述项目代码。
