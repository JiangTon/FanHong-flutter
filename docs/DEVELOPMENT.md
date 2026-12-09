# 开发与调试笔记

> 这份文档是给「换一台机器继续改」准备的：环境怎么搭、命令怎么跑、踩过哪些坑、
> 哪些东西看着能用其实是坏的。接口细节在 [API-NOTES.md](./API-NOTES.md)。

---

## 1. 环境

| 项 | 版本 / 说明 |
| --- | --- |
| Flutter | 3.50.1 stable（`Dart SDK ^3.9.0`，见 `pubspec.yaml`） |
| 平台 | Windows 10/11（需要 VS「使用 C++ 的桌面开发」）、macOS、Linux |
| 依赖镜像 | `PUB_HOSTED_URL=https://pub.flutter-io.cn`（国内网络） |

```bash
flutter pub get
flutter run -d windows
```

首次启动会自动注册设备（写入 `data/device.json`），大约 3–5 秒；期间界面能显示，取正文会稍慢。

打包：

```bash
flutter build windows --release   # build/windows/x64/runner/Release/
```

---

## 2. 跑测试

```bash
flutter test                 # 62 项，纯离线，不联网
```

联网的检查默认跳过，需要手动开：

```bash
FANQIE_LIVE=1 flutter test test/live_api_test.dart        # 搜索 → 目录 → 正文 → 解析
FANQIE_LIVE=1 flutter test test/discover_live_test.dart   # 榜单 / 二级分类 / 热词 / 搜索
FANQIE_LIVE=1 flutter test test/audio_live_test.dart      # 听书：音色 → 音频 → 时间轴 → 解密落盘
```

### 坑 1：本地代理会让 `flutter test` 挂掉

开发机如果设了 `HTTP_PROXY=127.0.0.1:xxxx`，测试进程会走代理，`flutter test` 直接连接失败（表现是「Test failed to load」或超时）。跑测试时把代理摘掉：

```bash
env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy \
    NO_PROXY=127.0.0.1,localhost flutter test
```

### 坑 2：live 测试不要复用 App 端的 `device.json`

榜单走 `fanqienovel.com/reading` 同源口，**App 网关注册过的设备在这里会返回空响应**。
`discover_live_test.dart` 里特意没有复制 `FANQIE_DEVICE_JSON`，让它自己注册一台——不要"优化"掉这一步。

### 坑 3：exe 的时间戳不代表代码是新的

Windows 上 `fanhong.exe` 只是外壳：

- Release 的 Dart 代码在 `build/windows/x64/runner/Release/data/app.so`
- Debug 的 Dart 代码在 `build/windows/x64/runner/Debug/data/flutter_assets/kernel_blob.bin`

判断有没有重新构建，看这两个文件的时间，不是看 exe。曾经因为看 exe 时间误判「已经是最新构建」，结果跑的是旧逻辑。

`fanhong.exe` 的时间常年不变（CMake 只在 runner 源码改动时才重新链接），所以现在**关于弹窗里直接显示构建时间**：取 `data/app.so` 的修改时间，格式 `构建于 2026-12-03 11:40 · Windows`。打开关于就能确认手里这份是不是刚构建的。

改完界面的标准流程：

```bash
flutter build windows --release
# 确认 app.so 时间是刚才
ls -l build/windows/x64/runner/Release/data/app.so
# 直接跑这个路径，别拷 exe 单独运行（缺 data/ 会起不来）
build/windows/x64/runner/Release/fanhong.exe
```

如果构建时应用还开着，Windows 会锁住 `app.so` 导致写入失败；先退出应用再构建。

### 坑 4：改名 / 换路径后 CMake 缓存会指向旧目录

`build/windows/x64/CMakeCache.txt` 里记着生成时的绝对路径。项目从
`Fanqie-story-flutter` 改名成 `FanHong-flutter` 后，直接 build 会报：

```
CMake Error: The current CMakeCache.txt directory ... is different than the directory
... where CMakeCache.txt was created.
CMake Error: The source ".../windows/CMakeLists.txt" does not match the source ... used to generate cache.
```

