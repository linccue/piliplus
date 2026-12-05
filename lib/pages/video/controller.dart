import 'dart:async';
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io' show Platform, File;
import 'dart:math' show min;
import 'dart:ui';

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/widgets/subtitle_translate_dialog.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/media_list/media_list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_pbp/data.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/data.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/pages/video/download_panel/view.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/medialist/view.dart';
import 'package:PiliPlus/pages/video/note/view.dart';
import 'package:PiliPlus/pages/video/post_panel/view.dart';
import 'package:PiliPlus/pages/video/send_danmaku/view.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/heart_beat_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart' show shutdownTimerService; // <--- 新增导入
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/extension/nested_scroll_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:PiliPlus/utils/subtitle_translator.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show Options;
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollViewState;
import 'package:flutter/foundation.dart' show kDebugMode, compute;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' hide Subtitle;

typedef SubtitleData = ({bool isData, String id});

class VideoDetailController extends GetxController
    with GetTickerProviderStateMixin, BlockMixin {
  /// 路由传参
  late final Map args;
  late String bvid;
  late int aid;
  late final RxInt cid;
  int? epId;
  int? seasonId;
  int? pgcType;
  late final String heroTag;
  late final RxString cover;

  // 视频类型 默认投稿视频
  late final VideoType videoType;
  @override
  late final isUgc = videoType == VideoType.ugc;
  VideoType? _actualVideoType;
  late final ugcIntroCtr = Get.find<UgcIntroController>(tag: heroTag);
  late final pgcIntroCtr = Get.find<PgcIntroController>(tag: heroTag);

  // 页面来源 稍后再看 收藏夹
  late bool isPlayAll;
  late SourceType sourceType;
  late BiliDownloadEntryInfo entry;
  @override
  late bool isFileSource;
  late bool _mediaDesc = false;
  late final RxList<MediaListItemModel> mediaList = <MediaListItemModel>[].obs;
  late String watchLaterTitle;

  /// tabs相关配置
  late TabController tabCtr;

  // 请求返回的视频信息
  late PlayUrlModel data;
  final RxBool videoState = false.obs;

  /// 播放器配置 画质 音质 解码格式
  final Rxn<VideoQuality> currentVideoQa = Rxn<VideoQuality>();
  AudioQuality? currentAudioQa;
  late VideoDecodeFormatType currentDecodeFormats;

  // 是否开始自动播放 存在多p的情况下，第二p需要为true
  final RxBool _autoPlay = Pref.autoPlayEnable.obs;

  final videoPlayerKey = GlobalKey();
  final childKey = GlobalKey<MiniScaffoldState>();

  final plPlayerController = PlPlayerController.getInstance()
    ..brightness.value = -1;
  bool get setSystemBrightness => plPlayerController.setSystemBrightness;
  bool get removeSafeArea => plPlayerController.removeSafeArea;
  double get uiScale => plPlayerController.uiScale;

  late VideoItem firstVideo;
  String? videoUrl;
  String? audioUrl;
  Duration? defaultST;
  Duration? playedTime;
  String playedTimePos(bool hasParams) {
    final pos = playedTime?.inMilliseconds;
    if (pos != null && pos > 0) {
      return '${hasParams ? '&' : '?'}t=${pos / 1000}';
    }
    return '';
  }

  // 亮度
  double? brightness;

  int? _rotate = PlatformUtils.isDesktop ? 0 : null;
  int calcRotate(int value) => (_rotate! + value) % 360;
  set rotate(int value) {
    if (_rotate == value) return;
    final player = plPlayerController.videoPlayerController;
    if (player == null) return;
    _rotate = value;
    player.setProperty('video-rotate', _rotate.toString());
  }

  late final headerCtrKey = GlobalKey<TimeBatteryMixin>();

  Box setting = GStorage.setting;

  // 预设的解码格式
  late List<VideoDecodeFormatType> preferCodecs = Pref.preferCodecs;

  bool get showReply => isFileSource
      ? false
      : isUgc
      ? plPlayerController.showVideoReply
      : plPlayerController.showBangumiReply;

  bool get showRelatedVideo =>
      isFileSource ? false : plPlayerController.showRelatedVideo;

  ScrollController? introScrollCtr;
  ScrollController get effectiveIntroScrollCtr =>
      introScrollCtr ??= ScrollController();

  PlayerStatus? playerStatus;

  late final scrollKey = GlobalKey<ExtendedNestedScrollViewState>();
  late final RxBool isVertical;
  late final RxDouble scrollRatio = 0.0.obs;

  ScrollController? _scrollCtr;
  ScrollController get scrollCtr => _scrollCtr ??= ScrollController();

  late bool isExpanding = false;
  late bool isCollapsing = false;

  late double minVideoHeight;
  late double maxVideoHeight;
  late double videoHeight;
  late double animHeight;

  AnimationController? animController;
  AnimationController get animationController =>
      animController ??= (AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 200),
      )..addListener(_animListener));

  void refreshPage() {
    scrollKey.currentState?.refresh();
  }

  void _animListener() {
    if (animationController.isForwardOrCompleted) {
      _calcAnimHeight();
      refreshPage();
    }
  }

  void _calcAnimHeight() {
    if (isExpanding) {
      animHeight = clampDouble(
        videoHeight * animationController.value,
        kToolbarHeight,
        videoHeight,
      );
    } else if (isCollapsing) {
      animHeight = clampDouble(
        maxVideoHeight -
            (maxVideoHeight - minVideoHeight) * animationController.value,
        minVideoHeight,
        maxVideoHeight,
      );
    }
  }

  void animToTop() {
    scrollKey.currentState?.animToTop();
  }

  bool _needAnimOnDimensionChanged(bool isVertical) {
    if (isFullScreen) {
      if (PlatformUtils.isMobile) {
        plPlayerController.changeOrientation(isVertical: isVertical);
      }
      return false;
    }
    return true;
  }

  @pragma('vm:notify-debugger-on-exception')
  void _setVideoHeight() {
    try {
      var width = firstVideo.width;
      var height = firstVideo.height;
      if (width == null || height == null) {
        if (isUgc && !isFileSource) {
          final cid = this.cid.value;
          final part = ugcIntroCtr.videoDetail.value.pages?.firstWhereOrNull(
            (e) => e.cid == cid,
          );
          if (part != null) {
            final dimension = part.dimension!;
            width = dimension.width!;
            height = dimension.height!;
          } else {
            return;
          }
        } else {
          return;
        }
      }
      final isVertical = height > width;
      if (_scrollCtr?.hasClients != true) {
        videoHeight = isVertical ? maxVideoHeight : minVideoHeight;
        if (this.isVertical.value != isVertical) {
          this.isVertical.value = isVertical;
          _needAnimOnDimensionChanged(isVertical);
        }
        return;
      }
      if (this.isVertical.value != isVertical) {
        this.isVertical.value = isVertical;
        double videoHeight = isVertical ? maxVideoHeight : minVideoHeight;
        if (this.videoHeight != videoHeight) {
          if (videoHeight > this.videoHeight) {
            // current minVideoHeight
            if (_needAnimOnDimensionChanged(isVertical)) {
              isExpanding = true;
              animationController.forward(
                from: (minVideoHeight - scrollCtr.offset) / maxVideoHeight,
              );
            }
            this.videoHeight = maxVideoHeight;
          } else {
            // current maxVideoHeight
            final currentHeight = (maxVideoHeight - scrollCtr.offset)
                .toPrecision(2);
            double minVideoHeightPrecise = minVideoHeight.toPrecision(2);
            if (currentHeight == minVideoHeightPrecise) {
              this.videoHeight = minVideoHeight;
              if (_needAnimOnDimensionChanged(isVertical)) {
                isExpanding = true;
                animationController.forward(from: 1);
              }
            } else if (currentHeight < minVideoHeightPrecise) {
              // expand
              if (_needAnimOnDimensionChanged(isVertical)) {
                isExpanding = true;
                animationController.forward(
                  from: currentHeight / minVideoHeight,
                );
              }
              this.videoHeight = minVideoHeight;
            } else {
              // collapse
              if (_needAnimOnDimensionChanged(isVertical)) {
                isCollapsing = true;
                animationController.forward(
                  from: scrollCtr.offset / (maxVideoHeight - minVideoHeight),
                );
              }
              this.videoHeight = minVideoHeight;
            }
          }
        }
      } else {
        if (scrollCtr.offset != 0) {
          isExpanding = true;
          animationController.forward(from: 1 - scrollCtr.offset / videoHeight);
        }
      }
    } catch (_) {}
  }

  final isLoginVideo = Accounts.get(AccountType.video).isLogin;

  late final watchProgress = GStorage.watchProgress;
  void cacheLocalProgress() {
    if (plPlayerController.playerStatus.isCompleted) {
      watchProgress.put(cid.value.toString(), entry.totalTimeMilli);
    } else if (playedTime case final playedTime?) {
      watchProgress.put(cid.value.toString(), playedTime.inMilliseconds);
    }
  }

  void _initLocalSkipIfNeeded() {
    if (plPlayerController.enableBlock) {
      resetBlock();
      if (entry.segments case final list? when list.isNotEmpty) {
        handleSBData(list);
      }
    }
  }

  void initFileSource(BiliDownloadEntryInfo entry) {
    this.entry = entry;
    // block
    _initLocalSkipIfNeeded();
    // viewPoint
    if (plPlayerController.showViewPoints) {
      final viewPoints = entry.viewPoints;
      if (viewPoints != null && viewPoints.isNotEmpty) {
        try {
          final duration = (entry.totalTimeMilli / 1000);
          viewPointList.value = viewPoints
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {
          if (kDebugMode) rethrow;
        }
      }
    }
    // subtitle
    final subtitles = entry.subtitles;
    if (subtitles != null && subtitles.isNotEmpty) {
      this.subtitles.assignAll(subtitles);
      vttSubtitlesIndex.value = 0;
    }
    // volume
    volume = entry.volume;
    firstVideo = VideoItem(
      id: entry.preferedVideoQuality,
      quality: VideoQuality.fromCode(entry.preferedVideoQuality),
      width: entry.ep?.width ?? entry.pageData?.width ?? 1,
      height: entry.ep?.height ?? entry.pageData?.height ?? 1,
    );
    if (watchProgress.get(cid.value.toString()) case final int progress?) {
      if (progress >= entry.totalTimeMilli - 400) {
        defaultST = Duration.zero;
      } else {
        defaultST = Duration(milliseconds: progress);
      }
    } else {
      defaultST = Duration.zero;
    }
    data = PlayUrlModel(timeLength: entry.totalTimeMilli);
    _setVideoHeight();
  }

  @override
  void onInit() {
    super.onInit();
    args = Get.arguments;
    videoType = args['videoType'];
    if (videoType == VideoType.pgc) {
      if (!isLoginVideo) {
        _actualVideoType = VideoType.ugc;
      }
    }

    bvid = args['bvid'];
    aid = args['aid'];
    cid = RxInt(args['cid']);
    epId = args['epId'];
    seasonId = args['seasonId'];
    pgcType = args['pgcType'];
    heroTag = args['heroTag'];
    cover = RxString(args['cover'] ?? '');
    isVertical = RxBool(args['isVertical'] ?? false);

    sourceType = args['sourceType'] ?? SourceType.normal;
    isFileSource = sourceType == SourceType.file;
    isPlayAll = sourceType != SourceType.normal && !isFileSource;
    if (isFileSource) {
      initFileSource(args['entry']);
    } else if (isPlayAll) {
      watchLaterTitle = args['favTitle'];
      _mediaDesc = args['desc'];
      getMediaList();
    }

    tabCtr = TabController(
      length: 2,
      vsync: this,
      initialIndex: Pref.defaultShowComment || args.containsKey(rootRpIdKey)
          ? 1
          : 0,
    );

    // ===== 新增：如果是从“稍后再看”进入，自动开启 60 分钟定时关闭 =====
    if (sourceType == SourceType.watchLater) {
      // 源码里接收的是 int 分钟数，直接传 60 即可
      shutdownTimerService.startTimer(60); 
    }
    // ===== 尝试自动加载上次记忆的本地字幕 =====
    _silentTranslate = true;
    _autoLoadLocalSubtitle().whenComplete(() => _silentTranslate = false);
  }

  // ===== 新增：获取实际生效的播放模式 =====
  PlayRepeat get effectivePlayRepeat {
    final repeat = Pref.playRepeat;
    if (repeat == PlayRepeat.custom) {
      if (sourceType == SourceType.watchLater) {
        return PlayRepeat.listOrder; // 稍后再看，顺序播放
      } else {
        return PlayRepeat.pause; // 其他来源，播完暂停
      }
    }
    return repeat;
  }

  /// 记忆并自动加载用户手动选择的本地字幕
  Future<void> _autoLoadLocalSubtitle() async {
    final path = GStorage.localCache.get('local_sub_path_${cid.value}') as String?;
    if (path != null && path.isNotEmpty) {
      final file = File(path);
      if (file.existsSync()) {
        // 延迟等待播放器初始化
        await Future.delayed(const Duration(milliseconds: 800));
        if (isClosed) return;
        
        final fileName = path.split(Platform.pathSeparator).last;
        // 直接调用底层的加载解析方法，获取字幕数据
        final data = await loadFileSubtitle(path: path, fileName: fileName);
        
        if (data != null) {
          // 直接将解析好的数据注入播放器，不需要走 subtitles 列表
          String subUri = data.id;
          if (data.isData) {
            subUri = 'memory://$subUri';
          }
          await plPlayerController.videoPlayerController?.setSubtitleTrack(
            SubtitleTrack(subUri, fileName, '本地字幕', uri: true),
          );
          // 给一个虚拟的索引标记，防止 UI 崩溃
          vttSubtitlesIndex.value = -2;
        }
      } else {
        // 如果文件被删了，清理无效缓存
        GStorage.localCache.delete('local_sub_path_${cid.value}');
      }
    }
  }

  Future<void> getMediaList({
    bool isReverse = false,
    bool isLoadPrevious = false,
  }) async {
    final count = args['count'];
    if (!isReverse && count != null && mediaList.length >= count) {
      return;
    }
    final res = await UserHttp.getMediaList(
      type: args['mediaType'] ?? sourceType.mediaType,
      bizId: args['mediaId'] ?? -1,
      ps: 20,
      direction: isLoadPrevious ? true : false,
      oid: isReverse
          ? null
          : mediaList.isEmpty
          ? args['isContinuePlaying'] == true
                ? args['oid']
                : null
          : isLoadPrevious
          ? mediaList.first.aid
          : mediaList.last.aid,
      otype: isReverse
          ? null
          : mediaList.isEmpty
          ? null
          : isLoadPrevious
          ? mediaList.first.type
          : mediaList.last.type,
      desc: _mediaDesc,
      sortField: args['sortField'] ?? 1,
      withCurrent: mediaList.isEmpty && args['isContinuePlaying'] == true
          ? true
          : false,
    );
    if (res case Success(:final response)) {
      if (response.mediaList.isNotEmpty) {
        if (isReverse) {
          mediaList.value = response.mediaList;
          for (final item in mediaList) {
            if (item.cid != null) {
              try {
                ugcIntroCtr.onChangeEpisode(item);
              } catch (_) {}
              break;
            }
          }
        } else if (isLoadPrevious) {
          mediaList.insertAll(0, response.mediaList);
        } else {
          mediaList.addAll(response.mediaList);
        }
      }
    } else {
      res.toast();
    }
  }

  void showMediaListPanel(BuildContext context) {
    if (mediaList.isNotEmpty) {
      Widget panel() => MediaListPanel(
        mediaList: mediaList,
        onChangeEpisode: (episode) {
          try {
            ugcIntroCtr.onChangeEpisode(episode);
          } catch (_) {}
        },
        panelTitle: watchLaterTitle,
        bvid: bvid,
        count: args['count'],
        loadMoreMedia: getMediaList,
        desc: _mediaDesc,
        onReverse: () {
          _mediaDesc = !_mediaDesc;
          getMediaList(isReverse: true);
        },
        loadPrevious: args['isContinuePlaying'] == true
            ? () => getMediaList(isLoadPrevious: true)
            : null,
        onDelete:
            sourceType == SourceType.watchLater ||
                (sourceType == SourceType.fav && args['isOwner'] == true)
            ? (item, index) async {
                if (sourceType == SourceType.watchLater) {
                  final res = await UserHttp.toViewDel(aids: item.aid!);
                  if (res.isSuccess) {
                    mediaList.removeAt(index);
                  }
                } else {
                  final res = await FavHttp.favVideo(
                    resources: '${item.aid}:${item.type}',
                    delIds: '${args['mediaId']}',
                  );
                  if (res.isSuccess) {
                    mediaList.removeAt(index);
                    SmartDialog.showToast('取消收藏');
                  } else {
                    res.toast();
                  }
                }
              }
            : null,
      );
      if (plPlayerController.isFullScreen.value || showVideoSheet) {
        PageUtils.showVideoBottomSheet(
          context,
          child: plPlayerController.darkVideoPage
              ? Theme(data: ThemeUtils.darkTheme, child: panel())
              : panel(),
        );
      } else {
        childKey.currentState?.showBottomSheet(
          constraints: const BoxConstraints(),
          (context) => panel(),
        );
      }
    } else {
      getMediaList();
    }
  }

  bool isPortrait = true;

  bool get horizontalScreen => plPlayerController.horizontalScreen;

  bool get showVideoSheet =>
      (!horizontalScreen && !isPortrait) || plPlayerController.isDesktopPip;

  @override
  late final RxString videoLabel = ''.obs;
  @override
  int? get timeLength {
    // 视频信息（playurl）可能还没返回，此时不能直接读 data，否则会抛 LateInitializationError，
    // 导致比视频信息先返回的空降片段算不出进度条区间。
    try {
      return data.timeLength;
    } catch (_) {
      return null;
    }
  }
  @override
  BlockConfigMixin get blockConfig => plPlayerController;
  @override
  Player? get player => plPlayerController.videoPlayerController;
  @override
  bool get isFullScreen => plPlayerController.isFullScreen.value;
  @override
  bool get autoPlay => _autoPlay.value;
  set autoPlay(bool value) => _autoPlay.value = value;
  @override
  bool get preInitPlayer => plPlayerController.preInitPlayer;
  @override
  int get currPosInMilliseconds =>
      defaultST?.inMilliseconds ?? plPlayerController.positionInMilliseconds;
  @override
  Future<void> seekTo(Duration duration) => plPlayerController.seekTo(duration);

  @override
  Widget buildItem(Object item, Animation<double> animation) {
    final theme = ThemeUtils.theme;
    return Align(
      alignment: Alignment.centerLeft,
      child: SlideTransition(
        position: animation.drive(
          Tween<Offset>(
            begin: const Offset(-1.0, 0.0),
            end: Offset.zero,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: GestureDetector(
            onHorizontalDragUpdate: (DragUpdateDetails details) {
              if (details.delta.dx < 0) {
                onRemoveItem(listData.indexOf(item), item);
              }
            },
            child: SearchText(
              bgColor: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.8,
              ),
              textColor: theme.colorScheme.onSecondaryContainer,
              padding: const .symmetric(horizontal: 8, vertical: 4),
              fontSize: 14,
              text: item is SegmentModel
                  ? '跳过: ${item.segmentType.shortTitle}'
                  : '上次看到第${(item as int) + 1}P，点击跳转',
              onTap: (_) {
                if (item is int) {
                  try {
                    final part = ugcIntroCtr.videoDetail.value.pages![item];
                    ugcIntroCtr.onChangeEpisode(part);
                    SmartDialog.showToast('已跳至第${item + 1}P');
                  } catch (e) {
                    if (kDebugMode) debugPrint('$e');
                    SmartDialog.showToast('跳转失败');
                  }
                  onRemoveItem(listData.indexOf(item), item);
                } else if (item is SegmentModel) {
                  onSkip(item);
                  onRemoveItem(listData.indexOf(item), item);
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  ({int mode, int fontSize, Color color})? dmConfig;
  String? savedDanmaku;

  /// 发送弹幕
  Future<void> showShootDanmakuSheet() async {
    if (plPlayerController.dmState.contains(cid.value)) {
      SmartDialog.showToast('UP主已关闭弹幕');
      return;
    }
    final isPlaying =
        _autoPlay.value && plPlayerController.playerStatus.isPlaying;
    if (isPlaying) {
      await plPlayerController.pause();
    }
    await Get.key.currentState!.push(
      PublishRoute(
        pageBuilder: (buildContext, animation, secondaryAnimation) {
          final child = SendDanmakuPanel(
            cid: cid.value,
            bvid: bvid,
            progress: plPlayerController.positionInMilliseconds,
            initialValue: savedDanmaku,
            onSave: (danmaku) => savedDanmaku = danmaku,
            onSuccess: (danmakuModel) {
              savedDanmaku = null;
              plPlayerController.danmakuController?.addDanmaku(danmakuModel);
            },
            dmConfig: dmConfig,
            onSaveDmConfig: (dmConfig) => this.dmConfig = dmConfig,
          );
          if (plPlayerController.darkVideoPage) {
            return Theme(data: ThemeUtils.darkTheme, child: child);
          }
          return child;
        },
      ),
    );
    if (isPlaying) {
      plPlayerController.play();
    }
  }

  VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {
    /// 根据currentVideoQa和currentDecodeFormats 重新设置videoUrl
    final videoList = data.dash!.video!.where((i) => i.id == qa).toList();

    final currentCodes = currentDecodeFormats.codes;
    VideoItem? bestVideo;
    int bestIndex = preferCodecs.length;
    for (final video in videoList) {
      final codecs = video.codecs!;
      if (currentCodes.any(codecs.startsWith)) {
        return video;
      }
      for (int i = 0; i < bestIndex; i++) {
        if (preferCodecs[i].codes.any(codecs.startsWith)) {
          bestIndex = i;
          bestVideo = video;
          break;
        }
      }
    }

    if (setCodecs) {
      if (bestIndex < preferCodecs.length) {
        currentDecodeFormats = preferCodecs[bestIndex];
      } else {
        currentDecodeFormats = VideoDecodeFormatType.fromString(
          videoList.first.codecs!,
        );
      }
    }

    return bestVideo ?? videoList.first;
  }

  /// 更新画质、音质
  void updatePlayer() {
    final currentVideoQa = this.currentVideoQa.value;
    if (currentVideoQa == null) return;
    _autoPlay.value = true;
    playedTime = plPlayerController.videoPlayerController?.state.position;
    plPlayerController
      ..isBuffering.value = false
      ..buffered.value = 0;

    firstVideo = findVideoByQa(currentVideoQa.code, setCodecs: true);
    videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

    /// 根据currentAudioQa 重新设置audioUrl
    if (currentAudioQa != null) {
      final firstAudio = data.dash!.audio!.firstWhere(
        (i) => i.id == currentAudioQa!.code,
        orElse: () => data.dash!.audio!.first,
      );
      audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
    }

    playerInit();
  }

  Future<void>? initPlayerIfNeeded(bool autoFullScreenFlag) {
    if (_autoPlay.value ||
        (plPlayerController.preInitPlayer && !plPlayerController.processing) &&
            (isFileSource
                ? true
                : videoPlayerKey.currentState?.mounted == true)) {
      return playerInit(
        autoFullScreenFlag: autoFullScreenFlag && _autoPlay.value,
      );
    }
    return null;
  }

  Future<void> playerInit({
    bool? autoplay,
    bool autoFullScreenFlag = false,
  }) async {
    Duration? seek = defaultST ?? playedTime;
    if (seek == .zero) seek = null;
    seek ??= getFirstSegment();
    await plPlayerController.setDataSource(
      isFileSource
          ? FileSource(
              dir: args['dirPath'],
              typeTag: entry.typeTag!,
              isMp4: entry.mediaType == 1,
              hasDashAudio: entry.hasDashAudio,
            )
          : NetworkSource(
              videoSource: videoUrl!,
              audioSource: audioUrl,
            ),
      seekTo: seek,
      duration: data.timeLength == null
          ? null
          : Duration(milliseconds: data.timeLength!),
      isVertical: isVertical.value,
      aid: aid,
      bvid: bvid,
      cid: cid.value,
      autoplay: autoplay ?? _autoPlay.value,
      epid: isUgc ? null : epId,
      seasonId: isUgc ? null : seasonId,
      pgcType: isUgc ? null : pgcType,
      videoType: videoType,
      onInit: () {
        videoState.value = true;
        setSubtitle(vttSubtitlesIndex.value);
      },
      width: firstVideo.width,
      height: firstVideo.height,
      volume: volume,
      autoFullScreenFlag: autoFullScreenFlag,
      rotate: _rotate,
    );

    if (isClosed) return;

    if (plPlayerController.enableBlock) {
      initSkip();
    }

    if (!isFileSource) {
      if (vttSubtitlesIndex.value == -1) {
        _queryPlayInfo();
      }

      if (plPlayerController.showDmChart && dmTrend.value == null) {
        _getDmTrend();
      }
    }

    defaultST = null;
  }

  bool isQuerying = false;

  final languages = Rxn<List<LanguageItem>>();
  final currLang = Rxn<String>();
  void setLanguage(String language) {
    if (currLang.value == language) return;
    if (!isLoginVideo) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    currLang.value = language;
    queryVideoUrl(fromReset: true);
  }

  Future<LoadingState<PlayUrlModel>> _getVideoUrl(int quality) {
    return VideoHttp.videoUrl(
      cid: cid.value,
      bvid: bvid,
      qn: quality,
      epid: epId,
      seasonId: seasonId,
      tryLook: plPlayerController.tryLook,
      videoType: _actualVideoType ?? videoType,
      language: currLang.value,
      voiceBalance: plPlayerController.enableAudioNormalization,
    );
  }

  Future<void> _supplementVideoQualities() async {
    final quality = data.missingVideoQualityBelowHighest;
    if (quality == -1) return;
    final result = await _getVideoUrl(quality);
    if (result case Success(:final response)) {
      data.dash!.video!.merge(response.dash?.video);
    }
  }

  Volume? volume;

  // 视频链接
  /// TODO: merge [DownloadHttp.getVideoUrl].
  Future<void> queryVideoUrl({
    bool fromReset = false,
    bool autoFullScreenFlag = false,
  }) async {
    if (isFileSource) {
      return initPlayerIfNeeded(autoFullScreenFlag);
    }
    if (isQuerying) {
      return;
    }
    isQuerying = true;
    try {
      await _queryVideoUrl(fromReset, autoFullScreenFlag);
    } finally {
      isQuerying = false;
    }
  }

  @pragma('vm:prefer-inline')
  Future<void> _queryVideoUrl(bool fromReset, bool autoFullScreenFlag) async {
    if (plPlayerController.enableSponsorBlock && isBlock && !fromReset) {
      querySponsorBlock(bvid: bvid, cid: cid.value);
    }
    if (PlatformUtils.isMobile || Platform.isLinux) {
      final isWiFi = await ConnectivityUtils.isWiFi;
      if (plPlayerController.cacheVideoQa == null) {
        plPlayerController
          ..cacheVideoQa = isWiFi
              ? Pref.defaultVideoQa
              : Pref.defaultVideoQaCellular
          ..cacheAudioQa = isWiFi
              ? Pref.defaultAudioQa
              : Pref.defaultAudioQaCellular;
      }
      preferCodecs = isWiFi ? Pref.preferCodecs : Pref.preferCodecsCellular;
    }

    final result = await _getVideoUrl(VideoQuality.hdrVivid.code);

    if (result case Success(:final response)) {
      data = response;
      if (data.dash != null) await _supplementVideoQualities();

      languages.value = data.language?.items;
      currLang.value = data.curLanguage;

      volume = data.volume;

      if (!fromReset) {
        final progress = args.remove('progress');
        if (progress != null) {
          defaultST = Duration(milliseconds: progress);
        } else {
          defaultST = Duration(milliseconds: data.lastPlayTime);
        }
      }

      if (!isUgc && !fromReset && plPlayerController.enablePgcSkip) {
        if (data.clipInfoList case final clipInfoList?) {
          resetBlock();
          handleSBData(clipInfoList);
        }
      }

      if (data.acceptDesc?.contains('试看') == true) {
        SmartDialog.showToast(
          '该视频为专属视频，仅提供试看',
          displayTime: const Duration(seconds: 3),
        );
      }
      final dash = data.dash;
      if (dash == null) {
        if (data.durl case final durl?) {
          // it will cause all files to be opened simultaneously
          if (durl.length > 1) {
            // TODO: refa
            final sb = StringBuffer('edl://!no_chapters;');
            for (var i in durl) {
              final video = VideoUtils.getCdnUrl(i.playUrls);
              sb.write('%${video.length}%$video,length=${i.length! / 1000};');
            }
            videoUrl = sb.toString();
          } else {
            videoUrl = VideoUtils.getCdnUrl(durl.single.playUrls);
          }

          audioUrl = '';

          // 实际为FLV/MP4格式，但已被淘汰，这里仅做兜底处理
          final videoQuality = VideoQuality.fromFormat(
            data.quality!,
            data.supportFormats,
          );
          firstVideo = VideoItem(
            id: data.quality!,
            baseUrl: videoUrl,
            codecs: 'avc1',
            quality: videoQuality,
          );
          _setVideoHeight();
          currentDecodeFormats = VideoDecodeFormatType.AVC;
          currentVideoQa.value = videoQuality;
          await initPlayerIfNeeded(autoFullScreenFlag);
          return;
        } else {
          SmartDialog.showToast('视频资源不存在');
          _autoPlay.value = false;
          videoState.value = false;
          if (plPlayerController.isFullScreen.value) {
            plPlayerController.triggerFullScreen(status: false);
          }
          return;
        }
      }

      final video = dash.video;
      if (video == null || video.isEmpty) {
        Utils.reportError(
          'null or empty dash video:\n'
          'bvid: $bvid, cid: $cid, seasonId: $seasonId, epId: $epId, '
          'videoType: $_actualVideoType',
        );
        return;
      }
      final cacheVideoQa = plPlayerController.cacheVideoQa!;
      final (
        int targetQuality,
        FormatItem targetFormat,
        VideoDecodeFormatType targetDecode,
        VideoItem targetVideo,
      ) = VideoUtils.findTargetVideo(
        video,
        cacheVideoQa,
        response.acceptQuality,
        response.supportFormats!,
        preferCodecs,
      );
      firstVideo = targetVideo;
      currentDecodeFormats = targetDecode;
      currentVideoQa.value = VideoQuality.fromCode(targetQuality);
      _setVideoHeight();
      videoUrl = VideoUtils.getCdnUrl(firstVideo.playUrls);

      AudioItem? firstAudio;
      final audioList = dash.audio;
      if (audioList != null && audioList.isNotEmpty) {
        firstAudio = VideoUtils.findTargetAudio(
          audioList,
          plPlayerController.cacheAudioQa,
        );
        audioUrl = VideoUtils.getCdnUrl(firstAudio.playUrls, isAudio: true);
        currentAudioQa = AudioQuality.fromCode(firstAudio.id);
      } else {
        audioUrl = '';
      }
      await initPlayerIfNeeded(autoFullScreenFlag);
    } else {
      _autoPlay.value = false;
      videoState.value = false;
      if (plPlayerController.isFullScreen.value) {
        plPlayerController.triggerFullScreen(status: false);
      }
      result.toast();
    }
  }

  late final List<PostSegmentModel> postList = <PostSegmentModel>[];
  void onBlock(BuildContext context) {
    if (postList.isEmpty) {
      postList.add(
        PostSegmentModel(
          segment: Pair(
            first: 0,
            second: plPlayerController.positionInMilliseconds / 1000,
          ),
          category: SegmentType.sponsor,
          actionType: ActionType.skip,
        ),
      );
    }
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = PostPanel(
        enableSlide: false,
        videoDetailController: this,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => PostPanel(
          videoDetailController: this,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  late final showVP = true.obs;
  late final viewPointList = <ViewPointSegment>[].obs;

  final RxList<Subtitle> subtitles = RxList<Subtitle>();
  final Map<int, SubtitleData> vttSubtitles = {};
  late final vttSubtitlesIndex = (-1).obs;
  /// 当前字幕里有多少句没翻出来（用于「继续翻译」入口）
  final RxInt subtitleMissingCount = 0.obs;
  /// 正在翻译 / 翻译失败，用于字幕设置里显示真实状态
  final RxBool subtitleTranslating = false.obs;
  final RxBool subtitleTranslateFailed = false.obs;

  /// 当前字幕已译句数 / 总句数，用于百分比与「翻译字幕（AI）」是否可选
  final RxInt subtitleTranslatedLines = 0.obs;
  final RxInt subtitleTotalLines = 0.obs;

  /// 正在跑的字幕翻译任务：弹窗与设置行都读它的进度，保证百分比一致
  SubtitleTranslateJob? _activeTranslateJob;

  void _bindTranslateJob(SubtitleTranslateJob job) {
    _activeTranslateJob = job;
    job.done.removeListener(_onActiveTranslateTick);
    job.done.addListener(_onActiveTranslateTick);
    _onActiveTranslateTick();
  }

  void _unbindTranslateJob(SubtitleTranslateJob job) {
    job.done.removeListener(_onActiveTranslateTick);
    if (identical(_activeTranslateJob, job)) {
      _activeTranslateJob = null;
    }
  }

  void _onActiveTranslateTick() {
    final job = _activeTranslateJob;
    if (job == null) return;
    subtitleTotalLines.value = job.totalLines;
    subtitleTranslatedLines.value =
        job.done.value.clamp(0, job.totalLines).toInt();
  }

  /// 已译百分比 0~100（与弹窗同一口径：向下取整）
  int get subtitleTranslatedPercent {
    final total = subtitleTotalLines.value;
    if (total <= 0) return 0;
    final v = (subtitleTranslatedLines.value / total * 100).floor();
    return v.clamp(0, 100).toInt();
  }

  /// 还没译的百分比 0~100
  int get subtitleUntranslatedPercent =>
      subtitleTotalLines.value <= 0 ? 100 : 100 - subtitleTranslatedPercent;

  /// 这条字幕有没有已经译好的内容（完全没有就不给「翻译字幕（AI）」选项）
  bool get subtitleTranslateAvailable {
    if (subtitleTranslating.value || _subTranslateSessionOn) return true;
    if (subtitleTranslatedLines.value > 0) return true;
    for (final e in subtitles) {
      if (e.lan.startsWith('ai') || e.lan.contains('zh')) continue;
      final url = e.subtitleUrl;
      if (url == null || url.isEmpty) continue;
      if (SubtitleTranslator.readVttCache(url) != null) return true;
      final ratio = SubtitleTranslator.readRatio(url);
      if (ratio != null && ratio.done > 0) return true;
    }
    return false;
  }

  /// 自动加载字幕时静默翻译，不弹进度框（避免一进视频就被弹层挡住）
  bool _silentTranslate = false;

  /// 本视频本次播放的翻译开关：进视频恒为关，手动打开只在当前页面有效
  bool _subTranslateSessionOn = false;

  bool get subtitleTranslateOn =>
      SubtitleTranslator.configured && _subTranslateSessionOn;

  /// 切换本视频的字幕翻译开关，并立即重新加载当前字幕
  Future<void> setSubtitleTranslateEnabled(bool value) async {
    _subTranslateSessionOn = value;
    if (!value) {
      subtitleMissingCount.value = 0;
      subtitleTranslateFailed.value = false;
    }
    // 开启时如果当前没播字幕或播的是中文/中文轨，自动挑一条能翻的外语原字幕
    if (value && subtitles.isNotEmpty) {
      final cur = vttSubtitlesIndex.value;
      var curTranslatable = false;
      if (cur > 0 && cur <= subtitles.length) {
        final lan = subtitles[cur - 1].lan;
        curTranslatable = !lan.startsWith('ai') && !lan.contains('zh');
      }
      if (!curTranslatable) {
        final i = subtitles.indexWhere(
          (e) => !e.lan.startsWith('ai') && !e.lan.contains('zh'),
        );
        if (i != -1) {
          vttSubtitles.clear();
          await setSubtitle(i + 1);
          return;
        }
      }
    }
    await refreshSubtitleTranslation();
  }

  /// 播放页字幕三态选择：0 关闭；-1 原字幕；-2 翻译字幕（AI）
  Future<void> selectSubtitleMode(int mode) async {
    if (mode == 0) {
      await setSubtitle(0);
      return;
    }
    final translating = mode == -2;
    if (translating && !SubtitleTranslator.configured) {
      SmartDialog.showToast('请先在「播放设置 → 字幕翻译设置」填写密钥');
      return;
    }
    if (vttSubtitlesIndex.value == -2) {
      // 当前是手动加载的本地字幕，切换翻译状态后重新处理
      if (subtitleTranslateOn != translating) {
        _subTranslateSessionOn = translating;
      }
      vttSubtitles.clear();
      await _autoLoadLocalSubtitle();
      return;
    }
    int idx;
    if (translating) {
      // 只翻非 AI 的外语原字幕；没有原字幕就不翻，不提示
      idx = subtitles.indexWhere(
        (e) => !e.lan.startsWith('ai') && !e.lan.contains('zh'),
      );
      if (idx == -1) return;
    } else {
      idx = subtitles.indexWhere((e) => !e.lan.startsWith('ai'));
      if (idx == -1) idx = 0;
    }
    if (subtitleTranslateOn != translating) {
      _subTranslateSessionOn = translating;
    }
    // 已经翻过一部分：先告诉用户进度，缺的部分照旧显示原文
    if (translating) {
      final sub = subtitles[idx];
      final url = sub.subtitleUrl;
      final ratio = url == null || url.isEmpty
          ? null
          : SubtitleTranslator.readRatio(url);
      final done = ratio?.done ?? subtitleTranslatedLines.value;
      final total = ratio?.total ?? subtitleTotalLines.value;
      if (total > 0 && done > 0 && done < total) {
        SubtitleTranslateOverlay.showInfo(
          '已翻译 ${(done / total * 100).round()}%，缺少的部分先显示原文',
        );
      }
    }
    // 清掉内存里的旧字幕（可能是另一种语言或未翻译版本）
    vttSubtitles.clear();
    await setSubtitle(idx + 1);
  }

  /// 继续翻译当前字幕里没翻出来的句子（已译句直接复用，只补缺失）
  Future<void> retrySubtitleTranslate() async {
    dismissSubtitleTranslateDialog();
    // 从设置行点「继续翻译」时开关可能还是关的，先把它打开
    _subTranslateSessionOn = true;
    subtitleTranslateFailed.value = false;
    final index = vttSubtitlesIndex.value;
    if (index == 0) return;
    if (index == -2) {
      vttSubtitles.clear();
      await _autoLoadLocalSubtitle();
      return;
    }
    if (index > 0) {
      vttSubtitles.remove(index - 1);
      await setSubtitle(index);
    }
  }
  
  Future<SubtitleData?> loadFileSubtitle({
    required String path,
    required String fileName,
  }) async {
    // 只要手动调用了加载本地字幕，就存入缓存，记住这个 cid 对应的路径
    GStorage.localCache.put('local_sub_path_${cid.value}', path);

    SubtitleData? data;
    final length = subtitles.length;
    if (SubtitleUtils.isJson(fileName)) {
      // 译过的同一份文件直接读缓存（键含大小与修改时间）
      final cacheId = _localSubCacheId(path);
      if (subtitleTranslateOn) {
        final cachedVtt = SubtitleTranslator.readVttCache(cacheId);
        if (cachedVtt != null) {
          data = (isData: true, id: cachedVtt);
          vttSubtitles[length] = data;
          return data;
        }
      }

      final file = File(path);
      final stream = file.openRead().transform(utf8.decoder);
      final buffer = StringBuffer();
      await for (final chunk in stream) {
        if (isClosed) return null;
        buffer.write(chunk);
      }
      if (isClosed) return null;
      final decoded = jsonDecode(buffer.toString());
      final body = decoded is Map ? decoded['body'] : null;
      if (body is! List) return null;

      // 外语字幕文件先翻成中文再转 vtt
      final translated = await _translateSubtitleItems(cacheId, body);
      if (isClosed) return null;
      final vtt = await compute<List, String>(
        SubtitleUtils.json2Vtt,
        translated ?? body,
      );
      if (isClosed) return null;
      data = (isData: true, id: vtt);
      vttSubtitles[length] = data;
    } else {
      // srt / vtt / ass：能译就译，译不了或不需要翻译就走原文件
      final vtt = await _translateTextSubtitleFile(
        path,
        _subtitleExtOf(fileName),
      );
      if (isClosed) return null;
      data = vtt != null ? (isData: true, id: vtt) : (isData: false, id: path);
      vttSubtitles[length] = data;
    }
    return data;
  }

  static String _subtitleExtOf(String fileName) {
    final i = fileName.lastIndexOf('.');
    return i == -1 ? '' : fileName.substring(i).toLowerCase();
  }

  /// 本地字幕缓存 id：路径 + 大小 + 修改时间，文件换了自动失效
  static String _localSubCacheId(String path) {
    try {
      final stat = File(path).statSync();
      return 'local://$path?${stat.size}-${stat.modified.millisecondsSinceEpoch}';
    } catch (_) {
      return 'local://$path';
    }
  }

  static bool _primaryBlockedToastShown = false;

  /// 主通道额度用尽时只提示一次，避免每段字幕都弹
  static void _toastPrimaryBlockedOnce() {
    if (!SubtitleTranslator.primaryBlocked || _primaryBlockedToastShown) return;
    _primaryBlockedToastShown = true;
    SmartDialog.showToast('主通道额度已用尽，本次改用备用通道');
  }

  /// 翻译 json 字幕条目；未开翻译或内容已是中文时返回 null
  Future<List?> _translateSubtitleItems(String cacheId, List body) async {
    if (!subtitleTranslateOn || body.isEmpty) return null;
    final sources = <String>[
      for (final e in body) e is Map ? '${e['content'] ?? ''}' : '',
    ];
    if (!SubtitleTranslator.needTranslate(sources)) return null;

    final quiet = SubtitleTranslator.isFullyCached(body);
    final showProgress = !quiet && !_silentTranslate;
    final job = SubtitleTranslateJob(body.length);
    _bindTranslateJob(job);
    subtitleTranslating.value = true;
    subtitleTranslateFailed.value = false;
    if (showProgress) showSubtitleTranslateDialog(job);
    List<Map<String, dynamic>>? out;
    var missing = -1;
    var cancelled = false;
    try {
      final res = await SubtitleTranslator.translate(body, job: job);
      cancelled = res?.cancelled ?? false;
      out = res?.items;
      missing = res?.missing ?? -1;
    } catch (_) {
      out = null;
    } finally {
      subtitleTranslating.value = false;
      _unbindTranslateJob(job);
      if (showProgress) dismissSubtitleTranslateDialog(job);
    }
    _toastPrimaryBlockedOnce();
    if (cancelled) {
      // 取消只停任务，不当作完成：已译句数保留，剩下的算缺句
      final total = body.length;
      final done = job.done.value.clamp(0, total).toInt();
      subtitleTotalLines.value = total;
      subtitleTranslatedLines.value = done;
      subtitleMissingCount.value = total - done;
      subtitleTranslateFailed.value = false;
      await SubtitleTranslator.saveRatio(cacheId, done, total);
      SmartDialog.showToast('已取消字幕翻译，可点继续翻译');
      return null;
    }
    if (out == null) {
      SmartDialog.showToast('字幕翻译失败，已使用原文');
      return null;
    }
    if (!quiet) {
      SmartDialog.showToast(missing == 0 ? '字幕已翻译' : '部分字幕未翻译，已用原文代替');
    }
    subtitleMissingCount.value = missing > 0 ? missing : 0;
    if (out.isNotEmpty) {
      subtitleTotalLines.value = out.length;
      subtitleTranslatedLines.value = missing > 0 ? out.length - missing : out.length;
      await SubtitleTranslator.saveRatio(
        cacheId,
        subtitleTranslatedLines.value,
        out.length,
      );
    }
    if (missing == 0) {
      try {
        final vtt = await compute<List, String>(SubtitleUtils.json2Vtt, out);
        await SubtitleTranslator.writeVttCache(cacheId, vtt);
      } catch (_) {}
    }
    return out;
  }

  /// 翻译 srt / vtt / ass 字幕文件，返回中文 vtt；不适用时返回 null
  Future<String?> _translateTextSubtitleFile(String path, String ext) async {
    if (!subtitleTranslateOn || ext.isEmpty) return null;
    final cacheId = _localSubCacheId(path);
    final cached = SubtitleTranslator.readVttCache(cacheId);
    if (cached != null) return cached;

    String text;
    try {
      text = await File(path).readAsString();
    } catch (_) {
      return null;
    }
    if (isClosed) return null;
    final items = await compute<Map<String, String>, List<Map<String, dynamic>>?>(
      _parseSubtitleTextTask,
      {'text': text, 'ext': ext},
    );
    if (items == null || items.isEmpty) return null;
    if (!SubtitleTranslator.needTranslate(
      [for (final e in items) '${e['content']}'],
    )) {
      return null;
    }

    final quiet = SubtitleTranslator.isFullyCached(items);
    final showProgress = !quiet && !_silentTranslate;
    final job = SubtitleTranslateJob(items.length);
    _bindTranslateJob(job);
    subtitleTranslating.value = true;
    subtitleTranslateFailed.value = false;
    if (showProgress) showSubtitleTranslateDialog(job);
    List<Map<String, dynamic>>? translated;
    var missing = -1;
    var cancelled = false;
    try {
      final res = await SubtitleTranslator.translate(items, job: job);
      cancelled = res?.cancelled ?? false;
      translated = res?.items;
      missing = res?.missing ?? -1;
    } catch (_) {
      translated = null;
    } finally {
      subtitleTranslating.value = false;
      _unbindTranslateJob(job);
      if (showProgress) dismissSubtitleTranslateDialog(job);
    }
    _toastPrimaryBlockedOnce();
    if (cancelled) {
      final total = items.length;
      final done = job.done.value.clamp(0, total).toInt();
      subtitleTotalLines.value = total;
      subtitleTranslatedLines.value = done;
      subtitleMissingCount.value = total - done;
      subtitleTranslateFailed.value = false;
      await SubtitleTranslator.saveRatio(cacheId, done, total);
      SmartDialog.showToast('已取消字幕翻译，可点继续翻译');
      return null;
    }
    if (translated == null) {
      SmartDialog.showToast('字幕翻译失败，已使用原文');
      return null;
    }
    final vtt = await compute<List, String>(
      SubtitleUtils.json2Vtt,
      translated,
    );
    if (!quiet) {
      SmartDialog.showToast(
        missing == 0 ? '字幕已翻译' : '部分字幕未翻译，已用原文代替',
      );
    }
    if (missing == 0) {
      await SubtitleTranslator.writeVttCache(cacheId, vtt);
    }
    subtitleTotalLines.value = translated.length;
    subtitleTranslatedLines.value =
        missing > 0 ? translated.length - missing : translated.length;
    await SubtitleTranslator.saveRatio(
      cacheId,
      subtitleTranslatedLines.value,
      translated.length,
    );
    subtitleMissingCount.value = missing > 0 ? missing : 0;
    return vtt;
  }

  static List<Map<String, dynamic>>? _parseSubtitleTextTask(
    Map<String, String> args,
  ) => SubtitleUtils.parseText(args['text'] ?? '', args['ext'] ?? '');

  // 设定字幕轨道
  Future<void> setSubtitle(int index) async {
    subtitleMissingCount.value = 0;
    subtitleTranslateFailed.value = false;
    subtitleTranslating.value = false;
    subtitleTranslatedLines.value = 0;
    subtitleTotalLines.value = 0;
    if (index <= 0) {
      await plPlayerController.videoPlayerController?.setSubtitleTrack(.no());
      vttSubtitlesIndex.value = index;
      return;
    }

    var subtitle = vttSubtitles[index - 1];
    if (subtitle == null) {
      final rawSub = subtitles[index - 1];
      if (rawSub is LocalSubtitle) {
        subtitle = await loadFileSubtitle(
          path: rawSub.path,
          fileName: PathUtils.subtitleExt,
        );
      } else {
        final result = await _fetchRemoteSubtitleVtt(
          subtitles[index - 1],
          index: index,
        );
        if (!isClosed && result != null) {
          // 后台翻译可能已经先写了一版（含已译句子）：那份比原文新，别覆盖
          if (vttSubtitles[index - 1] == null) {
            vttSubtitles[index - 1] = (isData: true, id: result);
          }
          subtitle = vttSubtitles[index - 1];
        } else {
          return;
        }
      }
    } else {
      // 已经加载过：把上次记下的翻译比例恢复出来，状态行才不会误报未翻译
      final url = subtitles[index - 1].subtitleUrl;
      final ratio = url == null || url.isEmpty
          ? null
          : SubtitleTranslator.readRatio(url);
      if (ratio != null) {
        subtitleTranslatedLines.value = ratio.done;
        subtitleTotalLines.value = ratio.total;
      }
    }
    if (subtitle == null) return;
    await _setSub(index, subtitle);
  }

  /// 拉取远程字幕；外语字幕且开了字幕翻译时，先播原文，译文在后台补上
  Future<String?> _fetchRemoteSubtitleVtt(Subtitle rawSub, {int? index}) async {
    final url = rawSub.subtitleUrl;
    if (url == null || url.isEmpty) return null;

    final needTranslate =
        !rawSub.lan.contains('zh') &&
        !rawSub.lan.startsWith('ai') &&
        subtitleTranslateOn;
    if (!needTranslate) return VideoHttp.getSubtitles(url);

    // 译过一次就直接用本地缓存，不再联网重译
    // （缓存键已剔除 auth_key，重进视频 / 重开 App 都能命中）
    final cached = SubtitleTranslator.readVttCache(url);
    if (cached != null) {
      final ratio = SubtitleTranslator.readRatio(url);
      if (ratio != null) {
        subtitleTranslatedLines.value = ratio.done;
        subtitleTotalLines.value = ratio.total;
      }
      return cached;
    }

    final body = await VideoHttp.getSubtitleBody(url);
    if (isClosed) return null;
    if (body == null || body.isEmpty) return VideoHttp.getSubtitles(url);

    // 记下已经译好的比例：缺句时先告知用户，缺的部分依旧显示原文
    final stats = SubtitleTranslator.cachedLineStats(body);
    subtitleTranslatedLines.value = stats.done;
    subtitleTotalLines.value = stats.total;
    if (stats.done > 0) {
      await SubtitleTranslator.saveRatio(url, stats.done, stats.total);
      if (stats.done < stats.total) {
        SubtitleTranslateOverlay.showInfo(
          '已翻译 ${(stats.done / stats.total * 100).round()}%，缺少的部分先显示原文',
        );
      }
    }

    // 原文先上屏，避免翻译期间一直没字幕；译好后原地替换
    if (index != null) {
      unawaited(_translateRemoteSubtitleInBackground(index, url, body));
    }
    try {
      return await compute<List, String>(SubtitleUtils.json2Vtt, body);
    } catch (_) {
      return VideoHttp.getSubtitles(url);
    }
  }

  /// 把翻译到一半的结果先写进字幕轨（没译的句子仍是原文）
  Future<void> _applyPartialSubtitle(
    int index,
    List<Map<String, dynamic>> items,
  ) async {
    if (isClosed || items.isEmpty) return;
    String vtt;
    try {
      vtt = await compute<List, String>(SubtitleUtils.json2Vtt, items);
    } catch (_) {
      return;
    }
    if (isClosed) return;
    final data = (isData: true, id: vtt);
    // 先存下来：刚进页面时字幕轨可能还没切到这一条，直接丢掉会让
    // 已译好的段落一直显示原文（取消翻译反而才出来）。setSubtitle 会用最新一版
    vttSubtitles[index - 1] = data;
    if (vttSubtitlesIndex.value != index) return;
    await _setSub(index, data);
  }

  /// 后台翻译远程字幕，完成后只更新当前正在播的这条字幕
  Future<void> _translateRemoteSubtitleInBackground(
    int index,
    String url,
    List body,
  ) async {
    final quiet = SubtitleTranslator.isFullyCached(body);
    final showProgress = !quiet && !_silentTranslate;
    final job = SubtitleTranslateJob(body.length);
    if (showProgress) showSubtitleTranslateDialog(job);
    _bindTranslateJob(job);
    subtitleTranslating.value = true;
    subtitleTranslateFailed.value = false;
    List<Map<String, dynamic>>? items;
    var missing = -1;
    var cancelled = false;
    var resolvedMap = <String, String>{};
    var resolvedBoundary = 0;
    // 每译完一批就把当前结果刷到字幕轨：进度到 37% 时开头也真能看 37% 的译文
    // latest-wins：不丢快照，不并发写入，保证画面紧跟最新进度
    var applying = false;
    List<Map<String, dynamic>>? latest;
    void pump() {
      if (applying) return;
      final next = latest;
      if (next == null) return;
      latest = null;
      applying = true;
      unawaited(
        _applyPartialSubtitle(index, next).whenComplete(() {
          applying = false;
          pump();
        }),
      );
    }

    try {
      final res = await SubtitleTranslator.translate(
        body,
        job: job,
        onPartial: (partial) {
          if (isClosed) return;
          latest = partial;
          pump();
        },
      );
      cancelled = res?.cancelled ?? false;
      items = res?.items;
      missing = res?.missing ?? -1;
      resolvedMap = res?.resolved ?? resolvedMap;
      resolvedBoundary = res?.boundary ?? resolvedBoundary;
    } catch (_) {
      items = null;
    } finally {
      subtitleTranslating.value = false;
      _unbindTranslateJob(job);
      if (showProgress) dismissSubtitleTranslateDialog(job);
    }
    _toastPrimaryBlockedOnce();

    if (cancelled) {
      // 取消只停任务：保留已译比例，剩余计为缺句，重进/继续翻译可接着补
      final total = body.length;
      final done = job.done.value.clamp(0, total).toInt();
      subtitleTotalLines.value = total;
      subtitleTranslatedLines.value = done;
      subtitleMissingCount.value = total - done;
      subtitleTranslateFailed.value = false;
      await SubtitleTranslator.saveRatio(url, done, total);
      // 把字幕里的「加载中…」提示刷掉，只留已译部分（没切到这条也要存一份）
      if (!isClosed) {
        await _applyPartialSubtitle(
          index,
          SubtitleTranslator.buildItems(
            body,
            resolvedMap,
            resolvedBoundary,
            keepOriginal: Pref.subtitleTranslateMode == 0,
          ),
        );
      }
      if (!isClosed) {
        SmartDialog.showToast('已取消字幕翻译，可点继续翻译');
      }
      return;
    }
    if (isClosed) return;
    if (items == null || items.isEmpty) {
      subtitleTranslateFailed.value = true;
      if (!quiet) SmartDialog.showToast('字幕翻译失败，已使用原文');
      // 失败时同样清掉「加载中…」，免得一直挂着提示
      if (!isClosed) {
        await _applyPartialSubtitle(
          index,
          SubtitleTranslator.buildItems(
            body,
            resolvedMap,
            resolvedBoundary,
            keepOriginal: Pref.subtitleTranslateMode == 0,
          ),
        );
      }
      return;
    }

    String vtt;
    try {
      vtt = await compute<List, String>(SubtitleUtils.json2Vtt, items);
    } catch (_) {
      return;
    }
    if (isClosed) return;
    if (missing == 0) await SubtitleTranslator.writeVttCache(url, vtt);

    final total = body.length;
    final doneLines = missing > 0 ? total - missing : total;
    subtitleTotalLines.value = total;
    subtitleTranslatedLines.value = doneLines;
    await SubtitleTranslator.saveRatio(url, doneLines, total);

    // 用户可能已经切到别的字幕条：先把译好的存下来，当前是这一条才推给播放器
    final data = (isData: true, id: vtt);
    vttSubtitles[index - 1] = data;
    if (vttSubtitlesIndex.value != index) return;
    await _setSub(index, data);
    subtitleMissingCount.value = missing > 0 ? missing : 0;
    if (!quiet) {
      SmartDialog.showToast(missing == 0 ? '字幕已翻译' : '部分字幕未翻译，已用原文代替');
    }
  }

  /// 字幕翻译开关/模式变化后，重新加载当前字幕
  /// [clearCache] 为 true 时连已保存的译文一起清掉（手动要求重新翻译）
  Future<void> refreshSubtitleTranslation({bool clearCache = false}) async {
    final index = vttSubtitlesIndex.value;
    if (index == -2) {
      // 当前是手动加载的本地字幕，重新处理一遍
      final path =
          GStorage.localCache.get('local_sub_path_${cid.value}') as String?;
      if (path != null && path.isNotEmpty) {
        if (clearCache) {
          await SubtitleTranslator.clearVttCache(_localSubCacheId(path));
        }
        await _autoLoadLocalSubtitle();
      }
      return;
    }
    if (index <= 0) return;
    final sub = subtitles[index - 1];
    final url = sub.subtitleUrl;
    if (clearCache && url != null && url.isNotEmpty) {
      await SubtitleTranslator.clearVttCache(url);
    }
    vttSubtitles.clear();
    await setSubtitle(index);
  }

  Future<void> _setSub(int index, SubtitleData subtitle) async {
    final sub = subtitles[index - 1];

    String subUri = subtitle.id;
    if (subtitle.isData) {
      subUri = 'memory://$subUri';
    }
    await plPlayerController.videoPlayerController?.setSubtitleTrack(
      SubtitleTrack(subUri, sub.lanDoc, sub.lan, uri: true),
    );
    vttSubtitlesIndex.value = index;
  }

  // interactive video
  int? graphVersion;
  EdgeInfoData? steinEdgeInfo;
  late final RxBool showSteinEdgeInfo = false.obs;

  Future<void> getSteinEdgeInfo([int? edgeId]) async {
    steinEdgeInfo = null;
    try {
      final res = await Request().get(
        '/x/stein/edgeinfo_v2',
        queryParameters: {
          'bvid': bvid,
          'graph_version': graphVersion,
          'edge_id': ?edgeId,
        },
      );
      if (res.data['code'] == 0) {
        steinEdgeInfo = EdgeInfoData.fromJson(res.data['data']);
      } else {
        if (kDebugMode) {
          debugPrint('getSteinEdgeInfo error: ${res.data['message']}');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('getSteinEdgeInfo: $e');
    }
  }

  late bool continuePlayingPart = Pref.continuePlayingPart;

  Future<void> _queryPlayInfo() async {
    vttSubtitles.clear();
    vttSubtitlesIndex.value = 0;
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }
    final res = await VideoHttp.playInfo(
      bvid: bvid,
      cid: cid.value,
      seasonId: seasonId,
      epId: epId,
    );
    if (res case Success(:final response)) {
      // interactive video
      if (isUgc && graphVersion == null) {
        try {
          if (ugcIntroCtr.videoDetail.value.rights?.isSteinGate == 1) {
            graphVersion = response.interaction?.graphVersion;
            getSteinEdgeInfo();
          }
        } catch (e) {
          if (kDebugMode) debugPrint('handle stein: $e');
        }
      }

      if (isUgc && continuePlayingPart) {
        continuePlayingPart = false;
        final lastCid = response.lastPlayCid;
        if (lastCid != null && lastCid != 0 && lastCid != cid.value) {
          try {
            final pages = ugcIntroCtr.videoDetail.value.pages;
            if (pages != null && pages.length > 1) {
              final index = pages.indexWhere((item) => item.cid == lastCid);
              if (index != -1) {
                onAddItem(index);
              }
            }
          } catch (_) {}
        }
      }

      if (plPlayerController.showViewPoints &&
          response.viewPoints?.firstOrNull?.type == 2) {
        try {
          final duration = (data.timeLength! / 1000);
          viewPointList.value = response.viewPoints!
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {}
      }

      if (response.subtitle?.subtitles case final sub? when (sub.isNotEmpty)) {
        await _setSubtitle(sub);
      } else {
        // 播放接口没给字幕时，用弹幕视图接口兜底：B 站自动生成的 AI 字幕在这里
        await _fallbackDmViewSubtitle();
      }
    }
  }

  Future<void> _fallbackDmViewSubtitle() async {
    try {
      final res = await DmGrpc.dmView(aid, cid.value);
      if (isClosed) return;
      if (res case Success(:final response)) {
        final sub = DmGrpc.dmViewToSubtitle(response);
        if (sub != null && sub.isNotEmpty) {
          await _setSubtitle(sub);
        }
      } else if (!Accounts.main.isLogin) {
        res.toast();
      }
    } catch (_) {}
  }

  Future<void> _setSubtitle(List<Subtitle> sub) async {
    subtitles.value = sub;
    var idx = switch (Pref.subtitlePreferenceV2) {
      .off => 0,
      .on => 1,
      .withoutAi => sub.first.lan.startsWith('ai') ? 0 : 1,
      .auto =>
        !sub.first.lan.startsWith('ai') ||
                (PlatformUtils.isMobile &&
                    (await FlutterVolumeController.getVolume() ?? 0.0) <= 0.0)
            ? 1
            : 0,
    };
    // 开了字幕翻译但偏好是「不显示字幕」：自动挑一条能翻的外语原字幕
    if (idx == 0 && subtitleTranslateOn) {
      final i = sub.indexWhere(
        (e) => !e.lan.startsWith('ai') && !e.lan.contains('zh'),
      );
      if (i != -1) idx = i + 1;
    }
    _silentTranslate = true;
    try {
      await setSubtitle(idx);
    } finally {
      _silentTranslate = false;
    }
  }

  void updateMediaListHistory(int aid) {
    if (args['sortField'] != null) {
      VideoHttp.medialistHistory(
        desc: _mediaDesc ? 1 : 0,
        oid: aid,
        upperMid: args['mediaId'],
      );
    }
  }

  void makeHeartBeat() {
    if (plPlayerController.enableHeart &&
        !plPlayerController.playerStatus.isCompleted &&
        playedTime != null) {
      try {
        plPlayerController.makeHeartBeat(
          data.timeLength != null
              ? (data.timeLength! - playedTime!.inMilliseconds).abs() <= 1000
                    ? -1
                    : playedTime!.inSeconds
              : playedTime!.inSeconds,
          type: HeartBeatType.completed,
          isManual: true,
          aid: aid,
          bvid: bvid,
          cid: cid.value,
          epid: isUgc ? null : epId,
          seasonId: isUgc ? null : seasonId,
          pgcType: isUgc ? null : pgcType,
          videoType: videoType,
        );
      } catch (_) {}
    }
  }

  @override
  void onClose() {
    // 离开该视频就不再继续翻译，重进不会自动接着翻（已译句子都在逐句缓存里）
    _activeTranslateJob?.cancel();
    _activeTranslateJob = null;
    dismissSubtitleTranslateDialog();
    cid.close();
    if (isFileSource) {
      cacheLocalProgress();
    }
    introScrollCtr?.dispose();
    introScrollCtr = null;
    tabCtr.dispose();
    _scrollCtr?.dispose();
    animController
      ?..removeListener(_animListener)
      ..dispose();
    subtitles.clear();
    vttSubtitles.clear();
    super.onClose();
  }

  void onReset({bool isStein = false}) {
    if (isFileSource) {
      cacheLocalProgress();
    }

    playedTime = null;
    defaultST = null;
    videoUrl = null;
    audioUrl = null;

    // danmaku
    savedDanmaku = null;

    // subtitle
    subtitles.clear();
    vttSubtitlesIndex.value = -1;
    vttSubtitles.clear();

    // sponsor block
    if (blockConfig.enableBlock) {
      resetBlock();
    }

    // view point
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }

    // volume
    volume = null;

    if (!isFileSource) {
      // language
      languages.value = null;
      currLang.value = null;

      // dm trend
      if (plPlayerController.showDmChart) {
        dmTrend.value = null;
      }

      // interactive video
      if (!isStein) {
        graphVersion = null;
      }
      steinEdgeInfo = null;
      showSteinEdgeInfo.value = false;
    }
  }

  late final Rx<LoadingState<List<double>>?> dmTrend =
      Rx<LoadingState<List<double>>?>(null);
  late final RxBool showDmTrendChart = true.obs;

  Future<void> _getDmTrend() async {
    dmTrend.value = LoadingState<List<double>>.loading();
    try {
      final res = await Request().get(
        'https://bvc.bilivideo.com/pbp/data',
        queryParameters: {
          'aid': aid,
          'bvid': bvid,
          'cid': cid.value,
          'r': 'loader',
        },
        options: Options(
          headers: {
            'user-agent': BrowserUa.pc,
            'origin': 'https://www.bilibili.com',
            'referer': 'https://www.bilibili.com/video/$bvid',
          },
        ),
      );
      dynamic json;
      try {
        json = (res.data['modules'] as List).first['params']['data'];
      } catch (_) {
        json = res.data;
      }
      final data = PbpData.fromJson(json);
      final stepSec = data.stepSec ?? 0;
      if (stepSec != 0 && data.events?.eDefault?.isNotEmpty == true) {
        dmTrend.value = Success(data.events!.eDefault!);
        return;
      }
      dmTrend.value = const Error(null);
    } catch (e) {
      dmTrend.value = const Error(null);
      if (kDebugMode) debugPrint('_getDmTrend: $e');
    }
  }

  void showNoteList(BuildContext context) {
    String? title;
    try {
      title = ugcIntroCtr.videoDetail.value.title;
    } catch (_) {}
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = NoteListPage(
        oid: aid,
        enableSlide: false,
        heroTag: heroTag,
        isStein: graphVersion != null,
        title: title,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => NoteListPage(
          oid: aid,
          heroTag: heroTag,
          isStein: graphVersion != null,
          title: title,
        ),
      );
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  bool onSkipSegment() {
    try {
      if (plPlayerController.enableBlock) {
        if (listData.lastOrNull case final SegmentModel item) {
          onSkip(item);
          onRemoveItem(listData.indexOf(item), item);
          return true;
        }
      }
    } catch (e, s) {
      Utils.reportError(e, s);
    }
    return false;
  }

  void toAudioPage() {
    int? id;
    int? extraId;
    PlaylistSource from = PlaylistSource.UP_ARCHIVE;
    if (isPlayAll) {
      id = args['mediaId'];
      extraId = sourceType.extraId;
      from = sourceType.playlistSource!;
    } else if (isUgc) {
      try {
        id = ugcIntroCtr.videoDetail.value.ugcSeason?.id;
        if (id != null) {
          extraId = 8;
          from = PlaylistSource.MEDIA_LIST;
        }
      } catch (_) {}
    }
    AudioPage.toAudioPage(
      itemType: 1,
      id: id,
      oid: aid,
      subId: [cid.value],
      from: from,
      heroTag: _autoPlay.value ? heroTag : null,
      start: playedTime,
      audioUrl: audioUrl,
      extraId: extraId,
    );
  }

  Future<void> onDownload(BuildContext context) async {
    VideoDetailData? videoDetail;
    List<ugc.BaseEpisodeItem>? episodes;
    PgcInfoModel? pgcItem;
    if (isUgc) {
      try {
        videoDetail = ugcIntroCtr.videoDetail.value;
        if (videoDetail.ugcSeason?.sections case final sections?) {
          episodes = <ugc.BaseEpisodeItem>[];
          for (final i in sections) {
            if (i.episodes case final e?) {
              episodes.addAll(e);
            }
          }
        } else {
          episodes = videoDetail.pages;
        }
      } catch (e, s) {
        if (kDebugMode) {
          debugPrint('download ugc: $e\n\n$s');
        }
      }
    } else {
      try {
        pgcItem = pgcIntroCtr.pgcItem;
        episodes = pgcItem.episodes;
      } catch (e, s) {
        if (kDebugMode) {
          debugPrint('download pgc: $e\n\n$s');
        }
      }
    }
    if (episodes != null && episodes.isNotEmpty) {
      final downloadService = Get.find<DownloadService>();
      await downloadService.waitForInitialization;
      if (!context.mounted) {
        return;
      }
      final Set<int> cidSet = downloadService.downloadList
          .followedBy(downloadService.waitDownloadQueue)
          .map((e) => e.cid)
          .toSet();
      final targetCid = isUgc ? ugcIntroCtr.seasonCid ?? cid.value : cid.value;
      final index = episodes.indexWhere((e) => e.cid == targetCid);

      showModalBottomSheet(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: BoxConstraints(
          maxWidth: min(640, MediaQuery.shortestSideOf(context)),
        ),
        builder: (context) {
          final maxChildSize =
              PlatformUtils.isMobile && !MediaQuery.isPortraitOf(context)
              ? 1.0
              : 0.7;
          return DraggableScrollableSheet(
            snap: true,
            expand: false,
            minChildSize: 0,
            snapSizes: [maxChildSize],
            maxChildSize: maxChildSize,
            initialChildSize: maxChildSize,
            builder: (context, scrollController) => DownloadPanel(
              index: index,
              videoDetail: videoDetail,
              pgcItem: pgcItem,
              episodes: episodes!,
              scrollController: scrollController,
              videoDetailController: this,
              heroTag: heroTag,
              ugcIntroController: isUgc ? ugcIntroCtr : null,
              cidSet: cidSet,
            ),
          );
        },
      );
    }
  }

  void editPlayUrl() {
    String videoUrl = this.videoUrl ?? '';
    String audioUrl = this.audioUrl ?? '';
    Widget textField({
      required String label,
      required String initialValue,
      required ValueChanged<String> onChanged,
    }) => TextFormField(
      minLines: 1,
      maxLines: 3,
      onChanged: onChanged,
      initialValue: initialValue,
      decoration: InputDecoration(
        label: Text(label),
        border: const OutlineInputBorder(),
      ),
    );
    showDialog(
      context: Get.context!,
      builder: (context) => AlertDialog(
        constraints: Style.dialogFixedConstraints,
        title: const Text('播放地址'),
        content: Column(
          spacing: 20,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            textField(
              label: 'Video Url',
              initialValue: videoUrl,
              onChanged: (value) => videoUrl = value,
            ),
            textField(
              label: 'Audio Url',
              initialValue: audioUrl,
              onChanged: (value) => audioUrl = value,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Get.back();
              this.videoUrl = videoUrl;
              this.audioUrl = audioUrl;
              playerInit();
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> onCast() async {
    SmartDialog.showLoading();
    final res = await VideoHttp.tvPlayUrl(
      cid: cid.value,
      objectId: epId ?? aid,
      playurlType: epId != null ? 2 : 1,
      qn: currentVideoQa.value?.code,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      final first = response.durl?.firstOrNull;
      if (first == null || first.playUrls.isEmpty) {
        SmartDialog.showToast('不支持投屏');
        return;
      }
      final url = VideoUtils.getCdnUrl(first.playUrls);

      String? title;
      try {
        if (isUgc) {
          title = Get.find<UgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        } else {
          title = Get.find<PgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        }
      } catch (_) {}
      if (kDebugMode) {
        debugPrint(title);
      }
      Get.toNamed(
        '/dlna',
        parameters: {
          'url': url,
          'title': ?title,
        },
      );
    } else {
      res.toast();
    }
  }
}
