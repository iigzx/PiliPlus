abstract final class Constants {
  static const appName = 'PiliPlus';
  static const sourceCodeUrl = 'https://github.com/bggRGjQaUbCoE/PiliPlus';

  // 27eb53fc9058f8c3  移动端 Android
  // 4409e2ce8ffd12b8  HD版
  static const String appKey = 'dfca71928277209b';
  // 59b43e04ad6965f34319062b478f83dd TV端
  static const String appSec = 'b5475a8825547a4fc26c7d518eaaa02e';
  // static const String thirdSign = '04224646d1fea004e79606d3b038c84a';
  // static const String thirdApi =
  //     'https://www.mcbbs.net/template/mcbbs/image/special_photo_bg.png';

  static const String traceId =
      '11111111111111111111111111111111:1111111111111111:0:0';
  static const String userAgent =
      'Mozilla/5.0 BiliDroid/2.0.1 (bbcallen@gmail.com) os/android model/android_hd mobi_app/android_hd build/2001100 channel/master innerVer/2001100 osVer/15 network/2';
  static const String statistics =
      '{"appId":5,"platform":3,"version":"2.0.1","abtest":""}';
  // 请求时会自动encodeComponent

  // app
  static const String userAgentApp =
      'Mozilla/5.0 BiliDroid/8.43.0 (bbcallen@gmail.com) os/android model/android mobi_app/android build/8430300 channel/master innerVer/8430300 osVer/15 network/2';

  static const String statisticsApp =
      '{"appId":1,"platform":3,"version":"8.43.0","abtest":""}';

  /// 国内 Android 主渠道（`mobi_app=android`）的 appkey / appsec。
  ///
  /// 服务端对 `x/v2/feed/index` 只按 `mobi_app` 分流、不校验签名一致性，
  /// 但签名保持与 `mobi_app` 一致可以让请求在其它 app 接口上也说得通。
  static const String appKeyAndroid = '1d8b6e7d45233436';
  static const String appSecAndroid = '560c52ccd288fed045859ed18bffd973';

  /// 国际版（`com.bilibili.app.in`，`mobi_app=android_i`）渠道身份。
  ///
  /// 3.20.4 是归档里国际版的最新可分析版本；appkey 取自 libbili 的
  /// `i1=0 / android_i` 分支（见 Bilibili-RE docs/04-原生层/03）。
  static const String appKeyIntl = 'bb3101000e232e27';
  static const String appSecIntl = '36efcfed79309338ced0380abd824ac1';
  static const String userAgentIntl =
      'Mozilla/5.0 BiliDroid/3.20.4 (bbcallen@gmail.com) os/android model/android_i mobi_app/android_i build/3200400 channel/master innerVer/3200400 osVer/15 network/2';
  static const String statisticsIntl =
      '{"appId":1,"platform":3,"version":"3.20.4","abtest":""}';

  /// HD 平板渠道（`mobi_app=android_hd`）的统计串。
  /// appkey/appsec 与 UA 复用 [appKey] / [appSec] / [userAgent]（本来就是 HD 那套）。
  static const String statisticsHd =
      '{"appId":5,"platform":3,"version":"2.5.1","abtest":""}';

  static const baseHeaders = {
    // 'referer': HttpString.baseUrl,
    'env': 'prod',
    'app-key': 'android64',
    'x-bili-aurora-zone': 'sh001',
  };

  static final urlRegex = RegExp(
    r'https?://[-A-Za-z0-9+&@#/%?=~_|!:,.;]+[-A-Za-z0-9+&@#/%=~_|]',
  );

  static const goodsUrlPrefix = "https://gaoneng.bilibili.com/tetris";

  // static const dynFeatures = 'itemOpusStyle,listOnlyfans,onlyfansQaCard';
  static const dynFeatures =
      'itemOpusStyle,listOnlyfans,opusBigCover,onlyfansVote,decorationCard,onlyfansAssetsV2,forwardListHidden,ugcDelete,onlyfansQaCard,commentsNewVersion,avatarAutoTheme,sunflowerStyle,cardsEnhance,eva3CardOpus,eva3CardVideo,eva3CardComment,eva3CardVote,eva3CardUser';

  static const dynDetailFeatures =
      'itemOpusStyle,opusBigCover,onlyfansVote,endFooterHidden,decorationCard,onlyfansAssetsV2,ugcDelete,onlyfansQaCard,editable,opusPrivateVisible,avatarAutoTheme,sunflowerStyle,cardsEnhance,eva3CardOpus,eva3CardVideo,eva3CardComment,eva3CardVote,eva3CardUser';

  static const opusDetailFeatures =
      'onlyfansVote,onlyfansAssetsV2,onlyfansOpusCard,decorationCard,htmlNewStyle,ugcDelete,editable,opusPrivateVisible,opusTribeeApprovedThread,opusTribeeRejectThread,opusTribeeFeatured,opusTribeeModifyCategory,opusTribeeRemoveThread,opusTribeeCoin,tribeeEdit,avatarAutoTheme,avatarTypeOpus,sunflowerStyle,articleEnhance,cardsEnhance,eva3CardOpus,eva3CardVideo,eva3CardComment,eva3CardVote,eva3CardUser';
}
