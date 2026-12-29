<p align="center">
  <img src="AppScope/resources/base/media/app_icon.svg" width="88" alt="Lili 应用图标">
</p>

<h1 align="center">Lili</h1>

<p align="center">面向 HarmonyOS 的非官方哔哩哔哩客户端</p>

<p align="center">
  <img src="https://img.shields.io/badge/HarmonyOS-API_23%2B-1264E3" alt="HarmonyOS 最低 API 23">
  <img src="https://img.shields.io/badge/ABI-arm64--v8a-555555" alt="arm64-v8a">
  <img src="https://img.shields.io/badge/ArkUI-ArkTS-F34E79" alt="ArkUI / ArkTS">
</p>

<p align="center">
  <a href="#功能特性">功能特性</a> ·
  <a href="#快速开始">快速开始</a> ·
  <a href="docs/verification.md">开发与验证</a> ·
  <a href="#项目致谢">项目致谢</a>
</p>

Lili 使用 ArkUI 构建原生界面，可选择系统 AVPlayer 或 libmpv 播放视频，支持弹幕、双轨字幕和断点续播。游客可以浏览推荐、搜索和观看公开内容，无需自建后端。

## 应用预览

| 首页推荐 | 番剧与影视 | 播放与合集 |
| :---: | :---: | :---: |
| ![首页双列推荐与频道入口](docs/verification/feed.jpg) | ![按分类和评分浏览番剧](docs/verification/series-index.jpg) | ![视频播放、弹幕与合集选集](docs/verification/details-home.jpg) |

## 功能特性

| 场景 | 支持的操作 |
| --- | --- |
| 发现内容 | 在单行标题栏切换推荐、热门和排行榜，点击频道从面板选择分区，分类搜索视频、用户、专栏、番剧和影视 |
| 连续观看 | 切换分 P、合集和剧集，跳转章节，从上次进度继续播放 |
| 播放控制 | 切换画质、编码和倍速，使用画中画、后台播放和定时关闭 |
| 播放器 | 在「我的 → 设置 → 播放偏好 → 播放器」选择 AVPlayer（默认）或 libmpv。按账号保存，下次打开视频生效。Anime4K 仅支持 AVPlayer |
| 手机自动旋转 | 横拿进入全屏，竖回恢复详情页。在「播放设置」或「设置 → 播放偏好」选择跟随系统（默认）、始终开启或始终关闭。手动切换后保持所选布局，直到手机横竖方向改变 |
| [Anime4K 与视频截图](docs/ANIME4K.md) | 在播放设置中选关闭、效率或画质模式，点击播放器保存图标截取纯视频 PNG，可预览和分享 |
| 弹幕与字幕 | 调整弹幕样式、屏蔽关键词，组合两条在线或本地字幕，导入 SRT 和 WebVTT |
| 社区互动 | 浏览动态和 UP 主主页，查看消息，发送弹幕、图文评论和楼中楼回复 |
| 外观 | 在「我的 → 设置 → 外观」切换品牌粉和鸿蒙蓝，分别设置上滑时是否隐藏顶部导航栏和底部标签栏。偏好在本机共享，深浅色跟随系统 |
| 个人空间 | 扫码或短信登录，切换账号，管理历史、稍后再看、收藏夹和关注分组 |

登录后可点赞、投币和收藏。投币需要单独确认。部分互动只用测试数据验证过，具体范围见[功能说明与验证记录](docs/verification.md)。

## 快速开始

### 1. 准备环境

以下步骤适用于 macOS。安装 DevEco Studio、HarmonyOS SDK 和 Rust stable（此前验证使用 1.99.1），确保 Cargo 和 ohpm 可以访问软件源。工程目标为 API 26，最低兼容 API 23，当前仅构建 `arm64-v8a`。

[环境脚本](scripts/env.sh)默认使用 `/Applications/DevEco-Studio.app/Contents` 和 `~/.cargo/bin`。如果安装位置不同，请先设置 `DEVECO_HOME` 指向 DevEco Studio 的 `Contents` 目录。

### 本地 UI 依赖

