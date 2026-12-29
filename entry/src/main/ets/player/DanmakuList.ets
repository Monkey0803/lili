import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiButton, HuiChoiceChip, HuiTheme } from 'harmony_ui';
import { Line, timeLabel } from '../data/Bili';
import { copyLink } from './ShareVideo';
import { DanmakuPage } from './Barrage';
import { ownsLine, interact } from './Danmaku';

const REASONS: string[] = ['违法违禁', '色情低俗', '赌博诈骗', '人身攻击', '侵犯隐私', '垃圾广告', '引战', '剧透', '恶意刷屏', '视频无关'];

@Component
export struct DanmakuList {
  @Consume ui: HuiTheme;
  @ObjectLink @Watch('changed') page: DanmakuPage;
  @Prop uid: string;
  @Prop cid: number;
  @State startRow: number = 0;
  @State selected: number = -1;
  @State pending: string = '';
  @State reason: number = 0;
  @State busy: boolean = false;
  @State result: string = '';
  seek: (ms: number) => void = () => {};
  removed: (id: string) => void = () => {};
  private version: number = 0;
  private index: number = -1;
  private scroll: Scroller = new Scroller();

  aboutToAppear(): void { this.index = this.page.index; }
  aboutToDisappear(): void { this.version++; }

  private changed(): void {
    if (this.page.index !== this.index) {
      this.index = this.page.index;
      this.version++;
      this.busy = false;
      this.move(0);
    }
  }

  private move(to: number): void {
    this.startRow = to;
    this.selected = -1;
    this.result = '';
    this.pending = '';
    this.scroll.scrollEdge(Edge.Top);
  }

  private async run(action: string, line: Line): Promise<void> {
    if (this.busy) { return; }
    const token = this.version;
    this.busy = true;
    this.result = '';
    try {
      if (action === '复制') { await copyLink(line.text); }
      else { await interact(action, this.uid, this.cid, line, this.reason); }
      if (token !== this.version) { return; }
      if (action === '撤回') {
        this.removed(line.id ?? '');
        this.move(Math.min(this.startRow, Math.max(0, this.page.rows.length - 1)));
      }
      this.result = '已' + action;
      this.pending = '';
    } catch (e) {
      if (token === this.version) { this.result = (e as Error).message || action + '失败'; }
    } finally {
      if (token === this.version) { this.busy = false; }
    }
  }

  @Builder
  actions(line: Line) {
    Row({ space: $r('app.float.hui_space_s') }) {
      HuiButton({ theme: this.ui, compact: true, label: '定位', onTap: () => this.seek(line.at) })
      HuiButton({ theme: this.ui, compact: true, label: '复制', onTap: () => this.run('复制', line) })
      if (this.uid && line.id && line.id !== '0') {
        HuiButton({ theme: this.ui, compact: true, label: '点赞', onTap: () => this.run('点赞', line) })
        HuiButton({ theme: this.ui, compact: true, label: ownsLine(this.uid, line) ? '撤回' : '举报',
          onTap: () => {
            this.pending = ownsLine(this.uid, line) ? '撤回' : '举报';
            this.reason = 0;
            this.result = '';
          } })
      }
    }.enabled(!this.busy)
    if (this.pending === '举报') {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(REASONS, (label: string, i: number) => {
          HuiChoiceChip({ theme: this.ui, compact: true, selected: this.reason === i + 1, label: label,
            onPick: () => { this.reason = i + 1; } })
        })
      }.enabled(!this.busy)
    }
    if (this.pending) {
      Row({ space: $r('app.float.hui_space_s') }) {
        HuiButton({ theme: this.ui, compact: true, label: '取消', onTap: () => { this.pending = ''; } })
        if (this.pending === '撤回' || this.reason) {
          HuiButton({ theme: this.ui, compact: true, label: '确认' + this.pending, onTap: () => this.run(this.pending, line) })
        }
      }.enabled(!this.busy)
    }
  }

  build() {
    Column() {
      Text(this.result || this.page.message || ('当前分段 · ' + this.page.rows.length + ' 条'))
        .fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption'))
      List({ scroller: this.scroll }) {
        ForEach(this.page.rows.slice(this.startRow, this.startRow + 30), (line: Line, i: number) => {
          ListItem() {
            Column({ space: $r('app.float.hui_space_s') }) {
              Row({ space: $r('app.float.hui_space_s') }) {
                Text(timeLabel(line.at / 1000)).fontColor(this.ui.accent)
                Text(line.text).fontColor($r('app.color.ink')).layoutWeight(1)
              }.width('100%').constraintSize({ minHeight: $r('app.float.hui_tap_target_size') }).onClick(() => {
                if (this.busy) { return; }
                this.selected = this.selected === i ? -1 : i;
                this.pending = '';
                this.result = '';
              })
              if (this.selected === i) { this.actions(line) }
            }.width('100%')
          }
        }, (line: Line, i: number) => this.startRow + ':' + i + ':' + line.id + ':' + line.at + ':' + line.text)
      }.layoutWeight(1).width('100%').edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      Row({ space: $r('app.float.hui_space_s') }) {
        if (this.startRow) {
          HuiButton({ theme: this.ui, compact: true, label: '上一页', onTap: () => this.move(Math.max(0, this.startRow - 30)) })
        }
        if (this.startRow + 30 < this.page.rows.length) {
          HuiButton({ theme: this.ui, compact: true, label: '下一页', onTap: () => this.move(this.startRow + 30) })
        }
      }.enabled(!this.busy)
    }.layoutWeight(1).width('100%')
  }
}
