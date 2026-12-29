import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { PreferenceStore } from '../data/PreferenceStore';
import { HuiButton, HuiChoiceChip, HuiSlider, AppButtonVariant } from 'harmony_ui';
import { HuiSheetHeader, HuiSettingRow, HuiTheme, HuiMenu, huiMenuOptions } from 'harmony_ui';
import { choiceMenu, MenuLabel } from '../ui/Menu';
import { SwitchControl } from '../ui/Appearance';
import { Recent } from '../data/Recent';
import { timeLabel } from '../data/Bili';
import { ACTIONS, draftError, Clip, LABELS, MINIMUMS, POLICIES, Rules, TYPES } from './Segments';
import { SegmentService, readRules } from './SegmentService';

export const CLIP_COLORS: string[] = ['#46D77D', '#FFBC48', '#C490FF', '#FF7799', '#FFDB44',
  '#5EDBFF', '#728CFF', '#71E6CD', '#EA86DD', '#BCA3FF', '#6DC7FA', '#FF604B'];

@Component
export struct SegmentSheet {
  @Consume ui: HuiTheme;
  @Link panel: string;
  @Prop @Watch('aboutToAppear') uid: string;
  @Prop playback: boolean = false;
  @Prop clips: Clip[] = [];
  @Prop status: string = '';
  recent: Recent = new Recent();
  changed: () => void = () => {};
  retry: () => void = () => {};
  locate: (ms: number) => void = () => {};
  @State private rules: Rules = new Rules();

  @Prop @Watch('resetDraft') cid: number = 0;
  @Prop duration: number = 0;
  @Prop previewing: boolean = false;
  currentTimeMs: () => number = () => 0;
  preview: (clip?: Clip) => void = () => {};
  service?: SegmentService;
  @State private editing: boolean = false;
  @State private start: number = 0;
  @State private end: number = 0;
  @State private kind: number = 0;
  @State private action: string = 'skip';
  @State private message: string = '';
  @State private busy: boolean = false;
  @State private voting: string = '';
  private generation: number = 0;

  resetDraft(): void {
    this.generation++;
    this.preview();
    this.editing = false;
    this.busy = false;
    this.message = '';
    this.voting = '';
  }

  private draft(): Clip {
    return new Clip(this.kind, this.action, this.start, this.end, '');
  }

  private async send(clip: Clip, vote: number = -1, category: number = -1): Promise<void> {
    const context = this.getUIContext().getHostContext();
    if (!context || !this.service || this.busy || this.previewing) { return; }
    const generation = this.generation;
    this.busy = true;
    this.message = '正在提交…';
    try {
      const result = await this.service.contribute(PreferenceStore.open(context), this.uid, clip, this.duration, vote, category);
      if (generation !== this.generation) { return; }
      this.message = result;
      this.voting = '';
    } catch (_) {
      if (generation === this.generation) { this.message = '本机存储不可用，未发送'; }
    } finally {
      if (generation === this.generation) { this.busy = false; }
    }
  }

