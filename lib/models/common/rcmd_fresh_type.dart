import 'package:PiliPlus/models/common/enum_with_label.dart';

/// 首页推荐流的刷新语义（`fresh_type` 参数）
///
/// 这个参数告诉服务端「这次请求是哪种操作」，不同值会拿到明显不同时长
/// 分布的推荐。实测（Web 端，同一账号，各 269 条样本，背靠背交替采样）：
///
/// | 值 | 含义 | 时长中位 | <3 分钟占比 | >20 分钟占比 |
/// |---|---|---|---|---|
/// | 1 | 下拉刷新 | 395s | 25.7% | 16.4% |
/// | 4 | 加载更多 | 130s | 57.2% | 8.9% |
/// | 0 | 首次进入 | 270s | 36.1% | 17.2% |
///
/// 也就是说 `4` 会显著偏向短内容。上游 PiliPlus 的 Web 端把这个值写死成 4
/// （首屏和翻页都是 4），所以「Web 端全是短视频」其实是参数造成的。
///
/// App 端（`/x/v2/feed/index`）同样接受这个参数，但响应弱得多：
/// 交替对照 118 vs 116 条样本，中位 506s vs 518s，差异在噪声范围内。
/// HD 渠道居中：240 条样本，中位 516s vs 383s，有可观测但不强烈的差异。
///
/// enum 顺序即持久化下标（`SettingBoxKey.rcmdFreshType`），新值只能往后加。
enum RcmdFreshType implements EnumWithLabel {
  /// 完全复刻上游行为，不做任何干预：
  /// - Web 端：首屏和翻页都是 4
  /// - 桌面端：首屏 0、翻页 4
  /// - App 端：不带该参数（上游本来就不发）
  ///
  /// 选它等于关掉本功能，老用户升级后行为与升级前逐字节一致。
  upstream(-1, '跟随上游（默认）'),

  /// 加载更多：偏短内容。上游 Web 端首屏和翻页都写死用这个
  loadMore(4, '加载更多（偏短）'),

  /// 下拉刷新：偏长内容
  refresh(1, '下拉刷新（偏长）'),

  /// 首次进入：官方网页版首屏用这个，时长分布居中
  firstEnter(0, '首次进入（居中）'),
  ;

  /// 要发出去的值；`-1` 是哨兵，表示「按上游分支决定」
  final int code;
  final String label;

  const RcmdFreshType(this.code, this.label);

  /// 是否为「跟随上游」哨兵
  bool get isUpstream => this == RcmdFreshType.upstream;

  /// Web / 桌面端首屏该发的值。
  ///
  /// 上游这两个分支的默认值不同（Web 恒 4、桌面端首屏 0），
  /// 所以 `upstream` 必须按 [desktop] 分别还原，不能用同一个常量。
  int firstPageCode({required bool desktop}) {
    if (isUpstream) return desktop ? 0 : 4;
    return code;
  }

  /// 翻页该发的值。上游写死 4，这里保持一致，避免翻页行为被改坏
  int get nextPageCode => 4;

  /// App 端是否要带该参数。上游 App 分支不发 `fresh_type`，
  /// 所以 `upstream` 时不带（返回 null），其余情况发确定值。
  int? appCode({required bool firstPage}) {
    if (isUpstream) return null;
    return firstPage ? code : nextPageCode;
  }
}
