# Lili

HarmonyOS Stage 视频客户端原型。应用包名为 `com.monkey0803.lili`，目标 API 26，最低 API 23，当前构建 arm64-v8a。使用真实网络数据，无需本地后端。

## 本地构建

在 macOS 安装 DevEco Studio、对应 SDK 和 Rust stable（本次使用 1.99.1）。默认使用 /Applications/DevEco-Studio.app/Contents 和 ~/.cargo/bin，可以通过 DEVECO_HOME 指定其他 DevEco 安装目录。

```bash
source scripts/env.sh
rustup target add aarch64-unknown-linux-ohos
cargo test --manifest-path rust/Cargo.toml --locked
cargo clippy --manifest-path rust/Cargo.toml --all-targets -- -D warnings
./scripts/build.sh
```

修改 Rust 后使用脚本重新构建以避免 Hvigor 增量缓存。CMake 将 Rust 静态库与 Node-API 桥接代码链接成 liblili.so。开发机需已配置 Cargo 及 ohpm 软件源，首次构建需要网络。

在仅连接单个、允许未签名调试包的 ARM64 模拟器时执行以下命令。真机需要在 DevEco Studio 中配置自己的签名。

```bash
hdc list targets
hdc install -r entry/build/default/outputs/default/entry-default-unsigned.hap
hdc shell aa start -a EntryAbility -b com.monkey0803.lili
hdc shell 'hilog -x -P $(pidof com.monkey0803.lili)' | grep 'Lili '
```

## 实现范围

- entry/src/main/ets/data/Bili.ets 使用 NetworkKit 请求推荐、搜索、视频详情、取流地址和分段弹幕。推荐接口失败时尝试热门列表。搜索支持五种分类，详见下方搜索章节。接口可用性、内容和画质受平台及网络条件影响。
- rust/src/dash.rs 从视频接口返回的独立 AVC 和 AAC 轨道生成静态 MPD，只在本机回环随机端口提供一次清单，成功发送后退出，空闲约 18 秒超时。AVPlayer 直接向 CDN 取媒体数据。DASH 出错时尝试游客 MP4，页面显示实际路径。部分 CDN 会拒绝请求，无法保证每条视频都有可用地址。
- rust/src/dm.rs 解码分段 Protobuf。rust/src/clock.rs 平滑播放器时间。ArkUI Canvas 根据显示区域和字号计算滚动轨道。普通弹幕统一滚动，密集时会舍弃无法排入轨道的弹幕。暂不支持高级弹幕特效。
- Rust 核心按功能抽取，未整体移植 GPUI 客户端。时钟来自 [GiliGili media-core](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/media-core/src/danmaku.rs)，协议结构来自 [GiliGili adapter](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/adapter/src/bilibili/danmaku.rs)。保留 [MIT 许可](rust/GiliGili-LICENSE)。

## 2026-12-18 验证

在 API 26 ARM64 手机模拟器验证，未使用实体手机。Rust 7 个测试通过，Clippy 无警告。HAP 构建通过，存在 MediaKit 设备能力、异常处理及未配置签名的警告。

1. 启动查看[首页](docs/verification/home.jpg)，本次返回 20 条。输入 Rust 后查看[搜索结果](docs/verification/search.jpg)，本次得到 18 条。推荐、排序和数量随时间变化。
2. 进入 BV1uZmoz2EKQ 的[播放页](docs/verification/player.jpg)，核对标题、作者、简介和弹幕开关。[实测日志](docs/verification/playback.log)包含 CID 44523063872、DASH 首帧 852×480、AVC 和 AAC 轨道、首段 22 条弹幕及暂停事件。
3. 调试中关闭弹幕、暂停并拖动至 02:16，恢复后视频继续播放。返回搜索列表，进入 BV1hp4y1k7SV 第一分 P，DASH 返回 5411006 后自动切换 MP4，首段解析 181 条，跳到 06:19 后加载第二段 10 条。
4. 仍需在签名真机上检查音画同步、耗电、硬件解码、长时间播放及不同网络切换。模拟器确认轨道、时间推进和画面，未测量音画偏差。

## 播放器控制与复测

- 点全屏切换横屏，单击画面显隐控制栏。返回键依次关闭面板、退出全屏、离开播放页。全屏和竖屏共用一个 XComponent。
- 双击切换播放状态。横滑预览时间，松手定位。左侧竖滑调整窗口亮度，离开播放页时还原。右侧竖滑调整 AVPlayer 音量，不改系统音量。
- 倍速支持 0.5、0.75、1、1.25、1.5、1.75、2 倍。以 AVPlayer 的 speedDone 事件更新显示和 Rust 弹幕时钟。
- 画质选择来自当前游客接口返回的 AVC 轨道。切换会重新取流并恢复进度、播放状态、音量和倍速。CDN 拒绝 DASH 请求时会尝试 MP4，可能等待数秒或降档。
- 多 P 视频可从控制栏或详情页打开选集面板。选择新分 P 会从头播放，按新 CID 请求弹幕。

