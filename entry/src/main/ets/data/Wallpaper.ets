import { fileIo, fileUri } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { image } from '@kit.ImageKit';
import { DEFAULT_WALLPAPER_TRANSPARENCY, normalizeTransparency } from './UserPreferences';
import { Recent } from './Recent';
import { encodePhoto } from './LocalPhoto';

async function removeCopy(path: string): Promise<void> {
  try { await fileIo.unlink(path); } catch (_) { /* Missing or already removed. */ }
}

async function readableCopy(path: string): Promise<boolean> {
  const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
  try {
    const source = image.createImageSource(file.fd);
    try {
      // A truncated JPEG may still have a valid header. Validate pixels once, not on every page.
      const probe = await source.createPixelMap({ desiredSize: { width: 1, height: 1 } });
      await probe.release();
      return true;
    } finally { await source.release(); }
  } finally { await fileIo.close(file); }
}

@Observed
export class Wallpaper {
  uri: string = '';
  busy: boolean = false;

  transparency: number = DEFAULT_WALLPAPER_TRANSPARENCY;
  previewTransparency: number = DEFAULT_WALLPAPER_TRANSPARENCY;
  private saved: number = DEFAULT_WALLPAPER_TRANSPARENCY;
  private requested: number = DEFAULT_WALLPAPER_TRANSPARENCY;
  private adjusting: boolean = false;
  private revision: number = 0;
  private pending: Promise<void> = Promise.resolve();

  get visible(): boolean { return !!this.uri && this.transparency < 100; }

  private commitTransparency(value: number): void {
    this.saved = value;
    this.requested = value;
    this.transparency = value;
    this.adjusting = false;
  }

  setTransparency(value: number): void {
    if (!this.uri || this.busy || this.preview) { return; }
    const next = normalizeTransparency(value);
    if (next === this.transparency) { return; }
    this.adjusting = true;
    this.transparency = next;
  }

  cancelAdjustment(): void {
    if (!this.adjusting) { return; }
    this.adjusting = false;
    this.transparency = this.requested;
  }

  saveTransparency(recent: Recent): Promise<void> {
    if (!this.adjusting || this.busy || this.preview) { return Promise.resolve(); }
    this.adjusting = false;
    const value = this.transparency;
    this.requested = value;
    const revision = ++this.revision;
    const write = this.pending.then(async () => {
      try {
        await recent.saveWallpaper(value);
        this.saved = value;
      } catch (_) {
        // Only the newest request owns rollback. Preserve any drag still in progress.
        if (revision === this.revision) {
          this.requested = this.saved;
          if (!this.adjusting) { this.transparency = this.saved; }
        }
        throw new Error('壁纸透明度未保存');
      }
    });
    this.pending = write.catch(() => { /* Keep the queue usable after rejection. */ });
    return write;
  }

  async restore(dir: string, recent: Recent): Promise<void> {
    const name = recent.wallpaper();
    this.uri = '';
    this.commitTransparency(DEFAULT_WALLPAPER_TRANSPARENCY);
    if (!name) { return; }
    const path = dir + '/' + name;
    try {
      if (await readableCopy(path) && recent.wallpaper() === name) {
        this.commitTransparency(recent.wallpaperTransparency());
        this.uri = fileUri.getUriFromPath(path);
      }
    } catch (_) { /* The local copy is unavailable. Keep the default background. */ }
  }

  preview: string = '';
  private bytes?: ArrayBuffer;
  private generation: number = 0;

  cancel(): void {
    this.generation++;
    this.preview = '';
    this.previewTransparency = this.transparency;
    this.bytes = undefined;
  }

  async choose(): Promise<void> {
    if (this.busy || this.preview) { return; }
    this.busy = true;
    const version = this.generation;
    try {
      const options = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = 1;
      const result = await new photoAccessHelper.PhotoViewPicker().select(options);
      if (version !== this.generation || !result.photoUris.length) { return; }
      const uri = result.photoUris[0];
      const bytes = await encodePhoto(uri);
      if (version !== this.generation) { return; }
      this.bytes = bytes;
      this.previewTransparency = this.transparency;
      this.preview = uri;
    } finally { this.busy = false; }
  }

  async apply(dir: string, recent: Recent, reset: boolean = false): Promise<void> {
    const bytes = reset ? undefined : this.bytes;
    if (this.busy || (!reset && !bytes)) { return; }
    this.busy = true;
    const value = reset ? DEFAULT_WALLPAPER_TRANSPARENCY : normalizeTransparency(this.previewTransparency);
    await this.pending;
    const previous = recent.wallpaper();
    let name = '';
    try {
      if (bytes) {
        name = 'wallpaper-' + util.generateRandomUUID() + '.jpg';
        const file = await fileIo.open(dir + '/' + name, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE);
        try {
          if (await fileIo.write(file.fd, bytes) !== bytes.byteLength) { throw new Error('壁纸未完整写入'); }
        } finally { await fileIo.close(file); }
      }
      const uri = name ? fileUri.getUriFromPath(dir + '/' + name) : '';
      await recent.saveWallpaper(value, name);
      this.commitTransparency(value);
      this.uri = uri;
      this.cancel();
      if (previous) { await removeCopy(dir + '/' + previous); }
    } catch (_) {
      if (name) { await removeCopy(dir + '/' + name); }
      throw new Error('壁纸更改失败，请重试');
    } finally { this.busy = false; }
  }
}
