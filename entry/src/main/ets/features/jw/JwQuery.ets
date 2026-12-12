import { Api } from '../../data/net/Api';
import { Blob, JsonBlob } from '../../data/sync/JsonBlob';

export interface JwRow { title: string; detail: string; term: string; highlight: string; weekday: number; fields: JwMetric[]; weeks: number[] }
export interface JwBand { label: string; count: number }
export interface JwMetric { label: string; value: string }
export interface JwPoint { label: string; value: number }
export interface JwChart { title: string; unit: string; max: number; points: JwPoint[] }
export interface JwView { term: string; metrics: JwMetric[]; charts: JwChart[] }
export interface JwEvent { sectionId: string; title: string; when: string; detail: string }
export interface JwSection {
  id: string;
  title: string;
  note: string;
  state: string;
  summary: string;
  total: number | null;
  items: JwRow[];
  bars: JwBand[];
  views: JwView[];
  events: JwEvent[];
  readAt: string;
  stale: boolean;
  reason: string;
}

function objects(value: Blob, key: string): Blob[] {
  const result: Blob[] = [];
  JsonBlob.asArray(value[key])?.forEach((item: Object) => {
    const obj = JsonBlob.asBlob(item);
    if (obj !== undefined) result.push(obj);
  });
  return result;
}

function field(value: Blob, key: string): string { return JsonBlob.asString(value[key], ''); }

function readViews(value: Blob): JwView[] {
  return objects(value, 'views').map((v: Blob): JwView => ({
    term: field(v, 'term'),
    metrics: objects(v, 'metrics').map((m: Blob): JwMetric => ({ label: field(m, 'label'), value: field(m, 'value') })),
    charts: objects(v, 'charts').map((c: Blob): JwChart => ({
      title: field(c, 'title'), unit: field(c, 'unit'), max: Math.max(1, JsonBlob.asNumber(c['max'], 1)),
      points: objects(c, 'points').map((p: Blob): JwPoint => ({ label: field(p, 'label'), value: JsonBlob.asNumber(p['value'], 0) }))
    }))
  }));
}

export function readAgenda(reply: Blob): JwEvent[] {
  const report = JsonBlob.asBlob(reply['result']);
  if (report === undefined) return [];
  return readEvents(report, 'agenda');
}

function readEvents(report: Blob, key: string): JwEvent[] {
  return objects(report, key).map((e: Blob): JwEvent => ({
    sectionId: field(e, 'sectionId'), title: field(e, 'title'), when: field(e, 'when'), detail: field(e, 'detail')
  }));
}

export function jwStatus(part: JwSection): string {
  const states: Record<string, string> = { 'ready':'已读完', 'empty':'暂无记录', 'partial':'部分已读',
    'official':'暂时无法识别', 'expired':'登录已失效', 'unavailable':'暂不可用' };
  const stamp = schoolTime(part.readAt).slice(5);
  return (part.stale ? '刷新失败，保留上次结果' : (states[part.state] ?? '状态未知')) +
    (part.items.length ? ' · ' + part.items.length + ' 条' : '') + (stamp ? ' · ' + stamp : '');
}

export function jwReason(reason: string): string {
  switch (reason) {
    case 'scope': return '请选择栏目或检查日期和节次';
    case 'worker': return '按需查询服务暂不可用，请稍后重试';
    case 'auth': return '请重新验证班级身份';
    case 'pwd':
    case 'login': return '学校登录失败，请检查教务密码';
    case 'verification': return '学校要求人工验证，请到学校系统完成验证';
    case 'agent_offline': return '校园网代理离线，请稍后重试';
    case 'busy': return '本账号已有查询正在处理';
    case 'expired': return '查询已过期，请重新查询';
    case 'rate': return '每小时最多查询三次，请稍后再试';
    default: return '无法完成教务查询，请稍后重试';
  }
}

export function readSections(reply: Blob): JwSection[] {
  const report = JsonBlob.asBlob(reply['result']);
  if (report === undefined || JsonBlob.asNumber(report['version'], 0) !== 1) return [];
  const rows = JsonBlob.asArray(report['sections']);
  if (rows === undefined) return [];
  const parts: JwSection[] = [];
  rows.forEach((row: Object) => {
    const value = JsonBlob.asBlob(row);
    if (value === undefined) return;
    const items: JwRow[] = [];
    const bars: JwBand[] = [];
    const source = JsonBlob.asArray(value['items']);
    if (source === undefined) return;
    source.forEach((item: Object) => {
      const fields = JsonBlob.asBlob(item);
      if (fields !== undefined) items.push({ title: field(fields, 'title'), detail: field(fields, 'detail'),
        fields: objects(fields, 'fields').map((f: Blob): JwMetric => ({ label: field(f, 'label'), value: field(f, 'value') })),
        weeks: (JsonBlob.asArray(fields['weeks']) ?? []).map((w: Object) => JsonBlob.asNumber(w, 0)).filter((w: number) => w > 0),
        term: field(fields, 'term'), highlight: field(fields, 'highlight'), weekday: JsonBlob.asNumber(fields['weekday'], 0) });
    });
    const series = JsonBlob.asArray(value['bars']);
    series?.forEach((bar: Object) => {
      const fields = JsonBlob.asBlob(bar);
      if (fields !== undefined) bars.push({ label: JsonBlob.asString(fields['label'], ''), count: JsonBlob.asNumber(fields['count'], 0) });
    });
    const total: number = JsonBlob.asNumber(value['total'], -1);
    const state = field(value, 'state');
    const valid = state === 'empty' || ((state === 'ready' || state === 'partial') && items.length > 0);
    const events = JsonBlob.asArray(value['events']) === undefined ? readAgenda(reply) : readEvents(value, 'events');
    parts.push({ stale: false, reason: field(value, 'reason'),
      readAt: valid ? (field(value, 'readAt') || field(report, 'fetchedAt')) : '',
      events: valid && state !== 'empty' ? events.filter((e: JwEvent) => e.sectionId === field(value, 'id')) : [],
      id: JsonBlob.asString(value['id'], ''), title: JsonBlob.asString(value['title'], ''),
      state: JsonBlob.asString(value['state'], ''), note: JsonBlob.asString(value['note'], ''),
      summary: JsonBlob.asString(value['summary'], ''), total: total >= 0 ? total : null, items: items, bars: bars, views: readViews(value) });
  });
  return parts;
}

