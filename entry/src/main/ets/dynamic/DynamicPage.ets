import { Post } from './Activity';
import { Timeline } from './Timeline';
import { count } from '../data/Bili';

const INK: string = '#191D2A';
const PINK: string = '#E93669';
const GRAY: string = '#687188';

@Component
export struct DynamicPage {
  @ObjectLink model: Timeline;
  back: () => void = () => {};
  login: () => void = () => {};
  play: (id: string) => void = () => {};
  author: (uid: string, name: string) => void = () => {};
  open: (post: Post) => void = () => {};
  private list: Scroller = new Scroller();

  aboutToAppear(): void {
    this.model.author();
    this.model.load();
  }
  aboutToDisappear(): void { this.model.dispose(); }

  private switch(videos: boolean): void {
    if (this.model.videos === videos) { return; }
    this.list.scrollEdge(Edge.Top);
    this.model.switchTab(videos);
  }
  private changeFollow(): void {
    if (!this.model.user) { this.login(); return; }
    const run = (): void => {
      this.model.toggle().catch((e: Error) => {
        this.getUIContext().getPromptAction().showToast({ message: e.message || '操作失败' });
      });
    };
    if (!this.model.following) { run(); return; }
    this.getUIContext().showAlertDialog({ title: '取消关注', message: '确定不再关注' + this.model.name + '？',
      primaryButton: { value: '保留', action: () => {} }, secondaryButton: { value: '取消关注', action: run } });
  }

  @Builder
  profile() {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        Image(this.model.profile?.card.face || '').width(54).height(54).backgroundColor('#F3F4F7').borderRadius(27)
        Column({ space: 4 }) {
          Text(this.model.name).fontColor(INK).fontSize(18).fontWeight(FontWeight.Bold).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('UID ' + this.model.uid).fontSize(12).fontColor(GRAY)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        if (this.model.profile && this.model.user !== this.model.uid) {
          Button(this.model.following ? '已关注' : '＋ 关注').fontSize(14).height(34)
            .backgroundColor(this.model.following ? '#EFF1F6' : PINK)
            .fontColor(this.model.following ? GRAY : Color.White).enabled(!this.model.writing)
            .onClick(() => this.changeFollow())
        }
      }.width('100%')
      if (this.model.profile) {
        Text(count(this.model.profile.follower ?? this.model.profile.card.fans) + ' 粉丝    ' +
          count(this.model.profile.archive_count ?? 0) + ' 投稿').fontSize(14).fontWeight(FontWeight.Medium).fontColor(INK)
        if (this.model.profile.card.sign) {
          Text(this.model.profile.card.sign).fontColor(GRAY).fontSize(13).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      } else if (this.model.profileError) {
        Text('资料加载失败 · 重试').fontColor(PINK).fontSize(14).onClick(() => this.model.author())
      }
    }.padding(16).alignItems(HorizontalAlign.Start).backgroundColor(Color.White).width('100%').borderRadius(16)
  }

  @Builder
  mediaCard(item: Post) {
    Row({ space: 10 }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(item.cover).width(122).height(72).objectFit(ImageFit.Cover).backgroundColor('#EAECF2').borderRadius(8)
        Text(item.duration || '播放').fontSize(11).fontColor(Color.White).backgroundColor('#AA11131C')
          .borderRadius(4).padding(3).margin(4)
      }
      Text(item.title).fontSize(15).lineHeight(21).fontColor(INK).layoutWeight(1).maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').padding(10).backgroundColor(this.model.videos ? Color.White : '#F4F6FA')
      .borderRadius(12).onClick(() => this.play(item.bvid))
  }

