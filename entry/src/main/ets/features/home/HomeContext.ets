import { SessionInfo, SessionState, TodayState, TtPeriods, TtPlan } from '../../data/timetable/TimetableModels';
import { TimetableFocus } from '../../data/timetable/TimetableFocus';

export const HOME_WEATHER_INTERVAL: number = 15 * 60 * 1000;
export const HOME_CONTENT_PERIOD: number = 30 * 60 * 1000;
const PHRASE_KINDS: string[] = ['ENGLISH_SENTENCE', 'ENGLISH_QUOTE', 'POETRY', 'FUN', 'INTERACTION', 'NEWS'];
const WEATHER_FRESHNESS: number = 45 * 60 * 1000;
const CONTENT_LIFETIME: number = 72 * 60 * 60 * 1000;
const RECENT_WINDOW: number = 7 * 24 * 60 * 60 * 1000;
const DAY: number = 24 * 60 * 60 * 1000;
const CHINA_OFFSET: number = 8 * 60 * 60 * 1000;
const COURSE_TOPICS: string[] = ['UPCOMING', 'BREAK', 'ONGOING', 'ENDED', 'NO_CLASS'];
const WEATHER_TOPICS: string[] = ['CLEAR_DAY', 'CLEAR_NIGHT', 'CLOUD', 'RAIN', 'HEAT', 'COOLING'];
const WEATHER_CHANGES: string[] = ['RAIN', 'HEAT', 'COOLING'];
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
  tone: string = 'GENTLE';
  regionId: string = HOME_DEFAULT_REGION.id;

  static read(raw: string): HomeAppearance {
    const value = new HomeAppearance();
    try {
      const saved = JSON.parse(raw) as HomeAppearance;
      value.funContent = saved.funContent !== false;
      value.onlineContent = saved.onlineContent !== false;
      value.english = saved.english !== false;
      value.motion = saved.motion !== false;
      if (['SIMPLE', 'GENTLE', 'PLAYFUL'].indexOf(saved.tone) >= 0) value.tone = saved.tone;
      if (typeof saved.regionId === 'string' && /^[0-9]{1,12}$/.test(saved.regionId)) value.regionId = saved.regionId;
    } catch (_) {}
    return value;
  }
}

export interface HomePhrase {
  id: string;
  text: string;
  topic: string;
  tone: string;
  translation?: string;
  sourceTitle?: string;
  sourceUrl?: string;
  kind?: string;
  contexts?: string[];
  generated?: boolean;
  cardSize?: string;
}

export interface HomePhraseBatch {
  generatedAt: string;
  expiresAt: string;
  entries: HomePhrase[];
  englishTypography?: string;
  rotation?: HomePhraseRotation;
  card?: HomeCardChannel;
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
  requires: string[];
  avoids: string[];
  score: number;
  tone: string;
  size: string;
  caption?: string;
  credit?: string;
  url?: string;
}

export interface HomeCardChannel {
  revision: string;
  policyRevision: string;
  pollSeconds: number;
  recentHours: number;
  contextSlack: number;
  toneWeight: number;
  show: HomeCardSections;
  items: HomeCardItem[];
}

export interface HomePhraseRotation {
  revision: string;
  entries: HomePhrase[];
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
  day: string;
  time: string;
  weather: string;
  regionId: string;
  course: string;
  occurrence: number;
  expiresAt: number;
  openedAt: number;
  period: number;
  solar: string;
  classDay: boolean;
  refresh: number;
  channelRevision: string;

  constructor(phrase: HomePhrase, context: HomePhraseContext, expiresAt: number, openedAt: number = 0,
    refresh: number = 0, channelRevision: string = '') {
    this.phrase = phrase;
    this.day = context.day;
    this.time = context.time;
    this.weather = context.weather;
    this.regionId = context.regionId;
    this.course = context.course.topic;
    this.occurrence = context.course.occurrence;
    this.expiresAt = expiresAt;
    this.openedAt = openedAt;
    this.period = context.period;
    this.solar = context.solar;
    this.classDay = context.classDay;
    this.refresh = refresh;
    this.channelRevision = channelRevision;
  }
}

export class HomeContextRules {
  static online(phrase: HomePhrase): boolean {
    return phrase.topic === 'EVERYDAY' || phrase.topic === 'STUDY';
  }

