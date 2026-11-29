import { accessibility } from '@kit.AccessibilityKit';
import { settings } from '@kit.BasicServicesKit';
import { AppGlobal } from '../../app/AppGlobal';
import { HomeContextRepository } from '../../data/home/HomeContextRepository';
import { HomeDigest } from '../../features/home/HomeDigest';
import { HOME_DEFAULT_REGION, HomeAppearance, HomeAtmosphere, HomeCardChannel, HomeContextRules, HomeCourseContext, HomePhrase,
  HomePhraseRefresh, HomePhraseContext, HomeReading, HomeRegion, HomeWeather } from '../../features/home/HomeContext';
import { HOME_LOCAL_PHRASES } from '../../features/home/HomePhrases';
import { HomeAtmosphereIcon, homeAtmosphereFeedback } from './HomeAtmosphereIcon';
import { Tokens } from '../theme/Tokens';

@Component
export struct HomeContextCard {
  @Prop @Watch('changeAccount') account: string = '';
  @Prop name: string = '';
  @Prop @Watch('update') sessionRevision: number = 0;
  @StorageProp('immersiveToolDark') @Watch('update') dark: boolean = false;
  @Prop @Watch('update') now: number = Date.now();
  @Prop @Watch('update') appearance: HomeAppearance = new HomeAppearance();
  @Prop @Watch('update') region: HomeRegion = HOME_DEFAULT_REGION;
  @Prop @Watch('update') weather: HomeWeather | undefined = undefined;
  @Prop @Watch('update') course: HomeCourseContext = new HomeCourseContext();
  @Prop @Watch('update') snapshot: HomePhraseRefresh | undefined = undefined;
  @Prop @Watch('update') active: boolean = true;

