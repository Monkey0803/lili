import { tileId } from '../motion/HomeTransition';
import { HuiTheme, HuiSearch } from 'harmony_ui';
import { readingSurface, IconAction } from '../ui/Appearance';
import { RestoreFrame } from '../ui/ListPositions';
import { TITLE_HEIGHT } from '../ui/NavigationStyle';
import { Feed } from '../data/Feed';
import { Discovery } from './Discovery';
import { Query } from './Query';
import { Hit } from './Lookup';

@Component
export struct SearchHitCard {
  @Consume wallpaperVisible: boolean;
  @Consume ui: HuiTheme;
  @Prop hit: Hit;
  openHit: (hit: Hit, key: string) => void = () => {};

  build() {
    Row({ space: $r('app.float.hui_space_m') }) {
      Image(this.hit.image).id(tileId(this.getUniqueId() + ':' + this.hit.id)).width(this.hit.link || this.hit.season ? 104 : 68).height($r('app.float.hui_size_68')).borderRadius(this.hit.link || this.hit.season ? 9 : 34)
        .objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle'))
      Column({ space: $r('app.float.hui_space_s') }) {
        Text(this.hit.title).fontSize($r('app.float.hui_font_size_body')).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.hit.subtitle).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph(this.hit.link ? $r('sys.symbol.link') : $r('sys.symbol.chevron_right')).fontSize($r('app.float.hui_icon_16')).fontColor([this.ui.accent])
    }.width('100%').padding({ top: $r('app.float.hui_space_xs'), bottom: $r('app.float.hui_space_xs') })
      .backgroundColor(readingSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_media')).onClick(() => this.openHit(this.hit, this.getUniqueId() + ':' + this.hit.id))
  }
}

@Component
export struct SearchHeader {
  @Consume ui: HuiTheme;
  @Link draft: string;
  @ObjectLink discovery: Discovery;
  @ObjectLink results: Feed;
  @Prop expanded: boolean;
  toggleFilters: () => void = () => {};
  focused: () => void = () => {};
  search: (value: string, filters?: Query) => void = () => {};

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      HuiSearch({ compact: true, theme: this.ui, inputId: 'query', limit: 100, text: this.draft, placeholder: '搜索视频、用户',
        useImmersiveMaterial: this.ui.immersive, onSearchFocus: () => {
          this.focused();
          this.discovery.input(this.draft);
        },
        onChange: (s: string) => {
          if (s !== this.draft) { this.draft = s; this.discovery.input(s); }
        }, onSubmit: (s: string) => this.search(s) }).layoutWeight(1)
      if (this.discovery.visible && this.draft.trim()) {
        IconAction({ compact: true, label: '搜索', symbol: $r('sys.symbol.magnifyingglass'), run: () => this.search(this.draft) })
      } else if (!this.discovery.visible && this.results.filters.orders().length) {
        IconAction({ compact: true, selected: this.expanded, label: (this.expanded ? '收起筛选' : '展开筛选') +
          (this.results.filters.hasFilters() ? '，已应用条件' : ''),
          symbol: $r('sys.symbol.slider_horizontal_2'), run: () => this.toggleFilters() })
      }
    }.width('100%').padding({ left: $r('app.float.hui_title_leading'), right: $r('app.float.hui_space_s') }).height(TITLE_HEIGHT)
      .onAppear(() => {
        // Removing the HDS bottom builder recreates the field that received focus.
        if (!this.discovery.visible) { return; }
        const ui = this.getUIContext();
        ui.postFrameCallback(new RestoreFrame(() => {
          if (this.discovery.visible) { ui.getFocusController().requestFocus('query'); }
        }));
      })
  }
}
