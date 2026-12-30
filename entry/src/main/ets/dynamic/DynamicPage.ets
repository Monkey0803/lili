import { CreatorControls } from './CreatorControls';
import { wallpaperSurface, wallpaperInset } from '../ui/Appearance';
import { FirstBatch } from '../motion/FirstBatch';
import { tileId } from '../motion/HomeTransition';
import { READING_WIDTH } from '../ui/Responsive';
import { startup } from '../player/Startup';
import { CreatorDirectory, COMMON } from './CreatorDirectory';
import { CreatorDirectorySheet } from './CreatorDirectorySheet';
import { CreatorHeader } from './CreatorHeader';
import { CreatorUploads } from './CreatorUploads';
import { PagedList } from '../ui/PagedList';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiExtent, huiReportScroll, HuiMediaBadge, HuiTheme, HuiButton, HuiSheet } from 'harmony_ui';
import { TimelineFooter } from './TimelineFooter';
import { NavigationPage } from '../pages/NavigationPage';
import { Post } from './Activity';
import { Timeline, TimelineList } from './Timeline';
import { count } from '../data/Bili';

@Component
export struct DynamicPage {
  @Consume wallpaperVisible: boolean;
  @Prop topInset: number = 0;
  @Consume ui: HuiTheme;
  @Prop clearance: number = 0;
  scroll: (delta: number, offset: number) => void = () => {};
  @ObjectLink model: Timeline;
  @State entrance: FirstBatch = new FirstBatch();
  private batchChanged(): void {
    this.entrance.show(this.getUIContext(), this.list.pagination, this.list.entrance);
  }

  @State @Watch('batchChanged') list: TimelineList = new TimelineList();
  @State submissions: TimelineList = new TimelineList();
  @State directory: CreatorDirectory = new CreatorDirectory();
  private headerHeight: number = 0;
  pinned: (value: boolean) => void = () => {};
  page: NavigationPage = new NavigationPage();
  login: () => void = () => {};
  openLink: (url: string) => void = () => {};
  play: (item: Post, anchor: string) => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  open: (post: Post) => void = () => {};

  aboutToAppear(): void {
    this.list = this.model.activities;
    this.submissions = this.model.submissions;
    if (this.model.uid) {
      this.page.creator.search = (value: string) => this.searchUploads(value);
    }
    this.page.refresh = () => {
      if (this.model.uid) {
        const active = this.model.videos ? this.page.creator.uploads : this.page.creator.activities;
        active.scrollEdge(Edge.Top);
      }
      this.page.scroller.scrollEdge(Edge.Top);
      if (this.model.list.loading || this.model.writing) { return; }
      this.model.author();
      this.model.load();
    };
    this.model.author();
    if (!this.model.list.started) { this.model.load(); }
  }

  aboutToDisappear(): void {
    this.entrance.stop();
    if (this.model.uid) {
      this.page.creator.search = () => {};
      if (this.model.compactHeader) { this.pinned(false); }
    }
    this.page.refresh = () => {};
    this.directory.close();
    this.model.dispose();
  }

  @Builder
  mediaCard(item: Post, key: string) {
    Row({ space: $r('app.float.hui_space_dense') }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(item.cover).id(tileId(key)).width($r('app.float.result_cover_width')).height($r('app.float.hui_size_72')).objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_thumbnail'))
        HuiMediaBadge({ label: item.duration || '播放' })
      }
      Text(item.title).fontSize($r('app.float.hui_font_size_compact')).lineHeight($r('app.float.hui_line_height_section')).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').padding($r('app.float.hui_space_dense')).backgroundColor(this.model.videos ? $r('app.color.surface') : $r('app.color.start'))
      .borderRadius($r('app.float.hui_radius_media')).onVisibleAreaChange([0.65], (show: boolean) => startup.show(item.bvid, show))
            .onClick(() => this.play(item, key))
  }

