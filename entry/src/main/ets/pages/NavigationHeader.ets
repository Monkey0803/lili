import { TabPositions } from '../motion/Feedback';
import { Motion, Tempo } from 'harmony_motion';
import { LengthMetrics } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { TITLE_HEIGHT } from '../ui/NavigationStyle';
import { NavigationPage } from './NavigationPage';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiChipGroup, HuiChipGroupController, huiExtent, huiMenuOptions, HuiMenu, HuiTheme } from 'harmony_ui';
import { IconAction } from '../ui/Appearance';
import { choiceMenu } from '../ui/Menu';
import { CATEGORIES, ORDERS, isFollowList } from '../series/Series';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { CHANNELS, Feed } from '../data/Feed';
import { FeedTab } from '../data/Bili';

interface CategoryOptions { index?: number; label: string; selected: boolean; dropdown: boolean; weight: number; pick: () => void }

@Component
export struct NavigationHeader {
  @Consume ui: HuiTheme;
  @State indicator: TabPositions = new TabPositions();
  @Prop tab: number;
  @ObjectLink accounts: Accounts;
  @ObjectLink feed: Feed;
  @Link channelsVisible: boolean;
  @Link seriesKind: number;
  @Link seriesOrder: number;
  @Link seriesOrderVisible: boolean;
  seriesRoot: NavigationPage = new NavigationPage();
  dynamicRoot: NavigationPage = new NavigationPage();
  openLogin: () => void = () => {};
  openSearch: () => void = () => {};
  switchTo: (index: number) => void = () => {};
  filters: HuiChipGroupController[] = [];
  private seriesTabs: Scroller = new Scroller();
  private tabs: string[] = ['推荐', '热门', '排行榜', '频道'];
  private homeLabels: string[] = this.tabs.slice(0, FeedTab.Channel);

  private pickHome(index: number): void {
    if (index === FeedTab.Channel) { this.channelsVisible = true; }
    else if (this.feed.section !== index) { this.switchTo(index); }
  }

  private pickSeries(index: number): void {
    if (this.seriesKind === index) { return; }
    // The sort action changes the available width when entering or leaving a follow list.
    if (isFollowList(this.seriesKind) !== isFollowList(index)) {
      this.filters[1].remember(this.getUIContext());
    }
    this.seriesKind = index;
  }

