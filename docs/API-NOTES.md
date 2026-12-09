# 番茄接口实测记录

> 下面每一条都是**用匿名设备实际打请求**得到的结论，不是从别处抄的文档。
> 番茄的接口说变就变，所以这里同时写清「怎么验证」，失效时照着复核即可。
>
> 最后核对时间：2026-12-02。

---

## 1. 三条请求通道

| 通道 | 基址 | 用来做什么 | 前置条件 |
| --- | --- | --- | --- |
| App 网关 | `https://reading.snssdk.com/reading` | 正文、设备注册、密钥、搜索分页、段评 | 已注册设备 + `x-argus` / `x-ladon` 签名 |
| 网页同源挂载 | `https://fanqienovel.com/reading` | 搜索 tab、书城榜单、短剧 | 同上，但要用浏览器 UA / Referer |
| 网页原生 | `https://fanqienovel.com/api/...` | 目录、分类排行 | 普通 Cookie（`novel_web_id` 随便给个数字） |

评论另有一个 host：`https://api5-normal-sinfonlinec.fqnovel.com/novel/commentapi`（套 `/reading` 会 404）。

**同源挂载口有个坑**：它只认「新注册的设备」。把 App 网关用过的 `device.json` 直接拿过去，接口会返回**空响应**而不是报错。排查时如果看到「返回空响应」，先怀疑设备，别怀疑签名。

---

## 2. 设备与密钥

- 注册：`/crypt/registerkey`
- 设备信息缓存在 `data/device.json`，密钥（正文 AES key）内存持有，失效时重新注册

签名实现在 `lib/data/sources/fanqie/crypto/`，`x-argus` / `x-ladon` 两个值已经和 `fanqie-desktop` 的 Rust 实现**逐字节对齐**（`test/crypto_test.dart` 用它的 `testdata/argus.txt`、`ladon.txt` 当期望值）。

---

## 3. 正文

```
GET /reader/batch_full/v
    ?item_ids=<逗号分隔，单批 30 章>&book_id=<书 id>
    &novel_text_type=1&req_type=1
```

- 注意路径是 `/reader/batch_full/v`，**不是** `/bookapi/reader/batch_full/v`（后者 404，这个坑踩过）
- 响应 `data[itemId].content` 是 `base64(IV || AES-CBC 密文)`：
  密文前 16 字节是 IV，`compress_status == 1` 时解出来还要 gzip 解压
- `req_type` 只接受 `0` / `1`，传 `2` / `3` / `5` 一律 `{"code":101003,"message":"PARAM_INVALID"}`
- 单次最多 30 章；**同设备并发会掉章**，要靠间隔控制节奏（下表的实测结论）

### 3.1 节奏实测（同设备、每批 30 章、60~104 章样本）

| 配置 | 结果 |
| --- | --- |
| 串行，间隔 0 | 22/60 —— 大面积掉章 |
| 串行，间隔 300ms | 41/60 |
| 串行，间隔 500ms | 41/60 |
| 串行，间隔 600ms | 60/60 |
| 串行，间隔 750~800ms | 60/60；整本 104 章 7 秒 |
| 并发 2，间隔 700ms | 63/104 —— 并发同样会掉 |
| 并发 2，间隔 1200ms | 60/60（但没有比串行更快） |

结论：

- **限制是按设备算的，不是全局并发**。同一设备塞并发只会掉章，不会变快。
- 单设备的最优点在「串行 + 800ms 间隔」：约 15 章/秒（104 章 9.5 秒，含写盘）。
- 想再快只能多设备轮换（`Fanqie-novel-Downloader` 就是这么干的：它落地了
  `device_rotation` / `primary_device` / `iid_cache` 三份状态，102 组 1544 章用了 46 秒）。
- 掉章时不要死等，重试一轮通常能补齐；间隔要能自动放大/回落，否则一次限流会拖慢整本。

正文里是 xhtml：`<h1>` 标题、`<p idx="...">` 段落（`idx` 供段评定位）、漫画是 `<blk>` 包 JSON。

---

## 4. 搜索

### 4.1 搜索 tab（带筛选器）

```
GET https://fanqienovel.com/reading/bookapi/search/tab/v
    ?query=xxx&passback=0&selected_items=&tab_type=11
```

`tab_type` 取值：

