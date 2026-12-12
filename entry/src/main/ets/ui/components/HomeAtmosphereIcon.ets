import { HomeAtmosphere } from '../../features/home/HomeContext';
import { Motion } from '../theme/Motion';
import { Tokens } from '../theme/Tokens';

export function homeAtmosphereFeedback(scene: HomeAtmosphere): string {
  switch (scene) {
    case HomeAtmosphere.Rain: return '伞尖落了两滴雨。';
    case HomeAtmosphere.Sun: return '一圈暖光。';
    case HomeAtmosphere.Night: return '留一盏晚间小灯。';
    case HomeAtmosphere.PartlyCloudy:
    case HomeAtmosphere.Cloud: return '几朵云。';
    case HomeAtmosphere.Overcast: return '一层阴云。';
    case HomeAtmosphere.Fog: return '几道雾线。';
    case HomeAtmosphere.Snow: return '一片雪花。';
    case HomeAtmosphere.Storm: return '当前有雷雨。';
    case HomeAtmosphere.HeavyRain: return '当前有降水。';
    default: return '';
  }
}

@Component
export struct HomeAtmosphereIcon {
  @Prop @Watch('onSceneChange') scene: HomeAtmosphere = HomeAtmosphere.None;
  @Prop @Watch('reset') active: boolean = true;
  @Prop @Watch('reset') motion: boolean = true;
  @Prop @Watch('reset') scope: string = '';
  onTap: (scene: HomeAtmosphere) => boolean = () => false;

  @StorageProp('immersiveToolDark') @Watch('onSceneChange') private dark: boolean = false;
  @State private tilt: number = 0;
  @State private glow: number = 0;
  @State private glowScale: number = 1;
  @State private drift: number = 0;
  private canvas: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private details: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private ready: boolean = false;
  private detailsReady: boolean = false;
  private playing: boolean = false;
  private animationGeneration: number = 0;

  aboutToDisappear(): void {
    this.ready = false;
    this.detailsReady = false;
    this.animationGeneration += 1;
    this.playing = false;
  }

  private reset(): void {
    this.animationGeneration += 1;
    this.playing = false;
    this.getUIContext().animateTo({ duration: 0 }, () => {
      this.tilt = 0;
      this.glow = 0;
      this.glowScale = 1;
      this.drift = 0;
    });
  }

  private onSceneChange(): void {
    this.reset();
    this.draw();
    this.draw(true);
  }

  private label(): string {
    switch (this.scene) {
      case HomeAtmosphere.Rain: return '雨伞';
      case HomeAtmosphere.Sun: return '太阳';
      case HomeAtmosphere.Night: return '晚间小灯';
      case HomeAtmosphere.PartlyCloudy: return '晴间云朵';
      case HomeAtmosphere.Cloud: return '云朵';
      case HomeAtmosphere.Overcast: return '阴天云层';
      case HomeAtmosphere.Fog: return '雾线';
      case HomeAtmosphere.Snow: return '雪花';
      case HomeAtmosphere.Storm: return '雷雨';
      case HomeAtmosphere.HeavyRain: return '较强降水';
      default: return '';
    }
  }

  private warm(): boolean {
    return this.scene === HomeAtmosphere.Sun || this.scene === HomeAtmosphere.Night;
  }

  private tap(): void {
    if (!this.active || this.playing || !this.onTap(this.scene) || !this.motion ||
      this.scene === HomeAtmosphere.Storm || this.scene === HomeAtmosphere.HeavyRain) return;
    this.playing = true;
    const generation = ++this.animationGeneration;
    const done = () => {
      if (generation === this.animationGeneration) this.playing = false;
    };
    if (this.scene === HomeAtmosphere.Rain) {
      this.getUIContext().keyframeAnimateTo({ onFinish: done }, [
        { duration: 110, curve: Motion.ease(), event: () => {
          if (generation === this.animationGeneration) this.tilt = -7;
        } },
        { duration: 190, curve: Motion.ease(), event: () => {
          if (generation === this.animationGeneration) this.tilt = 4;
        } },
        { duration: 130, curve: Motion.ease(), event: () => {
          if (generation === this.animationGeneration) this.tilt = 0;
        } }
      ]);
    } else {
      this.getUIContext().keyframeAnimateTo({ onFinish: done }, [
        { duration: 160, curve: Motion.ease(), event: () => {
          if (generation !== this.animationGeneration) return;
          if (this.warm()) {
            this.glow = 0.21;
            this.glowScale = 1.18;
          } else {
            this.drift = 2;
          }
        } },
        { duration: 280, curve: Motion.ease(), event: () => {
          if (generation !== this.animationGeneration) return;
          this.glow = 0;
          this.glowScale = 1;
          this.drift = 0;
        } }
      ]);
    }
  }

  private line(x: number, y: number, endX: number, endY: number,
    ctx: CanvasRenderingContext2D = this.canvas): void {
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.lineTo(endX, endY);
    ctx.stroke();
  }

