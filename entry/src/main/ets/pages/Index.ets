import { window } from '@kit.ArkUI';
import { HdsNavigation, HdsNavDestination, HdsTabs, HdsTabsController, HdsAnimationMode } from '@kit.UIDesignKit';
import { huiAvoidAreas, huiInsetsPx } from '@yostar/harmony-ui';
import { bottomItem, FloatingTabs } from '../ui/NavigationStyle';
import { ScrollNavigation } from '../ui/ScrollNavigation';
import { HuiTheme, HuiSearch } from '@yostar/harmony-ui';
import { IconAction, appearance, materialEnabled } from '../ui/Appearance';
import { Toast } from '@monkey0803/toast-kit';
import { Updates } from '../series/Updates';
import { Season, toVideo } from '../series/Series';
import { pgc } from '../data/Transport';
import { SeriesPage } from '../series/SeriesPage';
import { common } from '@kit.AbilityKit';
import { Discovery } from '../search/Discovery';
import { Hit } from '../search/Lookup';
import { Query } from '../search/Query';
import { SearchFilters, SearchPanel } from '../search/SearchPanel';
import { Inbox } from '../messages/Inbox';
import { Message } from '../messages/Service';
import { MessagePage } from '../messages/MessagePage';
import { DynamicPage } from '../dynamic/DynamicPage';
import { Timeline } from '../dynamic/Timeline';
import { Post } from '../dynamic/Activity';
import { SettingsPage } from '../personal/SettingsPage';
import { PersonalPage } from '../personal/PersonalPage';
import { Recent } from '../personal/Recent';
import { EntryItem } from '../personal/Library';
import { AccountPage } from '../account/AccountPage';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { CHANNELS, Channel, Feed, Load } from '../data/Feed';
import { Part, FeedTab, count, detail, VideoInfo } from '../data/Bili';
import { WatchPage } from '../player/WatchPage';

const TAB_CLEARANCE: number = 72;

interface CatalogOptions { model: Feed; controller: Scroller; home: boolean }
interface FeedOptions { model: Feed }
interface PreviousVideo { video: VideoInfo; cid: number; ms: number }

@Entry
@Component
struct Index {
  @Provide ui: HuiTheme = appearance(false, false);
  @Provide blue: boolean = false;
  @State accounts: Accounts = new Accounts();
  private paths: NavPathStack = new NavPathStack();
  private controller: HdsTabsController = new HdsTabsController();
  private motion: ScrollNavigation = new ScrollNavigation();
  private main?: window.Window;
  @State edges: Padding = {};
  @State bottom: number = 0;
  @State tab: number = 0;
  @State collapsed: boolean = false;
  @State timelineFeed: Timeline = new Timeline('');
  @State inbox: Inbox = new Inbox();
  @State updates: Updates = new Updates();
  @State revision: number = 0;
  @State results: Feed = new Feed();
  private searchScroll: Scroller = new Scroller();
  @State section: string = '';
  @State folder: string = '';
  private recent: Recent = new Recent();
  private resume: number = 0;
  private resumeCid: number = 0;

  @State initialized: boolean = false;
  @State feed: Feed = new Feed();
  @State discovery: Discovery = new Discovery();
  @State draft: string = '';
  @State columns: number = 2;
  @State expanded: boolean = false;
  @State atEnd: boolean = false;
  private tabs: string[] = ['推荐', '热门', '排行榜', '频道'];

  private channels: Scroller = new Scroller();
  private restoring: boolean = false;
  private authTimer: number = -1;
  private restoreTimer: number = -1;
  @State selected: VideoInfo | undefined = undefined;
  @State fullscreen: boolean = false;
  @State panel: string = '';
  @State active: boolean = true;
  @State loadingId: string = '';
  private previousVideos: PreviousVideo[] = [];
  private selection: number = 0;
  private scroller: Scroller = new Scroller();

