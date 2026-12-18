import { HuiButton, HuiTheme, HuiSurface, HuiMaterial } from '@yostar/harmony-ui';
import { panelMotion, IconAction } from '../ui/Appearance';
import { Community } from './Community';
import { CommentEditor, encodePhoto } from './CommentMedia';
import { Folder } from './Api';

@Component
export struct ActionSheet {
  @Consume ui: HuiTheme;
  @ObjectLink model: Community;
  @Link panel: string;
  login: () => void = () => {};

  @Builder
  confirm(label: string, run: () => void) {
    HuiButton({ theme: this.ui, label: label, block: true, loading: this.model.writing, onTap: run })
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
            IconAction({ label: '关闭', symbol: $r('sys.symbol.xmark'), overVideo: true, run: () => { this.panel = ''; } })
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
            IconAction({ label: '取消', symbol: $r('sys.symbol.xmark'), disabled: this.model.writing,
              run: () => { this.panel = ''; } })
            Text(this.panel).layoutWeight(1).textAlign(TextAlign.Center)
              .fontWeight(FontWeight.Bold).fontSize(18).fontColor($r('app.color.ink'))
            if (this.panel === '发表评论') {
              IconAction({ label: '发送', symbol: $r('sys.symbol.paperplane_fill'), busy: this.model.writing,
                disabled: !this.model.draft.trim() && !this.model.attachments.length,
                run: () => this.model.send(encodePhoto) })
            } else { Blank().width(48) }
          }.width('100%')
          if (this.panel === '登录') {
            Text('登录后即可参与互动。前往账号页将退出当前播放。').fontColor($r('app.color.ink')).fontSize(15).width('100%')
            this.confirm('前往登录', () => { this.panel = ''; this.login(); })
          } else if (this.panel === '投币') {
            Text('已投 ' + this.model.donated + ' 枚，本视频最多 ' + this.model.limit + ' 枚。投币后无法撤销。')
              .width('100%').fontColor($r('app.color.secondary')).fontSize(14)
            Row({ space: 12 }) {
              ForEach([1, 2], (amount: number) => {
                if (amount + this.model.donated <= this.model.limit) {
                  Text(amount + ' 枚').fontSize(17).fontWeight(FontWeight.Medium).height(52).layoutWeight(1)
                    .textAlign(TextAlign.Center).borderRadius(12)
                    .backgroundColor(this.model.amount === amount ? this.ui.tint : $r('app.color.subtle'))
                    .fontColor(this.model.amount === amount ? this.ui.accent : $r('app.color.ink'))
                    .onClick(() => { this.model.amount = amount; })
                }
              })
            }.width('100%')
            Button('确认投 ' + this.model.amount + ' 枚硬币').backgroundColor(this.ui.fill).width('100%').height(44)
              .onClick(() => this.model.confirmCoin())
          } else if (this.panel === '取消关注') {
            Text('确定不再关注这位 UP 主？').fontColor($r('app.color.ink')).width('100%').fontSize(15)
            this.confirm('确认取消关注', () => this.model.setFollow(false))
          } else if (this.panel === '发表评论') {
            if (this.model.target) {
              Text('回复 ' + this.model.target).fontColor(this.ui.accent).width('100%').maxLines(1).fontSize(14)
            }
            CommentEditor({ model: this.model })
          } else if (this.panel === '收藏到') {
            if (this.model.folderLoading) {
              LoadingProgress().width(36).height(36).color(this.ui.accent)
            } else if (this.model.folderError) {
              Text(this.model.folderError + ' · 重试').fontSize(14).fontColor(this.ui.accent).height(44)
                .onClick(() => this.model.openFolders())
            } else if (!this.model.folders.length) {
              Text('暂无收藏夹，请先在哔哩哔哩创建').fontColor($r('app.color.ink')).fontSize(14)
            } else {
              List() {
                ForEach(this.model.folders, (folder: Folder) => {
                  ListItem() {
                    Row() {
                      Text(folder.title).fontSize(16).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(1)
                      if (this.model.selected.includes(folder.id)) {
                        SymbolGlyph($r('sys.symbol.checkmark')).fontSize(18).fontColor([this.ui.accent])
                      }
                    }.width('100%').height(48).accessibilitySelected(this.model.selected.includes(folder.id))
                      .onClick(() => this.model.selectFolder(folder.id))
                  }
                }, (folder: Folder) => String(folder.id))
              }.width('100%').height(Math.min(256, this.model.folders.length * 48))
              this.confirm('保存收藏', () => this.model.confirmFolders())
            }
          }
        }.width('100%').padding(20).backgroundColor($r('app.color.surface')).borderRadius(20)
            .attributeModifier(new HuiSurface(HuiMaterial.glass(this.ui.immersive))).enabled(!this.model.writing)
          .transition(panelMotion(false))
      }
    }.width('100%').height('100%')
  }
}