  @State private reading: HomeReading | undefined = undefined;
  @State private response: HomeAtmosphere = HomeAtmosphere.None;
  private history: Map<string, number> = new Map();
  private shown: boolean = false;
  private lastRecorded: string = '';
  private lastPicked: string = '';
  private selectedRefresh: number = -1;
  private revision: number = 0;
  private ready: boolean = false;
  private feedbackTimer: number = -1;
  private feedbackScope: string = '';
  private feedbackGeneration: number = 0;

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
    this.selectedRefresh = -1;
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
    let seed = (this.snapshot?.sequence ?? 0) + context.period;
    for (let i = 0; i < this.account.length; i++) seed = Math.imul(31, seed) + this.account.charCodeAt(i);
    return seed;
  }

  private channel(): HomeCardChannel | undefined {
    return this.snapshot?.batch?.card;
  }

  private visiblePhrase(): HomePhrase | undefined {
    return this.appearance.funContent && this.channel()?.show.phrase !== false ? this.reading?.phrase : undefined;
  }

  private update(): void {
    if (this.response !== HomeAtmosphere.None && this.feedbackScope !== this.iconScope()) this.clearFeedback();
    const snapshot = this.snapshot;
    if (!this.active || !this.ready || !snapshot || this.selectedRefresh === snapshot.sequence) return;
    this.selectedRefresh = snapshot.sequence;
    const context = this.context();
    const batch = snapshot.batch;
    const card = this.channel();
    const previous = this.lastPicked || this.lastSeen();
    let phrase: HomePhrase | undefined;
    if (this.appearance.funContent) {
      if (card) {
        const next = HomeContextRules.pickCard(card, HomeContextRules.cardFacts(context, this.appearance),
          this.history, this.now, previous, this.seed(context));
        if (next) phrase = HomeContextRules.cardPhrase(next);
      } else {
        const available = batch?.rotation?.entries ?? HOME_LOCAL_PHRASES.concat(batch?.entries ?? []);
        phrase = HomeContextRules.pick(available, context, this.appearance, this.history, this.now,
          this.seed(context), previous);
      }
    }
    this.reading = phrase ? new HomeReading(phrase, context, 0, 0, snapshot.sequence) : undefined;
    if (phrase) this.lastPicked = phrase.id;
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
    const refresh = this.snapshot?.sequence;
    const record = refresh + '/' + id;
    if (!this.shown || !this.active || !id || this.lastRecorded === record) return;
    const revision = this.revision;
    setTimeout(() => {
      const current = this.reading;
      if (revision !== this.revision || !this.shown || !this.active || !current || this.lastRecorded === record ||
        current.refresh !== refresh || this.snapshot?.sequence !== refresh ||
        current.phrase.id !== id || this.visiblePhrase()?.id !== id) return;
      this.lastRecorded = record;
      this.history.set(id, this.now);
      HomeContextRepository.remember(this.account, this.history);
    }, 32);
  }

  private clearFeedback(): void {
    this.feedbackGeneration++;
    clearTimeout(this.feedbackTimer);
    this.feedbackTimer = -1;
    this.response = HomeAtmosphere.None;
  }

  private iconScope(): string {
    const facts = this.facts();
    return JSON.stringify([
      this.account, this.sessionRevision, this.active, this.region.id, facts, this.scene(), this.snapshot?.sequence,
      this.appearance.funContent, this.appearance.motion, this.dark, new Date(this.now).toDateString()
    ]);
  }

  private allowsMotion(): boolean {
    if (!this.appearance.motion || this.context().importantWeather) return false;
    const context = AppGlobal.context;
    if (!context) return true;
    try {
      return settings.getValueSync(context, settings.display.ANIMATOR_DURATION_SCALE, '1') !== '0';
    } catch (_) {
      return true;
    }
  }

  private showResponse(scene: HomeAtmosphere): boolean {
    if (!this.active || scene !== this.scene() || this.response !== HomeAtmosphere.None) return false;
    this.feedbackScope = this.iconScope();
    const generation = ++this.feedbackGeneration;
    const motion = this.allowsMotion();
    if (motion) {
      this.getUIContext().animateTo({ duration: 150 }, () => { this.response = scene; });
    } else {
      this.response = scene;
    }
    const context = AppGlobal.context;
    if (context) {
      const event = new accessibility.EventInfo('announceForAccessibilityNotInterrupt',
        context.abilityInfo.bundleName, 'click');
      event.textAnnouncedForAccessibility = homeAtmosphereFeedback(scene);
      accessibility.sendAccessibilityEvent(event).catch(() => {});
    }
    this.feedbackTimer = setTimeout(() => {
      if (generation !== this.feedbackGeneration) return;
      if (motion && this.allowsMotion()) {
        this.getUIContext().animateTo({ duration: 150 }, () => { this.clearFeedback(); });
      } else {
        this.clearFeedback();
      }
    }, 2200);
    return motion;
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
    return phrase?.translation && this.snapshot?.batch?.englishTypography === 'extraLarge' ? Tokens.F_TITLE : Tokens.F_HEADING;
  }

  private hasText(): boolean {
    const show = this.channel()?.show;
    return show?.date !== false || show?.greeting !== false || this.visiblePhrase() !== undefined;
  }

  private showsWeather(): boolean {
    return this.channel()?.show.weather !== false && this.facts() !== undefined;
  }

  private cardVisible(): Visibility {
    return this.hasText() || this.showsWeather() || this.scene() !== HomeAtmosphere.None ?
      Visibility.Visible : Visibility.None;
  }

  build() {
    Column({ space: Tokens.SPACE_8 }) {
      if (this.hasText() || this.scene() !== HomeAtmosphere.None) {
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
              scene: this.scene(), motion: this.appearance.motion, active: this.active, scope: this.iconScope(),
              onTap: (scene: HomeAtmosphere): boolean => this.showResponse(scene)
            })
          }
        }.width('100%').alignItems(VerticalAlign.Top)
      }
      if (this.showsWeather()) {
        if (this.visiblePhrase() !== undefined) Divider().color(Tokens.DIVIDER)
        Text(this.weatherLabel()).fontSize(Tokens.F_LABEL).fontColor(Tokens.TEXT_PRIMARY)
          .width('100%').id('home_context_weather')
        HomeWeatherAttribution({ attributions: this.facts()?.attributions ?? [] })
      }
      if (this.response !== HomeAtmosphere.None) {
        Text(homeAtmosphereFeedback(this.response)).fontSize(Tokens.F_CAPTION).fontColor(Tokens.TEXT_PRIMARY)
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
