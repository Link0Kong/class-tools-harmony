import { CloudSpaceRepository, PickedFile } from './CloudSpaceRepository';
import { CloudSpaceLogic } from './CloudSpaceLogic';
import { CloudSpaceSnapshot } from './CloudSpaceModels';
import { LiveActivity } from '../notify/LiveActivity';
import { NotificationDelivery } from '../notify/NotificationDelivery';

let nextId: number = 0;

export class FileJob {
  id: string = 'upload-' + Date.now() + '-' + (++nextId);
  file: PickedFile;
  state: string = 'wait';
  message: string = '排队中';
  percent: number = 0;
  uid: string = '';
  constructor(file: PickedFile) { this.file = file; }
}

// One foreground queue per authenticated repository. Page destruction only detaches the listener.
export class FileQueue {
  private jobs: FileJob[] = [];
  private owner?: CloudSpaceRepository;
  private sid: string = '';
  private session: string = '';
  listener?: (rows: FileJob[], refresh: boolean) => void;

  attach(owner: CloudSpaceRepository, sid: string, listener: (rows: FileJob[], refresh: boolean) => void): void {
    if (owner !== this.owner || sid !== this.sid) {
      this.jobs = [];
      this.session = '';
    }
    this.owner = owner;
    this.sid = sid;
    this.listener = listener;
    this.update(false);
  }

  reconcile(snapshot: CloudSpaceSnapshot): void {
    const session = snapshot.session?.id ?? '';
    if (this.session.length > 0 && session !== this.session) {
      for (const j of this.jobs) {
        if (j.state === 'up' || j.state === 'finish') {
          LiveActivity.finishUpload(this.activity(j), this.sid, j.file.name, '会话已结束');
        }
      }
      this.jobs = [];
    }
    this.session = session;
    for (const j of this.jobs) {
      if (j.state !== 'check' || !j.uid) continue;
      const match = snapshot.files.find((f) => f.uploadId === j.uid);
      if (match) {
        j.state = 'done';
        j.percent = 100;
        j.message = '已上传';
        LiveActivity.finishUpload(this.activity(j), this.sid, j.file.name, j.message, match.id);
      }
    }
    this.update(false);
  }

  add(files: PickedFile[]): void {
    for (const f of files) this.jobs.push(new FileJob(f));
    this.pump();
  }

  action(id: string, retry: boolean): void {
    const j = this.jobs.find((job) => job.id === id);
    if (!j || j.state === 'done' || j.state === 'finish') return;
    if (retry) {
      if (j.state !== 'error' && j.state !== 'check') return;
      this.jobs.splice(this.jobs.indexOf(j), 1, new FileJob(j.file));
    } else {
      if (j.state === 'up') LiveActivity.finishUpload(this.activity(j), this.sid, j.file.name, '已取消');
      this.jobs.splice(this.jobs.indexOf(j), 1);
    }
    this.pump();
  }

  private activity(j: FileJob): number {
    return NotificationDelivery.id('drop:' + this.sid + ':' + j.id);
  }

  private update(refresh: boolean): void {
    if (this.jobs.every((j) => j.state === 'done')) this.jobs = [];
    this.listener?.(this.jobs.slice(), refresh);
  }

  private pump(): void {
    const owner = this.owner;
    if (!owner || !owner.isCurrent()) return;
    let slots = 2 - this.jobs.filter((j) => j.state === 'up' || j.state === 'finish').length;
    for (const j of this.jobs) {
      if (slots <= 0) break;
      if (j.state === 'wait') {
        slots--;
        this.run(owner, j);
      }
    }
    this.update(false);
  }

  private async run(owner: CloudSpaceRepository, j: FileJob): Promise<void> {
    const live = (): boolean => owner === this.owner && owner.isCurrent() && this.jobs.includes(j);
    const sid = this.sid;
    const id = this.activity(j);
    j.state = 'up';
    j.message = '准备上传';
    let remoteId = '';
    try {
      LiveActivity.upload(id, sid, j.file.name, -1, j.message, 'file', j.id);
      const result = await owner.upload(j.file, (p) => {
        if (!live()) return;
        j.percent = Math.min(99, CloudSpaceLogic.uploadPercent(p.sentBytes, p.totalBytes));
        j.message = CloudSpaceLogic.uploadStateText(p.state, p.message);
        LiveActivity.upload(id, sid, j.file.name, j.percent, j.message, 'file', j.id);
        this.update(false);
      }, live, (uid: string) => { j.uid = uid; j.state = 'finish'; });
      if (!live()) return;
      if (result.ok && result.value) {
        remoteId = result.value.id;
        j.state = 'done';
        j.percent = 100;
        j.message = '已上传';
      } else {
        const status = result.error?.status ?? 0;
        j.state = j.uid && (status === 0 || status >= 500 || status === 404) ? 'check' : 'error';
        j.message = j.state === 'check' ? '结果待确认，请查看最近文件' : (result.error?.displayMessage() ?? '上传失败');
      }
    } catch (e) {
      j.state = j.uid ? 'check' : 'error';
      j.message = j.uid ? '结果待确认' : '无法读取或发送，请重新选择';
    } finally {
      if (live()) {
        LiveActivity.finishUpload(id, sid, j.file.name, j.message, remoteId);
        this.update(true);
        this.pump();
      }
    }
  }
}

export const fileQueue = new FileQueue();
