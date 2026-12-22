import { startup } from '../player/Startup';
import { tileCount } from '../ui/Responsive';
import { RestoreFrame, ListPositions } from '../ui/ListPositions';
import { huiExtent, huiMediaColumns, huiReportScroll, huiIsUserScroll } from 'harmony_ui';
import { KeyboardAvoidMode, LengthMetrics } from '@kit.ArkUI';
import { SafeArea, emptyEdges } from '../ui/SafeArea';
import { HdsNavigation, HdsNavDestination as NavDestination, HdsNavigationTitleMode, HdsNavDestinationTitleMode, HdsNavigationTitleBarOptions, HdsTabs, HdsTabsController, HdsAnimationMode } from '@kit.UIDesignKit';
import { HuiFloatingTabs, HuiScrollNavigation as ScrollNavigation, huiHiddenBars as hiddenBars } from 'harmony_ui';
import { navigationConfig, titleOptions, TITLE_HEIGHT } from '../ui/NavigationStyle';
import { VideoTile } from '../ui/VideoTile';
import { NavigationPage, VideoTarget } from '../ui/NavigationPage';
import { SmsLogin } from '../account/SmsLogin';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiMenuOptions, HuiMenu, HuiSheet, HuiSheetHeader, HuiEdges, huiClearance, HuiButton, HuiTheme, HuiSearch,
  HuiMaterialCapability, HuiMaterial, HuiSurface, HuiChoiceChip, HuiEmptyState } from 'harmony_ui';
import { IconAction, RetryAction, appearance } from '../ui/Appearance';
import { Toast } from 'toast_kit';
import { Updates } from '../series/Updates';
import { choiceMenu } from '../ui/Menu';
import { CATEGORIES, ORDERS, isFollowList } from '../series/Series';
import { PlayerLoading } from '../player/PlayerLoading';
import { SeriesPage } from '../series/SeriesPage';
import { common } from '@kit.AbilityKit';
import { Discovery } from '../search/Discovery';
import { Hit } from '../search/Lookup';
import { Query } from '../search/Query';
import { SearchFilters, SearchPanel } from '../search/SearchPanel';
import { Inbox } from '../messages/Inbox';
import { Message } from '../messages/Service';
import { InboxActions, MessagePage } from '../messages/MessagePage';
import { DynamicPage } from '../dynamic/DynamicPage';
import { Timeline } from '../dynamic/Timeline';
import { Post } from '../dynamic/Activity';
import { SettingsPage } from '../personal/SettingsPage';
import { LibraryHeader } from '../personal/LibraryHeader';
import { compactLibrary } from '../personal/LibraryControls';
import { PersonalPage } from '../personal/PersonalPage';
import { Recent } from '../personal/Recent';
import { EntryItem } from '../personal/Library';
import { AccountPage } from '../account/AccountPage';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { CHANNELS, Channel, Feed, Load } from '../data/Feed';
import { FeedTab, count, RANK_RESTRICTED, VideoInfo } from '../data/Bili';
import { WatchPage } from '../player/WatchPage';

const MIN_TAB_HEIGHT: number = 48;
const TAB_ICON: number = 22;
const TAB_GAP: number = 2;
const TAB_PADDING: number = 4;

interface CatalogOptions { model: Feed; controller: Scroller; home: boolean }
interface HomePosition {
  width: number;
  index: number;
  top: number;
  version: number;
  target: number;
  pendingWidth?: number;
  appliedWidth?: number;
}
interface CategoryOptions { label: string; selected: boolean; dropdown: boolean; weight: number; pick: () => void }
interface FeedOptions { model: Feed }


@Entry
@Component
struct Index {
  @Provide ui: HuiTheme = appearance(false, 'adaptive');
  @Provide blue: boolean = false;
  @State accounts: Accounts = new Accounts();
  private paths: NavPathStack = new NavPathStack();
  private controller: HdsTabsController = new HdsTabsController();
  private motion: ScrollNavigation = new ScrollNavigation();
  private keyboardOwner: number = -1;
  private previousKeyboardMode: KeyboardAvoidMode = KeyboardAvoidMode.OFFSET;
  private safeArea: SafeArea = new SafeArea();
  @State extended: boolean = false;
  @State edges: HuiEdges = emptyEdges();
  @State tabHeight: number = MIN_TAB_HEIGHT;
  @State tab: number = 0;
  @Provide autoTop: boolean = true;
  @Provide autoBottom: boolean = true;
  @State hiddenDestination: number = -1;
  private suggestions: Scroller = new Scroller();
  @State topHidden: boolean = false;
  @State bottomHidden: boolean = false;
  @State seriesKind: number = 0;
  @State seriesOrder: number = 0;
  @State seriesOrderVisible: boolean = false;
  private seriesTabs: Scroller = new Scroller();
  private seriesRoot: NavigationPage = new NavigationPage('番剧');
  private dynamicRoot: NavigationPage = new NavigationPage('关注动态');
  private personalRoot: NavigationPage = new NavigationPage('我的');
  @State timelineFeed: Timeline = new Timeline('');
  @State updates: Updates = new Updates();
  @State revision: number = 0;
  private searchPositions: ListPositions = new ListPositions();
  private searches: Map<number, Feed> = new Map<number, Feed>();
  @State results: Feed = new Feed();
  private searchScroll: Scroller = new Scroller();
  private recent: Recent = new Recent();
  @State initialized: boolean = false;
  @State feed: Feed = new Feed();
  @State discovery: Discovery = new Discovery();
  @State draft: string = '';
  @State channelColumns: number = 4;
  @State searchColumns: number = 2;
  @State columns: number = 2;
  @State channelsVisible: boolean = false;
  @State atEnd: boolean = false;
  private tabs: string[] = ['推荐', '热门', '排行榜', '频道'];

  private restoring: boolean = false;
  private authTimer: number = -1;
  private restoreTimer: number = -1;
  @State playerId: number = -1;
  @State fullscreen: boolean = false;
  @State panel: string = '';
  @State active: boolean = true;
  @State pendingPlayerId: number = -1;
  private scroller: Scroller = new Scroller();
  private manualHome: boolean = false;
  private manualSearch: boolean = false;
  private homeWidth: number = 0;
  private homeFirst: number = 0;
  private homePosition?: HomePosition;
  private rootVisible: boolean = true;
  private playerSourceTop: number = 0;

  // The bars overlay the scroll views. Hiding them must not resize cached tabs.
  private titleInset(): number {
    // A transient zero inset during fullscreen rotation shifts cached List/Grid offsets.
    return huiClearance(TITLE_HEIGHT, this.playerId >= 0 ? this.playerSourceTop : this.edges.top);
  }

