import { util } from "@kit.ArkTS"
import { hilog } from "@kit.PerformanceAnalysisKit"
import { preferenceManager } from "../common/Preference"

import BuildProfile from "BuildProfile"

type Arg = Object | null | undefined

function traceSlot(value: Arg): string {
  switch (typeof value) {
    case "number":
      return "%{public}d"
    case "object":
      return "%{public}o"
    default:
      return "%{public}s"
  }
}

export function TraceLog(enable: boolean = BuildProfile.DEBUG): MethodDecorator {
  const decorator: MethodDecorator = (target, propertyKey, descriptor): void => {
    if (!enable || typeof propertyKey !== "string") return

    const isStatic = target instanceof Function
    const targetClass = isStatic ? target : target.constructor
    const className = isStatic ? target.name : target.constructor.name
    const functionName = propertyKey

    util.Aspect.addBefore(
      targetClass,
      functionName,
      isStatic,
      (instance: Object, ...args: Array<Arg>): void => {
        const slots = args.map((arg: Arg): string => traceSlot(arg)).join(", ")
        logger.debug(`[%{public}s.%{public}s] <= (${slots})`, className, functionName, ...args)
      },
    )
    util.Aspect.addAfter(
      targetClass,
      functionName,
      isStatic,
      (instance: Object, result: Object | null | undefined): Object | null | undefined => {
        if (result instanceof Promise) {
          result.then(
            (value: Object | null | undefined): void => {
              logger.debug(
                `[%{public}s.%{public}s] => ${traceSlot(value)}`,
                className,
                functionName,
                value,
              )
            },
            (error: Object | null | undefined): void => {
              logger.error(
                `[%{public}s.%{public}s] => ${traceSlot(error)}`,
                className,
                functionName,
                error,
              )
            },
          )
        } else {
          logger.debug(
            `[%{public}s.%{public}s] => ${traceSlot(result)}`,
            className,
            functionName,
            result,
          )
        }
        return result
      },
    )
    descriptor.value = Reflect.get(target, propertyKey)
  }
  return decorator
}

export class Logger {
  private domain: number
  private tag: string
  private enable: boolean | undefined = undefined

  constructor(domain: number, tag: string) {
    this.domain = domain
    this.tag = tag
    hilog.setMinLogLevel(BuildProfile.DEBUG ? hilog.LogLevel.DEBUG : BuildProfile.LOG_LEVEL)
    hilog.setOutputTypeByDomainID(hilog.OutputType.PRIVATE_SANDBOX_WITH_CONSOLE, [0x0000], false)
  }

  private get isEnabled(): boolean {
    if (this.enable === undefined) {
      this.enable = preferenceManager.get("enableLogging", "") === "true"
      if (!this.enable) hilog.clean()
    }
    return this.enable
  }

  debug(format: string, ...args: Array<Arg>): void {
    if (this.isEnabled) hilog.debug(this.domain, this.tag, format, ...args)
  }

  info(format: string, ...args: Array<Arg>): void {
    if (this.isEnabled) hilog.info(this.domain, this.tag, format, ...args)
  }

  warn(format: string, ...args: Array<Arg>): void {
    if (this.isEnabled) hilog.warn(this.domain, this.tag, format, ...args)
  }

  error(format: string, ...args: Array<Arg>): void {
    if (this.isEnabled) hilog.error(this.domain, this.tag, format, ...args)
  }

  fatal(format: string, ...args: Array<Arg>): void {
    if (this.isEnabled) hilog.fatal(this.domain, this.tag, format, ...args)
  }

  getOutputDir(): string {
    return hilog.getOutputDir()
  }
}

export const logger = new Logger(0x0000, "EMBY")
