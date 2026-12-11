import 'dart:convert';

import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:dio/dio.dart';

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

  static const String _biuApi =
      'https://line1-h5-mobile-api.biligame.com/api/h5/game/center/user';
  static const String _biuQ = 'sdk_type=1&type=1';

  /// Biu 币请求需要 biligame 域的 csrf_token（即 bili_jct）。
  /// 客户端没有 .biligame.com 的 cookie，直接复用该账号的 bili_jct。
  static Future<Map<String, dynamic>> _biu(
    Account account,
    String path, {
    String method = 'GET',
    Map<String, String>? data,
  }) => _call(() {
    final body = data == null ? null : <String, dynamic>{
      ...data,
      'csrf_token': account.csrf,
    };
    return Request().request(
      '$_biuApi/$path?$_biuQ',
      data: body,
      options: Options(
        extra: {'account': account},
        method: method,
        contentType: Headers.formUrlEncodedContentType,
        headers: {'referer': 'https://app.biligame.com/'},
      ),
    );
  });

  static Future<Map<String, dynamic>> biuSignInfo(Account account) =>
      _biu(account, 'sign_in/info');

  static Future<Map<String, dynamic>> biuSign(Account account) =>
      _biu(account, 'sign_in/sign_in', method: 'POST');

  static Future<Map<String, dynamic>> biuTaskList(Account account) =>
      _biu(account, 'task/list');

  static Future<Map<String, dynamic>> biuTaskReward(Account account, String taskId) =>
      _biu(account, 'task/get/reward', method: 'POST', data: {'task_id': taskId});

  static Future<Map<String, dynamic>> biuBalance(Account account) =>
      _biu(account, 'currency/balance');

  /// 尝试让 biligame 域拿到登录态。
  ///
  /// B 站登录后 SSO 会在 `.biligame.com` 也写一份 SESSDATA / bili_jct，
  /// 但客户端登录只写 `.bilibili.com`，所以 h5 接口一律 -101。
  /// 这里用该账号的 cookie jar 访问一次 `app.biligame.com`，若服务端下发
  /// Set-Cookie，jar 会按域存下来，后续请求就能带上。
  ///
  /// 返回：jar 里是否已出现 biligame 域的 SESSDATA。
  static Future<bool> biuWarmup(Account account) async {
    try {
      await Request().get(
        'https://app.biligame.com/',
        options: Options(extra: {'account': account}),
      );
    } catch (_) {
      // 落地页打不开也不影响后面的判定
    }
    try {
      final cookies = await account.cookieJar.loadForRequest(
        Uri.parse('https://line1-h5-mobile-api.biligame.com/api/h5/game/center'),
      );
      return cookies.any(
        (c) => c.name == 'SESSDATA' && c.value.isNotEmpty,
      );
    } catch (_) {
      return false;
    }
  }
}

/// 网络层异常。任务层据此返回 CheckinStatus.failed。
class CheckinHttpError implements Exception {
  final String message;

  const CheckinHttpError(this.message);

  @override
  String toString() => message;
}
