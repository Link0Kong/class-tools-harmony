import { pasteboard } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { AppGlobal } from '../../app/AppGlobal';
import { PageHeader } from '../components/PageHeader';
import { Tokens } from '../theme/Tokens';
import { NativeShare } from '../../features/share/NativeShare';
import { createReader } from '../../features/knowledge/runtime';
import { KnowledgeService,KPage,KUpdate,KCard,KButton,KMedia,KEffect,KField,KCurve,KCell,KEvent } from '../../features/knowledge/KnowledgeService';

@Component
struct KnowledgePicture {
  item:KMedia={alt:''};
  service:KnowledgeService=new KnowledgeService();
  @State private bitmap:image.PixelMap|undefined=undefined;
  private active:boolean=false;
  aboutToAppear():void{this.active=true;this.service.picture(this.item).then((p:image.PixelMap)=>{if(this.active)this.bitmap=p;else p.release();}).catch(()=>{});}
  aboutToDisappear():void{this.active=false;this.bitmap?.release();this.bitmap=undefined;}
  build(){Column(){
    if(this.bitmap){Image(this.bitmap).objectFit(ImageFit.Contain).height(150).width('100%').accessibilityText(this.item.alt)}
    else if(this.item.alt){Text(this.item.alt).fontSize(13).fontColor(Tokens.TEXT_SECONDARY)}
  }}
}
@Component
struct KnowledgeGraph{
  curves:KCurve[]=[];
  private context:CanvasRenderingContext2D=new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private draw():void{
    const cx=this.context;cx.clearRect(0,0,cx.width,cx.height);
    const colors:string[]=['#257f79','#5875b3','#b65b52'];
    this.curves.forEach((item:KCurve,j:number)=>{cx.strokeStyle=colors[j%colors.length];cx.lineWidth=2;cx.beginPath();
      item.points.forEach((p:number[],i:number)=>{if(i===0)cx.moveTo(p[0]*cx.width,p[1]*cx.height);else cx.lineTo(p[0]*cx.width,p[1]*cx.height);});cx.stroke();});
  }
  build(){Canvas(this.context).width('100%').height(150).onReady(()=>this.draw())}
}
@Component
struct LessonCell {
  cell:KCell={value:'',shift:0,duration:0,active:false,changed:false};
  @State private shift:number=0;
  aboutToAppear():void{
    if(this.cell.duration && this.cell.shift){
      this.shift=this.cell.shift*50;
      this.getUIContext().animateTo({duration:this.cell.duration,curve:Curve.EaseOut},()=>{this.shift=0;});
    }
  }
  build(){
    Text(this.cell.value).width(44).height(42).textAlign(TextAlign.Center).fontWeight(FontWeight.Bold)
      .fontColor(this.cell.active?'#142d49':'#f2fbff')
      .backgroundColor(this.cell.active?'#98efdb':this.cell.changed?'#176982':'#355578')
      .borderRadius(9).translate({x:this.shift}).accessibilityText((this.cell.active?'当前元素 ':'')+this.cell.value)
  }
}
@Component
export struct KnowledgeScreen {
  @Prop query:string='';
  onClose:()=>void=()=>{};
  @State private view:KPage={title:'知识工坊',message:'',loading:true,back:false,key:'',cards:[]};
  @State private failure:string='';
  private service:KnowledgeService=new KnowledgeService();
  private controller:(s:string)=>string=createReader();
  private inputs:Record<string,string>={};
  private active:boolean=false;
  private timer:number=-1;
  private generation:number=0;
  private manual:boolean=false;
  private sliderTimer:number=-1;
  private pendingJump:string='';
  @State private ready:boolean=true;
  @State private expand:boolean=false;
  private scroller:Scroller=new Scroller();
  private back=():boolean=>{if(!this.view.back)return false;this.send({type:'back',values:this.inputs});return true;};
  aboutToAppear():void{
    this.active=true;AppGlobal.toolBack=this.back;const article=/[?&]article=([A-Za-z0-9_-]{1,100})(?:&|$)/.exec(this.query);
    const share=/[?&]share=([A-Za-z0-9_-]{1,200})(?:&|$)/.exec(this.query);
    const lab=/[?&]lab=([\w-]{1,1160})(?:&|$)/.exec(this.query);
    const block=/[?&]block=([\w-]{1,100})(?:&|$)/.exec(this.query);
    this.service.start();
    this.controller = createReader();
    this.send({type:'start',article:article?article[1]:'',share:share?share[1]:'',lab:lab?lab[1]:'',block:block?block[1]:'',section:'home'});
    this.timer=setInterval(()=>this.send({type:'resume'}),30000);
  }
  aboutToDisappear():void{this.active=false;clearTimeout(this.sliderTimer);clearInterval(this.timer);this.service.close();if(AppGlobal.toolBack===this.back)AppGlobal.toolBack=undefined;}
  private send(event:KEvent):void{
    if(!this.active)return;
    try{
      const out=JSON.parse(this.controller(JSON.stringify(event))) as KUpdate;
      if(out.page){
        const next=out.page;
        const entering=next.key!==this.view.key || (!this.view.cards.length && next.cards.length>0);
        if(entering){
          this.manual=false;
          this.pendingJump='';
          if(!next.jump)this.scroller.scrollEdge(Edge.Top);
          this.ready=!next.cards.length;
          this.expand=next.key.startsWith('article/')&&!next.jump;
        }
        this.inputs={};next.cards.forEach((c:KCard)=>c.fields.forEach((f:KField)=>{this.inputs[f.id]=f.value;}));
        this.generation++;this.view=next;this.failure='';
        if(next.jump)this.pendingJump=next.jump;
        if(this.pendingJump || !this.ready){
          const generation=this.generation;
          setTimeout(()=>{
            if(!this.active || generation!==this.generation)return;
            const index=this.view.cards.findIndex((row:KCard)=>row.anchor===this.pendingJump);
            if(index>=0 && this.pendingJump)this.scroller.scrollToIndex(index,false,ScrollAlign.START);
            this.pendingJump='';
            this.getUIContext().animateTo({duration:this.expand?260:140,curve:Curve.EaseOut},()=>{this.ready=true;});
          },16);
        }
      }
      out.effects.forEach((e:KEffect)=>{this.effect(e);});
    }catch(e){this.failure=(e as Error).message || '无法打开知识工坊';}
  }
  private async effect(e:KEffect):Promise<void>{
    const reply:KEvent={type:'reply',id:e.id,status:200};
    try{
      if(e.kind==='api' || e.kind==='offlineRuntime'){
        const runtime=e.kind==='offlineRuntime';
        const r=await this.service.request(e.path || '',e.method || 'GET',e.body || '',e.anonymous || false,runtime);
        reply.status=r.responseCode;reply.data=runtime?String(r.result):JSON.parse(String(r.result)) as Object;
      }else if(e.kind==='copy'){
        await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN,e.text||''));
      }else if(e.kind==='delay'){
        await new Promise<void>((done:()=>void)=>{setTimeout(done,Number(e.text));});
      }else if(e.kind==='save' || e.kind==='poster'||e.kind==='file'){
        const ctx=AppGlobal.context;if(!ctx)throw new Error('系统文件选择器暂不可用');
        const options=new picker.DocumentSaveOptions();options.newFileNames=[(e.name || '知识文章').replace(/[\\/:*?"<>|]/g,'_')];
        const targets=await new picker.DocumentViewPicker(ctx).save(options);
        if(targets.length){
          let output: ArrayBuffer | string = e.kind === 'poster' ? await this.service.poster(e.text || '') : e.text || '';
          if(e.kind==='file'){
            const r=await this.service.request(e.path||'','GET','',e.anonymous||false,false,true);
            if(r.responseCode!==200)throw new Error('文件不可用，请重新验证权限');
            output=r.result as ArrayBuffer;
          }
          const file=fs.openSync(targets[0],fs.OpenMode.WRITE_ONLY|fs.OpenMode.TRUNC);
          try { await fs.write(file.fd,output); } finally { fs.closeSync(file); }
        }
      }else if(e.kind==='share'){await NativeShare.shareLink(e.text || '',this.view.title,'知识工坊');}
      else if(e.kind==='link' && /^https?:\/\//i.test(e.url || '')){await AppGlobal.context?.startAbility({action:'ohos.want.action.viewData',entities:['entity.system.browsable'],uri:e.url});}
      else if(e.kind==='close'){this.onClose();return;}
    }catch(err){reply.status=0;reply.message=(err as Error).message || '连接失败，请重试';}
    reply.values=this.inputs;this.send(reply);
  }
  private click(a:KButton):void{clearTimeout(this.sliderTimer);this.send({type:'action',key:a.key,values:this.inputs});}
  private input(f:KField,value:string,live:boolean):void{
    this.inputs[f.id]=value;
    if(!live)return;
    clearTimeout(this.sliderTimer);
    this.sliderTimer=setTimeout(()=>this.send({type:'labInput',key:f.id,values:this.inputs}),55);
  }
  @Builder private entry(f:KField,lab:boolean){
    Column({space:4}){
      Text(f.label+(f.range?"　"+f.value:"")).fontSize(13).fontColor(Tokens.TEXT_SECONDARY)
      if(f.range){Slider({value:Number(f.value),min:f.min,max:f.max,step:f.step}).showTips(true).onChange((n:number)=>{this.input(f,String(n),lab);})}
      else if(f.options.length){
        Select(f.options.map((s:string):SelectOption=>({value:s}))).value(f.value).onSelect((i:number)=>{this.input(f,f.options[i],lab);})
      }else if(f.multiline){TextArea({text:f.value}).onChange((s:string)=>{this.inputs[f.id]=s;})}
      else{TextInput({text:f.value}).onChange((s:string)=>{this.inputs[f.id]=s;}).onSubmit(()=>this.input(f,this.inputs[f.id],lab))}
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder private card(c:KCard){
    Column({space:8}){
      if(c.title){Text(c.title).fontSize(c.style==='hero'?26:20).fontWeight(FontWeight.Bold)
        .fontFamily(c.style==='hero'?'serif':'sans-serif').fontColor(Tokens.TEXT_PRIMARY)}
      if(c.progress!==undefined){
        Progress({value:100*(c.progress||0),total:100,type:ProgressType.Linear}).color(Tokens.MIST_TEAL).width('100%')
      }
      ForEach(c.lines,(line:string,i:number)=>{
        Text(line).fontSize((c.lineStyles?.[i]?.startsWith('h')?22:16)*(this.view.scale||1))
          .fontWeight(c.lineStyles?.[i]?FontWeight.Bold:FontWeight.Normal)
          .fontFamily(c.lineStyles?.[i]?.startsWith('h')?'serif':c.style==='code'?'monospace':'sans-serif')
          .lineHeight((c.lineStyles?.[i]?.startsWith('h')?36:28)*(this.view.scale||1))
          .fontColor(Tokens.TEXT_PRIMARY).copyOption(CopyOptions.LocalDevice)
      },(s:string,i:number)=>i+'-'+s)
      if(c.cells?.length){
        Scroll(){Row({space:6}){ForEach(c.cells,(cell:KCell)=>{LessonCell({cell:cell})},(cell:KCell,i:number)=>i+'-'+cell.value)}}
          .scrollable(ScrollDirection.Horizontal).width('100%').padding(14).backgroundColor('#142d49').borderRadius(14)
      }
      ForEach(c.media,(m:KMedia)=>{KnowledgePicture({item:m,service:this.service})},(m:KMedia)=>m.path || m.svg || m.alt)
      if(c.graph.length){KnowledgeGraph({curves:c.graph})}
      if(c.table.length){Scroll(){Column(){ForEach(c.table,(row:string[])=>{Row(){ForEach(row,(v:string)=>{Text(v).width(100).padding(4).fontSize(14)},(v:string,i:number)=>i+'-'+v)}},(row:string[],i:number)=>i+'-'+row.join('|'))}}.scrollable(ScrollDirection.Horizontal).width('100%')}
      ForEach(c.fields,(f:KField)=>{this.entry(f,c.style==='lab')},(f:KField)=>f.id)
      Flex({wrap:FlexWrap.Wrap}){
        ForEach(c.buttons,(b:KButton)=>{Button(b.label,{buttonStyle:b.primary?ButtonStyleMode.EMPHASIZED:ButtonStyleMode.TEXTUAL})
          .margin({right:6,bottom:4}).onClick(()=>this.click(b))},(b:KButton)=>b.key)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(c.style==='prose'?20:16)
      .backgroundColor(c.style==='lab'||c.style==='sequence'?Tokens.TINT_BLUE:
        c.style==='hero'||c.style==='resume'?Tokens.TINT_TEAL:c.style==='prose'?Tokens.CARD_STRONG:Tokens.CARD)
      .borderRadius(c.style==='prose'?8:22)
  }
  build(){
    PageHeader({title:this.view.title,onBack:()=>{if(!this.back())this.onClose();}}){
      Column({space:8}){
        if(this.view.loading){LoadingProgress().width(26).height(26)}
        if(this.failure || this.view.message){Text(this.failure || this.view.message).fontColor(Tokens.TEXT_SECONDARY)}
        List({space:10,scroller:this.scroller}){ForEach(this.view.cards,(c:KCard)=>{ListItem(){this.card(c)}},(c:KCard,i:number)=>this.generation+'-'+i)}
          .width('100%').layoutWeight(1).opacity(this.ready?1:0)
          .scale({x:this.ready||!this.expand?1:0.94,y:this.ready||!this.expand?1:0.94})
          .onTouch((e:TouchEvent)=>{if(e.type===TouchType.Move)this.manual=true;})
          .onScrollIndex((first:number,last:number)=>{
            if(this.view.key.startsWith('article/') && first>=0 && last>=first){
              const visible=this.view.cards.slice(first,last+1).map((c:KCard)=>c.anchor||'');
              this.send({type:'viewport',manual:this.manual,key:visible[0],visible:visible,
                more:last>=this.view.cards.length-2,values:this.inputs});
            }
          }).onVisibleAreaChange([0.0,0.1],(visible:boolean)=>{this.send({type:visible?'resume':'pause'});})
      }.width('100%').height('100%')
    }
  }
}
