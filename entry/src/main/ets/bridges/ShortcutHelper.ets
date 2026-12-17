interface IShortcutHelper {
  setAppShortcuts(shortcutsJson: string): void
  clearAppShortcuts(): void
}

export class OhosShortcutHelper implements IShortcutHelper {
  static readonly methods: Array<string> = ["setAppShortcuts", "clearAppShortcuts"]

  setAppShortcuts(shortcutsJson: string): void {}

  clearAppShortcuts(): void {}
}
