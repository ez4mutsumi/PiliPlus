# PiliPlus 维护环境与构建细节

仓库根 `AGENTS.md` 是环境说明的总来源；本文件补充 skill 流程中需要直接照做的命令和 Windows 特有问题。

## 通用环境

- 仓库：`F:\AI\project\Temp\piliplusE`，分支 `feat/trial-quality`。
- Flutter SDK：`F:\CodeEnv\flutter`（当前 3.50.3 / Dart 3.14.3，具体版本以 `pubspec.yaml` 的 `flutter:` 为准）。
- 工作区：`F:\AI\project\Temp\workspace`（`tmp/` 临时、`artifacts/` 产物、`patched/` 补丁）。
- PATH 需要包含：`F:\CodeEnv\flutter\bin` 与 `F:\AI\project\Temp\workspace\tmp`（提供 `nuget.exe`）。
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
$env:Path='F:\CodeEnv\flutter\bin;F:\AI\project\Temp\workspace\tmp;'+$env:Path
$env:PUB_HOSTED_URL='https://pub.dev'
$env:GITHUB_WORKSPACE='F:/AI/project/Temp/piliplusE'
$env:FLUTTER_ROOT='F:/CodeEnv/flutter'
$env:HTTP_PROXY='http://127.0.0.1:10808'; $env:HTTPS_PROXY='http://127.0.0.1:10808'
```

切换平台前必须重置 SDK：`git -C F:/CodeEnv/flutter reset --hard HEAD`。`patch.ps1 android` 内部会自动 reset，`patch.ps1 windows` 不会。

- Windows：`pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/patch.ps1 windows`
- Android：`pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/patch.ps1 android`

补丁完成后测试/构建前清掉 `HTTP_PROXY`、`HTTPS_PROXY`（Flutter test 的 VM service 走本机 WebSocket）。

## Android 的 material_ui 补丁（Windows 上必做）

`patch.ps1 android` 在 Windows 上会查找 `~/.pub-cache`，但本机 pub 缓存在 `%LOCALAPPDATA%\Pub\Cache`。因此它会在应用完 Flutter SDK 补丁后报 `material_ui package not found in pub cache`；这是已知脚本问题，接着手动执行：

```powershell
$cache = "$env:LOCALAPPDATA\Pub\Cache\hosted\pub.dev"
$mui = Get-ChildItem $cache -Directory | Where-Object { $_.Name -like 'material_ui-*' } | Select-Object -Last 1
if (-not $mui) { throw 'material_ui not found' }
Remove-Item -LiteralPath $mui.FullName -Recurse -Force
flutter pub get
$mui = Get-ChildItem $cache -Directory | Where-Object { $_.Name -like 'material_ui-*' } | Select-Object -Last 1
Get-ChildItem 'F:\AI\project\Temp\piliplusE\lib\scripts\material' -Filter *.patch | ForEach-Object {
  (Get-Content $_.FullName -Raw) -replace "`r`n", "`n" | Set-Content -NoNewline $_.FullName
}
Push-Location $mui.FullName
$patches = @('modal_barrier_material.patch','navigation_drawer.patch','popup_menu.patch','fab.patch','text_field.patch','scaffold.patch','tabs.patch','hero_controller.patch','bottom_sheet_android.patch')
foreach ($p in $patches) {
  git apply "F:/AI/project/Temp/piliplusE/lib/scripts/material/$p"
  if ($LASTEXITCODE -ne 0) { throw "failed: $p" }
}
Pop-Location
```

若上游已修复 `patch.ps1` 的 `~/.pub-cache` 路径问题，可跳过此手动步骤。

## 构建元数据与 Android 临时配置

`build.ps1` 会生成 `pili_release.json` 并临时修改 `pubspec.yaml` 的版本号；两个平台都构建完后再还原：

```powershell
$env:GITHUB_ENV='F:/AI/project/Temp/workspace/tmp/github_env.txt'
pwsh -NoProfile -ExecutionPolicy Bypass -File lib/scripts/build.ps1
```

Android 构建前临时追加，构建后 `git checkout -- android/gradle.properties` 还原：

```powershell
Add-Content -Path android/gradle.properties -Value 'kotlin.incremental=false' -Encoding ascii
```

## 常见错误

- `Invalid WebSocket upgrade request`：跑 `flutter test` 时仍在代理环境变量下，清掉 `HTTP_PROXY` / `HTTPS_PROXY`。
- `MSB3027` / `WebView2Loader.dll` 被占用：旧的 `piliplus.exe` 在运行，先结束进程。
- 构建后产物时间没有变化：说明没有真正生成新产物，检查构建日志和输出路径，不要仅凭退出码判定成功。
- Android 构建很慢（约十几分钟）：使用后台任务或长超时，等待完成。
- 如果 pub cache 里的 git 依赖大量缺失：在对应缓存仓库执行 `git checkout -- .`；本机已配置 `core.longpaths true`。
- 需要确认空降助手时：主线 `e80cf062c` 已切默认服务器 `https://bsb.prts.cc`，`0a095bd27`（PR #3712）已修复 HTTP/2 下 `http/1.1` 协商；rebase 会自动带入，无需另行移植。
