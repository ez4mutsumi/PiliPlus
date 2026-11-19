import 'package:PiliPlus/grpc/bilibili/app/playerunite/v1.pb.dart';
import 'package:PiliPlus/grpc/bilibili/playershared.pb.dart';
import 'package:PiliPlus/grpc/grpc_req.dart';
import 'package:PiliPlus/grpc/url.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/accounts/grpc_headers.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:fixnum/fixnum.dart';

/// 获取会员画质试看流。
///
/// 官方 App 的试看流由服务端下发完整 DASH 地址，只在响应中标记
/// `need_vip` 并由客户端限制播放时长/次数。这里直接取试看流并清除
/// 这些标记，供播放器按普通画质播放。
abstract final class PlayUrlGrpc {
  static const int _fnval = 4048;

  static Future<LoadingState<TrialStreams>> trialStreams({
    required Account account,
    required int cid,
    required int qn,
    int? aid,
    String? bvid,
    int? seasonId,
    int? epId,
    List<FormatItem>? supportFormats,
  }) async {
    final req = PlayViewUniteReq(
      vod: VideoVod(
        aid: Int64(aid ?? 0),
        cid: Int64(cid),
        qn: Int64(qn),
        fnver: 0,
        fnval: _fnval,
        fourk: true,
        // 强制 HTTPS：部分 CDN 节点的 HTTP 地址会被播放器/网络拒绝
        forceHost: 2,
        voiceBalance: Int64(0),
        isNeedTrial: true,
      ),
      spmid: 'united.player-video-detail.0.0',
      fromSpmid: '0.0.0.0',
      bvid: bvid ?? '',
      extraContent: <String, String>{
        if (seasonId != null) 'season_id': '$seasonId',
        if (epId != null) 'ep_id': '$epId',
      }.entries,
    );
    try {
      final res = await GrpcReq.request(
        GrpcUrl.playViewUnite,
        req,
        PlayViewUniteReply.fromBuffer,
        isolate: true,
        account: account,
        headers: GrpcHeaders.pink(account),
      );
      if (res case Success(:final response)) {
        final items = toVideoItems(response.vodInfo, supportFormats);
        return Success(
          TrialStreams(items, toAudioItems(response.vodInfo)),
        );
      }
      return Error(res.toString());
    } catch (e) {
      return Error(e.toString());
    }
  }

  /// 把试看响应中的音频流转换为播放器可用的 [AudioItem]。
  static List<AudioItem> toAudioItems(VodInfo vodInfo) {
    return [
      for (final audio in vodInfo.dashAudio)
        if (audio.baseUrl.isNotEmpty)
          AudioItem(
            id: audio.id,
            baseUrl: audio.baseUrl,
            backupUrl: audio.backupUrl.isEmpty
                ? null
                : audio.backupUrl.toList(),
            bandWidth: audio.bandwidth,
            codecid: audio.codecid,
            quality: AudioQuality.fromCode(audio.id).desc,
          ),
    ];
  }

  /// 把试看响应中的视频流转换为播放器可用的 [VideoItem]。
  ///
  /// 只保留 DASH 流；`need_vip` 会被清除并标记为 `vip_free`。
  static List<VideoItem> toVideoItems(
    VodInfo vodInfo,
    List<FormatItem>? supportFormats,
  ) {
    final qualities = supportFormats?.map((e) => e.quality).toSet();
    final formats = <int, FormatItem>{
      for (final format in supportFormats ?? const <FormatItem>[])
        if (format.quality != null) format.quality!: format,
    };
    final items = <VideoItem>[];

    void add(StreamInfo info, DashVideo video) {
      if (video.baseUrl.isEmpty) return;
      if (qualities != null && !qualities.contains(info.quality)) return;
      if (info.needVip) {
        info
          ..needVip = false
          ..vipFree = true;
      }
      final format = formats[info.quality];
      items.add(
        VideoItem(
          id: info.quality,
          baseUrl: video.baseUrl,
          backupUrl: video.backupUrl.isEmpty ? null : video.backupUrl.toList(),
          bandWidth: video.bandwidth,
          codecs: _codecs(video.codecid, format),
          width: video.width,
          height: video.height,
          frameRate: video.frameRate.isEmpty ? null : video.frameRate,
          codecid: video.codecid,
          quality: VideoQuality.fromFormat(info.quality, supportFormats),
        ),
      );
    }

    for (final stream in vodInfo.streamList) {
      final info = stream.streamInfo;
      if (stream.hasDashVideo()) {
        add(info, stream.dashVideo);
      } else if (stream.hasMultiDashVideo()) {
        for (final video in stream.multiDashVideo.dashVideos) {
          add(info, video);
        }
      }
    }
    items.sort((a, b) => b.id.compareTo(a.id));
    return items;
  }

  static String _codecs(int? codecid, FormatItem? format) {
    final codecs = format?.codecs;
    if (codecs != null && codecs.isNotEmpty) {
      final prefixes = switch (codecid) {
        7 => const ['avc1'],
        12 => const ['hev1', 'hvc1'],
        13 => const ['av01'],
        _ => const <String>[],
      };
      for (final codec in codecs) {
        if (prefixes.any(codec.startsWith)) return codec;
      }
      return codecs.first;
    }
    return switch (codecid) {
      12 => 'hev1',
      13 => 'av01',
      _ => 'avc1',
    };
  }
}


class TrialStreams {
  const TrialStreams(this.video, this.audio);

  final List<VideoItem> video;
  final List<AudioItem> audio;
}
