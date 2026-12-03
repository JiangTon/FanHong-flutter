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

## 7. 短剧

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

## 8. 网页兜底经验

- 书页 `https://fanqienovel.com/page/<id>` 里有 `window.__INITIAL_STATE__`，能取到 `page.chapterListWithVolume`、`page.creationStatus`、`page.itemIds`
- 书页对**短剧 id 返回 404**（短剧没有网页详情页），但 `/api/reader/directory/detail` 对短剧 id 正常工作
- 目录接口对短剧同样返回「集」，所以「集 = 章节」这套模型可以直接复用

---

## 9. 复核方式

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