| 值 | 内容 |
| --- | --- |
| 1 | 综合（唯一带筛选器的 tab） |
| 2 | 听书 |
| 3 | 书籍 |
| 5 | 全文 |
| 6 | 用户 |
| 8 | 漫画 |
| 11 | **短剧** |
| 13 | 买书（返回空） |
| 19 | 漫剧 |

响应结构：`search_tabs[]`，每项有 `tab_type` / `data[]` / `passback` / `has_more`。
按 `tab_type` 找到对应那项再读 `data`，不同 tab 的卡片 `show_type` 不一样。

### 4.2 小说分页搜索

```
GET /bookapi/search/page/v/?query=&offset=&count=
```

`tab_type` 对**它无效**（传了也返回小说）。要短剧必须走 4.1。

### 4.3 搜索中间页（热搜）

`/bookapi/plan/v`，热词在 `data[].cell_data[]` 里 `show_type == 472` 那一项，字段 `search_tag_data[].tag_title`。

必带参数：`search_source=1&scene=10&new_search_middle_page=true&search_middle_page_version=2&from=search_input_page&tab_name=store&bookstore_tab=2&bookstore_tab_type=2`。
缺了会返回 `SERVICE_ERROR`。

---

## 5. 榜单与分类

- **App 书城榜单**：`/bookapi/plan/v`，返回 `data[]` 的 cell，每项 `cell_data[]` 里有 `book_data`
- **网页分类排行**：

```
GET https://fanqienovel.com/api/rank/category/list
    ?app_id=2503&rank_list_type=3&offset=0&limit=30
    &category_id=<分类 id>&gender=1&rankMold=<1|2>&rank_version=
```

`rankMold=1` 阅读榜、`2` 新书榜。不分页拿不到「全部」——`category_id=0/-1` 或省略都会被拒，所以「全部」只能走 App 书城榜单。

分类清单硬编码在 `web_api.dart` 的 `categories`（男频 19 类 / 女频 18 类），接口没有下发分类表的地方。

---

## 6. `creationStatus` 的语义（重要）

**`0` = 已完结，`1` = 连载中。**

这是用书页 HTML 里的「连载中 / 已完结」文案逐本核对出来的。早期按相反语义实现，导致：

- 详情页把连载书写成「已完结」
- 完本榜的客户端过滤全反（过滤后一本都不剩）

字段缺失时按「连载中」处理，避免把没标状态的新书误标完结。

---

## 7. 短剧（存档 · App 接口未接入）

> 短剧页现在走的是第 11 章的官网通道，本章的番茄 App 播放接口仍未接入（拿不到可播放地址）。
> 第 7 章与第 11 章都作为调研存档保留，接口变了照着复核。

### 7.1 搜索卡片

`tab_type=11` 的 cell，`video_data` **是一个数组**（通常只有 1 项）。当成 Map 取会一部都解析不出来——这是排查最久的一个坑。

数组元素有两种下发结构，都要认：

| 结构 | 字段 |
| --- | --- |
| 完整（`show_type=369`） | `series_title` / `series_intro` / `series_cover` / `series_play_cnt` / `episode_cnt` / `series_id_str` |
| 精简（`show_type=369`） | `title` / `cover` / `sub_title`（"都市日常·全77集"）/ `raw_book_name` |

另外：

- `show_type=462` 是「即将上线」预约卡，信息在 `subscribe_items[0]`，**没有剧集**
- `show_type=393` 的 `guess_you_like_data[]` 里一次带 5 部，要展开
- 剧名兜底链：`series_title` → `title` → `raw_book_name`
- 集数兜底：`episode_cnt` → 从 `sub_title` 正则 `全(\d+)集`

### 7.2 详情

```
GET /bookapi/detail/v?book_id=<series_id>
```

返回 200+ 个字段，常用的：`book_name` / `abstract` / `thumb_url` / `chapter_number`（集数）/ `media_name`（出品方）/ `roles`（角色，不是演员）/ `duration` / `creation_status`。

分类优先取 `category_v2[].Name`；为空时回落到 `category_schema`（JSON 字符串，字段是小写 `name`）。

### 7.3 剧集列表

```
GET https://fanqienovel.com/api/reader/directory/detail?bookId=<series_id>
```