  private updateEdges = (): void => {
    if (!this.main) { return; }
    try { if (!this.main.getWindowProperties().isLayoutFullScreen) { return; } }
    catch (_) { return; }
    const ui = this.getUIContext();
    const edge = huiInsetsPx(huiAvoidAreas(this.main));
    this.bottom = ui.px2vp(edge.bottom);
    this.edges = { top: ui.px2vp(edge.top), left: ui.px2vp(edge.left), right: ui.px2vp(edge.right) };
  };

  private chrome(hidden: boolean): void {
    if (!hidden) { this.motion.reset(); }
    if (this.collapsed === hidden) { return; }
    this.collapsed = hidden;
    if (hidden) { this.controller.applyHideAnimation(HdsAnimationMode.SCROLL_ANIMATION); }
    else { this.controller.applyShowAnimation(HdsAnimationMode.SCROLL_ANIMATION); }
  }

  private scroll(tab: number, delta: number, offset: number): void {
    if (this.tab !== tab || this.paths.size() || (tab === 0 && (this.restoring || this.expanded || this.feed.refreshing))) { return; }
    const hidden = this.motion.move(delta, offset);
    if (hidden !== this.collapsed) { this.chrome(hidden); }
  }

  private route(): string { return this.paths.getAllPathName().pop() ?? ''; }

