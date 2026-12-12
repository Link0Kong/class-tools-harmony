import { util } from '@kit.ArkTS';
import { Services } from '../../app/Services';
import { PageHeader } from '../components/PageHeader';
import { AppGlobal } from '../../app/AppGlobal';
import { ApiResult } from '../../data/net/ApiResult';

interface Question {
  id: string;
  label: string;
  type: string;
  required: boolean;
  version?: number;
  options?: string[];
}
interface Slot {
  id: string;
  limit: number;
  label: string;
}
interface Specification {
  opens?: number;
  fields: Question[];
  slots: Slot[];
  url?: string;
}
interface Answer {
  slot?: string;
  fields?: Record<string, string>;
}
interface Submission {
  status: string;
  revision: number;
  answer: Answer;
}
interface Activity {
  interactionId: string;
  noticeId: string;
  version: number;
  revision: number;
  kind: string;
  title: string;
  spec: Specification;
  required: boolean;
  requirement: string;
  deadline: number;
  paused: boolean;
  canJoin: boolean;
  counts?: Record<string, number>;
  mine?: Submission;
}
interface Alias {
  old: string;
  id: string;
}
interface Result {
  ok: boolean;
  reason?: string;
  now: number;
  actions: Activity[];
  aliases: Alias[];
}
interface ActionRequest {
  op: string;
  interactionId?: string;
  requestId?: string;
  revision?: number;
  mineRevision?: number;
  answer?: Answer;
}

@Component
export struct NoticeActivities {
  @Prop target: string = 'home';
  onWeb: (id: string) => void = () => {};
  onClose: () => void = () => {};
  @State private rows: Activity[] = [];
  @State private message: string = '';
  @State private busy: boolean = false;
  @State private values: Record<string, string> = {};
  @State private now: number = 0;
  private sid: string = '';
  private visible: boolean = false;

  aboutToAppear(): void {
    this.sid = Services.currentSid;
    this.visible = true;
    this.load();
  }

  aboutToDisappear(): void { this.visible = false; }

  private async call(p: ActionRequest): Promise<Result> {
    const r: ApiResult = await Services.api.post('rpc/notice_v2', JSON.stringify({ p: p }), '', true, 25000);
    if (!this.visible || this.sid !== Services.currentSid || !r.ok) throw new Error('请求失败');
    return JSON.parse(r.value) as Result;
  }

  private inputKey(a: Activity, id: string): string { return a.interactionId + '/' + id; }

  private value(a: Activity, id: string): string {
    return this.values[this.inputKey(a, id)] ?? (id === ':slot' ? a.mine?.answer.slot : a.mine?.answer.fields?.[id]) ?? '';
  }

  private async load(a?: Activity, withdraw: boolean = false): Promise<void> {
    if (this.busy || this.sid !== Services.currentSid) return;
    this.busy = true;
    this.message = '';
    try {
      if (a) {
        const fields: Record<string, string> = {};
        a.spec.fields.forEach((f: Question) => { fields[f.id] = this.value(a, f.id); });
        const out: Result = await this.call({
          op: withdraw ? 'withdraw' : 'submit', interactionId: a.interactionId, requestId: util.generateRandomUUID(true),
          revision: a.revision, mineRevision: a.mine?.revision ?? 0,
          answer: { slot: this.value(a, ':slot'), fields: fields }
        });
        if (!out.ok) { this.message = out.reason ?? '提交失败'; return; }
      }
      const d: Result = await this.call({ op: 'list' });
      if (!d.ok) { this.message = d.reason ?? '加载失败'; return; }
      this.values = {};
      this.now = d.now;
      this.rows = d.actions.filter((x: Activity) => this.target === 'home' || x.noticeId === this.target ||
        x.interactionId === this.target || d.aliases.some((ref: Alias) => ref.old === this.target && ref.id === x.interactionId));
      this.message = this.rows.length === 0 ? '暂无可办理活动' : '';
    } catch (_) {
      this.message = '请刷新或转至网页办理';
    } finally { this.busy = false; }
  }

