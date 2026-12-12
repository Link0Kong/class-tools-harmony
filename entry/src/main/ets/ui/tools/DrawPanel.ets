import { webview } from '@kit.ArkWeb';
import { pasteboard } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { Services } from '../../app/Services';
import { JsonBlob, Blob } from '../../data/sync/JsonBlob';
import { ImageSaver } from '../../data/export/ImageSaver';
import { PageInsets } from '../theme/PageInsets';

class DrawBridge {
  receive: (value: string) => void = () => {};
  send(value: string): void { this.receive(value); }
}

@Component
export struct DrawPanel {
  @Prop options: string = '{}';
  onClose: () => void = () => {};
  private controller: webview.WebviewController = new webview.WebviewController();
  private bridge: DrawBridge = new DrawBridge();
  private owner: string = '';

  aboutToAppear(): void {
    this.owner = Services.currentSid;
    this.bridge.receive = (value: string) => { this.handle(value); };
  }
  aboutToDisappear(): void {
    this.owner = '';
    this.bridge.receive = () => {};
  }

  private async handle(raw: string): Promise<void> {
    if (!this.owner || Services.currentSid !== this.owner) return;
    const request = JsonBlob.parse(raw);
    if (!request) return;
    const method = JsonBlob.asString(request['method'], '');
    const id = JsonBlob.asNumber(request['id'], 0);
    const body = JsonBlob.asBlob(request['params']);
    if (!body || !id) return;
    let reply: Blob = {};
    try {
      if (method === 'close') { this.onClose(); return; }
      if (method === 'copy') {
        const text = JsonBlob.asString(body['text'], '');
        await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text));
      } else if (method === 'save') {
        const name = JsonBlob.asString(body['file'], '');
        if (!name.endsWith('.png') || /[\\\/]/.test(name)) throw new Error();
        const bytes = new util.Base64Helper().decodeSync(JsonBlob.asString(body['image'], ''));
        const file = await ImageSaver.writeToAppFile(bytes.buffer as ArrayBuffer, name);
        const result = await ImageSaver.saveToGallery(file, name);
        if (!result.ok) reply['error'] = result.message;
      } else if (['draw_schedule_get','draw_schedule_create','draw_schedule_cancel','draw_schedule_list','draw_record_list'].includes(method)) {
        const response = await Services.api.post('rpc/' + method, JSON.stringify(body), '', true);
        if (!response.ok) throw new Error();
        reply = JsonBlob.parse(response.value) || {};
      } else { return; }
    } catch (_) { reply['error'] = '操作失败，请检查网络或相册权限'; }
    if (this.owner && this.owner === Services.currentSid) {
      this.controller.runJavaScript('window.DrawHost.reply(' + id + ',' + JSON.stringify(reply) + ')').catch(() => {});
    }
  }

  build() {
    Column() {
      Web({ src: $rawfile('draw.html'), controller: this.controller })
        .javaScriptAccess(true).domStorageAccess(false).blockNetwork(true)
        .javaScriptProxy({ object: this.bridge, name: 'DrawNative', methodList: ['send'], controller: this.controller })
        .onLoadIntercept((event: OnLoadInterceptEvent) => {
          const url = event.data.getRequestUrl();
          return !url.startsWith('resource://') || !url.endsWith('/draw.html');
        })
        .onPageEnd(() => {
          this.controller.runJavaScript('window.DrawHost.start(' + this.options + ')').catch(() => {});
        })
        .width('100%').layoutWeight(1)
    }.width('100%').height('100%').padding({ top: 32, bottom: 20 }).backgroundColor('#F1F6F5')
  }
}
