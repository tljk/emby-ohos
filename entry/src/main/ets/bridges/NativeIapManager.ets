import { webview } from "@kit.ArkWeb"

interface INativeIapManager {
  getPremiereMonthlySku(): string
  getPurchaseInfos(callbackName: string): void
  getUnlockProductSku(): string
  initStore(): void
  isOldUnlockPurchased(): boolean
}

export class NativeIapManager implements INativeIapManager {
  static readonly methods: Array<string> = [
    "getPremiereMonthlySku",
    "getPurchaseInfos",
    "getUnlockProductSku",
    "initStore",
    "isOldUnlockPurchased",
  ]

  private get webviewController(): webview.WebviewController {
    return AppStorage.get<webview.WebviewController>("webview")!
  }

  getPremiereMonthlySku(): string {
    return ""
  }

  getPurchaseInfos(callbackName: string): void {}

  getUnlockProductSku(): string {
    return ""
  }

  initStore(): void {
    this.webviewController.runJavaScript(`
      window.IapManager.onStoreReady()
    `)
  }

  isOldUnlockPurchased(): boolean {
    return false
  }
}
