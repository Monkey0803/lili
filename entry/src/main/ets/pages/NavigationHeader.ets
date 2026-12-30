import { Toast } from 'toast_kit';
import { LengthMetrics } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { homeButtonBackground, TITLE_HEIGHT } from '../ui/NavigationStyle';
import { NavigationPage } from './NavigationPage';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiChipGroup, HuiChipGroupController, huiExtent, huiMenuOptions, HuiIconButton, HuiMaterial, HuiMenu, HuiSurface, HuiTheme } from 'harmony_ui';
import { IconAction, readingSurface } from '../ui/Appearance';
import { choiceMenu } from '../ui/Menu';
import { CATEGORIES, ORDERS, isFollowList } from '../series/Series';
import { Accounts } from '../account/Accounts';
import { Identity } from '../account/Passport';
import { CHANNELS, Feed } from '../data/Feed';
import { FeedTab } from '../data/Bili';

const ROOT_BUTTON_SIZE: number = 32;
const GROUP_HEIGHT: number = ROOT_BUTTON_SIZE + 8;

interface RootActionOptions {
  label: string;
  symbol?: Resource;
  selected?: boolean;
  run: () => void;
}

interface TitleChipsOptions {
  controller: HuiChipGroupController;
  labels: string[];
  selectedIndex: number;
  onPick: (index: number) => void;
}

@Component
export struct NavigationHeader {
  @Consume ui: HuiTheme;
  @Prop tab: number;
  @ObjectLink accounts: Accounts;
  @ObjectLink feed: Feed;
  @Link seriesKind: number;
  @Link seriesOrder: number;
  @Link seriesOrderVisible: boolean;
  seriesRoot: NavigationPage = new NavigationPage();
  dynamicRoot: NavigationPage = new NavigationPage();
  openLogin: () => void = () => {};
  openChannels: () => void = () => {};
  refreshHome: () => void = () => {};
  openSearch: () => void = () => {};
  switchTo: (index: number) => void = () => {};
  filters: HuiChipGroupController[] = [];
  private seriesTabs: Scroller = new Scroller();
  private homeLabels: string[] = ['推荐', '热门', '排行榜', '每周必看', '入站必刷', '桌面推荐'];

  private pickHome(index: number): void {
    if (this.feed.section === index) { return; }
    if (this.feed.section === FeedTab.Channel) { this.filters[0].remember(this.getUIContext()); }
    this.switchTo(index);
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
  rootAction($$: RootActionOptions) {
    if ($$.symbol) {
      Stack() {
        HuiIconButton({ theme: this.ui, compact: true, compactSize: ROOT_BUTTON_SIZE, label: $$.label,
          symbol: $$.symbol, iconSize: $r('app.float.hui_icon_16'), iconColor: this.ui.accent,
          onTap: () => $$.run() })
      }.height($r('app.float.hui_tap_target_size')).constraintSize({ minWidth: $r('app.float.hui_tap_target_size') })
    } else {
      Stack() {
        Text($$.label).maxLines(1).fontSize($r('app.float.hui_font_size_section')).maxFontScale(1.5)
          .fontColor($$.selected ? this.ui.accent : $r('app.color.ink'))
          .padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') })
          .height(ROOT_BUTTON_SIZE).borderRadius(ROOT_BUTTON_SIZE / 2)
          .backgroundColor(HuiMaterial.titleGlassEnabled(this.ui) ? Color.Transparent : homeButtonBackground())
          .attributeModifier(new HuiSurface(HuiMaterial.thinGlass(HuiMaterial.titleGlassEnabled(this.ui), this.ui)))
      }.height($r('app.float.hui_tap_target_size')).constraintSize({ minWidth: $r('app.float.hui_tap_target_size') })
        .accessibilityGroup(true).accessibilityRole(AccessibilityRoleType.BUTTON).accessibilitySelected($$.selected ?? false)
        .onClick(() => $$.run())
        .gesture(LongPressGesture().onAction(() => Toast.showIn(this.getUIContext(), $$.label)))
    }
  }

  @Builder
  rootRefresh(run: () => void) {
    this.rootAction({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), run: run })
  }

  @Builder
  titleChips($$: TitleChipsOptions) {
    HuiChipGroup({ controller: $$.controller, labels: $$.labels, theme: this.ui, edgeSpace: 0,
      itemHeight: ROOT_BUTTON_SIZE, groupHeight: GROUP_HEIGHT, titleBarShadow: false,
      titleBarBackground: homeButtonBackground(), textColor: $r('app.color.ink'), selectedTextColor: this.ui.accent,
      selectedIndex: $$.selectedIndex, onSelectedIndexChange: $$.onPick })
      .layoutWeight(1).clip(true)
  }

