# 第三方声明

本项目在设计与实现上参考、移植了以下开源项目的工作，在此致谢。

## fanqie-desktop

- 仓库：https://github.com/MoYiC6/fanqie-desktop
- 许可：MIT
- 用途：
  - `lib/ui/theme/tokens.dart`、`lib/features/**` 的配色、排版与交互流程，依据其 `src/styles/index.css` 与 React 页面重做；
  - `lib/data/sources/fanqie/app_api.dart`、`web_api.dart`、`account_api.dart`、`crypto/**` 由其 `src-tauri/src/*.rs` 移植为 Dart，包括设备注册、密钥交换、x-argus / x-ladon 签名、正文 AES 解密、目录与榜单解析、扫码登录与云书架；
  - `test/crypto_test.dart` 中的期望值直接采用其 `src-tauri/testdata/argus.txt` 与 `ladon.txt`。

原项目版权归其作者所有，MIT 许可全文见其仓库 `LICENSE`。

## Fanqie-novel-Downloader

- 仓库：https://github.com/POf-L/Fanqie-novel-Downloader
- 用途：产品形态参考——整本离线、TXT / EPUB 导出、本地书导入、书架与阅读历史、备份与恢复。
- 本项目未直接复制其源代码；其仓库未在此副本中提供源码，实现为依据公开功能描述重新编写。

## fanqie-novel-downloader（Jees996）

- 仓库：https://github.com/Jees996/fanqie-novel-downloader
- 许可：MIT
- 用途：番茄 App 网关的设备注册、密钥交换、正文解密流程的原始实现，经 fanqie-desktop 间接参考。

## fanqie-assistant（naiyQAQ）

- 仓库：https://github.com/naiyQAQ/fanqie-assistant
- 许可：GPL-3.0
- 用途：网关签名与加解密算法的公开实现参考。

## 依赖

Flutter、provider、crypto、pointycastle、path_provider、file_selector、url_launcher、window_manager、archive、xml，
各自遵循其仓库中的开源许可。

---

本项目不包含、不存储、不分发任何小说正文；所有内容均由使用者设备在运行时向官方服务器请求。
