#!/usr/bin/env bash
# Initial environment login provisioning; does not run application SQL or migrations.
set -euo pipefail
cd "$(dirname "$0")/.."
env_name=${1:?Use develop or production}
[[ "$env_name" == develop || "$env_name" == production ]]
tfdir="environments/$env_name"
cluster=$(terraform -chdir="$tfdir" output -raw cluster)
definition=$(terraform -chdir="$tfdir" output -raw database_bootstrap_task)
subnets=$(terraform -chdir="$tfdir" output -json private_subnets)
sg=$(terraform -chdir="$tfdir" output -raw app_security_group)
network=$(jq -cn --argjson subnets "$subnets" --arg sg "$sg" '{awsvpcConfiguration:{subnets:$subnets,securityGroups:[$sg],assignPublicIp:"DISABLED"}}')
result=$(aws ecs run-task --cluster "$cluster" --task-definition "$definition" --launch-type FARGATE --network-configuration "$network")
[[ $(jq '.failures | length' <<< "$result") == 0 ]]
task=$(jq -er '.tasks[0].taskArn' <<< "$result")
aws ecs wait tasks-stopped --cluster "$cluster" --tasks "$task"
aws ecs describe-tasks --cluster "$cluster" --tasks "$task" | jq -e '(.tasks | length == 1) and all(.tasks[0].containers[]; .exitCode == 0)'
