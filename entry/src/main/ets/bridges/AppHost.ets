import { bundleManager, common } from "@kit.AbilityKit"
import { deviceInfo } from "@kit.BasicServicesKit"
import { connection } from "@kit.NetworkKit"
import { logger } from "../common/Logger"
import { picker, fileIo } from "@kit.CoreFileKit"
import { windowManager } from "../common/Window"

type JsonText = string

interface JavaListLike<T> {
  size(): number
  get(index: number): T
}

interface OhosStorageDirectory {
  getName(): string
  getUuid(): string | null
}

interface LogFileEntry {
  Name: string
}

class EmptyStorageDirectoryList implements JavaListLike<OhosStorageDirectory> {
  size(): number {
    return 0
  }

  get(index: number): OhosStorageDirectory {
    throw new Error()
  }
}

interface IAppHost {
  allowBackdropFilter(): boolean
  getAppName(): string
  getAppVersion(): string
  getDefaultLayout(): string
  getDeviceId(): string
  getDeviceName(): string
  getDownlink(): number
  getFcmToken(): string | null
  getLogFiles(): JsonText // JSON array each entry is read through its Name field.
  getLogLines(name: string): JsonText // JSON array consumed as log-line entries.
  getSDKVersion(): number
  getWritableExternalStorageDirs(): JavaListLike<OhosStorageDirectory>
  hasCamera(): boolean
  isTvDevice(): boolean
  setNavigationBarForegroundColor(color: string): void
  setReceiverMuted(muted: boolean): void
  setStatusBarForegroundColor(color: string): void
  shareLog(name: string): void
  supportsAudioCodec(codec: string): boolean
  supportsDisplayModeSwitching(): boolean
  supportsPlayStore(): boolean
  supportsSpeechRecognition(): boolean
  supportsSync(): boolean
}

export class AppHost implements IAppHost {
  static readonly methods: Array<string> = [
    "allowBackdropFilter",
    "getAppName",
    "getAppVersion",
    "getDefaultLayout",
    "getDeviceId",
    "getDeviceName",
    "getDownlink",
    "getFcmToken",
    "getLogFiles",
    "getLogLines",
    "getSDKVersion",
    "getWritableExternalStorageDirs",
    "hasCamera",
    "isTvDevice",
    "setNavigationBarForegroundColor",
    "setReceiverMuted",
    "setStatusBarForegroundColor",
    "shareLog",
    "supportsAudioCodec",
    "supportsDisplayModeSwitching",
    "supportsPlayStore",
    "supportsSpeechRecognition",
    "supportsSync",
    "needsWindowInsetWorkaround",
  ]

  private readonly storageDirectories: JavaListLike<OhosStorageDirectory> =
    new EmptyStorageDirectoryList()

  private get context(): common.UIAbilityContext {
    return AppStorage.get<common.UIAbilityContext>("context")!
  }

  private resolveSystemBarColor(color: string): string {
    let resourceId: number | undefined
    switch (color.toLowerCase()) {
      case "light":
        resourceId = $r("app.color.system_bar_foreground_light").id
        break
      case "dark":
        resourceId = $r("app.color.system_bar_foreground_dark").id
        break
      default:
        return color
    }

    const value = this.context.resourceManager.getColorSync(resourceId)
    return `#${(value & 0xffffff).toString(16).toUpperCase().padStart(6, "0")}`
  }

  allowBackdropFilter(): boolean {
    return true
  }

  getAppName(): string {
    return "Emby for OpenHarmony"
  }

  getAppVersion(): string {
    return bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT)
      .versionName
  }

  getDefaultLayout(): string {
    return "mobile"
  }

  getDeviceId(): string {
    return deviceInfo.ODID // this should be enough for sideload
  }

  getDeviceName(): string {
    return deviceInfo.marketName || deviceInfo.productModel || deviceInfo.brand
  }

  getDownlink(): number {
    const network = connection.getDefaultNetSync()
    if (network.netId === 0) {
      return 0
    }
    const capabilities = connection.getNetCapabilitiesSync(network)
    return (capabilities.linkDownBandwidthKbps ?? 0) / 1000
  }

  getFcmToken(): string | null {
    return null
  }

  getLogFiles(): JsonText {
    const outputDir = logger.getOutputDir()
    const filenames = fileIo
      .listFileSync(outputDir, { filter: { suffix: [".log"] } })
      .filter((name) => fileIo.statSync(`${outputDir}/${name}`).size > 0)
    return JSON.stringify(filenames.map((name) => ({ Name: name }) as LogFileEntry))
  }

  getLogLines(name: string): JsonText {
    const filelines: string[] = []
    const iterator = fileIo.readLinesSync(`${logger.getOutputDir()}/${name}`)
    for (let i = iterator.next(); !i.done; i = iterator.next()) {
      filelines.push(i.value)
    }
    return JSON.stringify(filelines)
  }

  getSDKVersion(): number {
    return deviceInfo.sdkApiVersion
  }

  getWritableExternalStorageDirs(): JavaListLike<OhosStorageDirectory> {
    return this.storageDirectories
  }

  hasCamera(): boolean {
    return false
  }

  isTvDevice(): boolean {
    return false
  }

  setNavigationBarForegroundColor(color: string): void {
    windowManager.setSystemBarProperties({
      navigationBarContentColor: this.resolveSystemBarColor(color),
    })
  }

  setReceiverMuted(muted: boolean): void {}

  setStatusBarForegroundColor(color: string): void {
    windowManager.setSystemBarProperties({
      statusBarContentColor: this.resolveSystemBarColor(color),
    })
  }

  shareLog(name: string): void {
    const documentPicker = new picker.DocumentViewPicker(this.context)
    documentPicker.save({ newFileNames: [name] }).then((results: string[]) => {
      if (results && results.length !== 0) {
        const source = fileIo.openSync(
          `${logger.getOutputDir()}/${name}`,
          fileIo.OpenMode.READ_ONLY,
        )
        const destination = fileIo.openSync(
          results[0],
          fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE,
        )
        fileIo.copyFileSync(source.fd, destination.fd)
        fileIo.closeSync(source.fd)
        fileIo.closeSync(destination.fd)
      }
    })
  }

  supportsAudioCodec(codec: string): boolean {
    return codec.toLowerCase() !== "ac4"
  }

  supportsDisplayModeSwitching(): boolean {
    return false
  }

  supportsPlayStore(): boolean {
    return false
  }

  supportsSpeechRecognition(): boolean {
    return false
  }

  supportsSync(): boolean {
    return false
  }

  needsWindowInsetWorkaround(): boolean {
    return false
  }
}
