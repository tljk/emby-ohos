import { common } from "@kit.AbilityKit"
import { webview } from "@kit.ArkWeb"
import { window, display, PiPWindow } from "@kit.ArkUI"
import { pasteboard } from "@kit.BasicServicesKit"
import { avSession } from "@kit.AVSessionKit"
import { windowManager } from "../common/Window"
import { PiPController } from "../common/PiP"
import { TraceLog } from "../common/Logger"

interface IMainActivity {
  authorizeCameraRollAccess(callback: null): void
  authorizeStorage(): void
  copyToClipboard(text: string): void
  exitApp(): void
  getDevicePixelRatio(): number
  hideMediaSession(): void
  isPictureInPictureEnabled(): boolean
  isPictureInPictureSupported(): boolean
  launchIntent(url: string, title: string | null, mimeType: string | null): void
  launchMediaIntent(
    url: string,
    title: string,
    mimeType: string,
    positionMs: number,
    subtitleUrl: string | null,
    subtitleName: string | null,
    subtitlesEnabled: boolean | null,
  ): boolean
  lockOrientation(mode: string): void
  onAppReady(): void
  onLocalUserSignedIn(): void
  processRequest(requestId: string, action: string, data: string): void
  purchasePremiereMonthly(email: string | undefined): void
  purchaseUnlock(): void
  requestApplyInsets(): void
  sendEmail(to: string, subject: string, body: string): void
  setFullscreen(hidden: boolean): void
  setPictureInPictureEnabled(enabled: boolean): void
  setPlayback(isLocalPlayer: boolean, playerId: string | undefined): void
  share(
    text: string | undefined,
    title: string | undefined,
    imageUrl: string | undefined,
    url: string | undefined,
  ): void
  unlockOrientation(): void
  updateMediaSession(
    itemId: string,
    title: string,
    artist: string,
    album: string,
    duration: number,
    currentTime: number,
    imageUrl: string | null,
    canSeek: boolean,
    paused: boolean,
    volume: number,
    muted: boolean,
  ): void
}

export class MainActivity implements IMainActivity {
  static readonly methods: Array<string> = [
    "authorizeCameraRollAccess",
    "authorizeStorage",
    "copyToClipboard",
    "exitApp",
    "getDevicePixelRatio",
    "hideMediaSession",
    "isPictureInPictureEnabled",
    "isPictureInPictureSupported",
    "launchIntent",
    "launchMediaIntent",
    "lockOrientation",
    "onAppReady",
    "onLocalUserSignedIn",
    "processRequest",
    "purchasePremiereMonthly",
    "purchaseUnlock",
    "requestApplyInsets",
    "sendEmail",
    "setFullscreen",
    "setPictureInPictureEnabled",
    "setPlayback",
    "share",
    "unlockOrientation",
    "updateMediaSession",
  ]

  private remotePlaybackSelected: boolean = false
  private insetsListenerRegistered: boolean = false
  private isSessionCreateRequested: boolean = false
  private session: avSession.AVSession | undefined = undefined
  private metadata: avSession.AVMetadata = { assetId: "" }
  private avState: avSession.AVPlaybackState = { state: 0 }

  private readonly avoidAreaTypes: Array<window.AvoidAreaType> = [
    window.AvoidAreaType.TYPE_SYSTEM,
    window.AvoidAreaType.TYPE_CUTOUT,
    window.AvoidAreaType.TYPE_SYSTEM_GESTURE,
    window.AvoidAreaType.TYPE_KEYBOARD,
    window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR,
    window.AvoidAreaType.TYPE_FLOAT_NAVIGATION,
  ]
  private readonly avoidAreas: Map<window.AvoidAreaType, window.AvoidArea> = new Map<
    window.AvoidAreaType,
    window.AvoidArea
  >()
  private readonly avoidAreaChangeListener: (options: window.AvoidAreaOptions) => void = (
    options: window.AvoidAreaOptions,
  ): void => {
    this.avoidAreas.set(options.type, options.area)
    this.updateInsets(false)
  }

  private get webviewController(): webview.WebviewController {
    return AppStorage.get<webview.WebviewController>("webview")!
  }

  private get pipController(): PiPController | undefined {
    return AppStorage.get<PiPController>("pip")
  }

