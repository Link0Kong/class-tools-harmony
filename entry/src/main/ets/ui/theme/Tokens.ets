/** 设计令牌（与网页/安卓共用品牌色，HarmonyOS 端按原生排版落地）。 */
export class Tokens {
  // 品牌色
  static readonly MIST_TEAL: string = '#4E9082';
  static readonly SLATE_BLUE: string = '#6E8CA8';
  static readonly WARM_SAND: string = '#B98F63';

  // 中性色
  static readonly BG: Resource = $r('app.color.ui_bg');
  /** 内容卡片：随系统切换，让页面环境光透入（沉浸光感玻璃面）。 */
  static readonly CARD: Resource = $r('app.color.ui_card');
  static readonly CARD_STRONG: Resource = $r('app.color.ui_card_strong');
  static readonly CARD_SOFT: Resource = $r('app.color.ui_card_soft');
  /** 底部工具栏浅色底（无黑影：纯浅色 + 发丝线，不叠阴影）。 */
  static readonly BAR_LIGHT: string = '#FBFCFC';
  static readonly TEXT_PRIMARY: Resource = $r('app.color.ui_text_primary');
  static readonly TEXT_SECONDARY: Resource = $r('app.color.ui_text_secondary');
  static readonly TEXT_TERTIARY: Resource = $r('app.color.ui_text_tertiary');
  static readonly DIVIDER: Resource = $r('app.color.ui_divider');
  static readonly TINT_TEAL: Resource = $r('app.color.ui_tint_teal');
  static readonly TINT_BLUE: Resource = $r('app.color.ui_tint_blue');
  static readonly TINT_SAND: Resource = $r('app.color.ui_tint_sand');
  static readonly DANGER: string = '#B4553F';

  // 深色 hero（中性色：深板岩，不铺大面积品牌绿；品牌绿只做小面积点缀）
  static readonly HERO_DARK: string = '#26333A';
  static readonly HERO_DARK_SOFT: string = '#33424A';
  static readonly HERO_TEXT: string = '#F3F6F6';
  static readonly HERO_SUB: string = '#B9C7CB';

  // 沉浸光感：环境光底色与玻璃表面
  static readonly BG_TOP: Resource = $r('app.color.ui_bg_top');
  static readonly BG_MID: Resource = $r('app.color.ui_bg_mid');
  static readonly BG_BOTTOM: Resource = $r('app.color.ui_bg_bottom');
  static readonly GLOW_TEAL: string = '#5E9E90';
  static readonly GLOW_BLUE: string = '#7C9CC4';
  static readonly GLOW_SAND: string = '#D9B489';
  /** 悬浮玻璃表面（需配合 backgroundBlurStyle 使用）。 */
  static readonly GLASS: Resource = $r('app.color.ui_glass');
  static readonly GLASS_STRONG: Resource = $r('app.color.ui_glass_strong');
  static readonly GLASS_STROKE: Resource = $r('app.color.ui_glass_stroke');
  static readonly GLASS_STROKE_DARK: string = '#14000000';
  /** 内容区控件底：半透明，让环境光透入（按钮 / 输入框 / 选项）。 */
  static readonly CONTROL: Resource = $r('app.color.ui_control');
  static readonly CONTROL_SOFT: Resource = $r('app.color.ui_control_soft');
  /** 底部悬浮操作条：与卡片同色系，配合模糊形成 Z 轴分层。 */
  static readonly ACTION_BAR: Resource = $r('app.color.ui_action_bar');
  /** 弹层（自定义面板）玻璃底：厚材质，保证文字可读。 */
  static readonly SHEET: Resource = $r('app.color.ui_sheet');
  static readonly SCRIM: string = '#5C0B1418';
  /** 卡片发丝高光边：上亮下暗，模拟材质边缘反光。 */
  static readonly CARD_EDGE: Resource = $r('app.color.ui_card_edge');
  static readonly CARD_SHADOW: Resource = $r('app.color.ui_card_shadow');

