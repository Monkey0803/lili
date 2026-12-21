import { HUI_TITLE_HEIGHT, HuiNavigationConfig, HuiTheme, huiTitleOptions } from 'harmony_ui';
import { HdsNavigationTitleBarOptions } from '@kit.UIDesignKit';

export const TITLE_HEIGHT: number = HUI_TITLE_HEIGHT;

export function navigationConfig(theme: HuiTheme): HuiNavigationConfig {
  return {
    immersive: theme.immersive,
    foreground: $r('app.color.ink'),
    scrim: $r('app.color.navigation_scrim'),
    background: $r('app.color.start'),
    tabBackground: $r('app.color.surface')
  };
}

export function titleOptions(theme: HuiTheme, title: string, builder?: CustomBuilder): HdsNavigationTitleBarOptions {
  return huiTitleOptions(navigationConfig(theme), title, builder);
}
