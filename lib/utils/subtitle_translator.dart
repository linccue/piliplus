import 'dart:convert';
import 'dart:math' as math;

import 'package:PiliPlus/utils/storage.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

/// 一次字幕翻译任务：负责进度上报与取消。
///
/// 界面通过监听 [done] 绘制进度条，[cancel] 会中断在途请求并让
/// [SubtitleTranslator.translate] 尽快返回（已译好的句子仍然留在逐句缓存里）。
class SubtitleTranslateJob {
  SubtitleTranslateJob(this.totalLines);

  /// 字幕总句数（用于算百分比）
  final int totalLines;

  /// 已处理句数
  final ValueNotifier<int> done = ValueNotifier<int>(0);

  /// 翻译进度弹层的状态（防止 show/dismiss 抢跑留下遮罩）
  bool dialogPending = false;
  bool dialogShown = false;

  final CancelToken cancelToken = CancelToken();

  bool _cancelled = false;

  bool get cancelled => _cancelled;

  /// 0.0 ~ 1.0
  double get progress {
    if (totalLines <= 0) return 0;
    final v = done.value / totalLines;
    return v.isNaN ? 0 : v.clamp(0, 1).toDouble();
  }

  int get percent => (progress * 100).floor();

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    if (!cancelToken.isCancelled) {
      cancelToken.cancel('subtitle translate cancelled');
    }
  }

  void dispose() {
    done.dispose();
  }
}

/// 字幕翻译
///
/// 默认走腾讯混元翻译专用模型（OpenAI 兼容接口，国内直连）。
/// 只翻译文本，`from`/`to` 时间轴原样保留，因此不会出现时间错位。
abstract final class SubtitleTranslator {
  /// 单次请求携带的字幕条数，太长容易碰到模型输入上限或触发限流
  static const int _batchSize = 20;
  static const int _maxRetry = 2;

  /// 同时在跑的批次数。串行太慢，长视频要几十分钟；3 路基本能跑满小模型的额度。
  static const int _parallelism = 3;

  /// 单次请求最长等待，超时即当作失败交给降级逻辑，避免整段卡死
  static const Duration _requestTimeout = Duration(seconds: 45);

  /// 分隔符模式使用的分隔标记
  static const String _split = '<<<SPLIT>>>';

  static const String _promptJson = '''
你是专业的影视字幕译者。输入是一个 JSON 字符串数组，每项是一句字幕。
请逐条翻译成简体中文：保持口语化、简洁自然，不要合并或拆分句子，不要补充解释，保留原有语气。
只输出一个与输入等长的 JSON 字符串数组（纯 JSON，不要 markdown 代码块，不要任何说明文字），元素顺序与输入完全一致。''';

