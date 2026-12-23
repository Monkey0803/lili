# Lili 原生动效接入与验收

## 开发入口

- 使用 Codex 的 `$harmony-motion`。例如“检查首页封面返回时的位置，复用已有控制器，保留首帧优先”。简单的按钮反馈先查已有组件，复杂转场再按 [HAR 文档](../../HAR/harmony-motion/README.md) 接入。
- [动效实验室](../../MotionPlayground/README.md) 是独立应用。当前场景由 [VideoDetailExpand.json](../motion-presets/VideoDetailExpand.json) 和生成的 [ArkTS](../entry/src/main/ets/motion/generated/VideoDetailExpand.ets) 提供默认值。业务校验及文件加载在 [Presets.ets](../entry/src/main/ets/motion/Presets.ets)。
- 仅首页 FeedCatalog 的视频卡片注册封面。用根节点和视频卡片在窗口内的实际坐标定位，按路由实例区分播放器。加载页和播放器都用 detailWidth 计算分栏。忽略分栏生效前的全宽测量。首页版本变化、目标失效、换视频、减少动态效果时降级。封面不接管命中测试。首帧回调立即撤掉入场封面，不等待动画结束。
- 方向由原有窗口和传感器逻辑处理。WatchPage 保留原播放器，播放器尺寸变化后协调控件、弹幕、字幕与恢复的详情区。退出全屏优先于退出详情。设置页不增加动效选项。

## 无需重建的调试

目标场景只允许一个 cover 共享元素，offset 为 0。预设以参数形式加载。新目标或业务行为需要重新接入。下列命令用于明确选定的独立测试包。已有覆盖时先备份，测试结束恢复。正式版无需 HDC。

```sh
source scripts/env.sh
hdc list targets -v
tool="$HOME/.codex/skills/harmony-motion/scripts/preset.cjs"
node "$tool" --device "$target" --id VideoDetailExpand --targets cover --out "$preset"
hdc -t "$target" file send -b "$bundle" "$preset" /data/storage/el2/base/haps/entry/files/VideoDetailExpand.json
```

重新进入前台后检查 motion-cover preset loaded，下一次转场生效。文件缺失使用内置值，错误数据保留本进程上一次有效配置。设备无权限时从实验室导出 JSON，用 --file 替代 --device，按项目构建流程生成默认值。

## 验收记录

基于 Lili 80283ac 和本机未提交修改，包含同时进行的起播优化。隔离包 com.monkey0803.lili.motionqa，API 26 模拟器，竖屏 1920×2400，横屏 2400×1920。未替换真机日常包。

| 项目 | 已获得的证据 |
| --- | --- |
| HAR | 独立 assembleHar 和 5 项 Node 测试，涵盖继承、锁定、非法输入、快照、中断、吸附、属性采样 |
| 实验室 | Debug、Release 构建。两种包将 active.json 改成无效对象后均恢复上一份“曲线”，还原有效文件后均打开“封面展开” |
| 交接 | API 26 模拟器 HDC 读取与本地 JSON 一致，生成配置参与编译。交错时间轴 0、140、280 ms，切换舒展后 0、180、360 ms。两侧共用定位时间 |
| 首页 | 176 → 602 → 176 vp。竖屏播放器 [0,190][1204,867]，横屏 [0,0][2400,1920]，恢复后回到原矩形，三次布局各一个 XComponent。返回卡片边界一致 |
| 首帧优先 | 临时设为 5000 ms 线性，HDC 定向写入后日志确认加载。中途封面 [28,208][479,462]，clickToFrameMs 为 2087，后续快照中已无飞行封面。随后写回默认预设 |
| 自动化 | navigation/check、navigation/motion、player/check、player/rotation 通过。覆盖加载失败、重复点击、提前返回、失效回调、来源移出屏幕、换视频、系统锁定和传感器事件等逻辑 |

### 点击到首帧

接入前快照与 P3 测试包交替运行各 5 次。均在热门首卡“替法老疼的人”上点击，使用在线网络与应用原有续播行为。各有一次在返回前没有采集到首帧日志，以下仅统计有效样本，cached 均为 false。中位数按中间值平均，P90 按向上取整的秩计算。单位为 ms。

| 路径 | 接入前样本 | P3 样本 |
| --- | --- | --- |
| 32 DASH，首次尝试 | 3269 | 4442、2474 |
| 16 MP4，第二次尝试 | 2869、3441、3164 | 2721、2160 |
| 混合样本中位数 / P90 | 3216.5 / 3441 | 2597.5 / 4442 |

续播起点为 10–17 秒，格式、重试及网络耗时有差异。样本少，混合 P90 上升，不能判定动效改善或拖慢起播。最终版还修正了平板分栏测量。需要固定片源、起点、画质及网络，扩大样本再判定性能。

### 复验

```sh
bash scripts/build.sh
node --test ../HAR/harmony-motion/tests/core.test.cjs
node tests/navigation/check.mjs
node tests/navigation/motion.mjs
node tests/player/check.mjs
node tests/player/rotation.mjs
node tests/visual/verify.mjs "$layouts" --motion
```

最后一条读取同一轮 uitest dumpLayout 的 before、regular、full、restored、after 五个 JSON 文件，分别对应首页、详情、全屏、恢复和返回首页。使用第一张卡片。快照只能确认采样点。真机 PLR-AL00 曾连接，未安装实验室，缺少对应签名。真机 HDC 数据交换、文件选择器往返、传感器左右横屏、连续反向、锁定、画中画、字幕弹幕和逐帧录屏仍待验收。尚不能据此排除瞬间闪黑、拉伸或掉帧。