  private supported(a: Activity): boolean {
    return a.version === 1 && ['signup','receipt','external','form'].includes(a.kind) && !!a.spec?.fields &&
      a.spec.fields.every((f: Question) => (f.version ?? 1) === 1 && ['choice','text','number','date'].includes(f.type));
  }

  private status(a: Activity): string {
    const state: string = a.mine?.status ?? '';
    const label: string = state === 'verified' ? '管理员已核实' : state === 'self' ? '本人已完成' :
      state === 'submitted' ? '已提交' : state === 'withdrawn' ? '已撤回' : '未办理';
    const mode: string = a.required ? '本人必办' : a.requirement === 'optional' ? '自愿参加' :
      a.requirement === 'targeted' ? '无需办理' : '待确认';
    const date: string = new Date(a.deadline + 28800000).toISOString().slice(5, 16).replace('T', ' ');
    return mode + ' · ' + label + ' · ' + date + ' 截止' + (a.paused ? ' · 已暂停' : '');
  }

  private live(a: Activity): boolean { return !!a.mine && a.mine.status !== 'withdrawn'; }

  private openLink(a: Activity): void {
    const link: string = a.spec.url ?? '';
    if (/^https:\/\//.test(link)) {
      AppGlobal.context?.startAbility({ action: 'ohos.want.action.viewData', uri: link }).catch(() => {
        this.message = '请使用网页打开链接';
      });
    }
  }

  @Builder
  private form(a: Activity) {
    if (a.kind === 'external') {
      Button('打开外部办理链接').onClick(() => { this.openLink(a); })
    }
    ForEach(a.spec.slots, (s: Slot) => {
      Button((s.id === this.value(a, ':slot') ? '✓ ' : '') + s.label + ' · 余 ' + (s.limit - (a.counts?.[s.id] ?? 0)))
        .onClick(() => { this.values[this.inputKey(a, ':slot')] = s.id; })
    }, (s: Slot) => s.id)
    ForEach(a.spec.fields, (f: Question) => {
      Text(f.label + (f.required ? ' *' : ''))
      if (f.type === 'choice') {
        ForEach(f.options ?? [], (o: string) => {
          Button((this.value(a, f.id) === o ? '✓ ' : '') + o)
            .onClick(() => { this.values[this.inputKey(a, f.id)] = o; })
        }, (o: string) => o)
      } else {
        TextInput({ text: this.value(a, f.id), placeholder: f.type === 'date' ? '年-月-日' : '请输入' })
          .onChange((v: string) => { this.values[this.inputKey(a, f.id)] = v; })
      }
    }, (f: Question) => f.id)
    if (a.canJoin && this.now < a.deadline && this.now >= (a.spec.opens ?? 0)) {
      Row({ space: 10 }) {
        if (!a.paused && (!this.live(a) || a.kind === 'signup' || a.spec.fields.length > 0)) {
          Button(a.kind === 'external' ? '本人已完成' : this.live(a) ? '保存修改' : '确认提交')
            .enabled(!this.busy).onClick(() => { this.load(a); })
        }
        if (this.live(a)) {
          Button('撤回').enabled(!this.busy).onClick(() => { this.load(a, true); })
        }
      }
    }
  }

  build() {
    PageHeader({ title: '通知与活动', onBack: this.onClose, actionText: '刷新', onAction: () => { this.load(); } }) {
      Scroll() {
        Column({ space: 16 }) {
          Button('网页办理、发布与管理').onClick(() => { this.onWeb(this.target); })
          if (this.busy) { LoadingProgress().height(32) }
          if (this.message) { Text(this.message) }
          ForEach(this.rows, (a: Activity) => {
            Column({ space: 12 }) {
              Text(a.title).fontSize(20).fontWeight(FontWeight.Bold)
              Text(this.status(a)).fontSize(14)
              if (this.supported(a)) { this.form(a) }
              Button('在新版网页办理与管理').onClick(() => { this.onWeb(a.interactionId); })
              Divider()
            }.alignItems(HorizontalAlign.Start).width('100%')
          }, (a: Activity) => a.interactionId + ':' + this.now)
        }.width('100%').padding(20)
      }.layoutWeight(1)
    }
  }
}
