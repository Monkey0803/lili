# lili 外观与组件接入验证

## 本轮共享组件与材质迁移

本轮使用本机源码 HAR。lili 和 harmony-ui 需要一起交付，旧提交 `5eff88c` 缺少新增接口。HAR 工作区已有的 HuiButton、HuiChoiceChip、HuiIconButton、HuiSearch 和 HuiSegmentButton 改动保留在原处，其中紧凑按钮、选择标签和分段控件的接口已被 lili 使用。

| 场景 | 复用和保留的行为 |
|---|---|
| 首页、频道、番剧、动态、搜索 | 底栏沿用 huiFloatingTabs，首页搜索入口保留跳转语义，输入页用 HuiSearch。类型筛选用 HuiSegmentButton，频道和分类用 HuiChoiceChip。首页主标签保留重复点击刷新和折叠行为。 |
| 我的、消息、设置 | 复用 HuiCard、HuiSettingRow、HuiSection 和 HuiEmptyState。卡片、消息气泡和滚动内容不逐项开启玻璃。 |
| 账号、清理历史、个人管理、取消关注 | 5 处使用 huiConfirmDialog。移除、清空和删除默认危险色，取消关注使用主题色。账号和异步操作校验留在业务层。 |
| 编辑、评论、弹幕和私信 | 复用 HuiTextInput、HuiTextArea。分组和收藏夹上限 16 和 20，屏蔽词 30，弹幕 100，评论 1000，私信 500。评论保留选区和控制器。编辑面板用 huiSheetOptions 保留自适应高度。 |
| 播放和浮层 | 独立图标、播放器操作栏、浮层按场景使用交互玻璃、batchBar 和玻璃背板。视频上的白色图标、浮层内按钮和输入框避免重复挂载。横屏侧滑面板、字幕颜色预览和播放器手势由 lili 管理。 |
| 主题和开关 | 初始加载和回到前台刷新共享库缓存的系统材质状态与等级。API 26 模拟器复现 Switch 触摸时更新按压态导致反向回调，HuiToggle 的 Switch 改用原生按压反馈，保留系统材质。 |

### 本轮验证结果

- `bash scripts/build.sh` 和 `bash tests/account/build-fixture.sh` 通过，产物为未签名调试 HAP。lili 的 12 组 check.mjs、harmony-ui 的 8 项核心测试通过。新增测试覆盖关闭及重新开启材质、等级刷新、确认和取消回调、主题色和危险色。
- LookVideo 与 TwoFactor 的 entry 模块分别执行 default@CompileArkTS 通过，未进行这两个宿主的运行验收。
- API 26 手机模拟器验证品牌粉与鸿蒙蓝切换、自动播放开关关闭并重启、恢复开关、取消清空历史、搜索视频与用户、展开并切换频道、连续滚动、播放公开视频、浅色和深色播放设置。已恢复浅色、品牌粉和原开关值。
- 离线账号包模拟评论，在 LiliTest 中间插入 [doge] 后显示 Lili[doge]Test，计数 14/1000。私信输入 501 个 ASCII 字符后布局树读到 500 个字符，键盘弹出时输入框可见。未发送评论或私信。
- 系统材质状态变化使用模拟数据测试。仍需在支持光感的真机验证系统开关、帧率和耗电。API 23 至 25、平板、最大字体、读屏与真实账号写操作本轮未实测。

## 迁移前的历史记录

以下结果对应旧实现，开关、输入框和 HAR 依赖以本轮记录为准。

2026-12-18 在 HarmonyOS 7.0 API 26 手机和平板模拟器上验证。产物为未签名 arm64 调试 HAP。

### 构建和自动化

| 检查 | 结果 |
|---|---|
| `bash scripts/build.sh` | 通过，使用本地两个源码 HAR |
| 独立临时工程 | 通过，使用 `git archive 5eff88c` 导出的 harmony-ui 与 toast-kit 1.0.0，未依赖共享库未提交改动 |
| `bash tests/account/build-fixture.sh` | 通过，账号测试包使用离线数据，脚本复制两个 HAR 到独立目录 |
| 逐个运行 `node tests/<模块>/check.mjs` | 11 组通过，覆盖 account、captions、danmaku、details、dynamic、messages、personal、player、search、series、social |
| `node --test ../HAR/harmony-ui/tests/core.test.cjs` | 6 项通过 |
| `git diff --check` | 通过 |

Hvigor 仍提示 Missing module info for local modules。当前工具按包名查找工程模块名，带作用域的包名与 harmony_ui、toast_kit 不同。两个模块都执行了构建任务，应用安装后能加载共享控件。保留模块原名，未修改共享库。

### 模拟器验证

- 手机浅色与平板深色分别切换品牌粉、鸿蒙蓝。核对选中态、首页、设置页和应用重启。平板测试后恢复浅色。
- 在设置里关闭自动播放，强制停止并重新进入，确认关闭状态仍保留。恢复自动播放。切换白色弹幕后关闭并重新打开面板，确认状态保留，再恢复原值。
- 搜索 HarmonyOS，展开筛选并选择 10 分钟内，确认筛选文字完整、列表更新。公开内容验证播放、暂停、跳转、横竖屏切换、播放设置和字幕面板。
- 离线账号包打开评论，调出键盘，输入文本并插入表情。发送、表情与图片入口可见，没有向实际账号发送消息。离线包的模拟视频不用于验证解码或网络播放。
- 新增主题测试覆盖缺省值、非法值、写入异常、重启和清除账号记录。用户设置使用全局键，播放偏好仍按身份隔离。

### 实施中的调整

- API 26 模拟器上 HuiToggle 单次按压曾连续上报相反的两个值。统一使用 SwitchControl 包装原生 Toggle，保留 HuiMaterial.toggle、主题颜色和读屏名称。
- 三个 HuiSelect 平分一行时标签被裁切。改为按需展开、横向滚动。主题选择使用两个等宽 HuiChoiceChip。
- 共享输入框缺少现有光标、字数和键盘事件时，保留原控件。播放进度条使用 HuiSlider，点击或拖动结束时才跳转。

### 待验证

- 支持系统光感的物理设备上核对材质开关、按压及取消、切到系统设置再返回、播放帧率与耗电。共享库缓存材质能力，需特别验证运行期间重新开启效果。
- API 23 至 25 的回退表现、最大字体、完整读屏和全部页面组合仍需验收。未逐一触发全部异常提示。
- 未用真实账号执行登录续期、投币、发信、发布评论或其他写操作。离线与单元测试不代表线上验收。