  private rootGridInset(): number {
    return this.titleInset() + huiExtent(this.getUIContext(), $r('app.float.hui_space_dense'));
  }

  private tabClearance(): number {
    return huiClearance(this.tabHeight, this.edges.bottom);
  }

  private pageClearance(): number {
    return huiClearance(huiExtent(this.getUIContext(), $r('app.float.hui_space_l')), this.edges.bottom);
  }

  private chrome(hidden: boolean): void {
    if (!hidden) { this.motion.reset(); }
    const bars = hiddenBars(hidden, this.autoTop, this.autoBottom);
    this.topHidden = bars.topHidden;
    if (this.bottomHidden === bars.bottomHidden) { return; }
    this.bottomHidden = bars.bottomHidden;
    if (bars.bottomHidden) { this.controller.applyHideAnimation(HdsAnimationMode.SCROLL_ANIMATION); }
    else { this.controller.applyShowAnimation(HdsAnimationMode.SCROLL_ANIMATION); }
  }

  private scroll(tab: number, delta: number, offset: number): void {
    if (this.tab !== tab || this.paths.size() || (tab === 0 && (this.restoring || this.channelsVisible || this.feed.refreshing))) { return; }
    const before = this.motion.hidden;
    const hidden = this.motion.move(delta, offset);
    if (before !== hidden) { this.chrome(hidden); }
  }

  private destinationScroll(page: NavigationPage, delta: number, offset: number): void {
    if (!this.paths.size() || this.currentPage()?.id !== page.id) { return; }
    const hidden = page.motion.move(delta, offset);
    const id = hidden && this.autoTop ? page.id : -1;
    if (this.hiddenDestination !== id) { this.hiddenDestination = id; }
  }

  private route(): string { return this.paths.getAllPathName().pop() ?? ''; }

