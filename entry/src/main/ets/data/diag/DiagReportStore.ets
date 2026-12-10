import { preferences } from '@kit.ArkData';
import { AppGlobal } from '../../app/AppGlobal';

/** 按问题指纹持久化上报成功的时间。 */
export class DiagReportStore {
  private static async store(): Promise<preferences.Preferences | undefined> {
    const ctx = AppGlobal.context;
    if (ctx === undefined) {
      return undefined;
    }
    try {
      return await preferences.getPreferences(ctx, { name: 'class_tools_diag' });
    } catch (e) {
      return undefined;
    }
  }

  static async lastReportAt(fingerprint: string): Promise<number> {
    const store: preferences.Preferences | undefined = await DiagReportStore.store();
    if (store === undefined) {
      return 0;
    }
    try {
      return await store.get('last_' + fingerprint, 0) as number;
    } catch (e) {
      return 0;
    }
  }

  static async markReported(fingerprint: string, nowMillis: number): Promise<void> {
    const store: preferences.Preferences | undefined = await DiagReportStore.store();
    if (store === undefined) {
      return;
    }
    try {
      await store.put('last_' + fingerprint, nowMillis);
      await store.flush();
    } catch (e) {
      // 忽略持久化失败，不阻塞上报
    }
  }
}
