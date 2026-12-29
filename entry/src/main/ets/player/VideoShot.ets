import { bundleManager, common } from '@kit.AbilityKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';

export async function frame(surface: string): Promise<image.PixelMap | undefined> {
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

function supportsShortTermSave(): boolean {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_REQUESTED_PERMISSION);
    return info.reqPermissionDetails.some(item => item.name === 'ohos.permission.SHORT_TERM_WRITE_IMAGEVIDEO');
  } catch (_) { return false; }
}

let serial: number = 0;

@Observed
export class VideoShot {
  uri: string = '';
  private pending?: Promise<image.PixelMap | undefined>;
  private latest: number = 0;
  private resetId: number = 0;
  private path: string = '';
  private closed: boolean = false;
  private saves: number = 0;
  private authorizing: boolean = false;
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
    this.resetId = ++serial;
    this.latest = this.resetId;
    this.endPreview();
    this.cancel();
    remove(this.path);
    this.path = '';
    this.uri = '';
  }

  async save(context: common.UIAbilityContext, surface: string): Promise<void> {
    if (this.closed || this.authorizing || this.saves >= 2) {
      this.cancel();
      if (!this.closed) { this.notify('截图保存中，请稍后再试'); }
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
      if (this.closed || id < this.resetId) { return; }
      await writePng(path, bytes, true);
      const uri = fileUri.getUriFromPath(path);
      if (this.closed || id < this.resetId) { return; }
      if (this.authorizing) { this.notify('截图保存中，请稍后再试'); return; }
      const helper = photoAccessHelper.getPhotoAccessHelper(context);
      try {
        let asset: string;
        this.authorizing = true;
        try {
          const config: photoAccessHelper.CreationSetting = {
            photoType: photoAccessHelper.PhotoType.IMAGE, fileNameExtension: 'png'
          };
          asset = supportsShortTermSave() ? await helper.createAssetWithShortTermPermissionEx(config) :
            await helper.showSingleAssetCreationDialogEx(uri, config, true);
        } finally { this.authorizing = false; }
        if (!asset || asset.startsWith('-')) {
          if (!this.closed) { this.notify(asset ? '截图保存失败' : '未获授权，截图未保存'); }
          return;
        }
        await writePng(asset, bytes, false);
        saved = true;
      } finally { await helper.release(); }
      if (this.closed || id < this.latest) { return; }
      this.latest = id;
      if (this.path !== this.previewPath) { remove(this.path); }
      this.path = path;
      this.uri = uri;
      this.saved();
    } catch (_) {
      if (!this.closed) { this.notify(saved ? '已保存到相册，预览不可用' : '截图保存失败'); }
    } finally {
      if (path !== this.path) { remove(path); }
      this.saves--;
    }
  }
}
