# lili 按钮图标化与一致性排查

基于 main 的 `3f51ecc`，检查 entry/src/main/ets 下全部 57 个 ArkTS 文件及本机安装的 harmony-ui 组件源码。只做静态排查，未改应用。P1 表示操作对象或状态可能被误解，P2 表示可减少拥挤或统一操作，P3 表示可选优化。优先级是设计建议。

**最适合直接去掉文字的是关注列表的“主页”和字幕偏移的加减号。** 播放器的“弹幕 开 / 关”也值得试用专用图标，前提是用户能看清当前状态。最大的误操作风险在字幕移除，同屏可能出现两个没有可见名称的垃圾桶。

## 先处理操作对象和状态

| 优先级及位置 | 发现 | 建议及验收场景 |
|---|---|---|
| P1 [CaptionSheet.ets:28](../entry/src/main/ets/player/CaptionSheet.ets#L28) [CaptionSheet.ets:57](../entry/src/main/ets/player/CaptionSheet.ets#L57) [CaptionSheet.ets:181](../entry/src/main/ets/player/CaptionSheet.ets#L181) | 可同时导入两条字幕，每条只显示垃圾桶。文件名传给了 label，平时无法从按钮旁看到。移除会取消对应的主副字幕选择，不删除磁盘文件。 | 每条显示文件名、主/副标记和行末 `trash`，保留“移除＋文件名”的读屏说明。导入两条名字相近的字幕，验证能单独移除副字幕且主字幕继续显示。 |
| P1 [SearchPanel.ets:28](../entry/src/main/ets/search/SearchPanel.ets#L28) [SearchPanel.ets:33](../entry/src/main/ets/search/SearchPanel.ets#L33) | 编辑前点词条搜索，编辑后点整行直接删除。叉号只在编辑时出现，35 高的行未显式区分两种读屏动作。 | 保留词条和 `xmark`，整颗词条只设一个焦点，分别读“搜索××”“移除搜索历史××”。验证退出编辑恢复搜索，清空全部仍需确认。 |
| P1 [CommentMedia.ets:79](../entry/src/main/ets/social/CommentMedia.ets#L79) | 图片角标是 16 号叉，点击框 24×24。多图时每张都叫“移除图片”。 | 保持角标小，扩大响应区到约 44×44，限制在对应 56×56 图片内；补按钮角色和第几张。用相邻图片检查点按、读屏顺序和删除后重新编号。 |
| P1 [CaptionSheet.ets:118](../entry/src/main/ets/player/CaptionSheet.ets#L118) [Captions.ets:120](../entry/src/main/ets/player/Captions.ets#L120) | 同一条 25 高的“提示 · 刷新”覆盖获取中、需登录、无字幕和失败。强制刷新会递增请求代次。 | 获取时显示进度并禁止重复刷新，需登录保留原因，失败或暂无字幕时提供独立刷新键。验证慢请求下不会连续发起刷新。 |
| P1 [CaptionSheet.ets:163](../entry/src/main/ets/player/CaptionSheet.ets#L163) [DanmakuSheet.ets:63](../entry/src/main/ets/player/DanmakuSheet.ets#L63) [Danmaku.ets:18](../entry/src/main/ets/player/Danmaku.ets#L18) | “重置样式”可能挨着“画面比例”，实际不重置比例。“重置显示”挨着“关键词屏蔽”，实际保留屏蔽词。 | 分别移回字幕样式、弹幕显示区域，保留范围文字，空间足够可加 `arrow_counterclockwise`。验证比例、屏蔽词、发送颜色和小字偏好不变。 |

## 可以改为纯图标的操作

下表的名称省略 `sys.symbol.`。图标独立显示时仍须提供动作标签。按钮可复用 [Appearance.ets:10](../entry/src/main/ets/ui/Appearance.ets#L10)，保持原回调和状态判断。

| 优先级及位置 | 当前 | 建议 | 适用条件 |
|---|---|---|---|
| P2 [PersonalPage.ets:404](../entry/src/main/ets/personal/PersonalPage.ets#L404) [PersonalPage.ets:411](../entry/src/main/ets/personal/PersonalPage.ets#L411) | 关注列表无自建分组时显示“主页” | `person`，读“查看某某主页” | 与私信页 [Index.ets:706](../entry/src/main/ets/pages/Index.ets#L706) 一致。左侧主体也进入主页，若保留右侧入口，避免重复朗读。已有分组时仍显示“分组”。 |
| P2 [CaptionSheet.ets:135](../entry/src/main/ets/player/CaptionSheet.ets#L135) | “−”“＋”用选择标签实现 | `minus`、`plus` | 操作是每次减/加 100 毫秒。保留偏移值和“归零”，到 ±10 秒禁用对应方向。 |
| P2 [WatchPage.ets:385](../entry/src/main/ets/player/WatchPage.ets#L385) | 弹幕 开 / 关 | `barrage_on`、`barrage_off` | 图形表示当前状态，读屏说明下一步操作，如“关闭弹幕”，同步选中态。若两种图形辨识度不足，继续显示开关文字。 |
| P2 [Discussion.ets:103](../entry/src/main/ets/social/Discussion.ets#L103) | 已展开线程末尾“收起回复” | `chevron_up` | 只在有回复且上下文清楚时使用，读“收起本条回复”。空态“暂无可见回复”保留文字，避免误认成回到顶部。 |
| P3 [PlaySheet.ets:29](../entry/src/main/ets/player/PlaySheet.ets#L29) | 画中画 | `smal_window_playback` | 本机 SDK 名称确为单个 l。设置面板空间足够时优先图文，仅在紧凑版试用纯图标。返回播放器仍显示状态。 |

## 保留信息，把动作交给图标

优先沿用首页 [Index.ets:498](../entry/src/main/ets/pages/Index.ets#L498) 的“原因＋刷新按钮”。长提示可以换行，整行若仍可点击，只提供一个操作焦点。重试沿用原有回调，尤其不能把分页重试改成刷新第一页。

| 优先级及位置 | 当前场景 | 建议 |
|---|---|---|
| P2 [SeriesPage.ets:198](../entry/src/main/ets/series/SeriesPage.ets#L198) [SeriesPage.ets:256](../entry/src/main/ets/series/SeriesPage.ets#L256) [SeriesPage.ets:290](../entry/src/main/ets/series/SeriesPage.ets#L290) | 检查更新失败、追番操作后刷新、列表或详情重试 | 提示旁用 `arrow_clockwise`，分别标明更新、刷新详情、重试加载。刷新不应再次执行追番。 |
| P2 [SearchPanel.ets:62](../entry/src/main/ets/search/SearchPanel.ets#L62) [DynamicPage.ets:74](../entry/src/main/ets/dynamic/DynamicPage.ets#L74) [Recommendations.ets:19](../entry/src/main/ets/player/Recommendations.ets#L19) | 建议、作者资料、相关推荐加载失败 | 保留失败对象，提取重试图标，参考首页。 |
| P2 [DynamicPage.ets:182](../entry/src/main/ets/dynamic/DynamicPage.ets#L182) [PersonalPage.ets:463](../entry/src/main/ets/personal/PersonalPage.ets#L463) [MessagePage.ets:122](../entry/src/main/ets/messages/MessagePage.ets#L122) | 错误与加载更多共用位置 | 仅失败时加刷新图标，正常时保留“加载更多”“查看更早消息”。消息重试保留 failedMore。 |
| P2 [Discussion.ets:100](../entry/src/main/ets/social/Discussion.ets#L100) [Discussion.ets:117](../entry/src/main/ets/social/Discussion.ets#L117) [ActionSheet.ets:80](../entry/src/main/ets/social/ActionSheet.ets#L80) | 楼中楼、评论、收藏夹重试 | 保留失败说明和层级。楼中楼与主评论不要共用同一请求。 |
| P2 [WatchPage.ets:562](../entry/src/main/ets/player/WatchPage.ets#L562) [WatchPage.ets:725](../entry/src/main/ets/player/WatchPage.ets#L725) [WatchPage.ets:729](../entry/src/main/ets/player/WatchPage.ets#L729) [Barrage.ets:56](../entry/src/main/ets/player/Barrage.ets#L56) | 章节、互动状态、弹幕失败 | 原因旁显示刷新，章节保留“章节”以区别合集。弹幕的“本段暂无弹幕”是空态，避免显示失败样式。 |
| P2 [PersonalPage.ets:323](../entry/src/main/ets/personal/PersonalPage.ets#L323) [PersonalPage.ets:332](../entry/src/main/ets/personal/PersonalPage.ets#L332) [SeriesPage.ets:203](../entry/src/main/ets/series/SeriesPage.ets#L203) | 管理分组、清理、当前分组、排序用文字字符 ▾ | 保留标题和当前值，将三处字符统一为 `chevron_down`。参考 [SettingsPage.ets:156](../entry/src/main/ets/personal/SettingsPage.ets#L156)，保留菜单锚点、截断和选中项。 |
| P2 [Discussion.ets:51](../entry/src/main/ets/social/Discussion.ets#L51) [Discussion.ets:127](../entry/src/main/ets/social/Discussion.ets#L127) | 查看 N 条回复、收起回复、写评论 | 数量旁用 `chevron_down` / `chevron_up`，输入入口用 `square_and_pencil` 加提示。区别于右侧对具体用户的回复。 |
| P2 [WatchPage.ets:386](../entry/src/main/ets/player/WatchPage.ets#L386) [WatchPage.ets:391](../entry/src/main/ets/player/WatchPage.ets#L391) | 发弹幕、弹幕设置 | “发弹幕”打开编辑器，建议保留文案，可配笔形图标。设置试用 `barrage_setting`，避免与搜索筛选共用滑杆。纸飞机仅用于最终发送。 |
| P3 [SeriesPage.ets:259](../entry/src/main/ets/series/SeriesPage.ets#L259) [MessagePage.ets:95](../entry/src/main/ets/messages/MessagePage.ets#L95) | 继续播放、查看视频或动态 | `play_fill` 配进度和集名；查看视频或动态可加 `chevron_right`，保留目的地。 |
| P3 [WatchPage.ets:556](../entry/src/main/ets/player/WatchPage.ets#L556) [WatchPage.ets:670](../entry/src/main/ets/player/WatchPage.ets#L670) [WatchPage.ets:731](../entry/src/main/ets/player/WatchPage.ets#L731) | 合集、选集、分集 | 可用 `chevron_down` 提示展开面板，保留标题、当前集和总数。 |
| P3 [CaptionSheet.ets:105](../entry/src/main/ets/player/CaptionSheet.ets#L105) [AccountPage.ets:101](../entry/src/main/ets/account/AccountPage.ets#L101) [SmsLogin.ets:157](../entry/src/main/ets/account/SmsLogin.ets#L157) | 导入字幕、扫码登录、重新加载 | 文字优先。导入可配 `plus`，重新加载可配 `arrow_clockwise`；扫码与手机号登录必须容易区分。 |

## 现有图标的一致性

| 优先级及位置 | 判断与建议 |
|---|---|
| P2 [MessagePage.ets:11](../entry/src/main/ets/messages/MessagePage.ets#L11) [WatchPage.ets:713](../entry/src/main/ets/player/WatchPage.ets#L713) [Discussion.ets:58](../entry/src/main/ets/social/Discussion.ets#L58) | “收到的赞”用 `heart`，视频和评论用 `hand_thumbsup`。建议通知也用拇指，避免心形被理解为追踪或收藏。保留分类名和未读数。 |
| P2 [Discussion.ets:61](../entry/src/main/ets/social/Discussion.ets#L61) [Index.ets:630](../entry/src/main/ets/pages/Index.ets#L630) [MessagePage.ets:11](../entry/src/main/ets/messages/MessagePage.ets#L11) | 回复、动态、回复通知共用 `message`。有文字的导航可保留。单条评论的回复按钮可试 `arrowshape_turn_up_left`，验证用户不会误认成返回。 |
| P2 [SearchPanel.ets:107](../entry/src/main/ets/search/SearchPanel.ets#L107) [CommentMedia.ets:89](../entry/src/main/ets/social/CommentMedia.ets#L89) [Appearance.ets:26](../entry/src/main/ets/ui/Appearance.ets#L26) | 筛选展开只换标签，表情切换有填充变化。底层 HuiIconButton 支持 selected，IconAction 未向下传递。建议按需透传选中态，并分别表达“已展开”和“筛选条件已生效”。 |
| P2 [WatchPage.ets:545](../entry/src/main/ets/player/WatchPage.ets#L545) [WatchPage.ets:716](../entry/src/main/ets/player/WatchPage.ets#L716) | 稍后再看从时钟变成禁用的对勾，入队过程中仅禁用。投币后仍为相同图形，主要靠颜色表达。可为入队提供进度和明确成功反馈，为已投币补非颜色标记，保留数量与读屏选中状态。 |
| P2 [Appearance.ets:26](../entry/src/main/ets/ui/Appearance.ets#L26) [ActionSheet.ets:41](../entry/src/main/ets/social/ActionSheet.ets#L41) [DanmakuSheet.ets:110](../entry/src/main/ets/player/DanmakuSheet.ets#L110) [MessagePage.ets:152](../entry/src/main/ets/messages/MessagePage.ets#L152) | 三处发送统一为纸飞机、空内容禁用、忙时转圈，值得保留。公共 busy 文案固定为“发送中”，若扩展到加载或入队，须支持相应提示。私信发送未确认时继续禁止重复提交。 |
| P2 [AccountPage.ets:81](../entry/src/main/ets/account/AccountPage.ets#L81) [PersonalPage.ets:413](../entry/src/main/ets/personal/PersonalPage.ets#L413) | 两处“更多”均为 21 号图标、44×44 菜单锚点，保持一致。可提取共同外观，标签加入账号或条目名。不要直接换成普通点击按钮而丢失 bindMenu。 |
| P2 [SettingsPage.ets:164](../entry/src/main/ets/personal/SettingsPage.ets#L164) [SettingsPage.ets:248](../entry/src/main/ets/personal/SettingsPage.ets#L248) | 清空历史与进入设置都显示右箭头。建议清空行用 `trash` 配范围、数量及确认，导航行保留右箭头。 |
| P2 [Index.ets:706](../entry/src/main/ets/pages/Index.ets#L706) [Index.ets:710](../entry/src/main/ets/pages/Index.ets#L710) | 私信发送时“查看主页”回调会提前返回，图标没有同步传 disabled。同步禁用状态，刷新键按实际请求状态判断。 |
| P2 [Appearance.ets:68](../entry/src/main/ets/ui/Appearance.ets#L68) [DanmakuSheet.ets:97](../entry/src/main/ets/player/DanmakuSheet.ets#L97) [CaptionSheet.ets:152](../entry/src/main/ets/player/CaptionSheet.ets#L152) | 色块为 32×42，选中统一黑色勾。核对深色样本上的辨识度，必要时增加对比描边。八个色块相邻时避免热区重叠。 |
| P3 [Index.ets:324](../entry/src/main/ets/pages/Index.ets#L324) [WatchPage.ets:551](../entry/src/main/ets/player/WatchPage.ets#L551) | 搜索结果的链接标记与复制链接共用 `link`。前者有行内容，后者与分享相邻，建议保留复制成功反馈和长按说明，不改成分享箭头。 |
| 保留 [Index.ets:433](../entry/src/main/ets/pages/Index.ets#L433) [SettingsPage.ets:156](../entry/src/main/ets/personal/SettingsPage.ets#L156) [MessagePage.ets:59](../entry/src/main/ets/messages/MessagePage.ets#L59) | 频道下拉 12，设置下拉和列表右箭头 14，结果行箭头 16，均为附属提示。按上下文分级，勿放大成独立按钮。 |
| 保留 [WatchPage.ets:362](../entry/src/main/ets/player/WatchPage.ets#L362) [WatchPage.ets:376](../entry/src/main/ets/player/WatchPage.ets#L376) [WatchPage.ets:474](../entry/src/main/ets/player/WatchPage.ets#L474) [WatchPage.ets:478](../entry/src/main/ets/player/WatchPage.ets#L478) [Index.ets:700](../entry/src/main/ets/pages/Index.ets#L700) | 播放/暂停与进入/退出全屏成对。全屏返回也可退出全屏，属于导航路径。两处播放设置都用齿轮。保留视频上的白色图标与深色衬底。 |
| 保留 [SearchPanel.ets:26](../entry/src/main/ets/search/SearchPanel.ets#L26) [PersonalPage.ets:319](../entry/src/main/ets/personal/PersonalPage.ets#L319) [PersonalPage.ets:393](../entry/src/main/ets/personal/PersonalPage.ets#L393) [DanmakuSheet.ets:70](../entry/src/main/ets/player/DanmakuSheet.ets#L70) [DanmakuSheet.ets:77](../entry/src/main/ets/player/DanmakuSheet.ets#L77) [ActionSheet.ets:25](../entry/src/main/ets/social/ActionSheet.ets#L25) | 新建用加号，编辑用笔，完成用勾，清空用垃圾桶，关闭或移除单个临时项用叉。对话框确认保留文字。 |
| 保留 [Index.ets:501](../entry/src/main/ets/pages/Index.ets#L501) [Index.ets:506](../entry/src/main/ets/pages/Index.ets#L506) [Index.ets:660](../entry/src/main/ets/pages/Index.ets#L660) [Index.ets:674](../entry/src/main/ets/pages/Index.ets#L674) [Index.ets:691](../entry/src/main/ets/pages/Index.ets#L691) [AccountPage.ets:35](../entry/src/main/ets/account/AccountPage.ets#L35) [Discussion.ets:85](../entry/src/main/ets/social/Discussion.ets#L85) | 顺时针刷新或重试，逆时针重置筛选，上箭头回顶，放大镜搜索。给“重置”补全对象“重置搜索筛选”。 |
| 保留 [Appearance.ets:39](../entry/src/main/ets/ui/Appearance.ets#L39) [WatchPage.ets:713](../entry/src/main/ets/player/WatchPage.ets#L713) [Discussion.ets:58](../entry/src/main/ets/social/Discussion.ets#L58) | 视频与评论点赞共用 20 号图标、6 间距、44 高的 CountAction。点赞和收藏用描边/填充区分状态，计数和动作一起朗读。 |

## 建议保留文字的操作

| 位置 | 理由 |
|---|---|
| [Index.ets:621](../entry/src/main/ets/pages/Index.ets#L621) [NavigationStyle.ets:5](../entry/src/main/ets/ui/NavigationStyle.ets#L5) [Index.ets:412](../entry/src/main/ets/pages/Index.ets#L412) [SearchPanel.ets:101](../entry/src/main/ets/search/SearchPanel.ets#L101) [SeriesPage.ets:177](../entry/src/main/ets/series/SeriesPage.ets#L177) | 首页、番剧、动态、我的保留图文导航。频道、分类、排序和筛选值依赖具体名称。番剧的播放三角有标签，不与播放器按钮混淆。 |
| [Index.ets:698](../entry/src/main/ets/pages/Index.ets#L698) [WatchPage.ets:477](../entry/src/main/ets/player/WatchPage.ets#L477) [WatchPage.ets:394](../entry/src/main/ets/player/WatchPage.ets#L394) [WatchPage.ets:405](../entry/src/main/ets/player/WatchPage.ets#L405) [WatchPage.ets:673](../entry/src/main/ets/player/WatchPage.ets#L673) [PlaySheet.ets:42](../entry/src/main/ets/player/PlaySheet.ets#L42) | “字幕与画面”同时管理字幕和比例，两处保持同名。画质、倍速、选集号、播放模式、跳过片头片尾、定时关闭均显示当前值。 |
| [CaptionSheet.ets:76](../entry/src/main/ets/player/CaptionSheet.ets#L76) [CaptionSheet.ets:157](../entry/src/main/ets/player/CaptionSheet.ets#L157) [DanmakuSheet.ets:103](../entry/src/main/ets/player/DanmakuSheet.ets#L103) [SettingsPage.ets:211](../entry/src/main/ets/personal/SettingsPage.ets#L211) | 字幕轨道、“关闭”、粗体、标准/小字、设置开关保留文字。标准/小字可复用选择标签，避免只靠颜色识别。 |
| [DynamicPage.ets:62](../entry/src/main/ets/dynamic/DynamicPage.ets#L62) [WatchPage.ets:745](../entry/src/main/ets/player/WatchPage.ets#L745) [SeriesPage.ets:250](../entry/src/main/ets/series/SeriesPage.ets#L250) [ActionSheet.ets:61](../entry/src/main/ets/social/ActionSheet.ets#L61) [ActionSheet.ets:70](../entry/src/main/ets/social/ActionSheet.ets#L70) [ActionSheet.ets:98](../entry/src/main/ets/social/ActionSheet.ets#L98) | 关注、追番/追剧、取消关注、确认投币、核对状态和保存收藏需要明确动作、金额或结果。 |
| [AccountPage.ets:43](../entry/src/main/ets/account/AccountPage.ets#L43) [AccountPage.ets:58](../entry/src/main/ets/account/AccountPage.ets#L58) [AccountPage.ets:99](../entry/src/main/ets/account/AccountPage.ets#L99) [SmsLogin.ets:24](../entry/src/main/ets/account/SmsLogin.ets#L24) [SmsLogin.ets:193](../entry/src/main/ets/account/SmsLogin.ets#L193) [Index.ets:803](../entry/src/main/ets/pages/Index.ets#L803) | 登录方式、账号切换、验证、重新读取、续期和稍后处理涉及不同身份与后果。保留选项说明。 |
| [PersonalPage.ets:254](../entry/src/main/ets/personal/PersonalPage.ets#L254) [PersonalPage.ets:295](../entry/src/main/ets/personal/PersonalPage.ets#L295) [PersonalPage.ets:317](../entry/src/main/ets/personal/PersonalPage.ets#L317) [PersonalPage.ets:352](../entry/src/main/ets/personal/PersonalPage.ets#L352) [PersonalPage.ets:410](../entry/src/main/ets/personal/PersonalPage.ets#L410) | 保存、删除收藏夹或分组、清空本机/云端、移除已观看、移动和设置分组的范围不同。菜单可以配图标，不能只留图标。 |
| [WatchPage.ets:451](../entry/src/main/ets/player/WatchPage.ets#L451) [WatchPage.ets:454](../entry/src/main/ets/player/WatchPage.ets#L454) [DynamicPage.ets:151](../entry/src/main/ets/dynamic/DynamicPage.ets#L151) [SeriesPage.ets:208](../entry/src/main/ets/series/SeriesPage.ets#L208) [Discussion.ets:120](../entry/src/main/ets/social/Discussion.ets#L120) | 画中画返回、播放失败原因、登录后可见、加载更多均需要解释下一步。 |

## 复用与验证

- 公共入口见 [Appearance.ets:21](../entry/src/main/ets/ui/Appearance.ets#L21)。普通图标按紧凑模式使用 20 或 21，视频覆盖层采用白色。依赖中的 HuiIconButton 支持长按提示，HuiButton 紧凑模式设有 48×48 响应区。比对点击范围时要看实际响应区，不能只看字形大小。弹层关闭沿用 HuiSheetHeader。
- 优先验证双字幕、历史编辑和图片移除，再检查窄屏播放器、全屏、放大字体、深浅主题、蓝/粉强调色和玻璃背景。播放器切换后应继续唤醒控制栏。读屏逐项验证焦点、对象、状态、禁用及加载，防止父行和子按钮重复响应。
- 候选名称已对照本机 DevEco Studio 默认 SDK 的 `ets/build-tools/ets-loader/sysResource.js`。项目最低兼容 API 23，目标版本 26。名称存在不保证低版本字形和布局正确，新增图标须在最低兼容版本与目标版本验证，辨识度不足时保留原文案。
- 本次未构建或运行应用，未对动态网页内部、系统选择器及第三方组件库的其他页面做审计。以下清单记录静态调用位置，重复渲染的列表按模板计数，回调、包装组件和资源引用会重叠，不能相加得到用户可见按钮总数。

## 附录 A · 控件与事件索引

点击行号跳转到源码。自定义构建器的各个业务入口见正文。

| 文件 | IconAction | CountAction | HuiButton | onClick | bindMenu |
|---|---|---|---|---|---|
| account/AccountPage.ets | [35](../entry/src/main/ets/account/AccountPage.ets#L35)、[85](../entry/src/main/ets/account/AccountPage.ets#L85) | — | [58](../entry/src/main/ets/account/AccountPage.ets#L58)、[76](../entry/src/main/ets/account/AccountPage.ets#L76)、[99](../entry/src/main/ets/account/AccountPage.ets#L99)、[101](../entry/src/main/ets/account/AccountPage.ets#L101)、[103](../entry/src/main/ets/account/AccountPage.ets#L103) | — | [83](../entry/src/main/ets/account/AccountPage.ets#L83) |
| account/SmsLogin.ets | — | — | [24](../entry/src/main/ets/account/SmsLogin.ets#L24)、[157](../entry/src/main/ets/account/SmsLogin.ets#L157)、[193](../entry/src/main/ets/account/SmsLogin.ets#L193) | — | — |
| dynamic/DynamicPage.ets | — | — | [62](../entry/src/main/ets/dynamic/DynamicPage.ets#L62)、[151](../entry/src/main/ets/dynamic/DynamicPage.ets#L151) | [74](../entry/src/main/ets/dynamic/DynamicPage.ets#L74)、[90](../entry/src/main/ets/dynamic/DynamicPage.ets#L90)、[102](../entry/src/main/ets/dynamic/DynamicPage.ets#L102)、[134](../entry/src/main/ets/dynamic/DynamicPage.ets#L134)、[143](../entry/src/main/ets/dynamic/DynamicPage.ets#L143)、[183](../entry/src/main/ets/dynamic/DynamicPage.ets#L183) | — |
| messages/MessagePage.ets | [152](../entry/src/main/ets/messages/MessagePage.ets#L152) | — | [65](../entry/src/main/ets/messages/MessagePage.ets#L65) | [80](../entry/src/main/ets/messages/MessagePage.ets#L80)、[96](../entry/src/main/ets/messages/MessagePage.ets#L96)、[123](../entry/src/main/ets/messages/MessagePage.ets#L123) | — |
| pages/Index.ets | [501](../entry/src/main/ets/pages/Index.ets#L501)、[506](../entry/src/main/ets/pages/Index.ets#L506)、[656](../entry/src/main/ets/pages/Index.ets#L656)、[660](../entry/src/main/ets/pages/Index.ets#L660)、[674](../entry/src/main/ets/pages/Index.ets#L674)、[689](../entry/src/main/ets/pages/Index.ets#L689)、[691](../entry/src/main/ets/pages/Index.ets#L691)、[700](../entry/src/main/ets/pages/Index.ets#L700)、[706](../entry/src/main/ets/pages/Index.ets#L706)、[710](../entry/src/main/ets/pages/Index.ets#L710) | — | [803](../entry/src/main/ets/pages/Index.ets#L803) | [325](../entry/src/main/ets/pages/Index.ets#L325)、[392](../entry/src/main/ets/pages/Index.ets#L392)、[439](../entry/src/main/ets/pages/Index.ets#L439)、[658](../entry/src/main/ets/pages/Index.ets#L658)、[699](../entry/src/main/ets/pages/Index.ets#L699)、[805](../entry/src/main/ets/pages/Index.ets#L805) | — |
| personal/PersonalPage.ets | [319](../entry/src/main/ets/personal/PersonalPage.ets#L319)、[321](../entry/src/main/ets/personal/PersonalPage.ets#L321)、[393](../entry/src/main/ets/personal/PersonalPage.ets#L393)、[417](../entry/src/main/ets/personal/PersonalPage.ets#L417) | — | [254](../entry/src/main/ets/personal/PersonalPage.ets#L254)、[371](../entry/src/main/ets/personal/PersonalPage.ets#L371) | [214](../entry/src/main/ets/personal/PersonalPage.ets#L214)、[234](../entry/src/main/ets/personal/PersonalPage.ets#L234)、[258](../entry/src/main/ets/personal/PersonalPage.ets#L258)、[266](../entry/src/main/ets/personal/PersonalPage.ets#L266)、[404](../entry/src/main/ets/personal/PersonalPage.ets#L404)、[464](../entry/src/main/ets/personal/PersonalPage.ets#L464) | [325](../entry/src/main/ets/personal/PersonalPage.ets#L325)、[334](../entry/src/main/ets/personal/PersonalPage.ets#L334)、[415](../entry/src/main/ets/personal/PersonalPage.ets#L415) |
| personal/SettingsPage.ets | — | — | — | — | [159](../entry/src/main/ets/personal/SettingsPage.ets#L159) |
| player/CaptionSheet.ets | [183](../entry/src/main/ets/player/CaptionSheet.ets#L183) | — | — | [105](../entry/src/main/ets/player/CaptionSheet.ets#L105)、[120](../entry/src/main/ets/player/CaptionSheet.ets#L120)、[165](../entry/src/main/ets/player/CaptionSheet.ets#L165) | — |
| player/DanmakuSheet.ets | [70](../entry/src/main/ets/player/DanmakuSheet.ets#L70)、[110](../entry/src/main/ets/player/DanmakuSheet.ets#L110) | — | [113](../entry/src/main/ets/player/DanmakuSheet.ets#L113) | [65](../entry/src/main/ets/player/DanmakuSheet.ets#L65)、[79](../entry/src/main/ets/player/DanmakuSheet.ets#L79)、[104](../entry/src/main/ets/player/DanmakuSheet.ets#L104)、[106](../entry/src/main/ets/player/DanmakuSheet.ets#L106) | — |
| player/PlaySheet.ets | — | — | [29](../entry/src/main/ets/player/PlaySheet.ets#L29) | — | — |
| player/Recommendations.ets | — | — | — | [19](../entry/src/main/ets/player/Recommendations.ets#L19)、[38](../entry/src/main/ets/player/Recommendations.ets#L38) | — |
| player/WatchPage.ets | [362](../entry/src/main/ets/player/WatchPage.ets#L362)、[376](../entry/src/main/ets/player/WatchPage.ets#L376)、[391](../entry/src/main/ets/player/WatchPage.ets#L391)、[463](../entry/src/main/ets/player/WatchPage.ets#L463)、[474](../entry/src/main/ets/player/WatchPage.ets#L474)、[478](../entry/src/main/ets/player/WatchPage.ets#L478)、[545](../entry/src/main/ets/player/WatchPage.ets#L545)、[550](../entry/src/main/ets/player/WatchPage.ets#L550)、[551](../entry/src/main/ets/player/WatchPage.ets#L551) | [713](../entry/src/main/ets/player/WatchPage.ets#L713)、[716](../entry/src/main/ets/player/WatchPage.ets#L716)、[719](../entry/src/main/ets/player/WatchPage.ets#L719) | [451](../entry/src/main/ets/player/WatchPage.ets#L451)、[454](../entry/src/main/ets/player/WatchPage.ets#L454)、[673](../entry/src/main/ets/player/WatchPage.ets#L673)、[675](../entry/src/main/ets/player/WatchPage.ets#L675)、[745](../entry/src/main/ets/player/WatchPage.ets#L745) | [356](../entry/src/main/ets/player/WatchPage.ets#L356)、[503](../entry/src/main/ets/player/WatchPage.ets#L503)、[559](../entry/src/main/ets/player/WatchPage.ets#L559)、[564](../entry/src/main/ets/player/WatchPage.ets#L564)、[671](../entry/src/main/ets/player/WatchPage.ets#L671)、[691](../entry/src/main/ets/player/WatchPage.ets#L691)、[693](../entry/src/main/ets/player/WatchPage.ets#L693)、[695](../entry/src/main/ets/player/WatchPage.ets#L695)、[726](../entry/src/main/ets/player/WatchPage.ets#L726)、[729](../entry/src/main/ets/player/WatchPage.ets#L729)、[737](../entry/src/main/ets/player/WatchPage.ets#L737)、[741](../entry/src/main/ets/player/WatchPage.ets#L741)、[742](../entry/src/main/ets/player/WatchPage.ets#L742) | [398](../entry/src/main/ets/player/WatchPage.ets#L398) |
| search/SearchPanel.ets | [26](../entry/src/main/ets/search/SearchPanel.ets#L26)、[28](../entry/src/main/ets/search/SearchPanel.ets#L28)、[53](../entry/src/main/ets/search/SearchPanel.ets#L53)、[107](../entry/src/main/ets/search/SearchPanel.ets#L107) | — | — | [39](../entry/src/main/ets/search/SearchPanel.ets#L39)、[57](../entry/src/main/ets/search/SearchPanel.ets#L57)、[62](../entry/src/main/ets/search/SearchPanel.ets#L62)、[72](../entry/src/main/ets/search/SearchPanel.ets#L72) | — |
| series/SeriesPage.ets | — | — | [208](../entry/src/main/ets/series/SeriesPage.ets#L208)、[250](../entry/src/main/ets/series/SeriesPage.ets#L250) | [192](../entry/src/main/ets/series/SeriesPage.ets#L192)、[198](../entry/src/main/ets/series/SeriesPage.ets#L198)、[226](../entry/src/main/ets/series/SeriesPage.ets#L226)、[256](../entry/src/main/ets/series/SeriesPage.ets#L256)、[261](../entry/src/main/ets/series/SeriesPage.ets#L261)、[274](../entry/src/main/ets/series/SeriesPage.ets#L274)、[292](../entry/src/main/ets/series/SeriesPage.ets#L292) | [204](../entry/src/main/ets/series/SeriesPage.ets#L204) |
| social/ActionSheet.ets | [25](../entry/src/main/ets/social/ActionSheet.ets#L25)、[41](../entry/src/main/ets/social/ActionSheet.ets#L41) | — | [16](../entry/src/main/ets/social/ActionSheet.ets#L16)、[61](../entry/src/main/ets/social/ActionSheet.ets#L61)、[65](../entry/src/main/ets/social/ActionSheet.ets#L65) | [30](../entry/src/main/ets/social/ActionSheet.ets#L30)、[81](../entry/src/main/ets/social/ActionSheet.ets#L81)、[94](../entry/src/main/ets/social/ActionSheet.ets#L94) | — |
| social/CommentMedia.ets | [89](../entry/src/main/ets/social/CommentMedia.ets#L89)、[92](../entry/src/main/ets/social/CommentMedia.ets#L92) | — | — | [83](../entry/src/main/ets/social/CommentMedia.ets#L83)、[105](../entry/src/main/ets/social/CommentMedia.ets#L105) | — |
| social/Discussion.ets | [61](../entry/src/main/ets/social/Discussion.ets#L61)、[85](../entry/src/main/ets/social/Discussion.ets#L85) | [58](../entry/src/main/ets/social/Discussion.ets#L58) | — | [37](../entry/src/main/ets/social/Discussion.ets#L37)、[47](../entry/src/main/ets/social/Discussion.ets#L47)、[52](../entry/src/main/ets/social/Discussion.ets#L52)、[101](../entry/src/main/ets/social/Discussion.ets#L101)、[104](../entry/src/main/ets/social/Discussion.ets#L104)、[118](../entry/src/main/ets/social/Discussion.ets#L118)、[120](../entry/src/main/ets/social/Discussion.ets#L120)、[129](../entry/src/main/ets/social/Discussion.ets#L129) | — |
| ui/Appearance.ets | — | — | — | [55](../entry/src/main/ets/ui/Appearance.ets#L55)、[74](../entry/src/main/ets/ui/Appearance.ets#L74) | — |
| 调用点 | 39 | 4 | 26 | 69 | 7 |

## 附录 B · 系统图标索引

共 38 种图标、79 处引用，包含状态分支、装饰和导航。

| 图标 | 引用数 | 位置 |
|---|---|---|
| `arrow_clockwise` | 6 | [AccountPage.ets:35](../entry/src/main/ets/account/AccountPage.ets#L35)、[Index.ets:501](../entry/src/main/ets/pages/Index.ets#L501)、[Index.ets:674](../entry/src/main/ets/pages/Index.ets#L674)、[Index.ets:710](../entry/src/main/ets/pages/Index.ets#L710)、[SearchPanel.ets:53](../entry/src/main/ets/search/SearchPanel.ets#L53)、[Discussion.ets:85](../entry/src/main/ets/social/Discussion.ets#L85) |
| `arrow_counterclockwise` | 1 | [Index.ets:691](../entry/src/main/ets/pages/Index.ets#L691) |
| `arrow_down_right_and_arrow_up_left` | 1 | [WatchPage.ets:377](../entry/src/main/ets/player/WatchPage.ets#L377) |
| `arrow_up` | 1 | [Index.ets:506](../entry/src/main/ets/pages/Index.ets#L506) |
| `arrow_up_left_and_arrow_down_right` | 1 | [WatchPage.ets:377](../entry/src/main/ets/player/WatchPage.ets#L377) |
| `at` | 1 | [MessagePage.ets:11](../entry/src/main/ets/messages/MessagePage.ets#L11) |
| `bell` | 1 | [MessagePage.ets:12](../entry/src/main/ets/messages/MessagePage.ets#L12) |
| `checkmark` | 6 | [PersonalPage.ets:231](../entry/src/main/ets/personal/PersonalPage.ets#L231)、[WatchPage.ets:500](../entry/src/main/ets/player/WatchPage.ets#L500)、[WatchPage.ets:546](../entry/src/main/ets/player/WatchPage.ets#L546)、[SearchPanel.ets:29](../entry/src/main/ets/search/SearchPanel.ets#L29)、[ActionSheet.ets:91](../entry/src/main/ets/social/ActionSheet.ets#L91)、[Appearance.ets:71](../entry/src/main/ets/ui/Appearance.ets#L71) |
| `chevron_down` | 2 | [Index.ets:433](../entry/src/main/ets/pages/Index.ets#L433)、[SettingsPage.ets:156](../entry/src/main/ets/personal/SettingsPage.ets#L156) |
| `chevron_left` | 1 | [WatchPage.ets:474](../entry/src/main/ets/player/WatchPage.ets#L474) |
| `chevron_right` | 5 | [MessagePage.ets:59](../entry/src/main/ets/messages/MessagePage.ets#L59)、[Index.ets:324](../entry/src/main/ets/pages/Index.ets#L324)、[PersonalPage.ets:380](../entry/src/main/ets/personal/PersonalPage.ets#L380)、[SettingsPage.ets:166](../entry/src/main/ets/personal/SettingsPage.ets#L166)、[SearchPanel.ets:71](../entry/src/main/ets/search/SearchPanel.ets#L71) |
| `clock` | 1 | [WatchPage.ets:546](../entry/src/main/ets/player/WatchPage.ets#L546) |
| `coins` | 1 | [WatchPage.ets:717](../entry/src/main/ets/player/WatchPage.ets#L717) |
| `envelope` | 1 | [MessagePage.ets:12](../entry/src/main/ets/messages/MessagePage.ets#L12) |
| `face_smiling` | 1 | [CommentMedia.ets:90](../entry/src/main/ets/social/CommentMedia.ets#L90) |
| `face_smiling_fill` | 1 | [CommentMedia.ets:90](../entry/src/main/ets/social/CommentMedia.ets#L90) |
| `gearshape` | 2 | [Index.ets:700](../entry/src/main/ets/pages/Index.ets#L700)、[WatchPage.ets:478](../entry/src/main/ets/player/WatchPage.ets#L478) |
| `hand_thumbsup` | 2 | [WatchPage.ets:714](../entry/src/main/ets/player/WatchPage.ets#L714)、[Discussion.ets:59](../entry/src/main/ets/social/Discussion.ets#L59) |
| `hand_thumbsup_fill` | 2 | [WatchPage.ets:714](../entry/src/main/ets/player/WatchPage.ets#L714)、[Discussion.ets:59](../entry/src/main/ets/social/Discussion.ets#L59) |
| `heart` | 1 | [MessagePage.ets:11](../entry/src/main/ets/messages/MessagePage.ets#L11) |
| `house` | 1 | [Index.ets:621](../entry/src/main/ets/pages/Index.ets#L621) |
| `link` | 2 | [Index.ets:324](../entry/src/main/ets/pages/Index.ets#L324)、[WatchPage.ets:551](../entry/src/main/ets/player/WatchPage.ets#L551) |
| `magnifyingglass` | 2 | [Index.ets:660](../entry/src/main/ets/pages/Index.ets#L660)、[Index.ets:689](../entry/src/main/ets/pages/Index.ets#L689) |
| `message` | 3 | [MessagePage.ets:11](../entry/src/main/ets/messages/MessagePage.ets#L11)、[Index.ets:630](../entry/src/main/ets/pages/Index.ets#L630)、[Discussion.ets:61](../entry/src/main/ets/social/Discussion.ets#L61) |
| `more` | 2 | [AccountPage.ets:81](../entry/src/main/ets/account/AccountPage.ets#L81)、[PersonalPage.ets:413](../entry/src/main/ets/personal/PersonalPage.ets#L413) |
| `paperplane_fill` | 3 | [MessagePage.ets:152](../entry/src/main/ets/messages/MessagePage.ets#L152)、[DanmakuSheet.ets:110](../entry/src/main/ets/player/DanmakuSheet.ets#L110)、[ActionSheet.ets:41](../entry/src/main/ets/social/ActionSheet.ets#L41) |
| `pause_fill` | 1 | [WatchPage.ets:363](../entry/src/main/ets/player/WatchPage.ets#L363) |
| `pencil_line` | 2 | [PersonalPage.ets:393](../entry/src/main/ets/personal/PersonalPage.ets#L393)、[SearchPanel.ets:29](../entry/src/main/ets/search/SearchPanel.ets#L29) |
| `person` | 3 | [Index.ets:635](../entry/src/main/ets/pages/Index.ets#L635)、[Index.ets:656](../entry/src/main/ets/pages/Index.ets#L656)、[Index.ets:706](../entry/src/main/ets/pages/Index.ets#L706) |
| `picture` | 1 | [CommentMedia.ets:92](../entry/src/main/ets/social/CommentMedia.ets#L92) |
| `play_fill` | 5 | [Index.ets:389](../entry/src/main/ets/pages/Index.ets#L389)、[Index.ets:623](../entry/src/main/ets/pages/Index.ets#L623)、[WatchPage.ets:363](../entry/src/main/ets/player/WatchPage.ets#L363)、[WatchPage.ets:463](../entry/src/main/ets/player/WatchPage.ets#L463)、[SeriesPage.ets:270](../entry/src/main/ets/series/SeriesPage.ets#L270) |
| `plus` | 3 | [PersonalPage.ets:319](../entry/src/main/ets/personal/PersonalPage.ets#L319)、[PersonalPage.ets:321](../entry/src/main/ets/personal/PersonalPage.ets#L321)、[DanmakuSheet.ets:70](../entry/src/main/ets/player/DanmakuSheet.ets#L70) |
| `share` | 1 | [WatchPage.ets:550](../entry/src/main/ets/player/WatchPage.ets#L550) |
| `slider_horizontal_2` | 2 | [WatchPage.ets:391](../entry/src/main/ets/player/WatchPage.ets#L391)、[SearchPanel.ets:108](../entry/src/main/ets/search/SearchPanel.ets#L108) |
| `star` | 1 | [WatchPage.ets:720](../entry/src/main/ets/player/WatchPage.ets#L720) |
| `star_fill` | 1 | [WatchPage.ets:720](../entry/src/main/ets/player/WatchPage.ets#L720) |
| `trash` | 4 | [AccountPage.ets:85](../entry/src/main/ets/account/AccountPage.ets#L85)、[PersonalPage.ets:417](../entry/src/main/ets/personal/PersonalPage.ets#L417)、[CaptionSheet.ets:183](../entry/src/main/ets/player/CaptionSheet.ets#L183)、[SearchPanel.ets:26](../entry/src/main/ets/search/SearchPanel.ets#L26) |
| `xmark` | 4 | [DanmakuSheet.ets:77](../entry/src/main/ets/player/DanmakuSheet.ets#L77)、[SearchPanel.ets:37](../entry/src/main/ets/search/SearchPanel.ets#L37)、[ActionSheet.ets:25](../entry/src/main/ets/social/ActionSheet.ets#L25)、[CommentMedia.ets:81](../entry/src/main/ets/social/CommentMedia.ets#L81) |
