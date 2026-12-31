import {
  MpvLib,
  LogObserver,
  EventObserver,
  Media,
  Playlist,
  PlaylistMode,
  AudioTrack,
  SubtitleTrack,
  VideoTrack,
  MpvFormat,
} from "@mpv-ohos/mpv-arkts"
import { Logger } from "./Logger"
import { util } from "@kit.ArkTS"

import BuildProfile from "BuildProfile"

const logger = new Logger(0x0000, "MPV")

export enum ScaleMode {
  Fit,
  Fill,
  Stretch,
  Zoom,
}

export class PlayerController extends XComponentController implements LogObserver, EventObserver {
  private mpv: MpvLib | undefined = undefined
  private eventObservers: Set<EventObserver> = new Set<EventObserver>()
  private options = new Map<string, string>([
    ["config", "no"],
    ["profile", "fast"],
    ["idle", "yes"],
    ["keep-open", "no"],
    ["input-default-bindings", "no"],
    ["input-builtin-bindings", "no"],
    ["prefetch-playlist", "yes"],
    ["osc", "no"],
    ["osd-level", "0"],
    ["vo", "gpu-next"],
    ["gpu-context", "ohos"],
    ["opengl-es", "yes"],
    ["egl-output-format", "rgb10_a2"],
    ["hwdec", "ohcodec"],
    ["hwdec-software-fallback", "yes"],
    ["volume", "100"],
    ["pause", "yes"],
    ["sub-scale-with-window", "no"],
    ["sub-use-margins", "no"],
  ])
  private properties = new Map<string, MpvFormat>([
    ["time-pos/full", MpvFormat.MPV_FORMAT_DOUBLE],
    ["duration/full", MpvFormat.MPV_FORMAT_DOUBLE],
    ["sub-delay", MpvFormat.MPV_FORMAT_DOUBLE],
    ["demuxer-cache-time", MpvFormat.MPV_FORMAT_DOUBLE],
    ["demuxer-cache-duration", MpvFormat.MPV_FORMAT_DOUBLE],
    ["playlist-playing-pos", MpvFormat.MPV_FORMAT_INT64],
    ["volume", MpvFormat.MPV_FORMAT_DOUBLE],
    ["mute", MpvFormat.MPV_FORMAT_FLAG],
    ["speed", MpvFormat.MPV_FORMAT_DOUBLE],
    ["pause", MpvFormat.MPV_FORMAT_FLAG],
    ["paused-for-cache", MpvFormat.MPV_FORMAT_FLAG],
  ])

  onLogMessage(prefix: string, level: string, message: string): void {
    const format = "[%{public}s] %{public}s"
    switch (level) {
      case "fatal":
        logger.fatal(format, prefix, message)
        break
      case "error":
        logger.error(format, prefix, message)
        break
      case "warn":
        logger.warn(format, prefix, message)
        break
      case "info":
        logger.info(format, prefix, message)
        break
      default:
        logger.debug(format, prefix, message)
        break
    }
  }

  onEvent(id: number, name: string): void {
    Array.from(this.eventObservers).forEach((observer: EventObserver) =>
      observer.onEvent(id, name),
    )
    this.onLogMessage("event", "debug", `${name} (${id})`)
  }

  onPropertyChanged(property: string, value?: number | boolean | string): void {
    Array.from(this.eventObservers).forEach((observer: EventObserver) =>
      observer.onPropertyChanged(property, value),
    )
    this.onLogMessage("property", "debug", `${property}: ${value}`)
  }

  onSurfaceCreated(surfaceId: string) {
    this.mpv?.attachSurface(surfaceId)
    this.onLogMessage("surface", "info", `created: ${surfaceId}`)
  }

  onSurfaceChanged(surfaceId: string, rect: SurfaceRect): void {
    this.mpv?.setProperty("ohos-surface-size", `${rect.surfaceWidth}x${rect.surfaceHeight}`)
    this.onLogMessage("surface", "info", `changed: ${surfaceId} ${JSON.stringify(rect)}`)
  }

  onSurfaceDestroyed(surfaceId: string) {
    this.mpv?.detachSurface()
    this.onLogMessage("surface", "info", `destroyed: ${surfaceId}`)
  }

  create(): void {
    if (this.mpv) return
    const mpv = new MpvLib()
    mpv.addEventObserver(this)
    mpv.addLogObserver(this)
    mpv.registerEventCallback()
    mpv.registerLogCallback()
    if (BuildProfile.HTTP_PROXY) this.options.set("http-proxy", BuildProfile.HTTP_PROXY)
    mpv.create()
    mpv.requestLogMessages("debug")
    this.options.forEach((value: string, name: string) => mpv.setOptionString(name, value))
    this.properties.forEach((value: MpvFormat, name: string) => mpv.observeProperty(name, value))
    mpv.initialize()
    this.mpv = mpv
  }

