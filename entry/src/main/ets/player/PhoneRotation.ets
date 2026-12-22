import { common } from '@kit.AbilityKit';
import { settings, deviceInfo } from '@kit.BasicServicesKit';
import { sensor } from '@kit.SensorServiceKit';
import { followsPhone, phonePose, Pose, RotationPolicy } from './VideoRotation';

export const PHONE_ROTATION: boolean = deviceInfo.deviceType === 'phone';

const KEY: string = settings.general.ACCELEROMETER_ROTATION_STATUS;
const DOMAIN: string = settings.domainName.USER_PROPERTY;

export class PhoneRotation {
  private policy: RotationPolicy = new RotationPolicy();
  private context?: common.UIAbilityContext;
  private subscribed?: (event: sensor.GravityResponse) => void;
  private observing: boolean = false;
  private delivered?: Pose;

  private readonly apply: (pose: Pose) => void;

  constructor(apply: (pose: Pose) => void) { this.apply = apply; }

  manual(): void {
    if (this.subscribed) { this.policy.overrideLayout(); }
  }

  start(context: common.UIAbilityContext, mode: number): void {
    this.stop();
    if (!PHONE_ROTATION || mode === 2) { return; }
    this.context = context;
    if (mode === 0) {
      try {
        this.observing = settings.registerKeyObserver(context, KEY, DOMAIN, () => {
          if (this.context === context && this.observing) { this.refresh(context, mode); }
        });
      } catch (_) { console.warn('Lili rotation observer unavailable'); }
    }
    this.refresh(context, mode);
  }

  private refresh(context: common.UIAbilityContext, mode: number): void {
    let enabled = false;
    if (mode === 0) {
      try {
        const value = settings.getValueSync(context, KEY, '', DOMAIN);
        enabled = value === '1';
        console.info('Lili system rotation=' + value);
      } catch (_) { console.warn('Lili system rotation unavailable'); }
    }
    if (!followsPhone(mode, enabled)) { this.unsubscribe(); return; }
    if (this.subscribed) { return; }
    const listener = (event: sensor.GravityResponse): void => {
      if (this.subscribed !== listener) { return; }
      const pose = phonePose(event.x, event.y, event.z);
      if (!pose || pose === this.delivered) { return; }
      this.delivered = pose;
      const target = this.policy.sample(pose);
      if (target) { this.apply(target); }
    };
    this.subscribed = listener;
    try { sensor.on(sensor.SensorId.GRAVITY, listener); }
    catch (_) {
      this.subscribed = undefined;
      console.warn('Lili gravity unavailable');
    }
  }

  private unsubscribe(): void {
    const listener = this.subscribed;
    this.subscribed = undefined;
    this.delivered = undefined;
    if (!listener) { return; }
    try { sensor.off(sensor.SensorId.GRAVITY, listener); }
    catch (_) { console.warn('Lili gravity detach failed'); }
  }

  stop(): void {
    const context = this.context;
    this.context = undefined;
    this.unsubscribe();
    if (context && this.observing) {
      this.observing = false;
      try { settings.unregisterKeyObserver(context, KEY, DOMAIN); }
      catch (_) { console.warn('Lili rotation observer detach failed'); }
    }
  }
}
