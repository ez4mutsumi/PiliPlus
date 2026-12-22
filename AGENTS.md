# AGENTS.md

面向接手者的现状说明与操作约束。**动手前先读完本文**。

日常维护流程（同步主线、保留并验证画质解锁、构建 Windows 与 Android）按项目 skill `piliplus-maintenance` 执行：`.agents/skills/piliplus-maintenance/SKILL.md`。

## 项目现状

本仓库是 [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) 的本地工作副本，已跟随上游 `main`（提交 `72422c23d`，2026-12-21），
当前分支 `feat/trial-quality` 新增了一个功能：**无限试用会员画质**（移植自 BiliRoamingX 的 Trial quality）。

上游关系：

```
origin    https://github.com/ez4mutsumi/PiliPlus.git     # 个人 fork；feat/trial-quality 推送目标与 GitHub Actions 仓库
upstream  https://github.com/bggRGjQaUbCoE/PiliPlus.git  # 上游主线，rebase 基准
main      72422c23d  upgrade deps（当前上游基线 upstream/main）
feat/trial-quality  基于 upstream/main 的功能/音频修复/文档提交（当前共 14 个提交，见 git log）
```

功能补丁序列另存于 `../workspace/patched/trial-quality.mbox`（14 个提交），上游更新后可 `git am` 重新套用。
套用步骤与冲突对照表见 `../workspace/patched/README.md`。

## 功能原理（改代码前必须理解）

非大会员默认拿不到 1080P+/4K 的 DASH 流。App 的 `PlayViewUnite` 接口在满足条件时会下发**试看流**：
DASH 地址完整，只在响应里标记 `need_vip`，限制由客户端执行。实现要点：

1. 用**粉版**请求头请求 `bilibili.app.playerunite.v1.Player/PlayViewUnite`（`GrpcHeaders.pink()`），
   `vod.is_need_trial = true`、`forceHost = 2`（强制 HTTPS）。
2. 响应里的 `stream_info.need_vip` 会被清除（标记 `vip_free`），视频流按 `codecid` 匹配 `support_formats.codecs`。
3. **音频必须一起用 App 下发的**（`vod_info.dash_audio`）。这是踩过的坑：
   - App 视频流：必须 **App UA，且不能带 Referer**（带 Referer 必定 403）
   - 网页音频流：必须 **PC UA + Referer**（App UA/无 Referer 会 403）
   - 两者混在同一个 EDL 里必然有一个打不开 → 表现为「卡在加载」且 mpv 报音频 403。
4. 播放器按**视频源**是否含 `platform=android`（含 `%3D` 编码形式）切换请求头，见
   `lib/plugin/pl_player/controller.dart:_isAppStream`。

## 关键文件

| 文件 | 职责 |
|---|---|
| `lib/grpc/playurl.dart` | 试看请求、`TrialStreams`、音视频转换 |
| `lib/grpc/bilibili/app/playerunite/v1.pb.dart` | 新增 protobuf（从上游 proto 生成，勿手改） |
| `lib/utils/accounts/grpc_headers.dart` | `GrpcHeaders.pink()` 粉版头 |
| `lib/grpc/grpc_req.dart` / `account_mgr.dart` | 单请求覆盖账号与请求头 |
| `lib/pages/video/controller.dart` | 合并试看流、替换音频 |
| `lib/plugin/pl_player/controller.dart` | UA/Referer 按源切换 |
| `lib/pages/video/widgets/header_control.dart`、`lib/plugin/pl_player/view/view.dart` | 「试看」标记 |
| `lib/pages/setting/models/video_settings.dart` | 设置开关（默认关） |
| `test/grpc/playurl_test.dart` | 转换逻辑单测 |

## 构建与验证

工具链固定在 `F:/CodeEnv/flutter`（Flutter 3.50.3 / Dart 3.14.3），**不要用系统里的旧 Flutter**。
上游要求 Flutter 3.50.3，旧版会在 `pub get` 阶段直接失败。当前 SDK 已 checkout 到 `3.50.3`（工作区干净）；
构建前按平台执行 `patch.ps1`。切换平台前先执行 `git -C F:/CodeEnv/flutter reset --hard HEAD`
（`patch.ps1 android` 会自动重置，`windows` 不会）。