  // 文字与实心按钮分开取色，按钮上保留白字。
  static readonly INK_TEAL: Resource = $r('app.color.ui_ink_teal');
  static readonly INK_BLUE: Resource = $r('app.color.ui_ink_blue');
  static readonly INK_SAND: Resource = $r('app.color.ui_ink_sand');
  static readonly INK_DANGER: Resource = $r('app.color.ui_ink_danger');
  static readonly TINT_DANGER: Resource = $r('app.color.ui_tint_danger');
  static readonly FILL_TEAL: Resource = $r('app.color.ui_fill_teal');
  static readonly FILL_BLUE: Resource = $r('app.color.ui_fill_blue');
  static readonly FILL_SAND: Resource = $r('app.color.ui_fill_sand');
  static readonly FILL_DANGER: Resource = $r('app.color.ui_fill_danger');
  static readonly FILL_MUTED: Resource = $r('app.color.ui_fill_muted');
  static readonly FADE_MID: Resource = $r('app.color.ui_fade_mid');
  static readonly FADE_END: Resource = $r('app.color.ui_fade_end');
  static readonly RECESSED: Resource = $r('app.color.ui_recessed');
  static readonly SKELETON: Resource = $r('app.color.ui_skeleton');
  static readonly SKELETON_SOFT: Resource = $r('app.color.ui_skeleton_soft');
  static readonly HALO_TEAL: Resource = $r('app.color.ui_halo_teal');
  static readonly HALO_BLUE: Resource = $r('app.color.ui_halo_blue');
  static readonly HALO_LILAC: Resource = $r('app.color.ui_halo_lilac');
  static readonly HALO_SAND: Resource = $r('app.color.ui_halo_sand');

  // 固定白底的导出卡和深色遮罩不跟随设备外观。
  static readonly PRINT_PRIMARY: string = '#1C2629';
  static readonly PRINT_SECONDARY: string = '#66777D';
  static readonly PRINT_TERTIARY: string = '#93A2A7';

  // 形状
  static readonly RADIUS_CARD: number = 18;
  static readonly RADIUS_FLOAT: number = 24;
  static readonly RADIUS_INPUT: number = 14;
  static readonly RADIUS_PILL: number = 999;

  // 间隔：遵循 HarmonyOS「间隔参数」规范的 4vp/8vp 栅格体系
  // （对应系统 Padding_level0–level36，只使用规范内数值，避免随意间距）。
  static readonly SPACE_0: number = 0;
  static readonly SPACE_2: number = 2;
  static readonly SPACE_4: number = 4;
  static readonly SPACE_6: number = 6;
  static readonly SPACE_8: number = 8;
  static readonly SPACE_10: number = 10;
  static readonly SPACE_12: number = 12;
  static readonly SPACE_14: number = 14;
  static readonly SPACE_16: number = 16;
  static readonly SPACE_18: number = 18;
  static readonly SPACE_20: number = 20;
  static readonly SPACE_24: number = 24;
  static readonly SPACE_26: number = 26;
  static readonly SPACE_32: number = 32;
  static readonly SPACE_40: number = 40;
  static readonly SPACE_48: number = 48;

  /** 卡片之间的间隔：12vp。 */
  static readonly GAP: number = 12;
  /** 卡片和面板内边距：16vp。 */
  static readonly CARD_PADDING: number = 16;
  /** 无明显边界控件之间的普通间隔：8vp（上下 / 左右通用）。 */
  static readonly GAP_SM: number = 8;
  /** 有明显边界控件之间的较大间隔：16vp。 */
  static readonly GAP_LG: number = 16;
  /** 模块 / 分组之间的间隔：24vp。 */
  static readonly GAP_XL: number = 24;
  /** 主次文本上下间隔：2vp。 */
  static readonly TEXT_GAP: number = 2;
  /** 主次文本左右间隔：8vp。 */
  static readonly TEXT_GAP_H: number = 8;

  // 字号
  static readonly F_TITLE: number = 26;
  static readonly F_HEADING: number = 19;
  static readonly F_BODY: number = 15;
  static readonly F_LABEL: number = 13;
  static readonly F_CAPTION: number = 12;

  // 动效
  static readonly DUR_FAST: number = 160;
  static readonly DUR_NORMAL: number = 260;

  /** `#RRGGBB` + 透明度 → ArkUI 支持的 `#AARRGGBB`。 */
  static tint(hex: string, alpha: number): string {
    const a: number = Math.round(alpha * 255);
    const aa: string = (a < 16 ? '0' : '') + a.toString(16).toUpperCase();
    if (hex.length === 7) {
      return '#' + aa + hex.substring(1);
    }
    return hex;
  }
}
