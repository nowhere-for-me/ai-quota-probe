# 聚核 · AI 额度助手

把散在各家控制台的 **AI 余额、积分、配额**收进一个本地 Android App；需要时手动点一下签到。

**聚核（JuHe）** —— 把散在各家控制台的 AI 余额、积分、配额收进一个本地 App。

**当前状态：v0.1.0，额度侧可用，签到引擎已就绪但还没接平台。**
所有凭据只存在这台手机上，没有服务器、没有遥测、没有上传。

---

## 现在能做什么

| 能力 | 状态 |
|---|---|
| 总览：余额合计（USD 按汇率折算）、账号数、低额度计数 | ✅ |
| 5 个额度源：DeepSeek / Kimi / 硅基流动 / OpenRouter / 自定义中转站 | ✅ |
| 平台详情：各窗口剩余、进度条、30 天走势 | ✅ |
| 添加账号 / 刷新（打开 App 自动 + 下拉） | ✅ |
| 首启引导（隐私承诺 → 选平台 → 加第一个账号） | ✅ |
| 备份导出/导入（口令加密，走剪贴板） | ✅ |
| 签到引擎（DSL、串行队列、五种状态、验证码转人工） | ✅ 内核就绪 |
| 签到接入具体平台（Qoder/WorkBuddy/ZCode/Trae/MiniMax） | ⏳ 未做 |
| 智谱、Claude、ChatGPT 额度 | ⏳ 未做（见「已知限制」） |

## 安装

到 [Releases](../../releases) 下载 `juhe-0.1.0.apk`，用文件管理器点开安装（需允许「安装未知来源」）。

首次打开会走引导：勾选隐私说明 → 选平台 → 粘一个 API Key（比如 DeepSeek）→ 看到真实余额。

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

## 已知限制

- **Claude / ChatGPT 未接入**：`claude.ai` 在本机网络被区域封锁，`chatgpt.com` 与 `api.openai.com` 不可达（DNS 投毒/超时）。纯本地无代理做不了。
- **智谱未接入**：订阅用量接口需要登录态，尚未实测。
- **签到引擎没有对接真实平台**：需要账号才能验证，目前只有 mock 测试。
- Token 余量多数平台不提供，只能按余额估算（尚未实现）。
- 备份走剪贴板，没有文件选择器。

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