```powershell
# 统一用 Windows 风格 PATH，bash 里 export 的 PATH 不会正确传给 Windows 子进程
$env:Path = 'F:\Code\pili\workspace\tmp;F:\CodeEnv\flutter\bin;' + $env:Path
$env:PUB_HOSTED_URL = 'https://pub.dev'
$env:PUB_CACHE = 'F:\Cache'        # 固定在 F:，否则 Kotlin 增量编译会因跨盘符失败
```

### 依赖

```powershell
cd F:\Code\pili\piliplusE
flutter pub get
```

### 测试 / 静态检查

```powershell
flutter test test/grpc/playurl_test.dart
dart analyze lib/grpc/playurl.dart lib/pages/video/controller.dart lib/plugin/pl_player/controller.dart
```

注意：`flutter test` 的 VM service 走本机 WebSocket，**执行前清掉 http(s)_proxy 环境变量**，否则会报
`Invalid WebSocket upgrade request`。

### Windows

```powershell
cd F:\Code\pili\piliplusE
flutter build windows --release --dart-define-from-file=pili_release.json --no-pub
```

`pili_release.json` 由 `lib/scripts/build.ps1` 生成（内容为版本/提交号），已加入 `.gitignore`。
`build.ps1` 会临时改写 `pubspec.yaml` 的版本号，构建完成后用 `git checkout -- pubspec.yaml` 还原，不要提交。
产物：`build/windows/x64/runner/Release/`（需整个目录分发）。

环境要求与坑：

- 需要 NuGet：`F:\Code\pili\workspace\tmp\nuget.exe` 必须在 PATH（`flutter_inappwebview_windows` 依赖它）。
  CMake 会把路径缓存进 `build/windows/x64/CMakeCache.txt`，移动 nuget 后需同步改缓存或删构建目录。
- 构建前确保没有旧的 `piliplus.exe` 在运行，否则 `WebView2Loader.dll` 被占用导致 MSB3027。
- `lib/scripts/patch.ps1 windows` 会给 Flutter SDK 打补丁（`RenderParagraph.textPainter`、`MediaQuery.xxxOf` 等）。
  **没打补丁时 `flutter test`/build 会直接编译失败**。脚本还会重新下载并给 `material_ui` 打补丁。

### Android

```powershell
cd F:\Code\pili\piliplusE
$env:JAVA_HOME = 'F:\CodeEnv\AndroidStudio\jbr'            # JDK 21
$env:ANDROID_HOME = 'F:\CodeEnv\AndroidStudioSDK'
flutter build apk --release --split-per-abi --dart-define-from-file=pili_release.json --no-pub
```

环境要求与坑：

- 先执行 `lib/scripts/patch.ps1 android`（含 Android 专用的 bottom_sheet 补丁）。
  脚本优先读取 `$env:PUB_CACHE` 来定位 `material_ui` 缓存，Windows 与 Linux 行为一致，不再需要手工 `git apply`。
- **`PUB_CACHE` 固定为 `F:\Cache`**（User 环境变量；如果当前进程没有继承，先 `$env:PUB_CACHE='F:\Cache'`）。
  必须留在 F: 盘（与项目同盘），否则 Kotlin 增量编译会因跨盘符抛
  `this and base files have different roots` → `Could not close incremental caches`。缓存迁到 F: 后
  **不要再往 `android/gradle.properties` 加 `kotlin.incremental=false`**。
- `compileSdk = 37`，SDK 里安装的是 `platforms;android-37.0`，AGP 找的是 `platforms/android-37`。
  已在本机建立目录联接（junction）：
  `mklink /J F:\CodeEnv\AndroidStudioSDK\platforms\android-37 F:\CodeEnv\AndroidStudioSDK\platforms\android-37.0`
- Flutter 的 git 依赖在 Windows 上可能因 MAX_PATH 截断导致缺文件（如 `flutter_inappwebview_android` 少 Java 源码），
  已设置 `git config --global core.longpaths true`；若 pub cache 里出现 `git status` 显示大量 deleted，执行
  `git checkout -- .` 恢复。
- Gradle 需要代理时写在 `~/.gradle/gradle.properties` 的 `systemProp.*.proxyHost/Port`，不要写进仓库。

### 签名与跨来源覆盖安装

