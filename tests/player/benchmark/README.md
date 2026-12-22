# 首帧对照测试

在独立测试工程副本中用本目录的 `Index.ets` 替换 `entry/src/main/ets/pages/Index.ets`，应用标识使用 `com.monkey0803.lili.startqa`。测试包只调用正式的 Playback、取流服务和系统播放器，使用游客身份，不读写主应用历史。两个版本使用相同入口，只更换 Playback 实现。真机需为测试包配置匹配设备与包名的调试签名。

每次启动依次播放普通视频和番剧，共交替三次。普通视频从 135 秒开始，每轮窗口 6.5 秒。番剧从 123 秒开始，每轮窗口 12.5 秒。每次窗口结束后释放播放器。保持应用前台，计时期间不操作回跳按钮。用同一设备和网络按旧、新、新、旧顺序跑两轮，分别保存每次启动从 `Lili benchmark round=1` 到 `Lili benchmark complete` 的 JSAPP 日志。测试日志只需要 Lili 播放事件。

```sh
node tests/player/benchmark/compare.mjs \
  docs/verification/resume-before-1.log docs/verification/resume-after-1.log \
  docs/verification/resume-before-2.log docs/verification/resume-after-2.log
```

统计从播放器发起首次取流到系统 startRenderFrame 回调的毫秒数，包含取流、解码准备、定位和格式回退。它不包括页面打开之前的视频详情加载。工具输出格式、两组样本、两组中位数和耗时降低百分比。旧版通过 seekDone 校验进度，新版读取首帧 currentTime。缺轮、重连、格式或尺寸不一致、进度偏差超过 250 ms 时停止比较，应单独报告原始结果。线上 CDN、片源权限和服务器响应会变化，不能用模拟器推算真机耗时。

## Mate 70 Pro 复测

实际真机执行顺序是旧版、最终版、实验版、旧版、最终版。实验版在 DASH 和 MP4 都设置起播范围，只用于判断是否保留 DASH 提前定位，单独记录在 `resume-phone-range.log`。首组旧版在第六次首帧和播放事件之后出现暂停，缺结束标记。比较工具会提示并逐次检查全部六次首帧及位置。两轮正式对照的命令如下。

```sh
node tests/player/benchmark/compare.mjs \
  docs/verification/resume-phone-before-1.log docs/verification/resume-phone-mp4.log \
  docs/verification/resume-phone-before-2.log docs/verification/resume-phone-mp4-2.log
```

## 列表预热与连续播放

在相同的工程副本中改用本目录的 `WarmStart.ets` 作为测试入口。它使用游客身份，每五次中四次播普通视频、一次播番剧，合计 20 次。每次先申请播放信息，在 Wi-Fi 上尝试预取 512 KiB 视频开头，再创建播放器，从零开始播放 5 秒。低清番剧在实测中没有消费前缀，正式策略跳过该部分。测试会消耗网络流量。

- `prefix bytes` 是已接收的媒体字节数，`servedPrefixBytes` 是本地实际响应的字节总数，重复区间也会计入。后者为零时未证明复用。
- `firstMs` 从本轮取流开始。这里测试入口已经完成预热，没有实际点击。正式页面的 `clickToFrameMs` 才能用于点击到首帧统计，包含重试与回退。
- 真机正式页面再观察至少 10 秒，结合 `bitrate`、`startupStalls`、`failed` 和播放位置判断有无升档中断。关闭自动播放、切账号、切网、后台及快速返回需另外测试。
- 固定续播的 `compare.mjs` 要求相同规格。出现 MP4 回退时分开报告不同格式及失败等待，不把不同规格的样本当成同画质提速证据。

[真机起播测试记录](../../../docs/STARTUP_PERFORMANCE.md)
