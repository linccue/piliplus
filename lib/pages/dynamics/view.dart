import 'package:PiliPlus/common/widgets/scroll_physics.dart' show tabBarView;
import 'package:PiliPlus/common/widgets/pendant_avatar.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/dynamic/dynamics_type.dart';
import 'package:PiliPlus/models/common/dynamic/up_panel_position.dart';
import 'package:PiliPlus/models/common/nav_bar_config.dart';
import 'package:PiliPlus/models/dynamics/up.dart';
import 'package:PiliPlus/pages/common/common_page.dart';
import 'package:PiliPlus/pages/dynamics/controller.dart';
import 'package:PiliPlus/pages/dynamics/widgets/dyn_comment_bar.dart'
    show DynCommentFooterBar;

import 'package:PiliPlus/pages/dynamics/widgets/side_panel.dart';
import 'package:PiliPlus/pages/dynamics/widgets/up_panel.dart';
import 'package:PiliPlus/pages/dynamics_tab/view.dart';
import 'package:PiliPlus/pages/main/controller.dart';
import 'package:PiliPlus/pages/mine/controller.dart';
import 'package:PiliPlus/utils/extension/get_ext.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart' hide DraggableScrollableSheet;

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key});

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends CommonPageState<DynamicsPage>
    with AutomaticKeepAliveClientMixin {
  final _dynamicsController = Get.putOrFind(DynamicsController.new);
  UpPanelPosition get upPanelPosition => _dynamicsController.upPanelPosition;
  late final MainController _mainController = Get.find<MainController>();

  bool _hideAppBar = false;
  double _scrollAccumulator = 0.0;
  static const double _triggerDistance = 150.0;

  @override
  bool get wantKeepAlive => true;

  Widget _createAvatarBtn({bool isRight = true}) =>
      Container(
        width: 34,
        height: 34,
        margin: isRight ? const .only(right: 16) : const .only(left: 16),
        child: GestureDetector(
          onTap: () {
            _mainController.toMinePage();
          },
          behavior: HitTestBehavior.opaque,
          child: PendantAvatar(
            Pref.userInfoCache?.face ??
                'https://i0.hdslb.com/bfs/face/member/noface.jpg',
            size: 34,
          ),
        ),
      );

  Widget upPanelPart(ColorScheme colorScheme, {bool onlyLive = false}) {
    final isTop = upPanelPosition == .top;
    final needBg = !onlyLive && upPanelPosition.index > 2;
    return Material(
      type: needBg ? .canvas : .transparency,
      color: needBg ? colorScheme.surface : null,
      child: SizedBox(
        width: isTop ? null : 64,
        height: isTop ? 76 : null,
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (notification) {
            final metrics = notification.metrics;
            if (metrics.pixels >= metrics.maxScrollExtent - 300) {
              _dynamicsController.onLoadMore();
            }
            return false;
          },
          child: Obx(
            () => _buildUpPanel(
              _dynamicsController.loadingState.value,
              onlyLive: onlyLive,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUpPanel(
    LoadingState<FollowUpModel> upState, {
    bool onlyLive = false,
  }) {
    return switch (upState) {
      Loading() => const SizedBox.shrink(),
      Success(:final response) => UpPanel(
        upData: response,
        dynamicsController: _dynamicsController,
        onlyLive: onlyLive,
      ),
      Error() => Center(
        child: IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: _dynamicsController.onReload,
        ),
      ),
    };
  }

  bool get checkPage =>
      _mainController.navigationBars[0] != .dynamics &&
      _mainController.selectedIndex.value == 0;

  /// 从顶栏迁移到右侧栏的按钮组（紧凑版，保证三张卡片都能完整展示）
  Widget _buildQuickActions(
    ColorScheme colorScheme,
    List<DynamicsTabType> tabTypes,
  ) {
    final theme = Theme.of(context);
    final tabCtl = _dynamicsController.tabController;
    final onSurface = colorScheme.onSurface;

    Widget chip(String label, bool active, VoidCallback onTap) {
      // 部分皮肤 primary 近白，实底配 onPrimary 会看不清，按亮度兜底
      final primary = colorScheme.primary;
      final fg = primary.computeLuminance() > 0.75
          ? onSurface
          : colorScheme.onPrimary;
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.all(Radius.circular(999)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
            decoration: BoxDecoration(
              color: active ? primary : onSurface.withValues(alpha: 0.045),
              borderRadius: const BorderRadius.all(Radius.circular(999)),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                height: 1.2,
                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                color:
                    active ? fg : onSurface.withValues(alpha: 0.66),
              ),
            ),
          ),
        ),
      );
    }

    Widget tile({
      required Widget icon,
      required String label,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.all(Radius.circular(10)),
          child: Container(
            height: 34,
            decoration: BoxDecoration(
              color: onSurface.withValues(alpha: 0.035),
              borderRadius: const BorderRadius.all(Radius.circular(10)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                icon,
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: onSurface.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.all(Radius.circular(14)),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: 0.1),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.bolt_rounded,
                size: 15,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 5),
              Text(
                '快捷入口',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: onSurface,
                ),
              ),
            ],
          ),
          // 只有一个栏时标签没有意义，直接不显示
          if (tabTypes.length > 1) ...[
            const SizedBox(height: 10),
            AnimatedBuilder(
              animation: tabCtl,
              builder: (context, _) => Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < tabTypes.length; i++)
                    chip(
                      tabTypes[i].label,
                      tabCtl.index == i,
                      () {
                        final type = tabTypes[i];
                        if (tabCtl.index != i) {
                          tabCtl.animateTo(i);
                        }
                        // 切栏后回到顶部
                        _dynamicsController.animateToTop();
                        // 「全部」：同时刷新动态页
                        if (type == DynamicsTabType.all) {
                          _dynamicsController.singleRefresh();
                          _dynamicsController.controller?.onReload();
                        }
                      },
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Divider(
            height: 1,
            thickness: 0.5,
            color: theme.dividerColor.withValues(alpha: 0.1),
          ),
          const SizedBox(height: 10),
          Obx(() {
            final anonymity = MineController.anonymity.value;
            return Row(
              children: [
                tile(
                  icon: ClipOval(
                    child: PendantAvatar(
                      Pref.userInfoCache?.face ??
                          'https://i0.hdslb.com/bfs/face/member/noface.jpg',
                      size: 18,
                    ),
                  ),
                  label: '我的',
                  onTap: _mainController.toMinePage,
                ),
                if (Pref.showIncognitoInDynamics) ...[
                  const SizedBox(width: 8),
                  tile(
                    icon: Icon(
                      anonymity
                          ? MdiIcons.incognito
                          : MdiIcons.incognitoOff,
                      size: 17,
                      color: anonymity
                          ? colorScheme.primary
                          : onSurface.withValues(alpha: 0.6),
                    ),
                    label: '无痕',
                    onTap: MineController.onChangeAnonymity,
                  ),
                ],
              ],
            );
          }),
        ],
      ),
    );
  }

  @override
  bool onNotificationType1(UserScrollNotification notification) {
    if (checkPage) return false;
    return super.onNotificationType1(notification);
  }

  @override
  bool onNotificationType2(ScrollNotification notification) {
    if (checkPage) return false;
    return super.onNotificationType2(notification);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);

    Widget? drawer;
    Widget? endDrawer;

    Widget? leading;
    Widget actions;

    final tabTypes = Pref.dynamicsTabs;

    Widget child = tabBarView(
      controller: _dynamicsController.tabController,
      children: tabTypes
          .map((e) => DynamicsTabPage(dynamicsType: e))
          .toList(),
    );

    final double viewportWidth = MediaQuery.sizeOf(context).width;
    final bool useDesktopLayout = PlatformUtils.isDesktop &&
        !GlobalData().dynamicsWaterfallFlow &&
        viewportWidth >= 1080;

    if (useDesktopLayout) {
      final Widget pageView = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: child),
          // 窗口底部固定的「收起评论」：宽度跟随正文/评论区列，不跨整窗
          const DynCommentFooterBar(),
        ],
      );
      child = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            upPanelPart(colorScheme, onlyLive: true),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final double avail = constraints.maxWidth;
                  final double windowW = MediaQuery.sizeOf(context).width;
                  const double colW = 720;
                  const double gap = 20;
                  const double sideW = 340;
                  // 左侧（应用导航 + 直播栏）总宽 = 窗口宽 - 本区域宽
                  final double leftPad = windowW - avail;
                  // 相对整个窗口正向居中，再按需求整体左移 70
                  final double left = (windowW - colW) / 2 - leftPad - 70;
                  final double sideLeft = left + colW + gap;
                  // 窗口够宽：正文列真正居中，侧栏按 20px 间距平在其右侧
                  if (left >= 0 && sideLeft + sideW <= avail - 8) {
                    return Stack(
                      children: [
                        Positioned(
                          left: left,
                          top: 12,
                          width: colW,
                          bottom: 12,
                          child: pageView,
                        ),
                        Positioned(
                          left: sideLeft,
                          top: 12,
                          width: sideW,
                          bottom: 0,
                          child: DynamicsSidePanel(
                            trailing: _buildQuickActions(
                              colorScheme,
                              tabTypes,
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  // 窄屏：退回「正文+侧栏」整体居中
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1104),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: pageView,
                            ),
                          ),
                          const SizedBox(width: 20),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(0, 12, 20, 0),
                            child: SizedBox(
                              width: sideW,
                              child: DynamicsSidePanel(
                                trailing: _buildQuickActions(
                                  colorScheme,
                                  tabTypes,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      actions = _createAvatarBtn();
    } else {
      switch (upPanelPosition) {
      case .top:
        child = Column(
          children: [upPanelPart(colorScheme), Expanded(child: child)],
        );
        actions = _createAvatarBtn();
      case .leftFixed:
        child = Row(
          children: [upPanelPart(colorScheme), Expanded(child: child)],
        );
        actions = _createAvatarBtn();
      case .rightFixed:
        child = Row(
          children: [Expanded(child: child), upPanelPart(colorScheme)],
        );
        actions = _createAvatarBtn();
      case .leftDrawer:
        drawer = upPanelPart(colorScheme);
        leading = const DrawerButton();
        actions = _createAvatarBtn();
      case .rightDrawer:
        endDrawer = upPanelPart(colorScheme);
        leading = _createAvatarBtn(isRight: false);
        actions = const EndDrawerButton();
      }
    }

    // ===== 插入无痕模式图标 =====
    if (Pref.showIncognitoInDynamics) {
      final incognitoBtn = Obx(() {
        final anonymity = MineController.anonymity.value;
        return IconButton(
          iconSize: 22,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tooltip: "${anonymity ? '退出' : '进入'}无痕模式",
          onPressed: MineController.onChangeAnonymity,
          icon: anonymity
              ? const Icon(MdiIcons.incognito)
              : const Icon(MdiIcons.incognitoOff),
        );
      });

      if (Pref.incognitoOnLeft) {
        if (leading != null) {
          leading = Row(
            mainAxisSize: MainAxisSize.min,
            children: [leading!, incognitoBtn],
          );
        } else {
          leading = incognitoBtn;
        }
      } else {
        actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [incognitoBtn, actions],
        );
      }
    }

    return Scaffold(
      primary: false,
      resizeToAvoidBottomInset: false,
      backgroundColor: Colors.transparent,
      drawer: drawer,
      endDrawer: endDrawer,
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          // 桌面单列布局无顶栏，不参与顶栏显隐计算
          if (checkPage || useDesktopLayout) return false;

          if (notification is ScrollUpdateNotification) {
            final delta = notification.scrollDelta ?? 0;

            // === 修正后的逻辑 ===
            if (_hideAppBar) {
              // 1. 当前是隐藏状态，需要【下滑】（看历史）来显示
              // 在 Flutter 中，下滑列表是 delta < 0
              if (delta < 0) {
                _scrollAccumulator += -delta; // 累积正距离
                if (_scrollAccumulator > _triggerDistance) {
                  setState(() => _hideAppBar = false);
                  _scrollAccumulator = 0.0;
                }
              } else {
                _scrollAccumulator = 0.0;
              }
            } else {
              // 2. 当前是显示状态，需要【上滑】（看新内容）来隐藏
              // 在 Flutter 中，上滑列表是 delta > 0
              if (delta > 0 && notification.metrics.pixels > 0) {
                _scrollAccumulator += delta; // 累积正距离
                if (_scrollAccumulator > _triggerDistance) {
                  setState(() => _hideAppBar = true);
                  _scrollAccumulator = 0.0;
                }
              } else {
                _scrollAccumulator = 0.0;
              }
            }
          }
          return false;
        },
        child: Column(
          children: [
            // ===== 平滑动画效果 =====
            // 桌面单列布局不显示顶栏（按钮已迁到右侧栏），内容整体上移
            if (!useDesktopLayout)
              AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeInOutCubic,
              height: _hideAppBar ? 0 : 50,
              child: ClipRect(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 300),
                  opacity: _hideAppBar ? 0.0 : 1.0,
                  child: OverflowBox(
                    minHeight: 50,
                    maxHeight: 50,
                    alignment: Alignment.bottomCenter,
                    child: Row(
                      children: [
                        ?leading,
                        if (tabTypes.length > 1)
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.translucent,
                              onDoubleTap: () =>
                                  _dynamicsController.animateToTop(),
                              child: TabBar(
                            dividerHeight: 0,
                            isScrollable: true,
                            tabAlignment: TabAlignment.center,
                            dividerColor: Colors.transparent,
                            labelColor: colorScheme.primary,
                            indicatorColor: colorScheme.primary,
                            controller: _dynamicsController.tabController,
                            unselectedLabelColor: colorScheme.onSurface,
                            labelStyle:
                                TabBarTheme.of(context).labelStyle?.copyWith(
                                      fontSize: 13,
                                    ) ??
                                    const TextStyle(fontSize: 13),
                            tabs: tabTypes
                                .map((e) => Tab(text: e.label))
                                .toList(),
                            onTap: (index) {
                              if (!_dynamicsController
                                  .tabController.indexIsChanging) {
                                _dynamicsController.animateToTop();
                              }
                            },
                          ),
                            ),
                          )
                        else
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onDoubleTap: () =>
                                  _dynamicsController.animateToTop(),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        actions,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: onBuild(child)),
          ],
        ),
      ),
    );
  }
}