  static validSource(value: string | undefined): boolean {
    return typeof value === 'string' && value.length <= 1024 &&
      /^https:\/\/(?:[a-z0-9-]+\.)*(?:cas\.cn|nlc\.cn)(?::443)?\/[^\s\\]+$|^https:\/\/lsc\.cornell\.edu(?::443)?\/[^\s\\]+$/.test(value);
  }

  static credit(phrase: HomePhrase | undefined): string {
    if (!phrase || phrase.generated) return '';
    return phrase.sourceTitle ?? (phrase.id.startsWith('local-') ? '班级工具站' : '');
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
      if (value.card) return HomeContextRules.validCard(value.card) ? value : undefined;
      if (!Array.isArray(value.entries) || value.entries.length > 12) return undefined;
      const ids = new Set<string>();
      for (const entry of value.entries) {
        if (!entry || !HomeContextRules.online(entry) || !/^ai-[a-f0-9]{24}$/.test(entry.id) ||
          typeof entry.text !== 'string' || entry.text.trim() !== entry.text ||
          entry.text.length < 8 || entry.text.length > 46 || /[\x00-\x1f\x7f]/.test(entry.text) ||
          ['SIMPLE', 'GENTLE', 'PLAYFUL'].indexOf(entry.tone) < 0 || entry.translation !== undefined ||
          typeof entry.sourceTitle !== 'string' || !entry.sourceTitle.trim() ||
          !HomeContextRules.validSource(entry.sourceUrl) || ids.has(entry.id)) return undefined;
        ids.add(entry.id);
      }
      if (!HomeContextRules.validRotation(value.rotation)) value.rotation = undefined;
      return value.entries.length || value.rotation ? value : undefined;
    } catch (_) {
      return undefined;
    }
  }

  private static validCard(card: HomeCardChannel): boolean {
    const rev = /^[0-9a-f]{64}$/;
    if (!rev.test(card.revision) || !rev.test(card.policyRevision) || !card.show ||
      ![card.show.phrase, card.show.date, card.show.greeting, card.show.weather, card.show.atmosphere]
        .every((show: boolean) => typeof show === 'boolean') ||
      !HomeContextRules.inRange(card.pollSeconds, 30, 900) || !HomeContextRules.inRange(card.recentHours, 1, 168) ||
      !HomeContextRules.inRange(card.contextSlack, 0, 10) || !HomeContextRules.inRange(card.toneWeight, 0, 5) ||
      !Array.isArray(card.items) || card.items.length > 112) return false;
    return card.items.every((item: HomeCardItem) => !!item && /^card-[0-9a-f]{24}$/.test(item.id) &&
      typeof item.group === 'string' && item.group.length > 0 && item.group.length <= 32 &&
      HomeContextRules.inRange(item.weight, 1, 10) && HomeContextRules.inRange(item.score, 0, 100) &&
      Array.isArray(item.requires) && item.requires.length <= 10 && Array.isArray(item.avoids) && item.avoids.length <= 32 &&
      HomeContextRules.singleLine(item.text) && (item.caption === undefined || HomeContextRules.singleLine(item.caption)) &&
      (item.credit === undefined || HomeContextRules.singleLine(item.credit, 180)));
  }

  private static inRange(value: number, low: number, high: number): boolean {
    return Number.isInteger(value) && value >= low && value <= high;
  }

  static cardFacts(context: HomePhraseContext, prefs: HomeAppearance): Set<string> {
    const facts = new Set<string>(['time:' + context.time, 'tone:' + prefs.tone]);
    if (context.weather) facts.add('weather:' + context.weather);
    if (context.course.topic) facts.add('course:' + context.course.topic);
    if (context.solar) facts.add('solar:' + context.solar);
    if (context.classDay) facts.add('day:CLASS_DAY');
    if (context.importantWeather) facts.add('alert:weather');
    if (context.course.urgent) facts.add('alert:course');
    if (prefs.english) facts.add('pref:english');
    return facts;
  }

  static cardAllows(item: HomeCardItem, facts: Set<string>): boolean {
    return item.requires.every((fact: string) => facts.has(fact)) &&
      !item.avoids.some((fact: string) => facts.has(fact));
  }

  static cardPhrase(item: HomeCardItem): HomePhrase {
    return { id: item.id, text: item.text, topic: 'GENERAL', tone: 'GENTLE',
      translation: item.caption, sourceTitle: item.credit, sourceUrl: item.url, cardSize: item.size };
  }

  static pickCard(card: HomeCardChannel, facts: Set<string>, history: Map<string, number>, now: number,
    last: string, seed: number): HomeCardItem | undefined {
    if (!card.show.phrase) return undefined;
    const eligible = card.items.filter((item: HomeCardItem) => HomeContextRules.cardAllows(item, facts));
    let pool = eligible.filter((item: HomeCardItem) => item.id !== last);
    if (!pool.length) pool = eligible;
    if (!pool.length) return undefined;
    const age = (item: HomeCardItem): number => {
      const stamp = history.get(item.id) ?? 0;
      return stamp <= now && now - stamp <= card.recentHours * 3600000 ? stamp : 0;
    };
    const oldest = Math.min(...pool.map((item: HomeCardItem) => age(item)));
    pool = pool.filter((item: HomeCardItem) => age(item) === oldest);
    const score = (item: HomeCardItem): number => item.score + (facts.has(item.tone) ? card.toneWeight : 0);
    const threshold = Math.max(...pool.map((item: HomeCardItem) => score(item))) - card.contextSlack;
    pool = pool.filter((item: HomeCardItem) => score(item) >= threshold);
    const previous = eligible.filter((item: HomeCardItem) => item.id === last).map((item: HomeCardItem) => item.group);
    const diverse = pool.filter((item: HomeCardItem) => previous.indexOf(item.group) < 0);
    if (diverse.length) pool = diverse;
    const groups = new Map<string, HomeCardItem[]>();
    for (const item of pool) {
      const group = groups.get(item.group) ?? [];
      if (!group.some((entry: HomeCardItem) => entry.id === item.id)) group.push(item);
      groups.set(item.group, group);
    }
    let total = 0;
    groups.forEach((group: HomeCardItem[]) => { total += group[0].weight; });
    let ticket = Math.abs(seed) % total;
    for (const group of groups.values()) {
      ticket -= group[0].weight;
      if (ticket < 0) return group[Math.abs(Math.imul(seed, 16777619)) % group.length];
    }
    return undefined;
  }

  private static validRotation(rotation: HomePhraseRotation | undefined): boolean {
    if (!rotation || !/^[a-f0-9]{64}$/.test(rotation.revision) ||
      !Array.isArray(rotation.entries) || rotation.entries.length > 112) return false;
    const ids = new Set<string>();
    for (const entry of rotation.entries) {
      if (!entry || !/^(?:local-[a-z0-9_-]+|(?:ai|manual|news)-[a-f0-9]{24})$/.test(entry.id) || ids.has(entry.id) ||
        !HomeContextRules.singleLine(entry.text) || ['SIMPLE', 'GENTLE', 'PLAYFUL'].indexOf(entry.tone) < 0 ||
        (['MORNING', 'DAY', 'DUSK', 'NIGHT', 'ENGLISH', 'GENERAL'].indexOf(entry.topic) < 0 &&
          WEATHER_TOPICS.indexOf(entry.topic) < 0 && COURSE_TOPICS.indexOf(entry.topic) < 0 &&
          !HomeContextRules.online(entry)) ||
        (entry.topic === 'ENGLISH' && !HomeContextRules.singleLine(entry.translation)) ||
        (entry.kind !== undefined && PHRASE_KINDS.indexOf(entry.kind) < 0) ||
        (entry.contexts !== undefined && (!Array.isArray(entry.contexts) ||
          entry.contexts.some((scene: string) => ['SUNRISE', 'SUNSET', 'CLASS_DAY'].indexOf(scene) < 0))) ||
        (['ENGLISH_QUOTE', 'POETRY', 'NEWS'].indexOf(entry.kind ?? '') >= 0 && !entry.sourceTitle?.trim()) ||
        (HomeContextRules.online(entry) && (typeof entry.sourceTitle !== 'string' || !entry.sourceTitle.trim() ||
          !HomeContextRules.validSource(entry.sourceUrl)))) return false;
      ids.add(entry.id);
    }
    return true;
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

  private static allows(phrase: HomePhrase, context: HomePhraseContext, prefs: HomeAppearance): boolean {
    if (!prefs.funContent || (phrase.tone !== prefs.tone &&
      ['POETRY', 'ENGLISH_QUOTE', 'NEWS'].indexOf(phrase.kind ?? '') < 0)) return false;
    if (phrase.contexts?.length && (context.importantWeather || (phrase.contexts.indexOf(context.solar) < 0 &&
      !(context.classDay && phrase.contexts.indexOf('CLASS_DAY') >= 0)))) return false;
    if (phrase.kind === 'NEWS') return prefs.onlineContent && !context.course.urgent && !context.importantWeather;
    if (phrase.topic === 'ENGLISH') return prefs.english && !context.course.urgent && !context.importantWeather;
    if (HomeContextRules.online(phrase)) return prefs.onlineContent && !context.course.urgent && !context.importantWeather;
    if (WEATHER_TOPICS.indexOf(phrase.topic) >= 0) return !context.importantWeather && phrase.topic === context.weather;
    if (COURSE_TOPICS.indexOf(phrase.topic) >= 0) return phrase.topic === context.course.topic;
    return phrase.topic === context.time || phrase.topic === 'GENERAL';
  }

  static keep(reading: HomeReading, context: HomePhraseContext, prefs: HomeAppearance, now: number): boolean {
    const phrase = reading.phrase;
    if (!HomeContextRules.allows(phrase, context, prefs)) return false;
    if (HomeContextRules.online(phrase) && !(reading.expiresAt > now && HomeContextRules.validSource(phrase.sourceUrl))) return false;
    if (WEATHER_TOPICS.indexOf(phrase.topic) >= 0 && reading.regionId !== context.regionId) return false;
    if (COURSE_TOPICS.indexOf(phrase.topic) >= 0 && reading.occurrence !== context.course.occurrence) return false;
    return reading.period === context.period && reading.solar === context.solar && reading.classDay === context.classDay &&
      reading.day === context.day && reading.time === context.time &&
      (!context.course.urgent || (reading.course === context.course.topic && reading.occurrence === context.course.occurrence)) &&
      (WEATHER_CHANGES.indexOf(context.weather) < 0 || (reading.weather === context.weather && reading.regionId === context.regionId));
  }

  static pick(pool: HomePhrase[], context: HomePhraseContext, prefs: HomeAppearance,
    seen: Map<string, number>, now: number, seed: number, excluding: string = '', manual: boolean = false): HomePhrase | undefined {
    const eligible = pool.filter((phrase: HomePhrase) => HomeContextRules.allows(phrase, context, prefs));
    const alternatives = eligible.filter((phrase: HomePhrase) => phrase.id !== excluding);
    let candidates = alternatives.length > 0 ? alternatives : eligible;
    const priority = context.course.urgent ? context.course.topic
      : !manual && WEATHER_CHANGES.indexOf(context.weather) >= 0 ? context.weather : '';
    const prioritized = candidates.filter((phrase: HomePhrase) => priority ? phrase.topic === priority
      : (phrase.contexts?.indexOf(context.solar) ?? -1) >= 0);
    const byKind = candidates.some((phrase: HomePhrase) => phrase.kind !== undefined);
    if (prioritized.length > 0) candidates = prioritized;
    else if (byKind) {
      const kind = PHRASE_KINDS[context.period % PHRASE_KINDS.length];
      const matching = candidates.filter((phrase: HomePhrase) => phrase.kind === kind);
      if (matching.length) candidates = matching;
      const contextual = candidates.filter((phrase: HomePhrase) =>
        phrase.topic === context.course.topic || phrase.topic === context.weather || phrase.topic === context.time ||
        (context.classDay && (phrase.contexts?.indexOf('CLASS_DAY') ?? -1) >= 0));
      if (contextual.length) candidates = contextual;
    }
    if (!candidates.length) return undefined;
    const stamp = (phrase: HomePhrase): number => {
      const time = seen.get(phrase.id) ?? 0;
      return time <= now && now - time < RECENT_WINDOW ? time : 0;
    };
    const unseen = candidates.filter((phrase: HomePhrase) => stamp(phrase) === 0);
    if (unseen.length) candidates = unseen;
    const english = candidates.filter((phrase: HomePhrase) => phrase.topic === 'ENGLISH');
    const other = candidates.filter((phrase: HomePhrase) => phrase.topic !== 'ENGLISH');
    if (!byKind) {
      if (seed % 4 === 0 && english.length) candidates = english;
      else if (other.length) candidates = other;
    }
    if (!unseen.length) {
      const oldest = Math.min(...candidates.map((phrase: HomePhrase) => stamp(phrase)));
      candidates = candidates.filter((phrase: HomePhrase) => stamp(phrase) === oldest);
    }
    return candidates[Math.abs(seed) % candidates.length];
  }
}

