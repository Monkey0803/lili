import { preferences } from '@kit.ArkData';

// Shared by the account-specific views, including views created before init().
export class PreferenceStore {
  static open(context: Context): preferences.Preferences {
    try {
      return preferences.getPreferencesSync(context, { name: 'lili_recent' });
    } catch (error) {
      console.warn('Lili preferences unavailable');
      throw error as Error;
    }
  }

  store?: preferences.Preferences;

  write(key: string, data: string | string[] | boolean | number): void {
    try {
      this.store?.putSync(key, data);
      this.store?.flush().catch(() => console.warn('Lili history flush failed'));
    } catch (_) { console.warn('Lili history save failed'); }
  }
}