  destroy(): void {
    const mpv = this.mpv
    if (!mpv) return
    this.mpv = undefined
    mpv.detachSurface()
    mpv.destroy()
    mpv.removeEventObserver(this)
    mpv.removeLogObserver(this)
    mpv.removeEventCallbacks()
    mpv.removeLogCallback()
  }

  private loadMedia(item: Media): number {
    const options = new Map<string, string>()
    if (item.httpHeaders && item.httpHeaders.size > 0) {
      const headers: string[] = []
      item.httpHeaders.forEach((value: string, name: string) => {
        const header = `${name}: ${value}`
        const length = util.TextEncoder.create("utf-8").encodeInto(header).length
        headers.push(`%${length}%${header}`)
      })
      options.set("http-header-fields", headers.join(","))
    }
    if (item.start !== undefined) options.set("start", item.start.toString())
    if (item.end !== undefined) options.set("end", item.end.toString())
    this.mpv!.loadFile(this.mediaUri(item.uri), options)
    const count = this.mpv!.getProperty("playlist-count")
    return this.mpv!.getProperty(`playlist/${count - 1}/id`)
  }

  private mediaUri(uri: string): string {
    if (!uri.startsWith("file://")) return uri
    const path = decodeURIComponent(uri.substring(7))
    if (path.startsWith("docs/storage/Users/currentUser/")) return path.substring(4)
    if (path.startsWith("media/")) return `/data/storage/el2/${path}`
    const separator = path.indexOf("/")
    if (separator <= 0) return uri
    const bundle = path.substring(0, separator)
    let relative = path.substring(separator)
    const prefix = "/data/storage/el2/base/"
    if (relative.startsWith(prefix)) relative = relative.substring(prefix.length)
    if (relative.startsWith("/")) relative = relative.substring(1)
    return `/storage/Users/currentUser/appdata/el2/base/${bundle}/${relative}`
  }

  addEventObserver(observer: EventObserver) {
    this.eventObservers.add(observer)
  }

  removeEventObserver(observer: EventObserver) {
    this.eventObservers.delete(observer)
  }

  open(playlist: Playlist, shuffle: boolean = false): Array<number> {
    const playlistIds: Array<number> = []
    playlist.medias.forEach((item: Media) => {
      playlistIds.push(this.loadMedia(item))
    })
    this.setShuffle(shuffle)
    this.mpv!.command(["playlist-play-index", (playlist.index ?? 0).toString()])
    return playlistIds
  }

  stop(): void {
    this.mpv?.command(["stop"])
    this.mpv?.command(["playlist-clear"])
    this.mpv?.command(["playlist-play-index", "none"])
  }

  play(): void {
    this.mpv!.setProperty("pause", false)
  }

  pause(): void {
    this.mpv!.setProperty("pause", true)
  }

  playOrPause(): void {
    if (this.mpv!.getPropertyBool("pause") || this.mpv!.getPropertyBool("eof-reached")) {
      this.play()
    } else {
      this.pause()
    }
  }

  seek(second: number, relative: boolean = false): void {
    this.mpv!.command(["seek", second.toFixed(3), relative ? "relative" : "absolute"])
  }

  next(): void {
    this.mpv!.command(["playlist-next"])
    this.mpv!.setProperty("pause", false)
  }

  previous(): void {
    this.mpv!.command(["playlist-prev"])
    this.mpv!.setProperty("pause", false)
  }

  jump(index: number): void {
    this.mpv!.setProperty("playlist-pos", index)
    this.mpv!.setProperty("pause", false)
  }

  setSpeed(speed: number): void {
    this.mpv!.setProperty("speed", speed)
  }

  setSubtitleOffset(seconds: number, relative: boolean = false): void {
    if (relative) {
      this.mpv!.command(["add", "sub-delay", seconds.toString()])
    } else {
      this.mpv!.setProperty("sub-delay", seconds)
    }
  }

  setVolume(volume: number): void {
    this.mpv!.setProperty("volume", volume)
  }

  setMute(muted: boolean): void {
    this.mpv!.setProperty("mute", muted)
  }

