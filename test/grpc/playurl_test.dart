import 'package:PiliPlus/grpc/bilibili/playershared.pb.dart';
import 'package:PiliPlus/grpc/playurl.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:flutter_test/flutter_test.dart';

Stream _video(int quality, int? codecid, String url) => Stream(
  streamInfo: StreamInfo(quality: quality, needVip: true),
  dashVideo: DashVideo(
    baseUrl: url,
    backupUrl: ['$url.backup'],
    bandwidth: quality * 100,
    codecid: codecid,
    width: 3840,
    height: 2160,
    frameRate: '60',
  ),
);

List<FormatItem> _formats() => [
  FormatItem(
    quality: 120,
    newDesc: '4K 超高清',
    codecs: ['av01.0.08M.08', 'hev1.1.6.L153.90', 'avc1.640033'],
    needVip: true,
  ),
  FormatItem(
    quality: 80,
    newDesc: '1080P 高清',
    codecs: ['hev1.1.6.L120.90', 'avc1.640032'],
  ),
];

void main() {
  test('maps trial streams and clears vip flags', () {
    final vod = VodInfo(
      streamList: [
        _video(80, 7, 'https://a/80.m4s'),
        _video(120, 12, 'https://a/120.m4s'),
      ],
    );

    final items = PlayUrlGrpc.toVideoItems(vod, _formats());

    expect(items.map((e) => e.id), [120, 80]);
    expect(items.first.codecs, 'hev1.1.6.L153.90');
    expect(items.last.codecs, 'avc1.640032');
    expect(items.first.width, 3840);
    expect(items.first.backupUrl, ['https://a/120.m4s.backup']);
    expect(items.first.baseUrl, 'https://a/120.m4s');
    expect(vod.streamList.every((e) => !e.streamInfo.needVip), isTrue);
    expect(vod.streamList.every((e) => e.streamInfo.vipFree), isTrue);
  });

  test('drops qualities missing from support formats', () {
    final vod = VodInfo(
      streamList: [
        _video(120, 12, 'https://a/120.m4s'),
        _video(116, 12, 'https://a/116.m4s'),
      ],
    );

    final items = PlayUrlGrpc.toVideoItems(vod, _formats());

    expect(items.map((e) => e.id), [120]);
  });

  test('ignores streams without dash video or url', () {
    final vod = VodInfo(
      streamList: [
        Stream(streamInfo: StreamInfo(quality: 120, needVip: true)),
        Stream(
          streamInfo: StreamInfo(quality: 80),
          dashVideo: DashVideo(baseUrl: ''),
        ),
      ],
    );

    expect(PlayUrlGrpc.toVideoItems(vod, _formats()), isEmpty);
  });

  test('supports multi dash video streams', () {
    final vod = VodInfo(
      streamList: [
        Stream(
          streamInfo: StreamInfo(quality: 120, needVip: true),
          multiDashVideo: MultiDashVideo(
            dashVideos: [
              DashVideo(
                baseUrl: 'https://a/avc.m4s',
                codecid: 7,
                width: 3840,
                height: 2160,
              ),
              DashVideo(
                baseUrl: 'https://a/hevc.m4s',
                codecid: 12,
                width: 3840,
                height: 2160,
              ),
            ],
          ),
        ),
      ],
    );

    final items = PlayUrlGrpc.toVideoItems(vod, _formats());

    expect(items.map((e) => e.baseUrl), [
      'https://a/avc.m4s',
      'https://a/hevc.m4s',
    ]);
    expect(items.map((e) => e.codecs), [
      'avc1.640033',
      'hev1.1.6.L153.90',
    ]);
  });
}