  private draw(detail: boolean = false): void {
    if (detail ? !this.detailsReady : !this.ready) return;
    const ctx = detail ? this.details : this.canvas;
    ctx.clearRect(0, 0, 36, 36);
    ctx.strokeStyle = this.warm() ? (this.dark ? '#F1CA92' : '#8C5B19') : (this.dark ? '#C1CFCE' : '#495D62');
    ctx.fillStyle = this.warm() ? 'rgba(185,137,67,0.18)' : 'rgba(78,144,130,0.14)';
    ctx.lineWidth = 1.7;
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    if (detail) {
      if (this.scene === HomeAtmosphere.Rain || this.scene === HomeAtmosphere.HeavyRain) {
        this.line(25, 4, 23, 7, ctx);
        this.line(32, 8, 30, 11, ctx);
      } else if (this.scene === HomeAtmosphere.Overcast) {
        this.line(10, 29, 26, 29, ctx);
      } else if (this.scene === HomeAtmosphere.PartlyCloudy) {
        ctx.strokeStyle = this.dark ? '#F1CA92' : '#8C5B19';
        ctx.beginPath();
        ctx.arc(23, 13, 6, 1.06 * Math.PI, 2 * Math.PI);
        ctx.stroke();
      } else if (this.scene === HomeAtmosphere.Night) {
        ctx.beginPath();
        ctx.arc(28, 8, 0.9, 0, Math.PI * 2);
        ctx.stroke();
      }
      return;
    }
    if (this.scene === HomeAtmosphere.Rain || this.scene === HomeAtmosphere.HeavyRain) {
      ctx.beginPath();
      ctx.moveTo(5, 20);
      ctx.bezierCurveTo(7, 8, 27, 8, 29, 20);
      ctx.quadraticCurveTo(26, 17, 23, 20);
      ctx.quadraticCurveTo(20, 17, 17, 20);
      ctx.quadraticCurveTo(14, 17, 11, 20);
      ctx.quadraticCurveTo(8, 17, 5, 20);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      ctx.beginPath();
      ctx.moveTo(17, 20);
      ctx.lineTo(17, 28);
      ctx.bezierCurveTo(17, 33, 24, 33, 24, 28);
      ctx.stroke();
    } else if (this.scene === HomeAtmosphere.Sun) {
      ctx.beginPath();
      ctx.arc(18, 18, 6.4, 0, Math.PI * 2);
      ctx.fill();
      ctx.stroke();
      for (let ray = 0; ray < 8; ray++) {
        const angle = Math.PI * ray / 4;
        const x = Math.cos(angle);
        const y = Math.sin(angle);
        this.line(18 + x * 10, 18 + y * 10, 18 + x * 13.6, 18 + y * 13.6);
      }
    } else if (this.scene === HomeAtmosphere.Night) {
      ctx.beginPath();
      ctx.moveTo(13.6, 8.5);
      ctx.lineTo(22.4, 8.5);
      ctx.lineTo(27, 19);
      ctx.lineTo(9, 19);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
      this.line(18, 19.8, 18, 28);
      this.line(12.7, 28, 23.3, 28);
    } else if (this.scene === HomeAtmosphere.PartlyCloudy || this.scene === HomeAtmosphere.Cloud ||
      this.scene === HomeAtmosphere.Overcast) {
      ctx.beginPath();
      ctx.moveTo(10, 25);
      ctx.bezierCurveTo(3, 25, 4, 16, 11, 17);
      ctx.bezierCurveTo(13, 11, 22, 11, 24, 18);
      ctx.bezierCurveTo(31, 16, 33, 25, 26, 25);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
    } else if (this.scene === HomeAtmosphere.Fog) {
      this.line(8, 12, 27, 12);
      this.line(6, 18, 29, 18);
      this.line(9, 24, 26, 24);
    } else if (this.scene === HomeAtmosphere.Snow) {
      for (let arm = 0; arm < 6; arm++) {
        const x = Math.cos(Math.PI * arm / 3);
        const y = Math.sin(Math.PI * arm / 3);
        this.line(18, 17, 18 + 11 * x, 17 + 11 * y);
        this.line(18 + 7 * x, 17 + 7 * y, 18 + 9.5 * x - 3 * y, 17 + 9.5 * y + 3 * x);
        this.line(18 + 7 * x, 17 + 7 * y, 18 + 9.5 * x + 3 * y, 17 + 9.5 * y - 3 * x);
      }
    } else if (this.scene === HomeAtmosphere.Storm) {
      ctx.beginPath();
      ctx.moveTo(20, 6);
      ctx.lineTo(11, 20);
      ctx.lineTo(18, 20);
      ctx.lineTo(16, 30);
      ctx.lineTo(25, 16);
      ctx.lineTo(18, 16);
      ctx.closePath();
      ctx.fill();
      ctx.stroke();
    }
  }

  build() {
    Button({ type: ButtonType.Circle, stateEffect: true }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.warm()) {
          Circle()
            .width(this.scene === HomeAtmosphere.Sun ? 28 : 21)
            .height(this.scene === HomeAtmosphere.Sun ? 28 : 21)
            .fill(Tokens.WARM_SAND)
            .opacity(0.08 + this.glow)
            .scale({ x: this.glowScale, y: this.glowScale })
        }
        Canvas(this.details)
          .width(36).height(36)
          .onReady(() => {
            this.detailsReady = true;
            this.draw(true);
          })
          .hitTestBehavior(HitTestMode.None)
        Canvas(this.canvas)
          .width(36).height(36)
          .onReady(() => {
            this.ready = true;
            this.draw();
          })
          .rotate({ angle: this.tilt })
          .translate({
            x: this.scene === HomeAtmosphere.Snow ? 0 : this.drift,
            y: this.scene === HomeAtmosphere.Snow ? this.drift : 0
          })
          .scale({
            x: this.scene === HomeAtmosphere.Sun ? 1 + this.glow / 3 : 1,
            y: this.scene === HomeAtmosphere.Sun ? 1 + this.glow / 3 : 1
          })
          .hitTestBehavior(HitTestMode.None)
      }.width(36).height(36)
    }
    .width(52).height(52).padding(0)
    .backgroundColor(Color.Transparent)
    .enabled(this.active)
    .accessibilityText(this.label())
    .id('home_context_atmosphere')
    .onClick(() => { this.tap(); })
  }
}