API 26 ARM64 手机模拟器实测，详见[播放器日志](docs/verification/player-controls.log)。

1. 搜索 Rust，打开 BV1uZmoz2EKQ。设置 [1.5 倍速](docs/verification/speed.jpg)，从 [480P 切到 360P](docs/verification/quality.jpg)。DASH 失败后[回退 MP4](docs/verification/switched.jpg)，首帧 640×360，seekDone 与切换前位置均为 9925 ms。
2. [横屏全屏](docs/verification/fullscreen.jpg)设置 2 倍速，[横滑定位](docs/verification/gesture.jpg)到 68152 ms，竖滑后亮度提示 79%、音量提示 67%。双击暂停，系统返回竖屏，切回 480P 时仍停在 72221 ms，双击恢复后 DASH 首帧 852×480。
3. 打开 BV1hp4y1k7SV，从 [110 个分 P](docs/verification/parts.jpg)选择 [P2](docs/verification/part2.jpg)。CID 从 248053346 变为 248053380，首段弹幕从 181 条变为 58 条。控制栏和详情均显示 P2。

## 首页与分页验证

首页使用 Refresh 和 Grid + LazyForEach。顶部下拉或再次点选当前栏目可刷新。推荐、热门和搜索在距离末尾两行时预取下一页，按 BV 去重。切换栏目、频道或打开搜索时保留原列表和滚动位置，缓存仅在当前页面生命周期内有效。刷新失败保留旧列表，点击重试可再次请求。

频道使用[上游分区编号](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/adapter/src/bilibili/feed.rs)和分区排行榜。旧版 dynamic/region 在本次游客请求中返回 -404。全站榜和分区榜按服务端顺序一次获取，末尾提供回顶入口，不循环填充。

2026-12-18 在 API 26 ARM64 模拟器使用真实接口复测，[日志](docs/verification/feed.log)中 section 0 至 4 依次表示推荐、热门、排行榜、频道、搜索，mode 0 至 2 分别为首次加载、刷新、追加。

- [推荐](docs/verification/feed.jpg)下拉[刷新](docs/verification/refreshed.jpg)，连续上滑两次触发分页，20 → 40 → 60 条。[热门](docs/verification/popular.jpg)从 20 增至 40 条，搜索 Rust 从 18 增至 [36 条](docs/verification/search-more.jpg)。
- [全站榜](docs/verification/ranking.jpg)共 100 条，滚动到[榜尾](docs/verification/ranking-end.jpg)后点击回顶。打开[频道](docs/verification/channel.jpg)，展开[全部 14 个分类](docs/verification/channels.jpg)，从游戏切换到[科技](docs/verification/technology.jpg)。
- 对照[分页后](docs/verification/continued.jpg)、[切回推荐](docs/verification/restored.jpg)和[详情返回](docs/verification/detail-return.jpg)的可见卡片，位置保持一致。测试数据会随接口更新。

## 账号登录和设备内切换

点击首页左上角的「登录」或头像，进入[账号管理](docs/verification/account-guest.jpg)。点击「扫码登录」后，用手机哔哩哔哩客户端扫一扫，在手机上核对提示并确认。二维码超时可重新获取，离开扫码页时取消轮询。请勿分享二维码、Cookie 或含登录回调的日志。

- 使用 B 站网页扫码接口，按 86101 等待、86090 待确认、86038 过期和 0 成功处理。获取会话后再请求 nav，以验证后的 UID 去重。同一账号再次扫码会更新本机记录。
- 「扫码添加账号」可保留多个账号。切换会校验目标用户，清除上个用户的首页列表与请求状态并重新加载推荐。切到游客保留已存账号，「移除」只删除本机记录，不会注销 B 站账号或撤销其他设备会话。
- 每个 UID 的必要 Cookie 和用户资料单独写入 Asset Store，索引记录账号顺序和当前选择。使用 DEVICE_UNLOCKED 和 NEVER，不做跨设备同步。Cookie 只显式传给固定的 API 域名，禁止 HTTP 重定向，二维码请求、图片和音视频 CDN 不附带本机会话。
- 启动时重新校验选中的账号。断网时保留记录，暂用游客模式，恢复网络后可手动切换。会话确认失效后需重新扫码，未实现长期刷新令牌续签。

### 账号验证记录

API 26 ARM64 模拟器正式包使用真实接口获取二维码，确认收到 86101。完整授权需要本人在手机上扫码确认。[正式包日志](docs/verification/account-live.log)只保留状态事件，不保存二维码和会话。

