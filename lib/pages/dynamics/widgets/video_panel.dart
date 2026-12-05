// 视频or合集
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/pages/dynamics/widgets/sponsor_badge.dart';
import 'package:PiliPlus/common/widgets/svg/play_icon.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';

Widget videoSeasonWidget(
  BuildContext context, {
  required int floor,
  required ThemeData theme,
  required DynamicItemModel item,
  required bool isSave,
  required bool isDetail,
}) {
  // type archive  ugcSeason
  // archive 视频/显示发布人
  // ugcSeason 合集/不显示发布人

  DynamicArchiveModel? video = switch (item.type) {
    'DYNAMIC_TYPE_AV' => item.modules.moduleDynamic?.major?.archive,
    'DYNAMIC_TYPE_UGC_SEASON' => item.modules.moduleDynamic?.major?.ugcSeason,
    'DYNAMIC_TYPE_PGC' ||
    'DYNAMIC_TYPE_PGC_UNION' => item.modules.moduleDynamic?.major?.pgc,
    'DYNAMIC_TYPE_COURSES_SEASON' => item.modules.moduleDynamic?.major?.courses,
    _ => null,
  };

  if (video == null) {
    return const SizedBox.shrink();
  }

  EdgeInsets padding;
  if (floor == 1) {
    padding = const EdgeInsets.symmetric(horizontal: 12);
  } else {
    padding = EdgeInsets.zero;
  }

  // 桌面宽屏单列：视频卡改横排（封面 208，右侧标题/播放量），一屏能放下更多卡片
  final bool horizontal = !isDetail &&
      floor == 1 &&
      PlatformUtils.isDesktop &&
      !GlobalData().dynamicsWaterfallFlow;
  if (horizontal && video.cover != null) {
    final cover = video.cover!;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 208,
            child: AspectRatio(
              aspectRatio: Style.aspectRatio,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: NetworkImgLayer(
                      width: 208,
                      height: 208 / Style.aspectRatio,
                      src: cover,
                      quality: 40,
                    ),
                  ),
                  Positioned(
                    top: 6.0,
                    right: 6.0,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: 4,
                      children: [
                        if (video.badge?.text case final badge?)
                          PBadge(
                            text: badge,
                            isStack: false,
                            type: switch (badge) {
                              '充电专属' => PBadgeType.error,
                              _ => PBadgeType.primary,
                            },
                          ),
                        SponsorBadge(
                          bvid: switch (item.type) {
                            'DYNAMIC_TYPE_AV' ||
                            'DYNAMIC_TYPE_UGC_SEASON' => video.bvid,
                            _ => null,
                          },
                          isStack: false,
                        ),
                      ],
                    ),
                  ),
                  if (video.durationText case final durationText?)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: Colors.black45,
                          borderRadius: .all(.circular(4)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          child: Text(
                            durationText,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (video.title case final title?)
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      height: 1.45,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                if (video.stat case final stat?) ...[
                  const SizedBox(height: 6),
                  Text(
                    '${NumUtils.numFormat(stat.play)}播放 · ${NumUtils.numFormat(stat.danmu)}弹幕',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  return Padding(
    padding: padding,
    child: Column(
      spacing: 6,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (video.cover case final cover?)
          Stack(
            clipBehavior: Clip.none,
            children: [
              LayoutBuilder(
                builder: (context, constraints) => NetworkImgLayer(
                  width: constraints.maxWidth,
                  height: constraints.maxWidth / Style.aspectRatio,
                  src: cover,
                  quality: 40,
                ),
              ),
              // 👇 右上角标签：合集等 PBadge 在上，空降助手标签紧随其下
              Positioned(
                top: 8.0,
                right: 8.0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 4,
                  children: [
                    if (video.badge?.text case final badge?)
                      PBadge(
                        text: badge,
                        isStack: false,
                        type: switch (badge) {
                          '充电专属' => PBadgeType.error,
                          _ => PBadgeType.primary,
                        },
                      ),
                    SponsorBadge(
                      bvid: switch (item.type) {
                        'DYNAMIC_TYPE_AV' ||
                        'DYNAMIC_TYPE_UGC_SEASON' => video.bvid,
                        _ => null,
                      },
                      isStack: false,
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  height: 70,
                  alignment: Alignment.bottomLeft,
                  padding: const EdgeInsets.fromLTRB(10, 0, 8, 8),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black54,
                      ],
                    ),
                    borderRadius: .vertical(bottom: Style.imgRadius),
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: theme.textTheme.labelMedium!.fontSize,
                      color: Colors.white,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (video.durationText case final durationText?) ...[
                          DecoratedBox(
                            decoration: const BoxDecoration(
                              color: Colors.black45,
                              borderRadius: .all(.circular(4)),
                            ),
                            child: Text(' $durationText '),
                          ),
                          const SizedBox(width: 6),
                        ],
                        if (video.stat case final stat?) ...[
                          Text('${NumUtils.numFormat(stat.play)}播放'),
                          const SizedBox(width: 6),
                          Text('${NumUtils.numFormat(stat.danmu)}弹幕'),
                        ],
                        const Spacer(),
                        const PlayIcon(size: 50),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (video.title case final title?)
          Text(
            title,
            maxLines: isDetail ? null : 1,
            style: const TextStyle(fontWeight: FontWeight.bold),
            overflow: isDetail ? null : TextOverflow.ellipsis,
          ),
      ],
    ),
  );
}
