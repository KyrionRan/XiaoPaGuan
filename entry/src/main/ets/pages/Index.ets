import { photoUri, selectPhoto, cleanPhotos } from './Photo'
import { common } from '@kit.AbilityKit'
import { Turtle, Measure, Archive, today } from './Data'
import { Trend, color } from './Trend'

const accent = $r('app.color.pond_accent')
const tint = $r('app.color.pond_tint')
const danger = $r('app.color.pond_danger')
const green = '#087863'
const muted = $r('sys.color.font_secondary')
const paper = $r('sys.color.background_primary')
const surface = $r('sys.color.background_secondary')

@Styles function card() {
  .width('100%').padding(16).borderRadius(20).backgroundColor(paper)
}

@Entry
@Component
struct Index {
  private stack: NavPathStack = new NavPathStack()
  private archive:Archive = new Archive()
  @State list:Turtle[] = []
  @State tab:number = 0
  @State currentMonth:string = today().slice(0,7)
  @State saving:boolean = false
  @State detailYear:number = new Date().getFullYear()
  @State detailWeight:boolean = true
  @State selecting:boolean = false
  @State checkedCodes:string[] = []
  @State selected:number = 0
  @State draft:Turtle = new Turtle()
  @State measure:Measure = new Measure()
  @State lengthInput:string = ''
  @State weightInput:string = ''
  @State original:string = ''
  @State year:number = new Date().getFullYear()
  @State weight:boolean = true
  @State busy:boolean = true
  @State ready:boolean = false
  @State hiddenCodes:string[] = []
  @State revision:number = 0
  @State creating:boolean = false

