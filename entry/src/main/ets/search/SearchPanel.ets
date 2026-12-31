import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { SegmentButtonV2Items, SegmentButtonV2ItemOptions } from '@kit.ArkUI';
import { HuiTheme, HuiSelect, AppSelectOption, huiConfirmDialog, HuiSegmentButton, HuiCard } from 'harmony_ui';
import { wallpaperSurface, IconAction, RetryAction } from '../ui/Appearance';
import { Discovery } from './Discovery';
import { Feed } from '../data/Feed';
import { LENGTH, Query, REGIONS, TYPES, USERS } from './Query';

@Component
export struct SearchPanel {
  @Consume wallpaperVisible: boolean;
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

  // Match the settings page: headings over a wallpaper keep a contrast shadow, sections sit in cards.
  private headingPadding(): Padding {
    return this.wallpaperVisible ? { left: $r('app.float.hui_space_xs'), top: $r('app.float.hui_settings_section_top'),
      bottom: $r('app.float.hui_space_s') } : {};
  }

  private cardSurface(): ResourceColor {
    return wallpaperSurface(this.wallpaperVisible);
  }

  // Headings stay inline rather than using a @Builder parameter, which does not refresh when only the title changes.
  @Builder
  history() {
    Row({ space: $r('app.float.hui_space_l') }) {
      if (this.wallpaperVisible) {
        Text(this.model.editing ? '搜索历史 · 点击移除' : '搜索历史')
          .fontSize($r('app.float.hui_font_size_section')).fontWeight(FontWeight.Medium)
          .lineHeight($r('app.float.hui_line_height_section')).fontColor($r('app.color.ink'))
          .textShadow([{ radius: 2, color: $r('app.color.start') }, { radius: 5, color: $r('app.color.start') }])
          .layoutWeight(1)
      } else {
        Text(this.model.editing ? '搜索历史 · 点击移除' : '搜索历史')
          .fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).layoutWeight(1)
      }
      if (this.model.editing) {
        IconAction({ label: '清空搜索历史', symbol: $r('sys.symbol.trash'), run: () => this.clear() })
      }
      IconAction({ label: this.model.editing ? '完成' : '管理搜索历史',
        symbol: this.model.editing ? $r('sys.symbol.checkmark') : $r('sys.symbol.pencil_line'),
        run: () => { this.model.editing = !this.model.editing; } })
    }.width('100%').padding(this.headingPadding())
    HuiCard({ theme: this.ui, surface: this.cardSurface() }) {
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
      }.width('100%').padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_s'),
        top: $r('app.float.hui_space_m'), bottom: $r('app.float.hui_space_s') })
    }
  }

  @Builder
  entries(ranked: boolean) {
    if (this.model.pending) {
      HuiCard({ theme: this.ui, surface: this.cardSurface() }) {
        Row() {
          LoadingProgress().color(this.ui.accent).width($r('app.float.hui_size_32')).height($r('app.float.hui_size_32'))
        }.width('100%').justifyContent(FlexAlign.Center).padding($r('app.float.hui_space_m'))
      }
    } else if (this.model.error) {
      HuiCard({ theme: this.ui, surface: this.cardSurface() }) {
        Row() {
          RetryAction({ message: '暂时无法加载', label: '重试搜索建议', run: () => this.model.input(this.text, true) })
        }.width('100%').padding($r('app.float.hui_space_m'))
      }
    } else if ((ranked ? this.model.hot : this.model.hints).length) {
      HuiCard({ theme: this.ui, surface: this.cardSurface() }) {
        ForEach((ranked ? this.model.hot : this.model.hints), (word: string, i: number) => {
          Row({ space: $r('app.float.hui_space_dense') }) {
            if (ranked) {
              Text(String(i + 1)).width($r('app.float.hui_size_23')).fontWeight(FontWeight.Bold).fontSize($r('app.float.hui_font_size_body'))
                .fontColor(i < 3 ? this.ui.accent : $r('app.color.secondary'))
            }
            Text(word).fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            SymbolGlyph($r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_14')).fontColor([$r('app.color.secondary')])
          }.width('100%').constraintSize({ minHeight: $r('app.float.hui_tap_target_size') })
            .padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') }).onClick(() => this.submit(word))
          if (i < (ranked ? this.model.hot : this.model.hints).length - 1) { Divider().color($r('app.color.subtle')).width('90%') }
        })
      }
    }
  }

  build() {
    Scroll(this.list) {
      Column({ space: $r('app.float.hui_space_dense') }) {
        if (!this.text.trim()) {
          if (this.model.history.length) { this.history() }
          Row({ space: $r('app.float.hui_space_l') }) {
            if (this.wallpaperVisible) {
              Text('热搜榜').fontSize($r('app.float.hui_font_size_section')).fontWeight(FontWeight.Medium)
                .lineHeight($r('app.float.hui_line_height_section')).fontColor($r('app.color.ink'))
                .textShadow([{ radius: 2, color: $r('app.color.start') }, { radius: 5, color: $r('app.color.start') }])
                .layoutWeight(1)
            } else {
              Text('热搜榜').fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).layoutWeight(1)
            }
            IconAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), run: () => this.model.input('', true) })
          }.width('100%').padding(this.headingPadding())
          this.entries(true)
        } else {
          HuiCard({ theme: this.ui, surface: this.cardSurface() }) {
            Text('搜索「' + this.text.trim() + '」').fontSize($r('app.float.hui_font_size_compact')).fontColor(this.ui.accent).height($r('app.float.hui_tap_target_size'))
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              .padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') }).onClick(() => this.submit(this.text))
          }
          this.entries(false)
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
  @Prop expanded: boolean;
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

  @Builder
  filterSelect(items: string[], selected: number, group: number) {
    HuiSelect({ theme: this.ui, options: this.options(items), selectedId: String(selected),
      config: { font: { size: 13 }, immersive: this.ui.immersive },
      onChange: (_id: string, index: number) => this.choose(index, group) })
  }

  build() {
    Column() {
      Row() {
        HuiSegmentButton({ theme: this.ui, items: this.categories, selectedIndex: this.feed.filters.kind,
          config: { compact: true, immersive: this.ui.immersive, inMaterialScope: true },
          onSelectedIndexChange: (index: number) => {
            if (index !== this.feed.filters.kind) { this.apply(new Query(index)); }
          } }).layoutWeight(1)
      }.width('100%').height($r('app.float.hui_tap_target_size'))
      if (this.expanded) {
        Row({ space: $r('app.float.hui_space_s') }) {
          Scroll() {
            Row({ space: $r('app.float.hui_space_s') }) {
              this.filterSelect(this.feed.filters.orders(), this.feed.filters.order, 0)
              if (this.feed.filters.kind < 2) {
                this.filterSelect(this.feed.filters.kind === 0 ? LENGTH : USERS, this.feed.filters.limit, 1)
              }
              if (!this.feed.filters.kind) {
                this.filterSelect(REGIONS, this.feed.filters.region, 2)
              }
            }
          }.layoutWeight(1).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
          if (this.feed.filters.hasFilters()) {
            IconAction({ compact: true, label: '重置搜索筛选', symbol: $r('sys.symbol.arrow_counterclockwise'),
              run: () => this.apply(new Query(this.feed.filters.kind)) })
          }
        }.width('100%').height($r('app.float.hui_tap_target_size'))
      }
    }.width('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
  }
}
