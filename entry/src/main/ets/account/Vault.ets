import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

function alias(name: string): asset.AssetMap {
  const query: asset.AssetMap = new Map();
  query.set(asset.Tag.ALIAS, new util.TextEncoder().encodeInto('lili.v1.' + name));
  return query;
}

export class Vault {
  async read(name: string): Promise<string> {
    const query = alias(name);
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const records = await asset.query(query);
      if (!records.length) { return ''; }
      const bytes = records[0].get(asset.Tag.SECRET);
      if (!(bytes instanceof Uint8Array)) { throw new Error('无效资产'); }
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    } catch (e) {
      if ((e as BusinessError).code === 24000002) { return ''; }
      throw new Error('安全存储读取失败');
    }
  }

  async save(name: string, text: string): Promise<void> {
    try {
      const record = alias(name);
      record.set(asset.Tag.SECRET, new util.TextEncoder().encodeInto(text));
      record.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
      record.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
      record.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
      await asset.add(record);
    } catch (error) {
      console.error('Vault.save failed');
      throw error as Error;
    }
  }

  async remove(name: string): Promise<void> {
    try { await asset.remove(alias(name)); }
    catch (e) {
      if ((e as BusinessError).code !== 24000002) { throw new Error('无法移除账号'); }
    }
  }
}