  private push(name: string, param?: Object): void {
    this.getUIContext().getFocusController().clearFocus();
    this.chrome(false);
    this.paths.pushPath({ name: name, param: param });
  }

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext();
    if (context) {
      window.getLastWindow(context).then((win: window.Window) => {
        if (this.disposed) { return; }
        this.main = win;
        this.updateEdges();
        win.on('avoidAreaChange', this.updateEdges);
      }).catch(() => { console.warn('Lili window insets unavailable'); });
      this.recent.init(context);
      this.blue = this.recent.blueTheme();
    }
    this.ui = appearance(this.blue, materialEnabled());
    this.accounts.removed = (uid: string) => this.recent.clear(uid);
    this.accounts.changed = () => {
      this.updates.bind(this.accounts.current, this.recent);
      this.discovery.bind(this.recent, this.accounts.current);
      this.inbox.reset();
      this.timelineFeed = new Timeline(this.accounts.current);
      // Keep the active account picker mounted, discard destinations owned by the old identity.
      if (this.route() === 'accounts') {
        const stale: number[] = [];
        for (let i = 0; i < this.paths.size() - 1; i++) { stale.push(i); }
        if (stale.length) { this.paths.removeByIndexes(stale); }
      } else if (this.paths.size()) { this.paths.clear(false); }
      this.results.clearAccount();
      this.results = new Feed();
      this.draft = '';
      this.panel = '';
      this.fullscreen = false;
      this.selected = undefined;
      this.previousVideos = [];
      this.section = '';
      this.folder = '';
      this.feed.clearAccount();
      this.initialized = true;
      this.switchTo(FeedTab.Recommend, 0);
    };
    this.authTimer = setInterval(() => { if (this.active) { this.accounts.resume(); } }, 60000);
    this.accounts.restore();
  }
  private disposed: boolean = false;
  aboutToDisappear(): void {
    this.disposed = true;
    try { this.main?.off('avoidAreaChange', this.updateEdges); } catch (_) { /* Window already closed. */ }
    this.main = undefined;
    clearInterval(this.authTimer);
    this.discovery.close();
    this.accounts.cancel();
    clearTimeout(this.restoreTimer);
  }
  onPageShow(): void {
    const glass = materialEnabled();
    if (this.ui.immersive !== glass) { this.ui = appearance(this.blue, glass); }
    this.active = true;
    this.updates.check();
    if (this.initialized) { this.accounts.resume(); }
  }
  onPageHide(): void {
    this.active = false;
    if (this.accounts.scanning && !this.accounts.busy) { this.accounts.cancel(); }
  }
  private leavePlayer(): void {
    this.selection++;
    this.loadingId = '';
    this.panel = '';
    this.fullscreen = false;
    this.previousVideos = [];
    this.selected = undefined;
    if (this.route() === 'player') { this.paths.pop(false); }
  }

  private openLogin(): void {
    this.accounts.expired = false;
    this.leavePlayer();
    if (this.route() !== 'accounts') { this.push('accounts'); }
  }

  private closeAccounts(): void {
    if (this.accounts.busy) { return; }
    if (this.accounts.scanning || this.accounts.sms) { this.accounts.cancel(); }
    else { this.paths.pop(); }
  }
  private avatar(): string {
    return this.accounts.profiles.find((p: Identity) => p.uid === this.accounts.current)?.avatar ?? '';
  }
  private timeline(uid: string = '', name: string = '', item?: Post): void {
    this.leavePlayer();
    const last = this.route() === 'wall' ? this.paths.getParamByIndex(this.paths.size() - 1) as Timeline : undefined;
    if (last && ((uid && last.uid === uid) || (item && last.current?.id === item.id))) { return; }
    this.push('wall', new Timeline(this.accounts.current, uid, name, item));
  }

  onBackPress(): boolean {
    const name = this.route();
    if (name === 'accounts') { this.closeAccounts(); return true; }
    if (this.panel) { this.panel = ''; return true; }
    if (this.fullscreen) { this.fullscreen = false; return true; }
    if (this.loadingId) { this.selection++; this.loadingId = ''; return true; }
    if (name === 'player') {
      const previous = this.previousVideos.pop();
      this.resume = previous?.ms ?? 0;
      this.resumeCid = previous?.cid ?? 0;
      this.selected = previous?.video;
      if (previous) { return true; }
    }
    if (name === 'inbox') {
      if (this.inbox.back()) { return true; }
      this.inbox.reset();
    }
    if (name === 'search' && this.discovery.visible) {
      this.getUIContext().getFocusController().clearFocus();
      this.discovery.close();
      this.draft = this.results.query;
      if (this.results.query) { return true; }
    }
    if (name === 'search') {
      this.results.clearAccount();
      this.results = new Feed();
      this.draft = '';
    }
    if (name) { this.paths.pop(); return true; }
    if (this.tab === 3 && this.folder) { this.folder = ''; return true; }
    if (this.tab === 3 && this.section) { this.section = ''; return true; }
    if (this.tab === 0 && this.expanded) { this.expanded = false; return true; }
    if (this.collapsed) { this.chrome(false); return true; }
    if (this.tab !== 0) { this.tab = 0; return true; }
    return false;
  }

  private switchTo(section: FeedTab, channel: number = this.feed.channel): void {
    this.chrome(false);
    this.expanded = false;
    this.atEnd = false;
    this.selection++;
    this.loadingId = '';
    this.restoring = true;
    const offset = this.feed.select(section, channel, '', this.scroller.currentOffset()?.yOffset ?? 0);
    clearTimeout(this.restoreTimer);
    this.restoreTimer = setTimeout(() => {
      this.scroller.scrollTo({ xOffset: 0, yOffset: offset, animation: false });
      if (this.feed.section === FeedTab.Channel) {
        this.channels.scrollToIndex(this.feed.channel, false, ScrollAlign.CENTER);
      }
      this.restoring = false;
    }, 32);
  }

  private discover(text: string): void {
    if (this.loadingId) {
      this.selection++;
      this.loadingId = '';
    }
    this.discovery.input(text);
  }

  private search(value: string, filters: Query = new Query()): void {
    const keyword = value.trim();
    if (!keyword) { this.discover(''); return; }
    this.getUIContext().getFocusController().clearFocus();
    if (this.discovery.visible) { this.discovery.remember(keyword); }
    this.discovery.close();
    this.draft = keyword;
    this.results.select(FeedTab.Search, 0, keyword, 0, filters);
    this.searchScroll.scrollEdge(Edge.Top);
  }

  private openSeries(id: number): void {
    this.selection++;
    this.loadingId = '';
    this.push('season', id);
  }

  private async openHit(hit: Hit): Promise<void> {
    if (hit.season) { this.openSeries(Number(hit.id)); return; }
    if (!hit.link) { this.timeline(hit.id, hit.title); return; }
    try {
      const host = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await host.openLink(hit.link);
    } catch (_) {
      Toast.showIn(this.getUIContext(), '未找到可打开该页面的应用');
    }
  }

  @Builder
  hitCard(hit: Hit) {
    Row({ space: 12 }) {
      Image(hit.image).width(hit.link || hit.season ? 104 : 68).height(68).borderRadius(hit.link || hit.season ? 9 : 34)
        .objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle'))
      Column({ space: 7 }) {
        Text(hit.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(hit.subtitle).fontSize(13).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph(hit.link ? $r('sys.symbol.link') : $r('sys.symbol.chevron_right')).fontSize(16).fontColor([this.ui.accent])
    }.width('100%').padding({ top: 4, bottom: 4 }).onClick(() => this.openHit(hit))
  }

  private refresh(): void {
    this.atEnd = false;
    this.scroller.scrollEdge(Edge.Top);
    this.feed.load(Load.Refresh);
  }

  private next(model: Feed): void {
    if (!this.restoring && !this.selected && !model.error && model.size && model.more && !model.busy) {
      model.load(Load.More);
    }
  }

  private play(info: VideoInfo): void {
    this.selected = info;
    if (this.route() !== 'player') { this.push('player'); }
  }

  private async open(bvid: string, cid: number = 0, progress: number = 0, seasonId: number = 0, previous?: PreviousVideo): Promise<void> {
    const id = ++this.selection;
    this.loadingId = bvid;
    try {
      const info = seasonId ? toVideo(await pgc<Season>('view/web/season?season_id=' + seasonId)) : await detail(bvid);
      if (seasonId && !info.parts.some((p: Part) => 'ep' + p.epId === bvid && p.cid === cid)) {
        throw new Error('该剧集已不可用');
      }
      if (id !== this.selection) { return; }
      console.info('Lili detail ' + info.bvid + ' cid=' + info.cid);
      this.resume = Math.max(0, progress) * 1000;
      this.resumeCid = cid;
      if (previous) { this.previousVideos.push(previous); }
      else { this.previousVideos = []; }
      this.play(info);
    } catch (err) {
      if (id === this.selection) {
        Toast.showIn(this.getUIContext(), '视频详情加载失败，请重试');
      }
    } finally { if (id === this.selection) { this.loadingId = ''; } }
  }

  @Builder
  card(v: VideoInfo, index: number, ranking: boolean) {
    Column({ space: 7 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(v.pic + '@640w_360h_1c.webp').width('100%').aspectRatio(16 / 9)
          .objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle'))
        Text(v.duration).fontSize(11).fontColor(Color.White).fontWeight(FontWeight.Medium)
          .backgroundColor('#AA11131C').padding({ left: 5, right: 5, top: 2, bottom: 2 }).borderRadius(5).margin(6)
        if (ranking) {
          Row() {
            Text(String(index + 1)).fontSize(14).fontWeight(FontWeight.Bold).fontColor(Color.White)
              .backgroundColor(index < 3 ? this.ui.fill : '#C52C3144').borderRadius(7).padding({ left: 8, right: 8, top: 3, bottom: 3 })
          }.position({ x: 6, y: 6 })
        }
        if (this.loadingId === v.bvid) {
          LoadingProgress().color(Color.White).width(30).height(30).align(Alignment.Center)
        }
      }.borderRadius(12).clip(true)
      Text(v.title).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium).fontSize(14).lineHeight(20)
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').height(40).align(Alignment.TopStart)
      Row({ space: 4 }) {
        Text(v.author).fontSize(11).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        SymbolGlyph($r('sys.symbol.play_fill')).fontSize(10).fontColor([$r('app.color.secondary')])
        Text(count(v.views)).fontSize(11).fontColor($r('app.color.secondary'))
      }.width('100%')
    }.alignItems(HorizontalAlign.Start).onClick(() => this.open(v.bvid))
  }

  @Builder
  navigation() {
    Row() {
      ForEach(this.tabs, (name: string, index: number) => {
        Column({ space: 5 }) {
          Text(name).fontSize(this.feed.section === index ? 20 : 16)
            .fontWeight(this.feed.section === index ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.feed.section === index ? $r('app.color.ink') : $r('app.color.secondary')).height(26)
          Row().width(20).height(3).borderRadius(2).backgroundColor(this.feed.section === index ? this.ui.accent : Color.Transparent)
        }.height(44).justifyContent(FlexAlign.Center).layoutWeight(1)
          .onClick(() => {
            if (this.feed.section === index) { this.refresh(); }
            else { this.switchTo(index); }
          })
      })
    }.width('100%')
    if (this.feed.section === FeedTab.Channel) {
      Row({ space: 8 }) {
        if (this.expanded) {
          Text('全部频道').fontWeight(FontWeight.Medium).fontSize(15).fontColor($r('app.color.ink')).layoutWeight(1)
        } else {
          List({ space: 8, initialIndex: this.feed.channel, scroller: this.channels }) {
            ForEach(CHANNELS, (item: Channel, index: number) => {
              ListItem() {
                Text(item.name).fontSize(14).fontWeight(FontWeight.Medium).height(32)
                  .padding({ left: 14, right: 14 }).borderRadius(16)
                  .fontColor(this.feed.channel === index ? this.ui.accent : $r('app.color.ink'))
                  .backgroundColor(this.feed.channel === index ? this.ui.tint : $r('app.color.subtle'))
                  .onClick(() => this.switchTo(FeedTab.Channel, index))
              }
            })
          }.layoutWeight(1).height(40).listDirection(Axis.Horizontal).scrollBar(BarState.Off)
        }
        IconAction({ label: this.expanded ? '收起频道' : '全部频道',
          symbol: this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'),
          run: () => { this.expanded = !this.expanded; } })
      }.width('100%')
      if (this.expanded) {
        GridRow({ columns: 5, gutter: 6 }) {
          ForEach(CHANNELS, (item: Channel, index: number) => {
            GridCol() {
              Text(item.name).width('100%').height(34).textAlign(TextAlign.Center).fontSize(14)
                .fontColor(this.feed.channel === index ? this.ui.accent : $r('app.color.ink')).backgroundColor($r('app.color.subtle')).borderRadius(9)
                .onClick(() => this.switchTo(FeedTab.Channel, index))
            }
          })
        }.padding({ top: 6, bottom: 8 })
      }
    }
    if (this.feed.section === FeedTab.Ranking || this.feed.section === FeedTab.Channel || this.feed.fallback) {
      Row() {
        Text(this.feed.fallback ? '推荐暂不可用，正在展示热门视频' :
          (this.feed.section === FeedTab.Ranking ? '全站榜' : CHANNELS[this.feed.channel].name + '分区榜'))
          .fontSize(13).fontColor($r('app.color.secondary'))
        Blank()
        if (this.feed.size > 0) {
          Text('共 ' + this.feed.size + ' 条').fontColor($r('app.color.secondary')).fontSize(12)
        }
      }.width('100%').height(28)
    }
  }

  @Builder
  catalog($$: CatalogOptions) {
    Refresh({ refreshing: $$.model.refreshing }) {
      Grid($$.controller) {
        if ($$.model.filters.kind) {
          ForEach($$.model.hits, (hit: Hit) => {
            GridItem() { this.hitCard(hit) }
          }, (hit: Hit) => JSON.stringify(hit))
        } else {
          LazyForEach($$.model.source, (v: VideoInfo, index: number) => {
            GridItem() { this.card(v, index, $$.model.section === FeedTab.Ranking) }
          }, (v: VideoInfo) => $$.model.source.key(v))
        }
      }.columnsTemplate($$.model.filters.kind ? '1fr' : '1fr '.repeat(this.columns).trim()).rowsGap(20).columnsGap(12)
        .width('100%').height('100%').cachedCount(2).scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .contentEndOffset($$.home ? this.bottom + TAB_CLEARANCE : 12)
        .onDidScroll((delta: number, state: ScrollState) => {
          if ($$.home && state !== ScrollState.Idle) { this.scroll(0, delta, $$.controller.currentOffset()?.yOffset ?? 0); }
        })
        .onReachStart(() => { if ($$.home && this.tab === 0) { this.chrome(false); } })
        .onScrollIndex((_first: number, last: number) => {
          if ($$.home && last < $$.model.size - 1) { this.atEnd = false; }
          if (last >= $$.model.size - this.columns * 2) { this.next($$.model); }
        })
        .onReachEnd(() => {
          if ($$.home) { this.atEnd = $$.model.size > 0; }
          this.next($$.model);
        })
        .onAreaChange((_old: Area, area: Area) => {
          this.columns = Math.min(6, Math.max(2, Math.floor(Number(area.width) / 180)));
        })
    }.width('100%').layoutWeight(1).margin({ top: 10 }).onRefreshing(() => $$.model.load(Load.Refresh))
    if ($$.model.error) {
      Row({ space: 10 }) {
        Text($$.model.error).fontColor($r('app.color.secondary')).fontSize(13)
        IconAction({ label: '重试', symbol: $r('sys.symbol.arrow_clockwise'), run: () => $$.model.retry() })
      }.height(46).margin({ bottom: $$.home && !this.collapsed ? this.bottom + TAB_CLEARANCE : 0 })
    } else if ($$.model.busy && !$$.model.refreshing && $$.model.size > 0) {
      LoadingProgress().height(28).width(28).color(this.ui.accent)
    } else if ($$.home && this.atEnd && !$$.model.more && $$.model.size > 0) {
      IconAction({ label: '回到顶部', symbol: $r('sys.symbol.arrow_up'), run: (): void => { $$.controller.scrollEdge(Edge.Top); } })
        .margin({ bottom: this.collapsed ? this.bottom : this.bottom + TAB_CLEARANCE })
    }
  }

  @Builder
  empty($$: FeedOptions) {
    if (!$$.model.size && !$$.model.error && !$$.model.refreshing) {
      if (!this.initialized || $$.model.busy) {
        LoadingProgress().width(38).height(38).color(this.ui.accent).hitTestBehavior(HitTestMode.None)
      } else {
        Text($$.model.query ? '没有找到相关结果' : '暂无视频，下拉刷新').fontSize(14).fontColor($r('app.color.secondary'))
          .hitTestBehavior(HitTestMode.None)
      }
    }
  }

  @Builder
  home() {
    Stack() {
      Column() {
        Column() {
          Row({ space: 10 }) {
            Stack() {
              if (this.accounts.current) {
                Image(this.avatar()).width(36).height(36).borderRadius(18).backgroundColor(this.ui.tint)
              } else {
                IconAction({ label: '账号管理', symbol: $r('sys.symbol.person'), run: () => this.openLogin() })
              }
            }.accessibilityText('账号管理').onClick(() => { if (this.accounts.current) { this.openLogin(); } })
            Text('Lili').fontSize(26).fontStyle(FontStyle.Italic).fontWeight(FontWeight.Bolder).fontColor(this.ui.accent)
              .onClick(() => this.switchTo(FeedTab.Recommend))
            Row({ space: 8 }) {
              SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(18).fontColor([this.ui.accent])
              Text('搜索视频、用户').fontSize(15).fontColor($r('app.color.secondary'))
            }.layoutWeight(1).height(40).borderRadius(20).padding({ left: 14 }).backgroundColor($r('app.color.subtle'))
              .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
              .onClick(() => { this.discover(''); this.push('search'); })
          }.width('100%').padding({ top: 6, bottom: 6 })
          this.navigation()
        }.height(this.collapsed ? 0 : 'auto').clip(true).animation({ duration: 180, curve: Curve.EaseOut })
        this.catalog({ model: this.feed, controller: this.scroller, home: true })
      }.padding({ left: 16, right: 16 }).height('100%').width('100%')
      this.empty({ model: this.feed })
    }.width('100%').height('100%')
  }

  @Builder
  searchPage() {
    Column() {
      Row({ space: 8 }) {
        IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), run: () => { this.onBackPress(); } })
        HuiSearch({ theme: this.ui, inputId: 'query', limit: 100, text: this.draft, placeholder: '搜索视频、用户',
          useImmersiveMaterial: this.ui.immersive, onSearchFocus: () => this.discover(this.draft),
          onChange: (s: string) => {
            if (s !== this.draft) { this.draft = s; this.discover(s); }
          }, onSubmit: (s: string) => this.search(s) }).layoutWeight(1)
        if (this.discovery.visible && this.draft.trim()) {
          IconAction({ label: '搜索', symbol: $r('sys.symbol.magnifyingglass'), run: () => this.search(this.draft) })
        } else if (this.results.filters.order || this.results.filters.limit || this.results.filters.region) {
          IconAction({ label: '重置', symbol: $r('sys.symbol.arrow_counterclockwise'),
            run: () => this.search(this.results.query, new Query(this.results.filters.kind)) })
        }
      }.width('100%').padding({ top: 8, bottom: 8 })
      Stack() {
        Column() {
          SearchFilters({ feed: this.results, apply: (q: Query) => this.search(this.results.query, q) })
          this.catalog({ model: this.results, controller: this.searchScroll, home: false })
        }.width('100%').height('100%').visibility(this.discovery.visible ? Visibility.Hidden : Visibility.Visible)
        if (this.discovery.visible) {
          SearchPanel({ model: this.discovery, text: this.draft, submit: (term: string) => this.search(term) })
        } else {
          this.empty({ model: this.results })
        }
      }.width('100%').layoutWeight(1)
    }.padding({ left: 16, right: 16 }).height('100%').width('100%')
  }

  @Builder
  wall(model: Timeline, root: boolean) {
    DynamicPage({ model: model, collapsed: root && this.collapsed, clearance: root ? this.bottom + TAB_CLEARANCE : 0,
      scroll: (delta: number, offset: number) => { if (root) { this.scroll(2, delta, offset); } },
      back: () => { this.onBackPress(); }, login: () => this.openLogin(), play: (id: string) => this.open(id),
      author: (uid: string, name: string) => this.timeline(uid, name),
      open: (item: Post) => this.timeline('', '', item)
    })
  }

  @Builder
  seriesPage(id: number) {
    SeriesPage({ updates: this.updates, recent: this.recent, watching: !!this.selected, seasonId: id,
      uid: this.accounts.current, choose: (value: number) => this.openSeries(value),
      revision: this.revision, invalidate: () => { this.revision++; },
      collapsed: !id && this.collapsed, clearance: id ? 0 : this.bottom + TAB_CLEARANCE,
      scroll: (delta: number, offset: number) => this.scroll(1, delta, offset),
      back: () => { this.onBackPress(); }, login: () => this.openLogin(),
      play: (video: VideoInfo, cid: number) => {
        this.resume = 0;
        this.resumeCid = cid;
        this.play(video);
      }
    })
  }

  @Builder
  tabsView() {
    HdsTabs({ index: this.tab, controller: this.controller }) {
      TabContent() { this.home() }.tabBar(bottomItem($r('sys.symbol.house'), '首页', this.ui.accent))
      TabContent() { this.seriesPage(0) }
        .tabBar(bottomItem($r('sys.symbol.play_fill'), this.updates.pending.length ? '番剧 •' : '番剧', this.ui.accent))
      TabContent() {
        Column() {
          ForEach([this.timelineFeed], (wall: Timeline) => {
            this.wall(wall, true)
          }, (wall: Timeline) => wall.key)
        }.width('100%').height('100%')
      }.tabBar(bottomItem($r('sys.symbol.message'), '动态', this.ui.accent))
      TabContent() {
        Column() {
          PersonalPage({ accounts: this.accounts, section: $section, folder: $folder, recent: this.recent,
            watching: !!this.selected, back: () => { this.onBackPress(); },
            messages: () => { this.inbox.reset(this.accounts.current); this.push('inbox'); },
            settings: () => this.push('settings'), manage: () => this.openLogin(),
            play: (v: EntryItem) => this.open(v.id, v.cid, v.progress, v.seasonId),
            author: (uid: string, name: string) => this.timeline(uid, name)
          })
        }.padding({ bottom: this.bottom + TAB_CLEARANCE }).height('100%').width('100%')
      }.tabBar(bottomItem($r('sys.symbol.person'), '我的', this.ui.accent))
    }
    .barPosition(BarPosition.End).barOverlap(true).scrollable(false).barHeight(48)
    .attributeModifier(new FloatingTabs(this.bottom, this.ui.immersive))
    .onChange((index: number) => {
      this.selection++;
      this.loadingId = '';
      this.chrome(false);
      this.tab = index;
    })
    .width('100%').height('100%')
  }

  @Builder
  destination(name: string, param: Object) {
    HdsNavDestination() {
      Stack() {
        if (name === 'search') {
          this.searchPage()
        } else if (name === 'season') {
          this.seriesPage(param as number)
        } else if (name === 'wall') {
          this.wall(param as Timeline, false)
        } else if (name === 'accounts') {
          AccountPage({ accounts: this.accounts, close: () => this.closeAccounts() })
        } else if (name === 'settings') {
          SettingsPage({ uid: this.accounts.current, panel: $panel, recent: this.recent,
            back: () => { this.onBackPress(); }, clearSearch: () => this.discovery.remove('') })
        } else if (name === 'inbox') {
          MessagePage({ model: this.inbox, back: () => { this.onBackPress(); },
            login: () => { this.openLogin(); },
            play: (id: string) => this.open(id),
            author: (uid: string, name: string) => this.timeline(uid, name),
            post: (item: Message) => {
              const post = new Post();
              post.id = item.dynamic;
              post.text = item.quote || item.text;
              post.name = '消息摘要';
              this.timeline('', '', post);
            }
          })
        } else if (name === 'player') {
          ForEach(this.selected ? [this.selected] : [], (current: VideoInfo) => {
            WatchPage({ fullscreen: $fullscreen, panel: $panel, video: current, active: this.active,
              navigate: (id: string, cid: number, fromCid: number, ms: number) => {
                this.open(id, cid, 0, 0, { video: current, cid: fromCid, ms: ms });
              },
              uid: this.accounts.current, resume: this.resume, resumeCid: this.resumeCid, recent: this.recent,
              author: (uid: string, name: string) => this.timeline(uid, name),
              close: () => { this.onBackPress(); },
              login: () => this.openLogin() })
          }, (v: VideoInfo) => v.bvid + ':' + v.seasonId)
        }
      }.width('100%').height('100%').padding({ bottom: this.fullscreen ? 0 : this.bottom })
    }.hideTitleBar(true).backgroundColor($r('app.color.start'))
      .onShown(() => {
        if (name === 'search' && this.discovery.visible) { this.getUIContext().getFocusController().requestFocus('query'); }
      })
      .onBackPressed((): boolean => { return this.onBackPress(); })
  }

  build() {
    Stack() {
      HdsNavigation(this.paths) {
        this.tabsView()
      }.navDestination(this.destination).mode(NavigationMode.Stack).hideTitleBar(true)
        .width('100%').height('100%').enabled(this.initialized).backgroundColor($r('app.color.start'))
      if (this.accounts.expired && this.route() !== 'accounts') {
        Row({ space: 8 }) {
          Text('登录已失效').fontColor(Color.White).fontSize(15).layoutWeight(1)
          Button('重新登录').backgroundColor(this.ui.fill).height(36).fontSize(14).onClick(() => this.openLogin())
          Text('稍后').fontColor(Color.White).height(40).onClick(() => { this.accounts.expired = false; })
        }.padding(12).width('94%').borderRadius(16).backgroundColor('#30313D')
          .position({ x: '3%', y: 12 })
      }
      if (this.loadingId) {
        Column() {
          LoadingProgress().width(38).height(38).color(Color.White)
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#44191D2A')
          .hitTestBehavior(HitTestMode.Block)
      }
    }.width('100%').height('100%').padding(this.fullscreen ? 0 : this.edges).backgroundColor($r('app.color.start'))
  }
}
