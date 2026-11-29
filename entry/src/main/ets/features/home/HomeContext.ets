import { SessionInfo, SessionState, TodayState, TtPeriods, TtPlan } from '../../data/timetable/TimetableModels';
import { TimetableFocus } from '../../data/timetable/TimetableFocus';

export const HOME_WEATHER_INTERVAL: number = 15 * 60 * 1000;
export const HOME_CONTENT_PERIOD: number = 30 * 60 * 1000;
const WEATHER_FRESHNESS: number = 45 * 60 * 1000;
const CONTENT_LIFETIME: number = 2 * 60 * 60 * 1000;
const RECENT_WINDOW: number = 7 * 24 * 60 * 60 * 1000;
const DAY: number = 24 * 60 * 60 * 1000;
const CHINA_OFFSET: number = 8 * 60 * 60 * 1000;
const SEVERE: number[] = [301, 302, 303, 304, 307, 308, 310, 311, 312, 313, 315, 316, 317,
  318, 402, 403, 410, 507, 508, 514, 515];

export class HomeRegion {
  id: string;
  label: string;
  parent: string;

  constructor(id: string, label: string, parent: string = '') {
    this.id = id;
    this.label = label;
    this.parent = parent;
  }
}

export const HOME_DEFAULT_REGION: HomeRegion = new HomeRegion('minhou', '福州市闽侯县');

export class HomeAppearance {
  funContent: boolean = true;
  onlineContent: boolean = true;
  english: boolean = true;
  motion: boolean = true;
  regionId: string = HOME_DEFAULT_REGION.id;

  static read(raw: string): HomeAppearance {
    const value = new HomeAppearance();
    try {
      const saved = JSON.parse(raw) as HomeAppearance;
      value.funContent = saved.funContent !== false;
      value.onlineContent = saved.onlineContent !== false;
      value.english = saved.english !== false;
      value.motion = saved.motion !== false;
      if (typeof saved.regionId === 'string' && /^[0-9]{1,12}$/.test(saved.regionId)) value.regionId = saved.regionId;
    } catch (_) {}
    return value;
  }
}

export interface HomePhrase {
  id: string;
  text: string;
  translation?: string;
  sourceTitle?: string;
  sourceUrl?: string;
  cardSize?: string;
}

export interface HomePhraseBatch {
  generatedAt: string;
  expiresAt: string;
  card: HomeCardChannel;
}

export interface HomePhraseRefresh {
  sequence: number;
  batch?: HomePhraseBatch;
}

export interface HomeCardSections {
  phrase: boolean;
  date: boolean;
  greeting: boolean;
  weather: boolean;
  atmosphere: boolean;
}

export interface HomeCardItem {
  id: string;
  group: string;
  weight: number;
  text: string;
  size: string;
  caption?: string;
  credit?: string;
  url?: string;
}

export interface HomeCardChannel {
  source: string;
  revision: string;
  policyRevision: string;
  pollSeconds: number;
  recentHours: number;
  show: HomeCardSections;
  items: HomeCardItem[];
}


export interface HomeWeather {
  regionId: string;
  validTime: string;
  conditionCode: number;
  conditionText: string;
  temperatureC?: number | null;
  sunrise?: string;
  sunset?: string;
  cooling?: boolean;
  attributions?: string[];
}

export enum HomeAtmosphere {
  None, Rain, Sun, Night, PartlyCloudy, Cloud, Overcast, Fog, Snow, Storm, HeavyRain
}

export enum HomeTimetableState {
  Loading, Ready, Unconfigured, Failed
}

export class HomeCourseContext {
  status: string = '';
  topic: string = '';
  current?: SessionInfo;
  next?: SessionInfo;
  focus?: TimetableFocus;
  action: string = '';
  cached: boolean = false;

  get occurrence(): number {
    return (this.current ?? this.next)?.startAt ?? 0;
  }

  get urgent(): boolean {
    return ['ONGOING', 'BREAK', 'UPCOMING'].indexOf(this.topic) >= 0;
  }
}

export class HomePhraseContext {
  day: string;
  time: string;
  weather: string;
  regionId: string;
  importantWeather: boolean;
  course: HomeCourseContext;
  period: number;
  solar: string;
  classDay: boolean;

  constructor(now: number, regionId: string, weather: HomeWeather | undefined, course: HomeCourseContext) {
    const date = new Date(now);
    const hour = date.getHours();
    this.day = date.getFullYear() + '-' + (date.getMonth() + 1) + '-' + date.getDate();
    this.time = hour >= 5 && hour < 9 ? 'MORNING'
      : hour >= 9 && hour < 18 ? 'DAY' : hour >= 18 && hour < 23 ? 'DUSK' : 'NIGHT';
    this.weather = weather === undefined ? '' : HomeContextRules.weatherTopic(weather, now);
    this.regionId = regionId;
    this.importantWeather = weather !== undefined && SEVERE.indexOf(weather.conditionCode) >= 0;
    this.course = course;
    this.period = Math.floor(now / HOME_CONTENT_PERIOD);
    this.solar = weather && !this.importantWeather ? HomeContextRules.solarAt(weather, now) : '';
    this.classDay = !course.cached && !course.topic && course.next?.dayOffset === 0;
  }
}

