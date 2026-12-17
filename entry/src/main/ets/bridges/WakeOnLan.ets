interface IWakeOnLan {
  send(broadcastAddress: string, macAddress: string, port: number): void
}

export class OhosWakeOnLan implements IWakeOnLan {
  static readonly methods: Array<string> = ["send"]

  send(broadcastAddress: string, macAddress: string, port: number): void {}
}
