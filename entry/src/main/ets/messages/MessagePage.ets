import { Motion, MotionStyle, Tempo } from 'harmony_motion';
import { FirstBatch } from '../motion/FirstBatch';
import { READING_WIDTH } from '../ui/Responsive';
import { PagedList } from '../ui/PagedList';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiExtent, huiReportScroll } from 'harmony_ui';
import { HuiTheme, HuiButton, HuiTextInput, HuiEmptyState, HuiCard, HuiSettingRow } from 'harmony_ui';
import { wallpaperSurface, wallpaperInset, IconAction, RetryAction } from '../ui/Appearance';
import { Inbox } from './Inbox';
import { CATEGORIES, DIRECT, Message } from './Service';
import { TITLE_HEIGHT } from '../ui/NavigationStyle';

@Component
export struct InboxActions {
  @ObjectLink model: Inbox;
  author: (uid: string, name: string) => void = () => {};

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      Blank()
      if (this.model.peer) {
        IconAction({ compact: true, disabled: this.model.sending, label: '查看主页', symbol: $r('sys.symbol.person'),
          run: () => { if (!this.model.sending) { this.author(this.model.peer, this.model.name); } } })
      }
      if (this.model.uid) {
        IconAction({ compact: true, label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'),
          disabled: this.model.busy || this.model.sending, run: () => this.model.load() })
      }
    }.width('100%').height(TITLE_HEIGHT).padding({ right: $r('app.float.hui_space_s') }).hitTestBehavior(HitTestMode.Transparent)
  }
}

@Component
export struct MessagePage {
  @Consume wallpaperVisible: boolean;
  @Prop clearance: number = 0;
  @Prop topInset: number = 0;
  @Consume ui: HuiTheme;
  private symbols: Resource[] = [$r('sys.symbol.message'), $r('sys.symbol.at'), $r('sys.symbol.hand_thumbsup'),
    $r('sys.symbol.bell'), $r('sys.symbol.envelope')];
  @State entrance: FirstBatch = new FirstBatch();
  private batchChanged(): void {
    this.entrance.show(this.getUIContext(), this.model.pagination, this.model.entrance);
  }

  @ObjectLink @Watch('batchChanged') model: Inbox;
  enter: (kind: number, session?: Message) => void = () => {};
  login: () => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  play: (id: string) => void = () => {};
  post: (item: Message) => void = () => {};
  scroll: (delta: number, offset: number) => void = () => {};
  list: Scroller = new Scroller();
  private timer: number = -1;

  aboutToAppear(): void {
    this.model.scroll = (bottom: boolean) => {
      clearTimeout(this.timer);
      this.timer = setTimeout(() => {
        if (this.model.kind >= 0) { this.list.scrollEdge(bottom ? Edge.Bottom : Edge.Top); }
      }, 45);
    };
  }
  aboutToDisappear(): void {
    this.entrance.stop();
    clearTimeout(this.timer);
    this.model.scroll = () => {};
  }

  @Builder
  badge(value: number) {
    if (value > 0) {
      Text(value > 99 ? '99+' : String(value)).transition(Motion.state(MotionStyle.Quick)).fontColor(Color.White).fontSize($r('app.float.hui_font_size_label'))
        .height($r('app.float.hui_size_21')).padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') }).borderRadius($r('app.float.hui_radius_round_11')).backgroundColor(this.ui.fill)
    }
  }
  @Builder
  menu() {
    HuiCard({ theme: this.ui, surface: wallpaperSurface(this.wallpaperVisible) }) {
      ForEach(this.model.counts, (value: number, index: number) => {
        if (index) { Divider().color($r('app.color.subtle')).width('90%') }
        HuiSettingRow({ title: CATEGORIES[index], icon: this.symbols[index], accent: this.ui.accent,
          clickable: true, onAction: () => {
            if (!this.model.uid) { this.login(); }
            else { this.enter(index); }
          } }) {
          this.badge(value)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14')).fontColor([$r('app.color.secondary')]).margin({ left: $r('app.float.hui_space_m') })
        }
      }, (value: number, index: number) => String(index) + '-' + value)
    }
    if (!this.model.uid) {
      Text('登录后查看通知和私信').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_section')).margin({ top: $r('app.float.hui_space_xl') })
      HuiButton({ theme: this.ui, label: '登录', immersive: this.ui.immersive, onTap: this.login })
    }
  }

