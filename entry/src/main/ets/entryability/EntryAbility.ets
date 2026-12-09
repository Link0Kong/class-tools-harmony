import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppGlobal } from '../app/AppGlobal';
import { Services } from '../app/Services';
import { LiveActivity } from '../data/notify/LiveActivity';
import { NotifyCenter } from '../data/notify/NotifyCenter';
import { ToolLaunch } from '../app/ToolLaunch';
import { DeskForms } from '../forms/DeskForms';
import { TaskRepository } from '../data/tasks/TaskRepository';
import { Log } from '../common/Log';

const DOMAIN: number = 0x1001;
const TAG: string = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | undefined = undefined;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 数据层（preferences 等）依赖 UIAbilityContext，进程内只注入一次。
    AppGlobal.context = this.context;
    AppGlobal.ability = this;
    this.syncToolColorMode(this.context.config);
    AppGlobal.requestTool(ToolLaunch.parse(want.parameters, want.uri));
    Log.i(TAG, 'onCreate');
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppGlobal.requestTool(ToolLaunch.parse(want.parameters, want.uri));
  }

  onConfigurationUpdate(config: Configuration): void {
    this.syncToolColorMode(config);
    if (this.mainWindow !== undefined) {
      this.applySystemBars(this.mainWindow, AppStorage.get<boolean>('immersiveToolDark') ?? false);
    }
  }

  private syncToolColorMode(config: Configuration): void {
    if (config.colorMode !== undefined) {
      AppStorage.setOrCreate<boolean>('immersiveToolDark', config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    }
    if (config.fontSizeScale !== undefined && config.fontSizeScale > 0) {
      AppStorage.setOrCreate<number>('systemFontScale', config.fontSizeScale);
    }
  }

  private applySystemBars(win: window.Window, dark: boolean): void {
    try {
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: dark ? '#FFFFFFFF' : '#FF000000',
        navigationBarContentColor: dark ? '#FFFFFFFF' : '#FF000000'
      });
    } catch (_) {}
  }

  onDestroy(): void {
    LiveActivity.releasePage();
    AppGlobal.onLaunch = undefined;
    AppGlobal.onToolClosed = undefined;
    Log.i(TAG, 'onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    Log.i(TAG, 'onWindowStageCreate');
    // 全屏布局：让页面背景与内容延伸到手势条区域，去掉底部系统留白。
    try {
      const win: window.Window = windowStage.getMainWindowSync();
      this.mainWindow = win;
      win.setWindowLayoutFullScreen(true);
      this.applySystemBars(win, AppStorage.get<boolean>('immersiveToolDark') ?? false);
    } catch (e) {
      hilog.error(DOMAIN, TAG, 'setWindowLayoutFullScreen failed');
    }
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      try {
        const win: window.Window = windowStage.getMainWindowSync();
        const avoid: window.AvoidArea = win.getWindowAvoidAreaIgnoringVisibility(window.AvoidAreaType.TYPE_SYSTEM);
        AppGlobal.statusBarPx = avoid.topRect.height;
        Log.i(TAG, 'statusBarPx=' + AppGlobal.statusBarPx);
      } catch (inner) {
        AppGlobal.statusBarPx = 0;
      }
      Log.i(TAG, 'loadContent ok');
    });
  }

  onWindowStageDestroy(): void {
    this.mainWindow = undefined;
    Log.i(TAG, 'onWindowStageDestroy');
  }

  onForeground(): void {
    const previous = AppStorage.get<number>('homeContextOpenedAt') ?? 0;
    AppStorage.setOrCreate<number>('homeContextOpenedAt', Math.max(Date.now(), previous + 1));
    AppStorage.setOrCreate<boolean>('homeContextForeground', true);
    AppStorage.setOrCreate<number>('waterForeground', Date.now());
    NotifyCenter.setForeground(true);
    if (Services.currentSid.length > 0) {
      TaskRepository.load(true).then(() => DeskForms.refresh());
    }
    Log.i(TAG, 'onForeground');
    // 回到前台补一次扫描（内部 3 分钟节流），把错过的截止/新通知补成系统提醒
    NotifyCenter.syncAll();
  }

  onBackground(): void {
    AppStorage.setOrCreate<boolean>('homeContextForeground', false);
    NotifyCenter.setForeground(false);
    Log.i(TAG, 'onBackground');
    // 页面隐藏：立即冲刷待推送的 userdata（失败由 pending 兜底）
    Services.userdata.flush();
    // 退到后台前把未来 7 天的提醒排进系统日程，应用被关闭后仍由系统按时触发
    NotifyCenter.syncAll(true);
  }

  /**
   * Ability 级返回键：工具页打开时先关闭工具页（不退出应用）。
   *
   * 页面级 `onBackPress` 在 Stack 覆盖层场景下不一定被调用，这里做兜底。
   */
  onBackPressed(): boolean {
    if (AppGlobal.openToolId.length > 0) {
      if (AppGlobal.toolBack?.()) return true;
      AppGlobal.openToolId = '';
      if (AppGlobal.onToolClosed !== undefined) {
        AppGlobal.onToolClosed();
      }
      return true;
    }
    return false;
  }
}

