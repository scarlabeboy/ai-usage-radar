use std::{
    env, fs,
    path::{Path, PathBuf},
};

use serde_json::Value;

use crate::home;

/// The Claude subscription tier, read from the Claude Code account file.
///
/// Unlike the JSONL usage logs, `~/.claude.json` records the signed-in
/// account's `oauthAccount`, whose rate-limit tier reveals the plan
/// (e.g. `default_claude_max_20x`).
pub(crate) fn detected_plan_tier() -> Option<String> {
    plan_tier_from_files(&candidate_files())
}

/// The first file with a signed-in account decides: an account without a plan word
/// does not let another account's file (another profile) give its plan.
fn plan_tier_from_files(files: &[PathBuf]) -> Option<String> {
    files
        .iter()
        .find_map(|path| account_from_file(path))
        .and_then(|account| plan_tier_from_account(&account))
}

fn candidate_files() -> Vec<PathBuf> {
    let mut files = Vec::new();
    if let Ok(dirs) = env::var("CLAUDE_CONFIG_DIR") {
        for raw in dirs.split(',').map(str::trim).filter(|dir| !dir.is_empty()) {
            files.push(PathBuf::from(raw).join(".claude.json"));
        }
    }
    if let Some(home) = home::home_dir() {
        files.push(home.join(".claude.json"));
    }
    files
}

fn account_from_file(path: &Path) -> Option<Value> {
    let contents = fs::read_to_string(path).ok()?;
    let mut value = serde_json::from_str::<Value>(&contents).ok()?;
    value
        .get_mut("oauthAccount")
        .filter(|account| account.is_object())
        .map(Value::take)
}

fn plan_tier_from_account(account: &Value) -> Option<String> {
    [
        "userRateLimitTier",
        "organizationRateLimitTier",
        "organizationType",
    ]
    .into_iter()
    .find_map(|key| {
        account
            .get(key)
            .and_then(Value::as_str)
            .filter(|tier| names_a_plan(tier))
    })
    .map(str::to_string)
}

/// Some accounts carry a generic tier (`default_claude_ai`) next to their plan type
/// (`claude_pro`): only a value with a plan word (`pro`, `max`, `ultra`, `5x`, `20x`) tells the plan.
/// Whole words, so `enterprise_provisioned` does not pass for Pro.
fn names_a_plan(tier: &str) -> bool {
    tier.to_ascii_lowercase()
        .split(|c: char| !c.is_ascii_alphanumeric())
        .any(|word| matches!(word, "pro" | "max" | "ultra" | "5x" | "20x"))
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn prefers_user_tier_then_org_tier_then_org_type() {
        let account = json!({
            "organizationRateLimitTier": "default_claude_max_20x",
            "organizationType": "claude_max",
            "userRateLimitTier": null,
        });
        assert_eq!(
            plan_tier_from_account(&account).as_deref(),
            Some("default_claude_max_20x")
        );

        let user_first = json!({
            "userRateLimitTier": "default_claude_pro",
            "organizationRateLimitTier": "default_claude_max_20x",
        });
        assert_eq!(
            plan_tier_from_account(&user_first).as_deref(),
            Some("default_claude_pro")
        );

        let org_type_only = json!({ "organizationType": "claude_max" });
        assert_eq!(
            plan_tier_from_account(&org_type_only).as_deref(),
            Some("claude_max")
        );
    }

    #[test]
    fn skips_a_generic_tier_for_the_plan_type() {
        let account = json!({
            "userRateLimitTier": null,
            "organizationRateLimitTier": "default_claude_ai",
            "organizationType": "claude_pro",
        });
        assert_eq!(
            plan_tier_from_account(&account).as_deref(),
            Some("claude_pro")
        );

        let not_a_plan_word = json!({
            "organizationRateLimitTier": "enterprise_provisioned",
            "organizationType": "claude_max",
        });
        assert_eq!(
            plan_tier_from_account(&not_a_plan_word).as_deref(),
            Some("claude_max")
        );

        let multiplier_only = json!({ "organizationRateLimitTier": "default_claude_20x" });
        assert_eq!(
            plan_tier_from_account(&multiplier_only).as_deref(),
            Some("default_claude_20x")
        );

        let ultra = json!({
            "organizationRateLimitTier": "default_claude_ai",
            "organizationType": "claude_ultra",
        });
        assert_eq!(
            plan_tier_from_account(&ultra).as_deref(),
            Some("claude_ultra")
        );
    }

    #[test]
    fn the_first_signed_in_account_decides() {
        let dir =
            std::env::temp_dir().join(format!("ai-usage-radar-claude-plan-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let write = |name: &str, contents: Value| {
            let path = dir.join(name);
            std::fs::write(&path, contents.to_string()).unwrap();
            path
        };
        let signed_out = write("signed-out.json", json!({ "numStartups": 3 }));
        let team = write(
            "team.json",
            json!({ "oauthAccount": {
                "organizationRateLimitTier": "default_claude_ai",
                "organizationType": "claude_team",
            } }),
        );
        let ultra = write(
            "ultra.json",
            json!({ "oauthAccount": { "organizationType": "claude_ultra" } }),
        );
        let missing = dir.join("missing.json");

        let team_first = plan_tier_from_files(&[team.clone(), ultra.clone()]);
        let skips_files_without_account =
            plan_tier_from_files(&[missing, signed_out, ultra.clone()]);

        std::fs::remove_dir_all(&dir).ok();
        assert_eq!(team_first, None);
        assert_eq!(skips_files_without_account.as_deref(), Some("claude_ultra"));
    }
}
