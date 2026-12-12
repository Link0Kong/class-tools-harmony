import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';
import { util } from '@kit.ArkTS';
import { Services } from '../../app/Services';

export interface KButton {
  key: string;
  label: string;
  primary: boolean;
}

export interface KField {
  id: string;
  label: string;
  value: string;
  options: string[];
  multiline: boolean;
  range?: boolean;
  min?: number;
  max?: number;
  step?: number;
}

export interface KMedia {
  path?: string;
  svg?: string;
  anonymous?: boolean;
  alt: string;
}

export interface KCurve { label: string; points: number[][] }

export interface KCell {
  value: string;
  shift: number;
  duration: number;
  active: boolean;
  changed: boolean;
}

export interface KCard {
  lineStyles?: string[];
  cells?: KCell[];
  progress?: number;
  anchor?:string;
  title: string;
  lines: string[];
  style: string;
  buttons: KButton[];
  fields: KField[];
  media: KMedia[];
  graph: KCurve[];
  table: string[][];
}

export interface KPage {
  jump?:string;
  scale?:number;
  key: string;
  title: string;
  message: string;
  loading: boolean;
  back: boolean;
  cards: KCard[];
}

export interface KEffect {
  id: number;
  kind: string;
  path?: string;
  method?: string;
  body?: string;
  anonymous?: boolean;
  name?: string;
  text?: string;
  url?: string;
}

export interface KUpdate { page: KPage | null; effects: KEffect[] }

export interface KEvent {
  more?:boolean;
  type: string;
  key?: string;
  id?: number;
  status?: number;
  data?: Object | string;
  message?: string;
  values?: Record<string, string>;
  section?: string;
  article?: string;
  share?: string;
  lab?: string;
  block?: string;
  manual?: boolean;
  visible?: string[];
}

const ORIGIN: string = 'https://tool.furina.fun/';

export class KnowledgeService {
  private sid: string = '';
  private requests: Set<http.HttpRequest> = new Set();
  private active: boolean = true;

  start(): void {
    this.active = true;
    this.sid = Services.currentSid;
  }

  close(): void {
    this.active = false;
    this.requests.forEach((request: http.HttpRequest) => request.destroy());
    this.requests.clear();
  }

  private checkIdentity(sid: string): void {
    if (!this.active || this.sid !== sid || Services.currentSid !== sid) {
      throw new Error('班级身份已变更');
    }
  }

  async request(path: string, method: string = 'GET', body: string = '', anonymous: boolean = false,
    runtime: boolean = false, binary: boolean = false): Promise<http.HttpResponse> {
    const sid = this.sid;
    this.checkIdentity(sid);
    if (!runtime && (!/^(me|articles|feed|preferences|notes|catalog)([/?]|$)/.test(path) ||
      path.includes('\\') || /#|(^|\/)\.\.([/?]|$)|%2e/i.test(path))) {
      throw new Error('无效知识接口');
    }
    const headers: Record<string, string> = { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' };
    if (!anonymous && !runtime) {
      const owner = await Services.sessionStore.load();
      if (owner && owner.sid === sid && owner.token) {
        headers['X-Class-Token'] = owner.token;
      }
    }
    this.checkIdentity(sid);
    const connection = http.createHttp();
    this.requests.add(connection);
    const options: http.HttpRequestOptions = {
      method: method === 'DELETE' ? http.RequestMethod.DELETE : method === 'PUT' ? http.RequestMethod.PUT : method === 'POST' ? http.RequestMethod.POST : http.RequestMethod.GET,
      header: headers,
      expectDataType: binary ? http.HttpDataType.ARRAY_BUFFER : http.HttpDataType.STRING,
      usingCache: false,
      maxRedirects: 0,
      connectTimeout: 10000,
      readTimeout: 24000,
      maxLimit: binary ? (path.includes("/exports/")?64:4) * 1024 * 1024 : 12 * 1024 * 1024,
    };
    if (method !== 'GET') options.extraData = body;
    try {
      const address = ORIGIN + (runtime ? 'knowledge/core/vendor/offline.js' : 'knowledge-api/' + path);
      const result = await connection.request(address, options);
      this.checkIdentity(sid);
      return result;
    } finally {
      if (this.requests.delete(connection)) connection.destroy();
    }
  }

  async poster(svg: string): Promise<ArrayBuffer> {
    const decoder = image.createImageSource(util.TextEncoder.create().encodeInto(svg).buffer as ArrayBuffer);
    const encoder = image.createImagePacker();
    try {
      const meta = await decoder.getImageInfo();
      if (meta.size.width > 900 || meta.size.height > 16000) throw new Error('长图尺寸超过限制');
      const bitmap = await decoder.createPixelMap();
      try { return await encoder.packing(bitmap, { format: 'image/png', quality: 100 }); }
      finally { await bitmap.release(); }
    } finally {
      await encoder.release();
      await decoder.release();
    }
  }

  async picture(media: KMedia): Promise<image.PixelMap> {
    let bytes: ArrayBuffer;
    if (media.svg) {
      bytes = util.TextEncoder.create().encodeInto(media.svg).buffer as ArrayBuffer;
    } else {
      const reply = await this.request(media.path || '', 'GET', '', media.anonymous || false, false, true);
      if (reply.responseCode !== 200) throw new Error('插图不可见');
      bytes = reply.result as ArrayBuffer;
    }
    const decoder = image.createImageSource(bytes);
    try {
      const info = await decoder.getImageInfo();
      const scale = Math.min(1, 800 / Math.max(1, info.size.width, info.size.height));
      const options: image.DecodingOptions = {
        desiredSize: {
          width: Math.max(1, Math.round(info.size.width * scale)),
          height: Math.max(1, Math.round(info.size.height * scale)),
        },
      };
      return await decoder.createPixelMap(options);
    } finally {
      await decoder.release();
    }
  }
}