清掉 `build/windows` 重新生成即可。注意目录里有几百个文件，直接 `rm -rf` 可能被
批量删除保护拦下，改用**改名备份**更稳妥：

```bash
mv build/windows build/windows_old_cmake_backup
flutter build windows --release
```

---

## 3. 分层与改动落点

```
lib/
├── app/            外壳、导航、主题注入
├── core/           HTTP、路径、JSON 存储、窗口封装、JS 风格取值
├── data/
│   ├── models/     Book / Chapter / Drama / 设置 / 离线
│   ├── sources/fanqie/   ← 只有这一层跟番茄有关
│   ├── repositories/     阅读、书架、离线、搜索、数据源编排
│   └── services/         导出、备份
├── features/       按页面拆
└── ui/             设计变量、主题、通用组件
```

设计约束：**换书源只替换 `data/sources/fanqie` 一层**。所以：

- 不要把接口字段泄漏到 `features/`（页面只认 model）
- 不要让 `sources` 依赖 `repositories`
- 新增接口先落在 `sources`，再往上包仓库层缓存

---

## 3.1 界面：设计语言与改动落点

界面按 `design/ui-prototype.html` 的可交互原型实现，改样式时优先动令牌和通用组件，而不是逐页调数值。

```
ui/theme/tokens.dart   颜色 / 圆角 / 阴影 / 字体族 / 侧栏宽度
ui/theme/app_theme.dart  ThemeData 装配 + serifStyle / uiStyle / monoStyle / eyebrowStyle
ui/widgets/common.dart  AppButton / IconButton / BookCover / BookCard / RankBookCard /
                        SegControl / PillTab / CardBox / PageHeader / SectionHeader /
                        ProgressBar / RingProgress / EmptyState / showToast
```

约定：

- **层次靠表面**：`bgPrimary` 是页面底色，`bgCard` 比它亮，`bgCardAlt` 是卡片里的浅槽。不要用大块深色区分区块。
- **描边只有两档**：`border`（发丝线，分割用）、`borderStrong`（控件外框）。阴影用 `shadowSm / shadowMd / shadowLg`，不要手写 BoxShadow。
- **强调色只出现在主操作和选中态**：主按钮是 `accentGradient` 竖向渐变，次按钮是白底 + 描边 + 极轻阴影，其余一律 ghosts。
- **字体分工**：标题 / 书名 / 章节名用 `serifStyle`，控件与正文用 `uiStyle`，数字对齐用 `monoStyle`（同族 tabular figures，不混排 mono 字族，避免缺字）。
- **页面骨架**：`PageHeader`（衬线标题 + 弱说明 + 右侧操作）→ 内容。滚动内容用 `CustomScrollView` + Sliver，骨架屏放 `SliverToBoxAdapter`（不要塞进 `SliverFillRemaining`，它会查子组件的 intrinsic 高度，`LayoutBuilder` 会直接抛异常）。
- **封面兜底**：没有网图时按书名哈希取 10 套渐变之一，把书名与作者印在封面上；左上角压了排名角标时传 `contentTopInset` 让文字避开。
- **阅读器浮层**：顶栏 / 底栏用 `_Glass`（BackdropFilter + 半透明底色），不要在正文上加不透明条。
- **整页路由要自带窗口拖动区**：应用是 `titleBarStyle: hidden` 的无边框窗口，拖动 / 最小化 / 关闭全靠页面自己画。主界面（`app/shell.dart`）顶部有一条 32px 拖动热区 + `WindowButtons`，但 `Navigator.push` 推上来的整页会把它整个盖住。**每个新整页都要在顶部补一条**：

  ```dart
  Positioned(
    top: 0, left: 0, right: 112, height: 32,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent, // 让下面的返回按钮照样能点
      onPanStart: (_) => DesktopWindow.startDragging(),
      onDoubleTap: DesktopWindow.toggleMaximize,
    ),
  )
  ```

  `right: 112` 是给窗口按钮或页面自己的操作（如短剧详情的「复制编号」）留位置。目前补过的整页：阅读页、书籍详情、短剧详情、短剧播放器。弹窗（设置 / 登录 / 关于 / 命令面板）被模态遮罩盖住，仍然拖不动窗口，属于已知限制。

