import { HuiTheme, HuiButton } from '@yostar/harmony-ui';
import { IconAction } from '../ui/Appearance';
import { KeyboardAvoidMode } from '@kit.ArkUI';
import { Inbox } from './Inbox';
import { CATEGORIES, DIRECT, Message } from './Service';

@Component
export struct MessagePage {
  @Consume ui: HuiTheme;
  private symbols: Resource[] = [$r('sys.symbol.message'), $r('sys.symbol.at'), $r('sys.symbol.heart'),
    $r('sys.symbol.bell'), $r('sys.symbol.envelope')];
  @ObjectLink model: Inbox;
  back: () => void = () => {};
  login: () => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  play: (id: string) => void = () => {};
  post: (item: Message) => void = () => {};
  private list: Scroller = new Scroller();
  private previousMode: KeyboardAvoidMode = KeyboardAvoidMode.OFFSET;
  private timer: number = -1;

  aboutToAppear(): void {
    this.previousMode = this.getUIContext().getKeyboardAvoidMode();
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    this.model.scroll = (bottom: boolean) => {
      clearTimeout(this.timer);
      this.timer = setTimeout(() => {
        if (this.model.kind >= 0) { this.list.scrollEdge(bottom ? Edge.Bottom : Edge.Top); }
      }, 45);
    };
  }
  aboutToDisappear(): void {
    this.getUIContext().setKeyboardAvoidMode(this.previousMode);
    clearTimeout(this.timer);
    this.model.scroll = () => {};
  }

  @Builder
  badge(value: number) {
    if (value > 0) {
      Text(value > 99 ? '99+' : String(value)).fontColor(Color.White).fontSize(12)
        .height(21).padding({ left: 7, right: 7 }).borderRadius(11).backgroundColor(this.ui.fill)
    }
  }
  @Builder
  menu() {
    Column() {
      ForEach(this.model.counts, (value: number, index: number) => {
        if (index) { Divider().color($r('app.color.subtle')).width('90%') }
        Row({ space: 12 }) {
          SymbolGlyph(this.symbols[index]).fontSize(22).fontColor([this.ui.accent])
          Text(CATEGORIES[index]).fontColor($r('app.color.ink')).fontSize(16).layoutWeight(1)
          this.badge(value)
          SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(14).fontColor([$r('app.color.secondary')])
        }.width('100%').height(68).padding({ left: 14, right: 16 }).onClick(() => {
          if (!this.model.uid) { this.login(); }
          else { this.model.enter(index); }
        })
      }, (value: number, index: number) => String(index) + '-' + value)
    }.width('100%').backgroundColor($r('app.color.surface')).borderRadius(16)
    if (!this.model.uid) {
      Text('登录后查看通知和私信').fontColor($r('app.color.secondary')).fontSize(14).margin({ top: 20 })
      HuiButton({ theme: this.ui, label: '登录', onTap: this.login })
    }
  }

  @Builder
  notification(v: Message) {
    Column({ space: 10 }) {
      Row({ space: 9 }) {
        if (v.uid) {
          Image(v.avatar).width(36).height(36).borderRadius(18).backgroundColor($r('app.color.subtle'))
        }
        Text(v.title).fontSize(15).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium).layoutWeight(1)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        this.badge(v.unread)
        Text(v.date).fontSize(12).fontColor($r('app.color.secondary'))
      }.width('100%').onClick(() => {
        if (this.model.kind === DIRECT) { this.model.enter(DIRECT, v); }
        else if (v.uid) { this.author(v.uid, v.title); }
      })
      if (v.text) {
        Text(v.text).fontSize(15).fontColor($r('app.color.ink')).lineHeight(22).width('100%')
          .maxLines(this.model.kind === DIRECT ? 2 : 10000).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (v.quote) {
        Text(v.quote).fontSize(14).lineHeight(20).fontColor($r('app.color.secondary')).width('100%').backgroundColor($r('app.color.start'))
          .borderRadius(8).padding(10)
      }
      if (v.video || v.dynamic) {
        Text(v.video ? '查看视频' : '查看动态').height(30).fontSize(14).fontColor(this.ui.accent)
      }
    }.width('100%').padding(14).alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.surface')).borderRadius(14)
      .onClick(() => {
        if (this.model.kind === DIRECT) { this.model.enter(DIRECT, v); }
        else if (v.video) { this.play(v.video); }
        else if (v.dynamic) { this.post(v); }
      })
  }

