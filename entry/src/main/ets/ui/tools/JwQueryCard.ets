import { Services } from '../../app/Services';
import { UserdataRepository } from '../../data/sync/UserdataRepository';
import { JsonBlob } from '../../data/sync/JsonBlob';
import { JwSection, JwBand, JwRow, JwEvent, JwMetric, JwView, JwChart, JwPoint,
  jwCall, jwReason, jwStatus, readAgenda, readSections } from '../../features/jw/JwQuery';
import { Tokens } from '../theme/Tokens';

@Component
export struct JwQueryCard {
  @State pwd: string = '';
  @State busy: boolean = false;
  @State message: string = '';
  @State parts: JwSection[] = [];
  @State selected: number = -1;
  @State agenda: JwEvent[] = [];
  @State term: string = '';
  @State day: number = 0;
  private days: string[] = ['全部星期', '周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  @State filter: string = '';
  @State page: number = 0;
  private generation: number = 0;
  private timer: number = -1;

  aboutToDisappear(): void {
    this.generation++;
    clearTimeout(this.timer);
    this.pwd = ''; this.parts = []; this.agenda = []; this.busy = false; this.message = ''; this.select(-1);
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
          if (next.length > 0) { this.parts = next; this.agenda = readAgenda(state); this.select(-1); }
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
    this.selected = index; this.term = ''; this.day = 0; this.filter = ''; this.page = 0;
  }

  private rows(): JwRow[] {
    const needle = this.filter.trim().toLowerCase();
    return this.scopedRows().filter((r: JwRow) => (this.day === 0 || this.day === r.weekday)
      && (r.title + ' ' + r.detail).toLowerCase().includes(needle));
  }

  private scopedRows(): JwRow[] {
    return this.parts[this.selected].items.filter((r: JwRow) => this.term.length === 0 || r.term === this.term);
  }

  private activeView(): JwView {
    const part = this.parts[this.selected];
    const active = part.views.find((v: JwView) => v.term === this.term);
    if (active !== undefined) return active;
    const charts: JwChart[] = [];
    if (part.bars.length > 0) {
      charts.push({ title: part.id === 'grades' ? '数值成绩分布' : '已读记录分布', unit: '条',
        max: part.bars.reduce((p: number, b: JwBand) => Math.max(p, b.count), 1),
        points: part.bars.map((b: JwBand): JwPoint => ({ label: b.label, value: b.count })) });
    }
    return { term: '', metrics: [], charts: charts };
  }

  private countText(): string {
    const part = this.parts[this.selected];
    let text = (this.term ? '本学期 ' : '已读取 ') + this.scopedRows().length + ' 条';
    if (!this.term && part.total !== null && part.total !== part.items.length) text += ' / 学校共 ' + part.total + ' 条';
    if (this.day > 0) text += ' · ' + this.days[this.day] + ' ' + this.scopedRows().filter((r: JwRow) => r.weekday === this.day).length + ' 条';
    if (this.filter.length > 0) text += ' · 匹配 ' + this.rows().length + ' 条';
    return text;
  }

  build() {
    Column({ space: 10 }) {
      Text('我的教务').fontSize(Tokens.F_TITLE).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
      Text('输入当前班级账号对应的教务密码，查看本人学业记录。查询结果可在十分钟内取回。')
        .fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_TERTIARY)
      TextInput({ text: this.pwd, placeholder: '教务密码' }).type(InputType.Password).maxLength(128)
        .onChange((v: string) => { this.pwd = v; })
      Button('查询我的教务').enabled(!this.busy && this.pwd.length > 0).backgroundColor(Tokens.FILL_TEAL).fontColor(Color.White)
        .onClick(() => { this.start(); })
      if (this.message.length > 0) { Text(this.message).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_PRIMARY) }
      if (this.parts.length > 0 && this.selected < 0) {
        Text('学业概览').fontSize(Tokens.F_TITLE).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
        if (this.agenda.length > 0) {
          Text('近期安排').fontSize(Tokens.F_LABEL).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
          ForEach(this.agenda, (event: JwEvent) => {
            Button({ type: ButtonType.Normal }) {
              Column({ space: 4 }) {
                Text(event.when).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY)
                Text(event.title).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
                Text(event.detail).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY)
              }.alignItems(HorizontalAlign.Start).width('100%')
            }.width('100%').height('auto').padding(10).borderRadius(10).backgroundColor(Tokens.CARD_EDGE)
              .onClick(() => { this.select(this.parts.findIndex((p: JwSection) => p.id === event.sectionId)); })
          }, (event: JwEvent, i: number) => i + '_' + event.when + event.title + event.detail)
        }
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.parts, (part: JwSection, i: number) => {
            Button({ type: ButtonType.Normal }) {
              Column({ space: 3 }) {
                Text(part.title).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
                Text(jwStatus(part)).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY)
              }
            }.width('47%').height('auto').padding(10).margin(3).borderRadius(10)
              .backgroundColor(Tokens.CARD_EDGE).onClick(() => { this.select(i); })
          }, (part: JwSection) => part.id + '_' + part.state + '_' + part.items.length)
        }
      }
      if (this.selected >= 0 && this.selected < this.parts.length) {
        Button('返回学业概览').onClick(() => { this.select(-1); })
        Text(this.parts[this.selected].title).fontSize(Tokens.F_LABEL).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
        if (this.parts[this.selected].views.length > 1) {
          Select(this.parts[this.selected].views.map((v: JwView): SelectOption => ({ value: v.term || '全部学期' })))
            .value(this.term || '全部学期').onSelect((i: number) => { this.term = this.parts[this.selected].views[i].term; this.day = 0; this.page = 0; })
        }
        if (this.parts[this.selected].views.length === 0 && this.parts[this.selected].summary.length > 0) { Text(this.parts[this.selected].summary).fontColor(Tokens.TEXT_PRIMARY) }
        if (this.parts[this.selected].note.length > 0) { Text(this.parts[this.selected].note).fontColor(Tokens.TEXT_TERTIARY) }
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.activeView().metrics, (m: JwMetric) => {
            Column({ space: 3 }) {
              Text(m.label).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY)
              Text(m.value).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
            }.padding(8).margin(3).backgroundColor(Tokens.CARD_EDGE).borderRadius(8)
          }, (m: JwMetric) => m.label + m.value)
        }
        ForEach(this.activeView().charts, (chart: JwChart) => {
          Column({ space: 8 }) {
            Text(chart.title).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
            ForEach(chart.points, (point: JwPoint) => {
              Row({ space: 8 }) {
                Text(point.label).width('37%').fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_PRIMARY)
                Progress({ value: point.value, total: chart.max, type: ProgressType.Linear }).layoutWeight(1).color(Tokens.MIST_TEAL)
                Text('' + point.value + chart.unit).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_PRIMARY)
              }.width('100%')
            }, (p: JwPoint, i: number) => i + '_' + p.label + '_' + p.value)
          }.width('100%').alignItems(HorizontalAlign.Start)
        }, (chart: JwChart) => this.term + '_' + JSON.stringify(chart))
        if (this.parts[this.selected].id === 'timetable' && this.parts[this.selected].items.some((r: JwRow) => r.weekday > 0)) {
          Select(this.days.map((d: string): SelectOption => ({ value: d }))).value(this.days[this.day])
            .onSelect((i: number) => { this.day = i; this.page = 0; })
        }
        TextInput({ text: this.filter, placeholder: '筛选课程、学期或地点' }).onChange((v: string) => { this.filter = v; this.page = 0; })
        Text(this.countText()).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_TERTIARY)
        ForEach(this.rows().slice(this.page * 20, this.page * 20 + 20), (item: JwRow) => {
          Column({ space: 4 }) {
            Text(item.title).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
            if (item.highlight.length > 0) { Text(item.highlight).fontColor(Tokens.INK_TEAL) }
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
