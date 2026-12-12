import { PageInsets } from '../theme/PageInsets';
﻿import { RosterPicker } from '../components/RosterPicker';
import { ClassMember, LeagueMember } from '../../data/member/ClassMember';
import { Services } from '../../app/Services';
import { Blob, JsonBlob, JsonValue } from '../../data/sync/JsonBlob';
import {
  DrawConfig,
  DrawEntry,
  DrawPoolSource,
  DrawReceipt,
  DrawResult,
  DrawSortMode,
  drawSortLabel
} from '../../features/draw/DrawModels';
import { defaultDrawRandom } from '../../features/draw/DrawRandom';
import { DrawProofRound, ProofEvent } from '../../data/draw/DrawProofPublisher';
import { NativeShare } from '../../features/share/NativeShare';
import { DrawConfigCodec } from '../../features/draw/DrawConfigCodec';
import { DrawStep, DrawTransition, DrawWorkflow, DrawWorkflowState } from '../../features/draw/DrawWorkflow';
import { Tokens } from '../theme/Tokens';
import { Motion } from '../theme/Motion';
import { PageHeader } from '../components/PageHeader';
import { GlassBar } from '../components/GlassBar';
import { DrawSession } from '../../app/DrawSession';
import { DrawPanel } from './DrawPanel';
import { DrawValidator } from '../../features/draw/DrawValidator';

/**
 * 抽签工具：STEP1 配置 → STEP2 候选 → STEP3 结果。
 *
 * - 参数写回 `userdata.draw`（脏检测 + 防抖推送，跨端一致）；
 * - 候选来源支持「号码范围 / 班级名单」（名单来源显示姓名，不显示学号）；
 * - 结果支持剔除补抽、重抽、切换排序（排序写回 config.sort）。
 */
@Component
export struct DrawScreen {
  onClose: () => void = () => {
  };

  @State private step: DrawStep = DrawStep.CONFIG;
  private scroller: Scroller = new Scroller();
  @State private start: number = 1;
  @State private end: number = 70;
  @State private count: number = 10;
  @State private dup: boolean = false;
  @State private excl: string = '';
  @State private sort: DrawSortMode = DrawSortMode.DRAW_ORDER;
  @State private source: DrawPoolSource = DrawPoolSource.RANGE;
  @State private candidates: DrawEntry[] = [];
  @State private result: DrawResult | undefined = undefined;
  private round?: DrawProofRound;
  private proofRevision: number = 0;
  private pendingProof: Promise<DrawReceipt | undefined> | undefined = undefined;
  @State private receipt: DrawReceipt | undefined = undefined;
  @State private proofStatus: string = '';
  @State private errorMsg: string = '';
  @State private seatNames: string[] = [];
  @State private seats: number[] = [];
  @State private selectedSeats: number[] = [];
  @State private leagueSeats: number[] = [];
  @State private membersList: ClassMember[] = [];
  @State private editingRoster: boolean = false;
  @State private panel: string = '';
  @State private title: string = '';
  @State private labelText: string = '';
  @State private adjusting: boolean = false;
  private aliases: Map<number, string> = new Map<number, string>();
  private started: number = 0;

