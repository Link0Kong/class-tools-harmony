import { AppGlobal } from '../../app/AppGlobal';
import { HomeContextRepository } from '../../data/home/HomeContextRepository';
import { HomeDigest } from '../../features/home/HomeDigest';
import { HOME_DEFAULT_REGION, HomeAppearance, HomeAtmosphere, HomeCardChannel, HomeCardItem, HomeContextRules, HomeCourseContext, HomePhrase,
  HomePhraseBatch, HomePhraseContext, HomeReading, HomeRegion, HomeWeather } from '../../features/home/HomeContext';
import { HOME_LOCAL_PHRASES } from '../../features/home/HomePhrases';
import { HomeAtmosphereIcon, homeAtmosphereFeedback } from './HomeAtmosphereIcon';
import { Tokens } from '../theme/Tokens';

@Component
export struct HomeContextCard {
  @Prop @Watch('changeAccount') account: string = '';
  @Prop name: string = '';
  @Prop @Watch('update') now: number = Date.now();
  @Prop @Watch('update') openedAt: number = 0;
  @Prop @Watch('update') refresh: number = 0;
  @Prop @Watch('update') appearance: HomeAppearance = new HomeAppearance();
  @Prop @Watch('update') region: HomeRegion = HOME_DEFAULT_REGION;
  @Prop @Watch('update') weather: HomeWeather | undefined = undefined;
  @Prop @Watch('update') course: HomeCourseContext = new HomeCourseContext();
  @Prop @Watch('update') batch: HomePhraseBatch | undefined = undefined;
  @Prop @Watch('update') contentReady: boolean = true;
  @Prop @Watch('update') active: boolean = true;

  @State private reading: HomeReading | undefined = undefined;
  @State private response: HomeAtmosphere = HomeAtmosphere.None;
  private history: Map<string, number> = new Map();
  private shown: boolean = false;
  private lastRecorded: string = '';
  private lastPicked: string = '';
  private revision: number = 0;
  private ready: boolean = false;
  private feedbackTimer: number = -1;

  aboutToAppear(): void {
    this.changeAccount();
  }

  aboutToDisappear(): void {
    this.revision += 1;
    this.clearFeedback();
    this.shown = false;
  }

  private async changeAccount(): Promise<void> {
    const revision = ++this.revision;
    const sid = this.account;
    this.ready = false;
    this.reading = undefined;
    this.history = new Map();
    this.lastRecorded = '';
    this.lastPicked = '';
    this.clearFeedback();
    const history = await HomeContextRepository.readHistory(sid, this.now);
    if (revision !== this.revision || sid !== this.account) return;
    this.history = history;
    this.ready = true;
    this.update();
  }

  private facts(): HomeWeather | undefined {
    return HomeContextRules.validWeather(this.weather, this.region.id, this.now) ? this.weather : undefined;
  }

  private context(): HomePhraseContext {
    return new HomePhraseContext(this.now, this.region.id, this.facts(), this.course);
  }

  private scene(): HomeAtmosphere {
    return this.appearance.funContent && this.channel()?.show.atmosphere !== false
      ? HomeContextRules.atmosphere(this.facts(), this.context(), this.now) : HomeAtmosphere.None;
  }

  private seed(context: HomePhraseContext): number {
    let seed = this.refresh + Math.floor(this.openedAt % 2147483647) + context.period;
    for (let i = 0; i < this.account.length; i++) seed = Math.imul(31, seed) + this.account.charCodeAt(i);
    return seed;
  }

  private fallback(): HomePhrase | undefined {
    const context = this.context();
    const fallback = HomeAppearance.read(JSON.stringify(this.appearance));
    fallback.english = false;
    fallback.onlineContent = false;
    return HomeContextRules.pick(this.validBatch()?.rotation?.entries ?? HOME_LOCAL_PHRASES, context, fallback,
      this.history, this.now, this.seed(context));
  }

  private validBatch(): HomePhraseBatch | undefined {
    return this.appearance.onlineContent && this.batch && Date.parse(this.batch.expiresAt) > this.now
      ? this.batch : undefined;
  }

  private channel(): HomeCardChannel | undefined {
    return this.validBatch()?.card;
  }

  private keep(current: HomeReading, context: HomePhraseContext): boolean {
    const card = this.channel();
    if (card) {
      const facts = HomeContextRules.cardFacts(context, this.appearance);
      return card.show.phrase && current.channelRevision === card.revision &&
        current.time === context.time && current.weather === context.weather && current.solar === context.solar &&
        current.classDay === context.classDay && current.course === context.course.topic &&
        (!context.course.urgent || current.occurrence === context.course.occurrence) &&
        card.items.some((item: HomeCardItem) => item.id === current.phrase.id && HomeContextRules.cardAllows(item, facts));
    }
    const rotation = this.validBatch()?.rotation;
    if (rotation || !HomeContextRules.online(current.phrase)) {
      const phrase = (rotation?.entries ?? HOME_LOCAL_PHRASES).find((entry: HomePhrase) => entry.id === current.phrase.id);
      if (!phrase || JSON.stringify(phrase) !== JSON.stringify(current.phrase)) return false;
    }
    return HomeContextRules.keep(current, context, this.appearance, this.now);
  }