写测试时可以照 `test/pages_layout_test.dart` 的写法：固定 `view.physicalSize`，pump 目标页，最后 `expect(tester.takeException(), isNull)`，溢出会直接变成异常。

---

## 4. 几个关键机制

### 4.1 正文缓存与预取

`chapter_repository.dart`

- 内存 LRU + 磁盘 `cache/chapters/<itemId>.json`，上限 2000 章，启动时清理最旧
- 所有取正文的请求走一个**优先级队列**：阅读（前台）插队到预取/下载（后台）之前，但两次请求间隔仍按最后一次算（≥6 秒）
- 预取不再一章一次请求，而是把后面几章合成一次批量（接口单批 30 章）

### 4.2 离线

`offline_repository.dart`：`offline/<bookId>/meta.json` + `catalog.json` + `chapters/*.json`。
读正文时优先离线包 → 本地导入 → 缓存 → 网络。断网只影响「没下载过的章节」。

### 4.3 下载节奏（决定下载快慢的唯一地方）

`app_api.dart` 的两个参数决定整本下载速度：

| 参数 | 值 | 依据 |
| --- | --- | --- |
| `_batchSize` | 30 | 接口单次上限 |
| `_baseInterval` | 800ms | 实测 600ms 起不掉章，800ms 留余量 |
| `maxConcurrent` | 6 | 只是防止连接堆积，不是提速手段 |

自适应逻辑：一批拿到内容 → 连成功 5 次把间隔压回 800ms；一批全空 → 间隔 ×1.6（上限 5 秒）。
失败章节进下一轮补取（第 1 轮等 3 秒，第 2 轮等 6 秒），所以偶发限流不会变成永久缺章。

**不要**试图靠并发提速：实测同设备并发 2 路、间隔 700ms 时 104 章只成功 63 章。
真正还能提速的只有多设备轮换。

### 4.4 数据目录（可改）

- 启动时 `AppPaths.init()` 先读**默认目录**下的 `location.json`，指到哪就用哪
- 自定义目录不可写/被删 → 自动回落默认目录并清掉标记（不会卡在打不开）
- 迁移 = 复制 `data/cache/offline/exports/imports` → 校验文件数 → 才写 `location.json`
- **只复制不删除**，原目录留着；「恢复默认目录」只删记录，不动数据

手工验证：

```bash
# 指到临时目录，启动后应该看到它自动建出五个子目录
echo '{"root":"D:/tmp_fq_data"}' > "%APPDATA%\com.fanqie\fanhong\location.json"

# 恢复
del "%APPDATA%\com.fanqie\fanhong\location.json"
```

---

## 5. 改动脉络

理解「哪些是后加的」比读代码快：

