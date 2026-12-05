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
  List<ReplyInfo>? _replies;
  bool _loading = true;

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
    try {
      final res = await ReplyGrpc.mainList(
        type: type,
        oid: int.parse(idStr),
        mode: Mode.MAIN_LIST_HOT,
        offset: '',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (res case Success(:final response)) {
          _replies = response.replies;
        } else {
          _replies = const [];
        }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 340,
      margin: const EdgeInsets.fromLTRB(12, 2, 12, 10),
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: Color(0x0D000000),
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      child: Column(
        children: [
          Expanded(child: _buildList(theme)),
          // 收起按钮固定在底部中央，不随评论列表滚动
          Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.08),
                ),
              ),
            ),
            child: TextButton.icon(
              onPressed: widget.onClose,
              icon: const Icon(Icons.keyboard_arrow_up, size: 18),
              label: const Text('收起', style: TextStyle(fontSize: 12.5)),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.outline,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                minimumSize: const Size(120, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(ThemeData theme) {
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: theme.colorScheme.primary,
          ),
        ),
      );
    }
    final replies = _replies;
    if (replies == null || replies.isEmpty) {
      return Center(
        child: Text(
          '暂无评论',
          style: TextStyle(
            fontSize: 12,
            color: theme.colorScheme.outline,
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      itemCount: replies.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final reply = replies[index];
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipOval(
              child: NetworkImgLayer(
                width: 26,
                height: 26,
                src: reply.member.face,
                type: .avatar,
              ),
            ),
            const SizedBox(width: 8),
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
                            fontSize: 12,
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
                  const SizedBox(height: 3),
                  Text(
                    reply.content.message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
