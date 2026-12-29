import { HUI_TITLE_HEIGHT, HuiNavigationConfig, HuiTheme, huiTitleOptions } from 'harmony_ui';
import { HdsNavigationTitleBarOptions, ScrollEffectType } from '@kit.UIDesignKit';

export const TITLE_HEIGHT: number = HUI_TITLE_HEIGHT;

export function homeButtonBackground(): ResourceColor {
  return $r('app.color.surface');
}

export function navigationConfig(theme: HuiTheme): HuiNavigationConfig {
  return {
    immersive: theme.immersive,
    scrolls: theme.materialEnabled,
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
  if (theme.materialEnabled === false && options.style?.originalStyle) {
    if (options.style.scrollEffectOpts) { options.style.scrollEffectOpts.scrollEffectType = ScrollEffectType.COMMON_BLUR; }
    options.style.originalStyle.backgroundStyle = { backgroundColor: $r('app.color.start'), blurRadius: 0, maskExtraHeight: 0 };
    if (options.style.scrollEffectStyle) {
      options.style.scrollEffectStyle.backgroundStyle = options.style.originalStyle.backgroundStyle;
    }
  } else if (retainBlur && options.style?.originalStyle && options.style.scrollEffectStyle?.backgroundStyle) {
    options.style.originalStyle.backgroundStyle = {
      backgroundColor: options.style.scrollEffectStyle.backgroundStyle.backgroundColor,
      blurRadius: 32, maskExtraHeight: 0
    };
  }
  return options;
}
