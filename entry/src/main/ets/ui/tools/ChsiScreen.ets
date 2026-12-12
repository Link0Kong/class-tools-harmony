import { webview } from '@kit.ArkWeb';
import { util } from '@kit.ArkTS';
import { picker, fileIo as fs } from '@kit.CoreFileKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import { AppGlobal } from '../../app/AppGlobal';
import { Services } from '../../app/Services';
import { PageHeader } from '../components/PageHeader';
import { Tokens } from '../theme/Tokens';

interface ChsiLine { label: string; value: string; source: string }
interface ChsiAction { id: string; label: string }
interface ChsiCard {
  title: string; note: string; kind: string; image: string; input: string;
  lines: ChsiLine[]; buttons: ChsiAction[]
}
interface ChsiView { status: string; busy: boolean; blocks: ChsiCard[] }
interface ChsiPacket { method: string; id: number; data: Object }

class ChsiPort {
  receive: (message: string) => void = () => {};
  postMessage(message: string): void { this.receive(message); }
}

@Component
export struct ChsiScreen {
  onClose: () => void = () => {};
  private engine: webview.WebviewController = new webview.WebviewController();
  private port: ChsiPort = new ChsiPort();
  private owner: string = '';
  private scroll: Scroller = new Scroller();
  private codec: util.Base64Helper = new util.Base64Helper();
  private urls: string[] = ['https://my.chsi.com.cn/archive/index.jsp',
    'https://my.chsi.com.cn/archive/bab/index.jsp','https://www.chsi.com.cn/xlcx/bgcx.jsp'];
  @State cards: ChsiCard[] = [];
  @State password: string = '';
  @State status: string = '正在打开档案…';
  @State busy: boolean = false;

  aboutToAppear(): void {
    this.owner = Services.currentToken;
    this.port.receive = (message: string) => { this.handle(message); };
  }

  aboutToDisappear(): void {
    this.port.receive = () => {};
    this.owner = '';
    this.cards = [];
    this.password = '';
  }

  private current(): boolean { return this.owner.length > 0 && this.owner === Services.currentToken; }

  private send(action: string, value: string = ''): void {
    if (!this.current()) return;
    this.password = '';
    this.engine.runJavaScript('Archive.run(' + JSON.stringify(action) + ',' + JSON.stringify(value) + ')')
      .catch(() => { this.status = '请重新打开学信档案'; });
  }

