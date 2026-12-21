---
name: piliplus-maintenance
description: 同步 PiliPlus 上游主线到 feat/trial-quality 分支、保留并验证“无限试用会员画质（画质解锁）”功能、更新补丁，并构建可用的 Windows Release 与 Android 分 ABI APK。用于“拉取主线/更新上游/PiliPlus 更新维护/编译 windows 和 android/确认画质解锁还在”等请求。
---

# PiliPlus 画质解锁分支维护

把一次维护固定为：同步 main → 确认功能仍在 → 验证 → 构建 → 归档产物 → 更新补丁。

## 完成标准（全部满足才算完成）

1. `feat/trial-quality` 已 rebase 到最新 `origin/main`，工作区干净。
2. 画质解锁提交仍在；`git diff origin/main..HEAD --stat` 包含 `workspace/patched/README.md` 变更点清单中的全部文件。
3. `flutter test test/grpc/playurl_test.dart` 全部通过；关键文件 `dart analyze` 无问题。
4. `F:\AI\project\Temp\workspace\artifacts\windows\piliplus.exe` 与三个 APK 的修改时间晚于本次构建开始时间。
5. `pubspec.yaml`、`android/gradle.properties` 的临时改动已还原，`pili_release.json` 与临时文件未提交。
6. `F:\AI\project\Temp\workspace\patched\trial-quality.mbox` 已按当前分支重新导出。

## 不可违反的约束