隔离测试包使用 `com.monkey0803.lili.accountfixture`，删除了网络权限，仅替换 Transport 层。账号 UI、扫码状态机和系统资产库仍使用项目实现。模拟响应不代表真实授权。实测[添加两个账号](docs/verification/account-fixture-added.jpg)、[切换至 A](docs/verification/account-fixture-switch.jpg)、二维码过期、[强停重启后恢复 A](docs/verification/account-fixture-restored.jpg)、切换游客并移除 A、[再次强停重启只保留 B](docs/verification/account-fixture-removed.jpg)。[测试包状态日志](docs/verification/account-fixture.log)。

```bash
source scripts/env.sh
node tests/account/check.mjs
bash tests/account/build-fixture.sh
```

脚本在新临时目录中构建离线包，最后输出 HAP 路径。安装到模拟器后，每次进程启动的前两次扫码依次模拟 A、B，第三次模拟过期。正式包由 `scripts/build.sh` 单独构建，不包含测试替身。

## 视频互动

视频详情的[简介](docs/verification/social-video.jpg)显示点赞、投币和收藏数，UP 主旁可关注或确认取消关注。登录后可取消点赞、调整多个已有收藏夹。投币前会显示已投数量和本次枚数，需单独确认，提交失败不会自动重试。若结果不明，请刷新互动状态核对。

[评论](docs/verification/social-comments.jpg)支持热门、[最新](docs/verification/social-latest.jpg)、分页、[展开楼中楼](docs/verification/social-thread.jpg)、点赞及取消点赞。点击底部输入栏发表主评论，点某条评论旁的「回复」可指定回复对象。支持文字、表情和图片发布。[游客登录提示](docs/verification/social-guest.jpg)会说明前往登录将退出播放。

### 模拟器验证

- 主应用以游客身份播放 BV1uZmoz2EKQ，热门首屏 19 条，楼中楼 7 条，最新从 20 条追加到 34 条。见[真实网络日志](docs/verification/social-live.log)。
- 上述账号离线包登录模拟账号后，打开「互动测试 · 离线模拟视频」。已验证[点赞和关注](docs/verification/social-fixture-actions.jpg)及其取消、[投币确认](docs/verification/social-fixture-coins.jpg)、取消投币和上限拦截、[收藏夹切换](docs/verification/social-fixture-folders.jpg)、评论和回复点赞、[键盘展开时发送](docs/verification/social-fixture-editor.jpg)、[楼中楼回复](docs/verification/social-fixture-reply.jpg)及[主评论](docs/verification/social-fixture-comment.jpg)。[离线日志](docs/verification/social-fixture.log)记录了两轮操作。测试包无网络权限，播放器和弹幕无法加载。没有向真实账号提交互动，服务端写入和审核结果尚未验证。
- 执行 `source scripts/env.sh` 后运行 `node tests/social/check.mjs` 检查表单编码、游客拦截、重复提交、投币超时、回复目标和收藏变更。

## 个人中心

从首页右上角「我的」进入[个人中心](docs/verification/personal-center.jpg)，左上角头像仍可直接管理账号。

- [观看历史](docs/verification/personal-restored.jpg)按游客及各 UID 分开保存，每份保留最近 30 条视频与剧集记录。普通视频播放中每 15 秒、退到后台、切换分 P 或退出时保存位置。登录后合并云端视频历史，同一 BV 号保留较新的记录。进度只保存在本机，不自动上传。移除账号时清除对应本机记录。
- 在视频简介点击「＋ 稍后再看」，从[列表](docs/verification/personal-later.jpg)打开或[确认移除](docs/verification/personal-confirm.jpg)。
- [我的收藏](docs/verification/personal-folders.jpg)可进入自己创建的收藏夹查看[视频](docs/verification/personal-favorites.jpg)，在详情页调整收藏。
- [我的关注](docs/verification/personal-following.jpg)展示 UP 主和签名，点击后按 UID 进入 UP 主主页。
- [个人资料](docs/verification/personal-profile.jpg)展示头像、昵称、UID、等级、会员状态、硬币及可用的关注、粉丝、动态统计。资料只读。

### 模拟器验证记录

主应用实测[游客入口](docs/verification/personal-guest.jpg)、登录引导、真实视频播放、强停重启后从 [08:03 续播](docs/verification/personal-resumed.jpg)。覆盖安装后从 08:15 继续播放，返回时[更新至 08:20](docs/verification/personal-updated.jpg)。见[主应用日志](docs/verification/personal-live.log)。

使用账号章节的独立无网络权限测试包验证了以上五个页面，从收藏夹打开详情、加入稍后再看、取消和确认移除、刷新后[列表为空](docs/verification/personal-removed.jpg)，以及[账号 A](docs/verification/personal-history-a.jpg) 与[账号 B](docs/verification/personal-history-b.jpg) 的历史切换。见[模拟响应日志](docs/verification/personal-fixture.log)。未使用真实登录账号验证云端数据和写入，未做真机测试。

