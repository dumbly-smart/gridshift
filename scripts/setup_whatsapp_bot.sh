#!/usr/bin/env bash
# Connect the deployed GridShift stack to a WhatsApp Cloud API app.
#
# What it does, in order:
#   1. Asks for the Meta values (hidden input; nothing is echoed, logged or written to disk for long).
#   2. Stores the three credentials in AWS Secrets Manager (creates or updates them).
#   3. Updates ONLY the WhatsApp parameters of the CloudFormation stack, reusing the deployed template
#      and code (every other parameter keeps its previous value). No Lambda rebuild is needed.
#   4. Prints the callback URL and verify token to paste into the Meta dashboard.
#
# Needs: AWS CLI v2 signed in to the account that owns the stack, with permission to manage Secrets
# Manager secrets and update the CloudFormation stack (and its IAM roles).
#
# Usage:  bash scripts/setup_whatsapp_bot.sh [--stack gridshift] [--region ap-south-1] [--dry-run]
set -euo pipefail

STACK="gridshift"
REGION="ap-south-1"
PREFIX="gridshift/whatsapp"
DRY_RUN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --stack) STACK="$2"; shift 2 ;;
    --region) REGION="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

aws_() { aws --region "$REGION" "$@"; }

echo "Checking AWS access..."
aws_ sts get-caller-identity --query Arn --output text >/dev/null
aws_ cloudformation describe-stacks --stack-name "$STACK" --query 'Stacks[0].StackStatus' --output text >/dev/null

ask_secret() {  # ask_secret <prompt> <var>  (hidden input)
  local value
  read -r -s -p "$1: " value; echo
  [ -n "$value" ] || { echo "A value is required." >&2; exit 1; }
  printf -v "$2" '%s' "$value"
}

echo
echo "From developers.facebook.com > your app:"
ask_secret "App secret (App settings > Basic > App secret)" APP_SECRET
ask_secret "Access token (WhatsApp > API Setup, or a system-user token)" ACCESS_TOKEN
read -r -p "Phone number ID (WhatsApp > API Setup, under the From number): " PHONE_ID
[[ "$PHONE_ID" =~ ^[0-9]+$ ]] || { echo "The phone number ID is the long number, digits only." >&2; exit 1; }
read -r -p "Graph API version, as shown in Meta's API Setup sample [v25.0]: " GRAPH_VERSION
GRAPH_VERSION="${GRAPH_VERSION:-v25.0}"
# The verify token is a password you choose; Meta sends it back once to prove the webhook is yours.
VERIFY_TOKEN="$(openssl rand -hex 24 2>/dev/null || python -c 'import secrets;print(secrets.token_hex(24))')"

# Write a secret through a private temp file so the value never appears in the process list.
put_secret() {  # put_secret <name> <value>  -> prints ARN
  local name="$1" file arn
  file="$(mktemp)"; chmod 600 "$file"; printf '%s' "$2" > "$file"
  if aws_ secretsmanager describe-secret --secret-id "$name" >/dev/null 2>&1; then
    aws_ secretsmanager put-secret-value --secret-id "$name" --secret-string "file://$file" >/dev/null
    arn="$(aws_ secretsmanager describe-secret --secret-id "$name" --query ARN --output text)"
  else
    arn="$(aws_ secretsmanager create-secret --name "$name" --secret-string "file://$file" --query ARN --output text)"
  fi
  rm -f "$file"
  printf '%s' "$arn"
}

if [ "$DRY_RUN" -eq 1 ]; then
  echo
  echo "[dry run] Would store $PREFIX/app-secret, $PREFIX/access-token and $PREFIX/verify-token,"
  echo "[dry run] then update stack '$STACK' in $REGION: WhatsAppAppSecretSecretId, WhatsAppAccessTokenSecretId,"
  echo "[dry run] WhatsAppVerifyTokenSecretId, WhatsAppPhoneNumberId=$PHONE_ID, WhatsAppGraphVersion=$GRAPH_VERSION."
  exit 0
fi

echo "Storing secrets in Secrets Manager ($REGION)..."
APP_SECRET_ARN="$(put_secret "$PREFIX/app-secret" "$APP_SECRET")"
ACCESS_TOKEN_ARN="$(put_secret "$PREFIX/access-token" "$ACCESS_TOKEN")"
VERIFY_TOKEN_ARN="$(put_secret "$PREFIX/verify-token" "$VERIFY_TOKEN")"
unset APP_SECRET ACCESS_TOKEN

# Keep every existing parameter; override only the WhatsApp ones. (No associative arrays: macOS ships bash 3.2.)
new_value() {
  case "$1" in
    WhatsAppAppSecretSecretId) printf '%s' "$APP_SECRET_ARN" ;;
    WhatsAppAccessTokenSecretId) printf '%s' "$ACCESS_TOKEN_ARN" ;;
    WhatsAppVerifyTokenSecretId) printf '%s' "$VERIFY_TOKEN_ARN" ;;
    WhatsAppPhoneNumberId) printf '%s' "$PHONE_ID" ;;
    WhatsAppGraphVersion) printf '%s' "$GRAPH_VERSION" ;;
    *) return 1 ;;
  esac
}
PARAMS=(); FOUND=0
for key in $(aws_ cloudformation describe-stacks --stack-name "$STACK" --query 'Stacks[0].Parameters[].ParameterKey' --output text); do
  if value="$(new_value "$key")"; then PARAMS+=("ParameterKey=$key,ParameterValue=$value"); FOUND=$((FOUND + 1))
  else PARAMS+=("ParameterKey=$key,UsePreviousValue=true"); fi
done
[ "$FOUND" -eq 5 ] || { echo "Stack '$STACK' is missing some WhatsApp parameters; deploy the current template first." >&2; exit 1; }

echo "Updating stack '$STACK' (parameters only, same template and code)..."
aws_ cloudformation update-stack --stack-name "$STACK" --use-previous-template \
  --capabilities CAPABILITY_IAM CAPABILITY_AUTO_EXPAND --parameters "${PARAMS[@]}" >/dev/null
aws_ cloudformation wait stack-update-complete --stack-name "$STACK"

API="$(aws_ cloudformation describe-stacks --stack-name "$STACK" --query "Stacks[0].Outputs[?OutputKey=='ApiBaseUrl'].OutputValue" --output text)"
echo
echo "Done. In Meta: WhatsApp > Configuration > Webhook > Edit, then paste:"
echo "  Callback URL:  $API/webhooks/whatsapp"
echo "  Verify token:  $VERIFY_TOKEN"
echo "Then click Verify and save, and subscribe to the 'messages' webhook field."
echo "(The verify token is also stored in Secrets Manager as $PREFIX/verify-token.)"
