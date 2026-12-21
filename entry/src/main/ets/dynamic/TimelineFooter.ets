import { HuiTheme, HuiEmptyState } from 'harmony_ui';
import { RetryAction } from '../ui/Appearance';
import { TimelineList } from './Timeline';

@Component
export struct TimelineFooter {
  @Consume ui: HuiTheme;
  @ObjectLink list: TimelineList;
  @Prop emptyMessage: string = '暂无内容';
  @Prop detail: boolean = false;
  retry: () => void = () => {};

  build() {
    Row() {
      if (this.list.loading || !this.list.started) {
        LoadingProgress().color(this.ui.accent).width($r('app.float.hui_size_34')).height($r('app.float.hui_size_34'))
      } else if (this.list.error) {
        RetryAction({ message: this.list.error, run: this.retry })
      } else if (!this.detail && !this.list.next) {
        HuiEmptyState({ message: this.list.rows.length ? '已到末尾' : this.emptyMessage }).height($r('app.float.hui_control_small'))
      }
    }.width('100%').justifyContent(FlexAlign.Center)
  }
}
