# 自动签到模块（plug-in style）

按「搭积木」方式接入的自动签到：每个福利/站点是一个 `CheckinTask`，挂进注册表即可，调度、去重、历史、UI 全部自动复用。

接口与判定逻辑来自本项目已实测的 ScriptCat 用户脚本（`Userscripts/scripts/bilibili`、`Userscripts/scripts/biligame`），本模块只做 Dart 化，不重新抓包。

## 目录

```
lib/plugin/checkin/
  checkin_task.dart       任务基类（积木接口）
  checkin_result.dart     结果模型 / 状态枚举
  checkin_record.dart     一次运行的历史记录
  checkin_registry.dart   注册表（积木插槽）
  checkin_service.dart    调度服务（启动触发 / 去重 / 历史 / 通知）
  tasks/                  具体任务（积木块）
    vip_experience_task.dart   大会员每日经验
    vip_privilege_task.dart    大会员月度权益
    big_point_task.dart        大积分签到 + 浏览任务
    biu_coin_task.dart         游戏中心 Biu 币
lib/http/checkin.dart      签到接口封装
lib/pages/checkin/view.dart 设置 / 状态页
```

## 新增一个模块（积木）

1. 在 `tasks/` 下继承 `CheckinTask`，实现 `id / title / run()`。
2. 接口加到 `lib/http/checkin.dart` 的 `CheckinHttp`。
3. 在 `checkin_registry.dart` 的 `_builtin` 里加一行实例。
   UI 里的任务开关会自动出现（key 为 `checkinTask_<id>`），无需改页面。

判定约定与签到脚本一致：

- `run()` 不抛异常，失败转 `CheckinStatus.failed`；
- 前置不满足（未登录 / 非大会员）返回 `skipped`；
- 接口明确拒绝返回 `rejected`；
- 网络失败返回 `failed`，`CheckinService` 只在全部 ok 时写 `lastCheckinDate`，失败留待下次启动重试。

## 已接任务

| 任务 id | 说明 | 前置 |
|---|---|---|
| `vipExperience` | 每日 10 经验 | 大会员 |
| `vipPrivilege` | 月度权益（B 币券等，31 天一轮） | 大会员 |
| `bigPoint` | 大积分签到 + 浏览任务 + 复查落账 | 登录 |
| `biuCoin` | 游戏中心 Biu 币签到 + 领奖 | 登录 |

## 多账号

`CheckinService` 遍历 `Accounts.account.values` 里**所有已登录账号**，每个账号跑一遍所有启用的任务；
任务内部按各自账号判定 VIP（大会员专属任务对普通账号返回 `skipped`，不影响其它账号）。
每个请求通过 `Options.extra['account']` 绑定账号，cookie / csrf 都取对应账号的。
历史记录里每条结果带 `accountMid`，能看出是哪个账号签的。

> 注意：普通账号没有 Biu 币 / 大积分权益，对应任务会对它返回 `skipped` 或业务拒绝，属正常。
> 大会员账号今天已领过的项目会走 `already`（判定依据是接口返回的「已签/已领」状态，不是本地乐观计数）。

## 触发方式

- 自动：App 启动时 `CheckinService.maybeRunOnStartup()`（需 `Pref.enableCheckin`、有登录账号、今天未跑）。
- 手动：设置 → 其它设置 → 自动签到 → 立即签到（全部账号）。

## 大积分真实任务码（2026-12-12 实测，服务端 `combine` 返回）

`/x/vip_point/task/combine` 的 `task_info.modules[].common_task_item[]` 共 11 项。
`state`：0=未领取，1=已领取待完成，3=已完成。

| task_code | UI 名称 | 奖励 | 能否客户端自动化 |
|---|---|---|---|
| `bonus` | 大会员福利大积分 | +100/+200 | 能（旧 `complete`） |
| `privilege` | 浏览大会员权益页面 | +50 | 能（旧 `complete`） |
| `dress-view` | 浏览装扮商城主页 10 秒 | +10 | 能（`complete/v2`） |
| `animatetab` | 浏览追番频道 10 秒 | +10 | 能（`deliver`，需先停 10 秒） |
| `filmtab` | 浏览影视视频频道 10 秒 | +10 | 能（`deliver`） |
| `vipmallview` | 浏览会员购页面 10 秒 | +10 | 能（show 域事件接口） |
| `ogvwatchnew` | 观看剧集内容 | +40 | **不能**，`receive` 直接回 `6007000 不满足门槛条件` |
| `tvodbuy` | 购买单点付费影片 | +70 | 不能，同上 |
| `vipmallbuy` | 购买指定会员购商品 | — | 不能，同上 |
| `dressbuyamount` | 购买指定装扮商品 | — | 不能，同上 |
| `offlinetask` | 购买联动线下门店商品 | — | 不能，同上 |

实测（大会员账号）：签到 +5，四个浏览任务 `done=4/4`，**+40 积分真实到账**。
普通账号四个浏览任务上报都返回 `code 0`，但两轮复查始终 `done=0/4`、`+0` ——
这类积分只发给大会员，属预期行为，不是故障。

