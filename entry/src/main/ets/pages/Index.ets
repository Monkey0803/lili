import { ArticlePage } from '../article/ArticlePage';
import { contentLink, ContentLink, linkInbox } from '../search/ContentLink';
import { DirectRoute } from './DirectRoute';
import { Motion, MotionPolicy, MotionStyle, Tempo } from 'harmony_motion';
import { SelectionPulse } from '../motion/Feedback';
import { MotionPreferences } from '../motion/Preferences';
import { reloadMotion } from '../motion/Presets';
import { ChannelPicker } from '../home/ChannelPicker';
import { HomeTransition, FlyingCover, screenId } from '../motion/HomeTransition';
import { FeedCatalog } from '../home/FeedCatalog';
import { NavigationHeader, RefreshHeader } from './NavigationHeader';
import { startup } from '../player/Startup';
import { RestoreFrame, ListPositions } from '../ui/ListPositions';
import { HuiChipGroupController, huiExtent, huiReportScroll } from 'harmony_ui';
import { KeyboardAvoidMode, LengthMetrics } from '@kit.ArkUI';
import { SafeArea, emptyEdges } from '../ui/SafeArea';
import { HdsNavigation, HdsNavDestination as NavDestination, HdsNavigationTitleMode, HdsNavDestinationTitleMode, HdsNavigationTitleBarOptions, HdsTabs, HdsTabsController, HdsAnimationMode } from '@kit.UIDesignKit';
import { HuiFloatingTabs, HuiScrollNavigation as ScrollNavigation, huiHiddenBars as hiddenBars } from 'harmony_ui';
import { navigationConfig, titleOptions, TITLE_HEIGHT } from '../ui/NavigationStyle';
import { NavigationPage } from './NavigationPage';
import { VideoTarget } from '../player/VideoRoute';
import { SmsLogin } from '../account/SmsLogin';
import { HuiSheet, HuiEdges, huiClearance, HuiButton, HuiTheme, HuiMaterialCapability, HuiMaterial, HuiSurface, HuiEmptyState } from 'harmony_ui';
import { Wallpaper } from '../data/Wallpaper';
import { PageWallpaper, IconAction, appearance } from '../ui/Appearance';
import { Toast } from 'toast_kit';
import { Updates } from '../series/Updates';
import { PlayerLoading } from '../player/PlayerLoading';
import { SeriesPage } from '../series/SeriesPage';
import { common } from '@kit.AbilityKit';
import { Discovery } from '../search/Discovery';
import { Hit } from '../search/Lookup';
import { Query } from '../search/Query';
import { SearchHeader } from '../search/SearchResults';
import { SearchFilters, SearchPanel } from '../search/SearchPanel';
import { Inbox } from '../messages/Inbox';
import { Message } from '../messages/Service';
import { InboxActions, MessagePage } from '../messages/MessagePage';
import { CreatorControls } from '../dynamic/CreatorControls';
import { CreatorHeader } from '../dynamic/CreatorHeader';
import { DynamicPage } from '../dynamic/DynamicPage';
import { Timeline } from '../dynamic/Timeline';
import { Post } from '../dynamic/Activity';
import { SettingsPage } from '../personal/SettingsPage';
import { FAVORITES, HISTORY, LATER } from '../personal/Library';
import { LIBRARY_FILTER_HEIGHT, LibraryFilters, LibraryHeader } from '../personal/LibraryHeader';
import { compactLibrary, libraryLabels } from '../personal/LibraryControls';
import { PersonalPage } from '../personal/PersonalPage';
import { Recent } from '../data/Recent';
import { EntryItem } from '../data/LibraryEntry';
import { AccountPage } from '../account/AccountPage';
import { Accounts } from '../account/Accounts';
import { Channel, Feed, Load } from '../data/Feed';
import { FeedTab, VideoInfo } from '../data/Bili';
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
interface FeedOptions { model: Feed; home: boolean }


