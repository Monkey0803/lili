import { Recent } from '../personal/Recent';
import { HuiAppearance } from '@yostar/harmony-ui';
import { Configuration, ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  onCreate(): void {
    HuiAppearance.restore(this.context, Recent.appearance(this.context));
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
