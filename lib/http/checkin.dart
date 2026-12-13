import 'dart:convert';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:uuid/v4.dart';

/// 签到相关接口。
///
/// 接口与判定逻辑全部来自已实测的 userscripts（scripts/bilibili、scripts/biligame）。
/// 这里只做 Dart 化：用项目统一的 [Request] + 指定账号的 cookie / csrf。
///
/// 多账号：所有方法都接收 [Account]，通过 `Options.extra['account']` 绑定，
/// AccountManager 才会给该请求注入对应账号的 cookie（否则一律走主账号）。
abstract final class CheckinHttp {
  static const String _vipPrivilege = '/x/vip/privilege/my';
  static const String _vipReceive = '/x/vip/privilege/receive';
  static const String _bpSignInfo =
      '/x/vip/vip_center/sign_in/three_days_sign';
  static const String _bpSign = '/pgc/activity/score/task/sign2';
  static const String _bpCombine = '/x/vip_point/task/combine';
  static const String _bpReceive = '/pgc/activity/score/task/receive/v2';
  static const String _bpCompleteV2 = '/pgc/activity/score/task/complete/v2';
  static const String _bpCompleteOnce = '/pgc/activity/score/task/complete';
  static const String _bpDeliver = '/pgc/activity/deliver/task/complete';
  static const String _bpMallEvent =
      'https://show.bilibili.com/api/activity/fire/common/event/dispatch';
  static const String _bpMallEventId = 'hevent_oy4b7h3epeb';

  // App 端「大积分」接口需要成套参数，缺 build 时「观看剧集」类任务会被拒。
  static const String _appBuild = '8800100';
  static const String _appVersion = '8.80.1';
  static final String _appStatistics = jsonEncode({
    'appId': 1,
    'platform': 3,
    'version': _appVersion,
    'abtest': '',
  });

  static Map<String, dynamic> _appQuery(Account account) => {
    'mobi_app': 'android',
    'platform': 'android',
    'build': _appBuild,
    'disable_rcmd': '0',
    'statistics': _appStatistics,
    'csrf': account.csrf,
    // buvid 由 web 端 App 请求一并带上；缺它时部分任务接口直接回 -500。
    'buvid': Pref.buvid,
  };

  static Options _opts(Account account, {Map<String, String>? headers}) => Options(
    extra: {'account': account},
    headers: headers,
  );

  static Map<String, String> get _referer => {
    'referer': 'https://big.bilibili.com/mobile/bigPoint/task',
  };

  /// 统一执行请求，网络层异常抛 [CheckinHttpError]。
  static Future<Map<String, dynamic>> _call(
    Future<Response<dynamic>> Function() send,
  ) async {
    try {
      final res = await send();
      final data = res.data;
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      throw CheckinHttpError('响应不是 JSON（HTTP ${res.statusCode}）');
    } on CheckinHttpError {
      rethrow;
    } catch (e) {
      throw CheckinHttpError(e.toString());
    }
  }

  // ---- 大会员权益（web 端） ----

  /// 账号 / 大会员状态：data.vipStatus === 1 才是大会员。
  static Future<Map<String, dynamic>> nav(Account account) => _call(
    () => Request().get(Api.userInfo, options: _opts(account)),
  );

  /// 权益清单：每项 {type, state}，state === 1 表示已领。
  static Future<Map<String, dynamic>> vipPrivilege(Account account) => _call(
    () => Request().get(_vipPrivilege, options: _opts(account)),
  );

  /// 领取每日经验（type 9，走独立接口），成功 code 0 且 is_grant true。
  static Future<Map<String, dynamic>> vipExpAdd(Account account) => _call(
    () => Request().post(
      Api.vipExpAdd,
      queryParameters: {'mid': account.mid, 'csrf': account.csrf},
      options: _opts(account),
    ),
  );

  /// 领取一项权益。type 见 userscripts 的 DEAD_TYPES / SUPER_ONLY。
  static Future<Map<String, dynamic>> vipReceive(Account account, int type) =>
      _call(
        () => Request().post(
          _vipReceive,
          queryParameters: {'passWrapper': true, 'csrf': account.csrf},
          data: {'type': type, 'platform': 'web', 'csrf': account.csrf},
          options: Options(
            extra: {'account': account},
            contentType: Headers.formUrlEncodedContentType,
          ),
        ),
      );

