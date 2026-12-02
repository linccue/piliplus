import 'package:PiliPlus/utils/subtitle_translator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

const String _dialogTag = 'subtitle_translate_dialog';

/// 弹出带百分比的字幕翻译进度框，[SubtitleTranslateJob.cancel] 可中断
void showSubtitleTranslateDialog(SubtitleTranslateJob job) {
  SmartDialog.show(
    tag: _dialogTag,
    animationType: SmartAnimationType.centerFade_otherSlide,
    builder: (context) => SubtitleTranslateDialogView(job: job),
  );
}

void dismissSubtitleTranslateDialog() {
  SmartDialog.dismiss(tag: _dialogTag);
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
