import 'dart:convert';

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/grpc/bilibili/metadata.pb.dart';
import 'package:PiliPlus/grpc/bilibili/metadata/device.pb.dart';
import 'package:PiliPlus/grpc/bilibili/metadata/fawkes.pb.dart';
import 'package:PiliPlus/grpc/bilibili/metadata/locale.pb.dart';
import 'package:PiliPlus/grpc/bilibili/metadata/network.pb.dart' as network;
import 'package:PiliPlus/utils/accounts/account.dart';
import 'package:PiliPlus/utils/utils.dart';

abstract final class GrpcHeaders {
  static const _build = 2001100;
  static const _versionName = '2.0.1';
  static const _biliChannel = 'master';
  static const _mobiApp = 'android_hd';
  static const _device = 'android';
  static const _appId = 5;

  /// 粉版（手机端）标识。
  ///
  /// 会员画质试看只对粉版下发，使用 HD 标识请求时服务端不会返回试看流。
  static const _pinkMobiApp = 'android';
  static const _pinkBuild = 7760700;
  static const _pinkVersionName = '7.76.0';
  static const _pinkAppId = 1;
  static const _pinkUserAgent =
      'Mozilla/5.0 BiliDroid/7.76.0 (bbcallen@gmail.com) os/android '
      'model/Pixel mobi_app/android build/7760700 channel/master '
      'innerVer/7760700 osVer/14 network/2';

  static String get _traceId => Constants.traceId;
  static String get _sessionId => Utils.generateRandomString(8);

  static final Map<String, String> _base = {
    'grpc-encoding': 'gzip',
    'gzip-accept-encoding': 'gzip,identity',
    'user-agent': Constants.userAgent,
    'x-bili-gaia-vtoken': '',
    'x-bili-aurora-zone': '',
    'x-bili-trace-id': _traceId,
    'bili-http-engine': 'cronet',
    // 'te': 'trailers', // dio not supported
    'x-bili-network-bin': base64Encode(
      network.Network(type: network.NetworkType.WIFI).writeToBuffer(),
    ),
    'x-bili-locale-bin': base64Encode(
      Locale(
        cLocale: LocaleIds(language: 'zh', region: 'CN', script: 'Hans'),
        sLocale: LocaleIds(language: 'zh', region: 'CN', script: 'Hans'),
        timezone: 'Asia/Shanghai',
      ).writeToBuffer(),
    ),
    'x-bili-exps-bin': '',
  };

  static String get fawkes => base64Encode(
    FawkesReq(
      appkey: _mobiApp,
      env: 'prod',
      sessionId: _sessionId,
    ).writeToBuffer(),
  );

  static Map<String, String> newHeaders(Account account) => _headers(
    account,
    mobiApp: _mobiApp,
    build: _build,
    versionName: _versionName,
    appId: _appId,
    userAgent: Constants.userAgent,
    device: _device,
    brand: _device,
    model: _device,
    osver: '15',
  );

  /// 粉版请求头，用于会员画质试看等只对粉版开放的能力。
  static Map<String, String> pink(Account account) => _headers(
    account,
    mobiApp: _pinkMobiApp,
    build: _pinkBuild,
    versionName: _pinkVersionName,
    appId: _pinkAppId,
    userAgent: _pinkUserAgent,
    device: '',
    brand: 'google',
    model: 'Pixel',
    osver: '14',
  );

  static Map<String, String> _headers(
    Account account, {
    required String mobiApp,
    required int build,
    required String versionName,
    required int appId,
    required String userAgent,
    required String device,
    required String brand,
    required String model,
    required String osver,
  }) {
    return {
      ..._base,
      'user-agent': userAgent,
      if (account.accessKey != null)
        'authorization': 'identify_v1 ${account.accessKey}',
      'buvid': account.buvid,
      'x-bili-fawkes-req-bin': base64Encode(
        FawkesReq(
          appkey: mobiApp,
          env: 'prod',
          sessionId: _sessionId,
        ).writeToBuffer(),
      ),
      'x-bili-device-bin': base64Encode(
        Device(
          appId: appId,
          build: build,
          buvid: account.buvid,
          mobiApp: mobiApp,
          platform: _device,
          device: device,
          channel: _biliChannel,
          brand: brand,
          model: model,
          osver: osver,
          versionName: versionName,
        ).writeToBuffer(),
      ),
      'x-bili-metadata-bin': base64Encode(
        Metadata(
          accessKey: account.accessKey,
          mobiApp: mobiApp,
          device: device,
          build: build,
          channel: _biliChannel,
          buvid: account.buvid,
          platform: _device,
        ).writeToBuffer(),
      ),
    };
  }
}
