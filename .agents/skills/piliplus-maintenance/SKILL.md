---
name: piliplus-maintenance
description: 同步 PiliPlus 上游主线到 feat/trial-quality 分支、保留并验证“无限试用会员画质（画质解锁）”功能、更新补丁，并构建可互相覆盖安装/升级的 Windows Release 与 Android 分 ABI APK（release 签名；本地与 GitHub Actions 产物一致）。用于“拉取主线/更新上游/PiliPlus 更新维护/编译 windows 和 android/确认画质解锁还在/校验签名与升级”等请求。
---

# PiliPlus 画质解锁分支维护

把一次维护固定为：同步 upstream/main → 确认功能仍在 → 验证 → 提交并推送 → 构建 Windows 与 Android → 校验签名/版本（本地与 GitHub 一致）→ 归档产物 → 更新补丁。

> **版本号 = 提交数**：`lib/scripts/build.ps1` 把 `git rev-list --count HEAD` 写成 versionCode / Windows 版本号的 build 部分，Android versionName 还带提交 sha 前 9 位。任何新提交（包括文档、skill）都会让 versionCode +1。因此**先完成全部改动并提交、推送，再启动最终构建**；构建后不要再追加提交。若追加了提交，必须对新的 HEAD 重新构建两个平台，GitHub 产物也要重新触发，否则本地与 GitHub 的 versionCode 不一致。

## 完成标准（全部满足才算完成）

1. `feat/trial-quality` 已 rebase 到最新 `upstream/main`；本轮的最终提交已推送到 `origin/feat/trial-quality`；工作区干净。
2. 画质解锁提交仍在；`git diff upstream/main..HEAD --stat` 包含 `workspace/patched/README.md` 变更点清单中的全部文件。
3. `flutter test test/grpc/playurl_test.dart` 全部通过；关键文件 `dart analyze` 无问题。
4. `F:\Code\pili\workspace\artifacts\windows\piliplus.exe` 与三个 APK 的修改时间晚于本次构建开始时间。
5. `pubspec.yaml` 的临时改动已还原；`pili_release.json`、`android/key.properties`、`*.jks` 与临时文件未提交。
6. `F:\Code\pili\workspace\patched\trial-quality.mbox` 已按当前分支重新导出；`AGENTS.md`、`workspace/patched/README.md` 的提交数与当前分支一致。
7. 三个 APK 都是 release 证书（SHA-256 `71FB:D048:…:28EB`，DN `CN=PiliPlus`），applicationId 为 `com.example.piliplus`，versionCode = `git rev-list --count HEAD`，versionName = `2.2.1-<sha9>`；Windows `piliplus.exe` 的 FileVersion 与 ProductVersion = `2.2.1+<count>`。
8. GitHub Actions 已核对：`gh run view <run-id> -R ez4mutsumi/PiliPlus --json headSha,conclusion,jobs,url` 显示 `headSha == git rev-parse HEAD`、`conclusion == success`，本次触发启用的 build job 都 success。日常本机维护只启用 Android + win_x64（其它 skipped）；发 Release 的 `v*` tag 应让 android/win_x64/ios/mac/linux_x64 五个 build job 和 `release` job 都 success。**不下载 GitHub artifacts、不重复验签**——早期一次性核对已证明 GitHub 产物与本地同证书/同版本，之后只复核 run 状态。

## 不可违反的约束

