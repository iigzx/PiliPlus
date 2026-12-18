# PiliPlus

> 上游 `bggRGjQaUbCoE/PiliPlus`（Flutter 写的 B 站第三方客户端）的个人 fork，仓库 `iigzx/PiliPlus`。
> 加了自动签到和选图跳过裁剪两组功能。

## 概要

- 状态: `active`
- 语言/平台: Dart / Flutter（Android、iOS、Windows、Linux、macOS）
- 产物: GitHub Release，11 个资产（android ×3、ios ×1、linux ×4、macos ×1、windows ×2）
- 当前版本: `2.2.2+1`（`pubspec.yaml` 的 `version`，与上游 tag 对齐）

## 命令

```bash
# 构建（本地单平台，仅调试用；正式出包走 CI）
flutter build apk --release --split-per-abi --dart-define-from-file=pili_release.json

# 触发全平台 CI（tag 留空则只出 artifact，不建 Release）
gh api -X POST repos/iigzx/PiliPlus/actions/workflows/448520919/dispatches \
  -f ref=main \
  -f 'inputs[build_android]=true' -f 'inputs[build_ios]=true' \
  -f 'inputs[build_mac]=true' -f 'inputs[build_win_x64]=true' \
  -f 'inputs[build_linux_x64]=true' -f 'inputs[tag]=2.2.2'

# 推送（SSH 最稳，HTTPS 常被 Watt/代理打断）
git push git@github.com:iigzx/PiliPlus.git main
```

## 规则

<!-- 只写本项目特有的规则；全局规则继承工作区 AGENTS.md，不要在这里重复 -->

- MUST: 改完跑真实构建验证，贴原始输出。Flutter 代码改动至少要过一次 CI 编译。
- MUST: commit message 写「为什么改」，不只是「改了什么」。
- NEVER: 改 `README.md` / `README.en.md`（已恢复成上游原样，保持能无冲突合并上游）。
- NEVER: 为「精简」合并功能性重复代码。`build.yml` 里三个 Android 上传步骤看着重复，实际是三个不同 ABI，合并后必须下 75 MB 全量。
- NEVER: 在 CI 里静默吞掉签名 secret 缺失，必须 `::error::` 硬失败。
- NEVER: 用 `archive: false` 传多个文件（`upload-artifact` 只允许单文件）。
- 注意: **fork 仓库的 Actions 会被 GitHub 自动禁用**（长时间不跑就关）。触发时报
  `422 Actions has been disabled for this repository`，`repos/.../actions/permissions`
  却仍返回 `enabled: true`，很容易误判。解法：去浏览器仓库的 Actions 页面点一下启用，
  然后再 dispatch。另外 `api.github.com` 被 Watt Toolkit 劫持到 127.0.0.1 时 `curl` 会返回 000，
  但 `gh` 走自己的通道仍可用，别被 curl 的失败误导。
- 注意: **macOS runner 排队极易超 15 分钟被取消**（日志原话 "capacity constraints"）。
  症状是 job `conclusion=cancelled` 且 `steps=[]`（一步都没跑）。这不是代码问题，
  重跑时把其它平台关掉（`build_android=false` 等）只跑 iOS/mac 即可提高成功率。
- MUST: 渠道化的 app 请求，`mobi_app` / `app-key` 头 / 签名 appkey 三者必须同一渠道（走 `Options.extra` 的 `appkey`/`appsec` 覆盖，不要全局改 `Constants.appKey`）。

## 笔记

