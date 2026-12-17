import { preferenceManager } from "../common/Preference"
import { TraceLog } from "../common/Logger"

interface IAppSettings {
  clearSyncPath(): void
  remove(name: string): void
  set(name: string, value: string): void
  setCameraUploadProgressEnabled(enabled: boolean): void
  setSyncOnlyOnWifi(enabled: boolean): void
  setSyncPath(path: string): void
}

export class AppSettings implements IAppSettings {
  static readonly methods: Array<string> = [
    "set",
    "remove",
    "clearSyncPath",
    "setSyncPath",
    "setSyncOnlyOnWifi",
    "setCameraUploadProgressEnabled",
  ]

  @TraceLog()
  set(name: string, value: string): void {
    preferenceManager.set(name, value)
  }

  @TraceLog()
  remove(name: string): void {
    preferenceManager.delete(name)
  }

  clearSyncPath(): void {
    this.remove("syncPath")
  }

  setSyncPath(path: string): void {
    this.set("syncPath", path)
  }

  setSyncOnlyOnWifi(enabled: boolean): void {
    this.set("syncOnlyOnWifi", enabled.toString())
  }

  setCameraUploadProgressEnabled(enabled: boolean): void {
    this.set("cameraUploadProgressEnabled", enabled.toString())
  }
}
