import { ListPositions } from '../ui/ListPositions';
import { PagedList } from '../ui/PagedList';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiExtent, huiReportScroll } from 'harmony_ui';
import { RetryAction } from '../ui/Appearance';
import { NavigationPage } from '../ui/NavigationPage';
import { HuiTheme, HuiButton, AppButtonVariant, huiConfirmDialog, HuiEmptyState, HuiChoiceChip } from 'harmony_ui';
import { Toast } from 'toast_kit';
import { Post } from './Activity';
import { Timeline, TimelineList } from './Timeline';
import { count } from '../data/Bili';

@Component
export struct DynamicPage {
  @Prop topInset: number = 0;
  @Consume ui: HuiTheme;
  @Prop clearance: number = 0;
  scroll: (delta: number, offset: number) => void = () => {};
  @ObjectLink model: Timeline;
  @State list: TimelineList = new TimelineList();
  private positions: ListPositions = new ListPositions();
  page: NavigationPage = new NavigationPage();
  login: () => void = () => {};
  play: (item: Post) => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  open: (post: Post) => void = () => {};

  aboutToAppear(): void {
    this.list = this.model.list;
    this.page.refresh = () => {
      if (this.list.loading || this.model.writing) { return; }
      this.positions.cancel();
      this.page.scroller.scrollEdge(Edge.Top);
      this.model.author();
      this.model.load();
    };
    this.model.author();
    this.model.load();
  }
  aboutToDisappear(): void { this.positions.cancel(); this.model.dispose(); }

  private switch(videos: boolean): void {
    if (this.model.videos === videos) { return; }
    this.positions.save(this.page.scroller, this.list.pagination);
    this.model.switchTab(videos);
    this.list = this.model.list;
    this.positions.restore(this.getUIContext(), this.page.scroller, this.list.pagination, this.topInset);
  }
  private changeFollow(): void {
    if (!this.model.user) { this.login(); return; }
    const run = (): void => {
      this.model.toggle().catch((e: Error) => {
        Toast.showIn(this.getUIContext(), '操作失败，请重试');
      });
    };
    if (!this.model.following) { run(); return; }
    huiConfirmDialog(this.getUIContext(), this.ui, '取消关注',
      '确定不再关注' + this.model.name + '？',
      '保留', '取消关注', run, false);
  }

