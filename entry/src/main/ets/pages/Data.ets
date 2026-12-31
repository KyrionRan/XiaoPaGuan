import { relationalStore } from '@kit.ArkData'
import { common } from '@kit.AbilityKit'
import { fileIo as fs, picker } from '@kit.CoreFileKit'
import { util } from '@kit.ArkTS'
import { BusinessError } from '@kit.BasicServicesKit'

export class Measure {
  month: string = ''
  grams: number = 0
  mm: number = 0
}

export class Turtle {
  code: string = ''
  mark: string = ''
  source: string = ''
  photo: string = ''
  birth: string = ''
  sex: string = '未知'
  price: string = ''
  history: Measure[] = []
}

export function today(): string {
  const d = new Date()
  return d.getFullYear() + '-' + String(d.getMonth()+1).padStart(2,'0') + '-' + String(d.getDate()).padStart(2,'0')
}

export function positive(n: number): boolean {
  return Number.isFinite(n) && n > 0
}

export function validate(t: Turtle, currentMonth:string = today().slice(0,7)) {
  if (![t.code,t.mark,t.source,t.birth,t.sex,t.price].every((s:string) => typeof s === 'string') ||
    !t.code.trim() || t.code !== t.code.trim() || !Array.isArray(t.history)) {
    throw new Error('请检查编号和档案格式')
  }
  // 旧版档案和备份使用 YYYY-MM-DD。
  if (/^\d{4}-\d{2}-\d{2}$/.test(t.birth) && Number.isFinite(Date.parse(t.birth)) &&
    new Date(t.birth).toISOString().slice(0,10) === t.birth) {
    t.birth = t.birth.slice(0,4)
  }
  if (t.birth && (!/^\d{4}$/.test(t.birth) || t.birth > currentMonth.slice(0,4) || t.birth < '1900')) {
    throw new Error('出生年须在 1900 年至今年之间')
  }
  if (t.price && (!/^\d+(\.\d{1,2})?$/.test(t.price) || !Number.isFinite(Number(t.price)))) {
    throw new Error('身价应为非负金额，最多两位小数')
  }
  const months = new Set<string>()
  for (const m of t.history) {
    if (typeof m.month === 'string' && m.month > currentMonth) {
      throw new Error('测量月份 '+m.month+' 晚于设备当前月份 '+currentMonth)
    }
    if (typeof m.month !== 'string' || !/^\d{4}-(0[1-9]|1[012])$/.test(m.month) ||
      m.month.slice(0,4) < t.birth || months.has(m.month)) {
      throw new Error('测量月份不能早于出生年、晚于本月或重复')
    }
    if (!positive(m.mm) || !positive(m.grams)) throw new Error('长度和体重须为正数')
    months.add(m.month)
  }
  t.history.sort((a:Measure,b:Measure) => b.month.localeCompare(a.month))
}

export function decode(raw: string): Turtle[] {
  const list = JSON.parse(raw) as Turtle[]
  if (!Array.isArray(list)) throw new Error('请选择小爬馆导出的 JSON 文件')
  const currentMonth = today().slice(0,7)
  const codes = new Set<string>()
  for (const t of list) {
    try {
      if (t.source === undefined) t.source = ''
      if (typeof t.photo !== 'string' || !/^[a-f0-9-]{36}\.jpg$/i.test(t.photo)) t.photo = ''
      validate(t,currentMonth)
    } catch (err) {
      throw new Error('第 '+(codes.size+1)+' 份档案：'+((err instanceof TypeError)?'字段格式错误':(err as Error).message))
    }
    if (codes.has(t.code)) throw new Error('编号重复，请更换编号')
    codes.add(t.code)
  }
  return list
}

export function backupText(list:Turtle[]):string {
  return JSON.stringify(list,['code','mark','source','birth','sex','price','history','month','grams','mm'],2)
}

export class Archive {
  private db?: relationalStore.RdbStore
  async open(ctx: common.UIAbilityContext): Promise<Turtle[]> {
    const db = await relationalStore.getRdbStore(ctx, { name:'turtles.db', securityLevel:relationalStore.SecurityLevel.S1 })
    await db.executeSql('CREATE TABLE IF NOT EXISTS turtles (seq INTEGER PRIMARY KEY, code TEXT UNIQUE, profile TEXT NOT NULL)')
    const rows = await db.querySql('SELECT profile FROM turtles ORDER BY seq')
    const data: string[] = []
    try {
      while (rows.goToNextRow()) data.push(rows.getString(0))
    } finally {
      rows.close()
    }
    const list = decode('[' + data.join(',') + ']')
    this.db = db
    return list
  }

  async save(list:Turtle[]): Promise<Turtle[]> {
    const db = this.db
    if (!db) throw new Error('数据库未就绪')
    const checked = decode(JSON.stringify(list))
    db.beginTransaction()
    try {
      await db.executeSql('DELETE FROM turtles')
      for (const t of checked) {
        await db.executeSql('INSERT INTO turtles(code,profile) VALUES (?,?)',[t.code,JSON.stringify(t)])
      }
      db.commit()
      return checked
    } catch (err) {
      db.rollBack()
      throw new Error('保存失败，请检查存储空间')
    }
  }

  async backup(ctx:common.UIAbilityContext,list:Turtle[]):Promise<boolean> {
    const paths = await new picker.DocumentViewPicker(ctx).save({newFileNames:['小爬馆-'+today()+'.json']})
    if (!paths.length) return false
    const file = await fs.open(paths[0],fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC)
    try {
      const bytes = new util.TextEncoder().encodeInto(backupText(list))
      let offset = 0
      while (offset < bytes.byteLength) {
        const end = Math.min(offset+262144,bytes.byteLength)
        const written = await fs.write(file.fd,bytes.buffer.slice(bytes.byteOffset+offset,bytes.byteOffset+end))
        if (written <= 0) throw new Error('备份未写入完整')
        offset += written
      }
      return true
    } finally {
      await fs.close(file)
    }
  }

  async read(ctx:common.UIAbilityContext):Promise<Turtle[]> {
    const paths = await new picker.DocumentViewPicker(ctx).select({maxSelectNumber:1})
    if (!paths.length) return []
    let raw = ''
    try {
      const file = await fs.open(paths[0],fs.OpenMode.READ_ONLY)
      try {
        const decoder = util.TextDecoder.create('utf-8')
        const buffer = new ArrayBuffer(65536)
        let count = await fs.read(file.fd,buffer)
        while (count > 0) {
          raw += decoder.decodeToString(new Uint8Array(buffer,0,count),{stream:true})
          count = await fs.read(file.fd,buffer)
        }
        raw += decoder.decodeToString(new Uint8Array(0),{stream:false})
      } finally {
        await fs.close(file)
      }
    } catch (e) {
      throw new Error('无法读取所选文件，请先保存到本机。错误码 '+((e as BusinessError).code??'未知'))
    }
    if (!raw.trim()) throw new Error('所选文件为空')
    let list:Turtle[] = []
    try {
      list = decode(raw.replace(/^\uFEFF/, ''))
    } catch (e) {
      if (e instanceof SyntaxError) throw new Error('JSON 格式错误，请检查文件是否完整且为 UTF-8 编码')
      throw new Error((e as Error).message)
    }
    for (const t of list) t.photo = ''
    if (!list.length) throw new Error('备份为空，已取消导入')
    return list
  }
}