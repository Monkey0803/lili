import { KeyboardAvoidMode } from '@kit.ArkUI';
import { IconAction } from '../ui/Appearance';
import { HuiTheme, HuiTextArea } from '@yostar/harmony-ui';
import { fileIo, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { Community } from './Community';

const COMMENT_LIMIT: number = 1000;
const LIMIT: number = 3;
const ICONS: string[] = ['[doge]', '[笑哭]', '[吃瓜]', '[打call]', '[喜欢]', '[星星眼]', '[妙啊]', '[捂脸]', '[委屈]', '[点赞]', '😂', '❤️', '👍', '🎉'];

export async function encodePhoto(uri: string): Promise<ArrayBuffer> {
  try {
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const source = image.createImageSource(file.fd);
      try {
        const info = await source.getImageInfo();
        const size = info.size;
        const ratio = Math.min(1, 2048 / Math.max(size.width, size.height));
        const bitmap = await source.createPixelMap({ desiredSize: {
          width: Math.max(1, Math.round(size.width * ratio)), height: Math.max(1, Math.round(size.height * ratio))
        } });
        try {
          const packer = image.createImagePacker();
          try { return await packer.packToData(bitmap, { format: 'image/jpeg', quality: 88 }); }
          finally { await packer.release(); }
        } finally { await bitmap.release(); }
      } finally { await source.release(); }
    } finally { await fileIo.close(file); }
  } catch (_) { throw new Error('图片读取失败，请重新选择 JPG 或 PNG'); }
}

@Component
export struct CommentEditor {
  @Consume ui: HuiTheme;
  @ObjectLink model: Community;
  @State icons: boolean = false;
  @State picking: boolean = false;
  private closed: boolean = false;
  private controller: TextAreaController = new TextAreaController();
  private caret: number = -1;

  private previousMode: KeyboardAvoidMode = KeyboardAvoidMode.OFFSET;

  aboutToAppear(): void {
    this.previousMode = this.getUIContext().getKeyboardAvoidMode();
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
  }

  aboutToDisappear(): void {
    this.closed = true;
    this.getUIContext().setKeyboardAvoidMode(this.previousMode);
  }

  private async pick(): Promise<void> {
    const host = this.getUIContext().getHostContext();
    if (!host || this.picking || this.model.attachments.length >= LIMIT) { return; }
    this.picking = true;
    try {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = LIMIT - this.model.attachments.length;
      options.fileSuffixFilters = ['图片|.jpg,.jpeg,.png'];
      const paths = await new picker.DocumentViewPicker(host).select(options);
      if (this.closed || this.model.writing) { return; }
      this.model.attachments = Array.from(new Set<string>(this.model.attachments.concat(paths))).slice(0, LIMIT);
    } catch (_) { this.model.toast('未选择图片'); }
    finally { this.picking = false; }
  }

  private insert(icon: string): void {
    const text = this.model.draft;
    if (text.length + icon.length > COMMENT_LIMIT) { this.model.toast('评论已达长度上限'); return; }
    const i = this.caret < 0 ? text.length : Math.min(this.caret, text.length);
    this.model.draft = text.slice(0, i) + icon + text.slice(i);
    this.caret = i + icon.length;
    this.controller.caretPosition(this.caret);
  }

  build() {
    Column({ space: 6 }) {
      HuiTextArea({ theme: this.ui, text: this.model.draft, placeholder: '写下你的想法', controller: this.controller,
        limit: COMMENT_LIMIT, useImmersiveMaterial: false, onSelectionChange: (start: number, end: number) => { this.caret = end; },
        onChange: (text: string) => { this.model.draft = text; } }).height(80)
      if (this.model.attachments.length) {
        Row({ space: 10 }) {
          ForEach(this.model.attachments, (uri: string) => {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image(uri).width(56).height(56).borderRadius(8)
              SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([Color.White]).accessibilityText('移除图片')
                .height(24).width(24).borderRadius(12).backgroundColor('#AA000000')
                .onClick(() => { this.model.attachments = this.model.attachments.filter((v: string) => v !== uri); })
            }
          }, (uri: string) => uri)
        }.width('100%')
      }
      Row({ space: 20 }) {
        IconAction({ glass: false, label: this.icons ? '收起表情' : '表情',
          symbol: this.icons ? $r('sys.symbol.face_smiling_fill') : $r('sys.symbol.face_smiling'),
          run: () => { this.icons = !this.icons; } })
        IconAction({ glass: false, label: '添加图片', symbol: $r('sys.symbol.picture'),
          disabled: this.model.attachments.length >= LIMIT, run: () => this.pick() })
        if (this.model.attachments.length) {
          Text(this.model.attachments.length + '/' + LIMIT).fontSize(13).fontColor($r('app.color.secondary'))
        }
        Blank()
        Text(this.model.draft.length + '/' + COMMENT_LIMIT).fontColor($r('app.color.secondary')).fontSize(12)
      }.width('100%')
      if (this.icons) {
        Scroll() {
          Row({ space: 10 }) {
            ForEach(ICONS, (token: string) => {
              Text(token).height(38).padding({ left: 8, right: 8 }).fontSize(15)
                .backgroundColor($r('app.color.subtle')).borderRadius(10).onClick(() => this.insert(token))
            })
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      }
    }.width('100%')
  }
}