  static const String _promptSplit = '''
你是专业的影视字幕译者。输入是用 $_split 分隔的多句字幕。
请逐句翻译成简体中文：保持口语化、简洁自然，不要合并或拆分句子，不要补充解释，保留原有语气。
输出时用同样的 $_split 分隔每一句译文，句数必须与输入完全一致，不要输出任何多余内容。''';

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 60),
      headers: const {'Content-Type': 'application/json'},
    ),
  );

  /// 主通道是否已被判定为不可用（额度用尽/密钥失效），本次进程内不再重试
  static bool _primaryBlocked = false;

  /// 主通道本次是否因额度/鉴权问题被跳过（供界面提示一次）
  static bool get primaryBlocked => _primaryBlocked;

  static void clearPrimaryBlocked() => _primaryBlocked = false;

  /// 是否配好了可用通道（有密钥），不代表该不该翻——开关按视频记
  static bool get configured =>
      Pref.subtitleTranslateApiKey.isNotEmpty || _fallbackProvider != null;

  /// 粗略判断内容是否需要翻译：带假名的必译，拉丁字母多于汉字就译，
  /// 纯中文（含少量英文）不译。本地字幕文件没有 lan 字段，靠这个判断。
  static bool needTranslate(List<String> lines) {
    var han = 0;
    var kana = 0;
    var latin = 0;
    for (final line in lines) {
      for (final rune in line.runes) {
        if (rune >= 0x3040 && rune <= 0x30ff) {
          kana++;
        } else if ((rune >= 0x4e00 && rune <= 0x9fff) ||
            (rune >= 0x3400 && rune <= 0x4dbf)) {
          han++;
        } else if ((rune >= 0x41 && rune <= 0x5a) ||
            (rune >= 0x61 && rune <= 0x7a)) {
          latin++;
        }
      }
    }
    if (kana > 0) return true;
    if (han == 0 && latin == 0) return true;
    return latin > han;
  }

  /// 翻译 B 站字幕 body（`[{from,to,content}]`），返回同样结构的列表。
  ///
  /// 逐条缓存、逐条降级：已经译过的句子直接复用（同一句话在任何视频里都通用），
  /// 个别句子翻不出来时保留原文并计入 `missing`，不会让整段翻译失败。
  /// 传了 [job] 时可以中途取消，返回的 `cancelled` 为 true。
  static Future<
    ({
      List<Map<String, dynamic>> items,
      int missing,
      bool cancelled,
      Map<String, String> resolved,
      int boundary,
    })?
  >
  translate(List body, {SubtitleTranslateJob? job, void Function(List<Map<String, dynamic>> partial)? onPartial}) async {
    final sources = <String>[];
    for (final item in body) {
      sources.add(item is Map ? '${item['content'] ?? ''}'.trim() : '');
    }
    if (sources.isEmpty) return null;

    final keepOriginal = Pref.subtitleTranslateMode == 0;
    List<Map<String, dynamic>> composePartial(
      Map<String, String> resolved,
      int boundary,
    ) {
      final done = job?.done.value ?? 0;
      final totalLines = job?.totalLines ?? 0;
      final pct = totalLines <= 0 ? 0 : (done * 100 / totalLines).floor();
      return buildItems(
        body,
        resolved,
        boundary,
        keepOriginal: keepOriginal,
        loadingHint: pct <= 0 ? '中文字幕加载中…' : '中文字幕加载中… $pct%',
      );
    }

    final res = await _translateLines(
      sources,
      job,
      onBatchResolved: onPartial == null
          ? null
          : (resolved, boundary) =>
                onPartial(composePartial(resolved, boundary)),
    );
    final results = res.out;
    if (job?.cancelled ?? false) {
      return (
        items: <Map<String, dynamic>>[],
        missing: -1,
        cancelled: true,
        resolved: res.resolved,
        boundary: res.boundary,
      );
    }
    final out = <Map<String, dynamic>>[];
    var missing = 0;
    for (var i = 0; i < body.length; i++) {
      final item = body[i];
      if (item is! Map) return null;
      final src = sources[i];
      final dst = results[i]?.trim();
      if (dst == null) {
        missing++;
        // 没译出来的句子在字幕位置直接标出来，避免用户以为翻译卡住了
        out.add({
          'from': item['from'],
          'to': item['to'],
          'content': src.isEmpty
              ? '中文字幕翻译失败，可在字幕设置里重试'
              : '$src\n中文字幕翻译失败，可在字幕设置里重试',
        });
        continue;
      }
      out.add({
        'from': item['from'],
        'to': item['to'],
        'content': dst.isEmpty ? src : (keepOriginal ? '$src\n$dst' : dst),
      });
    }
    // 真正翻出来的句子数 = 总数 - 缺句；缺句时不能报 100%
    if (job != null) {
      job.done.value = job.totalLines - missing;
    }
    return (
      items: out,
      missing: missing,
      cancelled: false,
      resolved: res.resolved,
      boundary: res.boundary,
    );
  }

  /// 按「开头到 [boundary]」的已译范围组装字幕条目。
  /// [loadingHint] 不为空时，未译句子在原文下面附一行该提示（译到后自动消失）。
  static List<Map<String, dynamic>> buildItems(
    List body,
    Map<String, String> resolved,
    int boundary, {
    bool keepOriginal = false,
    String? loadingHint,
  }) {
    final items = <Map<String, dynamic>>[];
    for (var i = 0; i < body.length; i++) {
      final item = body[i];
      if (item is! Map) continue;
      final src = '${item['content'] ?? ''}'.trim();
      final dst = i < boundary ? resolved[src]?.trim() : null;
      final ready = dst != null && dst.isNotEmpty;
      items.add({
        'from': item['from'],
        'to': item['to'],
        'content': ready
            ? (keepOriginal ? '$src\n$dst' : dst)
            : (loadingHint == null
                ? src
                : (src.isEmpty ? loadingHint : '$src\n$loadingHint')),
      });
    }
    return items;
  }

  /// 测试接口：先试主通道，失败再试备用通道
  static Future<({bool ok, String text, bool viaFallback})> test() async {
    const lines = ['Hello, world.'];
    final primaryApiKey = Pref.subtitleTranslateApiKey.trim();
    if (primaryApiKey.isNotEmpty && !_primaryBlocked) {
      final res = await _requestProvider(
        (
          baseUrl: Pref.subtitleTranslateBaseUrl,
          model: Pref.subtitleTranslateModel,
          apiKey: primaryApiKey,
          primary: true,
        ),
        lines,
        null,
      );
      if (res != null && res.isNotEmpty) {
        return (ok: true, text: res.first, viaFallback: false);
      }
    }

    final fallback = _fallbackProvider;
    if (fallback == null) {
      return (ok: false, text: '', viaFallback: false);
    }
    final res = await _requestProvider(fallback, lines, null);
    if (res != null && res.isNotEmpty) {
      return (ok: true, text: res.first, viaFallback: true);
    }
    return (ok: false, text: '', viaFallback: true);
  }

  /// 部分上屏的范围：从开头到最后一个已译句子（中间允许跳过最多一批没译出来的句子）
  static int _partialBoundary(List<String> lines, Map<String, String> resolved) {
    var boundary = 0;
    var missRun = 0;
    for (var i = 0; i < lines.length; i++) {
      final s = lines[i];
      if (s.isEmpty || resolved.containsKey(s)) {
        boundary = i + 1;
        missRun = 0;
      } else {
        missRun++;
        if (missRun > _batchSize) break;
      }
    }
    return boundary;
  }

  static int _doneWithin(
    List<String> lines,
    Map<String, String> resolved,
    int boundary,
  ) {
    var n = 0;
    final end = math.min(boundary, lines.length);
    for (var i = 0; i < end; i++) {
      final s = lines[i];
      if (s.isEmpty || resolved.containsKey(s)) n++;
    }
    return n;
  }

  /// 逐条翻译：先查本地逐句缓存，只把没译过的送去接口。
  /// `out` 与 [lines] 等长，`null` 表示这句这次没翻出来。
  static Future<
    ({
      List<String?> out,
      Map<String, String> resolved,
      int boundary,
    })
  >
  _translateLines(
    List<String> lines,
    SubtitleTranslateJob? job, {
    void Function(Map<String, String> resolved, int boundary)? onBatchResolved,
  }) async {
    final out = List<String?>.filled(lines.length, null);
    final pendingTexts = <String>[];
    final counts = <String, int>{};
    final seen = <String>{};
    final resolved = <String, String>{};
    for (var i = 0; i < lines.length; i++) {
      final src = lines[i];
      if (src.isEmpty) {
        out[i] = '';
        continue;
      }
      final cached = _readLineCache(src);
      if (cached != null) {
        out[i] = cached;
        // 已缓存的句子也算进 partial 快照，否则增量应用时会退回原文
        resolved[src] = cached;
        continue;
      }
      counts[src] = (counts[src] ?? 0) + 1;
      // 同一段字幕里重复出现的句子只请求一次
      if (seen.add(src)) pendingTexts.add(src);
    }
    // 进度一律按「从头开始的连续已译范围」记，跟画面里看到的译文完全对应
    void report() {
      final boundary = _partialBoundary(lines, resolved);
      if (job != null) job.done.value = _doneWithin(lines, resolved, boundary);
      onBatchResolved?.call(resolved, boundary);
    }

    report();

    if (pendingTexts.isNotEmpty && !(job?.cancelled ?? false)) {
      var next = 0;
      Future<void> worker() async {
        while (true) {
          if (job?.cancelled ?? false) return;
          final start = next;
          if (start >= pendingTexts.length) return;
          next = start + _batchSize;
          final end = math.min(start + _batchSize, pendingTexts.length);
          await _translateRange(
            pendingTexts.sublist(start, end),
            resolved,
            counts,
            job,
            onBatchResolved: (_, __) => report(),
          );
        }
      }

      await Future.wait([for (var i = 0; i < _parallelism; i++) worker()]);
    }
    for (var i = 0; i < lines.length; i++) {
      out[i] ??= resolved[lines[i]];
    }
    return (
      out: out,
      resolved: resolved,
      boundary: _partialBoundary(lines, resolved),
    );
  }

  /// 翻译一批文本：整批失败就二分重试，仍失败的句子留空（下次只补这些）
  static Future<void> _translateRange(
    List<String> batch,
    Map<String, String> resolved,
    Map<String, int> counts,
    SubtitleTranslateJob? job, {
    void Function(Map<String, String> resolved, int boundary)? onBatchResolved,
  }) async {
    if (job?.cancelled ?? false) return;
    final res = await _request(batch, job);
    if ((job?.cancelled ?? false)) return;
    if (res != null && res.length == batch.length) {
      for (var i = 0; i < batch.length; i++) {
        final dst = res[i].trim();
        resolved[batch[i]] = dst;
        await _writeLineCache(batch[i], dst);
      }
      onBatchResolved?.call(resolved, 0);
      return;
    }
    if (batch.length == 1) return;
    final mid = batch.length ~/ 2;
    await _translateRange(
      batch.sublist(0, mid),
      resolved,
      counts,
      job,
      onBatchResolved: onBatchResolved,
    );
    await _translateRange(
      batch.sublist(mid),
      resolved,
      counts,
      job,
      onBatchResolved: onBatchResolved,
    );
  }

  static Future<List<String>?> _request(
    List<String> batch,
    SubtitleTranslateJob? job,
  ) async {
    // 主通道：腾讯混元；额度用尽/密钥失效后本次进程内直接跳过
    final primaryApiKey = Pref.subtitleTranslateApiKey.trim();
    if (primaryApiKey.isNotEmpty && !_primaryBlocked) {
      final res = await _requestProvider(
        (
          baseUrl: Pref.subtitleTranslateBaseUrl,
          model: Pref.subtitleTranslateModel,
          apiKey: primaryApiKey,
          primary: true,
        ),
        batch,
        job,
      );
      if (res != null) return res;
    }

    // 备用通道：智谱 GLM-4.7-Flash
    final fallback = _fallbackProvider;
    if (fallback == null) return null;
    return _requestProvider(fallback, batch, job);
  }

  /// 备用通道配置，未启用或没填密钥时不参与
  static ({String baseUrl, String model, String apiKey, bool primary})?
  get _fallbackProvider {
    final apiKey = Pref.subtitleTranslateFallbackApiKey.trim();
    if (!Pref.subtitleTranslateFallbackEnabled || apiKey.isEmpty) return null;
    return (
      baseUrl: Pref.subtitleTranslateFallbackBaseUrl,
      model: Pref.subtitleTranslateFallbackModel,
      apiKey: apiKey,
      primary: false,
    );
  }

  static Future<List<String>?> _requestProvider(
    ({String baseUrl, String model, String apiKey, bool primary}) provider,
    List<String> batch,
    SubtitleTranslateJob? job,
  ) async {
    if (job?.cancelled ?? false) return null;
    // 优先让模型返回 JSON 数组，按行数对齐最稳
    final res = await _requestWith(
      provider: provider,
      prompt: _promptJson,
      content: jsonEncode(batch),
      expect: batch.length,
      parse: _parseArray,
      job: job,
    );
    if (res != null) return res;
    if (job?.cancelled ?? false) return null;

    // 有些翻译专用模型不按 JSON 输出，退回分隔符格式再试一次
    return _requestWith(
      provider: provider,
      prompt: _promptSplit,
      content: batch.join('\n$_split\n'),
      expect: batch.length,
      parse: _parseSplit,
      job: job,
    );
  }

  static Future<List<String>?> _requestWith({
    required ({String baseUrl, String model, String apiKey, bool primary}) provider,
    required String prompt,
    required String content,
    required int expect,
    required List<String>? Function(String) parse,
    SubtitleTranslateJob? job,
  }) async {
    final base = provider.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final data = {
      'model': provider.model.trim(),
      'temperature': 0,
      'stream': false,
      'messages': [
        {'role': 'system', 'content': prompt},
        {'role': 'user', 'content': content},
      ],
    };

    for (var attempt = 0; attempt <= _maxRetry; attempt++) {
      if (job?.cancelled ?? false) return null;
      try {
        final res = await _dio
            .post(
              '$base/chat/completions',
              data: data,
              cancelToken: job?.cancelToken,
              options: Options(
                headers: {
                  'Authorization': 'Bearer ${provider.apiKey.trim()}',
                },
              ),
            )
            .timeout(_requestTimeout);
        final text = _contentOf(res.data);
        if (text != null) {
          final list = parse(text);
          if (list != null && list.length == expect) {
            return list.map((e) => e.trim()).toList();
          }
        }
      } on DioException catch (e) {
        if (provider.primary && _isQuotaError(e)) {
          _primaryBlocked = true;
          return null;
        }
        if (CancelToken.isCancel(e)) return null;
      } catch (_) {}
      if (attempt < _maxRetry) {
        await Future.delayed(Duration(milliseconds: 500 * (attempt + 1)));
      }
    }
    return null;
  }

  /// 额度用尽 / 密钥失效这类“再试也没用”的错误
  static bool _isQuotaError(DioException e) {
    final code = e.response?.statusCode;
    if (code == 401 || code == 402 || code == 403) return true;
    final body = '${e.response?.data ?? e.message ?? ''}'.toLowerCase();
    if (body.isEmpty) return false;
    const hints = [
      'quota',
      'insufficient',
      'balance',
      'arrears',
      '额度',
      '余额',
      '欠费',
      '余额不足',
      '配额',
      'overdue',
      'not enough',
    ];
    return hints.any(body.contains);
  }

  static String? _contentOf(dynamic data) {
    if (data is! Map) return null;
    final choices = data['choices'];
    if (choices is! List || choices.isEmpty) return null;
    final choice = choices.first;
    if (choice is! Map) return null;
    final message = choice['message'];
    if (message is! Map) return null;
    final content = message['content'];
    return content is String ? content : null;
  }

  static List<String>? _parseArray(String text) {
    var s = _stripFence(text);
    final start = s.indexOf('[');
    final end = s.lastIndexOf(']');
    if (start == -1 || end <= start) return null;
    try {
      final list = jsonDecode(s.substring(start, end + 1));
      if (list is! List) return null;
      return list.map((e) => e is String ? e : '$e').toList();
    } catch (_) {
      return null;
    }
  }

  static List<String>? _parseSplit(String text) {
    final s = _stripFence(text).trim();
    if (s.isEmpty) return null;
    final parts = s.split(RegExp(r'\s*' + _split + r'\s*'));
    if (parts.length < 2) return null;
    return parts;
  }

  static String _stripFence(String text) {
    var s = text.trim();
    if (s.startsWith('```')) {
      final first = s.indexOf('\n');
      if (first != -1) s = s.substring(first + 1);
      if (s.endsWith('```')) s = s.substring(0, s.length - 3);
    }
    return s;
  }

  // ===== 逐句译文缓存 =====
  // 键只跟「原文 + 缓存版本」有关，不绑字幕地址、不绑批次划分、不绑通道：
  // 同一句话在任何视频、任何字幕文件里译过一次就直接复用，重进视频不会重译。
  static const String _lineCacheVersion = 'v1';

  static String _lineKey(String src) =>
      'sub_line_${sha1.convert(utf8.encode('$_lineCacheVersion\u0001$src'))}';

  static String? _readLineCache(String src) {
    if (src.isEmpty) return '';
    try {
      final value = GStorage.localCache.get(_lineKey(src));
      return value is String ? value : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _writeLineCache(String src, String dst) async {
    if (src.isEmpty) return;
    try {
      await GStorage.localCache.put(_lineKey(src), dst);
    } catch (_) {}
  }

  // ===== 整段字幕缓存 =====
  // 同一字幕地址（同一视频同一语言）译一次就落盘，重进视频/重开 App 直接复用，
  // 不再逐批重译。键里带通道配置与显示模式，换模型或切换「双语/仅译文」会自动失效。
  static const String _vttIndexKey = 'sub_vtt_index';
  static const int _vttCacheLimit = 60;

  /// 字幕地址归一化。
  ///
  /// B 站的 AI 字幕地址带签名，形如
  /// `https://aisubtitle.hdslb.com/bfs/subtitle/<hash>.json?auth_key=<ts>-<sig>-0-<sig>`，
  /// 每拉一次播放信息 `auth_key` 都不一样。直接拿整条地址当缓存键，重进视频
  /// 必然被当成新字幕再翻一遍。这里只保留 host + path（auth_key 不影响内容）。
  static String normalizeUrl(String url) {
    var u = url.trim();
    if (u.isEmpty) return u;
    // local:// 之类的是本地自建键（路径 + 大小 + 修改时间），原样保留
    if (!u.startsWith('http') && !u.startsWith('//')) return u;
    final q = u.indexOf('?');
    if (q != -1) u = u.substring(0, q);
    final h = u.indexOf('#');
    if (h != -1) u = u.substring(0, h);
    if (u.startsWith('//')) u = 'https:$u';
    if (u.startsWith('http://')) u = 'https://${u.substring(7)}';
    return u.toLowerCase();
  }

  static String _vttKey(String url) {
    final raw =
        '${Pref.subtitleTranslateBaseUrl.trim()}'
        '|${Pref.subtitleTranslateModel.trim()}'
        '|${Pref.subtitleTranslateMode}'
        '|${normalizeUrl(url)}';
    return 'sub_vtt_${sha1.convert(utf8.encode(raw))}';
  }

  /// 该字幕的每一句是否都已经有译文（用于重载时不再弹「正在翻译字幕」）
  static bool isFullyCached(List body) {
    var any = false;
    for (final item in body) {
      final src = item is Map ? '${item['content'] ?? ''}'.trim() : '';
      if (src.isEmpty) continue;
      any = true;
      if (_readLineCache(src) == null) return false;
    }
    return any;
  }

  /// 该字幕里已经译好的句数与总句数（只看逐句缓存，不发请求）
  static ({int done, int total}) cachedLineStats(List body) {
    var total = 0;
    var done = 0;
    for (final item in body) {
      final src = item is Map ? '${item['content'] ?? ''}'.trim() : '';
      if (src.isEmpty) continue;
      total++;
      if (_readLineCache(src) != null) done++;
    }
    return (done: done, total: total);
  }

  /// 记下某条字幕上次的翻译比例，菜单不用拉字幕也能知道翻过没有
  static Future<void> saveRatio(String url, int done, int total) async {
    try {
      await GStorage.localCache.put(
        _ratioKey(url),
        '$done,$total',
      );
    } catch (_) {}
  }

  /// 读取上次记下的翻译比例；没有记录返回 null
  static ({int done, int total})? readRatio(String url) {
    try {
      final v = GStorage.localCache.get(_ratioKey(url));
      if (v is! String) return null;
      final p = v.split(',');
      if (p.length != 2) return null;
      final done = int.tryParse(p[0]) ?? 0;
      final total = int.tryParse(p[1]) ?? 0;
      if (total <= 0) return null;
      return (done: done, total: total);
    } catch (_) {
      return null;
    }
  }

  static String _ratioKey(String url) =>
      'sub_ratio_${sha1.convert(utf8.encode(normalizeUrl(url)))}';

  /// 读取已缓存的翻译后 vtt；没有命中返回 null
  static String? readVttCache(String url) {
    try {
      final cached = GStorage.localCache.get(_vttKey(url));
      return cached is String && cached.isNotEmpty ? cached : null;
    } catch (_) {
      return null;
    }
  }

  /// 保存翻译后 vtt，并按 LRU 限制缓存条数
  static Future<void> writeVttCache(String url, String vtt) async {
    if (vtt.isEmpty) return;
    final key = _vttKey(url);
    try {
      await GStorage.localCache.put(key, vtt);
      final index =
          (GStorage.localCache.get(_vttIndexKey) as List?)
              ?.map((e) => '$e')
              .toList() ??
          <String>[];
      index.remove(key);
      index.add(key);
      while (index.length > _vttCacheLimit) {
        await GStorage.localCache.delete(index.removeAt(0));
      }
      await GStorage.localCache.put(_vttIndexKey, index);
    } catch (_) {}
  }

  /// 清掉某个字幕地址的缓存（用户手动要求重新翻译时用）
  static Future<void> clearVttCache(String url) async {
    final key = _vttKey(url);
    try {
      await GStorage.localCache.delete(key);
      final index =
          (GStorage.localCache.get(_vttIndexKey) as List?)
              ?.map((e) => '$e')
              .toList();
      if (index != null && index.remove(key)) {
        await GStorage.localCache.put(_vttIndexKey, index);
      }
    } catch (_) {}
  }

  /// 清空全部字幕翻译缓存（逐句译文、整段 vtt 与旧的分批文本）
  static Future<void> clearAllVttCache() async {
    try {
      final keys = GStorage.localCache.keys
          .where((k) {
            final s = '$k';
            return s.startsWith('sub_vtt_') ||
                s.startsWith('sub_trans_') ||
                s.startsWith('sub_line_');
          })
          .toList();
      for (final k in keys) {
        await GStorage.localCache.delete(k);
      }
    } catch (_) {}
  }
}
