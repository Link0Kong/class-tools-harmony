import { describe, it, expect } from '@ohos/hypium';
import { Course, TtPlan, TtSnapshot } from '../main/ets/data/timetable/TimetableModels';
import { TtCalendar } from '../main/ets/data/timetable/TtCalendar';
import { HOME_DEFAULT_REGION, HomeAppearance, HomeAtmosphere, HomeContextRules, HomeCourseContext, HomePhraseBatch, HomePhraseContext,
  HomeTimetableState, HomeWeather } from '../main/ets/features/home/HomeContext';

export default function homeContextTest(): void {
  describe('HomeContext', () => {
    it('uses Minhou as the default weather region', 0, () => {
      expect(new HomeAppearance().regionId).assertEqual('minhou');
      expect(HOME_DEFAULT_REGION.label).assertEqual('福州市闽侯县');
    });

    it('rejects data from the previous district and expired weather', 0, () => {
      const stamp = Date.parse('2026-11-27T13:00:00Z');
      const weather: HomeWeather = {
        regionId: 'minhou', validTime: '2026-11-27T13:00:00Z', conditionCode: 100, conditionText: '晴',
        sunrise: '2026-11-27T06:30:00+08:00', sunset: '2026-11-27T17:20:00+08:00'
      };
      expect(HomeContextRules.validWeather(weather, 'minhou', stamp)).assertTrue();
      expect(HomeContextRules.validWeather(weather, '1810815', stamp)).assertFalse();
      expect(HomeContextRules.validWeather(weather, 'minhou', stamp + 45 * 60 * 1000)).assertFalse();
      expect(HomeContextRules.weatherTopic(weather, stamp)).assertEqual('CLEAR_NIGHT');
    });

    it('uses the actual next course for the course display', 0, () => {
      const now = new Date(2026, 10, 23, 8, 4).getTime();
      const snapshot = new TtSnapshot();
      snapshot.t = '2026-11-23';
      const course = new Course();
      course.name = '数据课';
      course.room = '测试楼';
      snapshot.c = [course];
      const plan = TtCalendar.plan(snapshot, now);
      const info = HomeContextRules.course(plan, HomeTimetableState.Ready, now);
      expect(info.topic).assertEqual('UPCOMING');
      expect(info.focus?.name ?? '').assertEqual('数据课');
    });

    it('uses observed rain and sun and falls back to time at night', 0, () => {
      const day = new Date(2026, 10, 27, 14, 0).getTime();
      const night = new Date(2026, 10, 27, 21, 0).getTime();
      const course = new HomeCourseContext();
      const weather: HomeWeather = {
        regionId: 'minhou', validTime: new Date(day).toISOString(), conditionCode: 100, conditionText: '晴',
        sunrise: '2026-11-27T06:30:00+08:00', sunset: '2026-11-27T17:20:00+08:00'
      };
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(day, 'minhou', weather, course), day))
        .assertEqual(HomeAtmosphere.Sun);
      weather.conditionCode = 350;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(night, 'minhou', weather, course), night))
        .assertEqual(HomeAtmosphere.Rain);
      weather.conditionCode = 150;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(day, 'minhou', weather, course), day))
        .assertEqual(HomeAtmosphere.Night);
      weather.conditionCode = 103;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(day, 'minhou', weather, course), day))
        .assertEqual(HomeAtmosphere.PartlyCloudy);
      weather.conditionCode = 153;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(night, 'minhou', weather, course), night))
        .assertEqual(HomeAtmosphere.Cloud);
      weather.conditionCode = 154;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(night, 'minhou', weather, course), night))
        .assertEqual(HomeAtmosphere.Overcast);
      weather.conditionCode = 302;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(night, 'minhou', weather, course), night))
        .assertEqual(HomeAtmosphere.Storm);
      weather.conditionCode = 307;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(night, 'minhou', weather, course), night))
        .assertEqual(HomeAtmosphere.HeavyRain);
      weather.conditionCode = 457;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(night, 'minhou', weather, course), night))
        .assertEqual(HomeAtmosphere.Snow);
      weather.conditionCode = 501;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(day, 'minhou', weather, course), day))
        .assertEqual(HomeAtmosphere.Fog);
      weather.conditionCode = 507;
      expect(HomeContextRules.atmosphere(weather, new HomePhraseContext(night, 'minhou', weather, course), night))
        .assertEqual(HomeAtmosphere.None);
      expect(HomeContextRules.atmosphere(undefined, new HomePhraseContext(day, 'minhou', undefined, course), day))
        .assertEqual(HomeAtmosphere.None);
      expect(HomeContextRules.atmosphere(undefined, new HomePhraseContext(night, 'minhou', undefined, course), night))
        .assertEqual(HomeAtmosphere.Night);
    });

    it('distinguishes unavailable schedules from a known empty day and focuses tomorrow', 0, () => {
      const now = new Date(2026, 10, 23, 8).getTime();
      const empty = new TtPlan();
      expect(HomeContextRules.course(empty, HomeTimetableState.Loading, now).status).assertEqual('正在读取课表');
      expect(HomeContextRules.course(empty, HomeTimetableState.Failed, now).status).assertEqual('课表读取失败');
      expect(HomeContextRules.course(empty, HomeTimetableState.Unconfigured, now).status).assertEqual('尚未配置课表');
      const snapshot = new TtSnapshot();
      snapshot.t = '2026-11-23';
      const course = new Course();
      course.day = 1;
      course.name = '测试课';
      snapshot.c = [course];
      const info = HomeContextRules.course(TtCalendar.plan(snapshot, now), HomeTimetableState.Ready, now);
      expect(info.status).assertEqual('今日无课');
      expect(info.action).assertEqual('查看明日课表');
      expect(new Date(info.focus?.time ?? 0).getDate()).assertEqual(24);
      expect(info.focus?.name ?? '').assertEqual('');
    });

    it('accepts only an active Minhou batch and picks from the current server items', 0, () => {
      const now = Date.parse('2026-11-27T03:00:00Z');
      const sample: HomePhraseBatch = {
        generatedAt: '2026-11-27T03:00:00Z', expiresAt: '2026-11-27T03:30:00Z',
        card: {
          source: 'server-batch-v2', revision: 'a'.repeat(64), policyRevision: 'b'.repeat(64),
          pollSeconds: 60, recentHours: 24,
          show: { phrase: true, date: true, greeting: true, weather: true, atmosphere: true },
          items: [
            { id: 'card-0123456789abcdefabcdef01', group: 'ENGLISH_SENTENCE', weight: 1, text: 'Rain in Minhou.', size: 'large' },
            { id: 'card-0123456789abcdefabcdef04', group: 'ENGLISH_QUOTE', weight: 1, text: 'A verified excerpt.', size: 'large' },
            { id: 'card-0123456789abcdefabcdef02', group: 'FUN', weight: 1, text: '雨点落在窗边。', size: 'large' },
            { id: 'card-0123456789abcdefabcdef03', group: 'POETRY', weight: 1, text: '晨雨悄落闽侯。', size: 'large' }
          ]
        }
      };
      expect(HomeContextRules.batch(JSON.stringify(sample), now) !== undefined).assertTrue();
      expect(HomeContextRules.batch(JSON.stringify(sample), now + 30 * 60 * 1000) === undefined).assertTrue();
      const history = new Map<string, number>();
      const previous = HomeContextRules.pickCard(sample.card, false, history, now, '', 0);
      history.set(previous?.id ?? '', now);
      const next = HomeContextRules.pickCard(sample.card, false, history, now, '', 0);
      expect(next?.id !== previous?.id).assertTrue();
      expect(next?.group !== 'ENGLISH_SENTENCE' && next?.group !== 'ENGLISH_QUOTE').assertTrue();
      sample.card.source = 'minhou-server-v1';
      expect(HomeContextRules.batch(JSON.stringify(sample), now) === undefined).assertTrue();
      sample.card.items = [];
      expect(HomeContextRules.pickCard(sample.card, false, history, now, '', 0) === undefined).assertTrue();
    });
  });
}