  private labels(): Blob[] {
    const rows: Blob[] = [];
    this.aliases.forEach((nm: string, n: number) => {
      const label: Blob = { 'n': n, 'nm': nm };
      rows.push(label);
    });
    return rows;
  }
  private parseNames(): Map<number, string> | undefined {
    const names = new Map<number, string>();
    let next = 1;
    for (const raw of this.labelText.split('\n')) {
      const line = raw.trim();
      if (!line) continue;
      const m = /^(\d{1,5})(?:\s+|[.,，:：、=\-]\s*)(.+)$/.exec(line);
      const n = m ? Number(m[1]) : next;
      const name = m ? m[2].trim() : line;
      names.set(n, name);
      next = Math.max(next,n + 1);
      if (n > 99999 || Array.from(name).length > 40 || names.size > 300 || !name) return undefined;
    }
    return names;
  }
  private parseLabels(): boolean {
    const names = this.parseNames();
    if (!names) {
      this.errorMsg = '最多可给 300 个号码起名，每个名称 1 到 40 字';
      return false;
    }
    this.aliases = names;
    return true;
  }
  private namesPreview(): string {
    const names = this.parseNames();
    if (!names) return '最多 300 个号码，每个名称 1 到 40 字';
    const valid = DrawValidator.validate(this.currentConfig(),this.selectedSeats);
    const rows: string[] = [];
    let missing = 0;
    names.forEach((name: string,n: number) => {
      if (valid.ok && !valid.numbers.includes(n)) missing++;
      else if (rows.length < 3) rows.push(n + ' → ' + name);
    });
    let text = rows.join('    ');
    if (missing) text += '\n' + missing + ' 个号码不参与本次抽签';
    if (this.labelText.split('\n').filter((s: string) => s.trim().length > 0).length > names.size) text += '\n同一号码只保留最后一行';
    return text.trim();
  }
  private fillExample(): void {
    const valid = DrawValidator.validate(this.currentConfig(),this.selectedSeats);
    if (!valid.ok) {
      this.errorMsg = valid.error?.message || '请先检查号码范围';
      return;
    }
    const examples: string[] = ['星河组','海洋组','森林组'];
    this.labelText = valid.numbers.slice(0,3).map((n: number,i: number) => n + ' ' + examples[i]).join('\n');
    this.errorMsg = '';
  }

  private openPanel(action: string): void {
    if (action === 'plan' && !this.parseLabels()) return;
    const params: Blob = { 'title': this.title.trim() || '随机抽签', 'range': [this.start,this.end],
      'count': this.count, 'dup': this.dup, 'excl': Array.from(DrawValidator.parseExcluded(this.excl).numbers),
      'rosterN': this.source === DrawPoolSource.ROSTER ? this.selectedSeats.length : 0 };
    const draft: Blob = { 'params': params, 'pool': this.selectedSeats, 'labels': this.labels() };
    const options: Blob = { 'action': action, 'draft': draft };
    if ((action === 'poster' || action === 'result') && this.result) {
      const receipt = this.receipt;
      const rev = this.round?.events.length ?? 0;
      params['rev'] = rev;
      params['items'] = this.result.entries.map((item: DrawEntry): Blob => {
        const row: Blob = { 'n': item.number, 'nm': this.aliases.get(item.number) || '' };
        return row;
      });
      params['id'] = this.round?.id || 'DRAW';
      params['total'] = this.result.pool.length;
      params['hash'] = receipt?.hash || '';
      params['url'] = receipt ? receipt.url() + '?rev=' + rev : '';
      params['at'] = receipt?.at || this.started;
      options['data'] = params;
    }
    this.panel = JSON.stringify(options);
  }

  aboutToAppear(): void {
    this.restoreConfig();
    this.loadRoster();
  }

  private restoreConfig(): void {
    const sections: Blob = Services.userdata.currentSections();
    const config: DrawConfig = DrawConfigCodec.fromJson(JsonBlob.get(sections, 'draw'));
    this.start = config.start;
    this.end = config.end;
    this.count = config.count;
    this.dup = config.allowDuplicates;
    this.excl = config.excludedText;
    this.sort = config.sort;
  }

  private async loadRoster(): Promise<void> {
    const loaded = await Services.members.load(false);
    const seats: number[] = [];
    const names: string[] = [];
    for (let i = 0; i < loaded.members.length; i++) {
      seats.push(loaded.members[i].seat);
      names.push(loaded.members[i].name);
    }
    this.seats = seats;
    this.selectedSeats = seats.slice();
    this.membersList = loaded.members;
    this.seatNames = names;
    const league = await Services.league.load(false);
    this.leagueSeats = league.members.map((m: LeagueMember) => m.seat);
  }