  @Builder
  body(item: Post, full: boolean, original: boolean = false, outerPost: string = '') {
    Column({ space: $r('app.float.hui_space_dense') }) {
      if (!original && this.model.uid && item.uid === this.model.uid) {
        Text(item.time).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
      } else {
        Row({ space: $r('app.float.hui_space_dense') }) {
          Image(item.avatar).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_round_18'))
          Column({ space: $r('app.float.hui_space_xs') }) {
            Text(item.name).fontSize($r('app.float.hui_font_size_compact')).fontColor(this.ui.accent).fontWeight(FontWeight.Medium).maxLines(1)
            Text(item.time).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }.onClick(() => { if (item.uid && item.uid !== this.model.uid) { this.author(item.uid, item.name); } })
      }
      if (item.title && !item.bvid) {
        Text(item.title).fontColor($r('app.color.ink')).fontWeight(FontWeight.Bold).fontSize($r('app.float.hui_font_size_title'))
      }
      if (item.text) {
        Text(item.text).width('100%').fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_compact')).lineHeight($r('app.float.hui_line_height_body')).maxLines(full ? 10000 : 5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (item.bvid) { this.mediaCard(item, this.getUniqueId() + ':' + outerPost + ':' + item.id + ':' + item.bvid) }
      if (item.pictures.length) {
        if (full) {
          ForEach(item.pictures, (pic: string) => {
            Image(pic).width('100%').autoResize(true).fitOriginalSize(true).objectFit(ImageFit.Contain).borderRadius($r('app.float.hui_radius_media'))
          })
        } else {
          Row({ space: $r('app.float.hui_space_xs') }) {
            ForEach(item.pictures.slice(0, 3), (pic: string) => {
              Image(pic).layoutWeight(1).aspectRatio(item.pictures.length === 1 ? 16 / 9 : 1)
                .objectFit(ImageFit.Cover).borderRadius($r('app.float.hui_radius_thumbnail')).backgroundColor($r('app.color.subtle'))
            })
          }.width('100%')
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  card(item: Post, full: boolean) {
    Column({ space: $r('app.float.hui_space_dense') }) {
      this.body(item, full)
      if (item.original) {
        Column() { this.body(item.original, full, true, item.id) }.padding($r('app.float.hui_space_m')).width('100%').backgroundColor(wallpaperInset(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media'))
          .onClick(() => { if (item.original?.id) { this.open(item.original); } })
      }
      if (!this.model.uid) { Divider().color($r('app.color.subtle')) }
      Row() {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(['转发 ' + count(item.shares), '评论 ' + count(item.replies), '赞 ' + count(item.likes)], (stat: string) => {
            Text(stat).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption'))
              .margin({ right: $r('app.float.hui_space_m') })
          }, (stat: string) => stat)
        }.layoutWeight(1)
        if (!full) { Text('详情').fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent).height($r('app.float.hui_size_32')) }
      }.width('100%')
    }.padding($r('app.float.hui_space_m')).width('100%').borderRadius(this.model.uid && !this.wallpaperVisible ? 0 : $r('app.float.hui_radius_card')).backgroundColor(wallpaperSurface(this.wallpaperVisible))
      .onClick(() => { if (!full) { this.open(item); } })
  }

  private prefetch(): void {
    if (!this.model.videos && !this.list.loading && !this.model.current && !this.list.error && this.list.next &&
      this.list.pagination.take(this.list.rows.length)) {
      this.model.load(true);
    }
  }

  @Builder
  feed() {
    List({ scroller: this.model.uid ? this.page.creator.activities : this.page.scroller,
      space: this.model.uid && !this.wallpaperVisible ? 0 : huiExtent(this.getUIContext(), $r('app.float.hui_space_dense')) }) {
      if (this.model.current) {
        ListItem() { this.card(this.model.current, true) }
      } else {
        ForEach(this.list.rows, (v: Post) => {
          ListItem() { this.card(v, false) }
        }, (v: Post) => v.id)
      }
      ListItem() {
        TimelineFooter({ list: this.list, detail: !!this.model.current, retry: () => {
          if (!this.model.videos) { this.model.load(!!this.list.next); }
        } })
      }
    }.scrollBar(BarState.Off).width('100%').constraintSize({ maxWidth: READING_WIDTH }).height('100%')
      .contentStartOffset(this.model.uid ?
        this.contentInset() + (this.wallpaperVisible ? huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) : 0) :
        this.topInset).contentEndOffset(this.clearance)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .nestedScroll({ scrollForward: this.model.uid ? NestedScrollMode.PARENT_FIRST : NestedScrollMode.SELF_ONLY,
        scrollBackward: this.model.uid ? NestedScrollMode.SELF_FIRST : NestedScrollMode.SELF_ONLY })
      .padding(this.model.uid && this.wallpaperVisible ? { left: $r('app.float.hui_space_l'),
        right: $r('app.float.hui_space_l') } : 0)
      .divider(this.model.uid && !this.wallpaperVisible ? { strokeWidth: 1, color: $r('app.color.subtle'), startMargin: 12, endMargin: 12 } : null)
      .opacity(this.entrance.opacity)
      .translate({ y: this.entrance.offset })
      .onVisibleAreaChange([0], (visible: boolean) => this.entrance.visibility(visible))
      .onScrollStart(() => this.entrance.stop())
      .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down) { this.entrance.stop(); } })
      .attributeModifier(new PagedList(this.list.pagination, () => this.prefetch(), false, (delta: number) => {
        if (!this.model.uid) { huiReportScroll(this.page.scroller, delta, this.scroll); }
      }))
  }

  private contentInset(): number {
    return this.topInset + huiExtent(this.getUIContext(), $r('app.float.hui_tap_target_size'));
  }

  private updateHeader(): void {
    const compact = this.headerHeight > 0 && this.page.scroller.currentOffset().yOffset >= this.headerHeight - 1;
    if (this.model.compactHeader === compact) { return; }
    this.page.creator.restoreFocus = this.page.creator.focused && this.model.videos;
    this.model.compactHeader = compact;
    this.pinned(compact);
  }

  private searchUploads(value: string): void {
    if (!this.model.videos) { return; }
    this.page.creator.uploads.scrollEdge(Edge.Top);
    this.model.searchUploads(value);
  }

  private changeSection(index: number): void {
    if (this.model.videos === (index === 0)) { return; }
    if (index === 1) { this.getUIContext().getFocusController().clearFocus(); }
    this.model.switchTab(index === 0);
  }

  @Builder
  space() {
    Column() {
      Scroll(this.page.scroller) {
        Column() {
          Column() {
            CreatorHeader({ model: this.model, login: this.login, browse: (section: string) => {
              if (!this.model.user && section === COMMON) { this.login(); return; }
              this.directory.open(this.model.uid, this.model.user, section);
            } })
          }.width('100%').padding(this.wallpaperVisible ? {
            left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l'),
            top: $r('app.float.hui_space_s'), bottom: $r('app.float.hui_space_s') } : 0)
            .visibility(this.model.compactHeader ? Visibility.Hidden : Visibility.Visible)
            .onSizeChange((_old: SizeOptions, size: SizeOptions) => {
              this.headerHeight = Number(size.height);
              this.updateHeader();
            })
          // Keep both scroll viewports full-sized across the handoff to the HDS bottom builder.
          Column() {
            if (this.model.compactHeader) {
              Blank().height($r('app.float.hui_tap_target_size')).hitTestBehavior(HitTestMode.None)
            } else {
              CreatorControls({ model: this.model, scroll: this.page.creator })
            }
            Stack() {
              Swiper(this.page.creator.swiper) {
                CreatorUploads({ list: this.submissions, scroller: this.page.creator.uploads, active: this.model.videos,
                  topInset: this.contentInset(), clearance: this.clearance, play: this.play, more: () => {
                    if (this.model.videos) { this.model.load(!!this.submissions.next); }
                  } })
                this.feed()
              }.width('100%').height('calc(100% + ' + this.contentInset() + 'vp)')
                .position({ x: 0, y: -this.contentInset() })
                .backgroundColor(this.wallpaperVisible ? Color.Transparent : $r('app.color.surface'))
                .index(this.model.videos ? 0 : 1).loop(false).indicator(false).cachedCount(1)
                .onChange((index: number) => this.changeSection(index))
            }.width('100%').layoutWeight(1).clip(!this.model.compactHeader)
          }.width('100%').height('100%')
        }.width('100%').padding({ top: this.topInset })
      }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
        .onDidScroll(() => this.updateHeader())
    }.width('100%').height('100%')
      .linearGradient(this.wallpaperVisible ? undefined :
        { angle: 160, colors: [[this.ui.tint, 0], [$r('app.color.surface'), 0.54]] })
  }

  build() {
    if (this.model.uid) {
      Stack() {
        this.space()
        HuiSheet({ theme: this.ui, visible: !!this.directory.section, inset: this.topInset, locked: this.directory.writing,
          showClose: false, onDismiss: () => this.directory.close() }) {
          CreatorDirectorySheet({ directory: this.directory, uid: this.model.uid, user: this.model.user,
            play: this.play, author: this.author, openLink: this.openLink })
        }
      }.width('100%').height('100%')
    } else {
      Column({ space: $r('app.float.hui_space_dense') }) {
        if (!this.model.current && !this.model.user) {
          Blank()
          Text('登录后查看你关注的 UP 主动态').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.secondary'))
          HuiButton({ theme: this.ui, label: '登录', immersive: this.ui.immersive, onTap: this.login })
          Blank()
        } else {
          this.feed()
        }
      }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') })
    }
  }
}
