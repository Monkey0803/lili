import { HuiTheme, HuiButton, AppButtonVariant } from 'harmony_ui';
import { webview } from '@kit.ArkWeb';
import { Accounts } from './Accounts';
import { AGENT } from '../data/Transport';

const WEB = 'https://www.bilibili.com/';
const LOGIN = 'https://passport.bilibili.com/login?gourl=' + encodeURIComponent(WEB);
const MOBILE = 'https://passport.bilibili.com/h5-app/passport/login?gourl=https%3A%2F%2Fm.bilibili.com%2F';
const API = 'https://api.bilibili.com/';

@Component
export struct SmsLogin {
  @Consume ui: HuiTheme;
  @ObjectLink accounts: Accounts;
  @State private mobile: boolean = false;

  build() {
    Column() {
      if (this.mobile) {
        PassportView({ accounts: this.accounts, mobile: true }).layoutWeight(1)
      } else {
        PassportView({ accounts: this.accounts, mobile: false }).layoutWeight(1)
      }
      HuiButton({ theme: this.ui, label: this.mobile ? '使用网页版登录（支持续期检查）' : '改用移动版（到期需重新登录）',
        variant: AppButtonVariant.MUTED_TEXT, disabled: this.accounts.busy, onTap: () => { this.mobile = !this.mobile; } })
    }.width('100%')
  }
}

@Component
struct PassportView {
  @Consume ui: HuiTheme;
  @ObjectLink accounts: Accounts;
  mobile: boolean = false;
  @State private error: boolean = false;
  @State private loading: boolean = true;
  private controller: webview.WebviewController = new webview.WebviewController();
  private timer: number = -1;
  private active: boolean = false;
  private reading: boolean = false;
  private redirectBlocked: boolean = false;
  @State private received: boolean = false;
  @State private continuing: boolean = false;

  aboutToDisappear(): void {
    this.stop();
  }

  private stop(): void {
    this.active = false;
    this.received = false;
    this.continuing = false;
    this.redirectBlocked = false;
    clearInterval(this.timer);
    try { webview.WebCookieManager.clearAllCookiesSync(true); } catch (_) {}
  }

  private loadFailed(): void {
    if (this.received) { this.check(true); return; }
    this.stop();
    this.error = true;
  }

  private start(): void {
    try {
      webview.WebCookieManager.clearAllCookiesSync(true);
      if (!this.mobile) { this.controller.setCustomUserAgent(AGENT); }
      this.active = true;
      clearInterval(this.timer);
      this.timer = setInterval(() => this.check(), 900);
    } catch (_) { this.loadFailed(); }
  }

  // Size the document itself so fixed dialogs outside the login form share its viewport.
  private async selectSms(): Promise<void> {
    try {
      await this.controller.runJavaScript(
        "if (location.origin === 'https://passport.bilibili.com' && location.pathname === '/login') {" +
        "const tab = document.querySelector('.main__right .tabs_wp > div:last-child');" +
        "if (tab) {" +
        "if (!tab.classList.contains('tab_active')) { tab.click(); }" +
        "const meta=document.querySelector('meta[name=viewport]') || document.createElement('meta');" +
        "meta.name='viewport'; meta.content='width=device-width, initial-scale=1'; document.head.appendChild(meta);" +
        "const css=document.createElement('style');" +
        "css.textContent='html,body,body>div:has(.login_wp){min-width:0!important;overflow-x:clip}" +
        " .login_wp{width:100%;max-width:440px;padding:24px 0 36px!important}" +
        " .main__right input{min-width:0;font-size:17px!important}" +
        " .main__right input::placeholder{color:#707784!important;opacity:1}" +
        " .login_wp .login-protocol{color:#555f70;font-size:13px;line-height:20px}" +
        " .login_wp .tabs_wp div:not(.tab_active){color:#586273}" +
        " .login__main{justify-content:center;margin-top:20px!important} .main__left,.main__middle-line{display:none!important}" +
        " .main__right .tab__form,.main__right .btn_wp{width:min(400px,94vw)}" +
        " .main__right .btn__primary_big{width:100%!important}" +
        " .main__right .tab__form .form__item{padding:10px}" +
        " .main__right .tab__form .form__item div:not(:last-child){margin-right:8px}" +
        " .login-protocol p{flex-wrap:wrap}'; document.head.appendChild(css); }}");
    } catch (_) {} // The official page also allows manual tab selection.
  }

  private async refreshToken(): Promise<string | undefined> {
    try {
      const result = await this.controller.runJavaScript(
        "location.origin === 'https://www.bilibili.com' ? (localStorage.getItem('ac_time_value') || '') : null");
      const value = JSON.parse(result) as string;
      if (typeof value !== 'string') { return undefined; }
      return /^[A-Za-z0-9_=-]{16,512}$/.test(value) ? value : '';
    } catch (_) { return undefined; }
  }