  private get context(): common.UIAbilityContext {
    return AppStorage.get<common.UIAbilityContext>("context")!
  }

  private resolveRequest(requestId: string, resultExpression: string): void {
    this.webviewController.runJavaScript(`
      window.onNativeRequestResolved(${JSON.stringify(requestId)},${resultExpression})
    `)
  }

  private rejectRequest(requestId: string, message: string): void {
    this.webviewController.runJavaScript(`
      window.onNativeRequestError(${JSON.stringify(requestId)},${JSON.stringify(message)})
    `)
  }

  private updateInsets(force: boolean): void {
    if (force) {
      this.avoidAreaTypes.forEach((type: window.AvoidAreaType) => {
        this.avoidAreas.set(type, windowManager.getAvoidArea(type))
      })
    }

    let top = 0
    let right = 0
    let bottom = 0
    let left = 0

    this.avoidAreas.forEach((area: window.AvoidArea) => {
      top = Math.max(top, area.topRect.height)
      right = Math.max(right, area.rightRect.width)
      bottom = Math.max(bottom, area.bottomRect.height)
      left = Math.max(left, area.leftRect.width)
    })

    this.webviewController.runJavaScript(`
      window.onWindowInsetChanged(${top},${right},${bottom},${left})
    `)
  }

  private sendRemoteEvent(event: string, data: string | number | null = null): void {
    if (!this.remotePlaybackSelected) return
    this.webviewController.runJavaScript(`
      navigator.mediaSession.onRemoteEvent(${JSON.stringify(event)}, ${JSON.stringify(data)})
    `)
  }

  authorizeCameraRollAccess(callback: null): void {}

  authorizeStorage(): void {}

