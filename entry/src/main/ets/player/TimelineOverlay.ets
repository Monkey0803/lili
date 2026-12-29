import { Timeline, Played } from './Timeline';

@Component
export struct TimelineOverlay {
  @ObjectLink timeline: Timeline;
  @Prop duration: number;
  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Row() {
        ForEach(this.timeline.heat, (v: number) => {
          Blank().layoutWeight(1).height(v * 13).backgroundColor(Color.White).opacity(0.5)
        }, (v: number, i: number) => i + ':' + v)
      }.alignItems(VerticalAlign.Bottom).width('100%').height($r('app.float.timeline_height'))
      ForEach(this.timeline.watched, (range: Played) => {
        Row().height($r('app.float.hui_space_xxs')).backgroundColor(Color.White).opacity(0.7)
          .width((range.end - range.start) * 100 / this.duration + '%')
          .position({ x: range.start * 100 / this.duration + '%', y: 12 })
      }, (range: Played) => range.start + ':' + range.end)
    }.height($r('app.float.timeline_height')).width('100%').clip(true).translate({ y: -11 }).hitTestBehavior(HitTestMode.None)
  }
}

@Component
export struct TimelineThumbnail {
  @ObjectLink timeline: Timeline;
  @Prop ms: number;
  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.timeline.board.times.length && this.timeline.board.sheet(this.ms)) {
        Image(this.timeline.board.sheet(this.ms)).objectFit(ImageFit.Fill)
          .width(128 * this.timeline.board.cols).height(this.timeline.board.height * this.timeline.board.rows)
          .position({ x: -128 * (this.timeline.board.frame(this.ms) % this.timeline.board.cols),
            y: -this.timeline.board.height * (Math.floor(this.timeline.board.frame(this.ms) /
              this.timeline.board.cols) % this.timeline.board.rows) })
      }
    }.width($r('app.float.timeline_preview_width')).height(this.timeline.board.height).clip(true).borderRadius($r('app.float.hui_radius_thumbnail')).hitTestBehavior(HitTestMode.None)
  }
}
