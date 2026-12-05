import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Mode, ReplyInfo;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/widgets/action_panel.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:material_ui/material_ui.dart';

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.45),
        border: Border(
          top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.06)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSortRow(theme),
          const SizedBox(height: 6),
          _buildList(theme),
          _buildFooter(theme),
        ],
      ),
    );
  }

  Widget _buildSortRow(ThemeData theme) {
    Widget chip(String label, bool active, VoidCallback onTap) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: active
                ? theme.colorScheme.primary.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: const BorderRadius.all(Radius.circular(20)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.normal,
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Text(
          '评论',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const Spacer(),
        chip('最热', _hot, () => _switchSort(true)),
        const SizedBox(width: 4),
        chip('最新', !_hot, () => _switchSort(false)),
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
              height: 18,
              thickness: 0.5,
              color: theme.dividerColor.withValues(alpha: 0.06),
            ),
          _buildItem(theme, replies[i], 0),
        ],
      ],
    );
  }

  Widget _buildItem(ThemeData theme, ReplyInfo reply, int depth) {
    final isOpen = _expanded.contains(reply.rpid.toInt());
    final children = reply.replies;
    final total = reply.count.toInt();
    final pictures = reply.content.pictures;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipOval(
              child: NetworkImgLayer(
                width: depth == 0 ? 30 : 22,
                height: depth == 0 ? 30 : 22,
                src: reply.member.face,
                type: .avatar,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          reply.member.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: depth == 0 ? 12.5 : 12,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (reply.like.toInt() > 0) ...[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.thumb_up_outlined,
                          size: 11,
                          color: theme.colorScheme.outline,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          NumUtils.numFormat(reply.like.toInt()),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ],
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
                            borderRadius: const BorderRadius.all(
                              Radius.circular(6),
                            ),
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
                  if (depth == 0 && children.isNotEmpty && total > 0) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () {
                        final rp = reply.rpid.toInt();
                        setState(() {
                          if (isOpen) {
                            _expanded.remove(rp);
                          } else {
                            _expanded.add(rp);
                          }
                        });
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          isOpen ? '收起回复' : '共 $total 条回复',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                    if (isOpen)
                      Container(
                        margin: const EdgeInsets.only(top: 6),
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainer.withValues(
                            alpha: 0.5,
                          ),
                          borderRadius: const BorderRadius.all(
                            Radius.circular(8),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int i = 0; i < children.length; i++) ...[
                              if (i != 0) const SizedBox(height: 10),
                              _buildItem(theme, children[i], 1),
                            ],
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFooter(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Center(
        child: TextButton.icon(
          onPressed: widget.onClose,
          icon: const Icon(Icons.keyboard_arrow_up, size: 18),
          label: const Text('收起', style: TextStyle(fontSize: 12.5)),
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.outline,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    );
  }
}
