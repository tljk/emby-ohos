import { webview } from "@kit.ArkWeb"
import { PiPWindow } from "@kit.ArkUI"
import { AppHost } from "../bridges/AppHost"
import { AppSettings } from "../bridges/AppSettings"
import { OhosChromecast } from "../bridges/Chromecast"
import { CodecCapabilities } from "../bridges/CodecCapabilities"
import { OhosCredentialManager } from "../bridges/CredentialManager"
import { MainActivity } from "../bridges/MainActivity"
import { NativeIapManager } from "../bridges/NativeIapManager"
import { OhosShortcutHelper } from "../bridges/ShortcutHelper"
import { OhosVlcPlayer } from "../bridges/VlcPlayer"
import { OhosWakeOnLan } from "../bridges/WakeOnLan"
import { PlayerController } from "../common/Player"
import { VideoController } from "../common/Video"
import { PiPController } from "../common/PiP"
import { SessionController } from "../common/Session"
import { Logger } from "../common/Logger"

import BuildProfile from "BuildProfile"

const logger = new Logger(0x0000, "WEB")

class Registration {
  readonly name: string
  readonly object: object
  readonly methodList: Array<string>

  constructor(name: string, object: object, methodList: Array<string>) {
    this.name = name
    this.object = object
    this.methodList = methodList
  }
}

@Entry
@Component
struct Index {
  private proxiesRegistered: boolean = false
  private webviewController: webview.WebviewController | undefined = undefined
  private playerController: PlayerController | undefined = undefined
  private videoController: VideoController | undefined = undefined
  private pipController: PiPController | undefined = undefined
  private sessionController: SessionController | undefined = undefined
  @State private embedId: string = ""

  private onConsoleMessage(message: ConsoleMessage): void {
    const format = "[%{public}s] %{public}s (%{public}s:%{public}d)"
    const source = ConsoleMessageSource[message.getSource()]
    const output = message.getMessage()
    const file = message.getSourceId()
    const line = message.getLineNumber()
    switch (message.getMessageLevel()) {
      case MessageLevel.Debug:
        logger.debug(format, source, output, file, line)
        break
      case MessageLevel.Info:
        logger.info(format, source, output, file, line)
        break
      case MessageLevel.Warn:
        logger.warn(format, source, output, file, line)
        break
      case MessageLevel.Error:
        logger.error(format, source, output, file, line)
        break
      default:
    }
  }

  private getProxies(): Array<Registration> {
    return [
      new Registration("AndroidAppHost", new AppHost(), AppHost.methods),
      new Registration("AndroidAppSettings", new AppSettings(), AppSettings.methods),
      new Registration("AndroidChromecast", new OhosChromecast(), OhosChromecast.methods),
      new Registration("CodecCapabilities", new CodecCapabilities(), CodecCapabilities.methods),
      new Registration(
        "AndroidCredentialManager",
        new OhosCredentialManager(),
        OhosCredentialManager.methods,
      ),
      new Registration("MainActivity", new MainActivity(), MainActivity.methods),
      new Registration("NativeIapManager", new NativeIapManager(), NativeIapManager.methods),
      new Registration("ShortcutHelper", new OhosShortcutHelper(), OhosShortcutHelper.methods),
      new Registration("AndroidVlcPlayer", new OhosVlcPlayer(), OhosVlcPlayer.methods),
      new Registration("AndroidWakeOnLan", new OhosWakeOnLan(), OhosWakeOnLan.methods),
    ]
  }

  mimeFor(path: string): string {
    const extension = path.substring(path.lastIndexOf(".") + 1).toLowerCase()
    const types = new Map<string, string>([
      ["html", "text/html"],
      ["htm", "text/html"],
      ["js", "text/javascript"],
      ["mjs", "text/javascript"],
      ["css", "text/css"],
      ["json", "application/json"],
      ["txt", "text/plain"],
      ["svg", "image/svg+xml"],
      ["png", "image/png"],
      ["jpg", "image/jpeg"],
      ["jpeg", "image/jpeg"],
      ["gif", "image/gif"],
      ["webp", "image/webp"],
      ["ico", "image/x-icon"],
      ["wasm", "application/wasm"],
      ["woff", "font/woff"],
      ["woff2", "font/woff2"],
      ["pdf", "application/pdf"],
      ["mp4", "video/mp4"],
      ["mp3", "audio/mpeg"],
      ["map", "application/json"],
    ])
    return types.get(extension) ?? "application/octet-stream"
  }

