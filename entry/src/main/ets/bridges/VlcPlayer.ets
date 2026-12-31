import {
  AudioTrack,
  EventObserver,
  Media,
  Playlist,
  PlaylistMode,
  SubtitleTrack,
  VideoTrack,
} from "@mpv-ohos/mpv-arkts"
import { webview } from "@kit.ArkWeb"
import { avSession } from "@kit.AVSessionKit"
import { backgroundTaskManager } from "@kit.BackgroundTasksKit"
import { common, wantAgent, WantAgent } from "@kit.AbilityKit"
import { windowManager } from "../common/Window"
import { preferenceManager } from "../common/Preference"
import { PlayerController, ScaleMode } from "../common/Player"
import { VideoController } from "../common/Video"
import { PiPController } from "../common/PiP"
import { SessionController } from "../common/Session"
import {
  PlaybackQueueItem,
  PlaybackMediaSource,
  PlaybackMediaStream,
  PlaybackPerson,
} from "../interfaces/PlaybackTypes"
import { getAccessToken } from "./CredentialManager"
import { TraceLog } from "../common/Logger"

type JsonText = string
type PlayerCommandValue = string | number | boolean | null

interface CustomScaleMode {
  mode: string
  zoom?: number
}
interface SubtitleAppearance {
  dropShadow?: string
  textBackground?: string
  textBackgroundOpacity?: string
  textColor?: string
  positionBottom?: string
  positionTop?: string
  textSize?: string
}
interface IVlcPlayer {
  destroyVlc(playerId: string): boolean
  movePlaylistItem(oldIndex: number, newIndex: number): void
  playAudioVlc(
    isLocal: boolean,
    itemsJson: JsonText,
    mediaSourceJson: JsonText,
    startIndex: number,
    startPositionMs: number,
    shuffle: boolean,
    fullscreen: boolean,
    itemPageIndex: number,
  ): void
  playVideo(
    playerId: string,
    isLocal: boolean,
    itemId: string,
    itemJson: JsonText,
    mediaSourceJson: JsonText,
    isTranscoding: boolean,
    startPositionMs: number,
    videoStreamIndex: number,
    audioStreamIndex: number,
    subtitleStreamIndex: number,
    posterUrl: string | null,
  ): void
  queueItems(itemsJson: JsonText, next: boolean): void
  removePlaylistItem(index: number): void
  seekRelative(value: number): void
  sendLocalPlaybackCommand(playerId: string, name: string, value: PlayerCommandValue): void
  setAudioStreamIndex(index: number): void
  setFavorite(itemId: string, isFavorite: boolean): void
  setLyrics(itemId: string, lyrics: string): void
  setSleepTimer(modeJson: JsonText, endTimeJson: JsonText | null | undefined): void
  setSubtitleStreamIndex(index: number): void
  stop(playerId: string, destroyPlayer: boolean): boolean
  streamAndSaveEnabled(serverId: string): boolean
  volumeDown(): void
  volumeUp(): void
}

export class OhosVlcPlayer implements IVlcPlayer, EventObserver {
  static readonly methods: Array<string> = [
    "destroyVlc",
    "movePlaylistItem",
    "playAudioVlc",
    "playAudio",
    "playVideo",
    "queueItems",
    "removePlaylistItem",
    "seekRelative",
    "sendLocalPlaybackCommand",
    "setAudioStreamIndex",
    "setFavorite",
    "setLyrics",
    "setSleepTimer",
    "setSubtitleStreamIndex",
    "stop",
    "streamAndSaveEnabled",
    "volumeDown",
    "volumeUp",
  ]
  private embedId: string = ""
  private fileActive: boolean = false
  private lastPositionUpdateMs: number = 0
  private lastCacheUpdateMs: number = 0
  private isChangingStream: boolean = false
  private backgroundActive: boolean = false
  private timer: number | undefined = undefined
  private timerMode: "AfterItem" | "AtTime" | "None" = "None"
  private playlistIdMap = new Map<number, string>()
  private tracklistIdMap = new Map<number, string>()
  private batchItems: Array<PlaybackQueueItem> = []
  private playlistItems: Array<PlaybackQueueItem> = []
  private mediaStreams: Array<PlaybackMediaStream> = []
  private playItemPosterUrl: string | undefined = undefined
  private playlistStartIndex: number | undefined = undefined
  private playlistShuffleStart: boolean | undefined = undefined
  private playItemStartPosition: number | undefined = undefined
  private videoStreamStartIndex: number | undefined = undefined
  private audioStreamStartIndex: number | undefined = undefined
  private subtitleStreamStartIndex: number | undefined = undefined
  private currentItemId: string = ""
  private currentMediaSourceId: string = ""
  private targetPlayerName: "VlcAudioPlayer" | "VlcVideoPlayer" = "VlcAudioPlayer"