- 参数名必须是 `bookId`（驼峰），`book_id` 会返回「缺少bookId」
- `data.chapterListWithVolume` 是二维数组，每项 `{itemId, title:"第1集", needPay, isChapterLock}`
- `data.allItemIds` 是扁平的 id 数组，可作为兜底

### 7.4 单集视频模型

用 7.3 拿到的 `itemId` 走 3 里的 `/reader/batch_full/v`，解密后是：

```html
<header></header><article><blk p_idx="40000">{...json...}</blk></article><footer></footer>
```

JSON 字段：

| 字段 | 含义 |
| --- | --- |
| `vid` | 视频 id，播放要用的就是它 |
| `root_vid` | 源视频 id |
| `duration` | 该集时长（秒，带小数） |
| `width` / `height` | 分辨率（竖屏 1080×1920 / 1440×2560） |
| `md5` | 文件校验值 |
| `video_size` | `{1080p:{file_size,h,w}, 540p:{...}, high:{...}, normal:{...}, ultra:{...}}` |

另外 `data[itemId].novel_data` 里还有 `next_item_id` / `pre_item_id` / `item_duration`，可以顺着翻集。

### 7.5 播放地址：**拿不到**

这一条是结论，不是偷懒。试过的都失败了：

| 尝试 | 结果 |
| --- | --- |
| `{host}/aweme/v1/play/?video_id=` | 404 |
| `{host}/aweme/v1/playwm/?video_id=` | 404 |
| `{host}/video/toutiao/v1/play/?video_id=` | 404 |
| `/reading/reader/video/v`、`/reading/bookapi/video/v` | 404 |
| `/bookapi/video/v`、`/bookapi/video_model/v`、`/reading/reader/video_model/v` | 404 |
| `/bookapi/shortplay/v`、`/bookapi/drama/v`、`/bookapi/playlet/v`、`/bookapi/series/v` | 404 |
| `v26-web.douyinvod.com` / `v3-web.douyinvod.com` | 域名存在，但路径需签名（403） |
| `https://www.douyin.com/video/<item_id>` | 200 但是空壳，内容靠登录态 + JS 渲染 |
| `https://fanqienovel.com/drama|play|video/<id>` | 404 |
| `https://www.changdunovel.com/`、`hongguoduanju.com` 网页版 | 只有下载引导页，无播放 |

结论：**播放流由番茄客户端的播放器 SDK 用 `vid` 现换，HTTP 层只下发视频模型，不下发地址。**
要真正播放，得逆向 SDK 的取流签名，或换一条非 HTTP 的路径。当前实现止步于「单集信息和 vid」，界面上也如实写明。

---

## 8. 听书

三条接口，都只要匿名设备签名，不需要登录：

| 接口 | 方法 | 关键参数 |
| --- | --- | --- |
| `/bookapi/audio/toneinfo/` | GET | `book_id` |
| `/reader/audio/playinfo/` | **POST** | body：`item_ids`（章节 item id，多个用逗号）、`tone_id` |
| `/reader/audio/timepoint/` | GET | `book_id`、`item_id`、`tone_id`、`req_type` |

### 8.1 `playinfo` 的两个坑（都踩过）

1. **只认 POST + JSON 体**。用 GET 打返回 `HTTP 200` 且响应体**完全为空**——照 `fanqie-assistant` 的判断逻辑，这看起来像「设备被作废」，会误导人反复换设备。实测：`fanqie-desktop` 里那套 GET 实现今天已经不工作。
2. **请求里不能带 `iid` / `device_id`**。带上去同样是 200 + 空响应；只留 `aid=1967&app_name=novelapp&device_platform=android` 才有数据。body 里 `item_ids` 是**字符串**（多个用逗号连接），传数组会得到 `{"code":101003,"message":"PARAM_INVALID"}`。

```
POST /reading/reader/audio/playinfo/?aid=1967&app_name=novelapp&device_platform=android
{"item_ids":"7664223667911410201","tone_id":97}
→ data[0]: main_url / backup_url / is_encrypt / encryption_key / vid / quality
```

`tone_id` 传 `0` 走真人主播（音源是有声书的音频），传 AI 音色的 id 走合成朗读。

### 8.2 `timepoint`：两种时间轴

- `req_type=1` → `data.time_points[]`，每项 `{start_time, end_time, start_para}`，
  `start_para` 就是段评用的段落 idx，`10000` 表示标题。一章 500 秒大约 100 段。
