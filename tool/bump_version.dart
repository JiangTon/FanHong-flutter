/// 版本号迭代：一次改多处，避免 pubspec、界面显示和安装包各说各话。
/// 同步 `pubspec.yaml`、`lib/core/app_info.dart`、`windows/runner/Runner.rc`、`installer/FanHong.iss`。
///
/// 用法（在仓库根目录执行）：
///   dart run tool/bump_version.dart minor     # 新功能：1.5.0 → 1.6.0
///   dart run tool/bump_version.dart patch     # 只修 bug：1.5.0 → 1.5.1
///   dart run tool/bump_version.dart major     # 大改版：1.5.0 → 2.0.0
///   dart run tool/bump_version.dart build     # 只加构建号：+2 → +3
///   加 -n / --dry-run 只打印不写盘
///
/// 规则：`+N` 构建号每次都会 +1；主/次/修订号只动被指定的那一位，
/// 低位清零（minor 会把 patch 归零）。
library;

import 'dart:io';

const List<String> _kinds = ['major', 'minor', 'patch', 'build'];

void main(List<String> args) {
  final dry = args.any((a) => a == '-n' || a == '--dry-run');
  final kind = args.firstWhere((a) => !a.startsWith('-'), orElse: () => 'patch').toLowerCase();

  if (!_kinds.contains(kind)) {
    stderr.writeln('未知的类型：$kind，可选 ${_kinds.join(' / ')}');
    exit(64);
  }

  final pubspec = File('pubspec.yaml');
  final appInfo = File('lib/core/app_info.dart');
  if (!pubspec.existsSync() || !appInfo.existsSync()) {
    stderr.writeln('请在仓库根目录执行（需要 pubspec.yaml 与 lib/core/app_info.dart）');
    exit(66);
  }

  final pubText = pubspec.readAsStringSync();
  // 行尾只吃空格/制表符：用 \s 会把换行一起吞掉，回写时下一行就贴上来了
  final versionRe = RegExp(r'^version:[ \t]*(\d+)\.(\d+)\.(\d+)\+(\d+)[ \t]*$', multiLine: true);
  final match = versionRe.firstMatch(pubText);
  if (match == null) {
    stderr.writeln('pubspec.yaml 里没找到 version: x.y.z+n');
    exit(65);
  }

  var major = int.parse(match.group(1)!);
  var minor = int.parse(match.group(2)!);
  var patch = int.parse(match.group(3)!);
  final build = int.parse(match.group(4)!);

  switch (kind) {
    case 'major':
      major += 1;
      minor = 0;
      patch = 0;
    case 'minor':
      minor += 1;
      patch = 0;
    case 'patch':
      patch += 1;
    case 'build':
      break;
  }
  final nextBuild = build + 1;
  final nextVersion = '$major.$minor.$patch';
  final next = '$nextVersion+$nextBuild';

  var infoText = appInfo.readAsStringSync();
  final versionConst = RegExp(r"const String appVersion = '\d+\.\d+\.\d+';");
  final buildConst = RegExp(r"const String appBuildNumber = '\d+';");
  if (!versionConst.hasMatch(infoText) || !buildConst.hasMatch(infoText)) {
    stderr.writeln('lib/core/app_info.dart 里的 appVersion / appBuildNumber 常量不见了');
    exit(65);
  }
  infoText = infoText
      .replaceFirst(versionConst, "const String appVersion = '$nextVersion';")
      .replaceFirst(buildConst, "const String appBuildNumber = '$nextBuild';");

  final old = '${match.group(1)}.${match.group(2)}.${match.group(3)}+${match.group(4)}';
  stdout.writeln('版本：$old → $next');

  if (dry) {
    stdout.writeln('dry-run：未写入，去掉 -n 才会真正修改上面的文件');
    return;
  }

  pubspec.writeAsStringSync(pubText.replaceFirst(versionRe, 'version: $next'));
  appInfo.writeAsStringSync(infoText);

  // Windows 资源里的回退版本（构建时 CMake 会用 FLUTTER_VERSION 覆盖，
  // 但保持同步可以避免别人直接读 Runner.rc 时看到旧版本）
  final rc = File('windows/runner/Runner.rc');
  if (rc.existsSync()) {
    var rcText = rc.readAsStringSync();
    rcText = rcText
        .replaceFirst(
          RegExp(r'#define VERSION_AS_NUMBER \d+,\d+,\d+,\d+'),
          '#define VERSION_AS_NUMBER $major,$minor,$patch,$nextBuild',
        )
        .replaceFirst(
          RegExp(r'#define VERSION_AS_STRING "\d+\.\d+\.\d+"'),
          '#define VERSION_AS_STRING "$nextVersion"',
        );
    rc.writeAsStringSync(rcText);
    stdout.writeln('已写入 pubspec.yaml、lib/core/app_info.dart、windows/runner/Runner.rc');
  } else {
    stdout.writeln('已写入 pubspec.yaml、lib/core/app_info.dart');
  }

  // Inno Setup 安装包脚本里的版本号：跟 pubspec 保持一致，免得每次打包忘改
  final iss = File('installer/FanHong.iss');
  if (iss.existsSync()) {
    final issText = iss.readAsStringSync();
    final issRe = RegExp(r'#define MyAppVersion\s+"\d+\.\d+\.\d+"');
    if (issRe.hasMatch(issText)) {
      iss.writeAsStringSync(issText.replaceFirst(issRe, '#define MyAppVersion   "$nextVersion"'));
      stdout.writeln('已同步 installer/FanHong.iss 的 MyAppVersion = $nextVersion');
    }
  }
  stdout.writeln('下一步：flutter build windows --release（关于弹窗会显示 v$nextVersion 与新的构建时间）');
}
