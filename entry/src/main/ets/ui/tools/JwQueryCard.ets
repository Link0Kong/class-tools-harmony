import { Services } from '../../app/Services';
import { UserdataRepository } from '../../data/sync/UserdataRepository';
import { JsonBlob } from '../../data/sync/JsonBlob';
import { JwSection, JwBand, JwRow, jwCall, jwReason, readSections } from '../../features/jw/JwQuery';
import { Tokens } from '../theme/Tokens';

@Component
export struct JwQueryCard {
  @State pwd: string = '';
  @State busy: boolean = false;
  @State message: string = '';
  @State parts: JwSection[] = [];
  @State selected: number = 0;
  @State filter: string = '';
  @State page: number = 0;
  private generation: number = 0;
  private timer: number = -1;

  aboutToDisappear(): void {
    this.generation++;
    clearTimeout(this.timer);
    this.pwd = ''; this.parts = []; this.busy = false; this.message = '';
  }

  private async start(): Promise<void> {
    if (this.busy || this.pwd.length === 0) return;
    const owner = Services.userdata;
    const id = ++this.generation;
    this.busy = true;
    const request = jwCall(Services.api, 'jw_query_start', 'p_pwd', this.pwd);
    this.pwd = '';
    this.message = '正在提交本人查询…';
    try {
      const data = await request;
      if (id !== this.generation || owner !== Services.userdata) return;
      const job: string = JsonBlob.asString(JsonBlob.get(data, 'job_id'), '');
      if (!JsonBlob.asBoolean(JsonBlob.get(data, 'ok'), false) || job.length === 0) {
        this.message = jwReason(JsonBlob.asString(JsonBlob.get(data, 'reason'), ''));
        this.busy = false;
        return;
      }
      this.poll(job, id, owner, Date.now() + 240000);
    } catch (e) {
      if (id === this.generation && owner === Services.userdata) {
        this.busy = false; this.message = '无法连接教务查询服务';
      }
    }
  }

  private async poll(job: string, id: number, owner: UserdataRepository, until: number): Promise<void> {
    if (id !== this.generation || owner !== Services.userdata) return;
    if (Date.now() >= until) { this.busy = false; this.message = '等待超时，请稍后重试'; return; }
    try {
      const state = await jwCall(Services.api, 'jw_query_status', 'p_id', job);
      if (id !== this.generation || owner !== Services.userdata) return;
      if (state !== undefined) {
        const status = JsonBlob.asString(state['status'], '');
        if (!JsonBlob.asBoolean(state['ok'], false) || status === 'failed') {
          this.message = jwReason(JsonBlob.asString(state['reason'], '')); this.busy = false; return;
        }
        if (status === 'done') {
          const next = readSections(state);
          this.message = next.length > 0 ? '查询完成' : '教务数据格式已变更，请更新客户端';
          if (next.length > 0) { this.parts = next; this.select(0); }
          this.busy = false; return;
        }
        this.message = status === 'claimed' ? '正在读取学校教务记录…' : '等待校园网代理…';
      }
    } catch (e) {
      if (id !== this.generation || owner !== Services.userdata) return;
      this.message = '正在重新连接查询服务…';
    }
    this.timer = setTimeout(() => { this.poll(job, id, owner, until); }, 2000);
  }

  private select(index: number): void {
    this.selected = index; this.filter = ''; this.page = 0;
  }

  private rows(): JwRow[] {
    const needle = this.filter.trim().toLowerCase();
    return this.parts[this.selected].items.filter((r: JwRow) => (r.title + ' ' + r.detail).toLowerCase().includes(needle));
  }

  private peak(): number {
    return this.parts[this.selected].bars.reduce((peak: number, b: JwBand) => Math.max(peak, b.count), 1);
  }

  private countText(): string {
    const part = this.parts[this.selected];
    let text = '已读取 ' + part.items.length + ' 条';
    if (part.total !== null && part.total !== part.items.length) text += ' / 学校共 ' + part.total + ' 条';
    if (this.filter.length > 0) text += ' · 匹配 ' + this.rows().length + ' 条';
    return text;
  }

  build() {
    Column({ space: 10 }) {
      Text('我的教务').fontSize(Tokens.F_TITLE).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
      Text('用当前班级账号对应的学校密码查询。校园网代理读取你的课表、成绩、考试、选课、公告和培养记录，结果可在十分钟内取回。')
        .fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_TERTIARY)
      TextInput({ text: this.pwd, placeholder: '教务密码' }).type(InputType.Password).maxLength(128)
        .onChange((v: string) => { this.pwd = v; })
      Button('查询我的教务').enabled(!this.busy && this.pwd.length > 0).backgroundColor(Tokens.MIST_TEAL)
        .onClick(() => { this.start(); })
      if (this.message.length > 0) { Text(this.message).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_PRIMARY) }
      if (this.parts.length > 0) {
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.parts, (part: JwSection, i: number) => {
            Button(part.title).fontSize(Tokens.F_CAPTION).margin(3)
              .backgroundColor(i === this.selected ? Tokens.MIST_TEAL : Tokens.CARD_EDGE)
              .fontColor(i === this.selected ? '#FFFFFF' : Tokens.TEXT_PRIMARY).onClick(() => { this.select(i); })
          }, (part: JwSection) => part.id)
        }
        Text(this.parts[this.selected].title).fontSize(Tokens.F_LABEL).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
        if (this.parts[this.selected].summary.length > 0) { Text(this.parts[this.selected].summary).fontColor(Tokens.TEXT_PRIMARY) }
        if (this.parts[this.selected].note.length > 0) { Text(this.parts[this.selected].note).fontColor(Tokens.TEXT_TERTIARY) }
        ForEach(this.parts[this.selected].bars, (bar: JwBand) => {
          Row({ space: 8 }) {
            Text(bar.label).width(66).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_PRIMARY)
            Progress({ value: bar.count, total: this.peak(), type: ProgressType.Linear }).layoutWeight(1).color(Tokens.MIST_TEAL)
            Text('' + bar.count).fontColor(Tokens.TEXT_PRIMARY)
          }.width('100%')
        }, (bar: JwBand) => bar.label + '_' + bar.count)
        TextInput({ text: this.filter, placeholder: '筛选课程、学期或地点' }).onChange((v: string) => { this.filter = v; this.page = 0; })
        Text(this.countText()).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_TERTIARY)
        ForEach(this.rows().slice(this.page * 20, this.page * 20 + 20), (item: JwRow) => {
          Column({ space: 4 }) {
            Text(item.title).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
            if (item.detail.length > 0) { Text(item.detail).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_PRIMARY) }
            Divider()
          }.width('100%').alignItems(HorizontalAlign.Start)
        }, (item: JwRow, i: number) => i + '_' + item.title + '_' + item.detail)
        if (this.rows().length > 20) {
          Row({ space: 8 }) {
            Button('上一页').enabled(this.page > 0).onClick(() => { this.page--; })
            Text('' + (this.page + 1)).fontColor(Tokens.TEXT_PRIMARY)
            Button('下一页').enabled((this.page + 1) * 20 < this.rows().length).onClick(() => { this.page++; })
          }
        }
      }
    }.width('100%').padding(16).alignItems(HorizontalAlign.Start).backgroundColor(Tokens.CARD).borderRadius(Tokens.RADIUS_CARD)
  }
}
