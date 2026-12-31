import { common } from '@kit.AbilityKit'
import { camera, cameraPicker } from '@kit.CameraKit'
import { photoAccessHelper } from '@kit.MediaLibraryKit'
import { fileIo as fs, fileUri } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import { util } from '@kit.ArkTS'

export function photoUri(ctx:common.UIAbilityContext,name:string):string {
  return fileUri.getUriFromPath(ctx.filesDir+'/portraits/'+name)
}

export async function cleanPhotos(ctx:common.UIAbilityContext,keep:string[]) {
  const dir = ctx.filesDir+'/portraits'
  try {
    const names = await fs.listFile(dir)
    const used = new Set<string>(keep)
    for (const name of names) {
      if (/^[a-f0-9-]{36}\.jpg$/i.test(name) && !used.has(name)) await fs.unlink(dir+'/'+name)
    }
  } catch (_) {
    // Missing directory or a busy file can be retried at next launch.
  }
}

async function compress(src:image.ImageSource):Promise<ArrayBuffer> {
  const info = await src.getImageInfo()
  let angle = 0
  try {
    const orientation = await src.getImageProperty(image.PropertyKey.ORIENTATION)
    if (orientation === 'Right-top' || orientation === '6') angle = 90
    if (orientation === 'Bottom-right' || orientation === '3') angle = 180
    if (orientation === 'Left-bottom' || orientation === '8') angle = 270
  } catch (_) {
    // Images without EXIF use their native orientation.
  }
  const packer = image.createImagePacker()
  try {
    for (const side of [1280,960,720,512]) {
      const scale = Math.min(1,side/Math.max(info.size.width,info.size.height))
      const pixels = await src.createPixelMap({editable:true, desiredSize:{
        width:Math.max(1,Math.round(info.size.width*scale)),
        height:Math.max(1,Math.round(info.size.height*scale))
      }})
      try {
        if (angle) await pixels.rotate(angle)
        const data = await packer.packToData(pixels,{format:'image/jpeg',quality:82})
        if (data.byteLength <= 512*1024) return data
      } finally {
        await pixels.release()
      }
    }
    throw new Error('照片过大')
  } finally {
    await packer.release()
  }
}

export async function selectPhoto(ctx:common.UIAbilityContext,shoot:boolean):Promise<string> {
  const name = util.generateRandomUUID()+'.jpg'
  const temp = ctx.cacheDir+'/'+name
  let uri = ''
  try {
    if (shoot) {
      const tempFile = await fs.open(temp,fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE)
      await fs.close(tempFile)
      const result = await cameraPicker.pick(ctx,[cameraPicker.PickerMediaType.PHOTO],{
        cameraPosition:camera.CameraPosition.CAMERA_POSITION_BACK,saveUri:fileUri.getUriFromPath(temp)
      })
      if (result.resultCode !== 0) return ''
      uri = temp
    } else {
      const result = await new photoAccessHelper.PhotoViewPicker().select({
        MIMEType:photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,maxSelectNumber:1
      })
      if (!result.photoUris.length) return ''
      uri = result.photoUris[0]
    }
    const input = await fs.open(uri,fs.OpenMode.READ_ONLY)
    let data:ArrayBuffer
    try {
      const src = image.createImageSource(input.fd)
      try {
        data = await compress(src)
      } finally {
        await src.release()
      }
    } finally {
      await fs.close(input)
    }
    const dir = ctx.filesDir+'/portraits'
    if (!await fs.access(dir)) await fs.mkdir(dir)
    const out = await fs.open(dir+'/'+name,fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY)
    try {
      if (await fs.write(out.fd,data) !== data.byteLength) throw new Error('照片保存不完整')
    } finally {
      await fs.close(out)
    }
    return name
  } finally {
    if (shoot) {
      try { await fs.unlink(temp) } catch (_) {}
    }
  }
}