- `req_type=3` → `para_match_data.text_para_match_data[abook_id][]`，
  每项 `{item_id, para, start_time}`：小说段落 → 有声书音频的映射。
  有声书的章节切法和小说不一致，所以取「出现次数最多的那个 item_id」，
  再把同属它的段落按 `start_time` 排序，相邻两段拼出区间。

`req_type=1` 的响应里还带 `vid`（音源 id）和 `content_md5`，可用于判断章节是否更新。

### 8.3 音源是 CENC 加密的 Opus-in-MP4

`is_encrypt: true` 时 `main_url` 指向一个 MP4：

- `ftyp` 之后是 `moov`，样本描述是 `enca`（内层 `sinf/frma` = `Opus`）
- `stbl` 里有 `senc`（每样本 IV）、`saiz` / `saio`、`tenc`（`isProtected=1`、`ivSize=8`、`scheme=cenc`）
- 样本数据 AES-CTR 加密，密钥在 `encryption_key`

`encryption_key` 是 base64 的 spade 串，解出来是 32 个十六进制字符（16 字节 AES-128 密钥）：

```
kLwe9VKyL89kiBnyYLso91e8LcZ8iy3wYYowxk+4M+hIkAChoQ==  →  5351ff31fca204f5cc969c3c94ffc7ab
```

解密方式（`data/services/cenc.dart`）：按 `stsc` / `stco` / `stsz` 算出每个样本的偏移与长度，
用 `senc` 里对应的 IV（8 字节，补 8 个 0 凑满 16 字节计数器）做 AES-CTR，
**就地**覆盖样本数据；再把 `enca` 的 fourcc 改成 `frma` 里的真实编码、把 `sinf` / `senc` / `saiz` / `saio`
的类型改成 `free`。体积与偏移完全不变，所以不用重写任何样本表。

验证手段（没有播放器也能确认解对了）：解密后逐个样本读首字节，Opus 的 TOC 字节集中在少数取值上；
实测一章 25552 个样本的首字节**全是 `0xD8`**，而密文状态下是均匀分布的。解密后的文件用
Windows Media Foundation 实测可播（时长 8:31、位置正常推进）。

## 9. 网页兜底经验

- 书页 `https://fanqienovel.com/page/<id>` 里有 `window.__INITIAL_STATE__`，能取到 `page.chapterListWithVolume`、`page.creationStatus`、`page.itemIds`
- 书页对**短剧 id 返回 404**（短剧没有网页详情页），但 `/api/reader/directory/detail` 对短剧 id 正常工作
- 目录接口对短剧同样返回「集」，所以「集 = 章节」这套模型可以直接复用

---

## 10. 复核方式

接口失效时，最快的验证路径：

```bash
# 1) 签名是否还对（离线，比对参考向量）
flutter test test/crypto_test.dart

# 2) 整条链路是否还通（联网）
FANQIE_LIVE=1 flutter test test/live_api_test.dart      # 搜索 → 目录 → 正文 → 解析
FANQIE_LIVE=1 flutter test test/discover_live_test.dart # 榜单 / 二级分类 / 热词 / 搜索
FANQIE_LIVE=1 flutter test test/drama_live_test.dart    # 短剧搜索 → 详情 → 剧集 → 单集视频
```

三个 live 测试都会打印实际拿到多少条数据，接口变了会直接体现在数字上。

临时探路不要污染 `test/`，建一个 `test/probe_test.dart` 跑完就删（`FANQIE_LIVE=1` 才会执行）。


---

## 11. 短剧播放：为什么不能直接播（2026-12 复核）

`D://project//Fanqie//hongguo-player` 只有发布出来的 exe（Wails：Go + Vue + WebView2），
README 明确写「本仓库只用于发布安装包，不包含源代码」。它的播放链路是：
本机 127.0.0.1 起一个服务 → 用红果 App 的签名换 `multi_video_model` → 代理视频流给 WebView2。

从二进制里能提取到的接口与参数（用 `grep -a` / ASCII 串）：

