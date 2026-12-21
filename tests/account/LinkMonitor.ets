// Offline account fixtures never observe the device's network or simulate a reconnect.
export class LinkMonitor {
  start(_change: (online: boolean) => void): void {}
  stop(): void {}
}