  // ---- 大积分（App 端「赚大积分」） ----

  /// 签到状态：data.three_day_sign.signed 是今天签没签的唯一可靠依据。
  static Future<Map<String, dynamic>> bpSignInfo(Account account) => _call(
    () => Request().get(
      _bpSignInfo,
      queryParameters: _appQuery(account),
      options: _opts(account, headers: _referer),
    ),
  );

  /// 执行签到。JSON body，签过返回 6007000。
  static Future<Map<String, dynamic>> bpSign(Account account) => _call(
    () => Request().post(
      _bpSign,
      queryParameters: _appQuery(account),
      data: jsonEncode({
        't': DateTime.now().millisecondsSinceEpoch,
        'device': 'phone',
        'ts': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      }),
      options: Options(
        extra: {'account': account},
        contentType: Headers.jsonContentType,
        headers: _referer,
      ),
    ),
  );

  /// 任务 + 余额：point_info.point 是余额，task_info.modules[].common_task_item[] 是任务。
  static Future<Map<String, dynamic>> bpCombine(Account account) => _call(
    () => Request().get(
      _bpCombine,
      queryParameters: _appQuery(account),
      options: _opts(account, headers: _referer),
    ),
  );

  /// 领取任务，state 0 -> 1。
  static Future<Map<String, dynamic>> bpReceive(Account account, String taskCode) =>
      _call(
        () => Request().post(
          _bpReceive,
          queryParameters: _appQuery(account),
          data: <String, dynamic>{
            'taskCode': taskCode,
            ..._appQuery(account),
          },
          options: Options(
            extra: {'account': account},
            contentType: Headers.formUrlEncodedContentType,
            headers: _referer,
          ),
        ),
      );

  /// 一次性福利 bonus / privilege，走旧 complete 接口。
  static Future<Map<String, dynamic>> bpComplete(Account account, String taskCode) =>
      _call(
        () => Request().post(
          _bpCompleteOnce,
          queryParameters: _appQuery(account),
          data: <String, dynamic>{
            'taskCode': taskCode,
            ..._appQuery(account),
          },
          options: Options(
            extra: {'account': account},
            contentType: Headers.formUrlEncodedContentType,
            headers: _referer,
          ),
        ),
      );

  /// 装扮商城（dress-view）：必须走 complete/v2，用旧 complete 会回 -500「服务器异常」。
  static Future<Map<String, dynamic>> bpCompleteV2(
    Account account,
    String taskCode,
  ) =>
      _call(
        () => Request().post(
          _bpCompleteV2,
          queryParameters: _appQuery(account),
          data: <String, dynamic>{
            'taskCode': taskCode,
            ..._appQuery(account),
          },
          options: Options(
            extra: {'account': account},
            contentType: Headers.formUrlEncodedContentType,
            headers: _referer,
          ),
        ),
      );

  /// 会员购（vipmallview）：show 域的事件接口，JSON body，不需要 referer。
  static Future<Map<String, dynamic>> bpMallEvent(Account account) => _call(
    () => Request().post(
      _bpMallEvent,
      data: jsonEncode({'csrf': account.csrf, 'eventId': _bpMallEventId}),
      options: Options(
        extra: {'account': account},
        contentType: Headers.jsonContentType,
      ),
    ),
  );

  /// 完成频道页浏览（追番 / 影视），上报前需停留 10 秒。
  static Future<Map<String, dynamic>> bpView(Account account, String position) =>
      _call(
        () => Request().post(
          _bpDeliver,
          queryParameters: _appQuery(account),
          data: <String, dynamic>{
            'position': position,
            ..._appQuery(account),
          },
          options: Options(
            extra: {'account': account},
            contentType: Headers.formUrlEncodedContentType,
            headers: _referer,
          ),
        ),
      );

