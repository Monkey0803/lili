import { readingSurface } from '../ui/Appearance';
import { huiExtent, HuiButton, HuiTheme } from 'harmony_ui';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { Article, ArticleRef, Block, volume } from './Article';

@Component
export struct ArticlePage {
  @Consume wallpaperVisible: boolean;
  @Consume ui: HuiTheme;
  idValue: string = '';
  isVolume: boolean = false;
  topInset: number = 0;
  bottomInset: number = 0;
  list: Scroller = new Scroller();
  open: (id: string, collection: boolean) => void = () => {};
  web: () => void = () => {};
  @State article: Article = new Article();
  @State entries: ArticleRef[] = [];
  @State loading: boolean = true;
  @State failed: boolean = false;
  @State preview: string = '';
  @State live: string = '';
  @State missing: number[] = [];
  private generation: number = 0;

  aboutToAppear(): void { this.load(); }
  aboutToDisappear(): void { this.generation++; }

  private async load(): Promise<void> {
    const token = ++this.generation;
    this.loading = true;
    this.failed = false;
    try {
      if (this.isVolume) {
        const rows = await volume(this.idValue);
        if (token === this.generation) { this.entries = rows; }
      } else {
        const result = await new Article().load(this.idValue);
        if (token === this.generation) { this.article = result; }
      }
    } catch (_) {
      if (token === this.generation) { this.failed = true; }
    } finally {
      if (token === this.generation) { this.loading = false; }
    }
  }

  build() {
    Stack() {
      if (this.loading) {
        LoadingProgress().width($r('app.float.hui_size_32'))
      } else if (this.failed) {
        Column({ space: $r('app.float.hui_space_m') }) {
          Text('暂时无法读取正文').fontColor($r('app.color.secondary'))
          HuiButton({ theme: this.ui, label: '重试', onTap: () => this.load() })
          HuiButton({ theme: this.ui, label: '打开网页版', onTap: this.web })
        }
      } else {
        List({ scroller: this.list, space: huiExtent(this.getUIContext(), $r('app.float.hui_space_l')) }) {
          if (this.article.title) {
            ListItem() {
              Text(this.article.title).fontSize($r('app.float.hui_font_size_headline')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
            }
          }
          if (this.article.volume) {
            ListItem() {
              HuiButton({ theme: this.ui, label: '查看文集', onTap: () => this.open(String(this.article.volume), true) })
            }
          }
          ForEach(this.entries, (entry: ArticleRef) => {
            ListItem() {
              Text(entry.title).width('100%').padding({ top: 12, bottom: 12 }).fontColor($r('app.color.ink'))
                .onClick(() => this.open(String(entry.id), false))
            }
          }, (entry: ArticleRef) => String(entry.id))
          ForEach(this.article.blocks, (block: Block, index: number) => {
            ListItem() {
              if (block.text) {
                Text(block.text).fontSize(block.heading ? 20 : 17).lineHeight($r('app.float.hui_size_28'))
                  .fontWeight(block.heading ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor($r('app.color.ink')).copyOption(CopyOptions.LocalDevice)
              } else if (this.missing.includes(index)) {
                Text('图片加载失败').fontColor($r('app.color.secondary'))
              } else {
                Stack({ alignContent: Alignment.BottomEnd }) {
                  Image(block.image).width('100%').autoResize(true).objectFit(ImageFit.Contain)
                    .onError(() => { this.missing.push(index); }).onClick(() => { this.preview = block.image ?? ''; })
                  if (block.motion) {
                    HuiButton({ theme: this.ui, label: '播放实况', compact: true, onTap: () => { this.live = block.motion ?? ''; } })
                  }
                }
              }
            }
          }, (_block: Block, index: number) => String(index))
        }.width('100%').height('100%').backgroundColor(readingSurface(this.wallpaperVisible)).padding({ left: 18, right: 18 })
          .contentStartOffset(this.topInset + 12).contentEndOffset(this.bottomInset + 16)
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      }
      if (this.preview || this.live) {
        Stack({ alignContent: Alignment.TopEnd }) {
          if (this.live) {
            Video({ src: this.live }).autoPlay(true).controls(true).width('100%').height('100%')
          } else {
            Image(this.preview).objectFit(ImageFit.Contain).width('100%').height('100%')
              .onClick(() => { this.preview = ''; })
          }
          HuiButton({ theme: this.ui, label: '关闭', compact: true, onTap: () => { this.preview = ''; this.live = ''; } })
            .margin({ top: this.topInset, right: $r('app.float.hui_space_m') })
        }.backgroundColor(Color.Black).width('100%').height('100%')
      }
    }.width('100%').height('100%')
  }
}