export class HomeReading {
  phrase: HomePhrase;
  expiresAt: number;
  refresh: number;

  constructor(phrase: HomePhrase, expiresAt: number, refresh: number) {
    this.phrase = phrase;
    this.expiresAt = expiresAt;
    this.refresh = refresh;
  }
}

export class HomeContextRules {
  static credit(phrase: HomePhrase | undefined): string {
    return phrase?.sourceTitle ?? '';
  }

  static creditUrl(value: string | undefined): string {
    return typeof value === 'string' && value.length <= 1024 &&
      /^https:\/\/[a-z0-9.-]+(?::443)?\/[^\s\\]*$/i.test(value) ? value : '';
  }

  static batch(raw: string, now: number): HomePhraseBatch | undefined {
    try {
      const value = JSON.parse(raw) as HomePhraseBatch;
      const start = Date.parse(value.generatedAt);
      const end = Date.parse(value.expiresAt);
      if (!(start <= now && now < end && end - start <= CONTENT_LIFETIME)) return undefined;
      return value.card && HomeContextRules.validCard(value.card) ? value : undefined;
    } catch (_) {
      return undefined;
    }
  }

  private static validCard(card: HomeCardChannel): boolean {
    const rev = /^[0-9a-f]{64}$/;
    if (card.source !== 'server-batch-v2' || !rev.test(card.revision) || !rev.test(card.policyRevision) || !card.show ||
      ![card.show.phrase, card.show.date, card.show.greeting, card.show.weather, card.show.atmosphere]
        .every((show: boolean) => typeof show === 'boolean') ||
      !HomeContextRules.inRange(card.pollSeconds, 30, 900) || !HomeContextRules.inRange(card.recentHours, 1, 168) ||
      !Array.isArray(card.items) || card.items.length > 112) return false;
    return card.items.every((item: HomeCardItem) => !!item && /^card-[0-9a-f]{24}$/.test(item.id) &&
      typeof item.group === 'string' && item.group.length > 0 && item.group.length <= 32 &&
      HomeContextRules.inRange(item.weight, 1, 10) &&
      HomeContextRules.singleLine(item.text) && (item.caption === undefined || HomeContextRules.singleLine(item.caption)) &&
      (item.credit === undefined || HomeContextRules.singleLine(item.credit, 180)));
  }

  private static inRange(value: number, low: number, high: number): boolean {
    return Number.isInteger(value) && value >= low && value <= high;
  }

  static cardPhrase(item: HomeCardItem): HomePhrase {
    return { id: item.id, text: item.text,
      translation: item.caption, sourceTitle: item.credit, sourceUrl: item.url, cardSize: item.size };
  }

  static pickCard(card: HomeCardChannel, english: boolean, history: Map<string, number>, now: number,
    last: string, seed: number): HomeCardItem | undefined {
    if (!card.show.phrase) return undefined;
    const eligible = card.items.filter((item: HomeCardItem) => english || (item.group !== 'ENGLISH_SENTENCE' && item.group !== 'ENGLISH_QUOTE'));
    let pool = eligible.filter((item: HomeCardItem) => item.id !== last);
    if (!pool.length) pool = eligible;
    if (!pool.length) return undefined;
    const age = (item: HomeCardItem): number => {
      const stamp = history.get(item.id) ?? 0;
      return stamp <= now && now - stamp <= card.recentHours * 3600000 ? stamp : 0;
    };
    const oldest = Math.min(...pool.map((item: HomeCardItem) => age(item)));
    pool = pool.filter((item: HomeCardItem) => age(item) === oldest);
    const unique = new Map<string, HomeCardItem>();
    for (const item of pool) {
      if (!unique.has(item.id)) unique.set(item.id, item);
    }
    const candidates = Array.from(unique.values());
    return candidates[Math.abs(seed) % candidates.length];
  }

  private static singleLine(value: string | undefined, limit: number = 120): boolean {
    return typeof value === 'string' && !!value.trim() && value.length <= limit && !/[\x00-\x1f\x7f-\x9f]/.test(value);
  }

  static validWeather(value: HomeWeather | undefined, regionId: string, now: number): boolean {
    if (!value || value.regionId !== regionId || typeof value.validTime !== 'string') return false;
    const time = Date.parse(value.validTime);
    const temperature = value.temperatureC;
    return time > 0 && time <= now && now - time < WEATHER_FRESHNESS &&
      Number.isInteger(value.conditionCode) && value.conditionCode >= 100 && value.conditionCode < 999 &&
      typeof value.conditionText === 'string' && value.conditionText.trim().length > 0 &&
      (temperature === null || temperature === undefined || (Number.isFinite(temperature) && temperature >= -90 && temperature <= 65));
  }

  static weatherTopic(weather: HomeWeather, now: number): string {
    const code = weather.conditionCode;
    if (SEVERE.indexOf(code) >= 0) return '';
    if ([300, 305, 306, 309, 314, 399].indexOf(code) >= 0) return 'RAIN';
    if (code === 900 || (weather.temperatureC ?? 0) >= 35) return 'HEAT';
    if (weather.cooling === true) return 'COOLING';
    if (code >= 101 && code <= 104) return 'CLOUD';
    return code === 100 ? HomeContextRules.daylightTopic(weather, now) : '';
  }

