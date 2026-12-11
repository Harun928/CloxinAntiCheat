-- Server-only secrets. This file is loaded only on the server and must
-- stay out of shared_scripts/files so its contents are never sent to clients.
-- Fill in your own Discord webhook for violation alerts (leave empty to disable).
CloxinServerSecrets = {
    discordWebhookUrl = "",
    -- Identifiers (e.g. "license:...") that are exempt from scoring.
    exemptIdentifiers = {},
}