1. **合并两个项目**：以 `fanqie-desktop` 的界面与交互为骨架，把它的 Rust 接口层（设备注册、密钥交换、签名、正文解密）移植成 Dart；用 `Fanqie-novel-Downloader` 的产品形态（整本离线、TXT/EPUB 导出、本地导入、备份）补齐能力。
2. **先密码学、后界面**：先让 `x-argus` / `x-ladon` 与 Rust 实现逐字节对齐，再往上搭数据层。顺序反了会陷入「界面很好但取不到内容」。
3. **数据层**：正文解析 → 内存 + 磁盘缓存 → 请求优先级队列 → 离线包 → 导出 / 导入 / 备份。
4. **界面**：外壳（无边框窗口、自绘按钮）、发现、搜索、书架、详情、阅读器（续读流 / 翻页 / 目录 / Aa）、下载中心。
5. **发现页改版**：接 `fanqie-assistant` 暴露的 App 接口，从「11 个平铺榜单」改成「4 个一级榜 + 二级分类」；顺手挖出 `creationStatus` 语义反了这个 bug。
6. **短剧**：搜索 tab、详情、剧集目录、单集视频模型。播放地址确认拿不到，止步于信息层（原因见 API-NOTES 7.5）。
7. **数据目录可迁移**：`location.json` 记录落点，复制 → 校验 → 切换，失败不动原配置。
8. **交互修补**：二级分类由横滚改成换行铺满（原本右侧被裁）。
9. **下载提速**：原来「5 章一批 + 串行 + 每批硬等 6 秒」，1544 章要半小时；改成「30 章一批 + 800ms 间隔 + 失败退避」，104 章 9.5 秒、0 失败。依据见 API-NOTES 3.1。
10. **界面重做**：按 `design/ui-prototype.html` 把整站视觉统一到「暖象牙纸面 + 陶土橙」——重写令牌（新增 surface / 三级文字 / 两级描边 / 三档阴影）、通用组件（渐变主按钮、分段控件、卡片、封面兜底、环形进度）、侧栏（选中态白卡 + 左侧竖条 + 计数角标）、发现页（编辑推荐首屏 + 榜单分段 + 分类胶囊）、搜索（大搜索框 + 右侧热搜 + 横向结果行）、书架（接着读大卡）、详情（目录改网格）、阅读器（悬浮毛玻璃工具条 + 环形进度）。原「分类书库」作为第五个分段保留，功能没丢。
11. **听书**：按 fanqie-desktop 的听书条做（音色 / 跟读 / 续章 / 倍速），但数据层两处必须改——playinfo 现在是 POST 且不能带设备参数，音源是 CENC 加密的 Opus-in-MP4，于是顺带写了一个 MP4 盒子解析 + AES-CTR 解密器。见 API-NOTES 8。
12. **红果官网 SSR 接入（v1.6.0）**：从 `hongguoTV` / `hongguo-drama` 两个开源项目里摸清接口清单，
    确认「官网 SSR 可用、App 播放签名不可用」。新增 `hongguo_web_api.dart`（分类 / 榜单 / 详情，
    纯 HTTP GET 无签名）+ `hongguo_repository.dart`，短剧页改用它做主数据源，
    详情页加「在浏览器打开官方播放页」。详见 API-NOTES §11.1。
13. **短剧数据全量切到红果 + 去掉页面副标题（v1.7.0）**：用户要求短剧页所有数据（含搜索）都走
    hongguoduanju.com。从 `hongguo-drama/src/native/hongguo-search.js` 找到官网搜索 API
    `/api/search/result`，实测可用（10 条/页、带分页）。`HongguoWebApi.search()` +
    `parseSearchPayload()`（可单测）；短剧页搜索/翻页、详情页选集全部走官网，
    移除 UI 对 `DramaApi` / `DramaRepository` 的依赖。同时按反馈把**所有页面标题下的副标题行**
    （PageHeader.subtitle）去掉，只留标题本身；列表项里的 subtitle 保留。
14. **修复骨架屏死锁 + 播放内置（v1.8.0 → v1.9.0）**：用户反馈短剧页一直停在骨架屏。
    排查发现 `HongguoRepository._loadPage` 的 `_inflight` 去重自锁（`whenComplete` 挂起），
    与代理、官网均无关；去掉去重后 68ms 完成。期间曾按用户要求短暂改走 hongguo-web
    本地服务，随后找到官网网页播放通道 `POST /api/video/protected/fallback-play-info`
    （返回明文 MP4，无需签名），于是**把外部服务彻底去掉**，数据 + 播放全部内置直连官网。
    `HongguoWebApi.playUrl(vid)` 就是这条通道，删除了 bridge 与启动脚本。详见 API-NOTES §11.2。
15. **内置播放器（v1.10.0）**：用户要求播放不外跳浏览器。加 `media_kit` + `media_kit_video` +
    `media_kit_libs_windows_video`（libmpv-2.dll 构建时自动下载到 Release），
    新增 `features/drama/drama_player_page.dart`（进度/倍速/上下集/快捷键），
    详情页播放入口改为跳内置播放页。实测 Windows 上 libmpv 能解析并播放官网直链。