@Entry
@Component
struct Index {
  @Provide ui: HuiTheme = appearance(false, 'adaptive');
  @Provide @Watch('wallpaperChanged') wallpaper: Wallpaper = new Wallpaper();
  @Provide wallpaperVisible: boolean = false;
  @Provide wallpaperHeight: number = 0;
  // Cards only depend on visibility, not on every movement of the transparency slider.
  private wallpaperChanged(): void {
    if (this.wallpaperVisible !== this.wallpaper.visible) { this.wallpaperVisible = this.wallpaper.visible; }
  }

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
  @State reducedMotion: boolean = false;
  private selectedPresses: number = 0;
  private readonly filters: HuiChipGroupController[] = [
    new HuiChipGroupController('homeCategories'), new HuiChipGroupController('seriesCategories')
  ];
  @Provide autoTop: boolean = true;
  @Provide autoBottom: boolean = true;
  @State pinnedCreators: number[] = [];
  @State selectingPage: number = -1;
  @State hiddenDestination: number = -1;
  private suggestions: Scroller = new Scroller();
  @State topHidden: boolean = false;
  @State bottomHidden: boolean = false;
  @State seriesKind: number = 0;
  @State seriesOrder: number = 0;
  @State seriesOrderVisible: boolean = false;
  private seriesRoot: NavigationPage = new NavigationPage('番剧');
  private dynamicRoot: NavigationPage = new NavigationPage('关注动态');
  private personalRoot: NavigationPage = new NavigationPage('我的');
  @State timelineFeed: Timeline = new Timeline('');
  @State updates: Updates = new Updates();
  @State revision: number = 0;
  private searchPositions: ListPositions = new ListPositions();
  private searches: Map<number, Feed> = new Map<number, Feed>();
  @State searchExpanded: boolean = false;
  @State results: Feed = new Feed();
  private searchScroll: Scroller = new Scroller();
  private recent: Recent = new Recent();
  @State initialized: boolean = false;
  @State feed: Feed = new Feed();
  // Only a change of search mode should rebuild the HDS title, not every suggestion update.
  @State searchEditing: boolean = false;
  @State @Watch('syncSearchMode') discovery: Discovery = new Discovery();
  @State draft: string = '';
  @State channelsVisible: boolean = false;
  @State atEnd: boolean = false;

