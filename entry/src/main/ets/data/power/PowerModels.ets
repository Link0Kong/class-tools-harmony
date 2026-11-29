/** 宿舍目录项；`rv` = roomverify（如 `4-23A---305`，同时也是 `power.id`）。 */
export class RoomInfo {
  rv: string = '';
  label: string = '';
  building: string = '';
  room: string = '';

  constructor(rv: string, label: string, building: string, room: string) {
    this.rv = rv;
    this.label = label;
    this.building = building;
    this.room = room;
  }
}

/** 17 间宿舍目录（房号为虚构示例，仅用于演示；楼栋枚举与各端一致）。 */
export class PowerRooms {
  static readonly ROOMS: RoomInfo[] = [
    new RoomInfo('1-13---301', '13号楼301', '13号楼', '301'),
    new RoomInfo('1-13---302', '13号楼302', '13号楼', '302'),
    new RoomInfo('1-16---303', '16号楼303', '16号楼', '303'),
    new RoomInfo('1-16---304', '16号楼304', '16号楼', '304'),
    new RoomInfo('4-23A---305', '23号楼A座305', '23号楼A座', '305'),
    new RoomInfo('4-23A---306', '23号楼A座306', '23号楼A座', '306'),
    new RoomInfo('4-23A---307', '23号楼A座307', '23号楼A座', '307'),
    new RoomInfo('4-23A---308', '23号楼A座308', '23号楼A座', '308'),
    new RoomInfo('4-23A---309', '23号楼A座309', '23号楼A座', '309'),
    new RoomInfo('4-23A---310', '23号楼A座310', '23号楼A座', '310'),
    new RoomInfo('4-23A---311', '23号楼A座311', '23号楼A座', '311'),
    new RoomInfo('4-23A---312', '23号楼A座312', '23号楼A座', '312'),
    new RoomInfo('4-23A---313', '23号楼A座313', '23号楼A座', '313'),
    new RoomInfo('4-23B---314', '23号楼B座314', '23号楼B座', '314'),
    new RoomInfo('4-23B---315', '23号楼B座315', '23号楼B座', '315'),
    new RoomInfo('4-23B---316', '23号楼B座316', '23号楼B座', '316'),
    new RoomInfo('4-23B---317', '23号楼B座317', '23号楼B座', '317')
  ];

  static readonly BUILDINGS: string[] = ['13号楼', '16号楼', '23号楼A座', '23号楼B座'];

  /** 网关日更楼栋（隐藏 24h 区间，默认 7 天）。 */
  static readonly SLOW_BUILDINGS: string[] = ['13号楼', '16号楼'];

  static catOf(rv: string): RoomInfo | undefined {
    const key: string = rv.trim();
    for (let i = 0; i < PowerRooms.ROOMS.length; i++) {
      if (PowerRooms.ROOMS[i].rv === key) {
        return PowerRooms.ROOMS[i];
      }
    }
    return undefined;
  }

  /** 非法/未知 roomverify → ""（页面按未选择处理）。 */
  static normalizeSel(value: string): string {
    const rv: string = value.trim();
    return PowerRooms.catOf(rv) !== undefined ? rv : '';
  }

  static labelOf(rv: string): string {
    const info: RoomInfo | undefined = PowerRooms.catOf(rv);
    return info !== undefined ? info.label : '';
  }

  static buildingOf(rv: string): string {
    const info: RoomInfo | undefined = PowerRooms.catOf(rv);
    return info !== undefined ? info.building : '';
  }

  static roomsOfBuilding(building: string): RoomInfo[] {
    const out: RoomInfo[] = [];
    for (let i = 0; i < PowerRooms.ROOMS.length; i++) {
      if (PowerRooms.ROOMS[i].building === building.trim()) {
        out.push(PowerRooms.ROOMS[i]);
      }
    }
    return out;
  }

  static rvOf(building: string, room: string): string {
    const rooms: RoomInfo[] = PowerRooms.roomsOfBuilding(building);
    for (let i = 0; i < rooms.length; i++) {
      if (rooms[i].room === room.trim()) {
        return rooms[i].rv;
      }
    }
    return '';
  }

  static isSlowBuilding(building: string): boolean {
    return PowerRooms.SLOW_BUILDINGS.indexOf(building.trim()) >= 0;
  }
}