16. **移除短剧功能（v2.0.0）**：决定专注小说，短剧整体删除——`features/drama/`、data 层
    `drama` / `hongguo` 系列、shell 的短剧 tab、相关测试与依赖（media_kit 三个包，连带 13 个
    传递依赖一并清掉）。接口调研存档保留在 API-NOTES §7 / §11，以后重启短剧功能时先看那里。
17. **移除摸鱼浮层（2026-12-09）**：摸鱼和阅读器各有一套滚动与进度逻辑，摸鱼这边从来不写
    进度，读过的位置退出就丢。与其在两处维护同一套逻辑，不如只留阅读器——删除
    `features/moyu/`、`navigation.openMoyu`、阅读页工具条上的「摸鱼」按钮，以及只为它存在的
    `DesktopWindow.startResizingBottomRight` / `setAlwaysOnTop`。
18. **短剧回归（v2.2 ~ v2.4）**：v2.0 删掉的短剧又接了回来，但换了数据通道——不再碰番茄
    App 的播放签名（那条路拿不到地址），改走红果官网 SSR + 网页播放通道，拿到明文 MP4 交给
    media_kit。落地顺序：M1 数据层（`hongguo_web_api.dart` / `hongguo_repository.dart`）→
    M2-M4 页签、详情、内置播放。原 `drama_api.dart` / `drama_repository.dart` 保留但没接 UI。

## 6. 已修问题清单（按调试顺序）

这些坑都踩过并修好了，列出来是为了别重复踩。