  private async handle(message: string): Promise<void> {
    if (!this.current()) return;
    try {
      const req = JSON.parse(message) as ChsiPacket;
      if (req.method === 'view') {
        const state = req.data as ChsiView;
        if (state.blocks[0]?.title !== this.cards[0]?.title) this.scroll.scrollEdge(Edge.Top);
        this.cards = state.blocks;
        this.status = state.status;
        this.busy = state.busy;
      } else if (req.method === 'save') {
        const ctx = AppGlobal.context;
        if (!ctx) return;
        const opts = new picker.DocumentSaveOptions();
        opts.newFileNames = ['学信报告.pdf'];
        const uris = await new picker.DocumentViewPicker(ctx).save(opts);
        if (!uris.length || !this.current()) return;
        const dest = fs.openSync(uris[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          const file = this.codec.decodeSync(req.data as string);
          if (fs.writeSync(dest.fd, file.buffer as ArrayBuffer) !== file.byteLength) throw new Error();
          this.status = '已保存原件';
        } finally { fs.closeSync(dest); }
      } else if (req.method === 'store' || req.method === 'official') {
        let result = 'null';
        try {
          const path = req.method === 'store' ? 'rpc/chsi_store' : 'rpc/chsi_official';
          const reply = await Services.api.post(path, JSON.stringify(req.data), '', true, 40000);
          if (reply.ok) result = JSON.stringify(JSON.parse(reply.value));
        } catch (_) {}
        if (this.current()) await this.engine.runJavaScript('Archive.reply(' + req.id + ',' + result + ')');
      }
    } catch (_) { this.status = '操作未完成，请重新尝试'; }
  }

  private async action(id: string): Promise<void> {
    const ctx = AppGlobal.context;
    if (!ctx || !this.current()) return;
    try {
      if (id === 'file') {
        const options = new picker.DocumentSelectOptions();
        options.maxSelectNumber = 1;
        options.fileSuffixFilters = ['.pdf'];
        const uris = await new picker.DocumentViewPicker(ctx).select(options);
        if (!uris.length || !this.current()) return;
        const file = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
        try {
          const size = fs.statSync(file.fd).size;
          if (size <= 0 || size > 4194304) { this.status = '请选择不超过 4 MB 的 PDF'; return; }
          const buffer = new ArrayBuffer(size);
          if (fs.readSync(file.fd,buffer) !== size) throw new Error();
          this.send('pdf', this.codec.encodeToStringSync(new Uint8Array(buffer)));
        } finally { fs.closeSync(file); }
      } else if (id === 'scan') {
        const result = await scanBarcode.startScanForResult(ctx, {
          scanTypes: [scanCore.ScanType.QR_CODE], enableAlbum: true, enableMultiMode: false });
        this.send('scanned', result.originalValue);
      } else if (id.startsWith('link')) {
        await ctx.startAbility({ action: 'ohos.want.action.viewData', entities: ['entity.system.browsable'],
          uri: this.urls[Number(id.slice(4))] });
      } else { this.send(id, this.password); }
    } catch (_) { this.status = '已取消或未能完成操作'; }
  }

  @Builder
  private card(item: ChsiCard) {
    Column({ space: 10 }) {
      Text(item.title).fontSize(19).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
      Text(item.note).fontSize(14).fontColor(Tokens.TEXT_SECONDARY).lineHeight(22)
      if (item.image.length > 0) {
        Image(item.image).height(item.kind === 'qr' ? 230 : 130).width('100%').objectFit(ImageFit.Contain)
          .accessibilityText(item.kind === 'qr' ? '档案授权二维码' : '档案照片')
      }
      ForEach(item.lines, (line: ChsiLine) => {
        Divider().color(Tokens.DIVIDER)
        Row({ space: 12 }) {
          Text((item.kind === 'timeline' ? '● ' : '') + line.label).width('32%').fontSize(14).fontColor(Tokens.TEXT_SECONDARY)
          Text(line.value).layoutWeight(1).fontSize(16).fontColor(Tokens.TEXT_PRIMARY)
            .copyOption(item.kind === 'secret' ? CopyOptions.LocalDevice : CopyOptions.None)
        }.width('100%')
        if (line.source.length) { Text(line.source).fontSize(13).fontColor(Tokens.TEXT_SECONDARY) }
      }, (line: ChsiLine, i: number) => String(i) + line.label + line.value + line.source)
      if (item.input.length > 0) {
        TextInput({ text: this.password, placeholder: item.input }).type(InputType.Password)
          .maxLength(128).onChange((value: string) => { this.password = value; })
      }
      if (item.buttons.length) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(item.buttons, (act: ChsiAction, i: number) => {
            Button(act.label).fontSize(14).enabled(!this.busy).constraintSize({ maxWidth: '100%' })
              .backgroundColor(i === 0 ? Tokens.HERO_DARK : Tokens.TINT_BLUE)
              .fontColor(i === 0 ? Tokens.HERO_TEXT : Tokens.TEXT_PRIMARY)
              .onClick(() => { this.action(act.id); }).margin({ right: 6, bottom: 6 })
          }, (act: ChsiAction) => act.id + act.label)
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(16).borderRadius(18)
      .backgroundColor(item.kind === 'hero' ? Tokens.TINT_BLUE : Tokens.CARD_STRONG)
  }

  build() {
    PageHeader({ taskColors: true, title: '学信网', onBack: this.onClose }) {
      Column() {
        Web({ src: $rawfile('chsi.html'), controller: this.engine }).width(1).height(1).opacity(0)
          .blockNetwork(true).domStorageAccess(false).javaScriptAccess(true)
          .javaScriptProxy({ object: this.port, name: 'ChsiPort', methodList: ['postMessage'], controller: this.engine })
          .onLoadIntercept((event: OnLoadInterceptEvent) => {
            const url = event.data.getRequestUrl();
            return !url.startsWith('resource://') || !url.endsWith('/chsi.html');
          })
          .onPageEnd(() => { this.engine.runJavaScript('Archive.start()').catch(() => { this.status = '档案组件未就绪'; }); })
        if (this.status.length) { Text(this.status).fontColor(Tokens.TEXT_PRIMARY).padding(12) }
        Scroll(this.scroll) {
          Column({ space: 12 }) {
            ForEach(this.cards, (item: ChsiCard) => {
              this.card(item)
            }, (item: ChsiCard, i: number) => String(i) + item.title + item.note + JSON.stringify(item.lines) + JSON.stringify(item.buttons) + item.image.length)
          }.padding({ left: 16, right: 16, top: 12, bottom: 36 }).width('100%')
        }.layoutWeight(1).width('100%')
      }.height('100%').width('100%')
    }
  }
}