- 只使用 `git rebase origin/main` 同步；冲突时同时保留主线改动和功能改动。不要跳过功能提交，不要用 `reset --hard origin/main` 覆盖分支。
- 空降助手（跳过广告）已由主线修复并随 rebase 带入；本分支只维护画质解锁，除非用户明确要求，不移植额外分支或 PR。
- 不提交构建产物、`pili_release.json`、临时脚本、日志。
- 临时文件只放 `F:\AI\project\Temp\workspace\tmp\`；产物放 `workspace\artifacts\`；补丁放 `workspace\patched\`。
- 构建前必须阅读 [references/build.md](references/build.md)；环境总说明见仓库根 `AGENTS.md`。

## 步骤 1：预检与备份

```powershell
cd F:\AI\project\Temp\piliplusE
git status --short --branch          # 必须干净；有未提交改动先停下确认
$env:HTTP_PROXY='http://127.0.0.1:10808'; $env:HTTPS_PROXY='http://127.0.0.1:10808'
git fetch origin --prune
git log -1 --oneline origin/main
git branch 'backup/feat-trial-quality-'+(Get-Date -Format 'yyyyMMdd-HHmmss') HEAD
```

检查工具链版本是否匹配新主线：

```powershell
Select-String -Path pubspec.yaml -Pattern '^\s*flutter:'
& 'F:\CodeEnv\flutter\bin\flutter.bat' --version
```

`pubspec.yaml` 要求的 Flutter 版本必须与 `F:\CodeEnv\flutter` 一致；不一致时先按 [references/build.md](references/build.md) 的“升级 Flutter SDK”处理。

完成标准：fetch 成功，已记录旧/新 HEAD，备份分支存在，工具链版本匹配。

## 步骤 2：同步主线并处理冲突

```powershell
git rebase origin/main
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
git log --oneline origin/main..HEAD   # 仍能看到画质解锁、音频配对修复、文档提交
git diff origin/main..HEAD --stat     # 对照 workspace/patched/README.md 的变更点清单
```

完成标准：无冲突残留，功能相关文件都在分支 diff 中。

## 步骤 3：应用补丁并验证画质解锁

按 [references/build.md](references/build.md) 重置 SDK 并执行 `patch.ps1 windows` 后运行：

```powershell
Remove-Item Env:HTTP_PROXY,Env:HTTPS_PROXY -ErrorAction SilentlyContinue
$env:Path='F:\CodeEnv\flutter\bin;F:\AI\project\Temp\workspace\tmp;'+$env:Path
$env:PUB_HOSTED_URL='https://pub.dev'
flutter test test/grpc/playurl_test.dart
dart analyze lib/grpc/playurl.dart lib/pages/video/controller.dart lib/plugin/pl_player/controller.dart lib/plugin/pl_player/view/view.dart lib/pages/video/widgets/header_control.dart lib/utils/accounts/account_manager/account_mgr.dart lib/utils/accounts/grpc_headers.dart
```

完成标准：测试显示 `All tests passed!`，analyze 显示 `No issues found!`。测试前必须清掉代理环境变量，否则会报 `Invalid WebSocket upgrade request`。

## 步骤 4：构建 Windows 并归档

先按 [references/build.md](references/build.md) 生成 `pili_release.json`，再构建：

```powershell
cd F:\AI\project\Temp\piliplusE
Get-Process piliplus -ErrorAction SilentlyContinue   # 必须为空，否则先关闭旧进程
flutter build windows --release --dart-define-from-file=pili_release.json --no-pub
robocopy 'F:\AI\project\Temp\piliplusE\build\windows\x64\runner\Release' 'F:\AI\project\Temp\workspace\artifacts\windows' /MIR /NFL /NDL /NJH /NJS /NP
```

完成标准：构建输出 `✓ Built build\windows\x64\runner\Release\piliplus.exe`；robocopy 退出码 0–7；目标 `artifacts\windows\piliplus.exe` 与 `data` 目录为新时间。

## 步骤 5：构建 Android 并归档

先按 [references/build.md](references/build.md) 设置 `JAVA_HOME`/`ANDROID_HOME`、临时 `kotlin.incremental=false`，执行 `patch.ps1 android` 并处理 Windows 上的 `material_ui` 补丁问题，然后：

```powershell
cd F:\AI\project\Temp\piliplusE
$env:JAVA_HOME='F:\CodeEnv\AndroidStudio\jbr'
$env:ANDROID_HOME='F:\CodeEnv\AndroidStudioSDK'
flutter build apk --release --split-per-abi --dart-define-from-file=pili_release.json --no-pub
Copy-Item build\app\outputs\flutter-apk\app-*-release.apk 'F:\AI\project\Temp\workspace\artifacts\' -Force
```

构建较慢（约十几分钟）；使用后台任务或较长超时，不要中途判定失败。完成标准：输出三个 `✓ Built ...app-<abi>-release.apk`，`workspace\artifacts` 下三个 APK 都是新时间。

## 步骤 6：清理、更新文档与导出补丁

```powershell
cd F:\AI\project\Temp\piliplusE
git checkout -- pubspec.yaml android/gradle.properties
Remove-Item 'F:\AI\project\Temp\workspace\tmp\github_env.txt' -ErrorAction SilentlyContinue
git -C F:/CodeEnv/flutter reset --hard HEAD   # 让 SDK 回到干净版本
git status --short --branch
```

若本次同步改变了上游基线、Flutter 版本或提交数，更新 `AGENTS.md` 与 `F:\AI\project\Temp\workspace\patched\README.md` 中的对应信息并提交。最后导出补丁：

```powershell
$out = git format-patch origin/main..HEAD --stdout
[IO.File]::WriteAllText('F:\AI\project\Temp\workspace\patched\trial-quality.mbox', ($out -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
```

完成标准：仓库 `git status` 干净（构建产物与临时配置未进入 git），文档信息与实际一致，mbox 已更新。

## 失败时优先检查

- 测试/构建编译失败：Flutter SDK 是否在切换平台前重置，并执行了对应平台的 `patch.ps1`。
- 构建了旧产物：检查构建输出时间与 `artifacts` 目标文件时间，不能只看命令退出码。
- 详细环境路径、代理规则、Android material_ui 补丁、Flutter 升级步骤见 [references/build.md](references/build.md)。