  private restoring: boolean = false;
  private authTimer: number = -1;
  private restoreTimer: number = -1;
  private preferences: MotionPreferences = new MotionPreferences();
  @State private coverMotion: HomeTransition = new HomeTransition();
  @State playerId: number = -1;
  @State fullscreen: boolean = false;
  @State restoringPortrait: boolean = false;
  @State panel: string = '';
  @State active: boolean = true;
  @State pendingPlayerId: number = -1;
  private scroller: Scroller = new Scroller();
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
    if (bars.topHidden && !this.topHidden) { this.filters[this.tab]?.remember(this.getUIContext()); }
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
    const primed = this.coverMotion.primed;
    if (!primed) { this.coverMotion.interrupt(); }
    const key = param.target?.anchor ?? param.posterAnchor;
    const pic = param.target?.pic ?? param.poster;
    let shared = false;
    if (key && pic) {
      const flight = primed ? this.coverMotion : new HomeTransition();
      const revision = param.coverFeed === undefined ? 0 :
        (param.coverFeed ? this.feed : this.results).source.version;
      const image = param.coverFeed !== undefined ? pic + '@640w_360h_1c.webp' : pic;
      const radius = huiExtent(this.getUIContext(), param.coverFeed !== undefined || param.poster ?
        $r('app.float.hui_radius_media') : $r('app.float.hui_radius_thumbnail'));
      shared = flight.begin(this.getUIContext(), param.id, revision, key, image, radius, !!param.poster);
      if (shared) {
        param.cover = flight;
        this.coverMotion = flight;
      }
    }
    if (!shared && primed) { this.coverMotion.reset(); }
    this.paths.pushPath({ name: name, param: param }, !shared);
  }

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext();
    if (context) {
      this.safeArea.attach(this.getUIContext(), (edges: HuiEdges, extended: boolean, windowHeight: number) => {
        this.wallpaperHeight = windowHeight;
        this.extended = extended;
        this.edges = edges;
      });
      this.recent.init(context);
      this.wallpaper.restore(context.filesDir, this.recent);
      this.feed.rankStore = this.recent;
      this.blue = this.recent.blueTheme();
      this.autoTop = this.recent.autoHide(true);
      this.autoBottom = this.recent.autoHide(false);
    }
    HuiMaterialCapability.refreshMaterialState();
    this.ui = appearance(this.blue, this.recent.materialLevel(), this.recent.materialEnabled());
    this.accounts.removed = (uid: string) => this.recent.clear(uid);
    this.accounts.changed = () => {
      this.linkVersion++;
      this.pendingLink = '';
      this.coverMotion.reset();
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
      linkInbox.listener = (input: string) => {
        const link = contentLink(input);
        if (link) { this.openDirect(link, input, true); }
      };
      linkInbox.consume();
    };
    this.authTimer = setInterval(() => { if (this.active) { this.accounts.resume(); } }, 60000);
    this.accounts.restore();
  }
  aboutToDisappear(): void {
    linkInbox.listener = undefined;
    this.linkVersion++;
    this.preferences.detach();
    this.coverMotion.reset();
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
    this.preferences.attach((reduced: boolean) => {
      this.reducedMotion = reduced;
      if (reduced) { this.coverMotion.reset(); }
    });
    startup.foreground(true);
    const dir = this.getUIContext().getHostContext()?.filesDir;
    if (dir) { reloadMotion(dir); }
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
    this.coverMotion.reset();
    startup.foreground(false);
    this.active = false;
    if (this.accounts.scanning && !this.accounts.busy) { this.accounts.cancel(); }
  }
  private leavePlayer(): void {
    this.panel = '';
    this.fullscreen = false;
    this.restoringPortrait = false;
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
  private timeline(uid: string = '', name: string = '', item?: Post, activities: boolean = false): void {
    this.leavePlayer();
    const last = this.route() === 'wall' ? this.currentPage().timeline : undefined;
    if (last && ((uid && last.uid === uid) || (item && last.current?.id === item.id))) { return; }
    const page = new NavigationPage(item ? '动态详情' : 'UP 主主页');
    page.timeline = new Timeline(this.accounts.current, uid, name, item);
    if (activities) { page.timeline.videos = false; }
    this.push('wall', page);
  }

  private currentPage(): NavigationPage {
    return this.paths.getParamByIndex(this.paths.size() - 1) as NavigationPage;
  }

  private popPage(): void {
    const leaving = this.currentPage();
    let shared = false;
    if (!leaving?.cover) { this.coverMotion.interrupt(); }
    if (leaving?.cover) {
      if (this.coverMotion !== leaving.cover) {
        this.coverMotion.interrupt();
        this.coverMotion = leaving.cover;
      }
      const revision = leaving.coverFeed === undefined ? 0 :
        (leaving.coverFeed ? this.feed : this.results).source.version;
      shared = leaving.cover.back(this.getUIContext(), leaving.id, revision,
        leaving.target?.anchor ?? leaving.posterAnchor, leaving.target?.pic ?? leaving.poster,
        leaving.remountsSource);
    }
    this.paths.pop(!shared);
    if (shared && leaving?.cover && leaving.remountsSource) {
      const returning = leaving.cover;
      const ui = this.getUIContext();
      // First layout mounts the restored list; its offset is applied in the next layout.
      ui.postFrameCallback(new RestoreFrame(() => {
        ui.postFrameCallback(new RestoreFrame(() => returning.finishReturn(ui)));
      }));
    }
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
    if (name === 'library' && this.currentPage().libraryControls.back()) { return true; }
    if (name === 'accounts') { this.closeAccounts(); return true; }
    if (this.panel) {
      if (name === 'settings' && this.panel === '壁纸预览' && this.wallpaper.busy) { return true; }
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
    this.searchExpanded = false;
    this.searchPositions.cancel();
    this.searches.forEach((feed: Feed) => feed.clearAccount());
    this.searches.clear();
    // LazyForEach stays mounted across consecutive video searches. Keep its data source.
    if (!submitting || this.results.filters.kind !== 0) { this.results = new Feed(); }
  }

  private linkVersion: number = 0;
  private pendingLink: string = '';
  private async openDirect(link: ContentLink, input: string, external: boolean): Promise<void> {
    if (input === this.pendingLink) { return; }
    const version = ++this.linkVersion;
    const origin = this.paths.size() ? this.currentPage().id : -1;
    const account = this.accounts.current;
    this.pendingLink = input;
    try {
      const route = new DirectRoute();
      await route.resolve(link);
      if (version !== this.linkVersion || this.accounts.current !== account ||
        origin !== (this.paths.size() ? this.currentPage().id : -1)) { return; }
      if (this.panel || (this.route() === 'player' && this.currentPage().blocksDismiss())) {
        Toast.showIn(this.getUIContext(), '请先关闭当前面板');
        return;
      }
      if (route.target) {
        if (this.route() === 'player' && this.currentPage().target?.bvid === route.target.bvid &&
          (!route.target.cid || this.currentPage().cid === route.target.cid) && route.target.explicitSeconds === undefined) { return; }
        this.play(route.target, route.info, this.playerId);
      } else if (route.season) {
        this.leavePlayer();
        if (this.route() !== 'season' || this.currentPage().season !== route.season) { this.openSeries(route.season); }
      } else if (route.article) {
        this.leavePlayer();
        this.readArticle(route.article, route.collection);
      } else if (route.uid || route.post) {
        this.timeline(route.uid, '', route.post);
      }
    } catch (_) {
      if (version !== this.linkVersion || this.accounts.current !== account || origin !== (this.paths.size() ? this.currentPage().id : -1)) { return; }
      if (external) { Toast.showIn(this.getUIContext(), '链接暂时无法打开'); }
      else { this.search(input, new Query()); }
    } finally {
      if (version === this.linkVersion) { this.pendingLink = ''; }
    }
  }

  private readArticle(id: string, collection: boolean = false): void {
    if (!/^[1-9]\d{0,17}$/.test(id)) { return; }
    if (this.route() === (collection ? 'volume' : 'article') && this.currentPage().articleId === id) { return; }
    const page = new NavigationPage(collection ? '文集' : '专栏');
    page.articleId = id;
    this.push(collection ? 'volume' : 'article', page);
  }

  private syncSearchMode(): void {
    this.searchEditing = this.discovery.visible;
  }

  private toggleSearchFilters(): void {
    // Grid keeps its old first-item position when contentStartOffset grows.
    const atTop = (this.searchScroll.currentOffset()?.yOffset ?? 0) <= 0;
    this.searchExpanded = !this.searchExpanded;
    if (atTop && this.searchExpanded) { this.searchScroll.scrollEdge(Edge.Top); }
  }

  private filtersVisible(): boolean {
    return this.searchExpanded && this.results.filters.orders().length > 0;
  }

  private filterHeight(): number {
    return huiExtent(this.getUIContext(), $r('app.float.hui_tap_target_size')) * (this.filtersVisible() ? 2 : 1);
  }

  private searchInset(): number {
    return this.titleInset() + this.filterHeight() + huiExtent(this.getUIContext(), $r('app.float.hui_space_s'));
  }

  private search(value: string, filters?: Query): void {
    const keyword = value.trim();
    if (!keyword) { this.discovery.input(''); return; }
    this.getUIContext().getFocusController().clearFocus();
    const direct = filters ? undefined : contentLink(keyword);
    if (direct) { this.openDirect(direct, keyword, false); return; }
    this.linkVersion++;
    this.pendingLink = '';
    if (this.discovery.visible) { this.discovery.remember(keyword); }
    this.discovery.close();
    this.draft = keyword;
    const query = filters ?? new Query();
    if (!filters || keyword !== this.results.query) {
      this.clearResults(true);
    } else if (query.kind !== this.results.filters.kind) {
      this.searchPositions.save(this.searchScroll, this.results.pagination, this.searchInset());
      const cached = this.searches.get(query.kind);
      if (cached) {
        this.results = cached;
        this.searchPositions.restore(this.getUIContext(), this.searchScroll, cached.pagination, this.searchInset());
        return;
      }
      this.results = new Feed();
    }
    this.searchPositions.reset(this.results.pagination);
    this.searches.set(query.kind, this.results);
    this.results.select(FeedTab.Search, 0, keyword, 0, query);
    this.searchScroll.scrollEdge(Edge.Top);
  }

  private openSeries(id: number, anchor: string = '', pic: string = ''): void {
    const page = new NavigationPage('剧集详情');
    page.season = id;
    page.posterAnchor = anchor;
    page.poster = pic;
    this.push('season', page);
  }

  private async openHit(hit: Hit, key: string): Promise<void> {
    if (hit.season) { this.openSeries(Number(hit.id), key, hit.image); return; }
    if (!hit.link) { this.timeline(hit.id, hit.title); return; }
    this.readArticle(hit.id);
  }

  private openContent(url: string): void {
    const link = contentLink(url);
    if (link) { this.openDirect(link, url, true); } else { this.openWeb(url); }
  }

  private async openWeb(link: string): Promise<void> {
    try {
      const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await host.openLink(link);
    } catch (_) {
      Toast.showIn(this.getUIContext(), '未找到可打开该页面的应用');
    }
  }

  private refresh(): void {
    this.atEnd = false;
    this.scroller.scrollEdge(Edge.Top);
    this.feed.load(Load.Refresh);
  }

  private next(home: boolean, gridColumns: number): void {
    // @ObjectLink can wrap the feed. Resolve the active model in its owning page.
    const model = home ? this.feed : this.results;
    if (!home && this.searchPositions.restoring) { return; }
    if (home ? this.tab !== 0 || this.paths.size() > 0 : this.discovery.visible || this.route() !== 'search') { return; }
    const columns = model.filters.kind ? 1 : gridColumns;
    const header = home && (model.section === FeedTab.Ranking || model.section === FeedTab.Channel || model.fallback);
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
    page.remountsSource = fromId >= 0 && !!target.anchor;
    if (sourceIndex >= 0) { page.coverFeed = this.tab === 0 && !this.paths.size(); }
    page.clicked = Date.now();
    startup.open(target, info, page.clicked);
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
    console.info('Lili detailMs=' + (Date.now() - page.clicked) + ' click=' + page.clicked);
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

  private chooseChannel(index: number): void {
    this.channelsVisible = false;
    if (this.feed.section !== FeedTab.Channel || this.feed.channel !== index) {
      this.switchTo(FeedTab.Channel, index);
    }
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
    FeedCatalog({ model: $$.model, controller: $$.controller, home: $$.home, atEnd: $atEnd,
      topInset: $$.home ? this.rootGridInset() : this.searchInset(),
      prepareCover: (key: string, url: string) => this.coverMotion.prime(this.getUIContext(), key, url),
      releaseCover: (cancel: boolean) => this.coverMotion.releasePrime(this.getUIContext(), cancel),
      clearance: $$.home ? this.tabClearance() : this.pageClearance(),
      play: (v: VideoInfo, index: number, anchor: string) => this.play({ bvid: v.bvid, anchor: anchor, title: v.title, pic: v.pic,
        hintCid: v.cid }, undefined, -1, index),
      openHit: (hit: Hit, key: string) => this.openHit(hit, key),
      openWeb: (url: string) => this.openWeb(url), next: (home: boolean, columns: number) => this.next(home, columns),
      catalogScroll: (home: boolean, delta: number) => this.catalogScroll(home, delta),
      cancelRestore: () => { this.homePosition = undefined; },
      reachedTop: () => { if (this.tab === 0) { this.chrome(false); } },
      firstChanged: (first: number) => { this.homeFirst = first; this.restoreHomePosition(); },
      widthChanged: (width: number) => { this.homeWidth = width; this.restoreHomePosition(); } })
  }

  @Builder
  empty($$: FeedOptions) {
    if ($$.model.busy && !$$.model.refreshing && $$.model.size > 0) {
      // 分页提示覆盖在网格上，避免每次加载都改变可视区高度。
      Column() {
        LoadingProgress().height($r('app.float.hui_size_28')).width($r('app.float.hui_size_28')).color(this.ui.accent)
      }.height('100%').justifyContent(FlexAlign.End).hitTestBehavior(HitTestMode.None)
        .padding({ bottom: $$.home ? this.tabClearance() : this.pageClearance() })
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
      this.empty({ model: this.feed, home: true })
      HuiSheet({ theme: this.ui, visible: this.channelsVisible, inset: this.edges.top, initialSize: 350,
        showClose: false, onDismiss: () => { this.channelsVisible = false; } }) {
        ChannelPicker({ feed: this.feed, close: () => { this.channelsVisible = false; },
          chooseChannel: (index: number) => this.chooseChannel(index) })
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
            .transition(Motion.fade(MotionStyle.Quick))
        } else {
          this.empty({ model: this.results, home: false })
        }
      }.width('100%').layoutWeight(1)
    }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).height('100%').width('100%')
  }

  @Builder
  wall(model: Timeline, root: boolean, page: NavigationPage) {
    DynamicPage({ model: model, openLink: (url: string) => this.openContent(url), page: page, topInset: this.titleInset(), clearance: root ? this.tabClearance() : this.pageClearance(),
      pinned: (value: boolean) => {
        this.pinnedCreators = value ? this.pinnedCreators.concat([page.id]) :
          this.pinnedCreators.filter((id: number) => id !== page.id);
      },
      scroll: (delta: number, offset: number) => { if (root) { this.scroll(2, delta, offset); } else { this.destinationScroll(page, delta, offset); } },
      login: () => this.openLogin(), play: (item: Post, anchor: string) => this.play({ bvid: item.bvid, anchor: anchor, title: item.title, pic: item.cover }),
      author: (uid: string, name: string) => this.timeline(uid, name),
      open: (item: Post) => this.timeline('', '', item)
    })
  }

  @Builder
  seriesPage(id: number, page: NavigationPage) {
    SeriesPage({ kind: id ? 0 : this.seriesKind, order: id ? 0 : this.seriesOrder,
      updates: this.updates, recent: this.recent, watching: this.playerId >= 0, seasonId: id,
      uid: this.accounts.current, choose: (value: number, key: string, pic: string) => this.openSeries(value, key, pic),
      posterId: screenId(page.id), posterReady: () => this.coverMotion.layout(this.getUIContext(), page.id, 0),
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

  private libraryFilterHeight(page: NavigationPage): number {
    return this.selectingPage !== page.id && libraryLabels(page.section, page.folder, !!this.accounts.current).length ?
      LIBRARY_FILTER_HEIGHT : 0;
  }

  @Builder
  libraryFilters(page: NavigationPage) {
    LibraryFilters({ controls: page.libraryControls,
      labels: libraryLabels(page.section, page.folder, !!this.accounts.current) })
  }

  @Builder
  personal(page: NavigationPage) {
    PersonalPage({ controls: page.libraryControls, accounts: this.accounts, page: page,
      topInset: this.titleInset() + this.libraryFilterHeight(page) +
        ([HISTORY, LATER, FAVORITES].includes(page.section) ? 6 : 0),
      selectionChanged: (active: boolean) => {
        if (active) {
          this.getUIContext().getFocusController().clearFocus();
          this.selectingPage = page.id;
        } else if (this.selectingPage === page.id) {
          this.selectingPage = -1;
        }
      },
      clearance: page.section ? this.pageClearance() : this.tabClearance(),
      section: page.section, folder: page.folder, recent: this.recent,
      scroll: (delta: number, offset: number) => {
        if (page.section && !page.libraryControls.bulk) { this.destinationScroll(page, delta, offset); }
        else if (!page.section) { this.scroll(3, delta, offset); }
      },
      watching: this.playerId >= 0, enter: (section: string, folder: string = '', title: string = '') => {
        const child = new NavigationPage(title || section);
        child.section = section;
        child.folder = folder;
        this.push('library', child);
      },
      messages: () => this.openInbox(), settings: () => this.push('settings', new NavigationPage('设置')),
      manage: () => this.openLogin(), openLink: (url: string) => this.openContent(url),
      play: (v: EntryItem, anchor: string, order?: string[]) => this.play({ bvid: v.id, anchor: anchor, title: v.title, laterOrder: order,
        pic: v.cover, cid: v.cid, progress: v.progress, seasonId: v.seasonId }),
      activities: (uid: string, name: string) => this.timeline(uid, name, undefined, true),
      author: (uid: string, name: string) => this.timeline(uid, name) })
  }

  private selectTab(index: number): void {
    if (index !== 0) { this.homePosition = undefined; }
    if (this.tab === index) { return; }
    if (!this.topHidden) { this.filters[this.tab]?.remember(this.getUIContext()); }
    this.selectedPresses = 0;
    this.coverMotion.reset();
    this.seriesOrderVisible = false;
    this.channelsVisible = false;
    this.chrome(false);
    this.tab = index;
  }

  // HDS can report one tap through several selection callbacks. Count only
  // presses that began on the selected tab; TapGesture owns double-tap timing.
  private pressTab(index: number): void {
    this.selectedPresses = this.tab === index ? Math.min(2, this.selectedPresses + 1) : 0;
  }

  private doubleTapTab(index: number): void {
    if (this.tab !== index || this.selectedPresses < 2) { return; }
    this.selectedPresses = 0;
    if (index === 0) { this.refresh(); }
    else if (index === 1) { this.seriesRoot.refresh(); }
    else if (index === 2) { this.dynamicRoot.refresh(); }
    else if (index === 3) { this.personalRoot.scroller.scrollEdge(Edge.Top); }
  }

  @Builder
  tabItem(index: number, icon: Resource, label: string) {
    Column({ space: TAB_GAP }) {
      SelectionPulse({ selected: this.tab === index }) {
        SymbolGlyph(icon).fontSize(TAB_ICON.toString() + 'vp').height(TAB_ICON)
          .fontColor([this.tab === index ? this.ui.accent : $r('app.color.secondary')])
      }
      Text(label).fontSize($r('app.float.hui_font_size_metadata')).maxLines(1)
        .fontColor(this.tab === index ? this.ui.accent : $r('app.color.secondary'))
        .animation(Motion.options(Tempo.Feedback, MotionStyle.Quick))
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
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) { this.pressTab(index); }
      })
      .parallelGesture(TapGesture({ count: 2 }).onAction(() => this.doubleTapTab(index)))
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
    .animationDuration(this.reducedMotion ? 0 : MotionPolicy.time(Tempo.Feedback, MotionStyle.Quick))
    .onTabBarClick((index: number) => this.selectTab(index))
    .onChange((index: number) => this.selectTab(index))
    .width('100%').height('100%')
  }

  @Builder
  rootHeader() {
    NavigationHeader({ tab: this.tab, accounts: this.accounts, feed: this.feed,
      seriesKind: $seriesKind, seriesOrder: $seriesOrder, seriesOrderVisible: $seriesOrderVisible,
      seriesRoot: this.seriesRoot, dynamicRoot: this.dynamicRoot, openLogin: () => this.openLogin(),
      openChannels: () => {
        this.filters[0].remember(this.getUIContext());
        this.channelsVisible = true;
      },
      refreshHome: () => this.refresh(),
      openSearch: () => { this.discovery.input(''); this.push('search', new NavigationPage()); },
      filters: this.filters, switchTo: (index: number) => this.switchTo(index) })
  }

  @Builder
  pageHeader(name: string, page: NavigationPage) {
    if (name === 'search') {
      SearchHeader({ draft: $draft, expanded: this.searchExpanded, toggleFilters: () => this.toggleSearchFilters(),
        discovery: this.discovery, results: this.results,
        focused: () => this.destinationScroll(page, 0, 0),
        search: (value: string, filters?: Query) => this.search(value, filters) })
    } else if (name === 'player' && this.pendingPlayerId !== page.id && page.video) {
      Row({ space: $r('app.float.hui_space_s') }) {
        Blank()
        IconAction({ compact: true, label: '播放设置', symbol: $r('sys.symbol.gearshape'), run: () => { this.panel = '播放设置'; } })
      }.height(TITLE_HEIGHT).width('100%').padding({ right: $r('app.float.hui_space_s') }).hitTestBehavior(HitTestMode.Transparent)
    } else if (name === 'inbox' && page.inbox) {
      this.inboxActions(page.inbox)
    } else if (name === 'library' && compactLibrary(page.section)) {
      LibraryHeader({ controls: page.libraryControls, section: page.section, folder: page.folder, folderName: page.folder ? page.title : '',
        signedIn: !!this.accounts.current })
    } else if (name === 'wall' && page.timeline?.uid) {
      CreatorHeader({ isToolbar: true, model: page.timeline, login: () => this.openLogin(), refresh: () => page.refresh() })
    } else if (name === 'wall' || name === 'library' || name === 'season') {
      RefreshHeader({ page: page, showTitle: name === 'season' && this.wallpaperVisible })
    }
  }

  private rootTitle(): HdsNavigationTitleBarOptions {
    const title = ['', '', '关注动态', '我的'][this.tab];
    return titleOptions(this.ui, title, () => { this.rootHeader(); }, this.autoTop && this.tab !== 3);
  }

  @Builder
  searchFilters() {
    SearchFilters({ feed: this.results, expanded: this.filtersVisible(),
      apply: (q: Query) => this.search(this.results.query, q) })
  }

  @Builder
  creatorBar(page: NavigationPage) {
    if (page.timeline) {
      CreatorControls({ model: page.timeline, scroll: page.creator })
    }
  }

  private pageTitle(name: string, page: NavigationPage): HdsNavigationTitleBarOptions {
    const customTitle = !!page.timeline?.uid || (name === 'library' && compactLibrary(page.section)) || (name === 'season' && this.wallpaperVisible);
    const title = customTitle ? '' : page.title;
    const options = titleOptions(this.ui, title, () => { this.pageHeader(name, page); });
    if (name === 'wall' && this.pinnedCreators.includes(page.id) && options.content) {
      // Keep the native mask inside the two title rows, clear of the first thumbnail or notice.
      if (this.ui.materialEnabled && options.style?.originalStyle && options.style.scrollEffectStyle) {
        options.style.scrollEffectStyle.backgroundStyle = {
          backgroundColor: $r('app.color.navigation_scrim'), blurRadius: 32, maskExtraHeight: 0
        };
        options.style.originalStyle.backgroundStyle = options.style.scrollEffectStyle.backgroundStyle;
      }
      options.content.bottomBuilder = { builder: () => { this.creatorBar(page); },
        height: huiExtent(this.getUIContext(), $r('app.float.hui_tap_target_size')) };
    } else if (name === 'library' && this.libraryFilterHeight(page) && options.content) {
      options.content.bottomBuilder = { builder: () => { this.libraryFilters(page); }, height: LIBRARY_FILTER_HEIGHT };
    } else if (name === 'search' && !this.searchEditing && options.content) {
      options.content.bottomBuilder = { builder: () => { this.searchFilters(); }, height: this.filterHeight() };
    }
    return options;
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
    if (this.fullscreen || this.restoringPortrait) { return {}; }
    // Scrollable pages reserve space after their last item, just like the four tabs.
    const fixedBottom = name === 'sms' || (name === 'inbox' && (page.inbox?.kind === -1 || !!page.inbox?.peer));
    return { top: this.destinationInset(name), bottom: fixedBottom ? this.edges.bottom : 0 };
  }

  private destinationInset(name: string): number {
    return name === 'sms' || name === 'player' ? huiClearance(TITLE_HEIGHT, this.edges.top) : 0;
  }

  private collapsedTitle(name: string, page: NavigationPage): boolean {
    return this.selectingPage !== page.id && !this.fullscreen && !page.timeline?.uid && this.autoTop && this.hiddenDestination === page.id &&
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
        if (name !== 'player') { PageWallpaper() }
        this.destinationContent(name, page)
      }.width('100%').height('100%')
    }.titleBar(this.pageTitle(name, page)).titleMode(HdsNavDestinationTitleMode.MINI)
      .hideBackButton(this.selectingPage === page.id)
      .bindToScrollable(name === 'search' ? [this.searchScroll, this.suggestions] :
        page.timeline?.uid ? [page.scroller, page.creator.uploads, page.creator.activities] : [page.scroller])
      .hideTitleBar(this.fullscreen || this.restoringPortrait || this.collapsedTitle(name, page),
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

  @Builder
  destinationContent(name: string, page: NavigationPage) {
    Stack() {
      if (name === 'search') {
        this.searchPage()
      } else if (name === 'article' || name === 'volume') {
        ArticlePage({ idValue: page.articleId, isVolume: name === 'volume', list: page.scroller,
          topInset: this.titleInset(), bottomInset: this.pageClearance(),
          open: (id: string, collection: boolean) => this.readArticle(id, collection),
          web: () => this.openWeb('https://www.bilibili.com/read/' +
            (name === 'volume' ? 'readlist/rl' : 'cv') + page.articleId) })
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
        SettingsPage({ section: page.section, openSection: (title: string) => {
            const child = new NavigationPage(title);
            child.section = title;
            this.push('settings', child);
          }, scroll: (delta: number, offset: number) => this.destinationScroll(page, delta, offset),
          clearance: this.pageClearance(), systemTop: this.edges.top, uid: this.accounts.current, panel: this.$panel, recent: this.recent,
          list: page.scroller, topInset: this.titleInset(), clearSearch: () => this.discovery.remove('') })
      } else if (name === 'inbox') {
        this.inboxPage(page.inbox!, page)
      } else if (name === 'player') {
        if (this.playerId === page.id && this.pendingPlayerId === page.id && page.target) {
          PlayerLoading({ screenId: screenId(page.id), flying: !!this.coverMotion.image && !!this.coverMotion.coverFor(page.id),
            cover: this.coverMotion.coverFor(page.id),
            measured: (width: number) => this.coverMotion.layout(this.getUIContext(), page.id, width), target: page.target, clicked: page.clicked, ready: (video: VideoInfo) => this.videoReady(page, video) })
        } else if (this.playerId === page.id && page.video) {
          WatchPage({ searchSelection: (term: string) => {
            this.leavePlayer();
            this.push('search', new NavigationPage());
            this.search(term);
          }, portraitTop: this.titleInset(), screenId: screenId(page.id), measured: (width: number) => this.coverMotion.layout(this.getUIContext(), page.id, width),
            cover: this.coverMotion.coverFor(page.id), flying: !!this.coverMotion.image && !!this.coverMotion.coverFor(page.id),
            revealFrame: () => this.coverMotion.reveal(page.id), backFromCaptions: () => this.backFromCaptions(),
            clearance: this.pageClearance(), updates: this.updates, invalidate: () => { this.revision++; },
            page: page, insets: this.edges, fullscreen: $fullscreen, restoringPortrait: $restoringPortrait, panel: this.$panel, video: page.video, active: this.active,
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
  }

  build() {
    Stack() {
      HdsNavigation(this.paths) {
        Stack() {
          PageWallpaper()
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
      if (!this.fullscreen) { FlyingCover({ flightState: this.coverMotion }) }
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
    }.id('lili-motion-root').width('100%').height('100%').padding(this.fullscreen || this.restoringPortrait ? 0 : { left: this.edges.left, right: this.edges.right }).backgroundColor($r('app.color.start'))
      .expandSafeArea([SafeAreaType.SYSTEM], this.extended ? [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM] : [])
  }
}
