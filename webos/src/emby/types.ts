/** A sign-in on one server, as it is kept on the TV. */
export type Session = {
  server: string;
  serverName: string;
  userId: string;
  userName: string;
  token: string;
};

export type Stream = {
  Type: "Video" | "Audio" | "Subtitle" | string;
  Index: number;
  Codec?: string;
  Language?: string;
  Title?: string;
  DisplayTitle?: string;
  DisplayLanguage?: string;
  IsDefault?: boolean;
  IsForced?: boolean;
  IsExternal?: boolean;
  IsTextSubtitleStream?: boolean;
  IsInterlaced?: boolean;
  Width?: number;
  Height?: number;
  BitRate?: number;
  Channels?: number;
  ChannelLayout?: string;
  Profile?: string;
  VideoRange?: string;
  VideoRangeType?: string;
  ExtendedVideoType?: string;
  ExtendedVideoSubType?: string;
  AverageFrameRate?: number;
  RealFrameRate?: number;
  DeliveryUrl?: string;
  DeliveryMethod?: string;
};

export type MediaSource = {
  Id: string;
  Name?: string;
  Container?: string;
  Bitrate?: number;
  Size?: number;
  RunTimeTicks?: number;
  MediaStreams?: Stream[];
  SupportsDirectPlay?: boolean;
  SupportsDirectStream?: boolean;
  SupportsTranscoding?: boolean;
  TranscodingUrl?: string;
  DirectStreamUrl?: string;
  DefaultAudioStreamIndex?: number;
  DefaultSubtitleStreamIndex?: number;
  AddApiKeyToDirectStreamUrl?: boolean;
};

export type Chapter = { Name?: string; StartPositionTicks: number; MarkerType?: string };
export type Person = { Id: string; Name: string; Role?: string; Type?: string; PrimaryImageTag?: string };

export type Item = {
  Id: string;
  Name: string;
  Type: string;
  CollectionType?: string;
  OriginalTitle?: string;
  Overview?: string;
  Genres?: string[];
  ProductionYear?: number;
  OfficialRating?: string;
  CommunityRating?: number;
  RunTimeTicks?: number;
  PremiereDate?: string;
  IndexNumber?: number;
  IndexNumberEnd?: number;
  ParentIndexNumber?: number;
  ParentId?: string;
  SeriesId?: string;
  SeriesName?: string;
  SeasonId?: string;
  SeasonName?: string;
  SeriesPrimaryImageTag?: string;
  ImageTags?: Record<string, string>;
  BackdropImageTags?: string[];
  ParentBackdropItemId?: string;
  ParentBackdropImageTags?: string[];
  ParentLogoItemId?: string;
  ParentLogoImageTag?: string;
  PrimaryImageItemId?: string;
  PrimaryImageAspectRatio?: number;
  ProviderIds?: Record<string, string>;
  People?: Person[];
  Chapters?: Chapter[];
  MediaSources?: MediaSource[];
  MediaStreams?: Stream[];
  UserData?: {
    PlaybackPositionTicks?: number;
    PlayedPercentage?: number;
    Played?: boolean;
    IsFavorite?: boolean;
    UnplayedItemCount?: number;
    LastPlayedDate?: string;
  };
  /** The show an episode is of, where its row asked for it. */
  show?: Item;
  /** Pictures in the viewer's language, which go before the server's (see `tmdb.ts`). */
  art?: { poster: string; logo: string };
  /** The marks for its picture, kept in place of its streams (see `quality.ts`). */
  quality?: string[];
};

export const TICKS = 10_000_000;
