import 'dart:io';

import 'package:PiliPlus/utils/path_utils.dart';
import 'package:path/path.dart' as p;

/// 签到专用日志。
///
/// 与 App 自带的 `.pili_logs.json` 分开：那个只在「设置 → 日志」开启后才写入，
/// 且 release 构建的 logger 级别是 warning，签到的正常流程不会留下痕迹。
/// 这里始终写盘，方便出问题时直接看请求/响应，不需要重跑。
///
/// 位置：`<appSupportDir>/logs/checkin.log`（Windows 上是
/// `%APPDATA%\com.example\piliplus\logs\checkin.log`）。
///
/// 写入用单条 Future 链串起来：多个任务并发写同一个 append 句柄时，
/// 各自 open/write/close 会互相截断，日志里出现过半行乱码，必须串行化。
abstract final class CheckinLog {
  /// 单文件上限，超过就轮转成 `.1`，最多保留两份。
  static const int _maxBytes = 512 * 1024;

  static File? _file;
  static String? _path;

  /// 串行写队列。任何一次写失败都不能断链。
  static Future<void> _chain = Future<void>.value();

  static Future<String> get path async {
    if (_path != null) return _path!;
    final dir = Directory(p.join(appSupportDirPath, 'logs'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    _path = p.join(dir.path, 'checkin.log');
    return _path!;
  }

  static Future<File> _resolve() async {
    if (_file != null) return _file!;
    final f = File(await path);
    if (!f.existsSync()) {
      await f.create(recursive: true);
    }
    return _file = f;
  }

  static void _rotateIfNeeded(File f) {
    try {
      if (f.existsSync() && f.lengthSync() > _maxBytes) {
        final bak = File('${f.path}.1');
        if (bak.existsSync()) bak.deleteSync();
        f.renameSync(bak.path);
        f.createSync(recursive: true);
      }
    } catch (_) {
      // 轮转失败不能影响签到本身
    }
  }

  static Future<void> _writeLine(
    String level,
    String tag,
    String message,
  ) async {
    final f = await _resolve();
    _rotateIfNeeded(f);
    final ts = DateTime.now().toIso8601String().substring(11, 23);
    // 一次 write 落一整行，避免被并发写截成半行。
    await f.writeAsString(
      '$ts [$level] $tag $message\n',
      mode: FileMode.append,
      flush: true,
    );
  }

  static void _emit(String level, String tag, String message) {
    _chain = _chain
        .then((_) => _writeLine(level, tag, message))
        .catchError((Object _) {});
  }

  static void i(String tag, String message) => _emit('I', tag, message);

  static void w(String tag, String message) => _emit('W', tag, message);

  static void e(String tag, String message) => _emit('E', tag, message);

  /// 读最近 [maxLines] 行，供页面里直接展示。
  static Future<String> tail({int maxLines = 200}) async {
    try {
      await _chain; // 先把队列里还没落盘的写完
      final f = await _resolve();
      if (!f.existsSync()) return '（暂无日志）';
      final lines = await f.readAsLines();
      if (lines.isEmpty) return '（暂无日志）';
      final from = lines.length > maxLines ? lines.length - maxLines : 0;
      return lines.sublist(from).join('\n');
    } catch (e) {
      return '（读取日志失败：$e）';
    }
  }

  static Future<void> clear() async {
    try {
      await _chain;
      final f = await _resolve();
      await f.writeAsString('', flush: true);
    } catch (_) {
      // 同上，忽略
    }
  }
}