  private static daylightTopic(weather: HomeWeather, now: number): string {
    const rise = Date.parse(weather.sunrise ?? '');
    const set = Date.parse(weather.sunset ?? '');
    const day = Math.floor((now + CHINA_OFFSET) / DAY);
    if (!(rise < set) || Math.floor((rise + CHINA_OFFSET) / DAY) !== day ||
      Math.floor((set + CHINA_OFFSET) / DAY) !== day) return '';
    return now >= rise && now < set ? 'CLEAR_DAY' : 'CLEAR_NIGHT';
  }

  static solarAt(weather: HomeWeather, now: number): string {
    if (!HomeContextRules.daylightTopic(weather, now)) return '';
    if (Math.abs(now - Date.parse(weather.sunrise ?? '')) < HOME_CONTENT_PERIOD) return 'SUNRISE';
    if (Math.abs(now - Date.parse(weather.sunset ?? '')) < HOME_CONTENT_PERIOD) return 'SUNSET';
    return '';
  }

  static atmosphere(weather: HomeWeather | undefined, context: HomePhraseContext, now: number): HomeAtmosphere {
    const code = weather?.conditionCode ?? 0;
    const daylight = weather ? HomeContextRules.daylightTopic(weather, now) : '';
    const night = daylight ? daylight === 'CLEAR_NIGHT' : context.time === 'DUSK' || context.time === 'NIGHT';
    if (code >= 302 && code <= 304) return HomeAtmosphere.Storm;
    if ((context.importantWeather && code >= 300 && code <= 318) || code === 351) return HomeAtmosphere.HeavyRain;
    if ((code >= 300 && code <= 318) || code === 350 || code === 399) return HomeAtmosphere.Rain;
    if ((code >= 400 && code <= 410) || code === 456 || code === 457 || code === 499) return HomeAtmosphere.Snow;
    if (code === 500 || code === 501 || code === 509 || code === 510 || code === 514 || code === 515) {
      return HomeAtmosphere.Fog;
    }
    if (context.importantWeather) return HomeAtmosphere.None;
    if (code === 104 || code === 154) return HomeAtmosphere.Overcast;
    if ((code >= 151 && code <= 153) || (code >= 101 && code <= 103 && night)) return HomeAtmosphere.Cloud;
    if (code >= 101 && code <= 103) return HomeAtmosphere.PartlyCloudy;
    if (code === 100 && !night) return HomeAtmosphere.Sun;
    return code === 150 || night ? HomeAtmosphere.Night : HomeAtmosphere.None;
  }

  static course(plan: TtPlan, state: HomeTimetableState, now: number): HomeCourseContext {
    const result = new HomeCourseContext();
    result.next = plan.next && plan.next.startAt > now ? plan.next : undefined;
    if (state === HomeTimetableState.Loading) {
      result.status = '正在读取课表';
      result.next = undefined;
      return result;
    }
    result.action = '打开课表';
    result.focus = new TimetableFocus(now);
    if (state === HomeTimetableState.Failed) {
      result.cached = plan.hasData;
      result.status = result.cached ? '课表待更新 · 缓存参考' : '课表读取失败';
      return result;
    }
    if (state === HomeTimetableState.Unconfigured || !plan.hasData) {
      result.status = '尚未配置课表';
      return result;
    }
    const current = plan.today.find((item: SessionInfo) => item.state === SessionState.ONGOING &&
      now >= item.startAt && now < item.endAt);
    result.current = current;
    const next = result.next;
    if (current) result.topic = 'ONGOING';
    else if (next && next.dayOffset === 0 && Math.ceil((next.startAt - now) / 60000) <= 10) {
      const previous = TtPeriods.endText(next.start - 1).split(':');
      const start = new Date(next.startAt);
      const lastBell = previous.length === 2
        ? new Date(start.getFullYear(), start.getMonth(), start.getDate(), Number(previous[0]), Number(previous[1])).getTime() : 0;
      result.topic = next.afterShortBreak && lastBell > 0 && now >= lastBell ? 'BREAK' : 'UPCOMING';
      result.status = result.topic === 'BREAK' ? '课间' : '即将上课';
    } else if (plan.todayState === TodayState.DONE) {
      result.topic = 'ENDED';
      result.status = '今日课程已结束';
    } else if (plan.todayState === TodayState.NONE && plan.week !== undefined) {
      result.topic = 'NO_CLASS';
      result.status = '今日无课';
    } else if (plan.week === undefined && plan.today.length === 0) {
      result.status = '学期尚未开始';
    }
    if (!current && next?.dayOffset === 1 && ['ENDED', 'NO_CLASS'].indexOf(result.topic) >= 0) {
      result.action = '查看明日课表';
      result.focus = new TimetableFocus(next.startAt);
    } else {
      const target = current ?? next;
      if (target) {
        result.action = '查看课程';
      result.focus = TimetableFocus.fromSession(target);
      }
    }
    return result;
  }
}