/** 云端 `power` 当前值行（quantity 非法 → q=0，`hasValue=false`）。 */
export class PowerRow {
  id: string = '';
  label: string = '';
  building: string = '';
  room: string = '';
  q: number = 0;
  hasValue: boolean = false;
  unit: string = '度';
  low: boolean = false;
  updatedAt: string = '';
}

/** 一个采样点：q=剩余电量，t=epoch ms。 */
export class PowerPoint {
  q: number = 0;
  t: number = 0;
}

const HOUR_MS: number = 60 * 60 * 1000;

/** 一次充值/上调：t=采样时间，reset=充值后余额，delta=本次充值量（度）。 */
export class PowerRecharge {
  t: number = 0;
  reset: number = 0;
  delta: number = 0;
}

export enum PowerRangeKey {
  H24 = '24h',
  D7 = '7d',
  D30 = '30d'
}

export class PowerRange {
  key: string = '';
  label: string = '';
  windowMs: number = 0;
  title: string = '';
  dropLabel: string = '';

  constructor(key: string, label: string, windowMs: number, title: string, dropLabel: string) {
    this.key = key;
    this.label = label;
    this.windowMs = windowMs;
    this.title = title;
    this.dropLabel = dropLabel;
  }

  static readonly H24: PowerRange = new PowerRange(PowerRangeKey.H24, '24h', 24 * 60 * 60 * 1000,
    '近 24h 趋势', '近 24h 下降');
  static readonly D7: PowerRange = new PowerRange(PowerRangeKey.D7, '7天', 7 * 24 * 60 * 60 * 1000,
    '近 7 天趋势', '近 7 天下降');
  static readonly D30: PowerRange = new PowerRange(PowerRangeKey.D30, '30天', 30 * 24 * 60 * 60 * 1000,
    '近 30 天趋势', '近 30 天下降');

  static readonly ALL: PowerRange[] = [PowerRange.H24, PowerRange.D7, PowerRange.D30];

  static fromKey(key: string): PowerRange {
    for (let i = 0; i < PowerRange.ALL.length; i++) {
      if (PowerRange.ALL[i].key === key) {
        return PowerRange.ALL[i];
      }
    }
    return PowerRange.H24;
  }
}

/** 区间统计（deriveRange 结果）。 */
export class RangeStats {
  n: number = 0;
  start: number = 0;
  end: number = 0;
  drop: number = 0;
  hours: number = 0;
  perDay: number = 0;
  valid: boolean = false;
  hasStart: boolean = false;
}

/** 同期比较结果（自然周期：较昨日/上周/上月同期）。 */
export class PowerCompare {
  valid: boolean = false;
  currentDrop: number = 0;
  previousDrop: number = 0;
  deltaPct: number = 0;
  /** 比较基准名词（今日/本周/本月），用于「今日 2.98 度 · 较昨日同期 +7%」。 */
  basis: string = '';
  label: string = '';
  previousText: string = '';
}

/** 同期比较的一段窗口（[start, end]，epoch ms）。 */
export class PowerWindow {
  start: number = 0;
  end: number = 0;

  constructor(start: number, end: number) {
    this.start = start;
    this.end = end;
  }
}

/** 用电速度估算（跳过充值上升与异常扣减）。 */
export class PowerEstimate {
  valid: boolean = false;
  ratePerDay: number = 0;
  deductCount: number = 0;
  deductDeg: number = 0;
}

/** 慢频楼栋估算（30 天分段）。 */
export class SlowEstimate {
  valid: boolean = false;
  perDay: number = 0;
  ref: boolean = false;
  segments: number = 0;
}

/** 电费纯计算（与网页 deriveRange 同口径的简化版）。 */
export class PowerStats {
  static round2(v: number): number {
    return Number.isFinite(v) ? Math.round(v * 100) / 100 : 0;
  }

  static fmtQ(q: number, hasValue: boolean): string {
    if (!hasValue) {
      return '—';
    }
    return q.toFixed(2);
  }

  /** 主数值：整数部分大、两位小数。 */
  static fmtMain(q: number, hasValue: boolean): string {
    if (!hasValue) {
      return '—';
    }
    return q.toFixed(2);
  }

