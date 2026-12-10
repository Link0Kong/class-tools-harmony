import { Blob } from '../sync/JsonBlob';
import { DiagCheck, DiagStatus, ServiceHealthRow } from './DiagModels';
import { util } from '@kit.ArkTS';

/** 上报节流（同指纹 10 分钟一次）。 */
export class DiagThrottle {
  static readonly WINDOW_MS: number = 10 * 60 * 1000;

  static canReport(lastAt: number, nowMillis: number): boolean {
    if (lastAt <= 0) {
      return true;
    }
    return nowMillis < lastAt || nowMillis - lastAt >= DiagThrottle.WINDOW_MS;
  }

  /** 指纹：kind + 异常检查项 id（排序去重）。 */
  static fingerprint(checks: DiagCheck[]): string {
    const ids: string[] = [];
    for (let i = 0; i < checks.length; i++) {
      const check: DiagCheck = checks[i];
      if (check.status === DiagStatus.WARN || check.status === DiagStatus.FAIL) {
        ids.push(check.id + ':' + check.status);
      }
    }
    ids.sort();
    const unique: string[] = [];
    for (let i = 0; i < ids.length; i++) {
      if (unique.indexOf(ids[i]) < 0) {
        unique.push(ids[i]);
      }
    }
    const text: string = unique.join('+');
    let hash: number = 5381;
    for (let i = 0; i < text.length; i++) hash = ((hash << 5) + hash + text.charCodeAt(i)) >>> 0;
    return 'harmony-' + hash.toString(36);
  }
}

/** `client_diag` 上报行（脱敏：只含检查 id/值/状态，不含账号、路径、URL）。 */
export class DiagReport {
  /** 把服务健康行转为可上报检查项（只保留注意/异常）。 */
  static fromHealth(rows: ServiceHealthRow[]): DiagCheck[] {
    const out: DiagCheck[] = [];
    for (let i = 0; i < rows.length; i++) {
      const row: ServiceHealthRow = rows[i];
      const status: DiagStatus = row.displayStatus();
      if (status !== DiagStatus.WARN && status !== DiagStatus.FAIL) {
        continue;
      }
      const check: DiagCheck = new DiagCheck();
      check.id = 'svc:' + row.id;
      check.label = row.name;
      check.status = status;
      check.value = row.detail;
      check.hint = row.meta;
      out.push(check);
    }
    return out;
  }

  /** 汇总本机检查 + 服务健康，生成本次上报行。 */
  static buildAll(checks: DiagCheck[], healthRows: ServiceHealthRow[], nowMillis: number,
    version: string = ''): Blob | undefined {
    const merged: DiagCheck[] = checks.concat(DiagReport.fromHealth(healthRows));
    return DiagReport.build(merged, nowMillis, version);
  }

  static build(checks: DiagCheck[], nowMillis: number, version: string = ''): Blob | undefined {
    const anomalies: DiagCheck[] = [];
    for (let i = 0; i < checks.length; i++) {
      if (checks[i].shouldReport() && /^(svc:)?[a-z0-9_-]{1,40}$/i.test(checks[i].id)) {
        anomalies.push(checks[i]);
      }
    }
    if (anomalies.length === 0) {
      return undefined;
    }
    const level: string = anomalies.some((check: DiagCheck) => check.status === DiagStatus.FAIL)
      ? 'error' : 'warn';
    anomalies.sort((a: DiagCheck, b: DiagCheck): number =>
      Number(b.status === DiagStatus.FAIL) - Number(a.status === DiagStatus.FAIL));
    const selected: DiagCheck[] = anomalies.slice(0, 3);
    const ids: string[] = selected.map((check: DiagCheck): string => check.id);
    const fingerprint: string = DiagThrottle.fingerprint(selected);
    const row: Blob = {};
    row['id'] = 'harmony_' + util.generateRandomUUID(true);
    row['platform'] = 'harmony';
    row['app_ver'] = /^[\d.]+(?: \(\d+\))?$/.test(version) ? version.slice(0, 40) : '';
    row['kind'] = 'manual';
    row['level'] = level;
    row['ts'] = nowMillis;
    row['message'] = '诊断异常 · ' + ids.join('、');
    row['fingerprint'] = fingerprint;
    const detail: Blob = {};
    detail['check'] = ids[0];
    detail['code'] = ids[0];
    row['detail'] = detail;
    return row;
  }
}