  private visiblePhrase(): HomePhrase | undefined {
    const card = this.channel();
    if (!this.appearance.funContent || card?.show.phrase === false) return undefined;
    const current = this.reading;
    return current && this.keep(current, this.context())
      ? current.phrase : card ? undefined : this.fallback();
  }

  private update(): void {
    if (!this.active || this.response !== this.scene()) this.clearFeedback();
    if (!this.active || !this.ready || !this.appearance.funContent) return;
    if (this.appearance.onlineContent && !this.contentReady) return;
    const context = this.context();
    const current = this.reading;
    const card = this.channel();
    if (current && (card ? current.channelRevision !== card.revision : current.period !== context.period || current.channelRevision)) {
      this.reading = undefined;
    }
    if (current && current.openedAt === this.openedAt && current.refresh === this.refresh &&
      current.course === context.course.topic && this.keep(current, context)) {
      this.recordSoon();
      return;
    }
    if (card) {
      const next = HomeContextRules.pickCard(card, HomeContextRules.cardFacts(context, this.appearance),
        this.history, this.now, this.lastPicked || this.lastSeen(), this.seed(context));
      this.reading = next ? new HomeReading(HomeContextRules.cardPhrase(next), context, 0, this.openedAt,
        this.refresh, card.revision) : undefined;
      if (next) this.lastPicked = next.id;
      this.recordSoon();
      return;
    }
    if (current && current.period === context.period && this.course.status === '正在读取课表' &&
      ['UPCOMING', 'ONGOING', 'BREAK', 'NO_CLASS', 'ENDED'].indexOf(current.phrase.topic) >= 0) return;
    const batch = this.validBatch();
    const available = batch?.rotation?.entries ?? (batch ? HOME_LOCAL_PHRASES.concat(batch.entries) : HOME_LOCAL_PHRASES);
    const next = HomeContextRules.pick(available, context, this.appearance, this.history, this.now,
      this.seed(context), current?.phrase.id ?? this.lastSeen());
    if (!next) return;
    const expiry = HomeContextRules.online(next) ? Date.parse(batch?.expiresAt ?? '') : 0;
    this.reading = new HomeReading(next, context, expiry, this.openedAt, this.refresh);
    this.lastPicked = next.id;
    this.recordSoon();
  }

  private lastSeen(): string {
    let latest = 0;
    let result = '';
    this.history.forEach((seen: number, id: string) => {
      if (seen >= latest && seen <= this.now) {
        latest = seen;
        result = id;
      }
    });
    return result;
  }

  private recordSoon(): void {
    const id = this.reading?.phrase.id;
    const openedAt = this.openedAt;
    const refresh = this.refresh;
    const record = (this.channel()?.revision ?? this.context().period) + '/' + openedAt + '/' + refresh + '/' + id;
    if (!this.shown || !this.active || !id || this.lastRecorded === record) return;
    const revision = this.revision;
    setTimeout(() => {
      const current = this.reading;
      if (revision !== this.revision || !this.shown || !this.active || !current || this.lastRecorded === record ||
        current.openedAt !== openedAt || this.openedAt !== openedAt || current.refresh !== refresh || this.refresh !== refresh ||
        current.phrase.id !== id || this.visiblePhrase()?.id !== id) return;
      this.lastRecorded = record;
      this.history.set(id, this.now);
      HomeContextRepository.remember(this.account, this.history);
    }, 32);
  }

  private clearFeedback(): void {
    clearTimeout(this.feedbackTimer);
    this.feedbackTimer = -1;
    this.response = HomeAtmosphere.None;
  }

  private showResponse(scene: HomeAtmosphere): void {
    if (!this.active || scene !== this.scene()) return;
    clearTimeout(this.feedbackTimer);
    this.response = scene;
    this.feedbackTimer = setTimeout(() => { this.clearFeedback(); }, 2200);
  }

  private weatherLabel(): string {
    const facts = this.facts();
    if (!facts) return '';
    const temp = typeof facts.temperatureC === 'number' ? ' · ' + Math.round(facts.temperatureC) + ' ℃' : '';
    const time = new Date(Date.parse(facts.validTime) + 8 * 60 * 60 * 1000);
    return this.region.label + ' · ' + facts.conditionText + temp + ' · ' +
      HomeDigest.pad2(time.getUTCHours()) + ':' + HomeDigest.pad2(time.getUTCMinutes());
  }

  private greeting(): string {
    const hello = HomeDigest.hello(new Date(this.now).getHours());
    const name = this.name.trim();
    return name.length > 0 ? hello + '，' + name : hello;
  }

  private phraseSize(): number {
    const phrase = this.visiblePhrase();
    if (this.channel()) return phrase?.cardSize === 'extraLarge' ? Tokens.F_TITLE : Tokens.F_HEADING;
    return phrase?.translation && this.validBatch()?.englishTypography === 'extraLarge' ? Tokens.F_TITLE : Tokens.F_HEADING;
  }

