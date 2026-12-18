import { PiPWindow, window } from "@kit.ArkUI"
import { common } from "@kit.AbilityKit"
import { EventObserver } from "@mpv-ohos/mpv-arkts"
import { preferenceManager } from "./Preference"
import { PlayerController } from "./Player"

export class PiPController implements EventObserver {
  private playerController: PlayerController
  private pip: PiPWindow.PiPController | undefined = undefined
  private contentWidth: number = 1920
  private contentHeight: number = 1080
  private active: boolean = false

  constructor(playerController: PlayerController) {
    this.playerController = playerController
  }

  private get context(): common.UIAbilityContext {
    return AppStorage.get<common.UIAbilityContext>("context")!
  }

  private get windowStage(): window.WindowStage {
    return AppStorage.get<window.WindowStage>("windowStage")!
  }

  private onStateChange(state: PiPWindow.PiPState, reason: string): void {
    switch (state) {
      case PiPWindow.PiPState.STARTED:
        this.active = true
        break
      case PiPWindow.PiPState.STOPPED:
        this.active = false
        if (reason === "dragDelete") this.playerController.pause()
        break
      default:
    }
  }

  private onControlEventChange(event: PiPWindow.ControlEventParam): void {
    switch (event.controlType) {
      case PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE:
        this.playerController.playOrPause()
        break
      case PiPWindow.PiPControlType.FAST_FORWARD:
        const forwardLength = preferenceManager.get("skipForwardLength", 10000) as number
        this.playerController.seek(forwardLength / 1000, true)
        break
      case PiPWindow.PiPControlType.FAST_BACKWARD:
        const backwardLength = preferenceManager.get("skipBackLength", 10000) as number
        this.playerController.seek(-backwardLength / 1000, true)
        break
      default:
    }
  }

  onEvent(id: number, name: string): void {
    switch (name) {
      case "end-file":
        this.pip?.stopPiP()
        break
      default:
    }
  }

  onPropertyChanged(property: string, value?: number | boolean | string): void {
    switch (property) {
      case "pause":
        if (typeof value !== "boolean") return
        this.pip?.setAutoStartEnabled(!(value as boolean))
        this.pip?.updatePiPControlStatus(PiPWindow.PiPControlType.VIDEO_PLAY_PAUSE, value ? 0 : 1)
        break
      default:
    }
  }

  setContentSize(width: number, height: number): void {
    this.contentWidth = width
    this.contentHeight = height
    this.pip?.updateContentSize(this.contentWidth, this.contentHeight)
  }

  create(): Promise<void> {
    this.playerController.addEventObserver(this)
    this.windowStage.on("windowStageEvent", (event: window.WindowStageEventType) => {
      if (event === window.WindowStageEventType.SHOWN && this.active) this.pip?.stopPiP()
    })
    if (this.pip) {
      return Promise.resolve()
    } else {
      return PiPWindow.create({
        context: this.context,
        componentController: this.playerController,
        templateType: PiPWindow.PiPTemplateType.VIDEO_PLAY,
        controlGroups: [PiPWindow.VideoPlayControlGroup.FAST_FORWARD_BACKWARD],
        contentWidth: this.contentWidth,
        contentHeight: this.contentHeight,
      }).then((pipController: PiPWindow.PiPController) => {
        pipController.on("stateChange", (state: PiPWindow.PiPState, reason: string) => {
          this.onStateChange(state, reason)
        })
        pipController.on("controlEvent", (event: PiPWindow.ControlEventParam) => {
          this.onControlEventChange(event)
        })
        this.pip = pipController
      })
    }
  }

  destroy(): Promise<void> {
    this.playerController.removeEventObserver(this)
    this.windowStage.off("windowStageEvent")
    const pipController = this.pip
    if (!pipController) return Promise.resolve()
    this.pip = undefined
    pipController.setAutoStartEnabled(false)
    pipController.off("stateChange")
    pipController.off("controlEvent")
    return pipController.stopPiP()
  }

  isActive(): boolean {
    return this.pip ? this.active : false
  }

  start(): Promise<void> {
    return this.pip?.startPiP() ?? Promise.resolve()
  }

  stop(): Promise<void> {
    return this.pip?.stopPiP() ?? Promise.resolve()
  }
}
