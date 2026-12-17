type JsonText = string

interface IChromecast {
  endSession(): void
  getDevices(): JsonText // JSON array of routes with at least name and id.
  receiverVolumeDown(): void
  receiverVolumeUp(): void
  refreshRoutes(): void
  sendMessage(messageJson: JsonText): void
  setReceiverVolumeLevel(volumePercent: number): void
  startSession(targetId: string): void
  toggleRecieverMuted(): void // Spelling is used as-is by the frontend.
}

export class OhosChromecast implements IChromecast {
  static readonly methods: Array<string> = [
    "endSession",
    "getDevices",
    "receiverVolumeDown",
    "receiverVolumeUp",
    "refreshRoutes",
    "sendMessage",
    "setReceiverVolumeLevel",
    "startSession",
    "toggleRecieverMuted",
  ]

  endSession(): void {}

  getDevices(): JsonText {
    return "[]"
  }

  receiverVolumeDown(): void {}

  receiverVolumeUp(): void {}

  refreshRoutes(): void {}

  sendMessage(messageJson: JsonText): void {}

  setReceiverVolumeLevel(volumePercent: number): void {}

  startSession(targetId: string): void {}

  toggleRecieverMuted(): void {}
}
