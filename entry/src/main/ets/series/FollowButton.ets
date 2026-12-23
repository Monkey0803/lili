import { SelectionPulse } from '../motion/Feedback';
import { AppButtonVariant, HuiButton, HuiTheme } from 'harmony_ui';
import { VideoInfo } from '../data/Bili';
import { Updates } from './Updates';

@Component
export struct FollowButton {
  @Consume ui: HuiTheme;
  @ObjectLink updates: Updates;
  @Prop video: VideoInfo;
  @Prop uid: string;
  login: () => void = () => {};
  invalidate: () => void = () => {};
  failed: (message: string) => void = () => {};

  private async toggle(): Promise<void> {
    if (!this.uid) { this.login(); return; }
    this.failed('');
    try {
      if (await this.updates.toggleFollow(this.uid, this.video)) { this.invalidate(); }
    } catch (error) {
      this.failed((error as Error).message);
    }
  }

  build() {
    SelectionPulse({ selected: this.updates.following(this.video) }) {
      HuiButton({ theme: this.ui, compact: true, immersive: this.ui.immersive,
        label: this.updates.writing.includes(this.video.seasonId) ? '处理中…' :
          (this.updates.following(this.video) ? '已' : '') + this.video.followLabel,
        variant: this.updates.following(this.video) ? AppButtonVariant.SECONDARY : AppButtonVariant.PRIMARY,
        disabled: this.updates.writing.includes(this.video.seasonId), onTap: () => this.toggle() })
    }
  }
}
