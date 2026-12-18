import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/accounts/grpc_headers.dart';
import 'package:PiliPlus/utils/device_env.dart';
import 'package:PiliPlus/utils/device_fp.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart' show Options;
import 'package:hive_ce/hive.dart';

sealed class Account {
  Map<String, dynamic>? toJson() => null;

  Future<void>? onChange() => null;

  Set<AccountType> get type => const {};

  bool get activated => false;

  set activated(bool value) => throw UnimplementedError();

  String? get accessKey => throw UnimplementedError();

  DefaultCookieJar get cookieJar => throw UnimplementedError();

  String get csrf => throw UnimplementedError();

  Future<void> delete() => throw UnimplementedError();

  Map<String, String> get headers => throw UnimplementedError();

  Map<String, String> get grpcHeaders => throw UnimplementedError();

  bool get isLogin => throw UnimplementedError();

  int get mid => throw UnimplementedError();

  String? get refresh => throw UnimplementedError();

  set buvid(String value) => throw UnimplementedError();
  String get buvid => throw UnimplementedError();

  /// 服务端下发的 buvid（官方 `buvid_remote`），空串表示没有
  String get buvidRemote => throw UnimplementedError();
  set buvidRemote(String value) => throw UnimplementedError();

  /// 用于 fp 计算的设备型号（官方取 `Build.MODEL`）
  String get deviceModel => throw UnimplementedError();
  set deviceModel(String value) => throw UnimplementedError();

  /// 用于 fp 计算的基带版本（官方取 `Build.getRadioVersion()`）
  String get radioVersion => throw UnimplementedError();
  set radioVersion(String value) => throw UnimplementedError();

  /// 手填的 fp；空串表示按官方算法自动生成
  String get fpLocal => throw UnimplementedError();
  set fpLocal(String value) => throw UnimplementedError();

  /// `build` 覆盖；空串表示用渠道预设
  String get appBuild => throw UnimplementedError();
  set appBuild(String value) => throw UnimplementedError();

  /// `channel` 覆盖；空串表示用渠道预设
  String get appChannel => throw UnimplementedError();
  set appChannel(String value) => throw UnimplementedError();

  /// 用哪个 buvid 发请求：0=自动(remote 优先) 1=强制 remote 2=强制 local
  int get buvidMode => throw UnimplementedError();
  set buvidMode(int value) => throw UnimplementedError();

  /// UA 里的 `osVer`（Android 版本号，如 16）；空串 = 自动读设备
  String get osVer => throw UnimplementedError();
  set osVer(String value) => throw UnimplementedError();

  /// UA 里的 `network`（2=Wi-Fi 1=移动数据 0=其它）；空串 = 自动读当前网络
  String get network => throw UnimplementedError();
  set network(String value) => throw UnimplementedError();

  /// 实际发给服务端的 buvid：remote 优先，空则回落 local
  String get effectiveBuvid {
    final remote = buvidRemote;
    if (buvidMode == 2 || remote.isEmpty) return buvid;
    return remote;
  }

  /// 实际发给服务端的 fp：手填的优先，否则按官方算法现算
  String get effectiveFp {
    final custom = fpLocal;
    if (custom.isNotEmpty) return custom;
    return DeviceFp.cached(
      buvid: effectiveBuvid,
      model: effectiveDeviceModel,
      radio: effectiveRadioVersion,
    );
  }

  // ---- 由该账号 appBuild / appChannel 派生的客户端身份（per-account） ----

  /// appBuild 解析成数字；空 / 非法 → 默认 8430300
  int get appBuildInt {
    final v = int.tryParse(appBuild.trim());
    return (v != null && v > 0) ? v : 8430300;
  }

  /// 版本名：由 appBuild 推导（9.23.0→9230300，8.43.0→8430300）
  String get appVersion {
    final b = appBuildInt;
    if (b == 8430300) return '8.43.0';
    final major = b ~/ 1000000;
    final minor = (b % 1000000) ~/ 10000;
    final tail = b % 10000;
    final patch = tail >= 300 ? (tail - 300) ~/ 100 : tail ~/ 100;
    return '$major.$minor.$patch';
  }

  /// 渠道：空 → master
  String get appChannelName {
    final c = appChannel.trim();
    return c.isEmpty ? 'master' : c;
  }

  /// 实际用的设备型号：账号填了用账号的，否则用设备真实 `Build.MODEL`
  String get effectiveDeviceModel {
    final v = deviceModel.trim();
    return v.isEmpty ? DeviceEnv.model : v;
  }

  /// 实际用的基带版本：账号填了用账号的，否则用设备真实 `Build.getRadioVersion()`
  String get effectiveRadioVersion {
    final v = radioVersion.trim();
    return v.isEmpty ? DeviceEnv.radio : v;
  }

