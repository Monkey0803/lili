# Lili 功能说明与验证记录

[返回项目主页](../README.md) · [本地构建](../README.md#快速开始) · [首帧测试方法](../tests/player/benchmark/README.md)

以下记录按功能整理。模拟器、测试数据和真机的验证范围各不相同，结果以各节记录的环境和样本为准。

- **浏览** · [首页](#首页与分页验证) · [搜索](#搜索) · [番剧和影视](#番剧和影视)
- **播放** · [控制](#播放器控制与复测) · [空降助手](#空降助手) · [弹幕](#弹幕发送与显示设置) · [画中画与后台播放](#画中画后台播放与定时关闭) · [字幕](#字幕与画面) · [视频详情](#视频详情页) · [续播性能](#断点续播与番剧回退复测)
- **互动** · [视频互动](#视频互动) · [动态](#动态与-up-主主页) · [消息](#消息中心) · [评论](#图文评论与楼中楼)
- **账号** · [登录和切换](#账号登录和设备内切换) · [个人中心](#个人中心) · [列表管理](#个人中心管理) · [设置](#设置中心)

## 实现范围

- entry/src/main/ets/data/Bili.ets 使用 NetworkKit 请求推荐、搜索、视频详情、取流地址和分段弹幕。推荐接口失败时尝试热门列表。搜索支持五种分类，详见下方搜索章节。接口可用性、内容和画质受平台及网络条件影响。
- rust/src/dash.rs 从视频接口返回的独立 AVC、HEVC 或 AV1 视频轨和 AAC 音轨生成静态 MPD，只在本机回环随机端口提供一次清单，成功发送后退出，空闲约 18 秒超时。AVPlayer 直接向 CDN 取媒体数据。DASH 出错时尝试游客 MP4，页面显示实际路径。部分 CDN 会拒绝请求，无法保证每条视频都有可用地址。
- rust/src/dm.rs 解码分段 Protobuf。rust/src/clock.rs 平滑播放器时间。ArkUI Canvas 根据显示区域和字号计算滚动轨道。普通弹幕统一滚动，密集时会舍弃无法排入轨道的弹幕。暂不支持高级弹幕特效。
- Rust 核心按功能抽取，未整体移植 GPUI 客户端。时钟来自 [GiliGili media-core](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/media-core/src/danmaku.rs)，协议结构来自 [GiliGili adapter](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/adapter/src/bilibili/danmaku.rs)。保留 [MIT 许可](../rust/GiliGili-LICENSE)。

## 2026-12-18 验证

在 API 26 ARM64 手机模拟器验证，未使用实体手机。Rust 7 个测试通过，Clippy 无警告。HAP 构建通过，存在 MediaKit 设备能力、异常处理及未配置签名的警告。

1. 启动查看[首页](verification/home.jpg)，本次返回 20 条。输入 Rust 后查看[搜索结果](verification/search.jpg)，本次得到 18 条。推荐、排序和数量随时间变化。
2. 进入 BV1uZmoz2EKQ 的[播放页](verification/player.jpg)，核对标题、作者、简介和弹幕开关。[实测日志](verification/playback.log)包含 CID 44523063872、DASH 首帧 852×480、AVC 和 AAC 轨道、首段 22 条弹幕及暂停事件。
3. 调试中关闭弹幕、暂停并拖动至 02:16，恢复后视频继续播放。返回搜索列表，进入 BV1hp4y1k7SV 第一分 P，DASH 返回 5411006 后自动切换 MP4，首段解析 181 条，跳到 06:19 后加载第二段 10 条。
4. 仍需在签名真机上检查音画同步、耗电、硬件解码、长时间播放及不同网络切换。模拟器确认轨道、时间推进和画面，未测量音画偏差。

## 播放器控制与复测

- 点全屏切换横屏，单击画面显隐控制栏。返回键依次关闭面板、退出全屏、离开播放页。全屏和竖屏共用一个 XComponent。
- 全画面双击暂停时显示控制栏，双击恢复时隐藏。普通横滑居中预览，慢滑显示秒刻度，松手定位。左侧 40% 竖滑调整窗口亮度，离开播放页时还原。右侧 40% 竖滑调整系统媒体音量，百分比按系统回读的档位计算。中间 20% 竖滑不改变音量或亮度。
- 在播放设置中单独设置长按目标，默认 2×。长按后上下滑动可在 0.5× 至 4× 的 11 档间切换，左右横滑进入待锁定状态，滑回取消，松手确认。点顶部胶囊或再次长按恢复常规倍速。换集、换分 P 时清除锁定。
- 双指撑开填满、捏合恢复之前的画面比例。按账号分别记忆视频、合集或番剧的选择，缺少合集 ID 时使用当前视频标识。

### 2026-12-30 手势专项复测

使用工作区调试包分轮复测。自动化入口为 `node tests/player/gestures.mjs` 和 `node tests/player/check.mjs`。前者覆盖回调取消、双指接管、手势分区、镜像、比例记忆、设置重入和账号清理，后者同时验证播放引擎、原速恢复和独立的系统跳转命令。

| 环境 | 实测结果 |
| --- | --- |
| PLR-AL00，签名 HAP | 内嵌左右双击暂停与恢复、左滑和右滑锁定、解除、双指裁切及恢复均已触发。全屏观察到居中缩略图、目标时间、相对秒数和秒刻度，长按上滑显示 3× 及相邻档位。锁屏后拖动未触发新的调速。 |
| Mate 90 Pro 模拟器，AVPlayer | 控制栏显示时双击可切换播放，底部进度条可单独拖动。左侧亮度胶囊、中央缓冲区、右侧音量 40% 与系统 6/15 档核对。系统面板仍会显示，应用胶囊向内避让。强制停止后从历史重开同一视频，捏合可从填满恢复原始比例。 |
| 同一模拟器，libmpv | 常规 1×、长按目标 3×，横滑松手锁定 3×，暂停与继续保持锁定，点击胶囊回到 1×。复测播放设置重新进入可读回 3×。测试后恢复 AVPlayer、长按 2× 和媒体音量 7 档。 |

### P5 真机补测（2026-12-30 15:12 至 15:22）

PLR-AL00，API 26，Lili 1.0.0 签名调试包。使用设备已有安装，按设置页、播放器界面、引擎日志和系统服务记录交叉核对。样本为 `BV1ZnCyzUEUg` 所在的 83 条视频合集。

| 场景 | 操作与通过依据 |
| --- | --- |
| 镜像方向 | 打开水平镜像并暂停，向右滑从 05:48 到 06:30，反向滑回 05:48。左侧竖滑产生亮度反馈，右侧竖滑产生音量反馈，分区未翻转。 |
| 触觉反馈 | 使用者确认换档轻、锁定更明显。触感开启时，系统振动服务记录了长按、进入待锁定、确认锁定的 touch 请求。关闭系统触感后再做长按、换档、锁定和解锁，视觉和操作可用，服务未新增 Lili 振动记录。重新开启后，解锁再次产生记录。 |
| 减少动态效果 | 从系统高级视觉辅助关闭过渡动画并确认，核对 `animationOff` 从 0 变为 1。同样的慢滑轨迹下，居中预览保留缩略图、目标时间及 +14s，滚动刻度隐藏。长按上滑可见 3.5× 和相邻档位，横滑仍可锁定。 |
| 切换画质 | libmpv 常规 2×、锁定 3×，1080P 切换到 720P 后日志确认新画面为 1280×720，锁定胶囊和控制栏均为 3×。游客 AVPlayer 常规 1×、锁定 2×，480P 切到 360P 后输出 640×360，仍为 2× 锁定。 |
| 合集跨集 | 在第 8.5 季 31 期撑开填满，再选合集第 71 条（第 20 期）。新视频可捏合恢复原始比例。另一次从 3× 锁定切换到该集，锁定胶囊消失，常规速度恢复 2×。 |
| 账号隔离及设置回显 | 登录账号设长按 3× 并填满，同一视频切换游客后为原始比例，长按为 2×。游客撑开后捏合恢复，切回原账号仍能捏合退出填满、长按锁定 3×。重进播放设置可读回 3×。设备只有一个已登录账号，两个不同登录 UID 的存储及清理另由逻辑测试覆盖，没有移除真实账号。 |

已恢复原登录账号、libmpv、常规与长按 2×、原始比例、系统过渡动画和触感反馈，媒体音量回读 5 档。播放器退出后回到首页。可用 `node tests/player/check.mjs` 重放换画质保留锁定、解除回到常规倍速、切分 P 和换视频清除锁定的用例。

### 音量到达边界后反向滑动（2026-12-30）

从 `5041fdf` 独立构建签名 HAP，安装到 PLR-AL00 真机。保持蓝牙 A2DP 输出并暂停播放。在播放器右侧用 UI 测试服务注入单指连续轨迹，调到边界后沿原方向继续滑动，再反向短滑。随后保持纵坐标不变，核对松手前的胶囊、系统媒体档位记录和手势结束日志。

| 场景 | 到达下限后上滑 | 到达上限后下滑 |
| --- | --- | --- |
| 内嵌，反向 84 px | 5 → 0 → 1，显示 7% | 11 → 15 → 13，显示 87% |
| 全屏快滑，反向 84 px | 5 → 0 → 2，显示 13% | 5 → 15 → 13，显示 87% |
| 全屏慢滑，反向 96 px | 5 → 0 → 1，显示 7% | 10 → 15 → 14，显示 93% |

六条轨迹均在同一次触摸内完成反向调节，无需先滑回此前超出边界的距离。慢滑下限测试在 15:44:37.638 回到 1 档，15:44:39.578 松手。上限测试在 15:44:51.339 降至 14 档，15:44:53.253 松手。时间来自系统音量服务和应用日志，不能据此计算触摸延迟。测试后媒体音量恢复为 5/15，静音关闭。

### 播放器其他控制与历史记录

- 画质选择来自平台返回且设备可解码的视频轨道。切换会重新取流并恢复进度、播放状态、片段静音状态和倍速。CDN 拒绝 DASH 请求时会尝试 MP4，可能等待数秒或降档。
- 多 P 视频可从控制栏或详情页打开选集面板。选择新分 P 会从头播放，按新 CID 请求弹幕。

PLR-AL00 真机连接蓝牙 A2DP，系统媒体档位范围为 0～15。通过 `hidumper -s 3009 -a "-v"` 核对 MUSIC 档位和静音标记。

- 全屏上滑从 0 调至 4，提示 27%。注入一次减音量键后为 3，下滑至 0 时系统标记为静音。退出全屏后仍为 0。
- 竖屏上滑至 8，提示 53%，静音标记清除。退出播放页后仍为 8。未直接听测蓝牙设备输出，切换输出设备由模拟事件覆盖。

以下为改用系统媒体音量前的 API 26 ARM64 手机模拟器记录，详见[播放器日志](verification/player-controls.log)。

1. 搜索 Rust，打开 BV1uZmoz2EKQ。设置 [1.5 倍速](verification/speed.jpg)，从 [480P 切到 360P](verification/quality.jpg)。DASH 失败后[回退 MP4](verification/switched.jpg)，首帧 640×360，seekDone 与切换前位置均为 9925 ms。
2. [横屏全屏](verification/fullscreen.jpg)设置 2 倍速，[横滑定位](verification/gesture.jpg)到 68152 ms，竖滑后亮度提示 79%、音量提示 67%。双击暂停，系统返回竖屏，切回 480P 时仍停在 72221 ms，双击恢复后 DASH 首帧 852×480。
3. 打开 BV1hp4y1k7SV，从 [110 个分 P](verification/parts.jpg)选择 [P2](verification/part2.jpg)。CID 从 248053346 变为 248053380，首段弹幕从 181 条变为 58 条。控制栏和详情均显示 P2。

## 首页与分页验证

首页使用 Refresh 和 Grid + LazyForEach。点击标题栏刷新按钮、下拉列表或双击已选中的底部首页标签均可刷新。顶部分类只切换内容，重选当前频道只关闭面板。推荐、热门和搜索在距离末尾两行时预取下一页，按 BV 去重。切换栏目、频道或打开搜索时保留原列表和滚动位置，缓存仅在当前页面生命周期内有效。刷新失败保留旧列表，点击重试可再次请求。

频道使用[上游分区编号](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/adapter/src/bilibili/feed.rs)和分区排行榜。旧版 dynamic/region 在本次游客请求中返回 -404。全站榜和分区榜按服务端顺序一次获取，末尾提供回顶入口，不循环填充。

2026-12-18 在 API 26 ARM64 模拟器使用真实接口复测，[日志](verification/feed.log)中 section 0 至 4 依次表示推荐、热门、排行榜、频道、搜索，mode 0 至 2 分别为首次加载、刷新、追加。

- [推荐](verification/feed.jpg)下拉[刷新](verification/refreshed.jpg)，连续上滑两次触发分页，20 → 40 → 60 条。[热门](verification/popular.jpg)从 20 增至 40 条，搜索 Rust 从 18 增至 [36 条](verification/search-more.jpg)。
- [全站榜](verification/ranking.jpg)共 100 条，滚动到[榜尾](verification/ranking-end.jpg)后点击回顶。打开[频道](verification/channel.jpg)，展开[全部 14 个分类](verification/channels.jpg)，从游戏切换到[科技](verification/technology.jpg)。
- 对照[分页后](verification/continued.jpg)、[切回推荐](verification/restored.jpg)和[详情返回](verification/detail-return.jpg)的可见卡片，位置保持一致。测试数据会随接口更新。

## 账号登录和设备内切换

点击首页左上角的「登录」或头像，进入[账号管理](verification/login-methods.jpg)，可选择手机号验证码登录或扫码登录。请勿分享短信验证码、二维码、Cookie 或含登录回调的日志。

- 选择「手机号验证码登录」，默认打开[适配手机宽度的官方网页版](verification/login-web-fit.jpg)，可切换到[官方移动版](verification/login-sms.jpg)。选择地区、填写手机号、获取短信并完成验证。收到会话且跳转被拦截时，应用会尝试自动返回官方页面。若仍未跳转，请点「继续验证登录」，无需重复提交验证码。请留意官方页面的注册提示，未绑定的手机号可能创建新账号。登录页使用 ArkWeb 隐私模式，Lili 不读取表单中的手机号或短信验证码。登录完成后只提取会话白名单字段和可用的续期凭据，离开登录页时清理临时 Cookie。收取短信时可切换应用，返回后继续操作。
- 选择「扫码登录」，用手机哔哩哔哩客户端扫一扫，在手机上核对提示并确认。二维码超时可重新获取，离开扫码页时取消轮询。

- 使用 B 站网页扫码接口，按 86101 等待、86090 待确认、86038 过期和 0 成功处理。获取会话后再请求 nav，以验证后的 UID 去重。同一账号通过任一方式再次登录会更新本机记录。
- 两种登录方式都能添加账号。切换会校验目标用户，清除上个用户的首页列表与请求状态并重新加载推荐。切到游客保留已存账号，「移除」只删除本机记录，不会注销 B 站账号或撤销其他设备会话。
- 每个 UID 的必要 Cookie、可用的续期凭据和用户资料单独写入 Asset Store，索引记录账号顺序和当前选择。使用 DEVICE_UNLOCKED 和 NEVER，不做跨设备同步。Cookie 只显式传给固定的 API 域名，禁止 HTTP 重定向，二维码请求、图片和音视频 CDN 不附带本机会话。
- 启动及切换时校验身份，前台每 5 分钟复查，接口提示未登录时立即复核。断网启动时保留账号，暂用游客模式，联网后自动重试。确认失效后清除该账号的登录凭据，保留本地偏好，点击「重新登录」可再次扫码或使用短信。
- 有续期凭据时每 24 小时检查一次[平台续期状态](https://janson20.github.io/bilibili-api-collect-mirror/docs/login/cookie_refresh.html)。仅在平台要求时更新，先核对新会话 UID 并安全保存，再确认旧凭据失效。确认中断后自动重试。旧版会话或未返回续期凭据的短信会话可重新扫码启用续期。

### 账号验证记录

[续期与失效验证](verification/account-renewal.log)覆盖模拟器真实扫码、网页版短信登录、续期状态检查和重启恢复。主应用实测网页版短信登录提交一次后自动完成，收到会话至验证通过用时 1.811 秒。重启后仍显示「已启用自动续期」。平台返回无需刷新，未实际轮换真实凭据。运行 `bash tests/account/build-fixture.sh --renew` 可构建独立离线包，首次模拟扫码触发凭据轮换，强停后重启模拟会话失效，点击「重新登录」可再次扫码。

2026-12-18 在 API 26 ARM64 模拟器独立测试包完成[真实短信与扫码登录](verification/login-sms.log)。短信登录后强停并重启，恢复一个已激活账号。分别打开并取消扫码和短信页面，原账号仍在使用。再用同一账号扫码确认，重启后仍只有一个已激活账号。测试包已卸载，主应用单独验证了打开和退出短信页，未迁移测试会话。

2026-12-18 在 API 26 ARM64 模拟器中用独立临时包调用正式的互动和稍后再看服务，完成[真实写入与恢复验证](verification/account-write-restore.log)。扫码后先确认目标视频未点赞、未收藏、未加入稍后再看，且未关注其 UP 主。逐项新增、回读、撤销、再回读，8 次写请求均返回 HTTP 200、业务码 0。全部撤销后再次核对，强停重启恢复登录后又核对一次，四项均与初始状态一致。测试包已卸载。测试验证了接口状态，未覆盖逐个页面的按钮交互。撤销操作不能保证撤回平台已经发出的通知。

2026-12-18 在 API 26 ARM64 模拟器用独立联网包扫码，完成[真实账号只读联调](verification/account-readonly.log)。修复了确认登录后会话解析失败却再次轮询、误报二维码过期的问题。首次登录与强停恢复后各检查一次，个人资料、历史、稍后再看、收藏夹及内容、关注及分组、追剧、互动状态、评论、在线字幕和 DASH 取流均成功。追番接口返回空列表，未验证非空展示。两类未读数均返回 HTTP 200 和业务码 0。未测试私信正文、账号写操作或两个真实账号之间的切换。

在同一联调包中临时从首页直达 BV1uZmoz2EKQ，实际播放 DASH 1920×1080 AVC。切到游客并强停重启后，账号仍保留且未激活，切回原账号后从第 14 秒续播。测试结束后卸载联网联调包。主应用和联调包使用不同的本地安全存储。

执行 `bash tests/account/build-fixture.sh --read-only` 在临时目录构建联网联调包「Lili 联调」（`com.monkey0803.lili.accountqa`）。省略参数仍构建离线模拟账号包。联网包保留正式扫码与安全存储流程，在共用请求层阻止提交表单和上传。扫码成功或冷启动恢复账号后，[只读测试](../tests/account/ReadOnly.ets)会检查个人中心、追番追剧、未读数、视频互动状态、评论、字幕和 DASH 取流。未读数接口需逐项确认 HTTP 状态及业务码，数组长度正确不代表接口成功。只保留 `Lili QA` 状态、扫码阶段与恢复结果，避免保存账号资料、二维码、Cookie 或接口正文。结束后可卸载联调包清除本地测试会话。

API 26 ARM64 模拟器正式包使用真实接口获取二维码，确认收到 86101。完整授权需要本人在手机上扫码确认。[正式包日志](verification/account-live.log)只保留状态事件，不保存二维码和会话。

默认离线包使用 `com.monkey0803.lili.accountfixture`，续期包使用 `com.monkey0803.lili.renewqa`。两者只在临时工程中替换传输层、网络监听和系统播放器，构建后校验 HAP 的包名、空权限列表和无后台运行模式。只读联调包保留真实网络与播放器实现。账号 UI、扫码状态机和系统资产库仍使用项目实现。模拟响应不代表真实授权。实测[添加两个账号](verification/account-fixture-added.jpg)、[切换至 A](verification/account-fixture-switch.jpg)、二维码过期、[强停重启后恢复 A](verification/account-fixture-restored.jpg)、切换游客并移除 A、[再次强停重启只保留 B](verification/account-fixture-removed.jpg)。[测试包状态日志](verification/account-fixture.log)。

```bash
source scripts/env.sh
node tests/account/check.mjs
bash tests/account/build-fixture.sh
```

脚本在新临时目录中构建离线包，最后输出 HAP 路径。安装到模拟器后，每次进程启动的前两次扫码依次模拟 A、B，第三次模拟过期。正式包由 `scripts/build.sh` 单独构建，不包含测试替身。

## 视频互动

视频详情的[简介](verification/social-video.jpg)显示点赞、投币和收藏数，UP 主旁可关注或确认取消关注。登录后可取消点赞、调整多个已有收藏夹。投币前会显示已投数量和本次枚数，需单独确认，提交失败不会自动重试。若结果不明，请刷新互动状态核对。

[评论](verification/social-comments.jpg)支持热门、[最新](verification/social-latest.jpg)、分页、[展开楼中楼](verification/social-thread.jpg)、点赞及取消点赞。点击底部输入栏发表主评论，点某条评论旁的「回复」可指定回复对象。支持文字、表情和图片发布。[游客登录提示](verification/social-guest.jpg)会说明前往登录将退出播放。

### 模拟器验证

- 主应用以游客身份播放 BV1uZmoz2EKQ，热门首屏 19 条，楼中楼 7 条，最新从 20 条追加到 34 条。见[真实网络日志](verification/social-live.log)。
- 上述账号离线包登录模拟账号后，打开「互动测试 · 离线模拟视频」。已验证[点赞和关注](verification/social-fixture-actions.jpg)及其取消、[投币确认](verification/social-fixture-coins.jpg)、取消投币和上限拦截、[收藏夹切换](verification/social-fixture-folders.jpg)、评论和回复点赞、[键盘展开时发送](verification/social-fixture-editor.jpg)、[楼中楼回复](verification/social-fixture-reply.jpg)及[主评论](verification/social-fixture-comment.jpg)。[离线日志](verification/social-fixture.log)记录了两轮操作。测试包无网络权限，播放器和弹幕无法加载。没有向真实账号提交互动，服务端写入和审核结果尚未验证。
- 执行 `source scripts/env.sh` 后运行 `node tests/social/check.mjs` 检查表单编码、游客拦截、重复提交、投币超时、回复目标和收藏变更。

## 个人中心

从首页右上角「我的」进入[个人中心](verification/personal-center.jpg)，左上角头像仍可直接管理账号。

- [观看历史](verification/personal-restored.jpg)按游客及各 UID 分开保存，每份保留最近 30 条视频与剧集记录。普通视频播放中每 15 秒、退到后台、切换分 P 或退出时保存位置。登录后合并云端视频历史，同一 BV 号保留较新的记录。进度只保存在本机，不自动上传。移除账号时清除对应本机记录。
- 在视频简介点击「＋ 稍后再看」，从[列表](verification/personal-later.jpg)打开或[确认移除](verification/personal-confirm.jpg)。
- [我的收藏](verification/personal-folders.jpg)可进入自己创建的收藏夹查看[视频](verification/personal-favorites.jpg)，在详情页调整收藏。
- [我的关注](verification/personal-following.jpg)展示 UP 主和签名，点击后按 UID 进入 UP 主主页。
- [个人资料](verification/personal-profile.jpg)展示头像、昵称、UID、等级、会员状态、硬币及可用的关注、粉丝、动态统计。资料只读。

### 模拟器验证记录

主应用实测[游客入口](verification/personal-guest.jpg)、登录引导、真实视频播放、强停重启后从 [08:03 续播](verification/personal-resumed.jpg)。覆盖安装后从 08:15 继续播放，返回时[更新至 08:20](verification/personal-updated.jpg)。见[主应用日志](verification/personal-live.log)。

使用账号章节的独立无网络权限测试包验证了以上五个页面，从收藏夹打开详情、加入稍后再看、取消和确认移除、刷新后[列表为空](verification/personal-removed.jpg)，以及[账号 A](verification/personal-history-a.jpg) 与[账号 B](verification/personal-history-b.jpg) 的历史切换。见[模拟响应日志](verification/personal-fixture.log)。未使用真实登录账号验证云端数据和写入，未做真机测试。

执行 `source scripts/env.sh` 后运行 `node tests/personal/check.mjs` 检查本机历史条数、账号隔离、去重、分页、收藏字段兼容和 UID 校验。

## 动态与 UP 主主页

- 首页点击「动态」查看关注动态。[游客](verification/dynamic-guest.jpg)可前往扫码登录。进入动态详情后可查看正文、图片、视频卡片、转发原文及互动计数。点视频卡片打开播放器，点原文打开原动态。详情接口失败会保留列表内容并提示重试。
- 从动态作者、播放器作者名或头像、「我的 → 我的关注」进入 UP 主主页。主页展示资料、签名、粉丝、投稿总数及关注状态，可切换「视频投稿」和「动态」。从播放器打开主页会结束当前播放并沿用历史记录保存逻辑。
- 视频投稿指浏览 UP 主发布的视频。空间投稿不可用时，用公开搜索结果按 UID 严格过滤，[页面标注来源](verification/dynamic-partial.jpg)，不保证完整或按发布时间排序。动态列表按字符串 ID 去重，按游标加载更多。

### 模拟器验证记录

主应用以游客身份从真实视频打开 [STN 工作室主页](verification/dynamic-space.jpg)，空间接口首次加载 29 条投稿。后续接口受限时显示 5 条同 UID 搜索结果，点开其中一条[正常播放](verification/dynamic-playback.jpg)并返回主页。网络探测中个人动态接口返回 HTTP 412，模拟器验证了[错误及重试入口](verification/dynamic-space-feed.jpg)。见[主应用日志](verification/dynamic-live.log)。

使用前述无网络权限的账号测试包验证模拟扫码后[关注动态](verification/dynamic-fixture-feed.jpg)、[详情正文](verification/dynamic-fixture-detail.jpg)、[作者主页](verification/dynamic-fixture-space.jpg)、关注与[个人动态](verification/dynamic-fixture-user.jpg)、[分页去重](verification/dynamic-fixture-more.jpg)、[转发原文展示](verification/dynamic-fixture-forward.jpg)、视频详情跳转，以及[从我的关注进入主页](verification/dynamic-fixture-following.jpg)。见[离线日志](verification/dynamic-fixture.log)。未用真实登录账号验证关注动态、动态详情和关注写入，未做真机测试。

执行 `source scripts/env.sh` 后运行 `node tests/dynamic/check.mjs` 验证长 ID、图文解析、游标去重、转发、详情 ID 校验、同名作者过滤和过期请求处理。

## 消息中心

[我的 → 消息中心](verification/messages-entry.jpg)提供五个分类。未读角标按服务端返回值显示，可点击刷新。应用不主动上报已读回执，不自动打开外部链接。

- [回复我的](verification/messages-replies.jpg)展示回复和引用内容。[查看动态](verification/messages-mention.jpg)可从 @ 通知打开[原动态](verification/messages-target.jpg)。可识别的视频链接打开视频详情，点发送者可前往 [UP 主主页](verification/messages-author.jpg)。
- [收到的赞](verification/messages-likes.jpg)合并最新与累计通知，按消息编号去重。[系统通知](verification/messages-system.jpg)显示标题、时间和正文。
- [私信](verification/messages-sessions.jpg)支持已有一对一会话、查看更早记录、[发送文字](verification/messages-chat.jpg)。不支持群聊和发送附件。发送失败或结果未确认时保留当前草稿，请刷新核对，不自动重发。离开会话会清空草稿。消息只保存在内存中。

### 模拟器验证记录

主应用验证了[游客入口](verification/messages-guest.jpg)和[登录引导](verification/messages-gate.jpg)。当前没有已授权的真实账号，未验证线上消息收发或真机运行，没有向其他用户发私信。

使用独立包名且无网络权限的账号测试包，验证[未读角标](verification/messages-menu.jpg)、上述五类消息、超过 JavaScript 安全整数范围的分页游标、重复项过滤、视频与动态跳转、[键盘展开时输入](verification/messages-keyboard.jpg)、本地发送确认及刷新。切换至第二个模拟账号后，[角标](verification/messages-menu-b.jpg)及[会话列表](verification/messages-empty.jpg)均为空。见[离线测试日志](verification/messages-fixture.log)。

执行 `source scripts/env.sh` 后运行 `node tests/messages/check.mjs`，覆盖游客拦截、分页、去重、图片地址限制、发信参数、重复发送、结果未确认和账号切换时取消待发请求。

## 搜索

点首页搜索框查看[热搜榜](verification/search-hot.jpg)与本机历史。输入停顿 280 毫秒后请求[搜索建议](verification/search-hints.jpg)，只采用最新输入的响应。点热搜、历史或建议直接提交。游客和各 UID 分别保留最近 20 个已提交搜索词，忽略大小写去重。通过「管理」删除单条或确认清空，移除账号时同时移除该账号的搜索历史。不缓存搜索结果。

- [视频](verification/search-video.jpg)支持综合、播放量、发布时间、弹幕、收藏、评论排序，并可叠加时长和分区筛选。点击结果进入播放器。
- [用户](verification/search-users.jpg)支持按粉丝数、等级升降序及用户类型筛选，点击进入 [UP 主主页](verification/search-profile.jpg)。
- [专栏](verification/search-article.jpg)支持按阅读量、发布时间、点赞和评论排序。专栏由系统打开。[番剧](verification/search-bangumi.jpg)和[影视](verification/search-film.jpg)结果直接打开应用内剧集详情。

### 模拟器验证记录

主应用以游客身份访问真实接口，返回 31 条热搜和 10 条 Rust 建议。点击[热搜](verification/search-trending-result.jpg)、[建议](verification/search-suggestion-result.jpg)和历史均能搜索。「rust教程」从 17 条追加至 36 条。验证[最多播放](verification/search-click.jpg)、[10–30 分钟](verification/search-length.jpg)、[叠加知识分区](verification/search-filters.jpg)、[粉丝降序](verification/search-fans.jpg)和五类结果。用 Conan 复测番剧和影视搜索，均可进入详情并返回搜索列表。

强停并重启后[恢复 4 条历史](verification/search-restored.jpg)，[删除一条](verification/search-deleted.jpg)后剩 3 条，[确认清空](verification/search-clear.jpg)并覆盖安装，[再次启动时列表为空](verification/search-after-restart.jpg)。见[模拟器日志](verification/search-live.log)。

执行 `source scripts/env.sh` 后运行 `node tests/search/check.mjs` 验证账号隔离、历史上限、去重和删除、输入防抖、过期响应、参数编码、筛选及跳转链接。未做真机及真实登录账号测试。

## 番剧和影视

首页点「番剧」进入[索引](verification/series-index.jpg)。横滑分类可浏览番剧、国创、[电影](verification/series-films.jpg)、电视剧、纪录片、综艺、我的追番、我的追剧。公开索引支持按播放量、更新时间和[评分](verification/series-sort.jpg)排序、刷新和[分页](verification/series-page.jpg)。返回索引保留位置。详情页可以追番、追剧或取消，游客点击后进入账号页。

2026-12-18 鸿蒙模拟器游客验证

- [《名侦探柯南》详情](verification/series-detail.jpg)显示 1286 条剧集。从[第一集](verification/series-play.jpg)打开[选集](verification/series-picker.jpg)切到[第二集](verification/series-second.jpg)。两集 DASH 均报 5411006，自动回退到 MP4，均有音视频轨道、首帧和对应弹幕，见[日志](verification/series.log)。
- [《让子弹飞》详情](verification/series-film-detail.jpg)区分普通话和四川话。游客播放普通话版时显示[平台提供的 6 分钟试看](verification/series-preview.jpg)。可用片源及观看时长由平台授权决定。
- 运行 `node tests/series/check.mjs` 验证分类、追番与取消请求、剧集映射、试看和空片源。游客点击追番已验证登录引导，未使用真实账号验证追番写入、列表同步或会员完整播放。

### 剧集播放与更新提醒

- 「我的 → 观看历史」按集保存本机进度，普通视频与剧集合计保留最近 30 条，每个账号与游客分别记录。每 5 秒、暂停、切集、退后台或退出播放器时保存剧集进度。点击历史、详情页的「继续播放」或未看完的剧集可续播。已看完的集数从头播放。
- 剧集默认顺序播放，点击模式按钮可修改。试看结束后不会自动连播或循环。跳过片头片尾默认关闭，开启后仅按平台提供的有效时间段跳转，保留片尾后的预告。每段只跳一次，回拖可重看。
- 登录后启动应用、回到前台时检查追番和追剧列表，自动检查间隔至少一分钟。番剧索引右上角刷新可立即检查。首次同步记录每部作品的最新集 ID，以后有变化时首页「番剧」显示圆点，索引顶部列出更新。打开详情后标为已读。提醒仅在应用内显示。

### 2026-12-18 鸿蒙模拟器验证

1. 游客使用真实片源播放《家庭教师 HITMAN REBORN!》，开启跳过后[跳过片头](verification/series-op.jpg)至 02:59。退出、强停、重启，从[观看历史](verification/series-history.jpg)进入第 1 集，[续播位置](verification/series-resume.jpg)为 03:03。
2. [跳过片尾](verification/series-ed.jpg)至 23:05，预告结束后[自动进入第 2 集](verification/series-auto.jpg)，跳过前 90 秒。详情页显示[第 1 集已看完和第 2 集进度](verification/series-continue.jpg)。覆盖安装正式构建后[恢复到第 2 集 01:33](verification/series-resumed-second.jpg)，暂停返回后进度更新到 01:40。见[播放日志](verification/series-resume.log)。
3. 临时测试构建注入模拟追番列表，验证[更新提示](verification/series-updates-fixture.jpg)、进入详情及[刷新后已读](verification/series-read-fixture.jpg)。已重新安装正常构建，未验证真实账号的新集发布。账号隔离、分页、切换账号时丢弃旧请求、设置持久化及连播边界由 `tests/series/check.mjs` 和 `tests/personal/check.mjs` 覆盖。

## 空降助手

「设置 → 播放偏好 → 空降助手」和普通视频「播放设置 → 空降助手」共用当前账号的偏好。默认关闭。开启后向 bsb.prts.cc 查询当前 BV 号与 CID 的社区标记，不传 B 站登录信息。赞助广告、自我推广、三连提醒默认处理一次，其他类别默认仅显示。整片标记不跳转，番剧沿用原有片头片尾开关。

2026-12-22 在 LookVideo_QA（API 26，未签名调试包）使用公开视频 `BV1NRUozkEGF` 验证。社区数据会变化，当时返回的赞助区间为 294300 至 327200 毫秒。

- 全局开启、切换手动模式，在播放器面板能看到相同规则和时间范围。手动模式进入区间后出现「跳过赞助广告」，点击跳到 05:27。
- 默认策略拖至 307515 毫秒，下一次跳转完成位置为 327200 毫秒。横屏回拖到 298773 毫秒后继续播放，未重复跳转。
- 2 倍速从 279056 毫秒播放约 7.9 秒后跳到 327200 毫秒。画中画和后台播放分别验证了相同落点。测试后恢复 1 倍速、后台播放关闭和空降助手关闭。
- 运行 `node tests/player/segments.mjs`、`node tests/player/check.mjs` 和 `node tests/personal/check.mjs` 复测请求隔离、冷却与重试、切分 P 过期响应、时间区间、片段解除静音和账号偏好。断网、切换画质和静音的片段联动以模拟事件验证，尚未完成真机验收。

## 弹幕发送与显示设置

播放器底栏点「发弹幕」，以打开输入框时的播放位置为发送时间。支持[8 种颜色、标准与小字预览](verification/dm-preview.jpg)，草稿在当前分 P 或剧集内保留。登录后可发送，收到弹幕 ID 才提示成功。切换剧集、退出播放或前往登录会清除草稿。

点「设置」调整字号（12–28 vp）、透明度（0–90%）、顶部显示区域（20–100%）和滚动速度（50–200%），可切换原色或纯白。最多屏蔽 50 个关键词，按子串匹配，忽略英文大小写。点词条删除，重置显示保留屏蔽词和发送样式。偏好按游客及各账号分别保存。

### 2026-12-18 鸿蒙模拟器验证

- 《家庭教师》第 2 集 01:55 暂停时，添加「盲猜」后[隐藏命中弹幕](verification/dm-filter.jpg)，[删除后恢复](verification/dm-unfiltered.jpg)。验证[滑块实时更新](verification/dm-slider.jpg)、[全屏侧栏](verification/dm-fullscreen.jpg)、[覆盖安装后恢复设置](verification/dm-restored.jpg)。
- 临时构建用本地响应替代发布请求，验证[失败保留内容](verification/dm-failed-fixture.jpg)、[重试成功提示](verification/dm-sent-fixture.jpg)。没有向公开视频发言，真实账号的发送权限、平台审核及公开可见性未验证。
- 恢复正常构建，验证[切至第 3 集后保留纯白与 20 vp](verification/dm-episode.jpg)、[切集弹幕日志](verification/dm-render.log)及[游客登录引导](verification/dm-guest.jpg)。完成后已恢复默认显示偏好。
- 执行 `source scripts/env.sh` 后运行 `node tests/danmaku/check.mjs` 和 `node tests/personal/check.mjs`，覆盖布局、关键词、参数编码、重复提交、过期响应、账号隔离和移除清理。

## 画中画、后台播放与定时关闭

在播放器右上角点[播放设置](verification/player-settings.jpg)，全屏时轻点画面也能看到入口。

- 选择「画中画」后可回到桌面或其他应用观看。系统小窗使用视频画面，应用内弹幕层留在主窗口。
- 后台播放默认关闭，按本次播放开启。开启后，切换应用或锁屏时继续播放。点击锁屏底部媒体卡片可展开[控制面板](verification/player-lock.jpg)。退出播放器后释放媒体会话和持续任务。
- 播放模式按账号分别记住普通视频和剧集的选择。普通视频默认播完停止，剧集默认顺序播放。多集或多 P 支持播完停止、顺序播放、单集循环和列表循环。单条内容仅显示停止与单集循环。列表范围为当前视频的分 P 或当前剧集。
- 定时关闭可选[播完本集](verification/player-end.jpg)或 1、5、15、30、60 分钟。按实际时间倒计时，暂停时也计时，切集不重置分钟倒计时。到期暂停、保存进度并关闭小窗，优先于连播和循环。选择「关闭」取消倒计时。

### 2026-12-18 鸿蒙模拟器实测

1. 《家庭教师》在[系统桌面小窗](verification/player-pip.jpg)持续播放。设置 1 分钟后到时暂停并关闭小窗，见[画中画日志](verification/player-pip.log)。
2. 锁屏上[暂停](verification/player-lock-paused.jpg)、继续、[切到第 4 集](verification/player-lock-next.jpg)，拖到 23:17 后[同一集重新播放](verification/player-lock-repeat.jpg)。改回顺序播放，选择「播完本集」，[第 4 集播完后停止](verification/player-stopped.jpg)。见[系统会话日志](verification/player-session.log)。
3. 再次验证封面和锁屏快进 15 秒。设置 1 分钟后回到桌面并锁屏，[到时暂停](verification/player-lock-expired.jpg)并释放后台任务，见[定时日志](verification/player-lock-timer.log)。关闭后台播放后重新进入画中画，桌面小窗暂停并恢复到应用，进度保持在 01:44。

运行 `source scripts/env.sh` 后执行 `node tests/player/check.mjs` 和 `node tests/personal/check.mjs`，覆盖四种模式、列表边界、试看限制、定时优先级、持续任务申请期间退出、旧连播偏好迁移与账号隔离。列表末尾循环回首集由逻辑测试覆盖，未做真机验证。

## 字幕与画面

播放器右上角或全屏控制栏点「字幕与画面」。

- 主字幕和副字幕分别选择已有语言轨道。两轨按各自的时间轴显示，不做自动翻译。切集后按语言匹配在线轨道，平台是否提供字幕及是否需要登录由视频权限决定。
- 也可通过系统文件选择器导入最多两份 UTF-8 编码的 SRT、WebVTT 文件，单份上限 2 MB。可与在线字幕搭配。切集或退出时清除本地轨道，不保存文件副本。
- 字号 12–30 vp，支持白、黄、蓝、绿、粗体、底色浓度、底部距离和重置。按账号保存样式。两条字幕共同提前或延后最多 10 秒，步长 0.1 秒，可归零。切集时偏移归零。
- 画面支持原始比例、裁切填满、拉伸、16:9、4:3、1:1。比例对当前播放页生效。画中画仅显示视频，独立字幕层留在应用内。画面自带的硬字幕无法单独关闭或修改。

### 2026-12-18 鸿蒙模拟器验证

1. 游客打开[普通视频](verification/captions-guest.jpg)时平台要求登录，剧集无在线字幕。用文件选择器导入[中文测试字幕](../tests/captions/LiliTest-ZH.srt)和[英文测试字幕](../tests/captions/LiliTest-EN.vtt)，在《家庭教师》第 4 集上验证[双语显示](verification/captions-dual.jpg)、[全屏](verification/captions-fullscreen.jpg)、[拖动进度](verification/captions-seek.jpg)和[切集清除](verification/captions-next.jpg)。
2. 同一画面暂停在 01:08，比较[零偏移](verification/captions-neutral.jpg)和[延后 9.9 秒](verification/captions-delayed.jpg)。主副字幕均从第二段回到第一段，归零后恢复。验证[颜色、粗体、背景和位置](verification/captions-style.jpg)及[裁切](verification/captions-crop.jpg)、[拉伸](verification/captions-stretch.jpg)、[方形画面](verification/captions-square.jpg)。
3. 执行 `source scripts/env.sh` 后运行 `node tests/captions/check.mjs` 与 `node tests/personal/check.mjs`。在线双轨加载、语言继承和过期响应使用模拟数据测试，真实登录账号的在线字幕及真机尚未验证。

## 视频详情页

普通视频的「相关推荐」首次打开时加载，过滤当前视频和重复项。平台返回合集或章节时，[简介](verification/details-home.jpg)显示相应入口。合集与分 P 独立选择，章节随分 P 更新。打开其他视频后，返回可恢复上一个视频的分 P 和进度。分享与复制使用同一公开链接，第二 P 起带页码，番剧和影视使用当前剧集的 ep 地址。

### 2026-12-18 鸿蒙模拟器验证

- 在 BV1ZnCyzUEUg 的 [82 条视频合集](verification/details-collection.jpg)中从第 82 条切到[第 81 条](verification/details-next.jpg)，[返回](verification/details-return.jpg)时恢复到 518877 毫秒。
- 在 BV1uZmoz2EKQ 的 [4 个章节](verification/details-chapters.jpg)中选择「RISC-V 虚拟机」，[跳到 01:38](verification/details-seek.jpg)。打开[相关推荐](verification/details-rust.jpg)首项后[播放 MP4](verification/details-related-playing.jpg)，[返回原视频](verification/details-related-return.jpg)时恢复到 111898 毫秒。详见[播放日志](verification/details.log)。
- 打开[系统分享面板](verification/details-share.jpg)后取消，未对外发送。[复制链接](verification/details-copy.jpg)后[粘贴到搜索框](verification/details-paste.jpg)，确认完整地址对应 BV1ZnCyzUEUg，未提交搜索。
- 执行 `source scripts/env.sh` 后运行 `node tests/details/check.mjs`，覆盖合集分组与去重、章节排序与过滤、分 P 和剧集链接、推荐失败重试与过期响应。共 11 组测试通过，未进行真机验证。

## 图文评论与楼中楼

评论支持热门与最新排序，切换排序会回到顶部并收起楼中楼。主评论预览最多两条回复，点击预览可展开、分页、点赞和指定对象回复。正文按平台返回的表情资源显示，缺少资源时保留文字。点击图片打开大图，可左右切换。

编辑器支持插入常用站内表情和 Emoji，可通过系统文件选择器添加、移除最多 3 张 JPG 或 PNG。点击发送后逐张转成最长边不超过 2048 像素的 JPEG 并上传，再提交评论。只选图片时正文使用「[图片]」。上传失败保留草稿，切换回复对象清空原草稿。图片上传参数参考[社区接口记录](https://github.com/Alterssss/dsh-bili-whale/issues/29)，真实服务端兼容性仍待确认。

### 2026-12-18 鸿蒙模拟器验证

- 主应用以游客身份打开 BV1ZnCyzUEUg，加载[热门 18 条](verification/comments-hot.jpg)、[楼中楼首屏 20 条](verification/comments-thread.jpg)、[最新 19 条](verification/comments-latest.jpg)。验证[图片与内联表情](verification/comments-images.jpg)、[打开大图](verification/comments-gallery.jpg)、[左右切换](verification/comments-gallery-next.jpg)及[游客点赞提示](verification/comments-guest.jpg)。见[真实网络日志](verification/comments-live.log)。
- 无网络权限的账号测试包验证主评论和楼中楼的[点赞](verification/comments-votes.jpg)与[取消点赞](verification/comments-unvote.jpg)，通过系统文件选择器[添加图片和两个表情](verification/comments-editor.jpg)，向模拟接口提交并[回显回复](verification/comments-posted.jpg)。[离线日志](verification/comments-fixture.log)记录 JPEG 编码和 root=51、parent=52、images=1。离线视频无法播放，表情保留文本。未使用真实账号写入，未验证线上上传、审核及真机表现。
- 主应用和离线包均构建成功。执行 `source scripts/env.sh` 后运行 `node tests/social/check.mjs` 验证表情解析、图片地址过滤、排序、点赞防重、上传失败保留草稿和退出取消。全部 11 组检查通过。

## 个人中心管理

- 历史列表按 BV 号合并，保留较新播放进度和已加载的云端删除标识。移除前会说明是否同时删除云端记录。仅清空本机历史会保留其他账号、搜索词及播放器设置。清空云端会影响该账号所有类型的历史，含本页未显示的记录，保留本机进度。
- 稍后再看支持单条移除、清理已观看和全部清空。已观看包含看过一部分的视频。
- 收藏夹可新建、改名、删除、移除视频或移动到其他收藏夹。新建默认私密，可切换为公开。默认收藏夹无编辑和删除入口。
- 我的关注支持分组筛选、新建、改名、删除和多选归组。取消全部自建分组可移回默认分组。系统分组不可改名或删除。接口参数参照[关注分组记录](https://github.com/pskdje/bilibili-API-collect/blob/main/docs/user/relation.md)。

### 2026-12-18 鸿蒙模拟器验证

主应用以游客身份进入[本机历史](verification/manage-guest.jpg)，取消清空并刷新后 10 条记录仍在。以下写入仅在独立无网络权限的账号测试包内执行，见[模拟接口日志](verification/manage.log)。

1. [确认移除](verification/manage-confirm.jpg)模拟历史后[刷新为空](verification/manage-empty.jpg)，验证[本机](verification/manage-local.jpg)与[云端](verification/manage-cloud.jpg)清空提示及调用。非空本机记录清除与偏好隔离由自动测试覆盖。
2. [移除已观看](verification/manage-later.jpg)后[保留一条](verification/manage-unwatched.jpg)，继续[清空](verification/manage-cleared.jpg)后为零条。
3. [新建私密收藏夹](verification/manage-folders.jpg)，将默认夹中的视频[移动](verification/manage-move.jpg)至[新夹](verification/manage-moved.jpg)，[改名](verification/manage-renamed.jpg)后[确认删除](verification/manage-delete.jpg)。
4. 新建 Rust 组，将模拟 UP 主[分入两组](verification/manage-assign.jpg)，按[分组筛选](verification/manage-group.jpg)，[改名](verification/manage-group-renamed.jpg)并[删除组后仍保留关注](verification/manage-group-deleted.jpg)。

主应用和离线包构建成功，11 组检查通过。可执行 `source scripts/env.sh` 后运行 `node tests/personal/check.mjs`。未验证真实账号云端写入与真机表现。

## 设置中心

从[我的](verification/settings-entry.jpg)进入[设置](verification/settings-home.jpg)，游客和每个账号各自保存本机偏好。移除账号会一并清理对应偏好。

- [默认画质](verification/settings-quality.jpg)支持自动及 360P 至 4K 的目标档位，实际画质由片源、编码和账号权限决定。[默认倍速](verification/settings-speed.jpg)支持 0.5 至 2 倍。播放器内临时切换画质和倍速不覆盖默认值。
- [视频和剧集播放模式](verification/settings-modes.jpg)分别设置。自动播放控制打开视频时是否开始播放，关闭后仍会请求片源并准备播放器。断点续播控制是否恢复已有进度，适用于普通视频和剧集。跳过片头片尾需有剧集时间标记。
- 弹幕可设置默认开关、[样式和关键词](verification/settings-dm.jpg)。在线字幕可自动开启，初次优先选择中文，否则使用首条可用轨道。支持[样式预览](verification/settings-style.jpg)，具体轨道、文件导入和偏移仍在播放器内设置。
- [历史记录与隐私](verification/settings-privacy.jpg)支持停写本机观看及搜索记录、关闭联网搜索建议、分别清空两类记录。[关闭记录](verification/settings-private.jpg)保留已有进度，若不想恢复旧进度可另行关闭续播。关闭建议仍可获取热搜及主动搜索。平台自身记录不受本机开关控制。
- [关于应用](verification/settings-about.jpg)显示安装包版本、项目地址和第三方许可说明。

### 2026-12-18 鸿蒙模拟器验证

1. 覆盖安装并重启后[恢复偏好](verification/settings-restored.jpg)。[关闭联网建议](verification/settings-suggest-off.jpg)，搜索 BV1uZmoz2EKQ，播放器以 480P、1.5 倍速[停在 02:09](verification/settings-paused.jpg)，[手动播放](verification/settings-playing.jpg)后核对[弹幕](verification/settings-dm-player.jpg)和[字幕样式](verification/settings-caption-player.jpg)。关闭本机记录后，返回时[原进度未变](verification/settings-unchanged.jpg)。
2. [关闭续播、开启自动播放](verification/settings-no-resume.jpg)，从观看历史进入同一视频，DASH 请求失败后回退 MP4，[从头以 360P、1.25 倍速播放](verification/settings-restart.jpg)。见[播放器日志](verification/settings.log)。
3. 主应用[取消清空](verification/settings-clear.jpg)，保留原数据并恢复测试前的偏好。独立离线包在[模拟账号](verification/settings-account.jpg)、[游客](verification/settings-switch.jpg)间切换，验证[切回恢复](verification/settings-switch-back.jpg)及搜索历史[清空前](verification/settings-clear-before.jpg)和[清空后](verification/settings-clear-after.jpg)。
4. 主应用和离线包构建成功，11 组脚本与 7 项 Rust 测试通过。自动字幕选轨使用模拟响应验证，游客样本的在线字幕需要登录。未验证会员画质、真实登录账号字幕及真机表现。

### 高清播放与网络恢复

- 在「我的 → 设置 → 优先编码」设置默认编码，也可以在播放器的[画质面板](verification/codec-list.jpg)临时切换。自动模式优先最高可用画质，同档优先 AVC。支持 720P、1080P、高帧率和最高 4K 档位，实际取决于片源、账号权限和系统解码能力。HEVC 或 AV1 启动失败时尝试兼容轨道，DASH 不可用时尝试 MP4。
- 模拟器[系统能力日志](verification/codec-capability.log)显示 HEVC 和 AV1 查询失败，线上游客样本实际播放 852×480 AVC。HEVC 和 AV1 已验证轨道选择、清单生成与回退，出画仍需支持对应编码的设备。
- 默认网络变化合并 350 毫秒内的连续通知。[离线](verification/codec-offline.jpg)时等待网络恢复，重新取流后[继续播放](verification/codec-resumed.jpg)或[保持暂停](verification/codec-pause.jpg)。播放停滞 10 秒会重连，连续失败按 1、2、4 秒间隔重试，耗尽后可手动重试。
- 独立测试包使用 HDC 反向端口提供的自制 [1080P AVC 测试片](verification/codec-hd.jpg)。实际断开媒体服务连接并注入网络变化事件，[日志](verification/codec-network.log)记录了 1 秒和 2 秒重试、恢复到 16.192 秒、保留 1.5 倍速。未进行 Wi-Fi 与蜂窝网络的物理切换。
- 首帧路径并行创建 AVPlayer 和取流，播放请求优先于章节与弹幕加载。模拟器从观看历史打开同一 CID 44523063872，统计自动播放从 open 到 startRenderFrame 的耗时，每组 3 次，均为 852×480 DASH。[改动前](verification/codec-before.log)为 1238、1144、1264 ms，中位数 1238 ms。[固定 1 秒缓冲](verification/codec-buffer.log)中位数 1678 ms，已撤销。[最终版本](verification/codec-after.log)为 1446、4550、1342 ms，中位数 1446 ms。续播位置和实时网络不同，样本没有显示首帧提速。番剧 CID 202978442 在 DASH 失败后回退到 360P MP4，含失败等待共耗时 7930 ms。

### 断点续播与番剧回退复测

- MP4 在准备阶段调用 `setPlaybackRange` 定位到断点。接口不可用或发生重连时，保留准备完成后的精确跳转。普通 DASH 在准备完成后优先定位，再读取轨道说明。
- 番剧在自动画质、自动编码、非试看且最高可用画质为 480P 及以下时，若自动播放等待准备超过 1250 ms，提前请求 MP4 地址。DASH 已就绪、用户暂停、切集或退出时不再主动替换。若 MP4 为试看或未获取到可用档位，继续等待 DASH。若提前切换后启动失败，再给 DASH 一次完整尝试。慢网下可能提前从 480P 切到 360P，手选画质、指定编码和高清片源保留原回退路径。
- [独立测试入口和统计方法](../tests/player/benchmark/README.md)固定游客身份和续播位置，分别测试普通视频 BV1uZmoz2EKQ 的 135 秒及《家庭教师》第 2 集的 123 秒。计时从取流到首帧，包含 DASH 回退，不含详情加载。
- ARM64 API 26 模拟器两组共 6 次每场景，普通视频中位数从 1492 ms 升至 2802 ms，番剧从 5711 ms 降至 3884.5 ms。把提前定位也用于 DASH 的[第一轮](verification/resume-range-1.log)和[第二轮](verification/resume-range-2.log)中，有一次在 6.5 秒窗口内未出画，因此未采用该实验方案。
- Mate 70 Pro（PLR-AL00，API 26）使用独立签名测试包，两轮分别记录[旧版第一组](verification/resume-phone-before-1.log)、[最终版第一组](verification/resume-phone-mp4.log)、[旧版第二组](verification/resume-phone-before-2.log)、[最终版第二组](verification/resume-phone-mp4-2.log)。每个版本每个场景 6 次，旧版第一组在最后一帧计时后暂停，缺测试结束标记，6 次首帧及续播位置均通过校验。两组之间另跑了[提前定位 DASH 的实验版](verification/resume-phone-range.log)，未计入最终结果。
- 真机普通 DASH 852×480 的首帧中位数为 1558.5 → 1500 ms，缩短 3.8%，网络波动下未证明稳定提速。番剧回退 MP4 480×360 为 5890 → 3482.5 ms，缩短 40.9%。最终版 6 次番剧首帧均在 3431 至 3539 ms 之间，均定位至 123000 ms。结果限于这些在线样本。

## 壁纸透明度与页面覆盖（2026-12-30）

在“我的 → 设置”中找到“本地壁纸”即可调节透明度。已有壁纸在松手时保存，新图只在点击“应用壁纸”后保存。0% 完全显示图片，100% 保留图片但隐藏背景，恢复默认会删除应用内副本并把下次初值恢复到 82%。

- Mate 90 Pro 模拟器沿用原图，旧值首次显示 82%。调至 40% 后，换图预览调至 71% 并取消，原图仍为 40%。0%、100% 和深浅模式均已检查。100% 时卡片恢复原色，调节入口仍在。最后恢复浅色、原图和 82%。
- Mate 70 Pro 真机使用本次生成的设置页截图。选图后预览值为 82%，调至 30% 并应用。删除相册测试原图并冷启动后，首页壁纸不透明度为 0.70。再调至 70% 并重启，读回 0.30。恢复默认并重启后无壁纸图层。未改系统壁纸。
- 设备验证使用含设置页分区改动的工作区构建。两端合计检查首页、番剧及剧集详情、关注动态、个人页、历史、待看、收藏、关注列表、个人资料、搜索输入与结果、账号管理、手机号登录、消息中心、UP 主主页、专栏、文集、设置首页与四个分区。播放详情和评论下方可见壁纸，全屏视频区域仍为黑底，返回后壁纸保留。私信会话、动态详情、分屏与画中画的真机补测见下文。
- 自动化覆盖偏好兼容、越界值、损坏文件、预览取消、连续保存和失败回滚。运行 `node tests/personal/wallpaper.mjs` 和 `node tests/navigation/check.mjs`。本轮非增量构建、21 个 Node 脚本及 27 个 Rust 测试通过，依赖专用布局输入的 `tests/visual/verify.mjs` 未计入。

### Mate 70 Pro 壁纸补测与修复（2026-12-30 下午）

HUAWEI Mate 70 Pro（PLR-AL00，1316 × 2832），基于 `ab94fe9` 和本地工作区，含同期设置页改动。保留原有壁纸和 17% 透明度，背景图片节点不透明度为 0.83。最终签名 HAP 的 SHA-256 为 `a59bf0cef36ef8d651dbf8c7ffdbe4334f6f574249f5df8389727ee4a1e0037f`。

**修复私信键盘引起的壁纸重新裁剪。** 键盘展开时页面高度缩到 1728 px，原先背景图片按页面高度填充。现在通过现有窗口观察器读取真实窗口高度，背景顶部对齐并裁剪溢出，列表和输入框继续由系统避让键盘。选图预览仍跟随预览面板大小。

| 场景 | 修复后真机操作与结果 |
| --- | --- |
| 私信会话 | 打开已有会话，展开并收起键盘。用未裁剪的 UI 布局核对，三次壁纸均为 1316 × 2832。列表底边从 2525 移至 1421 再复位，输入框顶边从 2561 移至 1457 再复位。气泡保留独立底色。未发送消息，未留存会话截图或正文。 |
| 动态详情 | 从关注动态进入长图文详情并滑动。卡片随内容滚动，背景图固定在窗口原点，列表背景透明，卡片底色为 `#D9FFFFFF`。返回后首页仍为原壁纸。 |
| 上下分屏 | Lili 在上，系统计算器在下。用窗口管理服务和未裁剪布局对照，窗口宽 1316 px、顶边 y=140，高度依次为 1332、1776、888、1776 px，壁纸与窗口边界一致。分屏中打开动态详情，退出后背景恢复至 1316 × 2832。左右分屏见下方独立补测。 |
| 画中画 | 1080P 视频进入系统小窗。小窗 XComponent 为 1232 × 693，只有视频，没有壁纸。移动小窗后，主窗口显示黑色视频占位区和返回按钮，详情保留壁纸。点击返回，画中画状态依次为 1、2、3、4，主画面恢复，背景尺寸和透明度不变。 |

非增量 HAP 构建、21 个 Node 脚本、27 个 Rust 测试及 `git diff --check` 通过。新增回归覆盖键盘避让与窗口改高的区别、页面与预览高度隔离。复测结束已退出分屏和画中画，返回首页。

### Mate 70 Pro 左右分屏补测（2026-12-30 15:06–15:09）

使用真机已安装的 Lili 1.0.0（设备记录的安装时间为 14:26:59，未核对该包的提交 ID），与系统计算器左右分屏。横屏分辨率 2832 × 1316。通过系统分隔条互换位置、拖动调整比例，对照窗口管理服务的窗口矩形、未裁剪的 UI 布局和真机画面。全程保留原壁纸，透明度 17%（图片节点不透明度 0.83）。

| Lili 位置 | 窗口左上角（px） | 窗口和壁纸宽 × 高（px） | 核对结果 |
| --- | --- | --- | --- |
| 左侧等分 | (140, 0) | 1332 × 1316 | 首页壁纸与窗口四边对齐 |
| 左侧放大 | (140, 0) | 2398 × 1316 | 首页网格重排，背景覆盖完整窗口 |
| 右侧等分 | (1500, 0) | 1332 × 1316 | 互换后首页与专栏均对齐，滚动正文时背景不随列表移动 |
| 右侧放大 | (434, 0) | 2398 × 1316 | 专栏阅读层保留，恢复等分后未见空白边或错位 |
| 退出分屏 | (0, 0) | 1316 × 2832 | 专栏回到竖屏，壁纸恢复整窗尺寸，透明度不变 |

拖动到一侧仅露出窄条时，系统将部分窗口移出屏幕。例如右侧窗口从 x=2566 开始，屏内只露出 266 px，窗口和壁纸实际宽度仍为 2398 px。按窗口边界核对，未把屏内可见宽度当成新的布局宽度。本次未发现需要修复的壁纸显示问题。

### 性能抽样

Mate 70 Pro 在设置首页分别以 70% 透明度和无壁纸运行 5 秒 ace、graphic 跟踪，均执行一次上滑和一次下滑。应用主线程 FlushLayoutTask 耗时 P95 分别为 1.181 ms 和 1.186 ms。两段触摸期间全屏 CommitLayers 间隔 P95 分别为 10.39 / 10.63 ms 和 10.29 / 11.40 ms。全屏提交间隔不是应用独立帧率。单轮结果仅供回归对照，未独立计量图片解码次数。

模拟器在“我的”和设置间往返 18 次，进程 PSS 从约 244 MiB 上升到约 253 MiB。第 10、14、18 次分别约 255、254、253 MiB，后半段未持续增长。该抽样无法排除长时内存问题。

## 搜索建议面板壁纸对齐（2026-12-31）

在 API 26 手机模拟器（1280 × 2832，保留原有壁纸与透明度）覆盖安装未签名调试包，游客身份，浅色模式。

- 点击首页搜索入口后，「搜索历史」和「热搜榜」标题使用与设置页相同的 `ink` 文字和双层 `start` 色阴影，搜索历史、热搜榜各自位于 `wallpaperSurface` 卡片内，卡片外的间隔区域透出壁纸，与设置首页的卡片效果一致。此前整页半透明蒙层已移除，列表行不再直接压在图片上。
- 输入「鸿蒙」后，「搜索『鸿蒙』」与联想词分别位于卡片内，联想词行间有分隔线；点击联想词进入结果页正常，结果页原有卡片样式未变化。
- 点击管理搜索历史后，标题切换为「搜索历史 · 点击移除」，清空与完成按钮可见，历史词条显示移除图标。测试后恢复非编辑状态并返回首页。
- 空历史、加载中、加载失败和深色模式未在本次模拟器检查中覆盖；真机未复测。

## 后续工作

- [ ] 优化普通视频 DASH 首帧加载速度，重点缩短断点续播耗时，减少网络波动造成的长时间等待。使用同一台真机、同一视频、相同画质和续播位置，在稳定网络和波动网络下分别对比优化前后的首帧耗时，记录中位数、慢样本和超时次数，并核对续播位置。复用[首帧对照测试](../tests/player/benchmark/README.md)，上次 Mate 70 Pro 实测中位数为 1500 ms。
