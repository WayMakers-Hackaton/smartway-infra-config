#!/usr/bin/env bash
# Runs only after the backend image passed CI and the vulnerability gate.
set -euo pipefail
umask 077
[[ "$GITHUB_REPOSITORY" == WayMakers-Hackaton/smartway-backend ]]
[[ "$GITHUB_REF" == refs/heads/main ]]
[[ "$GITHUB_EVENT_NAME" == push ]]
[[ "$INFRA_COMMIT" =~ ^[0-9a-f]{40}$ ]]
[[ "$AWS_REGION" == us-east-1 ]]
[[ "$STATE_BUCKET" == smartway-tfstate-794196173640-us-east-1 ]]
cd "$INFRA_DIR"
work=$(mktemp -d "$RUNNER_TEMP/smartway-deploy-XXXXXXXX")
export DOCKER_CONFIG="$work/docker"
trap 'rm -rf "$work"' EXIT
printf '%s' "$TFVARS_JSON" > "$work/input.tfvars.json"
[[ $(jq -r .environment "$work/input.tfvars.json") == production ]]
[[ $(jq -r .expected_account_id "$work/input.tfvars.json") == 794196173640 ]]
[[ $(aws sts get-caller-identity --query Account --output text) == 794196173640 ]]
repository="794196173640.dkr.ecr.$AWS_REGION.amazonaws.com/smartway-production-backend"
aws ecr get-login-password | docker login --username AWS --password-stdin "${repository%%/*}"
tag="api-ci-$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
docker tag "$DEPLOY_IMAGE" "$repository:$tag"
docker push "$repository:$tag"
digest=$(aws ecr describe-images --repository-name smartway-production-backend --image-ids "imageTag=$tag" --query 'imageDetails[0].imageDigest' --output text)
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
jq --arg digest "$digest" '.image_digest=$digest' "$work/input.tfvars.json" > "$work/deploy.tfvars.json"
terraform -chdir=environments/production init -input=false -lockfile=readonly -backend-config="bucket=$STATE_BUCKET" -backend-config=key=production/terraform.tfstate -backend-config="region=$AWS_REGION" -backend-config=encrypt=true -backend-config=use_lockfile=true
terraform -chdir=environments/production plan -no-color -input=false -var-file="$work/deploy.tfvars.json" -out="$work/review.tfplan" > "$work/review.txt"
key="plans/production/$GITHUB_RUN_ID/$INFRA_COMMIT.tfplan"
aws s3 cp "$work/review.tfplan" "s3://$STATE_BUCKET/$key" --sse AES256 --only-show-errors
aws s3 cp "$work/review.txt" "s3://$STATE_BUCKET/$key.txt" --sse AES256 --only-show-errors
printf 'Backend: %s\nInfra: %s\nImage: %s\nPrivate plan: %s\n' "$GITHUB_SHA" "$INFRA_COMMIT" "$digest" "$key" >> "$GITHUB_STEP_SUMMARY"
python3 scripts/review-ci-rollout.py environments/production "$work/review.tfplan" --environment production
terraform -chdir=environments/production apply -no-color -input=false "$work/review.tfplan"
python3 scripts/verify-service.py environments/production
python3 scripts/smoke-api.py https://smartway.devopsenac.com
