import { webview } from '@kit.ArkWeb';
import { AppGlobal } from '../../app/AppGlobal';
import { Services } from '../../app/Services';
import { PageHeader } from '../components/PageHeader';
import { Tokens } from '../theme/Tokens';
import { NativeShare, ShareResult } from '../../features/share/NativeShare';
import { showFeedback } from '../components/AppFeedback';

const ORIGIN: string = 'https://tool.furina.fun';
const START: string = ORIGIN + '/knowledge/?native=1';
const TRUSTED = /^https:\/\/tool\.furina\.fun\/knowledge\/(?:[?#][^\s]*)?$/;
interface KnowledgeIdentity { sid: string; token: string }
interface KnowledgeMessage { type: string; session: KnowledgeIdentity; theme: string; accent: string; fontScale: number }

@Component
export struct KnowledgeScreen {
  @Prop query: string = '';
  @StorageProp('immersiveToolDark') @Watch('appearanceChanged') private darkMode: boolean = false;
  @StorageProp('systemFontScale') @Watch('appearanceChanged') private fontScale: number = 1;
  onClose: () => void = () => {};
  @State private error: string = '';
  @State private progress: number = 0;
  private controller: webview.WebviewController = new webview.WebviewController();
  private active: boolean = false;
  private fail: boolean = false;
  private back = (): boolean => {
    try {
      if (this.controller.accessBackward()) { this.controller.backward(); return true; }
    } catch (_) {}
    return false;
  };

  private appearanceChanged(): void {
    if (!this.active || this.fail) return;
    this.sendSession(this.controller.getUrl()).catch(() => {});
  }

  private share(): void {
    let url: string = START + this.query;
    try {
      const current: string = this.controller.getUrl();
      if (TRUSTED.test(current)) url = current;
    } catch (_) {}
    NativeShare.shareLink(url, '知识工坊 · 班级知识文章', '打开后可查看正文、图表与互动实验')
      .then((result: ShareResult) => {
        if (!result.ok) showFeedback(this.getUIContext(), result.message);
      });
  }

  aboutToAppear(): void { this.active = true; AppGlobal.toolBack = this.back; }
  aboutToDisappear(): void {
    this.active = false;
    if (AppGlobal.toolBack === this.back) AppGlobal.toolBack = undefined;
  }
  private async sendSession(url: string): Promise<void> {
    if (!TRUSTED.test(url) || this.fail) return;
    try {
      const identity = await Services.sessionStore.load();
      if (!this.active || this.fail || !TRUSTED.test(this.controller.getUrl())) return;
      if (!identity || !identity.token || Services.currentSid !== identity.sid) {
        this.error = '请重新验证班级身份'; return;
      }
      const message: KnowledgeMessage = { type: 'ct-native-session',
        session: { sid: identity.sid, token: identity.token },
        theme: this.darkMode ? 'dark' : 'light',
        accent: Tokens.MIST_TEAL,
        fontScale: this.fontScale > 0 ? this.fontScale : 1 };
      this.controller.postMessage(JSON.stringify(message), [], ORIGIN);
    } catch (_) { if (this.active) this.error = '无法载入班级会话，请重试'; }
  }

  build() {
    PageHeader({
      title: '知识工坊',
      actionText: '分享',
      onAction: () => this.share(),
      onBack: () => { if (!this.back()) this.onClose(); }
    }) {
      Stack() {
        Web({ src: START + this.query, controller: this.controller })
          .javaScriptAccess(true).domStorageAccess(true).fileAccess(false).geolocationAccess(false)
          .mixedMode(MixedMode.None).cacheMode(CacheMode.None)
          .onLoadIntercept((event: OnLoadInterceptEvent) => {
            if (!event.data.isMainFrame()) return false;
            const url = event.data.getRequestUrl();
            if (TRUSTED.test(url)) return false;
            if (/^https:\/\//i.test(url) && event.data.isRequestGesture()) {
              AppGlobal.context?.startAbility({ action: 'ohos.want.action.viewData',
                entities: ['entity.system.browsable'], uri: url }).catch(() => { this.error = '无法打开外部链接'; });
            }
            return true;
          })
          .onPageBegin(() => { this.fail = false; this.progress = 0; this.error = ''; })
          .onHttpErrorReceive((event: OnHttpErrorReceiveEvent) => {
            if (event.request.isMainFrame()) { this.fail = true; this.error = '知识工坊暂时不可用'; }
          })
          .onErrorReceive((event: OnErrorReceiveEvent) => {
            if (event.request.isMainFrame()) { this.fail = true; this.error = '连接失败，请检查网络'; }
          })
          .onPageEnd((event: OnPageEndEvent) => { this.sendSession(event.url); })
          .onProgressChange((event: OnProgressChangeEvent) => { this.progress = event.newProgress; })
          .width('100%').height('100%')
        if (this.error.length > 0) {
          Column({space: 12}) {
            Text(this.error).fontColor(Tokens.TEXT_SECONDARY)
            Button('重新加载').onClick(() => { this.error = ''; this.controller.refresh(); })
          }.justifyContent(FlexAlign.Center).width('100%').height('100%').backgroundColor(Tokens.BG)
        } else if (this.progress < 100) {
          Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
            .width('100%').height(2).align(Alignment.Top).hitTestBehavior(HitTestMode.None)
        }
      }.width('100%').height('100%')
    }
  }
}