  private currentConfig(): DrawConfig {
    const config: DrawConfig = new DrawConfig();
    config.start = this.start;
    config.end = this.end;
    config.count = this.count;
    config.allowDuplicates = this.dup;
    config.excludedText = this.excl;
    config.sort = this.sort;
    config.poolSource = this.source;
    return config;
  }

  private nameOf(number: number): string {
    if (this.aliases.has(number)) return this.aliases.get(number) || '';
    if (this.source !== DrawPoolSource.ROSTER) {
      return '';
    }
    const index: number = this.seats.indexOf(number);
    return index >= 0 && index < this.seatNames.length ? this.seatNames[index] : '';
  }

  /** 参数写回云端 `userdata.draw`（保留未知字段）。 */
  private async persistConfig(): Promise<void> {
    const current: Blob = Services.userdata.currentSections();
    const next: Blob = {};
    const keys: string[] = JsonBlob.keys(current);
    for (let i = 0; i < keys.length; i++) {
      next[keys[i]] = current[keys[i]];
    }
    const existing: Blob | undefined = JsonBlob.asBlob(JsonBlob.get(current, 'draw'));
    next['draw'] = DrawConfigCodec.toJson(this.currentConfig(), existing);
    await Services.userdata.updateCurrent(next);
  }

  private toPreview(): void {
    if (!this.parseLabels()) return;
    this.persistConfig();
    let state: DrawWorkflowState = new DrawWorkflowState();
    state.config = this.currentConfig();
    const transition: DrawTransition = DrawWorkflow.toPreview(state, this.selectedSeats, (n: number) => this.nameOf(n));
    if (!transition.ok || transition.state === undefined) {
      this.errorMsg = transition.error !== undefined ? transition.error.message : '无法生成候选';
      return;
    }
    this.errorMsg = '';
    this.candidates = transition.state.candidates;
    this.step = DrawStep.PREVIEW;
  }

  private swipeNext(): void {
    if (this.step === DrawStep.CONFIG) {
      this.toPreview();
    }
  }

  private startDraw(): void {
    let state: DrawWorkflowState = new DrawWorkflowState();
    state.step = DrawStep.PREVIEW;
    state.config = this.currentConfig();
    state.candidates = this.candidates;
    const round = new DrawProofRound(Services.currentSid);
    const transition: DrawTransition = DrawWorkflow.startDraw(state, round.random());
    if (!transition.ok || transition.state === undefined || transition.state.result === undefined) {
      this.errorMsg = transition.error !== undefined ? transition.error.message : '抽签失败';
      return;
    }
    this.errorMsg = '';
    this.result = transition.state.result;
    this.round = round;
    this.started = Date.now();
    round.start(this.result, this.title.trim() || "随机抽签", this.labels());
    this.publishProof();
    DrawSession.set(this.result);
    this.step = DrawStep.RESULT;
  }

  private async publishProof(): Promise<void> {
    const round = this.round;
    if (!round) return;
    const rev = ++this.proofRevision;
    this.receipt = undefined;
    this.proofStatus = '正在存证…';
    const pending = round.publish(Services.api, () => Services.currentSid);
    this.pendingProof = pending;
    const receipt = await pending;
    if (this.round !== round || this.proofRevision !== rev) return;
    this.pendingProof = undefined;
    this.receipt = receipt;
    this.proofStatus = receipt ? '已存证 · 今日第 ' + receipt.sequence + ' 次（全班共 ' + receipt.total + ' 次）'
      : '未存证 · 点按重试';
  }

  private back(): void {
    if (this.step === DrawStep.RESULT) {
      this.step = DrawStep.PREVIEW;
      this.result = undefined;
      return;
    }
    if (this.step === DrawStep.PREVIEW) {
      this.step = DrawStep.CONFIG;
      this.candidates = [];
      return;
    }
    this.onClose();
  }

