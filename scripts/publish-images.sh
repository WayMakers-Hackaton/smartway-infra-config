#!/usr/bin/env bash
# Run after the environment foundation exists. Security findings block publication.
set -euo pipefail
cd "$(dirname "$0")/.."
env_name=${1:?Use develop or production}
[[ "$env_name" == develop || "$env_name" == production ]]
tfdir="environments/$env_name"
config="$tfdir/terraform.tfvars.json"
region=$(jq -er .region "$config")
expected_account=$(jq -er .expected_account_id "$config")
actual_account=$(aws sts get-caller-identity --query Account --output text)
[[ "$actual_account" == "$expected_account" ]]
repository=$(terraform -chdir="$tfdir" output -raw ecr_url)
expected_repository="$expected_account.dkr.ecr.$region.amazonaws.com/smartway-$env_name-backend"
[[ "$repository" == "$expected_repository" ]]
registry=${repository%%/*}
repo_name=${repository#*/}
build_id=$(date -u +%Y%m%d%H%M%S)-$RANDOM
backend_image="smartway-backend:mvp-$build_id"
bootstrap_image="smartway-database-bootstrap:mvp-$build_id"
work=$(mktemp -d -t smartway-publish-XXXXXXXX)
publish_complete=false
cleanup_publish() {
  docker --config "$work/docker" logout "$registry" >/dev/null 2>&1 || true
  if [[ "$publish_complete" == true ]]; then
    rm -rf "$work"
  else
    echo "Publication stopped. Review local diagnostics: $work" >&2
  fi
}
trap cleanup_publish EXIT
backend_context=${BACKEND_CONTEXT:-../smartway-backend}
docker buildx build --load --network host --platform linux/amd64 --no-cache-filter runtime -t "$backend_image" "$backend_context"
bash scripts/scan-image.sh "$backend_image" "$work/backend-scan.json"
docker build --network host --platform linux/amd64 --build-arg "BACKEND_IMAGE=$backend_image" -t "$bootstrap_image" docker/database-bootstrap
bash scripts/scan-image.sh "$bootstrap_image" "$work/bootstrap-scan.json"
aws ecr get-login-password --region "$region" | docker --config "$work/docker" login --username AWS --password-stdin "$registry"
docker tag "$backend_image" "$repository:api-$build_id"
docker tag "$bootstrap_image" "$repository:bootstrap-$build_id"
docker --config "$work/docker" push "$repository:api-$build_id"
docker --config "$work/docker" push "$repository:bootstrap-$build_id"
api_digest=$(aws ecr describe-images --region "$region" --repository-name "$repo_name" --image-ids "imageTag=api-$build_id" --query 'imageDetails[0].imageDigest' --output text)
bootstrap_digest=$(aws ecr describe-images --region "$region" --repository-name "$repo_name" --image-ids "imageTag=bootstrap-$build_id" --query 'imageDetails[0].imageDigest' --output text)
[[ "$api_digest" =~ ^sha256:[0-9a-f]{64}$ && "$bootstrap_digest" =~ ^sha256:[0-9a-f]{64}$ ]]
python3 - "$config" "$api_digest" "$bootstrap_digest" <<'PY'
import json,sys
from pathlib import Path
path=Path(sys.argv[1]);data=json.loads(path.read_text())
data.update(image_digest=sys.argv[2],database_bootstrap_image_digest=sys.argv[3],enable_application=True,start_service=False)
path.write_text(json.dumps(data,indent=2)+'\n')
PY
publish_complete=true
echo 'Verified images published. Local inputs now select stopped application definitions; review a new plan.'
