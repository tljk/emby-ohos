import { avSession } from "@kit.AVSessionKit"
import { webview } from "@kit.ArkWeb"
import { audio } from "@kit.AudioKit"
import { window } from "@kit.ArkUI"
import { common, wantAgent, WantAgent, ApplicationStateChangeCallback } from "@kit.AbilityKit"
import { backgroundTaskManager } from "@kit.BackgroundTasksKit"
import { EventObserver, PlaylistMode } from "@mpv-ohos/mpv-arkts"
import { PlayerController } from "./Player"
import { preferenceManager } from "./Preference"
import { windowManager } from "./Window"

export class SessionController implements EventObserver {
  private playerController: PlayerController
  private session: avSession.AVSession | undefined = undefined
  private metadata: avSession.AVMetadata = { assetId: "" }
  private avState: avSession.AVPlaybackState = { state: 0 }
  private backgroundActive: boolean = false
  private screenActive: boolean = true
  private paused: boolean = false
  private caching: boolean = false
  private playNextRegistered: boolean = false
  private playPreviousRegistered: boolean = false
  private applicationStateRegistered: boolean = false
  private windowStageStateRegistered: boolean = false
  private serverId: string = ""
  private applicationStateChangeCallback: ApplicationStateChangeCallback = {
    onApplicationForeground: () => {},
    onApplicationBackground: () => {
      const mode = preferenceManager.get("backgroundVideo", "")
      if (!mode) {
        this.playerController.pause()
      } else if (
        audio
          .getAudioManager()
          .getRoutingManager()
          .getPreferredOutputDeviceForRendererInfoSync({
            usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
            rendererFlags: 0,
          })
          .find(
            (device: audio.AudioDeviceDescriptor) => device.deviceType === audio.DeviceType.SPEAKER,
          )
      ) {
        this.playerController.pause()
      }
    },
  }

  constructor(playerController: PlayerController) {
    this.playerController = playerController
  }

  private get context(): common.UIAbilityContext {
    return AppStorage.get<common.UIAbilityContext>("context")!
  }

  private get windowStage(): window.WindowStage {
    return AppStorage.get<window.WindowStage>("windowStage")!
  }

  private get webviewController(): webview.WebviewController {
    return AppStorage.get<webview.WebviewController>("webview")!
  }

  private updatePlaybackState(): void {
    if (!this.paused && !this.caching) {
      this.avState.state = avSession.PlaybackState.PLAYBACK_STATE_PLAY
      this.setBackgroundActive(true)
    } else if (this.caching) {
      this.avState.state = avSession.PlaybackState.PLAYBACK_STATE_BUFFERING
    } else {
      this.avState.state = avSession.PlaybackState.PLAYBACK_STATE_PAUSE
      this.setBackgroundActive(false)
    }
  }

  private updateScreenActive(): void {
    if (this.paused) {
      windowManager.setWindowKeepScreenOn(false)
    } else if (this.screenActive) {
      windowManager.setWindowKeepScreenOn(true)
    }
  }

  private updatePlaylistPosition(session: avSession.AVSession, index: number): void {
    const playlistLength = this.playerController.getPlaylistLength()
    if (index === 0 && this.playPreviousRegistered) {
      this.playPreviousRegistered = false
      session.off("playPrevious")
    }
    if (index === playlistLength - 1 && this.playNextRegistered) {
      this.playNextRegistered = false
      session.off("playNext")
    }
    if (index > 0 && !this.playPreviousRegistered) {
      this.playPreviousRegistered = true
      session.on("playPrevious", () => {
        this.playerController.previous()
      })
    }
    if (index < playlistLength - 1 && !this.playNextRegistered) {
      this.playNextRegistered = true
      session.on("playNext", () => {
        this.playerController.next()
      })
    }
  }

  private setBackgroundActive(active: boolean): Promise<void> {
    if (active === this.backgroundActive) return Promise.resolve()
    if (active) {
      return wantAgent
        .getWantAgent({
          wants: [
            {
              bundleName: this.context.applicationInfo.name,
              abilityName: "EntryAbility",
            },
          ],
          operationType: wantAgent.OperationType.START_ABILITY,
          requestCode: 0,
        })
        .then((agent: WantAgent): Promise<void> => {
          return backgroundTaskManager
            .startBackgroundRunning(
              this.context,
              backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK,
              agent,
            )
            .then(() => {
              this.backgroundActive = true
            })
        })
    } else {
      return backgroundTaskManager.stopBackgroundRunning(this.context).then(() => {
        this.backgroundActive = false
      })
    }
  }