  /// 实际发的 `osVer`：账号填了用账号的，否则用设备真实值
  String get appOsVer {
    final v = osVer.trim();
    return v.isEmpty ? DeviceEnv.osVer : v;
  }

  /// 实际发的 `network`：账号填了用账号的，否则用当前网络类型
  String get appNetwork {
    final v = network.trim();
    return v.isEmpty ? DeviceEnv.network : v;
  }

  /// 该账号 App 端的 User-Agent（和 build / channel / deviceModel 一致）
  ///
  /// 对齐官方 9.x 格式：`BiliDroid/<ver> (email) <ver> os/android
  /// model/<Build.MODEL> mobi_app/android build/<build> channel/<ch>
  /// innerVer/<build+10> osVer/<Android RELEASE> network/<2|1|0>`
  String get appUserAgent =>
      'Mozilla/5.0 BiliDroid/$appVersion (bbcallen@gmail.com) $appVersion os/android '
      'model/$effectiveDeviceModel mobi_app/android build/$appBuildInt channel/$appChannelName '
      'innerVer/${appBuildInt + 10} osVer/$appOsVer network/$appNetwork';

  /// 该账号 App 端的 statistics 参数
  String get appStatistics =>
      '{"appId":1,"platform":3,"version":"$appVersion","abtest":""}';

  /// HD 平板渠道（android_hd 2.5.1）的 User-Agent。
  ///
  /// 实测 HD 2.5.1：没有 9.x 粉版那个「邮箱后重复版本号」段；`innerVer = build`
  /// （2051100，不 +10）；`channel/master`。
  String get hdUserAgent =>
      'Mozilla/5.0 BiliDroid/2.5.1 (bbcallen@gmail.com) os/android '
      'model/$effectiveDeviceModel mobi_app/android_hd build/2051100 channel/master '
      'innerVer/2051100 osVer/$appOsVer network/$appNetwork';

  const Account();
}

@HiveType(typeId: 9)
class LoginAccount extends Account {
  @override
  final bool isLogin = true;
  @override
  @HiveField(0)
  final DefaultCookieJar cookieJar;
  @override
  @HiveField(1)
  final String? accessKey;
  @override
  @HiveField(2)
  final String? refresh;
  @override
  @HiveField(3)
  final Set<AccountType> type;

  late String _buvid = AnonymousAccount()._buvid;
  @override
  @HiveField(4)
  String get buvid => _buvid;
  @override
  set buvid(String value) {
    if (_buvid == value) return;
    _buvid = value;
    DeviceFp.invalidate();
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
    onChange();
  }

  late String _buvidRemote = '';
  @override
  @HiveField(5)
  String get buvidRemote => _buvidRemote;
  @override
  set buvidRemote(String value) {
    if (_buvidRemote == value) return;
    _buvidRemote = value;
    DeviceFp.invalidate();
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
    onChange();
  }

  late String _deviceModel = '';
  @override
  @HiveField(6)
  String get deviceModel => _deviceModel;
  @override
  set deviceModel(String value) {
    if (_deviceModel == value) return;
    _deviceModel = value;
    DeviceFp.invalidate();
    onChange();
  }

  late String _radioVersion = '';
  @override
  @HiveField(7)
  String get radioVersion => _radioVersion;
  @override
  set radioVersion(String value) {
    if (_radioVersion == value) return;
    _radioVersion = value;
    DeviceFp.invalidate();
    onChange();
  }

  late String _fpLocal = '';
  @override
  @HiveField(8)
  String get fpLocal => _fpLocal;
  @override
  set fpLocal(String value) {
    if (_fpLocal == value) return;
    _fpLocal = value;
    onChange();
  }

  late String _appBuild = '';
  @override
  @HiveField(9)
  String get appBuild => _appBuild;
  @override
  set appBuild(String value) {
    if (_appBuild == value) return;
    _appBuild = value;
    onChange();
  }

  late String _appChannel = '';
  @override
  @HiveField(10)
  String get appChannel => _appChannel;
  @override
  set appChannel(String value) {
    if (_appChannel == value) return;
    _appChannel = value;
    onChange();
  }

  int _buvidMode = 0;
  @override
  @HiveField(11)
  int get buvidMode => _buvidMode;
  @override
  set buvidMode(int value) {
    if (_buvidMode == value) return;
    _buvidMode = value;
    onChange();
  }

  late String _osVer = '';
  @override
  @HiveField(12)
  String get osVer => _osVer;
  @override
  set osVer(String value) {
    if (_osVer == value) return;
    _osVer = value;
    onChange();
  }

  late String _network = '';
  @override
  @HiveField(13)
  String get network => _network;
  @override
  set network(String value) {
    if (_network == value) return;
    _network = value;
    onChange();
  }

  @override
  bool activated = false;

  @override
  late final int mid = int.parse(_midStr);