在本仓库的父目录运行 `git clone git@github.com:Monkey0803/HAR.git HAR` 和 `bash HAR/init.sh --build lili`。已有统一 [HAR 仓库](https://github.com/Monkey0803/HAR) 时跳过克隆。保留签名配置，将旧的 toast_kit 模块路径改为 `../HAR/toast-kit`。

```text
lili/
HAR/harmony-ui/
HAR/harmony-motion/
HAR/toast-kit/
```

封面双向转场、播放器反馈、首屏入场和导航动效依赖 harmony_motion。已有本机配置需按示例补充模块，保留签名。详见[动效接入与验收](docs/MOTION.md)。

当前源码需配套包含 `HuiChipGroup.itemHeight`、`HuiChipGroupController`、`HuiIconButton.compactSize` 和标题栏参数 `titleBarBackground` 以及 `HuiSheetHeader`、`HuiSheet` 侧栏和提交保护、紧凑控件及 `refreshMaterialState()` 的 harmony-ui，旧版 `5eff88c` 无法单独构建本版。详见[组件与材质验收](docs/UI_VERIFICATION.md)。多个宿主共用 HAR 输出目录时请依次构建。账号离线测试脚本通过 rsync 复制模块源码到临时目录，不会覆盖共享模块。

### 2. 构建 HAP

在仓库根目录执行，首次构建需要联网。

```bash
source scripts/env.sh
rustup target add aarch64-unknown-linux-ohos
./scripts/build.sh
```

[构建脚本](scripts/build.sh)先编译 Rust 静态库，再安装 ohpm 依赖并执行非增量构建。修改 Rust 后请重新运行该脚本，避免复用旧产物。

### 3. 安装并启动

先用 `hdc list targets` 确认只连接了一台允许安装未签名调试包的 ARM64 模拟器。真机调试需在 DevEco Studio 中配置自己的签名。

```bash
hdc list targets
hdc install -r entry/build/default/outputs/default/entry-default-unsigned.hap
hdc shell aa start -a EntryAbility -b com.monkey0803.lili
```

## 技术架构

| 模块 | 职责 |
| --- | --- |
| [ArkTS 与 ArkUI](entry/src/main/ets/) | 管理页面、账号和播放状态，通过 NetworkKit 请求数据，使用 Canvas 绘制弹幕 |
| [C++ 桥接层](entry/src/main/cpp/bridge.cpp) | 通过 Node-API 向 ArkTS 暴露 Rust 能力，CMake 将桥接代码和静态库链接为 `liblili.so` |
| [Rust 核心](rust/src/) | 生成 DASH 清单，解码分段 Protobuf 弹幕，平滑播放时钟 |

播放 DASH 时，AVPlayer 使用 Rust 生成的本地清单和可用的分轨中继。libmpv 通过 `@mpv-ohos/mpv-arkts` 直接加载视频与独立音轨。模拟器使用软件解码，真机优先使用 OHCodec 硬件解码，硬解不可用时允许回退到软件解码。DASH 播放失败时，客户端会尝试可用的 MP4 片源。

## 开发与验证

- [源码模块与验证](docs/MODULES.md)列出页面状态归属、共享数据入口、播放恢复职责和拆分验收结果。
- [功能说明与验证记录](docs/verification.md)包含各模块的操作步骤、截图、日志、已知限制和后续工作。
- [断点续播与首帧测试](docs/verification.md#断点续播与番剧回退复测)分别记录模拟器和 Mate 70 Pro 的结果，附独立测试入口与统计方法。

<details>
<summary>运行 Rust 测试、静态检查和查看应用日志</summary>

以下命令在仓库根目录执行。查看日志前请先启动应用。

```bash
cargo test --manifest-path rust/Cargo.toml --locked
cargo clippy --manifest-path rust/Cargo.toml --all-targets -- -D warnings
hdc shell 'hilog -x -P $(pidof com.monkey0803.lili)' | grep 'Lili '
```

</details>

## 项目致谢

感谢以下项目和社区贡献者公开代码与接口资料。

- **[GiliGili](https://github.com/mengdehong/GiliGili)** 的[弹幕时钟](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/media-core/src/danmaku.rs)和[协议结构](https://github.com/mengdehong/GiliGili/blob/2904c99231b7dbd705779f2e4d732179acc7cec8/crates/adapter/src/bilibili/danmaku.rs)用于 Lili 的 Rust 核心。相关代码保留 [MIT 许可及版权声明](rust/GiliGili-LICENSE)（Copyright © 2026 wenmou）。
- **[Janson20 的 bilibili-api-collect 镜像](https://janson20.github.io/bilibili-api-collect-mirror/docs/login/cookie_refresh.html)** 提供登录会话续期流程参考。
- **[Alterssss/dsh-bili-whale](https://github.com/Alterssss/dsh-bili-whale/issues/29)** 的社区讨论记录了图文评论所需的图片上传参数。
- **[pskdje/bilibili-API-collect](https://github.com/pskdje/bilibili-API-collect/blob/main/docs/user/relation.md)** 提供关注分组接口参考。

[Rust 核心](rust/Cargo.toml)直接依赖 [prost](https://github.com/tokio-rs/prost) 和 [serde_json](https://github.com/serde-rs/json)，分别用于 Protobuf 解码和 JSON 处理。

## 使用限制与声明

Lili 是独立开发的非官方客户端，与哔哩哔哩官方无隶属关系。视频、字幕、画质和互动权限由平台决定，接口变化或网络限制可能影响使用。当前仅支持普通滚动弹幕，暂不支持高级弹幕特效。

反馈问题前，请移除截图和日志中的短信验证码、登录二维码、Cookie 及登录回调信息。

## 本地签名

在应用根目录运行 `bash ../HAR/init.sh lili`，加 `--build` 可编译。只提交无签名的 `build-profile.example.json5`。根 `build-profile.json5` 与可选的 `build-profile.local.json` 仅供本机使用。配置格式与迁移步骤见 [HAR 本地签名](https://github.com/Monkey0803/HAR#本地签名)。
