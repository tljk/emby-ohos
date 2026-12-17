import { BuilderNode, FrameNode, NodeController, NodeRenderType, UIContext } from "@kit.ArkUI"
import { PlayerController, ScaleMode } from "./Player"
import { EventObserver } from "@mpv-ohos/mpv-arkts"

interface IVideoNodeOptions {
  playerController: PlayerController
  onSizeChange?: (width: number, height: number) => void
}

@Builder
function xComponentBuilder(options: IVideoNodeOptions) {
  XComponent({
    type: XComponentType.SURFACE,
    controller: options.playerController,
  })
    .width("100%")
    .height("100%")
    .onSizeChange((_oldSize, size) => {
      options.onSizeChange?.(Number(size.width), Number(size.height))
    })
}

export class VideoController extends NodeController implements EventObserver {
  private node: BuilderNode<[IVideoNodeOptions]> | undefined = undefined
  private playerController: PlayerController
  private webSurfaceId: string = ""
  private scaleMode: ScaleMode = ScaleMode.Fit
  private videoAspect: number = 0
  private screenWidth: number = 0
  private screenHeight: number = 0
  private surfaceWidth: number = 0
  private surfaceHeight: number = 0
  private surfaceX: number = 0
  private surfaceY: number = 0

  constructor(playerController: PlayerController) {
    super()
    this.playerController = playerController
  }

  setWebSurfaceId(webSurfaceId: string): void {
    this.webSurfaceId = webSurfaceId
  }

  setVideoAspect(videoAspect: number): void {
    this.videoAspect = videoAspect
  }

  onEvent(id: number, name: string): void {
    return
  }

  onPropertyChanged(property: string, value?: number | boolean | string): void {
    switch (property) {
      case "scale-mode":
        if (typeof value !== "number") return
        this.scaleMode = value as ScaleMode
        this.updateSurface()
        break
      default:
    }
  }

  makeNode(context: UIContext): FrameNode | null {
    if (!this.node) {
      this.playerController.addEventObserver(this)
      this.node = new BuilderNode(context, {
        surfaceId: this.webSurfaceId,
        type: NodeRenderType.RENDER_TYPE_TEXTURE,
      })
      this.node.build(wrapBuilder<[IVideoNodeOptions]>(xComponentBuilder), {
        playerController: this.playerController,
        onSizeChange: (width: number, height: number) => {
          this.screenWidth = Math.round(context.vp2px(width))
          this.screenHeight = Math.round(context.vp2px(height))
          this.updateSurface()
        },
      })
    }
    return this.node.getFrameNode()
  }

  destroyNode() {
    this.playerController.removeEventObserver(this)
    this.node?.dispose()
    this.node = undefined
    this.webSurfaceId = ""
    this.videoAspect = 0
    this.screenWidth = 0
    this.screenHeight = 0
    this.surfaceWidth = 0
    this.surfaceHeight = 0
  }

  private updateSurface(): void {
    if (this.screenWidth <= 0 || this.screenHeight <= 0) return
    let width = this.screenWidth
    let height = this.screenHeight
    if (this.scaleMode === ScaleMode.Fit) {
      if (this.videoAspect > 0) {
        width = Math.max(1, Math.round(Math.min(width, height * this.videoAspect)))
        height = Math.max(1, Math.round(width / this.videoAspect))
      }
    }
    const x = Math.round((this.screenWidth - width) / 2)
    const y = Math.round((this.screenHeight - height) / 2)
    if (
      width === this.surfaceWidth &&
      height === this.surfaceHeight &&
      x === this.surfaceX &&
      y === this.surfaceY
    )
      return
    this.playerController.setXComponentSurfaceRect({
      surfaceWidth: width,
      surfaceHeight: height,
      offsetX: x,
      offsetY: y,
    })
    this.surfaceWidth = width
    this.surfaceHeight = height
    this.surfaceX = x
    this.surfaceY = y
  }
}
