# PiliPlus 维护环境与构建细节

仓库根 `AGENTS.md` 是环境说明的总来源；本文件补充 skill 流程中需要直接照做的命令和 Windows 特有问题。

## 通用环境

- 仓库：`F:\Code\pili\piliplusE`，分支 `feat/trial-quality`。
- Flutter SDK：`F:\CodeEnv\flutter`（当前 3.50.3 / Dart 3.14.3，具体版本以 `pubspec.yaml` 的 `flutter:` 为准）。
- 工作区：`F:\Code\pili\workspace`（`tmp/` 临时、`artifacts/` 产物、`patched/` 补丁）。
- PATH 需要包含：`F:\CodeEnv\flutter\bin` 与 `F:\Code\pili\workspace\tmp`（提供 `nuget.exe`）。
- 远端：`upstream` = `bggRGjQaUbCoE/PiliPlus`（上游基线，rebase 基准）；`origin` = `ez4mutsumi/PiliPlus`（个人 fork，推送目标与 GitHub Actions 仓库）。
- 代理：访问 GitHub / gh / pub 使用 `HTTP_PROXY`、`HTTPS_PROXY` = `http://127.0.0.1:10808`；访问 B 站、`https://bsb.prts.cc` 等国内/直连站点时不挂代理。Gradle 代理已配置在 `F:\CodeEnv\Gradle\gradle.properties`，不要写进仓库。
- 所有系统路径传给 Windows 程序时用 `F:/...` 或相对路径，避免产生 `F:\f\...`。

## 升级 Flutter SDK

只有当 `pubspec.yaml` 的 `flutter:` 版本与当前 SDK 不一致时执行：

```powershell
$env:HTTP_PROXY='http://127.0.0.1:10808'; $env:HTTPS_PROXY='http://127.0.0.1:10808'
git -C F:\CodeEnv\flutter reset --hard HEAD
git -C F:\CodeEnv\flutter fetch --tags origin
git -C F:\CodeEnv\flutter checkout <pubspec 要求的版本号>
& 'F:\CodeEnv\flutter\bin\flutter.bat' --version
```

保持 SDK 仍位于 `F:\CodeEnv\flutter`，不要另建第二份 SDK。

## 平台补丁

`patch.ps1` 通过 `GITHUB_WORKSPACE`、`FLUTTER_ROOT` 定位项目和 SDK，运行前设置：

```powershell
$env:Path='F:\CodeEnv\flutter\bin;F:\Code\pili\workspace\tmp;'+$env:Path
$env:PUB_HOSTED_URL='https://pub.dev'
$env:PUB_CACHE='F:\Cache'
$env:GITHUB_WORKSPACE='F:/Code/pili/piliplusE'
$env:FLUTTER_ROOT='F:/CodeEnv/flutter'
$env:HTTP_PROXY='http://127.0.0.1:10808'; $env:HTTPS_PROXY='http://127.0.0.1:10808'
```

切换平台前必须重置 SDK：`git -C F:/CodeEnv/flutter reset --hard HEAD`。`patch.ps1 android` 内部会自动 reset，`patch.ps1 windows` 不会。

- Windows：`pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/patch.ps1 windows`
- Android：`pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/patch.ps1 android`

补丁完成后测试/构建前清掉 `HTTP_PROXY`、`HTTPS_PROXY`（Flutter test 的 VM service 走本机 WebSocket）。

## PUB_CACHE 与 material_ui 补丁

`PUB_CACHE` 固定为 `F:\Cache`（User 环境变量；新进程如果没继承就显式 `$env:PUB_CACHE='F:\Cache'`）。`patch.ps1` 现在优先读取 `$env:PUB_CACHE`，Windows / Linux 都能自动找到 `F:\Cache\hosted\pub.dev\material_ui-*` 并完成 material_ui 补丁，不再需要手工删除 / `git apply`。

验证缓存位置（`flutter pub get` 后）：

```powershell
$env:PUB_CACHE = 'F:\Cache'
flutter pub get
(Get-Content .dart_tool\package_config.json -Raw | ConvertFrom-Json).packages |
  Where-Object { $_.rootUri -like 'file:///*' } | Select-Object -First 3 name,rootUri
# rootUri 应全部是 file:///F:/Cache/...，不能有 C:/Users/.../AppData/Local/Pub/Cache
```

**不要把 PUB_CACHE 放回 C 盘**。项目在 F: 而 Flutter 插件源码在 C: 的 pub cache 时，Kotlin 增量编译保存缓存会抛 `IllegalArgumentException: this and base files have different roots`，外层报 `Could not close incremental caches ... class-fq-name-to-source.tab ...`。缓存迁到 F:（与项目同盘）后该问题消失，**不要**再往 `android/gradle.properties` 写 `kotlin.incremental=false`。只有当 PUB_CACHE 再次跨盘时才需要临时关增量。

## 构建元数据

