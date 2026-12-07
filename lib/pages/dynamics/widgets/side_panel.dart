import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/models_new/later/list.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面端动态页右侧栏：收藏夹 + 稍后再看
/// 默认各展示 3 条，可展开更多
class DynamicsSidePanel extends StatefulWidget {
  const DynamicsSidePanel({super.key, this.trailing});

  /// 「稍后再看」下方追加的模块（如从顶栏迁移过来的按钮组）
  final Widget? trailing;

  @override
  State<DynamicsSidePanel> createState() => _DynamicsSidePanelState();
}

class _DynamicsSidePanelState extends State<DynamicsSidePanel> {
  static const int _collapsed = 3;
  static const int _limit = 9;

  List<FavDetailItemModel> _favs = const [];
  List<LaterItemModel> _laters = const [];
  String _favTitle = '收藏夹';
  int _favId = 0;
  int _favTotal = 0;
  int _laterTotal = 0;
  bool _favExpand = false;
  bool _laterExpand = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Future.wait([_loadFav(), _loadLater()]);
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadFav() async {
    try {
      final folderRes = await FavHttp.userfavFolder(
        pn: 1,
        ps: 20,
        mid: Accounts.main.mid,
      );
      if (!mounted) return;
      if (folderRes case Success(:final response)) {
        final list = response.list;
        if (list == null || list.isEmpty) return;
        // 优先自己创建的收藏夹（默认收藏夹），避免拿到别人共享的夹子无权限
        FavFolderInfo? found;
        for (final f in list) {
          if (f.mid != Accounts.main.mid) continue;
          if (found == null) found = f;
          if (f.title.contains('默认')) {
            found = f;
            break;
          }
        }
        final FavFolderInfo folder = found ?? list.first;
        final detailRes = await FavHttp.userFavFolderDetail(
          mediaId: folder.id,
          pn: 1,
          ps: _limit,
        );
        if (!mounted) return;
        setState(() {
          _favTitle = folder.title;
          _favId = folder.id;
          _favTotal = folder.mediaCount;
          if (detailRes case Success(:final response)) {
            _favs = response.medias ?? const [];
          }
        });
      }
    } catch (_) {
      // 收藏夹拉取失败不影响动态主列表，保持空态
    }
  }

  Future<void> _loadLater() async {
    try {
      final res = await UserHttp.seeYouLater(page: 1, ps: _limit);
      if (!mounted) return;
      if (res case Success(:final response)) {
        setState(() {
          _laters = response.list ?? const [];
          _laterTotal = response.count ?? _laters.length;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCard(
            theme: theme,
            title: _favTitle,
            total: _favTotal,
            expanded: _favExpand,
            hasMore: _favs.length > _collapsed,
            onTitleTap: _openFav,
            onToggle: () => setState(() => _favExpand = !_favExpand),
            child: _buildFavList(theme),
          ),
          const SizedBox(height: 12),
          _buildCard(
            theme: theme,
            title: '稍后再看',
            total: _laterTotal,
            expanded: _laterExpand,
            hasMore: _laters.length > _collapsed,
            onTitleTap: _openLater,
            onToggle: () => setState(() => _laterExpand = !_laterExpand),
            child: _buildLaterList(theme),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(height: 12),
            widget.trailing!,
          ],
        ],
      ),
    );
  }

  void _openFav() {
    if (_favId != 0) {
      Get.toNamed(
        '/favDetail?mediaId=$_favId&heroTag=${Utils.makeHeroTag(_favId)}',
      );
    } else {
      Get.toNamed('/fav');
    }
  }

  void _openLater() => Get.toNamed('/later');

  Widget _buildCard({
    required ThemeData theme,
    required String title,
    required int total,
    required bool expanded,
    required bool hasMore,
    required VoidCallback onToggle,
    VoidCallback? onTitleTap,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: 0.12),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: onTitleTap,
                    borderRadius: const BorderRadius.all(Radius.circular(8)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: theme.colorScheme.outline,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (total > 0)
                  Text(
                    '$total',
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.outline,
                    ),
                  ),
              ],
            ),
          ),
          child,
          if (hasMore)
            TextButton(
              onPressed: onToggle,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size.fromHeight(32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: theme.colorScheme.outline,
              ),
              child: Text(
                expanded ? '收起' : '展开更多',
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFavList(ThemeData theme) {
    if (_loading && _favs.isEmpty) {
      return _placeholder(theme, '加载中…');
    }
    if (_favs.isEmpty) {
      return _placeholder(theme, '暂无收藏');
    }
    final list = _favExpand ? _favs : _favs.take(_collapsed).toList();
    return Column(
      children: [
        for (final item in list)
          _item(
            theme: theme,
            cover: item.cover,
            title: item.title,
            meta: [
              if (item.upper?.name != null) item.upper!.name!,
              if (item.duration != null && item.duration! > 0)
                DurationUtils.formatDuration(item.duration),
            ].join(' · '),
            onTap: () {
              final cid = item.ugc?.firstCid;
              if (cid != null && (item.bvid != null || item.id != null)) {
                PageUtils.toVideoPage(
                  aid: item.id,
                  bvid: item.bvid,
                  cid: cid,
                  cover: item.cover,
                  title: item.title,
                );
              } else if (_favId != 0) {
                Get.toNamed('/favDetail?mediaId=$_favId');
              }
            },
          ),
      ],
    );
  }

  Widget _buildLaterList(ThemeData theme) {
    if (_loading && _laters.isEmpty) {
      return _placeholder(theme, '加载中…');
    }
    if (_laters.isEmpty) {
      return _placeholder(theme, '暂无稍后再看');
    }
    final list = _laterExpand ? _laters : _laters.take(_collapsed).toList();
    return Column(
      children: [
        for (final item in list)
          _item(
            theme: theme,
            cover: item.pic,
            title: item.title,
            meta: [
              if (item.owner?.name != null) item.owner!.name!,
              if (item.duration != null && item.duration! > 0)
                DurationUtils.formatDuration(item.duration),
            ].join(' · '),
            onTap: () {
              final cid = item.cid;
              if (cid != null && (item.bvid != null || item.aid != null)) {
                PageUtils.toVideoPage(
                  aid: item.aid,
                  bvid: item.bvid,
                  cid: cid,
                  cover: item.pic,
                  title: item.title,
                  progress: item.progress,
                );
              } else {
                Get.toNamed('/later');
              }
            },
          ),
      ],
    );
  }

  Widget _placeholder(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: theme.colorScheme.outline,
          ),
        ),
      ),
    );
  }

  Widget _item({
    required ThemeData theme,
    String? cover,
    String? title,
    String? meta,
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(6)),
              child: NetworkImgLayer(
                width: 96,
                height: 54,
                src: cover,
                quality: 30,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  if (meta != null && meta.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
