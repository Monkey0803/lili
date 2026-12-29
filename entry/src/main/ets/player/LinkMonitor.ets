import { prefixRoute } from '../data/MediaPrefix';
import { connection } from '@kit.NetworkKit';

// Debounce the lost/available pair emitted when the default route changes.
export class LinkMonitor {
  private listener?: connection.NetConnection;
  private timer: number = -1;
  private current: number = -1;

  mobile(): boolean { return prefixRoute()?.mobile ?? false; }

  start(change: (online: boolean) => void): void {
    if (this.listener) { return; }
    try {
      const net = connection.createNetConnection();
      this.listener = net;
      const check = (): void => {
        if (this.listener !== net) { return; }
        try {
          const id = connection.hasDefaultNetSync() ? connection.getDefaultNetSync().netId : 0;
          const previous = this.current;
          this.current = id;
          if (previous === id) { return; }
          console.info('Lili network route=' + id);
          if (previous >= 0 || !id) { change(id > 0); }
        } catch (_) { console.warn('Lili network state unavailable'); }
      };
      const update = (): void => {
        if (this.listener !== net) { return; }
        clearTimeout(this.timer);
        this.timer = setTimeout(check, 350);
      };
      net.on('netAvailable', update);
      net.on('netLost', update);
      net.register((err) => {
        if (err) {
          if (this.listener === net) { this.listener = undefined; }
          console.warn('Lili network observation unavailable');
          return;
        }
        if (this.listener !== net) { net.unregister(() => {}); return; }
        check();
      });
    } catch (_) {
      this.stop();
      console.warn('Lili network observation unavailable');
    }
  }

  stop(): void {
    clearTimeout(this.timer);
    const net = this.listener;
    this.listener = undefined;
    this.current = -1;
    try { net?.unregister(() => {}); } catch (_) {}
  }
}
