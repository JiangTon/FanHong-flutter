# 番红 · FanHong

> 一个番茄小说 + 短剧的桌面客户端：把 `fanqie-desktop` 的界面与阅读体验、`Fanqie-novel-Downloader` 的下载导出能力合成到一起，用 **Flutter** 重写。
>
> 非官方客户端，仅供个人学习与技术研究。使用前请阅读 [免责声明](#免责声明)。

Windows · macOS · Linux（同一套 Dart 代码，Android / iOS 可后续开启）

仓库地址：<https://github.com/JiangTon/FanHong-flutter>

---

## 这个项目做了什么

原目录下有两个项目，各有各的长处：

| 来源 | 长处 | 本项目保留了什么 |
| --- | --- | --- |
| `fanqie-desktop`（Tauri + React） | 界面与操作方式：暖白配色、侧栏、榜单发现页、连续章节流、翻页模式、目录抽屉、Aa 设置、摸鱼、段评 | 整体视觉与交互按它 1:1 重做；番茄 App / 网页接口、签名算法、正文缓存的实现逻辑也由它的 Rust 端移植为 Dart |
| `Fanqie-novel-Downloader` | 下载器能力：整本下载、TXT / EPUB 导出、本地书导入、备份恢复、多平台 | 离线整本下载、TXT / EPUB 导出、TXT / EPUB 导入、阅读数据备份与恢复、WebDAV 备份 |

合并后的客户端，一边能像桌面阅读器那样「打开就读」，一边能像下载器那样「整本存下来、导出成文件」。

---

## 功能

### 发现与搜索

- **发现页**：推荐榜 / 完本榜 / 巅峰榜 / 新书榜 四个一级榜，封面带排名角标，前三名用强调色
- **二级分类**：选中榜单后可继续按「全部 / 男频 / 女频 → 具体分类」筛选，切一次分类就换一批书；「全部」走番茄 App 书城榜单，具体分类走网页分类排行（可翻页）
- **分类书库**：单独的「分类」页签，男频 19 类 / 女频 18 类铺满换行，配合「阅读榜 / 新书榜」、
  「全部 / 已完结 / 连载中」、「榜单 / 字数」排序，一次加载 60 本再筛，像网页书库一样翻
- **完本榜的分类**：网页分类排行不接受完结筛选，所以往后多翻几页把完结挑出来（科幻末世这类分类一页能凑到 15 本，不再只有 3 本）
- **搜索**：支持书名、作者、`fanqienovel.com` 链接与书籍编号（链接或编号直接进详情页）；App 搜索失败自动回退网页搜索
- **搜作者**：结果里作者命中关键词时列出作者候选，点一下只看该作者的书
- **热搜与历史**：无关键词时展示番茄热搜榜与本地搜索历史，热词一点即搜；历史最多 12 条，可清空

### 书架

- **书架**：本地书架为主；扫码登录后与番茄云书架合并，本地进度更新时保留本地位置
- **历史**：番茄账号的阅读历史，含未加入书架、只点过封面的书；按阅读时间倒序，60 秒内切页不重复拉取
- **离线**：集中管理已下载的书，卡片显示进度与「离线」角标

### 阅读器

- **连续章节流**：读到章末自动接下一章，滚动时不打断
- **翻页模式**：按版心实测分页，横向翻页，跨章连续；页脚显示「第 x/y 页」
- **目录抽屉**：几千章也只渲染视口附近的行，可按章节名或序号搜索
- **书签**：`B` 或顶栏按钮给当前段落加书签，抽屉里有书签页
- **Aa 设置**：滚动 / 翻页、字号 14–28、行距、段距、首行缩进、版心宽度 600/720/900、宋体 / 黑体 / 楷体、跟随应用 / 象牙 / 纸张 / 夜间四种主题
- **沉浸阅读**：工具栏随滚动收起，鼠标移到上下边缘出现；`F` 全屏
- **进度**：记住章节与章内位置，右下角显示章序与本章进度
- **漫画**：图片章节按竖排展示，宽度可选「适应屏高 / 窄 / 中 / 宽」
- **键盘**：滚动模式 ↑↓ 滚动、←→ 换章、PageUp/PageDown/空格翻屏；翻页模式方向键翻页；`Esc` 退出

### 下载与导出（来自下载器）

- **离线整本**：详情页一键下载，正文、目录、详情都存本地，断网可读；连载更新后可「补下新增章节」；支持暂停 / 继续 / 删除
- **下载速度**：每批 30 章、间隔 800ms（实测 104 章 9.5 秒，1544 章约 2 分钟）；被限流时自动放慢，恢复后自动压回，掉章会补取
- **TXT 导出**：书名、作者、简介、分章正文，段首缩进
- **EPUB 导出**：标准 EPUB 2（`mimetype` 首个且不压缩、OPF、NCX、分章 XHTML、样式表），可直接导入阅读器
- **本地导入**：TXT（按「第 x 章 / Chapter N」自动分章）、EPUB（解析 OPF spine，按章节拆分）
- **备份与恢复**：书架、阅读进度、书签、阅读设置、外观打包成 zip；可导出到本地，也可通过 WebDAV 上传 / 拉取
- **导出记录**：下载页列出所有导出文件，一键定位或删除

### 听书

阅读页顶栏的耳机按钮打开听书条，与 `fanqie-desktop` 的听书条对齐：

- **音色**：真人主播在前、AI 朗读在后（AI 朗读支持多角色），默认挑 AI 朗读（主播通常比连载慢，新章往往还没录）
- **跟读**：按接口下发的句子时间轴高亮当前段落并滚动过去，翻页模式跳到对应页；刚手动翻过就不抢滚动
- **续章**：读完自动接下一章，正文跟着换章；也可以手动上/下一章
- **倍速**：0.75x ~ 2x，与音色一起记在设置里
- **缓存**：音频下载后解密存到 `cache/audio/`，重听同一章不再下载；设置里能看到占用并清理

两处与原实现不同，都是实测后必须改的：

1. **`playinfo` 只认 POST**，且请求里不能带 `iid` / `device_id`。原实现用 GET，现在会返回 200 + 空响应（看着像设备被作废）。见 `docs/API-NOTES.md` 8.1。
2. **音源是 CENC 加密的 Opus-in-MP4**。原实现在 `is_encrypt` 时直接报「暂不支持」，而现在几乎所有书都是加密的。这里自己解：`encryption_key` 走 spade 解码拿到 AES-128 密钥，再按 `senc` 里的每样本 IV 做 AES-CTR 解密，最后把 `enca` / `senc` / `saiz` / `saio` 这几个盒子就地改名成 `free`（体积与偏移都不变）。见 `data/services/cenc.dart`。

### 短剧

侧栏「短剧」入口，数据走**本机 hongguo-web 服务**（默认 `http://127.0.0.1:8787`）。

**首次使用：先双击项目根目录的 `启动短剧服务.bat`**，保持窗口打开，再进「短剧」页。
服务未启动时会显示明确提示，而不是一直转圈。（服务源码在 `D:\project\Fanqie\hongguo-web`，
也可用 Docker 部署，见该项目的 README。）

- **浏览**：分类推荐（24/页）+ 热门榜 / 真人剧 / 漫剧 / AI 剧，封面墙带评分、集数、名次角标，可翻页
- **搜索**：`/api/search`，题材词（总裁 / 重生 / 战神…）一点即搜
- **详情**：简介、集数、演员、标签，完整剧集列表（例如 78 集）
- **观看**：点「播放第一集」或某一集 → 调用服务的 `/api/play` 拿到播放地址 → 浏览器打开即播。
  签名、CENC 解密、VVC/HEVC 转码都在服务端完成，浏览器拿到的是标准 MP4 / HLS
- **边界**：桌面端不内嵌播放器，播放走系统浏览器；服务地址可用编译期常量
  `HONGGUO_BRIDGE_URL` 覆盖（默认 `http://127.0.0.1:8787`）

> 为什么改成走本地服务：Flutter 直连官网在部分 Windows 环境会被网络策略挂住，
> 页面永远停在骨架屏。改走本机 HTTP 后稳定，且顺带获得了服务端解密的播放地址。
> 详见 [接口实测记录 §11.1](./docs/API-NOTES.md)。

### 外观与账号

- 浅色 / 深色 / 跟随系统；暖象牙纸面 + 陶土橙，卡片比背景亮一档，靠发丝描边和很轻的阴影分层
- 版式统一走「衬线标题 + 无衬线正文」：页面标题、书封、章节名用宋体，控件与说明用黑体
- 首页是「今日编辑推荐 + 榜单分段 + 分类胶囊 + 封面墙」；搜索是「大搜索框 + 右侧热搜 / 最近搜索 + 横向结果行」
- 阅读器为纸面底色 + 悬浮毛玻璃工具条，右下角细环进度；听书条与设置面板同一套浮层语言
- 设计基准见 `design/ui-prototype.html`（可交互原型，逐屏对照实现）
- 番茄小说 App 扫码登录；登录后同步云书架、阅读历史与进度
- 无边框窗口，自绘窗口按钮，侧栏顶部可拖动

---

## 快捷键

| 位置 | 按键 | 作用 |
| --- | --- | --- |
| 阅读器 | `B` | 加 / 删当前段落的书签 |
| 阅读器 | `F` | 全屏 / 退出全屏 |
| 阅读器 | `Esc` | 关面板 → 关目录 → 返回 |
| 阅读器 | `←` `→` | 上一章 / 下一章（翻页模式下翻页） |
| 阅读器 | `PageUp` `PageDown` `空格` | 翻屏 / 翻页 |
| 摸鱼浮层 | `Esc` | 退出摸鱼 |
| 全局 | `Ctrl / ⌘ + K` | 跳到搜索 |

---

## 从源码运行

环境：Flutter 3.35+（本项目在 3.50 / Dart 3.14 上验证）、对应平台的桌面工具链。

```bash
git clone https://github.com/JiangTon/FanHong-flutter.git
cd FanHong-flutter
flutter pub get
flutter run -d windows      # 或 -d macos / -d linux
```

打包当前平台：

```bash
flutter build windows --release
flutter build macos --release
flutter build linux --release
```

图标由 `tool/gen_icon.dart` 从一张 logo 生成（三端尺寸 + 去白底）：

```bash
dart run tool/gen_icon.dart 你的logo.png
```

产物：

- Windows：`build/windows/x64/runner/Release/fanhong.exe`
- macOS：`build/macos/Build/Products/Release/fanhong.app`
- Linux：`build/linux/x64/release/bundle/`

### 开发文档

换机器继续改之前，先看这两份：

- [接口实测记录](./docs/API-NOTES.md) —— 三条请求通道、正文加密格式、搜索与榜单参数、`creationStatus` 语义、短剧卡片的两种结构、红果官网 SSR 数据源，以及「播放地址为什么拿不到」的完整失败清单（含两个开源红果项目的接口清单与 V5 签名复核）。每条都标了验证方式，接口变了照着复核。
- [开发与调试笔记](./docs/DEVELOPMENT.md) —— 环境与命令、测试时绕开本地代理与设备复用两个坑、15 个已修问题的根因、排障手册、已知限制与待办。

### 测试

```bash
flutter test
```

51 项常规测试（另有真实接口连通性检查，分散在 4 个文件、默认跳过），覆盖：


- **签名算法**：`x-argus` / `x-ladon` 与 Rust 参考实现逐字节一致（测试向量取自 `fanqie-desktop/src-tauri/testdata`）
- **正文解析**：`<p idx>` 段落与段评序号对齐、实体与空白清理
- **分页**：长正文分页后不丢字、顺序不变
- **导出**：TXT 内容完整；EPUB 的 `mimetype` 未压缩且位于首位、OPF / NCX / 分章齐全、正文正确转义
- **离线**：目录、详情、正文从 `offline/` 读取；断网可读
- **导入**：TXT 自动分章并落到本地书库
- **备份**：打包后删除本地文件，可完整回灌
- **界面**：主界面、四个页签、书架三选项卡、设置与关于弹窗均可正常渲染
- **异常输入**：残缺标签、纯文本正文不会让整章解析失败
- **布局**：发现页 / 搜索页 / 短剧页在 1200×800 与 900×620 下不溢出
- **数据迁移**：统计体积、整份复制并校验、重试跳过相同文件、拒绝相同/子目录/上级目录、恢复默认只清记录不动数据
- **官网接口**：`_ROUTER_DATA` 括号配对提取、字符串内花括号与转义引号、搜索 API 结果解析（video_data 字段族 / keyword 兜底 id / 去重）、官网字段序列化往返与旧 JSON 兼容
- **完结状态**：`creationStatus` 按番茄约定（0 = 已完结）解析，完本榜过滤生效

真实接口连通性检查（会联网，按需运行）：

```bash
FANQIE_LIVE=1 flutter test test/live_api_test.dart        # 搜索 → 目录 → 正文 → 解析
FANQIE_LIVE=1 flutter test test/discover_live_test.dart   # 四个榜单 / 二级分类 / 热词 / 搜索
FANQIE_LIVE=1 flutter test test/drama_live_test.dart      # 本地短剧服务：健康检查 → 首页 → 榜单 → 搜索 → 详情 → 播放地址（需先启动服务）
FANQIE_LIVE=1 flutter test test/audio_live_test.dart      # 听书音色 / 时间轴 / 音源解密
```

用于排查签名、设备注册、榜单分类或网络问题；这些用例默认跳过，不影响日常 `flutter test`。

---

## 项目结构

```
lib/
├── main.dart                     启动：目录、设置、窗口、后台预热
├── app/
│   ├── app.dart                  MaterialApp、主题跟随外观、Provider 注入
│   ├── navigation.dart           页面跳转与全局导航键
│   └── shell.dart                侧栏 + 内容区 + 无边框窗口控制
├── core/
│   ├── net/http.dart             基于 dart:io 的极简 HTTP（可控重定向 / 编码）
│   ├── storage/paths.dart        数据目录约定（支持自定义位置）
│   ├── storage/data_location.dart 自定义目录的记录（location.json）
│   ├── storage/relocation.dart   数据迁移：测量、复制、校验、切换、回退
│   ├── storage/json_store.dart   JSON 读写（按路径串行）
│   ├── desktop_window.dart       窗口能力的安全封装（非桌面平台静默降级）
│   ├── platform.dart             打开目录、体积与时间格式化
│   └── jsons.dart                JS 风格的宽松取值（strOf / numOf / truthy）
├── data/
│   ├── models/                   Book / Chapter / 书架 / 设置 / 离线 / 书签
│   ├── sources/fanqie/
│   │   ├── crypto/               SM3、Simon、Speck、AES-CBC、x-argus / x-ladon、TTEncrypt
│   │   ├── app_api.dart          App 接口：设备注册 → 密钥交换 → 批量正文 → 搜索 → 段评
│   │   ├── web_api.dart          网页接口：详情、目录、分类排行、书城榜单、搜索兜底
│   │   ├── account_api.dart      扫码登录、云书架、阅读历史、进度同步
│   │   ├── drama_api.dart        短剧旧通道（番茄网关，UI 已不使用）
│   │   ├── hongguo_web_api.dart  红果官网直连（保留备查，UI 已不使用）
│   │   ├── hongguo_bridge_api.dart  本机 hongguo-web 服务：分类 / 榜单 / 搜索 / 详情 / 播放
│   │   ├── audio_api.dart        听书：音色、章节音频、句子时间轴
│   │   ├── crypto/spade.dart     听书密钥的 spade 解码
│   │   └── font_decode.dart      网页字体反爬解码表
│   ├── repositories/
│   │   ├── discover_repository.dart  榜单 × 二级分类的数据源编排
│   │   ├── search_history.dart       搜索历史
│   │   ├── drama_repository.dart     旧短剧通道缓存（UI 已不使用）
│   │   ├── hongguo_repository.dart   短剧服务取数与缓存
│   │   ├── chapter_repository.dart  正文解析、内存 + 磁盘缓存、优先级队列、预取
│   │   ├── catalog_repository.dart  详情 + 目录缓存（10 分钟 / 6 本）
│   │   ├── bookshelf_repository.dart 书架、进度、书签、云端合并
│   │   ├── offline_repository.dart  整本离线下载与状态机
│   │   ├── local_library.dart       TXT / EPUB 导入与本地书库
│   │   └── settings_repository.dart 外观、阅读设置、WebDAV
│   └── services/
│       ├── export_service.dart     TXT / EPUB 生成
│       └── backup_service.dart     本地 zip 与 WebDAV 备份
├── features/
│   ├── discover/ search/ bookshelf/ detail/
│   ├── reader/                   阅读页、分页视图、目录抽屉、Aa 面板
│   ├── drama/                    短剧列表、详情与选集
│   ├── reader/audio_bar.dart     听书条（播放、音色、倍速、续章）
│   ├── moyu/                     摸鱼浮层
│   ├── downloads/                下载与导出中心
│   ├── settings/ login/ about/
└── ui/
    ├── theme/                    设计变量与主题装配
    └── widgets/common.dart       按钮、封面、书卡、骨架屏、标签、Toast
```

设计上把「番茄接口」全部收在 `data/sources/fanqie/`，把「阅读器 / 下载器能力」收在 `data/repositories` 与 `data/services`。以后换别的书源、或把这套阅读与导出能力复用到别的项目，只需替换 `sources` 一层。

---

## 数据目录

**位置可以改**：设置 →「数据目录」→「更改数据目录」，选一个新文件夹即可。

- 迁移会把 `data / cache / offline / exports / imports` **整份复制**过去，核对文件数无误后才切换
- **原目录不会被删除**，确认新位置没问题后可以自己清理；想退回就点「恢复默认目录」
- 迁移完成后需要重启应用；弹窗里有「立即重启」按钮
- 真实位置记在默认目录下的 `location.json` 里，删掉它就等于回到默认目录
- 自定义目录失效时（U 盘拔了、目录被删）启动会自动回落到默认目录，不会卡在打不开

默认位置：Windows 上通常是 `%APPDATA%\com.fanqie\fanhong\`，
macOS 上是 `~/Library/Application Support/com.fanqie.fanhong/`，
Linux 上是 `~/.local/share/com.fanqie.fanhong/`。

```
data/        bookshelf.json、bookmarks.json、settings.json、appearance.json、
             account.json、device.json、webdav.json
cache/       章节正文缓存（上限 2000 章，启动时清理最旧的）
offline/     <书 id>/meta.json、catalog.json、chapters/<章节 id>.json
exports/     导出的 TXT / EPUB、备份 zip
imports/     导入的本地书
```

离线正文与正文缓存分开存放，缓存清理不会删掉下载过的书。

---

## 改名说明

1.5.0 起项目由「番茄故事 / Fanqie-story-flutter」更名为「番红 / FanHong-flutter」：

- 应用显示名：**番红**；可执行文件：`fanhong.exe`
- 数据目录：`%APPDATA%\com.fanqie\fanhong`。旧目录 `%APPDATA%\com.fanqie\fanqie_story`
  会在首次启动时自动复制过来（书架、离线包、登录状态都不会丢）
- GitHub 仓库：<https://github.com/JiangTon/FanHong-flutter>（旧链接会自动跳转）

---

## 已知差异与后续

- **听书**：已实现（真人主播 + AI 朗读、按时间轴跟读、自动续章）。个别 Windows 版本缺少 Opus 解码器时会提示换音色
- **段评**：读接口（段落评论数、评论列表、回复）已在 `app_api.dart` 中实现，界面尚未接入，阅读页暂不显示气泡
- **搜索 tab**：fanqie-assistant 使用的 `/bookapi/search/tab/v`（综合 / 听书 / 漫画 + 筛选器）在 anonymous 设备下返回空响应，暂未接入；当前用 `/bookapi/search/page/v` 分页搜索
- **短剧服务**：短剧页依赖本机 hongguo-web 服务（双击 `启动短剧服务.bat`）；服务未启动时会显示提示。应用内不内嵌播放器，播放走系统浏览器打开本地流地址（服务端已完成签名/解密/转码）
- **摸鱼**：桌面端原生「透明独立小窗」需要多窗口能力，这里用**同窗口浮层**实现同样的操作方式（只显示正文、可调底色透明度与字号、窗口置顶、`Esc` 退出）；悬停出现的控制条与右下角改尺寸都保留了
- **多语言**：下载器支持中 / 英 / 俄，本项目目前只有中文

---

## 第三方与许可

本项目基于以下开源项目的工作：

| 项目 | 许可 | 用途 |
| --- | --- | --- |
| [MoYiC6/fanqie-desktop](https://github.com/MoYiC6/fanqie-desktop) | MIT | 界面与交互设计蓝本；App / 网页接口、签名与正文解密逻辑由其 Rust 实现移植 |
| [POf-L/Fanqie-novel-Downloader](https://github.com/POf-L/Fanqie-novel-Downloader) | 见其仓库 | 下载、导出、导入、备份与短剧入口的产品形态参考 |
| [Jees996/fanqie-novel-downloader](https://github.com/Jees996/fanqie-novel-downloader) | MIT | 番茄 App 网关的设备注册、密钥交换与正文 AES 解密流程 |
| [naiyQAQ/fanqie-assistant](https://github.com/naiyQAQ/fanqie-assistant) | GPL-3.0 | 上述项目的网关签名与加解密算法参考 |

详见 [THIRD_PARTY_NOTICES.md](./THIRD_PARTY_NOTICES.md)。本项目以 [MIT](./LICENSE) 发布。

---

## 免责声明

本项目为**非官方**第三方客户端，与番茄小说及北京字节跳动科技有限公司无任何关联。

不存储、不分发任何小说内容，所有数据均由使用者设备直接向官方服务器请求。仅供个人学习与技术研究，**严禁用于商业用途或批量抓取、传播受版权保护的内容**。请支持正版，支持作者。使用本项目产生的一切后果由使用者自行承担。
