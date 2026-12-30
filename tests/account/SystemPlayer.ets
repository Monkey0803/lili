import { common } from '@kit.AbilityKit';
import { Playback } from './Playback';

// Keep the page contract without starting media sessions, PiP or background tasks.
export class SystemPlayer {
  change: (delta: number) => void = () => {};
  denied: () => void = () => {};
  miniChanged: (active: boolean) => void = () => {};

  constructor(_player: Playback) {}

  async attach(_host: common.UIAbilityContext, _multiple: boolean, _cover: string): Promise<void> {}
  async updateArtwork(_cover: string): Promise<void> {}
  describe(_cid: number, _title: string, _artist: string): void {}
  skip(_direction: number): number { return 0; }
  sync(_force: boolean = false): void {}
  allow(_enabled: boolean): void {}
  visibility(_visible: boolean): void {}
  canPlay(): boolean { return false; }
  async enter(_surface: XComponentController): Promise<void> {}
  closeMini(): void {}
  dispose(): void {}
}
