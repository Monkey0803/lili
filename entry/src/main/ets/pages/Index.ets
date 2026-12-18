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
import { SettingsPage, SETTINGS } from '../personal/SettingsPage';
import { PersonalPage } from '../personal/PersonalPage';
import { Recent } from '../personal/Recent';
import { EntryItem } from '../personal/Library';
import { AccountPage } from '../account/AccountPage';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { CHANNELS, Channel, Feed, Load } from '../data/Feed';
import { Part, FeedTab, count, detail, VideoInfo } from '../data/Bili';
import { WatchPage } from '../player/WatchPage';

interface PreviousVideo { video: VideoInfo; cid: number; ms: number }

@Entry
@Component
struct Index {
  @Provide ui: HuiTheme = appearance(false, false);
  @Provide blue: boolean = false;
  @State accounts: Accounts = new Accounts();
  @State walls: Timeline[] = [];
  @State inbox: Inbox = new Inbox();
  @State showInbox: boolean = false;
  @State updates: Updates = new Updates();
  @State series: boolean = false;
  @State seasonId: number = 0;
  private fromSearch: boolean = false;
  @State mine: boolean = false;
  @State section: string = '';
  @State folder: string = '';
  private recent: Recent = new Recent();
  private resume: number = 0;
  private resumeCid: number = 0;
  @State showAccounts: boolean = false;
  @State initialized: boolean = false;
  @State feed: Feed = new Feed();
  @State discovery: Discovery = new Discovery();
  @State draft: string = '';
  @State columns: number = 2;
  @State expanded: boolean = false;
  @State atEnd: boolean = false;
  private tabs: string[] = ['推荐', '热门', '排行榜', '频道'];
  private previous: FeedTab = FeedTab.Recommend;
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

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext();
    if (context) {
      this.recent.init(context);
      this.blue = this.recent.blueTheme();
    }
    this.ui = appearance(this.blue, materialEnabled());
    this.accounts.removed = (uid: string) => this.recent.clear(uid);
    this.accounts.changed = () => {
      this.updates.bind(this.accounts.current, this.recent);
      this.discovery.bind(this.recent, this.accounts.current);
      this.inbox.reset(this.showInbox ? this.accounts.current : '');
      const feedOpen = this.walls.length > 0 && !this.walls[0].uid && !this.walls[0].current;
      this.walls = feedOpen ? [new Timeline(this.accounts.current)] : [];
      this.section = '';
      this.folder = '';
      this.feed.clearAccount();
      this.initialized = true;
      this.previous = FeedTab.Recommend;
      this.switchTo(FeedTab.Recommend, 0);
    };
    this.authTimer = setInterval(() => { if (this.active) { this.accounts.resume(); } }, 60000);
    this.accounts.restore();
  }
  aboutToDisappear(): void {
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
  private openLogin(): void {
    this.accounts.expired = false;
    this.selection++;
    this.loadingId = '';
    this.panel = '';
    this.fullscreen = false;
    this.previousVideos = [];
    this.selected = undefined;
    this.showAccounts = true;
  }
  private closeAccounts(): void {
    if (this.accounts.busy) { return; }
    if (this.accounts.scanning || this.accounts.sms) { this.accounts.cancel(); }
    else { this.showAccounts = false; }
  }
  private avatar(): string {
    return this.accounts.profiles.find((p: Identity) => p.uid === this.accounts.current)?.avatar ?? '';
  }
  private timeline(uid: string = '', name: string = '', item?: Post): void {
    this.getUIContext().getFocusController().clearFocus();
    this.selection++;
    this.loadingId = '';
    this.previousVideos = [];
    this.selected = undefined;
    const last = this.walls[this.walls.length - 1];
    if (last && ((uid && last.uid === uid) || (item && last.current?.id === item.id))) { return; }
    this.walls = this.walls.concat([new Timeline(this.accounts.current, uid, name, item)]);
  }
  onBackPress(): boolean {
    if (this.showAccounts) { this.closeAccounts(); return true; }
    if (this.panel) { this.panel = ''; return true; }
    if (this.fullscreen) { this.fullscreen = false; return true; }
    if (this.selected || this.loadingId) {
      this.selection++;
      if (this.loadingId) { this.loadingId = ''; return true; }
      const previous = this.previousVideos.pop();
      this.resume = previous?.ms ?? 0;
      this.resumeCid = previous?.cid ?? 0;
      this.selected = previous?.video;
      return true;
    }
    if (this.series) {
      if (!this.fromSearch && this.seasonId) { this.seasonId = 0; }
      else { this.series = false; this.seasonId = 0; }
      return true;
    }
    if (this.walls.length) { this.walls = this.walls.slice(0, -1); return true; }
    if (this.showInbox) {
      if (!this.inbox.back()) {
        this.showInbox = false;
        this.inbox.reset();
      }
      return true;
    }
    if (this.mine) {
      if (this.folder) { this.folder = ''; }
      else if (this.section) { this.section = ''; }
      else { this.mine = false; }
      return true;
    }
    if (this.discovery.visible) { this.cancelSearch(); return true; }
    if (this.expanded) { this.expanded = false; return true; }
    if (this.feed.section === FeedTab.Search) { this.switchTo(this.previous); return true; }
    return false;
  }

  private switchTo(section: FeedTab, channel: number = this.feed.channel, keyword: string = '', filters: Query = new Query()): void {
    if (this.discovery.visible) { this.getUIContext().getFocusController().clearFocus(); }
    this.discovery.close();
    if (this.feed.section !== FeedTab.Search) { this.previous = this.feed.section; }
    this.draft = keyword;
    this.expanded = false;
    this.atEnd = false;
    this.selection++;
    this.loadingId = '';
    this.restoring = true;
    const offset = this.feed.select(section, channel, keyword, this.scroller.currentOffset()?.yOffset ?? 0, filters);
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

  private cancelSearch(): void {
    this.getUIContext().getFocusController().clearFocus();
    this.draft = this.feed.query;
    this.discovery.close();
  }

  private search(value: string): void {
    const keyword = value.trim();
    if (!keyword) { this.discover(''); return; }
    this.getUIContext().getFocusController().clearFocus();
    this.discovery.remember(keyword);
    this.switchTo(FeedTab.Search, this.feed.channel, keyword);
  }

  private openSeries(id: number = 0): void {
    this.selection++;
    this.loadingId = '';
    this.fromSearch = !!id;
    this.seasonId = id;
    this.series = true;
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

  private next(): void {
    if (!this.discovery.visible && !this.restoring && !this.selected && !this.feed.error && this.feed.size && this.feed.more && !this.feed.busy) {
      this.feed.load(Load.More);
    }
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
      this.selected = info;
    } catch (err) {
      if (id === this.selection) {
        Toast.showIn(this.getUIContext(), '视频详情加载失败，请重试');
      }
    } finally { if (id === this.selection) { this.loadingId = ''; } }
  }

  @Builder
  card(v: VideoInfo, index: number) {
    Column({ space: 7 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(v.pic + '@640w_360h_1c.webp').width('100%').aspectRatio(16 / 9)
          .objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle'))
        Text(v.duration).fontSize(11).fontColor(Color.White).fontWeight(FontWeight.Medium)
          .backgroundColor('#AA11131C').padding({ left: 5, right: 5, top: 2, bottom: 2 }).borderRadius(5).margin(6)
        if (this.feed.section === FeedTab.Ranking) {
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
    if (this.feed.section === FeedTab.Search) {
      Row() {
        Text('搜索结果').fontSize(21).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
        Blank()
        if (this.feed.filters.order || this.feed.filters.limit || this.feed.filters.region) {
          Text('重置').height(42).fontSize(14).fontColor(this.ui.accent).margin({ right: 14 })
            .onClick(() => this.switchTo(FeedTab.Search, this.feed.channel, this.feed.query, new Query(this.feed.filters.kind)))
        }
        IconAction({ label: '返回' + this.tabs[this.previous], symbol: $r('sys.symbol.chevron_left'), run: () => this.switchTo(this.previous) })
      }.width('100%').height(44)
      SearchFilters({ feed: this.feed,
        apply: (q: Query) => this.switchTo(FeedTab.Search, this.feed.channel, this.feed.query, q) })
    } else {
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
        Text(this.updates.pending.length ? '番剧 •' : '番剧').fontSize(16).height(44).fontColor(this.updates.pending.length ? this.ui.accent : $r('app.color.secondary')).textAlign(TextAlign.Center)
          .layoutWeight(1).onClick(() => this.openSeries())
        Text('动态').fontSize(16).height(44).fontColor($r('app.color.secondary')).textAlign(TextAlign.Center)
          .layoutWeight(1).onClick(() => this.timeline())
      }.width('100%')
    }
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
  catalog() {
    Refresh({ refreshing: this.feed.refreshing }) {
      Grid(this.scroller) {
        if (this.feed.filters.kind) {
          ForEach(this.feed.hits, (hit: Hit) => {
            GridItem() { this.hitCard(hit) }
          }, (hit: Hit) => JSON.stringify(hit))
        } else {
          LazyForEach(this.feed.source, (v: VideoInfo, index: number) => {
            GridItem() { this.card(v, index) }
          }, (v: VideoInfo) => this.feed.source.key(v))
        }
      }.columnsTemplate(this.feed.filters.kind ? '1fr' : '1fr '.repeat(this.columns).trim()).rowsGap(20).columnsGap(12)
        .width('100%').height('100%').cachedCount(2).scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .onScrollIndex((_first: number, last: number) => {
          if (last < this.feed.size - 1) { this.atEnd = false; }
          if (last >= this.feed.size - this.columns * 2) { this.next(); }
        })
        .onReachEnd(() => {
          this.atEnd = this.feed.size > 0;
          this.next();
        })
        .onAreaChange((_old: Area, area: Area) => {
          this.columns = Math.min(6, Math.max(2, Math.floor(Number(area.width) / 180)));
        })
    }.width('100%').layoutWeight(1).margin({ top: 10 }).onRefreshing(() => this.feed.load(Load.Refresh))
    if (this.feed.error) {
      Row({ space: 10 }) {
        Text(this.feed.error).fontColor($r('app.color.secondary')).fontSize(13)
        IconAction({ label: '重试', symbol: $r('sys.symbol.arrow_clockwise'), run: () => this.feed.retry() })
      }.height(46)
    } else if (this.feed.busy && !this.feed.refreshing && this.feed.size > 0) {
      LoadingProgress().height(28).width(28).color(this.ui.accent)
    } else if (this.atEnd && !this.feed.more && this.feed.size > 0) {
      IconAction({ label: '回到顶部', symbol: $r('sys.symbol.arrow_up'), run: (): void => { this.scroller.scrollEdge(Edge.Top); } })
    }
  }

  build() {
    Stack() {
      Column() {
        Row({ space: 10 }) {
          Stack() {
            if (this.accounts.current) {
              Image(this.avatar()).width(36).height(36).borderRadius(18).backgroundColor(this.ui.tint)
            } else {
              Text(this.accounts.profiles.length ? '账号' : '登录').fontSize(13).fontWeight(FontWeight.Medium)
                .fontColor(this.ui.accent).backgroundColor(this.ui.tint).width(38).height(38).borderRadius(19).textAlign(TextAlign.Center)
            }
          }.accessibilityText('账号管理').onClick(() => {
            this.selection++;
            this.loadingId = '';
            this.cancelSearch();
            this.showAccounts = true;
          })
          Text('Lili').fontSize(26).fontStyle(FontStyle.Italic).fontWeight(FontWeight.Bolder).fontColor(this.ui.accent)
            .onClick(() => this.switchTo(FeedTab.Recommend))
          HuiSearch({ theme: this.ui, limit: 100, text: this.draft, placeholder: '搜索视频、用户',
            useImmersiveMaterial: this.ui.immersive, onSearchFocus: () => this.discover(this.draft),
            onChange: (s: string) => {
              if (s !== this.draft) { this.draft = s; this.discover(s); }
            }, onSubmit: (s: string) => this.search(s) }).layoutWeight(1)
          if (this.discovery.visible) {
            if (this.draft.trim()) {
              IconAction({ label: '搜索', symbol: $r('sys.symbol.magnifyingglass'), run: () => this.search(this.draft) })
            }
            IconAction({ label: '取消', symbol: $r('sys.symbol.xmark'), run: () => this.cancelSearch() })
          } else {
            IconAction({ label: '我的', symbol: $r('sys.symbol.person'), run: () => {
              this.getUIContext().getFocusController().clearFocus();
              this.selection++;
              this.loadingId = '';
              this.mine = true;
            } })
          }
        }.width('100%').padding({ top: 8, bottom: 8 })
        Stack() {
          Column() {
            this.navigation()
            this.catalog()
          }.width('100%').height('100%').visibility(this.discovery.visible ? Visibility.Hidden : Visibility.Visible)
          if (this.discovery.visible) {
            SearchPanel({ model: this.discovery, text: this.draft, submit: (term: string) => this.search(term) })
          }
        }.width('100%').layoutWeight(1)
      }.padding({ left: 16, right: 16 }).height('100%').width('100%')
        .enabled(this.initialized)
        .visibility(this.series || this.selected || this.showAccounts || this.mine || this.walls.length ? Visibility.Hidden : Visibility.Visible)
      if (!this.discovery.visible && !this.walls.length && !this.mine && !this.showAccounts && !this.selected && !this.feed.size && !this.feed.error && !this.feed.refreshing) {
        if (!this.initialized || this.feed.busy) {
          LoadingProgress().width(38).height(38).color(this.ui.accent).hitTestBehavior(HitTestMode.None)
        } else {
          Text(this.feed.query ? '没有找到相关结果' : '暂无视频，下拉刷新').fontSize(14).fontColor($r('app.color.secondary'))
            .hitTestBehavior(HitTestMode.None)
        }
      }
      if (this.mine && !this.showAccounts && this.section === SETTINGS) {
        SettingsPage({ uid: this.accounts.current, panel: $panel, recent: this.recent,
          back: () => { this.onBackPress(); }, clearSearch: () => this.discovery.remove('') })
      } else if (this.mine && !this.showAccounts) {
        PersonalPage({ accounts: this.accounts, section: $section, folder: $folder, recent: this.recent,
          watching: !!this.selected, back: () => { this.onBackPress(); },
          messages: () => { this.showInbox = true; this.inbox.reset(this.accounts.current); },
          manage: () => { this.section = ''; this.folder = ''; this.showAccounts = true; },
          play: (v: EntryItem) => this.open(v.id, v.cid, v.progress, v.seasonId),
          author: (uid: string, name: string) => this.timeline(uid, name)
        }).visibility(this.selected || this.walls.length || this.showInbox ? Visibility.Hidden : Visibility.Visible)
      }
      if (this.showInbox) {
        MessagePage({ model: this.inbox, back: () => { this.onBackPress(); },
          login: () => { this.showAccounts = true; },
          play: (id: string) => this.open(id),
          author: (uid: string, name: string) => this.timeline(uid, name),
          post: (item: Message) => {
            const post = new Post();
            post.id = item.dynamic;
            post.text = item.quote || item.text;
            post.name = '消息摘要';
            this.timeline('', '', post);
          }
        }).visibility(this.selected || this.walls.length || this.showAccounts ? Visibility.Hidden : Visibility.Visible)
      }
      ForEach(this.walls, (wall: Timeline) => {
        DynamicPage({ model: wall, back: () => { this.onBackPress(); },
          login: () => { this.showAccounts = true; }, play: (id: string) => this.open(id),
          author: (uid: string, name: string) => this.timeline(uid, name),
          open: (item: Post) => this.timeline('', '', item)
        }).visibility(!this.selected && !this.showAccounts && wall.key === this.walls[this.walls.length - 1]?.key ?
          Visibility.Visible : Visibility.Hidden)
      }, (wall: Timeline) => wall.key)
      if (this.series) {
        SeriesPage({ updates: this.updates, recent: this.recent, watching: !!this.selected, seasonId: $seasonId, uid: this.accounts.current,
          back: () => { this.onBackPress(); }, login: () => { this.showAccounts = true; },
          play: (video: VideoInfo, cid: number) => {
            this.resume = 0;
            this.resumeCid = cid;
            this.selected = video;
          }
        }).visibility(this.selected || this.showAccounts ? Visibility.Hidden : Visibility.Visible)
      }
      if (this.showAccounts) {
        AccountPage({ accounts: this.accounts, close: () => this.closeAccounts() })
      }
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
      if (this.accounts.expired && !this.showAccounts) {
        Row({ space: 8 }) {
          Text('登录已失效').fontColor(Color.White).fontSize(15).layoutWeight(1)
          Button('重新登录').backgroundColor(this.ui.fill).height(36).fontSize(14).onClick(() => this.openLogin())
          Text('稍后').fontColor(Color.White).height(40).onClick(() => { this.accounts.expired = false; })
        }.padding(12).width('94%').borderRadius(16).backgroundColor('#30313D')
          .position({ x: '3%', y: 12 })
      }
      if (this.selected && this.loadingId) {
        Column() {
          LoadingProgress().width(38).height(38).color(Color.White)
        }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor('#44191D2A')
          .hitTestBehavior(HitTestMode.Block)
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.start'))
  }
}
