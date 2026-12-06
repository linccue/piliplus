import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Mode, ReplyInfo;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/widgets/action_panel.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

/// B站风格评论昵称色
const _kNameColor = Color(0xFFFB7299);

/// 卡片底部动作栏 + 就地展开的评论区
class DynActionBar extends StatefulWidget {
  const DynActionBar({super.key, required this.item});

  final DynamicItemModel item;

  @override
  State<DynActionBar> createState() => _DynActionBarState();
}

class _DynActionBarState extends State<DynActionBar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ActionPanel(
          item: widget.item,
          onComment: () => setState(() => _open = !_open),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _open
              ? _DynCommentPanel(
                  item: widget.item,
                  onClose: () => setState(() => _open = false),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _DynCommentPanel extends StatefulWidget {
  const _DynCommentPanel({required this.item, required this.onClose});

  final DynamicItemModel item;
  final VoidCallback onClose;

  @override
  State<_DynCommentPanel> createState() => _DynCommentPanelState();
}

class _DynCommentPanelState extends State<_DynCommentPanel> {
  static const int _maxReplies = 20;

  List<ReplyInfo>? _replies;
  final Set<int> _expanded = {};
  bool _loading = true;
  bool _hot = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final basic = widget.item.basic;
    final idStr = basic?.commentIdStr;
    final type = basic?.commentType;
    if (idStr == null || idStr.isEmpty || type == null || type == 0) {
      if (mounted) {
        setState(() {
          _loading = false;
          _replies = const [];
        });
      }
      return;
    }
    setState(() => _loading = true);
    try {
      final res = await ReplyGrpc.mainList(
        type: type,
        oid: int.parse(idStr),
        mode: _hot ? Mode.MAIN_LIST_HOT : Mode.MAIN_LIST_TIME,
        offset: '',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (res case Success(:final response)) {
          final list = response.replies;
          _replies = list.length > _maxReplies
              ? list.sublist(0, _maxReplies)
              : list;
        } else {
          _replies = const [];
        }
        _expanded.clear();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _replies = const [];
        });
      }
    }
  }

  void _switchSort(bool hot) {
    if (_hot == hot) return;
    setState(() {
      _hot = hot;
      _loading = true;
    });
    _load();
  }

  void _toggleReplies(ReplyInfo reply) {
    final rp = reply.id.toInt();
    setState(() {
      if (!_expanded.remove(rp)) {
        _expanded.add(rp);
      }
    });
  }

  int? get _totalCount => widget.item.modules.moduleStat?.comment?.count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(theme),
          const SizedBox(height: 10),
          _buildList(theme),
          _buildFooter(theme),
        ],
      ),
    );
  }

  /// 评论 + 总数 + 最热/最新
  Widget _buildHeader(ThemeData theme) {
    Widget sort(String label, bool active) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _switchSort(label == '最热'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w600 : FontWeight.normal,
              color: active
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }

    final count = _totalCount;
    return Row(
      children: [
        Text(
          '评论',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 6),
          Text(
            NumUtils.numFormat(count),
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.outline,
            ),
          ),
        ],
        const SizedBox(width: 22),
        sort('最热', _hot),
        Text(
          '|',
          style: TextStyle(
            fontSize: 12,
            color: theme.dividerColor.withValues(alpha: 0.5),
          ),
        ),
        sort('最新', !_hot),
      ],
    );
  }

  Widget _buildList(ThemeData theme) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 26),
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    final replies = _replies;
    if (replies == null || replies.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 26),
        child: Center(
          child: Text(
            '暂无评论',
            style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < replies.length; i++) ...[
          if (i != 0)
            Divider(
              height: 1,
              thickness: 0.5,
              color: theme.dividerColor.withValues(alpha: 0.08),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: _buildItem(theme, replies[i], 0),
          ),
        ],
      ],
    );
  }

  Widget _buildItem(ThemeData theme, ReplyInfo reply, int depth) {
    final isOpen = _expanded.contains(reply.id.toInt());
    final children = reply.replies;
    final total = reply.count.toInt();
    final pictures = reply.content.pictures;
    final avatarSize = depth == 0 ? 34.0 : 24.0;
    final hasReplies = depth == 0 && children.isNotEmpty && total > 0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipOval(
          child: NetworkImgLayer(
            width: avatarSize,
            height: avatarSize,
            src: reply.member.face,
            type: .avatar,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reply.member.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: depth == 0 ? 12.5 : 12,
                  fontWeight: FontWeight.w600,
                  color: _kNameColor,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                reply.content.message,
                style: TextStyle(
                  fontSize: depth == 0 ? 13 : 12.5,
                  height: 1.5,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              if (pictures.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final pic in pictures)
                      ClipRRect(
                        borderRadius: const BorderRadius.all(Radius.circular(6)),
                        child: NetworkImgLayer(
                          width: 64,
                          height: 64,
                          src: pic.imgSrc,
                          quality: 60,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              _buildMeta(theme, reply, depth, hasReplies, isOpen),
              if (hasReplies && isOpen) ...[
                const SizedBox(height: 8),
                for (int i = 0; i < children.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                    child: _buildItem(theme, children[i], depth + 1),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMeta(
    ThemeData theme,
    ReplyInfo reply,
    int depth,
    bool hasReplies,
    bool isOpen,
  ) {
    final outline = theme.colorScheme.outline;
    final style = TextStyle(
      fontSize: depth == 0 ? 11.5 : 11,
      color: outline,
    );
    final like = reply.like.toInt();
    final text = hasReplies
        ? (isOpen ? '收起回复' : '共 ${reply.count.toInt()} 条回复，点击查看')
        : null;

    return Row(
      children: [
        Text(_timeFrom(reply.ctime.toInt()), style: style),
        const SizedBox(width: 14),
        Icon(Icons.thumb_up_outlined, size: 12, color: outline),
        if (like > 0) ...[
          const SizedBox(width: 3),
          Text(NumUtils.numFormat(like), style: style),
        ],
        const SizedBox(width: 14),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: depth == 0 ? () => _toggleReplies(reply) : null,
          child: Text(
            text ?? '回复',
            style: style.copyWith(
              color: hasReplies ? _kNameColor : outline,
            ),
          ),
        ),
      ],
    );
  }

  static String _timeFrom(int seconds) {
    if (seconds <= 0) return '';
    final now = DateTime.now();
    final t = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final diff = now.difference(t);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    if (diff.inDays < 30) return '${diff.inDays}天前';
    if (t.year == now.year) return '${t.month}月${t.day}日';
    return '${t.year}-${t.month}-${t.day}';
  }

  Widget _buildFooter(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Center(
        child: TextButton(
          onPressed: widget.onClose,
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.outline,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('收起评论', style: TextStyle(fontSize: 12.5)),
        ),
      ),
    );
  }
}
