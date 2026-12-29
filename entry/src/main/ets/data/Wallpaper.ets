import { fileIo, fileUri } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { Recent } from './Recent';
import { encodePhoto } from './LocalPhoto';

async function removeCopy(path: string): Promise<void> {
  try { await fileIo.unlink(path); } catch (_) { /* Missing or already removed. */ }
}

@Observed
export class Wallpaper {
  uri: string = '';
  busy: boolean = false;

  async restore(dir: string, recent: Recent): Promise<void> {
    const name = recent.wallpaper();
    this.uri = '';
    if (!name) { return; }
    const path = dir + '/' + name;
    try {
      if (await fileIo.access(path) && recent.wallpaper() === name) {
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
      this.preview = uri;
    } finally { this.busy = false; }
  }

  async apply(dir: string, recent: Recent, reset: boolean = false): Promise<void> {
    const bytes = reset ? undefined : this.bytes;
    if (this.busy || (!reset && !bytes)) { return; }
    this.busy = true;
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
      await recent.saveWallpaper(name);
      this.uri = uri;
      this.cancel();
      if (previous) { await removeCopy(dir + '/' + previous); }
    } catch (_) {
      if (name) { await removeCopy(dir + '/' + name); }
      throw new Error('壁纸更改失败，请重试');
    } finally { this.busy = false; }
  }
}
