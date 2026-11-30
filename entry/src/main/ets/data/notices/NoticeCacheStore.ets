import { preferences } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AppGlobal } from '../../app/AppGlobal';
import { Log } from '../../common/Log';

const TAG: string = 'NoticeCacheStore';
const STORE_NAME: string = 'class_tools_notice_cache';
const DIR_NAME: string = 'notice_cache';

/** 通知完整行的本机缓存（按 sid 分桶），冷启动/离线时先渲染缓存再后台刷新。 */
export class NoticeCacheBlob {
  signature: string = '';
  savedAt: number = 0;
  rowsJson: string = '';
}

/**
 * 通知磁盘缓存：只保存服务端返回的原始行 JSON 文本 + 签名 + 时间。
 * 读取时复用 `NoticeBodyParser.parseRows`，不额外维护一套序列化格式。
 *
 * 2026-11 起从 Preferences 单值（约 0.3MB，整块 put/flush 在主线程）迁移到 filesDir 文件：
 * - 写盘改异步 fileIo，不阻塞主线程；
 * - 读取仍兼容旧 Preferences key（首次读取后迁移并清理旧 key，不丢已缓存通知）；
 * - Preferences 不再承载大字段。
 */
export class NoticeCacheStore {
  private static pending: Map<string, Promise<void>> = new Map<string, Promise<void>>();

  private static enqueue<T>(sid: string, action: () => Promise<T>): Promise<T> {
    const key: string = NoticeCacheStore.filePath(sid);
    const previous: Promise<void> = NoticeCacheStore.pending.get(key) ?? Promise.resolve();
    const result: Promise<T> = previous.then(action);
    const done: Promise<void> = result.then(() => {}, () => {});
    NoticeCacheStore.pending.set(key, done);
    void done.then(() => {
      if (NoticeCacheStore.pending.get(key) === done) {
        NoticeCacheStore.pending.delete(key);
      }
    });
    return result;
  }

  private static dir(): string {
    const ctx = AppGlobal.context;
    return ctx === undefined ? '' : ctx.filesDir + '/' + DIR_NAME;
  }

  private static filePath(sid: string): string {
    const safe: string = sid.replace(new RegExp('[^A-Za-z0-9_-]', 'g'), '');
    return NoticeCacheStore.dir() + '/notice_' + (safe.length > 0 ? safe : 'anon') + '.json';
  }

  private static legacyKey(sid: string): string {
    return 'visible_v2_' + (sid.length > 0 ? sid : 'anon');
  }

  private static async legacyStore(): Promise<preferences.Preferences | undefined> {
    const ctx = AppGlobal.context;
    if (ctx === undefined) {
      return undefined;
    }
    try {
      return await preferences.getPreferences(ctx, { name: STORE_NAME });
    } catch (e) {
      return undefined;
    }
  }

  private static decode(text: string): NoticeCacheBlob | undefined {
    try {
      const parsed = JSON.parse(text) as NoticeCacheBlob;
      if (parsed === undefined || parsed.rowsJson === undefined || parsed.rowsJson.length === 0) {
        return undefined;
      }
      return parsed;
    } catch (e) {
      return undefined;
    }
  }

  static load(sid: string): Promise<NoticeCacheBlob | undefined> {
    return NoticeCacheStore.enqueue(sid, async () => {
      const fromFile: NoticeCacheBlob | undefined = await NoticeCacheStore.readFile(sid);
      return fromFile ?? await NoticeCacheStore.migrateLegacy(sid);
    });
  }

  private static async readFile(sid: string): Promise<NoticeCacheBlob | undefined> {
    const dir: string = NoticeCacheStore.dir();
    if (dir.length === 0) {
      return undefined;
    }
    const path: string = NoticeCacheStore.filePath(sid);
    try {
      if (!(await fs.access(path))) {
        return undefined;
      }
      const text: string = await fs.readText(path);
      if (text.length === 0) {
        return undefined;
      }
      return NoticeCacheStore.decode(text);
    } catch (e) {
      return undefined;
    }
  }

  /** 旧 Preferences 缓存一次性迁移到文件，迁移后删除大 key（保留读取兼容）。 */
  private static async migrateLegacy(sid: string): Promise<NoticeCacheBlob | undefined> {
    const p: preferences.Preferences | undefined = await NoticeCacheStore.legacyStore();
    if (p === undefined) {
      return undefined;
    }
    let blob: NoticeCacheBlob | undefined;
    try {
      const raw: string = await p.get(NoticeCacheStore.legacyKey(sid), '') as string;
      blob = raw.length > 0 ? NoticeCacheStore.decode(raw) : undefined;
    } catch (e) {
      return undefined;
    }
    if (blob !== undefined && await NoticeCacheStore.writeFile(sid, blob)) {
      await NoticeCacheStore.deleteLegacy(p, sid);
    }
    return blob;
  }

  static save(sid: string, blob: NoticeCacheBlob): Promise<boolean> {
    return NoticeCacheStore.enqueue(sid, () => NoticeCacheStore.writeFile(sid, blob));
  }

  private static async writeFile(sid: string, blob: NoticeCacheBlob): Promise<boolean> {
    const dir: string = NoticeCacheStore.dir();
    if (dir.length === 0) {
      return false;
    }
    const path: string = NoticeCacheStore.filePath(sid);
    const temp: string = path + '.tmp';
    try {
      if (!(await fs.access(dir))) {
        await fs.mkdir(dir, true);
      }
      const bytes: Uint8Array = new util.TextEncoder().encodeInto(JSON.stringify(blob));
      const file = await fs.open(temp, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      try {
        const written: number = await fs.write(file.fd, bytes.buffer);
        if (written !== bytes.byteLength) {
          throw new Error('通知缓存写入不完整');
        }
        await fs.fsync(file.fd);
      } finally {
        await fs.close(file);
      }
      await fs.rename(temp, path);
      return true;
    } catch (e) {
      Log.w(TAG, '保存通知缓存失败');
      await NoticeCacheStore.deleteFile(temp);
      return false;
    }
  }

  static clear(sid: string): Promise<void> {
    return NoticeCacheStore.enqueue(sid, async () => {
      if (NoticeCacheStore.dir().length > 0) {
        const path: string = NoticeCacheStore.filePath(sid);
        await NoticeCacheStore.deleteFile(path);
        await NoticeCacheStore.deleteFile(path + '.tmp');
      }
      const p: preferences.Preferences | undefined = await NoticeCacheStore.legacyStore();
      if (p !== undefined) {
        await NoticeCacheStore.deleteLegacy(p, sid);
      }
    });
  }

  private static async deleteFile(path: string): Promise<void> {
    try {
      await fs.unlink(path);
    } catch (e) {
      // 文件可能不存在，或已被系统清除。
    }
  }

  private static async deleteLegacy(p: preferences.Preferences, sid: string): Promise<void> {
    try {
      await p.delete(NoticeCacheStore.legacyKey(sid));
      await p.delete('c_' + (sid.length > 0 ? sid : 'anon'));
      await p.flush();
    } catch (e) {
      // 忽略
    }
  }
}