  private push(name: string, param: NavigationPage): void {
    this.getUIContext().getFocusController().clearFocus();
    this.chrome(false);
    this.paths.pushPath({ name: name, param: param });
  }

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext();
    if (context) {
      this.safeArea.attach(this.getUIContext(), (edges: HuiEdges, extended: boolean) => {
        this.extended = extended;
        this.edges = edges;
      });
      this.recent.init(context);
      this.feed.rankStore = this.recent;
      this.blue = this.recent.blueTheme();
      this.autoTop = this.recent.autoHide(true);
      this.autoBottom = this.recent.autoHide(false);
    }
    HuiMaterialCapability.refreshMaterialState();
    this.ui = appearance(this.blue, this.recent.materialLevel(), this.recent.materialEnabled());
    this.accounts.removed = (uid: string) => this.recent.clear(uid);
    this.accounts.changed = () => {
      startup.bind(this.recent, this.accounts.current);
      this.updates.bind(this.accounts.current, this.recent);
      this.discovery.bind(this.recent, this.accounts.current);
      if (this.route() === 'sms') { this.paths.pop(false); }
      this.timelineFeed = new Timeline(this.accounts.current);
      // Keep the active account picker mounted, discard destinations owned by the old identity.
      if (this.route() === 'accounts') {
        const stale: number[] = [];
        for (let i = 0; i < this.paths.size() - 1; i++) { stale.push(i); }
        if (stale.length) { this.paths.removeByIndexes(stale); }
      } else if (this.paths.size()) { this.paths.clear(false); }
      this.clearResults();
      this.draft = '';
      this.leavePlayer();
      this.feed.clearAccount();
      this.initialized = true;
      this.switchTo(FeedTab.Recommend, 0);
    };
    this.authTimer = setInterval(() => { if (this.active) { this.accounts.resume(); } }, 60000);
    this.accounts.restore();
  }
  aboutToDisappear(): void {
    startup.dispose();
    this.clearResults();
    this.restoreKeyboardMode(this.keyboardOwner);
    this.safeArea.detach();
    clearInterval(this.authTimer);
    this.discovery.close();
    this.accounts.cancel();
    clearTimeout(this.restoreTimer);
  }
  onPageShow(): void {
    startup.foreground(true);
    this.safeArea.refresh();
    HuiMaterialCapability.refreshMaterialState();
    const next = appearance(this.blue, this.ui.materialLevel ?? 'adaptive', this.ui.materialEnabled);
    if (this.ui.immersive !== next.immersive || this.ui.light !== next.light || this.ui.point !== next.point) {
      this.ui = next;
    }
    this.active = true;
    this.updates.check();
    if (this.initialized) { this.accounts.resume(); }
  }
  onPageHide(): void {
    startup.foreground(false);
    this.active = false;
    if (this.accounts.scanning && !this.accounts.busy) { this.accounts.cancel(); }
  }
  private leavePlayer(): void {
    this.panel = '';
    this.fullscreen = false;
    this.pendingPlayerId = -1;
    this.playerId = -1;
  }

  private openLogin(): void {
    this.accounts.expired = false;
    this.leavePlayer();
    if (this.route() !== 'accounts') { this.push('accounts', new NavigationPage('账号管理')); }
  }

  private closeAccounts(): void {
    if (this.accounts.busy) { return; }
    if (this.accounts.scanning || this.accounts.sms) { this.accounts.cancel(); }
    else { this.popPage(); }
  }
  private avatar(): string {
    return this.accounts.profiles.find((p: Identity) => p.uid === this.accounts.current)?.avatar ?? '';
  }
  private timeline(uid: string = '', name: string = '', item?: Post): void {
    this.leavePlayer();
    const last = this.route() === 'wall' ? this.currentPage().timeline : undefined;
    if (last && ((uid && last.uid === uid) || (item && last.current?.id === item.id))) { return; }
    const page = new NavigationPage(item ? '动态详情' : 'UP 主主页');
    page.timeline = new Timeline(this.accounts.current, uid, name, item);
    this.push('wall', page);
  }

  private currentPage(): NavigationPage {
    return this.paths.getParamByIndex(this.paths.size() - 1) as NavigationPage;
  }

  private popPage(): void {
    this.paths.pop();
    const player = this.route() === 'player' ? this.currentPage() : undefined;
    this.playerId = player?.id ?? -1;
    this.pendingPlayerId = player?.target && !player.video ? player.id : -1;
  }

  private backFromCaptions(): boolean {
    if (this.panel !== '字幕与画面') { return false; }
    this.panel = '播放设置';
    return true;
  }

  onBackPress(): boolean {
    const name = this.route();
    if (name === 'accounts') { this.closeAccounts(); return true; }
    if (this.panel) {
      if (name === 'player' && (this.currentPage().blocksDismiss?.() || this.backFromCaptions())) { return true; }
      this.panel = '';
      return true;
    }
    if (this.fullscreen) {
      if (name === 'player' && this.currentPage().unlockPlayer?.()) { return true; }
      this.fullscreen = false;
      return true;
    }
    if (name === 'sms') {
      if (this.accounts.busy) { return true; }
      this.accounts.cancel();
    }
    if (name === 'inbox' && this.currentPage().inbox?.sending) { return true; }
    if (name === 'search' && this.discovery.visible) {
      this.getUIContext().getFocusController().clearFocus();
      this.discovery.close();
      this.draft = this.results.query;
      if (this.results.query) { return true; }
    }
    if (name === 'search') {
      this.clearResults();
      this.draft = '';
    }
    if (name) { this.popPage(); return true; }
    if (this.tab === 0 && this.channelsVisible) { this.channelsVisible = false; return true; }
    if (this.topHidden || this.bottomHidden) { this.chrome(false); return true; }
    if (this.tab !== 0) { this.selectTab(0); return true; }
    return false;
  }

  private switchTo(section: FeedTab, channel: number = this.feed.channel): void {
    this.chrome(false);
    this.channelsVisible = false;
    this.atEnd = false;
    this.restoring = true;
    const offset = this.feed.select(section, channel, '', this.scroller.currentOffset()?.yOffset ?? 0);
    clearTimeout(this.restoreTimer);
    this.restoreTimer = setTimeout(() => {
      this.scroller.scrollTo({ xOffset: 0, yOffset: offset, animation: false });
      this.restoring = false;
    }, 32);
  }

  private clearResults(submitting: boolean = false): void {
    this.searchPositions.cancel();
    this.searches.forEach((feed: Feed) => feed.clearAccount());
    this.searches.clear();
    // LazyForEach stays mounted across consecutive video searches. Keep its data source.
    if (!submitting || this.results.filters.kind !== 0) { this.results = new Feed(); }
  }

  private search(value: string, filters?: Query): void {
    const keyword = value.trim();
    if (!keyword) { this.discovery.input(''); return; }
    this.getUIContext().getFocusController().clearFocus();
    if (this.discovery.visible) { this.discovery.remember(keyword); }
    this.discovery.close();
    this.draft = keyword;
    const query = filters ?? new Query();
    if (!filters || keyword !== this.results.query) {
      this.clearResults(true);
    } else if (query.kind !== this.results.filters.kind) {
      this.searchPositions.save(this.searchScroll, this.results.pagination);
      const cached = this.searches.get(query.kind);
      if (cached) {
        this.results = cached;
        this.searchPositions.restore(this.getUIContext(), this.searchScroll, cached.pagination, this.titleInset());
        return;
      }
      this.results = new Feed();
    }
    this.searchPositions.reset(this.results.pagination);
    this.searches.set(query.kind, this.results);
    this.results.select(FeedTab.Search, 0, keyword, 0, query);
    this.searchScroll.scrollEdge(Edge.Top);
  }

  private openSeries(id: number): void {
    const page = new NavigationPage('剧集详情');
    page.season = id;
    this.push('season', page);
  }

  private async openHit(hit: Hit): Promise<void> {
    if (hit.season) { this.openSeries(Number(hit.id)); return; }
    if (!hit.link) { this.timeline(hit.id, hit.title); return; }
    await this.openWeb(hit.link);
  }

  private async openWeb(link: string): Promise<void> {
    try {
      const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await host.openLink(link);
    } catch (_) {
      Toast.showIn(this.getUIContext(), '未找到可打开该页面的应用');
    }
  }

  @Builder
  hitCard(hit: Hit) {
    Row({ space: $r('app.float.hui_space_m') }) {
      Image(hit.image).width(hit.link || hit.season ? 104 : 68).height($r('app.float.hui_size_68')).borderRadius(hit.link || hit.season ? 9 : 34)
        .objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle'))
      Column({ space: $r('app.float.hui_space_s') }) {
        Text(hit.title).fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(hit.subtitle).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph(hit.link ? $r('sys.symbol.link') : $r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_16')).fontColor([this.ui.accent])
    }.width('100%').padding({ top: $r('app.float.hui_space_xs'), bottom: $r('app.float.hui_space_xs') }).onClick(() => this.openHit(hit))
  }

  private refresh(): void {
    this.atEnd = false;
    this.scroller.scrollEdge(Edge.Top);
    this.feed.load(Load.Refresh);
  }

  private next(model: Feed): void {
    const home = model === this.feed;
    if (!home && (model !== this.results || this.searchPositions.restoring)) { return; }
    if (home ? this.tab !== 0 || this.paths.size() > 0 : this.discovery.visible || this.route() !== 'search') { return; }
    const columns = model.filters.kind ? 1 : (home ? this.columns : this.searchColumns);
    const header = !home || (model.section === FeedTab.Ranking || model.section === FeedTab.Channel || model.fallback);
    if (!this.restoring && this.playerId < 0 && !model.error && model.size && model.more && !model.busy &&
      model.pagination.take(model.size + (header ? 1 : 0), columns * 2 - 1)) {
      model.load(Load.More);
    }
  }

  private homeItem(index: number): RectResult | undefined {
    // The Grid may detach during a navigation transition.
    try {
      return this.scroller.getItemRect(index);
    } catch (_) {
      return undefined;
    }
  }

  private play(target: VideoTarget, info?: VideoInfo, fromId: number = -1, sourceIndex: number = -1): void {
    // Only the current source can push a player, including nested recommendations.
    if (this.playerId !== fromId) { return; }
    if (fromId === -1) { this.playerSourceTop = this.edges.top; }
    if (this.tab === 0 && !this.paths.size()) {
      const item = this.homeItem(this.homeFirst);
      this.homePosition = item && item.height > 0 ? { width: this.homeWidth, index: this.homeFirst,
        top: item.y, version: this.feed.source.version,
        target: sourceIndex < 0 ? this.homeFirst : sourceIndex +
          (this.feed.section === FeedTab.Ranking || this.feed.section === FeedTab.Channel || this.feed.fallback ? 1 : 0) } : undefined;
    }
    const page = new NavigationPage();
    page.clicked = Date.now();
    startup.open(target, info);
    page.video = info;
    page.target = target;
    page.ms = Math.max(0, target.progress ?? 0) * 1000;
    page.cid = target.cid ?? 0;
    this.pendingPlayerId = info ? -1 : page.id;
    this.playerId = page.id;
    this.push('player', page);
  }

  private videoReady(page: NavigationPage, video: VideoInfo): void {
    if (this.playerId !== page.id || this.pendingPlayerId !== page.id) { return; }
    console.info('Lili detailMs=' + (Date.now() - page.clicked));
    page.video = video;
    this.pendingPlayerId = -1;
  }

  private restoreHomePosition(): void {
    const saved = this.homePosition;
    if (!saved || !this.rootVisible || this.paths.size()) { return; }
    if (this.tab !== 0 || saved.version !== this.feed.source.version) {
      this.homePosition = undefined;
      return;
    }
    // The navigation bar can reappear before the window has rotated back.
    if (this.homeWidth !== saved.width) {
      // Preserve the original pixel anchor if rotation returns to its starting width.
      const width = this.homeWidth;
      if (width <= 0 || saved.appliedWidth === width || saved.pendingWidth === width) { return; }
      saved.pendingWidth = width;
      this.getUIContext().postFrameCallback(new RestoreFrame(() => {
        if (this.homePosition !== saved || saved.pendingWidth !== width) { return; }
        saved.pendingWidth = undefined;
        if (this.homeWidth !== width || this.paths.size() ||
          !this.rootVisible || this.tab !== 0 || saved.version !== this.feed.source.version) { return; }
        this.scroller.scrollToIndex(saved.target, false, ScrollAlign.START);
        saved.appliedWidth = width;
      }));
      return;
    }
    const item = this.homeItem(saved.index);
    if (!item) { return; }
    this.homePosition = undefined;
    if (!item.height || Math.abs(item.y - saved.top) > 0.5) {
      this.scroller.scrollToIndex(saved.index, false, ScrollAlign.START,
        { extraOffset: LengthMetrics.vp(this.rootGridInset() - saved.top) });
    }
  }

  @Builder
  card(v: VideoInfo, index: number, ranking: boolean, recommend: boolean) {
    Column({ space: $r('app.float.hui_space_s') }) {
      VideoTile({ cover: v.pic + '@640w_360h_1c.webp', title: v.title, duration: v.duration,
        rank: ranking ? index + 1 : 0, highlight: this.ui.fill })
      Row({ space: $r('app.float.hui_space_xs') }) {
        Text(v.author).fontSize($r('app.float.hui_font_size_metadata')).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.play_fill')).fontSize($r('app.float.hui_icon_10')).fontColor([$r('app.color.secondary')])
        Text(count(v.views)).fontSize($r('app.float.hui_font_size_metadata')).fontColor($r('app.color.secondary'))
      }.width('100%')
    }.alignItems(HorizontalAlign.Start)
      .onVisibleAreaChange([0.65], (show: boolean) => startup.show(v.bvid, show, 0, 0, recommend))
      .onClick(() => this.play({ bvid: v.bvid, title: v.title, pic: v.pic }, undefined, -1, index))
  }

  private chooseChannel(index: number): void {
    this.channelsVisible = false;
    if (this.feed.section === FeedTab.Channel && this.feed.channel === index) {
      this.refresh();
    } else {
      this.switchTo(FeedTab.Channel, index);
    }
  }

  @Builder
  channelPicker() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: '全部频道', close: () => { this.channelsVisible = false; } })
      Scroll() {
        GridRow({ columns: this.channelColumns, gutter: 8 }) {
          ForEach(CHANNELS, (item: Channel, index: number) => {
            GridCol() {
              HuiChoiceChip({ theme: this.ui, label: item.name, block: true,
                selected: this.feed.section === FeedTab.Channel && this.feed.channel === index,
                onPick: () => this.chooseChannel(index) })
            }
          }, (item: Channel) => String(item.id))
        }.padding({ top: $r('app.float.hui_space_compact'), bottom: $r('app.float.hui_space_l') })
          .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
            const ui = this.getUIContext();
            this.channelColumns = Math.min(4, tileCount(Number(size.width), ui.px2vp(ui.fp2px(48)) + 16, 8));
          })
      }.scrollBar(BarState.Off).layoutWeight(1).align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }

  @Builder
  categoryItem($$: CategoryOptions) {
    Column({ space: $r('app.float.hui_space_xs') }) {
      Row() {
        Text($$.label)
          .maxLines(1).maxFontSize($$.selected ? $r('app.float.hui_font_size_title') : $r('app.float.hui_font_size_body')).minFontSize($r('app.float.category_min_font'))
          .flexShrink(1)
          .fontWeight($$.selected ? FontWeight.Bold : FontWeight.Medium)
          .fontColor($$.selected ? $r('app.color.ink') : $r('app.color.secondary'))
        if ($$.dropdown) {
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize($r('app.float.hui_icon_12')).fontColor([$r('app.color.secondary')])
        }
      }.height($r('app.float.hui_size_26')).padding({ left: 2, right: 2 })
      Row().width($r('app.float.hui_size_20')).height($r('app.float.hui_indicator_height')).borderRadius($r('app.float.hui_radius_indicator')).backgroundColor($$.selected ? this.ui.accent : Color.Transparent)
    }.height($r('app.float.hui_tap_target_size')).justifyContent(FlexAlign.Center).layoutWeight($$.weight)
      .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON).accessibilitySelected($$.selected)
      .onClick(() => $$.pick())
  }

  @Builder
  categories() {
    Row() {
      ForEach(this.tabs, (name: string, index: number) => {
        this.categoryItem({
          label: index === FeedTab.Channel && this.feed.section === index ? CHANNELS[this.feed.channel].name : name,
          selected: this.feed.section === index, dropdown: index === FeedTab.Channel,
          weight: index < FeedTab.Ranking ? 1 : 1.35,
          pick: () => {
            if (index === FeedTab.Channel) { this.channelsVisible = true; }
            else if (this.feed.section === index) { this.refresh(); }
            else { this.switchTo(index); }
          }
        })
      })
    }.layoutWeight(1)
  }

  @Builder
  seriesOrderMenu() {
    HuiMenu(choiceMenu(ORDERS, this.seriesOrder, (index: number) => {
      this.seriesOrder = index;
    }, $r('sys.symbol.checkmark')).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  seriesCategories() {
    List({ scroller: this.seriesTabs, initialIndex: this.seriesKind, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_l')) }) {
      ForEach(CATEGORIES, (name: string, index: number) => {
        ListItem() {
          this.categoryItem({
            label: name, selected: this.seriesKind === index, dropdown: false, weight: 0,
            pick: () => {
              if (this.seriesKind === index) { this.seriesRoot.refresh(); }
              else { this.seriesKind = index; }
              this.seriesTabs.scrollToIndex(index, true, ScrollAlign.CENTER);
            }
          })
        }
      })
    }.listDirection(Axis.Horizontal).scrollBar(BarState.Off).fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(16) })
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .height($r('app.float.hui_tap_target_size')).layoutWeight(1)
  }

  @Builder
  feedNotice() {
    Row() {
      Text((this.feed.cachedRank ? '缓存 · ' : '') + (this.feed.fallback ? '推荐暂不可用，正在展示热门视频' :
        (this.feed.section === FeedTab.Ranking ? '全站榜' : CHANNELS[this.feed.channel].name + '分区榜')))
        .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
      Blank()
      if (this.feed.size > 0) {
        Text('共 ' + this.feed.size + ' 条').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_label'))
      }
    }.width('100%').height($r('app.float.hui_size_22'))
  }

  private catalogScroll(home: boolean, delta: number): void {
    if (home) {
      huiReportScroll(this.scroller, delta, (dy: number, offset: number) => this.scroll(0, dy, offset));
    } else if (!this.searchPositions.restoring && !this.discovery.visible && this.route() === 'search') {
      huiReportScroll(this.searchScroll, delta, (dy: number, offset: number) => {
        this.destinationScroll(this.currentPage(), dy, offset);
      });
    }
  }

  @Builder
  catalog($$: CatalogOptions) {
    Refresh({ refreshing: $$.model.refreshing }) {
      Grid($$.controller) {
        if (!$$.home) {
          GridItem() {
            SearchFilters({ feed: this.results, apply: (q: Query) => this.search(this.results.query, q) })
          }.columnStart(0).columnEnd($$.model.filters.kind ? 0 : this.searchColumns - 1)
        }
        if ($$.home && (this.feed.section === FeedTab.Ranking || this.feed.section === FeedTab.Channel || this.feed.fallback)) {
          GridItem() { this.feedNotice() }.columnStart(0).columnEnd(this.columns - 1)
        }
        if ($$.model.filters.kind) {
          ForEach($$.model.hits, (hit: Hit) => {
            GridItem() { this.hitCard(hit) }
          }, (hit: Hit) => JSON.stringify(hit))
        } else {
          LazyForEach($$.model.source, (v: VideoInfo, index: number) => {
            GridItem() { this.card(v, index, $$.model.section === FeedTab.Ranking,
              $$.home && $$.model.section === FeedTab.Recommend) }
          }, (v: VideoInfo) => $$.model.source.key(v))
        }
      }.columnsTemplate($$.model.filters.kind ? '1fr' : '1fr '.repeat($$.home ? this.columns : this.searchColumns).trim()).rowsGap($r('app.float.hui_space_xl')).columnsGap($r('app.float.hui_space_m'))
        .width('100%').height('100%').cachedCount(2).scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        .contentStartOffset($$.home ? this.rootGridInset() : this.titleInset())
        .onTouch((event: TouchEvent) => {
          if ($$.home && event.type === TouchType.Down) { this.homePosition = undefined; }
        })
        .contentEndOffset($$.home ? this.tabClearance() : this.pageClearance())
        .onWillScroll((_delta: number, _state: ScrollState, source: ScrollSource) => {
          if ($$.home) {
            this.manualHome = huiIsUserScroll(source);
            if (this.manualHome) { this.homePosition = undefined; }
          } else { this.manualSearch = huiIsUserScroll(source); }
        })
        .onDidScroll((delta: number, state: ScrollState) => {
          if (!($$.home ? this.manualHome : this.manualSearch)) { return; }
          if (Math.abs(delta) > 10) { startup.scroll(); }
          if (state === ScrollState.Scroll) { $$.model.pagination.drag(delta); this.next($$.model); }
          if (state !== ScrollState.Idle) { this.catalogScroll($$.home, delta); }
        })
        .onReachStart(() => { if ($$.home && this.tab === 0) { this.chrome(false); } })
        .onScrollIndex((first: number, last: number) => {
          if ($$.home) { this.homeFirst = first; this.restoreHomePosition(); }
          if ($$.home && last < $$.model.size - 1) { this.atEnd = false; }
          $$.model.pagination.range(first, last);
          this.next($$.model);
        })
        .onScrollStop(() => {
          $$.model.pagination.stop();
          this.catalogScroll($$.home, 0);
        })
        .onReachEnd(() => {
          if ($$.home) { this.atEnd = $$.model.size > 0; }
          this.next($$.model);
        })
        .onAreaChange((_old: Area, area: Area) => {
          const columns = huiMediaColumns(Number(area.width));
          if ($$.home) {
            this.columns = columns;
            this.homeWidth = Number(area.width);
            this.restoreHomePosition();
          } else { this.searchColumns = columns; }
        })
    }.width('100%').layoutWeight(1).onRefreshing(() => $$.model.load(Load.Refresh))
    if ($$.model.error) {
      if ($$.home && $$.model.error === RANK_RESTRICTED && (this.feed.section === FeedTab.Ranking ||
        (this.feed.section === FeedTab.Channel && CHANNELS[this.feed.channel].id === 1008))) {
        HuiButton({ theme: this.ui, label: '打开官方榜单', compact: true, onTap: () => {
          this.openWeb('https://www.bilibili.com/v/popular/rank/' + (this.feed.section === FeedTab.Ranking ? 'all' : 'game'));
        } })
      }
      RetryAction({ message: $$.model.error, run: () => $$.model.retry() })
        .margin({ bottom: $$.home ? this.tabClearance() : this.pageClearance() })
    } else if ($$.home && this.atEnd && !$$.model.more && $$.model.size > 0) {
      IconAction({ label: '回到顶部', symbol: $r('sys.symbol.arrow_up'), run: (): void => { $$.controller.scrollEdge(Edge.Top); } })
        .margin({ bottom: this.tabClearance() })
    }
  }

  @Builder
  empty($$: FeedOptions) {
    if ($$.model.busy && !$$.model.refreshing && $$.model.size > 0) {
      // 分页提示覆盖在网格上，避免每次加载都改变可视区高度。
      Column() {
        LoadingProgress().height($r('app.float.hui_size_28')).width($r('app.float.hui_size_28')).color(this.ui.accent)
      }.height('100%').justifyContent(FlexAlign.End).hitTestBehavior(HitTestMode.None)
        .padding({ bottom: $$.model === this.feed ? this.tabClearance() : this.pageClearance() })
    } else if (!$$.model.size && !$$.model.error && !$$.model.refreshing) {
      if (!this.initialized || $$.model.busy) {
        LoadingProgress().width($r('app.float.hui_control_compact')).height($r('app.float.hui_control_compact')).color(this.ui.accent).hitTestBehavior(HitTestMode.None)
      } else {
        HuiEmptyState({ message: $$.model.query ? '没有找到相关结果' : '暂无视频，下拉刷新' })
          .hitTestBehavior(HitTestMode.None)
      }
    }
  }

  @Builder
  home() {
    Stack() {
      Column() {
        this.catalog({ model: this.feed, controller: this.scroller, home: true })
      }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).height('100%').width('100%')
      this.empty({ model: this.feed })
      HuiSheet({ theme: this.ui, visible: this.channelsVisible, inset: this.edges.top, initialSize: 350,
        showClose: false, onDismiss: () => { this.channelsVisible = false; } }) {
        this.channelPicker()
      }
    }.width('100%').height('100%')
  }

  @Builder
  searchPage() {
    Column() {
      Stack() {
        Column() {
          this.catalog({ model: this.results, controller: this.searchScroll, home: false })
        }.width('100%').height('100%').visibility(this.discovery.visible ? Visibility.Hidden : Visibility.Visible)
        if (this.discovery.visible) {
          SearchPanel({ list: this.suggestions, topInset: this.titleInset(), clearance: this.pageClearance(), model: this.discovery, text: this.draft, submit: (term: string) => this.search(term) })
        } else {
          this.empty({ model: this.results })
        }
      }.width('100%').layoutWeight(1)
    }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).height('100%').width('100%')
  }

  @Builder
  wall(model: Timeline, root: boolean, page: NavigationPage) {
    DynamicPage({ model: model, page: page, back: () => { this.onBackPress(); }, topInset: this.titleInset(), clearance: root ? this.tabClearance() : this.pageClearance(),
      scroll: (delta: number, offset: number) => { if (root) { this.scroll(2, delta, offset); } else { this.destinationScroll(page, delta, offset); } },
      login: () => this.openLogin(), play: (item: Post) => this.play({ bvid: item.bvid, title: item.title, pic: item.cover }),
      author: (uid: string, name: string) => this.timeline(uid, name),
      open: (item: Post) => this.timeline('', '', item)
    })
  }

  @Builder
  seriesPage(id: number, page: NavigationPage) {
    SeriesPage({ kind: id ? 0 : this.seriesKind, order: id ? 0 : this.seriesOrder,
      updates: this.updates, recent: this.recent, watching: this.playerId >= 0, seasonId: id,
      uid: this.accounts.current, choose: (value: number) => this.openSeries(value),
      revision: this.revision, invalidate: () => { this.revision++; },
      navigation: page, topInset: id ? this.titleInset() : this.rootGridInset(), clearance: id ? this.pageClearance() : this.tabClearance(),
      scroll: (delta: number, offset: number) => {
        if (id) { this.destinationScroll(page, delta, offset); } else { this.scroll(1, delta, offset); }
      },
      login: () => this.openLogin(),
      play: (video: VideoInfo, cid: number) => this.play({ bvid: video.bvid, cid: cid }, video)
    })
  }

  private openInbox(kind: number = -1, session?: Message): void {
    const model = new Inbox();
    model.uid = this.accounts.current;
    model.enter(kind, session);
    const page = new NavigationPage(model.title());
    page.inbox = model;
    this.push('inbox', page);
  }

  @Builder
  inboxActions(model: Inbox) {
    InboxActions({ model: model, author: (uid: string, name: string) => this.timeline(uid, name) })
  }

  @Builder
  inboxPage(model: Inbox, page: NavigationPage) {
    MessagePage({ clearance: this.pageClearance(), topInset: this.titleInset(), model: model, list: page.scroller,
      scroll: (delta: number, offset: number) => this.destinationScroll(page, delta, offset),
      enter: (kind: number, item?: Message) => this.openInbox(kind, item),
      login: () => { this.openLogin(); },
      play: (id: string) => this.play({ bvid: id }),
      author: (uid: string, name: string) => this.timeline(uid, name),
      post: (item: Message) => {
        const post = new Post();
        post.id = item.dynamic;
        post.text = item.quote || item.text;
        post.name = '消息摘要';
        this.timeline('', '', post);
      }
    })
  }

  @Builder
  personal(page: NavigationPage) {
    PersonalPage({ controls: page.libraryControls, accounts: this.accounts, page: page, topInset: this.titleInset(),
      clearance: page.section ? this.pageClearance() : this.tabClearance(),
      section: page.section, folder: page.folder, recent: this.recent,
      scroll: (delta: number, offset: number) => {
        if (page.section) { this.destinationScroll(page, delta, offset); } else { this.scroll(3, delta, offset); }
      },
      watching: this.playerId >= 0, enter: (section: string, folder: string = '', title: string = '') => {
        const child = new NavigationPage(title || section);
        child.section = section;
        child.folder = folder;
        this.push('library', child);
      },
      messages: () => this.openInbox(), settings: () => this.push('settings', new NavigationPage('设置')),
      manage: () => this.openLogin(), play: (v: EntryItem) => this.play({ bvid: v.id, title: v.title,
        pic: v.cover, cid: v.cid, progress: v.progress, seasonId: v.seasonId }),
      author: (uid: string, name: string) => this.timeline(uid, name) })
  }

  private selectTab(index: number): void {
    if (index !== 0) { this.homePosition = undefined; }
    if (this.tab === index) { return; }
    this.seriesOrderVisible = false;
    this.channelsVisible = false;
    this.chrome(false);
    this.tab = index;
  }

  @Builder
  tabItem(index: number, icon: Resource, label: string) {
    Column({ space: TAB_GAP }) {
      SymbolGlyph(icon).fontSize(TAB_ICON.toString() + 'vp').height(TAB_ICON)
        .fontColor([this.tab === index ? this.ui.accent : $r('app.color.secondary')])
      Text(label).fontSize($r('app.float.hui_font_size_metadata')).maxLines(1)
        .fontColor(this.tab === index ? this.ui.accent : $r('app.color.secondary'))
        .onAreaChange((_old: Area, area: Area) => {
          // Measure the label independently of the fixed HDS bar so the bar can shrink again.
          const height = Number(area.height);
          if (Number.isFinite(height) && height > 0) {
            this.tabHeight = Math.max(MIN_TAB_HEIGHT, Math.ceil(height) + TAB_ICON + TAB_GAP + 2 * TAB_PADDING);
          }
        })
    }.width('100%').padding({ top: TAB_PADDING, bottom: TAB_PADDING }).constraintSize({ minHeight: MIN_TAB_HEIGHT })
      .justifyContent(FlexAlign.Center).accessibilityGroup(true).accessibilityText(label)
      .accessibilitySelected(this.tab === index).accessibilityRole(AccessibilityRoleType.BUTTON)
      .onClick(() => { this.selectTab(index); })
  }

  @Builder
  tabsView() {
    HdsTabs({ index: this.tab, controller: this.controller }) {
      TabContent() { this.home() }.tabBar(this.tabItem(0, $r('sys.symbol.house'), '首页'))
      TabContent() { this.seriesPage(0, this.seriesRoot) }
        .tabBar(this.tabItem(1, $r('sys.symbol.play_fill'), this.updates.pending.length ? '番剧 •' : '番剧'))
      TabContent() {
        Column() {
          ForEach([this.timelineFeed], (wall: Timeline) => {
            this.wall(wall, true, this.dynamicRoot)
          }, (wall: Timeline) => wall.key)
        }.width('100%').height('100%')
      }.tabBar(this.tabItem(2, $r('sys.symbol.message'), '动态'))
      TabContent() {
        this.personal(this.personalRoot)
      }.tabBar(this.tabItem(3, $r('sys.symbol.person'), '我的'))
    }
    .barPosition(BarPosition.End).barOverlap(true).scrollable(false).barHeight(this.tabHeight)
    .attributeModifier(new HuiFloatingTabs(this.edges.bottom, navigationConfig(this.ui)))
    .animationDuration(0)
    .onTabBarClick((index: number) => this.selectTab(index))
    .onChange((index: number) => this.selectTab(index))
    .width('100%').height('100%')
  }

  @Builder
  rootHeader() {
    if (this.tab === 0) {
      Row({ space: $r('app.float.hui_space_s') }) {
        Stack() {
          if (this.accounts.current) {
            Image(this.avatar()).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).borderRadius($r('app.float.hui_radius_round_18')).backgroundColor(this.ui.tint)
          } else {
            IconAction({ compact: true, label: '账号管理', symbol: $r('sys.symbol.person'), run: () => this.openLogin() })
          }
        }.width($r('app.float.hui_tap_target_size')).height($r('app.float.hui_tap_target_size')).accessibilityText('账号管理').onClick(() => { if (this.accounts.current) { this.openLogin(); } })
        this.categories()
        IconAction({ compact: true, label: '搜索', symbol: $r('sys.symbol.magnifyingglass'), run: () => {
          this.discovery.input('');
          this.push('search', new NavigationPage());
        } })
      }.width('100%').padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') }).height(TITLE_HEIGHT)
    } else if (this.tab === 1) {
      Row({ space: $r('app.float.hui_space_s') }) {
        this.seriesCategories()
        if (!isFollowList(this.seriesKind)) {
          IconAction({ compact: true, label: '排序，当前' + ORDERS[this.seriesOrder],
            symbol: $r('sys.symbol.sort'), run: () => { this.seriesOrderVisible = true; } })
            .bindMenu(this.seriesOrderVisible, this.seriesOrderMenu(), huiMenuOptions(this.ui, {
              placement: Placement.BottomRight, onDisappear: () => { this.seriesOrderVisible = false; }
            }))
        }
        this.refreshAction(this.seriesRoot)
      }.width('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_s') }).height(TITLE_HEIGHT)
    } else if (this.tab === 2 && this.accounts.current) {
      this.refreshButton(this.dynamicRoot)
    }
  }

  @Builder
  refreshAction(page: NavigationPage) {
    IconAction({ compact: true, label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'),
      run: () => page.refresh() })
  }

  @Builder
  refreshButton(page: NavigationPage) {
    Row({ space: $r('app.float.hui_space_s') }) {
      Blank()
      this.refreshAction(page)
    }.width('100%').height(TITLE_HEIGHT).padding({ right: $r('app.float.hui_space_s') }).hitTestBehavior(HitTestMode.Transparent)
  }

  @Builder
  pageHeader(name: string, page: NavigationPage) {
    if (name === 'search') {
      Row({ space: $r('app.float.hui_space_s') }) {
        HuiSearch({ compact: true, theme: this.ui, inputId: 'query', limit: 100, text: this.draft, placeholder: '搜索视频、用户',
          useImmersiveMaterial: this.ui.immersive, onSearchFocus: () => {
            this.destinationScroll(page, 0, 0);
            this.discovery.input(this.draft);
          },
          onChange: (s: string) => {
            if (s !== this.draft) { this.draft = s; this.discovery.input(s); }
          }, onSubmit: (s: string) => this.search(s) }).layoutWeight(1)
        if (this.discovery.visible && this.draft.trim()) {
          IconAction({ compact: true, label: '搜索', symbol: $r('sys.symbol.magnifyingglass'), run: () => this.search(this.draft) })
        } else if (this.results.filters.hasFilters()) {
          IconAction({ compact: true, label: '重置搜索筛选', symbol: $r('sys.symbol.arrow_counterclockwise'),
            run: () => this.search(this.results.query, new Query(this.results.filters.kind)) })
        }
      }.width('100%').padding({ left: $r('app.float.hui_title_leading'), right: $r('app.float.hui_space_s') }).height(TITLE_HEIGHT)
    } else if (name === 'player' && this.pendingPlayerId !== page.id && page.video) {
      Row({ space: $r('app.float.hui_space_s') }) {
        Blank()
        IconAction({ compact: true, label: '播放设置', symbol: $r('sys.symbol.gearshape'), run: () => { this.panel = '播放设置'; } })
      }.height(TITLE_HEIGHT).width('100%').padding({ right: $r('app.float.hui_space_s') }).hitTestBehavior(HitTestMode.Transparent)
    } else if (name === 'inbox' && page.inbox) {
      this.inboxActions(page.inbox)
    } else if (name === 'library' && compactLibrary(page.section)) {
      LibraryHeader({ controls: page.libraryControls, section: page.section, folderName: page.folder ? page.title : '',
        signedIn: !!this.accounts.current })
    } else if (name === 'wall' || name === 'library' || name === 'season') {
      this.refreshButton(page)
    }
  }

  private rootTitle(): HdsNavigationTitleBarOptions {
    const title = ['', '', '关注动态', '我的'][this.tab];
    return titleOptions(this.ui, title, () => { this.rootHeader(); }, this.autoTop && this.tab !== 3);
  }

  private pageTitle(name: string, page: NavigationPage): HdsNavigationTitleBarOptions {
    const title = name === 'library' && compactLibrary(page.section) ? '' : page.title;
    return titleOptions(this.ui, title, () => { this.pageHeader(name, page); });
  }

  @Builder
  destination(name: string, param: Object) {
    this.destinationPage(name, param as NavigationPage)
  }

  // Keyboard avoidance belongs to the window. A covered destination can remain mounted.
  private resizeForKeyboard(page: NavigationPage): void {
    const ui = this.getUIContext();
    if (this.keyboardOwner < 0) {
      this.previousKeyboardMode = ui.getKeyboardAvoidMode();
      ui.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    }
    this.keyboardOwner = page.id;
  }

  private restoreKeyboardMode(id: number): void {
    if (id < 0 || id !== this.keyboardOwner) { return; }
    this.keyboardOwner = -1;
    this.getUIContext().setKeyboardAvoidMode(this.previousKeyboardMode);
  }

  private destinationPadding(name: string, page: NavigationPage): Padding {
    if (this.fullscreen) { return {}; }
    // Scrollable pages reserve space after their last item, just like the four tabs.
    const fixedBottom = name === 'sms' || (name === 'inbox' && (page.inbox?.kind === -1 || !!page.inbox?.peer));
    return { top: this.destinationInset(name), bottom: fixedBottom ? this.edges.bottom : 0 };
  }

  private destinationInset(name: string): number {
    return name === 'sms' || name === 'player' ? huiClearance(TITLE_HEIGHT, this.edges.top) : 0;
  }

  private collapsedTitle(name: string, page: NavigationPage): boolean {
    return !this.fullscreen && !page.timeline?.uid && this.autoTop && this.hiddenDestination === page.id &&
      !(name === 'search' && this.discovery.visible);
  }

  @Builder
  statusBarCover() {
    Row().width('100%').height(this.edges.top).backgroundColor($r('app.color.start'))
      .position({ x: 0, y: 0 }).hitTestBehavior(HitTestMode.None)
  }

  @Builder
  destinationPage(name: string, page: NavigationPage) {
    NavDestination() {
      Stack() {
        if (name === 'search') {
          this.searchPage()
        } else if (name === 'season') {
          this.seriesPage(page.season, page)
        } else if (name === 'wall') {
          this.wall(page.timeline!, false, page)
        } else if (name === 'accounts') {
          AccountPage({ scroll: (delta: number, offset: number) => this.destinationScroll(page, delta, offset),
            clearance: this.pageClearance(), accounts: this.accounts, topInset: this.titleInset(), list: page.scroller, login: () => {
            this.accounts.startSms();
            if (this.accounts.sms) { this.push('sms', new NavigationPage('手机号登录')); }
          } })
        } else if (name === 'sms') {
          SmsLogin({ accounts: this.accounts }).padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).height('100%')
        } else if (name === 'library') {
          this.personal(page)
        } else if (name === 'settings') {
          SettingsPage({ scroll: (delta: number, offset: number) => this.destinationScroll(page, delta, offset),
            clearance: this.pageClearance(), systemTop: this.edges.top, uid: this.accounts.current, panel: this.$panel, recent: this.recent,
            list: page.scroller, topInset: this.titleInset(), clearSearch: () => this.discovery.remove('') })
        } else if (name === 'inbox') {
          this.inboxPage(page.inbox!, page)
        } else if (name === 'player') {
          if (this.playerId === page.id && this.pendingPlayerId === page.id && page.target) {
            PlayerLoading({ target: page.target, clicked: page.clicked, ready: (video: VideoInfo) => this.videoReady(page, video) })
          } else if (this.playerId === page.id && page.video) {
            WatchPage({ backFromCaptions: () => this.backFromCaptions(),
              clearance: this.pageClearance(), updates: this.updates, invalidate: () => { this.revision++; },
              page: page, insets: this.edges, fullscreen: $fullscreen, panel: this.$panel, video: page.video, active: this.active,
              navigate: (target: VideoTarget, fromCid: number, ms: number) => {
                page.cid = fromCid; page.ms = ms;
                this.play(target, undefined, page.id);
              },
              uid: this.accounts.current, resume: page.ms, resumeCid: page.cid, recent: this.recent,
              author: (uid: string, name: string) => this.timeline(uid, name),
              savePosition: (cid: number, ms: number) => { page.cid = cid; page.ms = ms; },
              login: () => this.openLogin() })
          }
        }
        if (this.collapsedTitle(name, page)) {
          this.statusBarCover()
        }
      }.width('100%').height('100%').padding(this.destinationPadding(name, page))
    }.titleBar(this.pageTitle(name, page)).titleMode(HdsNavDestinationTitleMode.MINI)
      .bindToScrollable(name === 'search' ? [this.searchScroll, this.suggestions] : [page.scroller])
      .hideTitleBar(!!page.timeline?.uid || this.fullscreen || this.collapsedTitle(name, page),
        name !== 'player').backgroundColor($r('app.color.start'))
      .onShown(() => {
        this.hiddenDestination = this.autoTop && page.motion.hidden ? page.id : -1;
        if (name === 'search' || name === 'sms' || name === 'player' || (name === 'inbox' && page.inbox?.peer)) {
          this.resizeForKeyboard(page);
        }
        if (name === 'library') { page.libraryControls.shown(); }
        if (name === 'search' && this.discovery.visible) { this.getUIContext().getFocusController().requestFocus('query'); }
      })
      .onHidden(() => this.restoreKeyboardMode(page.id))
      .onBackPressed((): boolean => { return this.onBackPress(); })
  }

  build() {
    Stack() {
      HdsNavigation(this.paths) {
        Column() {
          this.tabsView()
        }.width('100%').height('100%')
      }.navDestination(this.destination).mode(NavigationMode.Stack)
        .onNavBarStateChange((visible: boolean) => {
          this.rootVisible = visible;
          this.restoreHomePosition();
        })
        .titleBar(this.rootTitle()).titleMode(HdsNavigationTitleMode.MINI).hideBackButton(true)
        .hideTitleBar(this.topHidden, true)
        .bindToScrollable([this.scroller, this.seriesRoot.scroller, this.dynamicRoot.scroller, this.personalRoot.scroller])
        .width('100%').height('100%').enabled(this.initialized).backgroundColor($r('app.color.start'))
      if (this.topHidden) {
        this.statusBarCover()
      }
      if (!this.fullscreen && this.accounts.expired && this.route() !== 'accounts') {
        Row({ space: $r('app.float.hui_space_s') }) {
          Text('登录已失效').fontColor(Color.White).fontSize($r('app.float.hui_font_size_compact')).layoutWeight(1)
          HuiButton({ theme: this.ui, label: '重新登录',
            compact: true, onTap: () => this.openLogin() })
          Text('稍后').fontColor(Color.White).height($r('app.float.hui_control_compact')).onClick(() => { this.accounts.expired = false; })
        }.padding($r('app.float.hui_space_m')).width('94%').borderRadius($r('app.float.hui_radius_card')).backgroundColor($r('app.color.hui_overlay_notice'))
          .attributeModifier(new HuiSurface(HuiMaterial.overlay(this.ui.immersive, this.ui)))
          .position({ x: '3%', y: this.edges.top + 12 })
      }
    }.width('100%').height('100%').padding(this.fullscreen ? 0 : { left: this.edges.left, right: this.edges.right }).backgroundColor($r('app.color.start'))
      .expandSafeArea([SafeAreaType.SYSTEM], this.extended ? [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM] : [])
  }
}
