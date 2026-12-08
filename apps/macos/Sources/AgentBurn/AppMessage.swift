import Foundation

/// The app's error messages. They are kept in English, as the background collector writes some
/// of them into the quota history, and written in the chosen language when shown (`errorText`).
enum AppMessage: String, CaseIterable {
  case cliMissing =
    "AI Usage Radar CLI not found. Choose the native ai-usage-radar-cli executable in Settings."
  case cliTimedOut = "Usage could not be updated in time. Please try again shortly."
  case cliInvalidOutput =
    "The CLI returned an unsupported report. Rebuild the app with the current AI Usage Radar CLI."
  case metricsHistory =
    "Metrics history could not be read or saved. Existing files have been preserved."
  case quotaHistoryRead =
    "Quota history could not be read. The last available readings are preserved."
  case quotaHistorySave = "Quota history could not be saved. Existing readings are preserved."
  case backgroundStart =
    "Background collection could not start. Enable it in Settings → Background quota history."
  case backgroundSettings = "Background quota settings could not be saved."
  case backgroundApproval =
    "Allow AI Usage Radar background activity in System Settings. Quotas are collected while this app is open."
  case backgroundUnavailable =
    "Background collection is unavailable. Enable it in Settings to continue collecting after quitting."
  case collectorSave =
    "Quota collection could not save its readings. Existing history is preserved."
  case claudeAccountSave =
    "Claude account meters could not be saved. The last saved reading is preserved."
  case sharedReport = "The last full scan could not be saved for other devices."
  case dailyMetrics = "Daily metrics could not be saved. Check the history file location."
  case reportCache = "Unable to save report history on this Mac."
  case liveQuota = "Live quota could not be collected. The last reading is preserved."
  case liveCursor = "Live Cursor credits could not be collected. The last reading is preserved."

  var french: String {
    switch self {
    case .cliMissing:
      "CLI d'AI Usage Radar introuvable. Choisissez l'exécutable natif ai-usage-radar-cli dans les Réglages."
    case .cliTimedOut: "L'usage n'a pas pu être mis à jour à temps. Réessayez dans un instant."
    case .cliInvalidOutput:
      "Le CLI a renvoyé un rapport non pris en charge. Recompilez l'app avec le CLI actuel d'AI Usage Radar."
    case .metricsHistory:
      "L'historique des métriques n'a pas pu être lu ou enregistré. Les fichiers existants sont gardés."
    case .quotaHistoryRead:
      "L'historique des quotas n'a pas pu être lu. Les derniers relevés disponibles sont gardés."
    case .quotaHistorySave:
      "L'historique des quotas n'a pas pu être enregistré. Les relevés existants sont gardés."
    case .backgroundStart:
      "Le relevé en arrière-plan n'a pas pu démarrer. Activez-le dans Réglages › Arrière-plan."
    case .backgroundSettings:
      "Les réglages du relevé des quotas en arrière-plan n'ont pas pu être enregistrés."
    case .backgroundApproval:
      "Autorisez l'activité en arrière-plan d'AI Usage Radar dans les Réglages Système. Les quotas sont relevés tant que l'app est ouverte."
    case .backgroundUnavailable:
      "Le relevé en arrière-plan est indisponible. Activez-le dans les Réglages pour continuer après avoir quitté l'app."
    case .collectorSave:
      "Impossible d'enregistrer les relevés de quota. L'historique existant est gardé."
    case .claudeAccountSave:
      "Les jauges du compte Claude n'ont pas pu être enregistrées. Le dernier relevé enregistré est gardé."
    case .sharedReport:
      "Le dernier scan complet n'a pas pu être enregistré pour les autres appareils."
    case .dailyMetrics:
      "Les métriques quotidiennes n'ont pas pu être enregistrées. Vérifiez l'emplacement du fichier d'historique."
    case .reportCache: "Impossible d'enregistrer l'historique des rapports sur ce Mac."
    case .liveQuota: "Le quota n'a pas pu être relevé en direct. Le dernier relevé est gardé."
    case .liveCursor:
      "Les crédits Cursor n'ont pas pu être relevés en direct. Le dernier relevé est gardé."
    }
  }
}

/// The CLI's exit with a status, said by `CLIError.failed`.
let cliExitPrefix = "AI Usage Radar exited with status "
let cliExitSuffix = ". Check your CLI configuration and harness sign-in, then retry."
