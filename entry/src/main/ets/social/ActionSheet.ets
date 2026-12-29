import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { HuiEmptyState, HuiButton, HuiTheme, HuiSheetHeader, HuiChoiceChip } from 'harmony_ui';
import { IconAction, RetryAction } from '../ui/Appearance';
import { Community } from './Community';
import { encodePhoto } from '../data/LocalPhoto';
import { CommentEditor } from './CommentMedia';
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
    if (this.panel === '评论图片') {
      Column() {
        Row() {
          Text((this.model.photoIndex + 1) + ' / ' + this.model.gallery.length).fontColor(Color.White)
          Blank()
          IconAction({ glass: false, label: '关闭', symbol: $r('sys.symbol.xmark'), overVideo: true, run: () => { this.panel = ''; } })
        }.width('100%').padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') })
        Swiper() {
          ForEach(this.model.gallery, (url: string) => {
            Image(url).objectFit(ImageFit.Contain).width('100%').height('100%')
              .onClick(() => { this.panel = ''; })
          })
        }.index(this.model.photoIndex).loop(false).layoutWeight(1).width('100%')
          .onChange((index: number) => { this.model.photoIndex = index; })
      }.backgroundColor($r('app.color.hui_overlay_viewer')).width('100%').height('100%')
    } else {
      Scroll() {
        Column({ space: $r('app.float.hui_space_m') }) {
          HuiSheetHeader({ theme: this.ui, title: this.panel, locked: this.model.writing,
            close: () => { this.panel = ''; } }) {
            if (this.panel === '发表评论') {
              IconAction({ glass: false, label: '发送', symbol: $r('sys.symbol.paperplane_fill'), busy: this.model.writing,
                disabled: !this.model.draft.trim() && !this.model.attachments.length,
                run: () => this.model.send(encodePhoto) })
            }
          }
          if (this.panel === '登录') {
            Text('登录后即可参与互动。前往账号页将退出当前播放。').fontColor($r('app.color.ink')).fontSize($r('app.float.hui_font_size_compact')).width('100%')
            this.confirm('前往登录', () => { this.panel = ''; this.login(); })
          } else if (this.panel === '投币') {
            Text('已投 ' + this.model.donated + ' 枚，本视频最多 ' + this.model.limit + ' 枚。投币后无法撤销。')
              .width('100%').fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_section'))
            Row({ space: $r('app.float.hui_space_m') }) {
              ForEach([1, 2], (amount: number) => {
                if (amount + this.model.donated <= this.model.limit) {
                  HuiChoiceChip({ theme: this.ui, label: amount + ' 枚', block: true, selected: this.model.amount === amount,
                    onPick: () => { this.model.amount = amount; } }).layoutWeight(1)
                }
              })
            }.width('100%')
            if (this.model.ready) {
              HuiButton({ theme: this.ui, label: '确认投 ' + this.model.amount + ' 枚硬币',
                block: true, disabled: this.model.amount + this.model.donated > this.model.limit,
                onTap: () => this.model.confirmCoin() })
            } else {
              HuiButton({ theme: this.ui, label: '核对投币状态', block: true, loading: this.model.checking,
                onTap: () => this.model.check() })
            }
          } else if (this.panel === '取消关注') {
            Text('确定不再关注这位 UP 主？').fontColor($r('app.color.ink')).width('100%').fontSize($r('app.float.hui_font_size_compact'))
            this.confirm('确认取消关注', () => this.model.setFollow(false))
          } else if (this.panel === '发表评论') {
            if (this.model.target) {
              Text('回复 ' + this.model.target).fontColor(this.ui.accent).width('100%').maxLines(1).fontSize($r('app.float.hui_font_size_section'))
            }
            CommentEditor({ model: this.model })
          } else if (this.panel === '收藏到') {
            if (this.model.folderLoading) {
              LoadingProgress().width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).color(this.ui.accent)
            } else if (this.model.folderError) {
              RetryAction({ message: this.model.folderError, label: '重试加载收藏夹', run: () => this.model.openFolders() })
            } else if (!this.model.folders.length) {
              HuiEmptyState({ message: '暂无收藏夹，请先在哔哩哔哩创建', inlineHint: true })
            } else {
              List() {
                ForEach(this.model.folders, (folder: Folder) => {
                  ListItem() {
                    Row() {
                      Text(folder.title).fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink')).layoutWeight(1).maxLines(1)
                      if (this.model.selected.includes(folder.id)) {
                        SymbolGlyph($r('sys.symbol.checkmark')).fontSize($r('app.float.hui_icon_size_small')).fontColor([this.ui.accent])
                      }
                    }.width('100%').height($r('app.float.hui_tap_target_size')).accessibilitySelected(this.model.selected.includes(folder.id))
                      .onClick(() => this.model.selectFolder(folder.id))
                  }
                }, (folder: Folder) => String(folder.id))
              }.scrollBar(BarState.Off).width('100%').height(Math.min(256, this.model.folders.length * 48))
                .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
              this.confirm('保存收藏', () => this.model.confirmFolders())
            }
          }
        }.width('100%').padding({ left: $r('app.float.hui_space_xl'), right: $r('app.float.hui_space_xl'), bottom: $r('app.float.hui_space_xl') }).enabled(!this.model.writing)
      }.scrollBar(BarState.Off).width('100%').height('100%').align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
    }
  }
}
