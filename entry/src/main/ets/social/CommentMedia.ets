import { fileIo, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { Community } from './Community';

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
  @ObjectLink model: Community;
  @State icons: boolean = false;
  @State picking: boolean = false;
  private closed: boolean = false;
  private controller: TextAreaController = new TextAreaController();
  private caret: number = -1;

  aboutToDisappear(): void { this.closed = true; }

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
    if (text.length + icon.length > 1000) { this.model.toast('评论已达长度上限'); return; }
    const i = this.caret < 0 ? text.length : Math.min(this.caret, text.length);
    this.model.draft = text.slice(0, i) + icon + text.slice(i);
    this.caret = i + icon.length;
    this.controller.caretPosition(this.caret);
  }

  build() {
    Column({ space: 6 }) {
      TextArea({ text: this.model.draft, placeholder: '写下你的想法', controller: this.controller })
        .height(80).fontSize(15).backgroundColor('#F3F5FA').maxLength(1000)
        .onTextSelectionChange((start: number, end: number) => { this.caret = end; })
        .onChange((text: string) => { this.model.draft = text; })
      if (this.model.attachments.length) {
        Row({ space: 10 }) {
          ForEach(this.model.attachments, (uri: string) => {
            Stack({ alignContent: Alignment.TopEnd }) {
              Image(uri).width(56).height(56).borderRadius(8)
              Text('×').fontSize(17).textAlign(TextAlign.Center).fontColor(Color.White)
                .height(24).width(24).borderRadius(12).backgroundColor('#AA000000')
                .onClick(() => { this.model.attachments = this.model.attachments.filter((v: string) => v !== uri); })
            }
          }, (uri: string) => uri)
        }.width('100%')
      }
      Row({ space: 20 }) {
        Text('表情').fontSize(15).height(36).fontColor(this.icons ? '#DF3162' : '#465675')
          .onClick(() => { this.icons = !this.icons; })
        Text('图片 ' + this.model.attachments.length + '/' + LIMIT).height(36).fontSize(15)
          .fontColor(this.model.attachments.length < LIMIT ? '#465675' : '#989EAB').onClick(() => this.pick())
        Blank()
        Text(this.model.draft.length + '/1000').fontColor('#637087').fontSize(12)
      }.width('100%')
      if (this.icons) {
        Scroll() {
          Row({ space: 10 }) {
            ForEach(ICONS, (token: string) => {
              Text(token).height(38).padding({ left: 8, right: 8 }).fontSize(15)
                .backgroundColor('#F3F5FA').borderRadius(10).onClick(() => this.insert(token))
            })
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%')
      }
    }.width('100%')
  }
}
