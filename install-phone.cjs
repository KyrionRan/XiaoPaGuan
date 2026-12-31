const { spawnSync } = require('node:child_process')
const fs = require('node:fs')
const path = require('node:path')
const studio = process.env.STUDIO || 'C:\\Program Files\\Huawei\\DevEco Studio'
const hdc = path.join(studio, 'sdk/default/openharmony/toolchains/hdc.exe')
process.env.DEVECO_SDK_HOME = path.join(studio, 'sdk')
process.env.JAVA_HOME = path.join(studio, 'jbr')
process.env.Path = [path.join(studio, 'jbr/bin'), path.dirname(process.execPath), process.env.Path].join(';')
const hvigor = path.join(studio, 'tools/hvigor/bin/hvigorw.js')
const hap = path.join(__dirname, 'entry/build/default/outputs/default/entry-default-signed.hap')

function run(program, args) {
  const result = spawnSync(program, args, { cwd: __dirname, encoding: 'utf8', maxBuffer: 16*1024*1024 })
  if (result.error) throw result.error
  const log = result.stdout + '\n' + result.stderr
  if (result.status !== 0) throw Error(log)
  return log
}

function phone() {
  const devices = run(hdc, ['list', 'targets', '-v']).split(/\r?\n/)
    .map(line => line.trim().split(/\s+/))
    .filter(parts => /^USB$/i.test(parts[1]) && /^Connected$/i.test(parts[2]))
  if (devices.length !== 1) throw Error('请只连接一台 USB 真机，并在手机上允许 USB 调试。已忽略模拟器和网络设备。')
  return devices[0][0]
}

function install() {
  const id = phone()
  const local = path.join(__dirname, '.sign/sign-config.json5')
  const config = fs.readFileSync(fs.existsSync(local) ? local : path.join(__dirname, 'build-profile.json5'), 'utf8')
  if (!/["']?signingConfigs["']?\s*:\s*\[\s*\{/.test(config)) {
    throw Error('未配置签名。请在 DevEco Studio 的 Signing Configs 中为手机生成调试签名并保存。')
  }
  console.log('正在本地构建小爬馆 Release HAP…')
  const build = run(process.execPath, [hvigor, '--mode', 'module', '-p', 'module=entry@default',
    '-p', 'product=default', '-p', 'buildMode=release', 'assembleHap', '--no-daemon'])
  if (!/BUILD SUCCESSFUL/i.test(build) || /skip sign/i.test(build) || !fs.existsSync(hap)) {
    throw Error(build + '\n没有生成已签名的 HAP，已停止安装。')
  }
  if (phone() !== id) throw Error('连接的设备已改变，请重新运行。')
  const output = run(hdc, ['-t', id, 'install', '-r', hap])
  if (!/install.*success/i.test(output) || /\[Fail\]|install.*failed/i.test(output)) throw Error(output)
  console.log('小爬馆安装成功。可断开数据线，从手机桌面打开。')
}

try {
  install()
} catch (error) {
  console.error(error.message)
  process.exitCode = 1
}