  private changeSort(mode: DrawSortMode): void {
    this.sort = mode;
    this.persistConfig();
    if (this.step !== DrawStep.RESULT || this.result === undefined) {
      return;
    }
    let state: DrawWorkflowState = new DrawWorkflowState();
    state.step = DrawStep.RESULT;
    state.config = this.currentConfig();
    state.result = this.result;
    const transition: DrawTransition = DrawWorkflow.changeSort(state, mode, defaultDrawRandom());
    if (transition.ok && transition.state !== undefined) {
      this.result = transition.state.result;
      DrawSession.set(this.result);
    }
  }

  private reroll(): void {
    if (this.result === undefined) {
      return;
    }
    let state: DrawWorkflowState = new DrawWorkflowState();
    state.step = DrawStep.RESULT;
    state.config = this.currentConfig();
    state.result = this.result;
    const round = new DrawProofRound(Services.currentSid);
    const transition: DrawTransition = DrawWorkflow.reroll(state, round.random());
    if (!transition.ok || transition.state === undefined) {
      this.errorMsg = transition.error !== undefined ? transition.error.message : '重抽失败';
      return;
    }
    this.errorMsg = '';
    this.result = transition.state.result;
    this.round = round;
    this.started = Date.now();
    round.start(this.result!, this.title.trim() || "随机抽签", this.labels());
    this.publishProof();
    DrawSession.set(this.result);
  }

  private removeAt(index: number): void {
    if (this.result === undefined) {
      return;
    }
    let state: DrawWorkflowState = new DrawWorkflowState();
    state.step = DrawStep.RESULT;
    state.config = this.currentConfig();
    state.result = this.result;
    const transition: DrawTransition = DrawWorkflow.removeAndRedraw(state, index, true, defaultDrawRandom());
    if (!transition.ok || transition.state === undefined) {
      this.errorMsg = transition.error !== undefined ? transition.error.message : '剔除失败';
      return;
    }
    this.errorMsg = '';
    this.result = transition.state.result;
    const log = this.result?.log;
    if (this.round && log && log.length > 0) {
      const last = log[log.length - 1];
      this.round.events.push(new ProofEvent('remove', last.removed.number, last.added?.number ?? null));
      this.publishProof();
    }
    DrawSession.set(this.result);
  }

  private async openExport(): Promise<void> {
    if (this.result === undefined) {
      return;
    }
    if (this.pendingProof) {
      const revision = this.proofRevision;
      let timer = -1;
      try {
        await Promise.race([this.pendingProof, new Promise<undefined>((resolve) => {
          timer = setTimeout(() => resolve(undefined), 6000);
        })]);
      } finally {
        if (timer >= 0) clearTimeout(timer);
      }
      if (revision !== this.proofRevision || this.step !== DrawStep.RESULT || !this.result) return;
    }
    this.openPanel('poster');
  }

  @Builder
  sortChip(mode: DrawSortMode) {
    Text(drawSortLabel(mode))
      .fontSize(Tokens.F_CAPTION)
      .fontColor(this.sort === mode ? '#FFFFFF' : Tokens.TEXT_SECONDARY)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor(this.sort === mode ? Tokens.FILL_TEAL : Tokens.CONTROL)
      .borderRadius(Tokens.RADIUS_PILL)
      .margin({ right: 8, bottom: 8 })
      .onClick(() => {
        this.changeSort(mode);
      })
  }

  @Builder
  sourceChip(source: DrawPoolSource, label: string) {
    Text(label)
      .fontSize(Tokens.F_CAPTION)
      .fontColor(this.source === source ? '#FFFFFF' : Tokens.TEXT_SECONDARY)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .backgroundColor(this.source === source ? Tokens.FILL_BLUE : Tokens.CONTROL)
      .borderRadius(Tokens.RADIUS_PILL)
      .margin({ right: 8 })
      .onClick(() => {
        this.source = source;
        this.persistConfig();
      })
  }

