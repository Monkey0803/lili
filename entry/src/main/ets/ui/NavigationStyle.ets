import { HUI_TITLE_HEIGHT, HuiNavigationConfig, HuiTheme, huiTitleOptions } from 'harmony_ui';
import { HdsNavigationTitleBarOptions } from '@kit.UIDesignKit';

export const TITLE_HEIGHT: number = HUI_TITLE_HEIGHT;

export function navigationConfig(theme: HuiTheme): HuiNavigationConfig {
  return {
    immersive: theme.immersive,
    materialLevel: theme.materialLevel,
    foreground: $r('app.color.ink'),
    scrim: $r('app.color.navigation_scrim'),
    background: $r('app.color.start'),
    tabBackground: $r('app.color.surface')
  };
}

export function titleOptions(theme: HuiTheme, title: string, builder?: CustomBuilder,
  retainBlur: boolean = false): HdsNavigationTitleBarOptions {
  const options = huiTitleOptions(navigationConfig(theme), title, builder);
  // HdsNavigation can interpolate back to the original style after the bar reappears mid-list.
  if (retainBlur && options.style?.originalStyle && options.style.scrollEffectStyle?.backgroundStyle) {
    options.style.originalStyle.backgroundStyle = {
      backgroundColor: options.style.scrollEffectStyle.backgroundStyle.backgroundColor,
      blurRadius: 32, maskExtraHeight: 0
    };
  }
  return options;
}