| # | 现象 | 根因 | 修法 |
| --- | --- | --- | --- |
| 1 | 阅读页必抛 `FormatException: Invalid group` | Dart 的 `RegExp` 不支持 `(?is)` 内联标志 | 改成 `caseSensitive: false, dotAll: true` 构造参数（全项目 7 处） |
| 2 | 正文解析万一再遇到怪标记就整章失败 | 解析只有一条正则路径 | 加「逐字符去标签」的朴素兜底，宁少排版不整章判死 |
| 3 | 启动时书架读三次盘 | 外壳 / 书架页 / 登录回调各调一次 `load()` | 加 3 秒去重窗口 |
| 4 | 登录成功后偶发「setState after dispose」 | Toast 用了已关闭弹窗的 context | 改用根导航 `rootNavigatorKey.currentContext` |
| 5 | 云端书架失败变成未捕获异常 | `load()` 内直接 await sync | try/catch 包住，只打日志 |
| 6 | 连续阅读时每章都要等 6 秒 | 预取一章一请求，排在限流后面 | 预取合批 + 后台低优先级 |
| 7 | 长章节滚动卡 | 每次滚动 setState 重建整页正文 | 章内进度改 `ValueNotifier` 局部刷新 |
| 8 | 数据目录出现 `fanhong\fanhong` | `path_provider` 已按应用隔离，又套了一层 | 直接用 `getApplicationSupportDirectory()` |
| 9 | 详情页把连载书写成「已完结」，完本榜过滤后一本不剩 | `creationStatus` 语义反了（0 其实是完结） | 用书页 HTML 的「连载中/已完结」逐本核对后改正 |
| 10 | 完本榜按分类过滤后翻页重复请求同一页 | 用 `books.length` 推算页码，过滤后长度会变 | 单独记 `_sourcePage`，按源页计数 |
| 11 | 短剧搜索 9 部只显示 1 部 | `video_data` 是**数组**，且存在两套字段名 | 取 `first`，并兼容 `series_*` 与 `title/cover/sub_title` 两套 |
| 12 | 二级分类只能看到前 8 个，右边被裁 | 单行横向滚动，无滚动提示 | 性别一行、分类 `Wrap` 换行铺开 |
| 13 | Windows 构建报代码页错误 | `main.cpp` 里有中文注释 | 标题用 `\uXXXX` 转义，注释改英文 |
| 14 | 图表/截图验证不了界面 | 这台机器的虚拟显卡下 GDI 抓不到 Flutter 内容（模板应用也空白） | 改用 widget 测试 + `LayoutBuilder` 断言，不依赖截图 |
| 15 | `git push` 报 `CRYPT_E_NO_REVOCATION_CHECK` | 网络环境无法校验证书吊销列表 | 改用 SSH（`git@github.com:...`），本机 key 已绑定 |
| 16 | 整本下载极慢（1544 章约半小时） | 5 章一批、串行、每批硬等 6 秒；且下载占着串行通道会把阅读卡住 | 30 章一批 + 800ms 自适应间隔 + 下载不再走阅读的串行通道（见 4.3） |
| 17 | 完本榜 + 分类只剩 3~5 本 | 网页分类排行不支持完结筛选（`creation_status`/`is_finish` 全被忽略），一页 30 本里只有零星完结，过滤后就没剩几本 | 完本榜分类改为多页聚合（最多 5 页）凑够 12 本；分类页另做客户端筛选 |
| 18 | 听书接口返回 200 + 空响应 | 原实现用 GET 调 `/reader/audio/playinfo/`，且请求带 `iid`/`device_id`；现在的服务端两种都要空响应 | 改成 POST + JSON 体，且只留 `aid`/`app_name`/`device_platform` 三个参数（`AppApi.rawAppPost(anonymous: true)`） |
| 19 | 拿到音源却播不出 | 音源是 CENC 加密的 Opus-in-MP4（`enca` + `senc`），系统播放器不认识 | 解 spade 密钥 → 按样本表做 AES-CTR 就地把样本解回明文，加密盒子改名 `free`（`data/services/cenc.dart`） |
| 20 | 短剧页永远停在骨架屏（请求既不返回也不报错） | `HongguoRepository._loadPage` 用 `whenComplete` 做请求去重，派生出的 Future 自锁 | 去掉 `_inflight` 去重，直接 `await loader()`；全链路从卡死变成 68ms |
| 21 | 页面层加 `.timeout()` 兜底后 widget 测试报 `A Timer is still pending` | `.timeout()` 创建的 Timer 在假时钟下不会自行取消 | 撤销页面层 timeout，改在数据层 `HttpReq` 设置超时 |
| 22 | 阅读进度不记录，每次打开都从第一章开始 | 三处叠加：①`savePosition` 写成 `!=` + `\|\|`，首次阅读章号为空时直接 return，章内位置从没落过盘；②`_updateShelfProgress` 只在滚动跨章时调用，目录跳章 / 详情页开某章 / 翻页模式都不写章号；③详情页「开始阅读」写死 `_chapters.first.id` | 条件改 `==` + `&&` 并顺手补 `lastReadChapterId`；`_openChapter` 主动记一次；详情页按 `lastReadChapterId` 续读（有进度时按钮变「继续阅读」）；`dispose` 前 flush 未到点的保存，正文未加载 / 比例不可信时不覆盖已存位置 |
| 23 | 恢复位置不准；进去不动就退出，下次回到章首 | ①恢复用 `maxScrollExtent × (段号/段数)`，段高不等、底部 padding 又算进滚动范围，越靠后偏得越多；②`_openChapter` 先 `jumpTo(0)`，这一步被 `_track` 当成「读者在章首」并标记比例可信，退出时 flush 把 0 写回书架 | 恢复改成按段落 RenderBox 的 `getOffsetToReveal` 精确定位（对齐正文区上沿 96）；保存也改成「视口顶部那一段」的二分查找，不再靠比例换算；新增 `_restoring`，恢复期间的滚动不算读数、不写盘；`_lastPara` 兜底 dispose 时控件已拆、量不到位置的情况 |
| 24 | 阅读页的目录 / 书签点不动 | 「点空白处收起抽屉」的 `Positioned.fill` 遮罩在 Stack 里排在抽屉**之后**（后画的在上面），整块盖住抽屉，把章节行、书签的点击全吃了 | 把遮罩挪到抽屉**前面**；顺便给书签跳转的 `firstWhere` 加 `indexWhere` 兜底（章节不在目录里时会抛） |
| 25 | 书籍详情 / 短剧详情 / 短剧播放页拖不动窗口，也没有最小化关闭按钮 | 应用是无边框窗口（`titleBarStyle: hidden`），拖动热区只有主界面有；这几个页面都是 `Navigator.push` 推上来的整页，把主界面盖住了 | 每个整页顶部补 32px 拖动热区（`HitTestBehavior.translucent`，不影响下面的返回按钮），书籍详情再补一组 `WindowButtons`；约定写进 §3.1，新加整页照抄 |

