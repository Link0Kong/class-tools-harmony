import { hilog } from '@kit.PerformanceAnalysisKit';
import { bundleManager } from '@kit.AbilityKit';

const DOMAIN: number = 0x1001;
const PREFIX: string = 'ClassTools';

/**
 * 统一日志封装。
 *
 * - warn/error 始终输出（现场排查依赖）；
 * - info/debug 只在调试包输出：通过应用自身的 debug 标记判断，release 包默认关闭，
 *   避免启动路径与轮询路径上的字符串格式化 / hilog IO 开销。
 *
 * 红线：**不打印** token、学号、姓名、宿舍号等隐私字段；调用方传入的文本必须已脱敏。
 */
export class Log {
  private static verbose: boolean | undefined = undefined;

  /** 调试包判定（首次调用时探测一次，之后走缓存）。 */
  private static verboseEnabled(): boolean {
    if (Log.verbose !== undefined) {
      return Log.verbose;
    }
    let enabled: boolean = false;
    try {
      const info = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      enabled = info.appInfo !== undefined && info.appInfo.debug === true;
    } catch (e) {
      enabled = false;
    }
    Log.verbose = enabled;
    return enabled;
  }

  static d(tag: string, message: string): void {
    if (!Log.verboseEnabled()) {
      return;
    }
    hilog.debug(DOMAIN, PREFIX, '[%{public}s] %{public}s', tag, message);
  }

  static i(tag: string, message: string): void {
    if (!Log.verboseEnabled()) {
      return;
    }
    hilog.info(DOMAIN, PREFIX, '[%{public}s] %{public}s', tag, message);
  }

  static w(tag: string, message: string): void {
    hilog.warn(DOMAIN, PREFIX, '[%{public}s] %{public}s', tag, message);
  }

  static e(tag: string, message: string): void {
    hilog.error(DOMAIN, PREFIX, '[%{public}s] %{public}s', tag, message);
  }
}