  private cardVisible(): Visibility {
    const show = this.channel()?.show;
    return !show || show.phrase || show.date || show.greeting || show.weather || show.atmosphere ?
      Visibility.Visible : Visibility.None;
  }

  build() {
    Column({ space: Tokens.SPACE_8 }) {
      Row({ space: Tokens.SPACE_4 }) {
        Column({ space: Tokens.SPACE_8 }) {
          Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            if (this.channel()?.show.date !== false) {
              Text(HomeDigest.dateText(new Date(this.now)) + ' ' + ['周日', '周一', '周二', '周三', '周四', '周五', '周六'][new Date(this.now).getDay()])
                .fontSize(Tokens.F_LABEL).fontColor(Tokens.TEXT_SECONDARY).margin({ right: Tokens.SPACE_12 })
            }
            if (this.channel()?.show.greeting !== false) {
              Text(this.greeting()).fontSize(Tokens.F_LABEL).fontColor(Tokens.TEXT_SECONDARY)
                .constraintSize({ maxWidth: '100%' }).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .id('home_context_greeting')
            }
          }.width('100%')
          if (this.visiblePhrase() !== undefined) {
            Text(this.visiblePhrase()?.text ?? '')
              .fontSize(this.phraseSize())
              .fontWeight(FontWeight.Medium).fontColor(Tokens.TEXT_PRIMARY)
              .width('100%').id('home_context_phrase')
              .onVisibleAreaChange([0, 0.15], (visible: boolean, ratio: number) => {
                this.shown = visible && ratio >= 0.15;
                this.recordSoon();
              })
            if (this.visiblePhrase()?.translation) {
              Text(this.visiblePhrase()?.translation ?? '').fontSize(Tokens.F_CAPTION)
                .fontColor(Tokens.TEXT_SECONDARY).width('100%').id('home_context_translation')
            }
            if (HomeContextRules.credit(this.visiblePhrase())) {
              this.sourceCredit(HomeContextRules.credit(this.visiblePhrase()),
                HomeContextRules.creditUrl(this.visiblePhrase()?.sourceUrl))
            }
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.scene() !== HomeAtmosphere.None) {
          HomeAtmosphereIcon({
            scene: this.scene(), motion: this.appearance.motion, active: this.active,
            onTap: (scene: HomeAtmosphere) => { this.showResponse(scene); }
          })
        }
      }.width('100%').alignItems(VerticalAlign.Top)
      if (this.facts() !== undefined && this.channel()?.show.weather !== false) {
        if (this.visiblePhrase() !== undefined) Divider().color(Tokens.DIVIDER)
        Text(this.weatherLabel()).fontSize(Tokens.F_LABEL).fontColor(Tokens.TEXT_PRIMARY)
          .width('100%').id('home_context_weather')
        HomeWeatherAttribution({ attributions: this.facts()?.attributions ?? [] })
      }
      if (this.response !== HomeAtmosphere.None) {
        Text(homeAtmosphereFeedback(this.response)).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY)
          .width('100%').id('home_context_feedback')
      }
    }
    .width('100%').alignItems(HorizontalAlign.Start).padding(Tokens.CARD_PADDING)
    .backgroundColor(Tokens.CARD_STRONG).borderRadius(Tokens.RADIUS_CARD).border({ width: 1, color: Tokens.CARD_EDGE })
    .visibility(this.cardVisible())
  }

  @Builder
  private sourceCredit(label: string, url: string) {
    Text() {
      if (url) {
        Span(label).decoration({ type: TextDecorationType.Underline })
          .onClick(() => { AppGlobal.context?.openLink(url).catch(() => {}); })
      } else {
        Span(label)
      }
    }.fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY).width('100%').id('home_context_source')
  }
}

class WeatherCredit {
  label: string;
  url: string;

  constructor(label: string, url: string = '') {
    this.label = label;
    this.url = url;
  }
}

@Component
export struct HomeWeatherAttribution {
  @Prop attributions: string[] = [];

  private credits(): WeatherCredit[] {
    const names = new Set<string>(['和风天气']);
    const other: WeatherCredit[] = [];
    let qweather = '';
    for (const value of new Set(this.attributions)) {
      if (typeof value !== 'string') continue;
      const match = /^https:\/\/([a-z0-9.-]+)(?::443)?(?:[/?#]|$)[^\s\\]*$/i.exec(value);
      if (match) {
        const host = match[1].toLowerCase();
        if (qweather.length === 0 && (host === 'qweather.com' || host.endsWith('.qweather.com'))) {
          qweather = value;
        } else {
          other.push(new WeatherCredit(' · ' + host, value));
        }
      } else if (value.indexOf('://') < 0) {
        names.add(value);
      }
    }
    return [new WeatherCredit(Array.from(names).join(' · '), qweather)].concat(other);
  }

  build() {
    Text() {
      ForEach(this.credits(), (credit: WeatherCredit) => {
        if (credit.url.length > 0) {
          Span(credit.label).onClick(() => { AppGlobal.context?.openLink(credit.url).catch(() => {}); })
        } else {
          Span(credit.label)
        }
      }, (credit: WeatherCredit) => credit.label + credit.url)
    }.fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_SECONDARY).width('100%')
  }
}