  private async check(withoutToken: boolean = false): Promise<void> {
    if (!this.active || this.reading || this.accounts.busy) { return; }
    this.reading = true;
    try {
      const raw = await webview.WebCookieManager.fetchCookie(API, true);
      if (!this.active) { return; }
      if (!raw.includes('SESSDATA=') || !raw.includes('bili_jct=')) {
        this.received = false;
        return;
      }
      if (!this.mobile && !this.received) {
        this.received = true;
        console.info('Lili SMS session received');
      }
      if (this.mobile || withoutToken) {
        await this.accounts.finishSms(raw);
        return;
      }
      // A valid session can arrive before the official page finishes transferring its refresh token.
      if (!this.controller.getUrl().startsWith(WEB)) {
        if (this.redirectBlocked && !this.continuing) { this.continueLogin(); }
        return;
      }
      const token = await this.refreshToken();
      if (!this.active || token === undefined) { return; }
      console.info('Lili SMS web callback renewable=' + !!token);
      await this.accounts.finishSms(raw, token);
    } catch (_) {
      // No session exists until the official page completes verification.
    } finally { this.reading = false; }
  }

  private continueLogin(): void {
    if (!this.active || this.accounts.busy) { return; }
    if (this.continuing) { this.check(true); return; }
    this.continuing = true;
    // Never follow a rejected link. Resume only at the fixed HTTPS origin.
    try { this.controller.loadUrl(WEB); }
    catch (_) { this.check(true); }
  }

  build() {
    Column({ space: $r('app.float.hui_space_s') }) {
      Text(this.accounts.busy ? '正在验证账号…' : '哔哩哔哩官方登录 · passport.bilibili.com')
        .fontSize($r('app.float.hui_font_size_caption')).fontColor($r('app.color.secondary')).width('100%')
      if (this.error) {
        Text('登录页面加载失败，请检查网络后重试').fontColor($r('app.color.secondary'))
          .textAlign(TextAlign.Center).fontSize($r('app.float.hui_font_size_caption')).margin({ top: $r('app.float.hui_space_wide') })
        HuiButton({ theme: this.ui, label: '重新加载', showIcon: true, icon: $r('sys.symbol.arrow_clockwise'),
          immersive: this.ui.immersive, onTap: () => {
          this.error = false;
          this.loading = true;
        } })
      } else {
        Stack() {
          Web({ src: this.mobile ? MOBILE : LOGIN, controller: this.controller, incognitoMode: true })
            .width('100%').height('100%').metaViewport(true).zoomAccess(true).overviewModeAccess(this.mobile).domStorageAccess(true).fileAccess(false)
            .hitTestBehavior(this.received ? HitTestMode.None : HitTestMode.Default)
            .onControllerAttached(() => this.start())
            .onOverrideUrlLoading((request) => {
              if (!request.isMainFrame()) { return false; }
              const url = request.getRequestUrl();
              if (this.mobile && url.startsWith('https://m.bilibili.com/')) { this.check(); return true; }
              const blocked = !/^https:\/\/(passport|account|www)\.bilibili\.com\//i.test(url);
              if (blocked && !this.mobile) {
                this.redirectBlocked = true;
                this.check();
              }
              return blocked;
            })
            .onPageEnd((event) => {
              if (!this.mobile && event.url.startsWith('https://passport.bilibili.com/login')) { this.selectSms(); }
              if (event.url !== 'about:blank') { this.loading = false; this.check(); }
            })
            .onErrorReceive((event) => { if (event.request.isMainFrame()) { this.loadFailed(); } })
            .onHttpErrorReceive((event) => { if (event.request.isMainFrame()) { this.loadFailed(); } })
          if (this.received) {
            Column({ space: $r('app.float.hui_space_m') }) {
              LoadingProgress().width($r('app.float.hui_choice_compact')).height($r('app.float.hui_choice_compact')).color(this.ui.accent)
              Text('已收到登录会话，请勿重复提交验证码').fontSize($r('app.float.hui_font_size_body')).fontColor($r('app.color.ink'))
              if (!this.accounts.busy) {
                Text(this.continuing ? '若仍未完成，可先登录，之后扫码开启自动续期。' :
                  '正在等待官方页面跳转。若未自动跳转，可继续验证。')
                  .fontSize($r('app.float.hui_font_size_section')).fontColor($r('app.color.secondary')).textAlign(TextAlign.Center)
                HuiButton({ theme: this.ui, label: this.continuing ? '先登录，暂不开启续期' : '继续验证登录',
                  immersive: this.ui.immersive, onTap: () => this.continueLogin() })
              }
            }.padding($r('app.float.hui_space_l')).width('100%').height('100%').backgroundColor($r('app.color.surface'))
              .justifyContent(FlexAlign.Center)
          } else if (this.loading) { LoadingProgress().width($r('app.float.hui_control_compact')).height($r('app.float.hui_control_compact')).color(this.ui.accent) }
        }.layoutWeight(1).width('100%')
      }
    }.width('100%').padding({ bottom: $r('app.float.hui_space_m') })
  }
}
