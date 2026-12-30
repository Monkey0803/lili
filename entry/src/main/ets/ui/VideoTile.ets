import { wallpaperPadding } from './Appearance';
import { HuiMediaBadge } from 'harmony_ui';

@Component
export struct VideoTile {
  @Consume wallpaperVisible: boolean;
  @Prop showMetadata: boolean = false;
  @Prop anchorId: string = '';
  @Prop cover: string;
  @Prop draggableCover: boolean = true;
  @Prop duration: string;
  @Prop title: string;
  @Prop rank: number = 0;
  @Prop highlight: ResourceColor = Color.Transparent;

  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      Stack({ alignContent: Alignment.BottomEnd }) {
        Image(this.cover).draggable(this.draggableCover).width('100%').aspectRatio(16 / 9)
          .objectFit(ImageFit.Cover).backgroundColor($r('app.color.subtle'))
        if (this.duration) {
          HuiMediaBadge({ label: this.duration })
        }
        if (this.rank > 0) {
          Text(String(this.rank)).fontSize($r('app.float.hui_font_size_section')).fontWeight(FontWeight.Bold)
            .fontColor(Color.White).backgroundColor(this.rank <= 3 ? this.highlight : $r('app.color.hui_overlay_rank'))
            .borderRadius($r('app.float.hui_radius_thumbnail'))
            .padding({ left: $r('app.float.hui_space_s'), right: $r('app.float.hui_space_s'),
              top: $r('app.float.hui_space_xs'), bottom: $r('app.float.hui_space_xs') })
            .position({ x: $r('app.float.hui_space_compact'), y: $r('app.float.hui_space_compact') })
        }
      }.id(this.anchorId).width('100%').borderRadius($r('app.float.hui_radius_media')).clip(true)
      Text(this.title).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium)
        .fontSize($r('app.float.hui_font_size_section')).lineHeight($r('app.float.hui_line_height_dense'))
        .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        .padding(wallpaperPadding(this.wallpaperVisible, !this.showMetadata))
        .constraintSize({ minHeight: $r('app.float.hui_line_pair_dense') }).align(Alignment.TopStart)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