## 踩过的坑（改这块前必读）

1. **Hive 读出来的是 `_Map<dynamic, dynamic>`**。`fromJson` 的参数必须是 `Map`
   而不是 `Map<String, dynamic>`，否则 `as Map<String, dynamic>` 在启动时抛
   `type '_Map<dynamic, dynamic>' is not a subtype of type 'Map<String, dynamic>'`。
   这个异常发生在 `Get.find<CheckinService>()` 期间（`main.dart` 里、`runApp` 之前），
   **表现是进程起来了但窗口永远不出现**，看起来像"启动失败"。历史记录为空时不会触发，
   所以第一次跑完、第二次启动才炸。
2. **历史反序列化必须整体 try/catch**，单条坏数据只能丢弃，绝不能冒泡。
3. `/x/vip/privilege/my` 的 `data` 是 `{list: [...]}`，不是 `[...]`。
4. 大积分的 `dress-view` 走 `score/task/complete/v2`；旧 `complete` 只给 `bonus`/`privilege`，
   用错会回 -500「服务器异常」。
5. App 端大积分接口要带 `buvid`，缺了部分任务直接 -500。
6. Biu 币的 `.biligame.com` 登录态**不是服务端下发的**。逆向 `tv.danmaku.bili` 9.23.0
   确认（`Bilibili-RE/DELIVERY-BiuCoin-v1-static.md`）：官方在登录成功那一刻由
   `WebkitCookieHelper` 把同一批 cookie **值**复制写进 passport 下发的每个 domain
   （含 `.biligame.com`）；`app.biligame.com` / `www.biligame.com` / API 全部不下发
   Set-Cookie，`login_redirect.html` 只发一个 `postMessage`。所以「先 GET 落地页拿 cookie」
   永远不可能成功——必须客户端自己镜像（`CheckinHttp.biuMirrorCookies`）。
7. **已领 ≠ 失败**：`vipExpAdd` 的 `69198 用户经验已经领取`、`vipReceive` 的
   `69818 你已领取过该权益` 都必须按 `already` 处理，否则 `lastCheckinDate` 永远不写，
   每天每次启动都会重跑一遍（含 10 秒等待）。
8. `allOk` 只由 `failed`（网络/未知）决定。`skipped`（非大会员）和 `rejected`（业务拒绝）
   是确定性结果，重跑无意义，不能拦着当天记账。
9. 日志必须串行写：多个任务并发对同一个 append 句柄 open/write/close 会互相截断，
   之前出现过 `0 不满足门槛条件` 这种半行乱码。`CheckinLog` 用单条 Future 链排队。
10. 浏览类任务上报返回 `code 0` 不等于到账：实测会员账号 8 秒内 `state` 变 3（+20 分到账），
    普通账号第一轮复查仍是 0/4。所以复查做两轮（8s + 8s），并记录每项的实际 `state`。
11. 服务端真实任务码要有日志：代码靠 `task_code` 匹配，猜错只会「任务不出现」而不报错，
    `combine` 后会把 `code=state` 全表打出来。

## 日志

`CheckinLog` 始终写盘，不依赖「设置 → 日志」开关（那个只在 `Pref.enableLog` 打开后写
`.pili_logs.json`，且 release 下 logger 级别是 warning，签到正常流程不会留痕）。

- 位置：`<appSupport>/logs/checkin.log`
  - Windows：`%APPDATA%\com.example\piliplus\logs\checkin.log`
  - Android：应用私有目录 `files/logs/checkin.log`
- 内容：每次运行的头尾、每个任务的 HTTP 返回码与 message、复查结果、异常栈。
- 页面里「查看签到日志」直接读最近 300 行，可选中复制、可清空。
- 单文件超过 512 KB 自动轮转成 `.1`。

## 验证状态

- **编译已验证**：GitHub Actions `Build` run `48690307929`（commit `8e9a9d0`）Android + Windows 两个 job 全部 `success`，
  5 个产物（3 个 APK + portable zip + setup exe）体积与远端记录逐字节一致。
- 产物里 `libapp.so` 已确认包含 `CheckinService` / `CheckinRegistry` / `CheckinHttp` / `CheckinPage`
  与四个任务类（`VipExperienceTask`、`VipPrivilegeTask`、`BigPointTask`、`BiuCoinTask`），路由 `/checkin`、
  开关 `enableCheckin` / `checkinSilent` 均已编入。
- 注：`dart analyze lib` 对本仓库不适用——`common/widgets/**/dyn_*.dart` 等文件依赖定制 Flutter fork 的 API，
  官方 SDK 会报 159 个无关错误，故 `checkin-analyze.yml` 已移除，以 `Build` 编译结果为准。
- 首次 CI 编译暴露的 15 个类型/API 错误已全部修复（`const` 构造器里用 `DateTime.now()`、
  `Get.snackbar` 不存在、`material.dart` 与 `material_ui` 符号冲突、`NormalModel.onTap` 签名、
  `Request.request` 无 `method` 参数等）。
