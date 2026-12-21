import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { SegmentButtonV2Items, SegmentButtonV2ItemOptions } from '@kit.ArkUI';
import { HuiTheme, HuiSelect, AppSelectOption, huiConfirmDialog, HuiSegmentButton } from 'harmony_ui';
import { IconAction, RetryAction } from '../ui/Appearance';
import { Discovery } from './Discovery';
import { Feed } from '../data/Feed';
import { LENGTH, Query, REGIONS, TYPES, USERS } from './Query';

@Component
export struct SearchPanel {
  list: Scroller = new Scroller();
  @Prop topInset: number = 0;
  @Prop clearance: number = 0;
  @Consume ui: HuiTheme;
  @ObjectLink model: Discovery;
  @Prop text: string;
  submit: (word: string) => void = () => {};

  private clear(): void {
    huiConfirmDialog(this.getUIContext(), this.ui, '清空搜索历史？',
      '只会删除当前身份在本机的搜索词。',
      '取消', '清空', () => this.model.remove(''));
  }

  @Builder
  history() {
    Row({ space: $r('app.float.hui_space_l') }) {
      Text(this.model.editing ? '搜索历史 · 点击移除' : '搜索历史').fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).layoutWeight(1)
      if (this.model.editing) {
        IconAction({ label: '清空搜索历史', symbol: $r('sys.symbol.trash'), run: () => this.clear() })
      }
      IconAction({ label: this.model.editing ? '完成' : '管理搜索历史',
        symbol: this.model.editing ? $r('sys.symbol.checkmark') : $r('sys.symbol.pencil_line'),
        run: () => { this.model.editing = !this.model.editing; } })
    }.width('100%')
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.model.history, (word: string) => {
        Row({ space: $r('app.float.hui_space_s') }) {
          Text(word).fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '74%' })
          if (this.model.editing) { SymbolGlyph($r('sys.symbol.xmark')).fontSize($r('app.float.hui_icon_14')).fontColor([this.ui.accent]) }
        }.constraintSize({ minHeight: $r('app.float.hui_control_small') }).accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON)
          .accessibilityText((this.model.editing ? '移除搜索历史 ' : '搜索 ') + word)
          .padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') }).backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_chip'))
          .margin({ right: $r('app.float.hui_space_s'), bottom: $r('app.float.hui_space_s') }).onClick(() => {
            if (this.model.editing) { this.model.remove(word); } else { this.submit(word); }
          })
      }, (word: string) => word)
    }.width('100%')
  }

  build() {
    Scroll(this.list) {
      Column() {
        if (!this.text.trim()) {
          if (this.model.history.length) { this.history() }
          Row() {
            Text('热搜榜').fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).layoutWeight(1)
            IconAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), run: () => this.model.input('', true) })
          }.width('100%')
        } else {
          Text('搜索「' + this.text.trim() + '」').fontSize($r('app.float.hui_font_size_compact')).fontColor(this.ui.accent).height($r('app.float.hui_tap_target_size'))
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%').onClick(() => this.submit(this.text))
        }
        if (this.model.pending) {
          LoadingProgress().color(this.ui.accent).width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32'))
        } else if (this.model.error) {
          RetryAction({ message: '暂时无法加载', label: '重试搜索建议', run: () => this.model.input(this.text, true) })
        } else {
          ForEach(this.text.trim() ? this.model.hints : this.model.hot, (word: string, i: number) => {
            Row({ space: $r('app.float.hui_space_dense') }) {
              if (!this.text.trim()) {
                Text(String(i + 1)).width($r('app.float.hui_size_23')).fontWeight(FontWeight.Bold).fontSize($r('app.float.hui_font_size_body'))
                  .fontColor(i < 3 ? this.ui.accent : $r('app.color.secondary'))
              }
              Text(word).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14')).fontColor([$r('app.color.secondary')])
            }.width('100%').constraintSize({ minHeight: $r('app.float.hui_tap_target_size') }).onClick(() => this.submit(word))
            Divider().color($r('app.color.subtle'))
          })
        }
      }.width('100%').padding({ top: this.topInset, bottom: this.clearance })
    }.width('100%').height('100%').align(Alignment.Top).scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
  }
}

@Component
export struct SearchFilters {
  @Consume ui: HuiTheme;
  private categories: SegmentButtonV2Items = new SegmentButtonV2Items(
    TYPES.map((text: string): SegmentButtonV2ItemOptions => { return { text: text }; }));
  @State expanded: boolean = false;
  @ObjectLink feed: Feed;
  apply: (filters: Query) => void = () => {};
  private options(items: string[]): AppSelectOption[] {
    return items.map((label: string, index: number): AppSelectOption => { return { id: String(index), label: label }; });
  }
  private choose(index: number, group: number): void {
    const q = this.feed.filters;
    this.apply(new Query(q.kind, group === 0 ? index : q.order, group === 1 ? index : q.limit,
      group === 2 ? index : q.region));
  }

  build() {
    Column({ space: $r('app.float.hui_space_compact') }) {
      Row() {
        HuiSegmentButton({ theme: this.ui, items: this.categories, selectedIndex: this.feed.filters.kind,
          config: { compact: true, immersive: this.ui.immersive, inMaterialScope: true },
          onSelectedIndexChange: (index: number) => {
            if (index !== this.feed.filters.kind) { this.apply(new Query(index)); }
          } }).layoutWeight(1)
        if (this.feed.filters.orders().length) {
          IconAction({ selected: this.expanded, label: (this.expanded ? '收起筛选' : '展开筛选') +
            (this.feed.filters.hasFilters() ? '，已应用条件' : ''),
            symbol: $r('sys.symbol.slider_horizontal_2'), run: () => { this.expanded = !this.expanded; } })
        }
      }.width('100%')
      if (this.expanded && this.feed.filters.orders().length) {
        Scroll() {
          Row({ space: $r('app.float.hui_space_s') }) {
            HuiSelect({ theme: this.ui, options: this.options(this.feed.filters.orders()),
                selectedId: String(this.feed.filters.order), config: { font: { size: 13 }, immersive: this.ui.immersive },
                onChange: (id: string, index: number) => this.choose(index, 0) })
            if (this.feed.filters.kind < 2) {
              HuiSelect({ theme: this.ui, options: this.options(this.feed.filters.kind === 0 ? LENGTH : USERS),
                selectedId: String(this.feed.filters.limit), config: { font: { size: 13 }, immersive: this.ui.immersive },
                onChange: (id: string, index: number) => this.choose(index, 1) })
            }
            if (!this.feed.filters.kind) {
              HuiSelect({ theme: this.ui, options: this.options(REGIONS),
                selectedId: String(this.feed.filters.region), config: { font: { size: 13 }, immersive: this.ui.immersive },
                onChange: (id: string, index: number) => this.choose(index, 2) })
            }
          }
        }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      }
    }.width('100%')
  }
}
