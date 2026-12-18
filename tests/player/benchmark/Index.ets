import { Playback } from '../player/Playback';

@Entry
@Component
struct Index {
  @State player: Playback = new Playback();
  @State round: number = 0;
  private surface: XComponentController = new XComponentController();
  private timer: number = -1;

  aboutToDisappear(): void {
    clearTimeout(this.timer);
    this.player.stop();
  }

  private run(): void {
    this.player.stop();
    if (this.round >= 6) {
      console.info('Lili benchmark complete');
      return;
    }
    const episode = ++this.round % 2 === 0;
    console.info('Lili benchmark round=' + this.round);
    if (episode) {
      this.player.start('', 202978442, this.surface.getXComponentSurfaceId(), 123000, 247271);
    } else {
      this.player.start('BV1uZmoz2EKQ', 44523063872, this.surface.getXComponentSurfaceId(), 135000);
    }
    this.timer = setTimeout(() => this.run(), episode ? 12500 : 6500);
  }

  build() {
    Column({ space: 18 }) {
      Text('Lili · 续播测试 ' + this.round + '/6').fontSize(22)
      XComponent({ id: 'test', type: XComponentType.SURFACE, controller: this.surface })
        .width('100%').aspectRatio(16 / 9).onLoad(() => { this.timer = setTimeout(() => this.run(), 1500); })
      Text(this.player.format + ' · ' + this.player.position + ' ms')
      Text(this.player.error || this.player.reconnecting)
      Button('回跳 30 秒').onClick(() => this.player.seek(30000))
    }.padding({ top: 72 }).width('100%')
  }
}