- 2026-12-13: 首页推荐流加了「国际版」来源。**`x/v2/feed/index` 的内容只由 `mobi_app` 决定**，跟 appkey/UA 无关（用国内粉版 key 签 `android_i`，返回的仍是国际版内容；反向同理）。实测：`android` 9 条 + 1 广告 + 兴趣选择卡；`android_i` 8~10 条、**0 广告、无兴趣选择卡**、单列 `small_cover_v2`；`android_hd` 单页 **20 条** 0 广告。原「App 端」是混搭身份（参数 `android_i`、签名和 UA 却是 HD 的），现已拆开：App 端 = 国内 `android`，国际版 = `android_i`。对照组脚本在 Bilibili-RE `scripts/probe_feed_channel.py`，结论文档 `docs/05-业务功能/08-首页推荐流渠道分流.md`。CI `bc478e6` 五平台编译全绿。
- 2026-12-13: 自动签到四模块全部打通，双端实测。三条铁律：① 已领 ≠ 失败（`69198`/`69818`/`235004` → `already`，否则每次启动重跑）② `allOk` 只由 `failed` 决定 ③ 上报 `code 0` ≠ 到账（浏览任务要等 `state` 变 3，两轮复查 8s+8s）。
- 2026-12-13: Biu 币的 `.biligame.com` 登录态靠客户端自己写（官方登录时把 cookie 值复制到每个 domain，服务端从不下发）。**每个 POST 都要带 `csrf_token`**，这是 H5 axios 拦截器无条件注入的，v2 逆向报告只看 Retrofit 注解漏了这层。
- 2026-12-13: 选图跳过裁剪做了两个开关（头像、收藏夹封面），默认全关。动态发布的裁剪是用户主动点铅笔按钮的可选操作，不需要跳过，已确认删除。
- 2026-12-13: CI 签名 secret 名踩了 4 次坑（一直靠猜上游用什么）。固定四个：`KEYSTORE_BASE64` / `KEYSTORE_PASSWORD` / `KEY_ALIAS` / `KEY_PASSWORD`。涉及外部配置时第一步就问清楚，不要猜。
- 2026-12-13: 上游 bug 两个：① 子 workflow 用 `github.event.inputs.tag` 判断，但 `workflow_call` 调用时该值为空，导致 ios/mac/linux/win 的产物永远挂不上 Release（应为 `inputs.tag`）② rpm 打包 `find -exec mv` 按字母序先搬走 debuginfo 包，发布出去的是 11 KB 空壳。
- 2026-12-13: 首页推荐流又加了两项：**HD 平板渠道** + **可配置 `fresh_type`**。硬结论：① `fresh_type` 对 Web 端影响极大（交替采样各 269 条，`1` 中位 395s vs `4` 中位 130s，差 3 倍），对 App 端在噪声内；上游把 Web 端写死成 4，所以「Web 推短视频」是参数不是特性。② HD 单页固定 20 条，`ps`/`column`/`flush` 全改不动。③ 两个账号的渠道排序互相矛盾（大会员 App≫Web，普通 Web>App），说明账号画像权重高于渠道，别用单账号下结论。
- 2026-12-14: **上一轮的渠道排序结论大部分被推翻**。① 两个账号的观看习惯其实高度相似（历史记录：中位 137s vs 88s、完成度 17% vs 21%、分区 Jaccard 48%），所以「账号画像不同」解释不了排序矛盾。② 真凶是**会话间方差**：同一 (账号,渠道) 8 个会话的中位波动 1.6~3.5x，比跨渠道差异（1.8~2.4x）还大。单次运行内的 bootstrap CI 会严重低估不确定性。③ 配对检验（背靠背 30 轮符号检验）后，**唯一稳定可信的渠道效应是大会员 `国内 App > Web`（28:2，p<0.001，中位差 339s）**；HD 最短、App 系排序全部不显著。④ `fresh_type` 是唯一跨账号复现的强效应：2.76x vs 2.75x，两账号一致。
- 2026-12-14: **推荐池按账号完全隔离，buvid 参与分桶**。① 同一个人的两个账号（唯溯/小破站），UP主重叠 0.0000，**比同账号连续刷两次（0.007~0.015）还低** —— 服务端不跨账号共享画像。② buvid 是推荐分桶键：换随机 buvid 后话题分布 JS 散度 0.36 vs 地板 0.11（p<0.001），学习类 26.4%→4.7%，军事/动物/二次元从 0 涨起。③ 机制是**分桶不是冷启动降权**：3 个随机 buvid 各连打 12 次，学习类三段都没回升。④ **buvid 不能用来判断归属**：同人两账号 buvid 不同、异人 buvid 相同（PiliPlus 按账号存的可改字段）。
- 2026-12-14: **选指标要选有分辨力的**。测 buvid 效应连废两版：v1 用 UP主 Jaccard（两组都≈0，这个接口本来就极少重复）；v2 用 tname 的 JS 散度（tname 是标签级"自学英语"/"乔尼"，极度长尾，地板 JS 就有 0.77，上限 0.833）。v3 把 tname 归成 10 个大类再算 JS + 置换检验才测出来。**长尾标签不能直接算分布距离**。
- 2026-12-14: **做 A/B 必须配对，不只是交替**。交替只保证时间上均匀，但两组样本仍来自不同时刻；分布随时间漂移时，必须背靠背配对打 A/B 再比**差值符号**（符号检验），才能把时间成分差掉。比较渠道前先测同渠道的跨会话方差，`会话极差 ≥ 跨渠道比` 就是噪声。
- 2026-12-13: **做 A/B 必须交替采样，不能分块**。这个接口每次返回全新内容（同渠道连续两次 id 交集 0 条），且单次噪声极大。分块采样（A 打 12 次再 B 打 12 次）会得出「App 端 fresh_type 有强效果」的假结论，改成交替后差异消失。
- 2026-12-13: 未验证项：Biu 币任务领奖（`task/get/reward`）逻辑已写但从未真实触发，服务端一直 `task/list` 返回 `data=null`（当日无任务）。等有任务时日志会出现 `status=1`。