export async function jwCall(api: Api, name: string, key: string, value: string, scope?: JwScope): Promise<Blob | undefined> {
  const args: Blob = {};
  args[key] = value;
  if (scope !== undefined) {
    args['p_sections'] = scope.ids;
    if (scope.ids.includes('rooms')) {
      args['p_day'] = scope.date;
      args['p_first'] = scope.first;
      args['p_last'] = scope.last;
    }
  }
  const reply = await api.post('rpc/' + name, JSON.stringify(args), '', true);
  return reply.ok ? JsonBlob.parse(reply.value) : undefined;
}

export interface JwScope { ids: string[]; date: string; first: number; last: number }
export interface JwChoice { id: string; title: string }
const fixed: JwChoice[] = [
  { id: 'grades', title: '课程成绩' }, { id: 'exams', title: '考试安排' }, { id: 'timetable', title: '个人课表' },
  { id: 'enroll', title: '选课轮次' }, { id: 'notices', title: '教务公告' }, { id: 'plan', title: '培养方案' },
  { id: 'delayed', title: '缓考记录' }, { id: 'social', title: '社会考试' }
];

function extra(id: string): boolean {
  return id !== 'rooms' && id !== 'other' && !fixed.some((c: JwChoice) => c.id === id);
}

export function jwChoices(parts: JwSection[]): JwChoice[] {
  const all = fixed.slice();
  parts.forEach((p: JwSection) => { if (extra(p.id)) all.push({ id: p.id, title: p.title }); });
  all.push({ id: 'other', title: '学校开放的其他栏目' });
  return all;
}

export function schoolTime(iso: string): string {
  const ms = Date.parse(iso);
  return Number.isFinite(ms) ? new Date(ms + 28800000).toISOString().slice(0, 16).replace('T', ' ') : '';
}

export function validRoom(scope: JwScope): boolean {
  return /^20[0-9]{2}-[0-9]{2}-[0-9]{2}$/.test(scope.date) && schoolTime(scope.date+'T00:00:00Z').slice(0, 10) === scope.date &&
    scope.first >= 1 && scope.last >= scope.first && scope.last <= 24;
}

function targeted(id: string, scope?: JwScope): boolean {
  if (scope === undefined) return id !== 'rooms';
  return scope.ids.includes(id) || (scope.ids.includes('other') && extra(id));
}

export function mergeJw(previous: JwSection[], next: JwSection[], scope?: JwScope): JwSection[] {
  const parts = new Map<string, JwSection>();
  previous.forEach((p: JwSection) => {
    const hit = targeted(p.id, scope);
    if (p.id === 'rooms' || (hit && p.id === 'other')) return;
    if (hit && p.readAt.length > 0) {
      const stale: JwSection = { id:p.id, title:p.title, state:p.state, items:p.items, bars:p.bars, views:p.views,
        summary:p.summary, total:p.total, note:p.note, readAt:p.readAt, events:p.events, reason:p.reason, stale:true };
      parts.set(p.id, stale);
    } else parts.set(p.id, p);
  });
  next.forEach((p: JwSection) => {
    if (!targeted(p.id, scope)) return;
    const old = parts.get(p.id);
    if (p.readAt.length === 0 && old && old.readAt.length > 0 && p.reason !== 'not_offered') return;
    parts.set(p.id, p);
  });
  return Array.from(parts.values());
}

export function mergedAgenda(parts: JwSection[], now: string): JwEvent[] {
  const agenda: JwEvent[] = [];
  parts.forEach((p: JwSection) => {
    p.events.forEach((e: JwEvent) => {
      if (e.when >= now.slice(0, e.when.length)) {
        agenda.push({ sectionId:p.id, title:e.title, when:e.when, detail:(p.stale ? '未更新 · ' : '') + e.detail });
      }
    });
  });
  return agenda.sort((a: JwEvent, b: JwEvent) => a.when.localeCompare(b.when) || a.title.localeCompare(b.title)).slice(0, 8);
}