| 用途 | 路径 |
| --- | --- |
| 播放地址 | `/novel/player/multi_video_model/player/v1/`（还有 `default` / `preload`） |
| 推荐流 | `/reading/bookapi/video_tab/multi_video_model/v1/`（`cursor` + `count`，还带 `[{"scene":"1","StreamCount":1,"StreamType":"1"}]`） |
| 网关 | `api5-normal.fqnovel.com` / `api3-normal.fqnovel.com`（还有 `novel.snssdk.com`） |
| 红果参数 | `aid=8662`、`app_name=novelread`、`version_code=73932`、包名 `com.phoenix.read`、UA `com.phoenix.read/73932 (...)` |
| 疑似 license | `48688`（首页 404 页里的 `e="8662",t="48688"`） |

实测结论（`test/_hg_probe_test.dart` 跑过，已删）：

- 用番茄的 aid=1967 签名打 `multi_video_model`：一律 **HTTP 200 + 空响应**，和「签名不对」的表现一致；
- 把签名器参数化成红果的 aid=8662 / license=48688 再打：仍是空响应；
- GET 改 POST、加 `video_model`、加 `item_id`、换 `api3` / `novel.snssdk.com`：都不行；
- 不签名直连：`multi_video_model` 空响应；`video_tab` 在 `reading.snssdk.com` 返回
  `{"code":100103,"message":"PARAM_INVALID"}`（说明签名被接受、参数不对，值得继续试参）。

结论：**红果的 x-argus / x-ladon 用的是它自己 App 的密钥，不能拿番茄的密钥代签**。
要真正播放，只有三条路：拿到红果的签名密钥（或源码）、让上游提供可播地址、或者用 WebView
加载官方 H5 播放页。番茄这边的「推荐 / 找剧 / 剧集目录 / 每集视频模型」已经可用（见 §7），播放仍是缺口。

### 11.1 补充复核（2026-12-03）：两个开源红果项目暴露的接口

这次拿到的是**有源码**的两个项目，不再是黑盒 exe：

- `D:/project/Fanqie/hongguoTV`：React Native / Kotlin TV 客户端 + `server/` 内容服务，
  核心是 `server/vendor/hongguo.cjs`（GPL 源，drpy 系），走官网 SSR + 番茄 App 签名。
- `D:/project/Fanqie/hongguo-drama`：Electron 下载器，`src/native/` 下有完整的
  `playback-v5.js` / `playback-signature.js` / `playback-device.js` / `app-source.js`，
  以及 `source-packs/hongguo-playback.payload.json` 里的播放路由清单。

**接口清单（这次真正摸清的部分）**

| 类别 | 接口 / 页面 | 签名 | 状态 |
| --- | --- | --- | --- |
| 官网分类推荐 | `hongguoduanju.com/category?tab=1&sort_type=1&page=N` → `_ROUTER_DATA.loaderData['category_$'].recommendList` | 无 | ✅ 可用，24/页，共 34 页 800 部 |
| 官网榜单 | `hongguoduanju.com/rank/<route>` → `loaderData['rank_<route>/page'].content.rankList` | 无 | ✅ 可用，20/页，4 个榜（hot-drama / hot-real-drama / hot-comic-drama / hot-ai-drama） |
| 官网详情 | `hongguoduanju.com/detail?series_id=<id>` → `loaderData['detail_page'].seriesDetail`（含 `vid_list`） | 无 | ✅ 可用，5 个免费集 vid |
| 官网播放页 | `hongguoduanju.com/player/<series_id>` | 无 | ✅ HTTP 200，浏览器可打开（`protectedPlayback: true`） |
| 官网搜索页 | `hongguoduanju.com/search/<kw>?page=N` | 无 | ❌ 页面无 SSR 数据（客户端渲染），不要从页面抠 |
| 官网搜索 API | `hongguoduanju.com/api/search/result?aid=8662&query=<词>&page=N` | 无 | ✅ 可用，10 条/页、20 页；`searchList[].video_data` 是完整 series_* 字段族；分页 `totalCount` / `pageNum` / `totalPages` / `hasMore` |
| App 搜索 | `api5-normal-sinfonlinea.fqnovel.com/reading/bookapi/search/tab/v` | x-gorgon/x-medusa/x-helios | ⚠️ 写死设备指纹 → 200 空 body |
| 播放取源 | `multi_video_model/player/v1`、`preload/v1`、`video_model/v1`、`video_tab/...` | V5（x-medusa/x-helios）或 551（x-argus/x-ladon） | ❌ 200 空 body / PARAM_INVALID |
| 匿名设备注册 | `log5-applog-lf.fqnovel.com/service/2/device_register/` | ttEncrypt（gzip+SHA512+AES-CBC） | ✅ 能拿到动态 device_id/iid |