  @Builder
  profile() {
    Column({ space: $r('app.float.hui_space_dense') }) {
      Row({ space: $r('app.float.hui_space_m') }) {
        Image(this.model.profile?.card.face || '').width($r('app.float.hui_size_54')).height($r('app.float.hui_size_54')).backgroundColor($r('app.color.start')).borderRadius($r('app.float.hui_radius_round_27'))
        Column({ space: $r('app.float.hui_space_xs') }) {
          Text(this.model.name).fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('UID ' + this.model.uid).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.model.profile && this.model.user !== this.model.uid) {
          HuiButton({ theme: this.ui, label: this.model.following ? '已关注' : '关注',
            compact: true, variant: this.model.following ? AppButtonVariant.SECONDARY : AppButtonVariant.PRIMARY,
            disabled: this.model.writing, immersive: this.ui.immersive, onTap: () => this.changeFollow() })
        }
      }.width('100%')
      if (this.model.profile) {
        Text(count(this.model.profile.follower ?? this.model.profile.card.fans) + ' 粉丝    ' +
          count(this.model.profile.archive_count ?? 0) + ' 投稿').fontSize($r('app.float.hui_font_size_section')).fontWeight(FontWeight.Medium).fontColor($r('app.color.ink'))
        if (this.model.profile.card.sign) {
          Text(this.model.profile.card.sign).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption')).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      } else if (this.model.profileError) {
        RetryAction({ message: '资料加载失败', run: () => this.model.author() })
      }
    }.padding($r('app.float.hui_space_l')).alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.surface')).width('100%').borderRadius($r('app.float.hui_radius_card'))
  }

  @Builder
  mediaCard(item: Post) {
    Row({ space: $r('app.float.hui_space_dense') }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(item.cover).width($r('app.float.result_cover_width')).height($r('app.float.hui_size_72')).objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_thumbnail'))
        Text(item.duration || '播放').fontSize($r('app.float.hui_font_size_metadata')).fontColor(Color.White).backgroundColor($r('app.color.hui_overlay_duration'))
          .borderRadius($r('app.float.hui_radius_badge')).padding($r('app.float.hui_space_xs')).margin($r('app.float.hui_space_xs'))
      }
      Text(item.title).fontSize($r('app.float.hui_font_size_compact')).lineHeight($r('app.float.hui_line_height_section')).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').padding($r('app.float.hui_space_dense')).backgroundColor(this.model.videos ? $r('app.color.surface') : $r('app.color.start'))
      .borderRadius($r('app.float.hui_radius_media')).onClick(() => this.play(item))
  }

  @Builder
  body(item: Post, full: boolean) {
    Column({ space: $r('app.float.hui_space_dense') }) {
      Row({ space: $r('app.float.hui_space_dense') }) {
        Image(item.avatar).width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_round_18'))
        Column({ space: $r('app.float.hui_space_xs') }) {
          Text(item.name).fontSize($r('app.float.hui_font_size_compact')).fontColor(this.ui.accent).fontWeight(FontWeight.Medium).maxLines(1)
          Text(item.time).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.onClick(() => { if (item.uid && item.uid !== this.model.uid) { this.author(item.uid, item.name); } })
      if (item.title && !item.bvid) {
        Text(item.title).fontColor($r('app.color.ink')).fontWeight(FontWeight.Bold).fontSize($r('app.float.hui_font_size_title'))
      }
      if (item.text) {
        Text(item.text).width('100%').fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_compact')).lineHeight($r('app.float.hui_line_height_body')).maxLines(full ? 10000 : 5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (item.bvid) { this.mediaCard(item) }
      if (item.pictures.length) {
        if (full) {
          ForEach(item.pictures, (pic: string) => {
            Image(pic).width('100%').autoResize(true).fitOriginalSize(true).objectFit(ImageFit.Contain).borderRadius($r('app.float.hui_radius_media'))
          })
        } else {
          Row({ space: $r('app.float.hui_space_xs') }) {
            ForEach(item.pictures.slice(0, 3), (pic: string) => {
              Image(pic).layoutWeight(1).height(item.pictures.length === 1 ? 166 : 95)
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
        Column() { this.body(item.original, full) }.padding($r('app.float.hui_space_m')).width('100%').backgroundColor($r('app.color.start')).borderRadius($r('app.float.hui_radius_media'))
          .onClick(() => { if (item.original?.id) { this.open(item.original); } })
      }
      Divider().color($r('app.color.subtle'))
      Row() {
        Text('转发 ' + count(item.shares) + '     评论 ' + count(item.replies) + '     赞 ' + count(item.likes))
          .fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption')).layoutWeight(1)
        if (!full) { Text('详情').fontSize($r('app.float.hui_font_size_caption')).fontColor(this.ui.accent).height($r('app.float.hui_size_32')) }
      }.width('100%')
    }.padding($r('app.float.hui_space_m')).width('100%').borderRadius($r('app.float.hui_radius_round_14')).backgroundColor($r('app.color.surface'))
      .onClick(() => { if (!full) { this.open(item); } })
  }

  private prefetch(): void {
    if (!this.positions.restoring && !this.list.loading && !this.model.current && !this.list.error && this.list.next &&
      this.list.pagination.take(this.list.rows.length + (this.model.uid ? 1 : 0))) {
      this.model.load(true);
    }
  }

  build() {
    Column({ space: $r('app.float.hui_space_dense') }) {
      if (!this.model.uid && !this.model.current && !this.model.user) {
        Blank()
        Text('登录后查看你关注的 UP 主动态').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.secondary'))
        HuiButton({ theme: this.ui, label: '登录', immersive: this.ui.immersive, onTap: this.login })
        Blank()
      } else {
        List({ scroller: this.page.scroller, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_dense')) }) {
          if (this.model.uid) {
            ListItem() {
              Column({ space: $r('app.float.hui_space_dense') }) {
                this.profile()
                Row({ space: $r('app.float.hui_space_xxl') }) {
                  HuiChoiceChip({ theme: this.ui, label: '视频投稿', compact: true, selected: this.model.videos,
                    onPick: () => this.switch(true) })
                  HuiChoiceChip({ theme: this.ui, label: '动态', compact: true, selected: !this.model.videos,
                    onPick: () => this.switch(false) })
                }.width('100%').padding({ left: $r('app.float.hui_space_s') })
                if (this.list.partial) {
                  Text('投稿接口受限，仅展示搜索中 UID 匹配的视频').fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary')).width('100%')
                }
              }.width('100%')
            }
          }
          if (this.model.current) {
            ListItem() { this.card(this.model.current, true) }
          } else {
            ForEach(this.list.rows, (v: Post) => {
              ListItem() {
                if (this.model.videos) { this.mediaCard(v) }
                else { this.card(v, false) }
              }
            }, (v: Post) => (this.model.videos ? 'v:' : 'p:') + v.id)
          }
          ListItem() {
            Row() {
              if (this.list.loading) {
                LoadingProgress().color(this.ui.accent).width($r('app.float.hui_size_34')).height($r('app.float.hui_size_34'))
              } else if (this.list.error) {
                RetryAction({ message: this.list.error, run: () => this.model.load(!!this.list.next) })
              } else if (!this.model.current && !this.list.next) {
                HuiEmptyState({ message: this.list.rows.length ? '已到末尾' : '暂无内容' }).height($r('app.float.hui_control_small'))
              }
            }.width('100%').justifyContent(FlexAlign.Center)
          }
        }.width('100%').layoutWeight(1).contentStartOffset(this.topInset).contentEndOffset(this.clearance)
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
          .attributeModifier(new PagedList(this.list.pagination, () => this.prefetch(), false, (delta: number) => {
            if (!this.positions.restoring) { huiReportScroll(this.page.scroller, delta, this.scroll); }
          }))
      }
    }.width('100%').height('100%').padding({ left: $r('app.float.hui_space_m'), right: $r('app.float.hui_space_m') }).backgroundColor($r('app.color.start'))
  }
}