  setSubtitleAppearance(
    fontSize: number,
    color: string,
    backgroundColor: string,
    marginY: number,
    borderSize: number,
    shadowOffset: number,
    shadowColor: string,
  ): void {
    this.mpv!.setProperty("sub-font-size", fontSize)
    this.mpv!.setProperty("sub-color", color)
    const hasBackground = !backgroundColor.startsWith("#00")
    this.mpv!.setProperty(
      "sub-border-style",
      hasBackground ? "background-box" : "outline-and-shadow",
    )
    this.mpv!.setProperty("sub-back-color", hasBackground ? backgroundColor : shadowColor)
    this.mpv!.setProperty("sub-margin-y", marginY)
    this.mpv!.setProperty("sub-align-y", "bottom")
    this.mpv!.setProperty("sub-border-size", borderSize)
    this.mpv!.setProperty("sub-shadow-offset", shadowOffset)
  }

  setLoopMode(mode: PlaylistMode): void {
    this.mpv!.setProperty("loop-file", mode === PlaylistMode.File ? "inf" : "no")
    this.mpv!.setProperty("loop-playlist", mode === PlaylistMode.Playlist ? "inf" : "no")
    this.onPropertyChanged(
      "repeat-mode",
      mode === PlaylistMode.File
        ? "RepeatOne"
        : mode === PlaylistMode.Playlist
          ? "RepeatAll"
          : "RepeatNone",
    )
  }

  setShuffle(shuffle: boolean): void {
    this.mpv!.command([shuffle ? "playlist-shuffle" : "playlist-unshuffle"])
    this.onPropertyChanged("shuffle", shuffle)
  }

  setScaleMode(mode: ScaleMode = ScaleMode.Fit, zoom: number = 1): void {
    this.mpv!.setProperty("video-unscaled", "no")
    this.mpv!.setProperty("keepaspect", mode !== ScaleMode.Stretch)
    this.mpv!.setProperty("panscan", mode === ScaleMode.Fill ? 1 : 0)
    this.mpv!.setProperty(
      "video-zoom",
      mode === ScaleMode.Zoom ? Math.log2(Math.max(0.5, Math.min(3, zoom))) : 0,
    )
    this.onPropertyChanged("scale-mode", mode)
  }

  setVideoTrack(track: VideoTrack): void {
    this.mpv!.setProperty("vid", track.id)
  }

  setAudioTrack(track: AudioTrack): string {
    if (track.isUri) {
      this.mpv!.command(["audio-add", this.mediaUri(track.id), "select"])
    } else {
      this.mpv!.setProperty("aid", track.id)
    }
    return this.mpv!.getPropertyString("aid")
  }

  setSubtitleTrack(track: SubtitleTrack): string {
    if (track.isUri) {
      this.mpv!.command(["sub-add", this.mediaUri(track.id), "select"])
    } else {
      this.mpv!.setProperty("sid", track.id)
    }
    return this.mpv!.getPropertyString("sid")
  }

  addPlaylistItem(item: Media, index?: number): number {
    const count = this.mpv!.getProperty("playlist-count")
    const target = index ?? count
    const playlistId = this.loadMedia(item)
    if (target < count) this.mpv!.command(["playlist-move", count.toString(), target.toString()])
    return playlistId
  }

  removePlaylistItem(index: number): number {
    const playlistId = this.mpv!.getProperty(`playlist/${index}/id`)
    this.mpv!.command(["playlist-remove", index.toString()])
    return playlistId
  }

  movePlaylistItem(before: number, after: number): void {
    const target = before < after ? after + 1 : after
    this.mpv!.command(["playlist-move", before.toString(), target.toString()])
  }

  getPlaylistIds(): Array<number> {
    const playlistIds: Array<number> = []
    const count = this.mpv!.getProperty("playlist-count")
    for (let i = 0; i < count; i++) {
      playlistIds.push(this.mpv!.getProperty(`playlist/${i}/id`))
    }
    return playlistIds
  }

  getPlaylistLength(): number {
    return this.mpv!.getProperty("playlist-count")
  }

  getPlaylistIndex(): number {
    return this.mpv!.getProperty("playlist-pos")
  }

  getPlaylistId(index: number): number {
    return this.mpv!.getProperty(`playlist/${index}/id`)
  }

  getTimePosition(): number {
    return this.mpv!.getProperty("time-pos/full")
  }

  getTracklistIds(): Array<string> {
    const tracklistIds: Array<string> = []
    const count = this.mpv!.getProperty("track-list/count")
    for (let i = 0; i < count; i++) {
      if (this.mpv!.getPropertyBool(`track-list/${i}/external`)) continue
      tracklistIds.push(this.mpv!.getPropertyString(`track-list/${i}/id`))
    }
    return tracklistIds
  }

  getAudioTrackCodec(): string {
    return this.mpv!.getPropertyString(`current-tracks/audio/codec`)
  }
}