  @override
  late final Map<String, String> headers = {
    ...Constants.baseHeaders,
    'x-bili-mid': _midStr,
    'x-bili-aurora-eid': IdUtils.genAuroraEid(mid),
  };

  @override
  late final Map<String, String> grpcHeaders = GrpcHeaders.newHeaders(this);

  @override
  late final String csrf =
      cookieJar.domainCookies['bilibili.com']!['/']!['bili_jct']!.cookie.value;

  bool _hasDelete = false;

  @override
  Future<void> delete() {
    _hasDelete = true;
    return Future.wait([cookieJar.deleteAll(), _box.delete(_midStr)]);
  }

  @override
  Future<void>? onChange() {
    if (_hasDelete) return null;
    return _box.put(_midStr, this);
  }

  @override
  Map<String, dynamic>? toJson() => {
    'cookies': cookieJar.toJson(),
    'accessKey': accessKey,
    'refresh': refresh,
    'buvid': buvid,
    'type': type.map((i) => i.index).toList(),
    if (buvidRemote.isNotEmpty) 'buvidRemote': buvidRemote,
    if (deviceModel.isNotEmpty) 'deviceModel': deviceModel,
    if (radioVersion.isNotEmpty) 'radioVersion': radioVersion,
    if (fpLocal.isNotEmpty) 'fpLocal': fpLocal,
    if (appBuild.isNotEmpty) 'appBuild': appBuild,
    if (appChannel.isNotEmpty) 'appChannel': appChannel,
    if (buvidMode != 0) 'buvidMode': buvidMode,
    if (osVer.isNotEmpty) 'osVer': osVer,
    if (network.isNotEmpty) 'network': network,
  };

  late final String _midStr = cookieJar
      .domainCookies['bilibili.com']!['/']!['DedeUserID']!
      .cookie
      .value;

  late final Box<LoginAccount> _box = Accounts.account;

  LoginAccount(
    this.cookieJar,
    this.accessKey,
    this.refresh, [
    Set<AccountType>? type,
    String? buvid,
    String? buvidRemote,
    String? deviceModel,
    String? radioVersion,
    String? fpLocal,
    String? appBuild,
    String? appChannel,
    int? buvidMode,
    String? osVer,
    String? network,
  ]) : type = type ?? {} {
    if (buvid != null) _buvid = buvid;
    if (buvidRemote != null) _buvidRemote = buvidRemote;
    if (deviceModel != null) _deviceModel = deviceModel;
    if (radioVersion != null) _radioVersion = radioVersion;
    if (fpLocal != null) _fpLocal = fpLocal;
    if (appBuild != null) _appBuild = appBuild;
    if (appChannel != null) _appChannel = appChannel;
    if (buvidMode != null) _buvidMode = buvidMode;
    if (osVer != null) _osVer = osVer;
    if (network != null) _network = network;
    cookieJar.setBuvid3();
  }

  factory LoginAccount.fromJson(Map json) => LoginAccount(
    BiliCookieJar.fromJson(json['cookies']),
    json['accessKey'],
    json['refresh'],
    (json['type'] as Iterable?)?.map((i) => AccountType.values[i]).toSet(),
    json['buvid'],
    json['buvidRemote'] as String?,
    json['deviceModel'] as String?,
    json['radioVersion'] as String?,
    json['fpLocal'] as String?,
    json['appBuild'] as String?,
    json['appChannel'] as String?,
    (json['buvidMode'] as num?)?.toInt(),
    json['osVer'] as String?,
    json['network'] as String?,
  );

  @override
  int get hashCode => mid.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is LoginAccount && mid == other.mid);
}

class AnonymousAccount extends Account {
  @override
  final bool isLogin = false;
  @override
  final DefaultCookieJar cookieJar = DefaultCookieJar();
  @override
  final String? accessKey = null;
  @override
  final String? refresh = null;
  @override
  final Set<AccountType> type = {};
  @override
  final int mid = 0;
  @override
  final String csrf = '';
  @override
  final Map<String, String> headers = Constants.baseHeaders;

  @override
  late final Map<String, String> grpcHeaders = GrpcHeaders.newHeaders(this);

  @override
  bool activated = true;

  late String _buvid = Pref.buvid;
  @override
  String get buvid => _buvid;
  @override
  set buvid(String value) {
    if (_buvid == value) return;
    _buvid = value;
    DeviceFp.invalidate();
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
    GStorage.setting.put(SettingBoxKey.buvid, value);
  }

  @override
  String get buvidRemote => Pref.buvidRemote;
  @override
  set buvidRemote(String value) {
    if (Pref.buvidRemote == value) return;
    GStorage.setting.put(SettingBoxKey.buvidRemote, value);
    DeviceFp.invalidate();
    grpcHeaders.addAll(GrpcHeaders.newHeaders(this));
  }