执行 `source scripts/env.sh` 后运行 `node tests/personal/check.mjs` 检查本机历史条数、账号隔离、去重、分页、收藏字段兼容和 UID 校验。

## 动态与 UP 主主页

- 首页点击「动态」查看关注动态。[游客](docs/verification/dynamic-guest.jpg)可前往扫码登录。进入动态详情后可查看正文、图片、视频卡片、转发原文及互动计数。点视频卡片打开播放器，点原文打开原动态。详情接口失败会保留列表内容并提示重试。
- 从动态作者、播放器作者名或头像、「我的 → 我的关注」进入 UP 主主页。主页展示资料、签名、粉丝、投稿总数及关注状态，可切换「视频投稿」和「动态」。从播放器打开主页会结束当前播放并沿用历史记录保存逻辑。
- 视频投稿指浏览 UP 主发布的视频。空间投稿不可用时，用公开搜索结果按 UID 严格过滤，[页面标注来源](docs/verification/dynamic-partial.jpg)，不保证完整或按发布时间排序。动态列表按字符串 ID 去重，按游标加载更多。

### 模拟器验证记录

主应用以游客身份从真实视频打开 [STN 工作室主页](docs/verification/dynamic-space.jpg)，空间接口首次加载 29 条投稿。后续接口受限时显示 5 条同 UID 搜索结果，点开其中一条[正常播放](docs/verification/dynamic-playback.jpg)并返回主页。网络探测中个人动态接口返回 HTTP 412，模拟器验证了[错误及重试入口](docs/verification/dynamic-space-feed.jpg)。见[主应用日志](docs/verification/dynamic-live.log)。

使用前述无网络权限的账号测试包验证模拟扫码后[关注动态](docs/verification/dynamic-fixture-feed.jpg)、[详情正文](docs/verification/dynamic-fixture-detail.jpg)、[作者主页](docs/verification/dynamic-fixture-space.jpg)、关注与[个人动态](docs/verification/dynamic-fixture-user.jpg)、[分页去重](docs/verification/dynamic-fixture-more.jpg)、[转发原文展示](docs/verification/dynamic-fixture-forward.jpg)、视频详情跳转，以及[从我的关注进入主页](docs/verification/dynamic-fixture-following.jpg)。见[离线日志](docs/verification/dynamic-fixture.log)。未用真实登录账号验证关注动态、动态详情和关注写入，未做真机测试。

执行 `source scripts/env.sh` 后运行 `node tests/dynamic/check.mjs` 验证长 ID、图文解析、游标去重、转发、详情 ID 校验、同名作者过滤和过期请求处理。

## 消息中心

[我的 → 消息中心](docs/verification/messages-entry.jpg)提供五个分类。未读角标按服务端返回值显示，可点击刷新。应用不主动上报已读回执，不自动打开外部链接。

- [回复我的](docs/verification/messages-replies.jpg)展示回复和引用内容。[查看动态](docs/verification/messages-mention.jpg)可从 @ 通知打开[原动态](docs/verification/messages-target.jpg)。可识别的视频链接打开视频详情，点发送者可前往 [UP 主主页](docs/verification/messages-author.jpg)。
- [收到的赞](docs/verification/messages-likes.jpg)合并最新与累计通知，按消息编号去重。[系统通知](docs/verification/messages-system.jpg)显示标题、时间和正文。
- [私信](docs/verification/messages-sessions.jpg)支持已有一对一会话、查看更早记录、[发送文字](docs/verification/messages-chat.jpg)。不支持群聊和发送附件。发送失败或结果未确认时保留当前草稿，请刷新核对，不自动重发。离开会话会清空草稿。消息只保存在内存中。

### 模拟器验证记录

主应用验证了[游客入口](docs/verification/messages-guest.jpg)和[登录引导](docs/verification/messages-gate.jpg)。当前没有已授权的真实账号，未验证线上消息收发或真机运行，没有向其他用户发私信。

使用独立包名且无网络权限的账号测试包，验证[未读角标](docs/verification/messages-menu.jpg)、上述五类消息、超过 JavaScript 安全整数范围的分页游标、重复项过滤、视频与动态跳转、[键盘展开时输入](docs/verification/messages-keyboard.jpg)、本地发送确认及刷新。切换至第二个模拟账号后，[角标](docs/verification/messages-menu-b.jpg)及[会话列表](docs/verification/messages-empty.jpg)均为空。见[离线测试日志](docs/verification/messages-fixture.log)。

执行 `source scripts/env.sh` 后运行 `node tests/messages/check.mjs`，覆盖游客拦截、分页、去重、图片地址限制、发信参数、重复发送、结果未确认和账号切换时取消待发请求。

## 搜索

