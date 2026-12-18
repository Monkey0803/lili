import { Accounts } from './Accounts';
import { Identity } from './Passport';
import { SmsLogin } from './SmsLogin';

const PINK: string = '#E93669';
const INK: string = '#191D2A';

@Component
export struct AccountPage {
  @ObjectLink accounts: Accounts;
  close: () => void = () => {};

  private confirmRemove(profile: Identity): void {
    this.getUIContext().showAlertDialog({
      title: '移除账号？',
      message: '将从本机删除「' + profile.name + '」的登录信息。下次使用需要重新登录。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '移除', fontColor: PINK, action: () => { this.accounts.remove(profile.uid); } }
    });
  }

  @Builder
  scanner() {
    Column({ space: 14 }) {
      Text('扫码登录').fontSize(24).fontWeight(FontWeight.Bold).fontColor(INK)
      Text('打开哔哩哔哩客户端，使用扫一扫').fontSize(15).fontColor('#646D80')
      Column() {
        if (this.accounts.qr) {
          QRCode(this.accounts.qr).width(208).height(208).color(Color.Black).backgroundColor(Color.White)
        } else {
          LoadingProgress().width(38).height(38).color(PINK)
        }
      }.width(248).height(248).backgroundColor(Color.White).borderRadius(18).justifyContent(FlexAlign.Center)
      Text(this.accounts.status).fontSize(17).fontColor(INK).fontWeight(FontWeight.Medium)
      if (this.accounts.qr) {
        Text('剩余 ' + this.accounts.remaining + ' 秒').fontSize(13).fontColor('#646D80')
        Button('刷新二维码').fontColor(PINK).backgroundColor('#FFE9F0').onClick(() => this.accounts.scan())
      }
      Text('仅限本人扫码，请勿转发二维码').fontSize(13).fontColor('#646D80')
    }.width('100%').padding({ top: 26, bottom: 32 })
  }

  @Builder
  accountList() {
    Column({ space: 14 }) {
      Text('我的账号').fontSize(26).fontWeight(FontWeight.Bold).fontColor(INK).width('100%')
      Row({ space: 12 }) {
        Text('游').fontSize(18).fontColor('#677186').width(44).height(44).borderRadius(22)
          .backgroundColor('#ECEFF5').textAlign(TextAlign.Center)
        Text('游客模式').fontSize(16).fontColor(INK).layoutWeight(1)
        if (this.accounts.current) {
          Button('切换').backgroundColor('#FFF0F4').fontColor(PINK).fontSize(14).height(34)
            .onClick(() => { this.accounts.choose(''); })
        } else {
          Text('使用中').fontSize(14).fontColor(PINK)
        }
      }.padding(16).width('100%').borderRadius(16).backgroundColor(Color.White)
      ForEach(this.accounts.profiles, (profile: Identity) => {
        Column({ space: 10 }) {
          Row({ space: 12 }) {
            Image(profile.avatar).width(44).height(44).borderRadius(22).backgroundColor('#ECEFF5')
            Column({ space: 4 }) {
              Text(profile.name).fontSize(16).fontColor(INK).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text('UID ' + profile.uid).fontSize(12).fontColor('#697185')
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            if (this.accounts.current === profile.uid) {
              Text('使用中').fontSize(14).fontColor(PINK)
            } else {
              Button('切换').fontColor(PINK).backgroundColor('#FFF0F4').fontSize(14).height(34)
                .onClick(() => { this.accounts.choose(profile.uid); })
            }
          }.width('100%')
          Divider().color('#ECEFF5')
          Row() {
            Text('验证登录').fontSize(14).fontColor('#555F74').height(34)
              .onClick(() => { this.accounts.choose(profile.uid); })
              .visibility(this.accounts.current === profile.uid ? Visibility.Visible : Visibility.Hidden)
            Blank()
            Text('移除').height(34).fontSize(14).fontColor('#A33D53').onClick(() => this.confirmRemove(profile))
          }.width('100%')
        }.width('100%').padding(16).backgroundColor(Color.White).borderRadius(16)
      }, (profile: Identity) => profile.uid + ':' + profile.name + ':' + profile.avatar)
      if (this.accounts.current && this.accounts.renewal) {
        Text(this.accounts.renewal).fontSize(13).fontColor("#646D80").width("100%")
      }
      if (this.accounts.message) {
        Text(this.accounts.message).fontColor('#6C4557').fontSize(14).width('100%')
      }
      if (this.accounts.busy) {
        LoadingProgress().width(38).height(38).color(PINK)
      } else if (!this.accounts.available) {
        Button('重新读取账号').width('100%').backgroundColor(PINK).onClick(() => this.accounts.restore())
      } else {
        Button(this.accounts.profiles.length ? '扫码添加账号' : '扫码登录').height(46).width('100%')
          .fontSize(16).backgroundColor(PINK).onClick(() => this.accounts.scan())
        Button('手机号验证码登录').height(46).width('100%').fontSize(16)
          .fontColor(PINK).backgroundColor('#FFE9F0').onClick(() => this.accounts.startSms())
      }
      Text('登录信息仅保存在本机安全资产库。切换到游客模式可保留账号，移除后需重新登录。')
        .fontSize(13).lineHeight(21).fontColor('#697185').width('100%')
    }.width('100%').enabled(!this.accounts.busy).padding({ top: 12, bottom: 28 })
  }

  build() {
    Column() {
      Row() {
        Text(this.accounts.scanning || this.accounts.sms ? '‹  取消登录' : '‹  返回')
          .fontSize(16).fontColor(PINK).height(48).onClick(this.close)
        Blank()
        Text('Lili').fontStyle(FontStyle.Italic).fontSize(22).fontWeight(FontWeight.Bold).fontColor(PINK)
      }.width('100%')
      if (this.accounts.sms) {
        SmsLogin({ accounts: this.accounts }).layoutWeight(1)
      } else {
        Scroll() {
          Column() {
            if (this.accounts.scanning) { this.scanner() }
            else { this.accountList() }
          }.width('100%')
        }.layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
      }
    }.padding({ left: 18, right: 18 }).width('100%').height('100%').backgroundColor('#F6F7FB')
  }
}
