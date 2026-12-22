# Lili 源码模块与验证

本轮以 `81e41d5` 为基线。业务代码继续放在 `entry/src/main/ets`，不增加 HAR。只有在出现独立使用方、公开接口和依赖边界稳定后，再评估独立打包。

## 从哪里开始修改

| 功能 | 入口及状态归属 | 协作文件 |
| --- | --- | --- |
| 导航与返回 | `pages/Index.ets` 持有栈、键盘模式和首页位置。每次入栈创建一个 `NavigationPage` | `pages/NavigationHeader.ets` 组织首页标题、频道及番剧排序。列表页只接收 `ui/ScrollPage.ets`，播放器只依赖 `player/VideoRoute.ets` |
| 首页与搜索 | `home/FeedCatalog.ets` 为首页和搜索共用网格，维护列数与滚动事件。Index 决定是否允许翻页及恢复位置 | `home/ChannelPicker.ets` 负责频道选择，`search/SearchResults.ets` 负责搜索栏与结果卡片，`data/CoverUrl.ets` 只处理封面地址 |
| 播放页 | `player/WatchPage.ets` 持有会话、当前视频、面板与全屏状态 | WatchActions、WatchPicker、WatchInfo、WatchInfoTabs、SeriesInfo 和 DanmakuBar 处理展示与事件。WatchGesture 计算手势值，WatchProgress 判断续播分集、进度与完播标记 |
| 手机旋转 | `player/WatchPage.ets` 在后台、画中画或锁定时停止监听，恢复时重新检查姿态 | RotationSetting 共用账号偏好。PhoneRotation 监听系统设置和重力，VideoRotation 判断姿态与手动优先级，PlayerWindow 应用方向并恢复窗口。运行 `node tests/player/rotation.mjs` 验证策略 |
| 播放引擎 | `player/Playback.ets` 持有 HuiVideoSession、版本号和释放入口 | PlaybackRecovery 管理重试与卡顿计时。PlaybackOutput 串行关闭旧输出并校验异步回调所属的会话和输出实例 |
| 个人中心 | `personal/PersonalPage.ets` 处理编辑确认、当前列表和滚动位置 | LibraryListModel 管理分页、分组缓存和请求有效性。LibraryEditor 接收编辑字段。写操作仍复用 Management |
| 共享数据 | `data/Recent.ets` 保留调用入口，PreferenceStore 打开原有的 `lili_recent` | WatchHistory 读写本地历史，UserPreferences 管理用户选项，LibraryEntry 提供条目与合并规则，WatchLater 调用稍后再看接口。外观接入点在 ui/Appearance |

暂停、切集和退出前，WatchPage 按当前 CID 记录进度。未就绪或不足一秒时跳过写入，正常进度按秒取整，非预览完播记作 `-1`。续播优先读取路由指定的分集，番剧仍按剧集历史恢复。保留原来的用户键、游客隔离和清理范围。

## 范围核查

| 文件 | 拆分前行数 | 拆分后行数 |
| --- | ---: | ---: |
| player/WatchPage.ets | 1,221 | 984 |
| pages/Index.ets | 1,122 | 863 |
| player/Playback.ets | 694 | 627 |
| personal/PersonalPage.ets | 551 | 429 |

主源码从 84 个 ArkTS 文件、12,732 行变为 108 个文件、13,246 行。增加的代码包含组件输入、事件回调、存储接口和会话检查。按相对导入解析文件依赖，拆分前后均未发现文件循环引用。播放器原先可达 personal 下 4 个文件，现在为 0。`tests/navigation/check.mjs` 检查该边界，设置页仍可复用播放器面板。

- 账号、动态、消息、番剧和互动继续使用原有服务。各业务保留自己的请求失效规则。动态图片与字幕请求有各自的地址处理要求，不共用封面转换。
- Rust 的清单生成、码流选择、时间轴和缓存，以及 C++ 的渲染、着色器和桥接继续保留在原生层。此次只调整 ArkTS 端的输出与恢复职责。
- 构建脚本、工程配置、外部 HAR 和生成文件不参与源码搬迁。保留现有 Node 测试入口，更新加载路径和跨文件依赖。

## 验证

主包使用 `bash scripts/build.sh`，离线账号包使用 `bash tests/account/build-fixture.sh`。两者均构建成功。主包仍有 VideoShot 的 WRITE_IMAGEVIDEO 提示，与基线一致。

12 个 `tests/*/check.mjs`、播放器 segments、shaders、video-output 检查、14 个 Rust 测试、Clippy 和 harmony-ui 的 28 个核心测试通过。着色器检查可通过 `GLSLANG_VALIDATOR` 指定 glslang 可执行文件。新增测试覆盖播放器对个人中心的依赖、分集续播、预览与完播、手势边界和会话释放后到达的卡顿检查。

### 模拟器验收

在 HarmonyOS 7.0 手机模拟器上覆盖安装未签名调试包。首页、频道面板、番剧标签、搜索视频与用户结果可达。播放页读取已有进度，首帧播放位置为 12,000 ms。打开合集后，第一次返回关闭面板，第二次返回首页。离线账号包验证了模拟账号 A 切换游客再切回、历史列表、收藏夹和关注分组、取消编辑。`node tests/visual/verify.mjs <布局目录> --editor-keyboard` 所检查的两个保存按钮均完整可见。未在真机或真实登录账号上验收。

### 首帧与续播

按 [首帧测试方法](../tests/player/benchmark/README.md) 在独立包中交替运行旧、新、新、旧各 6 次。随后补充会话释放后的计时器校验，并用最终版追加 6 次。30 次均命中普通视频 135 秒或番剧 123 秒的目标位置，没有触发重新连接。

普通视频出现两种格式，完整样本未通过 `compare.mjs` 的同规格检查。以下按格式列出首帧耗时原始样本，单位为毫秒。每组样本较少，不能据此断言性能提升或回退。

| 版本 | 普通视频 MP4 640×360 | 普通视频 DASH 852×480 | 番剧 MP4 480×360 |
| --- | --- | --- | --- |
| 基线第一组 | 2200 | 1115、1170 | 2364、2719、2647 |
| 拆分第一组 | 2077 | 1284、1522 | 2705、2391、2687 |
| 拆分第二组 | 2141、2308、2000 | — | 2378、2905、2724 |
| 基线第二组 | 2204、2080、2048 | — | 2347、2875、2692 |
| 最终版复测 | 2059、2196 | 1376 | 2697、2819、2683 |