点首页搜索框查看[热搜榜](docs/verification/search-hot.jpg)与本机历史。输入停顿 280 毫秒后请求[搜索建议](docs/verification/search-hints.jpg)，只采用最新输入的响应。点热搜、历史或建议直接提交。游客和各 UID 分别保留最近 20 个已提交搜索词，忽略大小写去重。通过「管理」删除单条或确认清空，移除账号时同时移除该账号的搜索历史。不缓存搜索结果。

- [视频](docs/verification/search-video.jpg)支持综合、播放量、发布时间、弹幕、收藏、评论排序，并可叠加时长和分区筛选。点击结果进入播放器。
- [用户](docs/verification/search-users.jpg)支持按粉丝数、等级升降序及用户类型筛选，点击进入 [UP 主主页](docs/verification/search-profile.jpg)。
- [专栏](docs/verification/search-article.jpg)支持按阅读量、发布时间、点赞和评论排序。专栏由系统打开。[番剧](docs/verification/search-bangumi.jpg)和[影视](docs/verification/search-film.jpg)结果直接打开应用内剧集详情。

### 模拟器验证记录

主应用以游客身份访问真实接口，返回 31 条热搜和 10 条 Rust 建议。点击[热搜](docs/verification/search-trending-result.jpg)、[建议](docs/verification/search-suggestion-result.jpg)和历史均能搜索。「rust教程」从 17 条追加至 36 条。验证[最多播放](docs/verification/search-click.jpg)、[10–30 分钟](docs/verification/search-length.jpg)、[叠加知识分区](docs/verification/search-filters.jpg)、[粉丝降序](docs/verification/search-fans.jpg)和五类结果。用 Conan 复测番剧和影视搜索，均可进入详情并返回搜索列表。

强停并重启后[恢复 4 条历史](docs/verification/search-restored.jpg)，[删除一条](docs/verification/search-deleted.jpg)后剩 3 条，[确认清空](docs/verification/search-clear.jpg)并覆盖安装，[再次启动时列表为空](docs/verification/search-after-restart.jpg)。见[模拟器日志](docs/verification/search-live.log)。

执行 `source scripts/env.sh` 后运行 `node tests/search/check.mjs` 验证账号隔离、历史上限、去重和删除、输入防抖、过期响应、参数编码、筛选及跳转链接。未做真机及真实登录账号测试。

## 番剧和影视

首页点「番剧」进入[索引](docs/verification/series-index.jpg)。横滑分类可浏览番剧、国创、[电影](docs/verification/series-films.jpg)、电视剧、纪录片、综艺、我的追番、我的追剧。公开索引支持按播放量、更新时间和[评分](docs/verification/series-sort.jpg)排序、刷新和[分页](docs/verification/series-page.jpg)。返回索引保留位置。详情页可以追番、追剧或取消，游客点击后进入账号页。

2026-12-18 鸿蒙模拟器游客验证

- [《名侦探柯南》详情](docs/verification/series-detail.jpg)显示 1286 条剧集。从[第一集](docs/verification/series-play.jpg)打开[选集](docs/verification/series-picker.jpg)切到[第二集](docs/verification/series-second.jpg)。两集 DASH 均报 5411006，自动回退到 MP4，均有音视频轨道、首帧和对应弹幕，见[日志](docs/verification/series.log)。
- [《让子弹飞》详情](docs/verification/series-film-detail.jpg)区分普通话和四川话。游客播放普通话版时显示[平台提供的 6 分钟试看](docs/verification/series-preview.jpg)。可用片源及观看时长由平台授权决定。
- 运行 `node tests/series/check.mjs` 验证分类、追番与取消请求、剧集映射、试看和空片源。游客点击追番已验证登录引导，未使用真实账号验证追番写入、列表同步或会员完整播放。

### 剧集播放与更新提醒

- 「我的 → 观看历史」按集保存本机进度，普通视频与剧集合计保留最近 30 条，每个账号与游客分别记录。每 5 秒、暂停、切集、退后台或退出播放器时保存剧集进度。点击历史、详情页的「继续播放」或未看完的剧集可续播。已看完的集数从头播放。
- 剧集默认顺序播放，点击模式按钮可修改。试看结束后不会自动连播或循环。跳过片头片尾默认关闭，开启后仅按平台提供的有效时间段跳转，保留片尾后的预告。每段只跳一次，回拖可重看。
- 登录后启动应用、回到前台时检查追番和追剧列表，自动检查间隔至少一分钟。番剧索引右上角刷新可立即检查。首次同步记录每部作品的最新集 ID，以后有变化时首页「番剧」显示圆点，索引顶部列出更新。打开详情后标为已读。提醒仅在应用内显示。

### 2026-12-18 鸿蒙模拟器验证

