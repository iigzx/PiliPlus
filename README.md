<div align="center">
    <img width="200" height="200" src="assets/images/logo/logo.png">
</div>

<div align="center">
    <h1>PiliPlus</h1>
    <p>使用 Flutter 开发的 BiliBili 第三方客户端</p>
    <p>本仓库在上游基础上增加了自动化签到与若干交互改进</p>
</div>

<br/>

## 适配平台

- [x] Android（arm64-v8a / armeabi-v7a / x86_64）
- [x] iOS
- [x] Windows x64
- [x] Linux x64
- [x] macOS

<br/>

## 本仓库新增 / 修改的功能

> 以下内容全部为本仓库相对上游的改动，其余功能与上游一致。

### 一、自动签到

设置 → 自动签到。每天首次启动时自动执行一次，也可随时手动「立即签到」。

**四个任务模块，可单独开关：**

| 任务 | 内容 | 说明 |
|---|---|---|
| 大会员每日经验 | `vipExpAdd` | 已领（69198）按「今日已领」处理，不重复请求 |
| 大会员月度权益 | `vipReceive` | 已领（69818）同样按已领处理，跳过 24 项下线权益 |
| 大积分签到与任务 | `sign` + 11 个任务 | 签到 +5；浏览类任务会员 4/4 到账 +40 |
| 游戏中心 Biu 币 | `sign_in` + `task` | 签到 +50；任务领奖待服务端下发任务后生效 |

**关键实现点：**

- **已领 ≠ 失败**：`69198` / `69818` / `235004` 一律按 `already` 处理。否则 `lastCheckinDate` 永远不写，每次启动都重跑一遍。
- **`allOk` 只由 `failed` 决定**：`skipped`（非大会员）和 `rejected`（业务拒绝）是确定性结果，重跑无意义。
- **浏览类任务做两轮复查**（8s + 8s）：上报返回 `code 0` 不等于到账，要等 `state` 变 3。
- **非大会员跳过 4 个浏览任务**：实测这些积分只发给会员，普通账号上报全部 `code 0` 但两轮复查始终 `0/4`。提前判断会员态可省 28 秒和 4 个无效请求。
- **Biu 币的 `.biligame.com` 登录态靠客户端自己写**：官方在登录成功时把同一批 cookie 的值复制到 passport 下发的每个 domain；服务端从不下发。所以必须先镜像 cookie 再请求，且**每个 POST 都要带 `csrf_token`**（H5 拦截器无条件注入）。

**日志**：始终写盘，不依赖 App 的日志开关。

| 平台 | 路径 |
|---|---|
| Windows | `%APPDATA%\com.example.piliplus\logs\checkin.log` |
| Android | `/data/data/com.example.piliplus/files/logs/checkin.log` |
| Linux / macOS | `<appSupportDir>/logs/checkin.log` |

设置 → 自动签到 → 「查看签到日志」可直接看最近 300 行，手机端还有「分享」按钮走系统分享导出（不需要 root）。

日志用单条 Future 链串行写入。多个任务并发对同一个 append 句柄 open/write/close 会互相截断，之前出现过半行乱码。

### 二、选图后跳过裁剪（可选，按场景开关）

设置 → 其它设置，三个独立开关，**默认全关**（保持上游行为）：

| 开关 | 影响 |
|---|---|
| 换头像跳过裁剪 | 编辑资料点头像，选完图直接上传，不弹裁剪页 |
| 发动态跳过裁剪 | 隐藏图片右上角的裁剪按钮，原图直传 |
| 收藏夹封面跳过裁剪 | 建收藏夹选封面，选完图直接上传，不弹裁剪页 |

打开后的效果：

- 保留原始字节：`imageQuality: 100` 且不传尺寸约束，`image_picker` 不会解码重编码，PNG 的 alpha 完整保留。
- 保留真实 MIME：上传时按文件头推断 `contentType`，服务端不会把 PNG 当成 JPEG。
- 原图会被搬到应用临时目录再上传：`image_picker` 会清理自己那批临时文件，直接用原路径会 `PathNotFoundException`。
- 头像遇到 GIF 会提示不支持，因为头像接口不接受动图。

> 三个开关互不影响。只想要头像跳裁剪就只开第一个，动态和收藏夹仍按原样弹裁剪页。

<br/>

## 构建

### 签名（仅 Android 发布包）

CI 使用四个固定名称的仓库 secret：

```
KEYSTORE_BASE64      # keystore 的 base64
KEYSTORE_PASSWORD    # store password
KEY_ALIAS            # key alias
KEY_PASSWORD         # key password
```

缺任何一个都会在 `Write key` 步骤直接失败，不会静默退化成 debug 签名。

### 触发构建

Actions → Build → Run workflow，勾选需要的平台，`tag` 留空则只产出 artifact，填写则同时创建 Release。

<br/>

## 说明

本项目仅供学习交流，所有内容版权归原作者及哔哩哔哩所有。使用本软件产生的任何后果由使用者自行承担。