  private avatar(): string {
    return this.accounts.profiles.find((p: Identity) => p.uid === this.accounts.current)?.avatar ?? '';
  }
  @Builder
  categoryItem($$: CategoryOptions) {
    Column({ space: $r('app.float.hui_space_xs') }) {
      Row() {
        Text($$.label)
          .maxLines(1).maxFontSize($$.selected ? $r('app.float.hui_font_size_title') : $r('app.float.hui_font_size_body')).minFontSize($r('app.float.category_min_font'))
          .flexShrink(1)
          .fontWeight($$.selected ? FontWeight.Bold : FontWeight.Medium)
          .fontColor($$.selected ? $r('app.color.ink') : $r('app.color.secondary'))
        if ($$.dropdown) {
          SymbolGlyph($r('sys.symbol.chevron_down')).fontSize($r('app.float.hui_icon_12')).fontColor([$r('app.color.secondary')])
        }
      }.height($r('app.float.hui_size_26')).padding({ left: 2, right: 2 })
      Row().width($r('app.float.hui_size_20')).height($r('app.float.hui_indicator_height')).borderRadius($r('app.float.hui_radius_indicator'))
        .backgroundColor(($$.index === undefined ? $$.selected : $$.index === 0) ? this.ui.accent : Color.Transparent)
        .translate({ x: $$.index === 0 ? this.indicator.delta(this.feed.section) : 0 })
        .animation(Motion.options(Tempo.Feedback))
    }.height($r('app.float.hui_tap_target_size')).justifyContent(FlexAlign.Center).layoutWeight($$.weight)
      .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON).accessibilitySelected($$.selected)
      .onAreaChange((_old: Area, area: Area) => {
        if ($$.index !== undefined) { this.indicator.measure($$.index, area); }
      })
      .onClick(() => $$.pick())
  }

  @Builder
  categories() {
    Row() {
      ForEach(this.tabs, (name: string, index: number) => {
        this.categoryItem({
          index: index, label: index === FeedTab.Channel && this.feed.section === index ? CHANNELS[this.feed.channel].name : name,
          selected: this.feed.section === index, dropdown: index === FeedTab.Channel,
          weight: index < FeedTab.Ranking ? 1 : 1.35,
          pick: () => this.pickHome(index)
        })
      })
    }.layoutWeight(1)
  }

  @Builder
  seriesOrderMenu() {
    HuiMenu(choiceMenu(ORDERS, this.seriesOrder, (index: number) => {
      this.seriesOrder = index;
    }, $r('sys.symbol.checkmark')).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  seriesCategories() {
    List({ scroller: this.seriesTabs, initialIndex: this.seriesKind, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_l')) }) {
      ForEach(CATEGORIES, (name: string, index: number) => {
        ListItem() {
          this.categoryItem({
            label: name, selected: this.seriesKind === index, dropdown: false, weight: 0,
            pick: () => {
              this.pickSeries(index);
              this.seriesTabs.scrollToIndex(index, true, ScrollAlign.CENTER);
            }
          })
        }
      })
    }.listDirection(Axis.Horizontal).scrollBar(BarState.Off).fadingEdge(true, { fadingEdgeLength: LengthMetrics.vp(16) })
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .height($r('app.float.hui_tap_target_size')).layoutWeight(1)
  }

  build() {
    if (this.tab === 0) {
      Row({ space: $r('app.float.hui_space_s') }) {
        Stack() {
          if (this.accounts.current) {
            Image(this.avatar()).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).borderRadius($r('app.float.hui_radius_round_18')).backgroundColor(this.ui.tint)
          } else {
            IconAction({ compact: true, label: '账号管理', symbol: $r('sys.symbol.person'), run: () => this.openLogin() })
          }
        }.width($r('app.float.hui_tap_target_size')).height($r('app.float.hui_tap_target_size')).accessibilityText('账号管理').onClick(() => { if (this.accounts.current) { this.openLogin(); } })
        if (deviceInfo.apiAvailable('26.0.0')) {
          // Channel is a separate button. No regular chip is selected while viewing a channel.
          HuiChipGroup({ controller: this.filters[0], labels: this.homeLabels, theme: this.ui, edgeSpace: 0,
            groupHeight: huiExtent(this.getUIContext(), $r('app.float.hui_choice_compact')),
            selectedIndex: this.feed.section === FeedTab.Channel ? -1 : this.feed.section,
            onSelectedIndexChange: (index: number) => this.pickHome(index) })
            .layoutWeight(1).clip(true)
          this.categoryItem({
            label: this.feed.section === FeedTab.Channel ? CHANNELS[this.feed.channel].name : '频道',
            selected: this.feed.section === FeedTab.Channel, dropdown: true, weight: 0,
            pick: () => this.pickHome(FeedTab.Channel)
          })
        } else {
          this.categories()
        }
        IconAction({ compact: true, label: '搜索', symbol: $r('sys.symbol.magnifyingglass'), run: () => {
          this.openSearch();
        } })
      }.width('100%').padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') }).height(TITLE_HEIGHT)
    } else if (this.tab === 1) {
      Row({ space: $r('app.float.hui_space_s') }) {
        if (deviceInfo.apiAvailable('26.0.0')) {
          HuiChipGroup({ controller: this.filters[1], labels: CATEGORIES, theme: this.ui, edgeSpace: 0,
            groupHeight: huiExtent(this.getUIContext(), $r('app.float.hui_choice_compact')),
            selectedIndex: this.seriesKind, onSelectedIndexChange: (index: number) => this.pickSeries(index) })
            .layoutWeight(1).clip(true)
        } else {
          this.seriesCategories()
        }
        if (!isFollowList(this.seriesKind)) {
          IconAction({ compact: true, label: '排序，当前' + ORDERS[this.seriesOrder],
            symbol: $r('sys.symbol.sort'), run: () => { this.seriesOrderVisible = true; } })
            .bindMenu(this.seriesOrderVisible, this.seriesOrderMenu(), huiMenuOptions(this.ui, {
              placement: Placement.BottomRight, onDisappear: () => { this.seriesOrderVisible = false; }
            }))
        }
        RefreshAction(this.seriesRoot)
      }.width('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_s') }).height(TITLE_HEIGHT)
    } else if (this.tab === 2 && this.accounts.current) {
      RefreshHeader({ page: this.dynamicRoot })
    }
  }
}

@Component
export struct RefreshHeader {
  page: NavigationPage = new NavigationPage();

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      Blank()
      RefreshAction(this.page)
    }.width('100%').height(TITLE_HEIGHT).padding({ right: $r('app.float.hui_space_s') }).hitTestBehavior(HitTestMode.Transparent)
  }
}


@Builder
function RefreshAction(page: NavigationPage) {
  IconAction({ compact: true, label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'),
    run: () => page.refresh() })
}