  // ---- 游戏中心 Biu 币 ----
  //
  // 逆向结论（Bilibili-RE/DELIVERY-BiuCoin-v1-static.md，tv.danmaku.bili 9.23.0）：
  //  - 没有「换票」接口。官方在登录成功那一刻由 WebkitCookieHelper 把同一批
  //    cookie **值**复制写进 passport 下发的每个 domain（含 .biligame.com），
  //    之后打开游戏中心只是 loadUrl，不带任何票据。
  //  - 服务端从不通过 HTTP 下发 .biligame.com 的 cookie（8 个入口 Set-Cookie 全空，
  //    login_redirect.html 只 postMessage），所以「先 GET 落地页」永远拿不到。
  //  - csrf_token 就是 bili_jct 原文，无派生（H5: s.csrf_token=getCookie("bili_jct")；
  //    App: KNetJsbService#getCsrf 直接取 cookie_info.cookies["bili_jct"]）。
  //  - access_key 不参与鉴权（H5 bundle 里 0 次引用，App 只把它塞进 query 埋点）。
  //
  // 因此客户端要做的事只有一件：把 .bilibili.com 的 cookie 复制一份到 .biligame.com。

  /// 官方用的是 line3；line1/line2 是镜像，但跟着官方走更稳。
  static const String _biuBase = 'https://line3-h5-mobile-api.biligame.com';
  static const String _biuUser = '$_biuBase/api/h5/game/center/user';
  static const String _biuReferer = 'https://www.biligame.com';

  /// 需要镜像到 .biligame.com 的 cookie。
  /// SESSDATA 是服务端唯一登录凭据；bili_jct 是 csrf_token 来源；
  /// DedeUserID 供 H5 展示；buvid3/b_nut 用于风控关联。
  static const List<String> _biuCookieNames = [
    'SESSDATA',
    'bili_jct',
    'DedeUserID',
    'buvid3',
    'buvid4',
    'b_nut',
  ];

  /// 把该账号 `.bilibili.com` 域下的 cookie 复制到 `.biligame.com`。
  ///
  /// 等价于官方的 `WebkitCookieHelper.m168704h`：只复制**值**，不做任何变换。
  /// 直接写 `domainCookies`（与项目里 `setBuvid3` 同一套做法），避免依赖
  /// `saveFromResponse` 对 domain 前导点的归一化行为。
  ///
  /// 注意：`LoginAccount.toJson` 只导出 `bilibili.com` 域，所以镜像结果不落盘，
  /// 每次运行都要重新镜像一次——成本是几次内存操作，可忽略。
  ///
  /// 返回：镜像后能否按真实请求 URI 读到 SESSDATA。
  static Future<bool> biuMirrorCookies(Account account) async {
    final jar = account.cookieJar;
    final src = jar.domainCookies['bilibili.com']?['/'];
    if (src == null || src.isEmpty) return false;

    // 写法与 account.dart 的 setBuvid3 保持一致：三层嵌套 Map，用项目已有惯用法
    // 让字面量跟着目标类型推断，避免 `??= {'/': {}}` 被推断成 Map<dynamic, dynamic>。
    final path = (jar.domainCookies['biligame.com'] ??= {
      '/': {},
    })['/']!;

    var copied = 0;
    for (final name in _biuCookieNames) {
      final value = src[name]?.cookie.value;
      if (value == null || value.isEmpty) continue;
      path[name] = SerializableCookie(
        Cookie(name, value)
          ..domain = '.biligame.com'
          ..path = '/'
          ..httpOnly = name == 'SESSDATA',
      );
      copied++;
    }
    if (copied == 0) return false;

    try {
      final check = await jar.loadForRequest(
        Uri.parse('$_biuUser/sign_in/info'),
      );
      return check.any((c) => c.name == 'SESSDATA' && c.value.isNotEmpty);
    } catch (_) {
      return false;
    }
  }

  /// 登录态探针：`code 0` 才说明 biligame 域认得这个账号。
  static Future<Map<String, dynamic>> biuMyInfo(Account account) => _call(
    () => Request().get(
      '$_biuBase/game/center/h5/user/myinfo',
      options: Options(
        extra: {'account': account},
        headers: {'referer': _biuReferer},
      ),
    ),
  );

