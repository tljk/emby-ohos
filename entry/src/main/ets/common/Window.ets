import { window, display } from "@kit.ArkUI"

export class WindowManager {
  private get windowStage(): window.WindowStage {
    return AppStorage.get<window.WindowStage>("windowStage")!
  }

  private get window(): window.Window {
    return this.windowStage.getMainWindowSync()
  }

  onAvoidAreaChange(callback: Callback<window.AvoidAreaOptions>) {
    this.window.on("avoidAreaChange", callback)
  }

  onBrightnessInfoChange(callback?: Callback<number>, immediate: boolean = false) {
    if (callback) {
      display.on(
        "brightnessInfoChange",
        (displayId: number, brightnessInfo: display.BrightnessInfo) => {
          if (display.getPrimaryDisplaySync().id === displayId) {
            callback(brightnessInfo.brightnessPosition)
          }
        },
      )
      if (immediate) {
        const brightnessInfo = display.getBrightnessInfo(display.getDefaultDisplaySync().id)
        if (brightnessInfo) callback(brightnessInfo.brightnessPosition)
      }
    } else {
      display.off("brightnessInfoChange")
    }
  }

  getAvoidArea(areaType: window.AvoidAreaType) {
    return this.window.getWindowAvoidArea(areaType)
  }

  setBrightness(level: number) {
    this.window.setWindowBrightness(level)
  }

  setOrientation(orientation: window.Orientation) {
    this.window.setPreferredOrientation(orientation)
  }

  setSystemBarProperties(properties: window.SystemBarProperties) {
    this.window.setWindowSystemBarProperties(properties)
  }

  setSystemBarEnable(names: Array<"status" | "navigation">) {
    this.window.setWindowSystemBarEnable(names)
  }

  setWindowKeepScreenOn(active: boolean) {
    this.window.setWindowKeepScreenOn(active)
  }
}

export const windowManager = new WindowManager()
