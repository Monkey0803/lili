import { Motion, MotionStyle, Tempo } from 'harmony_motion';
import { READING_WIDTH } from '../ui/Responsive';
import { HuiScrollBinding } from 'harmony_ui';
import { SHORT_SCROLL } from '../ui/ScrollNavigation';
import { huiMenuOptions, HuiMenu, MenuSpec, MenuItemSpec, HuiButton, AppButtonVariant, HuiTheme, huiConfirmDialog } from 'harmony_ui';
import { MoreMenuIcon } from '../ui/Menu';
import { wallpaperSurface, IconAction } from '../ui/Appearance';
import { Accounts } from './Accounts';
import { Identity } from './Passport';

@Component
export struct AccountPage {
  @Consume wallpaperVisible: boolean;
  @Prop clearance: number = 0;
  @Prop topInset: number = 0;
  @Consume ui: HuiTheme;
  @ObjectLink accounts: Accounts;
  login: () => void = () => {};
  scroll: (delta: number, offset: number) => void = () => {};
  list: Scroller = new Scroller();

  private confirmRemove(profile: Identity): void {
    huiConfirmDialog(this.getUIContext(), this.ui, '移除账号？',
      '将从本机删除「' + profile.name + '」的登录信息。下次使用需要重新登录。',
      '取消', '移除', () => { this.accounts.remove(profile.uid); });
  }

  @Builder
  scanner() {
    Column({ space: $r('app.float.hui_space_m') }) {
      Text('扫码登录').fontSize($r('app.float.hui_font_size_display')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      Text('打开哔哩哔哩客户端，使用扫一扫').fontSize($r('app.float.hui_font_size_compact')).fontColor($r('app.color.secondary'))
      Column() {
        if (this.accounts.qr) {
          QRCode(this.accounts.qr).width($r('app.float.login_qr_size')).height($r('app.float.login_qr_size')).color(Color.Black).backgroundColor(Color.White)
        } else {
          LoadingProgress().width($r('app.float.hui_control_compact')).height($r('app.float.hui_control_compact')).color(this.ui.accent)
        }
      }.width($r('app.float.login_qr_area')).height($r('app.float.login_qr_area')).backgroundColor(Color.White).borderRadius($r('app.float.hui_radius_round_18')).justifyContent(FlexAlign.Center)
      Text(this.accounts.status).fontSize($r('app.float.hui_font_size_title')).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium)
      if (this.accounts.qr) {
        Text('剩余 ' + this.accounts.remaining + ' 秒').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
        IconAction({ label: '刷新二维码', symbol: $r('sys.symbol.arrow_clockwise'), run: () => this.accounts.scan() })
      }
      Text('仅限本人扫码，请勿转发二维码').fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary'))
    }.width('100%').padding({ top: $r('app.float.hui_space_xxl'), bottom: $r('app.float.hui_space_section') })
  }

  @Builder
  accountMenu(profile: Identity) {
    HuiMenu(MenuSpec.fromItems([
      new MenuItemSpec('verify', '验证登录', () => { this.accounts.choose(profile.uid); }),
      new MenuItemSpec('remove', '移除账号', () => this.confirmRemove(profile)).markDanger()
    ]).inWindow(this.getUIContext()), this.ui)
  }