1. 游客使用真实片源播放《家庭教师 HITMAN REBORN!》，开启跳过后[跳过片头](docs/verification/series-op.jpg)至 02:59。退出、强停、重启，从[观看历史](docs/verification/series-history.jpg)进入第 1 集，[续播位置](docs/verification/series-resume.jpg)为 03:03。
2. [跳过片尾](docs/verification/series-ed.jpg)至 23:05，预告结束后[自动进入第 2 集](docs/verification/series-auto.jpg)，跳过前 90 秒。详情页显示[第 1 集已看完和第 2 集进度](docs/verification/series-continue.jpg)。覆盖安装正式构建后[恢复到第 2 集 01:33](docs/verification/series-resumed-second.jpg)，暂停返回后进度更新到 01:40。见[播放日志](docs/verification/series-resume.log)。
3. 临时测试构建注入模拟追番列表，验证[更新提示](docs/verification/series-updates-fixture.jpg)、进入详情及[刷新后已读](docs/verification/series-read-fixture.jpg)。已重新安装正常构建，未验证真实账号的新集发布。账号隔离、分页、切换账号时丢弃旧请求、设置持久化及连播边界由 `tests/series/check.mjs` 和 `tests/personal/check.mjs` 覆盖。

## 弹幕发送与显示设置

播放器底栏点「发弹幕」，以打开输入框时的播放位置为发送时间。支持[8 种颜色、标准与小字预览](docs/verification/dm-preview.jpg)，草稿在当前分 P 或剧集内保留。登录后可发送，收到弹幕 ID 才提示成功。切换剧集、退出播放或前往登录会清除草稿。

点「设置」调整字号（12–28 vp）、透明度（0–90%）、顶部显示区域（20–100%）和滚动速度（50–200%），可切换原色或纯白。最多屏蔽 50 个关键词，按子串匹配，忽略英文大小写。点词条删除，重置显示保留屏蔽词和发送样式。偏好按游客及各账号分别保存。

### 2026-12-18 鸿蒙模拟器验证

- 《家庭教师》第 2 集 01:55 暂停时，添加「盲猜」后[隐藏命中弹幕](docs/verification/dm-filter.jpg)，[删除后恢复](docs/verification/dm-unfiltered.jpg)。验证[滑块实时更新](docs/verification/dm-slider.jpg)、[全屏侧栏](docs/verification/dm-fullscreen.jpg)、[覆盖安装后恢复设置](docs/verification/dm-restored.jpg)。
- 临时构建用本地响应替代发布请求，验证[失败保留内容](docs/verification/dm-failed-fixture.jpg)、[重试成功提示](docs/verification/dm-sent-fixture.jpg)。没有向公开视频发言，真实账号的发送权限、平台审核及公开可见性未验证。
- 恢复正常构建，验证[切至第 3 集后保留纯白与 20 vp](docs/verification/dm-episode.jpg)、[切集弹幕日志](docs/verification/dm-render.log)及[游客登录引导](docs/verification/dm-guest.jpg)。完成后已恢复默认显示偏好。
- 执行 `source scripts/env.sh` 后运行 `node tests/danmaku/check.mjs` 和 `node tests/personal/check.mjs`，覆盖布局、关键词、参数编码、重复提交、过期响应、账号隔离和移除清理。

## 画中画、后台播放与定时关闭

在播放器右上角点[播放设置](docs/verification/player-settings.jpg)，全屏时轻点画面也能看到入口。

- 选择「画中画」后可回到桌面或其他应用观看。系统小窗使用视频画面，应用内弹幕层留在主窗口。
- 后台播放默认关闭，按本次播放开启。开启后，切换应用或锁屏时继续播放。点击锁屏底部媒体卡片可展开[控制面板](docs/verification/player-lock.jpg)。退出播放器后释放媒体会话和持续任务。
- 播放模式按账号分别记住普通视频和剧集的选择。普通视频默认播完停止，剧集默认顺序播放。多集或多 P 支持播完停止、顺序播放、单集循环和列表循环。单条内容仅显示停止与单集循环。列表范围为当前视频的分 P 或当前剧集。
- 定时关闭可选[播完本集](docs/verification/player-end.jpg)或 1、5、15、30、60 分钟。按实际时间倒计时，暂停时也计时，切集不重置分钟倒计时。到期暂停、保存进度并关闭小窗，优先于连播和循环。选择「关闭」取消倒计时。

### 2026-12-18 鸿蒙模拟器实测

1. 《家庭教师》在[系统桌面小窗](docs/verification/player-pip.jpg)持续播放。设置 1 分钟后到时暂停并关闭小窗，见[画中画日志](docs/verification/player-pip.log)。
2. 锁屏上[暂停](docs/verification/player-lock-paused.jpg)、继续、[切到第 4 集](docs/verification/player-lock-next.jpg)，拖到 23:17 后[同一集重新播放](docs/verification/player-lock-repeat.jpg)。改回顺序播放，选择「播完本集」，[第 4 集播完后停止](docs/verification/player-stopped.jpg)。见[系统会话日志](docs/verification/player-session.log)。
3. 再次验证封面和锁屏快进 15 秒。设置 1 分钟后回到桌面并锁屏，[到时暂停](docs/verification/player-lock-expired.jpg)并释放后台任务，见[定时日志](docs/verification/player-lock-timer.log)。关闭后台播放后重新进入画中画，桌面小窗暂停并恢复到应用，进度保持在 01:44。