  /// 客户端必带的公共参数（`BiligameRequestInterceptor#commonParam`）。
  /// 逆向确认：只带 `sdk_type` 也能 code=0，但缺 `cur_host/client/request_id/buvid`
  /// 时服务端上下文不完整，出现过 `data=null`；跟着客户端补齐更稳。
  static Map<String, String> _biuCommon(Account account) {
    final ak = account.accessKey;
    return {
      'sdk_type': '1',
      'cur_host': 'app',
      'client': 'android',
      'request_id': const UuidV4().generate(),
      'buvid': Pref.buvid,
      // 官方拦截器还会带 uid 与 access_key（有就带）。task/list 返回 data=null
      // 时这两个是最后可能缺失的上下文，补上排除掉。
      'uid': '${account.mid}',
      if (ak != null && ak.isNotEmpty) 'access_key': ak,
    };
  }

  /// 所有业务接口都是 POST，**每个 POST 的 body 都带 `csrf_token`**。
  ///
  /// 这是 H5 axios 拦截器的行为（v1 报告 §2.1 原文）：
  /// `"post" == n && (s.csrf_token = BILI_JCT)` —— 无条件注入，不分接口。
  /// 实测证据：不带时 `task/list` 回 `-101`（同一个 cookie 下 sign_in/balance 都 0），
  /// 带上即 0；项目内所有实测脚本（t3/t9）也都是这么发的。
  ///
  /// 业务参数（如 `task_id`）仍按官方 `@Query` 放 query，body 只有 csrf_token。
  static Future<Map<String, dynamic>> _biuPost(
    Account account,
    String path, {
    Map<String, String> query = const {},
    bool csrfInBody = true,
  }) => _call(() {
    final q = <String, String>{..._biuCommon(account), ...query};
    final uri = Uri.parse('$_biuUser/$path').replace(queryParameters: q);
    return Request().post(
      uri.toString(),
      data: csrfInBody ? <String, dynamic>{'csrf_token': account.csrf} : null,
      options: Options(
        extra: {'account': account},
        contentType: csrfInBody ? Headers.formUrlEncodedContentType : null,
        headers: {'referer': _biuReferer},
      ),
    );
  });

  /// 签到状态。官方是 POST（`BiligameBaseApiService#signInInfo`）。
  static Future<Map<String, dynamic>> biuSignInfo(Account account) => _biuPost(
    account,
    'sign_in/info',
    query: {'type': '1'},
    csrfInBody: true,
  );

  /// 执行签到。
  static Future<Map<String, dynamic>> biuSign(Account account) => _biuPost(
    account,
    'sign_in/sign_in',
    query: {'type': '1'},
    csrfInBody: true,
  );

  /// 任务列表：业务参数无，body 只有 csrf_token。
  static Future<Map<String, dynamic>> biuTaskList(Account account) =>
      _biuPost(account, 'task/list');

  /// 领任务奖励：只带 `task_id`，**不需要任何极验参数**。
  ///
  /// 逆向确认（`TaskViewModel$getTaskReward$1` 用 mask=254 把 7 个验证码字段全置空）：
  /// 正常领奖就是空 body + query 里的 task_id。只有服务端返回 `-1017` 才需要
  /// challenge/validate/seccode/user_id 重发，那条路要过 WebView 极验，客户端做不了。
  static Future<Map<String, dynamic>> biuTaskReward(
    Account account,
    String taskId,
  ) => _biuPost(account, 'task/get/reward', query: {'task_id': taskId});

  /// 余额：`data.balance` 是 long，`type=1` 必填。
  /// 实测不带 `csrf_token` 会回 `-400`（type 已带），带上即通过。
  static Future<Map<String, dynamic>> biuBalance(Account account) => _biuPost(
    account,
    'currency/balance',
    query: {'type': '1'},
    csrfInBody: true,
  );
}

/// 网络层异常。任务层据此返回 CheckinStatus.failed。
class CheckinHttpError implements Exception {
  final String message;

  const CheckinHttpError(this.message);

  @override
  String toString() => message;
}