  @Builder
  accountList() {
    Column({ space: $r('app.float.hui_space_m') }) {
      Text('我的账号').fontSize($r('app.float.hui_font_size_title')).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).width('100%')
      Row({ space: $r('app.float.hui_space_m') }) {
        Text('游').fontSize($r('app.float.hui_font_size_title')).fontColor($r('app.color.secondary')).width($r('app.float.hui_control_small')).height($r('app.float.hui_control_small')).borderRadius($r('app.float.hui_radius_round_22'))
          .backgroundColor($r('app.color.subtle')).textAlign(TextAlign.Center)
        Text('游客模式').fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink')).layoutWeight(1)
        if (this.accounts.current) {
          HuiButton({ theme: this.ui, label: '切换',
            compact: true, variant: AppButtonVariant.ACCENT_SOFT, immersive: this.ui.immersive,
            onTap: () => { this.accounts.choose(''); } })
        } else {
          Text('使用中').transition(Motion.fade(MotionStyle.Quick)).fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent)
        }
      }.padding($r('app.float.hui_space_l')).width('100%').borderRadius($r('app.float.hui_radius_card')).backgroundColor(wallpaperSurface(this.wallpaperVisible))
      ForEach(this.accounts.profiles, (profile: Identity) => {
        Column({ space: $r('app.float.hui_space_dense') }) {
          Row({ space: $r('app.float.hui_space_m') }) {
            Image(profile.avatar).width($r('app.float.hui_control_small')).height($r('app.float.hui_control_small')).borderRadius($r('app.float.hui_radius_round_22')).backgroundColor($r('app.color.subtle'))
            Column({ space: $r('app.float.hui_space_xs') }) {
              Text(profile.name).fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text('UID ' + profile.uid).fontSize($r('app.float.hui_font_size_label')).fontColor($r('app.color.secondary'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            if (this.accounts.current === profile.uid) {
              Text('使用中').transition(Motion.fade(MotionStyle.Quick)).fontSize($r('app.float.hui_font_size_section')).fontColor(this.ui.accent)
            } else {
              HuiButton({ theme: this.ui, label: '切换',
                compact: true, variant: AppButtonVariant.ACCENT_SOFT, immersive: this.ui.immersive,
                onTap: () => { this.accounts.choose(profile.uid); } })
            }
            if (this.accounts.current === profile.uid) {
              MoreMenuIcon({ label: profile.name + '的账号操作' })
                .bindMenu(this.accountMenu(profile), huiMenuOptions(this.ui))
            } else {
              IconAction({ label: '移除账号 ' + profile.name, symbol: $r('sys.symbol.trash'), run: () => this.confirmRemove(profile) })
            }
          }.width('100%')
        }.width('100%').padding($r('app.float.hui_space_l')).backgroundColor(wallpaperSurface(this.wallpaperVisible)).borderRadius($r('app.float.hui_radius_card'))
      }, (profile: Identity) => profile.uid + ':' + profile.name + ':' + profile.avatar)
      if (this.accounts.current && this.accounts.renewal) {
        Text(this.accounts.renewal).fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).width("100%")
      }
      if (this.accounts.message) {
        Text(this.accounts.message).fontColor($r('app.color.secondary')).fontSize($r('app.float.hui_font_size_caption')).width('100%')
      }
      if (this.accounts.busy) {
        LoadingProgress().width($r('app.float.hui_control_compact')).height($r('app.float.hui_control_compact')).color(this.ui.accent)
      } else if (!this.accounts.available) {
        HuiButton({ theme: this.ui, label: '重新读取账号', block: true, immersive: this.ui.immersive, onTap: () => this.accounts.restore() })
      } else {
        HuiButton({ theme: this.ui, label: this.accounts.profiles.length ? '扫码添加账号' : '扫码登录',
          block: true, immersive: this.ui.immersive, onTap: () => this.accounts.scan() })
        HuiButton({ theme: this.ui, label: '手机号验证码登录', block: true, immersive: this.ui.immersive, variant: AppButtonVariant.SECONDARY,
          onTap: this.login })
      }
      if (this.accounts.profiles.length) {
        Text('切换到游客会保留账号。移除后需重新登录。')
          .fontSize($r('app.float.hui_font_size_caption')).lineHeight($r('app.float.hui_line_height_section')).fontColor($r('app.color.secondary')).width('100%')
      }
    }.width('100%').enabled(!this.accounts.busy).padding({ top: $r('app.float.hui_space_m') })
  }

  build() {
    Scroll(this.list) {
      Column() {
        if (this.accounts.scanning) { this.scanner() }
        else { this.accountList() }
      }.width('100%').constraintSize({ maxWidth: READING_WIDTH }).padding({ top: this.topInset, bottom: this.clearance })
    }.padding({ left: $r('app.float.hui_space_l'), right: $r('app.float.hui_space_l') }).width('100%').height('100%')
      .edgeEffect(EdgeEffect.Spring, SHORT_SCROLL)
      .attributeModifier(new HuiScrollBinding(this.list, this.scroll))
      .align(Alignment.Top).scrollBar(BarState.Off)
  }
}