  onEvent(id: number, name: string): void {
    switch (name) {
      case "start-file":
        this.avState.state = avSession.PlaybackState.PLAYBACK_STATE_PREPARE
        break
      case "end-file":
        this.avState.state = avSession.PlaybackState.PLAYBACK_STATE_STOP
        break
      case "idle":
        this.avState.state = avSession.PlaybackState.PLAYBACK_STATE_IDLE
        break
      case "file-loaded":
        this.updatePlaybackState()
        const codec = this.playerController.getAudioTrackCodec()
        this.metadata.displayTags = codec === "av3a" ? avSession.DisplayTag.TAG_AUDIO_VIVID : 0
        this.setMetadata()
        break
      case "seek":
      case "playback-restart":
        break
      default:
        return
    }
    this.setState()
  }

  onPropertyChanged(property: string, value?: number | boolean | string): void {
    switch (property) {
      case "pause":
        if (typeof value !== "boolean") return
        this.paused = value
        this.updatePlaybackState()
        this.updateScreenActive()
        break
      case "paused-for-cache":
        if (typeof value !== "boolean") return
        this.caching = value
        this.updatePlaybackState()
        break
      case "speed":
        if (typeof value !== "number") return
        this.avState.speed = value
        break
      case "time-pos/full":
        if (this.caching) return
        if (typeof value === "number") {
          this.avState.position = {
            elapsedTime: value * 1000,
            updateTime: new Date().getTime(),
          }
        } else {
          this.avState.position = {
            elapsedTime: -1,
            updateTime: new Date().getTime(),
          }
        }
        return
      case "duration/full":
        if (typeof value === "number") {
          this.avState.duration = value * 1000
        } else {
          this.avState.duration = -1
        }
        break
      case "demuxer-cache-duration":
        if (typeof value === "number") {
          this.avState.bufferedTime = value * 1000
        } else {
          this.avState.bufferedTime = -1
        }
        return
      case "repeat-mode":
        if (typeof value !== "string") return
        this.avState.loopMode =
          value === "RepeatOne"
            ? avSession.LoopMode.LOOP_MODE_SINGLE
            : value === "RepeatAll"
              ? avSession.LoopMode.LOOP_MODE_LIST
              : avSession.LoopMode.LOOP_MODE_SEQUENCE
        break
      case "volume":
        if (typeof value !== "number") return
        this.avState.volume = value
        break
      case "mute":
        if (typeof value !== "boolean") return
        this.avState.muted = value
        break
      case "playlist-playing-pos":
        if (typeof value !== "number" || value < 0) return
        if (this.session) this.updatePlaylistPosition(this.session, value)
        break
      default:
        return
    }
    this.setState()
  }

  setFavorite(isFavorite: boolean): void {
    this.avState.isFavorite = isFavorite
    this.setState()
  }

  setServerId(serverId: string): void {
    this.serverId = serverId
  }

  private toggleFavorite(assetId: string): void {
    if (assetId !== this.metadata.assetId || !this.serverId) return
    const assetIdJson = JSON.stringify(assetId)
    const serverIdJson = JSON.stringify(this.serverId)
    const isFavoriteJson = JSON.stringify(!this.avState.isFavorite)
    this.webviewController.runJavaScript(`
      require(["modules/emby-apiclient/connectionmanager.js"], function(connectionmanager) {
        const item = { Id: ${assetIdJson}, ServerId: ${serverIdJson} }
        const apiClient = connectionmanager.default.getApiClient(item)
        apiClient.updateFavoriteStatus(apiClient.getCurrentUserId(), [item.Id], ${isFavoriteJson}).then(function() {
          window.AndroidVlcPlayer.setFavorite(${assetIdJson}, ${isFavoriteJson})
        })
      })
    `)
  }

  private onBackgroundVideoChange(mode: string): void {
    if (mode === "on" && this.applicationStateRegistered) {
      this.applicationStateRegistered = false
      this.context
        .getApplicationContext()
        .off("applicationStateChange", this.applicationStateChangeCallback)
    } else if (!this.applicationStateRegistered) {
      this.applicationStateRegistered = true
      this.context
        .getApplicationContext()
        .on("applicationStateChange", this.applicationStateChangeCallback)
    }
  }

  setContentSize(width: number, height: number): void {
    this.avState.videoWidth = width
    this.avState.videoHeight = height
    this.setState()
  }

  setLyrics(lyrics: string): void {
    this.metadata.lyric = lyrics
    this.setMetadata()
  }

  setMetadata(metadata?: avSession.AVMetadata): void {
    if (metadata) this.metadata = metadata
    this.session?.setAVMetadata(this.metadata)
  }

  setState(avState?: avSession.AVPlaybackState): void {
    if (avState) this.avState = avState
    this.session?.setAVPlaybackState(this.avState)
  }

