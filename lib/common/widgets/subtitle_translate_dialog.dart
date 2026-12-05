import 'package:PiliPlus/utils/subtitle_translator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

const String _dialogTag = 'subtitle_translate_dialog';

/// 弹出带百分比的字幕翻译进度框，[SubtitleTranslateJob.cancel] 可中断
void showSubtitleTranslateDialog(SubtitleTranslateJob job) {
  job.dialogPending = true;
  // 稍等再弹：自动翻译时若整段瞬间结束（全部失败/全部缓存），
  // show 后立刻 dismiss 会把 SmartDialog 的遮罩留在屏幕上。
  Future<void>.delayed(const Duration(milliseconds: 350), () {
    if (!job.dialogPending) return;
    job.dialogShown = true;
    SmartDialog.show(
      tag: _dialogTag,
      animationType: SmartAnimationType.centerFade_otherSlide,
      // 不画遮罩：字幕翻译进度只是小卡片，遮住视频会变成一层灰屏
      maskColor: Colors.transparent,
      keepSingle: true,
      builder: (context) => SubtitleTranslateDialogView(job: job),
    );
  });
}

void dismissSubtitleTranslateDialog([SubtitleTranslateJob? job]) {
  job?.dialogPending = false;
  if (job == null || job.dialogShown) {
    SmartDialog.dismiss(tag: _dialogTag);
  }
  job?.dialogShown = false;
}

class SubtitleTranslateDialogView extends StatelessWidget {
  const SubtitleTranslateDialogView({super.key, required this.job});

  final SubtitleTranslateJob job;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return AlertDialog(
      title: const Text('正在翻译字幕'),
      content: ValueListenableBuilder<int>(
        valueListenable: job.done,
        builder: (context, done, _) {
          final total = job.totalLines <= 0 ? 1 : job.totalLines;
          final processed = done.clamp(0, total);
          final value = (processed / total).clamp(0.0, 1.0).toDouble();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '${(value * 100).floor()}%',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.primary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$processed/$total 句',
                    style: TextStyle(fontSize: 12, color: colorScheme.outline),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: value, minHeight: 6),
              ),
              const SizedBox(height: 12),
              Text(
                '长视频需要几十次请求，可随时取消，已翻好的句子下次直接用。',
                style: TextStyle(fontSize: 12, color: colorScheme.outline),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () {
            job.cancel();
            dismissSubtitleTranslateDialog();
          },
          child: Text(
            '取消翻译',
            style: TextStyle(color: colorScheme.outline),
          ),
        ),
      ],
    );
  }
}