**关于播放地址：这次把上一轮的缺口补测到底了。** `hongguo-drama` 比 `hongguoTV` 更完整：
它先做匿名设备注册拿动态身份，再用 V5 签名（`signPlaybackV5`，aid=8662，gzip body，
`x-medusa`/`x-helios`/`x-khronos`）或 551 Argus/Ladon（`LICENSE_ID=1611921764`）打播放接口。
实测（Node 直跑其源码）：**设备注册成功**（返回真实 device_id / install_id），但随后
`preload/v1`、`player/v1`、`multi_video_model/v1` 全部 **HTTP 200 + 空 body**，
`video_tab` 返回 `PARAM_INVALID`。也就是说即使用上完整签名与动态身份，2026-12 这批
公共常量/协议版本下依然拿不到 `video_list` / `main_url`。结论不变：**播放地址必须由官方
播放器 SDK 在受限环境里换取，纯 HTTP 客户端拿不到**。

**因此本项目采用「能用上的那部分」：**

1. 新增 `lib/data/sources/fanqie/hongguo_web_api.dart` + `hongguo_repository.dart`，
   短剧页**全部数据都来自红果官网**：分类推荐 / 4 个榜单 / 详情 / 分集 vid /
   搜索 API。全部纯 HTTP GET、无需签名；失败就把错误交给页面显示，不伪装空结果。
   官网数据带评分、热度、演员、标签、榜单名次，比番茄搜索卡片更全。
2. `Drama` 增加 `source` / `score` / `heatText` / `tags` / `rank` / `vids` / `webPath`，
   保持旧 JSON 兼容。
3. 短剧详情页提供「在浏览器打开官方播放页」（`url_launcher` 打开
   `hongguoduanju.com/player/<series_id>`）——这是实测可用、真正能看剧的入口；
   选集展示官网下发的 vid，不假装能直接播。
4. 旧番茄短剧通道（`drama_api.dart` / `drama_repository.dart`）保留在代码里但 UI 已不使用，
   §7 的记录仍有效，供以后对照；`drama_live_test.dart` 已改为复核官网全链路。

**SSR 解析要点（换机器调试别再踩）：**

- 页面里 `_ROUTER_DATA` 出现十几次，只有 `<script ...>_ROUTER_DATA = {…}` 第一次是赋值；
  从标记后第一个 `{` 做括号配对（跳过字符串内的括号与转义引号）即可截取 JSON。
- `loaderData` 的 key 会变：`category_$` / `rank_hot-drama/page` / `detail_page` /
  `player_(series_id)\page`，所以按「哪个节点含 recommendList / rankList / seriesDetail」
  去找，别写死 key。榜单的 `rankList` 在 `content` 里，分类的 `recommendList` 在节点顶层。
- URL 被双重转义（`https:\u002F\u002F`、`\u0026`），解析后要还原。
- 官网 `/category?...` 会 301 到 `/category/real-drama?...`，HttpClient 需跟随重定向；
  UA 用普通浏览器 UA 即可，不需要 App UA。
- 分类/榜单字段是两套：分类用 `series_id`/`series_name`/`series_cover`/`rating`/`celebrities`，
  榜单用 `seriesId`/`title`/`cover`/`scoreText`/`heatText`/`episodeVids`/`rank`。
- 搜索 API 的坑：结果在 `searchList[].video_data`（跟番茄短剧卡一样是对象，不是数组），
  少数条目的 `video_data` 为空、id 只在 `item.keyword`；id 是 6 位以上数字串。
  服务端错误用 JSON 里的 `code`/`message` 返回，HTTP 仍是 200，别只看状态码。
  需要带浏览器 UA + `Referer: https://hongguoduanju.com/`，否则可能被挡。
- 官网详情的 `celebrities` 经常是空数组（演员只在列表/搜索卡片里有），
  所以进详情时若详情演员为空要保留列表卡片的演员，别把信息抹掉。
