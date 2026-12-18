import { Community } from './Community';
import { CommentEditor, encodePhoto } from './CommentMedia';
import { Folder } from './Api';

const PINK: string = '#E93669';
const INK: string = '#191D2A';

@Component
export struct ActionSheet {
  @ObjectLink model: Community;
  @Link panel: string;
  login: () => void = () => {};

  @Builder
  confirm(label: string, run: () => void) {
    Button(label).backgroundColor(PINK).height(44).width('100%').fontSize(16)
      .enabled(!this.model.writing).onClick(run)
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row().width('100%').height('100%').backgroundColor('#66000000')
        .onClick(() => { if (!this.model.writing) { this.panel = ''; } })
      if (this.panel === '评论图片') {
        Column() {
          Row() {
            Text((this.model.photoIndex + 1) + ' / ' + this.model.gallery.length).fontColor(Color.White)
            Blank()
            Text('关闭').fontColor(Color.White).height(48).onClick(() => { this.panel = ''; })
          }.width('100%').padding({ left: 18, right: 18 })
          Swiper() {
            ForEach(this.model.gallery, (url: string) => {
              Image(url).objectFit(ImageFit.Contain).width('100%').height('100%')
                .onClick(() => { this.panel = ''; })
            })
          }.index(this.model.photoIndex).loop(false).layoutWeight(1).width('100%')
            .onChange((index: number) => { this.model.photoIndex = index; })
        }.backgroundColor('#141414').width('100%').height('100%')
      } else {
        Column({ space: 14 }) {
          Row() {
            if (this.panel === '发表评论') {
              Button('发送').height(34).width(74).fontSize(15).backgroundColor(PINK).margin({ right: 12 })
                .enabled((this.model.draft.trim().length > 0 || this.model.attachments.length > 0) && !this.model.writing)
                .onClick(() => this.model.send(encodePhoto))
            }
            Text(this.panel).fontWeight(FontWeight.Bold).fontSize(18).fontColor(INK)
            Blank()
            Text('取消').fontSize(14).fontColor('#687188').height(34)
              .onClick(() => { if (!this.model.writing) { this.panel = ''; } })
          }.width('100%')
          if (this.panel === '登录') {
            Text('登录后即可参与互动。前往账号页将退出当前播放。').fontColor(INK).fontSize(15).width('100%')
            this.confirm('前往登录', () => { this.panel = ''; this.login(); })
          } else if (this.panel === '投币') {
            Text('已投 ' + this.model.donated + ' 枚，本视频最多 ' + this.model.limit + ' 枚。投币后无法撤销。')
              .width('100%').fontColor('#5A6376').fontSize(14)
            Row({ space: 12 }) {
              ForEach([1, 2], (amount: number) => {
                if (amount + this.model.donated <= this.model.limit) {
                  Text(amount + ' 枚').fontSize(17).fontWeight(FontWeight.Medium).height(52).layoutWeight(1)
                    .textAlign(TextAlign.Center).borderRadius(12)
                    .backgroundColor(this.model.amount === amount ? '#FFE8EF' : '#F1F3F8')
                    .fontColor(this.model.amount === amount ? PINK : INK)
                    .onClick(() => { this.model.amount = amount; })
                }
              })
            }.width('100%')
            Button('确认投 ' + this.model.amount + ' 枚硬币').backgroundColor(PINK).width('100%').height(44)
              .onClick(() => this.model.confirmCoin())
          } else if (this.panel === '取消关注') {
            Text('确定不再关注这位 UP 主？').fontColor(INK).width('100%').fontSize(15)
            this.confirm('确认取消关注', () => this.model.setFollow(false))
          } else if (this.panel === '发表评论') {
            if (this.model.target) {
              Text('回复 ' + this.model.target).fontColor(PINK).width('100%').maxLines(1).fontSize(14)
            }
            CommentEditor({ model: this.model })
          } else if (this.panel === '收藏到') {
            if (this.model.folderLoading) {
              LoadingProgress().width(36).height(36).color(PINK)
            } else if (this.model.folderError) {
              Text(this.model.folderError + ' · 重试').fontSize(14).fontColor(PINK).height(44)
                .onClick(() => this.model.openFolders())
            } else if (!this.model.folders.length) {
              Text('暂无收藏夹，请先在哔哩哔哩创建').fontColor(INK).fontSize(14)
            } else {
              List() {
                ForEach(this.model.folders, (folder: Folder) => {
                  ListItem() {
                    Row() {
                      Text(folder.title).fontSize(16).fontColor(INK).layoutWeight(1).maxLines(1)
                      Text(this.model.selected.includes(folder.id) ? '已选 ✓' : '未选').fontSize(14)
                        .fontColor(this.model.selected.includes(folder.id) ? PINK : '#767F92')
                    }.width('100%').height(48).onClick(() => this.model.selectFolder(folder.id))
                  }
                }, (folder: Folder) => String(folder.id))
              }.width('100%').height(Math.min(256, this.model.folders.length * 48))
              this.confirm('保存收藏', () => this.model.confirmFolders())
            }
          }
          if (this.model.writing) { Text('正在提交…').fontSize(13).fontColor('#687188') }
        }.width('100%').padding(20).backgroundColor(Color.White).borderRadius(20).enabled(!this.model.writing)
      }
    }.width('100%').height('100%')
  }
}
