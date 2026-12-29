import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';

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