  @override
  String get deviceModel => Pref.deviceModel;
  @override
  set deviceModel(String value) {
    if (Pref.deviceModel == value) return;
    GStorage.setting.put(SettingBoxKey.deviceModel, value);
    DeviceFp.invalidate();
  }

  @override
  String get radioVersion => Pref.radioVersion;
  @override
  set radioVersion(String value) {
    if (Pref.radioVersion == value) return;
    GStorage.setting.put(SettingBoxKey.radioVersion, value);
    DeviceFp.invalidate();
  }

  @override
  String get fpLocal => Pref.fpLocal;
  @override
  set fpLocal(String value) {
    if (Pref.fpLocal == value) return;
    GStorage.setting.put(SettingBoxKey.fpLocal, value);
  }

  @override
  String get appBuild => Pref.appBuild;
  @override
  set appBuild(String value) {
    if (Pref.appBuild == value) return;
    GStorage.setting.put(SettingBoxKey.appBuild, value);
  }

  @override
  String get appChannel => Pref.appChannel;
  @override
  set appChannel(String value) {
    if (Pref.appChannel == value) return;
    GStorage.setting.put(SettingBoxKey.appChannel, value);
  }

  @override
  int get buvidMode => Pref.buvidMode;
  @override
  set buvidMode(int value) {
    if (Pref.buvidMode == value) return;
    GStorage.setting.put(SettingBoxKey.buvidMode, value);
  }

  @override
  String get osVer => Pref.osVer;
  @override
  set osVer(String value) {
    if (Pref.osVer == value) return;
    GStorage.setting.put(SettingBoxKey.osVer, value);
  }

  @override
  String get network => Pref.network;
  @override
  set network(String value) {
    if (Pref.network == value) return;
    GStorage.setting.put(SettingBoxKey.network, value);
  }

  @override
  Future<void> delete() {
    grpcHeaders['x-bili-fawkes-req-bin'] = GrpcHeaders.fawkes;
    return cookieJar.deleteAll().whenComplete(_getBuvid);
  }

  static final _instance = AnonymousAccount._();

  AnonymousAccount._() {
    _getBuvid();
  }

  Future<void> _getBuvid() async {
    try {
      final res = await Request().get(
        '/x/frontend/finger/spi',
        options: Options(extra: {'account': const NoAccount()}),
      );
      final resData = res.data;
      if (resData['code'] == 0) {
        final data = resData['data'];
        final String b3 = data['b_3'];
        final String b4 = data['b_4'];
        final bnut = (DateTime.now().millisecondsSinceEpoch ~/ 1000).toString();
        (cookieJar.domainCookies['bilibili.com'] ??= {
            '/': {},
          })['/']!
          ..['buvid3'] = SerializableCookie(
            Cookie('buvid3', b3)..setBiliDomain(),
          )
          ..['b_nut'] = SerializableCookie(
            Cookie('b_nut', bnut)..setBiliDomain(),
          )
          ..['buvid4'] = SerializableCookie(
            Cookie('buvid4', b4)..setBiliDomain(),
          );
      } else {
        throw resData;
      }
    } catch (_) {
      cookieJar.setBuvid3();
    }
  }

  factory AnonymousAccount() => _instance;

  @override
  int get hashCode => cookieJar.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnonymousAccount && cookieJar == other.cookieJar);
}

extension BiliCookie on Cookie {
  void setBiliDomain([String domain = '.bilibili.com']) {
    this.domain = domain;
    httpOnly = false;
    path = '/';
  }
}

extension BiliCookieJar on DefaultCookieJar {
  Map<String, String> toJson() {
    final cookies = domainCookies['bilibili.com']?['/'] ?? const {};
    return {for (final i in cookies.values) i.cookie.name: i.cookie.value};
  }

  List<Cookie> toList() =>
      domainCookies['bilibili.com']?['/']?.entries
          .map((i) => i.value.cookie)
          .toList() ??
      [];

  void setBuvid3() {
    (domainCookies['bilibili.com'] ??= {
      '/': {},
    })['/']!['buvid3'] ??= SerializableCookie(
      Cookie('buvid3', IdUtils.genBuvid3())..setBiliDomain(),
    );
  }

  static DefaultCookieJar fromJson(Map json) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in json.entries)
              i.key: SerializableCookie(
                Cookie(i.key, i.value)..setBiliDomain(),
              ),
          },
        };

  static DefaultCookieJar fromList(List cookies) =>
      DefaultCookieJar(ignoreExpires: true)
        ..domainCookies['bilibili.com'] = {
          '/': {
            for (final i in cookies)
              i['name']!: SerializableCookie(
                Cookie(i['name']!, i['value']!)..setBiliDomain(),
              ),
          },
        };
}

final class NoAccount extends Account {
  const NoAccount();
}
