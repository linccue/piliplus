import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart'
    show Mode, ReplyInfo;
import 'package:PiliPlus/grpc/reply.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/reply.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics/widgets/action_panel.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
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
  bool _open = true; // TEMP-VERIFY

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
  /// 展开后默认展示的评论条数
  static const int _maxReplies = 10;
  static const double _barHeight = 50;

  List<ReplyInfo>? _replies;

  /// 已展开回复的一级评论 id
  final Set<int> _expanded = {};

  /// 按需拉取到的完整回复列表（rpid -> replies）
  final Map<int, List<ReplyInfo>> _moreReplies = {};
  final Set<int> _loadingMore = {};

  /// 本地点赞状态与增量
  final Set<int> _liked = {};
  final Map<int, int> _likeDelta = {};

  ReplyInfo? _replyTarget;
  final TextEditingController _replyCtl = TextEditingController();
  final FocusNode _replyFocus = FocusNode();
  bool _sending = false;

  final GlobalKey _panelKey = GlobalKey();

  /// 「收起评论」横条相对评论区顶部的偏移（随整页滚动重算）
  final ValueNotifier<double> _barTop = ValueNotifier<double>(0);
  ScrollableState? _scrollable;

  bool _loading = true;
  bool _hot = true;

  int get _type => widget.item.basic?.commentType ?? 0;
  int get _oid =>
      int.tryParse(widget.item.basic?.commentIdStr ?? '') ?? 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 监听整页滚动，重算「收起评论」横条位置
    final state = Scrollable.maybeOf(context);
    if (!identical(state, _scrollable)) {
      _scrollable?.position.removeListener(_recalcBar);
      _scrollable = state;
      _scrollable?.position.addListener(_recalcBar);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _recalcBar());
  }

  @override
  void dispose() {
    _scrollable?.position.removeListener(_recalcBar);
    _barTop.dispose();
    _replyCtl.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  /// 横条贴屏幕底部；滚过评论区后落到评论区最低端
  void _recalcBar() {
    if (!mounted) return;
    final box = _panelKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) return;
    final ph = box.size.height;
    final maxTop = ph - _barHeight;
    if (maxTop <= 0) return;
    // 面板顶相对窗口内容区顶部（不含系统标题栏，与窗口位置/DPI 无关）
    final panelTop = box.localToGlobal(Offset.zero).dy;
    final screenH = MediaQuery.sizeOf(context).height;
    // 屏幕底部优先，但不超过评论区末端
    final room = screenH - panelTop;
    final limit = room < ph ? room : ph;
    final target = (limit - _barHeight).clamp(0.0, maxTop);
    debugPrint(
      'BARCALC panelTop=$panelTop screenH=$screenH ph=$ph target=$target',
    );
    if ((target - _barTop.value).abs() > 0.5) {
      _barTop.value = target;
    }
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
        _moreReplies.clear();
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

  /// 某条评论当前要展示的回复列表
  List<ReplyInfo> _childrenOf(ReplyInfo reply) {
    final rp = reply.id.toInt();
    return _moreReplies[rp] ?? reply.replies;
  }

  /// 展开 / 收起回复（展开时按需补齐全部回复）
  Future<void> _toggleReplies(ReplyInfo reply) async {
    final rp = reply.id.toInt();
    if (_expanded.contains(rp)) {
      setState(() => _expanded.remove(rp));
      return;
    }
    setState(() {
      _expanded.add(rp);
      _replyTarget = null;
    });
    final total = reply.count.toInt();
    final loaded = _childrenOf(reply).length;
    if (loaded >= total || _loadingMore.contains(rp)) return;
    setState(() => _loadingMore.add(rp));
    final res = await ReplyGrpc.detailList(
      type: _type,
      oid: _oid,
      root: rp,
      rpid: rp,
      mode: _hot ? Mode.MAIN_LIST_HOT : Mode.MAIN_LIST_TIME,
      offset: '',
    );
    if (!mounted) return;
    setState(() {
      _loadingMore.remove(rp);
      if (res case Success(:final response)) {
        _moreReplies[rp] = response.root.replies;
      }
    });
  }

  Future<void> _like(ReplyInfo reply) async {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    final rp = reply.id.toInt();
    final liked = _liked.contains(rp);
    setState(() {
      if (liked) {
        _liked.remove(rp);
        _likeDelta[rp] = (_likeDelta[rp] ?? 0) - 1;
      } else {
        _liked.add(rp);
        _likeDelta[rp] = (_likeDelta[rp] ?? 0) + 1;
      }
    });
    final res = await ReplyHttp.likeReply(
      type: _type,
      oid: _oid,
      rpid: rp,
      action: liked ? 0 : 1,
    );
    if (!mounted) return;
    if (!res.isSuccess) {
      setState(() {
        if (liked) {
          _liked.add(rp);
          _likeDelta[rp] = (_likeDelta[rp] ?? 0) + 1;
        } else {
          _liked.remove(rp);
          _likeDelta[rp] = (_likeDelta[rp] ?? 0) - 1;
        }
      });
      SmartDialog.showToast('操作失败');
    }
  }

  void _startReply(ReplyInfo reply) {
    if (!Accounts.main.isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    setState(() => _replyTarget = reply);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _replyFocus.requestFocus();
    });
  }

  Future<void> _sendReply() async {
    final target = _replyTarget;
    if (target == null || _sending) return;
    final text = _replyCtl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    final root = target.root.toInt() != 0
        ? target.root.toInt()
        : target.id.toInt();
    final res = await VideoHttp.replyAdd(
      type: _type,
      oid: _oid,
      message: text,
      root: root,
      parent: target.id.toInt(),
    );
    if (!mounted) return;
    if (res case Success(:final response)) {
      setState(() {
        _sending = false;
        _replyCtl.clear();
        _replyTarget = null;
        _expanded.add(root);
        final list = _moreReplies.putIfAbsent(root, () {
          final rp = _findReply(root);
          return rp == null ? <ReplyInfo>[] : List.of(rp.replies);
        });
        if (response != null) list.add(response);
      });
    } else {
      setState(() => _sending = false);
      SmartDialog.showToast('发送失败');
    }
  }

  ReplyInfo? _findReply(int rpid) {
    final list = _replies;
    if (list == null) return null;
    for (final r in list) {
      if (r.id.toInt() == rpid) return r;
      for (final c in r.replies) {
        if (c.id.toInt() == rpid) return c;
      }
    }
    return null;
  }

  void _viewImages(List pictures, int index) {
    final list = <SourceModel>[
      for (final pic in pictures)
        SourceModel(
          url: pic.imgSrc,
          width: pic.imgWidth > 0 ? pic.imgWidth.toInt() : null,
          height: pic.imgHeight > 0 ? pic.imgHeight.toInt() : null,
        ),
    ];
    PageUtils.imageView(initialPage: index, imgList: list);
  }

  int? get _totalCount => widget.item.modules.moduleStat?.comment?.count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 评论区不做内部滚动：内容高度随评论自然撑开，跟整页一起滚动
    WidgetsBinding.instance.addPostFrameCallback((_) => _recalcBar());
    // 横条与评论区同底：整块都用同一背景色，避免「按钮比评论区亮/暗」
    return Container(
      width: double.infinity,
      color: theme.colorScheme.surface,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            key: _panelKey,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(theme),
                const SizedBox(height: 8),
                _buildList(theme),
                const SizedBox(height: _barHeight),
              ],
            ),
          ),
          ValueListenableBuilder<double>(
            valueListenable: _barTop,
            builder: (context, top, child) => Positioned(
              left: -14,
              right: -14,
              top: top,
              height: _barHeight,
              child: child!,
            ),
            child: _buildCloseBar(),
          ),
        ],
      ),
    );
  }

  /// 「收起评论」横条：水平位于评论区内，竖直贴屏幕底部，滚过评论区后落在评论区末端
  Widget _buildCloseBar() {
    // 不跟随主题色（部分皮肤 primary 近白，会白字白底看不见）
    const ink = Color(0xFF4E5969);
    const fill = Color(0xFFF2F3F5);
    return Align(
      alignment: Alignment.center,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: InkWell(
          onTap: widget.onClose,
          child: SizedBox(
            width: double.infinity,
            height: _barHeight,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: const BorderRadius.all(Radius.circular(16)),
                  border: Border.all(color: const Color(0xFFE5E6EB)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 6,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.keyboard_arrow_up, size: 16, color: ink),
                    const SizedBox(width: 2),
                    const Text(
                      '收起评论',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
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
            style: TextStyle(fontSize: 13, color: theme.colorScheme.outline),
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
    final rp = reply.id.toInt();
    final isOpen = _expanded.contains(rp);
    final children = _childrenOf(reply);
    final total = reply.count.toInt();
    final pictures = reply.content.pictures;
    final avatarSize = depth == 0 ? 34.0 : 24.0;
    final hasReplies = depth == 0 && total > 0;
    final showReplies = hasReplies && isOpen;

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
                    for (int i = 0; i < pictures.length; i++)
                      GestureDetector(
                        onTap: () => _viewImages(pictures, i),
                        child: ClipRRect(
                          borderRadius: const BorderRadius.all(
                            Radius.circular(6),
                          ),
                          child: NetworkImgLayer(
                            width: 64,
                            height: 64,
                            src: pictures[i].imgSrc,
                            quality: 60,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              _buildMeta(theme, reply, depth, hasReplies, isOpen),
              if (_replyTarget?.id == reply.id) ...[
                const SizedBox(height: 8),
                _buildComposer(theme, reply),
              ],
              if (showReplies) ...[
                const SizedBox(height: 8),
                if (_loadingMore.contains(rp))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '正在加载回复…',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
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
    final rp = reply.id.toInt();
    final style = TextStyle(fontSize: depth == 0 ? 11.5 : 11, color: outline);
    final like = reply.like.toInt() + (_likeDelta[rp] ?? 0);
    final liked = _liked.contains(rp);
    final replyLabel = hasReplies
        ? (isOpen
            ? '收起回复'
            : '共 ${reply.count.toInt()} 条回复，点击查看')
        : '回复';

    return Row(
      children: [
        Text(_timeFrom(reply.ctime.toInt()), style: style),
        const SizedBox(width: 14),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _like(reply),
          child: Row(
            children: [
              Icon(
                liked ? Icons.thumb_up : Icons.thumb_up_outlined,
                size: 12,
                color: liked ? _kNameColor : outline,
              ),
              if (like > 0) ...[
                const SizedBox(width: 3),
                Text(
                  NumUtils.numFormat(like),
                  style: liked ? style.copyWith(color: _kNameColor) : style,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 14),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: hasReplies ? () => _toggleReplies(reply) : () => _startReply(reply),
          child: Text(
            replyLabel,
            style: style.copyWith(color: hasReplies ? _kNameColor : outline),
          ),
        ),
        if (hasReplies) ...[
          const SizedBox(width: 12),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _startReply(reply),
            child: Text('回复', style: style),
          ),
        ],
      ],
    );
  }

  Widget _buildComposer(ThemeData theme, ReplyInfo reply) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: TextField(
            controller: _replyCtl,
            focusNode: _replyFocus,
            minLines: 1,
            maxLines: 4,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: theme.colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              isDense: true,
              hintText: '回复 @${reply.member.name}',
              hintStyle: TextStyle(
                fontSize: 12.5,
                color: theme.colorScheme.outline,
              ),
              filled: true,
              fillColor: theme.colorScheme.surfaceContainer.withValues(
                alpha: 0.5,
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(8)),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: _sending ? null : _sendReply,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(_sending ? '发送中' : '发送'),
        ),
        TextButton(
          onPressed: () => setState(() {
            _replyTarget = null;
            _replyCtl.clear();
          }),
          style: TextButton.styleFrom(
            foregroundColor: theme.colorScheme.outline,
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('取消'),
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

}

