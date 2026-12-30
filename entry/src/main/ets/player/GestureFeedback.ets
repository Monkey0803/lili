import { vibrator } from '@kit.SensorServiceKit';

// Use touch usage so the system applies the user's haptic feedback policy.
export function pulse(intensity: number = 45): void {
  try {
    if (!canIUse('SystemCapability.Sensors.MiscDevice')) { return; }
    vibrator.startVibration({ type: 'preset', effectId: vibrator.HapticFeedback.EFFECT_SOFT, count: 1, intensity: intensity },
      { usage: 'touch', id: 0, deviceId: -1 }).catch(() => {});
  } catch (_) { /* Touch feedback is optional on this device. */ }
}
