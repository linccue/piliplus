import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

// 全局缓存，防止列表滑动时重复请求
final Map<String, String?> _sponsorCache = {};

// 空降助手分类 -> 封面标签文案
const Map<String, String> _categoryLabels = {
  'sponsor': '恰饭',
  'exclusive_access': '独家/抢先',
  'selfpromo': '自我推广',
};

/// 是否整条视频都被标注（而不是只有某个片段被标注）。
///
/// 空降助手里「整片」提交的 actionType 是 full；
/// 有些客户端会用 skip 覆盖 0 ~ 全片时长来标记整片，这里一并认。
bool _coversWholeVideo(Map segment) {
  if ((segment['actionType'] as String?)?.toLowerCase() == 'full') {
    return true;
  }

  final range = segment['segment'];
  final duration = (segment['videoDuration'] as num?)?.toDouble();
  if (range is! List || range.length < 2 || duration == null || duration <= 0) {
    return false;
  }
  final start = (range[0] as num?)?.toDouble();
  final end = (range[1] as num?)?.toDouble();
  if (start == null || end == null) return false;

  // 起点在全片 2% 以内、终点覆盖到 98% 以上，才算整片
  return start <= duration * 0.02 && end >= duration * 0.98;
}

class SponsorBadge extends StatefulWidget {
  final String? bvid;
  final bool isStack;
  final double? top;
  final double? right;

  const SponsorBadge({
    super.key,
    required this.bvid,
    this.isStack = true,
    this.top = 8,
    this.right = 8,
  });

  @override
  State<SponsorBadge> createState() => _SponsorBadgeState();
}

class _SponsorBadgeState extends State<SponsorBadge> {
  String? _tagText;

  @override
  void initState() {
    super.initState();
    _loadTag();
  }

  Future<void> _loadTag() async {
    final bvid = widget.bvid;
    if (bvid == null || bvid.isEmpty) return;

    // 1. 检查缓存
    if (_sponsorCache.containsKey(bvid)) {
      if (mounted) setState(() => _tagText = _sponsorCache[bvid]);
      return;
    }

    try {
      // 2. 请求空降助手 API
      final res = await Request().get(
        '${Pref.blockServer}/api/skipSegments',
        queryParameters: {
          'videoID': bvid,
          'categories': '["sponsor","exclusive_access","selfpromo"]',
        },
      );

      String? tag;
      if (res.data is List && (res.data as List).isNotEmpty) {
        // 3. 只有整条视频被标注才出标签；片段标注（actionType=skip）不算
        for (final segment in res.data as List) {
          if (segment is! Map) continue;
          final label = _categoryLabels[segment['category']];
          if (label == null) continue;
          if (_coversWholeVideo(segment)) {
            tag = label;
            break;
          }
        }
      }

      // 4. 写入缓存
      _sponsorCache[bvid] = tag;

      if (mounted) {
        setState(() => _tagText = tag);
      }
    } catch (e) {
      // 失败时也缓存 null，避免频繁请求死链
      _sponsorCache[bvid] = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_tagText == null) {
      return const SizedBox.shrink(); // 没有标签就不显示
    }

    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        _tagText!,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );

    if (!widget.isStack) {
      return content;
    }

    return Positioned(
      top: widget.top,
      right: widget.right,
      child: content,
    );
  }
}