  @Builder
  homeChip(name: string, index: number) {
    this.rootAction({ label: name, selected: this.feed.section === index, run: () => this.pickHome(index) })
  }

  @Builder
  categories() {
    if (deviceInfo.apiAvailable('26.0.0')) {
      // Keep the same controller ID when replacing ChipGroupV2 with an unselected row.
      Scroll() {
        Row({ space: $r('app.float.hui_space_s') }) {
          ForEach(this.homeLabels, (name: string, index: number) => { this.homeChip(name, index) })
        }
      }.id(this.filters[0].id).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL).layoutWeight(1)
        .onSizeChange(() => this.filters[0].restore(this.getUIContext()))
    } else {
      List({ initialIndex: this.feed.section === FeedTab.Channel ? 0 : this.feed.section,
        space: huiExtent(this.getUIContext(), $r('app.float.hui_space_s')) }) {
        ForEach(this.homeLabels, (name: string, index: number) => {
          ListItem() { this.homeChip(name, index) }
        })
      }.listDirection(Axis.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
        .height($r('app.float.hui_tap_target_size')).edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }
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
          this.rootAction({
            label: name, selected: this.seriesKind === index,
            run: () => {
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
      Row() {
        Stack() {
          if (this.accounts.current) {
            Image(this.avatar()).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).borderRadius($r('app.float.hui_radius_round_18')).backgroundColor(this.ui.tint)
          } else {
            IconAction({ compact: true, label: '账号管理', symbol: $r('sys.symbol.person'), run: () => this.openLogin() })
          }
        }.width($r('app.float.hui_tap_target_size')).height($r('app.float.hui_tap_target_size')).accessibilityText('账号管理').onClick(() => { if (this.accounts.current) { this.openLogin(); } })
        // ChipGroupV2 selects its first item on remount when given an empty selection.
        if (deviceInfo.apiAvailable('26.0.0') && this.feed.section !== FeedTab.Channel) {
          this.titleChips({ controller: this.filters[0], labels: this.homeLabels,
            selectedIndex: this.feed.section, onPick: (index: number) => this.pickHome(index) })
        } else {
          this.categories()
        }
        Blank().width($r('app.float.hui_space_s'))
        this.rootAction({
          label: this.feed.section === FeedTab.Channel ? CHANNELS[this.feed.channel].name : '频道',
          selected: this.feed.section === FeedTab.Channel, run: this.openChannels
        })
        this.rootRefresh(this.refreshHome)
        this.rootAction({ label: '搜索', symbol: $r('sys.symbol.magnifyingglass'), run: this.openSearch })
      }.width('100%').padding({ left: $r('app.float.hui_space_xs'), right: $r('app.float.hui_space_xs') })
        .height(TITLE_HEIGHT)
    } else if (this.tab === 1) {
      Row({ space: $r('app.float.hui_space_s') }) {
        if (deviceInfo.apiAvailable('26.0.0')) {
          this.titleChips({ controller: this.filters[1], labels: CATEGORIES,
            selectedIndex: this.seriesKind, onPick: (index: number) => this.pickSeries(index) })
        } else {
          this.seriesCategories()
        }
        if (!isFollowList(this.seriesKind)) {
          Stack() {
            this.rootAction({ label: '排序，当前' + ORDERS[this.seriesOrder],
              symbol: $r('sys.symbol.sort'), run: () => { this.seriesOrderVisible = true; } })
          }.bindMenu(this.seriesOrderVisible, this.seriesOrderMenu(), huiMenuOptions(this.ui, {
            placement: Placement.BottomRight, onDisappear: () => { this.seriesOrderVisible = false; }
          }))
        }
        this.rootRefresh(() => this.seriesRoot.refresh())
      }.width('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_s') }).height(TITLE_HEIGHT)
    } else if (this.tab === 2 && this.accounts.current) {
      Row() {
        Blank()
        this.rootRefresh(() => this.dynamicRoot.refresh())
      }.width('100%').height(TITLE_HEIGHT).padding({ right: $r('app.float.hui_space_s') })
        .hitTestBehavior(HitTestMode.Transparent)
    }
  }
}

@Component
export struct RefreshHeader {
  @Prop showTitle: boolean = false;
  page: NavigationPage = new NavigationPage();

  build() {
    Row({ space: $r('app.float.hui_space_s') }) {
      if (this.showTitle) {
        Text(this.page.title).fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding($r('app.float.hui_space_s')).backgroundColor(readingSurface(true))
          .borderRadius($r('app.float.hui_radius_media')).margin({ left: $r('app.float.hui_title_leading') })
      }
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