  static fmtDrop(v: number, valid: boolean): string {
    return valid ? v.toFixed(2) : '—';
  }

  static fmtRate(v: number, valid: boolean): string {
    return valid ? v.toFixed(1) : '—';
  }

  /**
   * 区间统计：以窗口起点前最后一个采样为基线，窗口内最后一个采样为终点。
   * 样本不足（<2 或时间跨度 0）时 valid=false。
   */
  static deriveRange(points: PowerPoint[], range: PowerRange, nowMillis: number): RangeStats {
    const stats: RangeStats = new RangeStats();
    const cutoff: number = nowMillis - range.windowMs;
    let baselineIndex: number = -1;
    for (let i = 0; i < points.length; i++) {
      if (points[i].t <= cutoff) {
        baselineIndex = i;
      } else {
        break;
      }
    }
    const inWindow: PowerPoint[] = [];
    for (let i = 0; i < points.length; i++) {
      if (points[i].t > cutoff && points[i].t <= nowMillis) {
        inWindow.push(points[i]);
      }
    }
    stats.n = inWindow.length;
    if (inWindow.length === 0) {
      return stats;
    }
    const startPoint: PowerPoint | undefined = baselineIndex >= 0 ? points[baselineIndex]
      : (inWindow.length > 1 ? inWindow[0] : undefined);
    if (startPoint === undefined) {
      return stats;
    }
    const endPoint: PowerPoint = inWindow[inWindow.length - 1];
    stats.start = startPoint.q;
    stats.end = endPoint.q;
    stats.hasStart = true;
    // 只累计真实下降段（充值跳升不计入用电），与网页 deriveRange 同口径
    let dropSum: number = 0;
    let prevQ: number = startPoint.q;
    const series: PowerPoint[] = [];
    series.push(startPoint);
    for (let i = 0; i < inWindow.length; i++) {
      series.push(inWindow[i]);
    }
    for (let i = 1; i < series.length; i++) {
      const current: number = series[i].q;
      if (current < prevQ) {
        dropSum += prevQ - current;
      }
      prevQ = current;
    }
    stats.drop = PowerStats.round2(dropSum);
    stats.hours = (endPoint.t - startPoint.t) / (60 * 60 * 1000);
    stats.valid = inWindow.length >= 2 && stats.hours > 0;
    stats.perDay = stats.valid ? PowerStats.round2(stats.drop / stats.hours * 24) : 0;
    return stats;
  }

  /** 趋势绘制用降采样（最多 maxPoints 个点，保留首尾）。 */
  static downsample(points: PowerPoint[], maxPoints: number): PowerPoint[] {
    if (points.length <= maxPoints || maxPoints < 3) {
      return points;
    }
    const out: PowerPoint[] = [];
    const step: number = (points.length - 1) / (maxPoints - 1);
    for (let i = 0; i < maxPoints; i++) {
      out.push(points[Math.round(i * step)]);
    }
    return out;
  }

  /** 区间内采样点（含窗口起点前的基线点，便于画连续线）。 */
  static windowPoints(points: PowerPoint[], range: PowerRange, nowMillis: number): PowerPoint[] {
    const cutoff: number = nowMillis - range.windowMs;
    let baselineIndex: number = -1;
    for (let i = 0; i < points.length; i++) {
      if (points[i].t <= cutoff) {
        baselineIndex = i;
      } else {
        break;
      }
    }
    const out: PowerPoint[] = [];
    if (baselineIndex >= 0) {
      out.push(points[baselineIndex]);
    }
    for (let i = 0; i < points.length; i++) {
      if (points[i].t > cutoff && points[i].t <= nowMillis) {
        out.push(points[i]);
      }
    }
    return out;
  }

  /** 上升事件（充值/上调）：q 比前一点高 minDelta 以上。 */
  static recharges(points: PowerPoint[], minDelta: number = 0.05): PowerPoint[] {
    const out: PowerPoint[] = [];
    for (let i = 1; i < points.length; i++) {
      if (points[i].q - points[i - 1].q > minDelta) {
        out.push(points[i]);
      }
    }
    return out;
  }

