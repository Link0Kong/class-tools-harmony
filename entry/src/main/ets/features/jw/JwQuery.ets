import { Api } from '../../data/net/Api';
import { Blob, JsonBlob } from '../../data/sync/JsonBlob';

export interface JwRow { title: string; detail: string; term: string; highlight: string; weekday: number }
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
  return objects(report, 'agenda').map((e: Blob): JwEvent => ({
    sectionId: field(e, 'sectionId'), title: field(e, 'title'), when: field(e, 'when'), detail: field(e, 'detail')
  }));
}

export function jwStatus(part: JwSection): string {
  const states: Record<string, string> = { 'ready':'已读完', 'empty':'暂无记录', 'partial':'部分已读',
    'official':'需校方查看', 'expired':'登录已失效', 'unavailable':'暂不可用' };
  return (states[part.state] ?? '状态未知') + (part.items.length ? ' · ' + part.items.length + ' 条' : '');
}

export function jwReason(reason: string): string {
  switch (reason) {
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
        term: field(fields, 'term'), highlight: field(fields, 'highlight'), weekday: JsonBlob.asNumber(fields['weekday'], 0) });
    });
    const series = JsonBlob.asArray(value['bars']);
    series?.forEach((bar: Object) => {
      const fields = JsonBlob.asBlob(bar);
      if (fields !== undefined) bars.push({ label: JsonBlob.asString(fields['label'], ''), count: JsonBlob.asNumber(fields['count'], 0) });
    });
    const total: number = JsonBlob.asNumber(value['total'], -1);
    parts.push({ id: JsonBlob.asString(value['id'], ''), title: JsonBlob.asString(value['title'], ''),
      state: JsonBlob.asString(value['state'], ''), note: JsonBlob.asString(value['note'], ''),
      summary: JsonBlob.asString(value['summary'], ''), total: total >= 0 ? total : null, items: items, bars: bars, views: readViews(value) });
  });
  return parts;
}

export async function jwCall(api: Api, name: string, key: string, value: string): Promise<Blob | undefined> {
  const args: Blob = {};
  args[key] = value;
  const reply = await api.post('rpc/' + name, JSON.stringify(args), '', true);
  return reply.ok ? JsonBlob.parse(reply.value) : undefined;
}
