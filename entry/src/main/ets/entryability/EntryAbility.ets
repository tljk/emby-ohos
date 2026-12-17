import { AbilityConstant, UIAbility, Want } from "@kit.AbilityKit"
import { errorManager } from "@kit.AbilityKit"
import { window } from "@kit.ArkUI"
import { BusinessError } from "@kit.BasicServicesKit"
import { logger } from "../common/Logger"

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AppStorage.setOrCreate("context", this.context)
    errorManager.on("error", {
      onUnhandledException(message) {
        logger.error("UnhandledException\n%{public}s", message)
      },
    })
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent("pages/Index", (err: BusinessError) => {
      if (err.code) {
        throw err as Error
      }
    })

    windowStage.getMainWindow().then((mainWindow: window.Window) => {
      mainWindow.setWindowLayoutFullScreen(true)
    })
    AppStorage.setOrCreate("windowStage", windowStage)
  }
}
