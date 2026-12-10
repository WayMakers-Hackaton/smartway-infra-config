#!/usr/bin/env python3
"""Reject CI plans that do more than update the develop API image and its service revision."""
import json
import subprocess
import sys


def main():
    directory, plan = sys.argv[1:]
    doc = json.loads(subprocess.check_output(['terraform', f'-chdir={directory}', 'show', '-json', plan], text=True))
    inputs = {name: item['value'] for name, item in doc['variables'].items()}
    if inputs['environment'] != 'develop' or not inputs['start_service'] or not inputs['enable_application']:
        raise SystemExit('This workflow only updates an already-running develop API')
    if inputs['database_initialization'] != 'startup' or inputs['desired_count'] != 1 or inputs['max_count'] != 1:
        raise SystemExit('The current rollout requires the single-task startup MVP')
    addresses = {
        'module.application[0].aws_ecs_task_definition.api',
        'module.application[0].aws_ecs_service.this',
    }
    total = 0
    for resource in doc.get('resource_changes', []):
        change = resource['change']
        if change['actions'] == ['no-op'] or resource.get('mode') == 'data':
            continue
        if resource['address'] not in addresses:
            raise SystemExit('Staged operator deployment required: ' + resource['address'])
        before, after = change.get('before'), change.get('after')
        # A failed create-before-destroy apply can leave a previous revision deposed.
        # With skip_destroy the provider only forgets this entry; ECS retains the revision.
        if (resource['type'] == 'aws_ecs_task_definition' and resource.get('deposed')
                and change['actions'] == ['delete'] and after is None
                and before and before.get('skip_destroy') is True):
            total += 1
            continue
        if not before or not after:
            raise SystemExit('CI cannot create or remove existing resources: ' + resource['address'] + ' ' + repr(change['actions']))
        if resource['type'] == 'aws_ecs_task_definition':
            if after.get('skip_destroy') is not True:
                raise SystemExit('Previous API revisions must be retained for rollback')
            for key in ['execution_role_arn', 'task_role_arn', 'cpu', 'memory', 'network_mode', 'runtime_platform', 'volume']:
                if before.get(key) != after.get(key):
                    raise SystemExit('Task configuration changed: ' + key)
            previous, proposed = json.loads(before['container_definitions']), json.loads(after['container_definitions'])
            if len(previous) != 1 or len(proposed) != 1 or proposed[0]['name'] != 'api':
                raise SystemExit('Expected exactly one API container')
            old, new = previous[0], proposed[0]
            for container in [old, new]:
                container.setdefault('cpu', 0)
                for key in ['command', 'entryPoint', 'mountPoints', 'portMappings', 'systemControls', 'volumesFrom']:
                    container.setdefault(key, [])
                for key in ['environment', 'secrets']:
                    container[key] = sorted(container.get(key, []), key=lambda item: item['name'])
                if container.get('logConfiguration'):
                    container['logConfiguration'].setdefault('secretOptions', [])
            if not new['image'].endswith('@' + inputs['image_digest']):
                raise SystemExit('Task does not select the approved image digest')
            old.pop('image', None)
            new.pop('image', None)
            if old != new:
                raise SystemExit('Container configuration changed; staged operator deployment required')
        else:
            if change['actions'] != ['update']:
                raise SystemExit('The ECS service must be updated in place')
            for key in ['cluster', 'network_configuration', 'load_balancer', 'launch_type', 'platform_version', 'availability_zone_rebalancing', 'deployment_minimum_healthy_percent', 'deployment_maximum_percent', 'enable_execute_command']:
                if before.get(key) != after.get(key):
                    raise SystemExit('Service configuration changed: ' + key)
        total += 1
    print(f'Approved develop image rollout: {total} resource changes; foundation, IAM and database preserved.')


if __name__ == '__main__':
    main()