  @Builder
  numberField(label: string, value: number, onChange: (value: number) => void) {
    Column() {
      Text(label)
        .fontSize(Tokens.F_CAPTION)
        .fontColor(Tokens.TEXT_SECONDARY)
      TextInput({ text: '' + value })
        .type(InputType.Number)
        .height(44)
        .margin({ top: 4 })
        .backgroundColor(Tokens.CONTROL)
        .borderRadius(10)
        .fontSize(Tokens.F_BODY)
        .onChange((text: string) => {
          const parsed: number = Number(text);
          if (Number.isFinite(parsed) && parsed > 0) {
            onChange(Math.round(parsed));
          }
        })
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
  }

  @Builder
  configStep() {
    Scroll(this.scroller) {
      Column() {
        Column() {
          TextInput({ text: this.title, placeholder: '抽签名称（选填）如第十二周值日安排' })
            .onChange((v: string) => { this.title = Array.from(v).slice(0,40).join(''); })
          Row({ space: 6 }) {
            Button('定时抽签').onClick(() => { this.openPanel('plan'); })
            Button('预约管理').onClick(() => { this.openPanel('manager'); })
            Button('抽签记录').onClick(() => { this.openPanel('records'); })
          }.margin({ top: 10, bottom: 10 })
          Row() {
            Text('给号码起名（选填）').fontSize(Tokens.F_BODY).fontColor(Tokens.TEXT_PRIMARY).layoutWeight(1)
            if (!this.labelText.trim()) {
              Button('填入示例').fontSize(Tokens.F_CAPTION).height(34).onClick(() => { this.fillExample(); })
            }
          }.width('100%')
          Text('只改变抽中时显示的名称，不改变抽签范围。每行输入一个号码和名称，用空格分开。')
            .fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY).width('100%').margin({ top: 6, bottom: 8 })
          TextArea({ text: this.labelText, placeholder: '1 星河组\n2 海洋组\n3 森林组' })
            .height(92).onChange((v: string) => { this.labelText = v; })
          if (this.labelText.trim()) {
            Text(this.namesPreview()).fontColor(Tokens.INK_TEAL).fontSize(Tokens.F_BODY).width('100%').margin({ top: 8 })
          }
          Text('可粘贴表格的两列。只填名称时，从 1 号开始编号。请用组名或代号。')
            .fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY).width('100%').margin({ top: 6, bottom: 14 })
          Row({ space: 12 }) {
            this.numberField('起始', this.start, (value: number) => {
              this.start = Math.min(value, 999);
            })
            this.numberField('结束', this.end, (value: number) => {
              this.end = Math.min(value, 999);
            })
          }
          .width('100%')

          Row({ space: 12 }) {
            this.numberField('抽取个数', this.count, (value: number) => {
              this.count = Math.min(value, 999);
            })
            Column() {
              Text('允许重复')
                .fontSize(Tokens.F_CAPTION)
                .fontColor(Tokens.TEXT_SECONDARY)
              Toggle({ type: ToggleType.Switch, isOn: this.dup })
                .margin({ top: 6 })
                .selectedColor(Tokens.MIST_TEAL)
                .onChange((isOn: boolean) => {
                  this.dup = isOn;
                })
            }
            .alignItems(HorizontalAlign.Start)
            .width(110)
          }
          .width('100%')
          .margin({ top: 14 })

          Text('排除号码（选填）')
            .fontSize(Tokens.F_CAPTION)
            .fontColor(Tokens.TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 14 })
          TextInput({ placeholder: '如 3,7,10-12', text: this.excl })
            .height(44)
            .margin({ top: 4 })
            .backgroundColor(Tokens.CONTROL)
            .borderRadius(10)
            .fontSize(Tokens.F_BODY)
            .onChange((text: string) => {
              this.excl = text;
            })

          Text('从哪里抽？')
            .fontSize(Tokens.F_CAPTION)
            .fontColor(Tokens.TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 16, bottom: 8 })
          Row() {
            this.sourceChip(DrawPoolSource.RANGE, '号码范围')
            this.sourceChip(DrawPoolSource.ROSTER, '班级名单' + (this.seats.length > 0 ? ' · ' + this.seats.length : ''))
          }

          if (this.source === DrawPoolSource.ROSTER) {
            Button((this.editingRoster ? '收起名单' : '编辑名单') + ' · 已选 ' + this.selectedSeats.length + ' 人')
              .fontSize(Tokens.F_LABEL).fontColor(Tokens.INK_TEAL).backgroundColor(Tokens.TINT_TEAL)
              .onClick(() => { this.editingRoster = !this.editingRoster; })
            if (this.editingRoster) {
              RosterPicker({ members: this.membersList, leagueSeats: this.leagueSeats, selected: this.selectedSeats,
                onSelect: (seats: number[]) => { this.selectedSeats = seats; } })
            }
          }

          Text('结果排序')
            .fontSize(Tokens.F_CAPTION)
            .fontColor(Tokens.TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 16, bottom: 8 })
          Flex({ wrap: FlexWrap.Wrap }) {
            this.sortChip(DrawSortMode.DRAW_ORDER)
            this.sortChip(DrawSortMode.ASCENDING)
            this.sortChip(DrawSortMode.DESCENDING)
            this.sortChip(DrawSortMode.RANDOM)
          }
        }
        .width('100%')
        .padding(16)
        .backgroundColor(Tokens.CARD)
        .border({ width: 0.5, color: Tokens.CARD_EDGE })
        .borderRadius(Tokens.RADIUS_CARD)

        if (this.errorMsg.length > 0) {
          Text(this.errorMsg)
            .fontSize(Tokens.F_CAPTION)
            .fontColor(Tokens.INK_DANGER)
            .width('100%')
            .margin({ top: 12 })
        }

        Button('查看参与号码')
          .width('100%')
          .height(48)
          .margin({ top: 20 })
          .backgroundColor(Tokens.FILL_TEAL)
          .fontColor('#FFFFFF')
          .fontSize(Tokens.F_BODY)
          .borderRadius(Tokens.RADIUS_PILL)
          .onClick(() => {
            this.toPreview();
          })
      }
      .width('100%')
      .padding({ left: PageInsets.HORIZONTAL, right: PageInsets.HORIZONTAL, bottom: 24 })
    }
    .layoutWeight(1)
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
    .onDidScroll((offset: number) => {
      const next: number = offset <= 0 ? 0 : (offset >= 56 ? 1 : offset / 56);
      if (Math.abs(next - this.headerFade) > 0.03) {
        this.headerFade = next;
      }
    })
  }

  @Builder
  previewStep() {
    Column() {
      Scroll(this.scroller) {
        Column() {
          Text('共 ' + this.candidates.length + ' 个号码参与')
            .fontSize(Tokens.F_HEADING)
            .fontWeight(FontWeight.Medium)
            .fontColor(Tokens.TEXT_PRIMARY)
            .width('100%')

          Text('只从下面的号码中抽取。如需修改，请返回上一步。')
            .fontSize(Tokens.F_CAPTION)
            .fontColor(Tokens.TEXT_TERTIARY)
            .width('100%')
            .margin({ top: 4, bottom: 12 })

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.candidates, (entry: DrawEntry) => {
              Text(entry.label())
                .fontSize(Tokens.F_CAPTION)
                .fontColor(Tokens.TEXT_PRIMARY)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(Tokens.CONTROL)
                .borderRadius(Tokens.RADIUS_PILL)
                .margin({ right: 6, bottom: 6 })
            }, (entry: DrawEntry) => '' + entry.number)
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(Tokens.CARD)
        .border({ width: 0.5, color: Tokens.CARD_EDGE })
        .borderRadius(Tokens.RADIUS_CARD)
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .onDidScroll((offset: number) => {
        const next: number = offset <= 0 ? 0 : (offset >= 56 ? 1 : offset / 56);
        if (Math.abs(next - this.headerFade) > 0.03) {
          this.headerFade = next;
        }
      })

      GlassBar() {
        Button('返回')
          .layoutWeight(1)
          .height(48)
          .backgroundColor(Tokens.CONTROL)
          .border({ width: 0.5, color: Tokens.CARD_EDGE })
          .fontColor(Tokens.TEXT_PRIMARY)
          .borderRadius(Tokens.RADIUS_PILL)
          .onClick(() => {
            this.back();
          })
        Button('开始抽签')
          .layoutWeight(2)
          .height(48)
          .backgroundColor(Tokens.FILL_TEAL)
          .fontColor('#FFFFFF')
          .borderRadius(Tokens.RADIUS_PILL)
          .onClick(() => {
            this.startDraw();
          })
      }
    }
    .layoutWeight(1)
  }

  @Builder
  resultStep() {
    Column() {
      Scroll(this.scroller) {
        Column() {
          Column() {
            Text(this.title.trim() || '随机抽签').fontSize(24).fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
            Row({ space: 8 }) {
              Button('搜索 · 复制 · 全屏').onClick(() => { this.openPanel('result'); })
              Button(this.adjusting ? '完成调整' : '调整结果').onClick(() => { this.adjusting = !this.adjusting; })
            }.margin({ top: 8, bottom: 10 })
            Text('结果 ' + (this.result !== undefined ? this.result.entries.length : 0) + ' 个')
              .fontSize(Tokens.F_HEADING)
              .fontWeight(FontWeight.Medium)
              .fontColor(Tokens.TEXT_PRIMARY)
              .width('100%')

            Text('范围 ' + this.start + '–' + this.end + ' · ' + this.count + ' 个 · '
              + (this.dup ? '可重复' : '不重复') + ' · ' + drawSortLabel(this.sort))
              .fontSize(Tokens.F_CAPTION)
              .fontColor(Tokens.TEXT_TERTIARY)
              .width('100%')
              .margin({ top: 4, bottom: 10 })

            Row() {
              Text(this.proofStatus).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY).layoutWeight(1)
                .onClick(() => { if (this.proofStatus.indexOf('重试') >= 0) this.publishProof(); })
              if (this.receipt) {
                Button('分享核验链接').fontSize(Tokens.F_CAPTION).height(34)
                  .onClick(() => {
                    if (this.receipt) NativeShare.shareLink(this.receipt.url() + '?rev=' + (this.round?.events.length ?? 0), this.title.trim() || '随机抽签', this.proofStatus);
                  })
              }
            }.width('100%').margin({ bottom: 8 })
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.result !== undefined ? this.result.entries : [], (entry: DrawEntry, index: number) => {
                Column({ space: 4 }) {
                  Text('' + entry.number).fontSize((this.result?.entries.length ?? 0) <= 6 ? 34 : 23)
                    .fontWeight(FontWeight.Bold).fontColor(Tokens.TEXT_PRIMARY)
                  if (this.aliases.has(entry.number) || entry.name.length) {
                    Text(this.aliases.get(entry.number) || entry.name)
                      .fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY)
                  }
                  Text('剔除').visibility(this.adjusting ? Visibility.Visible : Visibility.None)
                    .fontSize(Tokens.F_CAPTION).fontColor(Tokens.INK_DANGER)
                    .padding(6).onClick(() => { this.removeAt(index); })
                }.width((this.result?.entries.length ?? 0) <= 6 ? '48%' : '31%')
                .margin({ right: '2%', bottom: 8 }).padding(8).borderRadius(14)
                .backgroundColor(Tokens.FILL_TEAL)
              }, (entry: DrawEntry, index: number) => '' + index + '_' + entry.number)
            }.width('100%')

            if (this.errorMsg.length > 0) {
              Text(this.errorMsg)
                .fontSize(Tokens.F_CAPTION)
                .fontColor(Tokens.INK_DANGER)
                .width('100%')
                .margin({ top: 8 })
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor(Tokens.CARD)
          .border({ width: 0.5, color: Tokens.CARD_EDGE })
          .borderRadius(Tokens.RADIUS_CARD)

          Text('排序')
            .fontSize(Tokens.F_CAPTION)
            .fontColor(Tokens.TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 16, bottom: 8 })
          Flex({ wrap: FlexWrap.Wrap }) {
            this.sortChip(DrawSortMode.DRAW_ORDER)
            this.sortChip(DrawSortMode.ASCENDING)
            this.sortChip(DrawSortMode.DESCENDING)
            this.sortChip(DrawSortMode.RANDOM)
          }
        }
        .width('100%')
        .padding({ left: PageInsets.HORIZONTAL, right: PageInsets.HORIZONTAL, bottom: 20 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .onDidScroll((offset: number) => {
        const next: number = offset <= 0 ? 0 : (offset >= 56 ? 1 : offset / 56);
        if (Math.abs(next - this.headerFade) > 0.03) {
          this.headerFade = next;
        }
      })

      GlassBar() {
        Button('重新抽一次')
          .layoutWeight(1)
          .height(48)
          .backgroundColor(Tokens.CONTROL)
          .border({ width: 0.5, color: Tokens.CARD_EDGE })
          .fontColor(Tokens.TEXT_PRIMARY)
          .borderRadius(Tokens.RADIUS_PILL)
          .onClick(() => {
            this.reroll();
          })
        Button('导出图片')
          .layoutWeight(1)
          .height(48)
          .backgroundColor(Tokens.FILL_TEAL)
          .fontColor('#FFFFFF')
          .borderRadius(Tokens.RADIUS_PILL)
          .onClick(() => {
            this.openExport();
          })
      }
    }
    .layoutWeight(1)
  }

  @State private headerFade: number = 0;

  build() {
    Stack() {
      PageHeader({
      progress: this.headerFade,
        title: '抽签 · ' + (this.step === DrawStep.CONFIG ? '配置'
          : (this.step === DrawStep.PREVIEW ? '参与号码' : '结果')),
        actionText: this.step === DrawStep.RESULT ? '调整参数' : '',
        scroller: this.scroller,
        onBack: () => {
          this.back();
        },
        onAction: () => {
          if (this.round) {
            this.round.events.push(new ProofEvent('reset'));
            this.round.publish(Services.api, () => Services.currentSid);
            this.round = undefined;
          }
          this.step = DrawStep.CONFIG;
          this.candidates = [];
          this.result = undefined;
        }
      }) {
        Column() {
          if (this.step === DrawStep.CONFIG) {
            Column() {
              this.configStep()
            }
            .width('100%')
            .layoutWeight(1)
            .transition(TransitionEffect.asymmetric(Motion.pageEnter(), Motion.pageExit()))
          } else if (this.step === DrawStep.PREVIEW) {
            Column() {
              this.previewStep()
            }
            .width('100%')
            .layoutWeight(1)
            .transition(TransitionEffect.asymmetric(Motion.pageEnter(), Motion.pageExit()))
          } else {
            Column() {
              this.resultStep()
            }
            .width('100%')
            .layoutWeight(1)
            .transition(TransitionEffect.asymmetric(Motion.pageEnter(), Motion.pageExit()))
          }
        }
        .width('100%')
        .height('100%')
        .padding({ top: 0 })
      }

      if (this.panel.length > 0) {
        DrawPanel({ options: this.panel, onClose: () => { this.panel = ''; } })
      }
    }
    .width('100%')
    .height('100%')
    .gesture(
      PanGesture({ direction: PanDirection.Horizontal, distance: 24 })
        .onActionEnd((event: GestureEvent) => {
          if (this.panel.length > 0) return;
          if (event.offsetX > 60) {
            this.back();
          } else if (event.offsetX < -60) {
            this.swipeNext();
          }
        })
    )
  }
}
