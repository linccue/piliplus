import 'dart:async';

import 'package:PiliPlus/utils/subtitle_translator.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// 字幕翻译进度卡片。
///
/// 以前用 SmartDialog 弹层：它会加一层全屏遮罩，关得快一点遮罩就留在屏幕上，
/// 整块视频变成灰屏（而且卡片本身也可能被盖住）。这里改成直接往 Overlay
/// 里插一张不带任何遮罩的小卡片，视频和字幕照常显示。
abstract final class SubtitleTranslateOverlay {
  static OverlayEntry? _entry;
  static Timer? _timer;
  static final ValueNotifier<int> _percent = ValueNotifier<int>(0);
  static final ValueNotifier<String?> _message = ValueNotifier<String?>(null);
  static SubtitleTranslateJob? _job;

  static OverlayState? get _overlay {
    final ctx = Get.context;
    if (ctx == null) return null;
    final ov = Overlay.maybeOf(ctx, rootOverlay: true);
    return ov ?? Overlay.maybeOf(ctx);
  }

  /// 显示「翻译中 xx%」卡片，[job] 取消时同步移除
  static void showProgress(SubtitleTranslateJob job, {String? title}) {
    _job = job;
    _message.value = title;
    _percent.value = job.percent;
    _timer?.cancel();
    job.done.removeListener(_onJobProgress);
    job.done.addListener(_onJobProgress);
    _ensureEntry();
  }

  static void _onJobProgress() {
    _percent.value = _job?.percent ?? 0;
    _entry?.markNeedsBuild();
  }

  /// 收起进度卡片
  static void hideProgress([SubtitleTranslateJob? job]) {
    if (job != null && !identical(job, _job)) return;
    _job?.done.removeListener(_onJobProgress);
    _job = null;
    _removeEntry();
  }

  /// 提示类卡片（如「已翻译 45%，缺少的部分先显示原文」），几秒后自动消失
  static void showInfo(String text, {Duration duration = const Duration(seconds: 3)}) {
    _message.value = text;
    _percent.value = -1;
    _timer?.cancel();
    _ensureEntry();
    _timer = Timer(duration, _removeEntry);
  }

  static void _ensureEntry() {
    if (_entry != null) {
      _entry!.markNeedsBuild();
      return;
    }
    final ov = _overlay;
    if (ov == null) return;
    final entry = OverlayEntry(builder: _build);
    _entry = entry;
    ov.insert(entry);
  }

  static void _removeEntry() {
    _timer?.cancel();
    _timer = null;
    final e = _entry;
    _entry = null;
    try {
      e?.remove();
    } catch (_) {}
    _job = null;
  }

  static Widget _build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 96,
      child: IgnorePointer(
        ignoring: false,
        child: Center(
          child: ValueListenableBuilder<String?>(
            valueListenable: _message,
            builder: (context, message, _) {
              return ValueListenableBuilder<int>(
                valueListenable: _percent,
                builder: (context, percent, _) {
                  final translating = percent >= 0;
                  return Material(
                    color: Colors.black.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                translating
                                    ? '翻译中 $percent%'
                                    : (message ?? ''),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              if (translating) ...[
                                const SizedBox(height: 6),
                                SizedBox(
                                  width: 150,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: LinearProgressIndicator(
                                      value: percent / 100,
                                      minHeight: 4,
                                      backgroundColor: Colors.white24,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (translating || (message?.isNotEmpty ?? false)) ...[
                            const SizedBox(width: 10),
                            if (translating)
                              TextButton(
                                onPressed: () {
                                  _job?.cancel();
                                  hideProgress(_job);
                                },
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 32),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                child: const Text(
                                  '取消翻译',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            TextButton(
                              // 只收起卡片，翻译任务继续在后台跑
                              onPressed: () => hideProgress(_job),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              child: Text(
                                translating ? '关闭' : '知道了',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 兼容旧调用名
void showSubtitleTranslateDialog(SubtitleTranslateJob job) =>
    SubtitleTranslateOverlay.showProgress(job);

void dismissSubtitleTranslateDialog([SubtitleTranslateJob? job]) =>
    SubtitleTranslateOverlay.hideProgress(job);