## 详细文档

本地交接文档在 `.fork-docs/`（**不进仓库**，靠 `.git/info/exclude` 忽略）：

| 文件 | 内容 |
|---|---|
| `.fork-docs/AGENTS.md` | 热路径：硬规则、路径表、已实现改动摘要 |
| `.fork-docs/FORK.md` | 冷路径：每个改动的动机/实现/证据/踩坑，17 KB |
| `.fork-docs/README.local.md` | 给人看的功能说明 |

签到插件自己的 API 契约笔记在 `lib/plugin/checkin/README.md`（**这个进仓库**，属于代码文档）。

- 2026-12-15: **App 端推荐和官方差很多的根因是设备指纹是假的**。`video.dart`/`live.dart` 里 `fp_local`/`fp_remote` 写死 64 个 1、`session_id` 写死 `11111111`。官方是真实 fp（`MD5(buvid_remote+model+radio)+时间戳+随机+校验`，持久）、随机 session_id、buvid 优先用 `buvid_remote`（`BuvidHelper.getBuvid()`，remote 来自首次启动的 `POST /x/polymer/buvid/get`）。真机值、算法、方案见 `.fork-docs/FORK.md` 第十节 与 Bilibili-RE `docs/02-架构与组件/03-设备指纹与BUVID.md` §8~§10。**已实现**：fp/session/buvid_remote（4ecb74f）、per-account UA/statistics（23b57a1）、UA 对齐 9.x 格式（b7f3368）、osVer/network 自动读设备+可覆盖与帮助页（05dedc2）、channel 文案订正（57c2e1f）。

## 待办

- [x] **设备信息从真机读取**（已完成）：`DeviceEnv` 读 model（device_info_plus）/ radio（MethodChannel → Build.getRadioVersion）/ osVer（RELEASE）/ network；账号字段留空 = 自动、填了 = 覆盖。
  - 目标：改成从设备真实读 `Build.MODEL` / `Build.getRadioVersion()`，不再需要用户手填
  - 原因：fp 前 32 位 = `MD5(buvid_remote + model + radio)`，硬编码只对一台机器有效
  - 路径：写 Platform Channel（Android 侧 `Build.MODEL` / `Build.getRadioVersion()`）→ 注入 Dart
  - 详见 `.fork-docs/FORK.md` 第十节

- 2026-12-18: 清数据复测 `channel`（旧抓包跨版本覆盖污染，`environment_prefs/channel_id` 首启写入后不变）：9.24 直链 / HD 2.0.1 / 8.91.1 都是 `master`，6.56 一加/魅族是 `oppo_tv.danmaku.bili_20200623`；`bili` 不可复现已撤回。帮助页和设置文案已订正（57c2e1f）。
- 待定：HD 渠道预设仍是 2.0.1/build 2001100/model 写死（未更新到 2.5.1/2051100）；`innerVer` 目前一律 `build+10`（8.91.1 实测是 `=build`，只影响用户手动填旧版 build 时）。

- 2026-12-18: model/radio 真机读取（留空=自动）+ HD 预设更新 2.5.1（build 2051100、UA 无重复版段、innerVer=build）；innerVer 一律 +10 保留（实测 8.91.1 64 位 =build+10（8911110）、32 位 =build（8911100），ABI 相关；64 位默认正确）。RE 旧抓包目录已打 CHANNEL_TAINTED 标。

- 2026-12-18: `DeviceEnv.init()` 改为 main 的 `Future.wait` 里 await（之前 runApp 后 fire-and-forget，首屏请求可能先发出、UA network 用兜底 0；18:21 抓包实证）。
