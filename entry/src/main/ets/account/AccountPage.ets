import { HuiMenu, MenuSpec, MenuItemSpec, HuiButton, AppButtonVariant, HuiTheme, huiConfirmDialog } from '@yostar/harmony-ui';
import { IconAction } from '../ui/Appearance';
import { Accounts } from './Accounts';
import { Identity } from './Passport';

@Component
export struct AccountPage {
  @Prop topInset: number = 0;
  @Consume ui: HuiTheme;
  @ObjectLink accounts: Accounts;
  login: () => void = () => {};
  list: Scroller = new Scroller();

  private confirmRemove(profile: Identity): void {
    huiConfirmDialog(this.getUIContext(), this.ui, '移除账号？',
      '将从本机删除「' + profile.name + '」的登录信息。下次使用需要重新登录。',
      '取消', '移除', () => { this.accounts.remove(profile.uid); });
  }

  @Builder
  scanner() {
    Column({ space: 14 }) {
      Text('扫码登录').fontSize(24).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink'))
      Text('打开哔哩哔哩客户端，使用扫一扫').fontSize(15).fontColor($r('app.color.secondary'))
      Column() {
        if (this.accounts.qr) {
          QRCode(this.accounts.qr).width(208).height(208).color(Color.Black).backgroundColor(Color.White)
        } else {
          LoadingProgress().width(38).height(38).color(this.ui.accent)
        }
      }.width(248).height(248).backgroundColor(Color.White).borderRadius(18).justifyContent(FlexAlign.Center)
      Text(this.accounts.status).fontSize(17).fontColor($r('app.color.ink')).fontWeight(FontWeight.Medium)
      if (this.accounts.qr) {
        Text('剩余 ' + this.accounts.remaining + ' 秒').fontSize(13).fontColor($r('app.color.secondary'))
        IconAction({ label: '刷新二维码', symbol: $r('sys.symbol.arrow_clockwise'), run: () => this.accounts.scan() })
      }
      Text('仅限本人扫码，请勿转发二维码').fontSize(13).fontColor($r('app.color.secondary'))
    }.width('100%').padding({ top: 26, bottom: 32 })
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
    Column({ space: 14 }) {
      Text('我的账号').fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.ink')).width('100%')
      Row({ space: 12 }) {
        Text('游').fontSize(18).fontColor($r('app.color.secondary')).width(44).height(44).borderRadius(22)
          .backgroundColor($r('app.color.subtle')).textAlign(TextAlign.Center)
        Text('游客模式').fontSize(16).fontColor($r('app.color.ink')).layoutWeight(1)
        if (this.accounts.current) {
          HuiButton({ theme: this.ui, label: '切换',
            compact: true, variant: AppButtonVariant.ACCENT_SOFT, immersive: this.ui.immersive,
            onTap: () => { this.accounts.choose(''); } })
        } else {
          Text('使用中').fontSize(14).fontColor(this.ui.accent)
        }
      }.padding(16).width('100%').borderRadius(16).backgroundColor($r('app.color.surface'))
      ForEach(this.accounts.profiles, (profile: Identity) => {
        Column({ space: 10 }) {
          Row({ space: 12 }) {
            Image(profile.avatar).width(44).height(44).borderRadius(22).backgroundColor($r('app.color.subtle'))
            Column({ space: 4 }) {
              Text(profile.name).fontSize(16).fontColor($r('app.color.ink')).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text('UID ' + profile.uid).fontSize(12).fontColor($r('app.color.secondary'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            if (this.accounts.current === profile.uid) {
              Text('使用中').fontSize(14).fontColor(this.ui.accent)
            } else {
              HuiButton({ theme: this.ui, label: '切换',
                compact: true, variant: AppButtonVariant.ACCENT_SOFT, immersive: this.ui.immersive,
                onTap: () => { this.accounts.choose(profile.uid); } })
            }
            if (this.accounts.current === profile.uid) {
              SymbolGlyph($r('sys.symbol.more')).fontSize(21).fontColor([this.ui.accent]).width(44).height(44)
                .accessibilityText('账号操作').accessibilityRole(AccessibilityRoleType.BUTTON)
                .bindMenu(this.accountMenu(profile))
            } else {
              IconAction({ label: '移除账号', symbol: $r('sys.symbol.trash'), run: () => this.confirmRemove(profile) })
            }
          }.width('100%')
        }.width('100%').padding(16).backgroundColor($r('app.color.surface')).borderRadius(16)
      }, (profile: Identity) => profile.uid + ':' + profile.name + ':' + profile.avatar)
      if (this.accounts.current && this.accounts.renewal) {
        Text(this.accounts.renewal).fontSize(13).fontColor($r('app.color.secondary')).width("100%")
      }
      if (this.accounts.message) {
        Text(this.accounts.message).fontColor($r('app.color.secondary')).fontSize(14).width('100%')
      }
      if (this.accounts.busy) {
        LoadingProgress().width(38).height(38).color(this.ui.accent)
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
          .fontSize(13).lineHeight(21).fontColor($r('app.color.secondary')).width('100%')
      }
    }.width('100%').enabled(!this.accounts.busy).padding({ top: 12, bottom: 28 })
  }

  build() {
    Scroll(this.list) {
      Column() {
        if (this.accounts.scanning) { this.scanner() }
        else { this.accountList() }
      }.width('100%').padding({ top: this.topInset })
    }.padding({ left: 18, right: 18 }).width('100%').height('100%')
      .align(Alignment.Top).scrollBar(BarState.Off)
  }
}
