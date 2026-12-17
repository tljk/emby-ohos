import { insightIntent, InsightIntentExecutor } from "@kit.AbilityKit"
import window from "@ohos.window"

export default class PlayIntentExecutor extends InsightIntentExecutor {
  onExecuteInUIAbilityForegroundMode(
    name: string,
    param: Record<string, Object>,
    pageLoader: window.WindowStage,
  ): insightIntent.ExecuteResult | Promise<insightIntent.ExecuteResult> {
    console.log("onExecuteInUIAbilityForegroundMode")
    return Promise.resolve({
      code: 0,
      result: {
        message: "Intent execute succeed",
      },
    } as insightIntent.ExecuteResult)
  }

  onExecuteInUIAbilityBackgroundMode(
    name: string,
    param: Record<string, Object>,
  ): insightIntent.ExecuteResult | Promise<insightIntent.ExecuteResult> {
    console.log("onExecuteInUIAbilityBackgroundMode")
    return Promise.resolve({
      code: 0,
      result: {
        message: "Intent execute succeed",
      },
    } as insightIntent.ExecuteResult)
  }
}
