import { systemShare } from '@kit.ShareKit';
import { linkInbox } from '../search/ContentLink';
import { PlaybackBuffer } from '../player/PlaybackBuffer';
import { appearanceStore } from '../ui/Appearance';
import { HuiAppearance } from 'harmony_ui';
import { AbilityConstant, Want, Configuration, ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  private shareVersion: number = 0;

  onNewWant(want: Want): void {
    const version = ++this.shareVersion;
    if (want.action === 'ohos.want.action.sendData') {
      systemShare.getSharedData(want).then((data: systemShare.SharedData) => {
        if (version !== this.shareVersion) { return; }
        const values: string[] = [];
        data.getRecords().forEach((record: systemShare.SharedRecord) => {
          values.push(record.uri || '', record.content || '');
        });
        values.push(String(want.parameters?.['ohos.extra.param.key.content'] ?? ''));
        linkInbox.acceptShare(values);
      }).catch(() => {
        if (version === this.shareVersion) { linkInbox.accept(String(want.parameters?.['ohos.extra.param.key.content'] ?? '')); }
      });
      return;
    }
    linkInbox.accept(want.uri || '');
  }

  onCreate(want: Want): void {
    this.onNewWant(want);
    HuiAppearance.restore(this.context, appearanceStore(this.context));
  }

  onMemoryLevel(level: AbilityConstant.MemoryLevel): void {
    if (level === AbilityConstant.MemoryLevel.MEMORY_LEVEL_LOW ||
      level === AbilityConstant.MemoryLevel.MEMORY_LEVEL_CRITICAL) {
      PlaybackBuffer.pressure++;
    }
  }

  private main?: window.Window;

  private updateBars(config: Configuration): void {
    const ink = config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? '#FFFFFFFF' : '#FF17171B';
    this.main?.setWindowSystemBarProperties({
      statusBarColor: '#00000000', navigationBarColor: '#00000000',
      statusBarContentColor: ink, navigationBarContentColor: ink
    }).catch(() => { console.warn('Lili system bar colors unavailable'); });
  }

  onConfigurationUpdate(config: Configuration): void { this.updateBars(config); }

  async onWindowStageCreate(stage: window.WindowStage): Promise<void> {
    let main: window.Window | undefined;
    try {
      main = stage.getMainWindowSync();
      this.main = main;
      await main.setWindowLayoutFullScreen(true);
    } catch (_) { console.warn('Lili using system layout'); }
    if (this.main !== main) { return; }
    this.updateBars(this.context.config);
    try { await stage.loadContent('pages/Index'); }
    catch (err) { console.error('Lili load failed ' + (err as Error).message); }
  }

  onWindowStageDestroy(): void { this.main = undefined; }
}
