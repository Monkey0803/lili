import { accessibility } from '@kit.AccessibilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { NativeTransition, MotionPolicy } from 'harmony_motion';

// A single subscription belongs to the root, never to individual list items.
export class MotionPreferences {
  private listening: boolean = false;
  private changed: (reduced: boolean) => void = (reduced: boolean) => {
    MotionPolicy.reduced = reduced;
    if (reduced) { NativeTransition.finishActive(); }
    this.notify(reduced);
  };
  private notify: (reduced: boolean) => void = () => {};

  attach(notify: (reduced: boolean) => void): void {
    this.notify = notify;
    if (!deviceInfo.apiAvailable(23)) { return; }
    try {
      this.changed(accessibility.isAnimationReduceEnabledSync());
      if (!this.listening) {
        accessibility.onAnimationReduceStateChange(this.changed);
        this.listening = true;
      }
    } catch (_) { console.warn('Lili motion preference unavailable'); }
  }

  detach(): void {
    this.notify = () => {};
    if (this.listening && deviceInfo.apiAvailable(23)) {
      try { accessibility.offAnimationReduceStateChange(this.changed); }
      catch (_) { console.warn('Lili motion preference detach failed'); }
      this.listening = false;
    }
  }
}