  @Builder
  bubble(v: Message) {
    Column({ space: 5 }) {
      Text(v.date).fontSize(11).fontColor($r('app.color.secondary'))
      if (v.image) {
        Image(v.image).width('65%').height(170).objectFit(ImageFit.Contain).borderRadius(12)
      } else {
        Text(v.text).fontColor($r('app.color.ink')).fontSize(15).lineHeight(22).padding(12).borderRadius(14)
          .constraintSize({ maxWidth: '84%' }).backgroundColor(v.uid === this.model.uid ? this.ui.tint : $r('app.color.surface'))
      }
    }.alignItems(v.uid === this.model.uid ? HorizontalAlign.End : HorizontalAlign.Start).width('100%')
  }

  @Builder
  footer() {
    Row() {
      if (this.model.busy) {
        LoadingProgress().color(this.ui.accent).width(32).height(32)
      } else if (this.model.error || this.model.next) {
        Text(this.model.error ? this.model.error + ' · 重试' : this.model.peer ? '查看更早消息' : '加载更多')
          .fontColor(this.ui.accent).fontSize(14).height(42).onClick(() => this.model.load(this.model.error ? this.model.failedMore : !!this.model.next))
      } else if (!this.model.rows.length) {
        Text('暂无消息').fontColor($r('app.color.secondary')).fontSize(14).height(60)
      }
    }.width('100%').justifyContent(FlexAlign.Center)
  }
  build() {
    Column({ space: 12 }) {
      Row() {
        IconAction({ label: '返回', symbol: $r('sys.symbol.chevron_left'), run: this.back })
        Text(this.model.title()).layoutWeight(1).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
          .textAlign(TextAlign.Center).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .onClick(() => { if (this.model.peer && !this.model.sending) { this.author(this.model.peer, this.model.name); } })
        if (this.model.uid) {
          IconAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'),
            disabled: this.model.busy, run: () => this.model.load() })
        } else { Blank().width(48) }
      }.width('100%')
      if (this.model.kind < 0) {
        this.menu()
      } else {
        List({ scroller: this.list, space: 10 }) {
          if (this.model.peer) { ListItem() { this.footer() } }
          ForEach(this.model.rows, (v: Message) => {
            ListItem() {
              if (this.model.peer) { this.bubble(v) }
              else { this.notification(v) }
            }
          }, (v: Message) => v.key)
          if (!this.model.peer) { ListItem() { this.footer() } }
        }.layoutWeight(1).width('100%')
        if (this.model.peer) {
          if (this.model.sentError) { Text(this.model.sentError).fontSize(13).fontColor(this.ui.accent) }
          Row({ space: 10 }) {
            TextInput({ text: this.model.draft, placeholder: '发私信给 ' + this.model.name })
              .layoutWeight(1).height(44).fontSize(15).backgroundColor($r('app.color.surface')).maxLength(500)
              .onEditChange((editing: boolean) => { if (editing) { this.model.scroll(true); } })
              .enabled(!this.model.sending).onChange((text: string) => { this.model.draft = text; })
            IconAction({ label: '发送', symbol: $r('sys.symbol.paperplane_fill'), busy: this.model.sending,
              disabled: !!this.model.sentError || this.model.busy || !this.model.draft.trim(), run: () => { this.getUIContext().getFocusController().clearFocus(); this.model.send(); } })
          }.width('100%').margin({ bottom: 10 })
        }
      }
    }.width('100%').height('100%').padding({ left: 16, right: 16 }).backgroundColor($r('app.color.start'))
  }
}
