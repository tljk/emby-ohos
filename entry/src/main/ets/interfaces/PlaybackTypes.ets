/**
 * Playback-facing subset of Emby's BaseItemDto (not the complete library DTO).
 * itemJson is JSON.stringify(options.item) in native/android/mpvvideoplayer.js.
 * https://dev.emby.media/reference/pluginapi/MediaBrowser.Model.Dto.BaseItemDto.html
 * Optional fields depend on the item type and the API fields requested.
 */
export interface PlaybackItem {
  Id: string
  Name?: string | null
  ServerId?: string | null
  Type?: string | null
  MediaType?: string | null
  Path?: string | null
  Container?: string | null
  RunTimeTicks?: number | null
  IndexNumber?: number | null
  ParentIndexNumber?: number | null
  SeriesId?: string | null
  SeriesName?: string | null
  AlbumId?: string | null
  Album?: string | null
  AlbumArtist?: string | null
  AlbumPrimaryImageTag?: string | null
  Artists?: string[] | null
  Composers?: PlaybackPerson[] | null
  ImageTags?: Record<string, string> | null
  MediaSources?: PlaybackMediaSource[] | null
  MediaStreams?: PlaybackMediaStream[] | null
  UserData?: UserData | null
}

export interface PlaybackPerson {
  Name?: string | null
  Type?: string | null
}

export interface UserData {
  IsFavorite?: boolean
  Played?: boolean
  PlayCount?: number | null
  PlaybackPositionTicks?: number | null
}

/**
 * Playback-facing subset of MediaSourceInfo, serialized as mediaSourceJson.
 * https://dev.emby.media/reference/pluginapi/MediaBrowser.Model.Dto.MediaSourceInfo.html
 * IsLocal and StreamUrl are client-side additions Path is not necessarily a playable URL.
 */
export interface PlaybackMediaSource {
  Id?: string | null
  ItemId?: string | null
  Name?: string | null
  Path?: string | null
  Protocol?: string | null
  Container?: string | null
  Size?: number | null
  RunTimeTicks?: number | null
  Bitrate?: number | null
  IsRemote?: boolean
  IsLocal?: boolean
  IsInfiniteStream?: boolean
  SupportsDirectPlay?: boolean
  SupportsDirectStream?: boolean
  SupportsTranscoding?: boolean
  RequiresOpening?: boolean
  RequiresClosing?: boolean
  OpenToken?: string | null
  LiveStreamId?: string | null
  RequiredHttpHeaders?: Record<string, string> | null
  StreamUrl?: string | null
  DirectStreamUrl?: string | null
  TranscodingUrl?: string | null
  TranscodingContainer?: string | null
  TranscodingSubProtocol?: string | null
  DefaultAudioStreamIndex?: number | null
  DefaultSubtitleStreamIndex?: number | null
  MediaStreams?: PlaybackMediaStream[] | null
}

/**
 * Playback-facing subset of MediaStream.
 * https://dev.emby.media/reference/pluginapi/MediaBrowser.Model.Entities.MediaStream.html
 * The video bridge resolves external subtitle DeliveryUrl before serialization.
 */
export interface PlaybackMediaStream {
  Index: number
  Type: string
  Codec?: string | null
  Language?: string | null
  Title?: string | null
  DisplayTitle?: string | null
  IsDefault?: boolean
  IsForced?: boolean
  IsExternal?: boolean
  IsTextSubtitleStream?: boolean
  SupportsExternalStream?: boolean
  DeliveryMethod?: string | null
  DeliveryUrl?: string | null
  Path?: string | null
  Protocol?: string | null
  BitRate?: number | null
  Channels?: number | null
  ChannelLayout?: string | null
  SampleRate?: number | null
  Width?: number | null
  Height?: number | null
  AverageFrameRate?: number | null
  RealFrameRate?: number | null
  Profile?: string | null
  Level?: number | null
}

/** itemsJson/queueItems payload entries from mpvaudioplayer.js:convertItemToMetadata. */
export interface PlaybackQueueItem extends PlaybackItem {
  PlaylistItemId: string
  source: string
  image: string | null
}