运行 `source scripts/env.sh` 后执行 `node tests/player/check.mjs` 和 `node tests/personal/check.mjs`，覆盖四种模式、列表边界、试看限制、定时优先级、持续任务申请期间退出、旧连播偏好迁移与账号隔离。列表末尾循环回首集由逻辑测试覆盖，未做真机验证。

## 字幕与画面

播放器右上角或全屏控制栏点「字幕与画面」。

- 主字幕和副字幕分别选择已有语言轨道。两轨按各自的时间轴显示，不做自动翻译。切集后按语言匹配在线轨道，平台是否提供字幕及是否需要登录由视频权限决定。
- 也可通过系统文件选择器导入最多两份 UTF-8 编码的 SRT、WebVTT 文件，单份上限 2 MB。可与在线字幕搭配。切集或退出时清除本地轨道，不保存文件副本。
- 字号 12–30 vp，支持白、黄、蓝、绿、粗体、底色浓度、底部距离和重置。按账号保存样式。两条字幕共同提前或延后最多 10 秒，步长 0.1 秒，可归零。切集时偏移归零。
- 画面支持原始比例、裁切填满、拉伸、16:9、4:3、1:1。比例对当前播放页生效。画中画仅显示视频，独立字幕层留在应用内。画面自带的硬字幕无法单独关闭或修改。

### 2026-12-18 鸿蒙模拟器验证

1. 游客打开[普通视频](docs/verification/captions-guest.jpg)时平台要求登录，剧集无在线字幕。用文件选择器导入[中文测试字幕](tests/captions/LiliTest-ZH.srt)和[英文测试字幕](tests/captions/LiliTest-EN.vtt)，在《家庭教师》第 4 集上验证[双语显示](docs/verification/captions-dual.jpg)、[全屏](docs/verification/captions-fullscreen.jpg)、[拖动进度](docs/verification/captions-seek.jpg)和[切集清除](docs/verification/captions-next.jpg)。
2. 同一画面暂停在 01:08，比较[零偏移](docs/verification/captions-neutral.jpg)和[延后 9.9 秒](docs/verification/captions-delayed.jpg)。主副字幕均从第二段回到第一段，归零后恢复。验证[颜色、粗体、背景和位置](docs/verification/captions-style.jpg)及[裁切](docs/verification/captions-crop.jpg)、[拉伸](docs/verification/captions-stretch.jpg)、[方形画面](docs/verification/captions-square.jpg)。
3. 执行 `source scripts/env.sh` 后运行 `node tests/captions/check.mjs` 与 `node tests/personal/check.mjs`。在线双轨加载、语言继承和过期响应使用模拟数据测试，真实登录账号的在线字幕及真机尚未验证。

## 视频详情页

普通视频的「相关推荐」首次打开时加载，过滤当前视频和重复项。平台返回合集或章节时，[简介](docs/verification/details-home.jpg)显示相应入口。合集与分 P 独立选择，章节随分 P 更新。打开其他视频后，返回可恢复上一个视频的分 P 和进度。分享与复制使用同一公开链接，第二 P 起带页码，番剧和影视使用当前剧集的 ep 地址。

### 2026-12-18 鸿蒙模拟器验证

- 在 BV1ZnCyzUEUg 的 [82 条视频合集](docs/verification/details-collection.jpg)中从第 82 条切到[第 81 条](docs/verification/details-next.jpg)，[返回](docs/verification/details-return.jpg)时恢复到 518877 毫秒。
- 在 BV1uZmoz2EKQ 的 [4 个章节](docs/verification/details-chapters.jpg)中选择「RISC-V 虚拟机」，[跳到 01:38](docs/verification/details-seek.jpg)。打开[相关推荐](docs/verification/details-rust.jpg)首项后[播放 MP4](docs/verification/details-related-playing.jpg)，[返回原视频](docs/verification/details-related-return.jpg)时恢复到 111898 毫秒。详见[播放日志](docs/verification/details.log)。
- 打开[系统分享面板](docs/verification/details-share.jpg)后取消，未对外发送。[复制链接](docs/verification/details-copy.jpg)后[粘贴到搜索框](docs/verification/details-paste.jpg)，确认完整地址对应 BV1ZnCyzUEUg，未提交搜索。
- 执行 `source scripts/env.sh` 后运行 `node tests/details/check.mjs`，覆盖合集分组与去重、章节排序与过滤、分 P 和剧集链接、推荐失败重试与过期响应。共 11 组测试通过，未进行真机验证。

