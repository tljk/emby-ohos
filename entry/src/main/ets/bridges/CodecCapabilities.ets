interface ICodecCapabilities {
  getMaxH264Level(): number
  supportsAv1(): boolean
  supportsHevc(): boolean
}

export class CodecCapabilities implements ICodecCapabilities {
  static readonly methods: Array<string> = ["getMaxH264Level", "supportsAv1", "supportsHevc"]

  getMaxH264Level(): number {
    return 52
  }

  supportsAv1(): boolean {
    return false
  }

  supportsHevc(): boolean {
    return true
  }
}
