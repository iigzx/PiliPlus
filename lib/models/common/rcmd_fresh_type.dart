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
///
/// 也就是说 `4` 会显著偏向短内容。上游 PiliPlus 的 Web 端把这个值写死成 4，
/// 首屏和翻页都用 4，所以「Web 端全是短视频」其实是参数造成的。
///
/// App 端（`/x/v2/feed/index`）同样接受这个参数，但响应弱得多：
/// 交替对照 118 vs 116 条样本，中位 506s vs 518s，差异在噪声范围内。
/// HD 渠道居中：240 条样本，中位 516s vs 383s，有可观测但不强烈的差异。
enum RcmdFreshType implements EnumWithLabel {
  /// 加载更多：偏短内容。上游 PiliPlus 首屏和翻页都写死用这个，
  /// 所以选它等于关掉本功能，行为与升级前完全一致
  loadMore(4, '加载更多（偏短，上游默认）'),

  /// 下拉刷新：偏长内容
  refresh(1, '下拉刷新（偏长）'),

  /// 首次进入：官方网页版首屏用这个，时长分布居中
  firstEnter(0, '首次进入（居中）'),
  ;

  /// 首屏实际发出去的值
  final int code;
  final String label;

  const RcmdFreshType(this.code, this.label);

  /// 首屏（`freshIdx == 0`）该发的值
  int get firstPageCode => code;

  /// 翻页该发的值。上游写死 4，这里保持一致，避免翻页行为被改坏
  int get nextPageCode => 4;
}