  /** 清洗采样：只留合法 {q,t}（q 有限且 t>0）并按时间升序（不插值、不改采样）。 */
  static cleanPoints(points: PowerPoint[]): PowerPoint[] {
    const out: PowerPoint[] = [];
    for (let i = 0; i < points.length; i++) {
      if (Number.isFinite(points[i].q) && points[i].t > 0) {
        out.push(points[i]);
      }
    }
    out.sort((a: PowerPoint, b: PowerPoint) => a.t - b.t);
    return out;
  }

  /**
   * 最近一次充值/上调（跨区间）：清洗并按时间升序后扫描相邻上升（Δq > 0.05），
   * 取最后一次；reset=充值后余额，delta=本次充值量（度）。
   *
   * 调用方必须传入 30d 全量历史（云端历史只保留 30 天），因此结果不随所选 24h/7d/30d 变化。
   * 与 deriveRange 的区间内统计不同，本函数不裁剪窗口。
   */
  static lastRecharge(points: PowerPoint[]): PowerRecharge | undefined {
    const sorted: PowerPoint[] = PowerStats.cleanPoints(points);
    let last: PowerRecharge | undefined = undefined;
    for (let i = 1; i < sorted.length; i++) {
      const diff: number = sorted[i].q - sorted[i - 1].q;
      if (Number.isFinite(diff) && diff > 0.05) {
        const recharge: PowerRecharge = new PowerRecharge();
        recharge.t = sorted[i].t;
        recharge.reset = sorted[i].q;
        recharge.delta = PowerStats.round2(diff);
        last = recharge;
      }
    }
    return last;
  }

  /** 任意窗口统计：[startMs, endMs] 内只累计下降段（基线取窗口前最后一点）。 */
  static deriveWindow(points: PowerPoint[], startMs: number, endMs: number): RangeStats {
    const stats: RangeStats = new RangeStats();
    let baseline: PowerPoint | undefined = undefined;
    for (let i = 0; i < points.length; i++) {
      if (points[i].t <= startMs) {
        baseline = points[i];
      } else {
        break;
      }
    }
    const inWindow: PowerPoint[] = [];
    for (let i = 0; i < points.length; i++) {
      if (points[i].t > startMs && points[i].t <= endMs) {
        inWindow.push(points[i]);
      }
    }
    stats.n = inWindow.length;
    if (inWindow.length === 0) {
      return stats;
    }
    const startPoint: PowerPoint | undefined = baseline !== undefined ? baseline
      : (inWindow.length > 1 ? inWindow[0] : undefined);
    if (startPoint === undefined) {
      return stats;
    }
    const endPoint: PowerPoint = inWindow[inWindow.length - 1];
    stats.start = startPoint.q;
    stats.end = endPoint.q;
    stats.hasStart = true;
    let dropSum: number = 0;
    let prevQ: number = startPoint.q;
    for (let i = 0; i < inWindow.length; i++) {
      const q: number = inWindow[i].q;
      if (q < prevQ) {
        dropSum += prevQ - q;
      }
      prevQ = q;
    }
    stats.drop = PowerStats.round2(dropSum);
    stats.hours = (endPoint.t - startPoint.t) / (60 * 60 * 1000);
    stats.valid = inWindow.length >= 2 && stats.hours > 0;
    stats.perDay = stats.valid ? PowerStats.round2(stats.drop / stats.hours * 24) : 0;
    return stats;
  }

  /** 比较所需最短窗口：24h 2h、7d 12h、30d 48h（窗口太短不硬比）。 */
  static compareMinSpanMs(rangeKey: string): number {
    if (rangeKey === PowerRangeKey.H24) {
      return 2 * HOUR_MS;
    }
    if (rangeKey === PowerRangeKey.D7) {
      return 12 * HOUR_MS;
    }
    return 48 * HOUR_MS;
  }

  /**
   * 采样断档容忍 = max(1h, 3 × 中位采样间隔)，中位数取该档整个取数窗口（与网页 cmpGapTol 同口径）。
   * 慢频房日更（中位 24h）→ gapTol 72h，日更点不会被误判为断采；实时房 30min → 1.5h。
   */
  static compareGapTol(points: PowerPoint[]): number {
    const gaps: number[] = [];
    for (let i = 1; i < points.length; i++) {
      const gap: number = points[i].t - points[i - 1].t;
      if (gap > 0) {
        gaps.push(gap);
      }
    }
    if (gaps.length === 0) {
      return HOUR_MS;
    }
    gaps.sort((a: number, b: number) => a - b);
    return Math.max(HOUR_MS, 3 * gaps[Math.floor(gaps.length / 2)]);
  }

