import { describe, it, expect } from '@ohos/hypium';
import { JW_URL, JwCardDef, JwEntries, JwLogic } from '../main/ets/features/jw/JwModels';

import { JsonBlob } from '../main/ets/data/sync/JsonBlob';
import { JwScope, mergeJw, jwChoices, validRoom, schoolTime, mergedAgenda, jwReason, jwStatus, readAgenda, readSections } from '../main/ets/features/jw/JwQuery';

export default function jwTest() {
  describe('JwQuery', () => {
    it('personal_report_keeps_partial_rows_and_scores', 0, () => {
      const reply = JsonBlob.parse('{"result":{"version":1,"sections":[{"id":"grades","title":"课程成绩","state":"partial","total":9,"items":[{"title":"合成课程","detail":"成绩 0"}],"bars":[{"label":"低于60","count":1}]}]}}');
      if (reply === undefined) { expect(false).assertTrue(); return; }
      const parts = readSections(reply);
      expect(parts.length).assertEqual(1);
      expect(parts[0].total).assertEqual(9);
      expect(parts[0].items[0].detail).assertEqual('成绩 0');
      expect(parts[0].bars[0].count).assertEqual(1);
      expect(jwStatus(parts[0])).assertEqual('部分已读 · 1 条');
      expect(jwReason('verification').indexOf('人工验证') >= 0).assertTrue();
    });
    it('scoped_refresh_preserves_fields_but_never_rooms', 0, () => {
      const input = JsonBlob.parse('{"result":{"version":1,"fetchedAt":"2026-12-12T01:00:00Z","sections":[{"id":"exams","state":"ready","events":[{"sectionId":"exams","when":"2026-12-12 10:00","title":"考试"}],"items":[{"title":"合成课","fields":[{"label":"座位","value":"0"}]}]},{"id":"personal_000000000000","title":"新栏目","state":"empty","items":[]},{"id":"rooms","state":"ready","items":[{"title":"A101"}]}]}}');
      if (!input) { expect(false).assertTrue(); return; }
      const part = readSections(input);
      const scope: JwScope = { ids:['exams'], date:'2026-12-12', first:5, last:6 };
      expect(validRoom(scope)).assertTrue();
      scope.last = 4;
      expect(validRoom(scope)).assertFalse();
      const old = mergeJw(part, [], scope);
      expect(old.length).assertEqual(2);
      expect(old[0].stale).assertTrue();
      expect(old[0].items[0].fields[0].value).assertEqual('0');
      expect(schoolTime(old[0].readAt)).assertEqual('2026-12-12 09:00');
      expect(old[1].stale).assertFalse();
      expect(jwChoices(old)[8].title).assertEqual('新栏目');
      expect(mergedAgenda(old, '2026-12-12 09:00')[0].detail.indexOf('未更新')).assertEqual(0);
      expect(mergedAgenda(old, '2026-12-12 11:00').length).assertEqual(0);
    });
    it('term_chart_and_upcoming_exam', 0, () => {
      const reply = JsonBlob.parse('{"result":{"version":1,"agenda":[{"sectionId":"exams","when":"2027-01-12","title":"合成课","detail":"考试"}],"sections":[{"id":"grades","items":[{"term":"甲","highlight":"0"}],"views":[{"term":"甲","charts":[{"title":"均分","max":100,"unit":"分","points":[{"label":"甲","value":72.5},{"label":"乙","value":0}]}]}]}]}}');
      if (reply === undefined) { expect(false).assertTrue(); return; }
      const part = readSections(reply)[0];
      expect(part.items[0].term).assertEqual('甲');
      expect(part.views[0].charts[0].points[0].value).assertEqual(72.5);
      expect(part.views[0].charts[0].points[1].value).assertEqual(0);
      expect(readAgenda(reply)[0].when).assertEqual('2027-01-12');
    });
  });
  describe('JwEntries', () => {
    it('official_url_matches_web', 0, () => {
      expect(JwEntries.url()).assertEqual('http://210.34.74.77/sso.jsp');
      expect(JW_URL.indexOf('http://') === 0).assertTrue();
    });

    it('four_cards', 0, () => {
      expect(JwEntries.CARDS.length).assertEqual(4);
      expect(JwEntries.cardNames().join(',')).assertEqual('成绩,考试,选课,公告');
      const grades: JwCardDef = JwEntries.CARDS[0];
      expect(grades.id).assertEqual('grades');
      expect(grades.hint.indexOf('成绩') >= 0).assertTrue();
    });
  });

  describe('JwLogic', () => {
    it('week_text', 0, () => {
      expect(JwLogic.weekText(13, true)).assertEqual('第 13 周');
      expect(JwLogic.weekText(undefined, true)).assertEqual('学期未开始');
      expect(JwLogic.weekText(undefined, false)).assertEqual('—');
      expect(JwLogic.weekText(0, true)).assertEqual('学期未开始');
    });

    it('next_text', 0, () => {
      expect(JwLogic.nextText('周一', '11-23', '08:10', '思想道德与法治'))
        .assertEqual('周一 11-23 08:10 思想道德与法治');
      expect(JwLogic.nextText('今天', '', '14:30', '英语1')).assertEqual('今天 14:30 英语1');
      expect(JwLogic.nextText('', '', '', '')).assertEqual('暂无后续课程');
    });

    it('today_text', 0, () => {
      expect(JwLogic.todayText(0, '', '')).assertEqual('今天没有课');
      expect(JwLogic.todayText(4, '14:30', '英语1')).assertEqual('4 节 · 下一节 14:30 英语1');
      expect(JwLogic.todayText(2, '', '')).assertEqual('2 节 · 今日已结束');
    });

    it('login_hint_no_password_storage', 0, () => {
      const hint: string = JwLogic.loginHint();
      expect(hint.indexOf('保存密码') > 0).assertTrue();
      expect(hint.indexOf('浏览器') > 0).assertTrue();
    });
  });
}