`build.ps1` 会生成 `pili_release.json` 并临时修改 `pubspec.yaml` 的版本号；两个平台都构建完后再还原：
记得设置 `$env:GITHUB_ENV` 指向已存在的文件（`build.ps1` 会向它追加 version 行）：

```powershell
$env:GITHUB_ENV='F:/Code/pili/workspace/tmp/github_env.txt'
pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/build.ps1
```

## 签名与跨来源升级校验

本地与 GitHub Actions 必须产出同一个 App 身份，才能互相覆盖安装/升级：Android 同 applicationId、同签名证书、同 versionCode；Windows 同 AppId、同 exe 名、同版本号。`build.ps1` 的 versionCode = `git rev-list --count HEAD`，所以两边必须来自**同一 HEAD**（文档提交也会让计数 +1）。

### Android

- 本地签名材料（被 gitignore，不要提交/删除）：`android/key.properties` 指定 `storeFile=piliplus.jks`、`keyAlias=piliplus`、`storePassword`、`keyPassword`；文件位于 `android/app/piliplus.jks`。口令只保存在本地文件与 GitHub secrets，不要打印。
- GitHub Actions 的 `Write key` 步骤把 secrets `SIGN_KEYSTORE_BASE64` 解码到 `android/app/key.jks` 并生成 `android/key.properties`（`storeFile=key.jks`）；`workspace/tmp/pili_sign_base64.txt` 解码后与本地 `android/app/piliplus.jks` 的 SHA-256 相同。keystore 实际是 PKCS12，扩展名 `.jks` 不影响使用。
- 期望证书：`CN=PiliPlus, OU=PiliPlus, O=PiliPlus, C=CN`；SHA-256 `71FB:D048:AAA9:C97D:81B9:2C06:1012:F4F6:3FA9:138B:9F99:D37B:60D9:A66F:BB52:28EB`。
- 校验命令：

```powershell
$bt='F:\CodeEnv\AndroidStudioSDK\build-tools\37.0.0'
foreach ($apk in 'F:\Code\pili\workspace\artifacts\app-arm64-v8a-release.apk','F:\Code\pili\workspace\artifacts\app-armeabi-v7a-release.apk','F:\Code\pili\workspace\artifacts\app-x86_64-release.apk') {
  & "$bt\apksigner.bat" verify --print-certs $apk | Select-String 'certificate DN|certificate SHA-256 digest'
  & "$bt\aapt2.exe" dump badging $apk | Select-String '^package:'
}
```

`--print-certs` 应显示 `certificate DN: C=CN, O=PiliPlus, OU=PiliPlus, CN=PiliPlus`、`certificate SHA-256 digest: 71fbd048aaa9c97d81b92c061012f4f63fa9138b9f99d37b60d9a66fbb5228eb`；`package:` 应为 `name='com.example.piliplus' versionCode='<git rev-list --count HEAD>' versionName='2.2.1-<sha9>'`。如果显示 `C=US, O=Android, CN=Android Debug` / `cf6137518c...`，说明 `android/key.properties` 缺失或 storeFile 不对，build.gradle.kts 静默用了 debug 签名——不能归档。
- 2026-12-22 之前本地旧 APK（如 versionCode 5694）是 Android Debug 证书（`cf6137…`），不能直接覆盖成 release 签名版，必须先卸载一次（会清应用数据）。
- 日常只核对 GitHub Actions run 状态：`gh run view <run-id> -R ez4mutsumi/PiliPlus --json headSha,conclusion,jobs,url`，要求 `headSha == git rev-parse HEAD`、`conclusion == success`，Android 和 win_x64 job success，其他平台 skipped。**不要再下载 GitHub artifacts 来重复验签**：`gh run download`、`gh api .../artifacts` 都会产生不必要的网络 I/O，而且 APK 会被自动解压，拿不到原签名。2026-12-22 已做过一次完整核对：HEAD `e8a7749b8`（versionCode 5698，run 50980549291）的 GitHub 三个 APK 证书 SHA-256 与本地同为 `71fbd0…`、versionCode 同为 5698；Windows portable zip 84 个文件、setup.exe/portable 为 `2.2.1+5698`。只有改动签名配置、secrets 或 workflow 时才需要重新核对产物。

### Windows