- Android 正式签名使用 `android/key.properties` + `android/app/piliplus.jks`（均被 gitignore；jks 实际是 PKCS12）。`android/app/build.gradle.kts` 只在 `android/key.properties` 存在时创建 release signingConfig，否则会**静默退回 debug 签名**。证书指纹固定为 `SHA-256 71FB:D048:AAA9:C97D:81B9:2C06:1012:F4F6:3FA9:138B:9F99:D37B:60D9:A66F:BB52:28EB`（`CN=PiliPlus`）。
- GitHub Actions 的 Android job 在 `Write key` 步骤用仓库 secrets（`SIGN_KEYSTORE_BASE64`、`KEYSTORE_PASSWORD`、`KEY_ALIAS`、`KEY_PASSWORD`）把同一份 keystore 还原到 `android/app/key.jks` + `android/key.properties`（`storeFile=key.jks`）。`workspace/tmp/pili_sign_base64.txt` 解码后的内容与本地 `android/app/piliplus.jks` 的 SHA-256 相同。口令只留在 `android/key.properties` 与 GitHub secrets，**不要写进文档、日志或提交**。
- 两边 APK 必须同证书、同 applicationId `com.example.piliplus`、同 versionCode（=`git rev-list --count HEAD`）才能互相覆盖安装/升级；本地与 GitHub 必须来自同一 HEAD（文档提交也会让提交数 +1，所以先提交再构建）。日常只用 `gh run view` 核对 run 状态；早期已一次性验证 GitHub 产物同证书同版本，之后不下载 artifacts、不重复验签，见 skill 的 `references/build.md`。
- 注意：2026-12-22 之前的本地旧 APK（如 versionCode 5694）是 Android Debug 证书（SHA-256 `cf6137…`），不能直接覆盖签名版，只能卸载旧版一次（会清应用数据）后再装签名版。此后本地产物必须是 `71FB…` 证书。
- Windows 的本地 `Release/` 与 GitHub 的 `setup.exe` / portable zip 共用 `windows/packaging/exe/make_config.yaml`（AppId `5ef970f9-2b9e-4155-b7d6-a9d4dbd6b226`、显示名 `PiliPlus`、可执行文件 `piliplus.exe`）与 `build.ps1` 版本号。不要改 AppId/exe 名，否则升级链会断；两边 `piliplus.exe` 的 FileVersion/ProductVersion 应与 `pili_release.json` 的 `2.2.1+<commit count>` 一致。归档的 `artifacts/windows` 必须是完整的 84 个文件（曾出现只剩 exe + WebView2Loader.dll 的半成品）。

### GitHub Actions 产物

- fork `ez4mutsumi/PiliPlus` 的 `.github/workflows/build.yml` 支持 `workflow_dispatch` 与 `push.tags: ['v*']`。`workflow_dispatch` 的 inputs 默认全 `true`，**手动 Run workflow 默认会自动发 Release**（tag 留空时自动生成 `v<version>-<versionCode>`）；只做本地维护验证时显式关闭其他平台并加 `skip_release=true`：
  `gh workflow run build.yml -R ez4mutsumi/PiliPlus --ref feat/trial-quality -f build_android=true -f build_win_x64=true -f build_ios=false -f build_mac=false -f build_linux_x64=false -f skip_release=true`