- `hongguoTV/server/provider.mjs` 里已用 `category_$`，而 `vendor/hongguo.cjs` 的
  `categoryData()` 还查旧的 `category_page`（已过期），榜单 `rankData()` 的
  `data-fn-args` 正则也已失效——以实测结构为准。

### 11.2 骨架屏死锁排查与最终「全内置」方案（2026-12-03）

短剧页曾一直停在骨架屏（请求既不返回也不报错）。排查过程：

1. 先怀疑代理：环境里有 `http_proxy=127.0.0.1:58079`，但实测 dart:io 的 `HttpClient`
   默认不读环境变量，带代理也 1.4 秒返回 200；`findProxy: DIRECT` 只是防御性保留。
2. 再怀疑官网慢：`HttpReq` 完整配置实测 464ms 拿到 254KB SSR，正常。
3. **真正根因**：`HongguoRepository._loadPage` 里的请求去重自锁——
   ```dart
   final future = loader().whenComplete(() => _inflight.remove(key));
   _inflight[key] = future;
   final result = await future;   // 这里永久挂起
   ```
   去掉 `_inflight` 去重后，全链路 68ms 完成。页面层曾加 `.timeout()` 试图兜底，
   但 widget 测试里会留下未取消的 Timer（`A Timer is still pending`），已撤销。
4. 期间按用户要求短暂改走 hongguo-web 本地服务（8787），后来发现**官网自己就有播放通道**，
   于是把外部服务彻底去掉，数据 + 播放全部内置直连官网。

**最终链路（全内置，无外部依赖）**：Flutter → hongguoduanju.com

| 用途 | 接口 | 实测返回 |
| --- | --- | --- |
| 分类推荐 | `GET /category?tab=1&sort_type=1&page=N` → `_ROUTER_DATA` | 24 部/页，34 页 800 部 |
| 榜单 | `GET /rank/<route>` → `_ROUTER_DATA` | 20 部/页，4 个榜 |
| 搜索 | `GET /api/search/result?aid=8662&query=&page=N` | 10 条/页，带分页 |
| 详情 | `GET /detail?series_id=<id>` → `_ROUTER_DATA` | 简介/评分/标签 + `vid_list`（5 个 vid） |
| **播放地址** | `POST /api/video/protected/fallback-play-info` | 明文 MP4 `main_url`，约 6 分钟有效 |

**播放通道细节**（`HongguoWebApi.playUrl(vid)`，就是 hongguo-web 的 `webPlayStream` 同源实现）：

```
POST https://hongguoduanju.com/api/video/protected/fallback-play-info
Headers: User-Agent: <浏览器 UA>
         Content-Type: application/json
         Referer: https://hongguoduanju.com/
         Origin: https://hongguoduanju.com
Body:    {"item_id":"<官网详情给的 v1_ 开头 vid>"}
```

返回 `{"main_url":"https://...mp4?...","url_expire":<秒级时间戳>,"server_time":...}`。
实测 Dart 侧 324ms 拿到直链，Range 请求返回 `206` + `ftypisom`，无需签名/设备注册/CENC 解密；
直链不带任何 Referer/UA 也能取流（无防盗链）。实测过期时间约 14 分钟（864 秒），过期后重新点一次即可。

**播放器**：应用内用 `media_kit`（Windows 走 `media_kit_libs_windows_video` 打包的 libmpv-2.dll，
29.7MB，构建时自动下载到 Release 目录）直接播放，不外跳浏览器。实测在 Windows 上
`Player.open()` 后 4 秒：`duration=1:17.2`、`position=3.6`、`playing=true`，解码正常。
播放页 `DramaPlayerPage` 支持进度拖动 / 倍速 / 上下集 / 键盘快捷键。
注意：widget 测试环境 PATH 不含 Release 目录，若要测试播放需
`MediaKit.ensureInitialized(libmpv: 'build/windows/x64/runner/Release/libmpv-2.dll')`。

> 历史方案（已移除）：hongguo-web 本地服务 `/api/home`、`/api/category`、`/api/search`、
> `/api/detail`、`/api/play` 也可用，但需要额外启动 Node 服务；既然官网通道已够用，
> 相关 bridge API 与启动脚本已删除。若官网某天关掉网页播放通道，可参考 hongguo-web
> 项目的 `server/sdk-playback`（官方 SDK V5 取址）恢复服务端方案。
