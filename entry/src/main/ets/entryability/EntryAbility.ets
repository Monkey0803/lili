import { UIAbility } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';

export default class EntryAbility extends UIAbility {
  async onWindowStageCreate(stage: window.WindowStage): Promise<void> {
    try { await stage.loadContent('pages/Index'); }
    catch (err) { console.error('Lili load failed ' + (err as Error).message); }
  }
}
