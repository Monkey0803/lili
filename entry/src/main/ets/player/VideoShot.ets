import { common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';

async function frame(surface: string): Promise<image.PixelMap | undefined> {
  try {
    return await image.createPixelMapFromSurfaceWithTransformation(surface, true);
  } catch (_) { return undefined; }
}

async function writePng(path: string, bytes: ArrayBuffer, create: boolean): Promise<void> {
  try {
    const file = await fileIo.open(path, fileIo.OpenMode.WRITE_ONLY |
      (create ? fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC : 0));
    try {
      if (await fileIo.write(file.fd, bytes) !== bytes.byteLength) { throw new Error('Incomplete image'); }
    } finally { await fileIo.close(file); }
  } catch (_) { throw new Error('PNG write failed'); }
}

async function remove(path: string): Promise<void> {
  if (!path) { return; }
  try { await fileIo.unlink(path); } catch (_) { /* Cache may have been evicted. */ }
}

let serial: number = 0;

@Observed
export class VideoShot {
  uri: string = '';
  private pending?: Promise<image.PixelMap | undefined>;
  private latest: number = 0;
  private path: string = '';
  private closed: boolean = false;
  private saves: number = 0;
  private previewPath: string = '';
  saved: () => void = () => {};
  notify: (text: string) => void = () => {};

  // Freeze the tapped frame before the system shows its first-use permission dialog.
  press(surface: string): void {
    this.cancel();
    if (!this.closed && this.saves < 2) { this.pending = frame(surface); }
  }

  cancel(): void {
    this.pending?.then((map?: image.PixelMap) => map?.release()).catch(() => {});
    this.pending = undefined;
  }

  preview(): string {
    this.previewPath = this.path;
    return this.uri;
  }

  endPreview(): void {
    if (this.previewPath !== this.path) { remove(this.previewPath); }
    this.previewPath = '';
  }

  close(): void {
    this.closed = true;
    this.reset();
  }

  reset(): void {
    this.latest = ++serial;
    this.endPreview();
    this.cancel();
    remove(this.path);
    this.path = '';
    this.uri = '';
  }

  async save(context: common.UIAbilityContext, surface: string, result: SaveButtonOnClickResult): Promise<void> {
    if (this.closed || result !== SaveButtonOnClickResult.SUCCESS || this.saves >= 2) {
      this.cancel();
      if (!this.closed) { this.notify(this.saves >= 2 ? '截图保存中，请稍后再试' : '未获授权，截图未保存'); }
      return;
    }
    const id = ++serial;
    const capture = this.pending ?? frame(surface);
    this.pending = undefined;
    this.saves++;
    const path = context.cacheDir + '/lili-frame-' + Date.now() + '-' + id + '.png';
    let saved = false;
    try {
      const map = await capture;
      if (!map) {
        if (!this.closed) { this.notify('无法读取当前视频画面'); }
        return;
      }
      let bytes: ArrayBuffer;
      try {
        const packer = image.createImagePacker();
        try { bytes = await packer.packToData(map, { format: 'image/png', quality: 100 }); }
        finally { await packer.release(); }
      } finally { await map.release(); }
      const helper = photoAccessHelper.getPhotoAccessHelper(context);
      try {
        // SaveButton grants temporary access for this user gesture only.
        const asset = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'png');
        await writePng(asset, bytes, false);
        saved = true;
      } finally { await helper.release(); }
      if (this.closed || id < this.latest) { return; }
      // A save grant does not guarantee subsequent read access to the album.
      await writePng(path, bytes, true);
      if (this.closed || id < this.latest) { remove(path); return; }
      this.latest = id;
      if (this.path !== this.previewPath) { remove(this.path); }
      this.path = path;
      this.uri = fileUri.getUriFromPath(path);
      this.saved();
    } catch (_) {
      remove(path);
      if (!this.closed) { this.notify(saved ? '已保存到相册，预览不可用' : '截图保存失败'); }
    } finally { this.saves--; }
  }
}
