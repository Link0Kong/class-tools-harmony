import { Api } from '../../data/net/Api';
import { Blob, JsonBlob } from '../../data/sync/JsonBlob';

export interface JwRow { title: string; detail: string }
export interface JwBand { label: string; count: number }
export interface JwSection {
  id: string;
  title: string;
  note: string;
  state: string;
  summary: string;
  total: number | null;
  items: JwRow[];
  bars: JwBand[];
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
      if (fields !== undefined) items.push({ title: JsonBlob.asString(fields['title'], ''), detail: JsonBlob.asString(fields['detail'], '') });
    });
    const series = JsonBlob.asArray(value['bars']);
    series?.forEach((bar: Object) => {
      const fields = JsonBlob.asBlob(bar);
      if (fields !== undefined) bars.push({ label: JsonBlob.asString(fields['label'], ''), count: JsonBlob.asNumber(fields['count'], 0) });
    });
    const total: number = JsonBlob.asNumber(value['total'], -1);
    parts.push({ id: JsonBlob.asString(value['id'], ''), title: JsonBlob.asString(value['title'], ''),
      state: JsonBlob.asString(value['state'], ''), note: JsonBlob.asString(value['note'], ''),
      summary: JsonBlob.asString(value['summary'], ''), total: total >= 0 ? total : null, items: items, bars: bars });
  });
  return parts;
}

export async function jwCall(api: Api, name: string, key: string, value: string): Promise<Blob | undefined> {
  const args: Blob = {};
  args[key] = value;
  const reply = await api.post('rpc/' + name, JSON.stringify(args), '', true);
  return reply.ok ? JsonBlob.parse(reply.value) : undefined;
}