  create(sessionType: avSession.AVSessionType): Promise<void> {
    this.playerController.addEventObserver(this)
    if (sessionType === "video") {
      preferenceManager.onBackgroundVideoChange((mode: string) => {
        this.onBackgroundVideoChange(mode)
      }, true)
      this.windowStageStateRegistered = true
      this.windowStage.on("windowStageEvent", (event: window.WindowStageEventType) => {
        if (event === window.WindowStageEventType.ACTIVE) {
          this.screenActive = true
          this.updateScreenActive()
        } else if (event === window.WindowStageEventType.INACTIVE) {
          this.screenActive = false
          this.updateScreenActive()
        }
      })
    }
    if (this.session) {
      this.session.setAVMetadata(this.metadata)
      this.session.setAVPlaybackState(this.avState)
      return Promise.resolve()
    } else {
      return avSession
        .getAVSession(this.context)
        .then((session: avSession.AVSession) => session.destroy())
        .catch(() => {})
        .finally(() =>
          avSession
            .createAVSession(this.context, "local", sessionType)
            .then((session: avSession.AVSession) => {
              session.on("play", () => {
                this.playerController.play()
              })
              session.on("pause", () => {
                this.playerController.pause()
              })
              session.on("seek", (millisecond: number) => {
                this.playerController.seek(millisecond / 1000)
              })
              session.on("setSpeed", (speed: number) => {
                this.playerController.setSpeed(speed)
              })
              session.on("toggleFavorite", (assetId: string) => {
                this.toggleFavorite(assetId)
              })
              if (sessionType === "audio") {
                session.on("setTargetLoopMode", (mode: avSession.LoopMode) => {
                  this.playerController.setLoopMode(
                    mode === avSession.LoopMode.LOOP_MODE_SINGLE
                      ? PlaylistMode.File
                      : mode === avSession.LoopMode.LOOP_MODE_LIST
                        ? PlaylistMode.Playlist
                        : PlaylistMode.None,
                  )
                })
              }
              if (sessionType === "video") {
                session.on("fastForward", (second?: number) => {
                  const forwardLength = preferenceManager.get("skipForwardLength", 10000) as number
                  this.playerController.seek(forwardLength / 1000, true)
                })
                session.on("rewind", (second?: number) => {
                  const backwardLength = preferenceManager.get("skipBackLength", 10000) as number
                  this.playerController.seek(-backwardLength / 1000, true)
                })
              }
              const playlistIndex = this.playerController.getPlaylistIndex()
              if (playlistIndex >= 0) this.updatePlaylistPosition(session, playlistIndex)

              return Promise.all([
                sessionType === "video"
                  ? session.setMediaCenterControlType([
                      "setLoopMode",
                      "rewind",
                      "fastForward",
                      "toggleFavorite",
                    ])
                  : Promise.resolve(),
                session.setSupportedLoopModes([
                  avSession.LoopMode.LOOP_MODE_SEQUENCE,
                  avSession.LoopMode.LOOP_MODE_LIST,
                  avSession.LoopMode.LOOP_MODE_SINGLE,
                ]),
                session.setSupportedPlaySpeeds([0.25, 0.5, 0.75, 1, 1.25, 1.5, 1.75, 2]),
                session.setBackgroundPlayMode(avSession.BackgroundPlayMode.ENABLE_BACKGROUND_PLAY),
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

  destroy(): Promise<void> {
    this.playerController.removeEventObserver(this)
    preferenceManager.onBackgroundVideoChange()
    windowManager.setWindowKeepScreenOn(false)
    if (this.backgroundActive) this.setBackgroundActive(false)
    if (this.applicationStateRegistered)
      this.context
        .getApplicationContext()
        .off("applicationStateChange", this.applicationStateChangeCallback)
    if (this.windowStageStateRegistered) this.windowStage.off("windowStageEvent")
    const session = this.session
    if (!session) return Promise.resolve()
    this.session = undefined
    session.off("play")
    session.off("pause")
    session.off("seek")
    session.off("setSpeed")
    session.off("setTargetLoopMode")
    session.off("toggleFavorite")
    session.off("playNext")
    session.off("playPrevious")
    session.off("fastForward")
    session.off("rewind")
    return session.destroy().then(() => {
      this.metadata = { assetId: "" }
      this.avState = { state: 0 }
      this.paused = false
      this.caching = false
      this.backgroundActive = false
      this.screenActive = true
      this.playPreviousRegistered = false
      this.playNextRegistered = false
      this.applicationStateRegistered = false
      this.windowStageStateRegistered = false
      this.serverId = ""
    })
  }
}