---

## 7. 已知限制与待办

按「值不值得做」排：

1. **短剧**：已接回（v2.2 ~ v2.4），数据与播放走红果官网；播放地址约 6 分钟有效，过期重进播放页。番茄 App 侧的播放签名仍拿不到，见 API-NOTES §7 / §11。
2. **弹窗拖动**：设置 / 登录 / 关于 / 命令面板打开时，模态遮罩盖住了窗口拖动热区，拖不动窗口（关掉弹窗即可）。
3. **听书**：番茄的音频接口（音色、时间轴）未接；TTS 也未做。
4. **段评**：读接口（段落评论数、列表、回复）已在 `app_api.dart` 实现，界面没接。
5. **漫剧**：`tab_type=19` 的卡片还没解析。
6. **多语言**：目前只有中文，下载器支持中/英/俄。

---

## 8. 排障手册

| 看到什么 | 先查哪里 |
| --- | --- |
| 「这一章没取到正文」+ 格式异常 | 是否是旧构建（见坑 3）；再看 `parseChapter` 的兜底是否触发 |
| 「返回空响应（设备可能被作废）」 | `data/device.json` 是否来自另一条通道（坑 2）；删掉重启会重新注册 |
| 榜单/分类空，但搜索正常 | 榜单 id 变了或 `rankMold` 参数变了，对照 API-NOTES 第 5 节 |
| 启动后窗口空白 | 先看 `stderr` 日志有没有异常；再确认 `location.json` 指向的目录是否还在 |
| 阅读进度丢失 | 换过数据目录？进度在 `data/bookshelf.json`，看新目录里有没有 |

调试期临时打印：`stderr.writeln(...)` 在 Windows 上会进 stderr，比 `print` 好定位（Debug 构建的 `flutter run` 也能看到）。用完记得删，别提交。

---

| 听书一直转圈 | 音源没下来或没解开 | 看 `cache/audio/` 有没有文件；有文件但播不动，多半是系统缺 Opus 解码器 |

## 9. Git

- 远端：`git@github.com:JiangTon/FanHong-flutter.git`（**SSH**，HTTPS 在本机证书吊销检查失败）
- 已忽略：`build/`、`.dart_tool/`、IDE 目录
- 不要提交：`data/device.json`、`data/account.json` 这类运行时数据（本来只在 `%APPDATA%`，不在仓库里）
- 提交前建议：`flutter analyze` 应 0 error / 0 warning；`flutter test` 应全绿

---

## 10. 版本号与发布

**每次功能更新都要迭代版本号**，不用等发版才想起来。

| 改动类型 | 用哪种 | 例子 |
| --- | --- | --- |
| 新功能、交互改版 | `minor` | 1.5.0 → 1.6.0 |
| 只修 bug、样式微调 | `patch` | 1.5.0 → 1.5.1 |
| 大改版 / 不兼容改动 | `major` | 1.5.0 → 2.0.0 |
| 同版本重新打包 | `build` | 1.5.0+2 → 1.5.0+3 |

版本号原本散在三处（`pubspec.yaml`、`lib/core/app_info.dart`、`windows/runner/Runner.rc`），现在一条命令同步：

```bash
dart run tool/bump_version.dart minor        # 真正写入
dart run tool/bump_version.dart patch -n     # 只预览，不写盘
```

`+N` 构建号每次都会加一；major / minor 会把低位清零。

发版清单：

1. `dart run tool/bump_version.dart <kind>`
2. `flutter analyze` 0 error / 0 warning，`flutter test` 全绿
3. `flutter build windows --release`
4. 打开「关于」确认版本号和「构建于 …」都是刚才的
5. 提交 `chore(release): 版本号升到 x.y.z+n` 并推送
