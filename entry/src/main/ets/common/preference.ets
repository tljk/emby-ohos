import { preferences } from "@kit.ArkData"
import { common } from "@kit.AbilityKit"

export class PreferenceManager {
  private name: string
  private preferenceCache: preferences.Preferences | undefined = undefined

  constructor(name: string) {
    this.name = name
  }

  private get context(): common.UIAbilityContext {
    return AppStorage.get<common.UIAbilityContext>("context")!
  }

  private get preference(): preferences.Preferences {
    if (!this.preferenceCache) {
      this.preferenceCache = preferences.getPreferencesSync(this.context, {
        name: this.name,
        storageType: preferences.StorageType.GSKV,
      })
    }
    return this.preferenceCache
  }

  get(key: string, defaultValue: preferences.ValueType): preferences.ValueType {
    return this.preference.getSync(key, defaultValue)
  }

  set(key: string, value: preferences.ValueType): void {
    this.preference.putSync(key, value)
  }

  delete(key: string): void {
    this.preference.deleteSync(key)
  }

  onSubtitleAppearanceChange(callback?: Callback<string>, immediate: boolean = false) {
    const key = "localplayersubtitleappearance3"
    if (callback) {
      this.preference.on("dataChange", [key], (data: Record<string, preferences.ValueType>) => {
        const jsonText = data[key] as string
        if (jsonText) callback(jsonText)
      })
      if (immediate) {
        const jsonText = this.get(key, "") as string
        if (jsonText) callback(jsonText)
      }
    } else {
      this.preference.off("dataChange", [key])
    }
  }

  onBackgroundVideoChange(callback?: Callback<string>, immediate: boolean = false) {
    const key = "backgroundVideo"
    if (callback) {
      this.preference.on("dataChange", [key], (data: Record<string, preferences.ValueType>) => {
        callback(data[key] as string)
      })
      if (immediate) {
        callback(this.get(key, "") as string)
      }
    } else {
      this.preference.off("dataChange", [key])
    }
  }
}

export const preferenceManager = new PreferenceManager("EmbyAppSettings")