  /** 窗口内采样（闭区间，与网页 cmpWindowPts 同口径）。 */
  static windowSamples(points: PowerPoint[], startMs: number, endMs: number): PowerPoint[] {
    const out: PowerPoint[] = [];
    for (let i = 0; i < points.length; i++) {
      if (points[i].t >= startMs && points[i].t <= endMs) {
        out.push(points[i]);
      }
    }
    return out;
  }

  /**
   * 窗口有效性（替代旧版「窗口内首末点跨度 ≥35%」的覆盖判定，旧判定不看起点，断采 12h 仍会硬比）：
   * 窗口长度 ≥ 下限、≥2 个采样、首点贴窗口起点、末点贴窗口终点、中间没有超过 gapTol 的断档。
   */
  static compareWindowOk(samples: PowerPoint[], startMs: number, endMs: number,
    rangeKey: string, gapTol: number): boolean {
    if (samples.length < 2) {
      return false;
    }
    if (endMs - startMs < PowerStats.compareMinSpanMs(rangeKey)) {
      return false;
    }
    if (samples[0].t - startMs > gapTol) {
      return false;
    }
    if (endMs - samples[samples.length - 1].t > gapTol) {
      return false;
    }
    for (let i = 1; i < samples.length; i++) {
      if (samples[i].t - samples[i - 1].t > gapTol) {
        return false;
      }
    }
    return true;
  }

  /** 徽标基准段：`今日 2.98 度`（今日/本周/本月 + 本期用电）。 */
  static compareBasisText(compare: PowerCompare): string {
    const basis: string = compare.basis.length > 0 ? compare.basis : '本期';
    return basis + ' ' + PowerStats.fmtDrop(compare.currentDrop, compare.valid) + ' 度';
  }

  /** 徽标涨跌段：`+7.2%`（1 位小数，正数带 +）。 */
  static comparePercentText(compare: PowerCompare): string {
    return (compare.deltaPct >= 0 ? '+' : '') + compare.deltaPct.toFixed(1) + '%';
  }

  /** 完整徽标文案：`今日 2.98 度 · 较昨日同期 +7.2%`；不可比时「同期数据不足」。 */
  static compareBadgeText(compare: PowerCompare): string {
    if (!compare.valid) {
      return '同期数据不足';
    }
    const label: string = compare.label.length > 0 ? compare.label : '较同期';
    return PowerStats.compareBasisText(compare) + ' · ' + label + ' '
      + PowerStats.comparePercentText(compare);
  }

  /**
   * 自然月位移，保留日号与时刻；目标月没有该日号时钳到月末
   * （与网页 shiftMonth 同口径：12-31 → 11-30，3-31 → 2-28）。
   */
  static shiftMonth(ms: number, delta: number): number {
    const d: Date = new Date(ms);
    const day: number = d.getDate();
    d.setDate(1);
    d.setMonth(d.getMonth() + delta);
    const daysInMonth: number = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate();
    d.setDate(Math.min(day, daysInMonth));
    return d.getTime();
  }