  private get volume(): number {
    return preferenceManager.get("volume", 100) as number
  }

  private set volume(level: number) {
    preferenceManager.set("volume", level)
  }

  private get context(): common.UIAbilityContext {
    return AppStorage.get<common.UIAbilityContext>("context")!
  }

  private get webviewController(): webview.WebviewController {
    return AppStorage.get<webview.WebviewController>("webview")!
  }

  private get playerController(): PlayerController {
    return AppStorage.get<PlayerController>("player")!
  }

  private get videoController(): VideoController {
    return AppStorage.get<VideoController>("video")!
  }

  private get pipController(): PiPController | undefined {
    return AppStorage.get<PiPController>("pip")
  }

  private get sessionController(): SessionController {
    return AppStorage.get<SessionController>("session")!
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

  private setSubtitleAppearance(settings: SubtitleAppearance): void {
    const scales = new Map<string, number>([
      ["smaller", 0.5],
      ["small", 0.7],
      ["medium", 1],
      ["large", 1.3],
      ["larger", 1.72],
      ["extralarge", 2],
    ])
    const fontSize = 38 * (scales.get(settings.textSize ?? "") ?? 1)
    const bottom = Number(settings.positionBottom ?? "10")
    const margin = (Number.isFinite(bottom) ? Math.max(0, Math.min(100, bottom)) : 10) * 7.2
    const opacity = Number(settings.textBackgroundOpacity ?? "1")
    const alpha = Math.round(
      (Number.isFinite(opacity) ? Math.max(0, Math.min(1, opacity)) : 1) * 255,
    )
      .toString(16)
      .padStart(2, "0")
    const background = settings.textBackground ?? "transparent"
    const backgroundColor = /^#[0-9a-fA-F]{6}$/.test(background)
      ? `#${alpha}${background.substring(1)}`
      : "#00000000"
    const color = settings.textColor ?? "#ffffff"
    let borderSize = 0
    let shadowOffset = 0
    let shadowColor = "#000000"
    switch (settings.dropShadow ?? "dropshadow") {
      case "none":
        break
      case "uniform":
        borderSize = 2
        break
      case "raised":
        borderSize = 1
        shadowOffset = 1
        break
      case "depressed":
        borderSize = 1
        shadowOffset = 1
        shadowColor = "#ffffff"
        break
      default:
        shadowOffset = 2
        break
    }
    this.playerController.setSubtitleAppearance(
      fontSize,
      /^#[0-9a-fA-F]{6}$/.test(color) ? color : "#ffffff",
      backgroundColor,
      margin,
      borderSize,
      shadowOffset,
      shadowColor,
    )
  }

  private getMetadata(item: PlaybackQueueItem, posterUrl?: string): avSession.AVMetadata {
    const metadata: avSession.AVMetadata = {
      assetId: item.Id,
      duration: Math.floor((item.RunTimeTicks ?? 0) / 10000),
      skipIntervals: avSession.SkipIntervals.SECONDS_10,
    }
    const title = item.Name ?? undefined
    const artist = item.Artists?.join(", ")
    const album = item.Album ?? undefined
    const mediaImage = item.image ?? posterUrl
    const isFavorite = item.UserData?.IsFavorite
    if (title !== undefined) metadata.title = title
    if (artist !== undefined) metadata.artist = artist
    if (album !== undefined) metadata.album = album
    if (mediaImage !== undefined) metadata.mediaImage = mediaImage
    if (item.Composers && item.Composers.length > 0)
      metadata.composer = item.Composers.map((person: PlaybackPerson) => person.Name ?? "")
        .filter((name: string) => name.length > 0)
        .join("")
    if (isFavorite !== undefined) this.sessionController.setFavorite(isFavorite)
    return metadata
  }

  private prepareVideo(): void {
    const videoStream =
      this.mediaStreams.find(
        (stream: PlaybackMediaStream) =>
          stream.Type === "Video" && stream.Index === this.videoStreamStartIndex,
      ) ?? this.mediaStreams.find((stream: PlaybackMediaStream) => stream.Type === "Video")
    if (videoStream?.Width && videoStream?.Height) {
      this.videoController.setVideoAspect(videoStream.Width / videoStream.Height)
      this.pipController?.setContentSize(videoStream.Width, videoStream.Height)
      this.sessionController.setContentSize(videoStream.Width, videoStream.Height)
    }
    windowManager.onBrightnessInfoChange((level: number) => {
      this.emitBrightnessChange(level)
    }, true)
    preferenceManager.onSubtitleAppearanceChange((data: string) => {
      this.setSubtitleAppearance(JSON.parse(data) as SubtitleAppearance)
    }, true)
    this.pipController?.create()
    this.webviewController.runJavaScript(`
      (() => {
        const id = ${JSON.stringify(this.embedId)}
        if (document.getElementById(id)) return
        const surface = document.createElement("embed")
        surface.id = id
        surface.type = "native/video"
        surface.style.position = "fixed"
        surface.style.width = "100vw"
        surface.style.height = "100vh"
        document.body.insertBefore(surface, document.body.firstChild)
      })()
    `)
  }

  private cleanupVideo(): void {
    this.videoController.setVideoAspect(0)
    this.pipController?.setContentSize(1920, 1080)
    this.sessionController.setContentSize(1920, 1080)
    windowManager.onBrightnessInfoChange()
    windowManager.setBrightness(-1)
    preferenceManager.onSubtitleAppearanceChange()
    this.pipController?.destroy()
    this.webviewController.runJavaScript(`
      document.getElementById(${JSON.stringify(this.embedId)})?.remove()
    `)
  }

  private prepareAudio(): void {
    this.setBackgroundActive(true)
    this.sessionController.create(this.targetPlayerName === "VlcAudioPlayer" ? "audio" : "video")
    this.playerController.addEventObserver(this)
    this.playerController.create()
    this.playerController.setVolume(this.volume)
  }

  private cleanupAudio(): void {
    this.setBackgroundActive(false)
    this.sessionController.destroy()
    this.playerController.removeEventObserver(this)
    this.playerController.destroy()
  }

  private fireTimer() {
    this.timer = undefined
    this.timerMode = "None"
    this.onPropertyChanged(
      "sleep-timer",
      JSON.stringify({ sleepTimerMode: this.timerMode, sleepTimerEndTime: null }),
    )
    this.onEvent(0, "sleep-timer-fired")
  }

  private resolveExternalPath(stream: PlaybackMediaStream): string {
    const serverId = this.playlistItems[0].ServerId!
    const baseUrl = AppStorage.get<string>(`embyServerAddress_${serverId}`)!
    const path =
      `Videos/${encodeURIComponent(this.currentItemId)}/${encodeURIComponent(this.currentMediaSourceId)}` +
      `/Subtitles/${stream.Index}/Stream.${encodeURIComponent(stream.Codec ?? "srt")}`
    return `${baseUrl}/emby/${path}?api_key=${encodeURIComponent(getAccessToken(serverId))}`
  }

  private loadLyrics(item: PlaybackQueueItem): void {
    const itemId = JSON.stringify(item.Id)
    const serverId = JSON.stringify(item.ServerId ?? "")
    this.webviewController.runJavaScript(`
      require(["modules/emby-apiclient/connectionmanager.js"], function(connectionmanager) {
        const item = { Id: ${itemId}, ServerId: ${serverId} }
        const apiClient = connectionmanager.default.getApiClient(item)
        apiClient.getItem(apiClient.getCurrentUserId(), item.Id, {
          ExcludeFields: "Chapters,People,Overview,MediaStreams"
        }).then(function(fullItem) {
          var sources = fullItem.MediaSources || []
          var lyrics = ""
          for (var i = 0; i < sources.length && !lyrics; i++) {
            var streams = sources[i].MediaStreams || []
            for (var j = 0; j < streams.length; j++) {
              var stream = streams[j]
              if (stream.Type === "Subtitle" && stream.Title === "Lyrics" && stream.Extradata) {
                lyrics = stream.Extradata
                break
              }
            }
          }
          window.AndroidVlcPlayer.setLyrics(${itemId}, lyrics)
        })
      })
    `)
  }

  private startPlaylist(): void {
    const playlistIds = this.playerController.open(
      {
        medias: this.playlistItems.map((item: PlaybackQueueItem): Media => ({ uri: item.source })),
        index: this.playlistStartIndex,
      } as Playlist,
      this.playlistShuffleStart,
    )
    for (let i = 0; i < playlistIds.length; i++) {
      this.playlistIdMap.set(playlistIds[i], this.playlistItems[i].PlaylistItemId)
    }
    if (this.playlistShuffleStart) this.onEvent(0, "playlist-changed")
  }

  private emitPlayerCall(call: string): void {
    this.webviewController.runJavaScript(`window.${this.targetPlayerName}.${call}`)
  }

  private emitBrightnessChange(brightness: number, changedByUser: boolean = true) {
    this.emitPlayerCall(`notifyBrightnessChange(${Math.round(brightness * 100)},${changedByUser})`)
  }

  private emitVolumeChange(volume: number, changedByUser: boolean = true): void {
    this.emitPlayerCall(`notifyVolumeChange(${volume},${changedByUser})`)
  }

  private emitCacheUpdate(start: number | null, end: number | null): void {
    this.emitPlayerCall(`onCacheUpdate(${JSON.stringify(start)},${JSON.stringify(end)})`)
  }

  private emitSeekableRangeUpdate(start: number, end: number): void {
    this.emitPlayerCall(`onSeekableRangeUpdate(${JSON.stringify(start)},${JSON.stringify(end)})`)
  }

  private emitPlaylistChanged(playlistItemIds: Array<string>, currentIndex: number) {
    this.emitPlayerCall(`onPlaylistChanged(${JSON.stringify(playlistItemIds)},${currentIndex})`)
  }

  onEvent(id: number, name: string): void {
    switch (name) {
      case "start-file":
        this.lastPositionUpdateMs = 0
        this.lastCacheUpdateMs = 0
        this.fileActive = true
        break
      case "playback-restart":
        this.lastPositionUpdateMs = 0
        this.lastCacheUpdateMs = 0
        break
      case "file-loaded":
        this.isChangingStream = false
        const tracklistIds = this.playerController.getTracklistIds()
        for (let i = 0; i < tracklistIds.length; i++) {
          this.tracklistIdMap.set(i, tracklistIds[i])
        }
        if (this.videoStreamStartIndex !== undefined && this.videoStreamStartIndex >= 0) {
          this.playerController.setVideoTrack(
            new VideoTrack(this.tracklistIdMap.get(this.videoStreamStartIndex)),
          )
          this.videoStreamStartIndex = undefined
        }
        if (this.audioStreamStartIndex !== undefined && this.audioStreamStartIndex >= 0) {
          this.setAudioStreamIndex(this.audioStreamStartIndex)
          this.audioStreamStartIndex = undefined
        }
        if (this.subtitleStreamStartIndex !== undefined) {
          this.setSubtitleStreamIndex(this.subtitleStreamStartIndex)
          this.subtitleStreamStartIndex = undefined
        }
        if (this.playItemStartPosition !== undefined && this.playItemStartPosition > 0) {
          this.playerController.seek(this.playItemStartPosition / 1000)
          this.playItemStartPosition = undefined
        }
        this.playerController.play()
        break
      case "end-file":
        this.lastPositionUpdateMs = 0
        this.lastCacheUpdateMs = 0
        this.fileActive = false
        if (this.isChangingStream) {
          this.isChangingStream = false
          return
        }
        if (this.timerMode === "AfterItem") this.fireTimer()
        break
      case "playlist-changed":
        const currentIndex = this.playerController.getPlaylistIndex()
        const playlistItemIds = this.playerController
          .getPlaylistIds()
          .map((playlistId: number) => this.playlistIdMap.get(playlistId)!)
        this.emitPlaylistChanged(playlistItemIds, currentIndex)
        break
      default:
    }
    this.emitPlayerCall(`onEvent(${JSON.stringify(name)})`)
  }

  onPropertyChanged(property: string, value?: number | boolean | string): void {
    let overrideName: string | undefined = undefined
    let overrideValue: number | boolean | string | null | undefined = undefined
    switch (property) {
      case "playlist-playing-pos":
        overrideName = "playlist-pos"
        if (typeof value === "number") {
          this.onPropertyChanged(
            "playlist-playing-id",
            value < 0 ? value : this.playerController.getPlaylistId(value),
          )
        }
        break
      case "playlist-playing-id":
        if (typeof value === "number") {
          overrideName = "playlistItemId"
          overrideValue = this.playlistIdMap.get(value) ?? null
          const playlistItem = overrideValue
            ? this.playlistItems.find(
              (item: PlaybackQueueItem) => item.PlaylistItemId === overrideValue,
            )
            : undefined
          if (playlistItem) {
            this.currentItemId = playlistItem.Id
            this.sessionController.setServerId(playlistItem.ServerId ?? "")
            this.sessionController.setMetadata(
              this.getMetadata(playlistItem, this.playItemPosterUrl),
            )
            if (playlistItem.MediaType === "Audio") this.loadLyrics(playlistItem)
          }
        }
        break
      case "time-pos/full":
        overrideName = "time-pos"
        if (typeof value === "number") {
          const now = Date.now()
          if (now - this.lastPositionUpdateMs < 250) return
          this.lastPositionUpdateMs = now
          overrideValue = value * 1000
        } else {
          overrideValue = null
        }
        break
      case "duration/full":
        overrideName = "duration"
        if (typeof value === "number") {
          overrideValue = value * 1000
          this.emitSeekableRangeUpdate(0, value * 1000)
        } else {
          overrideValue = null
          this.emitSeekableRangeUpdate(0, 0)
        }
        break
      case "volume":
        if (typeof value !== "number") return
        this.volume = value
        this.emitVolumeChange(value)
        break
      case "mute":
        if (typeof value !== "boolean") return
        this.emitVolumeChange(value ? 0 : this.volume)
        break
      case "sub-delay":
        if (typeof value !== "number") return
        overrideValue = value * 1000
        break
      case "demuxer-cache-time":
        if (typeof value === "number") {
          const now = Date.now()
          if (now - this.lastCacheUpdateMs < 500) return
          const position = this.playerController.getTimePosition()
          if (position < value) {
            this.lastCacheUpdateMs = now
            this.emitCacheUpdate(position * 1000, value * 1000)
          }
        } else {
          this.emitCacheUpdate(null, null)
        }
        return
      default:
    }
    overrideName = overrideName === undefined ? property : overrideName
    overrideValue = overrideValue === undefined ? value : overrideValue
    this.emitPlayerCall(
      `onPropertyChange(${JSON.stringify(overrideName)},${JSON.stringify(overrideValue)})`,
    )
  }

  setLyrics(itemId: string, lyrics: string): void {
    if (itemId === this.currentItemId) this.sessionController.setLyrics(lyrics)
  }

  setFavorite(itemId: string, isFavorite: boolean): void {
    const item = this.playlistItems.find((entry) => entry.Id === itemId)
    if (!item || itemId !== this.currentItemId) return
    item.UserData = item.UserData ?? {}
    item.UserData.IsFavorite = isFavorite
    this.sessionController.setFavorite(isFavorite)
  }

  @TraceLog()
  destroyVlc(playerId: string): boolean {
    if (
      (playerId === "exoaudioplayer" && this.targetPlayerName === "VlcVideoPlayer") ||
      (playerId === "exovideoplayer" && this.targetPlayerName === "VlcAudioPlayer")
    )
      return false
    this.fileActive = false
    this.isChangingStream = false
    this.backgroundActive = false
    this.playlistIdMap.clear()
    this.tracklistIdMap.clear()
    if (this.timer) {
      clearTimeout(this.timer)
      this.timer = undefined
      this.timerMode = "None"
    }
    this.cleanupAudio()
    this.cleanupVideo()
    this.embedId = ""
    this.onEvent(0, "shutdown")
    return true
  }

  movePlaylistItem(oldIndex: number, newIndex: number): void {
    this.playerController.movePlaylistItem(oldIndex, newIndex)
    this.onEvent(0, "playlist-changed")
  }

  playAudioVlc(
    isLocal: boolean,
    itemsJson: JsonText,
    mediaSourceJson: JsonText,
    startIndex: number,
    startPositionMs: number,
    shuffle: boolean,
    fullscreen: boolean,
    itemPageIndex: number,
  ): void {
    if (itemPageIndex === 0) this.batchItems = []
    const items = JSON.parse(itemsJson) as Array<PlaybackQueueItem>
    this.batchItems = this.batchItems.concat(items)
    if (startIndex < 0 || this.batchItems.length <= startIndex) return
    const batchItemsJson = JSON.stringify(this.batchItems)
    this.batchItems = []
    this.playAudio(
      isLocal,
      batchItemsJson,
      mediaSourceJson,
      startIndex,
      startPositionMs,
      shuffle,
      fullscreen,
    )
  }

  @TraceLog()
  playAudio(
    isLocal: boolean,
    itemsJson: JsonText,
    mediaSourceJson: JsonText,
    startIndex: number,
    startPositionMs: number,
    shuffle: boolean,
    fullscreen: boolean,
  ): void {
    this.targetPlayerName = "VlcAudioPlayer"
    this.playlistStartIndex = startIndex
    this.playlistShuffleStart = shuffle
    this.playItemStartPosition = startPositionMs
    this.mediaStreams = (JSON.parse(mediaSourceJson) as PlaybackMediaSource).MediaStreams ?? []
    this.playlistItems = JSON.parse(itemsJson) as Array<PlaybackQueueItem>
    this.prepareAudio()
    this.startPlaylist()
  }

  @TraceLog()
  playVideo(
    playerId: string,
    isLocal: boolean,
    itemId: string,
    itemJson: JsonText,
    mediaSourceJson: JsonText,
    isTranscoding: boolean,
    startPositionMs: number,
    videoStreamIndex: number,
    audioStreamIndex: number,
    subtitleStreamIndex: number,
    posterUrl: string | null,
  ): void {
    this.targetPlayerName = "VlcVideoPlayer"
    if (!this.embedId) this.embedId = `emby-video-${Date.now()}`
    this.playItemPosterUrl = posterUrl ?? undefined
    this.playItemStartPosition = startPositionMs
    this.videoStreamStartIndex = videoStreamIndex
    this.audioStreamStartIndex = audioStreamIndex
    this.subtitleStreamStartIndex = subtitleStreamIndex
    const mediaSource = JSON.parse(mediaSourceJson) as PlaybackMediaSource
    this.currentItemId = itemId
    this.currentMediaSourceId = mediaSource.Id ?? ""
    this.mediaStreams = mediaSource.MediaStreams ?? []
    const item = JSON.parse(itemJson) as PlaybackQueueItem
    item.source = playerId
    this.playlistItems = [item]
    this.playlistStartIndex = 0
    this.prepareAudio()
    this.prepareVideo()
    if (this.targetPlayerName === "VlcVideoPlayer" && this.fileActive) {
      this.isChangingStream = true
      this.playlistIdMap.clear()
      this.tracklistIdMap.clear()
      this.playerController.stop()
    }
    this.startPlaylist()
  }

  queueItems(itemsJson: JsonText, next: boolean): void {
    const index = next ? this.playerController.getPlaylistIndex() + 1 : undefined
    const items = JSON.parse(itemsJson) as Array<PlaybackQueueItem>
    for (let i = 0; i < items.length; i++) {
      const item = items[i]
      const playlistId = this.playerController.addPlaylistItem(
        { uri: item.source },
        index === undefined ? undefined : index + i,
      )
      this.playlistIdMap.set(playlistId, item.PlaylistItemId)
      this.playlistItems.push(item)
    }
    this.onEvent(0, "playlist-changed")
  }

  removePlaylistItem(index: number): void {
    const playlistId = this.playerController.removePlaylistItem(index)
    const itemId = this.playlistIdMap.get(playlistId)
    this.playlistIdMap.delete(playlistId)
    const itemIndex = this.playlistItems.findIndex((entry) => entry.PlaylistItemId === itemId)
    if (itemIndex >= 0) this.playlistItems.splice(itemIndex, 1)
    this.onEvent(0, "playlist-changed")
  }

  seekRelative(value: number): void {
    this.playerController.seek(value / 1000, true)
  }

  sendLocalPlaybackCommand(playerId: string, name: string, value: PlayerCommandValue): void {
    switch (name) {
      case "playpause":
        this.playerController.playOrPause()
        break
      case "pause":
        this.playerController.pause()
        break
      case "unpause":
        this.playerController.play()
        break
      case "setposition":
        this.playerController.seek(Number(value) / 1000)
        break
      case "setvolume":
        this.playerController.setVolume(Number(value))
        break
      case "setmute":
        this.playerController.setMute(value === "true")
        break
      case "setPlaybackRate":
        this.playerController.setSpeed(Number(value))
        break
      case "setaspectratio":
        switch (value as string) {
          case "cover":
            this.playerController.setScaleMode(ScaleMode.Stretch)
            break
          case "fill":
            this.playerController.setScaleMode(ScaleMode.Fill)
            break
          case "smartcover":
          case "auto":
            this.playerController.setScaleMode(ScaleMode.Fit)
            break;
          default:
            const custom = JSON.parse(value as string) as CustomScaleMode
            if (custom.mode === "customzoom") {
              this.playerController.setScaleMode(ScaleMode.Zoom, custom.zoom)
            }
            break
        }
        break
      case "setRepeatMode":
        switch (value as string) {
          case "RepeatOne":
            this.playerController.setLoopMode(PlaylistMode.File)
            break
          case "RepeatAll":
            this.playerController.setLoopMode(PlaylistMode.Playlist)
            break
          default:
            this.playerController.setLoopMode(PlaylistMode.None)
            break
        }
        break
      case "setShuffle":
        this.playerController.setShuffle(value === true)
        this.onEvent(0, "playlist-changed")
        break
      case "nextTrack":
        this.playerController.next()
        break
      case "prevTrack":
        this.playerController.previous()
        break
      case "playAtIndex":
        this.playerController.jump(Number(value))
        break
      case "setbrightness": {
        windowManager.setBrightness(Number(value) / 100)
        break
      }
      case "setSubtitleOffset":
        this.playerController.setSubtitleOffset(Number(value) / 1000)
        break
      case "incrementSubtitleOffset":
        this.playerController.setSubtitleOffset(Number(value) / 1000, true)
        break
      default:
    }
  }

  setSleepTimer(modeJson: JsonText, endTimeJson: JsonText | null | undefined): void {
    if (this.timer) {
      clearTimeout(this.timer)
      this.timer = undefined
    }
    this.timerMode = JSON.parse(modeJson)
    const endTime = endTimeJson ? (JSON.parse(endTimeJson) as string) : null
    if (this.timerMode === "AtTime" && endTime) {
      const delay = new Date(endTime).getTime() - Date.now()
      if (delay > 0) {
        this.timer = setTimeout(() => {
          this.fireTimer()
        }, delay)
      }
    }
    this.onPropertyChanged(
      "sleep-timer",
      JSON.stringify({ sleepTimerMode: this.timerMode, sleepTimerEndTime: endTime }),
    )
  }

  setAudioStreamIndex(index: number): void {
    const stream = this.mediaStreams[index]
    if (index < 0) {
      this.playerController.setAudioTrack(AudioTrack.no())
    } else if (this.tracklistIdMap.get(index)) {
      this.playerController.setAudioTrack(new AudioTrack(this.tracklistIdMap.get(index)))
    } else {
      this.tracklistIdMap.set(
        index,
        this.playerController.setAudioTrack(
          AudioTrack.uri(stream.DeliveryUrl ?? this.resolveExternalPath(stream)),
        ),
      )
    }
  }

  setSubtitleStreamIndex(index: number): void {
    const stream = this.mediaStreams[index]
    if (index < 0) {
      this.playerController.setSubtitleTrack(SubtitleTrack.no())
    } else if (this.tracklistIdMap.get(index)) {
      this.playerController.setSubtitleTrack(new SubtitleTrack(this.tracklistIdMap.get(index)))
    } else {
      this.tracklistIdMap.set(
        index,
        this.playerController.setSubtitleTrack(
          SubtitleTrack.uri(stream.DeliveryUrl ?? this.resolveExternalPath(stream)),
        ),
      )
    }
  }

  @TraceLog()
  stop(playerId: string, destroyPlayer: boolean): boolean {
    if (
      (playerId === "exoaudioplayer" && this.targetPlayerName === "VlcVideoPlayer") ||
      (playerId === "exovideoplayer" && this.targetPlayerName === "VlcAudioPlayer")
    )
      return false
    this.fileActive = false
    this.isChangingStream = false
    this.playerController.stop()
    this.playlistIdMap.clear()
    this.tracklistIdMap.clear()
    this.batchItems = []
    this.mediaStreams = []
    this.playlistItems = []
    this.playItemPosterUrl = undefined
    this.playlistStartIndex = undefined
    this.playlistShuffleStart = undefined
    this.playItemStartPosition = undefined
    this.videoStreamStartIndex = undefined
    this.audioStreamStartIndex = undefined
    this.subtitleStreamStartIndex = undefined
    this.currentItemId = ""
    this.currentMediaSourceId = ""
    if (this.timer) {
      clearTimeout(this.timer)
      this.timer = undefined
      this.timerMode = "None"
    }
    if (destroyPlayer) {
      this.destroyVlc(playerId)
    }
    return true
  }

  streamAndSaveEnabled(serverId: string): boolean {
    return false
  }

  volumeDown(): void {
    this.playerController.setVolume(Math.min(this.volume + 5, 100))
  }

  volumeUp(): void {
    this.playerController.setVolume(Math.max(this.volume + 5, 0))
  }
}
