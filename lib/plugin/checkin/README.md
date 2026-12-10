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

## 验证状态

- 本机无 Dart/Flutter SDK（项目要求 Flutter 3.47.9），未跑 `dart analyze` / `flutter build`。
- 已用 GitHub Actions 做静态分析：`.github/workflows/checkin-analyze.yml`（`flutter pub get` + `dart analyze lib`），
  push 到相关路径或手动触发即可，无需本地 SDK。
- 本地已做静态校验：括号/引号配对、import 路径存在、`CheckinHttp` 方法调用与参数个数一致、
  任务 `run(Account)` 签名一致、无重复类名。
- 接口行为需真实账号实跑确认：尤其 Biu 币的 `csrf_token` 能否直接复用该账号主域的 `bili_jct`
  （浏览器里是 `.biligame.com` 域下的 SSO cookie，客户端里没有这份 cookie）。