- **Biu 币已按逆向结论重写**：先 `biuMirrorCookies` 把 `.bilibili.com` 的
  `SESSDATA` / `bili_jct` / `DedeUserID` / `buvid3` / `buvid4` / `b_nut` 复制到
  `.biligame.com` 域，再用 `user/myinfo` 探针确认登录态，之后才是签到与任务。
  接口全改 POST（官方 `@POST`），域名改用官方的 `line3`，referer 用 `www.biligame.com`。

### Biu 币实测结果（2026-12-13）

签到**已打通**：

```
BiuCoin/543836267 mirror cookies -> true
BiuCoin/543836267 myinfo -> code=0 mid=543836267
BiuCoin/543836267 biuSignInfo -> code=0
BiuCoin/543836267 biuSign -> 0 success
BiuCoin/543836267 done: 签到 +50（第 12 天）
```

按 v2 契约（`DELIVERY-BiuCoin-v2-task-reward.md`）修正的四处：

| 项 | 之前 | 现在 |
|---|---|---|
| `status` 语义 | 非 0 即领 | 只领 `status==1`（0=待完成 1=待领取 2=已领取） |
| 参数位置 | `task/get/reward` 的 task_id 放 body | 全在 query，body 空（无 `@Body`/`@FormUrlEncoded`） |
| 风控码 | `-352/-412` | 改为 `-1017`（全树 8 处；`-352/-412` 出现 0 次） |
| 公共参数 | 只带 `sdk_type` | 补 `cur_host/client/request_id/buvid`（官方拦截器必带） |

另外 `currency/balance` 实测**必须带 `csrf_token`**（只带 `type=1` 会回 `-400`），已修。

**关键修正（2026-12-13 实测）**：`csrf_token` 不是"只有签到类接口才带"，而是
**每一个 POST 都要带**。证据是同一份 cookie 下：

```
biuSignInfo -> code=0        （带 csrf）
balance     -> code=0        （补了 csrf 后）
taskList    -> code=-101     （当时没带 csrf）
```

v1 报告 §2.1 引的 H5 axios 拦截器原文就是无条件注入：
`"post" == n && (s.csrf_token = BILI_JCT)`。v2 报告只看了 Retrofit 注解
（`@Query` 无 `@Body`）就判定"body 空"，漏了拦截器这一层。
`_refs/task-biu/` 里所有实测脚本（`t3_full.py`、`t9_tasklist.py`）也都是每个 POST 都带。
所以 `_biuPost` 的 `csrfInBody` 默认改为 `true`。

业务参数（`task_id` / `type`）仍按官方 `@Query` 放 query，body 只放 csrf_token。

### 后续实测（2026-12-13 晚）

| 现象 | 结论 |
|---|---|
| `taskList -> code=0 data=null groups=0 items=0` | **当日无任务**。认证链路已完整（同 cookie 下 `myinfo`/`biuSignInfo`/`balance` 全部 `code=0`），v1 报告用真实账号跑 40+ 脚本也是同样结果。等有任务时会自然出现。 |
| 普通账号 4 个浏览任务始终 `0/4`、`+0` | 这 4 项只给大会员发分。现在 `run` 开头判一次 `isVip`，非会员直接跳过，省 28 秒（10s+8s+8s）和 4 个无效请求。 |
| 「累计 0 天」但账号已签 11 天 | `reward_rule_list[].rewarded` 可能是 `true` / `1` / `"1"`，只判 `== true` 会漏。已改成宽松判断。 |
| `access_key` 分支永不触发 | PiliPlus 的 `account.hive` 只存 cookie（SESSDATA/bili_jct/DedeUserID），`accessKey` 字段是 `null`。所以官方拦截器的 `access_key` 参数在这条链路上传不上去，也不影响结果。 |

`task/list` 若长期返回 `data=null`，不要反复调参——`vip_status`、`balance`、签到都正常
就说明服务端确实没有下发任务，属预期。

### 日志在哪（各平台）

| 平台 | 路径 | 备注 |
|---|---|---|
| Windows | `%APPDATA%\com.example\piliplus\logs\checkin.log` | 若 `com.example\piliplus` 是软链则跟着走 |
| Android | `/data/data/com.example.piliplus/files/logs/checkin.log` | 应用私有目录，`getApplicationSupportDirectory()` |
| Linux/macOS | `~/.local/share/com.example.piliplus/logs/`、`~/Library/Application Support/com.example.piliplus/logs/` | 同上 |

**手机端最简单的方式不是找文件，而是用 UI**：设置 → 自动签到 → 「查看签到日志」→「分享」，
走系统分享把日志发到任意 App。root 手机也可以用 `su -c 'cat /data/data/com.example.piliplus/files/logs/checkin.log'`
或 `adb shell run-as com.example.piliplus cat files/logs/checkin.log`（debug 包才允许 `run-as`）。