  @Builder
  notification(v: Message) {
    Column({ space: $r('app.float.hui_space_dense') }) {
      Row({ space: $r('app.float.hui_space_s') }) {
        if (v.uid) {
          Image(v.avatar).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).borderRadius($r('app.float.hui_radius_round_18')).backgroundColor($r('app.color.subtle'))
        }
        Text(v.title).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium).layoutWeight(1)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        this.badge(v.unread)
        Text(v.date).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
      }.width('100%').onClick(() => {
        if (this.model.kind === DIRECT) { this.enter(DIRECT, v); }
        else if (v.uid) { this.author(v.uid, v.title); }
      })
      if (v.text) {
        Text(v.text).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).lineHeight($r('app.float.hui_line_height_compact')).width('100%')
          .maxLines(this.model.kind === DIRECT ? 2 : 10000).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (v.quote) {
        Text(v.quote).fontSize($r('app.float.hui_font_size_section')).lineHeight($r('app.float.hui_line_height_dense')).fontColor($r('app.color.secondary')).width('100%').backgroundColor(wallpaperInset(this.wallpaperVisible))
          .borderRadius($r('app.float.hui_radius_thumbnail')).padding($r('app.float.hui_space_dense'))
      }
      if (v.video || v.dynamic) {
        Row({ space: $r('app.float.hui_space_xs') }) {
          Text(v.video ? '查看视频' : '查看动态').fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14')).fontColor([this.ui.accent])
        }.height($r('app.float.hui_size_30'))
      }
    }.width('100%').padding($r('app.float.hui_space_m')).alignItems(HorizontalAlign.Start).backgroundColor(wallpaperSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_card'))
      .onClick(() => {
        if (this.model.kind === DIRECT) { this.enter(DIRECT, v); }
        else if (v.video) { this.play(v.video); }
        else if (v.dynamic) { this.post(v); }
      })
  }

  @Builder
  bubble(v: Message) {
    Column({ space: $r('app.float.hui_space_xs') }) {
      Text(v.date).fontSize($r('app.float.hui_font_size_metadata')).fontColor($r('app.color.secondary'))
      if (v.image) {
        Image(v.image).width('65%').height($r('app.float.preview_height')).objectFit(ImageFit.Contain).borderRadius($r('app.float.hui_radius_media'))
      } else {
        Text(v.text).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_compact')).lineHeight($r('app.float.hui_line_height_compact')).padding($r('app.float.hui_space_m')).borderRadius($r('app.float.hui_radius_round_14'))
          .constraintSize({ maxWidth: '84%' }).backgroundColor(v.uid === this.model.uid ? this.ui.tint : $r('app.color.surface'))
      }
    }.alignItems(v.uid === this.model.uid ? HorizontalAlign.End : HorizontalAlign.Start).width('100%')
  }

  @Builder
  footer() {
    Row() {
      if (this.model.busy) {
        LoadingProgress().color(this.ui.accent).width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32'))
      } else if (this.model.error) {
        RetryAction({ message: this.model.error, label: '重试加载消息', run: () => this.model.load(this.model.failedMore) })
      } else if (!this.model.rows.length) {
        HuiEmptyState({ message: '暂无消息', inlineHint: true })
      }
    }.width('100%').justifyContent(FlexAlign.Center)
      .constraintSize({ minHeight: this.model.peer ? $r('app.float.hui_control_small') : 0 })
  }
  private prefetch(): void {
    if (!this.model.busy && !this.model.sending && !this.model.sentError && !this.model.error && this.model.next &&
      this.model.pagination.take(this.model.rows.length, 4, !!this.model.peer)) {
      this.model.load(true);
    }
  }

  build() {
    Column({ space: $r('app.float.hui_space_m') }) {
      if (this.model.kind < 0) {
        Row().height(this.topInset)
        this.menu()
      } else {
        List({ scroller: this.list, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_dense')) }) {
          if (this.model.peer) { ListItem() { this.footer() } }
          ForEach(this.model.rows, (v: Message) => {
            ListItem() {
              if (this.model.peer) { this.bubble(v) }
              else { this.notification(v) }
            }
          }, (v: Message) => v.key)
          if (!this.model.peer) { ListItem() { this.footer() } }
        }.scrollBar(BarState.Off).layoutWeight(1).width('100%').contentStartOffset(this.topInset)
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
          .opacity(this.entrance.opacity)
          .translate({ y: this.entrance.offset })
          .onVisibleAreaChange([0], (visible: boolean) => this.entrance.visibility(visible))
          .onScrollStart(() => this.entrance.stop())
          .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down) { this.entrance.stop(); } })
          .attributeModifier(new PagedList(this.model.pagination, () => this.prefetch(), !!this.model.peer,
            (delta: number) => {
              huiReportScroll(this.list, delta, this.scroll);
            }))
          .contentEndOffset(this.model.peer ? 0 : this.clearance)
          .maintainVisibleContentPosition(!!this.model.peer)
        if (this.model.peer) {
          if (this.model.sentError) { Text(this.model.sentError).fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent) }
          Row({ space: $r('app.float.hui_space_dense') }) {
            HuiTextInput({ theme: this.ui, text: this.model.draft, placeholder: '发私信给 ' + this.model.name,
              limit: 500, useImmersiveMaterial: true, disabled: this.model.sending,
              onEditChange: (editing: boolean) => { if (editing) { this.model.scroll(true); } },
              onChange: (text: string) => { this.model.draft = text; } }).layoutWeight(1)
            IconAction({ label: '发送', symbol: $r('sys.symbol.paperplane_fill'), busy: this.model.sending,
              disabled: !!this.model.sentError || this.model.busy || !this.model.draft.trim(), run: () => { this.getUIContext().getFocusController().clearFocus(); this.model.send(); } })
          }.width('100%').margin({ bottom: $r('app.float.hui_space_dense') })
        }
      }
    }.width('100%').constraintSize({ maxWidth: READING_WIDTH }).height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).backgroundColor(this.wallpaperVisible ? Color.Transparent : $r('app.color.start'))
  }
}
