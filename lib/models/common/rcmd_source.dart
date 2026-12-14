import 'package:PiliPlus/models/common/enum_with_label.dart';

/// 首页推荐来源
///
/// - [app]：官方 App 端推荐接口（`/x/v2/feed/index`），国内主渠道
///   （`mobi_app=android`），服务端会下发信息流广告与兴趣选择卡
/// - [intl]：同一个 App 接口，改用国际版渠道（`mobi_app=android_i`）。
///   实测该渠道不下发信息流广告、不下发兴趣选择卡，卡片固定为
///   `small_cover_v2`，部分条目带 `translated_status`
/// - [web]：主页 Web 端推荐接口（`/x/web-interface/wbi/index/top/feed/rcmd`）
/// - [desktop]：与 Web 端同一个公开网页接口，改用哔哩哔哩官方 Windows
///   客户端首页实际发送的参数组合（`plat=1`、`feed_version=V1`、
///   `fresh_type` 操作类型、`x_num`/`y_num` 网格尺寸、`ps=30`），
///   不涉及私有接口或设备指纹。
/// - [hd]：HD 平板渠道（`mobi_app=android_hd`）。实测与国内渠道的差异：
///   单页固定 20 条（`ps` 改不动）、几乎无广告、`config.column=1` 要求单列、
///   封面比例 16:9（国内是 4:3）。**内容时长与国内渠道无稳定差异**
///   （配对检验 p=0.20，早期「HD 最短」的结论是采样方法导致的假阳性）。
///
/// 渠道路由完全由 `mobi_app` 决定：把它换成国际版值但沿用国内 appkey 签名，
/// 返回的仍是国际版内容（服务端在校验签名之前就按渠道切了配置）。
/// enum 顺序即持久化下标，新值只能往后加。
enum RcmdSource implements EnumWithLabel {
  app('App 端'),
  web('Web 端'),
  desktop('桌面端 / PC'),
  intl('国际版'),
  hd('HD 平板'),
  ;

  @override
  final String label;

  const RcmdSource(this.label);
}