## 图文评论与楼中楼

评论支持热门与最新排序，切换排序会回到顶部并收起楼中楼。主评论预览最多两条回复，点击预览可展开、分页、点赞和指定对象回复。正文按平台返回的表情资源显示，缺少资源时保留文字。点击图片打开大图，可左右切换。

编辑器支持插入常用站内表情和 Emoji，可通过系统文件选择器添加、移除最多 3 张 JPG 或 PNG。点击发送后逐张转成最长边不超过 2048 像素的 JPEG 并上传，再提交评论。只选图片时正文使用「[图片]」。上传失败保留草稿，切换回复对象清空原草稿。图片上传参数参考[社区接口记录](https://github.com/Alterssss/dsh-bili-whale/issues/29)，真实服务端兼容性仍待确认。

### 2026-12-18 鸿蒙模拟器验证

- 主应用以游客身份打开 BV1ZnCyzUEUg，加载[热门 18 条](docs/verification/comments-hot.jpg)、[楼中楼首屏 20 条](docs/verification/comments-thread.jpg)、[最新 19 条](docs/verification/comments-latest.jpg)。验证[图片与内联表情](docs/verification/comments-images.jpg)、[打开大图](docs/verification/comments-gallery.jpg)、[左右切换](docs/verification/comments-gallery-next.jpg)及[游客点赞提示](docs/verification/comments-guest.jpg)。见[真实网络日志](docs/verification/comments-live.log)。
- 无网络权限的账号测试包验证主评论和楼中楼的[点赞](docs/verification/comments-votes.jpg)与[取消点赞](docs/verification/comments-unvote.jpg)，通过系统文件选择器[添加图片和两个表情](docs/verification/comments-editor.jpg)，向模拟接口提交并[回显回复](docs/verification/comments-posted.jpg)。[离线日志](docs/verification/comments-fixture.log)记录 JPEG 编码和 root=51、parent=52、images=1。离线视频无法播放，表情保留文本。未使用真实账号写入，未验证线上上传、审核及真机表现。
- 主应用和离线包均构建成功。执行 `source scripts/env.sh` 后运行 `node tests/social/check.mjs` 验证表情解析、图片地址过滤、排序、点赞防重、上传失败保留草稿和退出取消。全部 11 组检查通过。

## 个人中心管理

- 历史列表按 BV 号合并，保留较新播放进度和已加载的云端删除标识。移除前会说明是否同时删除云端记录。仅清空本机历史会保留其他账号、搜索词及播放器设置。清空云端会影响该账号所有类型的历史，含本页未显示的记录，保留本机进度。
- 稍后再看支持单条移除、清理已观看和全部清空。已观看包含看过一部分的视频。
- 收藏夹可新建、改名、删除、移除视频或移动到其他收藏夹。新建默认私密，可切换为公开。默认收藏夹无编辑和删除入口。
- 我的关注支持分组筛选、新建、改名、删除和多选归组。取消全部自建分组可移回默认分组。系统分组不可改名或删除。接口参数参照[关注分组记录](https://github.com/pskdje/bilibili-API-collect/blob/main/docs/user/relation.md)。

### 2026-12-18 鸿蒙模拟器验证

主应用以游客身份进入[本机历史](docs/verification/manage-guest.jpg)，取消清空并刷新后 10 条记录仍在。以下写入仅在独立无网络权限的账号测试包内执行，见[模拟接口日志](docs/verification/manage.log)。

1. [确认移除](docs/verification/manage-confirm.jpg)模拟历史后[刷新为空](docs/verification/manage-empty.jpg)，验证[本机](docs/verification/manage-local.jpg)与[云端](docs/verification/manage-cloud.jpg)清空提示及调用。非空本机记录清除与偏好隔离由自动测试覆盖。
2. [移除已观看](docs/verification/manage-later.jpg)后[保留一条](docs/verification/manage-unwatched.jpg)，继续[清空](docs/verification/manage-cleared.jpg)后为零条。
3. [新建私密收藏夹](docs/verification/manage-folders.jpg)，将默认夹中的视频[移动](docs/verification/manage-move.jpg)至[新夹](docs/verification/manage-moved.jpg)，[改名](docs/verification/manage-renamed.jpg)后[确认删除](docs/verification/manage-delete.jpg)。
4. 新建 Rust 组，将模拟 UP 主[分入两组](docs/verification/manage-assign.jpg)，按[分组筛选](docs/verification/manage-group.jpg)，[改名](docs/verification/manage-group-renamed.jpg)并[删除组后仍保留关注](docs/verification/manage-group-deleted.jpg)。

主应用和离线包构建成功，11 组检查通过。可执行 `source scripts/env.sh` 后运行 `node tests/personal/check.mjs`。未验证真实账号云端写入与真机表现。
