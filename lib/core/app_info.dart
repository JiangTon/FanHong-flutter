/// 应用元信息。
///
/// 版本号只在这里和 `pubspec.yaml` 各写一次：pubspec 决定安装包 / exe 元数据，
/// 这里决定界面显示，改版本时两处一起改。
library;

const String appName = '番红';

/// 对外版本号
const String appVersion = '2.2.0';

/// 构建号（pubspec 里 `+` 后面那个）
const String appBuildNumber = '11';

/// 界面上的短标签
const String appVersionLabel = 'v$appVersion';