  @Builder
  category() {
    HuiMenu(choiceMenu(LABELS, this.kind, (i: number) => {
      this.kind = i;
      this.action = ACTIONS[i][0];
    }, undefined, (i: number) => ACTIONS[i].includes('skip') || ACTIONS[i].includes('mute'))
      .inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  correction(c: Clip) {
    HuiMenu(choiceMenu(LABELS, c.kind, (i: number) => {
      if (this.voting === c.uuid && this.panel === '空降助手') { this.send(c, -1, i); }
    }, undefined, (i: number) => i !== c.kind && ACTIONS[i].includes(c.action))
      .inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  boundary(first: boolean) {
    Row() {
      Text((first ? '开始 ' : '结束 ') + this.clock(first ? this.start : this.end)).fontColor($r('app.color.ink'))
      Blank()
      HuiButton({ theme: this.ui, label: '标记当前位置', compact: true, variant: AppButtonVariant.TEXT,
        onTap: () => {
          if (first) { this.start = Math.round(this.currentTimeMs()); } else { this.end = Math.round(this.currentTimeMs()); }
        } })
    }.width('100%')
    HuiSlider({ theme: this.ui, min: 0, max: this.duration, value: first ? this.start : this.end, step: 1,
      onChange: (ms: number) => {
        if (first) { this.start = Math.round(ms); } else { this.end = Math.round(ms); }
      } })
  }

  private clock(ms: number): string {
    return timeLabel(ms / 1000) + '.' + String(ms % 1000).padStart(3, '0');
  }

  @Builder
  contribution() {
    Row() {
      HuiButton({ theme: this.ui, compact: true, variant: AppButtonVariant.TEXT, disabled: this.busy,
        label: this.previewing ? '取消预览' : this.editing ? '取消标记' : '标记片段', onTap: () => {
          if (this.previewing) { this.preview(); return; }
          this.editing = !this.editing;
          this.message = '';
          this.voting = '';
          this.start = Math.round(this.currentTimeMs());
          this.end = this.start;
        } })
      Blank()
      HuiButton({ theme: this.ui, compact: true, variant: AppButtonVariant.TEXT,
        label: '刷新片段', disabled: this.busy || this.previewing, onTap: () => {
          this.message = '';
          this.voting = '';
          this.retry();
        } })
    }.width('100%')
    if (this.message) { Text(this.message).fontColor(this.ui.accent) }
    if (this.editing || this.voting) {
      Text('提交和投票会向空降助手发送本机生成的随机标识。')
        .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
    }
    if (this.editing && !this.previewing) {
      Column() {
        Row() {
          HuiSettingRow({ title: '片段类别' }) { MenuLabel({ label: LABELS[this.kind] }) }
        }.width('100%').bindMenu(this.category(), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
        if (ACTIONS[this.kind].includes('skip') || ACTIONS[this.kind].includes('mute')) {
          Row() {
            ForEach(['skip', 'mute'], (action: string) => {
              if (ACTIONS[this.kind].includes(action)) {
                HuiChoiceChip({ theme: this.ui, compact: true, label: action === 'skip' ? '跳过' : '静音',
                  selected: this.action === action, onPick: () => { this.action = action; } })
              }
            })
          }
          this.boundary(true)
          this.boundary(false)
          if (draftError(this.draft(), this.duration, this.clips)) {
            Text(draftError(this.draft(), this.duration, this.clips)).fontColor($r('app.color.secondary'))
          } else {
            Row({ space: $r('app.float.hui_space_m') }) {
              HuiButton({ theme: this.ui, label: '预览', onTap: () => this.preview(this.draft()) })
              HuiButton({ theme: this.ui, label: '提交片段', onTap: () => this.send(this.draft()) })
            }
          }
        } else {
          Text('此类别不支持区间标记').fontColor($r('app.color.secondary'))
        }
      }.width('100%').enabled(!this.busy)
    }
  }

  private canCorrect(c: Clip): boolean {
    return ACTIONS.some((actions: string[], i: number) => i !== c.kind && actions.includes(c.action));
  }

  @Builder
  votes(c: Clip) {
    if (c.uuid && !this.previewing && !this.editing) {
      Row({ space: $r('app.float.hui_space_s') }) {
        HuiButton({ theme: this.ui, label: this.voting === c.uuid ? '取消' : '纠错投票', compact: true,
          variant: AppButtonVariant.TEXT, onTap: () => {
            this.message = '';
            this.voting = this.voting === c.uuid ? '' : c.uuid;
          } })
        if (this.voting === c.uuid) {
          HuiButton({ theme: this.ui, label: '准确', compact: true, onTap: () => this.send(c, 1) })
          HuiButton({ theme: this.ui, label: '有误', compact: true, onTap: () => this.send(c, 0) })
        }
      }.enabled(!this.busy)
      if (this.voting === c.uuid && this.canCorrect(c)) {
        Row() {
          HuiSettingRow({ title: '投票更正类别' }) { MenuLabel({ label: LABELS[c.kind] }) }
        }.width('100%').enabled(!this.busy)
          .bindMenu(this.correction(c), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
      }
    }
  }

  aboutToAppear(): void { this.resetDraft(); this.rules = readRules(this.recent, this.uid); }

  private refresh(): void {
    this.rules = readRules(this.recent, this.uid);
    this.changed();
  }

  private labels(kind: number): string[] {
    if (kind < 0) { return MINIMUMS.map((v: number) => v ? v + ' 秒' : '不限'); }
    return kind === 2 || kind === 4 ? POLICIES.slice(3) : POLICIES;
  }

  private index(kind: number): number {
    if (kind < 0) { return MINIMUMS.indexOf(this.rules.minimum); }
    return this.rules.modes[kind] - (kind === 2 || kind === 4 ? 3 : 0);
  }

  @Builder
  options(kind: number) {
    HuiMenu(choiceMenu(this.labels(kind), this.index(kind), (index: number) => {
      if (kind < 0) {
        this.recent.saveOption(this.uid, 'segments.minimum', MINIMUMS[index]);
      } else {
        const modes = this.rules.modes.slice();
        modes[kind] = index + (kind === 2 || kind === 4 ? 3 : 0);
        this.recent.saveSegmentModes(this.uid, modes);
      }
      this.refresh();
    }).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  rule(kind: number) {
    Row() {
      if (kind >= 0) {
        Row().backgroundColor(CLIP_COLORS[kind]).borderRadius($r('app.float.hui_radius_indicator'))
          .width($r('app.float.hui_space_s')).height($r('app.float.hui_space_s')).margin({ right: 8 })
      }
      Column() {
        HuiSettingRow({ title: kind < 0 ? '最短片段时长' : LABELS[kind] }) {
          MenuLabel({ label: this.labels(kind)[this.index(kind)] })
        }
      }.layoutWeight(1)
    }.width('100%').accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
      .bindMenu(this.options(kind), huiMenuOptions(this.ui, { placement: Placement.BottomRight }))
  }

  private description(c: Clip): string {
    if (c.action === 'full') { return '整片标记'; }
    const start = timeLabel(c.start / 1000);
    if (c.action === 'poi') { return start; }
    return start + ' – ' + timeLabel(c.end / 1000) + (c.action === 'mute' ? ' · 静音' : '');
  }

  build() {
    Column() {
      HuiSheetHeader({ theme: this.ui, title: '空降助手', close: () => { this.panel = ''; } })
      Scroll() {
        Column() {
          HuiSettingRow({ title: '启用空降助手' }) {
            SwitchControl({ label: '启用空降助手', checked: this.rules.enabled, change: (value: boolean) => {
              this.resetDraft();
              this.recent.setSetting(this.uid, 'segments', value);
              this.refresh();
            } })
          }
          Text('开启后会向 bsb.prts.cc 发送视频 BV 号和分 P 编号（CID），查询社区标记。不发送 B 站登录信息。')
            .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).margin({ bottom: 12 })
          if (this.rules.enabled) {
            if (this.playback) {
              Divider().color($r('app.color.subtle'))
              if (!this.status && this.duration > 0) { this.contribution() }
              Text('当前片段').fontColor($r('app.color.secondary')).margin({ top: 12 })
              if (this.status || (!this.clips.length && !this.duration)) {
                Row() {
                  Text(this.status || '暂无可显示的片段').fontColor($r('app.color.secondary'))
                  Blank()
                  if (this.status !== '正在查询片段') {
                    Text(this.status ? '重试' : '刷新').fontColor(this.ui.accent).height($r('app.float.hui_tap_target_size'))
                      .accessibilityRole(AccessibilityRoleType.BUTTON).onClick(() => this.retry())
                  }
                }.height($r('app.float.hui_tap_target_size')).width('100%')
              } else {
                ForEach(this.clips, (c: Clip) => {
                  HuiSettingRow({ title: LABELS[c.kind], clickable: c.action !== 'full',
                    onAction: () => {
                      if (c.action !== 'full' && !this.previewing) { this.panel = ''; this.locate(c.start); }
                    } }) {
                    Text(this.description(c)).fontColor(c.action === 'full' ? $r('app.color.secondary') : this.ui.accent)
                      .fontSize($r('app.float.hui_font_size_caption'))
                  }
                  this.votes(c)
                }, (c: Clip) => c.key + ':' + c.end)
              }
            }
            Divider().color($r('app.color.subtle'))
            this.rule(-1)
            Text('短于设定时长的片段仅显示。处理方式由标记决定，可跳过或静音。')
              .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
            ForEach(TYPES, (name: string, index: number) => { this.rule(index) }, (name: string) => name)
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 16 })
      }.layoutWeight(1).align(Alignment.Top).edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
