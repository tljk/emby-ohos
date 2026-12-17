type JsonText = string

interface ICredentialManager {
  onServerAddressChanged(serverId: string, address: string): void
  updateCredentials(credentialsJson: JsonText): void
}

export interface UserCredential {
  UserId?: string
  AccessToken?: string
}

export interface ServerCredential {
  Id?: string
  UserId?: string
  AccessToken?: string
  Users?: Array<UserCredential>
}

export interface EmbyCredentials {
  Servers?: Array<ServerCredential>
}

export class OhosCredentialManager implements ICredentialManager {
  static readonly methods: Array<string> = ["onServerAddressChanged", "updateCredentials"]

  onServerAddressChanged(serverId: string, address: string): void {
    AppStorage.setOrCreate(`embyServerAddress_${serverId}`, address)
  }

  updateCredentials(credentialsJson: JsonText): void {
    AppStorage.setOrCreate("embyCredentials", JSON.parse(credentialsJson) as EmbyCredentials)
  }
}

export function getAccessToken(serverId: string): string {
  const server = AppStorage.get<EmbyCredentials>("embyCredentials")!.Servers?.find(
    (entry) => entry.Id === serverId,
  )
  const accessToken =
    server?.Users?.find((user) => user.UserId === server?.UserId)?.AccessToken ??
    server?.AccessToken
  return accessToken!
}