- **Release 直接来自 GitHub Actions 构建产物**：推 `v*` tag（例 `git tag v2.2.1-<versionCode> <commit>`、`git push origin v2.2.1-<versionCode>`）会同时跑 android、win_x64、ios、mac、linux_x64 五个平台；全部 success 后唯一的 `release` job 用 `actions/download-artifact@v7` 下载本轮 Actions artifacts，再由 `softprops/action-gh-release@v3` 发布为同名 GitHub Release。资产：Android 3 个 APK、Windows portable zip + setup.exe、Linux tar.gz/deb/rpm/AppImage、macOS dmg、iOS ipa；不再由单个平台各自发 Release，也不读取本地 `workspace/artifacts`。任一平台失败/cancelled/skipped 时 release job 不发布（避免残缺资产）。 release job 下载前还会用 GitHub API 逐个核对 build job 的 conclusion：required job 不是 success 就退出（`needs.*.result` 在 runner 未分配而 cancelled 时可能错误地是 success，不能作为唯一门禁）。
- **手动 Run workflow**：保持默认全平台 inputs、tag 留空就是“一键全平台构建 + Release”，`release` job 会用 pubspec 的版本和 `git rev-list --count HEAD` 自动生成 `v<version>-<versionCode>` 作为 tag；自定义 tag 就填在 `tag` 里。只验证不发布就加 `-f skip_release=true`（此时只上传 Actions artifacts）。单一 release job 已设 `target_commitish: ${{ github.sha }}`，新建 tag 不会错误指向默认分支。iOS/macOS job 现在用 `macos-15-intel` runner，并在步骤中 `xcode-select` 到该镜像安装的 Xcode 26（`/Applications/Xcode_26*.app`；该 x64 镜像默认是 Xcode 16.4）。此前 `macos-26` 和 `macos-15` 的 arm64 runner 都多次在 15 分钟内无 runner 分配被 cancelled（steps=0，注解是 capacity constraints），所以切到 x64 pool。
- 产物名：`PiliPlus_android_<versionName>_<abi>.apk`（三个 ABI）、`PiliPlus_windows_<version>_x64_portable.zip`、`PiliPlus_windows_<version>_x64_setup.exe`。日常用 `gh run list` / `gh run view <id> --json headSha,conclusion,jobs,url` 看状态即可；**不要 `gh run download` 或 `gh api .../artifacts` 下载 GitHub 产物重复验签**（省网络 I/O）。
- 已一次性验证（2026-12-22，HEAD `e8a7749b8`，versionCode 5698，run 50980549291）：Android + win_x64 success；GitHub 三 APK 与本地同为 `71FB…` 证书、同为 versionCode 5698；Windows portable zip 84 个文件、setup.exe 为 `2.2.1+5698`。之后无需重复核对产物的证书/版本，只看 run 的 `headSha` 和 `conclusion`。

## 工作区约束

- **所有临时文件放 `F:\Code\pili\workspace\tmp\`**，不要堆在 `Temp` 根目录。
  临时脚本/探针用后删除；需要保留的放 `workspace/notes/`。
- 产物统一放 `workspace/artifacts/`，补丁放 `workspace/patched/`，参考资料放 `workspace/reference/`。
- 不要创建仓库外的新目录（尤其不要产生 `F:\f` 这类路径）。把 POSIX 路径传给 Windows 程序
  （如 `nuget.exe`、`git.exe`）时会被错误解析成 `F:\f\...`，一律用 `F:/...` 或相对路径。

## 调试经验（避免重复踩坑）

- **跳过广告（空降助手）**：主线已修复，并随 rebase 带入。`e80cf062c` 将默认服务器切到 `https://bsb.prts.cc`，
  `0a095bd27`（PR #3712）在 HTTP/2 的 ALPN 中同时声明 `http/1.1`，解决仅支持 HTTP/1.1 的服务器握手失败。
  当前 `https://bsb.prts.cc/api/ready` 返回 200，`skipSegments` 可正常返回片段；无需再另行移植分支。
- **网络**：访问 B 站/国内站点不要挂代理；只有 GitHub 等境外站点才用 `http://127.0.0.1:10808`。
- **请求头验证**：CDN 对 UA/Referer 敏感，改动取流逻辑后用 `curl` 跑组合矩阵：
  `App UA + 无 Referer` / `PC UA + Referer`，区间请求 `-r 0-1023`，看 206/403。
- **日志**：应用日志在 `%USERPROFILE%\Documents\.pili_logs.json`（Catcher2 的 JSON lines）。
  调试期可用 `Utils.reportError(...)` 写入，**提交前必须删除临时诊断日志**。
- **账号凭据**：`%APPDATA%\com.example.piliplus\hive\account.hive` 含 SESSDATA/access_key。
  只在本地诊断时使用，**任何情况下不要把 token 写入文件、日志或提交**。
- **mpv 报错**：`stream: Failed to open ...` + `EDL: Could not open source file` 通常意味着 EDL 中某一路
  （视频或音频）请求头不对或被 CDN 拒绝；`No video or audio streams selected` 是它的下游结果。
- **`android_hd` 身份拿不到试看流**：服务端只对粉版（`mobi_app=android`）下发，曾因此整个功能无效。

## 提交约定

- 功能分支 `feat/trial-quality`；上游更新时 `git fetch upstream main && git rebase upstream/main`，推送用 `git push --force-with-lease origin feat/trial-quality`。
- 不要提交构建产物、`pili_release.json`、`android/key.properties`、`*.jks`、临时探针脚本、日志文件。
- 改动导出为补丁序列：`git format-patch upstream/main..HEAD --stdout > ../workspace/patched/trial-quality.mbox`。