  aboutToAppear() {
    this.webviewController = new webview.WebviewController()
    AppStorage.setOrCreate("webview", this.webviewController)
    this.playerController = new PlayerController()
    AppStorage.setOrCreate("player", this.playerController)
    this.videoController = new VideoController(this.playerController)
    AppStorage.setOrCreate("video", this.videoController)
    if (PiPWindow.isPiPEnabled()) {
      this.pipController = new PiPController(this.playerController)
      AppStorage.setOrCreate("pip", this.pipController)
    }
    this.sessionController = new SessionController(this.playerController)
    AppStorage.setOrCreate("session", this.sessionController)

    webview.WebviewController.setWebDebuggingAccess(BuildProfile.DEBUG)
    webview.WebviewController.enableBackForwardCache({ nativeEmbed: true, mediaTakeOver: false })
    webview.WebviewController.initializeWebEngine()

    if (BuildProfile.HTTP_PROXY) {
      const proxyConfig = new webview.ProxyConfig()
      proxyConfig.insertProxyRule(
        BuildProfile.HTTP_PROXY,
        webview.ProxySchemeFilter.MATCH_ALL_SCHEMES,
      )
      webview.ProxyController.applyProxyOverride(proxyConfig, () => {})
    }
  }

  onBackPress() {
    if (this.webviewController!.accessBackward()) {
      this.webviewController!.backward()
      return true
    }
    return false
  }

  build() {
    Stack() {
      if (this.embedId) NodeContainer(this.videoController).width("100%").height("100%")
      Web({ src: BuildProfile.START_URL, controller: this.webviewController! })
        .backgroundColor(Color.Transparent)
        .domStorageAccess(true)
        .databaseAccess(true)
        .enableNativeEmbedMode(true)
        .onConsole((event) => {
          this.onConsoleMessage(event.message)
          return false
        })
        .onControllerAttached(() => {
          if (!this.proxiesRegistered) {
            this.getProxies().forEach((proxy) => {
              this.webviewController!.registerJavaScriptProxy(
                proxy.object,
                proxy.name,
                proxy.methodList,
              )
            })
            this.proxiesRegistered = true
          }
        })
        .onInterceptRequest((event) => {
          const url = event.request.getRequestUrl()
          if (url && url.startsWith(BuildProfile.ORIGIN_URL)) {
            const key = decodeURIComponent(
              url.substring(BuildProfile.ORIGIN_URL.length).split(/[?#]/)[0],
            )
            const response = new WebResourceResponse()
            response.setResponseData($rawfile(`www${key}`))
            response.setResponseMimeType(this.mimeFor(key))
            response.setResponseEncoding("utf-8")
            response.setResponseCode(200)
            response.setReasonMessage("OK")
            response.setResponseIsReady(true)
            return response
          }
          return null
        })
        .onNativeEmbedLifecycleChange((embed: NativeEmbedDataInfo) => {
          if (embed.info && embed.info.id && embed.info.type === "native/video") {
            if (embed.status === NativeEmbedStatus.CREATE) {
              if (embed.surfaceId && embed.info.id) {
                this.videoController?.setWebSurfaceId(embed.surfaceId)
                this.embedId = embed.info.id
              }
            } else if (embed.status === NativeEmbedStatus.DESTROY) {
              if (this.embedId === embed.info.id) {
                this.videoController?.destroyNode()
                this.embedId = ""
              }
            }
          }
        })
    }
    .height("100%")
    .width("100%")
    .backgroundColor($r("app.color.start_window_background"))
  }
}