  /**
   * 同期比较窗口（与网页 naturalWindows 同口径）：[0]=本期，[1]=上一周期。
   * 30d 的上一周期终点按自然月位移并钳到月末，避免用「上月 1 日 + 本月已过时长」
   * 在 12/31、3/31 等日期把窗口越到本月。
   */
  static compareWindows(range: PowerRange, nowMillis: number): PowerWindow[] {
    const now: Date = new Date(nowMillis);
    let currentStart: number = 0;
    let previousStart: number = 0;
    let previousEnd: number = 0;
    if (range.key === PowerRangeKey.H24) {
      currentStart = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 0, 0, 0).getTime();
      previousStart = currentStart - 24 * HOUR_MS;
      previousEnd = previousStart + (nowMillis - currentStart);
    } else if (range.key === PowerRangeKey.D7) {
      const dayIdx: number = (now.getDay() + 6) % 7;
      currentStart = new Date(now.getFullYear(), now.getMonth(), now.getDate() - dayIdx, 0, 0, 0).getTime();
      previousStart = currentStart - 7 * 24 * HOUR_MS;
      previousEnd = previousStart + (nowMillis - currentStart);
    } else {
      currentStart = new Date(now.getFullYear(), now.getMonth(), 1, 0, 0, 0).getTime();
      previousStart = new Date(now.getFullYear(), now.getMonth() - 1, 1, 0, 0, 0).getTime();
      previousEnd = PowerStats.shiftMonth(nowMillis, -1);
    }
    const out: PowerWindow[] = [];
    out.push(new PowerWindow(currentStart, nowMillis));
    out.push(new PowerWindow(previousStart, previousEnd));
    return out;
  }

  /**
   * 自然周期同期比较（较昨日/上周/上月同期）。
   * 有效性守卫见规格 v2：最短窗口、两侧 ≥2 采样、gapTol 断档（起点/终点/中间）、本期 ≥0.05 度 / 上期 ≥0.10 度；
   * 任一不满足即 valid=false（不硬凑），展示层再给「同期数据不足」。
   */
  static compare(points: PowerPoint[], range: PowerRange, nowMillis: number): PowerCompare {
    const result: PowerCompare = new PowerCompare();
    if (range.key === PowerRangeKey.H24) {
      result.basis = '今日';
      result.label = '较昨日同期';
    } else if (range.key === PowerRangeKey.D7) {
      result.basis = '本周';
      result.label = '较上周同期';
    } else {
      result.basis = '本月';
      result.label = '较上月同期';
    }
    const windows: PowerWindow[] = PowerStats.compareWindows(range, nowMillis);
    const currentStart: number = windows[0].start;
    const currentEnd: number = windows[0].end;
    const previousStart: number = windows[1].start;
    const previousEnd: number = windows[1].end;
    if (currentEnd - currentStart <= 0) {
      return result;
    }
    const gapTol: number = PowerStats.compareGapTol(points);
    const currentSamples: PowerPoint[] = PowerStats.windowSamples(points, currentStart, currentEnd);
    const previousSamples: PowerPoint[] = PowerStats.windowSamples(points, previousStart, previousEnd);
    if (!PowerStats.compareWindowOk(currentSamples, currentStart, currentEnd, range.key, gapTol)
      || !PowerStats.compareWindowOk(previousSamples, previousStart, previousEnd, range.key, gapTol)) {
      return result;
    }
    const current: RangeStats = PowerStats.deriveWindow(points, currentStart, currentEnd);
    const previous: RangeStats = PowerStats.deriveWindow(points, previousStart, previousEnd);
    if (!current.valid || !previous.valid || current.drop < 0.05 || previous.drop < 0.10) {
      return result;
    }
    result.valid = true;
    result.currentDrop = current.drop;
    result.previousDrop = previous.drop;
    result.previousText = previous.drop.toFixed(2) + ' 度';
    if (previous.drop > 0.001) {
      result.deltaPct = PowerStats.round2((current.drop - previous.drop) / previous.drop * 100);
    }
    return result;
  }

  /** 触摸命中最近采样点（xRatio 0..1 → 索引；无点返回 -1）。 */
  static cursorIndex(view: PowerPoint[], xRatio: number): number {
    if (view.length === 0) {
      return -1;
    }
    if (view.length === 1) {
      return 0;
    }
    const t0: number = view[0].t;
    const t1: number = view[view.length - 1].t;
    const target: number = t0 + Math.max(0, Math.min(1, xRatio)) * (t1 - t0);
    let best: number = 0;
    let bestDiff: number = Math.abs(view[0].t - target);
    for (let i = 1; i < view.length; i++) {
      const diff: number = Math.abs(view[i].t - target);
      if (diff < bestDiff) {
        bestDiff = diff;
        best = i;
      }
    }
    return best;
  }

  /** 慢频估算：只取真实下降段（|Δq|>0.05 且间隔 ≥6h），剔除异常大跌，按段折算日均。 */
  static slowEstimate(points: PowerPoint[]): SlowEstimate {
    const estimate: SlowEstimate = new SlowEstimate();
    // 先压成「真实变化点」（网关会重复上报同一读数）
    const changes: PowerPoint[] = [];
    for (let i = 0; i < points.length; i++) {
      if (changes.length === 0 || Math.abs(points[i].q - changes[changes.length - 1].q) > 0.001) {
        changes.push(points[i]);
      }
    }
    const drops: number[] = [];
    for (let i = 1; i < changes.length; i++) {
      const gapH: number = (changes[i].t - changes[i - 1].t) / (60 * 60 * 1000);
      const drop: number = changes[i - 1].q - changes[i].q;
      if (gapH >= 6 && drop > 0.05) {
        drops.push(drop);
      }
    }
    if (drops.length === 0) {
      return estimate;
    }
    const sorted: number[] = drops.slice(0).sort((a: number, b: number) => a - b);
    const median: number = sorted[Math.floor(sorted.length / 2)];
    const threshold: number = Math.max(5, 4 * median);
    let sumDrop: number = 0;
    let sumHours: number = 0;
    let segments: number = 0;
    for (let i = 1; i < changes.length; i++) {
      const gapH: number = (changes[i].t - changes[i - 1].t) / (60 * 60 * 1000);
      const drop: number = changes[i - 1].q - changes[i].q;
      if (gapH >= 6 && drop > 0.05 && drop <= threshold) {
        sumDrop += drop;
        sumHours += gapH;
        segments += 1;
      }
    }
    if (segments === 0 || sumHours <= 0) {
      return estimate;
    }
    estimate.valid = true;
    estimate.segments = segments;
    estimate.perDay = PowerStats.round2(sumDrop / sumHours * 24);
    estimate.ref = segments === 1;
    return estimate;
  }

  /** 估算日耗：相邻采样间隔 ≥1h、下降 >0.05 且不超过异常阈值；异常大跌幅计入 deduct。 */
  static estimate(points: PowerPoint[]): PowerEstimate {
    const result: PowerEstimate = new PowerEstimate();
    const changes: PowerPoint[] = [];
    for (let i = 0; i < points.length; i++) {
      if (changes.length === 0 || Math.abs(points[i].q - changes[changes.length - 1].q) > 0.001) {
        changes.push(points[i]);
      }
    }
    const drops: number[] = [];
    for (let i = 1; i < changes.length; i++) {
      const gapH: number = (changes[i].t - changes[i - 1].t) / (60 * 60 * 1000);
      const drop: number = changes[i - 1].q - changes[i].q;
      if (gapH >= 1 && drop > 0.05) {
        drops.push(drop);
      }
    }
    if (drops.length === 0) {
      return result;
    }
    const sorted: number[] = drops.slice(0).sort((a: number, b: number) => a - b);
    const median: number = sorted[Math.floor((sorted.length - 1) / 2)];
    const threshold: number = Math.max(5, 4 * median);
    let sumDrop: number = 0;
    let sumHours: number = 0;
    for (let i = 1; i < changes.length; i++) {
      const gapH: number = (changes[i].t - changes[i - 1].t) / (60 * 60 * 1000);
      const drop: number = changes[i - 1].q - changes[i].q;
      if (gapH < 1 || drop <= 0.05) {
        continue;
      }
      if (drop > threshold) {
        result.deductCount += 1;
        result.deductDeg = PowerStats.round2(result.deductDeg + drop);
        continue;
      }
      sumDrop += drop;
      sumHours += gapH;
    }
    if (sumHours > 0) {
      result.valid = true;
      result.ratePerDay = PowerStats.round2(Math.max(0.05, sumDrop / sumHours * 24));
    }
    return result;
  }

  /** 估算可用天数（电量 / 日耗；无效返回 0）。 */
  static daysLeft(q: number, ratePerDay: number): number {
    if (ratePerDay <= 0 || q <= 0) {
      return 0;
    }
    return Math.floor(q / ratePerDay * 10) / 10;
  }

  /** 低电阈值选项（与网页一致）。 */
  static readonly LOW_OPTIONS: number[] = [10, 20, 30, 40, 50, 60, 80, 100];

  static defaultLow(): number {
    return 30;
  }

  static normalizeLow(value: number): number {
    for (let i = 0; i < PowerStats.LOW_OPTIONS.length; i++) {
      if (PowerStats.LOW_OPTIONS[i] === Math.round(value)) {
        return Math.round(value);
      }
    }
    return PowerStats.defaultLow();
  }
}
