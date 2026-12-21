import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { IconAction } from '../ui/Appearance';
import { HuiTheme, HuiTextArea } from 'harmony_ui';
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
  private controller: TextAreaController | undefined = this.createController();

  private createController(): TextAreaController | undefined {
    if (canIUse('SystemCapability.ArkUI.ArkUI.Full')) {
      // @SuppressWarnings syscap
      return new TextAreaController();
    }
    return undefined;
  }
  private caret: number = -1;

  aboutToDisappear(): void {
    this.closed = true;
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
    this.controller?.caretPosition(this.caret);
  }

  build() {
    Column({ space: $r('app.float.hui_space_compact') }) {
      HuiTextArea({ theme: this.ui, text: this.model.draft, placeholder: '写下你的想法', controller: this.controller,
        limit: COMMENT_LIMIT, useImmersiveMaterial: false, onSelectionChange: (start: number, end: number) => { this.caret = end; },
        onChange: (text: string) => { this.model.draft = text; } }).height($r('app.float.hui_size_80'))
      if (this.model.attachments.length) {
        Row({ space: $r('app.float.hui_space_dense') }) {
          ForEach(this.model.attachments, (uri: string, index: number) => {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image(uri).width($r('app.float.hui_row_height')).height($r('app.float.hui_row_height')).borderRadius($r('app.float.hui_radius_thumbnail'))
              SymbolGlyph($r('sys.symbol.xmark')).fontSize($r('app.float.hui_icon_16')).fontColor([Color.White])
                .accessibilityText('移除第' + (index + 1) + '张图片').accessibilityRole(AccessibilityRoleType.BUTTON)
                .responseRegion({ x: -20, y: 0, width: 44, height: 44 })
                .height($r('app.float.hui_size_24')).width($r('app.float.hui_size_24')).borderRadius($r('app.float.hui_radius_media')).backgroundColor($r('app.color.hui_overlay_dismiss'))
                .onClick(() => { this.model.attachments = this.model.attachments.filter((v: string) => v !== uri); })
            }
          }, (uri: string, index: number) => index + ':' + uri)
        }.width('100%')
      }
      Row({ space: $r('app.float.hui_space_xl') }) {
        IconAction({ glass: false, selected: this.icons, label: this.icons ? '收起表情' : '表情',
          symbol: this.icons ? $r('sys.symbol.face_smiling_fill') : $r('sys.symbol.face_smiling'),
          run: () => { this.icons = !this.icons; } })
        IconAction({ glass: false, label: '添加图片', symbol: $r('sys.symbol.picture'),
          disabled: this.model.attachments.length >= LIMIT, run: () => this.pick() })
        if (this.model.attachments.length) {
          Text(this.model.attachments.length + '/' + LIMIT).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
        }
        Blank()
        Text(this.model.draft.length + '/' + COMMENT_LIMIT).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_label'))
      }.width('100%')
      if (this.icons) {
        Scroll() {
          Row({ space: $r('app.float.hui_space_dense') }) {
            ForEach(ICONS, (token: string) => {
              Text(token).height($r('app.float.hui_control_compact')).padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s') }).fontSize($r('app.float.hui_font_size_compact'))
                .backgroundColor($r('app.color.subtle')).borderRadius($r('app.float.hui_radius_media')).onClick(() => this.insert(token))
            })
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
          .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      }
    }.width('100%')
  }
}