  copyToClipboard(text: string): void {
    pasteboard
      .getSystemPasteboard()
      .setPasteData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text))
  }

  exitApp(): void {
    this.context.terminateSelf()
  }

  getDevicePixelRatio(): number {
    return display.getDefaultDisplaySync().densityPixels
  }

  @TraceLog()
  hideMediaSession(): void {
    const session = this.session
    if (!session) return
    this.session = undefined
    session.off("play")
    session.off("pause")
    session.off("seek")
    session.off("playNext")
    session.off("playPrevious")
    session.destroy().then(() => {
      this.metadata = { assetId: "" }
      this.avState = { state: 0 }
      this.isSessionCreateRequested = false
    })
  }

  isPictureInPictureEnabled(): boolean {
    return this.pipController?.isActive() ?? false
  }

  isPictureInPictureSupported(): boolean {
    return PiPWindow.isPiPEnabled()
  }

  launchIntent(url: string, title: string | null, mimeType: string | null): void {}

  launchMediaIntent(
    url: string,
    title: string,
    mimeType: string,
    positionMs: number,
    subtitleUrl: string | null,
    subtitleName: string | null,
    subtitlesEnabled: boolean | null,
  ): boolean {
    return false
  }

  lockOrientation(mode: string): void {
    switch (mode) {
      case "portrait":
        windowManager.setOrientation(window.Orientation.AUTO_ROTATION_PORTRAIT)
        break
      case "portrait-primary":
        windowManager.setOrientation(window.Orientation.PORTRAIT)
        break
      case "portrait-secondary":
        windowManager.setOrientation(window.Orientation.PORTRAIT_INVERTED)
        break
      case "landscape":
        windowManager.setOrientation(window.Orientation.AUTO_ROTATION_LANDSCAPE)
        break
      case "landscape-primary":
        windowManager.setOrientation(window.Orientation.LANDSCAPE)
        break
      case "landscape-secondary":
        windowManager.setOrientation(window.Orientation.LANDSCAPE_INVERTED)
        break
      case "any":
        windowManager.setOrientation(window.Orientation.AUTO_ROTATION)
        break
      default:
    }
  }

  onAppReady(): void {}

  onLocalUserSignedIn(): void {}

  processRequest(requestId: string, action: string, data: string): void {
    switch (action) {
      case "MainActivity.authorizeCameraRollAccess":
      case "MainActivity.authorizeSpeechRecognition":
        this.rejectRequest(requestId, `${action} is not supported on OpenHarmony`)
        return
      case "MainActivity.findServers":
        this.resolveRequest(requestId, "[]")
        return
      case "AndroidLocalDatabase.getLibraryItems":
        this.resolveRequest(requestId, `{"Items":[],"TotalRecordCount":0}`)
        return
      default:
        this.rejectRequest(requestId, `Unsupported native request: ${action}`)
    }
  }

  purchasePremiereMonthly(email: string | undefined): void {}

  purchaseUnlock(): void {}

  requestApplyInsets(): void {
    if (!this.insetsListenerRegistered) {
      windowManager.onAvoidAreaChange(this.avoidAreaChangeListener)
      this.insetsListenerRegistered = true
    }
    this.updateInsets(true)
  }

  sendEmail(to: string, subject: string, body: string): void {}

  setFullscreen(hidden: boolean): void {
    windowManager.setSystemBarEnable(hidden ? [] : ["status", "navigation"])
  }

  setPictureInPictureEnabled(enabled: boolean): void {
    if (enabled) {
      this.pipController?.start()
    } else {
      this.pipController?.stop()
    }
  }

  @TraceLog()
  setPlayback(isLocalPlayer: boolean, playerId: string | undefined): void {
    this.remotePlaybackSelected = isLocalPlayer === false && !!playerId
    this.hideMediaSession()
  }

  share(
    text: string | undefined,
    title: string | undefined,
    imageUrl: string | undefined,
    url: string | undefined,
  ): void {}

  unlockOrientation(): void {
    windowManager.setOrientation(window.Orientation.AUTO_ROTATION_UNSPECIFIED)
  }

  @TraceLog()
  updateMediaSession(
    itemId: string,
    title: string,
    artist: string,
    album: string,
    duration: number,
    currentTime: number,
    imageUrl: string | null,
    canSeek: boolean,
    paused: boolean,
    volume: number,
    muted: boolean,
  ): void {
    if (!this.remotePlaybackSelected) return
    const newMetadata: avSession.AVMetadata = {
      assetId: itemId,
      title: title,
      artist: artist,
      album: album,
      duration: duration,
    }
    if (imageUrl) newMetadata.mediaImage = imageUrl
    const metadataChange =
      this.metadata.assetId !== newMetadata.assetId ||
      this.metadata.title !== newMetadata.title ||
      this.metadata.artist !== newMetadata.artist ||
      this.metadata.album !== newMetadata.album ||
      this.metadata.duration !== newMetadata.duration ||
      this.metadata.mediaImage !== newMetadata.mediaImage
    this.metadata = newMetadata
    const newAvState: avSession.AVPlaybackState = {
      duration: duration,
      state: paused
        ? avSession.PlaybackState.PLAYBACK_STATE_PAUSE
        : avSession.PlaybackState.PLAYBACK_STATE_PLAY,
      position: { elapsedTime: currentTime, updateTime: new Date().getTime() },
      volume: volume,
      muted: muted,
    }
    const avStateChange =
      this.avState.duration !== newAvState.duration ||
      this.avState.state !== newAvState.state ||
      this.avState.volume !== newAvState.volume ||
      this.avState.muted !== newAvState.muted
    this.avState = newAvState
    if (this.session) {
      if (metadataChange) this.session.setAVMetadata(this.metadata)
      if (avStateChange) this.session.setAVPlaybackState(this.avState)
    } else {
      if (this.isSessionCreateRequested) return
      this.isSessionCreateRequested = true
      avSession
        .getAVSession(this.context)
        .then((session: avSession.AVSession) => session.destroy())
        .catch(() => {})
        .finally(() =>
          avSession
            .createAVSession(this.context, "remote", "audio")
            .then((session: avSession.AVSession) => {
              session.on("play", () => this.sendRemoteEvent("play"))
              session.on("pause", () => this.sendRemoteEvent("pause"))
              if (canSeek)
                session.on("seek", (milliseconds: number) => {
                  this.sendRemoteEvent("seekTo", milliseconds)
                })
              session.on("playNext", () => this.sendRemoteEvent("nextTrack"))
              session.on("playPrevious", () => this.sendRemoteEvent("previousTrack"))
              return Promise.all([
                session.setAVMetadata(this.metadata).catch(() => {}),
                session.setAVPlaybackState(this.avState).catch(() => {}),
              ]).then(() => {
                this.session = session
                return session.activate()
              })
            }),
        )
    }
  }
}