- 本地 `build/windows/x64/runner/Release/`（归档到 `workspace/artifacts/windows/`）与 GitHub 的 portable zip / setup.exe 同源：`windows/packaging/exe/make_config.yaml` 的 AppId 为 `5ef970f9-2b9e-4155-b7d6-a9d4dbd6b226`，`display_name: PiliPlus`，exe 为 `piliplus.exe`。不要改 AppId、安装目录名或 exe 名，否则 Inno Setup 的升级链会断。
- 版本一致性：`(Get-Item 'F:\Code\pili\workspace\artifacts\windows\piliplus.exe').VersionInfo | Select-Object FileVersion,ProductVersion` 应为 `2.2.1+<git rev-list --count HEAD>`；GitHub `setup.exe` 的 ProductVersion 也是同一字符串。
- GitHub portable zip 解压后是 `PiliPlus-Win\` 目录（84 个文件，与本地 Release 目录文件清单一致）；本地 Release 目录可直接覆盖到安装目录（或反过来把 zip 解压覆盖便携版）。同版本同身份即可互相覆盖，不需卸载。曾出现只复制了 exe + WebView2Loader.dll 的半成品交付目录，归档前必须确认 `data\flutter_assets` 与全部 DLL 都在。

### GitHub Release（tag 自动触发）

- `.github/workflows/build.yml` 增加了 `on.push.tags: ['v*']`。推送 `v*` tag（例 `v2.2.1-<versionCode>`）时 android、win_x64、ios、mac、linux_x64 五个平台 job 都会运行；全部 success 后，唯一的 `release` job 用 `actions/download-artifact@v7`（`path: release-assets`、`merge-multiple: true`）下载本轮 GitHub Actions 构建产物，再交给 `softprops/action-gh-release@v3` 发同名 Release。**Release 资产只来自本轮 Actions artifacts，不读取本地 `workspace/artifacts`**。 upload-artifact 用默认 `archive:true`（已去掉 `archive:false`）；否则 `actions/download-artifact@v7` 解包会失败。
- 发布资产：Android 3 个 APK、Windows portable zip + setup.exe、Linux tar.gz/deb/rpm/AppImage、macOS dmg、iOS ipa。单个平台 workflow 的旧 Release step 已删除，只保留 `upload-artifact`；不要再加回，否则会与统一 release 重复/并发发布。
- 触发方式：`git tag v2.2.1-<versionCode> <commit>` 后 `git push origin v2.2.1-<versionCode>`；或 **在 Actions 页面手动 Run workflow / `gh workflow run build.yml`，默认 inputs 是全平台**。手动触发时 `tag` 留空会自动生成 `v<version>-<versionCode>`（读取 pubspec 版本 + `git rev-list --count HEAD`），填了就用自定义 tag；只验证不发布就勾 `skip_release` / 加 `-f skip_release=true`（此时只上传 artifacts）。`release` job 设了 `target_commitish: ${{ github.sha }}`，新 tag 会指向本次 HEAD。
- `release` job 的 `if` 只判断触发类型（tag push 或 `workflow_dispatch` 且 `skip_release != true`），不依赖 `needs.*.result`（GitHub 在 runner 未分配而 cancelled 时会把 needs result 误报成 success）。进入 job 后第一个 step 用 GitHub jobs API 拉本次 run 的 job conclusions：tag push 要求 5 个 build job 全 success；手动触发要求所有 inputs 启用的 build job success，未启用 skipped 允许；有任何 failure/cancelled 或 required job 未 success 就 exit 1，不会下载/发布。
- iOS/macOS job 使用 `macos-15-intel` (x64) runner（2026-12 镜像内含 Xcode 26.3），步骤里 `xcode-select` 到最新的 `/Applications/Xcode_26*.app` 并导出 `DEVELOPER_DIR`；该镜像默认是 Xcode 16.4，但 iOS 26 的 SceneDelegate override 需要 Xcode 26 SDK。`macos-26` 和 `macos-15` 的 arm64 runner 都多次在 15 分钟内无 runner 被分配而 cancelled（steps=0，注解 `capacity constraints`），所以切到 x64 pool。

## 常见错误

- `Invalid WebSocket upgrade request`：跑 `flutter test` 时仍在代理环境变量下，清掉 `HTTP_PROXY` / `HTTPS_PROXY`。
- `MSB3027` / `WebView2Loader.dll` 被占用：旧的 `piliplus.exe` 在运行，先结束进程。
- 构建后产物时间没有变化：说明没有真正生成新产物，检查构建日志和输出路径，不要仅凭退出码判定成功。
- Android 构建很慢（约十几分钟）：使用后台任务或长超时，等待完成。
- 如果 pub cache 里的 git 依赖大量缺失：在对应缓存仓库执行 `git checkout -- .`；本机已配置 `core.longpaths true`。
- 需要确认空降助手时：主线 `e80cf062c` 已切默认服务器 `https://bsb.prts.cc`，`0a095bd27`（PR #3712）已修复 HTTP/2 下 `http/1.1` 协商；rebase 会自动带入，无需另行移植。
- APK 的 `certificate DN` 是 `Android Debug` / SHA-256 `cf6137…`：`android/key.properties` 不存在或 `storeFile` 名字不对，重新按签名章节处理后再构建。
- GitHub run 失败但 Android/Windows artifact 都有：workflow_dispatch 的 inputs 默认全 true，iOS/macOS 在 fork 上会 cancelled 导致 run failure；重新触发时把 `build_ios=false`、`build_mac=false`、`build_linux_x64=false`，只留 `build_android=true`、`build_win_x64=true`。
- 本地与 GitHub 的 versionCode 不一致：两边不在同一 HEAD（任何文档提交都会 +1）；先提交推送，再对同一 HEAD 分别构建/触发。