  private contextOfPage():common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext
  }

  private toast(msg:string) {
    this.getUIContext().getPromptAction().showToast({message:msg})
  }

  onPageShow() {
    const month = today().slice(0,7)
    const previousYear = Number(this.currentMonth.slice(0,4))
    const year = Number(month.slice(0,4))
    if (this.year === previousYear || this.year > year) this.year = year
    this.currentMonth = month
  }

  async aboutToAppear() {
    this.busy = true
    try {
      this.list = await this.archive.open(this.contextOfPage())
      await cleanPhotos(this.contextOfPage(),this.list.map((t:Turtle)=>t.photo))
      this.ready = true
    } catch (e) {
      this.toast('无法打开本地档案')
    } finally {
      this.busy = false
    }
  }

  private current():Turtle {
    return this.list[this.selected] ?? new Turtle()
  }

  private async save(data:Turtle[], next:string, savedYear?:number) {
    if (this.busy) return
    this.busy = true
    this.saving = true
    try {
      const previousCode = this.current().code
      this.list = await this.archive.save(data)
      if (savedYear !== undefined) this.detailYear = savedYear
      this.currentMonth = today().slice(0,7)
      if (next === '恢复') {
        this.hiddenCodes = []
      } else if (next === '删除' || next === '批量删除') {
        const remaining = new Set<string>(this.list.map((t:Turtle)=>t.code))
        this.hiddenCodes = this.hiddenCodes.filter((code:string)=>remaining.has(code))
        this.endSelection()
      } else if (next === '返回' && previousCode !== this.current().code) {
        this.hiddenCodes = this.hiddenCodes.map((code:string)=>code === previousCode ? this.current().code : code)
      }
      // Rebuild cached destination content from the committed snapshot before returning.
      this.revision++
      if (next === '删除') {
        this.stack.clear()
        this.selected = 0
      } else if (next === '新增') {
        this.selected = this.list.length-1
        this.stack.replacePath({name:'档案详情'})
      } else if (next === '返回') {
        this.stack.pop()
      }
      this.toast(next==='删除'||next==='批量删除'?'档案已删除':'已保存')
      await cleanPhotos(this.contextOfPage(),this.list.map((t:Turtle)=>t.photo))
    } catch (e) {
      this.toast((e as Error).message)
    } finally {
      this.saving = false
      this.busy = false
    }
  }

  private confirm(title:string,message:string,action:()=>void) {
    this.getUIContext().showAlertDialog({
      title:title,message:message,
      primaryButton:{value:'取消',action:()=>{}},
      secondaryButton:{value:'确认',fontColor:accent,action:action}
    })
  }

  private async transfer(importing:boolean) {
    if (this.busy) return
    this.busy = true
    try {
      if (importing) {
        const data = await this.archive.read(this.contextOfPage())
        if (data.length) {
          const photos = new Map<string,string>()
          for (const t of this.list) photos.set(t.code,t.photo)
          for (const t of data) t.photo = photos.get(t.code) ?? ''
          this.confirm('恢复备份？','备份中有 '+data.length+' 只龟。将替换本机档案及记录，仅保留同编号的本机照片。其余照片将删除，无法从备份恢复。',()=>{
            this.save(data,'恢复')
          })
        }
      } else if (await this.archive.backup(this.contextOfPage(),this.list)) {
        this.toast('备份已导出')
      }
    } catch (e) {
      this.toast(importing?'导入失败：'+((e as Error).message||'无法选择文件'):'导出失败，请检查文件位置')
    } finally {
      this.busy = false
    }
  }

  private deleteProfile() {
    const t = this.current()
    this.confirm('删除档案「'+t.code+'」？','将同时删除该龟的照片和 '+t.history.length+' 条测量记录。删除后无法撤销。',()=>{
      this.save(this.list.filter((item:Turtle)=>item.code!==t.code),'删除')
    })
  }

  private endSelection() {
    this.selecting = false
    this.checkedCodes = []
  }

  onBackPress():boolean {
    if (this.saving) return true
    if (!this.selecting) return false
    this.endSelection()
    return true
  }

  private toggleProfile(code:string) {
    if (this.busy) return
    this.checkedCodes = this.checkedCodes.includes(code)
      ? this.checkedCodes.filter((item:string)=>item!==code) : this.checkedCodes.concat([code])
  }

  private deleteSelected() {
    if (this.busy || !this.checkedCodes.length) return
    const codes = new Set<string>(this.checkedCodes)
    let records = 0
    const keep = this.list.filter((t:Turtle)=>{
      if (!codes.has(t.code)) return true
      records += t.history.length
      return false
    })
    this.confirm('删除选中的 '+codes.size+' 份档案？',
      '将同时删除对应照片和 '+records+' 条测量记录。删除后无法撤销。',()=>{
        this.save(keep,'批量删除')
      })
  }

  private async pickPhoto(shoot:boolean) {
    if (this.busy) return
    this.busy = true
    const target = this.draft
    try {
      const name = await selectPhoto(this.contextOfPage(),shoot)
      if (name && target === this.draft) this.draft.photo = name
    } catch (e) {
      this.toast('照片处理失败，请检查图片和本机存储空间')
    } finally {
      this.busy = false
    }
  }

  private editProfile(add:boolean) {
    this.creating = add
    this.draft = add ? new Turtle() : JSON.parse(JSON.stringify(this.current())) as Turtle
    this.stack.pushPath({name:add?'添加龟':'编辑档案'})
  }

  private commitProfile() {
    const data = this.list.slice()
    this.draft.code = this.draft.code.trim()
    if (this.creating) data.push(this.draft)
    else data[this.selected] = this.draft
    this.save(data,this.creating?'新增':'返回')
  }

  private editMonth(m:Measure) {
    this.original = m.month
    this.lengthInput = m.mm ? String(m.mm) : ''
    this.weightInput = m.grams ? String(m.grams) : ''
    this.measure = JSON.parse(JSON.stringify(m)) as Measure
    if (!m.month) this.measure.month = today().slice(0,7)
    this.stack.pushPath({name:m.month?'编辑测量':'记录测量'})
  }

  private commitMonth(remove:boolean) {
    const data = JSON.parse(JSON.stringify(this.list)) as Turtle[]
    const t = data[this.selected]
    this.measure.mm = Number(this.lengthInput)
    this.measure.grams = Number(this.weightInput)
    const month = this.measure.month
    const exists = t.history.some((m:Measure)=>m.month === month && month !== this.original)
    t.history = t.history.filter((m:Measure)=>m.month !== this.original && (remove || m.month !== month))
    if (!remove) t.history.push(this.measure)
    const apply = () => {
      this.save(data,'返回',remove ? undefined : Number(month.slice(0,4)))
    }
    if (remove) this.confirm('删除测量？',this.original+' 的记录将被删除。',apply)
    else if (exists) this.confirm('替换已有记录？',month+' 已有测量数据，确认后将覆盖。',apply)
    else apply()
  }

  private chooseBirthYear() {
    const years:string[] = []
    const now = new Date().getFullYear()
    for (let year = now; year >= 1900; year--) years.push(year+'年')
    this.getUIContext().showTextPickerDialog({
      range:years, selected:Math.max(0,years.indexOf(this.draft.birth+'年')), canLoop:false,
      onAccept:(result:TextPickerResult)=>{
        this.draft.birth = String(result.value).slice(0,4)
      }
    })
  }

  private chooseMonth() {
    this.getUIContext().showDatePickerDialog({
      start:new Date(1900,0,1),end:new Date(),selected:new Date(this.measure.month+'-01T12:00:00'),
      mode:DatePickerMode.YEAR_AND_MONTH,
      onAccept:(v:DatePickerResult)=>{
        this.measure.month = String(v.year)+'-'+String((v.month??0)+1).padStart(2,'0')
      }
    })
  }

  @Builder
  action(label:string,callback:()=>void) {
    Button(label).width('100%').height(48).backgroundColor(green).fontColor(Color.White)
      .enabled(!this.busy).onClick(callback)
  }

  private chartYear(single:boolean):number {
    return single ? this.detailYear : this.year
  }

  private chartWeight(single:boolean):boolean {
    return single ? this.detailWeight : this.weight
  }

  private shiftYear(single:boolean,delta:number) {
    if (single) this.detailYear += delta
    else this.year += delta
  }

  private toggleCurve(code:string) {
    if (this.hiddenCodes.includes(code)) {
      this.hiddenCodes = this.hiddenCodes.filter((item:string)=>item !== code)
    } else {
      this.hiddenCodes = this.hiddenCodes.concat([code])
    }
  }

  @Builder
  chart(single:boolean) {
    Column({space:12}) {
      Row() {
        Text('生长趋势').fontSize(18).fontWeight(FontWeight.Medium)
        Blank()
        Button({type:ButtonType.Circle}) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontColor([accent]).fontSize(18)
        }.width(40).height(40).accessibilityText('上一年').backgroundColor(tint).enabled(this.chartYear(single)>1900).onClick(()=>{this.shiftYear(single,-1)})
        Text(this.chartYear(single)+' 年').fontSize(15).margin({left:10,right:10})
        Button({type:ButtonType.Circle}) {
          SymbolGlyph($r('sys.symbol.chevron_right')).fontColor([accent]).fontSize(18)
        }.width(40).height(40).accessibilityText('下一年').backgroundColor(tint).enabled(this.chartYear(single)<Number(this.currentMonth.slice(0,4))).onClick(()=>{this.shiftYear(single,1)})
      }.width('100%')
      Row() {
        Button('体重 (g)').layoutWeight(1).height(40).fontSize(14)
              .backgroundColor(this.chartWeight(single)===true?green:Color.Transparent)
              .fontColor(this.chartWeight(single)===true?Color.White:muted)
              .accessibilitySelected(this.chartWeight(single)===true)
              .onClick(()=>{ if (single) this.detailWeight=true
            else this.weight=true })
        Button('腹甲长度 (mm)').layoutWeight(1).height(40).fontSize(14)
              .backgroundColor(this.chartWeight(single)===false?green:Color.Transparent)
              .fontColor(this.chartWeight(single)===false?Color.White:muted)
              .accessibilitySelected(this.chartWeight(single)===false)
              .onClick(()=>{ if (single) this.detailWeight=false
            else this.weight=false })
      }.padding(4).borderRadius(24).backgroundColor(surface)
      ForEach([this.chartYear(single)+'-'+this.chartWeight(single)+'-'+this.revision+'-'+this.selected+'-'+(single?'':JSON.stringify(this.hiddenCodes))],(key:string)=>{
        Trend({overview:!single,hidden:single?[]:this.hiddenCodes,list:single?[this.current()]:this.list,year:this.chartYear(single),weight:this.chartWeight(single)})
      },(key:string)=>key)
      if (!single && this.list.length) {
        Row() {
          Text('显示 '+(this.list.length-this.hiddenCodes.length)+' / '+this.list.length).fontSize(13).fontColor(muted)
          Blank()
          Button('全选').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).fontSize(14)
            .enabled(this.hiddenCodes.length>0).onClick(()=>{this.hiddenCodes=[]})
          Button('清空选择').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).fontSize(14)
            .enabled(this.hiddenCodes.length<this.list.length)
            .onClick(()=>{this.hiddenCodes=this.list.map((t:Turtle)=>t.code)})
        }.width('100%')
        Flex({wrap:FlexWrap.Wrap}) {
          ForEach(this.list,(t:Turtle,i:number)=>{
            Row({space:6}) {
              Circle().width(10).height(10).fill(this.hiddenCodes.includes(t.code)?muted:color(i))
              Text(t.code).fontSize(13).maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis})
                .decoration({type:this.hiddenCodes.includes(t.code)?TextDecorationType.LineThrough:TextDecorationType.None})
            }.padding({left:10,right:10}).height(38).borderRadius(19).backgroundColor(surface)
              .opacity(this.hiddenCodes.includes(t.code)?0.5:1)
              .margin({right:6,bottom:6}).constraintSize({maxWidth:'96%'})
              .accessibilitySelected(!this.hiddenCodes.includes(t.code))
              .onClick(()=>this.toggleCurve(t.code))
          },(t:Turtle,i:number)=>i+":"+t.code)
        }.width('100%')
      }
    }.card()
  }

  @Builder
  profiles() {
    Column() {
      if (this.selecting) {
        Row() {
          Button('取消').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).onClick(()=>this.endSelection())
          Text('已选 '+this.checkedCodes.length+' / '+this.list.length).fontSize(16)
            .layoutWeight(1).textAlign(TextAlign.Center)
          Button(this.checkedCodes.length===this.list.length?'取消全选':'全选')
            .buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).onClick(()=>{
              this.checkedCodes = this.checkedCodes.length===this.list.length ? [] : this.list.map((t:Turtle)=>t.code)
            })
        }.width('100%').padding(8).enabled(!this.busy)
      } else {
        Row() {
          Text('共 '+this.list.length+' 只').fontSize(15).fontColor(muted)
          Blank()
          if (this.list.length) {
            Button('多选').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).onClick(()=>{this.selecting=true})
          }
          Button('＋ 添加龟').fontSize(15).backgroundColor(green).fontColor(Color.White)
            .onClick(()=>this.editProfile(true))
        }.width('100%').padding({left:20,right:16,top:12,bottom:8}).enabled(!this.busy)
      }
      Scroll() {
        Column({space:14}) {
          if (!this.list.length) {
            Column({space:8}) {
              this.avatar(64)
              Text('还没有龟档案').fontSize(17)
              Text('添加第一只龟，开始记录每月的成长').fontSize(14).fontColor(muted)
            }.card()
          }
          ForEach(this.list,(t:Turtle,i:number)=>{
            Row({space:12}) {
              if (this.selecting) {
                Checkbox().select(this.checkedCodes.includes(t.code)).selectedColor(green)
                  .hitTestBehavior(HitTestMode.None)
              }
              if (t.photo) {
                Image(photoUri(this.contextOfPage(),t.photo)).width(this.selecting?42:52).height(this.selecting?42:52).borderRadius(16)
                  .objectFit(ImageFit.Cover)
              } else {
                this.avatar(this.selecting?42:52)
              }
              Column({space:6}) {
                Text(t.code).fontWeight(FontWeight.Bold).fontSize(17).maxLines(1).textOverflow({overflow:TextOverflow.Ellipsis})
                Text((t.sex==='未知'?'性别未知':t.sex)+' · '+(t.mark||t.source||'暂无特征')).fontColor(muted)
                  .fontSize(13).maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis})
              }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              Column({space:5}) {
                Text(t.history.length?t.history[0].grams+' g':'待测量').fontWeight(FontWeight.Medium)
                  .fontColor(t.history.length?accent:muted).fontSize(16)
                if (t.history.length) {
                  Text(t.history[0].mm+' mm').fontSize(14).fontColor(muted)
                }
              }.alignItems(HorizontalAlign.End)
              if (!this.selecting) {
                this.chevron()
              }
            }.card().padding(12).backgroundColor(this.checkedCodes.includes(t.code)?tint:paper).onClick(()=>{
              if (this.busy) return
              if (this.selecting) {
                this.toggleProfile(t.code)
                return
              }
              this.selected=i
              this.stack.pushPath({name:'档案详情'})
            })
          },(t:Turtle,i:number)=>i+":"+JSON.stringify(t))
        }.padding({left:16,right:16,top:6,bottom:16}).width('100%')
      }.align(Alignment.Top).layoutWeight(1).width('100%')
      if (this.selecting) {
        Button('删除所选（'+this.checkedCodes.length+'）').height(46).width('90%')
          .backgroundColor('#C53232').fontColor(Color.White).margin({top:8,bottom:8})
          .enabled(!this.busy && this.checkedCodes.length>0).onClick(()=>this.deleteSelected())
      }
    }.height('100%').width('100%')
  }

  @Builder
  info(label:string,value:string) {
    Row({space:12}) {
      Text(label).fontColor(muted).width(84)
      Text(value||'未填写').layoutWeight(1).textAlign(TextAlign.End)
    }.width('100%').constraintSize({minHeight:40})
  }

  @Builder
  detail() {
    Column({space:16}) {
      Column({space:4}) {
        Row() {
          if (!this.current().photo) {
            this.avatar(44)
          }
          Text(this.current().code).margin({left:this.current().photo?0:10}).fontSize(24).fontWeight(FontWeight.Bold).layoutWeight(1)
          Button('编辑').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).onClick(()=>this.editProfile(false))
        }.width('100%')
        if (this.current().photo) {
          Image(photoUri(this.contextOfPage(),this.current().photo)).width('100%').height(224)
            .objectFit(ImageFit.Contain).borderRadius(14).backgroundColor(surface)
        }
        this.info('特征',this.current().mark)
        this.info('来源',this.current().source)
        this.info('出生年',this.current().birth ? this.current().birth+'年' : '')
        this.info('性别',this.current().sex)
        this.info('身价',this.current().price?'¥ '+this.current().price:'')
      }.card()
      Column({space:14}) {
        Row() {
          Text('最新测量').fontSize(18).fontWeight(FontWeight.Medium)
          Blank()
          Text(this.current().history[0]?.month??'暂无记录').fontColor(muted).fontSize(14)
        }.width('100%')
        Row() {
          Column({space:6}) {
            Text('腹甲长度 (mm)').fontSize(14).fontColor(muted)
            Text(String(this.current().history[0]?.mm??'—')).fontSize(26).fontWeight(FontWeight.Bold)
          }.layoutWeight(1)
          Divider().vertical(true).height(42)
          Column({space:6}) {
            Text('体重 (g)').fontSize(14).fontColor(muted)
            Text(String(this.current().history[0]?.grams??'—')).fontSize(26).fontWeight(FontWeight.Bold)
          }.layoutWeight(1)
        }.width('100%')
        Divider()
        Row() {
          Text('每月记录与趋势')
          Blank()
          Text(this.current().history.length+' 条').fontColor(muted).margin({right:8})
          this.chevron()
        }.width('100%').height(40).onClick(()=>{
          this.detailYear=Number(this.current().history[0]?.month.slice(0,4)??this.currentMonth.slice(0,4))
          this.stack.pushPath({name:'生长记录'})
        })
      }.card()
      this.action('记录测量',():void=>this.editMonth(new Measure()))
      Button('删除档案').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(danger)
        .enabled(!this.busy).onClick(()=>this.deleteProfile())
    }.padding(16)
  }

  @Builder
  historyPage() {
    Column({space:14}) {
      this.chart(true)
      this.action('＋ 记录测量',():void=>this.editMonth(new Measure()))
      Column() {
        Row() {
          Text('全部月份').layoutWeight(1).fontColor(muted)
          Text('腹甲 (mm)').layoutWeight(1).fontColor(muted)
          Text('体重 (g)').layoutWeight(1).fontColor(muted)
        }.height(40)
        ForEach(this.current().history,(m:Measure)=>{
          Divider()
          Row() {
            Text(m.month).layoutWeight(1)
            Text(String(m.mm)).layoutWeight(1)
            Row() {
              Text(String(m.grams)).layoutWeight(1)
              this.chevron()
            }.layoutWeight(1)
          }.height(52).onClick(()=>this.editMonth(m))
        },(m:Measure)=>JSON.stringify(m))
      }.card()
    }.padding(16)
  }

  @Builder
  field(title:string,value:string,hint:string,change:(s:string)=>void,numeric:boolean) {
    Column({space:8}) {
      Text(title).fontSize(14).fontColor(muted).padding({left:8})
      TextInput({text:value,placeholder:hint}).type(numeric?InputType.NUMBER_DECIMAL:InputType.Normal)
        .height(48).borderRadius(14).backgroundColor(surface).fontSize(16).caretColor(accent)
        .onChange(change)
    }.alignItems(HorizontalAlign.Start)
  }

  @Builder
  profileForm() {
    Column({space:18}) {
      Column({space:16}) {
        Text('档案照片').width('100%').fontSize(18).fontWeight(FontWeight.Medium)
        if (this.draft.photo) {
          Image(photoUri(this.contextOfPage(),this.draft.photo)).width('100%').height(180)
            .objectFit(ImageFit.Contain).borderRadius(14).backgroundColor(surface)
        }
        Row({space:8}) {
          Button('从相册选').backgroundColor(tint).fontColor(accent).height(44).layoutWeight(1)
            .onClick(()=>this.pickPhoto(false))
          Button('拍照').backgroundColor(tint).fontColor(accent).height(44).layoutWeight(1)
            .onClick(()=>this.pickPhoto(true))
          if (this.draft.photo) {
            Button('移除').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(danger)
              .onClick(()=>{this.draft.photo=''})
          }
        }.width('100%').enabled(!this.busy)
        Text('每只龟可保存一张照片，仅存本机，不随备份导出。').fontSize(13).fontColor(muted)
      }.card()
      Column({space:16}) {
        Text('基本信息').width('100%').fontSize(18).fontWeight(FontWeight.Medium)
        this.field('编号 *',this.draft.code,'唯一编号，如 A01',(s:string)=>{this.draft.code=s},false)
        this.field('特征',this.draft.mark,'建议 15 字以内',(s:string)=>{this.draft.mark=s},false)
        this.field('来源',this.draft.source,'如自繁、朋友赠送、购买',(s:string)=>{this.draft.source=s},false)
        Row() {
          Text('出生年')
          Blank()
          Button(this.draft.birth ? this.draft.birth+'年' : '选择年份').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).onClick(()=>this.chooseBirthYear())
          if (this.draft.birth) {
            Button('清除').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).onClick(()=>{this.draft.birth=''})
          }
        }.width('100%')
        Row() {
          Text('性别').margin({right:20})
          Row() {
            Button('未知').layoutWeight(1).height(40).fontSize(14)
              .backgroundColor(this.draft.sex==='未知'?green:Color.Transparent)
              .fontColor(this.draft.sex==='未知'?Color.White:muted)
              .accessibilitySelected(this.draft.sex==='未知')
              .onClick(()=>{ this.draft.sex='未知' })
            Button('公').layoutWeight(1).height(40).fontSize(14)
              .backgroundColor(this.draft.sex==='公'?green:Color.Transparent)
              .fontColor(this.draft.sex==='公'?Color.White:muted)
              .accessibilitySelected(this.draft.sex==='公')
              .onClick(()=>{ this.draft.sex='公' })
            Button('母').layoutWeight(1).height(40).fontSize(14)
              .backgroundColor(this.draft.sex==='母'?green:Color.Transparent)
              .fontColor(this.draft.sex==='母'?Color.White:muted)
              .accessibilitySelected(this.draft.sex==='母')
              .onClick(()=>{ this.draft.sex='母' })
          }.layoutWeight(1).backgroundColor(surface).borderRadius(24).padding(4)
        }.width('100%')
        this.field('身价（元）',this.draft.price,'选填',(s:string)=>{this.draft.price=s},true)
      }.card()
      this.action('保存档案',():void=>this.commitProfile())
    }.padding(16)
  }

  @Builder
  measureForm() {
    Column({space:18}) {
      Column({space:16}) {
        Row() {
          SymbolGlyph($r('sys.symbol.calendar')).fontSize(20).fontColor([accent]).margin({right:10})
          Text('测量月份')
          Blank()
          Button(this.measure.month+'  ›').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent).onClick(()=>this.chooseMonth())
        }.width('100%')
        this.field('腹甲长度 (mm)',this.lengthInput,'请输入毫米数',(s:string)=>{this.lengthInput=s},true)
        this.field('体重 (g)',this.weightInput,'请输入克数',(s:string)=>{this.weightInput=s},true)
      }.card()
      this.action('保存测量',():void=>this.commitMonth(false))
      if (this.original) {
        Button('删除这条记录').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(danger)
          .onClick(()=>this.commitMonth(true))
      }
    }.padding(16)
  }

  @Builder
  destination(name:string) {
    NavDestination() {
      Scroll() {
        Column() {
          if (name==='档案详情'||name==='生长记录') {
            ForEach([this.revision],(version:number)=>{
              if (name==='档案详情') {
                this.detail()
              } else {
                this.historyPage()
              }
            },(version:number)=>String(version))
          } else if (name==='添加龟'||name==='编辑档案') {
            this.profileForm()
          } else {
            this.measureForm()
          }
        }.width('100%')
      }.align(Alignment.Top).height('100%')
    }.title(name).backgroundColor(surface).onBackPressed(()=>this.saving)
  }

  private measured():number {
    const month = this.currentMonth
    return this.list.filter((t:Turtle)=>t.history[0]?.month===month).length
  }

  @Builder
  summaryNumber(label:string,value:number) {
    Column({space:4}) {
      Text(String(value)).fontSize(24).fontWeight(FontWeight.Bold)
      Text(label).fontSize(13).fontColor(muted)
    }.layoutWeight(1)
  }

  @Builder
  monthSummary(total:number,measured:number) {
    Column({space:16}) {
      Row({space:14}) {
        Stack() {
          Progress({value:measured,total:total,type:ProgressType.Ring})
            .width(68).height(68).style({strokeWidth:6}).color(accent).backgroundColor(tint)
          Text(Math.floor(100*measured/total)+'%').fontWeight(FontWeight.Bold)
            .fontColor(accent).fontSize(15)
        }
        Column({space:5}) {
          Text(Number(this.currentMonth.slice(5))+' 月测量进度').fontSize(18).fontWeight(FontWeight.Medium)
          Text(measured===total?'本月已全部测量':'还有 '+(total-measured)+' 只待测量')
            .fontSize(14).fontColor(muted)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        this.chevron()
      }.width('100%')
      Divider()
      Row() {
        this.summaryNumber('全部档案',total)
        Divider().vertical(true).height(28)
        this.summaryNumber('本月已测',measured)
        Divider().vertical(true).height(28)
        this.summaryNumber('待测量',total-measured)
      }.width('100%')
    }.card().onClick(()=>{this.tab=1}).accessibilityDescription('查看全部档案')
  }

  @Builder
  overview() {
    Scroll() {
      Column({space:12}) {
        if (this.list.length) {
          // Cached tabs must also refresh when a restore keeps the same number of profiles.
          ForEach([this.currentMonth+'-'+this.revision],(key:string)=>{
            this.monthSummary(this.list.length,this.measured())
          },(key:string)=>key)
          this.chart(false)
        } else {
          Column({space:16}) {
            this.avatar(88)
            Text('记录第一只龟的成长').fontSize(21).fontWeight(FontWeight.Bold)
            Text('建好档案后，按月记录体重和腹甲长度，就能在这里查看生长趋势。')
              .fontSize(15).lineHeight(23).fontColor(muted).textAlign(TextAlign.Center)
            this.action('添加第一只龟',():void=>this.editProfile(true))
            Button('从备份恢复').buttonStyle(ButtonStyleMode.TEXTUAL).fontColor(accent)
              .onClick(()=>{this.tab=2})
          }.card()
        }
      }.width('100%').padding(16)
    }.align(Alignment.Top).height('100%')
  }

  @Builder
  avatar(size:number) {
    Image($r('app.media.turtle')).width(size).height(size).padding(size*0.16)
      .borderRadius(size*0.3).backgroundColor(tint)
  }

  @Builder
  chevron() {
    SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([muted])
  }

  @Builder
  backupRow(importing:boolean) {
    Row({space:12}) {
      SymbolGlyph(importing?$r('sys.symbol.arrow_down_to_line'):$r('sys.symbol.arrow_up_to_line'))
        .fontSize(21).fontColor([accent]).padding(10).backgroundColor(tint).borderRadius(14)
      Column({space:4}) {
        Text(importing?'导入备份':'导出备份').fontSize(17)
        Text(importing?'从 JSON 文件恢复档案':this.list.length?'保存 '+this.list.length+' 份档案及测量记录':'暂无可导出的档案')
          .fontSize(13).fontColor(muted)
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      this.chevron()
    }.width('100%').constraintSize({minHeight:72})
      .opacity(importing||this.list.length?1:0.55)
      .enabled(!this.busy && (importing||this.list.length>0)).onClick(()=>this.transfer(importing))
  }

  @Builder
  settings() {
    Scroll() {
      Column({space:10}) {
        Text('数据管理').fontSize(15).fontColor(muted).padding({left:12})
        Column() {
          this.backupRow(false)
          Divider().margin({left:52}).width('80%')
          this.backupRow(true)
        }.card().padding({left:16,right:16,top:4,bottom:4})
        Text('照片仅保存在本机。导入会替换全部档案，并删除没有匹配编号的照片。')
          .fontSize(14).lineHeight(22).fontColor(muted).padding({left:12,right:12})
      }.alignItems(HorizontalAlign.Start).padding(16).width('100%')
    }.align(Alignment.Top).height('100%')
  }

  @Builder
  tabLabel(index:number,label:string,icon:Resource) {
    Column({space:4}) {
      SymbolGlyph(icon).fontSize(23).fontColor([this.tab===index?accent:muted])
      Text(label).fontSize(12).fontColor(this.tab===index?accent:muted)
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
  }

  build() {
    Navigation(this.stack) {
      if (this.ready) {
        Tabs({barPosition:BarPosition.End,index:this.tab}) {
          TabContent() {
            this.overview()
          }.tabBar(this.tabLabel(0,'概览',this.tab===0?$r('sys.symbol.house_fill'):$r('sys.symbol.house')))
          TabContent() {
            this.profiles()
          }.tabBar(this.tabLabel(1,'档案',this.tab===1?$r('sys.symbol.folder_fill'):$r('sys.symbol.folder')))
          TabContent() {
            this.settings()
          }.tabBar(this.tabLabel(2,'设置',this.tab===2?$r('sys.symbol.gearshape_fill'):$r('sys.symbol.gearshape')))
        }.onChange((i:number)=>{this.tab=i; if (i!==1) this.endSelection()}).barHeight(60).barBackgroundColor(paper)
          .width('100%').height('100%')
      } else if (this.busy) {
        LoadingProgress().width(40)
      } else {
        Button('重新打开数据库').onClick(()=>this.aboutToAppear())
      }
    }.title(this.tab===0?'小爬馆':this.tab===1?'档案':'设置').hideBackButton(true)
      .titleMode(NavigationTitleMode.Mini).mode(NavigationMode.Stack)
      .navDestination(this.destination).backgroundColor(surface)
  }
}