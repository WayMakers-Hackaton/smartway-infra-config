#!/usr/bin/env bash
# Copy the exact images accepted in develop; never rebuild during promotion.
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_PROFILE=${AWS_PROFILE:-smartway}
export AWS_REGION=$(jq -er .region environments/production/terraform.tfvars.json)
source_config=environments/develop/terraform.tfvars.json
target_config=environments/production/terraform.tfvars.json
account=$(jq -er .expected_account_id "$target_config")
[[ $(jq -er .expected_account_id "$source_config") == "$account" ]]
[[ $(aws sts get-caller-identity --query Account --output text) == "$account" ]]
python3 scripts/verify-service.py environments/develop
source_repository=$(terraform -chdir=environments/develop output -raw ecr_url)
target_repository=$(terraform -chdir=environments/production output -raw ecr_url)
[[ "$source_repository" == "$account.dkr.ecr.$AWS_REGION.amazonaws.com/smartway-develop-backend" ]]
[[ "$target_repository" == "$account.dkr.ecr.$AWS_REGION.amazonaws.com/smartway-production-backend" ]]
api_digest=$(jq -er .image_digest "$source_config")
bootstrap_digest=$(jq -er .database_bootstrap_image_digest "$source_config")
[[ "$api_digest" =~ ^sha256:[0-9a-f]{64}$ && "$bootstrap_digest" =~ ^sha256:[0-9a-f]{64}$ ]]
# Compare the source configuration with the actual running deployment.
definition=$(terraform -chdir=environments/develop output -raw task_definition)
running_image=$(aws ecs describe-task-definition --task-definition "$definition" --query 'taskDefinition.containerDefinitions[?name==`api`].image | [0]' --output text)
[[ "$running_image" == "$source_repository@$api_digest" ]]
work=$(mktemp -d -t smartway-promotion-XXXXXXXX)
trap 'rm -rf "$work"' EXIT
registry=${target_repository%%/*}
aws ecr get-login-password | docker --config "$work/docker" login --username AWS --password-stdin "$registry"
build_id=$(date -u +%Y%m%d%H%M%S)-$RANDOM
for component in api bootstrap; do
  digest=$api_digest
  [[ "$component" != bootstrap ]] || digest=$bootstrap_digest
  tag="promoted-$component-$build_id"
  docker --config "$work/docker" buildx imagetools create --prefer-index=false \
    --tag "$target_repository:$tag" "$source_repository@$digest"
  actual=$(aws ecr describe-images --repository-name smartway-production-backend \
    --image-ids "imageTag=$tag" --query 'imageDetails[0].imageDigest' --output text)
  [[ "$actual" == "$digest" ]] || { echo 'Promotion changed the image digest; deployment inputs were not updated.' >&2; exit 1; }
done
python3 - "$target_config" "$api_digest" "$bootstrap_digest" <<'PY'
import json, sys
from pathlib import Path
path = Path(sys.argv[1])
config = json.loads(path.read_text())
config.update(image_digest=sys.argv[2], database_bootstrap_image_digest=sys.argv[3],
              enable_application=True, start_service=False)
path.write_text(json.dumps(config, indent=2) + '\n')
PY
echo 'Exact develop digests promoted. Production definitions remain stopped; review a new plan.'