- 远端：`upstream` = `bggRGjQaUbCoE/PiliPlus`（上游主线，rebase 基准），`origin` = `ez4mutsumi/PiliPlus`（个人 fork，推送目标，GitHub Actions 所在仓库）。只使用 `git rebase upstream/main` 同步；冲突时同时保留主线改动和功能改动。不要跳过功能提交，不要用 `reset --hard` 覆盖分支。rebase 改写历史后推送用 `git push --force-with-lease origin feat/trial-quality`。
- 空降助手（跳过广告）已由主线修复并随 rebase 带入；本分支只维护画质解锁，除非用户明确要求，不移植额外分支或 PR。
- 不提交构建产物、`pili_release.json`、临时脚本、日志。`android/key.properties` 与 `android/app/piliplus.jks` 是被 gitignore 的签名材料：**不要提交、不要删除、不要把口令写进文档、日志或回复**。口令只存在于本机 `android/key.properties` 与 GitHub secrets。
- Android 必须用 release keystore 签名：`android/key.properties` + `android/app/piliplus.jks`。没有 `android/key.properties` 时 `android/app/build.gradle.kts` 会静默退回 debug 签名（SHA-256 `cf6137…`），这种 APK 不能归档。永远不要改 applicationId `com.example.piliplus`、签名证书、Windows AppId 或 `piliplus.exe` 文件名，否则覆盖安装/升级链会断。
- 临时文件只放 `F:\Code\pili\workspace\tmp\`；产物放 `workspace\artifacts\`；补丁放 `workspace\patched\`。
- `PUB_CACHE` 固定为 `F:\Cache`（与项目同在 F: 盘）。跨盘符会让 Kotlin 增量编译抛 `this and base files have different roots` / `Could not close incremental caches`；缓存迁到 F: 后不要再临时加 `kotlin.incremental=false`。`patch.ps1` 优先读取 `$env:PUB_CACHE`，不要再让它回落到 C: 的默认缓存。
- GitHub Actions 结果只用 `gh run view` 看 `headSha`/`conclusion`/`jobs`；**不要 `gh run download`，也不要 `gh api .../artifacts` 下载 GitHub 产物到本地重复验签**（早期一次性验证已通过，重复下载只会浪费网络 I/O）。只有签名配置/secrets/workflow 改动时才按需重新核对一次。
- 构建前必须阅读 [references/build.md](references/build.md)；环境总说明见仓库根 `AGENTS.md`。

## 步骤 1：预检与备份

```powershell
cd F:\Code\pili\piliplusE
git status --short --branch          # 必须干净；有未提交改动先停下确认
$env:HTTP_PROXY='http://127.0.0.1:10808'; $env:HTTPS_PROXY='http://127.0.0.1:10808'
git fetch upstream main
git fetch origin --prune
git log -1 --oneline upstream/main
git branch 'backup/feat-trial-quality-'+(Get-Date -Format 'yyyyMMdd-HHmmss') HEAD
```

检查工具链版本与签名材料：

```powershell
Select-String -Path pubspec.yaml -Pattern '^\s*flutter:'
& 'F:\CodeEnv\flutter\bin\flutter.bat' --version
Test-Path android/key.properties; Test-Path android/app/piliplus.jks
```

缺签名材料时，从 `F:\Code\pili\workspace\tmp\pili_sign_base64.txt` Base64 解码恢复 `android/app/piliplus.jks`（该文件实际是 PKCS12），口令向用户索取后只写进 `android/key.properties`（`storeFile=piliplus.jks`、`keyAlias=piliplus`）。用 `keytool -list -v` 确认证书 SHA-256 为 `71FB:D048:…:28EB`。`pubspec.yaml` 要求的 Flutter 版本必须与 `F:\CodeEnv\flutter` 一致；不一致时先按 [references/build.md](references/build.md) 的“升级 Flutter SDK”处理。

完成标准：fetch 成功，已记录旧/新 HEAD，备份分支存在，工具链版本匹配，签名材料存在且指纹正确。

## 步骤 2：同步主线并处理冲突

```powershell
git rebase upstream/main
```

若冲突：

```powershell
git status --short
# 逐个编辑冲突文件，保留主线更新和我们的功能改动
git add <已解决的文件>
$env:GIT_EDITOR='true'
git rebase --continue
```

已知常见冲突在 `lib/plugin/pl_player/view/view.dart` 的 import 区：同时保留上游新增 import 和我们的 `package:PiliPlus/utils/accounts.dart`、`package:PiliPlus/utils/storage_pref.dart`。其他文件冲突时，对照 `AGENTS.md` 与 `workspace/patched/README.md` 的功能清单保留两边逻辑；解不开就停下报告，不要强行跳过。

rebase 结束后确认：

```powershell
git status --short --branch
git log --oneline upstream/main..HEAD   # 仍能看到画质解锁、音频配对修复、文档提交
git diff upstream/main..HEAD --stat     # 对照 workspace/patched/README.md 的变更点清单
```

完成标准：无冲突残留，功能相关文件都在分支 diff 中。

## 步骤 3：应用补丁并验证画质解锁

先完成本轮所有代码/文档/skill 改动并提交（见步骤 6 的推送/导出），再按 [references/build.md](references/build.md) 重置 SDK 并执行 `patch.ps1 windows`，然后运行：

```powershell
Remove-Item Env:HTTP_PROXY,Env:HTTPS_PROXY -ErrorAction SilentlyContinue
$env:Path='F:\CodeEnv\flutter\bin;F:\Code\pili\workspace\tmp;'+$env:Path
$env:PUB_HOSTED_URL='https://pub.dev'
$env:PUB_CACHE='F:\Cache'
flutter test test/grpc/playurl_test.dart
dart analyze lib/grpc/playurl.dart lib/pages/video/controller.dart lib/plugin/pl_player/controller.dart lib/plugin/pl_player/view/view.dart lib/pages/video/widgets/header_control.dart lib/utils/accounts/account_manager/account_mgr.dart lib/utils/accounts/grpc_headers.dart
```

完成标准：测试显示 `All tests passed!`，analyze 显示 `No issues found!`。测试前必须清掉代理环境变量，否则会报 `Invalid WebSocket upgrade request`。

## 步骤 4：构建 Windows 并归档

先生成版本元数据（`GITHUB_ENV` 必须指向已存在的文件），再构建并归档：

```powershell
cd F:\Code\pili\piliplusE
$env:GITHUB_ENV='F:/Code/pili/workspace/tmp/github_env.txt'
pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/build.ps1
Get-Process piliplus -ErrorAction SilentlyContinue   # 必须为空，否则先关闭旧进程
flutter build windows --release --dart-define-from-file=pili_release.json --no-pub
robocopy 'F:\Code\pili\piliplusE\build\windows\x64\runner\Release' 'F:\Code\pili\workspace\artifacts\windows' /MIR /NFL /NDL /NJH /NJS /NP
(Get-Item 'F:\Code\pili\workspace\artifacts\windows\piliplus.exe').VersionInfo | Select-Object FileVersion,ProductVersion
```

完成标准：构建输出 `✓ Built build\windows\x64\runner\Release\piliplus.exe`；robocopy 退出码 0–7；`artifacts\windows` 有完整的 84 个文件（含 `data\flutter_assets` 与全部 DLL，不能只剩 exe）；`piliplus.exe` 的 FileVersion/ProductVersion 为 `2.2.1+<git rev-list --count HEAD>`，与 `pili_release.json` 的 `pili.code` 一致。

## 步骤 5：构建 Android 并归档

先按 [references/build.md](references/build.md) 设置 `JAVA_HOME`/`ANDROID_HOME` 和 `PUB_CACHE=F:\Cache`，执行 `patch.ps1 android`（脚本优先读取 `$env:PUB_CACHE`，自动完成 material_ui 补丁；缓存已在 F: 时不要再关闭 `kotlin.incremental`），然后用 `build.ps1 android` 生成带 sha 的 versionName，再构建：

```powershell
cd F:\Code\pili\piliplusE
$env:JAVA_HOME='F:\CodeEnv\AndroidStudio\jbr'
$env:ANDROID_HOME='F:\CodeEnv\AndroidStudioSDK'
pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/build.ps1 android
flutter build apk --release --split-per-abi --dart-define-from-file=pili_release.json --no-pub
$bt='F:\CodeEnv\AndroidStudioSDK\build-tools\37.0.0'
foreach ($apk in Get-ChildItem build\app\outputs\flutter-apk\app-*-release.apk) {
  & "$bt\apksigner.bat" verify --print-certs $apk.FullName | Select-String 'certificate SHA-256 digest'
  & "$bt\aapt2.exe" dump badging $apk.FullName | Select-String '^package:'
}
Copy-Item build\app\outputs\flutter-apk\app-*-release.apk 'F:\Code\pili\workspace\artifacts\' -Force
```

构建较慢（约十几分钟）；使用后台任务或较长超时，不要中途判定失败。完成标准：输出三个 `✓ Built ...app-<abi>-release.apk`；三个 APK 的证书 SHA-256 都是 `71fbd048aaa9c97d81b92c061012f4f63fa9138b9f99d37b60d9a66fbb5228eb`（显示 `Android Debug` / `cf61…` 就是用了 debug 签名，必须修好重新构建）；`package:` 行为 `name='com.example.piliplus'`、`versionCode='<commit count>'`、`versionName='2.2.1-<sha9>'`；`workspace\artifacts` 下三个 APK 都是新时间。

## 步骤 6：提交、推送、GitHub Actions 与导出补丁

在最终构建**之前**已经把本轮改动提交到本地 `feat/trial-quality`。构建通过后推送（rebase 后历史被改写，使用 lease 保护）：

```powershell
$env:HTTP_PROXY='http://127.0.0.1:10808'; $env:HTTPS_PROXY='http://127.0.0.1:10808'
git push origin feat/trial-quality    # 历史改写后：git push --force-with-lease origin feat/trial-quality
gh workflow run build.yml -R ez4mutsumi/PiliPlus --ref feat/trial-quality -f build_android=true -f build_win_x64=true -f build_ios=false -f build_mac=false -f build_linux_x64=false -f skip_release=true
gh run list -R ez4mutsumi/PiliPlus --workflow build.yml --limit 3
gh run view <run-id> -R ez4mutsumi/PiliPlus --json headSha,conclusion,url,jobs   # 只看状态，不下载 artifacts
```

本地维护手动触发时显式把 `build_ios`、`build_mac`、`build_linux_x64` 设为 false（默认全 true；iOS/macOS job 曾因 `macos-26` / `macos-15` arm64 runner 容量不足在 15 分钟未分配被 cancelled（steps=0）；现改用 `macos-15-intel` (x64) runner + `xcode-select` 到其 Xcode 26，见 build.md）。**本地维护验证必须加 `-f skip_release=true`**，否则 workflow_dispatch 成功后会自动发 Release（tag 留空时自动生成 `v<version>-<versionCode>`）。run 的 `headSha` 必须是本地 `git rev-parse HEAD`，`conclusion` 是 `success`；**只核对 run 的 `headSha` / `conclusion` / jobs，不下载 GitHub artifacts、不重复验签**。早期一次性验证（2026-12-22，HEAD `e8a7749b8`，5698，run 50980549291）已确认 GitHub 三 APK 与本地同证书同版本、Windows zip/setup 为 `2.2.1+5698`，之后无需重复。

**发布 Release（可选）**：推 `v*` tag（`git tag v2.2.1-<versionCode>` 后 `git push origin v2.2.1-<versionCode>`）或在 Actions 页面手动 Run workflow（默认 inputs 全 true）都会同时跑 android、win_x64、ios、mac、linux_x64；全部 success 后唯一的 `release` job 用 `actions/download-artifact@v7` 读取本轮 **GitHub Actions artifacts** 并用 `softprops/action-gh-release@v3` 发布同名 Release（Android 3 APK、Windows portable zip+setup、Linux tar.gz/deb/rpm/AppImage、macOS dmg、iOS ipa）。手动触发时 `tag` 留空会自动生成 `v<version>-<versionCode>`（从 pubspec 版本 + commit count），填了就使用自定义 tag；只验证不发布则勾选 `skip_release` / 加 `-f skip_release=true`，此时只上传 artifacts。单平台 job 不再各自发 Release，不使用本地 `workspace/artifacts`。 `release` job 在下载前还会用 GitHub jobs API 复核所有应启用 build job 的 `conclusion`（`needs.*.result` 在 runner 未分配而 cancelled 时可能错误为 success，不可作为唯一门禁）。

清理临时改动并导出补丁：

```powershell
cd F:\Code\pili\piliplusE
git checkout -- pubspec.yaml
Remove-Item 'F:\Code\pili\workspace\tmp\github_env.txt' -ErrorAction SilentlyContinue
git -C F:/CodeEnv/flutter reset --hard HEAD   # 让 SDK 回到干净版本
git status --short --branch
$out = git format-patch upstream/main..HEAD --stdout
[IO.File]::WriteAllText('F:\Code\pili\workspace\patched\trial-quality.mbox', ($out -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
```

若本次同步/维护改变了上游基线、Flutter 版本、提交数或签名说明，更新 `AGENTS.md` 与 `F:\Code\pili\workspace\patched\README.md` 的对应信息并纳入本轮提交（提交后再重新构建，见开头“版本号 = 提交数”）。

完成标准：仓库 `git status` 干净（构建产物与临时配置未进入 git），远端 `origin/feat/trial-quality` 与本地 HEAD 相同，文档信息与实际一致，mbox 已更新且包含最新提交。

## 失败时优先检查

- 测试/构建编译失败：Flutter SDK 是否在切换平台前重置，并执行了对应平台的 `patch.ps1`。
- 构建了旧产物：检查构建输出时间与 `artifacts` 目标文件时间，不能只看命令退出码。
- APK 证书是 `Android Debug` / `cf6137…`：`android/key.properties` 或 `android/app/piliplus.jks` 缺失/名字不对，build.gradle.kts 静默退回了 debug 签名。
- 本地与 GitHub 的 versionCode 不同：两边不是同一 HEAD（文档提交也会让提交数 +1），从同一 HEAD 重新构建并重新触发 Actions。
- GitHub Android 失败：优先看 `Write key` 步骤的 secrets 是否仍配全，以及 `flutter build apk` 的 Gradle 日志。
- 报 `Could not close incremental caches` / `this and base files have different roots`：检查 `$env:PUB_CACHE` 是否确实为 `F:\Cache`，不能留在 C: 盘。
- 详细环境路径、代理规则、PUB_CACHE/material_ui 补丁、本地签名校验与 GitHub run 状态核对见 [references/build.md](references/build.md)。
