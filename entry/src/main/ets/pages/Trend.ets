import { Turtle, Measure } from './Data'

export function color(i:number): string {
  return ['#087B68','#DF7637','#5575C1','#B75080','#81952A','#8257BB','#148BA9'][i%7]
}

class Reading {
  code:string
  index:number
  value:number
  constructor(code:string,index:number,value:number) {
    this.code = code
    this.index = index
    this.value = value
  }
}

@Component
export struct Trend {
  list:Turtle[] = []
  overview:boolean = false
  hidden:string[] = []
  year:number = 0
  weight:boolean = true
  @State month:number = 0
  @State readings:Reading[] = []
  private hasData:boolean = false
  private left:number = 50

  private selectMonth(x:number) {
    const width = this.pen.width-this.left-12
    if (!this.hasData || width<=0 || x<this.left-10) return
    const month = Math.min(12,Math.max(1,1+Math.round((x-this.left)*11/width)))
    this.month = this.month===month ? 0 : month
    const key = this.year+'-'+String(month).padStart(2,'0')
    const excluded = new Set<string>(this.hidden)
    const rows:Reading[] = []
    this.list.forEach((t:Turtle,i:number)=>{
      if (excluded.has(t.code)) return
      const item = t.history.find((m:Measure)=>m.month===key)
      if (item) rows.push(new Reading(t.code,i,this.value(item)))
    })
    this.readings = rows
    this.draw()
  }

  private pen:CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true))

  private value(m:Measure):number {
    return this.weight ? m.grams : m.mm
  }

  private draw() {
    const c = this.pen
    const w = c.width
    const h = c.height
    c.clearRect(0,0,w,h)
    let peak = 0
    const excluded = new Set<string>(this.hidden)
    const series = this.list.map((t:Turtle):Measure[] => excluded.has(t.code) ? [] : t.history.filter((m:Measure) => Number(m.month.slice(0,4)) === this.year))
    series.forEach((items:Measure[]) => items.forEach((m:Measure) => {
      peak = Math.max(peak,this.value(m))
    }))
    c.font = '12vp sans-serif'
    const context = this.getUIContext().getHostContext()
    const axis = context?.resourceManager.getColorSync($r('app.color.pond_axis').id) ?? 0x536762
    c.fillStyle = '#' + (axis & 0xFFFFFF).toString(16).padStart(6,'0')
    c.textAlign = 'center'
    this.hasData = peak>0
    if (!peak) {
      c.fillText(this.list.length && excluded.size===this.list.length ? '点击下方编号显示曲线' :
        excluded.size ? '所选龟在这一年没有记录' : '这一年还没有测量记录',w/2,h/2)
      return
    }
    const left = this.left
    const step = (w-left-12)/11
    const top = 14
    const height = h-43
    const target = this.overview ? 10 : 5
    const base = Math.pow(10,Math.floor(Math.log10(peak/target)))
    const interval = Math.ceil(peak/target/base*2)*base/2
    const count = Math.ceil(peak/interval-1e-10)
    peak = count*interval
    for (let i=0;i<=count*2;i++) {
      const major = i%2===0
      const y = top + height*i/(2*count)
      c.strokeStyle = major ? '#91ABA5' : '#A9BDB8'
      c.globalAlpha = major ? 0.6 : 0.28
      c.lineWidth = 1
      c.beginPath()
      c.moveTo(left,y)
      c.lineTo(w-12,y)
      c.stroke()
      c.globalAlpha = 1
      if (major) c.fillText(String(Number(((count-i/2)*interval).toPrecision(8))),23,y+4,43)
    }
    if (this.month) {
      const x = left+(this.month-1)*step
      c.strokeStyle = '#087B68'
      c.lineWidth = 1.5
      c.beginPath()
      c.moveTo(x,top)
      c.lineTo(x,top+height)
      c.stroke()
    }
    for (let i=0;i<12;i++) c.fillText(String(i+1),left+i*step,h-8)
    series.forEach((items:Measure[],index:number) => {
      c.strokeStyle = color(index)
      c.fillStyle = color(index)
      c.lineWidth = 2
      c.beginPath()
      items.forEach((m:Measure,i:number) => {
        const x = left+(Number(m.month.slice(5))-1)*step
        const y = top+height*(1-this.value(m)/peak)
        if (i===0) c.moveTo(x,y)
        else c.lineTo(x,y)
      })
      c.stroke()
      items.forEach((m:Measure) => {
        c.beginPath()
        c.arc(left+(Number(m.month.slice(5))-1)*step,top+height*(1-this.value(m)/peak),3.5,0,Math.PI*2)
        c.fill()
      })
    })
  }

  build() {
    Column({space:6}) {
      Canvas(this.pen).width('100%').height(this.overview?320:180).onReady(() => this.draw())
        .onAreaChange(() => { if (this.pen.width>0) this.draw() })
        .onClick((event:ClickEvent)=>this.selectMonth(event.x))
      if (this.month) {
        Row() {
          Text(this.year+' 年 '+this.month+' 月'+(this.readings.length?'':' · 暂无记录')).fontSize(15)
          Blank()
          Button('收起').buttonStyle(ButtonStyleMode.TEXTUAL).onClick(()=>{
            this.month=0
            this.draw()
          })
        }.width('100%')
        ForEach(this.readings,(row:Reading)=>{
          Row({space:8}) {
            Circle().width(9).height(9).fill(color(row.index))
            Text(row.code).layoutWeight(1).fontSize(14)
            Text(row.value+(this.weight?' g':' mm')).fontSize(15).fontWeight(FontWeight.Medium)
          }.width('100%').padding({top:3,bottom:3})
        },(row:Reading)=>JSON.stringify(row))
      } else {
        Text('点击图表查看对应月份的数值').fontSize(12).fontColor($r('sys.color.font_secondary'))
      }
    }.width('100%')
  }
}