  @Builder
  body(item: Post, full: boolean) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Image(item.avatar).width(36).height(36).backgroundColor('#EAECF2').borderRadius(18)
        Column({ space: 3 }) {
          Text(item.name).fontSize(15).fontColor(PINK).fontWeight(FontWeight.Medium).maxLines(1)
          Text(item.time).fontSize(12).fontColor(GRAY)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.onClick(() => { if (item.uid && item.uid !== this.model.uid) { this.author(item.uid, item.name); } })
      if (item.title && !item.bvid) {
        Text(item.title).fontColor(INK).fontWeight(FontWeight.Bold).fontSize(17)
      }
      if (item.text) {
        Text(item.text).width('100%').fontColor(INK).fontSize(15).lineHeight(23).maxLines(full ? 10000 : 5)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (item.bvid) { this.mediaCard(item) }
      if (item.pictures.length) {
        if (full) {
          ForEach(item.pictures, (pic: string) => {
            Image(pic).width('100%').autoResize(true).fitOriginalSize(true).objectFit(ImageFit.Contain).borderRadius(10)
          })
        } else {
          Row({ space: 5 }) {
            ForEach(item.pictures.slice(0, 3), (pic: string) => {
              Image(pic).layoutWeight(1).height(item.pictures.length === 1 ? 166 : 95)
                .objectFit(ImageFit.Cover).borderRadius(8).backgroundColor('#EAECF2')
            })
          }.width('100%')
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  card(item: Post, full: boolean) {
    Column({ space: 10 }) {
      this.body(item, full)
      if (item.original) {
        Column() { this.body(item.original, full) }.padding(12).width('100%').backgroundColor('#F6F7FA').borderRadius(10)
          .onClick(() => { if (item.original?.id) { this.open(item.original); } })
      }
      Divider().color('#EFF1F6')
      Row() {
        Text('转发 ' + count(item.shares) + '     评论 ' + count(item.replies) + '     赞 ' + count(item.likes))
          .fontColor(GRAY).fontSize(13).layoutWeight(1)
        if (!full) { Text('详情  ›').fontSize(13).fontColor(PINK).height(32) }
      }.width('100%')
    }.padding(14).width('100%').borderRadius(14).backgroundColor(Color.White)
      .onClick(() => { if (!full) { this.open(item); } })
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('‹  返回').fontSize(16).fontColor(PINK).width(66).height(44).onClick(this.back)
        Text(this.model.current ? '动态详情' : this.model.uid ? 'UP 主主页' : '关注动态')
          .fontWeight(FontWeight.Bold).fontSize(18).fontColor(INK).layoutWeight(1).textAlign(TextAlign.Center)
        Text(this.model.user || this.model.uid || this.model.current ? '刷新' : '').fontSize(15).fontColor(PINK).width(66).height(44).textAlign(TextAlign.End)
          .onClick(() => { if (!this.model.loading && !this.model.writing && (this.model.user || this.model.uid || this.model.current)) {
              this.list.scrollEdge(Edge.Top);
              this.model.author();
              this.model.load();
            } })
      }.width('100%')
      if (!this.model.uid && !this.model.current && !this.model.user) {
        Blank()
        Text('登录后查看你关注的 UP 主动态').fontSize(15).fontColor(GRAY)
        Button('扫码登录').backgroundColor(PINK).height(40).onClick(this.login)
        Blank()
      } else {
        if (this.model.uid) {
          this.profile()
          Row({ space: 24 }) {
            Text('视频投稿').fontSize(16).height(38).fontWeight(FontWeight.Medium)
              .fontColor(this.model.videos ? PINK : INK).onClick(() => this.switch(true))
            Text('动态').fontSize(16).height(38).fontWeight(FontWeight.Medium)
              .fontColor(this.model.videos ? INK : PINK).onClick(() => this.switch(false))
          }.width('100%').padding({ left: 8 })
          if (this.model.partial) {
            Text('投稿接口受限，仅展示搜索中 UID 匹配的视频').fontSize(12).fontColor(GRAY).width('100%')
          }
        }
        List({ scroller: this.list, space: 10 }) {
          if (this.model.current) {
            ListItem() { this.card(this.model.current, true) }
          } else {
            ForEach(this.model.rows, (v: Post) => {
              ListItem() {
                if (this.model.videos) { this.mediaCard(v) }
                else { this.card(v, false) }
              }
            }, (v: Post) => v.id)
          }
          ListItem() {
            Row() {
              if (this.model.loading) {
                LoadingProgress().color(PINK).width(34).height(34)
              } else if (this.model.error || this.model.next) {
                Text(this.model.error ? this.model.error + ' · 重试' : '加载更多').fontSize(14).height(48).fontColor(PINK)
                  .onClick(() => this.model.load(!!this.model.next))
              } else if (!this.model.current) {
                Text(this.model.rows.length ? '已到末尾' : '暂无内容').fontSize(14).fontColor(GRAY).height(44)
              }
            }.width('100%').justifyContent(FlexAlign.Center)
          }
        }.width('100%').layoutWeight(1)
      }
    }.width('100%').height('100%').padding({ left: 14, right: 14 }).backgroundColor('#F6F7FB')
  }
}
